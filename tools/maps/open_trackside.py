"""What really stands beside the lines, from open data (docs/open-trackside-data.md).

Turns the downloads into the scenery data the game loads over its own reconstruction:
  buildings   Google Open Buildings v3 polygons (CC BY 4.0)      -> houses, annexes, sheds, halls, far houses
  trees       WRI / Meta canopy height map v2, 1.2 m (CC BY 4.0) -> trees with heights, an 8 m cover grid
  coconuts    Descals and others 2023, closed groves (CC BY 4.0) -> part of what names a tree's kind

  <64-bit python 3.13> tools/maps/open_trackside.py [--only=coast_0,kozhikode_-20] [--jobs=6] [--data=<open-map folder>] [--python=<folder>]

One run makes every line again; --only makes the named packs (or all whose name starts so, as "coast") and
leaves the others as they are. tools/maps/open_trackside_sources.py fetches, checks and clips the downloads first.
Writes assets/open_trackside/<pack>.bin and index.json; game/open_trackside.gd reads them (the format is
described at pack_tile() below). Everything is decided here except what only the built railway knows
(platform and yard roads, station sites, signals, ground falls): the game tests those as it places each thing.
"""
import base64, csv, json, math, os, re, struct, sys, time, zlib
from collections import Counter
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from open_trackside_sources import ARGS, BLOCK as PIXELS, DATA, ORIGIN, ROOT, TILE, axes, load, pieces, tiles, to_m, to_web
import numpy as np
import rasterio
import shapely
import shapely.ops
import shapely.wkt
from shapely import affinity
from shapely.geometry import LineString, Polygon, box
from shapely.strtree import STRtree
import open_trackside_heights as M
import open_trackside_trees as T

OUT = os.path.abspath(ARGS.get('out', ROOT + '/assets/open_trackside')).replace('\\', '/')
STRETCH = 20000.0                   # metres of line in a pack
NEAR = 305.0                        # houses are drawn whole to here (game REACH), farther out as far houses
BOUNDARY = 14.6                     # nearest a house may stand to a running line's reference alignment
LOOP_SIDE = 6.5                     # nearest a house may stand to the middle of any other track (loops, yards)
TALL_TRUNK = 12.5                   # trunks of trees over 6 m: the boundary wall's line
TRUNK = 9.0                         # nearest a trunk may stand to it
CITIES = ('ERS', 'ERN', 'TCR', 'CLT', 'TVC', 'CBE', 'MDU')   # where an unmeasured big building is a tall one
ROAD_HALF = {'motorway': 5.0, 'trunk': 4.5, 'primary': 4.0, 'secondary': 3.25, 'tertiary': 2.75, 'residential': 2.25,
             'unclassified': 2.0, 'living_street': 2.0, 'service': 1.8, 'footway': .75, 'path': .5, 'track': 1.4}
MAIN_ROADS = ('motorway', 'trunk', 'primary', 'secondary')
STREETS = ('tertiary', 'residential', 'unclassified', 'living_street')
KEEP = {'temple', 'shrine', 'church', 'chapel', 'cathedral', 'mosque', 'religious', 'train_station', 'station'}


def tile_path(key):
    """The tile the game reads: a further line's tile replaces the coast's of the same key."""
    best = None
    for root in ('coast', 'inland', 'north', 'palakkad', 'nilambur', 'guruvayur', 'dindigul', 'pollachi'):
        p = f'{ROOT}/data/routes/kerala_{root}/tiles/{key[0]}_{key[1]}.json'
        if os.path.exists(p):
            best = p
    return best


def polygons(geometry):
    if geometry['type'] == 'Polygon':
        return [geometry['coordinates']]
    return geometry['coordinates'] if geometry['type'] == 'MultiPolygon' else []


def lines(geometry):
    if geometry['type'] == 'LineString':
        return [geometry['coordinates']]
    return geometry['coordinates'] if geometry['type'] == 'MultiLineString' else []


# ---------------------------------------------------------------- footprints -> rectangles

def rectangle(poly):
    """Minimum rotated rectangle: centre, long side, short side, angle of the long side."""
    r = poly.minimum_rotated_rectangle
    c = list(r.exterior.coords)
    a, b = math.dist(c[0], c[1]), math.dist(c[1], c[2])
    along = (c[1][0] - c[0][0], c[1][1] - c[0][1]) if a >= b else (c[2][0] - c[1][0], c[2][1] - c[1][1])
    return r.centroid.x, r.centroid.y, max(a, b), min(a, b), math.atan2(along[1], along[0]) % math.pi


def rect_polygon(cx, cy, w, d, angle):
    ca, sa = math.cos(angle), math.sin(angle)
    return Polygon([(cx + x * w * ca - y * d * sa, cy + x * w * sa + y * d * ca) for x, y in ((-.5, -.5), (.5, -.5), (.5, .5), (-.5, .5))])


def biggest_rectangle(grid):
    """Largest all-true rectangle of a boolean grid: (area, x0, y0, x1, y1)."""
    h = np.zeros(grid.shape[1], int)
    best = (0, 0, 0, 0, 0)
    for y in range(grid.shape[0]):
        h = np.where(grid[y], h + 1, 0)
        stack = []
        for x in range(len(h) + 1):
            now = h[x] if x < len(h) else 0
            start = x
            while stack and stack[-1][1] >= now:
                start, tall = stack.pop()
                if tall * (x - start) > best[0]:
                    best = (tall * (x - start), start, y - tall + 1, x, y + 1)
            stack.append((start, now))
    return best


def decompose(poly, limit=4):
    """A footprint as up to `limit` rectangles on its own axes, largest first."""
    cx, cy, w, d, angle = rectangle(poly)
    if w * d <= 0:
        return []
    full = poly.area / (w * d)
    if full >= .9:
        # Same area as the mapped shape, not the box round it.
        k = math.sqrt(full)
        return [(cx, cy, w * k, d * k, angle)]
    local = affinity.rotate(affinity.translate(poly, -cx, -cy), -angle, origin=(0, 0), use_radians=True)
    step = .5 if w < 60 else 1.0
    nx, ny = max(1, round(w / step)), max(1, round(d / step))
    xs = (np.arange(nx) + .5) / nx * w - w / 2
    ys = (np.arange(ny) + .5) / ny * d - d / 2
    X, Y = np.meshgrid(xs, ys)
    grid = shapely.contains_xy(local, X, Y)
    out, whole = [], grid.sum()
    while len(out) < limit and grid.sum() > whole * .07:
        area, x0, y0, x1, y1 = biggest_rectangle(grid)
        rw, rd = (x1 - x0) / nx * w, (y1 - y0) / ny * d
        if rw * rd < 7 or min(rw, rd) < 2.0:
            break
        lx, ly = (x0 + x1) / 2 / nx * w - w / 2, (y0 + y1) / 2 / ny * d - d / 2
        ca, sa = math.cos(angle), math.sin(angle)
        a = angle
        if rd > rw:
            rw, rd, a = rd, rw, (angle + math.pi / 2) % math.pi
        out.append((cx + lx * ca - ly * sa, cy + lx * sa + ly * ca, rw, rd, a))
        grid[y0:y1, x0:x1] = False
    return out or [(cx, cy, w * math.sqrt(full), d * math.sqrt(full), angle)]


