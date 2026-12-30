"""The rest of the wardrobe, each outfit standing and seated: trousers, jeans, shirts, T-shirts, shoes (see clothes.py, whose
options it takes). All outfits, the first three too, are made from here:

  blender --background --factory-startup --python tools/blender/people/clothes_wardrobe.py -- --only=fit_shirt_trousers01 [--see] [--again]
"""
import sys, math, pickle
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent))
import clothes as cl, clothes_kit as kit, clothes_cut as cut, clothes_make as make
from clothes import in_seat, noise, bump, raised, stitch, hem, seam, wear, draped, body_weights, hang, arms, hidden, tucked_away, pressed, lifted, follow, two_way_weights, pulls
from clothes_kit import sk, smooth
from clothes_cut import OUT, BOW, UP

copy = lambda c: pickle.loads(pickle.dumps(c))
THREAD = (.62, .42, .20)

# ---------------------------------------------------------------- shoes and socks
def shoes(body, kind='trainer', colour=(46, 34, 28), sole=(214, 210, 200)):
    """Closed shoes: an upper drawn over the foot from the sole's edge to the opening at the ankle, and its sole.
    kind 'trainer': the upper takes the outfit's colour C, white sole, laces; 'leather': dark, a thin sole with a heel."""
    from mathutils.geometry import convex_hull_2d
    tr = kind == 'trainer'; parts = []; on = kit.Sdf(body, h=.005, blur=1.5)
    for s, sx in (('L', 1), ('R', -1)):
        m = body.part('foot_' + s, 'toe_' + s) > .6; f = body.v[m].astype(float); low = f[:, 2].min(); q = f[f[:, 2] < low + .035][:, :2]; h = q[convex_hull_2d([tuple(a) for a in q])]; c = h.mean(0); h = kit.even(np.vstack([h, h[:1]]), 61)[:-1]
        if kit.cross2(h[:1] - c, h[1:2] - c)[0] < 0: h = h[::-1]
        for _ in range(3): h = .5 * h + .25 * (np.roll(h, 1, 0) + np.roll(h, -1, 0))
        o = np.roll(h, -1, 0) - np.roll(h, 1, 0); o = np.stack([o[:, 1], -o[:, 0]], 1); o /= np.linalg.norm(o, axis=1, keepdims=True); toe, heel = h[:, 1].min(), h[:, 1].max(); room = .008 + .010 * smooth(toe + .06, toe, h[:, 1]); h = h + o * room[:, None]; h = np.roll(h, -int(np.argmax(h[:, 1])), 0); o = np.roll(o, 0, 0)
        o = np.roll(h, -1, 0) - np.roll(h, 1, 0); o = np.stack([o[:, 1], -o[:, 0]], 1); o /= np.linalg.norm(o, axis=1, keepdims=True); toe, heel = h[:, 1].min(), h[:, 1].max(); n = len(h); close = lambda a: np.concatenate([a, a[:, :1]], 1)
        lift = lambda y: low - .0125 + (.012 if tr else .008) * smooth(toe + .06, toe, y) ** 1.5; tall = (lambda y: .026 + .006 * smooth(heel - .11, heel, y)) if tr else (lambda y: .016 + .0 * y)
        z0, T = lift(h[:, 1]), tall(h[:, 1]); ring = lambda k, g: np.column_stack([h + o * g, z0 + T * k]); rows = close(np.array([ring(0, -.004), ring(.06, 0), ring(.5, .002 if tr else .001), ring(.88, .001 if tr else .003), ring(1, -.001 if tr else .002), ring(1.02, -.005)])); per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rows[2], axis=0), axis=1))])
        parts.append((make.from_grid('sole_side_' + s, rows, 'fixed', [[(a, z * T.max()) for a in per] for z in (0, .06, .5, .88, 1, 1.05)]), sole, .8 if tr else .55))
        r = rows[0][:-1]; mid = np.array([*c, lift(c[1])]); t = np.array([((i + 1) % n, i, n) for i in range(n)]); x = np.vstack([r, mid])
        if np.cross(x[t[0, 1]] - x[t[0, 0]], x[t[0, 2]] - x[t[0, 0]])[2] > 0: t = t[:, ::-1]
        parts.append((make.Part('sole_under_' + s, x, t, x[:, :2][t], np.zeros(len(t), int), np.zeros(len(t), int), 'fixed', .25), sole, .8))
        # the opening: round the ankle, higher at the heel and in front than at the sides
        a = body.v[(body.part('shin_' + s, 'foot_' + s) > .6) & (np.abs(body.v[:, 2] - low - .085) < .012)]; ac = (a.min(0) + a.max(0))[:2] / 2; rx, ry = (a.max(0) - a.min(0))[:2] / 2 + .008; w = np.linspace(0, 2 * np.pi, n, endpoint=False) * (1 if (h[5] - h[0])[0] > 0 else -1)
        top = np.column_stack([ac[0] + rx * np.sin(w), ac[1] + ry * np.cos(w) - .010 * (1 - np.cos(w)) / 2 * 2, low + (.072 if tr else .064) + .012 * np.cos(w) * (np.cos(w) > 0) + .022 * np.clip(-np.cos(w), 0, 1) ** 2 - .008 * np.sin(w) ** 2]); N = 18; b0 = np.column_stack([h - o * .004, z0 + T * .97]); g = []
        for k in range(N + 1):
            e = k / N; x = b0 * (1 - e) + top * e; x[:, 2] += .030 * np.sin(np.pi * e) * smooth(.0, 1.0, 1 - e * .5); x[:, :2] += o * (.012 * np.sin(np.pi * min(e * 1.4, 1)))[..., None] if e < .7 else 0; g.append(x)
        g = np.array(g); g[1:-1] = on.push_out(g[1:-1].reshape(-1, 3), .006, 12).reshape(N - 1, n, 3)
        for _ in range(60):
            g[1:-1] = .4 * g[1:-1] + .15 * (g[2:] + g[:-2]) + .15 * (np.roll(g, 1, 1) + np.roll(g, -1, 1))[1:-1]; g[1:-1] = on.push_out(g[1:-1].reshape(-1, 3), .0065 if tr else .0045, 2).reshape(N - 1, n, 3)
        half = n // 2; roll = close(g); L = np.cumsum(np.concatenate([np.zeros((N + 1, 1)), np.linalg.norm(np.diff(roll, axis=1), axis=2)], 1), 1); L -= L[:, half:half + 1]; V = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(roll[:, half], axis=0), axis=1))]); Vm = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(roll, axis=0), axis=2).mean(1))]); V = V * .8 + Vm * .2
        up = make.from_grid('shoe_' + s, roll, 'C' if tr else 'fixed', [[(L[i, j], V[i]) for j in range(n + 1)] for i in range(N + 1)], 1.1); up.rim = .010; up.thick = .0045; up.vtop = V[-1]; up.no_rim = up.x[:, 2] < low + .045; vt = V[-1]; near_ = vt - up.cuv[..., 1]; up.hem = near_; up.along = up.cuv[..., 0]
        def fine(u, v, sm, hm, al, ch, vt=vt):
            x, y = np.abs(u), vt - v; one = np.ones(len(u)); col = 1 - .10 * np.clip(noise(u, v, .03, 5), 0, 1) - .18 * smooth(.02, 0, v) * np.clip(noise(u, v, .012, 6) + .3, 0, 1); h = .0002 * noise(u, v, .004, 3) + .0008 * noise(u, v, .03, 8) * smooth(.02, .05, v)
            if tr:
                h = h + raised(x - .018 - .10 * np.clip(y - .015, 0, .05), .0012, .0014) * (y < .075) + raised(.045 - v - .012 * np.cos(u * 14), .0014, .0014) * .8 + stitch(.041 - v - .012 * np.cos(u * 14), u, deep=.0004); lace = (x < .024) & (y > .008) & (y < .072); f = (y / .0105) % 1; k = np.where(lace, np.clip(1 - np.abs(f - .5 - .18 * np.sin(u * 60)) / .24, 0, 1), 0); h = h + .0022 * np.sqrt(k); w_ = smooth(.0, .3, k); eye = np.exp(-((x - .024) / .0022) ** 2 - ((f - .5) * .0105 / .0022) ** 2) * (y > .008) * (y < .072)
                rgb = (col * (1 - .5 * eye) * np.where(lace, .75, 1))[:, None] * (1 - w_[:, None]) + np.array((.80, .79, .76)) * (w_ * (.75 + .25 * k))[:, None]; band = np.abs(np.abs(u) - .075 - .35 * (v - .04)) < .008; return h + .0008 * band, rgb, 1 - w_
            h = h + raised(v - .100, .0012, .0012) * 0 + raised(x - .020, .0010, .0012) * (y < .055) + stitch(x - .0225, v, deep=.0004) * (y < .055) - .0009 * bump(v - .072 - .010 * np.cos(u * 18), .0011) - .0012 * bump(v - .098 + .1 * x, .003) * smooth(.05, .02, x); lace = (x < .017) & (y > .008) & (y < .046); f = (y / .011) % 1; k = np.where(lace, np.clip(1 - np.abs(f - .5) / .22, 0, 1), 0); return h + .0018 * np.sqrt(k), (1.15 - .15 * (1 - col) / .1 * .1 - .25 * bump(v - .072 - .010 * np.cos(u * 18), .001) - .3 * lace * (k < .1)) * one
        up.fine = fine; parts.append((up, None if tr else colour, .75 if tr else .38))
    out = []
    for p, c, r in parts:
        n = kit.normals(p.x, p.t); mid = p.x.mean(0)
        if p.name.startswith(('shoe', 'sole_side')) and (n * (p.x - mid)).sum() < 0: p.t = p.t[:, ::-1]; p.cuv = p.cuv[:, ::-1]; p.hem = p.hem[:, ::-1]; p.along = p.along[:, ::-1]
        if c is not None: p.paint = np.broadcast_to(np.array(c) / 255., p.cuv.shape[:2] + (3,)).copy()
        p.rough = np.full(p.cuv.shape[:2], r); p.weights = body_weights(body, p.x, p.t, body.part('foot', 'toe')[body.t].min(1) > .3, 4)
        if p.fine is None: p.fine = lambda u, v, sm, hm, al, ch: (.0003 * noise(u, v, .004, 3) + .0009 * np.where(ch == 0, bump(v - .012, .0012), 0) * 0, 1 - .22 * np.clip(noise(u, v, .03, 4) + .2, 0, 1) - .15 * bump(v - .004, .004))
        out.append(p)
    return out

