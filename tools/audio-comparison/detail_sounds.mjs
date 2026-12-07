// Numbers (and an SVG level trace) for a recording made by tools/capture_detail_sounds.gd:
// each bus's level, peak and clipping, its level over time, the brake squeal's tone, and the
// wheel-flat rhythm. Node stdlib only.
//   node tools/audio-comparison/detail_sounds.mjs <capture base, without .wav> [more bases...]
// Writes <base>-numbers.json and <base>-levels.svg beside each recording.
import fs from 'node:fs';

function readWav(file) {
  const b = fs.readFileSync(file);
  let p = 12, rate = 0, ch = 1, data = null;
  while (p < b.length - 8) {
    const id = b.toString('ascii', p, p + 4), size = b.readUInt32LE(p + 4);
    if (id === 'fmt ') { ch = b.readUInt16LE(p + 10); rate = b.readUInt32LE(p + 12); }
    if (id === 'data') data = b.subarray(p + 8, p + 8 + Math.min(size, b.length - p - 8));
    p += 8 + size + (size & 1);
  }
  const n = Math.floor(data.length / 2 / ch);
  const l = new Float64Array(n), r = new Float64Array(n);
  for (let i = 0; i < n; i++) { l[i] = data.readInt16LE(i * 2 * ch) / 32768; r[i] = ch > 1 ? data.readInt16LE(i * 2 * ch + 2) / 32768 : l[i]; }
  return { rate, l, r, n };
}

function fft(re, im) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) { let bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) { [re[i], re[j]] = [re[j], re[i]]; [im[i], im[j]] = [im[j], im[i]]; } }
  for (let len = 2; len <= n; len <<= 1) {
    const a = -2 * Math.PI / len, wr = Math.cos(a), wi = Math.sin(a);
    for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let k = 0; k < len / 2; k++) {
      const p = i + k, q = p + len / 2, vr = re[q] * cr - im[q] * ci, vi = re[q] * ci + im[q] * cr;
      re[q] = re[p] - vr; im[q] = im[p] - vi; re[p] += vr; im[p] += vi; const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } }
  }
}

const db = (v) => v > 0 ? 20 * Math.log10(v) : -120;
const mono = (w) => { const m = new Float64Array(w.n); for (let i = 0; i < w.n; i++) m[i] = (w.l[i] + w.r[i]) * .5; return m; };
function rms(x, a, b) { let s = 0; for (let i = a; i < b; i++) s += x[i] * x[i]; return Math.sqrt(s / Math.max(1, b - a)); }

function spectrum(x, rate, a, b, size = 8192) {
  const p = new Float64Array(size / 2); let count = 0;
  const w = Float64Array.from({ length: size }, (_, i) => .5 - .5 * Math.cos(2 * Math.PI * i / size));
  for (let s = a; s + size <= b; s += size / 2) {
    const re = new Float64Array(size), im = new Float64Array(size);
    for (let i = 0; i < size; i++) re[i] = x[s + i] * w[i];
    fft(re, im);
    for (let k = 0; k < size / 2; k++) p[k] += re[k] * re[k] + im[k] * im[k];
    count++;
  }
  return { p, rate, size, count };
}

function tone(spec, lo = 800, hi = 12000) {
  const k0 = Math.floor(lo / spec.rate * spec.size), k1 = Math.floor(hi / spec.rate * spec.size);
  let best = 0, bk = k0;
  for (let k = k0; k < k1; k++) if (spec.p[k] > best) { best = spec.p[k]; bk = k; }
  const around = Array.from(spec.p.subarray(Math.max(k0, bk - 200), Math.min(k1, bk + 200))).sort((a, b) => a - b);
  return { hz: Math.round(bk * spec.rate / spec.size), prominence_db: +(10 * Math.log10(best / (around[Math.floor(around.length / 2)] || 1e-30))).toFixed(1) };
}

function thirds(spec) {
  const out = [];
  for (let i = -14; i <= 13; i++) {
    const c = 1000 * Math.pow(2, i / 3); if (c < 40 || c > 16500) continue;
    const lo = c / Math.pow(2, 1 / 6), hi = c * Math.pow(2, 1 / 6); let s = 0;
    for (let k = 1; k < spec.p.length; k++) { const f = k * spec.rate / spec.size; if (f >= lo && f < hi) s += spec.p[k]; }
    out.push([Math.round(c), +(10 * Math.log10(Math.max(s / Math.max(1, spec.count), 1e-20))).toFixed(1)]);
  }
  return out;
}

// Envelope autocorrelation: the strongest repeat between `lo` and `hi` seconds.
function rhythm(x, rate, lo, hi) {
  const hop = Math.round(rate / 1000);
  const env = [];
  for (let i = 0; i + hop <= x.length; i += hop) { let m = 0; for (let j = i; j < i + hop; j++) m = Math.max(m, Math.abs(x[j])); env.push(m); }
  const mean = env.reduce((a, b) => a + b, 0) / env.length;
  const e = env.map(v => v - mean);
  let best = -1, lag = 0;
  const zero = e.reduce((a, v) => a + v * v, 0);
  for (let L = Math.round(lo * 1000); L <= Math.round(hi * 1000); L++) {
    let s = 0; for (let i = 0; i + L < e.length; i++) s += e[i] * e[i + L];
    if (s > best) { best = s; lag = L; }
  }
  return { period_s: lag / 1000, correlation: +(best / zero).toFixed(3) };
}

