"""Thrissur/Punkunnam–Guruvayur: a single-line branch on its own axis (slot 4).

The mapped track decides (1 October 2026 OSM extract, .local/rest/rails.json):
the branch leaves the WEST track of the main line (the game's Up line, lateral
0 in the continuation's frame) 642 m north of Punkunnam's station node, with a
trailing crossover to the east (Down) track just south of the turnout. It does
not run beside the main line: it curves west at once (R about 430 m) and is
single, with no crossing loop, to the Guruvayur terminus 20.0 km on (Amala
Nagar is the only halt). Guruvayur has an island platform between the running
line and a second road 13 m north-east of it, and a run-round road 5.4 m
south-west; the line ends at a buffer 0.6 km beyond the station node.

In the game (since 5 December 2026) the junction is a plain-line junction
(kerala_coast.gd `plain: true`): the turnout stands at its mapped place on the
Up line, the real crossover to the Down line just south of it, and the branch
follows the mapped track from the turnout. Punkunnam stays the through halt it
is. Guruvayur's roads end where the mapped ones join (its R fan at the
run-round's north-west junction, the buffer stops where they are mapped); its
rakes stand on its own roads (`stable_in_place`): nothing is mapped to stable
on beyond the buffer stops.

Outputs:
  data/routes/kerala_coast/lines/guruvayur.json   railway-defining data
  data/routes/kerala_guruvayur/{elevation,tiles}  scenery only
Steps: plan, terrain, features (heavy: hold C:\\w\\locks\\heavy), tiles.
"""
from __future__ import annotations
import argparse, json, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import branch_common as bc
from branch_common import ROOT, COAST, SPACING, kr
import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point, box
from shapely.prepared import prep

LINE = COAST/'lines/guruvayur.json'
SCENERY = ROOT/'data/routes/kerala_guruvayur'
WORK = ROOT/'.local/guruvayur'
SLOT = 4
BASE = 400000.0*SLOT
LINE_SPEED = 90.0   # Wikipedia, Guruvayur–Thrissur spur line (C:\w\shared\research\stations.md)
YARD_HALF = 520.0   # a station's fan distance (kerala_coast.gd): roads 1,040 m, room for a 600 m train
LEAD = 100.0        # the turnout's lead: the line's alignment starts this far along the mapped branch
XOVER_UP = 25.0     # the crossover's Up-line end, south of the turnout (a node cannot hold both)
PNQ_HALF = 500.0    # Punkunnam's through-halt roads end 500 m from its centre (kerala_coast.gd)
# code: (register name, official km from Thrissur, platform faces, halt)
STATIONS = {'AMLR': ('Amala Nagar', None, 1, True), 'GUV': ('Guruvayur', 22.63, 3, False)}
HINDI = {'AMLR': 'अमला नगर', 'GUV': 'गुरुवायूर'}   # drafts (stations.md: no nameboard photo checked)
CLASS = {'AMLR': 'halt', 'GUV': 'roadside'}