HOUSE, ANNEXE, SHED, HALL, SHOP, BLOCK = range(6)
USES = ('', 'school', 'hospital', 'worship', 'industry', 'flats', 'shops', 'hotel', 'public', 'farm')


def use_of(tags):
    """What the map says a building is for: an index into USES."""
    b, a = tags.get('building', ''), tags.get('amenity', '')
    if b in ('school', 'college', 'university', 'kindergarten') or a in ('school', 'college', 'university', 'kindergarten'):
        return 1
    if b in ('hospital', 'clinic') or a in ('hospital', 'clinic', 'doctors'):
        return 2
    if b in KEEP - {'train_station', 'station'} or a == 'place_of_worship':
        return 3
    if b in ('industrial', 'warehouse', 'manufacture', 'factory'):
        return 4
    if b in ('apartments', 'dormitory'):
        return 5
    if b in ('commercial', 'retail', 'office', 'supermarket', 'kiosk') or 'shop' in tags or a in ('bank', 'restaurant', 'cafe', 'pharmacy', 'fuel'):
        return 6
    if b == 'hotel' or tags.get('tourism') in ('hotel', 'guest_house'):
        return 7
    if b in ('public', 'civic', 'government', 'fire_station', 'train_station') or a in ('townhall', 'police', 'post_office', 'community_centre', 'library', 'courthouse'):
        return 8
    if b in ('farm', 'farm_auxiliary', 'barn', 'cowshed'):
        return 9
    return 0


# ---------------------------------------------------------------- which tiles belong together

def plan():
    """Every pack: {name: {near, far, axis, lo, hi}}. A tile belongs to the line nearest its middle
    and to that line's stretch, so it lies in one pack only, however the lines cross."""
    A = axes()
    near, far = tiles(A)
    keys = sorted(near | far)
    P = shapely.points((np.array(keys) + .5) * TILE)
    tree, whose = pieces(A)
    at, piece = tree.query_nearest(P, all_matches=False)
    best = np.zeros(len(keys), int)
    best[at] = whose[piece]
    out = {}
    for n, a in enumerate(A):
        m = np.nonzero(best == n)[0]
        if not len(m):
            continue
        s = np.interp(shapely.line_locate_point(a.coarse, P[m]), [0, a.coarse.length], [a.chainage[0], a.chainage[-1]])
        for k, c in zip(m, s):
            lo = math.floor(c / STRETCH) * STRETCH
            u = out.setdefault('%s_%d' % (a.name, lo / 1000), dict(near=set(), far=set(), axis=a.name, lo=lo, hi=lo + STRETCH))
            u['near' if keys[k] in near else 'far'].add(keys[k])
    return A, near, out


class Canopy:
    """The canopy raster in the game's axes. Ground no block was fetched for is an error, not open land."""
    def __init__(self):
        self.files = []
        for f in sorted(os.listdir(DATA + '/trees')):
            if f.endswith('.blocks.json'):
                s = rasterio.open(f'{DATA}/trees/{f[:-12]}.tif')
                self.files.append((s, set(map(tuple, load(f'{DATA}/trees/{f}')['blocks']))))

    def grid(self, gx0, gy0, nx, ny, step):
        """Canopy height (m) at the centres of a step-metre grid, bilinear."""
        X, Y = np.meshgrid(gx0 + (np.arange(nx) + .5) * step, gy0 + (np.arange(ny) + .5) * step)
        wx, wy = to_web.transform(X + ORIGIN[0], ORIGIN[1] - Y)
        out, known = np.zeros(X.shape, np.float32), np.zeros(X.shape, bool)
        for t, blocks in self.files:
            b, res = t.bounds, t.res[0]
            if wx.max() < b.left or wx.min() > b.right or wy.max() < b.bottom or wy.min() > b.top:
                continue
            col, row = (wx - b.left) / res - .5, (b.top - wy) / res - .5
            inside = (col >= -.5) & (col <= t.width - .5) & (row >= -.5) & (row <= t.height - .5)
            if not inside.any():
                continue
            c0, r0 = int(max(0, math.floor(col.min()) - 1)), int(max(0, math.floor(row.min()) - 1))
            c1, r1 = int(min(t.width, math.ceil(col.max()) + 2)), int(min(t.height, math.ceil(row.max()) + 2))
            ci, ri = np.clip(col[inside], 0, t.width - 1).astype(int) // PIXELS, np.clip(row[inside], 0, t.height - 1).astype(int) // PIXELS
            for q in set(zip(ci.tolist(), ri.tolist())):
                if q not in blocks:
                    raise SystemExit('canopy block %s of %s was never fetched (x %.0f z %.0f)' % (q, t.name, gx0, gy0))
            a = t.read(1, window=((r0, r1), (c0, c1))).astype(np.float32)
            a[a > 60] = 0
            u, v = np.clip(col - c0, 0, a.shape[1] - 1.001), np.clip(row - r0, 0, a.shape[0] - 1.001)
            iu, iv = u.astype(int), v.astype(int)
            fu, fv = u - iu, v - iv
            h = (a[iv, iu] * (1 - fu) + a[iv, iu + 1] * fu) * (1 - fv) + (a[iv + 1, iu] * (1 - fu) + a[iv + 1, iu + 1] * fu) * fv
            out[inside] = h[inside]
            known |= inside
        if not known.all():
            raise SystemExit('no canopy file covers x %.0f z %.0f' % (gx0, gy0))
        return out


class Tracks:
    """Every track and platform the game lays (tools/open_trackside_tracks.gd), the loops and yards too, which no file of the map has."""
    def __init__(self):
        path = DATA + '/tracks.json'
        if not os.path.exists(path):
            raise SystemExit('no %s: run tools/open_trackside_tracks.gd first (docs/open-trackside-data.md)' % path)
        d = load(path)
        self.pieces = []
        for line in d['tracks']:
            c = np.array(LineString(line).simplify(.03).coords) if len(line) > 1 else []
            for k in range(0, len(c) - 1, 8):
                self.pieces.append(LineString(c[k:k + 9]))
        self.tree = STRtree(self.pieces)
        self.platforms = [Polygon(q).buffer(0) for q in d['platforms'] if len(q) > 3]

    def distance(self, shapes):
        """How far each shape is from the nearest track."""
        i, d = self.tree.query_nearest(shapes, return_distance=True, all_matches=False)
        out = np.full(len(shapes), 1e9)
        out[i[0]] = d
        return out

    def nearest(self, p):
        """(nearest point of a track, distance)"""
        at = shapely.ops.nearest_points(self.pieces[self.tree.query_nearest(p, all_matches=False)[0]], p)[0]
        return at, at.distance(p)


_shared = {}


