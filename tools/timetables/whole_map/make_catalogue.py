"""make_catalogue.py: writes catalogue.json, the list of trains of the whole-map day.
Run from anywhere: python make_catalogue.py   (standard library only, a second or two)

trains.txt holds the expresses, a pair a line:
  out|back|name|class|stock|days|first|last|route|calls|times out|times back|options
halts.txt the halts read for a train, which go before the calls named in trains.txt.
locals.txt the stopping trains, one a line:
  key|pair|name|stock|days|first|last|route|times|options
and OWN below the day's own stopping trains, from today's day.
engines.txt the engine or unit where one was looked into, with its source; it replaces the stock above.
  days: days a week it really runs (0: no such train). first, last: the journey's ends in
  words where they lie beyond the map. calls: a set (MAIL, SF, FAST), +CODE and -CODE, or
  station codes. times: "CODE HHMM" as published: a departure, but an arrival at the last
  station before the map's edge and at the journey's end. "?" after a time: not read as such
  (a departure put a usual stand after the arrival that was read, the least the game's line
  allows where the real train is quicker, or an estimate). The times at the portals are worked
  out from the nearest of them with railway.py's running times.
  options: must / want / spare, move=N, why=... (last), shiftout=N / shiftback=N / shift=N
  (minutes from the published times: the row's evidence becomes "pattern"), ev=...,
  light (an engine alone, between two yards), evout= evback= (that way of a real train was not found and is made up), nonumber (a real train whose number was not read), a key ending in T: the other half of a real
  train that leaves the map and comes back; invented, cut=<real far end off the map>, back... (the return's own route, class, name)."""
import json
import os
import re

import railway

HERE = os.path.dirname(os.path.abspath(__file__))
READ = "2026-12-26"
MAIL = """NCJ NJT ERL KZT PASA NYY TVC TVCN KZK KVU VAK PVU QLN STKT KPY KYJ MVLK CNGR TRVL CGY KTYM ETM PVRD TRTR ERN ERS
 HAD AMPA ALLP SRTL TUVR AWY AFK CKI IJK TCR WKI OTP PGT PTJ CBE SRR PTB KTU TIR PGI FK CLT GUV NIL PGTN KLGD POY UDT PLNI ODC DG
 VLY NNN TEN MEJ CVP SRT VPT TMQ MDU SDN KQN""".split()
SF = "NCJ NJT TVC TVCN QLN KYJ CNGR TRVL KTYM ERN ERS ALLP AWY TCR PGT CBE SRR TIR CLT GUV TEN CVP VPT MDU DG POY PLNI".split()
FAST = "TVC TVCN QLN KTYM ERN ERS ALLP TCR SRR CLT TEN MDU".split()
SETS = {"MAIL": MAIL, "SF": SF, "FAST": FAST}
CLASS_MOVE = {"vb": 10, "sf": 20, "mail": 25, "local": 30}
# Our own stopping trains: today's day has them (kerala_long_haul.gd PATTERN); those within
# 25 minutes of a real one from the same station the same way are left out.
# [stock, route, departures out, departures back]
OWN = [
    ("icf", "QLN TVC", "0525 0645 0915 1105 1325 1505 1655 2105 2205 2315", "0515 0655 0955 1215 1405 1635 1935 2205 2245"),
    ("icf", "TVC NCJ", "0455 0615 0745 1115 1455 1645 1945 2125", "0505 0905 1205 1425 1945 2215"),
    ("memu3", "KTYM QLN", "0905 1235 1935", "0655 1735"),
    ("memu3", "ERS KTYM", "0505 1025 1545 2025 2215", "0600 0845 1135 1505 2145"),
    ("memu3", "KYJ KTYM ERS", "0735 1825", "1205 1655"),
    ("icf", "ALLP QLN", "0445 0805", "0620 1725"),
    ("memu3", "ERS ALLP", "0535 1055 2155", "0555 1235 2135"),
    ("memu3", "CLT SRR", "0645 0905 1205 1505 1755 2215", "0610 0735 1015 1325 1605 1815"),
    ("memu3", "SRR TCR ERS", "0635 0855 1345 1525 1905 2235", "0445 0925 1045 1315 1615 2110"),
    ("memu3", "TCR ERS", "0555 1045 1805", "0655 1105 1905 2205"),
    ("memu3", "SRR PGT CBE", "0535 1220 1745", "0750 1405 1930"),
    ("icf", "TCR GUV", "0440", "1030"),
    ("memu3", "TEN VPT MDU", "0610 1205 1710", "0555 1140 1650"),
    ("memu3", "MDU DG @TMP", "0755 1130 1545", "0735 1330 1705"),
    ("icf", "NCJ TEN", "0520 1320 1645", "0610 1330 1905"),
    ("memu3", "CLT SRR TCR", "0550 1120 1620 1935", "0750 1350 1640 2110"),
    ("memu3", "SRR PGT CBE", "0650 1020 1620 2030", "0600 0955 1450 2050"),
    ("memu3", "TCR ERS", "0730 1240 1520 2130", "0820 1230 1645 2035"),
    ("memu3", "ERS KTYM QLN", "0425 1220 1655", "1235 1610 1810"),
    ("memu3", "TEN VPT MDU", "0815 1025 1510 1910", "0745 0955 1520 1900"),
    ("memu3", "MDU DG @TMP", "0600 0940 1355 2005", "0555 1010 1510 1935"),
    ("icf", "NCJ TEN", "0650 0850 1500 2030", "0830 1130 1540 2130"),
    ("memu3", "@PYM MEJ VPT MDU", "0635 1240 1810", "0610 1020 1630"),
]
ENGINE = {"lhb": "WAP-7", "icf": "WAP-7", "lhb_wap4": "WAP-4", "lhb_wap5": "WAP-5", "lhb_wdp4": "WDP-4", "lhb_wdp4b": "WDP-4B", "lhb_wdp4d": "WDP-4D",
          "lhb_vista": "WDP-4D", "icf_wdm3a": "WDM-3A", "icf_wdm3d": "WDM-3D", "demu": "DEMU", "memu3": "MEMU",
          "ddeck": "WDP-4B", "tejas": "WAP-5", "garibrath": "WAP-4", "humsafar": "WAP-4", "antyodaya": "WDP-4D",
          "icf_wag9": "WAG-9", "wag9": "WAG-9", "wag12": "WAG-12B"}
