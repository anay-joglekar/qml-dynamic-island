pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "root:/theme"
import "windows.js" as Win
import "files.js" as Files
import "notes.js" as Notes
import "tray.js" as TrayRows

// Global state for the Raycast-style launcher.
// Toggle via:  qs ipc call launcher toggle
Singleton {
    id: root

    // ── Open / close ─────────────────────────────────────────────────────────
    property bool open: false

    // query is set BEFORE open — anything reacting to open going true (e.g.
    // island/Launcher.qml syncing its text field) needs the fresh query,
    // not whatever was left over from the last time this was open.
    function toggle()      { if (open) hide(); else show(); }
    function show()        { _confirmClear(); expandedKey = ""; modeSel = 0; query = "";    open = true; if (!appsLoaded) _appLoad.running = true; }
    // Prefix-mode shortcuts TOGGLE: pressing the same key again (even from an
    // image preview) closes the launcher back to the notch.
    function _toggleMode(prefix, m) {
        if (open && mode === m) { hide(); return; }
        _confirmClear(); expandedKey = ""; query = prefix; open = true;
        _rebuild();   // force a fresh fetch even if `query` didn't actually change
        if (!appsLoaded) _appLoad.running = true;
    }

    // Live clipboard: cliphist's own daemon keeps the DB current, so while
    // the clipboard view is up just re-poll it. _clip.onExited skips the
    // reassignment when nothing changed, so this doesn't flicker the list.
    Timer {
        interval: 900
        repeat: true
        running: root.open && root.mode === "clip" && !root.clipPreview && !root.clipClearing
        onTriggered: root._startClip(root.effectiveQuery)
    }
    function showClip()     { _toggleMode("ch ", "clip"); }
    // Wallpaper panel (Super+Shift+P / `qs ipc call launcher wallpaper`, or the
    // "Wallpapers" row in the apps list): island/WallpaperCarousel.qml.
    function showWallpaper(){ _toggleMode("wp ", "wallpaper"); }
    function showWrite()   { if (notePick) noteBack(); else if (noteFind) noteFindBack(); else _toggleMode("  ", "write"); }     // the quick note panel (Super+N)
    function hide()        { _confirmClear(); open = false; }

    // ── Success flash then close ────────────────────────────────────────
    // Copy actions, "open the page" (web), "go to that window" (proc) and
    // clip-text copy all set this instead of hiding immediately; the view
    // flashes the row icon + select bar green, then _confirmTimer closes —
    // except after copying a file's path: file search stays until Esc.
    property string confirmAction: ""   // "copyPath"|"copyParent"|"calcCopy"|"flash"|""
    property int    confirmRow: -1
    property var    _flashThen: null    // fn run after the flash + close (proc focus)
    Timer {
        id: _confirmTimer
        interval: 400
        onTriggered: {
            var stay = root.confirmAction === "copyPath" || root.confirmAction === "copyParent";
            root.confirmAction = ""; root.confirmRow = -1;
            if (stay) return;
            root.open = false;
            var f = root._flashThen; root._flashThen = null;
            if (f) Qt.callLater(f);
        }
    }
    function _flashClose(after) {
        confirmRow = selectedIndex;
        confirmAction = "flash";
        _flashThen = (after !== undefined) ? after : null;
        _confirmTimer.restart();
    }

    // ── Delete confirm (Delete key on an app / window / clip / file / note row) ────────
    // deleteArmed/deleteCommitting drive which buttons show; the signals
    // drive the one-shot animations in island/LauncherView.qml.
    property bool deleteArmed:      false
    property bool deleteCommitting: false
    property bool deleteCancelling: false   // brief hold so the X-bulge is visible before morphing back
    property int  deleteRow:        -1
    signal deleteCancelled(int row)
    signal deleteCommitted(int row)
    property string deletePath: ""      // the file the question is about; "" for the other kinds of row
    property var deleteFailed: null     // { path, text }: it stayed (or kept its name, on a rename), and the row says why
    // what a file search row or a listed quick note would send to the Trash, "" for every other row
    function pathToDelete(item) {
        if (!item) return "";
        if (mode === "file" && item.type === "file") return item.path;
        return mode === "write" && item.type === "note" ? NoteState.pathOf(item) : "";
    }
    Timer {
        id: _deleteCloseTimer
        interval: 500
        property bool stayOpen: false   // deleting one clip entry keeps the launcher up
        property string path: ""        // gone to the Trash, still to be taken off the lists
        onTriggered: {
            root.deleteCommitting = false; root.deleteRow = -1;
            if (!stayOpen) root.open = false;
            else if (path !== "") { var gone = path; path = ""; root._forget(gone); }
            else if (root.mode === "tray") TrayState.refresh(true);     // the item goes once its app has quit
            else _startClip(root.effectiveQuery);   // refetch → list shifts up
        }
    }
    Timer { id: _cancelHoldTimer; interval: 230; onTriggered: root.deleteCancelling = false }
    readonly property var _deletableTypes: ["app", "proc", "clip", "tray"]
    function deletable(item) {
        if (!item) return false;
        if (item.type === "tray") return !!item.canQuit;     // else nothing in its menu closes it
        return _deletableTypes.indexOf(item.type) >= 0 || pathToDelete(item) !== "";
    }
    function appDeleteArm(item) {
        if (deleteCommitting || confirmAction !== "" || !deletable(item)) return;
        deletePath = pathToDelete(item);
        deleteFailed = null;
        deleteRow = selectedIndex;
        deleteArmed = true;
    }
    function appDeleteCancel() {
        if (!deleteArmed) return;
        var r = deleteRow;
        deleteArmed = false;
        deleteCancelling = true;
        _cancelHoldTimer.restart();
        deleteCancelled(r);
    }
    function appDeleteCommit(item) {
        if (!deleteArmed) return;
        var it = item || displayResults[selectedIndex];
        if (!deletable(it)) return;
        var path = pathToDelete(it);
        if (path !== deletePath) { appDeleteCancel(); return; }     // the list changed under the question
        var r = deleteRow;
        deleteCommitting = true;
        deleteArmed = false;
        if (path !== "") {                          // to the Trash first: the row only leaves once it has gone
            _trash.path = path;
            _trash.running = true;
            return;
        }
        if (it.type === "app") {
            var execBin = (it.exec || "").split(" ")[0].split("/").pop();
            Quickshell.execDetached(["kitty", "--title", "Clean Uninstall", "-e", "bash",
                "__HOME__/hyprshell/scripts/clean-uninstall.sh",
                it.name, execBin]);
        } else if (it.type === "proc" && it.address) {
            closeWindow(it.address);
        } else if (it.type === "tray") {
            TrayState.quit(it.trayKey);
        } else if (it.type === "clip" && /^\d+$/.test(String(it.id))) {
            // cliphist ids are always decimal — the check above keeps a
            // malformed one from ever reaching this shell string.
            Quickshell.execDetached(["sh", "-c",
                "cliphist list | grep -P '^" + it.id + "\\t' | cliphist delete"]);
        }
        _deleteCloseTimer.stayOpen = (it.type === "clip" || it.type === "tray");
        deleteCommitted(r);
        _deleteCloseTimer.restart();
    }
    Process {
        id: _trash
        property string path: ""
        command: ["python3", "__HOME__/hyprshell/scripts/files.py", "trash", path]
        stdout: StdioCollector {}
        stderr: StdioCollector { id: _trashErr; waitForEnd: true }
        onExited: (code) => {
            var onShow = root.deleteCommitting;     // false: closed or reopened in the meantime
            if (code !== 0) {
                root.deleteCommitting = false; root.deleteRow = -1;
                root.deleteFailed = { path: _trash.path, text: "not deleted: " + (_trashErr.text.trim().split("\n").pop() || "error " + code) };
            } else if (onShow) {
                _deleteCloseTimer.stayOpen = true; _deleteCloseTimer.path = _trash.path;
                root.deleteCommitted(root.deleteRow);
                _deleteCloseTimer.restart();
            } else root._forget(_trash.path);
        }
    }
    function _forget(path) {            // out of every list that had it
        recentFiles = Files.without(recentFiles, path);
        var pins = Files.without(FileState.pins, path);
        if (pins.length < FileState.pins.length) _recentAdapter.filePins = pins;
        FileState.removed(path);
        NoteState.removed(path);
        if (moving && Files.under(moving.path, path)) moving = null;
        if (mode === "write") { selectedIndex = 0; NoteState.head = 1; }     // never leave Enter aimed at the next note
        else if (selectedIndex >= displayResults.length) selectedIndex = Math.max(0, displayResults.length - 1);
    }
    onDisplayResultsChanged: if (deleteArmed && deletePath !== "" && pathToDelete(displayResults[deleteRow]) !== deletePath) appDeleteCancel()

    function _confirmClear() {
        _confirmTimer.stop(); confirmAction = ""; confirmRow = -1; _flashThen = null;
        if (_deleteCloseTimer.running && _deleteCloseTimer.path !== "") {     // closed during the swipe
            var gone = _deleteCloseTimer.path;
            Qt.callLater(() => root._forget(gone));
        }
        _deleteCloseTimer.stop(); _deleteCloseTimer.stayOpen = false; _deleteCloseTimer.path = ""; _cancelHoldTimer.stop();
        deletePath = ""; deleteFailed = null;
        deleteArmed = false; deleteCommitting = false; deleteCancelling = false; deleteRow = -1;
        _clipBackTimer.stop(); _clipClearTimer.stop(); clipClearing = false; clipAsk = false;
        clipPreview = null; clipPreviewPath = ""; clipPreviewClosing = false;
    }
    // Clear the whole clipboard history (Ctrl+Delete or the query-row
    // button). Everything swipes out, then the empty state shows — the
    // launcher stays open.
    property bool clipClearing: false
    property bool clipAsk: false        // the wipe waits for its tick, or Enter
    function clipAskClear() {
        if (mode !== "clip" || clipClearing || clipPreview || deleteCommitting || displayResults.length === 0) return;
        appDeleteCancel();
        clipAsk = true;
    }
    Timer {
        id: _clipClearTimer
        interval: 340
        onTriggered: { root.clipClearing = false; root.confirmAction = ""; root._startClip(""); }
    }
    function clipClear() {
        if (mode !== "clip" || clipClearing || !clipAsk) return;
        clipAsk = false;
        Quickshell.execDetached(["cliphist", "wipe"]);
        confirmRow = -1;
        confirmAction = "clipClear";   // flashes the query-row button (cleared by _clipClearTimer, not _confirmTimer)
        clipClearing = true;
        _clipClearTimer.restart();
    }

    // ── Clipboard image preview ─────────────────────────────────────────
    // Enter on an image entry decodes it to a temp file and shows a
    // thumbnail in the result area; Enter again copies, Esc goes back.
    property var    clipPreview: null       // the clip item being previewed
    property string clipPreviewPath: ""     // file:// url once decoded
    property bool   clipPreviewClosing: false   // brief hold so the X-bump shows before going back
    signal clipPreviewBack()
    Timer { id: _clipBackTimer; interval: 210
        onTriggered: { root.clipPreview = null; root.clipPreviewPath = ""; root.clipPreviewClosing = false; } }
    function _clipCopyCmd(id) {
        return "cliphist list | grep -P '^" + id + "\\t' | cliphist decode | wl-copy";
    }
    function clipEnter(item) {
        if (!item || item.type !== "clip") return;
        // cliphist ids are always decimal — reject anything else before it
        // goes into a shell command string, here and in _clipDecode below.
        if (!/^\d+$/.test(String(item.id))) return;
        if (!item.isImage || (clipPreview && clipPreview.id === item.id)) {
            Quickshell.execDetached(["sh", "-c", _clipCopyCmd(item.id)]);
            _flashClose();
            return;
        }
        clipPreview = item;
        clipPreviewPath = "";
        _clipDecode.running = false;
        _clipDecode.cid = String(item.id);
        _clipDecode.cext = item.imgExt || "png";
        _clipDecode.running = true;
    }
    function clipPreviewClose() {
        if (!clipPreview || clipPreviewClosing) return;
        clipPreviewClosing = true;
        _clipBackTimer.restart();
        clipPreviewBack();
    }
    Process {
        id: _clipDecode
        property string cid: ""
        property string cext: "png"
        command: ["sh", "-c",
            "cliphist list 2>/dev/null | grep -P '^" + cid + "\\t' | cliphist decode > /tmp/qs-clippv." + cext
            + " 2>/dev/null && echo ok"]
        stdout: SplitParser {
            onRead: (s) => {
                if (String(s).trim() === "ok")
                    root.clipPreviewPath = "file:///tmp/qs-clippv." + _clipDecode.cext + "?t=" + Date.now();
            }
        }
    }

    // ── Query + mode ─────────────────────────────────────────────────────────
    property string query: ""

    readonly property string mode: {
        if (query.startsWith("  "))     return "write";    // double-space → free write
        if (query.startsWith("/"))      return "file";
        if (query.startsWith("="))      return "calc";
        if (query.startsWith("ch "))    return "clip";
        if (query.startsWith("ws "))    return "web";
        if (query.startsWith("g/ "))    return "google";
        if (query.startsWith("y/ "))    return "youtube";
        if (query.startsWith("tray "))  return "tray";     // the system tray (TrayState)
        if (query.startsWith("win "))   return "proc";     // "win " → window switcher
        if (query.startsWith("wp "))    return "wallpaper";   // wallpaper picker (also entered from the apps list's "Wallpapers" row)
        // Theme switcher removed outright (no real use case — themes are
        // rarely changed); Theme.setTheme/themes/themeOrder stay, just no
        // launcher entry point into them anymore.
        return "apps";
    }

    // Length of the mode's trigger prefix — used both to strip it from
    // effectiveQuery and to hide it from the displayed query (the mode icon
    // shows which mode you're in, so the raw "=" / "/" / "win " prefix is
    // just noise on screen).
    readonly property int prefixLen: {
        switch (mode) {
        case "write":     return 2;   // "  "
        case "file":      return 1;   // "/"
        case "calc":      return 1;   // "="
        case "proc":      return 4;   // "win "
        case "clip":      return 3;   // "ch "
        case "web":       return 3;   // "ws "
        case "google":                  // "g/ "
        case "youtube":   return 3;   // "y/ "
        case "tray":      return 5;   // "tray "
        case "wallpaper": return 3;   // "wp " — mode getter disables entry, prefixLen kept for later
        default:          return 0;
        }
    }

    // Query with the trigger prefix stripped, untrimmed — what the input row
    // should show (keeps trailing spaces you're mid-typing).
    readonly property string displayQuery: mode === "write" ? "" : query.slice(prefixLen)

    readonly property string effectiveQuery: mode === "write" ? "" : displayQuery.trim()

    // Real cursor position from the hidden TextInput (LauncherInputCapture.qml
    // mirrors its own cursorPosition here on every move — typing, arrow keys,
    // Home/End, Ctrl+Left/Right, a mouse click, all of it) — this is what lets
    // island/LauncherView.qml draw the blinking cursor where it actually is
    // instead of always at the end of the text.
    property int rawCursorPos: 0
    readonly property int cursorPos: Math.max(0, Math.min(displayQuery.length, rawCursorPos - prefixLen))
    // Selection range mirrored the same way (Ctrl+A, Shift+arrows...), so the view can draw it.
    property int rawSelStart: 0
    property int rawSelEnd: 0
    readonly property int selStart: Math.max(0, Math.min(displayQuery.length, rawSelStart - prefixLen))
    readonly property int selEnd:   Math.max(0, Math.min(displayQuery.length, rawSelEnd   - prefixLen))

    // ── Results ──────────────────────────────────────────────────────────────
    property var results: []
    property int selectedIndex: 0

    // What's actually navigable/activatable right now — plain `results` is
    // deliberately [] for an empty apps query (no search active yet), but
    // island/LauncherView.qml shows recent apps in that state instead of
    // nothing, so this is what arrow-key nav / Enter (in
    // island/LauncherInputCapture.qml) and the view both use, kept in one
    // place so they can't drift out of sync with each other.
    readonly property var displayResults: {
        // recents first, then the full catalog — the view's ListView is a
        // fixed 2-row window (island/LauncherView.qml) but scrolls/pages
        // through everything, not just the 2 most recent.
        if (mode === "tray") return TrayRows.rows(TrayState.list, effectiveQuery, expandedKey);
        if (mode === "apps") return _withWindows(query.length === 0 ? _appsGrid(-1) : results);
        if (mode === "file") return FileState.rows;
        if (mode === "write") return NoteState.shownRows;     // the pinned notes, or where the note being written can go
        if (calcCatsOn)
            return calcCat > 0 ? _calcCatRows : _calcHistory.length > 0 ? _calcHistoryResults().slice(0, 1) : [];
        return results;
    }

    // the open app's windows, spliced in under it
    function _withWindows(rows) {
        if (expandedKey === "") return rows;
        var i = rows.findIndex(r => r.type === "app" && _appKey(r) === expandedKey);
        if (i < 0) return rows;
        var kids = appWindows(rows[i]).map(w => Object.assign(_winRow(w), { child: true, sub: "ws " + w.wsLabel, icon: rows[i].icon }));
        return rows.slice(0, i + 1).concat(kids, rows.slice(i + 1));
    }

    // ── Recent apps / files / calc results (empty-state fallback) ────────
    // Persisted so recents survive a `qs` restart.
    property alias recentApps:   _recentAdapter.recentApps
    property alias recentFiles:  _recentAdapter.recentFiles
    property alias _calcHistory: _recentAdapter.recentCalc   // last 10, newest first: {expr,result,copyable}

    FileView {
        path: "__HOME__/.config/quickshell/launcher-recent.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: _recentAdapter
            property var recentApps:  []
            property var recentFiles: []
            property var recentCalc:  []
            property var filePins:    null     // null: never changed, FileState.defaultPins
        }
    }

    function _trackRecent(app) {
        var entry = { type:"app", name:app.name, exec:app.exec,
                      icon:app.icon, sub:app.sub||"", terminal:app.terminal };
        var arr = [entry];
        for (var i = 0; i < recentApps.length && arr.length < 12; i++) {
            if (recentApps[i].exec !== app.exec) arr.push(recentApps[i]);
        }
        recentApps = arr;
    }

    function _trackRecentFile(item) {
        var entry = { type:"file", name:item.name, path:item.path,
                      sub:item.path, isDir:!!item.isDir };
        var arr = [entry];
        for (var i = 0; i < recentFiles.length && arr.length < 12; i++) {
            if (recentFiles[i].path !== item.path) arr.push(recentFiles[i]);
        }
        recentFiles = arr;
    }

    // ── File-search actions (bound in island/LauncherInputCapture.qml) ───
    function _copyText(t) {
        // text goes through argv ($1), never spliced into the script string —
        // a path containing $(...) / backticks must not execute
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy', "_", String(t)]);
    }
    function _parentDir(p) {
        var s = String(p).replace(/\/+$/, "");
        var i = s.lastIndexOf("/");
        return i > 0 ? s.slice(0, i) : "/";
    }
    function fileCopyPath(item) {
        if (!item || item.type !== "file") return;
        _copyText(item.path);
        confirmRow = selectedIndex; confirmAction = "copyPath";
        _confirmTimer.restart();
    }
    function fileCopyParent(item) {
        if (!item || item.type !== "file") return;
        _copyText(_parentDir(item.path));
        confirmRow = selectedIndex; confirmAction = "copyParent";
        _confirmTimer.restart();
    }
    function fileOpenParent(item) {
        if (!item || item.type !== "file") return;
        var dir = _parentDir(item.path);
        _trackRecentFile({ name: dir.split("/").pop() || "/", path: dir, isDir: true });
        hide();
        Quickshell.execDetached(["xdg-open", dir]);
    }

    // Calc result → clipboard, with the same green-flash-then-close as the
    // file actions. Also folds the result into the persisted calc history
    // (unless it already IS a history entry).
    function calcCopy(item) {
        if (!item || item.type !== "calc") return;
        var t = item.copyable || item.name;
        if (!t) return;
        if (!item.isHistoryEntry) {
            var e = { expr: root.effectiveQuery, result: item.name, copyable: t, calcType: item.calcType || "" };
            var arr = [e];
            for (var i = 0; i < _calcHistory.length && arr.length < 10; i++)
                if (_calcHistory[i].expr !== e.expr) arr.push(_calcHistory[i]);
            _calcHistory = arr;
        }
        _copyText(t);
        confirmRow = selectedIndex; confirmAction = "calcCopy";
        _confirmTimer.restart();
    }

    // Recent apps first, then fill from the full catalog, deduped by exec.
    // cap < 0 means uncapped (the whole list).
    function _appsGrid(cap) {
        var shown = recentApps.map(_brand);
        for (var i = 0; i < _rawApps.length && (cap < 0 || shown.length < cap); i++) {
            var a = _rawApps[i];
            if (!shown.find(r => r.exec === a.exec))
                shown.push({ type:"app", name:a.name, exec:a.exec,
                              icon:a.icon, sub:a.comment||a.generic||"",
                              terminal:a.terminal });
        }
        return shown;
    }
    // GlobalSearch's app grid — unchanged, still capped at 12.
    readonly property var displayApps: _appsGrid(12)

    onQueryChanged: {
        selectedIndex = 0;
        expandedKey = "";
        modeSel = 0;
        calcCat = 0;
        deleteArmed = false;   // typing exits a pending delete-confirm
        clipAsk = false;
        deleteFailed = null;
        if (clipPreview) { _clipBackTimer.stop(); clipPreview = null; clipPreviewPath = ""; clipPreviewClosing = false; }
        _refreshTimer.restart();
    }
    onSelectedIndexChanged: {
        modeSel = 0;
        if (deleteArmed) deleteArmed = false;   // moving off cancels it
        clipAsk = false;
        deleteFailed = null;
        if (clipPreview) { _clipBackTimer.stop(); clipPreview = null; clipPreviewPath = ""; clipPreviewClosing = false; }
    }

    Timer {
        id: _refreshTimer
        interval: 50; repeat: false
        onTriggered: root._rebuild()
    }

    function _rebuild() {
        var q = root.effectiveQuery;
        switch (root.mode) {
        case "apps":
            results = _appsResults(root.query);
            break;
        case "calc":
            if (q === "hist") { results = _calcHistoryResults(); }
            else if (q) { _startCalc(q); }
            else { results = []; }
            break;
        case "write":     results = []; break;
        case "file":      results = []; break;     // displayResults reads FileState directly
        case "clip":      results = []; _startClip(q); break;
        case "web":       results = q ? _webResults(q) : []; break;
        case "google":
        case "youtube":   results = _siteResults(mode, q); break;
        case "proc":      results = []; _startProc(q); break;
        case "tray":      results = []; break;     // displayResults reads TrayState directly
        case "wallpaper": results = []; _startWallpaper(q); break;
        }
    }

    // ── Mode icons beside the search line (normal search only) ───────────
    // Tab picks one, Enter opens it, carrying over what was typed; Backspace on the empty line of a mode comes back.
    readonly property var modes: [
        { mode: "file", prefix: "/" }, { mode: "calc", prefix: "=" }, { mode: "tray", prefix: "tray " }     // the rest are reached by their prefix or key
    ]
    property int modeSel: 0     // 0 none (typing), else 1-based into modes
    function modeStep(d) {
        if (mode !== "apps") return;
        if (deleteArmed) appDeleteCancel();
        modeSel = (modeSel + d + modes.length + 1) % (modes.length + 1);
    }
    function openMode(i) {
        var m = modes[i - 1];
        if (!m) return;
        modeSel = 0;
        query = m.prefix + query.trim();
    }
    function leaveMode() { if (notePick) noteBack(); else if (noteFind) noteFindBack(); else query = ""; }
    function showFiles() { if (open && mode === "write" && NoteState.page !== "list") noteHop(); else _toggleMode("/", "file"); }

    // ── Calculator categories: on an empty calc line Tab picks one and its examples list below; Enter puts one on the line ──
    readonly property var calcCats: ["Math", "Units", "Money", "Dates", "Time"]
    property int calcCat: 0     // 0 none (history), else 1-based into calcCats
    property var _calcExamples: ({})
    readonly property bool calcCatsOn: mode === "calc" && effectiveQuery.length === 0
    readonly property var _calcCatRows: calcCat > 0
        ? (_calcExamples[calcCats[calcCat - 1]] || []).map(x => ({ type: "calcex", name: x.expr, sub: x.result, calcType: x.type })) : []
    function calcCatPick(i) { calcCat = i; selectedIndex = 0; }
    function calcCatStep(d) { if (calcCatsOn) calcCatPick((calcCat + d + calcCats.length + 1) % (calcCats.length + 1)); }
    readonly property bool _calcOpen: open && mode === "calc"
    on_CalcOpenChanged: { calcCat = 0; if (_calcOpen) _calcEx.running = true; }     // run on each entry: dates and times move
    Process {
        id: _calcEx
        command: ["python3", "__HOME__/hyprshell/scripts/calc.py", "--examples"]
        stdout: SplitParser {
            onRead: (line) => {
                try { root._calcExamples = JSON.parse(String(line).trim()); }
                catch (e) { console.warn("calculator examples:", e); }
            }
        }
    }

    // ── App list ─────────────────────────────────────────────────────────────
    property var _rawApps: []
    property bool appsLoaded: false

    // ZapZap is how the author uses WhatsApp: list it as "WhatsApp" with the WhatsApp icon (it
    // still launches `zapzap`, and "zapzap" stays searchable via the keywords).
    function _brand(a) {
        var raw = String(a.name || ""), n = raw.toLowerCase();
        if (n.indexOf("zapzap") !== 0) return a;
        // "ZapZap" -> "WhatsApp"; a variant keeps its suffix ("ZapZapNoGpu" -> "WhatsApp NoGpu")
        var rest = raw.slice(6).trim();
        return Object.assign({}, a, {
            name: rest ? "WhatsApp " + rest : "WhatsApp",
            icon: "/usr/share/icons/Papirus/64x64/apps/whatsapp.svg",
            keywords: ((a.keywords || "") + " zapzap").trim()
        });
    }

    Process {
        id: _appLoad
        command: ["python3", "__HOME__/hyprshell/scripts/list-apps.py"]
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    var arr = JSON.parse(String(line).trim());
                    if (Array.isArray(arr)) { root._rawApps = arr.map(root._brand); root.appsLoaded = true; root._rebuild(); }
                } catch(e) {}
            }
        }
    }

    // ── App updates (the update button on app rows; scripts/app-updates.py) ──
    property var appUpdates: ({})             // desktop id -> {pkg, src: repo|aur|flatpak, old, new}
    property real _updAt: 0
    property bool _updAgain: false
    function refreshUpdates() { if (_updProc.running) _updAgain = true; else _updProc.running = true; }
    function updateOf(item) {
        if (!item || item.type !== "app") return null;
        var a = _rawApps.find(x => x.exec === item.exec && x.name === item.name);
        return a && appUpdates[a.id] ? appUpdates[a.id] : null;
    }
    function appUpdate(item) {
        var u = updateOf(item);
        if (!u || deleteArmed || deleteCommitting) return;
        hide();
        Quickshell.execDetached(["kitty", "--title", "Update " + item.name, "-e", "bash",
            "__HOME__/hyprshell/scripts/app-update.sh", u.src, u.pkg, item.name]);     // detached: a shell reload must not kill pacman
    }
    Process {
        id: _updProc
        command: ["python3", "__HOME__/hyprshell/scripts/app-updates.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.appUpdates = JSON.parse(text); root._updAt = Date.now(); } catch (e) {}
                if (root._updAgain) { root._updAgain = false; Qt.callLater(root.refreshUpdates); }
            }
        }
    }
    Timer { interval: 15000; running: true; onTriggered: root.refreshUpdates() }
    Timer { interval: 4 * 3600000; running: true; repeat: true; onTriggered: root.refreshUpdates() }

    // Load apps 300ms after shell start so the bar renders first
    Timer { interval: 300; running: true; repeat: false; onTriggered: _appLoad.running = true }

    function _fuzzy(query, target) {
        if (!query) return 50;
        var q = query.toLowerCase(), t = target.toLowerCase();
        if (t === q) return 300;
        if (t.startsWith(q)) return 200 + (80 - Math.min(80, t.length));
        if (t.includes(q)) return 120;
        var qi = 0, score = 0, last = -1;
        for (var ti = 0; ti < t.length && qi < q.length; ti++) {
            if (t[ti] === q[qi]) {
                score += (last === ti - 1) ? 5 : 1;
                last = ti;
                qi++;
            }
        }
        return qi < q.length ? -1 : score - t.length * 0.08;
    }

    // Exact-query terminal shortcuts: type the key + Enter -> run the command in kitty.
    readonly property var _cmdShortcuts: ({
        "wl": { name: "wlctl",   sub: "Wi-Fi manager in a terminal",   cmd: "wlctl"   },
        "bl": { name: "bluetui", sub: "Bluetooth manager in a terminal", cmd: "bluetui" }
    })

    function _appsResults(q) {
        // Check for timer shortcut in apps mode
        var timer = _checkTimer(q);
        if (!q.trim()) return [];   // empty state uses displayApps app grid in GlobalSearch
        var scored = [];
        for (var i = 0; i < _rawApps.length; i++) {
            var a = _rawApps[i];
            var s = Math.max(
                _fuzzy(q, a.name),
                _fuzzy(q, a.keywords || "") * 0.7,
                _fuzzy(q, a.comment  || "") * 0.5,
                _fuzzy(q, a.generic  || "") * 0.8
            );
            if (s >= 0) scored.push({ s, a });
        }
        scored.sort((x, y) => y.s - x.s);
        var res = scored.slice(0, 9).map(r => ({
            type:"app", name:r.a.name, icon:r.a.icon,
            sub: r.a.comment || r.a.generic || "", exec:r.a.exec, terminal:r.a.terminal
        }));
        // Windows whose title matches (and whose app doesn't already stand for them) merge in below the apps
        var ql = q.trim().toLowerCase();
        var owners = res.map(r => ({ name: r.name, keys: _keysOf(r) }));
        Win.titleRows(ql, _wins, owners, 3).forEach(w => res.push(_winRow(w)));
        // "Wallpapers" entry: typing wall / wallpaper / bg / wp shows a row that
        // morphs the launcher into the wallpaper picker on Enter.
        if (ql.length >= 2 && ("wallpaper".indexOf(ql) === 0 || "wallpapers".indexOf(ql) === 0
                               || "background".indexOf(ql) === 0 || ql === "wp" || ql === "bg"))
            res.unshift({ type:"mode", name:"Wallpapers", sub:"Browse and set your wallpaper", target:"wp " });
        // `ph <ip:port>` — adb connect + scrcpy for the phone. The address is
        // validated strictly and passed as an argv element, never interpolated
        // into a shell string.
        var pm = q.trim().match(/^ph(?:\s+(?:adb\s+connect\s+)?(\S*))?$/i);
        if (pm) {
            var addr = pm[1] || "";
            var ok = /^\d{1,3}(\.\d{1,3}){3}:\d{1,5}$/.test(addr);
            if (ok) res.unshift({ type:"cmd", name:"Mirror phone  " + addr, sub:"adb connect + scrcpy", icon:"scrcpy",
                sh:'out=$(adb connect "$1" 2>&1); case "$out" in "connected to"*|"already connected"*) exec scrcpy -s "$1" ;; *) notify-send -i phone "Phone mirror" "$out" ;; esac',
                args:[addr] });
            else res.unshift({ type:"cmd", name:"Mirror phone", sub:"type  ph <ip:port>  and paste the new address", icon:"scrcpy", noop:true });
        }
        var sc = _cmdShortcuts[ql];
        if (sc) res.unshift({ type:"cmd", name:sc.name, sub:sc.sub, icon:"utilities-terminal", cmd:sc.cmd });
        if (timer) res.unshift(timer);
        // Nothing matched — offer a web search instead of a dead end.
        if (res.length === 0) {
            var qt = q.trim(), eq = encodeURIComponent(qt);
            res.push({ type:"web", icon:"nf:e7f0",
                       name:'Search Google for "' + qt + '"',
                       sub:"Enter to open in your browser",
                       url:"https://www.google.com/search?q=" + eq });
            res.push({ type:"web", icon:"nf:f05c3",
                       name:'Search YouTube for "' + qt + '"',
                       sub:"Enter to open in your browser",
                       url:"https://www.youtube.com/results?search_query=" + eq });
        }
        return res;
    }

    // ── Calculator ────────────────────────────────────────────────────────────
    Process {
        id: _calc
        property string expr: ""
        command: ["python3", "__HOME__/hyprshell/scripts/calc.py", _calc.expr]
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    var r = JSON.parse(String(line).trim());
                    if (r.type !== "error" && r.result) {
                        root.results = [{
                            type:"calc", name:r.result,
                            sub: r.formatted || r.result,
                            copyable: r.copyable || r.result,
                            calcType: r.type
                        }];
                    } else {
                        root.results = [];
                    }
                } catch(e) {}
            }
        }
    }

    Timer {
        id: _calcDebounce; interval: 220; repeat: false
        onTriggered: {
            if (_calc.running) { _calc.running = false; _calcRestart.restart(); }
            else { _calc.expr = root.effectiveQuery; _calc.running = true; }
        }
    }
    Timer { id: _calcRestart; interval: 30; repeat: false
        onTriggered: { _calc.expr = root.effectiveQuery; _calc.running = true; }
    }

    function _startCalc(q) { _calcDebounce.restart(); }

    function _calcHistoryResults() {
        if (_calcHistory.length === 0)
            return [{ type:"calc", name:"No history yet", sub:"Calculations appear here after you run them", copyable:"", isHistoryEntry:true }];
        return _calcHistory.map(function(h) {
            return { type:"calc", name:h.result, sub:h.expr, copyable:h.copyable,
                     calcType:h.calcType || "", isHistoryEntry:true };
        });
    }

    // ── File search: FileState.qml ────────────────────────────────────────────
    // A directory's path → a query that navigates INTO it (Enter on a folder).
    function _dirToQuery(path) {
        var s = String(path).replace(/\/+$/, "");
        if (s.startsWith("__HOME__")) s = "~" + s.slice(10);
        return "/" + s + "/";
    }

    // ── Wallpaper picker ──────────────────────────────────────────────────────
    property var    _wpAccum:  []
    property string _wpFilter: ""

    // Which wallpaper is actually live right now (queried once per picker
    // open, island/WallpaperCarousel.qml's selection starts there instead of
    // always at index 0) — same `awww query` trick lock/Lock.qml already
    // uses to pick up the current wallpaper.
    property string _wpCurrentPath: ""
    property bool   _wpPositioned:  false
    // bumped just before the selection jumps to the applied wallpaper, so the carousel snaps
    // there rather than animating across the whole list (set BEFORE selectedIndex changes)
    property int    wpSnapTick: 0
    // both _wp (file listing) and _wpCurrent (awww query) run in parallel and
    // finish in whichever order — called from both onExited/onRead so
    // positioning happens as soon as BOTH are in, regardless of which lands first.
    function _wpTryPosition() {
        // only once the real wallpaper list is in (not the apps list's one-row "Wallpapers"
        // entry or an earlier partial result), and only mark it done when the applied
        // wallpaper was actually found in it
        if (_wpPositioned || mode !== "wallpaper" || !_wpCurrentPath || results.length === 0
            || results[0].type !== "wallpaper") return;
        var idx = results.findIndex(function(r) { return r.path === _wpCurrentPath; });
        if (idx >= 0) { wpSnapTick++; selectedIndex = idx; _wpPositioned = true; }
    }
    onModeChanged: if (mode === "wallpaper") { _wpPositioned = false; _wpCurrentPath = ""; _wpCurrent.running = true; if (!_wpEnsure.running) _wpEnsure.running = true; }
    Process {
        id: _wpCurrent
        command: ["sh", "-c", "awww query 2>/dev/null | grep -oP 'image:\\s*\\K\\S.*'"]
        stdout: SplitParser {
            onRead: (line) => { root._wpCurrentPath = String(line).trim(); root._wpTryPosition(); }
        }
    }

    // Listing + thumbnail cache: scripts/wp-thumbs.sh. `list` prints
    // "<path>\t<thumb-or-path>"; `ensure` (below) generates any missing thumbs.
    readonly property string _wpScript: "__HOME__/hyprshell/scripts/wp-thumbs.sh"
    Process {
        id: _wp
        command: ["sh", root._wpScript, "list"]
        stdout: SplitParser {
            onRead: (line) => {
                var parts = String(line).split("\t");
                var p = (parts[0] || "").trim();
                if (!p || root._wpAccum.length >= 600) return;
                var name = p.split("/").pop().replace(/\.[^.]+$/, "").replace(/_/g, " ");
                if (root._wpFilter && !name.toLowerCase().includes(root._wpFilter)) return;
                root._wpAccum.push({ type:"wallpaper", name, path:p, thumb: (parts[1] || p).trim() });
            }
        }
        onExited: {
            root.results = root._wpAccum.slice(); root._wpAccum = [];
            root._wpTryPosition();
        }
    }
    // generate missing thumbnails in the background (once shortly after start,
    // and again whenever the picker opens — a no-op when everything exists)
    Process { id: _wpEnsure; command: ["sh", root._wpScript, "ensure"] }
    Timer { interval: 4000; running: true; repeat: false; onTriggered: _wpEnsure.running = true }
    Timer { id: _wpTimer; interval: 80; repeat: false; onTriggered: _wp.running = true }

    function _startWallpaper(q) {
        _wpFilter = q.toLowerCase();
        _wpAccum  = [];
        if (_wp.running) _wp.running = false;
        _wpTimer.restart();
    }


    // ── Clipboard history ─────────────────────────────────────────────────────
    property var _clipAccum: []
    property string _clipFilter: ""

    Process {
        id: _clip
        command: ["cliphist", "list"]
        stdout: SplitParser {
            onRead: (line) => {
                var s = String(line).trim();
                if (!s || root._clipAccum.length >= 20) return;
                var tab = s.indexOf("\t");
                var id  = tab >= 0 ? s.slice(0, tab) : s;
                var pre = tab >= 0 ? s.slice(tab + 1) : s;
                var isImage = pre.startsWith("[[");
                // For image entries, skip text filter (binary data won't match)
                if (!isImage && root._clipFilter && !pre.toLowerCase().includes(root._clipFilter)) return;
                if (isImage && root._clipFilter) return;  // hide images when searching by text
                // Extract image type from "[[ binary data N KiB png WxH ]]"
                var imgExt = "png";
                if (isImage) {
                    var m = pre.match(/\[\[\s*binary data .+?\s+(\w+)\s+\d+x/);
                    if (m) imgExt = m[1].toLowerCase();
                }
                root._clipAccum.push({
                    type:"clip", id, line:s, isImage, imgExt,
                    name: isImage
                          ? (pre.replace(/\[\[|\]\]|binary data/g, "").replace(/\s+/g, " ").trim() || "Image")
                          : pre.slice(0, 90),
                    sub:  undefined
                });
            }
        }
        onExited: {
            var items = root._clipAccum.slice();   // "clear history" is a query-row button now
            root._clipAccum = [];
            if (root.mode !== "clip") return;
            // Skip the reassignment (and the ListView reset) when the poll
            // came back with the exact same entries.
            var a = items.map(function (x) { return x.id; }).join(",");
            var b = (root.results || []).map(function (x) { return x.id || ""; }).join(",");
            if (a !== b) {
                root.results = items;
                // the poll moved the list under us — don't leave the highlight
                // or an armed delete pointing at a now-different entry
                if (root.deleteArmed) { root.deleteArmed = false; root.deleteRow = -1; }
                if (root.selectedIndex >= items.length)
                    root.selectedIndex = Math.max(0, items.length - 1);
            }
        }
    }

    function _startClip(q) {
        _clipFilter = q.toLowerCase();
        _clipAccum = [];
        if (_clip.running) _clip.running = false;
        _clipTimer.restart();
    }
    Timer { id: _clipTimer; interval: 40; repeat: false; onTriggered: _clip.running = true }

    // ── Web search ────────────────────────────────────────────────────────────
    // "g/ " and "y/ ": the typed words go straight to that site; with none typed, Enter opens the site itself
    readonly property var _sites: ({
        google:  { name: "Google",  icon: "nf:e7f0",  home: "google.com",  search: "https://www.google.com/search?q=" },
        youtube: { name: "YouTube", icon: "nf:f05c3", home: "youtube.com", search: "https://www.youtube.com/results?search_query=" }
    })
    function _siteResults(site, q) {
        var s = _sites[site];
        if (!q) return [{ type: "web", name: "Open " + s.name, sub: s.home, icon: s.icon, url: "https://www." + s.home }];
        return [{ type: "web", name: s.name + ": " + q, sub: "Enter to search " + s.name, icon: s.icon, url: s.search + encodeURIComponent(q) }];
    }

    // A web result goes to the browser window used last: it is focused first (the pointer follows) and the browser then puts the
    // tab in it. With no such window the browser opens a new one, which takes focus by itself.
    property string _browserId: ""     // desktop id of the default browser
    Process {
        command: ["xdg-settings", "get", "default-web-browser"]
        running: true
        stdout: SplitParser { onRead: (line) => root._browserId = String(line).trim().replace(/\.desktop$/, "") }
    }
    function _browserWindow() {
        if (_browserId === "") return null;
        var app = _rawApps.find(a => a.id === _browserId);
        return Win.windowsFor(Win.appKeys(app || { id: _browserId }), _wins)[0] || null;     // never a private or hidden one
    }
    property string _webUrl: ""
    Timer { id: _webLater; interval: 200; onTriggered: Quickshell.execDetached(["xdg-open", root._webUrl]) }
    function openWeb(url) {
        var w = _browserWindow();
        _webUrl = url;
        _flashClose(function() {                 // closed first: the compositor refuses the focus while the launcher holds the keys
            if (w) root.focusWindow(w.address);
            _webLater.restart();                 // after the browser has seen the focus
        });
    }

    function _webResults(q) {
        var r = [];
        // Direct URL
        if (/^https?:\/\//.test(q) || (/\.\w{2,}/.test(q) && !/\s/.test(q))) {
            var url = q.startsWith("http") ? q : "https://" + q;
            r.push({ type:"web", name:"Open " + q, sub:url, url, icon:"web" });
        }
        r.push(
            { type:"web", name:"Google: "    + q, sub:"google.com/search?q=" + q,    icon:"nf:e7f0", url:"https://www.google.com/search?q="    + encodeURIComponent(q) },
            { type:"web", name:"GitHub: "    + q, sub:"github.com/search",            icon:"nf:e709", url:"https://github.com/search?q=" + encodeURIComponent(q) },
            { type:"web", name:"YouTube: "   + q, sub:"youtube.com",                  icon:"nf:f05c3", url:"https://www.youtube.com/results?search_query=" + encodeURIComponent(q) },
            { type:"web", name:"Wikipedia: " + q, sub:"wikipedia.org",                icon:"web", url:"https://en.wikipedia.org/wiki/Special:Search/" + encodeURIComponent(q) },
            { type:"web", name:"Arch Wiki: " + q, sub:"wiki.archlinux.org",           icon:"web", url:"https://wiki.archlinux.org/index.php?search=" + encodeURIComponent(q) }
        );
        return r;
    }

    // ── Process / window management ───────────────────────────────────────────
    property var _procAccum: []

    Process {
        id: _proc
        command: ["sh", "-c",
            "hyprctl clients -j 2>/dev/null | python3 -c \""
            + "import json,sys; "
            + "clients = json.load(sys.stdin); "
            + "[print(c.get('pid',0), c.get('class','?'), "
            + "c.get('title','').replace('\\t',' ')[:60], "
            + "c.get('workspace',{}).get('name','?'), "
            + "c.get('address',''), sep='\\t') for c in clients]"
            + "\""
        ]
        stdout: SplitParser {
            onRead: (line) => {
                var parts = String(line).trim().split("\t");
                if (parts.length < 2) return;
                var q       = root.effectiveQuery.toLowerCase();
                var name    = parts[1] || "?";
                var title   = parts[2] || "";
                var ws      = parts[3] || "?";
                var address = parts[4] || "";
                if (q && !name.toLowerCase().includes(q) && !title.toLowerCase().includes(q)) return;
                if (root._procAccum.length < 14) {
                    var wsLabel = ws === "10" ? "D" : ws.startsWith("special") ? "M" : ws;
                    root._procAccum.push({ type:"proc", pid:parseInt(parts[0])||0,
                        name: title || name, wsLabel, ws, address, icon:name,
                        sub: name + "  ·  ws " + wsLabel });
                }
            }
        }
        onExited: { root.results = root._procAccum.slice(); root._procAccum = []; }
    }

    // ── Open windows in normal search ─────────────────────────────────────
    // _wins holds only what normal search may show (see windows.js: no special workspaces, no private windows). `win ` keeps its own
    // unfiltered fetch above.
    property var _wins: []
    Process {
        id: _winFetch
        property bool again: false
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root._wins = Win.usable(JSON.parse(text)); } catch (e) { return; }
                root._windowsChanged();
            }
        }
        onExited: if (again) { again = false; Qt.callLater(root._fetchWindows); }
    }
    function _fetchWindows() { if (_winFetch.running) _winFetch.again = true; else _winFetch.running = true; }
    onOpenChanged: { if (open) { _fetchWindows(); _syncRows(); if (Date.now() - _updAt > 1800000) refreshUpdates(); } }
    Connections {
        target: Hyprland
        enabled: root.open
        function onRawEvent(event) {
            if (event.name === "openwindow" || event.name === "closewindow" || event.name === "movewindowv2") root._fetchWindows();
        }
    }
    function _windowsChanged() {
        if (open && mode === "apps" && query.trim()) results = _appsResults(query);
        if (expandedKey !== "" && !displayResults.some(r => r.child)) expandedKey = "";
        if (selectedIndex >= displayResults.length) selectedIndex = Math.max(0, displayResults.length - 1);
    }
    function _winRow(w) {
        return { type:"proc", name: w.title || w.cls, ws: w.ws, wsLabel: w.wsLabel, address: w.address, icon: w.cls,
                 sub: w.cls + "  ·  ws " + w.wsLabel };
    }
    function _appKey(item) { return item.name + "\n" + item.exec; }
    // an app row (results and recents carry only name and exec) -> the names its windows may have
    function _keysOf(item) {
        if (item.type !== "app") return [];
        var a = _rawApps.find(x => x.exec === item.exec && x.name === item.name) || _rawApps.find(x => x.exec === item.exec);
        return Win.appKeys(a || item);
    }
    function appWindows(item) { return item && item.type === "app" ? Win.windowsFor(_keysOf(item), _wins) : []; }

    // Shift+Enter: an app's windows open under it, the first selected; again (on the app or one of its windows) they close
    property string expandedKey: ""
    function _rowKey(r) { return r.type === "app" ? _appKey(r) : r.type === "tray" ? "tray\n" + r.trayKey : ""; }
    function _parentIndex(key) { return displayResults.findIndex(r => !r.child && _rowKey(r) === key); }
    function collapse() {
        if (expandedKey === "") return;
        var i = _parentIndex(expandedKey);
        expandedKey = "";
        selectedIndex = Math.max(0, i);
    }
    function rowShiftEnter() {
        if (mode === "file") {                     // folders open in place; a top-level file opens its folder outside
            var to = FileState.toggle(selectedIndex);
            if (to >= 0) selectedIndex = to;
            else fileOpenParent(displayResults[selectedIndex]);
            return;
        }
        var sel = displayResults[selectedIndex];
        if (!sel) return;
        if (sel.child || (expandedKey !== "" && _rowKey(sel) === expandedKey)) { collapse(); return; }
        if (sel.type === "tray" ? sel.menuSize === 0 : appWindows(sel).length === 0) return;
        var key = _rowKey(sel);
        expandedKey = key;
        selectedIndex = _parentIndex(key) + 1;
    }

    // ── Window focus / close (Lua dispatch syntax; `focuswindow` and `closewindow` are refused by this Hyprland) ──
    function _winCall(fn, addr) {
        if (!/^0x[0-9a-f]+$/.test(String(addr))) return;
        Quickshell.execDetached(["hyprctl", "dispatch", fn + '({ window = "address:' + addr + '" })']);
    }
    function focusWindow(addr) { _winCall("hl.dsp.focus", addr); }
    function closeWindow(addr) { _winCall("hl.dsp.window.close", addr); }
    // Flash + close first (releases keyboard focus), THEN focus the window — the compositor refuses while the launcher holds it
    function _goToWindow(addr) { _flashClose(function() { root.focusWindow(addr); }); }

    // ── System tray ──────────────────────────────────────────────────────
    readonly property int trayCount: TrayState.count     // reading it at start creates the tray host
    readonly property bool _trayOn: open && mode === "tray"
    on_TrayOnChanged: TrayState.active = _trayOn
    Connections {
        target: TrayState
        function onListChanged() {
            if (root.mode !== "tray") return;
            if (root.expandedKey !== "" && !root.displayResults.some(r => r.child)) root.expandedKey = "";
            if (root.selectedIndex >= root.displayResults.length) root.selectedIndex = Math.max(0, root.displayResults.length - 1);
        }
    }

    // ── File mode (FileState): a tree of the device, fuzzy search, mounting ──
    readonly property bool _fileOn: open && mode === "file"
    on_FileOnChanged: { _fileEnter = false; _filePick = ""; _fileFlash = false; renaming = false; moving = null; FileState.active = _fileOn; }
    readonly property string _fileQuery: mode === "file" ? effectiveQuery : ""
    on_FileQueryChanged: { _fileEnter = false; moveFailed = ""; FileState.query = _fileQuery; }
    Binding { target: FileState; property: "recents"; value: root.recentFiles }
    Binding { target: FileState; property: "pins"; value: _recentAdapter.filePins ? _recentAdapter.filePins : FileState.defaultPins }
    // Ctrl+P or the pin button; the selection stays on the same entry wherever it moves to
    function filePinToggle(item) {
        if (mode !== "file" || !item || item.type !== "file") return;
        var key = item.treeKey, at = selectedIndex;
        _recentAdapter.filePins = Files.togglePin(FileState.pins, item);
        Qt.callLater(() => {
            var i = displayResults.findIndex(r => r.treeKey === key);
            selectedIndex = i >= 0 ? i : Math.max(0, Math.min(at, displayResults.length - 1));
        });
    }
    property bool _fileEnter: false     // Enter pressed before the results caught up with the typing
    Connections {
        target: FileState
        function onRowsChanged() {
            Qt.callLater(root._applyFilePick);
            if (root.mode === "file" && root.selectedIndex >= root.displayResults.length)
                root.selectedIndex = Math.max(0, root.displayResults.length - 1);
        }
        function onFresh() {
            if (!root._fileEnter) return;
            root._fileEnter = false;
            Qt.callLater(() => { if (root.open && root.mode === "file") root.activate(root.displayResults[root.selectedIndex]); });
        }
        function onMounted(path) {
            var pick = root._pickMounting;
            root.show();
            Qt.callLater(() => { root.query = root._dirToQuery(path); root.notePick = pick; });
        }
    }

    // Alt+Backspace: one branch back — close the folder around the selection, else go up from the folder on show
    property string _filePick: ""       // path to select once the rows are there
    function _applyFilePick() {
        if (_filePick === "" || mode !== "file") return;
        var i = displayResults.findIndex(r => r.path === _filePick && r.type !== "pick");
        if (i < 0) return;
        _filePick = ""; selectedIndex = i;
        if (!_fileFlash) return;
        _fileFlash = false;                    // renamed or moved: the green flash on the entry, in its new place
        confirmRow = i; confirmAction = "fileDone";
        _fileDoneFlash.restart();
    }
    property bool _fileFlash: false
    Timer { id: _fileDoneFlash; interval: 450; onTriggered: if (root.confirmAction === "fileDone") { root.confirmAction = ""; root.confirmRow = -1; } }
    function fileBack() {
        if (mode !== "file") return false;
        var closed = FileState.closeBranch(selectedIndex);
        if (closed >= 0) { selectedIndex = closed; return true; }
        var up = FileState.up();
        if (!up) return false;
        _filePick = up.pick;
        query = up.dir === "" ? "/" : _dirToQuery(up.dir);
        Qt.callLater(_applyFilePick);
        return true;
    }
    // Ctrl+L on an empty line: back to the top of the file search — folders closed, first entry
    function fileCutSegment(text, cursor) { return Files.cutSegment(text, cursor); }
    function fileTop() {
        if (mode !== "file") return;
        _filePick = ""; _fileEnter = false;
        FileState.closeAll();
        query = "/";
        selectedIndex = 0;
    }

    // Ctrl+C: put the entry on the shelf (Super+V); the search stays open
    Process {
        id: _toShelf
        property int row: -1
        property string path: ""
        command: ["python3", "__HOME__/hyprshell/scripts/shelf.py", "add", path]
        stdout: StdioCollector { id: _toShelfOut; waitForEnd: true }
        onExited: (code) => {
            var ok = false;
            try { ok = code === 0 && JSON.parse(_toShelfOut.text).added.length > 0; } catch (e) {}
            if (!ok) { Quickshell.execDetached(["notify-send", "-a", "Files", "Not added to the shelf", path]); return; }
            if (!root.open || root.confirmAction !== "") return;
            root.confirmRow = row; root.confirmAction = "shelf";
            _shelfFlash.restart();
        }
    }
    Timer { id: _shelfFlash; interval: 450; onTriggered: if (root.confirmAction === "shelf") { root.confirmAction = ""; root.confirmRow = -1; } }
    function fileToShelf(item) {
        if (!item || item.type !== "file" || _toShelf.running) return;
        _toShelf.row = selectedIndex; _toShelf.path = item.path;
        _toShelf.running = true;
    }

    function toggleHiddenFiles() { _fileEnter = false; selectedIndex = 0; FileState.toggleHidden(); }

    // ── Rename (F2) and move (Ctrl+M) in file mode; files.py does both and never replaces an existing name ──
    // Rename edits the name in its row (LauncherInputCapture's rename field, drawn by LauncherView): Enter keeps it, Esc
    // leaves it. Move carries the entry: a row on top names it and the folder on show; Enter there, or Ctrl+Enter on a
    // folder, puts it down, Esc or Ctrl+M again does not.
    property bool renaming: false
    property string renameKey: ""       // the row's treeKey
    property string renamePath: ""
    property string renameText: ""      // mirrored from the rename field, with its cursor and selection
    property int renameCursor: 0
    property int renameSelStart: 0
    property int renameSelEnd: 0
    signal renameBegan(string name, int stemEnd)
    property var moving: null           // { name, path, isDir }, or null
    property string moveFailed: ""
    function _fileRow(item) { return mode === "file" && !notePick && !noteFind && !!item && item.type === "file"; }
    function _fileBusy() { return renaming || deleteArmed || deleteCommitting || confirmAction !== "" || _fileOp.running; }
    function _keepSel(change) {         // the selection stays on its entry as the move row comes and goes above it
        var sel = displayResults[selectedIndex], key = sel ? sel.treeKey : "";
        change();
        Qt.callLater(() => { var i = displayResults.findIndex(r => r.treeKey === key); if (i >= 0) selectedIndex = i; });
    }

    function fileRenameStart(item) {
        if (!_fileRow(item) || moving || _fileBusy()) return;
        deleteFailed = null;
        renameKey = item.treeKey; renamePath = item.path;
        renaming = true;
        var dot = item.isDir ? -1 : item.name.lastIndexOf(".");     // the name without its extension is picked
        renameBegan(item.name, dot > 0 ? dot : item.name.length);
    }
    function fileRenameCancel() { renaming = false; deleteFailed = null; }
    function fileRenameCommit() {
        if (!renaming || _fileOp.running) return;
        var row = displayResults.find(r => r.treeKey === renameKey);
        if (!row || row.path !== renamePath) { fileRenameCancel(); return; }      // gone from the list meanwhile
        if (renameText === row.name) { fileRenameCancel(); return; }
        _fileOp.isDir = !!row.isDir;
        _fileOpStart("rename", renamePath, renameText);
    }

    function fileMoveStart(item) {
        if (moving && item && moving.path === item.path) { fileMoveCancel(); return; }
        if (!_fileRow(item) || _fileBusy()) return;
        _keepSel(() => { moveFailed = ""; moving = { name: item.name, path: item.path, isDir: !!item.isDir }; });
    }
    function fileMoveCancel() { if (moving) _keepSel(() => { moving = null; moveFailed = ""; }); }
    function fileMoveTo(folder) {
        if (!moving || !folder || _fileOp.running) return;
        moveFailed = "";
        _fileOp.isDir = moving.isDir;
        _fileOpStart("move", moving.path, folder);
    }
    readonly property var _moveRow: {
        if (!moving) return null;
        var req = FileState.request, dest = req.kind === "folder" ? req.base : "";
        var inside = moving.isDir && dest !== "" && Files.under(dest, moving.path);
        var sub = dest === "" ? "open a folder, or Ctrl+Enter on one"
                : dest === Files.parent(moving.path) ? "already here, open another folder"
                : inside ? "it cannot go inside itself"
                : "Enter moves it to " + Files.where(dest, FileState.home, []);
        return { name: moving.name, path: dest === Files.parent(moving.path) || inside ? "" : dest, isDir: true, move: true, sub: sub };
    }

    function _fileOpStart(verb, path, arg) { _fileOp.verb = verb; _fileOp.path = path; _fileOp.arg = arg; _fileOp.running = true; }
    Process {
        id: _fileOp
        property string verb: ""
        property string path: ""
        property string arg: ""
        property bool isDir: false
        command: ["python3", "__HOME__/hyprshell/scripts/files.py", verb, path, arg]
        stdout: StdioCollector { id: _fileOpOut; waitForEnd: true }
        stderr: StdioCollector { id: _fileOpErr; waitForEnd: true }
        onExited: (code) => {
            var to = "";
            try { if (code === 0) to = JSON.parse(_fileOpOut.text).path; } catch (e) {}
            root._fileOpDone(verb, path, to, to ? "" : (_fileOpErr.text.trim().split("\n").pop() || "error " + code));
        }
    }
    function _fileOpDone(verb, from, to, why) {
        if (why) {
            if (verb === "rename" && renaming) deleteFailed = { path: from, text: "not renamed: " + why };
            else if (verb === "move" && moving) moveFailed = "not moved: " + why;
            return;
        }
        deleteFailed = null;
        var had = (list) => list.some(x => Files.under(x.path, from));      // only then is the saved list written again
        if (had(recentFiles)) recentFiles = Files.follow(recentFiles, from, to);
        if (had(FileState.pins)) _recentAdapter.filePins = Files.follow(FileState.pins, from, to);
        NoteState.removed(from);
        FileState.moved(from, to, _fileOp.isDir);
        if (!_fileOn) return;
        _fileFlash = true; _filePick = to;
        if (verb === "rename") renaming = false;
        else {
            moving = null;
            var into = _dirToQuery(Files.parent(to));
            if (query !== into) query = into;      // to the folder it went to, selected there
        }
        Qt.callLater(_applyFilePick);
    }

    // ── Write mode (NoteState): the quick note editor ──
    readonly property bool _noteOn: open && mode === "write"
    on_NoteOnChanged: {
        NoteState.active = _noteOn;
        if (!_noteOn) return;
        selectedIndex = 0;      // every opening starts on "New note" (the query "  " may not have changed)
        NoteState.take(query.slice(prefixLen));
        if (query !== "  ") query = "  ";
    }
    Connections {
        target: NoteState
        function onDone() { if (root._noteOn) root._flashClose(); }     // saved: the usual green flash, then close
        function onDraftChanged() { root.appDeleteCancel(); }           // typing leaves a pending delete
    }
    // The finder as the note's place picker: Ctrl+O (or Super+E) hops there and back with the note kept;
    // there Enter on a file, or Ctrl+Enter on anything, picks it
    property bool notePick: false
    property bool _pickMounting: false
    readonly property bool _pickable: open && mode === "file"
    on_PickableChanged: if (!_pickable) { notePick = false; noteFind = false; }
    Binding { target: NoteState; property: "pickRequest"; value: root.notePick ? FileState.request : null }
    Binding { target: FileState; property: "pickRow"; value: root.notePick ? NoteState.pickRow : root._moveRow }
    function noteHop() {
        if (!_noteOn || NoteState.page === "list" || confirmAction !== "") return;
        query = NoteState.finderQuery || "/";
        notePick = true;
    }
    function noteBack() {
        if (!notePick) return;
        NoteState.finderQuery = query;
        query = "  ";
        NoteState.edit();
    }
    function notePickRow(item) {
        if (!notePick || !item || (item.type !== "pick" && item.type !== "file")) return;
        NoteState.choose({ path: item.path, isDir: !!item.isDir, create: !!item.create });
        noteBack();
    }
    // the note panel's pages and buttons (NoteState)
    function noteList() { appDeleteCancel(); NoteState.list(); selectedIndex = 0; }
    function noteNew() { if (confirmAction !== "") return; appDeleteCancel(); NoteState.edit(); selectedIndex = 0; }
    function noteCancel() { if (confirmAction !== "") return; NoteState.cancel(); selectedIndex = 0; }
    function noteSave() { if (confirmAction === "") NoteState.save(NoteState.dest); }       // closes once it is on disk
    // the list page: the plus and the search icon on its first line, then the pinned notes. Tab goes round all of
    // them; Down leaves the first line, Up from the first note goes back to the plus
    function noteListMove(d, round) {
        var n = displayResults.length;
        if (confirmAction !== "") return;
        var at = NoteState.head === 1 ? -2 : NoteState.head === 2 ? -1 : selectedIndex;
        if (round) at = (at + 2 + d + n + 2) % (n + 2) - 2;
        else if (at < 0) at = d > 0 && n > 0 ? 0 : at;
        else at = d < 0 && at === 0 ? -2 : Math.max(0, Math.min(n - 1, at + d));
        appDeleteCancel();
        NoteState.head = at === -2 ? 1 : at === -1 ? 2 : 0;
        selectedIndex = Math.max(0, at);
    }
    // The search icon: the file search over the vault's notes. Enter on one pins it and comes back; Esc just comes back
    property bool noteFind: false
    function noteFindOpen() {
        if (!_noteOn || NoteState.page !== "list" || confirmAction !== "") return;
        appDeleteCancel();
        query = "/";
        noteFind = true;
    }
    function noteFindBack(path) {
        if (!noteFind) return;
        query = "  ";
        if (path) Qt.callLater(() => {
            var i = displayResults.findIndex(r => NoteState.openPathOf(r) === path);
            if (i >= 0) { NoteState.head = 0; selectedIndex = i; }
        });
    }
    function noteFindPick(item) {
        if (!noteFind || !item || item.type !== "file" || item.isDir || !Notes.inVault(item.path, NoteState.vault)) return;
        var path = item.path;
        if (!FileState.isPinned(path)) _recentAdapter.filePins = Files.togglePin(FileState.pins, { name: item.name, path: path, isDir: false });
        noteFindBack(path);
    }
    Binding { target: FileState; property: "scope"; value: root.noteFind ? NoteState.vault : "" }
    // Enter or a click on a pinned note opens it in Obsidian, in a new tab. The launcher closes first, or Hyprland
    // refuses to focus Obsidian
    function noteOpen(item) {
        if (confirmAction !== "" || !item || item.isNew || item.create) return;
        var path = NoteState.openPathOf(item);
        if (path === "") { NoteState.error = "only notes in your vault open in Obsidian"; return; }
        _flashClose(function() { Quickshell.execDetached(["python3", NoteState.script, "open", NoteState.vault, path]); });
    }
    // Ctrl+P or the pin button on a note: the same pins as the file search's. The selection stays on the note
    function notePinToggle(item) {
        var path = NoteState.openPathOf(item);
        if (mode !== "write" || path === "" || confirmAction !== "") return;
        appDeleteCancel();
        var chosen = !!item.chosen, at = selectedIndex;
        _recentAdapter.filePins = Files.togglePin(FileState.pins, { name: path.split("/").pop(), path: path, isDir: false });
        Qt.callLater(() => {
            var i = displayResults.findIndex(r => !!r.chosen === chosen && NoteState.openPathOf(r) === path);
            selectedIndex = i >= 0 ? i : Math.max(0, Math.min(at, displayResults.length - 1));
            if (displayResults.length === 0) NoteState.head = 1;
        });
    }
    Binding { target: NoteState; property: "pins"; value: FileState.pins }

    // ── Panel height ──────────────────────────────────────────────────────
    // Frozen while closed (the panel keeps its size as it collapses) and while a fetch is still pending with nothing to show yet.
    property int visibleRows: 2
    property real queryExtra: 0         // height of the search line beyond its first line, when long text wraps (LauncherView)
    readonly property real panelH: Win.panelH(visibleRows) + queryExtra
    readonly property real maxPanelH: Win.panelH(4) + 100       // 100: the note editor's five further lines at most (the search line has three)
    // screen space kept free: windows sit below the whole file list and note editor, long wrapped lines included
    readonly property real reserveH: mode === "file" || mode === "write" ? panelH : Win.panelH(visibleRows)
    readonly property bool _busy: _refreshTimer.running || _calcDebounce.running || _calcRestart.running || _calc.running
                                  || _procTimer.running || _proc.running || (mode === "file" && FileState.busy) || _clip.running
    readonly property int _rowsNow: mode === "write" ? NoteState.rowsOnShow : Win.panelRows(displayResults.length, {
        file: mode === "file", calc: mode === "calc" && calcCat === 0, typed: effectiveQuery.length > 0, expanded: expandedKey !== "" || (calcCatsOn && calcCat > 0), preview: !!clipPreview,
        emptyClip: mode === "clip" && displayResults.length === 0 && !clipClearing })
    function _syncRows() {
        if (!open || (_busy && displayResults.length === 0 && !clipPreview)) return;
        visibleRows = _rowsNow;
    }
    on_RowsNowChanged: Qt.callLater(_syncRows)
    on_BusyChanged: Qt.callLater(_syncRows)

    function _startProc(q) {
        _procAccum = [];
        if (_proc.running) _proc.running = false;
        _procTimer.restart();
    }
    Timer { id: _procTimer; interval: 40; repeat: false; onTriggered: _proc.running = true }

    // ── Timer detection (in apps mode) ────────────────────────────────────────
    function _checkTimer(q) {
        var m = q.match(/^(\d+)\s*(min(?:utes?)?|sec(?:onds?)?|h(?:ours?)?)(?:\s+timer)?$/i)
             || q.match(/^timer\s+(\d+)\s*(min(?:utes?)?|sec(?:onds?)?|h(?:ours?)?)$/i);
        if (!m) return null;
        var n = parseInt(m[1]);
        var u = m[2].toLowerCase();
        var secs = u.startsWith("s") ? n : u.startsWith("h") ? n * 3600 : n * 60;
        var label = n + (u.startsWith("s") ? " second" : u.startsWith("h") ? " hour" : " minute")
                  + (n !== 1 ? "s" : "") + " timer";
        return { type:"timer", name:label, sub:"Press Enter to start countdown", secs };
    }

    // ── Activate ──────────────────────────────────────────────────────────────
    function activate(item) {
        if (!item || deleteCommitting) return;   // empty list / stale index / a row on its way out
        if (renaming) { fileRenameCancel(); return; }     // a click elsewhere leaves the name as it was
        if (mode === "file" && FileState.stale) { _fileEnter = true; return; }
        if (item.type === "app") _trackRecent(item);
        switch (item.type) {
        case "app": {
            // the app's most recent window; with none to show, a new launch (never a hidden or private window)
            var open_ = appWindows(item);
            if (open_.length) { _goToWindow(open_[0].address); break; }
            hide();
            Quickshell.execDetached(item.terminal ? ["kitty", "-e", "bash", "-c", item.exec] : ["bash", "-c", item.exec]);
            break;
        }
        case "tray": {
            if (item.onlyMenu) { if (expandedKey !== _rowKey(item)) rowShiftEnter(); return; }
            var tray = TrayState.item(item.trayKey);
            _flashClose(function() { if (tray) tray.activate(); });
            break;
        }
        case "traymenu":
            TrayState.run(item.trayKey, item.entryIndex, item.name);     // now: the menu is dropped when the launcher closes
            _flashClose();
            break;
        case "mode":
            query = item.target;      // stays open — the launcher morphs into that mode
            selectedIndex = 0;
            return;
        case "cmd":
            if (item.noop) return;   // hint row (e.g. `ph` with no address yet)
            hide();
            if (item.sh) Quickshell.execDetached(["sh", "-c", item.sh, "sh"].concat(item.args || []));
            else Quickshell.execDetached(["kitty", "--title", item.cmd, "-e", item.cmd]);
            break;
        case "calcex":
            query = "=" + item.name;     // stays open, with the example on the line to edit
            return;
        case "calc":
            calcCopy(item);
            break;
        case "filenote": return;
        case "note": {
            var at = displayResults.indexOf(item);      // a click saves into the row clicked
            if (at >= 0 && confirmAction === "") selectedIndex = at;
            NoteState.head = 0;
            noteOpen(item);
            return;
        }
        case "filegroup": rowShiftEnter(); return;
        case "pick":
            if (item.move) fileMoveTo(item.path);
            else notePickRow(item);
            return;
        case "mount":
            _pickMounting = notePick;
            hide();                                // so the password / face prompt can take the island; it reopens on the drive
            FileState.mount(item.dev);
            break;
        case "file":
            // Enter on a folder navigates INTO it; Enter on a file opens it.
            if (item.isDir && root.mode === "file") {
                query = _dirToQuery(item.path);
                selectedIndex = 0;
                return;   // stay open
            }
            if (notePick) { notePickRow(item); return; }
            if (noteFind) { noteFindPick(item); return; }
            _trackRecentFile(item);
            hide();
            // xdg-open sees .md as text/plain and would use the text editor; the script opens notes in a new Obsidian tab
            Quickshell.execDetached(item.path.toLowerCase().endsWith(".md")
                ? [Quickshell.env("HOME") + "/.config/scripts/open-in-obsidian.sh", item.path]
                : ["xdg-open", item.path]);
            break;
        case "clip":
            clipEnter(item);
            break;
        case "web":
            openWeb(item.url);
            break;
        case "proc":
            _goToWindow(item.address);
            break;
        case "wallpaper":
            hide();
            // Apply wallpaper and persist the path so autostart.lua can restore it on reboot.
            Quickshell.execDetached(["sh", "-c",
                "printf '%s' " + JSON.stringify(item.path)
                + " > ~/.config/quickshell/wallpaper-prefs.txt"
                + " && awww img --transition-type fade --transition-duration 1.4"
                + " --transition-fps 60 " + JSON.stringify(item.path)]);
            break;
        case "timer":
            hide();
            Quickshell.execDetached(["sh", "-c",
                "sleep " + item.secs + " && "
                + "notify-send 'Timer' '" + item.name + " elapsed' "
                + "-u normal -i alarm-symbolic &"]);
            break;
        }
    }

    function killProc(item) {
        if (item.type !== "proc") return;
        Quickshell.execDetached(["sh", "-c", "kill " + item.pid]);
        Qt.callLater(function() { _startProc(root.effectiveQuery); });
    }

    function uninstallApp(item) {
        if (item.type !== "app") return;
        hide();
        var execBin = (item.exec || "").split(" ")[0].split("/").pop();
        Quickshell.execDetached(["kitty", "--title", "Clean Uninstall",
            "-e", "bash", "__HOME__/hyprshell/scripts/clean-uninstall.sh",
            item.name, execBin]);
    }
}
