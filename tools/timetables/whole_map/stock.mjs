// Rakes at stations without a depot. The day is one that repeats: a train that comes in after midnight came in
// last night too, and its rake is there for the morning.
import { BOOK } from './settings.mjs';
const DAY = 86400;
export const stockKind = t => t.cls === 'vb' ? 'vb' : t.t.change_ends ? 'unit' : t.cls === 'local' ? 'coaches' : 'express';
// Per station: how many rakes must stand there at midnight for every start to have one, how many there is room for,
// and the starts that go out just before the rake that could have worked them comes in: {train, after}.
export function overnight(w, plans) {
  const at = new Map(), on = new Set(plans.map(x => x.tr)); // the two trains of a rake that stays on its platform need no other
  for (const { tr, p } of plans) for (const [x, s, starts] of [[tr.nodes[0], p.stands[0], true], [tr.nodes.at(-1), p.stands.at(-1), false]]) {
    if ((starts ? tr.entry || (tr.prev && on.has(tr.prev)) : tr.exit || (tr.next && on.has(tr.next))) || x.S.depot) continue;
    const kinds = at.get(x.st) ?? new Map(); at.set(x.st, kinds); const k = stockKind(tr), list = kinds.get(k) ?? []; kinds.set(k, list);
    const turn = (tr.t.change_ends ? BOOK.turnUnit : BOOK.turnLoco), when = starts ? s.dep : s.arr + turn;
    list.push({ starts, tr, t: ((when % DAY) + DAY) % DAY });
  }
  const out = [];
  for (const [st, kinds] of at) {
    let need = 0; const early = [];
    for (const list of kinds.values()) {
      list.sort((a, b) => a.t - b.t || a.starts - b.starts || a.tr.index - b.tr.index);
      let stock = 0, least = 0;
      list.forEach((e, i) => { stock += e.starts ? -1 : 1; if (stock < least) { least = stock; const next = list.slice(i + 1).find(o => !o.starts); if (next && next.t - e.t < BOOK.turnWait) early.push({ train: e.tr, after: next.t, wait: next.t - e.t }); } });
      need -= least;
    }
    out.push({ st, need, room: Math.max(1, w.stations[st].roadIds.filter(r => w.roads[r].face).length - 2), early: early.sort((a, b) => a.wait - b.wait || a.train.index - b.train.index) });
  }
  return out.sort((a, b) => a.st - b.st);
}
