"""Nagercoil Jn - Tirunelveli - Madurai - Dindigul: "line A" of the Palakkad-Nagercoil extension.

Groundwork only (docs/extension-plan.md, docs/palakkad-nagercoil-extension.md, Stage A).
This step reads the mapped railway of the corridor from the local OSM extract and
surveys it; it writes no game data. The line file, terrain and scenery steps of
palakkad_line.py (plan, terrain, features, tiles, horizon) are the next phase and need
the SRTM tiles listed in docs/extension-plan.md first.

Steps (scenery: see "scenery" below for the options):
  extract   reads the PBF once: every railway / public_transport object, and named
            rivers and canals (for what the bridges cross), in the corridor's box
            -> .local/dindigul/rail_extra.json (heavy: about 5-10 min, a few GB RAM)
  survey    the mapped corridor: the through route Nagercoil Jn - Dindigul (and a few
            km beyond Dindigul towards Tiruchchirappalli and Karur), stations and halts
            on it, single/double by stretch, platforms and loops per station, junction
            geometry, bridges, level crossings, the Nagercoil bypass, the branch stubs
            -> .local/dindigul/corridor.json (+ a printed summary)

Needs KERALA_ROUTE_CACHE (the main checkout's .local/kerala-route: the Geofabrik
southern-zone extract 261001) and a 64-bit Python 3.12 with the libraries of
tools/maps/requirements.txt in KERALA_ROUTE_CACHE/python. Map data © OpenStreetMap
contributors, ODbL 1.0.
"""
from __future__ import annotations
import argparse, heapq, json, math, os, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import kerala_route as kr
import numpy as np
from scipy.spatial import cKDTree

if hasattr(sys.stdout, 'reconfigure'): sys.stdout.reconfigure(encoding='utf-8')
kr.PBF = kr.CACHE/'southern-zone-261001.osm.pbf'
WORK = ROOT/'.local/dindigul'
# The corridor's box (lon, lat): Nagercoil and Kanniyakumari in the south-west to a few
# km past Dindigul in the north, Tuticorin's and Madurai East's first km in the east.
BOX = (77.25, 7.95, 78.40, 10.62)
# Rivers and canals are read for naming what a bridge crosses.
WATER = ('river', 'canal', 'stream', 'drain')


def read(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def extract():
    """Railway and public_transport objects, and waterways, in the corridor's box."""
    import osmium
    inside = lambda lo, la: BOX[0] <= lo <= BOX[2] and BOX[1] <= la <= BOX[3]
    nodes, ways, water = [], [], []

    class Handler(osmium.SimpleHandler):
        def node(self, n):
            t = dict(n.tags)
            if not t or not n.location.valid() or not inside(n.location.lon, n.location.lat): return
            if 'railway' in t or 'public_transport' in t:
                nodes.append(dict(id=n.id, tags=t, ll=[n.location.lon, n.location.lat], point=kr.xy(n.location.lon, n.location.lat)))

        def way(self, w):
            t = dict(w.tags)
            rail = 'railway' in t or 'public_transport' in t
            river = t.get('waterway') in WATER and (t.get('waterway') != 'stream' or 'name' in t)
            if not rail and not river: return
            try: ll = [[n.lon, n.lat] for n in w.nodes]
            except Exception: return
            if not any(inside(*p) for p in ll): return
            row = dict(id=w.id, tags=t, nodes=[n.ref for n in w.nodes], ll=ll, points=[kr.xy(*p) for p in ll])
            (ways if rail else water).append(row)

    Handler().apply_file(str(kr.PBF), locations=True, idx='flex_mem',
                         filters=[osmium.filter.KeyFilter('railway', 'public_transport', 'waterway')])
    kr.write_json(WORK/'rail_extra.json', dict(source=kr.PBF.name, box=BOX, nodes=nodes, ways=ways, water=water))
    print(len(nodes), 'nodes;', len(ways), 'railway ways;', len(water), 'waterways')


# ---------------------------------------------------------------- the survey

# The research's stations (docs/palakkad-nagercoil-extension.md, Part 2.3-2.5): code ->
# (name, km from Palakkad Jn by official chainage or timetable). Line A runs from NCJ
# (470.97) to DG (179.07); km from NCJ = 470.97 - km.
RESEARCH = {
    'DG': ('Dindigul Jn', 179.07), 'ABI': ('Ambaturai', 190.19), 'KQN': ('Kodaikanal Road', 201.02),
    'VDP': ('Vadippatti', 212.09), 'SDN': ('Sholavandan', 219.83), 'SER': ('Samayanallur', 228.62),
    'KON': ('Kudal Nagar', 237.37), 'MDU': ('Madurai Jn', 241.12), 'TDN': ('Tirupparankundram', 247.80),
    'TMQ': ('Tirumangalam', 258.44), 'SVK': ('Sivarakottai', 268.0), 'KGD': ('Kalligudi', 272.89),
    'VPT': ('Virudunagar Jn', 284.30), 'TY': ('Tulukapatti', 299.62), 'SRT': ('Satur', 310.0),
    'NLL': ('Nalli', 320.92), 'CVP': ('Kovilpatti', 332.48), 'KPM': ('Kumarapuram', 342.96),
    'KDU': ('Kadambur', 354.79), 'MEJ': ('Vanchi Maniyachchi Jn', 368.78), 'NRK': ('Naraikkinar', 375.56),
    'GDN': ('Gangaikondan', 383.17), 'TAY': ('Talaiyuthu', 390.88), 'TEN': ('Tirunelveli Jn', 397.68),
    'MP': ('Melappalaiyam', 401.28), 'SGLM': ('Sengulam', 412.42), 'NNN': ('Nanguneri', 425.77),
    'VLY': ('Valliyur', 439.81), 'NPK': ('North Panakudi', 447.51), 'KVLK': ('Kaval Kinaru (H)', 451.56),
    'AAY': ('Aralvaymoli', 458.10), 'THX': ('Tovalai (H)', 461.35), 'NCJ': ('Nagercoil Jn', 470.97)}
NCJ_KM = 470.97
# Through route anchors, Nagercoil Jn to Dindigul Jn (the route is the shortest running-track
# path between consecutive anchors). Madurai Jn has no station node in the extract: its
# stop position (local_ref 2) stands for it.
ANCHORS = ['NCJ', 'TEN', 'MEJ', 'VPT', 'MDU', 'DG', 'TMP']
# The route runs on past Dindigul to Tamaraipadi, the first station on the Tiruchchirappalli
# line (line A's far end, a portal beyond Dindigul: docs/palakkad-nagercoil-extension.md 6.2).
END_STATION = 'DG'
STOP_STANDS_FOR = {'MDU': 7078542805}
JUNCTIONS = ['NCJ', 'TEN', 'MEJ', 'VPT', 'MDU', 'DG']
# Branches and the lines beyond Dindigul: (junction, first station(s) along the branch, what).
# Each is traced from the junction station to its first station(s) on the branch.
STUBS = [
    ('DG', ['VDM'], 'Tiruchchirappalli line (beyond Dindigul; line A runs on to Tamaraipadi)'),
    ('DG', ['KUTR', 'EDU'], 'Karur line'),
    ('DG', ['API'], 'Palani / Pollachi line (line B)'),
    ('MDU', ['MES'], 'Manamadurai / Rameswaram line (via Madurai East)'),
    ('MDU', ['NGMW', 'VAJ'], 'Bodinayakanur line'),
    ('VPT', ['SLGM', 'TTL'], 'Tenkasi line via Sivakasi'),
    ('VPT', ['APK'], 'Manamadurai line via Aruppukkottai'),
    ('MEJ', ['PYM', 'KLPM'], 'Tuticorin line'),
    ('TEN', ['PCO'], 'Tiruchendur line'),
    ('TEN', ['TYT', 'PEA'], 'Tenkasi line'),
    ('NCJ', ['NJT'], 'Coast line towards Thiruvananthapuram (in the game)'),
    ('NCJ', ['SUCH', 'CAPE'], 'Kanniyakumari line (in the game: the NCJ portal)')]


def _rail_ok(t):
    return t.get('railway') == 'rail' and t.get('gauge', '1676') in ('1676', '')


class Corridor:
    def __init__(self):
        from shapely.geometry import LineString
        from shapely.strtree import STRtree
        self.d = read(WORK/'rail_extra.json')
        self.tagged = {n['id']: n for n in self.d['nodes']}
        self.graph = defaultdict(list); self.points = {}; self.segments = {}; self.way_of = {}
        running = set()
        for w in self.d['ways']:
            if not _rail_ok(w['tags']): continue
            penalty = 5.0 if w['tags'].get('service') else 1.0
            for n, p in zip(w['nodes'], w['points']):
                self.points[n] = p
                if penalty == 1.0: running.add(n)
            for a, b in zip(w['nodes'], w['nodes'][1:]):
                dd = math.dist(self.points[a], self.points[b])
                self.graph[a].append((b, dd*penalty)); self.graph[b].append((a, dd*penalty))
                self.segments[min(a, b), max(a, b)] = w
        self.running = sorted(running)
        self.tree = cKDTree([self.points[n] for n in self.running])
        self.rails = [w for w in self.d['ways'] if _rail_ok(w['tags']) and len(w['points']) > 1]
        self.rail_lines = [LineString(w['points']) for w in self.rails]
        self.rail_index = STRtree(self.rail_lines)
        self.platforms = [w for w in self.d['ways'] if (w['tags'].get('railway') == 'platform' or w['tags'].get('public_transport') == 'platform')
                          and w['tags'].get('bus') != 'yes' and w['tags'].get('highway') != 'bus_stop' and len(w['points']) > 1]
        self.construction = [(w, LineString(w['points'])) for w in self.d['ways'] if w['tags'].get('railway') == 'construction' and len(w['points']) > 1]
        self.water = [w for w in self.d['water'] if len(w['points']) > 1]
        self.water_lines = [LineString(w['points']) for w in self.water]
        self.water_index = STRtree(self.water_lines)
        self.stations = {}
        for n in self.d['nodes']:
            t = n['tags']
            if t.get('railway') in ('station', 'halt') and t.get('ref') and t.get('station') != 'subway':
                self.stations.setdefault(t['ref'], dict(id=n['id'], code=t['ref'], name=t.get('name:en', t.get('name', '')), kind=t['railway'], point=n['point'], ll=n['ll'], tags=t))
        for code, nid in STOP_STANDS_FOR.items():
            if code not in self.stations and nid in self.tagged:
                n = self.tagged[nid]
                self.stations[code] = dict(id=nid, code=code, name=n['tags'].get('name', code), kind='stop_position', point=n['point'], ll=n['ll'], tags=n['tags'])

    def nearest(self, p):
        return self.running[self.tree.query(p)[1]]

    def path(self, a, b, avoid=None, exclude=frozenset()):
        """Shortest running-track path between two plan points (service tracks cost 5x).
        `avoid` (point, radius): nodes within it are not used; nor are `exclude` nodes."""
        start = self.nearest(a)
        goals = set(self.running[i] for i in self.tree.query_ball_point(b, self.tree.query(b)[0]+40.0))
        queue = [(0.0, start)]; dist = {start: 0.0}; prev = {}; end = None
        while queue:
            dd, n = heapq.heappop(queue)
            if n in goals: end = n; break
            if dd > dist[n]: continue
            for m, c in self.graph[n]:
                if avoid is not None and math.dist(self.points[m], avoid[0]) < avoid[1]: continue
                if m in exclude: continue
                if dd+c < dist.get(m, math.inf): dist[m] = dd+c; prev[m] = n; heapq.heappush(queue, (dd+c, m))
        if end is None: return []
        out = [end]
        while out[-1] != start: out.append(prev[out[-1]])
        return out[::-1]

    def polyline(self, nodes):
        return np.array([self.points[n] for n in nodes], dtype=float)


class Route:
    """A traced path as an axis: chainage from its first point, lateral right of travel."""
    def __init__(self, pts):
        from shapely.geometry import LineString
        keep = np.r_[True, np.linalg.norm(np.diff(pts, axis=0), axis=1) > 1e-6]
        self.pts = pts[keep]; self.line = LineString(self.pts)
        self.cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(self.pts, axis=0), axis=1))]
        self.length = float(self.cum[-1])

    def xy(self, s):
        return np.array(self.line.interpolate(min(max(s, 0.0), self.length)).coords[0])

    def tangent(self, s):
        a = self.xy(s-5.0); b = self.xy(s+5.0); v = b-a
        return v/max(np.linalg.norm(v), 1e-9)

    def frame(self, p):
        from shapely.geometry import Point
        s = float(self.line.project(Point(p))); t = self.tangent(s)
        return s, float(np.dot(np.asarray(p, dtype=float)-self.xy(s), np.array([-t[1], t[0]])))

    def normal_line(self, s, half):
        from shapely.geometry import LineString
        q = self.xy(s); t = self.tangent(s); n = np.array([-t[1], t[0]])
        return LineString([q-n*half, q+n*half]), q, n


def transect(C, R, s, half=60.0):
    """Railway tracks crossing the normal at s: [(lateral, way)] sorted by lateral."""
    g, q, n = R.normal_line(s, half)
    out = []
    for i in C.rail_index.query(g):
        x = C.rail_lines[i].intersection(g)
        if x.is_empty: continue
        for pt in ([x] if x.geom_type == 'Point' else [p for p in getattr(x, 'geoms', []) if p.geom_type == 'Point']):
            out.append((round(float(np.dot(np.array(pt.coords[0])-q, n)), 1), C.rails[int(i)]))
    out.sort(key=lambda e: e[0])
    return out


def _track_row(lateral, w):
    t = w['tags']
    return dict(lateral=lateral, way=w['id'], service=t.get('service', ''), usage=t.get('usage', ''),
                bridge=t.get('bridge', ''), name=t.get('name', ''))


def running_count(C, R, s, half=14.0):
    return len({w['id'] for lat, w in transect(C, R, s, half) if not w['tags'].get('service')})


def line_state(C, R, s, half=40.0):
    """At s: 2 = two or more running tracks mapped within `half` m of the route, 1.5 = one
    running track and one tagged railway=construction beside it (a second line mapped
    before it opened), 1 = single."""
    from shapely.geometry import LineString
    g, q, n = R.normal_line(s, half)
    run = {w['id'] for lat, w in transect(C, R, s, half) if not w['tags'].get('service')}
    if len(run) >= 2: return 2.0
    con = [w for w in C.construction if w[1].intersects(g)]
    return 1.5 if run and con else 1.0


STATE = {1.0: 'single', 1.5: 'double (second line tagged construction)', 2.0: 'double'}


def stretches(C, R, step=100.0):
    """Single/double by stretch (line_state every `step` m, a 5-sample majority), then runs."""
    s_all = np.arange(step/2, R.length, step)
    raw = np.array([line_state(C, R, s) for s in s_all])
    smooth = np.array([float(np.median(raw[max(0, i-2):i+3])) for i in range(len(raw))])
    runs = []
    for s, c in zip(s_all, smooth):
        c = 1.5 if 1.0 < c < 2.0 else float(c)
        if runs and runs[-1]['state'] == STATE[c]: runs[-1]['to_km'] = round((s+step/2)/1000, 2)
        else: runs.append(dict(state=STATE[c], from_km=round((s-step/2)/1000, 2), to_km=round((s+step/2)/1000, 2)))
    return runs, raw


def station_layout(C, R, s):
    """Tracks and platforms at a station: the widest of transects at s-250 .. s+250."""
    best = []
    for ds in (-250, -150, -50, 0, 50, 150, 250):
        hits = transect(C, R, s+ds, 80.0)
        if len(hits) > len(best): best = hits; at = ds
    plats = []
    for w in C.platforms:
        mid = R.frame(np.mean(w['points'], axis=0))
        if abs(mid[0]-s) > 700 or abs(mid[1]) > 80: continue
        along = [R.frame(p)[0] for p in w['points']]
        lo, hi = min(along), max(along)
        plats.append(dict(way=w['id'], from_m=round(lo-s), to_m=round(hi-s), lateral=round(mid[1], 1), length_m=round(hi-lo),
                          ref=w['tags'].get('ref', ''), tag='railway' if w['tags'].get('railway') == 'platform' else 'public_transport'))
    plats.sort(key=lambda p: p['lateral'])
    return dict(transect_at_m=at if best else 0, tracks=[_track_row(lat, w) for lat, w in best], platforms=plats)


def splits_on(C, R, runs, route_nodes, near=40.0):
    """Stretches where the route is single within `near` m but a second running line
    leaves and rejoins it (two single lines on their own alignments, as the Walayar ghat's):
    where it parts and rejoins (km on the route), its own length, how far apart."""
    from shapely.geometry import Point
    out = []
    for run in runs:
        if run['state'] != 'single' or run['to_km']-run['from_km'] < .5: continue
        a, b = run['from_km']*1000, run['to_km']*1000
        def other(s):
            for lat, w in transect(C, R, s, near):
                if w['tags'].get('service') or abs(lat) < 1.0: continue
                return w
            return None
        wa = next((w for s in np.arange(a, a-1500, -50) if (w := other(s)) is not None), None)
        wb = next((w for s in np.arange(b, b+1500, 50) if (w := other(s)) is not None), None)
        if wa is None or wb is None: continue
        pa = min(wa['nodes'], key=lambda n: math.dist(C.points[n], R.xy(a)))
        pb = min(wb['nodes'], key=lambda n: math.dist(C.points[n], R.xy(b)))
        part = C.path(C.points[pa], C.points[pb], exclude=route_nodes - {pa, pb})
        if not part: continue
        S = Route(C.polyline(part))
        apart = max(R.line.distance(Point(C.points[n])) for n in part)
        s0 = R.frame(C.points[part[0]])[0]; s1 = R.frame(C.points[part[-1]])[0]
        ways_all = sorted({C.segments[min(x, y), max(x, y)]['id'] for x, y in zip(part, part[1:])})
        out.append(dict(from_km=round(s0/1000, 3), to_km=round(s1/1000, 3), route_m=round(s1-s0), other_m=round(S.length), apart_m=round(apart),
                        ways=ways_all[:40], ways_all=ways_all, nodes=part))
    return out


def bridges_on(C, R, near=25.0):
    from shapely.geometry import LineString, Point
    found = []
    for w, g in zip(C.rails, C.rail_lines):
        t = w['tags']
        if t.get('bridge') in (None, 'no') or t.get('service'): continue
        mid = g.interpolate(.5, normalized=True)
        if R.line.distance(mid) > near: continue
        a = R.frame(w['points'][0])[0]; b = R.frame(w['points'][-1])[0]
        lo, hi = sorted((a, b))
        water = sorted({C.water[int(i)]['tags'].get('name', C.water[int(i)]['tags'].get('waterway')) for i in C.water_index.query(g.buffer(8.0))
                        if C.water_lines[int(i)].intersects(g.buffer(8.0))})
        found.append(dict(lo=lo, hi=hi, length=g.length, way=w['id'], lateral=R.frame(mid.coords[0])[1], water=water))
    found.sort(key=lambda b: b['lo'])
    groups = []
    for b in found:
        if groups and b['lo'] <= groups[-1]['to_m']+5:
            g = groups[-1]; g['to_m'] = max(g['to_m'], b['hi']); g['ways'].append(b['way']); g['decks'] += 1
            g['length_m'] = max(g['length_m'], round(b['length'])); g['crosses'] = sorted(set(g['crosses']) | set(b['water']))
        else:
            groups.append(dict(from_m=b['lo'], to_m=b['hi'], length_m=round(b['length']), ways=[b['way']], decks=1, crosses=b['water']))
    for g in groups:
        g['km'] = round((g['from_m']+g['to_m'])/2000, 2); g['from_m'] = round(g['from_m']); g['to_m'] = round(g['to_m'])
    return groups


def crossings_on(C, R, near=30.0):
    from shapely.geometry import Point
    out = []
    for n in C.d['nodes']:
        if n['tags'].get('railway') != 'level_crossing': continue
        if R.line.distance(Point(n['point'])) > near: continue
        s, lat = R.frame(n['point'])
        out.append(dict(km=round(s/1000, 3), node=n['id'], barrier=n['tags'].get('crossing:barrier', ''), name=n['tags'].get('name', '')))
    out.sort(key=lambda c: c['km'])
    return out


def leave_point(C, R, nodes, tol=20.0):
    """Where a path that starts on the route leaves it: (s, lateral at 1 km out, its first
    node off the route, the path's length beyond, heading out relative to the route)."""
    from shapely.geometry import Point
    last = 0
    for i, n in enumerate(nodes):
        if R.line.distance(Point(C.points[n])) <= tol: last = i
        elif i > last+3: break
    s0, _ = R.frame(C.points[nodes[last]])
    p = C.polyline(nodes[last:])
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))] if len(p) > 1 else np.array([0.0])
    k = int(np.searchsorted(cum, min(1000.0, cum[-1])))
    k = min(k, len(p)-1)
    out = p[k]-p[0]
    t = R.tangent(s0)
    along = float(np.dot(out, t)); side = float(np.dot(out, [-t[1], t[0]]))
    return dict(leave_km=round(s0/1000, 3), heads='towards Dindigul' if along > 0 else 'towards Nagercoil',
                side='right' if side > 0 else 'left', beyond_m=round(float(cum[-1])), angle_deg=round(math.degrees(math.atan2(side, along)), 1))