def socks(body, top=.19, colour=(40, 42, 48)):
    z = body.v[:, 2]; f = (z[body.t].max(1) < top + body.v[:, 2].min()) & (body.part('foot', 'shin', 'toe') > .5)[body.t].all(1) & (z[body.t].min(1) > .045); p = make.body_part(body, f, 'sock', .8); p.kind = 'fixed'; p.x = p.x + kit.normals(p.x, p.t) * .0018; p.rim = .004; p.thick = .002
    p.paint = np.broadcast_to(np.array(colour) / 255., p.cuv.shape[:2] + (3,)).copy(); p.rough = np.full(p.cuv.shape[:2], .95); p.fine = lambda u, v, sm, hm, al, ch: (.0004 * np.sin(u * 2 * np.pi / .003), np.ones(len(u))); return [p]

def shod_body(body, shod):
    """The body with its shoes on, as the trouser legs feel them."""
    b = body.dressed([(p.x, p.t) for p in shod if 'under' not in p.name], most=.03, reach=.05, rounds=3); b.v = (b.v + kit.normals(b.v, b.t) * (.002 * smooth(.3, .7, body.part('foot', 'toe')))[:, None]).astype(np.float32); return b

# ---------------------------------------------------------------- trousers
def trousers_part(c, body, jeans=False, density=.85, seated=False, belt=False):
    p = make.from_cloth(c, 'trousers', 'B', density, hems=('hem', 'waist')); p.rim = .022; cl.even_seams(p, .012, 8); F = c.facts; I = [q.name for q in c.pieces]; out_ = {I.index(n): s for n, s in (('front_L', 1), ('front_R', -1), ('back_L', -1), ('back_R', 1))}; vw, vc, a0, w = F['vw'], F['vc'], F['a0'], F['w']; edge = w - a0
    line_ = lambda x, y, a, b: (((x - a[0]) * (b[1] - a[1]) - (y - a[1]) * (b[0] - a[0])) / math.hypot(b[0] - a[0], b[1] - a[1]), ((x - a[0]) * (b[0] - a[0]) + (y - a[1]) * (b[1] - a[1])) / math.hypot(b[0] - a[0], b[1] - a[1]) ** 2)
    def fine(u, v, sm, hm, al, ch):
        o = u * np.select([ch == k for k in out_], list(out_.values()), 1); front = (ch == I.index('front_L')) | (ch == I.index('front_R')); top = vw - v; d = o + a0; h = .0005 * noise(u, v, .04, 21); col = wear(u, v, 3); lay = np.zeros(len(u)); lo = v < .06
        h = h + np.where(lo, hem(hm, u, .024 if not jeans else .014, .0009), 0) + seam(sm)
        if jeans:
            two = sum(stitch(sm - k, u + v, deep=.0005) for k in (.0025, .0085)); h += two; lay = np.maximum(lay, sum(bump(sm - k, .0010) for k in (.0025, .0085)) * (.6 + .4 * np.cos((u + v) * 2 * np.pi / .0036))); lay = np.maximum(lay, np.where(lo, bump(hm - .013, .001), 0))
            col = col * (.66 + .30 * np.exp(-((o - .0) / .055) ** 2) * (np.exp(-((v - vc + .10) / .20) ** 2) + .55 * np.exp(-((v - F['vk']) / .10) ** 2)) + .06 * noise(u, v, .02, 5)); col += .10 * bump(sm - .006, .004) * np.clip(noise(u, v, .012, 9), -.4, 1) + .12 * np.where(lo, bump(hm - .003, .004), 0)
        else: h += .0012 * bump(o + .004 * noise(v, v * 0, .4, 3), .0022) * smooth(.0, .03, v) * smooth(.12, .22, top); col *= 1 + .02 * bump(o, .003)
        # the band at the waist and what is sewn to it
        band = .038; h += raised(band - top, .0014, .0016) + stitch(top - band + .003, u, deep=.0004); col = col * (1 - .18 * bump(top - band - .0008, .0012))
        def cloth_edge(q, on, t=.0011, line=.003): return np.where(on, raised(q, t, .0016) + (stitch(q - line, u + v, deep=.0005) if jeans else 0), 0), np.where(on, 1 - .28 * bump(np.minimum(q, 0) + .0007, .0014) * (q < .0009), 1), np.where(on & jeans, bump(q - line, .001), 0)
        fly = (ch == I.index('front_L')) & (top > band) & (v > vc + .085); r = np.where(v < vc + .115, np.hypot(np.maximum(d, 0), v - vc - .115), d); a, b, t = cloth_edge(.034 - r, fly, .0008); h += a; col = col * b; lay = np.maximum(lay, t)
        if jeans:
            q = np.hypot((o - edge) / 1.0, (top - band) / .62) - .100; f2 = front & (top > band) & (q < .02); a, b, t = cloth_edge(q, f2 | (front & (top > band)), .0010); h += a; col *= b; lay = np.maximum(lay, t); r_ = np.minimum(np.hypot(o - edge + .1, top - band - .006), 9); k = front & (r_ < .0035); col = np.where(k, 1.0, col)
            back = ~front; yk = top - band - .036 + .16 * (d - .02); a, b, t = cloth_edge(yk, back, .0009); h += a; col *= b; lay = np.maximum(lay, t)
            x, y = o - .008, top - band - .115; q = np.minimum(np.minimum(.069 - np.abs(x), y + .055), .075 - y - .30 * np.abs(x)); a, b, t = cloth_edge(q, back, .0014); h += a; col *= b; col += np.where(back & (q > 0), .05, 0); lay = np.maximum(lay, t); arc = y + .010 - .018 * np.cos(np.clip(x / .069, -1, 1) * 2 * np.pi) * np.sign(1); lay = np.maximum(lay, np.where(back & (q > .003), bump(arc, .001) + bump(arc - .006, .001), 0)); lay = np.maximum(lay, np.where(back & (q > 0), bump(y + .040, .001), 0))
        else:
            q, s = line_(o, v, (edge - .036, vw - band), (edge + .016, vw - .20)); on = front & (s > -.02) & (s < 1); a, b, _ = cloth_edge(-q, on, .0012); h += a + np.where(on, stitch(-q - .006, v, deep=.0003), 0); col *= b
            for side in (0,): x, y = np.abs(o - .008), np.abs(top - .100); k = ~front & (x < .065) & (y < .012); h += np.where(k, raised(.005 - y, .0009, .001) - .0016 * bump(y, .0008), 0); col *= np.where(k, 1 - .35 * bump(y, .0010) - .12 * bump(y - .0055, .0009), 1)
        # creases that fan out from the fork, those behind the knee
        for k, s in out_.items(): m = ch == k; h[m] += pulls(u[m], v[m], (-s * (a0 + (.036 if front[m].any() else .088)), vc), (s, .55), 11 + k, .0024, far=.17, open_=.9)
        q = (v - F['vk']) / .075; h += np.where(front, .4, 1) * .0018 * np.sin(v * 2 * np.pi / .034 + 3 * noise(u, v * .5, .07, 15) + 14 * u) * np.exp(-q * q); q = (v - .05) / .06; h += .0020 * np.sin(v * 2 * np.pi / .036 + 3 * noise(u, v * .5, .06, 16)) * np.exp(-q * q) * smooth(.02, .035, v)
        rgb = np.clip(col, 0, 1)[:, None] * np.ones(3); lay = np.clip(lay, 0, 1) * (.85 if jeans else 0); rgb = rgb * (1 - lay[:, None]) + np.array(THREAD) * lay[:, None]; return h, rgb, 1 - lay
    p.fine = fine; w = np.zeros((len(p.x), len(sk.NAMES))); trunk = arms(body)[body.t].max(1) < .3; inv, _ = c.welded(); left = np.zeros(len(p.x), bool); left[np.unique(inv[c.t[np.isin(c.chart, [I.index('front_L'), I.index('back_L')])]])] = True
    for s, other in (('L', 'R'), ('R', 'L')): m = body.part('thigh_' + other, 'shin_' + other, 'foot_' + other, 'toe_' + other)[body.t].max(1) < .35; v_ = body_weights(body, p.x, p.t, trunk & m, 0); k = left if s == 'L' else ~left; w[k] = v_[k]
    # below the ankle a trouser leg goes with the shin, not with the foot
    N = sk.NAMES
    for s in 'LR':
        for b in ('foot_', 'toe_'):
            if b + s in sk.INDEX: w[:, sk.INDEX['shin_' + s]] += .75 * w[:, sk.INDEX[b + s]]; w[:, sk.INDEX[b + s]] *= .25
    used = w.max(0) > 0; w[:, used] = kit.relax(w[:, used], len(p.x), p.t, 40); p.weights = w; p.loose = smooth(.5, .05, p.x[:, 2]) * (.05 if seated else .12); p.no_rim = p.x[:, 2] > p.x[:, 2].max() - .10 if not belt else None
    return p

