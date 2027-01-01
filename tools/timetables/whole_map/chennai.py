"""The rows of the day with the line to Chennai Beach, made from the whole-map catalogue and
from two lists of real trains that are READ WHERE THEY ARE and never kept here (they come from
a site that states no licence): --lines=<folder with lines-trains.csv/.md> and
--suburban=<folder with suburban-trains.csv, suburban-timetable.csv>. The output belongs in a
scratch folder, not in the repository.
  python chennai.py --lines=<dir> --suburban=<dir> --model=<model.json> --catalogue=catalogue.json
        --out=<rows.json> [--sets=<sets.json>]
What it does (docs/chennai/timetable.md): the trains that ended at the portal beyond Tamaraipadi run
on along their real way; those without a real train end where OURS below says; the real daily trains
that run only north of Dindigul and a weekday's suburban trains come in; suburban rakes and those of
short-turned stopping trains are given their next train ("forms"), always within one set, so that a
set can be left out without breaking a rake's day."""
import argparse
import collections
import csv
import json
import os
import re

SETS = {"local": "suburban trains", "north": "real daily trains north of Dindigul", "daily": "real daily trains", "someday": "trains of some days a week",
        "special": "specials (numbers with 0)", "weekly": "trains of one day a week", "made": "made up"}
# Ours beyond Dindigul with no real train behind them: None takes a train out; else its way beyond DG, calls, and far end's name.
EGMORE = (["TPJ", "VRI", "VM", "CGL", "TBM", "MS"], ["TPJ", "VRI", "VM", "CGL", "TBM", "MS"])
FAST = (["TPJ", "VM", "TBM", "MS"], ["TPJ", "VM", "TBM", "MS"])
OURS = {
    "S-NCJMAS": None, "S-TENMAS": None, "S-TCNTBM": None, "0634R": None, "S-MASPLK": None, "S-NCJHWH": None, "Z58A": None,
    "S-TVCMAS": EGMORE, "V-TNMAS": FAST, "D-MDUMAS": FAST, "06109R": (EGMORE[0][:-1], EGMORE[1][:-1]),
    "S-MDUPDY": (["TPJ", "VRI", "VM", "@VRA"], ["TPJ", "VRI", "VM"]), "S-TENKCG": (["TPJ", "@TPE"], ["TPJ"]), "07436": (["TPJ", "VRI", "VM", "@VKM"], ["TPJ", "VRI", "VM"]),
    "S-TPJPLK": (["TPJ"], ["TPJ"]), "S-TCNTPJ": (["TPJ"], ["TPJ"]), "X-NCKTPJ": (["TPJ"], "all"), "X-NCJTPJ": (["TPJ"], "all"), "X-TNTPJ": (["TPJ"], "all"),
    "X-MDUTPJ": (["TPJ"], "all"), "Z42A": (["TPJ"], "all"), "Z43A": (["TPJ"], "all"), "Z60A": (["TPJ"], "all"),
    "56718": ([], "all"), "X-MDVTPJ": ([], "all"), "Z57A": ([], "all"), "Z59A": ([], "all")}
NAMES = {"MS": "Chennai Egmore", "TBM": "Tambaram", "MSB": "Chennai Beach", "CGL": "Chengalpattu", "GI": "Guduvancheri", "KKDI": "Karaikkudi", "TPJ": "Tiruchirappalli",
         "RMM": "Rameswaram", "TPTY": "Tirupati", "PDY": "Puducherry", "MAQ": "Mangaluru Central", "VLNK": "Velankanni", "MQ": "Mannargudi", "TJ": "Thanjavur", "VM": "Villupuram",
         "DG": "Dindigul", "GNT": "Guntur", "SA": "Salem", "TDPR": "Tiruppadiripuliyur", "AJJ": "Arakkonam", "CJ": "Kanchipuram", "TMLP": "Tirumalpur", "GPD": "Gummidipundi"}
TITLES = {"12605": "Pallavan Superfast Express", "12653": "Rockfort Superfast Express", "16103": "Rameswaram Express", "16111": "MEMU Express", "16115": "Puducherry Express", "16159": "Mangaluru Express",
          "16175": "Velankanni Express", "16179": "Mannai Express", "16751": "Boat Mail Express", "16807": "Tiruchirappalli Express", "16865": "Uzhavan Express", "16867": "MEMU Express",
          "17261": "Tiruchirappalli Express", "22153": "Salem Superfast Express", "22661": "Sethu Superfast Express", "22675": "Cholan Superfast Express"}
