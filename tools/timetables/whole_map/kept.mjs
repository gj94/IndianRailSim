// A train of a kept plan (plan.mjs --plan=) as the planner lays it down: the same roads and times, the runs between them made anew.
export function revive(w, runs, day, t, o) {
  const legs = [];
  for (let x = 1; x < o.stands.length; x++) {
    const a = o.stands[x - 1], b = o.stands[x], v = runs.get(t.t, t.cls, t.nodes, a[0], w.roadOf.get(a[1]), day.stops(t, a[0]), b[0], w.roadOf.get(b[1]), day.stops(t, b[0]));
    const run = v && runs.at(v, a[3], day.shape(t).recover[b[0]]); if (!run) return null;
    legs.push({ run, at: a[3] });
  }
  return { cost: o.cost, stands: o.stands.map(s => ({ k: s[0], road: w.roadOf.get(s[1]), arr: s[2], dep: s[3], lead: s[4] })), runs: legs };
}
