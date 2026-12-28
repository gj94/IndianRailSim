"""The downloads behind the real houses and trees (docs/open-trackside-data.md), and where the lines run.

  <64-bit python 3.13> tools/maps/open_trackside_sources.py list|fetch|check|clip --data=<open-map folder> [--python=<folder with numpy, rasterio, pyproj, shapely>]

  list    the files that cover the lines, with their sizes, and the total
  fetch   gets what is missing: whole building files, the coconut map, and of each canopy file only the
          512-pixel blocks within CANOPY_REACH of a line (written into a sparse copy of the same file)
  check   every block a line needs is in the copy, and is what the source has (see check_canopy())
  clip    the buildings near the lines, by squares of 8 x 8 tiles, for tools/maps/open_trackside.py

Every file comes from one of three places, all CC BY 4.0: BUILDINGS, CANOPY and COCONUT below.
"""
import glob, gzip, json, math, os, random, sys, urllib.request
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE)).replace('\\', '/')
ARGS = dict(a[2:].split('=', 1) if '=' in a else (a[2:], '1') for a in sys.argv[1:] if a.startswith('--'))
DATA = os.path.abspath(ARGS.get('data', 'E:/ClaudeWS/tg-data/open-map')).replace('\\', '/')
sys.path.insert(0, os.path.abspath(ARGS.get('python', ROOT + '/.local/open-data/python')))
import numpy as np
import rasterio
import shapely
from pyproj import Transformer
from rasterio.windows import Window
from shapely.geometry import LineString, box

BUILDINGS = 'https://storage.googleapis.com/open-buildings-data/v3/polygons_s2_level_6_gzip_no_header/%s_buildings.csv.gz'
CANOPY = 'https://dataforgood-fb-data.s3.amazonaws.com/forests/v2/global/dinov3_global_chm_v2_ml3/chm/%s.tif'
COCONUT = 'https://zenodo.org/api/records/8128183/files/GlobalCoconutLayer_2020_v1-2.zip/content'
COCONUT_FILE = 'GlobalCoconutLayer_2020_v1-2.zip'

ORIGIN = (642000.0, 1102000.0)      # EPSG:32643, z grows southward
TILE = 512
CORRIDOR = 220.0                    # game/railway_render_budget.gd CORRIDOR_WIDTH: tiles with houses and trees
LANDSCAPE = 1500.0                  # tiles that get the cover grid and the far houses
CANOPY_REACH = 2350.0               # LANDSCAPE, a tile's diagonal, and a margin
BLOCK = 512                         # pixels, the canopy files' own block
to_ll = Transformer.from_crs('EPSG:32643', 'EPSG:4326', always_xy=True)
to_m = Transformer.from_crs('EPSG:4326', 'EPSG:32643', always_xy=True)
to_web = Transformer.from_crs('EPSG:32643', 'EPSG:3857', always_xy=True)


def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


# ---------------------------------------------------------------- where the lines run

class Axis:
    """One line, or a split leg of one: its points (x, z), chainages (its own), stations and slot."""
    def __init__(self, name, slot, alignment, chainage, stations):
        a = np.array(alignment, float)
        self.name, self.slot, self.stations = name, slot, stations
        self.points, self.height, self.chainage = a[:, [0, -1]], a[:, 1], np.array(chainage, float)
        self.line = LineString(self.points[::2] if len(a) > 40 else self.points)
        self.coarse = self.line.simplify(1.5)     # for how far and which line, asked a million times


def axes():
    """Every line the map has, the split legs too."""
    base = ROOT + '/data/routes/kerala_coast/'
    r = load(base + 'route.json')
    out = [Axis('coast', 0, r['alignment'], r['chainage'], r['stations'])]
    slots = {'kottayam': 1, 'kozhikode': -1}
    for f in sorted(glob.glob(base + 'lines/*.json')):
        d = load(f)
        name = os.path.basename(f)[:-5]
        out.append(Axis(name, d.get('slot', slots.get(name)), d['alignment'], d['chainage'], d['stations']))
        for s in d.get('splits', []):
            out.append(Axis('%s_leg%d' % (name, s['slot']), s['slot'], s['alignment'], s['chainage'], []))
    return out


def pieces(lines):
    """The lines cut into short pieces in a search tree, and which line each piece is of."""
    out, whose = [], []
    for n, a in enumerate(lines):
        c = np.array(a.coarse.coords)
        for k in range(0, len(c) - 1, 8):
            out.append(LineString(c[k:k + 9]))
            whose.append(n)
    return shapely.STRtree(out), np.array(whose)


