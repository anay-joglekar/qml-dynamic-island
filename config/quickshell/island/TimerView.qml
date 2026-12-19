import QtQuick
import QtQuick.Shapes
import "root:/theme"

// "timer" mode content (Super+Shift+C). White with red accents. The top row: the timer icon, then the buttons
// (Pomodoro and the 25 / 5 / 15 minute presets, or Pause and Cancel while it runs), then the time in
// large digits. Under it, idle: a ruler dial for the minutes, the candles thick and close together, the one
// under the caret red and tallest, its two neighbours between it and the rest, as on the alarm dial (drag or scroll it with the mouse; Left / Right with the keys, faster the
// longer they are held, Shift for five times as many, Up / Down for 10); running: a progress bar.
// Enter starts. The keys are in shell.qml's scrim handler; the state is TimerState.
Item {
    id: root

    readonly property color accent: "#d9483f"
    readonly property real mx: Theme.notchFlare + 14
    readonly property bool idle: TimerState.phase === "idle"
    readonly property bool ringing: TimerState.ringing
    readonly property real rowY: 24                              // the top row's centre line

    // ── top row ────────────────────────────────────────────────────────────────────────────
    GlyphPath {
        id: icon
        x: root.mx - 2; y: root.rowY - height / 2
        iconH: 17; vbX: 179; vbY: -1742; vbW: 2040; vbH: 2040
        col: "#ffffff"
        d: "M1199 298C1762 298 2219 -159 2219 -722C2219 -1285 1762 -1742 1200 -1742C1147 -1742 1121 -1710 1121 -1658V-1340C1121 -1297 1151 -1262 1194 -1262C1238 -1262 1268 -1297 1268 -1340V-1568C1681 -1537 2049 -1192 2049 -722C2049 -252 1669 128 1199 128C729 128 349 -252 349 -721C349 -935 427 -1126 553 -1273C583 -1311 583 -1362 550 -1397C517 -1432 461 -1429 425 -1385C272 -1206 179 -975 179 -722C179 -159 636 298 1199 298ZM1199 -561C1289 -561 1361 -633 1361 -722C1361 -777 1334 -824 1292 -854L791 -1208C742 -1243 691 -1192 725 -1141L1058 -643C1090 -594 1140 -561 1199 -561Z"
    }
    // idle: Pomodoro and the presets
    Row {
        visible: opacity > 0.01
        opacity: root.idle ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        x: icon.x + icon.width + 12; y: root.rowY - 11
        spacing: 6
        TimerPill { width: 76; label: "Pomodoro"; selected: TimerState.sel === 1; onClicked: { TimerState.startPomodoro(); TimerState.tuck(); } }
        TimerPill { width: 38; label: "25m"; selected: TimerState.sel === 2; onClicked: TimerState.selectMode(2) }
        TimerPill { width: 34; label: "5m";  selected: TimerState.sel === 3; onClicked: TimerState.selectMode(3) }
        TimerPill { width: 38; label: "15m"; selected: TimerState.sel === 4; onClicked: TimerState.selectMode(4) }
    }
    // running: Pause / Resume, Reset (start again from what it started with) and Cancel
    Row {
        visible: opacity > 0.01
        opacity: (root.idle || root.ringing) ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 160 } }
        x: icon.x + icon.width + 12; y: root.rowY - 11
        spacing: 6
        TimerPill { width: 64; label: TimerState.phase === "paused" ? "Resume" : "Pause"; selected: TimerState.runSel === 1; onClicked: TimerState.toggleRun() }
        TimerPill { width: 52; label: "Reset"; selected: TimerState.runSel === 2; onClicked: TimerState.reset() }
        Item {
            width: 58; height: 22
            TimerPill { anchors.fill: parent; visible: !TimerState.cancelAsk; label: "Cancel"; selected: TimerState.runSel === 3; onClicked: TimerState.askCancel() }
            ConfirmButtons {                                    // asked: the tick and cross where Cancel was
                anchors.centerIn: parent
                visible: TimerState.cancelAsk
                onAccepted: TimerState.cancel()
                onRejected: TimerState.cancelAsk = false
            }
        }
    }
    // ringing: Stop, +1m (silence it and run another minute) and Reset (the same time again)
    Row {
        visible: opacity > 0.01
        opacity: root.ringing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        x: icon.x + icon.width + 12; y: root.rowY - 11
        spacing: 6
        TimerPill { width: 52; label: "Stop"; selected: TimerState.runSel === 1; onClicked: TimerState.stop() }
        TimerPill { width: 44; label: "+1m"; selected: TimerState.runSel === 2; onClicked: TimerState.snooze() }
        TimerPill { width: 52; label: "Reset"; selected: TimerState.runSel === 3; onClicked: TimerState.restart() }
    }
    Text {
        anchors.right: parent.right; anchors.rightMargin: root.mx
        y: root.rowY - height / 2
        text: root.idle ? TimerState.setText : TimerState.leftText
        color: root.ringing ? root.accent : "#ffffff"
        opacity: TimerState.phase === "paused" ? 0.5 : 1
        Behavior on opacity { NumberAnimation { duration: 150 } }
        font.family: Theme.fontFamily; font.pixelSize: 26; font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    // the Pomodoro step, under the time
    Text {
        visible: (TimerState.pomo || root.ringing) && !root.idle
        anchors.right: parent.right; anchors.rightMargin: root.mx
        y: 40
        text: root.ringing ? TimerState.ringLabel : TimerState.label
        color: (TimerState.pomoFocus && !root.ringing) ? root.accent : "#ffffff"
        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
    }

    // ── idle: the dial ─────────────────────────────────────────────────────────────────────
    Item {
        id: dial
        visible: opacity > 0.01
        opacity: root.idle ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        x: root.mx - 6; y: 46
        width: parent.width - 2 * (root.mx - 6); height: 52
        clip: true

        // px per step, a whole number: candles 3 px wide, 4 px apart. The row is moved as one piece by a
        // whole number of pixels and each candle sits on the pixel grid, so every gap is identical on any
        // screen (a fractional pitch alternates 6 and 7 px gaps at 1x).
        readonly property real pitch: 7
        readonly property int center: Math.round(width / 2)
        readonly property int offset: Math.round(-shown * pitch)
        readonly property int half: visible ? Math.ceil(width / 2 / pitch) + 2 : 0      // 0 while hidden: nothing here follows the panel's width unless the dial is shown
        readonly property real tickY: 34                      // the ticks' centre line, below the labels
        property real dragVal: 0
        property real shown: dragMa.pressed ? dragVal : TimerState.pos     // on the unrolled loop: a step is one, the spacer is TimerState.gap
        Behavior on shown { enabled: !dragMa.pressed; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        readonly property int base: Math.round(shown) - half

        Repeater {
            model: dial.half > 0 ? dial.half * 2 + 1 : 0
            Item {
                id: tk
                required property int index
                readonly property int m: dial.base + index
                readonly property real dist: Math.abs(m - dial.shown)
                // The candle under the caret turns red and stands tallest, the
                // ones beside it take a share of the growth, which passes on as the dial moves. g, the alarm dial's own
                // falloff: 1 at the caret, about 0.63 one candle away, 0.16 two away.
                // m is a position on the unrolled loop; slot k says which candle it is, or that it is the spacer
                readonly property int k: TimerState.slot(m)
                readonly property bool spacer: k >= TimerState.maxIdx
                readonly property int ci: k + 1                       // the step, when it is a candle
                readonly property real minVal: TimerState.secOf(ci) / 60
                // taller candles and labels: whole minutes up to 5, then every five minutes
                readonly property bool major: !spacer && (ci <= 20 ? ci % 4 === 0 : minVal % 5 === 0)
                readonly property bool half: !spacer && ci <= 20 && ci % 2 === 0 && !major     // the half-minute candles, a touch taller
                readonly property real g: Math.exp(-dist * dist / 2.2)
                readonly property real fade: Math.max(0.1, 1 - dist / (dial.half * 0.95))   // the candles go on past both ends, so the dial fills the notch on both sides of the caret
                x: dial.center + m * dial.pitch + dial.offset + 0.5
                width: 0; height: dial.height

                Rectangle {
                    id: bar
                    x: -width / 2
                    width: 3 + 1.2 * tk.g; radius: width / 2
                    height: tk.spacer ? 4 + 2 * tk.g : (tk.major ? 21 : tk.half ? 19 : 17) + 12 * tk.g     // the spacer: small dots in the candles' row
                    y: dial.tickY - height / 2
                    // red only for the candle at the caret, the rest plain white
                    color: tk.dist < 0.5 ? root.accent : "#ffffff"
                    opacity: tk.spacer ? Math.max(tk.g, tk.fade * 0.55) : Math.max(tk.g, tk.fade * 0.8)
                }
                Text {
                    visible: tk.major
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 0
                    text: tk.minVal
                    readonly property bool close: tk.dist < (tk.ci <= 20 ? 1.9 : 2.5)      // the label nearest the pointer is bold (labels are 4 steps apart up to 5 minutes, then 5)
                    color: "#ffffff"
                    opacity: close ? 1 : tk.fade * 0.8
                    font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: close ? Font.DemiBold : Font.Medium
                }
            }
        }

        MouseArea {
            id: dragMa
            anchors.fill: parent
            cursorShape: Qt.SizeHorCursor
            property real startX: 0
            property real startVal: 0
            onPressed: (m) => { startX = m.x; startVal = TimerState.pos; dial.dragVal = startVal; }
            onPositionChanged: (m) => {
                if (!pressed) return;
                dial.dragVal = startVal - (m.x - startX) / dial.pitch;
                TimerState.setPos(dial.dragVal);
            }
            onWheel: (w) => {
                var step = (w.modifiers & Qt.ShiftModifier) ? 5 : 1;
                var d = (w.angleDelta.y !== 0 ? w.angleDelta.y : w.angleDelta.x);
                TimerState.adjust(d > 0 ? step : -step);
            }
        }
    }
    // the caret under the dial: a rounded red triangle
    Item {
        id: caret
        visible: root.idle
        x: parent.width / 2 - 8; y: dial.y + dial.tickY + 17
        width: 16; height: 12
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: root.accent; strokeColor: root.accent; strokeWidth: 2.4
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: "M8 3 L13.2 10 L2.8 10 Z" }
            }
        }
    }

    // ── running or paused: the progress bar between the time adjusters (-1m / +1m; Left / Right do the same) ──
    Item {
        visible: opacity > 0.01
        opacity: (root.idle || root.ringing) ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 160 } }
        x: root.mx; y: 62
        width: parent.width - 2 * root.mx; height: 22
        TimerPill { id: minusPill; x: 0; width: 44; label: "\u22121m"; selected: TimerState.runSel === 4; onClicked: TimerState.addSeconds(-60) }
        TimerPill { id: plusPill; x: parent.width - width; width: 44; label: "+1m"; selected: TimerState.runSel === 5; onClicked: TimerState.addSeconds(60) }
        Rectangle {
            x: minusPill.width + 12; width: parent.width - 2 * (minusPill.width + 12)
            anchors.verticalCenter: parent.verticalCenter
            height: 6; radius: 3
            color: Qt.rgba(1, 1, 1, 0.16)
            Rectangle {
                width: Math.max(parent.height, parent.width * TimerState.progress)
                height: parent.height; radius: parent.radius
                color: root.accent
                opacity: TimerState.phase === "paused" ? 0.55 : 1
                Behavior on width { NumberAnimation { duration: 250 } }
            }
        }
    }

    // ringing: a full red bar that breathes where the progress bar was
    Rectangle {
        visible: opacity > 0.01
        opacity: root.ringing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        x: root.mx; y: 62 + 8
        width: parent.width - 2 * root.mx; height: 6; radius: 3
        color: root.accent
        SequentialAnimation on scale {
            running: root.ringing; loops: Animation.Infinite
            NumberAnimation { to: 0.985; duration: 500; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutSine }
        }
    }
}
