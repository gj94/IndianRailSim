// Plans trains into a day: each train gets the best path there is between the trains already
// laid down (docs/whole-map/planner.md). A path is a row of runs from stand to stand; a run may
// leave only at moments when every signal, single line, junction and road it needs is free, and
// a search over (station, road, moment) finds the cheapest whole journey: least time on the way,
// stands only where a railway would book them, being passed and meeting where that is wanted.
import { readFileSync } from 'node:fs';
import { BOOK, RANK } from './settings.mjs';
// 'station way kind' -> seconds, written by tools/measure_platform_stays.gd --table=.
const STAYS = JSON.parse(readFileSync(new URL('./stays.json', import.meta.url), 'utf8')).seconds;

const Q = 6; // seconds of a slot
const INF = 1e9;

export class Day {
  constructor(w, runs) {
    this.w = w; this.runs = runs; this.plans = new Map(); this.count = 0;
    const lists = n => Array.from({ length: n }, () => []);
    this.road = lists(w.roads.length); this.sec = lists(w.sectionNames.length); this.sig = lists(w.signalNames.length); this.throat = lists(w.stations.length * 2);
    this.foul = lists(w.foulNames.length * 2); this.wide = []; // (the second: which trains, by their number, are wide)
    this.change = lists(w.stations.length); // rakes that stand before their journey or after it, where no road is spare
    this.leg = new Map();  // "from*4096+to" -> [{en, ex, vb, rank, id}]
    this.through = new Map(); // same key -> [{arr, dep, rank, id}] at `from`, before the leg
    this.stats = { solves: 0, seconds: 0 };
  }
  key(a, b) { return a * 4096 + b; }
  // Two trains worked by one rake that stays on its platform between them (`forms` in the catalogue, sim/turnround.gd): tr.next goes out from
  // where tr came in, no sooner than its turn. The plans of the two, or undefined where the other is not laid down.
  before1(tr) { return tr.prev && this.plans.get(tr.prev.index); }
  after1(tr) { return tr.next && this.plans.get(tr.next.index); }
  // The trains whose stands are no hindrance to tr: those of its own rake.
  own1(tr, id) { return (tr.prev !== undefined && tr.prev.index === id) || (tr.next !== undefined && tr.next.index === id); }
  // How long an ending train's rake stays: until the next one of the rake goes, if there is one.
  stays(tr, arr) {
    if (!tr.next) return this.after(tr);
    const q = this.after1(tr); if (q) return Math.max(BOOK.turnForms, q.stands[0].dep - arr);
    return Math.max(BOOK.turnForms, Math.min(BOOK.turnLongest, this.wanted(tr.next, this.shape(tr.next).base) - arr)) + 60;
  }
  // Until when a rake that comes onto a road at a time can stay there, for the trains laid down now.
  freeUntil(tr, r, since, soft) {
    let t = Infinity;
    for (const o of this.road[r]) if (o.id !== tr.index && !this.own1(tr, o.id) && !(soft && soft[o.id]) && o.b + BOOK.roadGap > since) t = Math.min(t, o.a - BOOK.roadGap);
    return t;
  }
  list(map, key) { let l = map.get(key); if (!l) map.set(key, l = []); return l; }