# ---------------------------------------------------------------- T-shirt
def tshirt_part(c, body, density=1.0, badge=True, seated=False, print_=(.80, .78, .72)):
    p = make.from_cloth(c, 'shirt', 'A', density, halves=('sleeve_L', 'sleeve_R'), hems=('hem', 'neck')); p.rim = .020; cl.even_seams(p); F = c.facts; names = p.names; front = names.index('front'); P = {k: q for k, q in enumerate(c.pieces) if q.name in ('front', 'back')}
    def fine(u, v, sm, hm, al, ch):
        neck = np.full(len(u), 9.0); na = np.zeros(len(u))
        for k, q in P.items(): m = np.nonzero(ch == k)[0]; neck[m], na[m] = cl.edge_way(q, ('neck',), u[m], v[m], .05)
        away = neck > .03; h = np.where(away, raised(.019 - hm, .0004, .0015) + stitch(hm - .017, al, deep=.0004) + stitch(hm - .0135, al, deep=.0004), 0) - .0008 * bump(sm, .0016) + .0004 * bump(sm - .003, .003) + .0004 * noise(u, v, .03, 11); col = wear(u, v, 4) * (1 - .08 * bump(sm, .002)); rib = raised(.017 - neck, .0012, .0012) + np.where(neck < .016, .0003 * np.cos(na * 2 * np.pi / .0024), 0) - .0008 * bump(neck - .0175, .0012); h = h + np.where(neck < .03, rib, 0); col = col * np.where(neck < .03, 1 - .16 * bump(neck - .0176, .0012), 1)
        for k in P:
            for sx in (1, -1): m = ch == k; h[m] += pulls(u[m], v[m], (sx * F['half'], F['under']), (-sx, .05), 3 + k, .0026)
        for k in ('sleeve_L', 'sleeve_R'):
            m = ch == names.index(k); h[m] += sum(pulls(u[m], v[m], (sx * F['w'], F['sleeve']), (-sx, -.1), 6 + sx, .0022, far=.11) for sx in (1, -1))
        lay = np.zeros(len(u))
        if badge:       # a print on the chest, cracked by the wash: hills, a sun, water; no words
            x, y = u, v - (F['hps'] - F['front'] - .115); r = np.hypot(x, y); on = ch == front; sun = np.hypot(x - .022, y - .022) < .015; hills = (y < .008 + .013 * np.sin(x * 42 + .5) + .006 * np.sin(x * 95)) & (y > -.012); sea = (np.sin((y + .002 * np.sin(x * 110)) * 2 * np.pi / .009) > .1) & (y <= -.014)
            ring = np.abs(r - .062) < .0022; q = (sun | hills | sea) & (r < .056) | ring; lay = np.where(on & q, np.clip(.88 + 1.1 * np.minimum(noise(u, v, .006, 12) + .25, 0), .1, .9), 0); h = h + .0002 * (lay > .3)
        rgb = col[:, None] * (1 - lay[:, None]) + np.array(print_) * lay[:, None]; return h, rgb, 1 - lay
    p.fine = fine; w = two_way_weights(p, c, body)
    if seated and seated != 'floor': p.drop(in_seat(p.x)[p.t].any(1))
    p.weights = w if seated else hang(p.x, w, body.sex); p.loose = smooth(body.j['spine2'][2], F['hem_z'], p.x[:, 2]) * (.10 if seated else .25); return p

# ---------------------------------------------------------------- dressing somebody
def sat(q, sex, way=None):
    """A stiff piece (a shoe, a collar) where it is when its wearer sits."""
    r = q.bare(); r.__dict__ = {k: v.copy() if isinstance(v, np.ndarray) else v for k, v in r.__dict__.items()}; r.fine = q.fine; go = lambda x, w: cut.lbs(x, w, sex) if way is None else way.bend(cut.lbs(x, w, sex), w); r.x = go(q.x, q.weights); r.clear = None; c = getattr(q, 'cloth', None)
    if c is not None:      # its hems are turned in along the cloth it was cut from: that sits down too
        tri, b, _ = kit.nearest(q.x, q.t, c.x); r.cloth = type(c).__new__(type(c)); r.cloth.__dict__ = dict(c.__dict__); r.cloth.x = go(c.x, (q.weights[q.t[tri]] * b[..., None]).sum(1))
    return r
def skin_sat(bare, body, seated):
    q = make.body_part(seated, bare.faces, 'skin', bare.density); q.source_uv, q.cuv, q.chart, q.cut = bare.source_uv, bare.cuv, bare.chart, make.halves(q.t, bare.cuv, bare.chart); q.fine = bare.fine; q.faces = bare.faces; return cl.sunk(q, bare)

def calm_legs(c, before, body, turn):
    """Below the knee the trousers hang as they did before he sat down: pushed about on the way they lay crumpled on the feet.
    turn: {side: (R, t)} takes a point of the standing shin where it is now. What the cloth has slipped along the leg since then
    is taken back over the whole thigh."""
    F = c.facts; x = before.x; new = {}; slip = np.zeros(len(x)); part = np.zeros(len(x))
    for s, sx in (('L', 1), ('R', -1)):
        a, b = np.array(body.j['shin_' + s]), np.array(body.j['foot_' + s]); k = ((a - x) @ (a - b)) / ((a - b) @ (a - b)); R, t = turn[s]; me = x[:, 0] * sx > 0; to = x @ R.T + t; down = R @ (b - a); down /= np.linalg.norm(down); on = me & (k > .3) & (k < .6)
        low = float(np.median((c.x - to)[on] @ down)); print('SLIP', s, '%.3f' % low, flush=True); slip[me] = np.clip(low, 0, .14); new[s] = to + down * np.clip(low, -.14, 0);      # (what has ridden up stays up)
        part = np.where(me, smooth(.25, .60, k), part)
    v = c.uv[:, 1]; ramp = 1 - smooth(F['vk'] - .12, F['vc'], v); c.x = c.sample(np.column_stack([c.uv[:, 0], v + slip * ramp]), c.piece); to = np.where((x[:, 0] > 0)[:, None], new['L'], new['R']); c.x = c.x + part[:, None] * (to - c.x)

def seat_turn(sex, body):
    T = sk.sit_turns(sex); return {s: (np.array(T['shin_' + s][0].to_matrix()), np.array(T['shin_' + s][1]) - np.array(T['shin_' + s][0].to_matrix()) @ np.array(body.j['shin_' + s])) for s in 'LR'}

def ride(c, body, up=.042):
    """Whoever sits down shows his ankles: the legs of the trousers ride up, all the way from the knee."""
    for s, sx in (('L', 1), ('R', -1)):
        a, b = body.j['shin_' + s], body.j['foot_' + s]; d = (a - b) / np.linalg.norm(a - b); k = np.clip(((a - c.x) @ d) / np.linalg.norm(a - b), 0, 1.15); m = (c.x[:, 0] * sx > 0) & (c.x[:, 2] < a[2]); c.x[m] += (d * up * k[:, None] ** 1.2)[m]

def waist_in(c, sdf, gap=.005):
    """A belt holds the trousers to the belly, also when the thighs come up."""
    k = smooth(.17, .07, c.facts['vw'] - c.uv[:, 1])
    for _ in range(3): far, g = sdf.at(c.x, True); g = g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); c.x = c.x - g * (np.maximum(far - gap, 0) * .85 * k)[:, None]

