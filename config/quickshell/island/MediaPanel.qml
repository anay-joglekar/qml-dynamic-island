import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import "root:/theme"
import "root:/bar" as BarKit

// The media player: "media" mode (Super+P). Fills Island.qml's media shape at Theme.mediaPanelW x Theme.mediaPanelH.
//   top      art with the source app badged on it, title, artist, copy link, the visualiser;
//            with several sources, a row of dots on the top edge (Up/Down cycle them)
//   middle   elapsed time, a seek bar (click or drag to seek), time left
//   bottom   previous / play-pause / next, with a corner button at each end:
//              left   shuffle on / off (dim where the source cannot shuffle); Picture-in-Picture for a browser
//              right  the list of audio output devices (pick where the sound goes)
// While the list is open it replaces the top and middle rows.
Item {
    id: root

    readonly property var player: BarKit.MediaState.player
    readonly property bool playing: BarKit.MediaState.isPlaying
    readonly property real mx: Theme.notchFlare + 14          // side margin
    readonly property real controlsY: height - 25              // centre line of the bottom row; rides the shape when a list wraps it

    // ── playback position ─────────────────────────────────────────────────
    property real pos: 0
    property real dragFrac: -1                                  // >= 0 while the seek bar is being dragged
    readonly property real len: (player && player.lengthSupported && player.length) ? player.length : 0
    readonly property bool seekable: player && player.canSeek && player.positionSupported && len > 0
    readonly property real frac: dragFrac >= 0 ? dragFrac : (len > 0 ? Math.max(0, Math.min(1, pos / len)) : 0)
    function refresh() {
        if (!root.player || !root.player.positionSupported) return;
        root.player.positionChanged();                          // Quickshell only re-reads the position on this signal
        root.pos = root.player.position;
    }
    function fmt(secs) {
        var t = Math.max(0, Math.round(secs));
        var m = Math.floor(t / 60), s = t % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }
    onPlayerChanged: { pos = 0; dragFrac = -1; refresh(); }
    onVisibleChanged: if (visible) refresh()
    Timer { interval: 250; repeat: true; running: root.visible && root.player !== null; onTriggered: root.refresh() }

    // app icon key for the badge (shared with the new-playback signal)
    readonly property string appKey: BarKit.MediaState.appKey

    // ── top and middle rows (hidden while the outputs list is open) ─────────
    Item {
        id: mainRows
        anchors.fill: parent
        opacity: BarKit.MediaState.outputsOpen ? 0 : 1
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        // source indicator: one dot per source on the top edge, the shown one a short accent pill; past three sources the
        // dots and the pill are shorter and sit closer. Only with more than one source.
        Row {
            id: sources
            readonly property bool tight: BarKit.MediaState.count > 3
            readonly property real dot: tight ? 3 : 4
            visible: BarKit.MediaState.count > 1
            anchors.horizontalCenter: parent.horizontalCenter
            y: 4
            spacing: tight ? 3 : 4
            Repeater {
                model: BarKit.MediaState.count
                Rectangle {
                    readonly property bool cur: index === BarKit.MediaState.index
                    height: sources.dot; width: cur ? (sources.tight ? 8 : 12) : sources.dot; radius: height / 2
                    color: cur ? BarKit.MediaState.artColor : Theme.fg1
                    opacity: cur ? 1 : 0.55
                    Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                }
            }
        }

        Rectangle {
            id: art
            x: root.mx; y: 12
            width: 44; height: 44; radius: 12
            color: Theme.bg2
            Image {
                id: artImg
                anchors.fill: parent
                visible: source != ""
                source: (root.player && root.player.trackArtUrl) ? root.player.trackArtUrl : ""
                fillMode: Image.PreserveAspectCrop; smooth: true; mipmap: true; asynchronous: true
                sourceSize: Qt.size(220, 220)           // decoded at 2.5x: downscaled once, with filtering, instead of by the layer
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }
            CornerCut { anchors.fill: parent; radius: art.radius }
            // click: go to the app that is playing (its window and workspace)
            MouseArea {
                anchors.fill: parent
                enabled: BarKit.MediaState.player !== null
                cursorShape: Qt.PointingHandCursor
                onClicked: BarKit.MediaState.openSource()
            }
            // a thin light edge, so dark art does not melt into the notch
            Rectangle {
                anchors.fill: parent; radius: art.radius
                color: "transparent"
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.20)
                antialiasing: true
            }
            Text {
                anchors.centerIn: parent
                visible: artImg.source == ""
                text: Theme.glyph(0xF075A)
                color: Theme.fg3
                font.family: Theme.iconFont; font.pixelSize: 17
            }
            Rectangle {
                visible: root.appKey.length > 0
                width: 22; height: 22; radius: 11
                anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.rightMargin: -7; anchors.bottomMargin: -7
                color: "#000000"      // the notch's own black: a clean cut-out in the art, no visible disc over the notch
                antialiasing: true
                BarKit.AppIcon { anchors.centerIn: parent; size: 14; iconName: root.appKey }
            }
        }

        // title and artist (the artist line shows the new audio device for a moment after a switch)
        Column {
            anchors.left: art.right; anchors.leftMargin: 12
            anchors.right: linkBtn.left; anchors.rightMargin: 4
            anchors.verticalCenter: art.verticalCenter
            spacing: 1
            Text {
                width: parent.width
                text: (root.player && root.player.trackTitle) ? root.player.trackTitle : "Nothing is playing"
                color: Theme.text
                font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: (root.player && root.player.trackArtist) ? root.player.trackArtist : ""
                color: Theme.fg3
                font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Normal
                elide: Text.ElideRight
                visible: text.length > 0
            }
        }

        // playing visualiser: follows what is playing, settles to dots when paused
        // coloured from the playing media's art (the accent when the art is grey or missing)
        Visualizer {
            id: viz
            anchors.right: parent.right; anchors.rightMargin: root.mx
            anchors.verticalCenter: art.verticalCenter
            maxH: 19
            col: BarKit.MediaState.artColor
            Behavior on col { ColorAnimation { duration: 400 } }
        }

        // copy the link to what is playing
        Item {
            id: linkBtn
            readonly property bool picked: BarKit.MediaState.btnShown === 1
            scale: picked ? 1.15 : 1
            Behavior on scale { NumberAnimation { duration: 120 } }
            anchors.right: viz.left; anchors.rightMargin: 10
            anchors.verticalCenter: art.verticalCenter
            width: 26; height: 26
            enabled: BarKit.MediaState.trackUrl.length > 0
            opacity: enabled ? 1 : 0.3
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            // after a copy the link fades and shrinks away as the tick fades up in its place, and back again
            GlyphPath {
                anchors.centerIn: parent
                opacity: BarKit.MediaState.copied ? 0 : 1
                scale: BarKit.MediaState.copied ? 0.6 : 1
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
                iconH: 14; vbX: 230; vbY: -1793; vbW: 2121; vbH: 2126
                col: linkBtn.picked ? "#d9483f" : linkMa.containsMouse ? Theme.text : Theme.fg2
                Behavior on col { ColorAnimation { duration: Theme.animFast } }
                d: "M1278 -318 1411 -453C1279 -463 1193 -503 1128 -568C953 -743 954 -991 1127 -1164L1453 -1490C1628 -1664 1874 -1665 2049 -1490C2224 -1315 2222 -1068 2049 -895L1853 -699C1881 -635 1887 -561 1877 -496L2171 -789C2410 -1029 2412 -1368 2170 -1611C1927 -1854 1587 -1852 1347 -1612L1006 -1270C766 -1030 764 -690 1007 -448C1070 -385 1150 -340 1278 -318ZM1303 -1142 1170 -1007C1302 -996 1388 -957 1453 -892C1628 -717 1627 -469 1454 -296L1127 30C953 204 707 205 532 31C357 -145 358 -391 532 -565L728 -761C700 -824 693 -899 704 -964L410 -671C171 -431 169 -91 411 151C654 394 994 392 1233 153L1575 -190C1815 -430 1817 -770 1574 -1012C1511 -1075 1431 -1120 1303 -1142Z"
            }
            GlyphPath {
                anchors.centerIn: parent
                opacity: BarKit.MediaState.copied ? 1 : 0
                scale: BarKit.MediaState.copied ? 1 : 0.6
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
                iconH: 15; vbX: 0; vbY: 0; vbW: 24; vbH: 24
                col: linkBtn.picked ? "#d9483f" : BarKit.MediaState.artColor
                d: "M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"
            }
            MouseArea { id: linkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: BarKit.MediaState.copyLink() }
        }

        // elapsed · seek bar · time left
        Text {
            id: elapsed
            anchors.left: parent.left; anchors.leftMargin: root.mx
            y: 68
            text: root.fmt(root.dragFrac >= 0 ? root.dragFrac * root.len : root.pos)
            color: Theme.fg2
            font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
        }
        Text {
            id: remaining
            anchors.right: parent.right; anchors.rightMargin: root.mx
            y: 68
            text: root.len > 0 ? "-" + root.fmt(root.len - (root.dragFrac >= 0 ? root.dragFrac * root.len : root.pos)) : ""
            color: Theme.fg2
            font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
        }
        // The seek bar: a thin track that thickens while it is pressed, filled with the accent up
        // to the position. Click or drag to seek; the seek is sent on release.
        Item {
            id: seek
            anchors.left: elapsed.right; anchors.leftMargin: 8
            anchors.right: remaining.left; anchors.rightMargin: 8
            y: 65; height: 20
            Rectangle {
                id: track
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: seekMa.pressed ? 6 : 4; radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.22)
                Behavior on height { NumberAnimation { duration: 120 } }
                Rectangle {
                    width: Math.max(track.height, parent.width * root.frac); height: parent.height; radius: parent.radius
                    color: Theme.prompt
                    opacity: root.seekable ? 1 : 0.5
                }
            }
            MouseArea {
                id: seekMa
                anchors.fill: parent
                anchors.topMargin: -6; anchors.bottomMargin: -6
                preventStealing: true
                enabled: root.seekable
                cursorShape: root.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor
                function frac(x) { return Math.max(0, Math.min(1, x / width)); }
                onPressed: (m) => root.dragFrac = frac(m.x)
                onPositionChanged: (m) => { if (pressed) root.dragFrac = frac(m.x); }
                onReleased: {
                    if (root.dragFrac < 0) return;
                    var target = root.dragFrac * root.len;
                    BarKit.MediaState.seekTo(target);
                    root.pos = target;
                    root.dragFrac = -1;
                }
                onCanceled: root.dragFrac = -1
            }
        }
    }

    // ── list overlay: the audio outputs (right button) ───────────────────────
    // Rows of the same look as the controls. Up to three rows, scrolled so the current one is among them.
    readonly property bool overlayOpen: BarKit.MediaState.outputsOpen
    readonly property var overlayItems: BarKit.MediaState.sinks.map(function (k, i) {
        return { kind: "sink", sel: i === BarKit.MediaState.outputCursor, key: k.name, title: k.desc || k.name, sub: "", art: "", ico: k.name.indexOf("bluez") === 0 ? "bud" : (/analog/i.test(k.name) ? "laptop" : "display"), cur: k.name === BarKit.MediaState.defaultSink };
    })
    Item {
        id: overlay
        x: root.mx; y: 8
        width: parent.width - 2 * root.mx; height: 74
        opacity: root.overlayOpen ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        // the list fades in, its rows one after another, each rising a few pixels into place
        property real openT: 0
        NumberAnimation { id: openAnim; target: overlay; property: "openT"; from: 0; to: 1; duration: 360; easing.type: Easing.OutCubic }
        Connections {
            target: root
            function onOverlayOpenChanged() { if (root.overlayOpen) openAnim.restart(); else { openAnim.stop(); overlay.openT = 0; } }
        }
        readonly property int rows: Math.min(3, root.overlayItems.length)
        readonly property int curIdx: { for (var i = 0; i < root.overlayItems.length; ++i) if (root.overlayItems[i].sel) return i; return 0; }
        readonly property int first: Math.max(0, Math.min(Math.max(0, curIdx - 1), root.overlayItems.length - rows))
        Column {
            width: parent.width
            spacing: 3
            Repeater {
                model: overlay.rows
                Rectangle {
                    id: row
                    readonly property var it: root.overlayItems[overlay.first + index]
                    readonly property bool cur: !!it && it.cur      // the device in use
                    readonly property bool sel: !!it && it.sel      // the cursor (keys, and the highlight)
                    readonly property real rowT: Math.max(0, Math.min(1, overlay.openT * 1.7 - index * 0.28))
                    opacity: rowT
                    transform: Translate { y: (1 - row.rowT) * 7 }
                    width: parent.width; height: 22; radius: 9
                    color: sel ? Qt.rgba(1, 1, 1, 0.14) : (rowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Rectangle {
                        id: rowArt
                        anchors.left: parent.left; anchors.leftMargin: 3
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16; radius: 6; color: (!!row.it && row.it.kind === "sink") ? "transparent" : Theme.bg2     // row radius 9 minus its 3 px inset: concentric corners
                        Image {
                            anchors.fill: parent
                            visible: source != ""
                            source: row.it ? row.it.art : ""
                            fillMode: Image.PreserveAspectCrop; asynchronous: true
                            layer.enabled: true
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: rowArtMask }
                        }
                        Item {
                            id: rowArtMask
                            anchors.fill: parent
                            layer.enabled: true
                            visible: false
                            Rectangle { anchors.fill: parent; radius: rowArt.radius }
                        }
                        GlyphPath {
                            anchors.centerIn: parent
                            visible: !!row.it && row.it.ico === "bud"
                            iconH: 10; vbX: 255; vbY: -1594; vbW: 2441; vbH: 1752
                            col: row.sel ? Theme.text : Theme.fg2
                            d: "M928 -1594C622 -1596 255 -1289 255 -992C255 -746 501 -552 700 -553C977 -554 1359 -875 1359 -1143C1359 -1402 1159 -1592 928 -1594ZM2023 -1594C1792 -1592 1592 -1402 1592 -1143C1592 -875 1974 -554 2251 -553C2450 -552 2696 -746 2696 -992C2696 -1289 2329 -1596 2023 -1594ZM884 -1137C852 -1182 863 -1242 907 -1273L1046 -1374C1089 -1406 1150 -1395 1180 -1350C1214 -1306 1204 -1248 1160 -1215L1021 -1116C975 -1083 914 -1093 884 -1137ZM2067 -1137C2037 -1093 1976 -1083 1931 -1116L1792 -1215C1747 -1248 1737 -1306 1771 -1350C1801 -1395 1862 -1406 1905 -1374L2045 -1273C2089 -1242 2099 -1182 2067 -1137ZM605 -691C549 -691 463 -761 409 -848C356 -937 358 -1006 414 -1006C469 -1006 556 -937 609 -848C662 -761 660 -691 605 -691ZM2346 -691C2291 -691 2289 -761 2342 -848C2395 -937 2482 -1006 2537 -1006C2593 -1006 2595 -937 2542 -848C2489 -761 2402 -691 2346 -691ZM977 158H1102C1164 158 1205 126 1205 65V-682C1107 -594 991 -524 874 -487V65C874 126 914 158 977 158ZM1974 158C2037 158 2077 126 2077 65V-487C1960 -524 1844 -594 1746 -682V65C1746 126 1787 158 1849 158Z"
                        }
                        GlyphPath {
                            anchors.centerIn: parent
                            visible: !!row.it && row.it.ico === "laptop"
                            iconH: 9; vbX: 255; vbY: -1534; vbW: 2884; vbH: 1627
                            col: row.sel ? Theme.text : Theme.fg2
                            d: "M255 -21C255 42 306 93 368 93H3026C3088 93 3139 42 3139 -21C3139 -84 3088 -135 3026 -135H2807V-1322C2807 -1462 2732 -1534 2593 -1534H801C669 -1534 587 -1462 587 -1322V-135H368C306 -135 255 -84 255 -21ZM748 -135V-1277C748 -1341 780 -1373 844 -1373H1420C1435 -1373 1443 -1366 1443 -1349V-1338C1443 -1296 1471 -1268 1513 -1268H1883C1924 -1268 1950 -1296 1950 -1338V-1349C1950 -1366 1958 -1373 1975 -1373H2550C2614 -1373 2646 -1341 2646 -1277V-135Z"
                        }
                        GlyphPath {
                            anchors.centerIn: parent
                            visible: !!row.it && row.it.ico === "display"
                            iconH: 10; vbX: 255; vbY: -1686; vbW: 2841; vbH: 2091
                            col: row.sel ? Theme.text : Theme.fg2
                            d: "M512 -27H1886V-188H515C446 -188 416 -216 416 -286V-1427C416 -1498 446 -1525 515 -1525H2495C2564 -1525 2594 -1498 2594 -1427V-1125H2755V-1430C2755 -1605 2669 -1686 2498 -1686H512C341 -1686 255 -1605 255 -1430V-284C255 -108 341 -27 512 -27ZM2234 405H2884C3024 405 3096 334 3096 191V-774C3096 -917 3024 -989 2884 -989H2234C2091 -989 2022 -917 2022 -774V191C2022 334 2091 405 2234 405ZM2559 -479C2463 -479 2386 -556 2387 -653C2388 -749 2463 -824 2559 -824C2655 -824 2731 -749 2731 -653C2731 -556 2655 -479 2559 -479ZM2558 -567C2605 -567 2643 -605 2643 -653C2643 -701 2605 -737 2558 -737C2512 -737 2474 -699 2474 -653C2474 -605 2511 -567 2558 -567ZM2558 232C2388 232 2253 95 2253 -75C2253 -246 2388 -382 2558 -383C2727 -384 2865 -246 2865 -75C2865 95 2727 232 2558 232ZM2558 53C2630 53 2688 -4 2688 -75C2688 -150 2631 -206 2558 -206C2487 -206 2430 -150 2430 -75C2430 -4 2487 53 2558 53ZM1002 312H1901C1892 278 1886 240 1886 150H1002C958 150 921 186 921 231C921 276 958 312 1002 312Z"
                        }
                    }
                    Text {
                        anchors.left: rowArt.right; anchors.leftMargin: 7
                        anchors.right: rowApp.left; anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.it ? row.it.title : ""
                        color: row.sel ? Theme.text : Theme.fg1
                        font.family: Theme.fontFamily; font.pixelSize: 12
                        font.weight: row.sel ? Font.DemiBold : Font.Medium
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        visible: row.cur
                        anchors.right: parent.right; anchors.rightMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6; height: 6; radius: 3
                        color: BarKit.MediaState.artColor
                    }
                    Text {
                        id: rowApp
                        anchors.right: parent.right; anchors.rightMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.it ? row.it.sub : ""
                        color: Theme.fg3
                        font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                    MouseArea {
                        id: rowMa
                        anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!row.it) return;
                            BarKit.MediaState.pickOutput(row.it.key);
                        }
                    }
                }
            }
        }
    }

    // ── bottom row: corner buttons and the transport controls ───────────────
    // left: shuffle, or Picture-in-Picture when the source is a browser (browsers cannot shuffle).
    // Shuffle is lit while on and dimmed where the source cannot shuffle; both are grey and turn white.
    Item {
        id: shufBtn
        readonly property bool pip: BarKit.MediaState.isBrowser
        readonly property bool picked: BarKit.MediaState.btnShown === 2
        scale: picked ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        x: root.mx - 4; y: root.controlsY - 13
        width: 26; height: 26
        enabled: pip || BarKit.MediaState.canShuffle
        opacity: enabled ? 1 : 0.3
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        GlyphPath {
            anchors.centerIn: parent
            visible: !shufBtn.pip
            iconH: 13; vbX: 255; vbY: -1626; vbW: 2298; vbH: 1812
            col: shufBtn.picked ? (BarKit.MediaState.shuffleOn ? "#d9483f" : Qt.rgba(0.85, 0.28, 0.25, 0.5)) : BarKit.MediaState.shuffleOn ? "#ffffff" : (shufMa.containsMouse ? Theme.fg1 : Theme.fg2)
            Behavior on col { ColorAnimation { duration: Theme.animFast } }
            d: "M255 -208C255 -158 292 -125 347 -125H575C741 -125 836 -172 957 -312L1197 -592L1443 -304C1563 -164 1659 -117 1826 -117H2035V124C2035 164 2058 186 2099 186C2118 186 2136 180 2151 168L2529 -146C2561 -174 2561 -215 2529 -241L2151 -554C2136 -566 2118 -573 2099 -573C2058 -573 2035 -550 2035 -510V-284H1831C1721 -284 1649 -321 1563 -421L1307 -720L1563 -1019C1649 -1119 1721 -1156 1831 -1156H2035V-930C2035 -890 2058 -867 2099 -867C2118 -867 2136 -874 2151 -886L2529 -1199C2561 -1225 2561 -1266 2529 -1294L2151 -1608C2136 -1620 2118 -1626 2099 -1626C2058 -1626 2035 -1604 2035 -1564V-1323H1826C1659 -1323 1563 -1276 1443 -1136L1197 -848L957 -1128C836 -1268 741 -1315 575 -1315H347C292 -1315 255 -1282 255 -1232C255 -1182 293 -1149 347 -1149H580C682 -1149 751 -1112 838 -1011L1087 -720L838 -429C751 -328 682 -291 580 -291H347C293 -291 255 -258 255 -208Z"
        }
        GlyphPath {
            anchors.centerIn: parent
            visible: shufBtn.pip
            iconH: 14; vbX: 255; vbY: -1768; vbW: 2591; vbH: 2095
            col: shufBtn.picked ? "#d9483f" : shufMa.containsMouse ? "#ffffff" : Theme.fg2
            Behavior on col { ColorAnimation { duration: Theme.animFast } }
            d: "M569 -136H1236V17C1236 223 1341 327 1550 327H2533C2741 327 2846 223 2846 17V-631C2846 -837 2741 -941 2533 -941H2341V-1458C2341 -1664 2236 -1768 2028 -1768H569C359 -1768 255 -1664 255 -1458V-446C255 -240 359 -136 569 -136ZM571 -297C471 -297 416 -351 416 -455V-1449C416 -1553 471 -1607 571 -1607H2025C2124 -1607 2180 -1553 2180 -1449V-941H1550C1341 -941 1236 -838 1236 -631V-297ZM1042 -1342C1038 -1373 999 -1407 960 -1367L849 -1257L686 -1421C662 -1445 622 -1445 598 -1421C574 -1397 574 -1357 598 -1333L762 -1170L652 -1059C612 -1020 646 -981 677 -977L1038 -921C1056 -918 1072 -924 1084 -935C1095 -947 1101 -963 1098 -981Z"
        }
        MouseArea { id: shufMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: shufBtn.pip ? BarKit.MediaState.pictureInPicture() : BarKit.MediaState.toggleShuffle() }
    }

    // right: the audio output list
    Item {
        id: outBtn
        readonly property bool picked: BarKit.MediaState.btnShown === 3
        scale: picked ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        x: root.width - root.mx - 22; y: root.controlsY - 13
        width: 26; height: 26
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        GlyphPath {
            anchors.centerIn: parent
            iconH: 15; vbX: 255; vbY: -1878; vbW: 2289; vbH: 2311
            col: outBtn.picked ? "#d9483f" : BarKit.MediaState.outputsOpen ? "#ffffff" : (outMa.containsMouse ? Theme.fg1 : Theme.fg2)
            Behavior on col { ColorAnimation { duration: Theme.animFast } }
            d: "M525 -205H939V-357H533C451 -357 407 -400 407 -480V-1601C407 -1681 451 -1726 533 -1726H1218C1253 -1726 1285 -1712 1303 -1685L1305 -1676C1332 -1681 1366 -1683 1390 -1683H1487L1484 -1701C1452 -1810 1374 -1878 1227 -1878H525C347 -1878 255 -1785 255 -1605V-477C255 -297 346 -205 525 -205ZM709 -1428C709 -1320 796 -1231 906 -1231C922 -1231 930 -1232 939 -1234V-1263C939 -1291 941 -1320 944 -1340C940 -1337 925 -1333 906 -1333C852 -1333 810 -1375 810 -1428C810 -1481 852 -1525 906 -1525C939 -1525 974 -1503 986 -1487C999 -1515 1025 -1552 1043 -1569C1014 -1602 962 -1625 906 -1626C796 -1626 709 -1537 709 -1428ZM1075 -1271V159C1075 340 1165 433 1346 433H2272C2453 433 2544 340 2544 159V-1271C2544 -1453 2453 -1546 2272 -1546H1346C1165 -1546 1075 -1453 1075 -1271ZM1236 -1270C1236 -1346 1274 -1385 1352 -1385H2266C2343 -1385 2383 -1346 2383 -1270V157C2383 233 2343 272 2266 272H1352C1275 272 1236 233 1236 157ZM1809 -801C1931 -801 2029 -899 2029 -1021C2029 -1142 1931 -1238 1809 -1238C1688 -1238 1590 -1143 1590 -1021C1590 -898 1687 -801 1809 -801ZM554 -810C554 -615 709 -459 905 -459C920 -459 930 -459 939 -460V-669C931 -668 918 -667 904 -667C824 -667 762 -730 762 -808C762 -888 825 -951 908 -951C918 -951 931 -949 939 -947V-1158C932 -1158 921 -1160 905 -1160C710 -1160 554 -1003 554 -810ZM1809 -913C1749 -913 1703 -961 1703 -1021C1703 -1081 1749 -1128 1809 -1128C1868 -1128 1916 -1079 1916 -1021C1916 -961 1868 -913 1809 -913ZM1809 127C2027 127 2202 -47 2202 -266C2202 -484 2027 -658 1809 -658C1592 -658 1417 -483 1417 -266C1417 -48 1592 127 1809 127ZM1809 -105C1720 -105 1648 -175 1648 -266C1648 -358 1718 -429 1809 -429C1900 -429 1971 -358 1971 -266C1971 -175 1900 -105 1809 -105Z"
        }
        MouseArea { id: outMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: BarKit.MediaState.toggleOutputs() }
    }

    // transport
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.controlsY - height / 2
        spacing: 34
        enabled: BarKit.MediaState.active
        opacity: BarKit.MediaState.active ? 1 : 0.35
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 24; height: 20
            MaterialIcon {
                anchors.centerIn: parent; size: 19
                path: Icons.mediaBack; color: Theme.text
                opacity: prevMa.containsMouse ? 1 : 0.92
            }
            MouseArea { id: prevMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor; onClicked: BarKit.MediaState.previous() }
        }
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 24; height: 24
            scale: playMa.pressed ? 0.9 : 1
            Behavior on scale { SpringAnimation { spring: 6; damping: 0.4; epsilon: 0.001 } }
            // pause bars / play triangle; the triangle is nudged right so it looks centred
            GlyphPath {
                anchors.centerIn: parent
                visible: root.playing
                iconH: 18; col: Theme.text
                vbX: 255; vbY: -1549; vbW: 1220; vbH: 1654
                d: "M388 105H616C703 105 749 59 749 -29V-1416C749 -1508 703 -1549 616 -1549H388C301 -1549 255 -1504 255 -1416V-29C255 59 301 105 388 105ZM1115 105H1342C1430 105 1475 59 1475 -29V-1416C1475 -1508 1430 -1549 1342 -1549H1115C1027 -1549 981 -1504 981 -1416V-29C981 59 1027 105 1115 105Z"
            }
            GlyphPath {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: width * 0.16
                anchors.verticalCenterOffset: 0.5
                visible: !root.playing
                iconH: 19; col: Theme.text
                vbX: 255; vbY: -1562; vbW: 1493; vbH: 1680
                d: "M255 -28C255 71 312 118 380 118C410 118 441 108 472 92L1637 -589C1720 -637 1748 -670 1748 -722C1748 -775 1720 -807 1637 -855L472 -1536C441 -1553 410 -1562 380 -1562C312 -1562 255 -1515 255 -1416Z"
            }
            MouseArea { id: playMa; anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                onClicked: BarKit.MediaState.playPause() }
        }
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 24; height: 20
            MaterialIcon {
                anchors.centerIn: parent; size: 19
                path: Icons.mediaForward; color: Theme.text
                opacity: nextMa.containsMouse ? 1 : 0.92
            }
            MouseArea { id: nextMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor; onClicked: BarKit.MediaState.next() }
        }
    }
}
