import QtQuick

// One of a shelf row's right-hand states ("missing", trash, "Copied", tick and cross), cross-fading with the others.
Item {
    property bool on: false
    anchors.right: parent ? parent.right : undefined
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    width: childrenRect.width
    height: 18
    opacity: on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 140 } }
    visible: opacity > 0.01
}
