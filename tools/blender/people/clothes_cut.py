"""The patterns: shirt, mundu, kurta, sari ... each returns a draped kit.Cloth on a body (see clothes_kit.py)."""
import math
import numpy as np
import clothes_kit as kit
from clothes_kit import Piece, Cloth, curve, line, mirror, length, smooth, STUFF

UP = (0, 0, 1); OUT = (0, 1, 0); BOW = (1, 0, 0)

def tube(cx, cy, a, b, R, z0, back=False):
    """Lays (u, v) round an upright elliptical tube: u = 0 in front (or behind), v up from z0."""
    def place(uv):
        f = uv[:, 0] / R + (math.pi if back else 0); return np.stack([cx + a * np.sin(f), cy - b * np.cos(f), z0 + uv[:, 1]], 1)
    return place

def limb(top, end, r, v_top, start=-.03, out=None, lean=0.0):
    """Lays a sleeve or a trouser leg round the line top -> end; v_top of the pattern lies `start` metres along it."""
    top, end = np.array(top), np.array(end); d = (end - top) / np.linalg.norm(end - top); v = -d
    n0 = np.array(out, float); n0 -= n0.dot(d) * d; n0 /= np.linalg.norm(n0); m0 = np.cross(v, n0)
    def place(uv):
        f = uv[:, 0] / r + lean; s = v_top - uv[:, 1] + start
        return top + d * s[:, None] + r * (np.cos(f)[:, None] * n0 + np.sin(f)[:, None] * m0)
    return place

def way_round(f, n=400):
    """A closed line f(angle) by its length: share of the way round (0 in front, towards the left) -> (x, y)."""
    a = np.linspace(0, 2 * np.pi, n); q = f(a); s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); return lambda t: np.stack([np.interp(np.asarray(t) % 1, s / s[-1], q[:, k]) for k in (0, 1)], -1)

STEPS = [{'thigh_L': (BOW, -55), 'shin_L': (BOW, 70)}, {'thigh_R': (BOW, -55), 'shin_R': (BOW, 70)}, {'thigh_L': (BOW, -28), 'shin_L': (BOW, 12), 'thigh_R': (BOW, 16), 'shin_R': (BOW, 22)}]

def trousers(body, sdf, rise=.080, hem=.122, seat=.022, waist=.012, knee=.214, foot=.198, low=.0, s=.013, fine=.0085, stuff='trouser', crease=.045, rumple=.06, steps=STEPS, log=None):
    """Trousers of four pieces, two in front and two behind. rise: how far above the hip joints they are held; seat, waist:
    ease all round; knee, foot: half the leg's girth on the flat; low: how far below the body the fork hangs."""
    j = body.j; v = body.v; mid = (np.abs(v[:, 0]) < (.03 if body.sex == 'W' else .014)) & (body.part('pelvis', 'thigh') > .5) & (v[:, 2] > j['shin_L'][2] + .12); zc = v[mid][:, 2].min() - .014 - low; zw = j['spine1'][2] + rise
    hip = max(girth(body, z)[1] for z in np.arange(zc + .02, zc + .16, .02)) + seat; ring, tight = girth(body, zw, gap=.006); belt = tight + waist; a0, a1 = j['thigh_L'][0], j['foot_L'][0]; vc, vw = zc - hem, zw - hem; vk = j['shin_L'][2] + .01 - hem; vh = vc + .055
    def panel(q, w, ext, slant, up, kn, ft):
        c = -a0; side = curve((ft, 0), ((ft + kn) / 2 + .002, vk * .5), (kn, vk), (c + q - .012, vc - .04), (c + q, vh), (c + slant + w + .5 * max(q - w - slant, 0), (vh + vw) / 2 + .02), (c + slant + w, vw))
        fork = curve((c + slant, vw + up), (c + slant * .4, vc + .13), (c, vc + .075), (c - ext * .35, vc + .018), (c - ext, vc))
        return [('hem', line((-ft, 0), (ft, 0))), ('out', side), ('waist', line((c + slant + w, vw), (c + slant, vw + up))), ('fork', fork), ('in', curve((c - ext, vc), (-kn - (a0 + ext - kn) * .42, vc - .13), (-kn, vk), (-(ft + kn) / 2 - .002, vk * .5), (-ft, 0)))]
    f_ = panel(hip / 4 - .006, belt / 4, .036, 0, 0, knee / 2 - .004, foot / 2 - .004); b_ = panel(hip / 4 + .006, belt / 4, .088, .022, .018, knee / 2 + .006, foot / 2 + .006)
    zs = np.arange(.09, zw + .06, .02); leg = body.part('arm', 'fore', 'hand') < .3; cut_ = [v[leg & (np.abs(v[:, 2] - z) < .025)] for z in zs]; zs = zs[[len(q) > 3 for q in cut_]]; cut_ = [q for q in cut_ if len(q) > 3]; yf = np.array([q[:, 1].min() for q in cut_]) - .022; yb = np.array([q[:, 1].max() for q in cut_]) + .022; start = .105
    def lay(sx, back):
        def place(uv):
            z = start + uv[:, 1] * (zw - start) / vw; ax = a0 + (a1 - a0) * np.clip((j['thigh_L'][2] - z) / (j['thigh_L'][2] - j['foot_L'][2]), 0, 1); x = sx * ax + uv[:, 0] * (-1 if back else 1); wide = np.where(z > zc, np.abs(x) / .20, np.abs(uv[:, 0]) / .13); y0 = np.interp(z, zs, yb if back else yf); y1 = np.interp(z, zs, (yf + yb) / 2)
            return np.stack([x, y0 + (y1 - y0) * .55 * np.clip(wide, 0, 1) ** 2.5, z], 1)
        return place
    # (from outside the front of the left leg has its outer side to the right; behind, the right leg's has)
    pieces = [Piece('front_L', f_, lay(1, False)), Piece('front_R', flip(f_), lay(-1, False)), Piece('back_L', flip(b_), lay(1, True)), Piece('back_R', b_, lay(-1, True))]
    seams = [(('front_L', 'out'), ('back_L', 'out'), True), (('front_R', 'out'), ('back_R', 'out'), True), (('front_L', 'in'), ('back_L', 'in'), True), (('front_R', 'in'), ('back_R', 'in'), True), (('front_L', 'fork'), ('front_R', 'fork'), True), (('back_L', 'fork'), ('back_R', 'fork'), True)]
    c = Cloth(pieces, seams, s, STUFF[stuff]); c.x = sdf.push_out(c.x, .004); at = way_round(ring)
    def pins(c, k=300):
        c.pins.clear()
        for n, a, b in (('front_L', 0, .25), ('back_L', .5, .25), ('back_R', .5, .75), ('front_R', 1, .75)):
            e = c.edge[(n, 'waist')]; u = np.abs(c.uv[e, 0] - c.uv[e, 0][np.argmin(np.abs(np.abs(c.uv[e, 0]) - (a0 if a % 1 == 0 else a0 - .022)))]); u = u / max(u.max(), 1e-9); c.pin(e, np.column_stack([at(a + (b - a) * u), np.full(len(e), zw) + (.012 * (1 - u) if a == .5 else 0)]), k)
    if log: log(c, 'laid')
    c.run(.35, sdf, gravity=0, sew=2e-2, damp=12, vmax=.8, mu=.05); c.run(.45, sdf, gravity=0, sew=1e-3, damp=12, vmax=.8, mu=.05); pins(c, 60); c.run(.5, sdf, sew=1e-5, damp=6, mu=.1, vmax=1); pins(c); c.run(.7, sdf, damp=3, self_r=s * .55, mu=.25)
    if log: log(c, 'sewn')
    c = c.finer(fine); s = fine; pins(c); c.swell(crease, .07, along=(1, .7))
    for k, m in enumerate(steps):
        kit.moved(c, body, [m], back=False, start=steps[k - 1] if k else {}, damp=2, self_r=s * .6, mu=.5); c.crease(.55, .03)
    if steps: kit.moved(c, body, [], start=steps[-1], damp=2, self_r=s * .6, mu=.5)
    c.x = sdf.push_out(c.x, .003, 10); c.swell(rumple, .05, along=(1, .7), seed=8); c.run(1.0, sdf, damp=3, self_r=s * .6, mu=.4); c.run(.4, sdf, damp=10, self_r=s * .6, mu=.4); c.facts = dict(waist=zw, hem_z=hem, fork=zc, vw=vw, vc=vc, vk=vk, a0=a0, w=belt / 4, side=f_[1][1], side_back=b_[1][1])
    if log: log(c, 'hung')
    return c