  // --- laying a plan down and taking it up ---
  entries(tr, p) {
    const out = [], id = tr.index, vb = tr.cls === 'vb', rank = tr.rank, N = tr.nodes, L = this.runs;
    const add = (list, e) => { e.id = id; out.push([list, e]); return e; };
    const arr = new Array(N.length), dep = new Array(N.length);
    p.stands.forEach((s, x) => {
      const r = p.runs[x], before = p.runs[x - 1];
      arr[s.k] = s.arr; dep[s.k] = s.dep;
      const rake = x === 0 && this.before1(tr);
      const from = rake ? rake.stands.at(-1).arr : before ? Math.min(before.at + before.run.roadIn, s.arr - this.approach(tr, s.k)) : tr.entry ? s.arr - 90 : s.dep - s.lead;
      // Standing, it shuts the places its length covers; the other side of each must be empty all the while.
      const until = r ? r.at + r.run.clear : tr.exit ? s.dep + 60 : s.arr + this.stays(tr, s.arr);
      for (const f of this.standsOn(tr, s.k, s.road)) add(this.foul[f], { a: from, b: until, at: f, against: this.foul[f ^ 1] });
      if (r) for (const q of r.run.foul) add(this.foul[q.at], { a: r.at + q.in, b: r.at + q.out, at: q.at, against: this.foul[q.at ^ 1] });
      const e = add(this.road[s.road], { a: from, b: until, stand: true });
      if (x === 0 && !tr.entry) { e.early = rake ? from : s.dep - this.before(N[0], true, tr.light); e.goes = s.dep; } else e.tight = this.tight(tr, s.k);
      if (this.oneChange(N[s.k].st, tr, s.k)) { if (x === 0 && !tr.entry) add(this.change[N[s.k].st], { a: from, b: s.dep, change: true }); if (!r && !tr.exit) add(this.change[N[s.k].st], { a: s.arr, b: s.arr + this.stays(tr, s.arr), change: true }); }
      if (!r) return;
      const { run, at } = r;
      for (const q of run.pass) add(this.road[q.road], { a: at + q.in, b: at + q.out });
      for (const q of run.sec) add(this.sec[q.sec], { a: at + q.enter, b: at + q.exit, path: q.path, autos: q.autos });
      for (const q of run.sig) add(this.sig[q.id], { a: at + q.sight, b: at + q.clear });
      for (const q of run.throat) add(this.throat[q.side], { a: at + q.enter, b: at + q.leave, path: q.path });
      for (let k = s.k; k < s.k + run.span; k++) {
        const en = at + run.marks[k - s.k], ex = at + run.marks[k + 1 - s.k];
        { const e = add(this.list(this.leg, this.key(N[k].st, N[k + 1].st)), { a: en, b: ex, vb, rank, stood: k === s.k && this.stops(tr, k), stands: k === s.k + run.span - 1 && this.stops(tr, k + 1) }); if (this.onlySingle(N[k].st, N[k + 1].st)) e.other = this.list(this.leg, this.key(N[k + 1].st, N[k].st)); }
        if (k > s.k) { arr[k] = en; dep[k] = en; }
      }
    });
    for (let k = 0; k < N.length - 1; k++) if (arr[k] !== undefined && dep[k] !== undefined) add(this.list(this.through, this.key(N[k].st, N[k + 1].st)), { arr: k === 0 && !tr.entry ? Infinity : arr[k], dep: dep[k], rank });
    if (tr.entry) { const s = p.stands[0]; this.portal(tr.entry, s.arr - tr.entry.secs, s.arr, vb, rank, add); }
    if (tr.exit) { const s = p.stands.at(-1); this.portal(tr.exit, s.dep, s.dep + tr.exit.secs, vb, rank, add); }
    return out;
  }
  portal(leg, en, ex, vb, rank, add) {
    const out = 4000 + leg.station, st = leg.station;
    add(this.list(this.leg, leg.into ? this.key(out, st) : this.key(st, out)), { a: en, b: ex, vb, rank });
  }
  // A place where two trains touch only if one of them is wide.
  apart(at, tr, id) { return this.w.foulWide[at >> 1] && !tr.t?.wide && !this.wide[id]; }
  lay(tr, p) {
    this.wide[tr.index] = !!tr.t.wide;
    this.note(tr, p); this.plans.set(tr.index, p); this.count++;
    // How long a rake stands hangs on the trains before and after it: what is noted for those is made anew.
    for (const o of [tr.prev, tr.next]) { const q = o && this.plans.get(o.index); if (q) { this.erase(q); this.note(o, q); } }
  }
  note(tr, p) {
    p.entries = this.entries(tr, p);
    for (const [list, e] of p.entries) { let i = list.length; while (i > 0 && list[i - 1].a > e.a) i--; list.splice(i, 0, e); }
  }
  erase(p) { for (const [list, e] of p.entries) list.splice(list.indexOf(e), 1); }
  lift(tr) {
    const p = this.plans.get(tr.index); if (!p) return null;
    this.erase(p);
    this.plans.delete(tr.index); this.count--;
    return p;
  }
  // The trains a plan would run into (for making room).
  against(tr, p) {
    const out = new Set(), vb = tr.cls === 'vb';
    for (const [list, e] of this.entries(tr, p)) {
      for (const o of list) if (o.id !== tr.index && !this.own1(tr, o.id) && this.clash(list, e, o, vb)) out.add(o.id);
      if (e.against) for (const o of e.against) if (o.id !== tr.index && !this.own1(tr, o.id) && !this.apart(e.at, tr, o.id) && e.a < o.b + BOOK.foulMargin && o.a < e.b + BOOK.foulMargin) out.add(o.id);
      if (e.other) for (const o of e.other) if (o.id !== tr.index && e.a < o.b + BOOK.crossing - .01 && o.a < e.b + BOOK.crossing - .01) out.add(o.id);
    }
    return out;
  }
  // The trains that share line with a plan within `secs` of it, nearest first.
  beside(tr, p, secs) {
    const near = new Map();
    for (const [list, e] of this.entries(tr, p)) if (e.rank !== undefined && e.arr === undefined) for (const o of list) if (o.id !== tr.index) { const g = Math.min(Math.abs(o.a - e.a), Math.abs(o.b - e.b)); if (g < secs) near.set(o.id, Math.min(near.get(o.id) ?? Infinity, g)); }
    return [...near].sort((a, b) => a[1] - b[1] || a[0] - b[0]).map(x => x[0]);
  }
  where(tr, p, other) {
    for (const [list, e] of this.entries(tr, p)) for (const o of list) if (o.id === other && this.clash(list, e, o, tr.cls === 'vb')) { const of = (all, names) => { const i = all.indexOf(list); return i >= 0 ? names(i) : null; }; return (of(this.road, i => this.w.roads[i].id) ?? of(this.sec, i => this.w.sectionNames[i]) ?? of(this.sig, i => this.w.signalNames[i]) ?? of(this.throat, i => this.w.stations[i >> 1].code + ' ends') ?? 'line') + ' ' + [e.a, e.b, o.a, o.b].map(x => Math.round(x)).join(' '); }
    return '';
  }
  clash(list, e, o, vb) {
    if (e.against) return false; // two trains one behind the other on the same track: the signals see to them
    if (e.change) return e.a < o.b && o.a < e.b;
    if (e.stand !== undefined || o.stand !== undefined || (e.path === undefined && e.rank === undefined && this.roadLists().has(list))) return (o.tight && e.early !== undefined ? e.early : e.a) < o.b + BOOK.roadGap && (e.tight && o.early !== undefined ? o.early : o.a) < e.b + BOOK.roadGap;
    if (e.autos !== undefined) { const m = this.runs.meet(e.path, o.path); const g = m === 2 ? BOOK.meetMargin : m === 1 && e.autos === 0 ? BOOK.followMargin : -1; return g >= 0 && e.a < o.b + g && o.a < e.b + g; }
    if (e.path !== undefined) return this.runs.meet(e.path, o.path) > 0 && e.a < o.b + BOOK.throatMargin && o.a < e.b + BOOK.throatMargin;
    if (e.arr !== undefined) return false;
    if (e.rank !== undefined) { return !(e.a >= o.a + this.gapIn(o, e) - .01 && e.b >= o.b + this.gapOut(o, e) - .01) && !(e.a <= o.a - this.gapIn(e, o) + .01 && e.b <= o.b - this.gapOut(e, o) + .01); }
    return e.a < o.b + BOOK.signalMargin && o.a < e.b + BOOK.signalMargin;
  }
  roadLists() { return this._roads ??= new Set(this.road); }

