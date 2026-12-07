// Synthetic further lines for tests/test_several_lines.gd (not a real railway).
// node tests/fixtures/lines/make_fixture.mjs  (from the project root)
// Lines run straight inland from coast stations near Kollam:
//   fxa (slot 2) double, from Paravur's R throat (lane D, tag A) to a portal,
//        its Up lane split onto its own axis (slot 6) between FA1 and FA2;
//   fxb (slot 3) single, from Sasthankotta's L throat (lane U, tag B) to a
//        buffer terminus with a depot;
//   fxc (slot 4) double chord between cabin XC1 on the coast and cabin XC2 on fxa
//        (a triangle coast-fxa-fxc);
//   fxd (slot 5) single, from Paravur's R throat lane D (tag D), chained beyond
//        fxa's junction, to a buffer.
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
function straight(from, dir, length) {
  const alignment = [], chainage = [];
  for (let s = 0; s <= length + 1e-6; s += 25) { alignment.push([+(from[0] + dir[0] * s).toFixed(3), 5, +(from[2] + dir[1] * s).toFixed(3)]); chainage.push(s); }
  return { alignment, chainage };
}
function polyline(points) {
  const alignment = [], chainage = []; let s = 0;
  points.forEach((p, i) => { if (i) s += Math.hypot(p[0] - points[i - 1][0], p[2] - points[i - 1][2]); alignment.push(p.map(v => +v.toFixed(3))); chainage.push(+s.toFixed(3)); });
  return { alignment, chainage, length: s };
}
const station = (code, s, roads) => ({ code, name: 'Fixture ' + code, s, km: s / 1000, class: 'halt', state: 'KL', local_name: code, halt: false, major: false });
const double = [{ offset: -5.3, road: 1, lane: 'D', service: 'main', platform_side: -1, platform_width: 3.43 }, { offset: 0, road: 2, lane: 'U', service: 'main', platform_side: 1, platform_width: 3.43 }];
const crossing = [{ offset: 0, road: 1, lane: 'D', service: 'main', platform_side: -1, platform_width: 3.43 }, { offset: 5.3, road: 2, lane: 'U', service: 'loop', platform_side: 1, platform_width: 3.43 }];
const ops = (codes, roads) => ({ stations: codes.map(code => ({ code, through: false, roads, passenger_open: true, register_name: 'Fixture ' + code })) });
const sec2 = (a, b, start, end) => ({ a, b, start, end, tracks: 2, parallel_offset: -5.3, down_offset: -5.3, up_offset: 0 });
const sec1 = (a, b, start, end) => ({ a, b, start, end, tracks: 1, parallel_offset: 0 });
const inland = d => [-d[1], d[0]];
const base = { switch: 'test', spans: [], bridges: [], signs: {}, source: 'synthetic test fixture' };
function write(line) { fs.writeFileSync(`tests/fixtures/lines/${line.id}.json`, JSON.stringify(line)); }

// fxa from PRND R throat lane D: joint about 133324, junction point 300 m beyond.
const aS = 133624, A = coast(aS), aDir = inland(A.d), aLen = 19000;
const fxa = { ...base, id: 'fxa', name: 'Fixture A', slot: 2, requires: [''], length_m: aLen, ...straight(A.p, aDir, aLen),
  stations: [station('FA1', 3000), station('FA2', 9000), station('FA3', 16000)],
  sections: [sec2('PRND', 'FA1', 0, 2500), sec2('FA1', 'FA2', 3500, 8500), sec2('FA2', 'FA3', 9500, 15500)],
  operations: ops(['FA1', 'FA2', 'FA3'], double),
  junctions: [{ end: 'start', station: 'PRND', throat: 'R', lane: 'D', stem: 60, other_s: aS, other_lateral: -5.113, heading: 1, tag: 'A', single: false }],
  terminus: { kind: 'portal' } };
