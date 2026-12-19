import QtQuick
import "root:/theme"

// One scrolling column of the day view (island/DayView.qml): event cards (an edge bar, title, time) or task rows (a ring or a dim
// check, title, list name). A list that snaps row by row when scrolled (wheel or drag), so a row is never shown half cut off.
Item {
    id: root
    property real colW: 100
    property real listH: 100
    property real rowH: 30
    property real rowGap: 6
    property real nowH: 16
    property string selKey: ""            // the selected event (keyboard or hover)
    property bool armed: false            // its delete is armed: the row shows a tick and a cross
    signal hoverSel(string key)
    signal trash()
    signal confirmed()
    signal cancelled()
    property var model: []
    property string emptyText: ""
    width: colW; height: listH

    ListView {
        id: lv
        anchors.fill: parent
        clip: true
        spacing: root.rowGap
        model: root.model
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            Arrive { id: arrive; order: row.index }
            opacity: arrive.t
            transform: Translate { y: (1 - arrive.t) * 8 }
            readonly property bool isTask: modelData.kind === "task"
            readonly property bool isNow: modelData.kind === "now"
            readonly property bool sel: modelData.key !== undefined && modelData.key === root.selKey
            readonly property bool armedRow: sel && root.armed
            // the selected event: a soft highlight behind it; hovering a row selects it
            HoverHandler {
                enabled: row.modelData.key !== undefined && !root.armed
                onHoveredChanged: if (hovered) root.hoverSel(row.modelData.key)
            }
            // an event is dim once it has ended, red while in progress, bright while still to come; the all-day ones are dimmest
            readonly property int ph: modelData.start === undefined ? 1 : (modelData.end <= CalendarState.nowMs ? -1 : modelData.start <= CalendarState.nowMs ? 0 : 1)
            width: ListView.view.width; height: isNow ? root.nowH : root.rowH
            // events: an edge bar (bright for timed, dim for all-day)
            // the selected event (Up / Down, or hover): its handle turns into a red dot, and back into a handle when not selected
            Rectangle {
                visible: !row.isTask && !row.isNow
                property real w: row.sel ? 7 : 3
                property real h: row.sel ? 7 : parent.height - 10
                x: 6.5 - w / 2; y: (parent.height - h) / 2; width: w; height: h; radius: w / 2
                color: row.sel ? "#d9483f" : row.modelData.kind === "allday" ? Qt.rgba(1, 1, 1, 0.35)
                     : row.ph < 0 ? Qt.rgba(1, 1, 1, 0.28) : row.ph === 0 ? "#d9483f" : Qt.rgba(1, 1, 1, 0.85)
                Behavior on color { ColorAnimation { duration: 160 } }
                Behavior on w { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on h { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
            // the time line: a red dot and a thin red line across, with the current time at the right
            Item {
                visible: row.isNow
                anchors.fill: parent
                Rectangle { x: 2; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 3.5; color: "#d9483f" }
                Rectangle { x: 9; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 9 - nowLabel.width - 8; height: 1.5; radius: 0.75; color: "#d9483f" }
                Text {
                    id: nowLabel
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: CalendarState.timeOf(CalendarState.nowMs)
                    color: "#d9483f"
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                }
            }
            // tasks: a ring (a click completes the task, as on the task page), or a dim check when done
            Rectangle {
                visible: row.isTask && !row.modelData.done
                x: 3; anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14; radius: 7
                color: ringMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                border.width: 1.5; border.color: ringMa.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.65)
                antialiasing: true
                Behavior on color { ColorAnimation { duration: 100 } }
                MouseArea {
                    id: ringMa
                    anchors.fill: parent; anchors.margins: -7                 // a generous target around the ring
                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: TasksState.complete(row.modelData.tid)
                }
            }
            Text {
                visible: row.isTask && row.modelData.done
                x: 2; anchors.verticalCenter: parent.verticalCenter
                text: Theme.glyph(0xF058)
                color: Qt.rgba(1, 1, 1, 0.4)
                font.family: Theme.iconFont; font.pixelSize: 14
            }
            // the trash button of the selected, editable event; a click arms the delete (as Backspace does)
            Item {
                visible: row.sel && !row.armedRow && row.modelData.canEdit === true
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                width: 22; height: 22
                MaterialIcon { anchors.centerIn: parent; path: Icons.trash; size: 15; color: tMa.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6) }
                MouseArea { id: tMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.trash() }
            }
            // armed: the tick and cross of the notification panel (Enter confirms, Esc cancels)
            Row {
                visible: row.armedRow
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 6
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Delete?"; color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold }
                Repeater {
                    model: [0xF058, 0xF057]
                    Rectangle {
                        required property int modelData
                        width: 18; height: 18; radius: 4
                        color: gMa.containsMouse ? Theme.bg3 : "transparent"
                        Text { anchors.centerIn: parent; text: Theme.glyph(parent.modelData); font.family: Theme.iconFont; font.pixelSize: 15; color: Theme.fg1 }
                        MouseArea { id: gMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: parent.modelData === 0xF058 ? root.confirmed() : root.cancelled() }
                    }
                }
            }
            Column {
                visible: !row.isNow
                x: row.isTask ? 22 : 14; anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                Text {
                    width: row.width - (row.isTask ? 24 : 16) - (row.sel ? 70 : 0); elide: Text.ElideRight
                    text: row.modelData.title
                    color: row.modelData.done || row.ph < 0 ? Qt.rgba(1, 1, 1, 0.5) : "#ffffff"
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                    font.strikeout: row.modelData.done
                }
                Text {
                    width: row.width - (row.isTask ? 24 : 16) - (row.sel ? 70 : 0); elide: Text.ElideRight
                    text: row.modelData.sub
                    color: Qt.rgba(1, 1, 1, 0.55)
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
                }
            }
        }
    }
    onSelKeyChanged: {
        for (let i = 0; i < root.model.length; i++) if (root.model[i].key === root.selKey) { lv.positionViewAtIndex(i, ListView.Contain); return; }
    }
    FadeText {
        visible: root.emptyText !== ""
        x: 8; y: 2
        text: root.emptyText
        color: Qt.rgba(1, 1, 1, 0.4)
        font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
    }
}
