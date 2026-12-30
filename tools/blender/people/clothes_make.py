"""From draped cloth to a piece of the game (contract: pax/CONTRACT.md part A): one atlas, reduced meshes with hems that
have a thickness, folds and seams in the normal map, occlusion, weights, the GLB and its json. See clothes.py.

A Part is a dense mesh whose corners know their place on the flat piece (`cuv`, metres = UV2). All meshes of an outfit are
made from the same dense parts by half-edge collapse, so every vertex keeps its place on the cloth and in the atlas.
"""
import bpy, json, math, time
from pathlib import Path
import numpy as np
from mathutils import Vector
import clothes_kit as kit
from clothes_kit import sk, smooth, nearest, occlusion, normals, relax, LIB, ptr, f32, i32
import ctypes

KIND = {'skin': (0, 0), 'A': (120, 80), 'B': (120, 160), 'C': (120, 240), 'fixed': (160, 0), 'metal': (200, 0)}
MARGIN = 5     # texels round every chart

class Part:
    """x: vertices (welded), t: triangles, cuv: place on the flat piece of each corner, chart: atlas chart of each triangle,
    cut: where reducing may not merge (charts, and halves of a piece sewn to itself)."""
    def __init__(self, name, x, t, cuv, chart, cut, kind, density=1.0, some=0):
        self.name, self.x, self.t, self.cuv, self.chart, self.cut, self.kind, self.density, self.some = name, np.asarray(x, float), np.asarray(t, np.int32), np.asarray(cuv, float), np.asarray(chart), np.asarray(cut), kind, density, some
        n = len(self.x); self.keep = np.ones(n); self.loose = np.zeros(n); self.rim = 0.0; self.thick = .0016; self.share = 1.0
        self.seam = np.full(self.t.shape, 9.0); self.hem = np.full(self.t.shape, 9.0)    # metres to the nearest seam / open edge, on the flat piece
        self.along = np.zeros(self.t.shape); self.paint = None; self.weights = None; self.fine = None; self.skirt = None; self.swap = None; self.flat = None; self.hem_uv0 = 0.0; self.clear = None; self.calm = 0; self.no_rim = None; self.weights = None
    def bare(self):
        """A copy without its painter (which cannot be stored)."""
        q = Part.__new__(Part); q.__dict__ = {k: v for k, v in self.__dict__.items() if k != 'fine'}; q.fine = None; return q
    def drop(self, gone):
        """Removes triangles (mask). The new edge lies under other cloth: it gets no hem."""
        k = ~gone; cut = np.zeros(len(self.x), bool); cut[self.t[gone]] = True; on = np.zeros(len(self.x), bool); on[self.t[k]] = True; self.no_rim = (cut & on) if self.no_rim is None else self.no_rim | (cut & on)
        for a in ('t', 'cuv', 'chart', 'cut', 'seam', 'hem', 'along'): setattr(self, a, getattr(self, a)[k])

def from_cloth(c, name, kind, density=1.0, halves=(), hems=(), seams=None, skip=()):
    """halves: pieces to be cut at u = 0 for the reducing (sleeves: sewn to themselves). hems: names of the open edges
    with a turned hem. skip: pieces left out."""
    inv, n = c.welded(); x = np.zeros((n, 3)); m = np.bincount(inv, minlength=n); np.add.at(x, inv, c.x); x /= m[:, None]
    t = inv[c.t]; ok = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
    names = [p.name for p in c.pieces]
    for s in skip: ok &= c.chart != names.index(s)
    cut = c.chart * 2
    for h in halves: k = names.index(h); cut = np.where((c.chart == k) & (c.uv[c.t][:, :, 0].mean(1) > 0), k * 2 + 1, cut)
    p = Part(name, x, t[ok], c.uv[c.t[ok]], c.chart[ok], cut[ok], kind, density); p.names = names
    sewn = {e for a, b, _ in c.seams for e in (a, b)}
    for k, q in enumerate(c.pieces):
        tri = p.chart == k
        if not tri.any(): continue
        uv = p.cuv[tri].reshape(-1, 2)
        for key, lines in (('seam', [l for n_, l in q.edges if (q.name, n_) in sewn]), ('hem', [l for n_, l in q.edges if n_ in hems])):
            if not lines: continue
            best = np.full(len(uv), 9.0); al = np.zeros(len(uv))
            for l in lines:
                a, b = l[:-1], l[1:]; d = b - a; L = np.maximum((d ** 2).sum(1), 1e-12); s0 = np.concatenate([[0], np.cumsum(np.sqrt(L))])[:-1]
                for s in range(0, len(uv), 4000):
                    u = uv[s:s + 4000, None]; f = np.clip(((u - a) * d).sum(2) / L, 0, 1); dd = np.linalg.norm(u - (a + d * f[..., None]), axis=2); j = dd.argmin(1); v = dd[np.arange(len(j)), j]
                    w = v < best[s:s + 4000]; best[s:s + 4000][w] = v[w]; al[s:s + 4000][w] = (s0[j] + f[np.arange(len(j)), j] * np.sqrt(L[j]))[w]
            getattr(p, key)[tri] = best.reshape(-1, 3)
            if key == 'hem': p.along[tri] = al.reshape(-1, 3)
    p.cloth = c; return p

