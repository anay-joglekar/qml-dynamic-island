pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "root:/launcher"
import "root:/notifications"
import "root:/bar" as BarKit

// Which form the top widget takes, PLUS (multi-monitor pass) the shared
// mode-machine itself: mode/wantMode/transitioning/fullscreen/hidden used to
// live directly on Island.qml's single PanelWindow, but there are now two of
// those (one per screen — see shell.qml's Variants), so the single source of
// truth moved here. Only the currently-focused screen's Island.qml instance
// ever actually animates into a mode (see that file's `isFocused`-gated
// local mirrors and Connections); the unfocused one always renders base/idle
// regardless of what this object says. shell.qml's IPC handlers and the
// expand-click-away scrim read/call this object directly now, not a
// particular Island instance (there's no longer a single one to name).
Singleton {
    id: root

    // Base-notch content: clock (default) vs. battery meter (Super+Z —
    // island/BatteryMeter.qml). A session toggle, not a persisted preference
    // — resets to clock on shell restart.
    property bool baseBattery: false
    // Super+Z while the volume/brightness OSD is up: the OSD is dismissed at once and the battery
    // swipe plays as soon as the notch is back at rest (a beat later), instead of the OSD
    // sitting out its own timer first. A second press during that beat cancels the first.
    function toggleBaseBattery() {
        if (batteryToggleT.running) { batteryToggleT.stop(); return; }
        if (BarKit.OsdState.shown) { BarKit.OsdState.dismiss(); batteryToggleT.restart(); return; }
        baseBattery = !baseBattery;
    }
    Timer { id: batteryToggleT; interval: 300; onTriggered: root.baseBattery = !root.baseBattery }

    // Plug / unplug: instead of a notification, the notch swipes to the battery meter for 2 s
    // and swipes back (BatteryAlert calls this). Only when the island is simply at rest — a
    // panel, the auth notch or a fullscreen window means the swipe wouldn't be seen anyway.
    property bool glanceBattery: false
    readonly property bool showBattery: baseBattery || glanceBattery
    function batteryGlance() {
        if (baseBattery || absorbActive || mode !== "base" || wantMode !== "base") return;
        glanceBattery = true;
        glanceTimer.restart();
    }
    Timer { id: glanceTimer; interval: 2000; onTriggered: root.glanceBattery = false }

    // ── Which monitor is focused ────────────────────────────────────────
    // Drives which Island.qml instance runs the real mode machine below.
    // Hyprland already fires focusedmonv2 on pure mouse movement across
    // outputs (follow_mouse=1, hypr/modules/input.lua) — same signal
    // Island.qml already consumed pre-multi-monitor for fullscreen
    // tracking below, so this needed no new cursor-tracking infrastructure.
    // A direct binding (not an imperative push off the raw event) so it
    // can't race Hyprland's IPC connection populating focusedMonitor
    // asynchronously after startup — confirmed live: with an imperative
    // version, both screens showed as unfocused after a qs restart until
    // the next real focus change, since no focusedmonv2 fires for a
    // monitor that was ALREADY focused before the restart.
    readonly property string focusedScreenName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""

    // ── Mode state machine ───────────────────────────────────────────────
    // base/weather/search/workspace/notif/osd/media/power/auth — see
    // Island.qml's header comment for what each one means. "workspace" is
    // the FULL all-workspaces overview (Super+Shift+W, WorkspaceState.
    // overviewOpen) — the original 10-tab switcher, click-to-jump. It's
    // distinct from Super+W's quick per-monitor glance (WorkspaceState.open,
    // Island.qml's wsGlanceHost), which is NOT part of this mode machine at
    // all — a base-notch content layer, same tier as the clock/battery swap,
    // shown on every screen regardless of focus (see Island design
    // discussion 2026-10-04 for why the two are separate). This object only
    // tracks what SHOULD be true; actually animating it (shape, exclusive
    // zone, content fades) stays per-instance in Island.qml since that's
    // the only place a `shape` to animate actually exists.
    property string mode: "base"
    property string wantMode: "base"
    property bool   transitioning: false
    property bool   fullscreen: false
    property bool   hidden: false


    // the calendar is its own mode ("calendar", Super+C) — drop its open flag whenever the mode
    // actually leaves (Super+C again, absorb, another mode preempting)
    onModeChanged: {
        if (mode !== "calendar") CalState.open = false;
        // a toast that arrived during Face ID (or while a queued panel was opening) was held
        // back — show it now that the island is back at rest with nothing else wanted
        if (mode === "base" && wantMode === "base" && toastShowable() && !AuthState.open)
            root.requestMode("notif");
        // the calendar comes back after a priority toast, once no toast is left to show (held ones stay queued behind it); anything else opening cancels it
        else if (mode === "base" && wantMode === "base" && _calResume >= 0 && !toastShowable() && !AuthState.open) {
            const p = _calResume; _calResume = -1;
            CalState.show(p);
        } else if (mode === "base" && wantMode === "base" && _shelfResume && !toastShowable() && !AuthState.open) {
            _shelfResume = false;
            ShelfState.cancel();
            ShelfState.open = true;          // as it was left, without taking anything off the clipboard
        } else if (mode !== "notif" && mode !== "base") { _calResume = -1; _shelfResume = false; }
    }

    readonly property bool absorbActive: fullscreen || hidden

    // Is there a toast that may be shown right now? Not while a running timer (or its panel) holds the
    // toasts back, except the timer's own alerts.
    // The open calendar panel (either page) holds them too, except system priority ones (Notifs.isPriority); one of those
    // interrupts the panel and it comes back afterwards (_calResume).
    property int _calResume: -1          // the calendar page to bring back after a priority toast took over the notch, or -1
    // The open file shelf holds toasts the same way (only Esc or the author opening something else may close it)
    property bool _shelfResume: false    // the shelf comes back after a priority toast took over the notch
    function toastHeldFor(t) {
        if (!t) return false;
        const timerHold = TimerState.holdToasts && String(t.appName) !== "Timer";
        const calHold = (CalState.open || _calResume >= 0) && !Notifs.isPriority(t);
        const shelfHold = (ShelfState.open || _shelfResume) && !Notifs.isPriority(t);
        return timerHold || calHold || shelfHold;
    }
    function toastShowable() {
        const t = Notifs.currentToast;
        if (!t) return false;
        return !toastHeldFor(t);
    }
    readonly property bool expanded: mode === "weather" || mode === "search" || mode === "power" || mode === "notifs" || mode === "timer" || mode === "calendar" || mode === "shelf"
                                   || (mode === "media" && BarKit.MediaState.pinned)

    // ── fullscreen tracking (moved from Island.qml unchanged) ─────────────
    function activeIsFullscreen(): bool {
        const o = Hyprland.activeToplevel && Hyprland.activeToplevel.lastIpcObject;
        return !!(o && (o.fullscreen & 2));   // 2 = FSMODE_FULLSCREEN (1 = maximised)
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "fullscreen")
                root.fullscreen = event.data === "1";
            else if (event.name === "activewindowv2" || event.name === "workspacev2"
                  || event.name === "focusedmonv2" || event.name === "closewindow") {
                root.fullscreen = root.activeIsFullscreen();
            } else if (event.name === "monitoraddedv2") {
                // autostart.lua's wallpaper restore is a one-shot "apply to
                // all outputs" at session start — a monitor plugged in later
                // (exactly what just happened: DP-2 added after launch)
                // never got it, and sat on awww's flat black default. Same
                // restore command, re-run on every new output so this
                // doesn't silently recur on the next dock/undock/reboot.
                Quickshell.execDetached(["sh", "-c",
                    "f=$(cat ~/.config/quickshell/wallpaper-prefs.txt 2>/dev/null) && [ -f \"$f\" ] && awww img \"$f\" --transition-type none"]);
            }
        }
    }
    Component.onCompleted: root.fullscreen = root.activeIsFullscreen()

    // What a non-base mode falls back to when it closes: the overview
    // wide notch if it's pinned open, otherwise the bare notch. (Does NOT
    // check WorkspaceState.open — the quick glance isn't a mode, see above.)
    function _exitTarget() { return WorkspaceState.overviewOpen ? "workspace" : "base"; }

    // ── Face ID has priority ─────────────────────────────────────────────
    // While an auth flow is open (scan, not-recognised, password, success hold) nothing
    // else may take the island and nothing cancels it — only Esc (AuthBar) or the flow
    // itself ending does. Requests made meanwhile wait and run once it closes:
    //   • user actions (Super+A/C/K/U, tasks, launcher, overview, media pin) go through
    //     deferForAuth() from shell.qml's IPC handlers — latest "panel" request wins;
    //   • a volume/brightness change shows its level in a quick popup afterwards;
    //   • a notification toast simply stays the current toast and shows afterwards.
    // requestMode() itself ignores everything but "auth" while it's open, so internal
    // callers (focus changes, media peek, the toast) can't cancel it either.
    property var _deferred: ({})
    function deferForAuth(key, fn) {
        if (!AuthState.open) return false;
        root._deferred[key] = fn;
        return true;
    }
    function _showOsdAgain() { BarKit.OsdState.shown = false; BarKit.OsdState.resetHide(); }
    function _flushAuthQueue() {
        if (AuthState.open) return;
        const d = root._deferred;
        root._deferred = ({});
        // a queued panel wins over the popup / toast (they would only preempt it)
        if (d.panel)                    d.panel();
        else if (d.osd)                 d.osd();
        else if (toastShowable())       root.requestMode("notif");
    }

    // ── Mode switching: how to leave each mode ───────────────────────────
    // EVERY panel must be reachable from every other panel. requestMode(m)
    // closes whatever mode is open by calling its entry here, then switches.
    // A NEW feature that opens through the mode machine needs exactly two
    // things: an entry below that closes its own state, and a Connections
    // block whose "closed" branch calls `root._closed("<mode>")` (never
    // requestMode(_exitTarget()) directly — that's what broke switching).
    property bool _switching: false
    readonly property var _closers: ({
        "media":  function() { BarKit.MediaState.close(); },          // pinned drives a keyboard submap that must be released
        "search": function() { if (LauncherState.open) LauncherState.hide(); },   // unmaps the keystroke-capture window
        "notifs": function() { NotifCenterState.close(); },
        "timer":  function() { TimerState.close(); },
        "calendar": function() { CalState.close(); },
        "shelf":  function() { ShelfState.close(); },
        "power":  function() { PowerState.close(); }                  // also resets the powermenu submap
    })
    // A mode's own state reports it closed (user dismissed it, timer, etc.):
    // fall back to the notch/overview — unless we're mid-switch to another mode.
    function _closed(name) {
        if (_switching) return;
        if (root.mode === name || root.wantMode === name) root.requestMode(root._exitTarget());
    }

    // The single entry point for every mode change (see Island.qml's
    // original header comment for the full race-condition rationale —
    // unchanged here, just stripped of the shape-animation tail, which
    // lives in each focused Island.qml instance's own Connections now).
    function requestMode(m) {
        // Face ID has priority: while an auth flow is open (see above) nothing but "auth"
        // itself may change the mode — this also protects the success hold, since `open`
        // only drops when the flow is truly over. (_finish() sets open=false before the
        // "closed" handler's requestMode(), so that call still goes through.)
        if (m !== "auth" && AuthState.open) return;
        if (m !== "osd" && m !== "media" && m !== "base") root._mediaResume = false;

        const bypassModes  = ["auth", "osd", "notif"];
        const bypassesAbsorb = bypassModes.includes(m) || bypassModes.includes(root.mode)
                             || bypassModes.includes(root.wantMode);
        if ((root.absorbActive && !bypassesAbsorb) || m === root.wantMode) return;
        // Leaving whatever is currently open: close its own state FIRST (see
        // _closers). `_switching` stops every mode's "I closed" handler from
        // re-requesting the notch while this request is in flight — that
        // re-request used to overwrite `m`, so going from one panel to another
        // landed on the notch instead.
        _switching = true;
        for (const k in _closers)
            if (k !== m && (root.mode === k || root.wantMode === k)) _closers[k]();
        _switching = false;
        root.wantMode = m;
        root.transitioning = true;
        // The shape-animation decision (drain-first / apply-direct /
        // collapse-first) depends on `shape.absorbT`/`expandT`/etc, which
        // only exist on a particular Island.qml instance — the focused
        // one reacts to wantMode changing just below via its own
        // Connections (see Island.qml).
    }

    // Bookkeeping only — resets shared state and closes other singletons
    // when fullscreen/hidden kicks in. The actual drain-into-bezel
    // animation is per-instance (see Island.qml's own onAbsorbActiveChanged
    // equivalent, gated to the focused screen only).
    onAbsorbActiveChanged: {
        if (AuthState.open || root.mode === "osd" || root.mode === "notif"
                            || root.wantMode === "osd" || root.wantMode === "notif") return;
        if (absorbActive) {
            if (LauncherState.open) LauncherState.hide();
            WorkspaceState.overviewOpen = false;
            if (BarKit.MediaState.pinned) BarKit.MediaState.close();
            root.mode = "base"; root.wantMode = "base"; root.transitioning = false;
        }
    }

    // Launcher open/close (Super+Space, and the clip / wallpaper / write
    // shortcuts) routes through the mode machine.
    Connections {
        target: LauncherState
        function onOpenChanged() {
            if (LauncherState.open) root.requestMode("search");
            else root._closed("search");
        }
    }
    // Super+W (WorkspaceState.open) no longer routes through the mode
    // machine at all — see Island.qml's wsGlanceHost, a base-notch content
    // layer driven directly off WorkspaceState.open, same tier as the
    // clock/battery swap.

    // Super+Shift+W pins/unpins the full-overview stadium (WorkspaceState.
    // overviewOpen) — the original all-workspaces switcher, distinct from
    // Super+W's glance above.
    Connections {
        target: WorkspaceState
        function onOverviewOpenChanged() {
            if (WorkspaceState.overviewOpen) root.requestMode("workspace");
            else if (root.wantMode === "workspace" || root.mode === "workspace")
                root.requestMode(root._exitTarget());
        }
    }

    // Auth mode (Face ID / polkit). AuthState.open drives the mode.
    Connections {
        target: AuthState
        function onOpenChanged() {
            if (AuthState.open) root.requestMode("auth");
            else { root._closed("auth"); Qt.callLater(root._flushAuthQueue); }
        }
    }
    // Notification toast.
    Connections {
        target: Notifs
        function onCurrentToastChanged() {
            if (Notifs.currentToast) {
                // the media player holds the island: the toast waits (it stays Notifs.currentToast, the
                // queue behind it too) and shows once the player has closed, via onModeChanged above
                if (BarKit.MediaState.pinned || root.mode === "media" || root.wantMode === "media") return;
                // a running timer (or its open panel) holds every toast but its own: they wait in the
                // queue and show when it is over (see the TimerState connection below)
                if (root.toastHeldFor(Notifs.currentToast)) {
                    if (root.mode === "notif" || root.wantMode === "notif") root.requestMode(root._exitTarget());
                    return;
                }
                // a priority toast over the open calendar: remember the page, it returns when the toast is gone
                if (root.mode === "calendar" && CalState.open) root._calResume = CalState.page;
                if (root.mode === "shelf" && ShelfState.open) root._shelfResume = true;
                root.requestMode("notif");
            }
            else if (root.mode === "notif" || root.wantMode === "notif")
                root.requestMode(root._exitTarget());
        }
    }
    // The media player comes back after a volume/brightness popup that interrupted it. Cleared when
    // anything else is asked for meanwhile (another panel, a user pin), so it never overrides that.
    property bool _mediaResume: false
    property var _resumePlayer: null
    function _resumeMedia() {
        if (!_mediaResume) return;
        _mediaResume = false;
        if (BarKit.MediaState.pinned || AuthState.open) return;
        BarKit.MediaState.toggle();
        BarKit.MediaState.selectedPlayer = _resumePlayer;
    }
    // Volume/brightness OSD.
    Connections {
        target: BarKit.OsdState
        function onShownChanged() {
            if (BarKit.OsdState.shown) {
                if (AuthState.open) root._deferred.osd = root._showOsdAgain;   // show the level after Face ID
                else {
                    // the popup takes the island, which closes the media player; remember it was open
                    // (and which source it showed) and bring it back when the popup is gone
                    if (BarKit.MediaState.pinned && (root.mode === "media" || root.wantMode === "media")) {
                        root._mediaResume = true;
                        root._resumePlayer = BarKit.MediaState.selectedPlayer;
                    }
                    root.requestMode("osd");
                }
            }
            else if (root.mode === "osd" || root.wantMode === "osd") {
                root.requestMode(root._exitTarget());
                root._resumeMedia();
            }
        }
    }
    // Media player — off MediaState.expanded, not just pinned (auto-peek).
    Connections {
        target: BarKit.MediaState
        function onExpandedChanged() {
            if (BarKit.MediaState.expanded) root.requestMode("media");
            else root._closed("media");
        }
    }
    // Notification center.
    Connections {
        target: NotifCenterState
        function onOpenChanged() {
            if (NotifCenterState.open) root.requestMode("notifs");
            else root._closed("notifs");
        }
    }
    // Toasts held back for the timer: the flag the queue needs, and the release
    Binding { target: Notifs; property: "toastHeld"; value: TimerState.holdToasts || CalState.open || root._calResume >= 0 || ShelfState.open || root._shelfResume }
    // Calendar (Super+C) and tasks (Super+Shift+T): one panel with two pages (CalState.page), independent of the weather panel (Super+A).
    Connections {
        target: CalState
        function onOpenChanged() {
            if (CalState.open) root.requestMode("calendar");
            else root._closed("calendar");
        }
    }
    // File shelf (Super+Shift+I).
    Connections {
        target: ShelfState
        function onOpenChanged() {
            if (ShelfState.open) root.requestMode("shelf");
            else root._closed("shelf");
        }
    }
    // Timer (Super+R).
    Connections {
        target: TimerState
        function onHoldToastsChanged() {
            if (toastShowable() && root.mode === "base" && root.wantMode === "base" && !AuthState.open)
                root.requestMode("notif");
        }
        function onOpenChanged() {
            if (TimerState.open) root.requestMode("timer");
            else root._closed("timer");
        }
    }
    // Power menu (Super+K).
    Connections {
        target: PowerState
        function onOpenChanged() {
            if (PowerState.open) root.requestMode("power");
            else root._closed("power");
        }
    }
}
