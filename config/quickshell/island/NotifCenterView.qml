import QtQuick
import "root:/theme"
import "root:/notifications"
import "root:/bar"

// "notifs" mode content — past (dismissed) notifications, grouped by app: one row per app (its newest
// notification, with a count and a stack look when it has several); Enter or a click opens a stack into
// its individual notifications, Esc goes back. Grouping is NotifCenterState.rows.
// History lives in memory only (Notifs.history). Shows up to 3 rows; the panel
// wraps to the rows present (geometry in NotifCenterState), and unselected icons
// sit concentric with the panel's bottom-left corner. Keyboard: Up/Down move,
// Delete arms, Enter commits (the row swipes out), Esc cancels (handled from
// shell.qml's scrim). At the right: Read all (double tick) level with the top
// row, the bins level with the bottom one; Tab picks them. Read all only dims
// the rows; the bins clear everything: Enter asks, Enter again clears.
//
// The list is backed by a ListModel mirrored from Notifs.history (instead of the
// plain array) so removing a row can slide the ones below it up, rather than
// rebuilding every delegate.
Item {
    id: root

    readonly property real iconCx: Theme.notchFlare + Theme.islandPanelRadius   // arc centre x
    readonly property real sideMargin: iconCx - 8.5                             // unselected: the icon (17px) is flush at the row's left edge, so its centre sits on the corner arc centre
    readonly property int  n: NotifCenterState.count

    function ago(t) {
        var s = Math.max(0, Math.floor((Date.now() - t) / 1000));
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }

    // ---- NotifCenterState.rows -> ListModel ---------------------------------
    ListModel { id: hist }
    function _key(e) { return e.time + "|" + e.summary + "|" + e.app + "|" + e.n; }
    function _entry(e) {
        return { app: e.app || "", icon: e.icon || "", matIcon: e.matIcon || "",
                 summary: e.summary || "", body: e.body || "", time: e.time || 0, seen: !!e.read, n: e.n || 1 };
    }
    function _rebuild(h) {
        hist.clear();
        for (var i = 0; i < h.length; i++) hist.append(_entry(h[i]));
    }
    function _sync() {
        var h = NotifCenterState.rows, c = hist.count;
        if (h.length === c && h.every((e, i) => _key(e) === _key(hist.get(i)))) {      // only read marks changed: keep the scroll
            for (var m = 0; m < c; m++) hist.setProperty(m, "seen", !!h[m].read);
            return;
        }
        if (h.length === c + 1) {                      // newest prepended
            var same = true;
            for (var i = 0; i < c; i++)
                if (_key(h[i + 1]) !== _key(hist.get(i))) { same = false; break; }
            if (same) { hist.insert(0, _entry(h[0])); return; }
        } else if (h.length === c - 1) {               // one removed
            for (var j = 0; j <= h.length; j++) {
                if (j === h.length || _key(h[j]) !== _key(hist.get(j))) {
                    var rest = true;
                    for (var k = j; k < h.length; k++)
                        if (_key(h[k]) !== _key(hist.get(k + 1))) { rest = false; break; }
                    if (rest) { hist.remove(j); return; }
                    break;
                }
            }
        }
        _rebuild(h);                                   // a stack changed, opened or closed, clear-all, cap trim ...
    }
    Component.onCompleted: _rebuild(NotifCenterState.rows)
    Connections { target: NotifCenterState; function onRowsChanged() { root._sync(); } }

    // opening or closing a stack: the rows fade in rather than swapping at once
    Connections {
        target: NotifCenterState
        function onOpenGroupChanged() { groupFade.restart(); }
    }
    NumberAnimation { id: groupFade; target: list; property: "opacity"; from: 0.25; to: 1; duration: 180; easing.type: Easing.OutCubic }

    Text {
        anchors.centerIn: parent
        visible: root.n === 0
        text: "No notifications"
        color: Theme.fg3
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    // Nerd-Font glyph button, same look as the launcher's check / cross.
    component GlyphBtn: Rectangle {
        property int codepoint: 0
        signal clicked()
        width: 18; height: 18; radius: 4
        color: gma.containsMouse ? Theme.bg3 : "transparent"
        Text {
            anchors.centerIn: parent
            text: Theme.glyph(codepoint)
            font.family: Theme.iconFont
            font.pixelSize: 15
            color: Theme.fg1
        }
        MouseArea { id: gma; anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }

    ListView {
        id: list
        anchors.left: parent.left;   anchors.leftMargin: root.sideMargin
        anchors.right: parent.right
        // room for the buttons: side by side on a single row, and more while the bins ask
        anchors.rightMargin: root.sideMargin + (!NotifCenterState.anything ? 0 : NotifCenterState.askClear ? 70 : NotifCenterState.rowsFor(root.n) === 1 ? 56 : 26)
        Behavior on anchors.rightMargin { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        anchors.bottom: parent.bottom; anchors.bottomMargin: NotifCenterState.padBottom
        height: NotifCenterState.viewportH(root.n)
        Behavior on height { NumberAnimation { duration: NotifCenterState.resizeMs; easing.type: Easing.InOutCubic } }
        clip: true
        spacing: NotifCenterState.rowGap
        model: hist
        boundsBehavior: Flickable.StopAtBounds
        highlightFollowsCurrentItem: false

        // rows below a removed/inserted one slide, in step with the panel resize
        displaced: Transition {
            NumberAnimation { properties: "y"; duration: NotifCenterState.resizeMs; easing.type: Easing.InOutCubic }
        }

        Connections {
            target: NotifCenterState
            function onSelChanged() { if (NotifCenterState.count > 0) list.positionViewAtIndex(NotifCenterState.sel, ListView.Contain); }
        }

        delegate: Item {
            id: row
            required property int index
            required property string app
            required property string icon
            required property string matIcon
            required property string summary
            required property string body
            required property real time
            required property bool seen
            required property int n

            readonly property bool selected: NotifCenterState.sel === index && !NotifCenterState.onClear && !NotifCenterState.pickRead
            // a read row is dim, a little less so when selected
            property real ink: !seen || armed ? 1 : selected ? 0.65 : 0.4
            Behavior on ink { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            readonly property bool armed: selected && NotifCenterState.armed
            width: list.width
            height: NotifCenterState.rowH

            // swipe-out on delete (the row slides off to the right and fades)
            property real swipeX: 0
            transform: Translate { x: row.swipeX }
            opacity: Math.max(0, 1 - row.swipeX / (row.width * 0.7))
            Connections {
                target: NotifCenterState
                function onSwipeIndexChanged() { if (NotifCenterState.swipeIndex === row.index) swipeAnim.restart(); }
                function onClearingChanged() { if (NotifCenterState.clearing) swipeAnim.restart(); }
            }
            NumberAnimation {
                id: swipeAnim
                target: row; property: "swipeX"; from: 0; to: row.width + 20
                duration: 240; easing.type: Easing.InCubic
                onFinished: NotifCenterState.finishRemove(row.index)
            }

            // Selected = a bar on the left (same as the app search rows), not a filled
            // background. The bar takes the icon's old spot at the row's left edge and
            // the icon + text slide right to make room, so UNselected icons can sit
            // exactly concentric with the panel corner with no reserved bar gap.
            property real shift: row.selected ? 8 : 0
            Behavior on shift { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: parent.height - 4
                radius: 1.5
                color: Theme.fg0
                visible: row.selected
            }

            Item {
                id: ic
                opacity: row.ink
                width: 17; height: 17
                anchors.left: parent.left; anchors.leftMargin: row.shift
                anchors.verticalCenter: parent.verticalCenter
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: !!row.matIcon
                    path: row.matIcon
                    size: 15
                    color: Theme.fg1
                }
                AppIcon {
                    anchors.fill: parent
                    visible: !row.matIcon
                    iconName: row.icon
                    size: 17
                }
            }

            Text {
                opacity: row.ink
                anchors.left: ic.right; anchors.leftMargin: 8
                anchors.right: badge.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: (row.armed && NotifCenterState.armedAll) ? "Clear all from " + row.app + "?"
                    : row.summary ? row.summary + (row.body ? "  ·  " + row.body : "")
                                  : (row.body || row.app)
                color: Theme.fg0
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                elide: Text.ElideRight
            }

            // count of a stack: how many notifications from this app it holds
            Rectangle {
                id: badge
                opacity: row.ink
                visible: row.n > 1
                anchors.right: rightSlot.left; anchors.rightMargin: row.n > 1 ? 8 : 0
                anchors.verticalCenter: parent.verticalCenter
                width: row.n > 1 ? Math.max(16, badgeText.implicitWidth + 8) : 0
                height: 15; radius: 7.5
                color: row.selected ? Theme.fg1 : Theme.bg3
                Text {
                    id: badgeText
                    anchors.centerIn: parent
                    text: row.n
                    color: row.selected ? Theme.bg0 : Theme.fg1
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                }
            }
            // right slot: time -> trash (selected) -> check / cross (armed)
            Item {
                id: rightSlot
                anchors.right: parent.right; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: row.armed ? 39 : 18; height: 18
                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.selected
                    opacity: Math.max(row.ink, 0.75)              // already grey: dimmed less than the rest
                    text: root.ago(row.time)
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: row.selected && !row.armed
                    path: Icons.trash
                    size: 13
                    color: trashMa.containsMouse ? Theme.danger : Theme.fg1
                    MouseArea { id: trashMa; anchors.fill: parent; anchors.margins: -5
                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { NotifCenterState.sel = row.index; NotifCenterState.arm(); } }
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 3
                    visible: row.armed
                    GlyphBtn { codepoint: 0xF058; onClicked: NotifCenterState.commit() }
                    GlyphBtn { codepoint: 0xF057; onClicked: NotifCenterState.cancel() }
                }
            }

            // hover selects; a click opens a stack (below the trash / check buttons, which keep their clicks)
            MouseArea {
                z: -1
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: row.n > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: { if (NotifCenterState.swipeIndex < 0 && !NotifCenterState.clearing) { NotifCenterState.armed = false; NotifCenterState.askClear = false; NotifCenterState.onClear = false; NotifCenterState.pickRead = false; NotifCenterState.sel = row.index; NotifCenterState.enter(); } }
                onEntered: if (NotifCenterState.swipeIndex < 0 && (NotifCenterState.sel !== row.index || NotifCenterState.pickRead || (NotifCenterState.onClear && !NotifCenterState.askClear))) { NotifCenterState.armed = false; NotifCenterState.onClear = false; NotifCenterState.pickRead = false; NotifCenterState.askClear = false; NotifCenterState.sel = row.index; }
            }
        }
    }

    // Read all: level with the top row, over the bins; on a single row it stands to their left, and gives way when they ask
    MaterialIcon {
        id: readBtn
        readonly property bool single: NotifCenterState.rowsFor(root.n) === 1
        property real sideT: single ? 1 : 0
        Behavior on sideT { NumberAnimation { duration: NotifCenterState.resizeMs; easing.type: Easing.InOutCubic } }
        visible: NotifCenterState.anything && opacity > 0.01
        x: root.width - root.iconCx - width / 2 - sideT * 30
        y: list.y + NotifCenterState.rowH / 2 - height / 2
        path: Icons.doneAll
        size: 19
        color: NotifCenterState.pickRead ? "#d9483f" : readMa.containsMouse && NotifCenterState.canRead ? "#ffffff" : Theme.fg1
        Behavior on color { ColorAnimation { duration: 160 } }
        scale: NotifCenterState.pickRead ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        opacity: NotifCenterState.askClear && single ? 0 : NotifCenterState.canRead ? 1 : 0.35
        Behavior on opacity { NumberAnimation { duration: 160 } }
        MouseArea { id: readMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: NotifCenterState.canRead ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: NotifCenterState.readAll() }
    }

    // Clear all: the file shelf's bins, centred on the bottom row and on the bottom-right corner's arc, as the rows'
    // icons are on the left one. Red and a little larger when picked; asking, they slide left and the tick and cross show
    Item {
        id: bins
        readonly property real rowY: root.height - NotifCenterState.padBottom - NotifCenterState.rowH / 2
        visible: NotifCenterState.anything
        width: binsIcon.width; height: binsIcon.height
        // only the step aside for the tick and cross is animated: x itself follows the panel, which is still growing as it opens
        property real askT: NotifCenterState.askClear ? 1 : 0
        Behavior on askT { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        x: root.width - root.iconCx - width / 2 - askT * (confirmAll.width + 18 - width / 2)
        y: rowY - height / 2
        GlyphPath {
            id: binsIcon
            iconH: 18
            vbX: 255; vbY: -2131; vbW: 2166; vbH: 2819
            col: NotifCenterState.onClear ? "#d9483f" : binsMa.containsMouse ? "#ffffff" : Theme.fg1
            Behavior on col { ColorAnimation { duration: 160 } }
            scale: NotifCenterState.onClear && !NotifCenterState.askClear ? 1.15 : 1
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            d: "M560 -1594H679L685 -1465H918C1056 -1465 1159 -1440 1266 -1330L1387 -1208V-1370C1387 -1407 1414 -1431 1453 -1431C1492 -1431 1519 -1407 1519 -1370V-1073L1711 -877L1726 -1370C1727 -1408 1753 -1431 1790 -1431C1830 -1431 1855 -1407 1854 -1370L1837 -748C1931 -643 1951 -551 1951 -406V92H1958C2074 75 2152 -13 2158 -140L2227 -1594H2346C2388 -1594 2421 -1629 2421 -1670C2421 -1711 2388 -1745 2346 -1745H1890V-1898C1890 -2043 1796 -2131 1642 -2131H1262C1108 -2131 1014 -2043 1014 -1898V-1745H560C520 -1745 485 -1711 485 -1670C485 -1628 520 -1594 560 -1594ZM1173 -1888C1173 -1945 1213 -1982 1273 -1982H1631C1691 -1982 1731 -1945 1731 -1888V-1745H1173ZM565 688H1505C1712 688 1815 582 1815 374V-416H1117C988 -416 928 -477 928 -605V-1329H565C359 -1329 255 -1223 255 -1015V374C255 583 358 688 565 688ZM1116 -553H1797C1787 -591 1764 -628 1719 -674L1185 -1218C1141 -1263 1103 -1293 1064 -1304V-604C1064 -570 1082 -553 1116 -553Z"
        }
        MouseArea { id: binsMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NotifCenterState.armClear() }
    }
    ConfirmButtons {
        id: confirmAll
        x: root.width - root.iconCx + 9 - width
        y: bins.rowY - height / 2
        opacity: NotifCenterState.askClear ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        visible: opacity > 0.01
        onAccepted: NotifCenterState.commitClear()
        onRejected: NotifCenterState.cancel()
    }
}
