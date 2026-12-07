"""Ernakulam–Thrissur–Shoranur–Kozhikode: the coast line continued north.

Unlike the Kottayam line this is not a second axis. The mapped main line runs
straight on from Ernakulam Junction's north throat, so the coast line's own
chainage simply continues below zero: Ernakulam Town is near -1.8 km and
Kozhikode near -192 km. Every position north of Ernakulam is a negative coast
chainage, and the map's north portal moves from Ernakulam to Kozhikode.

The first 2.2 km is the straight the game already builds north of Ernakulam
(the stabling lines stand beside it; the mapped track is within 11 m of it).
A reconstructed link then joins the mapped track beyond the stabling roads.

Outputs:
  data/routes/kerala_coast/lines/kozhikode.json   railway-defining data
  data/routes/kerala_north/{elevation,tiles}      scenery only (later steps)
Steps: extract, plan, terrain, features, tiles. `plan` and `terrain` need the
SRTM tiles N10E075, N10E076, N11E075 and N11E076 in the route cache; without
them the rail profile is flat and no elevation tiles are written.
"""
from __future__ import annotations
import argparse, heapq, json, math, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import kerala_route as kr
import kottayam_line as kl
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter1d, percentile_filter
from shapely.geometry import LineString, Point, box
from shapely.prepared import prep

COAST = ROOT/'data/routes/kerala_coast'
LINE = COAST/'lines/kozhikode.json'
NORTH = ROOT/'data/routes/kerala_north'
WORK = ROOT/'.local/north'
BBOX = (75.55, 9.90, 77.05, 11.45)
SPACING = 5.3
# Metres north of coast chainage 0 kept on the existing straight, and the
# furthest stabling road end beside it (Ernakulam's north fans reach -2801).
STRAIGHT = 2200.0
ANCHORS = ['ERS', 'ERN', 'AWY', 'CKI', 'TCR', 'WKI', 'SRR', 'PTB', 'KTU', 'TIR', 'FK', 'CLT']
# Track beyond Kozhikode for its north throat, stabling and the map's portal.
BEYOND = 5200.0
# code: (register name, km from ERS, platforms, platforms on the running lines only)
STATIONS = {
    'ERN': ('Ernakulam Town', 2.5, 2, True), 'IPL': ('Idappally', 8.6, 2, True), 'KLMR': ('Kalamassery', 13.3, 2, False),
    'AWY': ('Aluva', 19.5, 3, False), 'CWR': ('Chovvara', 22.7, 2, True), 'AFK': ('Angamali for Kaladi', 28.6, 3, False),
    'KUC': ('Karukutty', 33.5, 2, False), 'KRAN': ('Koratti Angadi', 38.0, 2, True), 'DINR': ('Divine Nagar', 41.8, 2, True),
    'CKI': ('Chalakudi', 44.1, 3, False), 'IJK': ('Irinjalakuda', 50.2, 2, False), 'NYI': ('Nellayi', 56.7, 2, True),
    'PUK': ('Pudukad', 60.5, 2, False), 'OLR': ('Ollur', 67.5, 2, False), 'TCR': ('Thrissur', 74.0, 4, False),
    'PNQ': ('Punkunnam', 76.4, 2, True), 'MGK': ('Mulankunnathukavu', 83.3, 3, False), 'WKI': ('Wadakkanchery', 90.8, 2, False),
    'MUC': ('Mullurkara', 99.1, 2, True), 'VTK': ('Vallathol Nagar', 103.1, 4, False), 'SRR': ('Shoranur Junction', 107.1, 7, False),
    'KRKD': ('Karakad', 112.7, 2, False), 'PTB': ('Pattambi', 118.6, 2, False), 'PUM': ('Pallippuram', 127.7, 2, False),
    'KTU': ('Kuttippuram', 137.0, 2, False), 'TUA': ('Tirunavaya', 143.5, 2, False), 'TIR': ('Tirur', 152.1, 3, False),
    'TA': ('Tanur', 160.1, 3, False), 'PGI': ('Parappanangadi', 168.2, 2, False), 'VLI': ('Vallikunnu', 173.2, 2, False),
    'KN': ('Kadalundi', 178.6, 2, False), 'FK': ('Feroke', 183.3, 2, False), 'KUL': ('Kallayi', 191.5, 2, True),
    'CLT': ('Kozhikode', 193.3, 4, False)}
