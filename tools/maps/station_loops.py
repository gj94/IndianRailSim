"""The passing loops the map has and the platform counts had not (docs/whole-map/loops.md).

The stations north of Ernakulam and on the Kottayam line were first laid from platform
COUNTS (kozhikode_line.py, kottayam_line.py), so a loop without a platform of its own was
missing and the others stood at template distances. This writes those stations again from
their mapped tracks: every loop at its mapped side, distance and turnouts, each main at its
mapped distance inside the station, the platforms where the map draws them or, where it
draws none, where the tracks leave room for one.

  python -I tools/maps/station_loops.py extract            # .local/loops/rails.json from the pbf (once, 20 s)
  python -I tools/maps/station_loops.py survey [CODE ...]  # every mapped track across a station, traced both ways
  python -I tools/maps/station_loops.py check              # the figures of LAYOUT, nothing written
  python -I tools/maps/station_loops.py write [CODE ...]   # data/routes/kerala_coast/station_overrides/<code>.json
  python -I tools/maps/station_loops.py table              # the table of docs/whole-map/loops.md

KERALA_ROUTE_CACHE names the folder with the extract and its python libraries. LAYOUT says
which mapped track is which road and why; the figures (distance, turnouts, platform ends)
are read from the map. The files apply with the switch `mapped_loops`
(sim/layouts/kerala_coast.gd) and with nothing else, so with it off the stations are as the
line generators left them. The line generators may run again without losing any of this.
Map data (c) OpenStreetMap contributors, ODbL 1.0.
"""
from __future__ import annotations
import collections, heapq, json, math, os, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CACHE = Path(os.environ.get('KERALA_ROUTE_CACHE', ROOT/'.local/kerala-route'))
sys.path.insert(0, str(CACHE/'python'))
import numpy as np
from scipy.spatial import cKDTree

COAST = ROOT/'data/routes/kerala_coast'
OUT = COAST/'station_overrides'
WORK = Path(os.environ.get('STATION_LOOPS_WORK', ROOT/'.local/loops'))
PBF = CACHE/'southern-zone-261001.osm.pbf'
BBOX = (75.5, 8.0, 78.7, 11.6)
# Two tracks closer than this in the map are drawn too close (the standard is 4.725 m,
# older yards 4.265): the outer one is moved out to it.
SPACING_LEAST = 4.725
# A platform holds a full-length train (24 coaches, 565 m) wherever the loop does.
PLATFORM = 600.0
WIDTH = 3.43
# A main swings over beside an island on curves no tighter than this (no speed limit in the
# game, whose limits are the axis's own curves).
EASE_RADIUS = 875.0
POINTS_APART = 35.0   # m between two turnouts that follow each other in a main
SWING = 4.0     # m a platform's track may stand aside from its line at the platform's end
GAUGE = 2.3; PLATFORM_RAMP = 12.0  # m: a platform's back from another track's centre; the slope at its end
TURNOUT_RADIUS = 441.0; TURNOUT_NUMBER = 12.0  # as sim/layouts/kerala_coast.gd _turnout

