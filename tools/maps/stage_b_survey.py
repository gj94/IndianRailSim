"""Stage B survey: Palakkad Jn - Pollachi - Palani - Dindigul (line B) on the mapped track, with
the Podanur line at Pollachi; survey only, nothing built (docs/extension-plan.md, "Stage B").

Reuses tools/maps/dindigul_line.py's survey machinery (its Corridor, Route and track readers)
on its own box and work folder. Reads only the OSM extract and SRTM tiles already on this PC
(KERALA_ROUTE_CACHE); downloads nothing.

  python tools/maps/stage_b_survey.py extract   # railway objects in Stage B's box -> .local/stage_b/rail_extra.json
  python tools/maps/stage_b_survey.py survey    # .local/stage_b/survey.json and a summary
"""
from __future__ import annotations
import json, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dindigul_line as dl
import numpy as np

dl.WORK = dl.ROOT/'.local/stage_b'
# Palakkad Jn and Palakkad Town in the west, Podanur in the north, Dindigul in the east.
dl.BOX = (76.55, 10.20, 78.05, 11.05)
WORK = dl.WORK

# The research's stations (docs/palakkad-nagercoil-extension.md 2.1-2.2): code -> (name, km from PGT).
RESEARCH = {'PGT': ('Palakkad Jn', 0.0), 'PGTN': ('Palakkad Town', 4.0), 'PDGM': ('Pudunagaram', 15.0),
            'VDK': ('Vadakannikapuram', 20.5), 'KLGD': ('Kollengode', 23.0), 'MMDA': ('Muthalamada', 31.0),
            'MXM': ('Minatchipuram', 42.0), 'ANM': ('Anaimalai Road', 49.0), 'POY': ('Pollachi Jn', 57.87),
            'GMGM': ('Gomangalam', 73.50), 'UDT': ('Udumalaipettai', 87.04), 'MVRD': ('Maivadi Road', 96.57),
            'MDKM': ('Madathukulam (H)', 99.78), 'PPTR': ('Pushpattur', 106.89), 'PLNI': ('Palani', 120.77),
            'CHPT': ('Chatrappatti', 136.28), 'ODC': ('Oddanchatram', 146.23), 'API': ('Akkaraippatti', 168.36),
            'DG': ('Dindigul Jn', 179.07)}
ANCHORS = ['PGT', 'POY', 'PLNI', 'DG']   # (Palakkad Town has no station ref in the extract)
# Lines that leave Stage B: (junction, first station(s) along them, what).
BRANCHES = [('POY', ['KNC', 'KINATHUKADAVU', 'PTJ'], 'Podanur line (Coimbatore)'),
            ('PGT', ['PLL', 'PLL0'], 'Palakkad line towards Shoranur (in the game)'),
            ('PGT', ['KJKD', 'CBE', 'PTJ'], 'Palakkad line towards Coimbatore (in the game)'),
            ('DG', ['KUTR', 'EDU'], 'Karur line (line A stub)'),
            ('DG', ['ABI'], 'Line A towards Madurai (in the game with line A)'),
            ('DG', ['VDM', 'TMP'], 'Tiruchchirappalli line (line A, beyond Dindigul)')]