HINDI = {'ERN': 'एर्णाकुलम टाउन', 'IPL': 'इडप्पल्ली', 'KLMR': 'कलमश्शेरी', 'AWY': 'आलुवा', 'CWR': 'चोव्वरा', 'AFK': 'अंगमाली',
    'KUC': 'करुकुट्टी', 'KRAN': 'कोरट्टी अंगाडी', 'DINR': 'डिवाइन नगर', 'CKI': 'चालक्कुडी', 'IJK': 'इरिंजालक्कुडा', 'NYI': 'नेल्लायी',
    'PUK': 'पुतुक्काड', 'OLR': 'ओल्लूर', 'TCR': 'तृश्शूर', 'PNQ': 'पूंकुन्नम', 'MGK': 'मुलंकुन्नत्तुकावु', 'WKI': 'वडक्कांचेरी',
    'MUC': 'मुल्लूरक्करा', 'VTK': 'वल्लत्तोल नगर', 'SRR': 'षोरणूर जंक्शन', 'KRKD': 'कारक्काड', 'PTB': 'पट्टाम्बि', 'PUM': 'पल्लिप्पुरम',
    'KTU': 'कुट्टिप्पुरम', 'TUA': 'तिरुनावाया', 'TIR': 'तिरूर', 'TA': 'तानूर', 'PGI': 'परप्पनंगाडि', 'VLI': 'वल्लिक्कुन्नु',
    'KN': 'कडलुंडि', 'FK': 'फ़रोक', 'KUL': 'कल्लायि', 'CLT': 'कोषिक्कोड'}
LOCAL = {'VTK': 'വള്ളത്തോൾ നഗർ', 'PUM': 'പള്ളിപ്പുറം', 'KTU': 'കുറ്റിപ്പുറം', 'TUA': 'തിരുനാവായ', 'TCR': 'തൃശ്ശൂർ'}


def extract():
    import osmium
    kr.BBOX = BBOX
    handler = kr.RailExtract()
    handler.apply_file(str(kr.PBF), locations=True, idx='flex_mem', filters=[osmium.filter.KeyFilter('railway')])
    md5 = Path(str(kr.PBF)+'.md5').read_text().split()[0]
    kr.write_json(WORK/'rails.json', dict(source=kr.PBF.name, md5=md5, bbox=BBOX, ways=handler.ways, stations=handler.stations))
    print(len(handler.ways), 'ways;', len(handler.stations), 'stations')


def roads(platforms, through):
    """U main on the line's centre (lateral 0), D main 5.3 m east of it (to the
    left of a southbound train): left-hand running, as on the Kottayam line."""
    out = kl.roads(min(platforms, 6), through)
    if platforms >= 7 and not through:
        # 30.3 m, not 12.5+2*SPACING (23.1): road 5's platform faces road 7, and at
        # 23.1 m the two faces met in a 5.3 m gap (docs/station-fixes-2026-12-01.md).
        out.append(dict(offset=30.3, road=7, lane='U', service='loop', platform_side=-1, platform_width=3.43,
            evidence=out[-1]['evidence']))
    return out


