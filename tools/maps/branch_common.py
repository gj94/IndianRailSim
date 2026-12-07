"""Shared helpers for the Guruvayur branch and the Ernakulam chord generators.

Chainage axes as the game sees them (sim/layouts/kerala_coast.gd): the coast
axis is the northern continuation (lines/kozhikode.json, negative chainage)
followed by the coast route (route.json); the Kottayam line has its own axis
(lines/kottayam.json, chainage from its Ernakulam junction point). Lateral
offsets are positive to the right of increasing chainage, as in the layout.
"""
from __future__ import annotations
import json, math, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import kerala_route as kr
import numpy as np
from shapely.geometry import LineString, Point

COAST = ROOT/'data/routes/kerala_coast'
# The 6 October extract the built lines came from is no longer served; the
# rest of the map uses the 1 October one (docs/rest-of-map.md).
kr.PBF = kr.CACHE/'southern-zone-261001.osm.pbf'
RAILS = kr.CACHE.parent/'rest/rails.json'
SPACING = 5.3
ATTRIBUTION = 'Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.'


def load(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def ladder_span(a, b):
    """kerala_coast.gd _ladder_span: length of a crossover between two offsets."""
    off = abs(b-a)
    return max(100.0, max(off*13.0, math.sqrt(6.0*off*250.0)))


class Axis:
    """A chainage axis: 3D samples [x, y, z] and their chainage."""
    def __init__(self, alignment, chainage):
        self.pts = np.asarray(alignment, dtype=float)
        self.chain = np.asarray(chainage, dtype=float)
        self.xz = self.pts[:, [0, 2]]
        self.line = LineString(self.xz)
        self.cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(self.xz, axis=0), axis=1))]

    def _along(self, s):
        return float(np.interp(s, self.chain, self.cum))

    def xy(self, s):
        a = self._along(s)
        if s < self.chain[0] or s > self.chain[-1]:
            i = 0 if s < self.chain[0] else len(self.chain)-2
            d = (self.xz[i+1]-self.xz[i])/(self.chain[i+1]-self.chain[i])
            base = self.xz[0] if s < self.chain[0] else self.xz[-1]
            return base + d*(s-(self.chain[0] if s < self.chain[0] else self.chain[-1]))
        return np.array(self.line.interpolate(a).coords[0])

    def height(self, s):
        return float(np.interp(s, self.chain, self.pts[:, 1]))

    def tangent(self, s):
        a = self.xy(s-2.5); b = self.xy(s+2.5); d = b-a
        return d/np.linalg.norm(d)

    def point(self, s, lateral=0.0):
        t = self.tangent(s)
        return self.xy(s) + np.array([-t[1], t[0]])*lateral

    def local(self, lo, hi):
        """The same axis cut to chainage lo..hi (faster projections)."""
        k = (self.chain >= lo) & (self.chain <= hi)
        return Axis(self.pts[k], self.chain[k])

    def frame(self, p):
        """(chainage, lateral) of a plan point."""
        a = self.line.project(Point(p))
        s = float(np.interp(a, self.cum, self.chain))
        t = self.tangent(s)
        return s, float(np.dot(np.asarray(p, dtype=float)-self.xy(s), np.array([-t[1], t[0]])))


def coast_axis(relay=None):
    """Coast axis with the northern continuation (Kozhikode first). `relay`: a
    `coast_north` block (lines/ernakulam_chord.json) spliced in, as the layout
    does with the Ernakulam chord on (kerala_coast.gd _coast_north)."""
    route = load(COAST/'route.json'); north = load(COAST/'lines/kozhikode.json')
    alignment, chainage = north['alignment'], north['chainage']
    if relay:
        alignment, chainage = splice_relay(alignment, chainage, relay)
    return Axis(alignment+route['alignment'], chainage+route['chainage']), route, north


