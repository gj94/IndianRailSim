// Synthetic further lines shaped like Stage A of the Palakkad-Nagercoil extension, for
// tests/test_extension_shapes.gd (docs/extension-plan.md). Not a real railway: straight
// lines hung off the coast's last station, Nagercoil Jn, the way line A will hang there.
// node tests/fixtures/lines/make_stage_a_fixture.mjs  (from the project root)
//   fsa (slot 2) double, from NCJ's L throat (lane D, tag A) running away from the coast,
//        stations SA1 and SA2, a portal beyond SA2 (line A, with its Tiruchchirappalli portal),
//        SA1 a depot station (`depots`: Madurai and Tirunelveli);
//   fsb (slot 3) double chord between cabin SB1 on the coast (between NJT and NCJ, R throat,
//        lane D) and cabin SB2 on fsa before SA1 (L throat, lane D): the Nagercoil bypass;
//   fsc (slot 4) single, from SA1's R throat lane D (tag C) to SC1 and a portal (a stub);
//   fsd (slot 5) single, chained beyond fsc on SA1's R throat lane D (tag D), to SD1 and a
//        portal (Dindigul's north throat: the Karur stub and, later, line B);
//   fse (slot 6) single, from SA2's L throat lane U (tag E), running back beside fsa, to SE1
//        and a portal (Madurai's south-end stubs: reversed sense);
//   fsf (slot 7) single, a plain-line junction on fsa between SA1 and SA2 (tag F), to SF1
//        and a portal (Virudhunagar's branches leave on plain line).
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
const right = d => [-d[1], d[0]]; // lateral is positive to the right of rising chainage (x east, z south)
const unit = v => { const h = Math.hypot(v[0], v[1]); return [v[0] / h, v[1] / h]; };
const at = (p, d, lateral) => [p[0] + right(d)[0] * lateral, p[1], p[2] + right(d)[1] * lateral];
function straight(from, dir, length) {
  const alignment = [], chainage = [];
  for (let s = 0; s <= length + 1e-6; s += 25) { alignment.push([+(from[0] + dir[0] * s).toFixed(3), 5, +(from[2] + dir[1] * s).toFixed(3)]); chainage.push(s); }
  return { alignment, chainage };
}
const station = (code, s) => ({ code, name: 'Fixture ' + code, s, km: s / 1000, class: 'halt', state: 'TN', local_name: code, halt: false, major: false });
const double = [{ offset: -5.3, road: 1, lane: 'D', service: 'main', platform_side: -1, platform_width: 3.43 }, { offset: 0, road: 2, lane: 'U', service: 'main', platform_side: 1, platform_width: 3.43 }];
const crossing = [{ offset: 0, road: 1, lane: 'D', service: 'main', platform_side: -1, platform_width: 3.43 }, { offset: 5.3, road: 2, lane: 'U', service: 'loop', platform_side: 1, platform_width: 3.43 }];
const ops = (codes, roads) => ({ stations: codes.map(code => ({ code, through: false, roads, passenger_open: true, register_name: 'Fixture ' + code })) });
const sec2 = (a, b, start, end) => ({ a, b, start, end, tracks: 2, parallel_offset: -5.3, down_offset: -5.3, up_offset: 0 });
const sec1 = (a, b, start, end) => ({ a, b, start, end, tracks: 1, parallel_offset: 0 });
const base = { switch: 'test', spans: [], bridges: [], signs: {}, source: 'synthetic test fixture (Stage A shapes)' };
function write(line) { fs.writeFileSync(`tests/fixtures/lines/${line.id}.json`, JSON.stringify(line)); }

// fsa from NCJ's L throat, lane D: NCJ's outer Down node is about 276435 (yard half 629.5,
// crossovers 264 m), the joint 60 m beyond, the junction point 300 m beyond that, 13.3 m to
// the Down side. The line runs away from the coast (against its chainage) and inland.
const aS = 276075, aLat = -13.3, A = coast(aS);
const aDir = unit([-A.d[0] - 0.6 * right(A.d)[0], -A.d[1] - 0.6 * right(A.d)[1]]), aLen = 26000;
const fsa = { ...base, id: 'fsa', name: 'Fixture line A', slot: 2, requires: [''], length_m: aLen, ...straight(at(A.p, A.d, aLat), aDir, aLen),
  stations: [station('SA1', 10000), station('SA2', 22000)],
  sections: [sec2('NCJ', 'SA1', 0, 9500), sec2('SA1', 'SA2', 10500, 21500)],
  operations: ops(['SA1', 'SA2'], double),
  junctions: [{ end: 'start', station: 'NCJ', throat: 'L', lane: 'D', stem: 60, other_s: aS, other_lateral: aLat, heading: -1, tag: 'A', single: false, depot_setback: 400 }],
  depots: [{ station: 'SA1', exits: ['LD', 'RU'] }],
  terminus: { kind: 'portal' } };
