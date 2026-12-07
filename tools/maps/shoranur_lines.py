"""Shoranur junction (M1): the Nilambur branch, the B-cabin chord and the real Shoranur yard.

Three pieces of railway-defining data, each behind its own layout switch:
  data/routes/kerala_coast/lines/nilambur.json         line `nilambur`, slot 3, switch `nilambur_line`
  data/routes/kerala_coast/lines/shoranur_chord.json   line `shoranur_chord`, slot 5, switch `shoranur_chord`
  data/routes/kerala_coast/station_overrides/SRR.json  Shoranur's real yard, built only when
                                                       `nilambur_line`, `palakkad_line` or `shoranur_chord` is on
and scenery only (never in kerala_coast):
  data/routes/kerala_nilambur/{elevation,tiles,index.json}

The mapped track decides (OSM Southern Zone extract of 1 October 2026,
`southern-zone-261001.osm.pbf`). Every position on the coast axis is a coast
chainage of `lines/kozhikode.json` (negative north of Ernakulam). Shoranur's game
throats are longer than the real ones, so junction points sit further out than
the mapped ones and reconstructed links join them to the mapped track: each is
measured and reported.

Steps:
  extract   railway ways and station nodes from the PBF into .local/shoranur/rails.json
            (optional: by default the ready extract .local/rest/rails.json of the main checkout is read)
  survey    Shoranur yard transects, platform extents and the junction geometry -> .local/shoranur/survey.json
  nilambur  the branch -> lines/nilambur.json
  chord     the B-cabin chord, its cabins and the Shoranur overrides -> lines/shoranur_chord.json,
            station_overrides/SRR.json
  check     self-checks on the written files
  terrain   elevation tiles for kerala_nilambur
  features  OSM features in the corridor (heavy: reads the whole extract with areas; take the lock)
  tiles     scenery tiles for kerala_nilambur (heavy)
Needs a 64-bit Python 3.12 with the libraries in .local/kerala-route/python (KERALA_ROUTE_CACHE).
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
from scipy.ndimage import gaussian_filter1d, percentile_filter
from shapely.geometry import LineString, Point, Polygon, box
from shapely.prepared import prep
from shapely.strtree import STRtree

if hasattr(sys.stdout, 'reconfigure'): sys.stdout.reconfigure(encoding='utf-8')
kr.PBF = kr.CACHE/'southern-zone-261001.osm.pbf'
COAST = ROOT/'data/routes/kerala_coast'
NIL_LINE = COAST/'lines/nilambur.json'
CHORD_LINE = COAST/'lines/shoranur_chord.json'
SRR_OVERRIDE = COAST/'station_overrides/SRR.json'
SCENERY = ROOT/'data/routes/kerala_nilambur'
WORK = ROOT/'.local/shoranur'
RAILS = Path(os.environ.get('SHORANUR_RAILS', WORK/'rails.json' if (WORK/'rails.json').exists() else kr.CACHE.parent/'rest/rails.json'))
BBOX = (75.55, 9.85, 77.10, 11.45)
ATTRIBUTION = 'Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.'
SPACING = 5.3
STEM = 60.0          # junction stem beyond a throat's outermost crossover (kerala_coast.gd _junction)
LEAD = 138.0         # junction lead from the stem's joint to the junction point (as Kottayam's)
NIL_SLOT, CHORD_SLOT = 3, 5
CANT_SPEED, CURVE_CHORD = 4.18, 50.0

# ---- Nilambur branch: code: (name, research km from SRR, platforms (research), OSM railway, class)
NIL_STATIONS = {
    'VDKS': ('Vadanamkurissi', 4.3, 1, 'halt'), 'VPZ': ('Vallapuzha', 10.4, 1, 'halt'),
    'KZC': ('Kulukkallur', 14.0, 1, 'halt'), 'CQA': ('Cherukara', 20.6, 1, 'halt'),
    'AAM': ('Angadippuram', 27.7, 2, 'roadside'), 'PKQ': ('Pattikkad', 33.3, 1, 'halt'),
    'MLTR': ('Melattur', 40.5, 2, 'roadside'), 'TUV': ('Tuvvur', 46.9, 1, 'halt'),
    'TDPM': ('Thodiyapulam', 51.2, 1, 'halt'), 'VNB': ('Vaniyambalam', 55.5, 2, 'roadside'),
    'NIL': ('Nilambur Road', 66.1, 2, 'roadside')}
# Malayalam: Malayalam Wikipedia titles via C:/w/shared/research/stations.md (PKQ not found: draft).
NIL_LOCAL = {'VDKS': 'വാടാനംകുറിശ്ശി', 'VPZ': 'വല്ലപ്പുഴ', 'KZC': 'കുലുക്കല്ലൂർ', 'CQA': 'ചെറുകര', 'AAM': 'അങ്ങാടിപ്പുറം',
    'PKQ': 'പട്ടിക്കാട്', 'MLTR': 'മേലാറ്റൂർ', 'TUV': 'തുവ്വൂർ', 'TDPM': 'തൊടിയപ്പുലം', 'VNB': 'വാണിയമ്പലം', 'NIL': 'നിലമ്പൂർ റോഡ്'}
NIL_LOCAL_DRAFT = {'PKQ'}
# Hindi: no source found for any branch halt (research); these are drafts to check against board photos.
NIL_HINDI = {'VDKS': 'वाडानांकुरिश्शी', 'VPZ': 'वल्लप्पुझा', 'KZC': 'कुलुक्कल्लूर', 'CQA': 'चेरुकरा', 'AAM': 'अंगाडिप्पुरम',
    'PKQ': 'पट्टिक्काड', 'MLTR': 'मेलाट्टूर', 'TUV': 'तुव्वूर', 'TDPM': 'तोडियप्पुलम', 'VNB': 'वाणियम्बलम', 'NIL': 'निलम्बूर रोड'}
# Crossing loops. AAM: mapped (OSM). MLTR, VNB: reconstructed from the research (crossing stations
# reported built or under commissioning 2025-26, not yet on the 1 October 2026 map). KZC: under
# construction (2nd platform), left as a halt.
NIL_LOOPS = {'AAM': 'mapped', 'MLTR': 'research', 'VNB': 'research'}
NIL_SPEED = 85.0     # English Wikipedia (Malayalam Wikipedia: 90)
NIL_BEYOND = 200.0   # at least this much reconstructed straight beyond the mapped end of track at Nilambur Road
NIL_BUFFER = 300.0   # the builder's buffer stops stand this far beyond the terminus throat (rest-of-map.md, terminus)
NIL_XOVER = 245.0    # ... and the throat ends at the outer crossover, 245 m beyond the fan (core, 4 Dec: Kerala._crossovers)
# The branch crosses laterite hills: the coast's 225 m smoothing left the SRTM profile at the grade cap in 50
# places. A wider window (800 m percentile, 450 m Gaussian) and a 1 in 100 cap (assumed: the line's ruling
# gradient was not found) stand for the real cuttings and banks.
NIL_GRADE_CAP = 0.010

# ---- the chord and its cabins
SRRB_REAL_FROM_SRR = 1230.0   # official map: SRRB 1.23 km from SRR on the Thrissur line
CABIN_HALF = 260.0            # a cabin's two running roads: long enough for the 210 m starter signals
CABIN_XOVER = 245.0           # a double throat's crossovers beyond the fan (kerala_coast.gd _crossovers, 5.3 m spacing)
PALAKKAD_FALLBACK = Path(os.environ.get('PALAKKAD_LINE', 'C:/w/rest-palakkad/data/routes/kerala_coast/lines/palakkad.json'))
# A cabin's roads in the game (core, 4 Dec): 520 m from the cabin to each fan, the
# standard half: shorter roads leave no room for a train to wait between the
# starters (the dispatcher will not route a train into them). The cabins keep the
# places worked out above with CABIN_HALF + CABIN_XOVER of room on the junction
# side: they have no crossovers at that end (`crossovers: ["R"]`), so the fan stands
# where the outer crossover was meant to be, 15 m nearer.
CABIN_ROADS = 520.0
BRIDGE_CLEAR = 15.0           # B cabin's first turnout this far beyond the Bharathapuzha bridge's end
# Shoranur's east throat with the Palakkad line: the east fan where the mapped platform roads end and the Thrissur
# and Palakkad legs part (node 5996298187, +597.8 m), instead of the symmetric 782.5 m.
YARD_HALF_R = 600.0
# With the Palakkad line: the real single east end (lines/palakkad.json, junctions[0]; palakkad_line.py SRR_FAN_R/SRR_LEAD_R).
SRR_FAN_R = 440.0
SRR_LEAD_R = 100.0

def read(path): return json.loads(Path(path).read_text(encoding='utf-8'))

def smoothstep(t):
    t = np.clip(t, 0.0, 1.0); return t*t*(3-2*t)

def ladder_span(a, b):
    """kerala_coast.gd _ladder_span."""
    o = abs(b-a); return max(100.0, max(o*13.0, math.sqrt(6.0*o*250.0)))

def yard_half(roads):
    """kerala_coast.gd: 520 m plus the longest lane ladder (the last two roads of a lane share a node)."""
    longest = 0.0
    for lane in ('D', 'U'):
        rs = [r for r in roads if r['lane'] == lane and not r.get('storage')]
        longest = max(longest, sum(ladder_span(rs[j]['offset'], rs[j+1]['offset']) for j in range(max(0, len(rs)-2))))
    return 520.0+longest

def heading_deg(a, b):
    """Compass heading from a to b (x east, z south)."""
    return math.degrees(math.atan2(b[0]-a[0], -(b[1]-a[1]))) % 360

def radius_profile(pts, chord=CURVE_CHORD, step=5.0):
    """Radius at each sample over +-chord (as kerala_coast.gd curve_zones)."""
    k = max(1, int(round(chord/step))); out = np.full(len(pts), np.inf)
    for i in range(k, len(pts)-k):
        a, b, c = pts[i-k], pts[i], pts[i+k]
        area = abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))*.5
        if area > 1e-6: out[i] = math.dist(a, b)*math.dist(b, c)*math.dist(c, a)/(4*area)
    return out

def curve_zones(pts, chain, line_speed):
    r = radius_profile(pts); limit = np.maximum(30.0, np.floor(CANT_SPEED*np.sqrt(r)/5.0)*5.0)
    runs = []; cur = None
    for i in range(len(pts)):
        if limit[i] < line_speed:
            if cur is None: cur = dict(start=chain[i], end=chain[i], limit=limit[i], radius=r[i])
            cur['end'] = chain[i]; cur['limit'] = min(cur['limit'], limit[i]); cur['radius'] = min(cur['radius'], r[i])
        elif cur is not None: runs.append(cur); cur = None
    if cur is not None: runs.append(cur)
    merged = []
    for z in runs:
        z = dict(start=z['start']-40, end=z['end']+40, limit=z['limit'], radius=z['radius'])
        if merged and z['start']-merged[-1]['end'] < 200:
            merged[-1]['end'] = z['end']; merged[-1]['limit'] = min(merged[-1]['limit'], z['limit']); merged[-1]['radius'] = min(merged[-1]['radius'], z['radius'])
        else: merged.append(z)
    return [dict(start=round(float(max(0, z['start'])), 1), end=round(float(min(chain[-1], z['end'])), 1), limit=float(z['limit']), min_radius_m=round(float(z['radius']))) for z in merged]

def rail_profile(pts, chain, dem, window=81, sigma=45):
    ground = dem.sample(pts[:, 0], pts[:, 1])
    rail = gaussian_filter1d(percentile_filter(ground, 25, size=window), sigma, mode='nearest')+1.2
    return np.maximum(rail, 4.5), ground

def grade_limit(rail, chain, cap=0.0125):
    for _ in range(2):
        for i in range(1, len(rail)): rail[i] = min(rail[i], rail[i-1]+cap*(chain[i]-chain[i-1]))
        for i in range(len(rail)-2, -1, -1): rail[i] = min(rail[i], rail[i+1]+cap*(chain[i+1]-chain[i]))
    return rail

def gradient_runs(rail, chain, step=500.0):
    """Mean grade over successive `step` lengths (per mille; + rising with chainage), merged where equal to 1 per mille."""
    out = []; s = 0.0
    while s < chain[-1]-1:
        e = min(chain[-1], s+step)
        g = (np.interp(e, chain, rail)-np.interp(s, chain, rail))/(e-s)*1000
        g = round(float(g), 1)
        if out and abs(out[-1]['per_mille']-g) <= 1.0 and abs(g) < 1.0 and abs(out[-1]['per_mille']) < 1.0:
            out[-1]['end'] = round(e, 1)
        else: out.append(dict(start=round(s, 1), end=round(e, 1), per_mille=g))
        s = e
    return out


class Rails:
    """The mapped railway: ways, stations and a track graph (service tracks cost 5x)."""
    def __init__(self, path=RAILS):
        self.data = read(path); self.source = self.data.get('source', ''); self.md5 = self.data.get('md5', '')
        self.ways = {w['id']: w for w in self.data['ways']}
        self.graph = defaultdict(list); self.points = {}; self.segments = {}
        for w in self.data['ways']:
            if w['tags'].get('railway') != 'rail' or w['tags'].get('gauge', '1676') != '1676': continue
            pen = 5.0 if w['tags'].get('service') else 1.0
            for n, p in zip(w['nodes'], w['points']): self.points[n] = p
            for a, b in zip(w['nodes'], w['nodes'][1:]):
                d = math.dist(self.points[a], self.points[b])
                self.graph[a].append((b, d*pen)); self.graph[b].append((a, d*pen)); self.segments[min(a, b), max(a, b)] = w
        self.stations = {}
        for s in self.data['stations']:
            ref = s['tags'].get('ref')
            if ref and s['tags'].get('station') != 'subway' and ref not in self.stations: self.stations[ref] = s
        tr = [w for w in self.data['ways'] if w['tags'].get('railway') in ('rail', 'platform')]
        self.tway = tr
        self.tgeom = [LineString(w['points']) if (w['tags'].get('railway') == 'rail' or w['nodes'][0] != w['nodes'][-1]) else Polygon(w['points']).exterior for w in tr]
        self.tree = STRtree(self.tgeom)

    def nearest(self, p, usage=None):
        best = None
        for w in self.data['ways']:
            t = w['tags']
            if t.get('railway') != 'rail' or t.get('service'): continue
            if usage and t.get('usage') != usage: continue
            for n, q in zip(w['nodes'], w['points']):
                d = math.dist(p, q)
                if best is None or d < best[0]: best = (d, n)
        return best[1]

    def turn_ok(self, u, v, x):
        P = self.points
        a1 = (P[v][0]-P[u][0], P[v][1]-P[u][1]); a2 = (P[x][0]-P[v][0], P[x][1]-P[v][1])
        den = math.hypot(*a1)*math.hypot(*a2)
        return den == 0 or (a1[0]*a2[0]+a1[1]*a2[1])/den >= .5

    def search(self, start, end):
        first = (None, start); queue = [(0, first)]; dist = {first: 0}; prev = {}; goal = None
        while queue:
            d, state = heapq.heappop(queue)
            if state[1] == end: goal = state; break
            if d > dist[state]: continue
            for nxt, cost in self.graph[state[1]]:
                if state[0] is not None and not self.turn_ok(state[0], state[1], nxt): cost += 5000.0
                f = (state[1], nxt)
                if d+cost < dist.get(f, float('inf')): dist[f] = d+cost; prev[f] = state; heapq.heappush(queue, (d+cost, f))
        if goal is None: raise ValueError(f'Disconnected OSM railway: {start} to {end}')
        part = []
        while goal != first: part.append(goal[1]); goal = prev[goal]
        return part[::-1]

    def route(self, nodes):
        path = [nodes[0]]
        for end in nodes[1:]:
            part = self.search(path[-1], end)
            while len(path) > 1 and part and path[-2] == part[0]: path.pop(); part.pop(0)
            path.extend(part)
        for u, v, x in zip(path, path[1:], path[2:]):
            if not self.turn_ok(u, v, x): print('SHARP TURN left in the selected path at', self.points[v], flush=True)
        return path

    def cross(self, line, s, half=130.0):
        """Tracks and platform edges crossed by a transect at s along `line` (offset + right of increasing s)."""
        p = np.array(line.interpolate(s).coords[0]); v = np.array(line.interpolate(s+10).coords[0])-np.array(line.interpolate(max(0, s-10)).coords[0])
        v /= np.linalg.norm(v); n = np.array([-v[1], v[0]])
        axis = LineString([p-n*half, p+n*half]); out = []
        for ix in self.tree.query(axis, predicate='intersects'):
            g = self.tgeom[ix].intersection(axis)
            for q in ([g] if g.geom_type == 'Point' else list(getattr(g, 'geoms', []))):
                if q.geom_type != 'Point': continue
                w = self.tway[ix]; t = w['tags']
                out.append(dict(offset=round(float(np.dot(np.array(q.coords[0])-p, n)), 2), osm_way=w['id'],
                    kind='platform' if t.get('railway') == 'platform' else (t.get('service') or t.get('usage') or 'main'),
                    ref=t.get('ref', t.get('name', ''))))
        return sorted(out, key=lambda r: r['offset'])


class Coast:
    """The coast axis north of Ernakulam (lines/kozhikode.json), in coast chainage."""
    def __init__(self):
        k = read(COAST/'lines/kozhikode.json'); self.k = k
        self.pts = np.asarray(k['alignment'], dtype=float); self.chain = np.asarray(k['chainage'], dtype=float)
        self.xz = self.pts[:, [0, 2]]
        self.cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(self.xz, axis=0), axis=1))]
        self.line = LineString(self.xz)
        self.station = {s['code']: s for s in k['stations']}
        self.ops = {o['code']: o for o in k['operations']['stations']}
        self.bridges = k['bridges']

    def xz_at(self, s): return np.array([np.interp(s, self.chain, self.pts[:, 0]), np.interp(s, self.chain, self.pts[:, 2])])
    def y_at(self, s): return float(np.interp(s, self.chain, self.pts[:, 1]))

    def tangent(self, s):
        d = self.xz_at(s+2.5)-self.xz_at(s-2.5); return d/np.linalg.norm(d)

    def point(self, s, lateral):
        """As kerala_coast.gd point(s, offset): lateral + is right of increasing chainage."""
        t = self.tangent(s); return self.xz_at(s)+np.array([-t[1], t[0]])*lateral

    def frame(self, p):
        """(coast s, lateral) of a plan point."""
        at = self.line.project(Point(p)); s = float(np.interp(at, self.cum, self.chain))
        t = self.tangent(s); q = self.xz_at(s)
        return s, float(np.dot(np.asarray(p)-q, np.array([-t[1], t[0]])))

    def throat(self, code):
        """Shoranur-style throat positions (kerala_coast.gd _station/_crossovers): fan nodes and outer crossover nodes."""
        st = self.station[code]; roads = self.ops[code]['roads']; s = st['s']; yh = yard_half(roads)
        span = ladder_span(roads[0]['offset'], roads[1]['offset'])
        return dict(s=s, yard_half=yh, span=span, LD_fan=s-yh, RD_fan=s+yh,
            X_LD1=s-yh-(45+2*span), X_LU1=s-yh-(45+span), X_RD1=s+yh+(45+span), X_RU1=s+yh+(45+2*span))


def stretch_real(points, path_nodes):
    raw = np.array([points[n] for n in path_nodes])
    rcum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(raw, axis=0), axis=1))]
    rs = np.r_[np.arange(0, rcum[-1], 5.0), rcum[-1]]
    return np.stack([np.interp(rs, rcum, raw[:, i]) for i in range(2)], axis=1), rs, rcum


def spans_along(R, path, line, flip=False):
    """Mapped bridges and tunnels on the selected path, as intervals of `line` (a way only partly on the line,
    as the east Bharathapuzha bridge under the chord's first 110 m, counts for the part it shares)."""
    spans = []; seen = set()
    zone = line.buffer(12.0)
    for a_node, b_node in zip(path, path[1:]):
        w = R.segments[min(a_node, b_node), max(a_node, b_node)]
        if not (w['tags'].get('bridge') or w['tags'].get('tunnel')) or w['id'] in seen: continue
        seen.add(w['id'])
        part = LineString(w['points']).intersection(zone)
        if part.is_empty or part.length < 3: continue
        ends = [Point(c) for g in getattr(part, 'geoms', [part]) for c in (g.coords[0], g.coords[-1])]
        at = [line.project(e) for e in ends]
        spans.append(dict(start=round(min(at), 3), end=round(max(at), 3), osm_id=w['id'], tags=w['tags']))
    spans.sort(key=lambda sp: sp['start'])
    bridges = []
    for sp in spans:
        if sp['tags'].get('bridge') and sp['tags'].get('bridge') != 'no':
            br = dict(start=round(max(0.0, sp['start']-6), 3), end=round(min(line.length, sp['end']+6), 3), mapped_bridge=True, sources=[str(sp['osm_id'])], water_height=None)
            if sp['tags'].get('name'): br['name'] = sp['tags']['name']
            if bridges and br['start'] <= bridges[-1]['end']:
                bridges[-1]['end'] = max(bridges[-1]['end'], br['end']); bridges[-1]['sources'] += br['sources']
            else: bridges.append(br)
    return spans, bridges


def speed_zones(R, path, line, line_speed):
    """Mapped maxspeed below the line speed along the path (OSM maxspeed tags)."""
    runs = []
    for a_node, b_node in zip(path, path[1:]):
        w = R.segments[min(a_node, b_node), max(a_node, b_node)]
        ms = w['tags'].get('maxspeed', '')
        try: v = float(ms.split()[0])
        except (ValueError, IndexError): continue
        if v >= line_speed: continue
        pa = Point(R.points[a_node]); pb = Point(R.points[b_node])
        if line.distance(pa) > 40 or line.distance(pb) > 40: continue
        lo, hi = sorted([line.project(pa), line.project(pb)])
        if runs and runs[-1]['limit'] == v and lo-runs[-1]['end'] < 50: runs[-1]['end'] = max(runs[-1]['end'], hi); runs[-1]['ways'].add(w['id'])
        else: runs.append(dict(start=lo, end=hi, limit=v, ways={w['id']}))
    return [dict(start=round(r['start'], 1), end=round(r['end'], 1), limit=r['limit'], source='OSM maxspeed', osm_ways=sorted(r['ways'])) for r in runs if r['end']-r['start'] > 20]


# ------------------------------------------------------------------------------------------ extract
def extract():
    import osmium
    kr.BBOX = BBOX
    handler = kr.RailExtract()
    handler.apply_file(str(kr.PBF), locations=True, idx='flex_mem', filters=[osmium.filter.KeyFilter('railway')])
    md5 = Path(str(kr.PBF)+'.md5').read_text().split()[0]
    kr.write_json(WORK/'rails.json', dict(source=kr.PBF.name, md5=md5, bbox=BBOX, ways=handler.ways, stations=handler.stations))
    print(len(handler.ways), 'ways;', len(handler.stations), 'stations')


# ------------------------------------------------------------------------------------------- survey
# Mapped nodes of the Shoranur triangle (checked 4 December 2026 on the 1 October extract).
NODE = dict(
    east_split=5996298187,      # end of the platform roads: the Thrissur leg (635768015) and the Palakkad leg (1180723011) part
    palakkad_leg=5996987806,    # Palakkad leg: the south platform roads' track (1316519436) joins; single (827738579) onwards
    b_cabin=571782439,          # Thrissur leg (single, 635768027) meets the chord's west track (827738577) and the west Bharathapuzha bridge track (827738583)
    leg_crossover=5996297905,   # Palakkad leg (827738579) -> crossover 635768007 -> the chord's north track 380921196 (east junction)
    east_junction=5996297904,   # where that crossover lands on 380921196
    chord_east_bridge=3842161530,  # chord's east track meets the east Bharathapuzha bridge (380920567)
    nil_west_link=5026951315,   # last mapped link (635768024) from the west yard onto the Nilambur branch (57373433)
    nil_east_end=5996297963)    # the branch way 57373433 starts at the yard's east end (it runs past platform 1)

def survey():
    R = Rails(); C = Coast(); th = C.throat('SRR'); S = th['s']
    out = dict(source=R.source, md5=R.md5, srr=dict(s=S, yard_half=th['yard_half'], throat=th))
    print(f"SRR coast s {S:.1f}; game yard_half {th['yard_half']:.1f}; outer crossovers L {th['X_LD1']-S:+.1f}, R D {th['X_RD1']-S:+.1f}, R U {th['X_RU1']-S:+.1f} m from the station")
    nodes = {}
    for key, n in NODE.items():
        p = R.points[n]; s, lat = C.frame(p)
        nodes[key] = dict(node=n, point=[round(p[0], 3), round(p[1], 3)], ll=None, coast_s=round(s, 1), from_srr=round(s-S, 1), lateral=round(lat, 1))
        print(f'  {key:18s} node {n}: {s-S:+8.1f} m from SRR, lateral {lat:+7.1f}')
    out['nodes'] = nodes
    # Headings of the legs where they part.
    def head_of(way_id, at_node, away=True):
        w = R.ways[way_id]; i = w['nodes'].index(at_node); j = i+1 if i+1 < len(w['nodes']) else i-1
        return round(heading_deg(R.points[at_node], R.points[w['nodes'][j]]), 1)
    out['headings'] = dict(thrissur_leg_at_split=head_of(635768015, NODE['east_split']), palakkad_leg_at_split=head_of(1180723011, NODE['east_split']),
        palakkad_leg_single=head_of(827738579, NODE['palakkad_leg']), chord_at_b_cabin=head_of(827738577, NODE['b_cabin']),
        thrissur_at_b_cabin=head_of(827738583, NODE['b_cabin']))
    print('  headings', out['headings'])
    # Lengths of the triangle's sides along the mapped track.
    def along(a, b):
        p = R.route([a, b]); return round(sum(math.dist(R.points[u], R.points[v]) for u, v in zip(p, p[1:])), 1)
    out['sides'] = dict(split_to_b_cabin=along(NODE['east_split'], NODE['b_cabin']), split_to_east_junction=along(NODE['east_split'], NODE['east_junction']),
        b_cabin_to_east_junction=along(NODE['b_cabin'], NODE['east_junction']), srr_node_to_b_cabin=round(nodes['b_cabin']['from_srr'], 1))
    print('  triangle sides (m along the mapped track)', out['sides'])
    # Yard transects across the platforms.
    trans = {}
    for r in range(-700, 701, 100):
        cut = R.cross(C.line, float(np.interp(S+r, C.chain, C.cum)), 140)
        trans[r] = cut
        print(f'  {r:+5d}: ' + '  '.join(f"{c['offset']:+.1f}{'P' if c['kind']=='platform' else c['kind'][:2]}" for c in cut))
    out['transects'] = trans
    plats = []
    for w in R.data['ways']:
        if w['tags'].get('railway') != 'platform': continue
        pts = np.array(w['points'])
        if np.min(np.linalg.norm(pts-np.array(R.stations['SRR']['point']), axis=1)) > 700: continue
        fr = np.array([C.frame(p) for p in pts])
        plats.append(dict(osm_way=w['id'], ref=w['tags'].get('ref', w['tags'].get('name', '')), s_from=round(float(fr[:, 0].min()-S), 1), s_to=round(float(fr[:, 0].max()-S), 1),
            lateral_from=round(float(fr[:, 1].min()), 1), lateral_to=round(float(fr[:, 1].max()), 1)))
    out['platforms'] = sorted(plats, key=lambda p: p['lateral_from'])
    for p in out['platforms']: print('  platform', p)
    # The Nilambur branch beside the coast line, west of the station.
    br = np.array(R.ways[57373433]['points']); prof = []
    for p in br:
        s, lat = C.frame(p)
        if S-4000 < s < S+600: prof.append((round(s-S), round(lat, 1)))
    out['nilambur_profile'] = prof
    print('  Nilambur branch (from SRR, lateral):', prof[::4])
    WORK.mkdir(parents=True, exist_ok=True)
    kr.write_json(WORK/'survey.json', out)


# ----------------------------------------------------------------------------------------- nilambur
def nil_roads(code, R, line, s_at, kind):
    """Station roads from the mapped cross-sections (station_operations.py method) and the research."""
    st = R.stations[code]
    cuts = {ds: R.cross(line, s_at+ds, 60) for ds in range(-300, 301, 50)}
    plats = [c for cut in cuts.values() for c in cut if c['kind'] == 'platform']
    tracks = {}
    for cut in cuts.values():
        for c in cut:
            if c['kind'] == 'platform' or abs(c['offset']) < 1.0: continue
            tracks.setdefault(c['osm_way'], []).append(c['offset'])
    p0 = np.array(line.interpolate(s_at).coords[0]); v = np.array(line.interpolate(s_at+10).coords[0])-np.array(line.interpolate(s_at-10).coords[0]); v /= np.linalg.norm(v)
    node_lat = float(np.dot(np.asarray(st['point'])-p0, np.array([-v[1], v[0]])))
    plat_lats = [c['offset'] for c in plats]
    # Platform areas within 400 m (small ones are missed by the transects): their centres' side of the line.
    areas = []
    for w in R.data['ways']:
        if w['tags'].get('railway') != 'platform': continue
        P = np.array(w['points']); c = P.mean(axis=0)
        if np.linalg.norm(c-np.asarray(st['point'])) > 400: continue
        at = line.project(Point(c)); q = np.array(line.interpolate(at).coords[0])
        tv = np.array(line.interpolate(at+3).coords[0])-np.array(line.interpolate(at-3).coords[0]); tv /= np.linalg.norm(tv)
        areas.append((w['id'], round(float(np.dot(c-q, [-tv[1], tv[0]])), 1), round(at-s_at)))
    near = [a for a in areas if abs(a[1]) < 12]
    main_side = (-1 if near[0][1] < 0 else 1) if near else (-1 if node_lat < 0 else 1)
    if near: evidence_main = f'OSM: the branch track; platform area {near[0][0]} centred {near[0][1]:+.1f} m from it'
    elif abs(node_lat) > 3: evidence_main = f"OSM: the branch track; no platform mapped: platform on the station node's side ({node_lat:+.1f} m)"
    else: evidence_main = 'OSM: the branch track; no platform mapped and the station node is on the track: platform side not known (west/left chosen)'
    main = dict(offset=0.0, road=1, lane='D', service='main', platform_side=main_side, platform_width=3.43, evidence=evidence_main)
    if code not in NIL_LOOPS and code != 'NIL':
        main['lane'] = 'D'
        return [main], dict(tracks={str(k): sorted(set(round(o, 1) for o in v)) for k, v in tracks.items()}, node_lateral=round(node_lat, 1), platform_areas=areas)
    roads = [main]
    if code == 'AAM':
        # Mapped: loop way 405411472 at +4.1 m (island platform 2 beyond it, +5.8..+11.5) and a goods siding 405411471 at +13.6..+14.6 m (FCI godown).
        roads.append(dict(offset=SPACING, road=2, lane='U', service='loop', platform_side=1, platform_width=3.43, mapped_offset=4.1,
            evidence='OSM siding 405411472 at +4.1 m with island platform 2 (OSM 405411467, +5.8..+11.5 m) beyond it; widened to the game spacing'))
        roads.append(dict(offset=15.5, road=3, lane='U', service='siding', storage=True, platform_side=-1, platform_width=0, mapped_offset=14.2,
            evidence="OSM siding 405411471 at +13.6..+14.6 m behind the island: the goods siding (research: FCI godown). Storage road, not a passing loop"))
    elif code in ('MLTR', 'VNB'):
        side = -main_side
        roads.append(dict(offset=side*SPACING, road=2, lane='U', service='loop', platform_side=side, platform_width=3.43,
            evidence=('Reconstructed. Not on the 1 October 2026 map. Research: ' + ('Melattur crossing station with a new 24-coach platform, "due next month" (Onmanorama, 8 Oct 2026)' if code == 'MLTR'
                      else 'crossing-station construction inspected January 2025 (Onmanorama); 2 platforms, footbridge')) + '. Loop on the side away from the mapped platform; side and length not surveyed'))
    elif code == 'NIL':
        # Mapped at the platforms: main (0), sidings at -3.5, -8.6 and -14.0 m; platform 1 at +1.9..+7.7 m faces the main,
        # platform 2 at -25.6..-19.6 m faces the -14.0 m road.
        main['platform_side'] = 1
        main['evidence'] = 'OSM branch way 477807673; platform 1 (OSM 863446421/863446422) at +1.9..+7.7 m faces it'
        roads.append(dict(offset=-SPACING, road=2, lane='U', service='loop', platform_side=-1, platform_width=0, mapped_offset=-3.5,
            evidence='OSM siding 639768794 at -3.5..-4.3 m: the run-round loop (research: 4 tracks, run-round possible)'))
        roads.append(dict(offset=-2*SPACING, road=3, lane='U', service='siding', platform_side=-1, platform_width=0, mapped_offset=-8.6,
            evidence='OSM siding 639768793 at -8.5..-8.6 m (stabling)'))
        roads.append(dict(offset=-15.9, road=4, lane='U', service='loop', platform_side=-1, platform_width=3.43, mapped_offset=-14.0,
            evidence='OSM siding 1517673994 at -14.0 m; platform 2 (OSM, -25.6..-19.6 m) faces it'))
    return roads, dict(tracks={str(k): sorted(set(round(o, 1) for o in v)) for k, v in tracks.items()}, node_lateral=round(node_lat, 1), platform_areas=areas)


def ld_setback(C, th, branch_xz, margin=10.0):
    """Smallest depot_setback for Shoranur's north-side (LD) stabling fan clear of the branch.
    The fan (kerala_coast.gd _depot_exit/_depot_fan, dir -1): junction J at X_LD1-back on the Down line,
    lead to a gate 380 m further out at -85.3 m, four roads to 1580+30r m beyond J at -85.3..-121.3 m."""
    fr = np.array([C.frame(p) for p in branch_xz])
    def fan(back):
        J = th['X_LD1']-back; polys = []
        lead = [(J-t*380, -5.3-80*float(smoothstep(t))) for t in np.linspace(0, 1, 40)]
        polys.append(lead)
        for r in range(1, 5):
            lat = -5.3-(80+(5-r)*9); polys.append([(J-380, -85.3), (J-380-195, lat), (J-1580-30*r, lat)])
        return polys
    for back in np.arange(220.0, 4000.0, 10.0):
        ok = True
        for poly in fan(back):
            ls = LineString(poly)
            near = fr[(fr[:, 0] > min(p[0] for p in poly)-200) & (fr[:, 0] < max(p[0] for p in poly)+200)]
            if len(near) and min(ls.distance(Point(q)) for q in near) < margin: ok = False; break
        if ok: return float(back), fan(back)
    raise ValueError('no setback clears the branch')


def nilambur():
    R = Rails(); C = Coast(); dem = kr.Elevation(); th = C.throat('SRR'); S = th['s']
    # Junction point: Kottayam's arrangement at Shoranur's west (L) throat on the Down line (north side, where the
    # mapped branch runs): stem STEM beyond the outer crossover, lead LEAD, point 5.3 m outside the Down line.
    P_s = th['X_LD1']-STEM-LEAD; P_lat = -SPACING-SPACING
    junction = dict(end='start', station='SRR', throat='L', lane='D', stem=STEM, other_s=round(P_s, 3), other_lateral=P_lat, heading=-1, tag='N', single=True)
    # The mapped branch from beside the coast line west of the yard to the end of track at Nilambur Road.
    start = R.nearest(C.point(P_s-500, -18.0).tolist(), usage='branch')
    anchors = [start]+[R.nearest(R.stations[c]['point'], usage='branch') for c in NIL_STATIONS]
    path = R.route(anchors)
    # On beyond Nilambur Road to the end of the mapped track.
    tail = path[-1]; seen = set(path)
    while True:
        nxt = [m for m, _ in R.graph[tail] if m not in seen and not R.segments[min(tail, m), max(tail, m)]['tags'].get('service')
               and R.turn_ok(path[-2], tail, m)]
        if not nxt: break
        path.append(nxt[0]); seen.add(nxt[0]); tail = nxt[0]
    real, rs, rcum = stretch_real(R.points, path)
    fr = np.array([C.frame(p) for p in real])
    # Join: the first mapped sample at least JOIN m beyond the junction point (towards Nilambur), beside the coast line.
    JOIN = 400.0
    j = int(np.argmax(fr[:, 0] <= P_s-JOIN)); lat_j = fr[j, 1]
    near = []
    for s in np.arange(P_s, fr[j, 0], -5.0):
        t = (P_s-s)/(P_s-fr[j, 0]); near.append(C.point(s, P_lat+(lat_j-P_lat)*float(smoothstep(t))).tolist())
    plan_pts = np.array(near+real[j:].tolist())
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(plan_pts, axis=0), axis=1))]
    samples = np.r_[np.arange(0, cum[-1], 5.0), cum[-1]]
    linear = np.stack([np.interp(samples, cum, plan_pts[:, i]) for i in range(2)], axis=1)
    # 40 m Gaussian as the coast, none at the junction point, full beyond 300 m.
    target = gaussian_filter1d(linear, 8.0, axis=0, mode='nearest')
    taper = smoothstep(samples/300.0)[:, None]
    smooth = linear+(target-linear)*taper
    # Reconstructed straight beyond the mapped end of track, to the builder's buffer stops 300 m beyond the throat.
    d_end = smooth[-1]-smooth[-5]; d_end /= np.linalg.norm(d_end)
    mapped_end = float(np.r_[0, np.cumsum(np.linalg.norm(np.diff(smooth, axis=0), axis=1))][-1])
    nil_at = LineString(smooth).project(Point(R.stations['NIL']['point']))
    nil_yh = yard_half(nil_roads('NIL', R, LineString(smooth), nil_at, 'roadside')[0])
    beyond = max(NIL_BEYOND, nil_at+nil_yh+NIL_XOVER+NIL_BUFFER+30.0-mapped_end)
    extra = [smooth[-1]+d_end*k for k in np.arange(5.0, beyond+.1, 5.0)]
    smooth = np.vstack([smooth, extra])
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(smooth, axis=0), axis=1))]
    line = LineString(smooth)
    print(f'junction point coast s {P_s:.1f} ({P_s-S:+.1f} m from SRR), lateral {P_lat}; joins the mapped branch {rs[j]:.0f} m along it at lateral {lat_j:+.1f}', flush=True)
    print('largest plan smoothing', round(float(np.linalg.norm(smooth[:len(linear)]-linear, axis=1).max()), 2), 'm', flush=True)
    # Rail heights: the coast's at the junction and beside it, SRTM-derived beyond.
    rail, ground = rail_profile(smooth, chain, dem, window=161, sigma=90)
    sfr = np.array([C.frame(p) for p in smooth[:int(4000/5)]])
    for i, (s_c, lat) in enumerate(sfr):
        w = float(smoothstep((60.0-abs(lat))/40.0))
        rail[i] = w*C.y_at(s_c)+(1-w)*rail[i]
    rail[0] = C.y_at(P_s)
    rail = grade_limit(rail, chain, NIL_GRADE_CAP)
    grade = np.abs(np.diff(rail)/np.maximum(np.diff(chain), 1e-6)).max()
    fill = rail-1.2-ground
    print(f'alignment {chain[-1]/1000:.3f} km (mapped end of track at {mapped_end/1000:.3f}); rail {rail.min():.1f}..{rail.max():.1f} m; steepest {grade*100:.2f}%; '
          f'at the cap over {np.mean(np.abs(np.diff(rail)/np.maximum(np.diff(chain), 1e-6)) > NIL_GRADE_CAP*.98)*100:.0f}% of the line; deepest cutting {-fill.min():.1f} m, highest bank {fill.max():.1f} m (against SRTM, which includes trees)', flush=True)
    km0 = S-P_s   # the junction point is this far from SRR along the coast axis
    stations = []; operations = []; signs = {}; evidence = {}
    for code, (name, km, platforms, cls) in NIL_STATIONS.items():
        st = R.stations[code]; p = Point(st['point']); d = line.distance(p); at = line.project(p)
        assert d < 150, (code, d)
        roads, ev = nil_roads(code, R, line, at, cls)
        evidence[code] = ev
        stations.append(dict(code=code, name=name, local_name=NIL_LOCAL[code], osm_id=st['id'], osm_name=st['tags'].get('name', ''), osm_railway=st['tags'].get('railway'),
            lon=st['lon'], lat=st['lat'], s=round(at, 3), distance=round(d, 2), point=st['point'], height=round(float(np.interp(at, chain, rail)), 2),
            km_from_srr=round((at+km0)/1000, 3), km=round((at+km0)/1000, 3), halt=len(roads) == 1, major=False, line='nilambur', state='KL', **{'class': cls}))
        op = dict(code=code, through=len(roads) == 1, roads=roads, passenger_open=True, register_platforms=platforms, register_code=code,
            register_name=name, register_km=km, crossing=NIL_LOOPS.get(code, 'terminus' if code == 'NIL' else 'none'),
            source='OSM 2026-10-01 cross-sections (station_operations.py method) and the research (C:/w/shared/research/stations.md: platforms, km, crossing stations)',
            geometry_scope='Mapped road count and sides; loop lengths and throats reconstructed. Road numbers are game IDs.')
        operations.append(op)
        signs[code] = dict(board_name=name, board_local_name=NIL_LOCAL[code], board_hindi=NIL_HINDI[code], display_code=code,
            hindi_draft=True, local_draft=code in NIL_LOCAL_DRAFT)
    order = np.argsort([s['s'] for s in stations]); stations = [stations[i] for i in order]; operations = [operations[i] for i in order]
    assert [s['code'] for s in stations] == list(NIL_STATIONS), [s['code'] for s in stations]
    at = {s['code']: s['s'] for s in stations}
    codes = ['SRR']+[s['code'] for s in stations]
    sections = []
    for a, b in zip(codes, codes[1:]):
        sections.append(dict(a=a, b=b, start=round(at.get(a, 0.0)+(0 if a == 'SRR' else 500), 3), end=round(at[b]-500, 3), tracks=1, line='nilambur',
            line_speed=NIL_SPEED))
    spans, bridges = spans_along(R, path, line)
    zones = speed_zones(R, path, line, NIL_SPEED)
    curves = curve_zones(smooth, chain, NIL_SPEED)
    nil_s = at['NIL']
    setback, _ = ld_setback(C, th, real[:int(6000/5)])
    print(f'Shoranur LD stabling fan setback clear of the branch: {setback:.0f} m (fan junction {th["X_LD1"]-setback-S:+.0f} m from SRR; roads to {th["X_LD1"]-setback-1700-S:+.0f})', flush=True)
    krkd = C.throat('KRKD')
    assert th['X_LD1']-setback-1700 > krkd['X_RU1']+50, 'fan reaches Karakad'
    junction['depot_setback'] = setback
    result = dict(id='nilambur', name='Shoranur–Nilambur Road', kind='branch', slot=NIL_SLOT, switch='nilambur_line', requires=[''],
        length_m=round(float(chain[-1]), 3), mapped_length_m=round(float(rcum[-1]), 3), source=R.source, source_md5=R.md5,
        line_speed=NIL_SPEED, capacity_loops=False,
        junctions=[junction],
        terminus=dict(kind='buffer', depot=True, station='NIL', mapped_end_of_track_s=round(mapped_end, 1),
            buffer_s=round(nil_s+nil_yh+NIL_XOVER+NIL_BUFFER, 1),
            note=(f'The mapped track ends {mapped_end-nil_s:.0f} m beyond the station node (platform 1 is 685 m long, the node at its south end). The game’s throat '
                  f'({nil_yh:.0f} m to the fan, crossovers to {nil_yh+NIL_XOVER:.0f} m) and buffer stops 300 m beyond it end {nil_s+nil_yh+NIL_XOVER+NIL_BUFFER-mapped_end:.0f} m beyond the mapped end of track: the alignment runs on '
                  f'{beyond:.0f} m as a reconstructed straight. Stabling: the mapped sidings are roads 2-3; `depot: true` adds the usual fans at the north throat.')),
        reconstruction=dict(junction_link_m=round(float(P_s-fr[j, 0]), 1), join_lateral_m=round(float(lat_j), 2), beyond_m=round(beyond, 1),
            note='The junction point is Kottayam-style beyond Shoranur\'s west crossovers (the game throat is longer than the real one); the line eases from 10.6 m to the mapped branch\'s lateral beside the coast line over the first 400 m, then follows the mapped track. 40 m Gaussian plan smoothing; SRTM-derived grade-limited rail profile (coast heights where it runs beside the coast line). Not surveyed.'),
        grade_cap=NIL_GRADE_CAP, stations=stations, sections=sections, spans=spans, bridges=bridges, speed_zones=zones, curves=curves, gradients=gradient_runs(rail, chain),
        operations=dict(stations=operations), signs=signs, station_evidence=evidence,
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(smooth, rail)],
        chainage=[round(float(s), 3) for s in chain], attribution=ATTRIBUTION)
    kr.write_json(NIL_LINE, result)
    WORK.mkdir(parents=True, exist_ok=True)
    kr.write_json(WORK/'nilambur_alignment.json', dict(alignment=[[round(float(p[0]), 3), round(float(p[1]), 3)] for p in smooth]))
    print(len(stations), 'stations;', len(spans), 'mapped spans;', len(bridges), 'bridges;', len(curves), 'curve zones;', len(zones), 'mapped speed zones')
    for s, o in zip(stations, operations):
        print(f"{s['code']:5s} {s['name']:15s} s {s['s']/1000:7.3f} km_from_srr {s['km_from_srr']:6.2f} (research {o['register_km']}) off {s['distance']:5.1f} m  y {s['height']:5.1f}  roads {[(r['road'], r['offset'], r.get('service')) for r in o['roads']]}  platform side {o['roads'][0]['platform_side']}  {s['class']}")
    print('bridges over 40 m:', [(round(b['start']/1000, 2), round(b['end']-b['start']), b.get('name', '')) for b in bridges if b['end']-b['start'] > 40])


