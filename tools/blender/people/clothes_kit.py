"""Cutting, sewing and draping garments for the passengers (see clothes.py, which makes the outfits).

A garment is a list of flat pattern pieces in metres (u along the weft, v along the warp, up). Each piece is meshed,
laid round the standard body (skeleton.py's M, W, C in the bind pose STAND or SIT), sewn along its named edges and
left to hang by the cloth solver of clothlib (clothlib/build.bat makes the library first). The cloth remembers its
place on the flat piece: that is UV2, the weave's direction, and what the finer and the reduced meshes are made from.
Blender's frame: metres, Z up, the person faces -Y, their left is +X.
"""
import bpy, sys, os, ctypes, json, math, time
from pathlib import Path
import numpy as np
from mathutils import Vector, Quaternion
from mathutils.geometry import delaunay_2d_cdt

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SHARED = Path(os.environ.get('PAX_SHARED') or 'E:/ClaudeWS/tg-data/pax-shared')
WORK = Path(os.environ.get('PAX_WORK') or 'E:/ClaudeWS/tg-data/pax-clothes')
sys.path.insert(0, str(HERE))
import skeleton as sk

LIB = ctypes.CDLL(str(ROOT / '.local' / 'clothlib' / 'clothlib.dll'))
P = ctypes.c_void_p; F = ctypes.c_float; I = ctypes.c_int
class SimIn(ctypes.Structure):
    _fields_ = [('nv', I), ('nt', I), ('nh', I), ('nd', I), ('np', I), ('x', P), ('vel', P), ('w', P), ('tri', P), ('dm', P), ('area', P), ('kst', P),
        ('hinge', P), ('hc', P), ('hk', P), ('hr', P), ('dist', P), ('rest', P), ('dcomp', P), ('dkind', P), ('pin', P), ('target', P), ('pcomp', P),
        ('sdf', P), ('so', P), ('sn', P), ('thick', P), ('sh', F), ('mu', F), ('self_r', F), ('self_every', I),
        ('dt', F), ('steps', I), ('damp', F), ('gx', F), ('gy', F), ('gz', F), ('vmax', F), ('floor_z', F), ('threads', I)]
LIB.cloth_run.argtypes = [ctypes.POINTER(SimIn)]; LIB.cloth_run.restype = F
LIB.sdf_build.argtypes = [I, P, I, P, P, P, F, P, F, F, P]; LIB.sdf_build.restype = None
LIB.sdf_sample.argtypes = [P, P, F, P, I, P, P, P]; LIB.sdf_sample.restype = None
LIB.occlusion.argtypes = [I, P, I, P, I, P, P, I, F, F, P]; LIB.occlusion.restype = None
LIB.cast.argtypes = [I, P, I, P, I, P, P, F, P]; LIB.cast.restype = None
LIB.nearest_points.argtypes = [I, P, I, P, I, P, P, P, P, P]; LIB.nearest_points.restype = None
LIB.raster.argtypes = [I, I, P, I, P, P, P]; LIB.raster.restype = None
LIB.dilate.argtypes = [I, I, P, P, I]; LIB.dilate.restype = None
LIB.collapse.argtypes = [I, P, I, P, P, P, I, F, F, P]; LIB.collapse.restype = I
THREADS = int(os.environ.get('PAX_THREADS') or 12)

f32 = lambda a: np.ascontiguousarray(a, np.float32)
i32 = lambda a: np.ascontiguousarray(a, np.int32)
ptr = lambda a: a.ctypes.data if a is not None and a.size else None

def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def nearest(v, t, p, normal=None):
    v, t, p = f32(v), i32(t), f32(p); n = len(p); tri = np.zeros(n, np.int32); bary = np.zeros((n, 3), np.float32); dist = np.zeros(n, np.float32)
    q = f32(normal) if normal is not None else None
    LIB.nearest_points(len(v), ptr(v), len(t), ptr(t), n, ptr(p), ptr(q), ptr(tri), ptr(bary), ptr(dist)); return tri, bary, dist

def occlusion(v, t, p, n, rays=96, far=.35, lift=.0015):
    v, t, p, n = f32(v), i32(t), f32(p), f32(n); out = np.zeros(len(p), np.float32)
    LIB.occlusion(len(v), ptr(v), len(t), ptr(t), len(p), ptr(p), ptr(n), rays, far, lift, ptr(out)); return out

def cast(v, t, p, d, far):
    v, t, p, d = f32(v), i32(t), f32(p), f32(d); out = np.zeros(len(p), np.float32)
    LIB.cast(len(v), ptr(v), len(t), ptr(t), len(p), ptr(p), ptr(d), far, ptr(out)); return out

def normals(v, t):
    v = np.asarray(v, float); n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]); out = np.zeros_like(v)
    for k in range(3): np.add.at(out, t[:, k], n)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)

def neighbours(nv, t):
    """(row starts, neighbour list, row of each) of a triangle mesh."""
    e = np.unique(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]], t[:, [1, 0]], t[:, [2, 1]], t[:, [0, 2]]]), axis=0)
    return np.searchsorted(e[:, 0], np.arange(nv + 1)), e[:, 1], e[:, 0]

