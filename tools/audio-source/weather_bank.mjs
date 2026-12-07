// Monsoon weather sound bank for game/weather_audio.gd (night of 7-8 December 2026).
// Seeded synthesis, no recordings, no downloads: Node stdlib only.
//
//   node tools/audio-source/weather_bank.mjs assets/sounds/weather [only-name ...]
//
// Rain is built from many single drop impacts, each a small physical model of what the drop
// hits (a leaf, ballast or soil, standing water, a corrugated metal sheet, a steel cab roof
// seen from inside, the windscreen glass, a coach roof under its ceiling), laid down as a
// Poisson process with a Marshall-Palmer spread of drop sizes, over a band-shaped noise bed
// for the drops too many and too far to tell apart. Beds are seamless loops (grains wrap
// round the end, noise is shaped in the frequency domain, filters run over the loop twice).
//
// Thunder is a tortuous-channel model (after Few 1969 and Ribner & Roy 1982): a lightning
// channel of a few hundred random-walk segments (and branches) from the cloud to the ground,
// each radiating an N-wave mostly at right angles to itself, arriving at the listener at the
// speed of sound, with the air's absorption for each arrival's distance (ISO 9613-1, warm and
// humid) and a slow roll of echoes off the hills. Near strikes give a crack, the ripping of
// the low channel, then a rumble; far ones only a dull, long rumble.
//
// Wipers: a geared motor's whine, the wet blade's swish, the rubber flipping over at each
// end of the stroke, stick-slip squeaks and judder on a drying screen, and the park thunk.
//
// Every file's level, peak and spectral centroid go into provenance.json with its SHA-256.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const RATE = 48000;

// ---------------------------------------------------------------- tools
function rng(seed) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
const uni = (r, a, b) => a + (b - a) * r();
const logUni = (r, a, b) => a * Math.pow(b / a, r());
function gauss(r) { let u = 0; while (u === 0) u = r(); return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * r()); }
// Exponential gaps: a Poisson process of `rate` events a second.
const gap = (r, rate) => -Math.log(1 - r()) / rate;

function fft(re, im, inverse = false) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) { let bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) { let t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; } }
  for (let len = 2; len <= n; len <<= 1) {
    const a = (inverse ? 2 : -2) * Math.PI / len, wr = Math.cos(a), wi = Math.sin(a), half = len >> 1;
    for (let i = 0; i < n; i += len) {
      let cr = 1, ci = 0;
      for (let k = 0; k < half; k++) {
        const p = i + k, q = p + half;
        const vr = re[q] * cr - im[q] * ci, vi = re[q] * ci + im[q] * cr;
        re[q] = re[p] - vr; im[q] = im[p] - vi; re[p] += vr; im[p] += vi;
        const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t;
      }
    }
  }
  if (inverse) for (let i = 0; i < n; i++) { re[i] /= n; im[i] /= n; }
}
const pow2 = (n) => { let p = 1; while (p < n) p <<= 1; return p; };

// Periodic noise of length n (a power of two) with a magnitude curve gain(f): circular, so it
// loops without a seam. Unit RMS.
function shapedNoise(random, n, rate, gain) {
  const re = new Float64Array(n), im = new Float64Array(n);
  for (let i = 0; i < n; i++) re[i] = random() * 2 - 1;
  fft(re, im);
  for (let k = 0; k <= n / 2; k++) {
    const g = k === 0 ? 0 : gain(k * rate / n);
    re[k] *= g; im[k] *= g;
    if (k > 0 && k < n / 2) { re[n - k] = re[k]; im[n - k] = -im[k]; }
  }
  fft(re, im, true);
  return normRms(re);
}
function normRms(x) { let s = 0; for (const v of x) s += v * v; const r = Math.sqrt(s / x.length) || 1; for (let i = 0; i < x.length; i++) x[i] /= r; return x; }
// A band with soft (raised-cosine, one octave) edges and a tilt in dB per octave from `pivot`.
function band(lo, hi, tilt = 0, pivot = 1000) {
  return (f) => {
    let g = 1;
    if (f < lo) g = f < lo / 2 ? 0 : .5 - .5 * Math.cos(Math.PI * (f - lo / 2) / (lo / 2));
    if (f > hi) g = f > hi * 2 ? 0 : .5 + .5 * Math.cos(Math.PI * (f - hi) / hi);
    return g * Math.pow(10, tilt * Math.log2(Math.max(1, f) / pivot) / 20);
  };
}
// A slow periodic wander over a loop of n samples, peak 1.
function wander(random, n, rate, hz) {
  const x = shapedNoise(random, n, rate, band(Math.max(rate / n, .02), hz));
  let m = 0; for (const v of x) m = Math.max(m, Math.abs(v));
  return x.map(v => v / m);
}

// RBJ biquads, run in place; `circular` runs the loop twice so its end joins its start.
function biquad(x, type, f, q, rate, circular = false, gainDb = 0) {
  const w = 2 * Math.PI * Math.min(f, rate * .49) / rate, c = Math.cos(w), s = Math.sin(w), al = s / (2 * q), A = Math.pow(10, gainDb / 40);
  let b0, b1, b2, a0, a1, a2;
  if (type === 'lp') { b0 = (1 - c) / 2; b1 = 1 - c; b2 = b0; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; }
  else if (type === 'hp') { b0 = (1 + c) / 2; b1 = -(1 + c); b2 = b0; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; }
  else if (type === 'bp') { b0 = al; b1 = 0; b2 = -al; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; }
  else if (type === 'peak') { b0 = 1 + al * A; b1 = -2 * c; b2 = 1 - al * A; a0 = 1 + al / A; a1 = -2 * c; a2 = 1 - al / A; }
  b0 /= a0; b1 /= a0; b2 /= a0; a1 /= a0; a2 /= a0;
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  const passes = circular ? 2 : 1;
  for (let p = 0; p < passes; p++) for (let i = 0; i < x.length; i++) {
    const v = x[i], y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1; x1 = v; y2 = y1; y1 = y;
    if (p === passes - 1) x[i] = y;
  }
  return x;
}
// One-pole low-pass (6 dB/oct), in place.
function onePole(x, f, rate, circular = false) {
  const a = Math.exp(-2 * Math.PI * f / rate);
  let y = 0;
  for (let p = 0; p < (circular ? 2 : 1); p++) for (let i = 0; i < x.length; i++) { y = (1 - a) * x[i] + a * y; if (p === (circular ? 1 : 0)) x[i] = y; }
  return x;
}

// Adds a grain into a loop at `at`, wrapping round the end; gains for each channel.
function place(chans, grain, at, gains) {
  const n = chans[0].length;
  for (let c = 0; c < chans.length; c++) {
    const g = gains[c], ch = chans[c];
    if (!g) continue;
    let p = ((at % n) + n) % n;
    for (let i = 0; i < grain.length; i++) { ch[p] += grain[i] * g; if (++p === n) p = 0; }
  }
}
// Equal-power pan, -1 left .. 1 right, with a small spread of level.
const pan = (p) => [Math.cos((p + 1) * Math.PI / 4), Math.sin((p + 1) * Math.PI / 4)];

// A sum of exponentially decaying modes [f, amp, tau (s), chirp], each started by an impulse
// (sine phase), the attack softened by the contact time `width` s (wider = fewer highs). A
// chirp > 0 makes the mode's pitch rise by that fraction as it dies (a bubble's "plink").
function modal(random, rate, modes, width, length) {
  let maxTau = 0; for (const m of modes) maxTau = Math.max(maxTau, m[2]);
  const n = Math.ceil(Math.min(length, maxTau * 7 + width * 4 + .001) * rate), out = new Float64Array(n);
  for (const [f, a, tau, chirp = 0] of modes) {
    if (f >= rate * .47) continue;
    const m = Math.min(n, Math.ceil(tau * 7 * rate));
    if (!chirp) {
      // Recursive damped sine: y[i] = a rr^i sin(i w).
      const w = 2 * Math.PI * f / rate, rr = Math.exp(-1 / (tau * rate)), c2 = 2 * rr * Math.cos(w), r2 = rr * rr;
      let y2 = 0, y1 = a * rr * Math.sin(w);
      if (m > 1) out[1] += y1;
      for (let i = 2; i < m; i++) { const y = c2 * y1 - r2 * y2; out[i] += y; y2 = y1; y1 = y; }
    } else {
      let phase = 0;
      const k = 1 / (tau * rate);
      for (let i = 0; i < m; i++) {
        const fi = f * (1 + chirp * (1 - Math.exp(-i / (tau * .6 * rate))));
        phase += 2 * Math.PI * fi / rate;
        out[i] += a * Math.sin(phase) * Math.exp(-i * k);
      }
    }
  }
  // The contact time: two one-pole low-passes near 0.6/width.
  const fc = .6 / Math.max(width, 1e-6);
  if (fc < rate * .4) { onePole(out, fc, rate); onePole(out, fc, rate); }
  return out;
}
// What an impact of contact time `width` s leaves of a mode at f (the same two poles).
const contact = (f, width) => { const x = f * width / .6; return 1 / (1 + x * x); };

