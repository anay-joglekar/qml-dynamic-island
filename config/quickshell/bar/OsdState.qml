pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Shared volume + brightness state consumed by the workspace-pill OSD slider.
// Replacing the old Osd.qml popup which is now disabled in shell.qml.
Singleton {
    id: root

    property bool shown: false
    property bool ready: false
    property string type: "volume"          // "volume" | "brightness"

    // Set while brightness/volume is being driven from inside a panel's own
    // slider (e.g. SettingsPanel's display page) — suppresses the top-bar
    // OSD pill so it doesn't pop up over a control the user is already using.
    property bool suppressed: false

    // On from the start of a lock until 1 s after the unlock reveal has finished, like the notification hold (shell.qml binds it
    // to Lock.holdNotifs). Level changes in that time are not shown, now or afterwards.
    property bool lockHold: false
    onLockHoldChanged: if (lockHold) dismiss()

    // the one way the OSD comes up; false while it is held
    function _show(kind) {
        if (lockHold) return false;
        type = kind; shown = true; hideT.restart();
        return true;
    }

    // ---- Volume (Pipewire — auto-reacts to ANY wpctl / key change) ----------
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real vol: (sink && sink.audio) ? Math.min(1, sink.audio.volume) : 0
    readonly property bool muted: (sink && sink.audio) ? sink.audio.muted : false
    onVolChanged:   if (ready) _show("volume")
    onMutedChanged: if (ready) _show("volume")

    // ---- Brightness (device-agnostic via brightnessctl, 350 ms poll) --------
    // brightnessctl -m → "name,class,current,percent,max" for the backlight
    // class (works regardless of the actual device name, e.g. amdgpu_bl1).
    property real bright: 0
    Process {
        id: bproc
        command: ["brightnessctl", "-c", "backlight", "-m"]
        stdout: SplitParser { onRead: (l) => {
            var f = String(l).split(",");
            if (f.length >= 5) {
                var cur = parseInt(f[2]), max = parseInt(f[4]);
                if (max > 0 && !isNaN(cur)) root.bright = cur / max;
            }
        } }
    }
    Timer { interval: 120; running: true; repeat: true; triggeredOnStart: true; onTriggered: bproc.running = true }
    onBrightChanged: if (ready && !suppressed) _show("brightness")

    readonly property real value: type === "brightness" ? bright : vol

    // ---- Timers -------------------------------------------------------------
    Component.onCompleted: readyT.start()
    Timer { id: readyT; interval: 1500; onTriggered: root.ready = true }
    Timer { id: hideT;  interval: 2400; onTriggered: root.shown = false }

    function resetHide() { _show(type) }
    // close the OSD now instead of waiting out its timer (something else wants the notch)
    function dismiss() { hideT.stop(); shown = false }

    // Emitted when the user presses a key that hits the 0% or 100% boundary.
    signal buzzed()

    // Called by the "osd" IPC handler after each volume/brightness key press.
    // Shows the OSD regardless of whether the value changed, and fires buzzed()
    // when the key can't move the value further (already at the limit).
    function showVol(dir) {
        if (!_show("volume")) return;
        Qt.callLater(() => {
            if ((dir === "up"   && vol  >= 0.99) ||
                (dir === "down" && vol  <= 0.01)) buzzed();
        });
    }
    function showBri(dir) {
        if (!_show("brightness")) return;
        Qt.callLater(() => {
            if ((dir === "up"   && bright >= 0.99) ||
                (dir === "down" && bright <= 0.01)) buzzed();
        });
    }

    // ---- Slider → system (THROTTLED, not debounced) ------------------------
    // A debounce only fires after motion STOPS, so a continuous drag wouldn't
    // change anything until you paused — that was the lag. A throttle applies
    // the first change instantly, then at most once per ~35 ms while dragging,
    // and stops when idle. Smooth and immediate.
    property real _pending: 0
    property bool _dirty: false

    Process { id: setVolProc; command: ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", Math.round(root._pending * 100) + "%"] }
    Process { id: setBriProc; command: ["brightnessctl", "-c", "backlight", "set", Math.round(root._pending * 100) + "%"] }

    function _apply() {
        if (type === "brightness") setBriProc.running = true;
        else                       setVolProc.running = true;
    }
    Timer {
        id: throttleT; interval: 35; repeat: true; running: false
        onTriggered: { if (root._dirty) { root._dirty = false; root._apply(); } else throttleT.stop(); }
    }
    function setValue(v) {
        _pending = Math.max(0, Math.min(1, v));
        if (!throttleT.running) { _dirty = false; _apply(); throttleT.start(); }  // first change is instant
        else _dirty = true;                                                       // subsequent: next tick
    }
}
