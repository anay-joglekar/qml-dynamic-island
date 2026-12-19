import QtQuick
import "root:/theme"

// "shelf" mode content, two levels. The folders: one per file type on the left, no paths; on the right Clear all above
// the number of files. Enter opens a folder and lists its file names (Enter on one copies its full path); Esc or Left
// goes back. Backspace arms removing the pick from the shelf and Enter confirms. Keys are in shell.qml, state in
// ShelfState.
//
// Motion, in step with the panel's own resize (ShelfState.resizeMs, OutCubic):
//   - everything hangs from the top edge (the bezel), so a height change never drags the content along;
//   - the two levels are two layers that slide past each other, one fading out before the other fades in, each centred
//     at its own width so nothing reflows while the panel resizes;
//   - both lists are ListModels edited item by item: a removed file swipes out and a removed folder shrinks away while
//     the rest slide into the gap (the notification panel's delete);
//   - the file layer only follows the shelf while it is open, so on the way out it keeps showing the folder left.
Item {
    id: root
    clip: true

    readonly property int padTop: 20
    readonly property int ms: ShelfState.resizeMs
    property bool jump: false           // set while snapping to a fresh shelf: no animation
    property bool foldersMove: false    // whether the next folder / file list change animates
    property bool filesMove: false

    // 0 the folders .. 1 inside a folder
    property real depth: ShelfState.inside ? 1 : 0
    Behavior on depth { enabled: !root.jump; NumberAnimation { duration: root.ms; easing.type: Easing.OutCubic } }

    // 0 the file list .. 1 the conversions of one file
    property real convT: ShelfState.converting ? 1 : 0
    Behavior on convT { enabled: !root.jump; NumberAnimation { duration: root.ms; easing.type: Easing.OutCubic } }

    // what the file layer shows, frozen while it is not the open level
    property string listKey: ""
    property string listTitle: ""
    property int listRows: 0
    property int listW: 240

    ListModel { id: folderModel }
    ListModel { id: fileModel }

    // make `m` match `rows` (each has a unique `key`) with single removes, moves and inserts, so the views can animate
    function _edit(m, rows) {
        const want = {};
        for (const r of rows) want[r.key] = true;
        for (let i = m.count - 1; i >= 0; --i) if (!want[m.get(i).key]) m.remove(i);
        for (let i = 0; i < rows.length; ++i) {
            if (i < m.count && m.get(i).key === rows[i].key) { m.set(i, rows[i]); continue; }
            let j = i + 1;
            while (j < m.count && m.get(j).key !== rows[i].key) ++j;
            if (j < m.count) { m.move(j, i, 1); m.set(i, rows[i]); }
            else m.insert(i, rows[i]);
        }
    }
    function sync() {
        foldersMove = !jump && folderModel.count > 0;
        _edit(folderModel, ShelfState.groups.map(g => ({ key: g.type, files: g.files.length })));
        if (ShelfState.inside) {
            filesMove = !jump && listKey === ShelfState.folder;
            if (listKey !== ShelfState.folder) fileModel.clear();
            listKey = ShelfState.folder;
            listTitle = ShelfState.folder + " · " + ShelfState.shown.length + (ShelfState.shown.length === 1 ? " file" : " files");
            listRows = Math.min(ShelfState.shown.length, ShelfState.maxRows);
            listW = ShelfState.filesW;
            _edit(fileModel, ShelfState.shown.map(f => ({ key: f.path, name: f.name, where: ShelfState.hint(f), gone: f.missing, conv: ShelfState.canConvert(f.name) })));
        }
        Qt.callLater(follow);
    }
    function follow() {
        if (ShelfState.inside) files.positionViewAtIndex(ShelfState.sel, ListView.Contain);
        else folders.positionViewAtIndex(ShelfState.tab, ListView.Contain);
    }
    // callLater: several of these change together, and the sync must see all of them
    Connections {
        target: ShelfState
        function onFilesChanged() { Qt.callLater(root.sync); }
        function onConvExtsChanged() { Qt.callLater(root.sync); }
        function onInsideChanged() { if (!ShelfState.inside) root.filesMove = false; Qt.callLater(root.sync); }
        function onTabChanged() { Qt.callLater(root.sync); }
        function onSelChanged() { Qt.callLater(root.follow); }
        function onFresh() {
            root.jump = true;
            root.listKey = "";
            fileModel.clear(); folderModel.clear();
            root.sync();
            Qt.callLater(() => root.jump = false);
        }
    }
    Component.onCompleted: sync()

    // ── the folders ──────────────────────────────────────────────────────
    Item {
        id: folderPage
        property real stripW: ShelfState.stripW
        Behavior on stripW { enabled: root.foldersMove; NumberAnimation { duration: root.ms; easing.type: Easing.OutCubic } }
        width: stripW - 8 + ShelfState.sideGap + ShelfState.sideW
        height: ShelfState.tabsH + ShelfState.rowH
        x: (root.width - width) / 2 - 34 * root.depth
        y: root.padTop

        // gone by the half-way point on the way in; and faded out ahead of the panel when the shelf empties
        property real clearT: ShelfState.clearing || ShelfState.total === 0 ? 0 : 1
        Behavior on clearT { enabled: !root.jump; NumberAnimation { duration: 130 } }
        opacity: Math.max(0, 1 - root.depth * 2) * clearT
        visible: opacity > 0.01

        // the folders; the picked one is red and a little larger
        ListView {
            id: folders
            x: -8                                   // the first icon lines up with the panel's left margin
            width: folderPage.stripW                // whole folders only, so scrolling never cuts one in half
            height: ShelfState.tabsH
            orientation: ListView.Horizontal
            spacing: ShelfState.cellGap
            clip: true
            interactive: false
            model: folderModel
            currentIndex: ShelfState.tab
            highlightRangeMode: ListView.ApplyRange          // many types: scrolls to keep the picked folder in view
            preferredHighlightBegin: 0
            preferredHighlightEnd: width
            highlightMoveDuration: 200

            add: Transition {
                enabled: root.foldersMove
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
                NumberAnimation { property: "scale"; from: 0.6; to: 1; duration: 220; easing.type: Easing.OutCubic }
            }
            displaced: Transition {
                enabled: root.foldersMove
                NumberAnimation { properties: "x"; duration: root.ms; easing.type: Easing.OutCubic }
                NumberAnimation { properties: "opacity,scale"; to: 1; duration: 150 }
            }
            moveDisplaced: displaced
            move: displaced

            delegate: Item {
                id: tabItem
                required property string key
                required property int files
                required property int index
                readonly property bool selected: index === ShelfState.tab && !ShelfState.onClear
                width: ShelfState.cellW
                height: ShelfState.tabsH

                Item {
                    id: tabBody
                    anchors.fill: parent
                    property real out: ShelfState.leavingFolder === tabItem.key ? 1 : 0
                    Behavior on out { NumberAnimation { duration: 200; easing.type: Easing.InCubic } }
                    opacity: 1 - out
                    scale: 1 - 0.4 * out

                    FileTypeIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 8
                        label: tabItem.key
                        col: tabItem.selected ? "#d9483f" : "#f5f5f7"
                        Behavior on col { ColorAnimation { duration: 160 } }
                        scale: tabItem.selected ? 1.15 : 1
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        opacity: tabItem.selected ? 1 : 0.55
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 43
                        text: tabItem.files
                        color: tabItem.selected ? Theme.fg0 : Theme.fg3
                        Behavior on color { ColorAnimation { duration: 160 } }
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                    }
                }
                TapHandler { onTapped: { ShelfState.cancel(); ShelfState.onClear = false; ShelfState.tab = tabItem.index; ShelfState.enter(); } }
            }
        }

        // right of the folders: Clear all level with the icons, the number of files level with their counts. A fixed
        // width, so the folders do not move when Clear all asks
        Item {
            id: side
            readonly property bool asking: ShelfState.armKind === "all"
            anchors.right: parent.right
            width: ShelfState.sideW
            height: ShelfState.tabsH

            // Clear all, as the author's icon (bins), no words: picked with Tab or Up (red and a little larger, like the shell's
            // other Tab picks). Once armed the icon stays red, slides left, and the tick and cross fade in beside it
            Item {
                id: button
                anchors.right: parent.right
                anchors.rightMargin: side.asking ? confirmAll.width + 10 : 0
                Behavior on anchors.rightMargin { enabled: !root.jump; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                y: 22 - height / 2
                width: clearIcon.width
                height: clearIcon.height

                GlyphPath {
                    id: clearIcon
                    iconH: 24
                    vbX: 255; vbY: -2131; vbW: 2166; vbH: 2819
                    col: ShelfState.onClear || side.asking ? "#d9483f" : clearMa.containsMouse ? "#ffffff" : "#f5f5f7"
                    Behavior on col { ColorAnimation { duration: 160 } }
                    scale: ShelfState.onClear && !side.asking ? 1.15 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    d: "M560 -1594H679L685 -1465H918C1056 -1465 1159 -1440 1266 -1330L1387 -1208V-1370C1387 -1407 1414 -1431 1453 -1431C1492 -1431 1519 -1407 1519 -1370V-1073L1711 -877L1726 -1370C1727 -1408 1753 -1431 1790 -1431C1830 -1431 1855 -1407 1854 -1370L1837 -748C1931 -643 1951 -551 1951 -406V92H1958C2074 75 2152 -13 2158 -140L2227 -1594H2346C2388 -1594 2421 -1629 2421 -1670C2421 -1711 2388 -1745 2346 -1745H1890V-1898C1890 -2043 1796 -2131 1642 -2131H1262C1108 -2131 1014 -2043 1014 -1898V-1745H560C520 -1745 485 -1711 485 -1670C485 -1628 520 -1594 560 -1594ZM1173 -1888C1173 -1945 1213 -1982 1273 -1982H1631C1691 -1982 1731 -1945 1731 -1888V-1745H1173ZM565 688H1505C1712 688 1815 582 1815 374V-416H1117C988 -416 928 -477 928 -605V-1329H565C359 -1329 255 -1223 255 -1015V374C255 583 358 688 565 688ZM1116 -553H1797C1787 -591 1764 -628 1719 -674L1185 -1218C1141 -1263 1103 -1293 1064 -1304V-604C1064 -570 1082 -553 1116 -553Z"
                }
                MouseArea { id: clearMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ShelfState.armClear() }
            }
            ConfirmButtons {
                id: confirmAll
                anchors.right: parent.right
                y: 22 - height / 2
                opacity: side.asking ? 1 : 0
                Behavior on opacity { enabled: !root.jump; NumberAnimation { duration: 160 } }
                visible: opacity > 0.01
                onAccepted: ShelfState.commit(); onRejected: ShelfState.cancel()
            }

            Text {
                anchors.right: parent.right
                y: 43
                text: ShelfState.total + (ShelfState.total === 1 ? " file" : " files")
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }

        // removing a whole folder, asked from the folder level
        Item {
            id: prompt
            readonly property bool asking: ShelfState.armKind === "folder" && !ShelfState.inside
            property int count: 0           // kept while it fades out
            onAskingChanged: if (asking) count = ShelfState.shown.length
            y: ShelfState.tabsH + (asking ? 0 : -6)
            Behavior on y { enabled: !root.jump; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            opacity: asking ? 1 : 0
            Behavior on opacity { enabled: !root.jump; NumberAnimation { duration: 160 } }
            visible: opacity > 0.01
            width: parent.width
            height: ShelfState.rowH
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Remove all " + prompt.count + "?"          // short: the panel can be narrow, and the folder is the red one
                color: Theme.fg0
                font.family: Theme.fontFamily
                font.pixelSize: 12
            }
            ConfirmButtons { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; onAccepted: ShelfState.commit(); onRejected: ShelfState.cancel() }
        }
    }

    // ── inside a folder ──────────────────────────────────────────────────
    Item {
        id: filePage
        property real pageW: root.listW - 2 * ShelfState.marginX
        Behavior on pageW { enabled: root.filesMove; NumberAnimation { duration: root.ms; easing.type: Easing.OutCubic } }
        width: pageW
        height: ShelfState.headerH + 4 + ShelfState.rowH * ShelfState.maxRows
        x: (root.width - width) / 2 + 34 * (1 - root.depth) - 34 * root.convT
        y: root.padTop
        opacity: Math.max(0, root.depth * 2 - 1) * Math.max(0, 1 - root.convT * 2) * (ShelfState.total === 0 ? 0 : 1)
        visible: opacity > 0.01

        Text {
            width: parent.width
            height: ShelfState.headerH
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: Theme.fg0
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.weight: Font.DemiBold
            text: root.listTitle
        }

        ListView {
            id: files
            y: ShelfState.headerH + 4
            width: parent.width
            height: ShelfState.rowH * root.listRows
            Behavior on height { enabled: root.filesMove; NumberAnimation { duration: root.ms; easing.type: Easing.OutCubic } }
            clip: true
            interactive: false
            model: fileModel

            add: Transition {
                enabled: root.filesMove
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
            }
            displaced: Transition {
                enabled: root.filesMove
                NumberAnimation { properties: "y"; duration: root.ms; easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; to: 1; duration: 150 }
                NumberAnimation { property: "x"; to: 0; duration: 150 }
            }
            moveDisplaced: displaced
            move: displaced

            delegate: Item {
                id: row
                required property string key
                required property string name
                required property string where
                required property bool gone
                required property bool conv
                required property int index
                readonly property bool selected: ShelfState.sel === index
                readonly property bool armed: ShelfState.armed && selected
                readonly property bool justCopied: ShelfState.copied === key
                width: files.width
                height: ShelfState.rowH

                Item {
                    id: body
                    width: parent.width
                    height: parent.height
                    property real out: ShelfState.leaving.indexOf(row.key) >= 0 ? 1 : 0
                    Behavior on out { NumberAnimation { duration: 200; easing.type: Easing.InCubic } }
                    x: out * width * 0.7
                    opacity: 1 - out

                    property real shift: row.selected ? 8 : 0
                    Behavior on shift { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3; height: parent.height - 6; radius: 1.5
                        color: Theme.fg0
                        opacity: row.selected ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }
                    Text {
                        x: body.shift
                        width: parent.width - x - 49
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideMiddle
                        textFormat: Text.StyledText
                        function plain(t) { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;"); }
                        text: row.armed && ShelfState.armKind === "folder" ? "Remove all " + ShelfState.shown.length + "?"
                            : plain(row.name) + (row.where ? "&nbsp;&nbsp;&nbsp;<font color=\"" + Theme.fg3 + "\">" + plain(row.where) + "</font>" : "")
                        color: row.selected ? Theme.fg0 : Theme.fg1
                        Behavior on color { ColorAnimation { duration: 150 } }
                        opacity: row.gone ? 0.5 : 1
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }
                    // right slot, cross-fading: "missing" / trash (selected) / "Copied" / tick and cross (armed)
                    ShelfSlot {
                        on: row.gone && !row.selected
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "missing"; color: Theme.fg3; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    }
                    ShelfSlot {
                        on: row.justCopied && !row.armed
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Copied"; color: "#d9483f"; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    }
                    ShelfSlot {                     // Shift+Enter: convert (the icon is the hint)
                        on: row.selected && !row.armed && !row.justCopied && !row.gone && row.conv
                        anchors.rightMargin: 24
                        MaterialIcon {
                            y: 2
                            path: Icons.convert
                            size: 15
                            color: Theme.fg1
                            MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: { ShelfState.sel = row.index; ShelfState.openConvert(); } }
                        }
                    }
                    ShelfSlot {
                        on: row.selected && !row.armed && !row.justCopied
                        MaterialIcon {
                            y: 2
                            path: Icons.trash
                            size: 13
                            color: Theme.fg1
                            MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: ShelfState.arm(false) }
                        }
                    }
                    ShelfSlot {
                        on: row.armed
                        ConfirmButtons { onAccepted: ShelfState.commit(); onRejected: ShelfState.cancel() }
                    }
                }
            }
        }
    }

    // ── converting one file ──────────────────────────────────────────────
    // Only the file types it can become, as icons like the folders (the picked one red and a little larger); the notch wraps them
    // and nothing says what is converted or with what. Left / Right pick, Enter converts (the icon pulses, then shows a tick; a
    // failure shakes it), Esc or Left from the first goes back. An unavailable one is dim and does nothing.
    Item {
        id: convPage
        width: ShelfState.convStripW
        height: ShelfState.convH
        x: (root.width - width) / 2 + 34 * (1 - root.convT)
        y: root.padTop
        opacity: Math.max(0, root.convT * 2 - 1)
        visible: opacity > 0.01

        Row {
            spacing: ShelfState.cellGap
            Repeater {
                model: ShelfState.convActions.slice(0, ShelfState.maxConvRows)
                delegate: Item {
                    id: ct
                    required property var modelData
                    required property int index
                    readonly property bool selected: ShelfState.convSel === index
                    readonly property bool busy: ShelfState.convBusy === modelData.id
                    readonly property bool saved: ShelfState.convSaved === modelData.id && !busy
                    readonly property bool failed: !!ShelfState.convResult && !ShelfState.convResult.ok && ShelfState.convResult.id === modelData.id
                    readonly property bool unavailable: !!modelData.missing
                    width: ShelfState.cellW
                    height: ShelfState.convH
                    onFailedChanged: if (failed) shake.restart()

                    Item {
                        id: icon
                        anchors.fill: parent
                        SequentialAnimation {
                            id: shake
                            NumberAnimation { target: icon; property: "x"; to: -5; duration: 55 }
                            NumberAnimation { target: icon; property: "x"; to: 5; duration: 80 }
                            NumberAnimation { target: icon; property: "x"; to: -3; duration: 70 }
                            NumberAnimation { target: icon; property: "x"; to: 0; duration: 55 }
                        }
                        FileTypeIcon {
                            id: ftype
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 4
                            label: ct.modelData.output.toUpperCase()
                            col: ct.selected || ct.saved ? "#d9483f" : "#f5f5f7"
                            Behavior on col { ColorAnimation { duration: 160 } }
                            scale: ct.selected ? 1.15 : 1
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            opacity: ct.unavailable ? 0.22 : ct.selected ? 1 : 0.55
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            SequentialAnimation on opacity {
                                running: ct.busy
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 460; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 460; easing.type: Easing.InOutSine }
                                onRunningChanged: if (!running) ftype.opacity = Qt.binding(() => ct.unavailable ? 0.22 : ct.selected ? 1 : 0.55)
                            }
                        }
                        MaterialIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: ShelfState.convH - height - 1
                            path: Icons.check
                            size: 13
                            color: "#d9483f"
                            opacity: ct.saved ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                        }
                    }
                    TapHandler { onTapped: { ShelfState.convSel = ct.index; ShelfState.convEnter(); } }
                }
            }
        }
    }

    // centred in the panel, not tied to its bottom edge, so it fades in where it stays while the notch shrinks
    Text {
        anchors.centerIn: parent
        opacity: ShelfState.total === 0 && ShelfState.error === "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { enabled: !root.jump; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        text: "File shelf empty"
        color: Theme.fg1
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    Text {
        visible: ShelfState.error !== ""
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: ShelfState.marginX; rightMargin: ShelfState.marginX; bottomMargin: 20 }
        height: ShelfState.rowH
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        color: Theme.fg1
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        text: ShelfState.error
    }
}
