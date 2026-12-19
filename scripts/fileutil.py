#!/usr/bin/env python3
"""File converter for the notch shelf. Runs the catalog in config/fileutil/tools/*.toml; never changes the original.

fileutil.py tools                 every conversion in the catalog and whether its program is installed
fileutil.py list PATH             the conversions that fit this file
fileutil.py run ID PATH [--shelve]  convert PATH; the result lands next to it and never replaces a file

Every command prints one JSON object. Converters run in bubblewrap: no network, no home folder, the input read-only,
one private folder to write in. Nothing is ever installed; a missing program is reported with its pacman line.
"""
import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import tomllib

HERE = os.path.dirname(os.path.realpath(__file__))
CATALOG = os.path.join(HERE, "..", "config", "fileutil", "tools")
TIMEOUT = 120
PLACEHOLDERS = {"in", "out", "outdir", "profile", "infmt", "output"}
INFMT = {"jpg": "jpeg", "tif": "tiff", "heif": "heic"}
BWRAP = {"binary": "bwrap", "package": "bubblewrap", "repo": "extra"}


def missing(req):
    if shutil.which(req["binary"]):
        return None
    return {**req, "pacman": f"sudo pacman -S {req['package']}"}


def load_catalog():
    tools, broken = [], []
    for name in sorted(os.listdir(CATALOG)) if os.path.isdir(CATALOG) else []:
        if not name.endswith(".toml"):
            continue
        try:
            with open(os.path.join(CATALOG, name), "rb") as f:
                t = tomllib.load(f)
            assert re.fullmatch(r"[a-z0-9-]+", t["id"]) and t["id"] + ".toml" == name, "id must match the file name"
            assert isinstance(t["label"], str) and isinstance(t["description"], str)
            assert t["accepts"] and all(isinstance(a, str) and a == a.lower() for a in t["accepts"]), "accepts"
            assert re.fullmatch(r"[a-z0-9]+", t["output"]), "output"
            assert t["command"] and all(isinstance(a, str) for a in t["command"]), "command"
            used = {m for a in t["command"] for m in re.findall(r"\{(\w+)\}", a)}
            assert used <= PLACEHOLDERS, f"unknown placeholder {sorted(used - PLACEHOLDERS)}"
            assert {"binary", "package", "repo"} <= set(t["requires"]) and t["command"][0] == t["requires"]["binary"], "requires"
            tools.append(t)
        except Exception as e:
            broken.append({"file": name, "error": str(e) or type(e).__name__})
    return tools, broken


def ext_of(path):
    return os.path.splitext(path)[1][1:].lower()


def describe(t):
    return {"id": t["id"], "label": t["label"], "description": t["description"], "accepts": t["accepts"],
            "output": t["output"], "missing": missing(t["requires"])}


def final_path(src, ext):
    """Next to the source, never over an existing file: name.ext, then name-1.ext, name-2.ext ..."""
    stem = os.path.splitext(src)[0]
    return [f"{stem}.{ext}"] + [f"{stem}-{n}.{ext}" for n in range(1, 1000)]


def sandbox(work, src, ext):
    """bubblewrap argv prefix. The input appears at /fileutil/in/input.<ext>, so the real path never reaches the converter's argv."""
    a = ["bwrap", "--unshare-all", "--die-with-parent", "--new-session", "--clearenv",
         "--setenv", "PATH", "/usr/bin", "--setenv", "HOME", "/fileutil/home", "--setenv", "LANG", "C.UTF-8",
         "--setenv", "TMPDIR", "/tmp",
         "--ro-bind", "/usr", "/usr", "--symlink", "usr/bin", "/bin", "--symlink", "usr/bin", "/sbin",
         "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib", "/lib64", "--ro-bind", "/etc", "/etc",
         "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp"]
    for extra in ("/opt", os.path.expanduser("~/.local/share/fonts"), os.path.expanduser("~/.fonts")):
        if os.path.isdir(extra):
            a += ["--ro-bind", extra, extra]
    for d in ("out", "profile", "home"):
        a += ["--bind", os.path.join(work, d), f"/fileutil/{d}"]
    return a + ["--ro-bind", src, f"/fileutil/in/input.{ext}", "--chdir", "/fileutil/out", "--"]


def plain_output(path):
    """The converter's output, only if it is a plain, non-empty file in the work folder. The converter is untrusted (it parses an untrusted file)
    and could plant a symlink named like its output that points at a private file; this program, outside the sandbox, would then link or copy
    that file next to the document. lstat does not follow it."""
    try:
        st = os.lstat(path)
    except OSError:
        return False
    return stat.S_ISREG(st.st_mode) and st.st_size > 0