M, L = 'main', 'loop'
MAPPED = 'platform as mapped'
WIDE = 'no platform mapped; an island fits only where the tracks stand 10 m and more apart, which they do here'
OUTSIDE = 'no platform mapped; the tracks lie a track spacing apart, so the only room for one is outside the loop'
COUNT = 'platform count (route research) and the room between the mapped tracks'
# code: roads as (road number, lane, service, mapped lateral at the station point, faces,
# evidence of the faces). Faces: -1 on the side of falling laterals (left of a southbound
# train), 1 on the other. A seventh entry on a loop: the ends ("L", "R") at which it joins
# the other main as well. `at`: read the laterals there instead of at the station point.
LAYOUT = {
    'ERN': dict(roads=[(1, 'D', M, -5.2, [], ''), (2, 'U', M, -.1, [], ''), (3, 'U', L, 6.2, [1], MAPPED), (4, 'D', L, -10.2, [-1], MAPPED)],
        platforms=[[-494, 55], [-328, 171]]),
    'IPL': dict(roads=[(1, 'D', M, -5.6, [], ''), (2, 'U', M, -.1, [], ''), (3, 'U', L, 6.1, [1], OUTSIDE), (4, 'D', L, -10.6, [-1], OUTSIDE)]),
    'KLMR': dict(roads=[(1, 'D', M, -6.1, [], ''), (2, 'U', M, -1.6, [1], 'as before: DOUBTFUL'), (3, 'D', L, -12.5, [-1], 'the platform of the Down side, as before; now outside the loop: DOUBTFUL')],
        doubt='No platform is mapped. A yard road is mapped 5 m west of the Up main, where the game keeps the Up platform.'),
    'AFK': dict(roads=[(1, 'D', M, 0., [], ''), (2, 'U', M, 4.4, [1], MAPPED), (3, 'U', L, 15.8, [-1], MAPPED), (4, 'D', L, -5.7, [-1], MAPPED)],
        platforms=[[-196, 311], [-204, 313]]),
    'IJK': dict(roads=[(1, 'D', M, 0., [-1], MAPPED), (2, 'U', M, 5.7, [], ''), (3, 'U', L, 10.8, [1], MAPPED)]),
    'PUK': dict(roads=[(1, 'D', M, -.4, [], ''), (2, 'U', M, 4.7, [], ''), (3, 'U', L, 9.1, [1], MAPPED), (4, 'D', L, -4.9, [-1], MAPPED)],
        platforms=[[-141, 144], [-132, 133]]),
    'OLR': dict(roads=[(1, 'D', M, .2, [], ''), (2, 'U', M, 4.9, [], ''), (3, 'U', L, 8.9, [1], OUTSIDE), (4, 'D', L, -5.4, [-1], OUTSIDE)],
        doubt='The Up loop is mapped 240 m shorter than the Down one.'),
    'WKI': dict(roads=[(1, 'D', M, -4.2, [], ''), (2, 'U', M, 1., [], ''), (3, 'U', L, 4., [1], OUTSIDE), (4, 'D', L, -9.4, [-1], OUTSIDE)]),
    'CKI': dict(roads=[(1, 'D', M, .1, [-1], MAPPED), (2, 'U', M, 10.8, [1], MAPPED), (3, 'D', L, 5.8, [], ''), (4, 'U', L, 20.5, [-1], MAPPED)],
        platforms={1: [-311, 253], 2: [-152, 427]}),
    'AWY': dict(roads=[(1, 'D', M, .1, [-1], MAPPED), (2, 'U', M, 18.4, [-1], MAPPED), (3, 'D', L, 4.1, [1], MAPPED, 'L'), (4, 'U', L, 23.9, [], ''), (5, 'U', L, 28.7, [], '')],
        platforms={1: [-226, 354], 2: [-133, 258], 3: [-133, 258]}, each=True, swing=True, ease_radius=700.),
    # Shoranur - Kozhikode.
    'KRKD': dict(roads=[(1, 'D', M, -5.4, [], ''), (2, 'U', M, 0., [], ''), (3, 'U', L, 5.3, [1], OUTSIDE), (4, 'D', L, -10.4, [-1], OUTSIDE)],
        platforms=[[-153, 272], [-154, 260]]),
    'PTB': dict(roads=[(1, 'D', M, -11.4, [-1], 'as before'), (2, 'U', M, -1.1, [1], 'as before'), (3, 'D', L, -5.7, [], '', 'LR')]),
    'PUM': dict(roads=[(1, 'D', M, -6., [], ''), (2, 'U', M, -.2, [], ''), (3, 'U', L, 5.5, [1], OUTSIDE), (4, 'D', L, -11., [-1], OUTSIDE)]),
    'KTU': dict(roads=[(1, 'D', M, -3.9, [], ''), (2, 'U', M, 1.6, [], ''), (3, 'U', L, 6.4, [1], OUTSIDE), (4, 'D', L, -10.8, [-1], OUTSIDE)]),
    'TUA': dict(roads=[(1, 'D', M, -5.2, [-1], 'as before: DOUBTFUL'), (2, 'U', M, 0., [], ''), (3, 'U', L, 6.3, [1], OUTSIDE), (4, 'D', L, -15.5, [], '')],
        doubt='which Down track has the platform (10 m lie between them); kept at the main, as before'),
    'TIR': dict(roads=[(1, 'D', M, -17.8, [1], WIDE), (2, 'U', M, 0., [1], 'as before'), (3, 'D', L, -4.9, [-1], WIDE, 'LR')], platforms={}, each=True, swing=True,
        doubt='no platform is mapped; the island stands where the Down main and the loop lie 13 m apart'),
    'TA': dict(roads=[(1, 'D', M, -17.9, [1], WIDE), (2, 'U', M, .5, [1], 'as before'), (3, 'D', L, -3.9, [-1], WIDE, 'LR')], platforms={}, each=True, swing=True,
        doubt='no platform is mapped; the island stands where the Down main and the loop lie 13 m apart'),
    'PGI': dict(roads=[(1, 'D', M, -4.2, [], ''), (2, 'U', M, 0., [1], 'as before'), (4, 'D', L, -11.1, [-1], OUTSIDE)]),
    'KN': dict(roads=[(1, 'D', M, -12.4, [-1], 'as before'), (2, 'U', M, -.2, [1], 'as before'), (3, 'D', L, -6.1, [], '', 'LR')]),
    'FK': dict(roads=[(1, 'D', M, -.6, [], ''), (2, 'U', M, 4.5, [], ''), (3, 'U', L, 11., [1], OUTSIDE), (4, 'D', L, -4.5, [-1], OUTSIDE)]),
    'KUL': dict(roads=[(1, 'D', M, -.7, [-1], 'as before: DOUBTFUL'), (2, 'U', M, 10.3, [-1], MAPPED), (3, 'U', L, 14., [], '')],
        platforms={2: [-27, 251]}, swing=True, doubt='one platform is mapped, between the mains; the Down face is kept outside, as before'),
    # The Kottayam line.
    'TRTR': dict(roads=[(1, 'D', M, -4.8, [], ''), (2, 'U', M, .3, [], ''), (3, 'U', L, 5.8, [1], OUTSIDE), (4, 'D', L, -10.8, [-1], OUTSIDE)]),
    'MNTT': dict(roads=[(1, 'D', M, .2, [], ''), (2, 'U', M, 5.4, [], ''), (3, 'U', L, 10.3, [1], MAPPED), (4, 'D', L, -5.5, [-1], MAPPED)],
        platforms=[[-150, 118]]),
    'PVRD': dict(roads=[(1, 'D', M, 3., [1], MAPPED), (2, 'U', M, 17., [-1], MAPPED), (3, 'U', L, 21.3, [], ''), (4, 'D', L, -1.3, [-1], MAPPED)],
        platforms={1: [-296, 363], 4: [-242, 315]}),
    'VARD': dict(roads=[(1, 'D', M, .1, [1], MAPPED), (2, 'U', M, 14., [-1], MAPPED), (3, 'U', L, 19., [], ''), (4, 'D', L, -5., [-1], MAPPED)],
        platforms={1: [-145, 408], 4: [-145, 365]}),
    'KRPP': dict(roads=[(1, 'D', M, -7.1, [], ''), (2, 'U', M, -.2, [], ''), (3, 'U', L, 4.6, [1], MAPPED), (4, 'D', L, -12.1, [-1], MAPPED)],
        platforms=[[-79, 332]]),
    'ETM': dict(roads=[(1, 'D', M, -20.3, [1], MAPPED), (2, 'U', M, -4.4, [-1], MAPPED), (3, 'U', L, 0., [], ''), (4, 'D', L, -25.9, [-1], MAPPED)],
        platforms={1: [-398, 167], 4: [-397, 167]}),
    'CGV': dict(roads=[(1, 'D', M, -9.9, [1], WIDE), (2, 'U', M, .2, [-1], WIDE), (3, 'U', L, 5.1, [1], OUTSIDE)],
        doubt='no platform is mapped; the island stands where the mains part to 10 m, the third face outside the loop'),
    'CGY': dict(roads=[(1, 'D', M, -15., [1], MAPPED), (2, 'U', M, .4, [-1], MAPPED), (3, 'U', L, 4.1, [1], MAPPED), (4, 'D', L, -21.3, [], '')],
        platforms={1: [-341, 328], 3: [-318, 267]}),
    'TRVL': dict(roads=[(1, 'D', M, -.4, [1], MAPPED), (2, 'U', M, 12.7, [-1], MAPPED), (3, 'U', L, 18.5, [1], MAPPED), (4, 'D', L, -6.2, [-1], 'the fourth platform of the station lists, not mapped')],
        platforms={1: [-147, 155], 3: [-145, 157]}),
    'CNGR': dict(roads=[(1, 'D', M, -.3, [-1], MAPPED), (2, 'U', M, 19.4, [-1], MAPPED), (3, 'D', L, 3.9, [1], MAPPED, 'L'), (4, 'U', L, 25.1, [], '')],
        platforms={1: [-351, 233], 2: [-340, 246], 3: [-340, 246]}, each=True, swing=True),
    'MVLK': dict(roads=[(1, 'D', M, -.4, [1], MAPPED), (2, 'U', M, 14.9, [-1], MAPPED), (3, 'U', L, 18.2, [1], MAPPED), (4, 'D', L, -7.4, [], '')],
        platforms={1: [-296, 276], 3: [-289, 276]}),
    # The Tirunelveli - Nagercoil line.
    'AAY': dict(roads=[(1, 'D', M, -15.4, [1], MAPPED), (2, 'U', M, 0., [-1], MAPPED), (3, 'D', L, -20., [-1], MAPPED)],
        platforms={1: [-317, 317], 3: [-191, 128]}),
}


