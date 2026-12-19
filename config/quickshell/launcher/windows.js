.pragma library

// Which open windows belong to which app in the Super+Space search, and how tall the search panel is.

// The names a window class may match: the desktop file name, StartupWMClass and the command name. The command name only counts when
// the entry passes nothing but flags, so "kitty -e btop" or a web app ("--app-id=...") never claims every window of its host program.
function appKeys(app) {
    const keys = [];
    const add = (v) => { const k = String(v || "").toLowerCase(); if (k && keys.indexOf(k) < 0) keys.push(k); };
    add(app.id);
    add(app.wmclass);
    const argv = String(app.exec || "").split(/\s+/).filter((a) => a !== "");
    while (argv.length && argv[0].indexOf("=") >= 0) argv.shift();
    if (argv.length && argv.slice(1).every((a) => a.charAt(0) === "-" && !/^(-e$|--app(-id)?(=|$))/.test(a)))
        add(argv[0].replace(/["']/g, "").split("/").pop());
    return keys;
}

// A private browser window keeps the title it was created with. One opened straight to a page is created with the page's title and
// cannot be told apart.
function isPrivate(initialTitle) { return /^New (private|incognito) (tab|window)\b/i.test(String(initialTitle || "")); }

// `hyprctl clients -j` -> the windows normal search may show: mapped, not on a special workspace, not private; most recently used first.
function usable(clients) {
    const out = [];
    for (const c of clients || []) {
        const ws = String((c.workspace && c.workspace.name) || "");
        if (c.mapped === false || !c.address || ws.indexOf("special") === 0 || isPrivate(c.initialTitle)) continue;
        out.push({ address: c.address, cls: c.class || "", initCls: c.initialClass || "", title: String(c.title || ""),
                   ws: ws, wsLabel: ws === "10" ? "D" : ws, focus: c.focusHistoryID });
    }
    return out.sort((a, b) => a.focus - b.focus);
}

function owns(keys, w) { return keys.indexOf(w.cls.toLowerCase()) >= 0 || keys.indexOf(w.initCls.toLowerCase()) >= 0; }
function windowsFor(keys, wins) { return wins.filter((w) => owns(keys, w)); }

// Windows listed on their own below the apps: a window whose app is already listed shows only as that app's count, unless the query
// matched the window's title and not the app's name.
function titleRows(query, wins, apps, max) {
    const q = String(query || "").trim().toLowerCase();
    const out = [];
    if (!q) return out;
    for (const w of wins) {
        if (out.length >= max) break;
        const titleHit = w.title.toLowerCase().indexOf(q) >= 0;
        if (!titleHit && w.cls.toLowerCase().indexOf(q) < 0) continue;
        const owners = apps.filter((a) => owns(a.keys, w));
        if (owners.length && (!titleHit || owners.some((a) => a.name.toLowerCase().indexOf(q) >= 0))) continue;
        out.push(w);
    }
    return out;
}

// Result rows on show: one in the calculator; else up to 2 with nothing typed, up to 4 while typing, with an app's windows open or in file mode.
function panelRows(count, o) {
    if (o.preview) return 2;
    if (o.emptyClip) return 1;
    if (o.calc) return Math.min(count, 1);
    return Math.min(count, (o.typed || o.expanded || o.file || o.note) ? 4 : 2);
}
// Panel height for that many rows; with none it wraps the search line.
function panelH(rows) { return rows > 0 ? 72 + 22 * rows : 54; }