def flip(edges):
    """The mirrored piece, its edges in the mirrored order under the same names."""
    return [(n, mirror(q)) for n, q in edges[::-1]]

# What a person does in a shirt before standing still: arms out and up, a turn each way, a small bow.
WORN = [{'arm_L': (OUT, -45), 'arm_R': (OUT, 40), 'spine1': (BOW, 30), 'spine2': (BOW, 28), 'chest': (UP, 14)}, {'arm_L': (OUT, 10), 'arm_R': (OUT, 30), 'spine1': (UP, -14), 'chest': (UP, -12), 'spine2': (BOW, -6)},
        {'arm_L': (OUT, 11), 'arm_R': (OUT, -11), 'spine2': (BOW, 6), 'spine1': (UP, 6)}]

WORN_W = [{'arm_L': (OUT, -38), 'arm_R': (OUT, 38), 'spine1': (BOW, 24), 'spine2': (BOW, 20)}, {'arm_L': (OUT, 12), 'arm_R': (OUT, -8), 'spine1': (UP, -10), 'chest': (UP, -8)}]

def neck_ring(body, sdf, open_=.020):
    """The line where a collar is sewn on, from the front edge on their left round the back to the front edge on the right:
    way(share of its length) -> points."""
    j = body.j; nk = j['neck'][2]; v = body.v[(body.part('neck', 'chest', 'spine') > .5) & (np.abs(body.v[:, 0]) < .02)]; at = lambda z, back: (v[np.abs(v[:, 2] - z) < .012][:, 1].max() if back else v[np.abs(v[:, 2] - z) < .012][:, 1].min())
    zf, zb = nk - .036, nk + .012; side = [(.066, -.028, nk + .014), (.050, .014, nk + .016)]; front = [(open_, at(zf, False) - .003, zf), (.048, at(zf + .02, False) + .016, zf + .022)]; half = front + side; pts = half + [(0, at(zb, True) + .003, zb)] + [(-x, y, z) for x, y, z in half[::-1]]
    p = np.array(pts, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        for t in np.linspace(0, 1, 30, endpoint=False): out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    q = sdf.push_out(np.vstack([out, p[-2]]), .004, 8); q[:, 0] = (q[:, 0] - q[::-1, 0]) / 2; q[:, 1:] = (q[:, 1:] + q[::-1, 1:]) / 2; s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); print('NECK ring %.0f mm' % (1000 * s[-1]))
    return lambda f: np.stack([np.interp(f, s / s[-1], q[:, k]) for k in range(3)], 1)

