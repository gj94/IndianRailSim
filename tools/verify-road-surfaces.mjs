// Render-only release gate. No train movement, dispatcher or timetable replay.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFile, readdir} from 'node:fs/promises';
import {join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';

const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const normalized = (bytes, path) => path.endsWith('.bin') ? bytes : bytes.toString('utf8').replaceAll('\r\n', '\n');
// Places where a road jumps: more than 0.3 m, and steeper than 13 in 100 (a ramp has 11 at most, a street on a
// slope of the land can have a little more), from one point to the next.
export function roadSteps(segments) {
  return segments.filter(([, ax, az, ay, bx, bz, by]) => Math.abs(by-ay) > .3 && Math.abs(by-ay) > .13*Math.hypot(bx-ax, bz-az));
}
const MOST_STEPS = 75;    // there were 90 on 27 December 2026, 69 on the 28th; never more than this
// Higher than 2 m: the side of a cutting or an underpass in the terrain itself.
export const MOST_HIGH_STEPS = 3;

export async function verifyRoadSurfaces(root, data, contextPath) {
  assert.equal(data.revision, 1);
  assert(data.inputs && Object.keys(data.inputs).length, 'Missing road-profile input hashes. Regenerate road surfaces.');
  const tileNames = (await readdir(join(root, 'data/routes/kerala_coast/tiles'))).filter(n => n.endsWith('.json')).sort();
  assert.equal(sha(tileNames.join('\n')), data.tile_names_sha256, 'Scenery tile inventory changed. Regenerate road surfaces.');
  // Second line (R71): its own tile folder, same rule.
  const inlandNames = (await readdir(join(root, 'data/routes/kerala_inland/tiles'))).filter(n => n.endsWith('.json')).sort();
  assert.equal(sha(inlandNames.join('\n')), data.inland_tile_names_sha256, 'Inland scenery tile inventory changed. Regenerate road surfaces.');
  // Line north of Ernakulam (R73).
  const northNames = (await readdir(join(root, 'data/routes/kerala_north/tiles'))).filter(n => n.endsWith('.json')).sort();
  assert.equal(sha(northNames.join('\n')), data.north_tile_names_sha256, 'Northern scenery tile inventory changed. Regenerate road surfaces.');
  // The further lines' tiles (their own profile file, same rule).
  const held = new Set([...tileNames, ...inlandNames, ...northNames]);
  const extension = new Set();
  for (const line of ['palakkad', 'nilambur', 'guruvayur', 'dindigul', 'pollachi'])
    for (const n of await readdir(join(root, `data/routes/kerala_${line}/tiles`)).catch(() => []))
      if (n.endsWith('.json') && !held.has(n)) extension.add(n);
  if (data.extension_tile_names_sha256 !== undefined || extension.size)
    assert.equal(sha([...extension].sort().join('\n')), data.extension_tile_names_sha256, 'The further lines\' scenery tile inventory changed. Regenerate road surfaces.');
  const context = await readFile(contextPath);
  assert.equal(sha(normalized(context, contextPath)), data.context_sha256, 'Rendered railway/precinct geometry changed. Regenerate road surfaces.');
  for (const [path, hash] of Object.entries(data.inputs)) {
    assert(!path.includes('..') && !path.includes('\\') && !path.startsWith('/') && !path.includes(':'), `Invalid input path: ${path}`);
    let bytes;
    try { bytes = await readFile(join(root, path)); }
    catch (error) { if (error.code !== 'ENOENT') throw error; }
    assert.equal(bytes ? sha(normalized(bytes, path)) : null, hash, `Road-profile input changed: ${path}. Regenerate road surfaces.`);
  }
  assert(data.segments.length > 0, 'Road profiles are empty.');
  assert(Array.isArray(data.station_pedestrian_ways ?? []) &&
    (data.station_pedestrian_ways ?? []).every(way => typeof way === 'string'),
    'Invalid station walkway exclusions.');
  for (const row of data.segments) {
    assert(row.length === 8 && typeof row[0] === 'string' && row.slice(1).every(Number.isFinite), 'Invalid road-profile segment.');
    assert(row[7] === 0 || row[7] === 1, 'Invalid bridge flag.');
  }
  return {segments:data.segments.length, inputs:Object.keys(data.inputs).length};
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const root = fileURLToPath(new URL('../', import.meta.url));
  const engine = join(root, '.local/godot/Godot_v4.7.2-stable_win64_console.exe');
  const result = spawnSync(engine, ['--headless','--path',root,'--script','res://tools/export_scenery_context.gd'], {encoding:'utf8',windowsHide:true,
    // These two files are of the railway without the line into Chennai, whose roads have a file of their own (road-surfaces-chennai.json).
    env:{...process.env,TRAIN_GAME_CHENNAI_LINE:'0'}});
  assert.equal(result.status, 0, result.error?.message || result.stderr || result.stdout);
  assert(!/^(SCRIPT ERROR:|ERROR:)/m.test(result.stdout + result.stderr), 'Cannot build rendering context: ' + result.stderr);
  const steps = [], ends = [];
  for (const name of ['road-surfaces.json', 'road-surfaces-extension.json']) {
    const data = JSON.parse(await readFile(join(root, 'assets/models/scenery', name), 'utf8'));
    console.log(name, 'current:', await verifyRoadSurfaces(root, data, join(root, '.local/scenery-context.json')));
    steps.push(...roadSteps(data.segments));
    // (A way without rows is not drawn up there: the end is only a joint with a road that is.)
    const drawn = new Set(data.segments.map(r => r[0]));
    assert(data.raised_ends_near_a_track, 'No list of raised ends. Regenerate road surfaces.');
    ends.push(...data.raised_ends_near_a_track.filter(e => drawn.has(e[0])));
  }
  console.log('steps of more than 0.3 m in a road:', steps.length);
  assert(steps.length <= MOST_STEPS, `Roads jump at ${steps.length} places (${MOST_STEPS} at most), the worst at ` +
    steps.sort((a, b) => Math.abs(b[6]-b[3])-Math.abs(a[6]-a[3])).slice(0, 5).map(r => `${r[0]} (${r[1]}, ${r[2]}) ${Math.abs(r[6]-r[3]).toFixed(1)} m`).join('; '));
  const high = steps.filter(r => Math.abs(r[6]-r[3]) > 2);
  console.log('of them higher than 2 m:', high.length);
  assert(high.length <= MOST_HIGH_STEPS, `${high.length} steps in a road are higher than 2 m (${MOST_HIGH_STEPS} at most).`);
  assert.deepEqual(ends, [], 'A bridge or ramp ends in the air within 60 m of a track (way, x, z, metres up).');
}