# -------------------------------------------------------------------------------------------- chord
def recommended_palakkad_link(C, R, th, chord_xz):
    """Where the Palakkad line can leave Shoranur's east throat in the game and still keep north of the chord.
    The standard junction (beyond the outer crossovers, ~1 km out) is already on the Thrissur curve and in the
    triangle; this leaves from the Down line just outside the station's own fan node (`anchor: fan`): a 60 m
    lead to a point 5.3 m outside the Down line, a left arc, and a transition onto the mapped single leg."""
    S = th['s']; joint_s = S+YARD_HALF_R+40.0; p_s = joint_s+60.0; p_lat = -2*SPACING
    lead = [C.point(s, -SPACING+(p_lat+SPACING)*float(smoothstep((s-joint_s)/60.0))).tolist() for s in np.arange(joint_s, p_s+.1, 5.0)]
    p0 = C.point(p_s, p_lat); t0 = C.tangent(p_s)
    real, _, _ = stretch_real(R.points, R.ways[827738579]['nodes'])   # mapped single Palakkad leg, west to east
    chord_line = LineString(chord_xz)
    best = None
    for radius in (180.0, 200.0, 225.0, 250.0, 300.0):
        for sweep in range(20, 81, 5):
            ang = math.radians(sweep); left = np.array([t0[1], -t0[0]]); centre = p0+left*radius
            arc = [(centre-left*radius*math.cos(u)+t0*radius*math.sin(u)).tolist() for u in np.arange(4.0/radius, ang+1e-9, 4.0/radius)]
            ta = np.array(kl.unit(arc[-2], arc[-1]))
            for k in range(20, len(real)-25, 4):
                if real[k][0] < arc[-1][0]+60: continue
                for scale in (.8, 1.0, 1.3):
                    link = kl.hermite(arc[-1], ta.tolist(), real[k].tolist(), kl.unit(real[k], real[k+1]), max(4, int(math.dist(arc[-1], real[k])/4)), scale)
                    shape = np.array(lead+arc+link+real[k:k+25].tolist())
                    r = radius_profile(shape)
                    rmin = float(np.min(r[len(lead):len(lead)+len(arc)+len(link)+10]))
                    clear = LineString(shape).distance(chord_line)
                    if clear < 30.0: continue
                    score = (min(rmin, radius), min(clear, 60.0), -k)
                    if best is None or score > best[0]: best = (score, shape, k, radius, sweep)
    assert best, 'no Palakkad link clears the chord'
    (rmin, clear, _), shape, k, radius, sweep = best
    clear = LineString(shape).distance(chord_line)
    return dict(joint_s=joint_s, point_s=p_s, point_lateral=p_lat, shape=shape, min_radius=rmin, clearance_to_chord=clear,
        arc_radius=radius, arc_sweep=sweep, joins_leg_at=real[k].tolist())


