// A close service put together (the suburban trains of docs/chennai/timetable.md), after plan.mjs has laid down what it could:
//   node close.mjs --model=<model.json> --catalogue=<rows.json> --keep=<plan.json> --plan=<plan.json> --rows=<rows.json>
//        [--turns=4000] [--tie=6] [--seed=1] [--set=name:number,...]
// Trains that follow each other every few minutes cannot be laid down one after another: each that goes a little off its time takes the
// place of the next. Here a train that has no path, or a dear one, is lifted with some of its neighbours and all are laid down again in
// another order; two rakes that stand at one station may exchange their next trains (`forms`), but for those of a train of its own kind (`own_rake`). What is no worse is kept.
// Only the trains with `on_time` in their rows move, and with them a few of the others that go the same way at about the same time as one that has no path.
// Of those none may be lost.
// The same inputs always give the same plan. The rows written have the exchanged `forms`: they go with the plan.
import fs from 'node:fs'; import { createHash } from 'node:crypto';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf, clock } from './trains.mjs'; import { Day } from './planner.mjs'; import { revive } from './kept.mjs'; import { BOOK } from './settings.mjs';

const arg = Object.fromEntries(process.argv.slice(2).map(a => { const m = a.match(/^--([^=]+)=?(.*)$/); return [m[1], m[2] || true]; }));
for (const x of String(arg.set ?? '').split(',').filter(Boolean)) { const [k, v] = x.split(':'); if (typeof BOOK[k] !== 'number') throw new Error(`no setting ${k}`); BOOK[k] = +v; }
const t0 = performance.now(), secs = () => ((performance.now() - t0) / 1000).toFixed(0);
const w = new Railway(arg.model), runs = new Runs(w, new Physics(w), BOOK), day = new Day(w, runs), data = JSON.parse(fs.readFileSync(arg.catalogue, 'utf8'));
const trains = data.services.map((r, i) => trainOf(w, r, i)).filter(t => !t.error), by = new Map(trains.map(t => [t.key, t]));
for (const t of trains) if (t.row.forms) { const n = by.get(t.row.forms); if (n?.prev) throw new Error(`${n.key} is formed by ${n.prev.key} and by ${t.key}`); if (n) { t.next = n; n.prev = t; } }
let seed = +(arg.seed ?? 1) * 7919 % 2147483647; const rnd = () => (seed = seed * 48271 % 2147483647) / 2147483647, pick = l => l[Math.floor(rnd() * l.length)];
const old = JSON.parse(fs.readFileSync(arg.keep, 'utf8')).trains;
for (const t of trains) if (old[t.key]) { const p = revive(w, runs, day, t, old[t.key]); if (p && !day.against(t, p).size) day.lay(t, p); }
// How long a rake keeps its road hangs on the trains before and after it: what is noted for these is made anew when one of them has moved.
const again = list => { for (const t of new Set(list)) if (day.plans.has(t.index)) day.lay(t, day.lift(t)); };
again(trains);
const all = trains, held = all.filter(t => !t.row.on_time && day.plans.has(t.index)).length; let close = all.filter(t => t.row.on_time); if (!close.length) close = all;
const others = close === all ? [] : all.filter(t => !t.row.on_time);
const LOST = 1000, cost = t => day.plans.get(t.index)?.cost ?? LOST;
const total = () => close.reduce((s, t) => s + cost(t), 0), missing = () => close.filter(t => !day.plans.has(t.index));
const start = t => day.plans.get(t.index)?.stands[0].dep ?? day.own(t), end = t => day.plans.get(t.index)?.stands.at(-1).arr ?? day.own(t) + day.shape(t).base.at(-1);
const names = (t, side) => JSON.stringify(t.row.platforms?.[t.nodes.at(side ? -1 : 0).S.code]?.[side] ?? null);
const link = (a, b) => { a.next = b; if (b) { b.prev = a; a.row.forms = b.key; } else delete a.row.forms; };
// When a train is at each station of its way: as laid down, or at its own time.
const seen = new WeakMap();
function passes(t) {
  const p = day.plans.get(t.index), at = new Map(); if (p && seen.has(p)) return seen.get(p);
  if (p) { for (const [x, r] of p.runs.entries()) { const k0 = p.stands[x].k, k1 = p.stands[x + 1].k; for (let k = k0; k < k1; k++) at.set(t.nodes[k].st * 4 + t.nodes[k].dirOut + 1, k === k0 ? r.at : r.at + r.run.marks[k - k0]); } seen.set(p, at); }
  else day.shape(t).base.forEach((s, k) => at.set(t.nodes[k].st * 4 + t.nodes[k].dirOut + 1, day.own(t) + s));
  return at;
}
function inTheWay(one) {
  const mine = passes(one), out = [];
  for (const t of others) if (day.plans.has(t.index)) for (const [k, s] of passes(t)) if (mine.has(k) && Math.abs(mine.get(k) - s) < 600) { out.push(t); break; }
  return out;
}
// Two rakes at one station exchange what they do next.
function exchange(group) {
  const list = group.filter(t => !t.exit && !t.row.own_rake), a = pick(list); if (!a) return null;
  const at = a.nodes.at(-1).st, more = close.filter(b => b !== a && !b.exit && !b.row.own_rake && b.nodes.at(-1).st === at && b.t === a.t && Math.abs(end(b) - end(a)) < 5400 && b.next !== a.next && names(b, 1) === names(a, 1) && (!a.next || !b.next || names(a.next, 0) === names(b.next, 0)));
  const b = pick(more); if (!b) return null; const x = a.next, y = b.next;
  if ((x && end(b) + BOOK.turnForms > start(x) + 900) || (y && end(a) + BOOK.turnForms > start(y) + 900)) return null;
  // (No rake is left on a platform for longer than before, but for an hour.)
  const wait = (p, q) => q ? start(q) - end(p) : 0; if (Math.max(wait(a, y), wait(b, x)) > Math.max(3600, wait(a, x), wait(b, y))) return null;
  const set = (p, q) => { if (x) x.prev = undefined; if (y) y.prev = undefined; link(a, p); link(b, q); };
  set(y, x); return { with: [a, b, x, y].filter(Boolean), back: () => set(x, y) };
}
const clashes = () => close.filter(t => { const p = day.plans.get(t.index); return p && day.against(t, p).size; });
for (const t of clashes()) if (day.against(t, day.plans.get(t.index)).size) day.lift(t);
const first = clashes().length;
let now = total(), kept = 0; const turns = +(arg.turns ?? 4000), most = +(arg.tie ?? 6);
console.log(`${close.length} trains among ${held} others, ${missing().length} without a path, ${secs()} s`);
for (let i = 1; i <= turns; i++) {
  const lost = missing(), one = lost.length && rnd() < .7 ? pick(lost) : rnd() < .5 ? close.map(t => [cost(t) * rnd(), t]).sort((p, q) => q[0] - p[0])[0][1] : pick(close);
  // Its neighbours: those it would run into at its own time, its rake's trains, and some of those that go or come about then.
  const s = start(one), e = end(one), near = close.filter(t => t !== one && ((Math.abs(start(t) - s) < 1500) || Math.abs(end(t) - s) < 1200 || Math.abs(start(t) - e) < 1200 || Math.abs(end(t) - e) < 900));
  const group = new Set([one]); for (const t of [one.prev, one.next]) if (t && rnd() < .8) group.add(t);
  for (let k = 0, n = 2 + Math.floor(rnd() * most * 2); k < n && near.length; k++) group.add(pick(near));
  if (!day.plans.has(one.index) && rnd() < .6) { const l = inTheWay(one); for (let k = 0, n = 1 + Math.floor(rnd() * 3); k < n && l.length; k++) group.add(l.splice(Math.floor(rnd() * l.length), 1)[0]); }
  const swap = rnd() < .5 ? exchange([...group]) : null; if (swap) for (const t of swap.with) group.add(t);
  const before = new Map(); let was = 0; for (const t of group) { before.set(t, day.plans.get(t.index)); was += cost(t); if (day.plans.has(t.index)) day.lift(t); }
  const how = rnd(), order = [...group].map(t => [how < .4 ? day.own(t) + rnd() * 900 : how < .7 ? (t === one ? -1 : rnd()) : rnd(), t]).sort((p, q) => p[0] - q[0]).map(x => x[1]);
  let is = 0; for (const t of order) { const p = day.solve(t, t.row.on_time ? { relax: 1, widen: 360 } : { relax: 1 }); if (p.stands && !day.against(t, p).size) { day.lay(t, p); is += p.cost; } else is += t.row.on_time || close === all ? LOST : Infinity; if (is > was + 1e-6) break; }
  const beside = [...order, ...(swap?.with ?? [])].flatMap(t => [t.prev, t.next]).filter(o => o && !group.has(o)); if (is <= was + 1e-6) again([...order, ...beside]);
  // (A change moves how long the rake of a neighbour stands, and some clashes are seen from one of the two trains alone: all are looked at once more.)
  if (is <= was + 1e-6 && (clashes().length > first || order.some(t => !t.row.on_time && day.against(t, day.plans.get(t.index)).size))) is = Infinity;
  if (is <= was + 1e-6 && order.every(t => day.plans.has(t.index) || is >= LOST)) { now += is - was; kept++; }
  else { for (const t of group) if (day.plans.has(t.index)) day.lift(t); swap?.back(); for (const [t, p] of before) if (p) day.lay(t, p); again([...before.keys(), ...beside]); }
  if (i % 500 === 0) console.log(`${i}: ${missing().length} without a path, ${kept} kept, cost ${total().toFixed(0)}, ${secs()} s`);
}
const bad = clashes();
console.log(`${close.length - missing().length} of ${close.length} laid down, ${bad.length} run into another; without a path: ${missing().map(t => `${t.key} ${clock(day.own(t))}`).join(', ') || 'none'}`);
const off = close.filter(t => day.plans.has(t.index)).map(t => Math.abs(day.plans.get(t.index).stands[0].dep - day.own(t)) / 60).sort((p, q) => p - q);
console.log(`from their own time: half within ${off[off.length >> 1].toFixed(0)} min, nine in ten within ${off[Math.floor(off.length * .9)].toFixed(0)}, the farthest ${off.at(-1).toFixed(0)}`);
const hash = row => createHash('sha1').update(JSON.stringify(row)).digest('hex').slice(0, 16);
if (arg.rows) fs.writeFileSync(arg.rows, JSON.stringify(data));
if (arg.plan) fs.writeFileSync(arg.plan, JSON.stringify({ trains: Object.fromEntries(trains.filter(t => day.plans.has(t.index)).map(t => { const p = day.plans.get(t.index); return [t.key, { id: old[t.key]?.id, row: hash(t.row), cost: p.cost, ...(BOOK.realFar ? { far: BOOK.realFar } : {}), step: p.step ?? 0, stands: p.stands.map(s => [s.k, w.roads[s.road].id, s.arr, s.dep, s.lead]) }]; })) }));
