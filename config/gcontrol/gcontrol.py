#!/usr/bin/env python3
"""Minimal Google helper for the QuickShell control center.

One OAuth client, per-account tokens (token-<label>.json). Outputs JSON for the
QML widgets. Use label "all" to merge every authorized account (each item tagged
with its "account").

  gcontrol.py auth <label>
  gcontrol.py calendar <label|all>
  gcontrol.py tasks <label|all>
  gcontrol.py mail <label|all>
"""
import sys, json, os, re, datetime, socket
socket.setdefaulttimeout(15)
_orig_getaddrinfo = socket.getaddrinfo
def _ipv4_getaddrinfo(host, port, family=0, *args, **kw):
    results = _orig_getaddrinfo(host, port, family, *args, **kw)
    ipv4 = [r for r in results if r[0] == socket.AF_INET]
    return ipv4 if ipv4 else results
socket.getaddrinfo = _ipv4_getaddrinfo
from pathlib import Path
from google_auth_oauthlib.flow import InstalledAppFlow
from google.oauth2.credentials import Credentials
from google.auth.transport.requests import Request
from google.auth.exceptions import RefreshError
from googleapiclient.discovery import build
import requests as _requests
from requests.adapters import HTTPAdapter as _HTTPAdapter

class _TimeoutAdapter(_HTTPAdapter):
    def send(self, req, **kw):
        kw["timeout"] = (5, 8)  # (connect, read) — google-auth passes 120 by default
        return super().send(req, **kw)

def _session():
    s = _requests.Session()
    s.mount("https://", _TimeoutAdapter())
    s.mount("http://", _TimeoutAdapter())
    return s

BASE = Path.home() / ".config" / "gcontrol"
SECRET = BASE / "client_secret.json"
SCOPES = [
    "https://www.googleapis.com/auth/calendar",          # read all calendars + create events
    "https://www.googleapis.com/auth/tasks",
    "https://www.googleapis.com/auth/gmail.readonly",
]


def token_path(label):
    return BASE / f"token-{label}.json"


def accounts():
    return sorted(p.name[len("token-"):-len(".json")] for p in BASE.glob("token-*.json"))


AUTH_BAD = {}     # label -> why its sign-in is gone; read at the end of a read command so the shell can ask for a new sign-in


def get_creds(label):
    tp = token_path(label)
    creds = None
    if not tp.exists():
        AUTH_BAD[label] = "no token"
    if tp.exists():
        # Load with the token's OWN granted scopes (not the requested SCOPES) so a
        # scope upgrade doesn't break refresh on still-read-only tokens.
        creds = Credentials.from_authorized_user_file(str(tp))
    if creds and not creds.valid and creds.expired and creds.refresh_token:
        try:
            creds.refresh(Request(session=_session()))
            tp.write_text(creds.to_json())
            os.chmod(tp, 0o600)
        except RefreshError as e:
            # only a refusal of the token itself needs a new sign-in; a 5xx or "temporarily unavailable" from Google is a hiccup
            if any(w in str(e) for w in ("invalid_grant", "invalid_client", "unauthorized_client")):
                AUTH_BAD[label] = "expired or revoked"
            return None
        except Exception:
            return None                                   # offline or a hiccup: not a sign-in problem, try again later
    if tp.exists() and creds and not creds.refresh_token and not creds.valid:
        AUTH_BAD[label] = "no refresh token"
    return creds if (creds and creds.valid) else None


