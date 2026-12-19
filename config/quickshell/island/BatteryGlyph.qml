import QtQuick
import QtQuick.Shapes
import "root:/theme"

// Notch battery drawn from path data in a 24 x 24 box, following the iOS reference SVG (2026-11-21):
// thin outlined body, terminal nub, rounded juice with a gap to the border. One colour for every
// state (theme foreground, or plainColor when plain); charging / paused / critical differ by shape.
Item {
    id: root
    property real level: 0.8
    property bool charging: false
    property bool full: false
    property bool paused: false
    property bool plain: false
    property color plainColor: "white"
    property int  size: 20
    implicitWidth: size
    implicitHeight: size

    property color tint: plain ? plainColor : Theme.fg0
    Behavior on tint { ColorAnimation { duration: 240 } }
    property real lv: full ? 1 : Math.max(0.05, Math.min(1, level))
    Behavior on lv { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

    readonly property string ringPath: "M4.64,17.26H16.86C18.19,17.26 19.30,17.13 20.10,16.34C20.89,15.55 21.01,14.44 21.01,13.12V10.88C21.01,9.56 20.89,8.45 20.10,7.66C19.30,6.87 18.19,6.74 16.86,6.74H4.63C3.32,6.74 2.20,6.87 1.41,7.66C0.62,8.45 0.50,9.56 0.50,10.86V13.12C0.50,14.44 0.62,15.55 1.41,16.34C2.20,17.13 3.32,17.26 4.64,17.26Z M4.43,16.01C3.63,16.01 2.79,15.90 2.32,15.43C1.85,14.96 1.75,14.13 1.75,13.32V10.69C1.75,9.87 1.85,9.04 2.32,8.57C2.79,8.10 3.64,7.99 4.46,7.99H17.07C17.87,7.99 18.71,8.10 19.18,8.57C19.65,9.04 19.75,9.87 19.75,10.67V13.32C19.75,14.13 19.65,14.96 19.18,15.43C18.71,15.90 17.87,16.01 17.07,16.01Z"
    readonly property string nubPath: "M22.06,14.01C22.68,13.97 23.50,13.18 23.50,12.00C23.50,10.82 22.68,10.03 22.06,9.99Z"

    // juice: rounded rectangle with the reference's squircle corners, same shape at every level; in the
    // charging / paused looks its track stops short of the bolt / shield
    readonly property real fx0: 2.66
    readonly property real fy0: 8.90
    readonly property real fy1: 15.10
    readonly property real trackEnd: chg ? 14.0 : hold ? 12.9 : 18.85
    function juicePath(lv) {
        const x0 = fx0, y0 = fy0, y1 = fy1, w = Math.max(1.0, lv * (trackEnd - fx0)), x1 = x0 + w;
        const r = Math.min(1.37, w / 2, (y1 - y0) / 2), k = r / 1.37;
        const U = [[0.536, 0, 0.847, 0.078, 1.065, 0.295], [1.282, 0.513, 1.368, 0.824, 1.368, 1.36]];
        function corner(ax, ay, ux, uy, vx, vy) {
            let s = "";
            for (const seg of U) {
                s += " C";
                for (let i = 0; i < 6; i += 2)
                    s += (ax + (ux * seg[i] + vx * seg[i + 1]) * k).toFixed(2) + "," + (ay + (uy * seg[i] + vy * seg[i + 1]) * k).toFixed(2) + " ";
            }
            return s;
        }
        return "M" + (x0 + r) + "," + y0 + " H" + (x1 - r) + corner(x1 - r, y0, 1, 0, 0, 1)
             + " V" + (y1 - r) + corner(x1, y1 - r, 0, 1, -1, 0)
             + " H" + (x0 + r) + corner(x0 + r, y1, -1, 0, 0, -1)
             + " V" + (y0 + r) + corner(x0, y0 + r, 0, -1, 1, 0) + " Z";
    }

    readonly property bool chg: charging && !full && !paused
    readonly property bool hold: paused && !full
    readonly property bool crit: !chg && !hold && !full && level <= 0.05

    readonly property string chgRingPath: "M4.43,16.01C3.63,16.01 2.79,15.90 2.32,15.43C1.85,14.96 1.75,14.13 1.75,13.32V10.69C1.75,9.87 1.85,9.04 2.32,8.57C2.79,8.10 3.64,7.99 4.46,7.99H16.45L17.45,6.74H4.63C3.32,6.74 2.20,6.87 1.41,7.66C0.62,8.45 0.50,9.56 0.50,10.86V13.12C0.50,14.44 0.62,15.55 1.41,16.34C2.20,17.13 3.32,17.26 4.64,17.26H14.83L15.83,16.01Z"
    readonly property string boltPath: "M17.68,17l0.7-4H15l4.8-6h0.53l-0.7,4H23l-4.8,6H17.68Z"

    readonly property string holdRingPath: "M4.43,16.01C3.63,16.01 2.79,15.90 2.32,15.43C1.85,14.96 1.75,14.13 1.75,13.32V10.69C1.75,9.87 1.85,9.04 2.32,8.57C2.79,8.10 3.64,7.99 4.46,7.99H12.2L14.61,6.74H4.63C3.32,6.74 2.20,6.87 1.41,7.66C0.62,8.45 0.50,9.56 0.50,10.86V13.12C0.50,14.44 0.62,15.55 1.41,16.34C2.20,17.13 3.32,17.26 4.64,17.26H15.39Q15.05,17.04 14.73,16.72Q14.41,16.40 14.13,16.01Z"
    readonly property string holdShieldPath: "M18.5,17q-2-0.73-3.25-2.95T14,9q1.03-0.13 2.13-0.63T18.5,7q1.28,0.88 2.38,1.38T23,9q0,2.82-1.25,5.05T18.5,17Z M18.5,14.78q0.88-0.58 1.5-1.7t0.88-2.55q-0.57-0.2-1.16-0.49T18.5,9.38v5.4Z"

    readonly property string critRingPath: "M4.43,16.01H18q0,0.36 0.13,0.68T18.49,17.26H4.64C3.32,17.26 2.20,17.13 1.41,16.34C0.62,15.55 0.50,14.44 0.50,13.12V10.86C0.50,9.56 0.62,8.45 1.41,7.66C2.20,6.87 3.32,6.74 4.63,6.74H18V7.99H4.46C3.64,7.99 2.79,8.10 2.32,8.57C1.85,9.04 1.75,9.87 1.75,10.69V13.32C1.75,14.13 1.85,14.96 2.32,15.43C2.79,15.90 3.63,16.01 4.43,16.01Z"
    readonly property string critMarkPath: "M20,13V7h2v6H20Z M20.29,16.21Q20,15.93 20,15.5t0.29-0.71T21,14.5q0.43,0 0.71,0.29T22,15.5t-0.29,0.71T21,16.5t-0.71-0.29Z"

    // nudge the drawing onto the device-pixel grid so the thin border never straddles two pixel rows;
    // reading every ancestor's x / y / scale registers them as dependencies, so it re-snaps when the
    // notch layout or the carousel moves the icon
    readonly property point snap: {
        for (let it = root; it; it = it.parent) { void it.x; void it.y; void it.scale; }
        const p = root.mapToItem(null, 0, 0), d = Screen.devicePixelRatio || 1;
        return Qt.point(Math.round(p.x * d) / d - p.x, Math.round(p.y * d) / d - p.y);
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        transform: [ Scale { xScale: root.size / 24; yScale: root.size / 24 },
                     Translate { x: root.snap.x; y: root.snap.y } ]
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: root.tint
            PathSvg { path: root.juicePath(root.lv) } }
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: root.tint; fillRule: ShapePath.OddEvenFill
            PathSvg { path: root.chg ? root.chgRingPath : root.hold ? root.holdRingPath : root.crit ? root.critRingPath : root.ringPath } }
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: root.tint
            PathSvg { path: (root.chg || root.hold || root.crit) ? "" : root.nubPath } }
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: root.tint
            PathSvg { path: root.chg ? root.boltPath : "" } }
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: root.tint; fillRule: ShapePath.OddEvenFill
            PathSvg { path: root.hold ? root.holdShieldPath : "" } }
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: root.tint
            PathSvg { path: root.crit ? root.critMarkPath : "" } }
    }
}
