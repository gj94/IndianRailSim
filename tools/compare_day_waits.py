"""Compare waits between operating-day runs (Job C, 1 December 2026).

Usage: python tools/compare_day_waits.py <before run folder> <after run folder> [--over=900]

Each folder holds the audit.json written by tools/prepare_timetable_variant.gd.
Prints every station wait over the threshold (default 15 minutes) in either run,
side by side, then the longest wait and the number of long waits per category,
the arrival delay at destinations and early departures (there must be none).
"""
import json, sys

def load(folder):
    with open(folder + '/audit.json', encoding='utf-8') as f:
        return json.load(f)

def category(priority):
    p = float(priority)
    return 'vb' if p >= 90 else 'superfast' if p >= 70 else 'mail' if p >= 50 else 'passenger' if p >= 20 else 'empty'

def waits(audit, over):
    rows = {}
    for w in audit['station_waits']:
        if w['seconds'] >= over:
            key = (w['id'], w['station'], w['call'])
            rows[key] = max(rows.get(key, 0), w['seconds'])
    return rows

def early(audit):
    count = 0
    for s in audit['services'].values():
        dep = float(s['departure']); stops = s['booked_stops']
        for i in range(len(stops) - 1):
            if stops[i].get('boundary'): continue
            booked = dep + stops[i]['minutes_from_origin'] * 60 + stops[i]['dwell_minutes'] * 60
            act = s['actual_departures'][i]
            if act is not None and 0 <= act < booked - 0.5: count += 1
    return count

def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    over = float(next((a.split('=')[1] for a in sys.argv if a.startswith('--over=')), 900))
    before, after = load(args[0]), load(args[1])
    wb, wa = waits(before, over), waits(after, over)
    print('Waits of %.0f minutes or more (train, station, call): before -> after' % (over / 60))
    for key in sorted(set(wb) | set(wa), key=lambda k: -max(wb.get(k, 0), wa.get(k, 0))):
        b = '%.1f' % (wb[key] / 60) if key in wb else '-'
        a = '%.1f' % (wa[key] / 60) if key in wa else '-'
        print('  %-6s %-6s call %-3s %6s -> %6s' % (key[0], key[1], key[2], b, a))
    print('Count: %d -> %d' % (len(wb), len(wa)))
    print('Per category: longest wait (min) and waits over the threshold, before -> after')
    for cat in ['vb', 'superfast', 'mail', 'passenger']:
        def stats(audit, rows):
            ids = {sid for sid, s in audit['services'].items() if category(s['priority']) == cat}
            longest = max([s['max_wait_seconds'] for sid, s in audit['services'].items() if sid in ids] or [0]) / 60
            return longest, sum(1 for k in rows if k[0] in ids)
        lb, nb = stats(before, wb); la, na = stats(after, wa)
        print('  %-10s %5.1f -> %5.1f   %3d -> %3d' % (cat, lb, la, nb, na))
    def delay(audit):
        d = [float(s['arrival_delay']) for s in audit['services'].values()]
        d.sort()
        return sum(d) / len(d) / 60, d[int(len(d) * .9)] / 60, d[-1] / 60
    print('Arrival delay at destination, mean / 90th percentile / worst (min): %.1f / %.1f / %.1f -> %.1f / %.1f / %.1f' % (delay(before) + delay(after)))
    print('Early departures: %d -> %d' % (early(before), early(after)))

main()
