.pragma library

// Pure text-edit steps for the shell's typing fields. A field is a string, a "select all" flag and, where the field has one, a cursor
// (an index into the string; without one the cursor is always at the end).
// apply(text, all, action, arg, cur) -> { text, all, cur }. With all set, typing and the delete keys replace everything, and the arrow
// keys leave the selection for the start or the end.
function oneLine(s) { return String(s).split(/\r?\n/)[0].replace(/\t/g, " "); }
function wordLeft(t, cur) {
    let i = cur;
    while (i > 0 && /\s/.test(t[i - 1])) i--;
    while (i > 0 && !/\s/.test(t[i - 1])) i--;
    return i;
}
function wordRight(t, cur) {
    let i = cur;
    while (i < t.length && /\s/.test(t[i])) i++;
    while (i < t.length && !/\s/.test(t[i])) i++;
    return i;
}
function apply(text, all, action, arg, cur) {
    const n = text.length;
    const c = (cur === undefined || cur < 0 || cur > n) ? n : cur;
    const out = (t, k) => ({ text: t, all: false, cur: k });
    switch (action) {
    case "selectAll":  return { text: text, all: text !== "", cur: n };
    case "clear":      return out("", 0);
    case "delWord": {  if (all) return out("", 0); const j = wordLeft(text, c); return out(text.slice(0, j) + text.slice(c), j); }
    case "backspace":  if (all) return out("", 0); return c === 0 ? out(text, 0) : out(text.slice(0, c - 1) + text.slice(c), c - 1);
    case "delete":     if (all) return out("", 0); return out(text.slice(0, c) + text.slice(c + 1), c);
    case "insert": {   const s = oneLine(arg || ""); if (all) return out(s, s.length); return out(text.slice(0, c) + s + text.slice(c), c + s.length); }
    case "left":       return out(text, all ? 0 : Math.max(0, c - 1));
    case "right":      return out(text, all ? n : Math.min(n, c + 1));
    case "wordLeft":   return out(text, all ? 0 : wordLeft(text, c));
    case "wordRight":  return out(text, all ? n : wordRight(text, c));
    case "home":       return out(text, 0);
    case "end":        return out(text, n);
    }
    return { text: text, all: all, cur: c };
}
