import QtQuick
import "root:/theme"
import "root:/notifications"

// The Wi-Fi, VPN, Do Not Disturb and system audit icons beside the time in the Super+A panel, clickable (island/NetState.qml has what each does):
//   Wi-Fi: the signal bars (lit by NetState.bars); a click opens the Wi-Fi manager, `wlctl` in kitty
//   VPN:   the Proton VPN shield (bright while a Proton VPN link is up); a click opens the Proton VPN app
//   DND:   a bell (crossed while Do Not Disturb is on, with a dot while notifications wait); a click toggles it
//   Audit: a stethoscope; a click opens this month's system audit, a Claude Code session in kitty
//          (skills/system-audit/scripts/sys-audit-launch). Keep unlocked moved to Super+Shift+L only; the notch cup still shows it
Row {
    id: root
    spacing: 26
    // leaving the panel drops the Tab pick
    onVisibleChanged: if (!visible) NetState.paneSel = 0
    // the VPN state is read while the panel shows them
    Timer { interval: 3000; repeat: true; running: root.visible; triggeredOnStart: true; onTriggered: NetState.refresh() }

    // Wi-Fi
    Item {
        width: 18; height: 18
        Repeater {
            model: ["M360 146H601C664 146 706 102 706 37V-412C706 -477 664 -520 601 -520H360C297 -520 255 -477 255 -412V37C255 102 297 146 360 146Z","M1058 146H1299C1362 146 1404 102 1404 37V-724C1404 -789 1362 -833 1299 -833H1058C995 -833 953 -789 953 -724V37C953 102 995 146 1058 146Z","M1755 146H1996C2059 146 2101 102 2101 37V-1086C2101 -1151 2059 -1195 1996 -1195H1755C1693 -1195 1650 -1151 1650 -1086V37C1650 102 1693 146 1755 146Z","M2453 146H2695C2758 146 2799 102 2799 37V-1481C2799 -1546 2758 -1590 2695 -1590H2453C2390 -1590 2348 -1546 2348 -1481V37C2348 102 2390 146 2453 146Z"]
            GlyphPath {
                required property int index
                required property string modelData
                anchors.verticalCenter: parent.verticalCenter
                iconH: 14; vbX: 255; vbY: -1590; vbW: 2544; vbH: 1736
                col: NetState.paneSel === 1 ? "#d9483f" : wifiMa.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.9)
                Behavior on col { ColorAnimation { duration: 120 } }
                scale: NetState.paneSel === 1 ? 1.15 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
                opacity: index < NetState.bars ? 1 : 0.25
                Behavior on opacity { NumberAnimation { duration: 200 } }
                d: modelData
            }
        }
        MouseArea { id: wifiMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NetState.activate(1) }
    }
    // VPN
    GlyphPath {
        anchors.verticalCenter: parent.verticalCenter
        iconH: 16; vbX: 255; vbY: -1700; vbW: 1636; vbH: 1988
        col: NetState.paneSel === 2 ? "#d9483f" : "#ffffff"
        Behavior on col { ColorAnimation { duration: 120 } }
        scale: NetState.paneSel === 2 ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        opacity: NetState.vpnOn || NetState.paneSel === 2 ? 1 : (vpnMa.containsMouse ? 0.7 : 0.4)
        Behavior on opacity { NumberAnimation { duration: 200 } }
        d: "M1073 288C1089 288 1114 282 1139 269C1708 -29 1891 -178 1891 -537V-1291C1891 -1394 1847 -1427 1763 -1462C1646 -1510 1272 -1646 1156 -1686C1129 -1695 1101 -1700 1073 -1700C1045 -1700 1017 -1694 991 -1686C874 -1648 500 -1509 383 -1462C300 -1428 255 -1394 255 -1291V-537C255 -178 448 -46 1007 269C1033 283 1057 288 1073 288ZM1074 -1370C1261 -1370 1410 -1220 1410 -1034C1410 -890 1320 -771 1157 -707L1298 -563C1309 -553 1309 -536 1299 -526L1157 -385L1261 -282C1270 -272 1271 -255 1261 -245L1093 -79C1082 -66 1064 -69 1055 -79L967 -166C957 -178 954 -187 954 -200V-719C821 -770 738 -893 738 -1034C738 -1221 887 -1370 1074 -1370ZM1074 -1044C1128 -1044 1170 -1087 1170 -1140C1170 -1194 1128 -1237 1074 -1237C1020 -1237 977 -1194 977 -1140C977 -1087 1020 -1044 1074 -1044Z"
        MouseArea { id: vpnMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NetState.activate(2) }
    }
    // Do Not Disturb: the author's bell icons for the four states: off, off with notifications waiting (a dot), on (crossed bell), on with
    // notifications waiting. "Waiting" means there is something unread in the notification history
    GlyphPath {
        id: dndBell
        readonly property bool waiting: Notifs.unread > 0
        readonly property bool on: Notifs.dnd
        anchors.verticalCenter: parent.verticalCenter
        iconH: 15
        vbX: on ? 210 : 212
        vbY: waiting ? -1781 : -1774
        vbW: on ? 1950 : 1887
        vbH: waiting ? 2112 : 2105
        col: NetState.paneSel === 3 ? "#d9483f" : "#ffffff"
        Behavior on col { ColorAnimation { duration: 120 } }
        scale: NetState.paneSel === 3 ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        opacity: (on || waiting || NetState.paneSel === 3) ? 1 : (dndMa.containsMouse ? 0.85 : 0.6)
        Behavior on opacity { NumberAnimation { duration: 200 } }
        d: on ? (waiting ? "M1648 -1088C1837 -1088 1994 -1244 1994 -1434C1994 -1625 1837 -1781 1648 -1781C1457 -1781 1301 -1625 1301 -1434C1301 -1244 1457 -1088 1648 -1088ZM727 -1465 2072 -118C2089 -137 2097 -162 2097 -191C2097 -291 1996 -381 1909 -470C1843 -539 1825 -681 1818 -796C1816 -861 1813 -923 1806 -981C1757 -962 1703 -951 1648 -951C1382 -951 1164 -1169 1164 -1434C1164 -1552 1208 -1661 1280 -1746C1243 -1764 1201 -1774 1154 -1774C1006 -1774 903 -1671 865 -1540C812 -1522 766 -1497 727 -1465ZM232 -1571 2029 223C2059 254 2108 254 2138 223C2167 193 2168 145 2138 114L342 -1680C312 -1710 263 -1710 232 -1680C203 -1651 203 -1600 232 -1571ZM361 -70H1568L525 -1114C503 -1019 492 -914 490 -796C482 -681 465 -539 399 -470C312 -381 210 -291 210 -191C210 -118 267 -70 361 -70ZM1154 331C1323 331 1447 207 1461 67H847C860 207 984 331 1154 331Z" : "M1154 -1774C1006 -1774 903 -1671 865 -1540C812 -1522 766 -1497 727 -1465L2072 -118C2089 -137 2097 -162 2097 -191C2097 -291 1996 -381 1909 -470C1843 -539 1825 -681 1818 -796C1810 -1180 1709 -1444 1443 -1540C1405 -1671 1301 -1774 1154 -1774ZM232 -1571 2029 223C2059 254 2108 254 2138 223C2167 193 2168 145 2138 114L342 -1680C312 -1710 263 -1710 232 -1680C203 -1651 203 -1600 232 -1571ZM361 -70H1568L525 -1114C503 -1019 492 -914 490 -796C482 -681 465 -539 399 -470C312 -381 210 -291 210 -191C210 -118 267 -70 361 -70ZM1154 331C1323 331 1447 207 1461 67H847C860 207 984 331 1154 331Z") : (waiting ? "M1648 -1088C1837 -1088 1995 -1244 1995 -1434C1995 -1625 1837 -1781 1648 -1781C1457 -1781 1301 -1625 1301 -1434C1301 -1244 1457 -1088 1648 -1088ZM363 -70H1948C2042 -70 2099 -118 2099 -191C2099 -291 1997 -381 1911 -470C1845 -539 1827 -681 1819 -796C1818 -861 1814 -923 1808 -982C1758 -962 1704 -951 1647 -951C1382 -951 1164 -1169 1164 -1434C1164 -1553 1208 -1662 1279 -1746C1243 -1764 1201 -1774 1155 -1774C1008 -1774 904 -1671 867 -1540C601 -1444 499 -1180 492 -796C484 -681 466 -539 400 -470C313 -381 212 -291 212 -191C212 -118 268 -70 363 -70ZM1155 331C1325 331 1449 207 1462 67H849C862 207 986 331 1155 331Z" : "M363 -70H1948C2042 -70 2099 -118 2099 -191C2099 -291 1997 -381 1911 -470C1845 -539 1827 -681 1819 -796C1812 -1180 1710 -1444 1444 -1540C1406 -1671 1303 -1774 1155 -1774C1008 -1774 904 -1671 867 -1540C601 -1444 499 -1180 492 -796C484 -681 466 -539 400 -470C313 -381 212 -291 212 -191C212 -118 268 -70 363 -70ZM1155 331C1325 331 1449 207 1462 67H849C862 207 986 331 1155 331Z")
        MouseArea { id: dndMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NetState.activate(3) }
    }
    // System audit: the author's stethoscope (2026-12-08); opens this month's audit session
    GlyphPath {
        anchors.verticalCenter: parent.verticalCenter
        iconH: 15; vbX: 255; vbY: -1787; vbW: 2676; vbH: 2164
        col: NetState.paneSel === 4 ? "#d9483f" : "#ffffff"
        Behavior on col { ColorAnimation { duration: 120 } }
        scale: NetState.paneSel === 4 ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        opacity: NetState.paneSel === 4 ? 1 : auditMa.containsMouse ? 0.85 : 0.6
        Behavior on opacity { NumberAnimation { duration: 200 } }
        d: "M255 -1381C255 -995 584 -434 912 -372C926 110 1108 377 1420 377C1724 377 1882 135 1966 -353C2030 -717 2118 -831 2264 -831C2421 -831 2503 -681 2525 -376C2393 -338 2298 -216 2298 -73C2298 103 2440 244 2615 244C2789 244 2931 103 2931 -73C2931 -223 2825 -349 2684 -381C2646 -788 2520 -992 2264 -992C2020 -992 1888 -826 1808 -389C1737 4 1648 216 1410 216C1204 216 1085 4 1073 -371C1403 -431 1734 -994 1734 -1381C1734 -1602 1625 -1715 1414 -1715H1385C1358 -1758 1311 -1787 1257 -1787C1175 -1787 1107 -1719 1107 -1636C1107 -1553 1175 -1485 1257 -1485C1310 -1485 1357 -1513 1383 -1554H1422C1523 -1554 1573 -1494 1573 -1383C1573 -1066 1279 -527 994 -527C709 -527 416 -1066 416 -1383C416 -1494 466 -1554 566 -1554H603C630 -1513 677 -1485 730 -1485C812 -1485 880 -1553 880 -1636C880 -1719 812 -1787 730 -1787C676 -1787 628 -1758 602 -1715H574C364 -1715 255 -1602 255 -1381ZM2615 103C2518 103 2438 24 2438 -73C2438 -171 2518 -249 2615 -249C2712 -249 2791 -171 2791 -73C2791 24 2712 103 2615 103Z"
        MouseArea { id: auditMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NetState.activate(4) }
    }
}