def from_grid(name, rows, kind, uv, density=1.0, close=False, **more):
    """A part from a grid of points rows[i][j]; uv[i][j] in metres."""
    g = np.asarray(rows, float); u = np.asarray(uv, float); n, m = g.shape[:2]; idx = np.arange(n * m).reshape(n, m); t = []
    for i in range(n - 1):
        for j in range(m - 1): a, b, c, d = idx[i, j], idx[i, j + 1], idx[i + 1, j + 1], idx[i + 1, j]; t += [(a, b, c), (a, c, d)]
    t = np.array(t); flat = u.reshape(-1, 2); return Part(name, g.reshape(-1, 3), t, flat[t], np.zeros(len(t), int), np.zeros(len(t), int), kind, density, **more)

def halves(t, cuv, chart):
    """Cuts charts (for the reducing only) until no vertex has two places in one of them: a tube unrolled, like an arm's skin,
    has its cut line twice."""
    cut = np.unique(chart, return_inverse=True)[1].astype(int); todo = list(range(cut.max() + 1)); top = cut.max() + 1
    while todo:
        c = todo.pop(); m = np.nonzero(cut == c)[0]
        if len(m) < 2: continue
        v = t[m].ravel(); q = cuv[m].reshape(-1, 2); o = np.argsort(v, kind='stable'); v, q = v[o], q[o]; first = np.concatenate([[True], v[1:] != v[:-1]]); start = np.maximum.accumulate(np.where(first, np.arange(len(v)), 0)); d = q - q[start]; far = np.linalg.norm(d, axis=1); w = far > 1e-5
        if not w.any(): continue
        k = d[w][far[w].argmax()]; at = ((q[start][w][far[w].argmax()] + q[w][far[w].argmax()]) / 2) @ k; side = cuv[m].mean(1) @ k > at
        if side.all() or not side.any(): side = cuv[m].mean(1) @ k > np.median(cuv[m].mean(1) @ k)
        if side.all() or not side.any():      # (cannot be parted by a line: those triangles alone)
            side = np.zeros(len(m), bool); side[o[w] // 3] = True
            if side.all(): side[1:] = False
        cut[m[side]] = top; todo += [c, top]; top += 1
    return cut

def body_part(body, keep_face, name='skin', density=1.6):
    """The visible skin with MakeHuman's own unwrap, its islands as charts, scaled to metres."""
    t = body.t[keep_face]; uv = body.uv[keep_face].astype(float); used = np.unique(t); back = np.full(len(body.v), -1); back[used] = np.arange(len(used)); t = back[t]; x = body.v[used].astype(float)
    # islands: triangles that share a vertex at the same uv
    key = np.round(uv.reshape(-1, 2), 5); _, k = np.unique(np.concatenate([key, t.reshape(-1, 1)], 1), axis=0, return_inverse=True); k = k.reshape(-1, 3); par = np.arange(k.max() + 1)
    def find(i):
        while par[i] != i: par[i] = par[par[i]]; i = par[i]
        return i
    for a, b, c in k: par[find(a)] = find(b); par[find(b)] = find(c)
    isl = np.array([find(a) for a in k[:, 0]]); _, chart = np.unique(isl, return_inverse=True); cuv = uv.copy(); size = np.ones(chart.max() + 1)
    for c in range(chart.max() + 1):
        m = chart == c; e = x[t[m]]; A = np.linalg.norm(np.cross(e[:, 1] - e[:, 0], e[:, 2] - e[:, 0]), axis=1).sum(); q = uv[m]; B = np.abs(kit.cross2(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])).sum(); size[c] = math.sqrt(A / max(B, 1e-12)); cuv[m] = q * size[c]
    p = Part(name, x, t, cuv, chart, halves(t, cuv, chart), 'skin', density); p.source_uv = uv; p.size = size; p.weights = body.w[used]; return p

