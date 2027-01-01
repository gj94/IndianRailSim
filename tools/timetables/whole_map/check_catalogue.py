"""check_catalogue.py: checks catalogue.json and prints its tables. Seconds; standard library only.
  python check_catalogue.py            faults, then the tables
  python check_catalogue.py --quiet    faults only
  python check_catalogue.py --legs     also every timed stretch that is tight or slack
Ends with code 1 if there is a fault. What it checks:
  the form (docs/whole-map/services.md); stations, portals and routes against the game's own
  data (railway.py), with changes of ends only where the route says so; calls in order and on
  the way; pairs (the return, or the rake's next working from the place it reaches); every timed stretch against the running-time model; where the rakes are left
  at the end of the day; and how full each single-track section would be."""
import collections
import json
import os
import re
import sys

import railway

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(railway.ROOT, "art", "timetables")
FIELDS = {"key", "pair", "name", "real", "class", "stock", "from", "to", "route", "calls", "times", "move", "must", "days", "evidence", "why", "engine", "runs", "worth"}
CLASSES = ["vb", "sf", "mail", "local"]
STOCK = {"lhb", "icf", "vb8", "vb16", "ab2", "tejas", "humsafar", "garibrath", "antyodaya", "ddeck", "memu3", "demu", "emu", "emu_chn", "lhb_wap4", "lhb_wap5",
         "lhb_wdp4", "lhb_wdp4b", "lhb_wdp4d", "lhb_vista", "icf_wdm3a", "icf_wdm3d", "icf_wag9", "wag9", "wag12", "vb8o", "vb16o"}
COLOURS = {"vb8o": "vb8", "vb16o": "vb16"}      # the orange Vande Bharat: another dress of the same kind
LIGHT = {"wag9", "wag12"}        # engines alone: no passengers, from yard to yard, so none of the rules for trains
YARDS = {"CLT", "SRR", "TCR", "ERS", "ALLP", "KYJ", "QLN", "TVC", "NCJ", "NIL", "TEN", "MDU", "CBE"}    # where the game keeps an engine
# A stretch may be this much quicker than the model (which is good to a few minutes only).
QUICK_SHARE, QUICK_MINUTES = 0.10, 4.0
# Where a train may end though no rake can stable there: it runs empty to a depot near by, as today.
EMPTY_AWAY = {"PGT": "CBE or SRR", "KTYM": "ERS or KYJ"}
# A made-up train must be believable (the coordinator's rule of 27 December 2026): long enough from end to end, not a mere
# hundred kilometres here unless it goes on beyond the map, between places where real trains start or end, chair cars by
# day and sleeping cars by night, with speed and calls as real trains of its class. Stopping trains are free of it.
LEAST_KM = {"vb": 300, "sf": 300, "mail": 200}
LEAST_ON_MAP = 100
CHAIR_CARS, DAY_TRAINS = {"vb8", "vb16", "vb8o", "vb16o", "tejas", "ddeck"}, {"lhb_vista"}
DAY_HOURS = (5 * 60, 23 * 60 + 30)
INTERCITY_KM = 550      # an Intercity has seats only whatever its coaches: by day, no longer than the real ones (16321 506 km, 12635 493 km)
# Kilometres beyond the last large station of the map, by the usual line; the time there is taken at BEYOND_KMH.
BEYOND = {("@N", "Mangaluru Central"): 221, ("@N", "Kannur"): 89, ("@C", "KSR Bengaluru"): 419, ("@C", "Chennai Central"): 497,
          ("@KUTR", "Coimbatore"): 240, ("@TMP", "Chennai Egmore"): 430,
          ("@TMP", "Tambaram"): 405, ("@TMP", "Tiruchirappalli"): 94, ("@TMP", "Puducherry"): 310, ("@TMP", "Kacheguda"): 1210, ("@TMP", "Howrah"): 2090,
          ("@C", "Hazrat Nizamuddin"): 2610, ("@KUTR", "SMVT Bengaluru"): 375, ("@MES", "Rameswaram"): 161, ("@PCO", "Tiruchendur"): 61, ("@PYM", "Tuticorin"): 29}