def xy_transform():
    from pyproj import Transformer
    t = Transformer.from_crs('EPSG:4326', 'EPSG:32643', always_xy=True)
    def xy(lon, lat):
        e, n = t.transform(lon, lat); return [round(e-642000.0, 3), round(1102000.0-n, 3)]
    return xy


def extract():
    import osmium
    xy = xy_transform(); ways = []
    inside = lambda n: BBOX[0] <= n.lon <= BBOX[2] and BBOX[1] <= n.lat <= BBOX[3]
    class H(osmium.SimpleHandler):
        def way(self, w):
            t = w.tags
            if t.get('railway') not in ('rail', 'platform', 'platform_edge') and t.get('public_transport') != 'platform': return
            if not all(n.location.valid() for n in w.nodes) or not any(inside(n) for n in w.nodes): return
            ways.append(dict(id=w.id, tags=dict(t), nodes=[n.ref for n in w.nodes], points=[xy(n.lon, n.lat) for n in w.nodes]))
    H().apply_file(str(PBF), locations=True, idx='flex_mem', filters=[osmium.filter.KeyFilter('railway', 'public_transport')])
    WORK.mkdir(parents=True, exist_ok=True)
    md5 = Path(str(PBF)+'.md5').read_text().split()[0]
    (WORK/'rails.json').write_text(json.dumps(dict(source=PBF.name, md5=md5, ways=ways)), encoding='utf-8')
    print(len(ways), 'ways')


def read(path): return json.loads(Path(path).read_text(encoding='utf-8'))