def plan():
    data = json.loads((WORK/'rails.json').read_text(encoding='utf-8'))
    route, cpts, cchain = kl.coast()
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
    def station(ref):
        choices = [s for s in data['stations'] if s['tags'].get('ref') == ref and s['tags'].get('station') != 'subway']
        if ref == 'ERS': choices = [s for s in choices if 'Junction' in s['tags'].get('name', '')]
        assert len(choices) == 1, (ref, choices)
        return choices[0]
    anchors = [ids[tree.query(station(ref)['point'])[1]] for ref in ANCHORS]
    def turn_ok(u, v, x):
        a1 = (points[v][0]-points[u][0], points[v][1]-points[u][1]); a2 = (points[x][0]-points[v][0], points[x][1]-points[v][1])
        den = math.hypot(*a1)*math.hypot(*a2)
        return den == 0 or (a1[0]*a2[0]+a1[1]*a2[1])/den >= .5
    def search(first, accept):
        queue = [(0, first)]; distances = {first: 0}; previous = {}; goal = None
        while queue:
            d, state = heapq.heappop(queue)
            if accept(state, d): goal = state; break
            if d > distances[state]: continue
            for nxt, cost in graph[state[1]]:
                if state[0] is not None and not turn_ok(state[0], state[1], nxt): cost += 5000.0
                following = (state[1], nxt)
                if d+cost < distances.get(following, float('inf')):
                    distances[following] = d+cost; previous[following] = state; heapq.heappush(queue, (d+cost, following))
        if goal is None: raise ValueError('Disconnected OSM railway')
        part = []
        while goal != first: part.append(goal[1]); goal = previous[goal]
        part.reverse()
        return part
    path = [anchors[0]]
    for end in anchors[1:]:
        part = search((None, path[-1]), lambda state, d: state[1] == end)
        while len(path) > 1 and part and path[-2] == part[0]:
            path.pop(); part.pop(0)
        path.extend(part)
    # On beyond Kozhikode towards West Hill, for its north throat and the portal.
    clt = len(path)-1
    beyond = search((None, path[-1]), lambda state, d: state[1] == ids[tree.query(station('WH')['point'])[1]])
    while len(path) > 1 and beyond and path[-2] == beyond[0]:
        path.pop(); beyond.pop(0); clt -= 1
    path.extend(beyond)
    for u, v, x in zip(path, path[1:], path[2:]):
        if not turn_ok(u, v, x): print('SHARP TURN left in the selected path at', points[v], flush=True)
    raw = np.array([points[n] for n in path])
    rcum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(raw, axis=0), axis=1))]
    keep_to = int(np.searchsorted(rcum, rcum[clt]+BEYOND))
    raw = raw[:keep_to+1]; path = path[:keep_to+1]; rcum = rcum[:keep_to+1]
    rs = np.arange(0, rcum[-1], 5.0)
    real = np.stack([np.interp(rs, rcum, raw[:, i]) for i in range(2)], axis=1)
    # The existing straight: coast chainage 0 northwards (decreasing chainage).
    p0 = cpts[0][[0, 2]]; south = (cpts[1][[0, 2]]-p0)/(cchain[1]-cchain[0]); north = -south
    right = np.array([-south[1], south[0]])  # coast lateral +: right of a southbound train (west)
    straight = [(p0 + north*d).tolist() for d in np.arange(0.0, STRAIGHT+.1, 5.0)]
    along = (real-p0) @ north; lateral = (real-p0) @ right
    on_straight = (along > 0) & (along < STRAIGHT)
    print(f'mapped track beside the straight: within {np.abs(lateral[on_straight]).max():.1f} m over {STRAIGHT:.0f} m', flush=True)
    # Reconstructed link to the mapped track, clear of the west stabling fan
    # (roads at lateral 89..116 m ending 2339..2429 m north of chainage 0).
    best = None
    start = int(np.argmax(along > STRAIGHT))
    # The link must stay close to the mapped double curve: join within 2.2 km.
    for join in range(start+240, start+440, 10):
        for scale in (.6, .7, .85, 1.0, 1.2, 1.4):
            link = kl.hermite(straight[-1], north.tolist(), real[join].tolist(), kl.unit(real[join], real[join+1]), max(4, int(math.dist(straight[-1], real[join])/4)), scale)
            shape = np.array(straight[-3:] + link + real[join:join+30].tolist())
            a = (shape-p0) @ north; l = (shape-p0) @ right
            if np.any((a < 2460.0) & (l > 80.0)): continue
            score = (min(700.0, kl.min_radius(shape.tolist())), -join)
            if best is None or score > best[0]: best = (score, link, join)
    assert best, 'no link clears the stabling roads'
    _, link, join = best
    off = max(float(LineString(real[start:join+1]).distance(Point(p))) for p in link)
    print(f'link: leaves the straight at {STRAIGHT:.0f} m, joins the mapped track {rs[join]:.0f} m along it; tightest {best[0][0]:.0f} m; up to {off:.0f} m from the mapped track', flush=True)
    plan_pts = np.array(straight + link + real[join:].tolist())
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(plan_pts, axis=0), axis=1))]
    samples = np.r_[np.arange(0, cum[-1], 5.0), cum[-1]]
    linear = np.stack([np.interp(samples, cum, plan_pts[:, i]) for i in range(2)], axis=1)
    # 40 m Gaussian as on the coast; none on the existing straight.
    target = gaussian_filter1d(linear, 8.0, axis=0, mode='nearest')
    taper = np.clip((samples-STRAIGHT)/300, 0, 1); taper = taper*taper*(3-2*taper)
    smooth = linear + (target-linear)*taper[:, None]
    print('largest plan smoothing', round(float(np.linalg.norm(smooth-linear, axis=1).max()), 2), 'm', flush=True)
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(smooth, axis=0), axis=1))]
    line = LineString(smooth)
    # Rail heights: the coast's at Ernakulam, an SRTM-derived profile beyond.
    dem = kr.Elevation()
    ground = dem.sample(smooth[:, 0], smooth[:, 1])
    covered = float(np.mean(ground != 0))
    rail = gaussian_filter1d(percentile_filter(ground, 25, size=81), 45, mode='nearest') + 1.2
    rail = np.maximum(rail, 4.5)
    y0 = float(cpts[0][1])
    for i, s in enumerate(chain):
        if s < STRAIGHT+800:
            blend = np.clip((s-STRAIGHT)/800, 0, 1); blend = blend*blend*(3-2*blend)
            rail[i] = y0*(1-blend) + rail[i]*blend
    for _ in range(2):
        for i in range(1, len(rail)): rail[i] = min(rail[i], rail[i-1]+.0625)
        for i in range(len(rail)-2, -1, -1): rail[i] = min(rail[i], rail[i+1]+.0625)
    grade = np.abs(np.diff(rail)/np.maximum(np.diff(chain), 1e-6)).max()
    print(f'alignment {chain[-1]/1000:.3f} km; rail {rail.min():.1f}..{rail.max():.1f} m; steepest {grade*100:.2f}%; terrain coverage {covered*100:.0f}%', flush=True)
    ers = float(next(s['s'] for s in route['stations'] if s['code'] == 'ERS'))
    stations = []; operations = []; signs = {}
    for code, (name, km, platforms, through) in STATIONS.items():
        s = station(code)
        p = Point(s['point']); d = line.distance(p); at = line.project(p)
        assert d < 150, (code, d)
        local = s['tags'].get('name:ml', LOCAL.get(code, '')) if code not in LOCAL else LOCAL[code]
        stations.append(dict(code=code, name=name, local_name=local, osm_id=s['id'], lon=s['lon'], lat=s['lat'], s=round(-at, 3),
            distance=round(d, 2), point=s['point'], height=round(float(np.interp(at, chain, rail)), 2),
            km_from_ers=round((at+ers)/1000, 3), halt=through, major=code in ('TCR', 'SRR', 'CLT'), north=True))
        operations.append(dict(code=code, through=through, roads=kl.building_face(code, roads(platforms, through), ('CLT', 'VTK', 'TCR')), passenger_open=True,
            register_platforms=platforms, register_code=code, register_name=name, register_km=km,
            source='Route research (India Rail Info platform counts and km); OSM 2026-10-06 station position',
            geometry_scope='Reconstructed roads and throats; road numbers are game IDs, not official platform numbers.'))
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=HINDI[code], display_code=code)
    # Coast order: increasing chainage, Kozhikode first.
    order = np.argsort([s['s'] for s in stations])
    stations = [stations[i] for i in order]; operations = [operations[i] for i in order]
    assert [s['code'] for s in stations] == list(reversed(STATIONS)), [s['code'] for s in stations]
    codes = [s['code'] for s in stations] + ['ERS']
    at = {s['code']: s['s'] for s in stations}; at['ERS'] = ers
    sections = []
    for a_code, b_code in zip(codes, codes[1:]):
        sections.append(dict(a=a_code, b=b_code, start=round(at[a_code]+500, 3), end=round(at[b_code]-500, 3),
            tracks=2, parallel_offset=-SPACING, down_offset=-SPACING, up_offset=0, north=True))
    spans = []
    for a_node, b_node in zip(path, path[1:]):
        w = segments[min(a_node, b_node), max(a_node, b_node)]
        if not (w['tags'].get('bridge') or w['tags'].get('tunnel')): continue
        pa = Point(points[a_node]); pb = Point(points[b_node])
        if line.distance(pa) > 30 or line.distance(pb) > 30: continue
        lo, hi = sorted([-line.project(pa), -line.project(pb)])
        if spans and spans[-1]['osm_id'] == w['id']: spans[-1]['start'] = round(min(lo, spans[-1]['start']), 3); spans[-1]['end'] = round(max(hi, spans[-1]['end']), 3)
        else: spans.append(dict(start=round(lo, 3), end=round(hi, 3), osm_id=w['id'], tags=w['tags']))
    spans.sort(key=lambda sp: sp['start'])
    bridges = []
    for sp in spans:
        if sp['tags'].get('bridge') and sp['tags'].get('bridge') != 'no':
            bridges.append(dict(start=round(sp['start']-6, 3), end=round(sp['end']+6, 3), mapped_bridge=True, sources=[str(sp['osm_id'])], water_height=None))
    merged = []
    for br in bridges:
        if merged and br['start'] <= merged[-1]['end']:
            merged[-1]['end'] = max(merged[-1]['end'], br['end']); merged[-1]['sources'] += br['sources']
        else: merged.append(br)
    # Stored in coast order: chainage rises from beyond Kozhikode to just short of 0.
    keep = chain > 0
    result = dict(id='kozhikode', name='Ernakulam–Shoranur–Kozhikode', kind='extension', length_m=round(float(chain[-1]), 3),
        mapped_length_m=round(float(rcum[-1]), 3), source=data['source'], source_md5=data.get('md5', ''),
        join=dict(station='ERS', end='L', straight_m=STRAIGHT),
        reconstruction=dict(straight_m=STRAIGHT, link_joins_path_m=round(float(rs[join]), 1), terrain_coverage=round(covered, 3),
            note='The first 2.2 km is the straight the game builds north of Ernakulam Junction; the mapped track is within 11 m of it. A reconstructed link clears the stabling roads and joins the mapped track. 40 m Gaussian plan smoothing; SRTM-derived grade-limited rail profile. Not surveyed.'),
        stations=stations, sections=sections, spans=spans, bridges=merged, operations=dict(stations=operations), signs=signs,
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(smooth[keep][::-1], rail[keep][::-1])],
        chainage=[round(float(-s), 3) for s in chain[keep][::-1]],
        attribution='Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.')
    kr.write_json(LINE, result)
    kr.write_json(WORK/'alignment.json', dict(alignment=[[round(float(p[0]), 3), round(float(p[1]), 3)] for p in smooth]))
    print(len(stations), 'stations;', len(spans), 'mapped spans;', len(merged), 'bridges;', 'Kozhikode at path', round(float(rcum[clt]), 1))
    for s in stations: print(s['code'], s['name'], round(s['s']/1000, 3), s['km_from_ers'], s['distance'], s['height'])
    long = [(round(b['start']/1000, 2), round(b['end']-b['start'])) for b in merged if b['end']-b['start'] > 150]
    print('bridges over 150 m (km, length):', long)


