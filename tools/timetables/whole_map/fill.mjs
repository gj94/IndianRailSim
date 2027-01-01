// A weekday's quiet hours filled with real trains that run on other days (candidates from weekday.py), after the weekday itself is laid down:
//   node fill.mjs --model=<model.json> --catalogue=<rows.json> --keep=<plan.json> --more=<candidates.json> --rows=<rows.json> --plan=<plan.json> [--cap=145] [--services=1000] [--near=15] [--push=5] [--quiet=CODE,...] [--set=name:number,...]
// A train is taken only at most `near` minutes from its published time (the middle of its journey). First those that fit without anybody moving, then those that need others
// moved: nobody of the day ends more than `push` minutes farther from his own time than he was when this began. Chosen by overtakes gained and by how quiet its hours
// are, on the stations of `quiet` alone if given; never more than `cap` trains at once as plan.mjs counts them, no higher peak than before as a run counts them, no more than `services` in all.
import fs from 'node:fs'; import { createHash } from 'node:crypto';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf, clock } from './trains.mjs'; import { Day } from './planner.mjs'; import { revive } from './kept.mjs'; import { BOOK } from './settings.mjs';
import { overtakes } from './figures.mjs'; import { counted } from './mend.mjs'; import { crowd } from './crowd.mjs';

const arg = Object.fromEntries(process.argv.slice(2).map(a => { const m = a.match(/^--([^=]+)=?(.*)$/); return [m[1], m[2] || true]; }));
for (const x of String(arg.set ?? '').split(',').filter(Boolean)) { const [k, v] = x.split(':'); if (typeof BOOK[k] !== 'number') throw new Error(`no setting ${k}`); BOOK[k] = +v; }
const t0 = performance.now(), secs = () => ((performance.now() - t0) / 1000).toFixed(0), J = f => JSON.parse(fs.readFileSync(f, 'utf8'));
const CAP = +(arg.cap ?? 145), MOST = +(arg.services ?? 1000), NEAR = +(arg.near ?? 15), PUSH = +(arg.push ?? 5);
const w = new Railway(arg.model), runs = new Runs(w, new Physics(w), BOOK), day = new Day(w, runs), data = J(arg.catalogue), old = J(arg.keep).trains;
data.services = data.services.filter(r => old[r.key] || console.log(`${r.key} has no path in the plan kept: left out`));
const rows = [...data.services, ...J(arg.more).services], trains = rows.map((r, i) => trainOf(w, r, i)).filter(t => { if (t.error) console.log(`${t.row?.key ?? '?'}: ${t.error}`); return !t.error; });
const by = new Map(trains.map(t => [t.key, t])), byIndex = new Map(trains.map(t => [t.index, t])), extra = t => t.index >= data.services.length;
for (const t of trains) if (t.row.forms) { const n = by.get(t.row.forms); if (n?.prev) throw new Error(`${n.key} is formed by ${n.prev.key} and by ${t.key}`); if (n) { t.next = n; n.prev = t; } }
const again = list => { for (const t of new Set(list)) if (t && day.plans.has(t.index)) day.lay(t, day.lift(t)); }, laid = () => trains.filter(t => day.plans.has(t.index));
for (const t of trains) if (old[t.key]) { const p = revive(w, runs, day, t, old[t.key]); if (p) day.lay(t, p); }
again(trains);
const clashes = list => list.filter(t => t && day.plans.has(t.index) && day.against(t, day.plans.get(t.index)).size), off = (t, p) => Math.abs(day.middle(t, p)) / 60;
{ const c = clashes(trains); if (c.length) throw new Error(`the plan kept has trains in each other's way: ${c.map(t => t.key).join(' ')}`); }
const was = new Map(laid().map(t => [t.index, off(t, day.plans.get(t.index))])), start = laid().length;
const zone = arg.quiet ? new Set(String(arg.quiet).split(',')) : null, inZone = S => !zone || zone.has(S.code);
const passes = () => { const l = laid().map(tr => ({ tr, p: day.plans.get(tr.index) })); let all = 0, here = 0; for (const o of overtakes(w, l)) { all++; if (inZone(w.stations[o.st])) here++; } return { all, here }; };
const hours = () => { const h = new Array(24).fill(0); for (const t of laid()) for (const s of day.plans.get(t.index).stands) if (inZone(t.nodes[s.k].S)) h[Math.floor(s.arr / 3600) % 24]++; return h; };
const first = hours(), top = Math.max(...first), quiet = (t, p) => { const s = p.stands.filter(s => inZone(t.nodes[s.k].S)); return s.length ? s.reduce((a, s) => a + 1 - first[Math.floor(s.arr / 3600) % 24] / top, 0) / s.length : 0; };
const booked = (t, p) => p.stands.slice(1, -1).reduce((a, s) => a + Math.max(0, s.dep - s.arr - t.nodes[s.k].dwell), 0) / 60, had = counted(day, trains).most, crowded = () => crowd(day, trains).most > CAP || counted(day, trains).most > Math.max(CAP, had);
let now = passes(); const begun = now; console.log(`${start} trains, ${now.all} overtakes (${now.here} where it counts), at once ${crowd(day, trains).most}, as a run counts them ${had}; ${trains.filter(extra).length} candidates`);

