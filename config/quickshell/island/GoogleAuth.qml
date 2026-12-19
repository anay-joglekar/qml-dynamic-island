pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/theme"

// The Google sign-in behind the calendar and the tasks. scripts' gcontrol.py answers {"error":"auth"} when Google no longer accepts
// the saved sign-in (revoked, expired, password changed) instead of an empty list; the calendar and tasks pass every answer to
// report(), and while `needed` is set the calendar panel turns into a "Sign in again" button (island/GoogleSignIn.qml). signIn()
// runs gcontrol's own sign-in in the background (it opens the browser and waits for the approval on 127.0.0.1:8765); the token
// files are only ever touched by gcontrol.py. A network failure is not a sign-in problem and never sets `needed`.
Singleton {
    id: root

    readonly property string account: "school"
    readonly property string python: "__HOME__/.config/gcontrol/venv/bin/python"
    readonly property string gcontrol: "__HOME__/.config/gcontrol/gcontrol.py"
    readonly property string command: python + " " + gcontrol + " auth " + account      // as it would be typed

    // the panel while it is just the button: the height of the clock notch, as wide as its bold word needs
    readonly property real panelW: 118
    readonly property real panelH: Theme.notchH

    property bool needed: false
    property string phase: ""            // "" ask | "waiting" for the approval in the browser | "failed" it did not finish
    property string url: ""              // the approval link, once the sign-in has printed it

    // a preview of the pill that real answers do not clear (testing only: `qs ipc call calendar authpreview true` / `false`)
    property bool preview: false
    function setPreview(on) { preview = on; needed = on; if (!on) phase = ""; }

    // every read answer comes through here: a list means the sign-in works; the auth error asks for a new one
    function report(answer) {
        if (preview) return;
        if (Array.isArray(answer)) { if (phase !== "waiting") needed = false; return; }
        if (answer && answer.error === "auth") needed = true;
    }

    function signIn() {
        if (proc.running) return;
        url = ""; phase = "waiting";
        proc.running = true;
    }
    function cancel() { if (proc.running) proc.running = false; phase = ""; }
    function copyCommand() { Quickshell.execDetached(["wl-copy", command]); }
    function copyUrl() { if (url !== "") Quickshell.execDetached(["wl-copy", url]); }

    Process {
        id: proc
        command: [root.python, root.gcontrol, "auth", root.account]
        stdout: SplitParser {
            onRead: (line) => { const m = /visit:\s*(\S+)/.exec(line); if (m) root.url = m[1]; }
        }
        onExited: (code) => {
            if (root.phase === "") return;                       // cancelled
            if (code === 0) {
                root.phase = ""; root.needed = false;
                CalendarState.refresh(); TasksState.refresh();
            } else root.phase = "failed";
        }
    }
}
