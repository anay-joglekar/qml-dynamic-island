import QtQuick
import QtQuick.Effects
import "root:/theme"

// App icon loader with two rendering modes:
//   "nf:XXXX"  → NerdFont glyph (XXXX = hex codepoint, e.g. "nf:f2ab" for Snapchat)
//   everything else → image file, tried in order:
//     0 — absolute path (pre-resolved by list-apps.py / notification icon field)
//     1 — Papirus SVG (best coverage for packaged apps)
//     2 — user hicolor 256x256 PNG (Brave PWA icons live here)
//     3 — system hicolor 256x256 PNG
//     4 — user hicolor 128x128 PNG
//     5 — system hicolor 64x64 PNG
//     6 — Papirus applications-other fallback
// mono=true → desaturated + tinted to match bar foreground color.
Item {
    id: root

    property string iconName: ""
    property color tint: Theme.fg1
    property int size: 16
    property bool mono: false

    implicitWidth: size
    implicitHeight: size

    readonly property bool isGlyph: iconName.startsWith("nf:")

    onIconNameChanged: { if (!isGlyph) img.stage = 0; }

    // ── NerdFont glyph (e.g. "nf:f2ab" → Snapchat ghost) ───────────────────
    Text {
        visible: root.isGlyph
        anchors.centerIn: parent
        text: root.isGlyph ? String.fromCodePoint(parseInt(root.iconName.slice(3), 16)) : ""
        font.family: Theme.iconFont
        font.pixelSize: root.size
        color: root.mono ? root.tint : Theme.text
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    // ── Image file ───────────────────────────────────────────────────────────
    Image {
        id: img
        anchors.fill: parent
        visible: !root.isGlyph && !root.mono
        layer.enabled: !root.isGlyph && root.mono

        property int stage: 0

        source: {
            if (root.isGlyph || !root.iconName) return "";
            if (root.iconName.startsWith("image://")) {     // tray icons come as ready image URLs
                if (stage === 0) return root.iconName;
            } else if (root.iconName.startsWith("/")) {
                if (stage === 0) return "file://" + root.iconName;
            } else {
                switch (stage) {
                    case 0: return Theme.appIcon(root.iconName);
                    case 1: return Theme.hicolorIcon(root.iconName, 0);
                    case 2: return Theme.hicolorIcon(root.iconName, 1);
                    case 3: return Theme.hicolorIcon(root.iconName, 2);
                    case 4: return Theme.hicolorIcon(root.iconName, 3);
                }
            }
            return Theme.appIcon(Theme.appIconFallback);
        }

        sourceSize.width: root.size * 2
        sourceSize.height: root.size * 2
        fillMode: Image.PreserveAspectFit
        smooth: true

        onStatusChanged: {
            if (status === Image.Error && stage < 6) {
                var s = stage;
                Qt.callLater(() => { img.stage = s + 1; });
            }
        }
    }

    MultiEffect {
        anchors.fill: img
        source: img
        visible: !root.isGlyph && root.mono
        saturation: -1.0
        brightness: 0.2
        colorization: 1.0
        colorizationColor: root.tint
        Behavior on colorizationColor { ColorAnimation { duration: Theme.animFast } }
    }
}
