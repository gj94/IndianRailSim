"""Puts whole days with things going wrong side by side (tools/disruption_day.gd writes them):
  python tools/disruption_day_table.py <folder>/none-1.json <folder>/few-1.json <folder>/bad-1.json ...
Lateness is a train's arrival at a call against the same arrival in the first day named (normally "none"),
so a day's own booked slack and lateness are not counted. Minutes throughout."""
import json, re, sys
from collections import Counter

NAMES = {"V": "Vande Bharat", "S": "superfast", "K": "superfast", "M": "mail/express", "L": "local", "P": "passenger", "E": "empty"}


def late(day, base):
    """train -> (at its last call, the worst at any call)"""
    found = {}
    for train, row in day["calls"].items():
        plain = base["calls"].get(train)
        if plain is None: continue
        gaps = [(a - b) / 60 for a, b in zip(row["real"], plain["real"]) if a >= 0 and b >= 0]
        if gaps: found[train] = (gaps[-1], max(gaps))
    return found


def share(values, at):
    values = sorted(values)
    return values[min(len(values) - 1, int(len(values) * at))] if values else 0.0


def title(train):
    letter = re.match(r"[A-Z]*", train).group()[:1]
    return NAMES.get(letter, letter or "?")


def main(paths):
    days = [json.load(open(p, encoding="utf-8")) for p in paths]
    base = days[0]
    print("The day compared with: %s seed %d" % (base["mode"], base["seed"]))
    for day in days:
        gaps = late(day, base)
        print("\n%s, seed %d: ended %s" % (day["mode"].upper(), day["seed"], day["ended"]))
        print("  trains %d, not finished %s, unsafe %d%s" % (len(day["calls"]), day["left"] or "none", len(day["unsafe"]), "" if not day["same"] and not day["other"] else ", recorded states the same %d (%d last digits), other %d" % (day["same"], day.get("last_digits", 0), len(day["other"]))))
        waits = sorted(((row[0] / 60, train, row) for train, row in day["waits"].items()), reverse=True)[:5]
        print("  longest waits: " + "; ".join("%s %.0f min till %02d:%02d on %s (%s)" % (train, m, row[1] // 3600 % 24, row[1] // 60 % 60, row[2], str(row[3])[:90]) for m, train, row in waits))
        kinds = Counter(row["kind"] for row in day["over"])
        going = Counter(row["kind"] for row in day["runs"])
        # The game keeps the last 50 that are over (control.gd KEEP_OVER); they are numbered through.
        drawn = max([row["number"] for row in day["over"] + day["runs"]], default=0)
        if kinds or going: print("  %d disruptions, the last %d that are over: %s%s" % (drawn, sum(kinds.values()), ", ".join("%s %d" % row for row in kinds.most_common()), "; not over at the end: " + str(dict(going)) if going else ""))
        if day is base: continue
        print("  %-14s %6s %8s %8s %8s %8s %10s %10s" % ("later, min", "trains", "mean", "half", "9 in 10", "most", "over 5", "over 30"))
        for name in sorted({title(t) for t in gaps}) + ["all"]:
            ends = [g[0] for t, g in gaps.items() if name in ("all", title(t))]
            print("  %-14s %6d %8.1f %8.1f %8.1f %8.1f %10d %10d" % (name, len(ends), sum(ends) / len(ends), share(ends, .5), share(ends, .9), max(ends), sum(e > 5 for e in ends), sum(e > 30 for e in ends)))
        worst = sorted(gaps.items(), key=lambda row: -row[1][0])[:5]
        print("  the latest: " + ", ".join("%s %s +%.0f" % (t, day["calls"][t]["name"], g[0]) for t, g in worst))
        # When the railway is over it: calls later than 10 minutes, by the hour of the day.
        hours = Counter(); all_of = Counter()
        for train, row in day["calls"].items():
            for a, b in zip(row["real"], base["calls"].get(train, {"real": []})["real"]):
                if a < 0 or b < 0: continue
                all_of[int(b // 3600)] += 1
                hours[int(b // 3600)] += a - b > 600
        print("  calls over 10 min later, %% by hour: %s" % " ".join("%02d:%d" % (h, round(100 * hours[h] / all_of[h])) for h in sorted(all_of)))


if __name__ == "__main__":
    main(sys.argv[1:])
