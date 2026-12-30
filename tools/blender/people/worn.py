"""What people wear on the head itself: ear studs, pottu, sandal paste, spectacles. (Vertex blue says that only some have it: people.md, A3.)"""
import math
import numpy as np
from mathutils import Vector
import hair as H
from bodies import ramp
from hair import FLAT, along
SPECTACLES, PASTE, POTTU, EARRINGS, JASMINE = 16, 112, 128, 144, 160
CLOTH = (8, 1012, H.TOP + 4, H.END - 4)      # where a scarf or cap lies in the atlas: such a head needs none or little of the strips

def _place(name, n): x, y = FLAT[name]; return [(x + 22, y + 22)] * n

def _front(k, x, z):
    hit = k.tree.ray_cast(Vector((x, -.5, z)), Vector((0, 1, 0)), 1.0); return None if hit[0] is None else (np.array(hit[0]), k._smooth(np.array(hit[0]), hit[2]))

def patch(mesh, k, outline, name, some, up=.0004, rings=1):
    """A thin patch laid on the forehead: outline = [(x, z)] round its middle, metres from the point between the brows."""
    c = np.mean(outline, axis=0); pts = [c] + [c + (np.array(o) - c) * (r + 1) / rings for r in range(rings) for o in outline]; at, no = [], []
    for x, z in pts: p, n = _front(k, x, z); at.append(p + n * up); no.append(n)
    n = len(outline); tri = [(0, 1 + (i + 1) % n, 1 + i) for i in range(n)]
    for r in range(rings - 1):
        a, b = 1 + r * n, 1 + (r + 1) * n
        for i in range(n): j = (i + 1) % n; tri += [(a + i, a + j, b + j), (a + i, b + j, b + i)]
    g = np.cross(np.array(at[tri[0][1]]) - at[0], np.array(at[tri[0][2]]) - at[0]); tri = tri if g @ no[0] > 0 else [(a, c_, b) for a, b, c_ in tri]
    mesh.add(at, no, _place(name, len(at)), tri, 160, some=some)

def pottu(mesh, k, size=.0036, some=POTTU, name='pottu', up=.009):
    e = k.m['eye']; z = e[2] + (.0165 + up) * k.f; patch(mesh, k, [(size * math.cos(a), z + size * math.sin(a)) for a in np.linspace(0, math.tau, 13)[:-1]], name, some)

def sandal(mesh, k, seed=1, some=PASTE, wide=.0072):
    """A smear of sandal paste over the brows, put on with a finger."""
    rng = np.random.default_rng(seed); e = k.m['eye']; z = e[2] + .036 * k.f; n = 14
    out = [(wide * math.copysign(abs(math.cos(a)) ** .6, math.cos(a)) * rng.uniform(.9, 1.06), z + .0017 * math.copysign(abs(math.sin(a)) ** .7, math.sin(a)) * rng.uniform(.55, 1.25) + .0006 * math.cos(a)) for a in np.linspace(0, math.tau, n + 1)[:-1]]; patch(mesh, k, out, 'paste', some)

def studs(mesh, k, size=.0028, drop=0.0, some=0, name='gold'):
    """A stud in each lobe: a small dome facing outwards and a little forwards."""
    for s, sx in (('L', 1), ('R', -1)):
        lobe = k.m['lobe_' + s]; hit = k.tree.ray_cast(Vector((sx * .5, lobe[1] - .002, lobe[2] + .0065)), Vector((-sx, 0, 0)), 1.0); p = np.array(hit[0]); n = k._smooth(p, hit[2]); a = np.cross(n, (0, 0, 1.0)); a /= np.linalg.norm(a); b = np.cross(a, n); at, no = [p + n * size * .75], [n]; m = 8
        for r, q in ((.62, .62), (1.0, .05)):
            for i in range(m): w = math.tau * i / m; d = a * math.cos(w) + b * math.sin(w); at.append(p + d * size * r + n * size * q); no.append(d * r + n * (1.05 - r))
        tri = [(0, 1 + i, 1 + (i + 1) % m) for i in range(m)] + [t for i in range(m) for t in ((1 + i, 1 + m + i, 1 + m + (i + 1) % m), (1 + i, 1 + m + (i + 1) % m, 1 + (i + 1) % m))]
        g = np.cross(at[1] - at[0], at[2] - at[0]); tri = tri if g @ n > 0 else [(x, z, y) for x, y, z in tri]; mesh.add(at, no, _place(name, len(at)), tri, 200, some=some)

