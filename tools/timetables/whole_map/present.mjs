// The present day's services as catalogue rows (for speed trials before the catalogue was there,
// and for the comparison): node present.mjs <pack.json> <catalogue.json>
import fs from 'node:fs';
const p = JSON.parse(fs.readFileSync(process.argv[2])), hhmm = m => `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(Math.floor(m) % 60).padStart(2, '0')}`;
const cls = { 30: 'local', 55: 'mail', 75: 'sf', 95: 'vb' };
fs.writeFileSync(process.argv[3], JSON.stringify({ services: p.services.map(s => {
  const [h, m] = s.departure.split(':').map(Number), at = h * 60 + m, route = [], calls = [], times = {};
  for (const x of s.stops) {
    if (x.technical) continue;
    const code = x.boundary ? '@' + x.block.split('_PORTAL')[0] : x.block.split('_P')[0];
    route.push(code + (x.reverse ? '!' : '')); if (!x.boundary) calls.push(code);
    times[code] ??= hhmm(at + x.minutes_from_origin);
  }
  return { key: s.id, pair: null, name: s.name, real: null, class: cls[s.priority], stock: s.stock + '/' + s.rake, from: s.journey.origin, to: s.journey.destination, route, calls, times, move: 20, must: 'want', evidence: 'pattern' };
}) }));
