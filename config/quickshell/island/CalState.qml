pragma Singleton

import Quickshell

// Month-calendar drill-down inside the island's "weather" panel — the weather
// panel morphs taller into a month grid (island/AgendaView.qml). Opened by
// tapping the date carousel (DayStrip) in the weather panel; closed by
// click-away / Esc (one step back to the weather panel) or by the mode
// leaving "weather".
Singleton {
    id: root

    property bool open: false
    // the calendar panel is a carousel of two pages in one fixed-size panel: 0 the calendar, 1 the task list
    property int page: 0
    function show(p) { page = p; open = true; }
    // a tapped calendar day: its events and tasks, in place of the calendar (Esc, Left or the Back button return to it)
    property string dayKey: ""           // "YYYY-MM-DD", or "" when no day is open
    property bool dayTasks: false        // the day view's list: false the events, true the tasks
    function openDay(key) { page = 0; dayTasks = false; dayKey = key; open = true; }
    onPageChanged: dayKey = ""

    // months from the current month; 0 = this month. Reset on close.
    property int monthOffset: 0
    onOpenChanged: if (!open) { monthOffset = 0; dayKey = ""; gridFocus = false; searchOpen = false; searchPick = false; }

    // event search (island/CalSearch.qml), on the calendar page. Opening a result shows its day; Esc there returns to
    // the results
    property bool searchOpen: false
    property bool searchPick: false      // the search button picked with Tab
    // Tab / Shift+Tab on the calendar page: today's events, the search button, the month grid
    function tabFocus(d) {
        const at = ((gridFocus ? 2 : searchPick ? 1 : 0) + d + 3) % 3;
        searchPick = at === 1;
        if ((at === 2) !== gridFocus) gridToggle();
    }
    function toAgenda() { searchPick = false; gridFocus = false; }                    // the , key
    function toGrid()   { searchPick = false; if (!gridFocus) gridToggle(); }       // the . key
    function openSearch() { searchPick = false; gridFocus = false; searchOpen = true; }

    // Keyboard focus on the calendar page: the agenda (Up / Down step through events) or, after . or Tab, the month grid (W A S D move
    // like on the grid itself, Enter opens that date's day view, , Tab or Esc goes back to the agenda)
    property bool gridFocus: false
    property var gridCursor: new Date()
    function _mid(d) { const x = new Date(d); x.setHours(0, 0, 0, 0); return x; }
    function _syncMonth() {
        const t = new Date();
        monthOffset = (gridCursor.getFullYear() - t.getFullYear()) * 12 + gridCursor.getMonth() - t.getMonth();
    }
    function gridToggle() {
        if (gridFocus) { gridFocus = false; return; }
        const t = _mid(new Date());
        const first = new Date(t.getFullYear(), t.getMonth() + monthOffset, 1);
        gridCursor = monthOffset === 0 ? t : first;               // today in the current month, else the first of the shown month
        gridFocus = true;
    }
    function gridMove(days) { const d = _mid(gridCursor); d.setDate(d.getDate() + days); gridCursor = d; _syncMonth(); }
    function gridMonth(n) {
        const d = _mid(gridCursor), day = d.getDate();
        const m = new Date(d.getFullYear(), d.getMonth() + n, 1);
        m.setDate(Math.min(day, new Date(m.getFullYear(), m.getMonth() + 1, 0).getDate()));
        gridCursor = m; _syncMonth();
    }
    function gridEnter() { const d = gridCursor; openDay(d.getFullYear() + "-" + (d.getMonth() < 9 ? "0" : "") + (d.getMonth() + 1) + "-" + (d.getDate() < 10 ? "0" : "") + d.getDate()); }
    onDayKeyChanged: if (dayKey !== "") gridFocus = false

    function close() { open = false; }
}
