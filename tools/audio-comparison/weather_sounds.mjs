// Numbers for weather sounds (docs/weather-sounds.md): the bank's files and recordings of
// the game. Node stdlib only.
//   node tools/audio-comparison/weather_sounds.mjs [--json=<out.json>] [--from=s] [--to=s] [--bands] <file.wav|dir> ...
// For each file: level (RMS dBFS), peak, crest, clipped samples, spectral centroid, the share
// of energy in low/mid/high bands, third-octave levels (with --bands), the 100 ms level's spread
// over time, how many separate impacts a second stand 10 dB over their surroundings (drops,
// ticks: "events/s"), and the first 300 ms against the rest (thunder: crack and rumble).
import fs from 'node:fs';
import path from 'node:path';

function readWav(file) {
  const b = fs.readFileSync(file);
  let p = 12, rate = 0, ch = 1, bits = 16, data = null;
  while (p < b.length - 8) {
    const id = b.toString('ascii', p, p + 4), size = b.readUInt32LE(p + 4);
    if (id === 'fmt ') { ch = b.readUInt16LE(p + 10); rate = b.readUInt32LE(p + 12); bits = b.readUInt16LE(p + 22); }
    if (id === 'data') data = b.subarray(p + 8, p + 8 + Math.min(size, b.length - p - 8));
    p += 8 + size + (size & 1);
  }
  const bytes = bits / 8, n = Math.floor(data.length / bytes / ch);
  const chans = Array.from({ length: ch }, () => new Float64Array(n));
  for (let i = 0; i < n; i++) for (let c = 0; c < ch; c++) {
    const o = (i * ch + c) * bytes;
    chans[c][i] = bits === 16 ? data.readInt16LE(o) / 32768 : data.readFloatLE(o);
  }
  return { rate, chans, n };
}

function fft(re, im) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) { let bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) { let t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; } }
  for (let len = 2; len <= n; len <<= 1) {
    const a = -2 * Math.PI / len, wr = Math.cos(a), wi = Math.sin(a), h = len >> 1;
    for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let k = 0; k < h; k++) {
      const p = i + k, q = p + h, vr = re[q] * cr - im[q] * ci, vi = re[q] * ci + im[q] * cr;
      re[q] = re[p] - vr; im[q] = im[p] - vi; re[p] += vr; im[p] += vi; const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } }
  }
}
const db = (v) => v > 0 ? 10 * Math.log10(v) : -120;
const r1 = (v) => Math.round(v * 10) / 10;

// Power spectrum (Welch, Hann) of x[a..b].
function spectrum(x, rate, a, b, size = 8192) {
  while (size > 256 && size > b - a) size >>= 1;
  const p = new Float64Array(size / 2), w = Float64Array.from({ length: size }, (_, i) => .5 - .5 * Math.cos(2 * Math.PI * i / size));
  let count = 0;
  for (let s = a; s + size <= b; s += size / 2) {
    const re = new Float64Array(size), im = new Float64Array(size);
    for (let i = 0; i < size; i++) re[i] = x[s + i] * w[i];
    fft(re, im);
    for (let k = 0; k < size / 2; k++) p[k] += re[k] * re[k] + im[k] * im[k];
    count++;
  }
  return { p, size, rate, count };
}
function bandShare(sp, lo, hi) {
  let s = 0, t = 0;
  for (let k = 1; k < sp.p.length; k++) { const f = k * sp.rate / sp.size; t += sp.p[k]; if (f >= lo && f < hi) s += sp.p[k]; }
  return t > 0 ? s / t : 0;
}
// IEC 61672 A-weighting (dB) at f.
function aWeight(f) {
  const f2 = f * f, ra = 12194 ** 2 * f2 * f2 / ((f2 + 20.6 ** 2) * Math.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2));
  return 20 * Math.log10(ra) + 2.0;
}
// The A-weighted share of the power: add to the RMS level for an A-weighted level (dBFS(A)).
function aShare(sp) { let a = 0, t = 0; for (let k = 1; k < sp.p.length; k++) { const f = k * sp.rate / sp.size; t += sp.p[k]; a += sp.p[k] * Math.pow(10, aWeight(f) / 10); } return t > 0 ? a / t : 0; }
function centroid(sp) { let a = 0, b = 0; for (let k = 1; k < sp.p.length; k++) { a += k * sp.rate / sp.size * sp.p[k]; b += sp.p[k]; } return b > 0 ? a / b : 0; }
const THIRDS = [31.5, 40, 50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000, 10000, 12500, 16000];
function thirds(sp) {
  let total = 0; for (let k = 1; k < sp.p.length; k++) total += sp.p[k];
  const out = {};
  for (const fc of THIRDS) {
    const lo = fc / Math.pow(2, 1 / 6), hi = fc * Math.pow(2, 1 / 6);
    let s = 0; for (let k = 1; k < sp.p.length; k++) { const f = k * sp.rate / sp.size; if (f >= lo && f < hi) s += sp.p[k]; }
    if (hi < sp.rate / 2) out[fc] = r1(db(s / total));
  }
  return out;
}

