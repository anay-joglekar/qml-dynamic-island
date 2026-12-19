import QtQuick
import QtQuick.Shapes
import "root:/theme"

// The four black caps that make the screen read as physically rounded (see ScreenCorners.qml,
// which puts them on the desktop; lock/Lock.qml puts the same ones on the lock surface, since
// the desktop's overlay window is hidden while the session is locked). Fill the area to round;
// click-through by being plain visuals.
Item {
    id: root
    readonly property int r: Theme.screenCornerRadius

    // purely visual: the full-size item itself must never catch the pointer, or on the lock
    // surface it sits over everything and the notch's hover handler stops firing
    containmentMask: QtObject { function contains(point: point): bool { return false; } }

    // One corner cap: an r×r block, black everywhere except a quarter-disc (radius r, centred on
    // the block's diagonally-opposite corner) left transparent. Rendered with Shape/PathSvg +
    // CurveRenderer, the same combination the notch uses, so the curve is analytically smooth.
    component Corner: Shape {
        id: cv
        required property string at   // "tl" | "tr" | "bl" | "br"
        readonly property int rr: root.r
        width: rr; height: rr
        preferredRendererType: Shape.CurveRenderer

        readonly property string d: {
            const r = cv.rr;
            switch (cv.at) {
            case "tl": return `M0,0 L${r},0 A${r},${r} 0 0 0 0,${r} L0,0 Z`;
            case "tr": return `M${r},0 L0,0 A${r},${r} 0 0 1 ${r},${r} L${r},0 Z`;
            case "bl": return `M0,${r} L0,0 A${r},${r} 0 0 0 ${r},${r} L0,${r} Z`;
            default:   return `M${r},${r} L${r},0 A${r},${r} 0 0 1 0,${r} L${r},${r} Z`;   // "br"
            }
        }
        ShapePath {
            strokeWidth: 0
            fillColor: "#000000"
            PathSvg { path: cv.d }
        }
    }

    Corner { at: "tl"; anchors.top: parent.top;    anchors.left:  parent.left  }
    Corner { at: "tr"; anchors.top: parent.top;    anchors.right: parent.right }
    Corner { at: "bl"; anchors.bottom: parent.bottom; anchors.left:  parent.left  }
    Corner { at: "br"; anchors.bottom: parent.bottom; anchors.right: parent.right }
}