  // Which departure slots lo..hi of a run are shut by the trains laid down (1), as a count.
  // Seconds between two trains the same way where the leg begins and where it ends: less for one that
  // starts from a stand after the other, and for one that comes to a stand before the other passes it.
  gapIn(front, rear) { return rear.vb && !front.vb ? BOOK.vbGap : rear.stood ? BOOK.behindGap : BOOK.gap; }
  gapOut(front, rear) { return rear.vb && !front.vb ? BOOK.vbGap : front.stands ? BOOK.beforeGap : BOOK.gap; }
  // Whether nothing but single line joins two stations: a train leaves for it only once the one that
  // came the other way is in.
  onlySingle(a, b) {
    this._only ??= new Map(); const key = this.key(a, b); let v = this._only.get(key);
    if (v === undefined) {
      let any = false, open = false;
      for (const r of this.w.stations[a].roadIds) for (const out of this.w.roads[r].out) for (const l of out ?? []) if (this.w.roads[l.to].at === b) { any = true; if (!l.edges.some(e => this.w.sectionOf[e] >= 0)) open = true; }
      this._only.set(key, v = any && !open);
    }
    return v;
  }
  shut(tr, run, from, lo, hi, soft = null) {
    const n = hi - lo + 1, d = new Int32Array(n + 1), vb = tr.cls === 'vb', L = this.runs, N = tr.nodes;
    // No departure strictly between x and y seconds.
    const bar = (x, y) => { let i = Math.floor(x / Q + 1e-6) + 1 - lo, j = Math.ceil(y / Q - 1e-6) - 1 - lo; if (j < 0 || i >= n || j < i) return; if (i < 0) i = 0; if (j >= n) j = n - 1; d[i]++; d[j + 1]--; };
    const t0 = lo * Q, t1 = hi * Q;
    // Trains that may be moved for this one cost something to run into, instead of being in the way.
    const price = soft ? (this._price = this._price && this._price.length > n ? this._price.fill(0) : new Float32Array(n + 4000)) : null;
    const pay = (x, y, c) => { let i = Math.floor(x / Q + 1e-6) + 1 - lo, j = Math.ceil(y / Q - 1e-6) - 1 - lo; if (j < 0 || i >= n || j < i) return; if (i < 0) i = 0; if (j >= n) j = n - 1; price[i] += c; price[j + 1] -= c; };
    // The lists stand in the order of their starts: nothing before `first` can still be there.
    const first = (list, from) => { let a = 0, b = list.length; from -= 7200; while (a < b) { const m = (a + b) >> 1; if (list[m].a < from) a = m + 1; else b = m; } return a; };
    let list, y, o;
    for (const q of run.pass) for (list = this.road[q.road], y = first(list, t0 + q.in); y < list.length; y++) { o = list[y]; if (o.a > t1 + q.out + 9e3) break; if (soft && soft[o.id]) continue; bar(o.a - BOOK.roadGap - q.out, o.b + BOOK.roadGap - q.in); }
    for (const q of run.sig) { const g = BOOK.signalMargin; for (list = this.sig[q.id], y = first(list, t0 + q.sight); y < list.length; y++) { o = list[y]; if (o.a - g > t1 + q.clear) break; if (soft && soft[o.id]) continue; bar(o.a - g - q.clear, o.b + g - q.sight); } }
    for (const q of run.sec) for (list = this.sec[q.sec], y = first(list, t0 + q.enter); y < list.length; y++) { o = list[y];
      if (o.a > t1 + q.exit + 600) break;
      const m = L.meet(q.path, o.path); if (m === 0) continue;
      const g = m === 2 ? BOOK.meetMargin : q.autos === 0 ? BOOK.followMargin : -1;
      if (g < 0) continue;
      if (soft && soft[o.id]) pay(o.a - g - q.exit, o.b + g - q.enter, soft[o.id]); else bar(o.a - g - q.exit, o.b + g - q.enter);
    }
    for (const q of run.foul) for (list = this.foul[q.at ^ 1], y = first(list, t0 + q.in); y < list.length; y++) { o = list[y]; if (o.a > t1 + q.out + 9e3) break; if ((soft && soft[o.id]) || this.apart(q.at, tr, o.id)) continue; bar(o.a - BOOK.foulMargin - q.out, o.b + BOOK.foulMargin - q.in); }
    for (const q of run.throat) for (list = this.throat[q.side], y = first(list, t0 + q.enter); y < list.length; y++) { o = list[y]; if (o.a > t1 + q.leave + 600) break; if (soft && soft[o.id]) continue; if (L.meet(q.path, o.path)) bar(o.a - BOOK.throatMargin - q.leave, o.b + BOOK.throatMargin - q.enter); }
    for (let k = from; k < from + run.span; k++) {
      list = this.leg.get(this.key(N[k].st, N[k + 1].st)); if (!list) continue;
      const en = run.marks[k - from], ex = run.marks[k + 1 - from], mine = { vb, stood: k === from && this.stops(tr, k), stands: k === from + run.span - 1 && this.stops(tr, k + 1) };
      for (y = first(list, t0 + en - 3600); y < list.length; y++) { o = list[y];
        if (o.a > t1 + ex + 7200) break;
        const x = Math.min(o.a - this.gapIn(mine, o) - en, o.b - this.gapOut(mine, o) - ex), to = Math.max(o.a + this.gapIn(o, mine) - en, o.b + this.gapOut(o, mine) - ex);
        if (soft && soft[o.id]) pay(x, to, soft[o.id] * .5); else bar(x, to);
      }
    }
    // Nor does it run past a faster one that stands and goes on the same way.
    for (let k = from + 1; k < from + run.span; k++) {
      list = this.through.get(this.key(N[k].st, N[k + 1].st)); if (!list) continue;
      for (o of list) if (o.rank > tr.rank && o.arr < o.dep && o.id !== tr.index) bar(o.arr - run.marks[k - from], o.dep - run.marks[k - from]);
    }
    for (let k = from; k < from + run.span; k++) if (this.onlySingle(N[k].st, N[k + 1].st)) {
      list = this.leg.get(this.key(N[k + 1].st, N[k].st)); if (!list) continue;
      const en = run.marks[k - from], ex = run.marks[k + 1 - from];
      for (y = first(list, t0 + en); y < list.length; y++) { o = list[y];
        if (o.a > t1 + ex + 600) break;
        const x = o.a - BOOK.crossing - ex, to = o.b + BOOK.crossing - en;
        if (soft && soft[o.id]) pay(x, to, soft[o.id]); else bar(x, to);
      }
    }
    for (let i = 1; i < n; i++) d[i] += d[i - 1];
    if (price) for (let i = 1; i < n; i++) price[i] += price[i - 1];
    return d;
  }
  // The empty hours of the day: on every leg, how far each gap between trains the same way from six
  // to ten is over what that line's traffic lets expect, in minutes; with the widest of them.
  empty() {
    let sum = 0; const list = [];
    for (const [key, all] of this.leg) {
      if (key >= 4000 * 4096 || key % 4096 >= 4000 || all.length < 4) continue;
      const usual = Math.max(BOOK.gapLeast, Math.min(BOOK.gapMost, 3 * 1440 / all.length)) * 60;
      let before = 6 * 3600;
      for (const t of [...all.map(o => o.a), 22 * 3600]) { if (t > 6 * 3600) { const g = Math.min(t, 22 * 3600) - before - usual; if (g > 0) { sum += g / 60; list.push({ key, from: before, to: Math.min(t, 22 * 3600), over: g / 60 }); } before = Math.max(before, t); } if (t >= 22 * 3600) break; }
      if (all.length >= BOOK.nightBusy) {
        // The night from 22 to 6 as two halves of one day's timetable, joined at midnight.
        const night = all.map(o => (o.a % 86400 + 86400) % 86400).filter(t => t < 6 * 3600 || t > 22 * 3600).map(t => t > 22 * 3600 ? t - 86400 : t).sort((p, q) => p - q);
        before = -2 * 3600;
        for (const t of [...night, 6 * 3600]) { const g = t - before - BOOK.nightGap * 60; if (g > 0) { const over = g / 60 * BOOK.nightWeight; sum += over; list.push({ key, from: before, to: t, over }); } before = t; }
      }
    }
    return { sum, list: list.sort((a, b) => b.over - a.over || a.key - b.key || a.from - b.from) };
  }
  // How much a start at each minute from slot lo to hi is worth for filling a gap in the day: at a
  // few places along the way, how long nothing else goes the same way about the time it is there.
  alone(tr, base, lo, hi) {
    const N = tr.nodes, n = N.length, minutes = Math.ceil((hi - lo) / 10) + 2, out = new Float64Array(minutes), most = BOOK.lonely * 60, worth = BOOK.company[3 - tr.rank], seen = [];
    for (let i = 0; i < 6; i++) { const k = Math.min(n - 2, Math.floor((i + .5) * (n - 1) / 6)); if (!seen.includes(k)) seen.push(k); }
    for (const k of seen) {
      const times = (this.leg.get(this.key(N[k].st, N[k + 1].st)) ?? []).filter(o => o.id !== tr.index).map(o => o.a);
      let x = 0;
      for (let m = 0; m < minutes; m++) {
        const t = lo * Q + m * 60 + base[k]; while (x < times.length && times[x] < t) x++;
        const before = Math.min(most, x ? t - times[x - 1] : most), after = Math.min(most, x < times.length ? times[x] - t : most);
        out[m] += worth * (Math.min(before, after) * .7 + Math.max(before, after) * .3) / most / seen.length;
      }
    }
    return out;
  }
  shutPortal(tr, leg, lo, hi) { // by the moment at the station
    const n = hi - lo + 1, bad = new Uint8Array(n), out = 4000 + leg.station, st = leg.station, vb = tr.cls === 'vb';
    const same = this.leg.get(leg.into ? this.key(out, st) : this.key(st, out)) ?? [], other = leg.single ? this.leg.get(leg.into ? this.key(st, out) : this.key(out, st)) ?? [] : [];
    for (let i = 0; i < n; i++) {
      const at = (lo + i) * Q, en = leg.into ? at - leg.secs : at, ex = en + leg.secs;
      if (en < 0) { bad[i] = 1; continue; }
      for (const o of same) { const ahead = o.a < en, g = ahead ? (vb && !o.vb ? BOOK.vbGap : BOOK.gap) : (o.vb && !vb ? BOOK.vbGap : BOOK.gap); if (Math.abs(o.a - en) < g - .01 || Math.abs(o.b - ex) < g - .01 || (o.b < ex) !== ahead) bad[i] = 1; }
      for (const o of other) if (en < o.b + BOOK.meetMargin && o.a < ex + BOOK.meetMargin) bad[i] = 1;
    }
    return bad;
  }

