"""A candidate day with the Madurai and Pollachi services beside the installed day (docs/extension-plan.md, section 13).

  py -I tools/extension_day_report.py <run folder> [<run folder> ...] [--against=<audit.json or run folder>] [--new]
For each run: finished and events; punctuality by class for the day's own services, for the new
ones and for all; the longest waits; the day's own services that end most later or earlier than
in --against (default: the installed day's audit, the delayed one for a run with a K1 delay).
--new adds one line per new service: booked and actual times, lateness, waits.
Read-only."""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DAY = os.path.join(ROOT, "data", "timetables", "round_the_clock")
OWN = {s["id"] for s in json.load(open(os.path.join(ROOT, "art", "timetables", "kerala-round-the-clock.json"), encoding="utf-8"))["services"]}
LIMIT = {"V": 10, "S": 20, "M": 30, "L": 45, "K": 45}
NAMES = {"V": "Vande Bharat", "S": "Superfast", "M": "Mail", "L": "Local"}
LINE_B = {"PGTN", "PDGM", "VDK", "KLGD", "MMDA", "MXM", "ANM", "POY", "GMGM", "UDT", "PLNI", "ODC", "API", "CNV", "CVM", "CIM"}


def load(path):
    if os.path.isdir(path):
        path = os.path.join(path, "audit.json")
    return json.load(open(path, encoding="utf-8"))


def late(s):
    end = s["booked_stops"][-1]
    if not s["actual_arrivals"] or s["actual_arrivals"][-1] < 0:
        return None
    return (s["actual_arrivals"][-1] - s["departure"] - end["minutes_from_origin"] * 60) / 60


def figures(d, ids):
    out = []
    for c in "VSML":
        got = [(late(d["services"][i]), i) for i in ids if (i[0] == c or (c == "L" and i == "K1"))]
        ran = [(x, i) for x, i in got if x is not None]
        if not got:
            continue
        if not ran:
            out.append(f"{NAMES[c]}: none of {len(got)} ended")
            continue
        worst = max(ran)
        out.append(f"{NAMES[c]} {len(ran)}/{len(got)}: within {LIMIT[c]} min {100 * sum(x <= LIMIT[c] for x, _ in ran) / len(got):.0f}%, mean {sum(max(0, x) for x, _ in ran) / len(ran):.1f}, worst {worst[0]:.0f} ({worst[1]})")
    return out


def clock(t):
    return f"{int(t // 3600):02d}:{int(t % 3600 // 60):02d}"


def line_of(s):
    codes = {b["block"].split("_P")[0] for b in s["booked_stops"]}
    return "Pollachi" if codes & LINE_B else "Madurai"


def report(path, against, each):
    d = load(path)
    a = d["audit"]
    print(f"== {path}: {a['finished']} of {a['total']} finished, {len(a['events'])} events, clock {clock(a['clock'])}, peak {a['peak_active']}, longest wait {a['maximum_wait'] / 60:.1f} min, {a['wall_seconds']:.0f} s of running")
    if a["finished"] != a["total"]:
        print("  ", a["report"][:300])
    ids = list(d["services"])
    own, new = [i for i in ids if i in OWN], [i for i in ids if i not in OWN]
    for label, group in (("the day's own", own), ("new", new), ("new, Madurai line", [i for i in new if line_of(d["services"][i]) == "Madurai"]), ("new, Pollachi line", [i for i in new if line_of(d["services"][i]) == "Pollachi"])):
        if group:
            ended = [x for x in (late(d["services"][i]) for i in group) if x is not None]
            print(f"  {label} ({len(group)}, mean lateness {sum(max(0, x) for x in ended) / max(1, len(ended)):.2f} min, waits {sum(d['services'][i]['wait_seconds'] for i in group) / 3600:.1f} h):")
            for row in figures(d, group):
                print("     ", row)
    waits = sorted(d["station_waits"] + d["signal_waits"], key=lambda w: -w["seconds"])
    print(f"  waits over 20 / 30 min: {sum(w['seconds'] > 1200 for w in waits)} / {sum(w['seconds'] > 1800 for w in waits)}")
    for label, some in (("all", waits[:6]), ("new services", [w for w in waits if w["id"] not in OWN][:10])):
        print(f"  longest waits, {label}:")
        for w in some:
            why = sorted(w["reasons"].items(), key=lambda r: -r[1])[:2]
            print(f"      {w['seconds'] / 60:5.1f} {w['id']} {w['station']} {w['signal_id']}: " + "; ".join(f"{r[:110]} ({t / 60:.0f})" for r, t in why))
    if own:
        ref = load(against or os.path.join(DAY, "disturbed-audit.json" if a["delay"] and a["delay_service"] == "K1" else "audit.json"))
        print("  installed day:")
        for row in figures(ref, [i for i in ref["services"]]):
            print("     ", row)
        diff = sorted(((late(d["services"][i]) or 0) - (late(ref["services"][i]) or 0), i) for i in own if i in ref["services"])
        same = sum(abs(x) < 0.05 for x, _ in diff)
        print(f"  the day's own against it: {same} end at the same second, {sum(abs(x) > 5 for x, _ in diff)} over 5 min apart; later: " + ", ".join(f"{i} {x:+.0f}" for x, i in diff[::-1][:10]) + "; earlier: " + ", ".join(f"{i} {x:+.0f}" for x, i in diff[:8]))
    if each:
        for i in sorted(new, key=lambda i: d["services"][i]["departure"]):
            s = d["services"][i]
            end = s["departure"] + s["booked_stops"][-1]["minutes_from_origin"] * 60
            x = late(s)
            left = s["actual_departures"][0] if s["actual_departures"] else -1
            print(f"  {i} {clock(s['departure'])}-{clock(end)} left {'+%.0f' % ((left - s['departure']) / 60) if left >= 0 else 'never'}, ended {'%+.0f' % x if x is not None else 'NOT'}, waits {s['wait_seconds'] / 60:.0f} (longest {s['max_wait_seconds'] / 60:.0f})  {s['name']}")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        print(__doc__)
        sys.exit(2)
    ref = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--against=")), "")
    for p in args:
        report(p, ref, "--new" in sys.argv)