def shared():
    """What every pack a process makes needs once."""
    if not _shared:
        A, near, packs = plan()
        _shared.update(axes=A, near=near, packs=packs, country=T.Country(A), groves=T.Groves(), canopy=Canopy(), heights=M.Heights(), tracks=Tracks())
    return _shared


def make(name):
    """One pack: its houses, trees and grids. Returns what the index and the report need."""
    began = time.time()
    G = shared()
    pack, country = G['packs'][name], G['country']
    corridor, landscape = pack['near'], pack['far']
    whole = box(*[f(k[i] for k in corridor | landscape) * TILE + o for f, i, o in ((min, 0, -5000), (min, 1, -5000), (max, 0, 5512), (max, 1, 5512))])
    rail = shapely.unary_union([a.line.intersection(whole) for a in G['axes'] if a.line.intersects(whole)])
    shapely.prepare(rail)
    ring = {(i + a, j + b) for i, j in corridor for a in (-1, 0, 1) for b in (-1, 0, 1)}
    # Houses of the next pack's seam tiles are settled here too, the same way as there, and then left to it.
    settle = ring & G['near']
    reach = {(i + a, j + b) for i, j in settle for a in (-1, 0, 1) for b in (-1, 0, 1)}

    # ---- the map's own features (absolute metres)
    roads, water, sea, osm, mapped_rails, platforms, masks, land = [], [], [], {}, [], [], {}, []
    seen = set()
    for key in sorted(reach):
        p = tile_path(key)
        if not p:
            continue
        t = load(p)
        ox, oy = t['origin']
        m = np.frombuffer(base64.b64decode(t.get('mask', '')), np.uint8)
        if m.size == 4096:
            masks[key] = m.reshape(64, 64)
        for f in t['features']:
            g, tags = f['geometry'], f.get('tags', {})
            if f['kind'] == 'road':
                half = ROAD_HALF.get(tags.get('highway', ''), 2.0)
                if half < 1.5 or tags.get('highway') in ('proposed', 'construction', 'steps', 'pedestrian') or tags.get('tunnel', 'no') != 'no':
                    continue
                for l in lines(g):
                    if len(l) > 1:
                        roads.append((LineString([(ox + q[0], oy + q[1]) for q in l]), half, tags.get('highway', '')))
            elif f['kind'] in ('water', 'land'):
                for q in polygons(g):
                    if len(q[0]) > 3:
                        shape = Polygon([(ox + v[0], oy + v[1]) for v in q[0]], [[(ox + v[0], oy + v[1]) for v in h] for h in q[1:] if len(h) > 3]).buffer(0)
                        if f['kind'] == 'land':
                            k = {'industrial': 4, 'commercial': 6, 'retail': 6, 'education': 1, 'religious': 3}.get(tags.get('landuse'), 1 if tags.get('amenity') in ('school', 'college') else 0)
                            if k:
                                land.append((shape, k))
                        else:
                            water.append(shape)
                            if tags.get('water') == 'sea' or tags.get('natural') == 'coastline':
                                sea.append(shape)
            elif f['kind'] == 'rail' and tags.get('railway') == 'rail':
                for l in lines(g):
                    if len(l) > 1:
                        mapped_rails.append(LineString([(ox + q[0], oy + q[1]) for q in l]))
            elif f['kind'] == 'platform':
                for q in polygons(g):
                    if len(q[0]) > 3:
                        platforms.append(Polygon([(ox + v[0], oy + v[1]) for v in q[0]]).buffer(0))
            elif f['kind'] == 'building':
                for q in polygons(g):
                    if len(q[0]) > 3:
                        osm.setdefault(f['id'], (tags, [], key))[1].append(Polygon([(ox + v[0], oy + v[1]) for v in q[0]]).buffer(0))
    road_zone = STRtree([r[0].buffer(r[1] + .75, cap_style='flat') for r in roads])
    road_shapes = road_zone.geometries
    road_tree = STRtree([r[0] for r in roads])
    water_tree = STRtree(water)
    sea_tree = STRtree(sea)
    land_tree = STRtree([l[0] for l in land])
    tracks = G['tracks']
    laid = [tracks.pieces[k].buffer(5.0) for k in tracks.tree.query(whole)] + [p.buffer(1.0) for p in tracks.platforms if p.intersects(whole)]
    rail_zone = STRtree([r.buffer(5.0) for r in mapped_rails] + [p.buffer(1.0) for p in platforms] + laid)
    laid_tree = STRtree(laid)

    # ---- the open buildings: near ones as outlines, the rest as far houses
    want = corridor | landscape
    raw, distant = [], {}
    for sq in sorted({(i >> 3, j >> 3) for i, j in want | settle}):
        path = f'{DATA}/clip/{sq[0]}_{sq[1]}.csv'
        if not os.path.exists(path):
            continue
        with open(path, encoding='utf-8', newline='') as h:
            rows = list(csv.reader(h))
        e, n = to_m.transform(np.array([float(r[1]) for r in rows]), np.array([float(r[0]) for r in rows]))
        gx, gy = e - ORIGIN[0], ORIGIN[1] - n
        ki, kj = (gx // TILE).astype(int).tolist(), (gy // TILE).astype(int).tolist()
        dist = shapely.distance(shapely.points(gx, gy), rail)
        for r, i, j, d in zip(rows, ki, kj, dist):
            close = (i, j) in settle and d < NEAR + 60
            if not close and (i, j) not in want:
                continue
            g = shapely.wkt.loads(r[4])
            for q in getattr(g, 'geoms', [g]):
                E, N = to_m.transform(*q.exterior.coords.xy)
                p = Polygon([(u - ORIGIN[0], ORIGIN[1] - v) for u, v in zip(E, N)]).buffer(0)
                if p.area <= 4 or p.geom_type != 'Polygon':
                    continue
                if close and p.distance(rail) <= NEAR:
                    raw.append((p, float(r[3])))
                elif (i, j) in want and p.area > 12:
                    distant.setdefault((i, j), []).append(p)
    why = Counter()

    # A mapped (OSM) building is kept when the open data has no better drawing of it: landmarks,
    # stations and named uses always; a plain outline goes when the open data covers it.
    raw_tree = STRtree([p for p, _ in raw])
    kept_osm, kept_far, dropped = [], [], {}
    tagged = {}
    for oid, (tags, parts, home) in osm.items():
        shape = shapely.unary_union(parts)
        if shape.is_empty:
            continue
        special = tags.get('building') in KEEP or tags.get('amenity') == 'place_of_worship'
        hit = [k for k in raw_tree.query(shape) if raw[k][0].intersection(shape).area > .25 * min(raw[k][0].area, shape.area)]
        # Farther out the game draws no mapped building (geographic_scenery_chunk.gd _building()): the
        # open data's far houses stand there.
        if shape.distance(rail) <= 225 and (special or not hit):
            kept_osm.append(shape)
            why['mapped building kept'] += home in corridor
        else:
            dropped.setdefault(home, []).append(oid)
            why['mapped building redrawn from the open data'] += home in corridor
            if use_of(tags) or tags.get('building', 'yes') not in ('yes', 'house', 'detached', 'residential') or 'building:levels' in tags:
                # The floors of a mapped outline round many buildings (a hospital's ground) are not each one's.
                less = {n: v for n, v in tags.items() if n != 'building:levels'}
                for k in hit:
                    tagged.setdefault(int(k), tags if raw[k][0].area > .35 * shape.area else less)
    kept_tree = STRtree(kept_osm)

    order = sorted(range(len(raw)), key=lambda k: (-raw[k][0].area, raw[k][0].centroid.x))
    placed, grid = [], {}

    def neighbours(p):
        a, b, c, d = p.bounds
        for i in range(int(a // 32), int(c // 32) + 1):
            for j in range(int(b // 32), int(d // 32) + 1):
                yield from grid.get((i, j), ())

    def accept(p, record):
        placed.append(record)
        a, b, c, d = p.bounds
        for i in range(int(a // 32), int(c // 32) + 1):
            for j in range(int(b // 32), int(d // 32) + 1):
                grid.setdefault((i, j), []).append(p)

    def hits(tree, p, least=.05):
        return any(tree.geometries[k].intersection(p).area > least for k in tree.query(p))

    def push(p):
        """Moved off a road by the least shift that clears it (the outlines are off by a metre or two)."""
        total = [0.0, 0.0]
        for _ in range(4):
            worst, move = .05, None
            for k in road_zone.query(p):
                o = road_shapes[k].intersection(p)
                if o.area <= worst:
                    continue
                line = roads[k][0]
                c = p.centroid
                q = line.interpolate(line.project(c))
                dx, dy = c.x - q.x, c.y - q.y
                n = math.hypot(dx, dy)
                if n < .3:
                    return None
                need = roads[k][1] + .8 - p.distance(line) if not p.intersects(line) else roads[k][1] + .8 + 1.2
                worst, move = o.area, (dx / n * need, dy / n * need)
            if move is None:
                return total if math.hypot(*total) <= 3.6 else None
            total[0] += move[0]
            total[1] += move[1]
            if math.hypot(*total) > 3.6:
                return None
            p = affinity.translate(p, *move)
        return None

    roofs_read = {}

    def roof_of(p):
        """The measured heights round a building: (height, presence, corner x, y), or None."""
        c = p.centroid
        key = (int(c.x // TILE), int(c.y // TILE))
        if key not in roofs_read:
            g = G['heights'].grid(key[0] * TILE - 48, key[1] * TILE - 48, TILE + 96, TILE + 96)
            roofs_read[key] = g + (key[0] * TILE - 48, key[1] * TILE - 48) if np.isfinite(g[0]).any() else None
        return roofs_read[key]

    for index in order:
        poly, conf = raw[index]
        tags = tagged.get(index, {})
        key = (int(poly.centroid.x // TILE), int(poly.centroid.y // TILE))
        if key not in settle:
            continue
        mine = key in corridor
        if poly.centroid.distance(rail) < 9.5 and poly.area < 400:
            why['on the railway (shelters, wagons)'] += mine
            continue
        if hits(kept_tree, poly, .15 * poly.area):
            why['a mapped building stands there'] += mine
            continue
        parts = decompose(poly, 4 if poly.area < 900 else 6)
        roof = roof_of(poly)
        number = 0
        for cx, cy, w, dd, angle in parts:
            p = first = rect_polygon(cx, cy, w, dd, angle)
            # Off the railway's own land: the boundary walls stand 12-13.6 m from the alignment.
            dist = p.distance(rail)
            if dist < BOUNDARY:
                near = shapely.ops.nearest_points(rail, p.centroid)[0]
                ux, uy = p.centroid.x - near.x, p.centroid.y - near.y
                n = math.hypot(ux, uy)
                gap = BOUNDARY - dist + .05
                if gap > 4.5 or n < 1:
                    why['too near the track'] += mine
                    continue
                p = affinity.translate(p, ux / n * gap, uy / n * gap)
                cx, cy = p.centroid.x, p.centroid.y
                if p.distance(rail) < BOUNDARY - .4:
                    why['too near the track'] += mine
                    continue
                why['moved off railway land'] += mine
            beside = tracks.distance([p])[0]
            if beside < LOOP_SIDE: # a loop or a yard road
                near = tracks.nearest(p.centroid)[0]
                ux, uy = p.centroid.x - near.x, p.centroid.y - near.y
                n = math.hypot(ux, uy)
                gap = LOOP_SIDE - beside + .05
                p = affinity.translate(p, ux / max(n, .1) * gap, uy / max(n, .1) * gap)
                cx, cy = p.centroid.x, p.centroid.y
                if gap > 4.5 or n < 1 or tracks.distance([p])[0] < LOOP_SIDE - .4 or p.distance(rail) < BOUNDARY - .4:
                    why['too near a loop or a yard road'] += mine
                    continue
                why['moved off a loop or a yard road'] += mine
            shift = push(p)
            if shift is None:
                # Too deep in the road for a shift: a smaller building may still fit.
                small = rect_polygon(cx, cy, w * .72, dd * .72, angle)
                shift = push(small) if w * dd > 45 else None
                if shift is None:
                    why['on a mapped road'] += mine
                    continue
                w, dd, p = w * .72, dd * .72, small
                why['made smaller beside a road'] += mine
            if shift != [0.0, 0.0]:
                p = affinity.translate(p, *shift)
                cx, cy = cx + shift[0], cy + shift[1]
                why['moved off a road'] += mine
            if hits(water_tree, p, .5):
                why['in mapped water'] += mine
                continue
            if hits(rail_zone, p, .3):
                why['on a mapped siding or platform'] += mine
                continue
            # Neighbours: shrink towards the free side rather than stand in one another.
            over = [q for q in neighbours(p) if q.intersects(p) and q.intersection(p).area > .1]
            if over:
                rest = p.difference(shapely.unary_union(over).buffer(.12))
                rest = max(getattr(rest, 'geoms', [rest]), key=lambda g: g.area) if not rest.is_empty else rest
                if rest.is_empty or rest.area < max(6, .35 * p.area):
                    why['inside another'] += mine
                    continue
                again = decompose(rest, 1)
                if not again or again[0][2] * again[0][3] < 6:
                    why['inside another'] += mine
                    continue
                cx, cy, w, dd, angle = again[0]
                p = rect_polygon(cx, cy, w, dd, angle)
                if any(q.intersection(p).area > .3 for q in neighbours(p) if q.intersects(p)):
                    why['inside another'] += mine
                    continue
                why['trimmed against a neighbour'] += mine
            if hits(kept_tree, p, .3):
                why['a mapped building stands there'] += mine
                continue
            if any(roads[k][0].buffer(roads[k][1], cap_style='flat').intersection(p).area > .3 for k in road_zone.query(p)): # trimmed towards the road
                why['on a mapped road'] += mine
                continue
            if min(w, dd) < 1.8 or w * dd < 6:
                why['too small'] += mine
                continue
            # A wing stays in the tile of its main block, wherever its own middle lies.
            if number == 0:
                home = (int(cx // TILE), int(cy // TILE))
            own = M.measure(first, *roof) if roof and len(parts) > 1 else (M.measure(poly, *roof) if roof else 0)
            accept(p, dict(x=cx, y=cy, w=w, d=dd, a=angle, area=w * dd, height=own, whole=poly.area, part=number, outline=index, conf=conf, tags=tags,
                           use=use_of(tags), poly=p, tile=home))
            number += 1

    # ---- what each is: storeys, use, which way it faces, what it stands against
    from_cell = {}
    for k, b in enumerate(placed):
        from_cell.setdefault((int(b['x'] // 100), int(b['y'] // 100)), []).append(k)
    x0, y0, x1, y1 = whole.bounds
    stations = [(np.array(s['point']), 1.0 if s.get('major') else (.35 if s.get('halt') else .55)) for a in G['axes'] for s in a.stations if x0 < s['point'][0] < x1 and y0 < s['point'][1] < y1]

    def chance(b, salt):
        v = zlib.crc32(struct.pack('<iii', round(b['x'] * 2), round(b['y'] * 2), salt))
        return (v % 100003) / 100003.0

    cities = [s['point'] for a in G['axes'] for s in a.stations if s['code'] in CITIES and x0 < s['point'][0] < x1 and y0 < s['point'][1] < y1]
    known = Counter()
    # The far houses' own mapped floors.
    levels, away = {}, [p for ps in distant.values() for p in ps]
    away_tree = STRtree(away)
    for tags, parts, home in osm.values():
        if floors_of(tags):
            shape = shapely.unary_union(parts)
            for k in away_tree.query(shape):
                if away[k].area > .35 * shape.area and away[k].intersection(shape).area > .25 * min(away[k].area, shape.area):
                    levels[id(away[k])] = tags

    all_tree = STRtree([b['poly'] for b in placed] + kept_osm)
    lands = {}

    def region(x, y):
        key = (int(x // TILE), int(y // TILE))
        if key not in lands:
            lands[key] = country.at((key[0] + .5) * TILE, (key[1] + .5) * TILE)
        l = lands[key]
        return 3 if l['tamil'] else (2 if l['dry'] > .25 else (1 if l['up'] > 14 else 0))

    for b in placed:
        i, j = int(b['x'] // 100), int(b['y'] // 100)
        near = [k for a in (-1, 0, 1) for c in (-1, 0, 1) for k in from_cell.get((i + a, j + c), ())]
        near = [k for k in near if math.hypot(placed[k]['x'] - b['x'], placed[k]['y'] - b['y']) < 80]
        built = sum(placed[k]['area'] for k in near) / (math.pi * 80 * 80)
        town = max([w * max(0, 1 - np.hypot(p[0] - b['x'], p[1] - b['y']) / (600 + 1300 * w)) for p, w in stations] + [0])
        b['town'] = max(0.0, min(1.0, built * 1.6 + town * .6))
        # Front: the nearest road, else away from the line.
        best, face = 60.0, None
        c = shapely.Point(b['x'], b['y'])
        for k in road_tree.query(c.buffer(60)):
            dd = roads[k][0].distance(c)
            if dd < best:
                best = dd
                q = roads[k][0].interpolate(roads[k][0].project(c))
                face = (q.x - b['x'], q.y - b['y'], roads[k][2], b['poly'].distance(roads[k][0]) - roads[k][1])
        b['road'] = 0 if not face or face[3] > 25 else (3 if face[2] in MAIN_ROADS else (2 if face[2] in STREETS else 1))
        b['region'] = region(b['x'], b['y'])
        if not b['use'] and b['area'] > 120:
            for k in land_tree.query(c, predicate='within'):
                b['use'] = land[k][1] if land[k][1] != 3 else 0
        area, roll, use = b['area'], chance(b, 1), b['use']
        plain = b['tags'].get('building', '')
        big = b['whole'] > 420 and b['area'] > 260
        long_hall = b['w'] / b['d'] > 1.5 and b['area'] > 260 and b['town'] < .75
        front_gap = face[3] if face else 99
        street = face is not None and face[2] in ('trunk', 'primary', 'secondary', 'tertiary', 'unclassified') and front_gap < 7
        if (use == 4 or plain == 'shed') and area > 60 or long_hall and use not in (1, 2, 5, 6, 7) and roll < .72:
            b['kind'], b['storeys'] = HALL, 1
        elif big or b['area'] > 260 or use in (1, 2, 5, 6, 7, 8) and area > 120:
            b['kind'] = BLOCK
            b['storeys'] = 1 + int(roll < .8) + int(roll < .25 + .3 * b['town']) + int(roll < .25 * b['town'] and area > 200)
        elif area < 21 or min(b['w'], b['d']) < 3.6:
            b['kind'], b['storeys'] = (ANNEXE if b['part'] else SHED), 1
        elif b['part']:
            b['kind'], b['storeys'] = ANNEXE, 1
        else:
            b['kind'] = SHOP if street and roll < (.25 + .75 * b['town'] if face[2] != 'unclassified' else .05 + .5 * b['town']) else HOUSE
            two = .04 if area < 55 else (.16 if area < 85 else (.38 if area < 130 else .55))
            b['storeys'] = 2 if chance(b, 2) < two + .25 * b['town'] else 1
            if b['kind'] == SHOP and chance(b, 3) < b['town'] - .45:
                b['storeys'] += 1
        # A big outline in the middle of a big city, not measured: a guess.
        core = max([1 - math.hypot(p[0] - b['x'], p[1] - b['y']) / 1800 for p in cities] + [0])
        if b['kind'] == BLOCK and core > 0 and use in (0, 5, 6, 7) and area > 180:
            b['storeys'] = max(b['storeys'], 2 + int(b['road'] >= 2) + int(roll * 3.4 * min(1, core * 1.6)))
        # What is measured or mapped goes before every guess.
        floors, b['height'] = settled(b['height'], b['whole'] if not b['part'] else max(area, .4 * b['whole']), b['tags'])
        if use in (1, 3) and floors > 5 and not floors_of(b['tags']):   # a school or a temple of 64 m is a fault in the raster
            floors, b['height'] = 5, 5 * 3 + .8
        if floors:
            b['storeys'], known['mapped' if floors_of(b['tags']) else 'measured'] = floors, known['mapped' if floors_of(b['tags']) else 'measured'] + 1
            if b['part'] and b['kind'] == ANNEXE and floors > 1 and area > 30:
                b['kind'] = BLOCK if area > 130 else HOUSE
            elif b['kind'] == HALL and floors > 2 and use != 4:
                b['kind'] = BLOCK
            elif b['kind'] == HOUSE and floors > 3 and area > 90:
                b['kind'] = BLOCK
            elif b['kind'] == SHED and floors > 1 and area > 16:
                b['kind'] = HOUSE
        # Front side as a quarter turn from the long axis: 0 +long, 1 +short, 2 -long, 3 -short (z-down axes).
        if face:
            fx, fy = face[0], face[1]
        else:
            q = shapely.ops.nearest_points(rail, c)[0]
            fx, fy = b['x'] - q.x, b['y'] - q.y
        b['front'] = int(np.argmax([math.cos(b['a'] + k * math.pi / 2) * fx + math.sin(b['a'] + k * math.pi / 2) * fy for k in range(4)]))
        # A side with another building within half a metre along most of it needs no windows.
        b['party'] = 0
        for k in range(4):
            out, wide = (b['w'], b['d']) if k % 2 == 0 else (b['d'], b['w'])
            u, v = math.cos(b['a'] + k * math.pi / 2), math.sin(b['a'] + k * math.pi / 2)
            strip = rect_polygon(b['x'] + u * (out * .5 + .3), b['y'] + v * (out * .5 + .3), .6, wide * .9, b['a'] + k * math.pi / 2)
            if sum(all_tree.geometries[q].intersection(strip).area for q in all_tree.query(strip) if all_tree.geometries[q] is not b['poly']) > .3 * strip.area + b['poly'].intersection(strip).area:
                b['party'] |= 1 << k

    by_tile = {}
    for b in placed:
        by_tile.setdefault(b['tile'], []).append(b)
    for key, list_ in by_tile.items():
        # Parts of one outline share a number, counted from 1 in each tile.
        number = {}
        for b in list_:
            b['group'] = number.setdefault(b['outline'], len(number) + 1)

    # ---- tile by tile
    blob, index, totals, heights, kinds = bytearray(), {}, Counter(), [], Counter()
    for key in sorted(want):
        ox, oy = key[0] * TILE, key[1] * TILE
        full = key in corridor
        H = G['canopy'].grid(ox - 16, oy - 16, 544, 544, 1.0) if full else None
        coarse = H[16:-16, 16:-16] if full else G['canopy'].grid(ox, oy, 256, 256, 2.0)
        n = coarse.shape[0] // 64
        cells = coarse.reshape(64, n, 64, n).swapaxes(1, 2).reshape(64, 64, n * n)
        over = cells > 2.5
        share = over.mean(2)
        mean = np.where(over.any(2), (cells * over).sum(2) / np.maximum(1, over.sum(2)), 0)
        cover = np.stack([np.clip(share * 255, 0, 255), np.clip(mean * 5, 0, 255)]).round().astype(np.uint8)

        # The country round each 8 m cell, and its setting.
        if key not in lands:
            lands[key] = country.at(ox + 256, oy + 256)
        here = lands[key]
        cx, cz = np.meshgrid(ox + 4 + np.arange(64) * 8.0, oy + 4 + np.arange(64) * 8.0)
        up = country.height(cx, cz)
        grove = T.blur(G['groves'].grid(ox - 64, oy - 64, 80, 8.0), 2.5)[8:-8, 8:-8]
        mine = by_tile.get(key, []) if full else []
        others = distant.get(key, [])
        roofs = np.zeros((64, 64))
        for x, y, area in [(b['x'], b['y'], b['area']) for b in mine] + [(p.centroid.x, p.centroid.y, p.area) for p in others]:
            roofs[min(63, max(0, int((y - oy) // 8))), min(63, max(0, int((x - ox) // 8)))] += area / 64
        built = T.blur(roofs, 3.0)
        wide = lambda a: T.blur(np.asarray(a, float), 2.0)
        weight = np.maximum(wide(share), .02)
        tall = wide(mean * share) / weight
        rough = np.sqrt(np.maximum(0, wide((cells ** 2 * over).mean(2)) / weight - (wide((cells * over).mean(2)) / weight) ** 2))
        mask = masks.get(key)
        if mask is None:
            p = tile_path(key)
            m = np.frombuffer(base64.b64decode(load(p).get('mask', '')), np.uint8) if p else np.zeros(4096, np.uint8)
            mask = m.reshape(64, 64) if m.size == 4096 else np.zeros((64, 64), np.uint8)
        setting = T.settings(here, wide(share), tall, rough, built, grove, up, mask, cx, cz)
        # 32 m cells for the tiles farther out: the setting most of it has, and the coconut palms' share.
        blocks = setting.reshape(16, 4, 16, 4).swapaxes(1, 2).reshape(16, 16, 16)
        most = np.array([[np.bincount(blocks[a, c], minlength=7).argmax() for c in range(16)] for a in range(16)], np.uint8)
        palms = np.clip(np.maximum(here['palm'], np.minimum(.94, 1.5 * grove.reshape(16, 4, 16, 4).mean((1, 3)))) * 255, 0, 255).astype(np.uint8)

        trees = np.zeros((0, 6))
        if full:
            found = T.find_trees(H)
            inside = lambda t: (t[:, 0] >= 16) & (t[:, 0] < 528) & (t[:, 1] >= 16) & (t[:, 1] < 528)
            cell = lambda gx, gz: (np.clip(((gz - 16) // 8).astype(int), 0, 63), np.clip(((gx - 16) // 8).astype(int), 0, 63))
            if (setting == 1).any():
                rows = T.rubber_rows(H, lambda gx, gz: setting[cell(gx, gz)] == 1, ox - 16, oy - 16)
                found = np.concatenate([found[setting[cell(found[:, 0], found[:, 1])] != 1], rows])
            found = found[inside(found)] if len(found) else found
            if len(found):
                found = found[np.argsort(-found[:, 2], kind='stable')]
                X, Z = found[:, 0] - 16 + ox, found[:, 1] - 16 + oy
                pts = shapely.points(X, Z)
                far_from_rail = tracks.distance(pts)
                for k in np.flatnonzero((far_from_rail < 40) & (found[:, 2] > 6)):
                    pts[k] = under_crown(pts[k], found[k], H, ox - 16, oy - 16, tracks)
                near = np.flatnonzero(far_from_rail < 40)
                far_from_rail[near] = tracks.distance(pts[near])
                close = STRtree(pts[near])
                keep, at = [], []
                roofs_near = np.zeros(len(pts), bool)
                q = all_tree.query(shapely.buffer(pts, 1.0))
                roofs_near[q[0]] = True
                road_d = np.full(len(pts), 99.0)
                q = road_tree.query(shapely.buffer(pts, 20))
                if q.size:
                    np.minimum.at(road_d, q[0], shapely.distance(pts[q[0]], road_tree.geometries[q[1]]) - np.array([roads[k][1] for k in q[1]]))
                water_d = np.full(len(pts), 99.0)
                q = water_tree.query(shapely.buffer(pts, 20))
                if q.size:
                    np.minimum.at(water_d, q[0], shapely.distance(pts[q[0]], water_tree.geometries[q[1]]))
                sea_d = np.full(len(pts), 999.0)
                if len(sea):
                    q = sea_tree.query(shapely.buffer(pts, 300))
                    if q.size:
                        np.minimum.at(sea_d, q[0], shapely.distance(pts[q[0]], sea_tree.geometries[q[1]]))
                for k in range(len(pts)):
                    if far_from_rail[k] < 40 and found[k, 2] > 6 and any(near[q] < k and pts[near[q]].distance(pts[k]) < 1.8 for q in close.query(pts[k].buffer(1.8))):
                        totals['tree run together beside the line'] += 1
                        continue
                    if far_from_rail[k] < (TALL_TRUNK - .1 if found[k, 2] > 6 else TRUNK) or hits(laid_tree, pts[k].buffer(.3), 0):
                        totals['tree on railway land'] += 1
                        continue
                    moved = clear_trunk(pts[k], all_tree, .9) if roofs_near[k] else pts[k]
                    if moved is None:
                        totals['tree under a roof'] += 1
                        continue
                    if not (ox <= moved.x <= ox + TILE and oy <= moved.y <= oy + TILE): # a tree is written in its own tile
                        moved = shapely.Point(min(max(moved.x, ox), ox + TILE), min(max(moved.y, oy), oy + TILE))
                    if moved is not pts[k]: # it stepped away from a wall: onto the railway or a road?
                        if tracks.distance([moved])[0] < (TALL_TRUNK - .1 if found[k, 2] > 6 else TRUNK) or hits(laid_tree, moved.buffer(.3), 0):
                            totals['tree on railway land'] += 1
                            continue
                        road_d[k] = min([99.0] + [road_tree.geometries[q].distance(moved) - roads[q][1] for q in road_tree.query(moved.buffer(20))])
                    if road_d[k] < .9:
                        totals['tree in a road'] += 1
                        continue
                    if water_d[k] <= 0:
                        totals['tree in water'] += 1
                        continue
                    keep.append(k)
                    at.append((moved.x, moved.y))
                if keep:
                    keep, at = np.array(keep), np.array(at)
                    f = found[keep]
                    ci = cell(f[:, 0], f[:, 1])
                    what = T.kinds(here, setting[ci], at[:, 0], at[:, 1], f[:, 2], f[:, 3], f[:, 4], grove[ci], built[ci], road_d[keep], water_d[keep], sea_d[keep], up[ci])
                    trees = np.column_stack([at[:, 0] - ox, at[:, 1] - oy, f[:, 2:5], what])
                    heights.append(f[:, 2])
                    kinds.update(T.NAMES[k] for k in what)
        # Houses of the next tiles that stand within 8 m of this one: their ground is taken here too.
        border = []
        if full:
            edge = box(ox, oy, ox + TILE, oy + TILE)
            for k in sorted(all_tree.query(edge.buffer(8))):
                if k < len(placed) and placed[k]['tile'] != key and placed[k]['poly'].distance(edge) < 8:
                    border.append(placed[k])
        others = [p for p in others if not hits(laid_tree, p, .3)]
        if full and others:
            others = [p for p in others if not (len(kept_osm) and hits(kept_tree, p, .15 * p.area))]
        away = [far_house(p, ox, oy, built, region(ox + 1, oy + 1), M.measure(p, *roof_of(p)) if p.area > 35 and roof_of(p) else 0, levels.get(id(p), {})) for p in others]
        known['far ones measured'] += sum(a[8] > 0 for a in away)
        record = pack_tile(ox, oy, mine, border, trees, away, dropped.get(key, []) if full else [], cover, most, palms)
        packed = zlib.compress(record, 9)
        index['%d_%d' % key] = [len(blob), len(packed), len(record), 1 if full else 0]
        blob += packed
        totals['trees'] += len(trees)
        totals['houses'] += len(mine)
        totals['far houses'] += len(away)
    os.makedirs(OUT, exist_ok=True)
    with open(f'{OUT}/{name}.bin', 'wb') as f:
        f.write(blob)
    h = np.concatenate(heights) if heights else np.zeros(1)
    use = Counter(('house', 'annexe', 'shed', 'hall', 'shop', 'block')[b['kind']] for b in placed if b['tile'] in corridor)
    text = '%s: %d + %d tiles, %.1f MB, %.0f s\n   houses %s\n   %s\n   tree height p5/50/95 %s, kinds %s\n   %s' % (
        name, len(corridor), len(landscape), len(blob) / 1e6, time.time() - began, dict(use), dict(totals + known), np.percentile(h, [5, 50, 95]).round(1),
        dict(kinds.most_common()), '; '.join('%s %d' % q for q in why.most_common()))
    return name, index, len(blob), text


def far_house(p, ox, oy, built, where, height, tags):
    cx, cy, w, d, a = rectangle(p)
    k = math.sqrt(p.area / max(1.0, w * d))
    w, d = w * k, d * k
    x, y = min(511.9, max(0, p.centroid.x - ox)), min(511.9, max(0, p.centroid.y - oy))
    v = zlib.crc32(struct.pack('<ii', round(cx * 2), round(cy * 2))) % 1000 / 1000
    crowd = built[int(y // 8), int(x // 8)]
    two = .04 if p.area < 55 else (.16 if p.area < 85 else (.38 if p.area < 130 else .55))
    storeys = 1 + int(v < two + crowd) + int(v < (crowd - .25) * .8) + int(p.area > 260 and v < .3)
    kind = HALL if p.area > 260 and w / d > 1.5 and v > .28 else (BLOCK if p.area > 260 else (SHED if p.area < 21 else HOUSE))
    if kind in (HALL, SHED):
        storeys = 1
    floors, height = settled(height, p.area, tags)
    if floors:
        storeys = floors
        if kind == HALL and floors > 2:
            kind = BLOCK
    return x, y, w, d, a, storeys, kind, where, height


def floors_of(tags):
    v = str(tags.get('building:levels', '')).strip()
    return max(1, min(40, int(float(v)))) if v.replace('.', '', 1).isdigit() and float(v) >= 1 else 0


def settled(height, area, tags):
    """(floors, height to keep) from what is mapped or measured; (0, 0) leaves it to the guess. Checked against
    the floors OpenStreetMap knows (open_trackside_heights.py known): from 200 m2 a height tells the floors well; under
    that it only tells a low roof from a high one, so the floors are kept and the height is not."""
    floors = floors_of(tags)
    if floors:
        return floors, 0
    if height <= 0:
        return 0, 0
    if area >= 200:
        return max(1, round((height - .8) / 3)), height
    if height < 11.75:
        return 1 if height < 6.5 else 2, 0
    return min(round((height - .8) / 3), 2 if area < 45 else (3 if area < 80 else 5)), 0


def pack_tile(ox, oy, mine, border, trees, away, dropped, cover, most, palms):
    """One tile, little-endian (game/open_trackside.gd read()):
      u16 x 5   how many houses, houses of the next tiles near the seam, trees, far houses, mapped buildings replaced
      houses    22 bytes each: s16 x, z (1/40 m from the tile's corner); u16 long and short side (cm); u16 angle of the long side
                (half turn = 65536); u8 kind, storeys, front | party << 2 | road << 6, town (/255), height (0.25 m, 0 not
                measured or no better than the storeys), use, part, region; u16 group; u16 spare
      trees     columns: u16 x, z (1/127 m); u8 height (0.2 m), crown radius (0.05 m), how far it stands out (0.05 m), kind
      far       columns: u16 x, z (1/127 m); u8 long, short side (0.4 m), angle (half turn = 256), kind << 3 | region << 6, storeys
      replaced  u8 letter, u64 number of each mapped building the open data draws better
      grids     64 x 64 u8 canopy share (/255); 64 x 64 u8 its mean height (0.2 m); 16 x 16 u8 setting; 16 x 16 u8 coconut share"""
    out = bytearray(struct.pack('<5H', len(mine), len(border), len(trees), len(away), len(dropped)))
    byte = lambda v: min(255, max(0, round(v)))
    for b in mine + border:
        out += struct.pack('<hhHHHBBBBBBBBHH', round((b['x'] - ox) * 40), round((b['y'] - oy) * 40), round(b['w'] * 100), round(b['d'] * 100),
                           round(b['a'] / math.pi * 65536) & 65535, b['kind'], b['storeys'], b['front'] | b['party'] << 2 | b['road'] << 6,
                           byte(b['town'] * 255), byte(b['height'] * 4), b['use'], b['part'], b['region'], b['group'], 0)
    if len(trees):
        at = np.clip(np.round(trees[:, :2] * 127), 0, 65023).astype('<u2')
        out += at[:, 0].tobytes() + at[:, 1].tobytes()
        for c, k in ((2, 5), (3, 20), (4, 20), (5, 1)):
            out += np.clip(np.round(trees[:, c] * k), 0, 255).astype(np.uint8).tobytes()
    if away:
        f = np.array(away)
        at = np.clip(np.round(f[:, :2] * 127), 0, 65023).astype('<u2')
        out += at[:, 0].tobytes() + at[:, 1].tobytes()
        out += np.clip(np.round(f[:, 2:4] / .4), 1, 255).astype(np.uint8).T.tobytes()
        out += (np.round(f[:, 4] / math.pi * 256).astype(int) & 255).astype(np.uint8).tobytes()
        out += (f[:, 6].astype(int) << 3 | f[:, 7].astype(int) << 6).astype(np.uint8).tobytes() + f[:, 5].astype(np.uint8).tobytes()
    for q in dropped:
        out += struct.pack('<BQ', ord(q[0]), int(q[1:]))
    return bytes(out + cover.tobytes() + most.tobytes() + palms.tobytes())


def main():
    A, near, packs = plan()
    only = [o for o in ARGS.get('only', '').split(',') if o]
    names = [n for n in packs if not only or n in only or any(re.fullmatch(re.escape(o) + r'_-?\d+', n) for o in only)]
    if not names:
        raise SystemExit('no such pack; there are: ' + ' '.join(packs))
    names.sort(key=lambda n: -len(packs[n]['near']))
    os.makedirs(OUT, exist_ok=True)
    path = OUT + '/index.json'
    index = load(path) if only and os.path.exists(path) else dict(version=3, packs=[], tiles={})
    print('%d packs of %d' % (len(names), len(packs)), flush=True)
    done = {}
    with ProcessPoolExecutor(min(len(names), int(ARGS.get('jobs', 6)))) as pool:
        for name, tiles_, size, text in pool.map(make, names):
            print(text, flush=True)
            done[name] = tiles_
    old = {n: {k: v[1:] for k, v in index['tiles'].items() if index['packs'][v[0]] == n} for n in index['packs'] if n not in done and n in packs}
    old.update(done)
    index['packs'] = sorted(old)
    index['tiles'] = {k: [i] + v for i, n in enumerate(index['packs']) for k, v in old[n].items()}
    index['attribution'] = ['Buildings: Google Open Buildings v3, CC BY 4.0',
                            'Canopy: High Resolution Canopy Height Maps v2, WRI and Meta, CC BY 4.0; source imagery (c) 2016 Vantor',
                            'Building heights: Google Open Buildings 2.5D Temporal, 2023, CC BY 4.0',
                            'Coconut groves: Descals 2023, Zenodo 8128183, CC BY 4.0']
    for n in os.listdir(OUT):
        if n.endswith('.bin') and n[:-4] not in index['packs']:
            os.remove(f'{OUT}/{n}')
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(index, f, separators=(',', ':'))
    print('%d packs, %d tiles, %.1f MB' % (len(index['packs']), len(index['tiles']), sum(os.path.getsize(f'{OUT}/{n}.bin') for n in index['packs']) / 1e6))


def under_crown(pt, tree, H, x0, y0, tracks):
    """The trunk of a tree beside the line. The highest point of a crown is seldom its middle, and beside the cleared
    strip it is the edge towards the track: the trunk goes under the middle, and off the railway's own land."""
    a, b, r = int(pt.x - x0), int(pt.y - y0), int(max(3, min(9, tree[3] * 1.6)))
    w = H[max(0, b - r):b + r + 1, max(0, a - r):a + r + 1]
    if w.shape == (2 * r + 1, 2 * r + 1):
        yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
        m = np.where((w > .55 * tree[2]) & (xx ** 2 + yy ** 2 <= r * r), w, 0)
        if m.sum() > 0:
            dx, dy = (xx * m).sum() / m.sum(), (yy * m).sum() / m.sum()
            k = min(1.0, 2.5 / max(.01, math.hypot(dx, dy)))
            pt = shapely.Point(pt.x + dx * k, pt.y + dy * k)
    near, d = tracks.nearest(pt)
    if TRUNK - 2 < d < TALL_TRUNK:
        pt = shapely.Point(near.x + (pt.x - near.x) * TALL_TRUNK / d, near.y + (pt.y - near.y) * TALL_TRUNK / d)
    return pt


def clear_trunk(pt, tree, gap):
    """A trunk beside a wall steps out of the footprint; one well inside a roof is no tree."""
    for _ in range(2):
        near = [tree.geometries[k] for k in tree.query(pt.buffer(gap)) if tree.geometries[k].distance(pt) < gap]
        if not near:
            return pt
        g = near[0]
        edge = g.exterior if g.geom_type == 'Polygon' else g.boundary
        q = edge.interpolate(edge.project(pt))
        inside = g.contains(pt)
        away = pt.distance(q)
        if inside and away > 2.6:
            return None
        dx, dy = (q.x - pt.x, q.y - pt.y) if inside else (pt.x - q.x, pt.y - q.y)
        n = math.hypot(dx, dy)
        if n < .02:
            c = g.centroid
            dx, dy = pt.x - c.x, pt.y - c.y
            n = math.hypot(dx, dy) or 1
        step = (away + gap if inside else gap - away) + .05
        pt = shapely.Point(pt.x + dx / n * step, pt.y + dy / n * step)
    return pt if all(tree.geometries[k].distance(pt) > gap * .7 for k in tree.query(pt.buffer(gap))) else None


if __name__ == '__main__':
    main()
