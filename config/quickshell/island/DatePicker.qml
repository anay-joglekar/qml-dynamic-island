import QtQuick
import "root:/theme"

// The due-date picker of the add-task form (TasksState.pickingDate): the task panel turns into a compact month calendar the size of the
// calendar panel (no widening): quick choices at the left (Today, Tomorrow, In a week, In a month, No date), the month at the right.
// The cursor day (TasksState.pickCursor) is a white disc, today the red one, past days are dim and cannot be picked. A click or Enter
// picks, Esc goes back, Backspace clears; arrows move a day / a week, J / L a month (shell.qml's scrim). contentH is what the panel wraps.
Item {
    id: root

    readonly property color red: "#d9483f"
    readonly property var cursor: TasksState.pickCursor
    readonly property var today: CalendarState.today
    readonly property var viewMonth: new Date(cursor.getFullYear(), cursor.getMonth(), 1)
    // changes only when the month does (viewMonth is a new object on every cursor move)
    readonly property string monthKey: viewMonth.getFullYear() + "-" + viewMonth.getMonth()
    readonly property int firstDow: viewMonth.getDay()
    readonly property int daysInMonth: new Date(viewMonth.getFullYear(), viewMonth.getMonth() + 1, 0).getDate()
    readonly property int rowCount: Math.ceil((firstDow + daysInMonth) / 7)
    readonly property var gridStart: { const f = new Date(viewMonth); f.setDate(1 - f.getDay()); return f; }
    function addDays(d, n) { const x = new Date(d); x.setDate(x.getDate() + n); return x; }
    function same(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }

    // the same geometry as the calendar panel (island/AgendaView.qml), so the panel keeps its width
    readonly property real cellW: 30
    readonly property real rowH: 22
    readonly property real rowSpacing: 3
    readonly property real gridW: cellW * 7
    readonly property real leftW: 168
    readonly property real colGap: 18
    readonly property real hInset: Theme.notchFlare + Theme.islandPanelRadius - cellW / 2
    readonly property real vInset: Theme.islandPanelRadius - rowH / 2
    readonly property real topY: Theme.islandPanelPadYTop + 3      // as the calendar: a little more room under the carousel dots
    readonly property real rightX: hInset + leftW + colGap
    // The quick choices: their left end caps are concentric with the panel's bottom-left corner (the corner's arc centre is notchFlare +
    // radius from the left and one radius above the bottom; the last pill's cap circle sits on it), the last pill ends at the grid's
    // bottom, and the first starts under the title, the others spread evenly between
    readonly property real pillX: Theme.notchFlare + Theme.islandPanelRadius - rowH / 2
    readonly property real pillW: rightX - colGap - pillX
    readonly property real pillTop: topY + 20 + 10
    readonly property real pillGap: Math.max(4, (grid.y + grid.height - pillTop - 5 * rowH) / 4)
    readonly property real contentW: 2 * hInset + leftW + colGap + gridW
    readonly property real contentH: grid.y + grid.height + vInset
    readonly property real maxH: topY + 20 + 10 + 12 + 4 + 6 * rowH + 5 * rowSpacing + vInset

    // left: the title and the quick choices
    Text {
        x: root.pillX + 12; y: root.topY + (20 - implicitHeight) / 2
        text: "Due date"
        color: Qt.rgba(1, 1, 1, 0.6)
        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
    }
    Column {
        x: root.pillX; y: root.pillTop
        spacing: root.pillGap
        Repeater {
            model: [ { t: "Today", off: 0 }, { t: "Tomorrow", off: 1 }, { t: "In a week", off: 7 }, { t: "In a month", off: 30 }, { t: "No date", off: -1 } ]
            Rectangle {
                id: q
                required property var modelData
                // the one that is the task's current due date (a red dot marks it); only one is, and none when a date from the grid is chosen
                readonly property bool cur: TasksState.addDateOff === modelData.off
                width: root.pillW; height: root.rowH; radius: root.rowH / 2
                color: Qt.rgba(1, 1, 1, cur ? 0.2 : (qma.containsMouse ? 0.14 : 0.07))
                Behavior on color { ColorAnimation { duration: 100 } }
                Text {
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    text: q.modelData.t
                    color: q.cur ? "#ffffff" : Qt.rgba(1, 1, 1, 0.75)
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                }
                Rectangle {      // the red dot: what is selected
                    visible: q.cur
                    anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter }
                    width: 6; height: 6; radius: 3; color: root.red
                }
                MouseArea {
                    id: qma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: q.modelData.off < 0 ? TasksState.pickClear() : TasksState.pickSelect(root.addDays(root.today, q.modelData.off))
                }
            }
        }
    }

    // right: the month label with its arrows, the weekday letters and the grid (as the calendar panel's)
    Item {
        id: topRow
        x: root.rightX; y: root.topY
        width: root.gridW; height: 20
        Text {
            id: monthLabel
            anchors.left: parent.left; anchors.leftMargin: (root.cellW - 10) / 2 - 1
            anchors.verticalCenter: parent.verticalCenter
            text: root.viewMonth.toLocaleDateString(Qt.locale(), "MMM yyyy").toUpperCase()
            color: "#ffffff"
            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: (root.cellW - 20) / 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            Repeater {
                model: ["prev", "next"]
                Item {
                    required property string modelData
                    width: 20; height: 20
                    Rectangle { anchors.fill: parent; radius: 10; color: Qt.rgba(1, 1, 1, am.containsMouse ? 0.14 : 0) }
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData === "prev" ? "\u2039" : "\u203a"
                        color: Qt.rgba(1, 1, 1, am.containsMouse ? 1 : 0.6)
                        font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.DemiBold
                    }
                    MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: TasksState.pickMonthStep(parent.modelData === "prev" ? -1 : 1) }
                }
            }
        }
    }
    Row {
        id: weekHead
        x: root.rightX; y: topRow.y + topRow.height + 10
        width: root.gridW; height: 12
        Repeater {
            model: ["S", "M", "T", "W", "T", "F", "S"]
            delegate: Text {
                required property string modelData
                width: root.cellW
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                color: Qt.rgba(1, 1, 1, 0.4)
                font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
            }
        }
    }
    Grid {
        id: grid
        x: root.rightX; y: weekHead.y + weekHead.height + 4
        width: root.gridW
        height: root.rowH * root.rowCount + root.rowSpacing * (root.rowCount - 1)
        columns: 7; rows: root.rowCount; rowSpacing: root.rowSpacing
        Repeater {
            model: root.rowCount * 7
            delegate: Item {
                id: cell
                required property int index
                readonly property var day: root.addDays(root.gridStart, cell.index)
                readonly property bool curMonth: day.getMonth() === root.viewMonth.getMonth()
                readonly property bool isToday: root.same(day, root.today)
                readonly property bool isCursor: root.same(day, root.cursor)
                readonly property bool past: day < root.today
                width: root.cellW; height: root.rowH

                // the calendar panel's month change (island/AgendaView.qml): a fast diagonal wave
                property real pop: 1
                property real popScale: 1
                scale: popScale
                opacity: pop
                SequentialAnimation {
                    id: popAnim
                    PauseAnimation { duration: (Math.floor(cell.index / 7) + cell.index % 7) * 16 }
                    ParallelAnimation {
                        NumberAnimation { target: cell; property: "popScale"; from: 0.35; to: 1; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                        NumberAnimation { target: cell; property: "pop"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                    }
                }
                Connections {
                    target: root
                    function onMonthKeyChanged() { if (TasksState.pickingDate) { cell.pop = 0; popAnim.restart(); } }
                }
                // a cell made by the change itself (a month with another number of weeks) joins the wave
                Component.onCompleted: if (TasksState.pickingDate) { cell.pop = 0; popAnim.restart(); }

                Rectangle {
                    anchors.centerIn: parent
                    visible: cell.isToday || cell.isCursor
                    width: 22; height: 22; radius: 11
                    color: cell.isCursor ? "#ffffff" : root.red
                    antialiasing: true
                }
                Text {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: cell.day.getDate()
                    color: cell.isCursor ? "#000000" : cell.isToday ? "#ffffff"
                         : cell.past ? Qt.rgba(1, 1, 1, 0.18) : !cell.curMonth ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.8)
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: (cell.isCursor || cell.isToday) ? Font.DemiBold : Font.Normal
                }
                MouseArea {
                    anchors.fill: parent; enabled: !cell.past
                    hoverEnabled: true; cursorShape: cell.past ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: TasksState.pickSelect(cell.day)
                }
            }
        }
    }
}
