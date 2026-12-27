// The large runs of chaos mode (docs/chaos-core.md, runs A to E of docs/chaos-mode-plan.md), one command, any number side by side:
//   node tools/chaos_prove.mjs [--runs=A,B,C,D,E,F,P] [--jobs=3] [--first=12] [--seed=1] [--godot=<console exe>] [--again] [--report]
// Every job writes its own file in .local/chaos/prove/; a job whose file is there is not run again, so after a stop the same command
// goes on where it was. --again: those that failed are run once more. --first=N: only the first N jobs of each run. --report: only the
// table of what is there. Exits 1 when something fails or is missing. About 10 h of computing for B, 25 h for C.
// A journey is judged by a twin of its own in a second run, when all are done (--unjudged: not).
// (F and P are not of the plan. F: one of each kind in the rush, run until every train is home, --f-tree=<service>. P: stuck points at junctions, --at=KYJ,QLN --single-too.)
import { spawn } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const arg = (name, other = '') => (process.argv.find((a) => a.startsWith(`--${name}=`)) ?? `--${name}=${other}`).slice(name.length + 3);
const has = (name) => process.argv.includes(`--${name}`);
const GODOT = arg('godot', join(process.env.LOCALAPPDATA ?? '', 'Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe'));
const OUT = join(ROOT, '.local/chaos/prove');
const SEED = arg('seed', '1');
mkdirSync(OUT, { recursive: true });
// Never the player's own saves, and none of the ports others use.
const env = { ...process.env, APPDATA: process.env.CHAOS_APPDATA ?? join(ROOT, '.local/appdata/chaos'), GODOT_MCP_PORT: process.env.GODOT_MCP_PORT ?? '6641' };
mkdirSync(env.APPDATA, { recursive: true });

const running = new Set();
function godot(script, args, log) {
  return new Promise((done) => {
    const child = spawn(GODOT, ['--headless', '--path', ROOT, '--script', `res://tools/${script}`, '--', ...args], { env, windowsHide: true });
    running.add(child);
    let text = '';
    writeFileSync(log, '');
    const take = (d) => { text += d; appendFileSync(log, d); };
    child.stdout.on('data', take); child.stderr.on('data', take);
    child.on('close', (code) => { running.delete(child); done({ code, text }); });
  });
}
process.on('SIGINT', () => { for (const child of running) child.kill(); process.exit(130); });

async function services() {
  const file = join(OUT, 'services.json');
  if (!existsSync(file)) await godot('chaos_run.gd', ['--list=res://.local/chaos/prove/services.json'], join(OUT, 'services.log'));
  return JSON.parse(readFileSync(file, 'utf8'));
}

const RUSH = (row) => { const h = (row.departs / 3600) % 24; return (h >= 6.5 && h < 10) || (h >= 16 && h < 20); };
// By turns out of every group of stock, line and three-hour block, one of the rush and one not; always the same choice.
function chosen(rows, many) {
  const groups = new Map();
  for (const row of rows.filter((r) => r.minutes > 30)) {
    const ends = [row.from, row.to].sort().join('-');
    const key = `${row.stock}|${ends}|${Math.floor(row.departs / 10800)}`;
    groups.set(key, [...(groups.get(key) ?? []), row]);
  }
  const mix = (text) => { let h = 2166136261; for (const c of text) h = Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0; return h; };
  const firsts = [...groups.values()].map((list) => list.sort((a, b) => mix(a.id) - mix(b.id))[0]).sort((a, b) => mix(a.id + SEED) - mix(b.id + SEED));
  const found = []; const seen = { stock: {}, block: {} };
  while (found.length < many && firsts.length) {
    const rush = found.length % 2 === 0;
    const cost = (r) => (seen.stock[r.stock] ?? 0) * 2 + (seen.block[Math.floor(r.departs / 10800)] ?? 0) * 2 + (RUSH(r) === rush ? 0 : 100);
    let at = 0;
    firsts.forEach((r, i) => { if (cost(r) < cost(firsts[at])) at = i; });
    const [row] = firsts.splice(at, 1);
    seen.stock[row.stock] = (seen.stock[row.stock] ?? 0) + 1; const b = Math.floor(row.departs / 10800); seen.block[b] = (seen.block[b] ?? 0) + 1;
    found.push(row);
  }
  return found;
}

