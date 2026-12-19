import QtQuick
import "root:/theme"
import "root:/bar"
import "root:/notifications"

// Do Not Disturb in a notch: a bell struck through, in the shell's red, and how many notifications are unread (in the
// notification history). By itself the bell is at the left end and the number at the right one, equally far in; with a timer
// they swap over, the number beside the timer ring and the bell at the right end. Fill the notch body with it. Placed by
// island/NotchSides.qml.
Item {
    id: chip

    property real timerT: 0         // how much of the timer is up
    readonly property real cx: Theme.notchFlare + Theme.notchCorner     // centre of the corner arc
    readonly property real cy: Theme.notchH - Theme.notchCorner
    readonly property real near: 9              // space between the timer ring and the number, as seen
    readonly property real edgeInk: cx - 21 / 2 + 21 * 56 / 960     // where the bell's outline starts from the corner end
    readonly property real aloneA: Math.max(0, 1 - 2 * timerT)      // one place fades out before the other fades in
    readonly property real withA: Math.max(0, 2 * timerT - 1)

    readonly property int count: Notifs.unread
    // the digits' own outline (measured at 4x, the metrics come in whole pixels): gaps are set by what is seen
    readonly property real inkX: metrics.tightBoundingRect.x / 4
    property real inkW: metrics.tightBoundingRect.width / 4
    Behavior on inkW { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

    // where the middle of a digit sits below its baseline (measured at 4x, the metrics come in whole pixels)
    readonly property real inkMid: (zero.tightBoundingRect.y + zero.tightBoundingRect.height / 2) / 4
    TextMetrics {
        id: zero
        font.family: Theme.fontFamily; font.pixelSize: 52; font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        text: "0"
    }

    Repeater {      // the bell: [0] by itself at the left corner, [1] with a timer at the right one
        model: 2
        MaterialIcon {      // the Super+A panel's bell struck through, filled
            required property int index
            x: (index ? chip.width - chip.cx : chip.cx) - width / 2
            y: chip.cy - height / 2
            path: Icons.dndOnFilled
            size: 21
            color: "#d9483f"
            opacity: index ? chip.withA : chip.aloneA
            visible: opacity > 0.01
        }
    }
    Repeater {      // the number: [0] by itself at the right corner, [1] with a timer beside its ring
        model: 2
        Text {      // the timer's time left, exactly: font, size and height (island/TimerChip.qml)
            id: number
            required property int index
            // beside the timer ring: on the line through the ring's and bell's centres, like the time
            transform: Translate { y: number.index ? chip.cy - (number.y + number.baselineOffset + chip.inkMid) : 0 }
            x: (index ? chip.cx + 10 + chip.near : chip.width - chip.edgeInk - chip.inkW) - chip.inkX
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: Theme.islandClockNudgeY
            text: chip.count
            color: "#ffffff"
            font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            opacity: index ? chip.withA : chip.aloneA
            visible: opacity > 0.01
        }
    }
    TextMetrics {
        id: metrics
        font.family: Theme.fontFamily; font.pixelSize: 52; font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        text: String(chip.count)
    }
}
