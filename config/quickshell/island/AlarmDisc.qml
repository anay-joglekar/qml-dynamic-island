import QtQuick
import "root:/theme"

// A round button beside the alarm dial (island/AlarmView.qml): soft white, a soft red when picked with Tab.
Rectangle {
    id: disc
    property string path: ""
    property bool lit: false
    property int glyph: 16
    signal tapped()
    width: 34; height: 34; radius: 17
    color: lit ? Qt.rgba(0.85, 0.28, 0.25, 0.4) : Qt.rgba(1, 1, 1, dma.pressed ? 0.2 : dma.containsMouse ? 0.15 : 0.08)
    Behavior on color { ColorAnimation { duration: 110 } }
    scale: dma.pressed ? 0.9 : lit ? 1.08 : 1
    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
    MaterialIcon { visible: disc.path !== ""; anchors.centerIn: parent; path: disc.path; size: disc.glyph; color: "#ffffff" }
    MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: disc.tapped() }
}