def terrain():
    line_data = json.loads(LINE.read_text(encoding='utf-8'))
    pts = np.asarray(line_data['alignment'], dtype=float)
    line = LineString(pts[:, [0, 2]])
    dem = kr.Elevation()
    need = {(75, 10), (76, 10), (75, 11), (76, 11)}
    assert need <= set(dem.tiles), f'SRTM tiles missing: {sorted(need-set(dem.tiles))}'
    area = prep(line.buffer(11000, quad_segs=4))
    (NORTH/'elevation').mkdir(parents=True, exist_ok=True)
    lowx, lowz, highx, highz = line.buffer(11000).bounds; tiles = []
    for tx in range(math.floor(lowx/4096), math.floor(highx/4096)+1):
        for tz in range(math.floor(lowz/4096), math.floor(highz/4096)+1):
            if not area.intersects(box(tx*4096, tz*4096, (tx+1)*4096, (tz+1)*4096)): continue
            if (COAST/'elevation'/f'{tx}_{tz}.bin').exists() or (ROOT/'data/routes/kerala_inland/elevation'/f'{tx}_{tz}.bin').exists(): continue
            xx, zz = np.meshgrid(np.arange(129)*32+tx*4096, np.arange(129)*32+tz*4096)
            y = np.rint(dem.sample(xx, zz)*10).clip(-32767, 32767).astype('<i2')
            (NORTH/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+y.tobytes())
            tiles.append([tx, tz])
    index = json.loads((NORTH/'index.json').read_text(encoding='utf-8')) if (NORTH/'index.json').exists() else {}
    index['elevation_tiles'] = tiles
    kr.write_json(NORTH/'index.json', index)
    print('TERRAIN', len(tiles), 'new elevation tiles', flush=True)


