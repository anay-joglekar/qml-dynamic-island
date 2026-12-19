import QtQuick
import "root:/theme"

// An inline token of the add-task line (the list, subtask of): a small pill with its value; the focused one is brighter. Tab selects it,
// Enter (or a click) opens its drop-down.
Rectangle {
    id: t
    property string text: ""
    property bool focused: false
    signal tapped()
    height: 20; radius: 10
    width: label.implicitWidth + 20
    color: Qt.rgba(1, 1, 1, focused ? 0.26 : (ma.containsMouse ? 0.16 : 0.1))
    Behavior on color { ColorAnimation { duration: 100 } }
    Text {
        id: label
        anchors.centerIn: parent
        width: Math.min(implicitWidth, 150); elide: Text.ElideRight
        text: t.text
        color: t.focused ? "#ffffff" : Qt.rgba(1, 1, 1, 0.75)
        font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: t.tapped() }
}
