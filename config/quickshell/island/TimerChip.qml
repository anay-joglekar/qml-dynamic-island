import QtQuick
import QtQuick.Shapes
import "root:/theme"

// The running timer in a notch: a progress ring concentric with the bottom-left corner (hourglass inside) and the time
// left at the right corner. Fill the notch body with it. The desktop notch (island/Island.qml) and the lock screen's
// (lock/LockNotch.qml) use it, with the same gap between ring, middle content and time.
Item {
    id: chip

    property bool clickable: false
    property real timeInset: 0      // the time moves in this far when Do Not Disturb's bell has the corner
    signal ringClicked()

    readonly property real gap: 20.5
    readonly property real ringCx: Theme.notchFlare + Theme.notchCorner     // centre of the corner arc, and of the ring
    readonly property real ringCy: Theme.notchH - Theme.notchCorner
    readonly property real edge: ringCx - 10      // the time's right margin mirrors the ring's left one
    // red for a plain timer and for a Pomodoro focus step, white for its breaks
    readonly property color accent: (TimerState.pomo && !TimerState.pomoFocus) ? "#ffffff" : "#d9483f"
    readonly property real dim: TimerState.phase === "paused" ? 0.5 : 1

    TextMetrics {
        id: metrics
        font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
        font.features: { "tnum": 1 }     // as the time is drawn: without it the width comes out short
        text: TimerState.chipSample
    }
    property real textW: metrics.advanceWidth
    Behavior on textW { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

    // how much wider than notchW + flares the clock notch gets to hold the chip around content `w` wide
    // where the middle of a digit sits below its baseline (measured at 4x, the metrics come in whole pixels)
    readonly property real inkMid: (zero.tightBoundingRect.y + zero.tightBoundingRect.height / 2) / 4
    TextMetrics {
        id: zero
        font.family: Theme.fontFamily; font.pixelSize: 52; font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        text: "0"
    }
    property real axisT: 0       // 1 with Do Not Disturb up too: the time sits on the line through the ring's and bell's centres

    function extra(w) { return Math.max(36, w + textW + 2 * gap - 70); }
    // the whole notch width that spaces ring, content `w` wide and time evenly
    function widthAround(w) { return 2 * edge + 20 + 2 * gap + w + textW; }
    // how far the middle content moves so both gaps are equal
    readonly property real shift: 10 - textW / 2

    GlyphPath {
        x: chip.ringCx - width / 2
        y: chip.ringCy - height / 2
        iconH: 9; vbX: 255; vbY: -1642; vbW: 1172; vbH: 1839
        col: "#ffffff"
        opacity: chip.dim
        d: "M418 197H1264C1365 197 1427 140 1427 33V13C1427 -228 1172 -484 1032 -623C964 -691 969 -761 1032 -824C1172 -962 1427 -1217 1427 -1460V-1477C1427 -1584 1365 -1642 1264 -1642H418C317 -1642 255 -1584 255 -1477V-1460C255 -1217 511 -962 650 -824C714 -761 719 -691 650 -623C511 -484 255 -228 255 13V33C255 140 317 197 418 197ZM495 61C452 61 442 11 471 -16L790 -320C802 -331 807 -336 807 -352V-795C807 -841 798 -864 764 -893C697 -950 603 -1032 541 -1097C515 -1123 529 -1155 560 -1155H1122C1153 -1155 1167 -1123 1141 -1097C1080 -1032 986 -950 918 -893C884 -864 876 -841 876 -795V-352C876 -336 880 -331 892 -320L1211 -16C1240 11 1230 61 1187 61Z"
    }
    MouseArea {
        x: chip.ringCx - 15; width: 30
        y: chip.ringCy - 15
        height: 30
        enabled: chip.clickable
        cursorShape: chip.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: chip.ringClicked()
    }
    Shape {
        x: chip.ringCx - 10; y: chip.ringCy - 10; width: 20; height: 20
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Qt.rgba(1, 1, 1, 0.2); strokeWidth: 2; fillColor: "transparent"
            PathAngleArc { centerX: 10; centerY: 10; radiusX: 9; radiusY: 9; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: chip.accent; strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: 10; centerY: 10; radiusX: 9; radiusY: 9; startAngle: -90; sweepAngle: 360 * (1 - TimerState.progress) }
        }
        opacity: chip.dim
    }
    Text {
        id: time
        anchors.right: parent.right; anchors.rightMargin: chip.edge + chip.timeInset
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Theme.islandClockNudgeY
        transform: Translate { y: chip.axisT * (chip.ringCy - (time.y + time.baselineOffset + chip.inkMid)) }
        text: TimerState.leftText
        color: TimerState.ringing ? "#d9483f" : "#ffffff"
        opacity: chip.dim
        font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
}
