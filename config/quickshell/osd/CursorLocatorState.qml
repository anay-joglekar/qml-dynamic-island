pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Shared trigger state for the cursor-locator pulse (osd/CursorLocator.qml).
//
// Replaces wl-find-cursor: that binary can't determine the cursor's position
// without a fresh wl_pointer motion event, so it just hangs doing nothing
// when the mouse is stationary — exactly the situation you're in when you
// need it. `hyprctl cursorpos` always answers, moving or not, so this reads
// position that way instead and draws the pulse itself.
//
// Polls continuously for the whole visible/fade duration, not just once at
// trigger — a one-shot snapshot means the glow keeps fading at wherever the
// cursor WAS the instant you double-tapped Ctrl, so if you move the mouse
// even slightly during that ~1s (e.g. reaching for something) it visibly
// stops matching the cursor. Live polling keeps it locked on.
Singleton {
    id: root

    property real px: 0
    property real py: 0
    property bool shown: false
    // true from the moment the cursor moves until the fade-out finishes
    property bool dismissing: false
    property real startedAt: 0
    property real ax: 0     // where the cursor was when the spotlight appeared
    property real ay: 0

    function find() {
        root.shown = false;         // re-toggle so a repeat trigger restarts the pulse
        root.dismissing = false;
        Qt.callLater(() => { root.startedAt = Date.now(); root.shown = true; poll.running = true; });
    }
    function dismiss() { if (root.shown && !root.dismissing) root.dismissing = true; }
    function finish()  { root.shown = false; root.dismissing = false; }

    Process {
        id: poll
        command: ["hyprctl", "cursorpos"]
        stdout: SplitParser {
            onRead: (line) => {
                var parts = String(line).trim().split(",");
                if (parts.length < 2) return;
                root.px = parseFloat(parts[0]);
                root.py = parseFloat(parts[1]);
                if (!root.shown || root.dismissing) return;
                // 250ms grace re-anchors to the latest position, so the motion
                // that was still settling when you double-tapped Ctrl doesn't
                // dismiss it instantly; after that, any real movement does.
                if (Date.now() - root.startedAt < 250) { root.ax = root.px; root.ay = root.py; return; }
                if (Math.hypot(root.px - root.ax, root.py - root.ay) > 4) root.dismiss();
            }
        }
    }
    Timer {
        interval: 40; repeat: true; running: root.shown
        onTriggered: poll.running = true
    }
}