def shirt(body, sdf, half=.268, hem_z=None, rise=.0, slit=.072, sleeve=.140, cuff=.146, cap=.115, s=.012, stuff='shirting', fine=.0085, neck=.080, drop=.054, crease=.055, rumple=.10, last=.006, moves=None, tuck=0, log=None):
    """A buttoned shirt: two fronts, back, two sleeves. half: half the chest's width on the flat (front or back)."""
    j = body.j; top = j['neck'][2] + .008; sh = abs(j['arm_L'][0]); hem_z = hem_z if hem_z is not None else j['thigh_L'][2] - .12
    hps = top - hem_z; tip = (sh + .034, hps - .058); under = hps - .058 - .188; vn = hps - drop; vs = vn - slit
    fl = [('hem', curve((0, -.008), (half * .5, -.006), (half * .85, .008), (half, .03))), ('side', line((half, .03), (half, under))),
          ('arm', curve((half, under), (half - .035, under + .022), (tip[0] - .022, under + .09), tip)), ('shoulder', line(tip, (neck, hps))),
          ('neck', curve((neck, hps), (neck - .008, hps - drop * .45), (neck * .6, vn + .010), (0, vn))), ('open', line((0, vn), (0, vs))), ('front', line((0, vs), (0, -.008)))]
    bk = [('hem', curve((-half, .03), (-half * .85, .008), (-half * .5, -.012), (0, -.018), (half * .5, -.012), (half * .85, .008), (half, .03))), ('side_R', line((half, .03), (half, under))),
          ('arm_R', curve((half, under), (half - .028, under + .025), (tip[0] - .012, under + .1), (tip[0], tip[1] + .004))), ('shoulder_R', line((tip[0], tip[1] + .004), (neck, hps + .004))),
          ('neck', curve((neck, hps + .004), (neck * .8, hps - .012), (0, hps - .02), (-neck * .8, hps - .012), (-neck, hps + .004)))]
    bk += [('shoulder_L', mirror(bk[3][1])), ('arm_L', mirror(bk[2][1])), ('side_L', mirror(bk[1][1]))]
    hole = (length(fl[2][1]) + length(bk[2][1])) / 2; w = half * .74
    # the sleeve's cap: as long as the armhole and 6 mm of ease a side
    for _ in range(20):
        c = curve((w, sleeve), (w * .72, sleeve + cap * .22), (w * .33, sleeve + cap * .82), (0, sleeve + cap)); w += (hole + .006 - length(c)) * .6
    sl = [('hem', line((-cuff, 0), (cuff, 0))), ('side_a', line((cuff, 0), (w, sleeve))), ('cap_a', c), ('cap_b', mirror(c)), ('side_b', line((-w, sleeve), (-cuff, 0)))]
    v = body.v; R = half * 4 / (2 * math.pi); cy = -.027 if body.sex == 'M' else -.035
    pieces = [Piece('front_L', fl, tube(0, cy, R * 1.16, R * .98, R, hem_z)), Piece('front_R', flip(fl), tube(0, cy, R * 1.16, R * .98, R, hem_z)), Piece('back', bk, tube(0, cy, R * 1.16, R * .98, R, hem_z, True))]
    for side, sx in (('L', 1), ('R', -1)):
        pieces.append(Piece('sleeve_' + side, sl, limb(j['arm_' + side], j['fore_' + side], max(w, cuff) / math.pi, sleeve + cap, -.045, (sx, 0, .3))))
    seams = [(('front_L', 'side'), ('back', 'side_L'), True), (('front_L', 'shoulder'), ('back', 'shoulder_L'), True), (('front_R', 'side'), ('back', 'side_R'), True), (('front_R', 'shoulder'), ('back', 'shoulder_R'), True),
             (('front_L', 'arm'), ('sleeve_L', 'cap_b'), True), (('back', 'arm_L'), ('sleeve_L', 'cap_a'), True), (('front_R', 'arm'), ('sleeve_R', 'cap_a'), True), (('back', 'arm_R'), ('sleeve_R', 'cap_b'), True),
             (('front_L', 'front'), ('front_R', 'front'), True), (('sleeve_L', 'side_a'), ('sleeve_L', 'side_b'), True), (('sleeve_R', 'side_a'), ('sleeve_R', 'side_b'), True)]
    c = Cloth(pieces, seams, s, STUFF[stuff]); c.x = sdf.push_out(c.x, .004); c.facts = dict(hem_z=hem_z, vs=vs, vn=vn, neck=neck, hps=hps, half=half, under=under, w=w, sleeve=sleeve, cap=cap)
    if log: log(c, 'laid')
    c.run(.35, sdf, gravity=0, sew=2e-2, damp=12, vmax=.8, mu=.05); c.run(.35, sdf, gravity=0, sew=1e-3, damp=12, vmax=.8, mu=.05)
    if log: log(c, 'sewn')
    c.run(.6, sdf, damp=2.5, self_r=s * .55, mu=.3)
    if fine: facts = c.facts; c = c.finer(fine); c.facts = facts; s = fine
    c.swell(crease, .07)
    moves = moves or WORN
    for k, m in enumerate(moves):
        kit.moved(c, body, [m], back=False, start=moves[k - 1] if k else {}, damp=2, self_r=s * .6, mu=.5); c.crease(.9 - .1 * k, .02)
        if log: log(c, 'move%d' % k, body.posed(m))
    kit.moved(c, body, [], start=moves[-1], damp=2, self_r=s * .6, mu=.5)
    if last: facts = c.facts; c = c.finer(last); c.facts = facts; s = last
    # the neck is held as the collar's stiff band holds it: a ring round the neck, open to the second button
    way = neck_ring(body, sdf); ids = np.concatenate([c.edge[('front_L', 'neck')][::-1], c.edge[('back', 'neck')][::-1][1:], c.edge[('front_R', 'neck')][::-1][1:]]); q = c.uv[ids]; d = np.concatenate([[0], np.cumsum(np.minimum(np.linalg.norm(np.diff(q, axis=0), axis=1), .03))]); target = way(d / d[-1]); mid = np.linalg.norm(c.x[ids] - target, axis=1).max()
    for k in range(12):          # brought there little by little
        c.pins.clear(); c.pin(ids, target, 60 + 30 * k); c.run(.06, sdf, damp=6, self_r=s * .6, mu=.2)
    c.x = sdf.push_out(c.x, .004, 12); sl = np.isin(c.piece, (3, 4)); near = np.exp(-(np.linalg.norm(c.x - np.array(j['arm_L']) * np.sign(c.x[:, :1]) ** np.array([1, 0, 0]) + np.array([0, 0, .05]), axis=1) / .10) ** 2)
    c.swell(rumple, .05, along=(.7, 1), seed=8, where=1 + 1.1 * sl + .8 * near); c.run(1.0, sdf, damp=3, self_r=s * .6, mu=.45); c.run(.4, sdf, damp=10, self_r=s * .6, mu=.45)
    if tuck:        # its tails go down inside the trousers' waist (tuck: how high that is), a little of it falls over it
        ring, _ = girth(body, tuck, gap=.002); at = way_round(ring); ids = np.concatenate([c.edge[(n, 'hem')] for n in ('front_L', 'front_R', 'back')]); a = np.arctan2(c.x[ids, 0], -(c.x[ids, 1] - ring(np.linspace(0, 6.28, 60))[:, 1].mean())); goal = np.column_stack([ring(a), np.full(len(ids), tuck - .012)]); keep = dict(c.pins); start = c.x[ids].copy(); own = kit.Sdf(body)
        for k in range(1, 26): c.pins = dict(keep); c.pin(ids, start + (goal - start) * min(k / 20, 1), 300); c.run(.05, own, damp=3, self_r=s * .6, mu=.2)
        c.crease(.3, .03); c.run(.8, own, damp=3, self_r=s * .6, mu=.4); c.run(.4, own, damp=10, self_r=s * .6, mu=.4)
    if log: log(c, 'hung')
    return c

def girth(body, z, gap=.004, about=None, only=('pelvis', 'spine', 'chest', 'thigh', 'clav')):
    """The line of a tape measure round the trunk at height z: returns f(angle from the front towards the left) -> (x, y) and its length."""
    from mathutils.geometry import convex_hull_2d
    m = (np.abs(body.v[:, 2] - z) < .012) & (body.part(*only) > .5); q = body.v[m][:, :2].astype(float); h = q[convex_hull_2d([tuple(a) for a in q])]; c = (h.min(0) + h.max(0)) / 2
    h = np.vstack([h, h[:1]]); fine = kit.even(h, 400)[:-1]; a = np.arctan2(fine[:, 0] - c[0], -(fine[:, 1] - c[1])); o = np.argsort(a); a = a[o]; fine = fine[o]
    d = (fine - c) / np.linalg.norm(fine - c, axis=1, keepdims=True); fine = fine + d * gap
    def f(t):
        t = np.asarray(t, float); t = (t + np.pi) % (2 * np.pi) - np.pi; k = np.concatenate([a - 2 * np.pi, a, a + 2 * np.pi]); return np.stack([np.interp(t, k, np.tile(fine[:, i], 3)) for i in (0, 1)], -1)
    return f, float(np.linalg.norm(np.diff(np.vstack([fine, fine[:1]]), axis=0), axis=1).sum())