function svg(base, traces, seconds) {
  const W = 900, H = 320, left = 50, top = 20, w = W - left - 20, h = H - top - 40;
  const colours = { master: '#222', impacts: '#c0392b', rolling: '#7f8c8d', squeal: '#8e44ad', brakesqueal: '#e67e22', buffers: '#2980b9', traction: '#27ae60', brakeair: '#16a085' };
  const y = (v) => top + h * (1 - (Math.max(-60, Math.min(0, v)) + 60) / 60);
  let body = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" font-family="sans-serif" font-size="11">`;
  body += `<rect width="${W}" height="${H}" fill="#fff"/>`;
  for (let d = 0; d >= -60; d -= 10) body += `<line x1="${left}" x2="${left + w}" y1="${y(d)}" y2="${y(d)}" stroke="#ddd"/><text x="5" y="${y(d) + 4}">${d} dB</text>`;
  for (let t = 0; t <= seconds; t += 2) body += `<text x="${left + w * t / seconds - 4}" y="${H - 20}">${t}s</text>`;
  let ly = top + 4;
  for (const [name, values] of Object.entries(traces)) {
    const pts = values.map((v, i) => `${(left + w * i * .1 / seconds).toFixed(1)},${y(v).toFixed(1)}`).join(' ');
    body += `<polyline fill="none" stroke="${colours[name] || '#999'}" stroke-width="${name === 'master' ? 1.6 : 1.1}" points="${pts}"/>`;
    body += `<text x="${left + w - 90}" y="${ly + 8}" fill="${colours[name] || '#999'}">${name}</text>`; ly += 13;
  }
  body += `<text x="${left}" y="${H - 5}">${base.split(/[\\/]/).pop()}: 100 ms rms by bus (dBFS)</text></svg>`;
  fs.writeFileSync(base + '-levels.svg', body);
}

for (const base of process.argv.slice(2)) {
  const info = JSON.parse(fs.readFileSync(base + '.json', 'utf8'));
  const result = { capture: base.split(/[\\/]/).pop(), scene: info.scene, stock: info.stock, view: info.view, model: info.model, buses: {} };
  const traces = {};
  const signals = {};
  for (const bus of ['master', ...info.buses.filter(b => b !== 'master')]) {
    const file = bus === 'master' ? base + '.wav' : `${base}-${bus}.wav`;
    if (!fs.existsSync(file)) continue;
    const w = readWav(file); const x = mono(w); signals[bus] = { x, rate: w.rate };
    let peak = 0, clipped = 0;
    for (let i = 0; i < w.n; i++) { const v = Math.max(Math.abs(w.l[i]), Math.abs(w.r[i])); peak = Math.max(peak, v); if (v >= .999) clipped++; }
    const step = Math.round(w.rate * .1); const levels = [];
    for (let i = 0; i + step <= w.n; i += step) levels.push(+db(rms(x, i, i + step)).toFixed(1));
    traces[bus] = levels;
    let loudest = -120, at = 0;
    for (let i = 0; i + 10 <= levels.length; i++) { const l = 10 * Math.log10(levels.slice(i, i + 10).reduce((a, v) => a + Math.pow(10, v / 10), 0) / 10); if (l > loudest) { loudest = l; at = i / 10; } }
    result.buses[bus] = { seconds: +(w.n / w.rate).toFixed(2), rms_db: +db(rms(x, 0, w.n)).toFixed(1), peak_db: +db(peak).toFixed(1), clipped, loudest_second_db: +loudest.toFixed(1), loudest_at_s: at };
  }
  // The brake squeal's tone over its loudest second, and how long it sang.
  if (signals.brakesqueal && result.buses.brakesqueal.peak_db > -90) {
    const s = signals.brakesqueal, a = Math.round(result.buses.brakesqueal.loudest_at_s * s.rate);
    const spec = spectrum(s.x, s.rate, a, Math.min(s.x.length, a + s.rate));
    result.brake_squeal = { ...tone(spec), third_octaves: thirds(spec),
      sang_s: +(traces.brakesqueal.filter(v => v > result.buses.brakesqueal.loudest_second_db - 20).length / 10).toFixed(1),
      over_master_loudest_db: +(result.buses.brakesqueal.loudest_second_db - result.buses.master.loudest_second_db).toFixed(1) };
    const stopAt = info.timeline.find(r => r.kmh === 0 && r.t > 3);
    if (stopAt) {
      const k = Math.round(stopAt.t * 10);
      result.brake_squeal.level_200ms_before_stop_db = traces.brakesqueal[k - 2];
      result.brake_squeal.level_300ms_after_stop_db = traces.brakesqueal[k + 3];
      const start = traces.brakesqueal.findIndex(v => v > result.buses.brakesqueal.loudest_second_db - 20);
      const row = info.timeline[Math.max(0, Math.min(info.timeline.length - 1, start))];
      result.brake_squeal.audible_from_kmh = row ? row.kmh : null;
    }
  }
  if (info.scene === 'flat' && signals.impacts) {
    const turn = 2 * Math.PI * .4575;
    result.flat = { expected_period_s: +(turn / (info.kmh / 3.6)).toFixed(4), found: rhythm(signals.impacts.x, signals.impacts.rate, .08, .4), strikes: info.flat_strikes, wheels: info.flats.length };
  }
  if (signals.buffers) result.buffer_hits = info.buffer_hits.length;
  result.events = info.events; result.heard = info.heard; result.wings = info.wings;
  fs.writeFileSync(base + '-numbers.json', JSON.stringify(result, null, 1));
  svg(base, traces, info.seconds);
  console.log(JSON.stringify(result, (k, v) => k === 'third_octaves' ? undefined : v));
}
