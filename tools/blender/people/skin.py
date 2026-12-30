"""Heads, second step: the atlas and the skin's maps (colour, normal, occlusion / roughness / thinness).

Atlas 2048 x 2048, rows from the top:
  0..1184            the head's own island of the base mesh, turned upright and stretched so that the face has .15 mm a texel
  1190.. x 0..1024   eight strips of hair, root at the top (hair.py)
  1190..1610 right   throat, nape and shoulders (the bib)
  1620..1940 right   the two eyeballs; 1660.. x 1664..2048 lashes, brow and beard strips
  1944..2048         plain colours: metal, spectacle frame, pottu, sandal paste, flowers
Colour starts from skins of the CC0 packs, as what differs from their own mean tone, never as a likeness."""
import sys, os
from pathlib import Path
import numpy as np
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import raster as R
from bodies import ramp

SIZE = 2048
TONE = np.array([156, 110, 84]) / 255.0          # what every skin of the new passengers is painted at (sRGB)
PACKS = Path(os.environ.get('PAX_PACKS', 'E:/ClaudeWS/train-game/.local/mpfb/x'))
SKINS = {'deep_male': 'skins02_cc0/skins/mindfront_skin_male_african_middleage/skin_male_african_middleage.png',
    'old_male': 'skins02_cc0/skins/onlytheghosts_old_eurasian_male/old_eurasian_male_diffuse.png',
    'mid_male': 'makehuman_system_assets_cc0/skins/middleage_caucasian_male/middleage_lightskinned_male_diffuse.png',
    'mid_female': 'skins01_cc0/skins/onlytheghosts_middle_aged_eurasian_female/middleage_eurasian_female_diffuse.png',
    'old_female': 'skins01_cc0/skins/onlytheghosts_old_eurasian_female/old_eurasian_female_diffuse.png',
    'young_female': 'skins01_cc0/skins/onlytheghosts_young_eurasian_female/young_eurasian_female_diffuse.png',
    'young_male': 'makehuman_system_assets_cc0/skins/young_caucasian_male/young_lightskinned_male_diffuse.png'}

# ---------------------------------------------------------------- the atlas
def _warp(dens, lo, hi, out_lo, out_hi):
    x = np.linspace(lo, hi, 2001); d = dens(x); c = np.concatenate([[0], np.cumsum((d[1:] + d[:-1]) / 2)]); c = c / c[-1] * (out_hi - out_lo) + out_lo
    return lambda q: np.interp(q, x, c)
_across = _warp(lambda v: .62 + 1.5 * np.exp(-((v - .4835) / .115) ** 2), .149, .8185, 10, 2038)
_down = _warp(lambda u: .5 + 1.0 * ramp(.715, .80, u), .641, .9945, 8, 1182)

def pieces(faces):
    """Which connected piece each face belongs to."""
    par = {}
    def f(a):
        while par[a] != a: par[a] = par[par[a]]; a = par[a]
        return a
    for q in faces:
        for a in q: par.setdefault(a, a)
        for a in q[1:]: par[f(a)] = f(q[0])
    return np.array([f(q[0]) for q in faces])

def island(uv):
    c = uv.mean(0)
    if c[0] < .16 and .546 < c[1] < .634: return 'eye'
    if c[0] > .757 and c[1] < .137: return 'mouth'
    return 'head' if c[0] > .641 and c[1] > .149 and c[1] < .82 else 'body'

def layout(faces, uv):
    """New UVs (one array a face) from the base mesh's."""
    kind = [island(u) for u in uv]; new = [None] * len(faces)
    for i, k in enumerate(kind):
        if k == 'head': new[i] = np.stack([_across(uv[i][:, 1]), _down(uv[i][:, 0])], 1)
    # The bib: front and back of the body island, side by side.
    ids = [i for i, k in enumerate(kind) if k == 'body']
    if ids:
        front = [i for i in ids if uv[i].mean(0)[0] < .4]; back = [i for i in ids if uv[i].mean(0)[0] >= .4]
        for part, x0, x1 in ((front, 1030, 1534), (back, 1540, 2044)):
            if not part: continue
            a = np.concatenate([uv[i] for i in part]); lo, hi = a.min(0), a.max(0); s = min((x1 - x0) / (hi[0] - lo[0]), 414 / (hi[1] - lo[1]))
            for i in part: new[i] = np.stack([x0 + (uv[i][:, 0] - lo[0]) * s, 1194 + (hi[1] - uv[i][:, 1]) * s], 1)
    for k, x0, y0, w, h in (('eye', 1030, 1950, 150, 90), ('mouth', 1190, 1950, 90, 90)):
        ids = [i for i, q in enumerate(kind) if q == k]
        if not ids: continue
        a = np.concatenate([uv[i] for i in ids]); lo, hi = a.min(0), a.max(0)
        for i in ids: new[i] = np.stack([x0 + (uv[i][:, 0] - lo[0]) / (hi[0] - lo[0]) * w, y0 + (uv[i][:, 1] - lo[1]) / (hi[1] - lo[1]) * h], 1)
    return new, kind
