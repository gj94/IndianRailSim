"""The passengers' outfits: cut, sewn, draped (clothes_cut.py, clothes_kit.py) and turned into pieces of the game (clothes_make.py).

  blender --background --factory-startup --python tools/blender/people/clothes.py -- --only=fit_shirt_mundu01 [--see] [--again]

--again drapes anew; otherwise the draped cloth of the last run is taken (PAX_WORK/draped). --see writes pictures beside it.
Writes assets/models/passengers/<name>.glb, _colour, _normal, _orm (.webp) and .json (contract: pax/CONTRACT.md).
"""
import bpy, sys, os, json, math, time, pickle, subprocess
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent))
import clothes_kit as kit, clothes_cut as cut, clothes_make as make
from clothes_kit import sk, smooth, WORK, ROOT
OUT = Path(os.environ.get('PAX_OUT') or ROOT / 'assets' / 'models' / 'passengers'); SIZE = 2048
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
arg = lambda n, d=None: next((a.split('=', 1)[1] if '=' in a else True for a in ARGS if a.split('=')[0] == '--' + n), d)
rng = np.random.default_rng(5)

def noise(u, v, size, seed=1, octaves=3):
    r = np.random.default_rng(seed); q = np.stack([np.asarray(u), np.asarray(v)], 1) / size; out = np.zeros(len(q)); a = 1.0
    for o in range(octaves): out += a * kit.value_noise(q * 2 ** o + 31.7 * o, r); a *= .55
    return out / 1.6

# ---------------------------------------------------------------- what the needle leaves (metres of relief)
bump = lambda d, w: np.exp(-(d / w) ** 2)
def raised(d, h=.0012, soft=.0012): return h * smooth(-soft / 2, soft / 2, d)
def stitch(d, along, w=.0011, deep=.0005, pucker=.0006):
    """A line of stitches at d = 0, the cloth drawn in along it."""
    return -deep * bump(d, w) * (.65 + .35 * np.cos(along * 2 * np.pi / .0032)) + pucker * bump(d, .007) * noise(along, d * .3, .013, 7, 2)
def hem(d, along, wide=.018, h=.0007): return raised(wide - d, h, .0015) + stitch(d - wide + .002, along) + .0007 * bump(d - wide * .5, wide) * noise(along, d, .02, 9, 2)
def seam(d, along=0): return -.0012 * bump(d, .0014) + .0006 * bump(d - .004, .0035) + stitch(d - .0065, along if np.ndim(along) else d * 0 + along, deep=.0004)

def wear(u, v, seed=1): return 1 - .05 * np.clip(noise(u, v, .11, seed) + .2, 0, 1) - .025 * np.clip(noise(u, v, .013, seed + 1, 2), 0, 1)

# ---------------------------------------------------------------- draping once, keeping the result
def draped(name, fn):
    f = WORK / 'draped' / (name + '.pkl'); f.parent.mkdir(parents=True, exist_ok=True)
    if f.exists() and not arg('again'): return pickle.loads(f.read_bytes())
    t = time.time(); c = fn()
    for p in c.pieces: p.place = None
    f.write_bytes(pickle.dumps(c)); print('DRAPED', name, '%.0f s' % (time.time() - t), flush=True); return c

# ---------------------------------------------------------------- weights
def body_weights(body, x, t, only=None, times=12):
    """Those of the nearest skin (only: mask over the body's triangles), evened out over the loose cloth."""
    bt = body.t if only is None else body.t[only]; tri, b, _ = kit.nearest(body.v, bt, x); w = (body.w[bt[tri]] * b[..., None]).sum(1); used = w.max(0) > 0
    s = kit.relax(w[:, used], len(x), t, times); out = np.zeros_like(w); out[:, used] = s; return out

def hang(x, w, sex, from_top=None, only=None):
    """The skirt bones for cloth that hangs from the waist (skeleton.skirt_weights)."""
    me = bpy.data.meshes.new('w'); me.from_pydata(np.asarray(x).tolist(), [], []); ob = bpy.data.objects.new('w', me); bpy.context.collection.objects.link(ob)
    sk.set_weights(ob, [{sk.NAMES[k]: float(a[k]) for k in np.nonzero(a > .004)[0]} for a in w]); sk.skirt_weights(ob, sex, only=only, from_top=from_top); rows = sk.get_weights(ob); out = np.zeros((len(x), len(sk.NAMES)), np.float32)
    for i, r in enumerate(rows):
        for n, a in r.items(): out[i, sk.INDEX[n]] = a
    bpy.data.objects.remove(ob); bpy.data.meshes.remove(me); return out

# ---------------------------------------------------------------- collars
def collar(c, body, sdf, stand=.030, leaf=.041, point=.070, gap=.0055):
    """A shirt collar: a band standing on the neckline and a leaf turned down over it. c: the draped shirt."""
    way = cut.neck_ring(body, sdf); n = 45; P = way(np.linspace(0, 1, n)); s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    ax = np.array([0, body.j['neck'][1] - .022, 0]); inw = ax - P; inw[:, 2] = 0; inw /= np.linalg.norm(inw, axis=1, keepdims=True); rows = []; tall = stand * (1 - .22 * smooth(.16, .0, np.minimum(s, s[-1] - s) / s[-1])); f_ = (-.006, 0, .008, .016, .024, stand)
    for h in f_:                # it stands up along the neck, a finger's breadth of air at most
        q = P + np.array([0, 0, 1]) * (h * tall / stand)[:, None]
        for _ in range(14): q = q + inw * np.clip(sdf.at(q) - gap, 0, .0012)[:, None] * (h > 0) * min(h / .02, 1)
        q = sdf.push_out(q, gap, 8); q = kit.relax(q, n, np.array([(i, i + 1, i + 1) for i in range(n - 1)]), 2, keep=np.isin(np.arange(n), (0, n - 1))); rows.append(q)
    rows = np.array(rows); fold = rows[-1]; L = s[-1]
    band = make.from_grid('band', rows, 'A', [[(a - L / 2, h) for a in s] for h in (-.006, 0, .008, .016, .024, stand)], 1.3); band.x += -inw.repeat(1, 0)[np.tile(np.arange(n), 6)] * .0005; band.rim = .0
    # the leaf: hung from the fold, so that it lies on the shirt as it will
    from clothes_kit import Piece, Cloth, line, curve
    w = float(np.linalg.norm(np.diff(fold, axis=0), axis=1).sum()) / 2; lf = [('edge', curve((-w - .006, -point), (-w * .60, -leaf - .010), (0, -leaf), (w * .60, -leaf - .010), (w + .006, -point))), ('front_R', line((w + .006, -point), (w, 0))), ('fold', line((w, 0), (-w, 0))), ('front_L', line((-w, 0), (-w - .006, -point)))]
    out = -inw
    def place(uv):
        k = np.clip((uv[:, 0] + w) / (2 * w) * (n - 1), 0, n - 1); i = np.minimum(k.astype(int), n - 2); f = (k - i)[:, None]; at = fold[i] * (1 - f) + fold[i + 1] * f; o = out[i] * (1 - f) + out[i + 1] * f; r = -uv[:, 1:2]
        side = np.clip(np.abs(uv[:, 0:1]) - w, 0, 1) * np.sign(uv[:, 0:1]); tang = (fold[i + 1] - fold[i]) / np.linalg.norm(fold[i + 1] - fold[i], axis=1, keepdims=True)
        return at + o * (.004 * np.minimum(r / .004, 1) + r * .30) - np.array([0, 0, 1]) * r * .93 + tang * side
    on = kit.Sdf.__new__(kit.Sdf); on.__dict__ = dict(sdf.__dict__); on.d = sdf.d.copy(); inv, m = c.welded(); x = np.zeros((m, 3)); np.add.at(x, inv, c.x); x /= np.bincount(inv, minlength=m)[:, None]; on.wear(x, inv[c.t]); on.wear(band.x, band.t)
    k = Cloth([Piece('leaf', lf, place)], [], .0075, dict(kit.STUFF['shirting'], bend=4e-4, shear=200)); top = k.edge[('leaf', 'fold')]; near = np.abs(k.uv[:, 1]) < .004; near[top] = True
    k.run(1.0, on, damp=6, gap=.0042, mu=.2, lock=near, vmax=.6, substeps=30)
    lp = make.from_cloth(k, 'leaf', 'A', 1.3, hems=('edge', 'front_L', 'front_R')); lp.rim = .012; lp.thick = .0032
    lp.no_rim = np.zeros(len(lp.x), bool); inv2, _ = k.welded(); lp.no_rim[inv2[top]] = True; lp.no_rim &= lp.x[:, 2] > -9
    lp.fine = lambda u, v, sm, hm, al, ch: (raised(hm, .0006, .002) - .0004 * bump(hm - .0055, .0012) + .0008 * bump(v, .004), wear(u, v, 5) - .05 * bump(hm, .003))
    band.fine = lambda u, v, sm, hm, al, ch: (.0005 * bump(v - .002, .001), wear(u, v, 6))
    return [band, lp], on

