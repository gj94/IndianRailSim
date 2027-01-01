// Synthetic lines side by side, for tests/test_parallel_lines.gd (docs/chennai/engine.md): the shapes
// Chennai needs. Not a real railway: a straight main line hung off Nagercoil Jn as fsa is
// (make_stage_a_fixture.mjs), a suburban pair beside it and a third line beside that.
// node tests/fixtures/lines/make_pair_fixture.mjs  (from the project root)
//   fpa (slot 2) the main pair, double, NCJ to a portal beyond PA3: stations PA1 (10 km), PA2 (20 km), PA3 (32 km);
//   fpb (slot 3) the suburban pair, on the main line's Up side, from buffers at PB1 (beside PA1) to
//        buffers at PB9 (beside PA2, two bays): five halts about 1.2 km apart between them, 450 m
//        blocks; crossovers from and to the main pair near both ends;
//   fpc (slot 4) a third line worked both ways, on the main line's Down side, joined to the throats of PA2
//        and PA3: a halt PC3 half-way (one platform for both ways), automatic signals both ways 900 m apart.
import fs from 'node:fs';
const route = JSON.parse(fs.readFileSync('data/routes/kerala_coast/route.json'));
function coast(s) {
  const c = route.chainage, a = route.alignment;
  let i = 0; while (i < c.length - 2 && c[i + 1] < s) i++;
  const t = (s - c[i]) / (c[i + 1] - c[i]);
  const p = [0, 1, 2].map(k => a[i][k] + t * (a[i + 1][k] - a[i][k]));
  const h = Math.hypot(a[i + 1][0] - a[i][0], a[i + 1][2] - a[i][2]);
  return { p, d: [(a[i + 1][0] - a[i][0]) / h, (a[i + 1][2] - a[i][2]) / h] };
}
const right = d => [-d[1], d[0]];
const unit = v => { const h = Math.hypot(v[0], v[1]); return [v[0] / h, v[1] / h]; };
const at = (p, d, lateral) => [p[0] + right(d)[0] * lateral, p[1], p[2] + right(d)[1] * lateral];
function straight(from, dir, length) {
  const alignment = [], chainage = [];
  for (let s = 0; s <= length + 1e-6; s += 25) { alignment.push([+(from[0] + dir[0] * s).toFixed(3), 5, +(from[2] + dir[1] * s).toFixed(3)]); chainage.push(s); }
  return { alignment, chainage };
}
const station = (code, s, more = {}) => ({ code, name: 'Fixture ' + code, s, km: s / 1000, class: 'halt', state: 'TN', local_name: code, halt: false, major: false, ...more });
const road = (n, lane, offset, service, side, more = {}) => ({ offset, road: n, lane, service, platform_side: side, platform_width: 3.43, ...more });
const op = (code, roads, more = {}) => ({ code, through: false, roads, passenger_open: true, register_name: 'Fixture ' + code, ...more });
const sec2 = (a, b, start, end, more = {}) => ({ a, b, start, end, tracks: 2, parallel_offset: 0, down_offset: -5.3, up_offset: 0, ...more });
const base = { switch: 'test', spans: [], bridges: [], signs: {}, source: 'synthetic test fixture (lines side by side)' };
const write = line => fs.writeFileSync(`tests/fixtures/lines/${line.id}.json`, JSON.stringify(line));

const aS = 276075, aLat = -13.3, A = coast(aS);
const aDir = unit([-A.d[0] - 0.6 * right(A.d)[0], -A.d[1] - 0.6 * right(A.d)[1]]), aLen = 36000;
const four = [road(1, 'D', -5.3, 'main', -1), road(2, 'U', 0, 'main', 1), road(3, 'D', -10.6, 'loop', -1), road(4, 'U', 5.3, 'loop', 1)];
const fpa = { ...base, id: 'fpa', name: 'Fixture main pair', slot: 2, requires: [''], length_m: aLen, ...straight(at(A.p, A.d, aLat), aDir, aLen),
  stations: [station('PA1', 10000), station('PA2', 20000), station('PA3', 32000)],
  sections: [sec2('NCJ', 'PA1', 0, 9500), sec2('PA1', 'PA2', 10500, 19500), sec2('PA2', 'PA3', 20500, 31500)],
  operations: { stations: ['PA1', 'PA2', 'PA3'].map(c => op(c, four)) },
  junctions: [{ end: 'start', station: 'NCJ', throat: 'L', lane: 'D', stem: 60, other_s: aS, other_lateral: aLat, heading: -1, tag: 'A', single: false, depot_setback: 400 }],
  terminus: { kind: 'portal' } };