// The best place for a train that nobody has to move for: a few starts round its own time, the overtakes it gains less what is stood for them.
function look(t) {
  let best = null;
  for (const d of [0, -6, 6, -12, 12]) {
    if (Math.abs(d) > NEAR) continue;
    t.sentTo = day.own(t) + d * 60; const p = day.solve(t, { relax: 1, narrow: 240 }); t.sentTo = undefined; if (!p.stands || off(t, p) > NEAR) continue;
    day.lay(t, p); const n = passes(), full = crowded(); day.lift(t); if (full) { best ??= { full: true, worth: -1 }; continue; }
    const worth = (n.here - now.here) + .3 * (n.all - now.all - (n.here - now.here)) + 3 * quiet(t, p) - .04 * booked(t, p) - .04 * off(t, p);
    if (!best || worth > best.worth) best = { p, worth };
  }
  return best;
}
const took = [], left = new Map(), take = (t, how) => { const n = passes(), p = day.plans.get(t.index); took.push(t); console.log(`${String(took.length).padStart(3)} ${t.key} ${t.row.runs.days} ${t.cls} ${t.row.route[0]}-${t.row.route.at(-1)} ${clock(p.stands[0].dep)}, ${Math.round(day.middle(t, p) / 60)} min from its time, overtakes +${n.all - now.all}, waits ${Math.round(booked(t, p))} min${how}; ${n.all} in all, ${secs()} s`); now = n; };
{ let list = trains.filter(extra).map(t => ({ t, x: look(t) })); for (const { t, x } of list) if (!x?.p) left.set(t, x?.full ? 'too many at once' : 'no path near its time'); list = list.filter(l => l.x?.p); console.log(`${list.length} fit without anybody moving, ${secs()} s`);
  while (list.length && start + took.length < MOST) {
    list.sort((a, b) => b.x.worth - a.x.worth); const l = list[0], x = look(l.t);
    if (!x?.p) { list.shift(); left.set(l.t, x?.full ? 'too many at once' : 'no path near its time'); continue; }
    if (list[1] && x.worth < list[1].x.worth - .01 && x.worth < l.x.worth - .01) { l.x = x; continue; }
    list.shift(); day.lay(l.t, x.p); take(l.t, '');
  } }

// Those that have no path: whoever is in the way is lifted and laid down again beside it, if all stay near their times.
let seed = +(arg.seed ?? 1) * 7919; const rnd = () => (seed = seed * 48271 % 2147483647) / 2147483647, limit = t => extra(t) ? NEAR : was.get(t.index) + PUSH;
for (const t of [...left.keys()].filter(t => left.get(t) !== 'too many at once')) {
  if (start + took.length >= MOST) break;
  for (let i = 0; i < +(arg.tries ?? 6); i++) {
    const soft = new Float64Array(rows.length); for (const o of laid()) soft[o.index] = (1 + o.rank + (o.row.on_time ? 4 : 0)) * (.5 + rnd());
    t.sentTo = day.own(t) + [0, 0, -8, 8][i % 4] * 60; const p = day.solve(t, { relax: 1, narrow: 300, soft }); t.sentTo = undefined; if (!p.stands || off(t, p) > NEAR) continue;
    const others = [...day.against(t, p)].map(n => byIndex.get(n)); if (others.length > 6) continue;
    const stoodBefore = others.reduce((a, o) => a + booked(o, day.plans.get(o.index)), 0), saved = others.map(o => [o, day.lift(o)]); day.lay(t, p); let whole = true;
    for (const o of [...others].sort((a, b) => b.rank - a.rank)) { const q = day.solve(o, { relax: 1, ...(o.row.on_time ? { widen: 360 } : {}) }); if (!q.stands || off(o, q) > limit(o)) { whole = false; break; } day.lay(o, q); }
    const all = [t, ...others], beside = all.flatMap(o => [o.prev, o.next]); again([...all, ...beside]);
    const n = whole && passes(), more = whole && others.reduce((a, o) => a + booked(o, day.plans.get(o.index)), 0) - stoodBefore;
    if (whole && !crowded() && n.here >= now.here && more + booked(t, p) <= 12 + 10 * (n.all - now.all) && !clashes([...all, ...beside]).length) { left.delete(t); take(t, `, moved ${others.map(o => o.key).join(' ')}`); break; }
    for (const o of all) if (day.plans.has(o.index)) day.lift(o); for (const [o, q] of saved) day.lay(o, q); again([...all, ...beside]);
  }
}
const bad = clashes(trains), moved = laid().filter(t => was.has(t.index)).map(t => off(t, day.plans.get(t.index)) - was.get(t.index)), after = hours(), c = crowd(day, trains);
console.log(`${took.length} taken, ${left.size} left out: ${[...left].map(([t, why]) => `${t.key} (${why})`).join(', ')}`);
console.log(`${laid().length} services; overtakes ${begun.all} -> ${now.all}, where it counts ${begun.here} -> ${now.here}; at once ${c.most} at ${clock(c.when * 60)}, as a run counts them ${counted(day, trains).most}; ${bad.length} run into another; the day's own trains: ${moved.filter(m => m > .5).length} farther from their time, the most by ${Math.max(0, ...moved).toFixed(0)} min`);
console.log(`stands by hour, before/after: ${first.map((x, i) => `${i}:${x}/${after[i]}`).join(' ')}`);
const hash = row => createHash('sha1').update(JSON.stringify(row)).digest('hex').slice(0, 16);
if (!bad.length) {
  fs.writeFileSync(arg.rows, JSON.stringify({ ...data, services: [...data.services, ...took.map(t => t.row)] }));
  fs.writeFileSync(arg.plan, JSON.stringify({ trains: Object.fromEntries(laid().map(t => { const p = day.plans.get(t.index); return [t.key, { id: old[t.key]?.id, row: hash(t.row), cost: p.cost, ...(BOOK.realFar ? { far: BOOK.realFar } : {}), step: p.step ?? 0, stands: p.stands.map(s => [s.k, w.roads[s.road].id, s.arr, s.dep, s.lead]) }]; })) }));
}
