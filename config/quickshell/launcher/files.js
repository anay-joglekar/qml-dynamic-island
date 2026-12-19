.pragma library

// File mode of the search: how the query reads, and how listings become rows. Folders open in place (a tree).

function short(path, home) {
    const p = String(path);
    return p === home || p.indexOf(home + "/") === 0 ? "~" + p.slice(home.length) : p;
}

function parent(path) {
    const s = String(path).replace(/\/+$/, "");
    const i = s.lastIndexOf("/");
    return i > 0 ? s.slice(0, i) : "/";
}

// `path` is `top` or somewhere inside it
function under(path, top) { return path === top || String(path).indexOf(String(top).replace(/\/+$/, "") + "/") === 0; }
// the rows of a list that are not `path` or inside it
function without(list, path) { return (list || []).filter((x) => !under(x.path, path)); }

function base(path) { return String(path).replace(/\/+$/, "").split("/").pop() || "/"; }
// `path` once the entry at `from` is at `to` (renamed or moved): itself or anything inside it follows
function repath(path, from, to) { return under(path, from) ? to + String(path).slice(String(from).length) : path; }
// a list of { name, path } after that: the entry itself takes its new name
function follow(list, from, to) {
    return (list || []).map((x) => !under(x.path, from) ? x
        : Object.assign({}, x, { path: repath(x.path, from, to), name: x.path === from ? base(to) : x.name }));
}
// a tree key (its chain of folders, the first behind a "/" or "?" for a folder view or a search) after that
function rekey(key, from, to) {
    return String(key).split("\n").map((s) => {
        const k = /^(\?|\/(?=\/))/.test(s) ? 1 : 0;
        return s.slice(0, k) + repath(s.slice(k), from, to);
    }).join("\n");
}
// folders first, then by name, as files.py lists them
function sorted(entries) {
    const n = (e) => e.name.toLowerCase();
    return entries.slice().sort((a, b) => (b.isDir - a.isDir) || (n(a) < n(b) ? -1 : n(a) > n(b) ? 1 : 0));
}

// where a search result lives, short: "~" or the drive's name for its start, the middle dropped when long
function where(folder, home, roots) {
    let s = short(folder, home);
    if (s === String(folder)) {
        const r = roots.find((x) => x.sub && x.path !== "/" && (folder === x.path || String(folder).indexOf(x.path + "/") === 0));
        if (r) s = r.name + String(folder).slice(r.path.length);
    }
    const p = s.split("/");
    return p.length > 4 ? [p[0], "…"].concat(p.slice(-2)).join("/") : s;
}

// a pasted path may come quoted or as a file:// link
function unwrap(q) {
    let s = q;
    if (s.length > 1 && (s.charAt(0) === '"' || s.charAt(0) === "'") && s.charAt(s.length - 1) === s.charAt(0) && /^(\/|~|file:\/\/)/.test(s.slice(1)))
        s = s.slice(1, -1).trim();
    if (s.indexOf("file://") !== 0) return s;
    try { return decodeURIComponent(s.slice(7)); } catch (e) { return s.slice(7); }
}

// "" -> the tree; a query starting "/" or "~" is a path (that folder, filtered by what follows the last "/"); anything else searches
function readQuery(query, home) {
    const q = unwrap(String(query || "").trim());
    if (!q) return { kind: "tree" };
    if (q.charAt(0) !== "/" && q.charAt(0) !== "~") return { kind: "search", q: q };
    if (q === "~") return { kind: "folder", base: home, frag: "" };
    const abs = q.charAt(0) === "~" ? home + "/" + q.slice(1).replace(/^\/+/, "") : q;
    const i = abs.lastIndexOf("/");
    return { kind: "folder", base: i <= 0 ? "/" : abs.slice(0, i), frag: abs.slice(i + 1) };
}

// names starting with the fragment first, then containing it, then having its letters in order
function filterNames(entries, frag) {
    const f = String(frag).toLowerCase();
    if (!f) return entries;
    const rank = (name) => {
        const n = name.toLowerCase();
        if (n === f) return -1;
        if (n.indexOf(f) === 0) return 0;
        if (n.indexOf(f) > 0) return 1;
        let j = 0;
        for (let i = 0; i < n.length && j < f.length; i++) if (n.charAt(i) === f.charAt(j)) j++;
        return j === f.length ? 2 : 3;
    };
    return entries.map((e, i) => [rank(e.name), i, e]).filter((x) => x[0] < 3).sort((a, b) => a[0] - b[0] || a[1] - b[1]).map((x) => x[2]);
}

function note(text, depth, key) {
    return { type: "filenote", name: text, path: "", isDir: false, sub: "", depth: depth, child: depth > 0, treeKey: key + "\nnote", parentKey: key };
}

// items and whatever is open under them. A row's key is its chain of folders, so one folder shown in two places opens separately.
function walk(out, items, depth, parentKey, prefix, st) {
    for (const it of items) {
        const key = parentKey ? parentKey + "\n" + it.path : prefix + it.path;
        const open = !!it.isDir && !!st.open[key];
        out.rows.push({ type: it.type || "file", name: it.name, path: it.path, isDir: !!it.isDir, sub: it.sub || "", dev: it.dev || "",
                        pinned: !!it.pinned, depth: depth, child: depth > 0, open: open, treeKey: key, parentKey: parentKey });
        if (!open) continue;
        const list = it.type === "filegroup" ? { entries: st.recents, more: 0, error: "" } : st.kids[it.path];
        if (!list) { out.missing.push(it.path); continue; }
        if (list.error) out.rows.push(note(list.error, depth + 1, key));
        else if (!list.entries.length) out.rows.push(note("empty", depth + 1, key));
        else walk(out, list.entries.map((e) => ({ name: e.name, path: e.path, isDir: e.isDir })), depth + 1, key, prefix, st);
        if (list.more) out.rows.push(note(list.more + " more, type the path to find them", depth + 1, key));
    }
}

