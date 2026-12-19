pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/theme"

// Google Tasks for the island — the calendar's day badges and the Super+Shift+T
// task list ("tasks" mode, island/TasksView.qml). Toggled with
// `qs ipc call tasks toggle`.
//
// Data comes from config/gcontrol/gcontrol.py (one account, `account` below):
// read on shell start, whenever the panel or calendar opens, and every 5 min.
// Completing a task is optimistic — the row updates at once and the write goes
// out in the background; a failed write puts the task back and notifies.
//
// Geometry mirrors NotifCenterState: the panel wraps the rows it shows
// (1..maxRows), under a picker row, and the bottom row sits concentric with
// the bottom-left corner.
Singleton {
    id: root

    readonly property string account:  "school"
    readonly property string python:   "__HOME__/.config/gcontrol/venv/bin/python"
    readonly property string gcontrol: "__HOME__/.config/gcontrol/gcontrol.py"

    // The task list is page 1 of the calendar panel (island/CalState.qml): `open` is true while that page shows.
    readonly property bool open: CalState.open && CalState.page === 1
    function show()   { CalState.show(1); }
    function toggle() { if (open) CalState.close(); else CalState.show(1); }
    function close()  { if (open) CalState.close(); }

    // ── panel state ───────────────────────────────────────────────────────
    property string view: "all"          // "all" | a list name
    property string dayFilter: ""        // "YYYY-MM-DD": that day's tasks, every list (calendar tap)
    property bool   showCompleted: false // completed in the last 14 days instead of open tasks
    property string sortKey: "due"       // "order" (Google's own) | "due" | "title"
    property bool   sortAsc: true
    property bool   overdueOnly: false
    property bool   menuOpen: false      // the view drop-down (All tasks, each list; the name button)
    property bool   filterOpen: false    // the sort / filter drop-down (the funnel button)
    property bool   doneOpen: false      // the open / completed drop-down (the check button)
    onMenuOpenChanged:   if (menuOpen) { filterOpen = false; doneOpen = false; _dropToCurrent(); }
    onFilterOpenChanged: if (filterOpen) { menuOpen = false; doneOpen = false; _dropToCurrent(); }
    onDoneOpenChanged:   if (doneOpen) { menuOpen = false; filterOpen = false; _dropToCurrent(); }

    // ── the two drop-down menus (rows in the look of the media player's output list) ─────────────
    // Picking a row does it and closes the menu; Up / Down move the cursor and Enter picks (shell.qml); Esc closes.
    readonly property bool dropOpen: filterOpen || doneOpen || menuOpen || addListOpen || addParentOpen
    property int dropCursor: 0
    function _items() { return menuOpen ? pickViews.map(function (v) { return { id: v, label: viewLabel(v), cur: isCurrent(v), arrow: "" }; }) : filterOpen ? [
            { id: "order",   label: "My order",     cur: sortKey === "order", arrow: sortKey === "order" ? (sortAsc ? "\u2191" : "\u2193") : "" },
            { id: "due",     label: "Due date",     cur: sortKey === "due",   arrow: sortKey === "due"   ? (sortAsc ? "\u2191" : "\u2193") : "" },
            { id: "title",   label: "A\u2013Z",     cur: sortKey === "title", arrow: sortKey === "title" ? (sortAsc ? "\u2191" : "\u2193") : "" },
            { id: "overdue", label: "Overdue only", cur: overdueOnly, arrow: "" }
        ] : doneOpen ? [
            { id: "open",      label: "Open tasks",        cur: !showCompleted, arrow: "" },
            { id: "completed", label: "Completed, 2 weeks", cur: showCompleted,  arrow: "" }
        ] : addListOpen ? lists.map(function (l) { return { id: l, label: l, cur: l === addList, arrow: "" }; })
        : addParentOpen ? _parentItems() : []; }
    // the subtask-of picker: None first, then every open top-level task matching the search (its list at the right)
    function _parentItems() {
        const q = addSearch.trim().toLowerCase();
        const out = [{ id: "", label: "None", cur: addParentId === "", arrow: "" }];
        for (const t of tasks)
            if (!t.done && t.parent === "" && t.id !== editId && (editId === "" || t.listId === editListId) && (q === "" || t.title.toLowerCase().indexOf(q) >= 0))
                out.push({ id: t.id, label: t.title, cur: t.id === addParentId, arrow: t.list });
        return out;
    }
    readonly property var dropItems: _items()
    function _dropToCurrent() {
        const it = _items();       // not dropItems: that binding may not have updated yet when the open flag's handler runs
        dropCursor = 0;
        for (let i = 0; i < it.length; i++) if (it[i].cur) { dropCursor = i; break; }
    }
    function dropMove(d) { const n = dropItems.length; if (n > 0) dropCursor = (dropCursor + d + n) % n; }
    function dropPick(i) {
        const it = dropItems[i === undefined ? dropCursor : i];
        if (!it) return;
        if (addListOpen) {
            addList = it.id;
            const p = tasks.find((x) => x.id === addParentId);
            if (p && p.list !== it.id) addParentId = "";          // a subtask lives in its parent's list
        }
        else if (addParentOpen) {
            addParentId = it.id;
            const p = tasks.find((x) => x.id === it.id);
            if (p) addList = p.list;
        }
        else if (menuOpen) setView(it.id);
        else if (filterOpen) {
            if (it.id === "overdue") overdueOnly = !overdueOnly; else pickSort(it.id);
        } else {
            showCompleted = it.id === "completed";
        }
        menuOpen = false; filterOpen = false; doneOpen = false; addListOpen = false; addParentOpen = false;
    }

    // Tab / Shift+Tab pick one of the three header controls (1 the view name, 2 completed, 3 filter); Enter opens or closes its
    // menu. With a menu open, Tab moves along to the next control's menu.
    property int headSel: 0              // 1 the view name, 2 add, 3 search, 4 completed, 5 filter (left to right)
    function _closeMenus() { menuOpen = false; filterOpen = false; doneOpen = false; addOpen = false; searchOpen = false; }
    function _openHead() { if (headSel === 1) menuOpen = true; else if (headSel === 2) addOpen = true; else if (headSel === 3) searchOpen = true; else if (headSel === 4) doneOpen = true; else if (headSel === 5) filterOpen = true; }
    function headTab(d) {
        selTid = ""; delArmed = false;            // the header or a row is picked, never both: Enter must mean one thing
        headSel = headSel === 0 ? (d > 0 ? 1 : 5) : ((headSel - 1 + d + 5) % 5) + 1;
        if (dropOpen || addOpen || searchOpen) { _closeMenus(); _openHead(); }
    }
    function headEnter() {
        if (headSel === 0) return;
        const was = headSel === 1 ? menuOpen : headSel === 2 ? addOpen : headSel === 3 ? searchOpen : headSel === 4 ? doneOpen : filterOpen;
        _closeMenus();
        if (!was) _openHead();
    }

    // ── adding a task: the plus button opens a small form (typed through shell.qml's key handler) ──
    // The first line is inline: the name as typed, then the list in a token and "subtask of" with its token. Fields (Tab / Shift+Tab move
    // between them): 0 name, 1 list (Enter opens a drop-down of the lists), 2 subtask of (Enter opens a drop-down of every open task with
    // a search bar; None is the default), 3 due date (Enter opens a calendar), 4 repeat (none, daily, weekly). Enter saves from the name;
    // Esc cancels. The list defaults to the list being viewed; from All tasks, to the list a task was last added to. A subtask goes into
    // its parent's list. Saved through gcontrol's `add` (a real write to Google Tasks); the lists reload when it is done.
    // Repeat: Google Tasks has no repeat setting in its API, so the rule is kept as a `[repeat: daily]` / `[repeat: weekly]` line in the
    // task's notes (visible in Google Tasks), and completing such a task here creates the next one (a repeating task needs a due date: today
    // if none is set). Completing it in Google's own app does not create the next one.
    property bool addOpen: false
    property int addField: 0
    property string addText: ""          // the name
    property int addTextCur: 0           // the cursor in it (an index into the text)
    property bool addTextSel: false      // select all (Ctrl+A) is on for it
    onAddTextChanged: if (addText === "") addTextSel = false
    property string addList: ""          // the list it goes into
    property string addParentId: ""      // "" not a subtask, else the parent task's id
    property int addDateOff: -1          // -1 no due date, else days from today
    property int addRepeat: 0            // 0 none, 1 daily, 2 weekly
    property bool addListOpen: false     // the list drop-down
    property bool addParentOpen: false   // the subtask-of drop-down (with a search bar)
    property string addSearch: ""
    property bool addSearchSel: false
    onAddListOpenChanged: if (addListOpen) { menuOpen = false; filterOpen = false; doneOpen = false; addParentOpen = false; _dropToCurrent(); }
    onAddParentOpenChanged: if (addParentOpen) { menuOpen = false; filterOpen = false; doneOpen = false; addListOpen = false; addSearch = ""; _dropToCurrent(); }
    onAddSearchChanged: { dropCursor = 0; if (addSearch === "") addSearchSel = false; }
    property string lastList: ""         // the list a task was last added to, kept across restarts
    Process {
        id: lastListRead
        command: ["sh", "-c", "cat \"$HOME/.local/state/hyprshell/task-list\" 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: root.lastList = text.trim() }
    }
    onAddOpenChanged: {
        pickingDate = false; addListOpen = false; addParentOpen = false;
        if (!addOpen) editId = "";
        if (addOpen) {
            menuOpen = false; filterOpen = false; doneOpen = false;
            addField = 0; addText = ""; addTextCur = 0; addTextSel = false; addDateOff = -1; addRepeat = 0; addParentId = ""; editId = "";
            if (view !== "all" && lists.indexOf(view) >= 0) addList = view;
            else if (lastList !== "" && lists.indexOf(lastList) >= 0) addList = lastList;
            else addList = lists.length > 0 ? lists[0] : "";
        }
    }
    readonly property string addParentText: { const p = tasks.find((x) => x.id === addParentId); return p ? p.title : "None"; }
    readonly property string addDateText: {
        if (addDateOff === -2) return editDue === "" ? "" : dateOf(editDue).toLocaleDateString(Qt.locale(), "ddd, MMM d");      // a past date kept as it is
        if (addDateOff < 0) return "";
        if (addDateOff === 0) return "Today";
        if (addDateOff === 1) return "Tomorrow";
        const d = new Date(); d.setDate(d.getDate() + addDateOff);
        return d.toLocaleDateString(Qt.locale(), "ddd, MMM d");
    }
    readonly property string addRepeatText: addRepeat === 1 ? "Daily" : addRepeat === 2 ? "Weekly" : ""
    // the middle line of the form: the due date and the repeat so far
    readonly property string addSummary: {
        const p = [];
        if (editId !== "") p.push("Editing");
        if (addDateOff >= 0 || addDateOff === -2) p.push("Due " + addDateText);
        else if (addRepeat > 0) p.push("Due Today");
        if (addRepeat > 0) p.push("Repeats " + addRepeatText.toLowerCase());
        return p.join("  \u00b7  ");
    }
    function addCycle(d, step) {
        if (addField === 3) addDateOff = addDateOff === -2 ? (d > 0 ? 0 : -1) : Math.max(-1, Math.min(365, addDateOff + d * (step || 1)));
        else if (addField === 4) addRepeat = (addRepeat + d + 3) % 3;
    }

    // ── the due-date calendar (island/DatePicker.qml): the panel turns into a month grid; the cursor day is what Enter picks ──
    property bool pickingDate: false
    property var pickCursor: new Date()
    function _midnight(d) { const x = new Date(d); x.setHours(0, 0, 0, 0); return x; }
    function pickOpen() {
        const d = _midnight(new Date());
        if (addDateOff >= 0) d.setDate(d.getDate() + addDateOff);
        pickCursor = d; pickingDate = true;
    }
    function pickMove(days) {
        const d = new Date(pickCursor); d.setDate(d.getDate() + days);
        const t = _midnight(new Date());
        pickCursor = d < t ? t : d;
    }
    function pickMonthStep(n) {
        const day = pickCursor.getDate();
        const d = new Date(pickCursor.getFullYear(), pickCursor.getMonth() + n, 1);
        d.setDate(Math.min(day, new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()));
        const t = _midnight(new Date());
        pickCursor = d < t ? t : d;
    }
    function pickSelect(date) {
        const off = Math.round((_midnight(date) - _midnight(new Date())) / 86400000);
        if (off < 0) return;
        addDateOff = off; pickingDate = false;
    }
    function pickCommit() { pickSelect(pickCursor); }
    function pickClear() { addDateOff = -1; pickingDate = false; }

    // ── editing a task: Enter on a selected task opens the add form filled in with it (name, due date, repeat, subtask of). The
    // list is fixed: Google Tasks cannot move a task to another list. Enter saves, Esc cancels. Google Tasks keeps no time of day, only
    // a date, so there is no time to set
    property string editId: ""           // non-empty: the form edits this task instead of adding one
    property string editDue: ""          // its date when it was opened, kept while it is in the past (addDateOff -2)
    property string editListId: ""
    readonly property bool editLocksParent: editId !== "" && tasks.some((c) => c.parent === editId)      // a task with subtasks cannot become one
    function addFieldShown(f) { return f === 1 ? editId === "" : f === 2 ? !editLocksParent : true; }
    function addTab(dir) {
        let f = addField;
        for (let i = 0; i < 7; i++) { f = (f + dir + 7) % 7; if (addFieldShown(f)) break; }
        addField = f;
    }
    function rowEdit() {
        const t = tasks.find((x) => x.id === selTid);
        if (!t || t.done) return;
        editOpen(t.id);
    }
    function editOpen(id) {
        const t = tasks.find((x) => x.id === id);
        if (!t) return;
        addOpen = true;                                   // the handler clears the form, then it is filled in
        addText = t.title; addTextCur = t.title.length; addTextSel = false;
        addList = t.list; editListId = t.listId;
        addParentId = t.parent;
        addRepeat = t.repeat === "daily" ? 1 : t.repeat === "weekly" ? 2 : 0;
        const today = _midnight(new Date());
        const off = t.due === "" ? -1 : Math.round((dateOf(t.due) - today) / 86400000);
        addDateOff = off >= 0 ? off : t.due === "" ? -1 : -2;
        editDue = t.due;
        editId = id;
    }
    function _editCommit(title) {
        const id = editId, t = tasks.find((x) => x.id === id);
        if (!t) { addOpen = false; return; }
        let off = addDateOff;
        if (addRepeat > 0 && off === -1) off = 0;            // a repeating task needs a due date to count from
        let dueKey = "";
        if (off === -2) dueKey = editDue;
        else if (off >= 0) { const d = new Date(); d.setDate(d.getDate() + off); dueKey = keyOf(d); }
        const repeat = addRepeat === 1 ? "daily" : addRepeat === 2 ? "weekly" : "";
        const parent = editLocksParent ? t.parent : addParentId;
        addOpen = false;
        if (title === t.title && dueKey === t.due && repeat === t.repeat && parent === t.parent) return;      // nothing changed: nothing to write
        tasks = tasks.map((x) => x.id === id ? Object.assign({}, x, { title: title, due: dueKey, repeat: repeat, parent: parent }) : x);      // on screen at once
        _writeSeq++;
        _writes++;
        editComp.createObject(root, { taskTitle: title, command: [python, gcontrol, "update", account, t.listId, id, title,
                                                                   dueKey === "" ? "" : dueKey + "T00:00:00.000Z", repeat, parent], running: true });
    }
    function _editDone(title, text) {
        let ok = false;
        try { ok = JSON.parse(text).ok === true; } catch (e) { ok = false; }
        _writes--;
        if (!ok) Quickshell.execDetached(["notify-send", "-a", "Tasks", "Couldn't save task", title]);
        if (_writes === 0) refresh();
    }
    Component {
        id: editComp
        Process {
            id: ep
            property string taskTitle
            stdout: StdioCollector {
                onStreamFinished: { root._editDone(ep.taskTitle, text); ep.destroy(); }
            }
        }
    }

    function _listIdFor(name) { const t = tasks.find((x) => x.list === name); return t ? t.listId : ""; }
    function addCommit() {
        const title = addText.trim();
        if (title === "") return;
        if (editId !== "") { _editCommit(title); return; }
        const lid = _listIdFor(addList);
        let off = addDateOff;
        if (addRepeat > 0 && off < 0) off = 0;               // a repeating task needs a due date to count from
        let due = "";
        if (off >= 0) { const d = new Date(); d.setDate(d.getDate() + off); due = keyOf(d) + "T00:00:00.000Z"; }
        const parent = addParentId;
        const notes = addRepeat === 1 ? "[repeat: daily]" : addRepeat === 2 ? "[repeat: weekly]" : "";
        addOpen = false;
        if (lid === "") { Quickshell.execDetached(["notify-send", "-a", "Tasks", "Couldn't add task", "No list to put it in"]); return; }
        lastList = addList;
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$HOME/.local/state/hyprshell\" && printf %s \"$1\" > \"$HOME/.local/state/hyprshell/task-list\"", "sh", addList]);
        _writes++;
        addComp.createObject(root, { taskTitle: title, command: [python, gcontrol, "add", account, lid, title, due, notes, parent], running: true });
    }
    function _addDone(title, text) {
        let ok = false;
        try { ok = JSON.parse(text).ok === true; } catch (e) { ok = false; }
        _writes--;
        if (!ok) Quickshell.execDetached(["notify-send", "-a", "Tasks", "Couldn't add task", title]);
        else _writeSeq++;
        if (_writes === 0) refresh();
    }
    Component {
        id: addComp
        Process {
            id: ap
            property string taskTitle
            stdout: StdioCollector {
                onStreamFinished: { root._addDone(ap.taskTitle, text); ap.destroy(); }
            }
        }
    }
    // rows the panel wraps: the drop-down's rows while one is open, else the task rows
    readonly property int shownRows: dropOpen ? Math.min(maxRows, dropItems.length + (addParentOpen ? 1 : 0)) : addOpen ? (addSummary !== "" ? 3 : 2) : rowCount
    // the add form leaves a little more air above its icon row than between its other rows
    readonly property int formExtra: addOpen && !dropOpen ? 8 : 0
    property var expanded: ({})          // parent id -> subtasks shown

    // refreshed on open so a long-running shell doesn't group against a stale day
    property string today: keyOf(new Date())
    onOpenChanged: {
        if (open) { today = keyOf(new Date()); refresh(); }
        else { menuOpen = false; filterOpen = false; doneOpen = false; headSel = 0; addOpen = false; searchOpen = false; selTid = ""; delArmed = false; dayFilter = ""; showCompleted = false; }
    }

    // calendar day tap — that day's tasks
    function openDay(key) {
        dayFilter = key; showCompleted = false; menuOpen = false; filterOpen = false; doneOpen = false;
        CalState.show(1);
    }

    readonly property var lists: {
        const seen = [];
        for (const t of root.tasks) if (!seen.includes(t.list)) seen.push(t.list);
        return seen;
    }
    readonly property var views: ["all"].concat(lists)
    // a tapped calendar day sits first in the picker, as the current view
    readonly property var pickViews: dayFilter === "" ? views : ["day"].concat(views)
    function viewLabel(v) {
        if (v === "all") return "All tasks";
        if (v === "day") return dateOf(dayFilter).toLocaleDateString(Qt.locale(), "ddd, MMM d");
        return v;
    }
    function isCurrent(v) { return dayFilter === "" ? v === view : v === "day"; }
    function setView(v) {
        menuOpen = false;
        if (v === "day") return;
        dayFilter = ""; view = v;
    }
    function cycle(d) {
        const n = pickViews.length;
        let i = 0;
        for (; i < n; i++) if (isCurrent(pickViews[i])) break;
        setView(pickViews[(i + d + n) % n]);
    }
    function toggleExpand(id) {
        expanded = Object.assign({}, expanded, { [id]: !expanded[id] });
    }
    function pickSort(k) {
        if (sortKey === k) sortAsc = !sortAsc;
        else { sortKey = k; sortAsc = true; }
    }

    // ── data ──────────────────────────────────────────────────────────────
    // task: { id, listId, list, title, due: "YYYY-MM-DD" | "", done, completed: ms, parent, position }
    property var  tasks: []
    property bool loaded: false
    property bool loadError: false

    function keyOf(d) {
        const p = (n) => (n < 10 ? "0" : "") + n;
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
    }
    function dateOf(key) {
        const a = key.split("-");
        return new Date(parseInt(a[0]), parseInt(a[1]) - 1, parseInt(a[2]));
    }

    Process {
        id: fetch
        command: [root.python, root.gcontrol, "tasks", root.account]
        stdout: StdioCollector { onStreamFinished: root._loaded(text) }
    }
    property int _writeSeq: 0            // bumps on every completion; a read that started before one is stale
    property int _seqAtFetch: 0
    function refresh() {
        if (fetch.running || _writes > 0) return;
        _seqAtFetch = _writeSeq;
        fetch.running = true;
    }
    function _loaded(text) {
        // a write is in flight, or finished since this read started — its result is newer: drop this one
        if (_writes > 0 || _seqAtFetch !== _writeSeq) { if (_writes === 0) Qt.callLater(refresh); return; }
        let arr;
        try { arr = JSON.parse(text); } catch (e) { arr = null; }
        GoogleAuth.report(arr);
        if (!Array.isArray(arr)) { loadError = true; return; }
        loadError = false; loaded = true;
        tasks = arr.map((t) => ({
            id: t.id, listId: t.listId, list: t.list,
            title: t.title || "(untitled)",
            due: (t.due || "").slice(0, 10),             // API gives midnight UTC — the date part is the day
            done: t.status === "completed",
            completed: t.completed ? new Date(t.completed).getTime() : 0,
            parent: t.parent || "", position: t.position || "",
            notes: t.notes || "",
            repeat: (/\[repeat:\s*(daily|weekly)\]/i.exec(t.notes || "") || ["", ""])[1].toLowerCase()      // the rule stored in the notes by the add form
        }));
    }
    Component.onCompleted: { refresh(); lastListRead.running = true; }
    Timer { interval: 300000; running: true; repeat: true; onTriggered: root.refresh() }
    Connections {
        target: CalState
        function onOpenChanged() { if (CalState.open) root.refresh(); }
    }

    // ── completing ────────────────────────────────────────────────────────
    property int _writes: 0
    property var lingering: ({})         // id -> ms: just-completed rows kept in the list while they animate out
    readonly property int lingerMs: 750

    Timer {
        id: lingerTimer
        interval: 150; repeat: true
        onTriggered: {
            const now = Date.now(), keep = {};
            let any = false, expired = false;
            for (const k in root.lingering) {
                if (now - root.lingering[k] < root.lingerMs) { keep[k] = root.lingering[k]; any = true; }
                else expired = true;
            }
            if (expired) root.lingering = keep;
            if (!any) stop();
        }
    }

    // the completion animation on screen only, for testing: nothing is written to Google, and the undo (or the next
    // reload) brings the task back
    function previewDone(id) {
        lingering = Object.assign({}, lingering, { [id]: Date.now() });
        lingerTimer.start();
        _setDone(id, true);
    }
    function previewUndo(id) { const k = Object.assign({}, lingering); delete k[id]; lingering = k; _setDone(id, false); }

    function _setDone(id, done) {
        tasks = tasks.map((t) => t.id !== id ? t
            : Object.assign({}, t, { done: done, completed: done ? Date.now() : 0 }));
    }

    // completing a task completes its open subtasks with it
    function complete(id) {
        const t = tasks.find((x) => x.id === id);
        if (!t || t.done) return;
        for (const c of tasks.filter((x) => x.parent === id && !x.done)) _completeOne(c.id);
        _completeOne(id);
    }
    function _completeOne(id) {
        const t = tasks.find((x) => x.id === id);
        if (!t || t.done) return;
        // flag the row to stay BEFORE marking it done: the other way round the list dropped it for an instant and made it
        // again already struck through, so the strike never drew
        lingering = Object.assign({}, lingering, { [id]: Date.now() });
        lingerTimer.start();
        _setDone(id, true);
        _writeSeq++;
        _writes++;
        writeComp.createObject(root, {
            taskId: id, taskTitle: t.title,
            command: [python, gcontrol, "setstatus", account, t.listId, id, "completed"],
            running: true
        });
        if (t.repeat !== "" && t.due !== "") _spawnNext(t);
    }
    // ── searching the tasks: the search icon turns the top row into a search bar; the typed text filters every open task by title ──
    property bool searchOpen: false
    property string searchText: ""
    property bool searchTextSel: false
    onSearchTextChanged: if (searchText === "") searchTextSel = false
    onSearchOpenChanged: { if (searchOpen) { menuOpen = false; filterOpen = false; doneOpen = false; addOpen = false; selTid = ""; delArmed = false; } else searchText = ""; }

    // ── deleting a task (a real, permanent delete in Google Tasks, with its subtasks) ──
    // Up / Down (shell.qml) move a selection through the rows, Backspace or Delete arms the selected one (its row shows a tick and a cross,
    // as the notification panel and the app launcher do), Enter or the tick deletes it, Esc or the cross cancels.
    property string selTid: ""
    property bool delArmed: false
    readonly property var selectable: rows.filter((r) => !r.header)
    onRowsChanged: {
        if (selTid === "" || rows.some((r) => r.tid === selTid)) return;
        selTid = _nextSel !== "" && rows.some((r) => r.tid === _nextSel) ? _nextSel : "";
        _nextSel = ""; delArmed = false;
    }
    function rowMove(d) {
        const a = selectable;
        if (a.length === 0) return;
        delArmed = false; headSel = 0;
        let i = a.findIndex((r) => r.tid === selTid);
        i = i < 0 ? (d > 0 ? 0 : a.length - 1) : Math.max(0, Math.min(a.length - 1, i + d));
        selTid = a[i].tid;
    }
    // Enter on the selected row. The selection moves on only once the finished row has left, so a second quick Enter lands
    // on the task just completed (nothing happens) and never on the next one
    property string _nextSel: ""
    function rowEnter() {
        const t = tasks.find((x) => x.id === selTid);
        if (!t || t.done) return;
        const gone = [t.id].concat(tasks.filter((c) => c.parent === t.id).map((c) => c.id));
        const a = selectable, i = a.findIndex((r) => r.tid === t.id);
        const after = a.slice(i + 1).find((r) => gone.indexOf(r.tid) < 0) || a.slice(0, i).reverse().find((r) => gone.indexOf(r.tid) < 0);
        _nextSel = after ? after.tid : "";
        complete(t.id);
    }
    // Shift+Enter: show the selected task's subtasks and step into them; on a subtask (or an open parent) close them again
    function rowShiftEnter() {
        const t = tasks.find((x) => x.id === selTid);
        if (!t) return;
        const parentRow = t.parent !== "" && selectable.some((r) => r.tid === t.parent) ? t.parent : "";
        if (parentRow !== "" && expanded[parentRow]) { selTid = parentRow; toggleExpand(parentRow); return; }
        const row = selectable.find((r) => r.tid === t.id);
        if (!row || row.kids === 0) return;
        delArmed = false;
        const opening = !expanded[t.id];
        toggleExpand(t.id);
        if (opening) { const first = selectable.find((r) => r.child && tasks.some((c) => c.id === r.tid && c.parent === t.id)); if (first) selTid = first.tid; }
    }
    function delArm() { if (selTid !== "") delArmed = true; }
    function delCancel() { delArmed = false; }
    function delCommit() {
        const t = tasks.find((x) => x.id === selTid);
        delArmed = false;
        if (!t) { selTid = ""; return; }
        const a = selectable;
        const i = a.findIndex((r) => r.tid === t.id);
        const next = a[i + 1] || a[i - 1];
        selTid = next ? next.tid : "";
        tasks = tasks.filter((x) => x.id !== t.id && x.parent !== t.id);       // gone at once; a failed write brings it back on the reload
        _writeSeq++;
        _writes++;
        delComp.createObject(root, { taskTitle: t.title, command: [python, gcontrol, "delete", account, t.listId, t.id], running: true });
    }
    function _delDone(title, text) {
        let ok = false;
        try { ok = JSON.parse(text).ok === true; } catch (e) { ok = false; }
        _writes--;
        if (!ok) Quickshell.execDetached(["notify-send", "-a", "Tasks", "Couldn't delete task", title]);
        if (_writes === 0) refresh();
    }
    Component {
        id: delComp
        Process {
            id: dp
            property string taskTitle
            stdout: StdioCollector {
                onStreamFinished: { root._delDone(dp.taskTitle, text); dp.destroy(); }
            }
        }
    }

    // a repeating task was completed: create the next one, due one day / one week after (never in the past), same list, notes and parent
    function _spawnNext(t) {
        const step = t.repeat === "daily" ? 1 : 7;
        const d = dateOf(t.due);
        const today = dateOf(keyOf(new Date()));
        do { d.setDate(d.getDate() + step); } while (d < today);
        _writes++;
        addComp.createObject(root, {
            taskTitle: t.title,
            command: [python, gcontrol, "add", account, t.listId, t.title, keyOf(d) + "T00:00:00.000Z", t.notes, t.parent],
            running: true
        });
    }
    function _writeDone(id, title, text) {
        let ok = false;
        try { ok = JSON.parse(text).ok === true; } catch (e) { ok = false; }
        _writes--;
        if (!ok) {
            _setDone(id, false);
            Quickshell.execDetached(["notify-send", "-a", "Tasks", "Couldn't complete task", title]);
        }
        if (_writes === 0) refresh();
    }
    Component {
        id: writeComp
        Process {
            id: p
            property string taskId
            property string taskTitle
            stdout: StdioCollector {
                onStreamFinished: { root._writeDone(p.taskId, p.taskTitle, text); p.destroy(); }
            }
        }
    }

    // ── per-day lookups (calendar badges) ─────────────────────────────────
    // due-key -> [task, ...]; undated tasks are not on any calendar day
    readonly property var byDay: {
        const m = {};
        for (const t of root.tasks)
            if (t.due !== "") (m[t.due] = m[t.due] || []).push(t);
        return m;
    }
    function forDay(key) { return root.byDay[key] || []; }
    function total(key)  { return forDay(key).length; }
    function remaining(key) {
        let n = 0;
        for (const t of forDay(key)) if (!t.done) n++;
        return n;
    }

    // ── task-list panel ───────────────────────────────────────────────────
    readonly property int resizeMs: 300
    readonly property int maxRows:  7
    readonly property int rowH:     22
    readonly property int rowGap:   3
    readonly property int padTop:    Theme.islandPanelRadius - rowH / 2
    readonly property int padBottom: padTop - 3
    readonly property int headH:     rowH + 8        // the picker row, above the rows

    readonly property var rows: _buildRows()
    readonly property int rowCount: rows.length

    function rowsFor(n) { return Math.min(maxRows, Math.max(1, n)); }
    function viewportH(n) { var r = rowsFor(n); return r * rowH + (r - 1) * rowGap; }
    function heightFor(n) { return padTop + headH + viewportH(n) + padBottom; }

    readonly property string emptyText:
        searchOpen && searchText.trim() !== "" ? "No matching tasks"
        : !loaded ? (loadError ? "Couldn't reach Google Tasks" : "Loading…")
        : dayFilter !== "" ? "No tasks on this day"
        : showCompleted ? "Nothing completed in the last 2 weeks"
        : "No open tasks"

    function _daysFromToday(key) {
        return Math.round((dateOf(key) - dateOf(root.today)) / 86400000);
    }
    // text + urgency for a due date: overdue | soon (today/tomorrow) | week | later | none
    function dueInfo(due) {
        if (due === "") return { text: "No date", state: "none" };
        const d = _daysFromToday(due);
        if (d < 0) return { state: "overdue",
            text: d === -1 ? "Yesterday" : d > -14 ? (-d) + "d ago" : Math.floor(-d / 7) + "w ago" };
        if (d === 0) return { text: "Today", state: "soon" };
        if (d === 1) return { text: "Tomorrow", state: "soon" };
        if (d <= 7)  return { text: dateOf(due).toLocaleDateString(Qt.locale(), "ddd"), state: "week" };
        return { text: dateOf(due).toLocaleDateString(Qt.locale(), "MMM d"), state: "later" };
    }
    function _dayLabel(key) {
        const d = _daysFromToday(key);
        if (d === 0) return "Today";
        if (d === -1) return "Yesterday";
        return dateOf(key).toLocaleDateString(Qt.locale(), "ddd, MMM d");
    }

    // every field is a primitive — TasksView mirrors these into a ListModel
    function _row(t, opts) {
        const info = dueInfo(t.due);
        return {
            rkey: t.id, header: false, title: t.title, tid: t.id,
            tag: opts.tag ? t.list : "",
            dueText: opts.noDue ? "" : info.text, dueState: info.state,
            done: t.done, leaving: !!lingering[t.id],
            child: !!opts.child, kids: opts.kids || 0, expanded: !!opts.expanded,
            rep: t.repeat !== ""
        };
    }
    function _header(text) {
        return { rkey: "h:" + text, header: true, title: text, tid: "", tag: "", dueText: "",
                 dueState: "none", done: false, leaving: false, child: false, kids: 0, expanded: false, rep: false };
    }

    function _buildRows() {
        const all = root.view === "all";
        const out = [];
        const listIdx = (t) => root.lists.indexOf(t.list);
        const byPos = (a, b) => a.position < b.position ? -1 : a.position > b.position ? 1 : 0;

        // sort comparator for the chosen key; undated tasks always sort last
        const dir = root.sortAsc ? 1 : -1;
        const tie = (a, b) => (listIdx(a) - listIdx(b)) || byPos(a, b);
        const cmp = (a, b) => {
            if (root.sortKey === "due") {
                if (a.due !== b.due) {
                    if (a.due === "") return 1;
                    if (b.due === "") return -1;
                    return (a.due < b.due ? -1 : 1) * dir;
                }
            } else if (root.sortKey === "title") {
                const c = a.title.localeCompare(b.title);
                if (c !== 0) return c * dir;
            } else {
                const c = tie(a, b);
                if (c !== 0) return c * dir;
            }
            return tie(a, b);
        };

        // a tapped calendar day: its tasks across every list, open first
        if (root.dayFilter !== "") {
            const day = root.tasks.filter((t) => t.due === root.dayFilter);
            const open = day.filter((t) => !t.done || lingering[t.id]).sort(cmp);
            const done = day.filter((t) => t.done && !lingering[t.id]).sort(cmp);
            for (const t of open.concat(done)) out.push(_row(t, { tag: true, noDue: true }));
            return out;
        }

        // completed in the last 14 days, newest first, grouped by day
        if (root.showCompleted) {
            const cutoff = Date.now() - 14 * 86400000;
            const done = root.tasks
                .filter((t) => t.done && t.completed >= cutoff && (all || t.list === root.view))
                .sort((a, b) => b.completed - a.completed);
            let last = null;
            for (const t of done) {
                const label = _dayLabel(keyOf(new Date(t.completed)));
                if (label !== last) { out.push(_header(label)); last = label; }
                out.push(_row(t, { tag: all, noDue: true }));
            }
            return out;
        }

        // searching: every open task whose title matches, flat, with its list name
        if (searchOpen && searchText.trim() !== "") {
            const q = searchText.trim().toLowerCase();
            const hit = root.tasks.filter((t) => !t.done && t.title.toLowerCase().indexOf(q) >= 0);
            hit.sort(cmp);
            return hit.map((t) => _row(t, { tag: true }));
        }

        // open tasks — subtasks nest under their parent (collapsed until opened)
        const pool = root.tasks.filter((t) => (!t.done || lingering[t.id]) && (all || t.list === root.view));
        const ids = {};
        for (const t of pool) ids[t.id] = true;
        const kids = {};
        const top = [];
        for (const t of pool) {
            if (t.parent !== "" && ids[t.parent]) (kids[t.parent] = kids[t.parent] || []).push(t);
            else top.push(t);                          // orphans (parent done) stand alone
        }
        top.sort(cmp);
        const overdue = (t) => t.due !== "" && t.due < root.today;
        for (const t of top) {
            if (root.overdueOnly && !(overdue(t) || (kids[t.id] || []).some(overdue))) continue;
            const k = (kids[t.id] || []).sort(byPos);
            const exp = !!root.expanded[t.id];
            out.push(_row(t, { tag: all, kids: k.length, expanded: exp }));
            if (exp) for (const c of k) out.push(_row(c, { tag: all, child: true }));
        }
        return out;
    }
}
