// Who goes first when the day is full (docs/whole-map/planner.md): 0 the real daily trains, some stopping trains each way on every
// piece of line and some trains of every kind of rake; 1 the real trains of some days or of a season; 2 all others, made to fill the day.
import { BOOK, LIGHT } from './settings.mjs';

const kindOf = stock => BOOK.sameEngine[stock] ?? stock;
export function grades(trains) {
  const real = t => t.row.evidence !== 'invented', daily = t => real(t) && t.row.days >= BOOK.dailyFrom, legs = t => t.nodes.slice(1).map((x, k) => t.nodes[k].st * 4096 + x.st);
  const grade = new Map(), kind = new Map(), served = new Map();
  const give = (t, g) => { grade.set(t, g); if (g) return; kind.set(kindOf(t.row.stock), (kind.get(kindOf(t.row.stock)) ?? 0) + 1); if (t.cls === 'local' && !LIGHT.includes(t.row.stock)) for (const l of legs(t)) served.set(l, (served.get(l) ?? 0) + 1); };
  for (const t of trains) if (t.must === 'must' || daily(t)) give(t, 0);
  // The real ones of a kind before those made up for it.
  for (const t of [...trains.filter(real), ...trains.filter(t => !real(t))]) if (!grade.has(t) && (kind.get(kindOf(t.row.stock)) ?? 0) < BOOK.fewest) give(t, 0);
  for (const t of trains) if (!grade.has(t) && t.cls === 'local' && !LIGHT.includes(t.row.stock)) { const all = legs(t); if (all.filter(l => (served.get(l) ?? 0) < BOOK.service).length > all.length / 2) give(t, 0); }
  for (const t of trains) if (!grade.has(t)) give(t, real(t) ? 1 : 2);
  return grade;
}
// What is missing in a planned day: kinds of rake with too few trains. [[kind, planned, in the catalogue]]
export function scarceKinds(w, trains, planned) {
  const all = Object.fromEntries([...w.fleet.values()].map(t => [kindOf(t.stock), 0])), on = {}; for (const t of trains) { const k = kindOf(t.row.stock); all[k] = (all[k] ?? 0) + 1; if (planned(t)) on[k] = (on[k] ?? 0) + 1; }
  return Object.keys(all).sort().filter(k => !BOOK.unfit.includes(k) && (on[k] ?? 0) < BOOK.fewest).map(k => [k, on[k] ?? 0, all[k]]);
}