def do_auth(label):
    # Not using flow.run_local_server(): it hard-disables socket address reuse
    # (fails fast on any lingering TIME_WAIT) and calls handle_request() only
    # ONCE — any stray/incomplete connection (browser pre-connect probes are
    # common) gets consumed as "the" callback and the real one is missed,
    # producing either a timeout or (on the next account's flow) a
    # mismatching_state error from receiving a late, stale redirect. Instead,
    # loop handle_request() ourselves and ignore anything that isn't our own
    # code+state.
    import time, webbrowser, wsgiref.simple_server
    from urllib.parse import parse_qs

    flow = InstalledAppFlow.from_client_secrets_file(str(SECRET), SCOPES)
    flow.oauth2session.mount("https://", _TimeoutAdapter())
    flow.oauth2session.mount("http://", _TimeoutAdapter())
    flow.redirect_uri = "http://127.0.0.1:8765/"
    auth_url, state = flow.authorization_url(prompt="select_account consent", access_type="offline")

    print(f"[gcontrol] Starting auth for '{label}' — opening browser…", flush=True)
    webbrowser.open(auth_url, new=1, autoraise=True)
    print(f"[gcontrol] If nothing opened, visit: {auth_url}", flush=True)

    captured = {}
    def app(environ, start_response):
        qs = parse_qs(environ.get("QUERY_STRING", ""))
        if "code" in qs and qs.get("state", [""])[0] == state:
            captured["uri"] = "https://127.0.0.1:8765/?" + environ.get("QUERY_STRING", "")
            body = b"Auth complete! You can close this tab and return to the terminal."
        else:
            body = b""  # ignore stray/incomplete probes, keep waiting for the real one
        start_response("200 OK", [("Content-Type", "text/plain")])
        return [body]

    wsgiref.simple_server.WSGIServer.allow_reuse_address = True
    httpd = wsgiref.simple_server.make_server("127.0.0.1", 8765, app)
    httpd.timeout = 5  # per-call poll interval; loop below provides the real deadline
    deadline = time.time() + 300
    while "uri" not in captured and time.time() < deadline:
        httpd.handle_request()
    httpd.server_close()

    if "uri" not in captured:
        raise TimeoutError(f"Timed out waiting for '{label}' authorization (5 min)")

    flow.fetch_token(authorization_response=captured["uri"])
    creds = flow.credentials
    tp = token_path(label)
    print(f"[gcontrol] Writing token to {tp}", flush=True)
    tp.write_text(creds.to_json())
    os.chmod(tp, 0o600)
    # Verify it was written
    size = tp.stat().st_size
    print(f"[gcontrol] Token saved ({size} bytes). Auth complete for '{label}'.", flush=True)
    return {"ok": True, "label": label}


def calendar(label, tmin=None, tmax=None):
    creds = get_creds(label)
    if not creds:
        return []
    svc = build("calendar", "v3", credentials=creds, cache_discovery=False)
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    out = []
    for cal in svc.calendarList().list().execute().get("items", []):
        if cal.get("selected") is False:        # respect calendars hidden in Google
            continue
        kw = dict(calendarId=cal["id"], singleEvents=True, orderBy="startTime", maxResults=250)
        kw["timeMin"] = tmin if tmin else now
        if tmax:
            kw["timeMax"] = tmax
        try:
            # a bounded range is read to its end (the shell's event search spans months; one page is only 250 events)
            items, token = [], None
            for _ in range(8):
                res = svc.events().list(pageToken=token, **kw).execute()
                items += res.get("items", [])
                token = res.get("nextPageToken")
                if not token or not tmax:
                    break
        except Exception:
            continue
        color = cal.get("backgroundColor", "")
        cname = cal.get("summaryOverride") or cal.get("summary", "")
        can_edit = cal.get("accessRole") in ("owner", "writer")
        for e in items:
            st = e["start"].get("dateTime", e["start"].get("date"))
            en = e.get("end", {}).get("dateTime", e.get("end", {}).get("date"))
            out.append({"summary": e.get("summary", "(no title)"), "start": st, "end": en,
                        "allday": "date" in e["start"], "location": e.get("location", ""),
                        "color": color, "calId": cal["id"], "calName": cname,
                        "id": e.get("id", ""), "canEdit": can_edit,
                        "description": e.get("description", "")})
    return out


def calendars(label):
    creds = get_creds(label)
    if not creds:
        return []
    svc = build("calendar", "v3", credentials=creds, cache_discovery=False)
    out = []
    for cal in svc.calendarList().list().execute().get("items", []):
        if cal.get("accessRole") not in ("owner", "writer"):
            continue
        out.append({"id": cal["id"], "title": cal.get("summaryOverride") or cal.get("summary", ""),
                    "color": cal.get("backgroundColor", ""), "primary": cal.get("primary", False)})
    return out