def splice_relay(alignment, chainage, relay):
    """The continuation's alignment with chainage from_s..to_s replaced by the
    relay's own points (both ends kept: the relay starts and ends on them)."""
    lo, hi = float(relay['from_s']), float(relay['to_s'])
    keep_a = [(p, s) for p, s in zip(alignment, chainage) if float(s) < lo-.001]
    keep_b = [(p, s) for p, s in zip(alignment, chainage) if float(s) > hi+.001]
    return ([p for p, _ in keep_a]+relay['alignment']+[p for p, _ in keep_b],
            [s for _, s in keep_a]+relay['chainage']+[s for _, s in keep_b])


def kottayam_axis():
    k = load(COAST/'lines/kottayam.json')
    return Axis(k['alignment'], k['chainage']), k


def hermite(p0, t0, p1, t1, count, scale=1.0):
    out = []
    length = math.dist(p0, p1)*scale
    for i in range(1, count):
        t = i/count; t2 = t*t; t3 = t2*t
        out.append([(2*t3-3*t2+1)*p0[k] + (t3-2*t2+t)*length*t0[k] + (-2*t3+3*t2)*p1[k] + (t3-t2)*length*t1[k] for k in range(2)])
    return out


def radii(shape, step=3):
    """Circumradius at each sample (inf on straight), 3-sample chord."""
    out = np.full(len(shape), np.inf)
    for i in range(step, len(shape)-step):
        a, b, c = shape[i-step], shape[i], shape[i+step]
        area = abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))*.5
        if area > 1e-6: out[i] = math.dist(a, b)*math.dist(b, c)*math.dist(c, a)/(4*area)
    return out


def resample(points, spacing=5.0):
    pts = np.asarray(points, dtype=float)
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    keep = np.r_[True, np.diff(cum) > 1e-6]
    pts = pts[keep]; cum = cum[keep]
    s = np.r_[np.arange(0, cum[-1], spacing), cum[-1]]
    return np.stack([np.interp(s, cum, pts[:, i]) for i in range(2)], axis=1)


def rail_profile(xz, chain, ends):
    """SRTM-derived, grade-limited rail heights as on the other lines; `ends`
    is a list of (chainage, height, blend_m) pinned to an existing line."""
    dem = kr.Elevation()
    ground = dem.sample(xz[:, 0], xz[:, 1])
    covered = float(np.mean(ground != 0))
    from scipy.ndimage import gaussian_filter1d, percentile_filter
    rail = gaussian_filter1d(percentile_filter(ground, 25, size=81), 45, mode='nearest') + 1.2
    rail = np.maximum(rail, 4.5)
    for at, y, blend_m in ends:
        for i, s in enumerate(chain):
            d = abs(s-at)
            if d < blend_m+100:
                b = np.clip((d-100)/blend_m, 0, 1); b = b*b*(3-2*b)
                rail[i] = y*(1-b) + rail[i]*b
    for _ in range(2):
        for i in range(1, len(rail)): rail[i] = min(rail[i], rail[i-1]+.0625)
        for i in range(len(rail)-2, -1, -1): rail[i] = min(rail[i], rail[i+1]+.0625)
    return rail, ground, covered


