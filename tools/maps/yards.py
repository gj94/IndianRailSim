"""Yards entered by a shunting move that reverses in a headshunt (docs/yards.md):
Ernakulam Junction's coaching yard and Shoranur Junction's yard roads.

Reads the mapped track (.local/rest/rails.json, OpenStreetMap 1 October 2026) and
writes data/routes/kerala_coast/yards/<code>.json, which the layout builds with the
station's override (sim/layouts/kerala_coast.gd `_shunt_yard`).

    python -I tools/maps/yards.py plan      # writes both files, prints the measurements

(`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`.)

What the files hold: `applies_with` / `with` (the switches), `station_fields` (merged
into the station's operations entry: Ernakulam's ladder spans and the tandem turnout
at PF5/PF6's south end, the south stabling fan's side), `drop_roads` (Shoranur's
unconnected storage roads, replaced by the yard), `cuts` (turnouts put into running
edges), `nodes` ([x, y, z, s, lateral]), `edges` (a = far end, b = near end; `road`
a stabling road, `neck` the headshunt), `clearance` (fouling distance of the yard's
turnouts), `exit_offset`, `stock` and `measured` (what the tests pin).
"""
from __future__ import annotations
import argparse, json, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import branch_common as bc
from branch_common import COAST
import numpy as np
from shapely.geometry import LineString, Point

OUT = COAST/'yards'
STEP = 5.0


def smooth(t):
    t = min(1.0, max(0.0, t))
    return t*t*(3-2*t)


def way(data, wid):
    return next(w for w in data['ways'] if w['id'] == wid)


def frame_points(ax, pts):
    return [ax.frame(p) for p in pts]


class Yard:
    def __init__(self, ax, base_s=0.0):
        self.ax = ax; self.base = base_s
        self.nodes = {}; self.edges = []

    def xyz(self, s, lat):
        p = self.ax.point(s, lat)
        return [round(float(p[0]), 3), round(self.ax.height(s), 3), round(float(p[1]), 3)]

    def node(self, name, s, lat):
        self.nodes[name] = self.xyz(s, lat)+[round(s, 3), round(lat, 3)]

    def edge(self, eid, a, b, profile, kmh, **extra):
        """`profile`: [(s, lateral)] from a to b on the station's axis, ends included."""
        pts = [self.xyz(s, lat) for s, lat in profile]
        length = sum(math.dist(pts[i], pts[i+1]) for i in range(len(pts)-1))
        e = dict(id=eid, a=a, b=b, points=pts, kmh=kmh, length_m=round(length, 1))
        e.update(extra); self.edges.append(e)
        return length


def run(s0, s1, lateral, step=STEP):
    """[(s, lateral(s))] from s0 to s1 (either way), `lateral` a function of s."""
    n = max(1, int(round(abs(s1-s0)/step)))
    return [(s0+(s1-s0)*i/n, lateral(s0+(s1-s0)*i/n)) for i in range(n+1)]


def mapped_lateral(ax, pts, shift=0.0):
    """Lateral of a mapped polyline as a function of chainage (interpolated)."""
    fr = sorted((s, l+shift) for s, l in frame_points(ax, bc.resample(pts, 5.0)))
    ss = np.array([f[0] for f in fr]); ll = np.array([f[1] for f in fr])
    return lambda s: float(np.interp(s, ss, ll)), float(ss[0]), float(ss[-1])


def deviation(ax, profile, pts, shift=0.0):
    """Largest distance of a profile from a mapped polyline (moved sideways by `shift`)."""
    line = LineString([tuple(ax.point(s, l+shift)) for s, l in frame_points(ax, bc.resample(pts, 5.0))])
    return max(line.distance(Point(tuple(ax.point(s, l)))) for s, l in profile)


