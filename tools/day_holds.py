"""Booked halts of the Round the Clock day: on paper, and as the trains stood them in a trial.

Usage, from the project folder:
  python -I tools/day_holds.py paper <pack.json> [--plan=<plan.json>] [--over=20] [--station-kinds=<json>]
      the pack's booked holds (a stop's booked_wait_minutes: the time the planner added to a call
      beyond its dwell, or a stop it added for a hold): hours, calls, holds by length (0-5, 5-10,
      10-15, 15-30, 30-45, 45+ min) and by class of train, the trains with the most held time, and
      every hold over --over minutes with the train, the station and what it is for (the planner's
      conflicts there, from the plan written by the author's --plan=, e.g. day_trials.sh's
      .local/trials/<name>.plan.json). --station-kinds: a JSON {station code: kind} (halt, wayside,
      loop, major) to count holds by kind of station and against the research's caps (CAPS below).
  python -I tools/day_holds.py stood <run folder> --pack=<pack.json> [--over=10]
      what the player sees at each call of a trial (its audit.json): the booked halt (dwell, holds
      included) against the halt actually stood, arrivals ahead of booking, and at the calls with a
      booked hold whether the train arrived early and left on time ("slack used") or arrived late
      and absorbed it; the longest halts stood beyond booking.
Read-only.
"""
import json
import os
import sys
from collections import defaultdict

BUCKETS = [(0, 5), (5, 10), (10, 15), (15, 30), (30, 45), (45, 10 ** 9)]


## The research's caps (docs/timetable-realism.md): the longest booked hold beyond the dwell for
## being overtaken, by kind of station and class (crossings at a loop are capped lower, at 10 / 10 / 5,
## but the pack does not say which a hold is for; the plan's log does).
CAPS = {"major": {"local": 20, "mail": 15, "superfast": 10, "vb": 10},
        "loop": {"local": 15, "mail": 10, "superfast": 5, "vb": 5},
        "wayside": {}, "halt": {}}


def cap(kind, category):
    return CAPS.get(kind, {}).get(category, 0)


def bucket_name(lo, hi):
    return f"{lo}+ min" if hi > 10 ** 6 else f"{lo}-{hi} min"


def opt(args, name, default=None):
    for a in args:
        if a.startswith(f"--{name}="):
            return a.split("=", 1)[1]
    return default


def services(pack):
    return {s["id"]: s for s in json.load(open(pack, encoding="utf-8"))["services"]}


def code(stop):
    return str(stop["block"]).split("_")[0]


def holds_of(svc):
    out = []
    stops = svc["stops"]
    for i, st in enumerate(stops):
        w = float(st.get("booked_wait_minutes", 0.0))
        if w > 0:
            out.append({"train": svc["id"], "index": i, "station": code(st), "name": st.get("name", code(st)),
                        "minutes": w, "category": svc["journey"]["category"], "start": i == 0,
                        "end": i == len(stops) - 1})
    return out


def paper(args):
    pack = args[0]
    over = float(opt(args, "over", "20"))
    plan_path = opt(args, "plan")
    kinds = json.load(open(opt(args, "station-kinds"), encoding="utf-8")) if opt(args, "station-kinds") else {}
    svcs = services(pack)
    holds = [h for s in svcs.values() for h in holds_of(s)]
    total = sum(h["minutes"] for h in holds)
    print(f"Pack {os.path.basename(pack)}: {len(svcs)} services, booked holds {total / 60:.1f} h at {len(holds)} calls "
          f"({len({h['train'] for h in holds})} trains)")
    print()
    print("| Hold length | Calls | Hours |")
    print("|---|---:|---:|")
    for lo, hi in BUCKETS:
        sel = [h for h in holds if lo <= h["minutes"] < hi]
        print(f"| {bucket_name(lo, hi)} | {len(sel)} | {sum(h['minutes'] for h in sel) / 60:.1f} |")
    print()
    print("| Class | Trains | Trains held | Calls held | Hours | Longest (min) | Over 15 / 30 min |")
    print("|---|---:|---:|---:|---:|---:|---|")
    for cat in sorted({s["journey"]["category"] for s in svcs.values()}):
        sel = [h for h in holds if h["category"] == cat]
        n = len([s for s in svcs.values() if s["journey"]["category"] == cat])
        longest = max([h["minutes"] for h in sel], default=0)
        print(f"| {cat} | {n} | {len({h['train'] for h in sel})} | {len(sel)} | {sum(h['minutes'] for h in sel) / 60:.1f} | "
              f"{longest:.0f} | {len([h for h in sel if h['minutes'] > 15])} / {len([h for h in sel if h['minutes'] > 30])} |")
    if kinds:
        print()
        print("| Kind of station | Calls held | Hours | Longest (min) | Over the cap | Minutes beyond the cap |")
        print("|---|---:|---:|---:|---:|---:|")
        for kind in sorted({kinds.get(h["station"], "?") for h in holds}):
            sel = [h for h in holds if kinds.get(h["station"], "?") == kind]
            over_cap = [h for h in sel if h["minutes"] > cap(kind, h["category"])]
            print(f"| {kind} | {len(sel)} | {sum(h['minutes'] for h in sel) / 60:.1f} | {max(h['minutes'] for h in sel):.0f} | "
                  f"{len(over_cap)} | {sum(h['minutes'] - cap(kind, h['category']) for h in over_cap):.0f} |")
        print()
        print("Caps (docs/timetable-realism.md, the longest hold beyond the dwell for being overtaken, local / "
              "mail / superfast and VB): major 20 / 15 / 10, loop 15 / 10 / 5, wayside and halt 0. A train's start "
              "counts at its station's kind.")
    per_train = defaultdict(float)
    for h in holds:
        per_train[h["train"]] += h["minutes"]
    print()
    print("Most held trains (min in all): " + ", ".join(f"{t} {m:.0f}" for t, m in sorted(per_train.items(), key=lambda x: -x[1])[:12]))
    reasons = defaultdict(list)
    if plan_path:
        for e in json.load(open(plan_path, encoding="utf-8")).get("log", []):
            reasons[(e.get("train"), e.get("at"))].append(e)
    print()
    print(f"Holds over {over:.0f} min:")
    print()
    print("| Train | Class | Station | Call | Hold (min) | Train's holds in all (min) | For (the planner's conflicts there) |")
    print("|---|---|---|---:|---:|---:|---|")
    for h in sorted([h for h in holds if h["minutes"] > over], key=lambda h: -h["minutes"]):
        why = defaultdict(float)
        for e in reasons.get((h["train"], h["station"]), []):
            why[(e.get("kind", "?"), e.get("other", "?"))] += float(e.get("delay", 0.0))
        text = ", ".join(f"{k} {o} {d:.0f}" for (k, o), d in sorted(why.items(), key=lambda x: -x[1])) or "-"
        where = " (start)" if h["start"] else (" (end)" if h["end"] else "")
        print(f"| {h['train']} | {h['category']} | {h['name']} ({h['station']}){where} | {h['index']} | {h['minutes']:.0f} | "
              f"{per_train[h['train']]:.0f} | {text} |")


