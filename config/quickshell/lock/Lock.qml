import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Hyprland
import "root:/theme"
import "root:/osd"
// Namespaced — root:/island also defines a `Clock` type (island/Clock.qml,
// the small notch clock), which would otherwise collide with THIS
// directory's own lock/Clock.qml (the big flip-clock instantiated as
// `bigClock` below) and silently win the naming conflict. Confirmed the
// hard way: bigClock was rendering as the tiny AM/PM notch clock, not the
// intended one, the moment this import was added unqualified.
import "root:/island" as IslandKit

// QuickShell lock screen (replacement for hyprlock). A real ext-session-lock-v1
// client via WlSessionLock, one WlSessionLockSurface per monitor. Just the
// desktop-matching lock notch (lock/LockNotch.qml) over the LIVE desktop
// wallpaper (blurred) — no clock card, no media card, no weather. Clicking
// the notch (or Enter) starts a face scan; LockNotch morphs into the same
// Face ID ring / password bar the desktop uses (island/FaceIdRing.qml,
// island/AuthBar.qml's look), driven by this file's own PAM state machine
// below — see LockNotch.qml's header for why that's a separate engine from
// the desktop's polkit-based AuthState, not a shortcut.
//
// Lock from the outside with:  qs ipc call lock lock   (wired in shell.qml)
Scope {
    id: root

    // resolved live from the awww (swww-fork) daemon so the lock matches the desktop
    property string wallpaper: ""

    property bool locked: false
    // Notifications are held (straight to the history, no toasts) from the start of a lock until 1 s after the unlock
    // reveal has finished, so the notch stays idle while the desktop comes back. shell.qml binds this to Notifs.lockHold and
    // OsdState.lockHold (the volume / brightness popup is held the same way).
    property bool holdNotifs: false
    Timer { id: holdEnd; interval: 1000; onTriggered: root.holdNotifs = false }
    // idle | scanning | facefail | password | wrongpass | unlocking.
    // "facefail" is a brief held beat (matches AuthState's own
    // _faceFailTimer on the desktop) — a face-scan miss doesn't jump
    // straight to the password box, it shows the red sad-face first.
    property string status: "idle"
    property string pendingPw: ""
    property bool unlockFromPassword: false
    // Staged unlock (status "unlocking"): hold (face checkmark / lock-icon open) -> morph
    // (the notch resizes to the desktop notch, padlock crossfades to the clock) -> lift (the
    // lock fades away over the identical desktop notch) -> release.
    property string unlockPhase: ""

    // keeps the desktop's Howdy journal watcher (AuthState) from opening its
    // Face ID card for the lock's own scans
    Binding { target: IslandKit.AuthState; property: "lockActive"; value: root.locked }

    // ---- live wallpaper: ask the awww daemon what it's currently displaying ----
    Process {
        id: wallProc
        // awww reports the path it was last given; if that file has since been renamed or removed
        // (the wallpaper folder was reorganised), fall back to the saved wallpaper-prefs.txt, or
        // the lock would show no wallpaper at all, just the grain over black
        command: ["sh", "-c", "p=$(awww query 2>/dev/null | grep -oP 'image:\\s*\\K\\S.*' | head -1); [ -f \"$p\" ] || p=$(cat \"$HOME/.config/quickshell/wallpaper-prefs.txt\" 2>/dev/null); echo \"image: $p\""]
        running: true
        stdout: SplitParser {
            onRead: (line) => {
                var m = line.match(/image:\s*(\/.+?)\s*$/);
                if (m) root.wallpaper = "file://" + m[1];
            }
        }
    }

    // ---- smooth lock / unlock (Super+L and the power menu) ----
    // Super+L reaches the shell through a Hyprland global shortcut (hypr/modules/keybinds.lua):
    // no shell and no `qs ipc` process is spawned per press, which cost about 100 ms
    GlobalShortcut {
        appid: "hyprshell"
        name: "lock"
        description: "Lock the screen"
        onPressed: root.lockSmooth()
    }
    // lockSmooth() starts at once, with no screenshot and no wait: the veil (the lock's own look,
    // blurred and dimmed wallpaper with grain, on a click-through overlay above the windows and
    // below the notch) fades in over the LIVE desktop, as a whole: no moving edge (the author: discreet).
    // Only when it has closed is the session lock engaged, and the lock surfaces start already
    // closed (preVeiled), so there is no second animation and no gap. Automatic locks (hypridle
    // idle / lid / before sleep) stay immediate: lock first, and the lock surface plays its own
    // sweep. The unlock ends with the same veil, dissolving over the live windows from the notch.
    // veilT: 1 = fully veiled, 0 = gone.
    property bool veilOn: false
    property real veilT: 1
    property bool sweeping: false      // the pre-lock sweep is running (the machine is not locked yet)
    property bool preVeiled: false     // the lock was engaged after that sweep
    property real sweepU: 0
    function lockSmooth() {
        if (locked || sweeping) return;
        if (wallpaper === "") { doLock(false); return; }   // no wallpaper known yet: no veil, lock now
        revealAnim.stop();
        wallProc.running = true;           // refresh the wallpaper in case it changed
        holdEnd.stop(); holdNotifs = true;
        sweepU = 0; veilT = 0; veilOn = true; sweeping = true;
        sweepAnim.restart();
        sweepGuard.restart();
    }
    // stepped per frame with a capped step, so a slow first frame cannot skip the sweep
    FrameAnimation {
        id: sweepAnim
        onTriggered: {
            root.sweepU = Math.min(1, root.sweepU + Math.min(frameTime, 0.034) / 0.35);
            // ease-out: the change shows from the first frame, then settles; fully veiled a few frames before the lock engages
            root.veilT = root.sweepU >= 0.97 ? 1 : 1 - (1 - root.sweepU) * (1 - root.sweepU);
            if (root.sweepU >= 1) { stop(); sweepGuard.stop(); root.doLock(true); }
        }
    }
    // never leave the machine unlocked because the sweep stalled
    Timer { id: sweepGuard; interval: 1600; onTriggered: { sweepAnim.stop(); if (!root.locked) root.doLock(true); } }
    // After a swept lock the veil is NOT taken down: it stays fully veiled for the whole lock. While
    // the session is locked the compositor shows only the lock surfaces, sends no frame callbacks
    // to the veil, and Qt does not render another frame until one arrives, so the last frame the
    // veil committed is what the compositor shows at the release. If that were a half-faded or
    // cleared frame, the live window would be visible for a few frames before the veil came back
    // (the unlock flash). Left veiled, the frame sitting there at the release is the right one.
    property real revealU: 0
    // The unlock reveal is stepped per frame with a capped step (not a time-based animation), so
    // a slow frame (the lock surfaces being torn down) stretches it instead of making it jump,
    // and it has a linear part so motion is visible from the first frame
    FrameAnimation {
        id: revealAnim
        onTriggered: {
            root.revealU = Math.min(1, root.revealU + Math.min(frameTime, 0.034) / 0.42);
            root.veilT = (1 + Math.cos(Math.PI * root.revealU)) / 2;   // eased at both ends: the windows redraw under the first frames
            if (root.revealU >= 1) { stop(); root.veilT = 0; if (!root.locked) root.veilOn = false; holdEnd.restart(); }
        }
    }
    // The last unlock step: the big clock fades out (liftT) and the veil is mapped under the lock;
    // the release follows the moment the fade is done (no fixed wait), so nothing sits still
    property real liftU: 0
    readonly property real liftT: (1 - Math.cos(Math.PI * liftU)) / 2
    // veilMapped: the veil window is always mapped (warm, so a lock starts at once). The exception:
    // after a lock that was NOT swept (idle, lid, sleep) the veil has not drawn a frame for the
    // whole lock and cannot draw one under it (no frame callbacks), so its window is re-created at
    // the start of the lift, with the veiled state already set: a new window always draws its
    // first frame, and the lift gives it about 290 ms to do so before the release.
    property bool veilMapped: true
    Timer { id: veilRemap; interval: 30; onTriggered: root.veilMapped = true }
    function startLift() {
        liftU = 0; revealU = 0; veilT = 1; veilOn = true;
        if (!preVeiled) { veilMapped = false; veilRemap.restart(); }
        liftAnim.restart();
    }
    FrameAnimation {
        id: liftAnim
        onTriggered: {
            root.liftU = Math.min(1, root.liftU + Math.min(frameTime, 0.034) / 0.34);
            if (root.liftU >= 0.85) { stop(); root.releaseLock(); }   // the clock is about 93% gone by then; the rest of the fade would only be dead time
        }
    }
    function releaseLock() {
        if (!locked) return;
        unlockTimer.stop(); liftAnim.stop();
        locked = false;
        revealAnim.restart();         // the veil dissolves over the live windows, no wait: it covers them while they redraw
        unlockReset.restart();
    }

    function doLock(swept) {
        holdEnd.stop(); holdNotifs = true;
        if (!swept) {
            sweepAnim.stop(); sweepGuard.stop();
            revealAnim.stop(); liftAnim.stop(); veilOn = false;   // a re-lock right after an unlock
        }
        sweeping = false;
        liftU = 0;
        preVeiled = !!swept;
        status = "idle";
        pendingPw = "";
        unlockFromPassword = false;
        unlockTimer.stop();
        unlockPhase = "";
        wallProc.running = true;       // refresh in case the wallpaper changed
        locked = true;
    }
    function unlockNow() {
        console.log("[LOCKDBG] unlockNow status=" + status + " phase=" + unlockPhase + " fromPw=" + unlockFromPassword);
        // A second success (e.g. a late face match after the password already
        // worked) would re-derive unlockFromPassword as false and replay the
        // Face ID checkmark over the padlock animation.
        if (status === "unlocking") return;
        if (pwPam.active) pwPam.abort();
        if (facePam.active) facePam.abort();
        unlockFromPassword = status === "password" || status === "wrongpass";
        status = "unlocking";
        unlockPhase = "hold";
        unlockTimer.interval = unlockFromPassword ? 1300 : Theme.authHappyMs + 200;   // password: shrink, then padlock opens; face: eyes nod, then the notch expands (LockNotch faceExpand); both: desktop notch drains first
        unlockTimer.restart();
    }
    // hard escape hatch (qs ipc call lock unlock) — release immediately, no fade
    function forceUnlock() {
        sweepAnim.stop(); sweepGuard.stop(); revealAnim.stop(); liftAnim.stop();
        sweeping = false; preVeiled = false; veilOn = false;
        unlockTimer.stop();
        unlockPhase = "";
        locked = false;
        holdEnd.restart();            // no reveal on this path: the 1 s starts now
        status = "idle";
        pendingPw = "";
        unlockFromPassword = false;
        if (pwPam.active) pwPam.abort();
        if (facePam.active) facePam.abort();
    }
    Timer {
        id: unlockTimer
        onTriggered: {
            if (root.unlockPhase === "hold") {
                root.unlockPhase = "morph";   // the notch resizes to the desktop notch, padlock crossfades to the clock
                IslandKit.WorkspaceState.open = false;   // the weather view has no desktop twin (Super+W is the workspace glance there): back to the clock, no glitch on release. Battery stays: the desktop shows it too
                interval = 620;
                restart();
            } else if (root.unlockPhase === "morph") {
                root.unlockPhase = "lift";    // the clock fades out; the veil is mapped under the lock
                root.startLift();
                interval = 1200;              // guard only: liftAnim releases the lock when the fade is done
                restart();
            } else {
                root.releaseLock();           // guard
            }
        }
    }

    // The surfaces take a few frames to unmap, so the unlock state stays as it is until they
    // have (resetting it at once re-inflated the notch to its idle size on the last frames).
    Timer {
        id: unlockReset
        interval: 600
        onTriggered: if (!root.locked) {
            root.status = "idle";
            root.pendingPw = "";
            root.unlockFromPassword = false;
            root.unlockPhase = "";
            root.preVeiled = false;
        }
    }

    // ---- password authentication (PAM "login" — no howdy) ----
    PamContext {
        id: pwPam
        config: "login"
        onResponseRequiredChanged: {
            if (responseRequired && root.pendingPw.length > 0) { respond(root.pendingPw); root.pendingPw = ""; }
        }
        onCompleted: (res) => {
            console.log("[LOCKDBG] pwPam completed res=" + res + " status=" + root.status);
            if (res === PamResult.Success) root.unlockNow();
            else root.status = "wrongpass";
        }
    }

    // ---- face authentication (PAM "hyprlock" — howdy is `auth sufficient` there) ----
    PamContext {
        id: facePam
        config: "hyprlock"
        // a response prompt here means howdy did NOT match and PAM fell through to the
        // password include — treat that as a face failure and morph to the password box.
        onResponseRequiredChanged: {
            if (!responseRequired) return;
            root.faceFailed();
        }
        onCompleted: (res) => {
            console.log("[LOCKDBG] facePam completed res=" + res + " status=" + root.status);
            faceTimeout.stop();
            // abort() can't always stop howdy mid-scan, so a late match can still
            // report Success after typing took over — only honour it while the
            // face scan is still the active method.
            if (res === PamResult.Success && (root.status === "scanning" || root.status === "facefail")) root.unlockNow();
            else if (res !== PamResult.Success) root.faceFailed();
        }
        onError: root.faceFailed()         // howdy/PAM blew up — fall back to password too
    }

    // guarantees the user always reaches the password box, even if howdy hangs
    // (howdy itself caps detection at 2s; this is just a hang backstop)
    Timer {
        id: faceTimeout
        interval: 5000
        onTriggered: if (root.status === "scanning") root.faceFailed()
    }

    function faceFailed() {
        faceTimeout.stop();
        if (facePam.active) facePam.abort();
        if (root.status === "scanning") {
            root.status = "facefail";
            faceFailHold.restart();
        }
    }
    // same 1100ms hold as the desktop's AuthState._faceFailTimer, then falls
    // through to the password box.
    Timer {
        id: faceFailHold
        interval: 1100
        onTriggered: if (root.status === "facefail") root.status = "password"
    }

    // Type-to-jump (2026-10-05, LockNotch's requestPassword signal) —
    // the author: "if my face is too far from my laptop, I just want to start
    // typing and that should switch from Face ID to password, same as my
    // desktop setup." Same abort pattern as faceFailed() above, just
    // skipping straight to "password" instead of the facefail hold beat,
    // since typing is an explicit request to stop waiting on the scan.
    function typeToPassword() {
        if (root.status !== "scanning" && root.status !== "facefail") return;
        faceTimeout.stop();
        faceFailHold.stop();
        if (facePam.active) facePam.abort();
        root.status = "password";
    }

    function submitPassword(pw) {
        if (pwPam.active || pw.length === 0) return;
        root.pendingPw = pw;
        pwPam.start();
    }
    function startFace() {
        if (facePam.active) return;
        root.status = "scanning";
        faceTimeout.restart();
        facePam.start();
    }

    // Called from hypridle's after_sleep_cmd (config/hypr/hypridle.conf) —
    // the lock itself fires fine via before_sleep_cmd, but suspending right
    // after can cut off lockKeys' own fresh-lock focus grab mid-flight, or
    // the compositor just doesn't re-assert seat focus across the suspend
    // boundary since nothing else changes on wake (still locked, still
    // idle). Symptom: Enter/Space do nothing until a click reclaims focus,
    // but only right after waking — a manual lock/unlock afterward is fine
    // because THAT one isn't adjacent to a real suspend. This re-runs the
    // same reclaim burst independently of any property actually changing.
    property int wakeBurst: 0   // each surface's lockKeys re-runs its refocus burst when this bumps
    function reclaimFocus() {
        if (root.status !== "idle") return;
        wakeBurst++;
    }

    WlSessionLock {
        id: sessionLock
        locked: root.locked

        WlSessionLockSurface {
            id: surface
            color: "black"

            // Starts the entrance only once the backdrop has decoded (or a
            // fallback), so the slide-in doesn't run over the first heavy frames.
            property bool shown: root.preVeiled
            Timer { running: true; interval: 600; onTriggered: surface.shown = true }

            // Lock-in: the lock appears as the sharp wallpaper with the desktop notch's own
            // clock, then the notch seeps up into the bezel while the blur and dim ramp in,
            // and drops back out as the padlock notch. Waits for the surface's screen and the
            // focused monitor to be known: both arrive in the first ms after mapping and make
            // isFocused flap. forceReady keeps a missing focused monitor from leaving the
            // lock blank.
            property bool forceReady: false
            Timer { running: true; interval: 800; onTriggered: surface.forceReady = true }
            readonly property bool ready: shown && screen !== null
                                          && (IslandKit.IslandState.focusedScreenName !== "" || forceReady || root.preVeiled)
            // 0..1: how far the lock has closed in (the veil sweep, dim, grain and clock). Stepped per
            // frame with a capped step, not by a time-based animation: the first frames after the
            // surface maps are heavy (picture decode, layer allocation), and a clock-driven
            // animation spent most of its length inside that stall and then jumped
            property real lockInU: root.preVeiled ? 0.5 : 0   // after the veil the lock starts closed; 0.5 is where the clock begins to fade in
            readonly property real lockInT: (1 - Math.cos(Math.PI * lockInU)) / 2
            onReadyChanged: if (ready) lockInAnim.start()
            // unlock, last step: the big clock fades out (root.liftT) while the blur and dim stay; the
            // veil takes over at the release (see root.startLift)
            FrameAnimation {
                id: lockInAnim
                onTriggered: {
                    surface.lockInU = Math.min(1, surface.lockInU + Math.min(frameTime, 0.034) / 0.7);
                    if (surface.lockInU >= 1) stop();
                }
            }
            // the big clock arrives once the veil has mostly closed in (and leaves before the unlock reveal)
            // 0.7 s in all: the lock's look fades in over the first half, the clock over the second
            readonly property real fadeInT: { const u = Math.min(1, lockInU / 0.5); return u * (2 - u); }
            readonly property real clockA: { const u = Math.max(0, Math.min(1, (lockInU - 0.5) / 0.5)); return u * (2 - u) * (1 - root.liftT); }

            // Per-monitor focus hand-off (2026-10-04): only the focused
            // screen's lock surface shows the clock + notch; the other
            // shows wallpaper only. `screen` is this surface's own monitor,
            // auto-populated per instance (WlSessionLockSurface creates one
            // per connected output already — same mechanism island/
            // Island.qml's Variants-over-screens achieves explicitly for
            // the desktop notch). IslandState.focusedScreenName is that
            // same desktop multi-monitor singleton, reused as-is — monitor
            // focus tracking doesn't care whether the session is locked.
            readonly property bool isFocused: IslandKit.IslandState.focusedScreenName === (screen ? screen.name : "")
            // left-to-right monitor number, same sort island/Island.qml's
            // own screenIndex uses — what the notch shows while unfocused.
            readonly property int screenIndex: {
                if (!screen) return 1;
                const sorted = [...Quickshell.screens].sort((a, b) => a.x - b.x);
                return sorted.findIndex(s => s.name === screen.name) + 1;
            }
            // Same duration as the notch's own absorb drain (Theme.
            // islandAbsorbMs) — the author: "the clock fade out and fade in
            // should be the same speed as the notch disappearing."
            property real focusFadeT: isFocused ? 1 : 0
            // snaps until `ready`: its first value is the pre-focus 0 and animating up from
            // it faded the clock in late
            Behavior on focusFadeT { enabled: surface.ready; NumberAnimation { duration: Theme.islandAbsorbMs; easing.type: Easing.OutCubic } }

            // everything (wallpaper included) lives in `content`. Lock-in is instant (the
            // desktop is already under it, no fade from black); unlock fades the lock away over
            // the desktop. The notch does not move: by then it has resized to the desktop notch.
            // the rounded screen corners (the desktop's overlay window is hidden while locked)
            CornerCaps { anchors.fill: parent; z: 100 }

            Item {
                id: content
                anchors.fill: parent
                opacity: surface.ready ? 1 : 0

                // the wallpaper, blur, dim and grain, grouped so the lock clock can sample them as
                // its glass backdrop (the clock is a sibling of this item, so there is no loop)
                Item {
                id: backdropLayer
                anchors.fill: parent
                // ---- blurred live wallpaper + dim scrim ----
                Image {
                    id: wall
                    anchors.fill: parent
                    source: root.wallpaper
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: false   // decoded in the first frame: async left ~2 black frames before the lock showed
                    cache: true
                    visible: false
                    onStatusChanged: if (status === Image.Ready) surface.shown = true
                    Component.onCompleted: if (status === Image.Ready) surface.shown = true
                }
                // the sharp wallpaper the lock closes in over (automatic locks; after a sweep the
                // lock starts closed and these are never visible)
                MultiEffect {
                    anchors.fill: parent
                    source: wall
                    visible: surface.lockInT < 0.999 && !root.preVeiled
                    autoPaddingEnabled: false
                }

                // the lock's own look: blurred wallpaper, dim and grain. This is also what the
                // unlock veil (below) shows, so the two match
                Item {
                    id: lockLook
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    MultiEffect {
                        anchors.fill: parent
                        source: wall
                        blurEnabled: true
                        blur: 0.12          // light: the glass clock needs detail behind it to bend
                        blurMax: 24
                        autoPaddingEnabled: false
                    }
                    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.18) }
                    // subtle paper grain: a tiled noise texture (assets/grain.png, generated once
                    // with ImageMagick, not a live shader) so the background reads textured
                    // rather than a flat digital smear. Low opacity: felt, not seen.
                    Image {
                        anchors.fill: parent
                        source: "../assets/grain.png"
                        fillMode: Image.Tile
                        smooth: false
                        opacity: 0.07
                    }
                }
                // the lock's look fades in over the sharp desktop as a whole (veil.frag held at
                // progress 0: no moving edge)
                ShaderEffect {
                    anchors.fill: parent
                    property variant src: lockLook
                    property point origin: Qt.point(0.5, 0.0)
                    property real aspect: width / Math.max(1, height)
                    property real progress: 0
                    opacity: root.preVeiled ? 1 : surface.fadeInT
                    property real soft: 0.35
                    property real curve: 1.0
                    fragmentShader: "veil.frag.qsb"
                }
                }

                Item {
                    id: lockColumn
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    // flush to the bezel — exactly where the real desktop
                    // notch sits (Island.qml's own shape starts at y: 0 of
                    // its top-anchored PanelWindow). No floating gap.
                    readonly property int gap: 16
                    readonly property int bigClockGap: 100
                    width: 360
                    // sized for the TALLEST notch state (the auth tab, 91px),
                    // not just idle, same reasoning as LockNotchPreview.qml.
                    height: Theme.authTabH + bigClockGap + bigClock.implicitHeight

                    Item {
                        id: lockKeys
                        anchors.fill: parent
                        focus: root.status === "idle"
                        Component.onCompleted: forceActiveFocus()
                        onFocusChanged: if (!focus && root.status === "idle") forceActiveFocus()
                        Keys.onReturnPressed: if (root.status === "idle") root.startFace()
                        Keys.onEnterPressed:  if (root.status === "idle") root.startFace()
                        // a ringing alarm: Space snoozes it (instead of Face ID), Delete or Backspace stops it
                        Keys.onSpacePressed: if (root.status === "idle") { if (IslandKit.AlarmState.ringing) IslandKit.AlarmState.snooze(); else root.startFace(); }
                        // B/W (battery / weather glance) handled directly
                        // here, NOT via a Hyprland-level keybind — while
                        // WlSessionLock holds exclusive keyboard focus,
                        // whether an ordinary (non-hardware-media) compositor
                        // shortcut still gets a look at the keypress before
                        // it's routed to the focused client is uncertain
                        // (unlike XF86 media keys, which most compositors
                        // intercept specially regardless of focus — that's
                        // why those still use a plain `{locked=true}`
                        // Hyprland bind and work fine). Handling it right in
                        // the surface that already reliably owns the
                        // keypress sidesteps that uncertainty entirely and
                        // unifies with the same fix below for Enter/Space.
                        Keys.onPressed: (event) => {
                            if (root.status !== "idle") return;
                            if (IslandKit.AlarmState.ringing && (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace)) { IslandKit.AlarmState.stop(); event.accepted = true; }
                            else if (event.key === Qt.Key_B) { IslandKit.IslandState.toggleBaseBattery(); event.accepted = true; }
                            else if (event.key === Qt.Key_W) { IslandKit.WorkspaceState.toggle(); event.accepted = true; }
                        }

                        // `focus: root.status === "idle"` only re-asserts
                        // active focus when that BINDING'S VALUE changes —
                        // but doLock() sets status to "idle" on every lock,
                        // including when it was already "idle" from before
                        // (the common case: unlock, wait, lock again), so
                        // the freshly-remapped surface can come up without
                        // real active focus and Enter/Space/B/W silently do
                        // nothing until a click reclaims it. Re-assert
                        // repeatedly over a full second on every actual lock
                        // instead — same belt-and-suspenders pattern
                        // pwInput's own `refocus` Timer uses in
                        // LockNotch.qml, just a longer window since this is
                        // the very first focus grab for a freshly-mapped
                        // surface (pwInput's is a focus HANDOFF within an
                        // already-focused surface, an easier case).
                        Timer {
                            id: refocus
                            interval: 50; repeat: true
                            property int n: 0
                            running: root.locked && root.status === "idle"
                            onRunningChanged: if (running) n = 0
                            onTriggered: { lockKeys.forceActiveFocus(); if (++n >= 20) stop(); }
                        }
                        Connections {
                            target: root
                            function onWakeBurstChanged() { refocus.n = 0; refocus.restart(); }
                        }
                    }

                    // The lock notch — idle (lock icon + battery icon only), or
                    // morphed into the same Face ID ring / password bar the
                    // desktop uses. No media card, no weather, no separate auth
                    // deck — the author: "implement the exact notch and all of its
                    // features... on the lock screen." The big clock lives
                    // separately below it (the author: "the lock screen needs a
                    // clock... get rid of the notch clock").
                    LockNotch {
                        id: notch
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        status: root.status
                        unlockFromPassword: root.unlockFromPassword
                        unlockPhase: root.unlockPhase
                        passwordBusy: pwPam.active
                        isFocused: surface.isFocused
                        introGo: surface.ready
                        screenIndex: surface.screenIndex
                        onActivated: root.startFace()
                        onSubmitPassword: (pw) => root.submitPassword(pw)
                        onEditingStarted: if (root.status === "wrongpass") root.status = "password"
                        onRequestPassword: root.typeToPassword()
                    }

                    Clock {
                        id: bigClock
                        anchors.horizontalCenter: parent.horizontalCenter
                        // notch.bottom, not a fixed offset from notch.top —
                        // tracks the notch's LIVE height so the clock never
                        // clashes with it while morphed into the (taller)
                        // scan tab or password bar (the author: "make sure the
                        // clock and the animation don't clash").
                        anchors.top: notch.bottom
                        anchors.topMargin: lockColumn.bigClockGap
                        backdrop: backdropLayer
                        backdropLive: surface.lockInT < 1
                        // fades with monitor focus and the lock-in; no scale or bounce (the author: discreet)
                        opacity: surface.focusFadeT * surface.clockA
                    }
                    // a ringing alarm, under the clock: what it is and the keys that answer it
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: bigClock.bottom
                        anchors.topMargin: -50     // the clock's box has empty room under the digits
                        spacing: 6
                        opacity: IslandKit.AlarmState.ringing ? surface.focusFadeT * surface.clockA : 0
                        visible: opacity > 0.01
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: IslandKit.AlarmState.ringLabel
                            color: "#d9483f"
                            font.family: Theme.fontFamily; font.pixelSize: 22; font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Space to snooze  ·  Delete to stop"
                            color: "#ffffff"
                            font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }
    // The unlock veil (see veilOn above): on the Top layer, so above the windows and below the
    // notch (Overlay); the whole screen, so no seam at the top; click-through.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: veil
            required property ShellScreen modelData
            screen: modelData
            // always mapped, and its content always rendered (at an invisible opacity while idle):
            // creating the window and the first render of the blur used to cost about 250 ms, which
            // read as a pause between the shortcut and the lock animation. Click-through (empty
            // mask), so it takes no input and costs nothing while it does not change
            visible: root.veilMapped
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "qs-lock-veil"
            mask: Region { item: veilNone }
            Item { id: veilNone; width: 0; height: 0 }
            Item {
                id: veilContent
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Image {
                    id: veilWall
                    anchors.fill: parent
                    source: root.wallpaper     // kept loaded, so the sweep starts without a decode
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: false
                    cache: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: veilWall
                    blurEnabled: true
                    blur: 0.12          // as lockLook; constant: changing it per frame re-blurred the whole screen every frame
                    blurMax: 24
                    autoPaddingEnabled: false
                }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.18) }
                Image {
                    anchors.fill: parent
                    source: "../assets/grain.png"
                    fillMode: Image.Tile
                    smooth: false
                    opacity: 0.07
                }
            }
            // the veil fades as a whole (veil.frag held at progress 0: no moving edge)
            ShaderEffect {
                anchors.fill: parent
                property variant src: veilContent
                property point origin: Qt.point(0.5, 0.0)
                property real aspect: width / Math.max(1, height)
                property real progress: 0
                property real soft: 0.35
                property real curve: 1.0
                opacity: root.veilOn ? Math.max(0.004, root.veilT) : 0.004
                fragmentShader: "veil.frag.qsb"
            }
        }
    }
}
