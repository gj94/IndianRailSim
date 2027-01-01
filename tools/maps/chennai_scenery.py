"""Scenery of the railway into Chennai (docs/chennai/scenery.md): Tamaraipadi - Trichy - Villupuram -
Chengalpattu - Tambaram - Egmore - Beach with every line built with it, in one root,
data/routes/kerala_chennai/, read by the game only with the switch `chennai_line` on.

The steps are dindigul_line.py's, for this line's root, in the same file formats. What is different:
  - `read` keeps every feature of the corridor with all its tags in one work file; `tiles` picks from it, so
    tiles can be made again in seconds (near the yards, when the line files change) without the map's 10-minute pass.
  - whole tiles: a tile holds everything the map has in its square, so where it takes the place of another
    root's tile (near Tamaraipadi) nothing is lost.
  - the Bay of Bengal from the mapped coastline; coordinates to the centimetre (line A's carry 14 digits).
  - yards (`YARDS`, and `yards` in the line files) are kept clear, and the tiles they touch can be made apart.

  read                                   the map, once -> WORK/features.json (heavy: about 10 minutes, a few GB)
  built                                  roofs per 64 m cell, for `terrain` (needs `chennai_trackside.py sources fetch`)
  terrain                                4096 m elevation tiles, 11 km either side
  tiles [--only yards|rest] [--near lat,lon,m]   512 m scenery tiles; index.json is brought up to date by itself
  horizon                                distant relief under the horizon index's with_lines.chennai_line
  density                                buildings and roads per tile against the map's densest so far
  check                                  every file well formed, no hole beside any track

Set KERALA_ROUTE_CACHE (the OSM extract and the Python packages) and CHENNAI_SCENERY_WORK (features.json and the
folder srtm with N08E077.tif ... N13E080.tif). Map data (c) OpenStreetMap contributors, ODbL 1.0; SRTM GL1, public domain.
"""
from __future__ import annotations
import argparse, base64, json, math, os, sys, time
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dindigul_line as dl
import numpy as np
from shapely import STRtree
from shapely.geometry import LineString, Point, box, mapping, shape
from shapely.ops import transform, unary_union
from shapely.prepared import prep

kr = dl.kr
ROOT = dl.ROOT
WORK = Path(os.environ.get('CHENNAI_SCENERY_WORK', ROOT/'.local/chennai_scenery'))
OUT = Path(os.environ.get('CHENNAI_SCENERY_OUT', ROOT/'data/routes/kerala_chennai'))
LINES = Path(os.environ.get('CHENNAI_LINES', dl.COAST/'lines'))
SWITCH = 'chennai_line'
OTHERS = [p for p in sorted((ROOT/'data/routes').glob('kerala_*')) if p.name != OUT.name]
TILE, DEM_TILE = 512, 4096
REACH = 1700.0          # tiles this far either side of a track, as on line A
ATTRIBUTION = dl.ATTRIBUTION_SCENERY

# Yards that `map` is laying (lat, lon of both ends given by it; x0, x1, z0, z1 in game metres). Bounding boxes, used only to
# say which tiles wait; what is kept clear is the tracks themselves, from `yards` in the line files.
YARDS = {
    'Egmore coaching yard': (427391, 428270, -349552, -349319),
    'Tambaram EMU car shed': (414136, 414938, -333444, -332723),
    'Tambaram coaching yard': (414628, 415271, -333826, -332240),
    'Beach siding': (432174, 432298, -351036, -350674),
    'Chengalpattu siding': (399811, 399934, -305700, -305288),
}
YARD_ROOM = 30.0        # a tile this near a yard's box waits with it


def read_json(p): return json.loads(Path(p).read_text(encoding='utf-8'))


def axes():
    """[(name, xz)] of every line behind the switch, split legs too."""
    out = []; seen = set(); queue = ['villupuram']
    while queue:
        name = queue.pop(0)
        if name in seen: continue
        seen.add(name); d = read_json(LINES/f'{name}.json')
        out.append((name, np.asarray(d['alignment'], float)[:, [0, 2]]))
        out += [(f"split{s['slot']}", np.asarray(s['alignment'], float)[:, [0, 2]]) for s in d.get('splits', [])]
        queue += d.get('companions', [])
    return out