def plan():
    data = bc.load(bc.RAILS)
    graph, points, segments = bc.rail_graph(data)
    coast, route, north = bc.coast_axis()
    pnq_s = next(s['s'] for s in north['stations'] if s['code'] == 'PNQ')
    coast = coast.local(pnq_s-6000, pnq_s+6000)
    st = {s['tags'].get('ref'): s for s in data['stations'] if s['tags'].get('station') != 'subway'}
    # The turnout: a node shared by a running (no service) branch way and a main-line way, nearest Punkunnam.
    usage = {}
    for w in data['ways']:
        if w['tags'].get('railway') != 'rail' or w['tags'].get('service'): continue
        for n in w['nodes']: usage.setdefault(n, set()).add(w['tags'].get('usage', ''))
    shared = [n for n, u in usage.items() if {'branch', 'main'} <= u]
    pnq = np.array(st['PNQ']['point'])
    turnout = min(shared, key=lambda n: math.dist(points[n], pnq))
    assert math.dist(points[turnout], pnq) < 1500, 'no branch turnout near Punkunnam'
    # The buffer: a dead end of the running branch nearest Guruvayur.
    degree = {}
    for w in data['ways']:
        if w['tags'].get('railway') != 'rail': continue
        for n in (w['nodes'][0], w['nodes'][-1]): degree[n] = degree.get(n, 0) + 1
        for n in w['nodes'][1:-1]: degree[n] = degree.get(n, 0) + 2
    guv = np.array(st['GUV']['point'])
    ends = [n for n, u in usage.items() if 'branch' in u and degree.get(n, 0) == 1]
    buffer_node = min(ends, key=lambda n: math.dist(points[n], guv))
    path = bc.shortest(graph, turnout, buffer_node)
    raw = np.array([points[n] for n in path])
    real = bc.resample(raw)
    rcum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(real, axis=0), axis=1))]
    mapped = LineString(real)
    t_s, t_lat = coast.frame(points[turnout])
    print(f'mapped turnout: coast {t_s:.1f} lateral {t_lat:+.1f}; mapped branch {rcum[-1]:.0f} m', flush=True)
    for d in (100, 200, 300, 500, 800):
        print(f'  mapped branch {d} m out: lateral {coast.frame(mapped.interpolate(d).coords[0])[1]:+.1f} m from the main line', flush=True)
    # The real crossover (way 640191736): from the turnout south-east to the Down line.
    xway = min((w for w in data['ways'] if w['tags'].get('service') == 'crossover'),
               key=lambda w: min(math.dist(points[n], points[turnout]) for n in (w['nodes'][0], w['nodes'][-1])))
    ends = sorted((coast.frame(points[n]) + (n,) for n in (xway['nodes'][0], xway['nodes'][-1])), key=lambda e: e[1])
    xfar, xnear = ends[0][2], ends[1][2]          # lateral most negative: the Down (east) line's end
    x_s, x_lat = coast.frame(points[xfar])
    xn_s, xn_lat = coast.frame(points[xnear])
    print(f'mapped crossover Up-line end coast {xn_s:.1f} lateral {xn_lat:+.1f} ({xn_s-t_s:+.0f} m from the turnout)', flush=True)
    xlen = sum(math.dist(a, b) for a, b in zip(xway['points'], xway['points'][1:]))
    print(f'mapped crossover {xway["id"]}: {xlen:.0f} m, Down-line end coast {x_s:.1f} lateral {x_lat:+.1f}', flush=True)
    pnq_l = pnq_s - PNQ_HALF
    # Game: the crossover's Up end at least 25 m south of the turnout (a node
    # holds one set of points; mapped: 22 m), its Down end at the mapped one
    # unless that is within 15 m of Punkunnam's road end.
    x_up = max(t_s + XOVER_UP, xn_s)
    x_down = min(x_s, pnq_l - 15.0)
    # The branch: the mapped track from the turnout; the line's alignment starts
    # LEAD m along it, where the turnout's lead (kerala_coast.gd, on the coast
    # axis) ends.
    plan_pts = real.copy()
    d_end = (real[-1]-real[-2])/np.linalg.norm(real[-1]-real[-2])
    plan_pts = np.vstack([plan_pts, real[-1] + d_end*20.0])
    linear = bc.resample(plan_pts)
    samples = np.r_[0, np.cumsum(np.linalg.norm(np.diff(linear, axis=0), axis=1))]
    target = gaussian_filter1d(linear, 8.0, axis=0, mode='nearest')
    taper = np.clip(np.minimum((samples-LEAD-100)/300, (samples[-1]-samples)/300), 0, 1); taper = taper*taper*(3-2*taper)
    smooth_all = linear + (target-linear)*taper[:, None]
    keep = samples >= LEAD - 1e-6
    smooth = smooth_all[keep]
    assert abs(samples[keep][0]-LEAD) < 1e-6
    n = len(smooth)
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(smooth, axis=0), axis=1))]
    line = LineString(smooth)
    point_s, lateral = coast.frame(smooth[0])
    print(f'turnout coast {t_s:.1f}; lead to the line start {LEAD:.0f} m along the mapped branch: coast {point_s:.1f} lateral {lateral:+.2f}', flush=True)
    print('largest plan smoothing', round(float(np.linalg.norm(smooth_all-linear, axis=1).max()), 2), 'm', flush=True)
    rail, ground, covered = bc.rail_profile(smooth, chain, [(0.0, coast.height(point_s), 800.0)])
    grade = np.abs(np.diff(rail)/np.maximum(np.diff(chain), 1e-6)).max()
    print(f'alignment {chain[-1]/1000:.3f} km; rail {rail.min():.1f}..{rail.max():.1f} m; steepest {grade*100:.2f}%; terrain coverage {covered*100:.0f}%', flush=True)
    junction = dict(end='start', plain=True, station='PNQ', tag='G', throat='L', single=True, lane='U', turnout_s=round(t_s, 3),
        other_s=round(point_s, 3), other_lateral=round(lateral, 3), heading=-1,
        crossover=dict(lane='U', s=round(x_up, 3), to_lane='D', to_s=round(x_down, 3)),
        both_ways=[dict(lane='U', **{'from': round(t_s, 3), 'to': round(x_up, 3)})],
        osm=dict(turnout_node=turnout, crossover_way=xway['id'], crossover_down_node=xfar, crossover_m=round(xlen, 1),
                 mapped_crossover_down_s=round(x_s, 1), game_crossover_down_s=round(x_down, 1)),
        note='Plain-line junction (kerala_coast.gd): the turnout at the mapped node on the Up (west) line, the branch leaving west; '
             'the mapped crossover runs from it to the Down line. In the game the crossover starts 25 m south of the turnout '
             '(a node holds one set of points; mapped %.0f m) and ends %.0f m north of the mapped end, 15 m clear of Punkunnam\'s road end.' % (xn_s - t_s, x_s - x_down))
    # Mapped chainage -> line chainage, for every mapped feature.
    def at(p): return float(line.project(Point(p)))
    buffer_s = at(points[buffer_node])
    tcr_s = next(s['s'] for s in north['stations'] if s['code'] == 'TCR')
    km0 = (t_s - tcr_s) - LEAD  # metres from Thrissur's station centre to the line's start, northwards (negative chainage)
    # Guruvayur: where the mapped roads join the running line.
    run_round = next(w for w in data['ways'] if w['id'] == 640807377)
    nw_link = next(w for w in data['ways'] if w['id'] == 640807372)
    l_join = min(at(points[n]) for n in (run_round['nodes'][0], run_round['nodes'][-1]) if line.distance(Point(points[n])) < 2)
    r_join = max(at(points[n]) for n in (nw_link['nodes'][0], nw_link['nodes'][-1]) if line.distance(Point(points[n])) < 2)
    platform = next(w for w in data['ways'] if w['id'] == 374730610)
    pl = [at(p) for p in platform['points']]
    guv_r = r_join
    guv_s = guv_r - YARD_HALF
    print(f'GUV: run-round joins at {l_join:.1f} and {r_join:.1f}; island platform {min(pl):.1f}..{max(pl):.1f} ({max(pl)-min(pl):.0f} m); '
          f'game centre {guv_s:.1f}, roads {guv_s-YARD_HALF:.1f}..{guv_r:.1f}, single-line split {guv_s-YARD_HALF-200:.1f}; buffer {buffer_s:.1f} ({buffer_s-guv_r:.1f} m beyond)', flush=True)
    stations = []; operations = []; signs = {}
    for code, (name, km, faces, halt) in STATIONS.items():
        s = st[code]
        p = Point(s['point']); d = line.distance(p); node_s = at(s['point'])
        assert d < 60, (code, d)
        centre = guv_s if code == 'GUV' else node_s
        i = int(np.searchsorted(chain, node_s))
        t = smooth[min(n-1, i+1)]-smooth[max(0, i-1)]
        t = t/np.linalg.norm(t)
        node_lat = float(np.dot(np.array(s['point'])-np.array(line.interpolate(node_s).coords[0]), [-t[1], t[0]]))
        local = s['tags'].get('name:ml', '')
        stations.append(dict(code=code, name=name, local_name=local, osm_id=s['id'], lon=s['lon'], lat=s['lat'],
            s=round(centre, 3), station_node_s=round(node_s, 3), station_node_lateral=round(node_lat, 1), distance=round(d, 2), point=s['point'],
            height=round(float(np.interp(centre, chain, rail)), 2),
            km=round((centre + (-km0))/1000, 3), km_from_tcr=round((centre + (-km0))/1000, 3), official_km=km,
            halt=halt, major=False, line='guruvayur', state='KL', **{'class': CLASS[code]}))
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=HINDI[code], display_code=code)
    # Roads from the OSM transects (station_operations.py's method on this line's axis).
    cum_chain = lambda s: float(s)
    evidence = {}
    for code in STATIONS:
        c = next(x for x in stations if x['code'] == code)
        cuts = {}
        for off_s in range(-500, 501, 100):
            cuts[off_s] = bc.transect(data, line, cum_chain, c['station_node_s'] + off_s)
        evidence[code] = cuts
    amlr = next(x for x in stations if x['code'] == 'AMLR')
    amlr_roads = [dict(offset=0.0, road=1, lane='D', service='main', platform_side=-1 if amlr['station_node_lateral'] < 0 else 1,
        platform_width=3.43, evidence='OSM transects every 100 m over ±500 m: one track only (no loop, no siding). No platform way mapped; the face is on the side of the station node (lateral %.1f m)' % amlr['station_node_lateral'])]
    guv_roads = [
        dict(offset=0.0, road=1, lane='D', service='main', platform_side=1, platform_width=3.43, platform_numbers=[1],
             evidence='OSM running line (way 1214493080); island platform way 374730610 (%.0f m, laterals -0.3..+12.0) on its north-east side' % (max(pl)-min(pl))),
        dict(offset=13.0, road=2, lane='U', service='loop', platform_side=-1, platform_width=3.43, platform_numbers=[2],
             evidence='OSM siding 374730609 at +12.6..+13.8 m beside the island platform; its south-east end joins the main via 640807374 (19,657); its north-west end is a dead end at %.0f (the game road runs on to the R fan, %.0f m)' % (max(at(p) for p in next(w for w in data['ways'] if w['id'] == 374730609)['points']), guv_r - max(at(p) for p in next(w for w in data['ways'] if w['id'] == 374730609)['points']))),
        dict(offset=-5.4, road=3, lane='D', service='loop', platform_side=-1, platform_width=3.43, platform_numbers=[3],
             evidence='OSM siding 640807377 at -4.9..-6.2 m, 1,084 m, joined to the main at both ends (%.0f and, through 640807372, %.0f: the run-round road). Its platform face (south-west, the station-building side: the station node is at -20.4 m) is RECONSTRUCTED from Wikipedia\'s 3 platforms; no platform way is mapped there' % (l_join, r_join)),
    ]
    operations = [
        dict(code='AMLR', through=True, capacity_loop=False, roads=amlr_roads, passenger_open=True, register_platforms=1, register_code='AMLR', register_name='Amala Nagar', register_km=None,
            source='OSM 2026-10-01 station node and transects; Wikipedia (halt); stations.md C', geometry_scope='One road, no loop (mapped); the line has capacity_loops false.'),
        dict(code='GUV', through=False, roads=guv_roads, passenger_open=True, register_platforms=3, register_code='GUV', register_name='Guruvayur', register_km=22.63,
            crossovers=[], terminus=True, source='OSM 2026-10-01 transects and platform way; Wikipedia 3 platforms / 4 tracks; official km 22.63 (route research)',
            geometry_scope='Mapped roads and spacings; R fan at the mapped north-west junction, buffer stops as mapped. The game\'s roads are 1,040 m (room for a 600 m train between its signals), the real platform %.0f m: the L fan stands %.0f m south-east of the mapped L junction. The fourth track (Wikipedia) is not mapped.' % (max(pl)-min(pl), l_join-(guv_s-YARD_HALF))),
    ]
    codes = ['PNQ', 'AMLR', 'GUV']
    at_code = {s['code']: s['s'] for s in stations}
    sections = []
    for a_code, b_code in zip(codes, codes[1:]):
        sections.append(dict(a=a_code, b=b_code, start=round(at_code.get(a_code, 0.0)+(0.0 if a_code == 'PNQ' else 500.0), 3),
            end=round(at_code[b_code]-(500 if b_code == 'AMLR' else YARD_HALF+200), 3), tracks=1, parallel_offset=0.0, line='guruvayur',
            evidence='OSM: one running track (passenger_lines=1, usage=branch) throughout; no crossing loop mapped'))
    spans, bridges = bc.mapped_spans(path, points, segments, line, lambda p: line.project(p))
    zones = bc.curve_zones(smooth, chain, LINE_SPEED)
    result = dict(id='guruvayur', name='Punkunnam–Guruvayur', kind='branch', slot=SLOT, base=BASE, switch='guruvayur_line', requires=[''],
        length_m=round(float(chain[-1]), 3), mapped_length_m=round(float(rcum[-1]), 3), source=data['source'], source_md5=data.get('md5', ''),
        line_speed_kmh=LINE_SPEED, tracks=1, capacity_loops=False,
        junctions=[junction],
        terminus=dict(kind='buffer', station='GUV', end='R', buffer_m=round(buffer_s-guv_r, 1), stable_in_place=True,
            buffer_s=round(buffer_s, 3), mapped_buffer_osm_node=buffer_node, road_end_s=round(guv_r, 3),
            stabling='Real: Guruvayur\'s rakes stand on its roads (Wikipedia: 3 platforms and 4 tracks "for both passenger and shunting purpose"); the mapped tracks end 54 m beyond the north-west junction. Game: a rake that ends here stands on its arrival road (stable_in_place, sim/depot_workings.gd) and goes to storage after a while like a rake in a depot; services that start here appear on their booked platform. No reconstructed stabling fan.'),
        reconstruction=dict(lead_m=LEAD, crossover_up_end_moved_m=round(x_up-xn_s, 1), crossover_down_end_moved_m=round(x_s-x_down, 1),
            guv_l_fan_moved_m=round(l_join-(guv_s-YARD_HALF), 1), guv_single_split_moved_m=round(l_join-(guv_s-YARD_HALF-200), 1),
            note='The alignment is the mapped track from the turnout (40 m Gaussian plan smoothing beyond 200 m, tapered). The turnout and the branch are where they are mapped; the crossover\'s ends are moved as said. Guruvayur\'s roads are 1,040 m from its R fan at the mapped north-west junction; buffer stops as mapped. SRTM-derived grade-limited rail profile. Not surveyed.'),
        stations=stations, sections=sections, spans=spans, bridges=bridges, curves=zones, gradients=bc.gradients(chain, rail),
        operations=dict(stations=operations), signs=signs, transects={k: {str(o): v for o, v in cuts.items()} for k, cuts in evidence.items()},
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(smooth, rail)],
        chainage=[round(float(s), 3) for s in chain],
        attribution=bc.ATTRIBUTION)
    # Self-checks.
    assert [s['code'] for s in stations] == list(STATIONS)
    assert all(a['s'] < b['s'] for a, b in zip(stations, stations[1:])), 'station order'
    assert abs(chain[-1] - line.length) < 1e-6 and abs(result['chainage'][-1] - result['length_m']) < .01
    assert math.dist(coast.point(point_s, lateral), smooth[0]) < 0.05, ('junction point off', math.dist(coast.point(point_s, lateral), smooth[0]))
    assert buffer_s > guv_r and x_up < x_down < pnq_l
    assert all(sec['start'] < sec['end'] for sec in sections), sections
    kr.write_json(LINE, result)
    WORK.mkdir(parents=True, exist_ok=True)
    kr.write_json(WORK/'alignment.json', dict(alignment=[[round(float(p[0]), 3), round(float(p[1]), 3)] for p in smooth]))
    for s in stations: print(s['code'], s['name'], 'game s', s['s'], 'node s', s['station_node_s'], 'km', s['km'], 'height', s['height'], s['class'])
    print('buffer at', round(buffer_s, 1), '; spans', len(spans), '; bridges', [(round(b['start']), round(b['end']-b['start'])) for b in bridges])
    print('curves', zones)


