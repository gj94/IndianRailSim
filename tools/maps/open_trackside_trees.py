"""Single trees out of the canopy height map, and what kind each most likely is
(docs/open-trackside-data.md, "The kind of tree"). Used by tools/maps/open_trackside.py.

What is evidence and what is a guess: the height, the crown and the place of a tree are measured, and
so is a closed coconut grove (Descals and others, 2023, 20 m). Everything else about the kind is
inferred: from the shape of the canopy (a rubber holding is one even roof without houses), from the
map (roads, water, sea, woods) and from what grows in that country (Country below).
"""
import json, math, os, zlib
import numpy as np
import rasterio
import shapely
from rasterio.windows import Window
from open_trackside_sources import DATA, ROOT, ORIGIN, COCONUT_FILE, to_ll, load

# The kinds, one byte each; game/open_trackside.gd KINDS says which model stands for which.
(ANY, COCONUT, ARECA, PALMYRA, BANANA, JACKFRUIT, MANGO, RUBBER, TEAK, NEEM, THORN, RAIN_TREE, TAMARIND, CASUARINA, BAMBOO,
 GARDEN, SHRUB, FOREST, BANYAN, MANGROVE, CASHEW) = range(21)
NAMES = ('any', 'coconut', 'areca', 'palmyra', 'banana', 'jackfruit', 'mango', 'rubber', 'teak', 'neem', 'thorn', 'rain tree', 'tamarind',
         'casuarina', 'bamboo', 'garden', 'shrub', 'forest', 'banyan', 'mangrove', 'cashew')
# The setting of a 32 m cell, for the tiles farther out that carry no single trees.
SETTINGS = ('garden', 'rubber', 'teak', 'forest', 'dry forest', 'dry country', 'coconut farm')