def del_event(label, cal_id, event_id):
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("calendar", "v3", credentials=creds, cache_discovery=False)
    svc.events().delete(calendarId=cal_id, eventId=event_id).execute()
    return {"ok": True}


def add_event(label, cal_id, title, start_iso, end_iso, allday):
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("calendar", "v3", credentials=creds, cache_discovery=False)
    if allday == "1":
        body = {"summary": title, "start": {"date": start_iso[:10]}, "end": {"date": end_iso[:10]}}
    else:
        body = {"summary": title, "start": {"dateTime": start_iso}, "end": {"dateTime": end_iso}}
    ev = svc.events().insert(calendarId=cal_id, body=body).execute()
    return {"ok": True, "id": ev.get("id")}


def tasks(label):
    creds = get_creds(label)
    if not creds:
        return []
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    out = []
    for tl in svc.tasklists().list().execute().get("items", []):
        token = None
        while True:
            resp = svc.tasks().list(tasklist=tl["id"], showCompleted=True, showHidden=True,
                                    maxResults=100, pageToken=token).execute()
            for t in resp.get("items", []):
                out.append({"title": t.get("title", ""), "due": t.get("due", ""),
                            "status": t.get("status", "needsAction"),
                            "position": t.get("position", ""), "notes": t.get("notes", ""),
                            "parent": t.get("parent", ""), "completed": t.get("completed", ""),
                            "list": tl.get("title", ""), "id": t["id"], "listId": tl["id"]})
            token = resp.get("nextPageToken")
            if not token:
                break
    return out


def lists(label):
    creds = get_creds(label)
    if not creds:
        return []
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    return [{"id": tl["id"], "title": tl.get("title", "")}
            for tl in svc.tasklists().list().execute().get("items", [])]


def add_task(label, list_id, title, due, notes="", parent=""):
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    body = {"title": title}
    if due:
        body["due"] = due
    if notes:
        body["notes"] = notes
    kw = {"tasklist": list_id, "body": body}
    if parent:
        kw["parent"] = parent
    t = svc.tasks().insert(**kw).execute()
    return {"ok": True, "id": t.get("id")}


def set_status(label, list_id, task_id, status):
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    svc.tasks().patch(tasklist=list_id, task=task_id, body={"status": status}).execute()
    return {"ok": True}


def delete_task(label, list_id, task_id):
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    svc.tasks().delete(tasklist=list_id, task=task_id).execute()
    return {"ok": True}


def edit_task(label, list_id, task_id, title, due):
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    svc.tasks().patch(tasklist=list_id, task=task_id,
                      body={"title": title, "due": (due if due else None)}).execute()
    return {"ok": True}


def update_task(label, list_id, task_id, title, due, repeat, parent):
    """Edit a task's name, due date, repeat rule and parent in one go. The repeat rule is a `[repeat: daily]` line in the notes, so it is
    swapped there and the rest of the notes are left as they are. A different parent is a move within the list (Google cannot move a task
    to another list)."""
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    cur = svc.tasks().get(tasklist=list_id, task=task_id).execute()
    notes = re.sub(r"\n?\[repeat:\s*(?:daily|weekly)\]", "", cur.get("notes", ""), flags=re.I).strip()
    if repeat in ("daily", "weekly"):
        notes = (notes + "\n" if notes else "") + "[repeat: " + repeat + "]"
    svc.tasks().patch(tasklist=list_id, task=task_id,
                      body={"title": title, "due": due or None, "notes": notes or None}).execute()
    if (cur.get("parent") or "") != (parent or ""):
        kwargs = {"tasklist": list_id, "task": task_id}
        if parent:
            kwargs["parent"] = parent
        svc.tasks().move(**kwargs).execute()
    return {"ok": True}


