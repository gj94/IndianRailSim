"""Kayamkulam Junction on its mapped track (docs/kayamkulam-junction.md).

Writes data/routes/kerala_coast/station_overrides/KYJ.json: the station's
`plan` (sim/layouts/kerala_coast.gd _plan_station: tracks as curves through
knots on the coast axis, the mapped crossovers, the platform roads with their
mapped platform spans) and `kottayam_south` (the Kottayam line's last stretch
re-laid on the mapped track into the station).

  python -I tools/maps/kayamkulam_junction.py --extract   # .local/kyj/rails.json from the pbf (once)
  python -I tools/maps/kayamkulam_junction.py             # the override file
  python -I tools/maps/kayamkulam_junction.py --report    # the figures only, nothing written

Source: OpenStreetMap, Geofabrik Southern Zone extract of 1 October 2026
(southern-zone-261001.osm.pbf, KERALA_ROUTE_CACHE), ODbL 1.0. Not checked
against imagery. Positions are metres south of the station node along the
coast axis ("rel"); laterals are metres from the axis, west positive.
"""
from __future__ import annotations
import json, math, os, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CACHE = Path(os.environ.get('KERALA_ROUTE_CACHE', ROOT/'.local/kerala-route'))
sys.path.insert(0, str(CACHE/'python'))
import numpy as np
from scipy.ndimage import gaussian_filter1d

COAST = ROOT/'data/routes/kerala_coast'
WORK = ROOT/'.local/kyj'
PBF = CACHE/'southern-zone-261001.osm.pbf'
BBOX = (76.47, 9.13, 76.56, 9.23)
MIN_SPACING = 4.3          # track centres the map draws closer than this are moved apart
W_SPACING = 4.6            # the coast pair at the platforms (mapped 4.6 where both are drawn with care)
CLEAR_AT = 4.0             # a road is clear of points where the diverging track is this far off
K_END_REL = -1142.0        # where the Kottayam axis ends (coast rel): the mapped pair is 5 m apart there
K_CUT = 111700.0           # old Kottayam chainage up to which the alignment is the mapped track


def extract():
    import osmium
    from pyproj import Transformer
    project = Transformer.from_crs('EPSG:4326', 'EPSG:32643', always_xy=True)

    def xy(lon, lat):
        e, n = project.transform(lon, lat)
        return [round(e-642000.0, 3), round(1102000.0-n, 3)]

    def inside(lon, lat): return BBOX[0] <= lon <= BBOX[2] and BBOX[1] <= lat <= BBOX[3]

    class Rails(osmium.SimpleHandler):
        def __init__(self):
            super().__init__(); self.ways = []; self.nodes = []

        def node(self, n):
            if inside(n.location.lon, n.location.lat):
                self.nodes.append(dict(id=n.id, tags=dict(n.tags), point=xy(n.location.lon, n.location.lat)))

        def way(self, w):
            if not all(n.location.valid() for n in w.nodes) or not any(inside(n.lon, n.lat) for n in w.nodes): return
            self.ways.append(dict(id=w.id, tags=dict(w.tags), nodes=[n.ref for n in w.nodes], points=[xy(n.lon, n.lat) for n in w.nodes]))
    h = Rails()
    h.apply_file(str(PBF), locations=True, idx='flex_mem', filters=[osmium.filter.KeyFilter('railway', 'public_transport')])
    WORK.mkdir(parents=True, exist_ok=True)
    (WORK/'rails.json').write_text(json.dumps(dict(source=PBF.name, ways=h.ways, nodes=h.nodes)), encoding='utf-8')
    print(len(h.ways), 'ways', len(h.nodes), 'nodes ->', WORK/'rails.json')


