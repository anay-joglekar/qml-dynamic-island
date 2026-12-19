import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "root:/theme"

// Purely decorative — the laptop panel's actual glass cutout is a hard
// rectangle; this paints small black rounded caps over its 4 corners so the
// visible screen READS as physically rounded, in the same black the notch
// itself is filled with (island/IslandShape.qml's fillColor, "#000000").
// Never toggled, never interactive: click-through, no keyboard focus, no
// exclusive zone — same reasoning as osd/CursorLocator.qml.
//
// The caps themselves are osd/CornerCaps.qml (shared with the lock screen).
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: root
        required property ShellScreen modelData
        screen: modelData

        visible: true
        color: "transparent"
        exclusiveZone: -1
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "qs-screen-corners"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors { top: true; left: true }
        implicitWidth: screen ? screen.width : 1
        implicitHeight: screen ? screen.height : 1
        mask: Region {}   // click-through — purely visual, never eats input

        CornerCaps { anchors.fill: parent }
    }
}