const pa = s => [A.p[0] + aDir[0] * s, 5, A.p[2] + aDir[1] * s];
const side = [aDir[1], -aDir[0]];
const bow = []; for (let k = 0; k <= 36; k++) { const s = 4200 + k * 100, off = 250 * Math.sin(Math.PI * k / 36), q = pa(s); bow.push([q[0] + side[0] * off, 5, q[2] + side[1] * off]); }
const leg = polyline(bow);
fxa.splits = [{ lane: 'U', a: 'FA1', b: 'FA2', slot: 6, diverge_s: 4200, converge_s: 7800, length_m: +leg.length.toFixed(3), alignment: leg.alignment, chainage: leg.chainage, spans: [], bridges: [] }];
write(fxa);

// fxb from STKT L throat lane U: joint about 121567, junction point 300 m beyond, single, buffer with depot.
const bS = 121267, B = coast(bS), bDir = inland(B.d), bLen = 9000;
write({ ...base, id: 'fxb', name: 'Fixture B', slot: 3, requires: [''], length_m: bLen, ...straight(B.p, bDir, bLen),
  stations: [station('FB1', 2500), station('FB2', 7500)],
  sections: [sec1('STKT', 'FB1', 0, 2000), sec1('FB1', 'FB2', 3000, 7000)],
  operations: ops(['FB1', 'FB2'], crossing),
  junctions: [{ end: 'start', station: 'STKT', throat: 'L', lane: 'U', stem: 60, other_s: bS, other_lateral: 5.857, heading: -1, tag: 'B', single: true }],
  terminus: { kind: 'buffer', depot: true } });

// fxc: chord from cabin XC1 (coast 137000, L throat lane U, joint about 136195, junction point 300 m beyond) to
// cabin XC2 (fxa 12500, L throat lane D, joint about 11595, junction point 300 m beyond).
const cS = 135895, C = coast(cS), dEnd = pa(11295);
const cLen = Math.hypot(dEnd[0] - C.p[0], dEnd[2] - C.p[2]);
const cDir = [(dEnd[0] - C.p[0]) / cLen, (dEnd[2] - C.p[2]) / cLen];
const cl = Math.floor(cLen / 25) * 25;
const fxc = { ...base, id: 'fxc', name: 'Fixture chord', slot: 4, requires: ['', 'fxa'], length_m: cl, ...straight(C.p, cDir, cl),
  stations: [], sections: [{ ...sec2('XC1', 'XC2', 0, cl), }], operations: { stations: [] },
  cabins: [{ code: 'XC1', name: 'Fixture cabin 1', line: '', s: 137000, yard_half: 600 }, { code: 'XC2', name: 'Fixture cabin 2', line: 'fxa', s: 12500, yard_half: 600 }],
  junctions: [{ end: 'start', station: 'XC1', throat: 'L', lane: 'U', stem: 60, other_s: cS, other_lateral: 0, heading: 1, tag: 'C', single: false },
    { end: 'end', station: 'XC2', throat: 'L', lane: 'D', stem: 60, other_s: 11295, other_lateral: -5.3, heading: 1, tag: 'C', single: false }],
  terminus: {} };
write(fxc);

// fxd from PRND R throat lane D, chained beyond fxa's junction: joint about 133384, junction point 300 m beyond.
const dS = 133684, D = coast(dS), dDir = [-inland(D.d)[0], -inland(D.d)[1]], dLen = 5000;
write({ ...base, id: 'fxd', name: 'Fixture D', slot: 5, requires: [''], length_m: dLen, ...straight(D.p, dDir, dLen),
  stations: [station('FD1', 3000)], sections: [sec1('PRND', 'FD1', 0, 2500)], operations: ops(['FD1'], crossing),
  junctions: [{ end: 'start', station: 'PRND', throat: 'R', lane: 'D', stem: 60, other_s: dS, other_lateral: -5.113, heading: 1, tag: 'D', single: true }],
  terminus: { kind: 'buffer' } });
console.log('chord length', cl, 'split length', leg.length.toFixed(1));
