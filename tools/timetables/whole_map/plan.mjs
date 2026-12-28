// The whole-map day planned from its catalogue (docs/whole-map/planner.md):
//   node plan.mjs --model=<model.json> --catalogue=<catalogue.json> --out=<pack.json>
//        [--plan=<plan.json>]    the plan as laid down, for the next run
//        [--keep=<plan.json>]    keep that plan's trains but those changed, dropped or named in --redo=key,key
//        [--from=<plan.json>]    that plan as it is: nothing is planned anew (to try an edition)
//        [--amend=<edition.json>] afterwards the changes of a further edition, all other trains untouched (amend.mjs)
//        [--rounds=3] [--report=<report.json>] [--only=<class,...>] [--check=<pack.json>]
// The same inputs always give the same day: nothing here is drawn by chance or by the clock.
import { overnight } from './stock.mjs';
import fs from 'node:fs';
import { createHash } from 'node:crypto';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf, clock } from './trains.mjs'; import { Day } from './planner.mjs';
import { BOOK, CLASSES, LETTER, KEPT, RANK } from './settings.mjs';
import { amend, startsAtRisk } from './amend.mjs';
import { packOf, faults } from './pack.mjs'; import { overtakes, figures } from './figures.mjs';

const arg = Object.fromEntries(process.argv.slice(2).map(a => { const m = a.match(/^--([^=]+)=?(.*)$/); return [m[1], m[2] || true]; }));
const t0 = performance.now(), secs = () => ((performance.now() - t0) / 1000).toFixed(1);
const w = new Railway(arg.model), catalogue = JSON.parse(fs.readFileSync(arg.catalogue, 'utf8'));
// The ids that stay (the players' and the trials' trains): id -> key.
const keep = new Map(Object.entries(catalogue.sources?.keep_ids ?? Object.fromEntries(KEPT.map(k => [k, k]))).map(([id, key]) => [key, id]));
let rows = catalogue.services; if (arg.only) rows = rows.filter(r => arg.only.split(',').includes(r.class));
const runs = new Runs(w, new Physics(w), BOOK), day = new Day(w, runs);
const trains = rows.map((r, i) => trainOf(w, r, i)), good = trains.filter(t => !t.error), out = trains.filter(t => t.error).map(t => ({ key: t.key, why: t.error, never: true }));
console.log(`${rows.length} trains, ${out.length} that do not fit the railway, ${secs()} s`);
for (const o of out) console.log(`  ${o.key}: ${o.why}`);
const order = [...good].sort((a, b) => b.rank - a.rank || (a.must === 'must' ? 0 : a.must === 'want' ? 1 : 2) - (b.must === 'must' ? 0 : b.must === 'want' ? 1 : 2) || (keep.has(b.key) ? 1 : 0) - (keep.has(a.key) ? 1 : 0) || length(b) - length(a) || (a.key < b.key ? -1 : 1));
function length(t) { return Math.round((day.shape(t).base?.at(-1) ?? 0) / 1800); }

// Trains kept from an earlier plan.
if (arg.from) { arg.keep = arg.from; arg.tries = arg.rounds = arg.fills = arg.last = 0; }
if (arg.keep) {
  const old = JSON.parse(fs.readFileSync(arg.keep, 'utf8')), redo = new Set(String(arg.redo ?? '').split(','));
  let n = 0;
  for (const t of order) { const o = old.trains[t.key]; if (!o || redo.has(t.key) || o.row !== hash(t.row)) continue; const p = day.shape(t).error ? null : revive(t, o); if (p && !day.against(t, p).size) { day.lay(t, p); n++; } }
  console.log(`${n} trains kept as they were, ${secs()} s`);
}
function hash(row) { return createHash('sha1').update(JSON.stringify(row)).digest('hex').slice(0, 16); }
function revive(t, o) {
  const legs = [];
  for (let x = 1; x < o.stands.length; x++) {
    const a = o.stands[x - 1], b = o.stands[x], v = runs.get(t.t, t.cls, t.nodes, a[0], w.roadOf.get(a[1]), day.stops(t, a[0]), b[0], w.roadOf.get(b[1]), day.stops(t, b[0]));
    const run = v && runs.at(v, a[3], day.shape(t).recover[b[0]]); if (!run) return null;
    legs.push({ run, at: a[3] });
  }
  return { cost: o.cost, stands: o.stands.map(s => ({ k: s[0], road: w.roadOf.get(s[1]), arr: s[2], dep: s[3], lead: s[4] })), runs: legs };
}

