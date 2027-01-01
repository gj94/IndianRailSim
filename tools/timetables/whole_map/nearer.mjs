// One train at a time brought nearer to its published time, or given a path at all, after plan.mjs and close.mjs have laid down the day:
//   node nearer.mjs --model=<model.json> --catalogue=<rows.json> --keep=<plan.json> --plan=<plan.json> [--trains=key,...] [--most=15] [--tries=12] [--rounds=2] [--push=3] [--seed=1] [--set=name:number,...]
// For every train whose journey lies more than `most` minutes from its own time (or for `trains`): it is laid down at steps nearer to it, whoever is in the
// way is lifted and laid down again beside it, in changing order. A change stands when nobody loses his path and the day as a whole is
// no dearer; `realFar` in settings.mjs says what a published train's minutes away from its time cost.
// `push`: instead of the price, nobody beside it starts or ends more than so many minutes elsewhere than before.
import fs from 'node:fs'; import { createHash } from 'node:crypto';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf } from './trains.mjs'; import { Day } from './planner.mjs'; import { revive } from './kept.mjs'; import { BOOK } from './settings.mjs';

const arg = Object.fromEntries(process.argv.slice(2).map(a => { const m = a.match(/^--([^=]+)=?(.*)$/); return [m[1], m[2] || true]; }));
for (const x of String(arg.set ?? '').split(',').filter(Boolean)) { const [k, v] = x.split(':'); if (typeof BOOK[k] !== 'number') throw new Error(`no setting ${k}`); BOOK[k] = +v; }
const t0 = performance.now(), secs = () => ((performance.now() - t0) / 1000).toFixed(0), LOST = 1000;
const w = new Railway(arg.model), runs = new Runs(w, new Physics(w), BOOK), day = new Day(w, runs), rows = JSON.parse(fs.readFileSync(arg.catalogue, 'utf8')).services;
const trains = rows.map((r, i) => trainOf(w, r, i)).filter(t => !t.error), by = new Map(trains.map(t => [t.key, t])), byIndex = new Map(trains.map(t => [t.index, t]));
for (const t of trains) if (t.row.forms) { const n = by.get(t.row.forms); if (n?.prev) throw new Error(`${n.key} is formed by ${n.prev.key} and by ${t.key}`); if (n) { t.next = n; n.prev = t; } }
let seed = +(arg.seed ?? 1) * 7919 % 2147483647; const rnd = () => (seed = seed * 48271 % 2147483647) / 2147483647;
const old = JSON.parse(fs.readFileSync(arg.keep, 'utf8')).trains, again = list => { for (const t of new Set(list)) if (t && day.plans.has(t.index)) day.lay(t, day.lift(t)); };
for (const t of trains) if (old[t.key]) { const p = revive(w, runs, day, t, old[t.key]); if (p) day.lay(t, p); }
again(trains);
const clashes = list => list.filter(t => t && day.plans.has(t.index) && day.against(t, day.plans.get(t.index)).size);
{ const c = clashes(trains); if (c.length) throw new Error(`the plan kept has trains in each other's way: ${c.map(t => t.key).join(' ')}`); }
const off = t => { const p = day.plans.get(t.index); return p ? Math.abs(day.middle(t, p)) / 60 : Infinity; }, cost = t => day.plans.get(t.index)?.cost ?? LOST;
const wide = t => t.row.on_time ? { relax: 1, widen: 360 } : { relax: 1 }, before0 = trains.filter(t => day.plans.has(t.index)).length;