def path_tracks(C, nodes, step=100.0):
    """Single or double along a traced path, as the share of samples with 2+ running tracks."""
    if len(nodes) < 2: return dict(length_m=0, double_share=0.0)
    R = Route(C.polyline(nodes))
    if R.length < 50: return dict(length_m=round(R.length), double_share=0.0)
    counts = [running_count(C, R, s) for s in np.arange(step/2, R.length, step)]
    names = sorted({C.segments[min(a, b), max(a, b)]['tags'].get('name', '') for a, b in zip(nodes, nodes[1:])} - {''})
    return dict(length_m=round(R.length), double_share=round(float(np.mean([c >= 2 for c in counts])), 2), names=names)


def coast_position(p):
    """(coast chainage, lateral) of a plan point on the game's coast axis."""
    import branch_common as bc
    axis, route, _ = bc.coast_axis()
    lo = axis.local(260000, 280000)
    return lo.frame(p), {st['code']: float(st['s']) for st in route['stations'][-5:]}


def survey():
    C = Corridor()
    missing = [c for c in ANCHORS if c not in C.stations]
    assert not missing, ('anchors without a station', missing)
    nodes = []
    for a, b in zip(ANCHORS, ANCHORS[1:]):
        part = C.path(C.stations[a]['point'], C.stations[b]['point'])
        assert part, ('no mapped path', a, b)
        nodes += part if not nodes else part[1:]
    R = Route(C.polyline(nodes))
    end_s = R.frame(C.stations[END_STATION]['point'])[0]
    result = dict(source=C.d['source'], attribution='Map data © OpenStreetMap contributors, ODbL 1.0',
                  route=dict(from_='NCJ', to=ANCHORS[-1], length_m=round(R.length, 1), to_dg_m=round(end_s, 1), official_km=round(NCJ_KM-179.07, 2), nodes=len(nodes)))
    # Stations and halts along the route.
    on = []
    for code, st in C.stations.items():
        s, lat = R.frame(st['point'])
        if abs(lat) > 400 or s < -1 or s > R.length+1: continue
        if s <= 1 and math.dist(st['point'], R.xy(0)) > 400: continue
        if s >= R.length-1 and math.dist(st['point'], R.xy(R.length)) > 400: continue
        row = dict(code=code, name=st['name'], osm=st['id'], kind=st['kind'], km=round(s/1000, 3), lateral_m=round(lat, 1), ll=st['ll'])
        if code in RESEARCH: row['research_km'] = round(NCJ_KM-RESEARCH[code][1], 2); row['diff_km'] = round(row['km']-row['research_km'], 2)
        row.update(station_layout(C, R, s))
        on.append(row)
    on.sort(key=lambda r: r['km'])
    result['stations'] = on
    result['research_not_mapped'] = [dict(code=c, name=v[0], research_km=round(NCJ_KM-v[1], 2)) for c, v in RESEARCH.items() if c not in {r['code'] for r in on}]
    runs, raw = stretches(C, R)
    result['tracks'] = runs
    # Per section between consecutive mapped stations: the share of each state outside the
    # stations themselves (1 km round each station point left out).
    sections = []
    s_all = np.arange(50.0, R.length, 100.0)
    for a, b in zip(on, on[1:]):
        lo, hi = a['km']*1000+500, b['km']*1000-500
        k = (s_all > lo) & (s_all < hi)
        vals = raw[k]
        shares = {STATE[v]: round(float(np.mean(vals == v)), 2) for v in (1.0, 1.5, 2.0) if len(vals) and np.mean(vals == v) > 0}
        sections.append(dict(a=a['code'], b=b['code'], km=round(b['km']-a['km'], 2), shares=shares))
    result['sections'] = sections
    result['splits'] = [{k: v for k, v in x.items() if k not in ('nodes', 'ways_all')} for x in splits_on(C, R, runs, set(nodes))]
    result['bridges'] = bridges_on(C, R)
    result['level_crossings'] = crossings_on(C, R)
    result['construction_near'] = sorted({w['id'] for w in C.d['ways'] if w['tags'].get('railway') == 'construction'
                                          and R.line.distance(__import__('shapely.geometry', fromlist=['LineString']).LineString(w['points'])) < 30})
    # Branches, stubs and the lines beyond Dindigul.
    stubs = []
    for junction, targets, what in STUBS:
        st = C.stations[junction]; s_j = R.frame(st['point'])[0]
        target = next((t for t in targets if t in C.stations), None)
        if target is None:
            stubs.append(dict(junction=junction, what=what, error='no station ' + '/'.join(targets))); continue
        part = C.path(st['point'], C.stations[target]['point'])
        if not part:
            stubs.append(dict(junction=junction, what=what, to=target, error='no mapped path')); continue
        row = dict(junction=junction, what=what, to=target, to_name=C.stations[target]['name'])
        row.update(leave_point(C, R, part)); row['leave_from_station_m'] = round(row['leave_km']*1000-s_j)
        row.update(path_tracks(C, part))
        stubs.append(row)
    result['stubs'] = stubs
    # The Nagercoil bypass: Nagercoil Town to Tovalai without entering Nagercoil Jn's station area.
    ncj = C.stations['NCJ']['point']
    direct = C.path(C.stations['NJT']['point'], C.stations['THX']['point'])
    via = C.path(C.stations['NJT']['point'], ncj) + C.path(ncj, C.stations['THX']['point'])[1:]
    clear = C.path(C.stations['NJT']['point'], C.stations['THX']['point'], avoid=(ncj, 400.0))
    by = {}
    if clear:
        P = Route(C.polyline(clear)); V = Route(C.polyline(via))
        shared = set(via)
        off = [n for n in clear if n not in shared]
        by = dict(njt_thx_without_ncj_m=round(P.length), njt_thx_via_ncj_m=round(V.length), shortest_takes_ncj=any(math.dist(C.points[n], ncj) < 400 for n in direct))
        if off:
            seg = [n for n in clear[clear.index(off[0])-1:clear.index(off[-1])+2]]
            S = Route(C.polyline(seg))
            ways = sorted({C.segments[min(a, b), max(a, b)]['id'] for a, b in zip(seg, seg[1:])})
            by.update(chord_m=round(S.length), chord_ways=ways, chord_tags=[C.segments[min(a, b), max(a, b)]['tags'] for a, b in zip(seg[:2], seg[1:3])][:1],
                      chord_tracks=path_tracks(C, seg), coast_end=coast_position(C.points[seg[0]])[0], line_end_km=round(R.frame(C.points[seg[-1]])[0]/1000, 3))
    result['nagercoil_bypass'] = by
    # Where the Tirunelveli line joins the coast at Nagercoil Jn (coast chainage of the point
    # where the route's tracks leave the coast tracks towards Nagercoil Town).
    tvc = C.path(ncj, C.stations['NJT']['point']); cape = C.path(ncj, C.stations['SUCH']['point'])
    (cs, clat), coast_st = coast_position(C.points[nodes[0]])
    lp_tvc = leave_point(C, R, tvc); lp_cape = leave_point(C, R, cape)
    result['nagercoil'] = dict(route_start_coast_s=round(cs, 1), route_start_lateral=round(clat, 1), coast_stations=coast_st,
                               towards_njt=lp_tvc, towards_kanniyakumari=lp_cape)
    # The Vanchi Maniyachchi bypass (MEJ bypass, 0.74 km by the division map): Talaiyuthu side to the Tuticorin line.
    mej = C.stations['MEJ']['point']
    tut = next(c for c in ('PYM', 'KLPM') if c in C.stations)
    a = C.path(C.stations['NRK']['point'], C.stations[tut]['point'], avoid=(mej, 500.0))
    b = C.path(C.stations['NRK']['point'], mej) + C.path(mej, C.stations[tut]['point'])[1:]
    result['mej_bypass'] = dict(nrk_to_tuticorin_line_without_mej_m=round(Route(C.polyline(a)).length) if a else None,
                                via_mej_m=round(Route(C.polyline(b)).length) if len(b) > 1 else None)
    kr.write_json(WORK/'corridor.json', result)
    report(result)


def report(r):
    print('route NCJ -> DG mapped %.2f km (official %.2f); on to %s %.2f km' % (r['route']['to_dg_m']/1000, r['route']['official_km'], r['route']['to'], r['route']['length_m']/1000))
    print('\nstations on the route:')
    for s in r['stations']:
        plats = len(s['platforms']); tr = len(s['tracks'])
        print('  %-5s %-28s %8.3f  res %7s  d %6s  lat %6.1f  tracks %2d  platforms %d  %s' % (
            s['code'], s['name'][:28], s['km'], s.get('research_km', '-'), s.get('diff_km', '-'), s['lateral_m'], tr, plats, s['kind']))
    print('\nresearch stations not mapped on the route:', r['research_not_mapped'])
    print('\ntracks by stretch:')
    for t in r['tracks']: print('  %7.2f - %7.2f km  %s' % (t['from_km'], t['to_km'], t['state']))
    print('\nby section:')
    for t in r['sections']: print('  %-5s %-5s %7.2f km  %s' % (t['a'], t['b'], t['km'], t['shares']))
    print('\nbridges (%d):' % len(r['bridges']))
    for b in r['bridges']: print('  km %7.2f  %4d m  decks %d  %s  %s' % (b['km'], b['length_m'], b['decks'], ','.join(map(str, b['ways'])), '; '.join(b['crosses'])))
    print('\nlevel crossings: %d' % len(r['level_crossings']))
    print('\nsplits (two single lines apart):')
    for x in r['splits']: print('  ', {k: v for k, v in x.items() if k != 'ways'})
    print('\nstubs:')
    for s in r['stubs']: print('  ', s)
    print('\nNagercoil:', r['nagercoil'])
    print('\nNagercoil bypass:', r['nagercoil_bypass'])
    print('\nMEJ bypass:', r['mej_bypass'])
    print('\nconstruction ways near the route:', r['construction_near'])


# ---------------------------------------------------------------- the plan: line A's line file

COAST = ROOT/'data/routes/kerala_coast'
LINES_DIR = COAST/'lines'      # (where stubs are written; chennai_line.py may try things in another folder)
LINE = COAST/'lines/dindigul.json'
BYPASS = COAST/'lines/nagercoil_bypass.json'
LINE_ID, SWITCH, SLOT = 'dindigul', 'dindigul_line', 11
BYPASS_ID, BYPASS_SLOT = 'nagercoil_bypass', 12
SPLIT_SLOTS = (13, 14)
# Platforms by the research (Part 2: Wikipedia / India Rail Info); 2 where it has none.
PLATFORMS = {'TEN': 5, 'MDU': 7, 'VPT': 4, 'MEJ': 3, 'DG': 5, 'CVP': 3, 'VLY': 3, 'SRT': 2}
LARGE = ('TEN', 'MDU', 'DG', 'VPT', 'MEJ')
# Depot stations along the line (`depots`): Madurai (453 coaches, 4 pit lines) and
# Tirunelveli (270 coaches, 3 pit lines), research 2.8.
DEPOTS = ('TEN', 'MDU')
# Nagercoil Jn's L throat: the mapped Tirunelveli line leaves the Down side 745 m out,
# inside the game's throat (fan about 630 m, crossovers out to about 890 m), so the
# junction is at the Down fan (`anchor: "fan"`, as Shoranur's Palakkad junction): the joint
# NCJ_FAN_STEM beyond the fan, before the crossovers; the line starts on the mapped track
# where it is LEAVE_AT m clear of the coast's axis. The bypass's junctions use NCJ_STEM and
# NCJ_LEAD (joint beyond a cabin's crossovers, point beyond the joint).
NCJ_FAN_STEM, LEAVE_AT = 10.0, 20.0
NCJ_STEM, NCJ_LEAD = 60.0, 300.0
# Double lines here are often laid as a second track on its own formation 10-17 m from the
# first (the 2018-25 doublings): the running pair is looked for up to this far apart.
PAIR_WIDE = 25.0
# Track beyond Tamaraipadi's station point for its throat and the portal.
BEYOND = 3000.0
CABIN_ROADS = 520.0
# The Nagercoil bypass as mapped (survey: 866 m, single, electrified).
BYPASS_WAYS = (642058775, 642058776)
GRADE_CAP = 0.0125


def lane_faces(roads, info):
    """Every lane gets a platform face: where the mapped (or the research's count of)
    faces all stand on one lane's roads (Gangaikondan: only its Up loops), the other lane's
    main gets one reconstructed, on its outer side if there is room, else the inner (a
    train calls on its own lane's roads: the dispatcher receives it there)."""
    for lane in ('D', 'U'):
        if any(r['lane'] == lane and r['platform_width'] > 0 for r in roads): continue
        main = next(r for r in roads if r['lane'] == lane and r['service'] == 'main')
        other = next(r for r in roads if r['lane'] != lane and r['service'] == 'main')
        outer = -1 if main['offset'] < other['offset'] else 1
        for side in (outer, -outer):
            gap = min([abs(o['offset']-main['offset']) for o in roads if o is not main and (o['offset']-main['offset'])*side > 0], default=20.0)
            if gap >= 3.43+4.1:
                main['platform_side'] = side; main['platform_width'] = round(min(3.43, gap-4.1), 2)
                main['evidence'] += '; platform face reconstructed so that this lane has one (none mapped on it)'
                info['reconstructed_faces'] = info['reconstructed_faces'] + [main['osm_way']]; info['faces'] += 1
                break


def u_shift(rails, axis, zones):
    """palakkad_line.u_shift with the running pair looked for up to PAIR_WIDE m apart."""
    import palakkad_line as pl
    from scipy.ndimage import gaussian_filter1d, median_filter
    T = pl.Transect(rails, axis); chain = T.chain
    shift = np.full(len(axis), np.nan)
    for i in range(0, len(axis), 4):
        s = chain[i]
        if any(lo <= s <= hi for lo, hi in zones): continue
        tracks, _ = T(s, PAIR_WIDE+2)
        here = [r for r in tracks if abs(r['offset']) < 1.6 and r['service'] == 'main']
        others = [r for r in tracks if r['service'] == 'main' and 3.2 < abs(r['offset']) < PAIR_WIDE and r['parallel'] > .97]
        if not here: continue
        right = [r['offset'] for r in others if r['offset'] > 0]; left = [r['offset'] for r in others if r['offset'] < 0]
        shift[i] = min(right) if right and not left else 0.0
    idx = np.where(~np.isnan(shift))[0]
    full = np.interp(np.arange(len(axis)), idx, shift[idx])
    full = median_filter(full, size=61, mode='nearest')
    return gaussian_filter1d(full, 12, mode='nearest')


class _Rails:
    """The corridor extract in the shape palakkad_line's helpers read. Ways tagged
    railway=construction are taken as running track: the second lines they stand for
    opened 2021-25 (docs/extension-plan.md 4.2; the coast's precedent)."""
    def __init__(self, C):
        ways = []
        for w in C.d['ways']:
            if w['tags'].get('railway') == 'construction' and len(w['points']) > 1:
                w = dict(w, tags=dict(w['tags'], railway='rail', mapped_as='construction'))
            ways.append(w)
        self.data = dict(ways=ways, source=C.d['source'])
        self.extra = dict(ways=C.d['ways'], nodes=C.d['nodes'])
        self.points = C.points
        # The route joins paths traced station to station: where two meet, consecutive
        # nodes may not share a way (no segment, so no bridge there).
        class _Segments(dict):
            def __missing__(self, key): return dict(id=-1, tags={})
        self.segments = _Segments(C.segments)


def _station_list(C, R):
    on = []
    for code, st in C.stations.items():
        s, lat = R.frame(st['point'])
        if abs(lat) > 400 or s < -1 or s > R.length+1: continue
        if s <= 1 and math.dist(st['point'], R.xy(0)) > 400: continue
        if s >= R.length-1 and math.dist(st['point'], R.xy(R.length)) > 400: continue
        on.append((s, code))
    return [c for s, c in sorted(on) if c != 'NCJ']


def _route_nodes(C):
    nodes = []
    for a, b in zip(ANCHORS, ANCHORS[1:]):
        part = C.path(C.stations[a]['point'], C.stations[b]['point'])
        assert part, ('no mapped path', a, b)
        nodes += part if not nodes else part[1:]
    return nodes


