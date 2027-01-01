// The planned day as the game's service pack (sim/service_pack.gd).
import { BOOK, CAP, CATEGORY, PRIORITY } from './settings.mjs';
import { clock } from './trains.mjs';

const tenth = s => Math.round(s / 6) / 10;

export function packOf(w, plans, passes) {
  const held = new Map(), idOf = new Map(plans.map(x => [x.tr, x.id]));
  for (const o of passes) if (plans[o.by].tr.rank > plans[o.held].tr.rank) { const key = o.held + '|' + o.k; if (!held.has(key)) held.set(key, []); held.get(key).push(plans[o.by].id); }
  return { format: 'train-game-services', version: 1, name: 'Kerala Whole Map', layout: 'kerala_coast', layout_signature: w.signature, dispatcher: 'predictive', boundary_network: true, world_start: '00:00', day: 1,
    provenance: { kind: 'authored representative operating day', notice: `Not a published Indian Railways timetable. An operating day of ${plans.length} services planned together over every line of the map from public train names, routes and approximate times; portal times are the times trains come onto or leave the map.` },
    services: plans.map(({ tr, p, id }, i) => ({ ...serviceOf(w, tr, p, id, k => held.get(i + '|' + k)), ...(tr.next && idOf.has(tr.next) ? { forms: idOf.get(tr.next) } : {}) })) };
}

// Trains that run as another kind of the same length and performance, in other colours: { "<catalogue key>": "<kind>" }. Only the name of the
// kind in the pack changes; they are planned as what they were, so no time does. That the two kinds run alike is the game's to say, not known here.
export function repaint(trains, kinds) {
  for (const [key, kind] of Object.entries(kinds)) { const t = trains.find(t => t.key === key); if (!t) throw new Error(`edition: no train ${key} to be a ${kind}`); t.shownAs = kind; }
}

// What the loader, the browser and the announcements refuse (sim/service_pack.gd; the names have the
// form "Origin–Destination Kind").
export function faults(pack, w) {
  const out = [], seen = new Set();
  for (const s of pack.services) {
    const say = why => out.push(`${s.id}: ${why}`);
    if (!/^[A-Za-z0-9_-]{1,24}$/.test(s.id)) say('its id is not 1 to 24 letters and figures'); if (seen.has(s.id)) say('its id is there twice'); seen.add(s.id);
    if (!s.name.startsWith(`${s.journey.origin}–${s.journey.destination} `) || s.name.length > 100) say(`its name "${s.name}" is not "Origin–Destination Kind" in 100 letters`);
    if (s.stops.length < 2 || s.stops.length > BOOK.mostStops) say(`${s.stops.length} stops; a service holds 2 to ${BOOK.mostStops}`);
    // Every booked stop needs a platform, one for another train too: the game's timetable refuses it else.
    for (const x of s.stops) { if (x.boundary) continue; const r = w.roads[w.roadOf.get(x.block)]; if (!r?.face) say(`it stands at ${x.name} on ${x.block}, which has no platform`); }
    s.stops.forEach((x, i) => { if (i && !(x.minutes_from_origin > s.stops[i - 1].minutes_from_origin + s.stops[i - 1].dwell_minutes)) say(`it is at ${x.name} before it has left ${s.stops[i - 1].name}`); });
  }
  return out;
}

function serviceOf(w, tr, p, id, passers) {
  const { t, nodes: N, row } = tr, start = p.stands[0].arr - (tr.entry?.secs ?? 0), first = tr.entry ? start : p.stands[0].dep, stops = [];
  const at = s => tenth(s - first);
  const portal = (leg, s, word, boundary) => ({ name: `${word} ${w.stations[leg.station].shown}`, block: leg.road, direction: leg.dir, position_m: leg.marker, minutes_from_origin: at(s), dwell_minutes: 0, boundary });
  if (tr.entry) stops.push(portal(tr.entry, start, 'Enters railway beyond', 'entry'));
  p.stands.forEach((s, x) => {
    const n = N[s.k], origin = x === 0 && !tr.entry, end = x === p.stands.length - 1 && !tr.exit;
    if (!n.call && s.dep - s.arr < 30) return; // runs through between the portal and the first call
    const wait = origin || end ? 0 : s.dep - s.arr - n.dwell, stop = { name: n.S.shown, block: w.roads[s.road].id, direction: n.dirIn, position_m: w.marker(s.road, n.dirIn, t.length), minutes_from_origin: origin ? 0 : at(s.arr), dwell_minutes: origin || end ? 0 : tenth(s.dep - s.arr) };
    if (wait >= 60 && x > 0 && x < p.stands.length - 1) stop.booked_wait_minutes = tenth(wait);
    if (!n.call) stop.technical = true;
    if (n.reverse) stop.reverse = true;
    const by = passers(s.k); if (by && wait >= 60) stop.passers = [...new Set(by)].sort();
    // Where only some of the station's roads lead on, the dispatcher keeps to them.
    const lead = leading(w, tr, s.k); if (lead) stop.platforms = lead;
    stops.push(stop);
  });
  if (tr.exit) stops.push(portal(tr.exit, p.stands.at(-1).dep + tr.exit.secs, 'Continues beyond', 'exit'));
  return { id, name: `${row.from}–${row.to} ${row.name}`.slice(0, 100), day: 1, departure: clock(first), stock: tr.shownAs ?? t.stock, rake: t.rake, priority: row.empty ? PRIORITY.empty : PRIORITY[tr.cls], speed_limit_kmh: Math.min(CAP[tr.cls], Math.round(t.max_speed * 3.6)), scheduled_entry: true,
    journey: { origin: String(row.from), destination: String(row.to), category: CATEGORY[tr.cls], representative: true }, stops };
}

// The platform numbers that lead both back and on, when others of the station do not.
function leading(w, tr, k) {
  const n = tr.nodes[k]; if (n.lead !== undefined) return n.lead;
  const N = tr.nodes, hop = (r, d, to) => (w.roads[r].out[d > 0 ? 1 : 0] ?? []).some(l => w.roads[l.to].at === to), all = n.S.roadIds.filter(r => w.roads[r].face && w.allows(r, n.dirIn));
  const from = k > 0 ? N[k - 1].S.roadIds : null;
  const ok = all.filter(r => (k === N.length - 1 || w.roads[r].out[n.dirOut > 0 ? 1 : 0]?.some(l => w.roads[l.to].at === N[k + 1].st || w.roads[l.to].at === n.st)) && (!from || from.some(q => (w.roads[q].out[N[k - 1].dirOut > 0 ? 1 : 0] ?? []).some(l => l.to === r && l.dir === n.dirIn))));
  const junction = w.graph[n.st].length > 2;
  return n.lead = junction && ok.length && ok.length < all.length ? ok.map(r => w.roads[r].numbers[0] ?? w.roads[r].road).sort((a, b) => a - b) : null;
}
