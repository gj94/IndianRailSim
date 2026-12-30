"""Skin of arms, hands, shins and feet of the standard bodies, on the base mesh's own UV layout: what outfits cut their bare skin from.

  blender --background --python tools/blender/people/limbs.py -- [M,W] [--out=E:/ClaudeWS/tg-data/pax-shared] [--see=picture.jpg]
Writes skin_<sex>.npz, 4096 x 4096, first row on top (v = 1):
  colour  uint8 (.., 3), sRGB, mean of the skin (156, 110, 84)      height  float16, metres over the smooth surface (nails, creases, veins, pores)
  rough   uint8 / 255        thin  uint8 / 255 (how much light comes through)       mask  bool"""
import bpy, sys, math, os
from pathlib import Path
import numpy as np
HERE = Path(__file__).resolve().parent; sys.path.insert(0, str(HERE))
import raster as R, face as F, skin as S, skeleton as sk
from bodies import ramp
N = 4096; FINGERS = ('thumb', 'index', 'middle', 'ring', 'little')
PICTURE = {'M': ('deep_male', None), 'W': (None, 'skins01_cc0/skins/cutoff3d_indian_female_skin/indian_skin2e.png')}
unit = lambda v: v / np.linalg.norm(v)

def make(sex):
    h = F.shape(sex, dict(age=.6 if sex == 'M' else .5)); at = h.body; J = h.canon = {n: np.array(v) for n, v in sk.canon()[sex]['joints'].items()}
    want = ('arm_', 'fore_', 'fore2_', 'hand_', 'thigh_', 'shin_', 'foot_', 'toe_') + tuple(f + '1' for f in FINGERS) + tuple(f + '2' for f in FINGERS) + tuple(f + '3' for f in FINGERS)
    limb = np.array([sum(w for b, w in r.items() if b.startswith(want)) > .4 for r in h.rows]); ids = [i for i, f in enumerate(h.faces) if limb[list(f)].any()]
    faces = [h.faces[i] for i in ids]; uv = [h.uv[i] for i in ids]
    soft = np.zeros((len(at), 3)); soft[:, 0] = h.groups['fingernails']; soft[:, 1] = h.groups['toenails']
    me = F.subdivided(at, faces, uv, 2); me2 = F.subdivided(soft, faces, uv, 2)
    n = len(me.vertices); co, no, gr = (np.zeros(n * 3) for _ in range(3)); me.vertices.foreach_get('co', co); me.vertices.foreach_get('normal', no); me2.vertices.foreach_get('co', gr)
    me.calc_loop_triangles(); tl = np.zeros(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get('loops', tl); lv = np.zeros(len(me.loops), int); me.loops.foreach_get('vertex_index', lv); u = np.zeros(len(me.loops) * 2); me.uv_layers['uv'].data.foreach_get('uv', u); u = u.reshape(-1, 2)
    mask, v = R.triangles(np.stack([u[:, 0] * N, (1 - u[:, 1]) * N], 1), tl.reshape(-1, 3), (N, N), {'p': co.reshape(-1, 3)[lv], 'n': no.reshape(-1, 3)[lv], 'g': gr.reshape(-1, 3)[lv]})
    p = v['p'][mask].astype(float); nn = v['n'][mask].astype(float); nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-6); nail = np.clip(v['g'][mask][:, 0], 0, 1); toenail = np.clip(v['g'][mask][:, 1], 0, 1); w = np.argwhere(mask)
    print('LIMBS', sex, 'texels', len(p), flush=True)
    # --- the picture's own colour over its tone
    name, path = PICTURE[sex]; pic = R.to_linear(R.read(S.PACKS / (S.SKINS[name] if name else path))[..., :3].astype(np.float32)); k = pic.shape[0] / N; lg = np.log(np.maximum(R.sample(pic, (w[:, 1] + .5) * k, (w[:, 0] + .5) * k), .004)); lg -= np.median(lg, 0); lg = np.clip(lg, -.8, .5) * .55
    g = .05 * R.noise(p, .05, 1) + .045 * R.noise(p, .014, 2, 2) + .025 * R.noise(p, .003, 3); red = .05 * R.noise(p, .02, 4, 2); ht = np.zeros(len(p)); rough = .56 + .05 * R.noise(p, .01, 5, 2); thin = np.full(len(p), .12)
    rng = np.random.default_rng(3 + (sex == 'W')); age = .75 if sex == 'M' else .45
    dorsal_all = np.zeros(len(p)); inner = np.zeros(len(p))
    whole = (p, nn, g, red, ht, dorsal_all, inner)
    for s, sx in (('L', 1), ('R', -1)):
        # One limb at a time: only its own texels.
        for part in ('hand', 'foot'):
            c_ = whole[0]; mine = c_[:, 0] * sx > 0; low = c_[:, 2] < J['shin_' + s][2] + .12; reach = np.linalg.norm(c_ - J['hand_' + s], axis=1) < np.linalg.norm(J['hand_' + s] - J['fore_' + s]) + .10; mine = np.nonzero(mine & (low if part == 'foot' else reach & ~low))[0]
            p, nn, g, red, ht, dorsal_all, inner = (q[mine] for q in whole); side = np.ones(len(p), bool)
            def seg(a, b):
                d = b - a; t = (p - a) @ d / (d @ d); return t, np.linalg.norm(p - (a + np.clip(t, 0, 1)[:, None] * d), axis=1)
            def path(pts, r):      # nearness to a line of points on the skin
                best = np.full(len(p), 9.0); box = np.all((p > pts.min(0) - .012) & (p < pts.max(0) + .012), axis=1); q = p[box]; b_ = np.full(len(q), 9.0)
                for a, b in zip(pts[:-1], pts[1:]): d = b - a; t = np.clip((q - a) @ d / (d @ d), 0, 1); b_ = np.minimum(b_, np.linalg.norm(q - (a + t[:, None] * d), axis=1))
                best[box] = b_; return np.exp(-(best / r) ** 2)
            if part == 'hand':
                wrist, elbow = J['hand_' + s], J['fore_' + s]; k1 = {f: J[f + '1_' + s] for f in FINGERS}; k2 = {f: J[f + '2_' + s] for f in FINGERS}; k3 = {f: J[f + '3_' + s] for f in FINGERS}
                along = unit(k1['middle'] - wrist); across = unit(k1['little'] - k1['index']); palm = np.cross(along, across); curl = np.mean([k3[f] - k1[f] - along * ((k3[f] - k1[f]) @ along) for f in FINGERS[1:]], 0); palm = palm if palm @ curl > 0 else -palm; palm = unit(palm)
                t_h, d_h = seg(wrist, k1['middle']); near = np.linalg.norm(p - (wrist + k1['middle']) / 2, axis=1) < .16; side = p[:, 0] * sx > 0; hand = side * near * ramp(-.12, .02, (p - wrist) @ along / np.linalg.norm(k1['middle'] - wrist))
                back = np.zeros(len(p)); pal = np.zeros(len(p)); own = -(nn @ palm); back = np.maximum(back, hand * ramp(.0, .45, own)); pal = np.maximum(pal, hand * ramp(-.15, .35, -own))
                for f in FINGERS:
                    a, b, c = k1[f], k2[f], k3[f]; tip = c + (c - b) * .95; wide = .010 if f != 'thumb' else .012
                    up = -palm if f != 'thumb' else unit(np.cross(np.cross(c - a, -palm + across * -.9), c - a)); nearest = np.full(len(p), 9.0)
                    for i, (q0, q1) in enumerate(((a, b), (b, c), (c, tip))): t, d = seg(q0, q1); nearest = np.minimum(nearest, d)
                    fing = side * ramp(.016, .012, nearest)
                    for i, (j, fold) in enumerate(((a, .8), (b, 1.0), (c, .75))):
                        before = {0: wrist, 1: a, 2: b}[i]; after = {0: b, 1: c, 2: tip}[i]; ax = unit(unit(j - before) + unit(after - j)); u_ = unit(up - ax * (up @ ax)); rel = p - j; x = rel @ ax; rad = np.linalg.norm(rel - x[:, None] * ax, axis=1); on = side * (rad < .020) * (np.abs(x) < .02); top = on * ramp(.25, .75, nn @ u_)
                        if i > 0 or f != 'thumb': g -= .20 * top * np.exp(-(x / (.0065 if i else .008)) ** 2) * (.7 + .5 * age); red += .10 * top * np.exp(-(x / .006) ** 2)
                        if i:
                            for q in np.linspace(-.0042, .0042, 6): q = q + rng.normal(0, .0003); bow = .0016 * (1 - (nn @ u_)) * np.sign(q); ht -= top * np.exp(-((x - q - bow - .0003 * R.noise(p, .004, 60 + int(q * 1e5) % 97)) / .00032) ** 2) * 1.5e-4 * fold * (.6 + .6 * age)
                        low = on * ramp(.2, .7, -(nn @ u_))
                        for q in ((-.0008, .0010) if i else (0.0,)): z = np.exp(-((x - q) / .0004) ** 2) * low; ht -= z * 2.2e-4; g -= .16 * z
                    back = np.maximum(back, fing * ramp(0, .5, nn @ up)); pal = np.maximum(pal, fing * ramp(-.05, .4, -(nn @ up)))
                    # Tendon from wrist to knuckle, and a vein between two of them.
                    if f != 'thumb': pts = np.linspace(wrist + (a - wrist) * .25, a, 6); line = np.linalg.norm(np.cross(p - pts[0], unit(a - pts[0])), axis=1); t, _ = seg(pts[0], a); ht += side * back * near * ramp(-.05, .3, t) * ramp(1.05, .8, t) * np.exp(-(line / .0030) ** 2) * 4.0e-4 * (.5 + age)
                # Veins over the back of the hand and up the forearm.
                def onskin(q, d):
                    i = np.nonzero(side & (np.linalg.norm(p - q, axis=1) < .05))[0]; r = p[i] - q; off = np.linalg.norm(r - (r @ d)[:, None] * d, axis=1) - .3 * (r @ d) * 0; j = i[np.argmin(off + 9 * ((nn[i] @ d) < .2))]; return p[j]
                fl = ('index', 'middle', 'ring', 'little')
                for a, b in zip(fl[:-1], fl[1:]):
                    e0 = (k1[a] + k1[b]) / 2 - along * .006; e1 = wrist + (k1[b] - wrist) * .35 + across * rng.normal(0, .004); mid = (e0 + e1) / 2 + across * rng.normal(0, .003); pts = np.array([onskin(q, -palm) for q in S.curve(np.array([e0, mid, e1]), 9)]); q = path(pts, .0014 + .0004 * rng.random()); ht += q * back * (2.6e-4 if sex == 'M' else 1.2e-4); g -= .05 * q * back; red -= .05 * q * back
                fore = unit(elbow - wrist); lat = unit(np.cross(fore, palm))
                for i in range(4):
                    q0 = wrist + lat * rng.uniform(-.018, .018); d0 = unit(-palm * rng.choice((1, -1), p=(.45, .55)) + lat * rng.normal(0, .4)); m_ = [q0 + fore * L + lat * rng.normal(0, .007) for L in (0, .05, .10, .16)]; pts = np.array([onskin(q, d0) for q in S.curve(np.array(m_), 12)]); q = path(pts, .0017) * side; ht += q * (2.4e-4 if sex == 'M' else .9e-4); red -= .04 * q; g -= .03 * q
                # Lines of the palm.
                P0 = lambda a, b: k1['index'] * (1 - a) + k1['little'] * a + (wrist - k1['middle']) * b
                for pts, dep in (([P0(-.05, .28), P0(.35, .33), P0(.8, .20), P0(1.08, .12)], 1.0), ([P0(-.12, .32), P0(.25, .45), P0(.65, .56), P0(.95, .66)], .9), ([P0(-.12, .33), P0(.18, .50), P0(.30, .75), P0(.28, .98)], 1.1)): q = path(np.array([onskin(q, palm) for q in S.curve(np.array(pts), 12)]), .0007) * pal; ht -= q * 2.6e-4 * dep; g -= .16 * q * dep
                for q in (0, .0045): z = np.exp(-(((p - wrist) @ along - .004 + q) / .0005) ** 2) * side * near * ramp(.1, .6, nn @ palm); ht -= z * 1.6e-4; g -= .08 * z
                # Elbow: dark and wrinkled behind.
                r = np.linalg.norm(p - elbow, axis=1); behind = side * ramp(.065, .03, r) * ramp(.1, .7, nn @ unit(np.array((0, 1.0, 0)))); g -= .26 * behind; ht -= behind * np.abs(R.noise(p * (1, 1, 2.2), .0035, 71, 2)) * 2.0e-4
                dorsal_all = np.maximum(dorsal_all, back); inner = np.maximum(inner, pal)
            else:
                # Foot: toes, the ball and heel, ankle bones.
                ank, toe = J['foot_' + s], J['toe_' + s]; foot = side * ramp(ank[2] + .05, ank[2] - .01, p[:, 2]); sole = foot * ramp(.45, .8, -nn[:, 2]); inner = np.maximum(inner, sole * .9); heel = foot * ramp(.03, .0, p[:, 2] - at[:, 2].min()) * ramp(ank[1] - .0, ank[1] + .03, p[:, 1]); g -= .06 * heel; ht -= heel * np.maximum(0, R.noise(p * (1, 1, .35), .0032, 81, 2) - .15) * 3e-4
                for q in (.028, -.028): z = np.exp(-(np.linalg.norm((p - (ank + np.array((q, .0, -.002))))[:, 1:], axis=1) / .013) ** 2) * foot * (np.abs(nn[:, 0]) > .5); g -= .10 * z
                toes = foot * ramp(toe[1] - .012, toe[1] - .028, p[:, 1]) * ramp(.1, .6, nn[:, 2]); g -= .10 * toes
                for x in (-.016, -.006, .005, .015):
                    pts = np.array([onskin(q, np.array((0, 0, 1.0))) for q in S.curve(np.array([toe + (x * 1.3, -.004, 0), toe * .55 + ank * .45 + (x * .8 + rng.normal(0, .003), 0, 0), ank + (x * .5, -.035, 0)]), 9)]); q = path(pts, .0019) * foot * (1 - sole); ht += q * (2.6e-4 if sex == 'M' else 1.3e-4); red -= .04 * q
                knee = J['shin_' + s]; r = np.linalg.norm(p - knee, axis=1); front = side * ramp(.075, .035, r) * ramp(.2, .8, -nn[:, 1]); g -= .20 * front
            for q, r in zip(whole[2:], (g, red, ht, dorsal_all, inner)): q[mine] = r
    p, nn, g, red, ht, dorsal_all, inner = whole
    inner = np.clip(inner, 0, 1); g += .30 * inner; red += .08 * inner; rough += -.03 * inner
    # Nails, with a pale half-moon, a rim and skin drawn up to them.
    for q, tone in ((nail, 1.0), (toenail, .8)):
        rim = 4 * q * (1 - q); on = ramp(.45, .62, q); g = g * (1 - on) + on * (.22 * tone); red = red * (1 - on) + on * .10; ht += on * 2.2e-4 - rim * 2.6e-4; g -= .14 * rim * (1 - on); rough = rough * (1 - on) + on * .30; thin = np.maximum(thin, on * .35)
    # Relief of the skin: fine lozenges on the back, ridges and pores elsewhere.
    c = R.cells(p, .0011, 21); d = R.cells(p, .00055, 22); smooth_ = np.maximum(ramp(.4, .6, nail), ramp(.4, .6, toenail)); net = ramp(0, .25, c[1] - c[0]) + .5 * ramp(0, .25, d[1] - d[0]); ht += (1 - smooth_) * (net * 2.6e-5 * (.6 + .8 * dorsal_all) + R.noise(p, .0045, 23) * 2e-5)
    tips = np.zeros(len(p)); thin = np.clip(thin + .10 * dorsal_all, 0, 1)
    if sex == 'M':      # hair on forearms and shins, thin and lying down the limb
        can = np.zeros((N, N), np.float32); hairy = np.zeros(len(p))
        for s, sx in (('L', 1), ('R', -1)):
            for a, b in ((J['fore_' + s], J['hand_' + s]), (J['shin_' + s], J['foot_' + s])): t, r = seg(a, b); hairy = np.maximum(hairy, (p[:, 0] * sx > 0) * ramp(.05, .3, t) * ramp(1.0, .8, t) * (r < .09))
        hairy *= 1 - inner; cand = np.nonzero(rng.random(len(p)) < hairy * 6500 / max(hairy.sum(), 1))[0]; xy = w[cand][:, ::-1] + .5; ang = rng.normal(0, .20, len(cand)) + .5 * R.noise(p[cand], .03, 91); full_p = np.zeros((N, N, 3), np.float32); full_p[mask] = p
        # Which way is down the limb, in the picture: the slope of z over the picture.
        z = R.blur(R.fill(full_p[..., 2], mask, 14), 5); dz = np.stack([np.roll(z, -3, 1) - np.roll(z, 3, 1), np.roll(z, -3, 0) - np.roll(z, 3, 0)], 2)[w[cand][:, 0], w[cand][:, 1]]; dz = -dz / np.maximum(np.linalg.norm(dz, axis=1, keepdims=True), 1e-9); rot = np.stack([dz[:, 0] * np.cos(ang) - dz[:, 1] * np.sin(ang), dz[:, 0] * np.sin(ang) + dz[:, 1] * np.cos(ang)], 1); L = rng.uniform(12, 26, len(cand))[:, None]; ok = (np.abs(dz) < 1.01).all(1)
        pts = np.stack([xy, xy + rot * L * .5 + rng.normal(0, 1.2, xy.shape), xy + rot * L + rng.normal(0, 2, xy.shape)], 1)[ok]; R.strokes(can, pts, np.tile([1.0, .9, .5], (len(pts), 1)), np.full((len(pts), 3), .5)); hairs = can[mask] * hairy
    else: hairs = np.zeros(len(p))
    lg = lg * (1 - np.maximum(smooth_, .4 * inner))[:, None] + np.stack([g + .45 * red, g - .32 * red, g - .55 * red], 1); base = R.to_linear(S.TONE); lin = base * np.exp(np.clip(lg, -1.4, .6)); k = np.log(np.maximum(lin, 1e-4) / base)[(inner < .3) & (smooth_ < .1)].mean(0); lin *= np.exp(-k); lin = lin * (1 - .55 * hairs[:, None]) + np.array((.02, .015, .012)) * .55 * hairs[:, None]
    def full(a, empty=0.0): o = np.full((N, N) + np.asarray(a).shape[1:], empty, np.float32); o[mask] = a; return R.fill(o, mask, 12)
    return dict(colour=(np.clip(R.to_srgb(full(lin)), 0, 1) * 255 + .5).astype(np.uint8), height=full(ht).astype(np.float16), rough=(np.clip(full(rough, .56), 0, 1) * 255).astype(np.uint8), thin=(np.clip(full(thin, .12), 0, 1) * 255).astype(np.uint8), mask=mask), h, me