def relax(values, nv, t, times, keep=None, amount=.5):
    """Laplacian smoothing of any per-vertex values."""
    s, b, a = neighbours(nv, t); x = np.asarray(values, float).copy(); count = np.maximum(np.diff(s), 1).astype(float)
    for _ in range(times):
        if x.ndim > 1: m = np.stack([np.bincount(a, x[b, k], nv) for k in range(x.shape[1])], 1) / count[:, None]
        else: m = np.bincount(a, x[b], nv) / count
        k = amount if keep is None else (amount * (1 - (keep[:, None] if x.ndim > 1 else keep)))
        x += (m - x) * k
    return x

# ---------------------------------------------------------------- the body
class Body:
    def __init__(self, sex, sit=False, shape=None):
        """shape: {'slim'|'broad'|'old': amount}, the soft shapes of the standard body."""
        self.sex, self.sit = sex, sit; name = 'body_%s%s' % (sex, '_sit' if sit else '')
        with bpy.data.libraries.load(str(SHARED / ('body_%s.blend' % sex))) as (src, dst): dst.objects = [name]
        ob = dst.objects[0]; me = ob.data; me.calc_loop_triangles()
        self.v = np.array([v.co[:] for v in me.vertices], np.float32)
        for k, a in (shape or {}).items():
            kb = me.shape_keys.key_blocks; self.v += a * (np.array([q.co[:] for q in kb[k].data], np.float32) - np.array([q.co[:] for q in kb[0].data], np.float32))
        self.t = np.array([q.vertices[:] for q in me.loop_triangles], np.int32)
        loops = np.array([q.loops[:] for q in me.loop_triangles], np.int32)
        uv = np.zeros(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get('uv', uv); self.uv = uv.reshape(-1, 2)[loops]
        self.w = np.zeros((len(self.v), len(sk.NAMES)), np.float32); names = [g.name for g in ob.vertex_groups]
        for i, v in enumerate(me.vertices):
            for g in v.groups:
                if names[g.group] in sk.INDEX: self.w[i, sk.INDEX[names[g.group]]] = g.weight
        self.w /= np.maximum(self.w.sum(1, keepdims=True), 1e-6)
        bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
        j = {n: np.array(v) for n, v in sk.canon()[sex]['joints'].items()}
        if sit: j = {n: np.array(at) for n, (q, at) in sk.sit_turns(sex).items()}
        self.j = j; self.under = []; self.plain()      # solid shapes of what is worn beneath: (vertices, triangles, bone)
    def plain(self):
        """A tailor's dummy: chest and lap smoothed flat before any cloth is laid on (only trunk and top of the thighs)."""
        j = self.j; f = smooth(.85, .98, self.part('pelvis', 'spine', 'chest', 'thigh', 'clav')); z = self.v[:, 2]; top = j['neck'][2] - .05; low = min(j['thigh_L'][2], j['shin_L'][2]) - .1; f = f * (1 - smooth(top - .05, top, z)) * smooth(low, low + .08, z)
        # onto the surface of the blurred body, whatever the mesh is like there; then its points spread evenly
        on = Sdf(self, h=.004, blur=3.5, band=.045, inside=.045); v = self.v.astype(float)
        for k in range(40):
            d, g = on.at(v, True); g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); v -= g * (d * f)[:, None]
            if k < 34: v += (relax(v, len(v), self.t, 1) - v) * f[:, None]
        self.v = v.astype(np.float32)
    def posed(self, turns):
        """The surface with bones turned: {bone: (axis, degrees)} about the world's axes, each carrying what hangs from it."""
        G, at = self.frames(turns)
        out = np.zeros((len(self.v), 3))
        for i, n in enumerate(sk.NAMES):
            w = self.w[:, i]; m = w > 0
            if m.any(): out[m] += w[m, None] * (at[n] + (self.v[m] - self.j[n]) @ G[n].T)
        return out.astype(np.float32)
    def over(self, lift, high=.88):
        """The same body with narrow trousers on: what the next garment is draped over."""
        b = object.__new__(Body); b.__dict__ = dict(self.__dict__); m = smooth(.4, .6, self.part('pelvis', 'thigh', 'shin')); b.v = (self.v + normals(self.v, self.t) * (lift * m)[:, None]).astype(np.float32); return b
    def dressed(self, layers, most=.055, reach=.11, rounds=5):
        """The body as it is with garments (x, t) on: a closed surface again, for what is worn over them."""
        x = np.concatenate([q[0] for q in layers]); o = 0; t = []
        for q in layers: t.append(q[1] + o); o += len(q[0])
        n = relax(normals(self.v, self.t), len(self.v), self.t, 3); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); hit = cast(x, np.concatenate(t), self.v + n * reach, -n, reach); h = reach - hit; h[(hit >= reach - 1e-4) | (h > most)] = 0
        up = relax(h, len(h), self.t, 2); h = np.maximum(up, np.where(h > 0, h, up)); h = relax(h, len(h), self.t, rounds); b = object.__new__(Body); b.__dict__ = dict(self.__dict__); b.v = relax(self.v + n * h[:, None], len(h), self.t, 2, keep=(h < .001).astype(float)).astype(np.float32); return b
    def frames(self, turns):
        G, at = {}, {}
        for n in sk.NAMES:
            p = sk.PARENT[n]; r = np.array(turn(turns.get(n)).to_matrix())
            if p is None: G[n] = r; at[n] = self.j[n]
            else: at[n] = at[p] + G[p] @ (self.j[n] - self.j[p]); G[n] = G[p] @ r
        return G, at
    def worn(self, turns):
        G, at = self.frames(turns); return [(at[b] + (v - self.j[b]) @ G[b].T, t) for v, t, b in self.under]
    def part(self, *names):
        return self.w[:, [i for i, n in enumerate(sk.NAMES) if n.startswith(names)]].sum(1)