def chord():
    """The chord as mapped: the Thrissur-Palakkad double line between B cabin and A cabin (docs/shoranur-junction.md,
    "As built"). Its axis is the east track (Up), from abeam B cabin's junction (node 571782439) on the coast line,
    over 827738575, 827738574 and 380920566, to the palakkad axis at A cabin's junction (E); its Down line is the
    west track (827738577, 827738576, 380921196). Both ends are `kind: "through"` junctions with the cabins' throats
    (the cabins and the legs are in lines/palakkad.json, which this step reads)."""
    R = Rails(); C = Coast(); th = C.throat('SRR'); S = th['s']
    pk = read(COAST/'lines/palakkad.json')
    cab = {c['code']: c for c in pk['cabins']}
    B = cab['SRRB']; A = cab['SRRA']
    jb = B['throat']['junction_s']; lat_o = B['throat']['lanes']['D'][0][1]
    pax = np.asarray(pk['alignment'], dtype=float)[:, [0, 2]]; pch = np.asarray(pk['chainage'], dtype=float)
    pxz = lambda s: np.array([np.interp(s, pch, pax[:, 0]), np.interp(s, pch, pax[:, 1])])
    ptan = lambda s: (lambda d: d/np.linalg.norm(d))(pxz(s+2.5)-pxz(s-2.5))
    e_s = A['throat']['junction_s']; e_lat = A['throat']['lanes']['D'][0][1]
    p0 = C.point(jb, lat_o); p1 = pxz(e_s)
    # The mapped east track from abeam B cabin's junction to abeam E.
    a = NODE['chord_east_bridge']
    pathc = R.route([a, 3661646607])
    w = R.ways[380920566]; i0 = w['nodes'].index(3661646607); pathc = pathc+w['nodes'][i0::-1][1:]
    realc, _, _ = stretch_real(R.points, pathc)
    rl = LineString(realc)
    d0 = rl.project(Point(p0)); d1 = rl.project(Point(p1))
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(realc, axis=0), axis=1))]
    inner = realc[(cum > d0+5) & (cum < d1-5)]
    # Ends exactly on the cabins' nodes: B cabin's east-track knot (coast) and the palakkad axis at E.
    plan_pts = np.vstack([p0, inner, p1])
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(plan_pts, axis=0), axis=1))]
    samples = np.r_[np.arange(0, cum[-1], 5.0), cum[-1]]
    linear = np.stack([np.interp(samples, cum, plan_pts[:, i]) for i in range(2)], axis=1)
    target = gaussian_filter1d(linear, 2.0, axis=0, mode='nearest')
    taper = smoothstep(np.minimum(samples, samples[-1]-samples)/60.0)[:, None]
    smooth = linear+(target-linear)*taper
    # The last 40 m on the palakkad axis's heading, so the Up line runs straight on.
    t1 = ptan(e_s); keep = np.linalg.norm(smooth-p1, axis=1) > 40.0
    tail = np.array([p1-t1*d for d in (30.0, 20.0, 10.0)])
    smooth = np.vstack([smooth[keep], tail, p1])
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(smooth, axis=0), axis=1))]
    lineC = LineString(smooth)
    off = max(rl.distance(Point(q)) for q in smooth)
    rmin = float(np.min(radius_profile(smooth)))
    # The west track (Down) against the axis: its lateral at the ends (the cabins' junction points).
    def lateral(p, s):
        q = np.array(lineC.interpolate(s).coords[0]); tv = np.array(lineC.interpolate(min(chain[-1], s+2.5)).coords[0])-np.array(lineC.interpolate(max(0, s-2.5)).coords[0])
        tv /= np.linalg.norm(tv); return float(np.dot(np.asarray(p)-q, np.array([-tv[1], tv[0]])))
    lat_b = lateral(C.point(jb, 0.0), 0.0)
    west = LineString(R.ways[827738577]['points']+R.ways[827738576]['points'][1:]+R.ways[380921196]['points'][1:])
    prof = []
    for s in np.arange(0.0, chain[-1], 25.0):
        q = np.array(lineC.interpolate(s).coords[0]); tv = np.array(lineC.interpolate(s+2.5).coords[0])-q; tv /= np.linalg.norm(tv)
        n = np.array([-tv[1], tv[0]]); cut = LineString([q-n*40, q+n*5]); x = west.intersection(cut)
        if x.geom_type == 'Point': prof.append((round(float(s), 1), round(float(np.dot(np.array(x.coords[0])-q, n)), 2)))
    # Rail heights: the coast's at B cabin, the palakkad line's at A cabin, SRTM between, grade-limited.
    dem = kr.Elevation()
    rail, ground = rail_profile(smooth, chain, dem)
    pk_y = float(np.interp(e_s, pch, np.asarray(pk['alignment'], dtype=float)[:, 1]))
    for i in range(len(rail)):
        u = chain[i]/chain[-1]; wB = float(smoothstep((150.0-chain[i])/150.0)); wA = float(smoothstep((150.0-(chain[-1]-chain[i]))/150.0))
        rail[i] = wB*C.y_at(jb)+wA*pk_y+(1-wB-wA)*rail[i]
    rail[0] = C.y_at(jb); rail[-1] = pk_y
    rail = grade_limit(rail, chain)
    junctions = [
        dict(end='start', station='SRRB', throat='L', kind='through', other_s=round(jb, 3), other_lateral=round(lat_o, 2), leg_lateral=round(lat_b, 2), tag='B',
             note='B cabin: the chord\'s Down line (west track) continues the coast\'s Up line from the junction point; its Up line (east track) the coast\'s Down line over the east Bharathapuzha bridge.'),
        dict(end='end', station='SRRA', throat='L', kind='through', other_s=round(e_s, 3), other_lateral=0.0, leg_lateral=round(e_lat, 2), tag='C',
             note='A cabin: the chord\'s Down line (west/north track) runs on as the Palakkad line\'s Down line through E, its Up line as the Up line.')]
    spans, bridges = spans_along(R, pathc, lineC)
    result = dict(id='shoranur_chord', name="Shoranur B Cabin–A Cabin chord", kind='chord', slot=CHORD_SLOT, switch='shoranur_chord', requires=['', 'palakkad'],
        length_m=round(float(chain[-1]), 3), source=R.source, source_md5=R.md5, line_speed=110.0, capacity_loops=False,
        tracks=2, mapped_tracks=2,
        tracks_note=('Mapped double and built double: the chord is the Thrissur-Palakkad main line between B cabin and A cabin; Shoranur '
                     'hangs off it on two single legs (lines/palakkad.json, cabins). Speed: the line\'s 110 km/h, curves by radius.'),
        junctions=junctions, cabins=[], stations=[],
        sections=[dict(a='SRRB', b='SRRA', start=0.0, end=round(float(chain[-1]), 3), tracks=2, line='shoranur_chord',
                       parallel_offset=round(e_lat, 2), down_offset=round(e_lat, 2), up_offset=0.0,
                       down_profile=[[0.0, round(lat_b, 2)]]+[list(p) for p in prof if 40.0 <= p[0] <= chain[-1]-60.0]+[[round(float(chain[-1]), 3), round(e_lat, 2)]],
                       note='The Down line eases from the B cabin junction point (west track, %.1f m left) to the Palakkad line\'s spacing at A cabin (%.1f m); its lateral follows the mapped west track (down_profile, every 25 m).' % (lat_b, e_lat))],
        spans=spans, bridges=bridges, curves=curve_zones(smooth, chain, 110.0), gradients=gradient_runs(rail, chain, 250.0),
        reconstruction=dict(tightest_radius_m=round(rmin), most_off_mapped_m=round(off, 2),
            note='The mapped east track (OSM 827738575, 827738574, 380920566) from abeam B cabin\'s junction to the palakkad axis at A cabin\'s junction; 10 m smoothing tapered to nothing at both ends; the last 40 m on the palakkad axis. Not surveyed.'),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(smooth, rail)],
        chainage=[round(float(s), 3) for s in chain], attribution=ATTRIBUTION)
    kr.write_json(CHORD_LINE, result)
    kr.write_json(WORK/'chord_alignment.json', dict(alignment=[[round(float(p[0]), 3), round(float(p[1]), 3)] for p in smooth]))
    srr_override(C, R, th, pk['junctions'][0])
    print(f'chord {chain[-1]:.0f} m from coast {jb-S:+.1f} (east track lateral {lat_o:+.1f}) to palakkad s {e_s:.1f}; at most {off:.2f} m off the mapped east track; '
          f'tightest {rmin:.0f} m; west track {lat_b:+.2f} m at B, {e_lat:+.2f} at A; bridges', [(round(b['start']), round(b['end'])) for b in bridges], flush=True)
    print('  west track lateral along the chord (s, lateral):', prof[::4], flush=True)


