import QtQuick

// A terminal-style "smear" cursor (Kitty / Neovide cursor trail): when the target
// moves, the edge facing the move shoots ahead quickly and the trailing edge
// catches up more slowly, so the caret stretches into a short trail and then
// settles. Also blinks while idle, and stops blinking (solid) the moment it moves,
// like a terminal. Fill the area the caret lives in and set `targetX` in that
// area's coordinates; used by the launcher search and both password prompts.
Item {
    id: root

    property real targetX: 0
    property real caretW: 2
    property real caretH: 16
    property color color: "white"
    property bool active: true      // false: hidden (and not blinking)
    property int leadMs: 70         // edge facing the move
    property int trailMs: 150       // edge left behind
    property int fadeMs: 90         // each blink's fade

    // the two edges animate separately; plain properties, assigned in onTargetXChanged
    property real leftEdge: 0
    property real rightEdge: caretW
    property int leftMs: leadMs
    property int rightMs: trailMs
    property real _prev: 0
    property bool _ready: false

    Behavior on leftEdge  { enabled: root._ready; NumberAnimation { duration: root.leftMs;  easing.type: Easing.OutCubic } }
    Behavior on rightEdge { enabled: root._ready; NumberAnimation { duration: root.rightMs; easing.type: Easing.OutCubic } }

    Component.onCompleted: {
        leftEdge = targetX; rightEdge = targetX + caretW; _prev = targetX; _ready = true;
    }
    onTargetXChanged: {
        if (!_ready) return;
        const right = targetX > _prev;
        _prev = targetX;
        leftMs  = right ? trailMs : leadMs;
        rightMs = right ? leadMs  : trailMs;
        leftEdge = targetX;
        rightEdge = targetX + caretW;
        blinkOn = true;
        blink.restart();
    }

    property bool blinkOn: true
    Timer {
        id: blink
        interval: 530; repeat: true
        running: root.active
        onTriggered: root.blinkOn = !root.blinkOn
        onRunningChanged: root.blinkOn = true
    }

    Rectangle {
        x: Math.min(root.leftEdge, root.rightEdge)
        y: (root.height - root.caretH) / 2
        width: Math.max(root.caretW, Math.abs(root.rightEdge - root.leftEdge))
        height: root.caretH
        radius: Math.min(1, root.caretW / 2)
        color: root.color
        opacity: (root.active && root.blinkOn) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: root.fadeMs; easing.type: Easing.InOutSine } }
    }
}
