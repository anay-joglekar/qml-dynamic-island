pragma Singleton

import Quickshell

// Power menu open/closed state — drives Island.qml's "power" mode, the same
// way MediaState.pinned drives "media". Toggled by Super+K (qs ipc call power toggle).
//
// Also drives the Hyprland "powermenu" submap (L/S/R/U letter shortcuts —
// see keybinds.lua) the same way MediaState.onPinnedChanged drives
// "mediaplayer" — entering/exiting reactively off this property, not off the
// keybind directly, so every close path (click-away/Esc scrim, another
// mode's shortcut, fullscreen absorb) resets the submap too, not just the
// letter keys themselves.
Singleton {
    id: root

    property bool open: false
    // Restart and power off take two goes: the first arms ("reboot" / "shutdown"), the same key or button again, or Enter,
    // does it; Esc or closing the menu takes the question back
    property string armed: ""
    function ask(kind) { if (!open) return; if (armed === kind) run(kind); else armed = kind; }
    function confirm() { if (armed === "") return false; run(armed); return true; }

    onOpenChanged: {
        armed = "";
        Quickshell.execDetached(["hyprctl", "dispatch", open ? "hl.dsp.submap('powermenu')" : "hl.dsp.submap('reset')"]);
    }

    function toggle() { open = !open; }
    function close()  { open = false; }

    // Sleep, restart and power off. The notch shrinks back first and only then does anything else happen, so the animation is
    // never cut off by the machine going down (running the command at once froze the screen mid-shrink for about a second):
    //   sleep: the notch shrinks, the screen locks with the veil sweep (Super+L's), and once the lock is up the machine suspends
    //   restart / power off: the notch shrinks, then the command runs
    // It runs as a detached shell script so it carries on if the shell reloads. `dry` is sleep without the suspend: it unlocks
    // again at the end (for testing the sequence).
    readonly property string shrinkWait: "0.3"          // the power panel's collapse (0.28 s), so the next step follows straight on
    function run(kind) {
        close();
        // lock with the veil sweep and wait for it; if it has not come up in 4 s, ask for the immediate lock once. It only goes on once the
        // screen reports locked: never a suspend with the desktop open. If the lock will not come up, nothing sleeps and a notification says so
        const lockUp = "qs ipc call lock lockSmooth; n=0; while [ $n -lt 40 ] && [ \"$(qs ipc call lock isLocked)\" != true ]; do sleep 0.1; n=$((n+1)); done; "
                     + "if [ \"$(qs ipc call lock isLocked)\" != true ]; then qs ipc call lock lock; sleep 1; fi; "
                     + "if [ \"$(qs ipc call lock isLocked)\" = true ]; then sleep 0.4; ";
        const lockFail = "; else notify-send -a Power \"Couldn't lock the screen\" \"Not going to sleep\"; fi";
        const script = kind === "sleep"    ? "sleep " + shrinkWait + "; " + lockUp + "systemctl suspend" + lockFail
                     : kind === "dry"      ? "sleep " + shrinkWait + "; " + lockUp + "qs ipc call lock unlock" + lockFail
                     : kind === "reboot"   ? "sleep " + shrinkWait + "; systemctl reboot"
                     : kind === "shutdown" ? "sleep " + shrinkWait + "; systemctl poweroff" : "";
        if (script !== "") Quickshell.execDetached(["sh", "-c", script]);
    }
}
