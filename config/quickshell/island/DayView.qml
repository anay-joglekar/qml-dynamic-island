import QtQuick
import QtQuick.Effects
import "root:/theme"

// The expanded day: a tapped date of the calendar (CalState.dayKey) in place of the calendar page. A button switches the one
// list between that day's events (the school calendar, timed first then all-day, Canvas items included) and its tasks (every
// task due that day, done ones dimmed); the list scrolls when longer than maxRows. Esc steps back to the calendar; contentH is what the panel wraps.
Item {
    id: root

    readonly property var dayDate: {
        const p = CalState.dayKey.split("-");
        return CalState.dayKey === "" ? new Date() : new Date(parseInt(p[0]), parseInt(p[1]) - 1, parseInt(p[2]));
    }
    readonly property real hInset: Theme.notchFlare + Theme.islandPanelRadius - 15
    readonly property real vInset: Theme.islandPanelRadius - 11
    readonly property real topY:   Theme.islandPanelPadYTop
    readonly property real rowH: 30
    readonly property real rowGap: 6
    readonly property int maxRows: 5

    readonly property var events: {
        const out = [];
        const todayKey = TasksState.keyOf(new Date(CalendarState.nowMs));
        const isToday = CalState.dayKey === todayKey;
        const now = CalendarState.nowMs;
        let placed = false;
        for (const e of CalendarState.dayEvents) {
            // the time line: a "now" row goes before the first timed event that has not started yet (today only)
            if (isToday && !placed && !e.allday && e.start > now) { out.push({ kind: "now", title: "", sub: "", done: false }); placed = true; }
            if (isToday && !placed && e.allday) { out.push({ kind: "now", title: "", sub: "", done: false }); placed = true; }
            out.push({ kind: e.allday ? "allday" : "event", title: e.title, sub: e.allday ? "All day" : CalendarState.timeRange(e), done: false,
                       start: e.start, end: e.end, key: e.key, canEdit: e.canEdit });
        }
        if (isToday && !placed && CalendarState.dayEvents.length > 0) out.push({ kind: "now", title: "", sub: "", done: false });
        return out;
    }
    readonly property var tasks: {
        const out = [];
        for (const t of TasksState.forDay(CalState.dayKey))
            out.push({ kind: "task", title: t.title, sub: t.list, done: t.done, tid: t.id });
        return out;
    }
    readonly property bool showTasks: CalState.dayTasks
    readonly property var shown: showTasks ? tasks : events
    readonly property string emptyText:
        showTasks ? (tasks.length === 0 ? "No tasks on this day" : "")
        : CalendarState.dayError ? "Couldn't reach Google Calendar"
        : !CalendarState.dayLoaded ? "Loading…"
        : events.length === 0 ? "No events on this day" : ""

    readonly property real nowH: 16          // the time-line row is slimmer than a card
    readonly property int shownRows: Math.max(1, Math.min(shown.length, maxRows))
    readonly property real listH: {
        let h = 0;
        for (let i = 0; i < shownRows; i++) h += (i < shown.length && shown[i].kind === "now" ? nowH : rowH) + (i > 0 ? rowGap : 0);
        return h;
    }
    readonly property real listTop: topY + 18 + 10
    // the add-event form replaces the events list: the name line (with the calendar token) and one row of time pills and buttons
    readonly property bool form: CalendarState.evAddOpen && !showTasks
    // while the time-range picker is open the header row changes: the date, the plus and the Events / Tasks buttons give way to the Start / End pills
    readonly property bool timeMode: CalendarState.evTimeOpen && form
    readonly property real formRow: 22
    readonly property real formH: formRow + 14 + formRow
    // while a calendar menu or the time-range picker is open it takes the form's place
    readonly property int calRows: Math.max(1, Math.min(4, CalendarState.writableCals.length))
    readonly property real calMenuH: calRows * formRow + (calRows - 1) * 6
    readonly property real contentH: listTop + (CalendarState.evTimeOpen && form ? timePicker.contentH : CalendarState.evCalOpen && form ? calMenuH : form ? formH : listH) + vInset
    readonly property real maxH: listTop + maxRows * rowH + (maxRows - 1) * rowGap + vInset

    // header: the weekday and date at the left; the Events / Tasks switch at the right
    Row {
        id: dateRow
        x: root.hInset; y: root.topY
        height: 18; spacing: 6
        opacity: root.timeMode ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.dayDate.toLocaleDateString(Qt.locale(), "ddd").toUpperCase()
            color: Qt.rgba(1, 1, 1, 0.6)
            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.dayDate.toLocaleDateString(Qt.locale(), "MMM d")
            color: "#ffffff"
            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
        }
    }
    // add an event to this day: the author's plus icon next to the date (events tab only); it glows white while the form is open
    Item {
        opacity: root.timeMode ? 0 : 1
        visible: !root.showTasks && opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        x: dateRow.x + dateRow.width + 8; y: root.topY - 2
        width: 22; height: 22
        GlyphPath {
            anchors.centerIn: parent
            iconH: 13; vbX: 179; vbY: -1742; vbW: 2040; vbH: 2040
            col: (CalendarState.evAddOpen || CalendarState.dayPlusSel || plusMa.containsMouse) ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
            scale: CalendarState.dayPlusSel ? 1.2 : 1
            Behavior on col { ColorAnimation { duration: 120 } }
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            layer.enabled: CalendarState.evAddOpen || CalendarState.dayPlusSel
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#ffffff"; shadowOpacity: 0.95; shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
            d: "M1199 298C1762 298 2219 -159 2219 -722C2219 -1285 1762 -1742 1199 -1742C636 -1742 179 -1285 179 -722C179 -159 636 298 1199 298ZM1199 128C729 128 349 -252 349 -722C349 -1192 729 -1572 1199 -1572C1669 -1572 2049 -1192 2049 -722C2049 -252 1669 128 1199 128ZM820 -640H1114V-345C1114 -295 1148 -260 1197 -260C1247 -260 1282 -294 1282 -345V-640H1577C1627 -640 1662 -673 1662 -722C1662 -772 1627 -807 1577 -807H1282V-1101C1282 -1152 1247 -1187 1197 -1187C1148 -1187 1114 -1152 1114 -1101V-807H820C769 -807 735 -772 735 -722C735 -673 769 -640 820 -640Z"
        }
        MouseArea { id: plusMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: CalendarState.evAddOpen = !CalendarState.evAddOpen }
    }
    // two separate buttons, each with its count in a circle: Events and Tasks of the day (Left / Right, or Tab, switch too)
    DayTab {
        id: tasksTab
        x: parent.width - root.hInset - width; y: root.topY - 1
        opacity: root.timeMode ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        label: "Tasks"; count: root.tasks.length; active: root.showTasks
        onClicked: CalState.dayTasks = true
    }
    DayTab {
        x: tasksTab.x - 6 - width; y: root.topY - 1
        opacity: root.timeMode ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        label: "Events"; count: root.events.length; active: !root.showTasks
        onClicked: CalState.dayTasks = false
    }

    DayList {
        x: root.hInset; y: root.listTop
        colW: parent.width - 2 * root.hInset; listH: root.listH; rowH: root.rowH; nowH: root.nowH; rowGap: root.rowGap
        model: root.shown; emptyText: root.emptyText
        opacity: root.form ? 0 : 1; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        selKey: root.showTasks ? "" : CalendarState.daySelKey
        armed: CalendarState.dayDelArmed
        onHoverSel: (k) => CalendarState.daySelKey = k
        onTrash: CalendarState.dayDelArm()
        onConfirmed: CalendarState.dayDelCommit()
        onCancelled: CalendarState.dayDelCancel()
    }

    // the Start / End pills of the time-range picker, in the header row where the Events / Tasks buttons are: both times, the active one lit
    Item {
        x: root.hInset; y: root.topY - 1
        width: parent.width - 2 * root.hInset; height: 20
        opacity: root.timeMode ? 1 : 0; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Repeater {
            model: [ { t: "Start", e: 0 }, { t: "End", e: 1 } ]
            Rectangle {
                id: tpill
                required property var modelData
                x: modelData.e === 0 ? 0 : parent.width - width
                readonly property bool on: CalendarState.evTimeEdge === modelData.e
                height: 20; radius: 10
                width: tpl.implicitWidth + 22
                color: Qt.rgba(1, 1, 1, on ? 0.24 : (tpma.containsMouse ? 0.14 : 0.08))
                Behavior on color { ColorAnimation { duration: 100 } }
                Text {
                    id: tpl
                    anchors.centerIn: parent
                    text: tpill.modelData.t + "  " + CalendarState.minText(tpill.modelData.e === 0 ? CalendarState.evStart : CalendarState.evEnd)
                    color: tpill.on ? "#ffffff" : Qt.rgba(1, 1, 1, 0.65)
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                }
                MouseArea { id: tpma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: CalendarState.evTimeEdge = tpill.modelData.e }
            }
        }
    }

    // ── the calendar menu: the media player's output-list rows, a drop-down of the writable calendars ──
    Item {
        x: root.hInset; y: root.listTop
        width: parent.width - 2 * root.hInset; height: root.calMenuH
        opacity: root.form && CalendarState.evCalOpen ? 1 : 0; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        readonly property int first: Math.max(0, Math.min(CalendarState.evCalCursor - Math.floor(root.calRows / 2), CalendarState.writableCals.length - root.calRows))
        Column {
            width: parent.width; spacing: 6
            Repeater {
                model: root.calRows
                Rectangle {
                    id: crow
                    required property int index
                    readonly property int ci: parent.parent.first + index
                    readonly property var cal: CalendarState.writableCals[ci]
                    readonly property bool sel: ci === CalendarState.evCalCursor
                    visible: !!cal
                    width: parent.width; height: root.formRow; radius: 9
                    color: sel ? Qt.rgba(1, 1, 1, 0.14) : (cma.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors { left: parent.left; leftMargin: 12; right: cdot.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: crow.cal ? crow.cal.title : ""
                        color: crow.sel ? "#ffffff" : Qt.rgba(1, 1, 1, 0.75)
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: crow.sel ? Font.DemiBold : Font.Medium
                    }
                    Rectangle {
                        id: cdot
                        visible: crow.ci === CalendarState.evCalIdx
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 6; height: 6; radius: 3; color: "#ffffff"
                    }
                    MouseArea {
                        id: cma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: CalendarState.evCalCursor = crow.ci
                        onClicked: { CalendarState.evCalCursor = crow.ci; CalendarState.evCalPick(); }
                    }
                }
            }
        }
    }
    // ── the time-range picker (island/TimeRange.qml) ──
    TimeRange {
        id: timePicker
        x: root.hInset; y: root.listTop
        width: parent.width - 2 * root.hInset; height: contentH
        opacity: root.form && CalendarState.evTimeOpen ? 1 : 0; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    }

    // ── the add-event form: line one is inline (the name as typed, then the calendar token); line two the start and end time pills, an
    // all-day pill, Cancel and the author's add icon. Tab moves between name, calendar, start, end, all day; Left / Right change the picked one ──
    Item {
        id: evForm
        x: root.hInset; y: root.listTop
        width: parent.width - 2 * root.hInset; height: root.formH
        opacity: root.form && !CalendarState.evCalOpen && !CalendarState.evTimeOpen ? 1 : 0; visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Item {
            id: evNameRow
            width: parent.width; height: root.formRow
            readonly property bool focusedName: CalendarState.evField === 0
            Rectangle {      // Ctrl+A: the selected text is tinted
                visible: CalendarState.evTextSel && CalendarState.evText !== ""
                x: evNameT.x - 2; width: Math.min(evNameT.contentWidth, evNameT.width) + 4; height: 17; y: (parent.height - height) / 2 - 1; radius: 3
                color: Qt.rgba(1, 1, 1, 0.28)
            }
            Text {
                id: evNameT
                x: 4 + (CalendarState.evText === "" ? 8 : 0); anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -1
                width: Math.max(40, Math.min(implicitWidth, evNameRow.width - evCalTok.width - 30))
                elide: Text.ElideLeft
                text: CalendarState.evText !== "" ? CalendarState.evText : "New event"
                color: CalendarState.evText !== "" ? "#ffffff" : Qt.rgba(1, 1, 1, 0.38)
                font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium
            }
            Rectangle {
                visible: evNameRow.focusedName
                x: CalendarState.evText !== "" ? evNameT.x + Math.min(evNameT.contentWidth, evNameT.width) + 1.5 : 4
                width: 1.5; height: 17; y: (parent.height - height) / 2 - 1; radius: 1; color: "#ffffff"
                SequentialAnimation on opacity { id: evBlink; running: evNameRow.focusedName && root.form; loops: Animation.Infinite
                    PropertyAction { value: 1 } PauseAnimation { duration: 530 } PropertyAction { value: 0 } PauseAnimation { duration: 470 } }
                Connections { target: CalendarState; function onEvTextChanged() { if (evNameRow.focusedName) evBlink.restart(); } }
            }
            AddToken {
                id: evCalTok
                x: evNameT.x + evNameT.width + 14; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -1
                text: CalendarState.evCalName; focused: CalendarState.evField === 1
                onTapped: { CalendarState.evField = 1; CalendarState.evCalOpen = true; }
            }
            MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.IBeamCursor; onClicked: CalendarState.evField = 0 }
        }
        Row {
            y: root.formRow + 14
            spacing: 8
            // the time: the author's calendar-and-clock icon (it opens the time-range picker) with the chosen range beside it
            AddIcon {
                vbX: 255; vbY: -1641; vbW: 2422; vbH: 2029; iconH: 14
                d: "M569 200H1610C1581 150 1559 96 1545 39H554C465 39 416 -8 416 -101V-1044C416 -1136 465 -1184 554 -1184H1948C2037 -1184 2087 -1136 2087 -1044V-760C2116 -763 2142 -765 2169 -765C2195 -765 2222 -763 2248 -760V-1331C2248 -1537 2144 -1641 1935 -1641H569C360 -1641 255 -1538 255 -1331V-110C255 97 360 200 569 200ZM1056 -825H1115C1150 -825 1162 -835 1162 -870V-929C1162 -964 1150 -975 1115 -975H1056C1021 -975 1009 -964 1009 -929V-870C1009 -835 1021 -825 1056 -825ZM1389 -825H1447C1482 -825 1494 -835 1494 -870V-929C1494 -964 1482 -975 1447 -975H1389C1353 -975 1342 -964 1342 -929V-870C1342 -835 1353 -825 1389 -825ZM1721 -825H1780C1815 -825 1826 -835 1826 -870V-929C1826 -964 1815 -975 1780 -975H1721C1686 -975 1674 -964 1674 -929V-870C1674 -835 1686 -825 1721 -825ZM724 -498H783C818 -498 829 -508 829 -543V-602C829 -637 818 -647 783 -647H724C689 -647 677 -637 677 -602V-543C677 -508 689 -498 724 -498ZM1056 -498H1115C1150 -498 1162 -508 1162 -543V-602C1162 -637 1150 -647 1115 -647H1056C1021 -647 1009 -637 1009 -602V-543C1009 -508 1021 -498 1056 -498ZM1389 -498H1447C1482 -498 1494 -508 1494 -543V-602C1494 -637 1482 -647 1447 -647H1389C1353 -647 1342 -637 1342 -602V-543C1342 -508 1353 -498 1389 -498ZM2169 388C2444 388 2677 158 2677 -120C2677 -399 2447 -628 2169 -628C1890 -628 1661 -398 1661 -120C1661 160 1890 388 2169 388ZM1932 -42C1897 -42 1869 -70 1869 -104C1869 -137 1898 -165 1932 -165H2112V-416C2112 -449 2140 -476 2174 -476C2208 -476 2236 -449 2236 -416V-104C2236 -69 2209 -42 2174 -42ZM724 -170H783C818 -170 829 -181 829 -216V-275C829 -310 818 -320 783 -320H724C689 -320 677 -310 677 -275V-216C677 -181 689 -170 724 -170ZM1056 -170H1115C1150 -170 1162 -181 1162 -216V-275C1162 -310 1150 -320 1115 -320H1056C1021 -320 1009 -310 1009 -275V-216C1009 -181 1021 -170 1056 -170ZM1389 -170H1447C1482 -170 1494 -181 1494 -216V-275C1494 -310 1482 -320 1447 -320H1389C1353 -320 1342 -310 1342 -275V-216C1342 -181 1353 -170 1389 -170Z"
                set: !CalendarState.evAllday; focused: CalendarState.evField === 2
                onTapped: { CalendarState.evField = 2; CalendarState.evTimeOpen = true; }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: CalendarState.evTimeText
                color: CalendarState.evAllday ? Qt.rgba(1, 1, 1, 0.4) : Qt.rgba(1, 1, 1, 0.75)
                font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
            }
            AddToken {
                text: CalendarState.evAllday ? "All day  \u2713" : "All day"; focused: CalendarState.evField === 3
                onTapped: { CalendarState.evField = 3; CalendarState.evCycle(1); }
            }
        }
        Row {
            y: root.formRow + 14
            anchors.right: parent.right
            spacing: 6
            Rectangle {
                width: evCancelT.implicitWidth + 24; height: root.formRow; radius: root.formRow / 2
                color: CalendarState.evField === 4 ? Qt.rgba(0.85, 0.28, 0.25, 0.4) : Qt.rgba(1, 1, 1, evCma.containsMouse ? 0.16 : 0.08)      // red: picked with Tab
                Behavior on color { ColorAnimation { duration: 120 } }
                Text { id: evCancelT; anchors.centerIn: parent; text: "Cancel"; color: CalendarState.evField === 4 ? "#ffffff" : Qt.rgba(1, 1, 1, 0.7); font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                MouseArea { id: evCma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: CalendarState.evAddOpen = false }
            }
            Item {
                id: evAddBtn
                readonly property bool ready: CalendarState.evText.trim() !== ""
                property bool flash: false
                width: root.formRow; height: root.formRow
                readonly property bool picked: CalendarState.evField === 5
                scale: evSma.pressed ? 0.78 : picked ? 1.25 : 1
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                Timer { id: evFlashT; interval: 170; onTriggered: { evAddBtn.flash = false; CalendarState.evCommit(); } }
                GlyphPath {
                    anchors.centerIn: parent
                    iconH: 16; vbX: 179; vbY: -1742; vbW: 2417; vbH: 2051
                    col: evAddBtn.flash ? "#ffffff" : evAddBtn.picked ? "#d9483f" : (evAddBtn.ready && evSma.containsMouse) ? "#ffffff" : evAddBtn.ready ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(1, 1, 1, 0.3)
                    opacity: evAddBtn.picked && !evAddBtn.ready ? 0.55 : 1         // picked but nothing to create yet
                    Behavior on col { ColorAnimation { duration: 90 } }
                    layer.enabled: evAddBtn.flash
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#ffffff"; shadowOpacity: 1; shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                    d: "M1199 298C1339 298 1474 269 1597 215C1559 171 1529 122 1505 70C1411 107 1307 128 1199 128C727 128 350 -250 350 -722C350 -1194 726 -1572 1198 -1572C1629 -1572 1982 -1254 2039 -839C2088 -846 2161 -842 2212 -831C2156 -1339 1718 -1742 1198 -1742C640 -1742 179 -1280 179 -722C179 -165 641 298 1199 298ZM1089 -247C1122 -247 1150 -263 1169 -294L1627 -1013C1638 -1033 1651 -1055 1651 -1077C1651 -1122 1611 -1151 1569 -1151C1543 -1151 1518 -1135 1500 -1106L1085 -440L887 -695C864 -727 841 -735 814 -735C770 -735 737 -700 737 -656C737 -634 745 -613 760 -594L1003 -294C1029 -261 1055 -247 1089 -247ZM2088 309C2364 309 2596 79 2596 -199C2596 -478 2367 -707 2088 -707C1810 -707 1580 -477 1580 -199C1580 81 1810 309 2088 309ZM2088 119C2051 119 2027 95 2027 58V-138H1831C1795 -138 1770 -162 1770 -199C1770 -236 1795 -260 1831 -260H2027V-456C2027 -492 2051 -517 2088 -517C2125 -517 2149 -492 2149 -456V-260H2345C2381 -260 2406 -236 2406 -199C2406 -162 2381 -138 2345 -138H2149V58C2149 95 2125 119 2088 119Z"
                }
                MouseArea {
                    id: evSma; anchors.fill: parent; hoverEnabled: true; cursorShape: evAddBtn.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (evAddBtn.ready && !evFlashT.running) { evAddBtn.flash = true; evFlashT.start(); }
                }
            }
        }
    }
}
