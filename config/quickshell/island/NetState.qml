pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/bar" as BarKit
import "root:/notifications"

// The network glance (Super+Shift+I): the base notch widens around the clock with three buttons, the Wi-Fi
// signal bars at the left corner, the Proton VPN shield and the Do Not Disturb moon at the right. It stays until
// Super+Shift+I is pressed again (Esc or a click away close it too). While it is up the scrim holds the keyboard
// (shell.qml): Tab / Shift+Tab pick a button (`sel`: 1 Wi-Fi, 2 VPN, 3 DND), Enter or a click does it:
//   Wi-Fi: opens the Wi-Fi manager, `wlctl` in kitty (the launcher's "wl" shortcut), and closes the glance
//   VPN:   opens the Proton VPN app and closes the glance
//   DND:   toggles Do Not Disturb (the glance stays, so the moon is seen changing)
// The bars follow the Wi-Fi signal (`BarKit.SysState`); the shield is bright while a Proton VPN link is up
// (polled every 3 s while the glance is open).
Singleton {
    id: root

    property bool open: false
    property int sel: 1
    function toggle() { open = !open; }
    function close()  { open = false; }
    onOpenChanged: { if (open) { sel = 1; poll.running = true; } }

    function cycle(d) { sel = ((sel - 1 + d) % 3 + 3) % 3 + 1; }
    // the Super+A panel's four icons (Wi-Fi, VPN, DND, system audit) picked with Tab: 0 none, 1 to 4; Enter does the picked one
    property int paneSel: 0
    function paneTab(d) { paneSel = paneSel === 0 ? (d > 0 ? 1 : 4) : ((paneSel - 1 + d + 4) % 4) + 1; }
    function activate(i) {
        var k = i === undefined ? sel : i;
        if (k === 1) { Quickshell.execDetached(["kitty", "--title", "wlctl", "-e", "wlctl"]); close(); }
        else if (k === 2) { openVpnApp(); close(); }
        else if (k === 3) Notifs.dnd = !Notifs.dnd;
        else if (k === 4) { Quickshell.execDetached([Quickshell.env("HOME") + "/hyprshell/skills/system-audit/scripts/sys-audit-launch"]); IslandState.requestMode(IslandState._exitTarget()); }
    }

    // 0..4 filled bars; 0 when Wi-Fi is off or not connected
    readonly property int bars: !BarKit.SysState.wifiEnabled || BarKit.SysState.wifiSignal <= 0 ? 0
        : Math.max(1, Math.min(4, Math.ceil(BarKit.SysState.wifiSignal / 25)))

    // a Proton VPN link is up (a NetworkManager connection or an interface named proton / pvpn)
    property bool vpnOn: false
    Process {
        id: poll
        command: ["sh", "-c", "{ nmcli -t -f NAME,DEVICE connection show --active; ip -br link; } 2>/dev/null | grep -iqE 'proton|pvpn' && echo on || echo off"]
        stdout: SplitParser { onRead: (line) => { root.vpnOn = String(line).trim() === "on"; } }
    }
    Timer { interval: 3000; repeat: true; running: root.open; onTriggered: poll.running = true }

    function refresh() { poll.running = true; }       // read the VPN state now (the Super+A panel icons do this while shown)
    function openVpnApp() { Quickshell.execDetached(["protonvpn-app"]); }
}
