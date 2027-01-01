"""The railway into Chennai as OpenStreetMap maps it: a survey, nothing built (docs/chennai/map.md).

Reuses tools/maps/dindigul_line.py's readers (Corridor, Route, transect) on one box from
Coimbatore to Chennai and Gummidipoondi.

  python tools/maps/chennai_survey.py extract   # the railway from the PBF -> <work>/rail_extra.json (half a minute)
  python tools/maps/chennai_survey.py survey    # docs/chennai/survey.json and a summary on the screen

Needs KERALA_ROUTE_CACHE (the Geofabrik southern-zone extract of 1 October 2026) and the
Python of dindigul_line.py. CHENNAI_WORK names the scratch folder (default .local/chennai).
Lengths are on the ground (WGS84 geodesic). The game's plan is UTM zone 43, which draws
Chennai 0.37 % too large (`plan_scale` per line). Map data (c) OpenStreetMap contributors, ODbL 1.0.
"""
from __future__ import annotations
import json, math, os, sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dindigul_line as dl
import numpy as np
from pyproj import Geod

kr = dl.kr
WORK = Path(os.environ.get('CHENNAI_WORK', dl.ROOT/'.local/chennai'))
BOX = (76.85, 10.25, 80.45, 13.75)
OUT = dl.ROOT/'docs/chennai/survey.json'
GEOD = Geod(ellps='WGS84')
# Stations without a node of their own that carries a code in the extract: a way (area) or a
# stop position stands for them. (Beach's area lies north of its platforms; its stop position is used.)
AREAS = {'MSF', 'RPM', 'BBQ', 'VLK', 'MASS', 'MAS'}
STOPS = {'MSB': 5895473234, 'KPD': 7711861255, 'CBE': 13326713960}
# line id -> (what, anchors)
LINES = {
    'chord': ('Tamaraipadi - Tiruchchirappalli - Villupuram - Chengalpattu - Chennai Egmore - Chennai Beach', ['TMP', 'TPJ', 'ALU', 'VRI', 'VM', 'CGL', 'TBM', 'MS', 'MSB']),
    'mrts': ('Chintadripet - Velachery (MRTS; on to St Thomas Mount, about 5 km, is mapped too; Beach - Fort - Park Town - Chintadripet, about 3.5 km, runs beside the chord line)', ['MCPT', 'MTMY', 'VLCY']),
    'kanchipuram': ('Chengalpattu - Kanchipuram - Arakkonam', ['CGL', 'CJ', 'AJJ']),
    'north': ('Moore Market Complex - Gummidipoondi', ['MASS', 'BBQ', 'TNP', 'GPD']),
    'west': ('Chennai Central - Arakkonam - Katpadi - Jolarpettai - Salem - Erode - Coimbatore', ['MAS', 'BBQ', 'AVD', 'AJJ', 'WJR', 'KPD', 'JTJ', 'SA', 'ED', 'TUP', 'CBE'])}
# Branches of the chord line: (junction, first stations along it, tag, what lies beyond).
BRANCHES = [
    ('TPJ', ['TOP', 'TRB', 'TJ'], 'Thanjavur, Kumbakonam, Karaikal'), ('TPJ', ['KRMG', 'PDKT'], 'Pudukkottai, Karaikkudi, Rameswaram'),
    ('TPJ', ['TPE', 'TP', 'KRR'], 'Karur, Erode'), ('VRI', ['MCQ', 'SCX', 'CHSM', 'SA'], 'Salem (Chinna Salem)'),
    ('VRI', ['NVL', 'CUPJ'], 'Neyveli, Cuddalore Port'), ('VM', ['CUPJ'], 'Cuddalore, Mayiladuthurai (main line)'),
    ('VM', ['TNM', 'KPD'], 'Tiruvannamalai, Katpadi'), ('VM', ['PDY'], 'Puducherry'), ('CGL', ['CJ'], 'Kanchipuram, Arakkonam'),
    ('MSB', ['RPM'], 'Royapuram, Washermanpet, Basin Bridge, Gudur')]
LARGE = ['TPJ', 'GOC', 'TPTN', 'SRGM', 'LLI', 'ALU', 'VRI', 'VM', 'TMV', 'MLMR', 'MMK', 'CGL', 'TBM', 'GDY', 'MBM', 'MS', 'MSF', 'MSB', 'AJJ', 'KPD', 'JTJ', 'SA', 'ED', 'TUP']