# ---------------------------------------------------------------- the atlas
def pack(parts, size):
    """Places every chart (upright, turned by a quarter when that packs better) at one scale for all, times the part's density."""
    boxes = []
    for i, p in enumerate(parts):
        for c in np.unique(p.chart):
            q = p.cuv[p.chart == c].reshape(-1, 2); lo, hi = q.min(0), q.max(0); boxes.append((i, int(c), lo, (hi - lo) * p.density, hi))
    def fit(s):
        todo = sorted(boxes, key=lambda b: -max(b[3])); free = [(0, 0, size, size)]; out = {}
        for i, c, lo, wh, hi_ in todo:
            w, h = int(math.ceil(wh[0] * s)) + 2 * MARGIN, int(math.ceil(wh[1] * s)) + 2 * MARGIN; best = None
            for x, y, W, H in free:
                for turn, (a, b) in ((0, (w, h)), (1, (h, w))):
                    if a <= W and b <= H:
                        score = (min(W - a, H - b), max(W - a, H - b))
                        if best is None or score < best[0]: best = (score, x, y, a, b, turn)
            if best is None: return None
            _, x, y, a, b, turn = best; out[(i, c)] = (x + MARGIN, y + MARGIN, turn, lo, hi_); new = []
            for X, Y, W, H in free:
                if x >= X + W or x + a <= X or y >= Y + H or y + b <= Y: new.append((X, Y, W, H)); continue
                if x > X: new.append((X, Y, x - X, H))
                if x + a < X + W: new.append((x + a, Y, X + W - x - a, H))
                if y > Y: new.append((X, Y, W, y - Y))
                if y + b < Y + H: new.append((X, y + b, W, Y + H - y - b))
            free = [r for k, r in enumerate(new) if not any(k != j and r[0] >= o[0] and r[1] >= o[1] and r[0] + r[2] <= o[0] + o[2] and r[1] + r[3] <= o[1] + o[3] and (r != o or k > j) for j, o in enumerate(new))]
        return out
    lo, hi = 100.0, 6000.0
    for _ in range(18):
        mid = (lo + hi) / 2
        if fit(mid): lo = mid
        else: hi = mid
    return fit(lo), lo

def atlas_uv(p, i, place, scale, size, chart, cuv):
    out = np.zeros(cuv.shape); s = scale * p.density
    for c in np.unique(chart):
        m = chart == c; x, y, turn, lo, hi = place[(i, int(c))]; q = (cuv[m] - lo) * s
        if turn: h = (hi[1] - lo[1]) * s; q = np.stack([h - q[..., 1], q[..., 0]], -1)
        out[m] = (q + (x, y)) / size
    return out

def raster(size, uv, val):
    k = val.shape[2]; img = np.zeros((size * size, k), np.float32); own = np.zeros(size * size, np.int32); u, v = f32(uv.reshape(-1, 6)), f32(val.reshape(-1, 3 * k))
    LIB.raster(size, len(u), ptr(u), k, ptr(v), ptr(img), ptr(own)); return img, own

def dilate(size, img, own, times):
    img = np.ascontiguousarray(img, np.float32); LIB.dilate(size, img.shape[1], ptr(img), ptr(own), times); return img

# ---------------------------------------------------------------- reduced meshes
class Low:
    """One level of one part: corner data ready for Blender."""
    pass

def twice(p):
    """How many corners lie elsewhere on the flat piece than the same vertex does in the same cut (must be none)."""
    key = p.t.ravel().astype(np.int64) * (int(p.cut.max()) + 1) + np.repeat(p.cut, 3); q = p.cuv.reshape(-1, 2); _, first, inv = np.unique(key, return_index=True, return_inverse=True); return int((np.linalg.norm(q - q[first[inv]], axis=1) > 1e-5).sum())