def srr_override(C, R, th, pj):
    """Shoranur's real yard for the game, applied only when nilambur_line, palakkad_line or shoranur_chord is on.
    Mapped (OSM, game laterals = mapped - 5.8 m so that the mapped Down main lies on the game's Down line):
      PF1 north side platform (building) faces the branch track (-53.8 -> -59.6); PF2 island (-46.7..-23.7) faces a road
      at -48.9 and one at -19.7; PF3 island (-11.4..-2.1) faces -14.7 and the Down main (+0.2); PF4 island (+10.6..+19.1)
      faces the Up main (+6.5) and a road at +23.4; goods and coaching sidings south (+26..+51)."""
    S = th['s']
    ev = 'OSM 2026-10-01 transects at SRR -200..+200 m (survey step); mapped offset %s'
    roads = [
        dict(offset=-5.3, road=1, lane='D', service='main', platform_side=-1, platform_width=3.43, platform_numbers=[5], mapped_offset=0.2, evidence=ev % '+0.2 (Down main, way 331726226); PF3 island north of it'),
        dict(offset=0.0, road=2, lane='U', service='main', platform_side=1, platform_width=3.43, platform_numbers=[6], mapped_offset=6.5, evidence=ev % '+6.5 (Up main, way 827738572); PF4 island south of it'),
        dict(offset=-17.8, road=4, lane='D', service='loop', platform_side=1, platform_width=3.43, platform_numbers=[4], mapped_offset=-14.7, evidence=ev % '-14.7 (siding 514576190); PF3 island (-11.4..-2.1) south of it'),
        dict(offset=-23.1, road=6, lane='D', service='loop', platform_side=-1, platform_width=3.43, platform_numbers=[3], mapped_offset=-19.7, evidence=ev % '-19.7 (siding 48504974); PF2 island (-46.7..-23.7) north of it'),
        dict(offset=-54.8, road=8, lane='D', service='loop', platform_side=-1, platform_sides=[-1, 1], platform_width=3.43, platform_numbers=[1, 2], mapped_offset=[-53.8, -48.9],
            evidence=ev % '-53.8 (the Nilambur branch track 57373433, PF1 north of it) and -48.9 (siding 514576193, PF2 island south of it): two mapped roads 4.9 m apart are one game road with both faces, so the throats keep their length'),
        dict(offset=17.8, road=5, lane='U', service='loop', platform_side=-1, platform_width=3.43, platform_numbers=[7], mapped_offset=23.4, evidence=ev % '+23.4 (siding 635768036); PF4 island (+10.6..+19.1) north of it'),
    ]
    yards = [dict(offset=o, road=9+k, lane='U', service='siding', storage=True, platform_side=1, platform_width=0, mapped_offset=m,
                  evidence=ev % f'{m:+.1f} (yard roads south of the Up main: goods and coaching sidings; storage, unconnected in the game)')
             for k, (o, m) in enumerate([(23.1, 27.6), (28.4, 32.3), (33.7, 38.0), (39.0, 42.4)])]
    roads += yards
    yh = yard_half(roads)
    assert abs(yh-th['yard_half']) < .01, (yh, th['yard_half'])
    east = dict(fan=S+YARD_HALF_R, X_RD1=S+YARD_HALF_R+145.0, X_RU1=S+YARD_HALF_R+245.0)
    # The east ladder needs 262.5 m inside the fan: its innermost node must stay beyond the mapped platform ends.
    ladder_in = YARD_HALF_R-262.5
    plat_end = max(p['s_to'] for p in read(WORK/'survey.json')['platforms'])
    assert ladder_in > plat_end, (ladder_in, plat_end)
    nil = read(NIL_LINE) if NIL_LINE.exists() else {}
    setback = next((j['depot_setback'] for j in nil.get('junctions', []) if j.get('station') == 'SRR'), None)
    out = dict(code='SRR', applies_with=['nilambur_line', 'palakkad_line', 'shoranur_chord'], source=R.source, source_md5=R.md5,
        yard_half=yh, yard_half_today=th['yard_half'], yard_half_R=YARD_HALF_R,
        yard_half_R_why=(f"The mapped platform roads end and the Thrissur and Palakkad legs part {YARD_HALF_R:.0f} m east of the station node; the game's 782.5 m east fan "
                         f"reached the Thrissur curve. The east ladder's innermost node is then {ladder_in:.1f} m out, beyond the mapped platform ends ({plat_end:.0f} m). "
                         f'East crossovers end at {east["X_RU1"]-S:.0f} m (today {th["X_RU1"]-S:.0f}).'),
        roads=roads, register_platforms=7, building_side=-1,
        today=dict(roads=[(r['road'], r['offset'], r['lane']) for r in C.ops['SRR']['roads']],
            note='Today: 7 roads, three north of the Up main and four south (islands at 0|12.5 and 17.8|30.3, -5.3|-17.8), platforms numbered by road.'),
        depots=dict(
            LD=dict(nilambur_line=dict(depot_setback=setback, why='the branch runs beside the coast line on the north side for 2.6 km; the fan stands beyond where it turns north')),
            RD=dict(junction_from_srr=round(east['X_RD1']+220-S, 1), why='with nilambur_line alone (the east end double, as today): east of the fan, clear of the branch'),
            RU=dict(junction_from_srr=round(east['X_RU1']+220-S, 1), why='with nilambur_line alone: as RD'),
            exits=dict(today=['LU', 'RD'], palakkad_line=['LD', 'LU']),
            note=('With the Palakkad line the east end is the real single Thrissur leg (switch_fields): no stabling fan can hang off a single '
                  'leg, so the reconstructed fans are the two west ones (LD set back beyond the Nilambur branch with nilambur_line), both with exit '
                  'signals. The mapped yard roads (9-12, south of the Up main) and the west yard stay unconnected storage.')),
        switch_fields=dict(palakkad_line=dict(yard_half_R=SRR_FAN_R, single_lead_R=SRR_LEAD_R,
            why=(f'The real east end: the platform roads converge and the Palakkad leg leaves the Thrissur leg at the east split, {pj["split_from_srr_m"]:.1f} m from SRR '
                 f'(node 5996298187). In the game the fan is {SRR_FAN_R:.0f} m out, the single line {SRR_LEAD_R:.0f} m beyond it, and the Palakkad junction joint is '
                 f'{pj["stem"]:.1f} m further, at the split. The single line on is the Thrissur leg (the coast line) to B cabin.'))),
        junctions_here=dict(L=[dict(line='nilambur', lane='D', tag='N')],
            R=[dict(line='palakkad', lane='M', tag='P', joint_from_srr=pj['split_from_srr_m'])]),
        notes=['Road numbers stay game IDs (roads 1 and 2 are the mains); `platform_numbers` gives the real platform number of each face (schema addition).',
               'PF2 island is 23 m wide in reality; the game draws two 3.43 m faces.',
               'Shoranur keeps its throat length (782.5 m): the Down side has four roads, the last pair (-23.1, -54.8) sharing the outer ladder node, so the 31.7 m slew of road 8 is inside its 195 m transition. A fifth Down road would lengthen both throats by at least 100 m, which the east throat (river and triangle) cannot take.',
               'Research: PF 1-3 mainly for trains starting and terminating (Nilambur, Palakkad and Kozhikode locals), PF 4-7 long-distance; one terminal building on the north side.'])
    kr.write_json(SRR_OVERRIDE, out)
    print(f'SRR override: {len(roads)} roads ({len(yards)} storage), yard_half {yh} (unchanged) west, {YARD_HALF_R} east; east ladder from {ladder_in} m, platforms end {plat_end} m')


