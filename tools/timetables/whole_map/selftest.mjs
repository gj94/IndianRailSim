// The planner's running times and block signals against the game's own (physics_booking.gd),
// on the runs tools/export_plan_model.gd wrote: node selftest.mjs <model.json>
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
const w = new Railway(process.argv[2]), p = new Physics(w);
// The game steps along the rail in short pieces and the planner in others: a tenth of a second on a run and three tenths at a
// signal are far inside every margin of settings.mjs (30 s at a signal).
const NEAR = { time: .1, signal: .3 };
let none = 0, wrong = 0, worst = 0, n = 0, bad = 0, sigs = 0, sigWorst = 0;
for (const s of w.samples) {
  const t = w.fleet.get(s.train), nodes = s.stations.map((st, k) => {
    const next = s.stations[k + 1], before = s.stations[k - 1];
    const way = (a, b) => { const l = w.linkBetween(a, b); return l ? [l.from_dir, l.to_dir] : [Math.sign(w.stations[b].s - w.stations[a].s), Math.sign(w.stations[b].s - w.stations[a].s)]; };
    return { st, dirIn: before === undefined ? way(st, next)[0] : way(before, st)[1], dirOut: next === undefined ? way(before, st)[1] : way(st, next)[0] };
  });
  // Every road at either end: the quickest by the routing's own estimate is the one the game takes.
  const runs = new Runs(w, p, { allowance: { x: .07 } });
  let best = null, cost = Infinity;
  for (const ra of w.stations[nodes[0].st].roadIds) for (const rb of w.stations[nodes.at(-1).st].roadIds) {
    if (!w.allows(ra, nodes[0].dirOut) || !w.allows(rb, nodes.at(-1).dirIn)) continue;
    const fits = r => w.roads[r].face && w.roads[r].room >= t.length - .001;
    if ((s.stop_a && !fits(ra)) || (s.stop_b && !fits(rb))) continue;
    const via = nodes.slice(1, -1).map(x => new Set(w.stations[x.st].roadIds.filter(r => w.allows(r, x.dirIn)).map(r => r * 2 + (x.dirIn > 0 ? 1 : 0))));
    const h = p.route(t, ra, nodes[0].dirOut, s.stop_a, via, rb, nodes.at(-1).dirIn, s.stop_b);
    if (h && h.at(-1).cost < cost - 1e-9) { cost = h.at(-1).cost; best = runs.get(t, 'x', nodes, 0, ra, s.stop_a, nodes.length - 1, rb, s.stop_b); }
  }
  // No run in the game and none here (a journey that turns back on itself): they agree.
  if (!s.minimum.length && !(best && best[0])) { none++; continue; }
  if (!s.minimum.length || !best || !best[0]) { console.log('no run', s.train, s.stations.map(i => w.stations[i].code).join('-'), s.minimum.length, !!best, [...runs.failed].slice(0, 3)); bad++; continue; }
  const run = best.length > 1 ? best.find(v => v.state === w.timedState(s.clock).join()) : best[0];
  n++;
  run.marks.forEach((m, i) => { const d = i === run.marks.length - 1 ? Math.abs(run.minimum - s.minimum[i]) : Math.abs(m / 1.07 - s.minimum[i]); if (d > worst) worst = d; if (d > NEAR.time) console.log('differs', s.train, w.stations[s.stations[0]].code, w.stations[s.stations[i]].code, d.toFixed(3)); });
  s.signals.forEach((x, i) => { sigs++; const y = run.sig[i]; if (!y || w.signalNames[y.id] !== x[0]) { wrong++; console.log('signal', x[0], y && w.signalNames[y.id]); return; } sigWorst = Math.max(sigWorst, Math.abs(y.head - x[1]), Math.abs(y.sight - x[2]), x[3] >= 0 ? Math.abs(y.clear - x[3]) : 0); });
}
console.log(`SELFTEST ${n} runs, ${bad} in only one of the two, ${none} in neither; ${wrong} signals wrong; times within ${worst.toExponential(2)} s, ${sigs} signals within ${sigWorst.toExponential(2)} s of the game's`);
process.exit(!n || bad || wrong || worst > NEAR.time || sigWorst > NEAR.signal ? 1 : 0);
