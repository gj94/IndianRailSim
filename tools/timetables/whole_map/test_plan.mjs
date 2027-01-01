// Tests of the whole-map planner, on the exported railway and a few made-up trains:
//   node tools/timetables/whole_map/test_plan.mjs <model.json>
// Each one fails when what it is about is taken out (the words in brackets say what).
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf, holds } from './trains.mjs'; import { Day } from './planner.mjs'; import { BOOK } from './settings.mjs';
import { amend, onRoad, safer, startsAtRisk } from './amend.mjs'; import { add, counted, fine, mend } from './mend.mjs'; import { tidy } from './tidy.mjs'; import { sides } from './sides.mjs'; import { overnight } from './stock.mjs'; import { packOf, faults, repaint } from './pack.mjs'; import { overtakes } from './figures.mjs';
import { many } from './many.mjs'; import { revive } from './kept.mjs'; import { grades, scarceKinds } from './grades.mjs'; import { crowd, ease, share, thin } from './crowd.mjs';

const w = new Railway(process.argv[2]), runs = new Runs(w, new Physics(w), BOOK);
let bad = 0; const ok = (what, yes, more = '') => { if (!yes) bad++; console.log(`${yes ? 'ok  ' : 'FAIL'} ${what}${yes ? '' : ' ' + more}`); };
// Places are taken from the railway by what they are, so the tests hold when the map changes: a
// stretch of stations on one line, and in it the double or the single part.
const single = (a, b) => day0.onlySingle(a, b); const day0 = new Day(w, runs);
function stretch(want, least) {
  for (const s of w.stations) for (const [to] of w.graph[s.index]) {
    const path = [s.index, to]; const dir = Math.sign(w.stations[to].s - s.s);
    if (s.kind !== 'major' || w.linkBetween(s.index, to)) continue;
    while (true) { const at = path.at(-1), next = w.graph[at].find(g => !path.includes(g[0]) && !w.linkBetween(at, g[0]) && Math.sign(w.stations[g[0]].s - w.stations[at].s) === dir); if (!next) break; path.push(next[0]); if (path.length >= least && w.stations[next[0]].kind === 'major') break; }
    const links = path.slice(1).map((b, i) => single(path[i], b)), share = links.filter(Boolean).length / links.length;
    if (path.length >= least && w.stations[path.at(-1)].kind === 'major' && (want ? share > .6 : share === 0) && path.slice(1, -1).some(i => w.stations[i].kind === 'loop')) return path.map(i => w.stations[i].code);
  }
  return null;
}
const hhmm = m => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
let count = 0;
const train = (cls, stock, path, start, calls, move = 20) => trainOf(w, { key: 'T' + count, name: 'Test', class: cls, stock, from: 'A', to: 'B', route: [path[0], path.at(-1)], calls, times: { [path[0]]: hhmm(start), }, move, must: 'must' }, count++);
const lay = (day, t, o) => { const p = day.solve(t, o); if (p.stands) day.lay(t, p); return p; };

const double = stretch(false, 12), one = stretch(true, 6);

