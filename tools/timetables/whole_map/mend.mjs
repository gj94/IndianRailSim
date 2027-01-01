// Mending a planned day after it has been run (docs/whole-map/planner.md): starts that came away late get another minute, and
// made-up trains are moved by some minutes until fewer trains are on the railway at once. Called for an edition whose list says so:
//   { "starts": ["<catalogue key>", ...],            the starts a run showed late
//     "spread": { "atOnce": 131, "within": [45, 90, 150] } }     as many at once at most, by the count below; nobody moved further than the last
// Nobody is left out, every other train stays as it is, no train that makes or bears BOOK.many overtakes loses that, and a real
// train stays as near to its own time as its row allows, or as near as it was.
import { BOOK } from './settings.mjs';
import { overtakes } from './figures.mjs';

// From when to when a train counts, as a run counts it: the rake comes out of its yard well before the start, a train from beyond the
// map appears a little before its time, and one that has ended is there until its rake is in the yard. Measured on the two trial
// days of the fourth edition, 02:00 to 33:00: with these three the plan's count is the run's within 2 trains (mean square), a peak up to 3 lower.
export function there(day, t) {
  const p = day.plans.get(t.index), s = p.stands[0], z = p.stands.at(-1), x = t.nodes[0], yard = S => Object.values(S.lead).some(v => v > 0);
  return [t.entry ? s.arr - BOOK.shownBefore : day.before1(t) ? day.before1(t).stands.at(-1).arr + 60 : s.dep - (x.S.lead[String(x.dirOut)] ? BOOK.rakeOut : BOOK.noDepot), t.exit ? z.dep : z.arr + (day.after1(t) ? 0 : yard(t.nodes.at(-1).S) ? BOOK.rakeHome : day.after(t))].map(v => Math.max(0, Math.floor(v / 60)));
}
export function counted(day, trains) {
  const at = new Int32Array(3000); for (const t of trains) if (day.plans.has(t.index)) { const [a, b] = there(day, t); for (let m = a; m <= b && m < at.length; m++) at[m]++; }
  let most = 0, when = 0; at.forEach((v, m) => { if (v > most) { most = v; when = m; } }); return { at, most, when };
}

// Whether a stopping train may go from one plan to another: nowhere on its way may the longest time without a stopping train that touches the
// hours people go to work and home in (BOOK.commuter) grow beyond BOOK.commuterGap, or further beyond it; and it calls nowhere in the dead of
// night (BOOK.dead) where it did not before.
export function fine(day, trains, t, old, q) {
  if (t.cls !== 'local' || t.light) return true;
  const N = t.nodes, piece = (n, k) => n[k].st * 4096 + n[k + 1].st, mine = new Map(), dead = p => p.stands.filter(s => BOOK.dead.some(([a, b]) => s.dep > a * 60 && s.arr < b * 60)).length;
  if (dead(q) > dead(old)) return false;
  for (const s of old.stands) if (s.k < N.length - 1) mine.set(piece(N, s.k), { others: [], was: s.dep / 60 }); for (const s of q.stands) if (s.k < N.length - 1 && mine.has(piece(N, s.k))) mine.get(piece(N, s.k)).now = s.dep / 60;
  for (const o of trains) { if (o === t || o.cls !== 'local' || o.light) continue; const p = day.plans.get(o.index); if (!p) continue; for (const s of p.stands) if (s.k < o.nodes.length - 1) mine.get(piece(o.nodes, s.k))?.others.push(s.dep / 60); }
  const longest = (l, a, b) => { const x = [300, ...l.filter(m => m > 300 && m < 1320).sort((u, v) => u - v), 1320]; let most = 0; for (let i = 1; i < x.length; i++) if (x[i] > a && x[i - 1] < b) most = Math.max(most, x[i] - x[i - 1]); return most; };
  for (const { others, was, now } of mine.values()) for (const [a, b] of BOOK.commuter) if (longest(now === undefined ? others : [...others, now], a, b) > Math.max(BOOK.commuterGap, longest([...others, was], a, b)) + 1) return false;
  return true;
}

