// The prepared day's recorded states (data/timetables/round_the_clock/**/*.bin, about 5 GB)
// travel between PCs as a GitHub release, not in git: every re-made day used to add 4.5 GB of
// history. data/timetables/round_the_clock/day-release.json (in git) says which release belongs
// to the checked-out commit, with each part's SHA-256 and the number of files.
//
//   node tools/day-release.mjs pack <tag>      tar parts in .local/day-release, writes day-release.json
//   node tools/day-release.mjs publish         uploads the packed parts (needs gh, signed in)
//   node tools/day-release.mjs fetch           downloads, checks and unpacks them (needs gh)
//   node tools/day-release.mjs check           are the installed files the ones packed? (names and sizes)
import {createHash} from 'node:crypto';
import {createReadStream, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import {join, dirname} from 'node:path';
import {fileURLToPath} from 'node:url';

process.chdir(dirname(dirname(fileURLToPath(import.meta.url))));
const DAY = 'data/timetables/round_the_clock', NOTE = DAY + '/day-release.json', OUT = '.local/day-release';
const REPO = process.env.TRAIN_GAME_DAY_REPO || 'gj94/Train-Game-Work';
const PART = 1.8e9; // GitHub takes release files under 2 GiB

const run = (cmd, args) => {
  const r = spawnSync(cmd, args, {stdio: 'inherit'});
  if (r.error || r.status !== 0) throw new Error(`${cmd} ${args[0]} failed (${r.error?.message ?? r.status})`);
};
// Windows' own tar: a tar earlier on the path (Git's) reads "C:" as a host name.
const TAR = process.platform === 'win32' ? join(process.env.SystemRoot, 'System32', 'tar.exe') : 'tar';
const sha = path => new Promise((done, fail) => {
  const h = createHash('sha256');
  createReadStream(path, {highWaterMark: 1 << 22}).on('data', d => h.update(d)).on('end', () => done(h.digest('hex'))).on('error', fail);
});
const states = () => ['starts', 'times'].flatMap(d => existsSync(join(DAY, d)) ? readdirSync(join(DAY, d)).filter(f => f.endsWith('.bin')).sort().map(f => `${d}/${f}`) : []);
const listing = files => createHash('sha256').update(files.map(f => `${f} ${statSync(join(DAY, f)).size}\n`).join('')).digest('hex');
const note = () => JSON.parse(readFileSync(NOTE, 'utf8'));

async function pack(tag) {
  if (!tag) throw new Error('pack needs a tag, for example day-r126');
  const files = states();
  if (!files.length) throw new Error('no recorded states in ' + DAY);
  rmSync(OUT, {recursive: true, force: true});
  mkdirSync(OUT, {recursive: true});
  const groups = [[]];
  let size = 0;
  for (const f of files) {
    const s = statSync(join(DAY, f)).size;
    if (size + s > PART) { groups.push([]); size = 0; }
    groups.at(-1).push(f);
    size += s;
  }
  const parts = await Promise.all(groups.map(async (group, i) => {
    const name = `${tag}-${i + 1}.tar`, path = join(OUT, name), list = path + '.txt';
    writeFileSync(list, group.join('\n') + '\n');
    run(TAR, ['-cf', path, '-C', DAY, '-T', list]);
    rmSync(list);
    return {name, bytes: statSync(path).size, sha256: await sha(path)};
  }));
  writeFileSync(NOTE, JSON.stringify({tag, repository: REPO, files: files.length, listing: listing(files), parts}, null, 1) + '\n');
  console.log(`packed ${files.length} files in ${parts.length} parts; ${NOTE} written`);
}

function publish() {
  const n = note(), at = ['--repo', n.repository];
  // The release first, then each part on its own: one part cut off does not lose the others.
  if (spawnSync('gh', ['release', 'view', n.tag, ...at], {stdio: 'ignore'}).status !== 0)
    run('gh', ['release', 'create', n.tag, ...at, '--title', `Prepared day ${n.tag}`,
      '--notes', `${n.files} recorded states of the prepared day. node tools/day-release.mjs fetch puts them in place.`]);
  for (const p of n.parts)
    for (let attempt = 1; ; attempt++)
      try { run('gh', ['release', 'upload', n.tag, join(OUT, p.name), ...at, '--clobber']); console.log(p.name + ' uploaded'); break; }
      catch (e) { if (attempt === 4) throw e; console.log(`${p.name}: ${e.message}, again`); }
}

function check() {
  const n = note(), files = states();
  const same = files.length === n.files && listing(files) === n.listing;
  console.log(same ? `${n.tag}: ${files.length} states in place` : `${n.tag} is not in place: ${files.length} states here, ${n.files} wanted, or other sizes`);
  return same;
}

async function fetch() {
  const n = note();
  if (check()) return;
  mkdirSync(OUT, {recursive: true});
  run('gh', ['release', 'download', n.tag, '--repo', n.repository, '--dir', OUT, '--clobber', '--pattern', '*.tar']);
  const sums = await Promise.all(n.parts.map(p => sha(join(OUT, p.name))));
  n.parts.forEach((p, i) => { if (sums[i] !== p.sha256) throw new Error(p.name + ' is damaged: fetch again'); });
  // Only now are the old day's states taken away: a failed download leaves them alone.
  for (const f of states()) rmSync(join(DAY, f));
  for (const p of n.parts) { run(TAR, ['-xf', join(OUT, p.name), '-C', DAY]); rmSync(join(OUT, p.name)); }
  if (!check()) throw new Error('the unpacked states are not the ones packed');
}

const jobs = {pack: () => pack(process.argv[3]), publish, fetch, check: () => { if (!check()) process.exitCode = 1; }};
const job = jobs[process.argv[2]];
if (!job) { console.error('pack <tag> | publish | fetch | check'); process.exit(2); }
await job();