def plan():
    import palakkad_line as pl
    import branch_common as bc
    from shapely.geometry import LineString, Point
    from scipy.ndimage import gaussian_filter1d
    WORK.mkdir(parents=True, exist_ok=True)
    C = Corridor(); RA = _Rails(C); P = C.points
    nodes = _route_nodes(C)
    RR = Route(C.polyline(nodes))
    codes = _station_list(C, RR)
    km_ncj = {c: RR.frame(C.stations[c]['point'])[0] for c in codes}
    print('stations', len(codes), ' '.join(codes), flush=True)

    # ---- Nagercoil Jn: where the game's junction stands on the coast.
    route = read(COAST/'route.json'); ops = read(COAST/'operations.json')
    ncj = next(s for s in route['stations'] if s['code'] == 'NCJ'); ncj_s = float(ncj['s'])
    ncj_op = next(o for o in ops['stations'] if o['code'] == 'NCJ')
    ncj_throat = pl.throat_extent(ncj_op['roads'], ncj_op['through'], ncj_op.get('crossovers', ['L', 'R']))
    d_ncj = next(float(r['offset']) for r in ncj_op['roads'] if r['lane'] == 'D' and r['service'] == 'main')
    axis_c, _, _ = bc.coast_axis(); lo = axis_c.local(ncj_s-8000, ncj_s+2000)
    # The mapped line A from where it is LEAVE_AT m clear of the coast's axis (it leaves the
    # coast's Down track 745 m out of NCJ): the junction point, where this axis starts.
    raw = pl.resample(C.polyline(nodes))
    k0 = next(i for i, p in enumerate(raw) if lo.line.distance(Point(p)) > LEAVE_AT and i > 20)
    blended = raw[k0:]
    other_s, other_lat, _ = pl.on_axis(lo.xz, lo.chain, blended[0])
    fan_m = pl.throat_extent(ncj_op['roads'], ncj_op['through'], [])['L']
    blend = dict(fan_from_ncj_m=round(fan_m, 1), point_from_ncj_m=round(ncj_s-other_s, 1), mapped_leave_from_ncj_m=745.0)
    print(f"NCJ junction point at coast {other_s:.1f} ({ncj_s-other_s:.0f} m out), lateral {other_lat:+.2f}; NCJ fan {fan_m:.0f} m out", flush=True)
    bl = LineString(blended); tmp_at = bl.project(Point(C.stations['TMP']['point']))
    cum0 = pl.chain_of(blended); blended = blended[:int(np.searchsorted(cum0, tmp_at+BEYOND))+1]
    linear = pl.resample(blended); lchain = pl.chain_of(linear); lline = LineString(linear)
    at = {c: lline.project(Point(C.stations[c]['point'])) for c in codes}
    recon_end = 0.0

    # ---- splits (two single lines on their own alignments): the survey's method.
    runs, _ = stretches(C, RR)
    sp_raw = splits_on(C, RR, runs, set(nodes))
    split_zone = []
    for sp in sp_raw:
        a_ = lline.project(Point(P[sp['nodes'][0]])); b_ = lline.project(Point(P[sp['nodes'][-1]]))
        split_zone.append((min(a_, b_)-300, max(a_, b_)+300))

    # ---- the axis onto the right-hand running line (U), as palakkad_line.
    zones = [(at[c]-700, at[c]+700) for c in codes] + split_zone + [(0, recon_end+300)]
    shift = u_shift(RA, linear, zones)
    ramp = np.clip((lchain-recon_end)/400, 0, 1); ramp = ramp*ramp*(3-2*ramp)
    shift = shift*ramp
    axis = pl.apply_shift(linear, shift)
    T = pl.Transect(RA, axis)
    bumps = np.zeros(len(axis))
    for c in codes:
        tracks, _ = T(at[c], PAIR_WIDE+2)
        cand = [t for t in tracks if t['service'] == 'main' and t['parallel'] > .94]
        if c in pl.RUNNING:
            hit = [t for t in T(at[c], 60.0)[0] if t['way'] == pl.RUNNING[c]['U']]
            u0 = hit[0]['offset'] if hit else 0.0; uway = pl.RUNNING[c]['U']
        else:
            mains = sorted(t['offset'] for t in cand)
            pairs = [(abs(b-a-pl.SPACING), b) for a, b in zip(mains, mains[1:]) if 3.0 <= b-a <= PAIR_WIDE]
            u0 = min(pairs)[1] if pairs else min(mains, key=abs, default=0.0)
            uway = next(t['way'] for t in cand if t['offset'] == u0) if cand else None
        near = np.where(np.abs(lchain-at[c]) < 900)[0]
        meas = {}
        for i in near[::4]:
            hit = [t['offset'] for t in T(lchain[i], 40.0)[0] if t['way'] == uway]
            if hit: meas[i] = min(hit, key=lambda o: abs(o-u0))
        if meas:
            ks = np.array(sorted(meas)); vs = np.array([meas[k] for k in ks]); want = np.interp(near, ks, vs)
        else: want = np.full(len(near), u0)
        w = np.clip(1-np.abs(lchain[near]-at[c])/900, 0, 1); w = np.clip(w*2.5, 0, 1); w = w*w*(3-2*w)
        bumps[near] = bumps[near]*(1-w) + want*w
    bumps *= ramp
    axis = pl.apply_shift(axis, bumps)
    target = gaussian_filter1d(axis, 8.0, axis=0, mode='nearest')
    taper = np.clip((lchain-300)/300, 0, 1); taper = taper*taper*(3-2*taper)
    axis = axis + (target-axis)*taper[:, None]
    chain = pl.chain_of(axis); line = LineString(axis)
    at = {c: line.project(Point(C.stations[c]['point'])) for c in codes}
    # A station point at the middle of its mapped platforms (the game centres its roads and
    # platforms there): Tirunelveli's station node, for one, stands at their south end.
    centred = {}
    for c in codes:
        mid = platform_centre(C, axis, chain, c, at[c])
        if mid is not None and abs(mid-at[c]) > 25: centred[c] = round(mid-at[c], 1); at[c] = mid
    print('stations centred on their mapped platforms (m):', centred, flush=True)
    T = pl.Transect(RA, axis)
    print(f'plan length {chain[-1]/1000:.3f} km; largest shift {np.abs(shift+bumps).max():.1f} m', flush=True)

    # ---- rail heights: SRTM, pinned to the coast's rail at the junction point.
    dem = kr.Elevation()
    y_junction = float(lo.height(other_s))
    rail, ground = pl.rail_profile(axis, dem, cap=GRADE_CAP, pins=((0, y_junction),))
    covered = float(np.mean(ground != 0))
    grade = np.diff(rail)/np.maximum(np.diff(chain), 1e-6)
    print(f'rail {rail.min():.1f}..{rail.max():.1f} m; steepest {np.abs(grade).max()*100:.2f}%; terrain coverage {covered*100:.0f}%', flush=True)

    # ---- stations
    b_ways = set()
    for sp in sp_raw: b_ways |= set(sp['ways_all'])
    stations = []; operations = []; signs = {}; throat_out = {}; down_lateral = {}
    for code in codes:
        s_ = C.stations[code]; p = Point(s_['point']); d = line.distance(p)
        assert d < 150, (code, d)
        tags = s_['tags']
        name = s_['name'] or code
        local = tags.get('name:ta', '')
        # The Down main: the running track left of the axis's (U) nearest one track spacing,
        # up to PAIR_WIDE away (station_roads looks only 3-9 m away unless told the way).
        mains = [t for t in T(at[code], 40.0)[0] if t['service'] == 'main' and t['parallel'] > .94]
        u_t = min(mains, key=lambda t: abs(t['offset']))
        d_t = sorted([t for t in mains if -PAIR_WIDE < t['offset']-u_t['offset'] < -3.0], key=lambda t: abs(t['offset']-u_t['offset']+pl.SPACING))
        roads, goods, info = pl.station_roads(T, code, at[code], PLATFORMS.get(code, 2), b_ways | ({d_t[0]['way']} if d_t else set()))
        lane_faces(roads, info)
        mapped_end = {}
        if code in STATION_PLANS:
            l_out, r_out, brs = STATION_PLANS[code]
            spacing_ = -next(float(r['offset']) for r in roads if r['lane'] == 'D' and r['service'] == 'main')
            try:
                plan_, tails_, kept_ = station_plan(C, axis, chain, code, at[code], roads, l_out, r_out, brs, spacing_)
                dropped = [int(r['road']) for r in roads if r not in kept_]
                roads = kept_
                mapped_end = dict(plan=plan_)
                for tag_, end_, first_ in brs:
                    THROAT_INFO.setdefault(code, {})[first_] = dict(end=end_, tag=tag_, plan=True, start=tails_[tag_][1][0], node=tails_[tag_][0], first=first_, tail=tails_[tag_][1])
                print(f"{code} laid whole as mapped: {len(plan_['tracks'])} tracks, {len(plan_['crossovers'])} crossovers, roads {sorted(plan_['roads'], key=int)} (left out {plan_['roads_left_out']}); no way for {plan_['missing_ways']}", flush=True)
            except AssertionError as e:
                print(f'{code}: not laid whole as mapped: {e}', flush=True)
        if code in MAPPED_ENDS:
            end_, tag_, first_, s_in, s_out = MAPPED_ENDS[code]
            bnodes = C.path(C.stations[code]['point'], C.stations[first_]['point'])
            spacing_ = -next(float(r['offset']) for r in roads if r['lane'] == 'D' and r['service'] == 'main')
            try:
                th, joint_, start_, tail_ = mapped_throat(C, axis, chain, code, at[code], roads, end_, tag_, bnodes, s_in, s_out, spacing_)
                mapped_end = dict(throat=th)
                THROAT_INFO.setdefault(code, {})[first_] = dict(end=end_, tag=tag_, joint=joint_, start=start_, first=first_, tail=tail_)
                print(f"{code} {end_} end laid as mapped: {len(th['nodes'])} nodes, {len(th['edges'])} tracks, {len(th['switches'])} switches; roads {th['roads']}", flush=True)
            except AssertionError as e:
                print(f'{code}: its {end_} end not laid as mapped: {e}', flush=True)
        through = len(roads) <= 2
        throat_out[code] = pl.throat_extent(roads, through, ['L', 'R'])
        down_lateral[code] = next(float(r['offset']) for r in roads if r['lane'] == 'D' and r['service'] == 'main')
        klass = 'large' if code in LARGE else ('halt' if s_['kind'] == 'halt' or through else 'roadside')
        stations.append(dict(code=code, name=name, local_name=local, osm_id=s_['id'], lon=s_['ll'][0], lat=s_['ll'][1], s=round(at[code], 3),
            distance=round(d, 2), point=s_['point'], height=round(float(np.interp(at[code], chain, rail)), 2),
            km=round(km_ncj[code]/1000, 3), km_from_ncj=round(km_ncj[code]/1000, 3),
            research_km_from_ncj=round(NCJ_KM-RESEARCH[code][1], 2) if code in RESEARCH else None,
            osm_kind=s_['kind'], osm_ele=tags.get('ele'), halt=through, major=code in LARGE, line=LINE_ID, state='TN', **{'class': klass}))
        operations.append(dict(code=code, through=through, roads=roads, goods_lines=goods, passenger_open=True, **mapped_end,
            register_platforms=PLATFORMS.get(code, 2), register_code=code, register_name=name, register_km=round(km_ncj[code]/1000, 2),
            mapped_platform_faces=info['mapped_faces'], platform_faces=info['faces'], reconstructed_faces=info['reconstructed_faces'],
            osm_transect=info['transect'],
            source='OSM 2026-10-01 cross-section at the station (palakkad_line.station_roads); platform count from the research (2 where it has none)',
            geometry_scope='Road offsets and sides from the mapped tracks; throats reconstructed; road numbers are game IDs, not official platform numbers.'))
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=tags.get('name:hi', ''), display_code=code, script='Tamil',
            hindi_checked=False)
        print(f"{code:5} {at[code]/1000:8.3f} km  pf {PLATFORMS.get(code, 2)} faces mapped {info['mapped_faces']} total {info['faces']}  roads " +
            ' '.join(f"{r['road']}:{r['lane']}{'M' if r['service'] == 'main' else 'L'}{r['offset']:+.1f}{'P' if r['platform_side'] else ''}" for r in roads) +
            f"  h {stations[-1]['height']:.0f}", flush=True)
    order = [s['code'] for s in stations]
    assert all(a['s'] < b['s'] for a, b in zip(stations, stations[1:])), order

    # ---- splits: the D lane (towards Dindigul) on its own axis, as the Walayar ghat's line B.
    splits = []
    for k, sp in enumerate(sp_raw):
        pts = C.polyline(sp['nodes'])
        if line.project(Point(pts[0])) > line.project(Point(pts[-1])): pts = pts[::-1]
        legpts = pl.resample(pts); lc = pl.chain_of(legpts)
        tgt = gaussian_filter1d(legpts, 8.0, axis=0, mode='nearest')
        tp = np.clip(np.minimum(lc, lc[-1]-lc)/150, 0, 1); tp = tp*tp*(3-2*tp)
        legpts = legpts + (tgt-legpts)*tp[:, None]
        ds, dl, _ = pl.on_axis(axis, chain, legpts[0]); cs, cl, _ = pl.on_axis(axis, chain, legpts[-1])
        a = max((c for c in order if at[c] < ds), key=lambda c: at[c]); b = min((c for c in order if at[c] > cs), key=lambda c: at[c])
        need_d = at[a]+throat_out[a]['R']+pl.SPLIT_MARGIN; need_c = at[b]-throat_out[b]['L']-pl.SPLIT_MARGIN
        blended_ends = {}
        if ds < need_d: legpts, blended_ends['diverge'] = pl.blend_end(axis, chain, legpts, need_d, down_lateral[a])
        if cs > need_c:
            rev, blended_ends['converge'] = pl.blend_end(axis, chain, legpts[::-1], need_c, down_lateral[b], backwards=True)
            legpts = rev[::-1]
        if blended_ends:
            legpts = pl.resample(legpts)
            if np.linalg.norm(legpts[-1]-legpts[-2]) < 1.0: legpts = np.delete(legpts, -2, axis=0)
        lc = pl.chain_of(legpts)
        ds, dl, _ = pl.on_axis(axis, chain, legpts[0]); cs, cl, _ = pl.on_axis(axis, chain, legpts[-1])
        y0 = float(np.interp(ds, chain, rail)); y1 = float(np.interp(cs, chain, rail))
        brail, _ = pl.rail_profile(legpts, dem, cap=GRADE_CAP, pins=((0, y0), (len(legpts)-1, y1)))
        lline2 = LineString(legpts)
        bnodes = [n for n in sp['nodes'] if lline2.distance(Point(P[n])) < 15]
        bspans, bbridges = pl.spans_on(RA, bnodes, lline2)
        sep = max(line.distance(Point(q)) for q in legpts[::10])
        splits.append(dict(lane='D', a=a, b=b, slot=SPLIT_SLOTS[k], real_line='the Dindigul-bound line (railway:preferred_direction forward, towards Dindigul)',
            diverge_s=round(ds, 3), converge_s=round(cs, 3), diverge_lateral=round(dl, 2), converge_lateral=round(cl, 2),
            length_m=round(float(lc[-1]), 3), main_length_m=round(cs-ds, 3), max_separation_m=round(float(sep), 1),
            osm_ways=sorted(sp['ways_all']),
            alignment=[[round(float(q[0]), 3), round(float(y), 3), round(float(q[1]), 3)] for q, y in zip(legpts, brail)],
            chainage=[round(float(x), 3) for x in lc], spans=bspans, bridges=bbridges,
            curves=pl.curves(legpts, lc, 110), gradients=pl.gradients(brail, lc),
            rail_range_m=[round(float(brail.min()), 1), round(float(brail.max()), 1)],
            **(dict(reconstructed_ends=blended_ends) if blended_ends else {})))
        print(f"split {a}-{b} slot {SPLIT_SLOTS[k]}: {lc[-1]:.0f} m against {cs-ds:.0f} m, apart up to {sep:.0f} m; ends {blended_ends}", flush=True)

    # ---- sections
    codes_all = ['NCJ'] + order
    splits_by = {(x['a'], x['b']): x for x in splits}
    sections = []
    for a, b in zip(codes_all, codes_all[1:]):
        start = 100.0 if a == 'NCJ' else at[a]+500; end = at[b]-500
        offs = []
        for s in np.arange(max(start, recon_end+200), end, 100.0):
            if any(x['diverge_s'] <= s <= x['converge_s'] for x in splits): continue
            left = [t['offset'] for t in T(s, PAIR_WIDE+2)[0] if t['service'] == 'main' and -PAIR_WIDE < t['offset'] < -3.0 and t['parallel'] > .97]
            if left: offs.append(max(left))
        spacing = round(float(-np.median(offs)), 2) if offs else pl.SPACING
        sec = dict(a=a, b=b, start=round(start, 3), end=round(end, 3), tracks=2, parallel_offset=-spacing, down_offset=-spacing, up_offset=0,
            line=LINE_ID, measured_spacing_m=spacing if offs else None)
        if (a, b) in splits_by:
            x = splits_by[(a, b)]
            sec.update(split=dict(lane='D', slot=x['slot'], diverge_s=x['diverge_s'], converge_s=x['converge_s']),
                note='Two single lines: U (towards Nagercoil) on this axis, D (towards Dindigul) on its own mapped alignment (splits).')
        if a == 'NCJ': sec['note'] = 'From the junction at Nagercoil Jn; the bypass cabin NBPB (nagercoil_bypass.json) splits this section.'
        sections.append(sec)

    spans, bridges = pl.spans_on(RA, nodes, line)
    main_curves = pl.curves(axis, chain, 110)
    main_grades = pl.gradients(rail, chain)
    lcs = []
    for n in C.d['nodes']:
        if n['tags'].get('railway') != 'level_crossing': continue
        q = Point(n['point'])
        if line.distance(q) < 15 and 0 < line.project(q) < chain[-1]: lcs.append(dict(s=round(line.project(q), 1), osm_id=n['id'], on='main'))
        for x in splits:
            bl2 = LineString(np.asarray(x['alignment'])[:, [0, 2]])
            if bl2.distance(q) < 15: lcs.append(dict(s=round(bl2.project(q), 1), osm_id=n['id'], on=f"split{x['slot']}"))
    lcs.sort(key=lambda r: (r['on'], r['s'])); merged = []
    for x in lcs:
        if merged and merged[-1]['on'] == x['on'] and x['s']-merged[-1]['s'] < 25: merged[-1]['osm_ids'].append(x['osm_id']); continue
        merged.append(dict(s=x['s'], on=x['on'], osm_ids=[x['osm_id']], status='mapped in OSM; open or closed not known'))

    junction = dict(end='start', station='NCJ', throat='L', lane='D', anchor='fan', stem=NCJ_FAN_STEM, cross_from_other=True, other_s=round(other_s, 3), other_lateral=round(other_lat, 2),
        heading=-1, tag='T', single=False, ncj_station_coast_s=ncj_s, from_ncj_station_m=round(ncj_s-other_s, 1), throat_geometry=blend,
        note=('Mapped: the Tirunelveli line leaves Nagercoil Jn\'s north (Thiruvananthapuram-side) throat on the coast\'s Down side, sharing it for '
              '745 m before it turns away north-east (docs/extension-plan.md 4.3), inside the throat the game builds. Game: the junction is at '
              'NCJ\'s L fan on the Down lane (anchor fan, before the crossovers, as Shoranur\'s Palakkad junction), with a crossover from the Up '
              'lane just outside its fan onto the Down lane before the joint (`cross_from_other`; the map joins both of line A\'s tracks to '
              'the station, so every road reaches it; the fan stands one crossover further in, the joint where it was); the lead runs to this axis\' start on the mapped track %.0f m out along the coast, %.0f m to the side.' % (ncj_s-other_s, -other_lat)))
    terminus = dict(kind='portal', station=order[-1], end='R', beyond_m=BEYOND, portal_s=round(float(chain[-1]), 3), depot=False,
        toward='Tiruchchirappalli and Chennai (the double line on from Tamaraipadi)',
        reason='Line A runs on past Dindigul Jn to Tamaraipadi, the first station on the Tiruchchirappalli line, and ends in a portal beyond it.')
    top = int(np.argmax(rail))
    result = dict(id=LINE_ID, name='Nagercoil Jn–Tirunelveli–Madurai–Dindigul Jn', slot=SLOT, switch=SWITCH, requires=[''], companions=[BYPASS_ID]+[x[0] for x in STUB_LINES],
        length_m=round(float(chain[-1]), 3), mapped_length_m=round(float(RR.length), 3), source=C.d['source'], source_snapshot='2026-10-01',
        line_speed_kmh=110, line_speed_note='110 km/h (research decision 8): 130 km/h signalling sanctioned April 2026, not commissioned.',
        lanes=dict(D='towards Dindigul, increasing chainage; on the two splits the Dindigul-bound line\'s own alignment', U='towards Nagercoil',
            note='Game lanes, left-hand running; D/U = direction of chainage.'),
        junctions=[junction], terminus=terminus, depots=[dict(station=c) for c in DEPOTS if c in order],
        splits=splits, stations=stations, sections=sections, spans=spans, bridges=bridges,
        curves=main_curves, gradients=main_grades, level_crossings=merged,
        operations=dict(stations=operations), signs=signs,
        profile=dict(method='SRTM GL1 25th percentile over 400 m, 225 m Gaussian, +1.2 m, grade-limited (palakkad_line.rail_profile); pinned to the coast at the junction',
            grade_cap=GRADE_CAP, steepest=round(float(np.abs(grade).max()), 5), highest_m=round(float(rail[top]), 1), highest_s=round(float(chain[top]), 1),
            terrain_coverage=round(covered, 3)),
        reconstruction=dict(axis=('The mapped track (OSM, the shortest running-track path Nagercoil Jn - Tirunelveli - Vanchi Maniyachchi - Virudhunagar - '
            'Madurai - Dindigul - Tamaraipadi), laterally shifted (up to %.1f m) onto the right-hand running line (U) where the line is double and station '
            'by station onto the mapped U running line (the running pair looked for up to 25 m apart: the doublings laid the second line on its own formation); '
            '40 m plan smoothing beyond the first 300 m; it starts on the mapped track %.0f m from its own start. '
            'Second lines tagged railway=construction (opened 2021-25) are taken as running track. Not surveyed.') % (float(np.abs(shift+bumps).max()), recon_end)),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(axis, rail)],
        chainage=[round(float(s), 3) for s in chain], attribution='Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.')
    problems = check(result)
    for p in problems: print('CHECK:', p, flush=True)
    assert not [p for p in problems if p.startswith('ERROR')], 'self-check failed'
    # Stubs first: line A lists the ones built as its companions.
    built, skipped = stubs(result, C, RA)
    result['companions'] = [BYPASS_ID] + built
    if skipped: result['stubs_not_built'] = skipped
    kr.write_json(LINE, result)
    print(f"wrote {LINE.relative_to(ROOT)}: {chain[-1]/1000:.3f} km, {len(stations)} stations, {len(splits)} splits, {len(bridges)} bridges, "
          f"{len(main_curves)} curves, {len(merged)} level crossings", flush=True)
    bypass(result, lo, route, ops, C)
    return result


