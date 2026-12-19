pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Keep unlocked (Super+Shift+L, or the open padlock beside Wi-Fi, VPN and DND in the Super+A panel): while on, the idle
// timer does not lock the screen. The switch is a file in the runtime directory, which hypr/scripts/idle-lock.sh looks
// for: it survives shell reloads and is gone after a restart. Super+L, the power menu and sleep lock as ever.
Singleton {
    id: root

    property bool on: false
    readonly property string flag: Quickshell.env("XDG_RUNTIME_DIR") + "/hyprshell-keep-unlocked"

    function set(v) {
        on = v;
        Quickshell.execDetached(v ? ["touch", flag] : ["rm", "-f", flag]);
    }
    function toggle() { set(!on); }

    Process {
        running: true
        command: ["test", "-e", root.flag]
        onExited: (code) => { root.on = code === 0; }
    }
}
