// How many trains each train overtakes and how many overtake it: as planned, and as the game counts them in a recorded
// day (tools/lib/traffic-encounters.mjs, the table the player sees). Both mean the same: one whole train gets past another.
//   node counts.mjs <report.json of plan.mjs> [<day folder with traffic.jsonl and audit.json>] [--all]
import fs from 'node:fs'; import { createInterface } from 'node:readline';
import { TrafficEncounters, inService } from '../../lib/traffic-encounters.mjs';

const [file, folder] = process.argv.slice(2).filter(a => !a.startsWith('--')), plan = JSON.parse(fs.readFileSync(file, 'utf8')).figures.per_train;
let game = null;
if (folder) {
  const seen = new TrafficEncounters(), audit = JSON.parse(fs.readFileSync(`${folder}/audit.json`, 'utf8')); game = {};
  for await (const line of createInterface({ input: fs.createReadStream(`${folder}/traffic.jsonl`), crlfDelay: Infinity })) if (line) seen.sample(JSON.parse(line));
  for (const e of inService(seen.events, audit.services)) if (e.kind === 'overtake') { const held = e.a === e.overtaker ? e.b : e.a; (game[e.overtaker] ??= [0, 0])[0]++; (game[held] ??= [0, 0])[1]++; }
}
const sum = t => Object.values(t).reduce((s, v) => s + v[0], 0);
console.log(`overtakes: planned ${sum(plan)}${game ? `, by the game's count ${sum(game)}` : ''}`);
for (const i of [0, 1]) {
  const ids = [...new Set([...Object.keys(plan), ...Object.keys(game ?? {})])].map(id => [id, plan[id]?.[i] ?? 0, game?.[id]?.[i] ?? 0]).filter(r => r[1] || r[2]).sort((a, b) => Math.max(b[1], b[2]) - Math.max(a[1], a[2]) || (a[0] < b[0] ? -1 : 1));
  console.log(`${i ? 'overtaken' : 'overtakes'} (train ${game ? 'planned/game' : 'planned'}): ${(process.argv.includes('--all') ? ids : ids.slice(0, 20)).map(r => `${r[0]} ${r[1]}${game ? '/' + r[2] : ''}`).join(', ')}`);
}
