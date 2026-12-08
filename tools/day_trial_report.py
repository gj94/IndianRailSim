"""Figures of full-day trials of the Round the Clock day (tools/day_trials.sh), side by side.

Usage, from the project folder:
  py -I tools/day_trial_report.py table LABEL=<run folder> [LABEL=<run folder> ...] [--traffic]
      one column per run: finished and safety events, the longest wait, waits over 20 / 30 min,
      station calls waiting over 10 / 20 / 30 min, unbooked waiting, lateness at the last call,
      the share ending within 5 / 15 min of booking, lateness over every call, the runs between
      stops run within their booking and the time lost on them, reversals, late starters at
      Ernakulam Jn and the Central, K1's departure. --traffic adds overtakes and crossings by
      the service browser's detector (node tools/new_day_traffic.mjs, a minute or two a run).
  py -I tools/day_trial_report.py waits <run folder> [--over=20] [--top=3]
      every wait over --over minutes with the dispatcher's reasons (tools/new_day_waits.py).
  py -I tools/day_trial_report.py live <run name> [...] [--over=20]
      for trials still running: each train's longest wait over --over minutes seen so far in
      .local/runs/logs/<run name>.log, with the dispatcher's reason, and the clock reached.
Read-only.
"""
import json
import os
import re
import statistics
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def pct(values, q):
    v = sorted(values)
    return v[min(len(v) - 1, int(q * (len(v) - 1)))] if v else 0.0


def traffic(run):
    out = subprocess.run(["node", os.path.join(ROOT, "tools", "new_day_traffic.mjs"), run], capture_output=True, text=True).stdout
    m = re.search(r"overtakes (\d+) \((\d+) places, (\d+) overnight\), crossings (\d+)", out)
    return f"{m.group(1)} ({m.group(2)}, {m.group(3)}) / {int(m.group(4)):,}" if m else "?"


def column(path, with_traffic):
    d = json.load(open(os.path.join(path, "audit.json"), encoding="utf-8"))
    a = d["audit"]
    waits = sorted(d["station_waits"] + d["signal_waits"], key=lambda w: -w["seconds"])
    top = waits[0] if waits else {"id": "-", "station": "-", "seconds": 0}
    station = [w for w in d["station_waits"]]
    final, calls = [], []
    within = n = 0
    lost = 0.0
    rev = made = 0
    for s in d["services"].values():
        if s.get("arrival_delay", -1) >= 0:
            final.append(s["arrival_delay"] / 60)
        stops = s.get("booked_stops", [])
        arr, dep = s.get("actual_arrivals", []), s.get("actual_departures", [])
        for i in range(1, len(stops)):
            if i < len(arr) and arr[i] >= 0 and not stops[i].get("boundary"):
                calls.append(max(0.0, arr[i] - (s["departure"] + stops[i]["minutes_from_origin"] * 60)) / 60)
        for k in range(len(stops) - 1):
            x, y = stops[k], stops[k + 1]
            if x.get("boundary") or y.get("boundary") or k >= len(dep) or k + 1 >= len(arr) or dep[k] < 0 or arr[k + 1] < 0:
                continue
            booked = (y["minutes_from_origin"] - x["minutes_from_origin"] - x["dwell_minutes"]) * 60
            if booked <= 0:
                continue
            n += 1
            if arr[k + 1] - dep[k] <= booked + 1:
                within += 1
            else:
                lost += arr[k + 1] - dep[k] - booked
        for i, stop in enumerate(stops):
            if stop.get("reverse"):
                rev += 1
                if i < len(arr) and arr[i] >= 0 and i < len(dep) and dep[i] >= 0:
                    made += 1
    late = {c: len([1 for s in d["services"].values() if s["booked_stops"][0]["block"].startswith(c + "_")
                    and s["actual_departures"] and s["actual_departures"][0] >= 0 and s["actual_departures"][0] - s["departure"] > 180])
            for c in ("ERS", "TVC")}
    k1 = d["services"].get("K1", {})
    col = {
        "Finished, events": f"{a['finished']}/{a['total']}, {len(a['events'])}" + ("" if a.get("ok", True) or a["finished"] == a["total"] else f" (stopped {int(a.get('clock', 0)) // 3600 % 24:02d}:{int(a.get('clock', 0)) % 3600 // 60:02d})"),
        "Longest wait (min)": f"{a['maximum_wait'] / 60:.1f} ({top['id']}, {str(top['station']).split('_')[0]})",
        "Waits over 20 / 30 min": f"{len([w for w in waits if w['seconds'] > 1200])} / {len([w for w in waits if w['seconds'] > 1800])}",
        "Station calls waiting over 10 / 20 / 30 min": " / ".join(str(len([w for w in station if w["seconds"] > m * 60])) for m in (10, 20, 30)),
        "Unbooked waiting, all trains (h)": f"{sum(s.get('wait_seconds', 0) for s in d['services'].values()) / 3600:.1f}",
        "Late at the last call: mean / median / 90th pct (min)": f"{statistics.mean(final):.1f} / {pct(final, .5):.1f} / {pct(final, .9):.1f}" if final else "-",
        "Ended within 5 / 15 min of booking": f"{100 * len([x for x in final if x <= 5]) / max(1, len(final)):.0f} % / {100 * len([x for x in final if x <= 15]) / max(1, len(final)):.0f} %",
        "Late at every call, mean (min)": f"{statistics.mean(calls):.1f}" if calls else "-",
        "Runs between stops within their booking": f"{100 * within / max(1, n):.1f} %",
        "Time lost on those runs (h)": f"{lost / 3600:.1f}",
        "Reversals made": f"{made} of {rev}",
        "Starters over 3 min late: Ernakulam Jn / the Central": f"{late['ERS']} / {late['TVC']}",
        "K1 left (min late)": f"{(k1['actual_departures'][0] - k1['departure']) / 60:.1f}" if k1 and k1.get("actual_departures") else "-",
    }
    if with_traffic:
        col["Overtakes (places, overnight) / crossings"] = traffic(path)
    return col


