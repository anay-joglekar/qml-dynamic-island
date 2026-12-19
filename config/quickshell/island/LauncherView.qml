import QtQuick
import QtQuick.Effects
import "root:/theme"
import "root:/launcher"
import "root:/bar"

// Read-only visual presentation of the launcher's query + results — lives
// INSIDE Island.qml (the real, always-on-screen surface), so the expand
// animation is the real Super+A morph, not an approximation in a second
// window. No real TextInput here on purpose: Hyprland can't reliably hand
// keyboard focus to an always-visible surface like the island, so actual
// keystroke capture happens in LauncherInputCapture.qml (invisible, a
// separate freshly-mapped window) — this only ever DISPLAYS
// LauncherState.query, updated live as that window edits it.
Item {
    id: root
    anchors.fill: parent

    readonly property color red: "#d9483f"     // the accent, kept to a few places: open folders, picked mode icons, errors
    readonly property int textPx: 13   // shared by the query and every result name
    function shortVer(v) { return String(v).replace(/^\d+:/, "").replace(/-[^-]*$/, ""); }     // no epoch, no pkgrel
    readonly property int rowH: 22


    // Material Symbols path for a mode / result type, or "" when there
    // isn't one yet (clip / wallpaper fall back to the NF glyphs from the
    // old launcher/GlobalSearch.qml).
    // a result's own kind: date → calendar-clock, unit → measuring tape, currency → coins, else → calculator.
    // The search line itself keeps the sigma whatever is typed.
    function calcIcon(t) {
        return t === "date" ? Icons.calcDate
             : t === "unit" ? Icons.calcUnit
             : t === "currency" ? Icons.currency
             : Icons.calcPlain;
    }
    function modeMatPath(mode) {
        switch (mode) {
        case "apps": return Icons.search;
        case "calc": return Icons.calc;
        case "file": return Icons.fileSearch;
        case "proc": return Icons.windowSwitch;
        case "web":  return Icons.webSearch;
        case "clip": return Icons.clipboardSearch;
        case "wallpaper": return Icons.wallpaper;
        case "tray": return Icons.tray;
        case "write": return Icons.note;
        default:     return "";
        }
    }
    function typeMatPath(item) {
        switch (item.type) {
        case "file": return item.isDir ? Icons.folder : Icons.file;
        case "filegroup":
        case "mount": return Icons.folder;
        case "calc":
        case "calcex": return root.calcIcon(item.calcType || "");
        case "web":  return Icons.webSearch;
        case "clip": return item.isImage ? Icons.clipImage : Icons.clipText;
        case "mode": return Icons.wallpaper;     // the "Wallpapers" row
        case "note": return item.chosen ? Icons.place : item.isNew ? Icons.add : item.checklist ? Icons.checklist : Icons.file;
        case "pick": return item.move ? Icons.move : Icons.place;     // the entry being moved, or where the note would go
        default:     return "";
        }
    }
    function modeGlyph(mode) {
        switch (mode) {
        case "wallpaper": return 0xF0134;
        case "google":    return 0xE7F0;
        case "youtube":   return 0xF05C3;
        default:          return 0xF0349;
        }
    }
    function typeGlyph(item) {
        switch (item.type) {
        case "timer":      return 0xF1442;
        case "mode":       return 0xF0134;
        case "wallpaper":  return 0xF0134;
        default:           return 0xF0349;
        }
    }
    function usesAppIcon(item) { return ["app", "proc", "cmd", "tray", "traymenu"].indexOf(item.type) >= 0; }
    // "nf:xxxx" icon field → codepoint (Google / GitHub web rows), else -1
    function nfCp(item) {
        var s = String(item.icon || "");
        return s.startsWith("nf:") ? parseInt(s.slice(3), 16) : -1;
    }

    // Small right-side action button on the selected file row. `confirming`
    // going true fires the copy-success flash (enlarge + green, then back).
    component IconBtn: Rectangle {
        property alias path: mi.path
        property bool confirming: false
        property color tint: Theme.fg1
        signal clicked()
        function bump(c) { mi.color = (c && c !== "") ? c : Theme.fg1; bumpAnim.restart(); }
        width: 18; height: 18; radius: 4
        color: ma.containsMouse ? Theme.bg3 : "transparent"
        MaterialIcon { id: mi; anchors.centerIn: parent; size: 13; color: parent.tint }
        MouseArea {
            id: ma; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
        SequentialAnimation {
            id: pulse
            ParallelAnimation {
                NumberAnimation { target: mi; property: "scale"; to: 1.55; duration: 110; easing.type: Easing.OutBack; easing.overshoot: 4 }
                ColorAnimation  { target: mi; property: "color"; to: Theme.success; duration: 80 }
            }
            PauseAnimation { duration: 70 }
            ParallelAnimation {
                NumberAnimation { target: mi; property: "scale"; to: 1.0; duration: 140; easing.type: Easing.InOutCubic }
                ColorAnimation  { target: mi; property: "color"; to: Theme.fg1; duration: 150 }
            }
        }
        SequentialAnimation {
            id: bumpAnim
            NumberAnimation { target: mi; property: "scale"; to: 1.45; duration: 110; easing.type: Easing.OutBack; easing.overshoot: 4 }
            SequentialAnimation {
                NumberAnimation { target: mi; property: "scale"; to: 1.0; duration: 150; easing.type: Easing.InOutCubic }
                ColorAnimation  { target: mi; property: "color"; to: Theme.fg1; duration: 150 }
            }
        }
        onConfirmingChanged: if (confirming) pulse.restart()
    }

    // Nerd-Font glyph button (check / cross for the app-delete confirm).
    // bump(colour) does a one-shot scale pop (+ optional colour).
    component GlyphBtn: Rectangle {
        property int codepoint: 0
        signal clicked()
        function bump(c) { gt.color = (c && c !== "") ? c : Theme.fg1; gbump.restart(); }
        width: 18; height: 18; radius: 4
        color: gma.containsMouse ? Theme.bg3 : "transparent"
        Text {
            id: gt; anchors.centerIn: parent
            text: Theme.glyph(codepoint)
            font.family: Theme.iconFont
            font.pixelSize: 15
            color: Theme.fg1
        }
        MouseArea {
            id: gma; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
        SequentialAnimation {
            id: gbump
            NumberAnimation { target: gt; property: "scale"; to: 1.4; duration: 110; easing.type: Easing.OutBack; easing.overshoot: 4 }
            NumberAnimation { target: gt; property: "scale"; to: 1.0; duration: 140; easing.type: Easing.InOutCubic }
        }
    }

    // Placeholder shown once you enter a mode but haven't typed anything —
    // the raw "=" / "/" / "win " prefix is hidden (see LauncherState.displayQuery).
    function placeholder(mode) {
        switch (mode) {
        case "calc":      return "Calculate";
        case "file":      return "Search files";
        case "proc":      return "Search windows";
        case "web":       return "Search the web";
        case "google":    return "Search Google";
        case "youtube":   return "Search YouTube";
        case "clip":      return "Search clipboard";
        case "tray":      return "Search tray";
        case "write":     return "Type";
        case "wallpaper": return "Search wallpapers";
        default:          return "Search apps";
        }
    }

    Item {
        id: queryRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: Theme.islandPanelPadYTop
        height: textRow.height + 2         // one line: the icon's own height

        readonly property int iconSize: root.textPx + 8
        // arc centre of the panel's bottom-left corner — result-row icons sit
        // exactly on it (unselected), and the query icon lines up with them
        readonly property real iconCx: Theme.notchFlare + Theme.islandPanelRadius

        // Its CENTER (not its left edge) lands at Theme.islandPanelPadX —
        // the same x the selected-result bar below sits at — so the icon
        // reads as part of the same left edge the whole list is aligned to,
        // not indented past it.
        // Leading icon — swaps per mode (magnifier for apps, calculator /
        // file-search / window / globe for the prefix modes). Material
        // Symbol where we have one, NF glyph otherwise.
        Item {
            id: searchIcon
            visible: LauncherState.mode !== "write"     // the note panel has nothing around its text
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.leftMargin: queryRow.iconCx - queryRow.iconSize / 2
            width: queryRow.iconSize
            height: queryRow.iconSize

            readonly property string mp: LauncherState.notePick ? Icons.place : LauncherState.noteFind ? Icons.pin : root.modeMatPath(LauncherState.mode)     // a note waiting for its place, or one to pin

            MaterialIcon {
                anchors.centerIn: parent
                visible: searchIcon.mp !== ""
                path: searchIcon.mp
                size: parent.width
                color: Theme.fg0
            }
            Text {
                anchors.centerIn: parent
                visible: searchIcon.mp === ""
                text: Theme.glyph(root.modeGlyph(LauncherState.mode))
                font.family: Theme.iconFont
                font.pixelSize: parent.width + 2
                color: Theme.fg0
            }
        }
        Item {
            id: textRow
            // Starts after the icon's own right edge + a gap — it was
            // overlapping the icon before (icon center and text start were
            // both pinned to the same x), which is what looked "bugged":
            // the cursor/text was drawing right through the glass.
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.left: parent.left
            anchors.leftMargin: note ? queryRow.iconCx - (root.textPx + 4) / 2 : queryRow.iconCx + (root.textPx + 4) / 2 + 8
            readonly property bool noteList: note && NoteState.page === "list"      // its first line is NoteBar's heading
            visible: !noteList
            readonly property real fullW: Math.max(qText.implicitWidth, placeholderText.implicitWidth) + 4
            // Long text wraps inside the panel (and short of the mode icons while one is picked), four lines at most, then
            // scrolls with the cursor. Measured from the panel's settled width, not the live one: that animates on opening.
            readonly property real edge: Theme.islandPanelW - Theme.islandPanelPadX - 2
            readonly property real roomW: (LauncherState.modeSel > 0 && modeIcons.crowded ? edge - modeIcons.width - 10 : edge) - x
            readonly property bool note: LauncherState.mode === "write"     // the quick note editor: several lines, six on show
            readonly property bool wraps: fullW > roomW
            readonly property real lineBox: root.textPx + 6
            readonly property real lineH: note ? noteText.contentHeight / Math.max(1, noteText.lineCount) : Math.ceil(queryFont.height)
            // A new note's first line is its title once there is a second: drawn red, with a little more room under it.
            // Not for a note being added to, or a file made at a typed path: there the line is plain text.
            readonly property int titleEnd: note && (!NoteState.dest || NoteState.dest.isNew === true) ? NoteState.titleEnd : -1
            readonly property bool titled: titleEnd >= 0
            readonly property real titleGap: 6
            readonly property real bodyY: titled ? noteTitle.contentHeight + titleGap : 0      // where the text under the title starts
            readonly property int titleLines: titled ? Math.max(1, noteTitle.lineCount) : 0
            FontMetrics { id: queryFont; font: qText.font }
            readonly property int lines: note ? titleLines + Math.max(1, noteText.lineCount) : wraps && lineH > 0 ? Math.max(1, Math.round(qText.contentHeight / lineH)) : 1
            readonly property int shownLines: noteList ? 1 : Math.min(lines, note ? 6 : 4)
            readonly property rect caretRect: {
                if (note) {
                    noteText.width; noteText.contentHeight; noteText.text;
                    noteTitle.width; noteTitle.contentHeight; noteTitle.text;
                    const at = Math.min(NoteState.cursor, NoteState.draft.length);
                    if (titled && at <= titleEnd) return noteTitle.positionToRectangle(Math.min(at, noteTitle.length));
                    if (noteText.length === 0) return Qt.rect(0, bodyY, 0, 0);
                    const r = noteText.positionToRectangle(Math.min(at - (titled ? titleEnd + 1 : 0), noteText.length));
                    return Qt.rect(r.x, r.y + bodyY, r.width, r.height);
                }
                qText.width; qText.contentHeight; qText.text;       // positionToRectangle() alone would not follow these
                return LauncherState.displayQuery.length === 0 ? Qt.rect(0, 0, 0, 0) : qText.positionToRectangle(LauncherState.cursorPos);
            }
            // the first line on show keeps the cursor in view; the title's extra room only counts while the title is on show
            readonly property int caretLine: lineH <= 0 ? 0 : Math.round((caretRect.y - (titled && caretRect.y >= bodyY - 1 ? titleGap : 0)) / lineH)
            readonly property int firstLine: Math.max(0, Math.min(lines - shownLines, caretLine - shownLines + 1))
            readonly property real scrollY: firstLine * lineH + (titled && firstLine >= titleLines ? titleGap : 0)
            width: wraps || note ? roomW : fullW
            height: lineBox + (shownLines - 1) * lineH + (titled && firstLine < titleLines && shownLines > titleLines ? titleGap : 0)
            clip: lines > shownLines
            Binding { target: LauncherState; property: "queryExtra"; value: textRow.height - textRow.lineBox }
            Binding { target: NoteState; property: "textWidth"; value: textRow.roomW }

            // The note being written, mirrored from LauncherInputCapture.qml like the query below: the title and, under it,
            // the rest (all of it while there is no title)
            NoteMirror {
                id: noteTitle
                visible: textRow.titled
                to: textRow.titled ? textRow.titleEnd : 0
                color: root.red
                y: (textRow.lineBox - textRow.lineH) / 2 - textRow.scrollY
                whole: NoteState.draft
                pickStart: NoteState.selStart
                pickEnd: NoteState.selEnd
                width: textRow.roomW
                font.pixelSize: root.textPx
            }
            NoteMirror {
                id: noteText
                visible: textRow.note
                from: textRow.titled ? textRow.titleEnd + 1 : 0
                y: (textRow.lineBox - textRow.lineH) / 2 - textRow.scrollY + textRow.bodyY
                whole: NoteState.draft
                pickStart: NoteState.selStart
                pickEnd: NoteState.selEnd
                width: textRow.roomW
                font.pixelSize: root.textPx
            }

            // The query, drawn by a read-only TextInput that mirrors the real (hidden) one in
            // LauncherInputCapture.qml: it gives exact glyph positions for the caret and draws
            // the selection highlight (Ctrl+A, Shift+arrows) natively. Its own caret is hidden;
            // the AnimatedCaret below is the cursor.
            TextInput {
                id: qText
                visible: !textRow.note
                readOnly: true
                activeFocusOnPress: false
                persistentSelection: true
                cursorVisible: false
                cursorDelegate: Item {}
                y: (textRow.lineBox - textRow.lineH) / 2 - textRow.scrollY
                width: textRow.wraps ? textRow.width : implicitWidth
                wrapMode: TextInput.Wrap
                text: LauncherState.displayQuery
                color: Theme.fg0
                selectionColor: Qt.rgba(1, 1, 1, 0.28)
                selectedTextColor: Theme.fg0
                font.family: Theme.fontFamily
                font.pixelSize: root.textPx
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
                id: placeholderText
                y: (textRow.lineBox - height) / 2
                x: 2.5         // right against the cursor
                visible: textRow.note ? NoteState.draft.length === 0 : LauncherState.displayQuery.length === 0
                text: LauncherState.notePick ? "Where should the note go?" : LauncherState.noteFind ? "Pin a note" : root.placeholder(LauncherState.mode)
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: root.textPx
            }
            Item {      // the cursor's line; before the placeholder when the query is empty
                width: parent.width; height: textRow.lineBox
                y: textRow.caretRect.y - textRow.scrollY
                visible: (!textRow.note || NoteState.page === "edit" && NoteState.field === 0) && !LauncherState.renaming     // a rename has its own
                AnimatedCaret {
                    anchors.fill: parent
                    caretW: 2; caretH: root.textPx + 3
                    color: Theme.fg0
                    leadMs: 50; trailMs: 100; fadeMs: 260
                    targetX: textRow.caretRect.x
                }
            }
        }

        // The other modes of the search (normal search only): Tab picks one (red, larger, as on Super+A), Enter opens it
        Row {
            id: modeIcons
            anchors.right: parent.right
            anchors.rightMargin: Theme.islandPanelPadX + 2
            anchors.verticalCenter: searchIcon.verticalCenter
            spacing: 12
            visible: opacity > 0.01
            // out of the way of a long query, back as soon as Tab picks one
            readonly property bool crowded: textRow.x + textRow.fullW > textRow.edge - width - 10
            opacity: LauncherState.mode === "apps" && (!crowded || LauncherState.modeSel > 0) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Repeater {
                model: LauncherState.modes
                Item {
                    required property var modelData
                    required property int index
                    readonly property bool picked: LauncherState.modeSel === index + 1
                    width: 15; height: 15
                    MaterialIcon {
                        anchors.centerIn: parent
                        path: root.modeMatPath(parent.modelData.mode)
                        size: 15
                        color: parent.picked ? "#d9483f" : modeMa.containsMouse ? Theme.fg0 : Theme.fg2
                        scale: parent.picked ? 1.15 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                    }
                    MouseArea {
                        id: modeMa; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: LauncherState.openMode(parent.index + 1)
                    }
                }
            }
        }

        // Calculator, empty line: what it can do. Tab or a click picks a category (red) and its examples list below
        Row {
            anchors.right: parent.right
            anchors.rightMargin: Theme.islandPanelPadX + 2
            anchors.verticalCenter: searchIcon.verticalCenter
            spacing: 14
            visible: opacity > 0.01
            opacity: LauncherState.calcCatsOn ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Repeater {
                model: LauncherState.calcCats
                Text {
                    id: catText
                    required property string modelData
                    required property int index
                    readonly property bool picked: LauncherState.calcCat === index + 1
                    text: modelData
                    color: picked ? "#d9483f" : catMa.containsMouse ? Theme.fg0 : Theme.fg2
                    font.family: Theme.fontFamily
                    font.pixelSize: root.textPx - 3
                    MouseArea {
                        id: catMa; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: LauncherState.calcCatPick(catText.picked ? 0 : catText.index + 1)
                    }
                }
            }
        }

        // File mode with hidden files on
        Text {
            anchors.right: parent.right
            anchors.rightMargin: Theme.islandPanelPadX + 2
            anchors.verticalCenter: searchIcon.verticalCenter
            visible: LauncherState.mode === "file" && FileState.hidden && textRow.x + textRow.fullW < x - 10
            text: "hidden files on"
            color: Theme.fg2
            font.family: Theme.fontFamily
            font.pixelSize: root.textPx - 4
        }

        // Clipboard mode: "clear history" — icon only, its right edge lined
        // up with the per-row delete buttons below (Ctrl+Delete does the
        // same). It asks first, a tick and a cross in its place; flashes green
        // once done.
        Item {
            id: clipClearBtn
            anchors.right: parent.right
            anchors.rightMargin: Theme.islandPanelPadX + 2
            anchors.verticalCenter: searchIcon.verticalCenter
            width: 18
            height: 18
            visible: LauncherState.mode === "clip"

            Text {
                anchors.right: ccAsk.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: LauncherState.clipAsk
                text: "Clear all?"
                color: "#d9483f"
                font.family: Theme.fontFamily
                font.pixelSize: root.textPx - 4
            }
            ConfirmButtons {
                id: ccAsk
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: LauncherState.clipAsk
                onAccepted: LauncherState.clipClear()
                onRejected: LauncherState.clipAsk = false
            }
            MaterialIcon {
                id: ccIcon
                visible: !LauncherState.clipAsk
                anchors.centerIn: parent
                path: Icons.trash
                size: 15
                color: ccMa.containsMouse ? Theme.fg0 : Theme.fg2
            }
            MouseArea {
                id: ccMa
                enabled: !LauncherState.clipAsk
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: LauncherState.clipAskClear()
            }
            SequentialAnimation {
                id: ccPulse
                running: LauncherState.confirmAction === "clipClear"
                ParallelAnimation {
                    NumberAnimation { target: ccIcon; property: "scale"; to: 1.45; duration: 110; easing.type: Easing.OutBack; easing.overshoot: 4 }
                    ColorAnimation  { target: ccIcon; property: "color"; to: Theme.success; duration: 90 }
                }
                NumberAnimation { target: ccIcon; property: "scale"; to: 1.0; duration: 140 }
            }
        }
    }

    Text {
        // Clip mode with nothing to list; other modes with no match wrap the panel round the search line.
        readonly property bool emptyClip: LauncherState.mode === "clip"
                                          && LauncherState.displayResults.length === 0
                                          && !LauncherState.clipClearing
        anchors.top: queryRow.bottom
        anchors.topMargin: 18
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Theme.islandPanelPadX
        anchors.rightMargin: Theme.islandPanelPadX
        horizontalAlignment: Text.AlignHCenter
        visible: !LauncherState.clipPreview && emptyClip
        text: LauncherState.effectiveQuery.length > 0 ? "Nothing matches" : "Nothing copied yet"
        color: Theme.fg3
        font.family: Theme.fontFamily
        font.pixelSize: root.textPx
        font.weight: Font.Light
    }

    // Clipboard image preview — takes over the 2-row result area. Square
    // thumbnail, its bottom-left corner concentric with the panel's own
    // bottom-left corner (equal islandPanelPadY inset both axes → shared
    // centre of curvature, radius = islandPanelRadius - islandPanelPadY).
    // Then the entry name, and copy / back buttons at the right (x-aligned
    // with the per-row action icons).
    Item {
        id: clipPreviewArea
        anchors.fill: parent
        visible: !!LauncherState.clipPreview || LauncherState.clipPreviewClosing

        // Subtle bubble-in when a preview opens (new thumbnail + info).
        property real inT: 1
        NumberAnimation {
            id: pvIn
            target: clipPreviewArea; property: "inT"; from: 0; to: 1
            duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.2
        }
        Connections {
            target: LauncherState
            function onClipPreviewChanged() { if (LauncherState.clipPreview) pvIn.restart(); }
        }
        opacity: Math.min(1, clipPreviewArea.inT * 1.8)
        scale: 0.93 + 0.07 * clipPreviewArea.inT
        transformOrigin: Item.BottomLeft

        Item {
            id: thumb
            anchors.left: parent.left
            // Bottom-left corner concentric with the panel's bottom-left
            // corner: the panel's left wall sits at x = notchFlare, its
            // bottom fillet radius is islandPanelRadius. Equal gap
            // (islandPanelRadius - rad) around the corner ⇒ these margins.
            readonly property real rad: 13
            anchors.leftMargin: Theme.notchFlare + Theme.islandPanelRadius - rad
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.islandPanelRadius - rad
            width: height
            height: 48

            Rectangle {
                anchors.fill: parent
                radius: thumb.rad
                color: Theme.bg3
                antialiasing: true
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: LauncherState.clipPreviewPath === ""
                    path: Icons.clipImage
                    size: 20
                    color: Theme.fg3
                }
            }
            Image {
                id: thumbImg
                anchors.fill: parent
                source: LauncherState.clipPreviewPath
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                cache: false
                visible: false
                layer.enabled: true
            }
            Rectangle {
                id: thumbMask
                anchors.fill: parent
                radius: thumb.rad
                antialiasing: true
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                anchors.fill: parent
                source: thumbImg
                maskEnabled: true
                maskSource: thumbMask
                maskThresholdMin: 0.5
                visible: LauncherState.clipPreviewPath !== ""
            }
            Rectangle {
                id: thumbBorder
                anchors.fill: parent
                radius: thumb.rad
                color: "transparent"
                border.width: 2
                border.color: "transparent"
                antialiasing: true
            }
            SequentialAnimation {
                running: LauncherState.confirmAction === "flash" && !!LauncherState.clipPreview
                ParallelAnimation {
                    NumberAnimation { target: thumb; property: "scale"; to: 1.05; duration: 110; easing.type: Easing.OutBack }
                    ColorAnimation  { target: thumbBorder; property: "border.color"; to: Theme.success; duration: 90 }
                }
                ParallelAnimation {
                    NumberAnimation { target: thumb; property: "scale"; to: 1.0; duration: 150 }
                    ColorAnimation  { target: thumbBorder; property: "border.color"; to: "transparent"; duration: 160 }
                }
            }
        }
        Text {
            id: pvName
            anchors.left: thumb.right
            anchors.leftMargin: 12
            anchors.right: pvActions.left
            anchors.rightMargin: 12
            anchors.verticalCenter: thumb.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            text: LauncherState.clipPreview ? LauncherState.clipPreview.name : ""
            color: Theme.fg0
            font.family: Theme.fontFamily
            font.pixelSize: root.textPx
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        // Copy (Enter) / close (Esc) — stacked at the right, horizontal
        // centre on the same axis as the clear-history button above.
        Column {
            id: pvActions
            anchors.right: parent.right
            anchors.rightMargin: Theme.islandPanelPadX + 2
            anchors.verticalCenter: thumb.verticalCenter
            spacing: 6
            IconBtn {
                id: pvCopy
                path: Icons.copy
                confirming: LauncherState.confirmAction === "flash" && !!LauncherState.clipPreview
                onClicked: LauncherState.clipEnter(LauncherState.clipPreview)
            }
            GlyphBtn {
                id: pvBack
                codepoint: 0xF057   // circle-cross, matches the delete-confirm cross
                onClicked: LauncherState.clipPreviewClose()
            }
        }
        Connections {
            target: LauncherState
            function onClipPreviewBack() { pvBack.bump(""); }
        }
    }

    // the note panel's own buttons: the heading and plus over the pins, or where the text goes, Cancel and save under it
    NoteBar {
        anchors.fill: parent
        visible: LauncherState.mode === "write"
        side: queryRow.iconCx - (root.textPx + 4) / 2
        rightSide: Theme.islandPanelPadX
        headY: queryRow.y
        rowY: queryRow.y + queryRow.height + 18
    }

    ListView {
        id: listView
        visible: !LauncherState.clipPreview && !LauncherState.clipPreviewClosing
        anchors.top: queryRow.bottom
        anchors.topMargin: 18
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: queryRow.iconCx - (root.textPx + 4) / 2
        anchors.rightMargin: Theme.islandPanelPadX
        // Whole rows only (not anchored to the panel bottom, which let a sliver of the next one show), easing with the panel
        height: LauncherState.visibleRows * root.rowH
        Behavior on height { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
        // keep the selection in view as the list changes size or an app's windows open: the app at the top when they do
        function _follow() {
            var shown = LauncherState.mode === "file" ? FileState.revealIndex(LauncherState.visibleRows) : -1;
            if (shown >= 0) positionViewAtIndex(shown, ListView.Contain);     // a folder just opened: bring its contents in
            var key = LauncherState.expandedKey;
            if (key !== "") positionViewAtIndex(LauncherState._parentIndex(key), ListView.Beginning);
            positionViewAtIndex(LauncherState.selectedIndex, ListView.Contain);
        }
        onHeightChanged: Qt.callLater(_follow)
        onModelChanged: Qt.callLater(_follow)
        clip: true
        model: LauncherState.displayResults

        // Arrow-key navigation past what's visible scrolls the list to keep
        // the selected row in view, instead of silently selecting something
        // off-screen.
        Connections {
            target: LauncherState
            function onSelectedIndexChanged() {
                listView.positionViewAtIndex(LauncherState.selectedIndex, ListView.Contain);
            }
        }

        delegate: Item {
            id: drow
            required property var modelData
            required property int index
            width: ListView.view.width
            height: root.rowH

            readonly property bool selected: index === LauncherState.selectedIndex
                                             && !(LauncherState.mode === "write" && NoteState.page === "list" && NoteState.head > 0)
            readonly property bool inTree: LauncherState.mode === "file"
            // the detail after the name; a new note shows the file name it will get, a failed save says so
            readonly property bool stayed: !!LauncherState.deleteFailed && LauncherState.deleteFailed.path === LauncherState.pathToDelete(modelData)
            readonly property bool moveErr: !!modelData.move && LauncherState.moveFailed !== ""
            readonly property bool failed: stayed || moveErr || modelData.type === "note" && selected && NoteState.error !== ""
            readonly property var update: LauncherState.updateOf(modelData)
            // the picked app with an update says what Ctrl+U would do (short: the row cuts off the rest)
            readonly property string updateText: !update || !selected ? "" : update.src === "repo" ? "Ctrl+U: full system upgrade" : "Ctrl+U: update to " + root.shortVer(update.new)
            readonly property string sub: stayed ? LauncherState.deleteFailed.text : moveErr ? LauncherState.moveFailed : failed ? NoteState.error : modelData.type === "note" && modelData.isNew ? NoteState.stem : updateText !== "" ? updateText : (modelData.sub || "")
            // its name open for editing (F2), or it is the entry being moved (Ctrl+M): faint where it still is
            readonly property bool renaming: LauncherState.renaming && modelData.type === "file" && modelData.treeKey === LauncherState.renameKey
            readonly property bool carried: !!LauncherState.moving && modelData.type === "file" && modelData.path === LauncherState.moving.path
            readonly property int indent: modelData.depth ? Math.min(modelData.depth, 8) * 14 : modelData.child ? 14 : 0
            readonly property int iconSize: root.textPx + 4
            // Selected = bar takes the icon's spot at the row's left edge and the
            // icon + name slide right (same as the notification center), so
            // unselected icons stay concentric with the panel corner.
            property real shift: selected ? 8 : 0
            readonly property int windowCount: LauncherState.appWindows(modelData).length
            Behavior on shift { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            // Row swipe-out on a committed delete / a full clipboard clear.
            transform: Translate { id: swipeT }
            function _resetSwipe() { swipeT.x = 0; drow.opacity = 1; }
            // ListView reuses delegates by index, so when the model shifts up
            // after a delete, snap this row's transform back.
            onModelDataChanged: _resetSwipe()
            SequentialAnimation {
                id: rowSwipe
                property int startDelay: 170
                PauseAnimation { duration: rowSwipe.startDelay }
                ParallelAnimation {
                    NumberAnimation { target: swipeT; property: "x"; to: drow.width; duration: 240; easing.type: Easing.InCubic }
                    NumberAnimation { target: drow; property: "opacity"; to: 0; duration: 220 }
                }
            }
            Connections {
                target: LauncherState
                function onDeleteCommitted(row) {
                    if (row === drow.index) { okBtn.bump(Theme.success); rowSwipe.startDelay = 170; rowSwipe.start(); }
                }
                function onDeleteCancelled(row) {
                    if (row === drow.index) xBtn.bump("");
                }
                function onClipClearingChanged() {
                    if (LauncherState.clipClearing) { rowSwipe.startDelay = drow.index * 45; rowSwipe.start(); }
                    else drow._resetSwipe();
                }
            }

            // Selected = a colored bar on the left, not a filled background (a dot on an app's window rows and inside folders).
            // On a copy-confirm it bubbles up + goes green, then settles back.
            Rectangle {
                id: selBar
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool dot: !!modelData.child
                readonly property color base: Theme.fg0
                width: dot ? 6 : 3
                height: dot ? 6 : parent.height - 4
                radius: width / 2
                color: base
                visible: parent.selected && LauncherState.modeSel === 0     // while a mode icon is picked, Enter is its
                transformOrigin: Item.Center
            }
            Connections {
                target: LauncherState
                function onConfirmActionChanged() {
                    if (LauncherState.confirmAction !== "" && LauncherState.confirmRow === index)
                        selBarPulse.restart();
                }
            }
            SequentialAnimation {
                id: selBarPulse
                ParallelAnimation {
                    NumberAnimation { target: selBar; property: "scale"; to: 1.45; duration: 120; easing.type: Easing.OutBack; easing.overshoot: 5 }
                    ColorAnimation  { target: selBar; property: "color"; to: Theme.success; duration: 90 }
                }
                PauseAnimation { duration: 70 }
                ParallelAnimation {
                    NumberAnimation { target: selBar; property: "scale"; to: 1.0; duration: 150; easing.type: Easing.InOutCubic }
                    ColorAnimation  { target: selBar; property: "color"; to: selBar.base; duration: 170 }
                }
            }
            // a folder in the file tree: points down while open
            MaterialIcon {
                anchors.left: parent.left
                anchors.leftMargin: drow.shift + drow.indent
                anchors.verticalCenter: parent.verticalCenter
                visible: drow.inTree && !!modelData.isDir && modelData.type !== "pick"
                path: Icons.treeChevron
                size: 13
                color: modelData.open ? root.red : Theme.fg2
                rotation: modelData.open ? 90 : 0
            }
            // Real app icon (app / window rows) → Material Symbol (file /
            // calc / web) → NF codepoint from the `nf:` icon field (Google /
            // GitHub) → NF fallback glyph.
            Item {
                id: icon
                anchors.left: parent.left
                // an open app's windows sit in from it; in file mode each level of the tree does, past a column for the chevron
                anchors.leftMargin: parent.shift + drow.indent + (drow.inTree ? 13 : 0)
                anchors.verticalCenter: parent.verticalCenter
                width: parent.iconSize
                height: parent.iconSize
                visible: modelData.type !== "filenote"
                opacity: drow.carried ? 0.45 : 1
                Behavior on opacity { NumberAnimation { duration: 150 } }

                readonly property bool app: root.usesAppIcon(modelData)
                readonly property int nf: root.nfCp(modelData)
                readonly property string mp: root.typeMatPath(modelData)

                AppIcon {
                    anchors.centerIn: parent
                    visible: icon.app
                    iconName: icon.app ? (modelData.icon || "") : ""
                    size: parent.width
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: !icon.app && icon.nf < 0 && icon.mp !== ""
                    path: icon.mp
                    size: parent.width
                    color: Theme.fg1
                }
                Text {
                    anchors.centerIn: parent
                    visible: !icon.app && (icon.nf >= 0 || icon.mp === "")
                    text: Theme.glyph(icon.nf >= 0 ? icon.nf : root.typeGlyph(modelData))
                    font.family: Theme.iconFont
                    font.pixelSize: parent.width + 2
                    color: Theme.fg1
                }
            }
            // Name, then a dot separator, then the description inline —
            // fainter/smaller, elided on its own so a long description
            // never pushes the name around. No extra row, no extra height.
            Text {
                id: nameText
                anchors.left: icon.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: drow.renaming ? LauncherState.renameText : modelData.name     // the editor below takes its place and size
                opacity: drow.renaming ? 0 : 1
                color: modelData.type === "filenote" || drow.carried ? Theme.fg3 : Theme.fg0
                Behavior on color { ColorAnimation { duration: 150 } }
                font.family: Theme.fontFamily
                font.pixelSize: root.textPx
                font.weight: Font.Medium
                elide: Text.ElideRight

                // With a sub (app/window rows), the name is normally
                // content-width — so a short name still sits right next to
                // the sub text instead of the row stretching out to the far
                // edge — but it's capped at the same right boundary as the
                // plain case (rowActions, or the row edge) so a long window
                // title still elides instead of running under the delete
                // button.
                readonly property bool contentWidth: !!drow.sub || drow.windowCount > 0 || pinMark.visible     // the count or pin follows the name
                readonly property real rightBound: rowActions.shown ? rowActions.x : parent.width
                // When there's a sub (the " · cursor · ws 2" detail), reserve
                // room for it up front instead of letting the name eat the
                // whole row — otherwise a long window title pushes the dot
                // separator and detail text off the edge entirely.
                readonly property real subReserve: (drow.sub ? (modelData.child && !drow.inTree ? 40 : 100) : 0) + (drow.windowCount > 0 ? countBadge.width + 6 : 0) + (pinMark.visible ? 18 : 0)
                width: Math.max(0, Math.min(contentWidth ? implicitWidth : Infinity, rightBound - x - 12 - subReserve))
            }
            // The name being changed: a faint field over the name, mirroring the rename field in LauncherInputCapture.qml
            // (its text, selection and cursor), with the search line's cursor. Scrolls with the cursor when the name is long.
            Rectangle {
                anchors.fill: renameMirror
                anchors.margins: -3
                anchors.leftMargin: -5; anchors.rightMargin: -5
                radius: 5
                color: Qt.rgba(1, 1, 1, 0.07)
                opacity: drow.renaming ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            TextInput {
                id: renameMirror
                anchors.left: nameText.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(nameText.width, 40)
                visible: drow.renaming
                readOnly: true
                activeFocusOnPress: false
                persistentSelection: true
                cursorVisible: false
                cursorDelegate: Item {}
                autoScroll: true
                clip: true
                text: drow.renaming ? LauncherState.renameText : ""
                color: Theme.fg0
                selectionColor: Qt.rgba(1, 1, 1, 0.28)
                selectedTextColor: Theme.fg0
                font: nameText.font
                function sync() {
                    if (!drow.renaming) return;
                    var a = LauncherState.renameSelStart, b = LauncherState.renameSelEnd, c = LauncherState.renameCursor;
                    if (b > a) { if (c === a) select(b, a); else select(a, b); }
                    else { deselect(); cursorPosition = c; }
                }
                onTextChanged: Qt.callLater(sync)
                Connections {
                    target: LauncherState
                    function onRenameCursorChanged() { renameMirror.sync(); }
                    function onRenameSelStartChanged() { renameMirror.sync(); }
                    function onRenameSelEndChanged() { renameMirror.sync(); }
                }
                AnimatedCaret {
                    anchors.fill: parent
                    caretW: 2; caretH: root.textPx + 3
                    color: Theme.fg0
                    leadMs: 50; trailMs: 100; fadeMs: 260
                    active: drow.renaming
                    targetX: renameMirror.cursorRectangle.x
                }
            }
            // pinned in the file tree (the selected row shows the same pin as its button)
            MaterialIcon {
                id: pinMark
                anchors.left: nameText.right
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: !!modelData.pinned && !rowActions.shown && !(LauncherState.mode === "write" && NoteState.page === "list")     // there all are
                path: Icons.pin
                size: 12
                color: Theme.fg2
            }
            // an update is waiting (the picked row shows it as a button by the delete one)
            UpdateGlyph {
                id: updateMark
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                visible: !!drow.update && !rowActions.shown
                col: Theme.fg2
            }
            // how many windows the app has open
            Rectangle {
                id: countBadge
                anchors.left: nameText.right
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: drow.windowCount > 0
                width: Math.max(height, countText.implicitWidth * countText.k + 8)
                height: 14
                radius: 7
                color: Theme.bg3
                // Centred on the digits' own outline: centring the line box leaves them high. Laid out at 4x and scaled down,
                // because the text metrics come in whole pixels and at 10 px that alone puts a digit visibly off centre.
                Text {
                    id: countText
                    readonly property real k: 0.25
                    x: countBadge.width / 2 - k * (countInk.tightBoundingRect.x + countInk.tightBoundingRect.width / 2)
                       - (text === "1" ? 0.5 : 0)     // a lone 1 carries its weight in the stem, right of its box
                    y: countBadge.height / 2 - k * (baselineOffset + countInk.tightBoundingRect.y + countInk.tightBoundingRect.height / 2)
                    transformOrigin: Item.TopLeft
                    scale: k
                    text: drow.windowCount
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: 40
                    font.weight: Font.DemiBold
                    renderType: Text.CurveRendering     // draws the outline itself, between pixels, at the scaled size
                    TextMetrics { id: countInk; font: countText.font; text: countText.text }
                }
            }
            Text {
                id: dotSep
                anchors.left: drow.windowCount > 0 ? countBadge.right : pinMark.visible ? pinMark.right : nameText.right
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: !!drow.sub
                text: "·"
                color: Theme.fg3
                font.pixelSize: root.textPx - 2
            }
            Text {
                anchors.left: dotSep.right
                anchors.leftMargin: 6
                anchors.right: rowActions.shown ? rowActions.left : updateMark.visible ? updateMark.left : parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: !!drow.sub
                text: drow.sub
                color: drow.failed ? root.red : Theme.fg3
                font.pixelSize: root.textPx - 2
                elide: Text.ElideRight
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: LauncherState.activate(modelData)
            }
            // Selected-row actions: file → copy path / copy parent path;
            // calc → copy result; app → delete (morphs to check/cross on the
            // Delete key). Copy icons flash green on success; the delete
            // confirm has its own morph + swipe-out (see below / drow).
            Row {
                id: rowActions
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                readonly property bool isFile: modelData.type === "file"
                readonly property bool isCalc: modelData.type === "calc"
                readonly property bool isApp:  modelData.type === "app"
                readonly property bool isDeletable: LauncherState.deletable(modelData)
                readonly property string notePath: modelData.type === "note" ? NoteState.openPathOf(modelData) : ""     // pinnable
                readonly property bool shown: parent.selected && (isFile || isCalc || isDeletable || notePath !== "") || drow.renaming
                readonly property bool tools: isFile && !drow.renaming      // the usual buttons; a rename shows only keep / leave
                visible: opacity > 0.01
                opacity: shown ? 1 : 0
                scale: shown ? 1 : 0.6
                transformOrigin: Item.Right
                Behavior on opacity { NumberAnimation { duration: 90 } }
                Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                IconBtn {
                    visible: rowActions.isCalc
                    path: Icons.copy
                    confirming: LauncherState.confirmAction === "calcCopy" && LauncherState.confirmRow === index
                    onClicked: LauncherState.calcCopy(modelData)
                }
                IconBtn {
                    visible: rowActions.tools && drow.inTree || rowActions.notePath !== ""
                    path: FileState.isPinned(rowActions.notePath || modelData.path) ? Icons.unpin : Icons.pin     // what a click does
                    onClicked: rowActions.notePath !== "" ? LauncherState.notePinToggle(modelData) : LauncherState.filePinToggle(modelData)
                }
                IconBtn {
                    visible: rowActions.tools && drow.inTree && !LauncherState.moving
                    path: Icons.rename
                    onClicked: LauncherState.fileRenameStart(modelData)
                }
                IconBtn {
                    visible: rowActions.tools && drow.inTree
                    path: Icons.move
                    tint: drow.carried ? root.red : Theme.fg1        // picked up; a click puts it back
                    onClicked: LauncherState.fileMoveStart(modelData)
                }
                IconBtn {
                    visible: rowActions.tools
                    path: modelData.isDir ? Icons.folderCopyPath : Icons.fileCopyPath
                    confirming: LauncherState.confirmAction === "copyPath" && LauncherState.confirmRow === index
                    onClicked: LauncherState.fileCopyPath(modelData)
                }
                IconBtn {
                    visible: rowActions.tools
                    path: Icons.copyParentPath
                    confirming: LauncherState.confirmAction === "copyParent" && LauncherState.confirmRow === index
                    onClicked: LauncherState.fileCopyParent(modelData)
                }
                // Delete (app uninstall / close window / delete clip entry / file or note to the Trash):
                // single trash button ⇄ [check] [cross]
                Row {      // a rename: keep the new name / leave the old one
                    visible: drow.renaming
                    spacing: 3
                    GlyphBtn { codepoint: 0xF058; onClicked: LauncherState.fileRenameCommit() }
                    GlyphBtn { codepoint: 0xF057; onClicked: LauncherState.fileRenameCancel() }
                }
                Rectangle {      // update this app (Ctrl+U)
                    visible: !!drow.update && !drow.renaming && !appActions.armed
                    width: 18; height: 18; radius: 4
                    color: updateMa.containsMouse ? Theme.bg3 : "transparent"
                    UpdateGlyph { anchors.centerIn: parent }
                    MouseArea {
                        id: updateMa; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: LauncherState.appUpdate(modelData)
                    }
                }
                Item {
                    id: appActions
                    visible: rowActions.isDeletable && !drow.renaming
                    height: 18
                    width: armed ? 39 : 18
                    Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                    // stays true through the commit swipe AND the brief
                    // cancel hold so the check / X pop isn't cut short
                    readonly property bool armed: (LauncherState.deleteArmed || LauncherState.deleteCommitting
                                                   || LauncherState.deleteCancelling)
                                                  && LauncherState.deleteRow === drow.index

                    IconBtn {
                        anchors.centerIn: parent
                        path: Icons.trash
                        opacity: appActions.armed ? 0 : 1
                        scale: appActions.armed ? 0.5 : 1
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: 90 } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                        onClicked: LauncherState.appDeleteArm(modelData)
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 3
                        opacity: appActions.armed ? 1 : 0
                        scale: appActions.armed ? 1 : 0.5
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: 90 } }
                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                        GlyphBtn { id: okBtn; codepoint: 0xF058; onClicked: LauncherState.appDeleteCommit(modelData) }
                        GlyphBtn { id: xBtn;  codepoint: 0xF057; onClicked: LauncherState.appDeleteCancel() }
                    }
                }
            }
        }
    }
}
