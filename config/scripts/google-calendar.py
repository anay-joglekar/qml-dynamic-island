#!/usr/bin/env python3
"""
Google Calendar events for the lock screen.
Outputs up to 4 upcoming events as: "HH:MM  Title"

First-time setup:
  1. pip install --user google-auth-oauthlib google-api-python-client
  2. Go to https://console.cloud.google.com → New project → Enable Google Calendar API
  3. Create OAuth 2.0 credentials (Desktop app) → download as ~/.config/google-credentials.json
  4. Run this script once: python3 ~/.config/scripts/google-calendar.py
     (opens browser for consent → saves token to ~/.config/google-token-calendar.json)
"""
import sys, os, json, datetime

CREDS_FILE = os.path.expanduser("~/.config/google-credentials.json")
TOKEN_FILE  = os.path.expanduser("~/.config/google-token-calendar.json")
SCOPES      = ["https://www.googleapis.com/auth/calendar.readonly"]

def main():
    try:
        from google.oauth2.credentials import Credentials
        from google.auth.transport.requests import Request
        from google_auth_oauthlib.flow import InstalledAppFlow
        from googleapiclient.discovery import build
    except ImportError:
        sys.exit(0)  # silently do nothing — card shows "No upcoming events"

    if not os.path.exists(CREDS_FILE):
        sys.exit(0)

    creds = None
    if os.path.exists(TOKEN_FILE):
        creds = Credentials.from_authorized_user_file(TOKEN_FILE, SCOPES)

    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
        else:
            flow = InstalledAppFlow.from_client_secrets_file(CREDS_FILE, SCOPES)
            creds = flow.run_local_server(port=0)
        with open(TOKEN_FILE, "w") as f:
            f.write(creds.to_json())

    service = build("calendar", "v3", credentials=creds)
    now     = datetime.datetime.utcnow().isoformat() + "Z"
    end     = (datetime.datetime.utcnow() + datetime.timedelta(days=7)).isoformat() + "Z"

    result = service.events().list(
        calendarId="primary", timeMin=now, timeMax=end,
        maxResults=6, singleEvents=True, orderBy="startTime"
    ).execute()

    for ev in result.get("items", []):
        start = ev["start"].get("dateTime", ev["start"].get("date", ""))
        title = ev.get("summary", "")
        if not title:
            continue
        # Format time
        try:
            dt  = datetime.datetime.fromisoformat(start.replace("Z", "+00:00"))
            loc = dt.astimezone()
            t   = loc.strftime("%I:%M %p").lstrip("0")
        except Exception:
            t = start[:10]  # date-only event
        print(f"{t}  {title}")

if __name__ == "__main__":
    main()
