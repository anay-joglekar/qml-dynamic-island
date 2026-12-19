import QtQuick

// A status line ("Loading…", "No events on this day") that fades in when it changes. "Loading…" waits a moment first, so
// a quick answer never flashes it.
Text {
    id: line
    SequentialAnimation {
        id: anim
        PropertyAction { target: line; property: "opacity"; value: 0 }
        PauseAnimation { duration: line.text.indexOf("Loading") === 0 ? 350 : 0 }
        NumberAnimation { target: line; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }
    onTextChanged: anim.restart()
    Component.onCompleted: anim.restart()
}
