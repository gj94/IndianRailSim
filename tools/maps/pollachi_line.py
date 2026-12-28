"""Line B of the Palakkad - Nagercoil extension: Palakkad Jn - Palakkad Town - Pollachi Jn -
Palani - Dindigul Jn, single, with the Pollachi - Podanur line (its companion). Behind its own
switch (`pollachi_line`, off by default), independent of line A: with line A built it ends on
Dindigul's plan (the station laid whole from the map, its north end); without it, in a portal
short of Dindigul. docs/extension-plan.md 9l.

The mapped track decides (OSM Southern Zone extract of 1 October 2026, through
tools/maps/stage_b_survey.py's extract in .local/stage_b/rail_extra.json); the research
(docs/palakkad-nagercoil-extension.md 2.1-2.2) names the stations and places Palakkad Town,
which has no station node in the extract. Downloads nothing.

  python tools/maps/pollachi_line.py plan    # lines/pollachi.json and lines/podanur.json
Run tools/maps/dindigul_line.py plan first when line A changes: line B's end is Dindigul's
plan node (`branch_points` in its plan).
"""
from __future__ import annotations
import json, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import stage_b_survey as sb   # sets dindigul_line's work folder and box to Stage B's
import dindigul_line as dl
import numpy as np

kr = dl.kr
ROOT = dl.ROOT
COAST = ROOT/'data/routes/kerala_coast'
LINE_ID, SLOT, SWITCH = 'pollachi', 20, 'pollachi_line'
PODANUR_ID, PODANUR_SLOT = 'podanur', 21
LINE_SPEED = 100.0      # [I] the single line since gauge conversion (2015-17): 100 km/h sections
GRADE_CAP = 0.0125
LEAVE_AT = 20.0         # a junction point: where the mapped line is this far clear of the host's axis
STEM_MIN, LEAD = 30.0, 100.0
BLEND_OFF = 250.0
# The research's station list (km from Palakkad Jn) for names and the hand-placed Palakkad Town.
HAND_PLACED = {'PGTN': ('Palakkad Town', 4.0, 'പാലക്കാട് ടൗൺ')}
KERALA = {'PGTN', 'PDGM', 'VDK', 'KLGD', 'MMDA', 'MXM'}
LOCAL = {'PDGM': 'പുതുനഗരം', 'VDK': 'വടകന്നികാപുരം', 'KLGD': 'കൊല്ലങ്കോട്', 'MMDA': 'മുതലമട', 'MXM': 'മീനാക്ഷിപുരം'}
# Pollachi Jn laid whole from the map (a single-line station plan), the Podanur line its branch.
POY_PLAN = (1000.0, 1000.0, [('P', 'L', 'CNV')])
LOOP_WAYS_WIDE = 40.0
PLATFORM_ROOM = 6.1     # the least from track to track with a platform between (as palakkad_line.station_roads)
# Platforms by the research (docs/palakkad-nagercoil-extension.md 2.1-2.2) where it gives them.
PLATFORMS = {'PGTN': 4, 'POY': 3, 'UDT': 3, 'PLNI': 3, 'CNV': 2}