def curve_zones(xz, chain, line_speed):
    """The game's curve rule (kerala_coast.gd curve_zones): 4.18 sqrt(R) km/h in
    5 km/h steps, 50 m chords every 10 m, 40 m transitions, merged under 200 m."""
    line = LineString(xz); cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    def at(s): return np.array(line.interpolate(float(np.interp(s, chain, cum))).coords[0])
    runs = []; run = None; s = chain[0]+50
    while s < chain[-1]-50:
        a, b, c = at(s-50), at(s), at(s+50)
        area = abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))*.5
        r = math.inf if area < 1e-6 else math.dist(a, b)*math.dist(b, c)*math.dist(c, a)/(4*area)
        limit = max(30.0, math.floor(4.18*math.sqrt(r)/5)*5) if r < math.inf else math.inf
        if limit < line_speed:
            if run is None: run = dict(start=s, end=s, limit=limit, min_radius=r)
            run['end'] = s; run['limit'] = min(run['limit'], limit); run['min_radius'] = min(run['min_radius'], r)
        elif run is not None: runs.append(run); run = None
        s += 10
    if run is not None: runs.append(run)
    merged = []
    for r in runs:
        z = dict(start=r['start']-40, end=r['end']+40, limit=r['limit'], min_radius=r['min_radius'])
        if merged and z['start']-merged[-1]['end'] < 200:
            merged[-1]['end'] = z['end']; merged[-1]['limit'] = min(merged[-1]['limit'], z['limit']); merged[-1]['min_radius'] = min(merged[-1]['min_radius'], z['min_radius'])
        else: merged.append(z)
    return [dict(start=round(z['start'], 1), end=round(z['end'], 1), limit_kmh=z['limit'], min_radius_m=round(z['min_radius'])) for z in merged]


def gradients(chain, rail, step=200.0):
    """Grade posts: mean grade over each `step` metres, merged where equal to 0.1%."""
    out = []
    s = chain[0]
    while s < chain[-1]:
        e = min(chain[-1], s+step)
        g = (np.interp(e, chain, rail)-np.interp(s, chain, rail))/max(e-s, 1e-6)*100
        g = round(float(g), 2)
        if out and abs(out[-1]['percent']-g) < .1: out[-1]['end'] = round(float(e), 1)
        else: out.append(dict(start=round(float(s), 1), end=round(float(e), 1), percent=g))
        s = e
    return out


def mapped_spans(path, points, segments, line, chain_of):
    """Bridge/tunnel ways on a mapped path, in a line's chainage."""
    spans = []
    for a_node, b_node in zip(path, path[1:]):
        w = segments[min(a_node, b_node), max(a_node, b_node)]
        if not (w['tags'].get('bridge') or w['tags'].get('tunnel')): continue
        pa = Point(points[a_node]); pb = Point(points[b_node])
        if line.distance(pa) > 30 or line.distance(pb) > 30: continue
        lo, hi = sorted([chain_of(pa), chain_of(pb)])
        if spans and spans[-1]['osm_id'] == w['id']: spans[-1]['start'] = round(min(lo, spans[-1]['start']), 3); spans[-1]['end'] = round(max(hi, spans[-1]['end']), 3)
        else: spans.append(dict(start=round(lo, 3), end=round(hi, 3), osm_id=w['id'], tags=w['tags']))
    spans.sort(key=lambda sp: sp['start'])
    bridges = []
    for sp in spans:
        if sp['tags'].get('bridge') and sp['tags'].get('bridge') != 'no':
            br = dict(start=round(sp['start']-6, 3), end=round(sp['end']+6, 3), mapped_bridge=True, sources=[str(sp['osm_id'])], water_height=None)
            if bridges and br['start'] <= bridges[-1]['end']:
                bridges[-1]['end'] = max(bridges[-1]['end'], br['end']); bridges[-1]['sources'] += br['sources']
            else: bridges.append(br)
    return spans, bridges


def rail_graph(data):
    from collections import defaultdict
    graph = defaultdict(list); points = {}; segments = {}
    for w in data['ways']:
        if w['tags'].get('railway') != 'rail' or w['tags'].get('gauge', '1676') != '1676': continue
        penalty = 5.0 if w['tags'].get('service') else 1.0
        for node, p in zip(w['nodes'], w['points']): points[node] = p
        for a, b in zip(w['nodes'], w['nodes'][1:]):
            d = math.dist(points[a], points[b])
            graph[a].append((b, d*penalty)); graph[b].append((a, d*penalty))
            segments[min(a, b), max(a, b)] = w
    return graph, points, segments


