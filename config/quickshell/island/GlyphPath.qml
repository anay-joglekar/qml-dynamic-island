import QtQuick
import QtQuick.Shapes
import "root:/theme"

// A filled glyph from an SVG path (the media player's play and pause shapes). `vb*` is the SVG
// viewBox, so the item is exactly the glyph's bounding box, scaled to `iconH` tall.
Item {
    id: ic
    property string d: ""
    property real vbX: 0
    property real vbY: 0
    property real vbW: 1
    property real vbH: 1
    property real iconH: 18
    property color col: Theme.prompt
    readonly property real k: iconH / vbH
    width: vbW * k; height: iconH
    Shape {
        x: -ic.vbX * ic.k; y: -ic.vbY * ic.k
        transformOrigin: Item.TopLeft
        scale: ic.k
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath { fillColor: ic.col; strokeWidth: -1; PathSvg { path: ic.d } }
    }
}
