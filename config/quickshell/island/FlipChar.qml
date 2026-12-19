import QtQuick
import "root:/theme"
import "root:/anim"

// One character cell that flips on change instead of snapping. "shown" always
// displays the current value; on a change, "outgoing" is snapshotted to the
// old value and both glyphs slide/fade past each other via a Translate
// transform (not `y` — these Texts are anchor-centred, and animating `y`
// directly would fight that anchor) driven by explicit from/to
// NumberAnimations, not a Behavior (a Behavior can't express "jump here,
// then animate to there" cleanly).
Item {
    id: cellRoot
    property string value: ""
    property color textColor: Theme.fg0
    property int pixelSize: 15
    property int weight: Font.DemiBold
    property string fontFamily: Theme.fontFamily   // the lock clock uses its own face
    property var variableAxes: ({})                // e.g. {"wght": 700, "ROND": 100}; empty leaves the font as is
    // Raised-shadow style, e.g. for lock/Clock.qml's white-on-wallpaper
    // digits — off (Text.Normal) by default so every other caller is
    // unaffected.
    property int textStyle: Text.Normal
    property color styleColor: "transparent"
    property int renderType: Text.QtRendering      // very large digits need NativeRendering or their curves go jagged
    readonly property real travel: pixelSize * 0.6

    implicitWidth: Math.max(shown.implicitWidth, 1)
    implicitHeight: pixelSize * 1.3
    // Not for the first ~120 ms: Text only measures itself on its first polish, after
    // construction, so the first width (1 -> the glyph's) otherwise animated in and a freshly
    // created clock (the lock's notch clock) started with squashed, overlapping digits.
    property bool widthAnimates: false
    Timer { interval: 120; running: true; onTriggered: cellRoot.widthAnimates = true }
    Behavior on implicitWidth { enabled: cellRoot.widthAnimates; Smooth {} }

    // Clips the vertical slide only. It is wider than the cell: the cell's width animates between
    // digits, and a clip exactly as wide as the cell cut the right edge of a digit that is wider
    // than the one it replaced (a 9 over a 1) until the width caught up. Symmetric margins, so
    // the texts stay centred on the cell.
    Item {
        anchors.fill: parent
        anchors.leftMargin: -cellRoot.pixelSize * 0.4
        anchors.rightMargin: -cellRoot.pixelSize * 0.4
        clip: true

        Text {
            id: outgoing
            anchors.centerIn: parent
            color: cellRoot.textColor
            font.family: cellRoot.fontFamily
            font.pixelSize: cellRoot.pixelSize
            font.weight: cellRoot.weight
            font.variableAxes: cellRoot.variableAxes
            style: cellRoot.textStyle
            styleColor: cellRoot.styleColor
            renderType: cellRoot.renderType
            opacity: 0
            transform: Translate { id: outT }
        }
        Text {
            id: shown
            text: cellRoot.value
            anchors.centerIn: parent
            color: cellRoot.textColor
            font.family: cellRoot.fontFamily
            font.pixelSize: cellRoot.pixelSize
            font.weight: cellRoot.weight
            font.variableAxes: cellRoot.variableAxes
            style: cellRoot.textStyle
            styleColor: cellRoot.styleColor
            renderType: cellRoot.renderType
            transform: Translate { id: shownT }
        }

    }

    ParallelAnimation {
        id: flipAnim
        NumberAnimation { target: outT; property: "y"; from: 0; to: -cellRoot.travel; duration: Theme.animFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: outgoing; property: "opacity"; from: 1; to: 0; duration: Theme.animFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: shownT; property: "y"; from: cellRoot.travel; to: 0; duration: Theme.animFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: shown; property: "opacity"; from: 0; to: 1; duration: Theme.animFast; easing.type: Easing.OutCubic }
    }

    // Guards the construction-time firing of onValueChanged (lastValue's own
    // default binds to value, which itself counts as a "change") so the very
    // first render doesn't play a flip animation from nothing.
    property bool settled: false
    property string lastValue: value
    Component.onCompleted: settled = true

    onValueChanged: {
        if (!settled) { lastValue = value; return; }
        if (value === lastValue) return;
        outgoing.text = lastValue;
        lastValue = value;
        flipAnim.restart();
    }
}