def keys_near(size, reach):
    """Every key of a `size` grid whose square comes within `reach` of a track."""
    out = set()
    for _, p in axes():
        area = LineString(p).simplify(2).buffer(reach, quad_segs=4); ready = prep(area); x0, z0, x1, z1 = area.bounds
        for tx in range(math.floor(x0/size), math.floor(x1/size)+1):
            for tz in range(math.floor(z0/size), math.floor(z1/size)+1):
                if (tx, tz) not in out and ready.intersects(box(tx*size, tz*size, (tx+1)*size, (tz+1)*size)): out.add((tx, tz))
    return sorted(out)


class Ground(dl.LazyElevation):
    def __init__(self, bounds):
        kr.CACHE, was = WORK/'srtm', kr.CACHE
        try: super().__init__(bounds)
        finally: kr.CACHE = was


def read():
    """One pass over the map: everything in the squares of the tiles, clipped to their union, with all tags."""
    import osmium
    t0 = time.time()
    keys = keys_near(TILE, REACH)
    full = unary_union([box(tx*TILE, tz*TILE, (tx+1)*TILE, (tz+1)*TILE) for tx, tz in keys]).buffer(2.0, join_style=2)
    # (prepared in pieces: one polygon of 600 km makes every test slow)
    grid = set(keys)
    def touches(g):
        x0, z0, x1, z1 = g.bounds
        return any((a, b) in grid for a in range(math.floor(x0/TILE), math.floor(x1/TILE)+1) for b in range(math.floor(z0/TILE), math.floor(z1/TILE)+1))
    cut = prep(full)
    corners = [kr.INVERSE.transform(x+kr.ORIGIN[0], kr.ORIGIN[1]-z) for x in (full.bounds[0], full.bounds[2]) for z in (full.bounds[1], full.bounds[3])]
    lo0, lo1 = min(c[0] for c in corners)-.02, max(c[0] for c in corners)+.02; la0, la1 = min(c[1] for c in corners)-.02, max(c[1] for c in corners)+.02
    inside = lambda lon, lat: lo0 <= lon <= lo1 and la0 <= lat <= la1
    def project(x, y, z=None):
        p, q = kr.PROJECT.transform(x, y); return np.asarray(p)-kr.ORIGIN[0], kr.ORIGIN[1]-np.asarray(q)
    factory = osmium.geom.GeoJSONFactory()
    wanted = ('natural', 'landuse', 'water', 'waterway', 'building', 'railway', 'leisure', 'highway', 'man_made', 'power', 'amenity', 'historic')
    processor = osmium.FileProcessor(str(kr.PBF)).with_locations().with_areas(osmium.filter.KeyFilter(*wanted)).with_filter(osmium.filter.KeyFilter(*wanted))
    out, points, coast = [], [], []
    def save(geom, kind, obj, tags):
        if not geom.is_valid: geom = geom.buffer(0)
        if geom.is_empty or not touches(geom): return
        if not cut.contains(geom): geom = geom.intersection(full)
        if geom.is_empty: return
        out.append(dict(id=f'{obj.type_str()}{obj.id}', kind=kind, tags=tags, geometry=mapping(geom.simplify(.15, preserve_topology=True))))
    for obj in processor:
        tags = dict(obj.tags)
        if obj.is_node():
            if not obj.location.valid() or not inside(obj.location.lon, obj.location.lat): continue
            p = kr.xy(obj.location.lon, obj.location.lat)
            if (math.floor(p[0]/TILE), math.floor(p[1]/TILE)) in grid or tags.get('natural') == 'peak': points.append(dict(id=f'n{obj.id}', tags=tags, point=p))
        elif obj.is_way():
            kind = 'road' if 'highway' in tags else ('stream' if 'waterway' in tags and tags['waterway'] != 'riverbank' else
                    ('rail' if tags.get('railway') in ('rail', 'construction', 'subway', 'light_rail', 'narrow_gauge', 'platform_edge') else ('coast' if tags.get('natural') == 'coastline' else '')))
            if not kind or len(obj.nodes) < 2 or not all(n.location.valid() for n in obj.nodes) or not any(inside(n.lon, n.lat) for n in obj.nodes): continue
            line = LineString([kr.xy(n.lon, n.lat) for n in obj.nodes])
            if kind == 'coast': coast.append(mapping(line)); continue
            save(line, kind, obj, tags)
        elif obj.is_area():
            kind = ('building' if 'building' in tags else 'water' if tags.get('natural') == 'water' or 'water' in tags or tags.get('waterway') == 'riverbank' else 'platform' if tags.get('railway') == 'platform' else
                    'land' if 'landuse' in tags or 'leisure' in tags or tags.get('natural') in ('wood', 'wetland', 'scrub', 'beach', 'sand', 'bare_rock', 'grassland', 'heath', 'scree', 'shingle') or tags.get('power') == 'plant' else '')
            if not kind or not any(inside(n.lon, n.lat) for ring in obj.outer_rings() for n in ring if n.location.valid()): continue
            try: geom = transform(project, shape(json.loads(factory.create_multipolygon(obj))))
            except (RuntimeError, ValueError): continue
            save(geom, kind, obj, tags)
    kr.write_json(WORK/'features.json', dict(features=out, points=points, coast=coast, keys=[list(k) for k in keys], source=kr.PBF.name))
    print('READ', dict(Counter(f['kind'] for f in out)), len(points), 'points,', len(coast), 'coast ways,', len(keys), f'tiles; {time.time()-t0:.0f} s', flush=True)