def ernakulam(data):
    line = bc.load(COAST/'lines/ernakulam_chord.json')
    ax, _, _ = bc.coast_axis(line['coast_north'])
    ax = ax.local(-1500.0, 4000.0)
    o = bc.load(COAST/'station_overrides/ERS.json')
    node_s = 744.044
    fan = 792.0
    lat = {int(r['road']): float(r['offset']) for r in o['roads']}
    # The east side's ladder at the pitch of the mapped yard line (1 in 8.5 turnouts;
    # R 190 m S-curves): PF5 and PF6 then begin 288 m and end 1,200 m from the axis
    # origin (mapped: the yard line's north links +278/+338, its south joints
    # +980..+1,135). The builder's standard pitch (1 in 13, R 250) put them at
    # +445 and +1,043 and left no room for the pit lines between PF5 and PF6.
    spans = [138.0, 72.0, 126.0]
    lu2 = node_s-fan+sum(spans); ru2 = node_s+fan-sum(spans)
    stub = 20.0; t_lat = lat[6]-0.8
    t_s = ru2-stub
    y = Yard(ax)
    # PF6's road (the builder's P7): from LU2 to the tandem node T, bowing to its lateral.
    # LU2 is a node of the mapped north throat (station_overrides/ERS.json `throat`), on
    # the yard line where it still runs across towards PF5: the road leaves along it
    # (kerala_coast.gd _throat_road: a cubic over `reach` from the node's lateral and slope).
    lu2_s, lu2_lat, lu2_slope = o['switch_fields']['ernakulam_chord']['throat']['nodes']['ERS_LU2']
    assert abs(lu2_s-lu2) < .01, 'PF5/PF6 fork where the ladder spans put it'
    reach = 195.0
    if lu2_slope*(lat[7]-lu2_lat) > 0 and abs(lu2_slope)*reach > 2.7*abs(lat[7]-lu2_lat): reach = max(40.0, 2.7*abs(lat[7]-lu2_lat)/abs(lu2_slope))
    def p7(s):
        if s < (lu2+t_s)*.5:
            u = min(1.0, (s-lu2)/reach)
            return lu2_lat+(lat[7]-lu2_lat)*smooth(u)+reach*lu2_slope*(u**3-2*u*u+u)
        return lat[7]+(t_lat-lat[7])*smooth((s-(t_s-195.0))/195.0)
    gap = 4.3
    a_lat = lat[6]-gap; b_lat = a_lat-5.3
    def clear_from(target, lo, hi, rising):
        """First chainage in lo..hi (scanning from lo) where P7 is at or beyond `target`."""
        n = int(abs(hi-lo)/.5)
        for i in range(n+1):
            s = lo+(hi-lo)*i/n
            if p7(s) <= target: return s
        raise SystemExit('no room')
    a_n = math.ceil(clear_from(a_lat-gap, lu2, node_s, True))+2.0
    a_s = math.floor(clear_from(a_lat-gap, t_s, node_s, False))-2.0
    b_n = math.ceil(clear_from(b_lat-gap, lu2, node_s, True))+2.0
    b_s = math.floor(clear_from(b_lat-gap, t_s, node_s, False))-2.0
    y.node('G1', a_s, a_lat)
    y.node('A0', a_n, a_lat)
    y.node('B0', b_n, b_lat)
    # The lead from the tandem turnout to the pit lines' turnout, midway between PF5 and PF6.
    # (2.5 m points: tools/track_kinks.gd reads the turn at each point.)
    lead = run(a_s, t_s, lambda s: (lat[6]+p7(s))*.5 if s < t_s-.01 else t_lat, 2.5)
    lead[0] = (a_s, a_lat)
    # ease the first 25 m from pit A's lateral onto the bisector, and the last 40 m onto
    # the tandem node, which the lead runs into along the axis (no corner at either end)
    lead = [(s, a_lat+(l-a_lat)*smooth((s-a_s)/25.0)) for s, l in lead]
    lead = [(s, l+(t_lat-l)*smooth((s-(t_s-40.0))/40.0)) for s, l in lead]
    lead[-1] = (t_s, t_lat)
    y.edge('LEAD', 'G1', '@ERS_RT', lead, 25)
    pit_a = run(a_n, a_s, lambda s: a_lat)
    la = y.edge('ROAD_1', 'A0', 'G1', pit_a, 15, road=True, osm_way=640552570)
    conn = 46.0
    pit_b = run(b_n, a_s-conn, lambda s: b_lat)+run(a_s-conn, a_s, lambda s: b_lat+(a_lat-b_lat)*smooth((s-(a_s-conn))/conn), 2.5)[1:]
    lb = y.edge('ROAD_2', 'B0', 'G1', pit_b, 15, road=True, osm_way=285881579)
    # The headshunt: the mapped yard line's dead-ended south end (640487681 beyond its
    # last turnout: 4.5 m east of the Alappuzha line, 555 m), hung off the east side's
    # lead where the game's fan stands (331 m south of the mapped one).
    ru = node_s+fan
    nj = ru+20.0
    lead_u = lambda s: lat[2]*(1-smooth((s-ru)/200.0))
    neck_lat = -4.5
    hold = ru+114.0; eased = ru+314.0; end = nj+645.0
    # The neck leaves the lead along it (the lead is easing across there: no corner at NJ).
    lead_slope = (lead_u(nj+.01)-lead_u(nj-.01))/.02
    def neck(s):
        if s <= hold:
            u = min(1.0, (s-nj)/40.0)
            return lead_u(nj)+(lat[2]-lead_u(nj))*smooth(u)+40.0*lead_slope*(u**3-2*u*u+u)
        return lat[2]+(neck_lat-lat[2])*smooth((s-hold)/(eased-hold))
    y.node('NE', end, neck_lat)
    ln = y.edge('NECK', 'NJ', 'NE', run(nj, end, neck), 25, neck=True, osm_way=640487681)
    w681 = way(data, 640487681)['points']
    mapped_neck = [p for p in w681 if ax.frame(p)[0] > 1290.0]
    measured = dict(
        pit_a=dict(length=round(la, 1), osm_way=640552570, mapped_length=round(LineString(way(data, 640552570)['points']).length, 1),
                   from_s=a_n, to_s=a_s, lateral=a_lat,
                   off_mapped_m=round(deviation(ax, [(s, l) for s, l in pit_a if s <= 800.0], way(data, 640552570)['points']), 2)),
        pit_b=dict(length=round(lb, 1), osm_way=285881579, mapped_length=round(LineString(way(data, 285881579)['points']).length, 1),
                   from_s=b_n, to_s=a_s, lateral=b_lat,
                   off_mapped_m=round(deviation(ax, [(s, l) for s, l in pit_b if 520.0 <= s <= 800.0], way(data, 285881579)['points']), 2)),
        neck=dict(length=round(ln, 1), osm_way=640487681, mapped_clear_length=round(LineString(mapped_neck).length, 1),
                  mapped_end_s=round(ax.frame(w681[-1])[0], 1), mapped_lateral=round(float(np.median([ax.frame(p)[1] for p in mapped_neck])), 2),
                  from_s=nj, to_s=end, lateral=neck_lat),
        ladder=dict(spans=spans, lu2=round(lu2, 1), ru2=round(ru2, 1), tandem_s=round(t_s, 1)))
    return dict(
        code='ERS', group='CY', name='Ernakulam Jn coaching yard', applies_with=['ernakulam_chord'],
        source='southern-zone-261001.osm.pbf', stock='hauled',
        station_fields=dict(ladder_spans=dict(U=spans), tandem=dict(end='R', lane='U', stub=stub, lateral=t_lat, node='ERS_RT', edge='ERS_TANDEM_R'),
                            line_depot_side=1.0),
        cuts=[dict(edge='ERS_RLEAD_U', s=nj, node='NJ', piece='ERS_RLEAD_U_N')],
        nodes=y.nodes, edges=y.edges,
        clearance={'NJ': 55.0, 'G1': 45.0, '@ERS_RT': 100.0}, exit_offset=51.0, neck_exit_offset=61.0,
        measured=measured,
        notes=['Pit line 640552570 (road 1) and the pit spine 285881579 (road 2) between PF5 and PF6, at 4.3 and 9.6 m from PF5\'s road; dead ends at the north (the mapped ones run on to the yard line and the north stubs).',
               'The headshunt is the mapped yard line\'s south end, 4.5 m east of the Alappuzha line, begun at the game\'s east-side fan.'])


