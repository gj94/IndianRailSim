"""Compare dispatch trial audits side by side, per service.

Usage: py -I tools/compare_trial_audits.py LABEL=path/to/audit.json [LABEL=...]

Prints, for each run: completion, safety events, the overtakes and crossings
from the dispatch history, and each service's endpoint delay and longest wait.
Read-only; it never changes an audit.
"""
import json
import sys


def clock(seconds):
    s = int(round(seconds)) % 86400
    return f"{s // 3600:02d}:{s % 3600 // 60:02d}:{s % 60:02d}"


def summarise(label, path):
    data = json.load(open(path, encoding="utf-8"))
    audit = data["audit"]
    print(f"== {label}: {audit['finished']}/{audit['total']} complete, "
          f"{len(audit['events'])} safety events, dispatcher {audit['dispatcher']}, "
          f"longest wait {audit['maximum_wait'] / 60:.1f} min")
    for h in data.get("history", []):
        verb = "is overtaken by" if h["kind"] == "overtake" else "crosses"
        print(f"   {clock(h['time'])}  {h['train']} {verb} {h['other']} at {h['station']}")
    for sid, s in sorted(data["services"].items()):
        waits = [w for w in data["station_waits"] + data["signal_waits"] if w["id"] == sid]
        total = sum(w["seconds"] for w in waits)
        worst = max(waits, key=lambda w: w["seconds"], default=None)
        where = f" (longest {worst['seconds'] / 60:.1f} min at {worst['station']})" if worst else ""
        print(f"   {sid:5s} prio {s['priority']:3d}  end delay {s['arrival_delay'] / 60:6.1f} min  "
              f"waits {total / 60:6.1f} min{where}")


def main(args):
    if not args:
        print(__doc__)
        return 1
    for arg in args:
        label, _, path = arg.partition("=")
        summarise(label, path)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