class Axis:
    """The game's axis within 2.6 km of a station point: chainage from it, lateral (+ right)."""
    def __init__(self, line, s):
        chain = np.asarray(line['chainage'], float); pts = np.asarray(line['alignment'], float)[:, [0, 2]]
        a, b = np.searchsorted(chain, [s-2600, s+2600]); a = max(0, a-1)
        self.c = chain[a:b+1]-s; self.p = pts[a:b+1]; self.d = np.diff(self.p, axis=0); self.L = np.linalg.norm(self.d, axis=1)
        self.zero = np.array([np.interp(0, self.c, self.p[:, k]) for k in (0, 1)])
    def on(self, p):
        v = np.asarray(p, float)-self.p[:-1]; u = np.clip((v*self.d).sum(1)/np.maximum(self.L**2, 1e-9), 0, 1)
        q = self.p[:-1]+self.d*u[:, None]; e = np.linalg.norm(np.asarray(p, float)-q, axis=1); i = int(e.argmin())
        dx, dz = self.d[i]/self.L[i]; lateral = -(p[0]-q[i][0])*dz+(p[1]-q[i][1])*dx
        return float(self.c[i]+u[i]*(self.c[i+1]-self.c[i])), float(math.copysign(e[i], lateral))


def lines():
    """The stations and axes as the built railway has them (every further line on)."""
    north = read(COAST/'lines/kozhikode.json'); relaid = read(COAST/'lines/ernakulam_chord.json')['coast_north']
    lo, hi = relaid['from_s'], relaid['to_s']
    keep = [(c, p) for c, p in zip(north['chainage'], north['alignment']) if c < lo-.001] + list(zip(relaid['chainage'], relaid['alignment'])) \
        + [(c, p) for c, p in zip(north['chainage'], north['alignment']) if c > hi+.001]
    north['chainage'] = [c for c, _ in keep]; north['alignment'] = [p for _, p in keep]
    return [north, read(COAST/'lines/kottayam.json'), read(COAST/'lines/dindigul.json')]


class Rails:
    def __init__(self):
        data = read(WORK/'rails.json'); self.source = data['source']; self.md5 = data['md5']
        self.pt = {}; self.adj = collections.defaultdict(list); self.main = set(); self.ways = {w['id']: w for w in data['ways']}
        segs = []
        for w in data['ways']:
            t = w['tags']
            if t.get('railway') != 'rail' or t.get('gauge', '1676') != '1676': continue
            for n, p in zip(w['nodes'], w['points']):
                self.pt[n] = p
                if not t.get('service'): self.main.add(n)
            for a, b in zip(w['nodes'], w['nodes'][1:]):
                self.adj[a].append((b, w['id'])); self.adj[b].append((a, w['id'])); segs.append((a, b, w['id']))
        self.segs = segs
        self.tree = cKDTree([[(self.pt[a][0]+self.pt[b][0])/2, (self.pt[a][1]+self.pt[b][1])/2] for a, b, _ in segs])
        self.platforms = [w for w in data['ways'] if w['tags'].get('railway') in ('platform', 'platform_edge') or w['tags'].get('public_transport') == 'platform']
    def turn(self, u, v, x):
        a = (self.pt[v][0]-self.pt[u][0], self.pt[v][1]-self.pt[u][1]); b = (self.pt[x][0]-self.pt[v][0], self.pt[x][1]-self.pt[v][1])
        den = math.hypot(*a)*math.hypot(*b); return 1. if den == 0 else (a[0]*b[0]+a[1]*b[1])/den


class Station:
    def __init__(self, rails, line, code):
        self.R = rails; self.st = next(s for s in line['stations'] if s['code'] == code); self.code = code
        self.op = next(o for o in line['operations']['stations'] if o['code'] == code)
        self.A = Axis(line, self.st['s']); self.near = [rails.segs[k] for k in rails.tree.query_ball_point(self.A.zero, 2100)]
        self.P = {}
        for a, b, _ in self.near:
            for n in (a, b):
                if n not in self.P: self.P[n] = self.A.on(rails.pt[n])
    def across(self, s):
        """Tracks crossing the section at s: [lateral, (a, b) with s rising, way]."""
        out = []
        for a, b, w in self.near:
            (sa, la), (sb, lb) = self.P[a], self.P[b]
            if sa != sb and min(sa, sb) <= s < max(sa, sb):
                lateral = la+(lb-la)*(s-sa)/(sb-sa)
                if abs(lateral) < 90 and abs(lb-la) < .5*abs(sb-sa): out.append((lateral, (a, b) if sb > sa else (b, a), w))
        return sorted(out)
    def pick(self, lateral, s=0.):
        rows = self.across(s); best = min(rows, key=lambda r: abs(r[0]-lateral))
        assert abs(best[0]-lateral) < 1.5, (self.code, lateral, [round(r[0], 1) for r in rows])
        return best
    def walk(self, u, v, goal, limit=2500., shun=()):
        """The shortest way on from the piece u -> v, never doubling back, to a node of
        `goal`; without one, the furthest it gets. Not over a node of `shun`. [found, nodes
        after v]."""
        queue = [(0., (u, v))]; dist = {(u, v): 0.}; prev = {}; far = (0., (u, v)); hit = None
        while queue:
            d, state = heapq.heappop(queue)
            if d > dist[state]: continue
            if d > far[0]: far = (d, state)
            if state[1] in goal: hit = state; break
            if d > limit: continue
            for x, w in self.R.adj[state[1]]:
                if x == state[0] or x in shun or self.R.turn(state[0], state[1], x) < .85: continue
                cost = d+math.dist(self.R.pt[state[1]], self.R.pt[x])+(200. if self.R.ways[w]['tags'].get('service') in ('yard', 'spur') else 0.)
                if cost < dist.get((state[1], x), 1e12): dist[(state[1], x)] = cost; prev[(state[1], x)] = state; heapq.heappush(queue, (cost, (state[1], x)))
        at = hit or far[1]; out = []
        while at != (u, v): out.append(at[1]); at = prev[at]
        return hit is not None, out[::-1]
    def through(self, lateral, s=0.):
        """The running line itself: straight on through every turnout, 1,500 m each way."""
        _, (a, b), _ = self.pick(lateral, s); nodes = {a, b}
        for u, v in ((a, b), (b, a)):
            while abs(self.on(v)[0]) < 1500:
                ways = [(self.R.turn(u, v, x), x) for x, _ in self.R.adj[v] if x != u]
                ways = [w for w in ways if w[0] > .85]
                if not ways: break
                u, v = v, max(ways)[1]; nodes.add(v)
        return nodes
    def on(self, n):
        if n not in self.P: self.P[n] = self.A.on(self.R.pt[n])
        return self.P[n]
    def loop(self, lateral, goal, s=0., shun=()):
        """A loop's way between the running lines: its nodes as (s, lateral), first to last."""
        _, (a, b), way = self.pick(lateral, s); ends = []
        for u, v in ((b, a), (a, b)):
            found, nodes = (True, []) if v in goal else self.walk(u, v, goal, shun=shun)
            ends.append((found, nodes))
        chain = ends[0][1][::-1]+[a, b]+ends[1][1]
        return dict(way=way, joined=[ends[0][0], ends[1][0]], line=[self.on(n) for n in chain], nodes=chain)


