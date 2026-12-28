"""The game's railway as the catalogue needs it: stations, lines, single track, portals,
the way between two stations, and a running-time estimate. Read from data/routes/kerala_coast
(the same files the game builds from) and the junction links the planner uses
(tools/timetables/kerala_overtakes.gd JUNCTION_LINKS, kerala_extension.gd LINKS).
Read-only; standard library only. Used by make_catalogue.py and check_catalogue.py."""
import heapq
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA = os.path.join(ROOT, "data", "routes", "kerala_coast")
LINES = ["palakkad", "nilambur", "guruvayur", "dindigul", "pollachi", "podanur", "karur", "manamadurai", "tuticorin", "tiruchendur", "tenkasi"]
PORTALS = {"@N": ("CLT", -1), "@S": ("NCJ", 1), "@C": ("CBE", 1)}
# Running speed between stops (km/h) and minutes lost by one stop, by class and line: straight
# lines through the runs without a booked wait of the 550-service candidate
# (art/timetables/kerala-extension-candidate.json), rounded. Good to a few minutes a run.
SPEED = {
    "local": {"": (80, 1.8), "north": (95, 1.6), "kottayam": (80, 1.5), "palakkad": (78, 2.0), "nilambur": (52, 0.6), "guruvayur": (86, 2.0),
              "dindigul": (95, 1.8), "pollachi": (93, 1.8), "podanur": (76, 1.2)},
    "mail": {"": (90, 2.6), "north": (92, 2.4), "kottayam": (93, 2.8), "palakkad": (80, 2.4), "nilambur": (60, 2.0), "guruvayur": (86, 2.4),
             "dindigul": (105, 3.4), "pollachi": (97, 3.2), "podanur": (76, 2.0)},
    "vb": {"": (100, 2.4), "north": (108, 2.4), "kottayam": (92, 2.4), "palakkad": (90, 2.6), "dindigul": (105, 2.4), "pollachi": (98, 2.4), "podanur": (76, 2.0)},
}
SPEED["sf"] = SPEED["mail"]
NO_CALL = {"TNU"}       # Tirunettur: its roads have no usable length, so nothing can stand there
PORTAL_MINUTES = 2.6    # 3 km to the edge of the map at 70 km/h
BIG = {"ERS", "QLN", "TVC", "PGT", "SRR", "TCR", "MDU", "TEN"}
MIDDLE = {"KTYM", "ERN", "KYJ", "CBE", "CLT", "TVCN", "DG", "NCJ", "ALLP"}


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def _const(text, name):
    """A constant array of a .gd file (numbers and strings only)."""
    m = re.search(r"const " + name + r" := (\[.*?\]\])", text, re.S)
    body = re.sub(r"#[^\n]*", "", m.group(1))
    return json.loads(body)


