import QtQuick
import QtQuick.Shapes

// Rounds the corners of whatever sits under it by painting the four corner pieces outside a
// rounded rectangle in the surface's own colour (the notch's black). A vector shape drawn at the
// screen's own resolution, so the edge is as smooth as the notch's. Used for the album-art
// thumbnails instead of a mask layer, which renders at 1x and leaves stair-stepped corners and a
// soft picture on a scaled display. Only valid over the notch's flat black.
Shape {
    id: root
    property real radius: 12
    property color cut: "#000000"

    antialiasing: true
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: root.cut
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        PathSvg {
            readonly property real w: root.width
            readonly property real h: root.height
            readonly property real r: Math.min(root.radius, w / 2, h / 2)
            path: "M-1 -1 H" + (w + 1) + " V" + (h + 1) + " H-1 Z "
                + "M" + r + " 0 H" + (w - r) + " A" + r + " " + r + " 0 0 1 " + w + " " + r
                + " V" + (h - r) + " A" + r + " " + r + " 0 0 1 " + (w - r) + " " + h
                + " H" + r + " A" + r + " " + r + " 0 0 1 0 " + (h - r)
                + " V" + r + " A" + r + " " + r + " 0 0 1 " + r + " 0 Z"
        }
    }
}
