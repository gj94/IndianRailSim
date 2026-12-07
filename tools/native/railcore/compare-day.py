"""Compare two full-day rehearsals (tools/prepare_timetable_variant.gd outputs).

  python compare-day.py <audit.json A> <audit.json B> [<run A .out> <run B .out>]

Reports, for every service, whether the recorded arrival and departure times at
every call agree, the largest difference, and the headline audit figures. With
the two console logs it also compares the ten-minute progress marks
(clock, complete, peak, longest wait). Exit code 0 = same day.
"""
import json
import re
import sys


def load(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def marks(path):
    found = {}
    pattern = re.compile(r"^(\d\d:\d\d:\d\d) complete=(\d+)/(\d+) peak=(\d+) max_wait=([\d.]+)m")
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            match = pattern.match(line)
            if match:
                found.setdefault(match.group(1), []).append(match.groups()[1:])
    return found


def main():
    a, b = load(sys.argv[1]), load(sys.argv[2])
    bad = 0
    for key in ("ok", "finished", "total", "peak_active", "maximum_wait", "maximum_station_wait"):
        left, right = a["audit"].get(key), b["audit"].get(key)
        same = left == right
        bad += 0 if same else 1
        print(f"audit.{key}: {left} | {right} | {'same' if same else 'DIFFERENT'}")
    print(f"audit.events: {len(a['audit'].get('events', []))} | {len(b['audit'].get('events', []))}")
    services_a, services_b = a["services"], b["services"]
    if set(services_a) != set(services_b):
        print("DIFFERENT service lists")
        bad += 1
    differing = 0
    largest = 0.0
    worst = ""
    calls = 0
    for name in sorted(set(services_a) & set(services_b)):
        for field in ("actual_arrivals", "actual_departures"):
            left, right = services_a[name].get(field, []), services_b[name].get(field, [])
            if len(left) != len(right):
                differing += 1
                continue
            for x, y in zip(left, right):
                calls += 1
                if x != y:
                    differing += 1
                    if abs(x - y) > largest:
                        largest, worst = abs(x - y), name
    print(f"call times compared: {calls}; differing: {differing}; largest difference: {largest:.6f} s {worst}")
    bad += 1 if differing else 0
    if len(sys.argv) >= 5:
        marks_a, marks_b = marks(sys.argv[3]), marks(sys.argv[4])
        clocks = sorted(set(marks_a) | set(marks_b))
        different = [clock for clock in clocks if marks_a.get(clock) != marks_b.get(clock)]
        print(f"ten-minute marks: {len(clocks)} compared; differing: {len(different)}" + (f" (first {different[0]}: {marks_a.get(different[0])} | {marks_b.get(different[0])})" if different else ""))
        bad += 1 if different else 0
    print("SAME DAY" if bad == 0 else "DAYS DIFFER")
    sys.exit(0 if bad == 0 else 1)


if __name__ == "__main__":
    main()
