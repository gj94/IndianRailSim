"""Shoranur Jn - Palakkad Jn - Coimbatore Jn: the Palakkad line (slot 2, switch `palakkad_line`).

Built from the mapped track (OSM, Geofabrik Southern Zone 1 October 2026) and SRTM GL1.
The line has its own chainage axis, 0 at the junction point east of Shoranur where the
mapped Palakkad leg leaves the Thrissur line. Through the Walayar ghat the two running
lines are single lines on their own alignments (NGT committee report: line A 1861 and
line B 1974); the main axis follows line A and each stretch of line B is a `split` with
its own axis (slots 7-9).

Outputs:
  data/routes/kerala_coast/lines/palakkad.json   railway-defining data (sealed with the day)
  data/routes/kerala_palakkad/{elevation,tiles,index.json}   scenery only
Steps: extract, plan, terrain, features, tiles.
  extract   reads the PBF once for railway/public_transport objects the shared rail
            extract lacks (Coimbatore's stop positions, untagged platforms) -> .local/palakkad
  plan      alignment, junction, stations, operations, sections, splits, bridges, curves,
            gradients, speed zones -> lines/palakkad.json (with a self-check)
  terrain   SRTM elevation tiles for the corridor (11 km each side)
  features  OSM land cover, water, roads, buildings over the corridor (both ghat lines and,
            near Shoranur, the coast corridors too) -> .local/palakkad/features.json
  tiles     512 m scenery tiles -> data/routes/kerala_palakkad
Needs KERALA_ROUTE_CACHE (the main checkout's .local/kerala-route) and a 64-bit Python 3.12.
"""
from __future__ import annotations
import argparse, heapq, json, math, os, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import kerala_route as kr
import kottayam_line as kl
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter1d, percentile_filter, median_filter
from shapely.geometry import LineString, Point, box
from shapely.prepared import prep

if hasattr(sys.stdout, 'reconfigure'): sys.stdout.reconfigure(encoding='utf-8')
kr.PBF = kr.CACHE/'southern-zone-261001.osm.pbf'
COAST = ROOT/'data/routes/kerala_coast'
LINE = COAST/'lines/palakkad.json'
SCENERY = ROOT/'data/routes/kerala_palakkad'
WORK = ROOT/'.local/palakkad'
RAILS = Path(os.environ.get('PALAKKAD_RAILS', kr.CACHE.parent/'rest/rails.json'))
BBOX = (75.55, 9.85, 77.10, 11.45)
SLOT = 2
SLOT_BASE = 400000*SLOT
SPACING = 5.3
GRADE_CAP = 0.0125
# The ghat (IRFCA, Walayar ghat section): line A has a ruling gradient of 1 in 65
# with 1 in 50 at one point; line B 1 in 100 (Walayar-Palakkad). The SRTM profile
# is limited to 1 in 65 on A between Kanjikode and Madukkarai, to 1 in 100 on the
# B leg Kanjikode-Walayar and 1 in 80 on the other B legs.
GRADE_CAP_A = 1/65
GRADE_CAP_B = {7: 1/100, 8: 1/80, 9: 1/80}
# Track beyond Coimbatore Jn's platforms (towards Coimbatore North) for its north throat and the portal.
BEYOND = 3000.0
# code: (name, IRI km from SRR, platforms (research), state, IR chainage (NGT) or None)
STATIONS = {
    'MNUR': ('Mannanur', 5.9, 2, 'KL', None), 'OTP': ('Ottappalam', 12.9, 2, 'KL', None),
    'LDY': ('Lakkiti', 20.4, 2, 'KL', None), 'MNY': ('Mankara', 28.2, 2, 'KL', None),
    'PLL': ('Parli', 35.6, 2, 'KL', None), 'PGT': ('Palakkad Junction', 44.2, 5, 'KL', 534.47),
    'KJKD': ('Kanjikode', 57.8, 2, 'KL', 520.83), 'WRA': ('Walayar', 70.2, 2, 'KL', 509.59),
    'ETMD': ('Ettimadai', 78.9, 2, 'TN', 500.52), 'MDKI': ('Madukkarai', 84.1, 3, 'TN', 495.58),
    'PTJ': ('Podanur Junction', 94.0, 5, 'TN', None), 'CBE': ('Coimbatore Junction', 99.9, 6, 'TN', None)}
CLASS = {'PGT': 'large', 'PTJ': 'large', 'CBE': 'large'}
# Malayalam from OSM name:ml (Kerala); Tamil from Wikipedia titles (docs/palakkad-line.md).
LOCAL = {'ETMD': 'எட்டிமடை', 'MDKI': 'மதுக்கரை', 'PTJ': 'போத்தனூர் சந்திப்பு', 'CBE': 'கோயம்புத்தூர் சந்திப்பு',
    'PGT': 'പാലക്കാട് ജംഗ്ഷൻ', 'WRA': 'വാളയാർ'}
# Hindi: PGT, ETMD, CBE from Wikipedia titles; the rest are drafts to check against boards.
HINDI = {'MNUR': 'मन्नानूर', 'OTP': 'ओट्टपालम', 'LDY': 'लक्किडी', 'MNY': 'मंकरा', 'PLL': 'परली',
    'PGT': 'पालक्काड़ जंक्शन', 'KJKD': 'कंजिकोड', 'WRA': 'वालयार', 'ETMD': 'एट्टिमडै', 'MDKI': 'मदुक्करै',
    'PTJ': 'पोदनूर जंक्शन', 'CBE': 'कोयम्बतूर जंक्शन'}
HINDI_SOURCED = {'PGT', 'ETMD', 'CBE'}
# Coimbatore Jn has no station node or area in the 1 October extract: its
# stop_position nodes (local_ref 1 and 2) stand for it.
CBE_STOPS = (13326713960, 13326713961)
# A 2.7 km way north of Podanur tagged bridge=yes: the line runs on an embankment
# between Ukkadam and Valankulam tanks there, not a 2.7 km viaduct. Not a bridge.
SUSPECT_SPANS = {66068609: 'OSM tags this 2.7 km way bridge=yes; it is the embankment past the Coimbatore tanks (not a viaduct). Left out of bridges.'}
GHAT = [('KJKD', 'WRA', 7), ('WRA', 'ETMD', 8), ('ETMD', 'MDKI', 9)]
# Station crossovers (the game's `crossovers`: the ends with Down-Up crossovers;
# default both). At Walayar lines A and B pass the station 25.8 m apart and line B
# curves in and out within about 250 m of it: the game's crossovers between them
# (336 m diagonals, out to 1.24 km from the station) would hold line B on line A's
# axis for over a kilometre each side. The twin single lines are worked one way
# each, so Walayar has none; Kanjikode has them only at its west (Palakkad) end,
# where the line is still an ordinary double line.
CROSSOVERS = {'WRA': [], 'KJKD': ['L']}
# A split leg leaves and rejoins the main axis outside the station throats (the
# game's arithmetic, Kerala._station/_crossovers): this far beyond the outer node.
SPLIT_MARGIN = 100.0
# Tightest radius of the reconstructed piece where a leg is eased from its station's
# throat onto the mapped line B (250 m: 65 km/h, the ghat's day limit).
BLEND_RADIUS = 250.0
ATTRIBUTION = 'Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.'


def read(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def extract():
    """Railway and public_transport objects in the line's box that rails.json lacks."""
    import osmium
    box_ = (76.2, 10.6, 77.1, 11.1)
    inside = lambda lo, la: box_[0] <= lo <= box_[2] and box_[1] <= la <= box_[3]
    nodes, ways = [], []
    class Handler(osmium.SimpleHandler):
        def node(self, n):
            t = dict(n.tags)
            if t and n.location.valid() and inside(n.location.lon, n.location.lat):
                nodes.append(dict(id=n.id, tags=t, ll=[n.location.lon, n.location.lat], point=kr.xy(n.location.lon, n.location.lat)))
        def way(self, w):
            t = dict(w.tags)
            try: ll = [[n.lon, n.lat] for n in w.nodes]
            except Exception: return
            if any(inside(*p) for p in ll):
                ways.append(dict(id=w.id, tags=t, nodes=[n.ref for n in w.nodes], ll=ll, points=[kr.xy(*p) for p in ll]))
    Handler().apply_file(str(kr.PBF), locations=True, idx='flex_mem', filters=[osmium.filter.KeyFilter('railway', 'public_transport')])
    kr.write_json(WORK/'rail_extra.json', dict(source=kr.PBF.name, nodes=nodes, ways=ways))
    print(len(nodes), 'nodes;', len(ways), 'ways')


# ---------------------------------------------------------------- geometry helpers

def resample(pts, step=5.0):
    pts = np.asarray(pts, dtype=float)
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    keep = np.r_[True, np.diff(cum) > 1e-6]; pts = pts[keep]; cum = cum[keep]
    s = np.r_[np.arange(0, cum[-1], step), cum[-1]]
    return np.stack([np.interp(s, cum, pts[:, i]) for i in range(2)], axis=1)


def chain_of(pts):
    return np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]


def normals(pts):
    t = np.gradient(pts, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1)[:, None], 1e-9)
    return t, np.stack([-t[:, 1], t[:, 0]], axis=1)  # right of travel (game x right, z south)