async function jobs() {
  const rows = await services(); const all = [];
  const add = (run, name, script, args, own = true) => all.push({ run, name, script, args, own });
  const wanted = arg('runs', 'A,B,C,D,E').split(',');
  if (wanted.includes('A')) for (const level of ['light', 'steady', 'full']) add('A', level, 'chaos_lots.gd', [`--levels=${level}`, '--seeds=20'], false);
  if (wanted.includes('B')) chosen(rows, 48).forEach((r) => add('B', r.id, 'chaos_run.gd', [`--service=${r.id}`, `--seed=${SEED}`, '--level=full', '--say']));
  if (wanted.includes('E')) chosen(rows.filter((r) => r.minutes < 240), 8).forEach((r, i) => { const how = i % 2 ? 'stops' : 'heedless'; add('E', `${r.id}_${how}`, 'chaos_run.gd', [`--service=${r.id}`, `--seed=${SEED}`, '--level=full', `--driver=${how}`, '--say']); });
  if (wanted.includes('D')) for (const line of ['single', 'small']) for (let i = 0; i < 100; i += 20) add('D', `${line}_${i}`, 'disruption_lockup.gd', [`--line=${line}`, `--from=${i}`, `--to=${i + 20}`, '--most=3', '--kinds=chaos_cattle,chaos_flood,chaos_points,chaos_rockfall,chaos_signal,chaos_tree,chaos_works'], false);
  if (wanted.includes('C')) {
    const byTime = [...rows].sort((a, b) => a.departs - b.departs || (a.id < b.id ? -1 : 1)); const days = Math.ceil(byTime.length / 20);
    for (let day = 0; day < days; day++) add('C', `day${day}`, 'chaos_run.gd', [`--services=${byTime.filter((_, i) => i % days === day).map((r) => r.id).join(',')}`, `--seed=${SEED}`]);
  }
  // Points stuck at the busy junctions in the rush, two trains each, begun ten minutes before him; the run ends an hour after it is over.
  if (wanted.includes('P')) for (const code of arg('at', 'KYJ,QLN,ERS,SRR,CBE,AWY,VAK,KCVL').split(',')) {
    const near = rows.flatMap((r) => r.calls.slice(1, -1).filter(([c]) => c === code).map(([, at]) => ({ r, at, away: (at - r.departs) / 60 }))).filter((x) => x.away > 22 && x.at < 104400 && RUSH({ departs: x.at })).sort((a, b) => a.away - b.away);
    const two = near.length ? [near[0], near.find((x) => x.r.stock !== near[0].r.stock) ?? near[1]].filter(Boolean) : [];
    for (const { r } of two) add('P', `${code}_${r.id}`, 'chaos_run.gd', [`--service=${r.id}`, `--at=${code}`, `--seed=${SEED}`, '--short', '--say', ...(has('single-too') ? ['--single-too'] : [])]);
  }
  // One of each kind in the evening rush, then on until every train of the day is home.
  if (wanted.includes('F')) for (const [kind, other] of Object.entries({ works: 'V002', tree: 'M130', rockfall: 'V003', flood: 'M110', signal: 'M117', points: 'S053', cattle: 'L026' })) {
    const id = arg(`f-${kind}`, other);
    add('F', `${kind}_${id}`, 'chaos_run.gd', [`--service=${id}`, '--at=any', `--kind=chaos_${kind}`, `--seed=${SEED}`, '--to-end', '--say']);
  }
  const first = Number(arg('first', '0'));
  return all.filter((job) => !first || all.filter((x) => x.run === job.run).indexOf(job) < first);
}

const path = (job, end) => join(OUT, `${job.run}_${job.name}_s${SEED}.${end}`);
const load = (job) => (existsSync(path(job, 'json')) ? JSON.parse(readFileSync(path(job, 'json'), 'utf8')) : null);

