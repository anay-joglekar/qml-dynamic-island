import QtQuick

// One of the calendar panel's views coming and going: the one leaving fades out quickly, and the one arriving starts only
// once it has, so the two are never drawn over each other. The view multiplies its opacity by `shown`.
Item {
    id: sw
    property bool wanted: false
    property real shown: 0
    visible: false

    NumberAnimation { id: out; target: sw; property: "shown"; to: 0; duration: 90; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: into
        PauseAnimation { duration: 90 }
        NumberAnimation { target: sw; property: "shown"; to: 1; duration: 180; easing.type: Easing.OutCubic }
    }
    onWantedChanged: { if (wanted) { out.stop(); into.restart(); } else { into.stop(); out.restart(); } }
    Component.onCompleted: shown = wanted ? 1 : 0
}