def setup():
    dl.WORK, dl.BOX = WORK, BOX


# Running track the map tags as a siding: {way: the node up to which, from its first, trains run on it}.
# (Park - Beach: one of the two main tracks, `usage=main`, `passenger_lines=2`; beyond that node it is Beach's siding.)
RUNNING_PART = {102545509: 5895473250}


def opened(d):
    ways = []
    for w in d.get('ways', []):
        if w['id'] not in RUNNING_PART: ways.append(w); continue
        k = w['nodes'].index(RUNNING_PART[w['id']]); two = [{q: (v[:k+1] if part else v[k:]) if q in ('nodes', 'points', 'll') else v for q, v in w.items()} for part in (True, False)]
        two[0]['tags'] = {q: v for q, v in w['tags'].items() if q != 'service'}; two[1]['id'] = 9000000000+w['id']; ways += two
    return dict(d, ways=ways)


# Names the map gives wrongly (2026-10-01): a slip, and a halt with the name of the station 2 km from it. The railway's lists have
# "Ichchangadu Halt" as ICGH; the map's code is kept. Its Tamil is a draft: the station's name and the word for a halt.
NAMES = {'CGL': {'name:en': 'Chengalpattu Junction'}, 'ICHG': {'name:en': 'Ichchangadu Halt', 'name:ta': 'ஈச்சங்காடு நிறுத்தம்'}}


def corridor():
    setup(); read = dl.read
    dl.read = lambda p: opened(read(p)) if str(p).endswith('rail_extra.json') else read(p)
    try: C = dl.Corridor()
    finally: dl.read = read
    for w in C.d['ways']:
        t = w['tags']
        if t.get('railway') == 'station' and t.get('ref') and (t.get('station') != 'subway' or t['ref'] in AREAS) and (t['ref'] in AREAS or t['ref'] not in C.stations):
            q = np.mean(w['points'][:-1] if w['points'][0] == w['points'][-1] else w['points'], axis=0); ll = np.mean(w['ll'], axis=0)
            C.stations[t['ref']] = dict(id=w['id'], code=t['ref'], name=t.get('name:en', t.get('name', '')), kind='station', point=[round(float(x), 3) for x in q], ll=[float(x) for x in ll], tags=t)
    for code, nid in STOPS.items():
        n = C.tagged[nid]
        C.stations[code] = dict(id=nid, code=code, name=n['tags'].get('name:en', n['tags'].get('name', code)), kind='stop_position', point=n['point'], ll=n['ll'], tags=n['tags'])
    for n in C.d['nodes']:     # stations whose node has no code
        t = n['tags']
        if t.get('railway') in ('station', 'halt') and t.get('station') != 'subway' and not t.get('ref') and t.get('name'):
            C.stations.setdefault('?'+t.get('name:en', t['name']), dict(id=n['id'], code='', name=t.get('name:en', t['name']), kind=t['railway'], point=n['point'], ll=n['ll'], tags=t))
    for code, right in NAMES.items(): s = C.stations[code]; s['tags'] = {**s['tags'], **right}; s['name'] = right['name:en']
    return C


def ground(C, nodes):
    p = C.polyline(nodes)
    lo, la = kr.INVERSE.transform(p[:, 0]+kr.ORIGIN[0], kr.ORIGIN[1]-p[:, 1])
    return np.r_[0, np.cumsum(GEOD.inv(lo[:-1], la[:-1], lo[1:], la[1:])[2])]


def search(C, first, goals, turn=5000.0):
    """The cheapest way over the mapped track from the state `first` (the node before, the node)
    to any of `goals`; turning back through a turnout costs `turn` metres, service tracks five
    times their length. The nodes after `first`'s."""
    import heapq
    P = C.points; queue = [(0.0, first)]; dist = {first: 0.0}; prev = {}; end = None
    while queue:
        d, (u, v) = heapq.heappop(queue)
        if v in goals: end = (u, v); break
        if d > dist[u, v]: continue
        for x, c in C.graph[v]:
            if u is not None and (x == u or not dl._turn_ok(P, u, v, x)): c = c+turn
            if d+c < dist.get((v, x), math.inf): dist[v, x] = d+c; prev[v, x] = (u, v); heapq.heappush(queue, (d+c, (v, x)))
    assert end is not None, 'no mapped path'
    out = []
    while end != first: out.append(end[1]); end = prev[end]
    return out[::-1]


