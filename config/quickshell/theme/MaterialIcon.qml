import QtQuick
import QtQuick.Shapes

// Renders one Material Symbols icon (fonts.google.com/icons) from its raw
// SVG path data — paste the `d="..."` value straight out of the site's
// <path>, viewBox 0 -960 960 960 assumed. Uses Shape/PathSvg, the same
// mechanism island/Island.qml already draws the notch with, so there's no
// extra font/asset dependency. `color` drives the fill — whatever fill the
// source SVG had is ignored.
Item {
    id: root
    property string path: ""
    property color color: "white"
    property int size: 20
    // extra weight: a stroke of the icon's own colour, in the 960-box path units (0 = none).
    // 40 adds about 0.75 px of thickness at an 18 px icon.
    property real strokeW: 0

    implicitWidth: size
    implicitHeight: size

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        // Material Symbols' box is x:[0,960] y:[-960,0] (top-left is 0,-960).
        // Shift y up by 960 first (into normal 0..960, top-left origin),
        // *then* scale the whole thing down to `size`.
        transform: [
            Translate { y: 960 },
            Scale { xScale: root.size / 960; yScale: root.size / 960 }
        ]
        ShapePath {
            fillColor: root.color
            strokeWidth: root.strokeW
            strokeColor: root.color
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            // Material Symbols paths are authored for SVG's default nonzero
            // winding; Qt Shape defaults to odd-even, which punches holes in
            // any icon with self-intersecting or overlapping subpaths (e.g.
            // the charging-bolt battery glyphs).
            fillRule: ShapePath.WindingFill
            PathSvg { path: root.path }
        }
    }
}
