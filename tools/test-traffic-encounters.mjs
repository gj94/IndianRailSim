import {test} from 'node:test';
import assert from 'node:assert/strict';
import {TrafficEncounters, locationAt} from './lib/traffic-encounters.mjs';
const row = (id, center, direction = 1, length = 100) => [id, center, center + direction * length / 2, center - direction * length / 2, direction];
test('opposing crossing uses actual movement and interpolated time, once', () => {
  const d = new TrafficEncounters();
  d.sample([0, [row('A', 0), row('B', 100, -1)]]);
  d.sample([2, [row('A', 80), row('B', 60, -1)]]);
  d.sample([4, [row('A', 150), row('B', 20, -1)]]);
  assert.equal(d.events.length, 1); assert.equal(d.events[0].kind, 'crossing');
  assert.ok(Math.abs(d.events[0].time - 5 / 3) < 1e-10);
  assert.ok(Math.abs(d.events[0].chainage_m - 200 / 3) < 1e-10);
});
test('full formation overtake in either direction, correct overtaker', () => {
  for (const dir of [1, -1]) {
    const d = new TrafficEncounters();
    for (const [i, position] of [-200, -20, 20, 80, 160].entries()) d.sample([i * 2, [row('slow', 0, dir, 300), row('fast', position * dir, dir, 20)]]);
    assert.equal(d.events.length, 0, 'must clear both formations plus tolerance');
    d.sample([10, [row('slow', 0, dir, 300), row('fast', 180 * dir, dir, 20)]]);
    assert.equal(d.events.length, 1); assert.equal(d.events[0].overtaker, 'fast'); assert.equal(d.events[0].time, 3); assert.equal(d.events[0].cleared, 10);
  }
});
test('centre shuffle and abandoned pass are not completed overtakes', () => {
  const d = new TrafficEncounters();
  for (const [i, position] of [-200, -10, 10, -10, -200].entries()) d.sample([i * 2, [row('A', 0), row('B', position)]]);
  assert.equal(d.events.length, 0);
});
test('spawn, removal and direction change cannot fabricate a pass', () => {
  const d = new TrafficEncounters();
  d.sample([0, [row('A', 0), row('B', -200)]]);
  d.sample([2, [row('A', 0)]]);
  d.sample([4, [row('A', 0), row('B', 200)]]);
  d.sample([6, [row('A', 0), row('B', -200, -1)]]);
  assert.equal(d.events.length, 0);
});
test('an already-overlapping spawn has no proven overtake order', () => {
  const d = new TrafficEncounters();
  d.sample([0, [row('A', 0), row('B', -20)]]);
  d.sample([2, [row('A', 0), row('B', 20)]]);
  d.sample([4, [row('A', 0), row('B', 200)]]);
  assert.equal(d.events.length, 0);
});
test('same pair can genuinely overtake again later, with reversed roles', () => {
  const d = new TrafficEncounters();
  for (const [i, position] of [-200, -20, 20, 200, 20, -20, -200].entries()) d.sample([i * 2, [row('A', 0), row('B', position)]]);
  assert.deepEqual(d.events.map(e => e.overtaker), ['B', 'A']);
});
test('a sample exactly on alignment does not double count', () => {
  const d = new TrafficEncounters();
  for (const [i, position] of [-100, 0, 0, 100].entries()) d.sample([i * 2, [row('A', position), row('B', 0, -1)]]);
  assert.equal(d.events.length, 1); assert.equal(d.events[0].time, 2);
});
test('midnight is absolute and long/missing samples are rejected', () => {
  const d = new TrafficEncounters();
  d.sample([86399, [row('A', -50), row('B', 50, -1)]]);
  d.sample([86401, [row('A', 50), row('B', -50, -1)]]);
  assert.equal(d.events[0].time, 86400);
  assert.throws(() => d.sample([86405, []]), /Discontinuous/);
});
test('location distinguishes station yard and interstation pass', () => {
  const stations = [{code: 'A', name: 'Alpha', s: 1000, half: 600}, {code: 'B', name: 'Beta', s: 5000, half: 500}];
  assert.equal(locationAt(1400, stations).station, 'A');
  assert.deepEqual(locationAt(3000, stations), {station: '', location: 'Between Alpha and Beta'});
});
test('a train changing line (another chainage axis) cannot fabricate a pass or crossing', () => {
  // The Kottayam line's axis starts 400 km up. A train arriving at Kayamkulam
  // from it jumps from about 512 km to about 100 km of coast chainage.
  const d = new TrafficEncounters();
  d.sample([0, [row('coast', 150000), row('via', 512000)]]);
  d.sample([2, [row('coast', 150050), row('via', 512060)]]);
  d.sample([4, [row('coast', 150100), row('via', 99900)]]);
  d.sample([6, [row('coast', 150150), row('via', 99960)]]);
  d.sample([8, [row('coast', 150200), row('opposing', 512000, -1)]]);
  d.sample([10, [row('coast', 150250), row('opposing', 99000, -1)]]);
  assert.equal(d.events.length, 0);
  // Straddling the junction (head on one axis, tail on the other) is not comparable either.
  const s = new TrafficEncounters();
  s.sample([0, [row('coast', 99000), ['via', 512700, 99950, 512400, 1]]]);
  s.sample([2, [row('coast', 99050), ['via', 100000, 100100, 512500, 1]]]);
  s.sample([4, [row('coast', 99100), row('via', 100300)]]);
  assert.equal(s.events.length, 0);
});
test('trains north of Ernakulam, at negative chainage, are met and passed like any other', () => {
  const d = new TrafficEncounters();
  for (let i = 0; i < 40; i++) d.sample([i * 2, [row('fast', -106000 + i * 60), row('held', -105000), row('opposing', -104500 - i * 50, -1)]]);
  assert.deepEqual(d.events.map(e => e.kind).sort(), ['crossing', 'crossing', 'overtake']);
  assert.equal(d.events.find(e => e.kind === 'overtake').overtaker, 'fast');
});
test('locations between stations stay on one line', () => {
  const stations = [{code: 'NCJ', name: 'Nagercoil Junction', s: 277329, half: 600}, {code: 'TRTR', name: 'Thrippunithura', s: 409130, half: 600}];
  assert.equal(locationAt(402000, stations).location, 'Near Thrippunithura');
});