write(fsa);
const pa = (s, lateral = 0) => { const q = [fsa.alignment[0][0] + aDir[0] * s, 5, fsa.alignment[0][2] + aDir[1] * s]; return at(q, aDir, lateral); };

// fsb: the bypass chord. Cabin SB1 on the coast at 274700 (yard half 520: R outer about
// 275465, joint 60 m beyond, junction point 300 m beyond that, 5.3 m to the Down side);
// cabin SB2 on fsa at 3000 (L outer about 2235, joint 2175, junction point 1875).
const bS = 274700 + 520 + 245 + 60 + 300, B = coast(bS), bFrom = at(B.p, B.d, -5.3);
const bS2 = 3000 - 520 - 245 - 60 - 300, bTo = pa(bS2, -5.3);
const bLen0 = Math.hypot(bTo[0] - bFrom[0], bTo[2] - bFrom[2]), bLen = Math.floor(bLen0 / 25) * 25;
const bDir = [(bTo[0] - bFrom[0]) / bLen0, (bTo[2] - bFrom[2]) / bLen0];
write({ ...base, id: 'fsb', name: 'Fixture bypass', slot: 3, requires: ['', 'fsa'], length_m: bLen, ...straight(bFrom, bDir, bLen),
  stations: [], sections: [sec2('SB1', 'SB2', 0, bLen)], operations: { stations: [] },
  cabins: [{ code: 'SB1', name: 'Fixture bypass cabin (coast)', line: '', s: 274700, yard_half: 520 },
    { code: 'SB2', name: 'Fixture bypass cabin (line A)', line: 'fsa', s: 3000, yard_half: 520 }],
  junctions: [{ end: 'start', station: 'SB1', throat: 'R', lane: 'D', stem: 60, other_s: bS, other_lateral: -5.3, heading: 1, tag: 'B', single: false },
    { end: 'end', station: 'SB2', throat: 'L', lane: 'D', stem: 60, other_s: bS2, other_lateral: -5.3, heading: 1, tag: 'B', single: false }],
  terminus: {} });

// Stubs from fsa's stations, each to a crossing station and a portal.
const side = right(aDir);
function stub(id, slot, from, dir, len, code, stationS, junction, first) {
  write({ ...base, id, name: 'Fixture stub ' + id, slot, requires: ['fsa'], length_m: len, ...straight(from, dir, len),
    stations: [station(code, stationS)], sections: [sec1(first, code, 0, stationS - 500)], operations: ops([code], crossing),
    junctions: [junction], terminus: { kind: 'portal' } });
}
// fsc from SA1's R throat lane D: SA1's R outer node about 10765, joint 10825, point 11125.
stub('fsc', 4, pa(11125, -5.3), unit([aDir[0] - side[0], aDir[1] - side[1]]), 7500, 'SC1', 4000,
  { end: 'start', station: 'SA1', throat: 'R', lane: 'D', stem: 60, other_s: 11125, other_lateral: -5.3, heading: 1, tag: 'C', single: true }, 'SA1');
// fsd chained beyond fsc: joint 10885, point 11185, leaving to the other side.
stub('fsd', 5, pa(11185, -5.3), unit([aDir[0] + side[0], aDir[1] + side[1]]), 6500, 'SD1', 3000,
  { end: 'start', station: 'SA1', throat: 'R', lane: 'D', stem: 60, other_s: 11185, other_lateral: -5.3, heading: 1, tag: 'D', single: true }, 'SA1');
// fse from SA2's L throat lane U: SA2's L outer about 21235, joint 21175, point 20875; it runs
// back towards SA1 and away to the Up side.
stub('fse', 6, pa(20875, 0), unit([-aDir[0] + side[0], -aDir[1] + side[1]]), 6500, 'SE1', 3000,
  { end: 'start', station: 'SA2', throat: 'L', lane: 'U', stem: 60, other_s: 20875, other_lateral: 0, heading: -1, tag: 'E', single: true }, 'SA2');
// fsf: a plain-line junction between SA1 and SA2, the turnout on the Down line at 15000, the
// branch leaving onwards (sense R) to the Down side; a crossover from the Down line 25 m short
// of the turnout back to the Up line, so a train off the branch can run back to SA1 (as at
// Punkunnam, docs/guruvayur-line.md).
stub('fsf', 7, pa(15100, -9.3), unit([aDir[0] - side[0], aDir[1] - side[1]]), 6500, 'SF1', 3000,
  { end: 'start', plain: true, station: 'SA1', tag: 'F', throat: 'R', single: true, lane: 'D', turnout_s: 15000, other_s: 15100, other_lateral: -9.3, heading: 1,
    crossover: { lane: 'D', s: 14975, to_lane: 'U', to_s: 14870 }, both_ways: [{ lane: 'D', from: 14975, to: 15000 }] }, 'SA1');
console.log('bypass chord', bLen, 'm');
