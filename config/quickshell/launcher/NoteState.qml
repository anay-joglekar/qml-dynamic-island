pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "notes.js" as Notes
import "files.js" as Files

// The quick note panel of the search ("write" mode): the pinned notes, the editor with its draft and where that can go,
// and saving it (scripts/notes.py).
// LauncherState turns `active` on while the editor is on screen. The draft lives in memory only.
Singleton {
    id: root

    readonly property string folder: "__HOME__/notes/06-quick-notes"
    readonly property string script: "__HOME__/hyprshell/scripts/notes.py"
    readonly property string vault: "__HOME__/notes"     // the Obsidian vault
    property var pins: []            // the file search's pins (LauncherState binds them); the vault's notes among them are listed here

    property bool active: false
    // "list": the pinned notes under the plus; "edit": typing, nothing around the text but its buttons
    property string page: "list"
    property int head: 1             // list page: 1 the plus is picked, 2 the search icon, 0 a note
    property int field: 0            // edit page, Tab: 0 the text, 1 where it goes, 2 Cancel, 3 save
    property string draft: ""
    // cursor and selection of the hidden editor (LauncherInputCapture), for the one drawn in the island
    property int cursor: 0
    property int selStart: 0
    property int selEnd: 0
    property real textWidth: 300     // the drawn editor's width: the hidden one wraps the same, so Up / Down agree
    property var notes: []
    property string error: ""
    property bool saved: false       // the draft is on disk; it stays on screen until the editor is next opened

    readonly property bool saving: _save.running
    readonly property string stem: Notes.stem(draft)
    readonly property int titleEnd: Notes.titleEnd(draft)
    readonly property var rows: Notes.rows(notes, target ? Object.assign({ where: _short(Files.parent(target.path)) }, target) : null,
        pins.filter(p => !p.isDir && Notes.inVault(p.path, vault)).map(p => ({ path: p.path, where: _short(Files.parent(p.path)) })), folder)

    // where the text goes: the place picked in the file search, else a new note in the quick notes folder
    readonly property var dest: rows[0]
    readonly property string destLabel: !dest.chosen || dest.isDir && dest.path === folder ? "Quick notes"
        : dest.isDir ? Notes.baseName(dest.path) : dest.name.replace(/\.md$/i, "")
    readonly property var pinnedRows: rows.filter(r => r.pinned)
    readonly property var shownRows: page === "list" ? pinnedRows : []
    readonly property int rowsOnShow: page === "edit" ? 1 : Math.max(1, Math.min(6, shownRows.length))
    function list() { page = "list"; head = 1; field = 0; }
    function edit() { page = "edit"; field = 0; error = ""; }
    function cancel() { clear(); list(); }

    // ── a place chosen in the finder; null: the quick notes folder ──
    property var target: null        // { path, isDir, create }
    property bool _chosen: false
    property string finderQuery: ""  // where the finder was left, to go back there
    property var pickRequest: null   // how the finder's query reads, while it is choosing for the note
    property var _typed: null        // what the path typed there is: { path, kind }
    readonly property string typedPath: Notes.typedPath(pickRequest)
    readonly property var pickRow: {
        var r = Notes.pickRow(pickRequest, _typed);
        return r ? Object.assign(r, { sub: _short(r.isDir ? r.path : Files.parent(r.path)) }) : null;
    }
    function _short(p) { return Files.where(p, "__HOME__", []); }
    function choose(place) { target = place; _chosen = true; error = ""; }
    function fileOf(row) { return row.path || folder + "/" + row.file; }
    // the quick note a row stands for: what Delete sends to the Trash. A pinned note from elsewhere is not one
    function pathOf(row) {
        if (!row || row.isNew || row.chosen) return "";
        var p = fileOf(row);
        return Files.parent(p) === folder ? p : "";
    }
    // the existing note of the vault a row stands for, "" for the rest: what can be pinned and opened in Obsidian
    function openPathOf(row) {
        if (!row || row.type !== "note" || row.isNew || row.create) return "";
        var p = fileOf(row);
        return Notes.inVault(p, vault) ? p : "";
    }
    function removed(path) {             // it went to the Trash
        notes = notes.filter(n => !Files.under(folder + "/" + n.file, path));
        if (target && Files.under(target.path, path)) { target = null; _chosen = false; }
        if (active) _list.running = true;
    }
    onTypedPathChanged: if (typedPath !== "") _statSoon.restart()
    Timer { id: _statSoon; interval: 60; onTriggered: { if (_stat.running || root.typedPath === "") return; _stat.asked = root.typedPath; _stat.running = true; } }
    Process {
        id: _stat
        property string asked: ""
        command: ["python3", root.script, "stat", asked]
        stdout: StdioCollector { onStreamFinished: { try { root._typed = JSON.parse(text); } catch (e) {} } }
        onRunningChanged: if (!running && root.typedPath !== "" && root.typedPath !== asked) _statSoon.restart()
    }

    signal done()

    onActiveChanged: {
        if (!active) return;
        if (saved) clear();
        if (!_chosen && draft.trim() === "") target = null;     // a fresh note goes to quick notes again
        _chosen = false;
        error = "";
        list();
        _list.running = true;
    }
    onDraftChanged: error = ""

    function clear() { draft = ""; cursor = 0; selStart = 0; selEnd = 0; saved = false; target = null; finderQuery = ""; field = 0; }
    // text that arrived with the two spaces (pasted into the search)
    function take(text) {
        if (text === "") return;
        if (saved) clear();
        draft += text; cursor = draft.length;
        edit();
    }
    function save(row) {
        if (!row || saving || saved || draft.trim() === "") return;
        error = "";
        var into = row.chosen ? row.path : folder;
        var tag = dir => dir === folder ? "tag" : "plain";     // the frontmatter belongs to the quick notes folder
        var args = row.chosen && row.create ? ["create", row.path, draft, tag(Files.parent(row.path))]
                 : row.isNew ? ["new", into, stem, Notes.body(draft), tag(into)]
                 : ["add", fileOf(row), draft];
        _save.command = ["python3", script].concat(args);
        _save.running = true;
    }

    Process {
        id: _list
        command: ["python3", root.script, "list", root.folder]
        stdout: StdioCollector {
            onStreamFinished: { try { root.notes = JSON.parse(text); } catch (e) { console.warn("quick notes:", e); } }
        }
    }
    Process {
        id: _save
        stdout: StdioCollector {}
        stderr: StdioCollector { id: _saveErr; waitForEnd: true }
        onExited: (code) => {
            if (code !== 0) { root.error = "not saved: " + (_saveErr.text.trim().split("\n").pop() || "error " + code); return; }
            root.saved = true;
            root.done();
        }
    }
}
