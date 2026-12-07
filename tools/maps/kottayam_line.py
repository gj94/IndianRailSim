"""Ernakulam–Kottayam–Kayamkulam as a second line of the Kerala Coast map.

Reuses the coastal OSM extract (.local/kerala-route/rails.json). The line has its
own chainage axis starting at its junction with the coast line at Ernakulam.
Near both junctions it is laid beside the coast line (reconstructed), then
follows the mapped track. Station roads come from the route-research tables
(platform counts); their positions and throats are reconstructed.

Outputs:
  data/routes/kerala_coast/lines/kottayam.json   railway-defining data
  data/routes/kerala_inland/{elevation,tiles}    scenery only
Steps: plan, terrain, features, tiles.
"""
from __future__ import annotations
import argparse, heapq, json, math, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import kerala_route as kr
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter1d, percentile_filter
from shapely.geometry import LineString, Point, box
from shapely.prepared import prep

COAST = ROOT/'data/routes/kerala_coast'
LINE = COAST/'lines/kottayam.json'
INLAND = ROOT/'data/routes/kerala_inland'
WORK = ROOT/'.local/kottayam'
SPACING = 5.3
# Coast-frame positions of the two junction points (see sim/layouts/kerala_coast.gd).
# The mapped Kottayam line leaves Ernakulam Junction's NORTH end, curving east
# past the diesel shed to D Cabin; a train to or from the coast line reverses at
# Ernakulam. It reaches Kayamkulam's north end from the north-east.
# North: on the coast Up line (lateral -16) beyond the north crossovers.
# South: on the coast Down line (lateral -8.81..0) beyond the north crossovers.
STEM = 60.0
ERS_XLU1 = 744.044 - 792.460511501033 - (45.0 + 208.0)
KYJ_XLD1 = 99977.3
# depot_setback: the stabling fan on the junction's side of each throat starts this
# far beyond the junction, north of where the line has curved clear of it
# (Ernakulam: the line is over 100 m east by 480 m on; Kayamkulam: by 300 m on).
NORTH = dict(station='ERS', end='L', lane='U', stem=STEM, coast_s=round(ERS_XLU1 - STEM - 138.0, 3), coast_lateral=-16.0 - 2*SPACING, heading=-1, depot_setback=740.0)
SOUTH = dict(station='KYJ', end='L', lane='D', stem=STEM, coast_s=round(KYJ_XLD1 - STEM - 185.0, 3), coast_lateral=-8.809 - SPACING, heading=1, depot_setback=700.0)
ANCHORS = ['ERS', 'TRTR', 'PVRD', 'ETM', 'KTYM', 'CGY', 'TRVL', 'CNGR', 'MVLK', 'KYJ']
# code: (register name, km from ERS, platforms, halt)
STATIONS = {
    'TRTR': ('Thrippunithura', 9.7, 2, False), 'KFE': ('Chottanikkara Road', 13.6, 2, True),
    'MNTT': ('Mulanturutti', 17.3, 2, False), 'KPTM': ('Kanjiramittam', 22.3, 2, True),
    'PVRD': ('Piravom Road', 28.7, 3, False), 'VARD': ('Vaikom Road', 34.8, 3, False),
    'KDTY': ('Kaduturutti Halt', 38.3, 2, True), 'KRPP': ('Kuruppanthara', 41.5, 2, False),
    'ETM': ('Ettumanur', 49.3, 3, False), 'KFQ': ('Kumaranallur', 56.4, 2, True),
    'KTYM': ('Kottayam', 59.7, 6, False), 'CGV': ('Chingavanam', 68.0, 3, False),
    'CGY': ('Changanassery', 77.5, 3, False), 'TRVL': ('Tiruvalla', 85.5, 4, False),
    'CNGR': ('Chengannur', 94.7, 3, False), 'CYN': ('Cheriyanad', 100.9, 2, True),
    'MVLK': ('Mavelikara', 107.1, 3, False)}
HINDI = {'TRTR': 'तृप्पूणित्तुरा', 'KFE': 'चोट्टानिक्करा रोड', 'MNTT': 'मुलंतुरुत्ति', 'KPTM': 'कांजिरमट्टम',
    'PVRD': 'पिरवम रोड', 'VARD': 'वैकम रोड', 'KDTY': 'कडुतुरुत्ति', 'KRPP': 'कुरुप्पंतरा', 'ETM': 'एट्टुमानूर',
    'KFQ': 'कुमारनल्लूर', 'KTYM': 'कोट्टयम', 'CGV': 'चिंगवनम', 'CGY': 'चंगनाश्शेरी', 'TRVL': 'तिरुवल्ला',
    'CNGR': 'चेंगन्नूर', 'CYN': 'चेरियनाड', 'MVLK': 'मावेलिक्करा'}