def to_uv(px): return np.stack([px[:, 0] / SIZE, 1 - px[:, 1] / SIZE], 1)

# ---------------------------------------------------------------- places on a face
def marks(h):
    """Landmarks of a head: the base mesh has the same points on every head."""
    at = h.at; e = (h.joints['eye_L'] + h.joints['eye_R']) / 2; m = {'eye': e, 'eye_L': h.joints['eye_L'], 'eye_R': h.joints['eye_R']}
    m['f'] = float(np.linalg.norm(h.joints['eye_L'] - h.joints['eye_R'])) / .057
    near = lambda x, z0, z1: (np.abs(at[:, 0]) < x) & (at[:, 2] > e[2] + z0 * m['f']) & (at[:, 2] < e[2] + z1 * m['f'])
    pick = lambda mask, key: at[np.nonzero(mask)[0][np.argmin(key[mask])]]
    m['nose'] = pick(near(.012, -.065, -.015), at[:, 1])
    lips = at[h.groups['lips']]; front = lips[lips[:, 1] < lips[:, 1].min() + .022]
    m['mouth_L'] = front[front[:, 0].argmax()]; m['mouth_R'] = front[front[:, 0].argmin()]
    m['mouth'] = np.array([(m['mouth_L'][0] + m['mouth_R'][0]) / 2, front[:, 1].min(), (m['mouth_L'][2] + m['mouth_R'][2]) / 2])
    chin = near(.012, -.14, -.085); m['chin'] = pick(chin, at[:, 1])
    for s, sx in (('L', 1), ('R', -1)):
        a = at[h.groups['ears'] & (at[:, 0] * sx > 0)]; m['ear_' + s] = a.mean(0); m['lobe_' + s] = a[a[:, 2].argmin()]; m['eartop_' + s] = a[a[:, 2].argmax()]
    m['top'] = at[at[:, 2].argmax()]; m['neck'] = h.neck
    return m

class Maps: pass

def surface(h, keep, levels=2):
    """Rasters the smooth head: position, normal, old UV and soft masks of the base mesh's groups at each texel."""
    import face as F, bpy
    faces = [h.faces[i] for i in keep]; old = [h.uv[i] for i in keep]; new, kind = layout(faces, old)
    s = Maps(); s.faces, s.old, s.new, s.kind = faces, old, new, kind
    me = F.subdivided(h.at, faces, [to_uv(u) for u in new], levels, (old,)); s.high = me
    n = len(me.vertices); at = np.zeros(n * 3); me.vertices.foreach_get('co', at); at = at.reshape(-1, 3)
    no = np.zeros(n * 3); me.vertices.foreach_get('normal', no); no = no.reshape(-1, 3)
    me.calc_loop_triangles(); T = len(me.loop_triangles); tl = np.zeros(T * 3, int); me.loop_triangles.foreach_get('loops', tl)
    lv = np.zeros(len(me.loops), int); me.loops.foreach_get('vertex_index', lv)
    def uvs(name):
        a = np.zeros(len(me.loops) * 2); me.uv_layers[name].data.foreach_get('uv', a); return a.reshape(-1, 2)
    u1 = uvs('uv'); u2 = uvs('uv2'); px = np.stack([u1[:, 0] * SIZE, (1 - u1[:, 1]) * SIZE], 1)
    s.mask, v = R.triangles(px, tl.reshape(-1, 3), (SIZE, SIZE), {'at': at[lv], 'no': no[lv], 'old': u2})
    v['no'] /= np.maximum(np.linalg.norm(v['no'], axis=2, keepdims=True), 1e-6)
    s.p = v['at'][s.mask].astype(np.float64); s.n = v['no'][s.mask]; s.o = v['old'][s.mask]; s.high_at = at; s.high_no = no
    s.where = np.argwhere(s.mask)
    return s

def full(s, a, empty=0.0):
    out = np.full((SIZE, SIZE) + np.asarray(a).shape[1:], empty, np.float32); out[s.mask] = a; return out

def ratio(name, soft):
    """log of (skin / its own mean tone) of a pack's skin, the shape of the face taken out below `soft` texels."""
    a = R.to_linear(R.read(PACKS / SKINS[name]).astype(np.float32)); a = np.maximum(a, .003)
    face = a[int(.43 * 2048):int(.54 * 2048), int(.80 * 2048):int(.93 * 2048)]; mean = np.median(face.reshape(-1, 3), 0)
    lg = np.log(a / mean); low = R.blur(lg, soft)
    return lg, low

