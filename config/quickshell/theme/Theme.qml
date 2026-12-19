pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Central design tokens. All color properties are reactive — bound to the
// active palette (_pal). Switching themes updates every binding in the shell
// in a single frame. Palette choice is persisted to theme-prefs.json.
Singleton {
    id: root

    // ── Active theme name (persisted) ─────────────────────────────────────
    property string currentTheme: "monochrome"

    // ── All theme palettes ────────────────────────────────────────────────
    // Each entry must define the same keys so color tokens never go null.
    readonly property var themes: ({
        "monochrome": {
            label: "Monochrome",
            bg0: "#121212", bg1: "#1e1e1e", bg2: "#2a2a2a", bg3: "#333333", bg4: "#444444",
            // Neutral greys (the old fg1-fg3 carried a blue tint) and white accents (the author,
            // 2026-11-22: "all the accents white, same as the SVGs, no blue-grey like the media
            // player") — prompt/blue/cyan/purple/orange all draw as plain white now.
            fg0: "#e6e6e6", fg1: "#bdbdbd", fg2: "#8c8c8c", fg3: "#585858",
            prompt:  "#ffffff",
            success: "#a5b0a0",
            warning: "#b0ada0",
            danger:  "#b0a0a5",
            orange:  "#ffffff", cyan: "#ffffff", blue: "#ffffff", purple: "#ffffff",
        },
        "tokyonight": {
            label: "Tokyo Night",
            bg0: "#1a1b26", bg1: "#1f2335", bg2: "#24283b", bg3: "#2f3549", bg4: "#3b4261",
            fg0: "#c0caf5", fg1: "#a9b1d6", fg2: "#565f89", fg3: "#3b4261",
            prompt:  "#7aa2f7",
            success: "#9ece6a",
            warning: "#e0af68",
            danger:  "#f7768e",
            orange:  "#ff9e64", cyan: "#7dcfff", blue: "#7aa2f7", purple: "#bb9af7",
        },
        "catppuccin": {
            label: "Catppuccin",
            bg0: "#1e1e2e", bg1: "#181825", bg2: "#313244", bg3: "#45475a", bg4: "#585b70",
            fg0: "#cdd6f4", fg1: "#bac2de", fg2: "#6c7086", fg3: "#45475a",
            prompt:  "#89b4fa",
            success: "#a6e3a1",
            warning: "#f9e2af",
            danger:  "#f38ba8",
            orange:  "#fab387", cyan: "#89dceb", blue: "#89b4fa", purple: "#cba6f7",
        },
        "gruvbox": {
            label: "Gruvbox",
            bg0: "#282828", bg1: "#3c3836", bg2: "#504945", bg3: "#665c54", bg4: "#7c6f64",
            fg0: "#fbf1c7", fg1: "#ebdbb2", fg2: "#a89984", fg3: "#7c6f64",
            prompt:  "#d79921",
            success: "#b8bb26",
            warning: "#fe8019",
            danger:  "#cc241d",
            orange:  "#d65d0e", cyan: "#8ec07c", blue: "#458588", purple: "#b16286",
        },
        "nord": {
            label: "Nord",
            bg0: "#2e3440", bg1: "#3b4252", bg2: "#434c5e", bg3: "#4c566a", bg4: "#5e6e8c",
            fg0: "#eceff4", fg1: "#e5e9f0", fg2: "#81a1c1", fg3: "#4c566a",
            prompt:  "#88c0d0",
            success: "#a3be8c",
            warning: "#ebcb8b",
            danger:  "#bf616a",
            orange:  "#d08770", cyan: "#88c0d0", blue: "#5e81ac", purple: "#b48ead",
        },
        "dracula": {
            label: "Dracula",
            bg0: "#282a36", bg1: "#1e1f29", bg2: "#44475a", bg3: "#6272a4", bg4: "#7a87bb",
            fg0: "#f8f8f2", fg1: "#eeeeee", fg2: "#6272a4", fg3: "#44475a",
            prompt:  "#bd93f9",
            success: "#50fa7b",
            warning: "#f1fa8c",
            danger:  "#ff5555",
            orange:  "#ffb86c", cyan: "#8be9fd", blue: "#6272a4", purple: "#bd93f9",
        },
        "rosepine": {
            label: "Rosé Pine",
            bg0: "#191724", bg1: "#1f1d2e", bg2: "#26233a", bg3: "#403d52", bg4: "#524f67",
            fg0: "#e0def4", fg1: "#c9c7db", fg2: "#6e6a86", fg3: "#403d52",
            prompt:  "#eb6f92",
            success: "#9ccfd8",
            warning: "#f6c177",
            danger:  "#eb6f92",
            orange:  "#ea9a97", cyan: "#9ccfd8", blue: "#31748f", purple: "#c4a7e7",
        },
        "everforest": {
            label: "Everforest",
            bg0: "#2d353b", bg1: "#343f44", bg2: "#3d484d", bg3: "#475258", bg4: "#56635f",
            fg0: "#d3c6aa", fg1: "#c5b9a4", fg2: "#859289", fg3: "#617076",
            prompt:  "#a7c080",
            success: "#a7c080",
            warning: "#dbbc7f",
            danger:  "#e67e80",
            orange:  "#e69875", cyan: "#83c092", blue: "#7fbbb3", purple: "#d699b6",
        },
        "crimson": {
            label: "Crimson",
            bg0: "#0e0909", bg1: "#1a0f0f", bg2: "#261515", bg3: "#34201f", bg4: "#44282a",
            fg0: "#f0e0e0", fg1: "#ccb4b4", fg2: "#8c6868", fg3: "#5c4040",
            prompt:  "#dc143c",
            success: "#e8305a",
            warning: "#cc5522",
            danger:  "#ff2020",
            orange:  "#cc3820", cyan: "#a04060", blue: "#8a2040", purple: "#aa2060",
        },
        "ocean": {
            label: "Ocean",
            bg0: "#080d10", bg1: "#0d1518", bg2: "#121e22", bg3: "#1a2a2e", bg4: "#22343a",
            fg0: "#cce8f0", fg1: "#8ab8c8", fg2: "#4a7888", fg3: "#2a4a58",
            prompt:  "#00c8d8",
            success: "#20b2aa",
            warning: "#76d7c4",
            danger:  "#ff6b6b",
            orange:  "#5fc9c0", cyan: "#00c8d8", blue: "#0098a8", purple: "#40d8e8",
        },
    })

    // Ordered list for the UI (preserves insertion order across JS engines)
    readonly property var themeOrder: [
        "monochrome", "tokyonight", "catppuccin", "gruvbox",
        "nord", "dracula", "rosepine", "everforest",
        "crimson", "ocean"
    ]

    // ── Active palette (reactive; replaced by setTheme) ───────────────────
    property var _pal: themes["monochrome"]

    function setTheme(name) {
        if (!themes[name]) return;
        currentTheme = name;
        _pal = themes[name];
        _saveTimer.restart();
    }

    // ── Color tokens — all bound to _pal, update atomically on theme switch ─
    property color bg0:    _pal.bg0
    property color bg1:    _pal.bg1
    property color bg2:    _pal.bg2
    property color bg3:    _pal.bg3
    property color bg4:    _pal.bg4

    // subtle circular-button fill — lifted off the black panel (the iOS-style
    // nav circles), replaces flat bg2/bg3 for nested icon chips. 0.05/0.10 read
    // as near-invisible against the panel's true black — bumped for contrast
    // while staying well short of the old flat-grey bg2/bg3 look.
    readonly property color circleBtn:      Qt.rgba(1, 1, 1, 0.14)
    readonly property color circleBtnHover: Qt.rgba(1, 1, 1, 0.22)

    property color fg0:    _pal.fg0
    property color fg1:    _pal.fg1
    property color fg2:    _pal.fg2
    property color fg3:    _pal.fg3

    // Legacy grey aliases used by older components
    property color grey0:  _pal.fg3
    property color grey1:  _pal.fg2
    property color grey2:  _pal.fg1

    // Semantic
    property color accent:       _pal.bg2
    property color accentAlt:    _pal.bg3
    property color prompt:       _pal.prompt
    property color success:      _pal.success
    property color warning:      _pal.warning
    property color danger:       _pal.danger
    property color error:        _pal.danger   // alias — used by tempColor()
    property color orange:       _pal.orange
    property color cyan:         _pal.cyan
    property color blue:         _pal.blue
    property color purple:       _pal.purple

    // month calendar — today's filled marker: a light tint of the palette's
    // danger token (pale rose in most themes, tracks theme switches)
    // plain grey-white, no accent/danger tint (the author: "not a pink") — same
    // neutral fill the AC/notification sliders' knob uses (Theme.text)
    readonly property color calToday: text

    // Role-based aliases
    property color background:   _pal.bg0
    property color surface:      _pal.bg1
    property color border:       _pal.bg2
    property color selection:    _pal.bg2
    property color text:         _pal.fg0
    property color textMuted:    _pal.fg2
    property color textDisabled: _pal.fg3

    // Pill / island colours (recomputed from palette)
    property color pillBg:    _pal.bg0
    property color pillHover: _pal.bg2

    // ── Persistence (read on startup, write on change) ────────────────────
    Timer { id: _saveTimer; interval: 250; repeat: false; onTriggered: _saveProc.running = true }
    Process {
        id: _saveProc
        command: ["sh", "-c",
            "echo '{\"theme\":\"" + root.currentTheme + "\"}'" +
            " > __HOME__/.config/quickshell/theme-prefs.json"]
    }
    Process {
        id: _loadProc
        command: ["cat", "__HOME__/.config/quickshell/theme-prefs.json"]
        stdout: SplitParser { onRead: (line) => {
            try {
                var p = JSON.parse(String(line).trim());
                if (p.theme) root.setTheme(p.theme);
            } catch(e) {}
        } }
    }
    Timer { interval: 150; running: true; repeat: false; onTriggered: _loadProc.running = true }

    // ── Typography ────────────────────────────────────────────────────────
    readonly property string fontFamily: "Google Sans Flex"
    readonly property int    fontSize:   13
    readonly property int    fontWeightNormal: Font.Normal
    readonly property int    fontWeightMedium: Font.Medium
    readonly property int    barFontWeight:    Font.DemiBold
    readonly property real   barLetterSpacing: 1.0

    // ── Geometry ──────────────────────────────────────────────────────────
    readonly property int radiusWindow: 28
    readonly property int radiusCard:   24
    readonly property int radiusChip:   12

    readonly property int gapXs: 8
    readonly property int gapSm: 12
    readonly property int gapMd: 16
    readonly property int gapLg: 24

    readonly property int padWindow: 12
    readonly property int padCardY:  8
    readonly property int padCardX:  16

    // ── Bar / pills ───────────────────────────────────────────────────────
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    readonly property int barHeight:          32
    readonly property int barMarginTop:        5
    readonly property int barMarginSide:      16
    readonly property int barSpacing:          6
    readonly property int pillHeight:         26
    readonly property int barPillHeight:      30
    readonly property int barPillCollapsedW:  42
    readonly property int barPillGap:         12
    readonly property int pillPadH:           14

    // ── Island (notch) ────────────────────────────────────────────────────
    readonly property int   notchW:              110   // body width with the clock showing (flares add notchFlare on each side); other content narrows or widens it by its width difference
    readonly property int   notchH:               36
    readonly property int   notchFlare:           10   // concave top-corner fillet where it meets the bezel
    readonly property int   notchCorner:          20   // convex bottom corners ≈ Hyprland `rounding`
    readonly property int   osdW:                 300   // volume/brightness OSD — widened notch width, ported from the old bar pill's osdW
    readonly property int   islandShadowRoom:     44
    readonly property int   islandAbsorbMs:        380   // notch ⇄ bezel "ink" drain on fullscreen
    readonly property real  islandSquircleN:        2    // corner superellipse exponent: 2 = exact circle, higher = smoother arc→edge join but visibly squarer
    readonly property int   islandClockNudgeY:      1    // px: font digits render a touch high in the line box — nudge the clock down to sit optically centred
    readonly property int   notchClockPx:           15   // the base-notch (collapsed) Clock's default timePx
    readonly property int   weatherClockPx:         18   // expandedClock's timePx in "weather" mode (Super+A) — the calendar month title matches this, not notchClockPx, since the calendar only ever shows while the panel is in that expanded state

    // expanded panel (click the notch) — content is designed later
    readonly property int   islandPanelW:        440   // narrowed 2026-09-10 (the author: reduce the expanded notch's horizontal length a bit more)
    readonly property int   islandPanelH:        116   // bumped for the launcher's 2 full result rows — weather content (bottom-anchored) just gets a little more headroom above it, unaffected otherwise

    // Wallpaper carousel (Super+P, island/WallpaperCarousel.qml) — wider than
    // the normal search panel to comfortably fit 5 thumbnails.
    // Dimensions are derived from the thumbnails so the panel wraps the largest one:
    // pad all round, and thumbnail corner radius = panel corner radius - pad, so
    // the thumbnail and panel corners share a centre (concentric).
    // three card sizes: the selected card, its two neighbours (a bit smaller), and the two outer
    // cards (smaller again); the next ones in each direction only poke in as a fading sliver
    readonly property int   wpSelW:   176
    readonly property int   wpSelH:   110
    readonly property int   wpAdjW:   120
    readonly property int   wpAdjH:    75
    readonly property int   wpOutW:    86
    readonly property int   wpOutH:    54
    readonly property int   wpGap:      8
    readonly property int   wpStripPad: 10   // above and below the selected card
    readonly property int   wpPeek:    24   // how far the half-hidden outer cards poke in at each end
    readonly property int   wpRadius:  14
    readonly property int   wpHeader:  46   // search row
    readonly property int   wpFooter:  32   // file name + position
    // card-centre distances from the strip middle for the 1st, 2nd and 3rd card out
    readonly property real  wpP1:      wpSelW / 2 + wpGap + wpAdjW / 2
    readonly property real  wpP2:      wpP1 + wpAdjW / 2 + wpGap + wpOutW / 2
    readonly property real  wpP3:      wpP2 + wpOutW + wpGap
    readonly property int   wallpaperPanelW:     Math.round(2 * (wpP2 + wpOutW / 2 + wpPeek) + 2 * notchFlare)
    readonly property int   wallpaperPanelH:     wpHeader + wpSelH + 2 * wpStripPad + wpFooter
    // calendar drill-down (island/AgendaView.qml) has no fixed W/H here — it
    // exposes live contentW/contentH computed from its own grid geometry
    // (column count varies 5/6 rows month to month), and Island.qml reads
    // those directly so the panel always wraps exactly what's rendered.
    readonly property int   islandPanelRadius:    30
    readonly property int   islandPanelGap:       10    // panel inset below the bezel
    readonly property int   islandExpandMs:      360
    readonly property real  islandExpandOvershoot: 1.1  // Easing.OutBack — subtle pop
    readonly property int   islandCollapseMs:    280
    // hover affordance — a slight grow so the notch reads as interactive
    readonly property int   islandHoverMs:       130
    readonly property int   islandHoverGrowX:      6
    readonly property int   islandHoverGrowY:      3

    // expanded panel content — right side (time + date carousel), left side
    // (2x2 control capsule grid). Same pad on both edges the content sits
    // against, so the grid's bottom-left mirrors the carousel's bottom-right.
    readonly property int   islandPanelPadX:       34   // inset from the panel's left/right edges
    readonly property int   islandPanelPadY:       20   // inset from the panel's bottom edge — close to islandPanelPadX (both roughly track islandPanelRadius) so bottom content reads as concentric with the rounded corner, not just inset
    readonly property int   islandPanelPadYTop:    16   // inset from the panel's top edge — trimmed a bit to keep room for the taller islandPanelPadY below
    readonly property int   islandCarouselGapY:     13   // between the clock and the day strip
    readonly property int   islandDayCellW:         30   // per-day column width in the strip

    // left-side control capsule grid (Wi-Fi / Bluetooth / DND / battery)
    readonly property int   islandCapsuleW:         72
    readonly property int   islandCapsuleH:         28
    readonly property int   islandCapsuleGap:        6   // between capsules, both axes
    readonly property int   islandCapsuleBorderW:    1   // hollow pill outline — same white as the clock
    readonly property int   islandCapsuleIconPx:    13
    readonly property int   islandCapsuleTextPx:    10
    readonly property int   islandBtRingWidth:       2   // connected-device battery ring

    // left-side status icons, bare (no pill/circle chrome) — separate from
    // islandCapsuleIconPx above so sizing this doesn't also resize the
    // dormant pill version when it comes back
    readonly property int   islandStatusIconPx:      19

    // ── Island auth mode (Face ID / polkit) ───────────────────────────────
    // Shape: expands like the weather panel but to its own footprint — the base
    // notch + this much slack each side, and a bit shorter than the panel.
    // Auth tab wraps a SQUARE Face ID frame. The frame ↔ tab gap is equal on
    // the left, right and bottom (authFrameMargin) — that equality is what makes
    // the frame's bottom corners CONCENTRIC with the tab's bottom fillets
    // (frame corner radius = islandPanelRadius - authFrameMargin, same centre).
    // The top gap is its own (smaller) value — top margin matters less here.
    // authTabH is derived so those three margins stay equal no matter what.
    readonly property int   authTabW:              118
    readonly property int   authFrameMargin:        16   // left / right / bottom
    readonly property int   authFrameMarginTop:      9
    readonly property int   authFrameSide:          authTabW - 2 * notchFlare - 2 * authFrameMargin
    readonly property int   authTabH:               authFrameMarginTop + authFrameSide + authFrameMargin
    // Face ID scan/fail: the notch shrinks to the small idle-monitor notch
    // (same bottom radius, notchCorner) and shows the eyes (island/FaceIdEyes.qml).
    // On a face match the eyes turn happy for authHappyMs, then the notch
    // expands back to its normal size while the success hold finishes.
    readonly property int   authScanW:              90
    readonly property int   authScanH:              notchH
    readonly property int   authHappyMs:           720
    // password fallback: the tab morphs SHORTER + WIDER into a plain bar —
    // [face-retry] [dots] [lock]. No face glyph, no badge.
    readonly property int   authPwW:               252
    readonly property int   authPwH:                46
    // bottom corner radius of the password bar: half its height, so the Face ID and padlock icons
    // (vertically centred) sit exactly on the corner arcs' centres, concentric with the rounding
    readonly property int   authPwR:                authPwH / 2
    // padlock-only pill after a correct password (lock screen + desktop polkit):
    // exactly the lock screen's resting notch footprint (LockNotch restW/restH)
    readonly property int   authUnlockW:           authTabW
    readonly property int   authUnlockH:           notchH + 8

    // ── Island notif mode (shape-only pass, no content yet) ──────────────
    // Wide short bar — smaller than the weather/search panel, roomier than
    // the auth tab. the author tunes these live via Super+Shift+A once the shape
    // is on screen; not final.
    readonly property int   notifW:                320
    readonly property int   mediaPanelH:           128   // the expanded media player (Enter in the media key mode)
    readonly property int   mediaPanelW:           350
    readonly property int   notifH:                 50

    // Power menu (Super+K) — same shape/curvature as the notification panel,
    // sized to its own 4-icon row (island/PowerMenu.qml).
    readonly property int   powerW:                260
    readonly property int   timerW:                440   // the timer panel (island/TimerView.qml)
    readonly property int   timerH:                116
    readonly property int   powerH:                 65

    // ── Animation ─────────────────────────────────────────────────────────
    readonly property int  animFast: 220
    readonly property int  animMed:  320
    readonly property int  animSlow: 480

    readonly property real springStiff:      3.6
    readonly property real springDamp:       0.32
    readonly property real springMass:       1.0
    readonly property real bounceOvershoot:  1.4

    // ── App icons ─────────────────────────────────────────────────────────
    readonly property string appIconDir:      "file:///usr/share/icons/Papirus/64x64/apps/"
    readonly property string appIconFallback: "applications-other"
    function appIcon(name) { return appIconDir + name + ".svg"; }

    // hicolor fallback chain: scalable SVG first, then PNG sizes
    // scalable/apps: custom SVG icons (claude, chatgpt, etc.)
    // 256x256:       Brave PWA PNG icons
    function hicolorIcon(name, stage) {
        if (stage === 0) return "file://__HOME__/.local/share/icons/hicolor/scalable/apps/" + name + ".svg";
        if (stage === 1) return "file://__HOME__/.local/share/icons/hicolor/256x256/apps/"  + name + ".png";
        if (stage === 2) return "file:///usr/share/icons/hicolor/256x256/apps/"               + name + ".png";
        if (stage === 3) return "file://__HOME__/.local/share/icons/hicolor/128x128/apps/"  + name + ".png";
                         return "file:///usr/share/icons/hicolor/64x64/apps/"                 + name + ".png";
    }

    // Nerd Font glyph by codepoint
    function glyph(cp) { return String.fromCodePoint(cp); }

    // ── Screen chrome ────────────────────────────────────────────────────────
    // osd/ScreenCorners.qml — decorative black caps over the laptop panel's
    // actual (hard) corners, matching the notch's own pure-black fill.
    readonly property int screenCornerRadius: 10
}
