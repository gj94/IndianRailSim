"""Running lines that crossed on the level (docs/whole-map/loops.md, "Running lines").

Vadippatti - Kodaikkanal Road. The map has two single lines there on formations of their own,
and one passes OVER the other (bridge way 102199916, layer 1): the line on the right at
Vadippatti is the left one at Kodaikkanal Road. Which way trains run south of the bridge is not
mapped. In the game the Down line keeps left everywhere, so it met the Up line twice on the
level. Laid here: each line keeps its own side on the two mapped formations, and at the bridge
they exchange them by two easy curves, neither crossing the other.

Podanur. The Pollachi line passes over the two Coimbatore mains (bridge way 550735680, layer 1).
The game had the bridge, at the height of the tracks below. Laid here: the line, which comes down
a kilometre-long bank there, comes down more gently to the bridge, HEAD m above the rails
below, and on from it to Podanur's points.

    python -I tools/maps/running_lines.py          writes line_overrides/dindigul_VDP_KQN.json
    python -I tools/maps/running_lines.py podanur  writes line_overrides/podanur_flyover.json

Reads the tracks extracted by station_loops.py (its `extract` step).
"""
import json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import station_loops as sl
import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree

OUT = sl.COAST/'line_overrides'
LEFT = (1161704809, 1161704810, 550504347)                           # left at Vadippatti, right at Kodaikkanal Road
RIGHT = (1161704811, 1161704812, 379876983, 1293577630, 1293577629)  # goes over by the bridge 102199916
LEAVE_U, HOLD_U, BACK_U = 263500., 266600., 267200.                  # Up: off the axis; off its formation; on the axis again
LEAVE_D, TURN_D = 266300., 266745.                                   # Down: its own leg; the start of its curve
RADIUS_D = 900.
STEP = 5.


def chain(p): return np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]


def radii(p, half=12):
    r = np.full(len(p), np.inf)
    for i in range(half, len(p)-half):
        a, b, c = p[i-half], p[i], p[i+half]; u, v = b-a, c-b; cross = u[0]*v[1]-u[1]*v[0]
        if abs(cross) > 1e-9: r[i] = np.linalg.norm(u)*np.linalg.norm(v)*np.linalg.norm(c-a)/(2*cross)
    return r


def curves(p, c, line_speed=110):
    """As palakkad_line.curves: radius under 1500 m, and the speed the usual formula allows."""
    r = radii(p); out = []; i = 0
    while i < len(r):
        if abs(r[i]) >= 1500: i += 1; continue
        j = i
        while j < len(r) and abs(r[j]) < 1500: j += 1
        if c[j-1]-c[i] >= 40:
            k = i+int(np.argmin(np.abs(r[i:j]))); v = min(line_speed, 5*int(.27*np.sqrt(240*abs(r[k]))/5))
            out.append(dict(start=round(float(c[i]), 1), end=round(float(c[j-1]), 1), min_radius_m=round(float(abs(r[k]))), hand='right' if r[k] > 0 else 'left', speed_kmh=int(v)))
        i = j
    return out


def gradients(y, c):
    out = []
    for s in np.arange(0, c[-1]-1, 500.):
        e = min(c[-1], s+500.); g = float((np.interp(e, c, y)-np.interp(s, c, y))/(e-s))
        out.append(dict(start=round(float(s), 1), end=round(float(e), 1), grade_permille=round(1000*g, 2), one_in=round(1/abs(g)) if abs(g) > 1e-5 else None))
    return out


def ease(x): x = np.clip(x, 0, 1); return x*x*x*(x*(6*x-15)+10)


class Host:
    """The line's axis."""
    def __init__(self, line):
        a = np.array(line['alignment'], float); self.p = a[:, [0, 2]]; self.y = a[:, 1]; self.s = np.array(line['chainage'], float); self.tree = cKDTree(self.p)
    def at(self, s): return np.stack([np.interp(s, self.s, self.p[:, k]) for k in (0, 1)], axis=-1)
    def side(self, s):
        t = self.at(np.asarray(s)+5.)-self.at(np.asarray(s)-5.); t /= np.linalg.norm(t, axis=-1, keepdims=True)
        return np.stack([-t[..., 1], t[..., 0]], axis=-1)
    def lay(self, s, lateral): return self.at(s)+self.side(s)*np.asarray(lateral)[..., None]
    def height(self, s): return np.interp(s, self.s, self.y)


def lateral_of(host, rails, ways, s):
    """The lateral of a mapped track across the axis at each s (nan where it has none)."""
    seg = [(rails.pt[a], rails.pt[b]) for a, b, w in rails.segs if w in ways]
    a = np.array([x for x, _ in seg]); b = np.array([x for _, x in seg]); out = np.full(len(s), np.nan)
    p = host.at(s); n = host.side(s); t = np.stack([n[:, 1], -n[:, 0]], axis=1)
    for i in range(len(s)):
        ua = (a-p[i])@t[i]; ub = (b-p[i])@t[i]; va = (a-p[i])@n[i]; vb = (b-p[i])@n[i]
        v = [va[j]-ua[j]*(vb[j]-va[j])/(ub[j]-ua[j]) for j in np.where((ua*ub <= 0) & (ua != ub))[0]]; v = [x for x in v if abs(x) < 200]
        if v: out[i] = min(v, key=abs)
    return out


