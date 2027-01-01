// The railway as the whole-map planner uses it (docs/whole-map/planner.md): the file
// tools/export_plan_model.gd writes, with every name turned into a number.
import fs from 'node:fs';

export class Railway {
  constructor(path, more = {}) {
    const d = { ...JSON.parse(fs.readFileSync(path, 'utf8')), ...more };
    this.signature = d.signature; this.control = d.control; this.fleetRows = d.fleet; this.samples = d.samples; this.portals = d.portals; this.timed = d.timed;
    // Edges.
    this.edgeIds = Object.keys(d.edges).sort();
    this.edgeOf = new Map(this.edgeIds.map((e, i) => [e, i]));
    const n = this.edgeIds.length;
    this.len = new Float64Array(n); this.limit = new Float64Array(n); this.base = new Float64Array(n); this.timedOf = new Int32Array(n).fill(-1); this.sectionOf = new Int32Array(n).fill(-1);
    this.sectionNames = []; const sec = new Map();
    this.edgeIds.forEach((id, i) => {
      const e = d.edges[id];
      this.len[i] = e[0]; this.limit[i] = e[1]; this.base[i] = e[2]; this.timedOf[i] = e[3];
      if (e[4]) { if (!sec.has(e[4])) { sec.set(e[4], this.sectionNames.length); this.sectionNames.push(e[4]); } this.sectionOf[i] = sec.get(e[4]); }
    });
    // Signals facing a train that runs `dir` over an edge: [metres from where it comes in, automatic].
    this.signalsOn = new Map(); this.signalNames = []; this.signalOf = new Map();
    for (const key of Object.keys(d.signals).sort()) {
      const [id, dir] = key.split('|');
      this.signalsOn.set(this.edgeOf.get(id) * 2 + (dir === '1' ? 1 : 0), d.signals[key].map(([at, auto]) => {
        const name = `${id}|${dir}|${at.toFixed(0)}`; this.signalOf.set(name, this.signalNames.length); this.signalNames.push(name);
        return [at, auto, this.signalNames.length - 1];
      }));
    }
    // Stations and their roads.
    if (!d.stations[0].yard) throw new Error('The export has no ways between yards and platforms: export the railway again (tools/export_plan_model.gd)');
    this.stations = d.stations; this.codeOf = new Map(d.stations.map((s, i) => [s.code, i]));
    this.roads = []; this.roadOf = new Map(); this.roadOfEdge = new Int32Array(n).fill(-1);
    this.stations.forEach((s, i) => {
      s.index = i;
      s.roadIds = s.roads.map((id, k) => {
        const r = { ...d.roads[id], id, index: this.roads.length, edge: this.edgeOf.get(id), at: i, storage: s.storage[k], serves: s.serves[k], out: [null, null] };
        r.station = i; r.room = Math.max(0, r.face ? r.hi - r.lo : r.phi - r.plo);
        this.roads.push(r); this.roadOf.set(id, r.index); this.roadOfEdge[r.edge] = r.index;
        return r.index;
      });
      s.faces = s.roadIds.filter(r => this.roads[r].face).length;
    });
    // Track routes from each road, running each way, to the next stations' roads.
    for (const key of Object.keys(d.links)) {
      const [id, dir] = key.split('|'); const r = this.roads[this.roadOf.get(id)];
      r.out[dir === '1' ? 1 : 0] = d.links[key].map(([to, toDir, edges, dirs]) => ({ to: this.roadOf.get(to), dir: toDir, edges: edges.map(e => this.edgeOf.get(e)), dirs }));
    }
    // Where two trains on two tracks would touch though no points join them (sim/track_fouling.gd): for every edge the
    // places on it, each with its number and side; the other side of the same number must be empty.
    if (!d.fouling) throw new Error('The export has no list of the tracks that foul each other: export the railway again (tools/export_plan_model.gd)');
    this.foulOn = new Map(); this.foulNames = []; this.foulWide = [];
    // (Places of the second list count only if one of the two trains is wide: Fouling.wide, where the line into Chennai is on.)
    for (const [[a, a0, a1, b, b0, b1], wide] of [...d.fouling.map(r => [r, false]), ...(d.fouling_wide ?? []).map(r => [r, true])]) {
      if (!this.edgeOf.has(a) || !this.edgeOf.has(b)) continue; // a depot track or crossover on no way that is planned
      const i = this.foulNames.length; this.foulNames.push(`${a}/${b}`); this.foulWide.push(wide);
      for (const [e, lo, hi, side] of [[a, a0, a1, 0], [b, b0, b1, 1]]) { const k = this.edgeOf.get(e); if (!this.foulOn.has(k)) this.foulOn.set(k, []); this.foulOn.get(k).push({ at: i * 2 + side, lo, hi }); }
    }
    // The graph of stations: [to, metres, link].
    this.graph = d.graph;
    this.fleet = new Map();
    let k = 0;
    for (const key of Object.keys(d.fleet)) this.fleet.set(key, { ...d.fleet[key], key, index: k++ });
    // The way out of a neighbouring pair of stations on one line, for the running direction.
  }
  allows(r, d) { const x = this.roads[r].dirs; return x === 0 || x === d; }
  // Whether a train running `d` can come to a road from its own main and go on to it again without using the
  // rail of the main the other way: so a loop between the two mains is on the side of both. Its label counts too:
  // on single line, and among the many roads of a large station, every way shares some rail.
  ownSide(r, d) {
    const R = this.roads[r], key = r * 2 + (d > 0 ? 1 : 0); this._own ??= new Map();
    let v = this._own.get(key); if (v !== undefined) return v;
    const S = this.stations[R.at], mine = this.roadOf.get(S.main[String(d)]), other = this.roadOf.get(S.main[String(-d)]);
    if (r === mine || R.lane === (d > 0 ? 'D' : 'U') || other === undefined || mine === undefined || mine === other) v = true;
    else if (r === other) v = false;
    else {
      const main = (at, dir) => this.roadOf.get(this.stations[at].main[String(dir)]), cell = dir => (dir > 0 ? 1 : 0);
      // The rail of the other main: its straight way in and out, on to the neighbours' mains the same way.
      const rail = new Set([this.roads[other].edge]);
      for (const l of this.roads[other].out[cell(-d)] ?? []) if (l.to === main(this.roads[l.to].at, l.dir)) for (const e of l.edges) rail.add(e);
      for (const [n] of this.graph[S.index]) for (const l of this.roads[main(n, -d)]?.out[cell(-d)] ?? []) if (l.to === other) for (const e of l.edges) rail.add(e);
      const clear = l => !l.edges.some(e => rail.has(e));
      const out = (R.out[cell(d)] ?? []).some(clear), into = this.graph[S.index].some(([n]) => this.stations[n].roadIds.some(a => (this.roads[a].out[cell(d)] ?? []).some(l => l.to === r && clear(l))));
      v = out && into;
    }
    this._own.set(key, v); return v;
  }
  centre(r) { const x = this.roads[r]; return ((x.face ? x.lo + x.hi : x.plo + x.phi)) * .5; }
  marker(r, d, length) { return this.centre(r) + d * length * .5; }
  // The places a train of some length shuts while it stands on a road, by the way it faces.
  foulStanding(r, d, length) {
    const all = this.foulOn.get(this.roads[r].edge); if (!all) return [];
    const head = this.marker(r, d, length), tail = head - d * length, lo = Math.min(head, tail), hi = Math.max(head, tail);
    return all.filter(f => f.lo < hi && f.hi > lo).map(f => f.at);
  }
  // An edge's limit under a state of the timed limits (-1: as built).
  edgeLimit(e, state) {
    const z = this.timedOf[e];
    if (state === null || z < 0) return this.limit[e];
    const v = state[z];
    return v < 0 ? this.base[e] : Math.min(this.base[e], this.timed[z].variants[v].limit);
  }
  // The lowest limit in force on an edge at any moment from one clock time to another (seconds).
  limitDuring(e, from, to) {
    if (this.timedOf[e] < 0) return this.limit[e];
    this.changes ??= [...new Set(this.timed.flatMap(z => z.variants.flatMap(v => [v.from * 60, v.to * 60])))];
    let v = Math.min(this.edgeLimit(e, this.timedState(from)), this.edgeLimit(e, this.timedState(to)));
    for (const c of this.changes) for (let m = c + Math.ceil((from - c) / 86400) * 86400; m <= to; m += 86400) v = Math.min(v, this.edgeLimit(e, this.timedState(m)));
    return v;
  }
  // Whether a timed limit changes between two clock times.
  changesIn(from, to) { this.limitDuring(this.timedOf.findIndex(z => z >= 0), 0, 0); return this.changes.some(c => c + Math.ceil((from - c) / 86400) * 86400 <= to); }
  // The variant of each timed limit in force at a clock time.
  timedState(clock) {
    const minute = ((clock / 60) % 1440 + 1440) % 1440;
    return this.timed.map(z => {
      let on = -1;
      z.variants.forEach((v, i) => { if (on < 0 && (v.from <= v.to ? minute >= v.from && minute < v.to : minute >= v.from || minute < v.to)) on = i; });
      return on;
    });
  }
  // The shortest way over the graph of stations.
  shortest(a, b) {
    const best = new Map([[a, 0]]), back = new Map(), open = [a], done = new Set();
    while (open.length) {
      let k = 0;
      for (let x = 1; x < open.length; x++) if (best.get(open[x]) < best.get(open[k])) k = x;
      const at = open.splice(k, 1)[0];
      if (done.has(at)) continue;
      done.add(at);
      if (at === b) break;
      for (const [to, m] of this.graph[at]) {
        const c = best.get(at) + m;
        if (c < (best.get(to) ?? Infinity)) { best.set(to, c); back.set(to, at); open.push(to); }
      }
    }
    if (!best.has(b)) return [];
    const path = [b];
    while (path[0] !== a) path.unshift(back.get(path[0]));
    return path;
  }
  linkBetween(a, b) { for (const e of this.graph[a]) if (e[0] === b) return Object.keys(e[2]).length ? e[2] : null; return null; }
}