export function mend({ w, day, trains, kept = new Set(), edition, say = () => {} }) {
  const limit = edition.spread?.atOnce ?? Infinity, clock = s => `${String(Math.floor(s / 3600) % 24).padStart(2, '0')}:${String(Math.floor(s / 60) % 60).padStart(2, '0')}`;
  const on = () => trains.filter(t => day.plans.has(t.index)), roads = w.stations.map(() => []); w.roads.forEach((r, i) => { if (r.face !== false) roads[r.station].push(i); });
  const stood = p => p.stands.slice(1, -1).reduce((s, q) => s + q.dep - q.arr, 0) / 60;
  const over = c => { let n = 0; for (const v of c.at) if (v > limit) n += v - limit; return n; };
  const passes = () => { const l = on().map(tr => ({ tr, p: day.plans.get(tr.index) })), all = overtakes(w, l), made = new Map(), borne = new Map(); for (const o of all) { const a = l[o.by].tr.index, b = l[o.held].tr.index; made.set(a, (made.get(a) ?? 0) + 1); borne.set(b, (borne.get(b) ?? 0) + 1); } return { all: all.length, made, borne, l, rows: all }; };
  const keeps = (now, next) => ['made', 'borne'].every(k => [...now[k]].every(([i, n]) => n < BOOK.many || (next[k].get(i) ?? 0) >= BOOK.many));
  const starting = t => !t.entry && day.plans.has(t.index);
  // What may make a start late, in minutes or so: few free platform roads when the rake wants to come out, other rakes coming out of the same
  // yard then, trains that end there about its time and cross to the yard, one that overtakes it soon with little to spare, midnight.
  const trouble = (t, p, seen) => {
    const st = t.nodes[0].st, D = p.stands[0].dep; let sum = 0;
    if (t.nodes[0].S.lead[String(t.nodes[0].dirOut)]) {
      const free = roads[st].filter(r => !(day.road[r] ?? []).some(o => o.id !== t.index && o.a < D - 600 && o.b > D - 1260)).length; sum += 2 * Math.max(0, 5 - free);
      sum += Math.max(0, 1260 - D) / 60;
      for (const o of trains) { if (o === t || !day.plans.has(o.index)) continue; const q = day.plans.get(o.index); if (starting(o) && o.nodes[0].st === st) sum += 1.5 * Math.max(0, 1 - Math.abs(q.stands[0].dep - D) / 600); }
    }
    for (const o of trains) if (!o.exit && o !== t && day.plans.has(o.index) && o.nodes.at(-1).st === st) { const a = day.plans.get(o.index).stands.at(-1).arr; if (a > D - 300 && a < D + 1320) sum += 2 * (a < D ? 1 : 1 - (a - D) / 1500); }
    const mine = seen.l.findIndex(x => x.tr === t), first = seen.rows.filter(o => o.held === mine && p.stands.some(s => s.k === o.k)).sort((a, b) => a.k - b.k)[0];
    if (first) { const s = p.stands.find(s => s.k === first.k), v = seen.l[first.by], k = v.tr.nodes.findIndex(x => x.st === first.st); let a = v.p.stands.find(x => x.k === k)?.arr; if (a === undefined) { const i = v.p.stands.findIndex(x => x.k > k) - 1, r = v.p.runs[i]; a = r.at + r.run.marks[k - v.p.stands[i].k]; } if (s.arr - D < 3600) sum += Math.max(0, 14 - (a - s.arr) / 60); }
    return sum;
  };
  // The best of the minutes `within` of its place, or null: least trouble (a start of the list) and least crowd, for the least standing and the fewest overtakes lost.
  let now = passes(), crowd = counted(day, trains), moved = [];
  const look = (t, within, start, step = 3) => {
    const old = day.plans.get(t.index), was = [t.sentTo, t.most, t.move], own = day.own(t), secs = t.entry ? t.entry.secs % 60 : 0, at = old.stands[0].arr, ours = t.row.evidence === 'invented';
    const far = Math.max(ours ? 0 : t.move, Math.abs(day.middle(t, old))), base = (start ? trouble(t, old, now) : 0) + stood(old) * .1 - 2 * now.all + over(crowd) * .5;
    let best = null; day.lift(t);
    for (let d = -within; d <= within; d += step) {
      if (Math.abs(d) < 2) continue; const want = Math.round(at / 60) * 60 + d * 60; if (want < 0 || want > 86340) continue;
      t.sentTo = want; t.most = Math.max(was[1], Math.abs(want - own) + 3600);
      const q = day.solve(t, { relax: 1, narrow: 90 }); if (!q.stands || q.stands[0].arr === at) continue;
      if (!ours && Math.abs(day.middle(t, q)) > far + 60) continue;
      if (stood(q) > stood(old) + 12 || !fine(day, trains, t, old, q)) continue;
      q.step = old.step ?? 0; day.lay(t, q); const next = passes(), c = counted(day, trains);
      if (keeps(now, next) && (start ? over(c) <= over(crowd) + 30 : over(c) < over(crowd))) { const cost = (start ? trouble(t, q, next) : 0) + stood(q) * .1 - 2 * next.all + over(c) * .5 + Math.abs(q.stands[0].arr - at) / 60 * .04; if (cost < base - 1 && (!best || cost < best.cost)) best = { cost, q, next, c, sent: [t.sentTo, t.most] }; }
      day.lift(t);
    }
    if (!best) { [t.sentTo, t.most] = was; day.lay(t, old); return null; }
    [t.sentTo, t.most] = best.sent; day.lay(t, best.q);
    const text = `${t.key} ${t.row.name}: ${clock(old.stands[0].dep)} to ${clock(best.q.stands[0].dep)}, overtakes ${best.next.all - now.all >= 0 ? '+' : ''}${best.next.all - now.all}, stands ${(stood(best.q) - stood(old)).toFixed(0)} min, too many at once ${over(crowd)} to ${over(best.c)}${start ? `, trouble ${trouble(t, old, now).toFixed(0)} to ${trouble(t, best.q, best.next).toFixed(0)}` : ''}`;
    now = best.next; crowd = best.c; moved.push(t.key); say(`  MOVED ${text}`); return best;
  };
  const by = new Map(trains.map(t => [t.key, t]));
  for (const key of edition.starts ?? []) { const t = by.get(key); if (!t || !day.plans.has(t.index)) throw new Error(`edition: no start ${key}`); if (!look(t, edition.within ?? 45, true)) say(`  STAYS ${key} ${t.row.name}`); }
  // The small moves first, further ones only for what is left.
  if (edition.spread) for (const within of edition.spread.within) for (let turn = 0; turn < 2 && crowd.most > limit; turn++) {
    const before = over(crowd);
    // Those of whom an end lies in or near the crowded minutes: a move takes them out of some.
    const near = t => { const [a, b] = there(day, t); let n = 0; for (let m = Math.max(0, a - within); m < Math.min(3000, a + within); m++) if (crowd.at[m] > limit) n++; for (let m = Math.max(0, b - within); m < Math.min(3000, b + within); m++) if (crowd.at[m] > limit) n++; return n; };
    const list = on().filter(t => t.row.evidence === 'invented' && !t.light && !kept.has(t.key) && t.cls !== 'vb' && (now.made.get(t.index) ?? 0) < BOOK.many).map(t => [near(t), t]).filter(x => x[0]).sort((a, b) => b[0] - a[0] || a[1].index - b[1].index);
    for (const [, t] of list) { if (crowd.most <= limit) break; look(t, within, false, within > 60 ? 5 : 3); }
    say(`  up to ${within} min, turn ${turn + 1}: ${crowd.most} at once at ${clock(crowd.when * 60)}, ${over(crowd)} train-minutes over ${limit}`); if (over(crowd) >= before) break;
  }
  return { moved, most: crowd.most, when: crowd.when, over: over(crowd) };
}