CELL = 64.0      # of the map of built-up land


def built():
    """How much of the land is under roofs, by 64 m cell, from every footprint of Open Buildings (WORK/open-map/buildings): WORK/built.npz."""
    import gzip
    keys = keys_near(DEM_TILE, 11000.0); t0 = time.time()
    x0, z0 = min(k[0] for k in keys)*DEM_TILE-1024, min(k[1] for k in keys)*DEM_TILE-1024
    w, h = int((max(k[0] for k in keys)*DEM_TILE+DEM_TILE+1024-x0)/CELL), int((max(k[1] for k in keys)*DEM_TILE+DEM_TILE+1024-z0)/CELL)
    area = np.zeros((h, w), np.float32); count = 0
    for path in sorted((WORK/'open-map/buildings').glob('*.csv.gz')):
        with gzip.open(path, 'rt') as f:
            while lines := f.readlines(1 << 26):
                v = np.array([l.split(',', 3)[:3] for l in lines if l[0] in '0123456789'], float)
                if not len(v): continue
                e, n = kr.PROJECT.transform(v[:, 1], v[:, 0]); i = np.floor((e-kr.ORIGIN[0]-x0)/CELL).astype(int); j = np.floor((kr.ORIGIN[1]-n-z0)/CELL).astype(int)
                ok = (i >= 0) & (j >= 0) & (i < w) & (j < h); np.add.at(area, (j[ok], i[ok]), v[ok, 2]); count += int(ok.sum())
        print('BUILT', path.name, count, f'{time.time()-t0:.0f} s', flush=True)
    np.savez_compressed(WORK/'built.npz', area=area/(CELL*CELL), origin=[x0, z0])


class Bare:
    """The ground without the houses. The satellite's radar saw roofs: in the middle of Chennai it gives 3 to 14 m within 100 m
    where the railway and the streets lie at 5 m. Where the land is built up (8 to 20 % under roofs, over some 250 m), the ground is
    the lower quarter of what lies within 180 m, smoothed; elsewhere (fields, hills) the survey stays as it is."""
    def __init__(self, dem):
        from scipy.ndimage import gaussian_filter
        d = np.load(WORK/'built.npz'); share = gaussian_filter(np.minimum(d['area'], 1.0), 2.0); t = np.clip((share-.08)/.12, 0, 1)
        self.weight, self.origin, self.dem = t*t*(3-2*t), d['origin'], dem

    def tile(self, tx, tz):
        from scipy.ndimage import gaussian_filter, grey_dilation, map_coordinates, percentile_filter
        m = 26; g = np.arange(-m, 129+m)*32; xx, zz = np.meshgrid(g+tx*DEM_TILE, g+tz*DEM_TILE); raw = self.dem.sample(xx, zz)
        w = map_coordinates(self.weight, [(zz-self.origin[1])/CELL-.5, (xx-self.origin[0])/CELL-.5], order=1, mode='nearest')
        if w.max() > 0:
            low = gaussian_filter(percentile_filter(raw, 25, size=11), 2.0, truncate=4.0)
            # (what stands 10 m and more over it, 60 m wide, is a hill with a town round it: Trichy's Rock Fort, St Thomas Mount)
            hill = np.clip((gaussian_filter(grey_dilation(gaussian_filter(raw, 1.0)-low, size=7), 1.5)-8)/5, 0, 1)
            raw = raw+(low-raw)*w*(1-hill)
        return raw[m:-m, m:-m]


