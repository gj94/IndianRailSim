// A further edition of a planned day (docs/whole-map/planner.md): every train stays as it is but those the
// edition's list names, and each of those is changed as little as will do. The list is timetable work, like
// the catalogue, and not a rule:
//   { "ends":    { "<station>": { "dir": 1, "not": ["<road>", ...], "why": "" } },   trains that end there on such a road go to another where one is free
//     "changes": [ { "key": "<catalogue key>", "roads": { "<station>": ["<road>", ...] },   on one of these roads, its times kept if it can be
//                    "later": { "<station>": <minutes> },          leaving there later, the next stand so much shorter
//                    "at": "HH:MM", "within": <minutes>, "why": "" } ] }                    or leaving its first station then; a train that had no place gets one so
const clockOf = s => { const m = Math.round(s / 60); return `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`; };
const seconds = text => { const [h, m] = text.split(':').map(Number); return (h * 60 + m) * 60; };

// The same plan with node k on another road, or left there some seconds later: every other time kept, or null where
// the train cannot do it or another is in the way.
export function onRoad(w, runs, day, t, p, k, road, later = 0) {
  const stands = p.stands.map(s => ({ ...s })), at = stands.findIndex(s => s.k === k); if (at < 0) return null;
  stands[at].road = road; stands[at].dep += later; if (at === 0) stands[at].arr += later; const legs = [...p.runs];
  for (let x = at - 1; x < stands.length - 1 && (x <= at || stands[x].dep !== p.stands[x].dep); x++) {
    const a = stands[x], b = stands[x + 1]; if (!a || !b) continue;
    const v = runs.get(t.t, t.cls, t.nodes, a.k, a.road, day.stops(t, a.k), b.k, b.road, day.stops(t, b.k)), run = v && runs.at(v, a.dep, day.shape(t).recover[b.k]);
    if (!run) return null;
    legs[x] = { run, at: a.dep }; const last = x + 1 === stands.length - 1 && !t.exit, arr = a.dep + run.end;
    if (last) b.dep = arr; else if (b.dep - arr < t.nodes[b.k].dwell) { if (!later) return null; b.dep = arr + t.nodes[b.k].dwell; } // the next stand with time in hand takes it up
    b.arr = arr;
  }
  const q = { ...p, stands, runs: legs }; delete q.entries;
  const ways = day.against(t, q); onRoad.ways = [...ways]; return ways.size ? null : q;
}

export function amend({ w, runs, day, trains, edition, say = () => {} }) {
  const by = new Map(trains.map(t => [t.key, t])), done = [], left = [];
  const road = id => w.roadOf.get(id), name = r => w.roads[r].id;
  const text = (t, p) => `${name(p.stands[0].road)} ${clockOf(p.stands[0].dep)} to ${name(p.stands.at(-1).road)} ${clockOf(p.stands.at(-1).arr)}`;
  const note = (list, t, what, why) => { list.push({ key: t.key, what, why }); say(`  ${list === left ? 'LEFT' : 'CHANGED'} ${t.key} ${t.row.name}: ${what}`); };
  for (const c of edition.changes ?? []) {
    const t = by.get(c.key); if (!t) throw new Error(`edition: no train ${c.key}`);
    const old = day.lift(t); let p = null;
    const at = Object.entries(c.roads ?? {}).map(([code, ids]) => { const k = t.nodes.findIndex(x => x.S.code === code); if (k < 0) throw new Error(`edition: ${c.key} does not come to ${code}`); return { code, k, roads: ids.map(id => { if (road(id) === undefined) throw new Error(`edition: no road ${id}`); return road(id); }) }; });
    if (old && at.length === 1 && !c.at) for (const r of at[0].roads) if (day.usable(t, at[0].k).includes(r) && (p = onRoad(w, runs, day, t, old, at[0].k, r))) break;
    for (const [code, m] of Object.entries(c.later ?? {})) { const k = t.nodes.findIndex(x => x.S.code === code), s = old?.stands.find(s => s.k === k); if (s) p = onRoad(w, runs, day, t, p ?? old, k, s.road, m * 60); }
    const swapped = !!p;
    if (!p && !c.later) { // searched for anew, near its old time or at the one given
      for (const a of at) t.nodes[a.k].use = a.roads.filter(r => t.nodes[a.k].roads.includes(r));
      day.anyRoad = at.length > 0; // the list names the road: the last free one too
      const own = day.own(t), want = c.at ? seconds(c.at) : old.stands[0].arr; const was = [t.sentTo, t.most];
      t.sentTo = want + (t.entry ? (t.entry.secs % 60) : 0); t.most = Math.max(t.most, Math.abs(want - own) + 3600);
      for (const narrow of [0, 120, 300, 600, 900, 1800].filter(n => n <= (c.within ?? 5) * 60)) { const q = day.solve(t, { relax: 2, narrow }); if (q.stands) { p = q; p.step = 1; break; } }
      day.anyRoad = false; if (!p) [t.sentTo, t.most] = was;
    }
    if (p) { day.lay(t, p); note(done, t, old ? `${text(t, old)} -> ${text(t, p)}${at.map(a => `, ${name((old.stands.find(s => s.k === a.k) ?? { road: a.roads[0] }).road)} -> ${name((p.stands.find(s => s.k === a.k) ?? { road: a.roads[0] }).road)}`).join('')}${Object.entries(c.later ?? {}).map(([code, m]) => `, leaves ${code} ${m} min later`).join('')}${swapped ? ', other times kept' : ''}` : `new, ${text(t, p)}`, c.why); }
    else {
      // Who is in the way, for whoever keeps the list.
      const keep = [t.sentTo, t.most]; t.sentTo = c.at ? seconds(c.at) : old.stands[0].arr; t.most = Math.max(t.most, Math.abs(t.sentTo - day.own(t)) + 3600);
      const q = day.solve(t, { relax: 2, narrow: (c.within ?? 5) * 60, soft: new Float64Array(trains.length + 1000).fill(1) }); [t.sentTo, t.most] = keep;
      const ways = q.stands ? [...day.against(t, q)].map(i => `${trains.find(x => x.index === i).key} (${day.where(t, q, i)})`) : [];
      if (old) day.lay(t, old); note(left, t, `no place for it so${ways.length ? `; in the way ${ways.join(', ')}` : `: ${q.fail}`}`, c.why);
    }
    for (const a of at) delete t.nodes[a.k].use;
  }
  for (const [code, e] of Object.entries(edition.ends ?? {})) {
    const not = new Set(e.not.map(road)), st = w.codeOf.get(code);
    const ending = trains.filter(t => !t.exit && t.nodes.at(-1).st === st && t.nodes.at(-1).dirIn === e.dir && day.plans.has(t.index) && not.has(day.plans.get(t.index).stands.at(-1).road)).sort((a, b) => day.plans.get(a.index).stands.at(-1).arr - day.plans.get(b.index).stands.at(-1).arr || a.index - b.index);
    for (const t of ending) {
      const k = t.nodes.length - 1, x = t.nodes[k], old = day.lift(t), main = Object.values(w.stations[st].main);
      const free = day.usable(t, k).filter(r => !not.has(r)).sort((a, b) => main.includes(name(a)) - main.includes(name(b)) || w.ownSide(b, x.dirIn) - w.ownSide(a, x.dirIn) || a - b);
      let p = null; for (const r of free) if ((p = onRoad(w, runs, day, t, old, k, r))) break;
      day.lay(t, p ?? old); note(p ? done : left, t, p ? `ends on ${name(p.stands.at(-1).road)}, not ${name(old.stands.at(-1).road)}, at ${clockOf(p.stands.at(-1).arr)}` : `ends on ${name(old.stands.at(-1).road)} at ${clockOf(old.stands.at(-1).arr)}: no other road free`, e.why);
    }
  }
  return { done, left };
}

