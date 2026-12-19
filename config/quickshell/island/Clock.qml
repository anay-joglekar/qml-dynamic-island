import QtQuick
import QtQuick.Shapes
import "root:/theme"

// Shared clock for the notch / pill / expanded panel: time, then a fainter +
// thinner AM/PM. Digits and AM/PM flip independently on change (see
// FlipChar) instead of snapping. `timePx`/`ampmPx` let a caller scale it up
// (same weight, just bigger) without duplicating this layout; `showSeconds`
// adds a ":SS" group for views that want it — off by default so the compact
// notch/pill is unaffected.
Row {
    id: root
    spacing: 4

    property int timePx: Theme.notchClockPx
    property int ampmPx: 11
    property bool showSeconds: false
    // the screen is being kept awake (island/KeepState.qml): a cup takes AM/PM's place, set a little further from the digits,
    // and with no AM/PM the time is 24-hour
    property bool awake: false
    readonly property int awakeGap: 4
    property real awakeT: awake ? 1 : 0
    Behavior on awakeT { NumberAnimation { duration: 320; easing.type: Easing.InOutCubic } }

    property var now: new Date()
    Timer {
        interval: 1000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    readonly property int hour24: root.now.getHours()
    readonly property int hour: root.awake ? hour24 : hour24 % 12 || 12
    readonly property int minute: root.now.getMinutes()
    readonly property int second: root.now.getSeconds()

    Row {
        anchors.verticalCenter: parent.verticalCenter
        FlipChar { value: root.hour >= 10 || root.awake ? String(Math.floor(root.hour / 10)) : ""; pixelSize: root.timePx }
        FlipChar { value: String(root.hour % 10); pixelSize: root.timePx }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            // the font's colon sits low in its line box next to the digits: lift it onto their centre
            anchors.verticalCenterOffset: -Math.max(1, Math.round(root.timePx * 0.11))
            text: ":"
            color: Theme.fg0
            font.family: Theme.fontFamily
            font.pixelSize: root.timePx
            font.weight: Font.DemiBold
        }
        FlipChar { value: String(Math.floor(root.minute / 10)); pixelSize: root.timePx }
        FlipChar { value: String(root.minute % 10); pixelSize: root.timePx }

        Text {
            visible: root.showSeconds
            anchors.verticalCenter: parent.verticalCenter
            text: ":"
            color: Theme.fg0
            font.family: Theme.fontFamily
            font.pixelSize: root.timePx
            font.weight: Font.DemiBold
        }
        FlipChar { visible: root.showSeconds; value: String(Math.floor(root.second / 10)); pixelSize: root.timePx }
        FlipChar { visible: root.showSeconds; value: String(root.second % 10); pixelSize: root.timePx }
    }

    Item {
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: meridiem.implicitWidth + root.awakeT * root.awakeGap
        implicitHeight: meridiem.implicitHeight
        FlipChar {
            id: meridiem
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -root.awakeT * root.awakeGap / 2     // stays where it was while it fades
            anchors.verticalCenterOffset: -root.awakeT * 5     // lifts out as the cup rises in
            opacity: 1 - root.awakeT
            value: root.hour24 < 12 ? "AM" : "PM"
            textColor: Theme.fg2
            pixelSize: root.ampmPx
            weight: Font.Light
        }
        Shape {
            id: cup
            readonly property real k: width / 2598             // the path's box: x 255..2853, y -1691..251
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.awakeGap / 2
            anchors.verticalCenterOffset: -3 + (1 - root.awakeT) * 5
            width: Math.round(root.ampmPx * 1.5)
            height: 1942 * k
            opacity: root.awakeT
            visible: opacity > 0.01
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "#f5f5f7"
                strokeWidth: -1
                fillRule: ShapePath.WindingFill
                scale: Qt.size(cup.k, cup.k)
                PathSvg { path: Icons.awakeCup }
            }
            transform: Translate { x: -255 * cup.k; y: 1691 * cup.k }
        }
    }
}