def over_shoes(p, shod, body, far=.06, high=.19):
    """The hem falls over the shoe, wherever its heel stands out."""
    x = np.concatenate([q.x for q in shod]); o = 0; t = []
    for q in shod: t.append(q.t + o); o += len(q.x)
    t = np.concatenate(t); foot = np.array([body.j['foot_L'], body.j['foot_R']]); mid = foot[(p.x[:, 0] < 0).astype(int)] + (0, -.012, 0); low = p.x[:, 2] < high
    for _ in range(4):
        g = p.x - mid; g[:, 2] = 0; g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); hit = kit.cast(x, t, p.x + g * far, -g, far + .003); deep = np.where(low & (hit < far + .0029), far - hit + .0035, 0); out = np.minimum(deep, .010); up = np.minimum(np.maximum(deep - .010, 0) * .8, .02)
        if out.max() < 3e-4: break
        out = np.maximum(out, kit.relax(out, len(out), p.t, 10)); up = kit.relax(up, len(up), p.t, 30) * 1.6; p.x = p.x + g * out[:, None] + np.array([0, 0, 1.0]) * up[:, None]

def sit_together(low, up, body, seated, sdf):
    """What is worn above and what beneath it sit down as one, each feeling the other."""
    a, b = copy(low), copy(up); pressed(a, [b], sdf, gap=.004); return Pair(kit.apart(cut.sit_down(kit.together([a, b]), body, seated, near=.0036), [low, up]))

def lowered(name, sex, seated, on, low, up, tidy=None):
    """From the seat to the floor, the legs crossed (clothes_floor.py): (way, body, what it feels like, [lower, upper cloth])."""
    import clothes_floor as floor; way = floor.Way(sex); move = np.array(sk.sit_turns(sex)['pelvis'][1]) - np.array(sk.canon()[sex]['joints']['pelvis'][:]); low, up = copy(low), copy(up)
    for c in (low, up): c.pins = {i: (np.array(q) + move, k) for i, (q, k) in c.pins.items()}
    q = draped(name + '_floor', lambda: Pair(kit.apart(floor.go_down(kit.together([copy(low), copy(up)]), on, way, tidy=tidy), [low, up]))).both; down = floor.body_on(seated, way); down.way = way; return way, down, kit.Sdf(floor.body_on(on, way)), q
def laid(name, down, way, tops, low, bare, feet, own, shares, facts):
    from clothes_floor import hold
    tucked_away(low, tops[0]); pressed(low, tops[:1], own, gap=.006); lifted(tops[0], low, own); hidden(low, tops[:1], down, poke=.07); tops[0].weights = hold(tops[0].weights); low.weights = hold(low.weights); low.clear = (own, .002); tops[0].clear = (own, .003)
    return [(name + '_floor_sit', down, [*tops, low, bare, *feet], shares, facts, True, way)]

def in_trousers(name, sex, shape, legs, upper, feet, facts, shares, jeans=False, key=None, bag=None, floor=False, up=.042):
    """An outfit of trousers and something worn over them, standing and seated. legs: how the trousers are cut; upper: a pair of
    functions, one drapes it on (body, sdf), one makes parts of it (cloth, body, sdf, seated); feet: body -> parts."""
    body, seated = kit.Body(sex, shape=shape), kit.Body(sex, sit=True, shape=shape); key = key or name; shod = feet(body); feet2 = [sat(q, sex) for q in shod]; on0, on1 = shod_body(body, shod), shod_body(seated, feet2); own0, own1 = kit.Sdf(on0), kit.Sdf(on1)
    t0 = draped(key + '_legs', lambda: cut.trousers(on0, own0, **legs)); over0 = body.dressed([(t0.x, t0.t)]); s0 = kit.Sdf(over0); u0 = draped(name + '_upper', lambda: upper[0](over0, s0)); s1 = own1
    t1, u1 = draped(name + '_sat', lambda: sit_together(t0, u0, on0, on1, own0)).both
    calm_legs(t1, t0, body, seat_turn(sex, body)); ride(t1, seated, up); tops = upper[1](u0, body, s0, False); tops2 = upper[1](u1, seated, s1, True, tops); low, low2 = trousers_part(t0, body, jeans), trousers_part(t1, seated, jeans, seated=True); first = cl.skin(body, tops + [low] + shod); bare2 = skin_sat(first, body, seated)
    over_shoes(low, shod, body); over_shoes(low2, feet2, seated)
    for b, tt, lo, ow, ov in ((body, tops, low, own0, s0), (seated, tops2, low2, own1, s1)):
        if b is seated: tucked_away(lo, tt[0])
        follow(tt[0], lo, b, (.045, .085), .88); pressed(lo, tt[:1], ow, gap=.006); lifted(tt[0], lo, ow, gap=.007)
        hidden(lo, tt[:1], b, .045, poke=.07); lo.clear = (ow, .002); tt[0].clear = (ov, .003)
    facts = dict(dict(sex=sex, skirted=False), **facts); facts.pop('sex'); more = []
    if floor:
        way, down, own2, (t2, u2) = lowered(name, sex, seated, on1, t1, u1, (t0, body)); feet3 = [sat(q, sex, way) for q in shod]; tops3 = upper[1](u2, down, own2, 'floor', tops); low3 = trousers_part(t2, down, jeans, seated='floor'); over_shoes(low3, feet3, down)
        follow(tops3[0], low3, down, (.045, .085), .88); more = laid(name, down, way, tops3, low3, skin_sat(first, body, down), feet3, own2, shares, facts)
    return [(name, body, [*tops, low, first, *shod, *(bag(body, kit.Sdf(body.dressed([(tops[0].x, tops[0].t)]))) if bag else [])], shares, facts, False), (name + '_sit', seated, [*tops2, low2, bare2, *feet2], shares, facts, True)] + more

def collared(**how):
    """The upper of a buttoned shirt; its collar stands on the shirt of the standing cut."""
    def parts(c, body, sdf, seated, before=None):
        q = cl.shirt_part(c, body, seated=seated, **how)
        if seated: return [q] + [sat(p, body.sex, getattr(body, 'way', None)) for p in before[1:]]
        col, _ = cl.collar(c, body, sdf)
        for p in col: p.weights = body_weights(body, p.x, p.t, body.part('head', 'jaw', 'arm', 'fore', 'hand')[body.t].max(1) < .5, 30)
        return [q] + col
    return parts
SHIRT = {'shirt': 4700, 'band': 220, 'leaf': 320, 'trousers': 3300, 'skin': 2900, 'sock': 260, 'shoe_L': 560, 'shoe_R': 560}
two = lambda a, b, **more: dict(a=a, b=b, **more)

SHIRTS = [two(['shirt_check_small', '9fb6cc'], ['twill', '4a4d52']), two(['shirt_plain', 'dfe3e4'], ['twill', '2f3440'], crew='guard'), two(['shirt_stripe', 'd6cdbd'], ['twill', '5b5146']), two(['shirt_plain', '7f9ab8'], ['twill', '262c3a'], crew='pilot'), two(['shirt_plain', 'b9a58a'], ['twill', '3c3733']), two(['shirt_check_large', '8f7f86'], ['twill', '6a6256']),
    two(['shirt_plain', '6f7d6a'], ['twill', '8b7d66']), two(['shirt_stripe', 'b8c6d4'], ['twill', '3a3f4a']), two(['shirt_print', 'c9b7a4'], ['twill', '40414a']), two(['shirt_plain', 'c4c9b4'], ['twill', '544a40']), two(['shirt_check_small', 'b58f84'], ['twill', '33363d']), two(['shirt_plain', '8d5f58'], ['twill', '74695a'])]
def shirt_trousers(name='fit_shirt_trousers01'):
    return in_trousers(name, 'M', None, {}, (lambda b, s: cut.shirt(b, s), collared()), lambda b: cl.sandals(b, 'plain', (52, 38, 30)), dict(garment='shirt_trousers', neck='collar', ages=['young', 'middle', 'old'], sets=SHIRTS), SHIRT, floor=True)