LINKS = {"P": "https://www.railpictures.net/photo/", "W:": "https://en.wikipedia.org/wiki/"}
OWN_ENDS = {"@TMP": "Tiruchirappalli", "@PYM": "Tuticorin"}


def hm(text):
    return int(text[:-2]) * 60 + int(text[-2:])


def show(m):
    m = int(round(m)) % 1440
    return "%02d:%02d" % (m // 60, m % 60)


def times_of(text, shift=0):
    w = text.replace("?", "").split()
    out, last = [], None
    for code, t in zip(w[::2], w[1::2]):
        m = hm(t) + shift
        while last is not None and m < last - 1:
            m += 1440
        out.append((code, m))
        last = m
    return out


class Maker:
    def __init__(self):
        self.r = railway.Railway()
        self.rows = []
        self.guessed = {}       # key -> stations whose time was not read as such
        self.errors = []
        self.halts = {}         # number -> the halts read for it; the return is taken to be the same
        self.read = []
        for line in open(os.path.join(HERE, "halts.txt"), encoding="utf-8"):
            if ":" in line and not line.startswith("#"):
                k, v = line.split(":", 1)
                self.halts[k] = v.split()

    def engines(self):
        """engines.txt over the rows: the stock, and where it comes from."""
        by_key = {r["key"]: r for r in self.rows}
        for r in self.rows:
            r["engine"] = None
        done = set()
        for trains, stock, when, until, source, why in self.lines("engines.txt"):
            if trains.startswith("own:"):
                ends = trains[4:].split()
                rows = [r for r in self.rows if r["key"][0] == "Z" and r["route"] in (ends, ends[::-1])]
            else:
                rows = [by_key[k] for k in trains.split() if k in by_key]
            if not rows or (trains[:4] != "own:" and len(rows) != len(trains.split())):
                self.errors.append("engines.txt: %s: no such train" % trains)
            source = re.sub(r"^(P(?=\d)|W:)", lambda m: LINKS[m[0]], source)
            for r in rows:
                if r["key"] in done:
                    self.errors.append("engines.txt: %s is there twice" % r["key"])
                done.add(r["key"])
                r["stock"] = stock
                r["engine"] = {"class": ENGINE[stock], "when": when, "until": until or None, "source": source or None, "why": why}

    def runs(self):
        """runs.txt and worth.txt over the rows: when the real train runs, and its place in the order of worth."""
        when = {n: (d, s) for n, d, s, _ in self.lines("runs.txt")}
        worth = {k: int(n) for n, k in (f[:2] for f in self.lines("worth.txt"))}
        for r in self.rows:
            days, season = when.get(r["real"], ("", ""))
            r["runs"] = {"days": days or None, "season": [("-".join(reversed(d.split("-")))) for d in season.split()] or None} if r["real"] else None
            r["worth"] = worth.get(r["key"])

    def mark(self, key, text):
        w = text.split()
        got = [c for c, t in zip(w[::2], w[1::2]) if t.endswith("?")]
        if got:
            self.guessed[key] = got

    def open_station(self, c):
        s = self.r.station[c]
        return s["open"] and not s.get("cabin")

    def calls(self, spec, seq, marks):
        words = spec.split()
        if words[0] in SETS:
            wanted = set(SETS[words[0]])
            for w in words[1:]:
                (wanted.add if w[0] == "+" else wanted.discard)(w[1:])
        else:
            wanted = set(words)
        return [c for i, c in enumerate(seq) if marks.get(i) != "pass" and self.open_station(c)
                and (c in wanted or marks.get(i) in ("call", "reverse"))]

    def add(self, key, pair, name, real, cls, stock, first, last, route, calls, times, move, must, days, evidence, why):
        halts = self.halts.get(key) or self.halts.get(pair) if evidence != "invented" else None
        if halts and key not in self.halts and not all(w[0] == "@" or w.strip("~!") in halts for w in (route[0], route[-1])):
            halts = None        # its pair runs elsewhere
        if halts:
            route = [w if w[0] in "@~" or i in (0, len(route) - 1) or w.endswith("!") or w in halts else "~" + w for i, w in enumerate(route)]
        seq, marks, error = self.r.expand(route)
        if error:
            self.errors.append("%s: %s" % (key, error))
            return
        if halts:
            calls = [c for c in seq if c in halts and self.open_station(c)]
            if key in self.halts:
                self.read.append(key)
            if "CBE" in seq and "CBE" not in halts and "PTJ" in halts:   # by Podanur, not into Coimbatore: the time read is Podanur's
                times = [("PTJ" if c == "CBE" else c, t) for c, t in times]
        if calls == "all":
            called = [c for c in seq if self.open_station(c)]
        elif calls == "stations":
            called = calls = [c for i, c in enumerate(seq) if self.open_station(c) and (i in marks or not self.r.station[c]["halt"])]
        elif isinstance(calls, list):
            called = calls
        else:
            called = calls = self.calls(calls, seq, marks)
        t = dict(times)
        bad = [c for c in t if c not in seq]
        if bad:
            self.errors.append("%s: a time at %s, which is not on its way" % (key, bad))
            return
        if route[0].startswith("@"):
            c, m = times[0]
            t[route[0]] = m - self.r.dwell(cls, c) * (c in called) - self.r.minutes(cls, seq[:seq.index(c) + 1], called, first_portal=True)
        elif seq[0] not in t:
            self.errors.append("%s: no departure" % key)
            return
        if route[-1].startswith("@"):
            c, m = times[-1]
            i = len(seq) - 1 - seq[::-1].index(c)
            # a single published time is a departure if the train starts there
            stand = 0 if (len(times) == 1 and i == 0) else self.r.dwell(cls, c) * (c in called)
            t[route[-1]] = m + stand + self.r.minutes(cls, seq[i:], called, last_portal=True)
        elif seq[-1] not in t:   # our own trains: the arrival is worked out
            c, m = times[-1]
            t[seq[-1]] = m + self.r.minutes(cls, seq[seq.index(c):], called)
        order = ([route[0]] if route[0].startswith("@") else []) + seq + ([route[-1]] if route[-1].startswith("@") else [])
        if len(t) < 4 and len(called) > 1:    # the form asks for two points between
            self.fill({"class": cls, "route": route, "calls": calls, "times": {c: show(t[c]) for c in order if c in t}}, key, t, called)
        self.rows.append({"key": key, "pair": pair, "name": name, "real": real, "class": cls, "stock": stock,
                          "from": first or self.r.station[seq[0]]["name"], "to": last or self.r.station[seq[-1]]["name"],
                          "route": route, "calls": calls, "times": {c: show(t[c]) for c in order if c in t}, "move": move,
                          "must": must, "days": days, "evidence": evidence, "why": why})

    def fill(self, row, key, t, called):
        """Times at two or more stations between, by the running-time model: the larger ones first."""
        at = {c: m for c, m in self.r.schedule(row)[0]}
        inner = [c for c in called if c not in t]
        inner.sort(key=lambda c: (c not in railway.BIG, c not in railway.MIDDLE, self.r.station[c]["halt"], abs(called.index(c) - len(called) / 2)))
        for c in inner[:4 - len(t)]:
            t[c] = at[c]
            self.guessed.setdefault(key, []).append(c)

    @staticmethod
    def options(text):
        o, why = {}, ""
        if "why=" in text:
            text, why = text.split("why=", 1)
        key = None
        for w in text.split():      # a value may hold spaces: words without "=" go on with it, flags apart
            if "=" in w:
                key, v = w.split("=", 1)
                o[key] = v
            elif key and key.startswith("back") and w not in ("must", "want", "spare", "invented"):
                o[key] += " " + w
            else:
                o[w], key = True, None
        return o, why.strip()

    @staticmethod
    def lines(name):
        for line in open(os.path.join(HERE, name), encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#"):
                yield line.split("|")

    def expresses(self):
        for f in self.lines("trains.txt"):
            out, back, name, cls, stock, days, first, last, route, calls, tout, tback = f[:12]
            o, why = self.options("|".join(f[12:]))
            way, days = route.split(), int(days)
            if o.get("cut"):
                why = "It runs on to %s by a line that is not on the map; its rake ends at Madurai here" % o["cut"]
            invented = bool(o.get("invented"))
            for ret in (False, True):
                shift = int(o.get("shiftback" if ret else "shiftout", 0))
                kind = "invented" if invented else o.get("ev") or ("pattern" if shift else "published")
                one = o.get("evback" if ret else "evout")       # one way of a real train that was not found
                kind = one or kind
                must = "must" if o.get("must") else "spare" if o.get("spare") else "want" if (o.get("want") or invented or days < 5) else "must"
                note = why or ("" if shift else "In the manner of the real Vande Bharats: no such train runs" if invented else "The real train, at its published times")
                if shift:
                    note = (note + ". " if note else "") + "%d minutes %s than published, clear of another that shares its path on other days" % (abs(shift), "later" if shift > 0 else "earlier")
                key, pair = (back, out) if ret else (out, back)
                r, c, st, nm, cl = way, cls, stock, name, calls
                a, b = (last, first) if ret else (first, last)
                if ret:
                    r = o["backroute"].split(",") if o.get("backroute") else way[::-1]
                    c, st, nm, cl = o.get("backclass", cls), o.get("backstock", stock), o.get("backname", name), o.get("backcalls", calls)
                    if o.get("backroute"):
                        a = "" if not r[0].startswith("@") else a
                    a = o.get("backto", a)
                move = int(o.get("move", CLASS_MOVE[c] if days >= 5 or c == "vb" else 45))
                if ret:
                    pair = o.get("backpair", pair)
                self.mark(key, tback if ret else tout)
                self.add(key, pair, nm, None if invented or one or o.get("nonumber") else key.rstrip("T"), c, st, a, b, r, cl, times_of(tback if ret else tout, shift), move, must, 0 if one else days, kind, note)

    def stoppers(self):
        for f in self.lines("locals.txt"):
            key, pair, name, stock, days, first, last, route, times = f[:9]
            o, why = self.options("|".join(f[9:]))
            days, shift = int(days), int(o.get("shift", 0))
            kind = o.get("ev") or ("pattern" if shift else "published")
            must = next((m for m in ("must", "want", "spare") if o.get(m)), "want")
            why = why or "The real train, at its published times"
            if shift:
                why += "; %d minutes later than published" % shift
            # an engine alone stands for nobody: its calls are its two ends
            calls = [route.split()[0], route.split()[-1]] if o.get("light") else o.get("stops", "all")
            self.mark(key, times)
            self.add(key, pair, name, key if days and not o.get("nonumber") else None, "local", stock, first, last, route.split(), calls,
                     times_of(times, shift), int(o.get("move", 30 if days else 60)), must, days, kind, why)
            if o.get("light") and self.rows[-1]["key"] == key:
                self.rows[-1]["light"] = True

    def own(self):
        starts = {}
        south = open(os.path.join(HERE, "locals.txt"), encoding="utf-8").read().split("# ==== The Tamil Nadu side")[1]
        later = {line.split("|")[0] for line in south.splitlines()}      # added after our own were numbered: they must not renumber them
        for r in self.rows:
            if r["class"] == "local" and r["key"] not in later:
                seq = self.r.expand(r["route"])[0]
                for a, b in zip(seq, seq[1:]):
                    if a in r["times"]:
                        starts.setdefault((a, b), []).append(hm(r["times"][a].replace(":", "")))
        n = 0
        for stock, route, outs, backs in OWN:
            both = []
            for r, deps in ((route.split(), outs), (route.split()[::-1], backs)):
                seq = self.r.expand(r)[0]
                kept = []
                for d in deps.split():
                    near = [] if r[0].startswith("@") else starts.get((seq[0], seq[1]), [])
                    if all(min(abs(hm(d) - x), 1440 - abs(hm(d) - x)) >= 25 for x in near):
                        kept.append(d)
                both.append((r, seq, kept))
            few = min(len(both[0][2]), len(both[1][2]))
            for i in (0, 1):        # as many back as out: the longer list thinned evenly, its first and last kept
                many = both[i][2]
                both[i] = both[i][:2] + ([many[round(k * (len(many) - 1) / max(1, few - 1))] for k in range(few)],)
            for k in range(few):
                n += 1
                keys = ["Z%02dA" % n, "Z%02dB" % n]
                for d in (0, 1):
                    r, seq, kept = both[d]
                    t = hm(kept[k])
                    times = [(seq[0], t)]
                    tamil = set(seq) & {"TEN", "MDU"}
                    starts.setdefault((seq[0], seq[1]), []).append(t)
                    self.add(keys[d], keys[1 - d], "MEMU" if stock == "memu3" else "Passenger", None, "local", stock,
                             OWN_ENDS.get(r[0], ""), OWN_ENDS.get(r[-1], ""), r, "all", times, 60, "spare" if k % 2 and k < few - 1 else "want", 0, "invented",
                             "A stopping train between the few real ones of this line" if tamil else "One of the stopping trains of today's day, between the real ones")


def main():
    m = Maker()
    m.expresses()
    m.stoppers()
    m.own()
    m.engines()
    m.runs()
    if m.errors:
        print("\n".join(m.errors))
        raise SystemExit("%d faults: nothing written" % len(m.errors))
    kinds = {}
    for r in m.rows:
        kinds[r["evidence"]] = kinds.get(r["evidence"], 0) + 1
    sources = {
        "read": READ,
        "pages": ["https://etrain.info/trains/<from>-to-<to>: the lists of trains between two stations, for the pairs named in docs/whole-map/services.md",
                  "https://etrain.info/train/<name>-<number>/schedule: whole timetables of the trains named there",
                  "https://erail.in/trains-between-stations/madurai-jn-MDU/tirunelveli-TEN: a second source for Madurai - Tirunelveli"],
        "times": "Published times are departures; at the last station before a portal and at the journey's end they are arrivals. Times at portals are always worked out, never published; so are those listed under worked_out (mostly a departure put a usual stand of 1 to 5 minutes after the arrival that was read).",
        "calls": "Read train by train for those in calls_read (tools/timetables/whole_map/halts.txt); the return is taken to call at the same places; the others call as their class does on the line. \"all\" is every station with a platform in use; Tirunettur (TNU) has none.",
        "calls_read": m.read,
        "engine": "The engine or unit, for the trains looked into (engines.txt, read 2026-12-27): \"now\" as its source gives it, \"past\" with the last year it was seen, \"invented\" without a source for that train. null: not looked into, or a WAP-7 as today.",
        "runs": "When the real train runs (runs.txt): days at the map, and the first and last day of a special's season. null: not a real train, or not read.",
        "worth": "The order of worth of the trains added on 2026-12-27 (worth.txt, made by worth.py): 1 is worth most. null: it was there before.",
        "evidence": {"published": "a real train at its published times", "pattern": "a real train moved from its published times, joined up or cut short", "invented": "no such train", "counts": kinds},
        "worked_out": m.guessed,
        "keep_ids": {"K1": "K1", "V001": "20634", "M012": "22504", "M014": "12257"},
    }
    with open(os.path.join(HERE, "catalogue.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write('{"sources": ' + json.dumps(sources, ensure_ascii=False, indent=1) + ',\n"services": [\n')
        f.write(",\n".join(json.dumps(r, ensure_ascii=False) for r in m.rows))
        f.write("\n]}\n")
    print(len(m.rows), "rows", kinds)


if __name__ == "__main__":
    main()