def reduce(p, goal, n, max_edge=.09, rim_weight=40.0, calm=True):
    """Collapses the dense part to about `goal` triangles."""
    two = twice(p)
    if two: raise RuntimeError('%s: %d corners have a second place in their cut' % (p.name, two))
    t = np.ascontiguousarray(p.t.copy(), np.int32); keep = f32(p.keep if calm else np.minimum(p.keep, 4)); chart = i32(np.unique(p.cut, return_inverse=True)[1]); table = {}
    for tri, c, q in zip(p.t, chart, range(len(p.t))):
        for k in range(3): table[(int(tri[k]), int(c))] = (q, k)
    # which chart a reduced triangle is in: kept by tagging through the collapse (triangles keep their order)
    # creases finer than the reduced mesh can carry are left to the normal map
    X = kit.relax(p.x, len(p.x), p.t, p.calm) if p.calm and calm else p.x
    if goal < len(t):
        tag = np.arange(len(t)); left, t, tag = _collapse(X, t, chart, keep, goal, max_edge, rim_weight)
    else: tag = np.arange(len(t))
    c = chart[tag]; cor = np.array([[table[(int(v), int(k))] for v in tri] for tri, k in zip(t, c)]).reshape(-1, 3, 2) if len(t) else np.zeros((0, 3, 2), int)
    X = lifted(X, t, n, p.clear); o = Low(); o.X = X; o.x = X[t]; o.n = n[t]; o.vid = t.copy(); o.cuv = p.cuv[cor[..., 0], cor[..., 1]]; o.chart = p.chart[tag]; o.rim = np.zeros(len(t), bool); o.back = np.zeros(len(t), bool); return o

def finished(p, o, n, rim, wall):
    """The reduced part with the turned-in rim of its open edges, and with a second face where its reverse is seen."""
    if o is None or not len(o.x): return o
    q = Low(); q.__dict__ = {k: v.copy() for k, v in o.__dict__.items()}; m = len(q.x)
    if rim and p.rim > 0: add_rim(p, q, n); q.back = np.concatenate([q.back, np.zeros(len(q.x) - m, bool)])
    if wall is not None and p.kind in 'ABC': add_backs(q, m, wall)
    return q

DIRS = np.random.default_rng(3).normal(size=(48, 3)); DIRS /= np.linalg.norm(DIRS, axis=1, keepdims=True); DIRS = DIRS[DIRS[:, 2] > -.55]
def add_backs(o, m, wall, least=.27, gap=.0015):
    """Backs are not drawn in the game: cloth whose reverse lies open (the free end of a sari, a fold turned over) gets a face there."""
    x = o.x[:m]; c = x.mean(1); f = np.cross(x[:, 1] - x[:, 0], x[:, 2] - x[:, 0]); f /= np.maximum(np.linalg.norm(f, axis=1, keepdims=True), 1e-12); free = np.zeros(m); all_ = np.zeros(m)
    for d in DIRS: on = f @ d < -.15; i = np.nonzero(on)[0]; free[i] += kit.cast(wall[0], wall[1], c[i] - f[i] * .006, np.broadcast_to(d, (len(i), 3)), 1.5) > 1.499; all_[i] += 1
    i = np.nonzero(free > least * np.maximum(all_, 1))[0]
    if not len(i): return
    r = [0, 2, 1]; n = o.n[i][:, r]; o.x = np.concatenate([o.x, o.x[i][:, r] - n * gap]); o.n = np.concatenate([o.n, -n]); o.cuv = np.concatenate([o.cuv, o.cuv[i][:, r]]); o.vid = np.concatenate([o.vid, o.vid[i][:, r]]); o.chart = np.concatenate([o.chart, o.chart[i]]); o.rim = np.concatenate([o.rim, np.ones(len(i), bool)]); o.back = np.concatenate([o.back, np.ones(len(i), bool)])

