"""Long waits of a made (or trial) day of Kerala Round the Clock, with their causes.

Usage: py -I tools/new_day_waits.py <run folder or audit.json> [--over=20] [--top=4]

For every station or signal wait over --over minutes: the train, its class, where,
when it stood (actual arrival/departure at that call), how late it arrived against
its booking, and the causes the dispatcher gave, largest first ("Expect a wait at X
until Y overtakes", block or route conflicts). For each train named in a cause, its
own lateness when it reached that station. Then counts over 10 / 20 / 30 minutes.
Read-only.
"""
import json
import os
import re
import sys


def clock(seconds):
    s = int(round(seconds)) % 86400
    return f"{s // 3600:02d}:{s % 3600 // 60:02d}"


def load(path):
    if os.path.isdir(path):
        path = os.path.join(path, "audit.json")
    return json.load(open(path, encoding="utf-8"))


ID = re.compile(r"\(([A-Z]+\d+|K1)\)")


def lateness_at(svc, code):
    """(actual arrival, minutes late) of a service at the first call at a station code."""
    for i, stop in enumerate(svc.get("booked_stops", [])):
        if str(stop.get("block", "")).split("_")[0] == code:
            arr = svc["actual_arrivals"][i] if i < len(svc.get("actual_arrivals", [])) else -1
            if arr is None or arr < 0:
                return None, None
            booked = svc["departure"] + stop.get("minutes_from_origin", 0) * 60
            return arr, (arr - booked) / 60
    return None, None


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    over = 20.0
    top = 4
    for a in sys.argv[1:]:
        if a.startswith("--over="):
            over = float(a.split("=", 1)[1])
        if a.startswith("--top="):
            top = int(a.split("=", 1)[1])
    data = load(args[0])
    svcs = data["services"]
    waits = [("station", w) for w in data["station_waits"]] + [("signal", w) for w in data["signal_waits"]]
    waits = [x for x in waits if x[1]["seconds"] > over * 60]
    waits.sort(key=lambda x: -x[1]["seconds"])
    for kind, w in waits:
        s = svcs[w["id"]]
        c = w["call"]
        stops = s.get("booked_stops", [])
        arr = s["actual_arrivals"][c] if c < len(s.get("actual_arrivals", [])) else -1
        dep = s["actual_departures"][c] if c < len(s.get("actual_departures", [])) else -1
        late = ""
        dwell = ""
        if c < len(stops):
            booked = s["departure"] + stops[c].get("minutes_from_origin", 0) * 60
            if arr is not None and arr >= 0:
                late = f" late {(arr - booked) / 60:+.0f}"
            dwell = f" booked dwell {stops[c].get('dwell_minutes', 0):.0f}"
        code = w["station"]
        print(f"{w['seconds'] / 60:5.1f} {kind:7} {w['id']:5} {s['journey'].get('category', ''):10} at {code:10} "
              f"{clock(arr) if arr is not None and arr >= 0 else '--:--'}-{clock(dep) if dep is not None and dep >= 0 else '--:--'}"
              f"{late}{dwell}  ({s['journey'].get('origin', '')} - {s['journey'].get('destination', '')}, leaves {clock(s['departure'])})")
        # Merge the causes by the train they name.
        by = {}
        for r, v in w["reasons"].items():
            m = ID.findall(r)
            kind_r = "overtake" if "overtakes" in r else ("crossing" if "cross" in r.lower() else ("block" if r.startswith("Block") else ("route" if "route" in r.lower() else "other")))
            key = (kind_r, ",".join(m) if m else r[:60])
            by[key] = by.get(key, 0) + v
        for (kind_r, who), v in sorted(by.items(), key=lambda kv: -kv[1])[:top]:
            extra = ""
            for t in who.split(","):
                if t in svcs:
                    a2, l2 = lateness_at(svcs[t], code.split("_")[0])
                    if a2 is not None:
                        extra += f" [{t} {svcs[t]['journey'].get('category', '')} there {clock(a2)} late {l2:+.0f}]"
                    else:
                        extra += f" [{t} {svcs[t]['journey'].get('category', '')}]"
            print(f"        {v / 60:5.1f} {kind_r:8} {who}{extra}")
    sw = data["station_waits"]
    print("station waits over 10/20/30 min:", *[len([w for w in sw if w["seconds"] > m * 60]) for m in (10, 20, 30)],
          " all waits over 20/30:", len([1 for _, w in waits if w["seconds"] > 1200]), len([1 for _, w in waits if w["seconds"] > 1800]))


if __name__ == "__main__":
    main()