# -------------------------------------------------------------------------------------------- check
def check():
    C = Coast(); th = C.throat('SRR'); S = th['s']; fails = []
    for path in (NIL_LINE, CHORD_LINE):
        d = read(path); pts = np.asarray(d['alignment'], dtype=float); ch = np.asarray(d['chainage'], dtype=float)
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts[:, [0, 2]], axis=0), axis=1))]
        if abs(L[-1]-d['length_m']) > .5 or np.max(np.abs(L-ch)) > .5: fails.append(f"{d['id']}: chainage does not match the alignment ({L[-1]:.1f} vs {d['length_m']})")
        if np.any(np.diff(ch) <= 0): fails.append(f"{d['id']}: chainage not increasing")
        ss = [s['s'] for s in d['stations']]
        if ss != sorted(ss): fails.append(f"{d['id']}: stations out of order")
        for a, b in zip(d['sections'], d['sections'][1:]):
            if a['b'] != b['a']: fails.append(f"{d['id']}: sections do not chain ({a['b']} {b['a']})")
        if d['slot']*400000+d['length_m'] >= d['slot']*400000+380000: fails.append(f"{d['id']}: too long for a slot")
        dch = np.maximum(np.diff(ch), 1e-6); excess = np.abs(np.diff(pts[:, 1]))-(.0125*dch+.0011)  # heights are rounded to 1 mm
        if excess.max() > 0: fails.append(f"{d['id']}: grade {np.abs(np.diff(pts[:, 1])/dch).max()*100:.2f}%")
        for j in d['junctions']:
            if j.get('other_s') is None: continue
            p = pts[0] if j['end'] == 'start' else pts[-1]
            if j.get('kind') == 'through':
                # The chord's Up line starts/ends on the cabin's other-lane knot: the coast (B) or the palakkad axis (A).
                if j['station'] == 'SRRB': q = C.point(j['other_s'], j['other_lateral'])
                else:
                    pk = read(COAST/'lines/palakkad.json'); pa = np.asarray(pk['alignment'], dtype=float)[:, [0, 2]]; pc = np.asarray(pk['chainage'], dtype=float)
                    q = np.array([np.interp(j['other_s'], pc, pa[:, 0]), np.interp(j['other_s'], pc, pa[:, 1])])
                gap = math.dist(q, p[[0, 2]]); print(f"{d['id']} {j['end']} through junction at {j['station']}: {gap:.2f} m from the cabin's knot")
                if gap > 0.5: fails.append(f"{d['id']}: {j['station']} through junction does not close ({gap:.2f} m)")
                continue
            q = C.point(j['other_s'], j['other_lateral'])
            gap = math.dist(q, p[[0, 2]])
            print(f"{d['id']} {j['end']} junction point: {gap:.2f} m from the coast point s {j['other_s']:.1f} lateral {j['other_lateral']}")
            if gap > 1.0: fails.append(f"{d['id']}: junction does not close ({gap:.2f} m)")
            hd = pts[1, [0, 2]]-pts[0, [0, 2]] if j['end'] == 'start' else pts[-1, [0, 2]]-pts[-2, [0, 2]]
            t = C.tangent(j['other_s'])*j['heading']*(1 if j['end'] == 'start' else -1)
            ang = math.degrees(math.acos(max(-1, min(1, float(np.dot(hd/np.linalg.norm(hd), t))))))
            print(f"   heading differs from the coast's by {ang:.1f} deg")
            if ang > 6: fails.append(f"{d['id']}: junction heading off by {ang:.1f} deg")
    # Nilambur stations: research km against the model.
    n = read(NIL_LINE)
    for s, o in zip(n['stations'], n['operations']['stations']):
        dk = s['km_from_srr']-o['register_km']
        if abs(dk) > 1.0: fails.append(f"{s['code']}: {dk:+.2f} km from the research")
    print('station km - research km:', {s['code']: round(s['km_from_srr']-o['register_km'], 2) for s, o in zip(n['stations'], n['operations']['stations'])})
    print('FAIL' if fails else 'OK', *fails, sep='\n  ')
    return not fails