STOCK = {"LHB": "lhb", "ICF": "icf", "LHB (Tejas)": "tejas", "Vande Bharat": "vb16", "MEMU": "memu3", "DEMU": "demu", "Amrit Bharat": "ab2"}
COLS = ["MSB", "MS", "TBM", "CGL", "VM", "VRI", "TPJ", "DG"]
# Suburban platforms at stations both pairs serve have codes of their own on the map.
SUBURBAN = {"MBM": "XMBM", "MS": "XMS", "KDKM": "MKK"}
RENUMBERED = {"20611", "20612", "20613", "20614", "20615", "20616", "22635", "22636"}
# Evening fasts sent down the main pair, as the morning ones come up it (assumed). 40903: its pair is open in the list. 49007: the list books it on the
# suburban one, but has it leave Beach after 40557 and be before it at Tambaram, which one track does not allow. The rake of 40903 lies by on
# road 2 at Beach through the day; 49007 starts on road 4, where trains can only start: the rake of 49006 cannot get there on this map.
FASTS = "40903,49007"
# The table keeps its reserve before Tambaram and before the ends of the line (11 and 6 to 10 minutes): a through train stands at Tambaram
# until its time, so long at the most, and may come in early at its end.
OUT = {"V-TNMAS", "V-MASTN"}  # made up, and only one of the pair finds a path
NOT_ON = {"Fr": {"06001"}}     # a special without a path that day
UNREAD = {"40415": ("40417", 30)}  # Egmore - Tambaram, some time after 19:00
EMU = "emu_chn"  # the Chennai suburban train (docs/chennai/emu.md)
HELD = 10
# The rake of the morning fast from Arakkonam goes on through Beach by Royapuram, as a train of the west line, some of which start at Beach
# (assumed). Six rakes come up the main pair in the morning and one goes down it in the evening: without this one lies by all day too many.
GOES_ON = {"40904"}
FARTHEST = 12  # minutes a local may leave from its published time at the most
WAITS = 4  # minutes a train may stand before Beach for a road
DAY = 86400
INF = float("inf")
NEW_LINES = {"villupuram", "chennai", "beach_suburban"}  # as the model names them: from Trichy on
TURN = 5          # minutes a suburban rake needs to turn
LONGEST = 45      # a rake that would stand longer lies by: no "forms"


def clock(m):
    return "%02d:%02d" % (m // 60 % 24, m % 60)


def minutes(t):
    m = re.match(r"(\d\d)[.:](\d\d)", t or "")
    return int(m.group(1)) * 60 + int(m.group(2)) if m else None


def real_ways(folder):
    """The real trains among ours: number -> times beyond Dindigul and way (lines-trains.md)."""
    out, on = {}, False
    for l in open(os.path.join(folder, "lines-trains.md"), encoding="utf-8"):
        if l.startswith("### Out of"):
            on = "N"
        elif l.startswith("### Into"):
            on = "S"
        elif l.startswith("### Without"):
            on = False
        elif on and l.startswith("| ") and not l.startswith("| No"):
            f = [x.strip() for x in l.strip().strip("|").split("|")]
            out[f[0]] = {"end": f[2], "way": on, "times": {c: minutes(t) for c, t in zip(["TMP", "DG", "TPJ", "VRI", "VM", "CGL", "TBM", "MS"], f[3:11]) if t}, "via": f[11]}
    return out


class Map:
    def __init__(self, path):
        d = json.load(open(path, encoding="utf-8"))
        self.codes = [s["code"] for s in d["stations"]]
        self.at = {c: i for i, c in enumerate(self.codes)}
        self.s = {s["code"]: s["s"] for s in d["stations"]}
        self.name = {s["code"]: s["name"] for s in d["stations"]}
        self.line = {s["code"]: s.get("line") for s in d["stations"]}
        self.station = {s["code"]: s["kind"] in ("major", "loop") for s in d["stations"]}
        self.open = {s["code"] for s in d["stations"] if s["open"]}
        self.portals, self.graph = d["portals"], d["graph"]
        road = {r: s["code"] for s in d["stations"] for r in s["roads"]}
        self.stations = d["stations"]
        self.into = {(road.get(k.split("|")[0]), to[0]) for k, v in d["links"].items() for to in v}  # (station, road one can come onto from it)

    def way(self, a, b):
        best, back, todo, done = {self.at[a]: 0}, {}, [self.at[a]], set()
        while todo:
            todo.sort(key=best.get)
            i = todo.pop(0)
            if i in done:
                continue
            done.add(i)
            for n, m, _ in self.graph[i]:
                if best[i] + m < best.get(n, 1e18):
                    best[n], back[n] = best[i] + m, i
                    todo.append(n)
        p = [self.at[b]]
        while p[0] != self.at[a]:
            p.insert(0, back[p[0]])
        return p

    def dirs(self, a, b):
        """(direction leaving a, direction arriving at b) of two neighbours."""
        for n, _, l in self.graph[a]:
            if n == b:
                if l:
                    return l["from_dir"], l["to_dir"]
                d = 1 if self.s[self.codes[b]] > self.s[self.codes[a]] else -1
                return d, d

    def turned(self, route):
        """The route with a mark where the train must change ends."""
        out = list(route)
        for i in range(1, len(route) - 1):
            c = route[i].strip("~!")
            p, n = route[i - 1], route[i + 1]
            come = -self.portals[p]["out"] if p.startswith("@") and self.portals[p]["station"] == c else self.dirs(*self.way(self.portals[p]["station"] if p.startswith("@") else p.strip("~!"), c)[-2:])[1]
            go = self.portals[n]["out"] if n.startswith("@") and self.portals[n]["station"] == c else self.dirs(*self.way(c, self.portals[n]["station"] if n.startswith("@") else n.strip("~!"))[:2])[0]
            out[i] = c + "!" if come != go else route[i].rstrip("!")
        return out


def ways(points, via, starts, ends):
    """The parts of a journey on the map, from its points north to south: [[token, ...], ...] and what is passed. A main line by Cuddalore or Thanjavur is off the map."""
    pts, parts = list(points), []
    chord = "Thanjavur" in via or "Cuddalore" in via
    north = "@MSB" if "Beach" in via or ("Egmore, Beach" in via) else "@RDY" if "Kanchipuram" in via else "@VKM" if "Katpadi" in via or "Tiruvannamalai" in via else None
    if chord and "TPJ" in pts and "VM" in pts:
        i = pts.index("TPJ")
        parts = [pts[:i] + ["@SXR"], ["@MCJ"] + pts[i:]]
    elif chord and "VM" in pts and not {"VRI", "TPJ", "DG"} & set(pts):
        parts = [pts + ["@SXR"]]
    else:
        parts = [pts]
    if north and parts[0][0] in ("MS", "CGL", "VM", "TBM"):
        parts[0].insert(0, north)
    return parts


WEEK = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]