def mundu(body, sdf, waist=None, hem=.110, over=.72, ease=.155, s=.013, fine=.009, stuff='mundu', log=None):
    """A mundu: one straight cloth wound once and nearly a half round the waist, its free end in front on the right, the
    gathers of the knot in front. u = 0 is the free end, v = 0 the hem."""
    j = body.j; waist = waist if waist is not None else j['spine2'][2] - .035; tall = waist - hem
    f, g = girth(body, waist); _, hip = girth(body, j['thigh_L'][2] - .04); round_ = hip + ease; L = round_ + over; a0 = -1.02; tuck = -.62
    # where the top edge lies: flat round the back, gathered in front
    full = 2 * np.pi * (1 + over / round_)
    # the spare cloth of the outer end is bunched where it is tucked in: some soft pleats, falling from there
    bunch = lambda u: np.exp(-((u - .15) / .085) ** 4); fold = lambda u: bunch(u) * .5 * (1 - np.cos((u - .06) / .058 * 2 * np.pi))
    def top(u): k = np.linspace(0, L, 1200); dens = 1 / (1 + 1.9 * bunch(k)); c = np.concatenate([[0], np.cumsum((dens[1:] + dens[:-1]) / 2)]); return np.interp(u, k, a0 + c / c[-1] * full)
    R = round_ / (2 * np.pi); cy = -.02
    def place(uv):
        a = top(uv[:, 0]); r = 1.0 + .035 * (1 - uv[:, 0] / L) * 2; o = .020 * fold(uv[:, 0]) + .004
        return np.stack([(R * 1.10 * r + o) * np.sin(a), cy - (R * 1.0 * r + o) * np.cos(a), hem + uv[:, 1]], 1)
    p = Piece('mundu', [('hem', line((0, 0), (L, 0))), ('inner', line((L, 0), (L, tall))), ('top', line((L, tall), (0, tall))), ('end', line((0, tall), (0, 0)))], place)
    c = Cloth([p], [], s, STUFF[stuff]); c.x = sdf.push_out(c.x, .005)
    def pins(c):
        e = c.edge[('mundu', 'top')]; u = c.uv[e, 0]; xy = f(top(u)); d = xy - xy.mean(0); d /= np.linalg.norm(d, axis=1, keepdims=True); xy = xy + d * (.009 * (1 - u / L) + .002 + .017 * fold(u))[:, None]; c.pin(e, np.column_stack([xy, np.full(len(e), waist)]), 400)
    pins(c); c.run(.5, sdf, damp=6, self_r=s * .6, mu=.1, vmax=1); c.run(1.5, sdf, damp=2, self_r=s * .6, mu=.25)
    if log: log(c, 'hung')
    c = c.finer(fine); pins(c); c.swell(.055, .085, along=(1, .13)); c.run(1.2, sdf, damp=2.5, self_r=fine * .65, mu=.35); c.run(.4, sdf, damp=10, self_r=fine * .65, mu=.4)
    c.facts = dict(tall=tall, L=L, waist=waist, over=over); return c

# ---------------------------------------------------------------- kurta, blouse
def top(body, sdf, half=.214, waist=.192, hip=.236, flare=.272, hem_z=.42, slit_z=.72, sleeve=.225, cuff=.112, cap=.10, neck=.080, front=.095, behind=.045, yoke=.185, reach=.012, s=.012, stuff='kurta', fine=.0085, last=.007, crease=.05, rumple=.085, moves=None, log=None):
    """A top without buttons: front, back, two sleeves; the sides nipped at the waist and open below slit_z. Halves of the
    girth on the flat; front, behind: how deep the neck is; reach: how far beyond the joint the shoulder seam goes."""
    j = body.j; sh = abs(j['arm_L'][0]); m = (np.abs(body.v[:, 1] - j['arm_L'][1]) < .05) & (body.part('head', 'jaw', 'neck', 'eye', 'lid') < .35) & (body.v[:, 2] < j['neck'][2] + .02); up = lambda x: float(body.v[m & (np.abs(body.v[:, 0] - x) < .008), 2].max())
    high = up(neck) + .006; hps = high - hem_z; fall = high - up(sh) - .004; tip = (sh + reach, hps - fall); under = hps - fall - yoke
    zw, zh, zs = j['spine2'][2] + .015 - hem_z, j['pelvis'][2] - .05 - hem_z, slit_z - hem_z; pts = [(flare, 0)] + ([(hip, zh)] if zh > .04 else []) + ([(waist, zw)] if zw > .04 else []) + [(half, under)]; side = curve(*pts)
    k = int(np.argmin(np.abs(side[:, 1] - zs))) if zs > .02 else 0; low, up = side[:k + 1], side[k:]
    def piece(depth, hollow):
        arm = curve((half, under), (half - hollow, under + .022), (tip[0] - hollow * .6, under + yoke * .48), tip); n = curve((neck, hps), (neck * .93, hps - depth * .45), (neck * .62, hps - depth * .86), (0, hps - depth))
        right = ([('slit_R', low)] if k else []) + [('side_R', up), ('arm_R', arm), ('shoulder_R', line(tip, (neck, hps)))]
        return [('hem', curve((-flare, 0), (-flare * .5, -.008), (0, -.011), (flare * .5, -.008), (flare, 0)))] + right + [('neck', np.vstack([n, mirror(n)[1:]]))] + [(a[:-1] + 'L', mirror(q)) for a, q in right[::-1]]
    F, B = piece(front, .030), piece(behind, .024); hole = (length(dict(F)['arm_R']) + length(dict(B)['arm_R'])) / 2; w = half * .74
    for _ in range(20):
        c = curve((w, sleeve), (w * .72, sleeve + cap * .22), (w * .33, sleeve + cap * .82), (0, sleeve + cap)); w += (hole + .004 - length(c)) * .6
    sl = [('hem', line((-cuff, 0), (cuff, 0))), ('side_a', line((cuff, 0), (w, sleeve))), ('cap_a', c), ('cap_b', mirror(c)), ('side_b', line((-w, sleeve), (-cuff, 0)))]
    R = max(half, hip) * 4 / (2 * math.pi) * 1.03; cy = j['spine2'][1] - .012
    # (seen from inside the front's right is the wearer's left: tube() puts u > 0 of the front at +x, their left, and u > 0 of the back at -x)
    pieces = [Piece('front', F, tube(0, cy, R * 1.1, R * .95, R, hem_z)), Piece('back', B, tube(0, cy, R * 1.1, R * .95, R, hem_z, True))]
    for side_, sx in (('L', 1), ('R', -1)): pieces.append(Piece('sleeve_' + side_, sl, limb(j['arm_' + side_], j['fore_' + side_], max(w, cuff) / math.pi, sleeve + cap, -.04, (sx, 0, .3))))
    seams = [(('front', 'side_R'), ('back', 'side_L'), True), (('front', 'side_L'), ('back', 'side_R'), True), (('front', 'shoulder_R'), ('back', 'shoulder_L'), True), (('front', 'shoulder_L'), ('back', 'shoulder_R'), True),
             (('front', 'arm_R'), ('sleeve_L', 'cap_b'), True), (('back', 'arm_L'), ('sleeve_L', 'cap_a'), True), (('front', 'arm_L'), ('sleeve_R', 'cap_a'), True), (('back', 'arm_R'), ('sleeve_R', 'cap_b'), True),
             (('sleeve_L', 'side_a'), ('sleeve_L', 'side_b'), True), (('sleeve_R', 'side_a'), ('sleeve_R', 'side_b'), True)]
    c = Cloth(pieces, seams, s, STUFF[stuff]); c.x = sdf.push_out(c.x, .004)
    c.run(.35, sdf, gravity=0, sew=2e-2, damp=12, vmax=.8, mu=.05); c.run(.45, sdf, gravity=0, sew=1e-3, damp=12, vmax=.8, mu=.05)
    if log: log(c, 'sewn')
    c.run(.6, sdf, damp=2.5, self_r=s * .55, mu=.3); c = c.finer(fine); s = fine; c.swell(crease, .07); moves = WORN_W if moves is None else moves
    for k, m in enumerate(moves):
        kit.moved(c, body, [m], back=False, start=moves[k - 1] if k else {}, damp=2, self_r=s * .6, mu=.5); c.crease(.6 - .1 * k, .03)
        if log: log(c, 'move%d' % k, body.posed(m))
    if moves: kit.moved(c, body, [], start=moves[-1], damp=2, self_r=s * .6, mu=.5)
    c = c.finer(last); s = last; c.x = sdf.push_out(c.x, .003, 12); c.swell(rumple, .05, along=(.7, 1), seed=8); c.run(1.0, sdf, damp=3, self_r=s * .6, mu=.45); c.run(.4, sdf, damp=10, self_r=s * .6, mu=.45)
    c.facts = dict(hem_z=hem_z, hps=hps, neck=neck, front=front, behind=behind, half=half, under=under, w=w, sleeve=sleeve, cap=cap); return c