def features():
    """The coast's feature extraction over this line's corridor; near Ernakulam
    it also covers the coast corridor, so a shared tile is complete."""
    line_data = json.loads(LINE.read_text(encoding='utf-8'))
    pts = np.asarray(line_data['alignment'], dtype=float)[:, [0, 2]]
    route, cpts, cchain = kl.coast()
    line = LineString(pts)
    # A tile here replaces the coast's and the Kottayam line's tile of the same
    # key, so near Ernakulam it must hold all three corridors' features.
    kottayam = np.asarray(json.loads((COAST/'lines/kottayam.json').read_text(encoding='utf-8'))['alignment'], dtype=float)[:, [0, 2]]
    others = LineString(cpts[:, [0, 2]]).buffer(1800, quad_segs=4).union(LineString(kottayam).simplify(2).buffer(1800, quad_segs=4))
    shared = others.intersection(line.buffer(4500, quad_segs=4))
    corridor = line.simplify(2).buffer(1800, quad_segs=4).union(shared)
    original = kr.LineString
    class Corridor:
        def __init__(self, *_): pass
        def simplify(self, *_): return self
        def buffer(self, *_, **__): return corridor
    cache, bbox = kr.CACHE, kr.BBOX
    try:
        kr.LineString = lambda coords: Corridor() if len(coords) > 10000 else original(coords)
        (WORK/'alignment.json').write_text(json.dumps(dict(alignment=pts.tolist())), encoding='utf-8')
        kr.CACHE = WORK; kr.BBOX = BBOX
        kr.features()
    finally:
        kr.LineString = original; kr.CACHE = cache; kr.BBOX = bbox


def tiles():
    line_data = json.loads(LINE.read_text(encoding='utf-8'))
    dem = kr.Elevation()
    cache, out, elevation = kr.CACHE, kr.OUT, kr.Elevation
    try:
        kr.CACHE = WORK; kr.OUT = NORTH; kr.Elevation = lambda: dem
        index = json.loads((NORTH/'index.json').read_text(encoding='utf-8')) if (NORTH/'index.json').exists() else {}
        kr.write_json(NORTH/'route.json', dict(alignment=line_data['alignment']))
        kr.tiles()
        made = json.loads((NORTH/'route.json').read_text(encoding='utf-8'))
        index['scenery_tiles'] = made['scenery_tiles']; index['feature_counts'] = made['feature_counts']
        index['attribution'] = line_data['attribution']
        kr.write_json(NORTH/'index.json', index)
        (NORTH/'route.json').unlink()
    finally:
        kr.CACHE, kr.OUT, kr.Elevation = cache, out, elevation


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['extract', 'plan', 'terrain', 'features', 'tiles'])
    args = parser.parse_args()
    {'extract': extract, 'plan': plan, 'terrain': terrain, 'features': features, 'tiles': tiles}[args.step]()
