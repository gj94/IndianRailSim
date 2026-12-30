"""Heads, third step: hair, brows, lashes, moustaches and beards, eyes and what is worn on the head.

Hair is a shell that follows the skull with the combed strands along it, broken at its edge into single hairs, and
loose cards over it. V of the atlas runs from root to tip. Hair in the atlas is neutral grey (mean sRGB 128)."""
import math, sys
from pathlib import Path
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import raster as R
from bodies import ramp

SIZE = 2048
# Strips of the atlas: x0, x1, y0 (root), y1 (tip) in texels.
TOP, END = 1196, 2042
STRIP = {'full': (4, 380, TOP, END), 'thick': (388, 508, TOP, END), 'loose': (516, 636, TOP, END), 'thin': (644, 764, TOP, END), 'tuft': (772, 892, TOP, 1616), 'tuft2': (772, 892, 1624, END), 'wisp': (900, 1016, TOP, 1616), 'curl': (900, 1016, 1624, END),
    'lash': (1668, 2040, 1626, 1690), 'lash_low': (1668, 2040, 1698, 1734), 'stache': (1668, 1784, 1742, 1936), 'beard': (1792, 1908, 1742, 1936), 'beard2': (1916, 2040, 1742, 1936)}
EYES = {'L': (1030, 1626, 312), 'R': (1346, 1626, 312)}                  # x0, y0, size
FLAT = {'gold': (1310, 1960), 'frame': (1360, 1960), 'pottu': (1410, 1960), 'paste': (1460, 1960), 'flower': (1510, 1960), 'steel': (1560, 1960), 'glass': (1610, 1960), 'black': (1660, 1960), 'cloth': (1720, 1960)}

LEVEL = 0      # 1: the same hair from 4 m: shells with half the columns, a few cards; 2, 3: from 14 m and for the shadow: the shells alone, coarser

class Mesh:
    """Triangles with everything the game wants of a vertex."""
    def __init__(self): self.at, self.no, self.uv, self.kind, self.some, self.loose, self.bone, self.tri = [], [], [], [], [], [], [], []; self.two = {}      # (two: metres of cloth, for vertices of cloth)
    def add(self, at, no, px, tri, kind, some=0, loose=0.0, bone=None):
        n = len(self.at); at = np.asarray(at, float); k = len(at); no = np.asarray(no, float); no = no / np.maximum(np.linalg.norm(no, axis=1, keepdims=True), 1e-9)
        self.at += at.tolist(); self.no += no.tolist(); self.uv += [(x / SIZE, 1 - y / SIZE) for x, y in np.asarray(px, float)]
        self.kind += [kind] * k; self.some += [some] * k; self.loose += (list(loose) if np.ndim(loose) else [loose] * k); self.bone += (bone if isinstance(bone, list) else [bone or {'head': 1.0}] * k)
        self.tri += [tuple(n + i for i in t) for t in tri]
    def grid(self, at, no, px, kind, **more):
        """at (rows, columns, 3): a sheet."""
        r, c = np.asarray(at).shape[:2]; q = []
        for i in range(r - 1):
            for j in range(c - 1): a = i * c + j; q += [(a, a + 1, a + c + 1), (a, a + c + 1, a + c)]
        flip = more.pop('flip', False); q = [(a, c_, b) for a, b, c_ in q] if flip else q
        lo = more.pop('loose', 0.0); lo = np.asarray(lo).reshape(-1).tolist() if np.ndim(lo) else lo
        self.add(np.asarray(at).reshape(-1, 3), np.asarray(no).reshape(-1, 3), np.asarray(px).reshape(-1, 2), q, kind, loose=lo, **more)

class Skull:
    """The smooth head to lay things on: by a ray from its middle, by the nearest place, and where that is in the atlas."""
    def __init__(self, h, s):
        self.h, self.s, self.m = h, s, s.m; m = s.m; hi = s.high; self.f = m['f']
        self.at, self.no = s.high_at, s.high_no; self.quads = [tuple(p.vertices) for p in hi.polygons]
        uv = np.zeros(len(hi.loops) * 2); hi.uv_layers['uv'].data.foreach_get('uv', uv); self.uv = uv.reshape(-1, 2); self.start = [p.loop_start for p in hi.polygons]
        self.tree = BVHTree.FromPolygons([Vector(p) for p in self.at], self.quads)
        self.c = np.array([0, (m['ear_L'][1] + m['ear_R'][1]) / 2 + .012, m['eye'][2] + .026])
    def out(self, d, lift=0.0):
        """Where the skin is in direction d from the middle, and its smooth normal; lift metres over it."""
        d = np.asarray(d, float); d = d / np.linalg.norm(d); hit = self.tree.ray_cast(Vector(self.c + d * .03), Vector(d), .3)
        if hit[0] is None: hit = self.tree.ray_cast(Vector(self.c + d * .3), Vector(-d), .3)
        if hit[0] is None: hit = self.tree.find_nearest(Vector(self.c + d * .11))
        p, i = np.array(hit[0]), hit[2]
        n = self._smooth(np.array(hit[0]), i); n = n / np.linalg.norm(n); return p + n * lift, n
    def _smooth(self, p, i):
        from mathutils.interpolate import poly_3d_calc
        q = self.quads[i]; return (np.array(poly_3d_calc([Vector(self.at[j]) for j in q], Vector(p)))[:, None] * self.no[list(q)]).sum(0)
    def near(self, p):
        q, n, i, d = self.tree.find_nearest(Vector(p)); return np.array(q), np.array(n), i
    def texel(self, p):
        """Place in the atlas (texels) of the nearest skin."""
        q, n, i = self.near(p); k = self.quads[i]; from mathutils.interpolate import poly_3d_calc
        w = poly_3d_calc([Vector(self.at[j]) for j in k], Vector(q)); u = sum(np.array(self.uv[self.start[i] + j]) * w[j] for j in range(len(k)))
        return np.array((u[0] * SIZE, (1 - u[1]) * SIZE))
    def direction(self, p): d = np.asarray(p, float) - self.c; return d / np.linalg.norm(d)

def slerp(a, b, t):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); w = math.acos(max(-1, min(1, float(a @ b))))
    return a if w < 1e-4 else (a * math.sin((1 - t) * w) + b * math.sin(t * w)) / math.sin(w)
def bend(a, m, b, t): return slerp(slerp(a, m, t), slerp(m, b, t), t)      # a curve on the skull through three directions
def along(points, n):
    """n points evenly along a polyline."""
    p = np.asarray(points, float); d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]); t = np.linspace(0, d[-1], n)
    return np.stack([np.interp(t, d, p[:, k]) for k in range(p.shape[1])], 1)

# ---------------------------------------------------------------- the strips
def strands(seed=5):
    """Returns (coverage, value, height, root-to-tip, grey of each strand) for the lower part of the atlas, all 2048 x 2048."""
    rng = np.random.default_rng(seed); A = np.zeros((SIZE, SIZE), np.float32); V = np.full((SIZE, SIZE), .5, np.float32); H = np.zeros((SIZE, SIZE), np.float32); T = np.zeros((SIZE, SIZE), np.float32); G = np.full((SIZE, SIZE), .5, np.float32)
    def strip(name, count, width, spread, root=(0, .05), tip=(.75, 1), wave=0.0, clump=0.0, wrap=False, lean=0.0, body=0.0, turns=9, live=1.0):
        x0, x1, y0, y1 = STRIP[name]; w, L = x1 - x0, y1 - y0
        a = np.zeros((L, w * (3 if wrap else 1)), np.float32); val = np.full_like(a, 0.0); hei = np.zeros_like(a); gre = np.zeros_like(a); W = w
        # Laid in layers: what comes later lies over what was there.
        layers = 7; u_ = np.arange(a.shape[1]) % w / w; lock = np.clip(.5 + .32 * np.sin(u_ * math.tau * 2 + 1.0) + .25 * np.sin(u_ * math.tau * 5 + 2.2) + .15 * np.sin(u_ * math.tau * 11), 0, 1)[None]      # (hairs go grey one by one, a lock only a little more than its neighbour)
        for k in range(layers):
            n = count // layers; k_ = 14; t = np.linspace(0, 1, k_)[None]
            x = rng.uniform(.03, .97, n) if not wrap else rng.uniform(0, 1, n)
            if clump: x = x + clump * np.sin(x * 23 + k) * .5 / 23 * 6
            r = rng.uniform(*root, n)[:, None]; e = rng.uniform(*tip, n)[:, None]; tt = r + (e - r) * t
            sway = np.cumsum(rng.normal(0, spread, (n, k_)), 1); sway -= sway[:, :1]
            px = x[:, None] * w + sway * w + wave * w * np.sin(tt * turns + rng.uniform(0, 1.2, n)[:, None] + k) + lean * w * (tt - .3) * rng.uniform(.3, 1, n)[:, None]
            if clump: px = px + (np.round(x * 6)[:, None] / 6 * w - px) * clump * tt ** 1.5 * .7
            if wrap: px = px % w + w; px = np.where(np.abs(np.diff(px, axis=1, prepend=px[:, :1])) > w / 2, np.nan, px)
            else: px = np.clip(px, 2, w - 3)
            if wrap: bad = np.isnan(px).any(1); px, tt, n = px[~bad], tt[~bad], int((~bad).sum())
            wd = width * rng.uniform(.6, 1.5, n)[:, None] * (1 - .75 * np.clip((t - .6) / .4, 0, 1)) * np.clip(.35 + t * 6, 0, 1)
            lay = np.zeros_like(a); pts = np.stack([px, tt * (L - 2) + 1], 2); shade = rng.normal(.5, .17 * live, n)[:, None] * np.ones_like(t); one = np.ones_like(px)
            R.strokes(lay, pts, wd, one * 1.6)
            num = np.zeros_like(a); den = np.zeros_like(a)
            _average(num, den, pts, wd, shade); sh = np.where(den > 1e-3, num / np.maximum(den, 1e-3), .5)
            if wrap: lay = np.maximum(np.maximum(lay[:, w:2 * w], lay[:, :w]), lay[:, 2 * w:]); lay = np.tile(lay, 3); sh = np.tile(sh[:, w:2 * w], 3)
            val = val * (1 - lay) + sh * lay; hei = hei * (1 - lay) + lay * (k + 1 + sh) / layers; gre = gre * (1 - lay) + lay * (.95 * ((sh * 7.3) % 1) + .05 * lock); a = a + (1 - a) * lay
        if wrap: a, val, hei, gre = a[:, w:2 * w], val[:, w:2 * w], hei[:, w:2 * w], gre[:, w:2 * w]
        rows = np.linspace(0, 1, L)[:, None]
        if body: a = np.maximum(a, body * ramp(root[1] * .8, root[1] * 2.2 + .02, rows) * ramp(tip[1], tip[0], rows) * np.ones_like(a))
        A[y0:y1, x0:x1] = a; V[y0:y1, x0:x1] = np.where(a > .05, np.clip(val / np.clip(a, .3, 1), .12, .95), .4); H[y0:y1, x0:x1] = hei; T[y0:y1, x0:x1] = rows; G[y0:y1, x0:x1] = gre
        if wrap:      # what lies beside it is its own other side, or a line shows wherever it is laid again
            for q in (A, V, H, T, G): e = min(4, x0); q[y0:y1, x0 - e:x0] = q[y0:y1, x1 - e:x1]; q[y0:y1, x1:x1 + 4] = q[y0:y1, x0:x0 + 4]
    strip('full', 1500, 1.9, .0022, root=(0, .05), tip=(.90, 1.0), wrap=True, body=.96, clump=.0)
    strip('thick', 270, 1.8, .006, root=(0, .30), tip=(.55, 1), clump=.35, body=.0)
    strip('loose', 130, 1.6, .009, root=(0, .36), tip=(.5, 1), clump=.55, wave=.012)
    strip('thin', 46, 1.35, .012, root=(0, .40), tip=(.45, 1), wave=.02)
    strip('wisp', 13, 1.2, .02, root=(0, .1), tip=(.5, 1), wave=.05)
    strip('tuft', 170, 1.9, .010, root=(0, .06), tip=(.45, 1), clump=.5)
    strip('tuft2', 120, 1.8, .013, root=(0, .1), tip=(.4, 1), clump=.6, lean=.12)
    strip('curl', 52, 1.7, .012, root=(0, .08), tip=(.6, 1), clump=.3, wave=.17, turns=21, live=1.5)
    strip('stache', 78, 1.5, .012, root=(0, .16), tip=(.45, 1), clump=.3, live=2.1)
    strip('beard', 78, 1.5, .018, root=(0, .12), tip=(.5, 1), clump=.20, wave=.03, live=1.9)
    strip('beard2', 38, 1.4, .022, root=(0, .12), tip=(.5, 1), clump=.15, wave=.04, live=1.9)
    # Lashes: root line at the top, hairs fanning out, in little groups.
    for name, n, w0, long in (('lash', 86, 2.6, .95), ('lash_low', 46, 1.9, .85)):
        x0, x1, y0, y1 = STRIP[name]; w, L = x1 - x0, y1 - y0; x = np.sort(rng.uniform(.01, .99, n)); x = x + .25 * (np.round(x * 24) / 24 - x); ln = long * (.55 + .45 * np.sin(np.pi * np.clip(x, .02, .98)) ** .5) * rng.uniform(.7, 1, n)
        t = np.linspace(0, 1, 6)[None]; fan = (x[:, None] - .45) * .05 * w; px = x[:, None] * w + fan * t ** 1.4 + rng.normal(0, .003, n)[:, None] * w * t; lay = np.zeros((L, w), np.float32)
        R.strokes(lay, np.stack([px, 1 + ln[:, None] * t * (L - 3)], 2), w0 * (1 - .8 * t) * np.ones_like(px), 2.0 * np.ones_like(px))
        rows = np.linspace(0, 1, L)[:, None]; A[y0:y1, x0:x1] = lay; V[y0:y1, x0:x1] = .22; T[y0:y1, x0:x1] = rows; H[y0:y1, x0:x1] = lay
    return A, V, H, T, G