BEYOND_KMH = 72
FEWEST = 4      # trains a day that every kind of engine or unit should have
UNFIT = {"emu"}         # the first suburban EMU: emu_chn runs instead of it
CITY = {"emu_chn"}      # too wide for lines without the second list of close tracks (docs/chennai/emu.md), which comes with the line to Chennai Beach
GAPS = [("Kozhikode - Shoranur", "CLT", "KUL"), ("Shoranur - Thrissur", "WKI", "MGK"), ("Thrissur - Ernakulam", "AWY", "KLMR"),
        ("Ernakulam - Kottayam", "ETM", "KFQ"), ("Kottayam - Kayamkulam", "CGV", "CGY"), ("Ernakulam - Alappuzha *", "TNU", "KUMM"),
        ("Alappuzha - Ambalappuzha *", "PUPR", "AMPA"), ("Kayamkulam - Kollam", "OCR", "KPY"), ("Kollam - Thiruvananthapuram", "IRP", "MYY"),
        ("Thiruvananthapuram - Nagercoil *", "NEM", "BRAM"), ("Shoranur - Palakkad", "PLL", "MNY"), ("Palakkad - Coimbatore", "KJKD", "WRA"),
        ("Shoranur - Nilambur *", "VDKS", "VPZ"), ("Thrissur - Guruvayur *", "AMLR", "GUV"), ("Nagercoil - Tirunelveli", "DYS", "VLY"),
        ("Tirunelveli - Madurai", "CVP", "KPM"), ("Madurai - Dindigul", "KQN", "ABI"), ("Palakkad - Pollachi *", "PDGM", "VDK"),
        ("Pollachi - Palani *", "UDT", "MVRD"), ("Palani - Dindigul *", "CHPT", "ODC"), ("Pollachi - Podanur *", "CVM", "NLPM")]


def pack_flow(r, name):
    """The same counts for a planned day, from its stops: gap -> {class: trains}, gap -> {hour: trains}."""
    services = railway.load(os.path.join(ART, name))["services"]
    flow, hours = collections.defaultdict(collections.Counter), collections.defaultdict(collections.Counter)
    for s in services:
        # Trials keep the id K1; its class is local.
        cls = {"V": "vb", "S": "sf", "M": "mail"}.get(s["id"][0], "local")
        codes = [(q["block"].split("_P")[0], q) for q in s["stops"]]
        for (a, qa), (b, _) in zip(codes, codes[1:]):
            if a != b:
                way = r.way(a, b)
                for g, x, y in GAPS:
                    for p, q in ((x, y), (y, x)):
                        if any(m == p and n == q for m, n in zip(way, way[1:])):
                            flow[g][cls] += 1
    return flow, len(services)