# ---------------------------------------------------------------- photographed skin (Microsoft Rocketbox, MIT)
ROCKET = Path(os.environ.get('PAX_ROCKETBOX', 'E:/ClaudeWS/tg-data/pax-sources/rocketbox'))
PHOTOS = {'m15': 'Adults/Male_Adult_15/Textures/m204', 'm17': 'Adults/Male_Adult_17/Textures/m022', 'm05': 'Professions/Business_Male_05/Textures/m016',
    'f01': 'Professions/Business_Female_01/Textures/f014', 'f02': 'Professions/Medical_Female_02/Textures/f153', 'f06': 'Adults/Female_Adult_06/Textures/f202'}
# The same places in this atlas and on their heads (texels from the middle of the face, down from the top); the left side is mirrored.
SAME = [((158, 525), (80, 585)), ((257, 520), (197, 587)), ((205, 511), (139, 561)), ((180, 513), (112, 566)), ((232, 513), (168, 567)), ((205, 531), (139, 604)), ((180, 530), (112, 601)), ((232, 529), (168, 600)), ((205, 498), (139, 546)), ((54, 441), (32, 515)), ((112, 430), (89, 503)), ((172, 422), (142, 500)), ((215, 428), (174, 505)), ((260, 437), (209, 515)), ((300, 459), (239, 533)), 
    ((0, 664), (0, 700)), ((0, 505), (0, 580)), ((0, 440), (0, 512)), ((104, 672), (77, 722)), ((48, 690), (29, 725)), ((0, 706), (0, 742)), ((143, 818), (113, 831)), ((0, 742), (0, 791)), ((60, 748), (45, 793)), ((0, 795), (0, 828)), ((29, 795), (28, 828)), ((65, 795), (62, 829)), ((0, 843), (0, 831)), ((29, 841), (28, 831)), ((65, 838), (62, 832)), ((0, 900), (0, 861)), ((65, 893), (52, 855)),
    ((0, 950), (0, 925)), ((0, 345), (0, 370)), ((260, 330), (185, 370)), ((300, 678), (203, 724)), ((339, 865), (270, 920)), ((520, 540), (450, 640)), ((600, 487), (490, 610)), ((590, 657), (440, 830)), ((0, 1160), (0, 1200)), ((400, 1160), (420, 1180))]

_MAP = []
def to_photo():
    """For every texel of the atlas the place on their maps: a thin plate through SAME."""
    if _MAP: return _MAP[0]
    a = np.array([p for p, q in SAME] + [(-p[0], p[1]) for p, q in SAME if p[0]], float) / 1000; b = np.array([q for p, q in SAME] + [(-q[0], q[1]) for p, q in SAME if p[0]], float)
    U = lambda r2: r2 * np.log(np.maximum(r2, 1e-12)) * .5; n = len(a); d = ((a[:, None] - a[None]) ** 2).sum(2); K = U(d) + np.eye(n) * 2e-5; Pm = np.concatenate([np.ones((n, 1)), a], 1); M = np.zeros((n + 3, n + 3)); M[:n, :n] = K; M[:n, n:] = Pm; M[n:, :n] = Pm.T
    w = np.linalg.solve(M, np.concatenate([b, np.zeros((3, 2))])); g = 8; yy, xx = np.mgrid[0:1200 + g:g, 0:SIZE + g:g]; q = np.stack([(xx.ravel() - 1024) / 1000, yy.ravel() / 1000], 1); r = ((q[:, None] - a[None]) ** 2).sum(2); v = U(r) @ w[:n] + np.concatenate([np.ones((len(q), 1)), q], 1) @ w[n:]
    v = v.reshape(xx.shape + (2,)) + (1024, 0); Y, X = np.mgrid[0:1200, 0:SIZE] + .5; out = R.sample(v.astype(np.float32), X.ravel() / g + .5, Y.ravel() / g + .5).reshape(1200, SIZE, 2); _MAP.append(out); return out

