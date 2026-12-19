import QtQuick
import QtQuick.Effects
import "root:/theme"

// The notch's dictation visual: the author's mic badge (red with a pulsing red glow while recording,
// white while Handy transcribes) and a scrolling waveform of the live mic level. Purely a view:
// Island.qml's dictation sequence drives micT (the mic popping in), barsT (the waveform opening
// out) and micRed, and DictationState supplies the levels.
Item {
    id: root

    property var levels: []
    property real micT: 1          // 0 hidden .. 1 popped in (scales, with overshoot from the animation)
    property real barsT: 1         // 0 mic only .. 1 waveform fully out
    property bool micRed: true     // red + glow, or white

    readonly property int bars: 11
    readonly property int iconBox: 20
    // the icon's centre; the notch places it concentric with its left corner (Island.qml's dictHost)
    readonly property real iconCx: iconBox / 2
    readonly property real barsWidth: bars * 3 + (bars - 1) * 3
    readonly property real gap: 9
    readonly property real fullWidth: iconBox + gap + barsWidth

    // current width: just the mic, growing to include the waveform as barsT opens
    implicitWidth: iconBox + (gap + barsWidth) * barsT
    implicitHeight: 22

    // soft red glow pulse while recording
    property real glow: 0.6
    SequentialAnimation on glow {
        running: root.micRed
        loops: Animation.Infinite
        NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0.35; duration: 700; easing.type: Easing.InOutSine }
    }

    function barH(i) {
        var v = (root.levels && root.levels[i] !== undefined) ? root.levels[i] : 0;
        return 3 + 17 * Math.pow(v, 0.7);
    }

    Item {
        id: micBox
        x: 0
        width: root.iconBox; height: root.iconBox
        anchors.verticalCenter: parent.verticalCenter
        scale: Math.max(0, root.micT)
        opacity: Math.min(1, Math.max(0, root.micT * 1.5))

        // blurred red disc behind the badge = the glow
        Rectangle {
            anchors.centerIn: parent
            width: root.iconBox + 10; height: root.iconBox + 10; radius: width / 2
            color: "#d9483f"
            opacity: root.micRed ? 0.45 + 0.55 * root.glow : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            layer.enabled: true
            layer.effect: MultiEffect {
                autoPaddingEnabled: true
                blurEnabled: true
                blur: 0.8
                blurMax: 16
            }
        }
        // the notch's own black under the badge, so the mic cut-out reads black, not the glow
        Rectangle {
            anchors.centerIn: parent
            width: root.iconBox * 0.875; height: width; radius: width / 2
            color: "#000000"
        }
        MaterialIcon {
            anchors.centerIn: parent
            size: root.iconBox
            path: Icons.microphone
            color: root.micRed ? "#d9483f" : "#ffffff"
            Behavior on color { ColorAnimation { duration: 220 } }
        }
    }

    // the waveform opens out to the right of the mic as barsT grows
    Item {
        x: root.iconBox + root.gap * root.barsT
        width: root.barsWidth * root.barsT
        height: parent.height
        clip: true
        opacity: Math.min(1, root.barsT * 1.4)
        Row {
            spacing: 3
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: root.bars
                Item {
                    width: 3; height: 22
                    Rectangle {
                        anchors.centerIn: parent
                        width: 3
                        height: root.barH(index)
                        radius: 1.5
                        color: "white"
                        Behavior on height { NumberAnimation { duration: 60 } }
                    }
                }
            }
        }
    }
}
