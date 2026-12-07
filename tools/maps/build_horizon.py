"""Build coarse horizon terrain tiles for distant hills (render only).

Output: data/terrain/horizon/<tx>_<tz>.bin, each b'KHZN' + 65x65 little-endian
int16 decimetres on a 128 m grid covering an 8192 m square in game coordinates
(X = easting - 642000, Z = 1102000 - northing, UTM 43N). The value -32768 marks
open sea (SRTM exactly zero across the whole sample footprint).

Each vertex takes the minimum of five SRTM samples (centre and +-48 m
diagonals) so the coarse surface stays under the detailed 32 m terrain where
the two overlap. Lives outside data/routes/kerala_coast so prepared operating
days (which fingerprint that folder) stay valid.

Run with any Python that has numpy, e.g. Blender's bundled one:
  .local/blender/blender-5.2.1-windows-x64/5.2/python/bin/python.exe tools/maps/build_horizon.py
Needs .local/kerala-route/N??E???.tif (SRTM GL1, public domain): N08E076, N08E077,
N09E076, N09E077, N10E075, N10E076, N10E077, N11E075, N11E076, N11E077.
"""
import json, math, pathlib, struct, sys, zlib
import numpy as np

def read_tiff(path):
    # Minimal reader for the cached SRTM GeoTIFFs: tiled, deflate or none,
    # no predictor, one int16 sample. Avoids a Pillow dependency.
    data = path.read_bytes(); bo = '<' if data[:2] == b'II' else '>'
    off = struct.unpack(bo + 'I', data[4:8])[0]; tags = {}
    for i in range(struct.unpack(bo + 'H', data[off:off + 2])[0]):
        tag, kind, count, value = struct.unpack(bo + 'HHII', data[off + 2 + i * 12:off + 14 + i * 12])
        if kind == 3 and count == 1: value &= 0xFFFF if bo == '<' else value >> 16
        size = {3: 2, 4: 4}.get(kind, 0)
        if count > 1 and size: value = struct.unpack(bo + ('H' if size == 2 else 'I') * count, data[value:value + size * count])
        tags[tag] = value
    w, h, tw, th = tags[256], tags[257], tags[322], tags[323]
    if tags[258] != 16 or tags[259] not in (1, 8) or tags.get(317, 1) != 1: sys.exit('Unsupported TIFF ' + str(path))
    out = np.zeros((math.ceil(h / th) * th, math.ceil(w / tw) * tw), dtype=bo + 'i2')
    across = math.ceil(w / tw)
    for i, (o, n) in enumerate(zip(tags[324], tags[325])):
        raw = data[o:o + n]; raw = zlib.decompress(raw) if tags[259] == 8 else raw
        r, c = divmod(i, across)
        out[r * th:(r + 1) * th, c * tw:(c + 1) * tw] = np.frombuffer(raw, bo + 'i2').reshape(th, tw)
    return out[:h, :w].astype(float)

ROOT = pathlib.Path(__file__).resolve().parents[2]
CACHE = ROOT / '.local/kerala-route'
OUT = ROOT / 'data/terrain/horizon'
ORIGIN = (642000.0, 1102000.0)
TILE, N, STEP = 8192, 65, 128
REACH = 45000.0  # metres either side of the alignment
SEA = -32768

def utm_to_latlon(e, n, zone=43):
    # Snyder / Kruger inverse transverse Mercator on WGS84 (sub-metre here).
    a, f, k0 = 6378137.0, 1 / 298.257223563, 0.9996
    es = f * (2 - f); ep = es / (1 - es)
    x = e - 500000.0; y = n
    m = y / k0
    mu = m / (a * (1 - es / 4 - 3 * es**2 / 64 - 5 * es**3 / 256))
    e1 = (1 - math.sqrt(1 - es)) / (1 + math.sqrt(1 - es))
    p1 = mu + (3 * e1 / 2 - 27 * e1**3 / 32) * np.sin(2 * mu) + (21 * e1**2 / 16 - 55 * e1**4 / 32) * np.sin(4 * mu) \
        + (151 * e1**3 / 96) * np.sin(6 * mu) + (1097 * e1**4 / 512) * np.sin(8 * mu)
    c1 = ep * np.cos(p1)**2; t1 = np.tan(p1)**2
    n1 = a / np.sqrt(1 - es * np.sin(p1)**2); r1 = a * (1 - es) / (1 - es * np.sin(p1)**2)**1.5
    d = x / (n1 * k0)
    lat = p1 - (n1 * np.tan(p1) / r1) * (d**2 / 2 - (5 + 3 * t1 + 10 * c1 - 4 * c1**2 - 9 * ep) * d**4 / 24
        + (61 + 90 * t1 + 298 * c1 + 45 * t1**2 - 252 * ep - 3 * c1**2) * d**6 / 720)
    lon = (d - (1 + 2 * t1 + c1) * d**3 / 6 + (5 - 2 * c1 + 28 * t1 - 3 * c1**2 + 8 * ep + 24 * t1**2) * d**5 / 120) / np.cos(p1)
    return np.degrees(lat), (zone - 1) * 6 - 180 + 3 + np.degrees(lon)

