import QtQuick
import "root:/theme"

// Auth-mode content INSIDE the island — just the Face ID eyes (FaceIdEyes).
// The password bar lives in its own window (island/AuthBar.qml). This fades
// out once the bar takes over.
Item {
    id: root

    property string phase: "idle"

    // sticky: hide the eyes once we hit `password`; show again on a fresh scan.
    property bool barShown: false
    onPhaseChanged: {
        if (phase === "password")      barShown = true;
        else if (phase === "scanning") barShown = false;
    }

    FaceIdEyes {
        anchors.fill: parent
        phase:   root.phase
        opacity: root.barShown ? 0 : 1
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
}
