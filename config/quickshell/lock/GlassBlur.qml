import QtQuick

// A smooth gaussian blur of `source` (its alpha) in two passes, for the glass clock's edge profile and shadow
// (lock/Clock.qml): `out` is the result (value = red + green / 255, see blur.frag), `sigma` in px. It only redraws when
// the source changes.
Item {
    id: root
    property Item source: null
    property real sigma: 4
    property alias out: down
    width: source ? source.width : 0
    height: source ? source.height : 0

    ShaderEffect {
        id: across
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true
        blending: false
        property real stored: 0
        property variant src: root.source
        property point dir: Qt.point(1 / width, 0)
        property real sigma: root.sigma
        fragmentShader: "blur.frag.qsb"
    }
    ShaderEffect {
        id: down
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true
        blending: false
        property real stored: 1
        property variant src: across
        property point dir: Qt.point(0, 1 / height)
        property real sigma: root.sigma
        fragmentShader: "blur.frag.qsb"
    }
}