class Sdf:
    """Distance to the body (its small features blurred away, as under a vest) and to the garments already on it."""
    def __init__(self, body, h=.004, blur=2.2, pad=.09, v=None, band=.03, inside=.04):
        """v: the body's surface in another pose."""
        self.h = h; body = body if v is None else type('Posed', (), dict(v=v, t=body.t, j=body.j)); lo = body.v.min(0) - pad; hi = body.v.max(0) + pad; self.o = f32(lo); self.n = i32(np.ceil((hi - lo) / h) + 1)
        self.d = self.build(body.v, body.t, None, band, inside)
        if blur:
            soft = self.d.copy(); r = int(blur * 3); k = np.exp(-(np.arange(-r, r + 1) / blur) ** 2 / 2); k /= k.sum()
            for ax in range(3):
                acc = np.zeros_like(soft)
                for q, w in zip(range(-r, r + 1), k): acc += w * np.roll(soft, q, ax)
                soft = acc
            z = self.o[2] + np.arange(self.n[2]) * h; x = self.o[0] + np.arange(self.n[0]) * h
            j = body.j; top = j['neck'][2]; low = j['thigh_L'][2] - .12
            kz = smooth(low - .03, low + .03, z) * (1 - smooth(top - .09, top - .03, z)); kx = 1 - smooth(j['arm_L'][0] * .8, j['arm_L'][0] * 1.0, np.abs(x))
            k3 = (kz[:, None, None] * kx[None, None, :]).astype(np.float32); self.d = f32(self.d * (1 - k3) + soft * k3)
    def build(self, v, t, sheet, band, inside):
        v, t = f32(v), i32(t); out = np.zeros(int(np.prod(self.n)), np.float32); s = np.ascontiguousarray(sheet, np.uint8) if sheet is not None else None
        LIB.sdf_build(len(v), ptr(v), len(t), ptr(t), ptr(s), ptr(self.o), self.h, ptr(self.n), band, inside, ptr(out))
        return out.reshape(self.n[2], self.n[1], self.n[0])
    def wear(self, v, t, band=.016, inside=.012):
        """Adds a garment as a wall: from now on cloth lies over it."""
        d = self.build(v, t, np.ones(len(t), np.uint8), band, inside)
        near = np.abs(d) < band - 1e-4
        self.d = f32(np.where(near, np.minimum(self.d, d), self.d))
    def solid(self, v, t, band=.03, inside=.04):
        """Adds a closed body (what is worn beneath, see drum)."""
        self.d = f32(np.minimum(self.d, self.build(v, t, None, band, inside)))
    def at(self, p, grad=False):
        p = f32(p); out = np.zeros(len(p), np.float32); g = np.zeros((len(p), 3), np.float32)
        LIB.sdf_sample(ptr(self.d), ptr(self.o), self.h, ptr(self.n), len(p), ptr(p), ptr(out), ptr(g)); return (out, g) if grad else out
    def push_out(self, p, gap, times=4):
        p = np.array(p, float)
        for _ in range(times):
            d, g = self.at(p, True); k = np.maximum(gap - d, 0); p += g * k[:, None]
        return p

def drum(x, z0, z1, about, gap=.001, n=96, step=.012):
    """The outside of a wound cloth as a closed shape: at every height the farthest it reaches, folds bridged over."""
    zs = np.arange(z0, z1 + 1e-6, step); a = np.arctan2(x[:, 0] - about[0], -(x[:, 1] - about[1])); r = np.hypot(x[:, 0] - about[0], x[:, 1] - about[1]); R = np.zeros((len(zs), n)); ia = ((a + np.pi) / (2 * np.pi) * n).astype(int) % n; iz = np.round((x[:, 2] - z0) / step).astype(int); ok = (iz >= 0) & (iz < len(zs)); np.maximum.at(R, (iz[ok], ia[ok]), r[ok])
    for _ in range(6): hole = R == 0; R = np.where(hole, np.maximum.reduce([np.roll(R, 1, 1), np.roll(R, -1, 1), np.vstack([R[1:], R[-1:]]), np.vstack([R[:1], R[:-1]])]), R)
    for _ in range(3): R = np.maximum(R, .5 * (np.roll(R, 2, 1) + np.roll(R, -2, 1)))
    R = np.maximum(R, np.maximum(np.roll(R, 1, 1), np.roll(R, -1, 1)) * .995)
    for _ in range(3): R = .5 * R + .25 * (np.roll(R, 1, 1) + np.roll(R, -1, 1))
    up = R.copy(); up[1:-1] = .5 * R[1:-1] + .25 * (R[2:] + R[:-2]); R = np.maximum(up, R - .002) + gap; th = (np.arange(n) + .5) / n * 2 * np.pi - np.pi
    v = np.stack([about[0] + R * np.sin(th), about[1] - R * np.cos(th), np.repeat(zs[:, None], n, 1)], 2).reshape(-1, 3); m = len(zs); v = np.vstack([v, [about[0], about[1], z0], [about[0], about[1], z1 + .004]]); t = []
    for i in range(m - 1):
        for k in range(n): l = (k + 1) % n; t += [(i * n + k, i * n + l, (i + 1) * n + l), (i * n + k, (i + 1) * n + l, (i + 1) * n + k)]
    for k in range(n): l = (k + 1) % n; t += [(m * n, l, k), (m * n + 1, (m - 1) * n + k, (m - 1) * n + l)]
    return v, np.array(t, np.int32)

