import QtQuick
import Quickshell
import "root:/theme"

// "power" mode content — Super+K. Four one-shot action buttons — Lock ·
// Sleep · Reboot · Shutdown — a corner-concentric row (Theme.circleBtn fill
// language), but nothing here is glanceable state. Lock and Sleep fire on one
// click. Reboot / Shutdown are red so the destructive ones read differently at
// a glance, and ask first: the button fills red with a tick, and a second click
// (or its letter again, or Enter) does it.
Item {
    id: root

    readonly property int  circleD: 34
    readonly property real inset:   Theme.notchFlare + Theme.islandPanelRadius - circleD / 2
    readonly property real rowW:    width - 2 * inset
    readonly property real gap:     (rowW - 4 * circleD) / 3

    // Shutdown and reboot are red (the same red as the dictation mic), everything else white.
    readonly property color red: "#d9483f"
    readonly property var actions: [
        { glyph: Icons.lock,          tint: "white",  weight: 0,  go: function() { Quickshell.execDetached(["qs", "ipc", "call", "lock", "lockSmooth"]); } },
        { glyph: Icons.powerSleep,    tint: "white",  weight: 44, go: function() { PowerState.run("sleep"); } },
        { glyph: Icons.powerReboot,   tint: root.red, weight: 44, ask: "reboot" },
        { glyph: Icons.powerShutdown, tint: root.red, weight: 44, ask: "shutdown" }
    ]

    Row {
        x: root.inset
        y: (root.height - height) / 2
        width: root.rowW
        spacing: root.gap

        Repeater {
            model: root.actions
            delegate: Item {
                id: btn
                required property var modelData
                width: root.circleD; height: root.circleD
                readonly property bool asking: !!btn.modelData.ask && PowerState.armed === btn.modelData.ask
                opacity: PowerState.armed !== "" && !asking ? 0.4 : 1
                Behavior on opacity { NumberAnimation { duration: 140 } }

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: btn.asking ? root.red : btnMa.containsMouse ? Theme.circleBtnHover : Theme.circleBtn
                    antialiasing: true
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        path: btn.asking ? Icons.check : btn.modelData.glyph
                        size: 18
                        color: btn.asking ? "#ffffff" : btn.modelData.tint
                        strokeW: btn.modelData.weight
                    }
                }

                MouseArea {
                    id: btnMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (btn.modelData.ask) PowerState.ask(btn.modelData.ask); else { btn.modelData.go(); PowerState.close(); } }
                }
            }
        }
    }
}