def corridor_union(line_xz, width=1800.0, share=4500.0):
    """This line's corridor plus every other corridor near it: a tile here
    replaces the north root's tile of the same key, so it must hold both."""
    north = bc.load(COAST/'lines/kozhikode.json')
    north_line = LineString(np.asarray(north['alignment'], dtype=float)[:, [0, 2]]).simplify(2)
    line = LineString(line_xz)
    shared = north_line.buffer(width, quad_segs=4).intersection(line.buffer(share, quad_segs=4))
    return line.simplify(2).buffer(width, quad_segs=4).union(shared)


def terrain():
    data = bc.load(LINE)
    pts = np.asarray(data['alignment'], dtype=float)
    line = LineString(pts[:, [0, 2]])
    dem = kr.Elevation()
    area = prep(line.buffer(11000, quad_segs=4))
    (SCENERY/'elevation').mkdir(parents=True, exist_ok=True)
    lowx, lowz, highx, highz = line.buffer(11000).bounds; tiles = []
    roots = [COAST, ROOT/'data/routes/kerala_inland', ROOT/'data/routes/kerala_north']
    for tx in range(math.floor(lowx/4096), math.floor(highx/4096)+1):
        for tz in range(math.floor(lowz/4096), math.floor(highz/4096)+1):
            if not area.intersects(box(tx*4096, tz*4096, (tx+1)*4096, (tz+1)*4096)): continue
            if any((r/'elevation'/f'{tx}_{tz}.bin').exists() for r in roots): continue
            xx, zz = np.meshgrid(np.arange(129)*32+tx*4096, np.arange(129)*32+tz*4096)
            y = np.rint(dem.sample(xx, zz)*10).clip(-32767, 32767).astype('<i2')
            (SCENERY/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+y.tobytes())
            tiles.append([tx, tz])
    index = bc.load(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
    index['elevation_tiles'] = tiles
    kr.write_json(SCENERY/'index.json', index)
    print('TERRAIN', len(tiles), 'new elevation tiles', flush=True)


def features():
    """kr.features() over this corridor (holds the heavy lock: reads the extract with areas)."""
    data = bc.load(LINE)
    pts = np.asarray(data['alignment'], dtype=float)[:, [0, 2]]
    corridor = corridor_union(pts)
    original = kr.LineString
    class Corridor:
        def __init__(self, *_): pass
        def simplify(self, *_): return self
        def buffer(self, *_, **__): return corridor
    cache, bbox = kr.CACHE, kr.BBOX
    lo = kr.INVERSE.transform(corridor.bounds[0]+kr.ORIGIN[0], kr.ORIGIN[1]-corridor.bounds[3])
    hi = kr.INVERSE.transform(corridor.bounds[2]+kr.ORIGIN[0], kr.ORIGIN[1]-corridor.bounds[1])
    try:
        WORK.mkdir(parents=True, exist_ok=True)
        kr.LineString = lambda coords: Corridor() if len(coords) > 1000 else original(coords)
        (WORK/'alignment.json').write_text(json.dumps(dict(alignment=pts.tolist())), encoding='utf-8')
        kr.CACHE = WORK; kr.BBOX = (lo[0]-.01, lo[1]-.01, hi[0]+.01, hi[1]+.01)
        kr.features()
    finally:
        kr.LineString = original; kr.CACHE = cache; kr.BBOX = bbox


def tiles():
    data = bc.load(LINE)
    dem = kr.Elevation()
    cache, out, elevation = kr.CACHE, kr.OUT, kr.Elevation
    try:
        kr.CACHE = WORK; kr.OUT = SCENERY; kr.Elevation = lambda: dem
        index = bc.load(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
        kr.write_json(SCENERY/'route.json', dict(alignment=data['alignment']))
        kr.tiles()
        made = bc.load(SCENERY/'route.json')
        index['scenery_tiles'] = made['scenery_tiles']; index['feature_counts'] = made['feature_counts']
        north = set(map(tuple, bc.load(ROOT/'data/routes/kerala_north/index.json').get('scenery_tiles', [])))
        index['replaces_north_tiles'] = sorted([k for k in made['scenery_tiles'] if tuple(k) in north])
        index['attribution'] = data['attribution']
        kr.write_json(SCENERY/'index.json', index)
        (SCENERY/'route.json').unlink()
        print('replaces', len(index['replaces_north_tiles']), 'kerala_north tiles:', index['replaces_north_tiles'], flush=True)
    finally:
        kr.CACHE, kr.OUT, kr.Elevation = cache, out, elevation


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['plan', 'terrain', 'features', 'tiles'])
    dict(plan=plan, terrain=terrain, features=features, tiles=tiles)[parser.parse_args().step]()
