import QtQuick
import QtQuick.Effects
import "root:/theme"
import "root:/island"

// Lock-screen clock: big centred time. It is liquid glass, drawn by lock/glassclock.frag over
// the wallpaper behind it (`backdrop`, set by Lock.qml): the digits' rounded edges bend it like a lens, a a hairline catches the light and a soft shadow lifts them off. Typeface: Google Sans Flex, extra
// bold, fully rounded, at its display optical size. Hour/minute digits flip on change via island/FlipChar.qml, as the
// desktop notch's clock does.
Column {
    id: root

    // an Item holding the wallpaper, blur and dim to sample as the glass backdrop
    property Item backdrop: null
    // true while that backdrop is still changing (the lock-in blur ramp)
    property bool backdropLive: false

    property var now: new Date()
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.now = new Date() }

    readonly property int hour24: root.now.getHours()
    readonly property int hour: hour24 % 12 || 12
    readonly property int minute: root.now.getMinutes()

    // true: hours stacked over minutes (no colon), false: hours:minutes in a row
    property bool vertical: true
    // the glass: width of the rounded edge (px) and how far it bends what is behind (px)
    property real bevelSigma: 4.5
    property real bend: 30
    readonly property int timePx: 158
    readonly property string face: "Google Sans Flex"
    readonly property var axes: ({ "wght": 800, "ROND": 100, "opsz": 120 })
    readonly property int faceWeight: Font.ExtraBold   // for fonts without a weight axis
    // the default text drawing builds 158 px curves from short straight pieces, which the glass edge shows up
    readonly property int digitRender: Text.CurveRendering

    Item {
        id: timeBox
        anchors.horizontalCenter: parent.horizontalCenter
        // a margin around the digits for the blur, the lens and the shadow
        readonly property real pad: 40
        width: (root.vertical ? timeCol.width : timeRow.width) + 2 * pad
        height: (root.vertical ? timeCol.height : timeRow.height) + 2 * pad

        // the digits, solid white, on a transparent item the size of the whole box: the shape
        // the glass shader reads
        Item {
            id: maskItem
            width: timeBox.width; height: timeBox.height
            visible: false
            layer.enabled: true
            // drawn at twice the screen's resolution and averaged down, for smooth edges
            layer.textureSize: Qt.size(Math.ceil(width * 2 * Screen.devicePixelRatio), Math.ceil(height * 2 * Screen.devicePixelRatio))
            layer.smooth: true
            Row {
                id: timeRow
                visible: !root.vertical
                x: timeBox.pad; y: timeBox.pad
                FlipChar {
                    value: String(Math.floor(root.hour / 10))   // always two digits: 04, not 4
                    pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                }
                FlipChar {
                    value: String(root.hour % 10)
                    pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    // in this row the colon's line box sits about 0.097 em lower than the
                    // digits' glyphs (measured), so it is lifted to the digits' centre
                    anchors.verticalCenterOffset: -root.timePx * 0.097
                    text: ":"
                    color: "white"
                    font.family: root.face
                    font.pixelSize: root.timePx
                    font.variableAxes: root.axes
                    font.weight: root.faceWeight; renderType: root.digitRender
                }
                FlipChar {
                    value: String(Math.floor(root.minute / 10))
                    pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                }
                FlipChar {
                    value: String(root.minute % 10)
                    pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                }
            }
            // stacked: hours over minutes, each centred
            Column {
                id: timeCol
                visible: root.vertical
                x: timeBox.pad; y: timeBox.pad
                spacing: -root.timePx * 0.36
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    FlipChar {
                        value: String(Math.floor(root.hour / 10))   // always two digits: 04, not 4
                        pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                    }
                    FlipChar {
                        value: String(root.hour % 10)
                        pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                    }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    FlipChar {
                        value: String(Math.floor(root.minute / 10))
                        pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                    }
                    FlipChar {
                        value: String(root.minute % 10)
                        pixelSize: root.timePx; textColor: "white"; fontFamily: root.face; variableAxes: root.axes; weight: root.faceWeight; renderType: root.digitRender
                    }
                }
            }
        }

        // the digits blurred a little (the profile of the glass edge), barely (its hairline) and much more (the shadow)
        GlassBlur { id: lineBlur; source: maskItem; sigma: 1.1 }
        GlassBlur { id: edgeBlur; source: maskItem; sigma: root.bevelSigma }
        GlassBlur { id: shadowBlur; source: maskItem; sigma: 9 }

        // the wallpaper under the clock box, cut out of the backdrop. Refreshed on the lock-in blur ramp, and in the same
        // frame as any move of the clock (the notch above it changing shape pushes it down), so the glass never trails
        ShaderEffectSource {
            id: bdSource
            sourceItem: root.backdrop
            live: root.backdropLive
            visible: false
            recursive: false
        }
        function syncBackdrop() {
            if (!root.backdrop || width <= 0 || height <= 0) return;
            const p = timeBox.mapToItem(root.backdrop, 0, 0);
            const q = timeBox.mapToItem(root.backdrop, width, height);
            const r = Qt.rect(p.x, p.y, q.x - p.x, q.y - p.y);
            if (r !== bdSource.sourceRect && (Math.abs(r.x - bdSource.sourceRect.x) > 0.05 || Math.abs(r.y - bdSource.sourceRect.y) > 0.05
                    || Math.abs(r.width - bdSource.sourceRect.width) > 0.05 || Math.abs(r.height - bdSource.sourceRect.height) > 0.05)) {
                bdSource.sourceRect = r;
                bdSource.scheduleUpdate();
            }
        }
        onXChanged: syncBackdrop()
        onYChanged: syncBackdrop()
        onWidthChanged: syncBackdrop()
        onHeightChanged: syncBackdrop()
        // a fallback for moves higher up, which send none of these signals
        Timer { interval: 120; running: root.visible && root.opacity > 0; repeat: true; triggeredOnStart: true; onTriggered: timeBox.syncBackdrop() }
        Connections {
            target: root
            function onBackdropChanged() { timeBox.syncBackdrop() }
            function onXChanged() { timeBox.syncBackdrop() }
            function onYChanged() { timeBox.syncBackdrop() }
            function onScaleChanged() { timeBox.syncBackdrop() }
        }

        ShaderEffect {
            anchors.fill: parent
            property variant mask: maskItem
            property variant bevel: edgeBlur.out
            property variant soft: shadowBlur.out
            property variant backdrop: bdSource
            property variant fine: lineBlur.out
            property size texel: Qt.size(1 / width, 1 / height)
            property real bend: root.bend
            property real dispersion: 0.10
            property real tint: 0.10
            property real lift: 0.22
            property real saturation: 1.35
            property real rim: 0.66
            property real shadow: 0.35
            property real sigma: root.bevelSigma
            fragmentShader: "glassclock.frag.qsb"
        }
    }
}
