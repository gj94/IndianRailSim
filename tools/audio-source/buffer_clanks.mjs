// Buffer and coupler knocks for slack running in and out (game/stopping_audio.gd,
// 7 December 2026), made from the BBC clank clips already in the project.
//
//   node tools/audio-source/buffer_clanks.mjs assets/sounds/stopping
//
// Reads assets/sounds/stopping/clank-0..9.wav (BBC Sound Effects 07006097, RemArc licence,
// personal use: docs/assets.md) and writes clank-buffer-0..5.wav (screw coupling and side
// buffers: ICF rakes and locomotives) and clank-buffer-dull-0..2.wav (centre buffer couplers:
// LHB), with provenance in clank-buffer.json. The names keep the "clank-" prefix on purpose:
// tools/push-filtered.sh leaves every assets/sounds/stopping/clank-* file out of the public
// repository, and these are derived from the BBC clips.
//
// Why: the clips as cut on 28 November rang. Coupling goods wagons in an open yard, each
// carries a long steel ring (a narrow peak near 1.25 kHz 15-20 dB over its neighbours for
// half a second), and the user stopped R89 over "ringing slack clanks at a stop". Here each
// clip keeps only its knock: the ringing peaks in its tail are notched out, its treble dies
// away within about 30 ms and its low body within about 70 ms, and later knocks in the clip
// (other wagons) are faded out. Node stdlib only.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

function readWav(file) {
  const b = fs.readFileSync(file);
  let p = 12, rate = 0, bits = 0, ch = 1, data = null;
  while (p < b.length - 8) {
    const id = b.toString('ascii', p, p + 4), size = b.readUInt32LE(p + 4);
    if (id === 'fmt ') { ch = b.readUInt16LE(p + 10); rate = b.readUInt32LE(p + 12); bits = b.readUInt16LE(p + 22); }
    if (id === 'data') data = b.subarray(p + 8, p + 8 + size);
    p += 8 + size + (size & 1);
  }
  if (bits !== 16) throw new Error(file + ': 16-bit PCM expected');
  const n = data.length / 2 / ch, x = new Float64Array(n);
  for (let i = 0; i < n; i++) x[i] = data.readInt16LE(i * 2 * ch) / 32768;
  return { rate, x };
}

function wav(x, rate) {
  const b = Buffer.alloc(44 + x.length * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + x.length * 2, 4); b.write('WAVEfmt ', 8);
  b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(rate, 24);
  b.writeUInt32LE(rate * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34);
  b.write('data', 36); b.writeUInt32LE(x.length * 2, 40);
  for (let i = 0; i < x.length; i++) b.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(x[i] * 32767))), 44 + i * 2);
  return b;
}

// RBJ biquads.
function biquad(x, rate, type, f, q, gainDb = 0) {
  const w = 2 * Math.PI * f / rate, c = Math.cos(w), s = Math.sin(w), a = s / (2 * q), A = Math.pow(10, gainDb / 40);
  let b0, b1, b2, a0, a1, a2;
  if (type === 'notch') { b0 = 1; b1 = -2 * c; b2 = 1; a0 = 1 + a; a1 = -2 * c; a2 = 1 - a; }
  else if (type === 'low') { b0 = (1 - c) / 2; b1 = 1 - c; b2 = (1 - c) / 2; a0 = 1 + a; a1 = -2 * c; a2 = 1 - a; }
  else if (type === 'peak') { b0 = 1 + a * A; b1 = -2 * c; b2 = 1 - a * A; a0 = 1 + a / A; a1 = -2 * c; a2 = 1 - a / A; }
  const y = new Float64Array(x.length);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < x.length; i++) {
    const v = (b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1; x1 = x[i]; y2 = y1; y1 = v; y[i] = v;
  }
  return y;
}

// The strongest narrow peaks of a stretch (Goertzel scan, 10 Hz steps): the ring.
function rings(x, rate, from, to, count) {
  const found = [];
  const level = (f) => {
    const k = 2 * Math.cos(2 * Math.PI * f / rate); let s1 = 0, s2 = 0;
    for (let i = from; i < to; i++) { const w = .5 - .5 * Math.cos(2 * Math.PI * (i - from) / (to - from)); const s = x[i] * w + k * s1 - s2; s2 = s1; s1 = s; }
    return s1 * s1 + s2 * s2 - k * s1 * s2;
  };
  const spectrum = [];
  for (let f = 500; f <= 6000; f += 10) spectrum.push([f, level(f)]);
  for (let i = 3; i < spectrum.length - 3; i++) {
    const v = spectrum[i][1];
    if (v < spectrum[i - 1][1] || v < spectrum[i + 1][1]) continue;
    const around = spectrum.slice(Math.max(0, i - 30), i + 30).map(e => e[1]).sort((a, b) => a - b);
    const prominence = 10 * Math.log10(v / (around[Math.floor(around.length / 2)] || 1e-30));
    if (prominence > 9) found.push({ hz: spectrum[i][0], prominence: +prominence.toFixed(1) });
  }
  found.sort((a, b) => b.prominence - a.prominence);
  return found.slice(0, count);
}

