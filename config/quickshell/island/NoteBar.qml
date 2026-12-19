import QtQuick
import QtQuick.Effects
import "root:/theme"
import "root:/launcher"

// The buttons of the quick note panel (LauncherView, "write" mode), laid out as the tasks panel's: on the list page the
// heading with its plus and search icons and the empty line; while typing, where the note goes, Cancel and the save button.
Item {
    id: root
    property real side: 0          // left edge of the heading, the rows and the text
    property real rightSide: 0
    property real headY: 0         // the first line
    property real rowY: 0          // the line under it

    readonly property bool listing: NoteState.page === "list"
    readonly property bool editing: NoteState.page === "edit"

    Text {
        id: heading
        visible: root.listing
        x: root.side; y: root.headY + (22 - height) / 2
        text: "Pinned"
        color: "#ffffff"
        font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
    }
    // new note: the tasks panel's plus. It glows while picked (it is, when the panel opens)
    Item {
        id: plus
        visible: root.listing
        x: heading.x + heading.width + 8; y: root.headY
        width: 22; height: 22
        readonly property bool lit: NoteState.head === 1 || plusMa.containsMouse
        GlyphPath {
            anchors.centerIn: parent
            iconH: 13; vbX: 179; vbY: -1742; vbW: 2040; vbH: 2040
            col: plus.lit ? "#ffffff" : Qt.rgba(1, 1, 1, 0.5)
            Behavior on col { ColorAnimation { duration: 120 } }
            layer.enabled: plus.lit
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#ffffff"; shadowOpacity: 0.95; shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
            d: "M1199 298C1762 298 2219 -159 2219 -722C2219 -1285 1762 -1742 1199 -1742C636 -1742 179 -1285 179 -722C179 -159 636 298 1199 298ZM1199 128C729 128 349 -252 349 -722C349 -1192 729 -1572 1199 -1572C1669 -1572 2049 -1192 2049 -722C2049 -252 1669 128 1199 128ZM820 -640H1114V-345C1114 -295 1148 -260 1197 -260C1247 -260 1282 -294 1282 -345V-640H1577C1627 -640 1662 -673 1662 -722C1662 -772 1627 -807 1577 -807H1282V-1101C1282 -1152 1247 -1187 1197 -1187C1148 -1187 1114 -1152 1114 -1101V-807H820C769 -807 735 -772 735 -722C735 -673 769 -640 820 -640Z"
        }
        MouseArea { id: plusMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: LauncherState.noteNew() }
    }
    // find a note to pin: the tasks panel's search icon, glowing as the plus does
    Item {
        id: find
        visible: root.listing
        x: plus.x + plus.width + 6; y: root.headY
        width: 22; height: 22
        readonly property bool lit: NoteState.head === 2 || findMa.containsMouse
        GlyphPath {
            anchors.centerIn: parent
            iconH: 13; vbX: 0; vbY: -960; vbW: 960; vbH: 960
            col: find.lit ? "#ffffff" : Qt.rgba(1, 1, 1, 0.5)
            Behavior on col { ColorAnimation { duration: 120 } }
            layer.enabled: find.lit
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#ffffff"; shadowOpacity: 0.95; shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
            d: Icons.search
        }
        MouseArea { id: findMa; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: LauncherState.noteFindOpen() }
    }
    Text {
        visible: root.listing && NoteState.pinnedRows.length === 0
        x: root.side; y: root.rowY + (22 - height) / 2
        text: "No pinned notes"
        color: Qt.rgba(1, 1, 1, 0.4)
        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
    }

    // under the text being typed: where it goes on the left, Cancel and save on the right
    Item {
        visible: root.editing
        x: root.side; y: root.rowY
        width: root.width - root.side - root.rightSide; height: 22
        AddToken {
            id: where
            anchors.verticalCenter: parent.verticalCenter
            text: NoteState.destLabel
            focused: NoteState.field === 1
            onTapped: LauncherState.noteHop()     // the file search, to pick another place
        }
        Text {
            anchors.left: where.right; anchors.leftMargin: 8
            anchors.right: cancel.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: NoteState.error
            color: "#d9483f"
            elide: Text.ElideRight
            font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
        }
        Rectangle {
            id: cancel
            anchors.right: save.left; anchors.rightMargin: 6
            width: cancelT.implicitWidth + 24; height: 22; radius: 11
            color: NoteState.field === 2 ? Qt.rgba(0.85, 0.28, 0.25, 0.4) : Qt.rgba(1, 1, 1, cancelMa.containsMouse ? 0.16 : 0.08)      // red: picked with Tab
            Behavior on color { ColorAnimation { duration: 120 } }
            Text { id: cancelT; anchors.centerIn: parent; text: "Cancel"; color: NoteState.field === 2 ? "#ffffff" : Qt.rgba(1, 1, 1, 0.7); font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
            MouseArea { id: cancelMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: LauncherState.noteCancel() }
        }
        // save, the add-task button: dim until there is text; red and larger when picked with Tab, white glow once saved
        Item {
            id: save
            anchors.right: parent.right
            width: 22; height: 22
            readonly property bool ready: NoteState.draft.trim() !== ""
            readonly property bool picked: NoteState.field === 3
            scale: saveMa.pressed ? 0.78 : picked ? 1.25 : 1
            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            GlyphPath {
                anchors.centerIn: parent
                iconH: 16; vbX: 179; vbY: -1742; vbW: 2417; vbH: 2051
                col: NoteState.saved ? "#ffffff" : save.picked ? "#d9483f" : save.ready ? Qt.rgba(1, 1, 1, saveMa.containsMouse ? 1 : 0.9) : Qt.rgba(1, 1, 1, 0.3)
                opacity: save.picked && !save.ready ? 0.55 : 1
                Behavior on col { ColorAnimation { duration: 90 } }
                layer.enabled: NoteState.saved
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#ffffff"; shadowOpacity: 1; shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                d: "M1199 298C1339 298 1474 269 1597 215C1559 171 1529 122 1505 70C1411 107 1307 128 1199 128C727 128 350 -250 350 -722C350 -1194 726 -1572 1198 -1572C1629 -1572 1982 -1254 2039 -839C2088 -846 2161 -842 2212 -831C2156 -1339 1718 -1742 1198 -1742C640 -1742 179 -1280 179 -722C179 -165 641 298 1199 298ZM1089 -247C1122 -247 1150 -263 1169 -294L1627 -1013C1638 -1033 1651 -1055 1651 -1077C1651 -1122 1611 -1151 1569 -1151C1543 -1151 1518 -1135 1500 -1106L1085 -440L887 -695C864 -727 841 -735 814 -735C770 -735 737 -700 737 -656C737 -634 745 -613 760 -594L1003 -294C1029 -261 1055 -247 1089 -247ZM2088 309C2364 309 2596 79 2596 -199C2596 -478 2367 -707 2088 -707C1810 -707 1580 -477 1580 -199C1580 81 1810 309 2088 309ZM2088 119C2051 119 2027 95 2027 58V-138H1831C1795 -138 1770 -162 1770 -199C1770 -236 1795 -260 1831 -260H2027V-456C2027 -492 2051 -517 2088 -517C2125 -517 2149 -492 2149 -456V-260H2345C2381 -260 2406 -236 2406 -199C2406 -162 2381 -138 2345 -138H2149V58C2149 95 2125 119 2088 119Z"
            }
            MouseArea { id: saveMa; anchors.fill: parent; hoverEnabled: true; cursorShape: save.ready ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: LauncherState.noteSave() }
        }
    }
}
