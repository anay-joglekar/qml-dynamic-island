import QtQuick
import QtQuick.Shapes
import "root:/theme"
import "root:/bar"
import "root:/notifications"

// Notification toast — lives inside Island.qml's "notif" mode, filling its
// (currently fixed) shape. Icon bottom-left, dismiss bottom-right, both
// concentric with the shape's own rounded corners (same trick FaceIdRing
// uses for the auth tab's frame). Persistent notifications show a static
// full ring around the dismiss button; flash notifications sweep it 1->0
// over 5s and auto-dismiss when it empties.
Item {
    id: root

    property var  notif: null
    property bool persistent: false
    signal dismiss()

    // pop when swapping straight from one toast to the next (back-to-back
    // notifications) — the island shape stays expanded, so this is the only
    // "something changed" cue. Not used on first open (the shape morph is).
    property var  _prevNotif: null
    property real contentScale: 1
    scale: contentScale
    NumberAnimation {
        id: popAnim
        target: root; property: "contentScale"
        from: 0.82; to: 1; duration: 240
        easing.type: Easing.OutBack; easing.overshoot: 1.7
    }

    readonly property var    info:  notif ? Notifs.appInfo(notif) : { name: "", icon: "" }
    readonly property string label: notif ? Notifs.title(notif) : ""

    // ── concentric-corner geometry ───────────────────────────────────────
    // icon/dismiss are circles of radius btnSize/2. The shape's bottom-corner
    // fillets (radius Theme.islandPanelRadius) are centred at
    // (notchFlare + islandPanelRadius) in from the left/right edges — same
    // formula as AuthBar.qml's cornerInset — not just islandPanelRadius; the
    // concave top flare shifts the whole bottom corner inward by that much.
    // Vertically there's no flare offset, so the bottom inset has no +notchFlare.
    readonly property int  btnSize: 22
    readonly property real insetX:  Theme.notchFlare + Theme.islandPanelRadius - btnSize / 2
    // vertical inset is hand-tuned rather than tracking islandPanelRadius — at
    // notifH 50 the radius-derived value pinned the content to the top edge.
    readonly property real insetY:  14

    readonly property bool isBattery: String(root.info.k || "").indexOf("battery") === 0
    readonly property int  batIconSize: 30
    // battery matIcon: X pushed inward so its bottom-left corner sits on the
    // 45° bisector of the notch corner. Tuned by eye for this size.
    readonly property real batLeftMargin: 32

    // the horizontal line the icon, title and dismiss button all centre on
    readonly property real lineY: height - insetY - btnSize / 2

    property real ringProgress: 1
    // true while the toast is really on screen (Island.qml). The 5 s countdown runs only then: a toast
    // held back (media player, timer) must not expire unseen.
    property bool shown: true
    onShownChanged: { if (shown) _restartRing(); else flashAnim.stop(); }
    NumberAnimation {
        id: flashAnim
        target: root; property: "ringProgress"
        from: 1; to: 0; duration: 5000
        // re-check persistent at fire time: a binding-order race can let this
        // animation start before `persistent` settles true for a critical
        // notif — the guard makes that harmless (ring just sits full).
        onFinished: if (!root.persistent) root.dismiss()
    }
    function _restartRing() {
        flashAnim.stop();
        // notif went null — the toast is closing (dismissed/expired/collapsed
        // away). Leave ringProgress wherever it landed; resetting to 1 here
        // flashes the ring back to a full circle for the fade-out.
        if (!notif) return;
        ringProgress = 1;
        if (!persistent && shown) flashAnim.restart();
    }
    onNotifChanged: {
        if (notif && _prevNotif) popAnim.restart();   // swap while already open
        _prevNotif = notif;
        _restartRing();
    }
    onPersistentChanged: _restartRing()

    Item {
        id: line
        anchors.left: parent.left; anchors.right: parent.right
        y: root.lineY; height: 0
    }

    // matIcon (a purpose-built theme/Icons.qml path, e.g. low battery /
    // bluetooth) wins when Notifs.appInfo sets one; otherwise fall back to
    // the real app's own icon.
    Item {
        id: icon
        width:  root.isBattery ? root.batIconSize : root.btnSize
        height: root.isBattery ? root.batIconSize : root.btnSize
        anchors.left: parent.left
        anchors.leftMargin: root.isBattery ? root.batLeftMargin : root.insetX
        anchors.verticalCenter: line.verticalCenter

        MaterialIcon {
            anchors.centerIn: parent
            visible: !!root.info.matIcon
            path: root.info.matIcon || ""
            size: parent.width
            color: Theme.fg1
        }
        AppIcon {
            anchors.fill: parent
            visible: !root.info.matIcon
            iconName: root.info.icon
            size: root.btnSize
        }
    }

    Text {
        anchors.left: icon.right; anchors.leftMargin: 12
        anchors.right: closeBtn.left; anchors.rightMargin: 10
        anchors.verticalCenter: line.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: root.label
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.weight: Font.Medium
        elide: Text.ElideRight
    }

    Item {
        id: closeBtn
        // grey at rest; white for a moment when the toast is dismissed (a click on it, or Super+Backspace: Notifs.dismissFlash)
        readonly property color tint: Notifs.dismissFlash ? "#ffffff" : Theme.fg3
        width: root.btnSize; height: root.btnSize
        anchors.right: parent.right; anchors.rightMargin: root.insetX
        anchors.verticalCenter: line.verticalCenter

        Shape {
            anchors.fill: parent
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 2
                strokeColor: closeBtn.tint
                fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: root.btnSize / 2; centerY: root.btnSize / 2
                    radiusX: root.btnSize / 2 - 2.5; radiusY: root.btnSize / 2 - 2.5
                    startAngle: -90
                    sweepAngle: -360 * (root.persistent ? 1 : Math.max(0, Math.min(1, root.ringProgress)))
                }
            }
        }
        // Plain × drawn from two rotated bars, not a converted glyph — exact
        // by construction (rotation around the shared centre), no path/font
        // centring to get wrong.
        Item {
            anchors.centerIn: parent
            width: 10; height: 10
            Rectangle {
                anchors.centerIn: parent
                width: parent.width; height: 2; radius: 1
                rotation: 45
                color: closeBtn.tint
                Behavior on color { ColorAnimation { duration: 90 } }
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width; height: 2; radius: 1
                rotation: -45
                color: closeBtn.tint
                Behavior on color { ColorAnimation { duration: 90 } }
            }
        }
        MouseArea {
            id: closeMa
            anchors.fill: parent; anchors.margins: -4
            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: Notifs.flashDismiss()
        }
    }
}