function analyse(file, opts) {
  const w = readWav(file);
  const a = Math.max(0, Math.floor((opts.from ?? 0) * w.rate)), b = Math.min(w.n, opts.to !== undefined ? Math.floor(opts.to * w.rate) : w.n);
  const m = new Float64Array(b - a);
  let s = 0, peak = 0, clipped = 0;
  for (let i = a; i < b; i++) {
    let v = 0;
    for (const c of w.chans) { const x = c[i]; s += x * x; peak = Math.max(peak, Math.abs(x)); if (Math.abs(x) >= .999) clipped++; v += x; }
    m[i - a] = v / w.chans.length;
  }
  const n = b - a, rms = Math.sqrt(s / Math.max(1, n * w.chans.length));
  const sp = spectrum(m, w.rate, 0, n);
  // 100 ms levels.
  const step = Math.floor(w.rate / 10), levels = [];
  for (let i = 0; i + step <= n; i += step) { let e = 0; for (let j = i; j < i + step; j++) e += m[j] * m[j]; levels.push(db(e / step)); }
  const sorted = levels.slice().sort((x, y) => x - y), q = (f) => sorted.length ? r1(sorted[Math.floor(f * (sorted.length - 1))]) : null;
  // Impacts: 1 ms envelope peaks 10 dB over the 50 ms median around them, at least 8 ms apart.
  const env = [], e1 = Math.max(1, Math.floor(w.rate / 1000));
  const hp = new Float64Array(n); let prev = 0, y = 0;
  const alpha = Math.exp(-2 * Math.PI * 400 / w.rate);
  for (let i = 0; i < n; i++) { y = alpha * (y + m[i] - prev); prev = m[i]; hp[i] = y; } // above ~400 Hz
  for (let i = 0; i + e1 <= n; i += e1) { let e = 0; for (let j = i; j < i + e1; j++) e += hp[j] * hp[j]; env.push(db(e / e1)); }
  let events = 0, last = -100;
  for (let i = 25; i < env.length - 25; i++) {
    if (env[i] < env[i - 1] || env[i] < env[i + 1] || i - last < 8) continue;
    const around = env.slice(i - 25, i + 25).sort((x, y) => x - y);
    if (env[i] - around[25] >= 10) { events++; last = i; }
  }
  const out = {
    file: path.basename(file), seconds: r1(n / w.rate), rate: w.rate, channels: w.chans.length,
    rms_dbfs: r1(20 * Math.log10(rms || 1e-12)), rms_dbfs_a: r1(20 * Math.log10(rms || 1e-12) + db(aShare(sp))), peak_dbfs: r1(20 * Math.log10(peak || 1e-12)), crest_db: r1(20 * Math.log10((peak || 1e-12) / (rms || 1e-12))), clipped,
    centroid_hz: Math.round(centroid(sp)),
    share_db: { under_200: r1(db(bandShare(sp, 0, 200))), '200_2k': r1(db(bandShare(sp, 200, 2000))), '2k_8k': r1(db(bandShare(sp, 2000, 8000))), over_8k: r1(db(bandShare(sp, 8000, 1e9))) },
    level_100ms: { p10: q(.1), median: q(.5), p90: q(.9), max: q(1) },
    events_per_s: r1(events / (n / w.rate)),
  };
  if (opts.bands) out.thirds_db = thirds(sp);
  // The first 300 ms after the loudest onset against the rest (a thunderclap's crack and roll).
  if (opts.thunder) {
    let first = 0; const thr = Math.pow(10, (out.peak_dbfs - 30) / 20);
    for (let i = 0; i < n; i++) if (Math.abs(m[i]) > thr) { first = i; break; }
    const head = spectrum(m, w.rate, first, Math.min(n, first + Math.floor(.3 * w.rate)), 4096);
    const tail = spectrum(m, w.rate, Math.min(n - 1, first + Math.floor(.3 * w.rate)), n);
    let e0 = 0; for (let i = first; i < Math.min(n, first + .3 * w.rate); i++) e0 += m[i] * m[i];
    let e1s = 0; for (let i = Math.min(n, first + Math.floor(.3 * w.rate)); i < n; i++) e1s += m[i] * m[i];
    const loud = levels.indexOf(Math.max(...levels));
    const top = Math.max(...levels);
    let span = 0; for (const l of levels) if (l > top - 20) span++;
    out.thunder = { onset_s: r1(first / w.rate), crack_centroid_hz: Math.round(centroid(head)), roll_centroid_hz: Math.round(centroid(tail)),
      crack_over_2k_db: r1(db(bandShare(head, 2000, 1e9))), roll_over_2k_db: r1(db(bandShare(tail, 2000, 1e9))),
      crack_share_db: r1(db(e0 / (e0 + e1s))), loudest_100ms_at_s: r1(loud / 10), within_20db_s: r1(span / 10) };
  }
  return out;
}

