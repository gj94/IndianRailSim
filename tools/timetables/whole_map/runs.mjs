// One run of a train from a stop to the next over real roads, and what it holds on the way
// (docs/whole-map/planner.md, "What a run holds"): the block signals it must see clear, the
// single-line sections, the pointwork at each station's ends, the roads it runs through and
// the times at every station. All as booked seconds from the departure.
import { at } from './physics.mjs';

const NEAR = 1500; // metres from a station road within which track counts as that station's pointwork

export class Runs {
  constructor(railway, physics, booking) { this.w = railway; this.p = physics; this.booking = booking; this.cache = new Map(); this.paths = []; this.pathOf = new Map(); this.shared = new Map(); this.made = 0; this.failed = new Set(); }

  // Edge lists that share a piece of track: 0 no, 1 the same way only, 2 somewhere the opposite way.
  meet(a, b) {
    const key = a < b ? a * 65536 + b : b * 65536 + a;
    let v = this.shared.get(key);
    if (v === undefined) {
      v = 0;
      const A = this.paths[a], B = this.paths[b];
      for (const [e, d] of A) { const o = B.get(e); if (o !== undefined) v = Math.max(v, o === d ? 1 : 2); }
      this.shared.set(key, v);
    }
    return v;
  }
  pathId(list) {
    const key = list.map(([e, d]) => e + (d > 0 ? '+' : '-')).sort().join(',');
    let id = this.pathOf.get(key);
    if (id === undefined) { id = this.paths.length; this.paths.push(new Map(list)); this.pathOf.set(key, id); }
    return id;
  }