def _average(num, den, pts, width, value):
    h, w = num.shape; k = pts.shape[1]; t = np.linspace(0, k - 1.001, max(60, h)); i = t.astype(int); f = (t - i)[None, :, None]
    p = pts[:, i] * (1 - f) + pts[:, i + 1] * f; wd = width[:, i] * (1 - f[..., 0]) + width[:, i + 1] * f[..., 0]; va = value[:, i]
    x = np.floor(p[..., 0]).astype(int); y = np.clip(np.floor(p[..., 1]).astype(int), 0, h - 1)
    for dx in (-1, 0, 1):
        xx = x + dx; ok = (xx >= 0) & (xx < w); g = np.exp(-(xx + .5 - p[..., 0]) ** 2 / (2 * (wd * .6) ** 2 + .1))
        np.add.at(num, (y[ok], xx[ok]), (g * va)[ok].astype(np.float32)); np.add.at(den, (y[ok], xx[ok]), g[ok].astype(np.float32))

# ---------------------------------------------------------------- cards
def card(mesh, line, normals, width, strip, kind=80, part=(0, 1), twist=0.0, some=0, loose=0.0, bone=None, u=(0, 1), taper=(.8, .7), curl=.0, tilt=None):
    """A strip of hair along `line` (k, 3), flat on `normals`; width in metres; part: which stretch of the strip's length."""
    if LEVEL > 1: return
    line = np.asarray(line, float); k = len(line); no = np.asarray(normals, float); t = np.gradient(line, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    side = np.cross(t, no); side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9); no = np.cross(side, t)
    if twist:
        a = twist * np.linspace(0, 1, k)[:, None] if np.ndim(twist) == 0 else np.asarray(twist)[:, None]; side, no = side * np.cos(a) + no * np.sin(a), no * np.cos(a) - side * np.sin(a)
    s = np.linspace(0, 1, k); wd = width * np.minimum(1, taper[0] + (1 - taper[0]) * s * 5) * (1 - (1 - taper[1]) * s ** 2)
    x0, x1, y0, y1 = STRIP[strip]; X = (x0 + (x1 - x0) * u[0], x0 + (x1 - x0) * u[1]); y = y0 + (y1 - y0) * (part[0] + (part[1] - part[0]) * s)
    cols = [-.5, .5] if width < .012 or curl == 0 else [-.5, 0, .5]
    at = np.stack([line + side * (wd * c)[:, None] - no * (curl * abs(c) * 2 * wd)[:, None] for c in cols], 1)
    nn = np.stack([no + side * c * .7 for c in cols], 1); px = np.stack([np.stack([np.full(k, X[0] + (X[1] - X[0]) * (c + .5)), y], 1) for c in cols], 1)
    mesh.grid(at, nn, px, kind, some=some, loose=(np.repeat((np.asarray(loose) * s ** 1.5)[:, None], len(cols), 1) if loose else 0.0), bone=bone, flip=True)

# ---------------------------------------------------------------- where hair grows
class Hairline:
    """The edge of the hair, as a height over the middle of the skull for every direction round it."""
    def __init__(self, k, high=.068, recess=.0, temple=.055, nape=-.014, side=.0, oval=.0):
        m, f, h = k.m, k.f, k.h; e = m['eye']; self.k = k; self.pts = {1: [], -1: []}
        front = lambda x, z: self._ray((x, -.5, z), (0, 1, 0)); side_ = lambda sx, y, z: self._ray((sx * .4, y, z), (-sx, 0, 0)); back = lambda x, z: self._ray((x, .5, z), (0, -1, 0))
        for sx, s in ((1, 'L'), (-1, 'R')):
            ear, top, lobe = m['ear_' + s], m['eartop_' + s], m['lobe_' + s]
            self.pts[sx] = [front(0, e[2] + high * f), front(sx * .018 * f, e[2] + (high + .001) * f), front(sx * .036 * f, e[2] + (high - .004 + recess * .6 - .45 * oval) * f), front(sx * .050 * f, e[2] + (temple - .003 + recess - oval) * f), side_(sx, e[1] + .034 * f, e[2] + (temple - .018 - .6 * oval) * f), side_(sx, e[1] + .044 * f, e[2] + (.020 + side) * f),
                side_(sx, top[1] - .014, e[2] + min(0, side) * .8), side_(sx, top[1] - .006, top[2] + .004), side_(sx, top[1] + .010, top[2] + .006), side_(sx, ear[1] + .026, ear[2] + .010), side_(sx, ear[1] + .034, lobe[2] - .002), back(sx * .036, lobe[2] + nape * .55 + .006), back(sx * .016, lobe[2] + nape * .95), back(0, lobe[2] + nape)]
        self.table = {}
        for sx in (1, -1):
            d = np.array([k.direction(p) for p in self.pts[sx]]); a = np.arctan2(np.abs(d[:, 0]), -d[:, 1]); el = np.arcsin(d[:, 2]); a[0], a[-1] = 0, math.pi; a = np.maximum.accumulate(a + np.arange(len(a)) * 1e-6); self.table[sx] = (a, el)
    def _ray(self, a, d):
        hit = self.k.tree.ray_cast(Vector(a), Vector(d), 1.0)[0]
        for i in range(1, 9):      # (past the edge of a small head: a little nearer to its middle)
            if hit is None: q = np.array(a, float); m = np.where(np.array(d) != 0, q, np.array((0, self.k.c[1], self.k.c[2]))); hit = self.k.tree.ray_cast(Vector(q + (m - q) * .08 * i), Vector(d), 1.0)[0]
        if hit is None: raise ValueError('hairline off the head %s' % (a,))
        return np.array(hit)
    def height(self, p):
        """Metres inside the hair (minus: outside), for points (n, 3)."""
        d = np.asarray(p, float) - self.k.c; r = np.linalg.norm(d, axis=1); d = d / r[:, None]; a = np.arctan2(np.abs(d[:, 0]), -d[:, 1]); el = np.arcsin(np.clip(d[:, 2], -1, 1)); out = np.zeros(len(d))
        for sx in (1, -1):
            w = d[:, 0] * sx >= 0; out[w] = (el[w] - np.interp(a[w], *self.table[sx])) * r[w]
        return out
    def curve(self, sx, n):
        return along(self.pts[sx], n)

def paint_scalp(s, k, line, dark=(.022, .0155, .0125), part=None, density=1.0, sides=0.0, bald=None, top=.0, seed=3, strokes=2600, soft=(-.003, .010), pale=0.0, haze=1.0):
    """Roots on the skin: closed under the hair, thinning out to single hairs at the edge; part: (x, y0, y1) the skin of the parting; pale: share of hairs gone grey."""
    rng = np.random.default_rng(seed); p = s.p; back = ramp(k.c[1] + .015, k.c[1] + .050, p[:, 1]); h = line.height(p) + .0035 * (1 - .75 * back) * R.noise(p, .007, seed) + .0015 * R.noise(p, .002, seed + 1); a = ramp(*soft, h) * no_neck(s, k); a = a * (density + (1 - density) * ramp(.012, .030, h))
    a *= 1 - .60 * back * ramp(.016, .003, h)      # (at the nape a haze and single hairs, or it looks like dirt)
    a *= 1 - (.12 - .12 * R.noise(p, .0012, seed + 2)) * ramp(.020, .004, h)      # (closed under the hair: about sRGB 45, 36, 32)
    if part:
        x0, y0, y1 = part; wob = .0006 * R.noise(p, .006, seed + 5); gap = ramp(.0034, .0012, np.abs(p[:, 0] - x0 - wob)) * ramp(y1 + .012, y1 - .004, p[:, 1]) * (p[:, 2] > k.c[2]); a *= 1 - .92 * gap
    if sides: a *= 1 - sides * ramp(.050, .012, h) * ramp(k.c[2] + .045, k.c[2] + .015, p[:, 2])      # (cut close at the sides: skin comes through)
    if bald is not None:      # hair only as a band over ears and nape; `top`: what is left above it
        up = h + .004 * R.noise(p, .012, seed + 7, 2); band = bald * (1 + .9 * ramp(k.c[1] - .01, k.c[1] + .06, p[:, 1])); a *= top * (.6 + .4 * R.noise(p, .0014, seed + 8)) + (1 - top) * ramp(band + .010, band - .006, up)
    a = a * haze; s.scalp_dark = a; s.hair_h = h
    can = np.zeros((SIZE, SIZE), np.float32)
    # Single hairs along the edge.
    lines, wid = [], []
    for sx in (1, -1):
        c = line.curve(sx, 400)
        for i in rng.integers(0, 398, int(strokes * .62)):
            q = c[i] + rng.normal(0, .0028, 3); d = k.direction(q); up = np.array((0, 0, 1.0)); 
            t = np.clip(i / 330, 0, 1); go = np.array((sx * (.25 + .3 * t), .8, .75 - 1.0 * t - 1.1 * (i > 300))) + rng.normal(0, .22, 3)
            n = k.near(q)[1]; go = go - n * (go @ n); go /= np.linalg.norm(go); L = rng.uniform(.005, .012); a_, b_ = k.texel(q), k.texel(q + go * L); 
            if np.linalg.norm(a_ - b_) < 160: lines.append(np.linspace(a_, b_, 4)); wid.append(np.linspace(1.3, .7, 4))
    grey_ = np.zeros((SIZE, SIZE), np.float32); of = np.clip(pale + np.random.default_rng(seed + 40).normal(0, .08, max(1, len(lines))), 0, 1)
    if lines: R.strokes(can, np.array(lines), np.array(wid), np.full((len(lines), 4), .9))
    if lines and pale: R.strokes(grey_, np.array(lines), np.array(wid), .9 * np.repeat(of[:, None], 4, 1))
    a = np.clip(1 - (1 - a) * (1 - .8 * can[s.mask]), 0, 1); a = a * (1 if bald is None else np.maximum(ramp(k.c[2] + .034, k.c[2] + .012, p[:, 2] + .006 * R.noise(p, .008, seed + 9, 2)), .5 * top * ramp(.002, .02, h))) * (1 - ramp(.15, .5, s.fields['ears'])); lin = s.lin[s.mask]; b = np.clip(pale + .10 * R.noise(p, .0011, seed + 12), 0, 1) if pale else np.zeros(len(p)); c_ = can[s.mask]; b = np.where(c_ > .1, np.clip(grey_[s.mask] / np.maximum(c_, .1), 0, 1), b)[:, None]
    s.lin[s.mask] = lin * (1 - a[:, None]) + (np.array(dark) * (1 - b) + np.array((.200, .185, .168)) * b) * a[:, None]      # (never black roots under white hair: grey and dark hairs mixed, a little darker than the lengths)
    s.rough = s.rough * (1 - a) + .55 * a; s.thin = s.thin * (1 - a); s.lin = R.fill(s.lin, s.mask, 24)