LOCAL = {'VARD': 'വൈക്കം റോഡ്', 'KDTY': 'കടുത്തുരുത്തി'}


def coast():
    route = json.loads((COAST/'route.json').read_text(encoding='utf-8'))
    pts = np.asarray(route['alignment'], dtype=float)
    return route, pts, np.asarray(route['chainage'], dtype=float)


def coast_xyz(pts, chain, s):
    """Coast alignment at chainage s; straight beyond its ends, as in the layout."""
    if s < chain[0]:
        d = (pts[1]-pts[0])/(chain[1]-chain[0]); p = pts[0]+d*(s-chain[0]); return [p[0], p[2], pts[0][1]]
    if s > chain[-1]:
        d = (pts[-1]-pts[-2])/(chain[-1]-chain[-2]); p = pts[-1]+d*(s-chain[-1]); return [p[0], p[2], pts[-1][1]]
    return [float(np.interp(s, chain, pts[:, 0])), float(np.interp(s, chain, pts[:, 2])), float(np.interp(s, chain, pts[:, 1]))]


def coast_point(pts, chain, s, lateral):
    """Coast alignment at chainage s, offset `lateral` (positive is right of +s)."""
    p = coast_xyz(pts, chain, s); a = coast_xyz(pts, chain, s-2.5); b = coast_xyz(pts, chain, s+2.5)
    dx = b[0]-a[0]; dz = b[1]-a[1]; n = math.hypot(dx, dz)
    return [p[0] - dz/n*lateral, p[1] + dx/n*lateral, p[2]]


def coast_heading(pts, chain, s, sign):
    a = coast_xyz(pts, chain, s-2.5); b = coast_xyz(pts, chain, s+2.5)
    dx = b[0]-a[0]; dz = b[1]-a[1]; n = math.hypot(dx, dz)
    return [sign*dx/n, sign*dz/n]


def hermite(p0, t0, p1, t1, count, scale=1.0):
    out = []
    length = math.dist(p0, p1)*scale
    for i in range(1, count):
        t = i/count; t2 = t*t; t3 = t2*t
        out.append([(2*t3-3*t2+1)*p0[k] + (t3-2*t2+t)*length*t0[k] + (-2*t3+3*t2)*p1[k] + (t3-t2)*length*t1[k] for k in range(2)])
    return out


def min_radius(shape, step=3):
    best = float('inf')
    for i in range(step, len(shape)-step):
        a, b, c = shape[i-step], shape[i], shape[i+step]
        area = abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))*.5
        if area > 1e-6: best = min(best, math.dist(a, b)*math.dist(b, c)*math.dist(c, a)/(4*area))
    return best


def unit(a, b):
    d = [b[0]-a[0], b[1]-a[1]]; n = math.hypot(*d)
    return [d[0]/n, d[1]/n]


def building_face(code, out, codes):
    """At these stations the stand-in building stands beyond road 4 (-17.8 m),
    whose only face is towards road 1: give road 4 a second face on the
    building side (docs/station-fixes-2026-12-01.md, 1 December 2026)."""
    if code in codes:
        for road in out:
            if road['road'] == 4: road['platform_sides'] = [1, -1]
    return out


def roads(platforms, halt):
    """U main on the line's centre (lateral 0), D main 5.3 m to its left (east
    when heading south): left-hand running. Loops form islands with their main."""
    d = dict(offset=-SPACING, road=1, lane='D', service='main', platform_side=-1, platform_width=3.43)
    u = dict(offset=0.0, road=2, lane='U', service='main', platform_side=1, platform_width=3.43)
    out = [d, u]
    if halt or platforms <= 2: return out
    out.append(dict(offset=12.5, road=3, lane='U', service='loop', platform_side=-1, platform_width=3.43))
    if platforms >= 4:
        out.append(dict(offset=-SPACING-12.5, road=4, lane='D', service='loop', platform_side=1, platform_width=3.43))
    if platforms >= 5:
        out.append(dict(offset=12.5+SPACING, road=5, lane='U', service='loop', platform_side=1, platform_width=3.43))
    if platforms >= 6:
        out.append(dict(offset=-SPACING-12.5-SPACING, road=6, lane='D', service='loop', platform_side=-1, platform_width=3.43))
    for r in out:
        r['evidence'] = 'Platform count from route research (India Rail Info); position and throat reconstructed'
    return out