  // t: fleet row; cls: class; nodes: the train's nodes from a to b ({st, dirIn, dirOut}); ra / rb roads.
  // Returns an array of variants (one for each state of the timed limits, when the run meets one) or null.
  get(t, cls, nodes, a, ra, stopA, b, rb, stopB) {
    let key = `${t.index}|${cls}|${ra}|${nodes[a].dirOut}|${stopA ? 1 : 0}|${rb}|${stopB ? 1 : 0}`;
    for (let k = a + 1; k <= b; k++) key += '|' + nodes[k].st;
    let kept = this.cache.get(key);
    if (kept === undefined) { kept = this.make(t, cls, nodes, a, ra, stopA, b, rb, stopB); this.cache.set(key, kept); }
    return kept;
  }
  // The same run booked `rec` seconds slower: the recovery time is spread over it, as the
  // timetable checks (and a train that keeps to its booked times) read it.
  slower(run, rec) {
    if (!rec || !run) return run;
    rec = Math.min(rec, Math.floor(run.end * this.booking.recoverShare / 6) * 6);
    if (rec <= 0) return run;
    let kept = (run.slow ??= new Map()).get(rec);
    if (!kept) {
      const f = (run.end + rec) / run.end, m = (o, ...ks) => { const c = { ...o }; for (const k of ks) c[k] *= f; return c; };
      kept = { ...run, slow: undefined, end: run.end + rec, roadIn: run.roadIn * f, clear: run.clear * f, marks: run.marks.map(x => x * f), pass: run.pass.map(o => m(o, 'in', 'out')),
        sig: run.sig.map(o => m(o, 'head', 'sight', 'clear')), sec: run.sec.map(o => m(o, 'enter', 'exit')), throat: run.throat.map(o => m(o, 'enter', 'leave')), foul: run.foul.map(o => m(o, 'in', 'out')), timed: run.timed.map(o => m(o, 'in', 'out')) };
      kept.marks[kept.marks.length - 1] = kept.end;
      run.slow.set(rec, kept);
    }
    return kept;
  }
  // The run a train really makes when it leaves at `dep` (clock seconds): every piece of track under the limit in
  // force while the train is on it, the lower one where it changes just then. vs: what get() gave.
  at(vs, dep, rec) {
    if (!vs.under) return this.slower(vs[0], rec);
    const name = this.w.timedState(dep).join();
    let run = this.slower(vs.find(v => v?.state === name), rec), low = null;
    if (!run || !run.timed.length || !this.w.changesIn(dep, dep + run.end)) return run;
    // Another limit is another time at the next piece: again until it stays as it is.
    for (let turn = 0; turn < 12; turn++) {
      let limits = run.timed.map(o => this.w.limitDuring(o.e, dep + o.in, dep + o.out));
      if (turn > 5) limits = limits.map((v, i) => Math.min(v, low[i])); // to and fro: the lower one
      low = limits;
      const next = this.slower(vs.under(limits), rec); if (!next || next === run) return next;
      run = next;
    }
    return run;
  }
  make(t, cls, nodes, a, ra, stopA, b, rb, stopB) {
    const w = this.w, via = [];
    for (let k = a + 1; k < b; k++) {
      const set = new Set();
      for (const r of w.stations[nodes[k].st].roadIds) if (w.allows(r, nodes[k].dirIn) && !w.roads[r].storage) set.add(r * 2 + (nodes[k].dirIn > 0 ? 1 : 0));
      via.push(set);
    }
    const hops = this.p.route(t, ra, nodes[a].dirOut, stopA, via, rb, nodes[b].dirIn, stopB);
    if (!hops) { this.failed.add(`${w.roads[ra].id}(${nodes[a].dirOut})>${w.roads[rb].id}(${nodes[b].dirIn})`); return null; }
    this.made++;
    const edges = hops.flatMap(h => h.link.edges.concat(w.roads[h.road].edge)).concat(w.roads[ra].edge);
    if (!edges.some(e => w.timedOf[e] >= 0)) return [this.build(t, cls, nodes, a, ra, stopA, b, rb, stopB, hops, e => w.limit[e], null)];
    const states = new Map();
    for (let minute = 0; minute < 1440; minute += 5) { const s = w.timedState(minute * 60); states.set(s.join(), s); }
    const out = [...states].map(([name, s]) => this.build(t, cls, nodes, a, ra, stopA, b, rb, stopB, hops, e => w.edgeLimit(e, s), name)), known = new Map();
    for (const v of out) if (v) known.set(v.timed.map(o => o.limit).join(), v);
    // Under limits of its own for each piece with a timed limit, in the order of out.timed.
    out.under = limits => {
      const key = limits.join(); let v = known.get(key);
      if (v === undefined) { const own = new Map((out.find(x => x)?.timed ?? []).map((o, i) => [o.e, limits[i]])); known.set(key, v = this.build(t, cls, nodes, a, ra, stopA, b, rb, stopB, hops, e => own.get(e) ?? w.limit[e], 'changing')); }
      return v;
    };
    return out;
  }
  build(t, cls, nodes, a, ra, stopA, b, rb, stopB, hops, limitOf, stateName) {
    const w = this.w, L = t.length, da = nodes[a].dirOut, A = w.roads[ra];
    const s0 = stopA ? w.marker(ra, da, L) : w.centre(ra), toExit = da > 0 ? A.length - s0 : s0;
    const pieces = [[-L - 1, 0, limitOf(A.edge)], [0, toExit, limitOf(A.edge)]];
    const walked = [[A.edge, da, toExit - A.length]];
    const marks = [0], passed = [], roadsOn = [];
    let x = toExit, endX = 0, roadFrom = Infinity, k = a;
    hops.forEach((h, i) => {
      h.link.edges.forEach((e, q) => { pieces.push([x, x + w.len[e], limitOf(e)]); walked.push([e, h.link.dirs[q], x]); x += w.len[e]; });
      const R = w.roads[h.road], lim = limitOf(R.edge), entry = s => h.dir > 0 ? s : R.length - s;
      walked.push([R.edge, h.dir, x]);
      const last = i === hops.length - 1, station = last || R.at !== w.roads[h.back.road].at || true;
      if (last) {
        const into = entry(stopB ? w.marker(h.road, h.dir, L) : w.centre(h.road));
        pieces.push([x, x + into, lim]);
        if (!stopB) pieces.push([x + into, x + R.length, lim]);
        roadFrom = x; endX = x + into; marks.push(endX);
      } else {
        if (R.at === nodes[k + 1]?.st && hops[i + 1] && w.roads[hops[i + 1].road].at !== R.at) { k++; marks.push(x + entry(w.centre(h.road))); passed.push({ node: k, road: h.road, x, end: x + R.length }); }
        pieces.push([x, x + R.length, lim]); x += R.length;
      }
    });
    const zone = Math.max(900, w.roads[rb].length + 250);
    const r = this.p.run(t, pieces, endX, stopA, stopB, marks, roadFrom, endX - zone);
    const start = stopA ? w.control.start : 0, share = 1 + this.booking.allowance[cls];
    const T = q => (start + at(r.prof, q)) * share;
    const end = Math.ceil((start + r.seconds) * share / 6 - 1e-6) * 6;
    const tailOut = q => q + L <= endX ? T(q + L) : end + 20;
    const out = { ok: marks.length === b - a + 1, span: b - a, end, minimum: start + r.seconds, metres: endX, state: stateName, roadIn: T(roadFrom), clear: Math.max(20, T(Math.min(endX, toExit + L))),
      marks: r.marks.map(m => (start + m) * share), pass: [], sig: [], sec: [], throat: [], foul: [], timed: [], hops: hops.map(h => h.road) };
    out.marks[out.marks.length - 1] = end;
    if (!out.ok) { this.failed.add(`marks ${w.roads[ra].id}>${w.roads[rb].id} ${marks.length} for ${b - a + 1}`); return null; }
    for (const p of passed) out.pass.push({ k: p.node - a, road: p.road, in: T(p.x), out: tailOut(p.end) });
    if (stateName !== null) for (const [e, , from] of walked) if (w.timedOf[e] >= 0) out.timed.push({ e, limit: limitOf(e), in: from <= 0 ? 0 : T(from), out: tailOut(Math.max(0, Math.min(endX, from + w.len[e]))) });
    // The places where a train on another track would touch this one, from when its way there is set until its tail is off.
    for (const [e, d, from] of walked) for (const f of w.foulOn.get(e) ?? []) {
      const near = from + (d > 0 ? f.lo : w.len[e] - f.hi), far = from + (d > 0 ? f.hi : w.len[e] - f.lo);
      if (far <= -L || near >= endX) continue;
      out.foul.push({ at: f.at, in: near <= 0 ? 0 : Math.max(0, T(near) - this.booking.routeLead), out: tailOut(Math.max(0, far)) });
    }
    // Block signals of the plain line (quick.gd _blocks).
    const sigs = [];
    for (const [e, d, from] of walked) {
      const isRoad = w.roadOfEdge[e] >= 0;
      if (isRoad && from < 0) continue;
      for (const [s, auto, id] of w.signalsOn.get(e * 2 + (d > 0 ? 1 : 0)) ?? []) { const q = from + s; if (q > 0 && q < endX) sigs.push([q, auto && !isRoad, id]); }
    }
    sigs.sort((p, q) => p[0] - q[0]);
    const comfort = t.service_decel * w.control.comfort, dx = r.prof.dx;
    for (let i = 0; i < sigs.length - 1; i++) {
      if (!sigs[i][1]) continue;
      const q = sigs[i][0], v = 2 * dx / Math.max(.01, at(r.prof, Math.min(endX, q + dx)) - at(r.prof, Math.max(0, q - dx)));
      const sight = v * v / (2 * comfort) + v * w.control.anticipation + 6, beyond = sigs[i + 1][0] + L;
      out.sig.push({ id: sigs[i][2], head: T(q), sight: T(Math.max(0, q - sight)), clear: beyond <= endX ? T(beyond) : end + 30, open: beyond > endX });
    }
    // Single-line sections, in the order they are met.
    let cur = -1, entry = null;
    for (const [e, d, from] of walked) {
      const s = w.sectionOf[e];
      if (s !== cur) { cur = s; if (s >= 0) { entry = { sec: s, from, to: from, list: [], autos: 0 }; out.sec.push(entry); } }
      if (s >= 0) { entry.to = from + w.len[e]; entry.list.push([e, d]); for (const [, auto] of w.signalsOn.get(e * 2 + (d > 0 ? 1 : 0)) ?? []) if (auto) entry.autos++; }
    }
    out.sec = out.sec.map(e => ({ sec: e.sec, path: this.pathId(e.list), autos: e.autos, enter: Math.max(e.from > 0 ? 0 : -1, T(Math.max(0, e.from)) - this.booking.routeLead), exit: tailOut(e.to), inside: e.from < 0 || e.to >= endX }));
    // The pointwork at each station's ends.
    const near = new Map();
    let since = Infinity, side = -1; const gap = walked.map(() => [Infinity, -1]);
    for (let i = 0; i < walked.length; i++) {
      const [e, d] = walked[i], road = w.roadOfEdge[e];
      if (road >= 0) { since = 0; side = w.roads[road].at * 2 + (d > 0 ? 1 : 0); } else { gap[i] = [since, side]; since += w.len[e]; }
    }
    since = Infinity;
    for (let i = walked.length - 1; i >= 0; i--) {
      const [e, d] = walked[i], road = w.roadOfEdge[e];
      if (road >= 0) { since = 0; side = w.roads[road].at * 2 + (d > 0 ? 0 : 1); } else { if (since < gap[i][0]) gap[i] = [since, side]; since += w.len[e]; }
    }
    for (let i = 0; i < walked.length; i++) {
      const [e, d, from] = walked[i];
      if (w.roadOfEdge[e] >= 0 || w.sectionOf[e] >= 0 || gap[i][0] > NEAR || from + w.len[e] <= 0) continue;
      if (!near.has(gap[i][1])) near.set(gap[i][1], { list: [], from, to: from });
      const n = near.get(gap[i][1]); n.list.push([e, d]); n.from = Math.min(n.from, from); n.to = Math.max(n.to, from + w.len[e]);
    }
    for (const [sideKey, n] of near) out.throat.push({ side: sideKey, path: this.pathId(n.list), enter: T(Math.max(0, n.from)), leave: tailOut(n.to) });
    return out;
  }
}