def lifted(X, t, n, clear, most=.009):
    """A large triangle cuts the corner of a round shoulder: its vertices go out until its middle too is clear of the wearer.
    clear: (Sdf, gap)."""
    if clear is None or not len(t): return X
    sdf, gap = clear; X = X.copy(); X0 = X.copy(); B = np.array([(1, 0, 0), (0, 1, 0), (0, 0, 1), (.5, .5, 0), (0, .5, .5), (.5, 0, .5), (1 / 3, 1 / 3, 1 / 3), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)])
    for _ in range(6):
        q = np.einsum('kj,ijd->ikd', B, X[t]); d = sdf.at(q.reshape(-1, 3)).reshape(len(t), -1); need = np.maximum(gap - d, 0); need[d < -.03] = 0; up = np.zeros(len(X))
        for k in range(3): np.maximum.at(up, t[:, k], (need * (B[:, k] > .15)).max(1))
        if up.max() < 2e-4: break
        X += n * up[:, None]; m = np.linalg.norm(X - X0, axis=1); X = X0 + (X - X0) * np.minimum(1, most / np.maximum(m, 1e-9))[:, None]
    return X

def _collapse(x, t, chart, keep, goal, max_edge, rim_weight):
    # (the library packs the survivors to the front in their old order; the chart array tells which they were)
    v = f32(x); before = t.copy(); tri = np.ascontiguousarray(t, np.int32); tag = np.zeros(len(t), np.int32)
    n = LIB.collapse(len(v), ptr(v), len(tri), ptr(tri), ptr(chart), ptr(keep), int(goal), max_edge, rim_weight, ptr(tag)); return n, tri[:n].copy(), tag[:n].copy()

def add_rim(p, o, n):
    """The cloth's thickness: every open edge is turned in by p.rim metres, p.thick behind the outside."""
    t = o.vid; e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]); w = np.tile(np.arange(len(t)), 3); k0 = np.repeat([0, 1, 2], len(t)); key = np.sort(e, 1); key = key[:, 0].astype(np.int64) * (len(p.x) + 1) + key[:, 1]
    _, inv, cnt = np.unique(key, return_inverse=True, return_counts=True); open_ = np.nonzero(cnt[inv] == 1)[0]
    if p.no_rim is not None: open_ = open_[~p.no_rim[e[open_]].all(1)]
    X, N, C, H, V = [], [], [], [], []; c = getattr(p, 'cloth', None)
    for q in open_:
        tri, a, b = w[q], k0[q], (k0[q] + 1) % 3; ia, ib = e[q]; ua, ub = o.cuv[tri, a], o.cuv[tri, b]; uc = o.cuv[tri, 3 - a - b]; d = (ub - ua) / max(np.linalg.norm(ub - ua), 1e-9); m = np.array([-d[1], d[0]])
        if m @ (uc - ua) < 0: m = -m
        X.append((ia, ib)); C.append((ua, ub, ua + m * p.rim, ub + m * p.rim)); H.append(o.chart[tri]); V.append(tri)
    if not X: return
    C = np.array(C); H = np.array(H); X = np.array(X); pts = C[:, 2:].reshape(-1, 2)
    piece = np.repeat(H, 2); pts = pts - (p.hem_uv0, 0)
    if p.swap is not None: turned = piece == p.swap; pts = np.where(turned[:, None], pts[:, ::-1], pts); piece = np.where(turned, 0, piece)
    if c is not None: inn = c.sample(pts, piece); nin = c.sample(pts, piece, kit.normals(c.x, c.t)).reshape(-1, 2, 3); inn = inn.reshape(-1, 2, 3)
    else: tri_ = np.array(V); cc = o.x[tri_].mean(1); inn = o.X[X] + (cc[:, None] - o.X[X]) * .5; nin = n[X]
    # neighbours along the rim share their inner corners: average them by outer vertex
    s = np.zeros((len(p.x), 3)); sn = np.zeros((len(p.x), 3)); cn = np.zeros(len(p.x))
    for k in (0, 1): np.add.at(s, X[:, k], inn[:, k]); np.add.at(sn, X[:, k], nin[:, k]); np.add.at(cn, X[:, k], 1)
    inner = s[X] / cn[X][..., None]; ni = sn[X] / np.maximum(np.linalg.norm(sn[X], axis=2, keepdims=True), 1e-9); a0 = o.X[X]; na = n[X]
    r1 = a0 - na * p.thick; r2 = inner - ni * (p.thick + .0012)
    # the turned-in part stays behind the reduced cloth, or it shows as a gash through a curved hem
    q = r2.reshape(-1, 3); m_ = -ni.reshape(-1, 3); far = .03; F = o.x.reshape(-1, 3); T = np.arange(len(F), dtype=np.int32).reshape(-1, 3); hit = kit.cast(F, T, q + m_ * far, -m_, 2 * far); depth = far - hit      # > 0: how far the cloth lies behind the rim's edge
    q = q + m_ * np.where((hit < 2 * far - 1e-4) & (depth > -p.thick - .001) & (depth < .015), depth + p.thick + .001, 0)[:, None]; s = np.zeros((len(p.x), 3)); np.add.at(s, X.reshape(-1), q); r2 = (s / np.maximum(cn, 1)[:, None])[X]
    # ... and so between its corners, with a little room for the pose
    room = p.thick + .0022
    gone = np.zeros(len(p.x))
    for _ in range(3):
        more = np.zeros(len(p.x)); face = -ni.mean(1); face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-9)
        for a_ in (0, .25, .5, .75, 1):
            for up in (.6, 1.0):
                q = (r1[:, 0] * (1 - up) + r2[:, 0] * up) * (1 - a_) + (r1[:, 1] * (1 - up) + r2[:, 1] * up) * a_; hit = kit.cast(F, T, q + face * far, -face, 2 * far); depth = far - hit; need = np.where((hit < 2 * far - 1e-4) & (depth > -room) & (depth < .015), depth + room, 0)
                for k in (0, 1): np.maximum.at(more, X[:, k], need)
        more = np.minimum(more, .006 - gone); gone += more
        if more.max() < 1e-4: break
        s = np.zeros((len(p.x), 3)); np.add.at(s, X.reshape(-1), (-ni).reshape(-1, 3)); s /= np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9); r2 = r2 + (s * more[:, None])[X]
    quads = lambda A, B, NA, NB, UA, UB: (np.concatenate([np.stack([A[:, 1], A[:, 0], B[:, 0]], 1), np.stack([A[:, 1], B[:, 0], B[:, 1]], 1)]), np.concatenate([np.stack([NA[:, 1], NA[:, 0], NB[:, 0]], 1), np.stack([NA[:, 1], NB[:, 0], NB[:, 1]], 1)]), np.concatenate([np.stack([UA[:, 1], UA[:, 0], UB[:, 0]], 1), np.stack([UA[:, 1], UB[:, 0], UB[:, 1]], 1)]))
    x1, n1, u1 = quads(a0, r1, na, -na, C[:, :2], C[:, :2] + (C[:, 2:] - C[:, :2]) * .03); x2, n2, u2 = quads(r1, r2, -na, -ni, C[:, :2] + (C[:, 2:] - C[:, :2]) * .03, C[:, 2:])
    vid = np.concatenate([np.stack([X[:, 1], X[:, 0], X[:, 0]], 1), np.stack([X[:, 1], X[:, 0], X[:, 1]], 1)])
    m = len(X) * 4; o.x = np.concatenate([o.x, x1, x2]); o.n = np.concatenate([o.n, n1, n2]); o.cuv = np.concatenate([o.cuv, u1, u2]); o.vid = np.concatenate([o.vid, vid, vid]); o.chart = np.concatenate([o.chart, np.tile(H, 4)]); o.rim = np.concatenate([o.rim, np.ones(m, bool)])

