// Markdown comparison of two tools/benchmark_map_growth.gd reports.
// Usage: node tools/summarize-map-growth.mjs <before.json> <after.json>
import {readFile} from 'node:fs/promises';
const [beforePath, afterPath] = process.argv.slice(2);
if (!beforePath || !afterPath) { console.error('Usage: summarize-map-growth.mjs <before.json> <after.json>'); process.exit(1); }
const a = JSON.parse(await readFile(beforePath, 'utf8')), b = JSON.parse(await readFile(afterPath, 'utf8'));
const pct = (x, y) => `${y >= x ? '+' : ''}${((y / x - 1) * 100).toFixed(0)}%`;
console.log(`CPU: ${b.cpu}. One 1/60 s game step, serial simulation, ${b.steps} steps per row.\n`);
console.log(`| | ${a.label} | ${b.label} | Change |\n|---|---:|---:|---:|`);
for (const [name, key, unit] of [['Stations', 'stations', ''], ['Track edges', 'edges', ''], ['Signals', 'signals', ''], ['Track', 'track_km', ' km'], ['Build the railway', 'build_ms', ' ms']])
  console.log(`| ${name} | ${a[key]}${unit} | ${b[key]}${unit} | ${pct(a[key], b[key])} |`);
console.log(`\n| Clock | Trains (before → after) | Mean step ms | 95th percentile ms | 99th percentile ms | Worst ms | Map-wide work ms |\n|---|---:|---:|---:|---:|---:|---:|`);
// Phases whose cost follows the size of the map, not the number of trains.
const mapWide = p => (p?.reservation_index ?? 0) + (p?.route_release ?? 0) + (p?.dispatch_and_signals ?? 0);
for (const run of b.runs) {
  const old = a.runs.find(r => r.clock === run.clock);
  if (!old) continue;
  const pair = (x, y, digits = 2) => `${x.toFixed(digits)} → ${y.toFixed(digits)}`;
  console.log(`| ${run.clock} | ${old.active_trains} → ${run.active_trains} | ${pair(old.mean_ms, run.mean_ms)} | ${pair(old.p95_ms, run.p95_ms)} | ${pair(old.p99_ms, run.p99_ms)} | ${pair(old.worst_ms, run.worst_ms, 1)} | ${pair(mapWide(old.profile_ms_per_step), mapWide(run.profile_ms_per_step))} |`);
}
const phases = [...new Set(b.runs.flatMap(r => Object.keys(r.profile_ms_per_step ?? {})))].filter(p => !p.includes('.'));
console.log(`\nMain phases, ms per step, averaged over the rows (profiled pass):\n\n| Phase | ${a.label} | ${b.label} |\n|---|---:|---:|`);
const mean = (runs, phase) => runs.reduce((t, r) => t + (r.profile_ms_per_step?.[phase] ?? 0), 0) / runs.length;
for (const phase of phases.sort((x, y) => mean(b.runs, y) - mean(b.runs, x)))
  console.log(`| ${phase} | ${mean(a.runs, phase).toFixed(3)} | ${mean(b.runs, phase).toFixed(3)} |`);