def trace(C, anchors, reach=40.0):
    """The running-track path through the stations `anchors` (codes or plan points), never doubling
    back: each is passed at any running track within `reach` m of its nearest one."""
    at = [C.stations[a]['point'] if isinstance(a, str) else a for a in anchors]
    nodes = []
    for p, q in zip(at, at[1:]):
        near = C.tree.query(q)[0]+reach
        goals = {C.running[i] for i in C.tree.query_ball_point(q, near)}
        if not nodes: nodes = [C.nearest(p)]
        nodes += search(C, (nodes[-2] if len(nodes) > 1 else None, nodes[-1]), goals)
    return nodes


def running(C, R, s, half):
    """The running tracks crossing the normal at s: [lateral], one per track (3 m apart or more)."""
    out = []
    for lat, w in dl.transect(C, R, s, half):
        if w['tags'].get('service'): continue
        if out and lat-out[-1] < 3.0: continue
        out.append(lat)
    return out


def track_runs(C, R, g, step=100.0, half=45.0):
    s_all = np.arange(step/2, R.length, step)
    raw = []
    for s in s_all:
        lats = running(C, R, s, half)
        # tracks within 30 m of the next one towards the route are one railway; another line further off is not
        k = min(range(len(lats)), key=lambda i: abs(lats[i])) if lats else None
        n = 0
        if k is not None:
            lo = hi = k
            while lo > 0 and lats[lo]-lats[lo-1] <= 30: lo -= 1
            while hi < len(lats)-1 and lats[hi+1]-lats[hi] <= 30: hi += 1
            n = hi-lo+1
        raw.append(n)
    raw = np.array(raw); smooth = np.array([int(np.median(raw[max(0, i-7):i+8])) for i in range(len(raw))])
    runs = []
    for s, n in zip(s_all, smooth):
        a, b = float(g(s-step/2))/1000, float(g(min(s+step/2, R.length)))/1000
        if runs and runs[-1]['tracks'] == int(n): runs[-1]['to_km'] = round(b, 2)
        else: runs.append(dict(tracks=int(n), from_km=round(a, 2), to_km=round(b, 2)))
    return runs, float(np.sum(smooth*step))


def curve_rows(R, g, limit=1200.0):
    import palakkad_line as pl
    p = dl.gaussian_smooth(pl.resample(R.pts)); r = pl.radii(p); ch = pl.chain_of(p)
    rows = []
    i = 0
    while i < len(r):
        if abs(r[i]) < limit:
            j = i
            while j+1 < len(r) and abs(r[j+1]) < limit: j += 1
            if ch[j]-ch[i] >= 40: rows.append((float(np.min(np.abs(r[i:j+1]))), float(g(ch[i])), float(ch[j]-ch[i])))
            i = j+1
        else: i += 1
    return rows


def one_line(C, lid):
    what, anchors = LINES[lid]
    missing = [a for a in anchors if a not in C.stations]
    if missing: print('  no station in the map for', missing); anchors = [a for a in anchors if a in C.stations]
    nodes = trace(C, anchors); R = dl.Route(C.polyline(nodes)); gg = ground(C, nodes)
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C.polyline(nodes), axis=0), axis=1))]
    g = lambda s: np.interp(s, cum, gg)
    on = []
    for code, st in C.stations.items():
        s, lat = R.frame(st['point'])
        if abs(lat) > (120 if code not in anchors else 600) or not -1 <= s <= R.length+1: continue
        if min(s, R.length-s) <= 1 and code not in anchors: continue
        lay = dl.station_layout(C, R, s)
        on.append(dict(code=st['code'], name=st['name'], ta=st['tags'].get('name:ta', ''), hi=st['tags'].get('name:hi', ''), kind=st['kind'], osm=st['id'], ll=[round(x, 6) for x in st['ll']],
                       km=round(float(g(s))/1000, 3), lateral_m=round(lat), tracks=len(lay['tracks']), running=len([t for t in lay['tracks'] if not t['service']]),
                       platforms=len(lay['platforms']), platform_m=max([p['length_m'] for p in lay['platforms']], default=0)))
    on.sort(key=lambda r: r['km'])
    runs, track_m = track_runs(C, R, g)
    lcs = dl.crossings_on(C, R); distinct = 0; last = -1.0
    for c in lcs:
        if c['km']-last > .025: distinct += 1
        last = c['km']
    curves = curve_rows(R, g)
    speeds = defaultdict(float)
    for a, b in zip(nodes, nodes[1:]):
        w = C.segments.get((min(a, b), max(a, b)))
        if w: speeds[w['tags'].get('maxspeed', 'not tagged')] += math.dist(C.points[a], C.points[b])/1000
    bridges = dl.bridges_on(C, R)
    return dict(id=lid, what=what, anchors=anchors, km=round(float(gg[-1])/1000, 2), plan_scale=round(R.length/float(gg[-1]), 5), track_km=round(track_m/1000/(R.length/float(gg[-1])), 1),
                stations=on, tracks=runs, bridges=dict(count=len(bridges), longest=sorted([dict(km=round(float(g(b['km']*1000))/1000, 2), length_m=b['length_m'], decks=b['decks'], crosses=b['crosses']) for b in bridges], key=lambda b: -b['length_m'])[:14]),
                level_crossings=distinct, curves=dict(under_400=sum(r < 400 for r, *_ in curves), r400_800=sum(400 <= r < 800 for r, *_ in curves), r800_1200=sum(r >= 800 for r, *_ in curves),
                    tightest=[dict(radius_m=round(r), km=round(s/1000, 2), length_m=round(l)) for r, s, l in sorted(curves)[:8]]),
                maxspeed_km={k: round(v, 1) for k, v in sorted(speeds.items())}), R, nodes, g


