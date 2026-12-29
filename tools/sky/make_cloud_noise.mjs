// Makes the three pictures the clouds are drawn from (docs/day-night.md "Clouds with bodies"), from
// arithmetic alone (no source picture, no licence). All of them repeat without a seam.
//   node tools/sky/make_cloud_noise.mjs .local/sky   then
//   <godot> --headless --path . --script res://tools/sky/pack_cloud_noise.gd -- .local/sky
// map.bin    1024 x 1024, 4 bytes: where cumulus stands on a square of 20 km. R the cloud's shape seen from
//            above (a dome of several lumps, 0 outside), G when its life begins (0..1 of a life), B its rank
//            (a cloud shows when the sky's cumulus cover passes it), A how tall it can grow.
// noise.bin  128^3, 1 byte: lumps (cellular noise, three sizes) with some plain noise: eats the edges.
// sheet.bin  512 x 512, 4 bytes: R fibres of high ice cloud, G soft patches, B fine patches, A small lumps.
import { writeFileSync, mkdirSync } from 'node:fs';
const out = process.argv[2] ?? '.local/sky'; mkdirSync(out, { recursive: true });
let seed = 20261228; const rnd = () => { seed = (seed + 0x6D2B79F5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const hash = (x, y, z, s) => { let h = Math.imul(x, 1597334677) ^ Math.imul(y, 3812015801 | 0) ^ Math.imul(z, 2798796415 | 0) ^ Math.imul(s, 668265263); h ^= h >>> 16; h = Math.imul(h, 0x7feb352d); h ^= h >>> 15; h = Math.imul(h, 0x846ca68b); h ^= h >>> 16; return (h >>> 0) / 4294967296; };
const mod = (a, n) => ((a % n) + n) % n;
// Plain noise that repeats every (px, py).
function vn(x, y, px, py, s) { const i = Math.floor(x), j = Math.floor(y); let u = x - i, v = y - j; u = u * u * u * (u * (u * 6 - 15) + 10); v = v * v * v * (v * (v * 6 - 15) + 10);
  const h = (a, b) => hash(mod(i + a, px), mod(j + b, py), 0, s); return (h(0, 0) * (1 - u) + h(1, 0) * u) * (1 - v) + (h(0, 1) * (1 - u) + h(1, 1) * u) * v; }
function fbm(x, y, px, py, s, oct) { let v = 0, a = .5, n = 0; for (let o = 0; o < oct; o++) { v += a * vn(x, y, px, py, s + o * 7); n += a; x *= 2; y *= 2; px *= 2; py *= 2; a *= .5; } return v / n; }

// Heads: domes that touch, n of them across the tile, 0 between them .. 1 on top.
const heads = (n, s) => { const p = []; for (let i = 0; i < n * n; i++) p.push([hash(i, 1, 3, s), hash(i, 2, 3, s), .55 + .45 * hash(i, 3, 3, s)]);
  return (u, v) => { const x = u * n, y = v * n, a = Math.floor(x), c = Math.floor(y); let m = 0; for (let q = -1; q < 2; q++) for (let r = -1; r < 2; r++) { const o = p[mod(c + q, n) * n + mod(a + r, n)], e = Math.hypot(a + r + o[0] - x, c + q + o[1] - y) / .95; if (e < 1) m = Math.max(m, o[2] * Math.sqrt(1 - e * e)); } return m; }; };
// --- the map ---
{ const N = 1024, TILE = 20000, px = TILE / N, b = Buffer.alloc(N * N * 4);
  const wrap = d => d - TILE * Math.round(d / TILE);
  const group = (x, z) => fbm(x / TILE * 3, z / TILE * 3, 3, 3, 91, 2); // clouds keep to some parts more than to others
  const clouds = [];
  for (const [r0, r1, tries] of [[1000, 1500, 260], [620, 1000, 1500], [380, 620, 5000], [220, 380, 9000]]) for (let k = 0; k < tries; k++) {
    const r = r0 + (r1 - r0) * rnd(), x = rnd() * TILE, z = rnd() * TILE;
    if (group(x, z) < .34 + .30 * rnd()) continue;
    if (clouds.some(c => Math.hypot(wrap(c.x - x), wrap(c.z - z)) < .86 * (c.r + r))) continue;
    clouds.push({ x, z, r }); }
  const area = clouds.reduce((s, c) => s + Math.PI * c.r * c.r, 0) / TILE / TILE;
  // Ranks spread evenly over 0..1, the middle sizes first: a thin sky has small and middling clouds.
  const order = clouds.map((c, i) => [i, rnd() + .25 * Math.abs(c.r - 600) / 600]).sort((p, q) => p[1] - q[1]);
  order.forEach(([i], k) => { clouds[i].rank = (k + .5) / clouds.length; });
  for (const c of clouds) { c.phase = rnd(); c.tall = clamp((c.r - 220) / 1100) * .75 + .25 * rnd(); c.lobes = [];
    const n = 4 + Math.floor(rnd() * 3 + c.r / 200), turn = rnd() * 7, long = 1 + .5 * rnd();
    for (let i = 0; i < n; i++) { const a = rnd() * 6.283, q = i == 0 ? 0 : Math.sqrt(rnd()) * .68, lr = c.r * (i == 0 ? .60 : .22 + .30 * rnd());
      const lx = Math.cos(a) * q * c.r, lz = Math.sin(a) * q * c.r / long; c.lobes.push([lx * Math.cos(turn) - lz * Math.sin(turn), lx * Math.sin(turn) + lz * Math.cos(turn), lr, i == 0 ? 1 : .55 + .45 * rnd()]); } }
  const big = heads(30, 611), mid = heads(68, 622), small = heads(150, 633);
  let on = 0;
  for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
    let x = (i + .5) * px, z = (j + .5) * px; const wx = (fbm(x / TILE * 24, z / TILE * 24, 24, 24, 5, 4) - .5) * 620, wz = (fbm(x / TILE * 24, z / TILE * 24, 24, 24, 55, 4) - .5) * 620;
    let own = null, best = 1e9, next = 1e9; for (const c of clouds) { const d = Math.hypot(wrap(c.x - x), wrap(c.z - z)) / c.r; if (d < best) { next = best; best = d; own = c; } else if (d < next) next = d; }
    let d = 0; for (const [lx, lz, lr, w] of own.lobes) { const q = Math.hypot(wrap(x + wx - own.x) - lx, wrap(z + wz - own.z) - lz) / lr; if (q < 1) d = Math.max(d, w * (1 - q * q)); }
    // Cauliflower heads of three sizes on top (about 650, 300 and 130 m) with creases between them, and an edge that is torn
    // and thins out. (Nothing where two clouds' ground meets: G and B jump there, and a reading between them would be a third cloud.)
    if (d > 0) { const u = (x + wx * .35) / TILE, v = (z + wz * .35) / TILE, bump = .44 * big(u, v) + .34 * mid(u, v) + .22 * small(u, v), torn = fbm(x / TILE * 110, z / TILE * 110, 110, 110, 71, 4);
      d = clamp(d * (.62 + .72 * bump) - .30 * (1 - bump) * (1 - .5 * d) - .95 * (1 - d) * Math.max(torn - .36, 0) + .08) * (1 - smooth(.70, 1, best)) * smooth(30, 130, (next - best) * own.r); }
    if (d > .02) on++;
    const o = (j * N + i) * 4; b[o] = Math.round(255 * d); b[o + 1] = Math.round(255 * own.phase); b[o + 2] = Math.round(255 * own.rank); b[o + 3] = Math.round(255 * own.tall); }
  writeFileSync(out + '/map.bin', b); console.log(`map: ${clouds.length} clouds, circles ${(100 * area).toFixed(0)} %, shapes ${(100 * on / N / N).toFixed(0)} % of the square`); }

// --- the lumps ---
{ const N = 128, b = Buffer.alloc(N * N * N), f = new Float32Array(N * N * N); let lo = 9, hi = -9;
  const cells = (n, s) => { const p = new Float32Array(n * n * n * 3); for (let z = 0, o = 0; z < n; z++) for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) for (let k = 0; k < 3; k++) p[o++] = hash(x, y, z, s + k); return p; };
  const sets = [[5, cells(5, 3)], [11, cells(11, 13)], [23, cells(23, 23)]];
  const worley = (x, y, z, [n, p]) => { x *= n; y *= n; z *= n; const i = Math.floor(x), j = Math.floor(y), k = Math.floor(z); let m = 9;
    for (let c = -1; c < 2; c++) for (let q = -1; q < 2; q++) for (let a = -1; a < 2; a++) { const o = (mod(k + c, n) * n * n + mod(j + q, n) * n + mod(i + a, n)) * 3; const dx = i + a + p[o] - x, dy = j + q + p[o + 1] - y, dz = k + c + p[o + 2] - z; const d = dx * dx + dy * dy + dz * dz; if (d < m) m = d; } return 1 - Math.min(Math.sqrt(m), 1); };
  for (let z = 0, o = 0; z < N; z++) for (let y = 0; y < N; y++) for (let x = 0; x < N; x++, o++) { const u = (x + .5) / N, v = (y + .5) / N, w = (z + .5) / N;
    const q = .58 * worley(u, v, w, sets[0]) + .28 * worley(u, v, w, sets[1]) + .14 * worley(u, v, w, sets[2]); f[o] = q; if (q < lo) lo = q; if (q > hi) hi = q; }
  for (let o = 0; o < f.length; o++) b[o] = Math.round(255 * clamp((f[o] - lo) / (hi - lo))); writeFileSync(out + '/noise.bin', b); console.log('noise', lo.toFixed(2), hi.toFixed(2)); }

