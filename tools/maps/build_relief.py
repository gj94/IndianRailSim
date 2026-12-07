"""Build the backdrop of the dispatcher's map: sea, coast and shaded hills.

Output: assets/ui/kerala_relief.png (RGB, one pixel = 128 m of ground, north up) and
game/relief_extent.gd (generated: where the picture sits in game coordinates).
X = easting - 642000, Z = 1102000 - northing, UTM 43N, as everywhere else.

The picture is dark and low in contrast on purpose: it lies under track, signals and
labels drawn in light colours, and must never compete with them. Towards its edges the
hill shading fades to flat land (or stays sea), because the map samples the picture's
edge pixels for everything beyond it.

Source: NASA/USGS SRTM GL1 (public domain), the tiles cached for the route build.
Where SRTM has no tile at all the ground is open sea (the archive holds no file for an
all-ocean square); N07E077 and N09E075 were checked to be absent from the archive.

Run with any Python that has numpy, e.g. Blender's bundled one:
  .local/blender/blender-5.2.1-windows-x64/5.2/python/bin/python.exe -I tools/maps/build_relief.py
Needs .local/kerala-route/N??E???.tif.
"""
import json, math, pathlib, struct, sys, zlib
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from build_horizon import read_tiff, utm_to_latlon, ROOT, CACHE, ORIGIN  # noqa: E402

PIXEL = 128.0          # metres of ground to a pixel of the picture
FINE = 2               # the ground is sampled this many times finer and averaged, for a soft coast
MARGIN = 48000.0       # metres of ground beyond the railway on every side
FADE = 56              # pixels over which the shading fades to flat at the picture's edge
SEA = np.array([10.0, 27.0, 43.0])
SHORE = np.array([44.0, 74.0, 94.0])
LAND = np.array([17.0, 26.0, 29.0])
HIGH = np.array([35.0, 44.0, 40.0])     # the tint of ground at 1,400 m and above


class Ground:
    def __init__(self):
        self.tiles = {}
        for path in sorted(CACHE.glob('N??E???.tif')):
            r = read_tiff(path); r[r < -1000] = 0
            self.tiles[int(path.stem[4:7]), int(path.stem[1:3])] = r
        if not self.tiles: sys.exit('No SRTM tiles in ' + str(CACHE))

    def sample(self, x, z):
        """Height in metres; 0 where there is no tile (open sea)."""
        lat, lon = utm_to_latlon(np.asarray(x) + ORIGIN[0], ORIGIN[1] - np.asarray(z))
        out = np.zeros(lat.shape)
        for (lo, la), r in self.tiles.items():
            m = (lon >= lo) & (lon < lo + 1) & (lat >= la) & (lat < la + 1)
            if not m.any(): continue
            row = (la + 1 - lat[m]) * 3600; col = (lon[m] - lo) * 3600
            r0 = np.clip(np.floor(row).astype(int), 0, r.shape[0] - 2); c0 = np.clip(np.floor(col).astype(int), 0, r.shape[1] - 2)
            fr = np.clip(row - r0, 0, 1); fc = np.clip(col - c0, 0, 1)
            out[m] = (r[r0, c0] * (1 - fc) + r[r0, c0 + 1] * fc) * (1 - fr) + (r[r0 + 1, c0] * (1 - fc) + r[r0 + 1, c0 + 1] * fc) * fr
        return out


def write_png(path, rgb):
    h, w, _ = rgb.shape
    raw = b''.join(b'\x00' + rgb[y].tobytes() for y in range(h))

    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                     + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