def believable(r, rows, runs):
    """The faults of the made-up trains, by the rule above."""
    faults, figures = [], {}
    ends = {n for x in rows if x["real"] for n in (x["from"], x["to"])}
    for x in rows:
        if x["key"] not in runs or x["class"] == "local":
            continue
        seq = r.expand(x["route"])[0]
        km = r.km(seq)
        km = km / 1000 if km > 3000 else km
        called = [c for c, _ in runs[x["key"]] if c in r.called(x, seq)]
        t = [m for _, m in runs[x["key"]]]
        figures[x["key"]] = (km, km / ((t[-1] - t[0]) / 60), km / max(1, len(called) - 1), t[0], t[-1])
    span = {}
    for x in rows:
        if x["real"] and x["key"] in figures and figures[x["key"]][0] >= 60:
            span.setdefault(x["class"], []).append(figures[x["key"]])
    for x in rows:
        if x["real"] or x["key"] not in figures or x["evidence"] != "invented":
            continue
        km, speed, apart, start, end = figures[x["key"]]
        def bad(text):
            faults.append("%s: not believable: %s" % (x["key"], text))
        whole = km
        for i, place in ((0, x["from"]), (-1, x["to"])):
            p = x["route"][i]
            if place not in ends:
                bad("no real train starts or ends at %s" % place)
            if p.startswith("@"):
                more = BEYOND.get((p, place))
                if more is None:
                    more = 0 if x["key"].endswith("R") else None    # the other way of a real train: its length is real
                if more is None:
                    bad("no distance known from %s to %s" % (p, place))
                    continue
                whole += more
                start, end = (start - more / BEYOND_KMH * 60, end) if i == 0 else (start, end + more / BEYOND_KMH * 60)
        real_return = x["key"][-1] in "RU"
        if whole < LEAST_KM[x["class"]] and not real_return:
            bad("%d km from end to end, at least %d" % (whole, LEAST_KM[x["class"]]))
        if whole == km and km < LEAST_ON_MAP and not real_return:
            bad("only %d km" % km)
        if x["pair"] not in runs:
            bad("no return")
        shift = 1440 * (start // 1440)
        by_day = DAY_HOURS[0] <= start - shift and end - shift <= DAY_HOURS[1]
        seats = x["stock"] in CHAIR_CARS | DAY_TRAINS or "Intercity" in x["name"]
        if "Intercity" in x["name"] and whole > INTERCITY_KM:
            bad("an Intercity over %d km" % whole)
        if seats and not by_day:
            bad("seats only, but from %02d:%02d to %02d:%02d" % (*divmod(int(start) % 1440, 60), *divmod(int(end) % 1440, 60)))
        if not seats and by_day and not real_return:
            bad("sleeping cars by day only")
        speeds, spaces = (sorted(f[i] for f in span[x["class"]]) for i in (1, 2))
        few = len(speeds) // 20     # the odd ones at either end do not count
        low, high, near = speeds[few], speeds[-1 - few], spaces[few]
        if not low <= speed <= high:
            bad("%d km/h over the map, real ones %d to %d" % (speed, low, high))
        if apart < near:
            bad("a call every %d km, real ones %d at least" % (apart, near))
    if "--believable" in sys.argv:
        for x in rows:
            if not x["real"] and x["evidence"] == "invented" and x["key"] in figures:
                print(x["key"], x["stock"], "%d km here, %d km/h, a call every %d km" % figures[x["key"]][:3])
        print({c: (len(v), "%d-%d km/h" % (min(f[1] for f in v), max(f[1] for f in v))) for c, v in span.items()})
    return faults


def main():
    r = railway.Railway()
    data = railway.load(os.path.join(HERE, "catalogue.json"))
    rows = data["services"]
    faults, notes = [], []
    keys = collections.Counter(x["key"] for x in rows)
    by_key = {x["key"]: x for x in rows}
    faults += ["%s: the key is used %d times" % (k, n) for k, n in keys.items() if n > 1]
    runs, legs_out = {}, []
    for x in rows:
        k = x["key"]
        def bad(text):
            faults.append("%s: %s" % (k, text))
        if set(x) - {"light"} != FIELDS:
            bad("fields missing or unknown: %s" % sorted((set(x) - {"light"}) ^ FIELDS))
        if (x["stock"] in LIGHT) != (x.get("light") is True) or x.get("light") and (x["class"] != "local" or not {x["route"][0], x["route"][-1]} <= YARDS or x["calls"] != [x["route"][0], x["route"][-1]]):
            bad("a light engine is of class local, from yard to yard, calls there only, and says so")
            continue
        if x["class"] not in CLASSES or x["must"] not in ("must", "want", "spare") or x["evidence"] not in ("published", "pattern", "invented"):
            bad("class, must or evidence is not one of the agreed words")
        e = x["engine"]
        if e is not None and (set(e) != {"class", "when", "until", "source", "why"} or e["when"] not in ("now", "past", "invented") or not e["why"] or not e["class"]
                              or (e["until"] and e["when"] != "past") or (not e["source"] and e["when"] != "invented")
                              or (e["source"] and not e["source"].startswith("https://"))):
            bad("its engine entry is not in the agreed form")
        if e is not None and x["pair"] in by_key and by_key[x["pair"]]["pair"] == k and by_key[x["pair"]]["stock"] != x["stock"]:
            bad("another stock than its pair")
        if x["stock"] not in STOCK:
            bad("no stock " + x["stock"])
        if (x["evidence"] == "invented") != (x["real"] is None) and x["evidence"] != "pattern":
            bad("evidence and real number do not agree")
        if not 0 <= x["days"] <= 7 or (x["days"] == 0) != (x["evidence"] == "invented"):
            bad("days do not agree with the evidence")
        if not x["why"] or not x["from"] or not x["to"] or not x["name"] or not isinstance(x["move"], int):
            bad("an empty field")
        seq, marks, error = r.expand(x["route"])
        if error:
            bad(error)
            continue
        if x["pair"] not in by_key:
            bad("its pair %s is not in the list" % x["pair"])
        else:
            y = by_key[x["pair"]]
            end = x["route"][-1].strip("~!")
            if y["route"][0].strip("~!") != end:
                bad("its return %s starts at %s, not %s" % (y["key"], y["route"][0], end))
        called = [c for c in seq if c in r.called(x, seq)]
        if x["calls"] != "all":
            if [c for c in x["calls"] if c not in seq]:
                bad("calls off its way: %s" % [c for c in x["calls"] if c not in seq])
            elif x["calls"] != called:
                bad("calls out of order")
            for c in x["calls"]:
                if c in r.station and (not r.station[c]["open"] or r.station[c].get("cabin")):
                    bad("calls at %s, which has no platform in use" % c)
        for i, m in marks.items():
            if m in ("call", "reverse") and seq[i] not in called:
                bad("the route calls at %s, the calls do not" % seq[i])
        for i in (0, -1):
            p = x["route"][i].strip("~!")
            if p not in x["times"]:
                bad("no time at %s" % p)
            if not p.startswith("@") and p not in r.depots and p not in EMPTY_AWAY:
                bad("starts or ends at %s, where no rake can be kept" % p)
        if len(x["times"]) < min(4, len(called) + sum(p.startswith("@") for p in x["route"])):
            bad("fewer than two times between its ends")
        if any(not re.fullmatch(r"[0-2]\d:[0-5]\d", t) for t in x["times"].values()) or any(c not in seq and c not in x["route"] for c in x["times"]):
            bad("a time that is malformed or off its way")
            continue
        runs[k], legs = r.schedule(x)
        if [c for c, _ in runs[k] if c in x["times"]] and len(legs) != len(x["times"]) - 1:
            bad("its times are out of order along the way")
        total = runs[k][-1][1] - runs[k][0][1]
        if total > 1440 or total <= 0:
            bad("journey of %d minutes" % total)
        for a, b, have, need in legs:
            if have < need * (1 - QUICK_SHARE) - QUICK_MINUTES:
                bad("%s - %s in %d minutes: the model needs %d" % (a, b, have, need))
            legs_out.append((have - need, have / max(need, 1), k, a, b, have, need))
    faults += believable(r, rows, runs)
    kinds = collections.Counter(COLOURS.get(x["stock"], x["stock"]) for x in rows)
    unfit = UNFIT if "MSB" in r.station else UNFIT | CITY
    faults += ["only %d trains of the kind %s" % (kinds[s], s) for s in sorted(STOCK - unfit - LIGHT - set(COLOURS)) if kinds[s] < FEWEST]
    faults += ["%d trains of the kind %s, which does not fit" % (kinds[s], s) for s in sorted(unfit) if kinds[s]]
    same = collections.defaultdict(list)
    for x in rows:
        if x["class"] != "local" and x["must"] != "spare":
            same[(x["name"], x["from"], x["to"])].append(x["key"])
    notes += ["the same name, start and end: " + ", ".join(v) for v in same.values() if len(v) > 1]
    print("%d services: %d faults" % (len(rows), len(faults)))
    print("\n".join("  " + f for f in faults))

    # Where no rake can be kept, what leaves before anything has come in has stood there overnight.
    for place, away in EMPTY_AWAY.items():
        moves = []
        for x in rows:
            if x["key"] in runs and x["must"] != "spare":
                if x["route"][0] == place:
                    moves.append((runs[x["key"]][0][1] % 1440, 1, x))
                if x["route"][-1] == place:
                    moves.append((runs[x["key"]][-1][1] % 1440 + 10, 0, x))
        kinds, short = collections.Counter(), []
        for t, out, x in sorted(moves, key=lambda m: m[:2]):
            kinds[x["stock"]] += -1 if out else 1
            if kinds[x["stock"]] < 0:
                kinds[x["stock"]] = 0
                short.append("%s %s %s" % (x["key"], x["times"][place], x["stock"]))
        notes.append("%s has no depot (%s near by), %d roads: %d rakes start there before one has come in: %s" % (place, away, r.station[place]["roads"], len(short), ", ".join(short)))
    print("\n".join("  note: " + n for n in notes))

    # The rakes: what each place has sent out and taken in by the end of the day.
    left = collections.Counter()
    for x in rows:
        for i, n in ((0, -1), (-1, 1)):
            p = x["route"][i].strip("~!")
            if not p.startswith("@"):
                left[(p, x["stock"])] += n
    unequal = {k: n for k, n in left.items() if n}
    print("\nRakes gained (+) or lost (-) in the day by a place: %s" % (", ".join("%s %s %+d" % (p, s, n) for (p, s), n in sorted(unequal.items())) or "none"))
    if "--legs" in sys.argv:
        print("\nTimed stretches more than half as long again as the model, and over 30 minutes more:")
        for d, share, k, a, b, have, need in sorted(legs_out, reverse=True):
            if share > 1.5 and d > 30:
                print("  %-8s %s - %s %d min, model %d" % (k, a, b, have, need))
        print("Quicker than the model by 3 minutes or more:")
        for d, share, k, a, b, have, need in sorted(legs_out):
            if d < -3:
                print("  %-8s %s - %s %d min, model %d" % (k, a, b, have, need))
    if "--quiet" in sys.argv:
        raise SystemExit(1 if faults else 0)

    count = lambda f: collections.Counter(f(x) for x in rows)
    print("\nclass", dict(count(lambda x: x["class"])), "\nmust", dict(count(lambda x: x["must"])), "\nevidence", dict(count(lambda x: x["evidence"])))

    # Trains over each corridor, both ways together.
    flow, hours, real = (collections.defaultdict(collections.Counter) for _ in range(3))
    for x in rows:
        run = runs.get(x["key"], [])
        for (a, ta), (b, _) in zip(run, run[1:]):
            for g, p, q in GAPS:
                if (a, b) in ((p, q), (q, p)):
                    flow[g][x["class"]] += 1
                    flow[g][x["must"]] += 1
                    hours[g][int(ta % 1440) // 60] += 1
                    if x["real"]:
                        real[g][x["class"]] += x["days"] / 7.0
    old, n_old = pack_flow(r, "kerala-round-the-clock.json")
    print("\nTrains a day over each corridor, both ways together (vb/sf/mail/local). * = single line")
    print("%-34s %-22s %-22s %-22s %s" % ("", "this list", "present day (%d)" % n_old, "real, average day", "without spare"))
    for g, _, _ in GAPS:
        f = lambda c: "%4d  %s" % (sum(round(c[k]) for k in CLASSES), "/".join(str(round(c[k])) for k in CLASSES))
        print("%-34s %-22s %-22s %-22s %4d" % (g, f(flow[g]), f(old[g]), f(real[g]), flow[g]["must"] + flow[g]["want"]))
    print("\nThis list by the hour of passing\n%-34s" % "" + "".join("%3d" % h for h in range(24)))
    for g, _, _ in GAPS:
        print("%-34s" % g + "".join("%3d" % hours[g][h] for h in range(24)))

    # Trains on the move, by the times of the list.
    alive = [0] * 1440
    for k, run in runs.items():
        for m in range(int(run[0][1]), int(run[-1][1]) + 1):
            alive[m % 1440] += 1
    # The published times carry far more slack than the game's day may: the same trains with a tenth
    # over the running time, kept to their time at the point nearest the middle of the journey.
    brisk = {}
    for which in ("all", "without the spare ones"):
        brisk[which] = [0] * 1440
        for x in rows:
            run = runs.get(x["key"])
            if run is None or (which != "all" and x["must"] == "spare"):
                continue
            legs = r.schedule(x)[1]
            need = 1.1 * sum(l[3] for l in legs)
            half, done, at = need / 2, 0.0, run[0][1]
            if need < run[-1][1] - run[0][1]:
                for a, b, have, m in legs:
                    if done + 1.1 * m >= half:
                        break
                    done, at = done + 1.1 * m, at + have
                start = at - done
            else:
                start, need = run[0][1], run[-1][1] - run[0][1]
            for m in range(int(start), int(start + need) + 1):
                brisk[which][m % 1440] += 1
    peak = max(alive)
    print("\nTrains running at once: most %d at %02d:%02d; by the hour %s" % (peak, alive.index(peak) // 60, alive.index(peak) % 60, " ".join(str(max(alive[h * 60:h * 60 + 60])) for h in range(24))))

    for which, v in brisk.items():
        print("  with 10%% of slack only, %s: most %d; by the hour %s" % (which, max(v), " ".join(str(max(v[h * 60:h * 60 + 60])) for h in range(24))))

    # Single track: a section runs between two places where trains can cross.
    print("\nSingle track: the section with the most of the day taken on each stretch, trains by it, minutes taken\n"
          "(running time + 3 minutes a train), share of the day, of its fullest three hours, and pairs of opposing\n"
          "trains that would meet inside a section at the listed times (each needs a few minutes' shift or a wait)")
    use = collections.defaultdict(list)
    for x in rows:
        run = [p for p in runs.get(x["key"], []) if p[0][0] != "@"]
        i = 0
        while i < len(run) - 1:
            if not r.single(run[i][0], run[i + 1][0]):
                i += 1
                continue
            j = i + 1
            while j < len(run) - 1 and r.station[run[j][0]]["roads"] < 2 and r.single(run[j][0], run[j + 1][0]):
                j += 1
            a, b = run[i][0], run[j][0]
            way = [c for c, _ in run[i:j + 1]]
            inside = [c for c in way if c in r.called(x, way)]
            use[tuple(sorted((a, b)))].append((run[i][1], run[i][1] + r.minutes(x["class"], way, inside), a < b, x["key"]))
            i = j
    groups = collections.defaultdict(list)
    for (a, b), v in use.items():
        line = r.station[a]["line"] or r.station[b]["line"]
        if not line:
            line = "Ernakulam - Ambalappuzha" if r.station[a]["s"] < r.station["KYJ"]["s"] else "Thiruvananthapuram - Nagercoil"
        taken = sum(e - s + 3 for s, e, _, _ in v)
        by = [0.0] * 1440
        for s, e, _, _ in v:
            for m in range(int(s), int(e) + 3):
                by[m % 1440] += 1
        ring = by + by[:180]
        busiest = max(sum(ring[m:m + 180]) for m in range(0, 1440, 10)) / 180
        meets = sum(1 for p in range(len(v)) for q in range(p) if v[p][2] != v[q][2] and any(v[p][0] < v[q][1] + d and v[q][0] + d < v[p][1] for d in (-1440, 0, 1440)))
        groups[line].append((taken, a, b, len(v), busiest, meets))
    for line, v in sorted(groups.items()):
        t, a, b, n, busiest, _ = max(v)
        print("  %-32s %s-%s: %d trains, %d min, %d%% of the day, %d%% of three hours; room for %d at 60%% of the day; meets on the whole stretch %d" % (line, a, b, n, t, 100 * t / 1440, 100 * busiest, 0.6 * 1440 * n / t, sum(x[5] for x in v)))
        firm = max((sum(e - s + 3 for s, e, _, k in use[(p, q)] if by_key[k]["must"] != "spare"), sum(by_key[k]["must"] != "spare" for _, _, _, k in use[(p, q)])) for _, p, q, _, _, _ in v)
        print("  %-32s without the spare ones: %d trains, %d%% of the day" % ("", firm[1], 100 * firm[0] / 1440))
    raise SystemExit(1 if faults else 0)


if __name__ == "__main__":
    main()
