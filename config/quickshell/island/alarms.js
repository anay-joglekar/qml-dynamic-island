.pragma library

// The alarms' sums (island/AlarmState.qml). An alarm: { id, h, m (24-hour), days (bits, Monday = 1 ... Sunday = 64;
// 0 rings once), label, on, next (ms, 0: none), snooze (ms, 0: not snoozed), snoozes (times it snoozed itself) }.

var NAMES = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

function bit(date) { return 1 << ((date.getDay() + 6) % 7); }

// the first time after `now` that h:m falls on one of the days (any day when none is set). Built from calendar dates, so
// a clock change does not shift it
function nextAt(a, now) {
    const n = new Date(now);
    for (let i = 0; i <= 8; i++) {
        const c = new Date(n.getFullYear(), n.getMonth(), n.getDate() + i, a.h, a.m, 0, 0);
        if (c.getTime() > now && (!a.days || (a.days & bit(c)))) return c.getTime();
    }
    return 0;
}

function daysText(days) {
    if (!days) return "Once";
    if (days === 127) return "Every day";
    if (days === 31) return "Weekdays";
    if (days === 96) return "Weekends";
    return NAMES.filter((x, i) => days & (1 << i)).join(", ");
}

function pad(n) { return (n < 10 ? "0" : "") + n; }
function hour12(h) { return h % 12 === 0 ? 12 : h % 12; }
function clock(h, m) { return { time: hour12(h) + ":" + pad(m), ap: h < 12 ? "AM" : "PM" }; }
function clockText(ms) { const d = new Date(ms); const c = clock(d.getHours(), d.getMinutes()); return c.time + " " + c.ap; }

// "in 7 h 20 min": whole minutes, rounded up, so it never says less than what is left
function until(ms) {
    const min = Math.ceil(ms / 60000);
    if (ms <= 60000) return "in under a minute";
    if (min < 60) return "in " + min + " min";
    const h = Math.floor(min / 60), r = min % 60;
    if (h < 24) return "in " + h + " h" + (r ? " " + r + " min" : "");
    const d = Math.floor(h / 24), rh = h % 24;
    return "in " + d + (d === 1 ? " day" : " days") + (rh ? " " + rh + " h" : "");
}

// when it rings next, snooze or not (0: it will not)
function dueAt(a) {
    if (!a.on) return 0;
    if (a.snooze && a.next) return Math.min(a.snooze, a.next);
    return a.snooze || a.next || 0;
}
function soonest(list) { return list.reduce((best, a) => { const t = dueAt(a); return t && (!best || t < best) ? t : best; }, 0); }

function sorted(list) { return list.slice().sort((a, b) => a.h - b.h || a.m - b.m || a.id - b.id); }

// what was read from the file, made whole; an alarm that is on but has no time gets one
function clean(list, now) {
    const out = [];
    (Array.isArray(list) ? list : []).forEach((a) => {
        if (!a || !(a.h >= 0 && a.h < 24) || !(a.m >= 0 && a.m < 60)) return;
        const c = { id: a.id || now + out.length, h: Math.floor(a.h), m: Math.floor(a.m), days: (a.days | 0) & 127,
                    label: String(a.label || ""), on: !!a.on, next: +a.next || 0, snooze: +a.snooze || 0, snoozes: a.snoozes | 0 };
        if (c.on && !c.next && !c.snooze) c.next = nextAt(c, now);
        out.push(c);
    });
    return sorted(out);
}

// What is due at `now`: -> { list, ring: [ids], missed: [alarms], changed }. One that came due more than `grace` ago
// (the laptop slept through it) is missed, not rung. A repeating alarm moves to its next day, a one-time one goes off
function due(list, now, grace) {
    const ring = [], missed = [];
    let changed = false;
    const out = list.map((a) => {
        if (!a.on) return a;
        const snoozed = a.snooze > 0 && now >= a.snooze, regular = a.next > 0 && now >= a.next;
        if (!snoozed && !regular) return a;
        changed = true;
        const at = Math.max(snoozed ? a.snooze : 0, regular ? a.next : 0);
        const c = Object.assign({}, a);
        if (snoozed) c.snooze = 0;
        if (regular) c.next = a.days ? nextAt(a, now) : 0;
        if (!c.next && !c.snooze) c.on = false;
        if (now - at <= grace) ring.push(a.id);
        else { missed.push(Object.assign({ at: at }, a)); c.snoozes = 0; }
        return c;
    });
    return { list: out, ring: ring, missed: missed, changed: changed };
}

// Typing digits into the time. `part` "h" (1 to 12) or "m" (0 to 59), `buf` the digit already typed there, `value` what
// the part shows -> { value, buf, done (move to the next part), carry (the digit belongs to the next part) }.
// So 730 reads 7:30, 1230 reads 12:30 and 0645 reads 6:45
function typeDigit(part, buf, d, value) {
    if (part === "h") {
        if (buf === "") {
            if (d >= 2) return { value: d, buf: "", done: true, carry: false };
            return { value: d === 1 ? 1 : value, buf: String(d), done: false, carry: false };
        }
        const two = Number(buf) * 10 + d;
        if (two >= 1 && two <= 12) return { value: two, buf: "", done: true, carry: false };
        if (buf === "1") return { value: 1, buf: "", done: true, carry: true };
        return { value: value, buf: buf, done: false, carry: false };      // "00": still waiting
    }
    if (buf === "") return d > 5 ? { value: d, buf: "", done: true, carry: false } : { value: d, buf: String(d), done: false, carry: false };
    return { value: Number(buf) * 10 + d, buf: "", done: true, carry: false };
}

// ── the dial: a day round a circle, noon at the top and midnight at the bottom; times in minutes of the day ──
function angle(min) { return ((min / 4 + 180) % 360 + 360) % 360; }                       // degrees clockwise from the top
function apart(a, b) { return (((a - b + 720) % 1440) + 1440) % 1440 - 720; }              // a from b, the short way round
// how far `min` lies on the way clockwise from `from` to `to`: 0..1, or -1 when it is not on the way
function along(min, from, to) {
    const span = (((to - from) % 1440) + 1440) % 1440, d = (((min - from) % 1440) + 1440) % 1440;
    return span > 0 && d <= span ? d / span : -1;
}
// the time under a point (dx right, dy down of the dial's centre), to the nearest `snap` minutes
function minuteAt(dx, dy, snap) {
    const deg = Math.atan2(dx, -dy) * 180 / Math.PI;
    const min = ((((deg - 180) % 360) + 360) % 360) * 4;
    return (Math.round(min / snap) * snap) % 1440;
}
function minuteOf(ms) { const d = new Date(ms); return d.getHours() * 60 + d.getMinutes(); }