def survey():
    C = dl.Corridor()
    missing = [c for c in ANCHORS if c not in C.stations]
    assert not missing, ('anchors without a station', missing, sorted(C.stations)[:80])
    nodes = []
    for a, b in zip(ANCHORS, ANCHORS[1:]):
        part = C.path(C.stations[a]['point'], C.stations[b]['point'])
        assert part, ('no mapped path', a, b)
        nodes += part if not nodes else part[1:]
    R = dl.Route(C.polyline(nodes))
    out = dict(source=C.d['source'], box=dl.BOX, route=dict(from_='PGT', to='DG', length_m=round(R.length, 1), official_km=179.07, nodes=len(nodes)))
    on = []
    for code, st in C.stations.items():
        s, lat = R.frame(st['point'])
        if abs(lat) > 400 or s < -1 or s > R.length+1: continue
        if s <= 1 and math.dist(st['point'], R.xy(0)) > 400: continue
        if s >= R.length-1 and math.dist(st['point'], R.xy(R.length)) > 400: continue
        row = dict(code=code, name=st['name'], osm=st['id'], kind=st['kind'], km=round(s/1000, 3), lateral_m=round(lat, 1), ll=st['ll'])
        if code in RESEARCH: row['research_km'] = RESEARCH[code][1]; row['diff_km'] = round(row['km']-row['research_km'], 2)
        row.update(dl.station_layout(C, R, s))
        # Tracks across the station: mapped rails crossing a 120 m line square to the route
        # at the station point (running and service), the loops a single line crosses on.
        from shapely.geometry import LineString as _L
        p0 = np.array(R.xy(s)); t_ = np.array(R.xy(min(R.length, s+5.0)))-np.array(R.xy(max(0.0, s-5.0))); t_ = t_/np.linalg.norm(t_)
        cut = _L([p0+np.array([-t_[1], t_[0]])*60, p0-np.array([-t_[1], t_[0]])*60])
        hits = [C.rails[i] for i in C.rail_index.query(cut) if C.rail_lines[i].intersects(cut)]
        row['tracks_across'] = dict(running=len({w['id'] for w in hits if not w['tags'].get('service')}), service=len({w['id'] for w in hits if w['tags'].get('service')}))
        on.append(row)
    on.sort(key=lambda r: r['km'])
    out['stations'] = on
    out['research_not_mapped'] = [dict(code=c, name=v[0], research_km=v[1]) for c, v in RESEARCH.items() if c not in {r['code'] for r in on}]
    runs, raw = dl.stretches(C, R)
    out['tracks'] = runs
    out['track_share'] = {dl.STATE[v]: round(float(np.mean(raw == v)), 3) for v in (1.0, 1.5, 2.0) if np.mean(raw == v) > 0}
    out['bridges'] = len(dl.bridges_on(C, R))
    out['level_crossings'] = len(dl.crossings_on(C, R))
    # Heights: the mapped route's ground from SRTM (the tiles on this PC), every 500 m.
    try:
        dem = dl.LazyElevation((float(R.pts[:, 0].min())-500, float(R.pts[:, 1].min())-500, float(R.pts[:, 0].max())+500, float(R.pts[:, 1].max())+500))
        s_ = np.arange(0.0, R.length, 500.0); pts = np.array([R.xy(x) for x in s_])
        h = np.asarray(dem.sample(pts[:, 0], pts[:, 1]), dtype=float)
        out['ground'] = dict(min_m=round(float(h.min())), max_m=round(float(h.max())), at_max_km=round(float(s_[int(h.argmax())])/1000, 1),
                             steepest_per_km=round(float(np.max(np.abs(np.diff(h))))*2, 1))
    except Exception as e:
        out['ground'] = dict(error=repr(e))
    # SRTM tiles the line's scenery would read: its terrain 11 km either side, its horizon 42 km.
    need = {}
    for reach, why in ((11000.0, 'terrain'), (42000.0, 'horizon')):
        xs = (float(R.pts[:, 0].min())-reach, float(R.pts[:, 0].max())+reach); zs = (float(R.pts[:, 1].min())-reach, float(R.pts[:, 1].max())+reach)
        lons, lats = [], []
        for x in xs:
            for z in zs:
                lo, la = dl.kr.INVERSE.transform(x+dl.kr.ORIGIN[0], dl.kr.ORIGIN[1]-z); lons.append(lo); lats.append(la)
        for lo in range(math.floor(min(lons)), math.floor(max(lons))+1):
            for la in range(math.floor(min(lats)), math.floor(max(lats))+1):
                name = f'N{la:02d}E{lo:03d}.tif'
                if name not in need:
                    f = dl.kr.CACHE/name
                    need[name] = dict(for_=why, on_this_pc=f.exists(), mb=round(f.stat().st_size/1048576, 1) if f.exists() else None)
    out['srtm'] = need
    branches = []
    for junction, targets, what in BRANCHES:
        st = C.stations.get(junction)
        target = next((t for t in targets if t in C.stations), None)
        if st is None or target is None:
            branches.append(dict(junction=junction, what=what, error='no station ' + '/'.join(targets))); continue
        part = C.path(st['point'], C.stations[target]['point'])
        if not part:
            branches.append(dict(junction=junction, what=what, to=target, error='no mapped path')); continue
        s_j = R.frame(st['point'])[0]
        row = dict(junction=junction, what=what, to=target, to_name=C.stations[target]['name'])
        row.update(dl.leave_point(C, R, part)); row['leave_from_station_m'] = round(row['leave_km']*1000-s_j)
        row.update(dl.path_tracks(C, part))
        # Which way the branch leaves the junction: along the route towards rising km or falling.
        first = C.points[part[min(len(part)-1, 12)]]
        row['first_100m_heads'] = 'route +' if R.frame(first)[0] > s_j else 'route -'
        branches.append(row)
    out['branches'] = branches
    dl.kr.write_json(WORK/'survey.json', out)
    print('route PGT-DG', round(R.length/1000, 2), 'km (official 179.07);', len(on), 'stations;', out['track_share'], '; bridges', out['bridges'], '; level crossings', out['level_crossings'])
    for r in on: print(' ', r['code'], r['name'], r['km'], r.get('diff_km', ''), r['tracks_across'], len(r.get('platforms', [])))
    print('not mapped:', out['research_not_mapped'])
    for b in branches: print(' branch', json.dumps(b)[:400])
    print('ground', out['ground'])
    print('srtm', json.dumps(need))


if __name__ == '__main__':
    WORK.mkdir(parents=True, exist_ok=True)
    {'extract': dl.extract, 'survey': survey}[sys.argv[1]]()