// Starts at a station without a depot whose road another train may want before the rake has it. The rake is there only
// two minutes before it leaves, while the next train on that road comes early by the time in hand booked before its call.
export function startsAtRisk(w, day, trains, least = 360) {
  const on = new Map(), out = [];
  for (const t of trains) { const p = day.plans.get(t.index); if (!p) continue; const sh = day.shape(t); for (const s of p.stands) { if (!on.has(s.road)) on.set(s.road, []); on.get(s.road).push({ t, arr: s.arr, dep: s.dep, start: s.k === 0 && !t.entry, hand: sh.recover[s.k] ?? 0, lead: t.nodes[s.k].S.lead[String(t.nodes[s.k].dirOut)] ?? 0 }); } }
  for (const [r, l] of on) { l.sort((a, b) => a.arr - b.arr || a.t.index - b.t.index); l.forEach((s, i) => { const q = l[i + 1]; if (s.start && !s.lead && q && !q.start && q.arr - q.hand - s.dep < least) out.push({ key: s.t.key, road: w.roads[r].id, at: s.dep, next: q.t.key, room: q.arr - q.hand - s.dep }); }); }
  return out.sort((a, b) => a.room - b.room);
}

// For each such start: the train itself, or the one that comes next, on another road, all times kept, where that takes the risk away and
// brings no other.
export function safer(w, runs, day, trains, say = () => {}) {
  const by = new Map(trains.map(t => [t.key, t])), risk = () => startsAtRisk(w, day, trains), sum = l => l.reduce((s, x) => s + 360 - x.room, 0); let done = 0;
  for (const s of risk()) for (const key of [s.key, s.next]) {
    const t = by.get(key), p = day.plans.get(t.index), before = sum(risk()), at = p.stands.find(x => w.roads[x.road].id === s.road); if (!at || (at.k === 0 && t.prev) || (at.k === t.nodes.length - 1 && t.next) || !risk().some(x => x.key === s.key)) continue;
    day.lift(t); let q = null;
    for (const r of day.usable(t, at.k).filter(r => r !== at.road).sort((a, b) => day.across(t, at.k, a) - day.across(t, at.k, b) || a - b)) { q = onRoad(w, runs, day, t, p, at.k, r); if (!q) continue; day.lay(t, q); if (sum(risk()) < before) break; day.lift(t); q = null; }
    if (q) { done++; say(`  start at less risk: ${key} on ${w.roads[q.stands.find(x => x.k === at.k).road].id}, not ${s.road}`); } else day.lay(t, p);
  }
  return done;
}
