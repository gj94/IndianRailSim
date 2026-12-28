"""A service pack as a day on the railway, for the checks that run without Godot.

The railway comes from tools/whole_map/railway.json (made by export_railway.gd). Every service is
followed over the track from call to call, so that a train is known at each station it passes, not
only where it calls: when, on which way, and over which single line. Times between calls are the
booked run shared out by the track's speed limits (good to about a minute).

Read-only. Used by day_quality.py, day_pieces.py, disturbed_days.py and trial_board.py.
Nothing here names a station, a line or a train."""
import bisect
import collections
import heapq
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CLASSES = ("V", "S", "M", "L")
CLASS_NAME = {"V": "Vande Bharat", "S": "superfast", "M": "mail", "L": "stopping"}
# A train's own rank in the pack (higher runs first) to its class.
RANK = ((90, "V"), (70, "S"), (50, "M"), (0, "L"))
START_LOSS, STOP_LOSS = 50.0, 40.0  # seconds a train loses by starting and by stopping
DEPOT_LEAD, OTHER_LEAD = 12.0, 2.0  # minutes a starting train is on its road before it leaves
CLEAR_AFTER = 4.0  # minutes a train that has ended keeps its road


def hhmm(minutes):
    m = int(round(minutes))
    return f"{m // 60 % 24:02d}:{m % 60:02d}" + ("+" if m >= 1440 else "")


def parse(text):
    p = [float(x) for x in str(text).split(":")]
    return p[0] * 60 + p[1] + (p[2] / 60 if len(p) > 2 else 0)


def railway_for(signature, known={}):
    """The railway a pack was made for: railway.json, or railway-<signature>.json of an earlier map; railway.json when
    there is none (Day.right_map then says so). An earlier map's file may name the environment the game needs to build it."""
    if signature not in known:
        old = os.path.join(HERE, f"railway-{(signature or '')[:8]}.json")
        known[signature] = Railway(old if os.path.exists(old) else None)
    return known[signature]


class Railway:
    def __init__(self, path=None):
        d = json.load(open(path or os.path.join(HERE, "railway.json"), encoding="utf-8"))
        self.signature, self.environment = d["signature"], d.get("environment", {})
        self.stations = {s["code"]: s for s in d["stations"]}
        self.order = [s["code"] for s in d["stations"]]
        self.road, self.at = {}, {}
        for s in d["stations"]:
            for r in s["roads"]:
                self.road[r["id"]] = r
                self.at.setdefault(r["id"], s["code"])
        self.links, self.rakes = d["links"], d["rakes"]
        self.timed = d.get("timed")       # limits by the clock; None in a file from before they were written
        near = collections.defaultdict(set)
        self.pair_single, pair_open = set(), set()
        for key, outs in self.links.items():
            a = self.at[key.split("|")[0]]
            for to, _dir, _metres, _seconds, sections in outs:
                b = self.at[to]
                if a != b:
                    near[a].add(b)
                    near[b].add(a)
                    (self.pair_single if sections else pair_open).add(frozenset((a, b)))
        self.pair_single -= pair_open
        self.near = near
        self._ways = {}
        self._make_stretches()

    def name(self, code):
        return self.stations[code]["name"] if code in self.stations else code

    def kind(self, code):
        return self.stations[code]["kind"]

    def major(self, code):
        return self.stations[code]["kind"] == "major"

    def _tree(self, start):
        """Quickest way from a set of (road, way) states to every other: {state: (seconds, before, metres, sections)}."""
        if start in self._ways:
            return self._ways[start]
        best = {s: (0.0, None, 0, ()) for s in start}
        heap = [(0.0, s) for s in start]
        done = set()
        while heap:
            cost, state = heapq.heappop(heap)
            if state in done:
                continue
            done.add(state)
            for to, way, metres, seconds, sections in self.links.get(f"{state[0]}|{state[1]}", ()):
                key = (to, way)
                new = cost + seconds
                if key not in best or new < best[key][0] - 1e-9:
                    best[key] = (new, state, metres, tuple(sections))
                    heapq.heappush(heap, (new, key))
        self._ways[start] = best
        return best

    def way(self, start, goals):
        """The quickest way from any state of `start` to any of `goals`: [(state, seconds, metres, sections)], or None."""
        tree = self._tree(tuple(sorted(start)))
        found = [g for g in goals if g in tree and g not in start] or [g for g in goals if g in tree]
        if not found:
            return None
        at = min(found, key=lambda g: tree[g][0])
        out = []
        while at is not None:
            seconds, before, metres, sections = tree[at]
            out.append((at, seconds, metres, sections))
            at = before
        return out[::-1]

    def states(self, code, way=None):
        return [(r["id"], w) for r in self.stations[code]["roads"] for w in (1, -1)
                if r["dirs"] in (0, w) and (way is None or w == way)]

    # --- stretches: the railway cut at its major stations, junctions and ends ---
    def least(self, a, b, minute):
        """The least minutes from one station to the next under a limit that goes by the clock, for a train on the way at
        this minute; None where there is no such limit."""
        for v in (self.timed or {}).get(f"{a}>{b}", ()):
            m = minute % 1440
            if v["from"] <= m < v["to"] if v["from"] < v["to"] else m >= v["from"] or m < v["to"]:
                return v["seconds"] / 60
        return None

    def _make_stretches(self):
        knots = {c for c in self.order if self.major(c) or (len(self.near[c]) != 2 and not self.stations[c]["cabin"])}
        self.stretch_of, self.stretches = {}, {}
        seen = set()

        def add(chain):
            a, b = chain[0], chain[-1]
            if self.order.index(a) > self.order.index(b):
                chain = chain[::-1]
                a, b = b, a
            key = f"{self.name(a)} - {self.name(b)}"
            while key in self.stretches:
                key += " (2)"
            self.stretches[key] = chain
            for i in range(len(chain) - 1):
                self.stretch_of[(chain[i], chain[i + 1])] = (key, 1)
                self.stretch_of[(chain[i + 1], chain[i])] = (key, -1)

        for k in sorted(knots, key=self.order.index):
            for n in sorted(self.near[k], key=self.order.index):
                if frozenset((k, n)) in seen:
                    continue
                chain, before, at = [k], k, n
                while True:
                    seen.add(frozenset((before, at)))
                    chain.append(at)
                    onward = [x for x in self.near[at] if x != before]
                    if at in knots or len(onward) != 1:
                        break
                    before, at = at, onward[0]
                add(chain)

    def stretch_name(self, key, way):
        chain = self.stretches[key]
        return f"{self.name(chain[0])} to {self.name(chain[-1])}" if way == 1 else f"{self.name(chain[-1])} to {self.name(chain[0])}"


