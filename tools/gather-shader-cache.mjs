// Gathers the shaders the engine compiles for this game, for the package to carry
// (docs/first-start.md). Godot compiles a shader the first time something uses it and keeps
// the result in the player's folder; the same files in the game's own pack are read when
// the player's folder has none. They do not depend on the graphics card. The engine's own
// baker (export preset, `shader_baker/enabled`) only sees materials stored in resource
// files, and most of this game's are made in code, so the game itself is run at places
// that between them use the shaders.
//
//   node tools/gather-shader-cache.mjs [--godot=<exe>] [--only=<start,...>] [--fresh]
//   --turn=<program,argument,...>  put before every start's command: a script that waits for the
//                                  graphics card and lets it go between two starts
//   node tools/gather-shader-cache.mjs --check     exit 1 when missing or older than the sources
//
// It opens a window for each start (one to two minutes the first, half a minute after).
// Profile and results: .local/shader-cache/{profile,files}.
//
// The same starts write down what a journey uses, for Home to get ready while the player
// chooses (docs/load-time.md): data/prepared/read-ahead.txt (files) and pipelines.res (kinds
// of surface). Both are committed.
import { createHash } from 'node:crypto';
import { spawn, spawnSync } from 'node:child_process';
import { copyFileSync, cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const base = join(root, '.local/shader-cache');
const files = join(base, 'files'), stampFile = join(base, 'stamp.json');
const option = name => process.argv.find(a => a.startsWith(`--${name}=`))?.slice(name.length + 3);

// What the compiled files are made from: every shader file, and the scripts that write
// shader code themselves.
export function sources(folder = root) {
  const found = [];
  for (const top of ['game', 'assets/models']) {
    if (!existsSync(join(folder, top))) continue;
    for (const name of readdirSync(join(folder, top), { recursive: true })) {
      if (/\.(gdshader|gdshaderinc)$/.test(name)) found.push(join(top, name));
      else if (/\.gd$/.test(name) && /shader_type |\.code\s*=/.test(readFileSync(join(folder, top, name), 'utf8'))) found.push(join(top, name));
    }
  }
  const hash = createHash('sha256');
  for (const name of found.map(n => n.replaceAll('\\', '/')).sort()) hash.update(name).update('\0').update(readFileSync(join(folder, name))).update('\0');
  return { count: found.length, sha256: hash.digest('hex') };
}

// [name, arguments, seconds in play]: day and night, every weather that has its own shaders,
// each kind of view, each line and each kind of train.
const STARTS = [
  ['junction-rain', ['--dev-service=L034', '--dev-time=12:26', '--dev-view=cab', '--dev-weather=heavy']],
  ['junction-night-storm', ['--dev-service=S113', '--dev-time=20:36', '--dev-view=cab', '--dev-weather=stormy']],
  ['outside-day', ['--dev-service=V010', '--dev-time=10:18', '--dev-view=outside', '--dev-weather=clear']],
  ['passenger', ['--dev-service=S125', '--dev-time=19:55', '--dev-view=passenger', '--dev-weather=medium']],
  ['kottayam-line-rain', ['--dev-service=M097', '--dev-time=10:20', '--dev-view=cab', '--dev-weather=heavy'], 90],
  ['ghat', ['--dev-service=V012', '--dev-time=10:50', '--dev-view=cab', '--dev-weather=break'], 60],
  ['memu-morning', ['--dev-service=L031', '--dev-time=06:44', '--dev-view=cab', '--dev-weather=hazy'], 60],
  ['humsafar-dusk', ['--dev-service=M127', '--dev-time=18:25', '--dev-view=cab', '--dev-weather=changing'], 60],
  ['backwaters-outside', ['--dev-service=K1', '--dev-time=08:20', '--dev-view=outside', '--dev-weather=light'], 60],
  ['madurai-night', ['--dev-service=M144', '--dev-time=19:45', '--dev-view=cab', '--dev-weather=light'], 60],
  ['pollachi-line', ['--dev-service=M077', '--dev-time=08:55', '--dev-view=headout', '--dev-weather=clear'], 60],
  // The orange Vande Bharat and the two goods engines that run light (the day of 733 trains).
  ['orange-rain', ['--dev-service=V011', '--dev-time=10:20', '--dev-view=cab', '--dev-weather=heavy'], 60],
  ['wag9-dawn', ['--dev-service=L009', '--dev-time=04:50', '--dev-view=cab', '--dev-weather=light'], 45],
  ['wag12-night', ['--dev-service=L002', '--dev-time=01:35', '--dev-view=cab', '--dev-weather=stormy'], 45],
  // The first suburban train of the lines into Chennai (the day of 917 trains).
  ['chennai-suburban', ['--dev-service=L079', '--dev-time=08:20', '--dev-view=cab', '--dev-weather=medium'], 60],
  // The people of a full platform, seen on foot and from a train that comes in, by day and under lamps with umbrellas.
  ['platform-day', ['--dev-time=08:40', '--dev-view=platform:ERS:1', '--dev-weather=clear'], 60],
  ['platform-night-rain', ['--dev-time=20:40', '--dev-view=platform:ERS:1', '--dev-weather=heavy'], 60],
  ['arrival-looking-back', ['--dev-service=K1', '--dev-time=09:05', '--dev-view=headout:back', '--dev-weather=clear'], 60],
  // Chaos mode draws all of its things once behind the loading screen (game/chaos_view.gd prepare()).
  ['chaos-day', ['--dev-service=K1', '--dev-time=07:40', '--dev-view=outside', '--dev-weather=clear', '--dev-chaos-now=flood@2000'], 90],
  ['chaos-night-rain', ['--dev-service=S118', '--dev-time=22:27', '--dev-view=cab', '--dev-weather=heavy', '--dev-chaos-now=works@2500'], 90],
];

// One start; ends early when the game says it cannot begin there (it would wait at Home).
const play = (godot, args, env) => new Promise((done, fail) => {
  let text = '', refused = '';
  const [program, ...before] = [...(option('turn')?.split(',') ?? []), godot];
  const game = spawn(program, [...before, ...args], { env, stdio: ['ignore', 'pipe', 'pipe'] });
  const stop = () => process.platform === 'win32'
    ? spawnSync('taskkill', ['/PID', String(game.pid), '/T', '/F']) : game.kill();
  const late = setTimeout(() => { refused ||= 'took too long'; stop(); }, option('turn') ? 2400000 : 600000);
  const hear = part => {
    text += part;
    const said = /DEVLAUNCH error: (.*)/.exec(text);
    if (said && !refused) { refused = said[1].trim(); stop(); }
  };
  game.stdout.on('data', hear); game.stderr.on('data', hear);
  game.on('error', fail);
  game.on('close', status => { clearTimeout(late); done({ status, text, refused }); });
});

async function gather() {
  const godot = option('godot') ?? join(root, '.local/godot/Godot_v4.7.2-stable_win64_console.exe');
  if (!existsSync(godot)) throw Error('No engine at ' + godot + ' (give --godot=<exe>)');
  const profile = join(base, 'profile');
  if (process.argv.includes('--fresh')) rmSync(profile, { recursive: true, force: true });
  mkdirSync(profile, { recursive: true });
  const only = option('only')?.split(',');
  const cache = join(profile, 'Godot/app_userdata/Train Game/shader_cache');
  // Written afresh, with nothing read ahead: a file on the old list would otherwise count as used.
  const surfaces = join(base, 'pipelines.res'), used = new Set();
  rmSync(surfaces, { force: true });
  const count = () => existsSync(cache) ? readdirSync(cache, { recursive: true }).filter(n => n.endsWith('cache')).length : 0;
  for (const [name, start, seconds = 25] of STARTS) {
    if (only && !only.includes(name)) continue;
    const before = count(), began = Date.now();
    const run = await play(godot, ['--path', root, '--render-thread', 'separate', '--resolution', '1600x900', '--', ...start,
      `--dev-shot-after=${seconds}`, `--dev-shot=${join(base, name + '.png')}`,
      `--note-resources=${join(base, name + '.txt').replaceAll('\\', '/')}`, `--note-pipelines=${surfaces.replaceAll('\\', '/')}`],
      { ...process.env, APPDATA: profile, TRAIN_GAME_READ_AHEAD: '0', TRAIN_GAME_PIPELINES_AHEAD: '0' });
    writeFileSync(join(base, name + '.log'), run.text);
    if (run.status !== 0 || run.refused) throw Error(`${name} did not finish${run.refused && ': ' + run.refused}; see ${join(base, name + '.log')}`);
    for (const line of readFileSync(join(base, name + '.txt'), 'utf8').split('\n')) if (line.trim()) used.add(line.trim());
    console.log(`${name}: ${count() - before} new shader files, ${count()} in all (${Math.round((Date.now() - began) / 1000)} s)`);
  }
  if (!count()) throw Error('No shader files were written to ' + cache);
  rmSync(files, { recursive: true, force: true });
  cpSync(cache, files, { recursive: true });
  if (!only) {
    mkdirSync(join(root, 'data/prepared'), { recursive: true });
    writeFileSync(join(root, 'data/prepared/read-ahead.txt'), [...used].sort().join('\n') + '\n');
    copyFileSync(surfaces, join(root, 'data/prepared/pipelines.res'));
    console.log(`To get ready on Home: ${used.size} files, and the kinds of surface in data/prepared/pipelines.res`);
  }
  writeFileSync(stampFile, JSON.stringify({ sources: sources(), files: count(), gathered: new Date().toISOString() }, null, 2));
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.argv.includes('--check')) {
    const stamp = existsSync(stampFile) ? JSON.parse(readFileSync(stampFile, 'utf8')) : null;
    const good = stamp && existsSync(files) && stamp.sources.sha256 === sources().sha256;
    console.log(good ? `Compiled shaders: ${stamp.files} files, up to date.` : 'Compiled shaders: missing or out of date.');
    process.exitCode = good ? 0 : 1;
  } else await gather();
}