// pin the file or folder of a row, or unpin it if it is pinned -> the new pin list
function togglePin(pins, row) {
    const rest = pins.filter((p) => p.path !== row.path);
    return rest.length < pins.length ? rest : rest.concat([{ name: row.name, path: row.path, isDir: !!row.isDir }]);
}

// st: { home, pins, roots, recents, open: {key: true}, kids: {path: {entries, more, error}}, hits, pickRow: a row to put first, or null }
// -> { rows, missing: folders that still need listing }
function build(req, st) {
    const out = { rows: [], missing: [] };
    if (req.kind === "tree" && st.scope) {      // looking for a note to pin: the vault's own folder is the tree
        const list = st.kids[st.scope];
        if (!list) out.missing.push(st.scope);
        else if (list.error) out.rows.push(note(list.error, 0, "/"));
        else walk(out, list.entries.map((e) => ({ name: e.name, path: e.path, isDir: e.isDir })), 0, "", "", st);
    } else if (req.kind === "tree") {
        const pins = (st.pins || []).map((p) => ({ name: p.name, path: p.path, isDir: !!p.isDir, pinned: true }));
        const top = st.roots.filter((r) => !pins.some((p) => p.path === r.path));     // a pinned place is listed once
        const afterHome = top.findIndex((r) => r.path === st.home) + 1;
        if (st.recents.length) top.splice(afterHome, 0, { type: "filegroup", name: "Recent", path: "recent:", isDir: true });
        walk(out, pins.concat(top), 0, "", "", st);
    } else if (req.kind === "folder") {
        const list = st.kids[req.base];
        if (!list) out.missing.push(req.base);
        else if (list.error) out.rows.push(note(list.error, 0, "/"));
        else walk(out, filterNames(list.entries, req.frag).map((e) => ({ name: e.name, path: e.path, isDir: e.isDir })), 0, "", "/", st);
    } else {
        walk(out, st.hits.map((h) => ({ name: h.name, path: h.path, isDir: h.isDir, sub: where(parent(h.path), st.home, st.roots) })), 0, "", "?", st);
    }
    if (st.scope) {       // pinning: folders and Markdown files only, those already pinned marked
        const pinned = {};
        (st.pins || []).forEach((p) => { pinned[p.path] = true; });
        out.rows = out.rows.filter((r) => r.type !== "file" || r.isDir || /\.md$/i.test(r.path))
            .map((r) => Object.assign(r, { pinned: !!pinned[r.path] }));
    }
    if (st.pickRow) {     // choosing a place for a quick note: the typed path or the folder on show, first
        if (!st.pickRow.isDir) out.rows = out.rows.filter((r) => r.path !== st.pickRow.path);
        out.rows.unshift(Object.assign({ type: "pick", sub: "", depth: 0, child: false, open: false, pinned: false, dev: "", treeKey: "!pick", parentKey: "" }, st.pickRow));
    }
    return out;
}

// Shift+Enter on row i: open or close a folder; on anything inside an open folder that is not one, close that folder.
// -> { key, open } or null (a top-level file: the caller opens its folder outside)
function toggleAt(rows, i) {
    const r = rows[i];
    if (!r || r.type === "pick") return null;
    if (r.isDir) return { key: r.treeKey, open: !r.open };
    if (r.parentKey && rows.some((x) => x.treeKey === r.parentKey)) return { key: r.parentKey, open: false };
    return null;
}

// Ctrl+Backspace on row i, one branch at a time: the row's own folder if it is open, else the open folder holding it ("" if neither)
function branchOf(rows, i) {
    const r = rows[i];
    if (!r) return "";
    if (r.open) return r.treeKey;
    return r.parentKey && rows.some((x) => x.treeKey === r.parentKey) ? r.parentKey : "";
}

// Ctrl+Backspace in a typed path: drop the name before the cursor, back to the "/" in front of it -> { text, cursor },
// or null when the text is not a path (the text field deletes a word, as ever)
function cutSegment(text, cursor) {
    const t = String(text);
    if (!/^[\/~]/.test(t) || cursor <= 0) return null;
    const head = t.slice(0, cursor).replace(/\/+$/, "");
    const kept = head.slice(0, head.lastIndexOf("/") + 1);
    return { text: kept + t.slice(cursor), cursor: kept.length };
}

// going up from the folder view of `base`: the folder to show ("" for the tree) and the entry to select there. `tops` are
// the places the tree starts from: above one of them is the tree.
function upFrom(base, tops) { return { dir: base === "/" || tops.indexOf(base) >= 0 ? "" : parent(base), pick: base }; }

function indexOfKey(rows, key) { return rows.findIndex((r) => r.treeKey === key); }

// the last row to bring into view after a folder opened: its children, as far as a page of `page` rows allows
function lastBelow(rows, key, page) {
    const i = indexOfKey(rows, key);
    if (i < 0) return -1;
    let n = 0;
    while (i + n + 1 < rows.length && rows[i + n + 1].depth > rows[i].depth) n++;
    return i + Math.min(n, page - 1);
}