def turn(t):
    return t if isinstance(t, Quaternion) else Quaternion(t[0], math.radians(t[1])) if t else Quaternion()

def moved(cloth, body, moves, start=None, back=True, step=.013, h=.007, each=.03, **how):
    """Leaves the wearer to move: `moves` is a list of poses (see Body.posed), gone through one after the other from the
    bind pose (or `start`) and back to it, so that the cloth is dragged, twisted and creased as in wear."""
    last = start or {}; bones = sorted({b for m in list(moves) + [last] for b in m})
    for m in list(moves) + ([{}] if back else []):
        a = body.posed(last); b = body.posed(m); n = max(1, int(np.ceil(np.linalg.norm(a - b, axis=1).max() / step)))
        for k in range(1, n + 1):
            now = {bone: turn(last.get(bone)).slerp(turn(m.get(bone)), k / n) for bone in bones}
            sdf = Sdf(body, h=h, blur=1.2, pad=.03, v=body.posed(now), band=.014, inside=.034)
            for v, t in body.worn(now): sdf.solid(v, t, .014, .034)
            cloth.run(each, sdf, **how)
        last = m
    return cloth

# ---------------------------------------------------------------- pattern pieces
def curve(*pts, n=24):
    """A smooth line through points (Catmull-Rom)."""
    p = np.array(pts, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        for t in np.linspace(0, 1, n, endpoint=False): out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.vstack([out, p[-2]])

def line(*pts): return np.array(pts, float)
def length(q): return float(np.linalg.norm(np.diff(q, axis=0), axis=1).sum())
def mirror(q): return (np.asarray(q) * (-1, 1))[::-1]

def even(q, n):
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); s = np.linspace(0, d[-1], n)
    return np.stack([np.interp(s, d, q[:, 0]), np.interp(s, d, q[:, 1])], 1)

class Piece:
    """edges: [(name, line)] going round the piece counter-clockwise (seen on the right side of the cloth, u to the
    right); each line ends where the next begins. place(uv) -> xyz lays it round the body. inner: lines to keep as edges."""
    def __init__(self, name, edges, place, inner=()):
        self.name, self.edges, self.place, self.inner = name, edges, place, inner