def survey():
    C = corridor(); out = dict(source=C.d['source'], attribution='Map data (c) OpenStreetMap contributors, ODbL 1.0', lines=[])
    for lid in LINES:
        row, R, nodes, g = one_line(C, lid)
        if lid == 'chord':
            br = []
            for j, firsts, what in BRANCHES:
                s_j = R.frame(C.stations[j]['point'])[0]
                first = next((f for f in firsts if f in C.stations), None)
                path = C.path(C.stations[j]['point'], C.stations[first]['point']) if first else []
                if not path: br.append(dict(junction=j, what=what, error='no mapped path')); continue
                lp = dl.leave_point(C, R, path); s_l = lp['leave_km']*1000
                pt = dl.path_tracks(C, path)
                # the first station on the branch
                B = dl.Route(C.polyline(path)); near = []
                for c, st in C.stations.items():
                    if c == j or c.startswith('?'): continue
                    x, lat = B.frame(st['point'])
                    if abs(lat) < 100 and x > 300 and x < B.length-1 and R.line.distance(__import__('shapely.geometry', fromlist=['Point']).Point(st['point'])) > 60: near.append((x, c, st['name']))
                near.sort()
                f = near[0] if near else (B.length, first, C.stations[first]['name'])
                br.append(dict(junction=j, what=what, leaves_m=round(s_l-s_j), side=lp['side'], angle_deg=lp['angle_deg'], first=f[1], first_name=f[2], first_km=round(f[0]/1000, 2), double_share=pt['double_share']))
            row['branches'] = br
        row['two_lines_apart'] = [dict(from_km=round(float(g(x['from_km']*1000))/1000, 2), to_km=round(float(g(x['to_km']*1000))/1000, 2), this_m=x['route_m'], other_m=x['other_m'], apart_m=x['apart_m'])
                                  for x in dl.splits_on(C, R, dl.stretches(C, R)[0], set(nodes))]
        out['lines'].append(row)
        print(f"\n== {lid}: {row['what']}: {row['km']} km, {len(row['stations'])} stations, {row['track_km']} track km; plan scale {row['plan_scale']}")
        print('   tracks:', '; '.join(f"{t['from_km']}-{t['to_km']}: {t['tracks']}" for t in row['tracks']))
        print('   two tracks apart:', row['two_lines_apart'])
        print('   level crossings', row['level_crossings'], '; bridges', row['bridges']['count'], [(b['km'], b['length_m'], b['decks'], '/'.join(b['crosses'])) for b in row['bridges']['longest'][:8]])
        print('   curves', row['curves']); print('   maxspeed tags', row['maxspeed_km'])
        for s in row['stations']: print(f"   {s['km']:8.2f} {s['code']:5} {s['name'][:34]:34} tracks {s['tracks']:2} ({s['running']} running) platforms {s['platforms']} longest {s['platform_m']}")
        for b in row.get('branches', []): print('   branch', b)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, ensure_ascii=False, indent=1)+'\n', encoding='utf-8')


if __name__ == '__main__':
    setup()
    dict(extract=dl.extract, survey=survey)[sys.argv[1]]()