# ---------------------------------------------------------------- shoes
def sandals(body, kind='bands', colour=(74, 48, 34), sole=(38, 30, 26)):
    """Leather chappals: a sole of the foot's outline, straps laid over the foot."""
    from mathutils.geometry import convex_hull_2d
    parts = []
    for s, sx in (('L', 1), ('R', -1)):
        m = body.part('foot_' + s, 'toe_' + s) > .6; f = body.v[m].astype(float); low = f[:, 2].min(); q = f[f[:, 2] < low + .03][:, :2]; h = q[convex_hull_2d([tuple(a) for a in q])]; c = h.mean(0); h = np.vstack([h, h[:1]]); h = kit.even(h, 45)[:-1]
        if kit.cross2(h[:1] - c, h[1:2] - c)[0] < 0: h = h[::-1]
        o = h - np.roll(h, 1, 0) + np.roll(h, -1, 0) - h; o = np.stack([o[:, 1], -o[:, 0]], 1); o /= np.linalg.norm(o, axis=1, keepdims=True); h = h + o * .005
        for _ in range(2): h = .5 * h + .25 * (np.roll(h, 1, 0) + np.roll(h, -1, 0))
        toe, heel = h[:, 1].min(), h[:, 1].max(); lift = lambda y: low - .0125 + .010 * smooth(toe + .05, toe, y) ** 1.5
        ring = lambda z, g: np.column_stack([h + o * g, (lift(h[:, 1]) + z)]); rows = [ring(0, -.004), ring(.001, 0), ring(.007, .0008), ring(.0115, 0), ring(.0135, -.003)]
        rows = np.array(rows); rows = np.concatenate([rows, rows[:, :1]], 1); per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rows[2], axis=0), axis=1))]); side = make.from_grid('sole_side_' + s, rows, 'fixed', [[(a, z) for a in per] for z in (0, .004, .010, .0145, .018)]); parts.append((side, sole, .75))
        for nm, k, up in (('top', 4, 1), ('under', 0, -1)):
            r = rows[k][:-1]; n = len(r); mid = np.array([*c, lift(c[1]) + (.0135 if up > 0 else 0)]); inner = r * .5 + mid * .5; inner[:, 2] = lift(inner[:, 1]) + (.0135 if up > 0 else 0); x = np.vstack([r, inner, mid]); t = []
            for i in range(n): j = (i + 1) % n; t += [(i, j, n + j), (i, n + j, n + i), (n + i, n + j, 2 * n)]
            t = np.array(t); t = t if up > 0 else t[:, ::-1]
            if np.cross(x[t[0, 1]] - x[t[0, 0]], x[t[0, 2]] - x[t[0, 0]])[2] * up < 0: t = t[:, ::-1]
            p = make.Part('sole_%s_%s' % (nm, s), x, t, (x[:, :2] * (1, 1))[t], np.zeros(len(t), int), np.zeros(len(t), int), 'fixed', .7 if up > 0 else .3); parts.append((p, sole if up < 0 else tuple(v * 1.25 for v in colour), .8))
        # straps: planes through the foot, the outline of the cut from sole to sole
        def strap(name, y0, y1, wide, tilt=0.0, gap=.0022, lean=0.0):
            """y0, y1: where along the foot (0 heel .. 1 toe) the strap meets the sole on the outer and the inner side."""
            Y = lambda a: heel + (toe - heel) * a; lines = []; k = np.linspace(-.5, .5, 5)
            for w in k:
                pts = []; 
                for a in np.linspace(0, np.pi, 19):
                    # a point over the foot: from the outer side (a = 0) to the inner
                    u = .5 - .5 * np.cos(a); y = Y(y0 * (1 - u) + y1 * u) - w * wide; near = f[np.abs(f[:, 1] - y - lean * (f[:, 2] - low)) < .008]
                    if len(near) < 4: near = f[np.argsort(np.abs(f[:, 1] - y))[:40]]
                    lo, hi = near[:, 0].min(), near[:, 0].max(); cx = (lo + hi) / 2; d = np.array([np.cos(a) * sx, np.sin(a)]); rel = np.column_stack([near[:, 0] - cx, near[:, 2] - low]); ext = (rel @ d).max(); pts.append((cx, y + lean * ext * d[1], low, d, ext))
                e = np.array([q[4] for q in pts]); x = np.array([(q[0] + q[3][0] * (r + gap), q[1], q[2] + q[3][1] * (r + gap)) for q, r in zip(pts, e)])
                # support lines -> their envelope: hull of the cut
                x = np.array([[q[0], q[1], q[2]] for q in x]); lines.append(x)
            g = np.array(lines)
            for _ in range(2): g[:, 1:-1] = .5 * g[:, 1:-1] + .25 * (g[:, 2:] + g[:, :-2])
            g[:, 0, 2] = g[:, -1, 2] = low - .002; L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(g[2], axis=0), axis=1))]); uv = [[(a, w * wide) for a in L] for w in k]
            p = make.from_grid(name, g, 'fixed', uv, 1.5); n = kit.normals(p.x, p.t); mid = p.x - p.x.mean(0)
            if (n * mid).sum() < 0: p.t = p.t[:, ::-1]; p.cuv = p.cuv[:, ::-1]
            p.rim = .004; p.thick = .0022; p.hem = np.minimum(np.abs(p.cuv[..., 1] + wide / 2), np.abs(p.cuv[..., 1] - wide / 2)); p.along = p.cuv[..., 0]; return p
        for q in ([('a', .60, .80, .026), ('b', .80, .60, .026)] if kind == 'bands' else [('a', .74, .76, .022), ('b', .44, .46, .018)]): parts.append((strap('strap_%s_%s' % (q[0], s), *q[1:]), colour, .6))
    out = []
    for p, c, r in parts:
        p.paint = np.broadcast_to(np.array(c) / 255., p.cuv.shape[:2] + (3,)).copy(); p.rough = np.full(p.cuv.shape[:2], r); p.weights = body_weights(body, p.x, p.t, body.part('foot', 'toe')[body.t].min(1) > .3, 4); p.share = .0
        if p.name.startswith('strap'): p.fine = lambda u, v, sm, hm, al, ch: (.0006 * smooth(0, .003, hm) - .0004 * bump(hm - .0035, .0008) * (.6 + .4 * np.cos(al * 2 * np.pi / .003)) + .00015 * noise(u, v, .002, 3), 1 - .25 * np.clip(noise(u, v, .02, 4), 0, 1) + .15 * bump(hm, .0015))
        else: p.fine = lambda u, v, sm, hm, al, ch: (.0002 * noise(u, v, .003, 3), 1 - .2 * np.clip(noise(u, v, .03, 4), 0, 1))
        out.append(p)
    return out

# ---------------------------------------------------------------- bags worn on the body
BAG = 208       # vertex blue: had by some only
def leather(colour, stitched=.0035, rough=.62):
    def fine(u, v, sm, hm, al, ch): return .00022 * noise(u, v, .0035, 3) + .0004 * noise(u, v, .03, 5) + np.where(hm < .05, stitch(hm - stitched, al, deep=.0005, pucker=.0003), 0), (1 - .22 * np.clip(noise(u, v, .05, 4), 0, 1) - .10 * np.clip(noise(u, v, .006, 8), 0, 1) + .12 * bump(hm, .0012))[:, None] * np.ones(3)
    return fine
def dyed(p, colour, rough=.62): p.paint = np.broadcast_to(np.array(colour) / 255., p.cuv.shape[:2] + (3,)).copy(); p.rough = np.full(p.cuv.shape[:2], rough); return p

def strap(name, way, wide, on, colour, gap=.003, lay=True, n=70):
    """A band laid along a way of points over whatever is worn (on: Sdf)."""
    q = cut.spline(way, 30).astype(float); d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); s = np.linspace(0, d[-1], n); q = np.stack([np.interp(s, d, q[:, k]) for k in range(3)], 1)
    for _ in range(12):        # drawn tight, never into the body
        q[1:-1] = .5 * q[1:-1] + .25 * (q[2:] + q[:-2]); q = on.push_out(q, gap, 3) if lay else q
    N = on.at(q, True)[1]; N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6); N = kit.relax(N, n, np.array([(i, i + 1, i + 1) for i in range(n - 1)]), 6); T = np.gradient(q, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True); N -= (N * T).sum(1, keepdims=True) * T; N /= np.linalg.norm(N, axis=1, keepdims=True); B = np.cross(N, T); w = np.linspace(-.5, .5, 5) * wide; L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    g = np.array([[on.push_out((q[i] + B[i] * a)[None], gap, 3)[0] if lay else q[i] + B[i] * a for i in range(n)] for a in w]); p = make.from_grid(name, g, 'fixed', [[(l, a) for l in L] for a in w], .9, some=BAG); m = kit.normals(p.x, p.t)
    if (m * np.tile(N, (5, 1))).sum() < 0: p.t = p.t[:, ::-1]; p.cuv = p.cuv[:, ::-1]
    p.rim = .004; p.thick = .0025; p.hem = np.minimum(np.abs(p.cuv[..., 1] + wide / 2), np.abs(p.cuv[..., 1] - wide / 2)); p.along = p.cuv[..., 0]; p.fine = leather(colour); return dyed(p, colour)

def pouch(name, at, out, size, colour, flap=.55, soft=.10):
    """A soft bag: at: middle of its back; out: which way it faces; size: wide, high, deep."""
    w, h, d = size; out = np.array(out, float); out[2] = 0; out /= np.linalg.norm(out); X = np.cross((0, 0, 1.0), out); at = np.array(at, float); a = np.linspace(0, 2 * np.pi, 41); e = 3.2; cs, sn = np.cos(a), np.sin(a); cx, cy = np.sign(cs) * np.abs(cs) ** (2 / e), np.sign(sn) * np.abs(sn) ** (2 / e)
    prof = [(-.5, .05), (-.5, .55), (-.497, .86), (-.47, .97), (-.42, 1.0), (-.25, 1.03), (0, 1.04), (.2, 1.0), (.36, .93), (.45, .84), (.49, .68), (.50, .40), (.50, .04)]; pr = np.array(prof); t = np.linspace(0, len(pr) - 1, 34); pr = np.stack([np.interp(t, np.arange(len(pr)), pr[:, k]) for k in (0, 1)], 1); pr[1:-1] = .5 * pr[1:-1] + .25 * (pr[2:] + pr[:-2]); r = np.random.default_rng(4); rows = []
    for z, k in pr: thin = 1 - .45 * smooth(-.1, .5, z); y = cy * d / 2 * k * thin; x = cx * w / 2 * (k if abs(z) > .47 else .5 + .5 * k); rows.append(at + X * x[:, None] + out * (y + d / 2)[:, None] + np.array([0, 0, 1]) * (z * h - .012 * (1 - np.abs(cx)) * (z > .3))[:, None])
    g = np.array(rows); g += (noise(np.repeat(np.arange(len(g)), 41) * .012, np.tile(np.minimum(np.arange(41), 40 - np.arange(41)), len(g)) * .014, .05, 6) * .0035).reshape(len(g), 41, 1) * out; V = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(g.mean(1) + (g - g.mean(1, keepdims=True))[:, 0], axis=0), axis=1))]); U = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(g[16], axis=0), axis=1))]); p = make.from_grid(name, g, 'fixed', [[(u, v) for u in U] for v in V], .8, some=BAG); n = kit.normals(p.x, p.t)
    if (n * (p.x - p.x.mean(0))).sum() < 0: p.t = p.t[:, ::-1]; p.cuv = p.cuv[:, ::-1]
    tall = V[-1]; edge = V[int(.80 * len(V))] - flap * h; base = leather(colour)
    def fine(u, v, sm, hm, al, ch): x = np.full(len(u), .5); q = v - edge; front = (u > 0) & (u < U[20]); h_, c = base(u, v, x, x, al, ch); return h_ + np.where(front, raised(q, .0016, .0014) + stitch(q - .004, u, deep=.0005, pucker=.0003), 0), c * np.where(front, 1 - .3 * bump(np.minimum(q, 0) + .001, .0015) * (q < .001), 1)[:, None]
    p.fine = fine; return dyed(p, colour)