def lateral_at(line, s):
    for (a, x), (b, y) in zip(line, line[1:]):
        if min(a, b) <= s <= max(a, b) and a != b: return x+(y-x)*(s-a)/(b-a)
    return None


def middle(values): return float(np.median([v for v in values if v is not None]))


def turnout(across):
    d = abs(across)
    return max(math.sqrt(6*d*TURNOUT_RADIUS), 1.5*d*TURNOUT_NUMBER) if d > .01 else 0.


def link(across):
    """A middle loop's way in from a main: the turnout's curve and as steep as the mapped ones (Tirur's Down link: 12 m in 170 m)."""
    d = abs(across)
    return max(math.sqrt(6*d*TURNOUT_RADIUS), 14.*d) if d > .01 else 0.


def lay(station):
    """A station's override from LAYOUT and the map."""
    code = station.code; spec = LAYOUT[code]; at = float(spec.get('at', 0.))
    mains = {r[1]: r for r in spec['roads'] if r[2] == M}
    running = {lane: station.through(r[3], at) for lane, r in mains.items()}
    both = set().union(*running.values())
    loops = {r[0]: station.loop(r[3], both, at) for r in spec['roads'] if r[2] == L}
    # A middle loop: where it joins each of the two mains, not over the other one.
    ways = {}
    for r in spec['roads']:
        if len(r) < 7 or r[2] != L: continue
        ways[r[0]] = {lane: station.loop(r[3], running[lane], at, shun=running['U' if lane == 'D' else 'D']) for lane in 'DU'}
        own = ways[r[0]][r[1]]
        if all(own['joined']): loops[r[0]] = own
    for number, l in loops.items(): assert all(l['joined']), (code, number, 'is not joined at both ends', l['line'][0], l['line'][-1])
    start = max(l['line'][0][0] for l in loops.values()); end = min(l['line'][-1][0] for l in loops.values())
    zone = [s for s in range(-300, 301, 20) if start+150 < s < end-150]
    # Each road's distance from the axis: the median over the platforms' stretch.
    offset = {}
    for r in spec['roads']:
        if r[2] == M:
            nodes = running[r[1]]
            offset[r[0]] = middle([next((l for l, (a, b), _ in station.across(s) if a in nodes and b in nodes), None) for s in zone])
        else: offset[r[0]] = middle([lateral_at(loops[r[0]]['line'], s) for s in zone])
    mapped = {k: round(v, 2) for k, v in offset.items()}
    # Out from the mains, none nearer its neighbour than the standard spacing.
    d, u = mains['D'][0], mains['U'][0]
    between = [k for k in sorted(offset, key=offset.get) if offset[d] < offset[k] < offset[u]]
    need = SPACING_LEAST*(len(between)+1)
    if offset[u]-offset[d] < need:
        wide = need-(offset[u]-offset[d]); offset[u] += wide/2; offset[d] -= wide/2
    for side, base in ((1, u), (-1, d)):
        before = offset[base]
        for k in sorted([k for k in offset if (mapped[k]-mapped[base])*side > 0 and k not in between and k not in (d, u)], key=lambda k: mapped[k]*side):
            offset[k] = side*max(offset[k]*side, before*side+SPACING_LEAST); before = offset[k]
    for i, k in enumerate(between):
        offset[k] = min(max(offset[k], offset[d]+SPACING_LEAST*(i+1)), offset[u]-SPACING_LEAST*(len(between)-i))
    offset = {k: round(v, 2) for k, v in offset.items()}
    fans = {}
    for r in spec['roads']:
        if r[2] != L: continue
        l = loops[r[0]]['line']; f = fans.setdefault(r[1], dict(L=0., R=0.))
        f['L'] = round(max(f['L'], -l[0][0]), 1); f['R'] = round(max(f['R'], l[-1][0]), 1)
    outside = {}
    for number, way in ways.items():
        lane = next(x[1] for x in spec['roads'] if x[0] == number); other = 'U' if lane == 'D' else 'D'
        for k, e in enumerate('LR'):
            if e in next(x[6] for x in spec['roads'] if x[0] == number):
                assert way[other]['joined'][k], (code, number, e, 'does not join the other main')
                f = fans.setdefault(other, dict(L=0., R=0.))
                if f[e]:
                    # That side's own loops leave there too: a point of its own outside theirs.
                    outside[number, e] = round(max(f[e]+POINTS_APART, abs(way[other]['line'][-k][0])), 1); continue
                f[e] = round(max(f[e], abs(way[other]['line'][-k][0])), 1)
    half = {e: max(f[e] for f in fans.values()) for e in 'LR'}
    for f in fans.values():
        for e in 'LR': f[e] = f[e] or half[e]
    for lane in 'DU': fans.setdefault(lane, dict(half))
    order = sorted(offset, key=offset.get); roads = []
    # Where a main runs to one side at the end of the fan, and how far in it is over.
    def main_at(lane, s):
        nodes = running[lane]; return middle([next((l for l, (a, b), _ in station.across(x) if a in nodes and b in nodes), None) for x in (s-15, s, s+15)])
    fan_lateral, ease = {}, {}
    for e, sign in (('L', -1), ('R', 1)) if spec.get('swing') else ():
        for lane in 'DU':
            at_fan = main_at(lane, sign*half[e]); at_platform = offset[mains[lane][0]]
            if abs(at_fan-at_platform) < 2.0: continue
            fan_lateral.setdefault(lane, {})[e] = round(at_fan, 2)
            s = fans[lane][e]
            while s > 60 and abs(main_at(lane, sign*s)-at_platform) > .12*abs(at_fan-at_platform)+.3: s -= 10
            ease.setdefault(lane, {})[e] = round(max(1.12*(fans[lane][e]-s), math.sqrt(6*abs(at_fan-at_platform)*spec.get('ease_radius', EASE_RADIUS)), 60.), 1)
        lat = {lane: fan_lateral.get(lane, {}).get(e, offset[mains[lane][0]]) for lane in 'DU'}
        if lat['U']-lat['D'] < SPACING_LEAST:
            fan_lateral.setdefault('U', {})[e] = round(lat['D']+SPACING_LEAST, 2); ease.setdefault('U', {}).setdefault(e, 100.)
    # A middle loop's own ends: where it is clear at its own distance from both mains.
    ends = {}
    for number, way in ways.items():
        lane = next(x[1] for x in spec['roads'] if x[0] == number); other = 'U' if lane == 'D' else 'D'; joined = next(x[6] for x in spec['roads'] if x[0] == number)
        where = {}
        for e, sign in (('L', -1), ('R', 1)):
            if e not in joined: continue
            reach = min((outside.get((number, e), fans[l][e]) if l == other else fans[l][e])-link(offset[number]-fan_lateral.get(l, {}).get(e, offset[mains[l][0]])) for l in 'DU')
            where[e] = math.floor(reach)
        own = turnout(offset[number]-offset[mains[lane][0]])
        room = sum(where.get(e, fans[lane][e]-own) for e in 'LR')
        # Its two turnout roads part at `node` (their fouling distance): all of it where the
        # loop is long enough for a full train besides, else what is left over.
        clearance = {e: 90. if room > 615+2*110 else max(12., min(90., math.floor((room-615)/2-10))) for e in where}
        for e in where:
            tag = f'{code}_M{number}{e}'
            ends.setdefault(e, {})[str(number)] = dict(node=tag, s=(-1 if e == 'L' else 1)*where[e], link=f'{code}_LADDER_{e}{lane}{number}', other_link=f'{code}_LADDER_{e}{other}{number}', other_lane=other, clearance=clearance[e], signal=clearance[e]+10)
            if (number, e) in outside: ends[e][str(number)]['other_at'] = outside[number, e]
    faced = [r for r in spec['roads'] if r[4]]
    # Where each side's platforms stand: about the mapped ones' middle (the station point
    # where none is mapped whole), beside the straight part of that side's faced loops. Two
    # sides that share an island share the stretch.
    def swung(lane, e):
        """How far in from the fan the lane's main is still too far aside for a platform (a face follows its own track, SWING at most)."""
        across = abs(fan_lateral.get(lane, {}).get(e, offset[mains[lane][0]])-offset[mains[lane][0]])
        if across <= SWING: return 0.
        t = next(k/200 for k in range(201) if across*(1-(k/200)**2*(3-k/100)) <= SWING)
        return t*ease[lane][e]
    def main_way(lane):
        """The lane's main as laid: its distance at s."""
        def at(s):
            e = 'L' if s < 0 else 'R'; far = fan_lateral.get(lane, {}).get(e); line = offset[mains[lane][0]]
            if far is None: return line
            t = min(max((fans[lane][e]-abs(s))/ease[lane][e], 0.), 1.); return far+(line-far)*t*t*(3-2*t)
        return at
    # What else comes across behind a face: the mains that swing and the links of a middle loop.
    others = [(mains[lane][0], None, main_way(lane)) for lane in 'DU' if fan_lateral]
    for e in ends:
        for number, own in ends[e].items():
            for lane in 'DU':
                point = own['other_at'] if lane == own['other_lane'] and 'other_at' in own else fans[lane][e]
                start_at = main_way(lane)((-1 if e == 'L' else 1)*point); long = link(offset[int(number)]-start_at)
                def way(s, e=e, point=point, start_at=start_at, long=long, to=offset[int(number)]):
                    if (s < 0) != (e == 'L') or abs(s) > point: return None
                    t = min((point-abs(s))/long, 1.); return start_at+(to-start_at)*t*t*(3-2*t)
                others.append((int(number), e, way))
    def fouled(r, e):
        """How far in from the fan a track across the back of the road's face keeps it away."""
        i = order.index(r[0]); worst = 0.
        for side in r[4]:
            j = i+side; gap = abs(offset[order[j]]-offset[r[0]]) if 0 <= j < len(order) else 99.
            deep = gap/2 if gap < 2*(2.02+WIDTH)+4.04 and any(x[0] == order[j] and -side in x[4] for x in faced) else 2.02+WIDTH
            for number, end, way in others:
                if number == r[0] or (end and end != e): continue
                for d in range(int(fans[r[1]][e]), 0, -2):
                    s = -d if e == 'L' else d; lateral = way(s)
                    if lateral is None: continue
                    own_at = main_way(r[1])(s) if r[2] == M else offset[r[0]]
                    if -1. < (lateral-own_at)*side < deep+GAUGE: worst = max(worst, fans[r[1]][e]-d+PLATFORM_RAMP)
        return worst
    def stretch(numbers, pieces):
        clear = [-1e9, 1e9]
        for r in faced:
            if r[0] not in numbers: continue
            f = fans[r[1]]; ramp = turnout(offset[r[0]]-offset[mains[r[1]][0]]) if r[2] == L else 90.
            own = {e: ends[e][str(r[0])] for e in 'LR' if str(r[0]) in ends.get(e, {})}
            ramp = {e: fans[r[1]][e]-abs(own[e]['s'])+own[e]['signal'] if e in own else max(ramp, swung(r[1], e)) for e in 'LR'}
            ramp = {e: max(ramp[e], fouled(r, e)) for e in 'LR'}
            clear = [max(clear[0], -f['L']+ramp['L']), min(clear[1], f['R']-ramp['R'])]
        centre = sum((p[0]+p[1])/2 for p in pieces)/len(pieces) if pieces else 0.
        length = min(clear[1]-clear[0], PLATFORM); lo = min(max(centre-length/2, clear[0]), clear[1]-length)
        return [round(lo, 1), round(lo+length, 1)]
    joined = lambda a, b: 1 in a[4] and -1 in b[4] and order.index(b[0]) == order.index(a[0])+1
    island = any(1 in a[4] and -1 in b[4] and a[1] != b[1] and order.index(b[0]) == order.index(a[0])+1 for a in faced for b in faced)
    if isinstance(spec.get('platforms'), dict):
        # Each platform where it is mapped: {road: piece}, the roads of one island together
        # unless each face is as long as its own road allows (`each`).
        groups = [[r[0]] for r in faced]
        for a in faced:
            for b in faced:
                if a is not b and joined(a, b) and not spec.get('each'):
                    one, two = (next(g for g in groups if x[0] in g) for x in (a, b))
                    if one is not two: one += two; groups.remove(two)
        spans = {n: stretch(g, [spec['platforms'][k] for k in g if k in spec['platforms']]) for g in groups for n in g}
    else:
        lanes = [('D', 'U')] if island else [('D',), ('U',)]
        by_lane = {lane: stretch([r[0] for r in faced if r[1] in group], spec.get('platforms', [])) for group in lanes for lane in group if any(r[1] in group for r in faced)}
        spans = {r[0]: by_lane[r[1]] for r in faced}
    span = [max(p[0] for p in spans.values()), min(p[1] for p in spans.values())]
    for number, lane, service, _, faces, evidence in sorted(r[:6] for r in spec['roads']):
        i = order.index(number); width = WIDTH
        for side in faces:
            j = i+side
            if 0 <= j < len(order): width = min(width, abs(offset[order[j]]-offset[number])-4.1)
        way = loops[number]['way'] if service == L else station.pick(next(r[3] for r in spec['roads'] if r[0] == number), at)[2]
        road = dict(offset=offset[number], road=number, lane=lane, service=service, osm_way=way, platform_side=faces[0] if faces else 0,
            platform_width=round(max(0., width), 2) if faces else 0.)
        if len(faces) > 1: road['platform_sides'] = faces
        if faces: road['platform_at'] = spans[number]
        road['evidence'] = f"OSM way {way}, mapped {mapped[number]:+.1f} m from the axis" + (f"; turnouts {loops[number]['line'][0][0]:.0f} and {loops[number]['line'][-1][0]:.0f} m from the station point" if service == L else '') \
            + (f'; {evidence}' if evidence else '; no platform')
        roads.append(road)
    # The middle of the station's life (building, waiting people): the station point, kept
    # 180 m inside the platforms' ends.
    room = max(0., (span[1]-span[0])/2-180.); heart = min(max(0., (span[0]+span[1])/2-room), (span[0]+span[1])/2+room)
    out = dict(code=code, applies_with=['mapped_loops'], source=station.R.source, source_md5=station.R.md5,
        generator='tools/maps/station_loops.py', attribution='Map data (c) OpenStreetMap contributors, ODbL 1.0',
        why='docs/whole-map/loops.md: the station laid from its mapped tracks instead of its platform count.'+(' DOUBT: '+spec['doubt'] if 'doubt' in spec else ''),
        through=False, real_turnouts=True, yard_half_L=half['L'], yard_half_R=half['R'], fans=fans, station_heart=round(heart, 1), roads=roads)
    if fan_lateral: out['fan_lateral'] = fan_lateral; out['ease'] = ease
    for e in ends: out['road_ends_'+e] = ends[e]
    out['register_platforms'] = sum(max(1, len(r['platform_sides'])) if 'platform_sides' in r else 1 for r in roads if r['platform_width'] > 0)
    return out