def resampled(p, y):
    c = chain(p); s = np.r_[np.arange(0, c[-1]-1., STEP), c[-1]]
    return np.stack([np.interp(s, c, p[:, k]) for k in (0, 1)], axis=1), np.interp(s, c, y)


def leg(points, heights, start, end, lateral, as_host):
    c = chain(points); true = float(c[-1])
    # `as_host`: the leg's chainage counts as the axis' beside it. The dispatcher's frames measure
    # the Down lane's way over the split legs; the other lane's leg must add nothing to it.
    if as_host: c = c*(end-start)/true
    return dict(length_m=round(float(c[-1]), 3), true_length_m=round(true, 3), diverge_s=start, converge_s=round(end, 3), diverge_lateral=lateral[0], converge_lateral=lateral[1],
        alignment=[[round(float(q[0]), 3), round(float(y), 3), round(float(q[1]), 3)] for q, y in zip(points, heights)], chainage=[round(float(x), 3) for x in c],
        curves=curves(points, c), gradients=gradients(heights, c))


def main():
    line = sl.read(sl.COAST/'lines/dindigul.json'); host = Host(line); rails = sl.Rails()
    old = next(x for x in line['splits'] if x['a'] == 'VDP'); oa = np.array(old['alignment'], float); op = oa[:, [0, 2]]
    # The Up line, on the right-hand formation, then back to the axis.
    s = np.arange(LEAVE_U, BACK_U+.1, STEP); mapped = lateral_of(host, rails, RIGHT, s); good = ~np.isnan(mapped) & (s <= HOLD_U)
    lat = gaussian_filter1d(np.interp(s, s[good], mapped[good]), 8., mode='nearest')*ease((s-LEAVE_U)/200)*(1-ease((s-HOLD_U)/(BACK_U-HOLD_U)))
    up = host.lay(s, lat); raised = oa[cKDTree(op).query(up)[1], 1]
    w = ease((s-old['diverge_s'])/300)*(1-ease((s-HOLD_U)/(BACK_U-HOLD_U)))
    up, uy = resampled(up, host.height(s)*(1-w)+raised*w); ul = leg(up, uy, LEAVE_U, BACK_U, (0., 0.), True)
    # The Down line: the left-hand formation (this axis), a curve to the left, the mapped line beyond the bridge.
    s = np.arange(TURN_D, TURN_D+700., 1.); arc = host.lay(s, -((s-TURN_D)**2)/(2*RADIUS_D))
    beyond = cKDTree(host.p).query(op)[1]; side = ((op-host.p[beyond])*host.side(host.s[beyond])).sum(1)
    d, i = cKDTree(op[side < 0]).query(arc); first = np.where(side < 0)[0][0]
    k = int(np.where(d < 1.5)[0][0]); j = first+int(i[k])
    s0 = np.arange(LEAVE_D, TURN_D, STEP); down = np.vstack([host.lay(s0, 0*s0), arc[:k:5], op[j+2:]])
    dy = np.r_[host.height(s0), host.height(s[:k:5]), oa[j+2:, 1]]; down, dy = resampled(down, dy); c = chain(down)
    near = np.clip(np.linalg.norm(down-op[j], axis=1)/150-.2, 0, 1)[:, None]; down = down*near+gaussian_filter1d(down, 10., axis=0, mode='nearest')*(1-near)
    a, b = TURN_D-LEAVE_D-150, TURN_D-LEAVE_D+800; m = (c > a) & (c < b)   # the two heights meet evenly over 950 m
    dy[m] = np.interp(c[m], [a, b], [np.interp(a, c, dy), np.interp(b, c, dy)]); ends = dy[0], dy[-1]; dy = gaussian_filter1d(dy, 12., mode='nearest'); dy[0], dy[-1] = ends
    dl = leg(down, dy, LEAVE_D, old['converge_s'], (0., old['converge_lateral']), False)
    # The Down line before its leg, across this axis: its mapped place from half a kilometre beyond the station.
    s = np.arange(259500., LEAVE_D, 50.); mapped = lateral_of(host, rails, LEFT, s); good = ~np.isnan(mapped)
    lat = gaussian_filter1d(np.interp(s, s[good], mapped[good]), 1.); lat[s > 264300] = 0.
    station = next(x for x in line['stations'] if x['code'] == 'VDP'); roads = next(x for x in line['operations']['stations'] if x['code'] == 'VDP')['roads']
    main_d = next(x['offset'] for x in roads if x['lane'] == 'D' and x['service'] == 'main')
    profile = [[round(station['s']+700., 1), main_d]]+[[float(a), round(float(b), 2)] for a, b in zip(s, lat)]+[[LEAVE_D, 0.]]
    bridges = []
    for w_ in RIGHT:
        if not rails.ways[w_]['tags'].get('bridge'): continue
        d = [np.linalg.norm(up-np.array(rails.pt[rails.ways[w_]['nodes'][n]]), axis=1) for n in (0, -1)]
        if max(x.min() for x in d) < 15: lo, hi = sorted(ul['chainage'][int(x.argmin())] for x in d); bridges.append((lo, hi, w_))
    ul.update(spans=[dict(start=lo, end=hi, osm_id=n, tags={'bridge': 'yes', 'layer': '1'}) for lo, hi, n in bridges],
        bridges=[dict(start=round(lo-6, 3), end=round(hi+6, 3), mapped_bridge=True, sources=[str(n)], water_height=None) for lo, hi, n in bridges])
    dl.update(spans=[], bridges=[]); who = dict(a='VDP', b='KQN', blocks=True)
    out = dict(line='dindigul', applies_with=['mapped_loops'], source=str(rails.source), generator='tools/maps/running_lines.py', attribution=line['attribution'],
        note='Each line on its own mapped formation, exchanged at the mapped flyover (OSM way 102199916, layer 1, 266938 m) by two easy curves: the flyover is not laid. The running direction south of it is not mapped.',
        replaces_split=dict(a='VDP', b='KQN'),
        splits=[dict(lane='D', slot=13, osm_ways=[550504347, 550949351], **who, **dl), dict(lane='U', slot=22, osm_ways=list(RIGHT[2:]), **who, **ul)],
        sections=[dict(a='VDP', b='KQN', down_profile=profile)])
    OUT.mkdir(exist_ok=True); (OUT/'dindigul_VDP_KQN.json').write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':'))+'\n', encoding='utf-8', newline='\n')
    for n, x in (('D', dl), ('U', ul)):
        g = [q['grade_permille'] for q in x['gradients']]
        print(n, 'length', x['true_length_m'], 'beside', round(x['converge_s']-x['diverge_s'], 1), 'curves', [(q['start'], q['end'], q['min_radius_m'], q['speed_kmh']) for q in x['curves']], 'grade', min(g), max(g), 'bridges', len(x['bridges']))
    print('least distance between the two legs %.1f' % cKDTree(up).query(down)[0].min())
    near = set(LEFT) | set(RIGHT) | {102199916, 550949351}
    formation = cKDTree(np.vstack([np.linspace(rails.pt[a], rails.pt[b], max(2, int(np.hypot(*np.subtract(rails.pt[a], rails.pt[b]))))) for a, b, w in rails.segs if w in near])); print('off the mapped formations: down %.1f, up %.1f' % (formation.query(down)[0].max(), formation.query(up)[0].max()))
    print('profile', profile[:4], profile[82:102:3])


