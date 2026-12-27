"""What really stands beside the line, from open data (docs/open-trackside-data.md).

Turns two downloads into the scenery data the game loads over its own reconstruction:
  buildings   Google Open Buildings v3 polygons (CC BY 4.0)      -> houses, annexes, sheds, halls
  trees       WRI / Meta canopy height map v2, 1.2 m (CC BY 4.0) -> trees with heights, an 8 m cover grid

  <64-bit python 3.13> tools/maps/open_trackside.py --data=<open-data folder> --name=kollam_kayamkulam
      --from=101022 --to=141660 [--line=kottayam]

--line: another line than the coast's, by its file in data/routes/kerala_coast/lines (chainages are that line's own).

--data holds buildings/*-stretch.csv, trees/*.tif and python/ (numpy, rasterio, pyproj, shapely).
Writes data/scenery/open_trackside/<name>.bin and .json; game/open_trackside.gd reads them.
Everything is decided here except what only the built railway knows (platform and yard roads,
station sites, signals, ground falls): the game tests those as it places each thing.
"""
import csv, glob, json, math, os, struct, sys, zlib
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ARGS = dict(a[2:].split('=', 1) if '=' in a else (a[2:], '1') for a in sys.argv[1:] if a.startswith('--'))
DATA = os.path.abspath(ARGS['data'])
sys.path.insert(0, os.path.join(DATA, 'python'))
import numpy as np
import rasterio
import shapely
import shapely.ops
import shapely.wkt
from pyproj import Transformer
from rasterio.windows import from_bounds
from shapely import affinity
from shapely.geometry import LineString, Polygon, box
from shapely.strtree import STRtree

ORIGIN = (642000.0, 1102000.0)      # EPSG:32643, z grows southward
TILE = 512
CORRIDOR = 220.0                    # game/railway_render_budget.gd CORRIDOR_WIDTH: tiles with houses and trees
LANDSCAPE = 1500.0                  # tiles that get the cover grid only
BOUNDARY = 14.6                     # nearest a house may stand to a running line's reference alignment
TRUNK = 9.0                         # nearest a trunk may stand to it
ROAD_HALF = {'motorway': 5.0, 'trunk': 4.5, 'primary': 4.0, 'secondary': 3.25, 'tertiary': 2.75, 'residential': 2.25,
             'unclassified': 2.0, 'living_street': 2.0, 'service': 1.8, 'footway': .75, 'path': .5, 'track': 1.4}
to_ll = Transformer.from_crs('EPSG:32643', 'EPSG:4326', always_xy=True)
to_m = Transformer.from_crs('EPSG:4326', 'EPSG:32643', always_xy=True)
to_web = Transformer.from_crs('EPSG:32643', 'EPSG:3857', always_xy=True)


def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def alignment(line='coast'):
    r = load(ROOT + '/data/routes/kerala_coast/' + ('route.json' if line == 'coast' else f'lines/{line}.json'))
    a = np.array(r['alignment'], float)
    return r, a[:, [0, -1]], np.array(r['chainage'], float)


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