function knock(source, { tauHigh, tauLow, split, lowGainDb, dullHz, seconds }) {
  const { rate, x } = source;
  let peak = 0, at = 0;
  for (let i = 0; i < x.length; i++) if (Math.abs(x[i]) > peak) { peak = Math.abs(x[i]); at = i; }
  const start = Math.max(0, at - Math.round(.006 * rate));
  const n = Math.round(seconds * rate);
  let y = new Float64Array(n);
  for (let i = 0; i < n && start + i < x.length; i++) y[i] = x[start + i];
  const ring = rings(y, rate, Math.round(.08 * rate), Math.min(n, Math.round(.40 * rate)), 3);
  for (const r of ring) y = biquad(y, rate, 'notch', r.hz, 5);
  // Low body and treble, each with its own decay after the knock.
  const low = biquad(biquad(y, rate, 'low', split, .707), rate, 'low', split, .707);
  const hit = at - start;
  const out = new Float64Array(n);
  const lowGain = Math.pow(10, lowGainDb / 20);
  for (let i = 0; i < n; i++) {
    const t = (i - hit) / rate;
    const eh = t < .004 ? 1 : Math.exp(-(t - .004) / tauHigh);
    const el = t < .010 ? 1 : Math.exp(-(t - .010) / tauLow);
    out[i] = (y[i] - low[i]) * eh + low[i] * el * lowGain;
  }
  let result = dullHz ? biquad(biquad(out, rate, 'low', dullHz, .707), rate, 'low', dullHz, .707) : out;
  const fade = Math.round(.03 * rate);
  for (let i = 0; i < fade; i++) result[n - 1 - i] *= i / fade;
  const lead = Math.round(.002 * rate);
  for (let i = 0; i < lead; i++) result[i] *= i / lead;
  let m = 0; for (const v of result) m = Math.max(m, Math.abs(v));
  result = result.map(v => v * .89 / m);
  return { samples: result, rate, ring };
}

const folder = process.argv[2] || 'assets/sounds/stopping';
// Clips with one clear knock (clank-6 and clank-8 have their loudest knock late, after others).
const BRIGHT = [0, 1, 2, 3, 5, 9];
const DULL = [4, 7, 9];
const made = [];
const write = (name, clip, from, settings) => {
  const data = wav(clip.samples, clip.rate);
  fs.writeFileSync(path.join(folder, name), data);
  made.push({ file: name, from, settings, notched_hz: clip.ring.map(r => r.hz), notched_prominence_db: clip.ring.map(r => r.prominence),
    sha256: crypto.createHash('sha256').update(data).digest('hex') });
  console.log('wrote', name, 'notched', clip.ring.map(r => `${r.hz} Hz (${r.prominence} dB)`).join(', '));
};
const BRIGHT_SETTINGS = { tauHigh: .035, tauLow: .085, split: 350, lowGainDb: 3, dullHz: 0, seconds: .36 };
const DULL_SETTINGS = { tauHigh: .022, tauLow: .09, split: 300, lowGainDb: 5, dullHz: 1600, seconds: .36 };
BRIGHT.forEach((k, i) => write(`clank-buffer-${i}.wav`, knock(readWav(path.join(folder, `clank-${k}.wav`)), BRIGHT_SETTINGS), `clank-${k}.wav`, BRIGHT_SETTINGS));
DULL.forEach((k, i) => write(`clank-buffer-dull-${i}.wav`, knock(readWav(path.join(folder, `clank-${k}.wav`)), DULL_SETTINGS), `clank-${k}.wav`, DULL_SETTINGS));
const source = fs.readFileSync(new URL(import.meta.url));
fs.writeFileSync(path.join(folder, 'clank-buffer.json'), JSON.stringify({ source: 'tools/audio-source/buffer_clanks.mjs',
  source_sha256: crypto.createHash('sha256').update(source).digest('hex'),
  licence: 'Derived from BBC Sound Effects 07006097 (RemArc: personal, educational or research use only). Never in the public repository (clank- prefix, tools/push-filtered.sh).',
  files: made }, null, 1));
