"""Starters late at a station, from a day run's audit (docs/new-day.md, "The yards in use").

Usage: py -I tools/new_day_starters.py <run folder> [CODE ...] [--over=180]

Per station code (default ERS): the services whose first call is there, how late each left
(booked departure to actual departure at call 0) and, for those over --over seconds, where
the train came from (first road) and when its rake stood at the platform against its
departure ("RAKE": less than a minute before, i.e. the rake was late). Read-only.
"""
import json, sys

args = [a for a in sys.argv[1:] if not a.startswith('--')]
over = 180.0
for a in sys.argv[1:]:
    if a.startswith('--over='): over = float(a.split('=')[1])
run = args[0]
codes = args[1:] or ['ERS']
a = json.load(open(run + '/audit.json'))
def hm(t):
    t = int(t) % 86400
    return '%02d:%02d' % (t // 3600, t // 60 % 60)
for code in codes:
    rows = []
    for sid, s in a['services'].items():
        b = s['booked_stops'][0]['block']
        if not b.startswith(code + '_'): continue
        dep = s['actual_departures'][0]
        late = dep - s['departure'] if dep >= 0 else float('nan')
        arr = s['actual_arrivals'][0]
        rows.append((s['departure'], sid, late, s.get('first_road', ''), b, s.get('first_clock', 0), (arr - s['departure']) / 60 if arr >= 0 else 99))
    rows.sort()
    bad = [r for r in rows if not (r[2] <= over)]
    print(f'{code}: {len(rows)} starters, {len(bad)} over {over/60:.0f} min late')
    for r in bad:
        print(f'  {r[1]:6} booked {hm(r[0])} late {r[2]/60:5.1f} min  first {r[3]} booked {r[4]} on map {hm(r[5])} at platform {r[6]:+.1f}' + ('  RAKE' if r[6] > -1.0 else ''))
    print('  rake late (at platform later than 1 min before departure) and over:', sum(1 for r in bad if r[6] > -1.0))