def terrain():
    """4096 m elevation tiles (dindigul_line.py terrain): only keys no other root holds."""
    keys = keys_near(DEM_TILE, 11000.0); new, shared = [], []
    (OUT/'elevation').mkdir(parents=True, exist_ok=True)
    xs = [k[0] for k in keys]; zs = [k[1] for k in keys]
    dem = Bare(Ground((min(xs)*DEM_TILE-1024, min(zs)*DEM_TILE-1024, (max(xs)+1)*DEM_TILE+1024, (max(zs)+1)*DEM_TILE+1024)))
    for tx, tz in keys:
        if any((d/'elevation'/f'{tx}_{tz}.bin').exists() for d in OTHERS): shared.append([tx, tz]); continue
        (OUT/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+np.rint(dem.tile(tx, tz)*10).clip(-32767, 32767).astype('<i2').tobytes()); new.append([tx, tz])
    index = read_json(OUT/'index.json') if (OUT/'index.json').exists() else {}
    index['elevation_tiles'] = new; index['elevation_tiles_already_elsewhere'] = shared
    kr.write_json(OUT/'index.json', index)
    print('TERRAIN', len(new), 'new;', len(shared), 'already in another root', flush=True)


KEEP = set(dl.KEEP_TAGS) | {'amenity', 'religion', 'denomination', 'shop', 'tourism', 'office', 'historic', 'tracktype'}      # (what a building is for, how firm a track is)
LAND = {'wood': 3, 'scrub': 3, 'forest': 3, 'orchard': 3, 'farmland': 2, 'meadow': 2, 'grass': 2, 'farmyard': 2, 'beach': 5, 'sand': 5}
CODE = {'water': 4, 'stream': 4, 'road': 6, 'building': 7, 'platform': 8}


def parts(g, name):
    if g.geom_type == name: return [g]
    return [p for p in g.geoms if p.geom_type == name] if hasattr(g, 'geoms') else []


def rounded(c): return [rounded(v) for v in c] if isinstance(c[0], (list, tuple)) else [round(c[0], 2), round(c[1], 2)]


def sea(coast, keys):
    """The Bay of Bengal as one polygon over the tiles near the coastline. OSM draws a coastline with the water on its right."""
    from shapely.ops import polygonize
    lines = [shape(c) for c in coast]
    if not lines: return None
    tree = STRtree(lines)
    near = [box(tx*TILE, tz*TILE, (tx+1)*TILE, (tz+1)*TILE) for tx, tz in keys if len(tree.query(box(tx*TILE, tz*TILE, (tx+1)*TILE, (tz+1)*TILE).buffer(4*TILE)))]
    if not near: return None
    frame = box(*unary_union(near).bounds).buffer(300.0, join_style=2)
    out = []
    for poly in polygonize(unary_union([unary_union(lines).intersection(frame), frame.boundary])):
        p = poly.representative_point(); line = lines[tree.nearest(p)]; s = line.project(p); q = line.interpolate(s)
        a, b = line.interpolate(max(0.0, s-1.0)), line.interpolate(min(line.length, s+1.0))
        if (p.x-q.x)*-(b.y-a.y)+(p.y-q.y)*(b.x-a.x) > 0 and poly.area > 2000: out.append(poly)      # (z grows southward)
    return unary_union(out) if out else None


def yard_tracks():
    """Every yard road of the lines behind the switch, as `yards` in their files has it: [LineString]."""
    out = []
    def walk(v):
        if isinstance(v, dict):
            p = v.get('points')
            if isinstance(p, list) and len(p) > 1 and isinstance(p[0], list) and len(p[0]) == 3: out.append(LineString([(q[0], q[2]) for q in p]))
            for w in v.values(): walk(w)
        elif isinstance(v, list):
            for w in v: walk(w) if isinstance(w, (dict, list)) else None
    for f in ('villupuram', 'chennai'): walk(read_json(LINES/f'{f}.json').get('yards', []))
    return out