def sling(body, on, colour=(62, 44, 36), side=-1, size=(.23, .19, .075)):
    """A bag worn across: the strap over the far shoulder, the bag in front of the hip."""
    j = body.j; sx = abs(j['arm_L'][0]); nk = j['neck'][2]; hip = j['pelvis'][2] - .01; fy = lambda x, z: float(on_front(on, x, z)); a = side; top = hip + size[1] / 2 - .02; x0 = a * .085; w = size[0] / 2
    f = np.array([x0, fy(x0, hip) - .004, hip]); out = np.array([a * .35, -1, 0]); X = np.cross((0, 0, 1.0), out / np.linalg.norm(out)); e1, e2 = f - X * w * .92, f + X * w * .92; e1[2] = e2[2] = top; inner, outer = (e1, e2) if abs(e1[0]) < abs(e2[0]) else (e2, e1); s = -a
    way = [tuple(inner + out * .02), (0, fy(0, j['chest'][2] - .12) - .01, j['chest'][2] - .12), (s * sx * .42, fy(s * sx * .42, j['chest'][2] + .02) - .01, j['chest'][2] + .02), (s * sx * .60, -.07, nk - .05), (s * sx * .60, 0, nk - .0), (s * sx * .55, .08, nk - .06), (0, .16, j['chest'][2] - .04), (a * .10, .15, j['spine1'][2] + .06), (a * .175, .03, hip + .13), tuple(outer + out * .02)]
    b = pouch('bag', f, out, size, colour); r = strap('bag_strap', way, .024, on, colour); r.weights = body_weights(body, r.x, r.t, arms(body)[body.t].max(1) < .3, 6); b.weights = np.zeros((len(b.x), len(sk.NAMES))); b.weights[:, sk.INDEX['pelvis']] = 1; return [b, r]
def on_front(on, x, z):
    y = np.linspace(-.40, 0, 200); d = on.at(np.column_stack([np.full(200, x), y, np.full(200, z)])); k = np.nonzero(d < .004)[0]; return y[k[0]] if len(k) else -.1

# ---------------------------------------------------------------- skin that shows
def sunk(q, bare):
    """Under a sleeve the arm is a little thinner than it is: a bent elbow would come through the cloth."""
    q.x = q.x - kit.normals(q.x, q.t) * bare.sunk[:, None]; return q

def skin(body, clothes, density=1.5, waist=False, skirt=False):
    """Arms, hands, feet, shins where no cloth covers them, and a hand's breadth under it. The neck and its bib are the head's."""
    v = body.v.astype(float); n = kit.normals(v, body.t); x = np.concatenate([p.x for p in clothes]); o = 0; t = []
    for p in clothes: t.append(p.t + o); o += len(p.x)
    t = np.concatenate(t); up = np.array([0, 0, 1.0]); open_ = np.zeros(len(v)); r = np.random.default_rng(1); D = r.normal(size=(40, 3)); D /= np.linalg.norm(D, axis=1, keepdims=True)
    for d in D: q = np.where(((n @ d) > .05)[:, None], d, 0) + 1e-9; hit = kit.cast(x, t, v - n * .004, q, 1.2); open_ += ((n @ d) > .05) * (hit >= 1.19)
    seen = open_ > 2.5      # rays of about twenty: one alone slips out along a sleeve
    s, b, a = kit.neighbours(len(v), body.t); reach = np.where(seen, 0.0, 9.0); dist = np.linalg.norm(v[a] - v[b], axis=1)
    for _ in range(14): np.minimum.at(reach, a, reach[b] + dist)
    keep = reach < .050
    limb = body.part('arm', 'fore', 'hand', 'thumb', 'index', 'middle', 'ring', 'little', 'shin', 'foot', 'toe', 'thigh') > .5
    if waist: limb |= (v[:, 2] < body.j['chest'][2] - .06) & (v[:, 2] > body.j['pelvis'][2] + .04)     # where a sari leaves a hand's breadth free
    if skirt: keep &= (v[:, 2] < (.20 if skirt is True else skirt)) | (body.part('shin', 'thigh', 'foot', 'toe') < .5)      # no leg inside a closed skirt: a walking calf would come through it
    keep &= limb
    face = keep[body.t].any(1) & limb[body.t].all(1); p = make.body_part(body, face, 'skin', density); p.faces = face; p.fine = skin_relief(p, body.sex)
    p.deep = .009 * smooth(.004, .017, reach) * (body.part('arm', 'fore') > .5); p.sunk = p.deep[np.unique(body.t[face])]; return sunk(p, p)

SKIN_TONE = np.array([156, 110, 84]) / 255.
def skin_set(sex, kept={}):
    if sex == 'C': sex = 'W'       # the bodies share one unwrap
    """The skin of arms, legs, hands and feet (limbs.py): colour, height in metres, roughness, thinness on the base mesh's own unwrap."""
    if sex not in kept:
        z = np.load('E:/ClaudeWS/tg-data/pax-shared/skin_%s.npz' % sex); kept[sex] = {k: z[k][::-1] for k in ('colour', 'height', 'rough', 'thin')}
    return kept[sex]
def sampled(a, u, v):
    """Bilinear at places 0..1 (row 0 is v = 0)."""
    H, W = a.shape[:2]; x, y = np.clip(u * W - .5, 0, W - 1.001), np.clip(v * H - .5, 0, H - 1.001); i, j = x.astype(int), y.astype(int); f, g = x - i, y - j; g_ = lambda r, c: a[r, c].astype(np.float32)
    if a.ndim > 2: f, g = f[:, None], g[:, None]
    return (g_(j, i) * (1 - f) + g_(j, i + 1) * f) * (1 - g) + (g_(j + 1, i) * (1 - f) + g_(j + 1, i + 1) * f) * g
def skin_relief(p, sex): size = p.size; return lambda u, v, sm, hm, al, ch: (sampled(skin_set(sex)['height'], u / size[ch], v / size[ch]), np.ones(len(u)))

# ---------------------------------------------------------------- putting an outfit together
ORDER = {'skin': 0, 'sock': 0, 'shoe_L': 0, 'shoe_R': 0, 'trousers': 1, 'mundu': 1, 'blouse': 1, 'tucked': 0, 'shirt': 2, 'kurta': 2, 'drape': 3, 'shawl': 3}
def beneath(parts, lows, normals, deep=.028, gap=.003):
    """Coarse levels: a long triangle cuts a corner, and what is worn beneath comes through. its vertices go back under.
    (Not the pleated skirt: its folds face both ways.)"""
    B = np.array([(1, 0, 0), (0, 1, 0), (0, 0, 1), (.5, .5, 0), (0, .5, .5), (.5, 0, .5), (1 / 3, 1 / 3, 1 / 3), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)])
    for i, p in enumerate(parts):
        o = lows[i]; over = [q for k, q in enumerate(lows) if q is not None and ORDER.get(parts[k].name, -1) > ORDER.get(p.name, 9)]
        if o is None or not over: continue
        x = np.concatenate([q.x.reshape(-1, 3) for q in over]); t = np.arange(len(x), dtype=np.int32).reshape(-1, 3); X = o.X.copy(); n = normals[i]
        if p.name.startswith('shoe'):      # (its opening is rolled in: back along its own face it would be thrown out through the hem)
            z = p.x[:, 2]; n = p.x - p.x[z > z.max() - .025].mean(0); n[:, 2] = 0; n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
        for _ in range(5):
            q = np.einsum('kj,ijd->ikd', B, X[o.vid]); m = np.einsum('kj,ijd->ikd', B, n[o.vid]); m /= np.maximum(np.linalg.norm(m, axis=2, keepdims=True), 1e-9); q = q.reshape(-1, 3); m = m.reshape(-1, 3)
            hit = kit.cast(x, t, q + m * gap, -m, deep); need = np.where(hit < deep - 1e-4, hit, 0).reshape(len(o.vid), -1); back = np.zeros(len(X))
            for k in range(3): np.maximum.at(back, o.vid[:, k], (need * (B[:, k] > .15)).max(1))
            if back.max() < 3e-4: break
            X -= n * back[:, None]
        far = np.linalg.norm(X - o.X, axis=1); X = o.X + (X - o.X) * np.minimum(1, (.012 if p.name.startswith('shoe') else .035) / np.maximum(far, 1e-9))[:, None]; X = p.clear[0].push_out(X, p.clear[1] * .85, 3) if p.clear else X; o.X = X; o.x = X[o.vid]      # (and never into the wearer)