# ---------------------------------------------------------------- the sari
class Round:
    """The outside of a woman's trunk as a tailor sees it, by angle (0 in front, towards her left) and height: hollows bridged,
    below the hips falling straight and a little outwards as a petticoat does."""
    def __init__(self, body, low=.03, high=1.21, flare=.056, gap=.004, n=144, step=.01):
        from mathutils.geometry import convex_hull_2d
        self.z = np.arange(low, high + 1e-6, step); self.n = n; self.c = np.array([0, body.j['pelvis'][1] * .3]); j = body.j; zh = j['pelvis'][2] - .06; R = np.zeros((len(self.z), n)); th = (np.arange(n) + .5) / n * 2 * np.pi - np.pi
        D = np.stack([np.sin(th), -np.cos(th)], 1); m = body.part('pelvis', 'spine', 'chest', 'thigh', 'clav', 'neck') > .6
        for i, z in enumerate(self.z):
            k = m & (np.abs(body.v[:, 2] - max(z, zh - .06)) < .010)
            if not k.any(): R[i] = R[i - 1]; continue
            q = body.v[k][:, :2].astype(float); h = q[convex_hull_2d([tuple(a) for a in q])] - self.c; e = np.roll(h, -1, 0) - h
            # where the ray leaves the hull
            den = D[:, None, 0] * e[None, :, 1] - D[:, None, 1] * e[None, :, 0]; t = (h[None, :, 0] * e[None, :, 1] - h[None, :, 1] * e[None, :, 0]) / np.where(np.abs(den) < 1e-9, 1e-9, den); s = (h[None, :, 0] * D[:, None, 1] - h[None, :, 1] * D[:, None, 0]) / np.where(np.abs(den) < 1e-9, 1e-9, den)
            ok = (t > 0) & (s >= -1e-6) & (s <= 1 + 1e-6); R[i] = np.where(ok, t, 0).max(1)
        ih = int(np.argmin(np.abs(self.z - zh))); iw = int(np.argmin(np.abs(self.z - (j['spine2'][2] - .01))))
        for i in range(iw - 1, -1, -1): R[i] = np.maximum(R[i], R[i + 1] * (1 if i > ih else .9995))
        for i in range(ih): R[i] = np.maximum(R[ih], R[i]) + (zh - self.z[i]) * flare
        for _ in range(4): R = .5 * R + .25 * (np.roll(R, 1, 1) + np.roll(R, -1, 1)); R[1:-1] = .5 * R[1:-1] + .25 * (R[2:] + R[:-2])
        self.R = R + gap
    def at(self, a, z, out=0.0):
        a = np.asarray(a, float); z = np.broadcast_to(np.asarray(z, float), a.shape); f = ((a + np.pi) % (2 * np.pi)) / (2 * np.pi) * self.n - .5; i0 = np.floor(f).astype(int); fa = f - i0; g = np.clip((z - self.z[0]) / (self.z[1] - self.z[0]), 0, len(self.z) - 1.001); k = g.astype(int); fz = g - k
        q = lambda k, i: self.R[k, i % self.n]; r = (q(k, i0) * (1 - fa) + q(k, i0 + 1) * fa) * (1 - fz) + (q(k + 1, i0) * (1 - fa) + q(k + 1, i0 + 1) * fa) * fz + out
        return np.stack([self.c[0] + r * np.sin(a), self.c[1] - r * np.cos(a), z], -1)
    def drum(self, z0, z1, gap=.0):
        n = self.n; zs = np.arange(z0, z1 + 1e-6, .012); th = np.arange(n) / n * 2 * np.pi - np.pi; v = np.concatenate([self.at(th, z, gap) for z in zs]); m = len(zs); v = np.vstack([v, [*self.c, z0], [*self.c, z1]]); t = []
        for i in range(m - 1):
            for k in range(n): l = (k + 1) % n; t += [(i * n + k, i * n + l, (i + 1) * n + l), (i * n + k, (i + 1) * n + l, (i + 1) * n + k)]
        for k in range(n): l = (k + 1) % n; t += [(m * n, l, k), (m * n + 1, (m - 1) * n + k, (m - 1) * n + l)]
        return v, np.array(t, np.int32)