  // Which unbroken free spell of a road each slot is in (-1: taken).
  spells(road, lo, hi, cache, soft = null, foul = [], tight = false, tr = {}) {
    const key = tight ? ~road : road; let kept = cache.get(key);
    if (kept && kept.lo <= lo && kept.hi >= hi) return kept;
    const n = hi - lo + 1, s = new Int32Array(n); let x = 0;
    // Trains on the road, and those on a track that a train standing here would touch.
    const there = this.road[road].map(o => [o, BOOK.roadGap, tight && o.early !== undefined ? o.early : o.a]);
    if (foul.length) there.push(...foul.flatMap(f => this.foul[f ^ 1].filter(o => !this.apart(f, tr, o.id)).map(o => [o, BOOK.foulMargin, o.a])));
    if (foul.length || tight) there.sort((p, q) => p[2] - p[1] - q[2] + q[1]);
    for (const [o, gap, a] of there) {
      if ((soft && soft[o.id]) || this.own1(tr, o.id)) continue;
      const i = Math.max(0, Math.floor((a - gap) / Q + 1e-6) + 1 - lo), j = Math.min(n - 1, Math.ceil((o.b + gap) / Q - 1e-6) - 1 - lo);
      x++;
      if (j < i) continue;
      for (let q = i; q <= j; q++) s[q] = -1;
      for (let q = j + 1; q < n; q++) if (s[q] >= 0) s[q] = x; else break;
      for (let q = j + 1; q < n; q++) if (s[q] >= 0) s[q] = Math.max(s[q], x);
    }
    // The last free road of those from which trains start here is not for another stand: the next rake out of the
    // depot, or a train that is late, needs one (all trains count here, those that may be moved too).
    if (!this.anyRoad) for (const group of this.groupsOf(road)) {
      const full = new Int16Array(n + 1);
      for (const r of group) if (r !== road) {
        let end = -1;
        for (const o of this.road[r]) {
          const i = Math.max(0, end + 1, Math.floor((o.a - BOOK.roadGap) / Q + 1e-6) + 1 - lo), j = Math.min(n - 1, Math.ceil((o.b + BOOK.roadGap) / Q - 1e-6) - 1 - lo);
          if (j < i) continue; full[i]++; full[j + 1]--; end = j;
        }
      }
      let taken = 0, breaks = 0;
      for (let q = 0; q < n; q++) { taken += full[q]; if (taken >= group.length - 1) { s[q] = -1; if (q === n - 1 || taken + full[q + 1] < group.length - 1) breaks += 100000; } else if (s[q] >= 0) s[q] += breaks; }
    }
    kept = { lo, hi, s }; cache.set(key, kept);
    return kept;
  }