def shortest(graph, start, end):
    import heapq
    queue = [(0.0, start)]; dist = {start: 0.0}; prev = {}
    while queue:
        d, n = heapq.heappop(queue)
        if n == end: break
        if d > dist[n]: continue
        for m, c in graph[n]:
            if d+c < dist.get(m, math.inf): dist[m] = d+c; prev[m] = n; heapq.heappush(queue, (d+c, m))
    assert end in dist, ('disconnected', start, end)
    path = [end]
    while path[-1] != start: path.append(prev[path[-1]])
    return path[::-1]


def transect(data, line, cum_chain, s, half=60.0, kinds=('rail', 'platform')):
    """Every railway/platform way crossing the normal to `line` at chainage s
    (line chainage = cum_chain(s) along `line`): [(lateral, way id, railway, service)]."""
    a = cum_chain(s)
    q = np.array(line.interpolate(a).coords[0]); r = np.array(line.interpolate(min(a+5, line.length)).coords[0])
    if a+5 > line.length: r = q; q = np.array(line.interpolate(a-5).coords[0])
    v = (r-q)/np.linalg.norm(r-q); n = np.array([-v[1], v[0]]); q = np.array(line.interpolate(a).coords[0])
    axis = LineString([q-n*half, q+n*half]); out = []
    for w in data['ways']:
        if w['tags'].get('railway') not in kinds: continue
        g = LineString(w['points']).intersection(axis)
        if g.is_empty: continue
        for pt in ([g] if g.geom_type == 'Point' else list(getattr(g, 'geoms', []))):
            if pt.geom_type == 'Point':
                out.append((round(float(np.dot(np.array(pt.coords[0])-q, n)), 1), w['id'], w['tags'].get('railway'), w['tags'].get('service', '')))
    return sorted(out)


# Dubins-style curve-straight-curve paths (constant radius arcs), for reconstructed links.
def _arc(c,R,a_from,a_to,s,step):
    if s>0: da=(a_to-a_from)%(2*math.pi)
    else: da=-((a_from-a_to)%(2*math.pi))
    k=max(1,int(abs(da)*R/step)+1)
    return [(c+R*np.array([math.cos(a_from+da*i/k),math.sin(a_from+da*i/k)])).tolist() for i in range(k+1)], abs(da)*R
def dubins(p0,h0,p1,h1,R0,R1=None,step=5.0):
    R1=R1 or R0
    p0=np.asarray(p0,float);p1=np.asarray(p1,float)
    th0=math.atan2(h0[1],h0[0]); th1=math.atan2(h1[1],h1[0]); out=[]
    for s0 in (1,-1):
        for s1 in (1,-1):
            c0=p0+s0*R0*np.array([-math.sin(th0),math.cos(th0)])
            c1=p1+s1*R1*np.array([-math.sin(th1),math.cos(th1)])
            d=c1-c0; D=np.linalg.norm(d); phi=math.atan2(d[1],d[0])
            # general tangent: q0=c0+s0*R0*(sin t,-cos t), q1=c1+s1*R1*(sin t,-cos t); (q1-q0) x (cos t, sin t)=0
            k=(s0*R0-s1*R1)
            if abs(k)>D: continue
            for t in (phi+math.asin(k/D), phi+math.pi-math.asin(k/D)):
                n=np.array([math.sin(t),-math.cos(t)])
                q0=c0+s0*R0*n; q1=c1+s1*R1*n
                if np.dot(q1-q0,[math.cos(t),math.sin(t)])<0: continue
                A,l0=_arc(c0,R0,math.atan2(*(p0-c0)[::-1]),math.atan2(*(q0-c0)[::-1]),s0,step)
                B,l1=_arc(c1,R1,math.atan2(*(q1-c1)[::-1]),math.atan2(*(p1-c1)[::-1]),s1,step)
                L=l0+np.linalg.norm(q1-q0)+l1
                n_=max(1,int(np.linalg.norm(q1-q0)/step))
                S=[(q0+(q1-q0)*i/n_).tolist() for i in range(1,n_)]
                out.append((L,A+S+B,(s0,s1),l0/R0,l1/R1))
    return sorted(out,key=lambda x:x[0])
