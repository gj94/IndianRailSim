"""Shoranur Junction's two ends as mapped (docs/shoranur-junction.md, "The ends as mapped"):
the Nilambur branch as its own track from the platform 1 road, and the east end with the
Thrissur and Palakkad legs each fed from its own side of the yard.

Reads the mapped track (.local/rest/rails.json, OpenStreetMap 1 October 2026) and patches,
in place and repeatably:

  data/routes/kerala_coast/station_overrides/SRR.json   `switch_fields` (road ends, the east
                                                        leads' profiles, the single line's node)
  data/routes/kerala_coast/lines/nilambur.json          the first 430 m of the alignment on the
                                                        mapped branch, the junction, `links`
  data/routes/kerala_coast/lines/palakkad.json          the junction (on the Down side's lead),
                                                        `links` (the north feed, two crossovers)

    python -I tools/maps/shoranur_ends.py plan      # writes, prints the measurements
    python -I tools/maps/shoranur_ends.py check     # the same figures, nothing written

(`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`.) Then
`python -I tools/maps/yards.py plan` (the yard's turnouts stand on the Up side's lead).

Positions are metres from the station node along the coast axis (east +) and the game's
lateral (+ south). The station's roads stand 5.8 m north of the mapped ones
(station_overrides/SRR.json), east of +560 m and west of -750 m the game is on the map.
"""
from __future__ import annotations
import argparse, json, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import branch_common as bc
from branch_common import COAST
import numpy as np

S0 = -106033.011          # Shoranur's station point on the coast axis
OVERRIDE = COAST/'station_overrides/SRR.json'
NILAMBUR = COAST/'lines/nilambur.json'
PALAKKAD = COAST/'lines/palakkad.json'

# ------------------------------------------------------------------ the game's yard (builder)
D, U = -5.3, 0.0           # the mains
R4, R6, R8 = -17.8, -23.1, -54.8
FAN_L = -782.5
LD1 = FAN_L+162.5+100.0    # the Down side's outer ladder node at the west end (-520)
FAN_R = 440.0              # with the Palakkad line
RD0 = FAN_R-162.5          # road 4's east end
RD1 = RD0-100.0            # road 6's east end
PJ = FAN_R+143.792         # the Palakkad turnout: 14 m before the mapped split (docs/track-kinks.md)
TJ = 688.0                 # where the Up main's continuation meets the Thrissur leg (node 5996987799)
NECK = 599.0               # the headshunt's turnout on the Up side's feed (node 571782457)
SPACING = 5.3

# ------------------------------------------------------------------ what this lays
NB = -325.0                # platform 1 road's west end: the branch runs on, the ladder's link leaves
BJ = FAN_L-12.5            # the Down main's turnout for the link onto the branch (635768024)
BK_SPAN = 185.0            # that link's length (1 in 13 for 13.6 m)
ON_MAP_W = -790.0          # west of here (less the 100 m blend) the branch's own track is on the mapped one
FB = 212.0                 # platform 1 road's east end (platform 1's mapped end)
XF = [460.0, 560.0]        # crossover Down side -> north feed (635768016)
XU = [470.0, 570.0]        # crossover Up side -> Down side (635768018)
FEED_GAP = -8.4            # the north feed beside the Palakkad leg where that axis begins
PN = 131.8                 # the feed meets the leg (node 5996987806), m along the Palakkad axis
RELAY = 430.0              # metres of the Nilambur alignment re-laid on the mapped branch


def smooth(t):
    t = min(1.0, max(0.0, t)); return t*t*(3-2*t)


def smoother(t):
    t = min(1.0, max(0.0, t)); return t*t*t*(t*(6*t-15)+10)


def way(data, wid):
    return next(w for w in data['ways'] if w['id'] == wid)


def gaussian(ss, ys, sigma):
    ss = np.asarray(ss); ys = np.asarray(ys); out = []
    for s in ss:
        w = np.exp(-.5*((ss-s)/sigma)**2); out.append(float((w*ys).sum()/w.sum()))
    return np.array(out)


