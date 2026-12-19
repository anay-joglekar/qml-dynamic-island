pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "root:/theme"

// Notification daemon. Owns org.freedesktop.Notifications (replaces SwayNC).
// Exposes the live tracked list, a DND flag, center state, an app classifier
// (so PWAs look native), and a history of cleared notifications.
Singleton {
    id: root

    readonly property var list: server.trackedNotifications

    // notification mode — the action center's 3-position slider.
    //   "all"      — every notification toasts
    //   "priority" — only Critical-urgency notifications toast; the rest are
    //                still tracked (they land in the center, just don't pop)
    //   "dnd"      — nothing toasts
    property string notifyMode: "all"
    // legacy bool: lots of older widgets read/write Notifs.dnd. Kept two-way so
    // toggling it flips between "dnd" and "all"; notifyMode is the real state.
    property bool dnd: false
    onNotifyModeChanged: dnd = (notifyMode === "dnd")
    onDndChanged: {
        if (dnd && notifyMode !== "dnd") notifyMode = "dnd";
        else if (!dnd && notifyMode === "dnd") notifyMode = "all";
        if (_dndLoaded) Quickshell.execDetached(["sh", "-c",
            "mkdir -p \"$HOME/.local/state/hyprshell\" && echo " + (dnd ? "1" : "0") + " > \"$HOME/.local/state/hyprshell/dnd\""]);
    }
    // Do Not Disturb survives a shell reload and a reboot: a "1" in ~/.local/state/hyprshell/dnd. While it is on,
    // only Critical urgency and the "System" category (battery, volume, systemd ...) still toast; everything else
    // goes straight to the Super+Shift+N history, so nothing is lost.
    property bool _dndLoaded: false
    Process {
        id: dndLoad
        command: ["sh", "-c", "cat \"$HOME/.local/state/hyprshell/dnd\" 2>/dev/null"]
        stdout: SplitParser { onRead: (line) => { if (String(line).trim() === "1") root.notifyMode = "dnd"; } }
        onExited: root._dndLoaded = true
    }
    Component.onCompleted: dndLoad.running = true

    property var history: []
    // entries not marked read yet (Read all in the Super+Shift+N panel): the unread signs at the notch count these
    readonly property int unread: history.reduce((n, e) => e.read ? n : n + 1, 0)
    function markAllRead() { if (unread > 0) history = history.map(e => e.read ? e : Object.assign({}, e, { read: true })); }

    signal popup(var notif)
    signal closed(var notif)   // a tracked notification was closed/destroyed

    // ---- app identity: name / category / brand icon (PWAs look native) ----
    function appInfo(n) {
        if (!n) return { k: "system", name: "System", cat: "System", icon: "" };
        // Battery notifications name their own theme/Icons.qml glyph directly
        // via a custom hint (x-mat-icon) — BatteryAlert.qml picks it per charge
        // state and level. Checked first so it always wins.
        var matKey = (n.hints && n.hints["x-mat-icon"]) ? String(n.hints["x-mat-icon"]) : "";
        if (matKey.length && Icons[matKey] !== undefined)
            return { k: "battery", name: "Battery", cat: "System", icon: "", matIcon: Icons[matKey] };
        // BlueFerry (the iPhone message bridge): always the author's chat-bubble glyph, whatever the
        // message says. Matched on the SENDER only, before the text scan below, since the
        // message body can mention any app ("whatsapp", "instagram"...).
        if (String(n.appName || "").toLowerCase().indexOf("blueferry") >= 0)
            return { k: "blueferry", name: "Messages", cat: "Messages", icon: "", matIcon: Icons.chatBubble };
        // Scan all fields so PWAs (origin URL in body) categorize natively.
        var s = (String(n.appName || "") + " " + String(n.desktopEntry || "") + " "
               + String(n.appIcon || "") + " " + String(n.summary || "") + " "
               + String(n.body || "")).toLowerCase();
        // Anything from the Bluetooth manager (blueman-applet: app_name "blueman",
        // summary = device name, body = "Connected") gets the Bluetooth glyph —
        // matched on the SENDER only, since its text never says "bluetooth".
        if (/blueman|bluez/.test((String(n.appName || "") + " " + String(n.desktopEntry || "")).toLowerCase()))
            return { k: "bluetooth", name: "Bluetooth", cat: "System", icon: "", matIcon: Icons.bluetoothOn };
        var apps = [
            // Google Calendar web notifications — the browser prepends the origin to the body
            { k: "calendar.google.com", name: "Google Calendar", cat: "Calendar", icon: "", matIcon: Icons.calendarMonth                  },
            // Messaging — checked first so KDE Connect phone notifs resolve to real app
            { k: "whatsapp",    name: "WhatsApp",    cat: "Messages",  icon: "whatsapp"                                               },
            { k: "instagram",   name: "Instagram",   cat: "Social",    icon: "instagram"                                              },
            { k: "discord",     name: "Discord",     cat: "Messages",  icon: "discord"                                                },
            { k: "telegram",    name: "Telegram",    cat: "Messages",  icon: "telegram"                                               },
            { k: "signal",      name: "Signal",      cat: "Messages",  icon: "signal-desktop"                                         },
            { k: "slack",       name: "Slack",       cat: "Messages",  icon: "slack"                                                  },
            { k: "messages",    name: "Messages",    cat: "Messages",  icon: "android-messages-desktop"                               },
            { k: "gmail",       name: "Gmail",       cat: "Mail",      icon: "gmail"                                                  },
            // Social
            { k: "snapchat",    name: "Snapchat",    cat: "Social",    icon: "nf:f2ab"                                                },
            { k: "reddit",      name: "Reddit",      cat: "Social",    icon: "reddit"                                                 },
            { k: "twitch",      name: "Twitch",      cat: "Media",     icon: "twitch"                                                 },
            // Media
            { k: "spotify",     name: "Spotify",     cat: "Media",     icon: "spotify"                                                },
            { k: "youtube",     name: "YouTube",     cat: "Media",     icon: "youtube"                                                },
            // AI assistants
            { k: "claude",      name: "Claude",      cat: "AI",        icon: "claude"                                                 },
            { k: "chatgpt",     name: "ChatGPT",     cat: "AI",        icon: "chatgpt"                                                },
            { k: "openai",      name: "ChatGPT",     cat: "AI",        icon: "chatgpt"                                                },
            // Dev & work
            { k: "github",      name: "GitHub",      cat: "Dev",       icon: "nf:e709"                                                },
            { k: "notion",      name: "Notion",      cat: "Work",      icon: "notion"                                                 },
            { k: "linear",      name: "Linear",      cat: "Work",      icon: "linear"                                                 },
        ];
        for (var i = 0; i < apps.length; ++i)
            if (s.indexOf(apps[i].k) >= 0) return apps[i];

        // Battery/Bluetooth/system states — purpose-built icons (theme/Icons.qml),
        // not a real app's own icon. Checked BEFORE the "kdeconnect" fallback
        // below on purpose: a phone-relayed "Bluetooth connected" notification
        // has appName "KDE Connect", not "Bluetooth" — if kdeconnect matched
        // first it'd always win and this state-specific icon would never show,
        // regardless of source (desktop-native or phone-relayed).
        if (/low batt|batt.*low|please charge/.test(s))
            return { k: "battery-low", name: "Battery", cat: "System", icon: "", matIcon: Icons.batteryNotchLow };
        if (/charg.*paus|paus.*charg/.test(s))
            return { k: "battery-pause", name: "Battery", cat: "System", icon: "", matIcon: Icons.batteryPaused };
        if (/battery full|fully charged|you can unplug|please unplug/.test(s))
            return { k: "battery-full", name: "Battery", cat: "System", icon: "", matIcon: Icons.batteryNotchFull };
        if (/bluetooth/.test(s))
            return { k: "bluetooth", name: "Bluetooth", cat: "System", icon: "", matIcon: Icons.bluetoothOn };
        if (/system.?settings|control.?center/.test(s))
            return { k: "settings", name: "Settings", cat: "System", icon: "", matIcon: Icons.settingsCog };
        if (/screenshot|satty/.test(s))
            return { k: "screenshot", name: "Screenshot", cat: "System", icon: "", matIcon: Icons.screenshot };

        // Phone bridge — generic fallback for anything relayed via KDE Connect
        // that isn't one of the more specific matches above or below.
        // Shows Icons.kdeConnect (the author's own phone glyph) instead of KDE's app icon; also
        // catches the shell's own notify-send "KDE Connect" confirmations (summary has a space).
        if (s.indexOf("kdeconnect") >= 0 || s.indexOf("kde connect") >= 0)
            return { k: "kdeconnect", name: "KDE Connect", cat: "System", icon: "", matIcon: Icons.kdeConnect };

        // System/daemon notifications — use appIcon from the notification itself
        if (String(n.appName || "").trim() === ""
            || /notify-send|systemd|hypr|swww|brightness|volume|pipewire|power|battery|screenshot|satty/.test(s))
            return { k: "system", name: (n.appName || "System"), cat: "System",
                     icon: (n.appIcon || n.desktopEntry || "applications-system") };

        // Unknown app — use the notification's own icon/desktopEntry (AppIcon resolves it)
        // desktopEntry is preferred: it matches the .desktop file name exactly,
        // which aligns with the Papirus/hicolor icon naming convention.
        var icon = n.appIcon || n.desktopEntry || "";
        var name = n.appName || "Notification";
        return { k: "other", name: name, cat: name, icon: icon };
    }

    // Strip a leading origin URL that browsers prepend to PWA bodies
    // ("web.whatsapp.com Hey" -> "Hey"); leaves native bodies untouched.
    function cleanBody(b) {
        return String(b || "").replace(/^\s*[\w-]+(\.[\w-]+)+\s+/i, "").trim();
    }

    // The title as shown. BlueFerry puts an emoji in front of the name ("💬 Sender",
    // "📱 AppName"); the chat-bubble icon already says it, so drop it and show just the name.
    function title(n) {
        var s = String((n && n.summary) || "");
        if (n && String(n.appName || "").toLowerCase().indexOf("blueferry") >= 0)
            s = s.replace(/^(?:[\ud800-\udbff][\udc00-\udfff]|[\u2600-\u27bf\ufe0f\u200d])+\s*/, "");
        return s;
    }

    function snapshot(n) {
        var info = appInfo(n);
        return { app: info.name, icon: info.icon, matIcon: info.matIcon || "", summary: title(n),
                 body: cleanBody(n.body), image: String(n.image || ""), tag: alertTag(n), time: Date.now() };
    }

    // a warning that stops mattering once something happens names that in an x-alert hint (BatteryAlert.qml: "plug-in")
    function alertTag(n) { return n && n.hints && n.hints["x-alert"] ? String(n.hints["x-alert"]) : ""; }
    // take every notification with this tag away: the one on screen, the waiting ones and those in the history.
    // True when one was on screen
    function withdraw(tag) {
        var live = [], all = root.list.values, shown = !!currentToast && alertTag(currentToast) === tag;
        for (var i = 0; i < all.length; ++i) if (alertTag(all[i]) === tag) live.push(all[i]);
        toastQueue = toastQueue.filter(function (n) { return alertTag(n) !== tag; });
        if (currentToast && alertTag(currentToast) === tag) currentToast = _shiftQueue();
        for (var j = 0; j < live.length; ++j) live[j].dismiss();
        if (history.some(function (e) { return e.tag === tag; })) history = history.filter(function (e) { return e.tag !== tag; });
        return shown;
    }

    // dismiss one notification, recording it to history
    function dismissOne(n) {
        root.history = [snapshot(n)].concat(root.history).slice(0, 60);
        n.dismiss();
    }
    function clearAll() {
        var src = root.list.values;
        var snaps = [];
        for (var i = src.length - 1; i >= 0; --i) snaps.push(snapshot(src[i]));
        root.history = snaps.concat(root.history).slice(0, 60);
        var arr = [];
        for (var j = 0; j < src.length; ++j) arr.push(src[j]);
        for (var k = 0; k < arr.length; ++k) arr[k].dismiss();
    }
    function clearHistory() { root.history = []; }
    // remove several history entries at once (a whole stack), one change signal
    function removeHistoryMany(idxs) {
        var drop = {};
        for (var k = 0; k < idxs.length; ++k) drop[idxs[k]] = true;
        root.history = root.history.filter(function (e, i) { return !drop[i]; });
    }
    function removeHistory(i) { var h = root.history.slice(); h.splice(i, 1); root.history = h; }
    function count() { return root.list.values.length; }

    // ---- toast popup (Island.qml "notif" mode) ------------------------------
    // One at a time, FIFO. Critical urgency = persistent (no auto-dismiss);
    // everything else = flash (auto-dismisses — NotifToast.qml drives the
    // actual 5s/ring, this just tracks which notif is "current" vs queued).
    property var toastQueue: []
    property var currentToast: null
    readonly property bool currentPersistent: currentToast ? isPersistent(currentToast) : false

    function isPersistent(n) { return !!n && n.urgency === NotificationUrgency.Critical; }
    // "system priority": Critical urgency or the System category (battery, volume, systemd ...). It gets through Do Not
    // Disturb and through the calendar panel's hold on toasts.
    function isPriority(n) { return !!n && (isPersistent(n) || appInfo(n).cat === "System"); }

    // true from the start of a lock until 1 s after the unlock reveal has finished (shell.qml binds it to Lock.holdNotifs).
    // While it is on nothing toasts, priority ones included: new notifications go straight to the Super+Shift+N history, and any
    // toast that was current or queued when it turned on is moved there too, so nothing from before can replay on unlock.
    property bool lockHold: false
    onLockHoldChanged: {
        if (!lockHold) return;
        var pending = (currentToast ? [currentToast] : []).concat(toastQueue);
        toastQueue = [];
        currentToast = null;
        for (var i = 0; i < pending.length; ++i) dismissOne(pending[i]);
    }

    // true while something holds the toasts back (a running timer, the open calendar panel; IslandState.qml sets it)
    property bool toastHeld: false
    // gets through a hold: the timer's own alerts, and system priority ones
    function _passes(n) { return !!n && (String(n.appName) === "Timer" || isPriority(n)); }
    function _enqueueToast(n) {
        // an alert that gets through a hold goes ahead of whatever is current (a toast held back is only released after the
        // hold has ended, so the alert would otherwise wait behind it)
        if (toastHeld && _passes(n) && currentToast !== null && !_passes(currentToast)) {
            toastQueue = [currentToast].concat(toastQueue);
            currentToast = n;
            return;
        }
        toastQueue = toastQueue.concat([n]);
        _advanceToast();
    }
    function _advanceToast() {
        if (currentToast === null && toastQueue.length > 0)
            currentToast = _shiftQueue();
    }
    // pull the next queued toast (or null). Kept separate so a dismiss can
    // assign currentToast straight to the successor — never via null — so the
    // island shape stays expanded and NotifToast just re-renders in place
    // instead of collapsing to the notch and popping back out.
    function _shiftQueue() {
        if (toastQueue.length === 0) return null;
        var next = toastQueue[0];
        toastQueue = toastQueue.slice(1);
        return next;
    }
    function _dropFromQueue(n) {
        var arr = [];
        for (var i = 0; i < toastQueue.length; i++) if (toastQueue[i] !== n) arr.push(toastQueue[i]);
        toastQueue = arr;
    }
    // click the × on the toast, or its flash timer runs out — same "seen/
    // cleared" semantics as the bell panel's own dismiss (moves to history).
    // Dismiss with a short white flash of the toast's cross and ring (a click on it, Super+Backspace): the toast goes after 160 ms.
    property bool dismissFlash: false
    Timer { id: flashDismissT; interval: 160; onTriggered: { root.dismissFlash = false; root.dismissCurrentToast(); } }
    function flashDismiss() {
        if (!currentToast) return;
        if (flashDismissT.running) return;
        dismissFlash = true;
        flashDismissT.start();
    }
    function dismissCurrentToast() {
        if (!currentToast) return;
        var n = currentToast;
        currentToast = _shiftQueue();
        dismissOne(n);
    }
    // the notification's own app (or anyone) closed it out from under us —
    // drop it from wherever it is instead of showing/queuing stale content.
    onClosed: (n) => {
        if (currentToast === n) currentToast = _shiftQueue();
        else _dropFromQueue(n);
    }

    NotificationServer {
        id: server
        keepOnReload: false
        actionsSupported: true
        actionIconsSupported: true
        imageSupported: true
        onNotification: (n) => {
            n.tracked = true;
            // when the app (or anyone) closes this notification, the object is
            // destroyed — tell consumers so they drop their references first.
            n.closed.connect(function() { root.closed(n); });
            var pass = !root.lockHold && (root.notifyMode === "all"
                    || (root.notifyMode === "priority" && root.isPersistent(n))
                    || (root.notifyMode === "dnd" && root.isPriority(n)));
            if (pass) { root.popup(n); root._enqueueToast(n); }
            else root.dismissOne(n);                       // held back: straight to the Super+Shift+N history
        }
    }
}