FULL = 1.15                 # height of a sari from border to border
def sari_skirt(body, form, waist=.945, hem=.040, pleats=7, start=-6.05, first=-.40, net=(.0135, .031), cloth=.072, layer=.0027, seed=4):
    """The first round of the sari from her back round the right hip to the front, and the pleats: laid by the tailor's rule
    (each pleat a fold forward and a shorter one back under it), fanned towards the hem. Returns points[row][col], uv, and the last angle."""
    r = np.random.default_rng(seed); zs = np.concatenate([np.linspace(hem, hem + .03, 4), np.linspace(hem + .03, waist, 46)[1:]]); radius = lambda z: form.at(np.array([0.0]), z)[0]; cols = []; us = []
    # columns: (u, kind, where in the pleat)
    fa = np.linspace(start, first, 110); turn = (first - start) * .165; T = np.array([0, .03, .10, .25, .45, .62, .74, .80, .84, .88, .93, .97])     # share of a pleat's cloth at each column
    rows = []; uv = []; wob = r.normal(size=(pleats + 1, 3)) * (.0022, .002, 1.0)
    for z in zs:
        f = float(np.clip((waist - z) / (waist - hem), 0, 1)); R0 = np.linalg.norm(radius(z)[:2] - form.c); row = []; q = []
        fold = .007 * smooth(.15, 1, f) * (np.sin(fa * 7 + .6) * .6 + np.sin(fa * 11.3 + 2 + f) * .4) * smooth(first, first - .25, fa) ; row.append(form.at(fa, z, .0035 + fold)); q += [((a - start) * .165, z - hem) for a in fa]
        x = 0.0; pts = []; lev = []
        for k in range(pleats):
            n = (net[0] + (net[1] - net[0]) * f ** 1.15) + wob[k, 0] * f; fw = (cloth + n) / 2; bk = (cloth - n) / 2; sh = fw / cloth
            for t in T:
                if t <= sh: d = t * cloth; lv = 2 * (1 - d / fw)
                else: d = fw - (t * cloth - fw); lv = 1.0
                # the fold itself is round, and stands off a little more lower down
                edge = min(t, 1 - t) * cloth; pts.append(x + d); lev.append(lv * (1 + .9 * f) + (.25 * bump_(edge / .004) if t < .5 else 0)); q.append((turn + (k + t) * cloth, z - hem))
            x += n
        pts, lev = np.array(pts), np.array(lev); span = x; belly = .006 * np.sin(np.pi * np.clip(pts / max(span, 1e-6), 0, 1)) * f
        ang = first + pts / R0; row.append(form.at(ang, z, .0035 + layer * lev + belly)); row.append(form.at(np.array([first + span / R0]), z, .0035)); q.append((turn + pleats * cloth, z - hem)); rows.append(np.concatenate(row)); uv.append(q)
    end = [first + (net[0] + (net[1] - net[0]) * ((waist - z) / (waist - hem)) ** 1.15) * pleats / np.linalg.norm(radius(z)[:2] - form.c) for z in zs]
    return np.array(rows), np.array(uv, float), zs, np.array(end)
def bump_(x): return math.exp(-x * x)

def spline(points, m=40):
    p = np.array(points, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        for t in np.linspace(0, 1, m, endpoint=False): out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.vstack([out, p[-2]])

def sari_end(body, sdf, form, zs, ends, waist=.945, hem=.040, u0=0.0, wide=.62, end_z=.58, s=.012, fine=.0085, pleats=5, log=None):
    """The rest of the sari: from the last pleat round her left hip and back, rising under the right arm, across to the left
    shoulder, pleated and pinned there, and down behind. The cloth that the pinned pleats hide is left out: the lower and
    the upper half are pieces of their own, joined where a pleat covers it."""
    j = body.j; nk = j['neck'][2]; sx = abs(j['arm_L'][0]); arm = j['arm_L'][2]
    P = lambda a, z, o=.006: tuple(form.at(np.array([a]), z, o)[0]); yb = form.at(np.array([np.pi]), arm - .06)[0][1]
    # way of the lower and of the upper border, point by point
    lo = [P(.62, hem), P(1.5, hem), P(2.5, hem), P(3.3, hem + .015), P(4.05, hem + .13), P(4.71, .36), P(5.40, .61), P(6.20, .775), P(6.98, .895), (sx * .93, -.092, arm - .040), (sx * .92, -.012, arm + .057), (sx * .90, .058, arm + .012), (sx * .82, yb + .02, arm - .16), (sx * .84, yb + .025, .82), (sx * .86, yb + .04, -.10)]
    hi = [P(.62, waist), P(1.5, waist), P(2.5, waist + .012), P(3.3, waist + .055), P(4.05, 1.04), P(4.71, 1.085), P(5.3, 1.11), P(5.9, 1.135), P(6.35, 1.17), (sx * .46, -.075, nk - .045), (sx * .46, -.012, nk + .0), (sx * .46, .055, nk - .045), (sx * .36, yb + .02, arm - .16), (sx * .16, yb + .025, .82), (-sx * .14, yb + .04, -.10)]
    at = 10; L, H = spline(lo), spline(hi); cum = lambda q: np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); AL, AH = cum(L) * .99, cum(H) * 1.0; w = 40; rise = 2 * w; pin = at * w
    # both borders were woven equally long: what the longer way needs more, the end of the pallu lacks
    tall = waist - hem; gap_ = np.linalg.norm(H - L, axis=1); k_ = np.arange(len(L)); more = smooth(5 * w, 6.5 * w, k_); snug = np.interp(k_, [3 * w, 4 * w, 5 * w], [.96, .96, .83]) * (1 - more) + gap_ * 1.05 * more; snug = snug
    # as much cloth as is seen: what the pleats would hide is left out (six deep layers cannot lie in a hand's breadth);
    # the pinned pleats themselves are relief: folded_lines()
    hs = np.where(np.arange(len(L)) < rise, tall, np.interp(np.arange(len(L)), [rise, 3 * w], [0, 1]) * (snug - tall) + tall); hs[rise:] = np.convolve(np.pad(hs, 30, mode='edge'), np.ones(61) / 61, 'valid')[rise:]; hs[rise] = tall; hgt = lambda i: np.interp(i, np.arange(len(L)), hs); idx = np.arange(len(L)); U = lambda i, q: (1 - q) * AL[i] + q * AH[i]
    mean = (AL + AH) / 2; uh = lambda u: np.interp(u, mean, hgt(idx)); u1 = mean[rise]; low = lambda q, A: float(np.interp(-end_z, -q[pin:, 2], A[pin:])); uend = (low(L, AL) + low(H, AH)) / 2
    grid_q = np.linspace(0, 1, 41); own = smooth(7.5 * w, 4.5 * w, idx); table = np.stack([mean + ((1 - q) * AL + q * AH - mean) * own for q in grid_q])      # beyond the hip both edges are counted alike: that part is cut to its shape
    def lay(uv, half):
        h = uh(uv[:, 0]); d = uv[:, 1] if half != 'upper' else h - (FULL - uv[:, 1]); q = np.clip(d / h, 0, 1); i = np.zeros(len(uv)); kq = np.clip(np.round(q * 40).astype(int), 0, 40)
        for k in np.unique(kq): m = kq == k; i[m] = np.interp(uv[m, 0], table[k], idx)
        k = np.minimum(i.astype(int), len(L) - 2); f = (i - k)[:, None]; a = L[k] * (1 - f) + L[k + 1] * f; b = H[k] * (1 - f) + H[k + 1] * f; D = np.linalg.norm(b - a, axis=1)
        share = q[:, None]; p = a * (1 - share) + b * share
        g = sdf.at(p, True)[1]; g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); p = sdf.push_out(p, .0035, 10); return p, i, D
    edge = lambda half: (lambda uv: lay(uv, half)[0]); us = np.linspace(u1, uend, 90); hh = uh(us) / 2
    pm = [('hem', line((0, 0), (u1, 0))), ('join_l', line((u1, 0), (u1, tall / 2))), ('join_u', line((u1, tall / 2), (u1, tall))), ('top', line((u1, tall), (0, tall))), ('start', line((0, tall), (0, 0)))]
    pl = [('hem', line((u1, 0), (uend, 0))), ('end', line((uend, 0), (uend, hh[-1]))), ('mid', np.stack([us, hh], 1)[::-1]), ('join', line((u1, hh[0]), (u1, 0)))]
    pu = [('mid', np.stack([us, FULL - hh], 1)), ('end', line((uend, FULL - hh[-1]), (uend, FULL))), ('hem', line((uend, FULL), (u1, FULL))), ('join', line((u1, FULL), (u1, FULL - hh[0])))]
    c = Cloth([Piece('main', pm, edge('main')), Piece('lower', pl, edge('lower')), Piece('upper', pu, edge('upper'))], [(('main', 'join_l'), ('lower', 'join'), True), (('main', 'join_u'), ('upper', 'join'), True), (('lower', 'mid'), ('upper', 'mid'), True)], s, STUFF['sari'])
    if log: log(c, 'laid')
    def pins(c):
        c.pins.clear() if hasattr(c.pins, 'clear') else None
        e = c.edge[('main', 'start')]; z = hem + c.uv[e, 1]; a = np.interp(z, zs[::1], ends); c.pin(e, form.at(a, z, .0035), 500)
        e = c.edge[('main', 'top')]; c.pin(e, lay(c.uv[e], 'main')[0], 300)
        for k, half in ((1, 'lower'), (2, 'upper')):
            m = np.nonzero(c.piece == k)[0]; p, i, D = lay(c.uv[m], half); on = np.abs(i - (at + .05) * w) < .7 * w; c.pin(m[on], p[on], 300)
            # the stack stays flat from just before the shoulder, softer away from the pin
            for a, b, k_ in ((at - .95, at - .65, 25), (at + .75, at + 1.05, 20)): on = (i > a * w) & (i <= b * w); c.pin(m[on], p[on], k_)
            if half == 'lower':     # a pin at the left of the waist keeps the front from sliding away
                on = (np.abs(i - 8.0 * w) < .45 * w) & (c.uv[m, 1] < .05); c.pin(m[on], p[on], 120)
            if half == 'upper': on = (i < rise + 1.7 * w) & (c.uv[m, 1] > FULL - .01); c.pin(m[on], p[on], 150); on = (i >= 5.3 * w) & (i < 9 * w) & (c.uv[m, 1] > FULL - .012); c.pin(m[on], p[on], 30)      # drawn tight, it does not slide down
    def shape(c):       # spare width lies in folds along the drape: over the chest and behind, hardly any at the pin
        k = c.piece; at_ = np.where((k == 1)[:, None], lay(c.uv, 'lower')[0], np.where((k == 2)[:, None], lay(c.uv, 'upper')[0], c.x)); i = np.interp(c.uv[:, 0], mean, idx)
        c.tailor(at_, (1, 2), (np.interp(i, [5 * w, 7 * w, 9 * w], [1.0, .985, 1.0]), np.interp(i, [5 * w, 6.5 * w, 8 * w, 9.4 * w, 10.6 * w, 12 * w], [1.05, 1.3, 1.36, 1.08, 1.08, 1.4])), np.where(k == 0, 0, 1 - np.interp(i, idx, own)))
    shape(c); pins(c); c.run(.4, sdf, gravity=2, damp=12, self_r=.0045, mu=.1, vmax=.5); c.run(1.2, sdf, damp=3, self_r=.0045, mu=.25, vmax=1)
    if log: log(c, 'hung')
    c = c.finer(fine); shape(c); pins(c); c.swell(.012, .11, along=(.3, 1)); c.run(2.6, sdf, damp=1.8, self_r=.0045, mu=.35); c.run(.5, sdf, damp=10, self_r=.0045, mu=.4); c.x = sdf.push_out(c.x, .005, 12); c.vel *= 0; c.run(.15, sdf, damp=20, self_r=.0045, mu=.4); c.facts = dict(u1=u1, uend=uend, wide=wide, over=float(mean[int((at - .5) * w)]), pin=float(mean[at * w]), high=(np.linspace(u1, uend, 200), uh(np.linspace(u1, uend, 200))))
    if log: log(c, 'done')
    return c