def main():
    points = [np.array(json.loads((ROOT / 'data/routes/kerala_coast/route.json').read_text(encoding='utf-8'))['alignment'])[:, [0, 2]]]
    for name in ['kozhikode', 'kottayam']:
        path = ROOT / 'data/routes/kerala_coast/lines' / (name + '.json')
        if path.exists(): points.append(np.array(json.loads(path.read_text(encoding='utf-8'))['alignment'])[:, [0, 2]])
    line = np.concatenate(points)
    lo = np.floor((line.min(0) - MARGIN) / PIXEL) * PIXEL
    hi = np.ceil((line.max(0) + MARGIN) / PIXEL) * PIXEL
    w = int((hi[0] - lo[0]) / PIXEL); h = int((hi[1] - lo[1]) / PIXEL)
    ground = Ground()
    print('tiles', sorted(ground.tiles), 'picture', w, 'x', h)
    step = PIXEL / FINE
    height = np.zeros((h, w)); water = np.zeros((h, w))
    for top in range(0, h, 128):
        rows = min(128, h - top)
        zz, xx = np.meshgrid(lo[1] + (np.arange(rows * FINE) + .5) * step + top * PIXEL, lo[0] + (np.arange(w * FINE) + .5) * step, indexing='ij')
        fine = ground.sample(xx, zz)
        height[top:top + rows] = fine.reshape(rows, FINE, w, FINE).mean(axis=(1, 3))
        water[top:top + rows] = (fine <= 0).reshape(rows, FINE, w, FINE).mean(axis=(1, 3))
    # Wet ground that is not connected to anything is noise in the data, but lakes and
    # backwaters are real: keep it all, soften only single stray pixels.
    lonely = water.copy()
    lonely[1:-1, 1:-1] = (water[:-2, 1:-1] + water[2:, 1:-1] + water[1:-1, :-2] + water[1:-1, 2:]) / 4
    water = np.where((water > 0) & (lonely == 0), 0.0, water)
    # Hill shading: light from the north-west, slopes drawn three times as steep as life
    # so that the low laterite hills behind the coast show as well as the Ghats.
    dzdx = np.zeros_like(height); dzdy = np.zeros_like(height)
    dzdx[:, 1:-1] = (height[:, 2:] - height[:, :-2]) / (2 * PIXEL)
    dzdy[1:-1, :] = (height[2:, :] - height[:-2, :]) / (2 * PIXEL)
    steep = 3.0
    slope = np.arctan(steep * np.hypot(dzdx, dzdy)); aspect = np.arctan2(dzdy, -dzdx)
    zenith = math.radians(45); azimuth = math.radians(360 - 315 + 90)
    shade = np.cos(zenith) * np.cos(slope) + np.sin(zenith) * np.sin(slope) * np.cos(azimuth - aspect)
    shade = np.clip((shade - math.cos(zenith)) / math.cos(zenith), -1, 1)
    # Fade the relief to flat towards the edges: the map repeats the edge pixels outward.
    edge = np.minimum.reduce([np.arange(w)[None, :] + np.zeros((h, 1)), (w - 1 - np.arange(w))[None, :] + np.zeros((h, 1)),
                              np.arange(h)[:, None] + np.zeros((1, w)), (h - 1 - np.arange(h))[:, None] + np.zeros((1, w))])
    keep = np.clip(edge / FADE, 0, 1); keep = keep * keep * (3 - 2 * keep)
    lift = np.clip(height / 1400.0, 0, 1) ** .6 * keep
    land = LAND[None, None, :] + (HIGH - LAND)[None, None, :] * lift[:, :, None] + (shade * keep * 15.0)[:, :, None]
    picture = land * (1 - water[:, :, None]) + SEA[None, None, :] * water[:, :, None]
    # The shore: where water meets land, a thin lighter line, as on a chart.
    shore = np.zeros_like(water)
    shore[1:-1, 1:-1] = np.maximum.reduce([np.abs(water[1:-1, 2:] - water[1:-1, :-2]), np.abs(water[2:, 1:-1] - water[:-2, 1:-1])])
    shore = np.clip(shore * 1.4, 0, 1) * .55
    picture = picture * (1 - shore[:, :, None]) + SHORE[None, None, :] * shore[:, :, None]
    out = ROOT / 'assets/ui/kerala_relief.png'
    write_png(out, np.rint(picture).clip(0, 255).astype(np.uint8))
    tiles = ' '.join('N%02dE%03d' % (la, lo_) for (lo_, la) in sorted(ground.tiles, key=lambda t: (t[1], t[0])))
    (ROOT / 'game/relief_extent.gd').write_text(
        'extends RefCounted\n'
        '## Generated by tools/maps/build_relief.py: do not edit by hand.\n'
        '## Where assets/ui/kerala_relief.png lies on the ground (game X east, Z south, metres).\n'
        '## Source: NASA/USGS SRTM GL1 (public domain), tiles ' + tiles + '.\n'
        'const PICTURE := "res://assets/ui/kerala_relief.png"\n'
        'const ORIGIN := Vector2(%.1f, %.1f)\n' % (lo[0], lo[1]) +
        'const METRES_PER_PIXEL := %.1f\n' % PIXEL +
        'const SIZE := Vector2i(%d, %d)\n' % (w, h) +
        'const SEA := Color8(%d, %d, %d)\n' % tuple(int(v) for v in SEA) +
        'const LAND := Color8(%d, %d, %d)\n' % tuple(int(v) for v in LAND), encoding='utf-8', newline='\n')
    print('wrote', out.name, out.stat().st_size, 'bytes; water share %.3f; highest %.0f m' % (float(water.mean()), float(height.max())))


if __name__ == '__main__':
    main()