def bypass(line_a, lo, route, ops, C):
    """The Nagercoil bypass: the mapped single chord from the coast line to line A,
    between a cabin on the coast (Nagercoil Town - Nagercoil Jn) and a cabin on line A
    before its first station."""
    import palakkad_line as pl
    from shapely.geometry import LineString, Point
    # The chord as the survey finds it: Nagercoil Town to Tovalai clear of Nagercoil Jn,
    # the part of that path not on the way through Nagercoil Jn (with one node each side).
    ncj = C.stations['NCJ']['point']
    clear = C.path(C.stations['NJT']['point'], C.stations['THX']['point'], avoid=(ncj, 400.0))
    via = set(C.path(C.stations['NJT']['point'], ncj) + C.path(ncj, C.stations['THX']['point']))
    off = [n for n in clear if n not in via]
    assert off, 'no bypass mapped'
    seg = clear[clear.index(off[0])-1:clear.index(off[-1])+2]
    found = sorted({C.segments[min(x, y), max(x, y)]['id'] for x, y in zip(seg, seg[1:])})
    assert set(BYPASS_WAYS) <= set(found), ('the bypass is not the mapped ways', found)
    pts = [C.points[n] for n in seg]
    if lo.line.distance(Point(pts[0])) > lo.line.distance(Point(pts[-1])): pts = pts[::-1]
    chord = np.asarray(pts, dtype=float)
    mapped_m = float(pl.chain_of(chord)[-1])
    axis = np.asarray(line_a['alignment'])[:, [0, 2]]; chain = np.asarray(line_a['chainage'])
    rail_a = np.asarray(line_a['alignment'])[:, 1]
    cs, cl, _ = pl.on_axis(lo.xz, lo.chain, chord[0])
    js, jl, _ = pl.on_axis(axis, chain, chord[-1])
    spacing = -float(line_a['sections'][0]['down_offset'])
    near = lambda code: next(s for s in route['stations'] if s['code'] == code)
    sec_c = next(x for x in ops['sections'] if x['b'] == 'NCJ')
    roads_c = [dict(offset=float(sec_c.get('down_offset', 0.0)), lane='D', service='main'),
               dict(offset=float(sec_c.get('up_offset', sec_c['parallel_offset'])), lane='U', service='main')]
    ext_c = pl.throat_extent(roads_c, False, ['L', 'R'])
    # Coast cabin: its R throat's junction point at the mapped turnout.
    s_a = cs - NCJ_LEAD - NCJ_STEM - ext_c['R']
    njt = near('NJT'); njt_op = next(o for o in ops['stations'] if o['code'] == 'NJT')
    njt_out = float(njt['s']) + pl.throat_extent(njt_op['roads'], njt_op['through'], ['L', 'R'])['R']
    room_a = (s_a - ext_c['L']) - njt_out
    assert room_a > 100, ('coast cabin too near Nagercoil Town', room_a)
    # Line A cabin: its L throat's junction point at the mapped join, or further out where the
    # line's own junction turnouts (100 m) and room for the lead need it.
    roads_b = [dict(offset=-spacing, lane='D', service='main'), dict(offset=0.0, lane='U', service='main')]
    ext_b = pl.throat_extent(roads_b, False, ['L', 'R'])
    j_b = max(js, 300.0)
    s_b = j_b + NCJ_LEAD + NCJ_STEM + ext_b['L']
    thx = line_a['stations'][0]; thx_op = line_a['operations']['stations'][0]
    thx_out = float(thx['s']) - pl.throat_extent(thx_op['roads'], thx_op['through'], ['L', 'R'])['L']
    assert s_b + ext_b['R'] + 100 < thx_out, ('line A cabin too near', thx['code'])
    # The chord's alignment: the mapped chord, then beside line A's Down line to the junction point.
    aline = LineString(axis); acum = pl.chain_of(axis)
    tail = []
    for s in np.arange(js+5.0, j_b+.01, 5.0):
        t = (s-js)/max(j_b-js, 1e-6); lat = jl*(1-t) + (-spacing)*t
        d = float(np.interp(s, chain, acum))
        p = np.array(aline.interpolate(d).coords[0]); q = np.array(aline.interpolate(d+3).coords[0])
        tt = (q-p)/np.linalg.norm(q-p); tail.append(p + np.array([-tt[1], tt[0]])*lat)
    shape = np.vstack([chord] + ([np.asarray(tail)] if tail else []))
    pts5 = pl.resample(shape); lc = pl.chain_of(pts5)
    y0 = float(lo.height(cs)); y1 = float(np.interp(j_b, chain, rail_a))
    ys = y0 + (y1-y0)*lc/lc[-1]
    _, end_lat, _ = pl.on_axis(axis, chain, pts5[-1])
    result = dict(id=BYPASS_ID, name='Nagercoil bypass', slot=BYPASS_SLOT, switch=SWITCH, requires=['', LINE_ID],
        length_m=round(float(lc[-1]), 3), mapped_length_m=round(mapped_m, 1), osm_ways=found, source=line_a['source'],
        stations=[], sections=[dict(a='NBPA', b='NBPB', start=0.0, end=round(float(lc[-1]), 3), tracks=1, parallel_offset=0, line=BYPASS_ID,
            note='Single, as mapped (OSM 642058775 / 642058776, passenger_lines=1, electrified).')],
        operations=dict(stations=[]), spans=[], bridges=[], signs={},
        cabins=[dict(code='NBPA', name='Nagercoil Bypass Cabin (Thiruvananthapuram line)', line='', s=round(s_a, 3), yard_half=CABIN_ROADS,
                     note='On the coast between Nagercoil Town and Nagercoil Jn; its R throat\'s junction point is the mapped turnout (%.0f m from NCJ\'s station point); %.0f m clear of Nagercoil Town\'s throat.' % (float(near('NCJ')['s'])-cs, room_a)),
                dict(code='NBPB', name='Nagercoil Bypass Cabin (Tirunelveli line)', line=LINE_ID, s=round(s_b, 3), yard_half=CABIN_ROADS,
                     note='On line A before Tovalai. The mapped chord meets line A %.0f m along it; the game\'s junction point is at %.0f m (the line\'s own turnouts and a lead need the room), so the chord runs on beside line A\'s Down line for %.0f m (reconstructed).' % (js, j_b, j_b-js))],
        junctions=[dict(end='start', station='NBPA', throat='R', lane='D', stem=NCJ_STEM, other_s=round(cs, 3), other_lateral=round(cl, 2), heading=1, tag='B', single=True),
                   dict(end='end', station='NBPB', throat='L', lane='D', stem=NCJ_STEM, other_s=round(j_b, 3), other_lateral=round(end_lat, 2), heading=1, tag='B', single=True)],
        terminus={},
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(pts5, ys)],
        chainage=[round(float(x), 3) for x in lc], attribution=line_a['attribution'])
    kr.write_json(BYPASS, result)
    print(f"wrote {BYPASS.relative_to(ROOT)}: {lc[-1]:.0f} m (mapped {mapped_m:.0f}); coast cabin at {s_a:.0f} (turnout {cs:.0f}, {room_a:.0f} m clear of NJT), "
          f"line A cabin at {s_b:.0f} (mapped join {js:.0f}, game {j_b:.0f})", flush=True)


# ---------------------------------------------------------------- station ends laid as mapped

# Station ends whose branch leaves inside the throat the game's fan and ladder would build:
# laid from the mapped track instead (`throat`, docs/rest-of-map.md "A station end as
# mapped"; Ernakulam Jn's north end). code -> (end, the stub's tag and its first station, IN,
# OUT): the throat runs from IN m from the station point (where the roads begin) out to OUT m.
MAPPED_ENDS = {}
THROAT_KMH = 40.0
THROAT_PIECE = 120.0
LEAD_BEYOND = 80.0


def platform_centre(C, axis, chain, code, s_node):
    """The middle of a station's mapped platforms along the axis (the game centres its roads
    and platforms on the station point), or None where none is mapped."""
    import palakkad_line as pl
    spans = []
    for w in C.platforms:
        mid = np.mean(w['points'], axis=0)
        s_mid, lat, _ = pl.on_axis(axis, chain, mid)
        if abs(s_mid-s_node) > 700 or abs(lat) > 80: continue
        along = [pl.on_axis(axis, chain, p)[0] for p in w['points']]
        spans.append((min(along), max(along)))
    if not spans: return None
    lo = min(a for a, b in spans); hi = max(b for a, b in spans)
    return (lo+hi)/2 if hi-lo < 1300 else None


def _turn_ok(P, u, v, x):
    a = np.subtract(P[v], P[u]); b = np.subtract(P[x], P[v])
    den = np.linalg.norm(a)*np.linalg.norm(b)
    return den == 0 or float(np.dot(a, b))/den >= .5


def _track_path(C, start_prev, start, goals, allowed):
    """Shortest path over the mapped track from `start` (arrived from `start_prev`) to any of
    `goals`, never turning back through a turnout (no change of more than 60 degrees),
    staying on `allowed` nodes. [] when none."""
    P = C.points
    queue = [(0.0, start_prev, start)]; dist = {(start_prev, start): 0.0}; prev = {}
    end = None
    while queue:
        d, u, v = heapq.heappop(queue)
        if v in goals: end = (u, v); break
        if d > dist[(u, v)]: continue
        for x, _ in C.graph[v]:
            if x == u or x not in allowed: continue
            if u is not None and not _turn_ok(P, u, v, x): continue
            nd = d + math.dist(P[v], P[x])
            if nd < dist.get((v, x), math.inf):
                dist[(v, x)] = nd; prev[(v, x)] = (u, v); heapq.heappush(queue, (nd, v, x))
    if end is None: return []
    out = [end[1]]; state = end
    while state in prev: state = prev[state]; out.append(state[1])
    return out[::-1]


def mapped_throat(C, axis, chain, code, at_s, roads, end, tag, branch_nodes, s_in, s_out, spacing):
    """A station end laid from the mapped track, in the `throat` form Kerala._mapped_throat
    reads (node s line-local; the builder adds the line's base): from each road's mapped
    track IN m from the station point, the shortest ways over the mapped track to the two
    running lines OUT m out and to the branch, their union cut into pieces at turnouts and
    every THROAT_PIECE m. Returns (throat, the branch's joint, the branch's start point) or
    raises AssertionError with the reason."""
    import palakkad_line as pl
    from shapely.geometry import LineString, Point
    P = C.points
    sign = -1.0 if end == 'L' else 1.0
    frame = {}
    def fr(n):
        if n not in frame: frame[n] = pl.on_axis(axis, chain, P[n])[:2]
        return frame[n]
    lo, hi = sorted((at_s + sign*(s_in-250), at_s + sign*(s_out+80)))
    near = [n for n in P if abs(P[n][0]-pl_point(axis, chain, at_s)[0]) < s_out+800 and abs(P[n][1]-pl_point(axis, chain, at_s)[1]) < s_out+800]
    allowed = {n for n in near if lo <= fr(n)[0] <= hi and abs(fr(n)[1]) < 110}
    # The outer ends: the running tracks nearest the line's two lanes OUT m out.
    s_o = at_s + sign*s_out
    def nearest(target_lat, s_at, pool):
        best = min(pool, key=lambda n: abs(fr(n)[0]-s_at)*.2 + abs(fr(n)[1]-target_lat))
        assert abs(fr(best)[1]-target_lat) < 6 and abs(fr(best)[0]-s_at) < 60, (code, 'no running track at', target_lat, fr(best))
        return best
    mains = [n for n in allowed if any(not C.segments[min(n, m), max(n, m)]['tags'].get('service') for m, _ in C.graph[n] if (min(n, m), max(n, m)) in C.segments)]
    out_d = nearest(-spacing, s_o, mains); out_u = nearest(0.0, s_o, mains)
    # The branch: its mapped path from the station; the first node OUT m out or beyond.
    b_out = next(n for n in branch_nodes if abs(fr(n)[0]-at_s) >= s_out-100 and abs(fr(n)[1]) > 25)
    # Each road's start: on its mapped way, the node nearest IN m out.
    starts = {}
    target = at_s + sign*s_in
    for r in roads:
        way = next((w for w in C.d['ways'] if w['id'] == r.get('osm_way')), None)
        if way is None: continue
        cand = [n for n in way['nodes'] if n in P]
        if not cand: continue
        # From the road's way, outwards along its own track (the straightest way on, never
        # through a turnout) to IN m out, or to the turnout where the road ends before it.
        cur = min(cand, key=lambda n: abs(fr(n)[0]-target))
        prev_ = next((m for m, _ in C.graph[cur] if (fr(m)[0]-fr(cur)[0])*sign < 0), None)
        while (target-fr(cur)[0])*sign > 10 and len(C.graph[cur]) <= 2:
            on = [m for m, _ in C.graph[cur] if m != prev_ and (fr(m)[0]-fr(cur)[0])*sign > 0]
            if not on: break
            prev_, cur = cur, on[0]
        while (fr(cur)[0]-target)*sign > 10:
            # Beyond IN m: back inwards to it along the track.
            back = [m for m, _ in C.graph[cur] if (fr(m)[0]-fr(cur)[0])*sign < 0]
            if not back or len(C.graph[cur]) > 2: break
            cur = back[0]
        if cur not in allowed: continue
        inward = [m for m, _ in C.graph[cur] if (fr(m)[0]-fr(cur)[0])*sign < 0]
        starts[int(r['road'])] = (inward[0] if inward else None, cur)
    union = set(); main_union = set(); joints = []; tails = {}; missing = []
    # From a road's start only outwards: the throat never runs back alongside the roads.
    outward_of = lambda n0: {m for m in allowed if (fr(m)[0]-fr(n0)[0])*sign >= -2.0}
    for road, (pv, n0) in starts.items():
        for goal, lane_ in ((out_d, 'D'), (out_u, 'U')):
            path = _track_path(C, pv, n0, {goal}, outward_of(n0))
            if not path: missing.append((road, lane_)); continue
            for a, b in zip(path, path[1:]): union.add((min(a, b), max(a, b))); main_union |= {a, b}
    assert union, (code, 'no way from the roads to the line', len(starts), [fr(n)[:2] for _, n in list(starts.values())[:3]], fr(out_d), fr(out_u), at_s)
    # Every running line must be reached, and every road reach one of them (the others
    # begin where their lane's nearest road does).
    assert out_d in main_union and out_u in main_union, (code, 'a running line is reached from no road', missing)
    starts = {r_: v for r_, v in starts.items() if v[1] in main_union}
    def plain_reach(a, b, pool):
        seen = {a}; todo = [a]
        while todo:
            x = todo.pop()
            for y, _ in C.graph[x]:
                if y in pool and y not in seen: seen.add(y); todo.append(y)
        return b in seen
    print(f'  {code} throat: no way for (road, lane) {missing}; reachable ignoring turns: '
          f'{[(r_, l_, plain_reach(starts[r_][1], out_d if l_ == "D" else out_u, allowed)) for r_, l_ in missing if r_ in starts]}', flush=True)
    for road, (pv, n0) in starts.items():
        path = _track_path(C, pv, n0, {b_out}, outward_of(n0) | set(branch_nodes))
        if not path: continue
        k = next((i for i, n in enumerate(path) if n not in main_union), None)
        if k: joints.append(path[k-1]); tails[path[k-1]] = path[k-1:]
    assert joints, (code, 'the branch is not reached from the roads')
    joint = max(set(joints), key=joints.count)
    # The branch's start: LEAD_BEYOND m along it beyond the joint.
    # The branch as the way from the roads reaches it: from the joint out to OUT m.
    branch_nodes = tails[joint]; i_j = 0
    acc = 0.0; start_pt = branch_nodes[-1]
    for a, b in zip(branch_nodes[i_j:], branch_nodes[i_j+1:]):
        acc += math.dist(P[a], P[b])
        if acc >= LEAD_BEYOND: start_pt = b; break
    # Pieces: the union cut at its key nodes (turnouts, ends) and every THROAT_PIECE m.
    adj = defaultdict(set)
    for a, b in union: adj[a].add(b); adj[b].add(a)
    key = {n for n in adj if len(adj[n]) != 2} | {out_d, out_u, joint} | {n0 for _, n0 in starts.values()}
    bad = [n for n in adj if len(adj[n]) > 3]
    assert not bad, (code, 'a node with more than three tracks (a diamond crossing?)', bad[:3])
    names = {out_d: f'{code}_O{end}D', out_u: f'{code}_O{end}U', joint: f'{code}_{tag}J'}
    for road, (_, n0) in sorted(starts.items()): names.setdefault(n0, f'{code}_R{end}{road}')
    chains = []; seen = set()
    for k0 in key:
        for nb in adj[k0]:
            if (k0, nb) in seen: continue
            chain_ = [k0, nb]
            while chain_[-1] not in key:
                nxt = [m for m in adj[chain_[-1]] if m != chain_[-2]]
                chain_.append(nxt[0])
            seen.add((chain_[-1], chain_[-2])); seen.add((k0, nb))
            chains.append(chain_)
    nodes = {}; edges = []; count = [0, 0]
    def name(n):
        if n not in names: names[n] = f'{code}_K{end}{count[0]}'; count[0] += 1
        return names[n]
    def slope_at(n, a, b):
        sa, la = fr(a); sb, lb = fr(b)
        return (lb-la)/(sb-sa) if abs(sb-sa) > 1e-3 else 0.0
    for chain_ in chains:
        cut = [chain_[0]]; acc = 0.0
        for a, b in zip(chain_, chain_[1:]):
            acc += math.dist(P[a], P[b])
            if b == chain_[-1] or acc >= THROAT_PIECE: cut.append(b); acc = 0.0
        for a, b in zip(cut, cut[1:]):
            piece = chain_[chain_.index(a):chain_.index(b)+1]
            edges.append(dict(id=f'{code}_T{end}{count[1]}', a=name(a), b=name(b), kmh=THROAT_KMH, osm=piece)); count[1] += 1
        for i, n in enumerate(cut):
            if n in nodes: continue
            j = chain_.index(n)
            pa = chain_[max(0, j-1)]; pb = chain_[min(len(chain_)-1, j+1)]
            if pa == pb: pa, pb = chain_[0], chain_[-1]
            s_, l_ = fr(n)
            nodes[n] = [round(s_, 3), round(l_, 2), round(slope_at(n, pa, pb), 5)]
    # Switches: at each turnout the trunk is the track the other two leave from, the normal
    # road the straighter of the two.
    def direction(n, other):
        v = np.subtract(P[other], P[n]); return v/max(np.linalg.norm(v), 1e-9)
    by_node = defaultdict(list)
    for e in edges:
        piece = e['osm']
        by_node[piece[0]].append((e['id'], piece[1], piece[-1])); by_node[piece[-1]].append((e['id'], piece[-2], piece[0]))
    # Roads to nodes: each road begins at its own track's start where that node has room (a
    # node holds three tracks at most: a road and a turnout, two roads and the track out);
    # otherwise at the free node nearest its lateral (it reaches its own lateral over 195 m).
    deg = {n: len(by_node[n]) for n in nodes}
    roads_map = {}; road_at = defaultdict(list)
    fixed = {out_d, out_u, joint}
    order_ = sorted(roads, key=lambda r: (int(r['road']) not in starts, int(r['road'])))
    for r in order_:
        n = int(r['road'])
        own = starts.get(n, (None, None))[1]
        if own in nodes and own not in fixed and deg[own] < 3: at_n = own
        else:
            free = [m for m in nodes if m not in fixed and deg[m] < 3]
            assert free, (code, 'no node left for road', n)
            at_n = min(free, key=lambda m: abs(nodes[m][1]-float(r['offset'])) + .2*abs(nodes[m][0]-(at_s+sign*s_in)))
        deg[at_n] += 1; roads_map[str(n)] = names[at_n]; road_at[at_n].append(n)
    # Switches: wherever three tracks meet (turnouts, and roads joining the throat) the trunk
    # is the one the other two leave from, the normal road the straighter of the two.
    switches = {}
    for n in nodes:
        if n == joint or deg[n] != 3: continue
        dirs = [(eid, direction(n, nb)) for eid, nb, far in by_node[n]]
        t_in = pl.on_axis(axis, chain, P[n])[2]
        dirs += [(f'{code}_P{rn}', -sign*np.asarray(t_in)) for rn in road_at[n]]
        score = [max(float(np.dot(d, d2)) for e2, d2 in dirs if e2 != e1) for e1, d in dirs]
        t = int(np.argmin(score)); trunk = dirs[t]
        rest = [x for i, x in enumerate(dirs) if i != t]
        rest.sort(key=lambda x: float(np.dot(x[1], trunk[1])))
        switches[names[n]] = [trunk[0], rest[0][0], rest[1][0]]
    # The joint: the branch's lead (made by the junction) is its reverse road.
    jn = names[joint]
    legs = [(eid, far) for eid, nb, far in by_node[joint]]
    assert len(legs) == 2, (code, 'the joint has', len(legs), 'throat tracks')
    inward = [x for x in legs if (fr(x[1])[0]-fr(joint)[0])*sign < 0]
    assert len(inward) == 1, (code, 'the joint does not lie between the station and the line')
    trunk = inward[0][0]; normal = next(e for e, _ in legs if e != trunk)
    switches[jn] = [trunk, normal, f'{code}_{tag}LEAD']
    for e in edges: e.pop('osm')
    node_out = {names[n]: v for n, v in nodes.items()}
    outer = dict(D=names[out_d], U=names[out_u])
    added = []
    if missing:
        # Some roads reach only one running line over the mapped track (the crossovers that
        # join them are not mapped in the window, or not at all): the game's standard pair of
        # crossovers beyond the mapped end (Kerala._crossovers' arrangement), so that every
        # road reaches both lines, as at every station the game builds.
        L_ = max(100.0, max(spacing*13.0, math.sqrt(6.0*spacing*250.0)))
        s0 = min(node_out[outer['D']][0], node_out[outer['U']][0]) if end == 'L' else max(node_out[outer['D']][0], node_out[outer['U']][0])
        at_ = lambda k: round(s0 + sign*k, 3)
        x = {f'{code}_X{end}D0': [at_(25.0), -spacing, 0.0], f'{code}_X{end}D1': [at_(45.0+2*L_), -spacing, 0.0],
             f'{code}_X{end}U0': [at_(25.0+L_), 0.0, 0.0], f'{code}_X{end}U1': [at_(45.0+L_), 0.0, 0.0],
             f'{code}_X{end}DN': [at_(80.0+2*L_), -spacing, 0.0], f'{code}_X{end}UN': [at_(80.0+2*L_), 0.0, 0.0]}
        node_out.update(x)
        e = lambda i, a, b, kmh=THROAT_KMH: edges.append(dict(id=f'{code}_XT{end}{i}', a=a, b=b, kmh=kmh))
        D0, D1, U0, U1, DN, UN = (f'{code}_X{end}{k}' for k in ('D0', 'D1', 'U0', 'U1', 'DN', 'UN'))
        e(0, outer['D'], D0); e(1, D0, D1); e(2, D1, DN); e(3, outer['U'], U0); e(4, U0, U1); e(5, U1, UN)
        edges.append(dict(id=f'{code}_XOVER_{end}0', a=U0, b=D0, kmh=30.0)); edges.append(dict(id=f'{code}_XOVER_{end}1', a=D1, b=U1, kmh=30.0))
        # Trunk: the track on the side away from the diagonal's other end.
        switches[D0] = [f'{code}_XT{end}0', f'{code}_XT{end}1', f'{code}_XOVER_{end}0']
        switches[U0] = [f'{code}_XT{end}4', f'{code}_XT{end}3', f'{code}_XOVER_{end}0']
        switches[D1] = [f'{code}_XT{end}2', f'{code}_XT{end}1', f'{code}_XOVER_{end}1']
        switches[U1] = [f'{code}_XT{end}3' if False else f'{code}_XT{end}4', f'{code}_XT{end}5', f'{code}_XOVER_{end}1']
        outer = dict(D=DN, U=UN); added = sorted(x)
    throat = dict(end=end, nodes=node_out, edges=edges, switches=switches, roads=roads_map,
        outer=outer, fan_leads=[f'{code}_{tag}LEAD'], crossovers_added=added,
        source=f'OSM 2026-10-01: the mapped tracks of {code}\'s {end} end from each road {s_in:.0f} m out to the line {s_out:.0f} m out (tools/maps/dindigul_line.py mapped_throat)')
    return throat, joint, start_pt, branch_nodes


def pl_point(axis, chain, s):
    from shapely.geometry import LineString
    import palakkad_line as pl
    d = float(np.interp(s, chain, pl.chain_of(axis)))
    return np.array(LineString(axis).interpolate(d).coords[0])


# ---------------------------------------------------------------- whole stations laid as mapped

