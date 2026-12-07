"""Ernakulam C cabin – D cabin chord and the Kottayam line's real north end
(docs/ernakulam-chord.md), built only with `Kerala.ernakulam_chord` on.

What the map says (1 October 2026 OSM extract): the Kottayam leg leaves
Ernakulam Junction's east platform track 797 m north of the station node
(coast -53) as a single line (way 640487672, R about 195 m, 1.1 km) and meets
the double Kottayam line 0.6 km west of D cabin (ERSD). The chord is double:
its southbound track leaves the coast line's east (Down) track at -906 (way
640487634), its northbound track joins that track at -706 (ways 640487631 and
640487666), and a crossover (640487629) takes northbound trains from the east
track at -842 to the west (Up) track at -910. The chord's tracks become the
double Kottayam line at the same place as the leg (D).

What the game builds with the switch on (kerala_coast.gd):
- the Kottayam line's north end re-laid along the mapped track
  (`kottayam_north`: the leg from a fan junction at the real turnout, single,
  to D cabin; the double line from D cabin on, joining the old alignment where
  it is the mapped track); everything beyond moves by the difference;
- D cabin (ERSD) as a block station of the Kottayam line at its mapped node,
  its west end taking the single leg and both chord tracks (`anchor: "road"`);
- the chord as two one-way lines on their own mapped alignments: this file
  (slot 6, southbound, C -> D) and lines/ernakulam_chord_up.json (slot 10,
  northbound), each leaving the coast line's Down track at a plain-line
  junction (`plain: true`) at its mapped turnout, with the mapped crossover;
- Ernakulam's east stabling fan (reconstructed, across the real chord) is not
  built (`depot_rules`).

Outputs:
  data/routes/kerala_coast/lines/ernakulam_chord.json      (with kottayam_north)
  data/routes/kerala_coast/lines/ernakulam_chord_up.json
Steps: plan.
"""
from __future__ import annotations
import argparse, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import branch_common as bc
from branch_common import ROOT, COAST, SPACING, kr
import numpy as np
from scipy.ndimage import gaussian_filter1d
from shapely.geometry import LineString, Point

LINE = COAST/'lines/ernakulam_chord.json'
LINE_UP = COAST/'lines/ernakulam_chord_up.json'
WORK = ROOT/'.local/ernakulam_chord'
SLOT, SLOT_UP = 6, 10
YARD_HALF = 520.0
LEAD_C = 80.0     # the chord turnouts' leads: each chord line starts this far along its mapped track
LEAD_K = 100.0    # the Kottayam leg's lead from Ernakulam Jn
D_FAN_BEYOND = 35.0  # D cabin's roads begin this far beyond crossover 640487670's Down end
CUT_OLD = 2400.0  # old Kottayam chainage from which the old alignment is the mapped track (within 1 m)
K_NORTH_M = 2087.338  # chainage length of the Kottayam line's re-laid north end (to the old alignment's CUT_OLD)
K_NORTH_TAPER = 300.0  # the stretch that differs from the 5 December alignment (the leg's start, then moved 4.3 m sideways)
LEAD_KMH = 50.0   # the leads on R 190-200 m curves
CHORD_KMH = 55.0  # R 196-199 m: 4.18 sqrt(R)


def way(data, wid):
    return next(w for w in data['ways'] if w['id'] == wid)


def chain_of(*parts):
    """Points of ways in order: each (way, reversed)."""
    out = []
    for w, rev in parts:
        p = w['points'][::-1] if rev else w['points']
        out += p if not out else p[1:]
    return out


def cut_at(points, s_from, s_to=None):
    """A polyline from arc length s_from (to s_to) of `points`, resampled at 5 m."""
    line = LineString(points)
    s_to = line.length if s_to is None else s_to
    n = max(2, int(round((s_to-s_from)/5.0))+1)
    return np.array([line.interpolate(s).coords[0] for s in np.linspace(s_from, s_to, n)])


def onto_game_lane(pts, axis, game_lat, taper=300.0):
    """The mapped track moved sideways (along the host axis' normal) at its start
    so that it leaves the game's lane where the mapped one leaves the mapped
    track; the move tapers out over `taper` metres. Returns (points, metres)."""
    xz = bc.resample(pts, 5.0)
    s0, lat0 = axis.frame(xz[0])
    delta = game_lat - lat0
    n = axis.tangent(s0); normal = np.array([-n[1], n[0]])
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    w = 1 - np.clip(cum/taper, 0, 1); w = w*w*(3-2*w)
    return xz + normal[None, :]*delta*w[:, None], delta


def smooth_between(xz, sigma=6.0, keep_start=0.0, keep_end=0.0):
    """Gentle Gaussian plan smoothing, none within keep_start/keep_end of the ends."""
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    target = gaussian_filter1d(xz, sigma, axis=0, mode='nearest')
    taper = np.clip(np.minimum((cum-keep_start)/100.0, (cum[-1]-keep_end-cum)/100.0), 0, 1); taper = taper*taper*(3-2*taper)
    return xz + (target-xz)*taper[:, None]


def profile(xz, ends):
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    rail, ground, covered = bc.rail_profile(xz, chain, ends)
    if covered < .5:
        rail = ends[0][1] + (ends[-1][1]-ends[0][1])*chain/chain[-1]
    return chain, rail


RELAY_FROM, RELAY_TO, RELAY_BLEND = -4100.0, -150.0, 300.0
WEST_MAIN = (743768356, 747371313, 381192053)   # the Up (west) main north of Ernakulam Jn, in order northwards


def coast_relay(data, old):
    """The coast axis between RELAY_FROM and RELAY_TO (chainage) laid on the mapped
    west (Up) main (docs/ernakulam-chord.md): the game's lateral 0 is the Up line
    and the Down line stands 5.3 m east of it, as the mapped east main does (4.8-5.5
    m). Blends of RELAY_BLEND m at both ends onto the old axis; the new points'
    chainage is their arc length scaled so that both ends keep theirs (stations
    beyond stay where they are, in chainage and in space)."""
    pts = []
    for wid in WEST_MAIN:
        p = way(data, wid)['points']
        if pts and math.dist(pts[-1], p[-1]) < math.dist(pts[-1], p[0]): p = p[::-1]
        pts += p if not pts else p[1:]
    west = LineString(pts)
    s_grid = np.arange(RELAY_FROM, RELAY_TO+.001, 5.0)
    out = []; lats = []; prev = 0.0
    for s in s_grid:
        o = old.xy(s); t = old.tangent(s); n = np.array([-t[1], t[0]])
        cut = LineString([o-n*250, o+n*250]).intersection(west)
        cands = [np.dot(np.array(g.coords[0])-o, n) for g in ([cut] if cut.geom_type == 'Point' else list(getattr(cut, 'geoms', []))) if g.geom_type == 'Point']
        lat = min(cands, key=lambda v: abs(v-prev)) if cands else prev
        prev = lat
        w = min(1.0, (s-RELAY_FROM)/RELAY_BLEND, (RELAY_TO-s)/RELAY_BLEND); w = max(0.0, w); w = w*w*(3-2*w)
        out.append(o+n*lat*w); lats.append(lat)
    xz = np.array(out)
    xz = smooth_between(xz, 3.0, keep_start=40.0, keep_end=40.0)
    xz[0] = old.xy(RELAY_FROM); xz[-1] = old.xy(RELAY_TO)
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    chain = RELAY_FROM + cum/cum[-1]*(RELAY_TO-RELAY_FROM)
    heights = [old.height(s) for s in s_grid]
    off = [float(west.distance(Point(p))) for p, s in zip(xz, s_grid) if RELAY_FROM+RELAY_BLEND+20 < s < RELAY_TO-RELAY_BLEND-20]
    print(f'coast relay {RELAY_FROM:.0f}..{RELAY_TO:.0f}: arc {cum[-1]:.1f} m for {RELAY_TO-RELAY_FROM:.0f} m of chainage (x{cum[-1]/(RELAY_TO-RELAY_FROM):.4f}); '
          f'old axis up to {max(abs(v) for v in lats):.1f} m off the mapped Up main; new axis within {max(off):.2f} m of it (mean {np.mean(off):.2f})', flush=True)
    return dict(from_s=RELAY_FROM, to_s=RELAY_TO, blend_m=RELAY_BLEND, osm_ways=list(WEST_MAIN),
        stretch=round(float(cum[-1]/(RELAY_TO-RELAY_FROM)), 5), old_off_max_m=round(max(abs(v) for v in lats), 1), new_off_max_m=round(max(off), 2),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(xz, heights)],
        chainage=[round(float(s), 3) for s in chain],
        note='Only with ernakulam_chord on (kerala_coast.gd _coast_north): the coast axis north of Ernakulam Jn on the mapped Up (west) main, '
             'replacing the straight and the reconstructed curve that cleared the west stabling fan. Chainage scaled to the arc so that both ends keep theirs.')


