import { BOOK } from './settings.mjs';
// A train of a kept plan (plan.mjs --plan=) as the planner lays it down: the same roads and times, the runs between them made anew.
// Where the track has changed since, it comes in when the new run ends. If a stop is then too short by up to PASSED seconds, it leaves so much
// later, and later on until a longer stop takes it up; with more to make up it is not kept.
const PASSED = 60;
export function revive(w, runs, day, t, o) {
  if (o.stands.some(s => !w.roadOf.has(s[1]))) return null; // a road that is no longer on the map
  if ([0, -1].some(x => t.nodes.at(x).door && !t.nodes.at(x).door.includes(o.stands.at(x)[1]))) return null; // nor one that the portal does not lead to
  const legs = [], came = new Map(), left = new Map(), away = s => left.get(s) ?? s[3];
  for (let x = 1; x < o.stands.length; x++) {
    const a = o.stands[x - 1], b = o.stands[x], v = runs.get(t.t, t.cls, t.nodes, a[0], w.roadOf.get(a[1]), day.stops(t, a[0]), b[0], w.roadOf.get(b[1]), day.stops(t, b[0]));
    const run = v && runs.at(v, away(a), day.shape(t).recover[b[0]]); if (!run) return null;
    const arr = away(a) + run.end;
    if (Math.abs(arr - b[2]) > 1) {
      const short = x < o.stands.length - 1 ? t.nodes[b[0]].dwell - (b[3] - arr) : 0;
      if (short > PASSED || x === o.stands.length - 1 && t.next && day.after1(t) && day.after1(t).stands[0].dep - arr < day.turn(t)) return null;
      came.set(b, arr);
    }
    if (x < o.stands.length - 1) { const short = t.nodes[b[0]].dwell - (b[3] - (came.get(b) ?? b[2])); if (came.has(b) && short > .5) left.set(b, b[3] + Math.ceil(short)); }
    legs.push({ run, at: away(a) });
  }
  const far = (BOOK.realFar - (o.far ?? 0)) * day.far(t, o.stands[0][2]); // (the plan may have been made at another price)
  return { cost: o.cost + far, stands: o.stands.map(s => ({ k: s[0], road: w.roadOf.get(s[1]), arr: came.get(s) ?? s[2], dep: came.has(s) && s === o.stands.at(-1) ? Math.max(s[3], came.get(s)) : away(s), lead: s[4] })), runs: legs };
}