// Many drops on surfaces with fixed modes (sheets, roofs, glass): each panel mode is a
// resonator driven by the train of its drops' impulses (amplitude by drop, mode and contact
// time), so thousands of drops a second cost one filter per mode. Run round the loop twice.
// spec: {rate, panels: [[f, tau]...]..., size(r) mm, amp(r), width(r, d) s, spread, click(r, d) -> grain|null}
function resonant(chans, r, spec) {
  const n = chans[0].length, T = n / RATE, ch = chans.length;
  const events = [];
  for (let t = gap(r, spec.rate); t < T; t += gap(r, spec.rate)) {
    const d = spec.size(r), a = spec.amp(r) * dropAmp(d), p = Math.floor(r() * spec.panels.length);
    const g = ch === 1 ? [1] : pan(uni(r, -1, 1) * (spec.spread ?? 1));
    const w = spec.width(r, d), panel = spec.panels[p];
    events.push({ i: Math.floor(t * RATE), p, g, m: panel.map(([f, , wt = 1]) => a * wt * Math.pow(r(), 1.3) * Math.pow(f / 1000, spec.tilt ?? -.35) * contact(f, w)) });
    const click = spec.click ? spec.click(r, d) : null;
    if (click) place(chans, click, Math.floor(t * RATE), g.map(v => v * a));
  }
  const e = new Float64Array(n);
  for (let p = 0; p < spec.panels.length; p++) spec.panels[p].forEach(([f, tau], k) => {
    const w = 2 * Math.PI * f / RATE, rr = Math.exp(-1 / (tau * RATE)), c2 = 2 * rr * Math.cos(w), r2 = rr * rr, s = Math.sin(w);
    for (let c = 0; c < ch; c++) {
      e.fill(0);
      for (const ev of events) if (ev.p === p) e[ev.i] += ev.m[k] * ev.g[c];
      let y1 = 0, y2 = 0, x1 = 0;
      for (let pass = 0; pass < 2; pass++) for (let i = 0; i < n; i++) {
        // y = rr sin(w) x[i-1] + c2 y1 - r2 y2: an impulse gives rr^i sin(i w).
        const y = rr * s * x1 + c2 * y1 - r2 * y2;
        x1 = e[i]; y2 = y1; y1 = y;
        if (pass === 1) chans[c][i] += y;
      }
    }
  });
}
// A noise burst: attack `att` s, exponential decay `tau` s, through a band-pass at fc.
function burst(random, rate, att, tau, fc, q, length) {
  const n = Math.ceil(length * rate), out = new Float64Array(n);
  const na = Math.max(1, att * rate);
  for (let i = 0; i < n; i++) out[i] = (random() * 2 - 1) * Math.min(1, i / na) * Math.exp(-i / (tau * rate));
  if (fc) biquad(out, 'bp', fc, q, rate);
  return out;
}
const mix = (...parts) => { const n = Math.max(...parts.map(p => p[0].length)); const out = new Float64Array(n); for (const [x, g] of parts) for (let i = 0; i < x.length; i++) out[i] += x[i] * g; return out; };

// Marshall-Palmer drop diameters (mm) for a rain rate (mm/h): N(D) ~ exp(-4.1 R^-0.21 D),
// clipped to 0.5..5.5 mm. Terminal speed (m/s) after Atlas et al. (1973).
function dropSize(r, rateMmH) { const L = 4.1 * Math.pow(rateMmH, -.21); for (;;) { const d = .5 - Math.log(1 - r()) / L; if (d <= 5.5) return d; } }
const fallSpeed = (d) => Math.max(1, 9.65 - 10.3 * Math.exp(-.6 * d));
// A drop's loudness: its kinetic energy goes as D^3 v^2, the sound pressure as its root.
const dropAmp = (d) => Math.pow(d / 2, 1.5) * fallSpeed(d) / fallSpeed(2);

// ---------------------------------------------------------------- drop impacts
// Each returns a mono grain (Float64Array) at RATE for a drop of diameter d (mm).
const Drop = {
  // A leaf: the drop's click, the leaf's own flexing modes (broad Kerala leaves ring lower).
  leaf(r, d, broad = false) {
    const s = d / 2, f1 = (broad ? logUni(r, 260, 700) : logUni(r, 700, 2600)) / Math.pow(s, .25);
    return mix(
      [modal(r, RATE, [[f1, 1, uni(r, .003, .009)], [f1 * uni(r, 1.6, 2.5), .55, uni(r, .002, .005)], [logUni(r, 2600, 7000), .7, uni(r, .0007, .0018)]], uni(r, .00005, .00014) * s, .05), 1],
      [burst(r, RATE, .0001, .0012 * s, logUni(r, 2500, 7000), .9, .02), .5]);
  },
  // Ballast, soil or a road: a bright splat of spray and a little thump, then a few droplets.
  ground(r, d) {
    const s = d / 2, n = Math.ceil(.06 * RATE), out = new Float64Array(n);
    const main = burst(r, RATE, .00015, uni(r, .0015, .004) * s, logUni(r, 2200, 7500), .7, .03);
    for (let i = 0; i < main.length; i++) out[i] += main[i];
    const thump = modal(r, RATE, [[uni(r, 110, 260), .35, .003]], .0006, .02);
    for (let i = 0; i < thump.length; i++) out[i] += thump[i];
    const k = Math.floor(uni(r, 0, 3.99));
    for (let j = 0; j < k; j++) {
      const at = Math.floor(uni(r, .004, .03) * RATE), b = burst(r, RATE, .00005, uni(r, .0003, .0008), logUni(r, 3000, 9000), 1, .005);
      const g = uni(r, .15, .4);
      for (let i = 0; i < b.length && at + i < n; i++) out[at + i] += b[i] * g;
    }
    return out;
  },
  // Standing water: the impact, then (for many drops) the entrained bubble's rising "plink".
  water(r, d) {
    const s = d / 2;
    const parts = [[burst(r, RATE, .00005, .0004, logUni(r, 3000, 10000), .8, .01), .5]];
    const p = d < 1.1 ? .35 : (d > 2.2 ? .6 : .15);
    if (r() < p) {
      const f = d < 1.1 ? logUni(r, 7000, 12000) : (d > 2.2 ? logUni(r, 1000, 5000) : logUni(r, 4000, 8000));
      const tau = Math.min(.018, 1.1 / Math.sqrt(f) * uni(r, .2, .35));
      parts.push([modal(r, RATE, [[f, 1, tau, uni(r, .08, .3)]], .00004, .08), uni(r, .5, 1.1)]);
    }
    if (d > 2.5) parts.push([Drop.ground(r, d * .6), .4]);
    return mix(...parts);
  },
  // The click of a drop on a corrugated metal sheet (the sheet's ring is its panel's modes,
  // laid down by resonant()).
  sheetClick(r, d) { return burst(r, RATE, .00003, .0004 * d / 2, logUni(r, 4000, 9000), .8, .01).map(v => v * .5); },
  // A big drop on a steel roof heard from under it: a short knock, brighter than the drumming.
  roofTick(r, d) { return mix([burst(r, RATE, .00008, uni(r, .0008, .0018) * d / 2, logUni(r, 1200, 4200), .7, .02), .7], [modal(r, RATE, [[uni(r, 400, 900), 1, .004]], .0004, .03), .35]); },
  // On the windscreen: the splat of water spreading over the glass; a big drop also thumps.
  glassSplat(r, d) {
    const parts = [[burst(r, RATE, .00005, uni(r, .0012, .0028) * d / 2, logUni(r, 1800, 6000), .8, .03), .45]];
    if (d > 2.8) parts.push([modal(r, RATE, [[uni(r, 320, 700), 1, .006]], .0003, .04), .5 * (d - 2.8)]);
    return mix(...parts);
  },
};

