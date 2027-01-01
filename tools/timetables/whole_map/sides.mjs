// The last look over a planned day (docs/whole-map/planner.md): a train that stands on a road across the other
// main goes to one on its own side where one is free now. It had been taken when the train was laid down, and the
// train that stood there has since gone to another time. Every other road and every time stays as it is.
import { BOOK } from './settings.mjs';
import { onRoad } from './amend.mjs';

// A train that starts on road r soon after another leaves it, or has just left it before a start: the solver's `startSoon`.
const nearStart = (day, t, r, s) => day.road[r].some(o => o.stand && o.id !== t.index && ((o.goes !== undefined && s.dep >= o.goes - BOOK.startClear && s.dep <= o.goes) || (s.k === 0 && s.dep >= o.b && s.dep <= o.b + BOOK.startClear)));

// The straighter way in brings a train there sooner: no stand may pass the longest one allowed by it.
const longer = (w, t, p, q) => q.stands.some((s, i) => i > 0 && i < q.stands.length - 1 && s.dep - s.arr > (t.nodes[s.k].S.kind === 'major' ? BOOK.majorMost : BOOK.minorMost) * 60 && s.dep - s.arr > p.stands[i].dep - p.stands[i].arr);

export function sides(w, runs, day, trains, say = () => {}) {
  let moved = 0, left = 0, again = true;
  while (again) { // one that moves may leave room for another
    again = false; left = 0;
    for (const t of trains) for (let i = 0; i < (day.plans.get(t.index)?.stands.length ?? 0); i++) {
      const p = day.plans.get(t.index), s = p.stands[i]; if (!day.across(t, s.k, s.road) || (i === 0 && t.prev) || (i === p.stands.length - 1 && t.next)) continue;
      const x = t.nodes[s.k], waits = s.k > 0 && s.dep - s.arr > x.dwell + 6;
      const price = day.roadPrices(t, s.k, true), cost = r => price(r) + (nearStart(day, t, r, s) ? BOOK.startSoon : 0) + (waits && w.roads[r].id === x.S.main[String(x.dirOut)] ? BOOK.mainStand : 0), now = cost(s.road);
      const roads = day.usable(t, s.k).filter(r => !day.across(t, s.k, r) && cost(r) < now).sort((a, b) => cost(a) - cost(b) || a - b);
      day.lift(t); let q = null, to;
      for (to of roads) { q = onRoad(w, runs, day, t, p, s.k, to); if (q && !longer(w, t, p, q)) break; q = null; }
      day.lay(t, q ? { ...q, cost: p.cost + cost(to) - now } : p);
      if (q) { moved++; again = true; say(`  own side: ${t.key} on ${w.roads[to].id}, not ${w.roads[s.road].id}`); } else left++;
    }
  }
  return { moved, left };
}