def build_mesh(name, parts, lows, place, scale, size, W, solid):
    """A Blender mesh with UV1, UV2, colours, normals and our vertex groups. Returns (object, corner arrays)."""
    X, N, U1, U2, COL, WT, KEY = [], [], [], [], [], [], []
    for i, (p, o) in enumerate(zip(parts, lows)):
        if o is None or not len(o.x): continue
        u1 = atlas_uv(p, i, place, scale, size, o.chart, o.cuv); r, g = KIND[p.kind]; m = len(o.x)
        col = np.zeros((m, 3, 4)); col[..., 0] = np.where(o.back, r + 10, r)[:, None] / 255; col[..., 1] = g / 255; col[..., 2] = p.some / 255; col[..., 3] = p.loose[o.vid]
        X.append(o.x); N.append(o.n); U1.append(u1); U2.append((o.cuv if p.flat is None else p.flat(o.cuv, o.chart)) if p.kind in 'ABC' else np.zeros_like(o.cuv)); COL.append(col); wt = W[i][o.vid]; turned = o.rim & ~o.back      # (what is turned in moves with the cloth before it, not with the edge)
        if turned.any(): q = o.x[turned].reshape(-1, 3); tri_, b_, _ = kit.nearest(p.x, p.t, q); wt[turned] = (W[i][p.t[tri_]] * b_[..., None]).sum(1).reshape(-1, 3, wt.shape[-1])
        WT.append(wt); KEY.append(np.full((m, 3), i))
    X, N, U1, U2, COL, WT, KEY = [np.concatenate(a) for a in (X, N, U1, U2, COL, WT, KEY)]; m = len(X)
    # one vertex for equal corners (place, part, outside normal), so that the mesh is joined up
    k = np.concatenate([np.round(X.reshape(-1, 3), 5), KEY.reshape(-1, 1), np.round(N.reshape(-1, 3), 2)], 1); _, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True); tri = inv.reshape(-1, 3)
    bad = (tri[:, 0] == tri[:, 1]) | (tri[:, 1] == tri[:, 2]) | (tri[:, 0] == tri[:, 2]); ok = ~bad; tri = tri[ok]; X, N, U1, U2, COL, WT, KEY = [a[ok] for a in (X, N, U1, U2, COL, WT, KEY)]
    k = np.concatenate([np.round(X.reshape(-1, 3), 5), KEY.reshape(-1, 1), np.round(N.reshape(-1, 3), 2)], 1); _, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True); tri = inv.reshape(-1, 3)
    vx = X.reshape(-1, 3)[first]; vw = WT.reshape(-1, WT.shape[-1])[first]
    me = bpy.data.meshes.new(name); me.from_pydata(vx.tolist(), [], tri.tolist()); me.update()
    if len(me.polygons) != len(tri): raise RuntimeError('faces lost')
    for n_, u in (('UVMap', U1), ('UV2', U2)): me.uv_layers.new(name=n_).data.foreach_set('uv', f32(u).ravel())
    c = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); c.data.foreach_set('color', f32(COL).ravel()); me.color_attributes.active_color = c
    me.shade_smooth(); me.normals_split_custom_set(f32(N).reshape(-1, 3).tolist())
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    groups = [ob.vertex_groups.new(name=n_) for n_ in sk.NAMES]; top = np.argsort(-vw, axis=1)[:, :4]
    for v in range(len(vx)):
        w = vw[v, top[v]]; w = np.where(w > .004, w, 0); w /= max(w.sum(), 1e-9)
        for b, a in zip(top[v], w):
            if a > 0: groups[b].add([v], float(a), 'REPLACE')
    return ob, dict(U1=U1, N=N, KEY=KEY)