_SEEN = {}
def photo(name):
    """A photographed face as what it has over its own tone: colour (log), the light in it, fine normals, gloss, and where it is skin."""
    if name in _SEEN: return _SEEN[name]
    base = str(ROCKET / PHOTOS[name]) + '_head_'; c = R.to_linear(R.read(base + 'color.tga')[..., :3].astype(np.float32)); c = np.maximum(c, .002); med = np.median(np.concatenate([c[620:760, 780:900].reshape(-1, 3), c[620:760, 1150:1270].reshape(-1, 3)]), 0); lg = np.log(c / med)
    lum = R.blur(lg.mean(2), 9); yy, xx = np.mgrid[0:2048, 0:2048]; mid = ramp(330, 250, np.abs(xx - 1024)) * ramp(420, 470, yy) * ramp(1010, 960, yy); good = ramp(.70, .98, R.blur(np.maximum(ramp(-.80, -.40, lum), mid).astype(np.float32), 16)) * ramp(1560, 1500, np.abs(xx - 1024) * 2 + 700) ; good = R.blur(ramp(.35, 1.0, R.blur(good.astype(np.float32), 26)).astype(np.float32), 8)
    if name == 'f06': good = good * ramp(292, 205, np.abs(xx - 1024)).astype(np.float32)      # (this one has a seam of its own beside the eyes)
    calm = np.clip(lg, -.7, .5) * good[..., None]; low = R.blur(calm, 70) / np.maximum(R.blur(good, 70), .05)[..., None]
    # Towards the edge of the picture its light falls off fast: there it is taken out whole and closer.
    near = R.blur(calm, 24) / np.maximum(R.blur(good, 24), .05)[..., None]; e = ramp(.97, .55, R.blur(good, 45))[..., None]; low = low * (1 - e) + near * 1.25 * e
    no = R.read(base + 'normal.tga')[..., :3].astype(np.float32) * 2 - 1; xy = no[..., :2] / np.maximum(no[..., 2:], .3); xy = xy - R.blur(xy, 16); sp = R.read(base + 'specular.tga')[..., :3].mean(2).astype(np.float32)
    _SEEN[name] = (lg, low, xy, sp / max(np.median(sp[620:760, 780:900]), .01), good); return _SEEN[name]

def gauss(d, s): return np.exp(-(d / s) ** 2)

def line(p, pts, width):
    """How near each texel lies to a line through pts (x, z on the face's front), 0..1, and how far along."""
    q = p[:, [0, 2]]; best = np.full(len(q), 9.0); along = np.zeros(len(q)); pts = np.asarray(pts, float); n = len(pts) - 1
    for k in range(n):
        a, b = pts[k], pts[k + 1]; d = b - a; t = np.clip(((q - a) @ d) / (d @ d), 0, 1); r = np.linalg.norm(q - (a + t[:, None] * d), axis=1)
        nearer = r < best; best = np.where(nearer, r, best); along = np.where(nearer, (k + t) / n, along)
    return gauss(best, width), along

def curve(pts, n=14):
    """A smooth line through a few points."""
    p = np.asarray(pts, float); t = np.linspace(0, len(p) - 1, n); i = np.minimum(t.astype(int), len(p) - 2); f = (t - i)[:, None]
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); a, b, c, d = q[i], q[i + 1], q[i + 2], q[i + 3]
    return .5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)

def kind_of(s):
    """0 where a texel belongs to the head's own island."""
    y, x = s.where[:, 0], s.where[:, 1]; return np.where(y < 1186, 0, 1)

