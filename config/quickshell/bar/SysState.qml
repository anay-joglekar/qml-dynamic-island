pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/theme"

// Lightweight system state for the action-center module icons (Wi-Fi radio +
// signal, Bluetooth power). Volume/brightness live in OsdState. Polled every
// few seconds via nmcli / bluetoothctl — these don't change fast.
Singleton {
    id: root

    property bool wifiEnabled: false
    property int  wifiSignal: 0          // 0..100 (active connection)
    property bool btEnabled: false

    // ---- action-center toggle states (reactive on/off icons) ------------
    property bool caffeine: false        // idle inhibitor (hypridle stopped)
    property bool airplane: false        // rfkill block all
    property bool vpnOn: false           // a proton/wg/tun link is up
    property bool _vpnPending: false     // app launched but VPN not yet connected; suppresses VPN:0 poll resets
    Timer { id: vpnPendEnd; interval: 60000; onTriggered: root._vpnPending = false }
    property bool nightlightOn: false    // hyprsunset running

    function toggleCaffeine() {
        caffeine = !caffeine;
        Quickshell.execDetached(["systemctl", "--user", caffeine ? "stop" : "start", "hypridle"]);
    }
    function toggleAirplane() {
        airplane = !airplane;
        Quickshell.execDetached(["sh", "-c", airplane ? "rfkill block all" : "rfkill unblock all"]);
    }
    // Last-applied temperature (persists across toggle on/off so we restore the
    // user's chosen warmth when re-enabling, rather than defaulting to 4000K).
    property real nightlightTemp: 4000
    property real _pendNlTemp: 4000
    // Suppress togglePoll's NL:0 for 2 s after a kill+restart so the brief
    // gap between pkill and hyprsunset starting up doesn't flip nightlightOn false.
    property bool _nlApplying: false
    Timer { id: nlApplyEnd; interval: 2000; onTriggered: root._nlApplying = false }

    // Debounce: rapid slider drags collapse into ONE kill+restart 150ms after the
    // last movement. Without this every drag tick kills and restarts hyprsunset,
    // causing visible flickering between neutral and warm colour.
    Timer {
        id: nlDebounce; interval: 150; repeat: false
        onTriggered: {
            var t = Math.round(root._pendNlTemp);
            root._nlApplying = true;
            nlApplyEnd.restart();
            Quickshell.execDetached(["sh", "-c",
                "pkill -x hyprsunset 2>/dev/null; hyprsunset -t " + t + " & disown"]);
        }
    }

    function toggleNightlight() {
        nightlightOn = !nightlightOn;
        if (nightlightOn) {
            Quickshell.execDetached(["sh", "-c",
                "pkill -x hyprsunset 2>/dev/null; hyprsunset -t " + Math.round(nightlightTemp) + " & disown"]);
        } else {
            nlDebounce.stop();   // cancel any pending slider apply
            Quickshell.execDetached(["pkill", "-x", "hyprsunset"]);
        }
    }
    function setNightTemp(k) {
        nightlightTemp = k;
        _pendNlTemp   = k;
        nightlightOn  = true;
        nlDebounce.restart();   // resets the 150ms window on every tick
    }
    // Proton VPN: 1st activation quick-connects, 2nd opens the app (handled by
    // the caller); these are the two actions.
    function vpnQuickConnect() {
        Quickshell.execDetached(["sh", "-c", "protonvpn-cli connect -f >/dev/null 2>&1 || protonvpn c -f >/dev/null 2>&1 &"]);
    }
    function vpnOpenApp() {
        Quickshell.execDetached(["sh", "-c", "protonvpn-app >/dev/null 2>&1 || protonvpn >/dev/null 2>&1 || proton-vpn >/dev/null 2>&1 &"]);
    }

    Process {
        id: poll
        command: ["sh", "-c",
            "nmcli -t -f WIFI g 2>/dev/null; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi 2>/dev/null | grep '^\\*' | head -1; " +
            "bluetoothctl show 2>/dev/null | grep -m1 'Powered:' | sed 's/.*Powered: /BT:/'"]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim();
            if (l === "enabled")       root.wifiEnabled = true;
            else if (l === "disabled") { root.wifiEnabled = false; root.wifiSignal = 0; }
            else if (l.charAt(0) === "*") { var p = l.split(":"); root.wifiSignal = parseInt(p[1]) || 0; }
            else if (l.indexOf("BT:") === 0) root.btEnabled = (l.indexOf("yes") >= 0);
        } }
    }
    Timer { interval: 4000; running: true; repeat: true; triggeredOnStart: true; onTriggered: poll.running = true }

    // ---- network throughput (bytes/s, summed over non-lo interfaces) ----
    property real rxRate: 0
    property real txRate: 0
    property real _lastRx: -1
    property real _lastTx: -1
    readonly property real _netInterval: 2
    Process {
        id: netProc
        command: ["sh", "-c", "awk 'NR>2 && $1!=\"lo:\"{rx+=$2; tx+=$10} END{print rx\" \"tx}' /proc/net/dev"]
        stdout: SplitParser { onRead: (line) => {
            var p = String(line).trim().split(/\s+/);
            if (p.length < 2) return;
            var rx = parseFloat(p[0]), tx = parseFloat(p[1]);
            if (root._lastRx >= 0) {
                root.rxRate = Math.max(0, (rx - root._lastRx) / root._netInterval);
                root.txRate = Math.max(0, (tx - root._lastTx) / root._netInterval);
            }
            root._lastRx = rx; root._lastTx = tx;
        } }
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: netProc.running = true }

    // ---- toggle-state detection (so icons reflect reality, even if changed
    // externally). Airplane is tracked via its own toggle only. ----
    Process {
        id: togglePoll
        command: ["sh", "-c",
            "pgrep -x hyprsunset >/dev/null 2>&1 && echo NL:1 || echo NL:0; " +
            "(ip -o link show 2>/dev/null | grep -qiE 'proton|wg[0-9]|tun[0-9]') && echo VPN:1 || echo VPN:0; " +
            "systemctl --user is-active hypridle >/dev/null 2>&1 && echo CAF:0 || echo CAF:1"]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim();
            if (l === "NL:1")                          root.nightlightOn = true;
            else if (l === "NL:0" && !root._nlApplying) root.nightlightOn = false;
            else if (l === "VPN:1") { root.vpnOn = true; root._vpnPending = false; vpnPendEnd.stop(); }
            else if (l === "VPN:0" && !root._vpnPending) root.vpnOn = false;
            else if (l === "CAF:1") root.caffeine = true;
            else if (l === "CAF:0") root.caffeine = false;
        } }
    }
    Timer { interval: 4000; running: true; repeat: true; triggeredOnStart: true; onTriggered: togglePoll.running = true }

    function fmtRate(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + "M";
        if (bps >= 1024)    return Math.round(bps / 1024) + "K";
        return Math.round(bps) + "B";
    }

    // ---- weather (current condition → reactive Nerd-Font glyph) ----------
    // Uses the same weather.sh the Weather pill reads; exposes a codepoint that
    // reflects the live condition (falls back to the plain weather icon).
    property string weatherCond: ""
    property int weatherTemp: 0
    property bool weatherValid: false
    property string sunrise: ""   // "06:20" (24h), as returned by weather.sh
    property string sunset: ""
    property var weatherDays: []  // [{date,cond,hi,lo}x5], as returned by weather.sh
    Process {
        id: weatherProc
        running: true
        command: ["bash", "__HOME__/.config/scripts/weather.sh"]
        stdout: SplitParser { onRead: (line) => {
            try {
                var d = JSON.parse(line);
                if (d.cur) { root.weatherCond = String(d.cur.cond || ""); root.weatherTemp = d.cur.temp || 0; root.weatherValid = true; }
                if (d.sun) { root.sunrise = String(d.sun.sunrise || ""); root.sunset = String(d.sun.sunset || ""); }
                if (d.days) { root.weatherDays = d.days; }
            } catch (e) {}
        } }
    }
    Timer { interval: 900000; running: true; repeat: true; onTriggered: weatherProc.running = true }

    // Real sunrise/sunset from weather.sh when available (accurate through
    // the seasons); falls back to a fixed 6am/7pm cutoff only before the
    // first weather.sh response lands at startup.
    readonly property bool _wNight: {
        if (!sunrise || !sunset) {
            var h = new Date().getHours();
            return h < 6 || h >= 19;
        }
        var d = new Date();
        var now = String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0");
        return now < sunrise || now >= sunset;
    }
    // Material Symbol path for the current condition (theme/Icons.qml) —
    // replaces the old NF-codepoint weatherIconCp entirely now that the
    // full weather icon set (including clear day/night) is in.
    readonly property string weatherIconPath: {
        if (!weatherValid) return Icons.weatherCloud;
        var c = weatherCond.toLowerCase();
        if (/thunder|storm/.test(c))       return Icons.weatherThunderstorm;
        if (/hail|sleet/.test(c))          return Icons.weatherHail;
        if (/snow|blizzard|ice/.test(c))   return Icons.weatherSnow;
        if (/rain|drizzle|shower/.test(c)) return Icons.weatherRain;
        if (/fog|mist|haze|smoke/.test(c)) return Icons.weatherFoggy;
        if (/overcast/.test(c))            return Icons.weatherCloud;
        if (/partly|cloud/.test(c))        return _wNight ? Icons.weatherPartlyCloudyNight : Icons.weatherPartlyCloudyDay;
        return _wNight ? Icons.weatherClearNight : Icons.weatherClearDay;
    }

    // ---- Wi-Fi networks (action-center Wi-Fi panel) ----------------------
    property var wifiNetworks: []         // [{ ssid, signal(0-100), secure, active }]
    property string wifiActiveSsid: ""
    property bool wifiScanning: false
    property var _wifiAccum: []

    function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }   // shell single-quote

    Process {
        id: wifiScan
        command: ["nmcli", "-t", "-f", "ACTIVE,SIGNAL,SECURITY,SSID", "device", "wifi", "list", "--rescan", "yes"]
        stdout: SplitParser { onRead: (line) => {
            if (!line) return;
            var p = String(line).split(":"); if (p.length < 4) return;     // SSID is last → rejoin (may contain ':')
            var ssid = p.slice(3).join(":"); if (!ssid) return;
            root._wifiAccum.push({ active: p[0] === "yes", signal: parseInt(p[1]) || 0,
                                   secure: (p[2] || "").length > 0 && p[2] !== "--", ssid: ssid });
        } }
        onExited: {
            var by = {}, act = "";                                          // merge 2.4/5 GHz duplicates
            for (var i = 0; i < root._wifiAccum.length; ++i) {
                var n = root._wifiAccum[i], e = by[n.ssid];
                if (!e) by[n.ssid] = { ssid: n.ssid, active: n.active, signal: n.signal, secure: n.secure };
                else { e.active = e.active || n.active; e.signal = Math.max(e.signal, n.signal); e.secure = e.secure || n.secure; }
            }
            var out = [];
            for (var k in by) { out.push(by[k]); if (by[k].active) act = by[k].ssid; }
            out.sort(function (a, b) { return (b.active ? 1 : 0) - (a.active ? 1 : 0) || b.signal - a.signal; });
            root.wifiNetworks = out; root.wifiActiveSsid = act; root._wifiAccum = []; root.wifiScanning = false;
        }
    }
    // saved wifi profiles (so a known network reconnects without re-prompting)
    property var wifiSaved: []
    property var _savedAccum: []
    Process {
        id: savedProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        stdout: SplitParser { onRead: (line) => {
            var s = String(line).replace(/\\:/g, "");          // unescape colons in NAME
            var i = s.lastIndexOf(":"); if (i < 0) return;           // TYPE is the trailing field
            if (s.slice(i + 1).indexOf("wireless") >= 0) root._savedAccum.push(s.slice(0, i).replace(//g, ":"));
        } }
        onExited: { root.wifiSaved = root._savedAccum.slice(); root._savedAccum = []; }
    }
    function isSaved(ssid) { return wifiSaved.indexOf(ssid) >= 0; }

    function scanWifi() { if (wifiScan.running) return; _wifiAccum = []; wifiScanning = true; wifiScan.running = true; savedProc.running = true; }
    Timer { id: rescanSoon; interval: 2500; onTriggered: root.scanWifi() }   // refresh after an action settles

    // connection lifecycle (drives the row spinner / green-check / red-fail states)
    property string wifiConnecting: ""      // ssid currently being connected
    property string wifiFailed: ""          // ssid whose last attempt failed (cleared shortly)
    Timer { id: failClear; interval: 4000; onTriggered: root.wifiFailed = "" }

    Process {
        id: wifiAct
        onExited: (code, status) => {
            if (root.wifiConnecting !== "") {
                if (code !== 0) { root.wifiFailed = root.wifiConnecting; failClear.restart(); }
                root.wifiConnecting = "";
            }
            root.scanWifi();
            connSoon.restart();          // re-check connectivity (captive portal) after connecting
        }
    }
    function wifiConnect(ssid, password) {
        wifiConnecting = ssid; wifiFailed = "";
        if (password && password.length > 0)
            // feed the PSK on stdin (not argv) so it never shows in the process list
            wifiAct.command = ["sh", "-c", "nmcli --ask device wifi connect " + shq(ssid) + " <<'QSPW'\n" + password + "\nQSPW\n"];
        else
            wifiAct.command = ["nmcli", "device", "wifi", "connect", ssid];
        wifiAct.running = true;
    }
    function wifiConnectSaved(ssid) {     // bring up a saved profile — no password prompt
        wifiConnecting = ssid; wifiFailed = "";
        wifiAct.command = ["nmcli", "connection", "up", "id", ssid];
        wifiAct.running = true;
    }
    function toggleVpn() {
        if (!vpnOn && !_vpnPending) {
            vpnOn = true; _vpnPending = true; vpnPendEnd.restart();
        }
        vpnOpenApp();
    }
    function vpnDisconnect() {
        vpnOn = false; _vpnPending = false; vpnPendEnd.stop();
        Quickshell.execDetached(["sh", "-c", "protonvpn-cli disconnect >/dev/null 2>&1 || protonvpn d >/dev/null 2>&1 &"]);
    }
    function wifiDisconnect(ssid) { Quickshell.execDetached(["nmcli", "connection", "down", ssid]); rescanSoon.restart(); }
    function wifiForget(ssid)     { Quickshell.execDetached(["nmcli", "connection", "delete", ssid]); rescanSoon.restart(); }
    function wifiProperties(ssid) { Quickshell.execDetached(["sh", "-c", "nm-connection-editor 2>/dev/null & disown"]); }
    function toggleWifiRadio() {
        wifiEnabled = !wifiEnabled;
        if (!wifiEnabled) wifiSignal = 0;
        Quickshell.execDetached(["sh", "-c", "nmcli radio wifi | grep -q enabled && nmcli radio wifi off || nmcli radio wifi on"]);
    }
    // 4 strength buckets, lock variant when secured (nf-md-wifi_strength_*[_lock])
    function wifiSignalGlyph(sig, secure) {
        var b = sig < 25 ? 0 : sig < 50 ? 1 : sig < 75 ? 2 : 3;
        var plain = [0xF091F, 0xF0922, 0xF0925, 0xF0928];
        var lock  = [0xF0921, 0xF0924, 0xF0927, 0xF092A];
        return (secure ? lock : plain)[b];
    }

    // ---- connectivity (captive-portal detection) ------------------------
    // none | portal | limited | full | unknown. "portal" → the active network
    // needs a browser sign-in.
    property string wifiConnectivity: "unknown"
    Process {
        id: connProc
        command: ["nmcli", "-t", "networking", "connectivity", "check"]
        stdout: SplitParser { onRead: (line) => { var l = String(line).trim(); if (l) root.wifiConnectivity = l; } }
    }
    Timer { id: connPoll; interval: 8000; running: true; repeat: true; triggeredOnStart: true; onTriggered: connProc.running = true }
    Timer { id: connSoon; interval: 3000; onTriggered: connProc.running = true }   // shortly after a connect
    function checkConnectivity() { connProc.running = true; }
    function openPortal() { Quickshell.execDetached(["sh", "-c", "xdg-open http://neverssl.com >/dev/null 2>&1 & disown"]); }

    // ---- Bluetooth device management ----------------------------------------
    property var btDevices: []            // [{ mac, name, connected, paired }]
    property bool btScanning: false
    property bool btDiscovering: false    // true during 6-second BLE discovery
    property string btConnecting: ""      // MAC currently connecting (drives spinner)
    property var _btAccum: []
    property var btBatteries: ({})        // mac → battery%

    function btDeviceIcon(name, btIcon) {
        var ic = (btIcon || "").toLowerCase();
        if (ic === "input-mouse")                    return 0xF098B;
        if (ic === "input-keyboard")                 return 0xF030C;
        if (/audio-headset|audio-headphone/.test(ic)) return 0xF0970;
        if (/audio-card|audio-speaker/.test(ic))     return 0xF09A2;
        if (/phone/.test(ic))                        return 0xEADB;
        var n = (name || "").toLowerCase();
        if (/headphone|earphone|earbuds?|buds?|airpod|wh-|wf-|ep-|headset|tune|live|freebuds|quietcomfort|momentum/.test(n)) return 0xF0970;
        if (/mouse|mx master|magic mouse/.test(n))   return 0xF098B;
        if (/keyboard|k[0-9]{3}/.test(n))            return 0xF030C;
        if (/speaker|soundbar|boombox|charge|flip|pulse|jbl|homepod/.test(n)) return 0xF09A2;
        if (/phone|iphone|samsung|pixel|oneplus|redmi|realme|android/.test(n)) return 0xEADB;
        return 0xF042A;
    }
    function toggleBluetooth() {
        btEnabled = !btEnabled;
        Quickshell.execDetached(["sh", "-c",
            btEnabled ? "bluetoothctl -- power on" : "bluetoothctl -- power off"]);
    }
    function btConnect(mac) {
        btConnecting = mac;
        Quickshell.execDetached(["sh", "-c", "bluetoothctl -- connect " + shq(mac) + " 2>/dev/null &"]);
        btConnectTimeout.restart();
        btRescanTimer.restart();
    }
    function btDisconnect(mac) {
        Quickshell.execDetached(["sh", "-c", "bluetoothctl -- disconnect " + shq(mac) + " 2>/dev/null &"]);
        btRescanTimer.restart();
    }
    function btRemove(mac) {
        Quickshell.execDetached(["sh", "-c", "bluetoothctl -- remove " + shq(mac) + " 2>/dev/null &"]);
        btRescanTimer.restart();
    }
    Timer { id: btConnectTimeout; interval: 15000; onTriggered: root.btConnecting = "" }
    Timer { id: btRescanTimer; interval: 2500; onTriggered: root.scanBluetooth() }

    Process {
        id: btScanProc
        // Format: connected|mac|bticon|name  — bticon from 'Icon:' field in bluetoothctl info
        command: ["sh", "-c",
            "connected=$(bluetoothctl -- devices Connected 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | awk '{print $2}'); " +
            "bluetoothctl -- devices Paired 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | grep '^Device ' | sed 's/^Device //' | " +
            "while read -r mac name; do " +
            "  echo \"$connected\" | grep -qw \"$mac\" && c=1 || c=0; " +
            "  icon=$(bluetoothctl -- info \"$mac\" 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | awk -F': ' '/^\\tIcon:/{print $2}' | tr -d ' \\r'); " +
            "  printf '%s|%s|%s|%s\\n' \"$c\" \"$mac\" \"$icon\" \"$name\"; " +
            "done"]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim(); var p = l.split("|"); if (p.length < 4) return;
            root._btAccum.push({ connected: p[0] === "1", mac: p[1], btIcon: p[2], name: p.slice(3).join("|"), paired: true });
        } }
        onExited: {
            root.btDevices = root._btAccum.slice(); root._btAccum = []; root.btScanning = false;
            if (!btBatteryProc.running) btBatteryProc.running = true;
            if (root.btConnecting !== "") {
                var found = false;
                for (var i = 0; i < root.btDevices.length; i++) {
                    if (root.btDevices[i].mac === root.btConnecting) {
                        if (root.btDevices[i].connected) root.btConnecting = "";
                        found = true; break;
                    }
                }
                if (!found) root.btConnecting = "";
            }
        }
    }
    Timer { id: _btRestartTimer; interval: 80; repeat: false; onTriggered: btScanProc.running = true }
    // Keeps btDevices + btBatteries live unconditionally — used by the
    // expanded-panel Bluetooth capsule's connected-device battery ring.
    // (Previously gated on BarState.settingsAction === "device", the retired
    // device-settings panel — that condition can never be true anymore, so
    // this was silently dead: btDevices/btBatteries never refreshed.)
    Timer {
        interval: 8000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: { if (!SysState.btDiscovering) root.scanBluetooth(); }
    }
    function scanBluetooth() {
        _btAccum = []; btScanning = true;
        if (btScanProc.running) {
            btScanProc.running = false;
            _btRestartTimer.restart();
        } else {
            btScanProc.running = true;
        }
    }

    // Fetch battery % for connected devices; updates btBatteries map.
    Process {
        id: btBatteryProc
        command: ["sh", "-c",
            "bluetoothctl -- devices Connected 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | grep '^Device ' | awk '{print $2}' | " +
            "while read -r addr; do " +
            "  pct=$(bluetoothctl -- info \"$addr\" 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | " +
            "        sed -n 's/.*Battery Percentage: 0x[0-9a-f]* (\\([0-9]*\\)).*/\\1/p'); " +
            "  [ -n \"$pct\" ] && printf '%s %s\\n' \"$addr\" \"$pct\"; " +
            "done"]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim(); var sp = l.indexOf(" "); if (sp < 0) return;
            var mac = l.substring(0, sp);
            var pct = parseInt(l.substring(sp + 1), 10);
            if (!isNaN(pct)) {
                var b = Object.assign({}, root.btBatteries);
                b[mac] = pct;
                root.btBatteries = b;
            }
        } }
    }

    // Full BLE discovery: scans for new devices while keeping the existing list visible.
    // Paired/connected devices appear immediately via btScanProc; new ones are merged in on exit.
    Process {
        id: btDiscoverProc
        command: ["sh", "-c",
            "bluetoothctl -- scan on >/dev/null 2>&1; " +
            "sleep 5; " +
            "conn=$(bluetoothctl -- devices Connected 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | awk '{print $2}'); " +
            "pair=$(bluetoothctl -- devices Paired 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | awk '{print $2}'); " +
            "bluetoothctl -- devices 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | grep '^Device ' | sed 's/^Device //' | " +
            "while read -r mac name; do " +
            "  echo \"$conn\" | grep -qw \"$mac\" && s=connected || " +
            "  { echo \"$pair\" | grep -qw \"$mac\" && s=paired || s=new; }; " +
            "  icon=$(bluetoothctl -- info \"$mac\" 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | awk -F': ' '/^\\tIcon:/{print $2}' | tr -d ' \\r'); " +
            "  printf '%s|%s|%s|%s\\n' \"$s\" \"$mac\" \"$icon\" \"$name\"; " +
            "done; " +
            "bluetoothctl -- scan off >/dev/null 2>&1"]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim(); var p = l.split("|"); if (p.length < 4) return;
            var st = p[0];
            root._btAccum.push({ connected: st === "connected", paired: st !== "new", mac: p[1], btIcon: p[2], name: p.slice(3).join("|") });
        } }
        onExited: {
            root.btDevices = root._btAccum.slice(); root._btAccum = [];
            root.btScanning = false; root.btDiscovering = false;
            if (!btBatteryProc.running) btBatteryProc.running = true;
        }
    }
    Timer { id: _btDiscoverRestart; interval: 80; repeat: false; onTriggered: btDiscoverProc.running = true }
    function btFullScan() {
        // Run a quick paired scan first so the list stays populated during discovery
        if (!btScanProc.running) { _btAccum = []; btScanProc.running = true; }
        btDiscovering = true; btScanning = true;
        if (btDiscoverProc.running) btDiscoverProc.running = false;
        _btDiscoverRestart.restart();
    }

    // ---- KDE Connect --------------------------------------------------------
    property var kdeDevices: []           // [{ id, name, reachable }]
    property var _kdeAccum: []
    Process {
        id: kdeScanProc
        command: ["kdeconnect-cli", "-l"]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim();
            // format: "- Device Name: deviceId (reachable)" or "(not reachable)"
            var m = l.match(/^-\s+(.+):\s+([A-Za-z0-9_]+)\s*(.*)$/);
            if (!m) return;
            var reachable = m[3].indexOf("reachable") >= 0 && m[3].indexOf("not reachable") < 0;
            root._kdeAccum.push({ name: m[1], id: m[2], reachable: reachable });
        } }
        onExited: { root.kdeDevices = root._kdeAccum.slice(); root._kdeAccum = []; }
    }
    Timer { id: _kdeRestartTimer; interval: 80; repeat: false; onTriggered: kdeScanProc.running = true }
    function scanKde() {
        _kdeAccum = [];
        if (kdeScanProc.running) {
            kdeScanProc.running = false;
            _kdeRestartTimer.restart();
        } else {
            kdeScanProc.running = true;
        }
    }

    // Called by SettingsPanel FileDialog after user picks a file
    function kdeShareFileWithPath(deviceId, filePath) {
        Quickshell.execDetached(["sh", "-c",
            "if kdeconnect-cli --share " + shq(filePath) + " --device " + shq(deviceId) + " 2>/dev/null; then " +
            "    notify-send 'KDE Connect' \"Sent: $(basename " + shq(filePath) + ")\" 2>/dev/null; " +
            "else " +
            "    notify-send 'KDE Connect' 'Share failed — is device reachable?' -u critical 2>/dev/null; " +
            "fi"]);
    }
    // Open the KDE Connect GUI app (has built-in file send, SMS, etc.)
    function kdeOpenApp() { Quickshell.execDetached(["kdeconnect-app"]); }
    // Ring / find the phone
    function kdeRing(deviceId) {
        Quickshell.execDetached(["kdeconnect-cli", "--ring", "--device", deviceId]);
    }
    // Browse phone storage: mount via KDE Connect SFTP, then open Nautilus
    function kdeBrowseFiles(deviceId) {
        Quickshell.execDetached(["sh", "-c",
            "mp=$(kdeconnect-cli --get-mount-point --device " + shq(deviceId) + " 2>/dev/null); " +
            "kdeconnect-cli --mount --device " + shq(deviceId) + " 2>/dev/null; " +
            "sleep 2 && nautilus \"$mp\" 2>/dev/null"]);
    }
    // Push current clipboard text to the phone
    function kdeShareClipboard(deviceId) {
        Quickshell.execDetached(["sh", "-c",
            "t=$(wl-paste 2>/dev/null); " +
            "[ -n \"$t\" ] && kdeconnect-cli --share-text \"$t\" --device " + shq(deviceId) + " 2>/dev/null && " +
            "notify-send 'KDE Connect' 'Clipboard sent' 2>/dev/null"]);
    }

    // ---- Scrcpy (phone mirror) ----------------------------------------------
    property bool scrcpyRunning: false
    Process {
        id: scrcpyCheckProc
        command: ["sh", "-c", "pgrep -x scrcpy >/dev/null 2>&1 && echo 1 || echo 0"]
        stdout: SplitParser { onRead: (line) => { root.scrcpyRunning = String(line).trim() === "1"; } }
    }
    Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: scrcpyCheckProc.running = true }
    function toggleScrcpy() {
        scrcpyRunning = !scrcpyRunning;
        if (scrcpyRunning) {
            // Ensure ADB is connected first; if not, auto-connect then launch scrcpy
            Quickshell.execDetached(["sh", "-c",
                "adb devices 2>/dev/null | grep -q 'device$' || " +
                "__HOME__/hyprshell/scripts/adb-autoconnect.sh; " +
                "scrcpy --window-width=358 --window-height=790 --window-x=71 --window-y=68 2>/dev/null"]);
        } else {
            Quickshell.execDetached(["pkill", "-x", "scrcpy"]);
        }
    }

    // ---- System stats (CPU · GPU · Drive) -----------------------------------
    property int  cpuTemp:      0
    property int  cpuLoad:      0
    property real cpuFreq:      0.0
    property int  gpuTemp:      0
    property int  gpuLoad:      0
    property int  vramUsed:     0
    property int  vramTotal:  512
    property int  nvmeTemp:     0
    property real diskRootUsed:  0
    property real diskRootTotal: 1
    property real diskHomeUsed:  0
    property real diskHomeTotal: 1
    property var  _cpuPrev: null  // { total, idle } for delta calculation

    Process {
        id: sysStatProc
        command: ["__HOME__/hyprshell/scripts/sys-stats.sh"]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim();
            if (l.startsWith("hw:")) {
                var p = l.slice(3).split("|");
                root.cpuTemp  = parseInt(p[0])  || 0;
                root.gpuTemp  = parseInt(p[1])  || 0;
                root.nvmeTemp = parseInt(p[2])  || 0;
                root.gpuLoad  = parseInt(p[3])  || 0;
                root.vramUsed = parseInt(p[4])  || 0;
                root.vramTotal= parseInt(p[5])  || 512;
                root.cpuFreq  = parseFloat(p[6])|| 0;
            } else if (l.startsWith("cpu:")) {
                root.cpuLoad = parseInt(l.slice(4)) || 0;
            } else if (l.startsWith("disk:")) {
                var d = l.slice(5).split("|");
                root.diskRootUsed  = parseFloat(d[0]) || 0;
                root.diskRootTotal = parseFloat(d[1]) || 1;
                root.diskHomeUsed  = parseFloat(d[2]) || 0;
                root.diskHomeTotal = parseFloat(d[3]) || 1;
            }
        } }
    }
    // Nothing reads cpuLoad/cpuTemp/gpuLoad/gpuTemp/vram*/disk* any more —
    // their only consumer (the action center's System pill) is gone, and so
    // is BarState.qml (this used to gate on BarState.settingsAction). Left
    // permanently off rather than polling for no reader; the properties and
    // the Process that fills them are unused dead weight worth trimming in
    // a follow-up pass, not deleted here to keep this a one-line fix.
    Timer {
        interval: 3000; repeat: true; triggeredOnStart: true
        running: false
        onTriggered: { if (!sysStatProc.running) sysStatProc.running = true; }
    }

    // ---- Brightness ---------------------------------------------------------
    property int brightness: 50
    property int _pendBright: -1
    Process {
        id: brightGetProc
        command: ["brightnessctl", "-m"]
        stdout: SplitParser { onRead: (line) => {
            var f = String(line).split(",");
            if (f.length >= 4 && root._pendBright < 0) {
                var pc = parseInt(f[3]);
                if (!isNaN(pc)) root.brightness = pc;
            }
        } }
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: brightGetProc.running = true }
    Timer { id: brightApply; interval: 60; onTriggered: {
        if (root._pendBright >= 0) {
            Quickshell.execDetached(["brightnessctl", "set", root._pendBright + "%"]);
            root._pendBright = -1;
        }
    } }
    function setBrightness(v) {
        brightness = Math.max(1, Math.min(100, Math.round(v)));
        _pendBright = brightness;
        brightApply.restart();
    }

    // ---- Wallpapers ---------------------------------------------------------
    property var    wallpapers: []          // sorted list of full paths for current theme
    property string currentWallpaper: ""
    property var    _wpAccum: []
    // Wallpapers are stored per-theme under ~/.config/wallpapers/<theme>/
    readonly property string _wpDir: "__HOME__/.config/wallpapers/" + Theme.currentTheme

    Process {
        id: wpScanProc
        command: ["sh", "-c",
            "ls -1 " + root._wpDir + "/ 2>/dev/null" +
            " | grep -iE '\\.(jpg|jpeg|png|webp|gif)$'" +
            " | sort" +
            " | while read f; do echo \"" + root._wpDir + "/$f\"; done"]
        stdout: SplitParser { onRead: (line) => {
            var p = String(line).trim();
            if (p) root._wpAccum.push(p);
        } }
        onExited: { root.wallpapers = root._wpAccum.slice(); root._wpAccum = []; }
    }
    Process {
        id: wpQueryProc
        command: ["awww", "query"]
        stdout: SplitParser { onRead: (line) => {
            var m = String(line).match(/image:\s*(.+)$/);
            if (m) root.currentWallpaper = m[1].trim();
        } }
    }
    // Rescan when the theme changes so only that theme's wallpapers appear
    Connections {
        target: Theme
        function onCurrentThemeChanged() {
            root._wpAccum = [];
            wpScanProc.running = true;
        }
    }
    // Initial scan on startup (theme is loaded at 150 ms, scan at 500 ms — safe ordering)
    Timer { interval: 500; running: true; repeat: false;
            onTriggered: { wpScanProc.running = true; wpQueryProc.running = true; } }

    function setWallpaper(path) {
        currentWallpaper = path;
        Quickshell.execDetached(["awww", "img", path,
            "--transition-type", "wipe",
            "--transition-duration", "0.8"]);
        // Persist so we can restore after reboot
        Quickshell.execDetached(["sh", "-c",
            "echo '" + path.replace(/'/g, "'\\''") + "'" +
            " > __HOME__/.config/quickshell/wallpaper-prefs.txt"]);
    }

    // ---- Monitors -----------------------------------------------------------
    property var monitors: []
    property var _monAccum: []
    Process {
        id: monProc
        command: ["sh", "-c",
            "hyprctl monitors -j 2>/dev/null | python3 -c \"" +
            "import json,sys; data=json.load(sys.stdin); " +
            "[print('MON:'+m.get('name','')+'|'+str(m.get('width',0))+'|'+str(m.get('height',0))+'|'" +
            "+str(round(m.get('refreshRate',0)))+'|'+str(m.get('scale',1.0))+'|'+" +
            "m.get('description','').replace('|','_')) for m in data]\""]
        stdout: SplitParser { onRead: (line) => {
            var l = String(line).trim();
            if (!l.startsWith("MON:")) return;
            var p = l.slice(4).split("|");
            if (p.length < 6) return;
            root._monAccum.push({
                name: p[0],
                width: parseInt(p[1])  || 0,
                height: parseInt(p[2]) || 0,
                refreshRate: parseInt(p[3]) || 0,
                scale: parseFloat(p[4]) || 1.0,
                description: p.slice(5).join("|")
            });
        } }
        onExited: { root.monitors = root._monAccum.slice(); root._monAccum = []; }
    }
    Timer { interval: 10000; running: true; repeat: true; triggeredOnStart: true;
            onTriggered: { root._monAccum = []; monProc.running = true; } }
}