YARD_CLEAR = 4.3     # the yard line keeps at least this far from the game's leg (centres; the mapped ones are 4.5 to 10 m apart)
YARD_LINE = 640487681
YARD_D = dict(spine=49015814, lead=640487690, roads=(640533716, 640533722, 640487692))
YARD_KMH, ROAD_KMH = 25.0, 15.0


def north_yard(data, coast, k_new, kj_s, kj_lat, pk_s, pk_lat, k_xz, yard_node, game_roads):
    """Ernakulam Jn's yard as the game can work it (docs/ernakulam-chord.md, "The
    yard"): the mapped yard line (way 640487681) from a turnout on the Kottayam
    leg's lead along the leg to D, and the south half of the marshalling yard there
    (the spine 49015814, the lead 640487690 and three of its roads), as stabling
    roads entered away from Ernakulam Jn. Positions are the mapped ones except where
    the yard line must keep clear of the game's leg (its first 0.3 km, which the game
    lays up to 6 m east of the mapped leg) and the roads' far ends, cut short where
    they rejoin another road. Returns the `yards` entry."""
    W = {w['id']: w for w in data['ways']}
    def smooth(s): return s*s*(3-2*s)
    # The game's leg: its lead (coast axis, kerala_coast.gd _edge's smoothstep) then the line.
    # (The builder's lead leaves the leg's track along it and arrives along the leg, _block_law.)
    lead_s = np.linspace(kj_s, pk_s, 40)
    f0, f1 = coast.frame(k_xz[0]), coast.frame(k_xz[2])
    m_end = -(f1[1]-f0[1])/(f1[0]-f0[0]); h = kj_s-pk_s
    def lead_lat(s):
        u = (kj_s-s)/h
        return kj_lat + (pk_lat-kj_lat)*smooth(u) + h*m_end*(u**3-u*u)
    klead = [coast.point(s, lead_lat(s)) for s in lead_s]
    leg_xz = bc.resample(np.vstack([np.array(klead), np.asarray(k_xz)[1:]]), 5.0)
    leg_cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(leg_xz, axis=0), axis=1))]
    leg = bc.Axis([[p[0], 0.0, p[1]] for p in leg_xz], leg_cum)
    # The yard line begins at its own node in Ernakulam Jn's throat (ERS_YARD_N).
    y_s, y_lat = float(yard_node[0]), float(yard_node[1])
    yj = coast.point(y_s, y_lat)
    # The mapped yard line from abreast the turnout to D, then into the yard (686, the spine to G0).
    line = W[YARD_LINE]['points'][::-1]
    start = next(i for i, p in enumerate(line) if coast.frame(p)[0] < y_s)
    # The mapped line's own point abreast the node comes first.
    s_a, s_b = coast.frame(line[start-1])[0], coast.frame(line[start])[0]
    abreast = (np.asarray(line[start-1]) + (np.asarray(line[start])-np.asarray(line[start-1]))*(s_a-y_s)/(s_a-s_b)).tolist()
    line = line[:start] + [abreast] + line[start:]
    spine = W[YARD_D['spine']]; lead = W[YARD_D['lead']]
    g0_node = lead['nodes'][-1]; g0_i = spine['nodes'].index(g0_node)
    mapped = line[start:] + W[640487686]['points'][::-1][1:] + spine['points'][g0_i:][::-1][1:]
    mapped = bc.resample(mapped, 5.0)
    side = np.sign(leg.frame(mapped[-1])[1])
    moved = []
    for p in mapped:
        sl, lat = leg.frame(p)
        moved.append(side*lat < YARD_CLEAR - .01 and sl < leg_cum[-1]-1)
        if moved[-1]: p[:] = leg.point(sl, side*YARD_CLEAR)
    # From the node (the throat lays the line straight there) onto the mapped track over 60 m.
    cum_m = np.r_[0, np.cumsum(np.linalg.norm(np.diff(mapped, axis=0), axis=1))]
    # (On the coast axis: the line leaves the node along the axis, as the throat's track arrives.)
    for i in range(len(mapped)):
        if cum_m[i] >= 60.0: break
        s_i, l_i = coast.frame(mapped[i])
        mapped[i] = coast.point(s_i, y_lat + (l_i-y_lat)*smooth(cum_m[i]/60.0))
    yard_line = bc.resample(mapped, 5.0)
    yard_line = smooth_between(yard_line, 2.0, keep_start=10.0, keep_end=30.0)
    yard_line[0] = yj
    from shapely.geometry import MultiLineString
    mapped_union = MultiLineString([W[YARD_LINE]['points'], W[640487686]['points'], spine['points']])
    off_line = [float(mapped_union.distance(Point(p))) for p in yard_line]
    moved_from = 5.0*max((k for k in range(len(off_line)) if off_line[k] > 1.0), default=0)
    rest = off_line[int(moved_from/5)+1:] or [0.0]
    mv = [i for i, x in enumerate(moved) if x]
    print('  moved points: index %d..%d of %d; leg s %.0f..%.0f; off there %s' % (mv[0], mv[-1], len(moved), leg.frame(mapped[mv[0]])[0], leg.frame(mapped[mv[-1]])[0], ' '.join('%.1f' % off_line[min(i, len(off_line)-1)] for i in mv[::6])) if mv else '  none moved', flush=True)
    print(f'yard line: from its node in the throat at coast {y_s:.1f} (lateral {y_lat:+.1f}); {len(yard_line)*5:.0f} m to the yard; '
          f'off the mapped yard line by up to {max(off_line):.2f} m ({sum(moved)} points kept {YARD_CLEAR:.1f} m from the leg)', flush=True)
    # The yard at D: the spine from G0 east, the lead 640487690 with three roads off it.
    def part(w, a, b):
        i, j = w['nodes'].index(a), w['nodes'].index(b)
        p = w['points'][min(i, j):max(i, j)+1]
        return p if i < j else p[::-1]
    gates = {}
    pieces = []      # (id, from node, to node, xz) from the near node outwards
    roads = []
    ln = lead['nodes']
    toes = [(W[r]['nodes'][0], r) for r in YARD_D['roads']]
    toes.sort(key=lambda t: -ln.index(t[0]))      # in order outwards (the lead's nodes run east to west)
    previous = g0_node
    for k, (toe, r) in enumerate(toes):
        pieces.append(('LEAD%d' % (k+1), previous, toe, part(lead, previous, toe)))
        roads.append((r, toe, W[r]['points'] if W[r]['nodes'][0] == toe else W[r]['points'][::-1]))
        previous = toe
    roads.insert(0, (YARD_D['spine'], g0_node, spine['points'][:g0_i+1][::-1]))
    # Cut each road short where it comes within 4.3 m of another track (it rejoins it there).
    others = [LineString(yard_line)] + [LineString(p[3]) for p in pieces]
    for a, b, lat in game_roads:
        others.append(LineString([k_new.point(s, lat) for s in np.linspace(a, b, 60)]))
    kept = []
    for r, toe, pts in roads:
        xz = bc.resample(pts, 5.0)
        mine = [LineString(x[2]) for x in roads if x[0] != r]
        cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
        end = len(xz)
        for i in range(len(xz)):
            if cum[i] < 150.0: continue
            q = Point(xz[i])
            if any(o.distance(q) < 4.3 for o in others + mine):
                end = max(2, i-3); break
        if cum[end-1] < 420.0:
            print(f'  road {r}: {cum[end-1]:.0f} m, too short, left out', flush=True); continue
        kept.append((r, toe, xz[:end]))
        print(f'  road {r}: {cum[end-1]:.0f} m of {cum[-1]:.0f} m', flush=True)
    # Heights and frames on the Kottayam axis (the yard lies along the leg and the line).
    def node3(p):
        s, lat = k_new.frame(p)
        return [round(float(p[0]), 3), round(k_new.height(s), 3), round(float(p[1]), 3), round(float(s), 3), round(float(lat), 3)]
    def pts3(xz):
        return [[round(float(p[0]), 3), round(k_new.height(k_new.frame(p)[0]), 3), round(float(p[1]), 3)] for p in xz]
    nodes = {'G0': node3(yard_line[-1])}
    names = {g0_node: 'G0'}
    for k, (pid, a, b, xz) in enumerate(pieces):
        names[b] = 'G%d' % (k+1); nodes[names[b]] = node3(xz[-1])
    edges = [dict(id='LEAD0', a='G0', b='J', points=pts3(yard_line[::-1]), kmh=YARD_KMH)]
    for pid, a, b, xz in pieces:
        xz = bc.resample(xz, 5.0)
        edges.append(dict(id=pid, a=names[b], b=names[a], points=pts3(xz[::-1]), kmh=YARD_KMH))
    for n, (r, toe, xz) in enumerate(kept):
        nodes['E%d' % (n+1)] = node3(xz[-1])
        edges.append(dict(id='ROAD_%d' % (n+1), a='E%d' % (n+1), b=names[toe], points=pts3(xz[::-1]), kmh=ROAD_KMH, road=True, osm_way=r))
    return dict(station='ERS', group='LY', name='Ernakulam Jn yard', turn=True,
        join='ERS_YARD_N',
        nodes=nodes, edges=edges,
        source='OSM 2026-10-01: yard line 640487681 (Ernakulam Jn to the marshalling yard at D), 640487686, the south yard\'s spine 49015814 and lead 640487690, roads %s' % ', '.join(str(r) for r, _, _ in kept[1:]),
        note='Entered away from Ernakulam Jn (direction -1 on each road: edges run from the far end to the near node). The yard line is the mapped one from its own node in Ernakulam Jn\'s throat (ERS_YARD_N, 19 m beyond crossover 514137861), within %.2f m of the mapped track.' % max(off_line))