LEVELS = (15000, 5400, 1990, 450)      # near (to 4 m), 4 to 14 m, beyond, the shadow's
skin_orm = {}
def openings(parts, body, every=(.015, .024)):
    """Where the skin comes out. The cloth moves just as the breast does that comes with the head, and lies a little
    off it; there and at the sleeves the far cuts keep enough points of the edge to stay round."""
    neck = np.array(body.j['neck']); bare = {'band', 'leaf'}.isdisjoint(p.name for p in parts); cloth = sorted([p for p in parts if p.kind in 'ABC'], key=lambda p: ORDER.get(p.name, 2)); sdf = kit.Sdf(body); up = 0
    for p in cloth:
        if p.name in ('band', 'leaf'): continue
        e = np.sort(np.concatenate([p.t[:, [0, 1]], p.t[:, [1, 2]], p.t[:, [2, 0]]]), 1); e, n = np.unique(e, axis=0, return_counts=True); edge = np.unique(e[n == 1]); edge = edge[~p.no_rim[edge]] if p.no_rim is not None and np.ndim(p.no_rim) else edge; d = np.linalg.norm((p.x - neck) * (1, 1, .8), axis=1)
        if (d < .15).any():
            k = smooth(.23, .16, d) * (1 if bare else smooth(.08, .115, d));      # (a collar stands as it was sewn on)
            w = body_weights(body, p.x, p.t, None, 2); p.weights = p.weights * (1 - k[:, None]) + w * k[:, None]; back = smooth(neck[1], neck[1] + .05, p.x[:, 1]); y = sdf.push_out(p.x, .0055 + .0035 * up + .005 * back, 6); p.x = p.x + kit.relax(y - p.x, len(y), p.t, 3) * k[:, None]; up += 1
        arm = p.weights[:, [i for i, n in enumerate(sk.NAMES) if n.startswith(('arm', 'fore'))]].sum(1); p.keep = np.array(p.keep, float)
        for some, gap in ((d[edge] < .20, every[0]), ((arm[edge] > .5) & (d[edge] >= .20), every[1])):
            got = np.zeros((0, 3))
            for i in edge[some]:
                if not len(got) or np.linalg.norm(got - p.x[i], axis=1).min() > gap: got = np.concatenate([got, p.x[i:i + 1]]); p.keep[i] = 1e7

def upon(p, under, body):
    """The last word on a shawl over a garment: it moves just as what it lies on and stands a little off it, whatever was done to either at the neck."""
    tri, b, dist = kit.nearest(under.x, under.t, p.x); w = (under.weights[under.t[tri]] * b[..., None]).sum(1); k = kit.relax(1 - smooth(.022, .05, dist), len(dist), p.t, 6)[:, None]
    p.weights = p.weights * (1 - k) + w * k; sdf = kit.Sdf(body); lifted(p, under, sdf, gap=.0065, far=.025); pressed(under, [p], sdf, gap=.010, least=.003)

def outfit(name, body, parts, shares, facts, sit=False, layout=None, way=None):
    """shares: triangles of the full mesh for each part (None: as it is). layout: the atlas of the standing cut, for the
    seated one: only its folds and shade are new. Returns the layout."""
    t0 = time.time(); bpy.ops.wm.read_factory_settings(use_empty=True)
    openings(parts, body); by = {p.name: p for p in parts}
    if 'shawl' in by and 'kurta' in by: upon(by['shawl'], by['kurta'], body)
    if 'drape' in by and 'blouse' in by: upon(by['drape'], by['blouse'], body)
    v = body.v.astype(float); wall_v = [v - kit.normals(v, body.t) * (.011 * (body.part('arm', 'fore') > .5))[:, None]]; wall_t = [body.t]; o = len(body.v)      # (the arm under a sleeve is thinner: not inside its own shade)
    for p in parts:
        if p.kind != 'skin' and not p.name.startswith('bag'): wall_v.append(p.x); wall_t.append(p.t + o); o += len(p.x)
    wall = (np.concatenate(wall_v), np.concatenate(wall_t)); dense_n = [kit.normals(p.x, p.t) for p in parts]; place, scale = layout or make.pack(parts, SIZE)
    W = [p.weights for p in parts]; obs = []; total = sum(shares.get(p.name, len(p.t)) for p in parts)
    for level, goal in enumerate(LEVELS):
        for aim in (1, .94, .88, .82, .76, .7, .62, .54, .46, .38, .31, .25, .2, .15):      # the seams of the cut keep some triangles alive: aim lower until it fits
            lows = []
            for i, p in enumerate(parts):
                want = shares.get(p.name, len(p.t)); k = int(want * aim) if level == 0 else int(want * goal * aim / total * getattr(p, 'far', 1.0))
                lows.append(make.reduce(getattr(p, 'drawn', p), k, dense_n[i], (.10, .12, .2, .45)[level], (40, 40, 25, 12)[level], calm=level < 2) if k >= 8 else None)
            rest = lambda: [make.finished(p, q, n, level < 2, wall if level < 3 else None) for p, q, n in zip(parts, lows, dense_n)]
            if sum(len(q.x) for q in rest() if q is not None) <= goal: break
        if level: beneath(parts, lows, dense_n)
        lows = rest()
        ob, corners = make.build_mesh(name + ('' if level == 0 else '_lod%d' % level), parts, lows, place, scale, SIZE, W, None); obs.append(ob); print('LEVEL', level, len(ob.data.polygons), {p.name: 0 if q is None else len(q.x) for p, q in zip(parts, lows)}, flush=True)
        if level == 1: maps = make.bake(        # (the game draws no finer one: the folds are taken for this one)
            parts, dense_n, lows, place, scale, SIZE, ob, corners, wall)
    colour, normal, orm = maps
    if way:      # (somebody on the floor)
        import clothes_floor as floor
        for ob in obs: floor.to_bind(ob, way)
    if not layout:
        i = next(k for k, p in enumerate(parts) if p.kind == 'skin'); p = parts[i]; u1 = make.atlas_uv(p, i, place, scale, SIZE, p.chart, p.cuv); val, own = make.raster(SIZE, u1, p.source_uv); val = make.dilate(SIZE, val, own, 6); m = own != 0; z = skin_set(body.sex); u, v = val[m, 0], val[m, 1]
        colour.reshape(-1, 3)[m] = np.clip(sampled(z['colour'], u, v) / 255, 0, 1); r = orm.reshape(-1, 4); r[m, 1] = sampled(z['rough'], u, v) / 255; r[m, 2] = sampled(z['thin'], u, v) / 255; r[m, 3] = 0; skin_orm[body.sex, name] = m, r[m, 1:3].copy()
    else: m, q = skin_orm[body.sex, name.replace('_floor', '').replace('_sit', '')]; orm.reshape(-1, 4)[m, 1:3] = q; orm.reshape(-1, 4)[m, 3] = 0
    OUT.mkdir(parents=True, exist_ok=True); base = OUT / name
    info = sk.export(obs, body.sex, str(base) + '.glb', sit=sit, facts=facts)
    for suffix, a, srgb in (('_colour', colour, True), ('_normal', normal, False), ('_orm', orm, False))[1 if layout else 0:]: (WORK / 'maps').mkdir(exist_ok=True); save_map(str(base) + suffix, a, srgb)
    print('OUTFIT', name, '%.0f s' % (time.time() - t0), info['tris'], flush=True)
    if max(a - b for a, b in zip(info['tris'], (16000, 5600, 2000, 460))) > 0: print('TOO MANY TRIANGLES', name, info['tris'], flush=True)
    return place, scale

def save_map(path, a, srgb):
    """PNG into PAX_WORK/maps; tools/people_webp.gd makes the WebP of it (Blender's own drops the colour where alpha is 0)."""
    a = (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4        # worked out at twice the size it is kept at: the weave and the pattern come from the fabrics, not from here
    if not srgb:
        if path.endswith('_normal'): n = a * 2 - 1; a = n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6) * .5 + .5
    kit.save_image(str(WORK / 'maps' / (Path(path).name + '.png')), a, srgb)

# ---------------------------------------------------------------- the outfits
def pulls(u, v, at, towards, seed=1, deep=.0024, near=.022, far=.15, n=2.6, open_=1.0):
    """The creases that run out from an armpit or a crotch like the ribs of a fan."""
    x, y = u - at[0], v - at[1]; r = np.hypot(x, y); a = np.arctan2(y, x) - math.atan2(towards[1], towards[0]); a = (a + np.pi) % (2 * np.pi) - np.pi; q = np.sin(a * n * 2 + 1.8 * noise(u, v, .09, seed, 2) + seed)
    return deep * np.sign(q) * np.abs(q) ** 1.4 * smooth(near * .3, near * 1.6, r) * (1 - smooth(far * .35, far, r)) * np.exp(-(a / open_) ** 2)

in_seat = lambda x, wrap=False: (x[:, 2] < .425) & (x[:, 2] > (.28 if wrap else -1)) & (x[:, 1] > -.185) & (np.abs(x[:, 0]) < (.15 if wrap else 9))      # inside the seat (cut.sit_down); a skirt hangs down before it
def even_seams(p, near=.010, times=6):
    """Where two pieces were sewn, the welded vertices make a zigzag: evened out in a strip beside the seam."""
    keep = np.ones(len(p.x)); keep[p.t[p.seam < near]] = 0; p.x = kit.relax(p.x, len(p.x), p.t, times, keep=keep)