def radii(pts, half=12):
    """Signed radius over a 2*half-sample chord (positive: curving right)."""
    n = len(pts); r = np.full(n, np.inf)
    for i in range(half, n-half):
        a, b, c = pts[i-half], pts[i], pts[i+half]
        cross = (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
        if abs(cross) < 1e-9: continue
        r[i] = math.dist(a, b)*math.dist(b, c)*math.dist(c, a)/(2*cross)
    return r


def rail_profile(pts, dem, cap=GRADE_CAP, window=81, sigma=45, pins=()):
    """SRTM-derived rail heights: 25th percentile (canopy), smoothed, grade-limited.
    pins: (index, height) held exactly, blended over 600 m."""
    ground = dem.sample(pts[:, 0], pts[:, 1])
    rail = gaussian_filter1d(percentile_filter(ground, 25, size=window), sigma, mode='nearest') + 1.2
    chain = chain_of(pts)
    for i, y in pins:
        d = np.abs(chain-chain[i]); w = np.clip(1-d/600, 0, 1); w = w*w*(3-2*w)
        rail = rail*(1-w) + y*w
    cap = np.broadcast_to(np.asarray(cap, dtype=float), (len(pts),))
    step = cap[1:]*np.maximum(np.diff(chain), 1e-6)
    for _ in range(3):
        for i in range(1, len(rail)): rail[i] = min(rail[i], rail[i-1]+step[i-1])
        for i in range(len(rail)-2, -1, -1): rail[i] = min(rail[i], rail[i+1]+step[i])
        for i, y in pins: rail[i] = y
    return rail, ground


class Rails:
    """The mapped railway: a graph of running (and penalised service) tracks."""
    def __init__(self):
        self.data = read(RAILS)
        extra_path = WORK/'rail_extra.json'
        self.extra = read(extra_path) if extra_path.exists() else dict(nodes=[], ways=[])
        self.graph = defaultdict(list); self.points = {}; self.segments = {}; main = set()
        for w in self.data['ways']:
            t = w['tags']
            if t.get('railway') != 'rail' or t.get('gauge', '1676') != '1676': continue
            penalty = 5.0 if t.get('service') else 1.0
            for node, p in zip(w['nodes'], w['points']):
                self.points[node] = p
                if penalty == 1: main.add(node)
            for a, b in zip(w['nodes'], w['nodes'][1:]):
                d = math.dist(self.points[a], self.points[b])
                self.graph[a].append((b, d*penalty)); self.graph[b].append((a, d*penalty))
                self.segments[min(a, b), max(a, b)] = w
        self.ids = sorted(main); self.tree = cKDTree([self.points[n] for n in self.ids])

    def station(self, ref):
        if ref == 'CBE':
            stops = [n for n in self.extra['nodes'] if n['id'] in CBE_STOPS]
            assert stops, 'run the extract step first (Coimbatore stop positions)'
            p = np.mean([s['point'] for s in stops], axis=0).tolist()
            ll = np.mean([s['ll'] for s in stops], axis=0).tolist()
            return dict(id=stops[0]['id'], tags=dict(name='Coimbatore Junction', ref='CBE'), lon=ll[0], lat=ll[1], point=p)
        choices = [s for s in self.data['stations'] if s['tags'].get('ref') == ref and s['tags'].get('station') != 'subway']
        assert len(choices) == 1, (ref, choices)
        return choices[0]

    def nearest(self, p):
        return self.ids[self.tree.query(p)[1]]

    def turn_ok(self, u, v, x):
        P = self.points
        a1 = (P[v][0]-P[u][0], P[v][1]-P[u][1]); a2 = (P[x][0]-P[v][0], P[x][1]-P[v][1])
        den = math.hypot(*a1)*math.hypot(*a2)
        return den == 0 or (a1[0]*a2[0]+a1[1]*a2[1])/den >= .5

    def search(self, first, accept, avoid=frozenset(), factor=1.0):
        queue = [(0, first)]; distances = {first: 0}; previous = {}; goal = None
        while queue:
            d, state = heapq.heappop(queue)
            if accept(state, d): goal = state; break
            if d > distances[state]: continue
            for nxt, cost in self.graph[state[1]]:
                if state[0] is not None and not self.turn_ok(state[0], state[1], nxt): cost += 5000.0
                if (min(state[1], nxt), max(state[1], nxt)) in avoid: cost *= factor
                following = (state[1], nxt)
                if d+cost < distances.get(following, float('inf')):
                    distances[following] = d+cost; previous[following] = state; heapq.heappush(queue, (d+cost, following))
        if goal is None: raise ValueError('Disconnected OSM railway')
        part = []
        while goal != first: part.append(goal[1]); goal = previous[goal]
        part.reverse()
        return part

    def route(self, anchors, avoid=frozenset(), factor=1.0):
        """Through station points in order. Each goal is any running-track node
        within reach of the station point (not one node: a station's nearest node
        may be on the other running line, reached only by doubling back)."""
        path = [self.nearest(anchors[0])]
        for p in anchors[1:]:
            reach = self.tree.query(p)[0] + 40.0
            main = set(self.ids[i] for i in self.tree.query_ball_point(p, reach))
            part = self.search((path[-2] if len(path) > 1 else None, path[-1]), lambda st, d: st[1] in main, avoid, factor)
            path.extend(part)
        return path

    def trace(self, start, heading, stop, limit=40000.0, target=None):
        """Follow one running track straight on from `start` (a node) in `heading`
        until `stop(point)`: at each node take the straightest running continuation
        (of near-equally straight ones, the one nearer `target`: at a junction)."""
        P = self.points
        nb = [m for m, c in self.graph[start] if c == math.dist(P[start], P[m])]
        nxt = max(nb, key=lambda m: np.dot(np.subtract(P[m], P[start]), heading)/max(1e-9, math.dist(P[m], P[start])))
        path = [start, nxt]; length = math.dist(P[start], P[nxt])
        while length < limit and not stop(P[path[-1]]):
            u, v = path[-2], path[-1]; h = np.subtract(P[v], P[u]); h /= np.linalg.norm(h)
            options = []
            for m, c in self.graph[v]:
                if m == u or c != math.dist(P[v], P[m]): continue  # running track only
                g = np.subtract(P[m], P[v]); n = np.linalg.norm(g)
                if n == 0: continue
                options.append((float(np.dot(h, g)/n), m))
            if not options: break
            best = max(options)
            if target is not None:
                near = [o for o in options if o[0] >= best[0]-.03]
                best = min(near, key=lambda o: math.dist(P[o[1]], target))
            if best[0] < .7: break
            path.append(best[1]); length += math.dist(P[v], P[best[1]])
        return path

    def ways_on(self, path):
        out = []
        for a, b in zip(path, path[1:]):
            w = self.segments[min(a, b), max(a, b)]['id']
            if not out or out[-1] != w: out.append(w)
        return out


# ---------------------------------------------------------------- the plan

# The junction point: the mapped node where Shoranur's two east-end tracks have
# converged into the single Palakkad leg (OSM way 827738579 starts here), about
# 740 m along the track from the station node. West of it is Shoranur yard (the
# shoranur engineer's); the Thrissur line has curved away south 100-150 m before.
JUNCTION_NODE = 5996987806
# The real Shoranur end (docs/shoranur-junction.md, "As built"): the east split where
# the Palakkad leg leaves the Thrissur leg, the leg's mapped nodes to the east
# junction E (A cabin) on the double line's north track, the crossover east of E.
SPLIT_NODE = 5996298187
E_NODE = 5996297904
LEG_NODES = (SPLIT_NODE, JUNCTION_NODE, 5996297905, E_NODE)
A_XOVER_WAY = 514576194
# B cabin: the Thrissur leg meets the west Bharathapuzha bridge track; the east
# track; the bridge ends; the crossover south of the bridges.
B_NODE = 571782439
B_EAST_NODES = (3842161530, 3842160194)
B_XOVER_WAY = 380928876
# Shoranur's east end with the Palakkad line: fan 440 m from the station, a 100 m
# lead to the single line, the split (the junction's joint) on it; the junction
# point LEAD_P m along the leg beyond the split.
SRR_FAN_R = 440.0
SRR_LEAD_R = 100.0
LEAD_P = 40.0
CABIN_ROADS = 520.0
# Ways of the B-cabin chord's double line (it continues east as the Palakkad
# line's double track): the single leg meets it at the chord junction.
CHORD_WAYS = (380921196, 380920566)
# Per-station identification of the two running lines by OSM way id where the
# automatic rule (U nearest the axis, D the running track nearest -5 m) is wrong.
RUNNING = {
    'OTP': dict(D=1550619380, U=1550619382),
    # Podanur: the Coimbatore line's pair is the west road and the road 24 m east
    # of it (a wide island between); the third road east is the Irugur bypass.
    # This choice only lays the axis (on the middle road). The roads' lanes are
    # corrected afterwards by tools/maps/palakkad_stations.py (6 December 2026): the
    # Down main is the middle road, the Up main the east road, the west road (the
    # Pollachi line's) a loop. Run it after `plan`.
    'PTJ': dict(D=550735697, U=949367648),
    # Coimbatore: the west main (coaching yard beyond it) and the main 9 m east.
    'CBE': dict(D=134498436, U=415419930),
}


class Transect:
    """Cross-sections of the mapped railway at right angles to an axis."""
    def __init__(self, rails, axis):
        from shapely.strtree import STRtree
        from shapely.geometry import Polygon
        self.axis = axis; self.line = LineString(axis); self.chain = chain_of(axis)
        self.ways = [w for w in rails.data['ways'] if w['tags'].get('railway') == 'rail']
        self.geoms = [LineString(w['points']) for w in self.ways]; self.tree = STRtree(self.geoms)
        plats = [w for w in rails.data['ways'] if w['tags'].get('railway') == 'platform']
        seen = {w['id'] for w in plats}
        plats += [w for w in rails.extra['ways'] if w['tags'].get('public_transport') == 'platform' and w['id'] not in seen and len(w['points']) > 1]
        self.plats = plats
        self.pgeoms = [Polygon(w['points']) if w['points'][0] == w['points'][-1] and len(w['points']) > 3 else LineString(w['points']) for w in plats]
        self.ptree = STRtree(self.pgeoms)

    def frame(self, s):
        p = np.array(self.line.interpolate(s).coords[0])
        a = np.array(self.line.interpolate(max(0, s-10)).coords[0]); b = np.array(self.line.interpolate(min(self.line.length, s+10)).coords[0])
        t = (b-a)/np.linalg.norm(b-a)
        return p, t, np.array([-t[1], t[0]])

    def __call__(self, s, half=120.0):
        p, t, n = self.frame(s)
        cut = LineString([p-n*half, p+n*half]); tracks = []
        for i in self.tree.query(cut, predicate='intersects'):
            g = self.geoms[i].intersection(cut)
            for q in getattr(g, 'geoms', [g]):
                if q.geom_type != 'Point': continue
                w = self.ways[i]; g2 = self.geoms[i]; along = g2.project(q)
                d = np.subtract(g2.interpolate(min(g2.length, along+5)).coords[0], g2.interpolate(max(0, along-5)).coords[0])
                parallel = abs(float(np.dot(d/max(np.linalg.norm(d), 1e-9), t)))
                tracks.append(dict(offset=round(float(np.dot(np.array(q.coords[0])-p, n)), 2), way=w['id'],
                    service=w['tags'].get('service', 'main'), parallel=round(parallel, 3), usage=w['tags'].get('usage', '')))
        platforms = []
        for i in self.ptree.query(cut, predicate='intersects'):
            g = self.pgeoms[i].intersection(cut)
            offs = [float(np.dot(np.array(c)-p, n)) for q in getattr(g, 'geoms', [g]) for c in getattr(q, 'coords', [])]
            if offs: platforms.append(dict(lo=round(min(offs), 2), hi=round(max(offs), 2), way=self.plats[i]['id']))
        return sorted(tracks, key=lambda r: r['offset']), sorted(platforms, key=lambda r: r['lo'])


def u_shift(rails, axis, zones):
    """Lateral shift that puts the axis on the right-hand running line (the game's
    U line; D runs on the left) wherever the mapped line is double. Measured
    outside station zones, interpolated through them."""
    T = Transect(rails, axis); chain = T.chain
    shift = np.full(len(axis), np.nan)
    for i in range(0, len(axis), 4):
        s = chain[i]
        if any(lo <= s <= hi for lo, hi in zones): continue
        tracks, _ = T(s, 12.0)
        here = [r for r in tracks if abs(r['offset']) < 1.6 and r['service'] == 'main']
        others = [r for r in tracks if r['service'] == 'main' and 3.2 < abs(r['offset']) < 8.0 and r['parallel'] > .97]
        if not here: continue
        right = [r['offset'] for r in others if r['offset'] > 0]; left = [r['offset'] for r in others if r['offset'] < 0]
        shift[i] = min(right) if right and not left else 0.0
    idx = np.where(~np.isnan(shift))[0]
    full = np.interp(np.arange(len(axis)), idx, shift[idx])
    full = median_filter(full, size=61, mode='nearest')
    return gaussian_filter1d(full, 12, mode='nearest')


def apply_shift(axis, shift):
    _, n = normals(axis)
    return axis + n*shift[:, None]


def spans_on(rails, path, line, base_sign=1.0):
    P = rails.points; spans = []
    for a, b in zip(path, path[1:]):
        w = rails.segments[min(a, b), max(a, b)]
        if not (w['tags'].get('bridge') or w['tags'].get('tunnel')) or w['id'] in SUSPECT_SPANS: continue
        pa = Point(P[a]); pb = Point(P[b])
        if line.distance(pa) > 30 or line.distance(pb) > 30: continue
        lo, hi = sorted([line.project(pa), line.project(pb)])
        if spans and spans[-1]['osm_id'] == w['id']:
            spans[-1]['start'] = round(min(lo, spans[-1]['start']), 3); spans[-1]['end'] = round(max(hi, spans[-1]['end']), 3)
        else:
            spans.append(dict(start=round(lo, 3), end=round(hi, 3), osm_id=w['id'], tags={k: v for k, v in w['tags'].items() if k in ('bridge', 'tunnel', 'layer', 'name', 'bridge:structure', 'embankment', 'cutting')}))
    spans.sort(key=lambda sp: sp['start'])
    bridges = []
    for sp in spans:
        if sp['tags'].get('bridge') and sp['tags'].get('bridge') != 'no':
            br = dict(start=round(sp['start']-6, 3), end=round(sp['end']+6, 3), mapped_bridge=True, sources=[str(sp['osm_id'])], water_height=None)
            if bridges and br['start'] <= bridges[-1]['end']:
                bridges[-1]['end'] = max(bridges[-1]['end'], br['end']); bridges[-1]['sources'] += br['sources']
            else: bridges.append(br)
    return spans, bridges


def curves(pts, chain, line_speed):
    """Curves (|R| < 1500 m) with their tightest radius and the speed the IR formula
    V = 0.27 sqrt((Ca+Cd) R) allows with 165 mm cant and 75 mm deficiency."""
    r = radii(pts); out = []; inside = np.abs(r) < 1500; i = 0
    while i < len(r):
        if not inside[i]: i += 1; continue
        j = i
        while j < len(r) and inside[j]: j += 1
        if chain[j-1]-chain[i] >= 40:
            k = i + int(np.argmin(np.abs(r[i:j])))
            radius = float(abs(r[k])); v = min(line_speed, 5*math.floor(0.27*math.sqrt(240*radius)/5))
            out.append(dict(start=round(float(chain[i]), 1), end=round(float(chain[j-1]), 1), min_radius_m=round(radius), hand='right' if r[k] > 0 else 'left', speed_kmh=int(v)))
        i = j
    return out


def gradients(rail, chain, step=500.0):
    out = []; s = 0.0
    while s < chain[-1]-1:
        e = min(chain[-1], s+step)
        y0 = float(np.interp(s, chain, rail)); y1 = float(np.interp(e, chain, rail))
        g = (y1-y0)/(e-s)
        out.append(dict(start=round(s, 1), end=round(e, 1), grade_permille=round(1000*g, 2), one_in=round(1/abs(g)) if abs(g) > 1e-5 else None))
        s = e
    return out


def coast_axis():
    """The coast line's axis north of Ernakulam (kozhikode.json), coast chainage."""
    k = read(COAST/'lines/kozhikode.json')
    pts = np.asarray(k['alignment'], dtype=float)[:, [0, 2]]
    return pts, np.asarray(k['chainage'], dtype=float)


def on_axis(pts, chain, q):
    """(chainage, signed lateral: + right of increasing chainage) of point q."""
    line = LineString(pts); d = line.project(Point(q)); s = float(np.interp(d, chain_of(pts), chain))
    p = np.array(line.interpolate(d).coords[0]); a = np.array(line.interpolate(max(0, d-3)).coords[0]); b = np.array(line.interpolate(d+3).coords[0])
    t = (b-a)/np.linalg.norm(b-a); n = np.array([-t[1], t[0]])
    return s, float(np.dot(np.subtract(q, p), n)), t


def station_roads(T, code, s, platforms_research, b_ways=(), reach=60):
    """Roads at a station from the mapped cross-section (station_operations.py's
    method): running lines, loops, platform faces; goods lines kept apart."""
    tracks, plats = T(s, 125.0)
    tracks = [t for t in tracks if t['parallel'] > .94]
    dedup = []
    for t in sorted(tracks, key=lambda r: (r['service'] != 'main', abs(r['offset']))):
        if all(abs(t['offset']-o['offset']) > 2.0 for o in dedup): dedup.append(t)
    tracks = sorted(dedup, key=lambda r: r['offset'])
    goods = [t for t in tracks if t['service'] in ('yard', 'spur')]
    usable = [t for t in tracks if t['service'] not in ('yard', 'spur', 'crossover') and abs(t['offset']) <= reach]
    force = RUNNING.get(code, {})
    def pick(lane, cands):
        if lane in force:
            hit = [t for t in usable if t['way'] == force[lane]]
            assert hit, (code, lane, force[lane]); return hit[0]
        return cands[0] if cands else None
    u = pick('U', sorted([t for t in usable if t['service'] == 'main'], key=lambda r: abs(r['offset'])))
    rest = [t for t in usable if t is not u]
    dcands = [t for t in rest if t['service'] == 'main' and (t['way'] in b_ways or -9.0 < t['offset']-u['offset'] < -3.0)]
    d = pick('D', sorted(dcands, key=lambda r: (r['way'] not in b_ways, abs(r['offset']-u['offset']+SPACING))))
    assert d is not None, (code, tracks)
    u0 = u['offset']
    roads = [dict(t, road=0) for t in usable]
    for r in roads:
        r['offset'] = round(r['offset']-u0, 2)
        r['lane'] = 'U' if r['way'] == u['way'] else ('D' if r['way'] == d['way'] else None)
        r['service'] = 'main' if r['lane'] else 'loop'
    dm = next(r for r in roads if r['lane'] == 'D')['offset']
    for r in roads:
        if r['lane'] is None: r['lane'] = 'D' if abs(r['offset']-dm) <= abs(r['offset']) else 'U'
    # Platform faces from mapped platforms (areas or edges).
    faces = defaultdict(set)
    for p in plats:
        lo, hi = p['lo']-u0, p['hi']-u0
        under = [r for r in roads if hi-lo >= .5 and lo < r['offset'] < hi]
        if len(under) == 1:
            # Drawn over a track: the platform of that road, on the side most of it lies, and
            # no face for the road beyond (Nanguneri: 5.3 m apart, no room between).
            faces[under[0]['way']].add((1 if (lo+hi)/2 > under[0]['offset'] else -1, p['way'])); continue
        for r in roads:
            if hi-lo < .5:
                if abs(r['offset']-lo) < 4.2 and not any(abs(o['offset']-lo) < abs(r['offset']-lo) for o in roads): faces[r['way']].add((1 if lo > r['offset'] else -1, p['way']))
            else:
                if .8 < lo-r['offset'] < 4.2: faces[r['way']].add((1, p['way']))
                if .8 < r['offset']-hi < 4.2: faces[r['way']].add((-1, p['way']))
    mapped_faces = sum(len(v) for v in faces.values())
    for r in roads:
        r['platform_sides'] = sorted({f[0] for f in faces[r['way']]})
        r['platform_osm'] = sorted({f[1] for f in faces[r['way']]})
        r['evidence'] = f"OSM way {r['way']} ({r['service'] if r['lane'] and r['service'] == 'main' else 'loop'}; mapped service={next(t['service'] for t in usable if t['way'] == r['way'])})" + (f"; platform OSM {r['platform_osm']}" if r['platform_osm'] else '')
    reconstructed = []
    if mapped_faces < platforms_research:
        # Reconstruct the missing faces: outer loops facing outwards first (the
        # pattern the mapped stations of this line show: Lakkiti, Ottappalam), then
        # the running lines facing outwards.
        need = platforms_research - mapped_faces
        loops = sorted([r for r in roads if r['service'] == 'loop' and not r['platform_sides']], key=lambda r: -abs(r['offset']-dm/2))
        mains = sorted([r for r in roads if r['service'] == 'main' and not r['platform_sides']], key=lambda r: r['lane'])
        for r in loops + mains:
            if need <= 0: break
            others = [o['offset'] for o in roads if o is not r]
            room = {sd: not any(0 < (o-r['offset'])*sd < 6.1 for o in others) for sd in (-1, 1)}
            if not (room[-1] or room[1]): continue  # no room for a platform beside this road
            side = -1 if r['offset'] < dm/2 else 1
            if not room[side]: side = -side
            r['platform_sides'] = [side]; r['evidence'] += '; platform face reconstructed (not mapped in OSM)'
            reconstructed.append(r['way']); need -= 1
        # Still short of the research: a second face on a road that has room on its
        # other side too (an island between it and the next road; Coimbatore).
        for r in sorted(roads, key=lambda r: -abs(r['offset'])):
            if need <= 0: break
            if len(r['platform_sides']) != 1: continue
            other = -r['platform_sides'][0]
            gap = min([abs(o['offset']-r['offset']) for o in roads if o is not r and (o['offset']-r['offset'])*other > 0], default=99.0)
            beside = [o for o in roads if o is not r and (o['offset']-r['offset'])*other > 0 and abs(o['offset']-r['offset']) == gap]
            # An island wide enough for both faces (two 3.43 m faces and 4.1 m clear).
            if gap < 2*3.43+4.1 or (beside and -other in beside[0]['platform_sides'] and gap < 2*3.43+4.1): continue
            r['platform_sides'] = sorted(r['platform_sides']+[other]); r['evidence'] += '; second face reconstructed (island, research platform count)'
            reconstructed.append(r['way']); need -= 1
    if mapped_faces:
        # Roads beyond the outermost platform road (none faced) are sidings or
        # stabling (Palakkad's MEMU shed side): goods_lines, not station roads.
        faced = [r['offset'] for r in roads if r['platform_sides']]
        lo_f, hi_f = min(faced), max(faced)
        for r in [r for r in roads if r['service'] == 'loop' and not r['platform_sides'] and not lo_f <= r['offset'] <= hi_f]:
            roads.remove(r); goods.append(dict(offset=r['offset']+u0, way=r['way'], service='siding'))
    for r in roads:
        sides = r['platform_sides']
        gaps = []
        for side in sides or [1]:
            nxt = [abs(o['offset']-r['offset']) for o in roads if o is not r and (o['offset']-r['offset'])*side > 0]
            gaps.append(min(nxt, default=20.0))
        # As station_operations.py: a platform never projects over the next road.
        r['platform_width'] = round(min(3.43, max(0.0, min(gaps)-4.1)), 2) if sides else 0.0
    # Game road ids: 1 D main, 2 U main, then loops nearest first.
    roads.sort(key=lambda r: (0 if r['lane'] == 'D' and r['service'] == 'main' else 1 if r['service'] == 'main' else 2, abs(r['offset'])))
    out = []
    for i, r in enumerate(roads):
        road = dict(offset=r['offset'], road=i+1, lane=r['lane'], service=r['service'], osm_way=r['way'],
            platform_side=(r['platform_sides'][0] if len(r['platform_sides']) == 1 else (r['platform_sides'][0] if r['platform_sides'] else 0)),
            platform_width=r['platform_width'], evidence=r['evidence'])
        if len(r['platform_sides']) > 1: road['platform_sides'] = r['platform_sides']
        out.append(road)
    faces_total = sum(max(1, len(r['platform_sides'])) if r['platform_sides'] else 0 for r in roads)
    goods_out = [dict(offset=round(t['offset']-u0, 2), osm_way=t['way'], service=t['service']) for t in goods]
    raw = dict(tracks=[dict(offset=round(t['offset']-u0, 2), way=t['way'], service=t['service']) for t in tracks],
        platforms=[dict(lo=round(p['lo']-u0, 2), hi=round(p['hi']-u0, 2), way=p['way']) for p in plats])
    return out, goods_out, dict(u_shift=round(u0, 2), mapped_faces=mapped_faces, faces=faces_total, reconstructed_faces=reconstructed, transect=raw)


def throat_extent(roads, through, ends):
    """Distance from the station point to the Down line's outermost throat node at each
    end, as Kerala._station/_crossovers build it (yard half 520 m plus the ladders,
    then the crossovers at the ends that have them; a through halt is 500 m)."""
    if through: return dict(L=500.0, R=500.0)
    ladder = 0.0
    for lane in ('D', 'U'):
        rs = [r for r in roads if r['lane'] == lane and not r.get('storage', False)]
        ladder = max(ladder, sum(kl_ladder(rs[j]['offset'], rs[j+1]['offset']) for j in range(max(0, len(rs)-2))))
    half = 520.0+ladder
    span = kl_ladder(roads[0]['offset'], roads[1]['offset'])
    return dict(L=half+(45.0+2*span if 'L' in ends else 0.0), R=half+(45.0+span if 'R' in ends else 0.0))


def kl_ladder(a, b):
    off = abs(b-a)
    return max(100.0, max(off*13.0, math.sqrt(6.0*off*250.0)))


def blend_end(axis, chain, leg, s_new, lateral, backwards=False):
    """Start the leg at chainage s_new of the main axis, `lateral` off it, running along
    the axis (against it when `backwards`), and ease it onto the mapped leg with a
    cubic curve: the nearest join on the leg whose curve keeps to BLEND_RADIUS (else
    the gentlest). Returns (points, info)."""
    line = LineString(axis); cum = chain_of(axis)
    d = float(np.interp(s_new, chain, cum))
    p = np.array(line.interpolate(d).coords[0]); q = np.array(line.interpolate(d+3).coords[0]); o = np.array(line.interpolate(d-3).coords[0])
    t = (q-o)/np.linalg.norm(q-o); n = np.array([-t[1], t[0]])
    p0 = p+n*lateral; t0 = -t if backwards else t
    lc = chain_of(leg)
    best = None
    for k in range(4, len(leg)-4, 4):
        if lc[k] > 4000: break
        qk = leg[k]; tk = leg[k+2]-leg[k-2]; tk /= np.linalg.norm(tk)
        if np.dot(qk-p0, t0) < 0: continue
        dist = float(np.linalg.norm(qk-p0))
        for h in (.25, .33, .42, .5, .6):
            b1 = p0+t0*dist*h; b2 = qk-tk*dist*h
            u = np.linspace(0, 1, max(8, int(dist/5)))[:, None]
            curve = (1-u)**3*p0+3*(1-u)**2*u*b1+3*(1-u)*u**2*b2+u**3*qk
            shape = np.vstack([curve, leg[k+1:k+40]])
            r = np.abs(radii(resample(shape), half=6)); r = r[np.isfinite(r)]
            rmin = float(r.min()) if len(r) else float('inf')
            score = (rmin >= BLEND_RADIUS, -k if rmin >= BLEND_RADIUS else rmin)
            if best is None or score > best[0]: best = (score, k, curve, rmin, h)
        if best and best[0][0] and k > best[1]+200: break
    (_, k, curve, rmin, h) = best
    out = np.vstack([curve, leg[k+1:]])
    shift = float(np.max([LineString(leg).distance(Point(c)) for c in curve]))
    return out, dict(s=round(float(s_new), 1), lateral=round(float(lateral), 2), joins_leg_at_m=round(float(lc[k]), 1),
        reconstructed_m=round(float(chain_of(curve)[-1]), 1), tightest_radius_m=round(rmin), most_off_mapped_m=round(shift, 1),
        why='the mapped line B leaves or rejoins line A inside the station throat the game builds')


def plan():
    WORK.mkdir(parents=True, exist_ok=True)
    R = Rails(); P = R.points
    codes = ['SRR'] + list(STATIONS)
    st = {c: R.station(c) for c in codes}
    path = R.route([st[c]['point'] for c in codes])
    # On beyond Coimbatore Jn towards Coimbatore North, for the north throat and portal.
    cbf = np.array(R.station('CBF')['point'])
    near_cbf = set(R.ids[i] for i in R.tree.query_ball_point(cbf, R.tree.query(cbf)[0]+40))
    path += R.search((path[-2], path[-1]), lambda stt, d: stt[1] in near_cbf)
    assert E_NODE in path, 'the east junction (A cabin) is not on the selected path'
    # The real Shoranur end (docs/shoranur-junction.md): the Palakkad leg leaves the
    # Thrissur leg at the east split (node 5996298187, 598 m from SRR), runs single
    # (OSM 1180723011, 827738579, crossover 635768007) and lands on the double line's
    # north track at the east junction E (node 5996297904, A cabin). The axis starts
    # LEAD_P m along the leg from the split (the junction point; Shoranur's joint is the
    # split itself) and is the mapped track from there.
    leg = [LEG_NODES[0]]
    for n in LEG_NODES[1:]:
        leg += R.search((leg[-2] if len(leg) > 1 else None, leg[-1]), lambda stt, d, n=n: stt[1] == n)
    path = leg + path[path.index(E_NODE)+1:]
    raw = np.array([P[n] for n in path]); rcum = chain_of(raw)
    cpts0, cchain0 = coast_axis()
    srr_coast = next(s['s'] for s in read(COAST/'lines/kozhikode.json')['stations'] if s['code'] == 'SRR')
    split_s, split_lat, _ = on_axis(cpts0, cchain0, P[SPLIT_NODE])
    d_point = LEAD_P
    p_start = np.array(LineString(raw).interpolate(d_point).coords[0])
    k_next = int(np.searchsorted(rcum, d_point+1.0))
    path = path[k_next:]
    raw = np.vstack([p_start[None, :], raw[k_next:]]); rcum = chain_of(raw)
    point_s, point_lat, _ = on_axis(cpts0, cchain0, p_start)
    srr_before = point_s-srr_coast
    cbe_raw = LineString(raw).project(Point(st['CBE']['point']))
    keep = int(np.searchsorted(rcum, cbe_raw+BEYOND)); path = path[:keep+1]; raw = raw[:keep+1]
    linear = resample(raw); lchain = chain_of(linear); lline = LineString(linear)
    chord_node = E_NODE
    s_chord = lline.project(Point(P[E_NODE]))
    print(f'Palakkad leg: split {split_s-srr_coast:.1f} m from SRR (lateral {split_lat:+.1f}), axis start {srr_before:.1f} m (coast lateral {point_lat:+.1f}); E at {s_chord:.1f} m', flush=True)
    at = {c: lline.project(Point(st[c]['point'])) for c in STATIONS}
    # The axis onto the right-hand running line (U): measured on plain double line.
    # West of E the axis runs beside the single leg, so that the game's leg (one
    # block from the junction point to E, its lateral eased from 0 to the north
    # track's by smoothstep, Kerala._plain) lies on the mapped leg and reaches E
    # on the Down (north) line; from E it is the south track (U).
    zones = [(at[c]-700, at[c]+700) for c in STATIONS] + [(at['KJKD'], at['MDKI'])]
    shift = u_shift(R, linear, zones)
    T0 = Transect(R, linear)
    d_e = next(t['offset'] for t in T0(s_chord+10.0, 12.0)[0] if t['way'] == 380920566 and t['offset'] > 0)
    west = lchain <= s_chord
    u = np.clip(lchain/s_chord, 0, 1)
    shift[west] = d_e*(u*u*(3-2*u))[west]
    east = (lchain > s_chord) & (lchain < s_chord+400)
    v = np.clip((lchain-s_chord)/400, 0, 1); v = v*v*(3-2*v)
    shift[east] = (d_e*(1-v)+shift*v)[east]
    axis = apply_shift(linear, shift)
    # Station-by-station: put the mapped U running line exactly on the axis.
    T = Transect(R, axis)
    b_ways = set()
    bumps = np.zeros(len(axis))
    for c in STATIONS:
        tracks, _ = T(at[c], 12.0)
        cand = [t for t in tracks if t['service'] == 'main']
        if c in RUNNING:
            hit = [t for t in T(at[c], 60.0)[0] if t['way'] == RUNNING[c]['U']]
            u0 = hit[0]['offset'] if hit else 0.0; uway = RUNNING[c]['U']
        else:
            # The running pair: the two mapped main tracks nearest 5.3 m apart; U is
            # the right-hand one. A lone main track (line A at Walayar) is U itself.
            mains = sorted(t['offset'] for t in cand)
            pairs = [(abs(b-a-SPACING), b) for a, b in zip(mains, mains[1:]) if 3.0 <= b-a <= 11.0]
            u0 = min(pairs)[1] if pairs else min(mains, key=abs, default=0.0)
            uway = next(t['way'] for t in cand if t['offset'] == u0) if cand else None
        # Follow that mapped way's own offset through the station (it may swing
        # wide, as at Podanur), fading to the plain-line shift 900 m out.
        near = np.where(np.abs(lchain-at[c]) < 900)[0]
        meas = {}
        for i in near[::4]:
            hit = [t['offset'] for t in T(lchain[i], 40.0)[0] if t['way'] == uway]
            if hit: meas[i] = min(hit, key=lambda o: abs(o-u0))
        if meas:
            ks = np.array(sorted(meas)); vs = np.array([meas[k] for k in ks])
            want = np.interp(near, ks, vs)
        else:
            want = np.full(len(near), u0)
        w = np.clip(1-np.abs(lchain[near]-at[c])/900, 0, 1); w = np.clip(w*2.5, 0, 1); w = w*w*(3-2*w)
        bumps[near] = bumps[near]*(1-w) + want*w
    axis = apply_shift(axis, bumps)
    # 40 m Gaussian plan smoothing as on the other lines, none over the first 300 m
    # (the junction point stays the mapped node).
    target = gaussian_filter1d(axis, 8.0, axis=0, mode='nearest')
    taper = np.clip((lchain-(s_chord+150))/300, 0, 1); taper = taper*taper*(3-2*taper)
    axis = axis + (target-axis)*taper[:, None]
    chain = chain_of(axis); line = LineString(axis)
    print('largest shift to the U line', round(float(np.abs(shift+bumps).max()), 1), 'm; plan length', round(chain[-1]), flush=True)
    at = {c: line.project(Point(st[c]['point'])) for c in STATIONS}
    at['SRR'] = -srr_before
    T = Transect(R, axis)

    # ---- the ghat: line B traced from Kanjikode's north running line to Madukkarai
    _, n_k = T.frame(at['KJKD'])[1:] if False else (None, T.frame(at['KJKD'])[2])
    p_k, t_k, n_k = T.frame(at['KJKD'] + 100)
    left = [t for t in T(at['KJKD'] + 100, 15.0)[0] if t['service'] == 'main' and -12 < t['offset'] < -2.5]
    assert left, 'no north running line at Kanjikode'
    bw = next(w for w in R.data['ways'] if w['id'] == left[0]['way'])
    q = p_k + n_k*left[0]['offset']
    k = min(range(len(bw['nodes'])), key=lambda i: math.dist(bw['points'][i], q))
    mdki_end = at['MDKI'] + 800
    bpath = R.trace(bw['nodes'][k], t_k, lambda p: line.project(Point(p)) > mdki_end, limit=40000, target=st['MDKI']['point'])
    bpts = resample(np.array([P[n] for n in bpath])); bline = LineString([P[n] for n in bpath])
    sep = np.array([line.distance(Point(p)) for p in bpts]); along = np.array([line.project(Point(p)) for p in bpts])
    for c in ('WRA', 'ETMD'):
        dd = bline.distance(Point(st[c]['point'])); assert dd < 60, (c, dd)
    b_ways = set(R.ways_on(bpath))
    print(f'line B traced {chain_of(bpts)[-1]:.0f} m, up to {sep.max():.0f} m from line A', flush=True)

    dem = kr.Elevation()
    lchain2 = chain_of(axis)
    cap_main = np.where((lchain2 > at['KJKD']) & (lchain2 < at['MDKI']), GRADE_CAP_A, GRADE_CAP)
    # The junction point takes the coast line's rail height there (kozhikode.json).
    kz = read(COAST/'lines/kozhikode.json'); kzp = np.asarray(kz['alignment'], dtype=float)
    js0, _, _ = on_axis(kzp[:, [0, 2]], np.asarray(kz['chainage'], dtype=float), axis[0])
    y_junction = float(np.interp(js0, kz['chainage'], kzp[:, 1]))
    rail, ground = rail_profile(axis, dem, cap=cap_main, pins=((0, y_junction),))
    covered = float(np.mean(ground != 0))
    natural = gaussian_filter1d(percentile_filter(ground, 25, size=81), 45, mode='nearest') + 1.2
    grade = np.diff(rail)/np.maximum(np.diff(chain), 1e-6)
    print(f'alignment {chain[-1]/1000:.3f} km; rail {rail.min():.1f}..{rail.max():.1f} m; steepest {np.abs(grade).max()*100:.2f}%; terrain coverage {covered*100:.0f}%', flush=True)

    # ---- stations and their roads
    stations = []; operations = []; signs = {}; throat_out = {}; down_lateral = {}
    for code, (name, km, platforms, state, ir_km) in STATIONS.items():
        s_ = st[code]; p = Point(s_['point']); d = line.distance(p)
        assert d < 150, (code, d)
        tags = s_['tags']
        local = LOCAL.get(code) or (tags.get('name:ml', '') if state == 'KL' else tags.get('name:ta', ''))
        roads, goods, info = station_roads(T, code, at[code], platforms, b_ways)
        through = len(roads) <= 2
        throat_out[code] = throat_extent(roads, through, CROSSOVERS.get(code, ['L', 'R']))
        down_lateral[code] = next(float(r['offset']) for r in roads if r['lane'] == 'D' and r['service'] == 'main')
        klass = CLASS.get(code, 'halt' if code == 'MNY' else 'roadside')
        stations.append(dict(code=code, name=name, local_name=local, osm_id=s_['id'], lon=s_['lon'], lat=s_['lat'], s=round(at[code], 3),
            distance=round(d, 2), point=s_['point'], height=round(float(np.interp(at[code], chain, rail)), 2),
            km=round((at[code]+srr_before)/1000, 3), km_from_srr=round((at[code]+srr_before)/1000, 3), iri_km=km, ir_chainage_km=ir_km, osm_ele=tags.get('ele'),
            halt=through, major=code in CLASS, line='palakkad', state=state, **{'class': klass}))
        op = dict(code=code, through=through, roads=roads, goods_lines=goods, passenger_open=True,
            **(dict(crossovers=CROSSOVERS[code], crossovers_note='Down-Up crossovers at these ends only: see the ghat in docs/palakkad-line.md') if code in CROSSOVERS else {}),
            register_platforms=platforms, register_code=code, register_name=name, register_km=km,
            mapped_platform_faces=info['mapped_faces'], platform_faces=info['faces'], reconstructed_faces=info['reconstructed_faces'],
            osm_transect=info['transect'],
            source='OSM 2026-10-01 cross-section at the station (station_operations.py method; yard/spur kept as goods lines); platform count from route research (India Rail Info, Wikipedia)',
            geometry_scope='Road offsets and sides from the mapped tracks; throats reconstructed; road numbers are game IDs, not official platform numbers.')
        operations.append(op)
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=HINDI[code], display_code=code,
            script='Malayalam' if state == 'KL' else 'Tamil', hindi_checked=code in HINDI_SOURCED)
        print(f"{code:5} {at[code]/1000:7.3f} km  pf {platforms} faces mapped {info['mapped_faces']} total {info['faces']}  roads " +
            ' '.join(f"{r['road']}:{r['lane']}{'M' if r['service'] == 'main' else 'L'}{r['offset']:+.1f}{'P' if r['platform_side'] else ''}" for r in roads) +
            f"  goods {len(goods)}  h {stations[-1]['height']:.0f} (osm {tags.get('ele')})", flush=True)
    order = [s['code'] for s in stations]
    assert all(a['s'] < b['s'] for a, b in zip(stations, stations[1:])), order

    splits = []
    # Walayar's Down roads stand on line B (the station's Down side on split 7's axis,
    # docs/rest-of-map.md "A station on a split"): split 7 runs on through them to
    # their east fan, split 8 starts there. Line B runs beside A at the station for
    # only about 500 m; on its own axis the roads follow it.
    bl_all = LineString(bpts); bcum = chain_of(bpts)
    wra_b = bl_all.project(Point(st['WRA']['point']))
    k_wra = int(np.searchsorted(bcum, wra_b+throat_out['WRA']['R']))
    for a, b, slot in GHAT:
        idx = np.where((along >= at[a]+150) & (along <= at[b]-150))[0]
        # B's distance from A at each end station (9.7 m at Kanjikode, 26 m at
        # Walayar, 5 m elsewhere): the leg is where B is clearly further apart,
        # and never inside a station (150 m either side of its point).
        base_a = float(sep[np.argmin(np.abs(along-at[a]))]); base_b = float(sep[np.argmin(np.abs(along-at[b]))])
        far = idx[(sep[idx] > np.where(along[idx] < (at[a]+at[b])/2, base_a, base_b) + 6.0)]
        assert len(far), (a, b)
        i0 = int(far[0]); i1 = int(far[-1])
        while i0 > idx[0] and sep[i0] > base_a + 1.0: i0 -= 1
        while i1 < idx[-1] and sep[i1] > base_b + 1.0: i1 += 1
        if b == 'WRA': i1 = k_wra
        if a == 'WRA': i0 = k_wra
        legpts = bpts[i0:i1+1].copy()
        lc = chain_of(legpts)
        tgt = gaussian_filter1d(legpts, 8.0, axis=0, mode='nearest')
        tp = np.clip(np.minimum(lc, lc[-1]-lc)/150, 0, 1); tp = tp*tp*(3-2*tp)
        legpts = legpts + (tgt-legpts)*tp[:, None]; lc = chain_of(legpts)
        ds, dl, _ = on_axis(axis, chain, legpts[0]); cs, cl, _ = on_axis(axis, chain, legpts[-1])
        # Outside the station throats: where the mapped B leaves or rejoins A inside a
        # throat, the leg starts (ends) on the throat's Down line 150 m beyond its outer
        # node and eases onto the mapped B (reconstructed; docs/palakkad-line.md).
        need_d = at[a]+throat_out[a]['R']+SPLIT_MARGIN; need_c = at[b]-throat_out[b]['L']-SPLIT_MARGIN
        blended = {}
        mapped_leg = legpts.copy()
        if ds < need_d and a != 'WRA':
            legpts, blended['diverge'] = blend_end(axis, chain, legpts, need_d, down_lateral[a])
        if cs > need_c and b != 'WRA':
            rev, blended['converge'] = blend_end(axis, chain, legpts[::-1], need_c, down_lateral[b], backwards=True)
            legpts = rev[::-1]
        if blended:
            legpts = resample(legpts)
            if np.linalg.norm(legpts[-1]-legpts[-2]) < 1.0: legpts = np.delete(legpts, -2, axis=0)
            print(f'  {a}-{b} leg ends reconstructed: {blended}', flush=True)
            WORK.mkdir(parents=True, exist_ok=True)
            kr.write_json(WORK/f'leg{slot}.json', dict(mapped=mapped_leg.round(2).tolist(), game=legpts.round(2).tolist(),
                axis=axis[(chain > at[a]-2000) & (chain < at[b]+2000)].round(2).tolist()))
        lc = chain_of(legpts)
        ds, dl, _ = on_axis(axis, chain, legpts[0]); cs, cl, _ = on_axis(axis, chain, legpts[-1])
        y0 = float(np.interp(ds, chain, rail)); y1 = float(np.interp(cs, chain, rail))
        brail, bground = rail_profile(legpts, dem, cap=GRADE_CAP_B[slot], pins=((0, y0), (len(legpts)-1, y1)))
        if blended and np.abs(np.diff(brail)/np.maximum(np.diff(lc), 1e-6)).max() > GRADE_CAP_B[slot]+1e-4:
            # The reconstructed end is shorter than the mapped B: it climbs to line A's
            # height at the throat at up to 1 in 80, as the other B legs.
            brail, bground = rail_profile(legpts, dem, cap=1/80, pins=((0, y0), (len(legpts)-1, y1)))
            blended['grade_cap'] = '1 in 80 (the mapped leg is 1 in 100; its reconstructed end is shorter)'
        bl = LineString(legpts)
        bnodes = [n for n in bpath if bl.distance(Point(P[n])) < 15]
        bspans, bbridges = spans_on(R, bnodes, bl)
        splits.append(dict(lane='D', a=a, b=b, slot=slot, real_line='B',
            diverge_s=round(ds, 3), converge_s=round(cs, 3), diverge_lateral=round(dl, 2), converge_lateral=round(cl, 2),
            length_m=round(float(lc[-1]), 3), main_length_m=round(cs-ds, 3), max_separation_m=round(float(sep[i0:i1+1].max()), 1),
            osm_ways=[w for w in R.ways_on(bnodes)],
            alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(legpts, brail)],
            chainage=[round(float(x), 3) for x in lc], spans=bspans, bridges=bbridges,
            curves=curves(legpts, lc, 110), gradients=gradients(brail, lc),
            rail_range_m=[round(float(brail.min()), 1), round(float(brail.max()), 1)],
            **(dict(reconstructed_ends=blended) if blended else {})))
        if b == 'WRA':
            # Walayar's Down roads on this axis: the station point half a yard short of the end.
            splits[-1]['station_end'] = 'WRA'
            s_on = round(float(lc[-1])-throat_out['WRA']['R'], 3)
            op_w = next(o for o in operations if o['code'] == 'WRA')
            op_w['lane_axis'] = dict(D=dict(slot=slot, s=s_on, ref=down_lateral['WRA'],
                note=('The Down roads (line B and its loop) stand on line B own axis (split %d), offsets taken from the Down main; '
                      'line B runs beside line A for only about 500 m at the station.' % slot)))
        if a == 'WRA': splits[-1]['station_start'] = 'WRA'
        print(f'split {a}-{b} slot {slot}: B {lc[-1]:.0f} m against A {cs-ds:.0f} m, apart up to {sep[i0:i1+1].max():.0f} m; diverge {ds:.0f} ({dl:.1f} m), converge {cs:.0f} ({cl:.1f} m)', flush=True)

    # ---- sections
    codes_all = ['SRR'] + order
    splits_by = {(sp['a'], sp['b']): sp for sp in splits}
    sections = []
    for a, b in zip(codes_all, codes_all[1:]):
        start = (s_chord + 100.0) if a == 'SRR' else at[a]+500; end = at[b]-500
        offs = []
        for s in np.arange(start, end, 100.0):
            if any(sp['diverge_s'] <= s <= sp['converge_s'] for sp in splits): continue
            left = [t['offset'] for t in T(s, 12.0)[0] if t['service'] == 'main' and -9.0 < t['offset'] < -3.0 and t['parallel'] > .97]
            if left: offs.append(max(left))
        spacing = round(float(-np.median(offs)), 2) if offs else SPACING
        sec = dict(a=a, b=b, start=round(start, 3), end=round(end, 3), tracks=2, parallel_offset=-spacing, down_offset=-spacing, up_offset=0,
            line='palakkad', measured_spacing_m=spacing if offs else None)
        if (a, b) in splits_by:
            sp = splits_by[(a, b)]
            sec.update(split=dict(lane='D', slot=sp['slot'], diverge_s=sp['diverge_s'], converge_s=sp['converge_s']),
                note='Twin single lines: U (line A, 1861) on this axis, D (line B, 1974) on its own alignment (splits).')
        if a == 'SRR':
            sec['note'] = 'A cabin (cabins, SRRA) splits this section: single from the junction point to A cabin (the mapped leg), double beyond.'
        sections.append(sec)

    # ---- structures, curves, gradients
    spans, bridges = spans_on(R, path, line)
    main_curves = curves(axis, chain, 110)
    main_grades = gradients(rail, chain)

    # ---- the junction at Shoranur and the two cabins, as the map shows them
    cpts, cchain = coast_axis()
    js, jl, jt = on_axis(cpts, cchain, axis[0])
    t0 = (axis[4]-axis[0])/np.linalg.norm(axis[4]-axis[0])
    # Shoranur's east end in the game with this line (station_overrides/SRR.json,
    # switch_fields): fan SRR_FAN_R m out, the single line's node SRR_LEAD_R beyond,
    # the joint (the split) on the single line; the lead from it to this axis' start.
    m_s = srr_coast+SRR_FAN_R+SRR_LEAD_R
    stem = split_s-m_s
    assert stem > 20, stem
    junction = dict(end='start', station='SRR', throat='R', lane='M', stem=round(stem, 3), other_s=round(js, 3), other_lateral=round(jl, 2),
        heading=1 if float(np.dot(t0, jt)) > 0 else -1, tag='P', single=True,
        osm_split_node=SPLIT_NODE, split_from_srr_m=round(split_s-srr_coast, 1), point=[round(float(axis[0][0]), 3), round(float(axis[0][1]), 3)],
        srr_station_coast_s=srr_coast, from_srr_station_m=round(srr_before, 1),
        note=('Mapped: the Palakkad leg (OSM 1180723011) leaves the Thrissur leg at the east split (node 5996298187), where the platform roads end; '
              'it runs single (827738579, crossover 635768007) to the east junction E (node 5996297904, A cabin) on the double line\'s north track. '
              'Game: Shoranur\'s east end is single (the Thrissur leg is the coast line); the joint is the split, a lead runs to this '
              f'axis\' start {LEAD_P:.0f} m along the leg, and the leg is one single block to A cabin.'))
    cj = np.array(P[E_NODE]); cs_, cl_, _ = on_axis(axis, chain, cj)
    chord_join = dict(s=round(cs_, 1), lateral=round(cl_, 2), osm_node=E_NODE, point=[round(float(cj[0]), 3), round(float(cj[1]), 3)], chord_ways=list(CHORD_WAYS),
        note='The east junction E: the single leg lands on the double line\'s north track (Down). A cabin\'s junction point.')
    # A cabin (SRRA): its junction is E; the mapped crossover (OSM 514576194) from the
    # north track (near) to the south track (far) just east; its roads beyond.
    xa = next(w for w in R.data['ways'] if w['id'] == A_XOVER_WAY)
    xs = sorted([on_axis(axis, chain, q)[:2] for q in (xa['points'][0], xa['points'][-1])])
    (near_s, near_lat), (far_s, far_lat) = xs
    e_s, e_lat = cs_, cl_
    fan_a = far_s+25.0
    TA = Transect(R, axis)
    d_road = float(np.median([-max(t['offset'] for t in TA(x, 12.0)[0] if t['way'] == 380921196) for x in np.arange(fan_a, fan_a+2*CABIN_ROADS, 50.0)]))
    srra = dict(code='SRRA', name="Shoranur 'A' Cabin", line='palakkad', s=round(fan_a+CABIN_ROADS, 3), yard_half=CABIN_ROADS, crossovers=[], single_before=True,
        roads=dict(D=-round(d_road, 2), U=0.0),
        throat=dict(end='L', leg_lane='D', junction_s=round(e_s, 3),
            lanes=dict(D=[[round(e_s, 3), round(e_lat, 2)], [round(near_s, 3), round(near_lat, 2)]], U=[[round(e_s, 3), 0.0], [round(far_s, 3), round(far_lat, 2)]]),
            crossover=dict(near=round(near_s, 3), far=round(far_s, 3), osm_way=A_XOVER_WAY)),
        osm_node=E_NODE, junction_from_srr_m=round(e_s+srr_before, 1),
        note=('A cabin: the mapped east junction E, where the single Palakkad leg lands on the north track (Down) of the Thrissur-Palakkad double line, '
              'and the crossover just east of it (south track to north track, for westbound trains into the leg). The cabin\'s two roads are the running '
              'lines beyond the crossover (a game cabin needs room for a train to wait); no crossovers at the east end.'))
    # B cabin (SRRB) on the coast: the Thrissur leg meets the west Bharathapuzha bridge
    # track at node 571782439; the east track is the chord's east track and the east
    # bridge; the crossover south of the bridges (OSM 380928876); the roads beyond.
    ccum = chain_of(cpts); TC = Transect(R, cpts)
    def coast_cut(s, way):
        hit = [t['offset'] for t in TC(float(np.interp(s, cchain, ccum)), 25.0)[0] if t['way'] == way]
        return min(hit, key=abs) if hit else None
    jb, jb_lat, _ = on_axis(cpts, cchain, P[B_NODE])
    xb = next(w for w in R.data['ways'] if w['id'] == B_XOVER_WAY)
    xbs = sorted([on_axis(cpts, cchain, q)[:2] for q in (xb['points'][0], xb['points'][-1])])
    (bn_s, bn_lat), (bf_s, bf_lat) = xbs
    east = [on_axis(cpts, cchain, P[n])[:2] for n in B_EAST_NODES]
    lat_jb = coast_cut(jb, 827738575)
    fan_b = bf_s+80.0
    east_lat = lambda s: next(t['offset'] for t in TC(float(np.interp(s, cchain, ccum)), 25.0)[0] if t['way'] in (57373434, 827738570))
    d_b = float(np.median([east_lat(x) for x in np.arange(fan_b, fan_b+2*CABIN_ROADS, 50.0)]))
    knots_d = [[jb, lat_jb]] + [[s_, l_] for s_, l_ in east] + [[bf_s, bf_lat], [fan_b-40.0, east_lat(fan_b-40.0)]]
    kz = read(COAST/'lines/kozhikode.json'); vtk = next(x for x in kz['stations'] if x['code'] == 'VTK')
    vtk_ops = next(o for o in kz['operations']['stations'] if o['code'] == 'VTK')
    vtk_out = vtk['s']-throat_extent(vtk_ops['roads'], vtk_ops['through'], ['L', 'R'])['L']
    assert fan_b+2*CABIN_ROADS < vtk_out-300, (fan_b+2*CABIN_ROADS-srr_coast, vtk_out-srr_coast)
    srrb = dict(code='SRRB', name="Shoranur 'B' Cabin", line='', s=round(fan_b+CABIN_ROADS, 3), yard_half=CABIN_ROADS, crossovers=[], single_before=True,
        roads=dict(D=round(d_b, 2), U=0.0),
        throat=dict(end='L', leg_lane='U', junction_s=round(jb, 3),
            lanes=dict(U=[[round(jb, 3), 0.0], [round(bn_s, 3), 0.0]], D=[[round(s_, 3), round(l_, 2)] for s_, l_ in knots_d]),
            crossover=dict(near=round(bn_s, 3), far=round(bf_s, 3), osm_way=B_XOVER_WAY)),
        osm_node=B_NODE, junction_from_srr_m=round(jb-srr_coast, 1), mapped_lateral=round(jb_lat, 2),
        note=('B cabin: node 571782439, 1.22 km from SRR (official 1.23 km), where the single Thrissur leg meets the west Bharathapuzha bridge track '
              '(the Up line, northbound) and the chord\'s west track; the east track (Down) is the east bridge, 15 m apart over the river; the mapped crossover '
              '(west to east track) south of the bridges. The cabin\'s two roads are the running lines beyond it; no crossovers at the south end. '
              f'Vallathol Nagar\'s west throat starts {vtk_out-srr_coast:.0f} m from SRR.'))
    cabins = [srrb, srra]
    print(f"B cabin junction {jb-srr_coast:+.1f} m from SRR, crossover {bn_s-srr_coast:+.1f}..{bf_s-srr_coast:+.1f}, roads {fan_b-srr_coast:+.0f}..{fan_b+2*CABIN_ROADS-srr_coast:+.0f} (VTK throat {vtk_out-srr_coast:+.0f}); "
          f"A cabin junction s {e_s:.1f} ({e_s+srr_before:.0f} m along from SRR), crossover {near_s:.1f}..{far_s:.1f}, roads from {fan_a:.1f}; leg lateral at E {e_lat:+.2f}", flush=True)
    terminus = dict(kind='portal', station='CBE', end='R', beyond_m=BEYOND, portal_s=round(float(chain[-1]), 3), depot=True,
        toward='Coimbatore North (CBF), then Irugur/Erode and Mettupalayam',
        reason=('Coimbatore Jn is a through junction: the main line runs on north to Coimbatore North and turns east for '
                'Peelamedu, Irugur and Erode, and the Mettupalayam branch leaves at Coimbatore North. Through trains (Chennai, '
                'Bengaluru and the north) continue, so the map ends in a portal 3 km beyond the platforms on the mapped track; '
                'Coimbatore starts and ends 36 trains a day, with a coaching yard and 2 pit lines west of the station '
                '(mapped as 9 yard roads), so it is a depot station (stabling fans as at Kozhikode and Shoranur).'))

    # ---- elephant limits, underpasses, other stations, level crossings
    ghat_from = splits[0]['diverge_s']; ghat_to = at['MDKI']
    elephant_variants = [
        dict(variant='day', from_time='06:00', to_time='18:00', passenger_kmh=65, goods_kmh=65),
        dict(variant='night', from_time='18:00', to_time='06:00', passenger_kmh=45, goods_kmh=25)]
    elephant_note = ('Walayar ghat elephant restriction (NGT committee; The News Minute 2021-22; RoundGlass; The South First): '
        '45 km/h 18:00-06:00 and 65 km/h by day on both lines from just east of Kanjikode to Madukkarai; goods 25 km/h at night. '
        'Exact board positions not published (the 13.9 km of A / 19.41 km of B figures are unverified), so the zone covers the whole '
        'twin-single-line stretch. A November 2022 Madras High Court order of 30 km/h at night Kanjikode-Walayar may or may not be in force.')
    speed_zones = [dict(id='elephant-A', kind='elephant', start=round(ghat_from, 1), end=round(ghat_to, 1), lanes=['U', 'D'],
        variants=elephant_variants, alternatives=[dict(variant='night', from_time='18:00', to_time='06:00', passenger_kmh=30, goods_kmh=25,
            start=round(ghat_from, 1), end=round(at['WRA'], 1), status='uncertain', source='Onmanorama 25 Nov 2022 (Madras HC order)')],
        note=elephant_note)]
    for sp in splits:
        sp['speed_zones'] = [dict(id=f"elephant-B-{sp['a']}-{sp['b']}", kind='elephant', start=0.0, end=sp['length_m'], lanes=['D'],
            variants=elephant_variants, note='Line B, whole leg: see the main axis zone elephant-A.')]
    # Underpasses on line B between Walayar and Ettimadai (DT Next 2022-23): km
    # 505A/400-500 and 506/900-506A/00 of the B line's own posts; placed in proportion
    # along the leg from the A line's NGT chainage (WRA 509.59, ETMD 500.52). Uncertain.
    leg = next(sp for sp in splits if sp['a'] == 'WRA')
    underpasses = []
    for km, name in ((505.45, 'Underpass 1 (km 505A/400-500)'), (506.95, 'Underpass 2 (km 506/900-506A/00)')):
        f = (509.59-km)/(509.59-500.52)
        sB = f*(at['ETMD']-at['WRA']) + at['WRA']
        sl = float(np.clip(sB-leg['diverge_s'], 0, leg['main_length_m'])/max(leg['main_length_m'], 1)*leg['length_m'])
        near = [b for b in leg['bridges'] if abs((b['start']+b['end'])/2-sl) < 400]
        underpasses.append(dict(name=name, line='B', split_slot=leg['slot'], s=round(sl, 1), span_m=18.3, clear_height_m=6.0,
            deck='composite_girder', opened='2023', mapped_bridge=near[0]['sources'] if near else None,
            status='position approximate (proportional from km posts); size from news snippets (DT Next, The Hindu)'))
    leg['elephant_underpasses'] = underpasses
    # Not in OSM: the line file carries them as bridges (styled in bridge_types.json).
    for k, u in enumerate(underpasses):
        if u['mapped_bridge']: continue
        leg['bridges'].append(dict(start=round(u['s']-u['span_m']/2-6, 3), end=round(u['s']+u['span_m']/2+6, 3), mapped_bridge=False,
            sources=[f'palakkad-elephant-underpass-{k+1}'], water_height=None, note=u['name']+'; '+u['status']))
    leg['bridges'].sort(key=lambda b: b['start'])
    others = []
    for code, name, status in (('BPZA', 'Bharathapuzha', 'abandoned halt'), ('PLPM', 'Palappuram', 'closed (no trains)'), ('KTKU', 'Kottekad', 'block station, no platforms')):
        s_ = R.station(code); others.append(dict(code=code, name=name, s=round(line.project(Point(s_['point'])), 1), distance=round(line.distance(Point(s_['point'])), 1), osm_id=s_['id'], status=status))
    clmd = kr.xy(76.8039, 10.8206)
    others.append(dict(code='CLMD', name='Chullimada', s=round(line.project(Point(clmd)), 1), distance=round(line.distance(Point(clmd)), 1), osm_id=None,
        status='abandoned, line A only (Wikipedia 10.8206 N 76.8039 E; NGT km 514.97)'))
    lcs = []
    for n in R.extra['nodes']:
        if n['tags'].get('railway') != 'level_crossing': continue
        q = Point(n['point'])
        if line.distance(q) < 15 and 0 < line.project(q) < chain[-1]:
            lcs.append(dict(s=round(line.project(q), 1), osm_id=n['id'], on='main'))
        for sp in splits:
            bl = LineString(np.asarray(sp['alignment'])[:, [0, 2]])
            if bl.distance(q) < 15: lcs.append(dict(s=round(bl.project(q), 1), osm_id=n['id'], on=f"split{sp['slot']}"))
    lcs.sort(key=lambda r: (r['on'], r['s']))
    # One crossing per road: OSM puts a crossing node on each track.
    merged_lcs = []
    for lc in lcs:
        if merged_lcs and merged_lcs[-1]['on'] == lc['on'] and lc['s']-merged_lcs[-1]['s'] < 25:
            merged_lcs[-1]['osm_ids'].append(lc['osm_id']); continue
        merged_lcs.append(dict(s=lc['s'], on=lc['on'], osm_ids=[lc['osm_id']]))
    for lc in merged_lcs:
        if lc['on'] == 'main' and lc['s'] < at['PGT']-1500:
            lakkidi = abs(lc['s']-at['LDY']) < 600
            lc['status'] = 'open: the last level crossing on Shoranur-Palakkad (Onmanorama, July 2025)' if lakkidi else                 'mapped in OSM; Onmanorama (July 2025) says Lakkidi is the only one still open on Shoranur-Palakkad, so this one may be closed'
    lcs = merged_lcs

    # ---- assemble
    natural_grade = np.abs(np.diff(natural)/np.maximum(np.diff(chain), 1e-6))
    win = int(1000/5)
    ruling = max(abs(rail[i+win]-rail[i])/(chain[i+win]-chain[i]) for i in range(0, len(rail)-win, 20))
    top = int(np.argmax(rail))
    result = dict(id='palakkad', name='Shoranur Jn–Palakkad Jn–Coimbatore Jn', slot=SLOT, switch='palakkad_line', requires=[''],
        length_m=round(float(chain[-1]), 3), mapped_length_m=round(float(rcum[-1]), 3), source=R.data['source'], source_md5=R.data.get('md5', ''),
        source_snapshot=R.data.get('snapshot', ''), line_speed_kmh=110, suspect_spans=[dict(osm_id=k, note=v) for k, v in SUSPECT_SPANS.items()],
        line_speed_note='Shoranur-Podanur sanctioned 110 km/h, 130 planned (Onmanorama 2022); "Group B" up to 130 (Wikipedia). Not confirmed raised.',
        lanes=dict(D='eastbound, increasing chainage (towards Coimbatore); in the ghat line B', U='westbound (towards Shoranur); in the ghat line A',
            note='Game lanes, left-hand running. Indian Railways call the Shoranur-bound direction Down here; the game keeps its own D/U = direction of chainage.'),
        junctions=[junction], chord_join=chord_join, cabins=cabins, terminus=terminus,
        splits=splits, stations=stations, other_stations=others, sections=sections, spans=spans, bridges=bridges,
        curves=main_curves, gradients=main_grades, speed_zones=speed_zones, level_crossings=lcs,
        operations=dict(stations=operations), signs=signs,
        profile=dict(method='SRTM GL1 25th percentile over 400 m, 225 m Gaussian, +1.2 m, grade-limited; station heights pinned by nothing (check against published)',
            grade_cap=dict(default=GRADE_CAP, line_A_ghat=GRADE_CAP_A, line_B={str(k): v for k, v in GRADE_CAP_B.items()}),
            steepest=round(float(np.abs(grade).max()), 5), ruling_1km=round(float(ruling), 5), natural_steepest=round(float(natural_grade.max()), 5),
            highest_m=round(float(rail[top]), 1), highest_s=round(float(chain[top]), 1), terrain_coverage=round(covered, 3)),
        reconstruction=dict(axis='The mapped track, laterally shifted (up to %.1f m) onto the right-hand running line (U) where the line is double, '
            'station by station onto the mapped U running line; 40 m Gaussian plan smoothing except the first 300 m. Line B follows its own mapped track. '
            'Not surveyed.' % float(np.abs(shift+bumps).max())),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(axis, rail)],
        chainage=[round(float(s), 3) for s in chain],
        attribution=ATTRIBUTION)
    problems = check(result)
    for p in problems: print('CHECK:', p, flush=True)
    assert not [p for p in problems if p.startswith('ERROR')], 'self-check failed'
    kr.write_json(LINE, result)
    kr.write_json(WORK/'alignment.json', dict(alignment=[[round(float(p[0]), 3), round(float(p[1]), 3)] for p in axis],
        splits=[[[q[0], q[2]] for q in sp['alignment']] for sp in splits]))
    print(f"wrote {LINE.relative_to(ROOT)}: {chain[-1]/1000:.3f} km, {len(stations)} stations, {len(splits)} splits, {len(bridges)} bridges, "
          f"{len(main_curves)} curves, {len(lcs)} level crossings; ruling {ruling*100:.2f}% (1 in {1/ruling:.0f}); highest {rail[top]:.0f} m at {chain[top]/1000:.1f} km", flush=True)
    return result


