#!/usr/bin/env python3
"""File mode of the QuickShell search (launcher/FileState.qml).

files.py roots                     places the tree starts from, plus partitions that could be mounted
files.py ls <dir> [--hidden]       one folder, folders first
files.py index [--hidden]          list every file into RAM ($XDG_RUNTIME_DIR), for search
files.py search <query> [--hidden]  fuzzy match (fzf) over that list: own files and drives first, then the system
files.py notes <dir> <query>       fuzzy match over the Markdown files under <dir> (pinning a quick note)
files.py drop                      forget the list
files.py trash <path>              one file, folder or link to the Trash (never deleted for good)
files.py rename <path> <name>      a new name in the same folder; never over an existing one
files.py move <path> <folder>      into another folder, across drives too; never over an existing one
Every command prints one line of JSON. Only names are read, never file contents (a move across drives copies them).
"""
import ctypes, errno, json, os, shutil, subprocess, sys

HOME = os.path.expanduser("~")
RUN = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}", "qs-files")
LS_MAX, HITS_MAX, SYSTEM_FILL, MIN_PARTITION = 400, 60, 30, 2 * 10**9
MOUNTABLE = {"ntfs", "ext4", "ext3", "btrfs", "xfs", "vfat", "exfat", "f2fs"}
NOISE = [".git"]
MARK = "\u2063"      # invisible: tells a drive's entries from a home folder of the same name
BUILD_JUNK = ["node_modules", "__pycache__", "venv"]     # skipped while hidden files are off
WINDOWS_OWN = ["$RECYCLE.BIN", "System Volume Information"]     # hidden on a Windows drive, though not dot-named