def yard_keys(tracks):
    """Tiles that a yard touches: its bounding box as `map` gave it, and its tracks."""
    out = set()
    for x0, x1, z0, z1 in list(YARDS.values())+[(b[0], b[2], b[1], b[3]) for b in (t.bounds for t in tracks)]:
        out |= {(a, b) for a in range(math.floor((x0-YARD_ROOM)/TILE), math.floor((x1+YARD_ROOM)/TILE)+1) for b in range(math.floor((z0-YARD_ROOM)/TILE), math.floor((z1+YARD_ROOM)/TILE)+1)}
    return out


YARD_CLEAR = {'building': 7.0, 'water': 9.0, 'stream': 9.0, 'land': 9.0, 'road': 5.5}      # metres from a yard road's middle


def tiles(a):
    import shapely
    from PIL import Image, ImageDraw
    t0 = time.time()
    data = read_json(WORK/'features.json'); source = data['features']; keys = keys_near(TILE, REACH)
    geometries = [shape(f['geometry']) for f in source]
    water = sea(data['coast'], keys)
    if water is not None: source.append(dict(id='osm-coastline-derived', kind='water', tags={'name': 'Bay of Bengal', 'water': 'sea'}, geometry=None)); geometries.append(water)
    aloft = off_the_ground(source, geometries)
    tree = STRtree(geometries)
    yards = yard_tracks(); held = yard_keys(yards)
    if a.only == 'yards': mine = [k for k in keys if k in held]
    elif a.only == 'rest': mine = [k for k in keys if k not in held]
    else: mine = keys
    if a.near:
        lat, lon, r = map(float, a.near.split(',')); at = Point(kr.xy(lon, lat)).buffer(r)
        mine = [k for k in mine if at.intersects(box(k[0]*TILE, k[1]*TILE, (k[0]+1)*TILE, (k[1]+1)*TILE))]
    room = {k: unary_union(yards).buffer(v) for k, v in YARD_CLEAR.items()} if yards else {}
    xs = [k[0] for k in mine]; zs = [k[1] for k in mine]
    dem = Ground((min(xs)*TILE, min(zs)*TILE, (max(xs)+1)*TILE, (max(zs)+1)*TILE)); level = {}
    def water_height(i, bounds):
        """The still level of a lake, or of a long river's reach by this tile: the 10th percentile of the ground along the bank."""
        if source[i]['tags'].get('water') == 'sea': return 0.0
        g = geometries[i]; x0, z0, x1, z1 = g.bounds; long = max(x1-x0, z1-z0) > 2500.0; key = (i, bounds.bounds if long else None)
        if key not in level:
            if long: g = g.intersection(bounds.buffer(500.0, join_style=2))
            c = np.array([p for q in parts(g, 'Polygon') for p in q.exterior.segmentize(60.0).coords])
            if len(c) > 500: c = c[::len(c)//500]
            level[key] = round(float(np.percentile(dem.sample(c[:, 0], c[:, 1]), 10)), 1) if len(c) else 0.0
        return level[key]
    (OUT/'tiles').mkdir(parents=True, exist_ok=True); counts = Counter(); cleared = Counter()
    for tx, tz in mine:
        bounds = box(tx*TILE, tz*TILE, (tx+1)*TILE, (tz+1)*TILE); feats = []; by = defaultdict(list)
        for i in sorted(int(v) for v in tree.query(bounds)):
            f = source[i]; g = geometries[i]; kind = f['kind']; tags = f['tags']
            if kind == 'rail' and (tags.get('railway') not in ('rail', 'construction') or f['id'] in aloft): continue
            if kind in ('building', 'platform'):
                c = g.centroid
                if (math.floor(c.x/TILE), math.floor(c.y/TILE)) != (tx, tz): continue
            if kind in room and (tx, tz) in held and g.intersects(room[kind]):
                if kind == 'building': cleared[kind] += 1; continue
                if not (kind == 'road' and (tags.get('bridge', 'no') != 'no' or tags.get('tunnel', 'no') != 'no')): g = g.difference(room[kind]); cleared[kind] += 1
            if kind not in ('building', 'platform'): g = g.intersection(bounds)
            if g.is_empty: continue
            local = shapely.transform(g, lambda p: p-np.array([tx*TILE, tz*TILE]))
            shapes = parts(local, 'LineString') if kind in ('road', 'stream', 'rail') else parts(local, 'Polygon')
            if not shapes: continue
            m = [mapping(s)['coordinates'] for s in shapes]; name = 'LineString' if kind in ('road', 'stream', 'rail') else 'Polygon'
            row = dict(id=f['id'], kind=kind, tags={k: v for k, v in tags.items() if k in KEEP}, geometry=dict(type=name, coordinates=rounded(m[0])) if len(m) == 1 else dict(type='Multi'+name, coordinates=rounded(m)),
                       water_height=water_height(i, bounds) if kind == 'water' else 0.0)
            if kind in ('water', 'platform'):
                row['triangles'] = [[[round(x, 2), round(z, 2)] for x, z in t.exterior.coords[:3]] for s in shapes for t in shapely.constrained_delaunay_triangles(s).geoms]
            feats.append(row); by[kind].append((tags, shapes)); counts[kind] += 1
        mask = Image.new('L', (64, 64), 0)
        for kind in ('land', 'water', 'road', 'stream', 'building', 'platform'):
            for tags, shapes in by[kind]:
                layer = Image.new('L', (64, 64), 0); draw = ImageDraw.Draw(layer)
                for s in shapes:
                    if s.geom_type == 'LineString': draw.line([(x/8, z/8) for x, z in s.coords], fill=255, width=2 if kind == 'road' else 1); continue
                    draw.polygon([(x/8, z/8) for x, z in s.exterior.coords], fill=255)
                    for ring in s.interiors: draw.polygon([(x/8, z/8) for x, z in ring.coords], fill=0)
                mask.paste(CODE.get(kind) or LAND.get(tags.get('natural')) or LAND.get(tags.get('landuse')) or 1, mask=layer)
        kr.write_json(OUT/'tiles'/f'{tx}_{tz}.json', dict(origin=[tx*TILE, tz*TILE], mask=base64.b64encode(mask.tobytes()).decode(), features=feats))
    print('TILES', len(mine), 'of', len(keys), 'written;', len(held & set(keys)), 'touch a yard;', dict(counts), 'cleared for yards', dict(cleared), f'{time.time()-t0:.0f} s', flush=True)
    index()


def off_the_ground(source, geometries):
    """Railways of the map that the game does not build and that run on a viaduct of 200 m or more, or in a tunnel. The game lays every
    such mapped railway flat on the ground (geographic_scenery_chunk.gd _mapped_rail), which is right for sidings alone."""
    tracks = unary_union([LineString(p[:, :2] if p.shape[1] == 2 else p[:, [0, 2]]).simplify(.5) for _, p in axes()]).buffer(8.0); out = {}
    for f, g in zip(source, geometries):
        t = f['tags']
        if f['kind'] != 'rail' or t.get('railway') != 'rail': continue
        under = t.get('tunnel', 'no') != 'no' or t.get('layer', '0').startswith('-')
        if not under and (t.get('bridge', 'no') == 'no' or g.length < 200.0): continue
        if g.intersection(tracks).length < g.length*.5: out[f['id']] = round(g.length)
    print('RAILWAYS off the ground, left out:', len(out), 'ways,', sum(out.values()), 'm', out, flush=True)
    return out


def index(a=None):
    """index.json from the files that are there: made again after every step."""
    idx = read_json(OUT/'index.json') if (OUT/'index.json').exists() else {}
    have = sorted(tuple(map(int, p.stem.split('_'))) for p in (OUT/'tiles').glob('*.json'))
    want = set(keys_near(TILE, REACH))
    for k in [k for k in have if k not in want]: (OUT/'tiles'/f'{k[0]}_{k[1]}.json').unlink()      # (a line laid elsewhere)
    have = [k for k in have if k in want]
    idx['scenery_tiles'] = [list(k) for k in have]
    idx['replaces'] = sorted([list(k) for k in have if any((d/'tiles'/f'{k[0]}_{k[1]}.json').exists() for d in OTHERS)])
    counts = Counter(f['kind'] for k in have for f in read_json(OUT/'tiles'/f'{k[0]}_{k[1]}.json')['features'])
    idx['feature_counts'] = dict(sorted(counts.items())); idx['attribution'] = ATTRIBUTION
    idx['source'] = dict(osm=kr.PBF.name, srtm=sorted(p.stem for p in (WORK/'srtm').glob('N??E???.tif')))
    kr.write_json(OUT/'index.json', idx)
    size = lambda f: sum(p.stat().st_size for p in (OUT/f).glob('*'))/1e6
    print('INDEX', len(have), 'of', len(want), 'tiles;', len(idx['replaces']), 'take the place of another root\'s;', f"tiles {size('tiles'):.1f} MB, elevation {size('elevation'):.1f} MB", flush=True)


def horizon(a=None):
    """dindigul_line.py horizon() for these lines. The index is shared, so only its with_lines.<switch> list is new."""
    import build_horizon as bh
    bh.CACHE = WORK/'srtm'
    line = np.concatenate([p[::20] for _, p in axes()]); index = json.loads((bh.OUT/'index.json').read_text(encoding='utf-8'))
    have = {tuple(t) for t in index['tiles']} | {tuple(t) for n, ts in index['with_lines'].items() if n != SWITCH for t in ts}
    # (the ground by pyproj: build_horizon's own series is made for the middle of zone 43)
    lo, hi = line.min(0)-bh.REACH-bh.TILE, line.max(0)+bh.REACH+bh.TILE; dem = Ground((*lo, *hi)); new = []
    for tx in range(math.floor(lo[0]/bh.TILE), math.floor(hi[0]/bh.TILE)+1):
        for tz in range(math.floor(lo[1]/bh.TILE), math.floor(hi[1]/bh.TILE)+1):
            if (tx, tz) in have or np.min(np.linalg.norm(line-np.array([(tx+.5)*bh.TILE, (tz+.5)*bh.TILE]), axis=1)) > bh.REACH+bh.TILE*.71: continue
            zz, xx = np.meshgrid(np.arange(bh.N)*bh.STEP+tz*bh.TILE, np.arange(bh.N)*bh.STEP+tx*bh.TILE, indexing='ij')
            samples = [dem.sample(xx+dx, zz+dz) for dx, dz in [(0, 0), (48, 48), (-48, 48), (48, -48), (-48, -48)]]
            v = np.rint(np.min(samples, axis=0)*10).clip(-32767, 32767).astype('<i2'); v[np.all([s == 0 for s in samples], axis=0)] = bh.SEA
            (bh.OUT/f'{tx}_{tz}.bin').write_bytes(b'KHZN'+v.tobytes()); new.append([tx, tz])
    index['with_lines'][SWITCH] = new
    (bh.OUT/'index.json').write_text(json.dumps(index, indent=1)+'\n', encoding='utf-8', newline='\n')
    print('HORIZON', len(new), 'new distant tiles', flush=True)


def border(a=None):
    """Tamil Nadu with Puducherry (which looks the same) over the whole reach of the map with Chennai: data/terrain/tamil_nadu_chennai.json,
    read in place of tamil_nadu.json with the switch on (that one stops at 78.6 E, 11.9 N)."""
    import osmium
    factory = osmium.geom.GeoJSONFactory(); found = []
    for obj in osmium.FileProcessor(str(kr.PBF)).with_locations().with_areas(osmium.filter.KeyFilter('boundary')).with_filter(osmium.filter.KeyFilter('boundary')):
        t = dict(obj.tags)
        if not obj.is_area() or t.get('boundary') != 'administrative' or t.get('admin_level') != '4' or not {t.get('name:en'), t.get('name')} & {'Tamil Nadu', 'Puducherry', 'Pondicherry'}: continue
        found.append(shape(json.loads(factory.create_multipolygon(obj)))); print('BORDER', t.get('name:en') or t.get('name'), flush=True)
    def project(p):
        e, n = kr.PROJECT.transform(p[:, 0], p[:, 1]); return np.column_stack([e-kr.ORIGIN[0], kr.ORIGIN[1]-n])
    import shapely
    g = shapely.transform(unary_union(found).intersection(box(75.4, 7.9, 80.9, 13.9)), project).buffer(20.0).buffer(-20.0).simplify(40.0)
    polys = [p for p in parts(g, 'Polygon') if p.area > 1e6]; ring = lambda r: [[round(x, 1), round(z, 1)] for x, z in r.coords]
    kr.write_json(ROOT/'data/terrain/tamil_nadu_chennai.json', dict(source=kr.PBF.name, attribution='Map data © OpenStreetMap contributors, ODbL 1.0', what=border.__doc__.split(':')[0].replace('\n    ', ' ')+'; simplified to 40 m; game x/z metres',
        rings=[ring(p.exterior) for p in polys], holes=[ring(h) for p in polys for h in p.interiors if box(*h.bounds).area > 1e6]))
    print('BORDER', len(polys), 'rings', sum(len(p.exterior.coords) for p in polys), 'points', flush=True)


def measured(root):
    rows = {}
    for p in (Path(root)/'tiles').glob('*.json'):
        t = read_json(p); c = Counter(f['kind'] for f in t['features']); km = 0.0
        for f in t['features']:
            if f['kind'] != 'road' or 'LineString' not in f['geometry']['type']: continue
            g = f['geometry']
            for l in (g['coordinates'] if g['type'] == 'MultiLineString' else [g['coordinates']]): km += sum(math.dist(u, v) for u, v in zip(l, l[1:]))/1000
        rows[p.stem] = (c['building'], c['road'], km, p.stat().st_size/1024)
    return rows


def density(a=None):
    for name, rows in [('today, all lines', {k: v for r in OTHERS for k, v in measured(r).items()}), ('Chennai line', measured(OUT))]:
        v = np.array(list(rows.values())); print(f'{name}: {len(v)} tiles')
        for i, what in enumerate(('mapped buildings', 'roads', 'km of road', 'KB')): print(f'  {what:17} most {v[:, i].max():7.1f}   99 % {np.percentile(v[:, i], 99):7.1f}   95 % {np.percentile(v[:, i], 95):7.1f}   middle {np.median(v[:, i]):6.1f}')
    top = sorted(rows.items(), key=lambda r: -r[1][2])[:8]; print('  most road:', [(k, *(round(x, 1) for x in v)) for k, v in top])


def check(a=None):
    """dindigul_line.py scenery_check(), and: no water, wood or mapped building in a yard, no elevation step between tiles."""
    idx = read_json(OUT/'index.json'); bad = []
    for tx, tz in idx['scenery_tiles']:
        t = read_json(OUT/'tiles'/f'{tx}_{tz}.json')
        if t['origin'] != [tx*TILE, tz*TILE] or len(base64.b64decode(t['mask'])) != 4096: bad.append(f'bad tile {tx}_{tz}')
    for tx, tz in idx['elevation_tiles']:
        b = (OUT/'elevation'/f'{tx}_{tz}.bin').read_bytes()
        if len(b) != 4+129*129*2 or b[:4] != b'KDEM': bad.append(f'bad elevation {tx}_{tz}')
    tilesets = {tuple(k) for k in idx['scenery_tiles']}
    ground = lambda k: next((r/'elevation'/f'{k[0]}_{k[1]}.bin' for r in [OUT, *OTHERS] if (r/'elevation'/f'{k[0]}_{k[1]}.bin').exists()), None)
    holes = {k for k in keys_near(TILE, 1150.0) if k not in tilesets and not any((d/'tiles'/f'{k[0]}_{k[1]}.json').exists() for d in OTHERS)}
    if holes: bad.append(f'{len(holes)} tiles missing within 1,150 m of a track: {sorted(holes)[:6]}')
    keys = keys_near(DEM_TILE, 2600.0); gone = [k for k in keys if ground(k) is None]
    if gone: bad.append(f'{len(gone)} elevation tiles missing: {gone[:6]}')
    grid = {k: np.frombuffer(ground(k).read_bytes()[4:], '<i2').reshape(129, 129) for k in keys if ground(k)}; worst = 0
    for (x, z), g in grid.items():
        for other, mine, theirs in (((x+1, z), g[:, -1], lambda o: o[:, 0]), ((x, z+1), g[-1], lambda o: o[0])):
            if other in grid: worst = max(worst, int(np.abs(mine.astype(int)-theirs(grid[other])).max()))
    if worst > 1: bad.append(f'the ground steps by {worst/10} m between two elevation tiles')
    print('\n'.join(bad) or f'OK: {len(tilesets)} tiles, {len(idx["elevation_tiles"])} elevation tiles, no hole, no step', flush=True)
    return not bad


STEPS = dict(read=lambda a: read(), built=lambda a: built(), terrain=lambda a: terrain(), tiles=tiles, index=index, horizon=horizon, border=border, density=density, check=check)
if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('step', choices=list(STEPS)); ap.add_argument('--only', choices=['yards', 'rest']); ap.add_argument('--near')
    a = ap.parse_args(); sys.exit(1 if STEPS[a.step](a) is False else 0)