def rod(mesh, path, r, name, kind, some, sides=4, closed=False, flat=1.0):
    path = np.asarray(path, float); n = len(path); t = np.roll(path, -1, 0) - np.roll(path, 1, 0) if closed else np.gradient(path, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True); ref = np.array((0, 1.0, 0)) if closed else np.array((0, 0, 1.0)); a = np.cross(t, ref); a /= np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-6); b = np.cross(t, a); at, no = [], []
    for i in range(n):
        for j in range(sides): w = math.tau * (j + .5) / sides; d = a[i] * math.cos(w) + b[i] * math.sin(w) * flat; at.append(path[i] + d * r); no.append(d)
    tri = []
    for i in range(n if closed else n - 1):
        i2 = (i + 1) % n
        for j in range(sides): j2 = (j + 1) % sides; tri += [(i * sides + j, i2 * sides + j, i2 * sides + j2), (i * sides + j, i2 * sides + j2, i * sides + j2)]
    g = np.cross(at[tri[0][1]] - at[tri[0][0]], at[tri[0][2]] - at[tri[0][0]]); tri = tri if g @ no[tri[0][0]] > 0 else [(x, z, y) for x, y, z in tri]; mesh.add(at, no, _place(name, len(at)), tri, kind, some=some)

def spectacles(mesh, k, some=SPECTACLES, name='frame', wide=.0232, high=.0162, r=.0009, square=.72, down=.002):
    """Frame before the eyes, standing on the nose, sides to the ears."""
    m, f = k.m, k.f; e = m['eye']; brow = min(_front(k, sx * .030 * f, e[2] + z * f)[0][1] for sx in (1, -1) for z in (-.020, 0, .012, .018)); y0 = min(brow - .0045, _front(k, 0, e[2] - .006 * f)[0][1] - .0015); n = 18
    for s, sx in (('L', 1), ('R', -1)):
        c = np.array((e[0] + sx * .0315 * f, y0, e[2] - down * f)); ring = []
        for i in range(n):
            a = math.tau * i / n; q = lambda v: math.copysign(abs(v) ** square, v); x, z = q(math.cos(a)) * wide * f, q(math.sin(a)) * high * f * (1 + .06 * math.cos(a) * sx * -1); ring.append(c + (x, .10 * (x * sx) * .8 * max(0, x * sx) / (wide * f) + .06 * (-z) * .5, z))
        ring = np.array(ring); rod(mesh, ring, r, name, 160, some, closed=True); mid = ring.mean(0) + (0, -.0006, 0); out = np.array((0, -1.0, 0)); at = np.concatenate([[mid], ring]); no = np.tile(out, (n + 1, 1)) + (ring[:1] * 0); no[1:] += (ring - mid) * 9; tri = [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)]
        g = np.cross(at[1] - at[0], at[2] - at[0]); tri = tri if g @ out > 0 else [(x, z, y) for x, y, z in tri]; mesh.add(at, no, _place('glass', n + 1), tri, 240, some=some)
        hinge = ring[np.argmax(ring[:, 0] * sx + ring[:, 2] * .35)]; top = m['eartop_' + s]; hang = np.array((top[0] - sx * .004, top[1] + .004, top[2] + .0005)); tail = np.array((m['ear_' + s][0] - sx * .010, m['ear_' + s][1] + .020, m['ear_' + s][2] + .004))
        wide_at = max(abs(hinge[0]), abs(hang[0])) + .001; path = [hinge, hinge + (sx * .003, .006, 0), np.array((sx * (abs(hinge[0]) * .4 + wide_at * .6), (hinge[1] + hang[1]) / 2, (hinge[2] + hang[2]) / 2)), hang, tail]
        for i in (2,):
            q = path[i]; h_ = k.tree.ray_cast(Vector((sx * .5, q[1], q[2])), Vector((-sx, 0, 0)), 1.0)[0]
            if h_ is not None: q[0] = sx * max(abs(q[0]), abs(h_[0]) + .0025)
        rod(mesh, path, r * .95, name, 160, some)
    a = e + 0; gap = (.0315 - wide) * f; z = e[2] - down * f + .006 * f; rod(mesh, [np.array((e[0] + x, y0 - .0012 * (1 - abs(x) / gap), z + .002 * (1 - abs(x) / gap))) for x in np.linspace(-gap, gap, 5)], r, name, 160, some)

