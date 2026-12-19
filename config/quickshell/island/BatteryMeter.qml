import QtQuick
import Quickshell.Services.UPower
import "root:/theme"

// Base-notch content shown instead of Clock when IslandState.baseBattery is
// on (Super+Z). The adaptive battery icon alone; the percentage pops out
// beside it while `showDigits` is true (the notch passes its hover state), and
// the pair re-centres as one unit — no time-remaining label (the author: "no need
// for the time, center everything").
// Plain content component, no awareness of the toggle itself or of its own
// bubble-in/out — that's applied uniformly at the call site in Island.qml,
// the same way it's applied to the Clock instance right above it there.
Row {
    id: root
    // the icon-to-digits gap only exists while the digits do, so the lone icon stays centred
    spacing: 4 * digitsT

    // true: the percentage pops out beside the icon (hover); false: icon only
    property bool showDigits: false
    property real digitsT: showDigits ? 1 : 0
    Behavior on digitsT { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

    property int iconSize: 28
    property int pctPx: 13   // a little smaller than the clock digits
    // Overrides the normal (non-critical) tint — e.g. lock/LockNotch.qml
    // wants plain white on its wallpaper background instead of the
    // theme-driven desktop color. The critical-low-battery red still wins
    // regardless, since that warning matters more than color consistency.
    // A plain bool gate, not a sentinel color value compared with `!==` —
    // that comparison silently never matched (a `color`-typed property
    // read back is never `!==`-equal to a bare string, regardless of its
    // value), so `tint` was ALWAYS using tintOverride's default, i.e.
    // fully transparent — the desktop meter's icon/digits render
    // invisible, leaving what looks like a blank black notch.
    property bool  useTintOverride: false
    property color tintOverride: Theme.fg0

    readonly property var bat: UPower.displayDevice
    readonly property real pct: bat ? bat.percentage * 100 : 0
    // PendingCharge counts as charging too: right after plugging in, UPower briefly reports it
    // (the ASUS controller settling) well below the charge limit, which must show the charging
    // icon, not "paused"
    readonly property bool charging: bat && (bat.state === UPowerDeviceState.Charging
                                          || bat.state === UPowerDeviceState.FullyCharged
                                          || bat.state === UPowerDeviceState.PendingCharge)
    readonly property color tint: (!charging && pct <= 5) ? Theme.danger
                                 : (useTintOverride ? tintOverride : Theme.fg0)

    readonly property bool full: bat && bat.state === UPowerDeviceState.FullyCharged
    // plugged in but held at the charge limit for battery health (ASUS threshold, 80 %): only
    // once the level has actually reached it (the alert uses the same 78 %)
    readonly property bool held: bat && bat.state === UPowerDeviceState.PendingCharge && pct >= 78

    // digits flip per-cell on change, same as Clock's hour/minute — the
    // tens (and hundreds, for the one value it applies to: 100) cell stays
    // blank below 10/100, mirroring Clock's blank hour-tens digit below 10.
    readonly property int pctInt: Math.round(pct)
    readonly property string hundredsChar: !bat ? "" : (pctInt >= 100 ? "1" : "")
    readonly property string tensChar:     !bat ? "" : (pctInt >= 10  ? String(Math.floor((pctInt % 100) / 10)) : "")
    readonly property string onesChar:     !bat ? "—" : String(pctInt % 10)

    BatteryGlyph {
        y: Math.round((root.height - height) / 2) - 2   // sits a little above the notch's centre line
        size: root.iconSize
        level: root.pct / 100
        charging: root.charging
        full: root.full
        paused: root.held
        plain: root.useTintOverride
        plainColor: root.tintOverride
    }
    // digits + "%" grouped tight with no inter-spacing, same as Clock's own
    // inner hour/minute Row — only the icon gets the outer Row's breathing room.
    // Wrapped in a box whose width grows with digitsT, so the meter widens (and
    // re-centres) as the number pops out and the digits scale/fade in with it.
    Item {
        id: digitsBox
        anchors.verticalCenter: parent.verticalCenter
        width: digitsRow.implicitWidth * Math.max(0, root.digitsT)
        height: digitsRow.implicitHeight
        clip: true
        opacity: Math.min(1, Math.max(0, root.digitsT))
        Row {
            id: digitsRow
            anchors.verticalCenter: parent.verticalCenter
            transformOrigin: Item.Left
            scale: 0.6 + 0.4 * Math.max(0, root.digitsT)
            FlipChar { value: root.hundredsChar; pixelSize: root.pctPx; textColor: root.tint }
            FlipChar { value: root.tensChar;     pixelSize: root.pctPx; textColor: root.tint }
            FlipChar { value: root.onesChar;     pixelSize: root.pctPx; textColor: root.tint }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "%"
                color: root.tint
                font.family: Theme.fontFamily
                font.pixelSize: root.pctPx
                font.weight: Font.DemiBold
            }
        }
    }
}
