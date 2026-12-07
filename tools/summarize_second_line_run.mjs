// How the dispatcher handled the Kottayam line and its two junctions in one
// completed full-day run (prepare_timetable_variant.gd output).
// Usage: node tools/summarize_second_line_run.mjs <run folder>
import {readFile} from 'node:fs/promises';
const folder = process.argv[2];
if (!folder) { console.error('Usage: summarize_second_line_run.mjs <run folder>'); process.exit(1); }
const report = JSON.parse(await readFile(folder + '/audit.json', 'utf8'));
const LINE = ['TRTR','KFE','MNTT','KPTM','PVRD','VARD','KDTY','KRPP','ETM','KFQ','KTYM','CGV','CGY','TRVL','CNGR','CYN','MVLK'];
const code = stop => String(stop.block ?? '').split('_P')[0];
const services = Object.entries(report.services);
const via = services.filter(([, s]) => s.booked_stops.some(stop => LINE.includes(code(stop))));
const stats = values => {
  const v = [...values].sort((a, b) => a - b);
  if (!v.length) return {count: 0};
  const at = q => v[Math.min(v.length - 1, Math.floor(v.length * q))];
  return {count: v.length, median: Math.round(at(.5)), p90: Math.round(at(.9)), max: Math.round(v.at(-1))};
};
const late = ([, s]) => {
  const n = s.booked_stops.length - 1;
  const booked = s.departure + s.booked_stops[n].minutes_from_origin * 60;
  return (s.actual_arrivals[n] - booked) / 60;
};
// Entrance signals of the junctions: the homes from the Kottayam line, and
// starters whose wait was for a route onto it.
const onto = /ERS_TRTR_|MVLK_KYJ_|_KLEAD|_KSTEM|_KTURN/;
const homes = report.signal_waits.filter(w => /^(ERS_TRTR_U\d+.*-H|MVLK_KYJ_D\d+.*-H)$/.test(w.signal_id));
const starters = report.signal_waits.concat(report.station_waits).filter(w => ['ERS', 'KYJ'].includes(w.station) && !/-H$/.test(w.signal_id) && Object.keys(w.reasons).some(r => onto.test(r)));
const reasons = {};
for (const w of homes.concat(starters)) for (const [text, seconds] of Object.entries(w.reasons)) {
  const kind = text.replace(/[A-Z0-9]+_[A-Z0-9_]+(-[A-Z0-9]+)?/g, '…').replace(/\(.*?\)/g, '').replace(/·.*$/, '').trim();
  reasons[kind] = (reasons[kind] ?? 0) + seconds;
}
const history = report.history.filter(h => LINE.includes(h.station));
console.log(JSON.stringify({
  run_ok: report.audit.ok, safety_events: report.audit.events.length, finished: `${report.audit.finished}/${report.audit.total}`, peak_active: report.audit.peak_active,
  via_kottayam: {services: via.length, completed: via.filter(([, s]) => s.stabled).length,
    arrival_minutes_late: stats(via.map(late)), longest_wait_minutes: stats(via.map(([, s]) => s.max_wait_seconds / 60))},
  other_services: {services: services.length - via.length, arrival_minutes_late: stats(services.filter(x => !via.includes(x)).map(late))},
  junctions: {
    waits_at_home_signals_from_the_line_seconds: stats(homes.map(w => w.seconds)),
    waits_for_a_route_onto_the_line_seconds: stats(starters.map(w => w.seconds)),
    seconds_by_reason: Object.fromEntries(Object.entries(reasons).sort((a, b) => b[1] - a[1]).slice(0, 8))},
  dispatcher_decisions_at_line_stations: history.length,
  by_station: Object.fromEntries(Object.entries(history.reduce((m, h) => (m[h.station] = (m[h.station] ?? 0) + 1, m), {})).sort((a, b) => b[1] - a[1])),
}, null, 1));
