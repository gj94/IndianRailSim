// Where a planned day has room (docs/whole-map/planner.md): for each stretch of line the trains on it, how much of the day its fullest
// piece is in use, and how many more trains could be laid down there now, by the hour, all others untouched and within every limit.
//   node room.mjs --model=<model.json> --catalogue=<catalogue.json> --plan=<plan.json> [--ways=NCJ-TEN-VPT-MDU,...] [--every=30] [--stock=lhb]
import fs from 'node:fs';
import { Railway } from './railway.mjs'; import { Physics } from './physics.mjs'; import { Runs } from './runs.mjs';
import { trainOf } from './trains.mjs'; import { Day } from './planner.mjs'; import { BOOK } from './settings.mjs'; import { revive } from './kept.mjs'; import { crowd, share } from './crowd.mjs';

const arg = Object.fromEntries(process.argv.slice(2).map(a => { const m = a.match(/^--([^=]+)=?(.*)$/); return [m[1], m[2] || true]; }));
const w = new Railway(arg.model), runs = new Runs(w, new Physics(w), BOOK), day = new Day(w, runs), rows = JSON.parse(fs.readFileSync(arg.catalogue, 'utf8')).services, old = JSON.parse(fs.readFileSync(arg.plan, 'utf8')).trains;
const trains = rows.map((r, i) => trainOf(w, r, i)).filter(t => !t.error);
for (const t of trains) if (old[t.key]) { const p = revive(w, runs, day, t, old[t.key]); if (p) day.lay(t, p); }
// Without a list: from each major station to the next ones along every line.
const major = s => s.kind === 'major', ways = arg.ways ? String(arg.ways).split(',').map(x => x.split('-')) : [];
if (!ways.length) for (const s of w.stations.filter(major)) for (const [to] of w.graph[s.index]) { const path = [s.index, to]; while (!major(w.stations[path.at(-1)])) { const next = w.graph[path.at(-1)].map(([m]) => m).find(m => !path.includes(m)); if (next === undefined) break; path.push(next); } if (major(w.stations[path.at(-1)]) && s.index < path.at(-1)) ways.push([s.code, w.stations[path.at(-1)].code]); }
const every = +(arg.every ?? 30), before = crowd(day, trains), all = [...trains];
console.log(`${day.count} trains, most at once ${before.most}\nway | trains a day there, back | fullest piece, share of the day | more that fit there, back | by hours 0-4, 4-8, 8-12, 12-16, 16-20, 20-24`);
let index = rows.length;
for (const way of ways) {
  const list = [], legs = [], hours = new Array(6).fill(0), more = [0, 0], made = [];
  let full = [0, ''];
  // Both ways in turn, so that neither takes the other's room.
  for (let m = 0; m < 1440; m += every) for (const side of (m / every) % 2 ? [1, 0] : [0, 1]) { const route = side ? [...way].reverse() : way;
    const t = trainOf(w, { key: `room${index}`, name: 'Express', class: arg.class ?? 'mail', stock: arg.stock ?? 'lhb', evidence: 'pattern', days: 1, from: '', to: '', route, calls: route.filter(c => c[0] !== '@' && major(w.stations[w.codeOf.get(c)])), times: { [route.find(c => c[0] !== '@')]: `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}` }, move: every / 2, must: 'spare' }, index++);
    if (t.error) { if (!list.length) list.push(t.error); continue; }
    if (!m) for (let k = 0; k + 1 < t.nodes.length; k++) {
      const a = t.nodes[k].st, b = t.nodes[k + 1].st, there = day.leg.get(day.key(a, b)) ?? [], back = day.leg.get(day.key(b, a)) ?? [], one = day.onlySingle(a, b), used = share(day, a, b);
      if (!side) legs.push([there.length, back.length]);
      if (used > full[0]) full = [used, `${w.stations[a].code}-${w.stations[b].code}${one ? ' (single)' : ''}`];
    }
    const p = day.solve(t, { narrow: every * 30 }); if (!p.stands) continue;
    day.lay(t, p); all.push(t); if (crowd(day, all).most > Math.max(BOOK.atOnce, before.most) || t.nodes.slice(1).some((x, k) => day.onlySingle(t.nodes[k].st, x.st) && share(day, t.nodes[k].st, x.st) > BOOK.bear)) { day.lift(t); all.pop(); continue; }
    made.push(t); more[side]++; hours[Math.floor(m / 240)]++;
  }
  const on = legs.sort((a, b) => a[0] + a[1] - b[0] - b[1])[legs.length >> 1] ?? [0, 0]; // where half its pieces have more, half fewer
  for (const t of made) { day.lift(t); all.splice(all.indexOf(t), 1); }
  console.log(`${way.join('-')} | ${on.join(', ')} | ${full[1]} ${(100 * full[0]).toFixed(0)} % | ${more.join(', ')} | ${hours.join(' ')}${list.length ? ' ' + list[0] : ''}`);
}