def plan():
    data = json.loads((kr.CACHE/'rails.json').read_text(encoding='utf-8'))
    route, cpts, cchain = coast()
    graph = defaultdict(list); points = {}; segments = {}; main_nodes = set()
    for w in data['ways']:
        if w['tags'].get('railway') != 'rail' or w['tags'].get('gauge', '1676') != '1676': continue
        penalty = 5.0 if w['tags'].get('service') else 1.0
        for node, p in zip(w['nodes'], w['points']):
            points[node] = p
            if penalty == 1: main_nodes.add(node)
        for a, b in zip(w['nodes'], w['nodes'][1:]):
            d = math.dist(points[a], points[b])
            graph[a].append((b, d*penalty)); graph[b].append((a, d*penalty))
            segments[min(a, b), max(a, b)] = w
    ids = sorted(main_nodes); tree = cKDTree([points[n] for n in ids])
    anchors = []
    for ref in ANCHORS:
        choices = [s for s in data['stations'] if s['tags'].get('ref') == ref and s['tags'].get('station') != 'subway']
        if ref == 'ERS': choices = [s for s in choices if 'Junction' in s['tags'].get('name', '')]
        assert len(choices) == 1, (ref, choices)
        anchors.append(ids[tree.query(choices[0]['point'])[1]])
    def turn_ok(u, v, x):
        # A train cannot reverse at a junction: no doubling back.
        a1 = (points[v][0]-points[u][0], points[v][1]-points[u][1]); a2 = (points[x][0]-points[v][0], points[x][1]-points[v][1])
        den = math.hypot(*a1)*math.hypot(*a2)
        return den == 0 or (a1[0]*a2[0]+a1[1]*a2[1])/den >= .5
    path = [anchors[0]]
    for end in anchors[1:]:
        # Dijkstra over directed track states (came from, at). Each leg may
        # leave its station either way; a retraced joint is trimmed below.
        first = (None, path[-1])
        queue = [(0, first)]; distances = {first: 0}; previous = {}; goal = None
        while queue:
            d, state = heapq.heappop(queue)
            if state[1] == end: goal = state; break
            if d > distances[state]: continue
            for nxt, cost in graph[state[1]]:
                # Doubling back is only taken where the mapped track offers nothing else.
                if state[0] is not None and not turn_ok(state[0], state[1], nxt): cost += 5000.0
                following = (state[1], nxt)
                if d+cost < distances.get(following, float('inf')):
                    distances[following] = d+cost; previous[following] = state; heapq.heappush(queue, (d+cost, following))
        if goal is None: raise ValueError(f'Disconnected OSM railway: {path[-1]} to {end}')
        part = []
        while goal != first: part.append(goal[1]); goal = previous[goal]
        part.reverse()
        while len(path) > 1 and part and path[-2] == part[0]:
            path.pop(); part.pop(0)
        path.extend(part)
    for u, v, x in zip(path, path[1:], path[2:]):
        if not turn_ok(u, v, x): print('SHARP TURN left in the selected path at', points[v], flush=True)
    raw = np.array([points[n] for n in path])
    rcum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(raw, axis=0), axis=1))]
    # Resample the mapped path at 5 m for distance tests against the coast line.
    rs = np.arange(0, rcum[-1], 5.0)
    real = np.stack([np.interp(rs, rcum, raw[:, i]) for i in range(2)], axis=1)
    coast_line = LineString(cpts[:, [0, 2]])
    # Reconstructed junction approaches. North: straight beside the coast line
    # for the turnouts, then a link curving east onto the mapped track. South:
    # a link from the mapped track onto the point beside the coast Down line.
    north = [coast_point(cpts, cchain, s, NORTH['coast_lateral'])[:2] for s in np.arange(NORTH['coast_s'], NORTH['coast_s']-115.0, -5.0)]
    far = np.array([coast_line.distance(Point(p)) for p in real[-1200:]])
    south = [coast_point(cpts, cchain, SOUTH['coast_s'], SOUTH['coast_lateral'])[:2]]
    end_heading = coast_heading(cpts, cchain, SOUTH['coast_s'], 1)
    h0 = unit(north[-2], north[-1]); right = [-h0[1], h0[0]]
    def arc(radius, sweep):
        centre = [north[-1][k] + radius*right[k] for k in range(2)]; out = []
        for i in range(1, int(radius*sweep/4)+1):
            t = i*4/radius
            out.append([centre[k] + radius*(-right[k]*math.cos(t) + h0[k]*math.sin(t)) for k in range(2)])
        return out
    # Search the link shapes for the gentlest curves.
    best = None
    for radius in (240.0, 260.0, 280.0, 300.0):
        for sweep in np.radians([80, 90, 100, 110, 120]):
            turn = arc(radius, sweep)
            for join in (2000, 2300, 2600, 2900, 3200):
                for scale in (.7, 1.0, 1.3):
                    a = int(join/5)
                    link = hermite(turn[-1], unit(turn[-2], turn[-1]), real[a].tolist(), unit(real[a], real[a+1]), max(4, int(math.dist(turn[-1], real[a])/4)), scale)
                    shape = north[-3:] + turn + link + real[a:a+30].tolist()
                    score = (min(min_radius(shape[len(north[-3:])+len(turn)-2:]), radius), -join)
                    if best is None or score > best[0]: best = (score, turn, link, a, radius, math.degrees(sweep), join)
    _, n_turn, n_link, a, n_radius, n_sweep, n_join = best
    print(f'north link: arc R={n_radius:.0f} m through {n_sweep:.0f} deg, joins mapped path at {n_join} m, tightest beyond the arc {best[0][0]:.0f} m', flush=True)
    best = None
    for clear in (250.0, 320.0, 400.0, 500.0, 650.0, 800.0):
        b = len(real) - 1200 + int(np.argmax(far < clear))
        for scale in (.5, .7, .85, 1.0, 1.2, 1.4):
            link = hermite(real[b-1].tolist(), unit(real[b-2], real[b-1]), south[0], end_heading, max(4, int(math.dist(real[b-1], south[0])/4)), scale)
            score = (min(700.0, min_radius(real[b-30:b].tolist() + link + south)), -clear)
            if best is None or score > best[0]: best = (score, link, b, clear)
    _, s_link, b, s_clear = best
    print(f'south link: leaves the mapped path {s_clear:.0f} m from the coast line (path {rs[b]:.0f} m), tightest {best[0][0]:.0f} m', flush=True)
    middle = real[a:b].tolist()
    north = north + n_turn
    NORTH_JOIN_USED = n_join
    plan_pts = np.array(north + n_link + middle + s_link + south)
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(plan_pts, axis=0), axis=1))]
    samples = np.r_[np.arange(0, cum[-1], 5.0), cum[-1]]
    linear = np.stack([np.interp(samples, cum, plan_pts[:, i]) for i in range(2)], axis=1)
    # Same reconstruction as the coast: 40 m Gaussian, tapered to nothing at the junctions.
    target = gaussian_filter1d(linear, 8.0, axis=0, mode='nearest')
    taper = np.clip(np.minimum(samples/300, (samples[-1]-samples)/300), 0, 1); taper = taper*taper*(3-2*taper)
    smooth = linear + (target-linear)*taper[:, None]
    print('largest plan smoothing', round(float(np.linalg.norm(smooth-linear, axis=1).max()), 2), 'm', flush=True)
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(smooth, axis=0), axis=1))]
    line = LineString(smooth)
    # Rail heights: the coast's beside it, an SRTM-derived profile elsewhere.
    dem = kr.Elevation()
    ground = dem.sample(smooth[:, 0], smooth[:, 1])
    rail = gaussian_filter1d(percentile_filter(ground, 25, size=81), 45, mode='nearest') + 1.2
    rail = np.maximum(rail, 4.5)
    y_north = coast_xyz(cpts, cchain, NORTH['coast_s'])[2]; y_south = coast_xyz(cpts, cchain, SOUTH['coast_s'])[2]
    for i, s in enumerate(chain):
        for at, y in ((s, y_north), (chain[-1]-s, y_south)):
            if at < 900:
                blend = np.clip((at-100)/800, 0, 1); blend = blend*blend*(3-2*blend)
                rail[i] = y*(1-blend) + rail[i]*blend
    for _ in range(2):
        for i in range(1, len(rail)): rail[i] = min(rail[i], rail[i-1]+.0625)
        for i in range(len(rail)-2, -1, -1): rail[i] = min(rail[i], rail[i+1]+.0625)
    grade = np.abs(np.diff(rail)/np.maximum(np.diff(chain), 1e-6)).max()
    print(f'alignment {chain[-1]/1000:.3f} km; rail {rail.min():.1f}..{rail.max():.1f} m; steepest {grade*100:.2f}%', flush=True)
    ers_offset = 744.044 - NORTH['coast_s']
    stations = []; operations = []; signs = {}
    for code, (name, km, platforms, halt) in STATIONS.items():
        s = next(x for x in data['stations'] if x['tags'].get('ref') == code)
        p = Point(s['point']); d = line.distance(p); at = line.project(p)
        assert d < 150, (code, d)
        local = s['tags'].get('name:ml', LOCAL.get(code, ''))
        stations.append(dict(code=code, name=name, local_name=local, osm_id=s['id'], lon=s['lon'], lat=s['lat'], s=round(at, 3),
            distance=round(d, 2), point=s['point'], height=round(float(np.interp(at, chain, rail)), 2),
            km_from_ers=round((at+ers_offset)/1000, 3), halt=halt, major=code == 'KTYM', line='kottayam'))
        operations.append(dict(code=code, through=halt, roads=building_face(code, roads(platforms, halt), ('TRVL',)), passenger_open=True,
            register_platforms=platforms, register_code=code, register_name=name, register_km=km,
            source='Route research (India Rail Info platform counts, official km); OSM 2026-10-06 station position',
            geometry_scope='Reconstructed roads and throats; road numbers are game IDs, not official platform numbers.'))
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=HINDI[code], display_code=code)
    order = np.argsort([s['s'] for s in stations])
    stations = [stations[i] for i in order]; operations = [operations[i] for i in order]
    assert [s['code'] for s in stations] == list(STATIONS), [s['code'] for s in stations]
    codes = ['ERS'] + [s['code'] for s in stations] + ['KYJ']
    at = {s['code']: s['s'] for s in stations}
    sections = []
    for a_code, b_code in zip(codes, codes[1:]):
        sections.append(dict(a=a_code, b=b_code, start=round(at.get(a_code, 0.0)+500, 3), end=round(at.get(b_code, float(chain[-1]))-500, 3),
            tracks=2, parallel_offset=-SPACING, down_offset=-SPACING, up_offset=0, line='kottayam'))
    # Mapped bridges and tunnels on the selected path, in this line's chainage.
    spans = []
    for a_node, b_node in zip(path, path[1:]):
        w = segments[min(a_node, b_node), max(a_node, b_node)]
        if not (w['tags'].get('bridge') or w['tags'].get('tunnel')): continue
        pa = Point(points[a_node]); pb = Point(points[b_node])
        if line.distance(pa) > 30 or line.distance(pb) > 30: continue
        lo, hi = sorted([line.project(pa), line.project(pb)])
        if spans and spans[-1]['osm_id'] == w['id']: spans[-1]['end'] = round(hi, 3)
        else: spans.append(dict(start=round(lo, 3), end=round(hi, 3), osm_id=w['id'], tags=w['tags']))
    bridges = []
    for sp in spans:
        if sp['tags'].get('bridge') and sp['tags'].get('bridge') != 'no':
            bridges.append(dict(start=round(sp['start']-6, 3), end=round(sp['end']+6, 3), mapped_bridge=True, sources=[str(sp['osm_id'])], water_height=None))
    bridges.sort(key=lambda b: b['start'])
    merged = []
    for br in bridges:
        if merged and br['start'] <= merged[-1]['end']:
            merged[-1]['end'] = max(merged[-1]['end'], br['end']); merged[-1]['sources'] += br['sources']
        else: merged.append(br)
    result = dict(id='kottayam', name='Ernakulam–Kottayam–Kayamkulam', length_m=round(float(chain[-1]), 3),
        mapped_length_m=round(float(rcum[-1]), 3), source=data['source'], source_md5=data['md5'],
        junctions=dict(north=NORTH, south=SOUTH),
        # Trains from the line that terminate at Ernakulam face the coast single
        # line: they stable in a fan off the south throat, clear of that line.
        terminal_depots=[dict(station='ERS', end='R', replaces='RM')],
        reconstruction=dict(north_link_to_path_m=NORTH_JOIN_USED, north_arc_radius_m=n_radius, south_link_from_path_m=round(float(rs[b]), 1),
            note='Game station throats are longer than the real ones, so both junctions sit further out than the mapped points; smooth reconstructed links join them to the mapped track. 40 m Gaussian plan smoothing; SRTM-derived grade-limited rail profile. Not surveyed.'),
        stations=stations, sections=sections, spans=spans, bridges=merged, operations=dict(stations=operations), signs=signs,
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(smooth, rail)],
        chainage=[round(float(s), 3) for s in chain],
        attribution='Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.')
    kr.write_json(LINE, result)
    WORK.mkdir(parents=True, exist_ok=True)
    kr.write_json(WORK/'alignment.json', dict(alignment=[[round(float(p[0]), 3), round(float(p[1]), 3)] for p in smooth]))
    print(len(stations), 'stations;', len(spans), 'mapped spans;', len(merged), 'bridges')
    for s in stations: print(s['code'], s['name'], round(s['s']/1000, 3), s['km_from_ers'], s['distance'], s['height'])