three = lambda a, b, c: dict(a=a, b=b, c=c); B1, B2, B3, B4 = '3f5878', '2b3a55', '6d8198', '33353a'; W_, K_, G_ = ['knit', 'dedcd4'], ['knit', '35353a'], ['knit', '84888c']
TSHIRTS = [three(['knit', '39465c'], ['denim', B1], W_), three(['knit', 'c8c6be'], ['denim', B2], K_), three(['knit', '4a4a4c'], ['denim', B3], W_), three(['knit_stripe', '8a9aa6'], ['denim', B2], G_), three(['knit', '6e2f33'], ['denim', B4], W_), three(['knit', '52644e'], ['denim', B1], K_), three(['knit', 'a5803e'], ['denim', B2], W_), three(['knit', '8f969c'], ['denim', B4], K_), three(['knit', '2f5a62'], ['denim', B3], G_), three(['knit', 'd8d0bc'], ['denim', B1], W_)]
def tshirt_jeans(name='fit_tshirt_jeans01'):
    upper = lambda b, s: cut.top(b, s, half=.246, waist=.236, hip=.238, flare=.240, hem_z=.815, slit_z=0, sleeve=.120, cuff=.136, cap=.115, neck=.084, front=.092, behind=.020, yoke=.185, reach=.016, stuff='jersey', moves=cut.WORN, rumple=.06)
    return in_trousers(name, 'M', {'slim': 1}, dict(stuff='denim', seat=.0, knee=.184, foot=.166, crease=.035, rumple=.05, hem=.112), (upper, lambda c, b, s, sit, before=None: [tshirt_part(c, b, seated=sit)]), lambda b: shoes(b, 'trainer') + socks(b, .16, (196, 196, 190)), dict(garment='tshirt_jeans', neck='round', ages=['young'], sets=TSHIRTS), dict(SHIRT, shirt=4300, bag=800, bag_strap_L=250, bag_strap_R=250), jeans=True, bag=backpack)


# the broad man in a full-sleeved shirt, its sleeves turned up below the elbow
LONG = [dict(m, **e) for m, e in zip(cut.WORN, ({'fore_L': (BOW, -80), 'fore_R': (BOW, -65)}, {'fore_L': (BOW, -35), 'fore_R': (BOW, -75)}, {'fore_L': (BOW, -14), 'fore_R': (BOW, -14)}))]
CHECKS = [two(['shirt_check_large', '9a8f86'], ['twill', '3a3d44']), two(['shirt_check_small', '7f93a8'], ['twill', '5a5348']), two(['shirt_check_large', '7a4a45'], ['twill', '2f3238']), two(['shirt_check_large', '5f7a86'], ['twill', '6d6455']), two(['shirt_stripe_wide', 'b9b4a6'], ['twill', '35394a']), two(['shirt_plain', '5d6b7c'], ['twill', '7d715d']), two(['shirt_check_small', 'c4b79c'], ['twill', '42403e']), two(['shirt_check_large', '66735a'], ['twill', '4a4238']), two(['shirt_plain', '8c8378'], ['twill', '2d313a']), two(['shirt_check_large', 'a88f6c'], ['twill', '3b3e42'])]
def shirt_rolled(name='fit_shirt_trousers02'):
    return in_trousers(name, 'M', {'broad': 1}, dict(foot=.208, knee=.232), (lambda b, s: cut.shirt(b, s, half=.290, sleeve=.215, cuff=.128, moves=LONG), collared(roll=.044)), lambda b: shoes(b, 'leather') + socks(b), dict(garment='shirt_trousers', neck='collar', ages=['young', 'middle', 'old'], sets=CHECKS), SHIRT, up=.050)

# ---------------------------------------------------------------- wraps and drapes, standing and seated
def below(p, sex): return smooth(.55, .40, p)
def mundu_pair(name='fit_shirt_mundu01', sex='M', shape=None, wrap={}, cutting={}, feet=cl.sandals, facts={}, bare_legs=True, floor=False):
    """Shirt and mundu: they sit down together, or one would come through the other. (floor=True: cross-legged; the mundu tears there, not shown yet)."""
    body, seated = kit.Body(sex, shape=shape), kit.Body(sex, sit=True, shape=shape); own0, own1 = kit.Sdf(body), kit.Sdf(seated); m = draped(name + '_mundu', lambda: cut.mundu(body, own0, **wrap)); w = m.facts['waist']; d = kit.drum(m.x, w - .32, w, (0, body.j['spine1'][1] - .02)); s0 = kit.Sdf(body); s0.solid(*d); body.under.append((*d, 'pelvis')); c = draped(name + '_shirt', lambda: cut.shirt(body, s0, **cutting)); body.under.pop()
    def sit(): q = kit.together([copy(m), copy(c)]); q = cut.sit_down(q, body, seated, near=.0036); return Pair(kit.apart(q, [m, c]))
    m1, c1 = draped(name + '_sat', sit).both; shod = feet(body); parts = collared(); up0 = parts(c, body, s0, False); up1 = parts(c1, seated, own1, True, up0); lo0, lo1 = cl.mundu_part(m, body), cl.mundu_part(m1, seated, seated=True); tucked_away(lo1, up1[0]); follow(up1[0], lo1, seated); pressed(lo1, up1[:1], own1, gap=.005); lifted(up1[0], lo1, own1); hidden(lo0, up0[:1], body); hidden(lo1, up1[:1], seated, poke=.07); bare = cl.skin(body, [up0[0], lo0] + shod, skirt=bare_legs)
    up0[0].clear, up1[0].clear, lo1.clear = (s0, .0035), (own1, .003), (own1, .002); shares = {'shirt': 4700, 'band': 220, 'leaf': 320, 'mundu': 2600, 'skin': 3300}; facts = dict(dict(garment='shirt_mundu', skirted=True, neck='collar', ages=['middle', 'old'], sets=[dict(a=a, b=b) for a, b in cl.MUNDUS]), **facts); bare2 = cl.skin(seated, [up1[0], lo1] + [sat(q, sex) for q in shod]); both = bare.faces | bare2.faces; bare = whole_skin(body, both, np.minimum(bare.deep, bare2.deep)); bare2 = skin_sat(bare, body, seated); more = []
    if bare_legs: short(bare) if bare_legs is True else short(bare, m.facts['hem'] + .03 if 'hem' in m.facts else .47, .9)
    if floor:
        way, down, own2, (m2, c2) = lowered(name, sex, seated, seated, m1, c1); up2 = parts(c2, down, own2, 'floor', up0); lo2 = cl.mundu_part(m2, down, seated='floor'); follow(up2[0], lo2, down); more = laid(name, down, way, up2, lo2, skin_sat(bare, body, down), [sat(q, sex, way) for q in shod], own2, shares, facts)
    return [(name, body, [*up0, lo0, bare, *shod], shares, facts, False), (name + '_sit', seated, [*up1, lo1, bare2, *[sat(q, sex) for q in shod]], shares, facts, True)] + more
class Pair:
    """Two cloths kept in one file."""
    pieces = []
    def __init__(self, both): self.both = both
def bare_leg(q): return q.weights[:, [i for i, n in enumerate(sk.NAMES) if n.startswith(('thigh', 'shin'))]].sum(1)[q.t].min(1)
def short(bare, high=.125, top=.55):
    """A calf thrown back by a step would come through a long wrap: whoever stands or walks in one has skin up to the ankle only
    (the picture keeps the whole shin, for the seated cut)."""
    q = bare.bare(); q.__dict__ = {k: v.copy() if isinstance(v, np.ndarray) else v for k, v in bare.__dict__.items()}; q.fine = bare.fine; z = q.x[q.t][..., 2]; q.drop((z > high).all(1) & (z < top).all(1) & (bare_leg(q) > .5)); bare.drawn = q; return bare
def whole_skin(body, faces, deep=0): p = make.body_part(body, faces, 'skin', 1.5); p.faces = faces; p.fine = cl.skin_relief(p, body.sex); p.sunk = (np.zeros(len(body.v)) + deep)[np.unique(body.t[faces])]; return cl.sunk(p, p)

