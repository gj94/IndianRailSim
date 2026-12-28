// The planner's table of platform stays from a measuring run (tools/measure_platform_stays.gd):
//   node stays.mjs <run folder>/stays.json <layout signature>   writes stays.json beside this file
// Four of five rakes are off their platform by the time kept; the longest ones waited for another train.
import fs from 'node:fs';
const [run, signature] = process.argv.slice(2), rows = {};
for (const o of Object.values(JSON.parse(fs.readFileSync(run, 'utf8')))) if (o.off) (rows[`${o.at} ${o.dir > 0 ? 'D' : 'U'} ${o.kind}`] ??= []).push(o.off - o.from);
const seconds = {}, seen = {};
for (const k of Object.keys(rows).sort()) { const v = rows[k].sort((a, b) => a - b); seconds[k] = Math.ceil(v[Math.ceil(v.length * .8) - 1] / 30) * 30; seen[k] = v.length; }
fs.writeFileSync(new URL('./stays.json', import.meta.url), JSON.stringify({ measured_on: signature, seconds, seen }, null, 1) + '\n');
for (const k in seconds) console.log(`${k}: ${(seconds[k] / 60).toFixed(1)} min (${seen[k]}: ${(rows[k][0] / 60).toFixed(1)} to ${(rows[k].at(-1) / 60).toFixed(1)})`);