const LADDER = [{}, { relax: 1 }, { widen: 900, relax: 1 }, { widen: 1800, relax: 2 }];
const waiting = [];
function place(t, most = LADDER.length) {
  let last = null;
  for (let i = 0; i < most; i++) { const p = day.solve(t, LADDER[i]); if (p.stands) { p.step = i; day.lay(t, p); return p; } last = p; if (p.never) break; }
  t.failed = last; return null;
}
// Every pair of the laid-down trains that would run into each other (none, unless the planner is wrong).
function audit(word) {
  let n = 0;
  for (const t of good) { const p = day.plans.get(t.index); if (!p) continue; for (const i of day.against(t, p)) if (i > t.index) { if (n++ < 5) console.log(`  AUDIT ${word}: ${t.key} and ${good.find(x => x.index === i).key} run into each other, ${day.where(t, p, i)}`); } }
  console.log(`AUDIT ${word}: ${n} pairs`);
  return n;
}
const byIndex = new Map(good.map(t => [t.index, t]));
// The trains that could not be laid down again when others were moved: dearer to move next time.
const sore = new Float64Array(rows.length);
// How often a train that must run was in the way of one without a place and found no other: from the third time on that one goes round it.
const fixed = new Uint8Array(rows.length);
// Untying: one train is laid down where it wants to be, the trains in its way and some beside it
// are taken up and laid down again in a slightly different order, and the new state is kept when
// it is better. The order comes from a counted row of numbers, so the same inputs untie alike.
let seed = +(arg.seed ?? BOOK.seed); const rnd = () => { seed = (Math.imul(seed, 1103515245) + 12345) >>> 0; return (seed >>> 8) / 16777216; };
const MISSING = { must: 1000, want: 300, spare: 200 };
const missing = t => MISSING[t.must] * (1 + t.rank * .5);
const bare = t => t.bare ??= day.shape(t).base.at(-1) / 60 * BOOK.time[3 - t.rank];
const worth = (t, p) => p ? p.cost - bare(t) + 4 * (p.step ?? 0) : missing(t);
function untie(t, beside) {
  const old = day.lift(t), soft = new Float64Array(rows.length);
  for (const o of order) if (o !== t && (o.cls !== 'vb' || t.cls === 'vb') && !(o.must === 'must' && fixed[o.index] >= 3 && !old)) soft[o.index] = 1 + o.rank + sore[o.index];
  const p = day.solve(t, { ...LADDER[old ? 1 : 3], soft });
  if (!p.stands) { if (old) day.lay(t, old); return false; }
  const ways = day.against(t, p), more = day.beside(t, p, 1500).filter(i => !ways.has(i) && soft[i]).filter(() => rnd() < .6).slice(0, beside);
  const moved = [...ways, ...more].map(i => byIndex.get(i));
  if (moved.length > 40) { if (old) day.lay(t, old); return false; }
  let before = worth(t, old), after; const saved = moved.map(o => { const q = day.lift(o); before += worth(o, q); return [o, q]; });
  p.step = old ? 1 : 3; day.lay(t, p); after = 4 * p.step;
  const laid = [t], lost = [];
  for (const [o] of moved.map(o => [o, order.indexOf(o) + rnd() * 200 - (o.failed ? 100 : 0)]).sort((x, y) => x[1] - y[1])) { const q = place(o); if (q) { laid.push(o); after += worth(o, q); } else { lost.push(o); after += missing(o); } if (after - 30 > before) break; }
  if (laid.length + lost.length === moved.length + 1) { // the first train again, among the others as they now stand
    day.lift(t); const q = place(t) ?? (day.lay(t, p), p); after += q.cost - bare(t);
    if (after < before - .5) { const i = waiting.indexOf(t); if (i >= 0) waiting.splice(i, 1); waiting.push(...lost); return before - after; }
  }
  for (const o of laid) day.lift(o);
  if (!old) for (const o of lost) fixed[o.index]++;
  for (const o of lost) sore[o.index] = Math.min(8, sore[o.index] + 1);
  for (const [o, q] of saved) day.lay(o, q);
  if (old) day.lay(t, old);
  return false;
}
// The trains of a branch that reaches only one or two roads at its junction come first: every other train there has a choice.
{
  const bound = t => t.nodes.slice(1).filter((x, k) => day.onlySingle(t.nodes[k].st, x.st)).length >= BOOK.branchShare * (t.nodes.length - 1) && t.nodes.some((x, k) => k > 0 && x.S.kind === 'major' && (x.call || k === t.nodes.length - 1) && day.usable(t, k).length <= BOOK.fewRoads);
  let n = 0; for (const t of order) if (!arg.from && !day.plans.has(t.index) && bound(t) && place(t)) n++;
  console.log(`branches with few roads at the junction: ${n} laid down, ${secs()} s`);
}
for (const cls of CLASSES) {
  let n = 0;
  for (const t of order) if (t.cls === cls && !day.plans.has(t.index)) { if (arg.from) { t.failed = { fail: 'not in that plan' }; waiting.push(t); } else if (!place(t)) waiting.push(t); else n++; }
  // A train that must run and found no room gets it now, while there is some to give.
  for (const t of waiting.filter(t => t.must === 'must' && !t.failed?.never && !arg.from)) for (let i = 0; i < 12 && waiting.includes(t); i++) untie(t, Math.floor(rnd() * 10));
  console.log(`${cls}: ${n} laid down, ${waiting.filter(t => t.cls === cls).length} waiting, ${secs()} s`);
}
const tries = +(arg.tries ?? 40);
{
  let won = 0, kept = 0; const first = waiting.length;
  // What is worst about the day: trains left over, then the dearest beyond their bare running.
  const bad = t => { const p = day.plans.get(t.index); return p ? p.cost - bare(t) : Infinity; };
  let list = [];
  for (let i = 0; i < tries; i++) {
    const left = waiting.filter(t => !t.failed?.never);
    if (!list.length) list = order.filter(t => day.plans.has(t.index)).map(t => [bad(t), t]).sort((x, y) => y[0] - x[0] || x[1].index - y[1].index).slice(0, 60).map(x => x[1]);
    const t = left.length && i % 4 === 0 && i < left.length * 16 ? left[Math.floor(rnd() * left.length)] : list.shift();
    if (!t || (!day.plans.has(t.index) && !left.includes(t))) continue;
    const g = untie(t, 4 + Math.floor(rnd() * 14)); if (g) { won += g; kept++; }
    if ((i + 1) % 100 === 0) console.log(`untied ${i + 1}: ${kept} kept, better by ${won.toFixed(0)}, ${waiting.length} of ${first} still waiting, ${secs()} s`);
  }
}
const rounds = +(arg.rounds ?? 4);
function round(r) {
  let better = 0, gain = 0;
  for (let i = waiting.length - 1; i >= 0; i--) if (!waiting[i].failed?.never && place(waiting[i])) waiting.splice(i, 1);
  for (const t of order) {
    const old = day.lift(t); if (!old) continue;
    const p = day.solve(t, LADDER[Math.min(old.step ?? 0, 3)]);
    if (p.stands) { p.step = old.step; const g = Math.abs(p.stands[0].dep - old.stands[0].dep) + Math.abs(p.stands.at(-1).arr - old.stands.at(-1).arr); if (g > 0) { better++; gain += g / 60; } day.lay(t, p); } else day.lay(t, old);
  }
  console.log(`round ${r}: ${better} trains laid down anew, ${gain.toFixed(0)} min moved, ${waiting.length} waiting, ${secs()} s`);
}
if (!arg.from) round(1);
// Trains sent into the empty hours: for the widest gap, the trains that go that way nearest to it and
// may be moved so far; the move stands when the day as a whole has fewer empty hours for it.
function fill() {
  let sent = 0, tried = 0; const given = new Set(), first = day.empty().sum;
  for (let turn = 0; turn < +(arg.fills ?? 400); turn++) {
    const now = day.empty(), gap = now.list.find(g => !given.has(g.key + '|' + Math.round(g.from / 1800))); if (!gap) break;
    const middle = (gap.from + gap.to) / 2, all = day.leg.get(gap.key).map(o => ({ o, t: byIndex.get(o.id), off: Math.round((middle - o.a) / 60) * 60 })).map(x => (x.off < -43200 ? { ...x, off: x.off + 86400 } : x.off > 43200 ? { ...x, off: x.off - 86400 } : x))
      .filter(x => x.t.must !== 'must' && Math.abs(x.off + (x.t.sent ?? 0)) <= BOOK.sendMost[x.t.row.evidence] * 60).sort((a, b) => Math.abs(a.off) - Math.abs(b.off) || a.t.index - b.t.index).slice(0, 24);
    let done = false;
    for (const { t, off } of all) {
      tried++; const old = day.lift(t), was = t.sentTo, start = old.stands[0].arr + off; if (start < 0 || start > 86000) { day.lay(t, old); continue; }
      t.sentTo = start - (start - (t.entry?.secs ?? 0)) % 60; const p = day.solve(t, { relax: 1, narrow: 1200 });
      if (p.stands) { p.step = 1; day.lay(t, p); if (day.empty().sum < now.sum - Math.min(5, gap.over / 2)) { t.sent = (t.sent ?? 0) + off; sent++; done = true; break; } day.lift(t); }
      t.sentTo = was; day.lay(t, old);
    }
    if (!done) given.add(gap.key + '|' + Math.round(gap.from / 1800));
  }
  console.log(`${sent} trains sent into empty hours (${tried} tries): ${first.toFixed(0)} min too long before, ${day.empty().sum.toFixed(0)} after, ${secs()} s`);
}
fill();
for (let r = 2; r <= rounds; r++) { round(r); if (r === rounds - 1) fill(); } // once more, for what the rounds have opened again
// Room made once more for each train still without a place: the trains that must run first.
{
  let made = 0, tried = 0; const first = waiting.length;
  for (const t of [...waiting].sort((a, b) => (b.must === 'must') - (a.must === 'must') || b.rank - a.rank || a.index - b.index)) {
    if (t.failed?.never) continue;
    for (let i = 0; i < +(arg.last ?? 18) * (t.must === 'must' ? 10 : 1) && waiting.includes(t); i++) { tried++; if (untie(t, 4 + Math.floor(rnd() * 14))) made++; }
  }
  if (!arg.from) for (let i = waiting.length - 1; i >= 0; i--) if (!waiting[i].failed?.never && place(waiting[i])) waiting.splice(i, 1);
  console.log(`room made ${made} times in ${tried}: ${first} waiting before, ${waiting.length} after, ${secs()} s`);
}
// Where too many rakes would have to stand overnight at a station without a depot, a start waits for the rake that comes in next.
{
  const now = () => overnight(w, good.filter(t => day.plans.has(t.index)).map(tr => ({ tr, p: day.plans.get(tr.index) })));
  for (let turn = 0, given = new Set(); turn < 20; turn++) {
    const s = now().find(s => s.need > s.room && s.early.some(e => !given.has(e.train))); if (!s) break;
    const { train: t, after } = s.early.find(e => !given.has(e.train)); given.add(t);
    const old = day.lift(t), was = t.sentTo; let p = null;
    for (const later of [300, 900, 1800, 2700]) { t.sentTo = Math.ceil((after + later) / 60) * 60; const q = day.solve(t, { relax: 1, narrow: later - (later === 300 ? 0 : 60) }); if (q.stands && q.stands[0].dep >= after) { p = q; break; } }
    if (p) { p.step = 1; day.lay(t, p); console.log(`${t.key} waits for its rake at ${w.stations[s.st].code}: ${clock(old.stands[0].dep)} to ${clock(p.stands[0].dep)}`); } else { t.sentTo = was; day.lay(t, old); console.log(`${t.key} finds no later start at ${w.stations[s.st].code}`); }
  }
  for (const s of now()) if (s.need > s.room) console.log(`TOO MANY RAKES overnight at ${w.stations[s.st].code}: ${s.need} for ${s.room}`);
}
audit('at the end of the rounds');
// Those still left over go to the nearest hour that has room.
for (let i = 0; i < waiting.length; i++) if (!arg.from && !waiting[i].failed?.never) { const p = day.solve(waiting[i], { widen: 7200, relax: 2 }); if (p.stands) { p.step = 4; day.lay(waiting[i], p); waiting.splice(i--, 1); } }
for (const t of waiting) {
  const row = { key: t.key, must: t.must, why: t.failed.fail };
  if (!t.failed.never) { const p = day.solve(t, { widen: 3 * 3600, relax: 2 }); if (p.stands) row.nearest = clock(p.stands[0].arr - (t.entry?.secs ?? 0)); row.wanted = clock(day.own(t) - (t.entry?.secs ?? 0)); }
  out.push(row);
}
// Numbers.
let plans = good.filter(t => day.plans.has(t.index)).map(t => ({ tr: t, p: day.plans.get(t.index) }));
const used = new Set(plans.filter(x => keep.has(x.tr.key)).map(x => keep.get(x.tr.key)));
for (const cls of CLASSES) {
  let n = 1;
  for (const x of plans.filter(x => x.tr.cls === cls).sort((a, b) => a.p.stands[0].arr - b.p.stands[0].arr || (a.tr.key < b.tr.key ? -1 : 1))) {
    if (keep.has(x.tr.key)) { x.id = keep.get(x.tr.key); continue; }
    let id; do id = LETTER[cls] + String(n++).padStart(3, '0'); while (used.has(id) || KEPT.includes(id)); x.id = id;
  }
}
for (const s of startsAtRisk(w, day, good)) console.log(`START AT RISK ${s.key} ${s.road} ${clock(s.at)}: ${s.next} may want the road ${(s.room / 60).toFixed(1)} min after`);
// A further edition: the trains keep their numbers, new ones get the next.
let edition = null;
if (arg.amend) {
  const ids = new Map(plans.map(x => [x.tr.key, x.id]));
  edition = amend({ w, runs, day, trains: good, edition: JSON.parse(fs.readFileSync(arg.amend, 'utf8')), say: console.log });
  plans = good.filter(t => day.plans.has(t.index)).map(t => ({ tr: t, p: day.plans.get(t.index), id: ids.get(t.key) }));
  const taken = new Set(ids.values());
  for (const x of plans.filter(x => !x.id)) { let n = 1, id; do id = LETTER[x.tr.cls] + String(n++).padStart(3, '0'); while (taken.has(id) || n <= plans.filter(y => y.id && y.tr.cls === x.tr.cls).length); taken.add(x.id = id); }
  for (let i = out.length - 1; i >= 0; i--) if (plans.some(x => x.tr.key === out[i].key)) out.splice(i, 1);
  console.log(`EDITION ${edition.done.length} changes made, ${edition.left.length} left as they were`);
  for (const s of startsAtRisk(w, day, good)) console.log(`START STILL AT RISK ${s.key} ${s.road} ${clock(s.at)}: ${s.next} may want the road ${(s.room / 60).toFixed(1)} min after`);
}
plans.sort((a, b) => (a.id < b.id ? -1 : 1));
audit('at the end');
const passes = overtakes(w, plans);
// How far each train is from its own time: its start, and the middle of its journey.
const shifted = plans.map(({ tr, p }) => ({ key: tr.key, move: tr.move / 60, by: Math.round((p.stands[0].arr - day.own(tr)) / 60), middle: Math.round(day.middle(tr, p) / 60), evidence: tr.row.evidence, most: BOOK.farthest[tr.row.evidence] }));
const pack = packOf(w, plans, passes), text = JSON.stringify(pack);
const wrong = faults(pack, w); for (const x of wrong) console.log(`PACK FAULT ${x}`); if (wrong.length) process.exitCode = 1;
const f = figures(w, plans, passes);
console.log(f.text);
{ const far = shifted.filter(x => Math.abs(x.by) > x.move); console.log(`moved more than their rows allow: ${far.length}${far.length ? ': ' + far.sort((a, b) => Math.abs(b.by) - Math.abs(a.by)).slice(0, 12).map(x => `${x.key} ${x.by > 0 ? '+' : ''}${x.by}`).join(', ') : ''}`); }
for (const o of out) console.log(`NOT PLANNED ${o.key}${o.must ? ` (${o.must})` : ''}: ${o.why}${o.wanted ? `, wanted ${o.wanted}` : ''}${o.nearest ? `, nearest possible ${o.nearest}` : ''}`);
if (arg.check) { const same = fs.readFileSync(arg.check, 'utf8').trim() === text; console.log(same ? 'REPRODUCED' : 'DIFFERENT'); process.exitCode = same ? 0 : 1; }
if (arg.out) fs.writeFileSync(arg.out, text + '\n');
if (arg.plan) fs.writeFileSync(arg.plan, JSON.stringify({ trains: Object.fromEntries(plans.map(({ tr, p, id }) => [tr.key, { id, row: hash(tr.row), cost: p.cost, step: p.step ?? 0, stands: p.stands.map(s => [s.k, w.roads[s.road].id, s.arr, s.dep, s.lead]) }])) }));
// When each train is at each station, passed or called at: in and out, seconds (for checks that would else have to guess the passing times).
if (arg.passing) fs.writeFileSync(arg.passing, JSON.stringify(Object.fromEntries(plans.map(({ tr, p, id }) => {
  const list = p.stands.map(s => [s.k, tr.nodes[s.k].S.code, Math.round(s.arr), Math.round(s.dep)]);
  p.runs.forEach((l, x) => { for (let i = 1; i < l.run.marks.length - 1; i++) { const at = Math.round(l.at + l.run.marks[i]); list.push([p.stands[x].k + i, tr.nodes[p.stands[x].k + i].S.code, at, at]); } });
  return [id, list.sort((a, b) => a[0] - b[0]).map(x => x.slice(1))];
}))));
if (arg.report) fs.writeFileSync(arg.report, JSON.stringify({ notPlanned: out, movedMore: shifted.filter(x => Math.abs(x.by) > x.move).sort((a, b) => Math.abs(b.by) - Math.abs(a.by)), figures: f.data, edition, notes: good.filter(t => t.notes.length).map(t => [t.key, t.notes]) }, null, 1));
console.log(`PLANNED ${plans.length} of ${rows.length} in ${secs()} s (${day.stats.solves} searches, ${runs.made} runs timed); day ${createHash('sha1').update(text).digest('hex').slice(0, 12)}`);
