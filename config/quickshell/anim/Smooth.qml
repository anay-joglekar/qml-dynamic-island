import QtQuick

// Understated, premium width/opacity easing — no overshoot, short duration.
// Used by the clock/battery pills for their collapse⇄expand morph and hover so
// the motion feels like a modern macOS microinteraction (calm, not playful).
//
//   Behavior on width { Smooth {} }
NumberAnimation {
    duration: 200
    easing.type: Easing.OutCubic
}