  // Seconds a rake keeps its platform after its journey has ended there: as measured on this railway
  // (tools/measure_platform_stays.gd) and something over, for it was measured without trains that start; else what a change of ends for the depot takes.
  after(tr) {
    if (tr.stayed !== undefined) return tr.stayed;
    const x = tr.nodes.at(-1), kind = tr.t.change_ends ? 'unit' : 'loco', way = x.dirIn > 0 ? 'D' : 'U', got = STAYS[`${x.S.code} ${way} ${kind}`];
    return tr.stayed = Math.ceil((got === undefined ? BOOK.ended[kind] : Math.max(BOOK.endedLeast, got + BOOK.endedSpare)) / Q) * Q;
  }
  // Where the rakes from the depot have too few roads for one to be spare, only one rake at a time stands before its
  // journey or after it.
  // (A train whose row names the roads it stands on there, none of them one of those few, has no part in it.)
  oneChange(st, tr = null, k = 0) {
    this._one ??= new Map(); let v = this._one.get(st);
    if (v === undefined) { const S = this.w.stations[st], few = ['1', '-1'].filter(d => S.kind === 'major' && S.lead[d] > 0 && S.ends[d].length < BOOK.spareFrom); v = few.length ? new Set(few.flatMap(d => S.ends[d])) : null; this._one.set(st, v); }
    const named = v && tr?.row.platforms?.[this.w.stations[st].code]?.[k === 0 ? 0 : 1];
    return !!v && !(named && !named.some(p => v.has(`${this.w.stations[st].code}_${p}`)));
  }
  // Whether another rake stands so at the station between two moments.
  changing(st, a, b, me, soft, k = 0) { return this.oneChange(st, me, k) && this.change[st].some(o => o.id !== me.index && !this.own1(me, o.id) && !(soft && soft[o.id]) && o.a < b && a < o.b); }
  // The places a train shuts while it stands on a road at node k, the way it comes in and the way it goes on.
  standsOn(tr, k, r) {
    if (!this.w.foulOn.size) return [];
    tr.shuts ??= new Map(); const key = k * 4096 + r; let v = tr.shuts.get(key);
    if (!v) { const x = tr.nodes[k]; tr.shuts.set(key, v = [...new Set([...this.w.foulStanding(r, x.dirIn, tr.t.length), ...this.w.foulStanding(r, x.dirOut, tr.t.length)])]); }
    return v;
  }
  // The roads a train can really have at node k: reached from the station before and leading on to the next.
  usable(tr, k) {
    const N = tr.nodes, x = N[k], w = this.w; tr.can ??= new Map(); let v = tr.can.get(k);
    if (!v) tr.can.set(k, v = this.roadsAt(tr, k).filter(r => (k === 0 || w.stations[N[k - 1].st].roadIds.some(a => (w.roads[a].out[N[k - 1].dirOut > 0 ? 1 : 0] ?? []).some(l => l.to === r))) && (k === N.length - 1 || (w.roads[r].out[x.dirOut > 0 ? 1 : 0] ?? []).some(l => w.roads[l.to].at === N[k + 1].st))));
    return v;
  }
  // The least time a rake needs between two trains.
  turn(tr) { return Math.max(BOOK.turnForms, tr.t.turn_minutes * 60); }
  // Seconds before it comes in from which a train's road at node k must be free: on single line it is let into the
  // last section only while a road for it is free at the far end, and there is no turning aside on the way. Where the
  // train has more roads to choose from, another may take the place of its own: then only over a short last section.
  approach(tr, k) { const v = this.lastSection(tr, k); return v <= BOOK.approachShort || this.usable(tr, k).length <= BOOK.fewRoads ? v : 0; }
  // Seconds from the last place before node k where it can wait, over single line only; 0 where the line is double.
  lastSection(tr, k) {
    const N = tr.nodes; tr.near ??= new Map(); let v = tr.near.get(k);
    if (v === undefined) {
      let a = k; v = 0;
      if (k > 0) while (a > 0 && this.onlySingle(N[a - 1].st, N[a].st)) { a--; const S = N[a].S; if (!S.cabin && S.roadIds.filter(r => !this.w.roads[r].storage).length > 1) break; }
      if (a < k) { const base = this.shape(tr).base; v = Math.max(0, base[k] - base[a] - N[a].dwell); }
      tr.near.set(k, v);
    }
    return v;
  }
  // Whether a train at node k must have its own road: it has few to choose from, or it comes off a single line.
  tight(tr, k) { tr.own1 ??= new Map(); let v = tr.own1.get(k); if (v === undefined) tr.own1.set(k, v = k > 0 && (this.lastSection(tr, k) > 0 || this.usable(tr, k).length <= BOOK.fewRoads)); return v; }
  // The roads at a large station that are the only ones, or one of two, a train of some length can use from or to one of its
  // lines: road -> the neighbours it is so for.
  scarce(st) {
    this._scarce ??= new Map(); let v = this._scarce.get(st);
    if (!v) {
      const w = this.w, S = w.stations[st]; v = new Map();
      if (S.kind === 'major') {
        const lengths = this._lengths ??= [...new Set([...w.fleet.values()].map(t => t.length))].sort((a, b) => a - b), faces = S.roadIds.filter(r => w.roads[r].face && !w.roads[r].storage);
        for (const [n] of w.graph[st]) for (const way of ['in', 'out']) {
          const can = faces.filter(r => way === 'out' ? w.roads[r].out.some(l => (l ?? []).some(x => w.roads[x.to].at === n)) : w.stations[n].roadIds.some(a => w.roads[a].out.some(l => (l ?? []).some(x => x.to === r))));
          for (const m of lengths) { const fit = can.filter(r => w.roads[r].room >= m - .01); if (fit.length && fit.length <= BOOK.fewRoads && fit.length < faces.length) for (const r of fit) { if (!v.has(r)) v.set(r, new Map()); v.get(r).set(n, Math.min(v.get(r).get(n) ?? 9, fit.length)); } }
        }
      }
      this._scarce.set(st, v);
    }
    return v;
  }
  // What it costs a train to stand on a road that others need more: nothing where it has no other itself.
  scarcePrice(tr, k, r) {
    const N = tr.nodes, all = this.scarce(N[k].st), who = all.get(r); if (!who) return 0;
    if (who.has(N[k - 1]?.st) || who.has(N[k + 1]?.st) || !this.usable(tr, k).some(o => !all.has(o))) return 0;
    return BOOK.scarceRoad / Math.min(...who.values());
  }
  // Whether road r is across the other main for a train at node k: not where it turns back or ends, nor where no road is on its side.
  across(tr, k, r) {
    const w = this.w, x = tr.nodes[k]; if (x.reverse || k === tr.nodes.length - 1) return false;
    return !w.ownSide(r, x.dirOut) && x.roads.some(o => w.ownSide(o, x.dirOut));
  }
  // What it costs a train to stand on a road at node k rather than on another. Where a train begins, the side counts only in the last
  // look (sides.mjs): asked for while the day is laid down, it cost 23 to 39 overtakes in each of three plans.
  roadPrices(tr, k, last = false) {
    const x = tr.nodes[k], main = x.S.main[String(x.dirOut)];
    return r => (this.w.roads[r].id === main ? 0 : BOOK.otherRoad) + (x.second.has(r) ? BOOK.secondRoad : 0) + ((k > 0 || last) && this.across(tr, k, r) ? BOOK.acrossRoad : 0) + this.scarcePrice(tr, k, r);
  }
  // The sets of roads at a road's station from which rakes out of the depot start one way: where there are enough
  // of them, one is always kept free.
  groupsOf(road) {
    this._groups ??= new Map(); let v = this._groups.get(road);
    if (!v) {
      const S = this.w.stations[this.w.roads[road].at]; v = [];
      // By the length of the rakes: a long one cannot use every road.
      const lengths = this._lengths ??= [...new Set([...this.w.fleet.values()].map(t => t.length))].sort((a, b) => a - b), seen = new Set();
      for (const d of ['1', '-1']) if (S.kind === 'major' && S.lead[d] > 0) for (const m of lengths) {
        const g = S.ends[d].map(id => this.w.roadOf.get(id)).filter(r => this.w.roads[r].face && this.w.roads[r].room >= m - .01), name = g.join();
        if (g.length >= BOOK.spareFrom && g.includes(road) && !seen.has(name)) { seen.add(name); v.push(g); }
      }
      this._groups.set(road, v);
    }
    return v;
  }
  // Seconds the rake of a journey stands at its first platform before it leaves. It comes some minutes sooner while
  // other platforms are free (early): that matters to a train that can go nowhere else.
  // An engine alone is on the platform a few minutes after it is called (game's trials: 16 min before the start), so its road is kept from then on.
  before(x, early = false, light = false) { const way = String(x.dirOut), lead = early ? x.S.early?.[way] ?? x.S.lead[way] : x.S.lead[way]; return lead ? Math.max(BOOK.noDepot, lead - (light ? BOOK.lightRun : BOOK.depotRun)) : BOOK.noDepot; }

