// Read-only analysis of real replay samples, independent of the dispatcher.
// Each line has its own chainage axis, 400 km apart (the Kottayam line starts 400 km up). The first, the coast,
// runs from about -200 km at Kozhikode to 280 km at Nagercoil: all that is negative is on it.
const axisAt = x => Math.max(0, Math.floor((x + 20000) / 400000));
// A sample is [clock, [[id, centre chainage, head chainage, tail chainage, direction], ...]].
// Crossings are opposing train-centre passes. An overtake must reverse the
// order of TWO FULL formations; nose/centre shuffling in a yard is insufficient.
export class TrafficEncounters {
  pairs = new Map();
  events = [];
  clock = null;
  sample([clock, rows]) {
    if (!Number.isFinite(clock) || this.clock !== null && (clock <= this.clock || clock - this.clock > 2.01)) throw Error('Discontinuous traffic recording');
    this.clock = clock;
    const present = new Set();
    const sorted = [...rows].sort((a, b) => a[0].localeCompare(b[0], 'en'));
    for (let i = 0; i < sorted.length; i++) for (let j = i + 1; j < sorted.length; j++) {
      const a = sorted[i], b = sorted[j], key = a[0] + '|' + b[0];
      present.add(key);
      const old = this.pairs.get(key);
      const extentOrder = Math.min(a[2], a[3]) > Math.max(b[2], b[3]) + 1 ? 1
        : Math.max(a[2], a[3]) < Math.min(b[2], b[3]) - 1 ? -1 : 0;
      let state = old;
      // Trains on different axes cannot be compared, and a train changing line
      // jumps axis: start the pair afresh instead of reading that as a pass.
      const axis = r => axisAt(Math.min(r[1], r[2], r[3])) === axisAt(Math.max(r[1], r[2], r[3])) ? axisAt(r[1]) : -1;
      if (axis(a) < 0 || axis(a) !== axis(b)) { this.pairs.delete(key); continue; }
      if (!state || a[4] !== state.a[4] || b[4] !== state.b[4]) {
        state = {a, b, clock, order: extentOrder, candidate: null, crossed: false};
        this.pairs.set(key, state);
        continue;
      }
      const before = state.a[1] - state.b[1], after = a[1] - b[1];
      const aligned = () => {
        const ratio = Math.max(0, Math.min(1, before / (before - after)));
        return {time: state.clock + ratio * (clock - state.clock), chainage_m: state.a[1] + ratio * (a[1] - state.a[1]), a: a[0], b: b[0]};
      };
      if (a[4] !== b[4]) {
        if (!state.crossed && before * a[4] < 0 && after * a[4] >= 0) {
          this.events.push({...aligned(), kind: 'crossing'});
          state.crossed = true;
        }
      } else {
        if (!state.order && extentOrder) state.order = extentOrder;
        if (state.order && before * state.order > 0 && after * state.order <= 0) state.candidate = aligned();
        if (after * state.order > 0) state.candidate = null;
        if (extentOrder && state.order && extentOrder !== state.order && state.candidate) {
          this.events.push({...state.candidate, kind: 'overtake', overtaker: extentOrder * a[4] > 0 ? a[0] : b[0], cleared: clock});
          state.order = extentOrder;
          state.candidate = null;
        }
      }
      state.a = a; state.b = b; state.clock = clock;
    }
    // Spawning, terminating and depot entry reset comparisons, not fabricate passes.
    for (const key of this.pairs.keys()) if (!present.has(key)) this.pairs.delete(key);
  }
}

export function locationAt(chainage, stations) {
  const nearest = [...stations].sort((a, b) => Math.abs(a.s - chainage) - Math.abs(b.s - chainage))[0];
  if (nearest && Math.abs(nearest.s - chainage) <= nearest.half) return {station: nearest.code, location: nearest.name};
  const before = stations.findLast(s => s.s <= chainage), after = stations.find(s => s.s > chainage);
  // Only stations on the same line (chainage axis) bound a stretch of track.
  if (before && after && Math.abs(after.s - before.s) < 100000) return {station: '', location: `Between ${before.name} and ${after.name}`};
  return {station: '', location: `Near ${nearest?.name ?? 'route boundary'}`};
}

// Encounters between trains in service: both must have left their origin. A rake
// standing at its first platform, or coming out of its depot to it (Job C Stage
// 2), is not being overtaken or crossed. `services` is an audit's services table
// (actual_departures[0] in world seconds; a train that never left counts as not yet).
export function inService(events, services) {
  const left = id => {
    const d = services?.[id]?.actual_departures?.[0];
    return d != null && d >= 0 ? d : Infinity;
  };
  return events.filter(e => e.time >= left(e.a) && e.time >= left(e.b));
}
