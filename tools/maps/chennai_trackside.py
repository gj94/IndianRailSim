"""Real houses and trees beside the railway into Chennai (docs/open-trackside-data.md, docs/chennai/scenery.md).

open_trackside*.py for the lines behind the switch `chennai_line`, into a folder of their own,
assets/open_trackside_chennai/, so that the packs of today's lines stay as they are, byte for byte:

  python chennai_trackside.py sources list|fetch|check|clip --data=D --python=P
  python chennai_trackside.py heights list|fetch|check      --data=D --python=P
  python chennai_trackside.py packs   [--only=...] [--jobs=N] --data=D --python=P      (needs D/tracks.json, tools/open_trackside_tracks.gd with TRAIN_GAME_CHENNAI_LINE=1)
  python chennai_trackside.py check                         --data=D --python=P

What this file changes in them: which lines there are, the folder, the scenery root `chennai`, the country the lines run through.
"""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.dirname(os.path.dirname(HERE)).replace('\\', '/')
OUT = ROOT + '/assets/open_trackside_chennai'
if __name__ == '__main__' and len(sys.argv) > 1:
    PART = sys.argv.pop(1)
    if not any(a.startswith('--out=') for a in sys.argv): sys.argv.append('--out=' + OUT)
    if PART == 'check' and not any(a.startswith('--packs=') for a in sys.argv): sys.argv.append('--packs=' + OUT)
    os.environ['CHENNAI_TRACKSIDE_ARGS'] = '\n'.join(sys.argv[1:])
elif 'CHENNAI_TRACKSIDE_ARGS' in os.environ:      # (a worker process: the same options)
    sys.argv[1:] = os.environ['CHENNAI_TRACKSIDE_ARGS'].split('\n')

import open_trackside_sources as S
import open_trackside as O
import open_trackside_heights as H
import open_trackside_trees as T
import json
import numpy as np
import rasterio
import shapely

ROOTS = ('coast', 'inland', 'north', 'palakkad', 'nilambur', 'guruvayur', 'dindigul', 'pollachi', 'chennai')
_all = S.axes


def ours():
    """The names of the lines behind the switch."""
    out, queue = [], ['villupuram']
    while queue:
        n = queue.pop(0)
        if n not in out:
            out.append(n)
            queue += S.load(f'{ROOT}/data/routes/kerala_coast/lines/{n}.json').get('companions', [])
    return out


OURS = ours()
mine = lambda name: re.sub(r'_leg\d+$', '', name) in OURS


def axes(both=False):
    """This railway's lines; with `both` line A too, whose tiles near Tamaraipadi stay its own."""
    return [a for a in _all() if mine(a.name) or (both and re.sub(r'_leg\d+$', '', a.name) in ('dindigul', 'karur'))]


def plan():
    """open_trackside.plan(), without line A's own packs."""
    O.axes = lambda: axes(True)
    A, near, packs = _plan()
    return A, near, {n: p for n, p in packs.items() if mine(p['axis'])}


def tile_path(key):
    best = None
    for root in ROOTS:
        p = f'{ROOT}/data/routes/kerala_{root}/tiles/{key[0]}_{key[1]}.json'
        if os.path.exists(p): best = p
    return best


# How dry the country is, and how much coconut stands in its farms, by the kilometre along the two main lines (map.md's order of
# stations): the uplands to Trichy, the Kaveri and Kollidam with their canals, the dry limestone country of Ariyalur, the tanks and
# paddy from Vriddhachalam to Villupuram, the plain of tanks and palmyra, the Palar, and Chennai's gardens.
# (game/scenery_regions.gd CHENNAI has the same table; tests/test_chennai_scenery.gd compares them.)
COUNTRY = json.load(open(ROOT + '/data/terrain/chennai_country.json', encoding='utf-8')) if os.path.exists(ROOT + '/data/terrain/chennai_country.json') else None


class Country(T.Country):
    def __init__(self, axes_):
        super().__init__(axes_)
        t = S.load(ROOT + '/data/terrain/tamil_nadu_chennai.json')
        self.tamil = shapely.unary_union([shapely.Polygon(r).buffer(0) for r in t['rings']])
        shapely.prepare(self.tamil)

    def height(self, x, z):
        for key in {(int(a // 4096), int(b // 4096)) for a, b in zip(np.asarray(x, float).ravel(), np.asarray(z, float).ravel())} - set(self.elevation):
            p = f'{ROOT}/data/routes/kerala_chennai/elevation/{key[0]}_{key[1]}.bin'
            if os.path.exists(p): self.elevation[key] = np.fromfile(p, '<i2', offset=4).reshape(129, 129) * .1
        return super().height(x, z)

    def at(self, x, z):
        out = super().at(x, z)
        near = self.near(x, z)
        if not near or not mine(near[0][1].name): return out
        name, s = near[0][1].name, near[0][2] / 1000
        rows = COUNTRY['lines'].get(name)
        if rows is None: rows = COUNTRY['lines']['*'] if name not in COUNTRY['as'] else [[0, *COUNTRY['as'][name]]]
        km = [r[0] for r in rows]
        dry, farm = (float(np.interp(s, km, [r[i] for r in rows])) for i in (1, 2))
        wet = 1 - dry
        out.update(dry=dry, farm=farm * dry, rubber=0.0, teak=0.0, forest='', palm=wet * (.62 - .22 * T.smooth(12, 45, out['up'])) + dry * (.05 + .35 * farm))
        return out


class Groves(T.Groves):
    """The coconut map's squares for this line (the original stops at 78.7 E, 12 N)."""
    def __init__(self):
        import zipfile
        path = f'{S.DATA}/coconut/{S.COCONUT_FILE}'; self.files = []
        with rasterio.Env(GDAL_DISABLE_READDIR_ON_OPEN='EMPTY_DIR'):
            for n in zipfile.ZipFile(path).namelist():
                if n.endswith('.tif'):
                    s = rasterio.open('/vsizip/' + path + '/' + n)
                    if s.bounds.left < 80.8 and s.bounds.right > 77.7 and s.bounds.bottom < 13.5 and s.bounds.top > 9.9: self.files.append(s)

    def grid(self, x0, z0, n, step):
        try: return super().grid(x0, z0, n, step)
        except SystemExit: return np.zeros((n, n), np.float32)      # (no square of that map: no closed grove there)


_plan = O.plan
S.axes = axes
O.plan, O.tile_path, O.CITIES = plan, tile_path, O.CITIES + ('TPJ', 'MS', 'MSB', 'MSF', 'MBM', 'XMBM', 'XMS')
T.Country, T.Groves = Country, Groves
H.LIMIT = 4.9e9          # (more than 5 GB in one go has to be asked for: chn-rules.md)

if __name__ == '__main__':
    if PART == 'sources': S.main()
    elif PART == 'heights': H.main()
    elif PART == 'packs': O.main()
    elif PART == 'check':
        import open_trackside_check as C
        C.tile_path = tile_path
        sys.exit(C.main())
    else: raise SystemExit(__doc__)