def paint(h, s, look):
    """look: {'skins': {name: weight}, 'age': 0..1, 'man': bool, 'beard': 0..1 (shaved shadow), 'seed': n, ...}"""
    rng = np.random.default_rng(look.get('seed', 1)); m = marks(h); f = m['f']; p, n = s.p, s.n.astype(np.float64); e = m['eye']; age = look.get('age', .3)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]; ax = np.abs(x); seed = look.get('seed', 1) * 101
    kind = np.array([{'head': 0, 'body': 1, 'eye': 2, 'mouth': 3}[k] for k in s.kind])
    front = ramp(.05, .5, -n[:, 1])                                            # looks forward
    head = ramp(h.neck + .02, h.neck + .05, z)
    # Where things are.
    lip_w = (m['mouth_L'][0] - m['mouth_R'][0]) / 2
    lips = soft_group(h, s, 'lips'); ears = soft_group(h, s, 'ears'); scalp = soft_group(h, s, 'scalp')
    eye_d = np.minimum(np.hypot((x - m['eye_L'][0]) / 1.25, z - m['eye_L'][2]), np.hypot((x - m['eye_R'][0]) / 1.25, z - m['eye_R'][2])) / f
    deep = (y > e[1] + .05)
    socket = gauss(eye_d, .021) * ~deep; under = gauss(np.minimum(np.hypot((x - m['eye_L'][0]) / 1.5, z - m['eye_L'][2] + .016 * f), np.hypot((x - m['eye_R'][0]) / 1.5, z - m['eye_R'][2] + .016 * f)) / f, .011) * ~deep
    lid = gauss(np.minimum(np.hypot((x - m['eye_L'][0]) / 1.5, z - m['eye_L'][2] - .009 * f), np.hypot((x - m['eye_R'][0]) / 1.5, z - m['eye_R'][2] - .009 * f)) / f, .010) * ~deep
    nose = gauss(np.linalg.norm((p - m['nose']) / (1.0, 1.2, 1.0), axis=1) / f, .019); wing = gauss(np.linalg.norm(np.stack([ax - .017 * f, y - m['nose'][1] - .016, z - m['nose'][2] + .003], 1), axis=1) / f, .010)
    mouth_z = m['mouth'][2]; around = gauss(np.hypot((x - m['mouth'][0]) / 1.35, z - mouth_z + .004) / f, .027) * front
    cheek = gauss(np.hypot((ax - .043 * f) / 1.1, z - e[2] + .042 * f) / f, .022) * front; brow_z = e[2] + .021 * f
    fore = ramp(brow_z, brow_z + .012, z) * front * (1 - scalp)
    jaw_zone = ramp(m['nose'][2] + .004, m['nose'][2] - .012, z) * ramp(h.neck - .005 if not look.get('man') else h.neck + .01, h.neck + .035, z) * ramp(.030, .0, y - (m['ear_L'][1] + m['ear_R'][1]) / 2 + .025) * (1 - lips)
    # --- colour: what the packs' skins have over their own tone, large and small
    lg = np.zeros((len(p), 3)); fine = np.zeros(len(p)); ox, oy = s.o[:, 0] * 2048, (1 - s.o[:, 1]) * 2048
    inside = 1 - scalp
    hole = 1 - gauss(eye_d, .0095)                                            # (painted eyes and lashes of the packs)
    face_only = head * (1 - ears) * inside
    for name, w in look['skins'].items():
        a, low = ratio(name, 14); lo = np.clip(R.sample(low, ox, oy), -.6, .35); hi = np.clip(R.sample(a, ox, oy) - lo, -.3, .25)
        lg += w * (lo * look.get('large', .45) * face_only[:, None] * (1 - lips[:, None]) + hi * .85 * (hole * inside * (1 - .6 * lips))[:, None]); fine += w * hi.mean(1) * hole * inside
    # The photographs, each with its share of the face: {'m05': 1.0} or {'m05': {'all': 1, 'chin': 0}}.
    pic = np.zeros((len(p), 3)); share = np.zeros(len(p)); s.fine_n = np.zeros((len(p), 2)); gloss = np.zeros(len(p)); iy, ix = s.where[:, 0], s.where[:, 1]; on = (iy < 1200) & (kind_of(s) == 0); P2 = np.zeros((len(p), 2)); P2[on] = to_photo()[iy[on], ix[on]]
    chin_ = ramp(885, 925, P2[:, 1]) * ramp(300, 230, np.abs(P2[:, 0] - 1024)); lip_ = gauss(np.hypot((P2[:, 0] - 1024) / 1.5, P2[:, 1] - 772), 30); stache_ = ramp(835, 800, P2[:, 1]) * ramp(655, 690, P2[:, 1]) * ramp(215, 150, np.abs(P2[:, 0] - 1024)); eyes_ = ramp(640, 610, P2[:, 1]) * ramp(440, 470, P2[:, 1]) * ramp(290, 250, np.abs(P2[:, 0] - 1024))
    for name, w in look.get('photos', {}).items():
        w = w if isinstance(w, dict) else {'all': w}; a = np.full(len(p), float(w.get('all', 0)))
        for q, zone in (('chin', chin_), ('lip', lip_), ('eyes', eyes_), ('stache', stache_)):
            if q in w: a = a * (1 - zone) + w[q] * zone
        lgp, low, xy, sp, good = photo(name); a = a * on * R.sample(good, *P2.T).reshape(-1) * head * (1 - .92 * ears) * ramp(h.neck + .03, h.neck + .06, z); share += a
        pic += a[:, None] * np.clip(R.sample(lgp, *P2.T) - look.get('unlight', .8) * R.sample(low, *P2.T), -2.6, .5); s.fine_n += a[:, None] * R.sample(xy, *P2.T); gloss += a * np.clip(R.sample(sp, *P2.T).reshape(-1) - 1, -1, 2)
    over_ = np.maximum(share, 1); pic /= over_[:, None]; q_ = lips[:, None] * look.get('lip_calm', .72); pic = pic * (1 - q_) + q_ * (np.array(look.get('lip_to', (-.46, -.63, -.58))) + .5 * (pic.mean(1, keepdims=True) + .5)); s.fine_n /= over_[:, None]; gloss /= over_; share = np.minimum(share, 1); s.share = share; own = 1 - share; lg *= own[:, None]
    g = np.zeros(len(p)); red = np.zeros(len(p))                              # lighter / darker, redder
    g += .055 * R.noise(p, .021, seed) + .04 * R.noise(p, .008, seed + 5, 2) + .022 * R.noise(p, .0022, seed + 9)
    red += .05 * R.noise(p, .016, seed + 20, 2) + .02 * R.noise(p, .003, seed + 23)
    dark = look.get('rings', .5)
    g += -(.16 + .26 * dark) * socket - (.05 + .2 * dark) * under - .16 * lid + .05 * cheek - .10 * fore * (1 if look.get('man') else .6) - .13 * around * look.get('mouth_ring', 1.0) - .10 * wing - .02 * nose
    g += -.10 * ramp(h.neck + .05, h.neck + .02, z) * ramp(h.neck - .05, h.neck, z)
    red += .10 * cheek + .13 * nose + .12 * wing + .22 * ears - .10 * socket - .06 * around
    col = np.stack([g + .45 * red, g - .32 * red, g - .55 * red + .06 * socket], 1)
    lip_tone = np.array(look.get('lip', (-.16, -.50, -.40)))
    upper = lips * ramp(mouth_z - .001, mouth_z + .002, z)
    lipvar = .10 * R.noise(p, .0035, seed + 31, 2)
    rim = 4 * lips * (1 - lips)
    col = col * (1 - lips[:, None] * .7) + lips[:, None] * (lip_tone + lipvar[:, None]) + upper[:, None] * np.array((-.10, -.12, -.10)) - rim[:, None] * .06
    lg += col * (1 - share * (1 - look.get('own', .30)) * (1 - lips * 0))[:, None] + pic
    # Moles and darker specks: a few, more with age.
    d1, _, who = R.cells(p, .0125, seed + 41); speck = (who < .10 + .22 * age) * ramp(.105 + .05 * who, .05, d1) * (1 - lips)
    speck = speck * (1 - .6 * share); lg -= speck[:, None] * np.array((.22, .34, .38)) * (.35 + .65 * ((who * 977) % 1))[:, None]
    # --- height, in metres: pores, fine lines, creases
    big = R.cells(p, .00125, seed + 51); tiny = R.cells(p, .00062, seed + 52)
    porous = .35 + .65 * np.clip(nose + cheek + .5 * fore + .5 * wing, 0, 1)
    pore = ramp(.42, .10, big[0]) * porous; net = ramp(.0, .22, tiny[1] - tiny[0])
    porous *= 1 - .75 * share; ht = -pore * (1 - .75 * share) * 3.4e-5 + net * 1.0e-5 + R.noise(p, .0009, seed + 53, 2) * 1.1e-5 + R.noise(p, .0042, seed + 54) * 2.5e-5 * (.6 + age)
    ht += fine * 1.6e-4 * look.get('photo', 1.0)
    lineup = np.zeros(len(p))
    def crease(pts, width, depth, a=.12, b=.88, only=front):
        c = curve(pts); r = width * f * 9; lo, hi = c.min(0) - r, c.max(0) + r
        i = np.nonzero((x > lo[0]) & (x < hi[0]) & (z > lo[1]) & (z < hi[1]) & (front > .02))[0]
        if not len(i): return
        w, t = line(p[i], c, width * f); ends = ramp(0, a, t) * ramp(1, b, t) * only[i]; k = w * ends
        ht[i] += (.35 * w ** (1 / 3.2 ** 2) * ends - k) * depth; lineup[i] = np.maximum(lineup[i], k * depth / 2.5e-4)
    jit = lambda a: rng.normal(0, a)
    if age > .3:
        for k in range(int(2 + 3 * age)):
            zz = brow_z + (.017 + .0095 * k + jit(.001)) * f; w = (.036 - .003 * k + jit(.004)) * f; sag = jit(.0015)
            crease([(-w, zz - .002 + jit(.001)), (-w * .4, zz + .001 + sag), (jit(.004), zz - .0012), (w * .45, zz + .0012 + jit(.001)), (w, zz - .001 + jit(.001))], .0009, 2.4e-4 * (age - .2))
        for sx in (1, -1):
            ex = m['eye_L' if sx > 0 else 'eye_R']
            for k, a in enumerate((.42, .12, -.18, -.5)):      # crow's feet
                a += jit(.06); r0, r1 = .0205 * f, (.032 + jit(.003)) * f; crease([(ex[0] + sx * np.cos(a) * r0, ex[2] + np.sin(a) * r0), (ex[0] + sx * np.cos(a * 1.1) * (r0 + r1) / 2, ex[2] + np.sin(a * 1.1) * (r0 + r1) / 2 - .0006), (ex[0] + sx * np.cos(a * 1.3) * r1, ex[2] + np.sin(a * 1.3) * r1 - .002)], .0006, 2.1e-4 * (age - .15), .1, .5)
            crease([(sx * (.0075 + jit(.0006)) * f, e[2] + .012 * f), (sx * .0068 * f, e[2] + .021 * f), (sx * .0085 * f, e[2] + .029 * f)], .0008, 2.4e-4 * (age - .3), .3, .6)
    for sx, s_ in ((1, 'L'), (-1, 'R')):
        ex = m['eye_' + s_]; c = m['mouth_' + s_]
        crease([(ex[0] - sx * .015 * f, ex[2] - .009 * f), (ex[0] - sx * .004 * f, ex[2] - .0165 * f), (ex[0] + sx * .009 * f, ex[2] - .0155 * f), (ex[0] + sx * .017 * f, ex[2] - .010 * f)], .0009, 1.0e-4 + 1.8e-4 * age)          # under the eye
        crease([(ex[0] - sx * .012 * f, ex[2] - .0085 * f), (ex[0], ex[2] - .0125 * f), (ex[0] + sx * .012 * f, ex[2] - .0098 * f)], .0006, .8e-4 + 1.2e-4 * age)
        crease([(sx * .0165 * f, m['nose'][2] + .006 * f), (sx * .024 * f, m['nose'][2] - .006 * f), (c[0] + sx * .0085 * f, c[2] + .007 * f), (c[0] + sx * .0095 * f, c[2] - .004 * f)], .0011, .7e-4 + 2.6e-4 * age, .15, .6)     # nose to mouth
        crease([(c[0] - sx * .001, c[2] + .0005), (c[0] + sx * .0035 * f, c[2] - .003 * f), (c[0] + sx * .005 * f, c[2] - .009 * f)], .0008, 1.0e-4 + 1.6e-4 * age, .1, .5)
    crease([(-.014 * f, mouth_z - .0165 * f), (0, mouth_z - .0148 * f), (.014 * f, mouth_z - .0165 * f)], .0016, 1.2e-4)
    # Lines of the lips run up and down.
    u = x / .00105 + .5 * R.noise(p, .003, seed + 61); st = np.abs(((u + .35 * np.sin(u * 1.7)) % 1) - .5) * 2
    ht -= lips * ramp(.45, .0, st) * 5.5e-5 * (.6 + .7 * age)
    # Rings of the neck.
    for k, zz in enumerate((h.neck + .012, h.neck + .034)):
        w = gauss(z - zz - .0035 * np.sin(x * 38 + k) + (y - h.at[:, 1].min()) * 0, .0011) * ramp(.055, .03, np.abs(np.arctan2(x, -(y - .0))) * .02) * (n[:, 1] < .1); ht -= w * (1.0e-4 + 2.2e-4 * age) ; lineup = np.maximum(lineup, .5 * w * (.3 + age))
    lg -= np.clip(lineup, 0, 1.2)[:, None] * np.array((.10, .13, .13)) + (pore * .05 * own)[:, None]
    # --- shaved beard, stubble, brows: single hairs
    s.jaw_zone = jaw_zone
    tone = R.to_linear(TONE); lin = tone * np.exp(np.clip(lg, -3.4, .5))
    skin_only = (1 - scalp) * (1 - lips) * head * (1 - socket)
    k = np.log(np.maximum(lin, 1e-4) / tone)[skin_only > .6].mean(0); lin = lin * np.exp(-k * .8)      # the mean is TONE
    if not look.get('man'):      # no beard shadow on women and children: what the photographs and skins bring along at jaw and upper lip is lifted to the tone of the cheek
        w_ = np.clip((1 - lips) * (1 - scalp), 0, 1)[:, None]; I_ = full(s, lin * w_); W_ = full(s, np.repeat(w_, 3, 1)); low = np.stack([R.blur(I_[..., c], 26)[s.mask] / np.maximum(R.blur(W_[..., c], 26)[s.mask], 1e-3) for c in range(3)], 1)
        goal = np.median(low[(cheek > .5) & (jaw_zone < .1)], 0); lin = lin * (1 + (np.clip(goal / np.maximum(low, 1e-4), 1, 1.45) - 1) * jaw_zone[:, None])
    img = full(s, lin); s.lin = R.fill(img, s.mask)
    s.ht = ht; s.fields = dict(lips=lips, ears=ears, scalp=scalp, nose=nose, wing=wing, cheek=cheek, fore=fore, socket=socket, under=under, around=around, pore=pore, lineup=lineup, jaw=jaw_zone, lid=lid, head=head)
    s.m = m; s.look = look
    # --- roughness and thinness
    ro = .50 + .05 * R.noise(p, .012, seed + 71, 2) + .05 * R.noise(p, .0016, seed + 72) + .08 - .06 * nose - .03 * fore - .05 * wing - .01 * cheek + .05 * pore - .04 * lips + .05 * around + .05 * (1 - head) - .04 * lid
    s.rough = np.clip(ro - look.get('oily', .5) * .04 * (nose + fore) - .03 * gloss + .30 * ramp(-.7, -1.6, pic.mean(1)), .28, .85)
    thin = .12 + .8 * ears + .45 * wing + .3 * nose + .35 * lips + .1 * cheek - .08 * fore
    s.thin = np.clip(thin, .04, 1)
    return s

