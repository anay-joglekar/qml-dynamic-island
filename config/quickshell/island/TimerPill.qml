import QtQuick
import "root:/theme"

// A pill button of the timer panel: the soft white fill of the task panel's buttons, a soft red when picked.
Rectangle {
    id: pill
    property string label: ""
    property bool selected: false          // the mode Tab has picked: the task panel's soft red
    signal clicked()
    height: 22; radius: 11
    color: selected ? Qt.rgba(0.85, 0.28, 0.25, 0.4) : Qt.rgba(1, 1, 1, pma.pressed ? 0.24 : (pma.containsMouse ? 0.18 : 0.12))
    Behavior on color { ColorAnimation { duration: 100 } }
    Text {
        anchors.centerIn: parent
        text: pill.label
        color: "#ffffff"
        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
    }
    MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
}