# Ernakulam Jn's north throat as mapped (docs/ernakulam-junction.md): four tracks come in
# (the west main, the east main, the Kottayam leg's track and the yard line), with five
# crossovers in 400 m and the link from the east main's continuation to PF1's road.
THROAT_OUT = -240.0   # where the two mains of the line beyond arrive (16 m beyond the outermost crossover)
THROAT_YARD_N = -110.0  # the yard line's node the yard at D hangs from (19 m beyond its crossover)
THROAT_LU2 = 336.0    # PF5/PF6's fork on the yard line, from the nominal north fan (the game's own, where yards.py's ladder spans 138 + 72 + 126 m put it; PF6 really hangs off the pit spine)
THROAT_XOVERS = [  # id, way, [track at its north end, track at its south end]
    ('ERS_XOVER_L5', 514137862, 'W', 'E'),
    ('ERS_XOVER_L4', 640487655, 'E', 'A'),
    ('ERS_XOVER_L3', 640487657, 'W', 'E'),
    ('ERS_XOVER_L2', 514137861, 'Y', 'A'),
    ('ERS_XOVER_L1', 640487660, 'A', 'E'),
    ('ERS_XOVER_L0', 514137867, 'E', 'W')]
# (The yard line at 30: by running time the way from D to PF5 is then its own track, not the leg's track and the ladder.)
THROAT_KMH = dict(main=130.0, approach=50.0, xover=30.0, ladder=25.0, yard=30.0)
THROAT_MIN_RADIUS = dict(xover=150.0, ladder=150.0, yard=110.0)


def hermite_radius(s0, y0, m0, s1, y1, m1, n=80):
    """Sharpest radius of the cubic the builder lays between two nodes (kerala_coast.gd
    _block_law: lateral y(s) with end slopes m0, m1)."""
    h = s1-s0; best = 1e9
    for i in range(n+1):
        u = i/n
        d1 = (6*u*u-6*u)*(y0-y1)/h + (3*u*u-4*u+1)*m0 + (3*u*u-2*u)*m1
        d2 = ((12*u-6)*(y0-y1)/h + (6*u-4)*m0 + (6*u-2)*m1)/h
        if abs(d2) > 1e-12: best = min(best, (1+d1*d1)**1.5/abs(d2))
    return best


def hermite_at(s0, y0, m0, s1, y1, m1, s):
    h = s1-s0; u = (s-s0)/h
    return (2*u**3-3*u*u+1)*y0 + (u**3-2*u*u+u)*h*m0 + (-2*u**3+3*u*u)*y1 + (u**3-u*u)*h*m1


