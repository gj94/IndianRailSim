// The catalogue's rows as trains on the railway: every station on the way with the direction in
// and out, where it calls and how long, and what each time given for it means.
import { LIGHT, BOOK, CAP, CAP_OF, RANK } from './settings.mjs';

export const clock = s => { const m = Math.round(s / 60); return `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`; };
const parse = text => { const [h, m] = String(text).split(':').map(Number); return (h * 60 + m) * 60; };

// Whether a yard for this kind of stock takes the train, as sim/yard_turn.gd `suits`: "any", "hauled", "units" (all that change ends by
// themselves), of these "emu" (the suburban ones) or "sets" (the others); several joined by "+".
export const holds = (kind, t) => {
  const of = !t.change_ends ? 'hauled' : t.stock.split('_')[0] === 'emu' ? 'emu' : 'sets', kinds = kind.split('+');
  return kind === 'any' || kinds.includes(of) || (kind === 'units' && of !== 'hauled');
};
// The roads where a rake would start or end its journey without a way out of or into the yard, or on the other running
// line's side; where no road has both a way and the right side, the way counts.
function unsuited(w, S, t, kind, way, roads) {
  const side = roads.filter(r => S.ends[way].includes(w.roads[r].id));
  const reach = roads.filter(r => (S.yard[kind][way][w.roads[r].id] ?? []).some(u => u.room >= t.length - .01 && holds(u.stock, t)));
  const both = side.filter(r => reach.includes(r)), good = both.length ? both : reach.length ? reach : side;
  return roads.filter(r => !good.includes(r));
}

