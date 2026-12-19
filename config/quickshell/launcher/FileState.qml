pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "files.js" as Files

// File mode of the Super+Space search: a tree of the whole device and a fuzzy search over it (scripts/files.py; rows built by
// files.js). LauncherState turns `active` on while the mode is on screen. The file list lives in RAM only for that long.
Singleton {
    id: root

    readonly property string home: "__HOME__"
    readonly property string script: "__HOME__/hyprshell/scripts/files.py"

    // pins come first in the tree; these until the author pins or unpins something (LauncherState keeps the list)
    readonly property var defaultPins: [
        { name: "notes", path: "__HOME__/notes", isDir: true },
        { name: "Documents",  path: "__HOME__/Documents",  isDir: true },
        { name: "Downloads",   path: home + "/Downloads",                    isDir: true },
        { name: "Home",        path: home,                                   isDir: true }
    ]
    property var pins: []
    function isPinned(path) { return pins.some(p => p.path === path); }

    property bool active: false
    property string query: ""
    property var recents: []
    property var pickRow: null       // set while the finder is choosing a place for a quick note
    property string scope: ""        // set while it looks for a note to pin: only the Markdown files under this folder
    onScopeChanged: { openKeys = ({}); hits = []; hitsFor = ""; if (request.kind === "search") _searchSoon.restart(); }
    property bool hidden: false
    property var openKeys: ({})
    property var kids: ({})          // folder -> { entries, more, error }
    property var places: []
    property var hits: []
    property string hitsFor: ""      // the query `hits` answers
    property string revealKey: ""    // the folder just opened: the view brings its contents in

    signal fresh()                   // the hits now answer the query
    signal mounted(string path)

    readonly property var request: Files.readQuery(query, home)
    readonly property bool stale: request.kind === "search" && hitsFor !== request.q
    readonly property var _built: Files.build(request, {
        home: home, pins: pins.map(p => ({ name: p.name, path: p.path, isDir: !!p.isDir })), recents: recents.map(r => ({ name: r.name, path: r.path, isDir: !!r.isDir })), open: openKeys, kids: kids, hits: hits, pickRow: pickRow, scope: scope,
        roots: places.length ? places.map(_place) : [{ name: "Home", path: home, isDir: true }] })
    readonly property var rows: _built.rows
    readonly property bool busy: active && (stale || _ls.running || _places.running || _built.missing.length > 0)

    function _place(p) {
        return p.kind === "unmounted" ? { type: "mount", name: p.name, path: "dev:" + p.dev, dev: p.dev, isDir: false, sub: p.sub }
                                      : { name: p.name, path: p.path, isDir: true, sub: p.sub || "" };
    }
    function _flags() { return hidden ? ["--hidden"] : []; }

    onActiveChanged: {
        if (active) {
            openKeys = ({}); kids = ({}); hits = []; hitsFor = ""; revealKey = "";
            _places.running = true;
            _reindex();
            _searchSoon.restart();
        } else {
            _index.running = false;
            Quickshell.execDetached(["python3", script, "drop"]);
        }
    }
    onRequestChanged: { revealKey = ""; if (request.kind !== "search") { hits = []; hitsFor = ""; } else _searchSoon.restart(); }
    on_BuiltChanged: Qt.callLater(_pump)

    function toggleHidden() {
        hidden = !hidden;
        kids = ({}); hits = []; hitsFor = "";
        _reindex();
    }

    // Shift+Enter on row i -> the row to select afterwards, -1 when there is nothing to open or close
    function toggle(i) {
        var t = Files.toggleAt(rows, i);
        if (!t) return -1;
        var next = Object.assign({}, openKeys);
        if (t.open) next[t.key] = true;
        else delete next[t.key];
        revealKey = t.open ? t.key : "";
        openKeys = next;
        return Math.max(0, Files.indexOfKey(rows, t.key));
    }
    function closeBranch(i) {            // -> the row of the folder that closed, -1 if there was none
        var key = Files.branchOf(rows, i);
        if (key === "") return -1;
        var next = Object.assign({}, openKeys);
        delete next[key];
        revealKey = ""; openKeys = next;
        return Math.max(0, Files.indexOfKey(rows, key));
    }
    function closeAll() { revealKey = ""; openKeys = ({}); }
    function up() {                      // from a folder view; null elsewhere
        if (request.kind !== "folder") return null;
        return Files.upFrom(request.base, scope !== "" ? [scope] : pins.concat(places.filter(p => p.path)).map(p => p.path));
    }
    function revealIndex(page) { return revealKey === "" ? -1 : Files.lastBelow(rows, revealKey, page); }

    function removed(path) {             // it went to the Trash: out of what is on show, and out of the search's list
        var next = {};
        for (var dir in kids)
            if (!Files.under(dir, path)) next[dir] = Object.assign({}, kids[dir], { entries: Files.without(kids[dir].entries, path) });
        revealKey = "";
        kids = next;
        hits = Files.without(hits, path);
        if (active) _reindex();
    }
    // renamed or moved: the listings, the open folders and the search hits follow it, with no listing afresh
    function moved(from, to, isDir) {
        var into = Files.parent(to), next = {}, open = {};
        var shown = hidden || Files.base(to).charAt(0) !== ".";
        for (var dir in kids) {
            var list = kids[dir];
            var entries = Files.under(dir, from) ? Files.follow(list.entries, from, to) : Files.without(list.entries, from);
            if (dir === into && shown) entries = Files.sorted(entries.concat([{ name: Files.base(to), path: to, isDir: !!isDir }]));
            next[Files.repath(dir, from, to)] = Object.assign({}, list, { entries: entries });
        }
        for (var key in openKeys) open[Files.rekey(key, from, to)] = true;
        revealKey = "";
        kids = next;
        openKeys = open;
        hits = Files.follow(hits, from, to);
        if (active) _reindex();
    }

    // ── listing ──────────────────────────────────────────────────────────
    Process {
        id: _places
        command: ["python3", root.script, "roots"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.places = JSON.parse(text); } catch (e) { console.warn("file places:", e); } }
        }
    }
    function _pump() {
        if (!active || _ls.running || _built.missing.length === 0) return;
        _ls.folder = _built.missing[0];
        _ls.withHidden = hidden;
        _ls.running = true;
    }
    Process {
        id: _ls
        property string folder: ""
        property bool withHidden: false
        command: ["python3", root.script, "ls", folder].concat(withHidden ? ["--hidden"] : [])
        stdout: StdioCollector {
            onStreamFinished: {
                var list;
                try { list = JSON.parse(text); }
                catch (e) { list = { entries: [], more: 0, error: "cannot be read" }; }
                if (_ls.withHidden !== root.hidden) return;
                var next = Object.assign({}, root.kids);
                next[_ls.folder] = list;
                root.kids = next;
            }
        }
        onRunningChanged: if (!running) Qt.callLater(root._pump)
    }

    // ── search ───────────────────────────────────────────────────────────
    property bool _indexAgain: false
    function _reindex() {
        if (_index.running) { _indexAgain = true; _index.running = false; return; }
        _index.running = true;
    }
    Process {
        id: _index
        command: ["python3", root.script, "index"].concat(root._flags())
        stdout: StdioCollector {}
        onRunningChanged: {
            if (running) return;
            if (root._indexAgain && root.active) { root._indexAgain = false; Qt.callLater(() => _index.running = true); }
            else _searchSoon.restart();
        }
    }
    Timer { id: _searchSoon; interval: 90; onTriggered: root._runSearch() }
    function _runSearch() {
        if (!active || !stale || _search.running) return;     // a running one starts the next when it ends
        _search.asked = request.q;
        _search.within = scope;
        _search.running = true;
    }
    Process {
        id: _search
        property string asked: ""
        property string within: ""
        command: within !== "" ? ["python3", root.script, "notes", within, asked]
                               : ["python3", root.script, "search", asked].concat(root._flags())
        stdout: StdioCollector {
            onStreamFinished: {
                var r;
                try { r = JSON.parse(text); } catch (e) { return; }
                if (!r.ready || root.request.kind !== "search") return;     // no list yet: the index asks again when it ends
                if (_search.within !== root.scope) { _searchSoon.restart(); return; }     // asked for the other search
                root.hits = r.hits;
                root.hitsFor = r.query;
                if (!root.stale) root.fresh();
            }
        }
        onRunningChanged: if (!running && root.stale && root.request.q !== asked) _searchSoon.restart()
    }

    // ── mounting ─────────────────────────────────────────────────────────
    // read-only: writing to a Windows partition that was hibernated can corrupt it
    function mount(dev) {
        if (_mount.running) return;
        _mount.dev = dev;
        _mount.running = true;
    }
    Process {
        id: _mount
        property string dev: ""
        command: ["udisksctl", "mount", "-b", dev, "-o", "ro"]
        stdout: StdioCollector { id: _mountOut }
        stderr: StdioCollector { id: _mountErr }
        onExited: (code) => {
            var at = /Mounted \S+ at (.+?)\.?\s*$/.exec(_mountOut.text);
            if (code === 0 && at) root.mounted(at[1]);
            else Quickshell.execDetached(["notify-send", "-a", "Files", "Could not mount " + dev, _mountErr.text.trim().slice(0, 200)]);
        }
    }
}