# Stations laid whole from the mapped track (`plan`, as Kayamkulam: docs/kayamkulam-junction.md,
# Kerala._plan_station): code -> (L_OUT, R_OUT, [(stub tag, end, first station)]): the plan
# runs from L_OUT m before the station point to R_OUT m beyond it.
# (each plan reaches at least 250 m beyond where a branch leaves its running lines)
STATION_PLANS = {'MDU': (1000.0, 1000.0, [('R', 'L', 'MES')]), 'TEN': (1000.0, 1400.0, [('S', 'L', 'TYT')]),
                 'DG': (1000.0, 1400.0, [('K', 'R', 'KUTR'), ('B', 'R', 'API')])}
PLAN_KNOT = 30.0
PLAN_CLEARANCE = 70.0
BEFORE_POINTS = 20.0
APART = 4.9     # (centre lines nearer than 4.7 m are measured for fouling, sim/track_fouling.gd WIDE)
ADDED_XO = 80.0
ADDED_XO_GAP = 30.0
PLATFORM_REACH = 9.0
ROAD_HALF = 300.0
BRANCH_CLEAR = 20.0
DIAMOND_SPLIT = 40.0
ON_LINE = 6.0
GAP_JOIN = 35.0
MERGE_TRIM = 120.0


PAST_MEETING = 15.0


