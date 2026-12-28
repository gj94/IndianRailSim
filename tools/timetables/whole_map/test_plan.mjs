// Tests of the whole-map planner, on the exported railway and a few made-up trains:
//   node tools/timetables/whole_map/test_plan.mjs <model.json>
// Each one fails when what it is about is taken out (the words in brackets say what).
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf } from './trains.mjs'; import { Day } from './planner.mjs'; import { BOOK } from './settings.mjs';
import { amend, onRoad, startsAtRisk } from './amend.mjs'; import { overnight } from './stock.mjs'; import { packOf, faults } from './pack.mjs'; import { overtakes } from './figures.mjs';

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
{ // Tracks on which two trains would touch though no points join them: made up here, at a loop on double line.
  const mid = double.slice(1, -1).find(c => { const S = w.stations[w.codeOf.get(c)]; return S.kind === 'loop' && S.main['1'] !== S.main['-1'] && [1, -1].every(d => w.roads[w.roadOf.get(S.main[d])].face); }), S = w.stations[w.codeOf.get(mid)], [down, up] = ['1', '-1'].map(d => w.roads[w.roadOf.get(S.main[d])]);
  const meetAt = (rows, calls) => {
    const x = new Railway(process.argv[2], { fouling: rows }), R = new Runs(x, new Physics(x), BOOK), day = new Day(x, R), made = (path, start, i) => trainOf(x, { key: 'F' + i, name: 'Test', class: 'mail', stock: 'icf', from: 'A', to: 'B', route: [path[0], path.at(-1)], calls: calls ? [path[0], mid, path.at(-1)] : [path[0], path.at(-1)], times: { [path[0]]: hhmm(start) }, move: 0, must: 'must' }, i);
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
console.log(bad ? `${bad} FAILED` : 'ALL PASSED'); process.exit(bad ? 1 : 0);