def check(r):
    """Self-check of a line file: ERROR lines fail the plan, WARN lines are reported."""
    out = []
    pts = np.asarray(r['alignment']); ch = np.asarray(r['chainage'])
    d = chain_of(pts[:, [0, 2]])
    if abs(ch[-1]-r['length_m']) > .01: out.append(f"ERROR chainage ends at {ch[-1]} not length {r['length_m']}")
    if np.abs(ch-d).max() > .05: out.append(f"ERROR chainage differs from the alignment's own length by {np.abs(ch-d).max():.3f} m")
    if np.any(np.diff(ch) <= 0): out.append('ERROR chainage not increasing')
    if r['length_m'] >= 380000: out.append('ERROR line longer than a slot')
    ss = [s['s'] for s in r['stations']]
    if any(b <= a for a, b in zip(ss, ss[1:])): out.append('ERROR stations not in chainage order')
    if not 0 < ss[0] and ss[-1] < r['length_m']: out.append('ERROR station outside the line')
    codes = ['SRR'] + [s['code'] for s in r['stations']]
    secs = [(x['a'], x['b']) for x in r['sections']]
    if secs != list(zip(codes, codes[1:])): out.append(f'ERROR sections {secs}')
    for x in r['sections']:
        if x['start'] >= x['end']: out.append(f"ERROR section {x['a']}-{x['b']} empty")
    at = {s['code']: s['s'] for s in r['stations']}
    for sp in r['splits']:
        tag = f"split {sp['a']}-{sp['b']}"
        # A split that runs on through a station's Down roads (`station_end`/`station_start`,
        # Walayar) links to the main axis abeam that station's Down fan, beyond its point.
        lo_ok = at[sp['a']] < sp['diverge_s'] or sp.get('station_start') == sp['a']
        hi_ok = sp['converge_s'] < at[sp['b']] or sp.get('station_end') == sp['b']
        if not (lo_ok and hi_ok and sp['diverge_s'] < sp['converge_s']): out.append(f'ERROR {tag} does not leave and rejoin between its stations')
        a = np.asarray(sp['alignment']); c = np.asarray(sp['chainage'])
        if abs(c[-1]-sp['length_m']) > .01 or np.abs(c-chain_of(a[:, [0, 2]])).max() > .05: out.append(f'ERROR {tag} chainage')
        for end, s_, lat in ((a[0], sp['diverge_s'], sp['diverge_lateral']), (a[-1], sp['converge_s'], sp['converge_lateral'])):
            s2, l2, _ = on_axis(pts[:, [0, 2]], ch, end[[0, 2]])
            if abs(s2-s_) > .5 or abs(l2-lat) > .5: out.append(f'ERROR {tag} end not where recorded ({s2:.1f},{l2:.1f})')
            y = float(np.interp(s_, ch, pts[:, 1]))
            if abs(end[1]-y) > .05: out.append(f'ERROR {tag} end height {end[1]:.2f} against main {y:.2f}')
        g = np.abs(np.diff(a[:, 1])/np.diff(c)).max()
        if g > 0.0201: out.append(f'ERROR {tag} gradient {g*100:.2f}%')
        elif g > 0.0126: out.append(f'WARN {tag} steepest {g*100:.2f}% (1 in {1/g:.0f})')
        for b in sp['bridges']:
            if not 0 <= b['start'] < b['end'] <= sp['length_m']: out.append(f"ERROR {tag} bridge {b['sources']} outside the leg")
    g = np.abs(np.diff(pts[:, 1])/np.diff(ch)).max()
    if g > 0.0201: out.append(f'ERROR main gradient {g*100:.2f}%')
    elif g > 0.0101: out.append(f'WARN main steepest {g*100:.2f}% (1 in {1/g:.0f}): steeper than 1 in 100 (the ghat\'s A line is 1 in 65, 1 in 50 at a point)')
    for b in r['bridges']:
        if not 0 <= b['start'] < b['end'] <= r['length_m']: out.append(f"ERROR bridge {b['sources']} outside the line")
        mid = (b['start']+b['end'])/2
        if any(abs(mid-s) < 250 for s in ss): out.append(f"WARN bridge {b['sources']} at {mid:.0f} m is inside a station's platforms")
        if not any(x['start'] <= mid <= x['end'] for x in r['sections']): out.append(f"WARN bridge {b['sources']} at {mid:.0f} m is outside the sections (in a station throat)")
    for op in r['operations']['stations']:
        lanes = sorted((x['lane'], x['service']) for x in op['roads'] if x['service'] == 'main')
        if lanes != [('D', 'main'), ('U', 'main')]: out.append(f"ERROR {op['code']} running lines {lanes}")
        if op['platform_faces'] != op['register_platforms']: out.append(f"WARN {op['code']} {op['platform_faces']} platform faces against {op['register_platforms']} in the research")
    return out


