.pragma library

// Quick notes: the pure parts (launcher/NoteState.qml). scripts/notes.py does the reading and writing.

// The first line names a new note: "Call the lab!" -> "call-the-lab". `whole`: the name carries all of it, so the
// line can be left out of the file; a line too long, with a link, or with letters a name drops, stays in the text.
function _title(text) {
    var lines = String(text).split(/\r\n|[\n\r\u2028\u2029]/);
    var at = 0;
    while (at < lines.length && lines[at].trim() === "") at++;
    if (at === lines.length) return { lines: lines, at: -1, stem: "", whole: false };
    var bare = lines[at].replace(/^\s*(?:[-*+]\s+(?:\[.\]\s*)?|#+\s*)/, "").normalize("NFKD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    var s = bare.replace(/['\u2019]/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
    var whole = bare.indexOf("://") < 0 && !/[^\x00-\x7f\u2013\u2014\u2018\u2019\u201c\u201d\u2026]/.test(bare);
    if (s.length > 80) {
        var cut = s.slice(0, 81).lastIndexOf("-");
        s = s.slice(0, cut > 24 ? cut : 80).replace(/-+$/, "");
        whole = false;
    }
    if (s === "") { s = "note"; whole = false; }
    return { lines: lines, at: at, stem: s, whole: whole };
}

function stem(text) { return _title(text).stem; }

// Where the title line of a draft ends (its line break), -1 while there is no second line
function titleEnd(text) {
    var m = /^\s*\S[^\n\r\u2028\u2029]*/.exec(String(text));
    return m && m[0].length < String(text).length ? m[0].length : -1;
}

// What goes inside a new note named from its first line: everything but that line
function body(text) {
    var t = _title(text);
    if (!t.whole) return String(text);
    var rest = t.lines.slice(t.at + 1);
    while (rest.length && rest[0].trim() === "") rest.shift();
    return rest.join("\n");
}

function baseName(path) { return String(path).replace(/\/+$/, "").split("/").pop() || "/"; }

// ── choosing a place in the finder (`req`: how its query reads, files.js) ──
// the whole path being typed, "" while there is none
function typedPath(req) {
    if (!req || req.kind !== "folder" || !req.frag || req.frag === "." || req.frag === "..") return "";
    return (req.base === "/" ? "" : req.base) + "/" + req.frag;
}

// the row the finder puts first: the folder on show, or the typed path once `typed` ({path, kind}) says what it is
function pickRow(req, typed) {
    if (!req || req.kind !== "folder") return null;
    if (!req.frag) return { type: "pick", name: "New note here", path: req.base, isDir: true };
    var path = typedPath(req);
    if (!typed || path === "" || typed.path !== path) return null;
    if (typed.kind === "file") return { type: "pick", name: "Add to " + req.frag, path: path, isDir: false };
    if (typed.kind === "dir") return { type: "pick", name: "New note in " + req.frag, path: path, isDir: true };
    if (typed.kind === "new") return { type: "pick", name: "Create " + req.frag, path: path, isDir: false, create: true };
    return null;
}

// a Markdown file inside the vault: what can be pinned to the list and opened in Obsidian
function inVault(path, vault) { return String(path).indexOf(vault + "/") === 0 && /\.md$/i.test(path); }

// Where the text can go: the place chosen in the finder if any, a new quick note, the pinned notes (`pins`:
// [{ path, where }]), then the other notes of the folder as listed (most recently changed first)
function rows(notes, target, pins, folder) {
    var listed = {};
    notes.forEach(function (n) { listed[folder + "/" + n.file] = n; });
    var taken = {};
    var pinned = (pins || []).map(function (p) {
        var n = listed[p.path];
        taken[p.path] = true;
        return { type: "note", isNew: false, pinned: true, path: p.path, name: baseName(p.path).replace(/\.md$/i, ""),
                 checklist: !!(n && n.checklist), sub: n ? "" : p.where };
    });
    var others = notes.filter(function (n) { return !taken[folder + "/" + n.file]; }).map(function (n) {
        return { type: "note", isNew: false, file: n.file, name: n.name, checklist: !!n.checklist, sub: "" };
    });
    var list = [{ type: "note", isNew: true, name: "New note", sub: "" }].concat(pinned, others);
    if (target)
        list.unshift({ type: "note", chosen: true, isNew: !!target.isDir, isDir: !!target.isDir, create: !!target.create, path: target.path,
                       name: (target.isDir ? "New note in " : target.create ? "Create " : "Add to ") + baseName(target.path),
                       sub: target.isDir ? "" : target.where || "" });
    return list;
}
