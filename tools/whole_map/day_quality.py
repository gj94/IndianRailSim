"""Is a planned day good? What the owner would call silly or lifeless, read from the pack in seconds.

  py -I tools/whole_map/day_quality.py <pack.json> [<pack.json> ...]
      one verdict table (pass / look / fail), the packs side by side
  ... --details[=check,check]   the findings of every check that is not a pass, or of those named, worst first
  ... --most=12                 findings shown a check (0: all)
  ... --train=K1                one train: every station with its times, who passes it and whom it meets
  ... --station=TCR             everything booked at one station
  ... --json=<file>             all of it for another tool
  ... --passing=<file>          the planner's true times at every station, for the first pack. Without it the time of a
                                train that passes without a call is an estimate; what rests on one is marked so and
                                does not count for the verdict
Needs tools/whole_map/railway.json of the same map (tools/whole_map/export_railway.gd makes it).
Runs too fast for their engine and blocks too close need the engine's own physics: tools/check_day_pack.gd.

pass: nothing to say. look: some of it is there, worth a glance, not a reason to refuse the day.
fail: more or worse than the present day, or against the owner's rules. The limits are in LIMITS below,
each with where it comes from. Read-only."""
import collections
import json
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from day_model import CLASSES, CLASS_NAME, CLEAR_AFTER, DEPOT_LEAD, OTHER_LEAD, Day, hhmm  # noqa: E402

# (look above, fail above) the count or figure of each check.
LIMITS = {
    "small_halts": (0, 12),      # stands over 15 min at a small station; one over 20 fails at once (the owner's limit)
    "no_reason": (4, 20),        # stands of 5 min and more at a small station with nobody passing or met
    "major_halts": (4, 25),      # stands over 20 min at a major station; one over 30 fails at once
    "wrong_slack": (6, 25),      # booked waits at halts and two-road stations, where a train stands on the running line
    "slow_running": (6, 25),     # runs booked 6 min and more slower than that kind of train usually gets, not into a major station
    "standing_share": (12, 45),  # trains whose booked waits are over one and a half times their class's share of the
                                 # journey (15/10/5 %, docs/timetable-realism.md)
    "same_road": (10, 60),       # two trains booked to stand on one road at once for 2 min and more, another one free
    "no_road": (0, 4),           # more trains at a station than it has roads for them
    "short_expresses": (4, 14),  # expresses that run under 150 km and stay on the map
    "odd_ends": (0, 2),          # expresses that start or end at a small station of the map
    "names": (4, 12),            # a train that does not start or end where its name says; the same train twice
    "bunched": (12, 40),         # trains of one kind close behind each other with a long gap after
    "empty_hours": (6, 20),      # gaps with no train at all on a stretch by day
    "balance": (2, 10),          # places where a kind of train starts more often than it arrives, or the other way
    "few_of_kind": (0, 0),       # kinds of locomotive or trainset the game has with fewer than four trains (the owner's wish)
    "bare_starts": (0, 3),       # rakes starting where there is no depot, more than could have stood there overnight
    "speeds": (3, 10),           # journeys far faster or slower than their class
    "passed_often": (6, 25),     # trains passed too many times for their journey
    "passed_twice": (0, 5),      # held twice for the same train
    "slower_first": (0, 2),      # a faster train booked to be passed by a slower
    "single_line": (0, 0),       # two trains met on a single line with no crossing place
    "tight_meets": (3, 15),      # crossings with under a minute to spare (docs/tt-builder-check.md); by the plan's own
                                 # times both older days have none
    "close_behind": (3, 15),     # under 2 min between trains the same way on one line; the same
    "clock_limit": (0, 4),       # booked faster than a limit that holds at that hour allows (a night limit), 1 min and more
    "on_the_line": (0, 0),       # one train ahead of another at one station and behind it at the next
    "coverage": (0, 4),          # open stations where no train calls, or fewer than 2 each way
    "night": (4, 12),            # main-line stretches without a train for over three hours between 22:00 and 06:00
}
TITLES = {
    "small_halts": "Long booked stands at small stations", "no_reason": "Stands at small stations for no visible reason",
    "major_halts": "Long booked stands at major stations", "wrong_slack": "Waits booked on the running line (halts, two-road stations)",
    "slow_running": "Slack hidden in slow running", "standing_share": "Trains that stand too much of their journey",
    "same_road": "Two trains booked on one road, another free", "no_road": "More trains than roads at a station",
    "short_expresses": "Short expresses", "odd_ends": "Expresses that turn at a small station", "names": "Names that do not fit the journey",
    "bunched": "Trains of one kind bunched", "empty_hours": "Hours with nothing on a line by day", "balance": "Unbalanced workings by stock",
    "few_of_kind": "Kinds of train with too few", "bare_starts": "Rakes from nowhere", "speeds": "Unlikely journey speeds", "passed_often": "Passed too many times",
    "passed_twice": "Held twice for the same train", "slower_first": "Faster train held for a slower", "single_line": "Meets on a single line",
    "tight_meets": "Crossings without margin", "close_behind": "Trains too close behind each other", "on_the_line": "Passing between stations (impossible)",
    "clock_limit": "Booked faster than the limit of that hour", "coverage": "Stations hardly served", "night": "Long night gaps on the main lines",
}
ORDER = list(TITLES)
# Every kind of rake the game has, from its own list, and how many trains of each a day should have.
FEWEST = 4
# Not asked of the first suburban EMU (emu_chn runs instead of it), and of that one only where the line to Chennai Beach is. The goods engines count by engine, whatever they haul; the orange Vande Bharat counts with the white one.
UNFIT, CITY = {"emu"}, {"emu_chn"}
SAME_ENGINE = {"icf_wag9": "wag9", "lhb_wag9": "wag9", "vb8o": "vb8", "vb16o": "vb16"}
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../sim/stock/ported_stock.gd"), encoding="utf-8") as f:
    KINDS = sorted({SAME_ENGINE.get(k, k) for k in re.findall(r'"(\w+)"', f.read().split("const CHOICES := [", 1)[1].split("]", 1)[0]) if k not in UNFIT})