def shirt_part(c, body, density=1.0, pocket=True, button=(.55, .5, .42), seated=False, roll=0.0):
    """The draped shirt with its placket, buttons, pocket, hems and seams as relief."""
    p = make.from_cloth(c, 'shirt', 'A', density, halves=('sleeve_L', 'sleeve_R'), hems=('hem', 'open', 'neck')); F = c.facts; names = p.names; p.rim = .028; even_seams(p, .008, 4)
    fl, fr, bk = names.index('front_L'), names.index('front_R'), names.index('back'); buttons = np.arange(F['vs'] - .004, .08, -.086)
    # nothing turned in at the neck: the collar stands there
    zn = body.j['neck'][2]; r = np.hypot(p.x[:, 0], p.x[:, 1] - body.j['neck'][1]); inv, _ = c.welded(); p.no_rim = np.zeros(len(p.x), bool)
    for e in (('front_L', 'neck'), ('front_R', 'neck'), ('back', 'neck')): p.no_rim[inv[c.edge[e]]] = True
    def fine(u, v, sm, hm, al, ch):
        front = (ch == fl) | (ch == fr); h = hem(hm, al, .02) + seam(sm); col = wear(u, v) * (1 - .10 * bump(sm, .0018)) * (1 - .05 * bump(hm - .018, .0015)); m = np.ones(len(u))
        # the placket: a band 34 mm wide down the front, stitched at both edges
        d = .017 - np.abs(u); pl = front & (v < F['vn'] + .02); h = h + np.where(pl, raised(d, .0013, .0014) + np.where(d > 0, stitch(d - .0055, v, deep=.0004, pucker=.0004), 0), 0); col = col * np.where(pl, 1 - .22 * bump(np.minimum(d, 0) + .0006, .0012) * (d < .0008), 1)
        for k, sx in ((fl, 1), (fr, -1), (bk, 1), (bk, -1)):
            m_ = ch == k; h[m_] += pulls(u[m_], v[m_], (sx * F['half'], F['under']), (-sx, .15 if k != bk else -.2), 3 + k)
        for k in ('sleeve_L', 'sleeve_R'):
            m_ = ch == names.index(k); a, b_ = u[m_], v[m_]; h[m_] += sum(pulls(a, b_, (sx * F['w'], F['sleeve']), (-sx, -.1), 6 + sx, .0022, far=.11) for sx in (1, -1))
            if roll:        # turned up three times
                f = b_ / roll; h[m_] += .0010 * (b_ < roll) - .0011 * sum(bump(b_ - roll * z - .002 * noise(a, a * 0, .03, 5), .0016) for z in (.36, .70, 1.0)); q = (b_ - roll - .05) / .05; h[m_] += .0016 * np.sin(b_ * 2 * np.pi / .021 + 2.5 * noise(a, b_ * .5, .05, 8)) * np.exp(-q * q)
                col[m_] *= 1 - .18 * sum(bump(b_ - roll * z, .0014) for z in (.36, .70, 1.0))
        for b in buttons:
            r = np.hypot(u, v - b); on = pl & (r < .012); h = np.where(on, h + .0013 * smooth(.0058, .0049, r) - .0005 * smooth(.0036, .0026, r) - .0009 * sum(bump(np.hypot(u - a, v - b - e), .0007) for a in (-.0011, .0011) for e in (-.0011, .0011)), h); col = np.where(on, col * (1 - .35 * bump(r - .0064, .001)), col); m = np.where(on & (r < .0057), 0, m); 
        rgb = np.repeat(col[:, None], 3, 1); rgb = np.where((m < .5)[:, None], np.array(button) * (1 - .5 * sum(bump(np.hypot(u - a, ((v - buttons[0]) + .044) % .088 - .044 - e), .0007) for a in (-.0011, .0011) for e in (-.0011, .0011)))[:, None], rgb)
        if pocket:
            x, y = u - .098, v - (F['vn'] - .175); w, l = .056, .066; q = np.minimum(np.minimum(w - np.abs(x), y + l), l - y) ; q = np.minimum(q, (w - np.abs(x) + (y + l) - .018) * .7); on = ch == fl
            h = np.where(on, h + raised(q, .0011, .0013) + np.where((q > 0) & (l - y > .004), stitch(q - .002, x + y, deep=.0004, pucker=.0005), 0) + np.where((q > 0), raised(.026 - (l - y), .0005, .0012), 0), h); rgb = np.where((on & (q < .001) & (q > -.004))[:, None], rgb * (1 - .20 * bump(q + .0007, .0012))[:, None], rgb)
        return h, rgb, m
    p.fine = fine
    # weights: the trunk's pieces from the trunk, the sleeves from the arms, evened out over the seams
    arm = body.part('arm', 'fore', 'hand', 'thumb', 'index', 'middle', 'ring', 'little'); bt = arm[body.t].mean(1); sl = np.zeros(len(p.x), bool)
    for k in ('sleeve_L', 'sleeve_R'): sl[np.unique(p.t[p.chart == names.index(k)])] = True
    w1 = body_weights(body, p.x, p.t, bt < .75, 0); w2 = body_weights(body, p.x, p.t, bt > .25, 0); w = np.where(sl[:, None], w2, w1); used = w.max(0) > 0; w[:, used] = kit.relax(w[:, used], len(p.x), p.t, 60)
    if roll: cuff_ = np.zeros(len(p.x)); on = p.cuv[..., 1] < roll; on &= (p.chart >= min(names.index('sleeve_L'), names.index('sleeve_R')))[:, None]; cuff_[p.t[on]] = 1; p.x = p.x + kit.normals(p.x, p.t) * (.0036 * cuff_)[:, None]
    if seated and seated != 'floor': p.drop(in_seat(p.x)[p.t].any(1))      # what he sits on
    p.weights = w if seated else hang(p.x, w, body.sex); p.loose = smooth(body.j['spine2'][2], c.facts['hem_z'], p.x[:, 2]) * (.12 if seated else .35); return p

def mundu_part(c, body, under=None, density=.85, seated=False):
    p = make.from_cloth(c, 'mundu', 'B', density, hems=('hem', 'end')); F = c.facts; p.rim = .022; round_ = F['L'] - F['over']; u = p.cuv[..., 0]; p.drop((u > round_ + (.66 if seated else .30)).any(1))
    t_ = (p.cuv[..., 0].mean(1) < .026) & (p.cuv[..., 1].mean(1) > .03); p.chart = np.where(t_, 1, 0); p.cut = p.chart.copy(); p.cuv[t_] = p.cuv[t_][..., ::-1]; p.swap = 1; p.names = ['mundu', 'end']
    def fine(u, v, sm, hm, al, ch):
        u, v = np.where(ch == 1, v, u), np.where(ch == 1, u, v)
        # the sharp lines of the folded and ironed cloth, its selvedge
        lines = sum(bump(((u + .11) % .27) - .135, .0016) * s for s in (.0007,)) + .0007 * bump(v - F['tall'] * .52, .0016); return .0004 * noise(u, v, .03, 4) + .0030 * noise(u, v * .10, .075, 21) * smooth(0, .10, F['tall'] - v) + lines + raised(.004 - hm, .0004, .001), wear(u, v, 3) * (1 - .10 * smooth(.09, .0, v) * np.clip(.4 + noise(u, v, .04, 12), 0, 1))
    p.fine = fine; w = body_weights(body, p.x, p.t, body.part('arm', 'fore', 'hand', 'thumb', 'index', 'middle', 'ring', 'little')[body.t].max(1) < .3, 30); p.weights = w if seated else hang(p.x, w, body.sex); p.loose = smooth(F['tall'] * .9, 0, p.x[:, 2]) * (.2 if seated else .8)
    if seated and seated != 'floor': p.drop(in_seat(p.x, True)[p.t].any(1))
    inv, _ = c.welded(); p.no_rim = np.zeros(len(p.x), bool); p.no_rim[inv[c.edge[('mundu', 'inner')]]] = True; p.no_rim[inv[c.edge[('mundu', 'top')]]] = True; return p

def hidden(p, others, body, far=.06, least=.02, poke=.035):
    """Drops what lies under other cloth, but for a hand's breadth from where it comes out."""
    x = np.concatenate([q.x for q in others]); o = 0; t = []
    for q in others: t.append(q.t + o); o += len(q.x)
    t = np.concatenate(t); n = kit.normals(p.x, p.t); hits = np.zeros(len(p.x)); D = np.random.default_rng(2).normal(size=(24, 3)); D /= np.linalg.norm(D, axis=1, keepdims=True); all_ = np.zeros(len(p.x))
    for d in D: on = (n @ d) > .15; h = kit.cast(x, t, p.x + n * .001, np.where(on[:, None], d, n), .5); hits += on * (h < .49); all_ += on
    cover = hits >= all_ - .5; cover |= kit.cast(x, t, p.x - n * .0005, -n, poke) < poke - 1e-4      # (what stands out through the cloth above it was pressed as far as it goes)
    s, b, a = kit.neighbours(len(p.x), p.t); reach = np.where(cover, 9.0, 0.0); L = np.linalg.norm(p.x[a] - p.x[b], axis=1)
    for _ in range(40): np.minimum.at(reach, a, reach[b] + L)
    p.drop((reach > far)[p.t].all(1)); p.reach = reach; return p

def thinner(p, by=.016):
    """After hidden(): what stays of a legging under a kurta is a little thinner, or the thigh of a long step comes through."""
    p.x = p.x - kit.normals(p.x, p.t) * (by * smooth(.004, .045, p.reach))[:, None]; return p

def tucked_away(p, top, near=.030, inside=.065):
    """Drops what is under a shirt while its wearer sits: in the fold across the belly one goes into the other."""
    tri, _, d = kit.nearest(top.x, top.t, p.x); edge = np.full(len(top.x), 9.0); low = np.array([top.cuv[top.chart == k][..., 1].min() if (top.chart == k).any() else 0 for k in range(top.chart.max() + 1)])[top.chart]; np.minimum.at(edge, top.t, np.where(top.cuv[..., 1] < low[:, None] + .12, top.hem, 9.0)); s, b, a = kit.neighbours(len(top.x), top.t); L = np.linalg.norm(top.x[a] - top.x[b], axis=1); reach = np.where(edge < .004, 0, 9.0)
    for _ in range(40): np.minimum.at(reach, a, reach[b] + L)
    p.drop(((d < near) & (reach[top.t[tri]].min(1) > inside))[p.t].all(1)); return p

def pressed(p, others, sdf, deep=.05, gap=.0045, least=.0028):
    """What is worn over a garment presses it flat: where it stands out through it, it goes back beneath."""
    x = np.concatenate([q.x for q in others]); o = 0; t = []
    for q in others: t.append(q.t + o); o += len(q.x)
    t = np.concatenate(t)
    for _ in range(4):
        g = sdf.at(p.x, True)[1].astype(float); g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); hit = kit.cast(x, t, p.x + g * .001, -g, deep); out = np.where(hit < deep - 1e-4, hit - .001 + gap, 0); near = kit.cast(x, t, p.x - g * .001, g, gap + .001); out = np.maximum(out, np.where(near < gap, gap - near, 0))
        if out.max() < 2e-4: break
        wide = kit.relax(out, len(out), p.t, 8); out = np.maximum(out, wide); p.x = sdf.push_out(p.x - g * out[:, None], least, 3)
    return p

