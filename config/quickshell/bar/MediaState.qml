pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Hyprland
import Quickshell.Io
import "root:/theme"

// Media state for the bar's media-player morph. Wraps MPRIS (player pick +
// controls) and owns the morph mode:
//   shown    = the collapsed play/pause button is present on the bar
//   expanded = the workspace pill is morphed into the full media player
//   pinned   = held open by Super+P
// The button auto-hides after 60s of NO playback (paused/stopped); the shortcut
// brings it back. When something starts playing the notch signals it (`signalOn`, a few seconds).
Singleton {
    id: root

    // Every MPRIS player on the session bus: browsers, native apps, KDE Connect devices. Only the
    // ones that have something to control (playing, or a track loaded) count as sources: an idle
    // player with no track (an empty browser instance, a phone with nothing open) would only add
    // an empty stop to the cycle.
    readonly property var players: Mpris.players.values
    // A browser-engine session (a Chromium or Brave one) is not always a source of its own: Spotify's
    // desktop app runs Chromium inside it, and that Chromium reports the same track over MPRIS as a
    // second player. Such a mirror is dropped, keeping the native app, so the player shows one source
    // and the controls never land on the mirror. Same source = same title, artist and length.
    function _isEngine(p) {
        var k = (String(p.identity) + " " + String(p.dbusName)).toLowerCase();
        return k.indexOf("chromium") >= 0 || k.indexOf("chrome") >= 0 || k.indexOf("brave") >= 0 || k.indexOf("firefox") >= 0;
    }
    function _sameTrack(a, b) {
        var sameLen = Math.abs((a.length || 0) - (b.length || 0)) < 1.5;
        if (!sameLen) return false;
        if (String(a.trackTitle).length > 0 && String(a.trackTitle) === String(b.trackTitle)
            && String(a.trackArtist) === String(b.trackArtist)) return true;
        // Spotify's embedded Chromium reports its page title instead of the track: "Spotify - Web
        // Player: ..." while paused, "Track • Artist" while playing, and never an artist of its own.
        // So an engine player and a native one with the same length are the same source when the
        // engine's title names the native app or contains the native app's track title.
        var ae = root._isEngine(a), be = root._isEngine(b);
        if (ae === be || (a.length || 0) <= 0) return false;
        var e = ae ? a : b, n = ae ? b : a;
        var et = String(e.trackTitle).toLowerCase();
        var id = String(n.identity).toLowerCase(), nt = String(n.trackTitle).toLowerCase();
        return (id.length > 0 && et.indexOf(id) >= 0) || (nt.length > 0 && et.indexOf(nt) >= 0);
    }

    readonly property var usable: {
        var base = root.players.filter(function (p) { return p.isPlaying || String(p.trackTitle).length > 0; });
        return base.filter(function (p, i) {
            for (var j = 0; j < base.length; ++j) {
                if (j === i || !root._sameTrack(p, base[j])) continue;
                var pe = root._isEngine(p), qe = root._isEngine(base[j]);
                if (pe && !qe) return false;               // keep the native app, drop the engine mirror
                if (pe === qe && j < i) return false;      // otherwise keep the first
            }
            return true;
        });
    }
    readonly property int count: usable.length

    // Up/Down (while the player is pinned, see keybinds.lua's mediaplayer submap) cycle which source
    // `player` shows. The pick is the player itself, not an index, so a source appearing or going
    // away while the player is open does not move the selection. null means "auto": the playing
    // one, else the first.
    property var selectedPlayer: null
    readonly property var player: {
        var ps = root.usable;
        if (root.selectedPlayer && ps.indexOf(root.selectedPlayer) >= 0) return root.selectedPlayer;
        for (var i = 0; i < ps.length; ++i) if (ps[i].isPlaying) return ps[i];
        return ps.length ? ps[0] : null;
    }
    // 0-based position of the shown source among the usable ones (-1 when there is none)
    readonly property int index: root.player ? root.usable.indexOf(root.player) : -1

    function selectNext() {
        if (count < 2) return;
        selectedPlayer = usable[(index + 1) % count];
    }
    function selectPrevious() {
        if (count < 2) return;
        selectedPlayer = usable[(index - 1 + count) % count];
    }
    readonly property bool active: player !== null
        && (String(player.trackTitle).length > 0 || player.isPlaying)
    readonly property bool isPlaying: player ? player.isPlaying : false
    // Source app name (e.g. "Brave", "Spotify", "Stremio") rather than the
    // track title — one name per source regardless of what's playing.
    readonly property string title: {
        if (!player) return "";
        return player.identity || player.trackTitle || "";
    }
    // Track/video art — MPRIS gives this regardless of source (browser tab or
    // native app), unlike identity which just says "Brave" for every website.
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""

    function playPause() { if (player) player.togglePlaying(); }
    function next() { if (player) player.next(); }
    function previous() { if (player) player.previous(); }

    // app-icon key for the badges and the new-playback signal. MPRIS desktopEntry is the exact icon
    // name when present ("spotify"); browsers often omit it and report a display name instead
    // ("Brave Origin"), so known ones are classified, else the identity's first token.
    readonly property string appKey: {
        if (!player) return "";
        var de = String(player.desktopEntry || "");
        if (de.length) return de;
        var id = String(player.identity || "").toLowerCase();
        if (id.indexOf("brave") >= 0)    return "brave";
        if (id.indexOf("chromium") >= 0) return "chromium";
        if (id.indexOf("chrome") >= 0)   return "google-chrome";
        if (id.indexOf("firefox") >= 0)  return "firefox";
        if (id.indexOf("spotify") >= 0)  return "spotify";
        if (id.indexOf("mpv") >= 0)      return "mpv";
        if (id.indexOf("vlc") >= 0)      return "vlc";
        return id.split(/[\s.]+/)[0] || "";
    }

    // Clicking the art goes to the source: its window is focused (Hyprland switches to that window's
    // workspace, on whichever monitor it is) and the player closes. The window is found by app class
    // (the MPRIS desktop entry, the app key, or the identity's first word) among `hyprctl clients`,
    // preferring one whose title holds the track title, which picks the right browser window when
    // there are several. A browser's tab cannot be told apart from outside: the window comes forward,
    // not the tab. Sources with no window (a phone over KDE Connect) do nothing.
    Process {
        id: winProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector { onStreamFinished: root._focusFrom(text) }
    }
    property string _winAction: "focus"       // what to do with the window once found: "focus" or "pip"
    function openSource() { if (player && !winProc.running) { _winAction = "focus"; winProc.running = true; } }

    // Picture-in-Picture for a browser source: the browser has no command another program can send,
    // so the window is brought forward and the browser's own PiP shortcut is typed into it with wtype:
    // Firefox's built-in Ctrl+Shift+], or Alt+P for Chromium-based browsers, which needs Google's
    // "Picture-in-Picture Extension" installed (that is the shortcut it registers). It acts on the
    // browser's active tab, so a playing background tab will not pop out.
    readonly property bool isBrowser: player ? _isEngine(player) : false
    readonly property bool isFirefox: isBrowser && (String(player.identity) + String(player.dbusName)).toLowerCase().indexOf("firefox") >= 0
    function pictureInPicture() { if (isBrowser && !winProc.running) { _winAction = "pip"; winProc.running = true; } }
    Timer {
        id: pipKeysT
        interval: 350       // after the window has focus, and the key mode has been left
        onTriggered: Quickshell.execDetached(root.isFirefox
            ? ["wtype", "-M", "ctrl", "-M", "shift", "-k", "bracketright", "-m", "shift", "-m", "ctrl"]
            : ["wtype", "-M", "alt", "-k", "p", "-m", "alt"])
    }
    function _focusFrom(txt) {
        var cs;
        try { cs = JSON.parse(txt); } catch (e) { return; }
        var p = player;
        if (!p) return;
        var keys = [String(p.desktopEntry || ""), appKey, String(p.identity || "").split(/[\s.]+/)[0]]
            .map(function (k) { return k.toLowerCase(); }).filter(function (k) { return k.length > 1; });
        var title = String(p.trackTitle || "").toLowerCase();
        var best = null, bestScore = 0;
        cs.forEach(function (c) {
            var cls = String(c.class || "").toLowerCase();
            if (!keys.some(function (k) { return cls.indexOf(k) >= 0 || (cls.length > 2 && k.indexOf(cls) >= 0); })) return;
            var score = 1 + ((title.length > 0 && String(c.title || "").toLowerCase().indexOf(title) >= 0) ? 2 : 0);
            if (score > bestScore) { best = c; bestScore = score; }
        });
        if (!best) return;
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "address:' + best.address + '" })']);
        if (_winAction === "pip") pipKeysT.restart();
        close();
    }

    // The accent colour of the art, for the visualiser (the notch's and the expanded player's; scripts/art-color.py, read whenever the
    // art changes). The dominant vivid colour of the cover; while the art is grey, missing or not read yet, red for the first
    // player and white for the others.
    property string artAccent: ""                        // the cover's colour from the script; "" when it has none
    // With no cover colour only the FIRST media player is red; any other is white. Follows the shown player at once.
    readonly property color artFallback: root.index === 0 ? "#d9483f" : "#ffffff"
    readonly property color artColor: artAccent !== "" ? artAccent : artFallback
    Process {
        id: artProc
        property string url: ""
        stdout: StdioCollector {
            onStreamFinished: {
                var t = text.trim();
                if (artProc.url === root.artUrl) root.artAccent = /^#[0-9a-f]{6}$/.test(t) ? t : "";
            }
        }
    }
    function refreshArtColor() {
        if (artUrl === "") { artAccent = ""; return; }
        artProc.running = false;
        artProc.url = artUrl;
        artProc.command = ["python3", "__HOME__/hyprshell/scripts/art-color.py", artUrl];
        artProc.running = true;
    }
    onArtUrlChanged: refreshArtColor()

    // The link to what is playing (MPRIS xesam:url): the Spotify track page, the browser tab's page.
    // Only web links count; players that report a file path or nothing have no link to copy.
    readonly property string trackUrl: {
        var m = player ? player.metadata : null;
        var u = m ? String(m["xesam:url"] || "") : "";
        return /^https?:\/\//.test(u) ? u : "";
    }
    // true for a moment after a copy, so the views can say so
    property bool copied: false
    Timer { id: copiedT; interval: 1600; onTriggered: root.copied = false }
    function copyLink() {
        if (!trackUrl) return;
        Quickshell.execDetached(["wl-copy", "--", trackUrl]);
        copied = true; copiedT.restart();
    }

    // ---- morph / visibility state ---------------------------------------
    property bool shown: false           // collapsed button present
    property bool expanded: false        // morphed to the full player
    property bool pinned: false          // held open by the shortcut

    property bool _wasPlaying: false

    onActiveChanged: {
        if (active) {
            shown = true;
            if (isPlaying) hideT.stop(); else hideT.restart();   // paused on appear → arm 60s hide
        } else if (!pinned) {
            // nothing left to show. A player the user pinned open stays open, saying "Nothing is playing"
            shown = false; expanded = false; signalOn = false;
            hideT.stop(); peekT.stop(); sigT.stop();
        }
    }
    onIsPlayingChanged: {
        if (isPlaying) {
            shown = true; hideT.stop();
            // playback started (not a new track): the notch signals it, it does not open the player
            if (!_wasPlaying && !pinned && !expanded) { signalOn = true; sigT.restart(); }
        } else {
            signalOn = false; sigT.stop();
            hideT.restart();                                         // stopped → 60s then hide
        }
        _wasPlaying = isPlaying;
    }

    Timer { id: peekT; interval: 4000;  onTriggered: if (!root.pinned) root.expanded = false }

    // The new-playback signal: for a few seconds after something starts playing, the base notch
    // widens to show the playing app's icon and a live visualiser (island/Island.qml's bloom).
    // Not shown when the player is already open or pinned.
    property bool signalOn: false
    Timer { id: sigT; interval: 3200; onTriggered: root.signalOn = false }

    // The visualiser's data: six band levels (0..1) of what the SHOWN player is playing (its own audio stream, matched by the names
    // below; the whole output only when no stream matches), from scripts/sink-level.py, read only while a track plays and the signal
    // or the player is on screen. It starts again when another player is shown. `levelsLive` is
    // false until the first reading (and when the capture is not available), so the views fall back
    // to an animated pattern instead of flat bars.
    readonly property bool captureOn: isPlaying && (signalOn || expanded)
    property var levels: [0, 0, 0, 0, 0, 0]
    property bool levelsLive: false
    // the shown player's names, to find its audio stream: identity, desktop entry, app key, and the MPRIS name without "instanceNNN"
    readonly property var captureKeys: player ? [String(player.identity || ""), String(player.desktopEntry || ""), appKey,
        String(player.dbusName || "").replace(/^org\.mpris\.MediaPlayer2\./, "").replace(/\.instance\d+$/, "")].filter(function (k) { return k !== ""; }) : []
    readonly property string captureKey: captureKeys.join("|")
    property bool _recapture: false                      // the capture is off for a moment so it starts again with the new player's names
    onCaptureKeyChanged: { if (levelProc.running) { _recapture = true; recaptureT.restart(); } }
    Timer { id: recaptureT; interval: 120; onTriggered: root._recapture = false }
    Process {
        id: levelProc
        command: ["python3", "-u", "__HOME__/hyprshell/scripts/sink-level.py"].concat(root.captureKeys)
        running: root.captureOn && !root._recapture
        stdout: SplitParser {
            onRead: (line) => {
                var v = line.trim().split(" ").map(parseFloat);
                if (v.length !== 6 || v.some(isNaN)) return;
                root.levels = v;
                root.levelsLive = true;
            }
        }
        onRunningChanged: if (!running) { root.levelsLive = false; root.levels = [0, 0, 0, 0, 0, 0]; }
    }
    Timer { id: hideT; interval: 60000; onTriggered: if (!root.pinned) { root.shown = false; root.expanded = false } }

    // a manual player pick (Up/Down) is scoped to one open toast — back to
    // auto once it closes, so reopening always starts on the most relevant one
    onExpandedChanged: { if (expanded) { signalOn = false; sigT.stop(); } else { selectedPlayer = null; outputsOpen = false; } }

    // The expanded player (artist, seek bar, corner buttons). Enter in the media key mode, or a
    // click on the art, toggles it; it only exists while the player is open.
    readonly property bool big: expanded      // the player is always the full panel; kept as a name for the views and the art-colour / device reads
    onBigChanged: { if (!big) outputsOpen = false; else refreshSinks(); refreshArtColor(); }   // the device list is read ahead, so opening it is not a pop-in

    // The height of the expanded player. With a list open it wraps the list: top margin, the rows
    // (up to three, 22 px each with 3 px between), a gap, then the transport row, which keeps the
    // distance to the bottom edge it has in the normal layout (controlsY = height - 25). MediaPanel
    // lays out from the same numbers, so shrinking to two rows or one wraps them exactly.
    readonly property bool listOpen: outputsOpen
    readonly property int listRows: Math.max(1, Math.min(3, sinks.length))
    readonly property real listBlockH: listRows * 22 + (listRows - 1) * 3
    readonly property real panelH: listOpen ? 8 + listBlockH + 22 + 25 : Theme.mediaPanelH

    // seek bar and shuffle, both only where the source supports them (a browser tab usually cannot shuffle)
    function seekTo(secs) { if (player && player.canSeek && player.positionSupported) player.position = secs; }
    function toggleShuffle() { if (player && player.shuffleSupported) player.shuffle = !player.shuffle; }
    readonly property bool canShuffle: player ? player.shuffleSupported : false
    readonly property bool shuffleOn: canShuffle && player.shuffle

    // The right corner button: a list of the audio output devices (speakers, headphones, Bluetooth ...)
    // with the current one marked; picking one makes it the default and moves the running streams to
    // it. `sinks` is [{ name, desc }], read with pactl whenever the list is opened.
    property var sinks: []
    property string defaultSink: ""
    property bool outputsOpen: false
    // keyboard cursor in the list: which device Enter would pick; starts on the current one
    property int outputCursor: 0
    function _cursorToDefault() {
        for (var i = 0; i < sinks.length; ++i) if (sinks[i].name === defaultSink) { outputCursor = i; return; }
        outputCursor = 0;
    }
    function toggleOutputs() {
        if (!big) return;
        outputsOpen = !outputsOpen;
        if (outputsOpen) { refreshSinks(); _cursorToDefault(); }
    }
    function outputMove(d) { var n = sinks.length; if (n > 0) outputCursor = (outputCursor + d + n) % n; }

    // The media key mode (keybinds.lua). Tab / Shift+Tab pick a button: 1 copy link, 2 shuffle (Picture-in-Picture for a
    // browser), 3 audio output; Enter does it. With the output list open, Up / Down move through the devices and Enter
    // picks the one under the cursor (the current one just closes it); Tab leaves the list for the next button.
    property int btnSel: 0               // 0: none picked
    function _usable(i) { return i === 1 ? trackUrl.length > 0 : i === 2 ? isBrowser || canShuffle : i === 3; }
    readonly property int btnShown: _usable(btnSel) ? btnSel : 0        // a pick the shown source cannot do is not drawn
    function btnTab(d) {
        outputsOpen = false;
        var i = btnSel === 0 && d < 0 ? 4 : btnSel;
        for (var n = 0; n < 3; ++n) {
            i = ((i - 1 + d + 3) % 3) + 1;
            if (_usable(i)) { btnSel = i; return; }
        }
    }
    function keyUp()   { if (outputsOpen) outputMove(-1); }
    function keyDown() { if (outputsOpen) outputMove(1); }
    function keyConfirm() {
        if (outputsOpen) { if (sinks.length > 0) pickOutput(sinks[Math.min(outputCursor, sinks.length - 1)].name); }
        else if (btnShown === 1) copyLink();
        else if (btnShown === 2) { if (isBrowser) pictureInPicture(); else toggleShuffle(); }
        else if (btnShown === 3) toggleOutputs();
    }
    Process {
        id: sinkProc
        command: ["sh", "-c", `pactl get-default-sink; pactl list sinks | awk '$1=="Name:" {n=$2} /^[ \t]*Description:/ {sub(/^[ \t]*Description: /, ""); print n "\t" $0}'`]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.split("\n").filter(function (l) { return l.length > 0; });
                root.defaultSink = lines.length ? lines[0] : "";
                root.sinks = lines.slice(1).map(function (l) { var f = l.split("\t"); return { name: f[0], desc: f.slice(1).join(" ") }; });
                if (root.outputCursor >= root.sinks.length) root.outputCursor = Math.max(0, root.sinks.length - 1);
            }
        }
    }
    function refreshSinks() { if (!sinkProc.running) sinkProc.running = true; }
    Process { id: setSinkProc; onExited: root.refreshSinks() }
    function pickOutput(name) {
        outputsOpen = false;
        defaultSink = name;                    // show the choice at once; refreshSinks confirms it
        setSinkProc.command = ["sh", "-c", `pactl set-default-sink "$1"; for i in $(pactl list short sink-inputs | cut -f1); do pactl move-sink-input "$i" "$1"; done`, "sh", name];
        setSinkProc.running = true;
    }

    // Super+P — reappear (if hidden) + pin open / collapse
    function toggle() {
        shown = true;
        pinned = !pinned;
        expanded = pinned;
        if (pinned) { peekT.stop(); hideT.stop(); }
        else if (!isPlaying) hideT.restart();   // collapsed + paused → re-arm hide
    }

    // Force-closed from outside (shell.qml's click-away/Esc scrim dismissing
    // the island's "media" mode some way other than re-pressing Super+P).
    // Unpinning here — not just fading the island's own mode away — is what
    // actually resets the Hyprland "mediaplayer" submap (see onPinnedChanged
    // below); skipping this left pinned stuck true and the submap stuck
    // entered, eating Space/Super+Enter/etc. globally until qs restarted.
    function close() {
        if (!pinned) return;
        pinned = false;
        expanded = false;
        if (!isPlaying) hideT.restart();
    }

    // Enter / exit the Hyprland "mediaplayer" submap in lock-step with pin state
    // so space/arrows are captured exactly while the player is explicitly open.
    onPinnedChanged: {
        btnSel = 0;
        Quickshell.execDetached(["hyprctl", "dispatch", pinned ? "hl.dsp.submap('mediaplayer')" : "hl.dsp.submap('reset')"]);
    }

    // The keys of the mediaplayer submap arrive as Hyprland global shortcuts (keybinds.lua), so a
    // press goes straight into the shell and acts on the source the player shows. They used to run
    // plain `playerctl`, which acts on the first player it finds, not the one on screen.
    GlobalShortcut { appid: "hyprshell"; name: "media_playpause";   description: "Media: play / pause";        onPressed: root.playPause() }
    GlobalShortcut { appid: "hyprshell"; name: "media_next";        description: "Media: next track";          onPressed: root.next() }
    GlobalShortcut { appid: "hyprshell"; name: "media_prev";        description: "Media: previous track";      onPressed: root.previous() }
    GlobalShortcut { appid: "hyprshell"; name: "media_source_next"; description: "Media: next source";         onPressed: root.selectNext() }
    GlobalShortcut { appid: "hyprshell"; name: "media_source_prev"; description: "Media: previous source";     onPressed: root.selectPrevious() }
    GlobalShortcut { appid: "hyprshell"; name: "media_tab";         description: "Media: next button";          onPressed: root.btnTab(1) }
    GlobalShortcut { appid: "hyprshell"; name: "media_backtab";     description: "Media: previous button";      onPressed: root.btnTab(-1) }
    GlobalShortcut { appid: "hyprshell"; name: "media_up";          description: "Media: output list up";       onPressed: root.keyUp() }
    GlobalShortcut { appid: "hyprshell"; name: "media_down";        description: "Media: output list down";     onPressed: root.keyDown() }
    GlobalShortcut { appid: "hyprshell"; name: "media_confirm";     description: "Media: do the picked button"; onPressed: root.keyConfirm() }
}