class Axis:
    """A chainage axis as the layout sees it: (s, lateral) of a plan point and back."""
    def __init__(self, alignment, chainage, lo=-1e18, hi=1e18):
        c = np.asarray(chainage, float); k = (c >= lo) & (c <= hi)
        self.c = c[k]; p = np.asarray(alignment, float)[k]
        self.xz = p[:, [0, 2]]; self.h = p[:, 1]

    def frame(self, p):
        p = np.asarray(p, float); d = self.xz[1:]-self.xz[:-1]; L = (d**2).sum(1)
        t = np.clip(((p-self.xz[:-1])*d).sum(1)/L, 0, 1); q = self.xz[:-1]+d*t[:, None]
        i = ((p-q)**2).sum(1).argmin()
        dx, dz = d[i]/math.sqrt(L[i]); v = p-q[i]
        return float(self.c[i]+t[i]*(self.c[i+1]-self.c[i])), float(v[0]*-dz+v[1]*dx)

    def point(self, s, lateral=0.0):
        i = int(np.clip(np.searchsorted(self.c, s)-1, 0, len(self.c)-2))
        t = (s-self.c[i])/(self.c[i+1]-self.c[i]); d = self.xz[i+1]-self.xz[i]; n = d/np.linalg.norm(d)
        return self.xz[i]+d*t+np.array([-n[1], n[0]])*lateral

    def height(self, s): return float(np.interp(s, self.c, self.h))


def resample(points, spacing=5.0):
    pts = np.asarray(points, float)
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    keep = np.r_[True, np.diff(cum) > 1e-6]; pts = pts[keep]; cum = cum[keep]
    s = np.r_[np.arange(0, cum[-1], spacing), cum[-1]]
    return np.stack([np.interp(s, cum, pts[:, i]) for i in range(2)], axis=1)


def smooth(points, sigma_m, spacing=5.0):
    r = resample(points, spacing)
    return gaussian_filter1d(r, sigma_m/spacing, axis=0, mode='nearest')


def chain(ways, ids):
    """Ways joined end to end in the order given; a negative id is taken reversed."""
    out = []
    for i in ids:
        pts = ways[abs(i)]['points']
        if i < 0: pts = pts[::-1]
        if out and math.dist(out[-1], pts[0]) < .05: pts = pts[1:]
        out += pts
    return out


class Track:
    """A track's lateral along the coast axis (rel s rising), from plan points."""
    def __init__(self, coast, s0, points):
        f = sorted((coast.frame(p) for p in points))
        self.s = np.array([a-s0 for a, _ in f]); self.y = np.array([b for _, b in f])

    def at(self, s): return float(np.interp(s, self.s, self.y))