def run(tid, src, shelve):
    tools, _ = load_catalog()
    tool = next((t for t in tools if t["id"] == tid), None)
    if not tool:
        return {"ok": False, "error": f"no such conversion: {tid}"}
    if not os.path.isfile(src):
        return {"ok": False, "error": "not a file: " + src}
    ext = ext_of(src)
    if ext not in tool["accepts"]:
        return {"ok": False, "error": f".{ext or '(none)'} files are not accepted by {tool['label']}"}
    for req in (tool["requires"], BWRAP):
        m = missing(req)
        if m:
            return {"ok": False, "error": f"{m['binary']} is not installed", "missing": m}
    dest = os.path.dirname(src)
    if not os.access(dest, os.W_OK):
        return {"ok": False, "error": "cannot write in " + dest}
    work = tempfile.mkdtemp(prefix=".fileutil-", dir=dest)
    try:
        for d in ("out", "profile", "home"):
            os.mkdir(os.path.join(work, d))
        fill = {"in": f"/fileutil/in/input.{ext}", "out": f"/fileutil/out/input.{tool['output']}", "outdir": "/fileutil/out",
                "profile": "/fileutil/profile", "infmt": INFMT.get(ext, ext), "output": tool["output"]}
        argv = [re.sub(r"\{(\w+)\}", lambda m: fill[m.group(1)], a) for a in tool["command"]]
        shown = shlex.join(argv)
        t0 = time.time()
        try:
            r = subprocess.run(sandbox(work, src, ext) + argv, stdin=subprocess.DEVNULL, capture_output=True, timeout=TIMEOUT)
        except subprocess.TimeoutExpired:
            return {"ok": False, "error": f"stopped after {TIMEOUT} s", "command": shown}
        made = os.path.join(work, "out", f"input.{tool['output']}")
        if r.returncode != 0 or not plain_output(made):
            err = r.stderr.decode("utf-8", "replace").strip()[-600:] or f"exit {r.returncode}, no output file"
            return {"ok": False, "error": err, "command": shown}
        for cand in final_path(src, tool["output"]):
            try:
                os.link(made, cand, follow_symlinks=False)      # fails if the name is taken: nothing is replaced; never follows a link
                break
            except FileExistsError:
                continue
            except OSError:                             # no hard links here (FAT, some network mounts): copy into a file that must be new
                try:
                    fd = os.open(made, os.O_RDONLY | os.O_NOFOLLOW)
                    with os.fdopen(fd, "rb") as src_f, open(cand, "xb") as dst:
                        if not stat.S_ISREG(os.fstat(src_f.fileno()).st_mode):
                            raise OSError("output is not a plain file")
                        shutil.copyfileobj(src_f, dst)
                    break
                except FileExistsError:
                    continue
                except OSError as e:
                    return {"ok": False, "error": str(e), "command": shown}
        else:
            return {"ok": False, "error": "no free output name", "command": shown}
        out = {"ok": True, "output": cand, "action": tid, "command": shown, "seconds": round(time.time() - t0, 2),
               "sandbox": "no network, no home folder, input read-only"}
        if shelve:
            subprocess.run([sys.executable, os.path.join(HERE, "shelf.py"), "add", cand], stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=10)
        return out
    finally:
        shutil.rmtree(work, ignore_errors=True)


def main(argv):
    cmd, args = (argv[0], argv[1:]) if argv else ("", [])
    if cmd == "tools" and not args:
        tools, broken = load_catalog()
        out = {"tools": [describe(t) for t in tools], "broken": broken, "sandbox": missing(BWRAP)}
    elif cmd == "list" and len(args) == 1:
        tools, broken = load_catalog()
        path = os.path.abspath(os.path.expanduser(args[0]))
        out = {"path": path, "ext": ext_of(path), "exists": os.path.isfile(path), "broken": broken,
               "actions": sorted((describe(t) for t in tools if ext_of(path) in t["accepts"]), key=lambda a: (a["output"] != "pdf", a["label"])) if os.path.isfile(path) else []}
    elif cmd == "run" and len(args) in (2, 3) and (len(args) == 2 or args[2] == "--shelve"):
        out = run(args[0], os.path.abspath(os.path.expanduser(args[1])), len(args) == 3)
    else:
        print(__doc__, file=sys.stderr)
        return 2
    print(json.dumps(out, ensure_ascii=False))
    return 0 if out.get("ok", True) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