SMALL_LOOK, SMALL_FAIL, MAJOR_LOOK, MAJOR_FAIL = 15.05, 20.05, 20.05, 30.05
SHARE = {"L": .15, "M": .10, "S": .05, "V": .05}
SPEED = {"V": (58, 105), "S": (45, 95), "M": (36, 85), "L": (22, 70)}   # km/h over the whole journey, stands included
DAY = (6 * 60, 22 * 60)


class Finding:
    def __init__(self, weight, text, trains=(), hard=False, guess=False):
        self.weight, self.text, self.trains, self.hard, self.guess = weight, text + (" (time of passing estimated)" if guess else ""), list(trains), hard and not guess, guess


class Quality:
    def __init__(self, day):
        self.day, self.r = day, day.railway
        self.found = {k: [] for k in ORDER}
        self.passers = collections.defaultdict(list)     # (train, stop index) -> [(time, passer)]
        for t, code, a, b in day.overtakes:
            for i, _ in enumerate(b.stops):
                if not b.portal(i) and b.code(i) == code and b.arr(i) <= t <= b.dep(i) + .1:
                    self.passers[(b.id, i)].append((t, a.id))
        for s in day.services:                           # passers booked in the pack at junctions, where the ways part
            for i, stop in enumerate(s.stops):
                have = {p for _, p in self.passers[(s.id, i)]}
                for p in stop.get("passers", []):
                    o = day.by_id.get(p)
                    if o is None:
                        self.add("names", 5, f"{s.id} at {s.stops[i]['name']}: booked to be passed by {p}, which is not in the day", [s.id])
                    elif p not in have:
                        at = next((v.dep for v in o.visits if v.code == s.code(i)), None)
                        if at is not None and s.arr(i) - 1 <= at <= s.dep(i) + 6:
                            self.passers[(s.id, i)].append((at, p))
        self.meets = self.find_meets()
        for check in ("halts", "slack", "roads", "ends", "naming", "regularity", "stock", "speed", "clock_limits", "passing", "line", "cover"):
            getattr(self, check)()
        for rows in self.found.values():
            rows.sort(key=lambda f: (f.guess, -f.weight))

    def add(self, check, weight, text, trains=(), hard=False, guess=False):
        """guess: it rests on a passing time the tool worked out itself. Shown, but no reason to fail a plan."""
        self.found[check].append(Finding(weight, text, trains, hard, guess))

    # --- crossings ---
    def find_meets(self):
        """Opposing trains over each single-line pair of stations: {(train, stop index): [(time, other)]} for
        the crossings a stand serves; bad and tight ones go into the findings."""
        served = collections.defaultdict(list)
        done = set()
        for (a, b), rows in self.day.on_link.items():
            if frozenset((a, b)) not in self.r.pair_single or (b, a) in done:
                continue
            done.add((a, b))
            other = self.day.on_link.get((b, a), [])
            for d1, a1, s1, k1 in rows:
                for d2, a2, s2, k2 in other:
                    if d2 > a1 + 30:
                        break
                    if a2 < d1 - 30 or s1 is s2:
                        continue
                    gap = d2 - a1 if d2 >= d1 else d1 - a2
                    # Crossing at the station: the later one waits there for the earlier one to come in.
                    if d2 >= d1:
                        wait, waiting, at = s2.visits[k2 - 1], s2, b
                        come = a1
                        coming = s1
                    else:
                        wait, waiting, at = s1.visits[k1 - 1], s1, a
                        come = a2
                        coming = s2
                    guess = wait.guess or (s1.visits[k1] if coming is s1 else s2.visits[k2]).guess
                    if gap < -.75:
                        self.add("single_line", 10 - gap, f"{waiting.id} leaves {self.r.name(at)} at {hhmm(wait.dep)} for the single line to {self.r.name(a if at == b else b)}, but {coming.id} comes off it only at {hhmm(come)}", [waiting.id, coming.id], True, guess)
                        continue
                    if gap < 1 and not wait.first:
                        self.add("tight_meets", 1 - gap, f"{waiting.id} leaves {self.r.name(at)} {abs(gap) * 60:.0f} s {'after' if gap >= 0 else 'BEFORE'} {coming.id} has come in off the single line ({hhmm(wait.dep)})", [waiting.id, coming.id], False, guess)
                    if wait.stop is not None and wait.arr <= come + .5 and wait.dep >= come - .5:
                        served[(waiting.id, wait.stop)].append((come, coming.id))
        return served

    def reasons(self, s, i):
        out = []
        if s.stops[i].get("reverse"):
            out.append("changes ends")
        rows = sorted(set(self.passers.get((s.id, i), [])))
        if rows:
            out.append("passed by " + ", ".join(f"{p} {hhmm(t)}" for t, p in rows))
        rows = sorted(set(self.meets.get((s.id, i), [])))
        if rows:
            out.append("meets " + ", ".join(f"{p} {hhmm(t)}" for t, p in rows))
        return "; ".join(out)

    # --- stands ---
    def halts(self):
        self.stands = []
        for s in self.day.services:
            for i, stop in enumerate(s.stops[1:-1], 1):
                m, code = stop["dwell_minutes"], s.code(i)
                if m < 3 or s.portal(i):
                    continue
                why = self.reasons(s, i)
                major = self.r.major(code)
                self.stands.append((m, s, i, code, major, why))
                told = f"{s.id} ({s.cls}) stands {m:.0f} min at {self.r.name(code)} from {hhmm(s.arr(i))}: {why or 'no reason found'}"
                if stop.get("reverse"):
                    if m > 25:
                        self.add("major_halts", m, told, [s.id])
                    continue
                if not major and m > SMALL_LOOK:
                    self.add("small_halts", m, told, [s.id], m > SMALL_FAIL)
                elif major and m > MAJOR_LOOK:
                    self.add("major_halts", m, told, [s.id], m > MAJOR_FAIL)
                if not major and m >= 5 and not why:
                    self.add("no_reason", m, told, [s.id])

    def slack(self):
        for s in self.day.services:
            waits = 0.0
            for i, stop in enumerate(s.stops[1:-1], 1):
                w = stop.get("booked_wait_minutes", 0)
                if not w or s.portal(i):
                    continue
                waits += w
                kind = self.r.kind(s.code(i))
                if kind in ("halt", "wayside") and w >= 2:
                    self.add("wrong_slack", w, f"{s.id} waits {w:.0f} min at {s.stops[i]['name']} ({'one road each way' if kind == 'wayside' else 'a halt'}, on the running line) from {hhmm(s.arr(i))}: {self.reasons(s, i) or 'no reason found'}", [s.id])
            run = s.end - s.start - waits
            share = waits / max(1, run)
            if share > 1.5 * SHARE[s.cls] and waits >= 10:
                self.add("standing_share", share / SHARE[s.cls], f"{s.id} ({s.cls}) {s.name}: waits {waits:.0f} min in {run:.0f} min of running ({100 * share:.0f} %, its class {100 * SHARE[s.cls]:.0f} %)", [s.id])
        # Running: each run against the track's own time at the train's speed, by class and stop spacing.
        ratios = collections.defaultdict(list)
        runs = []
        for s in self.day.services:
            free, last = 0.0, None
            for v in s.visits:
                if v.sections is not None and last is not None:
                    free += v.seconds / 60
                if v.stop is not None:
                    if last is not None and free > 0:
                        booked = v.arr - s.visits[last].dep
                        kind = (s.cls, 0 if free < 6 else 1 if free < 20 else 2)
                        ratios[kind].append(booked / free)
                        runs.append((s, last, v, booked, free, kind))
                    free, last = 0.0, s.visits.index(v)
        middle = {k: sorted(x)[len(x) // 2] for k, x in ratios.items()}
        for s, k, v, booked, free, kind in runs:
            extra = booked - free * middle[kind]
            if extra >= 6 and not self.r.major(v.code) and booked > 1.35 * free * middle[kind]:
                self.add("slow_running", extra, f"{s.id} takes {booked:.0f} min from {self.r.name(s.visits[k].code)} ({hhmm(s.visits[k].dep)}) to {self.r.name(v.code)}, about {extra:.0f} more than its kind usually gets", [s.id])

    # --- roads ---
    def roads(self):
        r = self.r
        for code, rows in self.day.at_station.items():
            st = r.stations[code]
            stays = []
            for s, k in rows:
                v = s.visits[k]
                a, d = v.arr, v.dep
                if v.first:
                    a = v.dep - (DEPOT_LEAD if st["depot"] else OTHER_LEAD)
                if v.last:
                    d = v.arr + CLEAR_AFTER
                if v.stop is None:
                    a, d = a - .7, d + .7
                stays.append((a, d, s, v))
            stays.sort(key=lambda x: (x[0], x[2].id))
            fit = {}
            for a, d, s, v in stays:
                fit[(s.id, a)] = self.fits(st, s, v)
            told_pairs, told_full = set(), None
            for i, (a, d, s, v) in enumerate(stays):
                here = [x for x in stays[max(0, i - 40):i] if x[1] > a + .3] + [stays[i]]
                if len(here) < 2:
                    continue
                left = self.unplaced(here, fit)
                if left:
                    until = min(x[1] for x in here)
                    if told_full is None or a > told_full[1] + 1:
                        told_full = [a, until]
                        standing = sum(x[3].stop is not None for x in here)
                        free = len({q for x in here for q in fit[(x[2].id, x[0])]})
                        self.add("no_road", len(here) + min(20, until - a), f"{r.name(code)} at {hhmm(a)}: {len(here)} trains ({standing} standing) for {free} roads they can use, {until - a:.0f} min: " + ", ".join(f"{x[2].id}{'' if x[3].stop is not None else ' passing'}" for x in here), [x[2].id for x in here], until - a > 5 and standing == len(here))
                    else:
                        told_full[1] = max(told_full[1], until)
                    continue
                for x in here[:-1]:
                    pair = (x[2].id, s.id)
                    if x[3].road == v.road and x[3].stop is not None and v.stop is not None and pair not in told_pairs:
                        both = min(x[3].dep, v.dep) - v.arr   # the booked stands themselves; rakes from and to the depot are the dispatcher's
                        if both >= 2:
                            told_pairs.add(pair)
                            self.add("same_road", both, f"{x[2].id} and {s.id} both booked on road {v.road.split('_P')[-1]} of {r.name(code)} from {hhmm(a)} for {both:.0f} min", pair)

    def fits(self, st, s, v):
        """The roads of the station the train can use: long enough, worked its way, with a platform if it calls."""
        out = []
        for q in st["roads"]:
            if q["id"] == v.road:
                out.append(q["id"])
                continue
            if q["dirs"] not in (0, v.way_in) or (v.stop is not None and not q["face"]) or (v.stop is not None and q["room"] < s.length - 1):
                continue
            if v.way_in != v.way_out and q["dirs"] != 0:
                continue
            row = s.stops[v.stop] if v.stop is not None else {}
            if row.get("platforms") and int(q["id"].rsplit("_P", 1)[-1]) not in [int(p) for p in row["platforms"]]:
                continue
            out.append(q["id"])
        return out

    @staticmethod
    def unplaced(here, fit):
        """How many of these trains find no road (a matching of trains to roads)."""
        owner = {}

        def place(i, seen):
            for q in fit[(here[i][2].id, here[i][0])]:
                if q in seen:
                    continue
                seen.add(q)
                if q not in owner or place(owner[q], seen):
                    owner[q] = i
                    return True
            return False
        return sum(not place(i, set()) for i in range(len(here)))

    # --- journeys ---
    def ends(self):
        for s in self.day.services:
            if s.cls == "L":
                continue
            off = s.ends_off()
            first, last = s.code(0), s.code(len(s.stops) - 1)
            if not any(off) and s.km < 150:
                self.add("short_expresses", 200 - s.km, f"{s.id} {s.name}: {s.km:.0f} km, {self.r.name(first)} to {self.r.name(last)}, all on the map", [s.id])
            elif any(off) and s.km < 60:
                self.add("short_expresses", 100 - s.km, f"{s.id} {s.name}: on the map for only {s.km:.0f} km", [s.id])
            for at_end, code, beyond in (("starts", first, off[0]), ("ends", last, off[1])):
                if not beyond and not self.r.major(code) and len(self.r.near[code]) > 1:   # the end of a line is a fair terminus
                    self.add("odd_ends", 5, f"{s.id} {s.name} {at_end} at {self.r.name(code)}, a small station on the way", [s.id])

    def naming(self):
        def plain(x):
            x = x.lower().replace("junction", "").replace("jn", "").replace("central", "").replace("(", " ").replace(")", " ")
            return " ".join(x.split())
        known = {plain(st["name"]): c for c, st in self.r.stations.items()}
        seen = collections.defaultdict(list)
        round_about = []
        for s in self.day.services:
            j = s.row.get("journey", {})
            for word, i in (("origin", 0), ("destination", len(s.stops) - 1)):
                named = known.get(plain(j.get(word, "")))
                if named and named != s.code(i) and s.portal(i):
                    # Right for a train that really goes round outside the map; the tool cannot know which do.
                    round_about.append((s, f"{s.id} {j[word]} by way of {self.r.name(s.code(i))}"))
                elif named and named != s.code(i):
                    self.add("names", 8, f"{s.id} {s.name}: {word} {j[word]}, but the train {'starts' if i == 0 else 'ends'} at {s.stops[i]['name']}", [s.id])
                elif named and s.portal(i):
                    self.add("names", 6, f"{s.id} {s.name}: {word} {j[word]} is on the map, but the train {'comes from' if i == 0 else 'goes'} beyond it", [s.id])
            if s.cls != "L":
                seen[(s.name, j.get("origin"), j.get("destination"))].append(s)
        if round_about:
            self.add("names", 2, f"{len(round_about)} trains named for a place on the map leave it elsewhere, right only if they really go round: " + ", ".join(x for _, x in round_about), [s.id for s, _ in round_about])
        twice = [(name, some) for (name, _, _), some in seen.items() if len(some) > 1]
        if twice:
            self.add("names", 1, f"{len(twice)} names stand for more than one train a day between the same places: " + "; ".join(f"{name} " + ", ".join(f"{s.id} {hhmm(s.start)}" for s in some) for name, some in twice), [s.id for _, some in twice for s in some])

    # --- regularity ---
    def regularity(self):
        r, day = self.r, self.day
        self.stretch_rows = []
        for key, chain in r.stretches.items():
            metres = {}
            for way in (1, -1):
                links = list(zip(chain, chain[1:])) if way == 1 else list(zip(chain[::-1], chain[::-1][1:]))
                series = [[(x[0], x[2]) for x in day.on_link.get(link, [])] for link in links]
                for link in links:
                    for x in day.on_link.get(link, [])[:1]:
                        metres[frozenset(link)] = x[2].visits[x[3]].metres
                fewest = min(range(len(series)), key=lambda i: len(series[i]))
                trains = series[fewest]
                kinds = collections.Counter(s.cls for _, s in trains)
                hours = [0] * 24
                for t, _ in trains:
                    hours[int(t // 60) % 24] += 1
                row = {"stretch": key, "way": way, "name": r.stretch_name(key, way), "trains": len(trains), "kinds": kinds, "hours": hours, "gap_day": 0, "gap_night": 0, "km": 0, "links": len(links)}
                self.stretch_rows.append(row)
                if not trains:
                    continue
                if len(links) < 2:
                    continue
                times = [t for t, _ in trains if t < 1440]
                marks = [0.0] + times + [1440.0]
                usual = (DAY[1] - DAY[0]) / max(1, sum(DAY[0] <= t < DAY[1] for t in times))
                allowed = max(75, min(300, 3.5 * usual)) if len(trains) >= 8 else 480
                for a, b in zip(marks, marks[1:]):
                    lo, hi = max(a, DAY[0]), min(b, DAY[1])
                    row["gap_day"] = max(row["gap_day"], hi - lo)
                    if hi - lo > allowed:
                        self.add("empty_hours", (hi - lo) / allowed, f"{row['name']}: no train from {hhmm(lo)} to {hhmm(hi)} ({hi - lo:.0f} min; {len(trains)} trains a day this way)")
                # The night: from the last train of the evening to the first of the morning, the day going round.
                # (The day as it is played starts empty at midnight and thins out after the next one.)
                by_clock = sorted(t % 1440 for t, _ in trains)
                round_day = by_clock + [by_clock[0] + 1440]
                row["gap_night"] = max((b - a for a, b in zip(round_day, round_day[1:]) if b > 1320 and a < 1800 and (a >= 1200 or b < 480 or b > 1440)), default=0)
                early = [b - a for a, b in zip(round_day, round_day[1:]) if b < 420]
                row["gap_night"] = max([row["gap_night"]] + early)
                if len(trains) >= 20 and row["gap_night"] > 180:
                    self.add("night", row["gap_night"], f"{row['name']}: no train for {row['gap_night']:.0f} min by night")
                for cls in CLASSES:
                    mine = [(t, s) for t, s in trains if s.cls == cls and t < 1440]
                    if len(mine) < 6:
                        continue
                    mean = (mine[-1][0] - mine[0][0]) / (len(mine) - 1)
                    for i in range(1, len(mine) - 1):
                        before, after = mine[i][0] - mine[i - 1][0], mine[i + 1][0] - mine[i][0]
                        if DAY[0] <= mine[i][0] <= DAY[1] and before < min(8, .2 * mean) and after > max(60, 1.6 * mean) and self.alike(mine[i - 1][1], mine[i][1]):
                            self.add("bunched", after / max(1, before), f"{row['name']}: {mine[i - 1][1].id} and {mine[i][1].id} ({CLASS_NAME[cls]}) {before:.0f} min apart at {hhmm(mine[i][0])}, then none of the kind for {after:.0f} min", [mine[i - 1][1].id, mine[i][1].id])

    @staticmethod
    def alike(a, b):
        """Two trains doing much the same work: they share most of their calls."""
        x, y = {a.code(i) for i in range(len(a.stops))}, {b.code(i) for i in range(len(b.stops))}
        return len(x & y) >= .6 * min(len(x), len(y))

    # --- stock ---
    def stock(self):
        """Where trains of each kind start and end: over the day as many should come as go."""
        flow = collections.defaultdict(lambda: [[], []])
        overnight = collections.defaultdict(list)
        for s in self.day.services:
            kind = {"V": "Vande Bharat", "L": "stopping"}.get(s.cls, "express")
            if s.cls == "L":
                kind = "MEMU" if "memu" in s.stock else "DEMU" if "demu" in s.stock else "stopping, coaches"
            flow[(("beyond " if s.portal(0) else "") + s.code(0), kind)][0].append(s)
            n = len(s.stops) - 1
            flow[(("beyond " if s.portal(n) else "") + s.code(n), kind)][1].append(s)
        for (place, kind), (out, come) in sorted(flow.items()):
            code = place.split()[-1]
            where = ("beyond " if " " in place else "") + self.r.name(code)
            if abs(len(out) - len(come)) >= (3 if kind == "express" and " " in place else 2):
                self.add("balance", abs(len(out) - len(come)), f"{where}, {kind}: {len(out)} start, {len(come)} end")
            if " " in place or self.r.stations[code]["depot"]:
                continue
            # No depot here: what starts before anything has come in stood there overnight, on a road of its own.
            # By the clock, since every day is like this one: what comes in at 25:05 also came in at 01:05 today.
            stock, short, moves = 0, [], sorted([(s.start % 1440, 1, s) for s in out] + [((s.end + 10) % 1440, 0, s) for s in come], key=lambda x: (x[0], x[1], x[2].id))
            for t, starts, s in moves:
                stock += -1 if starts else 1
                if starts and stock < -len(short):
                    short.append(s)
            overnight[code] += short
        for code, short in overnight.items():
            room = max(1, len(self.r.stations[code]["roads"]) - 2)
            if len(short) > room:
                self.add("bare_starts", len(short) - room, f"{self.r.name(code)} has no depot, and {len(short)} rakes would have to stand there overnight (room for {room}): " + ", ".join(f"{s.id} {hhmm(s.start)}" for s in short), [s.id for s in short])

        used = collections.Counter(SAME_ENGINE.get(s.stock, s.stock) for s in self.day.services)
        for kind in KINDS:
            if used[kind] < FEWEST and (kind not in CITY or "MSB" in self.r.stations):
                self.add("few_of_kind", FEWEST - used[kind], f"{kind}: {used[kind]} trains, {FEWEST} wanted")

    def speed(self):
        self.speeds = collections.defaultdict(list)
        for s in self.day.services:
            if s.km < 40 or s.end <= s.start:
                continue
            v = s.km / (s.end - s.start) * 60
            self.speeds[s.cls].append(v)
            low, high = SPEED[s.cls]
            if v < low or v > high:
                self.add("speeds", low - v if v < low else v - high, f"{s.id} ({s.cls}) {s.name}: {s.km:.0f} km in {s.end - s.start:.0f} min, {v:.0f} km/h over all (usual {low} to {high})", [s.id])

    def clock_limits(self):
        for s in self.day.services:
            short, where, guess = 0.0, [], False
            for x, y in zip(s.visits, s.visits[1:]):
                # Limits change while a train is between two stations: what holds halfway counts.
                least = self.r.least(x.code, y.code, (x.dep + y.arr) / 2)
                if least is not None and y.arr - x.dep < least - .5:
                    short += least - (y.arr - x.dep)
                    guess |= x.guess or y.guess
                    where.append(f"{self.r.name(x.code)} {hhmm(x.dep)} to {self.r.name(y.code)} {hhmm(y.arr)}, at least {least:.0f} min")
            if short >= 1:
                self.add("clock_limit", short, f"{s.id} ({s.cls}) is booked {short:.0f} min too fast: " + "; ".join(where), [s.id], False, guess)

    # --- passing ---
    def passing(self):
        self.by_place = collections.Counter()
        self.table = collections.Counter()
        per = collections.defaultdict(list)
        same_way = {(code, a.id, b.id) for _, code, a, b in self.day.overtakes}
        for (sid, i), rows in self.passers.items():
            s = self.day.by_id[sid]
            for t, p in rows:
                o = self.day.by_id[p]
                self.table[(o.cls, s.cls)] += 1
                self.by_place[s.code(i)] += 1
                per[sid].append((t, p, s.code(i)))
                if CLASSES.index(o.cls) > CLASSES.index(s.cls) and (s.code(i), p, sid) in same_way:
                    self.add("slower_first", 5, f"{s.id} ({s.cls}) stands at {self.r.name(s.code(i))} while {p} ({o.cls}) passes at {hhmm(t)}", [sid, p])
        for sid, rows in per.items():
            s = self.day.by_id[sid]
            hours = max(.75, (s.end - s.start) / 60)
            limit = {"L": 2.0, "M": 1.2, "S": .8, "V": .3}[s.cls]
            if len(rows) >= 4 and len(rows) / hours > limit or len(rows) >= 3 and len(rows) / hours > 2 * limit:
                self.add("passed_often", len(rows) / hours / limit, f"{sid} ({s.cls}) {s.name}: passed {len(rows)} times in {hours:.1f} h: " + ", ".join(f"{p} at {self.r.name(c)} {hhmm(t)}" for t, p, c in sorted(rows)), [sid])
            for p, n in collections.Counter(p for _, p, _ in rows).items():
                if n > 1:
                    self.add("passed_twice", n, f"{sid} is passed by {p} {n} times: " + ", ".join(f"{self.r.name(c)} {hhmm(t)}" for t, q, c in sorted(rows) if q == p), [sid, p])

    # --- the line ---
    @staticmethod
    def guessed(s, a, b):
        return any(v.guess for v in s.visits if v.code in (a, b))

    def line(self):
        for t, a, b, s, o, by in self.day.on_the_line:
            self.add("on_the_line", by, f"{s.id} leaves {self.r.name(a)} at {hhmm(t)} behind {o.id} and is {by:.0f} min before it at {self.r.name(b)}", [s.id, o.id], True, self.guessed(s, a, b) or self.guessed(o, a, b))
        near = {}
        for (a, b), rows in self.day.on_link.items():
            for x, y in zip(rows, rows[1:]):
                gap = min(y[0] - x[0], y[1] - x[1])
                if 0 <= gap < 2 and x[2] is not y[2]:
                    key = (x[2].id, y[2].id)
                    if key not in near or gap < near[key][0]:
                        near[key] = (gap, a, b, y[0])
        for (x, y), (gap, a, b, t) in near.items():
            self.add("close_behind", 2 - gap, f"{y} is {gap * 60:.0f} s behind {x} between {self.r.name(a)} and {self.r.name(b)} at {hhmm(t)}", [x, y], False, self.guessed(self.day.by_id[x], a, b) or self.guessed(self.day.by_id[y], a, b))

    def cover(self):
        self.calls = {}
        for code in self.r.order:
            st = self.r.stations[code]
            ways = collections.Counter()
            for s, k in self.day.at_station.get(code, []):
                v = s.visits[k]
                if v.stop is not None and not s.stops[v.stop].get("technical"):
                    ways[(s.cls, v.way_out)] += 1
            one, two = sum(n for (_, w), n in ways.items() if w == 1), sum(n for (_, w), n in ways.items() if w == -1)
            self.calls[code] = (one, two, {c: sum(n for (k, _), n in ways.items() if k == c) for c in CLASSES}, len(self.day.at_station.get(code, [])))
            if st["cabin"] or not st["open"]:
                continue
            if one + two == 0:
                self.add("coverage", 10, f"{st['name']} ({code}): no train calls ({self.calls[code][3]} pass)")
            elif min(one, two) < 2 and len(self.r.near[code]) > 1:
                self.add("coverage", 5, f"{st['name']} ({code}): only {one} and {two} calls a day, each way")

    # --- the verdict ---
    def verdict(self, check):
        look, fail = LIMITS[check]
        n = sum(not f.guess for f in self.found[check])
        if any(f.hard for f in self.found[check]) or n > fail:
            return "fail"
        return "look" if n > look else "pass"

    def facts(self):
        d = self.day
        kinds = collections.Counter(s.cls for s in d.services)
        marks = range(0, 1920, 5)
        live = [len(d.running(m)) for m in marks]
        waits = [(stop["booked_wait_minutes"], s, i) for s in d.services for i, stop in enumerate(s.stops) if stop.get("booked_wait_minutes")]
        at_major = sum(w for w, s, i in waits if self.r.major(s.code(i)))
        total = sum(w for w, _, _ in waits)
        long = [s for s in d.services if s.cls == "L" and s.km >= 200]
        faces = [k for k, st in self.r.stations.items() if st["open"] and not st["cabin"]]
        return [
            ("Trains (Vande Bharat / superfast / mail / stopping)", f"{len(d.services)} ({' / '.join(str(kinds[c]) for c in CLASSES)})"),
            ("Train-km a day", f"{sum(s.km for s in d.services):,.0f}"),
            ("Most trains running at once, booked", f"{max(live)} at {hhmm(marks[live.index(max(live))])}"),
            ("Running at 02 / 06 / 10 / 14 / 18 / 22", " / ".join(str(len(d.running(h * 60))) for h in (2, 6, 10, 14, 18, 22))),
            ("Overtakes booked (of which where the ways part)", f"{sum(len(v) for v in self.passers.values())} ({sum(len(v) for v in self.passers.values()) - len(d.overtakes)})"),
            ("Overtakes at how many stations", f"{len(self.by_place)}"),
            ("Crossings on single line served by a stand", f"{sum(len(v) for v in self.meets.values())}"),
            ("Booked waits, hours (share at major stations)", f"{total / 60:.0f} ({100 * at_major / max(1, total):.0f} %)"),
            ("Longest booked stand, small / major station", " / ".join(f"{max([m for m, s, i, c, maj, w in self.stands if maj == q and not s.stops[i].get('reverse')], default=0):.0f}" for q in (False, True))),
            ("Stopping trains over 200 km", f"{len(long)}: " + ", ".join(f"{s.id} {s.km:.0f} km" for s in sorted(long, key=lambda s: -s.km)[:4]) if long else "0"),
            ("Stations with a call, of the open ones", f"{sum(sum(self.calls[c][:2]) > 0 for c in faces)} of {len(faces)}"),
        ]


def table(rows, heads):
    print("| " + " | ".join(heads) + " |")
    print("|" + "---|" * len(heads))
    for row in rows:
        print("| " + " | ".join(str(x) for x in row) + " |")


def show_train(q, sid):
    s = q.day.by_id.get(sid)
    if s is None:
        print(f"no train {sid}")
        return
    print(f"\n{s.id} {s.name} ({CLASS_NAME[s.cls]}, {s.stock}, {s.length} m): {s.km:.0f} km, {hhmm(s.start)} to {hhmm(s.end)}")
    for v in s.visits:
        what = "" if v.stop is None else q.reasons(s, v.stop)
        mark = "passes" if v.stop is None else f"{v.dep - v.arr:.0f} min"
        print(f"  {hhmm(v.arr)} {v.code:5} {q.r.name(v.code):34} road {v.road.split('_P')[-1]:3} {mark:7} {'single line before' if v.sections else '':19} {what}")


def show_station(q, code):
    print(f"\n{q.r.name(code)} ({code}), {q.r.kind(code)}, {len(q.r.stations[code]['roads'])} roads")
    for s, k in sorted(q.day.at_station.get(code, []), key=lambda x: x[0].visits[x[1]].arr):
        v = s.visits[k]
        a = q.r.name(s.visits[k - 1].code) if k else "starts"
        b = q.r.name(s.visits[k + 1].code) if k + 1 < len(s.visits) else "ends"
        print(f"  {hhmm(v.arr)} {hhmm(v.dep) if v.stop is not None else 'passes'} road {v.road.split('_P')[-1]:3} {s.id:6} {a} > {b}  {s.name}  {q.reasons(s, v.stop) if v.stop is not None else ''}")


def lines_table(q):
    print("\nTrains over each stretch, at its emptiest point (by the clock, each way):")
    rows = []
    for x in q.stretch_rows:
        if x["links"] < 2:
            continue
        rows.append((x["name"], x["trains"], " / ".join(str(x["kinds"].get(c, 0)) for c in CLASSES), " ".join(str(sum(x["hours"][h:h + 3])) for h in range(0, 24, 3)), f"{x['gap_day']:.0f}", f"{x['gap_night']:.0f}"))
    table(rows, ("Stretch", "Trains", "VB / SF / mail / stopping", "By three hours from 00", "Longest gap 06-22 (min)", "by night"))
    over = collections.Counter()
    for code, n in q.by_place.items():
        for b in q.r.near[code]:
            if (code, b) in q.r.stretch_of:
                over[q.r.stretch_of[(code, b)][0]] += 0
        stretch = {q.r.stretch_of[(code, b)][0] for b in q.r.near[code] if (code, b) in q.r.stretch_of}
        over[stretch.pop() if len(stretch) == 1 else q.r.name(code)] += n
    print("\nOvertakes booked by place (a stretch, or the junction itself): " + "; ".join(f"{k} {n}" for k, n in over.most_common() if n))
    print("Overtakes by class (who passes whom): " + "; ".join(f"{CLASS_NAME[a]} past {CLASS_NAME[b]} {n}" for (a, b), n in q.table.most_common()))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict((a[2:].split("=", 1) + [""])[:2] for a in sys.argv[1:] if a.startswith("--"))
    if not args:
        print(__doc__)
        return 2
    sys.stdout.reconfigure(encoding="utf-8")
    days = [Quality(Day(p, None, opts.get("passing") if i == 0 else None)) for i, p in enumerate(args)]
    if opts.get("passing"):
        print(f"Passing times of {opts['passing']}: {days[0].day.passing}\n")
    names = [os.path.basename(p).rsplit(".", 1)[0] for p in args]
    for q, n in zip(days, names):
        if q.r.timed is None:
            print(f"**Not looked at: limits that go by the clock.** The railway file for this map is from before they were written; export it again (export_railway.gd).\n")
        if not q.day.right_map:
            print(f"WARNING: {n} was made for another map than tools/whole_map/railway.json; make that again (export_railway.gd) or the findings are worthless")
        for s in q.day.services:
            for p in s.problems:
                print(f"WARNING: {n}: {s.id}: {p}; not followed there")
    if "train" in opts:
        for q in days:
            for sid in opts["train"].split(","):
                show_train(q, sid)
        return 0
    if "station" in opts:
        for q in days:
            show_station(q, opts["station"])
        return 0
    facts = [dict(q.facts()) for q in days]
    table([[k] + [f[k] for f in facts] for k in facts[0]], ["The day"] + names)
    print()
    rows = []
    for c in ORDER:
        cells = []
        for q in days:
            n = len(q.found[c])
            guess = sum(f.guess for f in q.found[c])
            cells.append(q.verdict(c) + (f" ({n - guess}" + (f" + {guess} estimated" if guess else "") + ")" if n else ""))
        rows.append([TITLES[c], c] + cells)
    table(rows, ["Check", "name"] + names)
    totals = [collections.Counter(q.verdict(c) for c in ORDER) for q in days]
    print("\n" + "; ".join(f"{n}: {t['fail']} fail, {t['look']} look, {t['pass']} pass" for n, t in zip(names, totals)))
    if "details" in opts:
        most = int(opts.get("most") or 12)
        wanted = [c for c in opts["details"].split(",") if c]
        for q, n in zip(days, names):
            print(f"\n=== {n}")
            for c in wanted or [c for v in ("fail", "look") for c in ORDER if q.verdict(c) == v]:
                rows = q.found.get(c)
                if rows is None:
                    print(f"no check called {c}")
                    continue
                print(f"\n{TITLES[c]}: {q.verdict(c)}, {len(rows)}")
                for f in rows[:most or None]:
                    print("  " + ("! " if f.hard else "- ") + f.text)
                if most and len(rows) > most:
                    print(f"  ... and {len(rows) - most} more (--most=0)")
            if not wanted:
                lines_table(q)
    if opts.get("json"):
        out = {n: {"facts": f, "checks": {c: {"verdict": q.verdict(c), "findings": [{"text": x.text, "trains": x.trains, "hard": x.hard} for x in q.found[c]]} for c in ORDER}} for q, n, f in zip(days, names, facts)}
        json.dump(out, open(opts["json"], "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return 1 if any(t["fail"] for t in totals) else 0


if __name__ == "__main__":
    sys.exit(main())