class Srtm:
    def __init__(self):
        self.tiles = {}
        for path in sorted(CACHE.glob('N??E???.tif')):
            r = read_tiff(path); r[r < -1000] = 0
            self.tiles[int(path.stem[4:7]), int(path.stem[1:3])] = r
        if not self.tiles: sys.exit('No SRTM tiles in ' + str(CACHE))

    def sample(self, x, z):
        lat, lon = utm_to_latlon(np.asarray(x) + ORIGIN[0], ORIGIN[1] - np.asarray(z))
        out = np.full(lat.shape, np.nan)
        for (lo, la), r in self.tiles.items():
            m = (lon >= lo) & (lon <= lo + 1) & (lat >= la) & (lat <= la + 1)
            if not m.any(): continue
            row = (la + 1 - lat[m]) * 3600; col = (lon[m] - lo) * 3600
            r0 = np.clip(np.floor(row).astype(int), 0, r.shape[0] - 2); c0 = np.clip(np.floor(col).astype(int), 0, r.shape[1] - 2)
            fr = np.clip(row - r0, 0, 1); fc = np.clip(col - c0, 0, 1)
            out[m] = (r[r0, c0] * (1 - fc) + r[r0, c0 + 1] * fc) * (1 - fr) + (r[r0 + 1, c0] * (1 - fc) + r[r0 + 1, c0 + 1] * fc) * fr
        # No source tile: open sea. The archive holds no file for an all-ocean square
        # (N07E077 and N09E075 were checked to be absent), and since 1 December 2026 the
        # cache has every land square within reach of the three lines.
        out[np.isnan(out)] = 0.0
        return out

def main():
    route = json.loads((ROOT / 'data/routes/kerala_coast/route.json').read_text(encoding='utf-8'))
    lines = [np.array(route['alignment'])[:, [0, 2]][::20]]
    # The lines added since the first horizon: north to Kozhikode, inland by Kottayam, the Palakkad Gap.
    for name in ['kozhikode', 'kottayam', 'palakkad']:
        extra = ROOT / 'data/routes/kerala_coast/lines' / (name + '.json')
        if extra.exists(): lines.append(np.array(json.loads(extra.read_text(encoding='utf-8'))['alignment'])[:, [0, 2]][::20])
    line = np.concatenate(lines)
    dem = Srtm()
    # Self-check against the shipped 32 m terrain tiles: same source, same transform.
    # Use the hilliest shipped tile so a transform error cannot hide in flat sea.
    probe = max((ROOT / 'data/routes/kerala_coast/elevation').glob('*.bin'),
                key=lambda p: int(np.ptp(np.frombuffer(p.read_bytes()[4:], '<i2'))))
    tx, tz = map(int, probe.stem.split('_'))
    ref = np.frombuffer(probe.read_bytes()[4:], '<i2').reshape(129, 129) / 10
    zz, xx = np.meshgrid(np.arange(0, 129, 16) * 32 + tz * 4096, np.arange(0, 129, 16) * 32 + tx * 4096, indexing='ij')
    err = np.abs(dem.sample(xx, zz) - ref[::16, ::16]).max()
    print('check vs', probe.name, 'max error m', round(float(err), 2))
    if err > 1.0: sys.exit('Transform mismatch against shipped terrain')
    lo = line.min(0) - REACH; hi = line.max(0) + REACH
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob('*.bin'): old.unlink()
    tiles = []
    for tx in range(math.floor(lo[0] / TILE), math.floor(hi[0] / TILE) + 1):
        for tz in range(math.floor(lo[1] / TILE), math.floor(hi[1] / TILE) + 1):
            centre = np.array([(tx + .5) * TILE, (tz + .5) * TILE])
            if np.min(np.linalg.norm(line - centre, axis=1)) > REACH + TILE * .71: continue
            zz, xx = np.meshgrid(np.arange(N) * STEP + tz * TILE, np.arange(N) * STEP + tx * TILE, indexing='ij')
            samples = [dem.sample(xx + dx, zz + dz) for dx, dz in [(0, 0), (48, 48), (-48, 48), (48, -48), (-48, -48)]]
            h = np.min(samples, axis=0)
            sea = np.all([s == 0 for s in samples], axis=0)
            v = np.rint(h * 10).clip(-32767, 32767).astype('<i2'); v[sea] = SEA
            (OUT / f'{tx}_{tz}.bin').write_bytes(b'KHZN' + v.tobytes())
            tiles.append([tx, tz])
    (OUT / 'index.json').write_text(json.dumps({'version': 1, 'tile': TILE, 'samples': N, 'step': STEP, 'sea': SEA,
        'source': 'NASA/USGS SRTM GL1 (public domain) via OpenTopography; tiles ' + ' '.join('N%02dE%03d' % (la, lo_) for (lo_, la) in sorted(dem.tiles, key=lambda t: (t[1], t[0]))),
        'note': 'Render-only horizon; minimum-filtered. Where SRTM has no tile the ground is open sea.', 'tiles': tiles}, indent=1) + '\n')
    print('horizon tiles', len(tiles))

if __name__ == '__main__':
    main()