def size_text(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1000: return f"{n:.0f} {unit}"
        n /= 1000
    return f"{n:.1f} TB"


def mounts(findmnt):
    """Drives worth showing: every real mount that is not the system's own."""
    out = []
    for m in findmnt:
        t, fs = m.get("target") or "", m.get("fstype") or ""
        if t in ("/", "/home", "/boot", "/efi", "/boot/efi") or t.startswith(("/tmp/", "/var/", "/run/user/")) or "AppImage" in fs:
            continue
        out.append(t)
    return sorted(set(out))


def unmounted(blocks):
    out = []
    def walk(items):
        for b in items:
            walk(b.get("children") or [])
            if b.get("fstype") not in MOUNTABLE or any(b.get("mountpoints") or []) or (b.get("size") or 0) < MIN_PARTITION:
                continue
            out.append({"kind": "unmounted", "dev": b["path"], "name": b.get("label") or os.path.basename(b["path"]),
                        "sub": f"not mounted · {size_text(b['size'])} {b['fstype']} · Enter mounts it read-only"})
    walk(blocks)
    return out


def _json_of(*cmd):
    return json.loads(subprocess.run(cmd, capture_output=True, text=True, timeout=8).stdout or "{}")


def drives():
    found = mounts(_json_of("findmnt", "-J", "-l", "--real", "-o", "TARGET,FSTYPE").get("filesystems", []))
    gvfs = f"/run/user/{os.getuid()}/gvfs"      # phones and network shares opened through Nautilus
    if os.path.isdir(gvfs):
        found += [os.path.join(gvfs, n) for n in sorted(os.listdir(gvfs))]
    return found


def roots():
    out = [{"kind": "home", "name": "Home", "path": HOME}]
    out += [{"kind": "drive", "name": os.path.basename(d).capitalize() or d, "path": d, "sub": d} for d in drives()]
    out.append({"kind": "system", "name": "System", "path": "/", "sub": "/"})
    out += unmounted(_json_of("lsblk", "-J", "-b", "-o", "PATH,FSTYPE,LABEL,SIZE,MOUNTPOINTS").get("blockdevices", []))
    return out


def ls(folder, hidden):
    entries = []
    try:
        with os.scandir(folder) as it:
            for e in it:
                if not hidden and (e.name.startswith(".") or e.name in WINDOWS_OWN): continue
                try: is_dir = e.is_dir()
                except OSError: is_dir = False
                entries.append({"name": e.name, "path": os.path.join(folder, e.name), "isDir": is_dir})
    except OSError as err:
        return {"dir": folder, "entries": [], "more": 0, "error": err.strerror or "cannot be read"}
    entries.sort(key=lambda x: (not x["isDir"], x["name"].lower()))
    return {"dir": folder, "entries": entries[:LS_MAX], "more": max(0, len(entries) - LS_MAX), "error": ""}


def _list(root, label, hidden, extra=()):
    """Records "label + path below root", NUL ended: that is what the query is matched against, and it is turned back into a path."""
    cmd = ["fd", "-0", "--no-ignore", "--color", "never", "--base-directory", root, "--strip-cwd-prefix=always", *extra]
    if hidden: cmd.append("--hidden")
    for x in NOISE + ([] if hidden else BUILD_JUNK + WINDOWS_OWN): cmd += ["--exclude", x]
    try:
        raw = subprocess.run(cmd, capture_output=True, timeout=12).stdout
    except subprocess.TimeoutExpired as err:      # a slow phone or share: keep what arrived
        raw = (err.stdout or b"").rpartition(b"\0")[0]
    head = os.fsencode(label)
    return b"".join(head + p + b"\0" for p in raw.split(b"\0") if p)


def _file(part, hidden):
    return os.path.join(RUN, part + (".hidden" if hidden else ""))


def index(hidden, user_roots=None, system_root="/"):
    if user_roots is None:
        user_roots = [(HOME, "")] + [(d, os.path.basename(d) + MARK + "/") for d in drives() if not d.startswith(HOME + "/")]
    roots_of = {"user": dict((label, r) for r, label in user_roots), "system": {"": system_root}}
    parts = {"user": b"".join(_list(r, label, hidden) for r, label in user_roots),
             "system": _list(system_root, "", hidden, ["--one-file-system"]) if system_root else b""}
    os.makedirs(RUN, mode=0o700, exist_ok=True)     # only now: a "drop" of the previous list may have run during the listing
    for part, data in parts.items():
        for name, content in ((_file(part, hidden), data), (_file(part, hidden) + ".roots", json.dumps(roots_of[part]).encode())):
            tmp = name + f".{os.getpid()}"
            with open(tmp, "wb") as f: f.write(content)
            os.replace(tmp, name)
    return {"ok": True}


def _full(shown, roots_by_label):
    for label, root in roots_by_label.items():
        if label and shown.startswith(label): return os.path.join(root, shown[len(label):])
    return os.path.join(roots_by_label[""], shown)


def _match(part, query, hidden, limit):
    try:
        with open(_file(part, hidden) + ".roots") as f: roots_by_label = json.load(f)
        with open(_file(part, hidden), "rb") as f:
            p = subprocess.run(["fzf", "--read0", "--print0", "--scheme=path", f"--filter={query}"], stdin=f, capture_output=True, timeout=10)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []
    hits = []
    for rec in p.stdout.split(b"\0", limit)[:limit]:
        if not rec: continue
        shown = os.fsdecode(rec)
        path = _full(shown, roots_by_label).encode("utf-8", "replace").decode()
        is_dir = path.endswith("/")
        path = path.rstrip("/") or "/"
        hits.append({"name": os.path.basename(path), "path": path, "isDir": is_dir})
    return hits


def search(query, hidden):
    if not os.path.exists(_file("user", hidden)):
        return {"query": query, "ready": False, "hits": []}
    hits = _match("user", query, hidden, HITS_MAX)
    if len(hits) < SYSTEM_FILL:
        seen = {h["path"] for h in hits}
        hits += [h for h in _match("system", query, hidden, HITS_MAX - len(hits)) if h["path"] not in seen]
    return {"query": query, "ready": True, "hits": hits}


def notes(top, query):
    """Every .md file under `top` that matches, listed afresh: a vault is small, and none of it is lost to a hit limit."""
    listed = _list(top, "", False, ("--type", "f", "--extension", "md"))
    try:
        p = subprocess.run(["fzf", "--read0", "--print0", "--scheme=path", f"--filter={query}"], input=listed, capture_output=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return {"query": query, "ready": True, "hits": []}
    hits = []
    for rec in p.stdout.split(b"\0")[:HITS_MAX]:
        if not rec: continue
        path = os.path.join(top, os.fsdecode(rec)).encode("utf-8", "replace").decode()
        hits.append({"name": os.path.basename(path), "path": path, "isDir": False})
    return {"query": query, "ready": True, "hits": hits}


def _refused(path):
    """Why the shell must not trash, rename or move this entry, else None."""
    if not os.path.isabs(path): return "not a full path"
    if not os.path.lexists(path): return "it is already gone"
    # the folder it is in with links followed, the entry itself not: a link is handled as a link
    real = os.path.join(os.path.realpath(os.path.dirname(path)), os.path.basename(path))
    home = os.path.realpath(HOME)
    if real == home or home.startswith(real.rstrip("/") + "/"): return "that holds your home folder"
    if os.path.ismount(real): return "that is a whole drive"
    return None


def trash(path):
    """None once it is in the Trash, else why it stayed."""
    path = os.path.normpath(path)
    why = _refused(path)
    if why: return why
    done = subprocess.run(["gio", "trash", "--", path], capture_output=True, text=True)
    if done.returncode == 0: return None
    said = done.stderr.strip().splitlines()
    return said[-1].rsplit(": ", 1)[-1] if said else "the Trash refused it"


_libc = ctypes.CDLL(None, use_errno=True)


def _rename_noreplace(src, dst):
    """One drive only (EXDEV otherwise). The kernel refuses when dst exists, so nothing is ever replaced."""
    if _libc.renameat2(-100, os.fsencode(src), -100, os.fsencode(dst), 1) == 0: return     # AT_FDCWD, RENAME_NOREPLACE
    e = ctypes.get_errno()
    if e != errno.EINVAL: raise OSError(e, os.strerror(e))
    if os.path.lexists(dst): raise OSError(errno.EEXIST, "exists")      # a drive without that flag (FUSE, some network shares)
    os.rename(src, dst)


def _why(err):
    if err.errno == errno.EEXIST or err.errno == errno.ENOTEMPTY: return "that name is taken"
    return (err.strerror or "error").lower()


def rename(path, name):
    """(new path, None), or (None, why it kept its name)."""
    path = os.path.normpath(path)
    why = _refused(path)
    if why: return None, why
    name = name.strip()
    if name in ("", ".", "..") or "/" in name or "\0" in name: return None, "not a valid name"
    dst = os.path.join(os.path.dirname(path), name)
    if dst == path: return path, None
    try: _rename_noreplace(path, dst)
    except OSError as err: return None, _why(err)
    return dst, None


def move(path, folder):
    """(new path, None), or (None, why it stayed). Across drives it is copied first, and the original removed only after."""
    path, folder = os.path.normpath(path), os.path.normpath(folder)
    why = _refused(path)
    if why: return None, why
    if not os.path.isabs(folder) or not os.path.isdir(folder): return None, "that is not a folder"
    real_dir, real_to = os.path.realpath(os.path.dirname(path)), os.path.realpath(folder)
    if real_dir == real_to: return None, "it is already there"
    if os.path.isdir(path) and not os.path.islink(path):
        real = os.path.realpath(path)
        if real_to == real or real_to.startswith(real + "/"): return None, "a folder cannot go inside itself"
    dst = os.path.join(folder, os.path.basename(path))
    try:
        _rename_noreplace(path, dst)
        return dst, None
    except OSError as err:
        if err.errno != errno.EXDEV: return None, _why(err)
    if os.path.lexists(dst): return None, "that name is taken"
    try:
        if os.path.isdir(path) and not os.path.islink(path): shutil.copytree(path, dst, symlinks=True)
        else: shutil.copy2(path, dst, follow_symlinks=False)
    except OSError as err:
        return None, "copy failed, the original is untouched: " + (err.strerror or "error").lower()
    try:
        if os.path.isdir(path) and not os.path.islink(path): shutil.rmtree(path)
        else: os.unlink(path)
    except OSError as err:
        return None, "copied, but the original could not be removed: " + (err.strerror or "error").lower()
    return dst, None


def main(argv):
    hidden = "--hidden" in argv[1:]
    args = [a for a in argv if a != "--hidden"]
    cmd = args[0] if args else ""
    if cmd == "roots": out = roots()
    elif cmd == "ls" and len(args) == 2: out = ls(args[1], hidden)
    elif cmd == "index": out = index(hidden)
    elif cmd == "search" and len(args) == 2: out = search(args[1], hidden)
    elif cmd == "notes" and len(args) == 3: out = notes(args[1], args[2])
    elif cmd == "trash" and len(args) == 2:
        why = trash(args[1])
        if why:
            print(why, file=sys.stderr); return 1
        out = {"ok": True}
    elif cmd in ("rename", "move") and len(args) == 3:
        new, why = (rename if cmd == "rename" else move)(args[1], args[2])
        if why:
            print(why, file=sys.stderr); return 1
        out = {"path": new}
    elif cmd == "drop":
        shutil.rmtree(RUN, ignore_errors=True); out = {"ok": True}
    else:
        print(__doc__, file=sys.stderr); return 2
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