def ers_throat(data, coast, fan_s):
    """Ernakulam Jn's north throat (`throat` in station_overrides/ERS.json, built by
    kerala_coast.gd _mapped_throat). Chainages are the mapped ones; laterals the mapped
    ones made straight and parallel (west main 0, the east main and the leg's track at
    their median spacing), the ladder and the yard line eased to turnout curves."""
    from scipy.interpolate import CubicSpline
    W = {w['id']: w for w in data['ways']}
    fr = coast.frame
    def lateral_of(wid, lo, hi):
        f = [fr(p) for p in bc.resample(W[wid]['points'], 5.0)]
        f = sorted((s, l) for s, l in f if lo-30 <= s <= hi+30)
        ss = np.array([x[0] for x in f]); ll = np.array([x[1] for x in f])
        return lambda s: float(np.interp(s, ss, ll))
    west = lateral_of(743768356, THROAT_OUT, 180.0)
    east_n = lateral_of(747371312, THROAT_OUT, -139.0); east_s = lateral_of(1453149442, -139.0, 90.0)
    east = lambda s: east_n(s) if s < -139.33 else east_s(s)
    grid = np.arange(-224.0, 89.0, 10.0)
    # (about 4.0 m north of the leg's turnout, 5.0 m south of it: one spacing, their mean)
    spacing = round(float(np.mean([west(s)-east(s) for s in grid]))+1e-9, 1)
    lat = dict(W=0.0, E=-spacing)
    appr = lateral_of(1453149440, -53.0, 90.0)
    lat['A'] = round(float(np.median([appr(s) for s in np.arange(-50.0, 90.0, 10.0)])), 1)
    yard = lateral_of(640487681, -130.0, 345.0)
    lat['Y'] = round(float(np.median([yard(s) for s in np.arange(THROAT_YARD_N, 70.0, 10.0)])), 1)
    print(f'ERS throat: mains {spacing:.1f} m apart (mapped {min(west(s)-east(s) for s in grid):.1f}..{max(west(s)-east(s) for s in grid):.1f}); '
          f'leg track {lat["A"]:+.1f}, yard line {lat["Y"]:+.1f}', flush=True)
    nodes = {}; edges = []; switches = {}; measured = {}
    def node(name, s, y, m=0.0):
        nodes[name] = [round(float(s), 3), round(float(y), 3), round(float(m), 5)]
    def edge(eid, a, b, kind, **extra):
        e = dict(id=eid, a=a, b=b, kmh=THROAT_KMH[kind]); e.update(extra); edges.append(e)
        na, nb = nodes[a], nodes[b]
        r = hermite_radius(na[0], na[1], na[2], nb[0], nb[1], nb[2])
        if kind in THROAT_MIN_RADIUS:
            assert r >= THROAT_MIN_RADIUS[kind], f'{eid}: radius {r:.0f} m'
        return r
    # Where each crossover stands on its two tracks (north end first).
    at = {}
    for xid, wid, north, south in THROAT_XOVERS:
        a, b = sorted([fr(W[wid]['points'][0]), fr(W[wid]['points'][-1])])
        at[xid] = (a, b)
    on = {k: [] for k in 'WEAY'}      # track -> [(s, node name, crossover)]
    names = dict(ERS_XOVER_L5=('ERS_XW5', 'ERS_XE5'), ERS_XOVER_L4=('ERS_XE4', 'ERS_KJ'), ERS_XOVER_L3=('ERS_XW3', 'ERS_XE3'),
                 ERS_XOVER_L2=('ERS_XY2', 'ERS_XA2'), ERS_XOVER_L1=('ERS_XA1', 'ERS_XE1'), ERS_XOVER_L0=('ERS_LD', 'ERS_XW0'))
    for xid, wid, north, south in THROAT_XOVERS:
        (sa, la), (sb, lb) = at[xid]
        node(names[xid][0], sa, lat[north]); node(names[xid][1], sb, lat[south])
        on[north].append((sa, names[xid][0], xid)); on[south].append((sb, names[xid][1], xid))
        measured[xid] = dict(osm_way=wid, north=dict(track=north, s=round(sa, 1), mapped_lateral=round(la, 2)), south=dict(track=south, s=round(sb, 1), mapped_lateral=round(lb, 2)),
                             mapped_length=round(LineString(W[wid]['points']).length, 1))
    for k in on: on[k].sort()
    # The mains: the line beyond arrives at their outer nodes; the west main runs into
    # PF1's road (ERS_XW0), the east main into the through line (ERS_LD).
    node('ERS_XWN', THROAT_OUT, lat['W']); node('ERS_XEN', THROAT_OUT, lat['E'])
    def track(prefix, first, kind, key, last=None):
        chain = ([first] if first else []) + [n for _, n, _ in on[key]] + ([last] if last else [])
        ids = []
        for k in range(len(chain)-1):
            eid = '%s%d' % (prefix, len(chain)-2-k)
            edge(eid, chain[k], chain[k+1], kind); ids.append(eid)
        return chain, ids
    w_chain, w_ids = track('ERS_XLD', 'ERS_XWN', 'main', 'W')
    e_chain, e_ids = track('ERS_XLU', 'ERS_XEN', 'main', 'E')
    # The leg's track (1453149440): from the leg's turnout to where PF2's road and the ladder part.
    lu_s = max(fr(W[1453149440]['points'][0])[0], fr(W[1453149440]['points'][-1])[0])
    node('ERS_LU', lu_s, lat['A'])
    a_chain, a_ids = track('ERS_XLA', None, 'approach', 'A', 'ERS_LU')
    # The ladder: an arc from the leg's track to the mapped diagonal through the PF3/PF4
    # turnout (1008213472) and the PF4/link turnout (5023748868), then the link (514137866)
    # to the yard line. The diagonal's slope is the one that reaches the mapped second
    # turnout from an arc of one radius.
    s153, l153 = fr(W[1453154556]['points'][0]) if fr(W[1453154556]['points'][0])[0] > 120 else fr(W[1453154556]['points'][-1])
    link = sorted([fr(W[514137866]['points'][0]), fr(W[514137866]['points'][-1])])
    (s216, l216), (s277, l277) = link
    m = (l216-lat['A'])/((s153-lu_s)/2.0+(s216-s153))
    y153 = lat['A']+m*(s153-lu_s)/2.0
    node('ERS_LU0', s153, y153, m); node('ERS_LU1', s216, l216, m)
    # The yard line: straight to where it turns towards PF5 (K1), then a curve through the
    # mapped track at K2, K3 and the link's turnout, to PF5/PF6's fork.
    k1 = 105.0
    lu2_s = fan_s+THROAT_LU2
    ks = [k1, 150.0, 209.0, s277, lu2_s]
    ky = [yard(k1), yard(150.0), yard(209.0), l277, yard(lu2_s)]
    end_slope = -0.15
    spline = CubicSpline(ks, ky, bc_type=((1, 0.0), (1, end_slope)))
    ms = [float(spline(s, 1)) for s in ks]
    node('ERS_YARD_N', THROAT_YARD_N, lat['Y'])
    node('ERS_XY2', nodes['ERS_XY2'][0], lat['Y'])
    node('ERS_YARD_K1', ks[0], ky[0], 0.0); node('ERS_YARD_K2', ks[1], ky[1], ms[1]); node('ERS_YARD_K3', ks[2], ky[2], ms[2])
    node('ERS_LUY', ks[3], ky[3], ms[3]); node('ERS_LU2', ks[4], ky[4], end_slope)
    y_chain = ['ERS_YARD_N', 'ERS_XY2', 'ERS_YARD_K1', 'ERS_YARD_K2', 'ERS_YARD_K3', 'ERS_LUY']
    radii = {}
    for k in range(len(y_chain)-1):
        radii['ERS_YARD_Y%d' % k] = edge('ERS_YARD_Y%d' % k, y_chain[k], y_chain[k+1], 'yard', **{'class': 'yard'})
    for k, (a, b) in enumerate([('ERS_LU', 'ERS_LU0'), ('ERS_LU0', 'ERS_LU1'), ('ERS_LU1', 'ERS_LUY'), ('ERS_LUY', 'ERS_LU2')]):
        radii['ERS_LADDER_LU%d' % k] = edge('ERS_LADDER_LU%d' % k, a, b, 'ladder')
    for xid, wid, north, south in THROAT_XOVERS:
        radii[xid] = edge(xid, names[xid][0], names[xid][1], 'xover', osm_way=wid)
        na, nb = nodes[names[xid][0]], nodes[names[xid][1]]
        measured[xid]['length'] = round(float(sum(math.dist(coast.point(na[0]+(nb[0]-na[0])*i/40, hermite_at(na[0], na[1], na[2], nb[0], nb[1], nb[2], na[0]+(nb[0]-na[0])*i/40)),
            coast.point(na[0]+(nb[0]-na[0])*(i+1)/40, hermite_at(na[0], na[1], na[2], nb[0], nb[1], nb[2], na[0]+(nb[0]-na[0])*(i+1)/40))) for i in range(40))), 1)
    # Switches: [trunk, normal, reverse].
    def piece(ids, chain, a, b):
        return ids[chain.index(a)] if chain.index(b) == chain.index(a)+1 else None
    def straight(chain, ids, n):
        """(piece towards lower chainage, piece towards higher chainage) at node n of a track."""
        i = chain.index(n)
        return (ids[i-1] if i > 0 else None, ids[i] if i < len(ids) else None)
    tracks = dict(W=(w_chain, w_ids), E=(e_chain, e_ids), A=(a_chain, a_ids),
                  Y=(y_chain, ['ERS_YARD_Y%d' % k for k in range(len(y_chain)-1)]))
    beyond = dict(ERS_XW0='ERS_P1', ERS_LD='ERS_P3', ERS_KJ='ERS_KLEAD')   # what a track's end node runs on into
    for xid, wid, north, south in THROAT_XOVERS:
        for key, n, toward_far in ((north, names[xid][0], 1), (south, names[xid][1], -1)):
            chain, ids = tracks[key]
            lo, hi = straight(chain, ids, n)
            lo = lo or beyond[n]; hi = hi or beyond[n]
            # the far end lies towards higher chainage from the north node: normal is the piece that way
            switches[n] = [lo, hi, xid] if toward_far > 0 else [hi, lo, xid]
    switches['ERS_LU'] = [a_ids[-1], 'ERS_P2', 'ERS_LADDER_LU0']
    switches['ERS_LU0'] = ['ERS_LADDER_LU0', 'ERS_LADDER_LU1', 'ERS_P4']
    switches['ERS_LU1'] = ['ERS_LADDER_LU1', 'ERS_LADDER_LU2', 'ERS_P5']
    switches['ERS_LUY'] = ['ERS_LADDER_LU3', 'ERS_YARD_Y4', 'ERS_LADDER_LU2']
    switches['ERS_LU2'] = ['ERS_LADDER_LU3', 'ERS_P6', 'ERS_P7']
    # How far the laid tracks are from the mapped ones.
    def off(wid, a, b, lo, hi):
        na, nb = nodes[a], nodes[b]
        f = lateral_of(wid, lo, hi)
        return max(abs(hermite_at(na[0], na[1], na[2], nb[0], nb[1], nb[2], s)-f(s)) for s in np.arange(max(lo, na[0]), min(hi, nb[0])+.01, 5.0))
    dev = dict(
        west_main=round(max(abs(west(s)) for s in np.arange(THROAT_OUT, 177.0, 5.0)), 2),
        east_main=round(max(abs(east(s)-lat['E']) for s in np.arange(THROAT_OUT, 89.0, 5.0)), 2),
        leg_track=round(max(abs(appr(s)-lat['A']) for s in np.arange(-53.0, 89.0, 5.0)), 2),
        yard_line=round(max([abs(yard(s)-lat['Y']) for s in np.arange(THROAT_YARD_N, -90.0, 5.0)] + [off(640487681, y_chain[k], y_chain[k+1], -110.0, s277) for k in range(1, len(y_chain)-1)]), 2),
        ladder=round(max(off(1453154556, 'ERS_LU', 'ERS_LU0', lu_s, s153), off(49015817, 'ERS_LU0', 'ERS_LU1', s153, s216), off(514137866, 'ERS_LU1', 'ERS_LUY', s216, s277)), 2),
        pf3_turnout=round(abs(y153-l153), 2))
    print('ERS throat: crossovers ' + ', '.join('%s %.1f>%.1f (%.1f m, mapped %.1f)' % (x[-2:], measured[x]['north']['s'], measured[x]['south']['s'], measured[x]['length'], measured[x]['mapped_length']) for x in sorted(measured)), flush=True)
    print('ERS throat: ladder slope %.3f; nodes %s' % (m, ', '.join('%s %.1f/%.1f' % (n[4:], nodes[n][0], nodes[n][1]) for n in ('ERS_LU', 'ERS_LU0', 'ERS_LU1', 'ERS_LUY', 'ERS_LU2'))), flush=True)
    print('ERS throat: sharpest radii ' + ', '.join('%s %.0f' % (k[4:], v) for k, v in sorted(radii.items(), key=lambda kv: kv[1])[:8]), flush=True)
    print('ERS throat: off the mapped tracks by up to ' + ', '.join('%s %.2f' % kv for kv in dev.items()), flush=True)
    return dict(end='L', nodes=nodes, edges=edges, switches=switches,
        roads={'1': 'ERS_XW0', '2': 'ERS_LU', '3': 'ERS_LD', '4': 'ERS_LU0', '5': 'ERS_LU1', '6': 'ERS_LU2', '7': 'ERS_LU2'},
        outer=dict(D='ERS_XWN', U='ERS_XEN'), fan_leads=['ERS_KLEAD'],
        laterals=lat, main_spacing=spacing, measured=measured, off_mapped_m=dev,
        note='The north end as mapped: west main (743768356) into PF1\'s road, east main (747371312, 1453149442) into the through line, the Kottayam leg\'s track (1453149440) '
             'to PF2 and the ladder (1453154556, 49015817, 514137866), the yard line (640487681) to PF5; crossovers 514137862, 640487655, 640487657, 514137861, 640487660 '
             'and the link 514137867. Lane names at this end are the station\'s (D the west side). PF6\'s fork at +288 is the game\'s own.'), lat


