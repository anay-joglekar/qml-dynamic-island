import QtQuick
import QtQuick.Shapes
import "root:/theme"
import "WsIconPaths.js" as WsIconPaths

// Renders a Nerd-Font glyph as a real vector path instead of a Text item.
// Font-metric centering (x = (boxWidth - advanceWidth) / 2) assumes a
// glyph's advance width matches its visual ink — it usually doesn't, which
// is why Text-based icons never quite sit in the middle of their pill.
// This centers on the glyph's actual ink bounding box instead.
Item {
    id: root

    property int codepoint: 0
    property int size: 16
    property color color: "white"
    // Fraction of the size×size box the glyph's ink should fill — box (and
    // therefore external layout/centering math keyed on `size`) stays put;
    // this only pads the rendered path inside it.
    property real fillRatio: 1.0

    readonly property var _data: WsIconPaths.lookup(codepoint)
    readonly property real _bx0: _data ? _data.x0 : 0
    readonly property real _by0: _data ? _data.y0 : 0
    readonly property real _bw:  _data ? Math.max(1, _data.x1 - _data.x0) : 1000
    readonly property real _bh:  _data ? Math.max(1, _data.y1 - _data.y0) : 1000
    readonly property real _fit: Math.min(size / _bw, size / _bh) * fillRatio

    implicitWidth: size
    implicitHeight: size
    visible: _data !== null

    Shape {
        id: shape
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.color
            strokeColor: "transparent"
            PathSvg { path: root._data ? root._data.path : "" }
            Behavior on fillColor { ColorAnimation { duration: Theme.animFast } }
        }

        transform: [
            Translate { x: -root._bx0; y: -root._by0 },
            Scale { xScale: root._fit; yScale: root._fit },
            Translate {
                x: (root.size - root._bw * root._fit) / 2
                y: (root.size - root._bh * root._fit) / 2
            }
        ]
    }
}