# ---------------------------------------------------------------- scenery (rendering data only)

OTHER_ELEVATION = [COAST/'elevation', ROOT/'data/routes/kerala_inland/elevation', ROOT/'data/routes/kerala_north/elevation']
KEEP_TAGS = ('name', 'name:en', 'name:ml', 'name:ta', 'ref', 'building', 'building:levels', 'height', 'roof:shape', 'roof:colour',
    'building:colour', 'natural', 'landuse', 'water', 'waterway', 'highway', 'bridge', 'tunnel', 'layer', 'railway', 'service', 'gauge',
    'electrified', 'voltage', 'operator', 'man_made', 'leisure',
    # added for this line (the coast's list plus what the ghat needs):
    'leaf_cycle', 'leaf_type', 'wood', 'industrial', 'product', 'resource', 'surface', 'lanes', 'intermittent', 'reservoir_type',
    'embankment', 'cutting', 'power', 'plant:source', 'generator:source', 'protect_class', 'boundary')


def corridor_lines():
    line_data = read(LINE)
    main = np.asarray(line_data['alignment'], dtype=float)[:, [0, 2]]
    legs = [np.asarray(sp['alignment'], dtype=float)[:, [0, 2]] for sp in line_data['splits']]
    return line_data, main, legs


def corridor(width=1800.0):
    """This line's corridor (main axis and every line-B leg); near Shoranur it also
    holds the coast corridor (kerala_north's tiles there are replaced by ours)."""
    from shapely.ops import unary_union
    line_data, main, legs = corridor_lines()
    mine = unary_union([LineString(main).simplify(2).buffer(width, quad_segs=4)] + [LineString(l).simplify(2).buffer(width, quad_segs=4) for l in legs])
    kz = np.asarray(read(COAST/'lines/kozhikode.json')['alignment'], dtype=float)[:, [0, 2]]
    shared = LineString(kz).simplify(2).buffer(1800, quad_segs=4).intersection(LineString(main).buffer(4500, quad_segs=4))
    return mine.union(shared), mine