ERS_OVERRIDE = COAST/'station_overrides/ERS.json'
# Ernakulam Jn's roads as mapped (transects every 100 m from coast +300 to +900, the
# platforms' middle): [road, OSM way, lane, platform side, platform number or None, what].
ERS_ROADS = [(1, 1311408253, 'D', 1, 1, 'PF1 west of it, the main building side'),
             (2, 1453149441, 'U', -1, 2, 'PF2/3 island east of it'),
             (3, 1311408254, 'D', 1, None, 'the through line between PF1 and PF2, no platform (a siding 514137864 lies 3-4.6 m west of it, not built)'),
             (4, 285881585, 'U', 1, 3, 'PF2/3 island west of it'),
             (5, 49015817, 'U', -1, 4, 'PF4/5 island east of it'),
             (6, 640487681, 'U', 1, 5, 'PF4/5 island west of it; the yard line to D continues north from it'),
             (7, 640552573, 'U', -1, 6, 'PF6 east of it (the east entrance)')]
ERS_HALF = 792.0   # both fans where they stand today (the leg's turnout 5 m beyond the north one)


def ers_override(data, coast, ers_s):
    """station_overrides/ERS.json: Ernakulam Jn's six platform roads and its through
    line at their mapped laterals (with the chord on), and its north end as mapped
    (`throat`, ers_throat). The south fan keeps its place (792 m); the roads'
    nominal north ends too, so that each road's middle stays at the station."""
    from statistics import median
    roads = []
    for road, wid, lane, side, pf, what in ERS_ROADS:
        line = LineString(way(data, wid)['points']); lats = []
        for s in range(300, 901, 100):
            o = coast.xy(s); t = coast.tangent(s); n = np.array([-t[1], t[0]])
            g = LineString([o-n*120, o+n*120]).intersection(line)
            pts = [g] if g.geom_type == 'Point' else [p for p in getattr(g, 'geoms', []) if p.geom_type == 'Point']
            lats += [float(np.dot(np.array(p.coords[0])-o, n)) for p in pts]
        lat = round(median(lats), 1) if road != 1 else 0.0
        r = dict(offset=lat, road=road, lane=lane, service='main' if road <= 3 else 'loop', platform_side=side,
                 platform_width=3.43 if pf else 0.0, mapped_offset=round(median(lats), 2), osm_way=wid,
                 evidence='OSM 2026-10-01 transects at coast +300..+900 (way %d, median of %d): %s' % (wid, len(lats), what))
        if pf: r['platform_numbers'] = [pf]
        roads.append(r)
    roads.sort(key=lambda r: (r['road'] > 2, r['road']))
    print('ERS roads: ' + ', '.join('%d %+.1f%s' % (r['road'], r['offset'], ' PF%d' % r['platform_numbers'][0] if 'platform_numbers' in r else '') for r in roads), flush=True)
    throat, throat_lat = ers_throat(data, coast, ers_s-ERS_HALF)
    return dict(code='ERS', applies_with=['ernakulam_chord'], source='southern-zone-261001.osm.pbf', register_platforms=6, roads=roads,
        switch_fields=dict(ernakulam_chord=dict(yard_half_L=ERS_HALF, yard_half_R=ERS_HALF, yard_half_fixed=ERS_HALF, throat=throat,
            why='The south fan where it stands today (792 m). The north end is the mapped throat (`throat`): the roads begin at its turnouts, 90 to 288 m inside the nominal north fan, and end as much short of the south one at a plain joint, so that their middles (the platforms) stay at the station.')),
        today=dict(roads=[[1, 0.0, 'D'], [2, -16.0, 'U'], [3, -8.0, 'D'], [4, -24.0, 'U'], [5, -36.532, 'U'], [6, -44.532, 'U']],
            note='Today: six platform roads 8 m apart (the register\'s six platforms), not at the mapped places.'),
        notes=['Road numbers stay game IDs (roads 1 and 2 are the mains); `platform_numbers` gives the real platform of each face.',
               'The coaching yard between PF5 and PF6 (pit lines 640552570, 285881579) and its headshunt are in yards/ERS.json (tools/maps/yards.py); the yard at D in lines/ernakulam_chord.json `yards`.'])