def sari_pair(name='fit_sari01', facts={}, shape=None, blouse={}):
    body, parts, shares, facts0 = cl.with_sari(name, shape, blouse); seated = kit.Body('W', sit=True, shape=shape); drape, skirt, blouse, bare = parts[:4]; shod = parts[4:]; blouse = parts[2]; b, d = (pickle.loads((kit.WORK / 'draped' / (name + e + '.pkl')).read_bytes()) for e in ('_blouse', '_drape')); form = cut.Round(body); g, uv, zs, ends = cut.sari_skirt(body, form); grid = make.from_grid('skirt', g, 'A', uv, .9)
    def sit():
        k = kit.cloth_of(grid.x, grid.t, np.asarray(uv).reshape(-1, 2), kit.STUFF['sari']); top = np.nonzero(k.uv[:, 1] > k.uv[:, 1].max() - .012)[0]; k.pin(top, k.x[top], 400); q = kit.together([k, copy(d)]); n = len(k.x); e = d.edge[('main', 'start')] + n
        for i in list(q.pins):      # below the hips nothing is held any more
            if q.pins[i][0][2] < body.j['pelvis'][2] + .02: del q.pins[i]
        last = np.nonzero(k.uv[:, 0] > k.uv[:, 0].max() - .012)[0]; tri = [int(last[np.argmin(np.linalg.norm(k.x[last] - q.x[i], axis=1))]) for i in e]; q.ties = [(int(i), t, float(np.linalg.norm(q.x[i] - q.x[t])), 1e-6, 0) for i, t in zip(e, tri)]
        on0, on1 = body.dressed([(b.x, b.t)]), seated.dressed([(b.x + np.array(sk.sit_turns('W')['pelvis'][1]) - body.j['pelvis'], b.t)]); q = cut.sit_down(q, on0, on1, near=.0026, keep=.85); return Pair(kit.apart(q, [k, d]))
    k1, d1 = draped(name + '_sat', sit).both; own1 = kit.Sdf(seated); blouse2 = sat(blouse, 'W'); sk2 = make.from_grid('skirt', g, 'A', uv, .9); sk2.x = k1.x[k1.back]; sk2, dr2 = cl.sari_part(d1, sk2, seated, seated=True); follow(dr2, blouse2, seated); pressed(blouse2, [dr2], own1); was = sk2.x.copy(); pressed(sk2, [dr2], own1, gap=.003); pleat = np.zeros(len(was), bool); pleat[sk2.t[sk2.cuv[..., 0] > sk2.cuv[..., 0].max() - .52]] = True; sk2.x[pleat] = was[pleat]; hidden(sk2, [dr2], seated, poke=.001); shod2 = [sat(q, 'W') for q in shod]; bare2 = cl.skin(seated, [blouse2, dr2, sk2] + shod2, waist=True); both = bare.faces | bare2.faces; bare = whole_skin(body, both, np.minimum(bare.deep, bare2.deep)); bare2 = skin_sat(bare, body, seated); blouse2.clear = (own1, .0035); dr2.calm = 3
    facts = dict(facts0, **facts); return [(name, body, [drape, skirt, blouse, bare, *shod], shares, facts, False), (name + '_sit', seated, [dr2, sk2, blouse2, bare2, *shod2], shares, facts, True)]


# ---------------------------------------------------------------- kurtas and tops
def kurta_pair(name, shape=None, cutting={}, shawl={}, legs={}, feet=lambda b: cl.sandals(b, 'plain', (52, 40, 36)), facts={}, panel=True, thread=(.80, .70, .50), key=None, bag=None):
    """Kurta over narrow trousers, with or without a shawl (None), standing and seated."""
    body, seated = kit.Body('W', shape=shape), kit.Body('W', sit=True, shape=shape); thick, thick2 = body.over(.0085), seated.over(.0085); s0, s1 = kit.Sdf(thick), kit.Sdf(thick2); key = key or name
    k = draped(key + '_kurta', lambda: cut.top(thick, s0, **cutting)); s = draped(key + '_seated', lambda: cut.sit_down(copy(k), thick, thick2)); low = cl.leg_cloth(body, seated, **legs) if legs is not None else None; shod = feet(body); feet2 = [sat(q, 'W') for q in shod]; kp, ks = cl.kurta_part(k, body, thread=thread, panel=panel), cl.kurta_part(s, seated, thread=thread, seated=True, panel=panel); up0, up1 = [kp], [ks]
    if shawl is not None:
        on0, on1 = kit.Sdf(body.dressed([(k.x, k.t)])), kit.Sdf(seated.dressed([(s.x, s.t)])); d = draped(key + '_shawl', lambda: cut.shawl(body, on0, **shawl)); down = copy(d); move = np.array(sk.sit_turns('W')['pelvis'][1]) - body.j['pelvis']; down.x = down.x + move
        # seated, the ends behind the shoulders lie between her back and the backrest
        back_ = smooth(.03, .07, down.x[:, 1] - (body.j['arm_L'][1] + move[1])); away, g_ = on1.at(down.x, True); was = down.x.copy(); down.x = down.x - g_ * (back_ * np.maximum(away - (.007 + .010 * (1 - np.exp(-np.maximum(away, 0) / .010))), 0))[:, None]; down.x = on1.push_out(down.x, .0045, 10); down.x = was + kit.relax(down.x - was, len(was), down.t, 25)
        sp, ss = cl.shawl_part(d, body), cl.shawl_part(down, seated); follow(sp, kp, body); follow(ss, ks, seated); pressed(kp, [sp], s0, gap=.008); pressed(ks, [ss], s1, gap=.008); lifted(sp, kp, on0, gap=.004); lifted(ss, ks, on1, gap=.004); sp.clear, ss.clear = (on0, .0065), (on1, .0065); sp.calm = ss.calm = 3; up0, up1 = up0 + [sp], up1 + [ss]
    lows, lows2 = ([low[0]], [low[1]]) if low else ([], []); bare = cl.skin(body, up0 + lows + shod, skirt=not low); things = bag(body, kit.Sdf(body.dressed([(q.x, q.t) for q in up0]))) if bag else []
    for q in lows: cl.thinner(hidden(q, [kp], body, .05))
    for q in lows2: hidden(q, [ks], seated, .08)
    if not low: more = cl.skin(seated, up1 + feet2); bare = whole_skin(body, bare.faces | more.faces)
    kp.clear, ks.clear = (s0, .003), (s1, .003)
    if shawl is not None: hidden(kp, [sp], body, .095); hidden(ks, [ss], seated, .095)
    facts = dict(dict(garment='kurta' if shawl is None else 'churidar', skirted=True, neck='round', ages=['young', 'middle']), **facts); shares = {'kurta': 4100, 'shawl': 2600, 'trousers': 1500, 'skin': 2300}
    return [(name, body, [*up0, *lows, bare, *shod, *things], shares, facts, False), (name + '_sit', seated, [*up1, *lows2, skin_sat(bare, body, seated), *feet2], shares, facts, True)]
def churidar1(name='fit_churidar01'): return kurta_pair(name, facts=dict(sets=[three(*q) for q in cl.CHURIDARS]))
L_ = lambda c: ['knit', c]
KURTAS = [two(['kurta_block', '35566b'], L_('2a2b33')), two(['handloom', 'b08a4e'], L_('5a2f2c')), two(['kurta_flowers', 'd8cfbd'], L_('3a4a5e')), two(['kurta_trellis', '7a3b44'], L_('e2dac8')), two(['kurta_dots', '2d4a45'], L_('d9cfae')), two(['handloom', '6d7b86'], L_('24262e')), two(['kurta_block', 'c7a77e'], L_('6b4436')), two(['kurta_flowers', '4a3f5c'], L_('cfc6d2')), two(['handloom', '8f4f45'], L_('2f2b2c')), two(['kurta_dots', 'b9b49f'], L_('48544a'))]
def kurta1(name='fit_kurta01'):
    return kurta_pair(name, {'slim': 1}, dict(half=.206, waist=.186, hip=.228, flare=.262, hem_z=.46, slit_z=.70, sleeve=.165, cuff=.112, front=.085), None, facts=dict(sets=KURTAS))
BROAD = [three(['kurta_dots', '5b3a4a'], L_('d7ccb4'), ['dupatta', 'c9b6a0']), three(['kurta_flowers', '4f6b62'], L_('e9e1cf'), ['dupatta_dyed', '3f5650']), three(['kurta_trellis', '8b6b45'], L_('3b2f2a'), ['dupatta', 'e0d3b8']), three(['kurta_block', '3b4766'], L_('c9cdd6'), ['dupatta', 'a8b0c4']), three(['handloom', '7a4b3f'], L_('e6dac2'), ['dupatta_dyed', 'a5763f']), three(['kurta_flowers', 'b7a48c'], L_('4b3a38'), ['dupatta_dyed', '6a4646']), three(['kurta_dots', '3f5f3f'], L_('dcd4ae'), ['dupatta', 'd2c48c']), three(['handloom', '55606e'], L_('eae4d6'), ['dupatta', 'd8d2c6']), three(['kurta_block', '87505a'], L_('efe6d6'), ['dupatta', 'e0c9bd']), three(['kurta_trellis', '5d5f45'], L_('2f2d29'), ['dupatta_dyed', '8b7c4a'])]
def churidar2(name='fit_churidar02'):
    return kurta_pair(name, {'broad': 1}, dict(half=.246, waist=.232, hip=.264, flare=.296, hem_z=.40, sleeve=.300, cuff=.098, front=.080), {}, facts=dict(ages=['middle', 'old'], sets=BROAD), thread=(.86, .82, .72))
SCARVED = [three(['kurta_flowers', '40405a'], L_('26262e'), W_), three(['kurta_dots', '6b5a48'], L_('352c28'), W_), three(['handloom', '4c5f5c'], L_('dcd5c4'), W_), three(['kurta_block', '76505c'], L_('2e2529'), W_), three(['kurta_flowers', '8f8a78'], L_('41454d'), W_), three(['kurta_trellis', '3c5668'], L_('e3dccb'), W_), three(['kurta_dots', '2f3440'], L_('23252b'), W_), three(['handloom', '9b8262'], L_('4a3a30'), W_)]
def salwar(name='fit_salwar_scarf01'):
    return kurta_pair(name, None, dict(half=.226, waist=.214, hip=.254, flare=.292, hem_z=.36, slit_z=.62, sleeve=.330, cuff=.094, front=.060), None, facts=dict(hair=['scarf'], ages=['young', 'middle', 'old'], sets=[dict(a=q['a'], b=q['b']) for q in SCARVED]), thread=(.78, .74, .66))

