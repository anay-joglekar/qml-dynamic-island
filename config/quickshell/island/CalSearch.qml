import QtQuick
import "root:/theme"

// Event search, in place of the calendar page: a search line over the results. Typing filters, Up / Down pick a result,
// Enter opens its day with the event picked (Esc there comes back here), Esc closes. Keys are in shell.qml, the events and
// the filtering in CalendarState. A row's handle turns into a red dot when picked, as the agenda's cards do.
Item {
    id: root

    readonly property color red: "#d9483f"
    // the calendar panel's geometry (island/AgendaView.qml), so the panel keeps its width
    readonly property real hInset: Theme.notchFlare + Theme.islandPanelRadius - 15
    readonly property real vInset: Theme.islandPanelRadius - 11
    readonly property real topY: Theme.islandPanelPadYTop + 3
    readonly property real rowH: 30
    readonly property real rowGap: 7
    readonly property int maxRows: 4
    readonly property var results: CalendarState.searchResults
    readonly property int shownRows: Math.max(1, Math.min(results.length, maxRows))
    readonly property real listTop: topY + 20 + 10
    readonly property real contentH: listTop + shownRows * rowH + (shownRows - 1) * rowGap + vInset
    readonly property real maxH: listTop + maxRows * rowH + (maxRows - 1) * rowGap + vInset
    readonly property string emptyText:
        CalendarState.searchError ? "Couldn't reach Google Calendar"
        : !CalendarState.searchLoaded ? "Loading…"
        : results.length === 0 ? "No matching events" : ""

    function dayText(ms) {
        const d = new Date(ms), t = new Date(CalendarState.nowMs);
        d.setHours(0, 0, 0, 0); t.setHours(0, 0, 0, 0);
        const off = Math.round((d - t) / 86400000);
        return off === 0 ? "Today" : off === 1 ? "Tomorrow" : off === -1 ? "Yesterday" : d.toLocaleDateString(Qt.locale(), "ddd, MMM d");
    }

    GlyphPath {
        id: lens
        x: root.hInset + 2; y: root.topY + (20 - height) / 2
        iconH: 12; vbX: 0; vbY: -960; vbW: 960; vbH: 960
        col: Qt.rgba(1, 1, 1, 0.6)
        d: Icons.search
    }
    Item {
        x: lens.x + lens.width + 10; y: root.topY
        width: parent.width - x - root.hInset; height: 20
        Rectangle {      // Ctrl+A: the selected text is tinted
            visible: CalendarState.searchTextSel && CalendarState.searchText !== ""
            x: typed.x - 2; width: Math.min(typed.contentWidth, typed.width) + 4; height: 17; y: 1.5; radius: 3
            color: Qt.rgba(1, 1, 1, 0.28)
        }
        Text {
            id: typed
            x: CalendarState.searchText === "" ? 8 : 0
            width: Math.min(implicitWidth, parent.width - 12)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideLeft
            textFormat: Text.PlainText
            text: CalendarState.searchText !== "" ? CalendarState.searchText : "Search events"
            color: CalendarState.searchText !== "" ? "#ffffff" : Qt.rgba(1, 1, 1, 0.38)
            font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium
        }
        Rectangle {
            x: CalendarState.searchText !== "" ? typed.x + Math.min(typed.contentWidth, typed.width) + 1.5 : 0
            width: 1.5; height: 17; y: 1.5; radius: 1; color: "#ffffff"
            SequentialAnimation on opacity {
                id: blink; running: CalState.searchOpen; loops: Animation.Infinite
                PropertyAction { value: 1 } PauseAnimation { duration: 530 } PropertyAction { value: 0 } PauseAnimation { duration: 470 }
            }
            Connections { target: CalendarState; function onSearchTextChanged() { if (CalState.searchOpen) blink.restart(); } }
        }
    }

    FadeText {
        visible: root.emptyText !== ""
        x: root.hInset + 2; y: root.listTop + (root.rowH - implicitHeight) / 2
        text: root.emptyText
        color: Qt.rgba(1, 1, 1, 0.45)
        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
    }

    ListView {
        id: list
        visible: root.emptyText === ""
        x: root.hInset; y: root.listTop
        width: parent.width - 2 * root.hInset
        height: root.shownRows * root.rowH + (root.shownRows - 1) * root.rowGap
        clip: true
        spacing: root.rowGap
        interactive: false
        model: root.results
        highlightMoveDuration: 160
        function follow() { positionViewAtIndex(CalendarState.searchSel, ListView.Contain); }
        onModelChanged: Qt.callLater(follow)
        Connections { target: CalendarState; function onSearchSelChanged() { list.follow(); } }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool picked: index === CalendarState.searchSel
            readonly property bool past: modelData.end <= CalendarState.nowMs
            Arrive { id: arrive; order: row.index }
            opacity: arrive.t
            transform: Translate { y: (1 - arrive.t) * 8 }
            width: list.width
            height: root.rowH
            Rectangle {
                property real w: row.picked ? 7 : 3
                property real h: row.picked ? 7 : parent.height - 10
                x: 6.5 - w / 2; y: (parent.height - h) / 2; width: w; height: h; radius: w / 2
                color: row.picked ? root.red : row.past ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.85)
                Behavior on color { ColorAnimation { duration: 160 } }
                Behavior on w { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on h { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
            Column {
                x: 14; anchors.verticalCenter: parent.verticalCenter
                Text {
                    width: row.width - 18; elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: row.modelData.title
                    color: row.past ? Qt.rgba(1, 1, 1, 0.5) : "#ffffff"
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                }
                Text {
                    text: root.dayText(row.modelData.start) + "  ·  " + (row.modelData.allday ? "All day" : CalendarState.timeRange(row.modelData))
                    color: Qt.rgba(1, 1, 1, 0.55)
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
                }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { CalendarState.searchSel = row.index; CalendarState.searchEnter(); } }
        }
    }
}