def read(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def host_frame(host):
    """A further line's axis (x, z) and chainage from its line file."""
    a = np.asarray(host['alignment'], dtype=float)
    return a[:, [0, 2]], np.asarray(host['chainage'], dtype=float), a[:, 1]


def junction_onto(C, host, code, pts, tag, start, note_what):
    """The junction where a mapped single line (`pts`, running away from the host station
    `code`) leaves a further line's station: as line A's stubs (dindigul_line.stubs): a
    standard junction beyond the throat where the mapped line leaves clear of it, else the
    first metres reconstructed onto it (blend, then a curve-straight-curve), else at the fan
    on the side it leaves, reached from the other side's roads too (`cross_from_other`).
    Returns (junction spec without `end`, the line's points from the junction point)."""
    import palakkad_line as pl
    from shapely.geometry import LineString, Point
    axis, chain, rail = host_frame(host)
    aline = LineString(axis)
    st = next(s for s in host['stations'] if s['code'] == code); s_st = float(st['s'])
    op = next(o for o in host['operations']['stations'] if o['code'] == code)
    near = [i for i, p in enumerate(pts[:1200]) if aline.distance(Point(p)) <= LEAVE_AT]
    k = (near[-1]+1) if near else 0
    pts = pts[k:]
    sP, latP, tP = pl.on_axis(axis, chain, pts[0])
    throat = 'L' if sP < s_st else 'R'
    lane = 'D' if latP < 0 else 'U'
    outer = pl.throat_extent(op['roads'], op['through'], ['L', 'R'])[throat]
    fan = pl.throat_extent(op['roads'], op['through'], [])[throat]
    d = abs(sP-s_st)
    blend = None; anchor = None; stem = None
    if d-outer >= STEM_MIN+LEAD:
        stem = round(d-outer-LEAD, 1)
    else:
        sign = -1.0 if throat == 'L' else 1.0
        s_new = s_st + sign*(outer+STEM_MIN+LEAD)
        spacing = -float(next(r['offset'] for r in op['roads'] if r['lane'] == 'D' and r['service'] == 'main'))
        lat_new = -spacing-pl.SPACING if lane == 'D' else pl.SPACING
        try:
            cand, info = pl.blend_end(axis, chain, pts, s_new, lat_new, backwards=throat == 'L')
        except Exception:
            cand, info = None, dict(most_off_mapped_m=1e9)
        if info['most_off_mapped_m'] > BLEND_OFF:
            cand2, info2 = dl._dubins_join(axis, chain, pts, s_new, lat_new, -1 if throat == 'L' else 1)
            if cand2 is not None and info2['most_off_mapped_m'] < info['most_off_mapped_m']: cand, info = cand2, info2
        if info['most_off_mapped_m'] <= BLEND_OFF:
            stem, blend = STEM_MIN, info
            pts = pl.resample(cand); sP, latP = s_new, lat_new
        elif d > fan+dl.NCJ_FAN_STEM+20:
            anchor, stem = 'fan', dl.NCJ_FAN_STEM
        else:
            raise AssertionError((code, tag, 'leaves inside the fan', d, fan, info))
    heading = 1 if float(np.dot(pts[min(8, len(pts)-1)]-pts[0], tP)) > 0 else -1
    j = dict(station=code, throat=throat, lane=lane, stem=stem, other_s=round(float(sP), 3), other_lateral=round(float(latP), 2), heading=heading,
             tag=tag, single=True, from_station_m=round(d, 1), y=round(float(np.interp(sP, chain, rail)), 2))
    if anchor:
        j['anchor'] = anchor; j['cross_from_other'] = True
        j['note'] = (f'{note_what}: the mapped line leaves {code}\'s {throat} end {d:.0f} m from its station point, inside the throat the game builds; '
                     f'the junction is at the {throat} fan on the {lane} lane, with a crossover from the other lane before its joint so every road reaches it.')
    elif blend:
        j['reconstructed'] = blend
        j['note'] = (f'{note_what}: the mapped line leaves {code}\'s {throat} end {d:.0f} m out, inside the game\'s throat; the junction stands beyond the '
                     f'crossovers and the first {blend["reconstructed_m"]:.0f} m are reconstructed (at most {blend["most_off_mapped_m"]:.0f} m off the map).')
    else:
        j['note'] = f'{note_what}: the mapped line is {LEAVE_AT:.0f} m clear of the host {d:.0f} m from {code}; joint {stem:.0f} m beyond the outer crossover.'
    return j, pts


ROAD_LEAD = 200.0
LONGEST = 565.0


def road_end_junction(C, host, code, nodes, tag, note_what, start=True):
    """A line that runs straight on from a station road's own end (`anchor: "road"`): the
    road whose way the route starts on ends where the route first leaves that way; the line
    starts ROAD_LEAD m further along the route. Returns (junction spec, the station override
    giving the road its own end, the route index the line starts at)."""
    import palakkad_line as pl
    P = C.points
    axis, chain, rail = host_frame(host)
    st = next(x for x in host['stations'] if x['code'] == code); s_st = float(st['s'])
    op = next(o for o in host['operations']['stations'] if o['code'] == code)
    seg = lambda i: C.segments[min(nodes[i], nodes[i+1]), max(nodes[i], nodes[i+1])]['id']
    # The road: the last of the station's roads (by their mapped ways) the route runs on
    # within 1.5 km before it leaves them; else the way it starts on.
    road_ways = {r.get('osm_way'): r for r in op['roads'] if r.get('osm_way')}
    acc = 0.0; last = None
    for i in range(len(nodes)-1):
        if seg(i) in road_ways: last = i
        acc += math.dist(P[nodes[i]], P[nodes[i+1]])
        if acc > 1500: break
    if last is not None:
        way0 = seg(last); i_j = last+1
        while i_j < len(nodes)-1 and seg(i_j) == way0: i_j += 1
        road = road_ways[way0]
        s_j, lat_j, _ = pl.on_axis(axis, chain, P[nodes[i_j]])
    else:
        way0 = seg(0)
        i_j = next(i for i in range(1, len(nodes)-1) if seg(i) != way0)
        s_j, lat_j, _ = pl.on_axis(axis, chain, P[nodes[i_j]])
        road = min(op['roads'], key=lambda r: abs(float(r['offset'])-lat_j))
    acc = 0.0; k0 = i_j
    for i in range(i_j+1, len(nodes)):
        acc += math.dist(P[nodes[i-1]], P[nodes[i]])
        if acc >= ROAD_LEAD: k0 = i; break
    sP, latP, _ = pl.on_axis(axis, chain, P[nodes[k0]])
    end = 'L' if s_j < s_st else 'R'
    other = 'R' if end == 'L' else 'L'
    node = f'{code}_{tag}R'
    # The road keeps room for the longest train (565 m between its starters, 80 m from its own
    # end and 210 m from the ladder): the other end's fan moves out as far as that needs.
    lane_roads = [r for r in op['roads'] if r['lane'] == road['lane'] and not r.get('storage', False)]
    j_ = lane_roads.index(road)
    span = sum(pl.kl_ladder(lane_roads[k]['offset'], lane_roads[k+1]['offset']) for k in range(min(j_, max(0, len(lane_roads)-2))))
    half = pl.throat_extent(op['roads'], op['through'], [])[other]
    need = LONGEST+80.0+210.0+20.0
    have = half-span+abs(s_j-s_st)
    extra = {}
    if have < need: extra[f'yard_half_{other}'] = round(half+(need-have), 1)
    override = dict(code=code, applies_with=[SWITCH], roads=op['roads'],
        note=f'{note_what}: with line B built, road {road["road"]} ends on its own turnout {abs(s_j-s_st):.0f} m from the station point (the mapped turnout where the line runs straight on from its way, OSM {way0}); the ladder reaches it by a link. Written by tools/maps/pollachi_line.py.',
        switch_fields={SWITCH: dict(extra, **{f'road_ends_{end}': {str(int(road['road'])): dict(node=node, s=round(s_j-s_st, 1), link=f'{code}_LADDER_{end}{road["lane"]}{int(road["road"])}',
                                                                               clearance=60.0, signal=80.0, platform=75.0)}})})
    j = dict(end='start' if start else 'end', station=code, anchor='road', node=node, throat=end, lane=road['lane'], tag=tag, single=True, other_s=round(float(sP), 3),
             other_lateral=round(float(latP), 2), heading=-1 if end == 'L' else 1, lead_kmh=30,
             y=round(float(np.interp(sP, chain, rail)), 2), from_station_m=round(abs(s_j-s_st), 1),
             note=f'{note_what}: runs straight on from road {road["road"]}\'s own end ({abs(s_j-s_st):.0f} m from the station point, the mapped turnout), '
                  f'so trains arriving from beyond its {end} end reverse here and the others run straight on; the lead is the first {ROAD_LEAD:.0f} m of the mapped line.')
    return j, override, k0


def loop_extent(C, R, route_set, way_id, s_at):
    """A crossing loop's length between its turnouts on the running track: from its way's
    node nearest the station, the shortest way over the mapped track (never doubling back
    through a turnout) each side to a node of the running track. (from, to) chainage on R,
    or None (a siding: it does not rejoin the running track at both ends)."""
    P = C.points
    way = next((w for w in C.d['ways'] if w['id'] == way_id), None)
    if way is None: return None
    fr = {}
    def s_of(n):
        if n not in fr: fr[n] = R.frame(P[n])[0]
        return fr[n]
    near = {n for n in P if abs(P[n][0]-P[way['nodes'][0]][0]) < 3500 and abs(P[n][1]-P[way['nodes'][0]][1]) < 3500}
    mid = min((n for n in way['nodes'] if n in P), key=lambda n: abs(s_of(n)-s_at))
    ends = []
    for sense in (-1, 1):
        pool = {n for n in near if (s_of(n)-s_of(mid))*sense >= -1.0 and abs(s_of(n)-s_at) < 2500}
        goals = {n for n in pool if n in route_set and abs(s_of(n)-s_of(mid)) > 20}
        if not goals: return None
        path = dl._track_path(C, None, mid, goals, pool)
        if not path: return None
        ends.append(s_of(path[-1]))
    return min(ends), max(ends)


def single_roads(C, R, T, route_set, code, s_at, s_line):
    """A single-line station's roads from the mapped cross-section: the running track road 1
    (Down main), each parallel mapped loop a road: on the Up lane those on the hand of the loop nearest
    the main, on the main's own (Down) lane those on the other hand, or their leads would cross the
    main without points (tools/check_track_spacing.gd); platform faces where
    mapped, else one on the running track (and one on the first loop of a crossing station,
    so trains crossing there both call). Loop lengths between their turnouts, measured."""
    tracks, plats = T(s_line, LOOP_WAYS_WIDE)
    tracks = [t for t in tracks if t['parallel'] > .94]
    main = min([t for t in tracks if t['service'] == 'main'] or tracks, key=lambda t: abs(t['offset']))
    u0 = main['offset']
    loops = []
    for t in sorted(tracks, key=lambda t: abs(t['offset']-u0)):
        if t is main or t['service'] in ('yard', 'spur', 'crossover') or not 3.0 < abs(t['offset']-u0) <= LOOP_WAYS_WIDE: continue
        if any(abs(t['offset']-o['offset']) < 2.0 for o in loops): continue
        loops.append(t)
    faces = {}
    for p in plats:
        lo, hi = p['lo']-u0, p['hi']-u0
        for r in [main]+loops:
            off = r['offset']-u0
            if .8 < lo-off < 4.2: faces.setdefault(r['way'], set()).add(1)
            if .8 < off-hi < 4.2: faces.setdefault(r['way'], set()).add(-1)
    roads = []
    side_loop = 1 if (loops and loops[0]['offset']-u0 > 0) else -1
    for i, t in enumerate([main]+loops):
        off = round(t['offset']-u0, 2)
        sides = sorted(faces.get(t['way'], set()))
        ev = f"OSM way {t['way']} (mapped service={t['service']})"
        road = dict(offset=off, road=i+1, lane='D' if i == 0 else 'U', service='main' if i == 0 else 'loop', osm_way=t['way'],
                    platform_side=sides[0] if sides else 0, platform_width=3.43 if sides else 0.0, evidence=ev)
        if len(sides) > 1: road['platform_sides'] = sides
        if i > 0:
            ext = loop_extent(C, R, route_set, t['way'], s_at)
            if not ext: continue   # a siding (it does not rejoin the running track at both ends): not a road
            road['loop_m'] = round(ext[1]-ext[0], 1); road['loop_from_to'] = [round(ext[0]-s_at, 1), round(ext[1]-s_at, 1)]
            if len(roads) > 1 and off*roads[1]['offset'] < 0: road['lane'] = 'D'
        road['road'] = len(roads)+1
        roads.append(road)
    # Faces the map does not show, up to the research's platform count (else one on the running
    # track and one on the first loop, so trains crossing there both call): on the roads without
    # one, nearest the running track first, on their side away from it. No platform goes between
    # two tracks closer than PLATFORM_ROOM: it stands on the outer side of the next road instead,
    # as at a crossing station with the running track in the middle and a loop on either hand.
    want = PLATFORMS.get(code, 2 if len(roads) > 1 else 1)
    have = sum(len(r.get('platform_sides', [r['platform_side']] if r['platform_width'] > 0 else [])) for r in roads)
    for r in sorted(roads, key=lambda r: abs(r['offset'])):
        if have >= want: break
        if r['platform_width'] > 0: continue
        side = (-side_loop if r['road'] == 1 else (1 if r['offset'] > 0 else -1))
        while True:
            near = [o for o in roads if 0 < (o['offset']-r['offset'])*side < PLATFORM_ROOM]
            if not near: break
            r = min(near, key=lambda o: abs(o['offset']-r['offset']))
        if r['platform_width'] > 0: continue
        r['platform_side'] = side; r['platform_width'] = 3.43; r['evidence'] += '; platform face reconstructed (not mapped; research platform count)'
        have += 1
    info = dict(mapped_faces=sum(len(v) for v in faces.values()), transect=[dict(offset=round(t['offset']-u0, 2), way=t['way'], service=t['service']) for t in tracks])
    return roads, info


def plan():
    import palakkad_line as pl
    from shapely.geometry import LineString, Point
    C = dl.Corridor(); RA = dl._Rails(C); P = C.points
    palakkad = read(COAST/'lines/palakkad.json')
    line_a = read(COAST/'lines/dindigul.json')
    dg_op = next(o for o in line_a['operations']['stations'] if o['code'] == 'DG')
    dg_plan = dg_op.get('plan', {})
    assert 'B' in dg_plan.get('branch_points', {}), 'run tools/maps/dindigul_line.py plan first: Dindigul\'s plan has no branch B'
    dem = kr.Elevation()

    # ---- line B: the mapped path Palakkad Jn - Pollachi - Palani - Dindigul.
    nodes = []
    for a, b in zip(sb.ANCHORS, sb.ANCHORS[1:]):
        part = C.path(C.stations[a]['point'], C.stations[b]['point'])
        assert part, ('no mapped path', a, b)
        nodes += part if not nodes else part[1:]
    # Its start: the mapped line runs straight on from the west end of Palakkad Jn's road 4
    # (its own way, 1453154551 at the station point): the road ends on its own turnout where
    # the route first leaves that way (`road_ends`, as Shoranur's platform 1 road for the
    # Nilambur branch), and the line starts ROAD_LEAD m further along the mapped track.
    junction_pgt, pgt_override, k0 = road_end_junction(C, palakkad, 'PGT', nodes, 'B', 'Line B at Palakkad Jn')
    raw = pl.resample(C.polyline(nodes[k0:]))
    # Its end: Dindigul's plan node for the branch (the line's track ends there).
    end_xy = np.asarray(dg_plan['branch_points']['B'], dtype=float)
    k_end = int(np.argmin(np.linalg.norm(raw-end_xy, axis=1)))
    raw = np.vstack([raw[:k_end], end_xy])
    pts = raw
    axis = pl.resample(pts)
    axis = axis + (dl.gaussian_smooth(axis)-axis)*np.clip(np.minimum(pl.chain_of(axis)-150, pl.chain_of(axis)[-1]-150-pl.chain_of(axis))/150, 0, 1)[:, None]
    axis[-1] = end_xy
    chain = pl.chain_of(axis); line = LineString(axis)
    R = dl.Route(axis)
    route_set = set(nodes)
    # Stations on the path (Palakkad Jn and Dindigul Jn are other lines'), and Palakkad Town placed.
    codes = [c for c in dl._station_list(C, dl.Route(C.polyline(nodes))) if c not in ('PGT', 'DG', 'TMP') and c in sb.RESEARCH]
    at = {c: line.project(Point(C.stations[c]['point'])) for c in codes}
    pgt_s = line.project(Point(C.stations['PGT']['point']))
    for code, (nm, km, _) in HAND_PLACED.items():
        # km from Palakkad Jn by the route: the route's own chainage from the station point.
        at[code] = km*1000.0 - float(dl.Route(C.polyline(nodes)).frame(axis[0])[0])
        codes.append(code)
    codes.sort(key=lambda c: at[c])
    print('line B stations', ' '.join(codes), flush=True)
    y0 = float(junction_pgt.pop('y'))
    knot = next(k for t in dg_plan['tracks'] for k in t['knots'] if len(k) > 2 and k[2] == 'BRB')
    y1 = float(np.interp(float(knot[0]), np.asarray(line_a['chainage']), np.asarray(line_a['alignment'])[:, 1]))
    rail, ground = pl.rail_profile(axis, dem, cap=GRADE_CAP, pins=((0, y0), (len(axis)-1, y1)))
    T = pl.Transect(RA, axis)

    stations, operations, signs, loops_report = [], [], {}, []
    for code in codes:
        s_ = at[code]
        placed = code in HAND_PLACED
        st_ = C.stations.get(code)
        if code == 'POY':
            roads, info = single_roads(C, R, T, route_set, code, s_, s_)
            plan_, tails, kept = dl.station_plan(C, axis, chain, code, s_, roads, POY_PLAN[0], POY_PLAN[1], POY_PLAN[2], 0.0, running=nodes)
            roads = kept
        else:
            roads, info = single_roads(C, R, T, route_set, code, s_, s_)
            plan_ = None
        loop = [r for r in roads if r['service'] == 'loop']
        halt = not loop
        name = HAND_PLACED[code][0] if placed else st_['name']
        local = HAND_PLACED[code][2] if placed else (LOCAL.get(code) or st_['tags'].get('name:ta', ''))
        pt = axis[int(np.searchsorted(chain, s_))] if placed else st_['point']
        station = dict(code=code, name=name, local_name=local, osm_id=None if placed else st_['id'], s=round(float(s_), 3), point=[round(float(pt[0]), 3), round(float(pt[1]), 3)],
                       height=round(float(np.interp(s_, chain, rail)), 2), km=round(sb.RESEARCH.get(code, (None, s_/1000))[1], 3), halt=halt, major=code in ('POY', 'PLNI'),
                       line=LINE_ID, state='KL' if code in KERALA else 'TN', **{'class': 'halt' if halt else 'roadside'})
        if placed: station['placed'] = 'by hand at the research figure (4 km from Palakkad Jn by the timetable): the extract has no station node for it'
        stations.append(station)
        op = dict(code=code, through=halt, roads=roads if not halt else roads[:1], goods_lines=[], passenger_open=True, register_platforms=max(1, sum(1 for r in roads if r['platform_width'] > 0)),
                  register_code=code, register_name=name, crossing='none' if halt else 'mapped', mapped_platform_faces=info['mapped_faces'], osm_transect=info['transect'],
                  source='OSM 2026-10-01 cross-section at the station (tools/maps/pollachi_line.py single_roads)' + ('; placed by hand' if placed else ''))
        if plan_: op['plan'] = plan_
        operations.append(op)
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi='', display_code=code, script='Malayalam' if code in KERALA else 'Tamil', hindi_checked=False)
        for r in loop:
            loops_report.append(dict(station=code, road=r['road'], offset=r['offset'], loop_m=r.get('loop_m'), full_length=bool(r.get('loop_m') and r['loop_m'] >= 565+2*60)))
        print(f"{code:5} {s_/1000:8.3f} km {'halt' if halt else 'loops ' + ' '.join(str(r.get('loop_m')) for r in loop)}{' plan' if plan_ else ''}{' (placed)' if placed else ''}", flush=True)

    # ---- sections, the end at Dindigul (with line A) or a portal (without).
    order = codes
    sections = []
    chain_end = float(chain[-1])
    for a, b in zip(['PGT']+order, order+['DG']):
        start = 0.0 if a == 'PGT' else at[a]+500.0
        end = chain_end if b == 'DG' else at[b]-500.0
        sec = dict(a=a, b=b, start=round(start, 3), end=round(end, 3), tracks=1, parallel_offset=0, line=LINE_ID)
        if b == 'DG': sec['requires'] = 'dindigul'; sec['note'] = 'Into Dindigul\'s plan (its north end): only with line A built; without it the line ends in its portal beyond Akkaraipatti.'
        sections.append(sec)
    junction_dg = dict(end='end', station='DG', kind='plan', nodes=dict(M='BRB'), throat='R', lane='D', tag='B', single=True, requires='dindigul',
                       other_s=round(float(knot[0]), 3), other_lateral=round(float(knot[1]), 2), heading=-1,
                       note='Line B ends on Dindigul\'s plan node BRB (its north end, laid whole from the map with the Karur stub; tools/maps/dindigul_line.py), only with line A built.')
    terminus = dict(kind='portal', station=order[-1], end='R', beyond_m=round(chain_end-at[order[-1]], 1),
                    toward='Dindigul (line A, off): the line ends here without line A; with it, it runs on into Dindigul\'s north end')
    spans, bridges = pl.spans_on(RA, nodes, line)
    lcs = []
    for n in C.d['nodes']:
        if n['tags'].get('railway') != 'level_crossing': continue
        q = Point(n['point'])
        if line.distance(q) < 15 and 0 < line.project(q) < chain_end: lcs.append(dict(s=round(line.project(q), 1), osm_id=n['id'], on='main'))
    lcs.sort(key=lambda r: r['s']); merged = []
    for x in lcs:
        if merged and x['s']-merged[-1]['s'] < 25: merged[-1]['osm_ids'].append(x['osm_id']); continue
        merged.append(dict(s=x['s'], on='main', osm_ids=[x['osm_id']], status='mapped in OSM; open or closed not known'))
    top = int(np.argmax(rail))
    line_b = dict(id=LINE_ID, name='Palakkad Jn–Pollachi Jn–Palani–Dindigul Jn', slot=SLOT, switch=SWITCH, requires=['palakkad'], companions=[PODANUR_ID],
        length_m=round(chain_end, 3), source=C.d['source'], source_snapshot='2026-10-01', line_speed_kmh=LINE_SPEED,
        line_speed_note='100 km/h [I]: the research has no figure; the single line since gauge conversion.',
        lanes=dict(D='towards Dindigul, increasing chainage', U='towards Palakkad', note='A single line: road 1 of each station is the running track.'),
        junctions=[junction_pgt, junction_dg], terminus=terminus, depots=[], stations=stations, sections=sections, spans=spans, bridges=bridges,
        curves=pl.curves(axis, chain, LINE_SPEED), gradients=pl.gradients(rail, chain), level_crossings=merged, operations=dict(stations=operations), signs=signs,
        crossing_loops=loops_report,
        profile=dict(method='SRTM GL1 (palakkad_line.rail_profile), pinned to the Palakkad line at the junction and to line A at Dindigul', grade_cap=GRADE_CAP,
            highest_m=round(float(rail[top]), 1), highest_s=round(float(chain[top]), 1), terrain_coverage=round(float(np.mean(ground != 0)), 3)),
        reconstruction=dict(axis='The mapped running track (OSM, the shortest path Palakkad Jn - Pollachi - Palani - Dindigul), from where it is %.0f m clear of the Palakkad line\'s axis to Dindigul\'s plan node for it; 40 m plan smoothing away from its ends. Palakkad Town placed by hand. Not surveyed.' % LEAVE_AT),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(axis, rail)],
        chainage=[round(float(s), 3) for s in chain], attribution='Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.')

    # ---- the Podanur line: from Pollachi's plan node for it to Podanur Jn (the Palakkad line).
    poy_op = next(o for o in operations if o['code'] == 'POY')
    bp = np.asarray(poy_op['plan']['branch_points']['P'], dtype=float)
    pnode = next(k for t in poy_op['plan']['tracks'] for k in t['knots'] if len(k) > 2 and k[2] == 'BRP')
    tail = tails['P'][1]
    rest = C.path(C.stations['PTJ']['point'], C.points[tail[-1]])[::-1]
    pnodes = tail + rest[1:]
    # Podanur's end: the line runs straight on from the south end of the station's west road
    # (the Pollachi road), as at Palakkad Jn.
    j_ptj, ptj_override, kq = road_end_junction(C, palakkad, 'PTJ', pnodes[::-1], 'Q', 'The Podanur line at Podanur Jn', start=False)
    pnodes = pnodes[:len(pnodes)-kq]
    ppts = pl.resample(C.polyline(pnodes)); ppts[0] = bp
    pc = pl.chain_of(ppts); pline = LineString(ppts)
    py0 = float(np.interp(float(pnode[0]), chain, rail)); py1 = float(j_ptj.pop('y'))
    prail, _ = pl.rail_profile(ppts, dem, cap=GRADE_CAP, pins=((0, py0), (len(ppts)-1, py1)))
    PR = dl.Route(ppts); PT = pl.Transect(RA, ppts); pset = set(pnodes)
    pcodes = sorted([c for c, s_ in C.stations.items() if c not in ('POY', 'PTJ') and pline.distance(Point(s_['point'])) < 300
                     and 300 < pline.project(Point(s_['point'])) < pc[-1]-300], key=lambda c: pline.project(Point(C.stations[c]['point'])))
    pat = {c: pline.project(Point(C.stations[c]['point'])) for c in pcodes}
    pst, pops, psigns = [], [], {}
    for code in pcodes:
        st_ = C.stations[code]; s_ = pat[code]
        roads, info = single_roads(C, PR, PT, pset, code, s_, s_)
        halt = len(roads) == 1
        pst.append(dict(code=code, name=st_['name'], local_name=st_['tags'].get('name:ta', ''), osm_id=st_['id'], s=round(float(s_), 3), point=st_['point'],
                        height=round(float(np.interp(s_, pc, prail)), 2), km=round(s_/1000, 3), halt=halt, major=False, line=PODANUR_ID, state='TN', **{'class': 'halt' if halt else 'roadside'}))
        pops.append(dict(code=code, through=halt, roads=roads if not halt else roads[:1], goods_lines=[], passenger_open=True,
                         register_platforms=max(1, sum(1 for r in roads if r['platform_width'] > 0)), register_code=code, register_name=st_['name'],
                         crossing='none' if halt else 'mapped', mapped_platform_faces=info['mapped_faces'], osm_transect=info['transect'],
                         source='OSM 2026-10-01 cross-section at the station (tools/maps/pollachi_line.py single_roads)'))
        psigns[code] = dict(board_name=st_['name'], board_local_name=st_['tags'].get('name:ta', ''), board_hindi='', display_code=code, script='Tamil', hindi_checked=False)
        for r in roads[1:]:
            loops_report.append(dict(station=code, line=PODANUR_ID, road=r['road'], offset=r['offset'], loop_m=r.get('loop_m'), full_length=bool(r.get('loop_m') and r['loop_m'] >= 565+2*60)))
        print(f"{code:5} {s_/1000:8.3f} km (Podanur line) {'halt' if halt else 'loops ' + ' '.join(str(r.get('loop_m')) for r in roads[1:])}", flush=True)
    psecs = []
    for a, b in zip(['POY']+pcodes, pcodes+['PTJ']):
        psecs.append(dict(a=a, b=b, start=0.0 if a == 'POY' else round(pat[a]+500.0, 3), end=round(float(pc[-1]) if b == 'PTJ' else pat[b]-500.0, 3), tracks=1, parallel_offset=0, line=PODANUR_ID))
    j_poy = dict(end='start', station='POY', kind='plan', nodes=dict(M='BRP'), throat='L', lane='D', tag='P', single=True,
                 other_s=round(float(pnode[0]), 3), other_lateral=round(float(pnode[1]), 2), heading=-1,
                 note='The Podanur line\'s track ends on Pollachi\'s plan node BRP (Pollachi laid whole from the map; the Podanur and Palakkad lines enter its west end).')
    pspans, pbridges = pl.spans_on(RA, pnodes, pline)
    podanur = dict(id=PODANUR_ID, name='Pollachi Jn–Podanur Jn', slot=PODANUR_SLOT, switch=SWITCH, requires=['palakkad', LINE_ID], length_m=round(float(pc[-1]), 3),
        source=C.d['source'], line_speed_kmh=LINE_SPEED, towards='Coimbatore (Podanur Jn, the Palakkad line)', junctions=[j_poy, j_ptj], stations=pst, sections=psecs,
        operations=dict(stations=pops), signs=psigns, spans=pspans, bridges=pbridges, curves=pl.curves(ppts, pc, LINE_SPEED), gradients=pl.gradients(prail, pc),
        reconstruction=dict(axis='The mapped running track Pollachi - Kinathukadavu - Podanur from Pollachi\'s plan node to where it is %.0f m clear of the Palakkad line at Podanur. Not surveyed.' % LEAVE_AT),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(ppts, prail)],
        chainage=[round(float(x), 3) for x in pc], attribution=line_b['attribution'])
    kr.write_json(COAST/'lines/pollachi.json', line_b)
    kr.write_json(COAST/'station_overrides/PGT.json', pgt_override)
    kr.write_json(COAST/'station_overrides/PTJ.json', ptj_override)
    kr.write_json(COAST/'lines/podanur.json', podanur)
    print(f"wrote lines/pollachi.json: {chain_end/1000:.3f} km, {len(stations)} stations ({sum(1 for s in stations if s['halt'])} halts), {len(bridges)} bridges, {len(merged)} level crossings; "
          f"junction at PGT: {junction_pgt.get('anchor', 'standard')} {junction_pgt['throat']}{junction_pgt['lane']} {junction_pgt['note'][:160]}", flush=True)
    print(f"wrote lines/podanur.json: {pc[-1]/1000:.3f} km, {len(pst)} stations; junction at PTJ: {j_ptj.get('anchor', 'standard')} {j_ptj['throat']}{j_ptj['lane']} {j_ptj['note'][:160]}", flush=True)
    print('loops', json.dumps(loops_report), flush=True)


