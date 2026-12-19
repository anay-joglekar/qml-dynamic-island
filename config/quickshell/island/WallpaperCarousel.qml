import QtQuick
import QtQuick.Effects
import "root:/theme"
import "root:/launcher"

// Wallpaper picker — replaces the plain launcher list when LauncherState.mode === "wallpaper"
// (Super+P, or the "Wallpapers" row in app search). Top to bottom: a search row (type to filter
// by name), the carousel, and a footer with the wallpaper's name on the left
// and its position ("4/144") on the right. Every wallpaper has its own card; `center` (a real
// number that eases toward the selected index) decides where each card sits, so cards SLIDE
// across the strip and grow/shrink as they pass through the middle. The outer cards fade into
// the panel. Left/Right move the selection (island/LauncherInputCapture.qml, accelerating while
// held); Enter applies via LauncherState.activate("wallpaper"). A small dot marks the wallpaper
// that is currently applied. Thumbnails come from the cached 560x350 files (scripts/wp-thumbs.sh).
Item {
    id: root
    clip: true     // nothing draws outside the panel box while it's still growing

    readonly property var results: LauncherState.results
    readonly property int selectedIndex: LauncherState.selectedIndex
    readonly property real sideMargin: Theme.notchFlare + 22   // text starts and ends this far in from the panel edges

    // Fractional position of the selection. Follows selectedIndex with an ease,
    // except when a fresh list loads (snap straight to the start position —
    // otherwise opening on wallpaper #90 would slide across 90 cards).
    property real center: selectedIndex
    property bool animateCenter: false
    Behavior on center { enabled: root.animateCenter; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    onResultsChanged: { animateCenter = false; settle.restart(); }
    // the picker found the applied wallpaper: jump there instead of sliding across the list
    Connections {
        target: LauncherState
        function onWpSnapTickChanged() { root.animateCenter = false; settle.restart(); }
    }
    Timer { id: settle; interval: 150; onTriggered: root.animateCenter = true }

    // x of a card's centre (relative to the strip centre) for a fractional offset
    // from the selection: 0 -> 0, ±1 -> the neighbours, ±2/±3 -> further out.
    // Linear between those, so cards glide rather than jump.
    function cx(off) {
        var a = Math.abs(off), s = off < 0 ? -1 : 1;
        var pts = [0, Theme.wpP1, Theme.wpP2, Theme.wpP3];
        var i = Math.floor(a);
        if (i >= 3) return s * pts[3];
        return s * (pts[i] + (pts[i + 1] - pts[i]) * (a - i));
    }
    // card size at a fractional distance from the selection: selected -> neighbour -> outer
    function cardW(a) { return a <= 1 ? Theme.wpSelW + (Theme.wpAdjW - Theme.wpSelW) * a
                                      : a <= 2 ? Theme.wpAdjW + (Theme.wpOutW - Theme.wpAdjW) * (a - 1) : Theme.wpOutW; }
    function cardH(a) { return a <= 1 ? Theme.wpSelH + (Theme.wpAdjH - Theme.wpSelH) * a
                                      : a <= 2 ? Theme.wpAdjH + (Theme.wpOutH - Theme.wpAdjH) * (a - 1) : Theme.wpOutH; }

    // ── search row ───────────────────────────────────────────────────────────
    Item {
        id: searchRow
        x: root.sideMargin
        y: 9
        width: root.width - 2 * root.sideMargin
        height: 28

        MaterialIcon {
            id: searchGlyph
            anchors.verticalCenter: parent.verticalCenter
            size: 18
            path: Icons.search
            color: Theme.fg0
        }
        Item {
            id: textBox
            anchors.left: searchGlyph.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            clip: true

            // Mirrors the real (hidden) input in LauncherInputCapture.qml: exact glyph positions
            // for the caret, and a native selection highlight. Its own caret is hidden.
            TextInput {
                id: qText
                readOnly: true
                activeFocusOnPress: false
                persistentSelection: true
                cursorVisible: false
                cursorDelegate: Item {}
                anchors.verticalCenter: parent.verticalCenter
                text: LauncherState.displayQuery
                color: Theme.fg0
                selectionColor: Qt.rgba(1, 1, 1, 0.28)
                selectedTextColor: Theme.fg0
                font.family: Theme.fontFamily
                font.pixelSize: 14
                function syncSel() {
                    if (LauncherState.selEnd > LauncherState.selStart) select(LauncherState.selStart, LauncherState.selEnd);
                    else deselect();
                }
                onTextChanged: Qt.callLater(syncSel)
                Connections {
                    target: LauncherState
                    function onSelStartChanged() { qText.syncSel(); }
                    function onSelEndChanged()   { qText.syncSel(); }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: LauncherState.displayQuery.length === 0
                x: 4
                text: "Search wallpapers…"
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: 14
            }
            AnimatedCaret {
                anchors.fill: parent
                caretW: 1.5; caretH: 17
                color: Theme.fg0
                targetX: LauncherState.displayQuery.length === 0 ? 0 : qText.positionToRectangle(LauncherState.cursorPos).x
            }
        }
    }

    // ── the carousel ─────────────────────────────────────────────────────────
    Item {
        id: stage
        x: Theme.notchFlare
        y: Theme.wpHeader
        width: root.width - 2 * Theme.notchFlare
        height: Theme.wpSelH + 2 * Theme.wpStripPad
        clip: true

        Repeater {
            model: root.results.length

            delegate: Item {
                id: cell
                required property int index
                readonly property real off: index - root.center
                readonly property real aoff: Math.abs(off)
                readonly property real t: Math.max(0, 1 - aoff)      // 1 = fully selected, 0 = a side card
                readonly property bool near: aoff < 3.4
                readonly property var item: root.results[index]
                readonly property string src: item ? (item.thumb || item.path || "") : ""
                readonly property bool isCurrent: item && item.path === LauncherState._wpCurrentPath

                visible: near
                z: t
                width:  root.cardW(aoff)
                height: root.cardH(aoff)
                x: stage.width / 2 + root.cx(off) - width / 2
                y: (stage.height - height) / 2

                // heavy parts only exist for cards near the middle
                Loader {
                    anchors.fill: parent
                    active: cell.near
                    sourceComponent: Item {
                        // rounded mask for the image
                        Rectangle {
                            id: maskShape
                            anchors.fill: parent
                            radius: Theme.wpRadius
                            color: "black"
                            visible: false
                            layer.enabled: true
                        }
                        Image {
                            id: img
                            anchors.fill: parent
                            source: cell.src ? "file://" + cell.src : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 560
                            sourceSize.height: 350
                            opacity: 0.5 + 0.5 * cell.t
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: maskShape
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1.0
                            }
                        }
                        // selection ring, same radius as the image so it hugs the corners;
                        // grows in as the card reaches the centre, only once the image is up
                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.wpRadius
                            color: "transparent"
                            antialiasing: true
                            border.width: 2 * cell.t
                            border.color: Qt.rgba(1, 1, 1, 0.92)
                            opacity: img.status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                        }
                        // marks the wallpaper that is applied right now
                        Rectangle {
                            visible: cell.isCurrent
                            width: 7; height: 7; radius: 3.5
                            x: parent.width - width - 9
                            y: 9
                            color: "#d9483f"
                            opacity: img.status === Image.Ready ? 1 : 0
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: LauncherState.selectedIndex = cell.index
                }
            }
        }

        // the outer cards fade into the panel's black
        Rectangle {
            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: 64
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#000000" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }
        Rectangle {
            anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: 64
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00000000" }
                GradientStop { position: 1.0; color: "#000000" }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: root.results.length === 0 && LauncherState.displayQuery.length > 0
            text: "No wallpapers"
            color: Theme.fg2
            font.family: Theme.fontFamily
            font.pixelSize: 13
        }
    }

    // ── footer: name left, position right ────────────────────────────────────
    readonly property var current: results[selectedIndex]
    Text {
        id: nameText
        x: root.sideMargin
        y: root.height - Theme.wpFooter + (Theme.wpFooter - height) / 2 - 3
        width: root.width - 2 * root.sideMargin - countText.implicitWidth - 16
        elide: Text.ElideRight
        text: root.current ? root.current.name : ""
        color: Theme.fg2
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.Medium
    }
    Text {
        id: countText
        anchors.right: parent.right
        anchors.rightMargin: root.sideMargin
        y: nameText.y
        text: root.results.length > 0 ? (root.selectedIndex + 1) + "/" + root.results.length : ""
        color: Theme.fg2
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.Medium
    }
}
