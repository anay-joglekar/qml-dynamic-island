import QtQuick
import "root:/theme"

// The tick and cross that confirm or cancel a removal (the notification panel's glyphs).
Row {
    id: root
    signal accepted()
    signal rejected()
    spacing: 3

    Repeater {
        model: [0xF058, 0xF057]          // tick, cross
        Rectangle {
            id: btn
            required property int modelData
            width: 18; height: 18; radius: 4
            color: hover.containsMouse ? Theme.bg3 : "transparent"
            Text { anchors.centerIn: parent; text: Theme.glyph(btn.modelData); color: Theme.fg1; font.family: Theme.iconFont; font.pixelSize: 15 }
            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: btn.modelData === 0xF058 ? root.accepted() : root.rejected()
            }
        }
    }
}
