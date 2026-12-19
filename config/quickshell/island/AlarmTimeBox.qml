import QtQuick
import "root:/theme"

// A part of the time in the alarm form: the hour, the minute or AM / PM (`part` is its field number). The picked one is
// red. Click to pick it (again on AM / PM to switch), scroll to change it.
Item {
    id: box
    property int part: 0
    property string text: ""
    property int px: 36
    readonly property bool picked: AlarmState.field === part
    width: label.implicitWidth; height: label.implicitHeight
    baselineOffset: label.baselineOffset
    Text {
        id: label
        text: box.text
        color: box.picked ? "#d9483f" : ma.containsMouse ? Qt.rgba(1, 1, 1, 0.75) : "#ffffff"
        Behavior on color { ColorAnimation { duration: 100 } }
        font.family: Theme.fontFamily; font.pixelSize: box.px; font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onClicked: { if (box.part === 2 && AlarmState.field === 2) AlarmState.bump(2, 1); AlarmState.setField(box.part); }
        onWheel: (w) => { AlarmState.setField(box.part); AlarmState.bump(box.part, w.angleDelta.y > 0 ? 1 : -1); }
    }
}
