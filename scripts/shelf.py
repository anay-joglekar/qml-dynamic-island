#!/usr/bin/env python3
"""The notch file shelf: a registry of files by absolute path. Files are never copied, moved or changed.

shelf.py grab [--new]    register the files on the clipboard (--new: it was copied since the last grab)
shelf.py add PATH...     register files by path
shelf.py list            print the shelf
shelf.py copy PATH       put a shelf item's full path on the clipboard, as text
shelf.py rm PATH...      take items off the shelf (the files stay)
shelf.py clear           take everything off the shelf (the files stay)

Every command prints one JSON object.
"""
import fcntl
import json
import mimetypes
import os
import subprocess
import sys
import tempfile
import time
from urllib.parse import unquote, urlsplit

STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "hyprshell")
SHELF = os.path.join(STATE_DIR, "shelf.json")
URI_TYPES = ("text/uri-list", "x-special/gnome-copied-files")
TEXT_TYPES = ("text/plain;charset=utf-8", "UTF8_STRING", "text/plain")


def uri_to_path(uri):
    u = urlsplit(uri)
    if u.scheme != "file" or u.netloc not in ("", "localhost"):
        return None
    return unquote(u.path, errors="surrogateescape") or None


def parse_clipboard(text, mime):
    """Absolute paths of existing files named by the clipboard text. Anything else is ignored."""
    paths = []
    for line in text.splitlines():
        line = line.rstrip("\r\0")
        if mime in URI_TYPES:
            path = uri_to_path(line.strip())
        else:
            line = line.strip()
            if line.startswith("file://"):
                path = uri_to_path(line)
            else:
                if len(line) > 1 and line[0] == line[-1] and line[0] in "\"'":
                    line = line[1:-1]
                path = os.path.expanduser(line) if line.startswith(("/", "~/")) else None
        if path and "\0" not in path and len(path) < 4096 and os.path.exists(path):
            path = os.path.abspath(path)
            if path not in paths:
                paths.append(path)
    return paths


def wl_paste(*args):
    r = subprocess.run(["wl-paste", *args], capture_output=True, timeout=3)
    return r.stdout.decode("utf-8", errors="surrogateescape") if r.returncode == 0 else ""


def read_clipboard():
    types = wl_paste("--list-types").split()
    for mime in URI_TYPES + TEXT_TYPES:
        if mime in types:
            paths = parse_clipboard(wl_paste("--no-newline", "--type", mime), mime)
            if paths:
                return types, mime, paths
    return types, "", []


def relative(path):
    home = os.path.expanduser("~")
    return "~" + path[len(home):] if path == home or path.startswith(home + os.sep) else path


def load_state():
    try:
        with open(SHELF, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {"items": []}


def load():
    return load_state()["items"]


def save(items, taken=None):
    """`taken` is the set of paths the last grab took off the clipboard; kept as it is unless given."""
    state = {"items": items, "taken": load_state().get("taken", []) if taken is None else taken}
    os.makedirs(STATE_DIR, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=STATE_DIR, prefix=".shelf-")     # created 0600
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=1)
    os.replace(tmp, SHELF)


def describe(path):
    st = os.stat(path)
    is_dir = os.path.isdir(path)
    mime = "inode/directory" if is_dir else (mimetypes.guess_type(path)[0] or "application/octet-stream")
    return {"path": path, "name": os.path.basename(path), "size": st.st_size, "mtime": int(st.st_mtime),
            "mime": mime, "added": int(time.time())}


def kind(item):
    """The label a file is grouped under: its extension (up to 4 letters), DIR for a folder, FILE without one."""
    if item["mime"] == "inode/directory":
        return "DIR"
    return os.path.splitext(item["name"])[1][1:5].upper() or "FILE"


def view(item):
    return {**item, "rel": relative(item["path"]), "type": kind(item), "missing": not os.path.exists(item["path"])}


def add(paths):
    """Register the paths, newest batch first; a path already on the shelf is refreshed, not duplicated."""
    new = [describe(p) for p in paths]
    if new:
        have = {i["path"] for i in new}
        save(new + [i for i in load() if i["path"] not in have])
    return [view(i) for i in new]


def grab(paths, new):
    """Register what is on the clipboard, once per copy: the same files still sitting there are not taken again, so an
    item that was removed from the shelf stays removed until it is copied again."""
    taken = sorted(paths)
    if not paths or (not new and taken == load_state().get("taken")):
        return []
    add(paths)
    save(load(), taken)
    return paths


def copy(path):
    """The item's absolute path onto the clipboard, with no newline. Marked as taken, so the next grab does not read the
    shelf's own copy back in as a new file."""
    items = load()
    if path not in {i["path"] for i in items}:
        raise SystemExit("not on the shelf: " + path)
    save(items, [path])
    # wl-copy leaves a child behind to serve the clipboard; it must not hold our pipes open
    subprocess.run(["wl-copy", "--type", "text/plain"], input=path.encode("utf-8", errors="surrogateescape"),
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3, check=True)


def main(argv):
    """One command at a time: the shell runs these side by side (a copy can land while an item is being removed), and
    each one reads the shelf file and writes it back."""
    os.makedirs(STATE_DIR, exist_ok=True)
    with open(SHELF + ".lock", "w") as lock:             # close-on-exec: wl-copy's child does not keep it
        fcntl.flock(lock, fcntl.LOCK_EX)
        return run(argv)


def run(argv):
    cmd, args = (argv[0], argv[1:]) if argv else ("", [])
    if cmd == "grab" and args in ([], ["--new"]):
        types, source, paths = read_clipboard()
        out = {"added": grab(paths, bool(args)), "source": source, "types": types}
    elif cmd == "add" and args:
        paths = [os.path.abspath(os.path.expanduser(a)) for a in args]
        out = {"added": [i["path"] for i in add([p for p in paths if os.path.exists(p)])],
               "notFound": [p for p in paths if not os.path.exists(p)]}
    elif cmd == "list" and not args:
        out = {}
    elif cmd == "rm" and args:
        drop = {os.path.abspath(os.path.expanduser(a)) for a in args}
        save([i for i in load() if i["path"] not in drop])
        out = {}
    elif cmd == "copy" and len(args) == 1:
        copy(args[0])
        out = {}
    elif cmd == "clear" and not args:
        save([])
        out = {}
    else:
        print(__doc__, file=sys.stderr)
        return 2
    out["files"] = [view(i) for i in load()]      # always the whole shelf, newest first
    out["total"] = len(out["files"])
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