def main():
    name = ARGS['name']
    lo, hi = float(ARGS['from']), float(ARGS['to'])
    route, A, C = alignment(ARGS.get('line', 'coast'))
    sel = (C >= lo) & (C <= hi)
    near_line = LineString(A[(C >= lo - 3000) & (C <= hi + 3000)][::2])
    others = []
    for f in ['coast'] + [os.path.basename(p)[:-5] for p in glob.glob(ROOT + '/data/routes/kerala_coast/lines/*.json')]:
        if f != ARGS.get('line', 'coast'):
            others.append(LineString(alignment(f)[1][::2]))
    centre = LineString(A[sel][::2])
    others = [o for o in others if o.distance(centre) < 2500]
    rail = shapely.unary_union([near_line] + others) if others else near_line
    shapely.prepare(rail)
    print('line %.1f km, %d further lines close to it' % ((hi - lo) / 1000, len(others)))

    corridor, landscape = set(), set()
    x0, y0, x1, y1 = centre.buffer(LANDSCAPE).bounds
    for i in range(int(x0 // TILE), int(x1 // TILE) + 1):
        for j in range(int(y0 // TILE), int(y1 // TILE) + 1):
            b = box(i * TILE, j * TILE, (i + 1) * TILE, (j + 1) * TILE)
            d = b.distance(centre)
            if d <= CORRIDOR:
                corridor.add((i, j))
            elif d <= LANDSCAPE:
                landscape.add((i, j))
    # A tile belongs to one pack: what another file already covers is left to it.
    taken = set()
    for f in glob.glob(ROOT + '/data/scenery/open_trackside/*.json'):
        if os.path.basename(f) != name + '.json':
            taken |= set(tuple(map(int, k.split('_'))) for k, v in load(f)['tiles'].items() if v[3])
    corridor -= taken
    landscape -= taken | corridor
    print('tiles: %d with houses and trees, %d with cover only' % (len(corridor), len(landscape)))

    # ---- the map's own features (absolute metres)
    roads, water, osm, mapped_rails, platforms = [], [], {}, [], []
    reach = set((i + a, j + b) for i, j in corridor for a in (-1, 0, 1) for b in (-1, 0, 1))
    masks = {}
    for key in sorted(reach):
        p = tile_path(key)
        if not p:
            continue
        t = load(p)
        ox, oy = t['origin']
        for f in t['features']:
            g, tags = f['geometry'], f.get('tags', {})
            if f['kind'] == 'road':
                half = ROAD_HALF.get(tags.get('highway', ''), 2.0)
                if half < 1.5 or tags.get('highway') in ('proposed', 'construction', 'steps', 'pedestrian') or tags.get('tunnel', 'no') != 'no':
                    continue
                for l in lines(g):
                    if len(l) > 1:
                        roads.append((LineString([(ox + q[0], oy + q[1]) for q in l]), half, tags.get('highway', '')))
            elif f['kind'] == 'water':
                for q in polygons(g):
                    if len(q[0]) > 3:
                        water.append(Polygon([(ox + v[0], oy + v[1]) for v in q[0]], [[(ox + v[0], oy + v[1]) for v in h] for h in q[1:] if len(h) > 3]).buffer(0))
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
                        osm.setdefault(f['id'], (tags, []))[1].append(Polygon([(ox + v[0], oy + v[1]) for v in q[0]]).buffer(0))
    road_zone = STRtree([r[0].buffer(r[1] + .75, cap_style='flat') for r in roads])
    road_shapes = road_zone.geometries
    water_tree = STRtree(water)
    rail_zone = STRtree([r.buffer(5.0) for r in mapped_rails] + [p.buffer(1.0) for p in platforms])
    road_tree = STRtree([r[0] for r in roads])

    # ---- the canopy raster over the whole stretch, sampled in the game's axes
    tifs = [rasterio.open(f) for f in sorted(glob.glob(DATA + '/trees/*.tif'))]

    def canopy(gx0, gy0, nx, ny, step):
        """Canopy height (m) at the centres of a step-metre grid, bilinear."""
        X, Y = np.meshgrid(gx0 + (np.arange(nx) + .5) * step, gy0 + (np.arange(ny) + .5) * step)
        wx, wy = to_web.transform(X + ORIGIN[0], ORIGIN[1] - Y)
        out = np.zeros(X.shape, np.float32)
        for t in tifs:
            b, res = t.bounds, t.res[0]
            if wx.max() < b.left or wx.min() > b.right or wy.max() < b.bottom or wy.min() > b.top:
                continue
            col, row = (wx - b.left) / res - .5, (b.top - wy) / res - .5
            c0, r0 = int(max(0, math.floor(col.min()) - 1)), int(max(0, math.floor(row.min()) - 1))
            c1, r1 = int(min(t.width, math.ceil(col.max()) + 2)), int(min(t.height, math.ceil(row.max()) + 2))
            if c1 - c0 < 2 or r1 - r0 < 2:
                continue
            a = t.read(1, window=((r0, r1), (c0, c1))).astype(np.float32)
            a[a > 60] = 0
            inside = (col >= 0) & (col <= t.width - 1) & (row >= 0) & (row <= t.height - 1)
            u, v = np.clip(col - c0, 0, a.shape[1] - 1.001), np.clip(row - r0, 0, a.shape[0] - 1.001)
            iu, iv = u.astype(int), v.astype(int)
            fu, fv = u - iu, v - iv
            h = (a[iv, iu] * (1 - fu) + a[iv, iu + 1] * fu) * (1 - fv) + (a[iv + 1, iu] * (1 - fu) + a[iv + 1, iu + 1] * fu) * fv
            out[inside] = h[inside]
        return out

    # ---- buildings
    raw = []
    ix0, iy0 = min(k[0] for k in corridor) * TILE - 40, min(k[1] for k in corridor) * TILE - 40
    ix1, iy1 = (max(k[0] for k in corridor) + 1) * TILE + 40, (max(k[1] for k in corridor) + 1) * TILE + 40
    for f in sorted(glob.glob(DATA + '/buildings/*-stretch.csv')):
        with open(f, encoding='utf-8', newline='') as h:
            rows = [r for r in csv.reader(h)]
        la, lo_ = np.array([float(r[0]) for r in rows]), np.array([float(r[1]) for r in rows])
        e, n = to_m.transform(lo_, la)
        gx, gy = e - ORIGIN[0], ORIGIN[1] - n
        for r, x, y in zip(rows, gx, gy):
            if x < ix0 or x > ix1 or y < iy0 or y > iy1 or (int(x // TILE), int(y // TILE)) not in reach:
                continue
            g = shapely.wkt.loads(r[4])
            for q in getattr(g, 'geoms', [g]):
                E, N = to_m.transform(*q.exterior.coords.xy)
                p = Polygon([(u - ORIGIN[0], ORIGIN[1] - v) for u, v in zip(E, N)]).buffer(0)
                if p.area > 4:
                    raw.append((p, float(r[3])))
    print('open buildings read near the corridor:', len(raw))
    why = Counter()

    # A mapped (OSM) building is kept when the open data has no better drawing of it: landmarks,
    # stations and named uses always; a plain outline goes when the open data covers it.
    raw_tree = STRtree([p for p, _ in raw])
    kept_osm, dropped = [], []
    KEEP = {'temple', 'shrine', 'church', 'chapel', 'cathedral', 'mosque', 'religious', 'train_station', 'station'}
    for oid, (tags, parts) in osm.items():
        shape = shapely.unary_union(parts)
        if shape.is_empty:
            continue
        special = tags.get('building') in KEEP or tags.get('amenity') == 'place_of_worship'
        hit = [k for k in raw_tree.query(shape) if raw[k][0].intersection(shape).area > .25 * min(raw[k][0].area, shape.area)]
        if special or not hit:
            kept_osm.append(shape)
            why['mapped building kept'] += 1
        else:
            dropped.append(oid)
            why['mapped building redrawn from the open data'] += 1
            use = tags.get('building', 'yes')
            if use not in ('yes', 'house', 'detached', 'residential') or 'building:levels' in tags:
                for k in hit:
                    raw[k] = (raw[k][0], raw[k][1], tags) if len(raw[k]) == 2 else raw[k]
    kept_tree = STRtree(kept_osm)

    order = sorted(range(len(raw)), key=lambda k: -raw[k][0].area)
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

    for index in order:
        poly, conf = raw[index][0], raw[index][1]
        tags = raw[index][2] if len(raw[index]) > 2 else {}
        key = (int(poly.centroid.x // TILE), int(poly.centroid.y // TILE))
        if key not in corridor:
            continue
        d = poly.distance(rail)
        if poly.centroid.distance(rail) < 9.5 and poly.area < 400:
            why['on the railway (shelters, wagons)'] += 1
            continue
        if hits(kept_tree, poly, .15 * poly.area):
            why['a mapped building stands there'] += 1
            continue
        parts = decompose(poly, 4 if poly.area < 900 else 6)
        main_part = True
        for cx, cy, w, dd, angle in parts:
            p = rect_polygon(cx, cy, w, dd, angle)
            # Off the railway's own land: the boundary walls stand 12-13.6 m from the alignment.
            dist = p.distance(rail)
            if dist < BOUNDARY:
                near = rail.interpolate(rail.project(p.centroid)) if rail.geom_type == 'LineString' else shapely.ops.nearest_points(rail, p.centroid)[0]
                ux, uy = p.centroid.x - near.x, p.centroid.y - near.y
                n = math.hypot(ux, uy)
                gap = BOUNDARY - dist + .05
                if gap > 4.5 or n < 1:
                    why['too near the track'] += 1
                    continue
                p = affinity.translate(p, ux / n * gap, uy / n * gap)
                cx, cy = p.centroid.x, p.centroid.y
                if p.distance(rail) < BOUNDARY - .4:
                    why['too near the track'] += 1
                    continue
                why['moved off railway land'] += 1
            shift = push(p)
            if shift is None:
                # Too deep in the road for a shift: a smaller building may still fit.
                small = rect_polygon(cx, cy, w * .72, dd * .72, angle)
                shift = push(small) if w * dd > 45 else None
                if shift is None:
                    why['on a mapped road'] += 1
                    continue
                w, dd, p = w * .72, dd * .72, small
                why['made smaller beside a road'] += 1
            if shift != [0.0, 0.0]:
                p = affinity.translate(p, *shift)
                cx, cy = cx + shift[0], cy + shift[1]
                why['moved off a road'] += 1
            if hits(water_tree, p, .5):
                why['in mapped water'] += 1
                continue
            if hits(rail_zone, p, .3):
                why['on a mapped siding or platform'] += 1
                continue
            # Neighbours: shrink towards the free side rather than stand in one another.
            over = [q for q in neighbours(p) if q.intersects(p) and q.intersection(p).area > .1]
            if over:
                rest = p.difference(shapely.unary_union(over).buffer(.12))
                rest = max(getattr(rest, 'geoms', [rest]), key=lambda g: g.area) if not rest.is_empty else rest
                if rest.is_empty or rest.area < max(6, .35 * p.area):
                    why['inside another'] += 1
                    continue
                again = decompose(rest, 1)
                if not again or again[0][2] * again[0][3] < 6:
                    why['inside another'] += 1
                    continue
                cx, cy, w, dd, angle = again[0]
                p = rect_polygon(cx, cy, w, dd, angle)
                if any(q.intersection(p).area > .3 for q in neighbours(p) if q.intersects(p)):
                    why['inside another'] += 1
                    continue
                why['trimmed against a neighbour'] += 1
            if hits(kept_tree, p, .3):
                why['a mapped building stands there'] += 1
                continue
            if min(w, dd) < 1.8 or w * dd < 6:
                why['too small'] += 1
                continue
            accept(p, dict(x=cx, y=cy, w=w, d=dd, a=angle, area=w * dd, whole=poly.area, main=main_part, conf=conf, tags=tags,
                           rail=p.distance(rail), poly=p))
            main_part = False

    # ---- what each is: storeys, use and which way it faces
    centres = np.array([(b['x'], b['y']) for b in placed])
    from_cell = {}
    for k, b in enumerate(placed):
        from_cell.setdefault((int(b['x'] // 100), int(b['y'] // 100)), []).append(k)
    stations = [(np.array(s['point']), 1.0 if s['major'] else (.35 if s['halt'] else .55)) for s in route['stations'] if lo - 3000 < s['s'] < hi + 3000]

    def noise(b, salt):
        v = zlib.crc32(struct.pack('<iii', round(b['x'] * 2), round(b['y'] * 2), salt))
        return (v % 100003) / 100003.0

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
                face = (q.x - b['x'], q.y - b['y'], roads[k][2], dd - roads[k][1])
        b['face'] = face
        area, roll = b['area'], noise(b, 1)
        use = b['tags'].get('building', '')
        big = b['whole'] > 420 and b['area'] > 260
        long_hall = b['w'] / b['d'] > 1.5 and b['area'] > 260 and b['town'] < .75
        front_gap = face[3] - b['d'] * .5 if face else 99
        street = face is not None and face[2] in ('trunk', 'primary', 'secondary', 'tertiary', 'unclassified') and front_gap < 7
        if use in ('industrial', 'warehouse', 'shed') and area > 60 or long_hall and use not in ('school', 'college', 'hospital', 'apartments', 'commercial', 'hotel') and roll < .72:
            b['kind'], b['storeys'] = HALL, 1
        elif big or b['area'] > 260 or use in ('school', 'college', 'hospital', 'apartments', 'commercial', 'hotel', 'public', 'university') and area > 120:
            b['kind'] = BLOCK
            b['storeys'] = 1 + int(roll < .8) + int(roll < .25 + .3 * b['town']) + int(roll < .25 * b['town'] and area > 200)
        elif area < 21 or min(b['w'], b['d']) < 3.6:
            b['kind'], b['storeys'] = (SHED if b['main'] else ANNEXE), 1
        elif not b['main']:
            b['kind'], b['storeys'] = ANNEXE, 1
        else:
            b['kind'] = SHOP if street and roll < (.25 + .75 * b['town'] if face[2] != 'unclassified' else .05 + .5 * b['town']) else HOUSE
            two = .04 if area < 55 else (.16 if area < 85 else (.38 if area < 130 else .55))
            b['storeys'] = 2 if noise(b, 2) < two + .25 * b['town'] else 1
            if b['kind'] == SHOP and noise(b, 3) < b['town'] - .45:
                b['storeys'] += 1
        if str(b['tags'].get('building:levels', '')).isdigit():
            b['storeys'] = max(1, min(8, int(b['tags']['building:levels'])))
        # Front side as a quarter turn from the long axis: 0 +long, 1 +short, 2 -long, 3 -short (z-down axes).
        b['front'] = 0
        if face:
            fx, fy = face[0], face[1]
        else:
            q = shapely.ops.nearest_points(rail, c)[0]
            fx, fy = b['x'] - q.x, b['y'] - q.y
        scores = [math.cos(b['a'] + k * math.pi / 2) * fx + math.sin(b['a'] + k * math.pi / 2) * fy for k in range(4)]
        b['front'] = int(np.argmax(scores))

    kinds = Counter(('house', 'annexe', 'shed', 'hall', 'shop', 'block')[b['kind']] for b in placed)
    print('placed', len(placed), dict(kinds), 'two storeys and more', sum(b['storeys'] > 1 for b in placed))
    for k, v in why.most_common():
        print('   %-46s %d' % (k, v))

    # ---- trees
    by_tile = {}
    for b in placed:
        by_tile.setdefault((int(b['x'] // TILE), int(b['y'] // TILE)), []).append(b)
    all_tree = STRtree([b['poly'] for b in placed] + kept_osm)
    out_dir = ROOT + '/data/scenery/open_trackside'
    os.makedirs(out_dir, exist_ok=True)
    blob, index = bytearray(), {}
    totals = Counter()
    heights = []
    for key in sorted(corridor | landscape):
        ox, oy = key[0] * TILE, key[1] * TILE
        full = key in corridor
        H = canopy(ox - 16, oy - 16, 544, 544, 1.0) if full else None
        coarse = H[16:-16, 16:-16] if full else canopy(ox, oy, 256, 256, 2.0)
        n = coarse.shape[0] // 64
        cells = coarse.reshape(64, n, 64, n).swapaxes(1, 2).reshape(64, 64, n * n)
        over = cells > 2.5
        share = over.mean(2)
        mean = np.where(over.any(2), (cells * over).sum(2) / np.maximum(1, over.sum(2)), 0)
        cover = np.stack([np.clip(share * 255, 0, 255), np.clip(mean * 5, 0, 255)]).round().astype(np.uint8).tobytes()
        trees = []
        if full:
            trees = find_trees(H)
            keep = []
            if len(trees):
                X, Y = trees[:, 0] - 16 + ox, trees[:, 1] - 16 + oy
                inside = (trees[:, 0] >= 16) & (trees[:, 0] < 528) & (trees[:, 1] >= 16) & (trees[:, 1] < 528)
                pts = shapely.points(X, Y)
                dist = shapely.distance(pts, rail)
                for k in np.nonzero(inside)[0]:
                    x, y, h, r, peak = X[k], Y[k], trees[k, 2], trees[k, 3], trees[k, 4]
                    if dist[k] < TRUNK:
                        totals['tree on railway land'] += 1
                        continue
                    pt = pts[k]
                    moved = clear_trunk(pt, all_tree, .9)
                    if moved is None:
                        totals['tree under a roof'] += 1
                        continue
                    if moved is not pt:
                        x, y = moved.x, moved.y
                    if any(roads[q][0].distance(moved) < roads[q][1] + .9 for q in road_tree.query(moved.buffer(6))):
                        totals['tree in a road'] += 1
                        continue
                    if water_tree.query(moved, predicate='within').size:
                        totals['tree in water'] += 1
                        continue
                    keep.append((x - ox, y - oy, h, r, peak))
                    heights.append(h)
            trees = keep
            print('.', end='', flush=True)
        record = bytearray()
        mine = by_tile.get(key, []) if full else []
        # Houses of the next tiles that stand within 10 m of this one: their ground is taken here too.
        border = []
        if full:
            b_ = box(ox - 10, oy - 10, ox + TILE + 10, oy + TILE + 10)
            for k in all_tree.query(b_):
                if k < len(placed) and (int(placed[k]['x'] // TILE), int(placed[k]['y'] // TILE)) != key and placed[k]['poly'].distance(box(ox, oy, ox + TILE, oy + TILE)) < 8:
                    border.append(placed[k])
        record += struct.pack('<HHH', len(mine), len(border), len(trees))
        for b in mine + border:
            record += struct.pack('<hhHHHBBBB', round((b['x'] - ox) * 40), round((b['y'] - oy) * 40), round(b['w'] * 100), round(b['d'] * 100),
                                  round(b['a'] / math.pi * 65535) & 65535, b['kind'], b['storeys'], b['front'], round(b['town'] * 255))
        for x, y, h, r, peak in trees:
            record += struct.pack('<HHBBB', max(0, min(65023, round(x * 127))), max(0, min(65023, round(y * 127))), min(255, round(h * 5)), min(255, round(r * 20)), min(255, max(0, round(peak * 20))))
        record += cover
        packed = zlib.compress(bytes(record), 9)
        index['%d_%d' % key] = [len(blob), len(packed), len(record), 1 if full else 0]
        blob += packed
        totals['trees'] += len(trees)
        totals['houses'] += len(mine)
    with open(f'{out_dir}/{name}.bin', 'wb') as f:
        f.write(blob)
    with open(f'{out_dir}/{name}.json', 'w', encoding='utf-8', newline='\n') as f:
        json.dump(dict(name=name, version=1, chainage=[lo, hi], tiles=index, dropped=sorted(dropped),
                       attribution=['Buildings: Google Open Buildings v3, CC BY 4.0',
                                    'Canopy: High Resolution Canopy Height Maps v2, WRI and Meta, CC BY 4.0; source imagery (c) 2016 Vantor']), f, separators=(',', ':'))
    h = np.array(heights)
    print(dict(totals))
    print('tree heights p5/50/95: %s, per corridor tile %.0f trees, %.0f houses' % (np.percentile(h, [5, 50, 95]).round(1), totals['trees'] / len(corridor), totals['houses'] / len(corridor)))
    print('written %.2f MB + %.2f MB index' % (len(blob) / 1e6, os.path.getsize(f'{out_dir}/{name}.json') / 1e6))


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


if __name__ == '__main__':
    main()
