// How the catalogue's times fit the railway: for each train, its quickest booked journey (own
// calls and recovery time, nobody in the way) against the times given for it.
//   node fit.mjs <model.json> <catalogue.json> [minutes out, 20]
import fs from 'node:fs';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf, clock } from './trains.mjs'; import { Day } from './planner.mjs'; import { BOOK } from './settings.mjs';
const w = new Railway(process.argv[2]), rows = JSON.parse(fs.readFileSync(process.argv[3], 'utf8')).services, most = +(process.argv[4] ?? 20);
const day = new Day(w, new Runs(w, new Physics(w), BOOK));
let n = 0;
const found = [];
for (const [i, r] of rows.entries()) {
  const t = trainOf(w, r, i); if (t.error) { console.log(`${r.key} (${r.class}, ${r.must}): does not fit the railway: ${t.error}`); continue; }
  const sh = day.shape(t); if (sh.error) { console.log(`${r.key} (${r.class}, ${r.must}): ${sh.error} for ${t.t.stock} (${t.t.length.toFixed(0)} m)`); continue; }
  const at = a => a.k < 0 ? -t.entry.secs : a.k >= t.nodes.length ? sh.base.at(-1) + t.exit.secs : sh.base[a.k];
  const a = t.anchors[0]; let worst = null;
  for (let x = 1; x < t.anchors.length; x++) { const p = t.anchors[x - 1], q = t.anchors[x], need = (at(q) - at(p)) / 60, given = (q.s - p.s) / 60, late = need - given; if (late > 4 && (!worst || late > worst.late)) worst = { late, need, given, p, q }; }
  const z = t.anchors.at(-1), whole = ((at(z) - at(a)) - (z.s - a.s)) / 60;
  if (whole > most / 2 || whole < -most * 2 || (worst && worst.late > most / 2)) found.push([Math.abs(whole), `${r.key} (${r.class}, ${r.must}) ${a.name} ${clock(a.s)} - ${z.name} ${clock(z.s)}: ${((z.s - a.s) / 60).toFixed(0)} min given, ${((at(z) - at(a)) / 60).toFixed(0)} needed${worst ? `; most short ${worst.p.name}-${worst.q.name}, ${worst.given.toFixed(0)} given, ${worst.need.toFixed(0)} needed` : ''}`]);
}
found.sort((a, b) => b[0] - a[0]);
for (const f of found) console.log(f[1]);
console.log(`FIT ${found.length} of ${rows.length} trains out by more than the limit`);
