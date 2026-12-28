"""The buildings' measured heights (docs/open-trackside-data.md): Google's Open Buildings 2.5D Temporal, 2023, CC BY 4.0.

  <64-bit python 3.13> tools/maps/open_trackside_heights.py list|fetch|check|known --data=<open-map folder> [--python=<folder>] [--reach=500] [--big=350]

  list    how many bytes the blocks hold that would be fetched, read from the files' own headers
  fetch   gets them into <data>/heights: two bands (height, building presence) of every 512-pixel block with a
          building of <data>/clip in it that stands within --reach of a line, or is big (--big, m2) and within 1,500 m
  check   every block is there, and samples of them are what the source has
  known   compares the heights with the floors OpenStreetMap knows (building:levels)

The files are 12.5 km squares of half-metre pixels, 25,000 x 25,000, tiled by 512 and compressed; the true
sharpness is about 4 m. A block that cannot be read stops the run and is never written as height 0.
"""
import glob, json, os, random, sys, time, urllib.request, zlib
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import open_trackside_sources as S
import numpy as np
import rasterio
import shapely
from pyproj import Transformer
from rasterio.windows import Window

BUCKET = 'https://storage.googleapis.com/open-buildings-temporal-data/'
MANIFESTS = ['v1/manifests/3b_EPSG_32643_2023_06_30.json', 'v1/manifests/3b_EPSG_32644_2023_06_30.json']
HOME = S.DATA + '/heights'
REACH = float(S.ARGS.get('reach', 500))     # every building this near a line,
FAR, BIG = 1500.0, float(S.ARGS.get('big', 350))  # and to 1,500 m those of so many square metres
LIMIT = 8e9                         # bytes the user allowed (27 December 2026)
BLOCK, SIDE = 512, 25000
HEIGHT, PRESENCE = 2, 3             # bands
NOT = 255                           # in the copies: the source has no value here
ENV = dict(GDAL_DISABLE_READDIR_ON_OPEN='EMPTY_DIR', GDAL_INGESTED_BYTES_AT_OPEN='393216', GDAL_HTTP_MAX_RETRY='6', GDAL_HTTP_RETRY_DELAY='2',
           GDAL_HTTP_MERGE_CONSECUTIVE_RANGES='YES', CPL_VSIL_CURL_CHUNK_SIZE='65536', CPL_VSIL_CURL_CACHE_SIZE='16000000')


def files():
    """Every file of our two map zones: {name: (crs, left, top)}, from the manifests."""
    out = {}
    for m in MANIFESTS:
        path = f'{HOME}/{os.path.basename(m)}'
        if not os.path.exists(path):
            with urllib.request.urlopen(BUCKET + m) as r:
                b = r.read()
            with open(path + '.part', 'wb') as f:
                f.write(b)
            os.replace(path + '.part', path)
        d = S.load(path)
        root = d['uriPrefix'].split('open-buildings-temporal-data/')[1]
        for t in d['tilesets']:
            for s in t['sources']:
                a = s['affineTransform']
                assert (s['dimensions']['width'], a['scaleX'], a['scaleY']) == (SIDE, .5, -.5)
                for u in s['uris']:
                    out[root + u] = (t['crs'], a['translateX'], a['translateY'])
    return out


def buildings():
    """Middles (lat, lon) of the buildings within REACH of a line."""
    lat, lon, area = [], [], []
    for f in sorted(glob.glob(S.DATA + '/clip/*.csv')):
        with open(f, encoding='utf-8') as h:
            for line in h:
                p = line.split(',', 3)
                lat.append(float(p[0]))
                lon.append(float(p[1]))
                area.append(float(p[2]))
    lat, lon = np.array(lat), np.array(lon)
    e, n = S.to_m.transform(lon, lat)
    lines = shapely.STRtree([shapely.LineString(a.coarse.coords[i:i + 2]) for a in S.axes() for i in range(len(a.coarse.coords) - 1)])
    p = shapely.points(e - S.ORIGIN[0], S.ORIGIN[1] - n)
    big = np.flatnonzero(np.array(area) >= BIG)
    keep = np.union1d(lines.query(p, predicate='dwithin', distance=REACH)[0], big[lines.query(p[big], predicate='dwithin', distance=FAR)[0]])
    return lat[keep], lon[keep]


