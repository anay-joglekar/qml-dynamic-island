import QtQuick
import "root:/theme"

// The middle of the alarm dial when it stands on the plus: the Nerd Font plus (U+F067), dim until `picked` turns it white.
Item {
    id: root
    property bool picked: false
    property bool eased: true           // false: the colour changes at once
    property int px: 26                 // an ink of about 21 px
    implicitWidth: 36
    implicitHeight: 36

    // centred on the glyph's own ink, not on its text box
    TextMetrics { id: ink; font: plus.font; text: plus.text }
    Text {
        id: plus
        x: root.width / 2 - ink.tightBoundingRect.x - ink.tightBoundingRect.width / 2
        y: root.height / 2 - baselineOffset - ink.tightBoundingRect.y - ink.tightBoundingRect.height / 2
        text: Theme.glyph(0xF067)
        color: root.picked ? "#ffffff" : Qt.rgba(1, 1, 1, 0.35)
        Behavior on color { enabled: root.eased; ColorAnimation { duration: 90 } }
        font.family: Theme.iconFont; font.pixelSize: root.px
    }
}