  // --- the search ---
  // opts: {widen: seconds more to shift, stands: weight of stands, relax: step of the ladder, boost: worth of each train that
  // goes by beyond the usual, star: the same for certain trains, index -> worth (many.mjs)}
  solve(tr, opts = {}) {
    const began = performance.now(), ci = 3 - tr.rank;
    // The middle of the journey, not its start, is what must be near the train's own time: with much standing on
    // the way it must start nearer.
    let out = this.search(tr, opts);
    for (let turn = 0; turn < 7 && out.stands; turn++) {
      const off = this.middle(tr, out); if (Math.abs(off) <= tr.most + 60) break;
      opts = { ...opts, closer: (opts.closer ?? 0) + Math.ceil((Math.abs(off) - tr.most) / 60) * 60 }; out = turn < 6 ? this.search(tr, opts) : { fail: 'no time near enough to its own', at: 0 };
    }
    // Too much of the journey standing: again with standing dearer, the last time at any price.
    for (const more of [.6, 1.5, 4]) {
      if (!out.stands) break;
      let still = 0; for (const s of out.stands.slice(1, -1)) still += s.dep - s.arr - tr.nodes[s.k].dwell;
      const way = out.stands.at(-1).arr - out.stands[0].dep - still;
      out.still = still / 60; if (still <= Math.max(BOOK.standFree * 60, way * BOOK.standShare[ci] * (1 + (opts.relax ?? 0) * .15))) break;
      const p = this.search(tr, { ...opts, stands: more }); if (!p.stands) break; p.cost = this.price(tr, p, more); out = p;
    }
    if (out.stands) {
      let still = 0; for (const s of out.stands.slice(1, -1)) still += s.dep - s.arr - tr.nodes[s.k].dwell;
      const way = out.stands.at(-1).arr - out.stands[0].dep - still, most = Math.max(BOOK.standFree * 60 * 1.5, way * BOOK.standShare[ci] * 1.4);
      if (still > most) out = { fail: `it would stand ${Math.round(still / 60)} min in ${Math.round(way / 60)} min of running`, at: tr.nodes.length - 1 };
    }
    this.stats.solves++; this.stats.seconds += (performance.now() - began) / 1000;
    return out;
  }
  // How far the middle of the journey is from its own time, in seconds.
  middle(tr, p) { return (p.stands[0].arr + p.stands.at(-1).arr) / 2 - this.own(tr) - this.shape(tr).base.at(-1) / 2; }
  // The cost without the extra price of standing.
  price(tr, p, more) { let m = 0; for (const s of p.stands.slice(1, -1)) m += (s.dep - s.arr - tr.nodes[s.k].dwell) / 60; return p.cost - more * m; }
  // The order of places a train may stand, and the runs between them (kept: they hang on the railway alone).
  shape(tr) {
    if (tr.shape) return tr.shape;
    let v = this.shapeAt(tr, null);
    // Limits by the clock: the times are those of the hours in which it goes.
    if (!v.error && v.timed) for (let turn = 0; turn < 2; turn++) v = this.shapeAt(tr, this.wanted(tr, v.base, true));
    return tr.shape = v;
  }
  // The same for a start at some time (null: under the first of the limits). early, late: at the quickest and the slowest hour of the day.
  shapeAt(tr, start) {
    const N = tr.nodes, L = this.runs, w = this.w, n = N.length;
    const can = N.map((x, k) => x.call || (k > 0 && k < n - 1 && !x.reverse && (x.S.kind === 'loop' || x.S.kind === 'major') && !x.S.through_halt && !x.S.cabin && x.roads.length > 1));
    const base = new Float64Array(n), recover = new Float64Array(n);
    const early = new Float64Array(n), late = new Float64Array(n); let timed = false;
    // The runs between calls alone: the earliest it can be anywhere.
    let last = 0, since = 0, total = 0; const calls = N.map((x, k) => k).filter(k => N[k].call || k === 0 || k === n - 1);
    const share = BOOK.recover[tr.cls];
    for (let c = 1; c < calls.length; c++) {
      const a = calls[c - 1], b = calls[c];
      let best = null, all = null;
      for (const ra of this.roadsAt(tr, a)) for (const rb of this.roadsAt(tr, b)) {
        const v = L.get(tr.t, tr.cls, N, a, ra, this.stops(tr, a), b, rb, this.stops(tr, b)), got = v && (start === null ? v[0] : L.at(v, start + base[a] + N[a].dwell, 0));
        if (got && (!best || got.end < best.end)) { best = got; all = v.under ? v.filter(x => x) : [got]; }
      }
      if (!best) return { error: `no road through from ${N[a].S.code} to ${N[b].S.code}`, at: a };
      timed ||= all.length > 1;
      for (let k = a + 1; k <= b; k++) { const m = all.map(x => k < b ? x.marks[k - a] : x.end); if (k < b) base[k] = base[a] + N[a].dwell + best.marks[k - a]; early[k] = early[a] + N[a].dwell + Math.min(...m); late[k] = late[a] + N[a].dwell + Math.max(...m); }
      base[b] = base[a] + N[a].dwell + best.end; since += best.end; total += best.end;
      if (N[b].call && b < n - 1 && N[b].S.kind === 'major') { const r = Math.min(BOOK.recoverMost, since * share, best.end * BOOK.recoverShare); if (r >= BOOK.recoverLeast) { recover[b] = Math.round(r / Q) * Q; since = 0; } }
      if (b === n - 1 && !tr.exit) recover[b] = Math.round(Math.min(BOOK.endMost, since * share + total * BOOK.endRecover[tr.cls], best.end * BOOK.recoverShare) / Q) * Q;
      base[b] += recover[b]; early[b] += recover[b]; late[b] += recover[b];
      // `on_time` of a row: the train leaves this station at its given time and not before, and stands so many minutes for it at the most.
      const most = tr.row.on_time?.[N[b].S.code], due = most && b < n - 1 && N[b].call && tr.anchors.find(x => x.k === b);
      if (due) { N[b].least ??= N[b].dwell; N[b].dwell = Math.max(N[b].least, Math.min(most * 60, Math.round((due.s - tr.anchors[0].s - (base[b] - (tr.anchors[0].k < 0 ? -tr.entry.secs : base[tr.anchors[0].k]))) / Q) * Q)); }
    }
    return { can, base, recover, early, late, timed, places: N.map((x, k) => k).filter(k => can[k] || k === 0 || k === n - 1) };
  }
  // When it wants to be at its first station. The game's trains run to the speed of the line and are
  // hours quicker over a long journey than the published times, so a train keeps its times in the
  // middle of its journey: the difference is shared between its ends.
  own(tr) { if (tr.ownStart === undefined) { const s = tr.sentTo; tr.sentTo = undefined; tr.ownStart = this.wanted(tr, this.shape(tr).base); tr.sentTo = s; } return tr.ownStart; }
  wanted(tr, base, itself = false) {
    if (tr.sentTo !== undefined && !itself) return tr.sentTo;
    const at = a => a.k < 0 ? -tr.entry.secs : a.k >= base.length ? base[base.length - 1] + tr.exit.secs : base[a.k], a = tr.anchors, z = a[a.length - 1];
    // (One with `on_time` starts at its own time, but for one marked `middle`: what its table has in reserve before its end only brings it in early.)
    const middle = tr.row.on_time && !tr.row.on_time.middle ? a[0].s - at(a[0]) : ((a[0].s - at(a[0])) + (z.s - at(z))) / 2, extra = tr.entry ? tr.entry.secs % 60 : 0;
    const s = Math.round(middle / 60) * 60;
    return Math.max(tr.entry?.secs ?? 0, (s >= 86400 ? s - 86400 : s) + extra);
  }
  // Minutes beyond `realFree` that a train with published times starts from its own, and whether that is asked of it at all.
  far(tr, start) { return tr.row.evidence === 'published' && !tr.row.on_time ? Math.max(0, Math.abs(start - this.own(tr)) / 60 - BOOK.realFree) : 0; }
  stops(tr, k) { const n = tr.nodes[k]; return n.call || (k > 0 && k < tr.nodes.length - 1); }
  roadsAt(tr, k) {
    const x = tr.nodes[k];
    if (x.use) return x.use;
    if (x.call || (k > 0 && k < tr.nodes.length - 1)) return x.use = x.roads;
    return x.use = x.S.roadIds.filter(r => this.w.allows(r, x.dirIn) && !this.w.roads[r].storage && (!x.door || x.door.includes(this.w.roads[r].id)));
  }