def terrain():
    line_data = json.loads(LINE.read_text(encoding='utf-8'))
    pts = np.asarray(line_data['alignment'], dtype=float)
    line = LineString(pts[:, [0, 2]])
    dem = kr.Elevation()
    area = prep(line.buffer(11000, quad_segs=4))
    (INLAND/'elevation').mkdir(parents=True, exist_ok=True)
    lowx, lowz, highx, highz = line.buffer(11000).bounds; tiles = []
    for tx in range(math.floor(lowx/4096), math.floor(highx/4096)+1):
        for tz in range(math.floor(lowz/4096), math.floor(highz/4096)+1):
            if not area.intersects(box(tx*4096, tz*4096, (tx+1)*4096, (tz+1)*4096)): continue
            if (COAST/'elevation'/f'{tx}_{tz}.bin').exists(): continue
            xx, zz = np.meshgrid(np.arange(129)*32+tx*4096, np.arange(129)*32+tz*4096)
            y = np.rint(dem.sample(xx, zz)*10).clip(-32767, 32767).astype('<i2')
            (INLAND/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+y.tobytes())
            tiles.append([tx, tz])
    index = json.loads((INLAND/'index.json').read_text(encoding='utf-8')) if (INLAND/'index.json').exists() else {}
    index['elevation_tiles'] = tiles
    kr.write_json(INLAND/'index.json', index)
    print('TERRAIN', len(tiles), 'new elevation tiles', flush=True)


