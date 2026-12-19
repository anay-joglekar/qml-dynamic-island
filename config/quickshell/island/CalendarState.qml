pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Today's events from Google Calendar for the agenda (island/AgendaView.qml), through gcontrol like TasksState does for the
// tasks: `gcontrol.py calendar school <from> <to>` for today, read at start, every 5 minutes and whenever the calendar panel
// opens. School account only. Timed events that have not ended are listed soonest first (`shown`: as many as fit beside the
// month grid, `maxShown`; `moreCount` the rest); all-day events (assignments, holidays) are only counted (`alldayCount`). Duplicates (the same title, start and
// calendar) are merged. In memory only.
// gcontrol answers an empty list when a single calendar call fails, so a failed sync can show as "nothing today"; only a
// broken answer (not JSON) sets `loadError`.
Singleton {
    id: root

    readonly property string account:  "school"
    readonly property string python:   "__HOME__/.config/gcontrol/venv/bin/python"
    readonly property string gcontrol: "__HOME__/.config/gcontrol/gcontrol.py"
    // Calendars that carry assignments rather than events (Canvas): they are tasks, so they are left out of the agenda and
    // of the all-day count (the task list is for those)
    readonly property var taskLikeCalendars: /canvas/i
    property int maxShown: 4             // how many cards fit beside the month grid: set by AgendaView

    property var timed: []               // [{ title, start: ms, end: ms, cal }] for today, soonest first
    property int alldayCount: 0
    property bool loaded: false
    property bool loadError: false
    property real arrivedAt: 0           // when new data last came in: rows made right then animate in (island/Arrive.qml)

    // the clock the list expires against: an event drops off the list when it ends
    property real nowMs: Date.now()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.nowMs = Date.now() }
    // the date: a number that changes only at midnight (within 30 s), and today's midnight built from it. Views that show
    // "today" follow this; one that fixed the day when it was created kept showing the day the shell started
    readonly property int todayStamp: { const d = new Date(nowMs); return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate(); }
    readonly property var today: { void todayStamp; const d = new Date(); d.setHours(0, 0, 0, 0); return d; }
    onTodayStampChanged: refresh()          // the agenda moves on to the new day's events

    // where an event is relative to now: -1 it has ended, 0 it is in progress, 1 it is still to come
    function phase(e) { return e.end <= nowMs ? -1 : e.start <= nowMs ? 0 : 1; }
    readonly property var upcoming: timed.filter(function (e) { return e.end > root.nowMs; })
    readonly property var shown: upcoming.slice(0, maxShown)
    readonly property int moreCount: Math.max(0, upcoming.length - maxShown)
    readonly property string emptyText:
        !loaded ? (loadError ? "Couldn't reach Google Calendar" : "Loading…")
        : timed.length === 0 ? "No events today"
        : ""

    Process {
        id: fetch
        stdout: StdioCollector { onStreamFinished: root._loaded(text) }
    }
    property real _dayStart: 0
    function refresh() {
        if (fetch.running) return;
        const d0 = new Date(); d0.setHours(0, 0, 0, 0);
        const d1 = new Date(d0); d1.setDate(d1.getDate() + 1);
        _dayStart = d0.getTime();
        fetch.command = [root.python, root.gcontrol, "calendar", root.account, d0.toISOString(), d1.toISOString()];
        fetch.running = true;
    }
    function _key(d) {
        const p = (n) => (n < 10 ? "0" : "") + n;
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
    }
    function _loaded(text) {
        let arr;
        try { arr = JSON.parse(text); } catch (e) { arr = null; }
        GoogleAuth.report(arr);
        if (!Array.isArray(arr)) { loadError = true; return; }
        loadError = false; loaded = true;
        const today = _key(new Date(_dayStart));
        const dayEnd = _dayStart + 86400000;
        const seen = {};
        const timedOut = [];
        let allday = 0;
        for (const e of arr) {
            if (taskLikeCalendars.test(e.calName || "")) continue;
            const id = (e.summary || "") + "|" + e.start + "|" + (e.calName || "");
            if (seen[id]) continue;
            seen[id] = true;
            if (e.allday) {
                // an all-day event covers its start date up to, not including, its end date; the query also returns
                // ones that begin tomorrow, so check the day here
                const s = String(e.start).slice(0, 10), en = String(e.end || e.start).slice(0, 10);
                if (s <= today && today < en) allday++;
            } else {
                const s = new Date(e.start).getTime(), en = new Date(e.end || e.start).getTime();
                if (s < dayEnd && en > _dayStart) timedOut.push({ title: e.summary || "(no title)", start: s, end: en, cal: e.calName || "", loc: e.location || "", desc: e.description || "", allday: false });
            }
        }
        timedOut.sort(function (a, b) { return a.start - b.start; });
        // the same events again (a reload each time the panel opens) leave the list alone: nothing to animate or rebuild
        if (JSON.stringify(timedOut) !== JSON.stringify(timed)) { arrivedAt = Date.now(); timed = timedOut; }
        alldayCount = allday;
    }
    Component.onCompleted: refresh()
    Timer { interval: 300000; running: true; repeat: true; onTriggered: root.refresh() }
    Connections {
        target: CalState
        function onOpenChanged() { if (CalState.open) root.refresh(); else root.agendaSel = -1; }
    }

    // ── one tapped day (island/DayView.qml): every event of that day, timed ones first then all-day, Canvas items too ──
    property var dayEvents: []           // [{ title, start, end, allday, cal }]
    property bool dayLoaded: false
    property bool dayError: false
    property string _dayReq: ""          // the day wanted now
    property string _dayFetching: ""     // the day the running fetch is for
    Process {
        id: dayFetch
        stdout: StdioCollector { onStreamFinished: root._dayDone(text) }
    }
    function loadDay(key) {
        _dayReq = key; dayLoaded = false; dayError = false; dayEvents = [];
        if (!dayFetch.running) _runDay();
    }
    function _runDay() {
        const p = _dayReq.split("-");
        const d0 = new Date(parseInt(p[0]), parseInt(p[1]) - 1, parseInt(p[2]));
        const d1 = new Date(d0); d1.setDate(d1.getDate() + 1);
        _dayFetching = _dayReq;
        dayFetch.command = [root.python, root.gcontrol, "calendar", root.account, d0.toISOString(), d1.toISOString()];
        dayFetch.running = true;
    }
    function _dayDone(text) {
        if (_dayFetching !== _dayReq) { _runDay(); return; }      // another day was tapped meanwhile
        let arr;
        try { arr = JSON.parse(text); } catch (e) { arr = null; }
        GoogleAuth.report(arr);
        if (!Array.isArray(arr)) { dayError = true; return; }
        const key = _dayFetching;
        const p = key.split("-");
        const d0 = new Date(parseInt(p[0]), parseInt(p[1]) - 1, parseInt(p[2])).getTime(), d1 = d0 + 86400000;
        const seen = {}, timedOut = [], alldayOut = [];
        for (const e of arr) {
            const id = (e.summary || "") + "|" + e.start + "|" + (e.calName || "");
            if (seen[id]) continue;
            seen[id] = true;
            if (e.allday) {
                const s = String(e.start).slice(0, 10), en = String(e.end || e.start).slice(0, 10);
                if (s <= key && key < en) alldayOut.push({ title: e.summary || "(no title)", start: 0, end: 0, allday: true, cal: e.calName || "", loc: e.location || "", desc: e.description || "", day: key,
                                  key: (e.calId || "") + "|" + (e.id || ""), eid: e.id || "", calId: e.calId || "", canEdit: !!e.canEdit });
            } else {
                const s = new Date(e.start).getTime(), en = new Date(e.end || e.start).getTime();
                if (s < d1 && en > d0) timedOut.push({ title: e.summary || "(no title)", start: s, end: en, allday: false, cal: e.calName || "", loc: e.location || "", desc: e.description || "",
                                key: (e.calId || "") + "|" + (e.id || ""), eid: e.id || "", calId: e.calId || "", canEdit: !!e.canEdit });
            }
        }
        timedOut.sort(function (a, b) { return a.start - b.start; });
        arrivedAt = Date.now();
        dayEvents = timedOut.concat(alldayOut);
        dayLoaded = true;
        if (_wantSel !== "" && dayEvents.some((e) => e.key === _wantSel)) daySelKey = _wantSel;
        _wantSel = "";
    }
    Connections {
        target: CalState
        function onDayKeyChanged() {
            root.evAddOpen = false; root.evCalOpen = false; root.evTimeOpen = false; root.dayPlusSel = false; root.daySelKey = ""; root.dayDelArmed = false;
            if (CalState.dayKey !== "") root.loadDay(CalState.dayKey);
        }
    }

    // ── searching events (island/CalSearch.qml): everything from a month back to six months ahead is read when the search
    // opens, and typing filters it here. Every calendar the day view shows is searched, Canvas included
    property var searchAll: []
    property bool searchLoaded: false
    property bool searchError: false
    property string searchText: ""
    property bool searchTextSel: false
    property int searchSel: 0
    onSearchTextChanged: { searchSel = 0; if (searchText === "") searchTextSel = false; }
    Process {
        id: searchFetch
        stdout: StdioCollector { onStreamFinished: root._searchDone(text) }
    }
    Connections {
        target: CalState
        function onSearchOpenChanged() {
            if (!CalState.searchOpen) return;
            root.searchText = ""; root.searchSel = 0; root.searchError = false;
            if (searchFetch.running) return;
            const d0 = new Date(); d0.setHours(0, 0, 0, 0); d0.setDate(d0.getDate() - 31);
            const d1 = new Date(); d1.setHours(0, 0, 0, 0); d1.setDate(d1.getDate() + 184);
            searchFetch.command = [root.python, root.gcontrol, "calendar", root.account, d0.toISOString(), d1.toISOString()];
            searchFetch.running = true;
        }
    }
    function _searchDone(text) {
        let arr;
        try { arr = JSON.parse(text); } catch (e) { arr = null; }
        GoogleAuth.report(arr);
        if (!Array.isArray(arr)) { searchError = true; return; }
        const seen = {}, out = [];
        for (const e of arr) {
            const id = (e.summary || "") + "|" + e.start + "|" + (e.calName || "");
            if (seen[id]) continue;
            seen[id] = true;
            // an all-day date has no time zone: read it as local midnight, not UTC
            const day = e.allday ? String(e.start).slice(0, 10) : _key(new Date(e.start));
            const p = day.split("-");
            const s = e.allday ? new Date(+p[0], +p[1] - 1, +p[2]).getTime() : new Date(e.start).getTime();
            const en = e.allday ? s + 86400000 : new Date(e.end || e.start).getTime();
            out.push({ title: e.summary || "(no title)", start: s, end: en, allday: !!e.allday, day: day,
                       key: (e.calId || "") + "|" + (e.id || ""),
                       hay: ((e.summary || "") + " " + (e.location || "") + " " + (e.calName || "")).toLowerCase() });
        }
        if (JSON.stringify(out) !== JSON.stringify(searchAll)) { arrivedAt = Date.now(); searchAll = out; }
        searchLoaded = true; searchError = false;
    }
    // every word must match (title, place or calendar). What is still to come first, soonest first; then what has passed,
    // latest first. With nothing typed: what is coming up
    readonly property var searchResults: {
        const words = searchText.toLowerCase().split(/\s+/).filter((w) => w !== "");
        const hit = searchAll.filter((e) => words.every((w) => e.hay.indexOf(w) >= 0));
        const coming = hit.filter((e) => e.end > nowMs).sort((a, b) => a.start - b.start);
        const past = words.length === 0 ? [] : hit.filter((e) => e.end <= nowMs).sort((a, b) => b.start - a.start);
        return coming.concat(past).slice(0, 40);
    }
    onSearchResultsChanged: if (searchSel >= searchResults.length) searchSel = Math.max(0, searchResults.length - 1)
    function searchMove(d) { const n = searchResults.length; if (n > 0) searchSel = Math.max(0, Math.min(n - 1, searchSel + d)); }
    property string _wantSel: ""         // the event to pick once its day has loaded
    function searchEnter() {
        const e = searchResults[searchSel];
        if (!e) return;
        _wantSel = e.key;
        CalState.openDay(e.day);
    }

    // ── the agenda's keyboard selection (calendar page): Up / Down step through today's events, Enter opens the day ──
    property int agendaSel: -1
    function agendaMove(d) {
        const n = timed.length;
        if (n === 0) return;
        if (agendaSel < 0) {
            let i = 0;
            while (i < n && timed[i].end <= nowMs) i++;                    // the first one that has not ended
            agendaSel = d > 0 ? Math.min(i, n - 1) : n - 1;
        } else agendaSel = Math.max(0, Math.min(n - 1, agendaSel + d));
    }

    // ── the day view's events: select with Up / Down (or hover), Backspace / Delete arms the delete (a tick and a cross), Enter confirms ──
    // A delete is a real delete in Google Calendar (through gcontrol's `delevent`). Read-only calendars (Canvas, holidays) cannot be deleted.
    property string daySelKey: ""
    property bool dayDelArmed: false
    property bool dayPlusSel: false           // the add-event button is selected (the first Tab in a day); Enter opens the form
    readonly property var daySelectable: dayEvents.filter((e) => e.eid !== "")
    function dayRowMove(d) {
        const a = daySelectable;
        if (a.length === 0) return;
        dayDelArmed = false; dayPlusSel = false;
        let i = a.findIndex((e) => e.key === daySelKey);
        i = i < 0 ? (d > 0 ? 0 : a.length - 1) : Math.max(0, Math.min(a.length - 1, i + d));
        daySelKey = a[i].key;
    }
    function dayDelArm() {
        const e = dayEvents.find((x) => x.key === daySelKey);
        if (!e) return;
        if (!e.canEdit) { Quickshell.execDetached(["notify-send", "-a", "Calendar", "Can't delete this event", "It is on a read-only calendar"]); return; }
        dayDelArmed = true;
    }
    function dayDelCancel() { dayDelArmed = false; }
    function dayDelCommit() {
        const e = dayEvents.find((x) => x.key === daySelKey);
        dayDelArmed = false;
        if (!e || !e.canEdit) return;
        const a = daySelectable, i = a.findIndex((x) => x.key === e.key), next = a[i + 1] || a[i - 1];
        daySelKey = next ? next.key : "";
        dayEvents = dayEvents.filter((x) => x.key !== e.key);                   // gone at once; the reload after the write confirms
        timed = timed.filter((x) => x.key !== e.key);
        _write("delete", e.title, [python, gcontrol, "delevent", account, e.calId, e.eid]);
    }

    // ── adding an event to the day in view: the plus button of the day view opens a form ──
    // Fields (Tab): 0 name, 1 calendar (Left / Right pick it), 2 start, 3 end (Left / Right: 15 minutes), 4 all day (Left / Right toggle).
    // Enter saves, Esc cancels. A real write to Google Calendar (gcontrol's `addevent`) into one of the writable calendars of the school account.
    property bool evAddOpen: false
    property int evField: 0
    property string evText: ""
    property bool evTextSel: false
    onEvTextChanged: if (evText === "") evTextSel = false
    property int evCalIdx: 0
    property int evStart: 540                // minutes from midnight
    property int evEnd: 600
    property bool evAllday: false
    property var writableCals: []            // [{ id, title, primary }]
    Process {
        id: calsFetch
        command: [root.python, root.gcontrol, "calendars", root.account]
        stdout: StdioCollector {
            onStreamFinished: {
                let arr; try { arr = JSON.parse(text); } catch (e) { arr = null; }
                if (Array.isArray(arr)) {
                    root.writableCals = arr;
                    const p = arr.findIndex((c) => c.primary);
                    root.evCalIdx = p >= 0 ? p : 0;
                }
            }
        }
    }
    onEvAddOpenChanged: if (evAddOpen) {
        dayPlusSel = false;
        evField = 0; evText = ""; evAllday = false; evCalOpen = false; evTimeOpen = false;
        let s = 540;
        if (CalState.dayKey === TasksState.keyOf(new Date())) { const n = new Date(); s = Math.min(1380, (Math.floor((n.getHours() * 60 + n.getMinutes()) / 15) + 1) * 15); }
        evStart = s; evEnd = Math.min(1440, s + 60);
        if (writableCals.length === 0 && !calsFetch.running) calsFetch.running = true;
    }
    readonly property string evCalName: writableCals.length > 0 ? writableCals[Math.max(0, Math.min(evCalIdx, writableCals.length - 1))].title : "Calendar"
    function minText(m) { const t = m % 1440; const h = Math.floor(t / 60) % 12 || 12, mm = t % 60; return h + ":" + (mm < 10 ? "0" : "") + mm + " " + (t < 720 ? "AM" : "PM"); }
    // Left / Right on the focused field: the calendar (field 1) or all day (field 3). Enter on the calendar opens its menu, on the time icon
    // the time-range picker (below), on all day toggles it, on the name saves
    function evCycle(d) {
        if (evField === 1) { const n = writableCals.length; if (n > 0) evCalIdx = (evCalIdx + d + n) % n; }
        else if (evField === 3) evAllday = !evAllday;
    }
    // the calendar menu: a drop-down of the writable calendars (Up / Down move, Enter picks, Esc closes)
    property bool evCalOpen: false
    property int evCalCursor: 0
    onEvCalOpenChanged: if (evCalOpen) evCalCursor = Math.max(0, Math.min(evCalIdx, writableCals.length - 1))
    function evCalMove(d) { const n = writableCals.length; if (n > 0) evCalCursor = (evCalCursor + d + n) % n; }
    function evCalPick() { if (writableCals.length > 0) evCalIdx = evCalCursor; evCalOpen = false; }
    // the time-range picker: a scrolling ruler with two carets, one for the start and one for the end; the active one (evTimeEdge) is
    // moved with Left / Right (15 minutes), Up / Down (an hour) or the mouse; Tab switches carets; Enter or Esc returns to the form
    property bool evTimeOpen: false
    property int evTimeEdge: 0               // 0 start, 1 end
    onEvTimeOpenChanged: if (evTimeOpen) { evTimeEdge = 0; evAllday = false; }
    function evTimeMove(mins) {
        if (evTimeEdge === 0) { evStart = Math.max(0, Math.min(1425, evStart + mins)); if (evEnd <= evStart) evEnd = Math.min(1440, evStart + 15); }
        else evEnd = Math.max(evStart + 15, Math.min(1440, evEnd + mins));
    }
    function evTimeSet(mins) { evTimeMove(mins - (evTimeEdge === 0 ? evStart : evEnd)); }
    readonly property string evTimeText: evAllday ? "All day" : minText(evStart) + " \u2013 " + minText(evEnd)
    function evCommit() {
        const title = evText.trim();
        if (title === "") return;
        if (writableCals.length === 0) { Quickshell.execDetached(["notify-send", "-a", "Calendar", "Couldn't add event", "No calendar to put it in"]); return; }
        const cal = writableCals[Math.max(0, Math.min(evCalIdx, writableCals.length - 1))];
        const p = CalState.dayKey.split("-");
        const y = parseInt(p[0]), mo = parseInt(p[1]) - 1, dd = parseInt(p[2]);
        let s, e;
        if (evAllday) { s = CalState.dayKey; e = TasksState.keyOf(new Date(y, mo, dd + 1)); }
        else { s = new Date(y, mo, dd, 0, evStart).toISOString(); e = new Date(y, mo, dd, 0, evEnd).toISOString(); }
        evAddOpen = false;
        _write("add", title, [python, gcontrol, "addevent", account, cal.id, title, s, e, evAllday ? "1" : "0"]);
    }

    // one write at a time is fine; both add and delete use this, then the day and the agenda reload
    Component {
        id: wComp
        Process {
            id: wp
            property string what
            property string title
            stdout: StdioCollector { onStreamFinished: { root._wDone(wp.what, wp.title, text); wp.destroy(); } }
        }
    }
    function _write(what, title, cmd) { wComp.createObject(root, { what: what, title: title, command: cmd, running: true }); }
    function _wDone(what, title, text) {
        let ok = false;
        try { ok = JSON.parse(text).ok === true; } catch (e) { ok = false; }
        if (!ok) Quickshell.execDetached(["notify-send", "-a", "Calendar", what === "add" ? "Couldn't add event" : "Couldn't delete event", title]);
        if (CalState.dayKey !== "") loadDay(CalState.dayKey);
        refresh();
    }

    // "10:00 – 11:00 AM", "12:30 – 1:45 PM", "11:30 AM – 12:15 PM" (the period once when both ends share it)
    function _hm(ms) { const d = new Date(ms); const h = d.getHours() % 12 || 12, m = d.getMinutes(); return h + ":" + (m < 10 ? "0" : "") + m; }
    function _ap(ms) { return new Date(ms).getHours() < 12 ? "AM" : "PM"; }
    function timeOf(ms) { return _hm(ms) + " " + _ap(ms); }
    function timeRange(e) {
        if (e.end <= e.start) return _hm(e.start) + " " + _ap(e.start);       // a point in time (an assignment due), not a span
        if (_ap(e.start) === _ap(e.end)) return _hm(e.start) + " – " + _hm(e.end) + " " + _ap(e.end);
        return _hm(e.start) + " " + _ap(e.start) + " – " + _hm(e.end) + " " + _ap(e.end);
    }
}