class Cloth:
    """The pieces sewn together at one fineness. seams: [((piece, edge), (piece, edge), reversed)]."""
    def __init__(self, pieces, seams, spacing, stuff, seed=7):
        self.pieces, self.seams, self.s, self.stuff = pieces, seams, spacing, stuff
        rng = np.random.default_rng(seed); need = {}
        for a, b, _ in seams:
            n = max(3, int(round(max(length(self.line(*a)), length(self.line(*b))) / spacing)) + 1)
            need[a] = need[b] = max(n, need.get(a, 0), need.get(b, 0))
        uv, tri, piece, edge, chart = [], [], [], {}, []; at = 0
        for k, p in enumerate(pieces):
            ring = []; ids = {}
            for name, q in p.edges:
                n = need.get((p.name, name)) or max(2, int(round(length(q) / spacing)) + 1); q = even(q, n)
                ids[name] = [len(ring) + i for i in range(n)]; ring.extend(q[:-1])
            m = len(ring); ids = {n: np.array(v) % m for n, v in ids.items()}; ring = np.array(ring)
            lo, hi = ring.min(0), ring.max(0); h = spacing * .866; rows = []
            for r, y in enumerate(np.arange(lo[1] + h * .5, hi[1], h)):
                x = np.arange(lo[0] + (spacing * .5 if r % 2 else 0), hi[0], spacing); rows.append(np.stack([x, np.full_like(x, y)], 1))
            grid = np.vstack(rows); grid += rng.uniform(-.12, .12, grid.shape) * spacing
            grid = grid[inside(ring, grid)]
            extra = [even(q, max(2, int(round(length(q) / spacing)) + 1)) for q in p.inner]
            fixed = np.vstack([ring] + extra); grid = grid[far_from(fixed, grid, spacing * .62)]
            pts = np.vstack([fixed, grid]); con = [(i, (i + 1) % m) for i in range(m)]; o = m
            for e in extra: con += [(o + i, o + i + 1) for i in range(len(e) - 1)]; o += len(e)
            vv, _, faces, _, _, _ = delaunay_2d_cdt([Vector(q) for q in pts], con, [], 1, 1e-7)
            vv = np.array([q[:] for q in vv]); faces = np.array([f[:] for f in faces if len(f) == 3], np.int32)
            if len(vv) != len(pts) or np.abs(vv - pts).max() > 1e-5:   # (points were merged: find each named one again)
                back = np.array([int(np.argmin(((vv - q) ** 2).sum(1))) for q in ring]); ids = {n: back[v] for n, v in ids.items()}
            faces = faces[inside(ring, vv[faces].mean(1))]
            a = cross2(vv[faces[:, 1]] - vv[faces[:, 0]], vv[faces[:, 2]] - vv[faces[:, 0]]); faces[a < 0] = faces[a < 0][:, ::-1]; faces = faces[np.abs(a) > 1e-9]
            for n, v in ids.items(): edge[(p.name, n)] = v + at
            uv.append(vv); tri.append(faces + at); piece.append(np.full(len(vv), k)); chart.append(np.full(len(faces), k)); at += len(vv)
        self.uv = np.vstack(uv); self.t = np.vstack(tri).astype(np.int32); self.piece = np.concatenate(piece); self.chart = np.concatenate(chart); self.edge = edge
        self.x = np.zeros((len(self.uv), 3)); self.vel = np.zeros_like(self.x)
        for k, p in enumerate(pieces): m = self.piece == k; self.x[m] = p.place(self.uv[m])
        s = [np.stack([edge[a], edge[b][::-1] if back else edge[b]], 1) for a, b, back in seams]
        self.sew = np.vstack(s) if s else np.zeros((0, 2), int); self.sew = self.sew[self.sew[:, 0] != self.sew[:, 1]]
        if len(self.sew): self.sew = np.unique(np.sort(self.sew, 1), axis=0)
        self.pins = {}       # vertex -> (target, stiffness N/m)
        self.ties = []       # (a, b, rest, compliance, kind)
        self.measure()
    def line(self, piece, name):
        return next(q for n, q in next(p for p in self.pieces if p.name == piece).edges if n == name)
    def measure(self):
        uv, t, st = self.uv, self.t, self.stuff
        d1 = uv[t[:, 1]] - uv[t[:, 0]]; d2 = uv[t[:, 2]] - uv[t[:, 0]]; det = cross2(d1, d2)
        # d(xyz)/du = e1 * m0 + e2 * m2, d(xyz)/dv = e1 * m1 + e2 * m3
        self.dm = np.stack([d2[:, 1] / det, -d2[:, 0] / det, -d1[:, 1] / det, d1[:, 0] / det], 1)
        self.area = np.abs(det) / 2
        self.kst = np.tile([st['weft'], st['warp'], st['shear']], (len(t), 1)).astype(float)
        self.mass = np.maximum(np.bincount(t.ravel(), np.repeat(self.area * st['weight'] / 3, 3), len(uv)), 1e-7)
        e = np.concatenate([t[:, [0, 1, 2]], t[:, [1, 2, 0]], t[:, [2, 0, 1]]]); k = np.sort(e[:, :2], 1); key = k[:, 0].astype(np.int64) * len(uv) + k[:, 1]
        o = np.argsort(key, kind='stable'); same = np.nonzero(key[o][1:] == key[o][:-1])[0]; A = e[o[same]]; B = e[o[same + 1]]
        x0, x1, x2, x3 = A[:, 0], A[:, 1], A[:, 2], B[:, 2]; U = lambda a, b: uv[b] - uv[a]
        cot = lambda a, b: (a * b).sum(1) / np.maximum(np.abs(cross2(a, b)), 1e-12)
        e0 = U(x0, x1); c01 = cot(e0, U(x0, x2)); c02 = cot(e0, U(x0, x3)); c03 = cot(-e0, U(x1, x2)); c04 = cot(-e0, U(x1, x3))
        ar = (np.abs(cross2(e0, U(x0, x2))) + np.abs(cross2(e0, U(x0, x3)))) / 2
        self.hinge = np.stack([x0, x1, x2, x3], 1); self.hc = np.stack([c03 + c04, c01 + c02, -c01 - c03, -c02 - c04], 1); self.hk = 3 * st['bend'] / np.maximum(ar, 1e-10); self.hr = np.zeros(len(self.hk))
    def tailor(self, x, which, ease=(1.0, 1.05), share=1.0):
        """Cuts pieces `which` to the shape they have at places x: at rest there, but for ease along u and v. The flat piece
        then only says which part of the woven cloth is seen where. ease, share (how far it is cut to shape): also per vertex."""
        t = self.t; k = np.isin(self.chart, which); uv = self.uv; d = np.stack([uv[t[:, 1]] - uv[t[:, 0]], uv[t[:, 2]] - uv[t[:, 0]]], 2); X = np.stack([x[t[:, 1]] - x[t[:, 0]], x[t[:, 2]] - x[t[:, 0]]], 2)
        F = X @ np.linalg.inv(d); C = np.einsum('nki,nkj->nij', F, F); w, V = np.linalg.eigh(C); U = np.einsum('nij,nj,nkj->nik', V, np.sqrt(np.clip(w, .04, 25)), V) * np.stack([np.broadcast_to(e, len(uv))[t].mean(1) for e in ease], 1)[:, None, :]; q = np.broadcast_to(share, len(uv))[t].mean(1)[:, None, None]; r = (U * q + np.eye(2) * (1 - q)) @ d; det = r[:, 0, 0] * r[:, 1, 1] - r[:, 0, 1] * r[:, 1, 0]
        dm = np.stack([r[:, 1, 1] / det, -r[:, 0, 1] / det, -r[:, 1, 0] / det, r[:, 0, 0] / det], 1); self.dm[k] = dm[k]; self.area[k] = np.abs(det[k]) / 2; self.mass = np.maximum(np.bincount(t.ravel(), np.repeat(self.area * self.stuff['weight'] / 3, 3), len(uv)), 1e-7)
        h = self.hinge; m = np.isin(self.piece[h[:, 0]], which); a, b, c, e = (x[h[m, i]] for i in range(4)); cr = lambda p, q: np.linalg.norm(np.cross(p, q), axis=1); cot = lambda p, q: (p * q).sum(1) / np.maximum(cr(p, q), 1e-9)
        e0 = b - a; c1, c2, c3, c4 = cot(e0, c - a), cot(e0, e - a), cot(-e0, c - b), cot(-e0, e - b); self.hc[m] = np.stack([c3 + c4, c1 + c2, -c1 - c3, -c2 - c4], 1); self.hk[m] = 3 * self.stuff['bend'] / np.maximum((cr(e0, c - a) + cr(e0, e - a)) / 2, 1e-7)
    def stiffen(self, who, bend=1.0, stretch=1.0):
        """who: mask over vertices (interfacing in a collar, a doubled hem)."""
        k = who[self.hinge].all(1); self.hk[k] *= bend; k = who[self.t].all(1); self.kst[k] *= stretch
    def fold(self):
        """How sharply each hinge is folded now (signed, as the solver measures it)."""
        h, x = self.hinge, self.x; C = (x[h] * self.hc[..., None]).sum(1); e = x[h[:, 1]] - x[h[:, 0]]; u = lambda a: a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-12)
        n = u(u(np.cross(e, x[h[:, 2]] - x[h[:, 0]])) - u(np.cross(e, x[h[:, 3]] - x[h[:, 0]]))); return (C * n).sum(1)
    def crease(self, share=.5, least=.0, most=1.0):
        """Cloth keeps part of the folds it is in now: the crumpling of a day's wear."""
        f = self.fold(); self.hr = np.sign(f) * np.clip(np.abs(f) - least, 0, most) * share
    def swell(self, amount, size=.05, seed=3, where=None, along=None):
        """Worn cloth is never flat again: lets it grow unevenly by up to `amount` in patches of about `size` metres, so
        that it buckles into soft creases. where: factor per vertex. along: (u, v) stretches the patches (long creases)."""
        rng = np.random.default_rng(seed); q = self.uv / size * (along or (1, 1)); out = np.zeros(len(q))
        for o in range(3):
            f = 1.0 * 1.9 ** o; off = rng.uniform(0, 50, 2); a = rng.uniform(0, math.pi); r = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]]); out += value_noise(q @ r * f + off + self.piece[:, None] * 17.3, rng) / 1.6 ** o
        out = np.clip((out - np.percentile(out, 5)) / (np.percentile(out, 95) - np.percentile(out, 5)), 0, 1) * amount * (1 if where is None else where)
        g = 1 + out[self.t].mean(1); self.dm /= g[:, None]; self.area *= g ** 2
    def pin(self, ids, target, stiffness=50.0):
        for i, q in zip(ids, np.broadcast_to(target, (len(ids), 3))): self.pins[int(i)] = (np.array(q, float), stiffness)
    def run(self, seconds, sdf=None, gravity=9.81, gap=.0025, mu=.35, self_r=0.0, sew=1e-7, damp=2.0, substeps=20, vmax=2.0, floor=.002, lock=None, every=4):
        """sew: compliance of the seams (small: rigid). Returns the speed left (m/s)."""
        t0 = time.time(); nv = len(self.x); x = f32(self.x); vel = f32(self.vel); w = 1 / self.mass
        if lock is not None: w = np.where(lock, 0, w)
        w = f32(w); ties = np.array([q[:2] for q in self.ties], int).reshape(-1, 2)
        dist = i32(np.concatenate([self.sew, ties])); rest = f32(np.concatenate([np.zeros(len(self.sew)), [q[2] for q in self.ties]])); comp = f32(np.concatenate([np.full(len(self.sew), sew), [q[3] for q in self.ties]]))
        kind = np.ascontiguousarray(np.concatenate([np.zeros(len(self.sew)), [q[4] for q in self.ties]]), np.uint8)
        pin = i32(list(self.pins)); target = f32(np.array([v[0] for v in self.pins.values()]).reshape(-1, 3)); pc = f32([1 / v[1] for v in self.pins.values()])
        hr = f32(self.hr); thick = f32(np.broadcast_to(gap, nv)); a = [f32(self.dm), f32(self.area), f32(self.kst), i32(self.hinge), f32(self.hc), f32(self.hk), i32(self.t)]
        s = SimIn(nv, len(self.t), len(self.hinge), len(dist), len(pin), ptr(x), ptr(vel), ptr(w), ptr(a[6]), ptr(a[0]), ptr(a[1]), ptr(a[2]), ptr(a[3]), ptr(a[4]), ptr(a[5]), ptr(hr),
            ptr(dist), ptr(rest), ptr(comp), ptr(kind), ptr(pin), ptr(target), ptr(pc), ptr(sdf.d) if sdf else None, ptr(sdf.o) if sdf else None, ptr(sdf.n) if sdf else None, ptr(thick),
            sdf.h if sdf else 1, mu, self_r, every, 1 / 60 / substeps, int(seconds * 60 * substeps), damp, 0, 0, -gravity, vmax, floor, THREADS)
        left = LIB.cloth_run(ctypes.byref(s)); self.x = x.astype(float); self.vel = vel.astype(float)
        if not np.isfinite(self.x).all(): raise RuntimeError('the cloth blew up')
        gapm = np.linalg.norm(self.x[self.sew[:, 0]] - self.x[self.sew[:, 1]], axis=1).max() if len(self.sew) else 0
        if seconds > .2: print('CLOTH %d vertices, %.2f s hung in %.1f s, speed left %.3f, widest seam %.1f mm' % (nv, seconds, time.time() - t0, left, gapm * 1000), flush=True)
        return left
    def finer(self, spacing, seed=11):
        """The same garment as it hangs, meshed again at another fineness."""
        new = Cloth(self.pieces, self.seams, spacing, self.stuff, seed); new.x = self.sample(new.uv, new.piece)
        return new
    def sample(self, uv, piece, values=None):
        """Where places on the flat pieces are now (or any per-vertex values there)."""
        lay = lambda q, k: np.stack([q[:, 0] + k * 20.0, q[:, 1], np.zeros(len(q))], 1)
        tri, b, _ = nearest(lay(self.uv, self.piece), self.t, lay(np.asarray(uv, float), np.asarray(piece)))
        val = self.x if values is None else values
        return (val[self.t[tri]] * b[..., None]).sum(1) if val.ndim > 1 else (val[self.t[tri]] * b).sum(1)
    def welded(self):
        """(vertex -> welded vertex, their number): sewn vertices are one."""
        root = np.arange(len(self.x))
        def find(i):
            while root[i] != i: root[i] = root[root[i]]; i = root[i]
            return i
        for a, b in self.sew: root[find(a)] = find(b)
        ids, inv = np.unique(np.array([find(i) for i in range(len(root))]), return_inverse=True); return inv, len(ids)
    def on(self, piece): return self.piece == [p.name for p in self.pieces].index(piece)