class Railway:
    def __init__(self):
        self.station = {}      # code -> {name, line, s, halt, roads, crossing}
        self.order = {}        # line -> [codes]
        self.tracks = {}       # frozenset(a, b) of neighbours -> 1 or 2
        self.adj = {}          # code -> {neighbour: (metres, dir at a, dir at b, link kmh or None)}
        self.depots = {"ERS", "ALLP", "KYJ", "QLN", "TVCN", "TVC", "NCJ", "CLT", "SRR", "TCR"}
        self.portals = dict(PORTALS)
        coast = load(os.path.join(DATA, "route.json"))
        north = load(os.path.join(DATA, "lines", "kozhikode.json"))
        ops = load(os.path.join(DATA, "operations.json"))
        self._line("", north["stations"] + coast["stations"], north["operations"]["stations"] + ops["stations"], north["sections"] + ops["sections"])
        k = load(os.path.join(DATA, "lines", "kottayam.json"))
        chord = load(os.path.join(DATA, "lines", "ernakulam_chord.json"))["kottayam_north"]
        shift = chord["cut_new"] - chord["cut_old"]
        moved = [dict(s, s=s["s"] + shift) for s in k["stations"]]
        self._line("kottayam", chord["stations"] + moved, chord["operations"] + k["operations"]["stations"], chord["sections"] + k["sections"][1:])
        for name in LINES:
            d = load(os.path.join(DATA, "lines", name + ".json"))
            self._line(name, d["stations"], d["operations"]["stations"], d["sections"])
            for x in d.get("depots") or []:
                self.depots.add(x["station"])
            t = d.get("terminus") or {}
            if t.get("depot") or t.get("stable_in_place"):
                self.depots.add(t["station"])
            if t.get("kind") == "portal" and not t.get("depot"):
                if name != "pollachi":   # with line A the Palani line runs on into Dindigul
                    self.portals["@" + t["station"]] = (t["station"], 1)
        # The junction cabins stand on the lines too.
        self._cabin("SRRB", "", -103714.879, "VTK", "SRR")
        self._cabin("SRRA", "palakkad", None, None, "MNUR")
        self._cabin("NBPA", "", 274674.214, "NJT", "NCJ")
        self._cabin("NBPB", "dindigul", 1614.496, None, "THX")
        gd = open(os.path.join(ROOT, "tools", "timetables", "kerala_overtakes.gd"), encoding="utf-8").read()
        ext = open(os.path.join(ROOT, "tools", "timetables", "kerala_extension.gd"), encoding="utf-8").read()
        for a, b, m, kmh, da, db in _const(gd, "JUNCTION_LINKS") + _const(ext, "LINKS"):
            self._join(a, b, m, da, db, kmh)
        for a, b in [("SRR", "SRRA"), ("SRRB", "SRRA"), ("SRR", "VDKS"), ("PNQ", "AMLR"), ("ERN", "ERSD"), ("ERS", "ERSD"), ("MVLK", "KYJ"), ("NCJ", "NBPB"), ("NBPA", "NBPB")] + [("PGT", "PGTN"), ("API", "DG"), ("POY", "CVM"), ("CIM", "PTJ"), ("DG", "KUTR"), ("MDU", "MES"), ("MEJ", "PYM"), ("TEN", "PCO"), ("TEN", "TYT")]:
            self.tracks.setdefault(frozenset((a, b)), 2 if (a, b) in [("SRRB", "SRRA"), ("MVLK", "KYJ"), ("MEJ", "PYM")] else 1)

    def _line(self, line, stations, operations, sections):
        roads = {o["code"]: o for o in operations}
        codes = []
        for s in stations:
            o = roads.get(s["code"], {})
            self.station[s["code"]] = {"name": s["name"], "line": line, "s": float(s["s"]), "halt": bool(s.get("halt")),
                                       "open": bool(o.get("passenger_open", True)) and s["code"] not in NO_CALL, "roads": len(o.get("roads", []))}
            codes.append(s["code"])
        self.order[line] = codes
        for a, b in zip(codes, codes[1:]):
            self._join(a, b, abs(self.station[a]["s"] - self.station[b]["s"]), 1, 1, None)
        for sec in sections:
            self.tracks[frozenset((sec["a"], sec["b"]))] = int(sec["tracks"])

    def _cabin(self, code, line, s, before, after):
        if s is None:
            s = 2200.0
        self.station[code] = {"name": code, "line": line, "s": s, "halt": True, "open": False, "roads": 2, "cabin": True}
        if before:
            t = self.tracks.get(frozenset((before, after)), 2)
            self.adj[before].pop(after, None)
            self.adj[after].pop(before, None)
            lo, hi = sorted((before, after), key=lambda c: self.station[c]["s"])
            self._join(lo, code, s - self.station[lo]["s"], 1, 1, None)
            self._join(code, hi, self.station[hi]["s"] - s, 1, 1, None)
            self.tracks[frozenset((lo, code))] = t
            self.tracks[frozenset((code, hi))] = t
        else:
            self._join(code, after, abs(self.station[after]["s"] - s), 1, 1, None)
            self.tracks[frozenset((code, after))] = 2

    def _join(self, a, b, m, da, db, kmh):
        self.adj.setdefault(a, {})[b] = (float(m), da, db, kmh)
        self.adj.setdefault(b, {})[a] = (float(m), -db, -da, kmh)

    def way(self, a, b):
        best, back, heap, done = {a: 0.0}, {}, [(0.0, a)], set()
        while heap:
            c, at = heapq.heappop(heap)
            if at in done:
                continue
            done.add(at)
            if at == b:
                out = [b]
                while out[0] != a:
                    out.insert(0, back[out[0]])
                return out
            for n, e in self.adj[at].items():
                if c + e[0] < best.get(n, 1e18):
                    best[n], back[n] = c + e[0], at
                    heapq.heappush(heap, (c + e[0], n))
        return None

    def expand(self, route):
        """(stations passed in order, waypoint flags by position, error). A flag is one of
        "call", "pass", "reverse"; portals are the first and last tokens."""
        marks, seq = {}, []
        points = []
        for i, raw in enumerate(route):
            if raw.startswith("@"):
                if i not in (0, len(route) - 1):
                    return None, None, "portal %s inside the route" % raw
                if raw not in self.portals:
                    return None, None, "no portal " + raw
                points.append((self.portals[raw][0], "portal"))
            else:
                code = raw.strip("~!")
                if code not in self.station:
                    return None, None, "no station " + code
                points.append((code, "reverse" if raw.endswith("!") else "pass" if raw.startswith("~") else "call"))
        seq = [points[0][0]]
        marks[0] = points[0][1]
        for (a, _), (b, kind) in zip(points, points[1:]):
            if a == b:
                if marks.get(len(seq) - 1) == "portal":
                    marks[len(seq) - 1] = kind if kind != "portal" else "portal"
                continue
            w = self.way(a, b)
            if w is None:
                return None, None, "no way from %s to %s" % (a, b)
            seq += w[1:]
            marks[len(seq) - 1] = kind
        # Directions: a train may turn only where the route says so.
        for k in range(1, len(seq) - 1):
            din = self.adj[seq[k - 1]][seq[k]][2]
            dout = self.adj[seq[k]][seq[k + 1]][1]
            if (din != dout) != (marks.get(k) == "reverse"):
                return None, None, ("would turn round at " if din != dout else "no turn possible at ") + seq[k]
        for i, end in ((0, route[0]), (len(seq) - 1, route[-1])):
            if end.startswith("@") and len(seq) > 1:
                want = self.portals[end][1]
                have = -self.adj[seq[0]][seq[1]][1] if i == 0 else self.adj[seq[-2]][seq[-1]][2]
                if want != have:
                    return None, None, "%s is not at that end of %s" % (end, seq[i])
        return seq, marks, None

    def km(self, seq):
        return sum(self.adj[a][b][0] for a, b in zip(seq, seq[1:])) / 1000.0

    def single(self, a, b):
        return self.tracks.get(frozenset((a, b)), 2) == 1

    def dwell(self, cls, code):
        """Minutes a train of the class stands at a call."""
        if cls == "local":
            return 1.0
        if cls == "vb":
            return 2.0
        return 4.0 if code in BIG else 2.0 if code in MIDDLE else 1.0

    def minutes(self, cls, seq, called, first_portal=False, last_portal=False):
        """Minutes from leaving seq[0] (or the portal beside it) to arriving at seq[-1] (or to
        the portal beside it), with the stands at the calls between."""
        table, called, total = SPEED[cls], set(called), 0.0
        for a, b in zip(seq, seq[1:]):
            m, _, _, kmh = self.adj[a][b]
            line = self.station[b]["line"] or self.station[a]["line"]
            if not line and self.station[b]["s"] < 0:
                line = "north"
            v = table.get(line, table["dindigul"])[0]
            total += m * 0.06 / (min(v, kmh) if kmh else v)
        lost = table[""][1]
        total += (PORTAL_MINUTES if first_portal else 0) + (PORTAL_MINUTES if last_portal else 0)
        between = [c for i, c in enumerate(seq) if c in called and (i > 0 or first_portal and len(seq) > 1) and (i < len(seq) - 1 or last_portal and len(seq) > 1)]
        # the published end itself is outside: its stand is the caller's
        if first_portal and between and between[-1] == seq[-1]:
            between.pop()
        if last_portal and between and between[0] == seq[0]:
            between.pop(0)
        return total + sum(lost + self.dwell(cls, c) for c in between) + lost

    def called(self, row, seq):
        if row["calls"] == "all":
            return {c for c in seq if self.station[c]["open"] and not self.station[c].get("cabin")}
        return set(row["calls"])

    def schedule(self, row):
        """The row's train station by station: [(code, minute it leaves)], counted on past
        midnight, the stations between the timed ones spaced by the running-time model; and
        [(from, to, minutes given, minutes the model needs)] for each timed stretch. The first
        and last points are the portals where the route has them."""
        seq, _, error = self.expand(row["route"])
        if error:
            raise ValueError(error)
        called, cls = self.called(row, seq), row["class"]
        first, last = row["route"][0], row["route"][-1]
        points = []              # (name, minutes on the model's clock, given minute or None)
        clock = 0.0
        if first.startswith("@"):
            points.append((first, 0.0, first))
        for i, c in enumerate(seq):
            if i:
                clock += self.minutes(cls, seq[i - 1:i + 1], ()) - SPEED[cls][""][1]
            elif first.startswith("@"):
                clock += PORTAL_MINUTES
            ends = (i == 0 and not first.startswith("@")) or (i == len(seq) - 1 and not last.startswith("@"))
            if c in called:
                clock += SPEED[cls][""][1] * (0.5 if ends else 1.0) + (0.0 if ends else self.dwell(cls, c))
            points.append((c, clock, c))
        if last.startswith("@"):
            points.append((last, clock + PORTAL_MINUTES, last))
        given, seen, at = [], set(), None
        for i, (c, m, name) in enumerate(points):
            if name in row["times"] and name not in seen:
                h, n = row["times"][name].split(":")
                t = int(h) * 60 + int(n)
                while at is not None and t < at - 1:
                    t += 1440
                given.append((i, t))
                seen.add(name)
                at = t
        out, legs = [(points[given[0][0]][0], float(given[0][1]))], []
        for (i, a), (j, b) in zip(given, given[1:]):
            need = points[j][1] - points[i][1]
            legs.append((points[i][0], points[j][0], b - a, need))
            for k in range(i + 1, j + 1):
                out.append((points[k][0], a + (b - a) * ((points[k][1] - points[i][1]) / need if need else 1.0)))
        return out, legs
