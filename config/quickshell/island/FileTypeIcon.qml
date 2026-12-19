import QtQuick
import "root:/theme"

// the author's file icon: a folder with a badge in its top right corner, the file type written on the badge.
Item {
    id: root
    property string label: "FILE"       // up to 4 letters
    property color col: "#f5f5f7"
    property real iconW: 40
    readonly property real k: iconW / 2700      // the SVG viewBox is 255 -1749 2700 1936
    width: iconW; height: 1936 * k

    GlyphPath {
        iconH: root.height
        vbX: 255; vbY: -1749; vbW: 2700; vbH: 1936
        col: root.col
        d: "M1782 -536H2641C2850 -536 2955 -640 2955 -846V-1439C2955 -1646 2850 -1749 2641 -1749H1782C1573 -1749 1469 -1646 1469 -1439V-846C1469 -640 1573 -536 1782 -536ZM569 187H2242C2421 187 2526 63 2526 -143V-400H1782C1498 -400 1331 -564 1331 -846V-1091H440V-1147C440 -1208 483 -1247 558 -1247H1331V-1460H1252C1184 -1460 1143 -1476 1093 -1519L1032 -1569C966 -1625 915 -1643 816 -1643H531C356 -1643 255 -1543 255 -1342V-123C255 84 360 187 569 187Z"
    }
    // on the badge (x 1469..2955, y -1749..-536), cut out in the panel's black
    Text {
        x: (1469 - 255) * root.k
        width: 1486 * root.k
        height: 1213 * root.k
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: root.label
        color: "#000000"
        font.family: Theme.fontFamily
        font.weight: Font.ExtraBold
        font.pixelSize: Math.round(root.iconW * (root.label.length <= 2 ? 0.24 : root.label.length === 3 ? 0.2 : 0.163))
    }
}
