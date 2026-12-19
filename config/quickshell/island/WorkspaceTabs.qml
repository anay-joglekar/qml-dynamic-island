import QtQuick
import Quickshell.Hyprland
import "root:/theme"
import "root:/anim"
import "root:/bar"
import "wsGlyph.js" as WsGlyph

// Super+Shift+W full workspace overview — content of the wide-stadium mode,
// shown INSIDE Island.qml (gated on shape.wsT / mode === "workspace").
// Distinct from Super+W's per-monitor glance (Island.qml's wsGlanceHost) —
// this is the full all-workspaces switcher, focused-screen-only: a click or
// the keyboard (WorkspaceState) jumps and closes it. One tab per ACTIVE workspace (has a window, or is focused)
// — 3 open → 3 tabs. Ten fixed slots; each tab's width Bouncy-animates
// 0 ↔ 44 the same way the old bar/Workspaces.qml did (two independent
// Behaviors: delegate implicitWidth + inner cell width). Occupied tab → the
// most-recent app glyph; empty tab → its number (10 → "D"). A Theme.prompt
// blob springs between focused tabs (spring on the CENTRE, not x) with a
// zoom-collapse pop. Purely a view.
Item {
    id: root

    readonly property int tabH: 22
    readonly property int tabW: 44
    readonly property int tabGap: 6

    readonly property int focusedWs:
        (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id >= 1
                                   && Hyprland.focusedWorkspace.id <= 10)
            ? Hyprland.focusedWorkspace.id : -1

    // focused tab geometry, published by the focused face slot below
    property real focX: 0
    property real focW: tabW

    readonly property real tabsW: baseRow.width
    implicitWidth: tabsW
    implicitHeight: tabH

    // toplevels don't push live change signals — nudge a refresh while open
    property int icoTick: 0
    Timer {
        interval: 1200; repeat: true; triggeredOnStart: true
        running: WorkspaceState.overviewOpen
        onTriggered: { if (Hyprland.refreshToplevels) Hyprland.refreshToplevels(); root.icoTick++; }
    }

    // ── model helpers ───────────────────────────────────────────────────
    function wsExists(id) {
        var l = Hyprland.workspaces.values;
        for (var i = 0; i < l.length; ++i) if (l[i].id === id) return true;
        return false;
    }
    function activeAt(id) { return wsExists(id) || root.focusedWs === id; }
    function anyActiveBefore(id) {
        for (var i = 1; i < id; ++i) if (activeAt(i)) return true;
        return false;
    }

    // most-recently-focused window's glyph for a workspace, or null if empty
    function glyphOf(wsId) {
        var all = Hyprland.toplevels.values;
        var tl = [];
        for (var i = 0; i < all.length; ++i) {
            var o = all[i].lastIpcObject;
            if (o && o.workspace && o.workspace.id === wsId) tl.push(all[i]);
        }
        if (!tl.length) return null;
        tl.sort(function (a, b) {
            var fa = (a.lastIpcObject && a.lastIpcObject.focusHistoryID !== undefined) ? a.lastIpcObject.focusHistoryID : 9999;
            var fb = (b.lastIpcObject && b.lastIpcObject.focusHistoryID !== undefined) ? b.lastIpcObject.focusHistoryID : 9999;
            return fa - fb;
        });
        var o = tl[0].lastIpcObject;
        return WsGlyph.glyphFor(o ? o.class : "", o ? o.title : "");
    }

    Item {
        id: tabsWrap
        width: baseRow.width
        height: root.tabH
        anchors.centerIn: parent

        // layer 1 — unlit sub-pill backgrounds
        Row {
            id: baseRow
            spacing: 0
            Repeater {
                model: 10
                delegate: Item {
                    id: be
                    required property int index
                    readonly property int wsId: index + 1
                    readonly property bool active: root.activeAt(wsId)
                    readonly property real body: active ? root.tabW : 0
                    readonly property real lead: (active && root.anyActiveBefore(wsId)) ? root.tabGap : 0
                    implicitWidth: lead + body
                    implicitHeight: root.tabH
                    Behavior on implicitWidth { Bouncy {} }

                    Rectangle {
                        x: be.lead
                        width: be.body
                        height: root.tabH
                        radius: height / 2
                        color: Theme.bg2
                        scale: WorkspaceState.pick === be.wsId ? 1.15 : 1       // the keyboard's pick is a little larger
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        opacity: be.body > 0 ? 1 : 0
                        Behavior on width   { Bouncy {} }
                        Behavior on opacity { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // layer 2 — lit blob highlight, springs between focused tabs.
        // Spring is on `cx` (the centre), NOT `x` — so the blobZoom width pop
        // just re-centres x instantly and never perturbs the travel spring.
        Rectangle {
            id: blob
            property real collapse: 0
            property real cx: root.focX + root.focW / 2
            visible: root.focusedWs >= 1
            scale: WorkspaceState.pick > 0 && WorkspaceState.pick === root.focusedWs ? 1.15 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            width: root.tabH + (root.focW - root.tabH) * (1 - collapse)
            height: root.tabH - root.tabH * 0.10 * collapse
            x: cx - width / 2
            y: (root.tabH - height) / 2
            radius: height / 2
            color: Theme.prompt
            Behavior on cx { Springy {} }
        }
        Connections {
            target: root
            function onFocusedWsChanged() { if (root.focusedWs >= 1) blobZoom.restart(); }
        }
        SequentialAnimation {
            id: blobZoom
            NumberAnimation { target: blob; property: "collapse"; to: 1; duration: 120; easing.type: Easing.OutQuad }
            NumberAnimation { target: blob; property: "collapse"; to: 0; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.8 }
        }

        // layer 3 — faces (glyph / number)
        Row {
            id: faceRow
            spacing: 0
            Repeater {
                model: 10
                delegate: Item {
                    id: slot
                    required property int index
                    readonly property int wsId: index + 1
                    readonly property bool active: root.activeAt(wsId)
                    readonly property bool focused: root.focusedWs === wsId
                    readonly property color faceColor: focused ? Theme.bg0 : Theme.text
                    readonly property var glyph: {
                        Hyprland.toplevels.values; Hyprland.workspaces.values; root.icoTick;
                        return root.glyphOf(wsId);
                    }
                    readonly property bool occ: glyph !== null
                    readonly property bool isSvg: typeof glyph === "string"
                    readonly property real body: active ? root.tabW : 0
                    readonly property real lead: (active && root.anyActiveBefore(wsId)) ? root.tabGap : 0

                    implicitWidth: lead + body
                    implicitHeight: root.tabH
                    Behavior on implicitWidth { Bouncy {} }

                    function publish() { if (focused) { root.focX = x + lead; root.focW = body; } }
                    onXChanged: publish()
                    onFocusedChanged: publish()
                    onBodyChanged: publish()
                    onLeadChanged: publish()
                    Component.onCompleted: publish()

                    Item {
                        id: cell
                        x: slot.lead
                        width: slot.body
                        height: root.tabH
                        opacity: slot.body > 0 ? 1 : 0
                        clip: true
                        scale: WorkspaceState.pick === slot.wsId ? 1.15 : 1
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Behavior on width   { Bouncy {} }
                        Behavior on opacity { NumberAnimation { duration: Theme.animMed } }

                        // click a tab to jump there
                        MouseArea {
                            anchors.fill: parent
                            enabled: slot.body > 0
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WorkspaceState.go(slot.wsId)
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !slot.occ
                            text: slot.wsId === 10 ? "D" : String(slot.wsId)
                            color: slot.faceColor
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            font.weight: Font.Bold
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        }
                        WsIcon {
                            anchors.centerIn: parent
                            visible: slot.occ && !slot.isSvg
                            codepoint: (slot.occ && !slot.isSvg) ? slot.glyph : 0
                            color: slot.faceColor
                            size: Theme.fontSize + 1
                            fillRatio: codepoint === 0xF9101 ? 0.92 : 0.82
                        }
                        AppIcon {
                            anchors.centerIn: parent
                            visible: slot.occ && slot.isSvg
                            // `mono`+`tint` (MultiEffect colorize+brightness) does
                            // NOT reliably recolor these icons to match faceColor —
                            // verified still wrong (too dark) on both the white and
                            // "-dark" source. Dropped that entirely; use the same
                            // proven dual-file swap bar/Workspaces.qml already does:
                            // the plain file (white) on the dark unfocused pill, the
                            // "-dark" file (black) on the light focused blob.
                            iconName: (slot.occ && slot.isSvg)
                                      ? String(slot.glyph) + (slot.focused ? "-dark" : "")
                                      : ""
                            size: Theme.fontSize + 1
                        }
                    }
                }
            }
        }
    }
}