def shoranur(data):
    ax, _, _ = bc.coast_axis(None)
    s0 = -106033.011
    ax = ax.local(s0-2500.0, s0+2500.0)
    shift = -5.8  # the station's roads stand 5.8 m north of the mapped ones (station_overrides/SRR.json)
    y = Yard(ax)
    ru = s0+440.0
    # The Up side's lead (station_overrides/SRR.json `lead_profiles`, tools/maps/shoranur_ends.py)
    # runs 5.3 m south of the Down side's to the headshunt's mapped turnout, 599 m out
    # (node 571782457), then onto the Thrissur leg; the yard's lead leaves it 12 m from the fan.
    yj = ru+12.0; nj = s0+599.0
    up_side = 5.3
    # The east headshunt (635768031 and 827738580, 93 + 502 m, beside the Thrissur leg): from
    # its mapped turnout, 5.6 m beside the leg, then on its mapped track from 745 m.
    w580 = way(data, 827738580)['points'][::-1]
    m580, lo580, hi580 = mapped_lateral(ax, w580)
    side = 5.6; join = s0+745.0
    def neck(s):
        if s <= s0+700.0: return up_side+(side-up_side)*smooth((s-nj)/60.0)
        if s <= join: return side+(m580(join)-side)*smooth((s-(s0+700.0))/45.0)
        return m580(s)
    end = hi580
    y.node('NE', end, m580(end))
    prof = run(nj, end, neck)
    ln = y.edge('NECK', 'NJ', 'NE', prof, 25, neck=True, osm_way=827738580)
    # The yard roads south of the Up main, on their mapped lines (moved with the station).
    def road(wid, east, west):
        f, lo, hi = mapped_lateral(ax, way(data, wid)['points'], shift)
        return f, s0+east, s0+west
    m1, e1, w1 = road(373560594, 262.0, -270.0)
    m2, e2, w2 = road(514576191, 182.0, -245.0)
    m3, e3, w3 = road(514576201, 100.0, -250.0)
    # The game's PF7 road stands at one lateral (17.8) where the mapped one wanders
    # (17.6..22.4): each yard road keeps 4.5 m from the road before it.
    pf7 = 17.8; apart = 4.5
    f1 = lambda s: max(m1(s), pf7+apart)
    f2 = lambda s: max(m2(s), f1(s)+apart)
    f3 = lambda s: max(m3(s), f2(s)+apart)
    y.node('G1', e1, f1(e1)); y.node('G2', e2, f2(e2))
    y.node('R1', w1, f1(w1)); y.node('R2', w2, f2(w2)); y.node('R3', w3, f3(w3))
    y.edge('LEAD', 'G1', 'YJ', run(e1, yj, lambda s: f1(e1)*(1-smooth((s-e1)/(yj-e1)))), 25)
    y.edge('LADDER', 'G2', 'G1', run(e2, e1, lambda s: f2(e2)+(f1(e1)-f2(e2))*smooth((s-e2)/(e1-e2))), 15)
    p1 = run(w1, e1, f1); l1 = y.edge('ROAD_1', 'R1', 'G1', p1, 15, road=True, osm_way=373560594)
    p2 = run(w2, e2, f2); l2 = y.edge('ROAD_2', 'R2', 'G2', p2, 15, road=True, osm_way=514576191)
    p3 = run(w3, e3, f3)+run(e3, e2, lambda s: f3(e3)+(f2(e2)-f3(e3))*smooth((s-e3)/(e2-e3)))[1:]
    l3 = y.edge('ROAD_3', 'R3', 'G2', p3, 15, road=True, osm_way=514576201)
    def meas(length, wid, prof, sh):
        return dict(length=round(length, 1), osm_way=wid, mapped_length=round(LineString(way(data, wid)['points']).length, 1),
                    off_mapped_m=round(deviation(ax, prof, way(data, wid)['points'], sh), 2))
    measured = dict(
        road_1=meas(l1, 373560594, p1, shift), road_2=meas(l2, 514576191, p2, shift),
        road_3=meas(l3, 514576201, [q for q in p3 if q[0] <= e3], shift),
        neck=dict(length=round(ln, 1), osm_way=827738580, mapped_length=round(LineString(w580).length, 1),
                  mapped_from=round(lo580-s0, 1), mapped_end=round(hi580-s0, 1),
                  off_mapped_m=round(deviation(ax, [q for q in prof if q[0] >= join], w580), 2)),
        shift=shift, yj=round(yj-s0, 1), nj=round(nj-s0, 1))
    return dict(
        code='SRR', group='SY', name='Shoranur Jn yard', applies_with=['palakkad_line'],
        source='southern-zone-261001.osm.pbf', stock='any',
        drop_roads=[9, 10, 11, 12],
        cuts=[dict(edge='SRR_RLEAD_U', s=nj, node='NJ', piece='SRR_RLEAD_U_W'),
              dict(edge='SRR_RLEAD_U_W', s=yj, node='YJ', piece='SRR_RLEAD_U_F')],
        nodes=y.nodes, edges=y.edges,
        clearance={'NJ': 65.0, 'YJ': 65.0, 'G1': 45.0, 'G2': 45.0}, exit_offset=51.0, neck_exit_offset=71.0,
        measured=measured,
        notes=['Yard roads 373560594, 514576191 and 514576201 south of the Up main, entered from the east as the mapped ones are from their east ends; their west ends (on the Up main at the west throat) are not connected.',
               'The east headshunt (635768031, 827738580) beside the Thrissur leg at its mapped place, from its mapped turnout on the feed of the Up side, 599 m from the station.'])


def plan():
    data = bc.load(bc.RAILS)
    OUT.mkdir(exist_ok=True)
    for spec in (ernakulam(data), shoranur(data)):
        path = OUT/(spec['code']+'.json')
        path.write_text(json.dumps(spec, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
        print(path.name, json.dumps(spec['measured'], indent=1))
        for e in spec['edges']:
            print('  ', e['id'], e['a'], '->', e['b'], e['length_m'], 'm', 'road' if e.get('road') else ('neck' if e.get('neck') else ''))


if __name__ == '__main__':
    p = argparse.ArgumentParser(); p.add_argument('step', choices=['plan'])
    plan()
