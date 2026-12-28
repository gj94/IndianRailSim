"""Station tracks that lie too close to each other for two trains (docs/whole-map/loops.md).

    python -I tools/maps/station_spacing.py [--check]

Writes data/routes/kerala_coast/line_overrides/<line>_spacing.json, which the game applies with the
switch `mapped_loops` (Kerala.line_file). Three kinds of data, all read off the line's own file:

- MOVES: stations laid whole from the map (`plan`). Where two platform tracks are drawn nearer
  than two trains need, one is moved away from the other by what is missing, eased in and out.
  The map's drawing is the fault there: no two trains could stand so.
- SIGNALS: where two roads close up towards their points, the starter stands before that place.
- LANES: a loop beyond the other main, whose lead crossed that main without points, belongs to
  the line the map joins it to.

Roads of the ordinary stations are set apart by one rule in the builder (`_set_apart`).
"""
import json, math, os, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'data', 'routes', 'kerala_coast')
STEP = 10.0
# (line, station, track that moves, its neighbour, from, to (m from the station), metres between
# centres, half length of the ease); in this order
MOVES = [
    ('dindigul', 'MDU', 'M3', 'M0', -140, 420, 4.27, 60),   # platforms 3 and 4
    ('dindigul', 'MDU', 'M9', 'M8', -150, 400, 2.60, 40),   # platform 5 gives a part, then
    ('dindigul', 'MDU', 'M8', 'M9', -150, 400, 4.20, 30),   # road 6 (no platform) the rest
    ('dindigul', 'MDU', 'M5', 'M8', -170, 0, 4.00, 30),     # road 7, which 6 comes near by that
    ('dindigul', 'MDU', 'M6', 'M7', 420, 462, 4.10, 38),    # platforms 2 and 1, north end (chainage rises northward here)
    ('dindigul', 'TEN', 'M5', 'M2', 60, 345, 4.27, 60),     # platforms 1 and 2
    ('dindigul', 'TEN', 'M2', 'M1', -1213, -1000, 4.27, 20), # the Down main beside the Up one, south of the points
    ('dindigul', 'MEJ', 'M0', 'M1', 900, 1000, 4.10, 30),   # platforms 4 and 3, north end
    ('dindigul', 'DG', 'M4', 'M6', -330, 0, 4.05, 40),      # road 3 from platform 1, then
    ('dindigul', 'DG', 'M5', 'M4', -390, 0, 4.10, 40),      # platform 2 from road 3
]
# (line, station, road, metres of the starters from the road's two ends)
SIGNALS = [
    ('dindigul', 'MDU', 2, [120, 110]),
    ('dindigul', 'MDU', 3, [80, 135]),
    ('dindigul', 'MDU', 6, [262, 80]),
    ('dindigul', 'DG', 2, [130, 80]),
    ('dindigul', 'DG', 3, [110, 80]),
    ('dindigul', 'TEN', 3, [80, 98]),
    ('pollachi', 'POY', 1, [80, 95]),
]
# (line, station, road, lane, what the map shows)
LANES = [
    ('dindigul', 'GDN', 3, 'D', 'OSM ways 76436 and 58768: the loop west of the Up main leaves and joins the Down main'),
    ('dindigul', 'KQN', 4, 'U', 'OSM ways 63506, 27031 (south) and 63507 (north): both ends join the Up main'),
    ('dindigul', 'ABI', 3, 'U', 'OSM ways 49320, 49317: joins the Up main at the north end, the Down main at the south end'),
]


def at(knots, s):
    for a, b in zip(knots, knots[1:]):
        if a[0] <= s <= b[0]:
            return a[1] + (b[1] - a[1]) * (s - a[0]) / (b[0] - a[0])
    return None


def move(plan, s0, name, beside, lo, hi, want, ease):
    tracks = {t['id']: t['knots'] for t in plan['tracks']}
    own, other = tracks[name], tracks[beside]
    side = math.copysign(1.0, at(own, s0 + (lo + hi) / 2) - at(other, s0 + (lo + hi) / 2))
    n0, n1 = int(math.floor(lo / STEP)), int(math.ceil(hi / STEP))
    need = {}
    ends = (own[0][0], own[-1][0])        # (a move may begin at the track's own end)
    for n in range(n0, n1 + 1):
        a, b = at(own, s0 + n * STEP), at(other, s0 + n * STEP)
        need[n] = 0.0 if a is None or b is None else max(0.0, want - side * (a - b))
    k = int(round(ease / STEP))
    wide = {n: max(need.get(m, 0.0) for m in range(n - k, n + k + 1)) for n in range(n0 - 3 * k, n1 + 3 * k + 1)}
    bell = [1 + math.cos(math.pi * i / (k + 1)) for i in range(-k, k + 1)]
    out = []
    for n in range(n0 - 2 * k - 1, n1 + 2 * k + 2):
        d = sum(w * wide.get(n + i, 0.0) for w, i in zip(bell, range(-k, k + 1))) / sum(bell)
        out.append([round(s0 + n * STEP, 1), round(side * d, 3)])
    while len(out) > 1 and out[1][1] == 0: out.pop(0)
    while len(out) > 1 and out[-2][1] == 0: out.pop()
    for knot in own:
        if len(knot) > 2 and knot[0] not in ends and out[0][0] < knot[0] < out[-1][0]:
            raise SystemExit('%s: the move reaches the points %s' % (name, knot[2]))
    for knot in own:                      # (the next move is measured from where this track is now)
        knot[1] += at(out, knot[0]) or 0.0
    return out


def main():
    lines = {}
    for line in sorted({r[0] for r in MOVES + SIGNALS + LANES}):
        d = json.load(open(os.path.join(ROOT, 'lines', line + '.json'), encoding='utf8'))
        at_s = {s['code']: s['s'] for s in d['stations']}
        ops = {o['code']: o for o in d['operations']['stations']}
        stations = {}
        for _, code, name, beside, lo, hi, want, ease in (r for r in MOVES if r[0] == line):
            profile = move(ops[code]['plan'], at_s[code], name, beside, lo, hi, want, ease)
            stations.setdefault(code, {}).setdefault('moves', {})[name] = profile
            print('%s %s from %s: up to %.2f m, %.0f to %.0f m' % (code, name, beside, max((abs(p[1]) for p in profile)),
                  profile[0][0] - at_s[code], profile[-1][0] - at_s[code]))
        for _, code, road, signals in (r for r in SIGNALS if r[0] == line):
            stations.setdefault(code, {}).setdefault('signals', {})[str(road)] = signals
        for _, code, road, lane, why in (r for r in LANES if r[0] == line):
            stations.setdefault(code, {}).setdefault('roads', {})[str(road)] = {'lane': lane, 'evidence_lane': why}
        lines[line] = {'line': line, 'applies_with': ['mapped_loops'], 'generator': 'tools/maps/station_spacing.py',
                       'source': 'OpenStreetMap contributors, ODbL', 'stations': stations}
    for line, o in lines.items():
        path = os.path.join(ROOT, 'line_overrides', line + '_spacing.json')
        text = json.dumps(o, ensure_ascii=False, separators=(',', ':')) + '\n'
        if '--check' in sys.argv:
            if open(path, encoding='utf8').read() != text: raise SystemExit(path + ' is not what the generator writes')
        else:
            open(os.path.normpath(path), 'w', encoding='utf8', newline='\n').write(text)


main()