def station_plan(C, axis, chain, code, at_s, roads, l_out, r_out, branches, spacing, running=None, paths=None, exits=None, limits=None, ends=None, add_pairs=False, links=(), as_apart=False, bays=()):
    """A station laid whole from the mapped track, in the `plan` form Kerala._plan_station
    reads (s line-local; the builder adds the line's base): each road the mapped track it
    stands on between the turnouts either side of the platforms; from each road's ends the
    shortest ways over the mapped track (never doubling back through a turnout) out to the two
    running lines at each end and to each branch; the union split into tracks (the straightest
    way on through each turnout) and crossovers (short diagonals between two tracks).
    `paths`: {tag: node path} where a branch's own path is not the shortest one;
    `exits`: {tag: node} where it ends at a node of that path given (a track that stays beside
    the running lines), not where it is clear of them; `limits`: {OSM way: (from, to)} metres
    from the station point a road runs at least, where its mapped platform reaches past its turnouts;
    `ends`: {LD, LU, RD, RU: node}, the running lines at the plan's ends where three run side by side
    (then crossovers are added to the mapped ones only with `add_pairs`);
    `links`: crossovers the map lacks but trains are known to need, [(id, end a, metres from the
    station point, end b, metres)], each on the tracks that run to those ends of the plan (`RU`, `BRN`);
    `as_apart`: where a road's platform reaches nearer its turnout than PLAN_CLEARANCE, that turnout
    is clear from where the two tracks are APART from each other, not from the flat distance;
    `bays`: OSM ways of roads that end at buffers at one end. `add_pairs` may name one end ('R').
    Returns (plan, {tag: (branch end node, the branch's path beyond it)}, the roads kept)."""
    paths = paths or {}; exits = exits or {}; limits = limits or {}
    import palakkad_line as pl
    P = C.points
    frame = {}
    def fr(n):
        if n not in frame: frame[n] = pl.on_axis(axis, chain, P[n])[:2]
        return frame[n]
    centre = pl_point(axis, chain, at_s)
    near = [n for n in P if abs(P[n][0]-centre[0]) < 3000 and abs(P[n][1]-centre[1]) < 3000]
    lo, hi = at_s-l_out-80, at_s+r_out+80
    allowed = {n for n in near if lo <= fr(n)[0] <= hi and abs(fr(n)[1]) < 120}
    mains = [n for n in allowed if any(not C.segments[min(n, m), max(n, m)]['tags'].get('service') for m, _ in C.graph[n] if (min(n, m), max(n, m)) in C.segments)]
    def nearest(target_lat, s_at):
        best = min(mains, key=lambda n: abs(fr(n)[0]-s_at)*.2 + abs(fr(n)[1]-target_lat))
        assert abs(fr(best)[1]-target_lat) < 6 and abs(fr(best)[0]-s_at) < 60, (code, 'no running track at', s_at-at_s, target_lat, fr(best))
        return best
    def pair(s_at):
        for window in (45, 120):
            try: return pair_in(s_at, window)
            except AssertionError:
                if window == 120: raise
    def pair_in(s_at, window):
        # The two running tracks there: one node of each way near s_at, the pair nearest one
        # track spacing apart (up to PAIR_WIDE), the left one the Down line.
        by_way = {}
        for n in mains:
            if abs(fr(n)[0]-s_at) > window or abs(fr(n)[1]) > 30: continue
            for m, _ in C.graph[n]:
                w_ = C.segments.get((min(n, m), max(n, m)))
                if w_ is None or w_['tags'].get('service'): continue
                if w_['id'] not in by_way or abs(fr(n)[0]-s_at) < abs(fr(by_way[w_['id']])[0]-s_at): by_way[w_['id']] = n
        cand = sorted(set(by_way.values()), key=lambda n: fr(n)[1])
        pairs_ = [(abs(fr(b_)[1]-fr(a_)[1]-spacing), a_, b_) for i, a_ in enumerate(cand) for b_ in cand[i+1:] if 2.5 < fr(b_)[1]-fr(a_)[1] < PAIR_WIDE and abs(fr(b_)[0]-fr(a_)[0]) < 80]
        assert pairs_, (code, 'no two running tracks', s_at-at_s, [fr(n) for n in cand])
        _, d_, u_ = min(pairs_)
        return d_, u_
    # The plan reaches beyond where each branch leaves the running lines.
    for tag, end, first in branches:
        if tag in exits: continue
        path = paths.get(tag) or C.path(C.stations[code]['point'], C.stations[first]['point'])
        near_path = [n for n in path if n in P and abs(fr(n)[0]-at_s) < 4000]
        last_on = max((k for k, n in enumerate(near_path) if -spacing-ON_LINE <= fr(n)[1] <= ON_LINE and abs(fr(n)[0]-at_s) >= 300), default=0)
        leave = abs(fr(near_path[last_on])[0]-at_s)
        if end == 'L': l_out = max(l_out, leave+250.0)
        else: r_out = max(r_out, leave+250.0)
    lo, hi = at_s-l_out-80, at_s+r_out+80
    allowed |= {n for n in near if lo <= fr(n)[0] <= hi and abs(fr(n)[1]) < 120}
    mains = [n for n in allowed if any(not C.segments[min(n, m), max(n, m)]['tags'].get('service') for m, _ in C.graph[n] if (min(n, m), max(n, m)) in C.segments)]
    # Where the map has one running track at a plan end (the other not mapped there: a
    # doubling drawn in part), the other is reconstructed: a straight track at its lateral
    # from the plan's end to the first mapped track inward at that lateral, joining it.
    rebuilt = []
    def lay(s_, lat_):
        b0 = np.array(pl_point(axis, chain, s_)); t_ = np.subtract(pl_point(axis, chain, s_+1.0), pl_point(axis, chain, s_-1.0)); t_ = t_/np.linalg.norm(t_)
        for nrm in (np.array([-t_[1], t_[0]]), np.array([t_[1], -t_[0]])):
            q = b0+nrm*lat_
            if abs(pl.on_axis(axis, chain, q)[1]-lat_) < .5: return q
        return b0
    def single(s_at, end):
        inward = 1 if end == 'L' else -1
        ones = [n for n in mains if abs(fr(n)[0]-s_at) < 150 and abs(fr(n)[1]) < 30]
        assert ones, (code, end, 'no running track at the plan end')
        one = min(ones, key=lambda n: abs(fr(n)[0]-s_at)*.1+min(abs(fr(n)[1]), abs(fr(n)[1]+spacing)))
        mapped_lane = 'U' if abs(fr(one)[1]) <= abs(fr(one)[1]+spacing) else 'D'
        lat_ = -spacing if mapped_lane == 'U' else 0.0
        # (preferably a track of its own: not a way of the mapped running track)
        ways_of = lambda n: {C.segments[min(n, m), max(n, m)]['id'] for m, _ in C.graph[n] if (min(n, m), max(n, m)) in C.segments}
        own = ways_of(one)
        near_ = [n for n in allowed if len(C.graph[n]) >= 2 and abs(fr(n)[1]-lat_) < 4.0 and 100 <= (fr(n)[0]-s_at)*inward <= 900]
        joins = [n for n in near_ if not (ways_of(n) & own)] or [n for n in near_ if abs(fr(n)[1]-lat_) < 2.5]
        assert joins, (code, end, 'one running track mapped and nothing to join the other to')
        j = min(joins, key=lambda n: (fr(n)[0]-s_at)*inward)
        new = -(len(rebuilt)+1)
        P[new] = tuple(lay(s_at, lat_)); C.graph[new] = [(j, math.dist(P[new], P[j]))]; C.graph[j].append((new, math.dist(P[new], P[j])))
        C.segments[min(new, j), max(new, j)] = C.segments[next((min(one, m), max(one, m)) for m, _ in C.graph[one] if (min(one, m), max(one, m)) in C.segments)]
        allowed.add(new); mains.append(new)
        rebuilt.append(dict(end=end, lane='D' if mapped_lane == 'U' else 'U', length_m=round(math.dist(P[new], P[j]), 1)))
        return (new, one) if mapped_lane == 'U' else (one, new)
    def pair_or_single(s_at, end):
        try: return pair(s_at)
        except AssertionError: return single(s_at, end)
    if ends is not None:
        outer = dict(ends); allowed |= set(outer.values())
    elif running is not None:
        # A single line (`running`: its own mapped path): one running track at each end.
        on_line = [n for n in running if n in P]
        outer = {'LM': min(on_line, key=lambda n: abs(fr(n)[0]-(at_s-l_out))), 'RM': min(on_line, key=lambda n: abs(fr(n)[0]-(at_s+r_out)))}
        for v in outer.values(): allowed.add(v)
    else:
        (ld, lu), (rd, ru) = pair_or_single(at_s-l_out, 'L'), pair_or_single(at_s+r_out, 'R')
        outer = {'LD': ld, 'LU': lu, 'RD': rd, 'RU': ru}
    assert len(set(outer.values())) == len(outer), (code, 'two running lines on one mapped track', {k: fr(v) for k, v in outer.items()})
    # Each road's own track: from its way at the station point straight on (through any
    # turnout inside its platform: a mid-platform crossover is left out) to its mapped
    # platform's ends (or ROAD_HALF either side of the station point); from there the
    # shortest ways over the mapped track (never doubling back through a turnout, never over
    # another road's platform) out to the two running lines at each end and to each branch.
    # Mapping gaps: a track that ends (its way stops) within GAP_JOIN of another track it heads
    # onto is joined to it (`gaps_joined`; the ways were drawn short of their turnout).
    gaps = []
    for n in sorted(allowed):
        if len(C.graph[n]) != 1: continue
        p0 = C.graph[n][0][0]
        v = np.subtract(P[n], P[p0]); v = v/max(np.linalg.norm(v), 1e-9)
        best = None
        for m in allowed:
            if m in (n, p0) or len(C.graph[m]) < 2: continue
            d = math.dist(P[n], P[m])
            if d > GAP_JOIN or d < 1e-6: continue
            if float(np.dot(v, np.subtract(P[m], P[n])/d)) < .87: continue
            if best is None or d < best[0]: best = (d, m)
        if best is None: continue
        m = best[1]
        C.graph[n].append((m, best[0])); C.graph[m].append((n, best[0]))
        C.segments[min(n, m), max(n, m)] = C.segments[min(n, p0), max(n, p0)]
        gaps.append([str(n), str(m), round(best[0], 1)])
    # A diamond crossing (a mapped node where a line crosses the running track: Pollachi's, the
    # Podanur line to the north roads): the game lays none, so it becomes two turnouts: the
    # crossing line's near leg joins the running track at the diamond and its far leg leaves it
    # DIAMOND_SPLIT m further on (`diamonds_split`).
    split_diamonds = []
    run_set = set(running) if running is not None else set()
    for d_ in sorted(n for n in allowed if len({m for m, _ in C.graph[n]}) >= 4):
        nb = list({m for m, _ in C.graph[d_]})
        on_run = [m for m in nb if m in run_set]
        if len(on_run) != 2: continue
        others = [m for m in nb if m not in on_run]
        if len(others) != 2: continue
        # the crossing line's leg that heads the same way along the axis as each running neighbour
        for far in on_run:
            sense = 1 if fr(far)[0] > fr(d_)[0] else -1
            leg = next((o for o in others if (fr(o)[0]-fr(d_)[0])*sense > 0), None)
            if leg is None: continue
            v = np.subtract(P[far], P[d_]); L_ = float(np.linalg.norm(v))
            x2 = -(len(gaps)+len(split_diamonds)+100)
            P[x2] = tuple(np.asarray(P[d_]) + v/L_*min(DIAMOND_SPLIT, L_*.5))
            C.graph[d_] = [(m, c) for m, c in C.graph[d_] if m not in (far, leg)] + [(x2, math.dist(P[d_], P[x2]))]
            C.graph[far] = [(m, c) for m, c in C.graph[far] if m != d_] + [(x2, math.dist(P[far], P[x2]))]
            C.graph[leg] = [(m, c) for m, c in C.graph[leg] if m != d_] + [(x2, math.dist(P[leg], P[x2]))]
            C.graph[x2] = [(d_, math.dist(P[d_], P[x2])), (far, math.dist(P[far], P[x2])), (leg, math.dist(P[leg], P[x2]))]
            seg_run = C.segments[min(d_, far), max(d_, far)]; seg_leg = C.segments[min(d_, leg), max(d_, leg)]
            C.segments[min(x2, far), max(x2, far)] = seg_run; C.segments[min(x2, d_), max(x2, d_)] = seg_run; C.segments[min(x2, leg), max(x2, leg)] = seg_leg
            if running is not None:
                i_ = running.index(d_); j_ = running.index(far)
                running.insert(max(i_, j_), x2)
            allowed.add(x2); split_diamonds.append([str(d_), str(leg)])
            break
    plat_frames = []
    for w in C.platforms:
        pts = [pl.on_axis(axis, chain, p_)[:2] for p_ in w['points']]
        if any(abs(x[0]-at_s) < 1200 for x in pts): plat_frames.append(pts)
    branch_out = {}
    for tag, end, first in branches:
        path = paths.get(tag) or C.path(C.stations[code]['point'], C.stations[first]['point'])
        # Where the branch is clear of the station's tracks: the first node of its path,
        # beyond the platforms, BRANCH_CLEAR to the side of the running lines.
        # The branch's own way: the routed path may run on along the running lines first (a
        # branch that leaves beyond the station's end); it is the path after the last node on
        # them (within ON_LINE of the pair), from its first node BRANCH_CLEAR to the side.
        near_path = [n for n in path if n in P and abs(fr(n)[0]-at_s) < 4000]
        last_on = max((k for k, n in enumerate(near_path) if -spacing-ON_LINE <= fr(n)[1] <= ON_LINE and abs(fr(n)[0]-at_s) >= 300), default=0)
        out_ = exits[tag] if tag in exits else next(n for n in near_path[last_on:] if abs(fr(n)[1]) >= BRANCH_CLEAR and (fr(n)[0]-at_s)*(-1 if end == 'L' else 1) > 0)
        if ends is not None and len(tag) == 1 and len(C.graph[out_]) >= 3:
            # (a single branch whose two legs meet just there: the plan ends PAST_MEETING m on, the points within it)
            i_ = path.index(out_); nxt = path[i_+1]; d_ = math.dist(P[out_], P[nxt])
            if d_ > PAST_MEETING+5:
                new = min(C.graph)-1 if min(C.graph) < -200000 else -200001
                P[new] = tuple(np.add(P[out_], np.subtract(P[nxt], P[out_])*PAST_MEETING/d_)); seg = C.segments.pop((min(out_, nxt), max(out_, nxt)))
                for n, m in ((out_, nxt), (nxt, out_)):
                    C.graph[n] = [(new, c_*(PAST_MEETING if n == out_ else d_-PAST_MEETING)/d_) if x == m else (x, c_) for x, c_ in C.graph[n]]
                    C.segments[min(n, new), max(n, new)] = seg
                C.graph[new] = [(out_, math.dist(P[new], P[out_])), (nxt, math.dist(P[new], P[nxt]))]
                path = path[:i_+1]+[new]+path[i_+1:]; allowed.add(out_); out_ = new
            else: allowed.add(out_); out_ = nxt
        allowed.add(out_)
        if tag in exits and out_ in near_path:
            # (an exit given further aside than the plan looks: the branch's own track up to it)
            allowed |= {n for n in near_path[:near_path.index(out_)] if (fr(n)[0]-at_s)*(-1 if end == 'L' else 1) > 0 and abs(fr(n)[1]) >= BRANCH_CLEAR}
        branch_out[tag] = (end, out_, path[path.index(out_):])
    walks = {}; spans = {}; taken = set(); dropped_why = {}; trimmed = []
    for r in sorted(roads, key=lambda r: abs(float(r['offset']))):
        n_ = int(r['road'])
        way = next((w for w in C.d['ways'] if w['id'] == r.get('osm_way')), None)
        if way is None: dropped_why[n_] = 'no mapped way'; continue
        mid = min((n for n in way['nodes'] if n in allowed), key=lambda n: abs(fr(n)[0]-at_s), default=None)
        if mid is None or mid in taken: dropped_why[n_] = 'its way is another road\'s'; continue
        ref = sorted((fr(n) for n in way['nodes'] if n in allowed), key=lambda f: f[0])
        def lat_at(s_):
            return min(ref, key=lambda f: abs(f[0]-s_))[1]
        found = [(min(x[0] for x in pf), max(x[0] for x in pf)) for pf in plat_frames
                 if sum(1 for x in pf if ref[0][0]-20 <= x[0] <= ref[-1][0]+20 and abs(x[1]-lat_at(x[0])) < PLATFORM_REACH) >= 2]
        lo_p = min(x for x, _ in found) if found else at_s-ROAD_HALF; hi_p = max(y for _, y in found) if found else at_s+ROAD_HALF
        if r['osm_way'] in limits: lo_p, hi_p = (at_s+x for x in limits[r['osm_way']])
        parts = []; ok = True
        for sense, limit in ((-1, lo_p), (1, hi_p)):
            prev_, cur, seq_ = None, mid, [mid]
            while (fr(cur)[0]-limit)*sense < 0:
                on = [m for m, _ in C.graph[cur] if m in allowed and m != prev_ and (fr(m)[0]-fr(cur)[0])*sense > 0]
                if prev_ is not None: on = [m for m in on if _turn_ok(P, prev_, cur, m)]
                if not on: break
                if prev_ is not None:
                    v0 = np.subtract(P[cur], P[prev_])
                    on.sort(key=lambda m: -float(np.dot(v0, np.subtract(P[m], P[cur]))/max(np.linalg.norm(np.subtract(P[m], P[cur])), 1e-9)))
                else:
                    on.sort(key=lambda m: abs(fr(m)[1]-fr(cur)[1]))
                prev_, cur = cur, on[0]; seq_.append(cur)
                if cur in taken and not os.environ.get('DINDIGUL_PLAN_FREE'):
                    # Two roads that share a way near a platform end: where this one runs onto
                    # another's track within MERGE_TRIM of that road's end, that road ends there.
                    owner = next(k for k, w_ in walks.items() if cur in w_[1:-1])
                    w_ = walks[owner]; i_ = w_.index(cur)
                    tail = w_[:i_] if sense < 0 else w_[i_+1:]
                    if sum(math.dist(P[x], P[y]) for x, y in zip(tail, tail[1:]+[cur])) <= MERGE_TRIM and ((sense < 0 and fr(w_[0])[0] < fr(cur)[0]) or (sense > 0 and fr(w_[-1])[0] > fr(cur)[0])):
                        walks[owner] = w_[i_:] if sense < 0 else w_[:i_+1]
                        taken -= set(tail); taken.discard(cur)
                        trimmed.append([owner, n_])
                        break
                    ok = False; break
            parts.append(seq_)
        if not ok: dropped_why[n_] = 'runs into another road inside its platform'; continue
        seq = parts[0][::-1] + parts[1][1:]
        taken |= set(seq[1:-1])
        walks[n_] = seq; spans[n_] = (lo_p, hi_p, bool(found))
        if os.environ.get('DINDIGUL_PLAN_FREE'): print('walk', n_, round(lo_p-at_s), round(hi_p-at_s), [(round(fr(x)[0]-at_s), round(fr(x)[1], 1)) for x in (seq[0], seq[-1])], [(round(fr(x)[0]-at_s), round(fr(x)[1], 1), [m for m in walks if m != n_ and x in walks[m]]) for x in seq if any(m != n_ and x in walks[m] for m in walks)][:6], flush=True)
    assert walks, (code, 'no road on a mapped track')
    outs = {}; missing = []
    for road, seq in walks.items():
        for end, node, before in (('L', seq[0], seq[1]), ('R', seq[-1], seq[-2])):
            sign = -1 if end == 'L' else 1
            pool = {m for m in allowed if (fr(m)[0]-fr(node)[0])*sign >= -2.0} - taken | {node}
            goals = [(v, k) for k, v in outer.items() if k[0] == end] + [(v[1], 'BR'+t) for t, v in branch_out.items() if v[0] == end]
            for goal, name in goals:
                path = _track_path(C, before, node, {goal}, pool | {goal})
                if path: outs[road, name] = path
                else: missing.append((road, name))
    # A diamond crossing (two ways out that cross at a mapped node, Pollachi's): the plan
    # cannot hold one, so the way that crosses gives way: a branch's first, else the later.
    diamonds = []
    while True:
        deg_ = defaultdict(set)
        for path in list(walks.values()) + list(outs.values()):
            for x, y in zip(path, path[1:]): deg_[x].add(y); deg_[y].add(x)
        bad = {n for n, v in deg_.items() if len(v) > 3}
        if not bad: break
        hit = [k for k, path in outs.items() if bad & set(path)]
        if not hit: break
        k = next((k for k in hit if k[1].startswith('BR')), hit[-1])
        diamonds.append([k[0], k[1], [str(n) for n in bad & set(outs[k])]]); del outs[k]; missing.append(k)
    # A road kept must reach a running line (or a branch) at both ends, but for one that ends at buffers.
    way_of = {int(r['road']): r.get('osm_way') for r in roads}
    blind = {(road, end) for road, seq in walks.items() for end, n in (('L', seq[0]), ('R', seq[-1])) if way_of[road] in bays and len(C.graph[n]) == 1}
    missing = [m for m in missing if (m[0], branch_out[m[1][2:]][0] if m[1].startswith('BR') else m[1][0]) not in blind]
    for road in list(walks):
        for end in 'LR':
            if (road, end) in blind: continue
            if not any(k[0] == road and k[1][0] in (end, 'B') and (k[1][0] == end or branch_out[k[1][2:]][0] == end) for k in outs):
                dropped_why[road] = f'reaches nothing at its {end} end'
        if road in dropped_why: del walks[road]
    union = set()
    def add(path):
        for x, y in zip(path, path[1:]): union.add((min(x, y), max(x, y)))
    for road, seq in walks.items(): add(seq)
    for (road, name), path in outs.items():
        if road in walks: add(path)
    adj0 = defaultdict(set)
    for x, y in union: adj0[x].add(y); adj0[y].add(x)
    ends0 = set(outer.values()) | {v[1] for v in branch_out.values()}
    pieces = {}
    for road, seq in walks.items():
        a_seq = [seq[0], seq[1]]
        while len(adj0[a_seq[0]]) == 2 and a_seq[0] not in ends0:
            a_seq.insert(0, next(m for m in adj0[a_seq[0]] if m != a_seq[1]))
        b_seq = [seq[-2], seq[-1]]
        while len(adj0[b_seq[-1]]) == 2 and b_seq[-1] not in ends0:
            b_seq.append(next(m for m in adj0[b_seq[-1]] if m != b_seq[-2]))
        full = a_seq[:-2] + seq + b_seq[2:]
        pieces[road] = (full, full[0], full[-1], None, None)
    missing = [m for m in missing if m[0] in walks]
    if os.environ.get('DINDIGUL_PLAN_DEBUG'):
        dump = dict(at_s=at_s, nodes={str(n): list(fr(n)) for n in allowed},
            edges=[[str(n), str(m), C.segments[min(n, m), max(n, m)]['id'], C.segments[min(n, m), max(n, m)]['tags'].get('service', '')] for n in allowed for m, _ in C.graph[n] if m in allowed and n < m and (min(n, m), max(n, m)) in C.segments],
            pieces={k: [str(x) for x in v[0]] for k, v in pieces.items()}, walks={k: [str(x) for x in v] for k, v in walks.items()}, outer={k: str(v) for k, v in outer.items()},
            branch={k: [v[0], str(v[1]), [str(x) for x in v[2][:40]]] for k, v in branch_out.items()},
            branch_frames={k: [list(fr(x)) if x in P else None for x in v[2][:40]] for k, v in branch_out.items()},
            union=[[str(x), str(y)] for x, y in union], missing=missing, dropped={str(k): v for k, v in dropped_why.items()},
            platforms=[[list(pl.on_axis(axis, chain, p_)[:2]) for p_ in w['points']] for w in C.platforms if abs(pl.on_axis(axis, chain, np.mean(w['points'], axis=0))[0]-at_s) < 900])
        json.dump(dump, open(os.environ['DINDIGUL_PLAN_DEBUG'].replace('{code}', code), 'w'))
    adj = defaultdict(set)
    for x, y in union: adj[x].add(y); adj[y].add(x)
    for k, v in outer.items(): assert v in adj, (code, 'the running line', k, 'is reached from no road', missing)
    # Key nodes: turnouts, ends; chains between them.
    ends_ = set(outer.values()) | {v[1] for v in branch_out.values() if v[1] in adj}
    key = {n for n in adj if len(adj[n]) != 2} | ends_
    for seq, a, b, _, _ in pieces.values(): key |= {a, b}
    bad = [n for n in adj if len(adj[n]) > 3]
    assert not bad, (code, 'a node with more than three tracks (a diamond crossing?)', bad[:3])
    chains = []; seen = set()
    for k0 in key:
        for nb in adj[k0]:
            if (k0, nb) in seen: continue
            ch = [k0, nb]
            while ch[-1] not in key:
                ch.append(next(m for m in adj[ch[-1]] if m != ch[-2]))
            seen.add((ch[-1], ch[-2])); seen.add((k0, nb))
            if fr(ch[0])[0] > fr(ch[-1])[0]: ch = ch[::-1]
            chains.append(ch)
    def length(ch): return sum(math.dist(P[x], P[y]) for x, y in zip(ch, ch[1:]))
    def is_cross(ch):
        a_, b_ = ch[0], ch[-1]
        ds = fr(b_)[0]-fr(a_)[0]; dl = abs(fr(b_)[1]-fr(a_)[1])
        road_piece = any(set(ch) <= set(seq) for seq, *_ in pieces.values())
        return (not road_piece and len(adj[a_]) == 3 and len(adj[b_]) == 3 and length(ch) < 220 and dl > 2.5 and dl > .02*max(ds, 1.0))
    crosses = [ch for ch in chains if is_cross(ch)]
    tracks_ = [ch for ch in chains if not is_cross(ch)]
    # A crossover joins two tracks: each of its nodes must stand on a track running through
    # (two track pieces there). Where one does not, the diagonal that best carries on the
    # track piece there (else the longest) is a track piece itself.
    while True:
        bad_node = None
        for ch in crosses:
            for n in (ch[0], ch[-1]):
                # a track runs through: one track piece arriving (ending there) and one leaving
                if not (any(t[-1] == n for t in tracks_) and any(t[0] == n for t in tracks_)): bad_node = n; break
            if bad_node: break
        if bad_node is None: break
        here = [c for c in crosses if bad_node in (c[0], c[-1])]
        own = [t for t in tracks_ if bad_node in (t[0], t[-1])]
        def carry(c):
            if not own: return length(c)
            t = own[0]
            v_t = np.subtract(P[bad_node], P[t[1] if t[0] == bad_node else t[-2]])
            v_c = np.subtract(P[c[1] if c[0] == bad_node else c[-2]], P[bad_node])
            return float(np.dot(v_t, v_c))/max(np.linalg.norm(v_t)*np.linalg.norm(v_c), 1e-9)
        pick = max(here, key=carry)
        crosses.remove(pick); tracks_.append(pick)
    # Monotonic along the axis, or the plan cannot hold it.
    for ch in tracks_:
        ss = [fr(n)[0] for n in ch]
        assert all(b_ >= a_-1.0 for a_, b_ in zip(ss, ss[1:])), (code, 'a mapped track doubles back', ch[0], ch[-1])
    # Tracks: pieces joined through each turnout along its straightest way.
    def heading(ch, at_end):
        a_, b_ = (ch[-2], ch[-1]) if at_end else (ch[1], ch[0])
        v = np.subtract(P[b_], P[a_]); return v/max(np.linalg.norm(v), 1e-9)
    nxt = {}
    for n in key:
        ins = [i for i, ch in enumerate(tracks_) if ch[-1] == n]; outs = [i for i, ch in enumerate(tracks_) if ch[0] == n]
        if ins and outs:
            best = max(((i, o) for i in ins for o in outs), key=lambda p: float(np.dot(heading(tracks_[p[0]], True), -heading(tracks_[p[1]], False))))
            nxt[best[0]] = best[1]
    starts = [i for i in range(len(tracks_)) if i not in nxt.values()]
    names = {}
    for k, v in outer.items(): names[v] = k
    for t, v in branch_out.items(): names[v[1]] = 'BR' + t
    count = [0]
    def name(n):
        if n not in names: names[n] = f'K{count[0]}'; count[0] += 1
        return names[n]
    track_list = []; road_of = {}
    for t_id, i in enumerate(starts):
        seq = list(tracks_[i]); j = i
        while j in nxt: j = nxt[j]; seq += tracks_[j][1:]
        knots = []; acc = 0.0
        for idx, n in enumerate(seq):
            if idx > 0: acc += math.dist(P[seq[idx-1]], P[n])
            named = n in key or n in names
            if named or acc >= PLAN_KNOT or idx == len(seq)-1:
                s_, l_ = fr(n)
                k = [round(s_, 3), round(l_, 2)]
                if named or idx in (0, len(seq)-1): k.append(name(n))
                if knots and k[0] <= knots[-1][0]+.5:
                    if len(k) > 2 and len(knots[-1]) < 3: knots[-1] = k
                    continue
                knots.append(k); acc = 0.0
        track = dict(id=f'M{t_id}', knots=knots)
        for tag, v in branch_out.items():
            if names.get(v[1]) in (knots[0][2] if len(knots[0]) > 2 else None, knots[-1][2] if len(knots[-1]) > 2 else None):
                track.setdefault('line_end', {})[names[v[1]]] = [PLAN_BRANCH_LINES.get((code, tag)) or next(x[0] for x in STUB_LINES if x[2] == code and x[5] == tag), 'M']
        track_list.append(track)
        for road, (rseq, a, b, _, _) in pieces.items():
            w_ = walks[road]
            if a in seq and b in seq and w_[len(w_)//2] in seq: road_of[road] = (track['id'], names.get(a) or name(a), names.get(b) or name(b))
    crossovers = [dict(id=f'M{i}', a=name(ch[0]), b=name(ch[-1])) for i, ch in enumerate(crosses)]
    # Where a road cannot reach one of the running lines at an end over the mapped track, a
    # pair of crossovers (one each way) between the two running lines, between the plan's end
    # and the first mapped turnout on either: added, as the standard crossovers of a
    # reconstructed station are.
    added = []
    for end in 'LR':
        if running is not None or (ends is not None and not (add_pairs is True or add_pairs and end in add_pairs)) or not any(m[1] in (end+'D', end+'U') for m in missing): continue
        tracks_at = {}
        for t in track_list:
            for idx in (0, -1):
                if len(t['knots'][idx]) > 2 and t['knots'][idx][2] in (end+'D', end+'U'): tracks_at[t['knots'][idx][2][1]] = (t, idx)
        assert len(tracks_at) == 2, (code, end, 'running lines not on two tracks')
        sign = -1 if end == 'L' else 1
        outer_s = tracks_at['D'][0]['knots'][tracks_at['D'][1]][0]
        inner = []
        for lane, (t, idx) in tracks_at.items():
            named_ = [k for k in t['knots'] if len(k) > 2 and k[2] not in (end+'D', end+'U')]
            inner.append(min((k[0] for k in named_), key=lambda x: abs(x-outer_s)) if named_ else outer_s-sign*1e9)
        inner_s = min(inner, key=lambda x: abs(x-outer_s))
        room = abs(inner_s-outer_s)
        need = 2*ADDED_XO+ADDED_XO_GAP+2*PLAN_CLEARANCE
        assert room >= need, (code, end, {l: [(round(k[0]-at_s), round(k[1], 1), k[2]) for k in t['knots'] if len(k) > 2] for l, (t, _) in tracks_at.items()}, f'{room:.0f} m between the plan end and the first turnout; the added crossovers need {need:.0f} m', 'for', [m for m in missing if m[1] in (end+'D', end+'U')])
        def put(t, s_, nm):
            ks = t['knots']
            for q in range(len(ks)-1):
                if ks[q][0] <= s_ <= ks[q+1][0]:
                    f = (s_-ks[q][0])/max(ks[q+1][0]-ks[q][0], 1e-9)
                    ks.insert(q+1, [round(s_, 3), round(ks[q][1]+(ks[q+1][1]-ks[q][1])*f, 2), nm]); return
            raise AssertionError((code, 'no place for', nm))
        start = inner_s+sign*PLAN_CLEARANCE
        for q, (frm, to) in enumerate((('D', 'U'), ('U', 'D'))):
            near_s = start+sign*q*(ADDED_XO+ADDED_XO_GAP); far_s = near_s+sign*ADDED_XO
            a_nm, b_nm = f'X{end}{q}{frm}', f'X{end}{q}{to}'
            put(tracks_at[frm][0], near_s, a_nm); put(tracks_at[to][0], far_s, b_nm)
            crossovers.append(dict(id=f'X{end}{q}', a=a_nm, b=b_nm, added=True))
            added.append(f'X{end}{q}')
    for lid, end_a, s_a, end_b, s_b in links:
        assert lid[:2] in ('XL', 'XR') and lid not in added, (code, lid)
        for e, x, side in ((end_a, s_a, 'a'), (end_b, s_b, 'b')):
            ks = next(t['knots'] for t in track_list if any(len(k) > 2 and k[2] == e for k in t['knots'])); x += at_s
            q = next((q for q in range(len(ks)-1) if ks[q][0] <= x <= ks[q+1][0]), None); assert q is not None, (code, lid, e, 'no such place')
            f = (x-ks[q][0])/max(ks[q+1][0]-ks[q][0], 1e-9); ks.insert(q+1, [round(x, 3), round(ks[q][1]+(ks[q+1][1]-ks[q][1])*f, 2), lid+side])
        crossovers.append(dict(id=lid, a=lid+'a', b=lid+'b', added=True)); added.append(lid)
    # Platforms: the mapped ones beside each road, else 600 m about the station point.
    plan_roads = {}; kept = []; closer = {}
    def apart(node, s_, sign):
        # Metres beyond the turnout `node` at which its two tracks are far enough from each other.
        for x in crossovers:
            # (a crossover that leads away from the road: a train standing before its points is in nobody's way)
            if node in (x['a'], x['b']):
                far = next(k[0] for t in track_list for k in t['knots'] if len(k) > 2 and k[2] == (x['b'] if node == x['a'] else x['a']))
                return BEFORE_POINTS if (far-s_)*sign < 0 else PLAN_CLEARANCE
        two = [np.array([[k[0], k[1]] for k in t['knots']]) for t in track_list if any(len(k) > 2 and k[2] == node for k in t['knots'])]
        if len(two) != 2 or any(len(k) > 2 and k[2][:2] in ('XL', 'XR') and k[2] == node for t in track_list for k in t['knots']): return PLAN_CLEARANCE
        for x in np.arange(BEFORE_POINTS+1, PLAN_CLEARANCE, 1.0):
            q = s_+sign*x
            if all(t[0, 0] <= q <= t[-1, 0] for t in two) and abs(np.interp(q, two[0][:, 0], two[0][:, 1])-np.interp(q, two[1][:, 0], two[1][:, 1])) >= APART: return float(x)
        return PLAN_CLEARANCE
    for r in roads:
        n = int(r['road'])
        if n not in road_of: continue
        tid, a, b = road_of[n]
        sa = fr(pieces[n][1])[0]; sb = fr(pieces[n][2])[0]
        lo_p, hi_p, _ = spans[n]
        # (a road that ran unbroken to the plan's end stops at the crossovers added there)
        for k in next(t['knots'] for t in track_list if t['id'] == tid):
            if len(k) > 2 and k[2][:2] in ('XL', 'XR') and sa < k[0] < sb:
                if k[0] > hi_p and k[0] < sb: sb, b = k[0], k[2]
                elif k[0] < lo_p: sa, a = k[0], k[2]
        ca, cb = (5.0 if (n, 'L') in blind else PLAN_CLEARANCE), (5.0 if (n, 'R') in blind else PLAN_CLEARANCE)
        if as_apart and lo_p < sa+ca+10 and (n, 'L') not in blind: ca = closer[a] = apart(a, sa, 1)
        if as_apart and hi_p > sb-cb-10 and (n, 'R') not in blind: cb = closer[b] = apart(b, sb, -1)
        p0, p1 = max(sa+ca+10, lo_p), min(sb-cb-10, hi_p)
        if p1-p0 < 200: p0, p1 = sa+PLAN_CLEARANCE+10, sb-PLAN_CLEARANCE-10
        plan_roads[str(n)] = dict(track=tid, a=a, b=b, platform=[round(p0, 3), round(p1, 3)], signals=[ca+10, cb+10])
        kept.append(r)
    clearance = {name(n): PLAN_CLEARANCE for n in key if n in adj and len(adj[n]) == 3}; clearance.update({n: v for n, v in closer.items() if n in clearance and v > BEFORE_POINTS})
    before = {n: v for n, v in closer.items() if v == BEFORE_POINTS}
    plan = dict(tracks=track_list, crossovers=crossovers, roads=plan_roads, clearance=clearance, **(dict(standing=before) if before else {}),
        outer={k: k for k in outer}, crossover_kmh=30,
        source=f'OSM 2026-10-01: {code} laid whole from the mapped track, {l_out:.0f} m before to {r_out:.0f} m beyond the station point (tools/maps/dindigul_line.py station_plan)',
        missing_ways=[list(x) for x in missing], added_crossovers=added, diamonds_avoided=diamonds, diamonds_split=split_diamonds, gaps_joined=gaps, running_lines_reconstructed=rebuilt, roads_trimmed=trimmed, roads_left_out={str(k): v for k, v in sorted(dropped_why.items())})
    tails = {t: (names[v[1]], v[2]) for t, v in branch_out.items()}
    plan['branch_points'] = {t: [round(float(P[v[1]][0]), 3), round(float(P[v[1]][1]), 3)] for t, v in branch_out.items()}
    return plan, tails, kept



THROAT_INFO = {}


# ---------------------------------------------------------------- stubs: short lines to portals

# Each branch that leaves line A, as a short line from its junction station along the mapped
# branch to its first station and a portal BEYOND m past it (docs/extension-plan.md 4.6).
# (id, slot, junction station, first station, a station further on for the track beyond, tag, what)
# A plan's branch that is another line, not a stub of this one: (station, tag) -> line id.
# (Line B ends on Dindigul's plan; Pollachi's plan, in tools/maps/pollachi_line.py, holds
# the Podanur line's end.)
PLAN_BRANCH_LINES = {('DG', 'B'): 'pollachi', ('POY', 'P'): 'podanur'}
STUB_LINES = [
    ('karur', 15, 'DG', 'KUTR', 'EDU', 'K', 'Karur, Erode, Coimbatore (Karur - Dindigul line, single)'),
    ('manamadurai', 16, 'MDU', 'MES', 'ILA', 'R', 'Manamadurai, Rameswaram (via Madurai East, single)'),
    ('tuticorin', 17, 'MEJ', 'PYM', 'KLPM', 'T', 'Tuticorin (double)'),
    ('tiruchendur', 18, 'TEN', 'PCO', 'SDNR', 'C', 'Tiruchendur (via Palayankottai, single)'),
    ('tenkasi', 19, 'TEN', 'TYT', 'PEA', 'S', 'Tenkasi, Sengottai (via Tirunelveli Town, single)'),
]
STUB_STEM_MIN, STUB_LEAD = 30.0, 100.0
# Ways a stub's path must not take: the shortest way Vanchi Maniyachchi - Pandiyapuram on the
# map runs back over the bypass chord from the Tirunelveli side, which a train out of the
# junction could only take by reversing. (The Tuticorin line's own two tracks leave the
# station's south end.)
STUB_AVOIDS = {'tuticorin': {157767221}}
# A reconstructed stub start may lie this far off the mapped branch (a stub only has to be a
# believable way off the map; line A itself is held to the map).
STUB_BLEND_OFF = 250.0
# Stubs of two tracks (the others are single).
DOUBLE_STUBS = {'tuticorin'}


def _stub_station_roads(T, code, s, double, b_ways=frozenset()):
    """A stub's terminus roads. Double: as line A's stations. Single: the running track as
    road 1 (Down main) and the nearest parallel loop, or one reconstructed 5.3 m to the right,
    as road 2 (the Up road), platforms on both (a crossing station: a portal needs two roads)."""
    import palakkad_line as pl
    if double:
        if code in pl.RUNNING: return pl.station_roads(T, code, s, 2, set(b_ways))     # (both tracks named by their ways)
        mains = [t for t in T(s, 40.0)[0] if t['service'] == 'main' and t['parallel'] > .94]
        u_t = min(mains, key=lambda t: abs(t['offset']))
        d_t = sorted([t for t in mains if -PAIR_WIDE < t['offset']-u_t['offset'] < -3.0], key=lambda t: abs(t['offset']-u_t['offset']+pl.SPACING))
        roads, goods, info = pl.station_roads(T, code, s, 2, set(b_ways) | ({d_t[0]['way']} if d_t else set()))
        return roads, goods, info
    tracks, plats = T(s, 30.0)
    tracks = [t for t in tracks if t['parallel'] > .94]
    main = min([t for t in tracks if t['service'] == 'main'] or tracks, key=lambda t: abs(t['offset']))
    loops = sorted([t for t in tracks if t is not main and 3.0 < abs(t['offset']-main['offset']) < 15.0], key=lambda t: abs(t['offset']-main['offset']))
    u0 = main['offset']
    if loops:
        loop = loops[0]; off = round(loop['offset']-u0, 2); ev = f"OSM way {loop['way']} (mapped service={loop['service']})"
    else:
        off = 5.3; ev = 'loop reconstructed (none mapped): a portal needs two roads'
    side = 1 if off > 0 else -1
    roads = [dict(offset=0.0, road=1, lane='D', service='main', osm_way=main['way'], platform_side=-side, platform_width=3.43,
                  evidence=f"OSM way {main['way']} (the running track; platform face {'mapped' if plats else 'reconstructed'})"),
             dict(offset=off, road=2, lane='U', service='loop', osm_way=loops[0]['way'] if loops else None, platform_side=side, platform_width=3.43,
                  evidence=ev)]
    info = dict(mapped_faces=len(plats), faces=2, reconstructed_faces=[] if plats else ['both'],
                transect=dict(tracks=[dict(offset=round(t['offset']-u0, 2), way=t['way'], service=t['service']) for t in tracks]))
    return roads, [], info


def stubs(line_a, C, RA):
    """The stub lines, each a companion of line A (built with it, behind its switch)."""
    import palakkad_line as pl
    from shapely.geometry import LineString, Point
    axis = np.asarray(line_a['alignment'])[:, [0, 2]]; chain = np.asarray(line_a['chainage']); rail_a = np.asarray(line_a['alignment'])[:, 1]
    aline = LineString(axis)
    at_a = {s['code']: float(s['s']) for s in line_a['stations']}
    ops_a = {o['code']: o for o in line_a['operations']['stations']}
    dem = kr.Elevation()
    written = []; skipped = []
    for sid, slot, jcode, first, further, tag, what in STUB_LINES:
      try:
          avoid = {n for w in C.d['ways'] if w['id'] in STUB_AVOIDS.get(sid, ()) for n in w['nodes'][1:-1]}
          path = C.path(C.stations[jcode]['point'], C.stations[first]['point'], exclude=avoid)
          assert path, (sid, 'no mapped path')
          on = C.path(C.stations[first]['point'], C.stations[further]['point'])
          full_path = path + (on[1:] if on else [])
          pts = pl.resample(C.polyline(full_path))
          mapped = THROAT_INFO.get(jcode, {}).get(first, {})
          if mapped and mapped['first'] == first:
              # The station's end laid as mapped holds the branch's turnout (the joint): the
              # stub starts on the branch LEAD_BEYOND m beyond it.
              tail = mapped['tail'][mapped['tail'].index(mapped['start']):]
              rest = C.path(C.points[tail[-1]], C.stations[first]['point'])
              full_path = tail + rest[1:] + (on[1:] if on else [])
              pts = pl.resample(C.polyline(full_path))
          # Where the branch is LEAVE_AT clear of line A's axis for good: the junction point
          # (after the last point near line A: the path may start on a station road further
          # out than LEAVE_AT, and a branch may run beside line A for a while).
          near_a = [] if mapped and mapped['first'] == first else [i for i, p in enumerate(pts[:1200]) if aline.distance(Point(p)) <= LEAVE_AT]
          k = (near_a[-1] + 1) if near_a else 0
          pts = pts[k:]
          sP, latP, tP = pl.on_axis(axis, chain, pts[0])
          heading = 1 if float(np.dot(pts[min(8, len(pts)-1)]-pts[0], tP)) > 0 else -1
          throat = 'L' if sP < at_a[jcode] else 'R'
          lane = 'D' if latP < 0 else 'U'
          op = ops_a[jcode]
          outer = pl.throat_extent(op['roads'], op['through'], ['L', 'R'])[throat]
          fan = pl.throat_extent(op['roads'], op['through'], [])[throat]
          if op.get('plan'):
              # A station laid whole from the map: its running line ends where the plan says.
              end_node = op['plan']['outer'][throat+lane]
              outer = abs(next(k[0] for t in op['plan']['tracks'] for k in t['knots'] if len(k) > 2 and k[2] == end_node)-at_a[jcode])
          d = abs(sP-at_a[jcode])
          blend = None
          if mapped and mapped['first'] == first and mapped.get('plan'):
              anchor, stem, throat = 'plan', 0.0, mapped['end']
          elif mapped and mapped['first'] == first:
              anchor, stem, throat = 'fan', 0.0, mapped['end']
          elif d-outer >= STUB_STEM_MIN+STUB_LEAD:
              anchor, stem = None, round(d-outer-STUB_LEAD, 1)
          else:
              # The branch leaves inside the station's throat as the game builds it: a junction
              # beyond the crossovers with the first metres reconstructed onto the mapped branch
              # (palakkad_line.blend_end), when that stays near the map; else at the fan.
              sign = -1.0 if throat == 'L' else 1.0
              s_new = at_a[jcode] + sign*(outer+STUB_STEM_MIN+STUB_LEAD)
              spacing = -float(next(r['offset'] for r in op['roads'] if r['lane'] == 'D' and r['service'] == 'main'))
              lat_new = -spacing-pl.SPACING if lane == 'D' else pl.SPACING
              try:
                  cand, info_b = pl.blend_end(axis, chain, pts, s_new, lat_new, backwards=throat == 'L')
              except Exception:
                  cand, info_b = None, dict(most_off_mapped_m=1e9)
              if info_b['most_off_mapped_m'] > STUB_BLEND_OFF:
                  # The branch turns back across the throat (Madurai's Manamadurai line leaves the
                  # platforms' end): a curve-straight-curve of BLEND_RADIUS from the junction point
                  # out along line A round onto the mapped branch (branch_common.dubins).
                  cand2, info2 = _dubins_join(axis, chain, pts, s_new, lat_new, -1 if throat == 'L' else 1)
                  if cand2 is not None and info2['most_off_mapped_m'] < info_b['most_off_mapped_m']: cand, info_b = cand2, info2
              if info_b['most_off_mapped_m'] <= STUB_BLEND_OFF:
                  anchor, stem, blend = None, STUB_STEM_MIN, info_b
                  pts = pl.resample(cand)
                  sP, latP, tP = s_new, lat_new, tP
                  heading = 1 if float(np.dot(pts[min(8, len(pts)-1)]-pts[0], tP)) > 0 else -1
              elif d < fan+NCJ_FAN_STEM+STUB_LEAD:
                  # Inside the fan the game builds (Vanchi Maniyachchi): the joint at the fan, the
                  # first metres reconstructed from there onto the mapped branch.
                  s_new = at_a[jcode] + sign*(fan+NCJ_FAN_STEM+STUB_LEAD)
                  cand, info_b = pl.blend_end(axis, chain, pts, s_new, lat_new, backwards=throat == 'L')
                  assert info_b['most_off_mapped_m'] <= STUB_BLEND_OFF, (sid, 'leaves inside the fan', d, fan, info_b)
                  anchor, stem, blend = 'fan', NCJ_FAN_STEM, info_b
                  pts = pl.resample(cand); sP, latP = s_new, lat_new
                  heading = 1 if float(np.dot(pts[min(8, len(pts)-1)]-pts[0], tP)) > 0 else -1
              elif d > fan+NCJ_FAN_STEM+20:
                  anchor, stem = 'fan', NCJ_FAN_STEM
              else:
                  raise AssertionError((sid, 'leaves inside the fan', d, fan, info_b))
          # Cut BEYOND m past the first station.
          sl = LineString(pts); cum = pl.chain_of(pts)
          s_first = sl.project(Point(C.stations[first]['point']))
          end = min(cum[-1], s_first+BEYOND)
          pts = pts[:int(np.searchsorted(cum, end))+1]
          double = sid in DOUBLE_STUBS
          lchain = pl.chain_of(pts)
          if double:
              zones = [(s_first-700, s_first+700), (0, 300)]
              sh = u_shift(RA, pts, zones); ramp = np.clip((lchain-300)/300, 0, 1); ramp = ramp*ramp*(3-2*ramp)
              pts = pl.apply_shift(pts, sh*ramp)
          pts = pts + (gaussian_smooth(pts)-pts)*np.clip((lchain-200)/200, 0, 1)[:, None]
          sc = pl.chain_of(pts); sline = LineString(pts)
          y0 = float(np.interp(sP, chain, rail_a))
          rail, ground = pl.rail_profile(pts, dem, cap=GRADE_CAP, pins=((0, y0),))
          T = pl.Transect(RA, pts)
          s_st = sline.project(Point(C.stations[first]['point']))
          roads, goods, info = _stub_station_roads(T, first, s_st, double)
          st_ = C.stations[first]
          station = dict(code=first, name=st_['name'], local_name=st_['tags'].get('name:ta', ''), osm_id=st_['id'], lon=st_['ll'][0], lat=st_['ll'][1],
              s=round(s_st, 3), distance=round(sline.distance(Point(st_['point'])), 2), point=st_['point'], height=round(float(np.interp(s_st, sc, rail)), 2),
              km=round(s_st/1000, 3), halt=False, major=False, line=sid, state='TN', **{'class': 'roadside'})
          operation = dict(code=first, through=False, roads=roads, goods_lines=goods, passenger_open=True, register_platforms=2, register_code=first,
              register_name=st_['name'], mapped_platform_faces=info['mapped_faces'], platform_faces=info['faces'], reconstructed_faces=info['reconstructed_faces'],
              osm_transect=info['transect'], source='OSM 2026-10-01 cross-section at the station; the terminus of a stub line (docs/extension-plan.md)')
          if double:
              offs = [t['offset'] for x in np.arange(400, max(401, s_st-600), 100.0) for t in T(x, PAIR_WIDE+2)[0]
                      if t['service'] == 'main' and -PAIR_WIDE < t['offset'] < -3.0 and t['parallel'] > .97]
              spacing = round(float(-np.median(offs)), 2) if offs else pl.SPACING
              section = dict(a=jcode, b=first, start=100.0, end=round(s_st-500, 3), tracks=2, parallel_offset=-spacing, down_offset=-spacing, up_offset=0, line=sid)
          else:
              section = dict(a=jcode, b=first, start=0.0, end=round(s_st-500, 3), tracks=1, parallel_offset=0, line=sid)
          spans, bridges = pl.spans_on(RA, path, sline)
          junction = dict(end='start', station=jcode, throat=throat, lane=lane, stem=stem, other_s=round(sP, 3), other_lateral=round(latP, 2),
              heading=heading, tag=tag, single=not double, from_station_m=round(d, 1),
              note=(f'The mapped branch is {LEAVE_AT:.0f} m clear of line A {d:.0f} m from {jcode}\'s station point, on its {lane} side; ' +
                    ('the junction\'s joint stands at the station\'s fan, before its crossovers (only that side\'s roads reach the branch).' if anchor
                     else f'the joint stands {stem:.0f} m beyond the station\'s outer crossover, the lead runs {STUB_LEAD:.0f} m to the branch.')))
          if anchor == 'plan':
              junction.pop('anchor', None); junction.pop('stem', None); junction['kind'] = 'plan'; junction['nodes'] = dict(M=mapped['node'])
              junction['note'] = f"Madurai-style: the branch's track ends at {jcode}'s plan node {mapped['node']} (the station laid whole from the map)."
          elif anchor: junction['anchor'] = anchor
          if blend:
              junction['reconstructed'] = blend
              junction['note'] = (f'The mapped branch leaves {d:.0f} m from {jcode}\'s station point, inside the throat the game builds; the junction '
                  f'stands {"at the fan, before the crossovers" if anchor else "beyond the crossovers"} ({stem:.0f} m stem, {STUB_LEAD:.0f} m lead) and the first {blend["reconstructed_m"]:.0f} m are reconstructed '
                  f'(at most {blend["most_off_mapped_m"]:.0f} m off the mapped branch, radius {blend["tightest_radius_m"]} m or more).')
          result = dict(id=sid, name=f'{C.stations[jcode]["name"]}–{st_["name"]} (stub)', slot=slot, switch=SWITCH, requires=[LINE_ID],
              length_m=round(float(sc[-1]), 3), source=line_a['source'], line_speed_kmh=100 if not double else 110, towards=what,
              stations=[station], sections=[section], operations=dict(stations=[operation]), signs={first: dict(board_name=st_['name'],
                  board_local_name=st_['tags'].get('name:ta', ''), board_hindi=st_['tags'].get('name:hi', ''), display_code=first, script='Tamil', hindi_checked=False)},
              spans=spans, bridges=bridges, curves=pl.curves(pts, sc, 110), gradients=pl.gradients(rail, sc),
              junctions=[junction],
              terminus=dict(kind='portal', station=first, end='R', beyond_m=round(float(sc[-1]-s_st), 1), toward=what),
              reconstruction=dict(axis='The mapped branch from where it is %.0f m clear of line A, %s; cut %.0f m beyond %s for the portal. Not surveyed.' % (
                  LEAVE_AT, 'shifted onto its right-hand running line where double' if double else 'its single running track', BEYOND, first)),
              alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(pts, rail)],
              chainage=[round(float(x), 3) for x in sc], attribution=line_a['attribution'])
          kr.write_json(LINES_DIR/f'{sid}.json', result)
          written.append(sid)
          print(f"stub {sid:12} slot {slot}: {jcode} {throat}{lane} {anchor if anchor else 'stem %.0f' % stem}{' blend %s' % blend if blend else ''}, leaves {d:.0f} m out; "
                f"{first} at {s_st:.0f} m, length {sc[-1]:.0f} m; roads " +
                ' '.join(f"{r['road']}:{r['lane']}{r['offset']:+.1f}" for r in roads), flush=True)
      except AssertionError as e:
        print(f'stub {sid} NOT BUILT: {e}', flush=True)
        skipped.append(dict(id=sid, junction=jcode, first_station=first, why=str(e)))
    return written, skipped


