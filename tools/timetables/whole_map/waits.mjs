// What the day's booked waits are for, and those for nothing taken out:
//   node waits.mjs --model=<model.json> --catalogue=<rows.json> --keep=<plan.json> [--plan=<plan.json>] [--rounds=3] [--set=name:number,...] [--list]
// Every minute stood beyond a stop's own time is put down to: a train that overtakes there; one the opposite way on single line; one ahead that must first clear the
// line, a junction or the next road; somebody met farther on, where it would have to stand instead; the published time a suburban train keeps (`on_time`); or nothing - as far as the whole rest of its journey could be earlier with nobody in its way.
// With --plan: a train that stands two minutes or more for anything but an overtake is laid down again, all others untouched, and stays so if it stands less, no overtake is lost and
// a real train is no farther from its published time.
import fs from 'node:fs'; import { createHash } from 'node:crypto';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf, clock } from './trains.mjs'; import { Day } from './planner.mjs'; import { revive } from './kept.mjs'; import { BOOK } from './settings.mjs'; import { overtakes } from './figures.mjs';

const arg = Object.fromEntries(process.argv.slice(2).map(a => { const m = a.match(/^--([^=]+)=?(.*)$/); return [m[1], m[2] || true]; }));
for (const x of String(arg.set ?? '').split(',').filter(Boolean)) { const [k, v] = x.split(':'); if (typeof BOOK[k] !== 'number') throw new Error(`no setting ${k}`); BOOK[k] = +v; }
const w = new Railway(arg.model), runs = new Runs(w, new Physics(w), BOOK), day = new Day(w, runs), rows = JSON.parse(fs.readFileSync(arg.catalogue, 'utf8')).services, old = JSON.parse(fs.readFileSync(arg.keep, 'utf8')).trains;
const trains = rows.map((r, i) => trainOf(w, r, i)).filter(t => !t.error), by = new Map(trains.map(t => [t.key, t])), byIndex = new Map(trains.map(t => [t.index, t]));
for (const t of trains) if (t.row.forms) { const n = by.get(t.row.forms); if (n?.prev) throw new Error(`${n.key} is formed by ${n.prev.key} and by ${t.key}`); if (n) { t.next = n; n.prev = t; } }
for (const t of trains) if (old[t.key]) { const p = revive(w, runs, day, t, old[t.key]); if (p) day.lay(t, p); }
for (const t of trains) if (day.plans.has(t.index)) day.lay(t, day.lift(t));
const laid = () => trains.filter(t => day.plans.has(t.index)), extra = (t, s) => (s.dep - s.arr - t.nodes[s.k].dwell) / 60, stood = (t, p) => p.stands.slice(1, -1).reduce((a, s) => a + Math.max(0, extra(t, s)), 0);
const raw = p => p.stands.map(s => [s.k, w.roads[s.road].id, s.arr, s.dep, s.lead]);
const passes = () => { const l = laid().map(tr => ({ tr, p: day.plans.get(tr.index) })), o = overtakes(w, l); return { n: o.length, held: new Set(o.map(x => l[x.held].tr.index * 4096 + x.k)) }; };