def no_neck(s, k): return ramp(k.m['neck'] + .012, k.m['neck'] + .03, s.p[:, 2])
def paint_hairs(s, k, roots, dirs, length, width=1.3, dark=(.014, .010, .009), strength=.9, bump=6e-5, curl=0.0, seed=1):
    """Hairs drawn on the skin (brows, stubble): roots (n, 3), dirs (n, 3), length (n,) in metres."""
    rng = np.random.default_rng(seed); pts, ok = [], []; thin = []
    for q, d, L in zip(roots, dirs, length):
        n = k.near(q)[1]; d = d - n * (d @ n); d = d / max(np.linalg.norm(d), 1e-6); b = np.cross(n, d) * curl * L * rng.uniform(-1, 1)
        a_ = k.texel(q); m_ = k.texel(q + d * L * .5 + b); e_ = k.texel(q + d * L)
        good = np.linalg.norm(a_ - e_) < 150 and np.linalg.norm(a_ - m_) < 100
        if good: pts.append(R_curve([a_, m_, e_])); u_ = np.cross(n, d); thin.append(np.clip((np.linalg.norm(k.texel(q + u_ * .0006) - k.texel(q - u_ * .0006)) / 1.2 - .4) / 2.4, .06, 1))      # (before the ear the map has a texel to the millimetre: a hair drawn there came out as a bar)
    if not pts: return
    can = np.zeros((SIZE, SIZE), np.float32); pts = np.array(pts); t = np.linspace(0, 1, pts.shape[1])[None]
    w = np.broadcast_to(np.asarray(width) * np.minimum(1, .6 + t * 2) * (1 - .65 * t ** 2), pts.shape[:2]); thin = np.array(thin)[:, None]; R.strokes(can, pts, np.array(w) * np.maximum(thin, .35), 1.1 * thin * np.ones(pts.shape[:2]))
    a = can[s.mask] * strength; s.lin[s.mask] = s.lin[s.mask] * (1 - a[:, None]) + np.array(dark) * a[:, None]; s.ht = s.ht + a * bump; s.rough = s.rough + .06 * a; s.lin = R.fill(s.lin, s.mask, 24)
def R_curve(p):
    from skin import curve
    return curve(p, 5)

def slim_brows(s, k, half=.0034, up=.0012):
    """The brows that came with the skin: only a band along their middle stays, the rest becomes the skin above them."""
    m, f = k.m, k.f; p = s.p; lum = s.lin[s.mask].mean(1); new = s.lin[s.mask].copy()
    for e in (m['eye_L'], m['eye_R']):
        x, z = (p[:, 0] - e[0]) / f, (p[:, 2] - e[2]) / f; zone = (np.abs(x) < .034) & (z > .0085) & (z < .040) & (p[:, 1] < e[1] + .03); ids = np.nonzero(zone)[0]; xb = np.linspace(-.032, .032, 17); mid, tone = [], []
        for c in xb:
            q = ids[np.abs(x[ids] - c) < .003]; light = np.quantile(lum[q], .85); dark = np.clip(light * .80 - lum[q], 0, None) + 1e-6; mid.append((dark * z[q]).sum() / dark.sum()); tone.append(np.median(new[q[lum[q] >= np.quantile(lum[q], .6)]], 0))
        mid = np.array(mid); mid = np.convolve(np.pad(mid, 2, 'edge'), (.1, .2, .4, .2, .1), 'valid') + up; tone = np.array(tone); c = np.interp(x[ids], xb, mid); skin = np.stack([np.interp(x[ids], xb, tone[:, i]) for i in range(3)], 1); wide = half * (1 - .45 * ramp(.012, .032, np.abs(x[ids]))); wob = .0007 * R.noise(p[ids], .0016, 5)
        w = ramp(wide - .0010, wide + .0026, np.abs(z[ids] - c + wob)) * ramp(.034, .030, np.abs(x[ids])) * ramp(.0085, .0110, z[ids]) * ramp(.040, .036, z[ids]) * ramp(.97, .80, lum[ids] / skin.mean(1)); new[ids] = new[ids] * (1 - w[:, None]) + skin * (.94 + .06 * R.noise(p[ids], .001, 6))[:, None] * w[:, None]
    s.lin[s.mask] = new; s.lin = R.fill(s.lin, s.mask, 24)

def brows(s, k, thick=1.0, seed=7, up=-.0035, dark=(.016, .011, .009), sparse=1.0, long=1.0):
    rng = np.random.default_rng(seed); m, f = k.m, k.f; roots, dirs, ln = [], [], []
    for sx, e in ((1, m['eye_L']), (-1, m['eye_R'])):
        lift = up + rng.normal(0, .0007); shape = np.array([(-.0165, .0165), (-.010, .0195), (0, .0220), (.010, .0232), (.018, .0205), (.0245, .0150)]) * f + (0, lift)
        from skin import curve
        c = curve(shape, 60)
        for i in range(int(330 * sparse)):
            t = rng.beta(1.15, 1.25); j = t * 58.9; a = c[int(j)] * (1 - j % 1) + c[int(j) + 1] * (j % 1); half = np.interp(t, [0, .12, .45, .75, 1], [.0024, .0036, .0033, .0022, .0007]) * thick * f; v = np.clip(rng.normal(0, .5), -1.15, 1.15)
            x, z = a[0], a[1] + v * half
            hit = k.tree.ray_cast(Vector((e[0] + sx * x, -.5, e[2] + z)), Vector((0, 1, 0)), 1.0)[0]
            if hit is None: continue
            ang = np.interp(t, [0, .1, .3, .6, 1], [1.45, 1.15, .62, .18, -.35]) - .35 * v + rng.normal(0, .14); roots.append(np.array(hit)); dirs.append(np.array((sx * math.cos(ang), 0, math.sin(ang)))); ln.append(rng.uniform(.0048, .0078) * long * f * (1 - .35 * t))
    # Under the hairs the skin is a little darker.
    p = s.p; und = np.zeros(len(p))
    from skin import line, curve
    for sx, e in ((1, m['eye_L']), (-1, m['eye_R'])):
        shape = np.array([(-.0150, .0170), (-.008, .0200), (.002, .0222), (.011, .0228), (.018, .0202), (.0235, .0155)]) * f + (0, up); w, t = line(p, curve(shape * (sx, 1) + (e[0], e[2])), .0030 * thick * f); und = np.maximum(und, w * ramp(1.02, .5, t) * ramp(-.05, .2, t) * (p[:, 1] < e[1] + .04))
    s.lin[s.mask] *= (1 - .42 * min(1, sparse) * und)[:, None]
    paint_hairs(s, k, roots, dirs, ln, 1.35, dark, .88, 9e-5, .06, seed)

def stubble(s, k, amount, seed=9, dark=(.02, .017, .016), grey=0.0, long=.0011, zone=None):
    """A shaved beard: a cool shade under the skin and the cut ends of hairs."""
    if amount <= 0: return
    p = s.p; z = s.fields['jaw'] if zone is None else zone; z = z * np.clip(.75 + .5 * R.noise(p, .013, seed), 0, 1.2)
    d1, _, who = R.cells(p, .00115, seed + 3); dot = ramp(.30, .12, d1) * (who < .8)
    a = np.clip(z * amount * (.26 + .55 * dot), 0, .85); g = (who < grey * .8)[:, None]; col = np.where(g, .30, np.array(dark)); lin = s.lin[s.mask]
    lin = lin * (1 - .16 * amount * z[:, None] * np.array((1.0, .8, .62))); s.lin[s.mask] = lin * (1 - a[:, None]) + col * a[:, None]; s.ht = s.ht + dot * z * amount * 3e-5; s.lin = R.fill(s.lin, s.mask, 24)

