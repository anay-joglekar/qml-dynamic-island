import QtQuick
import "root:/theme"
import "root:/bar" as BarKit

// The media visualiser: bars that follow the band levels of what is playing (MediaState.levels,
// read by scripts/sink-level.py) while a track plays, and settle to dots when it does not. If the
// capture is not delivering yet (or not available) the bars run an animated pattern instead.
// Bars are centred on the row, so the shape stays symmetric around its middle line.
Item {
    id: root

    property int bars: 6
    property real barW: 3
    property real gap: 2.5
    property real minH: 3
    property real maxH: 20
    property color col: Theme.prompt
    readonly property bool playing: BarKit.MediaState.isPlaying
    readonly property bool live: BarKit.MediaState.levelsLive

    implicitWidth: bars * barW + (bars - 1) * gap
    implicitHeight: maxH

    // animated stand-in, one phase per bar
    property real ph: 0
    NumberAnimation on ph { from: 0; to: 2 * Math.PI; duration: 1100; loops: Animation.Infinite; running: root.playing && !root.live && root.visible }

    function level(i) {
        if (!root.playing) return 0;
        if (root.live) return BarKit.MediaState.levels[Math.min(i, BarKit.MediaState.levels.length - 1)] || 0;
        return 0.35 + 0.35 * Math.sin(root.ph * (1 + (i % 3) * 0.5) + i * 1.3) * Math.sin(root.ph * 0.5 + i);
    }

    Row {
        anchors.centerIn: parent
        spacing: root.gap
        Repeater {
            model: root.bars
            Item {
                width: root.barW; height: root.maxH
                Rectangle {
                    anchors.centerIn: parent
                    width: root.barW; radius: width / 2
                    height: root.minH + (root.maxH - root.minH) * Math.pow(Math.max(0, root.level(index)), 0.8)
                    color: root.col
                    opacity: root.playing ? 0.95 : 0.45
                    Behavior on height { NumberAnimation { duration: 70 } }
                    Behavior on opacity { NumberAnimation { duration: 220 } }
                }
            }
        }
    }
}
