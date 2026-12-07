"""Timetable change for R89 (2 Dec 2026, with the user's leave to change the timetable).

At a station with only two roads between two single lines (the mapped road and the
game's passing loop), a long booked call leaves one road for every crossing and
overtake: L057's 23 minutes at Vayalar knotted Cherthala, Vayalar and Turavur in
every candidate day. Each booked call there longer than CAP minutes is cut to CAP,
and the service's later calls come that much earlier: the time is removed, not moved,
so the train runs on sooner and arrives earlier. Nothing else changes.

Usage: python tools/timetables/cap_two_road_calls.py [--write]
Prints every call changed; --write rewrites the service file in its own format.
"""
import json, sys

PACK = 'art/timetables/kerala-coast-overtakes-v2.json'
STATIONS = ['VAY', 'AROR', 'EZP', 'TRVZ', 'KAVR', 'TMPY']
CAP = 5.0

def main():
    raw = open(PACK, encoding='utf-8', newline='').read()
    data = json.loads(raw)
    assert json.dumps(data, ensure_ascii=False, indent=1) + '\n' == raw, 'unexpected file format'
    changed = []
    for service in data['services']:
        stops = service['stops']
        for i in range(1, len(stops) - 1):
            stop = stops[i]
            code = str(stop['block']).split('_P')[0]
            dwell = float(stop.get('dwell_minutes', 0))
            if code not in STATIONS or dwell <= CAP:
                continue
            cut = dwell - CAP
            stop['dwell_minutes'] = CAP
            for later in stops[i + 1:]:
                later['minutes_from_origin'] = round(float(later['minutes_from_origin']) - cut, 6)
            changed.append((service['id'], code, i, dwell, CAP, cut))
    for row in changed:
        print('%-5s %-5s call %2d: %4.1f -> %3.1f min, later calls %4.1f min earlier' % row)
    print('%d calls in %d services, %.1f minutes removed' % (len(changed), len({r[0] for r in changed}), sum(r[5] for r in changed)))
    if '--write' in sys.argv:
        open(PACK, 'w', encoding='utf-8', newline='').write(json.dumps(data, ensure_ascii=False, indent=1) + '\n')
        print('written', PACK)

main()