def soft_group(h, s, name):
    """A group of the base mesh as a soft mask on the texels: carried by the smooth surface."""
    import bpy, face as F
    g = h.groups[name].astype(float); used = sorted({i for f in s.faces for i in f})
    key = '_soft'
    if not hasattr(s, key):
        # Weights from the high mesh's points to the coarse ones: the group is subdivided as if it were a coordinate.
        s._soft = {}
        allg = np.zeros((len(h.at), 3)); 
        for k, nme in enumerate(('lips', 'ears', 'scalp')): allg[:, k] = h.groups[nme]
        me = F.subdivided(allg, s.faces, [to_uv(u) for u in s.new], 2); a = np.zeros(len(me.vertices) * 3); me.vertices.foreach_get('co', a); a = a.reshape(-1, 3); bpy.data.meshes.remove(me)
        hi = s.high; hi.calc_loop_triangles(); tl = np.zeros(len(hi.loop_triangles) * 3, int); hi.loop_triangles.foreach_get('loops', tl); lv = np.zeros(len(hi.loops), int); hi.loops.foreach_get('vertex_index', lv)
        u1 = np.zeros(len(hi.loops) * 2); hi.uv_layers['uv'].data.foreach_get('uv', u1); u1 = u1.reshape(-1, 2)
        _, v = R.triangles(np.stack([u1[:, 0] * SIZE, (1 - u1[:, 1]) * SIZE], 1), tl.reshape(-1, 3), (SIZE, SIZE), {'g': a[lv]})
        for k, nme in enumerate(('lips', 'ears', 'scalp')): s._soft[nme] = np.clip(v['g'][s.mask][:, k], 0, 1)
    return s._soft[name]