def jasmine(mesh, k, path, size=.0052, some=JASMINE, seed=1):
    """A string of jasmine buds along a path of points with their outward directions: [(p, n)]."""
    rng = np.random.default_rng(seed); step = {0: 1, 1: 2, 2: 3, 3: 6}[H.LEVEL]
    for i, (p, n) in enumerate(path):
        if i % step: continue
        n = np.asarray(n, float); n = n + rng.normal(0, .25, 3); n /= np.linalg.norm(n); a = np.cross(n, (.3, .2, 1.0)); a /= np.linalg.norm(a); b = np.cross(n, a); r = size * rng.uniform(.75, 1.15) * (1 if step == 1 else 1.5); c = np.asarray(p, float) + rng.normal(0, .0008, 3); at, no = [c + n * r * .9], [n]
        for w in np.arange(5) * math.tau / 5 + rng.uniform(0, 1): d = a * math.cos(w) + b * math.sin(w); at.append(c + d * r - n * r * .1); no.append(d + n * .5)
        mesh.add(at, no, _place('flower', 6), [(0, 1 + j, 1 + (j + 1) % 5) for j in range(5)], 160, some=some)

def _surface(k):
    """Head and shoulders as one thing to lay cloth on."""
    from mathutils.bvhtree import BVHTree
    if not hasattr(k, '_whole'):
        h = k.h; pts = [Vector(p) for p in h.body]; at = np.array(k.at)      # (ears are pressed to the head: cloth over them would stand off in points)
        from mathutils.kdtree import KDTree
        ids = np.nonzero(h.groups['ears'])[0]; t = KDTree(len(ids)); [t.insert(Vector(h.at[i]), int(i)) for i in ids]; t.balance()
        for sx in (1, -1):
            mine = [i for i in range(len(at)) if at[i][0] * sx > 0 and t.find(Vector(at[i]))[2] < .006]; base = np.percentile(np.abs(at[mine][:, 0]), 12) + .007; at[mine, 0] = sx * np.minimum(np.abs(at[mine][:, 0]), base)
        k._flat = BVHTree.FromPolygons([Vector(p) for p in at], k.quads)
        low = [f for f in h.faces if h.body[list(f)][:, 2].max() < h.neck + .01]; k._whole = (k._flat, BVHTree.FromPolygons(pts, low))
    return k._whole

def _outer(k, o, d, far=.35):
    """The outermost skin from o along d."""
    best = None
    for t in _surface(k):
        hit = t.ray_cast(Vector(o + d * far), Vector(-d), far)
        if hit[0] is not None: q = np.array(hit[0]); best = q if best is None or (q - o) @ d > (best - o) @ d else best
    return best