ok('a double and a single stretch between major stations', double && one);
{ // Being passed.
  const day = new Day(w, runs), fast = train('sf', 'lhb', double, 640, [double[0], double.at(-1)], 2), slow = train('local', 'memu3', double, 622, 'all', 2);
  const a = lay(day, fast), b = lay(day, slow);
  ok('an express and a stopping train are both planned', a.stands && b.stands, a.fail ?? b.fail);
  const plans = [{ tr: fast, p: a, id: 'S001' }, { tr: slow, p: b, id: 'L001' }], passes = overtakes(w, plans);
  ok('the express passes the stopping train [rewards and stands]', passes.length === 1 && passes[0].by === 0, JSON.stringify(passes));
  ok('nothing runs into anything [shut()]', day.against(slow, b).size === 0 && day.against(fast, a).size === 0);
  const pack = packOf(w, plans, passes); ok('the pack is one the loader takes', faults(pack, w).length === 0, faults(pack, w).join('; '));
  const plain = JSON.stringify(pack), one = plans[0].tr; repaint(plans.map(x => x.tr), { [one.key]: 'other' }); const other = packOf(w, plans, passes), first = other.services[0].stock; other.services[0].stock = pack.services[0].stock; delete one.shownAs;
  ok('another colour changes the name of the kind and nothing else [repaint()]', first === 'other' && JSON.stringify(other) === plain); let none = false; try { repaint([], { x: 'other' }); } catch { none = true; } ok('and a train that is not there is an error', none);
  ok('the passer is booked at the stand', pack.services[1].stops.some(s => s.passers?.includes('S001') && s.booked_wait_minutes > 0));
  // The same trains moved together by force are seen as running into each other.
  const day2 = new Day(w, runs), c = day2.solve(train('sf', 'lhb', double, 640, [double[0], double.at(-1)])); const u = train('sf', 'lhb', double, 641, [double[0], double.at(-1)]), v = day2.solve(u, {}); day2.lay(fast, c);
  ok('two trains on one path are found out [clash()]', day2.against(u, v).size === 1);
  { const x = pack.services[1].stops.find(x => !x.boundary && !x.technical), r = w.roads[w.roadOf.get(x.block)]; r.face = false; ok('a stand on a road without a platform is found out [faults()]', faults(pack, w).some(y => y.includes('no platform'))); r.face = true; }
  pack.services[0].name = 'Test'; pack.services[1].stops[3].minutes_from_origin = 0; ok('a wrong name and a wrong time are found out [faults()]', faults(pack, w).length >= 2);
}
{ // Meeting on single line.
  const day = new Day(w, runs), down = train('sf', 'lhb', one, 600, [one[0], one.at(-1)]), up = train('mail', 'icf', [...one].reverse(), 600, [one[0], one.at(-1)]);
  const a = lay(day, down), b = lay(day, up);
  ok('two trains that meet on single line are both planned', a.stands && b.stands, a.fail ?? b.fail);
  let least = Infinity;
  for (let k = 0; k + 1 < one.length; k++) { const x = w.codeOf.get(one[k]), y = w.codeOf.get(one[k + 1]); if (!single(x, y)) continue; const p = day.leg.get(day.key(x, y))[0], q = day.leg.get(day.key(y, x))[0]; least = Math.min(least, Math.max(q.a - p.b, p.a - q.b)); }
  ok('one is in for a minute before the other goes [crossing]', least >= 60, `${least} s`);
}
{ // A slower train does not go past a faster one that stands. The other train is only its entry at one station.
  const mid = double.slice(1, -1).find(c => { const S = w.stations[w.codeOf.get(c)]; return S.kind === 'loop' && S.roadIds.filter(r => w.roads[r].face).length > 2; }) ?? double.slice(1, -1).find(c => w.stations[w.codeOf.get(c)].kind === 'loop');
  const k = double.indexOf(mid), key = day0.key(w.codeOf.get(mid), w.codeOf.get(double[k + 1]));
  const seen = (day, t, p) => { day.lay(t, p); const o = day.through.get(key).find(o => o.id === t.index); day.lift(t); return o; };
  const one = (cls, calls, rank, from, to) => { // the train alone, then with one that is there from `from` to `to` seconds after its arrival
    const day = new Day(w, runs), t = train(cls, 'lhb', double, 640, calls, 12), was = seen(day, t, day.solve(t)), o = { arr: was.arr + from, dep: was.arr + to, rank, id: 9999 };
    day.through.set(key, [o]); const p = day.solve(t); if (!p.stands) return 'no path: ' + p.fail; const now = seen(day, t, p);
    return rank > t.rank ? now.arr > o.arr && now.dep < o.dep : now.arr < o.arr && now.dep > o.dep;
  };
  const ends = [double[0], double.at(-1)], call = [double[0], mid, double.at(-1)];
  ok('a train that calls does not go on before a faster one standing there [notBefore]', one('mail', call, 2, -120, 600) === false);
  ok('a train that runs through does not go past a faster one standing there [shut()]', one('mail', ends, 2, -120, 300) === false);
  ok('a faster train does not stand while a slower one goes by [notAfter]', one('sf', call, 0, 30, 36) === false);
}
{ // Rakes that have ended or wait to start: their platforms. The others are only entries on the roads.
  const all = (t, day, S, d) => S.ends[d].map(id => w.roadOf.get(id));
  // A journey that ends at a station by the way in `d`, from the nearest large station or loop before it.
  const endsAt = (S, d) => { const back = [S.index]; for (let i = 0; i < 8; i++) { const n = w.graph[back[0]].find(([n]) => !w.linkBetween(back[0], n) && Math.sign(w.stations[back[0]].s - w.stations[n].s) === d); if (!n) break; back.unshift(n[0]); if (w.stations[n[0]].kind === 'loop' && back.length > 3) break; } return back.length > 3 ? train('local', 'memu3', back.map(i => w.stations[i].code), 640, [w.stations[back[0]].code, S.code], 10) : null; };
  let spare = null, single = null;
  for (const S of w.stations) for (const d of [1, -1]) {
    if (S.kind !== 'major') continue; const group = ['1', '-1'].filter(x => S.lead[x] > 0 && S.ends[x].length >= BOOK.spareFrom).map(x => S.ends[x]);
    const t = (!spare && group.length === 1 && group[0].length === S.roadIds.filter(r => w.roads[r].face && w.allows(r, d)).length) || (!single && day0.oneChange(S.index)) ? endsAt(S, d) : null;
    if (!t || !t.nodes || !new Day(w, runs).solve(t).stands) continue;
    if (!spare && group.length === 1 && !day0.oneChange(S.index)) spare = [S, t, group[0].map(id => w.roadOf.get(id))]; else if (!single && day0.oneChange(S.index)) single = [S, t];
  }
  ok('stations to try these on', spare && single, `${!!spare} ${!!single}`);
  if (spare) {
    const [S, t, group] = spare, free = new Day(w, runs).solve(t).stands.at(-1), day = new Day(w, runs), others = group.filter(r => r !== free.road);
    others.forEach((r, i) => day.road[r].push({ a: 0, b: 90000, stand: true, id: 9000 + i }));
    ok('the last free road is not taken by a rake that ends [groupsOf()]', !day.solve(t).stands, S.code);
    day.road[others[0]].length = 0; ok('with one more free it is', !!day.solve(t).stands, S.code);
  }
  if (single) {
    const [S, t] = single, day = new Day(w, runs); day.change[S.index].push({ a: 0, b: 90000, change: true, id: 9000 });
    ok('no second rake changes over where no road is spare [changing()]', !day.solve(t).stands, S.code);
  }
  const t = spare?.[1]; if (t) { const day = new Day(w, runs), p = lay(day, t), e = day.road[p.stands.at(-1).road].find(o => o.id === t.index); ok('an ended rake keeps its platform as long as measured [after()]', Math.abs(e.b - p.stands.at(-1).arr - day.after(t)) < .01 && day.after(t) >= 90); }
}
{ // A train that comes off a single line needs its road; the rake of a start may come early onto it.
  let t = null, S = null;
  for (const x of w.stations) if (!t && x.kind === 'major' && Object.values(x.early ?? {}).some(v => v > 0)) for (const [n] of w.graph[x.index]) {
    if (!day0.onlySingle(n, x.index)) continue;
    const back = [n, x.index]; for (let i = 0; i < 3; i++) { const m = w.graph[back[0]].map(([m]) => m).find(m => !back.includes(m) && !w.linkBetween(back[0], m)); if (m === undefined) break; back.unshift(m); }
    const y = train('local', 'memu3', back.map(i => w.stations[i].code), 640, [w.stations[back[0]].code, x.code], 10); if (!y.nodes || !new Day(w, runs).solve(y).stands || !day0.tight(y, y.nodes.length - 1)) continue;
    t = y; S = x; break;
  }
  ok('a train that ends at a depot station off a single line', !!t);
  if (t) {
    const free = new Day(w, runs).solve(t), end = free.stands.at(-1), until = end.arr + day0.after(t), day = new Day(w, runs), start = { a: until + BOOK.roadGap + 30, b: until + 3600, early: until - 240, id: 99, stand: true };
    for (const r of S.roadIds) day.road[r].push({ ...start });
    const p = day.solve(t), z = p.stands?.at(-1);
    ok('its road is free of a rake that may come early [spells(), tight]', !p.stands || z.arr + day.after(t) + BOOK.roadGap <= start.early + 6 || z.arr > start.b, p.fail ?? `${z.arr - end.arr} s`);
    ok('and one laid down over it is found out [clash()]', day.against(t, free).has(99));
    // A start in a quarter of an hour on the road it would take, others free: it takes one of those.
    const soon = new Day(w, runs); soon.road[end.road].push({ a: until + BOOK.roadGap + 60, b: until + 3600, goes: until + 600, id: 97, stand: true }); const y = soon.solve(t).stands?.at(-1), others = day0.usable(t, t.nodes.length - 1).length > 1;
    ok('a train keeps off a road from which another soon starts, when it has a choice [startSoon]', !others || (y && y.road !== end.road), JSON.stringify([others, y?.road === end.road]));
    // The other way round: a start beside a train that is there already.
    const d = ['1', '-1'].find(d => S.early[d] > 0 && S.ends[d].length), road = w.roadOf.get(S.ends[d][0]), out = [S.index]; for (let i = 0; i < 4; i++) { const m = w.graph[out.at(-1)].map(([m]) => m).find(m => !out.includes(m) && !w.linkBetween(out.at(-1), m) && Math.sign(w.stations[m].s - w.stations[out.at(-1)].s) === +d); if (m === undefined) break; out.push(m); }
    const g = train('local', 'memu3', out.map(i => w.stations[i].code), 640, [S.code, w.stations[out.at(-1)].code], 10), q = new Day(w, runs).solve(g);
    if (q.stands) {
      const from = q.stands[0].dep - day0.before(g.nodes[0]), gone = tight => { const x = new Day(w, runs); for (const r of S.roadIds) x.road[r].push({ a: from - 900, b: from - BOOK.roadGap - 30, id: 98, stand: true, tight }); const v = x.solve(g); return v.stands ? v.stands[0].dep - q.stands[0].dep : null; };
      ok('a start does not bring its rake early onto such a train [early]', day0.before(g.nodes[0], true) > day0.before(g.nodes[0]) && gone(false) === 0 && gone(true) !== 0, JSON.stringify([gone(false), gone(true)]));
    } else ok('a start at that station', false, q.fail);
  }
}
{ // Trains that overtake many: an express and stopping trains before it, all where they are best for the day as a whole.
  const was = { many: BOOK.many, manyFrom: BOOK.manyFrom }, build = () => { const day = new Day(w, runs), all = [train('sf', 'lhb', double, 700, [double[0], double.at(-1)], 2)]; for (const m of [612, 644, 688, 692, 706, 738]) all.push(train('local', 'memu3', double, m, 'all', 12)); for (const t of all) lay(day, t); return { day, all }; };
  const made = ({ day, all }) => overtakes(w, all.map(tr => ({ tr, p: day.plans.get(tr.index) }))).filter(o => o.by === 0).length, x = build(), y = build(), before = made(x), told = ({ day, all }) => JSON.stringify(all.map(t => day.plans.get(t.index).stands));
  const total = ({ day, all }) => overtakes(w, all.map(tr => ({ tr, p: day.plans.get(tr.index) }))).length;
  BOOK.manyFrom = 1; BOOK.many = 50; const old = told(y), sum = total(y); many(w, y.day, y.all); ok('a day in which no train can overtake so many has no fewer overtakes for the try, or is as it was [undo]', told(y) === old || (total(y) >= sum && made(y) > before), `${sum} ${total(y)}`);
  ok('and nothing runs into anything in it', y.all.every(t => y.day.plans.has(t.index) && y.day.against(t, y.day.plans.get(t.index)).size === 0));
  BOOK.many = before + 1; const got = many(w, x.day, x.all); Object.assign(BOOK, was);
  ok('a train overtakes one more when others are moved for it [many()]', got.made === 1 && made(x) >= before + 1, `${before} before, ${made(x)} after`);
  ok('and nothing runs into anything after it', x.all.every(t => x.day.against(t, x.day.plans.get(t.index)).size === 0));
}
{ // A stopping train that more go by than before stands no longer in all for it.
  const was = { many: BOOK.many, manyFrom: BOOK.manyFrom, manyTrains: BOOK.manyTrains }, day = new Day(w, runs), slow = train('local', 'memu3', double, 660, 'all', 20), all = [slow, ...[690, 705, 725, 745].map(m => train('vb', 'vb16', double, m, [double[0], double.at(-1)], 40))]; for (const t of all) lay(day, t);
  const stood = () => day.plans.get(slow.index).stands.slice(1, -1).reduce((s, q) => s + q.dep - q.arr, 0), borne = () => overtakes(w, all.map(tr => ({ tr, p: day.plans.get(tr.index) }))).filter(o => o.held === 0).length, had = stood(), before = borne();
  Object.assign(BOOK, { many: 4, manyFrom: 0, manyTrains: 1 }); many(w, day, all); Object.assign(BOOK, was);
  ok('a train that is overtaken more often stands no longer for it [readier()]', borne() >= before && stood() <= had, `${before} ${borne()} ${had} ${stood()}`); console.log(`     (${before} to ${borne()} times overtaken, ${had / 60} to ${stood() / 60} min)`);
}
{ // A stand whose reason has gone: the express goes, the stopping train that waited for it is laid down anew.
  const day = new Day(w, runs), slow = train('local', 'memu3', double, 660, 'all', 20), fast = [690, 705, 725, 745].map(m => train('vb', 'vb16', double, m, [double[0], double.at(-1)], 40)), all = [slow, ...fast]; for (const t of all) lay(day, t);
  const sum = p => p.stands.slice(1, -1).reduce((s, x) => s + x.dep - x.arr, 0), stood = () => sum(day.plans.get(slow.index)); let p = day.lift(slow); for (const widen of [0, 1200, 3600]) for (const boost of [15, 30, 60]) { const q = day.solve(slow, { relax: 1, widen, boost }); if (q.stands && sum(q) > sum(p)) p = q; } day.lay(slow, p); const first = stood(); let kept = tidy(w, day, all).done; const same = stood();
  for (const t of fast) day.lift(t); const got = tidy(w, day, all); ok('a stand whose reason has gone goes too, one that has its reason stays [tidy()]', first > 1000 && same === first && got.done === 1 && stood() < first - 300, `${kept} ${first} ${same} ${stood()}`);
}
{ // A start with another train soon after it on the same road: one of them takes another.
  let done = null;
  for (const S of w.stations) { if (done || S.kind !== 'major' || S.lead['1'] || S.lead['-1'] || S.roadIds.length < 4) continue;
    for (const [n] of w.graph[S.index]) { const back = w.graph[S.index].map(g => g[0]).find(m => m !== n && Math.sign(w.stations[m].s - S.s) === -Math.sign(w.stations[n].s - S.s)); if (done || back === undefined) continue;
      const path = [w.stations[back].code, S.code, w.stations[n].code], a = train('local', 'memu3', path.slice(1), 660, 'all', 5), b = train('local', 'memu3', path, 650, 'all', 20); if (a.error || b.error) continue; const day = new Day(w, runs), pa = lay(day, a); if (!pa.stands) continue;
      for (let m = 0; m < 30 && !done; m += 1) { b.sentTo = pa.stands[0].dep - 600 + m * 60; const q = day.solve(b, { relax: 1, narrow: 60 }); if (!q.stands) continue; const same = onRoad(w, runs, day, b, q, 1, pa.stands[0].road); if (!same) continue; day.lay(b, same); if (startsAtRisk(w, day, [a, b]).length) { const n1 = safer(w, runs, day, [a, b]); done = [n1, startsAtRisk(w, day, [a, b]).length, day.against(b, day.plans.get(b.index)).size]; } day.lift(b); } } }
  ok('a start with little room after it, or the next train, goes to another road [safer()]', done?.join() === '1,0,0', String(done));
}
{ // The worth of being passed by one certain train.
  const day = new Day(w, runs), fast = train('sf', 'lhb', double, 700, [double[0], double.at(-1)], 2); lay(day, fast); let shy = 0, moved = 0;
  for (let m = 560; m < 700; m += 10) { const t = train('local', 'memu3', double, m, 'all', 10), by = o => { const p = day.solve(t, o); return overtakes(w, [fast, t].map(tr => ({ tr, p: tr === t ? p : day.plans.get(fast.index) }))).length; }; if (by({})) continue; shy++; if (by({ star: new Map([[fast.index, 200]]) })) moved++; }
  ok('a train that would keep clear of a faster one waits for it when that is worth enough [star]', shy > 0 && moved > 0, `${shy} ${moved}`);
}
{ // Who goes first when the day is full.
  const row = (key, cls, stock, more) => { const t = train(cls, stock, double, 600, 'all'); Object.assign(t.row, { evidence: 'invented', days: 0, ...more }); t.must = 'want'; return t; };
  const daily = row('d', 'mail', 'icf', { evidence: 'published', days: 7 }), weekly = row('w', 'mail', 'icf', { evidence: 'published', days: 1 }), rare = row('r', 'mail', 'ddeck'), many4 = Array.from({ length: BOOK.fewest }, () => row('i', 'mail', 'icf', { evidence: 'published', days: 7 })), filler = row('f', 'mail', 'icf');
  const stop = Array.from({ length: BOOK.service + 2 }, () => row('s', 'local', 'memu3')), all = [filler, weekly, rare, daily, ...many4, ...stop], g = grades(all);
  ok('daily trains and the few of a kind come first, then trains of some days, then fillers [grades()]', g.get(daily) === 0 && g.get(rare) === 0 && g.get(weekly) === 1 && g.get(filler) === 2);
  ok('and the first stopping trains of a line, not the rest [service]', stop.filter(t => g.get(t) === 0).length === BOOK.service, String(stop.filter(t => g.get(t) === 0).length));
  ok('a kind with too few trains is named [scarceKinds()]', scarceKinds(w, all, t => t !== rare).some(k => k[0] === 'ddeck' && k[1] === 0) && !scarceKinds(w, all, () => true).some(k => k[0] === 'icf'));
}
{ // Too many at once.
  const day = new Day(w, runs), all = [600, 620, 640, 660, 680, 1100].map(m => train('sf', 'lhb', double, m, [double[0], double.at(-1)])); for (const t of all) lay(day, t); const g = new Map(all.map((t, i) => [t, [0, 2, 1, 2, 1, 2][i]])), was = BOOK.atOnce, most = crowd(day, all).most;
  all[2].row.worth = 1; all[4].row.worth = 9; BOOK.atOnce = 2; const gone = thin(day, all, g).map(t => all.indexOf(t)).sort(); BOOK.atOnce = was;
  ok('fillers give way first, then the last by worth, and only where the day is too full [thin()]', most > 2 && crowd(day, all).most <= 2 && gone.join() === '1,3,4', `${most} ${gone}`);
}
{ // Too many on a single line.
  const day = new Day(w, runs), all = [500, 560, 620, 680, 740].map(m => train('mail', 'icf', one, m, [one[0], one.at(-1)])); for (const t of all) lay(day, t); const g = new Map(all.map((t, i) => [t, [0, 2, 1, 2, 1][i]])), was = BOOK.bear;
  const most = () => Math.max(...one.slice(1).map((c, k) => [w.codeOf.get(one[k]), w.codeOf.get(c)]).filter(([a, b]) => single(a, b)).map(([a, b]) => share(day, a, b))), full = most();
  all[1].row.worth = 1; all[3].row.worth = 9; all[4].row.worth = 9; all[3].row.pair = all[2].key;
  BOOK.bear = full * .61; const got = ease(w, day, all, g).gone.map(x => all.indexOf(x[0])), after = most(); BOOK.bear = 0; const rest = ease(w, day, all, g); BOOK.bear = was;
  ok('where a single line is too full the last by worth gives way with its way back, and no more than need be [ease()]', got.join() === '3,2' && after <= full * .61 && after > 0, `${got} ${full} ${after}`);
  ok('but never one of the first grade, and that is said', rest.gone.every(x => x[0] !== all[0]) && rest.left.length > 0 && day.plans.has(all[0].index));
}
{ // Seats alone are not for the night.
  const at = (stock, evidence, name = 'Test') => trainOf(w, { key: 'T' + count, name, class: 'sf', stock, evidence, from: 'A', to: 'B', route: [double[0], double.at(-1)], calls: [], times: { [double[0]]: '10:00' }, move: 45, must: 'want' }, count++);
  ok('a made-up train with seats alone keeps its hours, others may be sent further [seatsOnly]', at('tejas', 'invented').most === BOOK.seatsMove * 60 && at('tejas', 'invented').move <= BOOK.seatsMove * 60 && at('lhb', 'invented').most > 3 * BOOK.seatsMove * 60 && at('lhb', 'invented', 'X Intercity').most === BOOK.seatsMove * 60 && at('tejas', 'published').most === BOOK.farthest.published * 60);
}
{ // A journey ends where its rake can leave for the yard.
  let seen = 0, wrong = '';
  for (const S of w.stations) for (const d of ['1', '-1']) for (const kind of ['memu3', 'lhb']) {
    const ways = S.yard.end[d], n = w.graph[S.index].map(([m]) => m).find(m => !w.linkBetween(m, S.index) && Math.sign(S.s - w.stations[m].s) === +d); if (n === undefined || !Object.keys(ways).length) continue;
    const t = train('local', kind, [w.stations[n].code, S.code], 640, [w.stations[n].code, S.code], 10); if (!t.nodes) continue; const x = t.nodes.at(-1);
    const has = r => (ways[w.roads[r].id] ?? []).some(u => u.room >= t.t.length && holds(u.stock, t.t)), no = x.roads.filter(r => !has(r));
    if (no.length && no.length < x.roads.length) { seen++; for (const r of no) if (!x.second.has(r)) wrong += ` ${w.roads[r].id}`; }
    if (x.roads.some(has) && x.roads.every(r => x.second.has(r))) wrong += ` all at ${S.code}`;
  }
  ok('a journey ends on a road its rake can leave for the yard [unsuited()]', seen > 0 && !wrong, `${seen} places${wrong}`);
}
{ // Rakes overnight where there is no depot. Only what the rule reads of a plan.
  const S = w.stations.find(s => s.kind === 'major' && !s.depot), a = { st: S.index, S }, b = { st: 0, S: { depot: true } };
  const go = (i, h) => ({ tr: { index: i, cls: 'mail', t: {}, nodes: [a, b] }, p: { stands: [{ dep: h * 3600 }, { arr: h * 3600 + 9000 }] } }), come = (i, h) => ({ tr: { index: i, cls: 'mail', t: {}, nodes: [b, a] }, p: { stands: [{ dep: 0 }, { arr: h * 3600 }] } });
  const at = plans => overnight(w, plans).find(x => x.st === S.index);
  ok('a rake that comes in after midnight is there for the morning [% DAY]', at([go(1, 4), come(2, 25)]).need === 0);
  const late = at([go(1, 6), come(2, 20), go(3, 18), come(4, 18.2)]);
  ok('a start just before its rake comes in needs one more overnight, and is named [early]', late.need === 2 && at([go(1, 6), come(2, 20), go(3, 19), come(4, 18.2)]).need === 1 && late.early.some(e => e.train.index === 3 && Math.abs(e.after - (18.2 * 3600 + BOOK.turnLoco)) < 1), JSON.stringify(late.need));
}
{ // A road that one line's trains depend on.
  let found = null;
  for (const S of w.stations) { const all = day0.scarce(S.index); for (const [r, who] of all) for (const [n] of who) if (!found && single(n, S.index) && w.roads[r].room > 300) found = [S, r, n]; }
  ok('a large station where a line reaches few of the roads', !!found);
  if (found) {
    const [S, , n] = found, back = [S.index, n]; for (let i = 0; i < 12 && w.stations[back.at(-1)].roadIds.length < 2 + (i < 2); i++) { const m = w.graph[back.at(-1)].find(([m]) => !back.includes(m) && single(m, back.at(-1))); if (!m) break; back.push(m[0]); }
    const codes = back.reverse().map(i => w.stations[i].code), t = train('local', 'icf', codes, 640, [codes[0], codes.at(-1)], 10), day = new Day(w, runs), p = day.solve(t);
    const k = t.nodes.length - 1, near = day.approach(t, k), end = p.stands?.at(-1);
    ok('its road is held from the last section on [approach()]', p.stands && near > 200 && (day.lay(t, p), day.road[end.road].find(o => o.id === t.index).a <= end.arr - near + .01), `${codes.join('-')} ${p.fail ?? ''} ${near}`);
    if (p.stands) { const d2 = new Day(w, runs); for (const r of day.roadsAt(t, k)) d2.road[r].push({ a: 0, b: end.arr - near / 2, stand: true, id: 9000 }); const q = d2.solve(t); ok('it does not set out while another still stands there [into]', !q.stands || q.stands.at(-1).arr - near >= end.arr - near / 2, S.code); }
  }
}
{ // A train with a choice leaves such a road to those that have none. At a station where it would stand there otherwise.
  let tried = 0, moved = 0; const price = BOOK.scarceRoad;
  for (const S of w.stations) { const all = day0.scarce(S.index); if (!all.size) continue;
    for (const [a] of w.graph[S.index]) for (const [b] of w.graph[S.index]) {
      if (a === b || [...all.values()].some(who => who.has(a) || who.has(b))) continue;
      const c = [a, S.index, b].map(i => w.stations[i].code), t = train('mail', 'icf', c, 640, c, 10); if (!t.nodes || t.nodes[1].reverse) continue;
      const stand = p => { BOOK.scarceRoad = p; const q = new Day(w, runs).solve(t); BOOK.scarceRoad = price; return q.stands?.find(s => s.k === 1)?.road; };
      const free = stand(0); if (free === undefined || !all.has(free) || !day0.usable(t, 1).some(r => !all.has(r))) continue;
      tried++; if (!all.has(stand(price))) moved++;
    }
  }
  ok('a train with a choice leaves the road to those without [scarcePrice()]', tried > 0 && moved > 0, `${moved} of ${tried}`);
}
{ // Which yards take which stock.
  const kinds = { icf: false, memu3: true, vb8: true, emu: true }, is = (kind, want) => Object.keys(kinds).every(k => holds(kind, { stock: k, change_ends: kinds[k] }) === want.includes(k));
  ok('a yard takes its own kinds of stock and no other [holds()]', is('any', ['icf', 'memu3', 'vb8', 'emu']) && is('hauled', ['icf']) && is('units', ['memu3', 'vb8', 'emu']) && is('emu', ['emu']) && is('hauled+sets', ['icf', 'memu3', 'vb8']) && is('no such kind', []));
}
{ // Tracks on which two trains would touch though no points join them: made up here, at a loop on double line.
  const mid = double.slice(1, -1).find(c => { const S = w.stations[w.codeOf.get(c)]; return S.kind === 'loop' && S.main['1'] !== S.main['-1'] && [1, -1].every(d => w.roads[w.roadOf.get(S.main[d])].face); }), S = w.stations[w.codeOf.get(mid)], [down, up] = ['1', '-1'].map(d => w.roads[w.roadOf.get(S.main[d])]);
  const meetAt = (rows, calls, wide = [], stock = ['icf', 'icf']) => {
    const x = new Railway(process.argv[2], { fouling: rows, fouling_wide: wide }), R = new Runs(x, new Physics(x), BOOK), day = new Day(x, R), made = (path, start, i) => trainOf(x, { key: 'F' + i, name: 'Test', class: 'mail', stock: stock[i], from: 'A', to: 'B', route: [path[0], path.at(-1)], calls: calls ? [path[0], mid, path.at(-1)] : [path[0], path.at(-1)], times: { [path[0]]: hhmm(start) }, move: 0, must: 'must' }, i);
    const at = (t, p) => { const k = t.nodes.findIndex(n => n.st === S.index), s = p.stands.find(s => s.k === k); if (s) return [s.arr - 20, s.dep + 20]; const y = p.runs.findIndex((r, i) => p.stands[i].k < k && p.stands[i + 1].k > k), r = p.runs[y]; const q = r.run.pass.find(q => q.k === k - p.stands[y].k); return [r.at + q.in, r.at + q.out]; };
    const a = made(double, 640, 0), pa = lay(day, a), ta = at(a, pa), back = [...double].reverse(), alone = made(back, 640, 1), t0 = at(alone, new Day(x, R).solve(alone));
    const b = made(back, 640 + Math.round((ta[0] - t0[0]) / 60), 1); b.move = 1200; const pb = day.solve(b); if (!pb.stands) return null;
    const tb = at(b, pb), twice = new Day(x, R); twice.lay(a, pa); const plain = new Day(x, R).solve(b), forced = twice.against(b, plain).size;
    return { apart: Math.max(ta[0] - tb[1], tb[0] - ta[1]), forced };
  };
  const row = [[down.id, 0, down.length, up.id, 0, up.length, 0]];
  for (const [calls, what] of [[true, 'standing'], [false, 'running through']]) {
    const free = meetAt([], calls), shut = meetAt(row, calls);
    ok(`two trains ${what} on tracks that touch are kept apart [foul]`, free && shut && free.apart < 0 && shut.apart >= 0, JSON.stringify([mid, free, shut]));
    const broad = [...w.fleet.values()].find(f => f.wide)?.stock;
    if (broad) for (const [stock, apart] of [[['icf', 'icf'], false], [[broad, 'icf'], true], [['icf', broad], true], [[broad, broad], true]]) {
      const v = meetAt([], calls, row, stock); ok(`${stock.join(' and ')}, ${what}, on tracks too near for wide trains: ${apart ? 'kept apart' : 'as ever'} [apart()]`, v && (v.apart >= 0) === apart && (v.forced === 1) === apart, JSON.stringify(v));
    }
    ok(`and found out when they are not (${what}) [against]`, shut?.forced === 1 && free?.forced === 0, JSON.stringify([free, shut]));
  }
}
{ // A speed limit by the clock that changes while a train is on its way without a stop: over the longest stretch that has one.
  const near = new Map(); for (const S of w.stations) for (const r of S.roadIds) for (const side of w.roads[r].out) for (const l of side ?? []) if (w.roads[l.to].at !== S.index && l.edges.some(e => w.timedOf[e] >= 0)) { if (!near.has(S.index)) near.set(S.index, new Set()); near.get(S.index).add(w.roads[l.to].at); }
  const majors = w.stations.filter(S => S.kind === 'major').map(S => S.index), ways = majors.flatMap(p => majors.filter(q => q !== p).map(q => w.shortest(p, q))).filter(p => p && p.slice(1).filter((x, i) => near.get(p[i])?.has(x)).length > 1 && !p.slice(1, -1).some(x => w.stations[x].kind === 'major')).sort((p, q) => q.length - p.length || p[0] - q[0]);
  ok('a way over track with a limit by the clock', ways.length > 0);
  const path = ways[0].map(x => w.stations[x].code), changes = [...new Set(w.timed.flatMap(z => z.variants.map(v => v.from)))];
  for (const c of changes) {
    let mixed = 0, wrong = 0, n = 0;
    for (const early of [0, 5, 10, 15, 20, 25, 30, 40, 60]) {
      const t = trainOf(w, { key: 'C' + c + early, name: 'Test', class: 'sf', stock: 'lhb', from: 'A', to: 'B', route: [path[0], path.at(-1)], calls: [path[0], path.at(-1)], times: { [path[0]]: hhmm((c - early + 1440) % 1440) }, move: 0, must: 'must' }, 0), p = new Day(w, runs).solve(t); if (!p.stands) continue;
      n++; const { run, at } = p.runs[0], seen = new Set(run.timed.map(o => { if (Math.abs(o.limit - w.limitDuring(o.e, at + o.in, at + o.out)) > 1e-9) wrong++; return o.limit; }));
      if (seen.size > 1) mixed++;
    }
    ok(`a train that is on the way at ${c / 60}:00 runs under the limit in force where it is just then [Runs.at()]`, n > 6 && mixed > 0 && wrong === 0, JSON.stringify({ n, mixed, wrong }));
  }
}
{ // Sides.
  const both = w.stations.flatMap(s => s.roadIds.filter(r => w.ownSide(r, 1) && w.ownSide(r, -1)));
  const mains = w.stations.filter(s => s.main['1'] !== s.main['-1'] && w.roads[w.roadOf.get(s.main['1'])].lane === 'D' && w.roads[w.roadOf.get(s.main['-1'])].lane === 'U');
  ok('no main is on the side of the other one [ownSide()]', mains.length > 50 && mains.every(s => !w.ownSide(w.roadOf.get(s.main['1']), -1) && !w.ownSide(w.roadOf.get(s.main['-1']), 1)));
  ok('a loop between the mains is on the side of both [ownSide()]', both.some(r => w.roads[r].service === 'loop'), both.length + ' roads');
}
{ // The train's own side of the station.
  const day = new Day(w, runs), t = train('mail', 'icf', double, 640, double), p = day.solve(t);
  // Where it begins, it can choose between a road on its side and one across, both with a way on.
  const pick = (() => { for (const s of w.stations) for (const dir of [1, -1]) for (const cls of ['local', 'mail']) {
    if (!['major', 'loop'].includes(s.kind) || s.main['1'] === s.main['-1']) continue;
    const next = w.graph[s.index].map(g => g[0]).filter(n => !w.linkBetween(s.index, n) && Math.sign(w.stations[n].s - s.s) === dir)[0]; if (next === undefined) continue;
    const a = train(cls, cls === 'local' ? 'memu' : 'icf', [s.code, w.stations[next].code], 640, [s.code, w.stations[next].code]); if (!a?.nodes || a.nodes.length !== 2 || a.nodes[0].dirOut !== dir) continue;
    const use = new Day(w, runs).usable(a, 0), over = use.filter(r => day.across(a, 0, r) && !a.nodes[0].second.has(r)), own = use.filter(r => !day.across(a, 0, r) && w.roads[r].id !== s.main[String(dir)] && !a.nodes[0].second.has(r)); if (!over.length || !own.length) continue;
    return { a, over, own };
  } return null; })();
  let began = null, first = null;
  if (pick) { const day = new Day(w, runs), x = pick.a.nodes[0]; // (between two loops: the main would be cheaper anyhow)
    x.use = [pick.over[0]]; const q = day.solve(pick.a); x.use = [...pick.over, ...pick.own]; pick.a.can = undefined; if (q.stands) { day.lay(pick.a, q); began = q.stands[0]; sides(w, runs, day, [pick.a]); first = day.plans.get(pick.a.index).stands[0]; } }
  ok('a train that begins across the other main goes to its own side at the same minute [roadPrices(last) at the first station]', began && first.dep === began.dep && !new Day(w, runs).across(pick.a, 0, first.road));
  // On the way: put across by hand, as if its own road had been taken when it was planned.
  day.lay(t, p); let put = null;
  for (const s of p.stands.slice(1, -1)) { if (put) break; for (const r of day.usable(t, s.k)) if (!put && day.across(t, s.k, r) && !day.across(t, s.k, s.road)) { const x = t.nodes[s.k], use = x.use; day.lift(t); x.use = [r]; const q = day.solve(t); x.use = use; if (q.stands) put = { k: s.k, r, q }; day.lay(t, q.stands ? q : p); } }
  const times = s => JSON.stringify(s.map(x => x.dep)), made = put && sides(w, runs, day, [t]), after = day.plans.get(t.index);
  ok('a train across the other main goes back to its own side when a road there is free [sides()]', put && made.moved === 1 && !day.across(t, put.k, after.stands.find(s => s.k === put.k).road) && times(after.stands.slice(0, -1)) === times(put.q.stands.slice(0, -1)), JSON.stringify(made));
  // And stays where it is while the roads on its side are taken.
  if (put) {
    day.lift(t); const others = day.usable(t, put.k).filter(r => !day.across(t, put.k, r)), at = put.q.stands.find(s => s.k === put.k), lists = others.map(r => { const e = { a: at.arr - 60, b: at.dep + 60, id: 99999, stand: true }; day.road[r].push(e); return [r, e]; });
    day.lay(t, put.q); const none = sides(w, runs, day, [t]); ok('but not onto a road where another stands [against() in sides()]', none.moved === 0 && day.plans.get(t.index).stands.find(s => s.k === put.k).road === put.r, JSON.stringify(none));
    for (const [r, e] of lists) day.road[r].splice(day.road[r].indexOf(e), 1);
    const most = [BOOK.minorMost, BOOK.majorMost]; BOOK.minorMost = BOOK.majorMost = (at.dep - at.arr) / 60; const held = sides(w, runs, day, [t]); [BOOK.minorMost, BOOK.majorMost] = most;
    ok('nor where it would then stand longer than any train may [longer()]', held.moved === 0, JSON.stringify(held));
  }
}
{ // Too much standing, and the order of the lists.
  const day = new Day(w, runs), t = train('sf', 'lhb', double, 640, [double[0], double.at(-1)]), p = lay(day, t), before = JSON.stringify([...day.leg].map(x => x[1].length));
  day.lift(t); ok('a train taken up leaves nothing behind [lift()]', [...day.leg.values()].every(l => !l.length) && day.road.every(l => !l.length)); day.lay(t, p);
  ok('and laid down again it is as before', JSON.stringify([...day.leg].map(x => x[1].length)) === before);
  ok('the same question has the same answer', JSON.stringify(new Day(w, runs).solve(t).stands) === JSON.stringify(new Day(w, runs).solve(t).stands));
}
{ // A further edition.
  const day = new Day(w, runs), end = w.codeOf.get(double.at(-1)), a = train('sf', 'lhb', double, 640, [double[0], double.at(-1)]), b = train('sf', 'lhb', double, 700, [double[0], double.at(-1)]), c = train('sf', 'lhb', double, 760, [double[0], double.at(-1)]);
  const pa = lay(day, a), pb = lay(day, b), was = JSON.stringify(pb.stands), k = a.nodes.length - 1, spare = day.usable(a, k).filter(r => r !== pa.stands.at(-1).road);
  day.lift(a); const q = spare.map(r => onRoad(w, runs, day, a, pa, k, r)).find(Boolean); day.lay(a, pa);
  ok('a train goes to another road with its other times kept [onRoad()]', q && q.stands.at(-1).road !== pa.stands.at(-1).road && q.stands[0].dep === pa.stands[0].dep && Math.abs(q.stands.at(-1).arr - pa.stands.at(-1).arr) < 180);
  const taken = q.stands.at(-1).road; day.lift(b); const near = train('sf', 'lhb', double, 640, [double[0], double.at(-1)]); // another where it would stand
  day.lay(near, { ...pa, stands: pa.stands.map((s, i) => i === pa.stands.length - 1 ? { ...s, road: taken } : { ...s, arr: s.arr - 86400, dep: s.dep - 86400 }), runs: pa.runs.map(r => ({ ...r, at: r.at - 86400 })) });
  day.lift(a); ok('but not onto a road where another stands [against() in onRoad()]', onRoad(w, runs, day, a, pa, k, taken) === null); day.lift(near); day.lay(a, pa); day.lay(b, pb);
  const names = w.stations[end].roadIds.map(r => w.roads[r].id), from = w.roads[pa.stands.at(-1).road].id;
  const made = amend({ w, runs, day, trains: [a, b, c], edition: { changes: [{ key: c.key, at: hhmm(765), within: 5 }], ends: { [double.at(-1)]: { dir: a.nodes.at(-1).dirIn, not: [from] } } } });
  ok('an edition adds a train at the time given', day.plans.has(c.index) && Math.abs(day.plans.get(c.index).stands[0].dep - 765 * 60) <= 300, JSON.stringify(made));
  ok('and takes ending trains off a road where another is free [ends]', [...day.plans.values()].every(p => w.roads[p.stands.at(-1).road].id !== from), JSON.stringify(made) + names);
  ok('nothing runs into anything after it', [a, b, c].every(t => day.against(t, day.plans.get(t.index)).size === 0));
  ok('a train it does not touch is as it was', made.done.some(d => d.key === b.key) || JSON.stringify(day.plans.get(b.index).stands) === was);
  const late = made.done.length, none = amend({ w, runs, day, trains: [a, b, c], edition: { changes: [{ key: a.key, later: { [double[0]]: 3 } }] } });
  ok('a train leaves later when the list says so [later]', late > 0 && none.done.length === 1 && day.plans.get(a.index).stands[0].dep === pa.stands[0].dep + 180, JSON.stringify(none));
}
{ // A start where the rake is on its road only just before it leaves, and a train with time in hand that comes to the same road.
  const st = w.stations.find(s => s.kind === 'major' && !s.lead['1'] && !s.lead['-1'] && s.roads.length > 3);
  const at = (road, first, arr, dep, hand) => ({ t: { index: count++, key: 'R' + count, nodes: [{ S: st, dirOut: 1 }], entry: first ? null : {} }, p: { stands: [{ k: 0, road, arr, dep }] }, hand });
  const risk = list => startsAtRisk(w, { plans: new Map(list.map(x => [x.t.index, x.p])), shape: t => ({ recover: [list.find(x => x.t === t).hand] }) }, list.map(x => x.t)).length, r = st.roadIds[0], o = st.roadIds[1];
  ok('a train that comes early to a road before the rake is there is seen [startsAtRisk()]', risk([at(r, true, 36000, 36000, 0), at(r, false, 36480, 36780, 240)]) === 1);
  ok('not one that comes to another road, or later', risk([at(r, true, 36000, 36000, 0), at(o, false, 36480, 36780, 240)]) === 0 && risk([at(r, true, 36000, 36000, 0), at(r, false, 37200, 37500, 240)]) === 0);
}
{ // After a run: fewer at once, by moving made-up trains only; and trains put in at the end.
  const day = new Day(w, runs), ends = [double[0], double.at(-1)], made = [600, 640, 680].map(m => { const t = train('local', 'icf', double, m, ends); t.row.evidence = 'invented'; return t; }), real = train('local', 'icf', double, 720, [ends[0], double[5], ends[1]]); real.row.evidence = 'published';
  const all = [...made, real]; for (const t of all) lay(day, t); const were = new Map(all.map(t => [t, day.plans.get(t.index).stands[0].dep]));
  const c = counted(day, all), p = day.plans.get(made[0].index), last = Math.floor(p.stands.at(-1).arr / 60); day.lift(made[1]); day.lift(made[2]); day.lift(real);
  ok('a train that has ended is counted until its rake is in the yard [counted()]', counted(day, all).at[last + 5] === 1 && counted(day, all).at[last + 60] === 0); for (const t of [made[1], made[2], real]) lay(day, t);
  const m = mend({ w, day, trains: all, edition: { spread: { atOnce: c.most - 1, within: [150] } } });
  const over = x => x.at.reduce((n, v) => n + Math.max(0, v - c.most + 1), 0);
  ok('made-up trains are moved so that fewer are there at once [mend()]', c.most > 1 && m.moved.length > 0 && over(counted(day, all)) < over(c), `${c.most} ${JSON.stringify(m)}`);
  ok('the real one keeps its time, nobody is left out and none runs into another', day.plans.get(real.index).stands[0].dep === were.get(real) && all.every(t => day.plans.has(t.index) && day.against(t, day.plans.get(t.index)).size === 0));
  const more = train('local', 'icf', double, 660, ends); more.row.evidence = 'published'; const top = counted(day, all), put = add({ day, trains: [...all, more], edition: { add: [more.key], addMost: top.most } })[0];
  ok('a train put in at the end gets a free time and does not make the fullest minute fuller [add()]', day.plans.has(more.index) && counted(day, [...all, more]).most <= top.most, JSON.stringify(put));
  day.lift(more); const none = add({ day, trains: [...all, more], edition: { add: [more.key], addMost: 0 } })[0]; ok('and has no place where there would be too many at once', !none.at && !day.plans.has(more.index));
}
{ // A stopping train is not moved away from the hours people need it in, nor into the dead of night.
  const day = new Day(w, runs), ends = [double[0], double.at(-1)], at = [360, 480, 600, 720, 840, 990, 1110, 1230], all = at.map(m => train('local', 'icf', double, m, ends)); for (const t of all) lay(day, t);
  const may = (t, minutes, trains = all) => { const p = day.plans.get(t.index), by = minutes * 60, q = { ...p, stands: p.stands.map(s => ({ ...s, arr: s.arr + by, dep: s.dep + by })) }; day.lift(t); const yes = fine(day, trains, t, p, q); day.lay(t, p); return yes; };
  ok('a stopping train may go some minutes', may(all[6], 20) && may(all[3], -60)); ok('but not leave a long time without one in the evening [fine()]', !may(all[6], -240) && !may(all[6], 200)); ok('nor in the morning', !may(all[1], 200));
  const night = train('local', 'icf', double, 900, ends); lay(day, night); ok('and not go into the dead of night', !may(night, -14 * 60, [...all, night])); const fast = train('mail', 'icf', double, 1050, ends); lay(day, fast); ok('an express may', may(fast, -300, [...all, fast]));
}
{ // One rake for two trains: it stays on its road until the next one leaves (`forms`), and roads named in a row (`platforms`).
  const day = new Day(w, runs), back = [...double].reverse(), a = train('local', 'memu3', double, 600, 'all'), run = lay(day, a), end = Math.ceil(run.stands.at(-1).arr / 60); day.lift(a);
  const b = train('local', 'memu3', back, end + 2, 'all'), c = train('local', 'memu3', back, end + 30, 'all'); a.next = b; b.prev = a;
  const pa = lay(day, a), pb = lay(day, b), last = pa.stands.at(-1), first = pb.stands?.[0];
  ok('the next train leaves from the road its rake came in on [solve()]', first && first.road === last.road, pb.fail);
  ok('and not before the rake has turned [turnForms]', first && first.dep >= last.arr + BOOK.turnForms, `${last.arr} ${first?.dep}`);
  ok('the two are not in each other\'s way there [own1()]', day.against(b, pb).size === 0 && day.against(a, pa).size === 0);
  const other = train('local', 'memu3', back, end + 30, 'all'), po = { ...pb, stands: pb.stands.map(s => ({ ...s, arr: s.arr - 120, dep: s.dep - 120 })), runs: pb.runs.map(r => r && { ...r, at: r.at - 120 }) };
  ok('a train of another rake would be [entries()]', day.against(other, po).size > 0);
  const pack = packOf(w, [{ tr: a, p: pa, id: 'L001' }, { tr: b, p: pb, id: 'L002' }], []); ok('the pack carries the link [packOf()]', pack.services.find(x => x.id === 'L001').forms === 'L002' && faults(pack, w).length === 0, faults(pack, w).join('; '));
  // A rake that waits for hours, longer than the time a train may be moved: another on its road in between is seen from both ends.
  for (const first of [true, false]) {
    const day = new Day(w, runs), a = train('local', 'memu3', double, 600, 'all'), pa = lay(day, a), arr = Math.ceil(pa.stands.at(-1).arr / 60), road = pa.stands.at(-1).road; day.lift(a);
    const b = train('local', 'memu3', back, arr + 300, 'all'), named = { [double.at(-1)]: [[w.roads[road].id.slice(double.at(-1).length + 1)], [w.roads[road].id.slice(double.at(-1).length + 1)]] };
    const c = trainOf(w, { ...train('local', 'memu3', back, arr + 150, 'all').row, platforms: named }, count++), fixed = t => trainOf(w, { ...t.row, platforms: named }, count++), a2 = fixed(a), b2 = fixed(b);
    a2.next = b2; b2.prev = a2; const order = first ? [a2, b2] : [b2, a2], alone = order.map(t => lay(day, t)); ok(`a rake can wait for hours, ${first ? 'the first train' : 'the second'} laid down first [freeUntil()]`, alone.every(p => p.stands), alone.map(p => p.fail).join());
    for (const t of [a2, b2]) if (day.plans.has(t.index)) day.lift(t);
    lay(day, order[0]); lay(day, c); const p = day.solve(order[1]); ok('and not where another train stands meanwhile', !p.stands || day.against(order[1], p).size === 0, 'runs into it');
  }
  // A train with `on_time` starts at its time, and leaves a station at the time given for it, or after the longest stand allowed.
  {
    const day = new Day(w, runs), plain = train('local', 'memu3', double, 600, 'all', 5), p0 = day.solve(plain), mid = double.findIndex((c, k) => k > 3 && k < double.length - 2), at = k => p0.stands.find(s => s.k === k);
    const go = Math.ceil((at(mid).dep - p0.stands[0].dep) / 60), put = (late, most) => { const t = trainOf(w, { ...plain.row, times: { ...plain.row.times, [double[0]]: hhmm(600), [double[mid]]: hhmm(600 + go + late), [double.at(-1)]: hhmm(600 + go + late + 300) }, on_time: { [double[mid]]: most } }, count++), p = day.solve(t); return p.stands && [p.stands[0].dep / 60, p.stands.find(s => s.k === mid).dep / 60]; };
    const a1 = put(6, 9), b1 = put(30, 9);
    ok('a train starts at its time and leaves a station at the time given for it [on_time]', a1 && Math.abs(a1[0] - 600) <= 1 && Math.abs(a1[1] - 606 - go) <= 1.2, JSON.stringify(a1));
    const far = trainOf(w, { ...plain.row, on_time: {}, farthest: 12 }, count++);
    ok('and never farther from its time than its row allows [farthest]', Math.abs(day.solve(far, { widen: 7200, relax: 2, star: null }).stands[0].dep / 60 - 600) <= 12 && far.most === 720, String(far.most));
    ok('and stands there no longer than allowed', b1 && b1[1] < 600 + go + 12, JSON.stringify(b1));
  }
  // Where only one rake at a time may stand before or after its journey, one whose row names other roads has no part in that.
  { const S = w.stations.find(s => day0.oneChange(s.index)), few = S && [...day0._one.get(S.index)].map(r => r.slice(S.code.length + 1)), row = p => ({ row: { platforms: { [S.code]: [p, p] } } });
    ok('a rake that stands on other roads than the few of a yard has no part in their rule [oneChange()]', S && day0.oneChange(S.index, row(few)) && !day0.oneChange(S.index, row(['P0'])) && day0.oneChange(S.index, { row: {} })); }
  // `past`: a stretch run on the track beside the pair. Two trains on it stay out of the way of one on the pair, and of each other the opposite way.
  {
    const runs1 = (codes) => { const t = trainOf(w, { ...train('mail', 'vb8', codes, 600, []).row, past: [`${codes[0]}-${codes.at(-1)}`] }, count++); return !t.error && !!new Day(w, runs).solve(t, { narrow: 0 }).stands; };
    const pair = (() => {
      for (const S of w.stations) for (const r of S.roadIds) for (const out of w.roads[r].out) for (const l of out ?? []) {
        const T = w.stations[w.roads[l.to].at]; if (T.index === S.index || w.portals[S.code] || w.portals[T.code] || w.graph[S.index].some(g => g[0] === T.index) || !day0.onlySingle(S.index, T.index)) continue;
        const codes = w.shortest(S.index, T.index).map(i => w.stations[i].code); if (codes.length > 2 && runs1(codes) && runs1([...codes].reverse())) return [S, T];
      }
      return null;
    })();
    if (w.portals['@MSB']) ok('there is a track past some halts to try it on [past]', !!pair);
    if (pair) {
      const day = new Day(w, runs), codes = w.shortest(pair[0].index, pair[1].index).map(i => w.stations[i].code), halts = codes.slice(1, -1), name = `${codes[0]}-${codes.at(-1)}`, put = (path, start, past) => trainOf(w, { ...train('mail', 'vb8', path, start, []).row, ...(past ? { past: [name] } : {}) }, count++);
      const x = put(codes, 600, true), slow = train('local', 'memu3', codes, 597, 'all', 0), other = put([...codes].reverse(), 600, true);
      ok('a train can run on the track past the halts [past]', !x.error && !x.nodes.some(n => halts.includes(n.S.code)), x.error);
      if (!slow.error && !x.error && !other.error) {
        const same = put(codes, 600, false); lay(day, slow);
        const p = day.solve(x), q = day.solve(same), end = o => o.stands?.at(-1).arr ?? Infinity;
        ok('beside a slower one, which the pair would keep it behind', !!p.stands && end(q) > end(p) + 60, `${p.fail} ${end(p)} ${end(q)}`);
        if (p.stands) {
          day.lay(x, p); const o = day.solve(other), b = new Day(w, runs).solve(other); ok('and one the opposite way does not meet it there', !!o.stands && day.against(other, o).size === 0, o.fail);
          ok('as it would if it were alone', !!b.stands && day.against(other, b).size > 0, b.fail);
        }
      }
    }
  }
  const code = double.at(-1), roads = a.nodes.at(-1).roads.map(r => w.roads[r].id), want = roads.at(-1).slice(code.length + 1);
  const made = platforms => trainOf(w, { ...a.row, key: 'named', platforms: { [code]: [null, platforms] } }, count++);
  ok('a row can name the roads its rake may end on [platforms]', roads.length > 1 && made([want]).nodes.at(-1).roads.map(r => w.roads[r].id).join() === roads.at(-1) && made(['P99']).error !== undefined, JSON.stringify(made(['P99']).error));
}
{ // A kept plan on a track that has become some seconds slower.
  const day = new Day(w, runs), t = train('local', 'memu3', double, 622, 'all', 2), p = lay(day, t); day.lift(t);
  const kept = less => ({ cost: 0, stands: p.stands.map((q, i) => [q.k, w.roads[q.road].id, q.arr - (i === 2 ? less : 0), q.dep - (i === 2 ? less : 0), q.lead]) });
  const as = revive(w, runs, day, t, kept(0)), few = revive(w, runs, day, t, kept(6)), many = revive(w, runs, day, t, kept(90));
  ok('seconds lost before a stop are passed on, a minute and more is not [PASSED, left]', as && few && few.stands.every((q, i) => i === 0 || i === few.stands.length - 1 || q.dep - q.arr > t.nodes[q.k].dwell - .6) && Math.abs(few.stands[2].dep - as.stands[2].dep) < 1.1 && !many);
}
{ // A portal whose track leads to some of the station's roads only.
  let seen = 0, wrong = [];
  for (const [token, p] of Object.entries(w.portals)) for (const [d, r] of Object.entries(p.roads)) {
    const S = w.stations[w.codeOf.get(p.station)], into = +d !== p.out; if (!r.reach || !into || r.reach.length === S.roadIds.length) continue;
    const next = w.graph[S.index].map(g => g[0]).find(n => r.reach.some(x => (w.roads[w.roadOf.get(x)].out[+d > 0 ? 1 : 0] ?? []).some(l => w.roads[l.to].at === n)) && w.stations[n].kind === 'major'); if (next === undefined) continue;
    const t = trainOf(w, { key: 'P' + count, name: 'Test', class: 'sf', stock: 'lhb', from: 'A', to: 'B', route: [token, w.stations[next].code], calls: [], times: { [w.stations[next].code]: '12:00' }, move: 20, must: 'must' }, count++);
    if (t.error) { wrong.push(t.error); continue; }
    seen++; const roads = new Day(w, runs).roadsAt(t, 0).map(x => w.roads[x].id); if (!roads.length || roads.some(x => !r.reach.includes(x))) wrong.push(`${token}: ${roads}`);
  }
  ok('a train from a portal runs only on the roads its track leads to [door]', !wrong.length && (seen > 0 || !Object.values(w.portals).some(p => Object.values(p.roads).some(r => r.reach?.length === 1))), wrong.join('; '));
}
console.log(bad ? `${bad} FAILED` : 'ALL PASSED'); process.exit(bad ? 1 : 0);
