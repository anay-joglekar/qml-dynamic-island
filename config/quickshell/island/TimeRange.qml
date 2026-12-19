import QtQuick
import QtQuick.Shapes
import "root:/theme"

// The time-range picker of the add-event form (CalendarState.evTimeOpen): a ruler like the timer's dial that scrolls under a fixed red
// caret, with TWO carets for the range: the active edge (start or end) is the fixed one in the middle, the other edge is a smaller caret
// riding the ruler, and the span between them is tinted. Left / Right move the active edge 15 minutes, Up / Down an hour, Tab switches
// edges, Enter or Esc returns to the form (shell.qml's scrim); the mouse wheel and a drag on the ruler move it too. The Start / End pills
// that show both times and switch the edge on a click are in the day view's header row (island/DayView.qml).
Item {
    id: root

    readonly property color red: "#d9483f"
    readonly property real pitch: 7                       // px per 15 minutes
    readonly property int edge: CalendarState.evTimeEdge
    readonly property int startM: CalendarState.evStart
    readonly property int endM: CalendarState.evEnd
    readonly property real rulerY: 0
    readonly property real rulerH: 44
    readonly property real contentH: rulerY + rulerH + 14           // the caret under the ruler
    property real dragBase: 0
    property real shown: (edge === 0 ? startM : endM) / 15
    Behavior on shown { enabled: !dragMa.pressed; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    // the ruler: ticks every 15 minutes (taller on the half hour and the hour, a label on each hour), the range tinted behind them
    Item {
        id: ruler
        y: root.rulerY; width: parent.width; height: root.rulerH
        clip: true
        readonly property int center: Math.round(width / 2)
        readonly property int half: visible ? Math.ceil(width / 2 / root.pitch) + 2 : 0      // 0 while hidden, so the ruler does not follow the panel's width when it is not shown
        readonly property int offset: Math.round(-root.shown * root.pitch)
        readonly property int base: Math.round(root.shown) - half

        Rectangle {          // the span between the two edges
            x: ruler.center + root.startM / 15 * root.pitch + ruler.offset
            width: (root.endM - root.startM) / 15 * root.pitch
            y: 0; height: parent.height; radius: 4
            color: Qt.rgba(0.85, 0.28, 0.25, 0.2)
        }
        Repeater {
            model: ruler.half > 0 ? ruler.half * 2 + 1 : 0
            Item {
                id: tk
                required property int index
                readonly property int m: ruler.base + index                 // a tick is 15 minutes: m = 0 .. 96
                readonly property bool valid: m >= 0 && m <= 96
                readonly property bool hour: m % 4 === 0
                readonly property bool halfHour: m % 2 === 0
                readonly property real dist: Math.abs(m - root.shown)
                x: ruler.center + m * root.pitch + ruler.offset; width: 0; height: ruler.height
                visible: valid
                Rectangle {
                    x: -1.5; width: 3; radius: 1.5
                    height: tk.hour ? 24 : tk.halfHour ? 18 : 13
                    y: ruler.height - 6 - height
                    color: "#ffffff"
                    opacity: Math.max(0.12, (tk.hour ? 0.9 : 0.6) - tk.dist / (ruler.half * 1.1))
                }
                Text {
                    visible: tk.hour && tk.m < 96
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 0
                    text: (Math.floor(tk.m / 4) % 12 || 12) + (tk.m / 4 === 12 ? "p" : tk.m === 0 ? "a" : "")
                    color: "#ffffff"
                    opacity: Math.max(0.2, 0.8 - tk.dist / (ruler.half * 1.2))
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
                }
            }
        }
        // the other edge: a smaller caret and a thin line riding the ruler
        Item {
            readonly property real ox: ruler.center + ((root.edge === 0 ? root.endM : root.startM) / 15) * root.pitch + ruler.offset
            visible: ox > -10 && ox < ruler.width + 10
            x: ox; width: 0; height: ruler.height
            Rectangle { x: -0.75; width: 1.5; y: 4; height: ruler.height - 10; radius: 0.75; color: Qt.rgba(0.85, 0.28, 0.25, 0.7) }
        }
        MouseArea {
            id: dragMa
            anchors.fill: parent
            cursorShape: Qt.SizeHorCursor
            property real startX: 0
            property int startVal: 0
            onPressed: (m) => { startX = m.x; startVal = root.edge === 0 ? root.startM : root.endM; root.dragBase = startVal; }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const steps = Math.round(-(m.x - startX) / root.pitch);
                CalendarState.evTimeSet(startVal + steps * 15);
            }
            onWheel: (w) => CalendarState.evTimeMove((w.angleDelta.y > 0 ? -1 : 1) * ((w.modifiers & Qt.ShiftModifier) ? 60 : 15))
        }
    }
    // the carets under the ruler: the other edge's (smaller, dimmer, at its place on the ruler) and the active one's (fixed in the middle)
    Item {
        readonly property real ox: ruler.center + ((root.edge === 0 ? root.endM : root.startM) / 15) * root.pitch + ruler.offset
        visible: ox > -10 && ox < ruler.width + 10
        x: ox - 6; y: root.rulerY + root.rulerH + 1; width: 12; height: 10
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath { fillColor: Qt.rgba(0.85, 0.28, 0.25, 0.65); strokeColor: Qt.rgba(0.85, 0.28, 0.25, 0.65); strokeWidth: 1.6; joinStyle: ShapePath.RoundJoin
                        PathSvg { path: "M6 2.5 L9.5 7.5 L2.5 7.5 Z" } }
        }
    }
    Item {
        x: ruler.center - 8; y: root.rulerY + root.rulerH + 1; width: 16; height: 12
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath { fillColor: root.red; strokeColor: root.red; strokeWidth: 2.4; joinStyle: ShapePath.RoundJoin
                        PathSvg { path: "M8 3 L13.2 10 L2.8 10 Z" } }
        }
    }
}
