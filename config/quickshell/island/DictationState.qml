import QtQuick
import Quickshell
import Quickshell.Io

// Handy dictation state for the notch's recording visual. Handy only offers a toggle command
// (Super+H runs `handy --toggle-transcription`), no status query, so this follows its log: the
// tray icon switches between recording / transcribing / idle, which is exactly the state we need.
// While recording it also reads the mic level (scripts/mic-level.py, a separate capture stream)
// to drive the waveform. One instance, created in shell.qml and handed to every Island.
Scope {
    id: root

    property string logPath: "__HOME__/.local/share/com.pais.handy/logs/handy.log"

    property string phase: "idle"      // idle | recording | processing
    readonly property bool active: phase !== "idle"

    readonly property int barCount: 11
    // newest level last, each 0..1
    property var levels: []

    function _resetLevels() {
        var a = [];
        for (var i = 0; i < barCount; i++) a.push(0);
        levels = a;
    }
    Component.onCompleted: _resetLevels()

    function _line(l) {
        var m = /tray apply: icon=resources\/(recording|transcribing|handy)\.png/.exec(l);
        if (!m) return;
        root.phase = m[1] === "recording" ? "recording" : m[1] === "transcribing" ? "processing" : "idle";
    }
    onPhaseChanged: {
        if (phase === "recording") _resetLevels();
        if (phase === "idle") { capT.stop(); aliveT.stop(); }
        else { capT.restart(); aliveT.restart(); }
    }

    // Safety: the state comes from text in Handy's log, so if Handy dies or hangs the closing
    // "idle" line never arrives. A hard cap (a recording can't be shown for more than 10 minutes,
    // processing for more than 2) and a check that Handy's process still exists force idle, which
    // also stops the mic reader.
    Timer { id: capT; interval: root.phase === "recording" ? 600000 : 120000; onTriggered: root.phase = "idle" }
    Timer { id: aliveT; interval: 10000; repeat: true; onTriggered: aliveP.running = true }
    Process {
        id: aliveP
        command: ["pgrep", "-x", "handy"]
        onExited: (code) => { if (code !== 0 && root.phase !== "idle") root.phase = "idle"; }
    }

    function _level(v) {
        if (isNaN(v)) return;
        var a = levels.slice(1);
        a.push(v);
        levels = a;
    }

    Process {
        command: ["tail", "-n", "0", "-F", root.logPath]
        running: true
        stdout: SplitParser { onRead: (line) => root._line(line) }
    }

    Process {
        command: ["python3", "-u", "__HOME__/hyprshell/scripts/mic-level.py"]
        running: root.phase === "recording"
        stdout: SplitParser { onRead: (line) => root._level(parseFloat(line)) }
    }
}