def _dubins_join(axis, chain, leg, s_new, lateral, sense):
    """From (s_new, lateral) on an axis, running `sense` along it, onto the mapped `leg` by a
    curve-straight-curve of BLEND_RADIUS (palakkad_line): the join on the leg (up to 4 km
    along it) that keeps the reconstruction nearest the map. (points, info) or (None, {})."""
    import palakkad_line as pl
    import branch_common as bc
    from shapely.geometry import LineString, Point
    line = LineString(axis); cum = pl.chain_of(axis)
    d = float(np.interp(s_new, chain, cum))
    p = np.array(line.interpolate(d).coords[0]); q = np.array(line.interpolate(d+3).coords[0]); o = np.array(line.interpolate(d-3).coords[0])
    t = (q-o)/np.linalg.norm(q-o); n = np.array([-t[1], t[0]])
    p0 = p+n*lateral; h0 = t*sense
    lc = pl.chain_of(leg); ll = LineString(leg)
    best = None
    for k in range(20, len(leg)-3, 10):
        if lc[k] > 4000: break
        tk = leg[k+2]-leg[k-2]; tk /= np.linalg.norm(tk)
        for L, shape, _, _, _ in bc.dubins(p0, h0, leg[k], tk, pl.BLEND_RADIUS)[:2]:
            shape = np.asarray(shape)
            off = max(ll.distance(Point(c)) for c in shape[::4])
            if best is None or off < best[0]: best = (off, k, shape, L)
    if best is None: return None, {}
    off, k, shape, L = best
    out = np.vstack([shape, leg[k+1:]])
    return out, dict(s=round(float(s_new), 1), lateral=round(float(lateral), 2), joins_leg_at_m=round(float(lc[k]), 1), reconstructed_m=round(float(L), 1),
        tightest_radius_m=round(pl.BLEND_RADIUS), most_off_mapped_m=round(float(off), 1), how='curve-straight-curve (branch_common.dubins)')


def gaussian_smooth(pts):
    from scipy.ndimage import gaussian_filter1d
    return gaussian_filter1d(pts, 8.0, axis=0, mode='nearest')


def check(r):
    """palakkad_line.check, with the line's own first station."""
    import palakkad_line as pl
    out = [p for p in pl.check(r) if not p.startswith('ERROR sections')]
    codes = [r['junctions'][0]['station']] + [s['code'] for s in r['stations']]
    secs = [(x['a'], x['b']) for x in r['sections']]
    if secs != list(zip(codes, codes[1:])): out.append(f'ERROR sections {secs}')
    return out


def check_file():
    for p in check(read(LINE)): print(p)


# ---------------------------------------------------------------- scenery (rendering data only)
#
# palakkad_line.py's terrain, features, tiles and horizon steps, for line A with every line
# built with it (its split legs, the Nagercoil bypass, the stubs): one scenery root,
# data/routes/kerala_dindigul/ (the game reads data/routes/kerala_<line id>/ for each built
# line and skips a root without index.json, so the companions' corridors belong here).
# Options: --root (default the scenery root; a scratch folder for trials), --work (default
# .local/dindigul), --upto KM (only the corridor within 6 km of line A's first KM km),
# --part I --parts N (tiles: every N-th tile from the I-th, for N processes; then `index`).

SCENERY = ROOT/'data/routes/kerala_dindigul'
# The lines whose corridor this root's tiles also carry where they run near (a tile here
# replaces another root's tile of the same key): the coast for line A (near Nagercoil); and
# that root's tile list (the index key it is reported under, the file and its field).
SHARED_HOSTS = [COAST/'route.json']
REPLACES = ('replaces_kerala_coast_tiles', COAST/'route.json', 'scenery_tiles')
OTHER_ROOTS = [COAST, ROOT/'data/routes/kerala_inland', ROOT/'data/routes/kerala_north', ROOT/'data/routes/kerala_palakkad',
               ROOT/'data/routes/kerala_nilambur', ROOT/'data/routes/kerala_guruvayur']
KEEP_TAGS = ('name', 'name:en', 'name:ml', 'name:ta', 'ref', 'building', 'building:levels', 'height', 'roof:shape', 'roof:colour',
    'building:colour', 'natural', 'landuse', 'water', 'waterway', 'highway', 'bridge', 'tunnel', 'layer', 'railway', 'service', 'gauge',
    'electrified', 'voltage', 'operator', 'man_made', 'leisure', 'leaf_cycle', 'leaf_type', 'wood', 'industrial', 'product', 'resource',
    'surface', 'lanes', 'intermittent', 'reservoir_type', 'embankment', 'cutting', 'power', 'plant:source', 'generator:source',
    'protect_class', 'boundary')
ATTRIBUTION_SCENERY = 'Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.'


def scenery_axes(upto_km=None):
    """[(name, xz points)] of line A's main axis, its split legs and every companion built
    with it (the bypass, the stubs), clipped to `upto_km` of line A when given; and the
    clip polygon (None for all)."""
    from shapely.geometry import LineString
    a = read(LINE)
    main = np.asarray(a['alignment'], dtype=float)[:, [0, 2]]
    axes = [(a['id'], main)] + [(f"split{sp['slot']}", np.asarray(sp['alignment'], dtype=float)[:, [0, 2]]) for sp in a.get('splits', [])]
    for c in a.get('companions', []):
        axes.append((c, np.asarray(read(COAST/f'lines/{c}.json')['alignment'], dtype=float)[:, [0, 2]]))
    clip = None
    if upto_km:
        k = int(np.searchsorted(np.asarray(a['chainage']), upto_km*1000.0))
        clip = LineString(main[:max(k, 2)]).buffer(6000.0, quad_segs=4)
    return axes, clip


def scenery_corridor(width, upto_km=None):
    """(full, mine): the corridor `width` m either side of every axis; `full` also holds the
    coast's corridor where it runs within 4.5 km of line A (near Nagercoil a tile of this
    root replaces the coast's tile of the same key, so it carries both)."""
    from shapely.geometry import LineString
    from shapely.ops import unary_union
    axes, clip = scenery_axes(upto_km)
    mine = unary_union([LineString(p).simplify(2).buffer(width, quad_segs=4) for _, p in axes])
    shared = None
    for host in SHARED_HOSTS:
        hp = np.asarray(read(host)['alignment'], dtype=float)[:, [0, 2]]
        part = LineString(hp).simplify(2).buffer(1800, quad_segs=4).intersection(LineString(axes[0][1]).buffer(4500, quad_segs=4))
        shared = part if shared is None else shared.union(part)
    if clip is not None: mine = mine.intersection(clip); shared = shared.intersection(clip)
    return mine.union(shared), mine


class LazyElevation:
    """kerala_route.Elevation reading only the SRTM tiles a bounding box needs (several
    tile processes run at once)."""
    def __init__(self, bounds):
        from PIL import Image
        lon0, lat0 = kr.INVERSE.transform(bounds[0]+kr.ORIGIN[0], kr.ORIGIN[1]-bounds[3])
        lon1, lat1 = kr.INVERSE.transform(bounds[2]+kr.ORIGIN[0], kr.ORIGIN[1]-bounds[1])
        self.tiles = {}
        for lo in range(math.floor(min(lon0, lon1)), math.floor(max(lon0, lon1))+1):
            for la in range(math.floor(min(lat0, lat1)), math.floor(max(lat0, lat1))+1):
                path = kr.CACHE/f'N{la:02d}E{lo:03d}.tif'
                # A tile of the box's corner that is not on this PC (line B's box takes in
                # N11E078, about 70 km from its track): reported, and sampled as no data.
                if not path.exists():
                    print(f'SRTM tile not on this PC (the box takes it in): {path.name}', flush=True); continue
                raster = np.array(Image.open(path), dtype=float); raster[raster < -1000] = 0
                self.tiles[lo, la] = raster
    sample = kr.Elevation.sample


def _args():
    ap = argparse.ArgumentParser()
    ap.add_argument('step')
    ap.add_argument('--root', default=str(SCENERY)); ap.add_argument('--work', default=str(WORK))
    ap.add_argument('--upto', type=float, default=None)
    ap.add_argument('--part', type=int, default=0); ap.add_argument('--parts', type=int, default=1)
    ap.add_argument('--horizon-out', default=None)
    return ap.parse_args()


