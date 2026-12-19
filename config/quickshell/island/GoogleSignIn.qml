import QtQuick
import "root:/theme"

// What the calendar panel turns into when Google no longer accepts the saved sign-in: the panel shrinks to the clock notch's height
// (Island.qml sizes it from GoogleAuth.panelW / panelH) around the author's icon and one small bold red word, "re-auth", and nothing else is shown. Enter or a click
// runs the sign-in and opens the browser; while it waits for the approval the word is dim and pulses. State is in GoogleAuth; the key
// is in shell.qml.
Item {
    id: root
    property real panelRadius: 20        // the panel's bottom corners
    property real inset: 10              // the panel's side walls stand this far in from the content edge (the notch's top flares)

    // covers the calendar and the tasks underneath (they fade out under it as the panel shrinks), inside the panel's own outline:
    // the walls, the rounded bottom, and up past the top edge
    Rectangle {
        x: root.inset; y: -root.panelRadius
        width: root.width - 2 * root.inset; height: root.height + root.panelRadius
        radius: root.panelRadius
        color: "#000000"
    }

    // the author's icon (a face with an alert) and the word, small, centred on the notch's centre line
    Row {
        id: label
        readonly property bool waiting: GoogleAuth.phase === "waiting"
        property color tone: waiting ? Qt.rgba(1, 1, 1, 0.5) : "#d9483f"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: Theme.islandClockNudgeY
        spacing: 6
        Behavior on tone { ColorAnimation { duration: 160 } }
        GlyphPath {
            anchors.verticalCenter: parent.verticalCenter
            iconH: 14
            vbX: -200; vbY: -1742; vbW: 2419; vbH: 2051
            col: label.tone
            d: "M1199 298C1756 298 2219 -164 2219 -722C2219 -1279 1755 -1742 1198 -1742C678 -1742 243 -1340 186 -833C225 -841 266 -845 308 -845C613 -845 871 -628 935 -350C1014 -370 1102 -381 1198 -381C1500 -381 1732 -269 1830 -152C1680 19 1447 130 1198 130C1096 130 985 110 890 71C877 108 842 164 799 214C923 269 1057 298 1199 298ZM1198 -551C1005 -553 856 -713 855 -928C853 -1130 1006 -1298 1198 -1298C1389 -1298 1541 -1130 1541 -928C1541 -713 1390 -549 1198 -551ZM308 309C583 309 816 79 816 -199C816 -478 587 -707 308 -707C30 -707 -200 -477 -200 -199C-200 81 30 309 308 309ZM308 -113C273 -113 248 -137 247 -171L239 -457C238 -498 266 -526 308 -526C350 -526 378 -498 377 -457L369 -171C368 -137 343 -113 308 -113ZM308 125C262 125 223 88 223 41C223 -5 262 -44 308 -44C355 -44 393 -5 392 41C392 88 354 125 308 125Z"
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "re-auth"
            color: label.tone
            font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold
        }
        SequentialAnimation on opacity {
            running: label.waiting && root.visible
            loops: Animation.Infinite
            NumberAnimation { to: 0.45; duration: 600; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
            onRunningChanged: if (!running) label.opacity = 1
        }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: GoogleAuth.signIn() }
}