// Judged by a twin of its own (chaos_run.gd judge()), in a second run.
async function judge(job) {
  const began = Date.now(); const temp = path(job, 'part'); const kept = load(job);
  const { text } = await godot('chaos_run.gd', [`--judge=${path(job, 'json')}`, `--trail=${path(job, 'trail')}`, `--out=res://.local/chaos/prove/${job.run}_${job.name}_s${SEED}.part`], path(job, 'judge.log'));
  const trail = path(job, 'trail');
  if (!existsSync(temp)) { console.log(`FAIL ${job.run} ${job.name} judged: no result`); return; }
  const result = { ...JSON.parse(readFileSync(temp, 'utf8')), line: kept.line }; rmSync(temp); if (existsSync(trail)) rmSync(trail);
  result.failed.push(...kept.failed.filter((f) => /script errors/.test(f)));
  const errors = text.split('\n').filter((l) => /SCRIPT ERROR|^ERROR:/.test(l) && !/still in use at exit/.test(l));
  if (errors.length) result.failed.push(`${errors.length} script errors when judged: ${errors[0].trim()}`);
  writeFileSync(path(job, 'tmp'), JSON.stringify(result, null, 1)); renameSync(path(job, 'tmp'), path(job, 'json'));
  console.log(`${result.failed.length ? 'FAIL' : 'ok  '} ${job.run} ${job.name} judged (${Math.round((Date.now() - began) / 1000)} s) ${result.failed.join('; ')}`);
}

async function run(job) {
  const began = Date.now(); const temp = path(job, 'part');
  const args = job.own ? [...job.args, `--out=res://.local/chaos/prove/${job.run}_${job.name}_s${SEED}.part`, `--trail=${path(job, 'trail')}`] : job.args;
  const { code, text } = await godot(job.script, args, path(job, 'log'));
  const errors = text.split('\n').filter((l) => /SCRIPT ERROR|^ERROR:/.test(l) && !/still in use at exit/.test(l));
  let result = { failed: code === 0 ? [] : ['it says so, see its log'] };
  if (job.own) {
    if (!existsSync(temp)) result = { failed: ['no result: it stopped before its end'] };
    else { result = JSON.parse(readFileSync(temp, 'utf8')); rmSync(temp); }
  } else if (!/^(LOTS slowest|LOCKUP)/m.test(text)) result.failed.push('no result: it stopped before its end');
  if (errors.length) result.failed.push(`${errors.length} script errors: ${errors[0].trim()}`);
  result.line = text.split('\n').filter((l) => /^(CHAOS|LOTS|LOCKUP)/.test(l)).map((l) => l.trim());
  writeFileSync(path(job, 'tmp'), JSON.stringify(result, null, 1)); renameSync(path(job, 'tmp'), path(job, 'json'));
  console.log(`${result.failed.length ? 'FAIL' : 'ok  '} ${job.run} ${job.name} (${Math.round((Date.now() - began) / 1000)} s) ${result.failed.join('; ')}`);
}

const all = await jobs();
if (!has('report')) {
  const todo = all.filter((job) => { const r = load(job); return !r || (has('again') && r.failed.length); });
  console.log(`${all.length} jobs, ${todo.length} to run, ${arg('jobs', '3')} side by side`);
  await Promise.all(Array.from({ length: Number(arg('jobs', '3')) }, async () => { while (todo.length) await run(todo.shift()); }));
  const open = all.filter((job) => { const r = load(job); return r?.arrivals && !r.judged && !has('unjudged'); });
  await Promise.all(Array.from({ length: Number(arg('jobs', '3')) }, async () => { while (open.length) await judge(open.shift()); }));
}
let bad = 0;
for (const name of [...new Set(all.map((j) => j.run))]) {
  const mine = all.filter((j) => j.run === name); const done = mine.map((j) => [j, load(j)]).filter(([, r]) => r); const failed = done.filter(([, r]) => r.failed.length);
  bad += failed.length + mine.length - done.length;
  const events = done.flatMap(([, r]) => r.events ?? []).filter((e) => e.began >= 0); const later = done.map(([, r]) => r.mean_later).filter((x) => x !== undefined);
  console.log(`RUN ${name}: ${done.length} of ${mine.length} done, ${failed.length} failed` + (events.length ? `; ${events.length} events, ${events.filter((e) => e.missed).length} missed, ${events.filter((e) => e.early).length} opened early, the train waited ${Math.max(...events.map((e) => e.waited)).toFixed(1)} min at most; longest stand ${Math.max(...done.map(([, r]) => r.stood?.[0]?.[0] ?? 0)).toFixed(0)} min; others later by ${Math.max(...later).toFixed(2)} min at most` : ''));
  for (const [job, r] of failed) console.log(`  ${job.name}: ${r.failed.join('; ')}`);
}
process.exit(bad ? 1 : 0);