def runs_on(row, day):
    """Whether a row's train runs on a day of the week. One whose days were not read, but which runs on some only, gets as many by lot."""
    days = (row.get("runs") or {}).get("days")
    if days and days != "daily":
        return day in days.split() if isinstance(days, str) else day in days
    if days == "daily" or not 0 < row["days"] < 7 or row["class"] == "local" or row["evidence"] == "invented":
        return True
    return (sum(map(ord, row["key"])) + WEEK.index(day) * 3) % 7 < row["days"]


def under_way(m, row, stands, anywhere=False):
    """The same train of the evening before, from the first call it leaves after midnight on: a row, or None if it is not on the way then or
    has less than half an hour to go or (unless `anywhere`) does not come to the new line after it."""
    if stands[0][3] >= DAY or stands[-1][2] < DAY + 1200:
        return None
    # The places it goes by, and where each point of its route is among them.
    at, seq = [], []
    for t in row["route"]:
        c = m.portals[t]["station"] if t[0] == "@" else t.strip("~!")
        seq += [m.at[c]] if not seq else m.way(m.codes[seq[-1]], c)[1:]
        at.append(len(seq) - 1)
    where, k = [], 0
    for s in stands:
        i = m.at[s[1].split("_")[0]]
        k = seq.index(i, k)
        where.append(k)
    for (n, road, arr, dep, *_), k in zip(stands[:-1], where):
        c = m.codes[seq[k]]
        if dep < DAY + 120 or c not in row["calls"] or not m.station[c]:
            continue
        rest = [t for t, x in zip(row["route"], at) if x > k]
        if not rest or stands[-1][2] - dep < 1800 or not anywhere and sum(m.line[m.codes[x]] in NEW_LINES for x in seq[k:]) < 2:
            return None
        s = (dep - DAY) // 60
        out = {**row, "key": row["key"] + "Y", "pair": None, "from": NAMES.get(c, m.name[c]), "route": [c] + rest, "calls": [x for x in row["calls"] if m.at[x] in seq[k:]], "must": "must", "move": 20,
               "times": {c: "%02d:%02d" % (s // 60, s % 60)}, "why": "The train of the evening before, on the way when the day begins"}
        out.pop("forms", None)
        out["platforms"] = {x: [None, v[1]] for x, v in row.get("platforms", {}).items() if v[1]} or None
        return {k: v for k, v in out.items() if v is not None or k in row}
    return None


def main():
    p = argparse.ArgumentParser()
    for a in ("lines", "suburban", "model", "catalogue", "out"):
        p.add_argument("--" + a, required=True)
    p.add_argument("--sets")
    p.add_argument("--again", help="a plan made from these rows: its suburban trains' times decide which rake goes on as which train")
    p.add_argument("--fasts", default=FASTS, help="trains sent down the main pair though no list says so")
    p.add_argument("--weekday", choices=WEEK, help="one real weekday: a train of some days runs only if it is its day (the list `runs.txt`)")
    p.add_argument("--under-way", help="a plan made from these rows: a train of it that is on the way at midnight and comes to the new line after it gets a copy that is on the way when the day begins")
    p.add_argument("--shed", default="", help="keys of suburban trains whose rake goes by Tambaram's shed instead of turning at the platform there, by commas or @file")
    p.add_argument("--day", help="a plan (plan.mjs --plan=): of the catalogue only the trains it holds")
    a = p.parse_args()
    data = json.load(open(a.catalogue, encoding="utf-8"))
    if a.day:
        held = json.load(open(a.day, encoding="utf-8"))["trains"]
        data["services"] = [r for r in data["services"] if r["key"] in held]
    m = Map(a.model)
    real = real_ways(a.lines)
    listed = {r["no"]: r for r in csv.DictReader(open(os.path.join(a.lines, "lines-trains.csv"), encoding="utf-8"))}
    rows, sets, notes = [], {}, []

    def put(row, group):
        row["route"] = m.turned(row["route"])
        # A place beside the portal it leaves by is no waypoint of its own when it is passed.
        rows.append(row)
        sets[row["key"]] = group

    def group_of(r):
        if r["evidence"] == "invented" or r["days"] == 0:
            return "made"
        if (r["real"] or r["key"]).startswith("0"):
            return "special"
        return "daily" if r["days"] >= 5 else "weekly" if r["days"] == 1 else "someday"

    made = {}
    for k, v in OURS.items():
        made[k] = v
    for r in data["services"]:
        if r["key"] not in made and r["pair"] in made:
            made[r["key"]] = made[r["pair"]]
    for r in data["services"]:
        r, k = dict(r), r["key"]
        out = r["route"][-1] == "@TMP"
        if "@TMP" not in r["route"]:
            put(r, group_of(r))
            continue
        south = r["route"][:-1] if out else r["route"][1:]
        times = {c: t for c, t in r["times"].items() if c != "@TMP"}
        if k in real:
            v = real[k]
            pts = ["DG"] + [c for c in ("TPJ", "VRI", "VM", "CGL", "TBM", "MS") if c in v["times"]]
            via = v["via"]
            if via.startswith("today NOT"):
                pts, via = ["DG", "TPJ", "VRI", "VM", "CGL", "TBM"], ""
            t = {c: x for c, x in v["times"].items() if c in pts}
            end = {"Tiruchchirappalli Jn": "TPJ", "Chennai Egmore": "MS", "Tambaram": "TBM"}.get(v["end"])
            if "Karur" in via:
                parts = [["@TPE", "TPJ", "DG"]]
            else:
                if end and end not in pts:
                    pts.append(end)
                parts = ways(pts[::-1], via, None, None)
                if end is None and not parts[0][0].startswith("@"):
                    parts[0].insert(0, "@MCJ" if "Thanjavur" in via else "@MSB")
            stops = set(listed.get(k, {}).get("calls", "").split()) if k in listed else set()
            for n, part in enumerate(parts):           # north to south
                last = n == len(parts) - 1             # the part with Dindigul in it
                calls = [c for c in m.codes if c in stops] if stops else [c for c in part if c[0] != "@"]
                reach = {m.codes[i] for x, y in zip([q for q in part], part[1:]) for i in m.way(*(m.portals[z]["station"] if z[0] == "@" else z for z in (x, y)))}
                calls = [c for c in calls if c in reach and c in m.open] + [c for c in part if c[0] != "@" and c not in calls]
                q = dict(r)
                here = {c: clock(x) for c, x in t.items() if c in part}
                if last:
                    full = part if not out else part[::-1]
                    assert full[-1 if not out else 0] == "DG", (k, full)
                    q["route"] = south[:-1] + full if out and south[-1].strip("!~") == "DG" else full[:-1] + south if not out and south[0].strip("!~") == "DG" else south + full if out else full + south
                    q["calls"] = r["calls"] if r["calls"] == "all" else list(dict.fromkeys(list(r["calls"]) + calls if out else calls + list(r["calls"])))
                    q["times"] = {**times, **{c: x for c, x in here.items() if c != "DG" or "DG" not in times}} if out else {**{c: x for c, x in here.items() if c != "DG" or "DG" not in times}, **times}
                else:
                    q["key"], q["pair"] = k + "T", (r["pair"] or k) + "T"
                    q["route"] = part[::-1] if out else part
                    q["calls"], q["times"] = calls, here
                put(q, group_of(r))
            continue
        assert k in made, k
        if made[k] is None:
            notes.append(k + " taken out")
            continue
        north, calls = made[k]
        far = {"MS": "Chennai Egmore", "TBM": "Tambaram", "TPJ": "Tiruchirappalli"}.get(north[-1] if north else "", None) or ("Dindigul" if not north else None)
        if far:
            r["to" if out else "from"] = far
        r["route"] = south + north if out else north[::-1] + south
        if south[-1 if out else 0].strip("!~") != "DG":
            r["route"] = south + ["DG"] + north if out else north[::-1] + ["DG"] + south
        if r["calls"] != "all":
            r["calls"] = list(r["calls"]) + list(calls) if out else list(calls)[::-1] + list(r["calls"])
        r["times"] = times
        put(r, "made")

    # The real daily trains that run only north of Dindigul.
    ours = {r["key"] for r in data["services"]} | {r["real"] for r in data["services"] if r["real"]}
    for no, r in listed.items():
        d = r["days_at_first_point"]
        days = 7 if d == "daily" else 7 - len(d.split()) + 1 if d.startswith("not") else len(d.split())
        if r["direction"] == "cross" or days < 5 or no in RENUMBERED or no in real:
            continue
        pts = [c for c in COLS if r[c + "_dep"] or r[c + "_arr"]]
        via = "" if "north by" in r["via"] else r["via"]
        parts = ways(pts, via, None, None)
        first, last = parts[0], parts[-1]
        ends = (r["from"], r["to"]) if r["direction"] == "S" else (r["to"], r["from"])
        # The far end where it lies off the map to the south.
        if ends[1] not in last and not last[-1].startswith("@"):
            last.append("@KRMG" if "Pudukkottai" in via else "@TPE" if "Karur" in via else "@MKSP" if "Salem" in via else "@VRA" if ends[1] == "PDY" else "@UMG" if ends[1] == "TDPR" else "?")
        if last[-1] == "TPJ" and ends[1] != "TPJ":
            last.append("@KRMG")
        if ends[1] == "TDPR":   # from Trichy by Vriddhachalam
            parts = [["@UMG", "VRI", "TPJ"]]
            if r["direction"] == "N":
                pass
        if set(ends) == {"TPJ", "TDPR"}:
            parts = [["@UMG", "VRI", "TPJ"]]
        title = TITLES.get(no) or TITLES.get(str(int(no) - 1)) or ("DEMU" if no[0] == "7" else "MEMU")
        cls = "local" if no[0] in "567" else "sf" if no[:2] in ("12", "20", "22") else "mail"
        stock = STOCK.get(r["stock_inferred"], "memu3" if no in ("16867", "16868") else "icf")
        stops = r["calls"].split()
        for n, part in enumerate(parts):
            part = list(part) if r["direction"] == "S" and set(ends) != {"TPJ", "TDPR"} or (r["from"] == "TDPR") else part[::-1]
            reach = {m.codes[i] for x, y in zip(part, part[1:]) for i in m.way(*(m.portals[z]["station"] if z[0] == "@" else z for z in (x, y)))}
            t = {c: clock(minutes(r[c + "_dep"]) if minutes(r[c + "_dep"]) is not None else minutes(r[c + "_arr"])) for c in part if c in COLS}
            if part[-1] in COLS and minutes(r[part[-1] + "_arr"]) is not None:
                t[part[-1]] = clock(minutes(r[part[-1] + "_arr"]))
            half = "T" if n else "N" if no in ours else ""    # N: our own train of that number runs elsewhere on the map
            key, other = no + half, str(int(no) + (1 if int(no) % 2 else -1)) + half
            put({"key": key, "pair": other, "name": title, "real": no, "class": cls, "stock": stock, "from": NAMES[r["from"]], "to": NAMES[r["to"]], "route": part,
                 "calls": [c for c in stops if c in reach and c in m.open] + [c for c in part if c in COLS and c not in stops], "times": t, "move": 20, "must": "must", "days": days, "evidence": "published",
                 "why": "The real train", "engine": None, "runs": None, "worth": None}, "north")

    # A weekday's suburban trains of the South line.
    trains = {t["train"]: t for t in csv.DictReader(open(os.path.join(a.suburban, "suburban-trains.csv"), encoding="utf-8"))}
    table = collections.defaultdict(list)
    for r in csv.DictReader(open(os.path.join(a.suburban, "suburban-timetable.csv"), encoding="utf-8")):
        table[r["train"]].append(r)
    # A train that runs but whose times the source did not give: as the next one of its kind, so many minutes earlier (assumed).
    for no, (like, by) in UNREAD.items():
        if no not in trains and like in trains:
            trains[no] = {**trains[like], "train": no}
            table[no] = [{**r, "train": no, **{k: clock(minutes(r[k]) - by) for k in ("arr", "dep") if r.get(k)}} for r in table[like]]
    emu = []
    for no, t in trains.items():
        if t["days_MTWTFSS"][2] != "1" or t["line"] not in ("South", "South+North"):
            continue
        stops = table[no]
        i = [j for j, r in enumerate(stops) if r["station"] in ("MSB", "MS", "TBM", "GI", "CGL")]
        if i[0] == i[-1]:
            continue
        here, beyond_in, beyond_out = stops[i[0]:i[-1] + 1], i[0] > 0, i[-1] < len(stops) - 1
        main_pair = t["pair"].startswith("main") or no in a.fasts.split(",")
        codes = [r["station"] if main_pair and r["station"] in m.at else SUBURBAN.get(r["station"], r["station"]) for r in here]
        for j in (0, -1):     # an end at Egmore is on the main pair's side
            codes[j] = here[j]["station"]
        t0 = minutes(here[0]["dep"] or here[0]["arr"])
        t1 = minutes(here[-1]["arr"] or here[-1]["dep"])
        at = {c: clock(minutes(r["dep"] or r["arr"])) for c, r in zip(codes, here)}
        at[codes[-1]] = clock(t1)
        route = [codes[0], codes[-1]]
        north = {"MSB", "MS"} & set(route)
        between = [] if not north else (["~MBM", "MS"] if "MSB" in route else ["~MBM"]) if main_pair or "MS" in route else ["GDY"]
        if between and codes[0] in ("MSB", "MS"):
            between = between[::-1]
        # From Egmore and to it by the main pair, whose stations between have no platform of their own.
        mid = ["TBM"] if north and {"CGL", "GI"} & set(route) else []
        route = [codes[0]] + (mid + between if codes[-1] in ("MSB", "MS") else between + mid) + [codes[-1]]
        gone = lambda j, side: beyond_in if side == 0 else beyond_out
        south_in, south_out = beyond_in and codes[0] == "CGL", beyond_out and codes[-1] == "CGL"
        if south_in:
            route.insert(0, "@RDY")
        if south_out:
            route.append("@RDY")
        reach = {m.codes[x] for y, z in zip([q.strip("~") for q in route if q[0] != "@"], [q.strip("~") for q in route if q[0] != "@"][1:]) for x in m.way(y, z)}
        frm = NAMES[t["from"]] if south_in or not beyond_in else NAMES[codes[0]]
        to = NAMES[t["to"]] if south_out or not beyond_out else NAMES[codes[-1]]
        d0 = t0 + (1440 if t0 < 150 else 0)
        d1 = t1
        while d1 < d0:
            d1 += 1440
        if no in GOES_ON:
            route = route + ["@MSB"]
        row = {"key": "E" + no, "pair": None, "name": "EMU Local", "real": no, "class": "local", "stock": EMU, "from": frm, "to": to, "route": route, "calls": [c for c in dict.fromkeys(codes) if c in reach and c in m.open],
               "times": at, "move": 6, "must": "must", "days": 5, "evidence": "published", "why": "The real suburban train", "engine": None, "runs": None, "worth": None, "on_time": {"TBM": HELD, "MS": HELD}, "farthest": FARTHEST}
        if main_pair or "MS" in (codes[0], codes[-1]):  # without its stops it is half an hour quicker than the list: shared between its ends
            row["on_time"]["middle"] = True
        emu.append({"row": row, "dep": d0, "arr": d1, "dueo": d0, "duez": d1, "o": codes[0], "z": codes[-1], "pin": south_in, "pout": south_out, "main": main_pair or "MS" in (codes[0], codes[-1])})
        emu[-1]["pout"] = emu[-1]["pout"] or no in GOES_ON

    ac = lambda n: emu[n]["row"]["key"].startswith("E49")  # one air-conditioned rake runs all of these
    # A train that runs past stations among stopping ones needs a long gap before it: it is laid down first, and they go round it.
    for x in emu:
        calls, way = x["row"]["calls"], [q["row"]["calls"] for q in emu if (q["o"], q["z"]) == (x["o"], x["z"])]
        if ac(emu.index(x)):
            x["row"]["own_rake"] = True
        if ac(emu.index(x)) and x["main"] or not x["main"] and len(calls) < max(map(len, way)) - 3:
            x["row"]["worth"] = -1
            if not x["main"]:  # it keeps the pace of the list too, or it runs up to the train before it
                x["row"]["on_time"] = {**{c: 2 for c in calls}, **x["row"]["on_time"]}
            notes.append("%s first, a fast train" % x["row"]["key"])
    # The next train of each rake: the freshest rake that is ready goes, so that platforms are free soon and the others lie by.
    if a.again:
        laid = json.load(open(a.again, encoding="utf-8"))["trains"]
        for x in emu:
            if x["row"]["key"] in laid:
                s = laid[x["row"]["key"]]["stands"]
                x["dep"], x["arr"] = s[0][3] / 60, s[-1][2] / 60
        # One that is not laid down yet takes as long as the others on its way: often less than the list gives it.
        took = collections.defaultdict(list)
        for x in emu:
            if x["row"]["key"] in laid:
                took[x["o"], x["z"], x["main"]].append(x["arr"] - x["dep"])
        for x in emu:
            same = sorted(took[x["o"], x["z"], x["main"]])
            if x["row"]["key"] not in laid and same:
                x["arr"] = x["dep"] + same[len(same) // 2]
    shed = set((open(a.shed[1:], encoding="utf-8").read() if a.shed.startswith("@") else a.shed).replace("\n", ",").split(","))
    links = 0

    def link(a1, b1, platforms):
        nonlocal links
        emu[a1]["row"]["forms"] = emu[b1]["row"]["key"]
        emu[a1]["on"], emu[b1]["off"] = platforms, platforms
        links += 1

    # The air-conditioned rake runs its trains one after another by their numbers; between two that are far apart it goes to a yard.
    cool = sorted((x["row"]["key"], n) for n, x in enumerate(emu) if x["row"].get("own_rake"))
    joined = set()
    for (_, p), (_, q) in zip(cool, cool[1:]):
        if emu[p]["z"] == emu[q]["o"] and emu[q]["dueo"] - emu[p]["duez"] <= 2 * LONGEST and not emu[p]["main"] and not (emu[q]["main"] and emu[p]["z"] == "MSB"):  # (road 1 at Beach is shared out below)
            st = emu[p]["z"]
            link(p, q, {"MSB": None, "CGL": ["P5", "P6", "P7"], "TBM": ["P9", "P10", "P11"]}[st])
            joined.update((("z", p), ("o", q)))
    # Beach. A rake that came by the main pair can go out on the suburban one from road 1 alone: they turn there one after another, each gone
    # before the next comes, as the trains on road 4 at Tambaram do. (Road 4 cannot be entered from Egmore.)
    ends = lambda st, side: sorted((x["arr" if side == "z" else "dep"], n) for n, x in enumerate(emu) if x[side] == st and not x["pout" if side == "z" else "pin"])
    gone = set(joined)
    booked = lambda side: ends("MSB", side)

    def one_road(come, go, platforms):
        """The next trains for rakes that turn on one road one after another: all chosen together. come, go: (minute, index); some minutes
        too few are made up by the trains' moving."""
        best = {None: (0, [])}  # by the train taken last
        for i, (t, n) in enumerate(come):
            new = {}
            until = come[i + 1][0] if i + 1 < len(come) else INF
            for last, (cost, taken) in best.items():
                for d, k in [g for g in go if t - 10 <= g[0] <= t + 60 and g[1] not in taken][:9] + [(None, None)]:
                    if d is None:
                        c = cost + 400
                    elif ac(k) != ac(n):
                        continue
                    else:
                        c = cost + max(0, t + TURN - d) ** 2 + max(0, d + 4 - until) ** 2 + .3 * (d - t)
                    if k not in new or c < new[k][0]:
                        new[k] = (c, taken + [k])
            best = new
        for (t, n), k in zip(come, min(best.values(), key=lambda v: v[0])[1] if come else []):
            if k is None:
                notes.append("no train back for %s" % emu[n]["row"]["key"])
                emu[n]["on"] = platforms
            else:
                link(n, k, platforms)
                gone.add(("o", k))
            gone.add(("z", n))

    # One that goes out by the main pair lies by on road 2, which leads to that pair only. It takes the rake that comes closest behind another.
    for t, n in [e for e in booked("o") if emu[e[1]]["main"]]:
        if ac(n):
            emu[n]["off"] = ["P4"]
            gone.add(("o", n))
            continue
        came = [e for e in booked("z") if emu[e[1]]["main"]]
        near = sorted((q[0] - p[0], q[1]) for p, q in zip(came, came[1:]) if ("z", q[1]) not in gone and not ac(q[1]) and q[0] + TURN <= t)
        if near:
            link(near[0][1], n, ["P2"]); gone.update((("z", near[0][1]), ("o", n)))
    one_road([e for e in booked("z") if emu[e[1]]["main"] and ("z", e[1]) not in gone], [e for e in booked("o") if ("o", e[1]) not in gone and not emu[e[1]]["main"]], ["P1"])
    # Tambaram: a train from Egmore comes in on 2, 4 or 6, and of these only 4 leads back north. It turns there and goes with the next train.
    one_road([e for e in ends("TBM", "z") if emu[e[1]]["o"] == "MS"], [e for e in ends("TBM", "o") if ("o", e[1]) not in gone and emu[e[1]]["z"] in ("MS", "MSB")], ["P4"])
    # Beach, the roads that lead to the suburban pair and from it: the freshest rake that is ready goes first, so a road is soon free again, and what is
    # over lies by till the evening. The rakes that lie by go into the sidings, those that lie longest first; one more stands on the road a siding
    # opens from alone, which it shuts meanwhile.
    beach = sorted(r.split("_")[1] for st, r in m.into if st == "MSF" and r.startswith("MSB_"))
    TURNS = {"MSB": ["P6", "P7"], "MS": ["P1", "P2", "P3", "P6", "P7", "P9"], "TBM": [p for p in ("P1", "P9", "P10", "P11") if ("TBMS", "TBM_" + p) in m.into], "GI": None, "CGL": ["P5", "P6", "P7"]}
    # (At Egmore no yard takes them: the last in stands on road 7, which the others need least, till the last start of the next morning.)
    YARD = {"MS": ["P7"], "MSB": beach, "TBM": ["P10", "P11"], "CGL": ["P5", "P6"]}
    # The sidings, the one that most of these roads lead to first; a rake that uses one must come to and leave from a road that leads to it.
    yard = next(x for x in m.stations if x["code"] == "MSB")["yard"]["end"]
    reach_of = collections.defaultdict(set)
    for side in yard.values():
        for r, spots in side.items():
            for spot in spots:
                if r.split("_")[1] in beach:
                    reach_of[spot["at"]].add(r.split("_")[1])
    places = sorted((sorted(v) for v in reach_of.values()), key=lambda v: (-len(v), v))
    over, stack, lie = [], [], []
    for t, leaves, n in sorted([(t + TURN, 0, n) for t, n in ends("MSB", "z") if ("z", n) not in gone and not emu[n]["main"]] + [(t, 1, n) for t, n in ends("MSB", "o") if ("o", n) not in gone and not emu[n]["main"]]):
        if not leaves:
            stack.append((t - TURN, n))
        elif any(ac(s[1]) == ac(n) for s in stack):
            s = [s for s in stack if ac(s[1]) == ac(n)][-1]
            stack.remove(s)
            if t - s[0] <= LONGEST:
                link(s[1], n, beach)
            else:
                lie.append((s[0], t, s[1], n))
    lie += [(t, 2 * DAY, n, None) for t, n in stack]
    held = []
    for t0, t1, one, to in sorted(lie, key=lambda x: (x[0], -x[1])):
        held = [h for h in held if h[0] > t0]
        free = [v for v in places[::-1] if v not in [h[1] for h in held]]
        if free:
            held.append((t1, free[0]))
            emu[one]["on"] = free[0]
            if to is not None:
                emu[to]["off"] = free[0]
        elif to is not None and places[-1] not in [h[2] for h in held if len(h) > 2]:
            held.append((t1, None, places[-1]))
            link(one, to, places[-1])
        elif to is None and t0 > max(t for t, n in ends("MSB", "o")) - 60 and [p for p in beach if [p] not in [h[2] for h in held if len(h) > 2]]:  # the last of the day stay on the roads
            road = [[p] for p in beach[::-1] if [p] not in [h[2] for h in held if len(h) > 2]][0]
            held.append((t1, None, road))
            emu[one]["on"] = road
        else:
            over.append("%02d:%02d" % (t0 // 60 % 24, t0 % 60))
    notes.append("lie by at Beach: " + ", ".join("%02d:%02d-%s" % (x[0] // 60 % 24, x[0] % 60, "night" if x[3] is None else "%02d:%02d" % (x[1] // 60 % 24, x[1] % 60)) for x in sorted(lie)))
    notes.append("more rakes at Beach than its suburban roads %s and %d siding(s) hold: %s" % ("/".join(beach), len(places), " ".join(over) or "never"))
    del TURNS["MSB"]
    for st in TURNS:
        ev = [(t + TURN, 0, n) for t, n in ends(st, "z")] + [(t, 1, n) for t, n in ends(st, "o")]
        stack = []
        for t, leaves, n in sorted(ev):
            if ("o" if leaves else "z", n) in gone or (st == "TBM" and emu[n]["row"]["key"] in shed):
                continue
            if not leaves:
                stack.append((t, n))
                continue
            fit = [s for s in stack if t - s[0] + TURN <= (120 if st == "MS" else LONGEST) and not (st == "MSB" and (emu[n]["main"] or emu[s[1]]["main"]))]
            fit = [s for s in fit if ac(s[1]) == ac(n)]
            if fit:
                # At Egmore the first rake in is the first out, as the published times have it (nine in, nine out); there are roads enough to wait on.
                one = fit[0 if st == "MS" else -1]
                stack.remove(one)
                south = st == "TBM" and emu[one[1]]["o"] == "CGL" or st == "TBM" and emu[n]["z"] == "CGL"
                link(one[1], n, TURNS[st] + ["P11"] if south and "P11" not in TURNS[st] else TURNS[st])
    for x in emu:
        r = x["row"]
        for st, way, inn in ((x["o"], 0, x["pin"]), (x["z"], 1, x["pout"])):
            named = x.get("off" if way == 0 else "on", YARD.get(st))
            if not inn and named and not (st == "MSB" and x["main"] and named is beach):
                r.setdefault("platforms", {}).setdefault(st, [None, None])[way] = named
    for x in emu:
        put(x["row"], "local")
    # Other rakes that can change ends (Vande Bharat, MEMU, DEMU): the yards for hauled rakes do not take them. One that comes in by day goes out
    # as the next train of its kind and set from that platform; at Tambaram it goes by the shed.
    rows[:] = [r for r in rows if r["key"] not in OUT and r["key"] not in NOT_ON.get(a.weekday, ())]
    UNITS, WAIT = ("vb", "memu", "demu"), {"MS": 180, "VM": 360, "TBM": 180}
    laid = json.load(open(a.again, encoding="utf-8"))["trains"] if a.again else {}
    when = lambda r, w: laid[r["key"]]["stands"][w][3 if w == 0 else 2] / 60 if r["key"] in laid else minutes(r["times"][r["route"][w]]) if r["route"][w] in r["times"] else None
    units = [r for r in rows if r["stock"].startswith(UNITS)]
    for st in WAIT:
        come = sorted((when(r, -1), r["key"], r) for r in units if r["route"][-1] == st and not r.get("forms") and when(r, -1) is not None)
        go = sorted((when(r, 0), r["key"], r) for r in units if r["route"][0] == st and when(r, 0) is not None)
        for t, _, r in come:
            for g in sorted(go, key=lambda g: g[1] != r["pair"]):  # its own return first
                if t + 15 <= g[0] <= t + WAIT[st] and (g[2]["stock"], sets[g[1]]) == (r["stock"], sets[r["key"]]):
                    r["forms"] = g[1]
                    links += 1
                    go.remove(g)
                    break
    # What the yards for hauled rakes are reached from (the lead's table of 29 Dec); nothing ends on Egmore's 4, 5 and 8.
    for r in rows:
        if r["stock"] != EMU:
            for st, way in ((r["route"][0], 0), (r["route"][-1], 1)):
                named = {"MS": ["P1", "P2", "P3", "P6", "P9"], "TBM": ["P6", "P8"] if r["stock"].startswith(UNITS) else ["P2", "P4", "P6"],
                         # (No yard within 100 km of Villupuram: a rake without a next train ends on a loop that nobody needs for hours.)
                         "VM": ["P5", "P7", "P8"] if way and r["stock"].startswith(UNITS) and not r.get("forms") else None}.get(st)
                near = m.codes[m.way(r["route"][-2].strip("~!"), st)[-2]] if named and way and r["route"][-2][0] != "@" else None
                if st == "VM" and named and near:
                    named = [p for p in named if (near, st + "_" + p) in m.into] or named
                if named and near and not any((near, st + "_" + p) in m.into for p in named):
                    notes.append("%s cannot reach %s at %s" % (r["key"], "/".join(named), st))
                elif named:
                    r.setdefault("platforms", {}).setdefault(st, [None, None])[way] = named
    # The third line Chengalpattu - Guduvancheri, one track worked both ways: for the trains that call at none of the halts (they have no platform on it), in the direction most locals go, towards Chennai till noon and from it
    # after (assumed). The game's dispatcher chooses for itself; the plan has to know that there is room.
    for r in rows:
        free = [x for x, halts in (("CGL-SKL", {"PWU"}), ("SKL-GI", {"MMNK", "CTM", "POTI"})) if r["calls"] != "all" and not halts & set(r.get("calls") or [])]
        if free:
            way = [c.strip("~!") for c in r["route"]]
            if "VM" in way or "@VRA" in way or "@SXR" in way or "CGL" in way:
                t = next((minutes(r["times"][c]) for c in ("CGL", "TBM", "MS", "VM") if c in r["times"]), None)
                north = next((c for c in reversed(way) if c in ("MS", "TBM", "MSB", "@MSB")), None)
                if t is not None and north and (way.index(north) == len(way) - 1 or way[-1] == "@MSB") == (t < 720):
                    r["past"] = free
    if a.weekday:
        out = [r for r in rows if not runs_on(r, a.weekday)]
        rows = [r for r in rows if runs_on(r, a.weekday)]
        notes.append("%d services do not run on %s" % (len(out), a.weekday))
        for r in out:
            del sets[r["key"]]
    if a.under_way:
        laid = json.load(open(a.under_way, encoding="utf-8"))["trains"]
        copies = [c for c in (under_way(m, r, laid[r["key"]]["stands"]) for r in rows if r["key"] in laid and r["stock"] != EMU and (not a.weekday or runs_on(r, WEEK[WEEK.index(a.weekday) - 1]))) if c]
        for c in copies:
            put(c, "under way")
        notes.append("%d on the way when the day begins" % len(copies))
    data["services"] = rows
    json.dump(data, open(a.out, "w", encoding="utf-8"))
    if a.sets:
        json.dump(sets, open(a.sets, "w", encoding="utf-8"), indent=0)
    print("%d rows: %s; %d trains go on by forms" % (len(rows), ", ".join("%d %s" % (n, g) for g, n in collections.Counter(sets.values()).most_common()), links))
    keys = collections.Counter(r["key"] for r in rows)
    print("twice:", [k for k, n in keys.items() if n > 1])
    print("; ".join(notes))


if __name__ == "__main__":
    main()