# ---------------------------------------------------------------- maps
def bake(parts, dense_n, lows, place, scale, size, ob, corners, wall, ao_far=.30):
    """colour, normal, orm of the atlas. wall: (verts, tris) of everything that shades."""
    t0 = time.time(); me = ob.data; me.calc_tangents(uvmap='UVMap'); nl = len(me.loops); T = np.zeros(nl * 3, np.float32); me.loops.foreach_get('tangent', T); S = np.zeros(nl, np.float32); me.loops.foreach_get('bitangent_sign', S); NN = np.zeros(nl * 3, np.float32); me.loops.foreach_get('normal', NN)
    low = np.concatenate([NN.reshape(-1, 3, 3), T.reshape(-1, 3, 3), S.reshape(-1, 3, 1)], 2); rims = np.concatenate([o.rim for o in lows if o is not None and len(o.x)])
    rims = rims[:len(low)] if len(rims) == len(low) else np.zeros(len(low), bool)
    front = ~rims; frame, own_l = raster(size, corners['U1'][front], low[front])
    # dense: normal, occlusion, part, distances
    U, V = [], []
    for i, p in enumerate(parts):
        n = dense_n[i]; ao = occlusion(wall[0], wall[1], p.x, n, 128, ao_far, .003); ao = relax(ao, len(p.x), p.t, 1); s = len(p.t)
        # the reverse of the cloth, for the folds that show it (blue of _orm)
        rev = relax(occlusion(wall[0], wall[1], p.x, -n, 128, ao_far, .003), len(p.x), p.t, 1) if p.kind in 'ABC' else np.zeros(len(p.x))
        paint = p.paint if p.paint is not None else np.ones((s, 3, 3)); rough = getattr(p, 'rough', None); rough = np.full((s, 3), .85) if rough is None else rough
        U.append(atlas_uv(p, i, place, scale, size, p.chart, p.cuv)); V.append(np.concatenate([n[p.t], ao[p.t][..., None], np.full((s, 3, 1), i), p.seam[..., None], p.hem[..., None], p.along[..., None], p.cuv, paint, rough[..., None], rev[p.t][..., None]], 2))
    charts = np.concatenate([p.chart for p in parts]); U, V = np.concatenate(U), np.concatenate(V); val, own = raster(size, U, V); have = own > 0
    N, ao, part, seam, hem, along, cu, cv = val[:, :3], val[:, 3], np.round(val[:, 4]).astype(int), val[:, 5], val[:, 6], val[:, 7], val[:, 8], val[:, 9]; colour = val[:, 10:13].copy(); rough = val[:, 13].copy(); rev = val[:, 14]
    # relief of what is sewn, in metres, then its slope across the atlas
    h = np.zeros(size * size, np.float32); mask = np.zeros(size * size, np.float32)
    kind = np.array([p.kind for p in parts]); cloth = have & np.isin(kind[np.clip(part, 0, len(parts) - 1)], ['A', 'B', 'C'])
    for i, p in enumerate(parts):
        m = have & (part == i)
        if p.kind in 'ABC': mask[m] = 1
        if p.fine is not None: r = p.fine(cu[m], cv[m], seam[m], hem[m], along[m], charts[own[m] - 1]); h[m] = r[0]; colour[m] *= r[1][:, None] if np.ndim(r[1]) == 1 else r[1]; mask[m] = np.minimum(mask[m], r[2]) if len(r) > 2 else mask[m]
    val2 = dilate(size, np.concatenate([h[:, None], N, ao[:, None], colour, rough[:, None], mask[:, None], rev[:, None]], 1), own, 8); h, N, ao, colour, rough, mask, rev = val2[:, 0], val2[:, 1:4], val2[:, 4], val2[:, 5:8], val2[:, 8], val2[:, 9], val2[:, 10]
    H = h.reshape(size, size); px = np.array([1 / (scale * p.density) for p in parts])[np.clip(part, 0, len(parts) - 1)].reshape(size, size)
    gx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) / (2 * px); gy = (np.roll(H, -1, 0) - np.roll(H, 1, 0)) / (2 * px); edge = (own.reshape(size, size) <= 0); gx[edge] = 0; gy[edge] = 0
    frame = dilate(size, frame, own_l, 8); n, t, s = frame[:, :3], frame[:, 3:6], np.sign(frame[:, 6]); u = lambda a: a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-9)
    # as the shader has it: N, T, B interpolated and not made square again
    b = np.cross(n, t) * s[:, None]; N = u(N); M = np.stack([t, b, n], 2); det = np.linalg.det(M); M[np.abs(det) < 1e-3] = np.eye(3); ts = np.linalg.solve(M, N[..., None])[..., 0]; ts[np.abs(det) < 1e-3] = (0, 0, 1); ts = u(ts); ts[ts[:, 2] < .15, 2] = .15; ts = u(ts)
    ts = u(np.stack([ts[:, 0] / ts[:, 2] - gx.ravel(), ts[:, 1] / ts[:, 2] - gy.ravel(), np.ones(size * size)], 1)); ts[own_l == 0] = (0, 0, 1)
    print('BAKE %.1f s, %.2f mm a texel, %.0f%% of the atlas used' % (time.time() - t0, 1000 / scale, 100 * have.mean()), flush=True)
    # what a stitched line keeps of the light, in the colour too: the relief's own map is only half as fine
    low_ = sum(np.roll(H, k, a) for a in (0, 1) for k in (-2, 2)) / 4; dip = np.clip((low_ - H) / .0007, 0, 1); dip[edge | (np.roll(edge, 2, 0) | np.roll(edge, -2, 0) | np.roll(edge, 2, 1) | np.roll(edge, -2, 1))] = 0; colour = colour * (1 - .26 * dip.ravel() * (mask > 0))[:, None]
    sq = lambda a: a.reshape(size, size, -1); ao, rev = [np.where(cloth, .14 + .86 * a, a) for a in (ao, rev)]      # (cloth throws light into its own folds)
    return sq(np.clip(colour, 0, 1)), sq(np.stack([ts[:, 0] * .5 + .5, ts[:, 1] * .5 + .5, np.ones(size * size)], 1)), sq(np.stack([np.clip(ao, 0, 1), np.clip(rough, 0, 1), np.clip(rev, 0, 1), mask], 1))