# ------------------------------------------------------------------------------------------ scenery
def _corridor():
    """Nilambur line and chord (1.8 km each side), plus near Shoranur every other corridor whose tiles these replace:
    the coast continuation (kerala_north) and the Palakkad line (kerala_palakkad; mapped track, as its alignment)."""
    nil = np.asarray(read(NIL_LINE)['alignment'], dtype=float)[:, [0, 2]]
    ch = np.asarray(read(CHORD_LINE)['alignment'], dtype=float)[:, [0, 2]]
    C = Coast(); R = Rails()
    mine = LineString(nil).simplify(2).buffer(1800, quad_segs=4).union(LineString(ch).buffer(1800, quad_segs=4))
    reach = LineString(nil).buffer(4500, quad_segs=4).union(LineString(ch).buffer(4500, quad_segs=4))
    pk = []
    for wid in (380921196, 380920566, 827738579):
        pk.append(LineString(R.ways[wid]['points']).buffer(1800, quad_segs=4))
    from shapely.ops import unary_union
    others = C.line.simplify(2).buffer(1800, quad_segs=4).union(unary_union(pk))
    return mine.union(others.intersection(reach)), mine, nil, ch


def terrain():
    nil, ch = (np.asarray(read(p)['alignment'], dtype=float) for p in (NIL_LINE, CHORD_LINE))
    line = LineString(nil[:, [0, 2]]).union(LineString(ch[:, [0, 2]]))
    dem = kr.Elevation()
    assert {(76, 10), (76, 11)} <= set(dem.tiles), f'SRTM tiles missing'
    area = prep(line.buffer(11000, quad_segs=4))
    (SCENERY/'elevation').mkdir(parents=True, exist_ok=True)
    lowx, lowz, highx, highz = line.buffer(11000).bounds; tiles = []; skipped = []
    roots = [COAST, ROOT/'data/routes/kerala_inland', ROOT/'data/routes/kerala_north', ROOT/'data/routes/kerala_palakkad']
    for tx in range(math.floor(lowx/4096), math.floor(highx/4096)+1):
        for tz in range(math.floor(lowz/4096), math.floor(highz/4096)+1):
            if not area.intersects(box(tx*4096, tz*4096, (tx+1)*4096, (tz+1)*4096)): continue
            if any((r/'elevation'/f'{tx}_{tz}.bin').exists() for r in roots): skipped.append([tx, tz]); continue
            xx, zz = np.meshgrid(np.arange(129)*32+tx*4096, np.arange(129)*32+tz*4096)
            y = np.rint(dem.sample(xx, zz)*10).clip(-32767, 32767).astype('<i2')
            (SCENERY/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+y.tobytes())
            tiles.append([tx, tz])
    index = read(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
    index['elevation_tiles'] = tiles; index['elevation_tiles_held_elsewhere'] = skipped
    kr.write_json(SCENERY/'index.json', index)
    print('TERRAIN', len(tiles), 'new elevation tiles;', len(skipped), 'already in another root', flush=True)


def features():
    corridor, mine, nil, ch = _corridor()
    original = kr.LineString
    class Corridor:
        def __init__(self, *_): pass
        def simplify(self, *_): return self
        def buffer(self, *_, **__): return corridor
    cache, bbox = kr.CACHE, kr.BBOX
    WORK.mkdir(parents=True, exist_ok=True)
    try:
        kr.LineString = lambda coords: Corridor() if len(coords) > 10000 else original(coords)
        both = np.vstack([ch[::-1], nil])   # over 10,000 points: kr.features() takes the stand-in corridor
        (WORK/'alignment.json').write_text(json.dumps(dict(alignment=both.tolist())), encoding='utf-8')
        kr.CACHE = WORK; kr.BBOX = BBOX
        kr.features()
    finally:
        kr.LineString = original; kr.CACHE = cache; kr.BBOX = bbox


def tiles():
    nil = read(NIL_LINE); ch = read(CHORD_LINE)
    dem = kr.Elevation()
    cache, out, elevation = kr.CACHE, kr.OUT, kr.Elevation
    north_tiles = {tuple(t) for t in read(ROOT/'data/routes/kerala_north/index.json').get('scenery_tiles', [])}
    pk_index = next((c for c in (ROOT/'data/routes/kerala_palakkad/index.json', PALAKKAD_FALLBACK.parents[2]/'kerala_palakkad/index.json') if c.exists()), ROOT/'data/routes/kerala_palakkad/index.json')
    pk_tiles = {tuple(t) for t in read(pk_index).get('scenery_tiles', [])} if pk_index.exists() else set()
    # Land cover: kr.tiles paints wood (mask 3) for natural=wood/scrub and landuse=forest/orchard, paddy (2) for
    # landuse=farmland/meadow/grass/farmyard. Kerala's mappers also use landuse=plantation (teak, rubber, areca) and
    # landuse=paddy: give them the same classes (tags kept, one added), and count what the corridor holds.
    fpath = WORK/'features.json'; feats = read(fpath)
    from collections import Counter
    seen = Counter(); changed = Counter()
    for f in feats['features']:
        if f['kind'] != 'land': continue
        tg = f['tags']; key = tg.get('landuse') or tg.get('natural') or tg.get('leisure'); seen[key] += 1
        if tg.get('landuse') == 'plantation' and 'natural' not in tg: tg['natural'] = 'wood'; changed['plantation->wood'] += 1
        if tg.get('landuse') in ('paddy', 'rice', 'rice_field'): tg['landuse'] = 'farmland'; tg['landuse:osm'] = 'paddy'; changed['paddy->farmland'] += 1
    kr.write_json(fpath, feats)
    print('land cover in the corridor:', dict(seen.most_common(14)), 'normalised:', dict(changed), flush=True)
    try:
        kr.CACHE = WORK; kr.OUT = SCENERY; kr.Elevation = lambda: dem
        index = read(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
        index['land_cover'] = dict(classes=dict(seen.most_common(20)), normalised=dict(changed))
        # kr.tiles writes every 512 m tile within 1.7 km of `alignment`: the chord, then the branch (joined by a straight
        # jump of about 2.5 km across Shoranur, which only adds tiles the corridor holds anyway).
        kr.write_json(SCENERY/'route.json', dict(alignment=ch['alignment'][::-1]+nil['alignment']))
        kr.tiles()
        made = read(SCENERY/'route.json')
        index['scenery_tiles'] = made['scenery_tiles']; index['feature_counts'] = made['feature_counts']
        index['attribution'] = ATTRIBUTION
        keys = {tuple(t) for t in made['scenery_tiles']}
        index['overlaps'] = dict(kerala_north=sorted(map(list, keys & north_tiles)), kerala_palakkad=sorted(map(list, keys & pk_tiles)),
            note='These tiles replace the same keys of the earlier roots; each holds the features of every corridor within 4.5 km of the branch or the chord (coast continuation, the mapped Palakkad line).')
        kr.write_json(SCENERY/'index.json', index)
        (SCENERY/'route.json').unlink()
        print('overlap with kerala_north:', len(index['overlaps']['kerala_north']), 'tiles; with kerala_palakkad:', len(index['overlaps']['kerala_palakkad']))
    finally:
        kr.CACHE, kr.OUT, kr.Elevation = cache, out, elevation


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('step', choices=['extract', 'survey', 'nilambur', 'chord', 'check', 'terrain', 'features', 'tiles'])
    step = parser.parse_args().step
    r = dict(extract=extract, survey=survey, nilambur=nilambur, chord=chord, check=check, terrain=terrain, features=features, tiles=tiles)[step]()
    if step == 'check' and not r: sys.exit(1)
