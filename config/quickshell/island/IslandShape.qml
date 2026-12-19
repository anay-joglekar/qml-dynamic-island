import QtQuick
import QtQuick.Shapes
import "root:/theme"

// The island's parametric silhouette (notch <-> panel), extracted
// from Island.qml so other windows can render the exact same shape instead
// of approximating it with a plain rounded rectangle — currently
// lock/LockNotch.qml (the lock-screen notch). See Island.qml's own copy of
// this for the corner-by-corner math explanation; this is that same
// formula, parametrised the same way (expandT), plus an optional
// absorbT (default 0, a no-op) — the same bezel-drain term Island.qml's own
// copy uses for fullscreen/hide, added here for lock/LockNotch.qml's
// per-monitor focus hand-off (2026-10-04): when a lock surface stops being
// the focused one, its notch drains into the bezel the exact same way.
Shape {
    id: root
    property real w: 0
    property real h: 0
    property real expandT: 0    // 0 collapsed, 1 expanded panel
    property real absorbT: 0    // 0 present, 1 drained into the bezel
    property real panelRadius: Theme.islandPanelRadius   // bottom radius of the expanded form (the lock's small scan notch uses notchCorner)
    property color fillColor: "#000000"
    preferredRendererType: Shape.CurveRenderer

    readonly property string pathData: {
        const et = expandT, sc = 1 - absorbT;
        const a = Theme.notchFlare, b = Theme.notchCorner;
        const W = w, H = h, pr = panelRadius;
        const p2 = 2 / Theme.islandSquircleN;
        const N = 32;
        let d = "";
        for (let c = 0; c < 4; c++) {
            for (let i = 0; i <= N; i++) {
                const u = i / N;
                const s  = Math.pow(Math.sin(Math.PI * u / 2), p2);
                const co = Math.pow(Math.cos(Math.PI * u / 2), p2);
                const PA = pr * s, PB = pr * co;
                const uu = u * u, vv = (1 - u) * (1 - u);
                let nx, ny, qx, qy;
                if (c === 0)      { nx = a*u*(2-u);   ny = a*uu;     qx = a*u*(2-u);      qy = a*uu; }
                else if (c === 1) { nx = a + b*uu;    ny = H-b*vv;   qx = a + pr - PB;    qy = (H-pr)+PA; }
                else if (c === 2) { nx = (W-a)-b*vv;  ny = H-b*uu;   qx = (W-a-pr)+PA;   qy = (H-pr)+PB; }
                else              { nx = (W-a)+a*uu;  ny = a*vv;     qx = (W-a)+a*uu;    qy = a*vv; }
                const x = nx + (qx - nx) * et;
                const y = (ny + (qy - ny) * et) * sc;
                d += (c === 0 && i === 0 ? "M " : "L ") + x.toFixed(2) + "," + y.toFixed(2) + " ";
            }
        }
        return d + "Z";
    }

    ShapePath {
        strokeWidth: 0
        fillColor: root.fillColor
        PathSvg { path: root.pathData }
    }
}
