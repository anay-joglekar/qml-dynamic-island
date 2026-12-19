import QtQuick
import "root:/theme"

// Master animation #2 (motion half): under-damped spring for positions.
// Use for anything that TRAVELS — a dispensed pill flying to its slot, the
// focused-workspace highlight sliding between tabs. Arrives with a physical
// wobble. Pair with Goo for the full droplet-detach effect.
//
//   Behavior on x { Springy {} }
SpringAnimation {
    spring: Theme.springStiff
    damping: Theme.springDamp
    mass: Theme.springMass
}
