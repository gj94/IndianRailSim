// The overtakes and crossings of a day run so far, as JSON (for carried_out.py):
//   node run_events.mjs <run folder> <model.json>
// An overtake is read from the times at stations: a train that comes in after another the same way and
// is out before it. (The service browser's detector compares places along the line and misses some
// at stations whose loop is measured otherwise than the main road.) Crossings are the detector's.
import { createReadStream } from 'node:fs'; import { existsSync } from 'node:fs'; import { readFile } from 'node:fs/promises'; import { createInterface } from 'node:readline'; import { join } from 'node:path';
import { TrafficEncounters } from '../../lib/traffic-encounters.mjs';
const [run, model] = process.argv.slice(2), stations = [...JSON.parse(await readFile(model)).stations].sort((a, b) => a.s - b.s), detector = new TrafficEncounters(); let clock = 0;
const nearest = s => { let a = 0, b = stations.length - 1; while (a < b) { const m = (a + b) >> 1; if (stations[m].s < s) a = m + 1; else b = m; } const x = stations[a], y = stations[a - 1]; return y && s - y.s < x.s - s ? y : x; };
const visits = new Map(), now = new Map(); // code -> visits; train -> its visit
if (!existsSync(join(run, 'traffic.jsonl'))) { // a run of tools/whole_map/day_run.gd: when each train was at each station is in its audit
  const A = JSON.parse(await readFile(join(run, 'audit.json'))), all = new Map(), events = [], code = road => road.replace(/_P[^_]*$/, '');
  for (const [id, rows] of Object.entries(A.passages)) rows.forEach(([road, from, to], i) => { const c = code(road); if (!all.has(c)) all.set(c, []); all.get(c).push({ id, from, to, back: i ? code(rows[i - 1][0]) : '-', on: i < rows.length - 1 ? code(rows[i + 1][0]) : '-' }); });
  // The same way: from the same station or on to the same one (places along two lines cannot be compared where they join).
  const same = (p, h) => (p.back !== '-' && p.back === h.back) || (p.on !== '-' && p.on === h.on), against = (p, h) => (p.back !== '-' && p.back === h.on) || (p.on !== '-' && p.on === h.back);
  for (const [c, list] of all) for (const h of list) for (const p of list) if (p.id !== h.id) {
    if (same(p, h) && p.from > h.from && p.to < h.to && h.to - h.from > 90) events.push({ kind: 'overtake', time: p.to, at: c, near: c, a: p.id, b: h.id, by: p.id });
    else if (against(p, h) && p.id < h.id && p.from < h.to && h.from < p.to) events.push({ kind: 'crossing', time: Math.max(p.from, h.from), at: c, near: c, a: p.id, b: h.id, by: null });
  }
  console.log(JSON.stringify({ clock: A.audit.clock, events })); process.exit(0);
}
for await (const line of createInterface({ input: createReadStream(join(run, 'traffic.jsonl')), crlfDelay: Infinity })) {
  let row; try { row = JSON.parse(line); } catch { break; }
  detector.sample(row); clock = row[0];
  for (const [id, s, , , dir] of row[1]) {
    const n = nearest(s); if (Math.abs(n.s - s) > 900) { now.delete(id); continue; }
    let v = now.get(id);
    if (!v || v.at !== n.code) { v = { id, at: n.code, from: clock, to: clock, dir }; now.set(id, v); if (!visits.has(n.code)) visits.set(n.code, []); visits.get(n.code).push(v); }
    v.to = clock;
  }
}
const at = s => { const n = nearest(s); return Math.abs(n.s - s) < 900 ? n.code : ''; };
const events = detector.events.filter(e => e.kind === 'crossing').map(e => ({ kind: 'crossing', time: e.time, at: at(e.chainage_m), near: nearest(e.chainage_m).code, a: e.a, b: e.b, by: null }));
for (const [code, list] of visits) for (const h of list) if (h.to - h.from > 90 && h.to < clock) for (const p of list) if (p !== h && p.id !== h.id && p.from > h.from && p.to < h.to && p.dir === h.dir) events.push({ kind: 'overtake', time: p.to, at: code, near: code, a: p.id, b: h.id, by: p.id });
console.log(JSON.stringify({ clock, events }));