const args = process.argv.slice(2);
const opts = { bands: args.includes('--bands'), thunder: args.includes('--thunder') };
let jsonOut = '';
const files = [];
for (const a of args) {
  if (a.startsWith('--from=')) opts.from = +a.slice(7);
  else if (a.startsWith('--to=')) opts.to = +a.slice(5);
  else if (a.startsWith('--json=')) jsonOut = a.slice(7);
  else if (a.startsWith('--')) continue;
  else if (fs.statSync(a).isDirectory()) for (const f of fs.readdirSync(a).sort()) { if (f.endsWith('.wav')) files.push(path.join(a, f)); }
  else files.push(a);
}
const results = files.map(f => analyse(f, { ...opts, thunder: opts.thunder || path.basename(f).startsWith('thunder') }));
for (const r of results) {
  console.log(`${r.file.padEnd(26)} ${String(r.seconds).padStart(6)} s  rms ${String(r.rms_dbfs).padStart(6)} (A ${String(r.rms_dbfs_a).padStart(6)})  peak ${String(r.peak_dbfs).padStart(6)}  crest ${String(r.crest_db).padStart(5)}  clip ${r.clipped}  centroid ${String(r.centroid_hz).padStart(5)}  <200 ${r.share_db.under_200} 200-2k ${r.share_db['200_2k']} 2-8k ${r.share_db['2k_8k']} >8k ${r.share_db.over_8k}  100ms p10/med/p90 ${r.level_100ms.p10}/${r.level_100ms.median}/${r.level_100ms.p90}  events/s ${r.events_per_s}` +
    (r.thunder ? `  crack ${r.thunder.crack_centroid_hz} Hz (>2k ${r.thunder.crack_over_2k_db}) roll ${r.thunder.roll_centroid_hz} Hz, crack share ${r.thunder.crack_share_db} dB, -20 dB span ${r.thunder.within_20db_s} s` : ''));
}
if (jsonOut) fs.writeFileSync(jsonOut, JSON.stringify(results, null, 1));
