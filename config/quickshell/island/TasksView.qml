import QtQuick
import QtQuick.Effects
import "root:/theme"

// Page 1 of the calendar panel (Super+Shift+T, a tap on a calendar day, or Right on the calendar) — Google Tasks.
//
// Top row: the view picker on the left (folded: one pill; tapped: every view
// spreads evenly across the row, the current one carrying a left arrow that
// folds it back) and two round buttons on the right — completed tasks (last
// 2 weeks) and sort/filter (tapped: its chips spread out leftwards). Only one
// of the two pickers is open at a time; the other controls fade while one is.
//
// Rows: ring + title, then subtask chip / list name / due date on the right.
// Tapping the ring completes the task: ring -> green check, strike-through
// draws across the title, then the row slides out (state in TasksState).
// Up to TasksState.maxRows rows hang from the header (the panel is a fixed height, shared with the calendar) and the
// ring column sits concentric with the panel's bottom-left corner.
// Left/Right (shell.qml's scrim) cycle the views.
Item {
    id: root

    readonly property real iconCx: Theme.notchFlare + Theme.islandPanelRadius   // arc centre x
    readonly property real boxD: 14
    readonly property real sideMargin: iconCx - boxD / 2
    readonly property real chipPad: 18
    readonly property real arrowW: 16
    readonly property real btnD: TasksState.rowH
    readonly property real btnGap: 6
    readonly property real filterBtnX: width - sideMargin - btnD
    readonly property real doneBtnX: filterBtnX - btnGap - btnD

    FontMetrics {
        id: fm
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }

    // round icon button
    component IconBtn: Rectangle {
        id: btn
        property int cp: 0
        property string svgD: ""                 // a drawn icon (path and its viewBox) instead of the font glyph
        property real svgVbX: 0
        property real svgVbY: 0
        property real svgVbW: 1
        property real svgVbH: 1
        property real svgH: 12
        property bool active: false
        property bool picked: false              // chosen with Tab
        property bool glowMode: false            // no disc and no red pick: the icon turns white and glows while active or picked
        readonly property bool lit: active || picked
        signal tapped()
        width: root.btnD; height: root.btnD; radius: width / 2
        color: glowMode ? "transparent" : picked ? Qt.rgba(0.85, 0.28, 0.25, 0.4) : Qt.rgba(1, 1, 1, hov.hovered ? 0.14 : (active ? 0.1 : 0))       // a soft red when picked with Tab       // flat like the calendar's arrows: a soft disc on hover
        Behavior on color { ColorAnimation { duration: 120 } }
        GlyphPath {
            visible: btn.svgD !== ""
            anchors.centerIn: parent
            iconH: btn.svgH; vbX: btn.svgVbX; vbY: btn.svgVbY; vbW: btn.svgVbW; vbH: btn.svgVbH
            col: (btn.active || btn.picked || hov.hovered) ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
            Behavior on col { ColorAnimation { duration: 120 } }
            layer.enabled: btn.glowMode && btn.lit
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: "#ffffff"; shadowOpacity: 0.95
                shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0
            }
            d: btn.svgD
        }
        Text {
            visible: btn.svgD === ""
            anchors.centerIn: parent
            text: Theme.glyph(btn.cp)
            color: (btn.active || btn.picked || hov.hovered) ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
            font.family: Theme.iconFont
            font.pixelSize: 13
        }
        HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: btn.tapped() }
    }

    // the name button: the current view and a chevron, opens the view drop-down
    component Chip: Rectangle {
        id: chip
        property string label: ""
        property bool open: false                // its drop-down is open: the chevron points up
        property bool picked: false              // chosen with Tab
        signal tapped()
        height: TasksState.rowH
        radius: height / 2
        // a soft white fill, brighter on hover (as TimerPill); a soft red when picked with Tab
        color: picked ? Qt.rgba(0.85, 0.28, 0.25, 0.4) : Qt.rgba(1, 1, 1, hov.hovered ? 0.18 : 0.12)
        Behavior on color { ColorAnimation { duration: 100 } }
        Text {
            anchors { left: parent.left; leftMargin: root.chipPad / 2; verticalCenter: parent.verticalCenter }
            text: chip.label
            color: "#ffffff"
            font: fm.font
        }
        GlyphPath {
            visible: !chip.open
            anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
            iconH: 5; vbX: 255; vbY: -1167; vbW: 1737; vbH: 978
            col: chip.picked ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
            d: "M1124 -189C1149 -189 1174 -199 1191 -218L1965 -1011C1982 -1028 1992 -1050 1992 -1075C1992 -1127 1953 -1167 1901 -1167C1876 -1167 1853 -1157 1836 -1141L1124 -413L411 -1141C395 -1157 372 -1167 346 -1167C294 -1167 255 -1127 255 -1075C255 -1050 265 -1028 282 -1010L1056 -218C1075 -199 1098 -189 1124 -189Z"
        }
        GlyphPath {
            visible: chip.open
            anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
            iconH: 5; vbX: 255; vbY: -1251; vbW: 1737; vbH: 978
            col: chip.picked ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
            d: "M282 -429C265 -413 255 -390 255 -364C255 -312 294 -273 346 -273C372 -273 396 -282 411 -299L1124 -1027L1836 -299C1852 -282 1876 -273 1901 -273C1953 -273 1992 -312 1992 -364C1992 -390 1982 -413 1965 -429L1191 -1221C1174 -1240 1149 -1251 1124 -1251C1098 -1251 1074 -1240 1056 -1221Z"
        }
        HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: chip.tapped() }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: TasksState.padTop + TasksState.headH + (parent.height - TasksState.padTop - TasksState.headH - TasksState.padBottom) / 2 - height / 2
        visible: TasksState.rowCount === 0 && !TasksState.dropOpen && !TasksState.addOpen
        text: TasksState.emptyText
        color: Qt.rgba(1, 1, 1, 0.4)
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.Medium
    }

    // ── the name button: the current view, opens the view drop-down ──────────────────────────────
    Chip {
        id: nameChip
        x: root.sideMargin; y: TasksState.padTop
        opacity: TasksState.searchOpen ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        label: TasksState.viewLabel(TasksState.dayFilter === "" ? TasksState.view : "day")
        width: fm.advanceWidth(label) + chipPad + arrowW
        open: TasksState.menuOpen
        picked: TasksState.headSel === 1
        onTapped: { TasksState.headSel = 1; TasksState.menuOpen = !TasksState.menuOpen; }
    }
    // add a task: the author's plus icon, next to the name button
    IconBtn {
        x: nameChip.x + nameChip.width + 6; y: TasksState.padTop
        opacity: TasksState.searchOpen ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        svgH: 13; svgVbX: 179; svgVbY: -1742; svgVbW: 2040; svgVbH: 2040
        glowMode: true
        svgD: "M1199 298C1762 298 2219 -159 2219 -722C2219 -1285 1762 -1742 1199 -1742C636 -1742 179 -1285 179 -722C179 -159 636 298 1199 298ZM1199 128C729 128 349 -252 349 -722C349 -1192 729 -1572 1199 -1572C1669 -1572 2049 -1192 2049 -722C2049 -252 1669 128 1199 128ZM820 -640H1114V-345C1114 -295 1148 -260 1197 -260C1247 -260 1282 -294 1282 -345V-640H1577C1627 -640 1662 -673 1662 -722C1662 -772 1627 -807 1577 -807H1282V-1101C1282 -1152 1247 -1187 1197 -1187C1148 -1187 1114 -1152 1114 -1101V-807H820C769 -807 735 -772 735 -722C735 -673 769 -640 820 -640Z"
        active: TasksState.addOpen
        picked: TasksState.headSel === 2
        onTapped: { TasksState.headSel = 2; TasksState.addOpen = !TasksState.addOpen; }
    }
    // search the tasks: the author's search icon, next to the add button; it turns the whole top row into a search bar
    IconBtn {
        x: nameChip.x + nameChip.width + 6 + root.btnD + 6; y: TasksState.padTop
        opacity: TasksState.searchOpen ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        svgH: 13; svgVbX: 0; svgVbY: -960; svgVbW: 960; svgVbH: 960
        svgD: Icons.search
        glowMode: true
        active: TasksState.searchOpen
        picked: TasksState.headSel === 3
        onTapped: { TasksState.headSel = 3; TasksState.searchOpen = true; }
    }

    // ── completed + filter buttons (right edge, same row): each opens a drop-down under the header ──
    IconBtn {
        x: root.doneBtnX; y: TasksState.padTop
        opacity: TasksState.searchOpen ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        svgH: 11; svgVbX: 255; svgVbY: -1730; svgVbW: 2242; svgVbH: 2020     // the author's completed-tasks icon
        svgD: "M686 -867C921 -867 1117 -1064 1117 -1299C1117 -1535 921 -1730 686 -1730C450 -1730 255 -1535 255 -1299C255 -1064 451 -867 686 -867ZM635 -1067C614 -1067 600 -1078 585 -1095L473 -1230C464 -1242 460 -1253 460 -1269C460 -1298 482 -1321 509 -1321C528 -1321 542 -1313 555 -1296L633 -1197L811 -1483C823 -1501 838 -1511 856 -1511C884 -1511 908 -1489 908 -1464C908 -1450 904 -1438 895 -1423L686 -1095C675 -1077 657 -1067 635 -1067ZM1421 -1217H2415C2460 -1217 2497 -1253 2497 -1298C2497 -1343 2460 -1378 2415 -1378H1421C1375 -1378 1340 -1343 1340 -1298C1340 -1253 1375 -1217 1421 -1217ZM686 290C921 290 1117 94 1117 -141C1117 -378 921 -573 686 -573C450 -573 255 -377 255 -141C255 94 451 290 686 290ZM635 91C614 91 600 79 585 63L473 -73C464 -84 460 -96 460 -112C460 -141 482 -163 509 -163C528 -163 542 -156 555 -138L633 -39L811 -325C823 -344 838 -354 856 -354C884 -354 908 -332 908 -306C908 -292 904 -281 895 -266L686 62C675 81 657 91 635 91ZM1421 -61H2415C2460 -61 2497 -96 2497 -141C2497 -187 2460 -222 2415 -222H1421C1375 -222 1340 -187 1340 -141C1340 -96 1375 -61 1421 -61Z"
        active: TasksState.doneOpen || TasksState.showCompleted
        picked: TasksState.headSel === 4
        onTapped: { TasksState.headSel = 4; TasksState.doneOpen = !TasksState.doneOpen; }
    }
    IconBtn {
        x: root.filterBtnX; y: TasksState.padTop; z: 2
        opacity: TasksState.searchOpen ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        cp: 0xF0232
        // lit while open, or when a non-default sort/filter is actually shaping the list
        // (neither applies to a tapped calendar day or the completed view)
        active: TasksState.filterOpen
                || (!TasksState.showCompleted && TasksState.dayFilter === ""
                    && (TasksState.overdueOnly || TasksState.sortKey !== "due" || !TasksState.sortAsc))
        picked: TasksState.headSel === 5
        onTapped: { TasksState.headSel = 5; TasksState.filterOpen = !TasksState.filterOpen; }
    }

    // ── the search bar: the top row turned into one field: the author's search icon, the typed text, a blinking caret, and a close cross ──
    Rectangle {
        x: root.sideMargin - 3; y: TasksState.padTop
        width: parent.width - 2 * (root.sideMargin - 3); height: TasksState.rowH; radius: TasksState.rowH / 2
        color: Qt.rgba(1, 1, 1, 0.1)
        opacity: TasksState.searchOpen ? 1 : 0; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        MaterialIcon {
            id: sbIcon
            x: 10; anchors.verticalCenter: parent.verticalCenter
            path: Icons.search; size: 14; color: Qt.rgba(1, 1, 1, 0.7)
        }
        Rectangle {      // Ctrl+A: the selected text is tinted
            visible: TasksState.searchTextSel && TasksState.searchText !== ""
            x: sbText.x - 2; width: Math.min(sbText.contentWidth, sbText.width) + 4; height: 17; y: (parent.height - height) / 2; radius: 3
            color: Qt.rgba(1, 1, 1, 0.28)
        }
        Text {
            id: sbText
            anchors { left: sbIcon.right; leftMargin: 8 + (TasksState.searchText === "" ? 8 : 0); right: sbX.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            elide: Text.ElideLeft
            text: TasksState.searchText !== "" ? TasksState.searchText : "Search tasks"
            color: TasksState.searchText !== "" ? "#ffffff" : Qt.rgba(1, 1, 1, 0.38)
            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
        }
        Rectangle {
            id: sbCaret
            visible: TasksState.searchOpen
            x: TasksState.searchText !== "" ? sbText.x + Math.min(sbText.contentWidth, sbText.width) + 1.5 : sbIcon.x + sbIcon.width + 8
            width: 1.5; height: 16; y: (parent.height - height) / 2; radius: 1; color: "#ffffff"
            SequentialAnimation on opacity { id: sbBlink; running: TasksState.searchOpen; loops: Animation.Infinite
                PropertyAction { value: 1 } PauseAnimation { duration: 530 } PropertyAction { value: 0 } PauseAnimation { duration: 470 } }
            Connections { target: TasksState; function onSearchTextChanged() { if (TasksState.searchOpen) sbBlink.restart(); } }
        }
        Item {
            id: sbX
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: 18; height: 18
            Rectangle { anchors.fill: parent; radius: 9; color: Qt.rgba(1, 1, 1, sbXMa.containsMouse ? 0.18 : 0) }
            Text { anchors.centerIn: parent; text: "\u00d7"; color: Qt.rgba(1, 1, 1, sbXMa.containsMouse ? 1 : 0.6); font.family: Theme.fontFamily; font.pixelSize: 16 }
            MouseArea { id: sbXMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: TasksState.searchOpen = false }
        }
    }

    // ── drop-down: rows like the media player's output list (22 px, selected row soft white, the current one marked) ──
    Item {
        id: drop
        x: root.sideMargin - 3; y: TasksState.padTop + TasksState.headH
        width: parent.width - 2 * (root.sideMargin - 3)
        height: TasksState.viewportH(drop.visibleRows + (TasksState.addParentOpen ? 1 : 0))
        opacity: TasksState.dropOpen ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        // the rows rise into place one after another
        property real openT: 0
        NumberAnimation { id: dropAnim; target: drop; property: "openT"; from: 0; to: 1; duration: 360; easing.type: Easing.OutCubic }
        Connections {
            target: TasksState
            function onDropOpenChanged() { if (TasksState.dropOpen) dropAnim.restart(); else { dropAnim.stop(); drop.openT = 0; } }
        }
        // more rows than the panel shows (a long list of task lists): a window that follows the cursor
        readonly property real searchH: TasksState.addParentOpen ? TasksState.rowH + TasksState.rowGap : 0
        readonly property int visibleRows: Math.min(TasksState.dropItems.length, TasksState.maxRows - (TasksState.addParentOpen ? 1 : 0))
        readonly property int first: Math.max(0, Math.min(TasksState.dropCursor - Math.floor(visibleRows / 2), TasksState.dropItems.length - visibleRows))
        WheelHandler {
            onWheel: (e) => TasksState.dropMove(e.angleDelta.y > 0 ? -1 : 1)
        }
        // the search bar of the subtask-of picker: a rounded field with a magnifier, typed text (keys come through shell.qml)
        Rectangle {
            visible: TasksState.addParentOpen
            width: parent.width; height: TasksState.rowH; radius: 9
            color: Qt.rgba(1, 1, 1, 0.1)
            MaterialIcon {
                id: mag
                x: 10; anchors.verticalCenter: parent.verticalCenter
                path: Icons.search; size: 13; color: Qt.rgba(1, 1, 1, 0.6)
            }
            Rectangle {      // Ctrl+A: the selected text is tinted
                visible: TasksState.addSearchSel && TasksState.addSearch !== ""
                x: searchT.x - 2; width: Math.min(searchT.contentWidth, searchT.width) + 4; height: 17; y: (parent.height - height) / 2; radius: 3
                color: Qt.rgba(1, 1, 1, 0.28)
            }
            Text {
                id: searchT
                anchors { left: mag.right; leftMargin: 8 + (TasksState.addSearch === "" ? 8 : 0); right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                elide: Text.ElideLeft
                text: TasksState.addSearch !== "" ? TasksState.addSearch : "Search tasks"
                color: TasksState.addSearch !== "" ? "#ffffff" : Qt.rgba(1, 1, 1, 0.38)
                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
            }
            Rectangle {
                x: TasksState.addSearch !== "" ? searchT.x + Math.min(searchT.contentWidth, searchT.width) + 1.5 : mag.x + mag.width + 8
                width: 1.5; height: 16; y: (parent.height - height) / 2; radius: 1; color: "#ffffff"
                SequentialAnimation on opacity { id: searchBlink; running: TasksState.addParentOpen; loops: Animation.Infinite
                    PropertyAction { value: 1 } PauseAnimation { duration: 530 } PropertyAction { value: 0 } PauseAnimation { duration: 470 } }
                Connections { target: TasksState; function onAddSearchChanged() { if (TasksState.addParentOpen) searchBlink.restart(); } }
            }
        }
        Column {
            y: drop.searchH
            width: parent.width
            spacing: TasksState.rowGap
            Repeater {
                model: drop.visibleRows
                Rectangle {
                    id: drow
                    required property int index
                    readonly property var modelData: TasksState.dropItems[drop.first + index] || ({ label: "", cur: false, arrow: "" })
                    readonly property int itemIndex: drop.first + index
                    readonly property bool sel: itemIndex === TasksState.dropCursor
                    readonly property real rowT: Math.max(0, Math.min(1, drop.openT * 1.7 - index * 0.28))
                    opacity: rowT
                    transform: Translate { y: (1 - drow.rowT) * 7 }
                    width: parent.width; height: TasksState.rowH; radius: 9
                    color: sel ? Qt.rgba(1, 1, 1, 0.14) : (dma.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        text: drow.modelData.label
                        color: drow.sel ? "#ffffff" : Qt.rgba(1, 1, 1, 0.75)
                        font.family: Theme.fontFamily; font.pixelSize: 12
                        font.weight: drow.sel ? Font.DemiBold : Font.Medium
                    }
                    Text {
                        visible: drow.modelData.arrow !== ""
                        anchors { right: curDot.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: drow.modelData.arrow
                        color: Qt.rgba(1, 1, 1, 0.55)
                        font.family: Theme.fontFamily; font.pixelSize: 11
                    }
                    Rectangle {
                        id: curDot
                        visible: drow.modelData.cur
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 6; height: 6; radius: 3
                        color: "#ffffff"
                    }
                    MouseArea {
                        id: dma
                        anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: TasksState.dropCursor = drow.itemIndex
                        onClicked: TasksState.dropPick(drow.itemIndex)
                    }
                }
            }
        }
    }

    // ── the add-task form. Line one is inline: the name as typed, then the list token and "subtask of" with its token (Tab selects a token,
    // Enter opens its drop-down). Line two says the due date and repeat. Line three: the due-date and repeat icons at the left (no discs,
    // they only light up when selected or set), Cancel and the add icon at the right ──
    Item {
        id: addForm
        x: root.sideMargin - 3; y: TasksState.padTop + TasksState.headH
        width: parent.width - 2 * (root.sideMargin - 3)
        readonly property real step: TasksState.rowH + TasksState.rowGap
        readonly property bool hasSummary: TasksState.addSummary !== ""
        readonly property real iconsY: (hasSummary ? 2 : 1) * step + TasksState.formExtra
        height: iconsY + TasksState.rowH
        opacity: TasksState.addOpen && !TasksState.dropOpen ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Item {
            id: nameRow
            width: parent.width; height: TasksState.rowH
            readonly property bool focusedName: TasksState.addField === 0
            Rectangle {      // Ctrl+A: the selected text is tinted
                visible: TasksState.addTextSel && TasksState.addText !== ""
                x: nameClip.x - 2; width: Math.min(nameT.contentWidth, nameClip.width) + 4; height: 17; y: (parent.height - height) / 2 - 1; radius: 3
                color: Qt.rgba(1, 1, 1, 0.28)
            }
            // the name, scrolled sideways so the cursor stays in view when it is longer than its room
            Item {
                id: nameClip
                // while empty the caret comes first and the placeholder starts after a clear gap; typed text starts at the left edge
                x: 4 + (TasksState.addText === "" ? 8 : 0); anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -1
                width: Math.max(40, Math.min(nameT.implicitWidth, nameRow.width - toks.width - 30))
                height: nameT.implicitHeight
                clip: true
                property real scrollX: 0
                readonly property int cur: Math.min(Math.max(0, TasksState.addTextCur), TasksState.addText.length)
                TextMetrics { id: beforeCaret; font: nameT.font; text: TasksState.addText.slice(0, nameClip.cur) }
                readonly property real caretPx: TasksState.addText === "" ? 0 : beforeCaret.advanceWidth
                function follow() {
                    if (caretPx < scrollX) scrollX = caretPx;
                    else if (caretPx > scrollX + width - 3) scrollX = caretPx - width + 3;
                    scrollX = Math.max(0, Math.min(scrollX, Math.max(0, nameT.implicitWidth - width)));
                }
                onCaretPxChanged: follow()
                onWidthChanged: follow()
                Text {
                    id: nameT
                    x: -nameClip.scrollX
                    text: TasksState.addText !== "" ? TasksState.addText : "New task"
                    color: TasksState.addText !== "" ? "#ffffff" : Qt.rgba(1, 1, 1, 0.38)
                    font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium
                }
            }
            Rectangle {
                visible: nameRow.focusedName
                // empty: before the first letter of the placeholder, with a gap; typed: at the cursor.
                // 17 px tall (a capital is about 10 px) and centred on the text's centre line (which sits 1 px above the row's)
                x: TasksState.addText !== "" ? nameClip.x + nameClip.caretPx - nameClip.scrollX + 1 : 4
                width: 1.5; height: 17; y: (parent.height - height) / 2 - 1; radius: 1; color: "#ffffff"
                // a real blink: fully on for half a second, fully off for half a second (restarts, caret on, whenever the text or the cursor changes)
                SequentialAnimation on opacity { id: nameBlink; running: nameRow.focusedName; loops: Animation.Infinite
                    PropertyAction { value: 1 } PauseAnimation { duration: 530 } PropertyAction { value: 0 } PauseAnimation { duration: 470 } }
                Connections { target: TasksState; function onAddTextChanged() { if (nameRow.focusedName) nameBlink.restart(); } function onAddTextCurChanged() { if (nameRow.focusedName) nameBlink.restart(); } }
            }
            Row {
                id: toks
                x: nameClip.x + nameClip.width + 14; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -1
                spacing: 6
                AddToken {
                    visible: TasksState.editId === ""          // an edited task keeps its list
                    text: TasksState.addList; focused: TasksState.addField === 1
                    onTapped: { TasksState.addField = 1; TasksState.addListOpen = true; }
                }
                Text {
                    visible: !TasksState.editLocksParent
                    anchors.verticalCenter: parent.verticalCenter
                    text: "subtask of"
                    color: Qt.rgba(1, 1, 1, 0.4)
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                }
                AddToken {
                    visible: !TasksState.editLocksParent          // a task with subtasks cannot become one
                    text: TasksState.addParentText; focused: TasksState.addField === 2
                    onTapped: { TasksState.addField = 2; TasksState.addParentOpen = true; }
                }
            }
            MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.IBeamCursor; onClicked: TasksState.addField = 0 }
        }
        Text {
            visible: addForm.hasSummary
            x: 4; y: addForm.step + (TasksState.rowH - implicitHeight) / 2
            width: parent.width - 8; elide: Text.ElideRight
            text: TasksState.addSummary
            color: Qt.rgba(1, 1, 1, 0.5)
            font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
        }
        Row {
            y: addForm.iconsY
            spacing: 2
            AddIcon {
                vbX: -172; vbY: -1641; vbW: 2420; vbH: 2029; iconH: 14
                d: "M894 200H1935C2143 200 2248 97 2248 -110V-1331C2248 -1538 2143 -1641 1935 -1641H569C359 -1641 255 -1537 255 -1331V-760C281 -763 308 -765 334 -765C361 -765 387 -763 416 -760V-1044C416 -1136 467 -1184 555 -1184H1949C2038 -1184 2087 -1136 2087 -1044V-101C2087 -8 2038 39 1949 39H958C945 96 923 150 894 200ZM783 -825C818 -825 829 -835 829 -870V-929C829 -964 818 -975 783 -975H724C689 -975 677 -964 677 -929V-870C677 -835 689 -825 724 -825ZM1115 -825C1150 -825 1162 -835 1162 -870V-929C1162 -964 1150 -975 1115 -975H1056C1021 -975 1009 -964 1009 -929V-870C1009 -835 1021 -825 1056 -825ZM1447 -825C1482 -825 1494 -835 1494 -870V-929C1494 -964 1482 -975 1447 -975H1389C1353 -975 1342 -964 1342 -929V-870C1342 -835 1353 -825 1389 -825ZM1115 -498C1150 -498 1162 -508 1162 -543V-602C1162 -637 1150 -647 1115 -647H1056C1021 -647 1009 -637 1009 -602V-543C1009 -508 1021 -498 1056 -498ZM1447 -498C1482 -498 1494 -508 1494 -543V-602C1494 -637 1482 -647 1447 -647H1389C1353 -647 1342 -637 1342 -602V-543C1342 -508 1353 -498 1389 -498ZM1780 -498C1815 -498 1826 -508 1826 -543V-602C1826 -637 1815 -647 1780 -647H1721C1686 -647 1674 -637 1674 -602V-543C1674 -508 1686 -498 1721 -498ZM336 388C611 388 844 158 844 -120C844 -399 615 -628 336 -628C57 -628 -172 -398 -172 -120C-172 160 57 388 336 388ZM99 -42C64 -42 36 -70 36 -104C36 -137 65 -165 99 -165H279V-416C279 -449 307 -476 341 -476C375 -476 403 -449 403 -416V-104C403 -69 376 -42 341 -42ZM1115 -170C1150 -170 1162 -181 1162 -216V-275C1162 -310 1150 -320 1115 -320H1056C1021 -320 1009 -310 1009 -275V-216C1009 -181 1021 -170 1056 -170ZM1447 -170C1482 -170 1494 -181 1494 -216V-275C1494 -310 1482 -320 1447 -320H1389C1353 -320 1342 -310 1342 -275V-216C1342 -181 1353 -170 1389 -170ZM1780 -170C1815 -170 1826 -181 1826 -216V-275C1826 -310 1815 -320 1780 -320H1721C1686 -320 1674 -310 1674 -275V-216C1674 -181 1686 -170 1721 -170Z"
                setD: "M894 200H1935C2143 200 2248 97 2248 -110V-1331C2248 -1538 2143 -1641 1935 -1641H569C359 -1641 255 -1537 255 -1331V-760C281 -763 308 -765 334 -765C361 -765 387 -763 416 -760V-1044C416 -1136 467 -1184 555 -1184H1949C2038 -1184 2087 -1136 2087 -1044V-101C2087 -8 2038 39 1949 39H958C945 96 923 150 894 200ZM783 -825C818 -825 829 -835 829 -870V-929C829 -964 818 -975 783 -975H724C689 -975 677 -964 677 -929V-870C677 -835 689 -825 724 -825ZM1115 -825C1150 -825 1162 -835 1162 -870V-929C1162 -964 1150 -975 1115 -975H1056C1021 -975 1009 -964 1009 -929V-870C1009 -835 1021 -825 1056 -825ZM1447 -825C1482 -825 1494 -835 1494 -870V-929C1494 -964 1482 -975 1447 -975H1389C1353 -975 1342 -964 1342 -929V-870C1342 -835 1353 -825 1389 -825ZM1115 -498C1150 -498 1162 -508 1162 -543V-602C1162 -637 1150 -647 1115 -647H1056C1021 -647 1009 -637 1009 -602V-543C1009 -508 1021 -498 1056 -498ZM1447 -498C1482 -498 1494 -508 1494 -543V-602C1494 -637 1482 -647 1447 -647H1389C1353 -647 1342 -637 1342 -602V-543C1342 -508 1353 -498 1389 -498ZM1780 -498C1815 -498 1826 -508 1826 -543V-602C1826 -637 1815 -647 1780 -647H1721C1686 -647 1674 -637 1674 -602V-543C1674 -508 1686 -498 1721 -498ZM336 388C611 388 844 158 844 -120C844 -399 615 -628 336 -628C57 -628 -172 -398 -172 -120C-172 160 57 388 336 388ZM275 154C259 154 238 147 225 133L56 -53C44 -66 40 -84 40 -98C40 -134 67 -161 102 -161C123 -161 139 -151 150 -140L273 -7L517 -345C528 -361 547 -373 569 -373C603 -373 632 -346 632 -311C632 -300 628 -286 619 -273L328 130C317 145 297 154 275 154ZM1115 -170C1150 -170 1162 -181 1162 -216V-275C1162 -310 1150 -320 1115 -320H1056C1021 -320 1009 -310 1009 -275V-216C1009 -181 1021 -170 1056 -170ZM1447 -170C1482 -170 1494 -181 1494 -216V-275C1494 -310 1482 -320 1447 -320H1389C1353 -320 1342 -310 1342 -275V-216C1342 -181 1353 -170 1389 -170ZM1780 -170C1815 -170 1826 -181 1826 -216V-275C1826 -310 1815 -320 1780 -320H1721C1686 -320 1674 -310 1674 -275V-216C1674 -181 1686 -170 1721 -170Z"
                set: TasksState.addDateOff !== -1; focused: TasksState.addField === 3
                onTapped: { TasksState.addField = 3; TasksState.pickOpen(); }
            }
            AddIcon {
                vbX: 255; vbY: -1610; vbW: 2134; vbH: 1779; iconH: 13
                d: "M339 -685C387 -685 424 -722 424 -770V-865C424 -1036 542 -1149 723 -1149H1503V-914C1503 -874 1526 -851 1567 -851C1586 -851 1604 -858 1619 -870L1997 -1183C2029 -1209 2031 -1250 1997 -1278L1619 -1592C1604 -1604 1586 -1610 1567 -1610C1526 -1610 1503 -1588 1503 -1547V-1315H739C442 -1315 255 -1147 255 -877V-770C255 -722 292 -685 339 -685ZM1141 106V-126H1905C2203 -126 2389 -295 2389 -564V-671C2389 -719 2353 -756 2305 -756C2257 -756 2221 -719 2221 -671V-576C2221 -405 2102 -293 1921 -293H1141V-527C1141 -568 1118 -590 1077 -590C1058 -590 1040 -584 1025 -572L647 -259C616 -232 614 -191 647 -164L1025 150C1040 162 1058 169 1077 169C1118 169 1141 146 1141 106Z"
                set: TasksState.addRepeat > 0; focused: TasksState.addField === 4
                onTapped: { TasksState.addField = 4; TasksState.addCycle(1); }
            }
        }
        Row {
            y: addForm.iconsY
            anchors.right: parent.right
            spacing: 6
            Rectangle {
                width: cancelT.implicitWidth + 24; height: TasksState.rowH; radius: TasksState.rowH / 2
                color: TasksState.addField === 5 ? Qt.rgba(0.85, 0.28, 0.25, 0.4) : Qt.rgba(1, 1, 1, cma.containsMouse ? 0.16 : 0.08)      // red: picked with Tab
                Behavior on color { ColorAnimation { duration: 120 } }
                Text { id: cancelT; anchors.centerIn: parent; text: "Cancel"; color: TasksState.addField === 5 ? "#ffffff" : Qt.rgba(1, 1, 1, 0.7); font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: TasksState.addOpen = false }
            }
            // Add task: the author's icon alone (no disc): dim until there is a name, white once there is; it shrinks while pressed and flashes
            // white for a moment when clicked, then the task is saved
            Item {
                id: addBtn
                readonly property bool ready: TasksState.addText.trim() !== ""
                property bool flash: false
                width: TasksState.rowH; height: TasksState.rowH
                readonly property bool picked: TasksState.addField === 6
                scale: sma.pressed ? 0.78 : picked ? 1.25 : 1
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                Timer { id: addFlashT; interval: 170; onTriggered: { addBtn.flash = false; TasksState.addCommit(); } }
                GlyphPath {
                    anchors.centerIn: parent
                    iconH: 16; vbX: 179; vbY: -1742; vbW: 2417; vbH: 2051
                    col: addBtn.flash ? "#ffffff" : addBtn.picked ? "#d9483f" : (addBtn.ready && sma.containsMouse) ? "#ffffff" : addBtn.ready ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(1, 1, 1, 0.3)
                    opacity: addBtn.picked && !addBtn.ready ? 0.55 : 1         // picked but nothing to create yet
                    Behavior on col { ColorAnimation { duration: 90 } }
                    layer.enabled: addBtn.flash
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#ffffff"; shadowOpacity: 1; shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                    d: "M1199 298C1339 298 1474 269 1597 215C1559 171 1529 122 1505 70C1411 107 1307 128 1199 128C727 128 350 -250 350 -722C350 -1194 726 -1572 1198 -1572C1629 -1572 1982 -1254 2039 -839C2088 -846 2161 -842 2212 -831C2156 -1339 1718 -1742 1198 -1742C640 -1742 179 -1280 179 -722C179 -165 641 298 1199 298ZM1089 -247C1122 -247 1150 -263 1169 -294L1627 -1013C1638 -1033 1651 -1055 1651 -1077C1651 -1122 1611 -1151 1569 -1151C1543 -1151 1518 -1135 1500 -1106L1085 -440L887 -695C864 -727 841 -735 814 -735C770 -735 737 -700 737 -656C737 -634 745 -613 760 -594L1003 -294C1029 -261 1055 -247 1089 -247ZM2088 309C2364 309 2596 79 2596 -199C2596 -478 2367 -707 2088 -707C1810 -707 1580 -477 1580 -199C1580 81 1810 309 2088 309ZM2088 119C2051 119 2027 95 2027 58V-138H1831C1795 -138 1770 -162 1770 -199C1770 -236 1795 -260 1831 -260H2027V-456C2027 -492 2051 -517 2088 -517C2125 -517 2149 -492 2149 -456V-260H2345C2381 -260 2406 -236 2406 -199C2406 -162 2381 -138 2345 -138H2149V58C2149 95 2125 119 2088 119Z"
                }
                MouseArea {
                    id: sma; anchors.fill: parent; hoverEnabled: true; cursorShape: addBtn.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (addBtn.ready && !addFlashT.running) { addBtn.flash = true; addFlashT.start(); }
                }
            }
        }
    }

    // ── rows ──────────────────────────────────────────────────────────────
    // TasksState.rows mirrored into a ListModel by key, so a refresh or a
    // completion only touches the rows that changed — delegates (and their
    // exit animation) survive, and the scroll position stays put.
    ListModel { id: lm }
    function sync() {
        const rows = TasksState.rows;
        for (let i = 0; i < rows.length; i++) {
            const r = rows[i];
            if (i < lm.count && lm.get(i).rkey === r.rkey) { lm.set(i, r); continue; }
            let j = -1;
            for (let k = i + 1; k < lm.count; k++)
                if (lm.get(k).rkey === r.rkey) { j = k; break; }
            if (j >= 0) { lm.remove(i, j - i); lm.set(i, r); }
            else lm.insert(i, r);
        }
        if (lm.count > rows.length) lm.remove(rows.length, lm.count - rows.length);
    }
    Component.onCompleted: sync()
    Connections { target: TasksState; function onRowsChanged() { root.sync(); } }

    // keep the selected row in view
    Connections {
        target: TasksState
        function onSelTidChanged() {
            for (let i = 0; i < lm.count; i++) if (lm.get(i).tid === TasksState.selTid) { list.positionViewAtIndex(i, ListView.Contain); return; }
        }
    }

    function dueColor(state) {
        return state === "overdue" ? "#d9483f"                   // red is the accent: only overdue
             : state === "soon"    ? "#ffffff"
             : state === "week"    ? Qt.rgba(1, 1, 1, 0.7)
             : Qt.rgba(1, 1, 1, 0.5);
    }

    ListView {
        id: list
        anchors.left: parent.left;   anchors.leftMargin: root.sideMargin - 6        // 6 px wider each side than the rows, so a row's highlight is not clipped
        anchors.right: parent.right; anchors.rightMargin: root.sideMargin - 6
        anchors.top: parent.top; anchors.topMargin: TasksState.padTop + TasksState.headH
        height: TasksState.viewportH(TasksState.rowCount)
        Behavior on height { NumberAnimation { duration: TasksState.resizeMs; easing.type: Easing.InOutCubic } }
        clip: true
        opacity: (TasksState.dropOpen || TasksState.addOpen) ? 0 : 1
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        spacing: 0                               // the row gap lives inside each delegate so an exiting row takes it with it
        // opening or closing a task's subtasks: the rows fade and slide in, fade out, and the rows below glide to their places
        add: Transition { NumberAnimation { property: "appear"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic } }
        remove: Transition { NumberAnimation { property: "appear"; to: 0; duration: 180; easing.type: Easing.InCubic } }
        displaced: Transition { NumberAnimation { properties: "y"; duration: 260; easing.type: Easing.OutCubic } }
        model: lm
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        delegate: Item {
            id: row
            required property int index
            required property string rkey
            required property bool header
            required property string title
            required property string tid
            required property string tag
            required property string dueText
            required property string dueState
            required property bool done
            required property bool leaving
            required property bool child
            required property int kids
            required property bool expanded
            required property bool rep
            readonly property bool selected: !header && TasksState.selTid === tid
            readonly property bool armed: selected && TasksState.delArmed

            // 0 -> 1 as the task is ticked off
            property real doneP: done ? 1 : 0
            Behavior on doneP { NumberAnimation { duration: 340; easing.type: Easing.InOutSine } }      // the strike draws at a steady pace
            // 0 -> 1: the finished row slides out (after the strike-through has drawn)
            property real collapse: 0
            onLeavingChanged: { if (leaving) exitAnim.start(); else { exitAnim.stop(); collapse = 0; } }   // failed write: the task comes back
            SequentialAnimation {
                id: exitAnim
                PauseAnimation { duration: 420 }
                NumberAnimation { target: row; property: "collapse"; to: 1; duration: 240; easing.type: Easing.InOutCubic }
            }

            property real appear: 1              // 0 -> 1 when the row is added (ListView's add / remove transitions)
            width: list.width
            height: (TasksState.rowH + TasksState.rowGap) * (1 - collapse)
            opacity: (1 - collapse) * appear
            transform: Translate { y: (1 - row.appear) * -8 }
            clip: collapse > 0

            Item {
                id: body
                x: 6
                width: parent.width - 12
                height: TasksState.rowH

                // hovering a row selects it (as in the notification panel), so its trash button shows
                HoverHandler {
                    enabled: !row.header && !TasksState.delArmed
                    onHoveredChanged: if (hovered) TasksState.selTid = row.tid
                }

                // the selected row (Up / Down): a soft rounded highlight behind it
                Rectangle {
                    x: -6; width: parent.width + 12; height: parent.height; radius: 9
                    color: Qt.rgba(1, 1, 1, row.selected ? 0.1 : 0)
                    Behavior on color { ColorAnimation { duration: 110 } }
                }

                // section header (completed view: Today / Yesterday / date)
                Text {
                    visible: row.header
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: row.title.toUpperCase()
                    color: Qt.rgba(1, 1, 1, 0.4)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }

                // ring -> check
                Item {
                    id: box
                    visible: !row.header
                    x: row.child ? 20 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.boxD; height: root.boxD
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        border.width: 1.5
                        border.color: ringHover.hovered && !row.done ? "#ffffff" : Qt.rgba(1, 1, 1, 0.65)
                        opacity: 1 - row.doneP
                        antialiasing: true
                    }
                    Text {
                        anchors.centerIn: parent
                        text: Theme.glyph(0xF058)
                        color: "#ffffff"
                        font.family: Theme.iconFont
                        font.pixelSize: root.boxD
                        opacity: row.doneP
                        scale: 0.6 + 0.4 * row.doneP
                    }
                    HoverHandler { id: ringHover; cursorShape: row.done ? Qt.ArrowCursor : Qt.PointingHandCursor }
                    TapHandler {
                        enabled: !row.done
                        onTapped: TasksState.complete(row.tid)
                    }
                }

                // right-hand accessories: subtasks chip, list name, due date
                // the selected row's trash button (the author's trash icon): a click arms the deletion, as Backspace does
                Item {
                    visible: row.selected && !row.armed
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 22; height: 22
                    MaterialIcon {
                        anchors.centerIn: parent
                        path: Icons.trash; size: 15
                        color: trashMa.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
                    }
                    MouseArea { id: trashMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: TasksState.delArm() }
                }
                // armed to delete: the same tick and cross as the notification panel and the app launcher (Enter deletes, Esc cancels)
                Row {
                    visible: row.armed
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Delete?"
                        color: Qt.rgba(1, 1, 1, 0.55)
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: [0xF058, 0xF057]
                        Rectangle {
                            required property int modelData
                            width: 18; height: 18; radius: 4
                            color: gma.containsMouse ? Theme.bg3 : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: Theme.glyph(parent.modelData)
                                font.family: Theme.iconFont; font.pixelSize: 15
                                color: Theme.fg1
                            }
                            MouseArea { id: gma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: parent.modelData === 0xF058 ? TasksState.delCommit() : TasksState.delCancel() }
                        }
                    }
                }

                Row {
                    id: acc
                    visible: !row.header && !row.armed
                    anchors { right: parent.right; rightMargin: row.selected ? 26 : 0; verticalCenter: parent.verticalCenter }
                    Behavior on anchors.rightMargin { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    spacing: 10
                    GlyphPath {      // a repeating task: the repeat icon, small and dim
                        visible: row.rep
                        anchors.verticalCenter: parent.verticalCenter
                        iconH: 9; vbX: 255; vbY: -1610; vbW: 2134; vbH: 1779
                        col: Qt.rgba(1, 1, 1, 0.45)
                        d: "M339 -685C387 -685 424 -722 424 -770V-865C424 -1036 542 -1149 723 -1149H1503V-914C1503 -874 1526 -851 1567 -851C1586 -851 1604 -858 1619 -870L1997 -1183C2029 -1209 2031 -1250 1997 -1278L1619 -1592C1604 -1604 1586 -1610 1567 -1610C1526 -1610 1503 -1588 1503 -1547V-1315H739C442 -1315 255 -1147 255 -877V-770C255 -722 292 -685 339 -685ZM1141 106V-126H1905C2203 -126 2389 -295 2389 -564V-671C2389 -719 2353 -756 2305 -756C2257 -756 2221 -719 2221 -671V-576C2221 -405 2102 -293 1921 -293H1141V-527C1141 -568 1118 -590 1077 -590C1058 -590 1040 -584 1025 -572L647 -259C616 -232 614 -191 647 -164L1025 150C1040 162 1058 169 1077 169C1118 169 1141 146 1141 106Z"
                    }
                    Rectangle {
                        visible: row.kids > 0
                        height: 16; width: kidRow.width + 14; radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.rgba(1, 1, 1, kidHover.hovered ? 0.16 : 0.09)
                        Row {
                            id: kidRow
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.kids
                                color: Qt.rgba(1, 1, 1, 0.6)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                            GlyphPath {
                                visible: !row.expanded
                                anchors.verticalCenter: parent.verticalCenter
                                iconH: 4; vbX: 255; vbY: -1167; vbW: 1737; vbH: 978
                                col: Qt.rgba(1, 1, 1, 0.6)
                                d: "M1124 -189C1149 -189 1174 -199 1191 -218L1965 -1011C1982 -1028 1992 -1050 1992 -1075C1992 -1127 1953 -1167 1901 -1167C1876 -1167 1853 -1157 1836 -1141L1124 -413L411 -1141C395 -1157 372 -1167 346 -1167C294 -1167 255 -1127 255 -1075C255 -1050 265 -1028 282 -1010L1056 -218C1075 -199 1098 -189 1124 -189Z"
                            }
                            GlyphPath {
                                visible: row.expanded
                                anchors.verticalCenter: parent.verticalCenter
                                iconH: 4; vbX: 255; vbY: -1251; vbW: 1737; vbH: 978
                                col: Qt.rgba(1, 1, 1, 0.6)
                                d: "M282 -429C265 -413 255 -390 255 -364C255 -312 294 -273 346 -273C372 -273 396 -282 411 -299L1124 -1027L1836 -299C1852 -282 1876 -273 1901 -273C1953 -273 1992 -312 1992 -364C1992 -390 1982 -413 1965 -429L1191 -1221C1174 -1240 1149 -1251 1124 -1251C1098 -1251 1074 -1240 1056 -1221Z"
                            }
                        }
                        HoverHandler { id: kidHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: TasksState.toggleExpand(row.tid) }
                    }
                    Text {
                        visible: row.tag !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.tag
                        color: Qt.rgba(1, 1, 1, 0.4)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                    Text {
                        visible: row.dueText !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.dueText
                        color: root.dueColor(row.dueState)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }

                // title (+ strike-through that draws left to right)
                Text {
                    id: titleText
                    visible: !row.header
                    anchors { left: box.right; leftMargin: 10; right: row.armed ? parent.right : acc.left; rightMargin: row.armed ? 80 : 12
                              verticalCenter: parent.verticalCenter }
                    text: row.title
                    elide: Text.ElideRight
                    color: "#ffffff"
                    opacity: 1 - 0.45 * row.doneP
                    font.family: Theme.fontFamily
                    font.pixelSize: row.child ? 11 : 12
                    font.weight: row.child ? Font.Medium : Font.DemiBold
                }
                Rectangle {
                    visible: !row.header && row.doneP > 0
                    x: titleText.x
                    y: Math.round(body.height / 2)
                    height: 1.5; radius: 0.75
                    antialiasing: true
                    width: Math.min(titleText.paintedWidth, titleText.width) * row.doneP
                    color: Qt.rgba(1, 1, 1, 0.5)
                }
            }
        }
    }
}