def scarf(mesh, k, seed=1, thick=.0065, high=.040, wide=.0555, low=.004, drape=(.128, .140), fold=1.0, drop=1.0):
    """A headscarf: over the forehead, round the face, crossed under the chin and laid over the shoulders."""
    m, f, h = k.m, k.f, k.h; rng = np.random.default_rng(seed); L = H.LEVEL; nc = {0: 57, 1: 31, 2: 19, 3: 9}[L]; heads = {0: 17, 1: 10, 2: 7, 3: 4}[L]; ups = {0: 6, 1: 4, 2: 3, 3: 2}[L]
    chin = min(p[2] for p in np.asarray(k.at)[(np.abs(np.asarray(k.at)[:, 0]) < .012) & (np.asarray(k.at)[:, 1] < m['mouth'][1] + .022) & (np.asarray(k.at)[:, 2] > h.neck + .03)]); z1, z0 = m['eye'][2] + high * f, chin - low; zc, hz = (z1 + z0) / 2, (z1 - z0) / 2; w = wide * f
    base = np.array((0, k.c[1], 0)); neck = h.neck
    def ring(th): return np.array((math.sin(th), -math.cos(th), 0.0))
    def place(v, th):      # v 0 crown .. 1 below the jaw, 1 .. 2 neck, 2 .. 3 shoulders
        r = ring(th)
        if v <= 1:
            ph = v * math.radians(118 if math.cos(th) < .3 else 112); d = r * math.sin(ph) + np.array((0, 0, math.cos(ph))); q = _outer(k, k.c, d); q = k.c + d * .10 if q is None else q; bun = .010 * math.exp(-((v - .62) / .16) ** 2) * ramp(-.2, -.9, math.cos(th)); return q + d * (thick + bun)
        if v <= 2: z = (k.c[2] - .100) * (2 - v) + (neck + .012) * (v - 1); o = np.array((0, base[1] * (2 - v) + (k.m['neck'] * 0 + h.canon['neck'][1]) * (v - 1), z)); q = _outer(k, o, r, .25); q = o + r * .06 if q is None else q; g = np.linalg.norm((q - o)[:2]) + thick + .006 + .003 * math.sin(5 * th + seed); hang = (.062 + .020 * abs(math.sin(th)) + .012 * max(0, -math.cos(th))) * (1 + .10 * (v - 1)); return o + r * max(g, hang * drop)
        o = np.array((0, h.canon['neck'][1], neck + .012)); t = v - 2; reach = drape[0] + (drape[1] - drape[0]) * abs(math.sin(th)); start = place(2.0, th); r0 = np.linalg.norm((start - o)[:2]); rr = r0 + (max(reach, r0 + .03) - r0) * t; p = o + r * rr; best = None
        for tr in _surface(k):
            hit = tr.ray_cast(Vector((p[0], p[1], neck + .06)), Vector((0, 0, -1)), .4)[0]
            if hit is not None: best = max(best or -9, hit[2])
        z = max(best if best is not None else -9, start[2] - 1.15 * (rr - r0) - .012) + .012 + .004 * (1 - t); return np.array((p[0], p[1], min(z, start[2] + .002 - .012 * t)))
    inside = lambda q: (abs(q[0] - m['eye'][0]) / w) ** 2.3 + (abs(q[2] - zc) / hz) ** 3.0 < 1 and q[1] < k.c[1]
    vs = np.concatenate([np.linspace(0, 1, heads), 1 + np.linspace(0, 1, ups // 2 + 2)[1:], 2 + np.linspace(0, 1, ups // 2 + 2)[1:]]); rows, opens = [], []
    # Rows of the cloth stand close where the opening for the face begins and ends, so that its edge is round there.
    fine = np.linspace(0, 1, 400); open_ = [v for v in fine if inside(place(v, 0.0))]
    if open_ and L < 3: v0, v1 = open_[0], open_[-1]; vs = np.sort(np.concatenate([[v for v in vs if min(abs(v - v0), abs(v - v1)) > .02], [v0 - .004, v0 + .008, v0 + .022] if L < 2 else [v0 - .006, v0 + .010], [v1 - .010, v1 + .006]]))
    for v in vs:
        lo, hi = {}, {}
        for sx in (1, -1):
            a, b = 0.0, 1.5
            if inside(place(v, 0.0)):
                for _ in range(13): c = (a + b) / 2; a, b = (c, b) if inside(place(v, sx * c)) else (a, c)
                lo[sx] = b
            else: lo[sx] = 0.0
        th = np.linspace(lo[1], math.tau - lo[-1], nc); rows.append([place(v, t) for t in th]); opens.append((lo[1], lo[-1]))
    at = np.array(rows); n_h = len(vs)
    # Cloth bridges hollows: it is smoothed, but never into the head.
    free = at.copy()
    for _ in range(12 if L < 1 else 5 if L < 2 else 2):
        g = free.copy(); g[1:-1, 1:-1] = .5 * free[1:-1, 1:-1] + .125 * (free[:-2, 1:-1] + free[2:, 1:-1] + free[1:-1, :-2] + free[1:-1, 2:]); wrap = [i for i in range(1, n_h - 1) if opens[i] == (0.0, 0.0)]
        for i in wrap: g[i, 0] = g[i, -1] = .5 * free[i, 0] + .25 * (free[i, 1] + free[i, -2])
        # The hem too, or single corners of it stand out as spikes.
        g[-1, 1:-1] = .5 * free[-1, 1:-1] + .25 * (free[-1, :-2] + free[-1, 2:]); g[-1, 0] = g[-1, -1] = .5 * free[-1, 0] + .25 * (free[-1, 1] + free[-1, -2])
        free = g
    for i in range(n_h):
        for j in range(nc):
            for tr in _surface(k):
                q, nn, f_, d_ = tr.find_nearest(Vector(free[i, j]), .06)
                if q is None: continue
                want = .0062 + .002 * min(1, vs[i]); have = (free[i, j] - np.array(q)) @ np.array(nn)
                if tr is k._flat and any(e < len(h.at) and h.groups['ears'][e] for e in k.quads[f_]): have = d_      # (a pressed ear is crumpled: only its distance counts)
                if have < want: w_ = free[i, j] - np.array((0, k.c[1], min(k.c[2], free[i, j][2]))); w_ /= max(np.linalg.norm(w_), 1e-6); free[i, j] = free[i, j] + w_ * min(want - have, .012)
    for _ in range(2 if L < 2 else 0): g = free.copy(); g[1:-1, 1:-1] = .5 * free[1:-1, 1:-1] + .125 * (free[:-2, 1:-1] + free[2:, 1:-1] + free[1:-1, :-2] + free[1:-1, 2:]); free = g
    v2 = np.broadcast_to(vs[:, None], at.shape[:2]); c = np.stack([np.zeros(n_h), np.full(n_h, base[1]), at[:, :, 2].mean(1)], 1)[:, None]; out = free - c; out[..., 2] *= .4; out /= np.maximum(np.linalg.norm(out, axis=2, keepdims=True), 1e-9); P_ = free.reshape(-1, 3)
    # Folds: gathered under the chin and at the sides of the neck, nearly none over the skull.
    much = np.interp(v2, [0, .5, .8, 1.2, 2, 3], [.0002, .0006, .0018, .0042, .0050, .0035]) * fold; th_ = np.linspace(0, math.tau, nc)[None]; wave = np.sin(5 * th_ + 1.3 * np.sin(v2 * 1.7 + seed) + seed) * .75 * np.clip(v2 - .6, 0, 1) + np.sin(v2 * 9 + seed) * .5 * np.clip(np.cos(th_), 0, 1) + R_noise(P_, .030, seed).reshape(v2.shape) * .5; at = free + out * (much * wave)[..., None]
    if L < 3:      # the edge at the face is folded in
        k_ = [i for i in range(n_h) if opens[i] != (0.0, 0.0)]; inner = at[:, :1].copy(); outer = at[:, -1:].copy()
        for i in k_:
            for col, e in ((inner, 0), (outer, -1)): q = at[i, e]; s_, nn, _ = k.near(q); col[i, 0] = np.array(s_) + np.array(nn) * .0006 + (at[i, e] - at[i, 1 if e == 0 else -2]) * .12
        at = np.concatenate([inner, at, outer], 1)
    du, dv = np.gradient(at, axis=1), np.gradient(at, axis=0); no = np.cross(du, dv); no[no == 0] = 1e-9; no /= np.linalg.norm(no, axis=2, keepdims=True); cc = at - np.stack([np.zeros(n_h), np.full(n_h, base[1]), np.minimum(at[:, :, 2].mean(1), k.c[2]) - .02], 1)[:, None]; no *= np.sign((no * cc).sum(2, keepdims=True)); flip = (np.cross(du, dv) * cc).sum() > 0
    seam = [i for i in range(n_h) if opens[i] == (0.0, 0.0)]
    for i in seam: m_ = 2 if at.shape[1] > nc else 0; j = no[i, m_ + 1] + no[i, -2 - m_]; no[i, :m_ + 1] = no[i, at.shape[1] - 1 - m_:] = j / max(np.linalg.norm(j), 1e-9)
    nx = at.shape[1]; x0, x1, y0, y1 = CLOTH; px = np.stack(np.broadcast_arrays(x0 + (x1 - x0) * np.linspace(0, 1, nx)[None], y0 + (y1 - y0) * np.linspace(0, 1, n_h)[:, None]), 2); n0 = len(mesh.at)
    bones = []; 
    for i in range(n_h):
        for j in range(nx): t = float(np.clip((vs[i] - .9) / 1.1, 0, 1)); bones.append({'head': 1 - t, 'neck': t * (1 - max(0, vs[i] - 2)) + 1e-4, 'chest': t * max(0, vs[i] - 2) + 1e-4})
    mesh.grid(at, no, px, 120, some=0, bone=bones, loose=(np.clip(v2.mean(1, keepdims=True) - 2, 0, 1) * .25 * np.ones((1, nx))), flip=flip)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(at, axis=0), axis=2).mean(1))]); 
    for i in range(n_h):
        for j in range(nx): mesh.two[n0 + i * nx + j] = (float(j / (nx - 1) * .62), float(.95 - run[i]))