# ---------------------------------------------------------------- eyes and lashes
def eyeball(mesh, k, side, gaze=(0, 0)):
    """The front of an eyeball with the bulge of the cornea; turns about eye_L / eye_R."""
    c = k.h.joints['eye_' + side]; r = getattr(k.h, 'eye_r_' + side) * .985; iris = .40 * r; rings = [0, .20, .34, .42, .50, .72, .98, 1.28]; n = 14; at, no, px = [], [], []
    x0, y0, size = EYES[side]; gx, gz = gaze
    def pt(a, b):
        d = np.array((math.sin(a) * math.cos(b), -math.cos(a), math.sin(a) * math.sin(b))); q = r * math.sin(a) / iris; bulge = .0011 * max(0, 1 - q * q * .82) if q < 1.105 else 0.0
        v = d * r; v[1] -= bulge; return v
    for i, a in enumerate(rings):
        for j in range(n if i else 1):
            b = math.tau * j / n; p = pt(a, b); e1 = pt(a + .02, b) - pt(max(a - .02, 0), b); nn = p / np.linalg.norm(p)
            if 0 < a < .5:
                t = np.array((-math.sin(b), 0, math.cos(b))); nn = np.cross(t, e1); nn /= np.linalg.norm(nn); nn = nn if nn @ p > 0 else -nn
            at.append(p); no.append(nn); px.append((x0 + size / 2 + size * .49 * a / rings[-1] * math.cos(b), y0 + size / 2 - size * .49 * a / rings[-1] * math.sin(b)))
    tri = [(0, 1 + (j + 1) % n, 1 + j) for j in range(n)]
    for i in range(1, len(rings) - 1):
        a = 1 + (i - 1) * n; b = a + n
        for j in range(n): q = (j + 1) % n; tri += [(a + j, a + q, b + q), (a + j, b + q, b + j)]
    # A little turn: nobody looks exactly ahead.
    A = np.array(at); N = np.array(no); cx, sx = math.cos(gx), math.sin(gx); cz, sz = math.cos(gz), math.sin(gz); M = np.array(((cx, -sx, 0), (sx, cx, 0), (0, 0, 1))) @ np.array(((1, 0, 0), (0, cz, -sz), (0, sz, cz)))
    A, N = A @ M.T + c, N @ M.T; t = tri[len(tri) // 2]; g = np.cross(A[t[1]] - A[t[0]], A[t[2]] - A[t[0]]); tri = tri if g @ N[t[0]] > 0 else [(a, c_, b) for a, b, c_ in tri]
    mesh.add(A, N, px, tri, 40, bone={'eye_' + side: 1.0}); return iris / r, rings[-1]

def paint_eye(col, orm, nor, side, iris_a, edge, seed=1, brown=(.030, .0135, .0065), tired=.4, yellow=.3):
    """Sclera, iris, pupil, and the shade the lids throw (occlusion)."""
    x0, y0, size = EYES[side]; yy, xx = np.mgrid[0:size, 0:size] + .5; dx = (xx - size / 2) / (size * .49) * edge; dy = -(yy - size / 2) / (size * .49) * edge; a = np.hypot(dx, dy); b = np.arctan2(dy, dx); p = np.stack([dx.ravel(), dy.ravel(), np.zeros(size * size)], 1)
    ia = math.asin(min(.99, iris_a)); q = a / ia; ns = lambda c, s_, o=1: R.noise(p, c, s_ + seed * 13, o).reshape(size, size)
    white = R.to_linear(np.array((176, 164, 152)) / 255.0) * np.array((1, 1 - .05 * yellow, 1 - .20 * yellow)); c = np.ones((size, size, 3)) * white * (1 + .05 * ns(.25, 1))[..., None]
    side_ = ramp(.40, 1.05, np.abs(dx)); vein = np.zeros((size, size), np.float32); rng = np.random.default_rng(seed + (0 if side == 'L' else 50)); L, W = [], []
    for i in range(46):
        s_ = rng.choice((-1, 1)); y = rng.uniform(-.75, .75); x = 1.22 * s_; path = []
        for t in range(9): path.append((x, y)); x -= s_ * rng.uniform(.05, .10); y += rng.normal(0, .045)
        L.append([(size / 2 + u / edge * size * .49, size / 2 - v / edge * size * .49) for u, v in path]); W.append(np.linspace(1.4, .4, 9))
    R.strokes(vein, np.array(L), np.array(W), np.linspace(.8, .1, 9)[None] * np.ones((46, 1))); c = c * (1 - (vein * (.25 + .3 * tired))[..., None] * np.array((.15, .8, .8))); c = c * (1 - (side_ * (.10 + .22 * tired))[..., None] * np.array((.25, 1, 1.1)))
    fib = R.noise(np.stack([np.cos(b).ravel() * 1.0, np.sin(b).ravel() * 1.0, (q * .06).ravel()], 1), .055, seed + 5, 3).reshape(size, size)
    ir = np.array(brown) * (1.0 + .55 * fib + .9 * ramp(.95, .45, q) * ramp(.25, .5, q))[..., None] * np.array((1, 1, 1)); ir = ir * (1 - .75 * ramp(.80, 1.0, q))[..., None]; lim = ramp(1.10, .93, q)[..., None]; c = c * (1 - lim) + ir * lim; pup = ramp(.36, .31, q)[..., None]; c = c * (1 - pup) + .0025 * pup
    col[y0:y0 + size, x0:x0 + size, :3] = R.to_srgb(c); col[y0:y0 + size, x0:x0 + size, 3] = 1
    occ = 1 - .62 * ramp(.12, .62, dy + .10 * dx * dx) - .30 * ramp(.30, .75, -dy) - .42 * ramp(.62, 1.15, np.abs(dx)); orm[y0:y0 + size, x0:x0 + size] = np.stack([np.clip(occ, .15, 1), np.where(q < 1.1, .06, .16 + .04 * ns(.05, 9)), np.full_like(a, .3), np.zeros_like(a)], 2)
    out = q > 1.1; nor[y0:y0 + size, x0:x0 + size] = np.stack([.02 * ns(.05, 21) * out, .02 * ns(.05, 22) * out, np.ones_like(a)], 2)      # (the bulge is in the mesh)

def lid_edges(h):
    """The edge of the lids: where the base mesh's outer skin meets the lining. {side: (upper (n, 3), lower (n, 3))} from the nose outwards."""
    from skin import island
    own = {}; kind = [island(u) for u in h.uv]
    for i, f in enumerate(h.faces):
        for a, b in zip(f, f[1:] + f[:1]): own.setdefault((min(a, b), max(a, b)), []).append(kind[i])
    pts = {v for e, k in own.items() if set(k) == {'head', 'eye'} for v in e}; out = {}
    for s, sx in (('L', 1), ('R', -1)):
        ids = [i for i in pts if h.at[i][0] * sx > 0]; p = h.at[ids]; c = h.joints['eye_' + s]; inner, outer = p[(p[:, 0] * sx).argmin()], p[(p[:, 0] * sx).argmax()]
        t = (p[:, 0] - inner[0]) / (outer[0] - inner[0]); mid = inner[2] + (outer[2] - inner[2]) * t; up = p[p[:, 2] >= mid - 1e-5]; lo = p[p[:, 2] <= mid + 1e-5]
        out[s] = tuple(along(q[np.argsort(q[:, 0] * sx)], 13) for q in (up, lo)); 
    return out

def lid_paint(s, k, line=.85):
    """What shows when the eyes close: the hidden part of the upper lid in the tone of the skin over it, and a dark line of lash roots on its edge."""
    from mathutils.kdtree import KDTree
    ed = lid_edges(k.h); p = s.p; lin = s.lin[s.mask]
    for q, sx in (('L', 1), ('R', -1)):
        near = np.nonzero(np.linalg.norm(p - k.h.joints['eye_' + q], axis=1) < .034 * k.f)[0]; P = p[near]
        for e, up in ((ed[q][0], True), (ed[q][1], False)):
            c = along(e, 160); t = KDTree(160); [t.insert(Vector(a), i) for i, a in enumerate(c)]; t.balance(); hit = [t.find(Vector(a)) for a in P]; d = np.array([a[2] for a in hit]); u = np.array([a[1] for a in hit]) / 159; over_ = P[:, 2] - c[(u * 159).astype(int)][:, 2]; out = u if up else u
            if up:
                skin = lin[near]; band = (d > .0085 * k.f) & (d < .0125 * k.f) & (over_ > .004) & (u > .08) & (u < .92); tone = np.median(skin[band], 0) * np.array((.93, .84, .82)) if band.sum() > 50 else None
                if tone is not None: w = (ramp(.0105 * k.f, .0050 * k.f, d) * ramp(-.0012, .0006, over_) * ramp(0, .10, u) * ramp(1, .90, u) * .85)[:, None]; own = np.clip(skin.mean(1) / np.maximum(np.median(skin[(d < .006)].mean(1)), 1e-4), .8, 1.15)[:, None]; lin[near] = skin * (1 - w) + tone * own * w
            a = ramp(.0013 * k.f, .0004 * k.f, d) * (line * (.45 + .55 * ramp(.15, .45, u)) if up else .35 * line * ramp(.2, .6, u)) * (.8 + .2 * R.noise(P, .0009, 5)); a = np.clip(a, 0, 1)[:, None]; lin[near] = lin[near] * (1 - a) + np.array((.020, .013, .011)) * a
    s.lin[s.mask] = lin; s.lin = R.fill(s.lin, s.mask, 24)

def lid_shut(h):
    """Radians the upper lids turn about the eyes until they meet the lower ones."""
    ed = lid_edges(h); out = []
    for q in 'LR':
        c = h.joints['eye_' + q]; a, b = (ed[q][i][5:8].mean(0) - c for i in (0, 1)); out.append(math.atan2(a[2], -a[1]) - math.atan2(b[2], -b[1]))
    return sum(out) / 2

def lashes(mesh, k, long=1.0):
    ed = lid_edges(k.h); f = k.f
    for s, sx in (('L', 1), ('R', -1)):
        c = k.h.joints['eye_' + s]
        for q, strip, L, lift, bone in ((ed[s][0], 'lash', .0078 * long, .35, {'lid_' + s: 1.0}), (ed[s][1], 'lash_low', .0036 * long, -.42, {'head': 1.0})):
            out = q - c; out[:, 2] *= .25; out /= np.linalg.norm(out, axis=1, keepdims=True); d = out + np.array((0, 0, lift)); d /= np.linalg.norm(d, axis=1, keepdims=True); L = L * f
            base = q - out * .0004; mid = base + d * L * .5 - np.array((0, 0, .0010 if lift > 0 else -.0004)); tip = base + d * L + np.array((0, 0, .0014 if lift > 0 else -.0004)); x0, x1, y0, y1 = STRIP[strip]; u = np.linspace(x0, x1, len(q))
            up = np.cross(np.gradient(q, axis=0), d); up /= np.linalg.norm(up, axis=1, keepdims=True); up = up * np.sign(up[:, 2:3] + 1e-9)
            px = np.stack([np.stack([u, np.full(len(q), y0 + (y1 - y0) * v)], 1) for v in (0, .5, 1)]); mesh.grid(np.stack([base, mid, tip]), np.stack([up * .5 + out] * 3), px, 80, bone=bone)

# ---------------------------------------------------------------- hair styles
def sheet(mesh, k, cols, rows, lift, tile, v=(0, .9), keep_v=None, loose=0.0, strip='full', rough=.0009, seed=1, bone=None, closed=False, into=None, least=.0004, fold=1):
    """The shell: cols = [(root, mid, end) directions]; lift(s, t) metres over the skin; tile = columns to one width of the strip."""
    if LEVEL: q = {1: 2, 2: 4, 3: 8}[LEVEL]; cols = [cols[int(round(i))] for i in np.linspace(0, len(cols) - 1, max(3, len(cols) // q + 1))]; keep_v = None if keep_v is None else [.02] * len(cols); rows = {1: 6, 2: 5, 3: 3}[LEVEL]; tile = {1: 3, 2: 2, 3: 1}[LEVEL]; v = (max(v[0], .03), min(v[1], .86)); rough = 0
    rng = np.random.default_rng(seed); n = len(cols); at = np.zeros((rows, n, 3)); ts = np.linspace(0, 1, rows) ** 1.45; wide_ = max(1, round(n / 16)); few = rng.normal(0, 1, (4, n)); few = few + .7 * np.roll(few, 1, 1); few += .8 * np.repeat(rng.normal(0, 1, (4, n // wide_ + 2)), wide_, 1)[:, :n]; few /= 1.5
    bump = np.stack([np.interp(ts, (0, .3, .65, 1), few[:, j]) for j in range(n)], 1)      # (grooves between the locks: they run along the combing, wander and join)
    if closed: bump[:, -1] = bump[:, 0]
    for j, (a, m, b) in enumerate(cols):
        s = j / (n - 1)
        for i, t in enumerate(ts): at[i, j] = k.out(bend(a, m, b, t), max(least, lift(s, t) + rough * bump[i, j] * min(1, t * 4) * min(1, (1 - t) * 5 + .15)))[0]
    if into is not None:      # its borders go down into the hair it lies on (into: that shell's points), or one looks in between
        r_, c_ = into.shape[:2]; tree = BVHTree.FromPolygons([Vector(p) for p in into.reshape(-1, 3)], [(i * c_ + j, i * c_ + j + 1, (i + 1) * c_ + j + 1, (i + 1) * c_ + j) for i in range(r_ - 1) for j in range(c_ - 1)]); sv = np.linspace(0, 1, n)
        for i in range(rows):
            for j in range(n):
                w = max(ramp(.34, .0, sv[j]), ramp(.84, 1.0, sv[j]) * ramp(.0, .25, ts[i]), ramp(.70, 1.0, ts[i]))
                if w <= 0: continue
                d = at[i, j] - k.c; far = np.linalg.norm(d); d /= far; hit = tree.ray_cast(Vector(k.c), Vector(d), .4)[0]; goal = far if hit is None else np.linalg.norm(np.array(hit) - k.c) - .0022
                if hit is None: q_ = k.out(d, .0002)[0]; goal = np.linalg.norm(q_ - k.c)
                at[i, j] = k.c + d * (far * (1 - w) + min(far, goal) * w)
    du = np.gradient(at, axis=1); dv = np.gradient(at, axis=0); no = np.cross(du, dv); no /= np.maximum(np.linalg.norm(no, axis=2, keepdims=True), 1e-9); out = at - k.c; no *= np.sign((no * out).sum(2, keepdims=True)); flip = (np.cross(du, dv) * out).sum() > 0
    if closed: at[:, 0] = at[:, -1] = .5 * (at[:, 0] + at[:, -1]); e = no[:, 0] + no[:, -1]; no[:, 0] = no[:, -1] = e / np.linalg.norm(e, axis=1, keepdims=True)
    run = np.arange(rows) / (rows - 1) * fold; run = np.where(run.astype(int) % 2 == 0, run % 1, 1 - run % 1); run[-1] = 1; along_ = ts if fold == 1 else run      # (fold: the strip runs down and up again, for a pattern as short as curls)
    x0, x1, y0, y1 = STRIP[strip]
    for a in range(0, n - 1, tile):
        b = min(n - 1, a + tile); c = np.arange(a, b + 1); X = x0 + (x1 - x0) * (c - a) / tile; vv = np.array([[v[0] if keep_v is None else keep_v[j] for j in c]] * rows); Y = y0 + (y1 - y0) * (vv + (v[1] - vv) * along_[:, None]); px = np.stack([np.broadcast_to(X, Y.shape), Y], 2)
        mesh.grid(at[:, a:b + 1], no[:, a:b + 1], px, 80, loose=(np.broadcast_to((loose * ts ** 2)[:, None], Y.shape) if loose else 0.0), flip=flip, bone=bone)
    return at, no

def table(rows, n):
    """rows: [(place 0..1, root, mid, end)] -> n columns between them."""
    s = np.array([r[0] for r in rows], float); s = (s - s[0]) / (s[-1] - s[0]); out = []
    for q in np.linspace(0, 1, n):
        i = min(np.searchsorted(s, q, 'right') - 1, len(rows) - 2); t = (q - s[i]) / (s[i + 1] - s[i]); u = [np.asarray(a, float) / np.linalg.norm(a) for a in rows[i][1:]]; w = [np.asarray(a, float) / np.linalg.norm(a) for a in rows[i + 1][1:]]
        out.append(tuple(slerp(a, b, t) for a, b in zip(u, w)))
    return out

def over(mesh, k, cols, count, lift, seed, strips=('thick', 'loose', 'thin'), odds=(.45, .35, .2), width=(.010, .019), span=(.15, .30), extra=(.0004, .0014), segs=5, edge=0, side=(.01, .99), loose=.05, dive=.0024, reach=0.0):
    """Loose cards where the shell ends (edge 0: where its lines begin, 1: where they end), within the part `side` of it. From
    behind one sees heads from half a metre: no card may end on crown or back, so the inner end goes down under the shell."""
    if LEVEL > 1: return
    if LEVEL: count, segs, width = count // 4, 4, (width[0] * 1.5, width[1] * 1.5)
    rng = np.random.default_rng(seed); n = len(cols)
    for c in range(count):
        s = rng.uniform(*side) * (n - 1); i = int(s); f = s - i; a, m, b = (slerp(cols[i][q], cols[min(i + 1, n - 1)][q], f) for q in range(3)); L = rng.uniform(*span); e = rng.uniform(*extra); line, nn = [], []; lean = rng.normal(0, .015)
        for q in np.linspace(0, 1, segs):
            t = L * q if edge == 0 else 1 - L * (1 - q) + reach * q * e / extra[1] * (.25 + .75 * ramp(.0, .30, abs(2 * s / (n - 1) - 1)));      # (less in the middle of the nape, where the lines run steeply down the neck)
            inner = q if edge == 0 else 1 - q; d = bend(a, m, b, t); p, no = k.out(d + np.array((0, lean * q, 0)), max(.0002, lift(s / (n - 1), t) + e * math.sin(math.pi * min(1, .15 + (1 - inner) * .8)) - dive * ramp(.55, 1.0, inner))); line.append(p); nn.append(no)
        card(mesh, line, nn, rng.uniform(*width), rng.choice(strips, p=odds), part=(0, .98), curl=.10, loose=loose * rng.uniform(.3, 1), twist=rng.normal(0, .08))

def woman_back(mesh, k, line, part=0.0, knot=(0, 1.0, -.30), volume=.0065, seed=1, cols=50, rows=15, cards=12, wisps=10, relaxed=.0):
    """Hair parted (at x = part, metres) and drawn back to a knot at the back: what bun, plait and pony tail begin with."""
    knot = np.asarray(knot, float); knot = knot / np.linalg.norm(knot); f = k.f
    for sx in (1, -1):
        P = line.pts[sx]; D = [slerp(k.direction(p), np.array((0, .45, .9)) / 1.006, .018) for p in P]; off = part / .09; g = lambda y, z, x=.10: knot + np.array((sx * x, y, z))
        front = slerp(k.direction(line._ray((part, -.5, P[0][2]), (0, 1, 0))), np.array((off, .45, .9)), .018)
        rows_ = [(0, (off * .2 - sx * .05, .985, .12), (-sx * .05, 1, -.02), g(0, .20, -.05)), (.045, (off * .7, .88, .47), (sx * .04, .97, .16), g(0, .18, .02)), (.075, (off, .62, .80), (sx * .22, .88, .40), g(0, .16, .05)), (.13, (off, .25, .97), (sx * .72, .55, .52), g(0, .14, .08)), (.22, (off, -.20, .98), (sx * .84, .30, .50), g(0, .11, .10)), (.32, (off, -.52, .86), (sx * .90, .14, .42), g(0, .08, .12)),
            (.38, front, (sx * .92, .06, .34), g(0, .05, .13)), (.46, D[2] if abs(D[2][0] - off) > .1 else D[3], (sx * .96, .06, .24), g(0, .02, .14)), (.54, D[3], (sx * .98, .12, .16), g(0, -.01, .14)), (.60, D[5], (sx * .98, .28, .06), g(0, -.03, .14)), (.67, D[6], (sx * .94, .34, .02), g(0, -.05, .13)), (.74, D[8], (sx * .88, .50, -.04), g(0, -.07, .12)), (.84, D[9], (sx * .70, .74, -.16), g(0, -.10, .10)), (.92, D[11], (sx * .36, .90, -.38), g(0, -.12, .06)), (1.0, D[13] * np.array((0, 1, 1)) - np.array((sx * .012, 0, 0)), (-sx * .012, .95, -.42), g(0, -.13, .01))]
        C = table(rows_, cols); wob = np.random.default_rng(seed + sx + 5)
        def lift(s, t, v=volume): return .0013 + v * (.15 + .85 * ramp(-.02, .17, s) if s < .17 else 1) * (1 - .45 * ramp(.5, 1, s)) * ramp(0, .20, t) * (1 + .25 * math.sin(3 * t)) + .004 * ramp(.7, 1, t) + relaxed * ramp(.0, .3, t) * ramp(1, .5, t) * ramp(.3, .45, s) * ramp(.75, .6, s)
        keep = [.030 if s < .37 else 0.0 for s in np.linspace(0, 1, cols)]
        sheet(mesh, k, C, rows, lift, 7, keep_v=keep, seed=seed + sx + 1)
        over(mesh, k, C, cards, lift, seed * 7 + sx + 2, strips=('loose', 'thin'), odds=(.5, .5), side=(.40, .74), extra=(.0001, .0006), width=(.008, .014))
        # Short hairs at the brow and before the ears that the comb did not take.
        rng = np.random.default_rng(seed * 11 + sx + 3); hl = line.curve(sx, 200)
        for i in rng.integers(6, 88, wisps):
            q = hl[i]; n = k.near(q)[1]; t = i / 125; go = np.array((sx * (.3 + .3 * t), .75, .5 - 1.1 * t)) + rng.normal(0, .3, 3); go -= n * (go @ n); go /= np.linalg.norm(go); L = rng.uniform(.018, .040); pts = [q + go * L * u + n * (.0008 + .0035 * math.sin(u * 2.4)) + np.array((0, 0, -.006 * u * u)) for u in np.linspace(0, 1, 5)]; card(mesh, pts, [n] * 5, rng.uniform(.006, .010), 'wisp' if rng.random() < .6 else 'thin', taper=(1, 1))
    # Hairs too short for the knot hang at the nape and behind the ears.
    if not LEVEL:
        rng = np.random.default_rng(seed * 13 + 1)
        for i in range(20):
            sx = rng.choice((1, -1)); q = line.curve(sx, 200)[rng.integers(150, 199)]; q, n, _ = k.near(q + np.array((0, 0, rng.uniform(.007, .015)))); go = np.array((-sx * rng.uniform(-.2, .5), .25, rng.uniform(-1.3, -.5))); go -= n * (go @ n); go /= np.linalg.norm(go); L = rng.uniform(.018, .034); card(mesh, [q + go * L * u + n * (.0006 + .0022 * math.sin(u * 2.6)) for u in np.linspace(0, 1, 4)], [n] * 4, rng.uniform(.007, .012), 'wisp', taper=(1, 1))
    p, n = k.out(knot, .006); return p, n

def gather(mesh, at, n, size=.021):
    """Where the hair is drawn together: a low dome that closes the middle."""
    n = np.asarray(n, float); tube(mesh, np.array([at + n * d for d in (-.010, -.003, .003, .006)]), np.array((1.05, 1.0, .72, .10)) * size, segs=9, v=(.10, .85), u_span=.6)

def tube(mesh, path, radius, turn=0.0, segs=9, flat=1.0, bones=None, v=(0.02, .9), strip='full', loose=None, up=(0, 0, 1), u_span=.55):
    """A lock of hair as a round strand: strands of the strip run along it, turned round it by `turn` in all."""
    if LEVEL: q = np.unique(np.linspace(0, len(path) - 1, max(3, len(path) // {1: 2, 2: 3, 3: 7}[LEVEL])).round().astype(int)); radius = np.broadcast_to(radius, len(path))[q]; path = np.asarray(path)[q]; loose = None if loose is None else np.asarray(loose)[q]; segs = {1: 6, 2: 5, 3: 3}[LEVEL]
    path = np.asarray(path, float); n = len(path); t = np.gradient(path, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True); a = np.asarray(up, float); side = np.zeros_like(path)
    for i in range(n): s_ = np.cross(t[i], a) if i == 0 else side[i - 1] - t[i] * (side[i - 1] @ t[i]); side[i] = s_ / np.linalg.norm(s_)
    other = np.cross(t, side); radius = np.broadcast_to(radius, n); at = np.zeros((n, segs + 1, 3)); no = at.copy(); px = np.zeros((n, segs + 1, 2)); x0, x1, y0, y1 = STRIP[strip]; q = np.linspace(0, 1, n)
    for j in range(segs + 1):
        b = math.tau * j / segs; d = side * math.cos(b) + other * math.sin(b) * flat; nn = side * math.cos(b) * flat + other * math.sin(b); at[:, j] = path + d * radius[:, None]; no[:, j] = nn; px[:, j] = np.stack([np.full(n, x0 + (x1 - x0) * u_span * j / segs), y0 + (y1 - y0) * (v[0] + (v[1] - v[0]) * q)], 1)
    g = np.cross(at[0, 1] - at[0, 0], at[1, 0] - at[0, 0]); bone = None if bones is None else [bones(path[i]) for i in range(n) for _ in range(segs + 1)]
    mesh.grid(at, no, px, 80, bone=bone, loose=(np.repeat(np.asarray(loose)[:, None], segs + 1, 1) if loose is not None else 0.0), flip=(g @ no[0, 0]) < 0)

def bun(mesh, k, at, n, size=.034, seed=1):
    """A coil of hair pinned at the back."""
    rng = np.random.default_rng(seed); n = n / np.linalg.norm(n); up = np.array((0, 0, 1.0)); a = np.cross(up, n); a /= np.linalg.norm(a); b = np.cross(n, a); turns = 1.75; N = 30; gather(mesh, at - n * .004, n, size * .92); path = []; rad = []
    for i in range(N):
        t = i / (N - 1); r = size * (.72 - .70 * t); w = turns * math.tau * t + .5; path.append(at + a * r * math.cos(w) * 1.08 + b * r * math.sin(w) + n * (.003 + .013 * t ** .8 - .017 * ramp(.16, 0, t) - .004 * ramp(.8, 1, t))); rad.append((.0125 - .001 * t) * (1 - .25 * t ** 6) * (.75 + .25 * min(1, t * 6)))
    tube(mesh, path, rad, segs=8, up=n, v=(.10, .88), u_span=.85)
    for i in range(10):      # hairs that stand off it
        w = rng.uniform(0, math.tau); r = size * rng.uniform(.6, 1.0); s = rng.choice((-1, 1)); pts = [at + (a * math.cos(w + s * u * 1.5) * 1.08 + b * math.sin(w + s * u * 1.5)) * r * (1 + .06 * math.sin(3 * u)) + n * (.014 + .012 * (1 - r / size) * 2 + .004 * math.sin(3 * u)) for u in np.linspace(0, 1, 6)]; nn = [(p - at) + n * .01 for p in pts]; card(mesh, pts, [q / np.linalg.norm(q) for q in nn], rng.uniform(.007, .012), 'thin' if i % 2 else 'loose', part=(0, 1), curl=.1)

def tail_path(k, at, n, length, side=0.0):
    """From the knot down over the nape and the back, clear of the body."""
    h = k.h; p = np.array(at) + n * .006; pts = [p.copy()]; d = n * .55 + np.array((0, 0, -.6)); d /= np.linalg.norm(d); step = .012; body = BVHTree.FromPolygons([Vector(q) for q in h.body], h.faces)
    for i in range(int(length / step)):
        d = d + np.array((side * .02, 0, -.22)); d /= np.linalg.norm(d); p = p + d * step
        for tree in (k.tree, body):
            q, m_, _, dist = tree.find_nearest(Vector(p), .08)
            if q is not None:
                q, m_ = np.array(q), np.array(m_); gap = (p - q) @ m_
                if gap < .019: p = p + m_ * (.019 - gap)
        pts.append(p.copy())
    return along(pts, len(pts))

def tail_bones(k):
    j = k.h.canon; z = [j['hair1'][2], j['hair2'][2], j['hair3'][2]]
    def f(p):
        if p[2] >= z[0]: return {'head': 1.0} if p[2] > z[0] + .02 else {'head': .5, 'hair1': .5}
        if p[2] >= z[1]: t = (z[0] - p[2]) / (z[0] - z[1]); return {'hair1': 1 - t * .5, 'hair2': t * .5} if t < 1 else {'hair2': 1.0}
        t = min(1, (z[1] - p[2]) / max(z[1] - z[2], .01)); return {'hair1': .5 * (1 - t) ** 2, 'hair2': 1 - .5 * (1 - t) ** 2 - t * .6, 'hair3': t * .6}
    return f

def plait(mesh, k, at, n, length=.34, thick=.0125, seed=1, tie=True):
    """Three strands, one over the other."""
    gather(mesh, at, n)
    P = tail_path(k, at, n, length + .06); Q = len(P); N = 6 * int(length / .05); path = along(P, N); t_ = np.gradient(path, axis=0); t_ /= np.linalg.norm(t_, axis=1, keepdims=True); side = np.cross(t_, np.array((0, 1.0, 0))); side[:, 0] = np.where(np.abs(side[:, 0]) < .2, .2, side[:, 0]); side /= np.linalg.norm(side, axis=1, keepdims=True); back = np.cross(side, t_); back *= np.sign(back[:, 1:2] + 1e-9)
    s = np.linspace(0, 1, N); girth = thick * (1.10 - .50 * s ** 1.4); end = int(N * .86); w = s * length / .050 * math.tau * .5; bones = tail_bones(k); loose = (s * 120).tolist()
    for q in range(3):
        a = w + q * math.tau / 3; off = side * (np.sin(a) * girth * 1.02)[:, None] + back * (np.sin(2 * a) * girth * .52)[:, None]; tube(mesh, (path + off)[:end], girth[:end] * .80, segs=6, bones=bones, v=(.05, .9), loose=np.array(loose)[:end], up=back[0], u_span=.6)
    if tie: ring = path[end - 2:end + 1]; tube(mesh, along(ring, 4), girth[end] * 1.15, segs=8, bones=bones, up=back[0]); 
    rng = np.random.default_rng(seed)
    for c in range(9): 
        a = c / 9 * math.tau; pts = [path[min(N - 1, end - 1 + i)] + (side[-1] * math.cos(a) + back[-1] * math.sin(a)) * girth[end] * (.45 + .25 * i / 3) for i in range(0, N - end, max(1, (N - end) // 4))]; card(mesh, pts, [side[-1] * math.cos(a) + back[-1] * math.sin(a)] * len(pts), .014, 'thick', part=(.35, 1), bone=[bones(p) for p in pts for _ in range(3)], curl=.12)
    return path

def ponytail(mesh, k, at, n, length=.26, seed=1, cards=32, thick=.016):
    gather(mesh, at, n)
    P = tail_path(k, at, n, length); N = 9; path = along(P, N); bones = tail_bones(k); rng = np.random.default_rng(seed); t_ = np.gradient(path, axis=0); t_ /= np.linalg.norm(t_, axis=1, keepdims=True); side = np.cross(t_, np.array((0, 1.0, .01))); side /= np.linalg.norm(side, axis=1, keepdims=True); side *= np.sign(side[:, :1] + 1e-9); back = np.cross(side, t_); back *= np.sign(back[:, 1:2] + 1e-9)
    s = np.linspace(0, 1, N); fat = thick * np.interp(s, [0, .08, .35, .75, 1], [.55, .72, 1.05, .85, .30]); tube(mesh, path, fat * .84, segs=9, flat=.80, bones=bones, v=(.08, 1.0), up=back[0], loose=s * 160, u_span=.98)
    for c in range(cards):
        a = rng.uniform(-.3, math.pi + .3) if c % 4 else rng.uniform(math.pi, math.tau); r = rng.uniform(.75, 1.05); q0 = rng.uniform(0, .25); sel = along(path[int(q0 * N):], 7); fa = np.interp(np.linspace(q0, 1, 7), s, fat); sd = side[-1]; bk = back[N // 2]; nn = sd * math.cos(a) + bk * math.sin(a); fly = rng.uniform(0, .008) * np.linspace(0, 1, 7) ** 2
        pts = sel + (sd * math.cos(a) + bk * math.sin(a) * .7) * (fa * r + .0015 + fly)[:, None]; card(mesh, pts, [nn] * 7, rng.uniform(.012, .022), rng.choice(('thick', 'thick', 'loose', 'thin')), curl=.12, bone=[bones(p) for p in pts for _ in range(3)], loose=.7)
    tube(mesh, along(path[:2], 4)[:2] + (path[1] - path[0]) * .12, .0112, segs=8, bones=bones, flat=.9, up=back[0])

def loose(mesh, k, line, part=0.0, length=.20, volume=.008, seed=1, wave=.0, cards=46):
    """Hair worn open: from the parting behind the ears and down over the shoulders to the back."""
    import worn as W
    rng = np.random.default_rng(seed); nc, nr, nh = 36, 9, 10; h = k.h; ear = (k.m['ear_L'][1] + k.m['ear_R'][1]) / 2; off = part / .09
    for sx in (1, -1):
        P = line.pts[sx]; D = [slerp(k.direction(p), np.array((0, .45, .9)) / 1.006, .018) for p in P]; front = slerp(k.direction(line._ray((part, -.5, P[0][2]), (0, 1, 0))), np.array((off, .45, .9)), .018)
        C = table([(0, D[6], (sx * .96, .16, .12), (sx * .90, .36, -.20)), (.10, D[5], (sx * .95, .22, .22), (sx * .88, .42, -.22)), (.22, D[3], (sx * .93, .18, .36), (sx * .82, .54, -.24)), (.36, front, (sx * .90, .12, .46), (sx * .74, .66, -.26)), (.5, (off, -.50, .87), (sx * .88, .20, .52), (sx * .62, .78, -.28)), (.66, (off, -.05, 1.0), (sx * .78, .48, .52), (sx * .44, .90, -.30)), (.82, (off, .45, .92), (sx * .50, .82, .40), (sx * .22, .97, -.32)), (1, (off * .6 - sx * .03, .80, .62), (off * .3 - sx * .05, .98, .20), (-sx * .05, 1, -.32))], nc)
        def lift(s, t): return .0013 + volume * ramp(0, .25, t) * (.55 + .45 * ramp(0, .3, s)) + .003 * ramp(.6, 1, t)
        top = np.zeros((nr, nc, 3)); ts = np.linspace(0, 1, nr)
        for j, (a, m, b) in enumerate(C):
            for i, t in enumerate(ts): top[i, j] = k.out(bend(a, m, b, t), lift(j / (nc - 1), t))[0]
        fall = [top[-1]]; ends = length * (1 + .10 * np.sin(np.linspace(0, 9, nc) + seed) - .12 * (1 - np.linspace(0, 1, nc)))
        for i in range(1, nh + 1):
            t = i / nh; row = fall[-1].copy()
            for j in range(nc):
                q = top[-1, j]; x = np.linspace(0, 1, nc)[j]; p = np.array((q[0] * (1 - .16 * math.sin(math.pi * min(1, t * 1.2))) , q[1] + .012 * t * (1 - x), q[2] - ends[j] * t)); o = np.array((0, h.canon['neck'][1] - .01, p[2])); d = p - o; rr = np.linalg.norm(d[:2]); d = d / max(rr, 1e-6)
                if p[2] < h.neck + .035:      # over the shoulder: on it, not through it
                    hit = [w.ray_cast(Vector((p[0], p[1] + .004, h.neck + .10)), Vector((0, 0, -1)), .5)[0] for w in W._surface(k)]; hit = [w[2] for w in hit if w is not None]
                    if hit and max(hit) + .014 > p[2]: go = np.array((0, 1.0, 0)); a_ = W._outer(k, np.array((p[0], 0.0, p[2])), go, .3); p = np.array((p[0] * .96, (a_[1] if a_ is not None else p[1]) + .014, p[2]))
                elif rr < .055: p = o + d * .055
                row[j] = p + np.array((wave * math.sin(9 * t + 3 * x), wave * math.cos(8 * t + 5 * x), 0)) * t
            fall.append(row)
        at = np.concatenate([top, np.array(fall[1:])]); n_ = len(at)
        for _ in range(2): g = at.copy(); g[nr - 1:-1] = .5 * at[nr - 1:-1] + .25 * (at[nr - 2:-2] + at[nr:]); at = g
        du, dv = np.gradient(at, axis=1), np.gradient(at, axis=0); no = np.cross(du, dv); no /= np.maximum(np.linalg.norm(no, axis=2, keepdims=True), 1e-9); mid = np.stack([np.zeros(n_), np.full(n_, k.c[1] - .02), np.minimum(at[:, :, 2].mean(1), k.c[2])], 1)[:, None]; out = at - mid; no *= np.sign((no * out).sum(2, keepdims=True)); flip = (np.cross(du, dv) * out).sum() > 0
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(at, axis=0), axis=2).mean(1))]); run = run / run[-1]; low = np.clip((h.neck + .055 - at[..., 2]) / .06, 0, 1)
        def bone(z): t = float(np.clip((h.neck + .055 - z) / .07, 0, 1)); return {'head': 1 - t * .85, 'chest': t * .6 + 1e-4, 'neck': t * .25 + 1e-4}
        x0, x1, y0, y1 = STRIP['full']; tile = 10
        for a in range(0, nc - 1, tile):
            b = min(nc - 1, a + tile); c = np.arange(a, b + 1); X = x0 + (x1 - x0) * (c - a) / tile; Y = y0 + (y1 - y0) * (.02 + .97 * run)[:, None] * np.ones((1, len(c))); mesh.grid(at[:, a:b + 1], no[:, a:b + 1], np.stack([np.broadcast_to(X, Y.shape), Y], 2), 80, loose=(low[:, a:b + 1] * 70), flip=flip, bone=[bone(q[2]) for q in at[:, a:b + 1].reshape(-1, 3)])
            # Its inner side, seen past the neck from the front (backs are not drawn).
            i_ = nr - 2; inner = at[i_:, a:b + 1] - no[i_:, a:b + 1] * .0008; mesh.grid(inner, -no[i_:, a:b + 1], np.stack([np.broadcast_to(X, Y.shape), Y], 2)[i_:], 80, loose=(low[i_:, a:b + 1] * 70), flip=not flip, bone=[bone(q[2]) for q in inner.reshape(-1, 3)])
        if LEVEL > 1: continue
        for c in range(cards // (4 if LEVEL else 1)):
            j = rng.integers(1, nc - 1) if c % 6 else 0; a = nr - 1 + rng.integers(0, 3); b = n_ - (0 if rng.random() < .6 else rng.integers(1, 4)); ln = at[a:b, j] + no[a:b, j] * (.0012 + rng.uniform(0, .004) * np.linspace(.2, 1, b - a)[:, None]) + np.array((rng.normal(0, .004), 0, 0)); ln = ln[::2]; ln[0] = ln[0] - no[a, j] * .004; card(mesh, ln, list(no[a:b, j][::2]), rng.uniform(.012, .022), rng.choice(('thick', 'loose', 'thin'), p=(.45, .35, .2)), curl=.1, loose=.25, bone=[bone(q[2]) for q in ln for _ in range(3)])

def round_cut(k, line, top=.90, wide=.0):
    """Lines from the crown down to the edge of the hair, all round; both sides begin on the same line over the middle, or the head is open there."""
    crown = np.array((0, .42, top)); out = []
    for a in np.linspace(-1, 1, 41):
        sx = 1 if a >= 0 else -1; q = abs(a); C = line.curve(sx, 201); d = k.direction(C[int((.985 - q * .985) * 200)]); st = crown + np.array((sx * wide * (.15 * ramp(0, .2, q) + .6 * q) * ramp(1.0, .72, q), .35 * (1 - q) - .75 * q, -.05 - .04 * q)); st /= np.linalg.norm(st); out.append((st, slerp(st, d, .5), d))
    return out

def crop(mesh, k, line, top=.012, side=.0016, seed=1, tufts=380, curl=False, long=(.014, .026), lean=(.1, -.6, .5), rise=.24):
    """Cut close at sides and back, longer on top and standing up a little; curl: round locks instead."""
    und = round_cut(k, line); rng = np.random.default_rng(seed)
    def lift(s, t): return .0011 * ramp(1.0, .9, t) + .0002 + side * ramp(1.03, .88, t) + top * .62 * ramp(.86, .30, t) * ramp(-.4, .05, t)
    sheet(mesh, k, und, 15, lift, 5, v=(.10, 1.0), seed=seed, rough=.0009 if not curl else .0030, closed=True)
    if curl and not LEVEL: sheet(mesh, k, und, 10, lambda s, t: lift(s, t) + .0012 * ramp(1.0, .8, t), 2, v=(.06, .94), seed=seed, rough=.0030, closed=True, strip='curl', fold=3)      # (curls all over, on the closed hair; the cards only break the outline)
    if LEVEL > 1: return
    if not curl: over(mesh, k, und, tufts // 14, lift, seed + 9, strips=('loose', 'thin', 'tuft2', 'thick'), odds=(.35, .25, .2, .2), width=(.008, .014), extra=(.0002, .0010), segs=4, span=(.10, .2), edge=1); tufts = tufts // 10
    n = tufts // (3 if LEVEL else 1); lean = np.asarray(lean, float)
    for i in range(n):
        j = rng.uniform(0, len(und) - 1.001) if curl else (len(und) - 1.001) * (rng.uniform(0, .20) if i % 2 else rng.uniform(.80, 1)); a, m, b = und[int(j)]; t = rng.beta(1.0, 1.15) * (.92 if abs(2 * j / (len(und) - 1) - 1) > .72 else .56) if curl else rng.uniform(.70, .92); d = bend(a, m, b, t) + rng.normal(0, .06, 3); d /= np.linalg.norm(d); s_ = j / (len(und) - 1); q, nn = k.out(d, lift(s_, t) * (.75 if not curl else rng.uniform(.6, 1.15))); here = ramp(.86, .35, t); L = rng.uniform(*long) * (.45 + .55 * here)
        go = lean + rng.normal(0, .28 if not curl else .8, 3); go[0] += .5 * np.sign(d[0]) * abs(d[0]); go = go * here + np.array((d[0] * .5, .35, -.9)) * (1 - here); go -= nn * (go @ nn); go /= max(np.linalg.norm(go), 1e-6); up = rise * here + .05; pts = []
        for u in np.linspace(0, 1, 4): pts.append(q + go * L * u * math.cos(up * (1 - .4 * u)) + nn * (L * u * math.sin(up) * (1 - .45 * u) + (.004 * here * math.sin(math.pi * u) if curl else 0)))
        if not curl or here > .05: pts[0] = pts[0] - nn * .002; pts[-1] = pts[-1] - nn * ((pts[-1] - q) @ nn + .0015) * (1.0 if curl else .5)
        wide = rng.uniform(.010, .017) * (1.7 if LEVEL else 1); card(mesh, pts, [nn] * 4, wide, 'curl' if curl else rng.choice(('tuft', 'tuft2', 'loose', 'thin'), p=(.0, .15, .45, .40)), curl=0, twist=rng.normal(0, .12), loose=.05, taper=(.9, .7))

def cropped(s, k, seed=3, count=9000, tones=((.13, .12, .108), (.19, .178, .16), (.065, .058, .052))):
    """Short stubble drawn on the skin where the scalp's paint is."""
    rng = np.random.default_rng(seed); w = np.clip(s.scalp_dark, 0, 1) * ramp(k.c[1] - .060, k.c[1] - .040, s.p[:, 1]) * ramp(k.c[2] + .034, k.c[2] + .016, s.p[:, 2]); ids = rng.choice(len(w), count, p=w / w.sum()); q = s.p[ids]; back = ramp(k.c[1] - .01, k.c[1] + .05, q[:, 1]); d = np.stack([np.zeros(count), .8 - 1.0 * back, -.55 - .4 * back], 1) + rng.normal(0, .16, (count, 3)); ln = rng.uniform(.0022, .0042, count); of = rng.integers(0, len(tones), count)
    for i, tone in enumerate(tones): paint_hairs(s, k, q[of == i], d[of == i], ln[of == i], 1.1, tone, .75, 5e-5, .1, seed + i)

def fringe(mesh, k, line, band=.026, side=.0040, seed=1, cards=90, up=.9):
    """What a bald man keeps: a band over the ears and round the back."""
    cols = []
    for a in np.linspace(-1, 1, 37):
        sx = 1 if a >= 0 else -1; q = abs(a); i = int((.99 - q * .60) * 200); C = line.curve(sx, 201); d = k.direction(C[i]); h = band * (1 + up * ramp(.75, .25, q)); hi = d + np.array((0, 0, h / .095)); hi /= np.linalg.norm(hi); st = hi + np.array((0, -.10 * q, 0)); st /= np.linalg.norm(st); cols.append((st, d))
    st = np.array([c[0] for c in cols]); d = np.array([c[1] for c in cols])
    for _ in range(14): st[1:-1] = .5 * st[1:-1] + .25 * (st[:-2] + st[2:]); st[:, 2] = np.maximum(st[:, 2], d[:, 2] + .012 / .095)
    st /= np.linalg.norm(st, axis=1, keepdims=True); cols = [(a, slerp(a, b, .5), b) for a, b in zip(st, d)]
    def lift(s, t): e = ramp(.0, .12, min(s, 1 - s)); return .0004 - .0018 * max(ramp(.14, .0, t), 1 - e) + side * e * ramp(0, .35, t) * ramp(1.05, .7, t)      # (it grows out of the skin and runs out before the ears)
    if LEVEL > 1: sheet(mesh, k, cols, 5, lambda s, t: lift(s, t) * .4, 5, v=(0, 1.0), seed=seed)
    sheet(mesh, k, cols, 8, lift, 5, v=(0, 1.0), seed=seed, rough=.0006, least=-.0014) if LEVEL < 2 else None
    over(mesh, k, cols, cards // 3, lift, seed + 1, strips=('tuft', 'loose', 'thin'), odds=(.15, .45, .4), width=(.005, .009), span=(.20, .35), extra=(.0001, .0005), segs=4, edge=1, side=(.10, .90), loose=.0)
    over(mesh, k, cols, cards // 2, lift, seed + 2, strips=('loose', 'thin', 'wisp'), odds=(.3, .45, .25), width=(.007, .012), span=(.35, .6), extra=(.0002, .0008), segs=4, edge=0, side=(.04, .96), loose=.0)

def jaw(k, p, low=.022, cheek=0.0):
    """Where a beard grows, 0..1, for points (n, 3)."""
    m, f = k.m, k.f; x, y, z = np.asarray(p, float).T; ear = (m['ear_L'][1] + m['ear_R'][1]) / 2; mz = m['mouth'][2]; q = np.clip((y - m['mouth'][1]) / max(ear - .020 - m['mouth'][1], 1e-3), 0, 1)
    top = mz + (.004 + .036 * q ** 1.6 + .012 * cheek * ramp(0, .5, q) + .040 * ramp(.80, .98, q)) * f; lip = np.hypot((x - m['mouth'][0]) / 1.9, (z - mz) + .002) ; inner = ramp(.0125 * f, .0150 * f, lip)
    return ramp(top + .005, top - .008, z) * ramp(k.m['neck'] + low, k.m['neck'] + low + .014, z) * ramp(ear - .009, ear - .026, y) * np.where(y < m['mouth'][1] + .03, inner, 1)

def beard(mesh, s, k, long=.010, seed=1, cards=260, cheek=0.0, dense=1.0, low=.022, paint=True, grey=0.0):
    """Hairs drawn close on the skin and cards that fall from them; long = metres of hair at the chin."""
    rng = np.random.default_rng(seed); m = k.m
    if paint:
        w = jaw(k, s.p, low, cheek); w = w * (kind(s) == 0); a = np.clip(w * (.66 + .16 * R.noise(s.p, .006, seed, 2)) * min(1, dense), 0, .92); s.lin[s.mask] = s.lin[s.mask] * (1 - a[:, None]) + (np.array((.022, .017, .014)) * (1 - grey) + .12 * grey) * a[:, None]; s.rough = s.rough + .08 * a
        idx = np.nonzero(w > .12)[0]; idx = idx[rng.random(len(idx)) < np.minimum(1, 9000 * dense / len(idx)) * w[idx]]; r = s.p[idx]; d = np.stack([np.sign(r[:, 0]) * .1 + rng.normal(0, .25, len(r)), rng.normal(-.15, .2, len(r)), -np.ones(len(r))], 1); w_ = np.digitize(np.clip(grey + rng.normal(0, .12, len(r)), 0, 1), (.15, .35, .5, .65, .85)) if grey else np.zeros(len(r), int); ln = rng.uniform(.003, .006, len(r))
        for on, tone in [(w_ == q, tuple(np.array((.018, .014, .012)) * (1 - g) + np.array((.22, .205, .185)) * g)) for q, g in enumerate((0, .25, .42, .58, .75, .95)) if (w_ == q).any()]: paint_hairs(s, k, r[on], d[on], ln[on], 1.3, tone, .85, 8e-5, .2, seed + 1)
    if LEVEL > 1 or long <= .006: return
    # (On the cheeks and under the jaw single cards stood off as blots: there the hairs are only drawn.)
    at = np.asarray(k.at); w = jaw(k, at, low + .012, cheek) * ramp(m['mouth'][2] + .012, m['mouth'][2] - .010, at[:, 2]) * ramp(-.62, -.25, np.asarray(k.no)[:, 2]); w = w * ramp(.052, .026, np.abs(at[:, 0])) * ramp(m['mouth'][1] + .042, m['mouth'][1] + .026, at[:, 1]); ids = np.nonzero(w > .12)[0]; n = cards // (3 if LEVEL else 1); ids = rng.choice(ids, n, p=w[ids] / w[ids].sum()); ids = ids[np.argsort(at[ids][:, 2])]
    for i in ids:
        q = at[i] + rng.normal(0, .002, 3); q, nn, i_ = k.near(q); nn = k._smooth(q, i_); nn /= np.linalg.norm(nn); chin = ramp(.055, .012, abs(q[0])) * ramp(m['mouth'][2] - .004, m['mouth'][2] - .022, q[2]); L = long * (.55 + .75 * chin) * rng.uniform(.8, 1.2); go = np.array((np.sign(q[0]) * .12 + rng.normal(0, .18), -.10 + .25 * (1 - chin), -1.0)); go -= nn * (go @ nn) * .75; go /= np.linalg.norm(go); pts = [q + go * L * u + nn * (.0004 + .24 * L * math.sin(math.pi * .62 * u)) for u in np.linspace(0, 1, 4)]
        card(mesh, pts, [nn] * 4, rng.uniform(.006, .011) * (1.7 if LEVEL else 1), 'beard' if rng.random() < .40 else 'beard2', bone={'jaw': .9, 'head': .1} if q[2] < m['mouth'][2] else {'head': .7, 'jaw': .3}, taper=(.9, .75), curl=.1)
def kind(s):
    from skin import kind_of
    return kind_of(s)

def groove(mesh, k, one, two, under, s1, s2):
    """Between the two sides of a parting: closed a little under them, or one looks along it through the head's outline."""
    if LEVEL > 1: return
    n = 15 if not LEVEL else 7; a = one[int(round(.36 * (len(one) - 1)))]; b = two[int(round(.40 * (len(two) - 1)))]; pick = lambda q, s: np.stack([np.interp(np.linspace(0, s, n) * (len(q) - 1), np.arange(len(q)), q[:, c]) for c in range(3)], 1); a, b = pick(a, s1), pick(b, s2)
    inn = lambda q, d: q - (q - k.c) / np.linalg.norm(q - k.c, axis=1, keepdims=True) * d
    at = np.stack([inn(a, .0008), inn(.75 * a + .25 * b, .0010), inn(.5 * a + .5 * b, .0022), inn(.25 * a + .75 * b, .0010), inn(b, .0008)]); far = np.linalg.norm(at - k.c, axis=2); at = k.c + (at - k.c) * (np.maximum(far, [[np.linalg.norm(k.out((q - k.c) / np.linalg.norm(q - k.c), .0022)[0] - k.c) for q in r_] for r_ in at]) / far)[..., None]
    du, dv = np.gradient(at, axis=1), np.gradient(at, axis=0); no = np.cross(du, dv); no /= np.maximum(np.linalg.norm(no, axis=2, keepdims=True), 1e-9); out = at - k.c; no *= np.sign((no * out).sum(2, keepdims=True)); x0, x1, y0, y1 = STRIP['full']
    px = np.stack(np.broadcast_arrays(x0 + (x1 - x0) * np.linspace(.05, .95, n)[None], y0 + (y1 - y0) * np.linspace(.22, .42, 5)[:, None]), 2); mesh.grid(at, no, px, 80, flip=(np.cross(du, dv) * out).sum() > 0)
    # The hair over it is lined: from in front one looked in at the parting and out through its far side, which is not drawn.
    for q in (one, two, under):
        r, c = (7, 15) if not LEVEL else (4, 7); q = q[np.linspace(0, len(q) - 1, r).round().astype(int)][:, np.linspace(0, q.shape[1] - 1, c).round().astype(int)]; d = (q - k.c) / np.linalg.norm(q - k.c, axis=2, keepdims=True); q = q - d * .0022
        du, dv = np.gradient(q, axis=1), np.gradient(q, axis=0); mesh.grid(q, -d, np.stack(np.broadcast_arrays(x0 + (x1 - x0) * np.linspace(.1, .9, c)[None], y0 + (y1 - y0) * np.linspace(.12, .30, r)[:, None]), 2), 80, flip=(np.cross(du, dv) * -d).sum() > 0)

def man_short(mesh, k, line, part=.032, top=.013, side=.0045, nape=.0022, seed=1, cards=105, full=1.0, back_cards=70, shell=True, strips=None, wild=1.0):
    """Short back and sides, longer on top, combed over from a parting at x = part (their left is plus)."""
    s_ = 1 if part >= 0 else -1; P, Q = line.pts[s_], line.pts[-s_]; D, E = [k.direction(p) for p in P], [k.direction(p) for p in Q]; f = k.f; o = abs(part) / .09; sg = np.array((s_, 1, 1.0))
    # Under: from the crown down to the edge all round, tips fading into the skin.
    crown = np.array((0, .42, .90)); und = []
    for a in np.linspace(-1, 1, 41):
        sx = 1 if a >= 0 else -1; q = abs(a); C = line.curve(sx, 201); i = int((.985 - q * .79) * 200); d = k.direction(C[i]); st = crown + np.array((sx * .62 * (.3 * min(1, q * 8) + q), .12 * (1 - q) - .75 * q, -.05 - .06 * q)); und.append((st, slerp(st, d, .5), d))
    def low(s, t): edge = (nape + (side - nape) * ramp(.0, .7, abs(2 * s - 1))) * (.10 + .90 * ramp(1.0, .80, abs(2 * s - 1))); return edge * .35 * ramp(1.0, .9, t) + (.0040 * full * (1 - t) ** 1.4 + edge) * ramp(-.05, .30, t) * ramp(1.02, .75, t) + .0004
    under, _ = sheet(mesh, k, und, 15, low, 5, v=(.10, 1.0), seed=seed, rough=.0007)
    over(mesh, k, und, back_cards, low, seed + 1, strips=('thin', 'loose', 'wisp'), odds=(.45, .25, .30), width=(.008, .013), span=(.12, .22), extra=(.0002, .0010), segs=4, edge=1, reach=.045)
    m = lambda *v: np.array(v) * sg
    hair = lambda x: k.direction(line._ray((s_ * x, -.5, np.interp(abs(x), [0, .018, .036, .050], [P[0][2], P[1][2], P[2][2], P[3][2]])), (0, 1, 0)))
    rows_ = [(0, m(o * .8, .60, .80), m(-.30, .62, .78), m(-.86, .55, .22)), (.16, m(o, .15, .98), m(-.30, .22, .98), m(-.96, .22, .30)), (.32, m(o * 1.02, -.30, .93), m(-.25, -.12, 1.0), m(-.98, .02, .36)), (.44, hair(abs(part) * .95), m(-.12, -.34, .98), m(-.98, -.10, .40)), (.62, hair(.006), m(-.32, -.32, .92), m(-.98, .02, .38)), (.80, hair(-.024), m(-.60, -.26, .80), m(-.97, .15, .34)), (.93, hair(-.046), m(-.80, -.18, .62), m(-.95, .30, .26)), (1.0, slerp(E[4], crown, .03), slerp(E[4], m(-.93, .25, .35), .5), m(-.94, .38, .24))]
    T = table(rows_, 36)
    def high(s, t): return .0008 + top * full * ramp(0, .48, t) * ramp(1.0, .50, t) * (1 + .25 * ramp(.3, .6, s)) * ramp(1.15, .8, s) * ramp(-.12, .28, s) + (side + .0022) * ramp(.3, .75, t) * ramp(1.01, .74, t)      # (the ends dip into the short hair of the sides)
    if shell: one, _ = sheet(mesh, k, T, 11, high, 7, v=(0, .99), seed=seed + 2, rough=.0014 * wild, into=under)
    over(mesh, k, T, cards // 4, high, seed + 3, strips=('thick', 'loose', 'tuft2', 'thin'), odds=(.35, .3, .2, .15), width=(.009, .017), extra=(.0003 * wild, .0016 * wild), side=(.46, .97), span=(.25, .5))
    rows_ = [(0, m(o * .8, .60, .80), m(.45, .66, .60), m(.80, .60, .12)), (.4, m(o, .15, .98), m(.70, .18, .74), m(.97, .20, .24)), (.75, m(o * 1.02, -.30, .93), m(.72, -.18, .68), m(.96, -.04, .30)), (.88, hair(abs(part) * 1.05), m(.74, -.32, .60), m(.93, -.16, .30)), (1.0, slerp(D[3], crown, .02), m(.86, -.20, .44), m(.95, .02, .20))]
    L = table(rows_, 15)
    def left(s, t): return .0012 + top * .22 * full * ramp(0, .4, t) * ramp(1.0, .4, t) * ramp(-.12, .3, s) + (side + .0016) * ramp(.3, .75, t) * ramp(1.01, .74, t)
    if shell: two, _ = sheet(mesh, k, L, 8, left, 7, v=(.02, .99), seed=seed + 4, rough=.001, into=under); groove(mesh, k, one, two, under, .44, .88)
    over(mesh, k, L, cards // 14, left, seed + 5, strips=('thick', 'loose', 'tuft2'), odds=(.4, .35, .25), width=(.009, .015), extra=(.0002, .0010), segs=4, side=(.80, .98), span=(.25, .45))

def baby(mesh, k, line, count=60, seed=1, long=(.010, .024), back=.55, reach=300):
    """Fine short hairs along the edge, some lying back, some their own way: no cut-out line."""
    if LEVEL: return
    rng = np.random.default_rng(seed)
    for sx in (1, -1):
        c = line.curve(sx, 400)
        for i in rng.integers(45, reach, count // 2):
            q = c[i] + rng.normal(0, .0012, 3); q, n, _ = k.near(q); t = i / 400; go = np.array((sx * (.2 + .35 * t), back + .3 * t, .75 - 1.2 * t)) + rng.normal(0, .33, 3); go -= n * (go @ n); go /= np.linalg.norm(go); L = rng.uniform(*long); at = q - go * .003; pts = [at + go * L * u + n * (.0004 + .0022 * u) for u in (0, .5, 1)]; card(mesh, pts, [n] * 3, rng.uniform(.009, .015), 'wisp', u=((0, .5), (.5, 1), (0, 1))[rng.integers(3)], taper=(1, 1))

def moustache(mesh, s, k, thick=1.0, seed=1, grey=0.0, wide=.88, some=0, paint=True):
    """Between nose and lip: hairs drawn on the skin and three rows of small cards over them."""
    if LEVEL > 1: return      # (what is drawn on the skin is enough from there)
    paint = paint and not LEVEL
    rng = np.random.default_rng(seed); m, f = k.m, k.f; half = (m['mouth_L'][0] - m['mouth_R'][0]) / 2 * 1.02 * wide; mx = m['mouth'][0]; z1 = m['nose'][2] - .0085 * f; z0 = m['mouth'][2] + .0065 * f; roots, dirs, ln = [], [], []
    def spot(u, v): # u -1..1 across, v 0 (nose) .. 1 (lip)
        x = mx + u * half; zt = z1 - .0085 * f * abs(u) ** 1.6; zb = z0 - .0075 * f * abs(u) ** 2.2; hit = k.tree.ray_cast(Vector((x, -.5, zt + (zb - zt) * v)), Vector((0, 1, 0)), 1.0)[0]; return None if hit is None else np.array(hit)
    for i in range(int(900 * thick)):
        u = rng.uniform(-1, 1); u = np.sign(u) * abs(u) ** .85; q = spot(u, rng.beta(1.3, 1.1))
        if q is None or abs(u) < .03 * rng.random() * 2: continue
        a = -1.15 + .75 * abs(u) + rng.normal(0, .15); roots.append(q); dirs.append(np.array((np.sign(u) * math.cos(a), -.1, math.sin(a)))); ln.append(rng.uniform(.0035, .0065) * f)
    if paint:
        w = rng.random(len(roots)) < grey
        for on, tone in ((~w, (.022, .017, .014)), (w, (.24, .23, .21))):
            q_ = np.nonzero(on)[0]
            if len(q_): paint_hairs(s, k, [roots[i] for i in q_], [dirs[i] for i in q_], [ln[i] for i in q_], 1.3, tone, .62, 9e-5, .08, seed)
    for r, v in enumerate((.60, .44, .27, .10)):      # from the lip upwards, each row over the one below; fewer hairs and finer cards towards the ends
        n = (20, 21, 19, 14)[r] * (3 if LEVEL else 4) // 4
        for i in range(n):
            u = (i + .5) / n * 2 - 1 + rng.normal(0, .025); u *= (.97, .95, .88, .74)[r]; q = spot(u, v + rng.normal(0, .035))
            if q is None: continue
            end = ramp(.55, 1.0, abs(u)); a = -1.30 + .92 * abs(u) + rng.normal(0, .09); go = np.array((np.sign(u) * math.cos(a), 0, math.sin(a))); nn = k.near(q)[1]; go -= nn * (go @ nn); go /= np.linalg.norm(go); L = rng.uniform(.0052, .0078) * f * (1 - .25 * end); high = (.0007 + .0004 * r) * thick * (1 - .6 * end)
            pts = []
            for t in np.linspace(0, 1, 4): p_ = q + go * L * t; g_, n_, _ = k.near(p_); pts.append(np.array(g_) + np.array(n_) * (.0002 + high * math.sin(math.pi * (.06 + .80 * t))))      # (lies along the lip, not out from it)
            bone = {'head': 1.0} if abs(u) < .75 else {'head': .8, 'jaw': .2}; card(mesh, pts, [nn] * 4, rng.uniform(.0040, .0062) * f * (1.25 if LEVEL else 1), 'stache' if rng.random() > .38 + .6 * end else 'beard2', taper=(.9, .8), some=some, bone=bone)