// Panel types: [frequency Hz, decay s, weight]. Corrugated sheets ring for tens of ms and
// boom faintly low down; the cab roof is stiff and damped; the windscreen is laminated
// (short, bright).
function sheetPanels(r) {
  const panels = [];
  for (let p = 0; p < 6; p++) {
    const modes = [];
    for (let k = 0; k < 9; k++) { const f = logUni(r, 280, 7000); modes.push([f, .075 * Math.pow(f / 300, -.55) * uni(r, .7, 1.3), 1]); }
    modes.push([uni(r, 75, 160), .035, .12]);
    panels.push(modes);
  }
  return panels;
}
function cabPanels(r, lo, hi, tau, count = 4, per = 6) {
  const panels = [];
  for (let p = 0; p < count; p++) {
    const modes = [];
    for (let k = 0; k < per; k++) { const f = logUni(r, lo, hi); modes.push([f, tau * Math.pow(f / lo, -.4) * uni(r, .7, 1.3), 1]); }
    panels.push(modes);
  }
  return panels;
}

// ---------------------------------------------------------------- beds
// A stereo (or mono) loop: n frames, a noise bed of `bedGain` (shaped by `shape`), and grains
// from `rain`: [{rate (per s), make(r) -> grain, amp(r) -> gain, spread}] placed as Poisson
// events with random pans. `am`: a slow loudness wander depth (dB). Returns channels.
function bed(spec) {
  const r = rng(spec.seed), n = spec.frames, ch = spec.mono ? 1 : 2;
  const chans = Array.from({ length: ch }, () => new Float64Array(n));
  for (const layer of spec.layers || []) {
    let t = gap(r, layer.rate);
    const T = n / RATE;
    while (t < T) {
      const grain = layer.make(r);
      const a = layer.amp(r);
      const p = ch === 1 ? [a] : pan(uni(r, -1, 1) * (layer.spread ?? 1)).map(v => v * a);
      place(chans, grain, Math.floor(t * RATE), p);
      t += layer.burst ? layer.burst(r) : gap(r, layer.rate);
    }
  }
  for (const layer of spec.resonant || []) resonant(chans, r, layer);
  if (spec.bed) {
    // Normalise the grains to unit RMS first, so bedGain is the bed against them.
    let s = 0; for (const c of chans) for (const v of c) s += v * v;
    const g = s > 0 ? 1 / Math.sqrt(s / (n * ch)) : 1;
    for (let c = 0; c < ch; c++) {
      const noise = shapedNoise(r, n, RATE, spec.bed);
      for (let i = 0; i < n; i++) chans[c][i] = chans[c][i] * g + noise[i] * spec.bedGain;
    }
  }
  if (spec.post) for (const c of chans) spec.post(c, r);
  if (spec.am) {
    const w = wander(r, n, RATE, spec.amHz ?? .3), w2 = wander(r, n, RATE, spec.amHz ?? .3);
    for (let c = 0; c < ch; c++) for (let i = 0; i < n; i++) {
      const v = c === 0 ? w[i] : .7 * w[i] + .3 * w2[i];
      chans[c][i] *= Math.pow(10, spec.am * v / 20);
    }
  }
  return chans;
}

// ---------------------------------------------------------------- thunder
// ISO 9613-1 air absorption, dB per metre, at 25 C and 85 % relative humidity (a monsoon night),
// interpolated in log-log between octave bands.
const ABS = [[31.5, .00002], [63, .00008], [125, .00028], [250, .0008], [500, .0016], [1000, .0036], [2000, .0081], [4000, .0215], [8000, .068], [16000, .23]];
function absorption(f) {
  if (f <= ABS[0][0]) return ABS[0][1] * f / ABS[0][0];
  for (let i = 1; i < ABS.length; i++) if (f <= ABS[i][0]) {
    const [f0, a0] = ABS[i - 1], [f1, a1] = ABS[i], t = Math.log(f / f0) / Math.log(f1 / f0);
    return Math.exp(Math.log(a0) + t * (Math.log(a1) - Math.log(a0)));
  }
  return ABS[ABS.length - 1][1] * Math.pow(f / 16000, 2);
}

// A lightning channel: random-walk segments from the cloud to the ground (cloud-to-ground) or
// along the cloud (intra-cloud), with branches. Returns [{m: midpoint, u: unit direction, len,
// energy}] in metres, the listener at the origin, z up.
function channel(r, spec) {
  const segs = [];
  const step = 8;
  const walk = (start, dir, length, energy, down, bias) => {
    let p = start.slice(), u = dir.slice();
    for (let s = 0; s < length; s += step) {
      // Tortuosity: about 16 degrees between neighbouring segments (Few 1969).
      for (let k = 0; k < 3; k++) u[k] += gauss(r) * .28;
      for (let k = 0; k < 3; k++) u[k] += bias[k] * .25;
      const l = Math.hypot(...u); u = u.map(v => v / l);
      const q = [p[0] + u[0] * step, p[1] + u[1] * step, p[2] + u[2] * step];
      if (down && q[2] <= 0) { q[2] = 0; }
      const e = energy * (down ? .55 + .45 * Math.exp(-p[2] / 1500) : 1);
      segs.push({ m: [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2, (p[2] + q[2]) / 2], u, len: step, energy: e });
      p = q;
      if (down && p[2] <= 0) break;
    }
    return p;
  };
  const az = uni(r, 0, 2 * Math.PI);
  if (spec.kind === 'ground') {
    // From the ground point at `distance`, the channel rises to the charge at `height`.
    const g = [spec.distance * Math.cos(az), spec.distance * Math.sin(az), 0];
    const top = [g[0] + uni(r, -900, 900), g[1] + uni(r, -900, 900), spec.height];
    // Walk down from the top towards the ground point.
    const toward = (a, b) => { const v = [b[0] - a[0], b[1] - a[1], b[2] - a[2]]; const l = Math.hypot(...v); return v.map(x => x / l); };
    let p = top.slice(), u = toward(top, g);
    for (let guard = 0; guard < 4000 && p[2] > 0; guard++) {
      const bias = toward(p, g);
      for (let k = 0; k < 3; k++) u[k] += gauss(r) * .28 + bias[k] * .35;
      const l = Math.hypot(...u); u = u.map(v => v / l);
      const q = [p[0] + u[0] * step, p[1] + u[1] * step, Math.max(0, p[2] + u[2] * step)];
      // The return stroke is strongest low down; the channel high in the cloud is weaker.
      segs.push({ m: [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2, (p[2] + q[2]) / 2], u, len: step, energy: .5 + .5 * Math.exp(-p[2] / 1200) });
      p = q;
      // Branches leave the channel now and then, downwards and outwards, fading out.
      if (r() < spec.branching && p[2] > 150) {
        const out = [uni(r, -1, 1), uni(r, -1, 1), uni(r, -1.2, -.2)];
        walk(p, out, uni(r, 150, 900) * Math.min(1, p[2] / 1000), uni(r, .2, .45), true, [0, 0, -.3]);
      }
    }
    // The cloud's own horizontal discharges feeding the stroke: long, weaker runs, seen
    // broadside from below, so they roll on after the stroke's own rumble.
    for (let k = 0; k < 2; k++) { const a2 = az + uni(r, -2.5, 2.5); walk(top, [Math.cos(a2), Math.sin(a2), uni(r, -.15, .05)], uni(r, 1500, 4000), uni(r, .4, .6), false, [0, 0, 0]); }
  } else {
    // Intra-cloud: long horizontal channels at cloud height.
    const start = [spec.distance * Math.cos(az), spec.distance * Math.sin(az), spec.height];
    for (let k = 0; k < 3; k++) {
      const a2 = az + uni(r, -2, 2);
      walk(start, [Math.cos(a2), Math.sin(a2), uni(r, -.1, .1)], uni(r, 2000, 6000), uni(r, .5, 1), false, [0, 0, 0]);
    }
  }
  return segs;
}

