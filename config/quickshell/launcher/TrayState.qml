pragma Singleton

import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Services.SystemTray
import "tray.js" as Tray

// The shell is the system tray host; the items show up in the Super+Space "tray " mode (rows built by tray.js). Reading `count` once at
// start is what creates the host, so apps register without the mode ever having been opened.
Singleton {
    id: root

    readonly property int count: SystemTray.items.values.length
    property bool active: false     // the tray mode is on screen: only then are the apps' menus loaded
    property var list: []           // plain snapshot of the items and their menu entries
    property int _serial: 0

    Instantiator {
        id: items
        model: root.active ? SystemTray.items : null
        delegate: QtObject {
            id: entry
            required property var modelData
            property int key: 0
            property var opener: QsMenuOpener { menu: entry.modelData.hasMenu ? entry.modelData.menu : null }
            Component.onCompleted: key = ++root._serial
        }
        onObjectAdded: Qt.callLater(root.refresh)
        onObjectRemoved: Qt.callLater(root.refresh)
    }
    // titles, icons and menus change without a common signal: re-read while on screen
    Timer { interval: 300; repeat: true; running: root.active; triggeredOnStart: true; onTriggered: root.refresh() }

    function _find(key) {
        for (var i = 0; i < items.count; i++) { var o = items.objectAt(i); if (o && o.key === key) return o; }
        return null;
    }
    function _entries(o) { return o.opener.menu ? o.opener.children.values : []; }

    // force: hand out a new list even if nothing changed, so rows that swiped away come back
    function refresh(force) {
        if (!active) return;
        var out = [];
        for (var i = 0; i < items.count; i++) {
            var o = items.objectAt(i);
            if (!o || !o.modelData) continue;
            var it = o.modelData, all = _entries(o), entries = [];
            for (var j = 0; j < all.length; j++) {
                var e = all[j];
                if (e.isSeparator || !e.enabled || e.hasChildren) continue;     // submenus are left out
                var text = Tray.label(e.text);
                if (text) entries.push({ label: text, i: j });
            }
            out.push({ key: o.key, id: it.id || "", name: it.title || it.tooltipTitle || it.id || "?", icon: it.icon,
                       tip: it.tooltipDescription || it.tooltipTitle || "", onlyMenu: it.onlyMenu,
                       loaded: !it.hasMenu || all.length > 0, entries: entries });
        }
        if (force === true || JSON.stringify(out) !== JSON.stringify(list)) list = out;
    }

    function item(key) { var o = _find(key); return o ? o.modelData : null; }
    // run a menu entry; the label guards against the menu having changed under the row
    function run(key, index, label) {
        var o = _find(key);
        if (!o) return;
        var all = _entries(o);
        var e = all[index] && Tray.label(all[index].text) === label ? all[index] : all.find(x => Tray.label(x.text) === label);
        if (e && e.enabled) e.triggered();
    }
    function quit(key) {
        var o = _find(key);
        if (!o) return;
        var e = _entries(o).find(x => !x.isSeparator && x.enabled && !x.hasChildren && Tray.isQuit(x.text));
        if (e) e.triggered();
    }
}
