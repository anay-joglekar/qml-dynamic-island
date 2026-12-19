import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "root:/theme"

// The auth-mode password bar, in its OWN window (like notifications/PolkitPill).
// The island surface can't hold keyboard focus, and an Exclusive-focus capture
// window steals pointer events from the island — so the bar's real TextInput
// and its click targets (Face ID retry, lock) live here, with OnDemand focus.
// The visible bar sits exactly over the island's short/wide auth tab.
PanelWindow {
    id: root

    // sticky: shown from `password` onward, through the success/fail that follow;
    // cleared by a fresh scan or close.
    property bool barShown: false

    // Face ID keeps running when the cursor crosses to another monitor — the island
    // there takes over the notch, so the bar window has to follow it.
    screen: {
        for (const sc of Quickshell.screens)
            if (sc.name === IslandState.focusedScreenName) return sc;
        return Quickshell.screens[0];
    }

    visible: AuthState.open
    anchors { top: true; left: true; right: true }
    // ignore the island's exclusion zone entirely → this window sits at the
    // true top edge and never repositions when the tab morphs / the reserve
    // changes. `bar` at y:0 lands exactly over the island tab.
    exclusionMode: ExclusionMode.Ignore
    implicitHeight: Theme.authTabH + 60
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-island-auth-bar"
    // Exclusive the whole session — keystrokes must always land in the field,
    // and the `mask` below already limits pointer input to the bar rect so the
    // click targets still work.
    WlrLayershell.keyboardFocus: AuthState.open ? WlrKeyboardFocus.Exclusive
                                                : WlrKeyboardFocus.None

    // only the visible bar captures clicks; during the scan maskRect is 0×0 so
    // the window is click-through and nothing is stolen from the island.
    mask: Region { item: maskRect }
    Item {
        id: maskRect
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width:  root.barShown ? Theme.authPwW : 0
        height: root.barShown ? Theme.authPwH : 0
    }


    // ── real hidden input ── (transparent, NOT visible:false — an invisible
    //    item can't hold keyboard focus)
    TextInput {
        id: input
        width: 1; height: 1
        color: "transparent"
        selectionColor: "transparent"
        selectedTextColor: "transparent"
        echoMode: TextInput.Password
        cursorVisible: false

        // don't clear on submit — the dots stay visible while it checks / while
        // the padlock unlocks. Cleared on reject, close, or a fresh scan.
        function submit() {
            if (text.length > 0 && !AuthState._submitted && AuthState.phase === "password") {
                AuthState.submitPassword(text);
                lock.press();
            }
        }

        onTextChanged: {
            AuthState.pwCount = text.length;
            // start typing during the scan / the "not recognised" beat → jump
            // straight to the password field. Only with a real polkit flow —
            // a bare `sudo` scan has no password fallback (see AuthState.toPassword).
            if (text.length > 0 && AuthState.flow && (AuthState.phase === "scanning" || AuthState.phase === "facefail"))
                AuthState.toPassword();
        }
        Keys.onEscapePressed: AuthState.cancel()
        Keys.onReturnPressed: input.submit()
        Keys.onEnterPressed:  input.submit()
        Keys.onPressed: (e) => {
            AuthState.capsLockOn = (e.modifiers & Qt.CapsLockModifier) !== 0;
            if (e.key === Qt.Key_R && (e.modifiers & Qt.ControlModifier)) { AuthState.scan(); e.accepted = true; }
        }
        Keys.onReleased: (e) => { AuthState.capsLockOn = (e.modifiers & Qt.CapsLockModifier) !== 0; }
    }

    Connections {
        target: AuthState
        function onOpenChanged() {
            if (AuthState.open) { input.text = ""; Qt.callLater(() => input.forceActiveFocus()); }
            else { input.text = ""; root.barShown = false; }
        }
        function onPhaseChanged() {
            // let the tab finish morphing to the wide shape before the bar
            // content fades in
            if (AuthState.phase === "password")                                    barDelay.restart();
            else if (AuthState.phase === "scanning" || AuthState.phase === "idle") { barDelay.stop(); root.barShown = false; input.text = ""; }
            if (root.visible) input.forceActiveFocus();
        }
        function onSubmitRequested()  { input.submit(); }
        function onPasswordRejected() { input.text = ""; }
    }
    Timer { id: barDelay; interval: 300; onTriggered: root.barShown = true }
    onVisibleChanged: if (visible) refocus.restart()
    onBarShownChanged: if (visible) refocus.restart()
    // OnDemand/Exclusive transitions and fresh maps can drop focus — re-assert
    // it a few times over ~200ms.
    Timer {
        id: refocus
        interval: 40; repeat: true
        property int n: 0
        onRunningChanged: if (running) n = 0
        onTriggered: { input.forceActiveFocus(); if (++n >= 6) stop(); }
    }

    // ── the visible bar — overlays the island's auth tab ───────────────
    Item {
        id: bar
        // password accepted -> shrink to the same padlock-only pill the island
        // shape morphs to (Island.qml's authW/authH), same 300ms curve
        readonly property bool unlocking: AuthState.phase === "success" && AuthState.successFromPassword
        width:  unlocking ? Theme.authUnlockW : Theme.authPwW
        height: unlocking ? Theme.authUnlockH : Theme.authPwH
        Behavior on width  { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        opacity: root.barShown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        readonly property int cornerInset: Theme.notchFlare + Theme.authPwR
        property real unlockFadeT: unlocking ? 0 : 1
        Behavior on unlockFadeT { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        property real shrinkT: unlocking ? 1 : 0   // 0 = padlock at the right end, 1 = centred
        Behavior on shrinkT { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        // face-ID retry (left) — click or Ctrl+R to re-run the scan
        Item {
            id: retry
            opacity: bar.unlockFadeT
            width: 46; height: parent.height
            x: bar.cornerInset - width / 2
            anchors.verticalCenter: parent.verticalCenter

            property real bump: 1
            function pulse() { bumpAnim.restart(); }
            SequentialAnimation {
                id: bumpAnim
                NumberAnimation { target: retry; property: "bump"; to: 1.3; duration: 130; easing.type: Easing.OutBack; easing.overshoot: 4 }
                NumberAnimation { target: retry; property: "bump"; to: 1.0; duration: 210; easing.type: Easing.OutCubic }
            }
            Connections {
                target: AuthState
                function onPhaseChanged() { if (AuthState.phase === "scanning") retry.pulse(); }
            }
            MaterialIcon {
                anchors.centerIn: parent
                size: 22
                path: Icons.faceId
                color: Theme.fg0
                scale: retry.bump
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: { retry.pulse(); AuthState.scan(); }
            }
        }

        // lock (right) — click or Enter to submit
        Item {
            id: lock
            width: 46; height: parent.height
            readonly property real endX: bar.width - bar.cornerInset - width / 2
            x: endX + ((bar.width - width) / 2 - endX) * bar.shrinkT
            anchors.verticalCenter: parent.verticalCenter

            readonly property bool ok: AuthState.phase === "success"
            // swaps to the open padlock only once the pill has finished shrinking
            property bool opened: false
            property bool rejected: false
            property real bump: 1
            property real shakeX: 0

            function press() { pressAnim.restart(); }   // instant ack on submit

            Connections {
                target: AuthState
                function onPhaseChanged() {
                    if (AuthState.phase === "success") unlockAnim.restart();
                    else lock.opened = false;
                }
                function onPasswordRejected() { lock.rejected = true; rejectClear.restart(); lockShake.restart(); }
            }
            Timer { id: rejectClear; interval: 620; onTriggered: lock.rejected = false }
            SequentialAnimation {
                id: pressAnim
                NumberAnimation { target: lock; property: "bump"; to: 0.82; duration: 80;  easing.type: Easing.OutCubic }
                NumberAnimation { target: lock; property: "bump"; to: 1.0;  duration: 160; easing.type: Easing.OutBack; easing.overshoot: 2 }
            }
            SequentialAnimation {
                id: unlockAnim
                PauseAnimation { duration: AuthState.successFromPassword ? 320 : 0 }
                ScriptAction { script: lock.opened = true }
                NumberAnimation { target: lock; property: "bump"; to: 1.28; duration: 140; easing.type: Easing.OutBack; easing.overshoot: 3 }
                NumberAnimation { target: lock; property: "bump"; to: 1.0;  duration: 200; easing.type: Easing.OutCubic }
            }
            SequentialAnimation {
                id: lockShake
                NumberAnimation { target: lock; property: "shakeX"; to: -6; duration: 40 }
                NumberAnimation { target: lock; property: "shakeX"; to:  6; duration: 40 }
                NumberAnimation { target: lock; property: "shakeX"; to: -5; duration: 40 }
                NumberAnimation { target: lock; property: "shakeX"; to:  5; duration: 40 }
                NumberAnimation { target: lock; property: "shakeX"; to: -3; duration: 40 }
                NumberAnimation { target: lock; property: "shakeX"; to:  0; duration: 40 }
            }
            MaterialIcon {
                anchors.centerIn: parent
                size: 21
                path:  lock.opened ? Icons.lockOpen : Icons.lock
                color: "white"   // bright white in every state, same as the lock screen
                scale: lock.bump
                transform: Translate { x: lock.shakeX }
                Behavior on color { ColorAnimation { duration: 160 } }
            }
            MouseArea {
                anchors.fill: parent
                enabled: AuthState.pwCount > 0
                cursorShape: Qt.PointingHandCursor
                onClicked: input.submit()
            }
        }

        // dots + caret viewport: the newest dot always sits fully visible just
        // left of the caret; older dots slide left and fade out before the clip
        // edge, so none is ever drawn half-cut.
        Item {
            id: dotsView
            anchors.left: retry.right
            anchors.leftMargin: 6
            anchors.right: lock.left
            anchors.rightMargin: 6
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            clip: true
            opacity: bar.unlockFadeT

            readonly property real caretGap: 3
            readonly property real caretW: 2

            Row {
                id: dotRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7
                x: Math.min(0, dotsView.width - width - dotsView.caretGap - dotsView.caretW)
                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Repeater {
                    model: AuthState.pwCount
                    Rectangle {
                        id: dot
                        width: 7; height: 7; radius: 3.5
                        color: Theme.fg0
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
                color: Theme.fg0
                targetX: dotRow.x + dotRow.width + (AuthState.pwCount > 0 ? dotsView.caretGap : 0)
                active: root.barShown && AuthState.phase === "password"
            }
        }
    }
}
