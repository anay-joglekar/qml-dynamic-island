pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "alarms.js" as Alarms

// The alarms: page 1 of the timer panel (Super+Shift+A, island/AlarmView.qml; TimerState.page). Saved in
// ~/.local/state/hyprshell-alarms.json, so they outlast a shell reload or a reboot, and checked against the wall clock
// every second. The laptop cannot wake itself for one: an alarm slept through by more than `graceMs` is reported as
// missed. While one rings the panel shows Snooze and Stop, the bell repeats and grows louder, and a muted or very quiet
// output is turned up for as long as it rings. Left alone for `ringMaxSec` it snoozes itself, `autoMax` times, then
// gives up with a missed notice.
Singleton {
    id: root

    readonly property string store: Quickshell.env("HOME") + "/.local/state/hyprshell-alarms.json"
    property string soundFile: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
    readonly property int snoozeMin: 9
    readonly property real graceMs: 10 * 60000
    readonly property real ringMaxSec: 120
    readonly property int autoMax: 3
    readonly property real minVolume: 0.4

    property var alarms: []              // alarms.js; kept in time-of-day order
    property real now: Date.now()

    function show()   { TimerState.page = 1; TimerState.open = true; }
    function toggle() { if (TimerState.open && TimerState.page === 1) TimerState.close(); else show(); }

    readonly property real nextRing: Alarms.soonest(alarms)
    readonly property string nextText: nextRing ? "Next " + Alarms.until(nextRing - now) : (alarms.length ? "All off" : "")

    // ── the panel ─────────────────────────────────────────────────────────────────────────
    property var ringIds: []
    readonly property bool ringing: ringIds.length > 0
    property bool editing: false
    readonly property string view: ringing ? "ring" : editing ? "edit" : "list"
    property int sel: -1                 // list: -1 the plus, else the alarm
    property int spot: 0                 // list, on an alarm: what Enter acts on: 0 the alarm itself, 1 its switch, 2 its bin, 3 the plus
    property bool opening: false         // on the way into a new alarm: the keys wait
    property bool flying: false          // ... first the corner plus flies to the middle
    property int fromSel: -1             // where a new alarm was asked for: Cancel goes back there
    readonly property int flightMs: 300
    property real delId: 0               // the alarm waiting for its delete to be confirmed
    readonly property int panelW: 300     // hugs the dial, a control in each corner
    readonly property int panelH: 278     // the same in every view
    readonly property int maxH: panelH

    function _abort() { opening = false; flying = false; flightTimer.stop(); openTimer.stop(); }
    function _reset() { editing = false; sel = -1; spot = 0; delId = 0; _abort(); }
    // The panel comes up on the next alarm to ring (with none set, on the plus). A form left for the timer page is kept;
    // closing drops it
    Connections {
        target: TimerState
        function onOpenChanged() { root.now = Date.now(); if (!TimerState.open) root._reset(); else root.home(); }
        function onPageChanged() { root.now = Date.now(); root.delId = 0; root._abort(); if (TimerState.page === 1) root.home(); }
    }
    // the next one to ring, else (all off) the first; -1, the plus, when there is none
    function nextIndex() {
        let best = alarms.length ? 0 : -1, t = 0;
        alarms.forEach((a, i) => { const d = Alarms.dueAt(a); if (d && (!t || d < t)) { t = d; best = i; } });
        return best;
    }
    function home() { if (TimerState.page === 1 && !editing) { sel = nextIndex(); spot = 0; delId = 0; } }
    // Enter or a click on the middle plus: it turns white, then the form opens
    function addSoon() { if (opening) return; fromSel = sel; opening = true; openTimer.restart(); }
    // the corner plus (or N on an alarm): it flies to the middle first, then the same
    function addFly() {
        if (opening) return;
        if (sel < 0) { addSoon(); return; }
        fromSel = sel; flying = true; opening = true; sel = -1; spot = 0; delId = 0; flightTimer.restart();
    }
    Timer { id: flightTimer; interval: root.flightMs; onTriggered: { root.flying = false; openTimer.restart(); } }
    Timer { id: openTimer; interval: 260; onTriggered: { root.opening = false; root._new(); } }
    // one step back (Esc, a click away) -> false when there is nothing left to step out of
    function back() {
        if (ringing) { snooze(); return true; }
        if (delId) { delId = 0; return true; }
        if (editing) { cancel(); return true; }
        return false;
    }

    // round the dial: the alarms in the order of the day, and the plus between the last and the first
    function step(d) { delId = 0; const n = alarms.length + 1; sel = ((sel + 1 + d) % n + n) % n - 1; if (sel < 0) spot = 0; }
    // on an alarm: A / D go from left to right: its bin, the alarm, its switch (from the plus, back to the alarm).
    // Tab goes round clockwise: the alarm, the plus, the switch, the bin
    readonly property var across: [2, 0, 1]
    readonly property var round: [0, 3, 1, 2]
    function slide(d) { if (sel < 0) return; delId = 0; spot = spot === 3 ? 0 : across[Math.max(0, Math.min(2, across.indexOf(spot) + d))]; }
    function cycleSpot(d) { delId = 0; spot = round[((round.indexOf(spot) + d) % 4 + 4) % 4]; }
    function _index(id) { return alarms.findIndex(a => a.id === id); }
    function _replace(i, a) { const l = alarms.slice(); l[i] = a; alarms = l; _save(); }
    function setOn(i) {
        const a = alarms[i];
        if (!a) return;
        now = Date.now();
        const c = Object.assign({}, a, { on: !a.on, snooze: 0, snoozes: 0 });
        c.next = c.on ? Alarms.nextAt(c, now) : 0;
        _replace(i, c);
    }
    function arm(i) { const a = alarms[i]; if (!a) return; sel = i; delId = a.id; }
    function disarm() { delId = 0; }
    function commit() {
        if (!delId) return;
        const i = _index(delId);
        delId = 0;
        if (i < 0) return;
        alarms = alarms.filter((a, n) => n !== i);
        sel = Math.min(i, alarms.length - 1);
        spot = 0;
        _save();
    }

    // ── the form ──────────────────────────────────────────────────────────────────────────
    // fields: 0 hour, 1 minute, 2 AM / PM, 3 the days, 4 the label, 5 Cancel, 6 save
    // laid out in rows: the label; hour, minute, AM / PM; the days; Cancel and save
    property int field: 0
    property int timeField: 0             // the part of the time to come back up to
    property real editId: 0              // ids are millisecond stamps: too big for an int
    property int fh: 7
    property int fm: 0
    property bool fpm: false
    property int fdays: 0
    property int fday: 0                 // the day circle under the cursor
    property string flabel: ""
    property bool flabelSel: false
    property int flabelCur: 0
    property string buf: ""              // the first digit typed into the hour or the minute
    readonly property int f24: (fh % 12) + (fpm ? 12 : 0)
    readonly property real formNext: Alarms.nextAt({ h: f24, m: fm, days: fdays }, now)
    readonly property int timeMin: f24 * 60 + fm
    function setTime(min) {
        const t = ((min % 1440) + 1440) % 1440, h = Math.floor(t / 60);
        fh = Alarms.hour12(h); fm = t % 60; fpm = h >= 12; buf = "";
    }
    function turn(d) { setTime(timeMin + d); }

    function _form(a) {
        editId = a.id; fh = Alarms.hour12(a.h); fm = a.m; fpm = a.h >= 12; fdays = a.days; fday = 0;
        flabel = a.label; flabelSel = false; flabelCur = a.label.length; field = 0; timeField = 0; spot = 0; buf = ""; delId = 0; now = Date.now(); editing = true;
    }
    function _new() { sel = -1; _form({ id: 0, h: 7, m: 0, days: 0, label: "" }); }
    function add() { fromSel = sel; _new(); }                          // at once, no animation
    function edit(i) { const a = alarms[i]; if (!a) return; sel = i; _form(a); }
    function cancel() { editing = false; if (sel < 0) sel = Math.min(fromSel, alarms.length - 1); }
    function setField(f) { field = ((f % 7) + 7) % 7; if (field <= 2) timeField = field; buf = ""; }
    function bump(f, d) {
        buf = "";
        if (f === 0) fh = ((fh - 1 + d) % 12 + 12) % 12 + 1;
        else if (f === 1) fm = ((fm + d) % 60 + 60) % 60;
        else if (f === 2) fpm = !fpm;
    }
    function digit(d) {
        if (field > 1) field = 0;
        const r = Alarms.typeDigit(field === 0 ? "h" : "m", buf, d, field === 0 ? fh : fm);
        if (field === 0) fh = r.value; else fm = r.value;
        buf = r.buf;
        if (!r.done) return;
        setField(field + 1);
        if (r.carry) digit(d);
    }
    function toggleDay(i) { fday = i; fdays = fdays ^ (1 << i); }
    function save() {
        if (!editing) return;
        now = Date.now();
        const old = alarms[_index(editId)];
        const a = { id: old ? old.id : Math.max(now, ...alarms.map(x => x.id + 1)), h: f24, m: fm, days: fdays, label: flabel.trim(), on: true, next: 0, snooze: 0, snoozes: 0 };
        a.next = Alarms.nextAt(a, now);
        alarms = Alarms.sorted(alarms.filter(x => x.id !== a.id).concat([a]));
        editing = false;
        sel = _index(a.id);
        spot = 0;
        _save();
    }

    // ── keys (shell.qml hands them over on this page; it keeps Left / Right for itself, to switch to the timer) ──
    // W A S D move about; Up / Down change what is picked (on the list: go through the alarms, like W / S)
    function key(event) {
        const k = event.key, m = event.modifiers;
        const shift = (m & Qt.ShiftModifier) !== 0;
        const mod = (m & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
        const enter = k === Qt.Key_Return || k === Qt.Key_Enter;
        const tabbed = k === Qt.Key_Tab || k === Qt.Key_Backtab;
        const dir = k === Qt.Key_Backtab || shift ? -1 : 1;
        const side = mod ? 0 : k === Qt.Key_A ? -1 : k === Qt.Key_D ? 1 : 0;       // A / D
        const rise = mod ? 0 : k === Qt.Key_W ? -1 : k === Qt.Key_S ? 1 : 0;       // W / S
        const vert = k === Qt.Key_Up ? 1 : k === Qt.Key_Down ? -1 : 0;             // Up / Down
        if (ringing) {
            if (enter) { if (!event.isAutoRepeat) activateRing(); }
            else if (tabbed) cycleRing(dir);
            else if (side) ringSel = side < 0 ? 1 : 2;
            else if (k === Qt.Key_Space) { if (!event.isAutoRepeat) snooze(); }
            else if (k === Qt.Key_Delete || k === Qt.Key_Backspace) stop();
            else return false;
            return true;
        }
        if (opening) return true;
        if (editing) {
            if (tabbed) setField(field + dir);
            else if (enter) { if (!event.isAutoRepeat) { if (field === 5) cancel(); else save(); } }
            else if (field === 4) { if (k === Qt.Key_Down) setField(timeField); else return EditKeys.edit(root, "flabel", "flabelSel", event); }   // letters type
            else if (mod) return false;
            else if (field <= 2) {
                if (side) setField((field + side + 3) % 3);
                else if (rise) setField(rise < 0 ? 4 : 3);
                else if (vert) bump(field, vert * (field === 1 && shift ? 5 : 1));
                else if (k === Qt.Key_P) bump(2, 1);                       // AM / PM
                else if (k >= Qt.Key_0 && k <= Qt.Key_9) digit(k - Qt.Key_0);
                else if (k === Qt.Key_Backspace) buf = "";
                else return false;
            } else if (field === 3) {
                if (side) fday = (fday + side + 7) % 7;
                else if (rise) setField(rise < 0 ? timeField : fday <= 3 ? 5 : 6);
                else if (k === Qt.Key_Space || vert) toggleDay(fday);
                else if (k >= Qt.Key_1 && k <= Qt.Key_7) toggleDay(k - Qt.Key_1);
                else return false;
            } else if (side) setField(side < 0 ? 5 : 6);
            else if (rise < 0 || vert > 0) setField(3);
            else if (k === Qt.Key_Space) { if (field === 5) cancel(); else save(); }
            else return rise !== 0 || vert !== 0;
            return true;
        }
        if (mod) return false;
        if (enter && delId) { if (!event.isAutoRepeat) commit(); }
        else if (vert) step(-vert);
        else if (rise) step(rise);
        else if (side) slide(side);
        else if (tabbed) { if (sel < 0) step(dir); else cycleSpot(dir); }
        else if (enter) { if (!event.isAutoRepeat) { if (sel < 0) addSoon(); else if (spot === 1) setOn(sel); else if (spot === 2) arm(sel); else if (spot === 3) addFly(); else edit(sel); } }
        else if (k === Qt.Key_N || k === Qt.Key_Plus) addFly();
        else if (k === Qt.Key_Space) { if (sel >= 0 && !event.isAutoRepeat) { if (spot === 2) arm(sel); else if (spot === 3) addFly(); else setOn(sel); } }
        else if (k === Qt.Key_Delete || k === Qt.Key_Backspace) { if (sel >= 0) arm(sel); }
        else return false;
        return true;
    }
    // a ringing alarm or the label keeps , . and Left / Right: no switching to the timer from there
    readonly property bool holdsKeys: ringing || (editing && field === 4)

    // ── ringing ───────────────────────────────────────────────────────────────────────────
    property real ringAt: 0
    property int ringSel: 0              // 0 none, 1 Snooze, 2 Stop
    readonly property var ringList: alarms.filter(a => ringIds.indexOf(a.id) >= 0)
    readonly property string ringLabel: { const l = ringList.map(a => a.label).filter(x => x !== ""); return l.length ? l.join("  ·  ") : "Alarm"; }
    function cycleRing(d) { ringSel = ((ringSel + d) % 3 + 3) % 3; }
    function activateRing() { if (ringSel === 1) snooze(); else stop(); }

    function _ring(ids) {
        const fresh = !ringing;
        ringIds = ringIds.concat(ids.filter(i => ringIds.indexOf(i) < 0));
        editing = false; delId = 0; ringSel = 0;
        ringAt = Date.now();
        TimerState.page = 1;
        TimerState.open = true;
        sel = _index(ringIds[0]);
        spot = 0;
        _abort();
        if (IslandState.absorbActive)      // a full-screen window: the panel cannot come out, a notification can
            Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Timer", "-i", "alarm-clock", "Alarm", ringLabel]);
        if (fresh) { _raiseVolume(); _chime(); }
    }
    function _quiet() { ringIds = []; ringSel = 0; bell.running = false; _restoreVolume(); }
    function stop() {
        if (!ringing) return;
        _each(a => { a.snoozes = 0; });
        _quiet();
        TimerState.close();
    }
    function snooze() {
        if (!ringing) return;
        _snooze(0);
        TimerState.tuck();
    }
    function _each(change) {
        const ids = ringIds;
        alarms = alarms.map(a => { if (ids.indexOf(a.id) < 0) return a; const c = Object.assign({}, a); change(c); return c; });
        _save();
    }
    function _snooze(count) {
        const at = Date.now() + snoozeMin * 60000;
        _each(a => { a.on = true; a.snooze = at; a.snoozes = count; });
        now = Date.now();
        _quiet();
    }
    // nobody answered: snooze by itself a few times, then give up
    function _unanswered() {
        const done = ringList.reduce((n, a) => Math.max(n, a.snoozes || 0), 0);
        if (done < autoMax) { _snooze(done + 1); TimerState.close(); return; }
        _missed(ringList.map(a => Object.assign({ at: ringAt }, a)));
        stop();
    }
    function _missed(list) {
        list.forEach(a => Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Timer", "-i", "alarm-clock",
            "Missed alarm", Alarms.clockText(a.at) + (a.label ? "  ·  " + a.label : "")]));
    }

    // the bell: again as soon as it ends, louder over the first half minute; a failed play does not loop
    function _chime() {
        bell.level = Math.round(30000 + 35536 * Math.min(1, (Date.now() - ringAt) / 30000));
        bell.running = true;
    }
    Process {
        id: bell
        property int level: 30000
        command: ["paplay", "--volume=" + level, root.soundFile]
        onExited: (code, status) => { if (code === 0 && root.ringing) root._chime(); }
    }
    Timer {
        interval: 500; repeat: true; running: root.ringing
        onTriggered: { root.now = Date.now(); if (root.now - root.ringAt >= root.ringMaxSec * 1000) root._unanswered(); }
    }

    property var _was: null              // the output as it was, while the alarm has it turned up
    function _raiseVolume() { if (!_was) volume.running = true; }
    Process {
        id: volume
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /Volume:\s*([0-9.]+)(\s*\[MUTED\])?/.exec(text);
                if (!m || !root.ringing) return;
                const level = Number(m[1]), muted = !!m[2];
                if (!muted && level >= root.minVolume) return;
                root._was = { level: level, muted: muted };
                Quickshell.execDetached(["sh", "-c", "wpctl set-volume @DEFAULT_AUDIO_SINK@ " + Math.max(level, root.minVolume) + " && wpctl set-mute @DEFAULT_AUDIO_SINK@ 0"]);
            }
        }
    }
    function _restoreVolume() {
        if (!_was) return;
        Quickshell.execDetached(["sh", "-c", "wpctl set-volume @DEFAULT_AUDIO_SINK@ " + _was.level + " && wpctl set-mute @DEFAULT_AUDIO_SINK@ " + (_was.muted ? 1 : 0)]);
        _was = null;
    }

    // ── the clock and the file ────────────────────────────────────────────────────────────
    function tick() {
        now = Date.now();
        const r = Alarms.due(alarms, now, graceMs);
        if (!r.changed) return;
        alarms = r.list;
        _save();
        if (r.missed.length) _missed(r.missed);
        if (r.ring.length) _ring(r.ring);
    }
    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: root.nextRing > 0 || TimerState.open
        onTriggered: root.tick()
    }

    function _save() { file.setText(JSON.stringify({ alarms: alarms }, null, 2) + "\n"); }
    FileView {
        id: file
        path: root.store
        printErrors: false               // no file until the first alarm
        onLoaded: {
            try { root.alarms = Alarms.clean(JSON.parse(text()).alarms, Date.now()); }
            catch (e) { console.warn("alarms:", e); }
        }
    }
}