HEAD = 8.5   # rail to rail: the wire over the tracks below (6.1 m), its cable (0.7), air (0.3) and the bridge's deck (1.35)

def podanur():
    read = lambda n: json.loads((sl.COAST/'lines'/(n+'.json')).read_text(encoding='utf8'))
    line, below = read('podanur'), read('palakkad')
    c, a = np.array(line['chainage']), np.array(line['alignment'])
    bridge = next(b for b in line['bridges'] if '550735680' in b['sources'])
    other = np.array(below['alignment']); m = (c >= bridge['start']) & (c <= bridge['end'])
    d, i = cKDTree(other[:, [0, 2]]).query(a[m][:, [0, 2]]); under = other[i[d.argmin()], 1]
    top, end = under+HEAD, c[-1]-40.
    s = np.arange(bridge['start']-1000., c[-1], 20.); own = np.interp(s, c, a[:, 1])
    first = max(x for x, y in zip(s, own) if x < bridge['start']-450 and y > top+1.5)
    want = np.interp(s, [first, bridge['start']-10, bridge['end']+10, end], [np.interp(first, c, a[:, 1]), top, top, np.interp(end, c, a[:, 1])])
    want = np.where((s > first) & (s < end), np.maximum(own, want), own)
    lift = gaussian_filter1d(want-own, 1.5); lift[(lift < .01) | (s > c[-1]-10)] = 0.
    new = own+lift; g = np.diff(new)/20*1000
    keep = np.flatnonzero(lift); s, lift = s[keep[0]-1:keep[-1]+2], lift[keep[0]-1:keep[-1]+2]
    out = dict(line='podanur', applies_with=['mapped_loops'], source='OpenStreetMap contributors, ODbL (the bridge); the height is reconstructed', generator='tools/maps/running_lines.py podanur',
        note='The mapped flyover (OSM way 550735680, layer 1) of the Pollachi line over the two Coimbatore mains at Podanur.',
        lift=[[round(float(x), 1), round(float(y), 3)] for x, y in zip(s, lift)])
    (OUT/'podanur_flyover.json').write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':'))+'\n', encoding='utf-8', newline='\n')
    print('rails below %.2f m, bridge %.0f to %.0f m, lifted up to %.2f m from %.0f to %.0f m, grades %.1f to %.1f per mille' % (under, bridge['start'], bridge['end'], lift.max(), s[0], s[-1], g.min(), g.max()))


if __name__ == '__main__': podanur() if sys.argv[1:] == ['podanur'] else main()
