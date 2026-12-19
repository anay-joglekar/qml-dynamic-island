import QtQuick
import "root:/theme"
import "root:/bar"

// Left side, top row — icon + temp + condition, all inline. No fixed-width
// box on the condition text (that left a chunk of empty space to its right
// when the text was shorter than the box) — it just sizes to its content.
Row {
    id: root
    spacing: 5

    MaterialIcon {
        anchors.verticalCenter: parent.verticalCenter
        path: SysState.weatherIconPath
        size: 20
        color: Theme.fg0
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: SysState.weatherValid ? SysState.weatherTemp + "°" : "--°"
        color: Theme.fg0
        font.family: Theme.fontFamily
        font.pixelSize: 18   // matches expandedClock's timePx — same row, same size
        font.weight: Font.DemiBold
    }
    // Extra gap here specifically — the condition text sitting right up
    // against the temp read as too cramped.
    Item { width: 8; height: 1 }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: SysState.weatherValid ? SysState.weatherCond : "Loading…"
        color: Theme.fg2
        font.family: Theme.fontFamily
        font.pixelSize: 11
    }
}
