pragma Singleton

import Quickshell
import Quickshell.Hyprland

// Two independent Super+W-family toggles (island redesign, 2026-10-04):
//   open        — Super+W, the quick per-monitor glance (Island.qml's
//                 wsGlanceHost). NOT part of the mode machine — a base-pill
//                 content layer shown on every screen regardless of focus,
//                 same tier as the clock/battery swap. Survives focus
//                 changes and fullscreen/hidden on purpose.
//   overviewOpen — Super+Shift+W, the full all-workspaces switcher (the
//                 original 10-tab WorkspaceTabs.qml view, click-to-jump).
//                 Takes the keyboard while it shows (shell.qml's scrim).
//                 DOES go through Island.qml's mode machine (requestMode
//                 "workspace") same as weather/search — focused-screen-only,
//                 force-closed by fullscreen/hidden, same as before.
// Both transient: never persisted, always start closed on shell startup.
//   Toggle:  qs ipc call island workspaces / workspacesOverview
Singleton {
    id: root

    property bool open: false
    function toggle() { open = !open; }

    property bool overviewOpen: false
    function toggleOverview() { overviewOpen = !overviewOpen; }
    onOverviewOpenChanged: pick = -1

    // the keyboard in the overview (shell.qml's scrim): `pick` is the workspace Enter would go to, -1 while none is
    property int pick: -1
    readonly property int focused: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1
    function _shown() {                       // the workspaces with a tab: those that exist and the focused one
        const ids = Hyprland.workspaces.values.map((w) => w.id).concat([focused]);
        return ids.filter((id, i) => id >= 1 && id <= 10 && ids.indexOf(id) === i).sort((a, b) => a - b);
    }
    function step(d) {
        const a = _shown();
        if (a.length === 0) return;
        const i = a.indexOf(pick > 0 ? pick : focused);
        pick = a[i < 0 ? 0 : (i + d + a.length) % a.length];
    }
    function go(id) {                         // jump there and close the overview; no pick: just close
        overviewOpen = false;
        if (id >= 1 && id !== focused) Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
    }
}