TOPS = [two(['kurta_flowers', 'd9cdbd'], ['denim', B1]), two(['crepe', '8a4a50'], ['denim', B2]), two(['handloom', '54707a'], ['denim', B4]), two(['shirt_print', 'c8b2ae'], ['denim', B1]), two(['kurta_dots', '39405a'], ['denim', B3]), two(['crepe', 'c9a45e'], ['denim', B2]), two(['shirt_stripe', 'cfd3d2'], ['denim', B2]), two(['kurta_flowers', '5c7360'], ['denim', B1]), two(['crepe', '3a3a40'], ['denim', B3]), two(['handloom', 'c4b7a0'], ['denim', B4])]
def top_jeans(name='fit_top_jeans01'):
    def upper(b, s): return cut.top(b, s, half=.210, waist=.200, hip=.224, flare=.236, hem_z=.665, slit_z=.715, sleeve=.165, cuff=.112, front=.080, behind=.030)
    def parts(c, b, s, sit, before=None): q = cl.kurta_part(c, b, thread=(.84, .80, .72), seated=sit); return [q]
    return in_trousers(name, 'W', {'slim': 1}, dict(stuff='denim', seat=.0, knee=.168, foot=.146, crease=.035, rumple=.05, hem=.110), (upper, parts), lambda b: cl.sandals(b, 'bands', (62, 44, 34)), dict(garment='top_jeans', neck='round', ages=['young'], sets=TOPS), dict(SHIRT, kurta=4000, trousers=3000), jeans=True)


# ---------------------------------------------------------------- a bag on the back
def backpack(body, on, colour=(44, 50, 62), size=(.285, .40, .125)):
    """Worn on both shoulders; `on`: whatever is worn beneath it."""
    j = body.j; k = j['neck'][2] / 1.469; w, h, d = (q * k for q in size); zt = j['neck'][2] - .055; zm = zt - h / 2; y = np.linspace(.40, 0, 200); behind = lambda x, z: y[np.nonzero(on.at(np.column_stack([np.full(200, x), y, np.full(200, z)])) < .003)[0][0]]
    back = max(behind(0, z) for z in np.linspace(zm - h * .35, zm + h * .4, 7)); b = cl.pouch('bag', (0, back + .002, zm), (0, 1, 0), (w, h, d), colour, flap=.34); W = np.zeros((len(b.x), len(sk.NAMES))); W[:, sk.INDEX['chest']] = .8; W[:, sk.INDEX['spine2']] = .2; b.weights = W; out = [b]; sx = abs(j['arm_L'][0]); f = lambda x, z: float(cl.on_front(on, x, z))
    for s in (1, -1):
        x = s * sx * .62; low = zm - h * .36; way = [(s * w * .28, back + .02, zt - .02), (x * .94, .045, j['neck'][2] - .012), (x, -.02, j['neck'][2] + .005), (x * 1.02, f(x, j['chest'][2] + .04) - .008, j['chest'][2] + .04), (x * 1.18, f(x * 1.18, j['chest'][2] - .08) - .006, j['chest'][2] - .08), (s * (sx * .98), -.03, j['spine2'][2] + .06), (s * w * .38, back + .035, low)]
        r = cl.strap('bag_strap_' + 'LR'[s < 0], way, .042, on, tuple(int(v * .8) for v in colour), gap=.004); r.weights = body_weights(body, r.x, r.t, arms(body)[body.t].max(1) < .3, 6); r.far = .7; out.append(r)
    return out

# ---------------------------------------------------------------- the shirt tucked in, a belt
def belt(body, z, colour=(44, 30, 24), wide=.034):
    ring, _ = cut.girth(body, z + .02, gap=.0125); at = cut.way_round(ring); n = 72; P = at(np.linspace(0, 1, n)); per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]); mid = P[:-1].mean(0); o = P - mid; o /= np.linalg.norm(o, axis=1, keepdims=True); hs = (0, .004, wide / 2, wide - .004, wide)
    low = cut.way_round(cut.girth(body, z, gap=.0135)[0])(np.linspace(0, 1, n)); wider = np.clip(((low - P) * o).sum(1), 0, .02)[:, None]      # (it lies on the hip as the hip widens)
    rows = [np.column_stack([P + o * (wider * (1 - h / wide) + (0 if k not in (0, 4) else -.0015)), np.full(n, z + h)]) for k, h in enumerate(hs)]; b = make.from_grid('belt', rows, 'fixed', [[(a, h) for a in per] for h in hs], .8); b.hem = np.minimum(b.cuv[..., 1], wide - b.cuv[..., 1]); b.along = b.cuv[..., 0]; b.fine = cl.leather(colour); cl.dyed(b, colour, .45); b.rim = .006; b.thick = .003
    # the buckle: a frame of bent wire
    a = np.linspace(0, 2 * np.pi, 21); e = 5; sq = lambda t: np.sign(t) * np.abs(t) ** (2 / e); f0 = at(0.0); rows = []
    for g, y in ((.72, .001), (.72, .0035), (.86, .0052), (1, .0035), (1, .001)): rows.append(np.column_stack([f0[0] + .023 * g * sq(np.cos(a)) * (1 if g > .9 else .92), np.full(21, f0[1] - .003 - y), z + wide / 2 + .021 * g * sq(np.sin(a))]))
    k = make.from_grid('buckle', rows, 'metal', [[(q, i * .004) for q in a * .02] for i in range(5)], 1.2)
    if kit.normals(k.x, k.t)[42:63, 1].mean() > 0: k.t = k.t[:, ::-1]; k.cuv = k.cuv[:, ::-1]
    cl.dyed(k, (176, 170, 158), .3); k.fine = lambda u, v, sm, hm, al, ch: (np.zeros(len(u)), np.ones(len(u))); out = [b, k]
    for p in out:
        if p is b and (kit.normals(p.x, p.t)[:, :2] * (p.x[:, :2] - mid)).sum() < 0: p.t = p.t[:, ::-1]; p.cuv = p.cuv[:, ::-1]; p.hem = p.hem[:, ::-1]; p.along = p.along[:, ::-1]
        p.weights = body_weights(body, p.x, p.t, arms(body)[body.t].max(1) < .3, 8)
    return out

def on_belt(q, on, sd, from_hem, deep=.034):
    """The shirt q falls on the upper edge of the belt and goes in there; what would be behind the belt is left out."""
    r = on[0].x; c = r.mean(0); turn = lambda x: np.arctan2(x[:, 0] - c[0], x[:, 1] - c[1]); a = turn(r); bins = np.linspace(-np.pi, np.pi, 37); k = np.clip(np.digitize(a, bins) - 1, 0, 35); top = np.array([r[k == i, 2].max() if (k == i).any() else np.nan for i in range(36)]); mid = (bins[1:] + bins[:-1]) / 2; ok = ~np.isnan(top); z = np.interp(turn(q.x), mid[ok], top[ok], period=2 * np.pi)
    near = from_hem < 8.9; k = (smooth(.105, .060, from_hem) * near)[:, None]; q.x = q.x * (1 - k) + kit.relax(q.x, len(q.x), q.t, 90) * k; z = np.interp(turn(q.x), mid[ok], top[ok], period=2 * np.pi)      # (tucked in, it lay folded over itself: spread evenly)
    drop = smooth(.054, .042, from_hem) * near; free = near * (1 - drop); up = .007 * np.log1p(np.exp(np.clip((q.x[:, 2] - z) / .007, -30, 30))) + z - q.x[:, 2]
    q.x[:, 2] += up * free + (z - .003 - q.x[:, 2]) * drop; far, g = sd.at(q.x, True); g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); q.x = q.x + g * ((.0112 - far) * drop + np.maximum(.0135 - far, 0) * free * smooth(z + .03, z + .012, q.x[:, 2]))[:, None]
    e = near & (from_hem < .042) & (from_hem >= deep - .006); q.keep = np.array(q.keep, float); got = np.zeros((0, 3))
    for i in np.nonzero(e)[0]:
        if not len(got) or np.linalg.norm(got - q.x[i], axis=1).min() > .02: got = np.concatenate([got, q.x[i:i + 1]]); q.keep[i] = 1e7
    q.drop((from_hem < deep)[q.t].any(1))