export function trainOf(w, row, index) {
  const fail = why => ({ row, key: row.key, cls: row.class, index, error: why });
  const cls = row.class; if (!(cls in RANK)) return fail(`class ${cls}`);
  let [stock, rake] = Array.isArray(row.stock) ? row.stock : typeof row.stock === 'object' ? [row.stock.stock, row.stock.rake] : String(row.stock).split(/[\/|]/);
  let t = null;
  for (const r of [rake, cls === 'local' ? 'passenger' : 'express', 'fixed', 'express']) if (r && !t) t = w.fleet.get(`${stock}|${r}|${Math.min(CAP[cls], CAP_OF[stock] ?? Infinity)}`);
  if (!t) return fail(`no such train ${row.stock}`);
  const wps = [];
  for (const raw of row.route) {
    const portal = raw.startsWith('@'), code = raw.replace(/^~/, '').replace(/!$/, '');
    if (portal && !w.portals[raw]) return fail(`no portal ${raw}`);
    const st = w.codeOf.get(portal ? w.portals[raw].station : code);
    if (st === undefined) return fail(`no station ${code}`);
    wps.push({ st, call: !portal && !raw.startsWith('~'), pass: raw.startsWith('~'), reverse: raw.endsWith('!'), portal: portal ? raw : null });
  }
  const entry = wps[0].portal, exit = wps.at(-1).portal;
  const seq = [{ st: wps[0].st, wp: wps[0] }];
  for (let k = 1; k < wps.length; k++) {
    if (wps[k].st === wps[k - 1].st) { if (wps[k - 1].portal) { const p = wps[k - 1].portal; seq[seq.length - 1].wp = { ...wps[k], portal: p }; } else if (wps[k].portal) seq[seq.length - 1].wp = { ...wps[k - 1], portal: wps[k].portal }; continue; }
    const path = w.shortest(wps[k - 1].st, wps[k].st);
    if (!path.length) return fail(`no way from ${w.stations[wps[k - 1].st].code} to ${w.stations[wps[k].st].code}`);
    path.slice(1).forEach((st, x) => seq.push({ st, wp: x === path.length - 2 ? wps[k] : null }));
  }
  // `past` of a row: stretches (as "CGL-SKL") it runs on the track beside the pair that has no way to the halts between, where the map has one.
  for (const x of row.past ?? []) {
    const [p, q] = x.split('-').map(c => seq.findIndex(o => o.st === w.codeOf.get(c))), i = Math.min(p, q), j = Math.max(p, q);
    if (i < 0 || j - i < 2) continue;
    if (seq.slice(i + 1, j).some(o => o.wp || (Array.isArray(row.calls) && row.calls.includes(w.stations[o.st].code)))) return fail(`calls between ${x}`);
    if (!w.stations[seq[i].st].roadIds.some(r => w.roads[r].out.some(out => (out ?? []).some(l => w.roads[l.to].at === seq[j].st)))) return fail(`no track past the halts of ${x}`);
    seq.splice(i + 1, j - i - 1);
  }
  if (seq.length < 2) return fail('a single station');
  const all = row.calls === 'all', wanted = new Set(Array.isArray(row.calls) ? row.calls : []), notes = [];
  const nodes = [];
  for (let k = 0; k < seq.length; k++) {
    const { st, wp } = seq[k], S = w.stations[st];
    let dirIn = 0, dirOut = 0;
    if (k > 0) { const l = w.linkBetween(seq[k - 1].st, st); dirIn = l ? l.to_dir : (S.s > w.stations[seq[k - 1].st].s ? 1 : -1); }
    if (k < seq.length - 1) { const l = w.linkBetween(st, seq[k + 1].st); dirOut = l ? l.from_dir : (w.stations[seq[k + 1].st].s > S.s ? 1 : -1); }
    if (k === 0) dirIn = dirOut; if (k === seq.length - 1) dirOut = dirIn;
    const reverse = dirIn !== dirOut;
    if (reverse && !(wp && wp.call)) return fail(`would change ends at ${S.code}`);
    if (wp && wp.reverse && !reverse) return fail(`cannot change ends at ${S.code}`);
    const first = k === 0 && !entry, last = k === seq.length - 1 && !exit;
    const forced = first || last || (wp && wp.call);
    // From a portal, and to one, a train runs only on the roads that track joins with it (`reach`; a model without it says nothing).
    const door = (k === 0 && entry && w.portals[entry].roads[String(dirIn)]?.reach) || (k === seq.length - 1 && exit && w.portals[exit].roads[String(dirOut)]?.reach), joined = r => !door || door.includes(w.roads[r].id);
    const roads = S.roadIds.filter(r => { const R = w.roads[r]; return R.face && !R.storage && R.room >= t.length - .01 && w.allows(r, dirIn) && w.allows(r, dirOut); }).filter(joined);
    // `platforms` in a row: the only roads its rake may start from, or end on, at that station (what its yard or its next train needs).
    const named = (first || last) && row.platforms?.[S.code]?.[first ? 0 : 1];
    if (named) { const keep = roads.filter(r => named.includes(w.roads[r].id.slice(S.code.length + 1))); if (!keep.length) return fail(`none of the platforms ${named} at ${S.code}`); roads.splice(0, roads.length, ...keep); }
    // A journey starts and ends on a road that suits its rake's way out of or into the depot; on another only when none of those leads on.
    const second = new Set([...(first ? unsuited(w, S, t, 'start', dirOut, roads) : []), ...(last ? unsuited(w, S, t, 'end', dirIn, roads) : [])]);
    // A stand for another train needs a platform too: the game takes no booked stop on a road without one (sim/timetable.gd).
    const holdRoads = S.roadIds.filter(r => { const R = w.roads[r]; return R.face && !R.storage && R.room >= t.length - .01 && w.allows(r, dirIn) && w.allows(r, dirOut); }).filter(joined);
    let call = forced || (!(wp && wp.pass) && S.open && (all || wanted.has(S.code)));
    if (call && !roads.length) { if (forced) return fail(`no platform for the train at ${S.code}`); notes.push(`cannot call at ${S.code}`); call = false; }
    // A train too long for the platform of its own side does not cut across the other side's traffic to call at a small station.
    if (call && !forced && S.kind !== 'major') {
      if (S.roadIds.some(r => w.roads[r].face && w.ownSide(r, dirOut)) && !roads.some(r => w.ownSide(r, dirOut))) { notes.push(`too long to call at ${S.code}`); call = false; }
    }
    let dwell = 0;
    if (call) {
      dwell = BOOK.dwellOf[row.stock] ?? (t.change_ends && t.length < BOOK.shortTrain ? BOOK.dwell : BOOK.locoDwell); // a long train takes longer to empty and fill
      if (S.kind === 'major' || cls === 'vb') dwell = BOOK.majorDwell;
      if (S.kind === 'major' && S.faces >= BOOK.bigFaces && (cls === 'sf' || cls === 'mail')) dwell = BOOK.bigDwell;
      if (reverse) dwell = Math.max(dwell, t.turn_minutes * 60 + BOOK.turnSpare);
    }
    nodes.push({ second, st, S, dirIn, dirOut, call, dwell, reverse, roads: call ? roads : holdRoads, wp, door });
  }
  nodes[0].dwell = 0; nodes.at(-1).dwell = 0;
  // Halts left out of a very long stopping train: the timetable has a limit.
  const most = BOOK.mostStops - BOOK.spareStops - (entry ? 1 : 0) - (exit ? 1 : 0), called = nodes.filter(n => n.call);
  if (called.length > most) {
    const spare = called.filter(n => n.S.kind === 'halt' && !n.wp), drop = called.length - most;
    if (spare.length < drop) return fail(`${called.length} calls`);
    for (let k = 0; k < drop; k++) { const n = spare[Math.floor((k + .5) * spare.length / drop)]; n.call = false; n.dwell = 0; }
    notes.push(`passes ${drop} halts (the timetable's limit)`);
  }
  // Times, unwrapped along the way.
  const times = row.times ?? {}, anchors = [];
  let before = -Infinity;
  const take = (name, k) => { if (times[name] === undefined) return; let s = parse(times[name]); while (s < before - 3 * 3600) s += 86400; if (s < before) return; before = s; anchors.push({ k, s, name }); };
  const portalTime = p => times[p] !== undefined ? p : Object.keys(times).find(x => x.startsWith('@') && w.portals[x]?.station === w.portals[p].station);
  if (entry) { const n = portalTime(entry); if (n) take(n, -1); }
  nodes.forEach((n, k) => take(n.S.code, k));
  if (exit) { const n = portalTime(exit); if (n) take(n, nodes.length); }
  if (!anchors.length) return fail('no times');
  const seats = row.evidence === 'invented' && (BOOK.seatsOnly.includes(row.stock) || BOOK.seatsNames.some(n => row.name.includes(n))) ? BOOK.seatsMove : Infinity;
  const tr = { row, key: row.key, index, cls, rank: RANK[cls], light: LIGHT.includes(row.stock), t, nodes, notes, anchors, move: Math.min(seats, Math.max(row.move ?? 20, BOOK.freeMove[row.evidence] ?? 0)) * 60, must: row.must ?? 'want', most: Math.min(seats, row.farthest ?? BOOK.farthest[row.evidence] ?? BOOK.farthest.published) * 60 };
  if (entry) tr.entry = portalLeg(w, entry, t, nodes[0].dirIn, true);
  if (exit) tr.exit = portalLeg(w, exit, t, nodes.at(-1).dirOut, false);
  if ((entry && !tr.entry) || (exit && !tr.exit)) return fail('the portal has no road that way');
  return tr;
}

function portalLeg(w, token, t, dir, into) {
  const p = w.portals[token], R = p.roads[String(dir)];
  if (!R) return null;
  const S = w.stations[w.codeOf.get(p.station)], marker = R.middle + dir * t.length * .5, s = R.from + (R.to - R.from) * marker / R.length;
  return { token, road: R.road, dir, marker, station: S.index, secs: Math.ceil(Math.abs(S.s - s) / BOOK.portalMps / 6) * 6, single: S.beyond[String(-p.out)] === 1, into };
}
