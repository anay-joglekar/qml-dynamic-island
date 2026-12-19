import QtQuick
import "root:/theme"

// One button of the day view (Events / Tasks): a pill with its label and the count in a small circle at its right end. The
// circle is concentric with the pill's end cap (radius 10 round the centre `width - 10, 10`), and its digit is centred by its ink.
Rectangle {
    id: pill
    property string label: ""
    property int count: 0
    property bool active: false
    signal clicked()
    height: 20; radius: 10
    width: lbl.implicitWidth + 12 + 6 + 14 + 3
    color: Qt.rgba(1, 1, 1, active ? 0.22 : (ma.containsMouse ? 0.16 : 0.1))
    Behavior on color { ColorAnimation { duration: 120 } }
    Text {
        id: lbl
        x: 12; anchors.verticalCenter: parent.verticalCenter
        text: pill.label
        color: pill.active ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
        font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
    }
    Rectangle {
        id: badge
        width: 14; height: 14; radius: 7
        x: pill.width - 10 - width / 2; y: pill.height / 2 - height / 2          // centre = the end cap's centre
        color: pill.active ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.18)
        Behavior on color { ColorAnimation { duration: 120 } }
        Text {
            id: digit
            text: pill.count
            color: pill.active ? "#000000" : "#ffffff"
            font.family: Theme.fontFamily; font.pixelSize: 9; font.weight: Font.Bold
            TextMetrics { id: tm; font: digit.font; text: digit.text }
            x: parent.width / 2 - (tm.tightBoundingRect.x + tm.tightBoundingRect.width / 2)
            y: parent.height / 2 - (tm.tightBoundingRect.y + tm.tightBoundingRect.height / 2) - digit.baselineOffset
        }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
}
