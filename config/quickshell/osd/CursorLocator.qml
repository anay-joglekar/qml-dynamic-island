import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/theme"

// Full-screen overlay, permanently mapped (visible: true, never toggled).
//
// Root cause of the original bug, found via debug logging: a wlr-layer-shell
// surface's real size is negotiated asynchronously with the compositor —
// reading `root.width` the instant `visible` flips true showed 500x500 (a
// pre-negotiation placeholder), and only settled to the real 1440x900
// ~250ms later. Toggling `visible` on every trigger meant the glow's very
// first rendered frame was positioned against that still-500x500 window
// (which the compositor centers, since it's smaller than the screen — hence
// "appears near the bottom" and "not exactly on the cursor"), and only
// self-corrected a quarter of the way through the fade. Staying mapped
// permanently means the negotiation happens once, at startup, long before
// anyone triggers it — so by the time it's needed, the geometry is already
// settled and every glow renders in the right place from frame one.
//
// Purely visual: click-through, no keyboard focus, no exclusive zone.
//
// Per-screen (multi-monitor fix, 2026-10-05): CursorLocatorState.px/py come
// from `hyprctl cursorpos`, which reports GLOBAL/absolute compositor
// coordinates spanning every monitor, not coordinates local to whichever
// screen this window happens to render on. A single non-screen-aware window
// (what this was) only worked by coincidence, when the default screen
// happened to sit at logical x=0 — it broke the moment the monitor layout
// was pinned with DP-2 at 0x0 and eDP-1 at 1920x0 (config/hypr/modules/
// monitors.lua), since eDP-1's glow was then drawing at cursorpos's raw
// global X (e.g. ~2400) inside a ~1440-wide local window — nowhere near the
// visible cursor. Each screen's own instance now subtracts its own origin
// (modelData.x/y) first; only the screen the cursor's actually on ends up
// with in-bounds local coordinates, so only that one visibly renders.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: root
        required property ShellScreen modelData
        screen: modelData

        readonly property real localPx: CursorLocatorState.px - modelData.x
        readonly property real localPy: CursorLocatorState.py - modelData.y

        visible: true
        color: "transparent"
        // -1, not 0: per wlr-layer-shell, exclusiveZone 0 still confines this
        // surface to the region OUTSIDE other surfaces' reserved space (e.g. the
        // bar's own exclusiveZone: pillY + pillH = 42px at the top) — it doesn't
        // mean "ignore everyone else's reserved zones", which is what -1 means.
        // That 42px was exactly the vertical offset making the glow render below
        // the real cursor: confirmed empirically by screenshotting immediately
        // after a trigger and cropping around the known cursorpos.
        exclusiveZone: -1
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "qs-cursor-locator"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors { top: true; left: true }
        implicitWidth: screen ? screen.width : 1
        implicitHeight: screen ? screen.height : 1
        mask: Region {}   // click-through — purely visual, never eats input

        // Spotlight: everything dims in concentric rings and the clear core
        // zooms in smoothly onto the cursor, holds, then releases. No live
        // blur — one pre-rendered ring sprite (assets/spotlight.png: clear
        // core, three darkening bands, fully dark at its edge) is scaled, and
        // four plain rects dim everything outside the sprite's bounds, so the
        // whole effect is cheap textured quads.
        readonly property bool onScreen: localPx >= 0 && localPx < width && localPy >= 0 && localPy < height
        readonly property real diag: Math.sqrt(width * width + height * height)
        readonly property real maxDim: 0.62
        property real spotR: diag * 0.9   // sprite half-size; the clear core is ~20% of it
        property real dimT: 0

        Item {
            id: spot
            anchors.fill: parent
            opacity: (CursorLocatorState.shown && root.onScreen) ? root.dimT * root.maxDim : 0
            visible: opacity > 0.001

            readonly property real sx: Math.round(root.localPx - root.spotR)
            readonly property real sy: Math.round(root.localPy - root.spotR)
            readonly property real sw: Math.round(root.spotR * 2)

            Image {
                x: spot.sx; y: spot.sy; width: spot.sw; height: spot.sw
                source: "../assets/spotlight.png"
                smooth: true
            }
            // dim everything the sprite doesn't cover
            Rectangle { color: "black"; x: 0; y: 0; height: root.height
                        width: Math.max(0, spot.sx) }                                   // left
            Rectangle { color: "black"; y: 0; height: root.height
                        x: Math.min(root.width, spot.sx + spot.sw)
                        width: Math.max(0, root.width - Math.min(root.width, spot.sx + spot.sw)) }   // right
            Rectangle { color: "black"; y: 0
                        x: Math.max(0, spot.sx)
                        width: Math.max(0, Math.min(root.width, spot.sx + spot.sw) - Math.max(0, spot.sx))
                        height: Math.max(0, spot.sy) }                                  // top
            Rectangle { color: "black"
                        x: Math.max(0, spot.sx)
                        width: Math.max(0, Math.min(root.width, spot.sx + spot.sw) - Math.max(0, spot.sx))
                        y: Math.min(root.height, spot.sy + spot.sw)
                        height: Math.max(0, root.height - Math.min(root.height, spot.sy + spot.sw)) }   // bottom
        }

        // Intro: rings close in on the cursor and the dim fades up, then it
        // HOLDS indefinitely. Outro starts the moment CursorLocatorState sees
        // the cursor move (state.dismissing), fading out from wherever the
        // intro got to. No timer ends it.
        ParallelAnimation {
            id: introAnim
            running: CursorLocatorState.shown && !CursorLocatorState.dismissing
            NumberAnimation { target: root; property: "spotR"; from: root.diag * 0.9; to: 240
                              duration: 720; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "dimT"; from: 0; to: 1
                              duration: 650; easing.type: Easing.InOutSine }
        }
        ParallelAnimation {
            id: outroAnim
            running: CursorLocatorState.dismissing
            NumberAnimation { target: root; property: "spotR"; to: 360
                              duration: 520; easing.type: Easing.InOutSine }
            NumberAnimation { target: root; property: "dimT"; to: 0
                              duration: 520; easing.type: Easing.InOutSine }
            onFinished: CursorLocatorState.finish()
        }
    }
}