def cloth_of(x, t, uv, stuff, name='laid'):
    """Cloth that was laid point by point (the pleats of a sari): at rest as it lies, folds and all."""
    x, t, uv = np.asarray(x, float), np.asarray(t), np.asarray(uv, float); _, first, back = np.unique(np.round(uv, 6), axis=0, return_index=True, return_inverse=True); back = back.ravel(); x, uv, t = x[first], uv[first], back[t]; t = t[np.abs(cross2(uv[t[:, 1]] - uv[t[:, 0]], uv[t[:, 2]] - uv[t[:, 0]])) > 1e-8]      # (points laid twice are one; back: old -> new)
    c = object.__new__(Cloth); c.back = back; c.pieces = [Piece(name, [], None)]; c.seams = []; c.s = .01; c.stuff = stuff; c.x = np.asarray(x, float).copy(); c.vel = np.zeros_like(c.x); c.t = np.asarray(t, np.int32); c.uv = np.asarray(uv, float); c.piece = np.zeros(len(c.x), int); c.chart = np.zeros(len(c.t), int); c.edge = {}; c.sew = np.zeros((0, 2), int); c.pins = {}; c.ties = []
    c.measure(); c.tailor(c.x, (0,), (1.0, 1.0)); c.crease(1.0); return c

def together(cloths):
    """Several garments as one, so that they feel each other. Taken apart again with apart()."""
    c = object.__new__(Cloth); c.pieces = [p for q in cloths for p in q.pieces]; c.seams = []; c.s = min(q.s for q in cloths); c.stuff = cloths[0].stuff; c.edge = {}; c.pins = {}; c.ties = []; c.parts = []; n = k = 0; many = {}
    for q in cloths:
        for a, off in (('uv', 0), ('x', 0), ('vel', 0), ('t', n), ('piece', k), ('chart', k), ('dm', 0), ('area', 0), ('kst', 0), ('mass', 0), ('hinge', n), ('hc', 0), ('hk', 0), ('hr', 0), ('sew', n)): v = getattr(q, a); many.setdefault(a, []).append(v + off if off else v)
        c.pins.update({i + n: v for i, v in q.pins.items()}); c.ties += [(a + n, b + n, *r) for a, b, *r in q.ties]; c.parts.append((n, n + len(q.x))); n += len(q.x); k += len(q.pieces)
    for a, v in many.items(): setattr(c, a, np.concatenate(v))
    c.t = c.t.astype(np.int32); return c