def lifted(p, under, sdf, gap=.003, far=.02):
    """What was pressed as flat as the wearer allows: now the cloth over it gives way."""
    for _ in range(3):
        g = sdf.at(p.x, True)[1].astype(float); g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); hit = kit.cast(under.x, under.t, p.x + g * far, -g, far + gap); out = np.where(hit < far + gap - 1e-4, far + gap - hit, 0)
        if out.max() < 2e-4: break
        p.x = p.x + g * np.maximum(out, kit.relax(out, len(out), p.t, 8))[:, None]
    return p

def with_mundu(name='fit_shirt_mundu01', **cutting):
    body = kit.Body('M'); sdf = kit.Sdf(body); m = draped(name + '_mundu', lambda: cut.mundu(body, sdf)); w = m.facts['waist']; d = kit.drum(m.x, w - .32, w, (0, body.j['spine1'][1] - .02)); sdf.solid(*d); body.under.append((*d, 'pelvis')); c = draped(name + '_shirt', lambda: cut.shirt(body, sdf, **cutting))
    shirt = shirt_part(c, body); col, on = collar(c, body, sdf); top = body.j['neck'][2]
    for q in col: w = body_weights(body, q.x, q.t, body.part('head', 'jaw', 'arm', 'fore', 'hand')[body.t].max(1) < .5, 30); q.weights = w
    lower = hidden(mundu_part(m, body), [shirt], body); feet = sandals(body); bare = skin(body, [shirt, lower] + feet, skirt=True)
    parts = [shirt, *col, lower, bare, *feet]; shares = {'shirt': 4700, 'band': 220, 'leaf': 320, 'mundu': 2400, 'skin': 3300}
    shirt.clear = (sdf, .0035)
    sets = MUNDUS
    facts = dict(garment='shirt_mundu', skirted=True, neck='collar', ages=['middle', 'old'], sets=[{'a': a, 'b': b} for a, b in sets])
    return body, parts, shares, facts

MUNDUS = [(['shirt_check_small', '9fb6cc'], ['mundu_line', 'f1ecdc']), (['shirt_plain', 'e9e7df'], ['mundu_gold', 'f0e9d5']), (['shirt_plain', 'b9c9d6'], ['mundu_line', 'f3efe3']), (['shirt_stripe', 'cfd6da'], ['mundu_gold', 'f1ebd9']), (['shirt_plain', 'd9cdb2'], ['mundu_line', 'efe8d6']),
    (['shirt_check_small', 'c9bfae'], ['mundu_line', 'f2eee2']), (['shirt_plain', 'b8c4b0'], ['mundu_gold', 'f0e9d5']), (['shirt_stripe', 'd8c4bf'], ['mundu_line', 'f1ecdc']), (['shirt_plain', '8f9aa3'], ['mundu_gold', 'f2ecdb']), (['shirt_plain', 'c9a9a3'], ['mundu_line', 'f3efe3'])]
def arms(body): return body.part('arm', 'fore', 'hand', 'thumb', 'index', 'middle', 'ring', 'little')
def two_way_weights(p, c, body, sleeves=('sleeve_L', 'sleeve_R'), times=60):
    """The trunk's pieces from the trunk, the sleeves from the arms, evened out over the seams."""
    bt = arms(body)[body.t].mean(1); sl = np.zeros(len(p.x), bool); names = p.names
    for k in sleeves: sl[np.unique(p.t[p.chart == names.index(k)])] = True
    w = np.where(sl[:, None], body_weights(body, p.x, p.t, bt > .25, 0), body_weights(body, p.x, p.t, bt < .75, 0)); used = w.max(0) > 0; w[:, used] = kit.relax(w[:, used], len(p.x), p.t, times); return w

def blouse_part(c, body, density=.9):
    p = make.from_cloth(c, 'blouse', 'C', density, halves=('sleeve_L', 'sleeve_R'), hems=('hem', 'neck')); p.rim = .016
    p.fine = lambda u, v, sm, hm, al, ch: (hem(hm, al, .012, .0006) + seam(sm) + .0006 * noise(u, v, .03, 11), wear(u, v, 4) * (1 - .10 * bump(sm, .0018)))
    p.weights = two_way_weights(p, c, body); return p

def settle(p, least=.003):
    """Single vertices caught beneath the cloth under them come back to their neighbours."""
    for _ in range(8):
        m = kit.relax(p.x, len(p.x), p.t, 1, amount=1.0); far = np.linalg.norm(p.x - m, axis=1); s, b, a = kit.neighbours(len(p.x), p.t); most = np.zeros(len(p.x)); np.maximum.at(most, a, far[b]); bad = (far > least) & (far >= most * .8)
        if not bad.any(): break
        p.x[bad] = m[bad]
    # a patch turned over in itself (no fold, a tangle): smoothed out with its surroundings
    for _ in range(6):
        soft = kit.relax(p.x, len(p.x), p.t, 14); bad = ((kit.normals(p.x, p.t) * kit.normals(soft, p.t)).sum(1) < .1).astype(float)
        if not bad.any(): break
        near = kit.relax(bad, len(bad), p.t, 6) > .02; p.x = np.where(near[:, None], kit.relax(p.x, len(p.x), p.t, 10), p.x)

def follow(p, under, body, reach=(.012, .035), most=1.0):
    """What lies on another garment moves with it, or the lower one comes through as soon as an arm moves."""
    tri, b, dist = kit.nearest(under.x, under.t, p.x); w = (under.weights[under.t[tri]] * b[..., None]).sum(1); arm = w[:, [i for i, n in enumerate(sk.NAMES) if n.startswith(('arm', 'fore', 'hand'))]].sum(1); z = body.j['arm_L'][2]; low = 1 - smooth(z - .09, z - .03, p.x[:, 2]); k = most * kit.relax((1 - smooth(*reach, dist)) * (1 - low * smooth(.0, .12, arm)), len(dist), p.t, 4)[:, None]; p.weights = p.weights * (1 - k) + w * k

def pinned(across, u, n=6, deep=.0042, wide=.10):
    """Relief and shade of n pleats lying on each other like the leaves of a book; across: 0..1 from the edge that lies on top,
    wide: how much room they have there (metres), u: for a little life in their run."""
    q = across * n + .10 * noise(u, across * .3, .40, 31, 1); f = q - np.floor(q); step = wide / n; edge = np.minimum(f, 1 - f) * step
    h = deep * smooth(0, 1, 1 - f) * smooth(0, .0075 / step, f); return h, 1 - .22 * bump(f * step, .0045)

def tucked(p, c, squeeze=.65, under=.075, both=False):
    """Which part of the woven cloth is seen where pleats hide most of it: the near border narrower (it runs into the pleats), the
    far border not at all (it lies beneath). For the picture of the cloth only."""
    U, Hh = c.facts['high']; W0 = p.hem_uv0; lo, up = p.lower, p.upper; top = p.top
    def flat(uv, ch):
        out = uv.copy(); x = uv[..., 0] - W0; t = tight(np.interp(x, U, Hh)); a, b = np.isin(ch, lo), np.isin(ch, up); out[a, :, 1] = uv[a, :, 1] * (1 + squeeze * t[a])
        out[b, :, 1] = top - (top - uv[b, :, 1]) * (1 + squeeze * t[b]) - (0 if both else under * t[b]); return out
    p.flat = flat
tight = lambda h: smooth(.26, .11, h)

def sari_part(c, skirt, body, density=.9, seated=False):
    """The pleats and the draped rest as parts of their own."""
    W0 = float(skirt.cuv[..., 0].max()); skirt.rim = .0; crease = lambda u, v, sm, hm, al, ch: (.0003 * noise(u, v, .03, 4), wear(u, v, 3)); skirt.fine = crease; trunk = arms(body)[body.t].max(1) < .3
    skirt.weights = body_weights(body, skirt.x, skirt.t, trunk, 20) if seated else hang(skirt.x, body_weights(body, skirt.x, skirt.t, trunk, 20), body.sex); skirt.loose = smooth(.8, .05, skirt.x[:, 2]) * .5
    p = make.from_cloth(c, 'drape', 'A', density, hems=('hem', 'end')); settle(p); p.rim = .018; p.cuv = p.cuv + (W0, 0); p.hem_uv0 = W0; w = body_weights(body, p.x, p.t, trunk, 40); w = w if seated else hang(p.x, w, body.sex)
    # the end behind the shoulder hangs on bones of its own
    j = body.j; y, z = p.x[:, 1], p.x[:, 2]; u = np.zeros(len(p.x)); u[p.t.ravel()] = p.cuv[..., 0].ravel() - W0; half = np.zeros(len(p.x)); half[p.t.ravel()] = np.repeat(p.chart, 3); behind = (half > 0) & (u > c.facts['over']) & (y > j['arm_L'][1] + .02); a = smooth(j['pallu1'][2] + .05, j['pallu1'][2] - .06, z) * behind; b = smooth(j['pallu1'][2] - .04, j['pallu2'][2], z); d = smooth(j['pallu2'][2] + .02, j['pallu3'][2] + .06, z); I = sk.INDEX
    m = a > 0; P = np.zeros_like(w); P[:, I['pallu1']] = 1 - b; P[:, I['pallu2']] = b * (1 - d); P[:, I['pallu3']] = b * d; w = w * (1 - a[:, None]) + P * a[:, None]; p.weights = w; p.loose = np.maximum(a * b, smooth(.7, .05, z) * .5)
    p.lower, p.upper, p.top = [1], [2], cut.FULL; tucked(p, c); U, Hh = c.facts['high']
    def fine(u, v, sm, hm, al, ch):
        x = u - W0; H = np.interp(x, U, Hh); q = np.where(ch == 2, 1 - (cut.FULL - v) / H, v / H); k = np.where(ch > 0, smooth(.46, .17, H), 0); h, dark = pinned(np.clip(q, 0, 1), x, 6, .0042, H); away = smooth(.30, .75, x - c.facts['pin'])
        k = k * (1 - .6 * away); return .0004 * noise(u, v, .025, 4) + raised(.005 - hm, .0004, .001) + h * k, wear(u, v, 3) * (1 - (1 - dark) * k)
    if seated:
        for q in (skirt, p): q.loose = q.loose * .3; q.drop(in_seat(q.x, True)[q.t].any(1))
    p.fine = fine; return [skirt, p]