function thunder(spec) {
  const r = rng(spec.seed), rate = spec.rate, c = 343;
  const segs = channel(r, spec);
  let near = Infinity; for (const s of segs) near = Math.min(near, Math.hypot(...s.m));
  // Room for the echo tail after the last arrival, so the convolution does not wrap round.
  const lead = .03, length = spec.seconds, n = Math.ceil(length * rate), size = pow2(n + Math.ceil(spec.tail.t60 * rate));
  // Arrivals laid down by distance band, each band given its own absorption after.
  const bandWidth = spec.band;
  const bands = new Map();
  for (const s of segs) {
    const d = Math.hypot(...s.m), t = (d - near) / c + lead;
    if (t >= length - .05) continue;
    const toward = s.m.map(v => -v / d);
    const cos = Math.abs(s.u[0] * toward[0] + s.u[1] * toward[1] + s.u[2] * toward[2]);
    const sin2 = Math.max(0, 1 - cos * cos);
    // Mostly broadside: a cylinder's shock goes out at right angles to it.
    const directivity = .08 + .92 * Math.pow(sin2, 2.5);
    const amp = s.energy * directivity * 1000 / d;
    // An N-wave lengthens from a few ms at the channel as it travels (nonlinear spreading);
    // the dominant thunder frequency comes out at about 1/T, 40-120 Hz.
    const T = uni(r, .006, .02) * (spec.tScale ?? 1) * Math.pow(1 + d / 3000, .25) * (.7 + .6 * s.energy);
    const key = Math.floor(d / bandWidth);
    if (!bands.has(key)) bands.set(key, new Float64Array(size));
    const buf = bands.get(key);
    const nWave = (t0, a, dur) => {
      const i0 = Math.floor(t0 * rate), m = Math.max(2, Math.round(dur * rate));
      for (let i = 0; i <= m && i0 + i < size; i++) if (i0 + i >= 0) buf[i0 + i] += a * (1 - 2 * i / m);
    };
    nWave(t, amp, T);
    // The channel's metre-scale kinks and the small branches low down give short N-waves of
    // their own in every direction: close by, the ripping and crackle before the bang.
    const low = spec.micro ? Math.max(0, 1 - s.m[2] / 1100) : 0;
    const count = Math.round(spec.micro * low * (.5 + r()));
    for (let k = 0; k < count; k++)
      nWave(t + uni(r, -.5, .5) * s.len / c, s.energy * (1000 / d) * uni(r, .15, .6), uni(r, .0003, .0015) * Math.pow(1 + d / 3000, .25));
  }
  // Sum the bands through the air's absorption at each band's distance.
  const re = new Float64Array(size), im = new Float64Array(size);
  for (const [key, buf] of bands) {
    const d = (key + .5) * bandWidth;
    const bre = buf, bim = new Float64Array(size);
    fft(bre, bim);
    for (let k = 0; k <= size / 2; k++) {
      const f = k * rate / size, g = Math.pow(10, -absorption(f) * d / 20);
      re[k] += bre[k] * g; im[k] += bim[k] * g;
    }
  }
  for (let k = 1; k < size / 2; k++) { re[size - k] = re[k]; im[size - k] = -im[k]; }
  // The hills and the cloud base: a slow tail of echoes, low and darker than the direct sound
  // (an exponentially decaying, low-passed noise and a few discrete returns, convolved).
  const ir = new Float64Array(size);
  const tail = spec.tail;
  for (let i = 0; i < Math.min(size, tail.t60 * rate); i++) ir[i] = gauss(r) * Math.pow(10, -3 * i / (tail.t60 * rate));
  onePole(ir, tail.lp, rate); onePole(ir, tail.lp, rate);
  let e = 0; for (const v of ir) e += v * v; const k0 = Math.sqrt(tail.level / (e || 1));
  for (let i = 0; i < ir.length; i++) ir[i] *= k0;
  for (const [delay, level] of tail.echoes) { const i = Math.floor(delay * rate); for (let j = 0; j < 40 && i + j < size; j++) ir[i + j] += level * Math.exp(-j / 8) / 3; }
  ir[0] += 1;
  const ire = ir, iim = new Float64Array(size);
  fft(ire, iim);
  for (let k = 0; k < size; k++) { const a = re[k] * ire[k] - im[k] * iim[k], b = re[k] * iim[k] + im[k] * ire[k]; re[k] = a; im[k] = b; }
  fft(re, im, true);
  const out = new Float64Array(n);
  for (let i = 0; i < n; i++) out[i] = re[i];
  // Below about 30 Hz goes (no speaker plays it; it would only take headroom), and the end
  // fades out over its last 2 s.
  biquad(out, 'hp', 32, .7, rate); biquad(out, 'hp', 32, .7, rate);
  const fade = Math.floor(2 * rate);
  for (let i = 0; i < fade; i++) out[n - 1 - i] *= Math.pow(i / fade, 2);
  return { out, near };
}

// ---------------------------------------------------------------- the bank
const L19 = 1 << 19, L18 = 1 << 18, L17 = 1 << 17, L16 = 1 << 16;
const dropsOf = (r, rateMmH) => dropSize(r, rateMmH);

