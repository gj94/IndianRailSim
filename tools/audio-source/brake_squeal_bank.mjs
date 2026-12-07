// Brake squeal bank for game/stopping_audio.gd (7 December 2026). Seeded synthesis, no
// recordings: Node stdlib only.
//
//   node tools/audio-source/brake_squeal_bank.mjs assets/sounds/brake_squeal
//
// Writes seamless 48 kHz mono 16-bit loops of 2^18 frames (5.461 s, the length of the
// curve-squeal bank) and provenance.json with their SHA-256:
//   tread-0..3.wav  (2.47, 1.62, 4.12, 5.90 kHz) cast-iron / composite blocks on an ICF wheel tread: one dominant wheel
//                   mode (a narrow, wandering tone 25-40 dB over its neighbours, as in a
//                   recorded stop) with one or two weaker modes, a little harshness from
//                   the friction's nonlinearity, and the block's grit underneath.
//   disc-0..1.wav   pads on an LHB / Vande Bharat axle disc: mostly a soft pad hiss with a
//                   faint high whistle; the game plays them far quieter.
//
// Shape taken from a recorded stop (BBC Sound Effects 07070203, analysis only, .local):
// tones at 2470 Hz with 1565 and 931 Hz under it, and at 5830-5975 Hz, each wandering
// +-1-2 % and 25-45 dB over the noise around it. The game gates them on and off in
// stick-slip bursts (stopping_audio.gd); the loops themselves are steady.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const RATE = 48000;
const N = 1 << 18;
const T = N / RATE;

function rng(seed) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

function fft(re, im, inverse = false) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) { let bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) { [re[i], re[j]] = [re[j], re[i]]; [im[i], im[j]] = [im[j], im[i]]; } }
  for (let len = 2; len <= n; len <<= 1) {
    const a = (inverse ? 2 : -2) * Math.PI / len, wr = Math.cos(a), wi = Math.sin(a);
    for (let i = 0; i < n; i += len) {
      let cr = 1, ci = 0;
      for (let k = 0; k < len / 2; k++) {
        const p = i + k, q = p + len / 2;
        const vr = re[q] * cr - im[q] * ci, vi = re[q] * ci + im[q] * cr;
        re[q] = re[p] - vr; im[q] = im[p] - vi; re[p] += vr; im[p] += vi;
        const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t;
      }
    }
  }
  if (inverse) for (let i = 0; i < n; i++) { re[i] /= n; im[i] /= n; }
}

// Periodic (loopable) noise shaped in frequency: white noise, a band with soft edges and a
// tilt in dB per octave above `lo`, back to time. Circular, so the loop has no seam.
function shapedNoise(random, lo, hi, tilt = 0, edge = .15) {
  const re = new Float64Array(N), im = new Float64Array(N);
  for (let i = 0; i < N; i++) re[i] = random() * 2 - 1;
  fft(re, im);
  for (let k = 0; k <= N / 2; k++) {
    const f = k * RATE / N;
    let g = 0;
    if (f > lo * (1 - edge) && f < hi * (1 + edge)) {
      g = 1;
      if (f < lo) g = .5 - .5 * Math.cos(Math.PI * (f - lo * (1 - edge)) / (lo * edge));
      if (f > hi) g = .5 + .5 * Math.cos(Math.PI * (f - hi) / (hi * edge));
      if (tilt && f > lo) g *= Math.pow(10, tilt * Math.log2(f / lo) / 20);
    }
    re[k] *= g; im[k] *= g;
    if (k > 0 && k < N / 2) { re[N - k] = re[k]; im[N - k] = -im[k]; }
  }
  fft(re, im, true);
  let s = 0; for (let i = 0; i < N; i++) s += re[i] * re[i];
  const r = Math.sqrt(s / N) || 1;
  return re.map(v => v / r);
}

// A slow random wander, periodic over the loop, peak 1.
function wander(random, hz) {
  const x = shapedNoise(random, .05, hz, 0, .5);
  let m = 0; for (const v of x) m = Math.max(m, Math.abs(v));
  return x.map(v => v / m);
}

// One wheel/disc mode: a tone whose frequency wanders slowly (+-depth) and jitters a little,
// with whole cycles over the loop so it joins up; plus a narrow noise skirt around it.
function mode(random, f, depth, jitter, skirtDb) {
  const slow = wander(random, .6), fast = wander(random, 18);
  const inst = new Float64Array(N);
  let cycles = 0;
  for (let i = 0; i < N; i++) { inst[i] = f * (1 + depth * slow[i] + jitter * fast[i]); cycles += inst[i] / RATE; }
  const scale = Math.round(cycles) / cycles;
  const out = new Float64Array(N);
  let phase = 0;
  for (let i = 0; i < N; i++) { out[i] = Math.sin(phase); phase += 2 * Math.PI * inst[i] * scale / RATE; }
  const skirt = shapedNoise(random, f * .985, f * 1.015, 0, .3);
  const k = Math.pow(10, skirtDb / 20) / Math.SQRT2;
  for (let i = 0; i < N; i++) out[i] += skirt[i] * k;
  return out;
}

// Amplitude roughness inside the loop (the game adds the slower stick-slip bursts).
function roughness(random, hz, depth) {
  const w = wander(random, hz);
  return w.map(v => 1 + depth * v);
}

