import QtQuick
import "root:/theme"
import "root:/bar" as BarKit

// Volume/brightness OSD — lives inside Island.qml's "osd" mode, filling the
// widened pill. Apple-style: thin track + small glassy pill thumb, ported
// from the old bar/Workspaces.qml pill (same interaction/feel), just resized
// to the island's widened-pill footprint instead of the bar's own pill.
Item {
    id: root

    property bool grabbed: false

    // Boundary buzz: shakes horizontally when vol/brightness hits 0 or 100%.
    property real _shakeX: 0
    transform: Translate { x: root._shakeX }
    Connections {
        target: BarKit.OsdState
        function onBuzzed() {
            if (!shakeAnim.running) shakeAnim.start();
            shakeOffT.restart();
        }
    }
    Timer { id: shakeOffT; interval: 500 }
    SequentialAnimation {
        id: shakeAnim
        PropertyAnimation { target: root; property: "_shakeX"; from: 0;  to: 6;  duration: 60; easing.type: Easing.OutCubic }
        PropertyAnimation { target: root; property: "_shakeX"; from: 6;  to: -5; duration: 60; easing.type: Easing.OutCubic }
        PropertyAnimation { target: root; property: "_shakeX"; from: -5; to: 4;  duration: 60; easing.type: Easing.OutCubic }
        PropertyAnimation { target: root; property: "_shakeX"; from: 4;  to: -3; duration: 60; easing.type: Easing.OutCubic }
        PropertyAnimation { target: root; property: "_shakeX"; from: -3; to: 0;  duration: 60; easing.type: Easing.OutCubic }
        ScriptAction { script: if (shakeOffT.running) shakeAnim.start() }
    }

    // The OSD is the widened notch (flush to the bezel), so the icon is concentric with its
    // rounded bottom corner: centred on the corner arc's centre, notchFlare + notchCorner in
    // from the edge (the same spot the dictation mic and the launcher's search icon use). The
    // percentage mirrors it on the right.
    readonly property real padH: Theme.notchFlare + Theme.notchCorner - iconW / 2
    readonly property real iconW: 20
    readonly property real iconGap: 12
    readonly property real pctW: 36
    readonly property real pctGap: 12
    readonly property real trackX: padH + iconW + iconGap
    readonly property real trackEnd: width - padH - pctGap - pctW
    readonly property real trackW: Math.max(20, trackEnd - trackX)

    // Holds the drag value; syncs with OsdState when not grabbed. While
    // grabbed the value tracks the mouse 1:1 (no lag); key/poll-driven
    // changes get a short smooth settle.
    property real dragVal: BarKit.OsdState.value
    Behavior on dragVal {
        enabled: !root.grabbed
        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
    }
    Connections {
        target: BarKit.OsdState
        function onValueChanged() { if (!root.grabbed) root.dragVal = BarKit.OsdState.value }
        function onTypeChanged()  { root.dragVal = BarKit.OsdState.value }
    }

    // Icon — the author's 2026-11-22 set: brightness has 5 levels (each a fifth of the range), volume has
    // mute, low, medium and high (thirds). Pure white; the icons are sized as one family (see
    // theme/Icons.qml) so none looks bigger than another.
    MaterialIcon {
        x: root.padH
        anchors.verticalCenter: parent.verticalCenter
        size: root.iconW
        color: "white"
        path: {
            if (BarKit.OsdState.type === "brightness") {
                var p = BarKit.OsdState.bright * 100;
                if (p >= 80) return Icons.osdBright5;
                if (p >= 60) return Icons.osdBright4;
                if (p >= 40) return Icons.osdBright3;
                if (p >= 20) return Icons.osdBright2;
                return Icons.osdBright1;
            }
            if (BarKit.OsdState.muted || BarKit.OsdState.vol <= 0.001) return Icons.osdVolMute;
            if (BarKit.OsdState.vol < 1 / 3) return Icons.osdVolLow;
            if (BarKit.OsdState.vol < 2 / 3) return Icons.osdVolMid;
            return Icons.osdVolHigh;
        }
    }

    // Slider track — thin line + small glassy pill thumb. The thumb is solid
    // when idle and turns translucent while grabbed; nothing else resizes.
    Item {
        id: trackArea
        x: root.trackX
        anchors.verticalCenter: parent.verticalCenter
        width: root.trackW; height: 16

        readonly property real lineH: 5
        readonly property real thumbW: 22
        readonly property real thumbH: 16
        readonly property real half: thumbW / 2
        readonly property real cx: Math.max(half, Math.min(width - half, width * Math.max(0, Math.min(1, root.dragVal))))

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: trackArea.lineH; radius: height / 2
            color: Theme.bg3
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: trackArea.cx; height: trackArea.lineH; radius: height / 2
            color: Theme.fg1
        }
        Rectangle {
            id: thumb
            x: trackArea.cx - trackArea.half
            anchors.verticalCenter: parent.verticalCenter
            width: trackArea.thumbW; height: trackArea.thumbH; radius: height / 2; z: 1
            antialiasing: true
            color: Theme.fg0
            opacity: root.grabbed ? 0.5 : 1.0
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, root.grabbed ? 0.45 : 0.18)
            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
            transform: Scale {
                origin.x: trackArea.thumbW / 2; origin.y: trackArea.thumbH / 2
                xScale: root.grabbed ? 1.4 : 1.0
                yScale: root.grabbed ? 1.4 : 1.0
                Behavior on xScale { SpringAnimation { spring: 4.5; damping: 0.28 } }
                Behavior on yScale { SpringAnimation { spring: 4.5; damping: 0.28 } }
            }
        }
        MouseArea {
            anchors.fill: parent
            anchors.topMargin: -8; anchors.bottomMargin: -8
            preventStealing: true
            function applyAt(mx) {
                root.dragVal = Math.max(0, Math.min(1, mx / trackArea.width));
                BarKit.OsdState.setValue(root.dragVal);
            }
            onPressed: (m) => { root.grabbed = true; applyAt(m.x); }
            onPositionChanged: (m) => { if (pressed) applyAt(m.x); }
            onReleased: { BarKit.OsdState.resetHide(); root.grabbed = false; }
        }
    }

    Text {
        x: root.trackEnd + root.pctGap
        anchors.verticalCenter: parent.verticalCenter
        width: root.pctW
        horizontalAlignment: Text.AlignRight
        text: Math.round(root.dragVal * 100) + "%"
        color: Theme.text
        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize - 2; font.weight: Font.DemiBold
    }
}