def plan():
    data = bc.load(bc.RAILS)
    old_coast, route, north = bc.coast_axis()
    relay = coast_relay(data, old_coast.local(-6000, 3000))
    coast, route, north = bc.coast_axis(relay)
    coast = coast.local(-6000, 3000)
    kot, kdata = bc.kottayam_axis()
    st = {}
    for s in data['stations']:
        if s['tags'].get('station') == 'subway': continue
        st.setdefault(s['tags'].get('ref'), []).append(s)
    ers = next(s for s in st['ERS'] if 'Junction' in s['tags'].get('name', ''))
    ersd = st['ERSD'][0]
    ers_s = next(s['s'] for s in route['stations'] if s['code'] == 'ERS')
    # --- the mapped tracks -------------------------------------------------------
    leg = way(data, 640487672); down = way(data, 640487634); up1 = way(data, 640487631); up2 = way(data, 640487666)
    xover = way(data, 640487629); upline = way(data, 285881581)
    leg_pts = leg['points'][::-1]                      # from Ernakulam Jn (-53) to D
    down_pts = down['points'][::-1]                    # from C (-906) to D
    up_pts = chain_of((up1, True), (up2, True))        # from C (-706) to D
    upline_pts = upline['points'][::-1]                # the double line's south (Up) track from D eastwards
    for name, pts in (('leg', leg_pts), ('chord down', down_pts), ('chord up', up_pts)):
        r = float(np.min(bc.radii(bc.resample(pts, 5.0).tolist(), 6)))
        print(f'{name}: {LineString(pts).length:.0f} m, tightest about {r:.0f} m; from coast {coast.frame(pts[0])[0]:.1f} (lateral {coast.frame(pts[0])[1]:+.1f})', flush=True)
    c1_s, c1_lat = coast.frame(down_pts[0]); c2_s, c2_lat = coast.frame(up_pts[0])
    xa, xb = coast.frame(xover['points'][0]), coast.frame(xover['points'][-1])
    x_east, x_west = (xa, xb) if xa[1] < xb[1] else (xb, xa)
    leg_s, leg_lat = coast.frame(leg_pts[0])
    print(f'C: Down-track turnouts {c1_s:.1f} (southbound chord) and {c2_s:.1f} (northbound chord); crossover east end {x_east[0]:.1f}, west end {x_west[0]:.1f}', flush=True)
    # --- Ernakulam Jn's north fan (kerala_coast.gd: 520 m + the U lane's ladder) --
    ops = bc.load(COAST/'operations.json')
    ers_op = next(o for o in ops['stations'] if o['code'] == 'ERS')
    # With the chord Ernakulam Jn's roads stand where mapped (station_overrides/ERS.json).
    ers_ov = ers_override(data, coast, ers_s)
    ers_op = dict(ers_op, roads=ers_ov['roads'])
    throat = ers_ov['switch_fields']['ernakulam_chord']['throat']
    a_lat = float(throat['laterals']['A'])
    u_roads = [r['offset'] for r in ers_op['roads'] if r['lane'] == 'U']
    d_roads = [r['offset'] for r in ers_op['roads'] if r['lane'] == 'D']
    ladder = max(sum(bc.ladder_span(a, b) for a, b in zip(r[:-2], r[1:-1])) if len(r) > 2 else 0.0 for r in (u_roads, d_roads))
    ers_fan = ers_s - ERS_HALF
    assert ers_s - (YARD_HALF + ladder) < ers_fan + 250, 'the Up-side ladder fits between the fans'
    k_stem = max(5.0, ers_fan - leg_s)
    assert abs(throat['nodes']['ERS_KJ'][0]-leg_s) < .01, 'the leg\'s turnout is the throat\'s node'
    print(f'ERS: the leg\'s turnout {leg_s:.1f} on its own track (lateral {a_lat:+.1f}), a node of the mapped throat', flush=True)
    # The game's Down line at C lies a little east of the mapped one: each chord track
    # is moved sideways at its start so that it leaves the game's track as the real one
    # leaves the real track, the move tapering out over 300 m. The leg leaves its own
    # mapped track (the throat's), so it is not moved (centimetres).
    leg_pts, leg_move = onto_game_lane(leg_pts, coast, a_lat)
    down_pts, down_move = onto_game_lane(down_pts, coast, -SPACING)
    up_pts, up_move = onto_game_lane(up_pts, coast, -SPACING)
    print(f'moved sideways at the start (tapering over 300 m): leg {leg_move:+.1f} m, southbound chord {down_move:+.1f} m, northbound chord {up_move:+.1f} m', flush=True)
    leg_pts = leg_pts.tolist(); down_pts = down_pts.tolist(); up_pts = up_pts.tolist()
    # --- the Kottayam line's new north end ----------------------------------------
    p_k = LineString(leg_pts).interpolate(LEAD_K).coords[0]
    pk_s, pk_lat = coast.frame(p_k)
    leg_line = LineString(leg_pts); up_line = LineString(upline_pts)
    old_cut = kot.xy(CUT_OLD); old_dir = kot.tangent(CUT_OLD)
    up_cut = up_line.project(Point(old_cut))
    print(f'old Kottayam {CUT_OLD:.0f}: {up_line.distance(Point(old_cut)):.2f} m from the mapped Up track ({up_cut:.0f} m along it)', flush=True)
    # The leg to 120 m before its end, a blend onto the Up track 120 m beyond D's
    # meeting point, the Up track to the old alignment's point at CUT_OLD.
    a_leg = cut_at(leg_pts, LEAD_K, leg_line.length-120.0)
    b_up = cut_at(upline_pts, 120.0, up_cut)
    blend = bc.hermite(a_leg[-1].tolist(), list((a_leg[-1]-a_leg[-2])/np.linalg.norm(a_leg[-1]-a_leg[-2])),
                       b_up[0].tolist(), list((b_up[1]-b_up[0])/np.linalg.norm(b_up[1]-b_up[0])), 48, 1.0)
    k_xz = np.vstack([a_leg, np.array(blend), b_up[:-1], np.asarray(old_cut)])
    k_xz = bc.resample(k_xz, 5.0)
    k_xz = smooth_between(k_xz, 4.0, keep_start=60.0, keep_end=60.0)
    k_xz[0] = p_k; k_xz[-1] = old_cut
    k_chain, k_rail = profile(k_xz, [(0.0, coast.height(pk_s), 300.0)])
    # The re-laid north end keeps the chainage length it had when the leg was laid from
    # PF2's road (5 December): from its own track its first 300 m are 1.3 m longer in arc.
    # Their chainage is scaled to take that up, so that D cabin and everything beyond keep
    # their chainage as well as their place.
    extra = float(k_chain[-1]) - K_NORTH_M
    print(f'new Kottayam north end: arc {k_chain[-1]:.3f} m for {K_NORTH_M:.3f} m of chainage; the first {K_NORTH_TAPER+extra:.1f} m of arc are {K_NORTH_TAPER:.0f} m of chainage', flush=True)
    k_chain = np.where(k_chain <= K_NORTH_TAPER+extra, k_chain*K_NORTH_TAPER/(K_NORTH_TAPER+extra), k_chain-extra)
    y_cut = kot.height(CUT_OLD)
    blend_w = np.clip((k_chain-(k_chain[-1]-400.0))/400.0, 0, 1); k_rail = k_rail*(1-blend_w) + y_cut*blend_w
    cut_new = float(k_chain[-1]); shift = cut_new - CUT_OLD
    k_new = bc.Axis([[p[0], y, p[1]] for p, y in zip(k_xz, k_rail)], k_chain)
    m_s = k_new.frame(leg_pts[-1])[0]
    print(f'new Kottayam north end: {cut_new:.1f} m to the old {CUT_OLD:.0f} (everything beyond moves {shift:+.1f} m); the leg meets the double line at {m_s:.1f}', flush=True)
    # D cabin at its mapped node. Its west end as mapped: the leg joins the chord's
    # Up track through crossover 640487664, crossover 640487670 (Up to Down) just
    # east of where the tracks meet; the cabin's roads begin beyond it.
    d_s, d_lat = k_new.frame(ersd['point'])
    x664, x670 = way(data, 640487664), way(data, 640487670)
    x664_up, x664_leg = k_new.frame(x664['points'][0]), k_new.frame(x664['points'][-1])
    x670_u, x670_d = k_new.frame(x670['points'][0]), k_new.frame(x670['points'][-1])
    d_fan = x670_d[0] + D_FAN_BEYOND
    d_half_l = d_s - d_fan
    d_lm = x664_leg[0]
    chord_end_s = x664_up[0] - 15.0
    print(f'ERSD node: new Kottayam {d_s:.1f} (lateral {d_lat:+.1f}); crossover 640487664 leg {x664_leg[0]:.1f} -> Up {x664_up[0]:.1f}, '
          f'640487670 Up {x670_u[0]:.1f} -> Down {x670_d[0]:.1f}; L fan {d_fan:.1f} ({d_half_l:.1f} m from the node, {d_fan-m_s:+.1f} m from where the leg meets), chord tracks end {chord_end_s:.1f}', flush=True)
    trtr = next(s for s in kdata['stations'] if s['code'] == 'TRTR')
    km_offset_old = trtr['km_from_ers']*1000 - trtr['s']
    d_km = (km_offset_old - shift + d_s)/1000.0
    # --- the chord's two tracks ----------------------------------------------------
    def lateral_on(lines, s):
        """The mapped track's lateral on the new Kottayam axis abreast s."""
        o = k_new.xy(s); t = k_new.tangent(s); n = np.array([-t[1], t[0]])
        cut = LineString([o-n*40, o+n*40]).intersection(lines)
        pts_ = [cut] if cut.geom_type == 'Point' else [g for g in getattr(cut, 'geoms', []) if g.geom_type == 'Point']
        return min((float(np.dot(np.array(g.coords[0])-o, n)) for g in pts_), key=abs)
    def chord_track(pts, lane_lat, tag, turnout_s, onward):
        p0 = LineString(pts).interpolate(LEAD_C).coords[0]
        p0_s, p0_lat = coast.frame(p0)
        end_s = chord_end_s
        track = LineString(chain_of(*[(way(data, w), r) for w, r in onward]))
        end_lat = lateral_on(track, end_s)
        end_xy = k_new.point(end_s, end_lat)
        line = LineString(pts)
        along = line.project(Point(end_xy))
        off = line.distance(Point(end_xy))
        xz = cut_at(pts, LEAD_C, along)
        xz[-1] = end_xy
        xz = bc.resample(xz, 5.0)
        xz = smooth_between(xz, 3.0, keep_start=30.0, keep_end=30.0)
        xz[0] = p0; xz[-1] = end_xy
        chain, rail = profile(xz, [(0.0, coast.height(p0_s), 200.0)])
        y1 = k_new.height(end_s)
        w_ = np.clip((chain-(chain[-1]-300.0))/300.0, 0, 1); rail = rail*(1-w_) + y1*w_
        r = float(np.min(bc.radii(xz.tolist(), 6)))
        # The lead into D cabin's fan follows the mapped track (the chord's, then the
        # double line's) and eases onto the cabin road's lateral over its last 60 m.
        prof = []
        for s in np.arange(end_s, d_fan+.01, 10.0):
            lat = lateral_on(track, s)
            w_ = smooth(np.clip((s-(d_fan-60.0))/60.0, 0, 1))
            prof.append([round(float(s), 3), round(lat*(1-w_) + lane_lat*w_, 3)])
        prof[-1] = [round(float(d_fan), 3), lane_lat]
        print(f'chord {tag}: turnout coast {turnout_s:.1f}, line start coast {p0_s:.1f} lateral {p0_lat:+.2f}; ends at {end_s:.1f} on the mapped track '
              f'(lateral {end_lat:+.2f}, {off:.2f} m from the chord way); {chain[-1]:.0f} m, tightest {r:.0f} m', flush=True)
        return dict(p0_s=p0_s, p0_lat=p0_lat, end_s=end_s, end_lat=end_lat, xz=xz, chain=chain, rail=rail, snap=off, radius=r, profile=prof)
    def smooth(t): return t*t*(3-2*t)
    down_t = chord_track(down_pts, -SPACING, 'southbound (C1, ERSD Down)', c1_s, [(640487634, True), (609008135, True), (609007655, False)])
    up_t = chord_track(up_pts, 0.0, 'northbound (C2, ERSD Up)', c2_s, [(640487631, True), (640487666, True), (285881580, True), (285881581, True)])
    # --- Ernakulam Jn's yard: the yard line along the leg to the marshalling yard at D --
    kj_s = leg_s; kj_lat = a_lat
    yard = north_yard(data, coast, k_new, kj_s, kj_lat, pk_s, pk_lat, k_xz, throat['nodes']['ERS_YARD_N'],
                      [(d_fan - 300.0, d_s + YARD_HALF + 800.0, -SPACING), (d_fan - 300.0, d_s + YARD_HALF + 800.0, 0.0)])
    # --- self-checks ----------------------------------------------------------------
    assert x_east[0] > c1_s and x_east[0] < c2_s, 'the crossover lies between the two turnouts'
    assert d_lm > 150.0, 'D cabin\'s single-line split stays on the leg'
    assert chord_end_s < x664_up[0] < x670_u[0] < x670_d[0] < d_fan and d_lm < x664_up[0], 'D cabin\'s west end in the mapped order'
    assert d_s + YARD_HALF + 45 + 2*bc.ladder_span(-SPACING, 0) < trtr['s'] + shift - 520 - 245, 'D cabin reaches Thrippunithura'
    assert math.dist(k_xz[0], coast.point(pk_s, pk_lat)) < .05 and math.dist(k_xz[-1], old_cut) < .01
    # --- the files ------------------------------------------------------------------
    ers_km = (ers_s - leg_s)/1000.0
    mapped = dict(
        kottayam_leg_turnout=dict(osm_way=640487672, coast_s=round(leg_s, 1), coast_lateral=round(leg_lat, 1), from_ers_node_m=round(ers_s-leg_s, 1)),
        chord_southbound_turnout=dict(osm_way=640487634, coast_s=round(c1_s, 1), coast_lateral=round(c1_lat, 1)),
        chord_northbound_turnout=dict(osm_way=640487631, coast_s=round(c2_s, 1), coast_lateral=round(c2_lat, 1)),
        crossover=dict(osm_way=640487629, east_s=round(x_east[0], 1), west_s=round(x_west[0], 1)),
        d_meeting=dict(kottayam_s=round(m_s, 1)),
        ERSD_node=dict(osm_id=ersd['id'], kottayam_s=round(d_s, 1), kottayam_lateral=round(d_lat, 1)),
        ERS_node=dict(coast_s=round(ers_s, 1)))
    k_stations = [dict(code='ERSD', name='Ernakulam D Cabin', local_name='എറണാകുളം ഡി ക്യാബിൻ', osm_id=ersd['id'], s=round(d_s, 3),
        km_from_ers=round(d_km, 3), line='kottayam', cabin=True, halt=False, major=False, point=ersd['point'], station_node_lateral=round(d_lat, 1))]
    k_ops = [dict(code='ERSD', through=False, roads=[
            dict(offset=-SPACING, road=1, lane='D', service='main', platform_side=-1, platform_width=0.0),
            dict(offset=0.0, road=2, lane='U', service='main', platform_side=1, platform_width=0.0)],
        passenger_open=False, cabin=True, minimum_yard_half=YARD_HALF, cabin_yard_half=YARD_HALF, crossovers=['R'], single_lanes=[], yard_half_L=round(d_half_l, 3), single_lead_L=round(d_fan-d_lm, 3), register_name='Ernakulam D Cabin',
        source='OSM 2026-10-01 node 9924628170 (ref ERSD); IRI: double electric line (stations.md D)',
        geometry_scope='Block cabin at its mapped node. Its west end as mapped (`links` in this file): the chord\'s two tracks run on as the double line on their mapped tracks, the single leg joins the Up track through crossover 640487664, crossover 640487670 (Up to Down) stands just east of where the tracks meet; the cabin\'s roads begin %.0f m beyond it, %.0f m west of the node.' % (D_FAN_BEYOND, d_half_l))]
    trtr_new = trtr['s'] + shift
    k_sections = [dict(a='ERS', b='ERSD', start=0.0, end=round(d_lm, 3), tracks=1, parallel_offset=0.0, line='kottayam',
            evidence='OSM: way 640487672, one track, Ernakulam Jn to D'),
        dict(a='ERSD', b='TRTR', start=round(d_s+YARD_HALF, 3), end=round(trtr_new-500.0, 3), tracks=2, parallel_offset=-SPACING, down_offset=-SPACING, up_offset=0, line='kottayam')]
    junction = dict(station='ERS', end='L', lane='U', stem=round(k_stem, 3), coast_s=round(pk_s, 3), coast_lateral=round(pk_lat, 3), heading=-1,
        anchor='fan', single=True, lead_kmh=LEAD_KMH,
        note='The leg\'s mapped turnout (OSM node on way 640487672) %.1f m from Ernakulam Jn\'s Up-side (east) fan node; the line starts %.0f m along the mapped leg.' % (k_stem, LEAD_K))
    kottayam_north = dict(cut_old=CUT_OLD, cut_new=round(cut_new, 3), shift_m=round(shift, 3), junction=junction,
        stations=k_stations, operations=k_ops, sections=k_sections, spans=[], bridges=[],
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(k_xz, k_rail)],
        chainage=[round(float(s), 3) for s in k_chain],
        note='Only with ernakulam_chord on (kerala_coast.gd _kottayam_north): the mapped leg from Ernakulam Jn, D cabin, the double line to the old alignment at %.0f, which is the mapped track from there (within 1 m).' % CUT_OLD)

    def line_file(track, slot, lid, name, tag, turnout_s, lane, one_way, extra):
        xz = track['xz']; chain = track['chain']; rail = track['rail']
        j0 = dict(end='start', plain=True, station='ERS', tag=tag, throat='R', single=True, lane='D', turnout_s=round(turnout_s, 3),
                  other_s=round(track['p0_s'], 3), other_lateral=round(track['p0_lat'], 3), heading=1, lead_kmh=LEAD_KMH)
        j0.update(extra)
        j1 = dict(end='end', anchor='road', station='ERSD', tag='C' + lane, throat='L', lane=lane, single=True,
                  other_s=round(track['end_s'], 3), other_lateral=round(track['end_lat'], 3), profile=track['profile'], heading=1, lead_kmh=60.0)
        return dict(id=lid, name=name, kind='chord', slot=slot, base=400000.0*slot, switch='ernakulam_chord', requires=['', 'kottayam'],
            length_m=round(float(chain[-1]), 3), tracks=1, capacity_loops=False, line_speed_kmh=CHORD_KMH, line_speed=CHORD_KMH,
            source=data['source'], source_md5=data.get('md5', ''),
            junctions=[j0, j1], cabins=[], stations=[], terminus={},
            sections=[dict(a='ERS', b='ERSD', start=0.0, end=round(float(chain[-1]), 3), tracks=1, one_way=one_way, edge_prefix='ERSC_ERSD_' + lane,
                parallel_offset=0.0, line=lid, line_speed=CHORD_KMH,
                evidence='One track of the double chord (IRI: both cabins "Double Electric-Line"), worked %s only' % ('towards D' if one_way > 0 else 'towards C'))],
            spans=[], bridges=[], curves=bc.curve_zones(xz, chain, 130.0), gradients=bc.gradients(chain, rail),
            alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(xz, rail)],
            chainage=[round(float(s), 3) for s in chain],
            attribution=bc.ATTRIBUTION)
    down_file = line_file(down_t, SLOT, 'ernakulam_chord', 'Ernakulam chord (C–D, southbound track)', 'C1', c1_s, 'D', 1, {})
    up_file = line_file(up_t, SLOT_UP, 'ernakulam_chord_up', 'Ernakulam chord (D–C, northbound track)', 'C2', c2_s, 'U', -1,
        dict(crossover=dict(lane='D', s=round(x_east[0], 3), to_lane='U', to_s=round(x_west[0], 3)),
             both_ways=[{'lane': 'D', 'from': round(x_east[0], 3), 'to': round(c2_s, 3)}]))
    down_file.update(companions=['ernakulam_chord_up'], mapped=mapped, kottayam_north=kottayam_north, coast_north=relay, yards=[yard], links=[
        dict(cut='ERSD_CULEAD', slot=1, s=round(x664_up[0], 3), node='ERSD_X664', piece='ERSD_CULEAD_C'),
        dict(cut='ERSD_CULEAD', slot=1, s=round(x670_u[0], 3), node='ERSD_X670U', piece='ERSD_CULEAD_B'),
        dict(cut='ERSD_CDLEAD', slot=1, s=round(x670_d[0], 3), node='ERSD_X670D', piece='ERSD_CDLEAD_B'),
        dict(edge='ERSD_LJOIN', a='ERSD_LM', b='ERSD_X664', kmh=30.0, osm_way=640487664, note='the leg joins the chord\'s Up track (the double line\'s Up line) through the mapped crossover'),
        dict(crossover='ERSD_XOVER_C', a='ERSD_X670U', b='ERSD_X670D', kmh=30.0, osm_way=640487670, note='Up to Down just east of where the tracks meet')],
        depot_rules=dict(ERS=dict(no_depot=['LU', 'LD'], exits=['LY', 'RK'], reason='Ernakulam\'s reconstructed north stabling fans are not built: the east one lies across the real chord, the west one on the real main line north of Ernakulam Town (re-laid). Its rakes go to the yard at D (yards).')),
        reconstruction=dict(
            c_turnouts_moved_m=0.0, crossover_moved_m=0.0, start_moved_sideways_m=dict(leg=round(leg_move, 1), chord_southbound=round(down_move, 1), chord_northbound=round(up_move, 1)), kottayam_turnout_moved_m=round(leg_s-(ers_fan-k_stem), 1),
            ersd_moved_m=0.0, d_meeting_vs_fan_m=round(d_fan-m_s, 1), chord_end_snaps_m=[round(down_t['snap'], 2), round(up_t['snap'], 2)],
            note='The turnouts, the crossover and D cabin are at their mapped places. Each line\'s alignment is its mapped track beyond a lead (chord 80 m, leg 100 m) laid on the host axis; the chord tracks run on the mapped tracks to just short of crossover 640487664 and from there in leads that follow the mapped double line into D cabin\'s roads. With the chord the coast axis north of Ernakulam Jn is the mapped Up main (coast_north). Heights: SRTM-derived, pinned to both lines. Not surveyed.'))
    kr.write_json(LINE, down_file)
    kr.write_json(LINE_UP, up_file)
    kr.write_json(ERS_OVERRIDE, ers_ov)
    WORK.mkdir(parents=True, exist_ok=True)
    print('written', LINE.name, LINE_UP.name, flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['plan'])
    dict(plan=plan)[parser.parse_args().step]()
