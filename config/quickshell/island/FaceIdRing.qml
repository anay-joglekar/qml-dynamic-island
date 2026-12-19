import QtQuick
import "root:/theme"

// Custom face-scan animation for the island auth mode.
//   idle      — 4 open corner brackets, no face
//   scanning  — brackets dissolve into ONE streak orbiting the frame path;
//               faces 1→4 bubble-cycle inside (streak + cycle on independent
//               timers, so they drift against each other)
//   success   — the streak closes the full squircle (green); smiley → checkmark
//   fail      — streak reverts to the 4 corner brackets (red); sad face
//
// The frame is a SQUARE inset from the tab by `margin` on left/right/bottom
// (and `marginTop` on top). The tab's side walls sit `wallInset` in from x=0
// (the concave top flare), so the frame's L/R offset is measured from there.
// With frame corner radius = (tabRadius - margin) and equal L/R/bottom margins,
// the frame's bottom corners are CONCENTRIC with the tab's bottom fillets.
// Colour: clock-white while scanning, green on success, red on fail.
Item {
    id: root

    // tab bounds + concentric-corner geometry (from Island.qml)
    property real tabW:      118
    property real tabH:      91
    property int  wallInset: 10     // = Theme.notchFlare
    property int  margin:    16     // frame ↔ tab gap: left / right / bottom
    property int  marginTop: 9      // frame ↔ tab gap: top
    property int  tabRadius: 30     // the tab's own bottom-corner radius

    property bool   playing: true
    property string phase:   "idle"        // idle | scanning | success | fail

    property color scanColor: Theme.fg0    // same white as the notch clock
    property color okColor:   Theme.success
    property color failColor: Theme.danger
    readonly property color activeColor:
        phase === "success" ? okColor : phase === "facefail" ? failColor : scanColor
    property color drawColor: activeColor
    Behavior on drawColor { ColorAnimation { duration: 220 } }
    onActiveColorChanged: drawColor = activeColor

    // square frame, concentric with the tab's bottom fillets
    readonly property real _fL: wallInset + margin
    readonly property real _fR: tabW - wallInset - margin
    readonly property real _fSide: Math.max(8, _fR - _fL)
    readonly property real _fT: marginTop
    readonly property real _fB: _fT + _fSide
    readonly property real _cr: Math.max(3, tabRadius - margin)
    readonly property int  _faceSize: Math.max(14, Math.round(_fSide * 0.62))

    // ── outline drivers ─────────────────────────────────────────────────
    property real orbit:      0
    property real streakSpan: 0.30
    property real bracketsT:  1         // 1 = 4 corner brackets, 0 = fully dissolved to the orbit
    property real closeT:     0
    // slow, eased dissolve so the brackets visibly grow + merge into the ring
    Behavior on bracketsT  { NumberAnimation { duration: 620; easing.type: Easing.InOutCubic } }
    Behavior on closeT     { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    Behavior on streakSpan { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    // ── face-cycle drivers ──────────────────────────────────────────────
    property int  faceIndex:  0
    property bool showResult: false
    property bool showCheck:  false
    readonly property int _activeFace: showCheck ? -2 : showResult ? -1 : faceIndex

    // the orbit spins up while the brackets are still dissolving, so the comet
    // emerges out of the merging brackets rather than cutting in after them
    NumberAnimation on orbit {
        running: root.phase === "scanning" && root.bracketsT < 0.75
        loops: Animation.Infinite
        from: 0; to: 1; duration: 1400; easing.type: Easing.Linear
    }
    // scanning opens on the 4 corner brackets, holds briefly, then they grow
    // along the perimeter and dissolve into the orbiting ring
    Timer { id: bracketHold; interval: 620; onTriggered: root.bracketsT = 0 }
    Timer {
        interval: 520; repeat: true
        running: root.phase === "scanning" && !root.showResult
        onTriggered: root.faceIndex = (root.faceIndex + 1) % 4
    }

    onPhaseChanged: {
        // NOT "idle" — that's also the close state; resetting to brackets there
        // makes the face flash back during the collapse. A fresh "scanning"
        // resets everything; "idle"/"password" leave the last frame alone.
        if (phase === "scanning") {
            showResult = false; showCheck = false;
            closeT = 0; streakSpan = 0.30;
            faceIndex = 0;
            orbit = 0;
            bracketsT = 1;          // open on the 4 corner brackets…
            bracketHold.restart();  // …then dissolve to the orbit
        } else if (phase === "success") {
            bracketsT = 0;
            streakSpan = 1;
            closeT = 1;
            showResult = true;
            _checkDelay.restart();
        } else if (phase === "facefail") {
            closeT = 0; streakSpan = 0.30;
            bracketsT = 1;            // revert to the 4 corner brackets
            showResult = true;
        }
        // "password" — FaceIdRing is cross-faded out by AuthView; nothing to do.
    }
    Timer { id: _checkDelay; interval: 380; onTriggered: root.showCheck = true }

    // ── self-loop demo (kept for standalone iteration; AuthView passes playing:false) ──
    property int _tick: 0
    SequentialAnimation {
        id: demo
        running: root.playing
        loops: Animation.Infinite
        ScriptAction  { script: { root.streakSpan = 0.30; root.phase = "idle"; } }
        PauseAnimation { duration: 700 }
        ScriptAction  { script: root.phase = "scanning" }
        PauseAnimation { duration: 2600 }
        ScriptAction  { script: root.phase = (root._tick++ % 2 === 0) ? "success" : "facefail" }
        PauseAnimation { duration: 1900 }
    }

    // ── outline: brackets / streak / closed squircle ────────────────────
    Canvas {
        id: cv
        anchors.fill: parent

        readonly property real lw: Math.max(2.2, root._fSide * 0.075)

        Connections {
            target: root
            function onOrbitChanged()      { cv.requestPaint() }
            function onBracketsTChanged()  { cv.requestPaint() }
            function onCloseTChanged()     { cv.requestPaint() }
            function onStreakSpanChanged() { cv.requestPaint() }
            function onDrawColorChanged()  { cv.requestPaint() }
            function onPhaseChanged()      { cv.requestPaint() }
            function onTabWChanged()       { cv.per = cv.buildPerimeter(); cv.requestPaint() }
            function onTabHChanged()       { cv.per = cv.buildPerimeter(); cv.requestPaint() }
        }

        property var per: null
        Component.onCompleted: per = buildPerimeter()

        // square frame perimeter, sampled evenly by arc length, from 12 o'clock
        // clockwise. Returns { pts, corners } — corners are the perimeter
        // fractions of the 4 corner midpoints.
        function buildPerimeter() {
            var L = root._fL, T = root._fT, Rx = root._fR, By = root._fB;
            var cr = root._cr, cxm = (L + Rx) / 2, arc = cr * Math.PI / 2;
            var segs = [
                { t: "L", x0: cxm, y0: T,      x1: Rx - cr, y1: T },
                { t: "A", cx: Rx - cr, cy: T + cr, r: cr, a0: -Math.PI / 2, a1: 0 },
                { t: "L", x0: Rx, y0: T + cr,  x1: Rx, y1: By - cr },
                { t: "A", cx: Rx - cr, cy: By - cr, r: cr, a0: 0, a1: Math.PI / 2 },
                { t: "L", x0: Rx - cr, y0: By, x1: L + cr, y1: By },
                { t: "A", cx: L + cr, cy: By - cr, r: cr, a0: Math.PI / 2, a1: Math.PI },
                { t: "L", x0: L, y0: By - cr,  x1: L, y1: T + cr },
                { t: "A", cx: L + cr, cy: T + cr, r: cr, a0: Math.PI, a1: Math.PI * 1.5 },
                { t: "L", x0: L + cr, y0: T,    x1: cxm, y1: T }
            ];
            var total = 0;
            for (var i = 0; i < segs.length; i++) {
                segs[i].len = (segs[i].t === "L")
                    ? Math.hypot(segs[i].x1 - segs[i].x0, segs[i].y1 - segs[i].y0)
                    : arc;
                total += segs[i].len;
            }
            var corners = [], acc = 0;
            for (i = 0; i < segs.length; i++) {
                if (i === 1 || i === 3 || i === 5 || i === 7)
                    corners.push((acc + segs[i].len / 2) / total);
                acc += segs[i].len;
            }
            var N = 240, pts = [];
            for (var k = 0; k <= N; k++) {
                var target = (k / N) * total, a2 = 0, si = 0;
                while (si < segs.length - 1 && a2 + segs[si].len < target) { a2 += segs[si].len; si++; }
                var s = segs[si], u = s.len > 0 ? (target - a2) / s.len : 0;
                if (s.t === "L")
                    pts.push({ x: s.x0 + (s.x1 - s.x0) * u, y: s.y0 + (s.y1 - s.y0) * u });
                else {
                    var ang = s.a0 + (s.a1 - s.a0) * u;
                    pts.push({ x: s.cx + s.r * Math.cos(ang), y: s.cy + s.r * Math.sin(ang) });
                }
            }
            return { pts: pts, corners: corners };
        }

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            var c = root.drawColor;
            ctx.lineWidth = cv.lw;
            ctx.lineCap   = "round";
            ctx.lineJoin  = "round";

            var per = cv.per || buildPerimeter();
            var pts = per.pts, N = pts.length - 1;
            var closed = root.closeT;

            if (closed > 0.004) {
                ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, closed);
                ctx.beginPath();
                ctx.moveTo(pts[0].x, pts[0].y);
                for (var i = 1; i <= N; i++) ctx.lineTo(pts[i].x, pts[i].y);
                ctx.closePath();
                ctx.stroke();
            }

            var diss = 1 - root.bracketsT;   // 0 at rest, 1 fully dissolved

            // faint full ring — fades in as the brackets dissolve, the comet
            // orbits along it (this is the "ring" the brackets become)
            var ringA = diss * 0.16 * (1 - closed);
            if (ringA > 0.004) {
                ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, ringA);
                ctx.beginPath();
                ctx.moveTo(pts[0].x, pts[0].y);
                for (var ri = 1; ri <= N; ri++) ctx.lineTo(pts[ri].x, pts[ri].y);
                ctx.closePath();
                ctx.stroke();
            }

            // 4 corner brackets — as they dissolve their arms GROW along the
            // perimeter (0.085 → 0.25 of a quarter) so they visibly reach out
            // and merge into the ring rather than crossfading
            var bt = root.bracketsT * (1 - closed);
            if (bt > 0.01) {
                ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, bt);
                var bhalf = 0.085 + diss * 0.165;
                for (var ci = 0; ci < per.corners.length; ci++) {
                    var cf = per.corners[ci], started = false;
                    ctx.beginPath();
                    for (var j = 0; j <= N; j++) {
                        var f = j / N, dd = Math.abs(f - cf);
                        dd = Math.min(dd, 1 - dd);
                        if (dd <= bhalf) {
                            if (!started) { ctx.moveTo(pts[j].x, pts[j].y); started = true; }
                            else            ctx.lineTo(pts[j].x, pts[j].y);
                        }
                    }
                    ctx.stroke();
                }
            }

            var st = diss * (1 - closed);
            if (st > 0.01) {
                var head = root.orbit % 1, span = root.streakSpan, prev = null;
                for (var m = 0; m <= N; m++) {
                    var fm = m / N, behind = head - fm;
                    if (behind < 0) behind += 1;
                    if (behind <= span) {
                        if (prev) {
                            ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, st * (1 - behind / span));
                            ctx.beginPath();
                            ctx.moveTo(prev.x, prev.y);
                            ctx.lineTo(pts[m].x, pts[m].y);
                            ctx.stroke();
                        }
                        prev = pts[m];
                    } else {
                        prev = null;
                    }
                }
            }
        }
    }

    // ── face-cycle layer — centred on the FRAME, not the tab ────────────
    Item {
        id: faceLayer
        width:  root._faceSize
        height: root._faceSize
        x: (root._fL + root._fR) / 2 - width / 2
        y: (root._fT + root._fB) / 2 - height / 2

        readonly property var scanPaths: [Icons.faceScan1, Icons.faceScan2, Icons.faceScan3, Icons.faceScan4]

        Repeater {
            model: 4
            MaterialIcon {
                required property int index
                anchors.centerIn: parent
                size: faceLayer.width
                path: faceLayer.scanPaths[index]
                color: root.drawColor
                readonly property bool on: root._activeFace === index
                opacity: on ? 1 : 0
                scale:   on ? 1 : 0.55
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on scale   { NumberAnimation { duration: 230; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
            }
        }

        MaterialIcon {
            anchors.centerIn: parent
            size: faceLayer.width
            path: root.phase === "facefail" ? Icons.faceSad : Icons.faceHappy
            color: root.drawColor
            readonly property bool on: root._activeFace === -1
            opacity: on ? 1 : 0
            scale:   on ? 1 : 0.55
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 150 } }
            Behavior on scale   { NumberAnimation { duration: 230; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
        }

        MaterialIcon {
            anchors.centerIn: parent
            size: Math.round(faceLayer.width * 0.9)
            path: Icons.check
            color: root.drawColor
            readonly property bool on: root._activeFace === -2
            opacity: on ? 1 : 0
            scale:   on ? 1 : 0.5
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Behavior on scale   { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 3 } }
        }
    }
}
