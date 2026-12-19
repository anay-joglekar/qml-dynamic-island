import QtQuick
import "root:/theme"
import "root:/island"
import "root:/island" as IslandKit   // IslandKit.Clock: bare `Clock` would be this directory's own lock/Clock.qml
import "root:/bar"
import "root:/notifications"

// The real desktop notch, on the lock screen — same silhouette
// (island/IslandShape.qml), same hover-grow, and now the same Face ID scan
// animation (island/FaceIdRing.qml) + password fallback, ported from
// island/AuthView.qml + island/AuthBar.qml.
//
// One real architectural seam, by necessity: island/AuthState.qml is wired
// to Quickshell's PolkitAgent (real system privilege-escalation prompts —
// sudo, pkexec). Session unlock via ext-session-lock-v1 has no relationship
// to polkit at all; it's a separate PAM conversation. So this component does
// NOT use AuthState — lock/Lock.qml has its own PAM engine (facePam/pwPam)
// with an equivalent state machine, fed in via `status`. Everything visual
// (FaceIdRing itself, the password bar's look/animations) is reused or
// ported directly.
//
// AuthBar.qml is a separate PanelWindow ONLY because the desktop island can
// never hold real keyboard focus while permanently mapped (a documented
// Hyprland limitation). The lock screen doesn't have that problem —
// WlSessionLockSurface already holds real focus reliably — so the password
// TextInput lives right here, no second window needed.
//
// Sticky footprint mirrors Island.qml's shape.authW/authH exactly: rest
// (lock icon only, dead centre) -> small tab (scanning/facefail) -> wide
// bar (password). expandT flips the corner treatment to the same flat
// concave-top/convex-bottom "panel" shape every other tab/toast uses
// (FaceIdRing/the password bar assume that geometry), independent of the
// rest state's own morph.
Item {
    id: root

    // idle | scanning | facefail | password | wrongpass | unlocking —
    // Lock.qml's own status vocabulary (see its header for the mapping).
    property string status: "idle"
    property bool   unlockFromPassword: false
    property string unlockPhase: ""    // hold | morph | lift (Lock.qml's staged unlock)
    property bool   passwordBusy: false
    // Lock-in (Lock.qml sets it once the surface is settled): the notch starts as the
    // desktop's own (clock inside), seeps up into the bezel, then drops back out as the
    // padlock notch.
    property bool   introGo: false

    // Per-monitor focus hand-off (2026-10-04) — set from lock/Lock.qml,
    // which already knows which screen this surface is (WlSessionLockSurface.
    // screen) compared against IslandState.focusedScreenName (the same
    // singleton the desktop multi-monitor notch uses), and this screen's
    // left-to-right number (same sort Island.qml's screenIndex uses) for
    // the idle-number content shown here while unfocused.
    property bool isFocused: true
    property int  screenIndex: 1

    // Moving the cursor to the other monitor no longer drains the notch into the bezel and back:
    // the padlock notch and the number notch are the same size, so the notch just stays put and
    // its content crossfades between the padlock and the monitor number (like the desktop notch
    // does), while the footprint (auth tab, password bar) animates by itself. showingFocused is
    // therefore simply isFocused.
    readonly property bool showingFocused: isFocused
    property real absorbT: 0       // always 0 now: the lock-in and unlock no longer drain the notch
    property real focusT: isFocused ? 1 : 0
    // snaps until the intro starts: isFocused is still settling as the surface maps (it flaps
    // within a few ms)
    Behavior on focusT { enabled: root.introStarted; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    property bool introStarted: false
    property bool introDone: false     // false: still the desktop notch with its clock
    onIntroGoChanged: if (introGo) intro.start()
    // Lock-in, the unlock morph played backwards: the notch starts as the desktop's (clock
    // inside) and shrinks to the padlock notch while the clock fades out; only once it has
    // shrunk does the padlock appear (padlockOn). No seep up and back down.
    property bool padlockOn: false
    SequentialAnimation {
        id: intro
        ScriptAction { script: root.introStarted = true }
        PauseAnimation { duration: 120 }
        ScriptAction { script: { root.resizeMs = 640; root.introDone = true; } }
        PauseAnimation { duration: 560 }
        ScriptAction { script: root.padlockOn = true }
        PauseAnimation { duration: 280 }
        ScriptAction { script: { root.resizeMs = 300; root.chipOn = true; } }
    }

    // A running timer and Do Not Disturb (island/NotchSides.qml). Lock-in: the notch starts as the desktop's, sides and
    // all, and they go as it shrinks to the padlock; once the padlock has settled the notch widens again with them around
    // it. The unlock plays it back to the desktop notch. Shown only, no controls here.
    readonly property bool timerOn: showingFocused && TimerState.active
    readonly property bool dndOn: showingFocused && Notifs.dnd
    readonly property bool sidesOn: timerOn || dndOn
    property real timerP: timerOn ? 1 : 0
    Behavior on timerP { enabled: root.introStarted; NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    property real dndP: dndOn ? 1 : 0
    Behavior on dndP { enabled: root.introStarted; NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    property bool chipOn: false
    property real deskSideT: (sidesOn && (atStart || clockOn)) ? 1 : 0     // around the desktop notch's clock
    Behavior on deskSideT { enabled: root.introStarted; NumberAnimation { duration: 460; easing.type: Easing.InOutCubic } }
    property real lockSideT: (sidesOn && chipOn && status === "idle" && !toDesktop) ? 1 : 0     // around the padlock
    Behavior on lockSideT { NumberAnimation { duration: root.status === "idle" && !root.toDesktop ? 420 : 260; easing.type: Easing.InOutCubic } }
    readonly property real sidesShift: Math.min(1, deskSideT + lockSideT) * notchSides.shift
    readonly property real extraW: restExtra + lockSideT * Math.max(0, notchSides.widthAround(contentW) - restW - restExtra)

    signal activated()             // click on rest content, or the retry icon
    signal submitPassword(string pw)
    signal editingStarted()        // typing again after a wrong password
    // Type-to-jump (2026-10-05): start typing during a face scan/facefail
    // and it jumps straight to the password box, same as the desktop's own
    // AuthBar.qml TextInput (onTextChanged -> AuthState.toPassword()) while
    // a real polkit flow is live. Lock.qml owns `status` (its own PAM
    // engine), so this just asks — see its typeToPassword().
    signal requestPassword()

    // `status` is shared globally from lock/Lock.qml (one PAM engine for
    // whichever screen is actually focused) — authActive on its own would
    // make the Face ID ring / password bar pop up on BOTH screens' notches
    // at once. Gated on showingFocused here, at the source, rather than at
    // every individual consumer below (expandT, ringVisible, pwVisible,
    // restContent's fade all read authActive already).
    readonly property bool authActive: showingFocused && status !== "idle"
    // "unlocking" only counts during its "hold" phase (face: the success
    // checkmark; password: the lock icon opening) — the morph/lift phases hide both.
    readonly property bool unlockHold: status === "unlocking" && unlockPhase === "hold"
    readonly property bool ringVisible: showingFocused && (status === "scanning" || status === "facefail"
                                    || (unlockHold && !unlockFromPassword))
    readonly property bool pwVisible: showingFocused && (status === "password" || status === "wrongpass"
                                    || (unlockHold && unlockFromPassword))

    // Unlock, after the hold: the notch resizes back to the desktop notch and the padlock
    // crossfades to the clock (the lock-in played backwards, nothing seeps), then the lock fades
    // away over an identical desktop notch.
    readonly property bool toDesktop: status === "unlocking" && (unlockPhase === "morph" || unlockPhase === "lift")
    // the clock only starts to fade in once the opened padlock / password bar have faded out, so
    // the new content never loads in while the padlock is still opening
    property bool clockOn: false
    Timer { id: clockDelay; interval: 220; onTriggered: root.clockOn = true }
    onToDesktopChanged: {
        resizeMs = toDesktop ? 620 : 300;
        if (toDesktop) clockDelay.restart(); else { clockDelay.stop(); clockOn = false; }
        _applyFootprint();
    }

    property int pwCount: 0

    // ---- rest-state sizing: lock icon (default), or a battery/weather
    // glance, dead centre — no clock (the lock screen has its own big clock
    // instead, see lock/Lock.qml). Width matches the REAL desktop notch's
    // own body width (the small second-monitor-number notch) so this
    // still reads as an actual notch — not a circular badge — with the icon
    // concentric (dead centre) in it. Reuses Theme.authTabW (118, the auth
    // tab's own width) rather than a new magic number — happens to also
    // mean less width change on the first scanning-phase morph step.
    // Resting notch around the padlock: the same small notch the second monitor shows with its
    // number (numberW x numberH below), not the wider authTabW one (the author, 2026-11-21).
    readonly property real restH: Theme.notchH
    readonly property int  btnSize: 18
    readonly property real restW: numberW
    // idle-number footprint (unfocused screen) — matches the desktop
    // notch's own idle-number width exactly (island/Island.qml's
    // notchWidth with idleLabel content: measured live at 80 logical px on
    // a scale-2 screen). Content-width + 2*notchFlare (the formula that
    // width's own notchWidth math reduces to).
    readonly property real numberW: 80
    // Theme.notchH directly, NOT restH — restH bakes in a +8 the lock
    // icon's own rest state is deliberately tuned with (unrelated to
    // matching the desktop), which would make the number notch 8px taller
    // than the desktop's actual idle notch.
    readonly property real numberH: Theme.notchH

    // Super+Z / Super+W toggle IslandState.baseBattery / WorkspaceState.open
    // on the desktop notch already — reused here as-is rather than wired
    // through new keybinds/IPC, since the desktop island is fully occluded
    // behind the lock surface anyway (nothing lost by sharing the same
    // singleton toggle). Battery wins if somehow both are on.
    // showBattery includes the 2 s plug / unplug glance (IslandState.batteryGlance), so plugging
    // in while locked sweeps the padlock out for the battery and back, like the desktop notch.
    readonly property bool showBattery: IslandState.showBattery
    readonly property bool showWeather: !IslandState.showBattery && WorkspaceState.open

    // The resting content rides a belt like the desktop's clock/battery carousel: padlock (0),
    // battery (1), weather (2). beltR is the fractional position; the notch is as wide as what
    // it holds, so hovering (battery percentage, weather icon) widens it with the content.
    property real beltR: showBattery ? 1 : (showWeather ? 2 : 0)
    Behavior on beltR { enabled: root.introStarted; NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
    readonly property real contentW: Math.max(0, 1 - Math.abs(beltR))     * btnSize
                                   + Math.max(0, 1 - Math.abs(beltR - 1)) * batMeter.implicitWidth
                                   + Math.max(0, 1 - Math.abs(beltR - 2)) * wxRow.implicitWidth
    // idle at rest only; fades in and out with the state so entering a scan or the password bar
    // does not jump the width
    readonly property bool restDynamic: showingFocused && status === "idle" && introDone && !toDesktop
    property real restDynT: restDynamic ? 1 : 0
    Behavior on restDynT { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    readonly property real restExtra: restDynT * Math.max(0, contentW + 2 * Theme.notchFlare + 28 - restW)

    // ---- sticky footprint: rest -> tab (scanning/facefail) -> password bar,
    // exactly mirroring Island.qml's AuthState.onPhaseChanged handler.
    // the desktop notch's footprint (Island.qml notchWidth / notchH with the clock showing)
    readonly property real startW: Theme.notchW + 2 * Theme.notchFlare
    readonly property real startH: Theme.notchH
    // what the desktop notch is at the moment of locking / unlocking: the clock's width, or the
    // battery view's (Island.qml: notchW + flares + content width difference) when Super+Z is on
    readonly property real desktopW: startW + (showBattery ? batMeter.implicitWidth - startClock.implicitWidth : 0)
                                     + notchSides.extra(startClock.implicitWidth)
    onDesktopWChanged: if (showingFocused && (atStart || toDesktop)) curW = desktopW
    readonly property bool atStart: !introDone && status === "idle"
    // resize speed: slow for the lock-in and the unlock morph so the notch is seen resizing
    property int resizeMs: 300
    property real curW: showingFocused ? desktopW : numberW
    property real curH: showingFocused ? startH : numberH
    // snaps before the intro and while the notch is drained (the swap to the padlock notch
    // happens there); animating from the unfocused number size showed a narrow, growing notch
    Behavior on curW { enabled: root.introStarted && root.absorbT < 0.9
        NumberAnimation { duration: root.resizeMs; easing.type: root.resizeMs > 400 ? Easing.InOutCubic : Easing.OutCubic } }
    Behavior on curH { enabled: root.introStarted && root.absorbT < 0.9
        NumberAnimation { duration: root.resizeMs; easing.type: root.resizeMs > 400 ? Easing.InOutCubic : Easing.OutCubic } }
    function _applyFootprint() {
        // Unfocused screens never scan/password — status is shared globally
        // from lock/Lock.qml (one PAM engine for whichever screen's actually
        // focused), so this guard also protects against that status
        // reaching a screen that isn't showing the full notch at all.
        if (!showingFocused) {
            curW = numberW; curH = numberH;
        } else if (toDesktop) {
            curW = desktopW; curH = startH;   // back to the desktop notch's own footprint
        } else if (status === "unlocking" && unlockFromPassword) {
            // password accepted: bar shrinks to a padlock-only pill
            curW = restW; curH = restH;   // same footprint as the resting notch
        } else if (status === "password" || status === "wrongpass") {
            curW = Theme.authPwW; curH = Theme.authPwH;
        } else if (status === "idle") {
            curW = introDone ? restW : desktopW; curH = introDone ? restH : startH;
        } else {   // scanning / facefail / unlocking-from-face: the small notch with the eyes
            curW = Theme.authScanW; curH = Theme.authScanH;
        }
    }
    // bottom radius of the expanded form: small scan notch = the notch's own corner, bar = the panel radius
    property real panelR: (status === "password" || status === "wrongpass") ? Theme.authPwR : Theme.notchCorner
    Behavior on panelR { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    onStatusChanged: _applyFootprint()
    onShowingFocusedChanged: _applyFootprint()
    onIntroDoneChanged: _applyFootprint()
    onRestWChanged: if (status === "idle" && showingFocused && introDone) curW = restW
    onRestHChanged: if (status === "idle" && showingFocused && introDone) curH = restH
    Component.onCompleted: _applyFootprint()

    // password accepted: the pill becomes the plain resting notch (notch
    // geometry, resting position), not the rounded expanded panel
    readonly property bool unlockPill: showingFocused && status === "unlocking" && unlockFromPassword
    property real expandT: (authActive && !unlockPill && !toDesktop) ? 1 : 0
    Behavior on expandT { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    property real curY: 0
    Behavior on curY { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

    // Was Math.max(curW, restW) — harmless while curW could only ever be
    // >= restW (every pre-existing state: idle/scanning/password all sized
    // >= restW), so it silently never mattered. The idle-number state
    // (numberW, narrower than restW) broke that assumption: root stayed at
    // the WIDER restW while `body` (width: root.curW, no explicit x/anchor
    // of its own — it just defaults to x:0) rendered at the narrower
    // numberW, left-aligned inside root's now-too-wide bounding box instead
    // of centred — root's own anchors.horizontalCenter only centres the
    // bounding box, not whatever's actually drawn inside it.
    implicitWidth: curW + extraW
    // Same fix as implicitWidth above — numberH (36) is shorter than restH
    // (44), the first state where that's ever been true.
    implicitHeight: curH
    width: implicitWidth
    height: implicitHeight

    // hover-grow — only at rest, exactly like Island.qml (hover.enabled:
    // root.mode === "base"). Same formula: origin at the bezel edge in notch
    // form, true centre in pill form.
    property real hoverT: (hover.hovered && !authActive) ? 1 : 0
    Behavior on hoverT { NumberAnimation { duration: Theme.islandHoverMs; easing.type: Easing.OutCubic } }
    readonly property real hoverScaleX: body.width  > 0.5 ? (body.width  + Theme.islandHoverGrowX * hoverT) / body.width  : 1
    readonly property real hoverScaleY: body.height > 0.5 ? (body.height + Theme.islandHoverGrowY * hoverT) / body.height : 1

    Item {
        id: body
        y: root.curY
        width: root.curW + root.extraW
        // Drains into the bezel as absorbT rises — same relationship
        // Island.qml's own shape uses between its Item height (scaled) and
        // its pathData's reference box (unscaled, see IslandShape below).
        height: root.curH * (1 - root.absorbT)
        transform: Scale {
            origin.x: body.width / 2
            origin.y: 0
            xScale: root.hoverScaleX
            yScale: root.hoverScaleY
        }

        IslandShape {
            anchors.fill: parent
            w: root.curW + root.extraW
            h: root.curH   // unscaled reference — absorbT below does the collapsing
            expandT: root.expandT
            absorbT: root.absorbT
            panelRadius: root.panelR
            fillColor: "black"
        }

        Item {
            id: restContent
            anchors.fill: parent
            // Two independent fades multiplied together, not one shared
            // Behavior: authFadeT is its own smooth 160ms transition for
            // the (absorb-unrelated) authActive toggle; absorbFadeT tracks
            // the ALREADY-animating absorbT directly with no extra lag of
            // its own, and reaches 0 at absorbT 0.5 — well before the shape
            // (IslandShape above, driven by the same absorbT) finishes
            // collapsing — so the icon is always gone before or with the
            // shape, never left behind after it (bug fixed 2026-10-04: a
            // single `Behavior on opacity` here was ADDING its own 160ms of
            // lag on top of absorbT's already-animated value, so the icon
            // visibly outlasted the shape's collapse).
            property real authFadeT: (root.authActive && !root.toDesktop) ? 0 : 1
            Behavior on authFadeT { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            readonly property real absorbFadeT: Math.max(0, 1 - root.absorbT * 2)
            opacity: authFadeT * absorbFadeT
            visible: opacity > 0.01

            // ---- focused content: lock icon (default), or a battery/
            // weather glance — same bubble scale+fade swap Island.qml uses
            // between its own clock/battery content (clockHost/batteryHost).
            // Plain white throughout, not Theme.fg1 — matches the big clock
            // below (also hardcoded white) rather than whatever the active
            // desktop theme happens to tint fg1, since the lock screen sits
            // on a photo, not the themed desktop UI.
            Item {
                id: focusedGroup
                anchors.fill: parent
                opacity: root.focusT
                visible: opacity > 0.01

                // the desktop notch's own clock: shown at lock-in start and again while unlocking
                property real clockT: ((root.atStart || root.clockOn) && !root.showBattery) ? 1 : 0
                Behavior on clockT { enabled: root.introStarted; NumberAnimation { duration: 460; easing.type: Easing.InOutCubic } }
                // the padlock appears after the notch has shrunk (see the intro above)
                property real padT: root.padlockOn ? 1 : 0
                Behavior on padT { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                IslandKit.Clock {
                    id: startClock
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: root.sidesShift
                    anchors.verticalCenterOffset: Theme.islandClockNudgeY
                    spacing: 7
                    timePx: Theme.notchClockPx + 1   // matches the desktop notch clock
                    awake: IslandKit.KeepState.on
                    opacity: focusedGroup.clockT
                    visible: opacity > 0.01
                }
                // padlock / battery / weather on a belt: each item sits (i - beltR) slots from the
                // middle, fading as it leaves, clipped to the notch body (like Island.qml's baseCarousel)
                Item {
                    id: belt
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: root.sidesShift
                    width: Math.max(0, root.curW + root.extraW - 2 * Theme.notchFlare - 10)
                    height: parent.height
                    clip: true
                    readonly property real slot: width / 2 + Math.max(root.btnSize, batMeter.implicitWidth, wxRow.implicitWidth) / 2 + 8
                    function fade(i) { return Math.max(0, 1 - Math.abs(i - root.beltR) * 1.15); }

                    Item {
                        id: lockHost
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: (0 - root.beltR) * belt.slot
                        width: root.btnSize; height: root.btnSize
                        opacity: belt.fade(0) * (root.status === "unlocking" ? 0 : focusedGroup.padT)
                        visible: opacity > 0.01
                        MaterialIcon {
                            anchors.centerIn: parent
                            path: Icons.lock
                            size: root.btnSize
                            color: "white"
                        }
                    }
                    Item {
                        id: batHost
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: (1 - root.beltR) * belt.slot
                        width: batMeter.implicitWidth; height: batMeter.implicitHeight
                        opacity: belt.fade(1)
                        visible: opacity > 0.01
                        BatteryMeter {
                            id: batMeter
                            anchors.centerIn: parent
                            showDigits: hover.hovered   // the percentage pops out on hover and widens the notch
                            useTintOverride: true
                            tintOverride: "white"
                        }
                    }
                    Item {
                        id: wxHost
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: (2 - root.beltR) * belt.slot
                        width: wxRow.implicitWidth; height: wxRow.implicitHeight
                        opacity: belt.fade(2)
                        visible: opacity > 0.01
                        // the temperature alone; the weather icon pops out beside it on hover
                        property real wxT: hover.hovered ? 1 : 0
                        Behavior on wxT { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        Row {
                            id: wxRow
                            anchors.centerIn: parent
                            spacing: 4 * wxHost.wxT
                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: root.btnSize * wxHost.wxT; height: root.btnSize
                                clip: true
                                opacity: wxHost.wxT
                                MaterialIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    path: SysState.weatherIconPath
                                    size: root.btnSize
                                    color: "white"
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: SysState.weatherValid ? SysState.weatherTemp + "°" : "--°"
                                color: "white"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.notchClockPx
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }

            IslandKit.NotchSides {
                id: notchSides
                anchors.fill: parent
                timerT: root.timerP
                dndT: root.dndP
                // gone early on the way out and late on the way in: mid-resize the notch is too narrow for them and the clock
                opacity: Math.min(1, Math.max(0, 2 * root.deskSideT - 1) + Math.max(0, 2 * root.lockSideT - 1)) * root.focusT
                visible: opacity > 0.01
            }

            // ---- idle-number content (unfocused screen) — same idea as
            // the desktop's own idle-number notch (island/Island.qml's
            // idleLabelHost), just white to match everything else here.
            // Crossfades with the padlock group as the cursor moves between monitors.
            Text {
                id: numberText
                anchors.centerIn: parent
                opacity: 1 - root.focusT
                visible: opacity > 0.01
                text: String(root.screenIndex)
                color: "white"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.notchClockPx
                font.weight: Font.DemiBold
            }
        }

        // ---- Face ID eyes — island/FaceIdEyes.qml, same as the desktop's auth notch ----
        FaceIdEyes {
            anchors.fill: parent
            // "unlocking" from a face scan shows the happy eyes; ringVisible
            // limits it to the hold phase, before the notch drains.
            phase: root.status === "facefail" ? "facefail"
                 : root.status === "scanning" ? "scanning"
                 : (root.status === "unlocking" && !root.unlockFromPassword) ? "success" : "idle"
            opacity: root.ringVisible ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }

        // ---- password bar — ported from island/AuthBar.qml's visible
        // layer (retry / dots / lock), plus the real input right here
        // instead of in a second window (see header note).
        Item {
            id: pwBar
            anchors.fill: parent
            opacity: root.pwVisible ? 1 : 0
            // visible is NOT just `opacity > 0.01` here (unlike every other
            // swap in this file) — pwInput below needs to be focusable
            // (hence structurally visible) through the WHOLE auth flow,
            // scanning included, for type-to-jump to work; an invisible
            // ancestor can't hold keyboard focus. opacity alone still gates
            // what's actually seen.
            visible: root.authActive
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            readonly property int cornerInset: Theme.notchFlare + Theme.authPwR

            // padlock-opening is the only thing that should animate while
            // unlocking from the password bar
            property real unlockFadeT: (root.status === "unlocking" && root.unlockFromPassword) ? 0 : 1
            Behavior on unlockFadeT { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            // 0 -> padlock at the bar's right end, 1 -> centred in the shrunken pill
            property real shrinkT: (root.status === "unlocking" && root.unlockFromPassword) ? 1 : 0
            Behavior on shrinkT { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

            Item {
                id: retry
                opacity: pwBar.unlockFadeT
                width: 46; height: parent.height
                x: pwBar.cornerInset - width / 2
                anchors.verticalCenter: parent.verticalCenter

                property real bump: 1
                function pulse() { bumpAnim.restart(); }
                SequentialAnimation {
                    id: bumpAnim
                    NumberAnimation { target: retry; property: "bump"; to: 1.3; duration: 130; easing.type: Easing.OutBack; easing.overshoot: 4 }
                    NumberAnimation { target: retry; property: "bump"; to: 1.0; duration: 210; easing.type: Easing.OutCubic }
                }
                Connections {
                    target: root
                    function onStatusChanged() { if (root.status === "scanning") retry.pulse(); }
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    size: 22
                    path: Icons.faceId
                    color: "white"
                    scale: retry.bump
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { retry.pulse(); root.activated(); }
                }
            }

            Item {
                id: lockIcon
                width: 46; height: parent.height
                readonly property real endX: pwBar.width - pwBar.cornerInset - width / 2
                x: endX + ((pwBar.width - width) / 2 - endX) * pwBar.shrinkT
                anchors.verticalCenter: parent.verticalCenter

                readonly property bool ok: root.status === "unlocking" && root.unlockFromPassword
                // flips only once the pill has finished shrinking
                property bool opened: false
                property bool rejected: false
                property real bump: 1
                property real shakeX: 0

                Connections {
                    target: root
                    function onStatusChanged() {
                        if (lockIcon.ok) unlockAnim.restart();
                        else if (root.status !== "unlocking") lockIcon.opened = false;
                        if (root.status === "wrongpass") { lockIcon.rejected = true; rejectClear.restart(); lockShake.restart(); }
                    }
                }
                Timer { id: rejectClear; interval: 620; onTriggered: lockIcon.rejected = false }
                SequentialAnimation {
                    id: unlockAnim
                    PauseAnimation { duration: 320 }   // let the pill finish shrinking
                    ScriptAction { script: lockIcon.opened = true }
                    NumberAnimation { target: lockIcon; property: "bump"; to: 1.28; duration: 140; easing.type: Easing.OutBack; easing.overshoot: 3 }
                    NumberAnimation { target: lockIcon; property: "bump"; to: 1.0;  duration: 200; easing.type: Easing.OutCubic }
                }
                SequentialAnimation {
                    id: lockShake
                    NumberAnimation { target: lockIcon; property: "shakeX"; to: -6; duration: 40 }
                    NumberAnimation { target: lockIcon; property: "shakeX"; to:  6; duration: 40 }
                    NumberAnimation { target: lockIcon; property: "shakeX"; to: -5; duration: 40 }
                    NumberAnimation { target: lockIcon; property: "shakeX"; to:  5; duration: 40 }
                    NumberAnimation { target: lockIcon; property: "shakeX"; to: -3; duration: 40 }
                    NumberAnimation { target: lockIcon; property: "shakeX"; to:  0; duration: 40 }
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    size: 21
                    path:  lockIcon.opened ? Icons.lockOpen : Icons.lock
                    color: "white"   // bright white in every state: no green/red tint (the author)
                    scale: lockIcon.bump
                    transform: Translate { x: lockIcon.shakeX }
                    Behavior on color { ColorAnimation { duration: 160 } }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.pwCount > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: pwInput.submit()
                }
            }

            // Dots + caret viewport: the newest dot always sits fully visible
            // just left of the caret; older dots slide left and fade out
            // before reaching the clip edge, so none is ever drawn half-cut.
            Item {
                id: dotsView
                anchors.left: retry.right
                anchors.leftMargin: 6
                anchors.right: lockIcon.left
                anchors.rightMargin: 6
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                clip: true
                opacity: pwBar.unlockFadeT

                readonly property real caretGap: 3
                readonly property real caretW: 2

                Row {
                    id: dotRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    x: Math.min(0, dotsView.width - width - dotsView.caretGap - dotsView.caretW)
                    Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Repeater {
                        model: root.pwCount
                        Rectangle {
                            id: dot
                            width: 7; height: 7; radius: 3.5
                            color: "white"
                            scale: 0.2
                            opacity: dotRow.x >= 0 ? 1 : Math.max(0, Math.min(1, (dotRow.x + x) / 14))
                            Component.onCompleted: pop.start()
                            NumberAnimation {
                                id: pop
                                target: dot; property: "scale"; to: 1
                                duration: 150; easing.type: Easing.OutBack; easing.overshoot: 3
                            }
                        }
                    }
                }

                AnimatedCaret {
                    id: caret
                    anchors.fill: parent
                    caretW: dotsView.caretW; caretH: 16
                    color: "white"
                    targetX: dotRow.x + dotRow.width + (root.pwCount > 0 ? dotsView.caretGap : 0)
                    active: root.pwVisible && (root.status === "password" || root.status === "wrongpass")
                }
            }
            // real hidden input — transparent, NOT visible:false (an
            // invisible item can't hold keyboard focus). The lock surface
            // (unlike the always-mapped desktop island) holds real focus
            // reliably, so this needs no separate window.
            TextInput {
                id: pwInput
                width: 1; height: 1
                color: "transparent"
                selectionColor: "transparent"
                selectedTextColor: "transparent"
                echoMode: TextInput.Password
                cursorVisible: false
                enabled: !root.passwordBusy

                function submit() {
                    if (text.length > 0 && !root.passwordBusy) root.submitPassword(text);
                }
                onTextChanged: {
                    root.pwCount = text.length;
                    if (text.length > 0 && root.status === "wrongpass") root.editingStarted();
                    // type-to-jump — same trigger AuthBar.qml's own
                    // TextInput uses (onTextChanged while scanning/
                    // facefail). The typed character stays in `text`;
                    // Lock.qml's typeToPassword() only changes status, so
                    // nothing here gets cleared by that transition.
                    else if (text.length > 0 && (root.status === "scanning" || root.status === "facefail"))
                        root.requestPassword();
                }
                Keys.onReturnPressed: pwInput.submit()
                Keys.onEnterPressed:  pwInput.submit()
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_R && (e.modifiers & Qt.ControlModifier)) { root.activated(); e.accepted = true; }
                }
            }
            Connections {
                target: root
                function onStatusChanged() {
                    // showingFocused guard: status is shared globally (see
                    // authActive above) — without this, the unfocused
                    // screen's own (invisible but still live) pwInput would
                    // steal real keyboard focus the instant the FOCUSED
                    // screen's status becomes "password".
                    if (!root.showingFocused) return;
                    if (root.status === "password" || root.status === "wrongpass") {
                        if (root.status === "wrongpass") pwInput.text = "";
                        Qt.callLater(function() { pwInput.forceActiveFocus(); });
                    } else if (root.status === "scanning") {
                        // fresh scan start — the only path into "scanning",
                        // so there's never legitimate leftover text here.
                        // Still grab focus (not just visibility) so a
                        // keystroke mid-scan actually reaches pwInput at
                        // all — type-to-jump needs this, not just the
                        // eventual "password" transition.
                        pwInput.text = "";
                        Qt.callLater(function() { pwInput.forceActiveFocus(); });
                    } else if (root.status === "facefail") {
                        Qt.callLater(function() { pwInput.forceActiveFocus(); });
                    } else if (root.status === "idle") {
                        pwInput.text = "";
                    }
                }
            }
            // OnDemand/fresh-map focus can drop — re-assert a few times, same
            // belt-and-suspenders as AuthBar.qml's own `refocus` timer.
            // Covers scanning/facefail too now, not just pwVisible — type-
            // to-jump needs pwInput actually focused through the whole scan,
            // not just once it's already showing the password box.
            Timer {
                id: refocus
                interval: 40; repeat: true
                property int n: 0
                running: root.pwVisible || (root.showingFocused && (root.status === "scanning" || root.status === "facefail"))
                onRunningChanged: if (running) n = 0
                onTriggered: { pwInput.forceActiveFocus(); if (++n >= 6) stop(); }
            }
        }

        HoverHandler {
            id: hover
            enabled: root.showingFocused && !root.authActive
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: root.showingFocused && !root.authActive
            onTapped: root.activated()
        }
    }
}