def normal_map(s, low, scale=1.0):
    """The smooth surface with its height, seen from the low mesh `low` (triangulated, UV layer 'uv', smooth normals): tangent space, OpenGL."""
    P = full(s, s.p); N = full(s, s.n); H = full(s, s.ht * scale)
    P = R.fill(P, s.mask, 3); N = R.fill(N, s.mask, 3); H = R.fill(H, s.mask, 3)
    Q = P + N * H[..., None]
    dx = np.roll(Q, -1, 1) - np.roll(Q, 1, 1); dy = np.roll(Q, -1, 0) - np.roll(Q, 1, 0)
    no = np.cross(dx, dy); L = np.linalg.norm(no, axis=2, keepdims=True); no = no / np.maximum(L, 1e-12); no *= np.sign((no * N).sum(2, keepdims=True)) ; no = np.where(L > 1e-12, no, N)
    # Low mesh frame.
    low.calc_tangents(uvmap='uv'); lt = np.zeros(len(low.loop_triangles) * 3, int); low.loop_triangles.foreach_get('loops', lt) if len(low.loop_triangles) else None
    if not len(low.loop_triangles): low.calc_loop_triangles(); lt = np.zeros(len(low.loop_triangles) * 3, int); low.loop_triangles.foreach_get('loops', lt)
    L_ = len(low.loops); t = np.zeros(L_ * 3); low.loops.foreach_get('tangent', t); nn = np.zeros(L_ * 3); low.loops.foreach_get('normal', nn); sg = np.zeros(L_); low.loops.foreach_get('bitangent_sign', sg)
    u = np.zeros(L_ * 2); low.uv_layers['uv'].data.foreach_get('uv', u); u = u.reshape(-1, 2)
    m2, v = R.triangles(np.stack([u[:, 0] * SIZE, (1 - u[:, 1]) * SIZE], 1), lt.reshape(-1, 3), (SIZE, SIZE), {'t': t.reshape(-1, 3), 'n': nn.reshape(-1, 3), 's': sg})
    ok = s.mask & m2; T = v['t']; NN = v['n']; NN = NN / np.maximum(np.linalg.norm(NN, axis=2, keepdims=True), 1e-6); B = np.cross(NN, T) * np.sign(v['s'])
    out = np.stack([(no * T).sum(2), (no * B).sum(2), (no * NN).sum(2)], 2); out /= np.maximum(np.linalg.norm(out, axis=2, keepdims=True), 1e-6)
    if hasattr(s, 'fine_n'): f_ = full(s, s.fine_n) * .8; out[..., :2] += f_ * out[..., 2:]; out /= np.linalg.norm(out, axis=2, keepdims=True)
    out[..., 2] = np.maximum(out[..., 2], .05); flat = np.zeros_like(out); flat[..., 2] = 1; out = np.where(ok[..., None], out, flat)
    return R.fill(out, ok, 24), ok
