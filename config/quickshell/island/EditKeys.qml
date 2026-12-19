pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "editkeys.js" as EK

// Typing shortcuts for the shell's text fields (the add / edit task name, the task search, the subtask-of search, the add-event name). A field is
// a string property plus a bool "select all" property on a singleton, and optionally an int cursor property named like the text one plus
// "Cur" (addText / addTextCur). edit() applies a key event to them and says whether it used it:
//   typing, Backspace, Delete  type / remove at the cursor (they replace a select-all selection)
//   Ctrl+A                     select all (a tint behind the text); Ctrl+C / Ctrl+X copy / cut it (wl-copy); Ctrl+V paste (wl-paste)
//   Ctrl+Backspace, Ctrl+W, Alt+Backspace   delete the word before the cursor;   Ctrl+U   clear
//   Left, Right, Home, End, Ctrl+Left, Ctrl+Right   move the cursor (letter, start / end, word); only on a field that has a cursor
// A field without a cursor keeps it at the end of the text, so those keys do nothing there.
Singleton {
    id: root

    property var _obj: null
    property string _tp: ""
    property string _sp: ""
    function _cur(obj, tp) { return obj[tp + "Cur"]; }
    function _set(obj, tp, sp, r) {
        if (_cur(obj, tp) !== undefined) obj[tp + "Cur"] = r.cur;
        obj[tp] = r.text; obj[sp] = r.all;
    }
    function _run(obj, tp, sp, action, arg) { _set(obj, tp, sp, EK.apply(obj[tp], obj[sp], action, arg, _cur(obj, tp))); }

    Process {
        id: pasteProc
        command: ["wl-paste", "-n"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._obj) return;
                root._run(root._obj, root._tp, root._sp, "insert", text);
            }
        }
    }

    function edit(obj, tp, sp, ev) {
        const k = ev.key, m = ev.modifiers;
        const ctrl = (m & Qt.ControlModifier) !== 0, alt = (m & Qt.AltModifier) !== 0, meta = (m & Qt.MetaModifier) !== 0;
        const t = obj[tp], all = obj[sp];
        const hasCur = _cur(obj, tp) !== undefined;
        if (ctrl && !alt && !meta) {
            if (k === Qt.Key_A) { _run(obj, tp, sp, "selectAll"); return true; }
            if (k === Qt.Key_C || k === Qt.Key_X) {
                if (all && t !== "") Quickshell.execDetached(["wl-copy", t]);
                if (k === Qt.Key_X && all) _run(obj, tp, sp, "clear");
                return true;
            }
            if (k === Qt.Key_V) { _obj = obj; _tp = tp; _sp = sp; if (!pasteProc.running) pasteProc.running = true; return true; }
            if (k === Qt.Key_Backspace || k === Qt.Key_W) { _run(obj, tp, sp, "delWord"); return true; }
            if (k === Qt.Key_U) { _run(obj, tp, sp, "clear"); return true; }
            if (hasCur && k === Qt.Key_Left) { _run(obj, tp, sp, "wordLeft"); return true; }
            if (hasCur && k === Qt.Key_Right) { _run(obj, tp, sp, "wordRight"); return true; }
            return true;          // any other Ctrl shortcut is swallowed, never typed
        }
        if (alt && k === Qt.Key_Backspace) { _run(obj, tp, sp, "delWord"); return true; }
        if (hasCur && !alt && !meta) {
            if (k === Qt.Key_Left) { _run(obj, tp, sp, "left"); return true; }
            if (k === Qt.Key_Right) { _run(obj, tp, sp, "right"); return true; }
            if (k === Qt.Key_Home) { _run(obj, tp, sp, "home"); return true; }
            if (k === Qt.Key_End) { _run(obj, tp, sp, "end"); return true; }
            if (k === Qt.Key_Delete) { _run(obj, tp, sp, "delete"); return true; }
        }
        if (k === Qt.Key_Backspace) { _run(obj, tp, sp, "backspace"); return true; }
        const s = ev.text;
        if (!alt && !meta && s.length > 0 && s.charCodeAt(0) >= 32 && s.charCodeAt(0) !== 127) { _run(obj, tp, sp, "insert", s); return true; }
        return false;
    }
}