def blur(a, sigma):
    r = int(3 * sigma + .5)
    k = np.exp(-.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    p = np.pad(a, r, mode='edge')
    p = sum(k[i] * p[:, i:i + a.shape[1]] for i in range(2 * r + 1))
    return sum(k[i] * p[i:i + a.shape[0], :] for i in range(2 * r + 1))


def find_trees(H):
    """Crowns of a 1 m canopy height grid: x, y (m, grid), height, crown radius, how far the top
    stands over the canopy 4 m round it. Highest first, each crown keeps its own ground; then
    what canopy is left uncovered gets a tree of its own height, so cover follows the map."""
    S = blur(H, .7)
    around = blur(H, 3.2)
    ny, nx = S.shape
    # local maxima in 3 x 3
    P = np.pad(S, 1, mode='constant')
    top = S > 2.4
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dx or dy:
                top &= S >= P[1 + dy:1 + dy + ny, 1 + dx:1 + dx + nx]
    ys, xs = np.nonzero(top)
    order = np.argsort(-S[ys, xs])
    taken = np.zeros((ny, nx), bool)
    yy, xx = np.mgrid[-7:8, -7:8]
    rr = np.hypot(xx, yy)
    out = []

    def claim(y, x, radius):
        y0, y1, x0, x1 = max(0, y - 7), min(ny, y + 8), max(0, x - 7), min(nx, x + 8)
        taken[y0:y1, x0:x1] |= rr[y0 - y + 7:y1 - y + 7, x0 - x + 7:x1 - x + 7] <= radius

    def add(y, x):
        h = float(S[y, x])
        # Neighbouring stems of a grown garden stand 5 to 6 m apart, a hedge's 2 to 3 m.
        claim(y, x, min(6.4, max(2.0, .34 * h + 1.5)))
        out.append((y, x))

    for k in order:
        if not taken[ys[k], xs[k]]:
            add(ys[k], xs[k])
    left = (S > 3.0) & ~taken
    ys, xs = np.nonzero(left)
    pick = np.argsort([hash_xy(x, y, 9) for x, y in zip(xs, ys)]) if len(xs) else []
    for k in pick:
        if not taken[ys[k], xs[k]]:
            add(ys[k], xs[k])
    if not out:
        return np.zeros((0, 5))
    ys, xs = np.array(out).T
    h = S[ys, xs]
    # Crown radius: how far the canopy stays over 60 % of the top, mean of eight ways.
    total = np.zeros(len(h))
    for a in range(8):
        going = np.ones(len(h), bool)
        reach = np.full(len(h), 7.0)
        for r in range(1, 7):
            v = np.round(ys + math.sin(a * math.pi / 4) * r).astype(int)
            u = np.round(xs + math.cos(a * math.pi / 4) * r).astype(int)
            low = (v < 0) | (u < 0) | (v >= ny) | (u >= nx)
            low |= S[np.clip(v, 0, ny - 1), np.clip(u, 0, nx - 1)] < .6 * h
            stop = going & low
            reach[stop] = r
            going &= ~low
        total += reach - .5
    jx = np.array([hash_xy(x, y, 3) for x, y in zip(xs, ys)]) - .5
    jy = np.array([hash_xy(x, y, 5) for x, y in zip(xs, ys)]) - .5
    # The smoothing takes a little off a lone top.
    return np.stack([xs + .5 + jx * .8, ys + .5 + jy * .8, np.maximum(h, H[ys, xs]), total / 8, h - around[ys, xs]], 1)


def hash_xy(x, y, salt):
    v = (int(x) * 73856093 ^ int(y) * 19349663 ^ salt * 83492791) & 0xffffffff
    v = (v ^ (v >> 13)) * 1274126177 & 0xffffffff
    return ((v ^ (v >> 16)) & 0xffff) / 65536.0


# ---------------------------------------------------------------- the country a place lies in

def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def band(x, a, b, c, d):
    return smooth(a, b, x) * (1 - smooth(c, d, x))


class Country:
    """What grows where, by the line and the kilometre along it: the same regions as
    game/scenery_regions.gd and game/land_scenery.gd."""
    EXTENSION = ('dindigul', 'nagercoil_bypass', 'karur', 'manamadurai', 'tuticorin', 'tiruchendur', 'tenkasi', 'pollachi', 'podanur')

    def __init__(self, axes):
        self.axes = axes
        t = load(ROOT + '/data/terrain/tamil_nadu.json')
        self.tamil = shapely.unary_union([shapely.Polygon(r).buffer(0) for r in t['rings']]).difference(
            shapely.unary_union([shapely.Polygon(r).buffer(0) for r in t['holes']] or [shapely.Polygon()]))
        shapely.prepare(self.tamil)
        self.forests = [dict(s, name={'main': 'palakkad'}.get(s['axis'], s['axis'].replace('split', 'palakkad_leg')))
                        for s in load(ROOT + '/data/routes/kerala_palakkad/ghat.json')['forest_stretches']]
        self.elevation = {}

    def height(self, x, z):
        """The game's 32 m ground (SRTM), metres."""
        x, z = np.asarray(x, float), np.asarray(z, float)
        out = np.zeros(x.shape)
        kx, kz = np.floor(x / 4096).astype(int), np.floor(z / 4096).astype(int)
        for key in set(zip(kx.ravel().tolist(), kz.ravel().tolist())):
            if key not in self.elevation:
                self.elevation[key] = None
                for root in ('coast', 'inland', 'north', 'palakkad', 'nilambur', 'guruvayur', 'dindigul', 'pollachi'):
                    p = f'{ROOT}/data/routes/kerala_{root}/elevation/{key[0]}_{key[1]}.bin'
                    if os.path.exists(p):
                        self.elevation[key] = np.fromfile(p, '<i2', offset=4).reshape(129, 129) * .1
                        break
            g = self.elevation[key]
            if g is None:
                continue
            m = (kx == key[0]) & (kz == key[1])
            u, v = (x[m] - key[0] * 4096) / 32, (z[m] - key[1] * 4096) / 32
            i, j = np.minimum(u.astype(int), 127), np.minimum(v.astype(int), 127)
            fu, fv = u - i, v - j
            out[m] = (g[j, i] * (1 - fu) + g[j, i + 1] * fu) * (1 - fv) + (g[j + 1, i] * (1 - fu) + g[j + 1, i + 1] * fu) * fv
        return out

    def near(self, x, z):
        p = shapely.Point(x, z)
        out = []
        for a in self.axes:
            d = a.coarse.distance(p)
            if d < 4000:
                out.append((d, a, float(np.interp(a.coarse.project(p), [0, a.coarse.length], [a.chainage[0], a.chainage[-1]]))))
        return sorted(out, key=lambda q: q[0])

    def at(self, x, z):
        """dict: tamil, dry (0-1), palm (share of tall trees that are coconut outside the mapped
        groves), rubber, teak (0-1), forest ('' or its kind), wet."""
        near = self.near(x, z)
        tamil = bool(self.tamil.contains(shapely.Point(x, z)))
        up = float(self.height(np.array([x]), np.array([z]))[0])
        dry = rubber = teak = 0.0
        forest, farm = '', 1.0
        first = None
        for d, a, s in near:
            k = s / 1000
            lateral = 1 - smooth(3000, 4000, d)
            if a.name == 'palakkad' or a.name.startswith('palakkad_leg'):
                # A leg's own chainage starts inside the dry country.
                dry = max(dry, lateral * smooth(45, 74, k if a.name == 'palakkad' else 66))
            elif a.name.startswith('dindigul') or a.name == 'nagercoil_bypass':
                dry = max(dry, lateral * (smooth(6, 15, k) if a.name == 'dindigul' else (0.0 if a.name == 'nagercoil_bypass' or a.name.endswith('13') else 1.0)))
            elif a.name == 'pollachi':
                dry = max(dry, lateral * .8 * smooth(12, 34, k))
            elif a.name in self.EXTENSION:
                dry = max(dry, lateral)
            if first is None:
                first = a
                if a.name == 'dindigul':
                    farm = max(1 - smooth(9, 15, k), .55 * smooth(238, 244, k) * (1 - smooth(260, 268, k)))
                elif a.name == 'pollachi':
                    farm = 1 - .88 * smooth(72, 100, k)
                elif a.name in ('karur', 'manamadurai', 'tuticorin', 'tiruchendur', 'tenkasi') or a.name == 'dindigul_leg14':
                    farm = 0.0
                rubber = {'kottayam': max(.5 * band(k, 24, 29, 40, 46), band(k, 42, 47, 95, 104)),
                          'coast': max(band(k, 228, 234, 262, 270), .35 * band(k, 185, 200, 228, 234)),
                          'kozhikode': max(.55 * band(-k, 76, 80, 98, 104), .25 * band(-k, 18, 24, 60, 70)),
                          'nilambur': .55 * smooth(4, 14, k), 'palakkad': .35 * (1 - smooth(28, 40, k)), 'guruvayur': .1}.get(a.name, 0.0)
                teak = smooth(37, 46, k) if a.name == 'nilambur' else 0.0
            for f in self.forests:
                if f['name'] == a.name and d < 1800 and f['start'] - 200 < s < f['end'] + 200:
                    forest = f['kind']
        if tamil and not (first and first.name in ('coast', 'nagercoil_bypass', 'dindigul_leg13')):
            dry = max(dry, 0.0 if first is None else (smooth(6, 15, near[0][2] / 1000) if first.name == 'dindigul' else .85))
        wet = 1 - dry
        # On the sand of the coast most tall trees are palms; in the midland gardens under half.
        palm = wet * (.62 - .22 * smooth(12, 45, up)) + dry * (.05 + .35 * farm)
        rubber *= smooth(9, 22, up)
        return dict(tamil=tamil, dry=dry, palm=palm, farm=farm * dry, rubber=rubber, teak=teak, forest=forest, up=up)


class Groves:
    """The map of closed coconut canopy, asked for a grid at a time."""
    def __init__(self):
        path = f'{DATA}/coconut/{COCONUT_FILE}'
        import zipfile
        self.files = []
        with rasterio.Env(GDAL_DISABLE_READDIR_ON_OPEN='EMPTY_DIR'):
            for n in zipfile.ZipFile(path).namelist():
                if n.endswith('.tif') and '2020_44' in n:
                    s = rasterio.open('/vsizip/' + path + '/' + n)
                    if s.bounds.left < 78.7 and s.bounds.right > 75.2 and s.bounds.bottom < 12 and s.bounds.top > 7.8:
                        self.files.append(s)

    def grid(self, x0, z0, n, step):
        X, Z = np.meshgrid(x0 + (np.arange(n) + .5) * step, z0 + (np.arange(n) + .5) * step)
        lon, lat = to_ll.transform(X + ORIGIN[0], ORIGIN[1] - Z)
        out, known = np.zeros(X.shape, np.float32), np.zeros(X.shape, bool)
        for s in self.files:
            b = s.bounds
            m = (lon >= b.left) & (lon < b.right) & (lat > b.bottom) & (lat <= b.top)
            if not m.any():
                continue
            c, r = ((lon[m] - b.left) / s.res[0]).astype(int), ((b.top - lat[m]) / s.res[1]).astype(int)
            c, r = np.minimum(c, s.width - 1), np.minimum(r, s.height - 1)
            a = s.read(1, window=Window(c.min(), r.min(), c.max() - c.min() + 1, r.max() - r.min() + 1))
            out[m] = a[r - r.min(), c - c.min()] == 1
            known |= m
        if not known.all():
            raise SystemExit('the coconut map does not cover x %.0f z %.0f' % (x0, z0))
        return out


# ---------------------------------------------------------------- the kind

def noise(x, z, salt):
    """0..1 for each point, the same at every run and in every tile."""
    a = (np.floor(np.asarray(x) * 4).astype(np.int64) * 73856093) ^ (np.floor(np.asarray(z) * 4).astype(np.int64) * 19349663) ^ (salt * 83492791)
    a = (a & 0xffffffff).astype(np.uint64)
    a = ((a ^ (a >> np.uint64(13))) * np.uint64(1274126177)) & np.uint64(0xffffffff)
    a = ((a ^ (a >> np.uint64(15))) * np.uint64(2246822519)) & np.uint64(0xffffffff)
    return ((a ^ (a >> np.uint64(16))) & np.uint64(0xffff)).astype(float) / 65536.0


def patch(x, z, size, salt):
    """Smooth noise 0..1 over about `size` metres: gardens, holdings."""
    u, v = np.asarray(x) / size, np.asarray(z) / size
    i, j = np.floor(u), np.floor(v)
    fu, fv = u - i, v - j
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
    n = lambda a, b: noise(a, b, salt)
    return (n(i, j) * (1 - fu) + n(i + 1, j) * fu) * (1 - fv) + (n(i, j + 1) * (1 - fu) + n(i + 1, j + 1) * fu) * fv


def settings(land, cover, tall, rough, built, grove, up, mask, x, z):
    """The setting of every 8 m cell. land: Country.at(); cover, tall, rough: share, mean and spread
    of the canopy's height round the cell; built: share under roofs; grove: closed coconut near it."""
    out = np.zeros(cover.shape, np.uint8)
    if land['dry'] > .5:
        out[:] = 5
        if land['farm'] > .3:
            out[(grove > .25)] = 6
    # A rubber holding is one even roof: closed, of one height, no house in it. Which of such
    # stands is rubber the region decides, holding by holding (110 m).
    even = (cover > .82) & (rough < 2.6) & (tall > 8) & (tall < 23) & (built < .02) & (grove < .12)
    if land['rubber'] > .02:
        out[even & (patch(x, z, 110.0, 41) < land['rubber'] * 1.25)] = 1
    if land['teak'] > .02:
        out[(cover > .7) & (built < .02) & (tall > 9) & (patch(x, z, 160.0, 43) < land['teak'] * .7)] = 2
    wood = (mask == 3) & (cover > .4) & (built < .03)
    if land['forest'] == 'kerala_deciduous':
        out[built < .04] = 3
    elif land['forest'] == 'tn_dry_scrub':
        out[built < .04] = 4
    elif land['dry'] > .5:
        out[wood] = 4
    else:
        out[wood & (up > 55)] = 3
    return out


def kinds(land, setting, x, z, h, r, peak, grove, built, road, water, sea, up):
    """A kind for each tree. x, z absolute; h height, r crown radius, peak how far it stands over the
    canopy round it; grove, built 0-1 near it; road, water, sea metres to them; up ground height."""
    n = len(h)
    out = np.full(n, GARDEN, np.uint8)
    roll, lot, vary = noise(x, z, 11), noise(x, z, 23), noise(x, z, 37)
    garden = patch(x, z, 30.0, 19)
    dry = land['dry'] > noise(x, z, 3)
    small, low = h < 4.6, h < 8.0
    # ---- palms: a palm stands alone over its neighbours on a narrow crown; whole gardens are mostly
    # palms or mostly fruit trees. A mapped grove settles it.
    palm = np.where(dry, .05 + .35 * land['farm'], land['palm']) + (peak - 1.4) * .09 - (r - 5.5) * .10 + (garden - .5) * .55
    palm = np.clip(palm + np.where(h > 13, .10, 0) - np.where(h < 7, .12, 0), .04, .93)
    palm = np.maximum(palm, np.minimum(.94, grove * 1.5))
    is_palm = ~small & (roll < palm)
    # Areca grows in groups between the houses and in low wet plots, slender and even.
    is_areca = is_palm & ~dry & (h > 7) & (h < 19) & (r < 6.4) & (patch(x, z, 26.0, 29) > .70) & (grove < .5)
    out[is_palm] = COCONUT
    out[is_areca] = ARECA
    # ---- broadleaf of the wet country
    tree = ~small & ~is_palm
    wet = tree & ~dry
    k = np.full(n, JACKFRUIT, np.uint8)
    k[lot > .40] = MANGO
    k[lot > .66] = np.where(up > 12, FOREST, MANGO)[lot > .66]
    k[(lot > .80) & (up > 10)] = TEAK
    k[lot > .90] = TAMARIND
    k[(lot > .95) & (patch(x, z, 40.0, 53) > .6)] = BAMBOO
    k[(lot > .95) & (up < 6)] = RAIN_TREE
    k[(lot < .16) & (h < 10) & (up > 14)] = CASHEW
    k[low & (vary < .62)] = GARDEN
    k[(h < 6.2) & (vary < .30)] = BANANA
    k[(road < 14) & (r > 5.6) & (h > 11) & (lot < .55)] = RAIN_TREE
    k[(r > 6.3) & (h > 15) & (peak > 1.6) & (vary > .90)] = BANYAN
    k[(sea < 260) & (h > 7) & (peak > 1.0) & (lot > .45)] = CASUARINA
    k[(water < 9) & (up < 2.5) & (h < 8) & (lot < .5)] = MANGROVE
    out[wet] = k[wet]
    # ---- broadleaf of the dry country
    k = np.full(n, NEEM, np.uint8)
    k[(built < .02) & (vary < .68) & (h < 9.5)] = THORN
    k[(lot > .72) & (road < 16) & (h > 7)] = TAMARIND
    k[(lot > .93) & (h > 10) & (built > .02)] = RAIN_TREE
    k[(lot > .965) & (r > 5.5) & (h > 11)] = BANYAN
    # Palmyra: tall, narrow, alone in the open or in lines on field bunds.
    k[(h > 7.5) & (r < 4.6) & (peak > 2.2) & (built < .06) & (vary < .8 * (1 - .6 * land['farm']))] = PALMYRA
    out[tree & dry] = k[tree & dry]
    # ---- low growth
    k = np.full(n, SHRUB, np.uint8)
    k[lot < .62] = GARDEN
    k[lot < .40] = BANANA
    k[lot < .16] = COCONUT
    k[(water < 6) & (up < 2.5) & (vary < .6)] = MANGROVE
    out[small & ~dry] = k[small & ~dry]
    k = np.full(n, THORN, np.uint8)
    k[lot < .22] = SHRUB
    k[(built > .02) & (lot < .55)] = GARDEN
    k[(land['farm'] > .3) & (lot < .3)] = BANANA
    out[small & dry] = k[small & dry]
    # ---- woods and plantations
    m = setting == 1
    out[m & (h > 5)] = RUBBER
    m = setting == 2
    out[m & (h > 6)] = np.where(lot[m & (h > 6)] < .86, TEAK, FOREST)
    m = (setting == 3) & (h > 4.6)
    k = np.full(n, FOREST, np.uint8)
    k[lot < .34] = TEAK
    k[(lot > .84)] = BAMBOO
    out[m] = k[m]
    out[(setting == 3) & (h <= 4.6)] = SHRUB
    m = setting == 4
    k = np.full(n, THORN, np.uint8)
    k[(h > 7) & (lot > .45)] = NEEM
    k[(h > 7) & (lot > .72)] = FOREST
    k[(h > 7) & (lot > .90)] = TEAK
    out[m] = k[m]
    m = (setting == 6) & ~small
    out[m & (roll < .92)] = COCONUT
    return out


ROW, ALONG = 6.4, 3.4      # rubber: between rows and along one (game/land_scenery.gd)


def rubber_rows(H, cell_is_rubber, x0, z0):
    """Rubber stands in rows: planting points on a lattice turned holding by holding (110 m), where
    the canopy map has a roof. x, z in the grid of H (1 m), height, crown, peak, as find_trees()."""
    ny, nx = H.shape
    out = []
    i0, i1 = math.floor(x0 / 110), math.floor((x0 + nx) / 110)
    j0, j1 = math.floor(z0 / 110), math.floor((z0 + ny) / 110)
    S = blur(H, 1.5)
    for i in range(i0, i1 + 1):
        for j in range(j0, j1 + 1):
            a = float(noise(np.array([i]), np.array([j]), 47)[0]) * math.pi
            c, s = math.cos(a), math.sin(a)
            u, v = np.meshgrid(np.arange(-13, 14) * ROW, np.arange(-24, 25) * ALONG)
            X = (i + .5) * 110 + u * c - v * s - x0
            Z = (j + .5) * 110 + u * s + v * c - z0
            m = (X + x0 >= i * 110) & (X + x0 < (i + 1) * 110) & (Z + z0 >= j * 110) & (Z + z0 < (j + 1) * 110) & (X >= 0) & (Z >= 0) & (X < nx) & (Z < ny)
            X, Z = X[m], Z[m]
            if not len(X):
                continue
            ok = cell_is_rubber(X, Z)
            X, Z = X[ok], Z[ok]
            h = S[Z.astype(int), X.astype(int)]
            ok = h > 5
            if ok.any():
                n = int(ok.sum())
                out.append(np.stack([X[ok], Z[ok], h[ok], np.full(n, 2.6), np.full(n, .5)], 1))
    return np.concatenate(out) if out else np.zeros((0, 5))
