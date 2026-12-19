import QtQuick
import "root:/theme"

// One piece of the note being written, as LauncherView draws it (the title, and the text under it): `from`..`to` of the
// draft, with its share of the selection. Read only; the editor with the keyboard is in LauncherInputCapture.qml.
TextEdit {
    property string whole: ""
    property int from: 0
    property int to: whole.length
    property int pickStart: 0          // the selection, in the whole draft
    property int pickEnd: 0
    readOnly: true
    activeFocusOnPress: false
    persistentSelection: true
    cursorVisible: false
    cursorDelegate: Item {}
    wrapMode: TextEdit.Wrap
    textFormat: TextEdit.PlainText
    text: whole.slice(from, to)
    color: Theme.fg0
    selectionColor: Qt.rgba(1, 1, 1, 0.28)
    selectedTextColor: color
    font.family: Theme.fontFamily
    function syncSel() {
        const s = Math.max(0, pickStart - from), e = Math.min(length, pickEnd - from);
        if (e > s) select(s, e);
        else deselect();
    }
    onTextChanged: Qt.callLater(syncSel)
    onPickStartChanged: Qt.callLater(syncSel)
    onPickEndChanged: Qt.callLater(syncSel)
}