def apart(c, cloths):
    out = []
    for (a, b), q in zip(c.parts, cloths): r = object.__new__(Cloth); r.__dict__ = dict(q.__dict__); r.x = c.x[a:b].copy(); r.vel = c.vel[a:b] * 0; out.append(r)
    return out

def value_noise(q, rng):
    t = rng.uniform(-1, 1, (64, 64)); i = np.floor(q).astype(int); f = q - i; f = f * f * (3 - 2 * f); g = lambda a, b: t[(i[:, 0] + a) & 63, (i[:, 1] + b) & 63]
    return (g(0, 0) * (1 - f[:, 0]) + g(1, 0) * f[:, 0]) * (1 - f[:, 1]) + (g(0, 1) * (1 - f[:, 0]) + g(1, 1) * f[:, 0]) * f[:, 1]

def cross2(a, b): return a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]

def inside(ring, p):
    x, y = p[:, 0][:, None], p[:, 1][:, None]; a, b = ring, np.roll(ring, -1, 0); out = np.zeros(len(p), bool); dy = np.where(b[:, 1] == a[:, 1], 1e-12, b[:, 1] - a[:, 1])
    for s in range(0, len(p), 20000):
        X, Y = x[s:s + 20000], y[s:s + 20000]; c = (a[:, 1] > Y) != (b[:, 1] > Y); xx = (b[:, 0] - a[:, 0]) * (Y - a[:, 1]) / dy + a[:, 0]; out[s:s + 20000] = (c & (X < xx)).sum(1) % 2 == 1
    return out

