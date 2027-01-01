"""The junctions and station plans of the Dindigul and Pollachi lines, mended after `plan`.

Run after dindigul_line.py plan / pollachi_line.py plan (22 December 2026,
docs/extension-plan.md 9m). It edits the line files in data/routes/kerala_coast/lines:

  - Vanchi Maniyachchi is laid whole from the map (as Madurai, Tirunelveli and Dindigul
    are), and the Tuticorin stub starts on the Tuticorin line's own two tracks, which leave
    the station's south end. It started on the bypass chord from the Tirunelveli side, so
    that a train out of the station turned round on the spot.
  - The Tiruchendur stub's joint stands before the branch, not beyond it: it was measured
    from the throat of a reconstructed station, and Tirunelveli is laid from the map.
  - Tirunelveli's road 1 ends on the running line it heads for (the gap in its mapping had
    been joined to road 4's track, 14 m to the side in 29 m).
  - The stations' kilometres agree with the kilometre posts (`kilometres`).
  - Every plan's tracks are eased (`ease`): the mapped polylines' corners become curves of
    EASE_RADIUS or more, tracks that end on another arrive along it, a branch leaves along
    its own line, and a crossover too short for its lateral is lengthened.

Needs .local/dindigul/rail_extra.json (dindigul_line.py extract) and the Python of
dindigul_line.py. `--pbf NAME` names the extract in KERALA_ROUTE_CACHE it came from.
`ease` alone (the last step) needs no extract.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np
import kerala_route as kr
import dindigul_line as dl
import palakkad_line as pl

LINES = dl.COAST/'lines'
EASE_RADIUS = 200.0
BRANCH_RADIUS = 175.0      # a track onto a branch line (the test holds running lines to 170 m)
GRID = 5.0
KNOT = 10.0


# ---------------------------------------------------------------- Vanchi Maniyachchi

BYPASS_WAY, TUT_UP, TUT_DOWN = 157767221, 549945510, 549945508
MEJ_OUT = (1100, 1700)
# The Tuticorin line's Down track joins road 4 here (metres from the station point): the
# map takes it on through the station as a road of its own (road 5), which no way reaches
# at both ends.
MEJ_DOWN_JOIN = -235.0


def maniyachchi(line_a, C, RA):
    for a, b in zip(*(lambda n: (n, n[1:]))(next(w for w in C.d['ways'] if w['id'] == BYPASS_WAY)['nodes'])):
        C.graph[a] = [x for x in C.graph[a] if x[0] != b]; C.graph[b] = [x for x in C.graph[b] if x[0] != a]
        C.segments.pop((min(a, b), max(a, b)), None)
    axis = np.asarray(line_a['alignment'])[:, [0, 2]]; chain = np.asarray(line_a['chainage'])
    op = next(o for o in line_a['operations']['stations'] if o['code'] == 'MEJ')
    if 'plan' in op: print('MEJ already has a plan'); return
    at = next(s['s'] for s in line_a['stations'] if s['code'] == 'MEJ')
    spacing = 6.0
    plan, tails, kept = dl.station_plan(C, axis, chain, 'MEJ', at, op['roads'], *MEJ_OUT, [('T', 'L', 'PYM')], spacing)
    op['roads'] = kept; op['plan'] = plan
    dl.THROAT_INFO['MEJ'] = {'PYM': dict(end='L', tag='T', plan=True, start=tails['T'][1][0], node=tails['T'][0], first='PYM', tail=tails['T'][1])}
    dl.STUB_LINES = [x for x in dl.STUB_LINES if x[0] in ('tuticorin', 'tiruchendur')]
    built, skipped = dl.stubs(line_a, C, RA)
    assert not skipped, skipped
    stub = dl.read(LINES/'tuticorin.json')
    section = stub['sections'][0]; section['start'] = 0.0
    # The Down track beside the stub's start, in line A's frame, and on to road 4.
    s_axis = np.asarray(stub['alignment'])[:, [0, 2]]
    t = s_axis[2]-s_axis[0]; t /= np.linalg.norm(t)
    q = s_axis[0]+np.array([-t[1], t[0]])*section['down_offset']
    s_d, lat_d, _ = pl.on_axis(axis, chain, q)
    way = next(w for w in C.d['ways'] if w['id'] == TUT_DOWN)
    mapped = sorted(tuple(pl.on_axis(axis, chain, p)[:2]) for p in way['points'])
    m0 = next(tr for tr in plan['tracks'] if tr.get('line_end'))
    ks = m0['knots']; join = round(at+MEJ_DOWN_JOIN, 3)
    lat_j = round(float(np.interp(join, [k[0] for k in ks], [k[1] for k in ks])), 2)
    ks.append([join, lat_j, 'KD']); ks.sort(key=lambda k: k[0])
    m0['line_end'] = {'BRT': ['tuticorin', 'U']}
    plan['tracks'].append(dict(id='MD', knots=[[round(s_d, 3), round(lat_d, 2), 'BRD']] +
        [[round(s, 3), round(l, 2)] for s, l in mapped if s_d+25 < s < join-60]+[[join, lat_j, 'KD']], line_end={'BRD': ['tuticorin', 'D']}))
    plan['clearance']['KD'] = dl.PLAN_CLEARANCE
    r = plan['roads']['4']; r['a'] = 'KD'; r['platform'] = [round(join+90, 3), round(join+690, 3)]
    j = stub['junctions'][0]
    j['nodes'] = dict(D='BRD', U='BRT'); j['single'] = False
    j['note'] = "The Tuticorin line's own two tracks end at MEJ's plan nodes BRT (Up) and BRD (Down) (the station laid whole from the map)."
    kr.write_json(LINES/'tuticorin.json', stub)


# ---------------------------------------------------------------- Tirunelveli's road 1

def tirunelveli_road_1(line_a):
    plan = next(o for o in line_a['operations']['stations'] if o['code'] == 'TEN')['plan']
    tracks = {t['id']: t for t in plan['tracks']}
    road, main = tracks['M5'], tracks['M2']
    if road['knots'][-1][2] != 'K7': print('TEN road 1 already mended'); return
    road['knots'].pop()
    ks = main['knots']; at = 73385.0
    lat = round(float(np.interp(at, [k[0] for k in ks], [k[1] for k in ks])), 2)
    ks.append([at, lat, 'K11']); ks.sort(key=lambda k: k[0])
    road['knots'].append([at, lat, 'K11'])
    # Road 2 is on that running line: it ends at the new turnout too.
    plan['roads']['1']['b'] = plan['roads']['2']['b'] = 'K11'
    plan['clearance']['K11'] = dl.PLAN_CLEARANCE; plan['clearance'].pop('K7', None)
    plan['gaps_joined'] = [g for g in plan['gaps_joined'] if abs(g[2]-28.9) > .01] + [['road 1', 'M2', 0.0]]


MDU_BRANCH_ON = 32.0


def madurai_branch(line_a):
    """The Manamadurai branch: the mapped polyline turns 36 degrees between its turnout and the
    stub's first metres, with a corner where the plan and the stub's alignment meet. The two are
    drawn as one curve, and the stub starts on it."""
    axis = np.asarray(line_a['alignment'])[:, [0, 2]]; chain = np.asarray(line_a['chainage'])
    plan = next(o for o in line_a['operations']['stations'] if o['code'] == 'MDU')['plan']
    tracks = {t['id']: t for t in plan['tracks']}
    m2, m3 = tracks['M2']['knots'], tracks['M3']['knots']
    stub = dl.read(LINES/'manamadurai.json'); al = np.asarray(stub['alignment'])
    if 'eased_start' in stub: print('Madurai East branch already eased'); return
    at = lambda ks, s: np.array(dl.pl_point(axis, chain, s))+_normal(axis, chain, s)*np.interp(s, [k[0] for k in ks], [k[1] for k in ks])
    # The turnout stands a little further on than mapped: a 180 m curve needs the room.
    for ks in (m2, m3):
        for k in ks:
            if len(k) > 2 and k[2] == 'K4': k[0] = round(k[0]+MDU_BRANCH_ON, 3)
        ks.sort(key=lambda k: k[0])
    k4 = m2[-1][0]
    before = [at(m3, s) for s in np.arange(k4+60, k4+1, -5.0)]
    leg = [at(m2, s) for s in np.linspace(k4, m2[0][0], int((k4-m2[0][0])/5)+1)][:-1]
    n = 60
    p0 = np.vstack([before, leg, al[:n, [0, 2]]]); start = len(before)+len(leg)
    m = len(p0); w = np.full(m, .6); w[:len(before)+1] = 300.0; w[-6:] = 300.0
    bend = np.ones(m)
    for _ in range(600):
        L = np.zeros((m-2, m))
        for i in range(1, m-1): L[i-1, i-1:i+2] = [1/25, -2/25, 1/25]
        Lw = L*(150.0*bend[1:-1])[:, None]
        p = np.linalg.solve(np.diag(w**2)+Lw.T@Lw, (w**2)[:, None]*p0)
        hot = _radius(p) < BRANCH_RADIUS+45
        if not hot.any(): break
        for i in np.nonzero(hot)[0]: bend[max(0, i-2):i+3] *= 1.04
    print(f'Madurai East branch: sharpest {_radius(p).min():.0f} m, moved up to {np.linalg.norm(p-p0, axis=1).max():.1f} m')
    fr = [pl.on_axis(axis, chain, q)[:2] for q in p[len(before)+1:start+1]]
    m2[:] = [[round(float(s), 3), round(float(l), 3)] for s, l in fr[::-1]][::4] + [m2[-1]]
    m2[0].append('BRR')
    tracks['M2']['drawn'] = True
    al[:n, 0], al[:n, 2] = p[start:, 0], p[start:, 1]
    stub['alignment'] = [[round(float(v), 3) for v in q] for q in al]
    stub['junctions'][0].update(other_s=m2[0][0], other_lateral=round(m2[0][1], 2))
    stub['eased_start'] = 'tools/maps/extension_junctions.py madurai_branch'
    kr.write_json(LINES/'manamadurai.json', stub)


def _normal(axis, chain, s):
    t = np.subtract(dl.pl_point(axis, chain, s+1.0), dl.pl_point(axis, chain, s-1.0)); t /= np.linalg.norm(t)
    return np.array([-t[1], t[0]])


def kilometres(line, offset):
    """The stations' kilometres as the kilometre posts count them (game/line_kilometres.gd):
    along the line as laid, `offset` metres from its first station to its axis' start. They
    were the research's round figures (line B) or measured on the other track (line A)."""
    for s in line['stations']:
        s.setdefault('km_mapped', s['km']); s['km'] = round((s['s']+offset)/1000, 4)


