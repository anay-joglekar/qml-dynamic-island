#!/usr/bin/env python3
"""Which launcher apps have an update? Prints {desktop-id: {pkg, src, old, new}}. Installs nothing."""
import glob, json, os, re, shlex, shutil, subprocess

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "hyprshell", "app-updates.json")
SYSTEM_DIRS = ["/usr/share/applications", "/usr/local/share/applications"]
FLATPAK_DIRS = ["/var/lib/flatpak/exports/share/applications", HOME + "/.local/share/flatpak/exports/share/applications"]
USER_DIR = HOME + "/.local/share/applications"
GENERIC = {"sh", "bash", "zsh", "fish", "env", "python", "python3", "kitty", "flatpak", "xdg-open", "pkexec", "gtk-launch"}


def run(cmd, timeout=90):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env={**os.environ, "LC_ALL": "C"})
    except (OSError, subprocess.TimeoutExpired):
        return None


def versions(text):
    """'pkg 1.0-1 -> 1.1-1' lines, as checkupdates and yay -Qua print them."""
    out = {}
    for line in text.splitlines():
        m = re.match(r"^(\S+) (\S+) -> (\S+)", line)
        if m and "[ignored]" not in line:
            out[m[1]] = [m[2], m[3]]
    return out


def check(src):
    """The pending updates of one source, or None if the check itself failed."""
    if src == "repo":
        r = run(["checkupdates", "--nocolor"])          # 2 = nothing to update; uses its own database copy
        return versions(r.stdout) if r and r.returncode in (0, 2) else None
    if src == "aur":
        r = run(["yay", "-Qua", "--color", "never"])     # 1 and silent = nothing to update
        if not r or (r.returncode != 0 and r.stderr.strip()):
            return None
        return versions(r.stdout)
    if not shutil.which("flatpak"):
        return {}
    r = run(["flatpak", "remote-ls", "--updates", "--app", "--columns=application,version"])
    if not r or r.returncode != 0:
        return None
    rows = [l.split("\t") for l in r.stdout.splitlines() if l.strip()]
    return {c[0]: ["", c[1] if len(c) > 1 else ""] for c in rows}


def desktop_exec(path):
    main = False
    try:
        for line in open(path, encoding="utf-8", errors="replace"):
            line = line.strip()
            if line.startswith("["):
                main = line == "[Desktop Entry]"
            elif main and line.startswith("Exec="):
                return line[5:]
    except OSError:
        pass
    return ""


def binary(exec_line):
    """(path of the program an Exec line runs, or None; True if it is something of the author's own outside pacman)."""
    try:
        words = shlex.split(exec_line)
    except ValueError:
        return None, False
    while words and (words[0] == "env" or re.match(r"^\w+=", words[0])):
        words = words[1:]
    if not words or any(w.startswith(("--app-id=", "--app=")) for w in words):
        return None, bool(words)                          # a web app: the browser's updates are not its own
    if os.path.basename(words[0]) in GENERIC:
        return None, False
    found = shutil.which(words[0])
    if not found:
        return None, False
    path = os.path.realpath(found)
    if not path.startswith(HOME + "/"):
        return path, False
    try:                                                  # a wrapper such as brave-guard: follow its exec line
        m = re.search(r"^exec (/usr/\S+)", open(path, encoding="utf-8").read(), re.M)
    except (OSError, UnicodeDecodeError):
        m = None
    return (os.path.realpath(m[1]), False) if m else (None, True)


def main():
    try:
        old = json.load(open(CACHE))
    except (OSError, ValueError):
        old = {}
    found = {}
    for src in ("repo", "aur", "flatpak"):
        now = check(src)
        found[src] = old.get(src, {}) if now is None else now     # offline: keep what was known
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "w") as f:
        json.dump(found, f)

    owner = {}                                            # file -> package, for the packages with an update only
    pkgs = sorted(set(found["repo"]) | set(found["aur"]))
    if pkgs:
        r = run(["pacman", "-Ql", "--"] + pkgs)
        for line in (r.stdout if r else "").splitlines():
            pkg, _, path = line.partition(" ")
            owner[path] = pkg

    entries = {}                                          # later directories override, as in list-apps.py
    for d in SYSTEM_DIRS + FLATPAK_DIRS + [USER_DIR]:
        for path in glob.glob(d + "/*.desktop"):
            entries[os.path.basename(path)[:-8]] = path

    result = {}
    for app, path in entries.items():
        if path.rsplit("/", 1)[0] in FLATPAK_DIRS:
            if app in found["flatpak"]:
                o, n = found["flatpak"][app]
                result[app] = {"pkg": app, "src": "flatpak", "old": o, "new": n}
            continue
        prog, own = binary(desktop_exec(path))
        if own:
            continue
        pkg = next((owner[d + "/" + app + ".desktop"] for d in SYSTEM_DIRS if d + "/" + app + ".desktop" in owner), None)
        pkg = pkg or (owner.get(prog) if prog else None)
        if pkg:
            src = "repo" if pkg in found["repo"] else "aur"
            o, n = found[src][pkg]
            result[app] = {"pkg": pkg, "src": src, "old": o, "new": n}
    print(json.dumps(result))


main()
