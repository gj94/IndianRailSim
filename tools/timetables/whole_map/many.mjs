// Trains that overtake many others, and trains that are overtaken by many (docs/whole-map/planner.md): the day is laid
// down for what is good for all, and there the best of either sort stay two or three short of BOOK.many. This look over a planned day takes the trains
// that are nearest to it, spread over the day and the lines, and moves others about them, one at a time and only as far as
// their rows and the limits for standing allow. A move that costs the day more overtakes than it gives is taken back.
import { BOOK, LIGHT } from './settings.mjs';
import { overtakes } from './figures.mjs';

// `fixed`: trains that are not to be moved for it; `may(train, plan before, plan after)`: whether it may go there.
export function many(w, day, trains, say = () => {}, fixed = () => false, may = () => true) {
  const byIndex = new Map(trains.map(t => [t.index, t]));
  const count = () => {
    const plans = trains.filter(t => day.plans.has(t.index)).map(tr => ({ tr, p: day.plans.get(tr.index) })), all = overtakes(w, plans).filter(o => !LIGHT.includes(plans[o.held].tr.row.stock)), made = new Map(), borne = new Map(), pairs = new Set();
    for (const o of all) { const a = plans[o.by].tr.index, b = plans[o.held].tr.index; made.set(a, (made.get(a) ?? 0) + 1); borne.set(b, (borne.get(b) ?? 0) + 1); pairs.add(a * 65536 + b); }
    return { all: all.length, made, borne, pairs };
  };
  const word = kind => (kind === 'made' ? 'overtakes' : 'is overtaken by'), name = t => `${t.key} ${t.nodes[0].S.code} to ${t.nodes.at(-1).S.code}`;
  let now = count();
  const chosen = { made: [], borne: [] }, start = t => day.plans.get(t.index).stands[0].dep, end = t => day.plans.get(t.index).stands.at(-1).arr;
  const legs = t => t.legKeys ??= new Set(t.nodes.slice(1).map((x, k) => day.key(t.nodes[k].st, x.st)));
  const shared = (a, b) => { let n = 0; for (const k of legs(a)) if (legs(b).has(k)) n++; return n; };
  // Not two of a sort that go the same way at the same hours.
  const alike = (a, b) => shared(a, b) > .3 * Math.min(legs(a).size, legs(b).size) && Math.min(end(a), end(b)) - Math.max(start(a), start(b)) > .4 * Math.min(end(a) - start(a), end(b) - start(b));
  // No train may lose what makes it one of the chosen.
  const kept = next => ['made', 'borne'].every(kind => chosen[kind].every(t => (next[kind].get(t.index) ?? 0) >= Math.min(BOOK.many, now[kind].get(t.index) ?? 0)));
  // One that is overtaken stands no longer in all for it than it did before this look: `rest`.
  const stood = p => p.stands.slice(1, -1).reduce((s, q) => s + q.dep - q.arr, 0), rest = new Map();
  const again = (t, opts, good) => {
    const old = day.lift(t), p = day.solve(t, opts);
    if (p.stands && may(t, old, p) && !(chosen.borne.includes(t) && rest.has(t) && stood(p) > rest.get(t))) { p.step = old.step ?? 0; day.lay(t, p); const next = count(); if (good(next) && kept(next) && next.all >= now.all - BOOK.manyLoss) { now = next; return true; } day.lift(t); }
    day.lay(t, old); return false;
  };
  // Those that have so many already keep them.
  for (const kind of ['made', 'borne']) for (const t of trains) if ((now[kind].get(t.index) ?? 0) >= BOOK.many) { chosen[kind].push(t); say(`  ${word(kind)} ${now[kind].get(t.index)} as planned: ${name(t)}`); }
  // A stopping train by itself: started earlier or later, and readier to stand where a faster one goes by. The least standing that gives
  // it so many, or else the most trains.
  const readier = t => {
    if (fixed(t)) return;
    const had = now.borne.get(t.index) ?? 0, old = day.lift(t); let best = null;
    for (const widen of [0, 1200, 3600]) for (const boost of [.5, 1, 2]) {
      const p = day.solve(t, { relax: 1, widen, boost: boost * BOOK.manyWorth }); if (!p.stands || !may(t, old, p)) continue;
      day.lay(t, p); const next = count(), n = Math.min(BOOK.many, next.borne.get(t.index) ?? 0), still = stood(p);
      if (n > had && still <= rest.get(t) && kept(next) && next.all >= now.all - BOOK.manyLoss && (!best || n > best.n || (n === best.n && still < best.still))) best = { n, still, p, next };
      day.lift(t);
    }
    if (best) { best.p.step = old.step ?? 0; now = best.next; } day.lay(t, best?.p ?? old);
  };
  // A fast train by itself: the start, within what its row allows, from which it goes by the most.
  const sooner = t => {
    if (fixed(t)) return;
    const had = now.made.get(t.index) ?? 0, old = day.lift(t), sent = t.sentTo, at = old.stands[0].arr; let best = null;
    for (let by = -BOOK.manyShift; by <= BOOK.manyShift; by += 300) {
      if (!by || at + by < 0 || Math.abs(at + by - day.own(t)) > t.most) continue;
      t.sentTo = at + by; const p = day.solve(t, { relax: 1, narrow: 150 }); if (!p.stands) continue;
      day.lay(t, p); const next = count(), n = next.made.get(t.index) ?? 0;
      if (n > had && kept(next) && next.all >= now.all - BOOK.manyLoss && (!best || n > best.n || (n === best.n && p.cost < best.p.cost))) best = { n, p, next, at: at + by };
      day.lift(t);
    }
    t.sentTo = best ? best.at : sent; if (best) { best.p.step = old.step ?? 0; now = best.next; } day.lay(t, best?.p ?? old);
  };
  for (const [pass, kind] of [[1, 'borne'], [1, 'made'], [2, 'borne'], [2, 'made']]) { // first the slow ones: they have less choice
    const first = trains.filter(t => day.plans.has(t.index) && t.cls !== 'vb' && !LIGHT.includes(t.row.stock) && !chosen[kind].includes(t) && (now[kind].get(t.index) ?? 0) >= BOOK.manyFrom).sort((a, b) => now[kind].get(b.index) - now[kind].get(a.index) || a.index - b.index);
    for (const t of first) {
      if (chosen[kind].length >= BOOK.manyTrains) break;
      if (chosen[kind].some(o => alike(o, t))) continue;
      if (!rest.has(t)) rest.set(t, stood(day.plans.get(t.index)));
      const before = now[kind].get(t.index) ?? 0, much = () => now[kind].get(t.index) ?? 0, undo = trains.filter(o => day.plans.has(o.index)).map(o => [o, day.plans.get(o.index), o.sentTo]), was = now;
      for (let turn = 0; turn < 3 && much() < BOOK.many; turn++) {
        const had = much();
        if (kind === 'borne') readier(t); else sooner(t);
        // Then the others that go the same way about its time, the nearest first.
        const others = day.beside(t, day.plans.get(t.index), BOOK.manyNear).map(i => byIndex.get(i)).filter(o => !fixed(o) && shared(o, t) >= 3 && !(kind === 'made' ? now.pairs.has(t.index * 65536 + o.index) : now.pairs.has(o.index * 65536 + t.index)) && (kind === 'made' ? o.rank < t.rank : o.rank > t.rank));
        for (const o of others) {
          if (much() >= BOOK.many) break; const m = much(), up = next => (next[kind].get(t.index) ?? 0) > m;
          if (kind === 'made') { // the slower one waits for it, from its own time or from another within its row
            const star = new Map([[t.index, BOOK.manyWorth * 2]]), sent = o.sentTo, at = day.plans.get(o.index).stands[0].arr;
            if (!again(o, { relax: 1, widen: BOOK.manyWiden, star }, up)) for (const by of [-900, 900, -1800, 1800, -2700, 2700]) {
              if (at + by < 0 || Math.abs(at + by - day.own(o)) > o.most) continue;
              o.sentTo = at + by; if (again(o, { relax: 1, narrow: 450, star }, up)) break; o.sentTo = sent;
            }
          }
          else { // the faster one a little earlier or later, and the stopping train waits for it
            const old = day.plans.get(o.index), wasNow = now, sent = o.sentTo, at = old.stands[0].arr; let done = false;
            for (const by of [-600, 600, -1200, 1200, -1800, 1800]) {
              if (Math.abs(at + by - day.own(o)) > o.most) continue;
              if (fixed(t)) continue; const held = day.lift(t); day.lift(o); o.sentTo = at + by; const p = day.solve(o, { relax: 1, narrow: 300 });
              if (p.stands) { p.step = old.step ?? 0; day.lay(o, p); const q = day.solve(t, { relax: 1, boost: BOOK.manyWorth }); if (q.stands && may(t, held, q)) { q.step = held.step ?? 0; day.lay(t, q); const next = count(); if (up(next) && stood(q) <= rest.get(t) && kept(next) && next.all >= now.all - BOOK.manyLoss) { now = next; done = true; break; } day.lift(t); } day.lift(o); }
              o.sentTo = sent; day.lay(o, old); day.lay(t, held);
            }
            if (!done) now = wasNow;
          }
        }
        if (much() === had) break;
      }
      if (much() >= BOOK.many) { chosen[kind].push(t); say(`  ${word(kind)} ${much()}, ${before} before: ${name(t)}`); }
      else if (pass === 1 && much() > before && now.all >= was.all) say(`  ${much()} for now, ${before} before: ${t.key}`); // with the gain kept another may get there, or this one the second time
      else { // not reached: the day is as it was
        for (const [o] of undo) if (day.plans.has(o.index)) day.lift(o); for (const [o, p, sent] of undo) { day.lay(o, p); o.sentTo = sent; } const got = much(); now = was; say(`  only ${got}, ${before} before${kind === 'made' ? '' : ' times overtaken'}: ${t.key}`);
      }
    }
  }
  return { made: chosen.made.length, borne: chosen.borne.length, overtakes: now.all };
}