function bank() {
  const shared = rng(7820);
  const SHEETS = sheetPanels(shared);
  // 7 Dec 2026 (docs/audio-check): the roofs reach higher (a drop on the steel overhead is
  // heard as a tick, not only a boom), and the windscreen has many more, more damped panel
  // spots, so every drop does not ring the same partials.
  const CAB = cabPanels(shared, 110, 2600, .022, 6, 8);
  const COACH = cabPanels(shared, 150, 2000, .016, 6, 8);
  const GLASS = cabPanels(shared, 900, 7000, .0016, 16, 6);
  return {
    // Open air, the drops too many to tell apart: a band of noise peaking 2-6 kHz with a
    // crackle of countless small drops on leaves, ground and water in it.
    'rain-hiss': () => bed({
      seed: 101, frames: L19, am: 1.5, amHz: .25,
      layers: [
        { rate: 1500, make: r => Drop.leaf(r, dropsOf(r, 40)), amp: r => dropAmp(2) * uni(r, .2, 1) },
        { rate: 900, make: r => Drop.ground(r, dropsOf(r, 40)), amp: r => uni(r, .2, 1) },
        { rate: 450, make: r => Drop.water(r, dropsOf(r, 40)), amp: r => uni(r, .2, 1) },
      ],
      bed: (f) => band(180, 7000, 0)(f) * Math.pow(Math.min(f, 2500) / 2500, 1) * Math.pow(10, -4 * Math.max(0, Math.log2(f / 6000)) / 20),
      bedGain: 1.2,
      post: (c) => biquad(c, 'hp', 120, .7, RATE, true),
    }),
    // Drops near you, one by one: light rain at night in leaves (some broad banana and
    // coconut leaves), on ballast and earth, and drips from the trees, near and far.
    'rain-drops': () => bed({
      seed: 202, frames: L19, am: 1, amHz: .2,
      layers: [
        { rate: 26, make: r => { const d = dropsOf(r, 4); const g = Drop.leaf(r, d); return distant(r, g); }, amp: r => dropAmp(2) * uni(r, .5, 1.2) },
        { rate: 8, make: r => distant(r, Drop.leaf(r, uni(r, 2.5, 5), true)), amp: r => uni(r, .6, 1.3) },
        { rate: 16, make: r => distant(r, Drop.ground(r, dropsOf(r, 4))), amp: r => uni(r, .4, 1) },
        // Drips off the trees: big drops, in clusters.
        { rate: 5, make: r => distant(r, r() < .5 ? Drop.leaf(r, uni(r, 4, 5.5), true) : Drop.water(r, uni(r, 4, 5.5))), amp: r => uni(r, .7, 1.4),
          burst: r => r() < .6 ? uni(r, .15, .6) : gap(r, 1.2) },
      ],
      bed: band(400, 8000, -2), bedGain: .12,
      post: (c) => biquad(c, 'hp', 90, .7, RATE, true),
    }),
    // Drops into puddles and the water on the platform and in the cess: plinks and bubbles.
    'rain-puddles': () => bed({
      seed: 303, frames: L18, am: 1, amHz: .3,
      layers: [
        { rate: 70, make: r => distant(r, Drop.water(r, dropsOf(r, 10))), amp: r => dropAmp(2) * uni(r, .3, 1) },
        { rate: 10, make: r => distant(r, Drop.water(r, uni(r, 2.5, 5))), amp: r => uni(r, .5, 1.2) },
      ],
      bed: band(500, 9000, -1), bedGain: .15,
      post: (c) => biquad(c, 'hp', 150, .7, RATE, true),
    }),
    // Under a shed in a downpour: the corrugated sheets overhead roar, each drop a hard tick
    // and a short metallic ring, thousands a second, over the sheets' own drumming.
    'canopy-drum': () => bed({
      seed: 404, frames: L19, am: 1.2, amHz: .3,
      resonant: [{ rate: 2600, panels: SHEETS, size: r => dropsOf(r, 50), amp: r => uni(r, .15, 1), width: (r, d) => uni(r, .00006, .00015) * d / 2, tilt: -.1, click: Drop.sheetClick }],
      bed: (f) => band(150, 6000, -1.5)(f) * (1 + 1.5 * Math.exp(-Math.pow(Math.log2(f / 130), 2) / .3)), bedGain: .55,
      post: (c) => { biquad(c, 'hp', 60, .7, RATE, true); biquad(c, 'peak', 2400, .9, RATE, true, 3); },
    }),
    // Light rain on the same sheets: single pings you can count.
    'canopy-drops': () => bed({
      seed: 505, frames: L18, am: 1, amHz: .25,
      resonant: [
        { rate: 32, panels: SHEETS, size: r => dropsOf(r, 4), amp: r => uni(r, .3, 1.2), width: (r, d) => uni(r, .00006, .00015) * d / 2, tilt: -.1, click: Drop.sheetClick },
        { rate: 6, panels: SHEETS, size: r => uni(r, 3.5, 5), amp: r => uni(r, .5, 1), width: (r, d) => uni(r, .00006, .00015) * d / 2, tilt: -.1, click: Drop.sheetClick },
      ],
      bed: band(300, 6000, -2), bedGain: .08,
      post: (c) => biquad(c, 'hp', 70, .7, RATE, true),
    }),
    // After the rain: the trees go on dripping, big drops now and then onto leaves, water and
    // earth, near and far.
    'rain-drips': () => bed({
      seed: 1515, frames: L18, am: 1, amHz: .15,
      layers: [
        { rate: 2.5, make: r => distant(r, Drop.leaf(r, uni(r, 3.5, 5.5), true)), amp: r => uni(r, .6, 1.3), burst: r => r() < .5 ? uni(r, .3, 1.2) : gap(r, 1.5) },
        { rate: 2, make: r => distant(r, Drop.water(r, uni(r, 3.5, 5.5))), amp: r => uni(r, .5, 1.2) },
        { rate: 1.5, make: r => distant(r, Drop.ground(r, uni(r, 3, 5))), amp: r => uni(r, .4, 1) },
      ],
      bed: band(500, 6000, -3), bedGain: .03,
      post: (c) => biquad(c, 'hp', 90, .7, RATE, true),
    }),
    // ...and the shed's edge drips in a row, each point at its own pace, onto the platform
    // edge, the ballast and the puddles under it. Mono (the game places it on the drip line).
    'eave-drips': () => bed({
      seed: 1616, frames: L18, mono: true,
      layers: [.7, .9, 1.1, 1.3, 1.6, 1.9, 2.3, 2.8].map(period => ({
        rate: 1 / period, burst: r => period * uni(r, .85, 1.15), spread: 0,
        make: r => r() < .5 ? Drop.water(r, uni(r, 4, 5.5)) : lowSplash(r, uni(r, 4, 5.5)), amp: r => uni(r, .6, 1.1) })),
      bed: band(400, 5000, -3), bedGain: .02,
      post: (c) => biquad(c, 'hp', 120, .7, RATE, true),
    }),
    // Water pouring off the sheets' ends onto the platform edge and the ballast: a row of
    // streams breaking into big drops, splashing, gurgling. Mono (the game places it).
    'canopy-runoff': () => bed({
      seed: 606, frames: L18, mono: true, am: 2, amHz: 1.5,
      layers: Array.from({ length: 10 }, (_, k) => ({
        rate: 18 + k * 5,
        make: r => r() < .3 ? Drop.water(r, uni(r, 3, 5.5)) : lowSplash(r, uni(r, 3, 5.5)),
        amp: r => uni(r, .4, 1.1), spread: 0 })),
      bed: (f) => band(250, 3000, -2)(f), bedGain: .5,
      post: (c, r) => { const w = wander(r, c.length, RATE, 14); for (let i = 0; i < c.length; i++) c[i] *= 1 + .25 * w[i]; biquad(c, 'hp', 120, .7, RATE, true); },
    }),
    // Inside the cab: rain drumming on the steel roof over the insulation and the ceiling.
    'cab-roof': () => bed({
      seed: 707, frames: L18, am: 1.5, amHz: .3,
      resonant: [{ rate: 1800, panels: CAB, size: r => dropsOf(r, 40), amp: r => uni(r, .2, 1), width: (r, d) => uni(r, .0003, .0007) * d / 2, tilt: -.4, spread: .6 },
        // ...and the big drops one by one: knocks you can count overhead.
        { rate: 9, panels: CAB, size: r => uni(r, 3, 5), amp: r => uni(r, .6, 1.25), width: (r, d) => uni(r, .00012, .0003), tilt: -.2, spread: .7, click: Drop.roofTick }],
      bed: band(70, 1600, -3, 200), bedGain: .55,
      post: (c) => { onePole(c, 5200, RATE, true); biquad(c, 'hp', 45, .7, RATE, true); },
    }),
    // Drops striking the windscreen, heard from inside: ticks you can count (standing, or
    // light rain), and a dense spatter (driving into heavy rain).
    'cab-glass': () => bed({
      seed: 808, frames: L18, am: 1, amHz: .4,
      resonant: [{ rate: 22, panels: GLASS, size: r => dropsOf(r, 6), amp: r => uni(r, .3, 1.1), width: (r, d) => uni(r, .00004, .0001), tilt: 0, spread: .5, click: Drop.glassSplat },
        // The fine spray and the drops too small to count, so the ticks stand over a wet wash
        // (about 10-15 dB, as rain on a windscreen recorded from inside), not over silence.
        { rate: 180, panels: GLASS, size: r => dropsOf(r, 6), amp: r => uni(r, .04, .2), width: (r, d) => uni(r, .00004, .0001), tilt: 0, spread: .9 }],
      bed: band(600, 7000, -3), bedGain: .35,
      post: (c) => biquad(c, 'hp', 200, .7, RATE, true),
    }),
    'cab-glass-dense': () => bed({
      seed: 909, frames: L18, am: 1.5, amHz: .6,
      resonant: [{ rate: 320, panels: GLASS, size: r => dropsOf(r, 30), amp: r => uni(r, .2, 1), width: (r, d) => uni(r, .00004, .0001), tilt: 0, spread: .5, click: Drop.glassSplat }],
      bed: band(1200, 8000, -2), bedGain: .45,
      post: (c) => biquad(c, 'hp', 250, .7, RATE, true),
    }),
    // In a coach: the roof's patter muffled by its insulation and the false ceiling.
    'coach-roof': () => bed({
      seed: 1010, frames: L18, am: 1.5, amHz: .3,
      resonant: [{ rate: 1400, panels: COACH, size: r => dropsOf(r, 40), amp: r => uni(r, .2, 1), width: (r, d) => uni(r, .0004, .0009) * d / 2, tilt: -.45, spread: .9 },
        // The bigger drops still knock through the ceiling now and then, softer than in the cab.
        { rate: 5, panels: COACH, size: r => uni(r, 3, 5), amp: r => uni(r, .5, 1.1), width: (r, d) => uni(r, .0002, .0005), tilt: -.3, spread: .9, click: Drop.roofTick }],
      bed: band(80, 1400, -3, 200), bedGain: .55,
      post: (c) => { onePole(c, 3400, RATE, true); onePole(c, 6000, RATE, true); biquad(c, 'hp', 60, .7, RATE, true); },
    }),
    // Wind: the low roar of air over the land and round buildings and trains...
    'wind-roar': () => bed({
      seed: 1111, frames: L18, am: 5, amHz: .5,
      bed: band(30, 380, -4, 60), bedGain: 1,
      post: (c, r) => { addWhistle(c, r, 540, .05); addWhistle(c, r, 860, .03); biquad(c, 'hp', 22, .7, RATE, true); },
    }),
    // ...and the rustle and thrash of palm fronds, leaves and wires in it.
    'wind-rustle': () => bed({
      seed: 1212, frames: L18, am: 6, amHz: .8,
      layers: [
        { rate: 500, make: r => frond(r), amp: r => uni(r, .2, 1) },
      ],
      bed: band(500, 7000, -3, 1200), bedGain: .8,
      post: (c) => biquad(c, 'hp', 300, .7, RATE, true),
    }),
    // Wheels on wet rail: the water film squeezed out and flung off the treads, a fine sizzle.
    'wheel-hiss': () => bed({
      seed: 1313, frames: L17, mono: true, am: 1.5, amHz: 3,
      layers: [{ rate: 2500, make: r => burst(r, RATE, .00003, uni(r, .0002, .0007), logUni(r, 2500, 9000), 1, .004), amp: r => uni(r, .1, 1), spread: 0 }],
      bed: band(1500, 8000, -2, 3000), bedGain: 1,
      post: (c) => biquad(c, 'hp', 800, .7, RATE, true),
    }),
    // Spray thrown off the wheels and out of the four-foot at speed: a splashing wash.
    'spray-wash': () => bed({
      seed: 1414, frames: L18, mono: true, am: 3, amHz: 4,
      layers: [{ rate: 700, make: r => Drop.ground(r, dropsOf(r, 30)), amp: r => uni(r, .2, 1), spread: 0 }],
      bed: band(350, 7000, -2.5, 1000), bedGain: .9,
      post: (c) => biquad(c, 'hp', 200, .7, RATE, true),
    }),
  };
}