def look(maps, h, me, out):
    """Hands and feet by themselves, for the eye."""
    lay = me.uv_layers['uv']; ob = bpy.data.objects.new('limb', me); bpy.context.scene.collection.objects.link(ob); m = bpy.data.materials.new('m'); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; L = nt.links
    def tex(a, name, data): i = bpy.data.images.new(name, N, N, float_buffer=data); i.colorspace_settings.name = 'Non-Color' if data else 'sRGB'; q = np.ones((N, N, 4), np.float32); q[..., :3] = a if a.ndim == 3 else a[..., None]; i.pixels.foreach_set(q[::-1].ravel()); t = nt.nodes.new('ShaderNodeTexImage'); t.image = i; return t
    L.new(tex(maps['colour'] / 255.0, 'c', False).outputs[0], b.inputs['Base Color']); L.new(tex(maps['rough'] / 255.0, 'r', True).outputs[0], b.inputs['Roughness']); bp = nt.nodes.new('ShaderNodeBump'); bp.inputs['Distance'].default_value = 1.0; L.new(tex(maps['height'].astype(np.float32), 'h', True).outputs[0], bp.inputs['Height']); L.new(bp.outputs[0], b.inputs['Normal']); b.inputs['Subsurface Weight'].default_value = .1; b.inputs['Subsurface Radius'].default_value = (.01, .004, .002); b.inputs['Subsurface Scale'].default_value = .3
    ob.data.materials.append(m)
    for p in ob.data.polygons: p.use_smooth = True
    J = h.canon; hand = (J['hand_L'] + J['middle3_L']) / 2; foot = (J['foot_L'] + J['toe_L']) / 2
    F.preview([[ob], [ob]], out, size=(700, 700), views=(0, 90, 180, 270), samples=24, lens=.26, focus=[tuple(hand), tuple(foot)])

if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []; out = Path('E:/ClaudeWS/tg-data/pax-shared'); see = None; which = ('M', 'W')
    for q in a:
        if q.startswith('--out='): out = Path(q[6:])
        elif q.startswith('--see='): see = q[6:]
        else: which = q.split(',')
    for sex in which:
        maps, h, me = make(sex); np.savez_compressed(out / ('skin_%s.npz' % sex), **maps); print('LIMBS', sex, 'written', flush=True)
        if see: look(maps, h, me, see + sex)
