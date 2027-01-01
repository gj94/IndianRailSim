// How many trains are on the railway at once, with the rakes before and after their journeys (docs/whole-map/planner.md), how much of
// the day each piece of line is in use, and what gives way where either is more than it should be.
import { BOOK } from './settings.mjs';

// By the minute from midnight on; a train after midnight counts there, as the day is run once.
const span = (day, t) => { const p = day.plans.get(t.index), s = p.stands[0], z = p.stands.at(-1), x = t.nodes[0]; return [t.entry ? s.arr : day.before1(t) ? day.before1(t).stands.at(-1).arr + 60 : s.dep - (x.S.lead[String(x.dirOut)] || BOOK.noDepot), t.exit ? z.dep : z.arr + (day.after1(t) ? 0 : day.after(t))].map(v => Math.max(0, Math.floor(v / 60))); };
export function crowd(day, trains) {
  const at = new Int32Array(3000); for (const t of trains) if (day.plans.has(t.index)) { const [a, b] = span(day, t); for (let m = a; m <= b && m < at.length; m++) at[m]++; }
  let most = 0, when = 0; at.forEach((v, m) => { if (v > most) { most = v; when = m; } });
  return { at, most, when };
}
// The share of the day a piece of line is in use: on single line by the trains of both ways, else by the headways of one.
export function share(day, a, b) {
  const there = day.leg.get(day.key(a, b)) ?? [], back = day.leg.get(day.key(b, a)) ?? [];
  return (day.onlySingle(a, b) ? [...there, ...back].reduce((s, o) => s + o.b - o.a + BOOK.meetMargin, 0) : there.reduce((s, o) => s + (o.vb ? BOOK.vbGap : BOOK.gap), 0)) / 86400;
}
// Who gives way before whom: fillers, those without need first, then the last by worth.
export const giving = grade => (x, y) => grade.get(y) - grade.get(x) || (y.must === 'spare') - (x.must === 'spare') || (y.row.worth ?? 0) - (x.row.worth ?? 0);
// From every single-line piece in use for more of the day than it bears, the fullest first, trains go until it does, each with the
// train that is its way back. [[train, piece, share]]; never one of the first grade.
export function ease(w, day, trains, grade) {
  const gone = [], ways = new Map(); for (const t of trains) t.nodes.slice(1).forEach((x, k) => { const a = t.nodes[k].st, b = x.st; if (day.onlySingle(a, b)) ways.set(day.key(Math.min(a, b), Math.max(a, b)), [Math.min(a, b), Math.max(a, b)]); });
  const left = [];
  for (const spent = new Set();;) {
    const [full, key, a, b] = [...ways].filter(([k]) => !spent.has(k)).map(([k, [a, b]]) => [share(day, a, b), k, a, b]).sort((x, y) => y[0] - x[0] || x[1] - y[1])[0] ?? [0];
    if (full <= BOOK.bear) return { gone, left };
    const over = new Set([day.key(a, b), day.key(b, a)].flatMap(k => (day.leg.get(k) ?? []).map(o => o.id))), name = `${w.stations[a].code}-${w.stations[b].code}`;
    const t = trains.filter(t => over.has(t.index) && grade.get(t) > 0).sort((x, y) => giving(grade)(x, y) || y.index - x.index)[0];
    if (!t) { spent.add(key); left.push([name, full]); continue; }
    for (const o of [t, ...trains.filter(o => o !== t && o.key === t.row.pair && grade.get(o) > 0 && day.plans.has(o.index))]) { day.lift(o); gone.push([o, name, full]); }
  }
}
// Fillers go, then trains of some days, the last by worth first, that run in the most crowded minutes; never one of the first grade.
export function thin(day, trains, grade) {
  const gone = [];
  for (;;) {
    const { at, most } = crowd(day, trains); if (most <= BOOK.atOnce) return gone;
    const of = t => { const [a, b] = span(day, t); let n = 0; for (let m = a; m <= b && m < at.length; m++) if (at[m] > BOOK.atOnce) n++; return n; };
    const all = trains.filter(t => day.plans.has(t.index) && grade.get(t) > 0).map(t => [of(t), t]).filter(x => x[0]).sort((x, y) => grade.get(y[1]) - grade.get(x[1]) || (y[1].must === 'spare') - (x[1].must === 'spare') || (grade.get(x[1]) === 1 ? giving(grade)(x[1], y[1]) : 0) || y[0] - x[0] || x[1].index - y[1].index);
    if (!all.length) return gone;
    day.lift(all[0][1]); gone.push(all[0][1]);
  }
}