# ---------------------------------------------------------------- shawl; sitting down
def shawl(body, sdf, wide=None, low=None, back=.44, s=.013, fine=.0075, folds=4, spread=.165, slip=1.0, log=None):
    """A dupatta in a U: over both shoulders, its middle low on the chest, both ends behind. As with the sari's end the cloth
    its folds hide is left out: two halves, each with its own border, joined where a fold covers it."""
    j = body.j; nk = j['neck'][2]; sx = abs(j['arm_L'][0]); arm = j['arm_L'][2]; low = low if low is not None else j['chest'][2] - .100; z_end = arm - back; fy = body.v[(body.part('chest', 'spine') > .6), 1].min(); yb = body.v[(body.part('chest', 'spine') > .6), 1].max()
    half_i = [(sx * .46, yb + .045, z_end), (sx * .46, yb + .03, arm - .20), (sx * .46, .055, nk - .055), (sx * .47, -.010, nk - .006), (sx * .46, -.070, nk - .060), (sx * .33, fy + .035, j['chest'][2] + .02), (sx * .13, fy + .004, low + .030), (0, fy - .006, low)]
    half_o = [(sx * 1.10, yb + .035, z_end), (sx * 1.04, yb + .02, arm - .20), (sx * .93, .060, arm + .000), (sx * .94, -.010, arm + .056), (sx * .93, -.085, arm - .030), (sx * .74, fy + .01, j['chest'][2] - .045), (sx * .42, fy, low - spread * .66), (0, fy - .008, low - spread)]
    both = lambda h: [(x + .022 * slip * (abs(x) < .02), y, z) for x, y, z in h] + [(-x * (1 + .06 * slip), y, z - (.008 if i in (2, 3, 4) else .0) * slip) for i, (x, y, z) in list(enumerate(h))[-2::-1]]; I, O = spline(both(half_i)), spline(both(half_o)); cum = lambda q: np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]); AI, AO = cum(I), cum(O); n = len(I); mid = n // 2
    # measured from the middle, so that both sides are alike; the outer way is longer, its corners hang the higher
    AI = AI - AI[mid]; AO = (AO - AO[mid]); end = (AI[-1] + AO[-1]) / 2; idx = np.arange(n); table = np.stack([(AI + AO) / 2] * 41); hold = 3 * 40
    gap_ = np.linalg.norm(O - I, axis=1); far = np.abs(idx - mid) / mid; wd = np.convolve(np.pad(gap_ * np.interp(far, [0, .35, .55, 1], [1.10, 1.12, 1.15, 1.15]), 20, mode='edge'), np.ones(41) / 41, 'valid'); mean = (AI + AO) / 2; hu = lambda u: np.interp(u, mean, wd)
    def lay(uv, inner):
        h = hu(uv[:, 0]); q = np.clip((uv[:, 1] / h) if inner else (1 - (.90 - uv[:, 1]) / h), 0, 1); i = np.zeros(len(uv)); kq = np.round(q * 40).astype(int)
        for k in np.unique(kq): m = kq == k; i[m] = np.interp(uv[m, 0], table[k], idx)
        k = np.minimum(i.astype(int), n - 2); f = (i - k)[:, None]; a = I[k] * (1 - f) + I[k + 1] * f; b = O[k] * (1 - f) + O[k + 1] * f; D = np.linalg.norm(b - a, axis=1); sh = q[:, None]; p = a * (1 - sh) + b * sh
        g = sdf.at(p, True)[1]; g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); p = sdf.push_out(p, .0045, 10); return p, i
    us = np.linspace(-end, end, 160); hh = hu(us) / 2; a = [('hem', line((-end, 0), (end, 0))), ('end_L', line((end, 0), (end, hh[-1]))), ('mid', np.stack([us, hh], 1)[::-1]), ('end_R', line((-end, hh[0]), (-end, 0)))]; b = [('mid', np.stack([us, .90 - hh], 1)), ('end_L', line((end, .90 - hh[-1]), (end, .90))), ('hem', line((end, .90), (-end, .90))), ('end_R', line((-end, .90), (-end, .90 - hh[0])))]
    c = Cloth([Piece('inner', a, lambda uv: lay(uv, True)[0]), Piece('outer', b, lambda uv: lay(uv, False)[0])], [(('inner', 'mid'), ('outer', 'mid'), True)], s, STUFF['shawl'])
    def pins(c, k_=200):
        c.pins.clear()
        for k in (0, 1): m = np.nonzero(c.piece == k)[0]; p, i = lay(c.uv[m], k == 0); on = (np.abs(i - hold) < 14) | (np.abs(i - (n - 1 - hold)) < 14); c.pin(m[on], p[on], k_)
    if log: log(c, 'laid')
    shape = lambda c: c.tailor(np.where((c.piece == 0)[:, None], lay(c.uv, True)[0], lay(c.uv, False)[0]), (0, 1), (1.0, np.interp(np.abs(c.uv[:, 0]) / end, [0, .30, .48, .60, .75, 1], [1.45, 1.30, 1.08, 1.08, 1.35, 1.35])))
    shape(c); pins(c); c.run(.4, sdf, gravity=2, damp=12, self_r=.0045, mu=.1, vmax=.5, gap=.0035); c.run(1.2, sdf, damp=3, self_r=.0045, mu=.3, vmax=1, gap=.0035); c = c.finer(fine); shape(c); pins(c); c.swell(.012, .10, along=(.3, 1)); c.run(2.0, sdf, damp=2, self_r=.004, mu=.4, gap=.0035); c.run(.4, sdf, damp=10, self_r=.004, mu=.4, gap=.0035)
    if log: log(c, 'hung')
    c.facts = dict(end=end, pin=float(mean[n - 1 - hold]), high=(us, hh * 2)); return c