def features():
    """The coast's feature extraction over this line's corridor. Near the
    junctions it also covers the coast corridor, so a shared tile is complete."""
    line_data = json.loads(LINE.read_text(encoding='utf-8'))
    pts = np.asarray(line_data['alignment'], dtype=float)[:, [0, 2]]
    route, cpts, cchain = coast()
    line = LineString(pts)
    shared = LineString(cpts[:, [0, 2]]).buffer(1800, quad_segs=4).intersection(line.buffer(4500, quad_segs=4))
    corridor = line.simplify(2).buffer(1800, quad_segs=4).union(shared)
    kr.CACHE_OUT = WORK
    original = kr.LineString
    class Corridor:
        """Stand-in so kr.features() uses this corridor instead of a buffered line."""
        def __init__(self, *_): pass
        def simplify(self, *_): return self
        def buffer(self, *_, **__): return corridor
    cache = kr.CACHE
    try:
        kr.LineString = lambda coords: Corridor() if len(coords) > 10000 else original(coords)
        (WORK/'alignment.json').write_text(json.dumps(dict(alignment=pts.tolist())), encoding='utf-8')
        kr.CACHE = WORK
        kr.features()
    finally:
        kr.LineString = original; kr.CACHE = cache


def tiles():
    line_data = json.loads(LINE.read_text(encoding='utf-8'))
    dem = kr.Elevation()
    cache, out, elevation = kr.CACHE, kr.OUT, kr.Elevation
    try:
        kr.CACHE = WORK; kr.OUT = INLAND; kr.Elevation = lambda: dem
        index = json.loads((INLAND/'index.json').read_text(encoding='utf-8')) if (INLAND/'index.json').exists() else {}
        kr.write_json(INLAND/'route.json', dict(alignment=line_data['alignment']))
        kr.tiles()
        made = json.loads((INLAND/'route.json').read_text(encoding='utf-8'))
        index['scenery_tiles'] = made['scenery_tiles']; index['feature_counts'] = made['feature_counts']
        index['attribution'] = line_data['attribution']
        kr.write_json(INLAND/'index.json', index)
        (INLAND/'route.json').unlink()
    finally:
        kr.CACHE, kr.OUT, kr.Elevation = cache, out, elevation


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['plan', 'terrain', 'features', 'tiles'])
    step = parser.parse_args().step
    dict(plan=plan, terrain=terrain, features=features, tiles=tiles)[step]()
