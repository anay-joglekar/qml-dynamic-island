import QtQuick
import QtQuick.Shapes
import "root:/theme"

// The calendar panel, page 0 of the calendar and tasks carousel (CalState.open; Super+C, or a tap on the weather panel's date
// strip). Left: today's date and the agenda, the school account's Google Calendar for today (island/CalendarState.qml: the next
// four events, "+N more", a count of all-day events). Right: the month grid with the month label and the arrows (J / L page the
// months). contentW/H are read by Island.qml: the panel wraps exactly what is drawn. The insets use the same
// concentric-corner formula as the other panels.
Item {
    id: root

    readonly property color red: "#d9483f"
    readonly property var today: CalendarState.today
    readonly property var viewMonth:
        new Date(root.today.getFullYear(), root.today.getMonth() + CalState.monthOffset, 1)
    readonly property int firstDow: root.viewMonth.getDay()
    readonly property int daysInMonth:
        new Date(root.viewMonth.getFullYear(), root.viewMonth.getMonth() + 1, 0).getDate()
    readonly property int rowCount: Math.ceil((root.firstDow + root.daysInMonth) / 7)
    readonly property var gridStart: {
        var f = new Date(root.viewMonth);
        f.setDate(1 - f.getDay());
        return f;
    }
    function addDays(d, n) { var x = new Date(d); x.setDate(x.getDate() + n); return x; }
    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }
    function isoWeek(d) {
        var t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        var dn = t.getUTCDay() || 7;
        t.setUTCDate(t.getUTCDate() + 4 - dn);
        var y0 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
        return Math.ceil(((t - y0) / 86400000 + 1) / 7);
    }

    // geometry
    readonly property real cellW:      30
    readonly property real rowH:       22
    readonly property real rowSpacing: 3
    readonly property real gridW:      cellW * 7
    readonly property real agendaW:    168
    readonly property real colGap:     18
    readonly property real hInset: Theme.notchFlare + Theme.islandPanelRadius - cellW / 2
    readonly property real vInset: Theme.islandPanelRadius - rowH / 2
    readonly property real topY:   Theme.islandPanelPadYTop + 3      // a little more room under the carousel dots
    readonly property real rightX: hInset + agendaW + colGap

    readonly property real contentW: 2 * hInset + agendaW + colGap + gridW
    // the panel wraps the month grid; the agenda shows only as many cards as fit beside it (agendaFit)
    readonly property real contentH: grid.y + grid.height + vInset
    // the panel's fixed height for a 6-week month (the most the grid ever needs): Island.qml takes the taller of this and the task page
    readonly property real fullH: grid.y + rowH * 6 + rowSpacing * 5 + vInset

    // ── a round button: "+", "prev" or "next", drawn so it matches the grey discs of the design ──
    component CircBtn: Item {
        id: btn
        property string kind: "plus"
        signal clicked()
        width: 20; height: 20
        Rectangle {
            anchors.fill: parent; radius: width / 2
            color: Qt.rgba(1, 1, 1, bma.pressed ? 0.2 : (bma.containsMouse ? 0.12 : 0))
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        Shape {
            width: 22; height: 22
            scale: btn.width / 22; transformOrigin: Item.TopLeft
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(1, 1, 1, bma.containsMouse ? 1 : 0.6); strokeWidth: 1.7
                fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathSvg {
                    path: btn.kind === "plus" ? "M11 6.5 L11 15.5 M6.5 11 L15.5 11"
                        : btn.kind === "prev" ? "M12.6 6.6 L8.2 11 L12.6 15.4"
                                              : "M9.4 6.6 L13.8 11 L9.4 15.4"
                }
            }
        }
        MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    // ── left: the date and the agenda ─────────────────────────────────────────────────
    Row {
        id: dateRow
        x: root.hInset; y: root.topY
        height: 18
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.today.toLocaleDateString(Qt.locale(), "ddd").toUpperCase()
            color: Qt.rgba(1, 1, 1, 0.6)
            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.today.getDate()
            color: "#ffffff"
            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "W" + root.isoWeek(root.today)
            color: Qt.rgba(1, 1, 1, 0.45)
            font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
        }
    }

    // a click anywhere on the left side that is not on an event opens today as a day view (events and tasks of the day)
    MouseArea {
        x: root.hInset; y: root.topY
        width: root.agendaW; height: dateRow.height
        cursorShape: Qt.PointingHandCursor
        onClicked: CalState.openDay(TasksState.keyOf(new Date()))
    }

    // beside the date: how many all-day events today (assignments, holidays), a count, not cards
    Text {
        visible: CalendarState.alldayCount > 0
        x: root.hInset + root.agendaW - implicitWidth; y: root.topY + (dateRow.height - implicitHeight) / 2
        text: CalendarState.alldayCount + " all-day"
        color: Qt.rgba(1, 1, 1, 0.4)
        font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
    }

    // today's events from Google Calendar still to come, every one of them: a list as tall as the whole cards that fit beside the month
    // grid; it snaps card by card when scrolled (wheel or drag), so a card is never shown half cut off
    readonly property real agendaTop: dateRow.y + dateRow.height + 8
    readonly property real agendaAvail: grid.y + grid.height - agendaTop
    readonly property int agendaFit: Math.max(1, Math.floor((agendaAvail + 7) / 37))
    // a click on the part of the left side without a card opens today's day view too
    MouseArea {
        x: root.hInset; y: root.agendaTop
        width: root.agendaW; height: root.agendaAvail
        cursorShape: Qt.PointingHandCursor
        onClicked: CalState.openDay(TasksState.keyOf(new Date()))
    }
    ListView {
        id: agenda
        x: root.hInset; y: root.agendaTop
        width: root.agendaW
        height: Math.min(contentHeight, root.agendaFit * 37 - 7)
        clip: true
        spacing: 7
        model: CalendarState.timed
        // open scrolled to the first event that has not ended (past ones sit above, dimmed)
        function toNext() {
            const t = CalendarState.timed;
            let i = 0;
            while (i < t.length && t[i].end <= CalendarState.nowMs) i++;
            positionViewAtIndex(Math.min(i, Math.max(0, t.length - 1)), ListView.Beginning);
        }
        onCountChanged: Qt.callLater(toNext)
        Component.onCompleted: Qt.callLater(toNext)
        Connections { target: CalState; function onOpenChanged() { if (CalState.open) Qt.callLater(agenda.toNext); } }
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        Connections {
            target: CalendarState
            function onAgendaSelChanged() { if (CalendarState.agendaSel >= 0) agenda.positionViewAtIndex(CalendarState.agendaSel, ListView.Contain); }
        }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            Arrive { id: arrive; order: row.index }
            opacity: arrive.t
            transform: Translate { y: (1 - arrive.t) * 8 }
            // the card picked with Up / Down (Enter opens the day): its handle turns into a red dot, and back into a handle when not picked
            readonly property bool picked: row.index === CalendarState.agendaSel && !CalState.gridFocus
            width: ListView.view.width
            height: 30
            // a click on a card opens today's day view; events are not opened one by one
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: CalState.openDay(TasksState.keyOf(new Date())) }
            // the handle: dim once the event has ended, red while it is in progress, bright while it is still to come
            readonly property int ph: CalendarState.phase(row.modelData)
            Rectangle {
                // the handle is 3 x 20 at the left edge; picked it shrinks to a 7 px dot at the same centre (x 6.5, the card's middle)
                property real w: row.picked ? 7 : 3
                property real h: row.picked ? 7 : parent.height - 10
                x: 6.5 - w / 2; y: (parent.height - h) / 2; width: w; height: h; radius: w / 2
                color: row.picked ? root.red : row.ph < 0 ? Qt.rgba(1, 1, 1, 0.28) : row.ph === 0 ? root.red : Qt.rgba(1, 1, 1, 0.85)
                Behavior on color { ColorAnimation { duration: 160 } }
                Behavior on w { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on h { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
            Column {
                x: 14; anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                Text {
                    width: root.agendaW - 22; elide: Text.ElideRight
                    text: row.modelData.title
                    color: row.ph < 0 ? Qt.rgba(1, 1, 1, 0.5) : "#ffffff"
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                }
                Text {
                    text: CalendarState.timeRange(row.modelData)
                    color: Qt.rgba(1, 1, 1, 0.55)
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
                }
            }
        }
    }
    Text {
        visible: CalendarState.emptyText !== ""
        x: root.hInset + 14; y: root.agendaTop
        text: CalendarState.emptyText
        color: Qt.rgba(1, 1, 1, 0.4)
        font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
    }

    // ── right: month label, buttons and the grid ──────────────────────────────────────
    Item {
        id: topRow
        x: root.rightX; y: root.topY
        width: root.gridW; height: 20
        // the month at the left of the grid, the arrows at its right edge
        Text {
            id: monthLabel
            anchors.left: parent.left; anchors.leftMargin: (root.cellW - 10) / 2 - 1
            anchors.verticalCenter: parent.verticalCenter
            text: root.viewMonth.toLocaleDateString(Qt.locale(), "MMM yyyy").toUpperCase()
            color: "#ffffff"
            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: (root.cellW - 20) / 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            // search events: Tab picks it (red and a little larger, like the shell's other Tab picks), Enter opens it
            Item {
                width: 20; height: 20
                scale: CalState.searchPick ? 1.2 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
                GlyphPath {
                    anchors.centerIn: parent
                    iconH: 12; vbX: 0; vbY: -960; vbW: 960; vbH: 960
                    col: CalState.searchPick ? root.red : searchMa.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
                    Behavior on col { ColorAnimation { duration: 120 } }
                    d: Icons.search
                }
                MouseArea { id: searchMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: CalState.openSearch() }
            }
            CircBtn { kind: "prev"; onClicked: CalState.monthOffset -= 1 }
            CircBtn { kind: "next"; onClicked: CalState.monthOffset += 1 }
        }
    }

    Row {
        id: weekHead
        x: root.rightX; y: topRow.y + topRow.height + 10
        width: root.gridW; height: 12
        Repeater {
            model: ["S", "M", "T", "W", "T", "F", "S"]
            delegate: Text {
                required property string modelData
                required property int index
                width: root.cellW
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                color: Qt.rgba(1, 1, 1, 0.4)
                font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
            }
        }
    }

    Grid {
        id: grid
        x: root.rightX; y: weekHead.y + weekHead.height + 4
        width: root.gridW
        height: root.rowH * root.rowCount + root.rowSpacing * (root.rowCount - 1)
        columns: 7
        rows: root.rowCount
        rowSpacing: root.rowSpacing

        Repeater {
            model: root.rowCount * 7
            delegate: Item {
                id: cell
                required property int index
                readonly property int row: Math.floor(index / 7)
                readonly property int col: index % 7
                readonly property var day: root.addDays(root.gridStart, cell.index)
                readonly property bool curMonth: day.getMonth() === root.viewMonth.getMonth()
                readonly property bool isToday: root.sameDay(day, root.today)
                readonly property bool isCursor: CalState.gridFocus && root.sameDay(day, CalState.gridCursor)
                readonly property bool weekend: col === 0 || col === 6
                width: root.cellW; height: root.rowH

                // pop in on month change and on open: a fast diagonal wave
                property real popScale: 1
                property real popOpacity: 1
                scale: popScale
                opacity: popOpacity

                // tap a day -> its events and tasks (island/DayView.qml)
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: CalState.openDay(TasksState.keyOf(cell.day)) }

                SequentialAnimation {
                    id: popAnim
                    PauseAnimation { duration: (cell.row + cell.col) * 16 }
                    ParallelAnimation {
                        NumberAnimation { target: cell; property: "popScale"; from: 0.35; to: 1
                                           duration: 240; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                        NumberAnimation { target: cell; property: "popOpacity"; from: 0; to: 1
                                           duration: 150; easing.type: Easing.OutCubic }
                    }
                }
                Connections {
                    target: CalState
                    function onMonthOffsetChanged() { popAnim.restart() }
                    function onOpenChanged() { if (CalState.open) popAnim.restart() }
                }
                Component.onCompleted: popAnim.restart()

                Rectangle {
                    anchors.centerIn: parent
                    // today: the red disc; the keyboard cursor (after Tab): a white disc that covers the red one completely on today
                    visible: cell.isToday || cell.isCursor
                    width: 22; height: 22; radius: 11
                    color: cell.isCursor ? "#ffffff" : root.red
                    antialiasing: true
                }
                Text {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: cell.day.getDate()
                    color: cell.isCursor ? "#000000" : cell.isToday ? "#ffffff"
                         : !cell.curMonth ? Qt.rgba(1, 1, 1, cell.weekend ? 0.18 : 0.24)
                         : cell.weekend ? Qt.rgba(1, 1, 1, 0.4) : Qt.rgba(1, 1, 1, 0.8)
                    // lighter than before: regular weight and a softer white, today and the cursor a touch heavier
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: (cell.isToday || cell.isCursor) ? Font.DemiBold : Font.Normal
                }

                // Tasks on this date: a small white circle with the number still open, or with a tick once every task of the
                // day is done; nothing on a day without tasks. A black rim keeps it clear of today's disc.
                readonly property string tkey: TasksState.keyOf(cell.day)
                readonly property int taskTotal: TasksState.total(tkey)
                readonly property int taskLeft: TasksState.remaining(tkey)
                Rectangle {
                    visible: cell.taskTotal > 0
                    z: 2
                    // on the same 45 degree line from the date disc's centre (the disc is 22 px, centred in the cell), just outside its edge
                    width: 15; height: 15; radius: 7.5
                    x: parent.width / 2 + 13.5 * 0.7071 - width / 2; y: parent.height / 2 - 13.5 * 0.7071 - height / 2
                    color: Qt.rgba(1, 1, 1, 0.92)
                    border.width: 1.5; border.color: "#000000"
                    antialiasing: true
                    // the digit is centred by its ink (tight glyph bounds), not its line box, so it sits in the middle of the circle
                    Shape {                  // every task done: the tick, in the digit's place
                        visible: cell.taskLeft === 0
                        anchors.fill: parent
                        antialiasing: true
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: "#000000"; strokeWidth: 1.8; fillColor: "transparent"
                            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                            startX: 4.3; startY: 7.7
                            PathLine { x: 6.5; y: 9.9 }
                            PathLine { x: 10.8; y: 5.3 }
                        }
                    }
                    Text {
                        id: badgeDigit
                        visible: cell.taskLeft > 0
                        text: cell.taskLeft
                        color: "#000000"
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.weight: Font.Bold
                        TextMetrics { id: badgeTm; font: badgeDigit.font; text: badgeDigit.text }
                        x: parent.width / 2 - (badgeTm.tightBoundingRect.x + badgeTm.tightBoundingRect.width / 2)
                        y: parent.height / 2 - (badgeTm.tightBoundingRect.y + badgeTm.tightBoundingRect.height / 2) - badgeDigit.baselineOffset
                    }
                }
            }
        }
    }
}