def terrain(a=None):
    """4096 m elevation tiles (129 x 129, 32 m, 'KDEM' + int16 decimetres) 11 km either side
    of every axis, where no other root has the key."""
    from shapely.geometry import LineString, box
    from shapely.ops import unary_union
    from shapely.prepared import prep
    a = a or _args(); root = Path(a.root)
    axes, clip = scenery_axes(a.upto)
    band = unary_union([LineString(p).buffer(11000, quad_segs=4) for _, p in axes])
    if clip is not None: band = band.intersection(clip.buffer(5000))
    area = prep(band); dem = LazyElevation(band.bounds)
    (root/'elevation').mkdir(parents=True, exist_ok=True)
    lowx, lowz, highx, highz = band.bounds; tiles = []; shared = []
    for tx in range(math.floor(lowx/4096), math.floor(highx/4096)+1):
        for tz in range(math.floor(lowz/4096), math.floor(highz/4096)+1):
            if not area.intersects(box(tx*4096, tz*4096, (tx+1)*4096, (tz+1)*4096)): continue
            if any((d/'elevation'/f'{tx}_{tz}.bin').exists() for d in OTHER_ROOTS): shared.append([tx, tz]); continue
            xx, zz = np.meshgrid(np.arange(129)*32+tx*4096, np.arange(129)*32+tz*4096)
            y = np.rint(dem.sample(xx, zz)*10).clip(-32767, 32767).astype('<i2')
            (root/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+y.tobytes())
            tiles.append([tx, tz])
    index = read(root/'index.json') if (root/'index.json').exists() else {}
    index['elevation_tiles'] = tiles; index['elevation_tiles_already_elsewhere'] = shared
    kr.write_json(root/'index.json', index)
    print('TERRAIN', len(tiles), 'new elevation tiles;', len(shared), 'keys already in another root', flush=True)


def features(a=None):
    """OSM features over the corridor (one pass over the PBF with areas): palakkad_line.features."""
    import osmium
    from shapely.geometry import LineString, Point, mapping, shape
    from shapely.ops import transform
    from shapely.prepared import prep
    a = a or _args(); work = Path(a.work)
    full, _ = scenery_corridor(1800.0, a.upto)
    region = prep(full)
    lo0, la0 = kr.INVERSE.transform(full.bounds[0]+kr.ORIGIN[0], kr.ORIGIN[1]-full.bounds[3])
    lo1, la1 = kr.INVERSE.transform(full.bounds[2]+kr.ORIGIN[0], kr.ORIGIN[1]-full.bounds[1])
    bbox = (min(lo0, lo1)-.01, min(la0, la1)-.01, max(lo0, lo1)+.01, max(la0, la1)+.01)
    inside = lambda lon, lat: bbox[0] <= lon <= bbox[2] and bbox[1] <= lat <= bbox[3]
    factory = osmium.geom.GeoJSONFactory()
    keys = ('natural', 'landuse', 'water', 'waterway', 'building', 'railway', 'leisure', 'highway', 'man_made', 'power')
    processor = osmium.FileProcessor(str(kr.PBF)).with_locations().with_areas(osmium.filter.KeyFilter(*keys))
    processor.with_filter(osmium.filter.KeyFilter(*keys))
    output = []; points = []
    def project(x, y, z=None):
        p, q = kr.PROJECT.transform(x, y)
        return np.asarray(p)-kr.ORIGIN[0], kr.ORIGIN[1]-np.asarray(q)
    def save(geom, kind, obj, tags):
        if not geom.is_valid: geom = geom.buffer(0)
        if geom.is_empty or not region.intersects(geom): return
        clipped = geom if region.contains(geom) else geom.intersection(full)
        if not clipped.is_empty:
            kept = {k: v for k, v in tags.items() if k in KEEP_TAGS}
            output.append(dict(id=f'{obj.type_str()}{obj.id}', kind=kind, tags=kept, geometry=mapping(clipped.simplify(.15, preserve_topology=True))))
    for obj in processor:
        tags = dict(obj.tags)
        if obj.is_node():
            if tags.get('power') in ('generator', 'tower') or tags.get('man_made') in ('tower', 'mast', 'chimney', 'water_tower') or tags.get('natural') == 'peak':
                if obj.location.valid() and inside(obj.location.lon, obj.location.lat):
                    p = kr.xy(obj.location.lon, obj.location.lat)
                    if region.contains(Point(p)) or tags.get('natural') == 'peak':
                        points.append(dict(id=f'n{obj.id}', tags={k: v for k, v in tags.items() if k in KEEP_TAGS+('ele', 'generator:output:electricity', 'tower:type')}, point=p))
            continue
        if obj.is_way():
            kind = 'road' if 'highway' in tags else ('stream' if 'waterway' in tags and tags['waterway'] != 'riverbank' else ('rail' if tags.get('railway') in ('rail', 'construction') else ''))
            if not kind or len(obj.nodes) < 2 or not all(n.location.valid() for n in obj.nodes): continue
            if not any(inside(n.lon, n.lat) for n in obj.nodes): continue
            save(LineString([kr.xy(n.lon, n.lat) for n in obj.nodes]), kind, obj, tags)
        elif obj.is_area():
            kind = 'building' if 'building' in tags else ('water' if tags.get('natural') == 'water' or 'water' in tags or tags.get('waterway') == 'riverbank' else
                ('platform' if tags.get('railway') == 'platform' else ('land' if 'landuse' in tags or tags.get('natural') in ('wood', 'wetland', 'scrub', 'beach', 'bare_rock', 'grassland', 'heath') or 'leisure' in tags or tags.get('power') == 'plant' else '')))
            if not kind: continue
            if not any(inside(n.lon, n.lat) for ring in obj.outer_rings() for n in ring if n.location.valid()): continue
            try: geom = transform(project, shape(json.loads(factory.create_multipolygon(obj))))
            except (RuntimeError, ValueError): continue
            save(geom, kind, obj, tags)
    kr.write_json(work/'features.json', dict(features=output, points=points, upto_km=a.upto))
    from collections import Counter
    print('FEATURES', dict(Counter(f['kind'] for f in output)), len(points), 'points', flush=True)


def tiles(a=None):
    """512 m scenery tiles (kerala_route.tiles' format: origin, a 64 x 64 base64 mask, the
    features with local coordinates, triangles for water and platforms) over 1.7 km either
    side of every axis; with --parts N this process writes every N-th tile from --part."""
    import base64
    from PIL import Image, ImageDraw
    from shapely import STRtree, constrained_delaunay_triangles
    from shapely.geometry import box, mapping, shape
    from shapely.ops import transform
    from shapely.prepared import prep
    a = a or _args(); root = Path(a.root); work = Path(a.work)
    source = read(work/'features.json')['features']
    geometries = [shape(f['geometry']) for f in source]; tree = STRtree(geometries)
    _, mine = scenery_corridor(1700.0, a.upto)
    area = prep(mine)
    lowx, lowz, highx, highz = mine.bounds
    keys = [(tx, tz) for tx in range(math.floor(lowx/512), math.floor(highx/512)+1) for tz in range(math.floor(lowz/512), math.floor(highz/512)+1)
            if area.intersects(box(tx*512, tz*512, (tx+1)*512, (tz+1)*512))]
    mine_keys = keys[a.part::a.parts]
    dem = LazyElevation(mine.bounds)
    heights = {}
    def water_height(i):
        if i not in heights:
            f = source[i]; geom = geometries[i]
            polys = list(geom.geoms) if geom.geom_type == 'MultiPolygon' else ([geom] if geom.geom_type == 'Polygon' else [])
            coords = np.array([p for poly in polys for p in poly.exterior.coords])
            if len(coords) > 500: coords = coords[::max(1, len(coords)//500)]
            heights[i] = 0.0 if f['tags'].get('water') == 'sea' else (round(float(np.percentile(dem.sample(coords[:, 0], coords[:, 1]), 10)), 1) if len(coords) else 0.0)
        return heights[i]
    (root/'tiles').mkdir(parents=True, exist_ok=True)
    counts = defaultdict(int); done = []
    for tx, tz in mine_keys:
        bounds = box(tx*512, tz*512, (tx+1)*512, (tz+1)*512)
        feats = []
        for i in tree.query(bounds):
            f = source[i]; geom = geometries[i]
            if f['kind'] in ('building', 'platform'):
                c = geom.centroid
                if (math.floor(c.x/512), math.floor(c.y/512)) != (tx, tz): continue
            else: geom = geom.intersection(bounds)
            if geom.is_empty: continue
            local = transform(lambda x, y, z=None: (np.asarray(x)-tx*512, np.asarray(y)-tz*512), geom)
            feats.append(dict(id=f['id'], kind=f['kind'], tags=f['tags'], geometry=mapping(local), water_height=water_height(int(i)) if f['kind'] == 'water' else 0.0))
            counts[f['kind']] += 1
        mask = Image.new('L', (64, 64), 0)
        for kind in ['land', 'water', 'road', 'stream', 'building', 'platform']:
            for f in feats:
                if f['kind'] != kind: continue
                geom = shape(f['geometry']); tags = f['tags']
                code = {'land': 3 if tags.get('natural') in ['wood', 'scrub'] or tags.get('landuse') in ['forest', 'orchard'] else (2 if tags.get('landuse') in ['farmland', 'meadow', 'grass', 'farmyard'] else (5 if tags.get('natural') == 'beach' else 1)),
                        'water': 4, 'stream': 4, 'road': 6, 'building': 7, 'platform': 8}[kind]
                polys = list(geom.geoms) if geom.geom_type == 'MultiPolygon' else ([geom] if geom.geom_type == 'Polygon' else [])
                layer = Image.new('L', (64, 64), 0); draw = ImageDraw.Draw(layer)
                for poly in polys:
                    draw.polygon([(x/8, y/8) for x, y in poly.exterior.coords], fill=255)
                    for ring in poly.interiors: draw.polygon([(x/8, y/8) for x, y in ring.coords], fill=0)
                lines = list(geom.geoms) if geom.geom_type == 'MultiLineString' else ([geom] if geom.geom_type == 'LineString' else [])
                for ln in lines: draw.line([(x/8, y/8) for x, y in ln.coords], fill=255, width=2 if kind == 'road' else 1)
                mask.paste(code, mask=layer)
                if kind in ['water', 'platform']:
                    tris = []
                    for poly in polys:
                        for tri in constrained_delaunay_triangles(poly).geoms:
                            tris.append([[round(x, 3), round(z, 3)] for x, z in list(tri.exterior.coords)[:3]])
                    f['triangles'] = tris
        kr.write_json(root/'tiles'/f'{tx}_{tz}.json', dict(origin=[tx*512, tz*512], mask=base64.b64encode(mask.tobytes()).decode(), features=feats))
        done.append([tx, tz])
    kr.write_json(work/f'tiles_{a.parts}_{a.part}.json', dict(keys=done, counts=dict(counts), of=len(keys), parts=a.parts))
    print('SCENERY TILES', len(done), 'of', len(keys), dict(counts), flush=True)


def index(a=None):
    """The scenery root's index.json from the tile parts (the --parts the tiles were made with): scenery_tiles, feature_counts, the
    coast tile keys this root replaces near Nagercoil, attribution, sources."""
    a = a or _args(); root = Path(a.root); work = Path(a.work)
    parts = sorted(work.glob(f'tiles_{a.parts}_*.json'))
    keys = []; counts = defaultdict(int)
    for p in parts:
        d = read(p); keys += d['keys']
        for k, v in d['counts'].items(): counts[k] += v
    expected = read(parts[0])['of'] if parts else 0
    assert len(keys) == expected and len({tuple(k) for k in keys}) == expected, f'tile parts incomplete: {len(keys)} of {expected}'
    feats = read(work/'features.json')['features']
    coast = {tuple(k) for k in read(REPLACES[1]).get(REPLACES[2], [])}
    index = read(root/'index.json') if (root/'index.json').exists() else {}
    index['scenery_tiles'] = sorted(keys)
    index['feature_counts'] = {k: sum(f['kind'] == k for f in feats) for k in sorted(counts)}
    index[REPLACES[0]] = sorted([k for k in keys if tuple(k) in coast])
    index['attribution'] = ATTRIBUTION_SCENERY
    index['source'] = dict(osm=kr.PBF.name, srtm=sorted(p.stem for p in kr.CACHE.glob('N??E???.tif')))
    kr.write_json(root/'index.json', index)
    print('INDEX', len(keys), 'scenery tiles;', len(index[REPLACES[0]]), REPLACES[0], ';', len(index.get('elevation_tiles', [])), 'elevation tiles', flush=True)


def horizon(a=None):
    """Distant-relief tiles (data/terrain/horizon) the corridor needs that do not exist yet;
    with --horizon-out a scratch copy of the folder's index takes them instead."""
    import build_horizon as bh
    import shutil
    a = a or _args()
    bh.CACHE = kr.CACHE
    if a.horizon_out:
        out = Path(a.horizon_out); out.mkdir(parents=True, exist_ok=True)
        if not (out/'index.json').exists(): shutil.copy(bh.OUT/'index.json', out/'index.json')
        bh.OUT = out
    axes, clip = scenery_axes(a.upto)
    if clip is not None:
        from shapely.geometry import Point
        axes = [(n, np.array([q for q in p if clip.contains(Point(q))])) for n, p in axes]
        axes = [(n, p) for n, p in axes if len(p)]
    line = np.concatenate([p[::20] for _, p in axes])
    dem = bh.Srtm()
    lo = line.min(0) - bh.REACH; hi = line.max(0) + bh.REACH
    index = json.loads((bh.OUT/'index.json').read_text(encoding='utf-8'))
    # Line A's own tiles stand under `with_lines.dindigul_line`: the game draws them only with
    # the line built (game/geographic_horizon.gd), so the switch off keeps today's horizon.
    gated = index.setdefault('with_lines', {}).setdefault(SWITCH, [])
    have = {tuple(t) for t in index['tiles']} | {tuple(t) for ts in index['with_lines'].values() for t in ts}; new = []
    for tx in range(math.floor(lo[0]/bh.TILE), math.floor(hi[0]/bh.TILE)+1):
        for tz in range(math.floor(lo[1]/bh.TILE), math.floor(hi[1]/bh.TILE)+1):
            if (tx, tz) in have: continue
            centre = np.array([(tx+.5)*bh.TILE, (tz+.5)*bh.TILE])
            if np.min(np.linalg.norm(line-centre, axis=1)) > bh.REACH+bh.TILE*.71: continue
            zz, xx = np.meshgrid(np.arange(bh.N)*bh.STEP+tz*bh.TILE, np.arange(bh.N)*bh.STEP+tx*bh.TILE, indexing='ij')
            samples = [dem.sample(xx+dx, zz+dz) for dx, dz in [(0, 0), (48, 48), (-48, 48), (48, -48), (-48, -48)]]
            h = np.min(samples, axis=0); sea = np.all([s_ == 0 for s_ in samples], axis=0)
            v = np.rint(h*10).clip(-32767, 32767).astype('<i2'); v[sea] = bh.SEA
            (bh.OUT/f'{tx}_{tz}.bin').write_bytes(b'KHZN'+v.tobytes())
            new.append([tx, tz])
    gated.extend(new)
    (bh.OUT/'index.json').write_text(json.dumps(index, indent=1)+'\n')
    print('HORIZON', len(new), 'new horizon tiles', flush=True)


def scenery_check(a=None):
    """The checks the game's loader and the Palakkad line's tests make of a scenery root:
    index fields; every tile file present and well formed (origin, a 4096-byte mask, local
    features); every elevation file 4 + 129*129*2 bytes; and no hole: every 512 m key within
    1,150 m and every 4096 m key within 2.6 km of any axis has a tile in this root or another."""
    import base64
    from shapely.geometry import LineString
    a = a or _args(); root = Path(a.root)
    index = read(root/'index.json'); problems = []
    for field in ('scenery_tiles', 'elevation_tiles', 'feature_counts', 'attribution', 'source'):
        if field not in index: problems.append(f'index lacks {field}')
    for tx, tz in index.get('scenery_tiles', []):
        p = root/'tiles'/f'{tx}_{tz}.json'
        if not p.exists(): problems.append(f'missing tile {p.name}'); continue
        t = read(p)
        if t.get('origin') != [tx*512, tz*512] or len(base64.b64decode(t['mask'])) != 4096: problems.append(f'bad tile {p.name}')
    for tx, tz in index.get('elevation_tiles', []):
        p = root/'elevation'/f'{tx}_{tz}.bin'
        if not p.exists() or p.stat().st_size != 4+129*129*2 or p.read_bytes()[:4] != b'KDEM': problems.append(f'bad elevation {p.name}')
    mine = {tuple(k) for k in index.get('scenery_tiles', [])}
    coast = {tuple(k) for k in read(REPLACES[1]).get(REPLACES[2], [])}
    elev = {tuple(k) for k in index.get('elevation_tiles', [])}
    axes, clip = scenery_axes(a.upto)
    holes_t = set(); holes_e = set()
    from shapely.geometry import Point
    for name, pts in axes:
        for q in pts[::20]:
            if clip is not None and not clip.buffer(-3000).contains(Point(q)): continue
            for dx in (-1150, 0, 1150):
                for dz in (-1150, 0, 1150):
                    k = (math.floor((q[0]+dx)/512), math.floor((q[1]+dz)/512))
                    if k not in mine and k not in coast: holes_t.add(k)
            for dx in (-2600, 0, 2600):
                for dz in (-2600, 0, 2600):
                    k = (math.floor((q[0]+dx)/4096), math.floor((q[1]+dz)/4096))
                    if k not in elev and not any((d/'elevation'/f'{k[0]}_{k[1]}.bin').exists() for d in OTHER_ROOTS): holes_e.add(k)
    if holes_t: problems.append(f'{len(holes_t)} scenery tile keys within 1,150 m of an axis have no tile: {sorted(holes_t)[:6]}')
    if holes_e: problems.append(f'{len(holes_e)} elevation keys within 2.6 km of an axis have no tile: {sorted(holes_e)[:6]}')
    print('\n'.join(problems) or f"OK: {len(mine)} scenery tiles, {len(elev)} elevation tiles, no holes", flush=True)
    return problems


BORDER = ROOT/'data/terrain/tamil_nadu.json'
# The map's reach (lon, lat): the coast, the Palakkad Gap and line A with its stubs, and some.
BORDER_BOX = (75.4, 7.9, 78.6, 11.9)


def border(a=None):
    """Tamil Nadu as OSM maps it (the admin_level=4 boundary relation), clipped to the map's
    reach and simplified to 30 m, in game x/z: data/terrain/tamil_nadu.json, for
    game/scenery_regions.gd's Tamil Nadu look with line A built (docs/extension-plan.md)."""
    import osmium
    from shapely.geometry import box, mapping, shape, MultiPolygon, Polygon
    from shapely.ops import transform
    factory = osmium.geom.GeoJSONFactory()
    found = []
    processor = osmium.FileProcessor(str(kr.PBF)).with_locations().with_areas(osmium.filter.KeyFilter('boundary'))
    processor.with_filter(osmium.filter.KeyFilter('boundary'))
    for obj in processor:
        if not obj.is_area(): continue
        t = dict(obj.tags)
        if t.get('boundary') != 'administrative' or t.get('admin_level') != '4': continue
        if 'Tamil Nadu' not in (t.get('name:en', ''), t.get('name', '')): continue
        try: found.append(shape(json.loads(factory.create_multipolygon(obj))))
        except (RuntimeError, ValueError): continue
    assert found, 'no Tamil Nadu boundary in the extract'
    geom = found[0]
    for g in found[1:]: geom = geom.union(g)
    clipped = geom.intersection(box(*BORDER_BOX))
    def project(x, y, z=None):
        p, q = kr.PROJECT.transform(x, y)
        return np.asarray(p)-kr.ORIGIN[0], kr.ORIGIN[1]-np.asarray(q)
    local = transform(project, clipped).simplify(30.0, preserve_topology=True)
    polys = list(local.geoms) if local.geom_type == 'MultiPolygon' else [local]
    rings = [[[round(x, 1), round(z, 1)] for x, z in p.exterior.coords] for p in polys if p.area > 1e6]
    holes = [[[round(x, 1), round(z, 1)] for x, z in h.coords] for p in polys if p.area > 1e6 for h in p.interiors]
    kr.write_json(BORDER, dict(source=kr.PBF.name, attribution='Map data © OpenStreetMap contributors, ODbL 1.0',
        what='Tamil Nadu (OSM boundary=administrative, admin_level=4), clipped to lon %.1f-%.1f, lat %.1f-%.1f, simplified to 30 m; game x/z metres' % (BORDER_BOX[0], BORDER_BOX[2], BORDER_BOX[1], BORDER_BOX[3]),
        rings=rings, holes=holes))
    print('BORDER', len(rings), 'rings,', sum(len(r) for r in rings), 'points;', len(holes), 'holes', flush=True)


if __name__ == '__main__':
    step = sys.argv[1] if len(sys.argv) > 1 else ''
    steps = {'extract': extract, 'survey': survey, 'plan': plan, 'check': check_file, 'terrain': terrain, 'features': features,
             'tiles': tiles, 'index': index, 'horizon': horizon, 'scenery-check': scenery_check, 'border': border}
    if step not in steps: sys.exit('step: ' + ', '.join(steps))
    steps[step]()
