"""What the dispatcher did other than booked, from a day run that is over or still going.

  py -I tools/timetables/whole_map/carried_out.py <pack.json> <run folder> <model.json> [--most=15]
Overtakes and single-line meetings of the pack (tools/whole_map/day_quality.py) against those the
run's traffic record shows: at the booked place, at another place, not done, and done unbooked, by class
and by station. Read-only."""
import collections
import json
import os
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "whole_map"))
from day_model import Day, Railway, hhmm  # noqa: E402
from day_quality import Quality  # noqa: E402

SETTLE = 40  # minutes behind the run's clock up to which a booked event should have happened


def main():
    pack, run, model = [a for a in sys.argv[1:] if not a.startswith("--")][:3]
    most = int(next((a.split("=")[1] for a in sys.argv if a.startswith("--most=")), 15))
    got = json.loads(subprocess.run(["node", os.path.join(HERE, "run_events.mjs"), run, model], capture_output=True, text=True, check=True).stdout)
    until = got["clock"] / 60 - SETTLE
    q = Quality(Day(pack, Railway()))
    trains = {s.id: s for s in q.day.services}
    code_of = lambda sid, i: trains[sid].code(i)
    kind = lambda s: trains[s].cls
    print(f"Run at {hhmm(got['clock'] / 60)}; events booked before {hhmm(until)} are looked at")
    booked = {"overtake": {}, "crossing": {}}
    for (held, i), rows in q.passers.items():
        for t, by in rows:
            if t < until:
                booked["overtake"].setdefault((by, held), []).append((t, code_of(held, i)))
    for (wait, i), rows in q.meets.items():
        for t, come in rows:
            if t < until:
                booked["crossing"].setdefault(tuple(sorted((come, wait))), []).append((t, code_of(wait, i)))
    done = {"overtake": {}, "crossing": {}}
    for e in got["events"]:
        if e["a"] not in trains or e["b"] not in trains or e["time"] / 60 < max(trains[e["a"]].dep(0), trains[e["b"]].dep(0)):
            continue
        pair = (e["by"], e["b"] if e["by"] == e["a"] else e["a"]) if e["kind"] == "overtake" else tuple(sorted((e["a"], e["b"])))
        done[e["kind"]].setdefault(pair, []).append((e["time"] / 60, e["at"] or e["near"]))
    for what in ("overtake", "crossing"):
        n, by_class, missed, moved, places = collections.Counter(), collections.defaultdict(collections.Counter), [], [], collections.Counter()
        for pair, rows in booked[what].items():
            for t, code in rows:
                real = done[what].get(pair, [])
                if any(c == code for _, c in real):
                    how = "as booked"
                elif real:
                    how = "elsewhere"
                    r = min(real, key=lambda x: abs(x[0] - t))
                    moved.append((abs(r[0] - t), f"{pair[0]} and {pair[1]}: booked {code} {hhmm(t)}, done {r[1]} {hhmm(r[0])}"))
                else:
                    how = "not done"
                    missed.append((t, f"{pair[0]} and {pair[1]}: booked {code} {hhmm(t)}"))
                if how != "as booked":
                    places[code] += 1
                n[how] += 1
                by_class[kind(pair[0]) + ">" + kind(pair[1]) if what == "overtake" else "all"][how] += 1
        extra = [(rows[0][0], pair, rows[0][1]) for pair, rows in done[what].items() if pair not in booked[what] and rows[0][0] < until] if what == "overtake" else []
        total = sum(n.values())
        print(f"\n{what}s booked {total}: " + ", ".join(f"{k} {v} ({100 * v // max(1, total)} %)" for k, v in n.most_common()) + (f"; done unbooked {len(extra)}" if what == "overtake" else ""))
        for c, v in sorted(by_class.items()):
            print(f"  {c}: " + ", ".join(f"{k} {x}" for k, x in v.most_common()))
        if places:
            print("  not where booked, most at: " + ", ".join(f"{k} {v}" for k, v in places.most_common(12)))
        for title, rows in (("elsewhere", sorted(moved, reverse=True)), ("not done", sorted(missed))):
            for _, text in rows[:most]:
                print(f"  {title}: {text}")
        for t, pair, code in sorted(extra)[:most]:
            print(f"  unbooked: {pair[0]} past {pair[1]} at {code} {hhmm(t)}")


if __name__ == "__main__":
    main()
