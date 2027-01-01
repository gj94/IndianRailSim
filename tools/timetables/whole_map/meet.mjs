// More overtakes without touching the published times: made-up trains of the day are laid down at other times, where real ones pass them or they pass others:
//   node meet.mjs --model=<model.json> --catalogue=<rows.json> --keep=<plan.json> --plan=<plan.json> [--within=90] [--rounds=2] [--cap=145] [--real=10] [--wait=.07] [--ease=0] [--set=name:number,...]
// A made-up train may go `within` minutes from where it is, a real one as far as `real` minutes from its own time (no farther than now if it is beyond that). An overtake is worth one,
// a minute stood costs `wait`; a stopping train leaves no longer gap between trains and calls nowhere at night where it did not before (fine() in mend.mjs). No other train moves.
// `ease`: what each train more than `cap` costs for every minute it is there, as a run counts them; then only made-up trains that run in such a minute are moved.
import fs from 'node:fs'; import { createHash } from 'node:crypto';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf } from './trains.mjs'; import { Day } from './planner.mjs'; import { revive } from './kept.mjs'; import { BOOK } from './settings.mjs';
import { overtakes } from './figures.mjs'; import { counted, fine, there } from './mend.mjs'; import { crowd } from './crowd.mjs';

const arg = Object.fromEntries(process.argv.slice(2).map(a => { const m = a.match(/^--([^=]+)=?(.*)$/); return [m[1], m[2] || true]; }));
for (const x of String(arg.set ?? '').split(',').filter(Boolean)) { const [k, v] = x.split(':'); if (typeof BOOK[k] !== 'number') throw new Error(`no setting ${k}`); BOOK[k] = +v; }
const t0 = performance.now(), secs = () => ((performance.now() - t0) / 1000).toFixed(0), CAP = +(arg.cap ?? 145), WITHIN = +(arg.within ?? 90), REAL = +(arg.real ?? 10), WAIT = +(arg.wait ?? .07), EASE = +(arg.ease ?? 0);
const w = new Railway(arg.model), runs = new Runs(w, new Physics(w), BOOK), day = new Day(w, runs), rows = JSON.parse(fs.readFileSync(arg.catalogue, 'utf8')).services, old = JSON.parse(fs.readFileSync(arg.keep, 'utf8')).trains;
const trains = rows.map((r, i) => trainOf(w, r, i)).filter(t => !t.error), by = new Map(trains.map(t => [t.key, t]));
for (const t of trains) if (t.row.forms) { const n = by.get(t.row.forms); if (n?.prev) throw new Error(`${n.key} is formed by ${n.prev.key} and by ${t.key}`); if (n) { t.next = n; n.prev = t; } }
for (const t of trains) if (old[t.key]) { const p = revive(w, runs, day, t, old[t.key]); if (p) day.lay(t, p); }
for (const t of trains) if (day.plans.has(t.index)) day.lay(t, day.lift(t));
const clashes = () => trains.filter(t => day.plans.has(t.index) && day.against(t, day.plans.get(t.index)).size);
{ const c = clashes(); if (c.length) throw new Error(`the plan kept has trains in each other's way: ${c.map(t => t.key).join(' ')}`); }
const passes = () => overtakes(w, trains.filter(t => day.plans.has(t.index)).map(tr => ({ tr, p: day.plans.get(tr.index) }))).length;
const booked = (t, p) => p.stands.slice(1, -1).reduce((a, s) => a + Math.max(0, s.dep - s.arr - t.nodes[s.k].dwell), 0) / 60, off = (t, p) => Math.abs(day.middle(t, p)) / 60;
const had = counted(day, trains).most, crowded = () => crowd(day, trains).most > CAP || counted(day, trains).most > Math.max(CAP, had);
const over = () => EASE && EASE * counted(day, trains).at.reduce((a, v) => a + Math.max(0, v - CAP), 0);
const waits = () => trains.reduce((a, t) => a + (day.plans.has(t.index) ? booked(t, day.plans.get(t.index)) : 0), 0) / 60;
let now = passes(); console.log(`${day.count} trains, ${now} overtakes, ${waits().toFixed(1)} h stood for others, at once ${crowd(day, trains).most}, as a run counts them ${had}`);
for (let round = 1; round <= +(arg.rounds ?? 2); round++) {
  let n = 0; const list = trains.filter(t => day.plans.has(t.index) && !t.prev && !t.next && !t.row.on_time && !(t.key.endsWith('Y') && t.key.length > 4));
  for (const t of [...list.filter(t => t.row.evidence === 'invented'), ...list.filter(t => t.row.evidence !== 'invented')]) {
    if (EASE) { const { at: n } = counted(day, trains), [a, b] = there(day, t); if (t.row.evidence !== 'invented' || !n.slice(a, b + 1).some(v => v > CAP)) continue; }
    const made = t.row.evidence === 'invented', mine = day.plans.get(t.index), at = made ? mine.stands[0].arr : day.own(t), was = off(t, mine), most = t.most; let best = null;
    const base = now - WAIT * booked(t, mine) - (made ? 0 : .03 * was) - over(), reach = made ? WITHIN : REAL, step = made ? 5 : 3; day.lift(t);
    for (let d = -reach; d <= reach; d += step) {
      const want = Math.round((at + d * 60) / 60) * 60; if (want < 0 || want > 86340) continue;
      t.sentTo = want; t.most = Math.max(most, Math.abs(want - day.own(t)) + 3600); const p = day.solve(t, { relax: 1, narrow: 120 }); t.sentTo = undefined; t.most = most;
      if (!p.stands || !made && off(t, p) > Math.max(REAL, was) || !fine(day, trains, t, mine, p)) continue;
      day.lay(t, p); const all = passes(), worth = all - WAIT * booked(t, p) - (made ? .004 * Math.abs(d) : .03 * off(t, p)) - over(); if (worth > (best?.worth ?? base + .3) && !crowded()) best = { p, worth, all }; day.lift(t);
    }
    if (best) { best.p.step = mine.step ?? 0; day.lay(t, best.p); now = best.all; n++; } else day.lay(t, mine);
  }
  console.log(`round ${round}: ${n} moved, ${now} overtakes, ${waits().toFixed(1)} h stood for others, ${secs()} s`); if (!n) break;
}
const bad = clashes(); console.log(`${day.count} services, ${(now / day.count).toFixed(2)} overtakes for each; at once ${crowd(day, trains).most}, as a run counts them ${counted(day, trains).most}; ${bad.length} run into another`);
const hash = row => createHash('sha1').update(JSON.stringify(row)).digest('hex').slice(0, 16);
if (!bad.length) fs.writeFileSync(arg.plan, JSON.stringify({ trains: Object.fromEntries(trains.filter(t => day.plans.has(t.index)).map(t => { const p = day.plans.get(t.index); return [t.key, { id: old[t.key]?.id, row: hash(t.row), cost: p.cost, ...(BOOK.realFar ? { far: BOOK.realFar } : {}), step: p.step ?? 0, stands: p.stands.map(s => [s.k, w.roads[s.road].id, s.arr, s.dep, s.lead]) }]; })) }));