def with_sari(name='fit_sari01', shape=None, blouse={}):
    body = kit.Body('W', shape=shape); sdf = kit.Sdf(body)
    b = draped(name + '_blouse', lambda: cut.top(body, sdf, **dict(dict(half=.207, waist=.180, hip=.18, flare=.180), **blouse), hem_z=.935, slit_z=0, sleeve=.150, cuff=.116, cap=.085, neck=.082, front=.105, behind=.075, reach=.0, yoke=.165, stuff='jersey', moves=[{'arm_L': (cut.OUT, -20), 'arm_R': (cut.OUT, 20)}], crease=.02, rumple=.05))
    form = cut.Round(body); g, uv, zs, ends = cut.sari_skirt(body, form); skirt = make.from_grid('skirt', g, 'A', uv, .9); own = kit.Sdf(body); solid = kit.drum(skirt.x, .045, .94, form.c, gap=.0005, n=180); on = body.dressed([(b.x, b.t), solid], rounds=16); sdf = kit.Sdf(on); sdf.solid(*kit.drum(skirt.x, .045, .915, form.c, gap=.0005, n=180))
    d = draped(name + '_drape', lambda: cut.sari_end(body, sdf, form, zs, ends)); blouse = blouse_part(b, body); parts = sari_part(d, skirt, body); feet = sandals(body, 'plain', (96, 62, 42)); low_ = (blouse.x[:, 2] < 1.02) & (np.abs(blouse.x[:, 0]) < .20); blouse.no_rim = low_ if blouse.no_rim is None else blouse.no_rim | low_; follow(parts[1], blouse, body); pressed(blouse, [parts[1]], own); hidden(blouse, parts, body); hidden(skirt, [parts[1]], body); bare = skin(body, [blouse] + parts + feet, waist=True, skirt=True)
    blouse.clear = (own, .0035); parts[1].clear = (sdf, .003); parts[1].calm = 3
    facts = dict(garment='sari', skirted=True, neck='blouse', ages=['middle', 'old'], sets=[dict(a=a, c=c) for a, c in SARIS]); return body, [parts[1], skirt, blouse, bare, *feet], {'drape': 4400, 'skirt': 2500, 'blouse': 1400, 'skin': 2800}, facts
SARIS = [(['sari_buta', '6b2430'], ['handloom', '5d4322']), (['sari_floral', '2f4d42'], ['crepe', '3c3440']), (['sari_check', '8a7a5c'], ['handloom', '5a2630']), (['sari_plain', '4a5a78'], ['crepe', '93763f']), (['sari_floral', '7d4a5c'], ['crepe', '3c3440']), (['sari_buta', '2e4a3a'], ['handloom', '5d4322']),
    (['sari_check', '4f6672'], ['handloom', '5a2630']), (['sari_plain', '8c5a3c'], ['crepe', '93763f']), (['sari_floral', '8e8468'], ['crepe', '3c3440']), (['sari_silk', '5e2440'], ['satin', '8f7436'])]

def edge_way(piece, names, u, v, near=.12):
    """Distance of texels from edges of a piece, and how far along the edge (metres; 9 where farther than `near`)."""
    q = np.stack([u, v], 1); d, al = np.full(len(q), 9.0), np.zeros(len(q)); at = 0.0
    for n, l in piece.edges:
        if n not in names: continue
        lo, hi = l.min(0) - near, l.max(0) + near; m = np.nonzero(((q > lo) & (q < hi)).all(1))[0]; a, b = l[:-1], l[1:]; e = b - a; L = np.maximum((e ** 2).sum(1), 1e-12); s0 = np.concatenate([[0], np.cumsum(np.sqrt(L))])
        for k in range(0, len(m), 20000):
            i = m[k:k + 20000]; w = q[i, None] - a; f = np.clip((w * e).sum(2) / L, 0, 1); r = np.linalg.norm(w - f[..., None] * e, axis=2); j = r.argmin(1); r = r[np.arange(len(i)), j]; c = r < d[i]; d[i[c]] = r[c]; al[i[c]] = (at + s0[j] + f[np.arange(len(i)), j] * np.sqrt(L[j]))[c]
        at += s0[-1]
    return d, al

def threadwork(d, al, wide, step=.013):
    """An embroidered band: (how much thread lies here, relief). Two chains and a row of small flowers between them."""
    row = np.zeros(len(d))
    for at in (.0035, wide): row = np.maximum(row, bump(d - at, .0013) * (.6 + .4 * np.cos(al * 2 * np.pi / .0036)))
    x = ((al / step + .5) % 1 - .5) * step; y = d - (wide + .0035) / 2; r = np.hypot(x, y); a = np.arctan2(y, x); R = min(wide * .30, step * .42); f = smooth(.0006, -.0006, r - R * (.45 + .55 * np.abs(np.cos(2.5 * a)) ** .6)); x2 = ((al / step) % 1 - .5) * step; f = np.maximum(f, smooth(.0005, -.0005, np.hypot(x2, y) - .0014))
    m = np.maximum(row, f) * (d < wide + .003); return m, .0006 * m

def kurta_part(c, body, density=1.0, thread=(.80, .70, .50), seated=False, panel=True):
    p = make.from_cloth(c, 'kurta', 'A', density, halves=('sleeve_L', 'sleeve_R'), hems=('hem', 'neck', 'slit_L', 'slit_R')); p.rim = .024; even_seams(p); P = {k: q for k, q in enumerate(c.pieces)}; F = c.facts; front = p.names.index('front')
    def fine(u, v, sm, hm, al, ch):
        h = hem(hm, al, .016) + seam(sm) + .0004 * noise(u, v, .03, 11); col = wear(u, v, 4) * (1 - .10 * bump(sm, .0018)); lay = np.zeros(len(u))
        for k, q in P.items():
            m = np.nonzero(ch == k)[0]
            if not len(m): continue
            for names, wide in ((('neck',), .024), (('hem',), .020)):
                if names == ('neck',) and k != front: continue
                if names == ('hem',) and q.name in ('front', 'back'): continue
                d, a = edge_way(q, names, u[m], v[m]); t, r = threadwork(d, a, wide); lay[m] = np.maximum(lay[m], t); h[m] += r
        # a panel below the neck, with a seam down its middle and small buttons
        x, y = u, (F['hps'] - F['front']) - v; on = panel & (ch == front) & (y > -.004) & (y < .135) & (np.abs(x) < .03); d = np.where(on, np.minimum(.022 - np.abs(x), .125 - y), -1); t = np.where(on, np.maximum(bump(d - .001, .0013) * (.6 + .4 * np.cos((x + y) * 2 * np.pi / .0036)), 0), 0); h += np.where(on, raised(d, .0004, .0014) - .0006 * bump(x, .0008), 0)
        r = np.hypot(x, ((y / .022) % 1 - .5) * .022); b = on & (y < .118) & (y > .004); t = np.where(b, np.maximum(t, smooth(.0045, .0038, r)), t); h += np.where(b, .0012 * np.sqrt(np.clip(1 - (r / .0045) ** 2, 0, 1)), 0); lay = np.maximum(lay, t)
        rgb = col[:, None] * (1 - lay[:, None]) + np.array(thread) * lay[:, None]; return h, rgb, 1 - lay
    p.fine = fine; w = two_way_weights(p, c, body)
    if not seated: w = hang(p.x, w, body.sex)
    if seated and seated != 'floor': p.drop(in_seat(p.x, F['hem_z'] < .2)[p.t].any(1))      # what she sits on
    p.weights = w; p.loose = smooth(body.j['pelvis'][2], F['hem_z'], p.x[:, 2]) * (.15 if seated else .6); return p

def gathered(c, body):
    """The ends of a shawl behind the shoulders: gathered into two or three soft folds, narrower, of unlike length, the outer corner lower."""
    j = body.j; U, Hh = c.facts['high']; r = type(c).__new__(type(c)); r.__dict__ = dict(c.__dict__); x = c.x.copy(); H = np.interp(c.uv[:, 0], U, Hh); q = np.clip(np.where(c.piece == 1, 1 - (.90 - c.uv[:, 1]) / H, c.uv[:, 1] / H), 0, 1); z = j['arm_L'][2]
    for sx in (1, -1):
        k = smooth(z + .03, z - .16, x[:, 2]) * (x[:, 1] > j['arm_L'][1] + .03) * (x[:, 0] * sx > 0); on = k > .5
        if not on.any(): continue
        mid = np.median(x[on, 0]); low = x[on, 2].min(); fall = smooth(z, low, x[:, 2]); u = c.uv[:, 0]; w = 2 * np.pi * (2.25 * q + .12 * np.sin(u * 11 + sx)) + (1.1 if sx > 0 else 2.7)
        x[:, 1] += k * (.0075 + .0075 * np.sin(w)) * (1 - .35 * fall); x[:, 0] += k * (-.20 * (1 - .5 * fall) * (x[:, 0] - mid) + .0040 * np.cos(w)); x[:, 2] += k * fall * (-.045 * (q - .35) * sx - .006 * np.sin(w + .8) + (.055 if sx < 0 else 0))
    r.x = x; return r

