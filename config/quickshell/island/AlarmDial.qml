import QtQuick
import "root:/theme"
import "alarms.js" as Alarms

// The alarm panel's ring (island/AlarmView.qml): a whole day in fine candles, the radial cousin of the timer's ruler.
// Noon is at the top, midnight at the bottom. The candles swell round `knob` (the time shown or being set) and, with
// `sweep`, redden from now up to it. Outside them: a white dot for now and a dot for every alarm. While one rings a wave
// runs round it. Drag or scroll it when `turnable`.
Item {
    id: dial

    readonly property color accent: "#d9483f"
    readonly property real tickR: 99                // the candles' middle
    readonly property real markR: 115
    readonly property real mid: width / 2
    width: 240; height: 240

    property real knob: -1                          // minutes of the day; -1: none
    property real now: 0
    property bool sweep: false
    property bool ringing: false
    property bool turnable: false
    property var marks: []                          // [{ min, on, sel }]
    signal picked(int index)
    signal turned(int min)
    signal wheeled(int step)

    // `at` follows the knob the short way round, so 11:55 PM to 12:05 AM is a nudge and not a lap
    property real at: 0
    Behavior on at { enabled: !grip.pressed; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    property real _goal: 0
    function _follow() { if (knob < 0) return; _goal += Alarms.apart(knob, _goal); at = _goal; }
    onKnobChanged: _follow()
    Component.onCompleted: _follow()

    // how much the candles swell, and how much the sweep shows: both ease, so leaving an alarm for the plus is no jump
    property real amt: knob >= 0 ? 1 : 0
    Behavior on amt { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    property real sw: sweep ? 1 : 0
    Behavior on sw { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

    property real wave: 0
    NumberAnimation on wave { running: dial.ringing; from: 0; to: 1440; duration: 1500; loops: Animation.Infinite }

    Repeater {
        model: 96                                   // a candle every quarter hour
        Item {
            id: tick
            required property int index
            readonly property int min: index * 15
            readonly property real dist: dial.ringing ? 99 : Math.abs(Alarms.apart(min, dial.at)) / 15
            readonly property real g: dial.amt * Math.exp(-dist * dist / 2.2)
            readonly property real lit: dial.ringing || dial.amt * dial.sw < 0.01 ? -1 : Alarms.along(min, dial.now, dial.at)
            readonly property real base: hour ? 0.26 : 0.14
            readonly property bool cur: dist < 0.5 && dial.amt > 0.01
            readonly property real surf: dial.ringing ? Math.pow(Math.max(0, Math.cos((min - dial.wave) / 1440 * 4 * Math.PI)), 6) : 0
            readonly property bool hour: index % 4 === 0
            x: dial.mid; y: dial.mid
            rotation: Alarms.angle(min)
            Rectangle {
                width: 2 + 1.2 * tick.g + 0.8 * tick.surf
                height: (tick.hour ? 9 : 5) + 10 * tick.g + 11 * tick.surf
                radius: width / 2
                x: -width / 2; y: -dial.tickR - height / 2
                color: dial.ringing || tick.cur || tick.lit >= 0 ? dial.accent : "#ffffff"
                opacity: dial.ringing ? 0.28 + 0.72 * tick.surf
                       : tick.cur ? tick.base + (1 - tick.base) * dial.amt
                       : tick.lit >= 0 ? Math.max(tick.base + (0.28 + 0.62 * tick.lit - tick.base) * dial.amt * dial.sw, tick.g)
                       : tick.base + 0.6 * tick.g
            }
        }
    }
    // the four quarters of the day
    Repeater {
        model: [{ min: 720, text: "12p" }, { min: 1080, text: "6p" }, { min: 0, text: "12a" }, { min: 360, text: "6a" }]
        Text {
            required property var modelData
            readonly property real rad: Alarms.angle(modelData.min) * Math.PI / 180
            x: dial.mid + Math.sin(rad) * 80 - width / 2
            y: dial.mid - Math.cos(rad) * 80 - height / 2
            visible: !dial.ringing
            text: modelData.text
            color: Qt.rgba(1, 1, 1, 0.28)
            font.family: Theme.fontFamily; font.pixelSize: 9; font.weight: Font.DemiBold
        }
    }

    MouseArea {
        id: grip
        anchors.fill: parent
        cursorShape: dial.turnable ? Qt.PointingHandCursor : Qt.ArrowCursor
        function _turn(m) { dial.turned(Alarms.minuteAt(m.x - dial.mid, m.y - dial.mid, 5)); }
        onPressed: (m) => {
            const r = Math.hypot(m.x - dial.mid, m.y - dial.mid);
            if (!dial.turnable || r < 78 || r > 124) { m.accepted = false; return; }
            _turn(m);
        }
        onPositionChanged: (m) => { if (pressed) _turn(m); }
        onWheel: (w) => dial.wheeled(w.angleDelta.y > 0 || w.angleDelta.x > 0 ? 1 : -1)
    }

    // now
    Rectangle {
        readonly property real rad: Alarms.angle(dial.now) * Math.PI / 180
        visible: !dial.ringing
        width: 4; height: 4; radius: 2
        x: dial.mid + Math.sin(rad) * dial.markR - 2
        y: dial.mid - Math.cos(rad) * dial.markR - 2
        color: "#ffffff"
    }
    Repeater {
        model: dial.ringing ? [] : dial.marks
        Item {
            id: mark
            required property var modelData
            required property int index
            readonly property real rad: Alarms.angle(modelData.min) * Math.PI / 180
            x: dial.mid + Math.sin(rad) * dial.markR
            y: dial.mid - Math.cos(rad) * dial.markR
            z: modelData.sel ? 2 : 1
            Rectangle {
                anchors.centerIn: parent
                width: mark.modelData.sel ? 10 : 7; height: width; radius: width / 2
                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
                color: mark.modelData.on ? dial.accent : "#000000"
                border.width: mark.modelData.sel || !mark.modelData.on ? 1.5 : 0
                border.color: mark.modelData.sel ? "#ffffff" : Qt.rgba(1, 1, 1, 0.5)
            }
            MouseArea { x: -8; y: -8; width: 16; height: 16; cursorShape: Qt.PointingHandCursor; onClicked: dial.picked(mark.index) }
        }
    }
}
