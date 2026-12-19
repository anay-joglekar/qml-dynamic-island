pragma Singleton

import QtQuick
import Quickshell
import "root:/theme"
import "root:/notifications"

// Notification center state — drives Island.qml's "notifs" mode (same pattern
// as PowerState). Toggled with `qs ipc call notifcenter toggle`.
//
// Geometry: the panel is sized to the rows it shows (1..maxRows), with the
// bottom row's icon concentric with the panel's bottom-left corner (arc centre
// at x = notchFlare + R, y = H - R) — see heightFor() and NotifCenterView.
//
// Selection + delete-confirm (arrow keys / Delete / Enter / Esc, wired from
// shell.qml's scrim window) mirror the launcher's app-delete flow: Delete arms
// the row (trash -> check/cross), Enter commits, Esc/arrows/click cancel.
Singleton {
    id: root

    property bool open: false
    property int  sel: 0
    // Clear all, the bins at the right: picked with Tab, then asked with a tick and a cross; the whole history goes
    property bool onClear: false
    property bool askClear: false
    property bool clearing: false       // every row is swiping out
    property int  _clearCount: 0
    readonly property bool anything: Notifs.history.length > 0
    // Read all, the double tick at the top right: nothing is erased, the rows dim and the unread signs at the notch go off
    property bool pickRead: false
    readonly property bool canRead: Notifs.unread > 0
    onCanReadChanged: if (!canRead) pickRead = false
    function readAll() { if (!canRead || clearing || swipeIndex >= 0) return; armed = false; askClear = false; onClear = false; pickRead = false; Notifs.markAllRead(); }
    // Tab / Shift+Tab: the rows (0), Read all (1, while something is unread), Clear all (2)
    function tabStep(d) {
        if (!anything || clearing) return;
        const stops = canRead ? [0, 1, 2] : [0, 2];
        const at = Math.max(0, stops.indexOf(onClear ? 2 : pickRead ? 1 : 0));
        const to = stops[(at + (d < 0 ? stops.length - 1 : 1)) % stops.length];
        armed = false; askClear = false; pickRead = to === 1; onClear = to === 2;
    }
    function armClear() { if (!anything || clearing || swipeIndex >= 0) return; armed = false; pickRead = false; onClear = true; askClear = true; }
    function commitClear() {
        if (!askClear) return;
        askClear = false; onClear = false;
        _clearCount = Notifs.history.length;
        clearing = true;
        sweep.restart();
    }
    function _swept() {                 // newest first: one that arrived during the swipe is at the front, and stays
        const n = Notifs.history.length, old = [];
        for (let i = Math.max(0, n - _clearCount); i < n; ++i) old.push(i);
        openGroup = ""; sel = 0;
        Notifs.removeHistoryMany(old);
        clearing = false;
    }
    property Timer _sweep: Timer { id: sweep; interval: 260; onTriggered: root._swept() }
    onAnythingChanged: if (!anything) { onClear = false; askClear = false; pickRead = false; }
    property bool armed: false
    // armed to clear every notification of the open stack (Ctrl+Delete), not just the selected one
    property bool armedAll: false
    property bool swipeAll: false       // the pending swipe-out is a clear-all (armed is already false by then)
    onArmedChanged: if (!armed) armedAll = false
    // Row currently swiping out (-1 = none). Set by commit(); the row's delegate
    // runs the swipe and calls finishRemove() when it's off-screen.
    property int  swipeIndex: -1

    // One duration/curve for everything that changes the panel's size (panel
    // height, list viewport, rows sliding up) so they move as a single motion.
    readonly property int resizeMs: 300

    readonly property int maxRows: 3
    readonly property int rowH:    22   // same as the app search rows (LauncherView.rowH)
    readonly property int rowGap:  3
        readonly property int padTop:    Theme.islandPanelRadius - rowH / 2   // 19
    readonly property int padBottom: padTop - 3                           // tightened 3px (was equal to padTop = the exact concentric spot)

    // The rows shown. Notifs.history stays a flat list, newest first; here it is grouped by app (the
    // source): one row per app, taken from that app's newest notification, with `n` how many it has and
    // `idx` their positions in the history. With a group open (`openGroup` = the app name) the rows are
    // that app's notifications one by one. Enter opens a stack, Esc steps back (shell.qml's scrim).
    property string openGroup: ""
    readonly property var rows: _rows(Notifs.history, openGroup)
    function _rows(h, g) {
        var out = [], at = {};
        for (var i = 0; i < h.length; ++i) {
            var e = h[i];
            if (g !== "") {
                if (e.app === g) out.push({ app: e.app, icon: e.icon, matIcon: e.matIcon, summary: e.summary, body: e.body, time: e.time, read: !!e.read, n: 1, idx: [i] });
            } else if (at[e.app] === undefined) {
                at[e.app] = out.length;
                out.push({ app: e.app, icon: e.icon, matIcon: e.matIcon, summary: e.summary, body: e.body, time: e.time, read: !!e.read, n: 1, idx: [i] });
            } else {
                var r = out[at[e.app]];
                r.n++; r.idx.push(i); r.read = r.read && !!e.read;          // a stack is read when all of it is
            }
        }
        return out;
    }
    readonly property int count: rows.length
    onCountChanged: {
        sel = Math.max(0, Math.min(sel, count - 1));
        if (openGroup !== "" && count === 0) Qt.callLater(function () { if (count === 0) openGroup = ""; });   // the opened stack emptied: back to the overview (deferred: rows depends on openGroup)
    }
    onOpenChanged: { sel = 0; armed = false; openGroup = ""; onClear = false; askClear = false; pickRead = false; }

    // Enter: confirm a pending delete, else open the selected stack (a lone notification has nothing to open)
    function enter() {
        if (clearing) return;
        if (askClear) { commitClear(); return; }
        if (onClear) { armClear(); return; }
        if (pickRead) { readAll(); return; }
        if (armed) { commit(); return; }
        if (swipeIndex >= 0 || openGroup !== "" || count === 0) return;
        if (rows[sel].n > 1) { openGroup = rows[sel].app; sel = 0; }
    }
    // Esc inside a stack: back to the overview, on the stack's own row. Returns true if it stepped back.
    function back() {
        if (openGroup === "") return false;
        var g = openGroup;
        armed = false;
        openGroup = "";
        for (var i = 0; i < rows.length; ++i) if (rows[i].app === g) { sel = i; break; }
        return true;
    }

    function rowsFor(n) { return Math.min(maxRows, Math.max(1, n)); }
    function viewportH(n) { var r = rowsFor(n); return r * rowH + (r - 1) * rowGap; }
    function heightFor(n) { return padTop + viewportH(n) + padBottom; }

    function toggle() { open = !open; }
    function close()  { open = false; }

    function move(d) {
        if (swipeIndex >= 0 || clearing) return;
        armed = false; onClear = false; askClear = false; pickRead = false;
        if (count > 0) sel = Math.max(0, Math.min(count - 1, sel + d));
    }
    function arm()    { if (onClear) armClear(); else if (!pickRead && count > 0 && swipeIndex < 0 && !clearing) armed = true; }
    // inside an open stack: arm clearing the whole stack. From the overview a row already is a whole stack.
    function armAll() { if (onClear) armClear(); else if (!pickRead && count > 0 && swipeIndex < 0 && !clearing) { armed = true; armedAll = openGroup !== ""; } }
    function cancel() { armed = false; askClear = false; }
    function commit() {
        if (!armed || count === 0 || swipeIndex >= 0) return;
        swipeAll = armedAll;
        armed = false;
        swipeIndex = sel;          // the row swipes out, then finishRemove()
    }
    function finishRemove(i) {
        if (clearing) return;                                  // the clear-all swipe: _swept() removes them together
        swipeIndex = -1;
        if (i < 0 || i >= rows.length) return;
        if (swipeAll) {                                        // the whole open stack: every history entry of that app
            var app = rows[i].app, all = [];
            for (var k = 0; k < Notifs.history.length; ++k) if (Notifs.history[k].app === app) all.push(k);
            swipeAll = false;
            Notifs.removeHistoryMany(all);
        } else Notifs.removeHistoryMany(rows[i].idx);          // a stack goes whole; onCountChanged re-clamps sel
    }
}
