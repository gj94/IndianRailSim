"""Book observed station waits into the schedules of lower-category trains.

Indian working timetables build crossing and overtaking waits into slower
trains' booked times, so a passenger held in a loop for an express is still
"on time". This takes a timetable pack and the audit of a completed normal
run, and adds each long station wait of the chosen categories to that call's
booked dwell (rounded up to whole minutes), shifting the rest of that train's
schedule later. Faster categories keep their timings.

Usage:
  py -I tools/book_observed_waits.py --pack P --audit A --output OUT
      [--categories local,mail] [--min-seconds 120]

The output is a new candidate pack: run it again to confirm the result.
"""
import argparse
import copy
import json
import math
import sys
from pathlib import Path


def booked_waits(audit, sid, min_seconds):
    """Station waits for one service, summed per call index."""
    waits = {}
    for row in audit.get("station_waits", []):
        if row["id"] != sid or row["seconds"] < min_seconds:
            continue
        waits[row["call"]] = waits.get(row["call"], 0.0) + row["seconds"]
    return waits


def book(pack, audit, categories, min_seconds, exclude=()):
    result = copy.deepcopy(pack)
    changes = []
    for service in result["services"]:
        category = service.get("journey", {}).get("category", "")
        if category not in categories:
            continue
        stops = service["stops"]
        added = 0.0
        last = len(stops) - 1
        waits = booked_waits(audit, service["id"], min_seconds)
        for i, stop in enumerate(stops):
            stop["minutes_from_origin"] = round(stop["minutes_from_origin"] + added, 6)
            # Origin and terminus waits aren't en-route holds: the origin
            # wait is a late start and the terminus has no onward departure.
            if i in (0, last) or i not in waits or stop["block"].split("_")[0] in exclude:
                continue
            extra = math.ceil(waits[i] / 60.0)
            stop["dwell_minutes"] = stop.get("dwell_minutes", 1.0) + extra
            added += extra
            changes.append({"id": service["id"], "call": i, "station": stop.get("name", stop["block"]),
                            "observed_seconds": round(waits[i], 1), "booked_extra_minutes": extra})
    result["provenance"] = {**pack.get("provenance", {}), "booked_waits": {
        "categories": sorted(categories), "min_seconds": min_seconds, "calls": len(changes)}}
    return result, changes


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--pack", type=Path, required=True)
    parser.add_argument("--audit", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--categories", default="local,mail")
    parser.add_argument("--min-seconds", type=float, default=120.0)
    parser.add_argument("--exclude-stations", default="", help="comma-separated station codes left unbooked")
    args = parser.parse_args(argv)
    pack = json.loads(args.pack.read_text(encoding="utf-8"))
    audit = json.loads(args.audit.read_text(encoding="utf-8"))
    if audit["audit"]["finished"] != audit["audit"]["total"] or audit["audit"]["events"]:
        parser.error("The audited run did not safely complete every service")
    categories = {c.strip() for c in args.categories.split(",") if c.strip()}
    exclude = {c for c in args.exclude_stations.split(",") if c}
    result, changes = book(pack, audit, categories, args.min_seconds, exclude)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for c in changes:
        print(f"{c['id']:6s} {c['station']:28s} waited {c['observed_seconds'] / 60:5.1f} min -> +{c['booked_extra_minutes']} min booked")
    print(f"{len(changes)} calls booked into {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