function variant(spec) {
  const random = rng(spec.seed);
  const out = new Float64Array(N);
  for (const [f, levelDb, depth, jitter] of spec.modes) {
    const m = mode(random, f, depth, jitter, spec.skirtDb ?? -14);
    const a = Math.pow(10, levelDb / 20);
    const am = roughness(random, 9, spec.flutter ?? .18);
    for (let i = 0; i < N; i++) out[i] += a * m[i] * am[i];
  }
  // The friction's nonlinearity: a soft clip of the tones gives their harsh overtones.
  if (spec.drive) { const d = spec.drive, n = Math.tanh(d); for (let i = 0; i < N; i++) out[i] = Math.tanh(d * out[i]) / n; }
  // Grit of the block or pad, chattering at the stick-slip rate.
  const grit = shapedNoise(random, spec.grit[0], spec.grit[1], spec.gritTilt ?? -3);
  const g = Math.pow(10, spec.gritDb / 20);
  const rate = Math.round(spec.chatter * T) / T;
  const phase = random() * Math.PI * 2;
  for (let i = 0; i < N; i++) {
    const c = Math.sin(2 * Math.PI * rate * i / RATE + phase);
    const chatter = .45 + .55 * Math.pow(Math.max(0, c), 2);
    out[i] += g * grit[i] * chatter;
  }
  // Same loudness for every file (-16 dBFS rms); the game sets each family's level.
  let s = 0; for (const v of out) s += v * v;
  const target = Math.pow(10, -16 / 20) / Math.sqrt(s / N);
  let peak = 0;
  for (let i = 0; i < N; i++) { out[i] *= target; peak = Math.max(peak, Math.abs(out[i])); }
  if (peak > .89) for (let i = 0; i < N; i++) out[i] *= .89 / peak;
  return out;
}

// [frequency Hz, level dB, slow wander (fraction), jitter (fraction)]
const BANK = {
  // Cast-iron / composite tread blocks (ICF, locomotives, unit cars).
  'tread-0': { seed: 2470, modes: [[2470, 0, .011, .002], [1565, -9, .009, .0025], [931, -15, .008, .0025]], drive: 1.15, skirtDb: -11, grit: [500, 5000], gritDb: -20, chatter: 19 },
  // 7 Dec 2026 (docs/audio-check): the commonest main tone in recorded stops, the Indian ones
  // included, is 1.2-1.9 kHz, where the bank had none: tread-1 moves there from 3.18 kHz.
  'tread-1': { seed: 1620, modes: [[1620, 0, .012, .0025], [2380, -13, .01, .0025], [990, -17, .009, .0025]], drive: 1.05, skirtDb: -11, grit: [600, 6000], gritDb: -21, chatter: 23 },
  'tread-2': { seed: 4120, modes: [[4120, 0, .01, .002], [2590, -12, .009, .0025], [1380, -18, .008, .0025]], drive: 1.2, skirtDb: -11, grit: [500, 5500], gritDb: -21, chatter: 17 },
  'tread-3': { seed: 5900, modes: [[5900, 0, .013, .0025], [3720, -14, .01, .0025]], drive: 1.0, skirtDb: -11, grit: [700, 7000], gritDb: -20, chatter: 26 },
  // Pads on axle discs (LHB, Vande Bharat): mostly hiss, a faint whistle.
  'disc-0': { seed: 7350, modes: [[7350, -6, .004, .002]], skirtDb: -10, drive: 0, grit: [2200, 10000], gritTilt: -2, gritDb: 0, chatter: 31, flutter: .3 },
  'disc-1': { seed: 6250, modes: [[6250, -8, .004, .002], [1180, -14, .006, .003]], skirtDb: -10, drive: 0, grit: [1800, 9000], gritTilt: -2, gritDb: 0, chatter: 27, flutter: .3 },
};

function wav(samples) {
  const b = Buffer.alloc(44 + samples.length * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + samples.length * 2, 4); b.write('WAVEfmt ', 8);
  b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(RATE, 24);
  b.writeUInt32LE(RATE * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34);
  b.write('data', 36); b.writeUInt32LE(samples.length * 2, 40);
  for (let i = 0; i < samples.length; i++) b.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(samples[i] * 32767))), 44 + i * 2);
  return b;
}

const target = process.argv[2] || 'assets/sounds/brake_squeal';
fs.mkdirSync(target, { recursive: true });
const hashes = {};
for (const [name, spec] of Object.entries(BANK)) {
  const data = wav(variant(spec));
  fs.writeFileSync(path.join(target, name + '.wav'), data);
  hashes[name + '.wav'] = crypto.createHash('sha256').update(data).digest('hex');
  console.log('wrote', name + '.wav');
}
const source = fs.readFileSync(new URL(import.meta.url));
fs.writeFileSync(path.join(target, 'provenance.json'), JSON.stringify({
  source: 'tools/audio-source/brake_squeal_bank.mjs',
  source_sha256: crypto.createHash('sha256').update(source).digest('hex'),
  frames: N, rate: RATE, hashes, bank: BANK,
  method: 'Seeded 48 kHz mono PCM16 synthesis in this project (Node, no dependencies): wandering wheel/disc modes, soft-clipped, over chattering block or pad grit; periodic loops. Not recordings. Mode frequencies and prominence follow a recorded stop analysed locally (BBC 07070203, not shipped).'
}, null, 1));