// --- the sheets ---
{ const N = 512, f = [0, 1, 2, 3].map(() => new Float32Array(N * N));
  const p2 = []; const n2 = 26; for (let i = 0; i < n2 * n2; i++) p2.push([hash(i, 1, 0, 77), hash(i, 2, 0, 77)]);
  for (let j = 0, o = 0; j < N; j++) for (let i = 0; i < N; i++, o++) { const u = (i + .5) / N, v = (j + .5) / N;
    const w1 = fbm(u * 3, v * 3, 3, 3, 201, 4) - .5, w2 = fbm(u * 3, v * 3, 3, 3, 251, 4) - .5;
    // Fibres: noise drawn out ten times along u, bent by the warp, in patches.
    f[0][o] = fbm(u * 3 + w1 * 1.1, v * 28 + w2 * 9, 3, 28, 301, 4) * .62 + fbm(u * 4, v * 4, 4, 4, 331, 3) * .55;
    f[1][o] = fbm(u * 4 + w1 * .9, v * 4 + w2 * .9, 4, 4, 401, 6);
    f[2][o] = fbm(u * 14 + w2 * 2, v * 14 + w1 * 2, 14, 14, 501, 4);
    let m = 9; const x = u * n2 + w1 * 2, y = v * n2 + w2 * 2, a = Math.floor(x), c = Math.floor(y); for (let q = -1; q < 2; q++) for (let r = -1; r < 2; r++) { const p = p2[mod(c + q, n2) * n2 + mod(a + r, n2)]; m = Math.min(m, Math.hypot(a + r + p[0] - x, c + q + p[1] - y)); } f[3][o] = 1 - Math.min(m, 1); }
  const b = Buffer.alloc(N * N * 4); for (let c = 0; c < 4; c++) { const s = Float32Array.from(f[c]).sort(), lo = s[Math.floor(s.length * .002)], hi = s[Math.floor(s.length * .998)]; for (let o = 0; o < N * N; o++) b[o * 4 + c] = Math.round(255 * clamp((f[c][o] - lo) / (hi - lo))); }
  writeFileSync(out + '/sheet.bin', b); console.log('sheet done'); }
