// Stands that have lost their reason (docs/whole-map/planner.md): a train waited at a small station for another, and that one has since gone to
// another time. Such a train is laid down once more, all others untouched, and stays so where it stands less and the day loses no overtake.
import { BOOK } from './settings.mjs';
import { overtakes } from './figures.mjs';

export function tidy(w, day, trains, say = () => {}) {
  const on = () => trains.filter(t => day.plans.has(t.index)).map(tr => ({ tr, p: day.plans.get(tr.index) }));
  const look = () => { const plans = on(), all = overtakes(w, plans), made = new Map(), borne = new Map(), at = new Set(); for (const o of all) { const a = plans[o.by].tr.index, b = plans[o.held].tr.index; made.set(a, (made.get(a) ?? 0) + 1); borne.set(b, (borne.get(b) ?? 0) + 1); at.add(b * 4096 + o.k); } return { all: all.length, made, borne, at }; };
  const stood = p => p.stands.slice(1, -1).reduce((s, q) => s + q.dep - q.arr, 0), long = p => Math.max(0, ...p.stands.slice(1, -1).map(s => s.dep - s.arr));
  // Nobody that has so many overtakes, made or borne, falls below the number.
  const keeps = (now, next) => next.all >= now.all && ['made', 'borne'].every(k => [...now[k]].every(([i, n]) => n < BOOK.many || (next[k].get(i) ?? 0) >= BOOK.many));
  let now = look(), done = 0, less = 0;
  for (const t of trains) {
    const p = day.plans.get(t.index); if (!p) continue;
    if (!p.stands.slice(1, -1).some(s => t.nodes[s.k].S.kind !== 'major' && s.dep - s.arr - t.nodes[s.k].dwell >= BOOK.idle && !now.at.has(t.index * 4096 + s.k))) continue;
    day.lift(t); let best = null;
    for (const narrow of [300, 900, undefined]) { const q = day.solve(t, { relax: 1, ...(narrow ? { narrow } : {}) }); if (q.stands && stood(q) <= stood(p) - 120 && long(q) <= Math.max(long(p), BOOK.minorMost * 60)) { q.step = p.step ?? 0; day.lay(t, q); const next = look(); if (keeps(now, next)) { best = q; now = next; break; } day.lift(t); } }
    if (best) { done++; less += stood(p) - stood(best); say(`  stands ${((stood(p) - stood(best)) / 60).toFixed(0)} min less: ${t.key}`); } else day.lay(t, p);
  }
  return { done, less: less / 60 };
}