// Minutes by reason for one train; `now`: who is overtaken where.
function reasons(t, p, now) {
  const out = [];
  p.stands.slice(1, -1).forEach((s, i) => {
    const m = extra(t, s); if (m < .5) return; const a = t.nodes[s.k].st, b = t.nodes[s.k + 1].st;
    // The earliest it could leave: this departure and the next arrival earlier, everything after them as it is.
    // (Overtaken: only what is left when the other has gone by, so from the departure backwards.)
    const held = now.held.has(t.index * 4096 + s.k); let early = 0, who = null;
    for (let d = held ? 1 : Math.floor(m); held ? d <= m : d >= 1; d += held ? 1 : -1) {
      const st = raw(p); st[i + 1][3] -= d * 60; st[i + 2] = [...st[i + 2]]; st[i + 2][2] -= d * 60; if (i + 2 === p.stands.length - 1) st[i + 2][3] -= d * 60;
      const q = revive(w, runs, day, t, { cost: 0, far: BOOK.realFar, stands: st }); const x = q && day.against(t, q); if (x && !x.size) { early = d; if (held) continue; break; } if (held) break; if (x?.size) who = [...x].map(n => byIndex.get(n));
    }
    // For nothing is only what the whole rest of the journey could be earlier by; the other minutes it would stand farther on, for somebody there.
    let whole = 0; for (let d = early; d >= 1 && !whole; d--) { const st = raw(p); st[i + 1][3] -= d * 60; for (let j = i + 2; j < st.length; j++) { st[j][2] -= d * 60; st[j][3] -= d * 60; } const q = revive(w, runs, day, t, { cost: 0, far: BOOK.realFar, stands: st }); if (q && !day.against(t, q).size) whole = d; }
    if (whole) out.push({ s, m: whole, why: t.row.on_time ? 'published time' : 'nothing' });
    if (early - whole > 0) out.push({ s, m: early - whole, why: 'somebody farther on' });
    if (m - early >= .5) { const back = who?.some(o => o.nodes.some((x, k) => k < o.nodes.length - 1 && x.st === b && o.nodes[k + 1].st === a)); out.push({ s, m: m - early, why: held ? 'overtaken' : back && day.onlySingle(a, b) ? 'crossing' : 'train ahead', who: who?.map(o => o.key) }); }
  });
  return out;
}
function tell(name) {
  const now = passes(), sum = {}, list = []; let all = 0;
  for (const t of laid()) for (const r of reasons(t, day.plans.get(t.index), now)) { sum[r.why] ??= [0, 0]; sum[r.why][0] += r.m / 60; sum[r.why][1]++; all += r.m / 60; if (r.why === 'nothing') list.push([r.m, t, r.s]); }
  console.log(`${name}: ${all.toFixed(1)} h, ${now.n} overtakes: ${Object.entries(sum).sort((a, b) => b[1][0] - a[1][0]).map(([k, [h, n]]) => `${k} ${h.toFixed(1)} h at ${n} stands`).join(', ')}`);
  return list.sort((a, b) => b[0] - a[0]);
}
let list = tell('booked waits'); const idle = () => { const now = passes(); return laid().filter(t => reasons(t, day.plans.get(t.index), now).some(r => r.why !== 'overtaken' && r.why !== 'published time' && r.m >= 2)); }; if (arg.list) for (const [m, t, s] of list.slice(0, 40)) console.log(`  ${t.key} ${t.nodes[s.k].S.code} ${clock(s.arr)} ${m} min for nothing`);
if (arg.plan) {
  for (let round = 1; round <= +(arg.rounds ?? 3); round++) {
    let n = 0, less = 0;
    for (const t of idle()) {
      const mine = day.lift(t), was = stood(t, mine), off = Math.abs(day.middle(t, mine)); let best = null, now = null; day.lay(t, mine); now = passes().n; day.lift(t);
      for (const [at, narrow] of [[mine.stands[0].arr, 0], [mine.stands[0].arr, 300], [mine.stands[0].arr, 900], [undefined, 300], [undefined, 900]]) {
        t.sentTo = at; const q = day.solve(t, { relax: 1, narrow }); t.sentTo = undefined;
        if (!q.stands || stood(t, q) > (best ? stood(t, best) : was) - 1 || t.row.evidence !== 'invented' && Math.abs(day.middle(t, q)) > Math.max(off, 300)) continue;
        day.lay(t, q); if (passes().n >= now) best = q; day.lift(t);
      }
      if (best) { best.step = mine.step ?? 0; n++; less += was - stood(t, best); } day.lay(t, best ?? mine);
    }
    list = tell(`round ${round}, ${n} trains stand ${less.toFixed(0)} min less`); if (!n) break;
  }
  if (arg.list) for (const [m, t, s] of list.slice(0, 40)) console.log(`  ${t.key} ${t.nodes[s.k].S.code} ${clock(s.arr)} ${m} min for nothing`);
  const bad = trains.filter(t => day.plans.has(t.index) && day.against(t, day.plans.get(t.index)).size); console.log(`${day.count} services, ${bad.length} run into another`);
  const hash = row => createHash('sha1').update(JSON.stringify(row)).digest('hex').slice(0, 16);
  if (!bad.length) fs.writeFileSync(arg.plan, JSON.stringify({ trains: Object.fromEntries(laid().map(t => { const p = day.plans.get(t.index); return [t.key, { id: old[t.key]?.id, row: hash(t.row), cost: p.cost, ...(BOOK.realFar ? { far: BOOK.realFar } : {}), step: p.step ?? 0, stands: raw(p) }]; })) }));
}