// Trains put in after all the others, which all stay as they are: { "add": ["<key>", ...], "addMost": 135 }. Each at the free time nearest
// to its own, unless there would then be more at once than `addMost` in minutes where it runs. What it does not get, it is told with.
export function add({ day, trains, edition, say = () => {} }) {
  const by = new Map(trains.map(t => [t.key, t])), most = edition.addMost ?? BOOK.atOnce, clock = s => `${String(Math.floor(s / 3600) % 24).padStart(2, '0')}:${String(Math.floor(s / 60) % 60).padStart(2, '0')}`, out = [];
  for (const key of edition.add) {
    const t = by.get(key); if (!t) throw new Error(`edition: no train ${key}`); if (day.plans.has(t.index)) continue;
    const own = day.own(t), was = [t.sentTo, t.most], before = counted(day, trains).at; let done = null, full = 0;
    for (let d = 0; d <= 86400 && !done; d += 600) for (const want of d ? [own + d, own - d] : [own]) {
      if (want < 0 || want > 86340) continue; t.sentTo = Math.round(want / 60) * 60; t.most = Math.abs(want - own) + 3600;
      const q = day.solve(t, { relax: 1, narrow: 300 }); if (!q.stands) continue;
      q.step = 4; day.lay(t, q); const now = counted(day, trains).at; if (now.some((v, m) => v > most && v > before[m])) { full++; day.lift(t); continue; } done = q; break;
    }
    if (!done) [t.sentTo, t.most] = was;
    out.push({ key, own: clock(own), at: done && clock(done.stands[0].arr), by: done && Math.round((done.stands[0].arr - own) / 60) });
    say(done ? `  ADDED ${key} ${t.row.name}: ${clock(done.stands[0].arr)}, its own time ${clock(own)}` : `  NOT ADDED ${key} ${t.row.name}: ${full ? `${full} free paths, all with more than ${most} at once` : 'no free path at any hour'}`);
  }
  return out;
}