def down_lead(s):
    """The Down side's lead: from the fan onto the mapped Down main's line by the turnout."""
    return D+(0.0-D)*smoother((s-FAN_R)/(PJ-FAN_R))


def up_lead(s):
    """The Up side's lead: beside the Down side's, then onto the Thrissur leg at TJ."""
    if s <= NECK: return down_lead(s)+SPACING
    return SPACING*(1.0-smoother((s-NECK)/(TJ-NECK)))


def knots(f, lo, hi, step):
    n = max(1, int(math.ceil((hi-lo)/step-1e-9)))
    return [[round(lo+(hi-lo)*i/n, 3), round(f(lo+(hi-lo)*i/n), 4)] for i in range(n+1)]


def plan(write):
    data = bc.load(bc.RAILS)
    ax, _, _ = bc.coast_axis(); ax = ax.local(S0-5000.0, S0+3500.0)
    nil = bc.load(NILAMBUR); pal = bc.load(PALAKKAD); over = bc.load(OVERRIDE)
    report = {}

    # ---------------------------------------------------------------- the mapped branch
    fr = sorted((s-S0, l) for s, l in (ax.frame(p) for p in bc.resample(way(data, 57373433)['points'], 5.0)) if -2600.0 < s-S0 < -500.0)
    bs = np.array([f[0] for f in fr]); bl = gaussian(bs, [f[1] for f in fr], 40.0)
    mapped = lambda s: float(np.interp(s, bs, bl))

    # The Nilambur alignment: its first RELAY metres on the mapped branch (they eased out from
    # the old junction 10.6 m beside the Down line), each point kept at its own chainage.
    old = [ax.frame((p[0], p[2])) for p in nil['alignment'][:140]]
    # (Once: a file already re-laid is left as it is, so that the step is repeatable.)
    moved = float(nil.get('relaid_start', {}).get('moved_up_to_m', 0.0)); count = int(nil.get('relaid_start', {}).get('points', 0))
    for i, (s, lat) in enumerate(old):
        c = float(nil['chainage'][i])
        if c > RELAY or nil.get('relaid_start'): break
        weight = 1.0-smooth((c-(RELAY-80.0))/80.0)
        new = lat+(mapped(s-S0)-lat)*weight
        p = ax.point(s, new)
        moved = max(moved, abs(new-lat)); count += 1
        nil['alignment'][i] = [round(float(p[0]), 3), nil['alignment'][i][1], round(float(p[1]), 3)]
    start_s, start_lat = ax.frame((nil['alignment'][0][0], nil['alignment'][0][2]))
    report['nilambur_alignment'] = dict(points=count, moved_up_to_m=round(moved, 2), start_from_srr=round(start_s-S0, 1), start_lateral=round(start_lat, 2),
                                        mapped_lateral_there=round(mapped(start_s-S0), 2))

    # The branch's own track from the platform 1 road (NB) to the line's first point: north of
    # the Down side's ladder (the game's west throat is 330 m longer than the real one), on the
    # mapped track from ON_MAP_W.
    def lead(s):
        if s >= ON_MAP_W: return R8+(mapped(ON_MAP_W)-R8)*smoother((NB-s)/(NB-ON_MAP_W))
        return mapped(s)
    first = start_s-S0
    prof = [[round(S0+first, 3), round(start_lat, 4)]]+[[round(S0+s, 3), round(lead(s), 4)] for s in np.arange(math.ceil(first/25.0)*25.0+25.0, NB-1.0, 25.0)]+[[round(S0+NB, 3), R8]]
    # The ease into the mapped track is blended over 100 m either side of ON_MAP_W.
    for k in prof:
        s = k[0]-S0
        if ON_MAP_W-100.0 < s < ON_MAP_W+100.0 and 0 < prof.index(k) < len(prof)-1:
            w = smooth((s-(ON_MAP_W-100.0))/200.0)
            k[1] = round(mapped(s)*(1-w)+(R8+(mapped(ON_MAP_W)-R8)*smoother((NB-s)/(NB-ON_MAP_W)))*w, 4)
    bk = BJ-BK_SPAN
    off_map = max(abs(k[1]-mapped(k[0]-S0)) for k in prof if k[0]-S0 <= ON_MAP_W-100.0)
    ladder = lambda s: (D+(R4-D)*smooth((s-FAN_L)/162.5)) if s < FAN_L+162.5 else (R4+(R6-R4)*smooth((s-FAN_L-162.5)/100.0))
    clear = min(ladder(k[0]-S0)-k[1] for k in prof if FAN_L <= k[0]-S0 <= LD1)
    report['branch_track'] = dict(from_srr=[NB, round(first, 1)], length_about=round(NB-first, 0), on_mapped_track_from=ON_MAP_W-100.0,
                                  off_mapped_m_there=round(off_map, 2), clear_of_the_ladder_m=round(clear, 1),
                                  link_from_down_main=[BJ, bk], lateral_at_link=round(lead(bk), 2))
    nil['junctions'] = [dict(end='start', station='SRR', anchor='road', node='SRR_NB', throat='L', lane='D', tag='B', single=True,
                             other_s=round(start_s, 3), other_lateral=round(start_lat, 3), heading=-1, lead_kmh=65.0, profile=prof,
                             osm_way=57373433,
                             note='The branch is the platform 1 road\'s own track (OSM 57373433): from that road\'s west end (SRR_NB) it runs on west, north of the Down side\'s ladder, '
                                  'onto the mapped track %.0f m from the station, and beside the Kozhikode line to this axis\' first point. It touches no Kozhikode running line; '
                                  'the Down side\'s roads reach it by the link SRR_BLINK (OSM 635768024).' % -(ON_MAP_W-100.0))]
    nil['links'] = [
        dict(cut='SRR_BLEAD', s=round(S0+bk, 3), node='SRR_BK', piece='SRR_BLEAD_W'),
        dict(cut='SRR_XLD0', s=round(S0+BJ, 3), node='SRR_BJ', piece='SRR_XLD0_W'),
        dict(edge='SRR_BLINK', a='SRR_BK', b='SRR_BJ', kmh=30.0, osm_way=635768024),
        {'switch': 'SRR_BK', 'normal': 'SRR_BLEAD', 'reverse': 'SRR_BLINK'}]
    nil['reconstruction'] = dict(nil.get('reconstruction', {}), junction_link_m=0.0,
                                 note='The line begins on the mapped branch beside the Kozhikode line, 1,225 m west of Shoranur (tools/maps/shoranur_ends.py re-laid its first %d m there; '
                                      'they eased out from a junction on the Down line). 40 m Gaussian plan smoothing; SRTM-derived grade-limited rail profile (coast heights where it runs '
                                      'beside the coast line). Not surveyed.' % RELAY)
    nil['relaid_start'] = dict(metres=RELAY, points=count, moved_up_to_m=round(moved, 2), tool='tools/maps/shoranur_ends.py')

    # ---------------------------------------------------------------- the east end
    j = pal['junctions'][0]
    j.update(anchor='lead', lane='D', stem=round(PJ-FAN_R, 3))
    j['note'] = ('Mapped: the Palakkad leg (OSM 1180723011) leaves the Down main at the east split (node 5996298187) and is single from where the north roads\' feed '
                 '(1316519436) joins it, 738 m from the station (node 5996987806); it runs single (827738579, crossover 635768007) to the east junction E (node 5996297904, '
                 'A cabin). Game: the turnout stands in the Down side\'s lead (14 m before the mapped split, docs/track-kinks.md), a lead runs to this axis\' start 40 m along '
                 'the leg, and the leg is single from SRR_PN, %.0f m along this axis, where the north feed joins.' % PN)
    # Where the feed runs beside the leg at the Palakkad axis' first point, in the coast frame.
    a0 = np.array([pal['alignment'][0][0], pal['alignment'][0][2]]); a1 = np.array([pal['alignment'][1][0], pal['alignment'][1][2]])
    d = (a1-a0)/np.linalg.norm(a1-a0); q = a0+np.array([-d[1], d[0]])*FEED_GAP
    qs, ql = ax.frame(q)
    t = ax.tangent(qs); slope = float(np.dot(d, np.array([-t[1], t[0]]))/np.dot(d, t))
    qs -= S0
    f0 = XF[1]; y0 = down_lead(f0)-SPACING; m0 = (down_lead(f0+.01)-down_lead(f0-.01))/.02
    h = qs-f0
    def feed(s):
        if s <= f0: return down_lead(s)-SPACING
        u = (s-f0)/h
        return (2*u**3-3*u*u+1)*y0+(u**3-2*u*u+u)*h*m0+(-2*u**3+3*u*u)*ql+(u**3-u*u)*h*slope
    curv = max(abs((feed(s+1)-2*feed(s)+feed(s-1))) for s in np.arange(f0+1, qs-1, 1.0))
    feed_prof = knots(feed, FAN_R, f0, 12.0)+knots(feed, f0, qs, 8.0)[1:]
    feed_prof = [[round(S0+k[0], 3), k[1]] for k in feed_prof]
    six = lambda s: R6 if s <= RD0 else (R4+(D-R4)*smooth((s-RD0)/162.5))-SPACING
    six_prof = [[round(S0+k[0], 3), k[1]] for k in knots(six, RD1, RD0, 25.0)+knots(six, RD0, FAN_R, 12.5)[1:]]
    w1436 = sorted((s-S0, l) for s, l in (ax.frame(p) for p in bc.resample(way(data, 1316519429)['points']+way(data, 1316519436)['points'], 5.0)))
    off_feed = max(abs(feed(s)-l) for s, l in w1436 if f0+20.0 <= s <= qs)
    report['east'] = dict(palakkad_turnout=round(PJ, 1), thrissur_junction=TJ, feed_beside_leg_at=[round(qs, 1), round(ql, 2)], feed_slope_there=round(slope, 3),
                          feed_sharpest_radius_m=round(1.0/max(curv, 1e-9)), feed_off_mapped_m=round(off_feed, 2), feed_joins_leg_m_along_palakkad_axis=PN,
                          crossover_down_to_feed=XF, crossover_up_to_down=XU)
    pax = bc.Axis(pal['alignment'][:200], pal['chainage'][:200])
    beside = sorted(pax.frame(p) for p in bc.resample(way(data, 1316519436)['points'], 5.0))
    beside = [f for f in beside if f[0] > 20.0]
    feed_e = [[0.0, FEED_GAP]]+[[s, round(float(np.interp(s, [f[0] for f in beside], [f[1] for f in beside])), 3)] for s in (30.0, 55.0, 75.0, 92.0, 106.0, 118.0)]+[[PN, 0.0]]
    pal['links'] = [
        # crossover Down side -> north feed (635768016) and Up side -> Down side (635768018)
        dict(cut='SRR_PSTEM', s=round(S0+XF[0], 3), node='SRR_RFD', piece='SRR_PSTEM_W'),
        dict(cut='SRR_PSTEM', s=round(S0+XU[1], 3), node='SRR_RXD', piece='SRR_PSTEM_M'),
        dict(cut='SRR_RLEAD_U_W', s=round(S0+XU[0], 3), node='SRR_RXU', piece='SRR_RLEAD_U_X'),
        dict(crossover='SRR_XOVER_R0', a='SRR_RXU', b='SRR_RXD', kmh=30.0, osm_way=635768018),
        # the north feed: platform 1 road and road 6 to the Palakkad leg (635768011, 1316519429, 1316519436)
        dict(place='SRR_FN', s=round(S0+FAN_R, 3), lateral=round(D-SPACING, 3)),
        dict(place='SRR_FQ', slot=2, s=0.0, lateral=FEED_GAP, alias=dict(slot=0, s=round(S0+qs, 3), lateral=round(ql, 3))),
        dict(edge='SRR_FLEAD_8', a='SRR_FB', b='SRR_FN', kmh=40.0, osm_way=57373433),
        dict(edge='SRR_FLEAD_6', a='SRR_RD1', b='SRR_FN', kmh=40.0, profile=six_prof, osm_way=48504974),
        {'edge': 'SRR_FEED', 'a': 'SRR_FN', 'b': 'SRR_FQ', 'kmh': 60.0, 'profile': feed_prof, 'free': ['SRR_FQ'], 'class': 'running', 'osm_ways': [1316519429, 1316519436]},
        dict(cut='SRR_FEED', s=round(S0+XF[1], 3), node='SRR_FX', piece='SRR_FEED_W'),
        dict(crossover='SRR_XOVER_R1', a='SRR_RFD', b='SRR_FX', kmh=30.0, osm_way=635768016),
        dict(cut='SRR_SRRA_M0_C0', slot=2, s=PN, node='SRR_PN', piece='SRR_PLINK'),
        # beside the leg and into it as the mapped feed runs (lateral on the Palakkad axis)
        dict(edge='SRR_FEED_E', a='SRR_FQ', b='SRR_PN', kmh=60.0, slot=2, profile=feed_e, osm_way=1316519436)]

    # ---------------------------------------------------------------- the station's override
    fields = over['switch_fields']
    fields['nilambur_line'] = dict(
        road_ends_L={'8': dict(node='SRR_NB', s=NB, link='SRR_LADDER_LD8', clearance=65.0, signal=80.0, platform=75.0)},
        # A rake that ends on platform 1 road from Nilambur faces east, where that road leads
        # only to the Palakkad leg: it changes ends and stables in the west fan.
        turn_depots={'8': ['LD']},
        why='The Nilambur branch is the platform 1 road\'s own track (OSM 57373433): the road ends on its own turnout %.0f m west of the station, the branch runs straight on and the '
            'ladder\'s link (the mapped 1316519430, for trains of the Kozhikode line) leaves it there.' % -NB)
    p = fields['palakkad_line']
    p.update(single_lead_R=TJ-FAN_R,
             road_ends_R={'8': dict(node='SRR_FB', s=FB, signal=20.0, platform=25.0)},
             lead_profiles=dict(RD=knots(down_lead, FAN_R, PJ, 12.0)+[[round((PJ+TJ)/2, 3), 0.0], [TJ, 0.0]],
                                RU=knots(up_lead, FAN_R, PJ, 12.0)+[[NECK, SPACING]]+knots(up_lead, NECK, TJ, 8.0)[1:]),
             lead_kmh=dict(RD=80.0, RU=50.0),
             why='The real east end (docs/shoranur-junction.md, "The ends as mapped"): each leg is fed from its own side. The Down side\'s lead runs onto the mapped Down main\'s '
                 'line and on as the Thrissur leg; the Palakkad leg\'s turnout stands in it (the east split, 597.8 m from SRR, node 5996298187); the Up side\'s lead runs beside it '
                 'and joins the Thrissur leg %.0f m out (node 5996987799); the north roads (platform 1 road, road 6) have their own feed to the Palakkad leg (lines/palakkad.json '
                 '`links`). The fan is 440 m out.' % TJ)
    over['junctions_here'] = dict(L=[dict(line='nilambur', road=8, node='SRR_NB', tag='B', link_from_down_main='SRR_BLINK')],
                                  R=[dict(line='palakkad', lane='D', tag='P', joint_from_srr=round(PJ, 1), feed='SRR_FEED', single_from='SRR_PN'),
                                     dict(line='', lane='M', node='SRR_RM', from_srr=TJ)])
    report['override'] = dict(road_8=[NB, FB], single_line_node=TJ)
    if write:
        for path, value in ((NILAMBUR, nil), (PALAKKAD, pal), (OVERRIDE, over)):
            path.write_text(json.dumps(value, ensure_ascii=False, separators=(',', ':'))+chr(10), encoding='utf-8', newline=chr(10))
    print(json.dumps(report, indent=1))


if __name__ == '__main__':
    p = argparse.ArgumentParser(); p.add_argument('step', choices=['plan', 'check'])
    plan(p.parse_args().step == 'plan')