  search(tr, opts) {
    const N = tr.nodes, n = N.length, w = this.w, L = this.runs, sh = this.shape(tr);
    if (sh.error) return { fail: sh.error, never: true };
    const { base, recover, places, early, late } = sh, ci = 3 - tr.rank, widen = opts.widen ?? 0, more = opts.stands ?? 0, ladder = opts.relax ?? 0, soft = opts.soft ?? null, boost = opts.boost ?? 0, star = opts.star ?? null;
    const timeCost = BOOK.time[ci] * Q / 60;
    // When it wants to start: the first time given, read back to the first station.
    const start = this.wanted(tr, base);
    const reach = opts.narrow ?? tr.move + widen, own = this.own(tr), s0 = Math.max(0, start - reach, own - tr.most), s1 = Math.min(86400 - 60, start + reach, own + tr.most - (opts.closer ?? 0));
    if (s1 < s0) return { fail: 'no time near enough to its own', at: 0 };
    const loOf = k => Math.floor((s0 + early[k] - 240) / Q), hiOf = k => Math.ceil((s1 + late[k] + BOOK.lateMost * 60) / Q);
    const spellCache = new Map(), at = new Map(), tables = [];
    const table = (k, r) => { const key = k * 4096 + r; let t = at.get(key); if (!t) { const lo = loOf(k), len = hiOf(k) - lo + 1; t = { k, r, lo, len, cost: new Float32Array(len).fill(INF), prev: new Int32Array(len), slot: new Int32Array(len), any: false }; at.set(key, t); } return t; };
    const runsUsed = [];
    let reached = 0, best = null, reachedAt = Infinity;
    const alone = this.alone(tr, base, Math.floor(s0 / Q), Math.ceil(s1 / Q));
    const entryBad = tr.entry ? this.shutPortal(tr, tr.entry, loOf(0), hiOf(0)) : null;
    for (let pi = 0; pi < places.length; pi++) {
      const k = places[pi], x = N[k], isLast = k === n - 1, stand = this.stops(tr, k);
      const nextKey = isLast ? -1 : this.key(x.st, N[k + 1].st), backKey = isLast ? -1 : this.key(N[k + 1].st, x.st);
      const kind = x.S.kind, plainCap = BOOK.plain[kind][ci] * (1 + ladder * .5), minor = kind !== 'major', bookedCap = Math.min(BOOK.booked[kind][ci] * (1 + ladder * .12), x.reverse ? Infinity : Math.max(0, (minor ? BOOK.minorMost : BOOK.majorMost) - x.dwell / 60));
      const ahead = isLast ? [] : (this.through.get(nextKey) ?? []).filter(o => o.rank > tr.rank && o.id !== tr.index).sort((p, q) => p.dep - q.dep);
      const meets = isLast || !this.singleAhead(k, N) ? [] : (this.leg.get(backKey) ?? []).filter(o => o.id !== tr.index).map(o => o.b).sort((p, q) => p - q);
      // No train goes past a faster one that stands: neither this one past a faster, nor a slower one past this.
      const there = isLast ? [] : (this.through.get(nextKey) ?? []).filter(o => o.id !== tr.index && o.arr < Infinity && o.rank !== tr.rank).sort((p, q) => p.arr - q.arr);
      const slower = there.filter(o => o.rank < tr.rank), faster = there.filter(o => o.rank > tr.rank), gone = slower.map(o => o.dep);
      for (let i = gone.length - 2; i >= 0; i--) gone[i] = Math.min(gone[i], gone[i + 1]);
      if (!x.call && k > 0 && !isLast && !ahead.length && !meets.length) continue;
      const mainRoad = x.S.main[String(x.dirOut)], roadPrice = this.roadPrices(tr, k);
      for (const r of this.roadsAt(tr, k)) {
        const lo = loOf(k), hi = hiOf(k), len = hi - lo + 1;
        const dep = new Float32Array(len).fill(INF), from = new Int32Array(len);
        const spare = this.spells(r, lo - 250, hi + 250, spellCache, soft, this.standsOn(tr, k, r), k > 0 && this.tight(tr, k), tr), S = spare.s, off = lo - spare.lo;
        const clearOf = Math.ceil(60 / Q), standCost = roadPrice(r), mainHold = w.roads[r].id === mainRoad ? BOOK.mainStand : 0;
        // Slots in which another train stands here before a start, or (at its own start) has just stood here.
        const soon = new Uint8Array(len);
        if (BOOK.startClear > 0) for (const o of this.road[r]) {
          if (!o.stand || o.id === tr.index || this.own1(tr, o.id) || (soft && soft[o.id]) || (k > 0 && o.goes === undefined)) continue;
          const i = Math.max(0, Math.ceil((k > 0 ? o.goes - BOOK.startClear : o.b) / Q) - lo), j = Math.min(len - 1, Math.floor((k > 0 ? o.goes : o.b + BOOK.startClear) / Q) - lo); for (let q = i; q <= j; q++) soon[q] = 1;
        }
        let any = false;
        if (k === 0) {
          const rake = this.before1(tr), came = rake ? rake.stands.at(-1).arr / Q : 0; if (rake && rake.stands.at(-1).road !== r) continue;
          const plain = tr.entry ? 15 : Math.ceil(this.before(x, false, tr.light) / Q), until = rake ? this.freeUntil(tr, r, came * Q, soft) : Infinity;
          const step = 60 / Q, phase = tr.entry ? (tr.entry.secs / Q) % step : 0;
          for (let q = Math.max(0, Math.ceil(s0 / Q) - lo); q < len && (lo + q) * Q <= s1; q++) {
            // The journey starts on a whole minute.
            const T = lo + q; if (((T - phase) % step + step) % step) continue;
            if (entryBad && entryBad[q]) continue;
            // The rake of the train before stays from when it came in.
            const lead = rake ? Math.ceil(T - came) : plain; if (rake && (lead * Q < this.turn(tr) || T * Q > until)) continue;
            const D = q + (tr.entry && x.call ? x.dwell0 ?? 10 : 0);
            if (D >= len) break;
            if ((S[off + q - Math.min(lead, off + q)] !== S[off + D + clearOf] || S[off + q] !== S[off + D + clearOf] || S[off + q] < 0)) continue;
            if (!tr.entry && this.road[r].some(o => o.tight && o.id !== tr.index && !this.own1(tr, o.id) && !(soft && soft[o.id]) && T * Q - this.before(x, true, tr.light) < o.b + BOOK.roadGap && o.a < (T - lead) * Q + BOOK.roadGap)) continue;
            if (!tr.entry && this.changing(x.st, (T - lead) * Q, (lo + D) * Q, tr, soft)) continue;
            const far = Math.abs(T * Q - start) / 60, c = standCost + (!tr.entry && soon[D] ? BOOK.startSoon : 0) + (tr.row.on_time ? BOOK.shiftClose : BOOK.shift) * far + BOOK.shiftFar * Math.max(0, far - tr.move / 60) + (BOOK.realFar && BOOK.realFar * this.far(tr, T * Q)) - alone[Math.floor((T * Q - s0) / 60)];
            if (c < dep[D]) { dep[D] = c; from[D] = q; any = true; }
          }
        } else {
          const t = at.get(k * 4096 + r); if (!t || !t.any) continue;
          if (isLast) {
            const goes = this.after1(tr); if (tr.next && (goes ? goes.stands[0].road !== r : !this.usable(tr.next, 0).includes(r))) continue;
            const exitBad = tr.exit ? this.shutPortal(tr, tr.exit, lo, hi) : null, hold = tr.exit && x.call ? 60 / Q : 0;
            for (let q = 0; q < len; q++) {
              if (t.cost[q] >= INF) continue;
              if (goes && (lo + q) * Q + this.turn(tr) > goes.stands[0].dep) break;
              const stay = tr.exit ? 10 : Math.ceil((goes ? goes.stands[0].dep - (lo + q) * Q : this.stays(tr, (lo + q) * Q)) / Q);
              // A rake can wait for its next train longer than the hours looked at here: the rest of its wait is asked of the road itself.
              if (S[off + q] < 0 || (off + q + stay >= S.length ? !tr.next || S[off + q] !== S[S.length - 1] || (lo + q + stay) * Q > this.freeUntil(tr, r, (lo + q) * Q, soft) : S[off + q] !== S[off + q + stay])) continue;
              if (!tr.exit && this.changing(x.st, (lo + q) * Q, (lo + q + stay) * Q, tr, soft, k)) continue;
              const maxWait = tr.exit && x.call ? 50 : 0;
              for (let h = 0; h <= maxWait; h += 1) { const D = q + hold + h; if (D >= len) break; if (exitBad && exitBad[D]) continue; if (S[off + q] !== S[off + D + 10]) break; const c = t.cost[q] + standCost + h * .3 + (soon[Math.min(len - 1, D + (tr.exit ? 0 : stay))] ? BOOK.startSoon : 0); if (!best || c < best.cost - 1e-6) best = { cost: c, t, q, D }; break; }
            }
            continue;
          }
          const dw = Math.round(x.dwell / Q), tech = x.call ? 0 : BOOK.technical, capB = Math.floor(bookedCap * 10), capP = Math.floor(plainCap * 10), least = x.call ? 0 : 10;
          let x0 = 0, y0 = 0, s0k = 0, f0k = 0, notBefore = -Infinity;
          for (let q = 0; q < len; q++) {
            const c0 = t.cost[q]; if (c0 >= INF) continue;
            const sp = S[off + q]; if (sp < 0) continue;
            const T = (lo + q) * Q;
            while (x0 < ahead.length && ahead[x0].dep <= T) x0++;
            while (y0 < meets.length && meets[y0] <= T) y0++;
            while (s0k < slower.length && slower[s0k].arr <= T) s0k++;
            while (f0k < faster.length && faster[f0k].arr < T) notBefore = Math.max(notBefore, faster[f0k++].dep);
            const notAfter = s0k < gone.length ? gone[s0k] : Infinity;
            let xi = x0, yi = y0, passed = 0, met = 0, extra = 0;
            for (let h = 0; h <= capB; h += h < 10 ? 1 : h < 40 ? 3 : 6) { // finer than a half minute only at first: arrivals fill the rest
              const D = q + dw + h; if (D >= len) break;
              if (S[off + D + clearOf] !== sp) break;
              const now = (lo + D) * Q;
              while (xi < ahead.length && ahead[xi].dep <= now) { if (ahead[xi].arr >= T) { passed++; if (star) extra += star.get(ahead[xi].id) ?? 0; } xi++; }
              while (yi < meets.length && meets[yi] <= now) { met++; yi++; }
              if (now > notAfter) break;
              if (h < least || now < notBefore) continue;
              const m = h * .1; let c = c0 + standCost + tech + timeCost * (dw + h) + (soon[D] ? BOOK.startSoon : 0);
              if (passed + met === 0) { if (h > capP || !x.call) continue; if (h) c += minor ? BOOK.plainFlat + BOOK.plainMinor * m : BOOK.plainMajor * m; }
              else { c += BOOK.bookedMinute * m + Math.max(0, m - BOOK.longFrom) * BOOK.longMinute; if (h) c += mainHold; }
              c += more * m;
              if (passed) c -= BOOK.passed[ci] * Math.min(passed, BOOK.passedMost) + boost * passed + extra;
              if (c < dep[D]) { dep[D] = c; from[D] = q; any = true; }
            }
          }
        }
        if (!any) continue;
        let dlo = 0, dhi = len - 1; while (dep[dlo] >= INF) dlo++; while (dep[dhi] >= INF) dhi--;
        if (k > reached || (k === reached && lo + dlo < reachedAt)) { reached = k; reachedAt = lo + dlo; }
        const tableIndex = tables.length; tables.push({ k, r, lo, dep, from });
        for (let pj = pi + 1; pj < places.length; pj++) {
          const j = places[pj];
          for (const rb of this.roadsAt(tr, j)) {
            const vs = L.get(tr.t, tr.cls, N, k, r, stand, j, rb, this.stops(tr, j)); if (!vs) continue;
            const near = this.approach(tr, j), target = table(j, rb), st2 = this.spells(rb, target.lo - Math.max(250, Math.ceil(near / Q) + 60), target.lo + target.len + 249, spellCache, soft, this.standsOn(tr, j, rb), this.tight(tr, j), tr), o2 = target.lo - st2.lo;
            // With a limit by the clock on the way, the run depends on when it starts.
            const first = dlo, pick = vs.under && this.w.changesIn((lo + dlo) * Q, (lo + dhi) * Q + Math.max(...vs.map(v => v?.end ?? 0)) + recover[j]) ? [] : null, ways = new Map();
            if (pick) for (let D = dlo; D <= dhi; D++) { if (dep[D] >= INF) continue; const v = L.at(vs, (lo + D) * Q, recover[j]); if (!v) continue; pick[D - dlo] = v; const w = ways.get(v); if (w) w[1] = D; else ways.set(v, [D, D]); }
            else { const v = L.at(vs, (lo + dlo) * Q, recover[j]); if (v) ways.set(v, [dlo, dhi]); }
            for (const [run, [dlo, dhi]] of ways) {
              const bad = this.shut(tr, run, k, lo + dlo, lo + dhi, soft), price = soft ? this._price : null, clear = Math.ceil(run.clear / Q), end = run.end / Q, into = Math.floor(Math.min(run.roadIn, run.end - near) / Q), ri = runsUsed.length; let used = false;
              const shift = lo + end - target.lo, inShift = lo + into - target.lo;
              for (let D = dlo; D <= dhi; D++) {
                const c0 = dep[D]; if (c0 >= INF || bad[D - dlo]) continue;
                if (S[off + D + clear] !== S[off + D]) continue;
                if (pick && pick[D - first] !== run) continue;
                const A = D + shift; if (A < 0 || A >= target.len) continue;
                { const s = st2.s[o2 + A]; if (s < 0 || st2.s[o2 + Math.max(-o2, D + inShift)] !== s) continue; }
                let c = c0 + timeCost * end; if (price) c += Math.max(0, price[D - dlo]);
                if (c < target.cost[A]) { target.cost[A] = c; target.prev[A] = ri; target.slot[A] = D; target.any = true; used = true; }
              }
              if (used) runsUsed.push({ run, table: tableIndex, road: rb });
            }
          }
          if (N[j].call || j === n - 1) break;
        }
      }
    }
    if (!best) return { fail: `no path beyond ${N[reached].S.code}`, at: reached, when: reachedAt * Q };
    // Back along the best path.
    const stands = [], legs = []; let t = best.t, q = best.q;
    stands.push({ k: n - 1, road: t.r, arr: (t.lo + q) * Q, dep: tr.exit ? (t.lo + best.D) * Q : (t.lo + q) * Q, lead: 0 });
    while (true) {
      const u = runsUsed[t.prev[q]], D = t.slot[q], T = tables[u.table];
      legs.unshift({ run: u.run, at: (T.lo + D) * Q });
      const a = T.from[D];
      stands.unshift({ k: T.k, road: T.r, arr: (T.lo + a) * Q, dep: (T.lo + D) * Q, lead: T.k !== 0 || tr.entry ? 0 : this.before1(tr) ? (T.lo + D) * Q - this.before1(tr).stands.at(-1).arr : this.before(N[0], false, tr.light) });
      if (T.k === 0) break;
      t = at.get(T.k * 4096 + T.r); q = a;
    }
    return { cost: best.cost, stands, runs: legs };
  }
  // Whether the line from node k to the next station is single.
  singleAhead(k, N) {
    this._single ??= new Map(); const key = this.key(N[k].st, N[k + 1].st) * 2 + (N[k].dirOut > 0 ? 1 : 0); let v = this._single.get(key);
    if (v === undefined) {
      v = N[k].S.roadIds.some(r => (this.w.roads[r].out[N[k].dirOut > 0 ? 1 : 0] ?? []).some(l => this.w.roads[l.to].at === N[k + 1].st && l.edges.some(e => this.w.sectionOf[e] >= 0)));
      this._single.set(key, v);
    }
    return v;
  }
}