class Visit:
    __slots__ = ("code", "arr", "dep", "stop", "road", "way_in", "way_out", "sections", "metres", "seconds", "first", "last", "guess")

    def __init__(self, code, arr, dep, stop, road, way_in, way_out, sections, metres, seconds=0.0):
        self.code, self.arr, self.dep, self.stop, self.road = code, arr, dep, stop, road
        self.way_in, self.way_out, self.sections, self.metres = way_in, way_out, sections, metres
        self.seconds, self.first, self.last = seconds, False, False
        self.guess = stop is None     # its time is the booked run shared out, not a time of the plan


class Service:
    def __init__(self, railway, row):
        self.row, self.id, self.name = row, row["id"], row["name"]
        self.cls = next(c for low, c in RANK if row.get("priority", 50) >= low)
        self.start = parse(row["departure"]) + 1440 * (int(row.get("day", 1)) - 1)
        self.stops = row["stops"]
        self.end = self.start + self.stops[-1]["minutes_from_origin"]
        self.stock = row["stock"]
        rake = railway.rakes.get(f"{row['stock']}|{row.get('rake', '')}", {"length": 400, "kmh": 110})
        self.length, self.kmh = rake["length"], min(rake["kmh"], row.get("speed_limit_kmh", 110))
        self.problems = []
        self.visits = []
        self._follow(railway)
        self.km = sum(v.metres for v in self.visits) / 1000

    def arr(self, i):
        return self.start + self.stops[i]["minutes_from_origin"]

    def dep(self, i):
        return self.arr(i) + (0 if i in (0, len(self.stops) - 1) else self.stops[i]["dwell_minutes"])

    def portal(self, i):
        return "_PORTAL_" in self.stops[i]["block"]

    def code(self, i):
        b = self.stops[i]["block"]
        return b.split("_PORTAL_")[0] if "_PORTAL_" in b else b.rsplit("_P", 1)[0]

    def ends_off(self):
        """Whether the train comes from beyond the map, and goes beyond it."""
        return self.portal(0), self.portal(len(self.stops) - 1)

    def _follow(self, r):
        n = len(self.stops)
        for i, stop in enumerate(self.stops):
            way = int(stop["direction"])
            if self.portal(i):
                continue
            leave = -way if stop.get("reverse") else way
            v = Visit(self.code(i), self.arr(i), self.dep(i), i, stop["block"], way, leave, (), 0)
            v.first, v.last = i == 0, i == n - 1
            if i > 0:
                self._between(r, i - 1, i, v)
            self.visits.append(v)
        if self.portal(n - 1):
            self._between(r, n - 2, n - 1, None)

    def _between(self, r, i, j, to):
        a, b = self.stops[i], self.stops[j]
        if self.portal(i):
            start = r.states(self.code(i), int(a["direction"])) or r.states(self.code(i))
        else:
            way = int(a["direction"])
            start = [(a["block"], -way if a.get("reverse") else way)]
        goals = [(b["block"], int(b["direction"]))] if to is not None else (r.states(self.code(j), int(b["direction"])) or r.states(self.code(j)))
        steps = r.way(start, goals)
        if steps is None:
            steps = r.way(start, r.states(self.code(j)))
            if steps is None:
                self.problems.append(f"no way found from {r.name(self.code(i))} to {r.name(self.code(j))}")
                return
        t0, t1 = self.dep(i), self.arr(j)
        # Beyond the map's edge a train runs about 1.2 km before its first and after its last station.
        s0 = START_LOSS if not self.portal(i) else 40.0
        s1 = STOP_LOSS if to is not None else 40.0
        total = steps[-1][1] + s0 + s1
        inner = steps[(0 if self.portal(i) else 1):(len(steps) - 1 if to is not None else len(steps))]
        if to is not None and len(steps) > 1:
            to.sections, to.metres, to.seconds = steps[-1][3], steps[-1][2], steps[-1][1] - steps[-2][1]
        before = 0.0
        for state, seconds, metres, sections in inner:
            t = t0 + (t1 - t0) * (seconds + s0) / total
            self.visits.append(Visit(r.at[state[0]], t, t, None, state[0], state[1], state[1], sections, metres, seconds - before))
            before = seconds


