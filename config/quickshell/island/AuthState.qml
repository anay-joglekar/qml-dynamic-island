pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import "root:/theme"

// Polkit agent + state for the island's `auth` mode (the Face ID card).
//
// Mirrors the real Quickshell AuthFlow lifecycle
// (/usr/src/debug/quickshell-git/.../services/polkit/flow.cpp):
//   • ONE AuthFlow object per polkit request — stable across retries.
//   • `authenticationFailed` fires on EVERY failed PAM session; polkit then
//     immediately starts a fresh session for the same identity (so Howdy would
//     re-run — the howdy-once PAM guard skips it once we raise the skip flag).
//   • `failed` is a sticky bool — do NOT watch it; use the signal.
//   • Howdy failing just falls PAM through to pam_unix → `isResponseRequired`;
//     there is no dedicated "face failed" event, so we treat the first prompt
//     of a request as "the face scan is done".
//
// scan/succeed/fail/toPassword/cancel/reset also drive IPC tests
// (`qs ipc call auth …`); the PAM-driving ones no-op without a live flow.
Singleton {
    id: root

    // idle → scanning → facefail → password   (any → success)
    property string phase: "idle"
    property bool   open:  false
    property int    pwCount: 0
    property bool   capsLockOn: false
    property string inputPrompt: "Password"
    property string statusMessage: ""
    property string actionLabel: "Authentication required"

    // Set by lock/Lock.qml while the session is locked: the lock screen runs
    // its own Howdy scan (and aborts it on type-to-jump), so the journal
    // watcher below must not open the desktop card for it.
    property bool lockActive: false

    signal passwordRejected()
    signal submitRequested()

    // ── internal state ────────────────────────────────────────────────
    property bool _submitted: false   // a password is in flight, awaiting the result
    property bool successFromPassword: false   // the success came from a typed password (not a face match)
    property bool _prompted:  false   // PAM has asked for input at least once this request
    property bool _rescan:    false   // user asked to re-run the face scan (Ctrl+R / button)

    readonly property var flow: agent.flow

    PolkitAgent {
        id: agent
        onAuthenticationRequestStarted: root._start()
        onFlowChanged: {
            // flow gone without success → the daemon dropped the request
            // (mid-success is handled by _finish() itself now, not here)
            if (!agent.flow && root.open) root._finish();
        }
    }

    Connections {
        target: agent.flow
        enabled: agent.flow !== null

        // NOT the primary success signal — confirmed via Quickshell's actual
        // C++ source (agentimpl.cpp + flow.cpp) that authenticationSucceeded
        // fires too late to be reliable. PolkitAgentImpl connects to
        // AuthFlow::isCompletedChanged (not authenticationSucceeded) and
        // synchronously nulls agent.flow the instant isCompleted flips true;
        // flow.cpp's completed() sets isCompleted/isSuccessful THEN calls
        // mRequest->complete() THEN finally emits authenticationSucceeded —
        // textually and causally after agent.flow is already null, so this
        // Connections block has already retargeted away from the (soon
        // deleteLater()'d) flow object by the time the signal fires. It
        // fires into nothing. Kept as a harmless backup in case some other
        // path ever does deliver it in time.
        function onAuthenticationSucceeded() { root._succeed(); }
        // The actual reliable trigger: isSuccessful's own change notification
        // fires as part of the SAME property-update group that sets it,
        // strictly before mRequest->complete()/the emit above even run.
        function onIsSuccessfulChanged() {
            if (agent.flow && agent.flow.isSuccessful) root._succeed();
        }
        // Belt-and-suspenders: isCompleted is the property PolkitAgentImpl
        // itself reacts to (its own isCompletedChanged connection is what
        // nulls agent.flow) — can't be fully certain from reading the
        // source alone whether it or isSuccessfulChanged's own notification
        // fires first relative to each other, so watch both; _succeed() is
        // idempotent enough to call twice.
        function onIsCompletedChanged() {
            if (agent.flow && agent.flow.isSuccessful) root._succeed();
        }

        function onAuthenticationFailed() {
            // a PAM session failed; polkit auto-starts another one.
            if (root._rescan) { root._rescan = false; return; }   // our forced-rescan junk submit
            // A multi-module PAM stack (Howdy's included) can plausibly
            // fire this as ordinary session teardown even once the OVERALL
            // request has already succeeded — this branch in particular
            // (neither _submitted nor _prompted true) is exactly the state
            // right after a clean face-scan success. No guard needed here
            // though: _finish() itself now refuses to run mid-success
            // regardless of caller — see its own comment.
            if (root._submitted || root._prompted) {
                root._submitted = false;
                root.passwordRejected();       // wrong password → shake, stay on the field
                root.pwCount = 0;
            } else {
                root._finish();                // failed before any prompt — nothing to fall back on
            }
        }

        // Polkit can plausibly fire this as part of tearing down a flow
        // that just SUCCEEDED (the request genuinely is over once it
        // succeeds) — no guard needed here though, _finish() itself now
        // refuses to run mid-success regardless of caller.
        function onAuthenticationRequestCancelled() {
            root._finish();
        }

        function onIsResponseRequiredChanged() {
            if (!agent.flow.isResponseRequired) return;
            root._rescan = false;
            _rescanReturn.stop();
            root.inputPrompt = agent.flow.inputPrompt || "Password";

            if (!root._prompted) {
                // first prompt of this request → the face scan is done. Raise the
                // skip flag so a follow-up PAM session (after a wrong password)
                // does NOT re-run Howdy, and show a brief "not recognised" beat.
                root._prompted = true;
                _raiseFlag();
                if (root.phase === "scanning") {
                    root.phase = "facefail";
                    _faceFailTimer.restart();
                    return;
                }
            }
            root.phase = "password";
        }

        function onSupplementaryMessageChanged() {
            root.statusMessage = agent.flow ? (agent.flow.supplementaryMessage || "") : "";
        }
    }

    Timer {
        id: _faceFailTimer
        interval: 1100
        onTriggered: {
            if (!root.open || root.phase !== "facefail") return;
            // a real flow still has a password fallback to fall to; the bare-sudo
            // path (no flow) doesn't — Howdy already gave its final answer, so
            // just close and let the terminal's own password prompt (if any) run.
            if (agent.flow) root.phase = "password";
            else root._finish();
        }
    }

    // ── Howdy syslog watcher (bare `sudo`, no polkit flow) ────────────
    // `fuser /dev/video2` can't see this: sudo's Howdy module opens the camera
    // as root, and reading another user's /proc/PID/fd entries needs root or
    // ptrace access — confirmed empirically (fuser as this user never once
    // detected the camera during a live root-owned Howdy scan). Howdy's own
    // pam.py logs plain syslog lines regardless, and those ARE readable via
    // journalctl as this user, so watch those instead of the device.
    Process {
        id: howdyLog
        command: ["journalctl", "-f", "-n", "0", "-q", "-o", "cat"]
        stdout: SplitParser {
            onRead: (line) => {
                if (line.indexOf("Attempting facial authentication for user") !== -1) {
                    if (!agent.flow && !root.open && !root.lockActive) {
                        root._start();
                        _noFlowWatchdog.restart();
                    }
                } else if (line.indexOf("Login approved") !== -1) {
                    if (!agent.flow && root.open && root.phase !== "success") root._succeed();
                } else if (line.indexOf("Failure,") !== -1) {
                    if (!agent.flow && root.open && root.phase === "scanning") {
                        root.phase = "facefail";
                        _faceFailTimer.restart();
                    }
                }
            }
        }
        onExited: running = true   // journalctl -f isn't meant to exit; restart if it ever does
        Component.onCompleted: running = true
    }

    // A scan that gets killed mid-way (e.g. aborted PAM) never logs
    // "Failure," or "Login approved", which would leave the card up forever.
    Timer {
        id: _noFlowWatchdog
        interval: 8000
        onTriggered: if (!agent.flow && root.open && root.phase !== "success") root._finish()
    }

    // ── howdy-once skip flag (see /etc/pam.d/polkit-1) ───────────────
    // polkit-agent-helper@.service runs with ProtectHome=yes, which makes
    // /home, /root AND /run/user/* invisible to it (and to pam_exec's children) —
    // confirmed via `systemd-run` with the same sandbox properties. So the flag
    // can't live under /run/user; /dev/shm is untouched by ProtectHome and still
    // writable by both sides.
    readonly property string _flagFile: "/dev/shm/howdy-skip"
    function _raiseFlag() { Quickshell.execDetached(["sh", "-c", ': > ' + _flagFile + ' 2>/dev/null']); }
    function _dropFlag()  { Quickshell.execDetached(["sh", "-c", 'rm -f ' + _flagFile + ' 2>/dev/null']); }

    // ── transitions ─────────────────────────────────────────────────
    function _start() {
        _closeTimer.stop(); _faceFailTimer.stop(); _rescanReturn.stop(); _rescanKick.stop();
        root.successFromPassword = false;
        root._submitted = false; root._prompted = false; root._rescan = false;
        root.pwCount = 0; root.statusMessage = "";
        _dropFlag();                    // fresh request → the face scan runs
        root.phase = "scanning";
        root.open  = true;
    }
    function _succeed() {
        // a repeat call would overwrite successFromPassword with false (_submitted
        // is already cleared) and flip the unlock animation back mid-flight
        if (root.phase === "success") return;
        _noFlowWatchdog.stop(); _faceFailTimer.stop(); _rescanReturn.stop(); _rescanKick.stop();
        root.successFromPassword = root._submitted;
        root._submitted = false; root._rescan = false;
        root.phase = "success";
        // face match: close as soon as the eyes' nod ends — the island then collapses to the notch
        // in one step. A typed password keeps the longer hold for the padlock-opening animation.
        _closeTimer.interval = root.successFromPassword ? 1400 : Theme.authHappyMs;
        _closeTimer.restart();
    }
    // The real bottleneck for tearing anything down — guarded here directly
    // rather than at each individual caller, so it's immune to ANY signal
    // that fires mid-success, known or not. Found 3 separate real,
    // previously-unguarded callers that could each cut the success
    // checkmark off (island/FaceIdRing.qml doesn't show it until +380ms
    // into the 1400ms window below): onAuthenticationRequestCancelled,
    // onAuthenticationFailed's fallback branch, and Island.qml's own
    // mode-switch side effect whenever anything else requested a mode
    // change — patching each individually as found is a losing game
    // against whatever 4th caller turns up next; this closes the door
    // for all of them at once. `_successClosing` is how the ONE
    // legitimate call — _closeTimer's own, right below — gets through
    // despite phase still reading "success" at that exact moment.
    property bool _successClosing: false
    function _finish() {
        if (root.phase === "success" && !root._successClosing) return;
        root._successClosing = false;
        _closeTimer.stop(); _faceFailTimer.stop(); _rescanReturn.stop(); _rescanKick.stop(); _noFlowWatchdog.stop();
        root._submitted = false; root._prompted = false; root._rescan = false;
        _dropFlag();
        root.open = false;
        Qt.callLater(function() { if (!root.open) root.phase = "idle"; });
    }
    Timer { id: _closeTimer; interval: 1400; onTriggered: { root._successClosing = true; root._finish(); } }

    // ── public / IPC surface ────────────────────────────────────────
    function submitPassword(pw) {
        if (root.phase === "success") return;   // flow is null after success; would hit the stand-in below
        if (agent.flow) {
            if (pw.length > 0 && agent.flow.isResponseRequired && !root._submitted) {
                root._submitted = true;
                agent.flow.submit(pw);
            }
            return;
        }
        // IPC test stand-in
        if (pw === "fail") { root.passwordRejected(); root.pwCount = 0; return; }
        _succeed();
    }

    // Re-run the face scan. PAM can't rewind mid-flow, so submit a junk response
    // (→ authenticationFailed → polkit spins up a fresh PAM session) with the
    // skip flag dropped, so Howdy runs on that new session. No faillock in the
    // polkit path, so the junk submit is harmless.
    function scan() {
        if (agent.flow) {
            if (!agent.flow.isResponseRequired) return;
            root._rescan = true;
            root._prompted = false;        // let the "not recognised" beat show again
            root.phase = "scanning";
            _dropFlag();
            _rescanKick.restart();
            _rescanReturn.restart();
            return;
        }
        _start();
    }
    Timer {
        id: _rescanKick
        interval: 220
        onTriggered: if (agent.flow && agent.flow.isResponseRequired) agent.flow.submit("__howdy_rescan__");
    }
    Timer {
        id: _rescanReturn
        interval: 4500
        onTriggered: {
            root._rescan = false;
            if (agent.flow && agent.flow.isResponseRequired && root.phase === "scanning") {
                root._prompted = true;
                root.phase = "password";
            }
        }
    }

    // Island.qml's requestMode() calls this unconditionally the moment ANY
    // other mode is requested while mode==="auth" — a notification landing,
    // an OSD volume/brightness press, Super+W, Super+Space, a media
    // auto-peek, Super+K, all of it, regardless of whether that other
    // mode's own transition even ends up going through afterward. That's
    // exactly the actual cause of the success checkmark getting cut off:
    // anything at all firing during the success window's own 1400ms
    // _closeTimer reaches here and kills the animation immediately, with no
    // phase check. The earlier onAuthenticationRequestCancelled guard
    // wasn't wrong, just addressed the wrong entry point — this one covers
    // every trigger uniformly. The underlying flow has nothing meaningful
    // left to cancel once it's already succeeded anyway.
    function cancel() {
        if (agent.flow) agent.flow.cancelAuthenticationRequest();
        _finish();   // no-ops mid-success — see _finish()'s own comment
    }
    function reset() { _finish(); root.inputPrompt = "Password"; }

    // show the password field now (type-to-jump). Only meaningful with a real
    // polkit flow behind it — a bare `sudo` (IR-camera-only, no agent.flow) has
    // no password conversation this card could actually submit to, so there's
    // no fallback for it: face-scan only, closes on its own once Howdy is done.
    function toPassword() {
        if (!agent.flow) return;
        _faceFailTimer.stop();
        root.open = true;
        root._prompted = true;
        _raiseFlag();   // past the face phase now — a retry must not re-run Howdy
        root.phase = "password";
    }

    // IPC test helpers — only fire without a live flow
    function succeed() { if (!agent.flow) _succeed(); }
    function fail()    { if (!agent.flow) { root.open = true; root.phase = "facefail"; _faceFailTimer.restart(); } }
}
