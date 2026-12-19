import QtQuick
import "root:/theme"

// Face ID scan face for the island auth mode: two eyes in the small notch.
//   scanning — the eyes open (from closed lines), then look around (up / down /
//              left / right / circles) and blink now and then
//   success  — the eyes turn green and nod "yes" twice; after Theme.authHappyMs
//              they fade (the notch is expanding back by then)
//   facefail — the eyes turn red, droop with a slanted lid, and shake once
//   idle / password — nothing drawn
// Drawn centred in whatever box it fills (the notch), vertically at its middle.
Item {
    id: root

    property string phase: "idle"      // idle | scanning | success | facefail | password

    readonly property bool happy: phase === "success"
    readonly property bool sad:   phase === "facefail"
    property bool leaving: false       // success: past the nod, fading out
    onHappyChanged: {
        if (happy) { leaveTimer.restart(); nodAnim.restart(); }
        else { leaveTimer.stop(); nodAnim.stop(); leaving = false; nod = 0; }
    }
    Timer { id: leaveTimer; interval: Theme.authHappyMs; onTriggered: root.leaving = true }

    property real happyT: happy ? 1 : 0        // 0 = white eyes, 1 = green, slightly rounder
    property real sadT:   sad ? 1 : 0
    property real alpha:  (phase === "scanning" || sad || (happy && !leaving)) ? 1 : 0
    // Fixed vivid green / red (the approved preview colours) — Theme.success/danger
    // are near-grey in the monochrome theme, which read as neither.
    readonly property color okColor:   "#8fe3a0"
    readonly property color failColor: "#f7768e"
    property color eyeColor: happy ? okColor : sad ? failColor : Theme.fg0
    Behavior on happyT  { NumberAnimation { duration: 320; easing.type: Easing.InOutCubic } }
    Behavior on sadT    { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
    Behavior on alpha   { NumberAnimation { duration: 220 } }
    Behavior on eyeColor { ColorAnimation { duration: 240 } }

    property real lookX: 0
    property real lookY: 0
    property real blinkT: 0            // 0 open, 1 shut (a thin line)
    property real shakeX: 0
    property real nod: 0               // 0 level, 1 dipped
    property int  lookDur: 400

    // scan start: eyes appear shut and open, then (after wakeDone) start moving
    property bool wakeDone: false
    onPhaseChanged: {
        if (phase === "scanning") { wakeDone = false; blinkT = 1; wakeAnim.restart(); }
        else { wakeAnim.stop(); wakeDone = false; }
    }
    SequentialAnimation {
        id: wakeAnim
        PauseAnimation { duration: 120 }
        NumberAnimation { target: root; property: "blinkT"; to: 0; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        PauseAnimation { duration: 140 }
        ScriptAction { script: root.wakeDone = true }
    }

    Behavior on lookX { NumberAnimation { duration: root.lookDur; easing.type: Easing.InOutCubic } }
    Behavior on lookY { NumberAnimation { duration: root.lookDur; easing.type: Easing.InOutCubic } }
    readonly property var lookPath: [[-9,0,420],[9,0,640],[0,-5,420],[0,5,420],[-9,-4,380],[8,4,560],[9,0,300],[0,5,300],[-9,0,300],[0,-5,300],[0,0,300]]
    property int lookIdx: 0
    Timer {
        running: root.phase === "scanning" && root.wakeDone
        repeat: true
        interval: 500
        triggeredOnStart: true
        onTriggered: {
            const p = root.lookPath[root.lookIdx % root.lookPath.length];
            root.lookDur = p[2];
            root.lookX = p[0]; root.lookY = p[1];
            interval = p[2] + 260;
            root.lookIdx++;
        }
        onRunningChanged: if (!running) { root.lookDur = 250; root.lookX = 0; root.lookY = 0; }
    }
    SequentialAnimation {
        id: blinkAnim
        NumberAnimation { target: root; property: "blinkT"; to: 1; duration: 90; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "blinkT"; to: 0; duration: 130; easing.type: Easing.OutQuad }
    }
    Timer { running: root.phase === "scanning" && root.wakeDone; repeat: true; interval: 1900; onTriggered: blinkAnim.restart() }
    SequentialAnimation {
        running: root.sad
        NumberAnimation { target: root; property: "shakeX"; to: -4; duration: 70 }
        NumberAnimation { target: root; property: "shakeX"; to: 4;  duration: 90 }
        NumberAnimation { target: root; property: "shakeX"; to: -3; duration: 90 }
        NumberAnimation { target: root; property: "shakeX"; to: 3;  duration: 80 }
        NumberAnimation { target: root; property: "shakeX"; to: 0;  duration: 80 }
    }
    // approval: nod "yes" twice (eyes dip and squash a little, then come back up)
    SequentialAnimation {
        id: nodAnim
        PauseAnimation { duration: 100 }
        NumberAnimation { target: root; property: "nod"; to: 1; duration: 140; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nod"; to: 0; duration: 140; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nod"; to: 1; duration: 140; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nod"; to: 0; duration: 160; easing.type: Easing.InOutQuad }
    }

    Canvas {
        id: cv
        anchors.fill: parent
        opacity: root.alpha
        visible: opacity > 0.01
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        Connections {
            target: root
            function onLookXChanged()    { cv.requestPaint(); }
            function onLookYChanged()    { cv.requestPaint(); }
            function onBlinkTChanged()   { cv.requestPaint(); }
            function onHappyTChanged()   { cv.requestPaint(); }
            function onSadTChanged()     { cv.requestPaint(); }
            function onShakeXChanged()   { cv.requestPaint(); }
            function onNodChanged()      { cv.requestPaint(); }
            function onEyeColorChanged() { cv.requestPaint(); }
        }

        onPaint: {
            const ctx = getContext("2d"); ctx.reset();
            const ease = (v) => v * v * (3 - 2 * v);
            const cx = width / 2, cy = height / 2;
            const e = ease(root.happyT), sad = root.sadT;
            const gap = 17, ew = 8, eh = 15;
            ctx.fillStyle = root.eyeColor;
            for (let side = -1; side <= 1; side += 2) {
                // blink squashes the eye; success rounds it a little and nods it; sad droops it
                const x = cx + side * gap / 2 + root.lookX * (1 - e) + root.shakeX;
                const y = cy + root.lookY * (1 - e) + 2.5 * sad + 5 * root.nod;
                const w = ew + e;
                const h = (eh - e) * (1 - 0.88 * root.blinkT) * (1 - 0.15 * sad) * (1 - 0.22 * root.nod);
                ctx.save();
                ctx.translate(x, y);
                if (sad > 0) {
                    // slanted lid across the top: outer corner low, inner corner high
                    const lid = 6 * sad, ox = side * (w / 2 + 1), ix = -side * (w / 2 + 1);
                    ctx.beginPath();
                    ctx.moveTo(ox, -h / 2 + lid);
                    ctx.lineTo(ix, -h / 2 - 1);
                    ctx.lineTo(ix, h);
                    ctx.lineTo(ox, h);
                    ctx.closePath();
                    ctx.clip();
                }
                const rr = Math.min(w, h) / 2;
                ctx.beginPath();
                ctx.moveTo(-w / 2 + rr, -h / 2);
                ctx.arc(w / 2 - rr, -h / 2 + rr, rr, -Math.PI / 2, 0, false);
                ctx.arc(w / 2 - rr,  h / 2 - rr, rr, 0, Math.PI / 2, false);
                ctx.arc(-w / 2 + rr, h / 2 - rr, rr, Math.PI / 2, Math.PI, false);
                ctx.arc(-w / 2 + rr, -h / 2 + rr, rr, Math.PI, 1.5 * Math.PI, false);
                ctx.closePath();
                ctx.fill();
                ctx.restore();
            }
        }
    }
}
