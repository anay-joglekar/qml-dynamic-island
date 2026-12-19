import QtQuick
import "root:/theme"

// What flanks the middle of a notch (the clock, or the lock screen's padlock): the running timer, Do Not Disturb, or both.
// Timer alone: ring left, time right. DND alone: bell-off left, count right. Both: ring, count | middle | time, bell-off.
// Fill the notch body with it; timerT and dndT say how much of each is there.
Item {
    id: sides

    property real timerT: 0
    property real dndT: 0
    property bool clickable: false
    signal ringClicked()

    readonly property real slot: 28     // the bell at the right end and the space to the time, when both are up
    readonly property real gap: timer.gap
    readonly property real inkGap: 23   // by itself: bell to the clock, and PM to the number, as seen
    readonly property real apart: 32    // both up: either side of the middle, far more than within a pair, so each reads as one
    readonly property real base: Theme.notchW + 2 * Theme.notchFlare

    // Do Not Disturb by itself: where the middle starts, and what follows its end (PM has 1.2 spare at its right)
    readonly property real aloneLeft: timer.edge + 20 + timer.gap
    readonly property real aloneRight: dnd.edgeInk - 1.2 + inkGap + dnd.inkW
    // both: ring, number | middle | time, bell
    readonly property real bothLeft: timer.edge + 20 + apart - 1.2 + dnd.near + dnd.inkW
    readonly property real bothRight: apart - 0.2 + timer.textW + slot + timer.edge

    readonly property real onlyTimer: timerT * (1 - dndT)
    readonly property real onlyDnd: dndT * (1 - timerT)
    readonly property real both: timerT * dndT

    // how much wider than the clock notch (notchW + flares) the notch gets around content `w` wide
    function extra(w) {
        return onlyTimer * timer.extra(w) + onlyDnd * (aloneLeft + w + aloneRight - base) + both * (bothLeft + w + bothRight - base);
    }
    function widthAround(w) { return base + extra(w); }
    // how far the middle content moves off the notch's centre
    readonly property real shift: onlyTimer * timer.shift + onlyDnd * (aloneLeft - aloneRight) / 2 + both * (bothLeft - bothRight) / 2

    TimerChip {
        id: timer
        anchors.fill: parent
        timeInset: sides.slot * sides.dndT
        axisT: sides.dndT
        opacity: sides.timerT
        visible: opacity > 0.01
        clickable: sides.clickable && visible
        onRingClicked: sides.ringClicked()
    }
    DndChip {
        id: dnd
        anchors.fill: parent
        timerT: sides.timerT
        opacity: sides.dndT
        visible: opacity > 0.01
    }
}