write(fpa);
const pa = (s, lateral = 0) => at([fpa.alignment[0][0] + aDir[0] * s, 5, fpa.alignment[0][2] + aDir[1] * s], aDir, lateral);

// The suburban pair: its axis (the Up track) 21.2 m to the Up side of the main's, its s = the main's - 9000.
const bShift = 9000, bLat = 21.2, bLen = 12000;
const suburbanEnd = [road(1, 'D', -5.3, 'main', -1), road(2, 'U', 0, 'main', 1), road(3, 'D', -10.6, 'loop', -1), road(4, 'U', 5.3, 'loop', 1)];
const halts = [3500, 4700, 5900, 7000, 8100];
const names = ['PB1', ...halts.map((_, i) => 'PB' + (i + 2)), 'PB9'];
const places = [1000, ...halts, 11000];
const halt = code => op(code, [road(1, 'D', -5.3, 'main', -1), road(2, 'U', 0, 'main', 1)], { through: true, half_m: 160, starters: true });
write({ ...base, id: 'fpb', name: 'Fixture suburban pair', slot: 3, requires: ['fpa'], length_m: bLen, ...straight(pa(bShift, bLat), aDir, bLen), parallel: { host: 'fpa' },
  stations: names.map((c, i) => station(c, places[i], c === 'PB1' ? { beside: 'PA1' } : c === 'PB9' ? { beside: 'PA2' } : { halt: true })),
  sections: names.slice(1).map((c, i) => sec2(names[i], c, places[i] + (i ? 160 : 500), places[i + 1] - (i < halts.length ? 160 : 500), { block_m: 450 })),
  operations: { stations: names.map(c => c === 'PB1' || c === 'PB9' ? op(c, suburbanEnd) : halt(c)) },
  ends: { start: { kind: 'buffer', buffer_m: 40 }, end: { kind: 'buffer', buffer_m: 40 } },
  pair_crossovers: [
    // Down: off the main beyond PA1, back onto it before PA2; Up the other way about.
    { id: 'PBXA', from: { line: 'fpa', lane: 'D', s: 11000 }, to: { lane: 'D', s: 2250 }, kmh: 30 },
    { id: 'PBXB', from: { lane: 'D', s: 8900 }, to: { line: 'fpa', lane: 'D', s: 18150 }, kmh: 30 },
    { id: 'PBXC', from: { line: 'fpa', lane: 'U', s: 18600 }, to: { lane: 'U', s: 9350 }, kmh: 30 },
    { id: 'PBXD', from: { lane: 'U', s: 2600 }, to: { line: 'fpa', lane: 'U', s: 11350 }, kmh: 30 }] });

// The third line: 15.9 m to the Down side of the main Down track, its s = the main's - 21000.
const cShift = 21000, cLat = -21.2, cLen = 10000;
write({ ...base, id: 'fpc', name: 'Fixture third line', slot: 4, requires: ['fpa'], length_m: cLen, ...straight(pa(cShift, cLat), aDir, cLen), parallel: { host: 'fpa' },
  stations: [station('PC3', 5000, { halt: true })],
  sections: [{ a: 'PA2', b: 'PC3', start: 0, end: 4840, tracks: 1, parallel_offset: 0, block_m: 900 }, { a: 'PC3', b: 'PA3', start: 5160, end: cLen, tracks: 1, parallel_offset: 0, block_m: 900 }],
  operations: { stations: [op('PC3', [road(1, 'M', 0, 'main', -1)], { through: true, half_m: 160, starters: true })] },
  junctions: [{ end: 'start', station: 'PA2', throat: 'R', lane: 'D', stem: 60, other_s: cShift, other_lateral: cLat, heading: 1, tag: 'T', single: true, lead_kmh: 50 },
    { end: 'end', station: 'PA3', throat: 'L', lane: 'D', stem: 60, other_s: cShift + cLen, other_lateral: cLat, heading: 1, tag: 'V', single: true, lead_kmh: 50 }] });