// A drop somewhere between 1 and 15 m away: farther ones quieter (by the game's own level, set
// in `amp`) and duller (the air, the foliage between). Here only the dulling.
function distant(r, grain) {
  const d = logUni(r, 1, 15);
  if (d > 2) onePole(grain, 16000 / Math.pow(d / 2, .9), RATE);
  const g = 2 / Math.max(2, d);
  for (let i = 0; i < grain.length; i++) grain[i] *= g;
  return grain;
}
// A stream's drop landing on a wet platform: duller and fatter than a raindrop's splat.
function lowSplash(r, d) {
  const g = Drop.ground(r, d);
  onePole(g, logUni(r, 1500, 4000), RATE);
  const thump = modal(r, RATE, [[uni(r, 140, 380), .6, .006]], .0008, .03);
  for (let i = 0; i < Math.min(g.length, thump.length); i++) g[i] += thump[i];
  return g;
}
// A frond or leaf slapping in the wind: a soft broadband click with a papery rattle.
function frond(r) {
  const out = burst(r, RATE, .0003, uni(r, .002, .008), logUni(r, 1800, 6000), .6, .04);
  const k = Math.floor(uni(r, 0, 4));
  for (let j = 0; j < k; j++) { const at = Math.floor(uni(r, .002, .02) * RATE); const b = burst(r, RATE, .0001, .0015, logUni(r, 2500, 7000), .8, .01); for (let i = 0; i < b.length && at + i < out.length; i++) out[at + i] += b[i] * .5; }
  return out;
}
// A faint whistle round an edge: a narrow band of noise whose centre wanders slowly and whose
// level comes and goes, added to a loop at `level` of its RMS.
function addWhistle(c, r, f, level) {
  const n = c.length, w = wander(r, n, RATE, .15), a = wander(r, n, RATE, .4);
  const tone = new Float64Array(n);
  let phase = 0, cycles = 0;
  for (let i = 0; i < n; i++) cycles += f * (1 + .12 * w[i]) / RATE;
  const scale = Math.round(cycles) / cycles;
  for (let i = 0; i < n; i++) { phase += 2 * Math.PI * f * (1 + .12 * w[i]) * scale / RATE; tone[i] = Math.sin(phase) * Math.max(0, a[i]) ** 2; }
  let s = 0; for (const v of c) s += v * v; const rms = Math.sqrt(s / n);
  let t = 0; for (const v of tone) t += v * v; const trms = Math.sqrt(t / n) || 1;
  for (let i = 0; i < n; i++) c[i] += tone[i] * level * rms / trms;
}

// ---------------------------------------------------------------- the night's chorus
// Frogs and crickets of a Kerala monsoon night, in the paddies, ditches and trees by the line:
// Indian bullfrogs' deep pulsed croaks in bouts, tree frogs' tonal "tak" in short runs, narrow-
// mouthed frogs' rasping "craak", and crickets' chirped trills over a far katydid hiss. Each
// caller has its own place (1-60 m: level, dulling, pan) and rhythm; a stereo loop.
function chorus() {
  const r = rng(1717), n = L19, T = n / RATE;
  const chans = [new Float64Array(n), new Float64Array(n)];
  const caller = (distance, level = 1) => { const p = pan(uni(r, -1, 1)); const g = level * 8 / Math.max(8, distance); return { gains: p.map(v => v * g), lp: 16000 / Math.max(1, distance / 6) }; };
  const put = (grain, at, who) => { if (who.lp < 15000) onePole(grain, who.lp, RATE); place(chans, grain, Math.floor(at * RATE), who.gains); };
  // Bullfrogs: pulses at 60-90 Hz through two formants, 0.3-0.5 s calls, in bouts.
  for (let k = 0; k < 6; k++) {
    const who = caller(logUni(r, 10, 60), .8), f1 = uni(r, 330, 480), f2 = uni(r, 900, 1300), rate0 = uni(r, 60, 90);
    let t = uni(r, 0, T);
    for (let bout = 0; bout < 3; bout++) {
      const calls = Math.floor(uni(r, 3, 8));
      for (let c = 0; c < calls; c++) {
        const len = uni(r, .28, .5), m = Math.ceil(len * RATE), g = new Float64Array(m);
        let pt = 0;
        while (pt < len) {
          const pulse = modal(r, RATE, [[f1, 1, .006], [f2, .5, .003], [f1 * 2.1, .25, .002]], .0008, .03);
          const a = Math.min(1, pt / .04) * Math.min(1, (len - pt) / .08);
          const i0 = Math.floor(pt * RATE);
          for (let i = 0; i < pulse.length && i0 + i < m; i++) g[i0 + i] += pulse[i] * a;
          pt += 1 / (rate0 * (1 - .15 * pt / len));
        }
        put(g, t, who); t += len + uni(r, .7, 1.4);
      }
      t += uni(r, 2.5, 6);
    }
  }
  // Croakers in the wet fields (7 Dec 2026, docs/audio-check: a recording of frogs croaking
  // after rain in Kerala is dominated by calls on a 0.6-0.8 kHz carrier, about 1.7 a second):
  // 0.22-0.36 s calls, a little pulsed, gliding down 3 %. The loop is only 10.9 s, so one near
  // frog calls through most of it and three farther ones in short bouts: the calls come and go
  // with gaps between them, as in the recording (nine callers in long bouts made a drone).
  for (let k = 0; k < 4; k++) {
    const near = k === 0;
    const who = caller(near ? uni(r, 6, 10) : logUni(r, 14, 45), 1.3), f = uni(r, 600, 820), every = 1 / uni(r, 1.5, 2.0), pulse = uni(r, 25, 45);
    const t0 = uni(r, 0, T), span = near ? uni(r, 6, 7.5) : uni(r, 2, 4);
    for (let t = t0; t < t0 + span; t += every * uni(r, .85, 1.15)) {
      const len = uni(r, .22, .36), m = Math.ceil(len * RATE), g = new Float64Array(m);
      let phase = 0;
      for (let i = 0; i < m; i++) {
        const x = i / m, fi = f * (1 - .03 * x);
        phase += 2 * Math.PI * fi / RATE;
        const env = Math.min(1, i / (.02 * RATE)) * Math.pow(1 - x, .6);
        const am = 1 - .45 * (.5 + .5 * Math.cos(2 * Math.PI * pulse * i / RATE));
        g[i] = (Math.sin(phase) + .45 * Math.sin(2 * phase) + .2 * Math.sin(3 * phase)) * env * am;
      }
      put(g, t, who);
    }
  }
  // Tree frogs: a tonal "tak" (1.8-2.6 kHz, 20 ms), 3-10 in a run at 4-8 a second.
  for (let k = 0; k < 10; k++) {
    const who = caller(logUni(r, 4, 40), 1.6), f = uni(r, 1800, 2600), gapT = 1 / uni(r, 4, 8);
    let t = uni(r, 0, T);
    for (let run = 0; run < 4; run++) {
      const count = Math.floor(uni(r, 3, 10));
      for (let c = 0; c < count; c++) { put(modal(r, RATE, [[f * uni(r, .98, 1.02), 1, .005], [f * 2.02, .3, .003]], .0015, .05), t, who); t += gapT * uni(r, .9, 1.1); }
      t += uni(r, 1.5, 5);
    }
  }
  // Narrow-mouthed frogs: a rasp (2.5-3.2 kHz pulsed at 100-150 Hz), 0.2-0.4 s, every 0.6-1.2 s.
  for (let k = 0; k < 5; k++) {
    const who = caller(logUni(r, 5, 45), .35), f = uni(r, 2500, 3200), pr = uni(r, 100, 150), every = uni(r, .6, 1.2);
    for (let t = uni(r, 0, 2); t < T; t += every * uni(r, .9, 1.15)) {
      if (r() < .25) { t += uni(r, 1, 4); continue; }
      const len = uni(r, .2, .4), m = Math.ceil(len * RATE), g = new Float64Array(m);
      for (let pt = 0; pt < len; pt += 1 / pr) {
        const pulse = modal(r, RATE, [[f, 1, .002], [f * 1.5, .4, .0015]], .0003, .015);
        const a = Math.sin(Math.PI * pt / len), i0 = Math.floor(pt * RATE);
        for (let i = 0; i < pulse.length && i0 + i < m; i++) g[i0 + i] += pulse[i] * a;
      }
      put(g, t, who);
    }
  }
  // Crickets: chirps of 3-5 syllables (30 a second) on a 4.5-5.5 kHz carrier, 2-3 chirps a second.
  for (let k = 0; k < 6; k++) {
    const who = caller(logUni(r, 3, 30), 3.5), f = uni(r, 4500, 5500), cr = uni(r, 2, 3), syl = Math.floor(uni(r, 3, 6));
    for (let t = uni(r, 0, .5); t < T; t += 1 / cr * uni(r, .95, 1.05))
      for (let s2 = 0; s2 < syl; s2++) put(modal(r, RATE, [[f, 1, .006]], .002, .03), t + s2 / 30, who);
  }
  // Far katydids and the rest: a soft band of noise.
  let e = 0; for (const c of chans) for (const v of c) e += v * v;
  const g = 1 / Math.sqrt(e / (2 * n));
  for (let c = 0; c < 2; c++) { const noise = shapedNoise(r, n, RATE, band(5500, 9000, -2, 6000)); for (let i = 0; i < n; i++) chans[c][i] = chans[c][i] * g + noise[i] * .12; }
  for (const c of chans) { biquad(c, 'hp', 240, .7, RATE, true); biquad(c, 'hp', 240, .7, RATE, true); }
  return chans;
}