def stations(codes):
    rails = Rails(); found = {}
    for line in lines():
        for s in line['stations']:
            if s['code'] in codes and s['code'] not in found: found[s['code']] = Station(rails, line, s['code'])
    return [found[c] for c in codes]


def survey(codes):
    everywhere = [s['code'] for line in lines() for s in line['stations']]
    for st in stations(codes or everywhere):
        print(f"\n{st.code} {st.st['name']}")
        nodes = st.R.main
        for lateral, (a, b), way in st.across(0.):
            service = st.R.ways[way]['tags'].get('service', 'main')
            if service == 'main': print(f'  {lateral:+6.1f} main  way {way}'); continue
            l = st.loop(lateral, nodes); p = l['line']
            print(f"  {lateral:+6.1f} {service:5} way {way}: {p[0][0]:.0f} {'joined' if l['joined'][0] else 'END'} .. {p[-1][0]:.0f} {'joined' if l['joined'][1] else 'END'}  ({p[-1][0]-p[0][0]:.0f} m)")


def summary(o):
    text = ' '.join(f"{r['road']}{r['lane']}{r['offset']:+.1f}{'L' if r['service'] == L else ''}{'' if r['platform_width'] else '(no face)'}" for r in sorted(o['roads'], key=lambda r: r['offset']))
    span = {r['road']: r['platform_at'] for r in o['roads'] if 'platform_at' in r}
    return f"{o['code']:5} D {o['fans']['D']['L']:.0f}+{o['fans']['D']['R']:.0f} U {o['fans']['U']['L']:.0f}+{o['fans']['U']['R']:.0f} platform {span} heart {o['station_heart']:.0f} | {text}" + (f"\n      mains at the fan {o['fan_lateral']} over {o['ease']}" if 'fan_lateral' in o else '') \
        + ''.join(f"\n      {e} {n}: own end {v['s']} clearance {v['clearance']}" for e in 'LR' for n, v in o.get('road_ends_'+e, {}).items())