def tiles(lines):
    """Tiles with houses and trees, and those with cover and far houses only."""
    ask = set()
    reach = math.ceil(LANDSCAPE / TILE) + 1
    for a in lines:
        for i, j in set(map(tuple, (a.points[::20] // TILE).astype(int))):
            ask.update((int(i) + u, int(j) + v) for u in range(-reach, reach + 1) for v in range(-reach, reach + 1))
    ask = sorted(ask)
    k = np.array(ask)
    squares = shapely.box(k[:, 0] * TILE, k[:, 1] * TILE, (k[:, 0] + 1) * TILE, (k[:, 1] + 1) * TILE)
    tree, _ = pieces(lines)
    near = {ask[q] for q in tree.query(squares, predicate='dwithin', distance=CORRIDOR)[0]}
    return near, {ask[q] for q in tree.query(squares, predicate='dwithin', distance=LANDSCAPE)[0]} - near


# ---------------------------------------------------------------- which files those are

def s2_token(lat, lon, level):
    """The S2 cell a place lies in (Open Buildings names its files so)."""
    a, b = math.radians(lat), math.radians(lon)
    x, y, z = math.cos(a) * math.cos(b), math.cos(a) * math.sin(b), math.sin(a)
    m = max(range(3), key=lambda i: abs((x, y, z)[i]))
    f = m + (3 if (x, y, z)[m] < 0 else 0)
    u, v = [(y, z, x), (-x, z, y), (-x, -y, z), (z, y, x), (z, -x, y), (-y, -x, z)][f][:2]
    w = (x, y, z)[m]
    u, v = u / w, v / w
    st = lambda q: .5 * math.sqrt(1 + 3 * q) if q >= 0 else 1 - .5 * math.sqrt(1 - 3 * q)
    n = 1 << 30
    i, j = [min(n - 1, max(0, int(st(q) * n))) for q in (u, v)]
    P = [[0, 1, 3, 2], [0, 3, 1, 2], [2, 3, 1, 0], [2, 1, 3, 0]]
    O = [1, 0, 0, 3]
    o, cell = f & 1, f
    for k in range(29, 29 - level, -1):
        p = P[o][(((i >> k) & 1) << 1) | ((j >> k) & 1)]
        cell = (cell << 2) | p
        o ^= O[p]
    return f'{((cell << 1) | 1) << (60 - 2 * level):016x}'.rstrip('0')


def quadkey(lat, lon, z=10):
    n = 2 ** z
    x = int((lon + 180) / 360 * n)
    y = int((1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n)
    return ''.join(str(((x >> i) & 1) | (((y >> i) & 1) << 1)) for i in range(z - 1, -1, -1))


def around(lines, reach):
    for a in lines:
        P = a.points[::20]
        for r in (reach, reach * .5, 0):
            for k in range(8 if r else 1):
                q = P + [r * math.cos(k * math.pi / 4), r * math.sin(k * math.pi / 4)]
                lon, lat = to_ll.transform(q[:, 0] + ORIGIN[0], ORIGIN[1] - q[:, 1])
                yield from zip(lat, lon)


def building_files(lines):
    return sorted({s2_token(la, lo, 6) for la, lo in around(lines, LANDSCAPE + 724)})


def canopy_files(lines):
    return sorted({quadkey(la, lo) for la, lo in around(lines, CANOPY_REACH)})


def size(url):
    with urllib.request.urlopen(urllib.request.Request(url, method='HEAD', headers={'User-Agent': 'open-trackside'})) as r:
        return int(r.headers.get('Content-Length') or 0)


# ---------------------------------------------------------------- the canopy's blocks

def zone(lines):
    """Within CANOPY_REACH of a line, on the canopy files' own (web mercator) ground."""
    out = []
    for a in lines:
        x, y = to_web.transform(a.points[::5, 0] + ORIGIN[0], ORIGIN[1] - a.points[::5, 1])
        out.append(LineString(np.stack([x, y], 1)))
    z = shapely.unary_union(out).buffer(CANOPY_REACH / math.cos(math.radians(11.8)))
    shapely.prepare(z)
    return z


def wanted_blocks(s, area):
    """(column, row) of every block of an open canopy file that the lines need."""
    out = []
    for r in range(s.height // BLOCK):
        for c in range(s.width // BLOCK):
            x, y = s.bounds.left + c * BLOCK * s.res[0], s.bounds.top - r * BLOCK * s.res[1]
            if area.intersects(box(x, y - BLOCK * s.res[1], x + BLOCK * s.res[0], y)):
                out.append((c, r))
    return out


ENV = dict(GDAL_DISABLE_READDIR_ON_OPEN='EMPTY_DIR', GDAL_INGESTED_BYTES_AT_OPEN='262144', GDAL_HTTP_MAX_RETRY='6',
           GDAL_HTTP_RETRY_DELAY='2', GDAL_HTTP_MERGE_CONSECUTIVE_RANGES='YES', CPL_VSIL_CURL_CHUNK_SIZE='262144')


def window(b, n=1):
    return Window(b[0] * BLOCK, b[1] * BLOCK, n * BLOCK, BLOCK)


def fetch_canopy(name, area):
    """Reads the wanted blocks the copy has not got yet. The list of blocks beside the copy is
    written last, and only when every read went well: a read that fails raises, so it can never
    pass for open ground."""
    path, listed = f'{DATA}/trees/{name}.tif', f'{DATA}/trees/{name}.blocks.json'
    have = set(map(tuple, load(listed)['blocks'])) if os.path.exists(listed) and os.path.exists(path) else set()
    with rasterio.Env(**ENV), rasterio.open('/vsicurl/' + CANOPY % name) as s:
        want = wanted_blocks(s, area)
        missing = [b for b in want if b not in have]
        if missing:
            shape = dict(driver='GTiff', dtype='uint8', width=s.width, height=s.height, count=1, crs=s.crs, transform=s.transform,
                         tiled=True, blockxsize=BLOCK, blockysize=BLOCK, compress='deflate', SPARSE_OK='TRUE')
            part = f'{DATA}/trees/{name}.part.tif'
            with rasterio.open(part, 'w', **shape) as o:
                if have:
                    with rasterio.open(path) as old:
                        for b in sorted(have):
                            o.write(old.read(1, window=window(b)), 1, window=window(b))
                run = []
                for b in missing + [None]:
                    if run and (b is None or b[1] != run[-1][1] or b[0] != run[-1][0] + 1):
                        w = window(run[0], len(run))
                        o.write(s.read(1, window=w), 1, window=w)
                        run = []
                    run.append(b)
            os.replace(part, path)
        have |= set(want)
        with open(listed, 'w', encoding='utf-8') as f:
            json.dump(dict(source=CANOPY % name, reach=CANOPY_REACH, blocks=sorted(have)), f, separators=(',', ':'))
    return '%s: %d of 4096 blocks, %d new, %.1f MB' % (name, len(have), len(missing), os.path.getsize(path) / 1e6)


def check_canopy(name, area):
    """Compares the copy with the source: every block that is empty in the copy (a lost read would
    look like that) and --sample others; every one of them with --whole=<folder> where a file fetched
    whole lies there."""
    whole = f"{ARGS.get('whole', '-')}/{name}.tif"
    entire = os.path.exists(whole)
    with rasterio.Env(**ENV), rasterio.open(whole if entire else '/vsicurl/' + CANOPY % name) as s, rasterio.open(f'{DATA}/trees/{name}.tif') as mine:
        want = wanted_blocks(s, area)
        have = set(map(tuple, load(f'{DATA}/trees/{name}.blocks.json')['blocks']))
        lost = [b for b in want if b not in have]
        if lost:
            return name, 'MISSING %d blocks' % len(lost), False
        empty, full, void = [], [], 0
        for b in want:
            a = mine.read(1, window=window(b))
            void += int((a > 60).sum())
            (full if a.any() else empty).append(b)
        ask = want if entire else empty + random.Random(name).sample(full, min(int(ARGS.get('sample', 12)), len(full)))
        for b in ask:
            if not np.array_equal(s.read(1, window=window(b)), mine.read(1, window=window(b))):
                return name, 'DIFFERS at block %s' % (b,), False
        return name, '%d blocks, %d empty; %d compared with the %s: the same; %d pixels over 60 m' % (
            len(want), len(empty), len(ask), 'whole file' if entire else 'source', void), True


# ---------------------------------------------------------------- the buildings near the lines

def clip_one(job):
    """One building file's rows that lie in the tiles asked for, by squares of 8 x 8 tiles."""
    name, keep = job
    keep = set(map(tuple, keep))
    # A coarse sieve in degrees first: the files have millions of rows.
    k = np.array(sorted(keep), float) * TILE
    sieve = set()
    for u in (0, .5, 1):
        for v in (0, .5, 1):
            lon, lat = to_ll.transform(k[:, 0] + u * TILE + ORIGIN[0], ORIGIN[1] - k[:, 1] - v * TILE)
            for a in (-.001, .001):
                for b in (-.001, .001):
                    sieve |= set(zip(((lat + a) * 200).astype(int).tolist(), ((lon + b) * 200).astype(int).tolist()))
    rows, read, kept, files = [], 0, 0, {}

    def flush():
        n = 0
        e, no = to_m.transform(np.array([r[2] for r in rows]), np.array([r[1] for r in rows]))
        i, j = ((e - ORIGIN[0]) // TILE).astype(int).tolist(), ((ORIGIN[1] - no) // TILE).astype(int).tolist()
        for r, a, b in zip(rows, i, j):
            if (a, b) in keep:
                key = (a >> 3, b >> 3)
                if key not in files:
                    files[key] = open(f'{DATA}/clip/{key[0]}_{key[1]}.{name}.part', 'w', encoding='utf-8', newline='')
                files[key].write(r[0])
                n += 1
        return n

    with gzip.open(f'{DATA}/buildings/{name}.csv.gz', 'rt', encoding='utf-8') as f:
        for line in f:
            read += 1
            p = line.split(',', 2)
            la, lo = float(p[0]), float(p[1])
            if (int(la * 200), int(lo * 200)) in sieve:
                rows.append((line, la, lo))
                if len(rows) > 200000:
                    kept += flush()
                    rows = []
    if rows:
        kept += flush()
    for h in files.values():
        h.close()
    return '%s: %d of %d buildings in %d squares' % (name, kept, read, len(files))


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else ''
    lines = axes()
    B, C = building_files(lines), canopy_files(lines)
    for d in ('buildings', 'trees', 'coconut', 'clip'):
        os.makedirs(f'{DATA}/{d}', exist_ok=True)
    print('%d axes, %.0f km' % (len(lines), sum(a.line.length for a in lines) / 1000), flush=True)
    if what == 'list':
        total = 0
        with ThreadPoolExecutor(8) as pool:
            urls = [BUILDINGS % b for b in B] + [CANOPY % c for c in C]
            for u, n in zip(urls, pool.map(size, urls)):
                total += n
                print('%8.1f MB  %s' % (n / 1e6, u))
        print('%d files, %.2f GB as whole files' % (len(urls), total / 1e9))
    elif what == 'fetch':
        for url, path in [(BUILDINGS % b, f'{DATA}/buildings/{b}.csv.gz') for b in B] + [(COCONUT, f'{DATA}/coconut/{COCONUT_FILE}')]:
            if not os.path.exists(path):
                print('fetching', url, flush=True)
                if os.system(f'curl -sS --fail --retry 5 -L -C - -o "{path}.part" "{url}"'):
                    raise SystemExit('failed: ' + url)
                os.replace(path + '.part', path)
        area = zone(lines)
        with ThreadPoolExecutor(6) as pool:
            for r in pool.map(lambda n: fetch_canopy(n, area), C):
                print(r, flush=True)
    elif what == 'check':
        area, good = zone(lines), True
        with ThreadPoolExecutor(6) as pool:
            for name, text, ok in pool.map(lambda n: check_canopy(n, area), C):
                print(name, text, flush=True)
                good &= ok
        for b in B:
            n, s = os.path.getsize(f'{DATA}/buildings/{b}.csv.gz'), size(BUILDINGS % b)
            print(b, n, 'bytes,', 'as the source' if n == s else 'BUT THE SOURCE HAS %d' % s)
            good &= n == s
        print('ALL GOOD' if good else 'NOT GOOD')
        sys.exit(0 if good else 1)
    elif what == 'clip':
        near, far = tiles(lines)
        keep = sorted({(i + u, j + v) for i, j in near | far for u in (-1, 0, 1) for v in (-1, 0, 1)})
        print('%d tiles with houses and trees, %d with cover and far houses' % (len(near), len(far)), flush=True)
        for f in glob.glob(f'{DATA}/clip/*'):
            os.remove(f)
        with ProcessPoolExecutor(4) as pool:
            for r in pool.map(clip_one, [(b, keep) for b in B]):
                print(r, flush=True)
        for f in sorted(glob.glob(f'{DATA}/clip/*.part')):
            key = os.path.basename(f).split('.')[0]
            with open(f'{DATA}/clip/{key}.csv', 'ab') as o, open(f, 'rb') as i:
                o.write(i.read())
            os.remove(f)
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main()