def shawl_part(c, body, density=.85):
    c = gathered(c, body); p = make.from_cloth(c, 'shawl', 'C', density, hems=('hem', 'end_L', 'end_R')); p.rim = .012; j = body.j; p.lower, p.upper, p.top = [0], [1], .90; tucked(p, c, .5, .0, both=True); U, Hh = c.facts['high']
    def fine(u, v, sm, hm, al, ch):
        H = np.interp(u, U, Hh); q = np.where(ch == 1, 1 - (.90 - v) / H, v / H); h, dark = pinned(np.clip(q, 0, 1), u, 4, .0040, H); k = .55 + .45 * smooth(.20, .11, H); return .0003 * noise(u, v, .02, 4) + raised(.005 - hm, .0004, .001) + h * k * .7, wear(u, v, 3) * (1 - (1 - dark) * k * .45)
    p.fine = fine
    w = body_weights(body, p.x, p.t, arms(body)[body.t].max(1) < .3, 40); y, z = p.x[:, 1], p.x[:, 2]; back = (y > j['arm_L'][1] + .03) & (p.x[:, 0] > 0); a = smooth(j['pallu1'][2] + .05, j['pallu1'][2] - .06, z) * back; b = smooth(j['pallu1'][2] - .04, j['pallu2'][2], z); d = smooth(j['pallu2'][2] + .02, j['pallu3'][2] + .06, z); I = sk.INDEX; P = np.zeros_like(w); P[:, I['pallu1']] = 1 - b; P[:, I['pallu2']] = b * (1 - d); P[:, I['pallu3']] = b * d
    p.weights = w * (1 - a[:, None]) + P * a[:, None]; p.loose = np.maximum(a * b * .7, .12); return p

def leg_cloth(stand, seated, high=.86, low=.088, ease=(.003, .0055), rings=.0028, density=.8):
    """(standing part, seated part) of churidar trousers: the skin of hips and legs, finer, lifted off and wrinkled alike on both bodies."""
    z = stand.v[:, 2]; leg = stand.part('thigh', 'shin', 'pelvis', 'foot') > .5; f = (z[stand.t].mean(1) > low) & (z[stand.t].mean(1) < high) & leg[stand.t].all(1); base = make.body_part(stand, f, 'trousers', density); used = np.unique(stand.t[f]); t, uv, ch = base.t, base.cuv, base.chart
    X = [q.v[used].astype(float) for q in (stand, seated)]; X.append(stand.w[used])
    for x in X[:1]: under = x[:, 2] < low; x[under, 2] = low
    for _ in range(2):      # every triangle in four
        e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1); u, inv = np.unique(e, axis=0, return_inverse=True); inv = inv.reshape(3, -1) + len(X[0]); X = [np.concatenate([x, (x[u[:, 0]] + x[u[:, 1]]) / 2]) for x in X]; a, b, c = t.T; ab, bc, ca = inv; A, B, C = uv[:, 0], uv[:, 1], uv[:, 2]; AB, BC, CA = (A + B) / 2, (B + C) / 2, (C + A) / 2
        t = np.concatenate([np.stack(k, 1) for k in ((a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca))]); uv = np.concatenate([np.stack(k, 1) for k in ((A, AB, CA), (AB, B, BC), (CA, BC, C), (AB, BC, CA))]); ch = np.tile(ch, 4)
    s = X[0]; h = s[:, 2]; side = np.sign(s[:, 0]); ang = np.arctan2(s[:, 0] - side * .10, -(s[:, 1])); out = []
    lift = ease[0] + (ease[1] - ease[0]) * smooth(.16, .42, h); wob = noise(ang * .06 + side, h, .05, 21); g = smooth(.26, .10, h); d = lift + rings * g * (np.sin(h * 2 * np.pi / .0145 + 2.2 * wob + 1.3 * np.sin(ang)) + .5) + .0015 * noise(ang * .08 + side, h, .06, 23) * smooth(.2, .35, h) * smooth(.62, .5, h)
    knee = stand.j['shin_L'][2]; d += .002 * bump(h - knee, .05) * np.sin((h - knee) * 2 * np.pi / .022 + ang * 2)
    for x, body in zip(X[:2], (stand, seated)):
        x = kit.relax(x, len(x), t, 6); q = x + kit.normals(x, t) * d[:, None]; p = make.Part('trousers', q, t, uv, ch, make.halves(t, uv, ch), 'B', density); p.weights = X[2]; p.rim = 0; p.fine = lambda u, v, sm, hm, al, c_: (.0002 * noise(u, v, .02, 4), wear(u, v, 6)); out.append(p)
    return out

CHURIDARS = [(['kurta_flowers', '2f6467'], ['knit', 'ece4d0'], ['dupatta', 'd9cba6']), (['kurta_block', '6b3a55'], ['knit', 'e9e2d2'], ['dupatta_dyed', '6b3a55']), (['kurta_dots', '7c5a3a'], ['knit', '2b2a2d'], ['dupatta', '3a3336']), (['kurta_trellis', '4d6a86'], ['knit', 'f0ebdf'], ['dupatta', 'cfd4cf']), (['handloom', '8a7c56'], ['knit', '4a2f2a'], ['dupatta_dyed', '6a3b32']),
    (['kurta_flowers', '9a5f62'], ['knit', 'efe7d8'], ['dupatta', 'dbc8b4']), (['kurta_block', '55704f'], ['knit', 'e8dfc8'], ['dupatta', 'd8cda6']), (['kurta_dots', '3e4766'], ['knit', 'd9d3c6'], ['dupatta_dyed', '3e4766']), (['kurta_flowers', 'c9b98f'], ['knit', '6d4238'], ['dupatta', '8d5a48']), (['kurta_trellis', '6d5a78'], ['knit', 'e6dfd3'], ['dupatta_dyed', '7d6a88'])]

def with_churidar(name='fit_churidar01'):
    """Two pieces: standing and seated (the woman sits down in her kurta)."""
    body = kit.Body('W'); seated = kit.Body('W', sit=True); thick, thick2 = body.over(.0085), seated.over(.0085); sdf0, sdf1 = kit.Sdf(thick), kit.Sdf(thick2); sdf = kit.Sdf(thick); k = draped(name + '_kurta', lambda: cut.top(thick, sdf)); s = draped(name + '_seated', lambda: cut.sit_down(pickle.loads(pickle.dumps(k)), thick, thick2)); over_ = kit.Sdf(body.dressed([(k.x, k.t)])); d = draped(name + '_shawl', lambda: cut.shawl(body, over_)); s.facts = k.facts
    legs = leg_cloth(body, seated); feet = sandals(body, 'plain', (52, 40, 36)); kp, sp = kurta_part(k, body), shawl_part(d, body); bare = skin(body, [kp, sp, legs[0]] + feet); down = pickle.loads(pickle.dumps(d)); move = np.array(sk.sit_turns('W')['pelvis'][1]) - body.j['pelvis']; down.x = down.x + move
    # seated, the ends behind the shoulders lie between her back and the backrest
    back_ = smooth(.03, .07, down.x[:, 1] - (body.j['arm_L'][1] + move[1])); on_ = kit.Sdf(seated.dressed([(s.x, s.t)])); away, g_ = on_.at(down.x, True); was = down.x.copy(); down.x = down.x - g_ * (back_ * np.maximum(away - (.007 + .010 * (1 - np.exp(-np.maximum(away, 0) / .010))), 0))[:, None]; down.x = on_.push_out(down.x, .0045, 10); down.x = was + kit.relax(down.x - was, len(was), down.t, 25)
    ks, ss = kurta_part(s, seated, seated=True), shawl_part(down, seated); used = np.unique(body.t[bare.faces]); skin2 = make.body_part(seated, bare.faces, 'skin', bare.density); skin2.source_uv, skin2.cuv, skin2.chart, skin2.cut = bare.source_uv, bare.cuv, bare.chart, make.halves(skin2.t, bare.cuv, bare.chart); skin2.fine = bare.fine; sunk(skin2, bare); feet2 = []
    for q in feet: r = pickle.loads(pickle.dumps(q.bare())); r.fine = q.fine; r.x = cut.lbs(q.x, q.weights, 'W'); feet2.append(r)
    follow(sp, kp, body); follow(ss, ks, seated); pressed(kp, [sp], sdf0, gap=.008); pressed(ks, [ss], sdf1, gap=.008); thinner(hidden(legs[0], [kp], body, .05)); hidden(kp, [sp], body, .05); hidden(legs[1], [ks], seated, .08); hidden(ks, [ss], seated, .05)
    for q, w in ((kp, sdf0), (ks, sdf1), (sp, over_), (ss, on_)): q.clear = (w, .003 if w in (sdf0, sdf1) else .0065)
    sp.calm = ss.calm = 3
    facts = dict(garment='churidar', skirted=False, neck='round', ages=['young', 'middle'], sets=[dict(a=a, b=b, c=c) for a, b, c in CHURIDARS]); shares = {'kurta': 4100, 'shawl': 2600, 'trousers': 1500, 'skin': 2300}
    return [(name, body, [kp, sp, legs[0], bare, *feet], shares, facts, False), (name + '_sit', seated, [ks, ss, legs[1], skin2, *feet2], shares, facts, True)]

OUTFITS = {'fit_shirt_mundu01': with_mundu, 'fit_sari01': with_sari, 'fit_churidar01': with_churidar}
def make_all(OUTFITS):
    for name in (arg('only') or ','.join(OUTFITS)).split(','):
        t = time.time(); made = OUTFITS[name](); layout = None
        for name, body, parts, shares, facts, sit, *way in (made if isinstance(made, list) else [(name, *made, False)]):
            print('PARTS', name, [(p.name, len(p.t)) for p in parts], '%.0f s' % (time.time() - t), flush=True)
            if arg('see'):
                C = {'A': (.35, .5, .65), 'B': (.7, .68, .6), 'C': (.5, .2, .25), 'skin': (.33, .16, .09), 'fixed': (.08, .05, .035), 'metal': (.6, .45, .1)}; kit.show(WORK / 'see' / (name + '.jpg'), [(p.x, p.t, C[p.kind]) for p in parts], (0, -.15, .62) if sit else (0, 0, .85), (1.1, 1.3) if sit else (.75, 1.75), turns=(15, 100, 195, 285), res=1000)
            layout = outfit(name, body, parts, shares, facts, sit=sit, layout=layout if sit else None, way=way[0] if way else None)

if __name__ == '__main__': make_all(OUTFITS)