def table(args):
    with_traffic = "--traffic" in args
    runs = [a for a in args if "=" in a and not a.startswith("--")]
    cols = []
    for arg in runs:
        label, path = arg.split("=", 1)
        if not os.path.exists(os.path.join(path, "audit.json")):
            print(f"{label}: no audit.json in {path} (still running, or stopped before writing it)")
            continue
        cols.append((label, column(path, with_traffic)))
    if not cols:
        return
    print("| | " + " | ".join(c[0] for c in cols) + " |")
    print("|---|" + "---|" * len(cols))
    for key in cols[0][1]:
        print(f"| {key} | " + " | ".join(c[1][key] for c in cols) + " |")


def waits(args):
    path = args[0]
    over = next((a for a in args if a.startswith("--over=")), "--over=20")
    top = next((a for a in args if a.startswith("--top=")), "--top=3")
    subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "new_day_waits.py"), path, over, top])


def live(args):
    over = float(next((a.split("=", 1)[1] for a in args if a.startswith("--over=")), "20")) * 60
    for run in [a for a in args if not a.startswith("--")]:
        log = os.path.join(ROOT, ".local", "runs", "logs", run + ".log")
        if not os.path.exists(log):
            print(f"== {run}: no log")
            continue
        clock, last, best = "", "", {}
        for line in open(log, encoding="utf-8", errors="replace"):
            m = re.match(r"^(\d\d:\d\d:\d\d) complete=", line)
            if m:
                clock, last = m.group(1), line.strip()[:70]
            elif line.startswith("WAITS "):
                try:
                    rows = json.loads(line[6:])
                except ValueError:
                    continue
                for w in rows:
                    if w["wait"] > over and w["wait"] > best.get(w["id"], (0,))[0]:
                        best[w["id"]] = (w["wait"], clock, w["road"], w["reason"])
            elif line.startswith("EXIT"):
                last += "  " + line.strip()
        print(f"== {run}: {last}")
        for tid, (sec, at, road, reason) in sorted(best.items(), key=lambda x: -x[1][0]):
            print(f"  {sec / 60:5.1f} {tid:5} at {road} by {at}: {reason[:150]}")


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in ("table", "waits", "live"):
        print(__doc__)
        sys.exit(2)
    {"table": table, "waits": waits, "live": live}[sys.argv[1]](sys.argv[2:])