class Day:
    def __init__(self, path, railway=None, passing=None):
        """`passing`: the planner's file of true times at every station, {"S059": [["TEN", in, out], ...]} in seconds
        from midnight of the first date. It belongs to one day only and is refused whole if it is another's."""
        self.path = path
        self.pack = json.load(open(path, encoding="utf-8"))
        self.railway = railway or railway_for(self.pack.get("layout_signature"))
        self.right_map = self.pack.get("layout_signature") == self.railway.signature
        self.services = [Service(self.railway, s) for s in self.pack["services"]]
        self.by_id = {s.id: s for s in self.services}
        self.passing = self._true_times(passing) if passing else ""
        self.at_station = collections.defaultdict(list)   # code -> [(service, visit index)]
        self.on_link = collections.defaultdict(list)      # (from, to) -> [(leaves, arrives, service, visit index at `to`)]
        for s in self.services:
            for k, v in enumerate(s.visits):
                self.at_station[v.code].append((s, k))
                if k and s.visits[k - 1].code != v.code:
                    self.on_link[(s.visits[k - 1].code, v.code)].append((s.visits[k - 1].dep, v.arr, s, k))
        for rows in self.on_link.values():
            rows.sort(key=lambda x: (x[0], x[1], x[2].id))
        self.overtakes, self.on_the_line = self._passes()

    def _true_times(self, path):
        """Puts the planner's times on the visits; returns words on how that went."""
        rows = json.load(open(path, encoding="utf-8"))
        todo, wrong, missing = [], [], []
        for s in self.services:
            true = rows.get(s.id)
            if true is None:
                missing.append(s.id)
                continue
            at, got, ok = 0, [], True
            for v in s.visits:
                k = next((i for i in range(at, len(true)) if true[i][0] == v.code), None)
                if k is None:
                    ok = ok and v.stop is None        # a cabin or a halt the planner does not list
                    continue
                at = k + 1
                got.append((v, true[k][1] / 60, true[k][2] / 60))
                if v.stop is not None and (not v.first and abs(true[k][1] / 60 - v.arr) > .1 or not v.last and abs(true[k][2] / 60 - v.dep) > .1):
                    ok = False
            (todo if ok else wrong).append((s.id, got))
        if len(wrong) + len(missing) > .02 * len(self.services):
            return f"NOT USED, it is of another day: {len(wrong)} trains call at other times and {len(missing)} are not in it"
        for _, got in todo:
            for v, a, d in got:
                if v.stop is None:
                    v.arr, v.dep, v.guess = a, d, False
        for s in self.services:                       # what is still a guess must not overtake its neighbours
            for x, y in zip(s.visits, s.visits[1:]):
                if y.guess and y.arr < x.dep:
                    y.arr = y.dep = x.dep
        left = sum(v.guess for s in self.services for v in s.visits)
        return f"used for {len(todo)} trains; {left} passing times still estimated" + (f"; not for {', '.join(i for i, _ in wrong)} {', '.join(missing)}" if wrong or missing else "")

    def _passes(self):
        """Who passes whom at a station (both on from the same side to the same side), and who would have to
        pass another between two stations."""
        out, wrong = [], []
        for code, rows in self.at_station.items():
            ways = collections.defaultdict(list)
            for s, k in rows:
                if 0 < k < len(s.visits) - 1:
                    ways[(s.visits[k - 1].code, s.visits[k + 1].code)].append((s.visits[k].arr, s.visits[k].dep, s, k))
            for group in ways.values():
                group.sort(key=lambda x: (x[0], x[2].id))
                starts = [g[0] for g in group]
                for arr, dep, s, k in group:
                    if dep - arr < .5:
                        continue
                    for x in group[bisect.bisect_right(starts, arr):bisect.bisect_left(starts, dep)]:
                        if x[1] < dep and x[2] is not s:
                            out.append((x[1], code, x[2], s))
        for (a, b), rows in self.on_link.items():
            for i, (d1, a1, s1, k1) in enumerate(rows):
                for d2, a2, s2, k2 in rows[i + 1:]:
                    if d2 >= a1:
                        break
                    if a2 < a1 - .8 and d2 > d1 + .3 and s1 is not s2:
                        wrong.append((d2, a, b, s2, s1, a1 - a2))
        out.sort(key=lambda x: (x[0], x[2].id))
        return out, wrong

    def running(self, minute):
        return [s for s in self.services if s.start - (0 if s.portal(0) else 6) <= minute < s.end + (0 if s.portal(len(s.stops) - 1) else 3)]