def R_noise(p, cell, seed):
    import raster as R
    return R.noise(np.asarray(p, float), cell, seed, 2)

def under_scarf(k, high=.040, wide=.0555, low=.004, margin=.011):
    """True for skin that a scarf hides (points n, 3)."""
    m, f, h = k.m, k.f, k.h; A = np.asarray(k.at); chin = min(p[2] for p in A[(np.abs(A[:, 0]) < .012) & (A[:, 1] < m['mouth'][1] + .022) & (A[:, 2] > h.neck + .03)]); z1, z0 = m['eye'][2] + high * f + margin, chin - low - margin * 2; zc, hz = (z1 + z0) / 2, (z1 - z0) / 2; w = wide * f + margin
    def g(p): p = np.asarray(p, float); return ((np.abs(p[:, 0] - m['eye'][0]) / w) ** 2.3 + (np.abs(p[:, 2] - zc) / hz) ** 3.0 > 1) | (p[:, 1] > k.c[1] - .004)
    return g

def cap(mesh, k, line, front=.050, back=.012, tall=.034, gap=.0050, seed=1):
    """A knitted prayer cap: a low round wall, slightly domed."""
    m, f = k.m, k.f; L = H.LEVEL; nc = {0: 33, 1: 21, 2: 13, 3: 9}[L]; at = []
    def edge(th): y = -math.cos(th); return m['eye'][2] + (back + (front - back) * (1 - y) / 2) * f
    # Under it no hair is laid: it came through the knitting.
    lie = lambda i: mesh.at[i][2] - edge(math.atan2(mesh.at[i][0], -(mesh.at[i][1] - k.c[1])))
    mesh.tri[:] = [t for t in mesh.tri if mesh.kind[t[0]] != 80 or min(lie(i) for i in t) < .007]
    walls = {0: 5, 1: 3, 2: 2, 3: 2}[L]; ths = np.linspace(0, math.tau, nc); top = max(p[2] for p in np.asarray(k.at)) + .008
    base = []
    for th in ths:
        r = np.array((math.sin(th), -math.cos(th), 0)); o = np.array((0, k.c[1], edge(th))); q = _outer(k, o, r); base.append((o, r, np.linalg.norm(q - o) + gap))
    # Over the hair, not only over the skull: as wide as whatever lies under it at that side.
    hair = np.array([mesh.at[i] for i in sorted({i for t in mesh.tri if mesh.kind[t[0]] == 80 for i in t})]).reshape(-1, 3); hair = hair[hair[:, 2] > m['eye'][2] - .005]; far = np.hypot(hair[:, 0], hair[:, 1] - k.c[1]); turn = np.arctan2(hair[:, 0], -(hair[:, 1] - k.c[1])); wide_ = []
    for (o, r, d), th in zip(base, ths):
        q = (np.abs((turn - th + math.pi) % math.tau - math.pi) < .22) & (hair[:, 2] < o[2] + .03) & (hair[:, 2] > o[2] - .02); wide_.append(max(d, far[q].max() + .0028) if q.any() else d)
    wide_ = np.array(wide_[:-1])
    for _ in range(2): wide_ = np.maximum(wide_, .25 * np.roll(wide_, 1) + .5 * wide_ + .25 * np.roll(wide_, -1))
    base = [(o, r, wide_[i % len(wide_)]) for i, (o, r, _) in enumerate(base)]
    for i in range(walls + 1): t = i / walls; at.append([o + r * (d * (1 - .05 * t ** 2) - .0015 * (i == 0)) + np.array((0, 0, tall * t * (1 - .12 * math.cos(math.atan2(r[0], -r[1])) * 0))) for o, r, d in base])
    at = [np.array(a) for a in at]; rim = at[-1]; c = rim[:-1].mean(0); c[2] = max(top, rim[:, 2].max() + .004)
    for t in ((.18, .5, .8, 1.0) if L == 0 else (.4, 1.0)):
        p = rim * (1 - t) + c * t; p[:, 2] = rim[:, 2] + (c[2] - rim[:, 2]) * math.sin(min(1, t * 1.25) * math.pi / 2)
        for i, q in enumerate(p):      # (round over the skull, never through it)
            d = q - k.c; far = np.linalg.norm(d); d /= far; skin = _outer(k, k.c, d); p[i] = k.c + d * max(far, 0 if skin is None else np.linalg.norm(skin - k.c) + .0055)
        at.append(p)
    inner = np.array([o + r * (d - gap + .0012) + np.array((0, 0, .002)) for o, r, d in base]); at = np.array([inner] + at)
    du, dv = np.gradient(at, axis=1), np.gradient(at, axis=0); du[:, 0] = du[:, -1] = du[:, 0] + du[:, -1]; no = np.cross(du, dv); no[-1] = (0, 0, 1); no /= np.maximum(np.linalg.norm(no, axis=2, keepdims=True), 1e-9); cc = at - np.array((0, k.c[1], m['eye'][2])); no *= np.sign((no * cc).sum(2, keepdims=True)); flip = (np.cross(du, dv) * cc).sum() > 0
    mesh.grid(at, no, np.tile(_place('cloth', 1)[0], (at.shape[0] * nc, 1)).reshape(at.shape[0], nc, 2), 160, flip=flip)