def lbs(x, w, sex, share=1.0, body=None):
    """Points moved from STAND to SIT by their weights (share: part of the way, the hips staying where they are)."""
    st, si = kit.sk.canon()[sex]['joints'], kit.sk.sit_turns(sex); out = np.zeros_like(x, float)
    for i, n in enumerate(kit.sk.NAMES):
        m = w[:, i] > 0
        if m.any(): q, at = si[n]; R = np.array(q.to_matrix()); out[m] += w[m, i, None] * (np.array(at) + (x[m] - np.array(st[n])) @ R.T)
    return out

def sit_down(c, body, seated, sdf_under=None, seat=.43, front=-.20, floor=None, s=.007, log=None, each=.03, near=None, keep=.35):
    """The wearer of a standing kurta sits down in it: thighs come up, shins stay, the seat comes
    from behind and from below, its edge always as far behind the knees, and takes the skirt with it. Returns the cloth on `seated`."""
    near = near or s * .6; sit = kit.sk.sit_turns(body.sex); from mathutils import Quaternion; turns = {}
    for x in 'LR': q1, q2 = sit['thigh_' + x][0], sit['shin_' + x][0]; turns['thigh_' + x] = q1; turns['shin_' + x] = q1.inverted() @ q2; turns['foot_' + x] = q2.inverted()
    move = np.array(sit['pelvis'][1]) - body.j['pelvis']; a = body.v; b = seated.v - move; full = body.posed(turns); n = int(np.ceil(np.linalg.norm(a - full, axis=1).max() / .016)); c.vel *= 0; knee = np.linalg.norm(a - body.j['shin_L'], axis=1) < .075; rest = seated.v[knee].mean(0)      # (the same knee in every pose)
    def box(top, edge): lo, hi = np.array([-.42, edge, top - .60]), np.array([.42, edge + .80, top]); v = np.array([[(lo, hi)[i][0], (lo, hi)[j][1], (lo, hi)[k][2]] for k in (0, 1) for j in (0, 1) for i in (0, 1)]); return v, np.array([(0, 2, 1), (1, 2, 3), (4, 5, 6), (5, 7, 6), (0, 1, 4), (1, 5, 4), (2, 6, 3), (3, 6, 7), (0, 4, 2), (2, 4, 6), (1, 3, 5), (3, 7, 5)], np.int32)
    for k in range(1, n + 5):
        f = min(k / n, 1); v = body.posed({q: Quaternion().slerp(t, f) for q, t in turns.items()}); g = smooth(n - 6, n + 3, k); v = v * (1 - g) + b * g; sd = kit.Sdf(body, h=.006, blur=1.2, pad=.10, v=v.astype(np.float32), band=.016, inside=.034)
        at = v[knee].mean(0); sd.solid(*box(at[2] + seat - rest[2], at[1] + front - rest[1]), band=.016, inside=.09)
        c.run(each, sd, damp=2.5, self_r=near, mu=.35)
        if log and k in (n // 2, n + 4): log(c, 'sit%d' % k, v)
    c.crease(keep, .03 if keep < .5 else 0); sd = kit.Sdf(seated, blur=1.5); sd.solid(*box(seat, front), inside=.09); c.x = sd.push_out(c.x + move, .003, 8); c.vel *= 0; c.pins = {i: (q + move, k) for i, (q, k) in c.pins.items()}; c.run(.8, sd, damp=3, self_r=near, mu=.4); c.run(.4, sd, damp=10, self_r=near, mu=.4)
    if log: log(c, 'sat', seated.v)
    return c
