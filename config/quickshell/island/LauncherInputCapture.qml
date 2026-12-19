import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/theme"
import "root:/launcher"

// Invisible keystroke-capture window. This exists for exactly one reason:
// Hyprland can't reliably hand keyboard focus to a surface that's already
// been on screen (the island, permanently visible) — only to one that maps
// fresh at the same moment it asks for focus. So the actual text field
// lives here, in its own freshly-mapped window, with nothing drawn at all.
// island/LauncherView.qml (inside the real island) shows what you actually
// see, updated live as this edits LauncherState.query — so what's on
// screen is always the real island's own expand animation, never this.
// Per-screen (multi-monitor fix, 2026-10-05): this was a single window with
// no `screen:` binding, defaulting to whichever screen Quickshell picks —
// completely independent of which monitor is actually focused. Opening
// search while focused on the "wrong" (non-default) screen meant the REAL
// EXCLUSIVE keyboard focus landed on a different output than the visible
// search panel (island/Island.qml IS per-screen). Switching monitors with
// search still open then left this stale, off-screen surface holding
// Exclusive focus with no clean handoff target on the new output — the author:
// "my keybinds or keyboard doesn't work [until] I open power menu and
// close it to reset it" (power menu's own requestMode("power") forces
// LauncherState.hide() as a side effect, finally releasing the stuck
// claim). Each screen's own instance now only maps/claims focus while it's
// BOTH open and the currently-focused screen, so the real input capture
// always lives on the same output the visible panel does.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: root
        required property ShellScreen modelData
        screen: modelData
        readonly property bool hereAndOpen: LauncherState.open && IslandState.focusedScreenName === modelData.name

        visible: hereAndOpen
        anchors { top: true; left: true; right: true }
        implicitHeight: Theme.islandPanelH
        color: "transparent"
        exclusiveZone: 0

        WlrLayershell.namespace: "qs-island-launcher-input"
        WlrLayershell.keyboardFocus: root.hereAndOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // Write mode has a field of its own (more than one line); the search field has the keys otherwise
        readonly property bool writing: LauncherState.mode === "write"
        function _refocus() {
            if (!root.hereAndOpen) return;
            if (root.writing) noteInput.grab();
            else if (LauncherState.renaming) renameInput.forceActiveFocus();
            else if (!input.activeFocus) input.forceActiveFocus();
        }
        onHereAndOpenChanged: Qt.callLater(_refocus)
        Connections {
            target: LauncherState
            function onOpenChanged() { Qt.callLater(root._refocus); }
            function onModeChanged() { Qt.callLater(root._refocus); }
        }

    TextInput {
        id: input
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: Theme.islandPanelPadYTop
        width: Theme.islandPanelW - 2 * Theme.islandPanelPadX
        height: 24
        color: "transparent"
        selectionColor: "transparent"
        selectedTextColor: "transparent"
        font.family: Theme.fontFamily
        font.pixelSize: 16

        // Same not-a-direct-binding reasoning as the old Launcher.qml: an
        // internal edit severs a `text: LauncherState.query` binding, which
        // would leave stale text after a close/reopen.
        onTextEdited: LauncherState.query = text
        // Mirrors on every cursor move for any reason — typing, arrow keys,
        // Home/End, Ctrl+Left/Right, a mouse click — so LauncherView.qml can
        // draw the blinking cursor at its real position, not just the end.
        onCursorPositionChanged: LauncherState.rawCursorPos = cursorPosition
        // ...and the selection, so Ctrl+A / Shift+arrows are visible in LauncherView.
        onSelectionStartChanged: LauncherState.rawSelStart = selectionStart
        onSelectionEndChanged:   LauncherState.rawSelEnd = selectionEnd
        // Keeps the text cursor out of the mode prefix ("/", "wp ", ...): the prefix is hidden on
        // screen, so a cursor inside it would put typed text in a spot you can't see.
        function _clampToPrefix() {
            var p = LauncherState.prefixLen;
            if (cursorPosition >= p) return;
            if (selectionStart !== selectionEnd) moveCursorSelection(p, TextInput.SelectCharacters);
            else cursorPosition = p;
        }
        Connections {
            target: LauncherState
            function onOpenChanged() {
                // root.hereAndOpen guard: this fires on EVERY screen's
                // instance (LauncherState is a singleton) — without it,
                // every screen would try to force-focus its own copy,
                // not just the one actually mapped on the focused output.
                if (LauncherState.open && root.hereAndOpen) {
                    input.text = LauncherState.query;
                    input.forceActiveFocus();
                    LauncherState.rawCursorPos = input.cursorPosition;
                }
            }
            // Pull in query changes made in code (e.g. Enter navigating into a
            // folder in file search) — the guard makes this a no-op for the
            // user's own keystrokes, which set query FROM input.text.
            function onQueryChanged() {
                if (LauncherState.open && input.text !== LauncherState.query) {
                    input.text = LauncherState.query;
                    input.cursorPosition = input.text.length;
                }
            }
        }

        // Esc backs out of an image preview / a pending delete confirm first,
        // then closes.
        Keys.onEscapePressed: {
            if (LauncherState.clipAsk)            LauncherState.clipAsk = false;
            else if (LauncherState.clipPreview)   LauncherState.clipPreviewClose();
            else if (LauncherState.deleteArmed) LauncherState.appDeleteCancel();
            else if (LauncherState.moving) LauncherState.fileMoveCancel();
            else if (LauncherState.expandedKey !== "") LauncherState.collapse();
            else if (LauncherState.notePick) LauncherState.noteBack();
            else if (LauncherState.noteFind) LauncherState.noteFindBack();
            else LauncherState.hide();
        }
        Keys.onDownPressed: {
            LauncherState.clipAsk = false;
            LauncherState.modeSel = 0;
            LauncherState.selectedIndex = Math.min(LauncherState.selectedIndex + 1, LauncherState.displayResults.length - 1);
        }
        Keys.onUpPressed: { LauncherState.clipAsk = false; LauncherState.modeSel = 0; LauncherState.selectedIndex = Math.max(LauncherState.selectedIndex - 1, 0); }

        // Left/Right move the carousel selection in wallpaper mode only —
        // every other mode needs them for real text-cursor movement (Ctrl+
        // Left/Right, mid-query editing), so this is gated, not global.
        // Holding the key speeds the carousel up: 1 step per repeat at first,
        // then 2, 3, 5 per repeat the longer it's held. Released = reset.
        property int _wpRepeat: 0
        function _wpStep(event) {
            _wpRepeat = event.isAutoRepeat ? _wpRepeat + 1 : 0;
            return _wpRepeat < 6 ? 1 : _wpRepeat < 16 ? 2 : _wpRepeat < 32 ? 3 : 5;
        }
        Keys.onReleased: (event) => { if (!event.isAutoRepeat) _wpRepeat = 0; }
        // A named Keys handler accepts its key by default, so outside the wallpaper carousel these
        // used to swallow Left/Right (and Ctrl/Shift+Left/Right) instead of moving the text cursor:
        // they now hand the key on (accepted = false) and only keep the cursor out of the prefix.
        Keys.onLeftPressed: (event) => {
            if (LauncherState.mode !== "wallpaper") {
                var shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                if (!shift && input.selectionStart === input.selectionEnd && input.cursorPosition <= LauncherState.prefixLen) {
                    event.accepted = true;   // already at the start of the visible text
                    return;
                }
                event.accepted = false;
                Qt.callLater(input._clampToPrefix);
                return;
            }
            LauncherState.selectedIndex = Math.max(LauncherState.selectedIndex - _wpStep(event), 0);
            event.accepted = true;
        }
        Keys.onRightPressed: (event) => {
            if (LauncherState.mode !== "wallpaper") { event.accepted = false; return; }
            LauncherState.selectedIndex =
                Math.min(LauncherState.selectedIndex + _wpStep(event), LauncherState.displayResults.length - 1);
            event.accepted = true;
        }

        // Enter, Shift+Enter, Delete (app/window/clip delete), Ctrl+Delete
        // (clear clipboard, asks) and the file-search copy chords are handled here
        // so the combos don't get eaten as text.
        Keys.onPressed: (event) => {
            var res = LauncherState.displayResults;
            var sel = res[LauncherState.selectedIndex];
            var ctrl  = (event.modifiers & Qt.ControlModifier) !== 0;
            var shift = (event.modifiers & Qt.ShiftModifier)   !== 0;
            var alt   = (event.modifiers & Qt.AltModifier)      !== 0;
            var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;

            // ── wiping the clipboard: Enter does it, Ctrl+Delete again changes nothing, any other key leaves the question ──
            if (LauncherState.clipAsk) {
                if (enter) {
                    if (ctrl || shift || alt) LauncherState.clipAsk = false;
                    else if (!event.isAutoRepeat) LauncherState.clipClear();
                    event.accepted = true; return;
                }
                if (event.key === Qt.Key_Delete && ctrl) { event.accepted = true; return; }
                if (event.key !== Qt.Key_Control) LauncherState.clipAsk = false;
            }

            // ── delete-confirm mode ──
            if (LauncherState.deleteArmed) {
                if (enter) {      // plain Enter confirms; Ctrl / Shift / Alt + Enter only leave the question
                    if (ctrl || shift || alt) LauncherState.appDeleteCancel();
                    else if (!event.isAutoRepeat) LauncherState.appDeleteCommit(sel);
                    event.accepted = true;
                }
                // arrows / typing fall through and cancel it via LauncherState
                return;
            }

            // Ctrl+U updates the picked app; with no update waiting it clears the line, as ever
            if (event.key === Qt.Key_U && ctrl && !shift && !alt && LauncherState.updateOf(sel)) {
                if (!event.isAutoRepeat) LauncherState.appUpdate(sel);
                event.accepted = true; return;
            }

            // ── choosing a place for the note: Ctrl+O goes back to it, Ctrl+Enter picks the row, folder or file ──
            if (LauncherState.notePick && ctrl && !shift && !alt && (event.key === Qt.Key_O || enter)) {
                if (!event.isAutoRepeat) { if (enter) LauncherState.notePickRow(sel); else LauncherState.noteBack(); }
                event.accepted = true; return;
            }

            // ── mode icons: Tab / Shift+Tab pick, Enter opens; Backspace on a mode's empty line goes back ──
            if (LauncherState.mode === "apps" && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                LauncherState.modeStep(event.key === Qt.Key_Backtab || shift ? -1 : 1);
                event.accepted = true; return;
            }
            if (LauncherState.calcCatsOn && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {     // calculator categories
                LauncherState.calcCatStep(event.key === Qt.Key_Backtab || shift ? -1 : 1);
                event.accepted = true; return;
            }
            if (enter && LauncherState.modeSel > 0) { LauncherState.openMode(LauncherState.modeSel); event.accepted = true; return; }

            if (LauncherState.mode === "file" && event.key === Qt.Key_H && ctrl && !shift && !alt) {     // hidden files
                LauncherState.toggleHiddenFiles(); event.accepted = true; return;
            }

            if (LauncherState.mode === "file" && event.key === Qt.Key_P && ctrl && !shift && !alt) {     // pin / unpin
                LauncherState.filePinToggle(sel); event.accepted = true; return;
            }

            // ── file mode: F2 renames, Ctrl+M picks the entry up to move it, Ctrl+Enter puts it down in a folder ──
            if (LauncherState.mode === "file" && event.key === Qt.Key_F2 && !ctrl && !shift && !alt) {
                if (!event.isAutoRepeat) LauncherState.fileRenameStart(sel);
                event.accepted = true; return;
            }
            if (LauncherState.mode === "file" && event.key === Qt.Key_M && ctrl && !shift && !alt) {
                if (!event.isAutoRepeat) LauncherState.fileMoveStart(sel);
                event.accepted = true; return;
            }
            if (LauncherState.moving && enter && ctrl && !shift && !alt) {
                if (!event.isAutoRepeat && sel && (sel.type === "pick" || sel.type === "file" && sel.isDir)) LauncherState.fileMoveTo(sel.path);
                event.accepted = true; return;
            }

            // ── file mode: one branch back, edit the path, select it or back to the top, onto the shelf ──
            if (LauncherState.mode === "file") {
                var noText = input.selectionStart === input.selectionEnd;     // with text selected the keys edit it, as ever
                var typed = input.text.length > LauncherState.prefixLen;
                if (event.key === Qt.Key_Backspace && alt && !ctrl && !shift) {
                    if (LauncherState.fileBack() || typed) { event.accepted = true; return; }      // else: leaves the mode, below
                }
                if (event.key === Qt.Key_Backspace && ctrl && !shift && !alt && noText) {          // edit a typed path by name
                    var p = LauncherState.prefixLen;
                    var cut = LauncherState.fileCutSegment(input.text.slice(p), input.cursorPosition - p);
                    if (cut) { LauncherState.query = input.text.slice(0, p) + cut.text; input.cursorPosition = p + cut.cursor; event.accepted = true; return; }
                }
                if (event.key === Qt.Key_L && ctrl && !shift && !alt) {
                    if (typed) input.select(LauncherState.prefixLen, input.text.length);
                    else LauncherState.fileTop();
                    event.accepted = true; return;
                }
                if (event.key === Qt.Key_C && ctrl && !shift && !alt && noText) { LauncherState.fileToShelf(sel); event.accepted = true; return; }
            }

            // ── text-field shortcuts (on the text after the hidden mode prefix) ──
            var pfx = LauncherState.prefixLen;
            if (event.key === Qt.Key_Backspace && LauncherState.mode !== "apps" && !LauncherState.clipPreview
                    && input.text.length <= pfx) {
                LauncherState.leaveMode(); event.accepted = true; return;
            }
            if (event.key === Qt.Key_Home) {
                if (shift) input.moveCursorSelection(pfx, TextInput.SelectCharacters);
                else input.cursorPosition = pfx;
                event.accepted = true; return;
            }
            if (event.key === Qt.Key_A && ctrl && !shift && !alt) {
                input.select(pfx, input.text.length); event.accepted = true; return;
            }

            if (event.key === Qt.Key_Delete && ctrl && LauncherState.mode === "clip") {
                if (!event.isAutoRepeat) LauncherState.clipAskClear(); event.accepted = true; return;
            }
            // Plain Delete deletes text forward while there is text to delete (or a selection);
            // only at the end of the text does it arm "delete app", as before. Ctrl/Shift+Delete
            // are always text edits (delete word, ...), never an app delete.
            if (event.key === Qt.Key_Delete) {
                var atEnd = input.cursorPosition >= input.text.length && input.selectionStart === input.selectionEnd;
                if (!atEnd || ctrl || shift || alt) return;
                if (sel) { if (!event.isAutoRepeat) LauncherState.appDeleteArm(sel); event.accepted = true; }
                return;   // no-ops if not deletable
            }

            if (event.key === Qt.Key_C && ctrl && alt && !shift) { LauncherState.fileCopyPath(sel);   event.accepted = true; }
            else if (event.key === Qt.Key_C && ctrl && shift) { LauncherState.fileCopyParent(sel); event.accepted = true; }
            else if (enter && shift) {
                if (sel && sel.type === "file" && LauncherState.mode !== "file") LauncherState.fileOpenParent(sel);
                else LauncherState.rowShiftEnter();
                event.accepted = true;
            }
            else if (enter) {
                if (res.length > 0) LauncherState.activate(sel);
                event.accepted = true;
            }
        }
    }

    // The name being changed (F2 in file search), drawn in its row by LauncherView like the query is. Enter keeps it,
    // Esc leaves it; the arrows and Tab do nothing while it is open.
    TextInput {
        id: renameInput
        anchors.top: input.top
        anchors.left: input.left
        width: input.width
        height: 24
        color: "transparent"
        selectionColor: "transparent"
        selectedTextColor: "transparent"
        font.family: Theme.fontFamily
        font.pixelSize: 13
        onTextChanged: { LauncherState.renameText = text; if (activeFocus) LauncherState.deleteFailed = null; }
        onCursorPositionChanged: LauncherState.renameCursor = cursorPosition
        onSelectionStartChanged: LauncherState.renameSelStart = selectionStart
        onSelectionEndChanged:   LauncherState.renameSelEnd = selectionEnd
        Connections {
            target: LauncherState
            function onRenameBegan(name, stemEnd) {
                if (!root.hereAndOpen) return;
                renameInput.text = name;
                renameInput.select(0, stemEnd);
                renameInput.forceActiveFocus();
            }
            function onRenamingChanged() { if (!LauncherState.renaming) Qt.callLater(root._refocus); }
        }
        Keys.onPressed: (event) => {
            var k = event.key;
            if (k === Qt.Key_Escape) LauncherState.fileRenameCancel();
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (!event.isAutoRepeat) LauncherState.fileRenameCommit(); }
            else if (k !== Qt.Key_Up && k !== Qt.Key_Down && k !== Qt.Key_Tab && k !== Qt.Key_Backtab && k !== Qt.Key_PageUp && k !== Qt.Key_PageDown) return;
            event.accepted = true;
        }
    }

    // The note editor's field. As wide and in the same type as the one drawn in the island, so lines wrap the same.
    TextEdit {
        id: noteInput
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: Theme.islandPanelPadYTop
        width: NoteState.textWidth
        height: 24
        color: "transparent"
        selectionColor: "transparent"
        selectedTextColor: "transparent"
        cursorDelegate: Item {}
        font.family: Theme.fontFamily
        font.pixelSize: 13
        textFormat: TextEdit.PlainText
        wrapMode: TextEdit.Wrap
        readOnly: NoteState.saving || NoteState.saved || NoteState.page !== "edit" || NoteState.field !== 0

        function grab() {
            var at = NoteState.cursor;
            if (text !== NoteState.draft) text = NoteState.draft;
            cursorPosition = Math.min(at, length);
            forceActiveFocus();
            NoteState.cursor = cursorPosition; NoteState.selStart = selectionStart; NoteState.selEnd = selectionEnd;
        }
        onTextChanged: if (activeFocus && text !== NoteState.draft) NoteState.draft = text
        onCursorPositionChanged: if (activeFocus) { NoteState.cursor = cursorPosition; LauncherState.appDeleteCancel(); }
        onSelectionStartChanged: if (activeFocus) NoteState.selStart = selectionStart
        onSelectionEndChanged:   if (activeFocus) NoteState.selEnd = selectionEnd
        Connections {
            target: NoteState
            function onDraftChanged() { if (noteInput.text !== NoteState.draft) noteInput.text = NoteState.draft; }
        }

        // The note panel's keys, page by page (NoteState). Pins: Up / Down, Left / Right or Tab move through the plus, the
        // search icon and the notes, Enter starts a note, searches for one to pin or opens the picked one in Obsidian, Ctrl+P unpins, Delete asks to trash, Esc closes,
        // Backspace goes back to the search. Typing: Enter saves, Shift+Enter is a new line, Tab / Shift+Tab pick
        // where it goes, Cancel and save, Enter on where it goes (or Ctrl+O) opens the file search to pick a place, Esc
        // returns to the pins and keeps the draft.
        Keys.onPressed: (event) => {
            var ctrl  = (event.modifiers & Qt.ControlModifier) !== 0;
            var shift = (event.modifiers & Qt.ShiftModifier)   !== 0;
            var alt   = (event.modifiers & Qt.AltModifier)     !== 0;
            var plain = !ctrl && !shift && !alt;
            var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
            var tab   = event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab;
            var back  = event.key === Qt.Key_Backtab || shift;
            var page  = NoteState.page;
            var picked = page === "list" && NoteState.head === 0;              // a note's row is picked
            var sel   = picked ? LauncherState.displayResults[LauncherState.selectedIndex] : undefined;

            if (LauncherState.deleteArmed && (enter || event.key === Qt.Key_Escape || event.key === Qt.Key_Delete)) {
                if (enter && plain) { if (!event.isAutoRepeat) LauncherState.appDeleteCommit(sel); }
                else if (event.key !== Qt.Key_Delete) LauncherState.appDeleteCancel();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_P && ctrl && !shift && !alt) {
                if (!event.isAutoRepeat && sel) LauncherState.notePinToggle(sel);
                event.accepted = true;
                return;
            }

            if (page === "list") {
                if (event.key === Qt.Key_Escape) LauncherState.hide();
                else if (enter) { if (!event.isAutoRepeat) { if (sel) LauncherState.activate(sel); else if (NoteState.head === 2) LauncherState.noteFindOpen(); else LauncherState.noteNew(); } }
                else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) && plain) { if (NoteState.head > 0) NoteState.head = event.key === Qt.Key_Right ? 2 : 1; }
                else if (tab) LauncherState.noteListMove(back ? -1 : 1, true);
                else if ((event.key === Qt.Key_Down || event.key === Qt.Key_Up) && plain) LauncherState.noteListMove(event.key === Qt.Key_Down ? 1 : -1, false);
                else if (event.key === Qt.Key_Delete && plain) { if (!event.isAutoRepeat && sel) LauncherState.appDeleteArm(sel); }
                else if (event.key === Qt.Key_Backspace) LauncherState.leaveMode();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_O && ctrl && !shift && !alt) { if (!event.isAutoRepeat) LauncherState.noteHop(); event.accepted = true; }     // choose a place
            else if (event.key === Qt.Key_Escape) { LauncherState.noteList(); event.accepted = true; }
            else if (tab) { NoteState.field = (NoteState.field + (back ? 3 : 1)) % 4; event.accepted = true; }
            else if (enter) {
                if (NoteState.field === 0 && shift) {
                    if (!readOnly) {
                        if (selectionStart !== selectionEnd) remove(selectionStart, selectionEnd);
                        insert(cursorPosition, "\n");
                    }
                }
                else if (!event.isAutoRepeat) {
                    if (NoteState.field === 1) LauncherState.noteHop();
                    else if (NoteState.field === 2) LauncherState.noteCancel();
                    else LauncherState.noteSave();
                }
                event.accepted = true;
            }
            else if (NoteState.field !== 0) {       // on a button: the arrows move along them, typing goes back to the text
                if (event.key === Qt.Key_Left) NoteState.field = Math.max(1, NoteState.field - 1);
                else if (event.key === Qt.Key_Right) NoteState.field = Math.min(3, NoteState.field + 1);
                else if (event.key === Qt.Key_Down && NoteState.field === 1) LauncherState.noteHop();
                else if (event.key === Qt.Key_Up) NoteState.field = 0;
                else if (!ctrl && !alt && (event.key === Qt.Key_Backspace || (event.text.length > 0 && event.text >= " "))) { NoteState.field = 0; return; }
                event.accepted = true;
            }
            else if (event.key === Qt.Key_Backspace && length === 0) { LauncherState.noteList(); event.accepted = true; }
        }
    }
    }
}