def stood(args):
    run = args[0]
    pack = opt(args, "pack")
    over = float(opt(args, "over", "10"))
    svcs = services(pack) if pack else {}
    d = json.load(open(os.path.join(run, "audit.json"), encoding="utf-8"))
    calls = early = early_left_on_time = 0
    early_minutes = []
    extra = []
    held_calls = held_early = held_late_absorbed = held_extra = 0
    by_kind = defaultdict(lambda: [0, 0.0, 0.0])
    for sid, s in d["services"].items():
        stops = s.get("booked_stops", [])
        arr, dep = s.get("actual_arrivals", []), s.get("actual_departures", [])
        pk = svcs.get(sid, {}).get("stops", [])
        for i in range(1, len(stops) - 1):
            st = stops[i]
            if st.get("boundary") or i >= len(arr) or i >= len(dep) or arr[i] < 0 or dep[i] < 0:
                continue
            booked_arr = s["departure"] + st["minutes_from_origin"] * 60
            booked_halt = st["dwell_minutes"] * 60
            booked_dep = booked_arr + booked_halt
            halt = dep[i] - arr[i]
            calls += 1
            ahead = booked_arr - arr[i]
            if ahead > 60:
                early += 1
                early_minutes.append(ahead / 60)
                if abs(dep[i] - booked_dep) <= 60:
                    early_left_on_time += 1
            wait = float(pk[i].get("booked_wait_minutes", 0.0)) if i < len(pk) else 0.0
            if wait > 0:
                held_calls += 1
                if ahead > 60:
                    held_early += 1
                elif arr[i] - booked_arr > wait * 60 * 0.5:
                    held_late_absorbed += 1
                if halt > booked_halt + 60:
                    held_extra += 1
            k = by_kind["held call" if wait > 0 else "plain call"]
            k[0] += 1
            k[1] += booked_halt / 60
            k[2] += halt / 60
            if halt - booked_halt > over * 60:
                extra.append((halt - booked_halt, sid, st.get("name", code(st)), booked_halt, halt, -ahead))
    print(f"Run {os.path.basename(os.path.normpath(run))}: {calls} intermediate calls made")
    print()
    print("| | Calls | Booked halt, mean (min) | Halt stood, mean (min) |")
    print("|---|---:|---:|---:|")
    for name, (n, b, h) in sorted(by_kind.items()):
        print(f"| {name} | {n} | {b / max(1, n):.1f} | {h / max(1, n):.1f} |")
    print()
    print(f"Arrived more than 1 min ahead of booking: {early} calls ({100 * early / max(1, calls):.1f} %), "
          f"by {sum(early_minutes) / max(1, len(early_minutes)):.1f} min on average; of those, left within 1 min of "
          f"booking (\"arrived early, left on time\"): {early_left_on_time}")
    print(f"Calls with a booked hold: {held_calls}; arrived early {held_early}, arrived late by over half the hold "
          f"(absorbed) {held_late_absorbed}, stood over 1 min beyond the booked halt {held_extra}")
    print()
    print(f"Halts stood more than {over:.0f} min beyond booking: {len(extra)}")
    for x, sid, name, b, h, late in sorted(extra, reverse=True)[:15]:
        print(f"  {sid:5} {name}: booked {b / 60:.0f} min, stood {h / 60:.1f} (arrived {late / 60:+.1f} min against booking)")


if __name__ == "__main__":
    if len(sys.argv) < 3 or sys.argv[1] not in ("paper", "stood"):
        print(__doc__)
        sys.exit(2)
    {"paper": paper, "stood": stood}[sys.argv[1]](sys.argv[2:])
