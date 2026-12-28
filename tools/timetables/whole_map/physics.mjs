// Running times of a train over its actual roads: the timetable checks' own physics
// (tools/tt_builder/check/running.gd and routing.gd) carried over line for line, so that
// what is planned here is what the checks and the sim's driver make of it. selftest()
// compares the two on the runs the exporter wrote.
const STEP = 10;

export class Physics {
  constructor(railway) { this.w = railway; this.c = railway.control; this.hopCache = new Map(); }

  power(t, v) { return (v < t.max_speed ? Math.min(t.mass * t.max_accel, t.max_power / Math.max(v, 1)) / t.mass : 0) - (.006 + .00004 * t.drag_factor * v * v); }

  run(t, pieces, endX, stopStart, stopEnd, marks, roadFrom, zoneFrom) {
    const { limit_margin: LM, comfort: CF, anticipation: AN } = this.c;
    const length = t.length, vmax = t.max_speed;
    const cells = Math.max(1, Math.ceil(endX / STEP)), dx = endX / cells, n = cells + 1;
    const env = new Float64Array(n).fill(Math.max(0, vmax - LM));
    const merged = [];
    for (const p of pieces) {
      if (p[1] <= p[0]) continue;
      const last = merged[merged.length - 1];
      if (last && Math.abs(last[2] - p[2]) < 1e-6 && Math.abs(last[1] - p[0]) < .01) last[1] = p[1]; else merged.push([p[0], p[1], p[2]]);
    }
    for (const p of merged) {
      if (p[2] >= vmax) continue;
      const target = Math.max(0, p[2] - LM), first = Math.max(0, Math.ceil(p[0] / dx - 1e-9)), last = Math.min(n - 1, Math.floor((p[1] + length) / dx + 1e-9));
      for (let i = first; i <= last; i++) if (target < env[i]) env[i] = target;
    }
    const comfort = t.service_decel * CF, reach = vmax * vmax / (2 * comfort) + vmax * AN + 12;
    let previous = Infinity;
    for (const p of merged) {
      const limit = p[2], board = p[0];
      if (limit < previous && limit < vmax && board > 0) {
        const end = Math.max(0, limit - LM);
        for (let i = Math.min(n - 1, Math.floor(board / dx - 1e-9)); i >= 0; i--) {
          const d = Math.max(0, board - i * dx - 12);
          const v = -AN * comfort + Math.sqrt(AN * AN * comfort * comfort + end * end + 2 * comfort * d);
          const cap = d - AN * v >= 0 ? Math.max(end, v) : end;
          if (cap >= vmax) break;
          if (cap < env[i]) env[i] = cap;
          if (board - i * dx > reach) break;
        }
      }
      previous = limit;
    }
    if (stopEnd) {
      const fd = Math.min(.18, comfort), fs = 2.5, fdist = fs * fs / (2 * fd);
      for (let i = n - 1; i >= 0; i--) {
        const room = endX - i * dx - .35;
        let cap = 0;
        if (room > 0) {
          const slow = -1.6 * fd + Math.sqrt(2.56 * fd * fd + 2 * fd * room);
          cap = room - 1.6 * slow < fdist ? slow : -1.6 * comfort + Math.sqrt(2.56 * comfort * comfort + fs * fs + 2 * comfort * (room - fdist));
        }
        if (cap >= env[i] && cap > vmax) break;
        if (cap < env[i]) env[i] = cap;
      }
    }
    const speed = new Float64Array(n);
    speed[0] = stopStart ? 0 : env[0];
    let ceiling = Infinity;
    for (let i = 1; i < n; i++) {
      const v = speed[i - 1], a = this.power(t, v), half = Math.sqrt(Math.max(0, v * v + a * dx));
      let next = Math.sqrt(Math.max(0, v * v + 2 * this.power(t, half) * dx));
      const x = i * dx, limit = Math.min(env[i], ceiling);
      if (next > limit) next = limit;
      if (stopEnd && x >= zoneFrom && ceiling === Infinity && v > 2.5 && (next < v - 1e-6 || x >= roadFrom)) ceiling = v;
      if (ceiling !== Infinity) ceiling = Math.min(ceiling, Math.max(2, next));
      speed[i] = next;
    }
    const times = new Float64Array(n);
    for (let i = 1; i < n; i++) { const both = speed[i - 1] + speed[i]; times[i] = times[i - 1] + (both > 1e-9 ? 2 * dx / both : 0); }
    if (stopEnd && n > 2) {
      let j = n - 1;
      while (j > 0 && speed[j - 1] > speed[j] + 1e-6) j--;
      const bucket = Math.max(1, Math.round(speed[j] * 2)), correction = t.stops[Math.min(t.stops.length, bucket) - 1], span = times[n - 1] - times[j];
      if (span > 0) for (let i = n - 1; i > j; i--) times[i] += correction * (times[i] - times[j]) / span;
    }
    const prof = { times, dx, endX, n };
    return { prof, marks: marks.map(m => at(prof, m)), seconds: times[n - 1] };
  }