def scenery_setup():
    """dindigul_line.py's scenery steps for line B's root, data/routes/kerala_pollachi/ (its axis
    and the Podanur line's; near Palakkad Jn, Podanur Jn and Dindigul its tiles carry the
    Palakkad line's and line A's corridors too, as line A's carry the coast's)."""
    dl.LINE = COAST/'lines/pollachi.json'
    dl.SCENERY = ROOT/'data/routes/kerala_pollachi'
    dl.WORK = ROOT/'.local/stage_b'
    dl.SWITCH = SWITCH
    dl.SHARED_HOSTS = [COAST/'lines/palakkad.json', COAST/'lines/dindigul.json']
    dl.REPLACES = ('replaces_kerala_palakkad_tiles', ROOT/'data/routes/kerala_palakkad/index.json', 'scenery_tiles')


if __name__ == '__main__':
    step = sys.argv[1]
    if step == 'plan': plan()
    else:
        scenery_setup()
        steps = {'terrain': dl.terrain, 'features': dl.features, 'tiles': dl.tiles, 'index': dl.index, 'horizon': dl.horizon, 'scenery-check': dl.scenery_check}
        sys.argv = [sys.argv[0]] + sys.argv[1:]
        # (dindigul_line's options: --root, --work, --upto, --part, --parts, --horizon-out; their defaults read at parse time)
        steps[step]()
