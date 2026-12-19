import QtQuick
import "root:/theme"

// An icon-only button of the add-task form (due date, repeat, subtask of): the drawn icon, dim while unset, white once set; the
// focused one (Tab) has a soft disc behind it. `setD` is an alternative path for the set state (the date icon changes to a checked
// one).
Item {
    id: b
    property string d: ""
    property string setD: ""
    property real vbX: 0
    property real vbY: 0
    property real vbW: 1
    property real vbH: 1
    property real iconH: 14
    property bool set: false
    property bool focused: false
    signal tapped()
    width: TasksState.rowH; height: TasksState.rowH
    GlyphPath {
        anchors.centerIn: parent
        iconH: b.iconH; vbX: b.vbX; vbY: b.vbY; vbW: b.vbW; vbH: b.vbH
        col: b.set || b.focused || ma.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.55)
        Behavior on col { ColorAnimation { duration: 100 } }
        d: b.set && b.setD !== "" ? b.setD : b.d
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.tapped() }
}