def terrain():
    line_data, main, legs = corridor_lines()
    dem = kr.Elevation()
    need = {(76, 10), (77, 10), (76, 11), (77, 11)}
    assert need <= set(dem.tiles), f'SRTM tiles missing: {sorted(need-set(dem.tiles))}'
    from shapely.ops import unary_union
    band = unary_union([LineString(main).buffer(11000, quad_segs=4)] + [LineString(l).buffer(11000, quad_segs=4) for l in legs])
    area = prep(band)
    (SCENERY/'elevation').mkdir(parents=True, exist_ok=True)
    lowx, lowz, highx, highz = band.bounds; tiles = []; shared = []
    for tx in range(math.floor(lowx/4096), math.floor(highx/4096)+1):
        for tz in range(math.floor(lowz/4096), math.floor(highz/4096)+1):
            if not area.intersects(box(tx*4096, tz*4096, (tx+1)*4096, (tz+1)*4096)): continue
            if any((d/f'{tx}_{tz}.bin').exists() for d in OTHER_ELEVATION): shared.append([tx, tz]); continue
            xx, zz = np.meshgrid(np.arange(129)*32+tx*4096, np.arange(129)*32+tz*4096)
            y = np.rint(dem.sample(xx, zz)*10).clip(-32767, 32767).astype('<i2')
            (SCENERY/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+y.tobytes())
            tiles.append([tx, tz])
    index = read(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
    index['elevation_tiles'] = tiles; index['elevation_tiles_already_elsewhere'] = shared
    kr.write_json(SCENERY/'index.json', index)
    print('TERRAIN', len(tiles), 'new elevation tiles;', len(shared), 'keys already in another root', flush=True)


def features():
    """OSM features over the corridor, as kerala_route.features() with a wider tag list."""
    import osmium
    from shapely.geometry import mapping, shape
    from shapely.ops import transform
    full, _ = corridor(1800.0)
    region = prep(full)
    bbox = BBOX
    inside = lambda lon, lat: bbox[0] <= lon <= bbox[2] and bbox[1] <= lat <= bbox[3]
    factory = osmium.geom.GeoJSONFactory()
    keys = ('natural', 'landuse', 'water', 'waterway', 'building', 'railway', 'leisure', 'highway', 'man_made', 'power')
    processor = osmium.FileProcessor(str(kr.PBF)).with_locations().with_areas(osmium.filter.KeyFilter(*keys))
    processor.with_filter(osmium.filter.KeyFilter(*keys))
    output = []; points = []
    def project(x, y, z=None):
        a, b = kr.PROJECT.transform(x, y)
        return np.asarray(a)-kr.ORIGIN[0], kr.ORIGIN[1]-np.asarray(b)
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
            # Point features for the extras file (wind turbines, towers, peaks).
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
    kr.write_json(WORK/'features.json', dict(features=output, points=points))
    from collections import Counter
    print('FEATURES', dict(Counter(f['kind'] for f in output)), len(points), 'points', flush=True)


def tiles():
    """512 m scenery tiles over this corridor (kerala_route.tiles() with the corridor
    of every line-B leg as well as the main axis)."""
    full, mine = corridor(1700.0)
    _, main, legs = corridor_lines()
    from shapely.ops import unary_union
    tile_area = unary_union([LineString(main).buffer(1700, quad_segs=4)] + [LineString(l).buffer(1700, quad_segs=4) for l in legs])
    class Corridor:
        def __init__(self, *_): pass
        def simplify(self, *_): return self
        def buffer(self, *_, **__): return tile_area
    source = read(WORK/'features.json')
    feats = source['features']
    dem = kr.Elevation()
    cache, out, elevation, original = kr.CACHE, kr.OUT, kr.Elevation, kr.LineString
    try:
        kr.CACHE = WORK; kr.OUT = SCENERY; kr.Elevation = lambda: dem
        kr.LineString = lambda coords: Corridor() if len(coords) > 10000 else original(coords)
        kr.write_json(WORK/'features_tiles.json', dict(features=feats))
        (WORK/'features.json').rename(WORK/'features_full.json')
        (WORK/'features_tiles.json').rename(WORK/'features.json')
        index = read(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
        kr.write_json(SCENERY/'route.json', dict(alignment=read(LINE)['alignment']))
        for old in (SCENERY/'tiles').glob('*.json'): old.unlink()
        kr.tiles()
        made = read(SCENERY/'route.json')
        index['scenery_tiles'] = made['scenery_tiles']; index['feature_counts'] = made['feature_counts']
        north = set(tuple(k) for k in read(ROOT/'data/routes/kerala_north/index.json')['scenery_tiles'])
        index['replaces_kerala_north_tiles'] = sorted([k for k in made['scenery_tiles'] if tuple(k) in north])
        index['attribution'] = ATTRIBUTION
        index['source'] = dict(osm=kr.PBF.name, srtm=['N10E076', 'N10E077', 'N11E076', 'N11E077'])
        kr.write_json(SCENERY/'index.json', index)
        (SCENERY/'route.json').unlink()
    finally:
        kr.CACHE, kr.OUT, kr.Elevation, kr.LineString = cache, out, elevation, original
        if (WORK/'features_full.json').exists():
            (WORK/'features.json').unlink(missing_ok=True); (WORK/'features_full.json').rename(WORK/'features.json')
    print('overlap with kerala_north:', len(index['replaces_kerala_north_tiles']), 'tile keys', flush=True)



# ---------------------------------------------------------------- the ghat's extras (rendering data)

def extras():
    """data/routes/kerala_palakkad/ghat.json: what the tile vocabulary cannot say
    (docs/palakkad-line.md, "What a renderer must do"). Positions on a line are
    (axis, s): axis 'main' is this line's chainage, 'split7'..'split9' a line-B leg's."""
    from shapely.geometry import shape
    line_data = read(LINE)
    main = np.asarray(line_data['alignment'], dtype=float); mch = np.asarray(line_data['chainage'], dtype=float)
    axes = {'main': (main, mch)}
    for sp in line_data['splits']: axes[f"split{sp['slot']}"] = (np.asarray(sp['alignment'], dtype=float), np.asarray(sp['chainage'], dtype=float))
    at = {s['code']: s['s'] for s in line_data['stations']}
    feats = read(WORK/'features.json')
    dem = kr.Elevation()
    ghat_main = (line_data['splits'][0]['diverge_s'], at['MDKI'])

    def xz(axis, s):
        pts, ch = axes[axis]
        return [round(float(np.interp(s, ch, pts[:, 0])), 2), round(float(np.interp(s, ch, pts[:, 2])), 2)]

    # Earthworks along each line: SRTM ground beside the track (the lower of the
    # two sides at 20-30 m, so lineside canopy is partly avoided) against rail.
    earthworks = []
    for name, (pts, ch) in axes.items():
        t, n = normals(pts[:, [0, 2]])
        sides = [dem.sample(pts[:, 0]+n[:, 0]*o, pts[:, 2]+n[:, 1]*o) for o in (-30, -20, 20, 30)]
        low = np.minimum(np.minimum(sides[0], sides[1]), np.minimum(sides[2], sides[3]))
        high = np.maximum(np.maximum(sides[0], sides[1]), np.maximum(sides[2], sides[3]))
        cut = gaussian_filter1d(low, 3) - pts[:, 1]; fill = pts[:, 1] - gaussian_filter1d(high, 3)
        for kind, depth, limit in (('cutting', cut, 3.0), ('embankment', fill, 2.5)):
            on = depth > limit; i = 0
            while i < len(on):
                if not on[i]: i += 1; continue
                j = i
                while j < len(on) and on[j]: j += 1
                if ch[j-1]-ch[i] >= 60:
                    in_ghat = name != 'main' or ghat_main[0]-500 <= ch[i] <= ghat_main[1]+500
                    earthworks.append(dict(axis=name, kind=kind, start=round(float(ch[i]), 1), end=round(float(ch[j-1]), 1),
                        max_depth_m=round(float(depth[i:j].max()), 1),
                        material=('gneiss_rock' if (kind == 'cutting' and in_ghat and depth[i:j].max() > 4) else ('red_soil' if in_ghat else 'laterite')) if kind == 'cutting' else 'earth_bund'))
                i = j
    # Solar-lit cuttings on line A (NGT report): km 510.9-511.2 and 512.2-512.4,
    # counted from WRA (509.59) westwards; the A line's mapped length matches the NGT km within 0.4%.
    lit = []
    for k0, k1 in ((510.9, 511.2), (512.2, 512.4)):
        lit.append(dict(axis='main', start=round(at['WRA']-(k1-509.59)*1000, 1), end=round(at['WRA']-(k0-509.59)*1000, 1), lights='solar lamps on poles, both sides, every 30-40 m',
            source='NGT committee report (solar lights at the cuttings at km 510.9-511.2 and 512.2-512.4)'))

    # Forest. OSM forest/wood polygons are in the tiles; this says what kind of forest
    # the renderer should plant there and along the reserve-forest stretches of track.
    forest = []
    tn = None
    for f in feats['features']:
        if f['kind'] == 'stream' and ('Walayar' in f['tags'].get('name', '') or 'വാളയാർ' in f['tags'].get('name:ml', f['tags'].get('name', ''))):
            g = shape(f['geometry'])
            for name in ('main', 'split8'):
                pts, ch = axes[name]; L_ = LineString(pts[:, [0, 2]]); x = L_.intersection(g)
                if not x.is_empty:
                    q = x if x.geom_type == 'Point' else list(getattr(x, 'geoms', [x]))[0]
                    if q.geom_type == 'Point':
                        s = L_.project(q)
                        if name == 'main' and at['WRA'] < s < at['ETMD']: tn = s
    # IRFCA: line A crosses the state border on its Walayar river bridge beside NH544's
    # border bridge: OSM way 961831849 (it spans the Walayar Lake outflow).
    wb = next((b for b in line_data['bridges'] if '961831849' in b['sources']), None)
    if wb: tn = (wb['start']+wb['end'])/2
    border = [dict(axis='main', s=round(tn, 1) if tn else round(at['WRA']+800, 1), how='A line Walayar river bridge (OSM 961831849) beside the NH544 border bridge (IRFCA)' if tn else 'assumed 0.8 km beyond Walayar')]
    for leg in ('split7', 'split8', 'split9'):
        pass
    forest_kinds = dict(
        kerala_deciduous=dict(trees=['teak', 'Terminalia', 'Lagerstroemia (venteak)', 'Pterocarpus (venghai)', 'Xylia (irul)', 'bamboo clumps'],
            canopy_m=[12, 20], cover=0.7, understorey='lantana 1-3 m, dense', season='green Jun-Nov; yellowing Dec-Feb; largely leafless grey-brown Mar-May',
            source='Walayar hills: deciduous with drier elements, semi-evergreen above 400 m (Univ. of Calicut); Malabar Manual species; canopy height a modelling guess'),
        tn_dry_scrub=dict(trees=['Prosopis juliflora', 'Acacia', 'Albizia', 'Anogeissus', 'scattered teak'], canopy_m=[6, 12], cover=0.45,
            understorey='lantana and dry grass; rocky patches', season='dry brown most of the year; green briefly Oct-Dec',
            source='Madukkarai range (Bolampatti RF): Prosopis and Lantana being cleared beside the track; dry deciduous / scrub-thorn (inference)'),
        teak_plantation=dict(trees=['teak'], canopy_m=[15, 22], cover=0.8, rows=True, understorey='sparse', season='as kerala_deciduous',
            source='Walayar deer park beside NH544: a teak plantation from 1997 (Wikipedia, Walayar)'))
    def stretch(axis, s0, s1, kind, note):
        forest.append(dict(axis=axis, start=round(s0, 1), end=round(s1, 1), kind=kind, sides='both', clearance_m=[10, 15], note=note))
    border_s = border[0]['s']
    stretch('main', at['WRA']-(514.97-509.59)*1000, border_s, 'kerala_deciduous', 'Line A in reserve forest from Chullimada (NGT km 514.97) (TNM21: about 17 km Chullimada-Madukkarai)')
    stretch('main', border_s, at['MDKI'], 'tn_dry_scrub', 'Line A, Tamil Nadu side to Madukkarai')
    for sp in line_data['splits']:
        ax = f"split{sp['slot']}"
        if sp['slot'] == 7: stretch(ax, 0, sp['length_m'], 'kerala_deciduous', 'Line B Kanjikode-Walayar in reserve forest (TNM21, SF: about 23 km Kanjikode-Madukkarai)')
        elif sp['slot'] == 8:
            # Kerala to the river crossing near Walayar, Tamil Nadu beyond: split at a third.
            stretch(ax, 0, sp['length_m']*.3, 'kerala_deciduous', 'Line B north-west loop from Walayar (Kerala)')
            stretch(ax, sp['length_m']*.3, sp['length_m'], 'tn_dry_scrub', 'Line B east along about 10.875 N (Tamil Nadu)')
        else: stretch(ax, 0, sp['length_m'], 'tn_dry_scrub', 'Line B Ettimadai-Madukkarai')
    forest_polygons = {}
    for f in feats['features']:
        if f['kind'] == 'land' and (f['tags'].get('landuse') == 'forest' or f['tags'].get('natural') in ('wood', 'scrub')):
            c = shape(f['geometry']).representative_point()
            kind = 'tn_dry_scrub' if c.x > kr.xy(76.845, 10.86)[0] else 'kerala_deciduous'
            if 'deer' in f['tags'].get('name', '').lower() or f['tags'].get('wood') == 'plantation' or f['tags'].get('landuse') == 'forest' and 'teak' in json.dumps(f['tags']).lower(): kind = 'teak_plantation'
            if c.x > 30000: forest_polygons[f['id']] = kind

    # Elephant structures, fences, towers, boards (research: walayar-ghat.md sections 1, 4, 8).
    legs = {sp['slot']: sp for sp in line_data['splits']}
    elephants = dict(underpasses=[dict(u, axis=f"split{u['split_slot']}") for u in legs[8].get('elephant_underpasses', [])],
        ramps=[dict(axis='split8', start=round(legs[8]['elephant_underpasses'][0]['s']-125, 1), end=round(legs[8]['elephant_underpasses'][0]['s']+125, 1),
            count_each_side=3, note='Project Kaliru: 3 earth ramps each side over 250 m on line B, Madukkarai-Walayar; position assumed beside underpass 1 (MONG 2018)')],
        fences=[
            dict(axis='split7', start=round((legs[7]['length_m']-7100)/2, 1), end=round((legs[7]['length_m']+7100)/2, 1), kind='solar_fence_ground', height_m=1.5,
                note='12 V solar fence, 7.1 km on line B in Kerala (TNM21); centred on the leg (position assumed)'),
            dict(axis='main', start=round(at['WRA']-3200, 1), end=round(at['WRA'], 1), kind='solar_fence_ground', height_m=1.5,
                note='3.2 km on line A in Kerala (TNM21); placed on the approach to Walayar (assumed)'),
            dict(axis='split8', start=round(legs[8]['length_m']*.3, 1), end=round(legs[8]['length_m']*.3+3000, 1), kind='old_rail_fence', height_m=1.8,
                note='Fence of old rails, 3 km on line B in Tamil Nadu (DTNext 2026); position assumed'),
            dict(axis='main', start=round(at['MDKI']-6200, 1), end=round(at['MDKI'], 1), kind='elephant_proof_trench', width_m=2.5, depth_m=2.0, sides='north',
                note='About 12.4 km of trenches in the Madukkarai area (MONG 2017); along both lines near Madukkarai, north side (assumed)')],
        camera_towers=[], boards=[], solar_lamps=[dict(axis='split7', start=0.0, end=round(legs[7]['length_m'], 1), spacing_m=60, note='Solar lights between Kanjikode and Walayar (TNM21)')]+lit,
        alarm_crossing=None)
    # 12 AI towers about 500 m apart over about 7 km of the Tamil Nadu side: 5 on A, 7 on B (DTN26, ETV26).
    for k in range(5): elephants['camera_towers'].append(dict(axis='main', s=round(border_s+600+k*500, 1), side='north', height_m=15, cameras=2, note='AI tower, thermal and normal camera (position along the line assumed)'))
    for k in range(7): elephants['camera_towers'].append(dict(axis='split8', s=round(legs[8]['length_m']*.3+500+k*500, 1), side='north', height_m=15, cameras=2, note='AI tower (position assumed)'))
    for axis, s0 in [('main', line_data['speed_zones'][0]['start'])] + [(f"split{sp['slot']}", 0.0) for sp in line_data['splits'] if sp['slot'] == 7]:
        elephants['boards'].append(dict(axis=axis, s=round(s0-50, 1), text='ELEPHANT ZONE / WHISTLE', kind='warning'))
        elephants['boards'].append(dict(axis=axis, s=round(s0, 1), text='65 DAY / 45 NIGHT 18-06', kind='speed'))
    lcs = [lc for lc in line_data['level_crossings'] if lc['on'] == 'main' and at['KJKD'] < lc['s'] < at['WRA']]
    if lcs: elephants['alarm_crossing'] = dict(axis='main', s=lcs[0]['s'], note='"Honeybee" sound alarm at a level crossing between Kanjikode and Walayar (TNM21); which crossing is not stated')
    border_boards = [dict(axis='main', s=round(border_s-30, 1), text='WELCOME TO TAMIL NADU', facing='eastbound'), dict(axis='main', s=round(border_s+30, 1), text='WELCOME TO KERALA', facing='westbound')]

    # Point features from OSM (wind turbines, towers, peaks) and named industry.
    points = [p for p in feats['points']]
    industry = []
    for f in feats['features']:
        t = f['tags']
        if f['kind'] in ('land', 'building') and (t.get('landuse') in ('industrial', 'quarry') or t.get('man_made') == 'works' or t.get('industrial')) and t.get('name'):
            g = shape(f['geometry']); c = g.representative_point()
            industry.append(dict(osm=f['id'], name=t.get('name'), landuse=t.get('landuse'), industrial=t.get('industrial'), product=t.get('product'), point=[round(c.x, 1), round(c.y, 1)], area_m2=round(g.area)))
    looks = {'cement': 'grey: tall preheater tower, kiln, 4-6 cylindrical silos, conveyor galleries, cement dust on everything nearby (IRFCA 2006)',
        'quarry': 'stepped grey/white limestone benches, haul roads', 'industrial': 'steel-portal sheds, factory walls with gates, stacks'}
    for i in industry:
        n = (i['name'] or '').lower()
        i['look'] = looks['cement'] if ('cement' in n or 'acc' in n or i.get('product') == 'cement') else (looks['quarry'] if i['landuse'] == 'quarry' else looks['industrial'])
    out = dict(about=('Scenery extras for the Palakkad line (rendering only): what the tiles cannot say. Positions are (axis, s): '
        "axis 'main' is lines/palakkad.json's chainage, 'splitN' a line-B leg's (slot N). See docs/palakkad-line.md."),
        state_border=border, border_boards=border_boards, forest_kinds=forest_kinds, forest_stretches=forest, forest_polygons=forest_polygons, earthworks=earthworks,
        elephants=elephants, industry=industry, points=points,
        climate=dict(gradient='wet green west of Walayar, dry brown east (Palakkad plain ~2200 mm, Coimbatore 700-1000 mm)', wind='westerly gap wind 18-22 km/h; wind farms near Kanjikode',
            dust='cement dust brown/grey around Walayar station (IRFCA 2006)'),
        attribution=ATTRIBUTION)
    kr.write_json(SCENERY/'ghat.json', out)
    from collections import Counter
    print('EXTRAS', len(earthworks), 'earthworks', Counter(e['kind'] for e in earthworks), len(forest), 'forest stretches;', len(industry), 'named industry;',
        len(points), 'points; border at', border, flush=True)


def horizon():
    """Distant hills: the horizon tiles (data/terrain/horizon, render only) the
    Palakkad Gap needs that do not exist yet: the Nilgiris and Walayar hills to the
    north, Anamalai and Nelliampathy to the south. Existing tiles are left as they are."""
    import build_horizon as bh
    bh.CACHE = kr.CACHE
    _, main, legs = corridor_lines()
    line = np.concatenate([main[::20]] + [l[::20] for l in legs])
    dem = bh.Srtm()
    lo = line.min(0) - bh.REACH; hi = line.max(0) + bh.REACH
    index = json.loads((bh.OUT/'index.json').read_text(encoding='utf-8'))
    have = {tuple(t) for t in index['tiles']}; new = []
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
    index['tiles'] = index['tiles'] + new
    (bh.OUT/'index.json').write_text(json.dumps(index, indent=1)+'\n')
    print('HORIZON', len(new), 'new horizon tiles', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('step', choices=['extract', 'plan', 'terrain', 'features', 'extras', 'tiles', 'horizon', 'check'])
    step = parser.parse_args().step
    if step == 'check':
        problems = check(read(LINE)); print('\n'.join(problems) or 'OK')
        sys.exit(1 if any(p.startswith('ERROR') for p in problems) else 0)
    dict(extract=extract, plan=plan, terrain=terrain, features=features, extras=extras, tiles=tiles, horizon=horizon)[step]()
