pragma Singleton

import QtQuick
import "root:/theme"
import Quickshell
import Quickshell.Io

// The island's timer: the "timer" mode (Super+R, island/TimerView.qml) and the chip in the base notch
// while one runs. The dial sets the time (`idx`, 15 s steps to 5 minutes, then minutes); Start counts it down from the wall clock (so the display
// cannot drift and a pause keeps exactly what was left). When it ends the panel opens on a "ringing"
// view (the seconds since it went off, Stop, +1m and Reset) and the alarm sound repeats for up to a minute. A Pomodoro runs the whole
// cycle by itself: focus 25, break 5, three times, then focus 25 and a long break of 15, announcing each
// step with a quiet toast and a sound, and the end with the ringing view. In memory only: a shell
// reload drops a running timer.
Singleton {
    id: root

    property bool open: false
    property int page: 0                    // the panel's two pages: 0 the timer, 1 the alarms (island/AlarmState.qml)
    function toggle() { if (open && page === 0) close(); else show(); }
    function show()   { page = 0; open = true; }
    function close()  { open = false; }
    // After Start the panel stays up a moment on the running view (the start animation), then shrinks into
    // the notch and its chip
    function tuck()   { if (open) tuckT.restart(); }
    Timer { id: tuckT; interval: 1300; onTriggered: root.close() }
    // the dial always starts at 20 minutes when the panel opens with nothing running
    onOpenChanged: { runSel = 0; cancelAsk = false; if (open && phase === "idle") { setMinutes(20); sel = 0; } }
    // cancelling a running or paused timer by hand asks first: Enter or the tick does it, anything else leaves it running
    property bool cancelAsk: false
    function askCancel() { if (active && !ringing) cancelAsk = true; }
    onPageChanged: cancelAsk = false

    // The dial's scale, in steps: 15 seconds a step up to 5 minutes (0:15, 0:30, 0:45, 1:00 ... 5:00), then
    // a minute a step up to 3 hours. `idx` is the setting, 1 to maxIdx.
    // The dial is a loop: after the shortest (0:15) comes a blank spacer of `gap` slots, then the
    // longest (3:00:00) and back down; past 3:00:00 forward it comes round to 0:15. `pos` is the setting's
    // position on the unrolled line (every step is one, crossing the spacer adds `gap`), so the dial can
    // travel across the spacer smoothly; `idx` is the step it stands for.
    readonly property int maxIdx: 195
    readonly property int gap: 6
    readonly property int cycle: maxIdx + gap
    function slot(p) { return ((p - 1) % cycle + cycle) % cycle; }          // 0 .. maxIdx-1 a step, then the spacer
    property int pos: 35                    // 20 minutes
    readonly property int idx: slot(pos) + 1
    function secOf(i) { return i <= 20 ? i * 15 : 300 + (i - 20) * 60; }
    function idxOf(sec) { return sec <= 300 ? Math.max(1, Math.round(sec / 15)) : Math.min(maxIdx, 20 + Math.round((sec - 300) / 60)); }
    readonly property int setSec: secOf(idx)
    property string phase: "idle"           // idle | running | paused
    readonly property bool active: phase !== "idle"
    // While a timer runs or its panel is open, notification toasts wait in their queue (IslandState.qml)
    // and show once it is over; only the timer's own alerts and Face ID come through.
    readonly property bool holdToasts: active || open
    property real totalSec: 0
    property real leftSec: 0
    property real endAt: 0                  // ms since epoch, while running

    // one step in direction s (+1 / -1), jumping the spacer
    // The mode Tab has picked in the top row: 0 the dial itself, 1 Pomodoro, 2 25m, 3 5m, 4 15m. Picking one
    // shows its time on the dial; Enter starts it (startSelected). Moving the dial yourself clears it.
    property int sel: 0
    readonly property var modeMinutes: [0, 25, 25, 5, 15]
    function selectMode(i) { sel = ((i % 5) + 5) % 5; if (sel > 0) setMinutes(modeMinutes[sel]); }
    function cycleMode(d)  { selectMode(sel + d); }
    function startSelected() { if (sel === 1) startPomodoro(); else start(); }

    function _step(p, s) { var q = p + s; if (slot(q) >= maxIdx) q += s * gap; return q; }
    function adjust(d) { sel = 0; var p = pos, s = d < 0 ? -1 : 1; for (var n = Math.abs(d); n > 0; --n) p = _step(p, s); pos = p; }
    // set an absolute position (a drag): a spot in the spacer goes to the nearer end of it
    function setPos(p) {
        sel = 0;
        p = Math.round(p);
        var k = slot(p);
        if (k >= maxIdx) p += (k - maxIdx < gap / 2) ? -(k - maxIdx + 1) : (gap - (k - maxIdx));
        pos = p;
    }
    function setIdx(i)     { pos = pos - idx + Math.max(1, Math.min(maxIdx, Math.round(i))); }
    function setSeconds(s) { setIdx(idxOf(s)); }
    function setMinutes(m) { setSeconds(m * 60); }

    property real startSec: 0               // what the running timer (or Pomodoro step) started with: Reset goes back to it
    function _begin(sec) {
        startSec = sec; totalSec = sec; leftSec = sec;
        endAt = Date.now() + sec * 1000;
        phase = "running";
    }
    function start() {
        if (active) return;
        pomo = false;
        _begin(setSec);
    }

    // ── Pomodoro: 8 steps, focus / break ×3, focus / long break ──────────────────────────
    readonly property var pomoPlan: [25, 5, 25, 5, 25, 5, 25, 15]
    property bool pomo: false
    property int pomoStep: 0
    readonly property bool pomoFocus: pomo && pomoStep % 2 === 0
    readonly property string label: !pomo ? ""
        : (pomoStep % 2 === 0 ? "Focus " + (pomoStep / 2 + 1) + "/4" : (pomoStep === 7 ? "Long break" : "Break"))
    function startPomodoro() {
        if (active) return;
        pomo = true; pomoStep = 0;
        _begin(pomoPlan[0] * 60);
    }
    function pause()  { if (phase !== "running") return; leftSec = Math.max(0, (endAt - Date.now()) / 1000); phase = "paused"; }
    function resume() { if (phase !== "paused") return; endAt = Date.now() + leftSec * 1000; phase = "running"; }
    function toggleRun() { if (phase === "running") pause(); else resume(); }
    function cancel() { phase = "idle"; pomo = false; }

    // When a timer ends it rings: the panel opens on a view like the running one, showing how long ago it
    // went off (`overSec`, counting up) and three buttons: Stop, +1m and Reset. The alarm sound repeats for at most a
    // minute and then stops by itself; the panel stays until Stop (or Esc, Enter, Delete); Space is +1m.
    // Stop ends the timer; +1m silences it and runs one more minute.
    readonly property bool ringing: phase === "ringing"
    property real ringAt: 0
    property real overSec: 0
    property string ringLabel: ""
    readonly property string soundFile: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
    readonly property real ringMaxSec: 60
    function stop() { cancel(); close(); }
    function snooze() { if (!ringing) return; _begin(60); pomo = false; tuck(); }
    // Reset silences it and starts the same time again (what it started with; after a Pomodoro, the last step)
    function restart() { if (!ringing) return; _begin(startSec); pomo = false; tuck(); }
    function cycleRing(d) { runSel = ((runSel + d) % 4 + 4) % 4; }     // 0 none, 1 Stop, 2 +1m, 3 Reset
    function activateRing() { if (runSel === 2) snooze(); else if (runSel === 3) restart(); else stop(); }
    function _ring(label) {
        ringLabel = label; ringAt = Date.now(); overSec = 0; leftSec = 0;
        phase = "ringing";
        alarm.running = true;
        show();
    }
    Process {
        id: alarm
        command: ["paplay", root.soundFile]
        // play again right after the clip ends, until a minute is over or the ringing stops; a failed play
        // (nonzero exit, also when it is killed) does not loop
        onExited: (code, status) => { if (code === 0 && root.ringing && root.overSec < root.ringMaxSec) alarm.running = true; }
    }
    Timer {
        interval: 250; repeat: true; running: root.ringing
        onTriggered: {
            root.overSec = Math.max(0, (Date.now() - root.ringAt) / 1000);
            if (root.overSec >= root.ringMaxSec) alarm.running = false;
        }
    }

    // Tab on the running view picks one of its options, left to right, top to bottom: 1 Pause / Resume,
    // 2 Reset, 3 Cancel, 4 -1m, 5 +1m (0: none). Enter does the picked one; with none picked Enter pauses
    // and resumes as before. The pick stays after Enter, so -1m or +1m can be repeated.
    property int runSel: 0
    onPhaseChanged: { runSel = 0; cancelAsk = false; if (phase !== "ringing") alarm.running = false; }
    function cycleRun(d) { runSel = ((runSel + d) % 6 + 6) % 6; }
    function activateRun() {
        if (runSel === 2) reset();
        else if (runSel === 3) askCancel();
        else if (runSel === 4) addSeconds(-60);
        else if (runSel === 5) addSeconds(60);
        else toggleRun();
    }

    // change the time left while it runs or is paused (never below 5 seconds, never above 3 hours); the
    // total moves with it so the progress bar stays true
    function addSeconds(d) {
        if (!active) return;
        var left = phase === "running" ? Math.max(0, (endAt - Date.now()) / 1000) : leftSec;
        var nl = Math.max(5, Math.min(10800, left + d));
        totalSec = Math.max(nl, totalSec + (nl - left));
        leftSec = nl;
        if (phase === "running") endAt = Date.now() + nl * 1000;
    }
    // start again from what it started with (a Pomodoro: the current step); keeps running or paused
    function reset() {
        if (!active) return;
        totalSec = startSec; leftSec = startSec;
        if (phase === "running") endAt = Date.now() + startSec * 1000;
    }
    // the panel's height wraps what it shows: the dial needs more room than the running view
    readonly property int dotsGap: 6        // room between the page dots and what is under them
    readonly property int panelH: page === 1 ? AlarmState.panelH : (phase === "idle" ? 116 : 98) + dotsGap
    readonly property int panelW: page === 1 ? AlarmState.panelW : Theme.timerW
    // on the timer page W A S D are the arrow keys (Left / Right themselves switch the pages; the alarms read W A S D themselves)
    function arrow(k) { return k === Qt.Key_W ? Qt.Key_Up : k === Qt.Key_A ? Qt.Key_Left : k === Qt.Key_S ? Qt.Key_Down : k === Qt.Key_D ? Qt.Key_Right : k; }
    // the widest the time at the notch can be right now (tabular digits), to size the chip once
    readonly property string chipSample: ringing ? (overSec >= 600 ? "+88:88" : "+8:88")
        : Math.ceil(leftSec) >= 3600 ? "8:88:88" : Math.ceil(leftSec) >= 600 ? "88:88" : "8:88"

    // 0..1, how much of the timer is used up (the chip's ring, the panel's bar)
    readonly property real progress: totalSec > 0 ? Math.max(0, Math.min(1, 1 - leftSec / totalSec)) : 0

    function _pad(n) { return (n < 10 ? "0" : "") + n; }
    // 1:00:00 style for the dial's setting, M:SS or H:MM:SS for what is left
    function hms(sec) {
        var s = Math.max(0, Math.round(sec));
        var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        return h + ":" + _pad(m) + ":" + _pad(r);
    }
    function left(sec) {
        var s = Math.max(0, Math.ceil(sec));
        var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        return h > 0 ? h + ":" + _pad(m) + ":" + _pad(r) : m + ":" + _pad(r);
    }
    readonly property string leftText: ringing ? "+" + left(Math.floor(overSec)) : left(leftSec)
    readonly property string setText: hms(setSec)
    // "30 seconds", "1 minute", "1.5 minutes", "25 minutes"
    function durText(sec) {
        if (sec < 60) return Math.round(sec) + " seconds";
        var m = sec / 60;
        var t = (m === Math.floor(m)) ? String(m) : m.toFixed(1);
        return t + (m === 1 ? " minute" : " minutes");
    }

    Timer {
        interval: 250; repeat: true
        running: root.phase === "running"
        onTriggered: {
            root.leftSec = Math.max(0, (root.endAt - Date.now()) / 1000);
            if (root.leftSec <= 0) root._finish();
        }
    }

    function _finish() {
        if (pomo) {
            if (pomoStep < 7) {                       // the next step starts by itself, announced quietly
                pomoStep++;
                var mins = pomoPlan[pomoStep];
                var title = pomoStep % 2 === 0 ? "Back to focus" : (pomoStep === 7 ? "Long break" : "Break time");
                _begin(mins * 60);
                Quickshell.execDetached(["notify-send", "-a", "Timer", "-i", "alarm-clock", title, durText(pomoPlan[pomoStep] * 60)]);
                Quickshell.execDetached(["paplay", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"]);
                return;
            }
            pomo = false;                              // the long break ended: the cycle is done
            _ring("Pomodoro complete");
            return;
        }
        _ring("Timer finished");
    }
}
