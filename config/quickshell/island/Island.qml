import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/theme"
import "root:/launcher"
import "root:/notifications"
import "root:/bar" as BarKit
import "wsGlyph.js" as WsGlyph

// Top-centre widget: the notch (flush to the bezel, concave flares). One
// parametric silhouette that, on click, expands into a wide rounded-rect panel.
// Fullscreen or Super+Shift+H drains it up into the top bezel.
//
// One instance per monitor (see shell.qml's Variants over Quickshell.screens).
// The actual mode machine (mode/wantMode/requestMode/absorbActive/etc.) lives
// in IslandState.qml now, shared across both instances — only the instance on
// the currently-focused screen (IslandState.focusedScreenName) mirrors it for
// real; the other always renders "base" and shows its screen number instead
// of the clock. See the `mode`/`wantMode`/etc. readonly properties below —
// everything past that point in this file reads those LOCAL mirrors, not
// IslandState directly, so it behaves exactly as it did pre-multi-monitor.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData

    // Handy dictation state (island/DictationState.qml), handed in by shell.qml. The notch plays
    // a staged sequence on the focused screen:
    //   start : the clock slides out and the notch shrinks to the mic, the mic pops in (red),
    //           then the notch opens out to show the waveform
    //   stop  : the waveform closes, the notch shrinks back to the mic, the mic turns white while
    //           Handy transcribes
    //   done  : the notch opens out again around the returning clock
    property var dictation: null
    readonly property string dictPhase: (isFocused && dictation !== null) ? dictation.phase : "idle"
    property real dictFadeT: 0       // 0 clock .. 1 dictation layer (slides, fades, sets the notch width)
    // The clock must be gone by the time the notch has visibly narrowed (and, on the way back,
    // only appear once the notch is wide again), or the narrowing notch clips a half-faded
    // clock: the clock fades over the first ~45% of the motion, the notch resizes over the
    // part after the first fifth, so the two overlap and neither is ever seen alone.
    readonly property real dictHideT: Math.max(0, 1 - dictFadeT * 2.2)
    readonly property real dictWidthT: Math.max(0, Math.min(1, (dictFadeT - 0.2) / 0.8))
    property real dictMicT: 0        // the mic popping in
    property real dictBarsT: 0       // the waveform opening out
    property bool dictMicRed: false  // red mic while recording, white while transcribing
    // how far the clock / battery slide out as the notch shrinks around the mic
    readonly property real dictSlide: 36

    // New-playback signal (MediaState.signalOn): for a few seconds after something starts playing,
    // the base notch widens around the clock, the playing app's icon at the left corner and a live
    // visualiser at the right. Only on the focused screen and only at rest (not over a panel, the
    // dictation visual or the workspace glance); it never opens the player or moves windows.
    readonly property bool bloomWanted: isFocused && BarKit.MediaState.signalOn && dictPhase === "idle" && !TimerState.active && !netChipWanted
                                        && IslandState.mode === "base" && IslandState.wantMode === "base" && !IslandState.absorbActive
    property real bloomT: bloomWanted ? 1 : 0
    Behavior on bloomT { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    // The media flash is as long as the timer chip with a five-character time (36 px wide), with the same
    // gaps (timerGap): the icon at the left concentric with the corner, the visualiser (26 px) at the right,
    // the clock moved by the amount that makes the two gaps equal.
    readonly property real bloomExtra: Math.max(36, clock.implicitWidth + 36 + 2 * timerGap - 70)
    readonly property real bloomClockDx: 10 - 26 / 2

    // The timer chip: while a timer runs or is paused (island/TimerState.qml) the base notch widens
    // around the clock, a progress ring at the left corner and the time left at the right. It belongs to
    // the focused screen's resting notch; panels, the OSD, the overview, dictation and the drain into the
    // bezel only fade and reshape it along with everything else in the notch (timerChip below).
    readonly property bool timerChipWanted: isFocused && TimerState.active && !NetState.open
    property real timerT: timerChipWanted ? 1 : 0
    Behavior on timerT { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    // Do Not Disturb (island/DndChip.qml): the waiting count left, the bell-off disc right, on the same notch. The media
    // flash and the network glance (which has its own moon) take its place while they are up.
    readonly property bool dndChipWanted: isFocused && Notifs.dnd && !NetState.open && !bloomWanted
    property real dndT: dndChipWanted ? 1 : 0
    Behavior on dndT { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    // what the timer and Do Not Disturb add to the notch's width, and how far they move the clock (island/NotchSides.qml:
    // equal gaps either side of it, whether the time is 4:49, 11:58 or 1:05:00)
    readonly property real timerGap: notchSides.gap
    readonly property real sidesExtra: notchSides.extra(clock.implicitWidth)
    readonly property real sidesDx: notchSides.shift

    // The network glance (Super+Shift+I, island/NetState.qml): the notch widens like the timer chip, signal
    // bars in the ring's place at the left corner and the VPN shield (netIconW wide) at the right, the same
    // gaps (timerGap). It takes the place of the timer chip and the media flash while it is up.
    readonly property bool netChipWanted: isFocused && NetState.open && dictPhase === "idle"
                                          && IslandState.mode === "base" && IslandState.wantMode === "base" && !IslandState.absorbActive
    property real netT: netChipWanted ? 1 : 0
    Behavior on netT { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    readonly property real netIconW: 38
    readonly property real netBarsShift: 3.2     // the bars sit this much further in than a ring would (see netHost.barsDx), the notch grows by it
    readonly property real netExtra: Math.max(36, clock.implicitWidth + netIconW + 2 * timerGap - 70 + netBarsShift)
    readonly property real netClockDx: 10 - netIconW / 2 + netBarsShift / 2

    // Hovering the base notch swipes the clock out and today's date in, like the battery
    // carousel, and back when the hover ends. Only on the clock view: the battery keeps its own
    // hover (the percentage), and dictation or the Super+W glance take precedence.
    readonly property bool dateWanted: isFocused && hover.hovered && !IslandState.showBattery
                                       && dictPhase === "idle" && !WorkspaceState.open
    property real dateT: dateWanted ? 1 : 0
    Behavior on dateT { NumberAnimation { duration: 380; easing.type: Easing.InOutCubic } }
    onDictPhaseChanged: {
        dictToRec.stop(); dictToProc.stop(); dictToIdle.stop();
        if (dictPhase === "recording") dictToRec.start();
        else if (dictPhase === "processing") dictToProc.start();
        else dictToIdle.start();
    }
    SequentialAnimation {
        id: dictToRec
        ScriptAction { script: root.dictMicRed = true }
        ParallelAnimation {
            NumberAnimation { target: root; property: "dictFadeT"; to: 1; duration: 280; easing.type: Easing.InOutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 140 }
                NumberAnimation { target: root; property: "dictMicT"; to: 1; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
            }
        }
        PauseAnimation { duration: 60 }
        NumberAnimation { target: root; property: "dictBarsT"; to: 1; duration: 340; easing.type: Easing.OutCubic }
    }
    SequentialAnimation {
        id: dictToProc
        ParallelAnimation {
            NumberAnimation { target: root; property: "dictBarsT"; to: 0; duration: 260; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "dictFadeT"; to: 1; duration: 280; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "dictMicT"; to: 1; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
        }
        ScriptAction { script: root.dictMicRed = false }
    }
    SequentialAnimation {
        id: dictToIdle
        NumberAnimation { target: root; property: "dictBarsT"; to: 0; duration: 200; easing.type: Easing.InOutCubic }
        ScriptAction { script: root.dictMicRed = false }
        PauseAnimation { duration: 140 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "dictFadeT"; to: 0; duration: 360; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "dictMicT"; to: 0; duration: 260; easing.type: Easing.InQuad }
        }
    }

    // left-to-right monitor number (1-based), stable sort by physical x —
    // what the unfocused copy shows instead of the clock.
    readonly property int screenIndex: {
        const sorted = [...Quickshell.screens].sort((a, b) => a.x - b.x);
        return sorted.findIndex(s => s.name === modelData.name) + 1;
    }

    readonly property bool isFocused: IslandState.focusedScreenName === modelData.name

    // Animates the clock/idle-number crossfade when focus moves between
    // monitors — isFocused itself flips instantly (it's just a name
    // comparison), so without this the swap would pop instead of fade.
    property real focusFadeT: isFocused ? 1 : 0
    Behavior on focusFadeT { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    // Super+W workspace-glance crossfade (island redesign, 2026-10-04) — NOT
    // gated on isFocused: this is the one piece of content shown on EVERY
    // screen regardless of focus, each showing its OWN current workspace
    // (see wsGlanceHost below). Overrides clock/battery/idle-label on
    // whichever screen it's active on.
    property real wsGlanceFadeT: WorkspaceState.open ? 1 : 0
    Behavior on wsGlanceFadeT { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    // Local mirrors of the shared mode machine (IslandState.qml) — pinned to
    // "base"/false whenever this screen isn't the focused one, so every
    // mode===/wantMode===/transitioning/absorbActive/expanded check below
    // this point keeps working exactly as it did when there was only one of
    // these windows: the unfocused copy simply never sees anything but idle
    // base state, with zero changes needed to the content/shape logic itself.
    readonly property string mode: isFocused ? IslandState.mode : "base"
    readonly property string wantMode: isFocused ? IslandState.wantMode : "base"
    readonly property bool transitioning: isFocused && IslandState.transitioning
    readonly property bool absorbActive: isFocused && IslandState.absorbActive
    readonly property bool expanded: isFocused && IslandState.expanded

    // for shell.qml's scrim (click-away / Esc dismiss) — a full-screen
    // window that swallows every click to detect "away". Fine for modes the
    // user deliberately opened (weather/search/power, and media once
    // explicitly pinned via Super+Shift+P — same deal, a real control panel
    // with its own keyboard submap) since dismissing is the whole point.
    // Wrong for media's passive auto-peek (BarKit.MediaState.expanded going
    // true on its own when a track starts, pinned still false) — that's
    // just a glance, not something the user opened, so it must never block
    // clicking anything else on screen; excluded here rather than gating
    // shell.qml's scrim directly since every other consumer of `expanded`
    // (exclusiveZone, absorb-reset, etc.) still needs the plain mode check.
    // (`expanded` above already folds in isFocused — see IslandState.expanded
    // for the mode/pinned logic itself.)

    // Top-only anchored so exclusiveZone works. Click-away/Esc dismiss is a
    // separate full-screen scrim window (see shell.qml).
    anchors { top: true; left: true; right: true }
    color: "transparent"

    // notch reserve normally; the panel reserve while expanded, or the auth
    // tab's own (animated) height while authenticating — pushes windows down so
    // nothing overlaps; Hyprland animates the step; 0 once drained.
    // auth: reserve exactly the tab's current height so windows reclaim the
    // space when it morphs scan → password. AuthBar uses ExclusionMode.Ignore
    // so it doesn't move when this changes.
    exclusiveZone: shape.absorbT > 0.9  ? 0
                 : root.mode === "auth"  ? shape.authH
                 : root.mode === "notif" ? shape.notifH
                 : root.mode === "media" ? BarKit.MediaState.panelH   // the player: its full height (it wraps an open list), in one step like the other panels
                 : root.mode === "power" ? Theme.powerH
                 : (root.mode === "search" && LauncherState.mode === "wallpaper") ? Theme.wallpaperPanelH
                 : root.mode === "notifs" ? NotifCenterState.heightFor(NotifCenterState.count)   // the target, not the animated value: one step for Hyprland instead of a relayout every frame
                 : root.mode === "timer"  ? TimerState.panelH
                 : root.mode === "shelf"  ? ShelfState.panelH
                 : root.mode === "calendar" ? root.pagerTargetH
                 : root.mode === "search" ? LauncherState.reserveH   // wraps the results (the file list floats)
                 : root.expanded         ? Theme.islandPanelH
                 :                         Theme.notchH

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-island"
    // Stays None even during launcher mode — this surface is permanently
    // visible, and Hyprland can't reliably hand keyboard focus to a surface
    // that's already on screen. Real text capture happens in the invisible,
    // freshly-mapped LauncherInputCapture.qml instead.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // tall enough for the expanded panel (+ a little headroom). calendarView.contentH
    // varies (5 vs 6 week rows) so this tracks it live rather than a constant.
    // The calendar panel (calendar and tasks pages) wraps the page it shows: pagerTargetH is that height (the exclusive
    // zone takes it in one step, shape.calH eases to it); pagerH, the taller of a 6-week month and a full task list, only
    // sizes the window so it never has to resize.
    readonly property real pagerTargetH: GoogleAuth.needed ? GoogleAuth.panelH       // out of sync: just the sign-in button
        : CalState.dayKey !== "" ? dayView.contentH
        : CalState.page === 0 ? (CalState.searchOpen ? calSearch.contentH : calendarView.contentH)
        : TasksState.pickingDate ? datePicker.contentH : TasksState.heightFor(TasksState.shownRows) + TasksState.formExtra
    readonly property real pagerH: Math.max(calendarView.fullH, TasksState.heightFor(TasksState.maxRows), dayView.maxH, datePicker.maxH, calSearch.maxH)
    implicitHeight: Math.max(Theme.islandPanelH, Theme.powerH, Theme.timerH, AlarmState.maxH, root.pagerH, Theme.wallpaperPanelH, LauncherState.maxPanelH, NotifCenterState.heightFor(NotifCenterState.maxRows), ShelfState.maxPanelH) + Theme.islandShadowRoom

    mask: Region { item: shape }

    // Hard reset the instant this screen stops being the focused one — no
    // animated handoff, just snap straight to idle (nothing will be looking
    // at this window's expanded content once it's not the focused one).
    // Also closes everything for real (not just visually): cancels an open
    // auth flow, unpins media's keyboard submap, drops the workspace pin —
    // matches "auto-collapse", the behavior the author picked, applied uniformly
    // (including auth — no screen-anchored exception, see Island design
    // discussion 2026-10-04: adding that needs tracking which screen an
    // in-progress auth flow "belongs to", not worth it for an edge case).
    // Note: does NOT touch WorkspaceState.open — the workspace glance isn't
    // part of this focus-gated mode machine any more (see wsGlanceFadeT
    // above), so losing focus must not close it. That's the whole point of
    // the redesign: it stays up on both screens independent of which one
    // currently has focus.
    // Real bug, found live via debug logging (2026-10-05, the author: "switch
    // monitors with search open... the space doesn't reset... my keyboard
    // doesn't work"): isFocused can briefly FLAP — false then true again
    // within the same beat — when a focus-grabbing window (e.g. launcher/
    // search's keystroke-capture) unmaps and Hyprland transiently
    // reassigns monitor focus before settling back. The false edge
    // correctly stops the in-flight collapseToBase mid-animation (so
    // nothing animates on a screen that's losing focus) — but the true
    // edge that follows had NO corresponding logic to pick the interrupted
    // transition back up. Left `IslandState.mode` stuck at its pre-close
    // value forever (wantMode had already moved on, nothing was left
    // running to ever reconcile them) — exclusiveZone never released
    // (the lingering space), AND the stale "still mid-transition" state
    // left the launcher's own keystroke-capture window (island/
    // LauncherInputCapture.qml) holding Exclusive keyboard focus with
    // nothing to release it, breaking input shell-wide until an unrelated
    // mode change (e.g. the power menu) forced a fresh transition through.
    onIsFocusedChanged: {
        if (!root.isFocused) {
            // an open media player is handed to the monitor that took focus (like Face ID below),
            // with its expanded and list state; it is not closed
            const mediaHold = IslandState.mode === "media" && BarKit.MediaState.pinned;
            const shelfHold = IslandState.mode === "shelf" && ShelfState.open;      // moves to the focused monitor too
            PowerState.close();
            NotifCenterState.close();
            CalState.close();
            TimerState.close();
            if (!shelfHold) ShelfState.close();
            if (!mediaHold && !shelfHold) IslandState.requestMode("base");
            _stopModeAnims(); absorbIn.stop(); absorbOut.stop();
            // Quick, but NOT an instant same-frame jump (was `shape.expandT
            // = 0` etc. directly) — exclusiveZone is bound off these;
            // giving Hyprland a few intermediate frames instead of one
            // abrupt jump is just good hygiene for its window-reflow
            // animation. 90ms: short enough to still read as an instant
            // snap. (The actual lingering-space bug turned out to be the
            // isFocused-flap issue described above, not this.)
            if (mediaHold || shelfHold || (AuthState.open && shape.authActive)) {
                // Face ID (or the media player) carries on at the other screen: this notch eases back to rest while that
                // one eases out (instead of snapping — flipping authActive now would jump the width
                // target from the tab to the full panel mid-collapse). handoffOut clears the flags.
                handoffOut.restart();
            } else {
                defocusReset.restart();
                shape.authActive = false; shape.notifActive = false;
                shape.mediaActive = false; shape.powerActive = false; shape.notifsActive = false; shape.timerActive = false; shape.calendarActive = false; shape.shelfActive = false; shape.searchActive = false;
            }
        } else if (AuthState.open || IslandState.mode !== IslandState.wantMode || (IslandState.mode === "media" && BarKit.MediaState.pinned)
                   || (IslandState.mode === "shelf" && ShelfState.open)) {
            // (AuthState.open: Face ID keeps running across a monitor switch — the screen that
            // just gained focus has to expand into the auth notch itself, mode == wantMode here)
            // Regaining focus mid-flap: re-sync to whatever the shared
            // mode machine currently wants, exactly like onWantModeChanged
            // would — nothing else will ever do this, since wantMode isn't
            // changing again on its own.
            // One tick later: the local `mode`/`wantMode` mirrors above re-evaluate
            // AFTER this handler runs, and _applyExpand reads them (stale "base" here
            // meant the auth notch never expanded on the screen that just took over).
            Qt.callLater(function() { if (root.isFocused) root._syncToWantMode(); });
        }
    }

    // Base-content carousel (Super+Z / plug-in glance): the clock and the battery meter ride one
    // belt that only ever rotates the same way — each switch pushes the current one out to the
    // left while the other slides in from the right. carouselR counts half-turns (even = clock,
    // odd = battery); showBattery flipping adds one.
    property int carouselTarget: 0
    property real carouselR: carouselTarget
    Behavior on carouselR { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    Connections {
        target: IslandState
        function onShowBatteryChanged() { root.carouselTarget += 1; }
        // a screen created while the battery is showing starts on it (an assignment, not a binding —
        // a binding would fight the += above)
        Component.onCompleted: root.carouselTarget = IslandState.showBattery ? 1 : 0
    }
    // position of belt item i: 0 = centred, ±1 = one full slot away (right = entering, left = leaving)
    function beltPos(i) {
        const p = (((i - root.carouselR) % 2) + 2) % 2;
        return p > 1 ? p - 2 : p;
    }

    function _stopModeAnims() {
        collapseToBase.stop(); expandAnim.stop();
        wsWidenAnim.stop(); unabsorbThenExpand.stop();
        osdWidenAnim.stop(); defocusReset.stop(); handoffOut.stop();
        collapseWatchdog.stop();
    }

    // Shared by onWantModeChanged (wantMode just changed) and
    // onIsFocusedChanged's regained-focus branch (wantMode already changed
    // while unfocused/mid-flap, nothing picked it up yet) — both are
    // "make the shape match whatever IslandState.wantMode currently is."
    function _syncToWantMode() {
        _stopModeAnims();
        absorbIn.stop(); absorbOut.stop();
        if (shape.absorbT > 0.01) {
            unabsorbThenExpand.restart();   // drain OUT of the bezel first, then expand
        } else if (shape.expandT < 0.02 && shape.wsT < 0.02 && shape.osdT < 0.02) {
            _applyExpand();           // already at base
        } else {
            collapseToBase.restart();
            collapseWatchdog.restart();
        }
    }

    function _applyExpand() {   // collapseToBase.onFinished, or straight from base
        IslandState.mode = IslandState.wantMode;
        // "auth" (Face ID / polkit) expands like weather/search, but the width
        // target is a narrow tall tab instead of the full panel (shape.authActive).
        shape.authActive = (root.mode === "auth");
        // "notif" — same idea, its own (currently fixed) footprint.
        shape.notifActive = (root.mode === "notif");
        // "media" — the media player panel (Theme.mediaPanelW x BarKit.MediaState.panelH).
        shape.mediaActive = (root.mode === "media");
        // "power" — power menu, its own footprint (Theme.powerW/H).
        shape.powerActive = (root.mode === "power");
        // "notifs" — notification center, sized to the rows it shows.
        shape.notifsActive = (root.mode === "notifs");
        // "timer" — the timer panel (Super+R), its own footprint (Theme.timerW/H).
        shape.timerActive = (root.mode === "timer");
        // "calendar" — the agenda and month panel (Super+C), sized to what AgendaView draws.
        shape.calendarActive = (root.mode === "calendar");
        // "shelf" — the file shelf (Super+Shift+I), sized to the paths it lists.
        shape.shelfActive = (root.mode === "shelf");
        // "search" — the launcher, sized to its results (the wallpaper carousel keeps its own footprint).
        shape.searchActive = (root.mode === "search");
        if (root.mode === "weather" || root.mode === "search" || root.mode === "auth" || root.mode === "notif" || root.mode === "media" || root.mode === "power" || root.mode === "notifs" || root.mode === "timer" || root.mode === "calendar" || root.mode === "shelf") {
            expandAnim.restart();
        } else if (root.mode === "workspace") {
            wsWidenAnim.restart();
        } else if (root.mode === "osd") {
            osdWidenAnim.restart();
        } else {
            IslandState.transitioning = false;   // base — nothing to expand
            // auth just closed but the window underneath is still fullscreen/hidden
            if (root.absorbActive) { absorbOut.stop(); absorbIn.restart(); }
        }
    }

    // React to the shared mode machine (IslandState.qml) — only while this
    // screen is the focused one; the unfocused instance's local `mode`/
    // `wantMode` mirrors above never change, so it'd never need to anyway,
    // but the explicit guard keeps this correct even mid-transition.
    Connections {
        target: IslandState
        function onWantModeChanged() {
            if (!root.isFocused) return;
            _syncToWantMode();
        }
        // absorb (fullscreen / hidden): force everything to the notch, drop
        // the workspace pin, then drain into the bezel; reverse on the way
        // out. Ignored entirely while auth/osd/notif is up (each bypasses
        // absorb — see IslandState.requestMode's bypassModes) — the re-drain
        // (if still needed) happens in _applyExpand once it closes.
        function onAbsorbActiveChanged() {
            if (!root.isFocused) return;
            if (AuthState.open || IslandState.mode === "osd" || IslandState.mode === "notif"
                                || IslandState.wantMode === "osd" || IslandState.wantMode === "notif") return;
            if (IslandState.absorbActive) {
                shape.authActive = false;
                shape.notifActive = false;
                shape.mediaActive = false;
                shape.powerActive = false;
                shape.notifsActive = false;
                shape.timerActive = false; shape.calendarActive = false; shape.shelfActive = false; shape.searchActive = false;
                _stopModeAnims();
                absorbOut.stop(); absorbIn.restart();
            } else {
                absorbIn.stop(); absorbOut.restart();
                // a toast was suppressed (not dismissed) while absorbed — resume it
                if (IslandState.toastShowable()) Qt.callLater(function() { IslandState.requestMode("notif"); });
                else if (BarKit.OsdState.shown) Qt.callLater(function() { IslandState.requestMode("osd"); });
            }
        }
    }

    Item {
        id: shape
        anchors.horizontalCenter: parent.horizontalCenter

        property real absorbT: 0    // 0 present, 1 drained into the bezel
        property real expandT: 0    // 0 collapsed, 1 expanded panel
        // bottom-corner radius of the expanded form; drops to the base notch's own
        // corner (Theme.notchCorner) for the padlock-only unlock notch so it reads
        // as the plain notch, not a rounded panel
        property real panelRadius: Theme.islandPanelRadius
        // out of sync, the calendar panel is only the re-auth notch: its corners go down to the notch's
        property real authR: GoogleAuth.needed && root.mode === "calendar" ? 1 : 0
        Behavior on authR { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on panelRadius { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        property real wsT: 0        // 0 notch, 1 wide workspace-overview notch (Super+Shift+W)
        property real osdT: 0       // 0 notch, 1 wide volume/brightness OSD
        // "auth" mode (Face ID / polkit): expandT drives it like the weather
        // panel, but the footprint is a small tab (scan) that widens for the
        // password fallback. authW/authH spring between the two.
        property bool authActive: false
        // true from a face match until the island is back at rest (see clockHost's opacity)
        property bool fastClock: false
        // how much of the resting notch's own content shows: gone while draining into the bezel, expanding into a
        // panel, or widening for the overview or the OSD (fastClock: face match — the time fades in with the notch widening)
        readonly property real restFade: Math.max(0, 1 - absorbT * 2.5) * Math.max(0, 1 - expandT * (fastClock ? 1.15 : 2))
                                         * Math.max(0, 1 - wsT * 2) * Math.max(0, 1 - osdT * 2)
        onExpandTChanged: if (expandT < 0.001) fastClock = false
        property real authW: Theme.authScanW
        property real authH: Theme.authScanH
        Behavior on authW { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on authH { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        // "notif" mode: shape-only pass, no content/data source yet — fixed
        // footprint from Theme.notifW/H. Behavior kept for parity with auth
        // in case a later pass needs it to resize (e.g. a longer message).
        property bool notifActive: false
        property real notifW: Theme.notifW
        property real notifH: Theme.notifH
        // the media player: the toast height, or the tall expanded panel (animated)
        property real mediaH: BarKit.MediaState.panelH
        Behavior on mediaH { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        property real mediaWd: Theme.mediaPanelW
        Behavior on mediaWd { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on notifW { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on notifH { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        // "media" mode (Super+Shift+P) — reuses the notif footprint above.
        property bool mediaActive: false

        // "power" mode (Super+K) — its own footprint (Theme.powerW/H).
        property bool powerActive: false

        // "notifs" mode (Super+U) — panel wraps the rows present (max 3).
        property bool notifsActive: false
        property real notifsH: NotifCenterState.heightFor(NotifCenterState.count)
        Behavior on notifsH { NumberAnimation { duration: NotifCenterState.resizeMs; easing.type: Easing.InOutCubic } }

        property bool timerActive: false
        property bool calendarActive: false
        property bool shelfActive: false
        property bool searchActive: false
        property real shelfH: ShelfState.panelH      // eases between tabs with different list lengths
        Behavior on shelfH { enabled: shape.shelfActive && shape.expandT > 0.99; NumberAnimation { duration: ShelfState.resizeMs; easing.type: Easing.OutCubic } }
        property real shelfW: ShelfState.panelW      // as wide as the folders or the open folder's names
        Behavior on shelfW { enabled: shape.shelfActive && shape.expandT > 0.99; NumberAnimation { duration: ShelfState.resizeMs; easing.type: Easing.OutCubic } }
        // the calendar panel wraps the page it shows: the month grid (5 or 6 weeks) or the task rows present (max 7)
        property real calH: root.pagerTargetH
        Behavior on calH { NumberAnimation { duration: TasksState.resizeMs; easing.type: Easing.OutCubic } }
        // ... and its width: the due-date calendar of the add form takes all the horizontal space, so the notch changes shape for it
        property real calW: GoogleAuth.needed ? GoogleAuth.panelW : (CalState.page === 1 && TasksState.pickingDate) ? datePicker.contentW : calendarView.contentW
        Behavior on calW { NumberAnimation { duration: TasksState.resizeMs; easing.type: Easing.InOutCubic } }
        property real timerH: TimerState.panelH       // wraps what the timer panel shows: the dial, or the running view
        Behavior on timerH { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        property real timerW: TimerState.panelW       // the alarms are narrower than the timer: the notch hugs their dial
        Behavior on timerW { enabled: shape.timerActive && shape.expandT > 0.99; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        // "weather" panel morphs to the calendar's own (content-wrapped, narrower)
        // footprint when the calendar drill-down is open — read straight off the
        // view's live geometry (calendarView.contentW/H below), not a guessed
        // constant. Also doubles as "search" mode's footprint (both fall
        // through to expandTargetW/H's default case) — widened again when
        // LauncherState.mode is "wallpaper" for the carousel picker.
        readonly property bool wallpaperActive: root.mode === "search" && LauncherState.mode === "wallpaper"
        // the Super+A panel is as wide as the old one with its 5-date strip replaced by the 7-date strip (content.stripW)
        property real weatherPanelW: wallpaperActive ? Theme.wallpaperPanelW
                                    : root.mode === "weather" ? Theme.islandPanelW - 5 * Theme.islandDayCellW + content.stripW
                                    : Theme.islandPanelW
        property real weatherPanelH: wallpaperActive ? Theme.wallpaperPanelH
                                    : searchActive ? LauncherState.panelH
                                    : Theme.islandPanelH
        Behavior on weatherPanelW { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
        Behavior on weatherPanelH { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
        Connections {
            target: AuthState
            function onPhaseChanged() {
                // sticky footprint: scan / not-recognised / face match = the small notch (eyes),
                // `password` widens to the bar. A face match stays small: AuthState closes the
                // flow when the nod ends, and the island collapses straight to the notch in one
                // step (the clock comes back with it) — no expand-then-shrink.
                // Bottom radius: the notch's own corner while small, the panel radius otherwise
                // (idle must restore it, or every later panel keeps the small corner).
                var p = AuthState.phase;
                if (p === "success" && !AuthState.successFromPassword) shape.fastClock = true;
                else if (p === "scanning") shape.fastClock = false;
                shape.panelRadius = p === "password" ? Theme.authPwR : (p === "idle" ? Theme.islandPanelRadius : Theme.notchCorner);
                if (p === "password")                      { shape.authW = Theme.authPwW;  shape.authH = Theme.authPwH; }
                else if (p === "success" && AuthState.successFromPassword) { shape.authW = Theme.authUnlockW; shape.authH = Theme.authUnlockH; }
                else if (p !== "success")                  { shape.authW = Theme.authScanW; shape.authH = Theme.authScanH; }
            }
        }
        property real hoverT: (hover.enabled && hover.hovered) ? 1 : 0
        Behavior on hoverT { NumberAnimation { duration: Theme.islandHoverMs; easing.type: Easing.OutCubic } }

        // Base-content width tracks whichever base-content layer is actually
        // showing (clock / battery / idle-label / Super+W glance — same
        // precedence as those Items' own opacity below), so the notch wraps
        // whatever is in it: the clock, the battery icon alone (growing as the
        // percentage pops out on hover), or a lone number — and animates between them.
        // Built only from values that already animate (the carousel, the focus and glance
        // fades, the percentage pop), so the notch follows its content in ONE motion: a
        // Behavior on the width itself trailed the content and read as two steps.
        readonly property real batT: Math.max(0, 1 - Math.abs(root.beltPos(1)))   // 0 clock centred, 1 battery centred
        readonly property real focusedContentW: (clock.implicitWidth * (1 - batT) + battery.implicitWidth * batT) * (1 - root.dateT)
                                              + dateLabel.implicitWidth * root.dateT
        readonly property real shownContentW: root.focusFadeT * focusedContentW + (1 - root.focusFadeT) * idleLabel.implicitWidth
        readonly property real baseContentW: root.wsGlanceFadeT * wsGlanceRow.implicitWidth + (1 - root.wsGlanceFadeT) * shownContentW

        // Theme.notchW is the body for the clock; any other content shifts it by how much
        // narrower or wider it is than the clock.
        // The dictation visual sets its own width: the mic icon sits concentric with the notch's
        // left corner (centre notchFlare + notchCorner in), and the right end mirrors the icon's
        // left padding.
        readonly property real dictPad: Theme.notchFlare + Theme.notchCorner - dictView.iconCx
        readonly property real dictMicW: 2 * dictPad + dictView.iconBox
        readonly property real dictFullW: 2 * dictPad + dictView.fullWidth
        readonly property real dictNotchW: dictMicW + (dictFullW - dictMicW) * root.dictBarsT
        readonly property real notchWidth: root.dictWidthT * dictNotchW
                                         + (1 - root.dictWidthT) * (Theme.notchW + 2 * Theme.notchFlare + (baseContentW - clock.implicitWidth) + root.bloomT * root.bloomExtra + root.sidesExtra + root.netT * root.netExtra)

        // Super+Shift+W overview: the notch keeps its shape and just widens flush
        // to the bezel (flares + bottom corners intact). 10px of clearance each
        // side between the wall and the end tab, past the flare.
        readonly property real wsWideW: wsTabs.tabsW + 2 * Theme.notchFlare + 20
        // OSD widen — the same flush widening as wsWideW, just a fixed width
        // instead of one measured off tab content.
        readonly property real osdWideW: Theme.osdW

        // blended, unscaled geometry (pathData works in this box). Hover does NOT
        // enter here — it is a pure Scale on the drawn shape so the clock, which
        // anchors to `shape`, never moves.
        //   width: notch→panel (expandT) OR notch→wide notch (wsT/osdT)
        // auth mode gives expandT its own (animated) footprint instead of the
        // wide weather/search panel.
        readonly property real expandTargetW: authActive ? authW : notifActive ? notifW : mediaActive ? mediaWd : powerActive ? Theme.powerW : timerActive ? shape.timerW : calendarActive ? shape.calW : notifsActive ? Theme.islandPanelW : shelfActive ? shelfW : shape.weatherPanelW
        readonly property real expandTargetH: authActive ? authH : notifActive ? notifH : mediaActive ? mediaH : powerActive ? Theme.powerH : timerActive ? timerH : calendarActive ? shape.calH : notifsActive ? notifsH : shelfActive ? shelfH : shape.weatherPanelH
        // One binding for the whole silhouette box, so each animation frame works the size out once and the path below is
        // built once: with baseW, baseH and expandT each feeding pathData it was built three times per frame
        readonly property var box: {
            const et = expandT;
            let w = notchWidth + (expandTargetW - notchWidth) * et;
            w = w + (wsWideW - w) * wsT;
            w = w + (osdWideW - w) * osdT;
            return { w: w, h: Theme.notchH + (expandTargetH - Theme.notchH) * et, et: et, sc: 1 - absorbT, pr: panelRadius + (Theme.notchCorner - panelRadius) * authR };
        }
        readonly property real baseW: box.w
        // Reverted the "slightly thicker" OSD height (2026-09-07) — the author
        // tried it live and it read as too big. OSD only widens (osdT
        // affects baseW only) — normal notch height.
        readonly property real baseH: box.h
        readonly property real sc: 1 - absorbT

        readonly property real hoverScaleX: width  > 0.5 ? (width  + Theme.islandHoverGrowX * hoverT) / width  : 1
        readonly property real hoverScaleY: height > 0.5 ? (height + Theme.islandHoverGrowY * hoverT) / height : 1

        y:      0                            // flush to the bezel
        width:  baseW
        height: baseH * sc

        // ── mode transitions ─────────────────────────────────────────────
        // expand into the weather / search panel (from the notch base)
        NumberAnimation {
            id: expandAnim
            target: shape; property: "expandT"; to: 1
            duration: Theme.islandExpandMs
            easing.type: Easing.OutBack; easing.overshoot: Theme.islandExpandOvershoot
            onFinished: IslandState.transitioning = false
        }

        // Super+Shift+W — the notch widens into the workspace overview
        NumberAnimation {
            id: wsWidenAnim
            target: shape; property: "wsT"; to: 1
            duration: Theme.islandExpandMs
            easing.type: Easing.OutBack; easing.overshoot: Theme.islandExpandOvershoot
            onFinished: IslandState.transitioning = false
        }
        // Volume/brightness OSD — the notch widens for the slider
        NumberAnimation {
            id: osdWidenAnim
            target: shape; property: "osdT"; to: 1
            duration: Theme.islandExpandMs
            easing.type: Easing.OutBack; easing.overshoot: Theme.islandExpandOvershoot
            onFinished: IslandState.transitioning = false
        }

        // collapse WHATEVER is up (panel and/or wide notch) back to the notch
        // base, in parallel; requestMode() chains _applyExpand after.
        ParallelAnimation {
            id: collapseToBase
            onFinished: root._applyExpand()
            NumberAnimation {
                target: shape; property: "expandT"; to: 0
                duration: Theme.islandCollapseMs
                // face match: no slow start — the notch and the time arrive together
                easing.type: shape.fastClock ? Easing.OutCubic : Easing.InOutCubic
            }
            NumberAnimation {
                target: shape; property: "wsT"; to: 0
                duration: Theme.islandCollapseMs; easing.type: Easing.InOutCubic
            }
            NumberAnimation {
                target: shape; property: "osdT"; to: 0
                duration: Theme.islandCollapseMs; easing.type: Easing.InOutCubic
            }
        }

        // Defense-in-depth alongside the isFocused-flap fix above
        // (onIsFocusedChanged's regained-focus branch / _syncToWantMode) —
        // that fix handles the specific mechanism confirmed live (a focus
        // flap stopping collapseToBase mid-animation with nothing left to
        // resume it), but this backstop catches any OTHER way the mode
        // machine could end up with transitioning stuck true and nothing
        // running to finish it. Only force-completes if the properties
        // actually DID reach their target — if the shape itself were
        // genuinely frozen (not just a bookkeeping gap), this correctly
        // stays silent instead of papering over a visibly stuck notch.
        Timer {
            id: collapseWatchdog
            interval: Theme.islandCollapseMs + 150
            onTriggered: {
                if (IslandState.transitioning && root.isFocused
                        && shape.expandT < 0.02 && shape.wsT < 0.02 && shape.osdT < 0.02) {
                    root._applyExpand();
                }
            }
        }

        // Any mode preempting a fullscreen/hidden drain still in flight: flow
        // back out of the bezel first (like absorbOut), then run the normal
        // expand path — see onWantModeChanged's absorbT > 0.01 branch.
        SequentialAnimation {
            id: unabsorbThenExpand
            NumberAnimation { target: shape; property: "absorbT"; to: 0
                              duration: Theme.islandAbsorbMs; easing.type: Easing.OutCubic }
            ScriptAction { script: root._applyExpand() }
        }

        // absorb IN: collapse to the notch, then drain up into the bezel
        SequentialAnimation {
            id: absorbIn
            ParallelAnimation {
                NumberAnimation { target: shape; property: "expandT"; to: 0
                                  duration: Theme.islandCollapseMs; easing.type: Easing.InOutCubic }
                NumberAnimation { target: shape; property: "wsT"; to: 0
                                  duration: Theme.islandCollapseMs; easing.type: Easing.InOutCubic }
                NumberAnimation { target: shape; property: "osdT"; to: 0
                                  duration: Theme.islandCollapseMs; easing.type: Easing.InOutCubic }
            }
            NumberAnimation { target: shape; property: "absorbT"; to: 1
                              duration: Theme.islandAbsorbMs; easing.type: Easing.InCubic }
        }
        // absorb OUT: flow back out of the bezel
        NumberAnimation {
            id: absorbOut
            target: shape; property: "absorbT"; to: 0
            duration: Theme.islandAbsorbMs; easing.type: Easing.OutCubic
        }

        // Defocus hard-reset (root.onIsFocusedChanged) — quick but not a
        // same-frame jump, see that handler's comment for why.
        ParallelAnimation {
            id: defocusReset
            NumberAnimation { target: shape; property: "absorbT"; to: 0; duration: 90; easing.type: Easing.OutCubic }
            NumberAnimation { target: shape; property: "expandT"; to: 0; duration: 90; easing.type: Easing.OutCubic }
            NumberAnimation { target: shape; property: "wsT";     to: 0; duration: 90; easing.type: Easing.OutCubic }
            NumberAnimation { target: shape; property: "osdT";    to: 0; duration: 90; easing.type: Easing.OutCubic }
        }
        // Face ID moved to another screen: ease this notch back to rest (the other screen's
        // expandAnim runs at the same moment), then drop the auth flags.
        ParallelAnimation {
            id: handoffOut
            NumberAnimation { target: shape; property: "expandT"; to: 0; duration: Theme.islandCollapseMs; easing.type: Easing.InOutCubic }
            onFinished: {
                shape.authActive = false; shape.notifActive = false;
                shape.mediaActive = false; shape.powerActive = false; shape.notifsActive = false; shape.timerActive = false; shape.calendarActive = false; shape.shelfActive = false; shape.searchActive = false;
            }
        }

        // Parametric silhouette, one closed polyline (N pts/corner, no corner
        // vertices). Each corner is lerped notch → panel (by expandT):
        //   notch  = concave flare (top) / convex fillet (bottom)
        //   panel  = a BIG notch — same concave top flares, bigger convex bottom
        //            fillets (r = islandPanelRadius). Stays flush to the bezel.
        // y is scaled by (1 - absorbT) so the shape drains into the bezel.
        // "auth" reuses the panel target entirely — the only difference is baseW
        // (expandTargetW is narrow when shape.authActive), so the same concave
        // flares + pr bottom fillets just render on a slimmer tab.
        // the corner curve does not depend on the size, so it is worked out once: 32 segments per corner (was 16, visibly
        // faceted the round ends)
        readonly property var curve: {
            const N = 32, p2 = 2 / Theme.islandSquircleN, t = [];
            for (let i = 0; i <= N; i++) {
                const u = i / N;
                t.push({ u: u, s: Math.pow(Math.sin(Math.PI * u / 2), p2), co: Math.pow(Math.cos(Math.PI * u / 2), p2), uu: u * u, vv: (1 - u) * (1 - u) });
            }
            return t;
        }
        readonly property string pathData: {
            const bx = box, et = bx.et, sc = bx.sc, W = bx.w, H = bx.h, pr = bx.pr;
            const a = Theme.notchFlare, b = Theme.notchCorner;
            const t = curve, n = t.length;
            let d = "M ";
            for (let c = 0; c < 4; c++) {
                for (let i = 0; i < n; i++) {
                    const k = t[i], u = k.u, uu = k.uu, vv = k.vv;
                    const PA = pr * k.s, PB = pr * k.co;
                    let nx, ny, qx, qy;
                    // panel target: BIG notch — flare stays a small fillet at the
                    // top, bottom corners are pr fillets, and the walls stay at
                    // x=a / x=W-a so the sides drop straight (no outward flare).
                    if (c === 0)      { nx = a*u*(2-u);   ny = a*uu;     qx = nx;             qy = ny; }
                    else if (c === 1) { nx = a + b*uu;    ny = H-b*vv;   qx = a + pr - PB;    qy = (H-pr)+PA; }
                    else if (c === 2) { nx = (W-a)-b*vv;  ny = H-b*uu;   qx = (W-a-pr)+PA;    qy = (H-pr)+PB; }
                    else              { nx = (W-a)+a*uu;  ny = a*vv;     qx = nx;             qy = ny; }
                    d += (nx + (qx - nx) * et).toFixed(2) + "," + ((ny + (qy - ny) * et) * sc).toFixed(2) + " L ";
                }
            }
            return d.slice(0, -2) + "Z";
        }

        // affordance: a slight grow on hover, and the notch expands on click.
        // Both gated on isFocused — the idle/unfocused copy is a display
        // only, clicking it must not reach into the shared mode machine.
        HoverHandler {
            id: hover
            enabled: root.isFocused && root.mode === "base" && !root.transitioning && shape.absorbT < 0.01
        }
        TapHandler {
            enabled: hover.enabled
            onTapped: IslandState.requestMode("weather")
        }

        // visible body — hover grow is a pure Scale from the top-centre, so it
        // never disturbs the clock's position.
        Shape {
            id: body
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            transform: Scale {
                origin.x: shape.width / 2
                origin.y: 0
                xScale: shape.hoverScaleX
                yScale: shape.hoverScaleY
            }
            ShapePath {
                strokeWidth: 0
                fillColor: "#000000"
                PathSvg { path: shape.pathData }
            }
        }

        // Content lives in its own clipped layer. Without
        // this, oversized content doesn't get cropped, it spills straight
        // onto the desktop past the panel's rounded edge (e.g. the weather
        // arc did before this was added).
        Item {
            id: content
            anchors.fill: parent
            clip: true
            // The notch grows slightly on hover (shape.hoverScaleX/Y, from the top-centre); the
            // content grows with it, uniformly (the height ratio, so text is never stretched) and
            // from the same origin, so it stays proportional to the notch.
            transform: Scale {
                origin.x: content.width / 2
                origin.y: 0
                xScale: shape.hoverScaleY
                yScale: shape.hoverScaleY
            }

        // shared fade for the weather-panel widgets — in once the panel is
        // >½ open, out while draining to the bezel, and out when the calendar
        // drill-down takes over the panel
        // The date strip is sized from the time and icons above it: seven dates whose outer glyphs (about 10 px wide, centred in their
        // cells) line up with the left edge of the time and the right edge of the DND icon, so all three rows share the same margins.
        readonly property real stripGroupW: expandedClock.width + 18 + netIcons.width
        readonly property real stripCell: Math.max(Theme.islandDayCellW, Math.round((stripGroupW - 10) / 6))
        readonly property real stripInset: (stripCell - 10) / 2
        readonly property real stripW: 7 * stripCell
        readonly property real weatherFade: Math.max(0, (shape.expandT - 0.5) * 2)
                                          * Math.max(0, 1 - shape.absorbT * 2.5)
                                          * (root.mode === "weather" ? 1 : 0)

        // notch content — fades out as the panel opens. This is the
        // clock, or the battery meter when IslandState.baseBattery is on
        // (Super+Z), or — on the unfocused screen — this monitor's number,
        // or — on EITHER screen, overriding the other three — the Super+W
        // workspace glance (wsGlanceHost below), the one content layer that
        // isn't gated on isFocused at all. Also fades with shape.wsT — the
        // Super+Shift+W full overview (WorkspaceTabs below) widens the notch
        // the same way OSD does, and should cover all of these too. Each
        // host's own opacity is the existing absorb/expand/ws/osd fade, now
        // also multiplied by focusFadeT/wsGlanceFadeT so exactly one of the
        // four base-content layers ever shows.
        Item {
            id: baseCarousel
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: -root.dictFadeT * root.dictSlide + root.sidesDx * (1 - root.dictWidthT) + root.bloomT * root.bloomClockDx + root.netT * root.netClockDx
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: Theme.islandClockNudgeY
            // the notch body — what slides past must stay inside it, so clip to it
            width: Math.max(0, shape.width - 2 * Theme.notchFlare - 10)
            height: Math.max(clock.implicitHeight, battery.implicitHeight) + 4
            clip: true
            opacity: root.focusFadeT * (1 - root.wsGlanceFadeT) * root.dictHideT * shape.restFade
            visible: opacity > 0.01

            // how far a slot is: past the clip edge for the widest item, so it is fully out of sight at ±1
            readonly property real slot: width / 2 + Math.max(clock.implicitWidth, battery.implicitWidth) / 2 + 8

            Item {
                id: clockHost
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: (root.beltPos(0) - root.dateT) * baseCarousel.slot
                width: clock.implicitWidth
                height: clock.implicitHeight
                opacity: Math.max(0, 1 - Math.abs(root.beltPos(0)) * 1.15) * Math.max(0, 1 - root.dateT * 1.15)
                visible: opacity > 0.01
                Clock {
                    id: clock
                    anchors.centerIn: parent
                    spacing: 7
                    timePx: Theme.notchClockPx + 1   // a hair bigger than the other notch text
                    awake: KeepState.on              // keep unlocked: the cup in AM/PM's place
                }
            }
            Item {
                id: batteryHost
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: root.beltPos(1) * baseCarousel.slot
                width: battery.implicitWidth
                height: battery.implicitHeight
                opacity: Math.max(0, 1 - Math.abs(root.beltPos(1)) * 1.15)
                visible: opacity > 0.01
                BatteryMeter {
                    id: battery
                    anchors.centerIn: parent
                    showDigits: hover.hovered   // the number pops out on hover; otherwise the icon alone
                }
            }
            // today's date, swiped in from the right on hover (dateT 1) and out again (0)
            Item {
                id: dateHost
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: (1 - root.dateT) * (baseCarousel.width / 2 + dateLabel.implicitWidth / 2 + 8)
                width: dateLabel.implicitWidth
                height: dateLabel.implicitHeight
                opacity: Math.max(0, 1 - (1 - root.dateT) * 1.15)
                visible: opacity > 0.01
                // Same layout as the clock: the date is the big white DemiBold part, like the time,
                // and the day is the small Light part, like AM/PM (grey, red on Sundays).
                Row {
                    id: dateLabel
                    anchors.centerIn: parent
                    spacing: 7
                    readonly property bool sunday: clock.now.getDay() === 0
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: clock.now.toLocaleDateString(Qt.locale("en_US"), "MMM d").toUpperCase()
                        color: Theme.fg0
                        font.family: Theme.fontFamily
                        font.pixelSize: clock.timePx - 2   // a touch smaller than the time
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.4
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: clock.now.toLocaleDateString(Qt.locale("en_US"), "ddd").toUpperCase()
                        color: dateLabel.sunday ? "#d9483f" : Theme.fg2
                        font.family: Theme.fontFamily
                        font.pixelSize: clock.ampmPx
                        font.weight: Font.Light
                    }
                }
            }
        }
        // Idle label — this screen's number, shown instead of the clock
        // whenever it ISN'T the focused one (added for multi-monitor).
        Item {
            id: idleLabelHost
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Theme.islandClockNudgeY
            width: idleLabel.implicitWidth
            height: idleLabel.implicitHeight
            opacity: (1 - root.focusFadeT) * (1 - root.wsGlanceFadeT) * root.dictHideT
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * Math.max(0, 1 - shape.wsT * 2)
                   * Math.max(0, 1 - shape.osdT * 2)
            visible: opacity > 0.01

            Text {
                id: idleLabel
                anchors.centerIn: parent
                text: String(root.screenIndex)
                color: Theme.fg0
                font.family: Theme.fontFamily
                font.pixelSize: Theme.notchClockPx
                font.weight: Font.DemiBold
            }
        }

        // Handy dictation visual (Super+H): a red dot and a live waveform while recording, a
        // calm wave while transcribing. Overrides the clock / battery / number / glance layers
        // on the focused screen; the notch wraps it like any other content (baseContentW).
        Item {
            id: dictHost
            // left-aligned so the mic icon's centre lands on the notch's bottom-left corner arc
            // centre (the same trick the launcher's search icon uses)
            x: Theme.notchFlare + Theme.notchCorner - dictView.iconCx
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: Theme.islandClockNudgeY
            width: dictView.implicitWidth
            height: dictView.implicitHeight
            opacity: (root.dictFadeT > 0.001 ? 1 : 0)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * Math.max(0, 1 - shape.expandT * 2)
                   * Math.max(0, 1 - shape.wsT * 2)
                   * Math.max(0, 1 - shape.osdT * 2)
            visible: opacity > 0.01
            DictationView {
                id: dictView
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                micT: root.dictMicT
                barsT: root.dictBarsT
                micRed: root.dictMicRed
                levels: root.dictation ? root.dictation.levels : []
            }
        }

        // New-playback signal: the playing app's icon (concentric with the notch's bottom-left
        // corner, like the dictation mic) and the visualiser mirrored at the right corner.
        Item {
            id: bloomHost
            anchors.fill: parent
            opacity: root.bloomT
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * Math.max(0, 1 - shape.expandT * 2)
                   * Math.max(0, 1 - shape.wsT * 2)
                   * Math.max(0, 1 - shape.osdT * 2)
            visible: opacity > 0.01
            readonly property real edge: Theme.notchFlare + Theme.notchCorner - 10
            BarKit.AppIcon {
                x: bloomHost.edge
                y: Theme.notchH - Theme.notchCorner - height / 2      // concentric with the corner arc, like the timer ring
                size: 20
                iconName: BarKit.MediaState.appKey
                scale: 0.6 + 0.4 * root.bloomT
            }
            Visualizer {
                x: parent.width - bloomHost.edge - width
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: Theme.islandClockNudgeY
                maxH: 14
                col: BarKit.MediaState.artColor
                barW: 2.5; gap: 2.2
                scale: 0.6 + 0.4 * root.bloomT
            }
        }

        // The timer and Do Not Disturb beside the clock (island/NotchSides.qml). They fade with the notch's own shape,
        // exactly as the clock does, so they leave and return together; timerT and dndT only run when one starts or ends.
        NotchSides {
            id: notchSides
            anchors.fill: parent
            timerT: root.timerT
            dndT: root.dndT
            opacity: root.dictHideT * shape.restFade
            visible: opacity > 0.01 && (root.timerT > 0.01 || root.dndT > 0.01)
            clickable: visible
            onRingClicked: if (!IslandState.absorbActive) TimerState.show()
        }

        // The network glance: the signal bars (concentric with the bottom-left corner, like the timer ring) and
        // the VPN shield at the right corner, a click on it connects or disconnects.
        Item {
            id: netHost
            anchors.fill: parent
            opacity: root.netT
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * Math.max(0, 1 - shape.expandT * 2)
                   * Math.max(0, 1 - shape.wsT * 2)
                   * Math.max(0, 1 - shape.osdT * 2)
            visible: opacity > 0.01
            readonly property real ringCx: Theme.notchFlare + Theme.notchCorner
            readonly property real ringCy: Theme.notchH - Theme.notchCorner
            readonly property real edge: ringCx - 10
            // The bars are wider than tall, so centring them on the corner arc leaves them closer to the wall than to
            // the floor. Their bottom-left corner sits on a circle of radius 10 round the arc centre instead (the timer
            // ring's gap to the arc): the left edge is barsDx = 10 / sqrt(2) left of the centre.
            readonly property real barsDx: 7.07
            // The picked button (Tab / Shift+Tab, shell.qml's scrim) turns red and grows a little; bright / dim still says on / off
            // 1: the four signal bars, the leftmost the shortest, each lit while the signal reaches it (NetState.bars)
            Repeater {
                model: ["M360 146H601C664 146 706 102 706 37V-412C706 -477 664 -520 601 -520H360C297 -520 255 -477 255 -412V37C255 102 297 146 360 146Z","M1058 146H1299C1362 146 1404 102 1404 37V-724C1404 -789 1362 -833 1299 -833H1058C995 -833 953 -789 953 -724V37C953 102 995 146 1058 146Z","M1755 146H1996C2059 146 2101 102 2101 37V-1086C2101 -1151 2059 -1195 1996 -1195H1755C1693 -1195 1650 -1151 1650 -1086V37C1650 102 1693 146 1755 146Z","M2453 146H2695C2758 146 2799 102 2799 37V-1481C2799 -1546 2758 -1590 2695 -1590H2453C2390 -1590 2348 -1546 2348 -1481V37C2348 102 2390 146 2453 146Z"]
                GlyphPath {
                    required property int index
                    required property string modelData
                    x: netHost.ringCx - netHost.barsDx
                    y: netHost.ringCy - height / 2
                    iconH: 14; vbX: 255; vbY: -1590; vbW: 2544; vbH: 1736
                    col: NetState.sel === 1 ? "#d9483f" : "#ffffff"
                    Behavior on col { ColorAnimation { duration: 120 } }
                    scale: NetState.sel === 1 ? 1.15 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    opacity: index < NetState.bars ? 1 : 0.25
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    d: modelData
                }
            }
            MouseArea {
                x: netHost.ringCx - netHost.barsDx - 5; y: netHost.ringCy - 12; width: 31; height: 24
                enabled: netHost.visible; cursorShape: Qt.PointingHandCursor
                onClicked: NetState.activate(1)
            }
            // 2: the Proton VPN shield (bright while a Proton VPN link is up) and 3: the Do Not Disturb moon (bright while on),
            // side by side at the right corner
            GlyphPath {
                id: shieldIcon
                x: parent.width - netHost.edge - root.netIconW
                y: netHost.ringCy - height / 2
                iconH: 16; vbX: 255; vbY: -1700; vbW: 1636; vbH: 1988
                col: NetState.sel === 2 ? "#d9483f" : "#ffffff"
                Behavior on col { ColorAnimation { duration: 120 } }
                scale: NetState.sel === 2 ? 1.15 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
                opacity: NetState.vpnOn ? 1 : (NetState.sel === 2 ? 0.65 : 0.35)
                Behavior on opacity { NumberAnimation { duration: 200 } }
                d: "M1073 288C1089 288 1114 282 1139 269C1708 -29 1891 -178 1891 -537V-1291C1891 -1394 1847 -1427 1763 -1462C1646 -1510 1272 -1646 1156 -1686C1129 -1695 1101 -1700 1073 -1700C1045 -1700 1017 -1694 991 -1686C874 -1648 500 -1509 383 -1462C300 -1428 255 -1394 255 -1291V-537C255 -178 448 -46 1007 269C1033 283 1057 288 1073 288ZM1074 -1370C1261 -1370 1410 -1220 1410 -1034C1410 -890 1320 -771 1157 -707L1298 -563C1309 -553 1309 -536 1299 -526L1157 -385L1261 -282C1270 -272 1271 -255 1261 -245L1093 -79C1082 -66 1064 -69 1055 -79L967 -166C957 -178 954 -187 954 -200V-719C821 -770 738 -893 738 -1034C738 -1221 887 -1370 1074 -1370ZM1074 -1044C1128 -1044 1170 -1087 1170 -1140C1170 -1194 1128 -1237 1074 -1237C1020 -1237 977 -1194 977 -1140C977 -1087 1020 -1044 1074 -1044Z"
            }
            MouseArea {
                x: shieldIcon.x - 8; y: netHost.ringCy - 12; width: shieldIcon.width + 16; height: 24
                enabled: netHost.visible; cursorShape: Qt.PointingHandCursor
                onClicked: NetState.activate(2)
            }
            GlyphPath {
                id: moonIcon
                x: parent.width - netHost.edge - width
                y: netHost.ringCy - height / 2
                iconH: 13; vbX: 179; vbY: -1741; vbW: 2040; vbH: 2040
                col: NetState.sel === 3 ? "#d9483f" : "#ffffff"
                Behavior on col { ColorAnimation { duration: 120 } }
                scale: NetState.sel === 3 ? 1.15 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
                opacity: Notifs.dnd ? 1 : (NetState.sel === 3 ? 0.65 : 0.35)
                Behavior on opacity { NumberAnimation { duration: 200 } }
                d: "M1199 299C1762 299 2219 -158 2219 -721C2219 -1283 1762 -1741 1199 -1741C637 -1741 179 -1283 179 -721C179 -158 637 299 1199 299ZM1210 -119C887 -119 626 -381 626 -701C626 -945 777 -1150 977 -1237C1017 -1253 1044 -1229 1028 -1186C1009 -1137 994 -1065 994 -1003C994 -669 1185 -477 1519 -477C1581 -477 1651 -490 1691 -505C1726 -516 1753 -490 1733 -452C1646 -264 1450 -119 1210 -119Z"
            }
            MouseArea {
                x: moonIcon.x - 8; y: netHost.ringCy - 12; width: moonIcon.width + 16; height: 24
                enabled: netHost.visible; cursorShape: Qt.PointingHandCursor
                onClicked: NetState.activate(3)
            }
        }

        // Super+W workspace glance (island redesign, 2026-10-04) — shown on
        // EVERY screen while WorkspaceState.open, each computing its OWN
        // current workspace independently via Hyprland.monitors (not
        // Hyprland.focusedWorkspace, which is global/focus-tied — the whole
        // point here is per-monitor, not per-focus). Most-recent-app glyph
        // lookup is the same logic WorkspaceTabs.qml (the Super+Shift+W full
        // overview, below) uses per-tab, just resolved for one workspace id
        // instead of all ten. Also fades with wsT so opening the overview
        // on top of an already-open glance covers it cleanly.
        Item {
            id: wsGlanceHost
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Theme.islandClockNudgeY
            width: wsGlanceRow.implicitWidth
            height: wsGlanceRow.implicitHeight
            opacity: root.wsGlanceFadeT * root.dictHideT
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * Math.max(0, 1 - shape.expandT * 2)
                   * Math.max(0, 1 - shape.wsT * 2)
                   * Math.max(0, 1 - shape.osdT * 2)
            visible: opacity > 0.01

            // Hyprland.monitors/toplevels don't push granular change signals
            // — nudge a refresh while open (same pattern the old
            // WorkspaceTabs.qml used).
            property int tick: 0
            Timer {
                interval: 1200; repeat: true; triggeredOnStart: true
                running: WorkspaceState.open
                onTriggered: { if (Hyprland.refreshToplevels) Hyprland.refreshToplevels(); wsGlanceHost.tick++; }
            }

            readonly property int myWsId: {
                wsGlanceHost.tick;
                const mons = Hyprland.monitors.values;
                for (var i = 0; i < mons.length; ++i)
                    if (mons[i].name === root.modelData.name)
                        return (mons[i].activeWorkspace ? mons[i].activeWorkspace.id : -1);
                return -1;
            }
            readonly property var myGlyph: {
                wsGlanceHost.tick;
                if (wsGlanceHost.myWsId < 0) return null;
                const all = Hyprland.toplevels.values;
                var tl = [];
                for (var i = 0; i < all.length; ++i) {
                    const o = all[i].lastIpcObject;
                    if (o && o.workspace && o.workspace.id === wsGlanceHost.myWsId) tl.push(all[i]);
                }
                if (!tl.length) return null;
                tl.sort(function (a, b) {
                    const fa = (a.lastIpcObject && a.lastIpcObject.focusHistoryID !== undefined) ? a.lastIpcObject.focusHistoryID : 9999;
                    const fb = (b.lastIpcObject && b.lastIpcObject.focusHistoryID !== undefined) ? b.lastIpcObject.focusHistoryID : 9999;
                    return fa - fb;
                });
                const o = tl[0].lastIpcObject;
                return WsGlyph.glyphFor(o ? o.class : "", o ? o.title : "");
            }
            readonly property bool myIsSvg: typeof wsGlanceHost.myGlyph === "string"

            Row {
                id: wsGlanceRow
                anchors.centerIn: parent
                spacing: 12
                BarKit.WsIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: wsGlanceHost.myGlyph !== null && !wsGlanceHost.myIsSvg
                    codepoint: (wsGlanceHost.myGlyph !== null && !wsGlanceHost.myIsSvg) ? wsGlanceHost.myGlyph : 0
                    color: Theme.fg0
                    size: Theme.fontSize + 3
                    // matches WorkspaceTabs.qml's own sizing (below) so
                    // these read the same, not full-bleed (WsIcon's own
                    // default fillRatio is 1.0)
                    fillRatio: codepoint === 0xF9101 ? 0.92 : 0.82
                }
                BarKit.AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: wsGlanceHost.myGlyph !== null && wsGlanceHost.myIsSvg
                    iconName: (wsGlanceHost.myGlyph !== null && wsGlanceHost.myIsSvg) ? String(wsGlanceHost.myGlyph) : ""
                    size: Theme.fontSize + 3
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: wsGlanceHost.myWsId === 10 ? "D" : (wsGlanceHost.myWsId >= 1 ? String(wsGlanceHost.myWsId) : "–")
                    color: Theme.fg0
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.notchClockPx
                    font.weight: Font.DemiBold
                }
            }
        }

        // Super+Shift+W full workspace overview — the notch has widened;
        // the tabs fade in past wsT ~0.4. Gated on mode so they
        // fade out with the stadium during a collapse (mode stays
        // "workspace" until the collapse finishes and _applyExpand flips
        // it). Focused-screen-only (same mode machine as weather/search) —
        // unlike the glance above, this is the full all-workspaces switcher
        // with click-to-jump, so it only makes sense on the screen you're
        // actually on.
        WorkspaceTabs {
            id: wsTabs
            anchors.centerIn: parent
            opacity: Math.max(0, (shape.wsT - 0.4) / 0.6)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "workspace" ? 1 : 0)
            visible: opacity > 0.01
        }

        // expanded-panel content — crossfades in as the notch clock fades
        // out. One shared grid across both sides: top row (weather header |
        // clock) and bottom row (forecast | day strip) each use the SAME
        // top/bottom margin on both sides, so they land on the same two
        // horizontal lines instead of each side floating independently.
        // ControlGrid.qml/WorkspaceRow.qml are untouched, just not
        // instantiated while the panel's design gets rethought.
        WeatherHeader {
            anchors.top: parent.top
            anchors.topMargin: Theme.islandPanelPadYTop
            anchors.left: parent.left
            anchors.leftMargin: Theme.islandPanelPadX
            opacity: content.weatherFade
            visible: opacity > 0.01
        }
        Clock {
            id: expandedClock
            anchors.top: parent.top
            anchors.topMargin: Theme.islandPanelPadYTop
            // Centred over the day strip below it, not right-anchored to
            // the panel edge — those two need to actually line up.
            // the time and the icons beside it start where the date strip's first date does (its left glyph edge)
            anchors.left: dayStrip.left
            anchors.leftMargin: content.stripInset
            timePx: Theme.weatherClockPx + 3   // a little bigger than the weather temperature, so the time fills the row beside the icons
            ampmPx: 13
            spacing: 7
            opacity: content.weatherFade
            visible: opacity > 0.01
        }
        // Wi-Fi, VPN and Do Not Disturb, clickable, right beside the time
        NetIcons {
            id: netIcons
            anchors.verticalCenter: expandedClock.verticalCenter
            anchors.right: dayStrip.right
            anchors.rightMargin: content.stripInset
            opacity: content.weatherFade
            visible: opacity > 0.01
        }
        ForecastRow {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.islandPanelPadY
            anchors.left: parent.left
            anchors.leftMargin: Theme.islandPanelPadX
            opacity: content.weatherFade
            visible: opacity > 0.01
        }
        DayStrip {
            id: dayStrip
            cellW: content.stripCell
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.islandPanelPadY
            anchors.right: parent.right
            anchors.rightMargin: Theme.islandPanelPadX
            opacity: content.weatherFade
            visible: opacity > 0.01
        }
        // tap the date carousel → open the calendar panel (its own mode)
        MouseArea {
            anchors.fill: dayStrip
            enabled: root.mode === "weather" && dayStrip.visible
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: CalState.show(0)
        }

        // "calendar" mode (Super+C) — the agenda and month panel, filling the panel (which has morphed
        // to calendarView.contentW/H). Click-away / Esc closes it (see shell.qml scrim).
        AgendaView {
            id: calendarView
            anchors.fill: parent
            transform: Translate { id: calSlide; x: 0 }
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * calSeq.shown
            visible: opacity > 0.01
            ViewSwitch { id: calSeq; wanted: root.mode === "calendar" && CalState.page === 0 && CalState.dayKey === "" && !CalState.searchOpen }
        }

        // App launcher — the real Super+A morph, showing launcher content
        // instead of weather/calendar. No real TextInput here — see
        // LauncherView.qml for why. Hidden in favour of WallpaperCarousel
        // below when LauncherState.mode is "wallpaper".
        LauncherView {
            anchors.fill: parent
            opacity: Math.max(0, (shape.expandT - 0.5) * 2) * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "search" && LauncherState.mode !== "wallpaper" ? 1 : 0)
            visible: opacity > 0.01
        }

        // Wallpaper carousel — Super+P, replaces LauncherView while
        // LauncherState.mode === "wallpaper". Enter still applies via
        // LauncherState.activate() (unchanged); Left/Right move the
        // selection (island/LauncherInputCapture.qml, gated to this mode).
        WallpaperCarousel {
            anchors.fill: parent
            // waits until the panel is nearly fully open (the cards are sized for the full
            // panel; showing them earlier makes their ring edges flash through a still-short panel)
            opacity: Math.max(0, Math.min(1, (shape.expandT - 0.8) / 0.2)) * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "search" && LauncherState.mode === "wallpaper" ? 1 : 0)
            visible: opacity > 0.01
        }

        // "auth" mode content — Face ID scan animation + password fallback,
        // driven by AuthState.phase.
        AuthView {
            anchors.fill: parent
            phase: AuthState.phase
            // drop the instant a collapse is requested (wantMode leaves "auth"),
            // so the content is gone before the shape morphs back to the notch —
            // no stray face/glyph flash during the revert.
            // fades in early, in tandem with the notch opening
            opacity: Math.max(0, Math.min(1, (shape.expandT - 0.12) / 0.55))
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * ((root.mode === "auth" && root.wantMode === "auth") ? 1 : 0)
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }

        // "notif" mode content — one-line notification toast, driven by
        // Notifs.currentToast. Same fade timing as auth's content above.
        NotifToast {
            anchors.fill: parent
            notif: Notifs.currentToast
            persistent: Notifs.currentPersistent
            shown: root.mode === "notif" && root.wantMode === "notif"
            opacity: Math.max(0, Math.min(1, (shape.expandT - 0.12) / 0.55))
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * ((root.mode === "notif" && root.wantMode === "notif") ? 1 : 0)
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
            onDismiss: Notifs.dismissCurrentToast()
        }

        // "osd" mode content — volume/brightness slider, driven by osdT (not
        // expandT — OSD stays notch-shaped, not expanded-panel shaped).
        OsdView {
            anchors.fill: parent
            opacity: Math.max(0, (shape.osdT - 0.4) / 0.6)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "osd" ? 1 : 0)
            visible: opacity > 0.01
        }

        // "media" mode content — Super+Shift+P: the media player panel
        MediaPanel {
            anchors.fill: parent
            opacity: Math.max(0, Math.min(1, (shape.expandT - 0.12) / 0.55))
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * ((root.mode === "media" && root.wantMode === "media") ? 1 : 0)
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }

        // "power" mode content — Super+K, power menu. Its own footprint
        // (Theme.powerW/H via shape.powerActive).
        PowerMenu {
            anchors.fill: parent
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "power" ? 1 : 0)
            visible: opacity > 0.01
        }

        // "notifs" mode content — notification center, weather-panel footprint.
        NotifCenterView {
            anchors.fill: parent
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "notifs" ? 1 : 0)
            visible: opacity > 0.01
        }

        // "shelf" mode content — the files taken off the clipboard (Super+Shift+I).
        ShelfView {
            anchors.fill: parent
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "shelf" ? 1 : 0)
            visible: opacity > 0.01
        }

        // "timer" mode content — the timer panel (Super+Shift+C) and its second page, the alarms (Super+Shift+A).
        TimerView {
            anchors.fill: parent
            anchors.topMargin: TimerState.dotsGap
            transform: Translate { id: timerSlide; x: 0 }
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "timer" ? 1 : 0) * timerSeq.shown
            visible: opacity > 0.01
            ViewSwitch { id: timerSeq; wanted: TimerState.page === 0 }
        }
        AlarmView {
            anchors.fill: parent
            transform: Translate { id: alarmSlide; x: 0 }
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "timer" ? 1 : 0) * alarmSeq.shown
            visible: opacity > 0.01
            ViewSwitch { id: alarmSeq; wanted: TimerState.page === 1 }
        }
        PageDots {
            page: TimerState.page
            onPicked: (p) => TimerState.page = p
            anchors.horizontalCenter: parent.horizontalCenter
            y: 4
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "timer" ? 1 : 0)
            visible: opacity > 0.01
        }
        NumberAnimation { id: timerSlideAnim; target: timerSlide; property: "x"; from: -34; to: 0; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation { id: alarmSlideAnim; target: alarmSlide; property: "x"; from: 34; to: 0; duration: 280; easing.type: Easing.OutCubic }
        Connections {
            target: TimerState
            function onPageChanged() {
                if (!TimerState.open) return;
                if (TimerState.page === 1) alarmSlideAnim.restart(); else timerSlideAnim.restart();
            }
        }

        // Page 1 of the calendar panel — Google Tasks list (Super+Shift+T).
        TasksView {
            id: tasksView
            anchors.fill: parent
            transform: Translate { id: tasksSlide; x: 0 }
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "calendar" && CalState.page === 1 && !TasksState.pickingDate ? 1 : 0)
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }

        // The due-date calendar of the add-task form: the task page turns into a month grid while a date is being set.
        DatePicker {
            id: datePicker
            anchors.fill: parent
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "calendar" && CalState.page === 1 && TasksState.pickingDate ? 1 : 0)
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }

        // Event search, in place of the calendar page.
        CalSearch {
            id: calSearch
            anchors.fill: parent
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * searchSeq.shown
            visible: opacity > 0.01
            ViewSwitch { id: searchSeq; wanted: root.mode === "calendar" && CalState.page === 0 && CalState.dayKey === "" && CalState.searchOpen }
        }

        // The expanded day (a tapped date): its events and tasks, in place of the calendar page.
        DayView {
            id: dayView
            anchors.fill: parent
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * daySeq.shown
            visible: opacity > 0.01
            ViewSwitch { id: daySeq; wanted: root.mode === "calendar" && CalState.dayKey !== "" }
        }

        // The carousel's page dots: ONE element shared by the calendar and the task pages, outside the pages that slide and
        // fade, so when the page changes only the content moves and the indicator stays exactly where it is. Both pages are
        // the same width, so the same centre.
        PageDots {
            page: CalState.page
            onPicked: (p) => { CalState.page = p; CalState.open = true; }
            anchors.horizontalCenter: parent.horizontalCenter
            y: 4
            opacity: Math.max(0, (shape.expandT - 0.5) * 2)
                   * Math.max(0, 1 - shape.absorbT * 2.5)
                   * (root.mode === "calendar" ? 1 : 0)
            visible: opacity > 0.01
        }

        // The calendar and the tasks are two pages of one carousel in one fixed-size panel (page dots at the top edge, Left /
        // Right switch): the page that comes in slides in from the side it lies on, and fades in.
        NumberAnimation { id: calSlideAnim; target: calSlide; property: "x"; from: -34; to: 0; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation { id: tasksSlideAnim; target: tasksSlide; property: "x"; from: 34; to: 0; duration: 280; easing.type: Easing.OutCubic }
        Connections {
            target: CalState
            function onPageChanged() {
                if (!CalState.open) return;
                if (CalState.page === 1) tasksSlideAnim.restart(); else calSlideAnim.restart();
            }
        }

        // Google no longer accepts the saved sign-in: the calendar panel shrinks to the clock notch's height around a bold red "Re-auth"
        GoogleSignIn {
            anchors.fill: parent
            panelRadius: shape.box.pr
            inset: Theme.notchFlare
            opacity: (GoogleAuth.needed && root.mode === "calendar" ? 1 : 0) * Math.max(0, (shape.expandT - 0.5) * 2) * Math.max(0, 1 - shape.absorbT * 2.5)
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            visible: opacity > 0.01
        }

        // ControlGrid {
        //     id: controlGrid
        //     anchors.top: parent.top
        //     anchors.topMargin: Theme.islandPanelPadYTop
        //     anchors.left: parent.left
        //     anchors.leftMargin: Theme.islandPanelPadX
        //     opacity: Math.max(0, (shape.expandT - 0.5) * 2) * Math.max(0, 1 - shape.absorbT * 2.5) * (root.mode === "weather" ? 1 : 0)
        //     visible: opacity > 0.01
        // }
        // WorkspaceRow {
        //     anchors.top: controlGrid.bottom
        //     anchors.topMargin: Theme.islandCapsuleGap
        //     anchors.left: parent.left
        //     anchors.leftMargin: Theme.islandPanelPadX
        //     opacity: Math.max(0, (shape.expandT - 0.5) * 2) * Math.max(0, 1 - shape.absorbT * 2.5) * (root.mode === "weather" ? 1 : 0)
        //     visible: opacity > 0.01
        // }
        }
    }
}