  // --- the choice of roads (routing.gd _cost, _drop, _search, plan) ---
  k(t) {
    if (t.kFactor !== undefined) return t.kFactor;
    const v = t.max_speed * .5, pull = Math.max(.05, Math.min(t.mass * t.max_accel, t.max_power / Math.max(v, 1)) / t.mass - (.006 + .00004 * t.drag_factor * v * v));
    return t.kFactor = 1 / (t.service_decel * .45) + 1 / pull;
  }
  drop(from, to, t) { return to >= from - .5 ? 0 : (from - to) * (from - to) / (2 * from) * this.k(t) + t.length * (1 / to - 1 / from); }
  hop(t, r, d, link) {
    // Seconds from the edge of road r over the link to the edge of the next road, and the last limit.
    const w = this.w; let total = 0, prev = Math.min(t.max_speed, Math.max(1, w.limit[w.roads[r].edge]));
    for (const e of link.edges) { const here = Math.min(t.max_speed, Math.max(1, w.limit[e])); total += w.len[e] / here + this.drop(prev, here, t); prev = here; }
    return [total, prev];
  }
  // The quickest roads through `via` (each a list of road numbers that may be used), from road
  // `ra` running `da` to road `rb` running `db`. Returns {hops: [[road, dir, link], ...], rb} or null.
  route(t, ra, da, stopA, via, rb, db, stopB) {
    const w = this.w, lim = r => Math.min(t.max_speed, Math.max(1, w.limit[w.roads[r].edge]));
    let layer = new Map();
    let c0 = w.roads[ra].length * (stopA ? .5 : 1) / lim(ra);
    if (stopA && lim(ra) < t.max_speed) c0 += t.length * (1 / lim(ra) - 1 / t.max_speed);
    layer.set(ra * 2 + (da > 0 ? 1 : 0), { cost: c0, road: ra, dir: da, back: null, link: null });
    for (let k = 0; k <= via.length; k++) {
      const last = k === via.length, want = last ? null : via[k];
      const next = new Map();
      // One hop, or through another road of the same station first (a big station's yard).
      let front = [...layer.values()];
      for (let depth = 0; depth < 3 && front.length; depth++) {
        const more = [];
        for (const s of front) {
          for (const link of w.roads[s.road].out[s.dir > 0 ? 1 : 0] ?? []) {
            const hit = last ? link.to === rb && link.dir === db : want.has(link.to * 2 + (link.dir > 0 ? 1 : 0));
            const here = w.roads[link.to].at === w.roads[s.road].at;
            if (!hit && !here) continue;
            const [sec, limit] = this.hop(t, s.road, s.dir, link);
            const into = lim(link.to), whole = w.roads[link.to].length / into + this.drop(limit, into, t);
            const state = link.to * 2 + (link.dir > 0 ? 1 : 0);
            if (hit) {
              const cost = s.cost + sec + (last ? (stopB ? whole * .5 : this.drop(limit, into, t)) : whole);
              if (cost < (next.get(state)?.cost ?? Infinity)) next.set(state, { cost, road: link.to, dir: link.dir, back: s, link });
            } else more.push({ cost: s.cost + sec + whole, road: link.to, dir: link.dir, back: s, link });
          }
        }
        front = more;
      }
      if (!next.size) return null;
      layer = next;
    }
    let best = null;
    for (const s of layer.values()) if (!best || s.cost < best.cost) best = s;
    const hops = [];
    for (let s = best; s.back; s = s.back) hops.unshift(s);
    return hops;
  }
}

export function at(p, x) {
  const f = Math.min(Math.max(x, 0), p.endX) / p.dx, i = Math.min(p.n - 2, Math.floor(f)), w = f - i;
  return p.times[i] + (p.times[i + 1] - p.times[i]) * w;
}