function bring(t) {
  const was = off(t);
  for (const step of [0, 10, -10, 20, -20, 30, -30]) {
    if (Math.abs(step) >= was) continue;
    for (let i = 0; i < +(arg.tries ?? 12); i++) {
      const mine = day.lift(t), soft = new Float64Array(rows.length);
      for (const o of trains) if (o !== t && day.plans.has(o.index)) soft[o.index] = (1 + o.rank + (o.row.on_time ? 3 : 0)) * (.4 + rnd() * 1.6);
      t.sentTo = t.row.on_time ? undefined : day.own(t) + step * 60; const p = day.solve(t, { relax: 1, narrow: 420, soft }); t.sentTo = undefined;
      const put = () => { if (mine) day.lay(t, mine); again([t, t.prev, t.next]); };
      if (!p.stands) { put(); break; }
      const others = [...day.against(t, p)].map(n => byIndex.get(n)); if (others.length > 14) { put(); continue; }
      const saved = others.map(o => [o, day.lift(o)]); let dear = (mine?.cost ?? LOST) + saved.reduce((s, x) => s + x[1].cost, 0), now = p.cost, whole = true; day.lay(t, p);
      for (const o of others.map(o => [rnd() - o.rank * .3 - (o.row.on_time ? .6 : 0), o]).sort((a, b) => a[0] - b[0]).map(x => x[1])) { const q0 = saved.find(x => x[0] === o)[1]; if (arg.push) o.sentTo = q0.stands[0].arr; const q = day.solve(o, arg.push ? { relax: 1, narrow: arg.push * 60 } : wide(o)); o.sentTo = undefined; if (!q.stands || arg.push && Math.max(Math.abs(q.stands[0].dep - q0.stands[0].dep), Math.abs(q.stands.at(-1).arr - q0.stands.at(-1).arr)) > arg.push * 60) { whole = false; break; } day.lay(o, q); now += q.cost; if (!arg.push && now > dear - .5) { whole = false; break; } }
      const all = [t, ...others], beside = all.flatMap(o => [o.prev, o.next]); again([...all, ...beside]);
      if (whole && !clashes([...all, ...beside]).length) return `${step >= 0 ? '+' : ''}${step}: ${was === Infinity ? 'no path' : was.toFixed(0)} to ${off(t).toFixed(0)} min, moved ${others.map(o => o.key).join(' ') || 'nobody'}, better by ${(dear - now).toFixed(0)}`;
      for (const o of all) if (day.plans.has(o.index)) day.lift(o); for (const [o, q] of saved) day.lay(o, q); if (mine) day.lay(t, mine); again([...all, ...beside]);
    }
  }
  return null;
}
for (let round = 1; round <= +(arg.rounds ?? 2); round++) {
  const named = typeof arg.trains === 'string' ? arg.trains.split(',').map(k => by.get(k)).filter(Boolean) : null;
  const list = (named ?? trains.filter(t => (t.row.evidence === 'published' || t.must === 'must') && off(t) > +(arg.most ?? 15))).sort((a, b) => off(b) - off(a)); let n = 0;
  for (const t of list) { const s = bring(t); if (s) { n++; console.log(`${t.key} ${s}, ${secs()} s`); } }
  console.log(`round ${round}: ${n} of ${list.length} brought nearer, ${secs()} s`); if (!n) break;
}
const gone = trains.length - trains.filter(t => day.plans.has(t.index)).length, bad = clashes(trains);
console.log(`${trains.length - gone} of ${trains.length} laid down (${before0} before), ${bad.length} run into another; without a path: ${trains.filter(t => !day.plans.has(t.index)).map(t => t.key).join(', ') || 'none'}`);
const hash = row => createHash('sha1').update(JSON.stringify(row)).digest('hex').slice(0, 16);
if (arg.plan && !bad.length) fs.writeFileSync(arg.plan, JSON.stringify({ trains: Object.fromEntries(trains.filter(t => day.plans.has(t.index)).map(t => { const p = day.plans.get(t.index); return [t.key, { id: old[t.key]?.id, row: hash(t.row), cost: p.cost, ...(BOOK.realFar ? { far: BOOK.realFar } : {}), step: p.step ?? 0, stands: p.stands.map(s => [s.k, w.roads[s.road].id, s.arr, s.dep, s.lead]) }]; })) }));
