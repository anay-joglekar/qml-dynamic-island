import QtQuick
import "root:/theme"

// Right side, bottom row — 7-day strip centred on today. Today is marked
// three ways at once (no circle, no bold): fully opaque, the largest, and a
// faint green tinge. Neighbours shrink and fade with distance. Sundays carry
// a faint pink/red tinge.
Row {
    id: root
    spacing: 0

    property var now: new Date()
    Timer {
        interval: 1000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    readonly property int cellH: 30
    property real cellW: Theme.islandDayCellW      // per-day column width (Island.qml sizes it so the strip matches the time and icons above)

    // "slight tinge" — mostly foreground, a hint of the accent painted over
    readonly property color todayTint:
        Qt.tint(Theme.fg0, Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.5))
    readonly property color sundayTint:
        Qt.tint(Theme.fg1, Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.5))

    // 7-day window centred on today (index 3 = today).
    readonly property var week: {
        var out = [], base = new Date(root.now);
        base.setHours(0, 0, 0, 0);
        for (var i = -3; i <= 3; i++) {
            var d = new Date(base);
            d.setDate(d.getDate() + i);
            out.push(d);
        }
        return out;
    }

    Repeater {
        model: root.week
        delegate: Item {
            id: dayCell
            required property var modelData
            required property int index
            readonly property bool isToday: index === 3
            readonly property bool isSunday: modelData.getDay() === 0
            readonly property int dist: Math.abs(index - 3)
            readonly property color tint: isToday ? root.todayTint
                                        : isSunday ? root.sundayTint
                                        : Theme.fg1
            // size gradient: today largest, then smaller with distance
            readonly property int daySize:  10 - dist          // 10 / 9 / 8 / 7
            readonly property int dateSize: 15 - dist * 2       // 15 / 13 / 11 / 9

            width: root.cellW
            height: root.cellH
            opacity: isToday ? 1.0 : Math.max(0.3, 1 - dist * 0.2)

            Column {
                anchors.centerIn: parent
                spacing: dayCell.isToday ? 3 : 2

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: dayCell.isToday
                          ? dayCell.modelData.toLocaleDateString(Qt.locale(), "ddd").toUpperCase()
                          : dayCell.modelData.toLocaleDateString(Qt.locale(), "ddd").charAt(0).toUpperCase()
                    color: dayCell.tint
                    font.family: Theme.fontFamily
                    font.pixelSize: dayCell.daySize
                    font.weight: Font.Medium
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: dayCell.modelData.getDate()
                    color: dayCell.tint
                    font.family: Theme.fontFamily
                    font.pixelSize: dayCell.dateSize
                    font.weight: Font.Medium
                }
            }
        }
    }
}
