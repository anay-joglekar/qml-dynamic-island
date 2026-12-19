pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/theme"

// File shelf (Super+Shift+F), island "shelf" mode: the whole shelf, kept until items are dismissed here. Every file
// copied while the shell runs is taken as it is copied; opening the shelf also takes what is on the clipboard. scripts/shelf.py is the only thing that reads file paths off the
// clipboard or touches the shelf file.
Singleton {
    id: root

    property bool open: false
    signal fresh()                      // about to open anew: the views jump to the new state instead of animating to it
    property var files: []              // the whole shelf, newest first: { path, rel, type, missing, ... }
    readonly property int total: files.length
    property int added: 0               // how many the last open took off the clipboard
    property string error: ""

    // The panel has two levels: the folders (one per file type, the most recently added first; no paths shown) and, after
    // Enter, the inside of one folder. `tab` is the picked folder, `sel` the file picked inside it, `onClear` the Clear
    // all button picked instead of a folder.
    readonly property var groups: _group(files)
    property int tab: 0
    property int sel: 0
    property bool inside: false
    property bool onClear: false
    readonly property var shown: groups[tab] ? groups[tab].files : []
    readonly property string folder: groups[tab] ? groups[tab].type : ""
    function _group(list) {
        const out = [], at = {};
        for (const f of list) {
            if (at[f.type] === undefined) { at[f.type] = out.length; out.push({ type: f.type, files: [] }); }
            out[at[f.type]].files.push(f);
        }
        return out;
    }
    // Left / Right: between folders; inside a folder, Left goes back
    function move(n) {
        cancel();
        if (converting) { convMove(n); return; }
        if (inside) { if (n < 0) back(); return; }
        if (onClear) { onClear = false; return; }
        if (groups.length > 0) tab = (tab + n + groups.length) % groups.length;
    }
    // Tab / Shift+Tab: through the folders and then the Clear all button
    function cycle(n) {
        cancel();
        if (converting) { convMove(n, true); return; }
        if (inside || groups.length === 0) return;
        const count = groups.length + 1;
        const at = ((onClear ? groups.length : tab) + n + count) % count;
        onClear = at === groups.length;
        if (!onClear) tab = at;
    }
    // Up / Down: the files inside a folder; among the folders, Up picks Clear all and Down returns
    function moveSel(n) {
        cancel();
        if (converting) return;
        if (inside) { if (shown.length > 0) sel = Math.max(0, Math.min(shown.length - 1, sel + n)); }
        else if (total > 0) onClear = n < 0;
    }
    function enter() {
        if (converting) convEnter();
        else if (armed) commit();
        else if (onClear) arm(false);
        else if (!inside && shown.length > 0) { leaving = []; sel = 0; inside = true; }
        else if (inside) copy();
    }

    // Enter on a file: its full path goes on the clipboard and the row says so for a moment. The shelf stays open
    property string copied: ""
    function copy() {
        if (!shown[sel] || copyProc.running) return;
        settle.restart();                       // the clipboard change this causes is not a new copy of files
        copyProc.path = shown[sel].path;
        copyProc.command = ["python3", script, "copy", copyProc.path];
        copyProc.running = true;
    }
    Timer { id: copiedFade; interval: 1500; onTriggered: root.copied = "" }
    Process {
        id: copyProc
        property string path: ""
        onExited: (code) => {
            root.error = code === 0 ? "" : "Could not copy the path (exit " + code + ")";
            if (code === 0) { root.copied = path; copiedFade.restart(); }
        }
    }

    // The names shown inside a folder. Two files with the same name also get their directory's name, so the right path
    // can be picked
    function hint(f) {
        if (shown.filter(o => o.name === f.name).length < 2) return "";
        const parts = f.rel.split("/");
        return parts.length > 1 ? parts[parts.length - 2] : "";
    }
    // Esc, one step: out of the folder, or off the Clear all button. False when there is nothing to step back from.
    function back() {
        cancel();
        if (converting) { converting = false; return true; }
        if (inside) { inside = false; return true; }
        if (onClear) { onClear = false; return true; }
        return false;
    }

    // ── converting: Shift+Enter on a file that can be converted shows the file types it can become, as icons (nothing is said about
    // what is converted or with what); Enter runs the picked one. scripts/fileutil.py does the work in a sandbox and never changes the
    // file; the result lands next to it, goes on the shelf and its path goes on the clipboard
    property bool converting: false
    property var convActions: []          // { id, label, output, missing }, PDF first
    property int convSel: 0
    property string convBusy: ""          // the conversion running
    property var convResult: null         // { ok, id, path }
    property string convSaved: ""         // the one that just finished, for a moment
    property string _convPath: ""
    property string _convName: ""
    property var convExts: ({})           // extensions at least one conversion accepts (and can run): the hint icon shows only for these
    readonly property int maxConvRows: 6
    readonly property int convCount: Math.max(1, Math.min(convActions.length, maxConvRows))
    readonly property int convH: 46
    readonly property string fileutil: Quickshell.env("HOME") + "/hyprshell/scripts/fileutil.py"

    function extOf(name) { const i = name.lastIndexOf("."); return i > 0 ? name.slice(i + 1).toLowerCase() : ""; }
    function canConvert(name) { return convExts[extOf(name)] === true; }
    function loadConvertible() { if (!toolsProc.running) toolsProc.running = true; }
    Process {
        id: toolsProc
        command: ["python3", root.fileutil, "tools"]
        stdout: StdioCollector { id: toolsOut; waitForEnd: true }
        onExited: (code) => {
            const r = root._parse(code, toolsOut.text);
            if (!r) return;
            const m = {};
            if (r.sandbox) { root.convExts = m; return; }       // no bubblewrap: nothing can be converted, so no hint
            for (const t of r.tools) if (!t.missing) for (const a of t.accepts) m[a] = true;
            root.convExts = m;
        }
    }
    Component.onCompleted: loadConvertible()

    function openConvert() {
        if (!inside || converting || listProc.running || !shown[sel] || !canConvert(shown[sel].name)) return;
        cancel();
        listProc.path = shown[sel].path;
        listProc.name = shown[sel].name;
        listProc.command = ["python3", fileutil, "list", listProc.path];
        listProc.running = true;
    }
    function convMove(n, wrap) {
        if (convBusy !== "") return;
        if (n < 0 && convSel === 0 && !wrap) { back(); return; }      // Left from the first one goes back to the files
        const last = Math.min(convActions.length, maxConvRows) - 1;
        convSel = wrap ? (convSel + n + last + 1) % (last + 1) : Math.max(0, Math.min(last, convSel + n));
        convResult = null;
    }
    function convEnter() {
        const a = convActions[convSel];
        if (!a || a.missing || convBusy !== "" || runProc.running) return;
        convResult = null; convSaved = "";
        convBusy = a.id;
        runProc.command = ["python3", fileutil, "run", a.id, _convPath, "--shelve"];
        runProc.running = true;
    }
    Timer { id: savedFade; interval: 1800; onTriggered: root.convSaved = "" }
    Process {
        id: listProc
        property string path: ""
        property string name: ""
        stdout: StdioCollector { id: listOut; waitForEnd: true }
        onExited: (code) => {
            const r = root._parse(code, listOut.text);
            if (!r) { root.error = "fileutil.py failed (exit " + code + ")"; return; }
            if (r.actions.length === 0) return;
            root.error = "";
            root._convPath = path; root._convName = name;
            root.convActions = r.actions; root.convSel = 0;
            root.convBusy = ""; root.convResult = null; root.convSaved = "";
            root.converting = true;
        }
    }
    Process {
        id: runProc
        stdout: StdioCollector { id: runOut; waitForEnd: true }
        onExited: (code) => {
            let r = null;
            try { r = JSON.parse(runOut.text); } catch (e) { }            // a failed conversion exits 1 and still answers
            const cid = root.convBusy;
            root.convBusy = "";
            if (!r || !r.ok) {
                root.convResult = { ok: false, id: cid, path: "" };
                Quickshell.execDetached(["notify-send", "-a", "Shelf", "Couldn't convert " + root._convName]);
                return;
            }
            root.convResult = { ok: true, id: cid, path: r.output };
            root.convSaved = cid; savedFade.restart();
            // fileutil.py already put the new file on the shelf: read the shelf again, and copy its path
            refreshProc.running = true;
            if (!copyProc.running) {
                settle.restart();                       // the clipboard change this causes is not a new copy of files
                copyProc.path = r.output;
                copyProc.command = ["python3", root.script, "copy", r.output];
                copyProc.running = true;
            }
        }
    }
    // the converted file was put on the shelf by fileutil.py: read the shelf again
    Process {
        id: refreshProc
        command: ["python3", root.script, "list"]
        stdout: StdioCollector { id: refreshOut; waitForEnd: true }
        onExited: (code) => {
            const r = root._parse(code, refreshOut.text);
            if (!r || root.clearing) return;
            const was = root.folder, at = root.inside && root.shown[root.sel] ? root.shown[root.sel].path : "";
            root._show(r.files, was);
            const i = root.shown.findIndex(f => f.path === at);
            if (i >= 0) root.sel = i;
        }
    }

    // dismissing takes items off the shelf (the files themselves are never touched): arm, then Enter
    property string armKind: ""         // "" | "file" | "folder" | "all"
    readonly property bool armed: armKind !== ""
    function arm(wholeFolder) {
        if (total === 0 || rmProc.running || converting) return;
        armKind = onClear ? "all" : (!inside || wholeFolder) ? "folder" : "file";
    }
    property bool clearing: false         // the last items are going: the folders fade out before the panel shrinks
    property var _emptied: []
    Timer {
        id: clearOut
        interval: 140
        onTriggered: { root.armKind = ""; root.added = 0; root._show(root._emptied, ""); root.clearing = false; }
    }
    function armClear() { if (total > 0 && !inside) { onClear = true; arm(false); } }
    function cancel() { armKind = ""; }
    // What is going: it animates out first and the data changes after (as the notification panel does), because the
    // list's own remove transition does not play here
    property var leaving: []              // paths of file rows swiping out
    property string leavingFolder: ""     // the folder shrinking away
    property var _removed: undefined      // shelf.py's answer, held until the exit has played
    Timer { id: leaveT; interval: 200; onTriggered: root._afterRemove() }
    function commit() {
        if (!armed || total === 0 || rmProc.running || leaveT.running || clearing) return;
        const kind = armKind;             // stays armed until the answer is in, so nothing on screen moves early
        _removed = undefined;
        leaving = kind === "file" ? [shown[sel].path] : kind === "folder" && inside ? shown.map(f => f.path) : [];
        leavingFolder = kind === "folder" && !inside ? folder : "";
        if (kind !== "all") leaveT.restart();
        rmProc.command = kind === "all" ? ["python3", script, "clear"]
                       : ["python3", script, "rm"].concat(kind === "folder" ? shown.map(f => f.path) : [shown[sel].path]);
        rmProc.running = true;
    }

    readonly property int maxRows: 8
    readonly property int rowH: 22
    readonly property int tabsH: 62
    readonly property int resizeMs: 300
    readonly property int headerH: 24

    // The panel is only as wide as what it shows: the folders (four at most, then they scroll) and the Clear all column;
    // inside a folder, the longest name
    readonly property int marginX: 40
    readonly property int cellW: 56
    readonly property int cellGap: 4
    readonly property int sideW: 70             // Clear all with its tick and cross beside it, so arming moves nothing
    readonly property int sideGap: 12
    readonly property int stripW: { const n = Math.max(1, Math.min(4, groups.length)); return n * cellW + (n - 1) * cellGap; }
    FontMetrics { id: nameFont; font.family: Theme.fontFamily; font.pixelSize: 12 }
    readonly property int convStripW: convCount * cellW + (convCount - 1) * cellGap
    readonly property int convW: convStripW + 2 * marginX
    readonly property int namesW: {
        let w = 0;
        for (const f of shown) w = Math.max(w, nameFont.advanceWidth(f.name + (hint(f) ? "   " + hint(f) : "")));
        return Math.ceil(w) + 70;               // the selection bar's shift and the right slot
    }
    readonly property int filesW: Math.max(240, Math.min(Theme.islandPanelW, namesW + 2 * marginX))     // the panel, inside a folder
    readonly property int panelW: error !== "" ? Theme.islandPanelW
        : total === 0 ? 220
        : inside ? (converting ? convW : filesW)
        : stripW - 8 + sideGap + sideW + 2 * marginX       // the first folder hangs 8 px into the left margin
    // the panel wraps what it shows: the folders (plus the confirm line when one is being removed), the open folder's
    // title and rows, or the one line of the empty shelf; an error adds a line
    readonly property int bodyH: total === 0 ? rowH
                               : inside && converting ? convH
                               : inside ? headerH + 4 + rowH * Math.max(1, Math.min(shown.length, maxRows))
                               : tabsH + (armKind === "folder" ? rowH : 0)
    readonly property int panelH: 20 + bodyH + (error !== "" && total > 0 ? rowH : 0) + 20
    readonly property int maxPanelH: 20 + Math.max(headerH + 4 + rowH * maxRows, tabsH + rowH, convH) + rowH + 20

    // swap in a new shelf, staying on the tab of type `type` while it still exists
    function _show(list, type) {
        files = list;
        const i = groups.findIndex(g => g.type === type);
        if (i < 0) { inside = false; converting = false; }      // the open folder emptied
        if (list.length === 0) onClear = false;
        tab = i >= 0 ? i : Math.max(0, Math.min(tab, groups.length - 1));
        sel = Math.max(0, Math.min(sel, shown.length - 1));
    }
    function _parse(code, text) {
        if (code !== 0) return null;
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    // Esc, opening another part of the shell, or its own key (Super+Shift+F) closes the shelf
    function close() { open = false; }
    function toggle() {
        if (open) { close(); return; }
        if (grabProc.running) return;
        grabProc.command = ["python3", script, "grab"];          // for copies made while the shell was not watching
        grabProc.running = true;                                 // opens when the result is in
    }

    readonly property string script: Quickshell.env("HOME") + "/hyprshell/scripts/shelf.py"

    // The clipboard holds only the latest copy, so each copy is taken the moment it happens: shelf.py reads it and keeps
    // only paths of files that exist (anything else is dropped unread by the shelf). The watcher itself throws the
    // content away; it only says that something was copied. wl-paste reports the current selection as soon as it starts,
    // which is not a new copy: events in the first second are ignored. setpriv ends the watcher with the shell, even when
    // the shell is killed.
    Process {
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--watch", "sh", "-c", "cat >/dev/null; echo copy"]
        stdout: SplitParser { onRead: if (!settle.running) root.collect() }
    }
    Timer { id: settle; interval: 1000; running: true }

    property bool _again: false             // another copy arrived while the last one was being read
    function collect() {
        if (collectProc.running) _again = true;
        else collectProc.running = true;
    }
    Process {
        id: collectProc
        command: ["python3", root.script, "grab", "--new"]
        stdout: StdioCollector { id: collectOut; waitForEnd: true }
        onExited: (code) => {
            const r = root._parse(code, collectOut.text);
            if (r && r.added.length > 0 && !root.clearing) {
                root.leaving = [];
                // if the shelf is open, drop a pending removal (the rows may shift) and stay on the same file
                const was = root.folder, at = root.inside && root.shown[root.sel] ? root.shown[root.sel].path : "";
                if (!rmProc.running) root.cancel();
                root._show(r.files, was);
                const i = root.shown.findIndex(f => f.path === at);
                if (i >= 0) root.sel = i;
            }
            if (root._again) { root._again = false; Qt.callLater(root.collect); }
        }
    }

    Process {
        id: grabProc
        stdout: StdioCollector { id: grabOut; waitForEnd: true }
        onExited: (code) => {
            const r = root._parse(code, grabOut.text);
            const was = root.groups[root.tab] ? root.groups[root.tab].type : "";
            root.error = r ? "" : "shelf.py failed (exit " + code + ")";
            root.added = r ? r.added.length : 0;
            // always opens on the folders. Reset here and not on close: resetting while the notch collapses swapped the
            // content and resized it in the middle of the animation
            root.armKind = ""; root.inside = false; root.onClear = false; root.copied = ""; root.converting = false;
            clearOut.stop(); root.clearing = false;
            leaveT.stop(); root.leaving = []; root.leavingFolder = ""; root._removed = undefined;
            if (r) {                                             // a failed read keeps what is shown
                root.sel = 0;
                root._show(r.files, was);
                root.tab = 0;                                    // the newest files are at the front
            }
            root.fresh();
            root.open = true;
        }
    }

    Process {
        id: rmProc
        stdout: StdioCollector { id: rmOut; waitForEnd: true }
        onExited: (code) => {
            const r = root._parse(code, rmOut.text);
            root.error = r ? "" : "shelf.py failed (exit " + code + ")";
            root._removed = r;
            root._afterRemove();
        }
    }
    // both the answer and the exit animation are needed; whichever finishes last gets here with both
    function _afterRemove() {
        if (_removed === undefined || leaveT.running) return;
        const r = _removed;
        _removed = undefined;
        if (!r) { leaving = []; leavingFolder = ""; armKind = ""; return; }      // it failed: what left comes back
        if (r.files.length === 0) { _emptied = r.files; clearing = true; clearOut.restart(); return; }
        const was = folder;
        armKind = "";
        added = 0;
        _show(r.files, was);
        Qt.callLater(() => root.leavingFolder = "");      // after the views have dropped it
    }
}