def tucked_in(name, sex, shape, legs, cutting, feet, facts, shares, bag=None, pocket=True, belted=True):
    """Shirt inside the trousers, a belt over them; standing and seated."""
    body, seated = kit.Body(sex, shape=shape), kit.Body(sex, sit=True, shape=shape); shod = feet(body); feet2 = [sat(q, sex) for q in shod]; on0, on1 = shod_body(body, shod), shod_body(seated, feet2); own0, own1 = kit.Sdf(on0), kit.Sdf(on1); zw = body.j['spine1'][2] + legs.get('rise', .080)
    t0 = draped(name + '_legs', lambda: cut.trousers(on0, own0, **legs)); t1 = draped(name + '_legs_sat', lambda: cut.sit_down(copy(t0), on0, on1)); calm_legs(t1, t0, body, seat_turn(sex, body)); ride(t1, seated, .050); plain, plain2 = kit.Sdf(body), kit.Sdf(seated); waist_in(t1, plain2); u0 = draped(name + '_upper', lambda: cut.shirt(body, plain, tuck=zw, hem_z=zw - .038, **cutting)); parts = collared(pocket=pocket)
    move = np.array(sk.sit_turns(sex)['pelvis'][1]) - body.j['pelvis']; u1 = copy(u0); u1.x = plain2.push_out(u0.x + move, .003, 8); tops, tops2 = parts(u0, body, plain, False), None; tops2 = parts(u1, seated, plain2, True, tops); low, low2 = trousers_part(t0, body, belt=True), trousers_part(t1, seated, seated=True, belt=True)
    over_shoes(low, shod, body); over_shoes(low2, feet2, seated)
    band = belt(body, zw - .036) if belted else []; band2 = [sat(q, sex) for q in band]
    for b, tt, lo, sd, off, on in ((body, tops, low, plain, 0, band[:1]), (seated, tops2, low2, plain2, move[2], band2[:1])):
        q = tt[0]; q.name = 'tucked'; from_hem = np.full(len(q.x), 9.0); np.minimum.at(from_hem, q.t, q.hem); from_hem = np.where(q.x[:, 2] < zw + off + .09, from_hem, 9.0)
        # its hem is behind the belt; what falls over from there hangs before it
        for _ in range(3):
            far, g = sd.at(q.x, True); g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6); go = -np.maximum(far - .003, 0) * smooth(.022, .010, from_hem); out = np.maximum(.0185 - far, 0) * smooth(zw + off + .010, zw + off - .002, q.x[:, 2]) * smooth(.024, .034, from_hem); go = kit.relax(go + out, len(go), q.t, 3); q.x = q.x + g * go[:, None]
        # it ends at the belt's upper edge: what crossed it was a ragged fringe before the belt
        if on: on_belt(q, on, sd, from_hem)
        q.weights = body_weights(b, q.x, q.t, None, 0) * 0 + q.weights; q.no_rim = (q.no_rim if q.no_rim is not None else False) | (q.x[:, 2] < zw + off + .02); q.clear = (sd, .0025); lo.clear = (sd, .004)
    first = cl.skin(body, [tops[0], low] + shod); facts = dict(dict(skirted=False, neck='collar'), **facts); shares = {('tucked' if k == 'shirt' else k): v for k, v in shares.items()}; things = bag(body, kit.Sdf(body.dressed([(tops[0].x, tops[0].t)]))) if bag else []
    return [(name, body, [*tops, low, first, *shod, *band, *things], shares, facts, False), (name + '_sit', seated, [*tops2, low2, skin_sat(first, body, seated), *feet2, *band2], shares, facts, True)]

OFFICE = [two(['shirt_plain', '8fb0cf'], ['twill', '232a3c'], crew='pilot'), two(['shirt_plain', 'eeeeea'], ['twill', '2b2c31'], crew='guard'), two(['shirt_plain', 'd3dbe2'], ['twill', '2b303b']), two(['shirt_stripe', 'b9c7d6'], ['twill', '3d3a38']), two(['shirt_plain', 'e6e2d6'], ['twill', '4b4238']), two(['shirt_check_small', 'c2b8a8'], ['twill', '2c2f36']), two(['shirt_plain', 'a9b7a6'], ['twill', '35383a']), two(['shirt_stripe', 'd9cfc9'], ['twill', '303648']), two(['shirt_plain', 'b98f8a'], ['twill', '3a3c42']), two(['shirt_check_small', '8fa4b8'], ['twill', '5a5247'])]
def office(name='fit_shirt_office01'):
    return tucked_in(name, 'M', None, dict(hem=.118), dict(half=.258), lambda b: shoes(b, 'leather') + socks(b), dict(garment='shirt_trousers', ages=['young', 'middle', 'old'], sets=OFFICE, **{'as': ['man_office', 'man_trousers', 'man_phone']}), SHIRT)
SCHOOL = [two(['uniform_check', 'b9c6d8'], ['twill', '2c3650']), two(['shirt_plain', 'e6e6e2'], ['twill', '33405c']), two(['shirt_plain', 'dfe5ea'], ['twill', '4a4e54']), two(['uniform_check', 'cdbfae'], ['twill', '5b3530']), two(['shirt_plain', 'ece3cc'], ['twill', '6a4a32']), two(['uniform_check', 'aebfae'], ['twill', '2e4438']), two(['shirt_plain', 'c4d3e2'], ['twill', '2a2f3e']), two(['uniform_check', 'c9b3b3'], ['twill', '4c2c34'])]
def uniform(name='fit_uniform01'):
    j = kit.sk.canon()['C']['joints']; k = j['neck'][2] / 1.469
    return tucked_in(name, 'C', None, dict(rise=.066, hem=.10, knee=.170, foot=.158, seat=.03), dict(half=.215, sleeve=.105, cuff=.112, cap=.095, neck=.068, drop=.046, slit=.05), lambda b: shoes(b, 'leather', (30, 28, 28)) + socks(b, .20, (206, 206, 200)), dict(garment='uniform', ages=['young'], sets=SCHOOL), SHIRT, bag=lambda b, on: backpack(b, on, (38, 46, 74), (.30, .42, .15)))

LUNGIS = [two(['shirt_check_small', 'c4b8a2'], ['lungi_check', '5a6b7c']), two(['shirt_plain', 'cfd3cf'], ['mundu_line', 'ece5d2']), two(['shirt_plain', '9aa7ae'], ['lungi_check', '7a4238']), two(['shirt_stripe', 'cfc4b4'], ['lungi_stripe', '4a5a4a']), two(['shirt_plain', 'd8cfba'], ['lungi_check', '3f4c66']), two(['shirt_check_large', '8a8f8a'], ['mundu_line', 'e9e1cc']), two(['shirt_plain', 'b8a58c'], ['lungi_stripe', '6a4a5a']), two(['shirt_check_small', '8fa0a8'], ['lungi_check', '6a6a4a'])]
def lungi(name='fit_shirt_lungi01'):
    return mundu_pair(name, 'M', {'old': 1}, dict(hem=.44, over=.62), dict(half=.288), lambda b: cl.sandals(b, 'plain', (58, 42, 32)), dict(garment='shirt_lungi', ages=['middle', 'old'], sets=LUNGIS), bare_legs=.62)
KASAVU = [(['kasavu', 'efe7d2'], ['handloom', '3f5a44']), (['kasavu', 'f0e9d6'], ['handloom', '7a2f35']), (['kasavu', 'ece2ca'], ['handloom', '8a6a34']), (['kasavu', 'efe8d6'], ['crepe', '3a4260']), (['sari_check', 'b9ad95'], ['crepe', '5d4a4a']), (['sari_plain', 'c9bfa8'], ['handloom', '5b4a38']), (['sari_check', '8d97a0'], ['crepe', '39424c']), (['kasavu', 'f1ead8'], ['handloom', '5a3a5a'])]
def set_mundu(name='fit_set_mundu01'):
    return sari_pair(name, dict(garment='set_mundu', ages=['old'], sets=[dict(a=a, c=c) for a, c in KASAVU]), {'old': 1}, dict(half=.232, waist=.222, hip=.222, flare=.222))
ABAYAS = [dict(a=['crepe', c]) for c in ('1c1b1e', '232128', '1e2430', '2a221f', '1a1a1c', '2c2530', '20262a', '1d1c20')]
def abaya(name='fit_abaya01'):
    return kurta_pair(name, None, dict(half=.232, waist=.232, hip=.268, flare=.350, hem_z=.052, slit_z=0, sleeve=.375, cuff=.100, front=.055, reach=.016), None, None, lambda b: cl.sandals(b, 'plain', (26, 24, 24)), dict(garment='abaya', skirted=True, hair=['scarf'], sets=ABAYAS), panel=False, thread=(.33, .32, .34))

OUTFITS = dict(cl.OUTFITS, fit_shirt_trousers01=shirt_trousers, fit_tshirt_jeans01=tshirt_jeans, fit_shirt_trousers02=shirt_rolled, fit_shirt_mundu01=mundu_pair, fit_sari01=sari_pair, fit_kurta01=kurta1, fit_churidar01=churidar1, fit_churidar02=churidar2, fit_top_jeans01=top_jeans, fit_salwar_scarf01=salwar, fit_abaya01=abaya, fit_shirt_lungi01=lungi, fit_set_mundu01=set_mundu, fit_shirt_office01=office, fit_uniform01=uniform)
if __name__ == '__main__': cl.make_all(OUTFITS)
