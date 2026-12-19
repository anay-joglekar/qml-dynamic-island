.pragma library

// The system tray as Super+Space rows. The tray protocol has no "close": an app is closed by running the Quit / Exit entry of its own
// menu, and one without such an entry cannot be closed from here.

// menu labels carry keyboard mnemonics ("_Quit", "E&xit"; a doubled mark is a literal one) and some apps wrap them in invisible
// text-direction marks
function label(text) {
    return String(text || "").replace(/[\u200e\u200f\u202a-\u202e\u2066-\u2069]/g, "").replace(/([_&])\1|[_&]/g, (m, d) => d || "").trim();
}

function isQuit(text) {
    const s = label(text);
    return /^(quit|exit)( .{1,30})?$/i.test(s) && !/full ?screen|\bmode\b|without/i.test(s);
}

// list: [{ key, id, name, icon, tip, loaded, onlyMenu, entries: [{ label, i }] }] -> result rows, with the expanded item's menu under it
function rows(list, query, expandedKey) {
    const q = String(query || "").trim().toLowerCase();
    const out = [];
    for (const it of list) {
        if (q && it.name.toLowerCase().indexOf(q) < 0 && it.id.toLowerCase().indexOf(q) < 0) continue;
        const canQuit = it.entries.some((e) => isQuit(e.label));
        const tip = it.tip && it.tip !== it.name ? it.tip.trim().replace(/\s*\n\s*/g, " · ") : "";
        out.push({ type: "tray", name: it.name, icon: it.icon, trayKey: it.key, canQuit: canQuit, onlyMenu: it.onlyMenu,
                   menuSize: it.entries.length, sub: it.loaded && !canQuit ? "no Quit option" : tip });
        if (expandedKey !== "tray\n" + it.key) continue;
        for (const e of it.entries)
            out.push({ type: "traymenu", child: true, name: e.label, icon: it.icon, trayKey: it.key, entryIndex: e.i, sub: "" });
    }
    return out;
}
