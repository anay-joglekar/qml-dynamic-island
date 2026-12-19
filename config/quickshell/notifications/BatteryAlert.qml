import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "root:/island"

// Headless battery watcher. Fires desktop notifications (via notify-send —
// Quickshell 0.3.1 has no send API) so they surface in the island notch.
// Each notification names its theme/Icons.qml glyph through the app_icon
// hint ("mat:<key>"), which Notifs.appInfo maps back to a MaterialIcon.
//
//   AC plugged in / unplugged → no notification: the notch swipes to the battery meter for 2 s
//                               (IslandState.batteryGlance)
//   held at ~80 % (health)   → "Charging Paused"
//   ≤ 20 % on battery        → "Low battery"
//   ≤  5 % on battery        → "Battery critically low"  (critical → persists)
//   charger in               → the two low warnings are taken away, from the history too
//   fully charged            → "Battery full"
Item {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property real pct: dev ? dev.percentage * 100 : 0
    readonly property bool hasBat: dev && dev.isPresent && dev.isLaptopBattery

    readonly property bool charging:     dev && dev.state === UPowerDeviceState.Charging
    // ASUS charge-limit holds at the threshold as PendingCharge, not Charging.
    readonly property bool chargeLimited: dev && dev.state === UPowerDeviceState.PendingCharge
    readonly property bool acOnline: dev && (dev.state === UPowerDeviceState.Charging
                                          || dev.state === UPowerDeviceState.FullyCharged
                                          || dev.state === UPowerDeviceState.PendingCharge)

    // Hysteresis — each stays set until its condition clears, so an alert
    // doesn't re-fire on every UPower poll tick. Persisted (same
    // FileView+JsonAdapter pattern as launcher-recent.json) so a shell
    // restart — dev reload, crash, update — can't re-arm and immediately
    // re-fire "Low battery" while sitting continuously under the threshold;
    // that's what was actually causing the repeat notifications, not a
    // logic bug in the thresholds themselves.
    property alias _alertedHealth: _stateAdapter.alertedHealth
    property alias _alertedLow:    _stateAdapter.alertedLow
    property alias _alertedCrit:   _stateAdapter.alertedCrit
    property alias _alertedFull:   _stateAdapter.alertedFull
    property bool _wasAc:         false

    FileView {
        path: "__HOME__/.config/quickshell/battery-state.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: _stateAdapter
            property bool alertedHealth: false
            property bool alertedLow:    false
            property bool alertedCrit:   false
            property bool alertedFull:   false
        }
    }

    // Don't fire on the first reading — only on subsequent changes.
    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => { root._ready = true; root._wasAc = root.acOnline; })

    function notify(urgency, iconKey, summary, body, tag) {
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", urgency, "--hint=string:x-mat-icon:" + iconKey]
                                .concat(tag ? ["--hint=string:x-alert:" + tag] : [], [summary, body]));
    }

    // the charger went in: the "plug in" warnings have nothing left to say
    function pluggedIn() {
        if (Notifs.withdraw("plug-in")) glanceSoon.restart()     // once the warning has left the notch
        else IslandState.batteryGlance()   // the notch swipes to the battery meter for 2 s — no notification
    }
    Timer { id: glanceSoon; interval: 600; onTriggered: IslandState.batteryGlance() }

    // ── AC plug / unplug ────────────────────────────────────────────────────
    function checkAc() {
        if (!_ready || !hasBat) return
        if (acOnline === _wasAc) return
        _wasAc = acOnline
        if (acOnline) pluggedIn()
        else IslandState.batteryGlance()
    }

    // ── level thresholds ───────────────────────────────────────────────────
    function checkLevels() {
        if (!_ready || !hasBat) return
        var p = pct

        // held at ~80 % for battery health (charge-limit → PendingCharge)
        if (chargeLimited && p >= 78 && !_alertedHealth) {
            _alertedHealth = true
            root.notify("normal", "batteryPaused", "Charging Paused", Math.round(p) + "% — battery health")
        }
        if (!chargeLimited || p < 75) _alertedHealth = false

        // fully charged
        if (dev.state === UPowerDeviceState.FullyCharged && !_alertedFull) {
            _alertedFull = true
            root.notify("normal", "batteryNotchFull", "Battery full", "100% — unplug to protect battery health")
        }
        if (dev.state !== UPowerDeviceState.FullyCharged) _alertedFull = false

        // low on battery
        if (!acOnline && p <= 20 && p > 5 && !_alertedLow) {
            _alertedLow = true
            root.notify("normal", "batteryNotchLow", "Low battery", Math.round(p) + "% — plug in soon", "plug-in")
        }
        if (acOnline || p > 25) _alertedLow = false

        // critically low on battery
        if (!acOnline && p <= 5 && !_alertedCrit) {
            _alertedCrit = true
            root.notify("critical", "batteryCritical", "Battery at " + Math.round(p) + "%", "Plug in now", "plug-in")
        }
        if (acOnline || p > 10) _alertedCrit = false
    }

    Connections {
        target: root.dev
        function onStateChanged()      { root.checkAc(); root.checkLevels() }
        function onPercentageChanged() { root.checkLevels() }
    }

    // Preview IPC:  qs ipc call battery plugged | unplugged | paused | low | critical | full
    IpcHandler {
        target: "battery"
        function plugged()   { root.pluggedIn() }
        function unplugged() { IslandState.batteryGlance() }
        function paused()    { root.notify("normal",   "batteryPaused", "Charging Paused", Math.round(root.pct) + "% — battery health") }
        function low()       { root.notify("normal",   "batteryNotchLow",   "Low battery", Math.round(root.pct) + "% — plug in soon", "plug-in") }
        function critical()  { root.notify("critical", "batteryCritical",  "Battery at " + Math.round(root.pct) + "%", "Plug in now", "plug-in") }
        function full()      { root.notify("normal",   "batteryNotchFull",   "Battery full", "100% — unplug to protect battery health") }
    }
}