def far_from(pts, p, least):
    cells = {}
    for q in pts: cells.setdefault((int(q[0] // least), int(q[1] // least)), []).append(q)
    keep = np.ones(len(p), bool)
    for i, q in enumerate(p):
        a, b = int(q[0] // least), int(q[1] // least)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for r in cells.get((a + dx, b + dy), ()):
                    if (r[0] - q[0]) ** 2 + (r[1] - q[1]) ** 2 < least * least: keep[i] = False
    return keep

# warp, weft, shear N/m; bend N m; weight kg/m2
STUFF = {
    'shirting': dict(warp=1000, weft=800, shear=40, bend=.45e-5, weight=.13),
    'mundu': dict(warp=1000, weft=800, shear=25, bend=.5e-5, weight=.12),
    'sari': dict(warp=1000, weft=800, shear=25, bend=1.5e-5, weight=.11),
    'kurta': dict(warp=1000, weft=800, shear=35, bend=.8e-5, weight=.14),
    'shawl': dict(warp=700, weft=600, shear=14, bend=.35e-5, weight=.08),
    'trouser': dict(warp=1800, weft=1500, shear=140, bend=5e-5, weight=.25),
    'denim': dict(warp=2500, weft=2000, shear=260, bend=1.2e-4, weight=.38),
    'jersey': dict(warp=300, weft=250, shear=120, bend=1.5e-5, weight=.17),
}

# ---------------------------------------------------------------- looking at it (Blender's processor renderer; how it looks in the game is judged on the stand)
def show(path, meshes, centre, size, turns=(0, 90, 180), res=700, samples=24):
    """meshes: [(verts, tris, colour or per-vertex colours)]; one picture, a view for each turn side by side."""
    sc = bpy.context.scene
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    for v, t, c in meshes:
        me = bpy.data.meshes.new('m'); me.from_pydata(np.asarray(v).tolist(), [], np.asarray(t).tolist()); me.shade_smooth(); ob = bpy.data.objects.new('m', me); sc.collection.objects.link(ob)
        mat = bpy.data.materials.new('m'); mat.use_nodes = True; b = mat.node_tree.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = .8; b.inputs['Specular IOR Level'].default_value = .2
        c = np.asarray(c, float)
        if c.ndim == 1: b.inputs['Base Color'].default_value = (*c[:3], 1)
        else:
            a = me.color_attributes.new('c', 'FLOAT_COLOR', 'POINT'); a.data.foreach_set('color', f32(np.concatenate([c, np.ones((len(c), 1))], 1)).ravel())
            n = mat.node_tree.nodes.new('ShaderNodeVertexColor'); n.layer_name = 'c'; mat.node_tree.links.new(n.outputs[0], b.inputs['Base Color'])
        me.materials.append(mat)
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.render.threads_mode = 'FIXED'; sc.render.threads = THREADS
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.55, .62, .75, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .55
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 85
    sun = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN')); sc.collection.objects.link(sun); sun.data.energy = 3; sun.data.angle = .05
    aspect = size[0] / size[1]; sc.render.resolution_x = int(res * aspect); sc.render.resolution_y = res; dist = max(size) * 85 / 36 * 1.02
    pics = []; tmp = WORK / ('tmp%d.png' % os.getpid())
    for a in turns:
        r = math.radians(a); cam.location = Vector(centre) + Vector((math.sin(r) * dist, -math.cos(r) * dist, .12 * dist)); cam.rotation_euler = (Vector(centre) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sun.rotation_euler = (math.radians(48), 0, r - math.radians(50)); sc.render.filepath = str(tmp); bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(str(tmp), check_existing=False); q = np.zeros(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(q); pics.append(q.reshape(im.size[1], im.size[0], 4)); bpy.data.images.remove(im)
    tmp.unlink(); save_image(path, np.concatenate(pics, 1)[..., :3]); print('SHOW', path, flush=True)

def save_image(path, a, srgb=True):
    """a: rows from the bottom, 3 or 4 channels, values 0..1 as they are to stand in the file. .png or .jpg"""
    h, w = a.shape[:2]; im = bpy.data.images.new('out', w, h, alpha=a.shape[2] == 4, float_buffer=False); im.colorspace_settings.name = 'sRGB' if srgb else 'Non-Color'
    if a.shape[2] == 3: a = np.concatenate([a, np.ones((h, w, 1), a.dtype)], 2)
    im.alpha_mode = 'CHANNEL_PACKED'; im.pixels.foreach_set(f32(a).ravel()); im.filepath_raw = str(path); im.file_format = 'PNG' if str(path).endswith('.png') else 'JPEG'; im.save(); bpy.data.images.remove(im)