# ---------------------------------------------------------------- easing

def _headings(axis, chain):
    t = np.gradient(axis, axis=0); return np.unwrap(np.arctan2(t[:, 1], t[:, 0]))


# Where a track leaves the axis more steeply than this (lateral per metre along it), every grid
# point stays a knot (None: as lines A and B were made). Set by chennai_line.py.
DENSE_SLOPE = None
# How the easing weighs: near the map, along the parent track where one leaves another, how much more
# the bending counts each round where a track is still too sharp, and for how many rounds. The values
# lines A and B were made with; a large yard on a curve needs the stiffer ones of chennai_line.py (a bend
# that cannot be eased at once otherwise grows until it breaks the joints and pulls its neighbours along).
NEAR, ALONG, GROW, ROUNDS = .6, 3000.0, 1.25, 60
# True: as near the map as can be with no curve sharper than the limit, solved as such (`_bounded`),
# instead of weighing the bending up round by round. Set by chennai_line.py, whose yards are larger.
BOUNDED = False


def _bounded(H, g, rows, n, y, curve_of, least_of, margin=1.16, rounds=30, rho=2e5):
    """min (y'Hy)/2 - g'y with |curvature| <= 1/least at every inner point of every track. The
    curvature is linear in the laterals but for the track's slope to the axis and the axis' own bend;
    both are taken from the last answer, round by round. Each round: ADMM, one factorisation."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.linalg import splu
    I, J, V, K = [], [], [], []; m = 0
    for r in rows:
        s, idx = r['s'], r['idx']
        for i in range(1, len(s)-1):
            a, b = s[i]-s[i-1], s[i+1]-s[i]
            for j, v in ((idx[i-1], 2/(a*(a+b))), (idx[i], -2/(a*b)), (idx[i+1], 2/(b*(a+b)))): I.append(m); J.append(j); V.append(v)
            K.append(r['k'][i]); m += 1
    D = coo_matrix((V, (I, J)), shape=(m, n)).tocsr(); K = np.array(K); inner = lambda f: np.concatenate([f(r)[1:-1] for r in rows])
    lu = splu((H+rho*(D.T@D)).tocsc()); best = None
    for step in range(rounds):
        slope = inner(lambda r: np.gradient(y[r['idx']], r['s'])); grow = (1+slope**2)**1.5; true = inner(lambda r: curve_of(r, y)); least = inner(lambda r: least_of(r, y))
        worst = float(np.min(1/np.maximum(np.abs(true), 1e-9)/least))
        if step and worst >= 1.0: break
        c = true*grow-D@y; bound = grow/(least*margin); z = np.clip(D@y+c, -bound, bound); u = np.zeros(m)
        for _ in range(1500):
            y1 = lu.solve(g+rho*(D.T@(z-c-u))); w = 1.6*(D@y1+c)+(1-1.6)*z; z1 = np.clip(w+u, -bound, bound); u += w-z1
            done = np.abs(z1-z).max() < 1e-7 and np.abs(D@y1+c-z1).max() < 5e-5; y, z = y1, z1
            if done: break
    return y, step


def ease(line, lines):
    """Ease every plan of a line file. Per station one least-squares problem over all its
    tracks (lateral at every GRID m; a node two tracks name is one unknown): near the mapped
    laterals, with the bending weighed up wherever the track still curves under EASE_RADIUS."""
    from scipy.interpolate import CubicSpline, interp1d
    from scipy.sparse import coo_matrix
    from scipy.sparse.linalg import spsolve
    axis = np.asarray(line['alignment'])[:, [0, 2]]; chain = np.asarray(line['chainage'])
    head = _headings(axis, chain)
    from scipy.ndimage import gaussian_filter1d
    bend = gaussian_filter1d(np.gradient(gaussian_filter1d(head, 2.0), chain), 1.0)
    def xy(s, lat):
        p = np.array([np.interp(s, chain, axis[:, 0]), np.interp(s, chain, axis[:, 1])]).T
        h = np.interp(s, chain, head)
        return p+np.array([-np.sin(h), np.cos(h)]).T*np.asarray(lat)[:, None]
    for op in line['operations']['stations']:
        plan = op.get('plan')
        if not plan: continue
        lengthened = _crossovers(plan)
        named = {}
        for t in plan['tracks']:
            for k in t['knots']:
                if len(k) > 2: named.setdefault(k[2], []).append(t['id'])
        node = {}; n = 0; rows = []
        for t in plan['tracks']:
            ks = t['knots']; s = [ks[0][0]]
            fixed = {k[0]: k[2] for k in ks if len(k) > 2}
            stops = sorted(fixed)
            for a, b in zip(stops, stops[1:]):
                s += list(np.linspace(a, b, max(2, int(round((b-a)/GRID))+1))[1:])
            s = np.array(s); idx = []
            for x in s:
                name = fixed.get(x)
                if name is not None and name in node: idx.append(node[name]); continue
                if name is not None: node[name] = n
                idx.append(n); n += 1
            y0 = (CubicSpline if t.get('drawn') else interp1d)([k[0] for k in ks], [k[1] for k in ks])(s)
            rows.append(dict(t=t, s=s, idx=np.array(idx), y0=y0, w=np.ones(len(s)), drawn=t.get('drawn', False), k=np.interp(s, chain, bend)))
        by = {r['t']['id']: r for r in rows}
        def slope_terms(r, i):
            i0, i1 = max(0, i-1), min(len(r['s'])-1, i+1); ds = r['s'][i1]-r['s'][i0]
            return [(r['idx'][i1], 1/ds), (r['idx'][i0], -1/ds)]
        for step in range(ROUNDS):
            I, J, V, B = [], [], [], []; m = 0
            def add(terms, b, w):
                nonlocal m
                for j, v in terms: I.append(m); J.append(j); V.append(v*w)
                B.append(b*w); m += 1
            for r in rows:
                s, idx = r['s'], r['idx']
                for i in range(len(s)): add([(idx[i], 1.0)], r['y0'][i], 300.0 if r['drawn'] or i in (0, len(s)-1) and named.get(_name(r, i), [0])[0:2] and len(named.get(_name(r, i), [])) < 2 else NEAR)
                for i in range(1, len(s)-1):
                    a, b = s[i]-s[i-1], s[i+1]-s[i]
                    add([(idx[i-1], 2/(a*(a+b))), (idx[i], -2/(a*b)), (idx[i+1], 2/(b*(a+b)))], -r['k'][i], 150.0*r['w'][i])
                for end in (0, len(s)-1):
                    name = _name(r, end); le = r['t'].get('line_end', {})
                    if r['drawn'] and name in le: continue
                    if name in le and le[name][0] in lines:
                        other = lines[le[name][0]]; o = np.asarray(other['alignment'])[:, [0, 2]]
                        start = other['junctions'][0]['station'] == op['code'] and other['junctions'][0]['end'] == 'start'
                        v = o[3]-o[0] if start else o[-1]-o[-4]
                        if v@(xy(np.array([s[-1]]), [0])[0]-xy(np.array([s[0]]), [0])[0]) < 0: v = -v
                        h = float(np.interp(s[end], chain, head)); along = v@np.array([np.cos(h), np.sin(h)]); side = v@np.array([-np.sin(h), np.cos(h)])
                        lat = r['y0'][end]; k = float(np.interp(s[end], chain, bend))
                        want = side/along*(1-k*lat)
                        if step == 0: print(f"  {op['code']} {name} leaves at {want:+.3f}, mapped {(r['y0'][1]-r['y0'][0])/(s[1]-s[0]) if end == 0 else (r['y0'][-1]-r['y0'][-2])/(s[-1]-s[-2]):+.3f}")
                    elif len(named[name]) > 1:
                        through = next((by[x] for x in named[name] if x != r['t']['id'] and 0 < _at(by[x], node[name]) < len(by[x]['s'])-1), None)
                        if through is None: continue
                        i = _at(through, node[name])
                        e = [(r['idx'][1], 1/(s[1]-s[0])), (r['idx'][0], -1/(s[1]-s[0]))] if end == 0 else [(r['idx'][-1], 1/(s[-1]-s[-2])), (r['idx'][-2], -1/(s[-1]-s[-2]))]
                        add(e+[(j, -v_) for j, v_ in slope_terms(through, i)], 0.0, ALONG); continue
                    else: want = 0.0
                    e = [(r['idx'][1], 1/(s[1]-s[0])), (r['idx'][0], -1/(s[1]-s[0]))] if end == 0 else [(r['idx'][-1], 1/(s[-1]-s[-2])), (r['idx'][-2], -1/(s[-1]-s[-2]))]
                    add(e, want, ALONG)
            # Tracks to be kept apart (`apart`, tools/maps/chennai_line.py widen): [track, track, s, metres from the first to the second].
            for ta, tb, x, gap in plan.get('apart', []):
                def at_x(r):
                    i = min(max(int(np.searchsorted(r['s'], x)), 1), len(r['s'])-1); u = (x-r['s'][i-1])/(r['s'][i]-r['s'][i-1]); return [(r['idx'][i-1], 1-u), (r['idx'][i], u)]
                add(at_x(by[tb])+[(j, -v) for j, v in at_x(by[ta])], gap, WIDE)
            A = coo_matrix((V, (I, J)), shape=(m, n)).tocsr(); b = np.array(B)
            y = spsolve((A.T@A).tocsc(), A.T@b)
            if BOUNDED:
                y, step = _bounded(A.T@A, A.T@b, rows, n, y, lambda r, y_: _bend(xy(r['s'], y_[r['idx']])),
                    lambda r, y_: np.maximum(float(BRANCH_RADIUS if r['drawn'] else EASE_RADIUS), 180.0*np.hypot(1, np.gradient(y_[r['idx']], r['s']))))
            worst = 1e9; done = True
            for r in rows:
                p = xy(r['s'], y[r['idx']]); rad = _radius(p)
                least = np.full(len(rad), float(BRANCH_RADIUS if r['drawn'] else EASE_RADIUS))
                if DENSE_SLOPE:
                    # (the game lays a point every 2.5 m along the axis: further apart on a steep
                    # course, so there the same curve turns more from point to point; 1 degree at most)
                    steep = np.hypot(1, np.gradient(y[r['idx']], r['s'])); least = np.maximum(least, 170.0*steep)
                hot = rad < least
                if r['drawn']: hot[:] = False
                for i in np.nonzero(hot)[0]: r['w'][max(0, i-2):i+3] *= GROW
                worst = min(worst, rad.min()); done &= not hot.any()
            if done or BOUNDED: break
        tight = [(round(float(rad_.min())), r['t']['id'], round(float(r['s'][int(rad_.argmin())]))) for r in rows for rad_ in [_radius(xy(r['s'], y[r['idx']]))] if rad_.min() < EASE_RADIUS]
        if tight: print(f"  {op['code']} still sharper than {EASE_RADIUS:.0f} m: {tight}")
        report = []
        for r in rows:
            yy = y[r['idx']]; off = float(np.abs(yy-r['y0']).max())
            report.append((off, r['t']['id'], round(float(r['s'][np.argmax(np.abs(yy-r['y0']))]))))
            old = r['t']['knots']; names = {k[0]: k[2] for k in old if len(k) > 2}
            keep = []; last = -1e9; stops = sorted(names)
            for i, x in enumerate(r['s']):
                if x in names: keep.append([round(float(x), 3), round(float(yy[i]), 3), names[x]]); last = x
                elif BOUNDED or DENSE_SLOPE and abs(yy[min(i+1, len(yy)-1)]-yy[i-1])/(r['s'][min(i+1, len(yy)-1)]-r['s'][i-1]) > DENSE_SLOPE: keep.append([round(float(x), 3), round(float(yy[i]), 3)]); last = x
                elif x-last >= KNOT-.1 and min((q-x for q in stops if q > x), default=99) >= KNOT*.6:
                    keep.append([round(float(x), 3), round(float(yy[i]), 3)]); last = x
            r['t']['knots'] = keep; r['t']['eased'] = True; r['t'].pop('drawn', None)
        report.sort(reverse=True)
        plan['eased'] = dict(radius_m=EASE_RADIUS, most_moved_m=round(report[0][0], 2))
        print(f"{op['code']}: {step+1} rounds, sharpest {worst:.0f} m; moved most {[(round(a, 1), b, c) for a, b, c in report[:5]]}; crossovers lengthened {lengthened}")


def _name(r, i):
    s = r['s'][i]
    return next((k[2] for k in r['t']['knots'] if len(k) > 2 and k[0] == s), None)


def _at(r, j):
    hit = np.nonzero(r['idx'] == j)[0]
    return int(hit[0]) if len(hit) else -1


def _bend(p):
    """Signed curvature at each point over the points either side (0 at the ends)."""
    out = np.zeros(len(p)); u, v = p[1:-1]-p[:-2], p[2:]-p[1:-1]
    out[1:-1] = 2*np.arctan2(u[:, 0]*v[:, 1]-u[:, 1]*v[:, 0], (u*v).sum(1))/(np.linalg.norm(u, axis=1)+np.linalg.norm(v, axis=1))
    return out


def _radius(p):
    """Radius at each point over the points either side (INF at the ends)."""
    out = np.full(len(p), 1e9)
    a, b, c = p[:-2], p[1:-1], p[2:]
    u, v = b-a, c-b
    turn = np.abs(np.arctan2(u[:, 0]*v[:, 1]-u[:, 1]*v[:, 0], (u*v).sum(1)))
    out[1:-1] = (np.linalg.norm(u, axis=1)+np.linalg.norm(v, axis=1))/2/np.maximum(turn, 1e-9)
    return out


XO_RADIUS = 130.0
WIDE = 30.0        # how firmly tracks named in `apart` are held apart


def _crossovers(plan):
    """A crossover is laid as one cubic between its two tracks: its sharpest radius is
    length^2 / (6 x lateral). Its nodes are moved apart along their tracks until that is
    XO_RADIUS, no nearer than 15 m to the next node."""
    def find(name): return [(t, k) for t in plan['tracks'] for k in t['knots'] if len(k) > 2 and k[2] == name]
    done = []
    for x in plan['crossovers']:
        a, b = find(x['a']), find(x['b'])
        if len(a) != 1 or len(b) != 1: continue
        (ta, ka), (tb, kb) = a[0], b[0]
        need = float(np.sqrt(6*plan.get('crossover_radii', {}).get(x['id'], plan.get('crossover_radius', XO_RADIUS))*abs(ka[1]-kb[1])))
        short = need-abs(kb[0]-ka[0])
        if short <= 0: continue
        moved = 0.0
        for (t, k), away in (((ta, ka), np.sign(ka[0]-kb[0])), ((tb, kb), np.sign(kb[0]-ka[0]))):
            others = [(q[0]-k[0])*away for q in t['knots'] if len(q) > 2 and (q[0]-k[0])*away > 0]
            room = max(0.0, min(others, default=0.0)-15.0)
            step = min(room, short-moved if (t is tb) else short/2)
            if step <= 0: continue
            s0 = k[0]; s1 = round(s0+away*step, 3)
            ks = t['knots']; lat = float(np.interp(s1, [q[0] for q in ks], [q[1] for q in ks]))
            k[0] = s1; k[1] = round(lat, 2)
            t['knots'] = sorted([q for q in ks if len(q) > 2 or not (min(s0, s1)-3 <= q[0] <= max(s0, s1)+3)], key=lambda q: q[0])
            moved += step
        done.append((x['id'], round(moved, 1), round(short, 1)))
    return done


if __name__ == '__main__':
    A = dl.read(dl.LINE)
    if 'ease' not in sys.argv[1:]:
        if '--pbf' in sys.argv: kr.PBF = kr.CACHE/sys.argv[sys.argv.index('--pbf')+1]
        C = dl.Corridor(); RA = dl._Rails(C)
        maniyachchi(A, C, RA)
        tirunelveli_road_1(A)
        madurai_branch(A)
        kr.write_json(dl.LINE, A)
    P = dl.read(LINES/'pollachi.json')
    lines = {p.stem: dl.read(p) for p in LINES.glob('*.json')}
    kilometres(A, float(A['junctions'][0]['from_ncj_station_m'])); kilometres(P, float(P['junctions'][0]['from_station_m']))
    ease(A, lines); ease(P, lines)
    kr.write_json(dl.LINE, A); kr.write_json(LINES/'pollachi.json', P)
