#!/usr/bin/env python3
"""Quick notes for the shell's note editor (launcher/NoteState.qml).

notes.py list   FOLDER
notes.py new    FOLDER STEM BODY tag|plain     a new note STEM.md (or STEM-2.md) in FOLDER; BODY may be empty
notes.py create PATH TEXT tag|plain           a new note at exactly PATH (.md)
notes.py add    PATH TEXT                     TEXT at the end of an existing text file
notes.py stat   PATH                          what a typed path is: file, dir, new (a .md that can be made) or none
notes.py open   VAULT PATH                    the note PATH of the Obsidian vault VAULT in a new Obsidian tab

Prints JSON. `tag` gives a new note the quick notes frontmatter. Existing text is never rewritten: `add` puts the
new text at the end and, where a Markdown note has an `updated:` date, changes that date.
"""
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse

TASK = re.compile(r"^\s*[-*+] \[.\]( |$)")
STEM = re.compile(r"[a-z0-9]+(-[a-z0-9]+)*")
BIGGEST = 5 * 1024 * 1024     # larger than any note


def lines_of(text):
    """The typed text as lines: any kind of line break, no blank lines at either end."""
    lines = text.replace("\r\n", "\n").replace("\r", "\n").replace("\u2028", "\n").replace("\u2029", "\n").split("\n")
    while lines and not lines[0].strip():
        lines.pop(0)
    while lines and not lines[-1].strip():
        lines.pop()
    return lines


def split_frontmatter(content):
    """(frontmatter lines including both fences, body lines)."""
    lines = content.split("\n")
    if lines and lines[0].rstrip("\r") == "---":
        for i in range(1, len(lines)):
            if lines[i].rstrip("\r") == "---":
                return lines[: i + 1], lines[i + 1 :]
    return [], lines


def is_checklist(content):
    """A note that ends in a task item takes new lines as task items."""
    body = [l for l in split_frontmatter(content)[1] if l.strip()]
    return bool(body) and bool(TASK.match(body[-1]))


def as_task(line):
    if TASK.match(line):
        return line
    indent, rest = re.match(r"^(\s*)(.*)$", line).groups()
    rest = re.sub(r"^[-*+] ", "", rest)
    return f"{indent}- [ ] {rest}"


def appended(content, text, today):
    """The note's content with `text` at its end."""
    nl = "\r\n" if "\r\n" in content else "\n"
    checklist = is_checklist(content)
    front, body = split_frontmatter(content)
    front = [re.sub(r"^updated:[^\r]*", f"updated: {today}", l) for l in front]
    body = [l.rstrip("\r") for l in body]
    while body and not body[-1].strip():
        body.pop()
    new = lines_of(text)
    if checklist:
        body += [as_task(l) for l in new if l.strip()]
    else:
        if body:
            body.append("")
        body += new
    return nl.join([l.rstrip("\r") for l in front] + body) + nl


def new_note(text, today, tagged):
    front = ["---", "tags:", "  - domain/quick-notes", f"updated: {today}", "---"] if tagged else []
    lines = front + lines_of(text)
    return "\n".join(lines) + "\n" if lines else ""


def appended_plain(content, text):
    """For a file that is not Markdown: nothing in it changes, the lines go after it."""
    nl = "\r\n" if "\r\n" in content else "\n"
    gap = "" if content == "" or content.endswith("\n") else nl
    return content + gap + nl.join(lines_of(text)) + nl


def listing(folder):
    found = []
    for entry in os.scandir(folder):
        if entry.name.startswith(".") or not entry.name.endswith(".md") or not entry.is_file():
            continue
        with open(entry.path, encoding="utf-8", errors="replace", newline="") as f:
            content = f.read()
        found.append((entry.stat().st_mtime, {"file": entry.name, "name": entry.name[:-3], "checklist": is_checklist(content)}))
    return [note for _, note in sorted(found, key=lambda x: x[0], reverse=True)]


def write_new(path, content):
    with open(path, "x", encoding="utf-8", newline="") as f:
        f.write(content)


def create(folder, stem, body, today, tagged):
    if not STEM.fullmatch(stem):
        raise ValueError("bad file name")
    n = 1
    while True:
        name = f"{stem}.md" if n == 1 else f"{stem}-{n}.md"
        try:
            write_new(os.path.join(folder, name), new_note(body, today, tagged))
            return os.path.join(folder, name)
        except FileExistsError:
            n += 1