// ---------------------------------------------------------------- wipers
function wipers() {
  const out = {};
  const r = rng(4242);
  // The geared motor: commutator whine, the worm gear's mesh, brush noise; a periodic loop.
  {
    const n = L16, x = new Float64Array(n), bin = RATE / n;
    const tone = (f, a, m = 0, fm = 0) => { const k = Math.round(f / bin) * bin; const km = Math.round(fm / bin) * bin; for (let i = 0; i < n; i++) x[i] += a * Math.sin(2 * Math.PI * k * i / RATE) * (1 + m * Math.sin(2 * Math.PI * km * i / RATE)); };
    tone(432, 1, .25, 23); tone(864, .45, .25, 23); tone(1296, .22); tone(1728, .1); tone(2592, .05);
    tone(144, .5, .4, 23); tone(288, .3); tone(23, .15);
    const brush = shapedNoise(r, n, RATE, band(1500, 7000, -3, 2000));
    for (let i = 0; i < n; i++) x[i] += brush[i] * .12;
    out['wiper-motor'] = [x];
  }
  // The blade sliding over a wet screen: a soft, wet hiss with water squeezed ahead of it.
  out['wiper-swish'] = bed({
    seed: 4343, frames: L17, mono: true, am: 1.5, amHz: 6,
    layers: [{ rate: 2500, make: r => burst(r, RATE, .0001, uni(r, .0004, .0015), logUni(r, 1500, 6000), 1.2, .008), amp: r => uni(r, .1, 1), spread: 0 }],
    bed: (f) => band(500, 6000, -3, 2000)(f) * (1 + 1.2 * Math.exp(-Math.pow(Math.log2(f / 2000), 2) / .5)), bedGain: 1,
    post: (c) => biquad(c, 'hp', 300, .7, RATE, true),
  });
  // The rubber lip flipping over as the blade turns at each end of its stroke.
  for (let v = 0; v < 3; v++) {
    const rr = rng(4400 + v);
    const g = mix([modal(rr, RATE, [[uni(rr, 300, 450), 1, .012], [uni(rr, 900, 1300), .5, .006], [uni(rr, 2400, 3600), .25, .002]], .0004, .12), 1],
      [burst(rr, RATE, .0002, .003, 2200, .8, .03), .3]);
    out['wiper-flip-' + v] = [g];
  }
  // Stick-slip on a drying screen: two squeaks (a rubbery tone gliding up or down) and two
  // judders (the blade chattering across the glass).
  for (let v = 0; v < 4; v++) {
    const rr = rng(4500 + v), judder = v >= 2;
    const len = uni(rr, .16, .32), n = Math.ceil(len * RATE), x = new Float64Array(n);
    if (!judder) {
      const f0 = uni(rr, 700, 1300), glide = uni(rr, -.25, .25);
      let phase = 0;
      for (let i = 0; i < n; i++) {
        const t = i / n, f = f0 * (1 + glide * t) * (1 + .02 * Math.sin(2 * Math.PI * 31 * i / RATE));
        phase += 2 * Math.PI * f / RATE;
        let s = 0; for (let h = 1; h <= 7; h++) s += Math.sin(h * phase) / Math.pow(h, 1.3);
        x[i] = s * Math.min(1, i / (.02 * RATE)) * Math.min(1, (n - i) / (.04 * RATE)) * (.75 + .25 * Math.sin(2 * Math.PI * uni(rr, 40, 60) * i / RATE));
      }
      biquad(x, 'peak', f0 * 2.2, 2, RATE, false, 6);
    } else {
      const rate = uni(rr, 38, 65);
      let t = 0;
      while (t < len - .02) {
        const k = modal(rr, RATE, [[uni(rr, 900, 1500), 1, .004], [uni(rr, 2400, 3500), .5, .002]], .0002, .02);
        const at = Math.floor(t * RATE), a = Math.min(1, t / .04) * Math.min(1, (len - t) / .06) * uni(rr, .6, 1);
        for (let i = 0; i < k.length && at + i < n; i++) x[at + i] += k[i] * a;
        t += 1 / rate * uni(rr, .85, 1.15);
      }
    }
    out['wiper-squeak-' + v] = [x];
  }
  // Parking: the arm comes to rest against its stop and the motor's park switch cuts out.
  for (let v = 0; v < 2; v++) {
    const rr = rng(4600 + v);
    const thunk = modal(rr, RATE, [[uni(rr, 95, 125), 1, .05], [uni(rr, 210, 260), .6, .025], [uni(rr, 600, 800), .3, .01], [uni(rr, 1800, 2400), .2, .004]], .0015, .35);
    const n = thunk.length, run = new Float64Array(n);
    let phase = 0;
    for (let i = 0; i < Math.min(n, .09 * RATE); i++) { const f = 432 * (1 - i / (.09 * RATE) * .7); phase += 2 * Math.PI * f / RATE; run[i] = Math.sin(phase) * (1 - i / (.09 * RATE)) * .25; }
    out['wiper-park-' + v] = [mix([thunk, 1], [run, 1], [burst(rr, RATE, .00005, .0015, 3000, 1, .02), .25])];
  }
  return out;
}

// ---------------------------------------------------------------- thunder bank
// Near: a cloud-to-ground strike 350-1100 m away (a crack, the ripping of the low channel, the
// rumble). Far: 3.5-11 km, cloud-to-ground or within the cloud (a long, low, dull roll).
// 7 Dec 2026 (docs/audio-check): against recordings the bank was nearly all under 100 Hz and
// its crack weak; shorter N-waves (tScale), twice the low channel's crackle (micro) and a
// less dark echo tail (lp) move the near bank's centroid up to the recordings' lower end.
const THUNDER = {
  'thunder-near-0': { seed: 9001, aDb: -32.8, tScale: .62, kind: 'ground', micro: 85, distance: 380, height: 3800, branching: .012, rate: 32000, seconds: 11, band: 200, tail: { t60: 4, lp: 540, level: .25, echoes: [[2.1, .3], [3.6, .2]] } },
  'thunder-near-1': { seed: 9002, aDb: -36.0, tScale: .62, kind: 'ground', micro: 85, distance: 560, height: 4300, branching: .02, rate: 32000, seconds: 12, band: 200, tail: { t60: 4.5, lp: 468, level: .3, echoes: [[1.6, .25], [4.4, .2]] } },
  'thunder-near-2': { seed: 9003, aDb: -38.1, tScale: .62, kind: 'ground', micro: 85, distance: 720, height: 3500, branching: .015, rate: 32000, seconds: 11, band: 200, tail: { t60: 4, lp: 540, level: .3, echoes: [[2.8, .3]] } },
  'thunder-near-3': { seed: 9004, aDb: -36.5, tScale: .62, kind: 'ground', micro: 85, distance: 900, height: 4800, branching: .025, rate: 32000, seconds: 12, band: 250, tail: { t60: 5, lp: 432, level: .35, echoes: [[1.9, .2], [3.1, .25], [5.2, .15]] } },
  'thunder-near-4': { seed: 9005, aDb: -35.8, tScale: .62, kind: 'ground', micro: 85, distance: 1100, height: 4000, branching: .018, rate: 32000, seconds: 12, band: 250, tail: { t60: 4.5, lp: 468, level: .3, echoes: [[2.4, .25], [4.0, .2]] } },
  'thunder-far-0': { seed: 9101, aDb: -38.1, tScale: .55, kind: 'ground', distance: 3600, height: 4500, branching: .015, rate: 16000, seconds: 15, band: 400, tail: { t60: 6, lp: 377, level: .5, echoes: [[2.5, .3], [5.0, .25]] } },
  'thunder-far-1': { seed: 9102, aDb: -43.1, tScale: .55, kind: 'cloud', distance: 5000, height: 5500, branching: 0, rate: 16000, seconds: 16, band: 400, tail: { t60: 6, lp: 348, level: .5, echoes: [[3.2, .3]] } },
  'thunder-far-2': { seed: 9103, aDb: -41.4, tScale: .55, kind: 'ground', distance: 6500, height: 5000, branching: .02, rate: 16000, seconds: 15, band: 500, tail: { t60: 7, lp: 333, level: .6, echoes: [[2.0, .25], [4.6, .25]] } },
  'thunder-far-3': { seed: 9104, aDb: -42.3, tScale: .55, kind: 'cloud', distance: 8500, height: 6500, branching: 0, rate: 16000, seconds: 16, band: 500, tail: { t60: 7, lp: 319, level: .6, echoes: [[3.8, .3]] } },
  'thunder-far-4': { seed: 9105, aDb: -42.1, tScale: .55, kind: 'ground', distance: 11000, height: 5500, branching: .015, rate: 16000, seconds: 16, band: 600, tail: { t60: 8, lp: 304, level: .6, echoes: [[2.9, .25], [6.0, .2]] } },
};

