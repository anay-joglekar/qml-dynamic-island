import QtQuick
import "root:/theme"

// Master animation #1: smooth expansion that overshoots and settles with a
// bounce. Use for anything that GROWS or SHRINKS (pill widths, reveals).
//
//   Behavior on width { Bouncy {} }
NumberAnimation {
    duration: Theme.animMed
    easing.type: Easing.OutBack
    easing.overshoot: Theme.bounceOvershoot
}