def wanted():
    """{file: [(column, row) of a block, ...]}: every block a building's middle lies in or within 12 m of."""
    lat, lon = buildings()
    F = files()
    out = {}
    for crs in sorted({v[0] for v in F.values()}):
        e, n = Transformer.from_crs('EPSG:4326', crs, always_xy=True).transform(lon, lat)
        km = np.unique(np.stack([e // 1000, n // 1000], 1), axis=0) * 1000
        for name, (c, left, top) in F.items():
            if c != crs or not ((km[:, 0] > left - 1100) & (km[:, 0] < left + 12600) & (km[:, 1] < top + 100) & (km[:, 1] > top - 13600)).any():
                continue
            x, y = (e - left) * 2, (top - n) * 2
            m = (x > -24) & (y > -24) & (x < SIDE + 24) & (y < SIDE + 24)
            if not m.any():
                continue
            x, y, blocks = x[m], y[m], set()
            for dx in (-24, 24):
                for dy in (-24, 24):
                    blocks |= set(zip((np.clip(x + dx, 0, SIDE - 1) // BLOCK).astype(int).tolist(), (np.clip(y + dy, 0, SIDE - 1) // BLOCK).astype(int).tolist()))
            out[name] = sorted(blocks)
    print('%d buildings within %.0f m of a line or big, %d files, %d blocks' % (len(lat), REACH, len(out), sum(map(len, out.values()))), flush=True)
    return out


def weigh(job):
    """Bytes the wanted blocks of one file hold in the source, from its header."""
    name, blocks = job
    with rasterio.Env(**ENV), rasterio.open('/vsicurl/' + BUCKET + name) as s:
        return sum(int(s.get_tag_item('BLOCK_SIZE_%d_%d' % b, 'TIFF', bidx=k) or 0) for b in blocks for k in (HEIGHT, PRESENCE))


def place(name):
    return f"{HOME}/{name.split('/')[2][:5]}_{os.path.basename(name)[5:-4]}"


def window(b, n=1):
    x, y = b[0] * BLOCK, b[1] * BLOCK
    return Window(x, y, min(n * BLOCK, SIDE - x), min(BLOCK, SIDE - y))


def packed(a):
    """Height in steps of 0.25 m and presence in steps of 1/200, a byte each; NOT where the source has nothing."""
    h, p = a
    bad = ~np.isfinite(h) | ~np.isfinite(p) | (h < -50) | (p < -50)
    h = np.where(bad, NOT, np.clip(np.round(h * 4), 0, 254))
    return np.stack([h, np.where(bad, NOT, np.clip(np.round(p * 200), 0, 254))]).astype(np.uint8)


def asked(name, first, last):
    """Bytes first..last of a file in the bucket, all of them or an error."""
    for go in range(6):
        try:
            q = urllib.request.Request(BUCKET + name, headers={'Range': 'bytes=%d-%d' % (first, last), 'User-Agent': 'open-trackside'})
            with urllib.request.urlopen(q, timeout=60) as r:
                b = r.read()
                if r.status == 206 and len(b) == last - first + 1:
                    return b
        except OSError:
            pass
        time.sleep(1 + 2 * go)
    raise RuntimeError('could not read %s, bytes %d-%d' % (name, first, last))


def unpack(b):
    """One block of the file: deflate, then the floating point predictor (TIFF 3), 512 x 512 float32."""
    a = np.cumsum(np.frombuffer(zlib.decompress(b), np.uint8).reshape(BLOCK, BLOCK * 4), axis=1, dtype=np.uint8).reshape(BLOCK, 4, BLOCK)
    return a.transpose(0, 2, 1).copy().view('>f4')[:, :, 0].astype(np.float32)


def fetch_one(job):
    """The blocks of one file the copy has not got. The list of blocks is written last, when every read went well."""
    name, want = job
    path = place(name)
    have = set(map(tuple, S.load(path + '.json')['blocks'])) if os.path.exists(path + '.json') and os.path.exists(path + '.tif') else set()
    missing = [b for b in sorted(want, key=lambda b: (b[1], b[0])) if b not in have]
    if missing:
        with rasterio.Env(**ENV), rasterio.open('/vsicurl/' + BUCKET + name) as s:
            if (s.width, s.height, s.descriptions[1:]) != (SIDE, SIDE, ('building_height', 'building_presence')):
                raise SystemExit('another layout than expected: ' + name)
            shape = dict(driver='GTiff', dtype='uint8', width=SIDE, height=SIDE, count=2, crs=s.crs, transform=s.transform, nodata=NOT,
                         tiled=True, blockxsize=BLOCK, blockysize=BLOCK, compress='deflate', SPARSE_OK='TRUE')
            with rasterio.open(path + '.part.tif', 'w', **shape) as o:
                if have:
                    with rasterio.open(path + '.tif') as old:
                        for b in sorted(have):
                            o.write(old.read(window=window(b)), window=window(b))
                # Exactly the blocks' own bytes, neighbours in one request.
                spans = []
                for k in (HEIGHT, PRESENCE):
                    for b in missing:
                        size = int(s.get_tag_item('BLOCK_SIZE_%d_%d' % b, 'TIFF', bidx=k) or 0)
                        if size:
                            spans.append((int(s.get_tag_item('BLOCK_OFFSET_%d_%d' % b, 'TIFF', bidx=k)), size, k, b))
                spans.sort()
                got, run = {}, []
                for v in spans + [None]:
                    if run and (v is None or v[0] - run[-1][0] - run[-1][1] > 4096 or v[0] + v[1] - run[0][0] > 4 << 20):
                        raw = asked(name, run[0][0], run[-1][0] + run[-1][1] - 1)
                        for at, size, k, b in run:
                            got[k, b] = unpack(raw[at - run[0][0]:at - run[0][0] + size])
                        run = []
                    run.append(v)
                void = np.full((BLOCK, BLOCK), -99, np.float32) # a block the source itself says is empty
                for b in missing:
                    w = window(b)
                    o.write(packed(np.stack([got.get((k, b), void) for k in (HEIGHT, PRESENCE)]))[:, :w.height, :w.width], window=w)
        os.replace(path + '.part.tif', path + '.tif')
        with open(path + '.json', 'w', encoding='utf-8') as f:
            json.dump(dict(source=BUCKET + name, blocks=sorted(have | set(want))), f, separators=(',', ':'))
    return '%s: %d blocks, %d new' % (os.path.basename(path), len(have | set(want)), len(missing))


def check_one(job):
    name, want = job
    path = place(name)
    have = set(map(tuple, S.load(path + '.json')['blocks'])) if os.path.exists(path + '.json') else set()
    lost = [b for b in want if b not in have]
    if lost:
        return name + ' MISSING %d blocks' % len(lost), False
    with rasterio.Env(**ENV), rasterio.open('/vsicurl/' + BUCKET + name) as s, rasterio.open(path + '.tif') as mine:
        void = [b for b in want if (mine.read(1, window=window(b)) == NOT).all()]
        rest = [b for b in want if b not in set(void)]
        for b in void + random.Random(name).sample(rest, min(int(S.ARGS.get('sample', 4)), len(rest))):
            if not np.array_equal(packed(s.read([HEIGHT, PRESENCE], window=window(b))), mine.read(window=window(b))):
                return name + ' DIFFERS at block %s' % (b,), False
    return '%s: %d blocks, %d of them empty in the source too' % (os.path.basename(path), len(want), len(void)), True


class Heights:
    """The fetched heights as grids of 1 m on the game's own ground."""

    def __init__(self):
        self.files = {k: v for k, v in files().items() if os.path.exists(place(k) + '.json')}
        self.open, self.blocks = {}, {}

    def grid(self, x0, y0, nx, ny):
        """(height in m, presence 0-1) of nx x ny points a metre apart from (x0, y0); NaN where not fetched or not known."""
        H, P = np.full(nx * ny, np.nan, np.float32), np.full(nx * ny, np.nan, np.float32)
        gx, gy = np.meshgrid(np.arange(nx) + x0 + .5, np.arange(ny) + y0 + .5)
        e, n = gx.ravel() + S.ORIGIN[0], S.ORIGIN[1] - gy.ravel()
        for crs in sorted({v[0] for v in self.files.values()}):
            E, N = (e, n) if crs == 'EPSG:32643' else Transformer.from_crs('EPSG:32643', crs, always_xy=True).transform(e, n)
            for name, (c, left, top) in self.files.items():
                if c != crs or E.max() < left or E.min() > left + SIDE / 2 or N.min() > top or N.max() < top - SIDE / 2:
                    continue
                col, row = np.floor((E - left) * 2).astype(int), np.floor((top - N) * 2).astype(int)
                m = np.flatnonzero((col >= 0) & (row >= 0) & (col < SIDE) & (row < SIDE) & np.isnan(H))
                if not len(m):
                    continue
                if name not in self.open:
                    self.open[name] = rasterio.open(place(name) + '.tif')
                    have = np.zeros((SIDE // BLOCK + 1, SIDE // BLOCK + 1), bool)
                    b = np.array(S.load(place(name) + '.json')['blocks'])
                    have[b[:, 1], b[:, 0]] = True
                    self.blocks[name] = have
                m = m[self.blocks[name][row[m] // BLOCK, col[m] // BLOCK]]
                if not len(m):
                    continue
                c0, r0 = col[m].min(), row[m].min()
                a = self.open[name].read(window=Window(c0, r0, col[m].max() - c0 + 1, row[m].max() - r0 + 1))[:, row[m] - r0, col[m] - c0]
                ok = a[0] != NOT
                H[m[ok]], P[m[ok]] = a[0][ok] / 4, a[1][ok] / 200
        return H.reshape(ny, nx), P.reshape(ny, nx)


def measure(poly, H, P, x0, y0, q=80, least=.35):
    """A roof's height in metres inside an outline, 0 where the data does not know it. The edges are blurred over about
    4 m, so it is a high percentile of what lies a metre inside; points that are hardly a building do not count."""
    inner = poly.buffer(-1.0)
    if inner.is_empty or inner.area < 8:
        inner = poly
    a, b, c, d = inner.bounds
    i0, j0, i1, j1 = max(0, int(a - x0)), max(0, int(b - y0)), min(H.shape[1], int(c - x0) + 1), min(H.shape[0], int(d - y0) + 1)
    if i1 <= i0 or j1 <= j0:
        return 0.0
    gx, gy = np.meshgrid(np.arange(i0, i1) + x0 + .5, np.arange(j0, j1) + y0 + .5)
    h, p = H[j0:j1, i0:i1], P[j0:j1, i0:i1]
    m = shapely.contains_xy(inner, gx, gy)
    known = m & np.isfinite(h)
    n = known.sum()
    if n < 4 or n < .6 * m.sum():
        return 0.0
    m = known & (p >= least)
    if m.sum() < max(4, .5 * n):
        return 0.0
    return float(np.percentile(h[m], q))


def mapped():
    """The OpenStreetMap buildings of our map tiles that say how many floors they have: [(outline, floors)]."""
    import open_trackside as T
    out, seen = [], set()
    near, far = S.tiles(S.axes())
    for key in sorted(near | far):
        path = T.tile_path(key)
        if not path:
            continue
        t = S.load(path)
        ox, oy = t['origin']
        for f in t['features']:
            v = str(f.get('tags', {}).get('building:levels', '')).strip()
            if f['kind'] != 'building' or f['id'] in seen or not v.replace('.', '', 1).isdigit() or float(v) < 1:
                continue
            seen.add(f['id'])
            for q in T.polygons(f['geometry']):
                if len(q[0]) > 3:
                    p = shapely.Polygon([(ox + u[0], oy + u[1]) for u in q[0]]).buffer(0)
                    if p.geom_type == 'Polygon' and p.area > 12:
                        out.append((p, float(v)))
    return out


def known():
    """How well heights and known floors agree, for several percentiles and by size of the footprint."""
    G, rows = Heights(), []
    M = mapped()
    for p, floors in M:
        a, b, c, d = [int(v) for v in p.bounds]
        H, P = G.grid(a - 2, b - 2, c - a + 5, d - b + 5)
        rows.append([floors, p.area, p.centroid.x, p.centroid.y] + [measure(p, H, P, a - 2, b - 2, q) for q in (50, 70, 80, 90)])
    r = np.array(rows)
    print('%d mapped buildings with floors, %d of them with a height' % (len(r), (r[:, 6] > 0).sum()))
    np.save(HOME + '/known.npy', r)
    r = r[r[:, 6] > 0]
    for k, q in enumerate((50, 70, 80, 90)):
        A = np.stack([r[:, 4 + k], np.ones(len(r))], 1)
        slope = np.linalg.lstsq(A, r[:, 0], rcond=None)[0]
        for name, f in (('(h - 0.8) / 3', (r[:, 4 + k] - .8) / 3), ('h / 3.1', r[:, 4 + k] / 3.1), ('best line, floors = %.3f h %+.2f' % tuple(slope), A @ slope)):
            e = np.maximum(1, np.round(f)) - r[:, 0]
            print('percentile %d, %-36s mean error %+.2f, mean absolute %.2f, exact %2.0f %%, within one %2.0f %%' % (q, name, e.mean(), abs(e).mean(), 100 * (e == 0).mean(), 100 * (abs(e) <= 1).mean()))
    for lo, hi in ((12, 45), (45, 80), (80, 130), (130, 200), (200, 400), (400, 1000), (1000, 1e9)):
        m = (r[:, 1] >= lo) & (r[:, 1] < hi)
        if m.any():
            e = np.maximum(1, np.round((r[m, 6] - .8) / 3)) - r[m, 0]
            print('%5d - %5.0f m2: %4d, floors known %.1f, measured %.1f m, mean error %+.2f, mean absolute %.2f, within one %2.0f %%' % (lo, min(hi, 9999), m.sum(), r[m, 0].mean(), r[m, 6].mean(), e.mean(), abs(e).mean(), 100 * (abs(e) <= 1).mean()))
    for n in range(1, 16):
        m = r[:, 0] == n
        if m.any():
            print('%2d floors: %4d buildings, height p25/50/75 %s m' % (n, m.sum(), np.percentile(r[m, 6], [25, 50, 75]).round(1)))


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else ''
    os.makedirs(HOME, exist_ok=True)
    if what not in ('list', 'fetch', 'check', 'known'):
        raise SystemExit(__doc__)
    if what == 'known':
        return known()
    want = wanted()
    if what == 'list':
        with ThreadPoolExecutor(12) as pool:
            sizes = list(pool.map(weigh, want.items()))
        print('%.2f GB in the blocks, and about %.0f MB of headers' % (sum(sizes) / 1e9, len(want) * .4))
    elif what == 'fetch':
        with ThreadPoolExecutor(12) as pool:
            total = sum(pool.map(weigh, want.items()))
            print('%.2f GB' % (total / 1e9), flush=True)
            if total > LIMIT:
                raise SystemExit('more than was allowed; a smaller --reach= takes less')
            for r in pool.map(fetch_one, want.items()):
                print(r, flush=True)
    elif what == 'check':
        with ThreadPoolExecutor(12) as pool:
            good = True
            for text, ok in pool.map(check_one, want.items()):
                print(text, flush=True)
                good &= ok
        print('ALL GOOD' if good else 'NOT GOOD')
        sys.exit(0 if good else 1)


if __name__ == '__main__':
    main()
