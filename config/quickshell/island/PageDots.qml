import QtQuick
import "root:/theme"

// The carousel's page dots at the top edge of the panel, drawn like the media player's source dots (island/MediaPanel.qml):
// one 4 px dot per page, the current one a 12 px white pill. Used by the calendar panel (calendar, tasks) and the timer
// panel (timer, alarms); a click on a dot asks for that page.
Row {
    id: root
    property int page: 0
    signal picked(int page)
    spacing: 4
    Repeater {
        model: 2
        Item {
            id: dot
            required property int index
            readonly property bool cur: index === root.page
            height: 4; width: cur ? 12 : 4
            Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.fill: parent; radius: 2
                color: dot.cur ? "#ffffff" : Theme.fg1
                opacity: dot.cur ? 1 : 0.55
                Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            }
            MouseArea {
                anchors.fill: parent; anchors.margins: -5
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(dot.index)
            }
        }
    }
}