def table(codes):
    """docs/whole-map/loops.md's table: what each station had, what it has now and from what."""
    before = before_roads()
    for code in codes:
        o = json.loads((OUT/f'{code}.json').read_text(encoding='utf-8')); was = before[code]
        def road(r):
            faces = r.get('platform_sides', [r['platform_side']]) if r['platform_width'] else []
            return f"{r['road']} {'Down' if r['lane'] == 'D' else 'Up'} {'main' if r['service'] == M else 'loop'} {r['offset']:+.1f}{' (platform)' if faces else ''}"
        old = ', '.join(f"{r['offset']:+.1f}" for r in sorted(was['roads'], key=lambda r: r['offset']))+(' (halt)' if was['through'] else '')
        turnouts = '; '.join(f"{r['road']}: {t[0]}" for r in o['roads'] if (t := re.findall(r'turnouts (-?\d+ and -?\d+)', r['evidence'])))
        print(f"| {code} | {old} | {', '.join(road(r) for r in sorted(o['roads'], key=lambda r: r['offset']))} | {turnouts} | {o['why'].split('DOUBT: ')[1] if 'DOUBT: ' in o['why'] else ''} |")


def before_roads():
    found = {}
    for f in ('kozhikode', 'kottayam', 'dindigul'):
        for o in read(COAST/'lines'/f'{f}.json')['operations']['stations']: found.setdefault(o['code'], o)
    return found


if __name__ == '__main__':
    step = sys.argv[1] if len(sys.argv) > 1 else ''; codes = sys.argv[2:]
    if step == 'extract': extract()
    elif step == 'survey': survey(codes)
    elif step == 'table': table(codes or [c for c in LAYOUT if (OUT/f'{c}.json').exists()])
    elif step in ('check', 'write'):
        for st in stations(codes or list(LAYOUT)):
            o = lay(st); print(summary(o))
            if step == 'write': (OUT/f'{st.code}.json').write_text(json.dumps(o, ensure_ascii=False, indent=1)+'\n', encoding='utf-8', newline='\n')
    else: print(__doc__)