def build(report=False):
    rails = json.loads((WORK/'rails.json').read_text(encoding='utf-8'))
    ways = {w['id']: w for w in rails['ways']}
    route = json.loads((COAST/'route.json').read_text(encoding='utf-8'))
    kott = json.loads((COAST/'lines/kottayam.json').read_text(encoding='utf-8'))
    station = next(s for s in route['stations'] if s['code'] == 'KYJ')
    s0 = float(station['s'])
    coast = Axis(route['alignment'], route['chainage'], s0-5000, s0+4000)

    # The four running tracks through the station, north to south, as mapped (20 m
    # Gaussian over 5 m samples takes the polyline's corners out).
    lines = dict(
        W1=chain(ways, [-620173334, -661604977]),                                   # coast Up line, platform 1
        W2=chain(ways, [620173327, 608426664, 827739544, 827738561, -827738563, -619142870, -178708239]),  # coast Down line, platform 2, Kollam Up line
        E1=chain(ways, [-608429017, -661604985, 827738564, 619142867, 619142868]),  # Kottayam Up line, platform 3, Kollam Down line
        E2=chain(ways, [-520212088]))                                               # Kottayam Down line, platform 4
    mapped = {k: Track(coast, s0, smooth(v, 20.0)) for k, v in lines.items()}
    loop = Track(coast, s0, ways[640935828]['points'])
    w1, w2, e1, e2 = (mapped[k] for k in ('W1', 'W2', 'E1', 'E2'))

    def lat_w2(s): return max(w2.at(s), e1.at(s)+MIN_SPACING) if s < -700 else w2.at(s)

    def lat_e1(s): return e1.at(s)

    def lat_e2(s): return min(e2.at(s), lat_e1(s)-MIN_SPACING)

    def lat_w1(s):
        # The west road is drawn with five points in 2.4 km (a straight line from the
        # coast crossover to the platform, cutting within 1.3 m of the next road): it
        # is kept at least a track spacing from its neighbour, and parallel to it
        # along the platforms.
        if s <= -1072: return max(w1.at(s), lat_w2(s)+MIN_SPACING)
        if s <= -468: return max(w1.at(s), lat_w2(s)+(MIN_SPACING if s < -613 else W_SPACING))
        if s <= 121: return lat_w2(s)+W_SPACING
        if s <= 189: return lat_w2(s)+np.interp(s, [121, 189], [W_SPACING, 3.6])
        return lat_w2(s)+np.interp(s, [189, 268], [3.6, 0.0])


    # --- the Kottayam line's last stretch on the mapped track -----------------
    ka = np.array([[p[0], p[2]] for p in kott['alignment']]); kc = np.array(kott['chainage']); kh = np.array([p[1] for p in kott['alignment']])
    cut = int(np.searchsorted(kc, K_CUT))
    first = cut-80                                     # 400 m of the old (smoothed, mapped) alignment as lead-in
    raw = np.array(lines['E1'])
    # mapped vertices beyond the cut: those south of the cut point along the way
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(raw, axis=0), axis=1))]
    seg = raw[1:]-raw[:-1]; L = (seg**2).sum(1)
    t = np.clip(((ka[cut]-raw[:-1])*seg).sum(1)/L, 0, 1); q = raw[:-1]+seg*t[:, None]
    i = ((ka[cut]-q)**2).sum(1).argmin()
    tail = np.vstack([ka[first:cut+1], raw[i+1:]])
    sm = gaussian_filter1d(resample(tail, 5.0), 8.0, axis=0, mode='nearest')    # 40 m, as the line was made
    sm[:81] = ka[first:cut+1]*(1-np.linspace(0, 1, 81)[:, None])+sm[:81]*np.linspace(0, 1, 81)[:, None]
    rel = np.array([coast.frame(p)[0]-s0 for p in sm])
    end = int(np.argmax(rel[81:] >= K_END_REL))+81     # first sample at or beyond the end
    # the end point exactly at K_END_REL on the smoothed curve
    f = (K_END_REL-rel[end-1])/(rel[end]-rel[end-1])
    last = sm[end-1]+(sm[end]-sm[end-1])*f
    new_xz = np.vstack([sm[1:end], last])
    step = np.linalg.norm(np.diff(np.vstack([ka[first], new_xz]), axis=0), axis=1)
    new_c = kc[first]+np.cumsum(step)
    k_len = float(new_c[-1])
    end_s, end_lat = coast.frame(last)
    end_h = coast.height(end_s)
    new_h = np.interp(new_c, [kc[first], k_len], [kh[first], end_h])
    k_axis = Axis([[p[0], h, p[1]] for p, h in zip(np.vstack([ka[first-40:first+1], new_xz]), np.r_[kh[first-40:first+1], new_h])], np.r_[kc[first-40:first+1], new_c])
    k_down = k_axis.point(k_len-.001, -5.3)
    kd_s, kd_lat = coast.frame(k_down)
    # the smoothed Kottayam Up track south of the axis' end is the E1 road's shape
    k_track = Track(coast, s0, sm)

    def lat_e1k(s): return k_track.at(s) if s < -700 else lat_e1(s)

    def lat_e2k(s): return min(e2.at(s), lat_e1k(s)-MIN_SPACING)

    def lat_loop(s): return min(loop.at(s), lat_e2k(s)) if -819.9 < s < 174.9 else lat_e2k(s)

    def lat_w2k(s): return max(w2.at(s), lat_e1k(s)+MIN_SPACING) if s < -700 else w2.at(s)

    def lat_w1k(s):
        if s <= -613: return max(w1.at(s), lat_w2k(s)+MIN_SPACING)
        return lat_w1(s)

    # --- tracks as knots ------------------------------------------------------
    nodes = {}

    def knots(lat, marks, lo, hi, step=30.0, first=None):
        """[s, lateral, node] from lo to hi: every named node and a knot about every
        `step` m between them."""
        at = sorted(set([lo, hi]+[m[0] for m in marks]))
        names = {m[0]: m[1] for m in marks}
        out = []
        for a, b in zip(at[:-1], at[1:]):
            n = max(1, int(round((b-a)/step)))
            for k in range(n):
                s = a+(b-a)*k/n
                out.append([s, lat(s), names.get(s)])
        out.append([hi, lat(hi), names.get(hi)])
        if first: out[0] = first
        for k in out:
            if k[2]: nodes[k[2]] = (k[0], k[1])
        return out

    tracks = [
        dict(id='W1', knots=knots(lat_w1k, [(-1410, 'LU'), (-1296, 'N7W'), (-1072, 'N6W'), (-613, 'N1W'), (121, 'SW'), (268, 'RU')], -1410, 268),
             speeds={'SW': 30}, turnout=['SW'], osm_ways=[620173334, 661604977, 640935847]),
        dict(id='W2', knots=knots(lat_w2k, [(-1456, 'LD'), (-1217, 'N7E'), (-987, 'N6E'), (-978, 'N4C'), (-724, 'N2C'), (-690, 'N1E'), (268, 'RU'), (282, 'X8U'), (484, 'X9U'), (560, 'RUO')], -1456, 560),
             osm_ways=[620173327, 608426664, 827739544, 827738561, 827738563]),
        dict(id='E1', knots=knots(lat_e1k, [(-942, 'N5K'), (-904, 'N4K'), (-893, 'N3K'), (-812, 'N2K'), (331, 'RD'), (381, 'X8D'), (393, 'X9D'), (450, 'RDO')], end_s-s0, 450,
                                  first=[end_s-s0, end_lat, 'KU']), line_end={'KU': ['kottayam', 'U']}, osm_ways=[608429017, 661604985, 827738564]),
        dict(id='E2', knots=knots(lat_e2k, [(-1035, 'N5E'), (-829, 'N3E'), (-820, 'NL'), (175, 'SL')], kd_s-s0, 200, first=[kd_s-s0, kd_lat, 'KD'])+[[331.0, lat_e1(331), 'RD']],
             line_end={'KD': ['kottayam', 'D']}, speeds={'SL': 30}, turnout=['SL'], osm_ways=[520212088, 640935841]),
        dict(id='LP', knots=knots(lat_loop, [(-820, 'NL'), (175, 'SL')], -820, 175, step=25.0), speeds={'NL': 30}, osm_ways=[640935828]),
    ]
    # The loop leaves and rejoins as a turnout curve, not through the mapped corner 60 m from each end.
    tracks[-1]['knots'] = [k for k in tracks[-1]['knots'] if k[2] or (-820+60 < k[0] < 175-60)]
    nodes['KU'] = (end_s-s0, end_lat); nodes['KD'] = (kd_s-s0, kd_lat)
    crossovers = [
        dict(id='N1', a='N1E', b='N1W', osm_way=640935839), dict(id='N2', a='N2K', b='N2C', osm_way=640935837),
        dict(id='N3', a='N3K', b='N3E', osm_way=640935829), dict(id='N4', a='N4C', b='N4K', osm_way=640935831),
        dict(id='N5', a='N5E', b='N5K', osm_way=640935833), dict(id='N6', a='N6W', b='N6E', osm_way=640935835),
        dict(id='N7', a='N7W', b='N7E', osm_way=640935823), dict(id='S8', a='X8U', b='X8D', osm_way=640935843),
        dict(id='S9', a='X9D', b='X9U', osm_way=640935845)]
    lat_of = dict(W1=lat_w1k, W2=lat_w2k, E1=lat_e1k, E2=lat_e2k, LP=lat_loop)
    on = {}
    for t in tracks:
        for k in t['knots']:
            if k[2]: on.setdefault(k[2], []).append(t['id'])

    def smoothstep(a, b, x):
        u = min(1.0, max(0.0, (x-a)/(b-a))); return u*u*(3-2*u)

    # --- clearances: how far from each switch a road is clear of the diverging track
    clearance = {}

    def clear(node, other_lat, track_lat, toward):
        s, _ = nodes[node]; d = 0.0
        while d < 195.0:
            d += 1.0
            if abs(other_lat(s+toward*d)-track_lat(s+toward*d)) >= CLEAR_AT: break
        clearance[node] = max(clearance.get(node, 0.0), min(195.0, math.ceil((d+8.0)/5.0)*5.0))
    for x in crossovers:
        (sa, ya), (sb, yb) = nodes[x['a']], nodes[x['b']]
        diag = lambda s, sa=sa, ya=ya, sb=sb, yb=yb: ya+(yb-ya)*smoothstep(sa, sb, s)
        for end, far in ((x['a'], x['b']), (x['b'], x['a'])):
            toward = 1.0 if nodes[far][0] > nodes[end][0] else -1.0
            # the track through `end` is the one its node stands on that the other end does not
            own = [t for t in on[end] if t not in on[far]][0]
            clear(end, diag, lat_of[own], toward)
    clear('RU', lat_w1k, lat_w2k, -1.0); clear('RD', lambda s: np.interp(s, [200, 331], [lat_e2k(200), lat_e1(331)]) if s > 200 else lat_e2k(s), lat_e1k, -1.0)
    clear('NL', lat_loop, lat_e2k, 1.0); clear('SL', lat_loop, lat_e2k, -1.0)

    # --- platform roads ---------------------------------------------------------
    def face(way, lo_lat, hi_lat):
        """Extent along the axis of the platform edge between two laterals."""
        f = [coast.frame(p) for p in ways[way]['points']]
        s = [a-s0 for a, b in f if lo_lat <= b <= hi_lat]
        return [round(min(s), 1), round(max(s), 1)]
    west = face(827854369, 15, 30); island = face(827854368, -5, 15); east = face(273481410, -30, -3)

    def signal(node): return clearance[node]+15.0 if node in clearance else 8.0
    road_list = [
        dict(road=1, track='E1', a='N2K', b='RD', platform=island, lane='U', serves='kottayam', side=1, number=3, osm_way=661604985),
        dict(road=2, track='W2', a='N1E', b='RU', platform=island, lane='D', serves='', side=-1, number=2, osm_way=827739544),
        dict(road=3, track='E2', a='NL', b='SL', platform=east, lane='D', serves='kottayam', side=-1, number=4, osm_way=520212088),
        dict(road=4, track='LP', a='NL', b='SL', platform=east, lane='D', serves='kottayam', side=1, number=5, osm_way=640935828, loop=True),
        dict(road=5, track='W1', a='N1W', b='SW', platform=west, lane='U', serves='', side=1, number=1, osm_way=661604977)]
    roads = []; plan_roads = {}
    for r in road_list:
        lo, hi = nodes[r['a']][0], nodes[r['b']][0]
        mid = [lat_of[r['track']](s) for s in np.arange(max(lo, r['platform'][0]), min(hi, r['platform'][1]), 20.0)]
        offset = round(float(np.median(mid)), 2)
        roads.append(dict(offset=offset, road=r['road'], lane=r['lane'], service='loop' if r.get('loop') else 'main', platform_side=r['side'], platform_width=3.43,
                          platform_numbers=[r['number']], serves=r['serves'], osm_way=r['osm_way'],
                          evidence='OSM 2026-10-01 way %d; lateral: median along its platform; platform %d by the map\'s ref tags (not settled)' % (r['osm_way'], r['number'])))
        plan_roads[str(r['road'])] = dict(track=r['track'], a=r['a'], b=r['b'], platform=[s0+max(lo+1, r['platform'][0]), s0+min(hi-1, r['platform'][1])],
                                          signals=[signal(r['a']), signal(r['b'])])
    for t in tracks:
        t['knots'] = [[round(s0+k[0], 3), round(k[1], 3)]+([k[2]] if k[2] else []) for k in t['knots']]
    plan = dict(tracks=tracks, crossovers=crossovers, roads=plan_roads, clearance=clearance,
                outer=dict(LD='LD', LU='LU', RD='RDO', RU='RUO'), crossover_kmh=30.0)
    south = dict(cut_old=float(kc[first]), length_m=round(k_len, 3),
                 alignment=[[round(float(p[0]), 3), round(float(h), 3), round(float(p[1]), 3)] for p, h in zip(new_xz, new_h)],
                 chainage=[round(float(c), 3) for c in new_c],
                 junction=dict(station='KYJ', end='L', lane='D', kind='plan', stem=0.0, coast_s=round(end_s, 3), coast_lateral=round(end_lat, 3), heading=1,
                               nodes=dict(D='KD', U='KU'), down_lateral=-5.3, up_lateral=0.0),
                 section_end=round(k_len-500.0, 3),
                 note='The Kottayam line follows its mapped Up track (way 608429017) to %d m north of the station node, where its two tracks are %.1f m apart; from there the station plan carries them in on the coast axis.' % (round(-K_END_REL), abs(kd_lat-end_lat)))
    figures = dict(
        k_length_old=kott['length_m'], k_length_new=round(k_len, 3), k_end=dict(rel=round(end_s-s0, 1), lateral=round(end_lat, 2)), kd=dict(rel=round(kd_s-s0, 1), lateral=round(kd_lat, 2)),
        nodes={n: [round(v[0], 1), round(v[1], 2)] for n, v in sorted(nodes.items(), key=lambda kv: kv[1][0])}, clearance=clearance,
        platforms=dict(west=west, island=island, east=east), roads={r['road']: r['offset'] for r in roads})
    if report:
        print(json.dumps(figures, indent=1)); return
    override = dict(
        code='KYJ', applies_with=['kayamkulam_junction'], source=PBF.name,
        generator='tools/maps/kayamkulam_junction.py', register_platforms=5, roads=roads,
        switch_fields=dict(kayamkulam_junction=dict(yard_half_fixed=round(max(abs(nodes['NL'][0]), abs(nodes['N3E'][0])), 1), plan=plan)), kottayam_south=south,
        depots=dict(LD=dict(kayamkulam_junction=dict(depot_setback=round(nodes['LD'][0]+1805.0, 1))), RD=dict(kayamkulam_junction=dict(depot_setback=round(1075.0-nodes['RDO'][0], 1))),
                    RU=dict(kayamkulam_junction=dict(depot_setback=round(1265.0-nodes['RUO'][0], 1)))),
        mapped=figures,
        notes=['Road ids stay the game\'s (1 the Kottayam Up road, 2 the coast Down road, 3 the Kottayam Down road, 4 its loop, 5 the coast Up road); `platform_numbers` are the real faces by the map\'s ref tags, which are not settled.',
               'Not built: the goods loop east of platform 5 (way 520212087), the stubs 827854367, 827738562 and the 76 m of road 3 beyond its turnout (to a buffer stop).',
               'The stabling fans are the game\'s (reconstructed): their junctions stand where they did, the north-west one 555 m further out, beyond the mapped crossovers.'],
        attribution='Map data © OpenStreetMap contributors, ODbL 1.0.')
    path = COAST/'station_overrides/KYJ.json'
    path.write_bytes((json.dumps(override, ensure_ascii=False, separators=(',', ':'))+'\n').encode('utf-8'))
    print(path, path.stat().st_size, 'bytes'); print(json.dumps(figures, indent=1))


if __name__ == '__main__':
    if '--extract' in sys.argv: extract()
    else: build('--report' in sys.argv)