def create_at(path, text, today, tagged):
    if not os.path.isabs(path) or not path.endswith(".md"):
        raise ValueError("a new file needs a full path ending .md")
    if not lines_of(text):
        raise ValueError("nothing to save")
    try:
        write_new(path, new_note(text, today, tagged))
    except FileExistsError:
        raise ValueError("a file with that name is already there")
    return path


def add(path, text, today):
    if not os.path.isabs(path):
        raise ValueError("not a full path")
    if not lines_of(text):
        raise ValueError("nothing to save")
    real = os.path.realpath(path)     # a link stays a link: the file behind it gets the text
    if not os.path.exists(real):
        raise FileNotFoundError(path)
    if not os.path.isfile(real):
        raise ValueError("not a file")
    if not os.access(real, os.W_OK):
        raise ValueError("the file is read-only")
    if os.path.getsize(real) > BIGGEST:
        raise ValueError("the file is too big for a note")
    with open(real, "rb") as f:
        data = f.read()
    try:
        content = data.decode("utf-8")
    except UnicodeDecodeError:
        content = None
    if content is None or "\0" in content:
        raise ValueError("not a text file")
    result = appended(content, text, today) if real.lower().endswith(".md") else appended_plain(content, text)
    if result.startswith(content):     # nothing before the end changes: only append
        with open(real, "a", encoding="utf-8", newline="") as f:
            f.write(result[len(content):])
        return path
    handle, temp = tempfile.mkstemp(prefix=".note-", suffix=".tmp", dir=os.path.dirname(real))
    try:
        with open(handle, "w", encoding="utf-8", newline="") as f:
            f.write(result)
            f.flush()
            os.fsync(f.fileno())
        shutil.copymode(real, temp)
        os.replace(temp, real)
    finally:
        if os.path.exists(temp):
            os.remove(temp)
    return path


def kind(path):
    if os.path.isdir(path):
        return "dir"
    if os.path.isfile(path):
        return "file"
    if path.endswith(".md") and os.path.basename(path) != ".md" and not os.path.exists(path) and os.path.isdir(os.path.dirname(path)):
        return "new"
    return "none"


OBSIDIAN = os.path.expanduser("~/.local/bin/obsidian")     # asks for face / password before a cold start


def obsidian_link(vault, path):
    """The obsidian:// link that opens `path` in a new tab of the vault in `vault`."""
    vault, path = os.path.normpath(vault), os.path.normpath(path)
    if not path.startswith(vault + os.sep) or not path.lower().endswith(".md"):
        raise ValueError("only notes in the vault open in Obsidian")
    if not os.path.isfile(path):
        raise FileNotFoundError(path)
    quote = lambda s: urllib.parse.quote(s, safe="")
    return f"obsidian://open?vault={quote(os.path.basename(vault))}&file={quote(os.path.relpath(path, vault))}&paneType=tab"


def open_note(vault, path):
    link = obsidian_link(vault, path)
    # an open Obsidian does not bring itself forward: go to its window first. Closed, its new window takes the focus
    windows = json.loads(subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True).stdout or "[]")
    for w in windows:
        if w.get("class") == "obsidian":
            subprocess.run(["hyprctl", "dispatch", f'hl.dsp.focus({{ window = "address:{w["address"]}" }})'], capture_output=True)
            break
    subprocess.Popen([OBSIDIAN, link], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)
    return path


def main(argv):
    today = datetime.date.today().isoformat()
    try:
        if len(argv) == 2 and argv[0] == "list":
            out = listing(argv[1])
        elif len(argv) == 2 and argv[0] == "stat":
            out = {"path": argv[1], "kind": kind(argv[1])}
        elif len(argv) == 5 and argv[0] == "new":
            out = {"path": create(argv[1], argv[2], argv[3], today, argv[4] == "tag")}
        elif len(argv) == 4 and argv[0] == "create":
            out = {"path": create_at(argv[1], argv[2], today, argv[3] == "tag")}
        elif len(argv) == 3 and argv[0] == "open":
            try:
                out = {"path": open_note(argv[1], argv[2])}
            except (OSError, ValueError) as e:     # the panel is closed by now: say it as a notification
                why = "the note is gone" if isinstance(e, FileNotFoundError) else str(e)
                subprocess.run(["notify-send", "-a", "Quick notes", "Not opened", why])
                raise
        elif len(argv) == 3 and argv[0] == "add":
            out = {"path": add(argv[1], argv[2], today)}
        else:
            raise ValueError("bad arguments")
    except FileNotFoundError:
        print("the file or folder is gone", file=sys.stderr)
        return 1
    except (OSError, ValueError) as e:
        print(getattr(e, "strerror", None) or str(e), file=sys.stderr)
        return 1
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