// ---------------------------------------------------------------- output
function wav(chans, rate) {
  const ch = chans.length, n = chans[0].length, b = Buffer.alloc(44 + n * ch * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + n * ch * 2, 4); b.write('WAVEfmt ', 8);
  b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(ch, 22); b.writeUInt32LE(rate, 24);
  b.writeUInt32LE(rate * ch * 2, 28); b.writeUInt16LE(ch * 2, 32); b.writeUInt16LE(16, 34);
  b.write('data', 36); b.writeUInt32LE(n * ch * 2, 40);
  let p = 44;
  for (let i = 0; i < n; i++) for (let c = 0; c < ch; c++) { b.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(chans[c][i] * 32767))), p); p += 2; }
  return b;
}
// A-weighted RMS (dBFS) of a file, the channels averaged (IEC 61672 A curve, +2.0 dB at 1 kHz norm).
function aLevel(chans, rate) {
  const n = chans[0].length, size = pow2(n), re = new Float64Array(size), im = new Float64Array(size);
  for (let i = 0; i < n; i++) { let v = 0; for (const c of chans) v += c[i]; re[i] = v / chans.length; }
  fft(re, im);
  let p = 0;
  for (let k = 1; k < size / 2; k++) {
    const f = k * rate / size, f2 = f * f;
    const ra = (12194 ** 2 * f2 * f2) / ((f2 + 20.6 ** 2) * Math.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2));
    p += (re[k] * re[k] + im[k] * im[k]) * ra * ra * Math.pow(10, .2);
  }
  return 10 * Math.log10(2 * p / (size * n) + 1e-30);
}
// Scale to an RMS of `rmsDb` dBFS (or a peak of `peakDb`, or an A-weighted RMS of `aDb`),
// never over -1 dBFS peak.
function level(chans, { rmsDb, peakDb, aDb }, rate) {
  let s = 0, peak = 0, count = 0;
  for (const c of chans) for (const v of c) { s += v * v; peak = Math.max(peak, Math.abs(v)); count++; }
  const rms = Math.sqrt(s / count);
  let g = aDb !== undefined ? Math.pow(10, (aDb - aLevel(chans, rate)) / 20)
    : rmsDb !== undefined ? Math.pow(10, rmsDb / 20) / rms : Math.pow(10, peakDb / 20) / peak;
  if (peak * g > Math.pow(10, -1 / 20)) g = Math.pow(10, -1 / 20) / peak;
  for (const c of chans) for (let i = 0; i < c.length; i++) c[i] *= g;
  return { rms_dbfs: +(20 * Math.log10(rms * g)).toFixed(2), peak_dbfs: +(20 * Math.log10(peak * g)).toFixed(2), crest_db: +(20 * Math.log10(peak / rms)).toFixed(1) };
}
function centroid(chans, rate) {
  const x = chans[0], size = 8192, w = Float64Array.from({ length: size }, (_, i) => .5 - .5 * Math.cos(2 * Math.PI * i / size));
  const p = new Float64Array(size / 2);
  for (let s = 0; s + size <= x.length; s += size) { const re = new Float64Array(size), im = new Float64Array(size); for (let i = 0; i < size; i++) re[i] = x[s + i] * w[i]; fft(re, im); for (let k = 0; k < size / 2; k++) p[k] += re[k] * re[k] + im[k] * im[k]; }
  let a = 0, b = 0; for (let k = 1; k < size / 2; k++) { a += k * rate / size * p[k]; b += p[k]; }
  return Math.round(a / (b || 1));
}

const target = process.argv[2] || 'assets/sounds/weather';
const only = process.argv.slice(3);
fs.mkdirSync(target, { recursive: true });
const provPath = path.join(target, 'provenance.json');
const prov = fs.existsSync(provPath) ? JSON.parse(fs.readFileSync(provPath, 'utf8')) : { files: {} };
const write = (name, chans, rate, lvl, extra = {}) => {
  const stats = level(chans, lvl, rate);
  const data = wav(chans, rate);
  fs.writeFileSync(path.join(target, name + '.wav'), data);
  prov.files[name + '.wav'] = { sha256: crypto.createHash('sha256').update(data).digest('hex'), rate, channels: chans.length, frames: chans[0].length,
    seconds: +(chans[0].length / rate).toFixed(3), loop: !!extra.loop, ...stats, centroid_hz: centroid(chans, rate), ...extra };
  console.log(name.padEnd(18), String(chans.length) + 'ch', (chans[0].length / rate).toFixed(2) + ' s', 'rms', stats.rms_dbfs, 'peak', stats.peak_dbfs, 'centroid', prov.files[name + '.wav'].centroid_hz, extra.near_m ? 'first arrival ' + extra.near_m + ' m' : '');
};
const wanted = (name) => only.length === 0 || only.some(o => name.startsWith(o));

const beds = bank();
for (const [name, make] of Object.entries(beds)) if (wanted(name)) write(name, make(), RATE, { rmsDb: -20 }, { loop: true });
if (wanted('night-chorus')) write('night-chorus', chorus(), RATE, { rmsDb: -20 }, { loop: true });
const wipe = wipers();
for (const [name, chans] of Object.entries(wipe)) if (wanted(name)) write(name, chans, RATE, name === 'wiper-motor' || name === 'wiper-swish' ? { rmsDb: -20 } : { peakDb: -3 }, { loop: name === 'wiper-motor' || name === 'wiper-swish' });
for (const [name, spec] of Object.entries(THUNDER)) if (wanted(name)) {
  const { out, near } = thunder(spec);
  // Each file keeps the A-weighted level the game's level law was fitted to (weather_audio.gd
  // thunder_voice), so the brighter files of 7 Dec 2026 change the timbre, not the loudness.
  write(name, [out], spec.rate, spec.aDb !== undefined ? { aDb: spec.aDb } : name.includes('near') ? { peakDb: -1 } : { rmsDb: -16 }, { near_m: Math.round(near), distance_m: spec.distance, kind: spec.kind });
}
const source = fs.readFileSync(new URL(import.meta.url));
prov.source = 'tools/audio-source/weather_bank.mjs';
prov.source_sha256 = crypto.createHash('sha256').update(source).digest('hex');
prov.method = 'Seeded synthesis in this project (Node, no dependencies), not recordings. Rain: Poisson drop impacts with Marshall-Palmer sizes, each a small modal/noise model of the surface hit (leaf, ground, water with Minnaert bubbles, corrugated sheet, steel roof from inside, laminated windscreen, coach roof), over band-shaped noise; seamless loops. Thunder: tortuous lightning channel (random-walk segments with branches) radiating N-waves broadside, arrivals at 343 m/s, ISO 9613-1 air absorption by distance band (25 C, 85 % RH), low echo tail. Wipers: geared motor whine, wet blade swish, lip flip, stick-slip squeak and judder, park thunk.';
fs.writeFileSync(provPath, JSON.stringify(prov, null, 1));