def move_task(label, list_id, task_id, previous):
    creds = get_creds(label)
    if not creds:
        return {"ok": False, "error": "no creds"}
    svc = build("tasks", "v1", credentials=creds, cache_discovery=False)
    kwargs = {"tasklist": list_id, "task": task_id}
    if previous:
        kwargs["previous"] = previous
    svc.tasks().move(**kwargs).execute()
    return {"ok": True}


def mail(label):
    creds = get_creds(label)
    if not creds:
        return []
    svc = build("gmail", "v1", credentials=creds, cache_discovery=False)
    msgs = svc.users().messages().list(userId="me", q="is:unread in:inbox",
                                       maxResults=10).execute().get("messages", [])
    out = []
    for m in msgs:
        msg = svc.users().messages().get(userId="me", id=m["id"], format="metadata",
                                         metadataHeaders=["From", "Subject"]).execute()
        h = {x["name"]: x["value"] for x in msg["payload"]["headers"]}
        frm = h.get("From", "")
        out.append({"from": frm, "fromName": frm.split("<")[0].strip().strip('"') or frm,
                    "subject": h.get("Subject", "(no subject)"), "snippet": msg.get("snippet", "")})
    return out


FUNCS = {"calendar": calendar, "tasks": tasks, "mail": mail, "lists": lists, "calendars": calendars}

if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    label = sys.argv[2] if len(sys.argv) > 2 else "personal"
    if cmd == "auth":
        print(json.dumps(do_auth(label)))
    elif cmd == "add":            # add <account> <listId> <title> <due-iso|""> [notes] [parentTaskId]
        try: print(json.dumps(add_task(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5] if len(sys.argv) > 5 else "",
                                       sys.argv[6] if len(sys.argv) > 6 else "", sys.argv[7] if len(sys.argv) > 7 else "")))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd == "setstatus":      # setstatus <account> <listId> <taskId> <status>
        try: print(json.dumps(set_status(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5])))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd == "move":           # move <account> <listId> <taskId> <previousId|"">
        try: print(json.dumps(move_task(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5] if len(sys.argv) > 5 else "")))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd == "delete":         # delete <account> <listId> <taskId>
        try: print(json.dumps(delete_task(sys.argv[2], sys.argv[3], sys.argv[4])))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd == "edit":           # edit <account> <listId> <taskId> <title> <due|"">
        try: print(json.dumps(edit_task(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6] if len(sys.argv) > 6 else "")))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd == "update":         # update <account> <listId> <taskId> <title> <due-iso|""> <repeat daily|weekly|""> <parentTaskId|"">
        try: print(json.dumps(update_task(*sys.argv[2:9])))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd == "addevent":       # addevent <account> <calId> <title> <startIso> <endIso> <allday 0|1>
        try: print(json.dumps(add_event(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6], sys.argv[7] if len(sys.argv) > 7 else "0")))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd == "delevent":       # delevent <account> <calId> <eventId>
        try: print(json.dumps(del_event(sys.argv[2], sys.argv[3], sys.argv[4])))
        except Exception as e: print(json.dumps({"ok": False, "error": str(e)}))
    elif cmd in FUNCS:
        labels = accounts() if label == "all" else [label]
        tmin = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else None
        tmax = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] else None
        out = []
        for lb in labels:
            try:
                items = FUNCS[cmd](lb, tmin, tmax) if cmd == "calendar" else FUNCS[cmd](lb)
            except Exception:
                items = []
            for it in items:
                it["account"] = lb
            out.extend(items)
        if cmd == "calendar":
            out.sort(key=lambda x: x["start"])
        # tasks keep Google's per-list position order (for custom sort); QML re-sorts
        # nothing came back and a sign-in is gone: say so, instead of an empty list that reads as "nothing here"
        if not out and AUTH_BAD:
            print(json.dumps({"error": "auth", "accounts": sorted(AUTH_BAD), "why": sorted(set(AUTH_BAD.values()))}))
        else:
            print(json.dumps(out))
    else:
        print(json.dumps({"error": "usage: auth|calendar|tasks|mail <label|all>"}))
        sys.exit(1)
