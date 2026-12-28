"""Which booked overtakes and single-line meetings a finished run did not carry out, and why, by kind of cause;
and which trains started late at a station, and who stood on their road.

  py -I tools/whole_map/undone.py <pack.json> <run folder> [--passing=<file>] [--short]
An event counts as done where both trains stood or passed as booked at that station; done elsewhere if the order
changed (or the two met) at another station. The rest is sorted by what the two trains really did there. The
causes come from the times of the two trains and the dispatcher's own words for the waits, nothing else."""
import collections
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from day_model import Day, hhmm  # noqa: E402
from day_quality import Quality  # noqa: E402

LATE = 3      # minutes off its booked time at the place from which a train counts as late (or early)


class Undone:
    def __init__(self, day, audit, quality=None):
        self.day, self.r = day, day.railway
        self.q = quality or Quality(day)
        self.at = {}                       # train -> {station: (on, off)} in minutes
        for i, rows in audit["passages"].items():
            here = self.at.setdefault(i, {})
            for x in rows:
                code = self.r.at.get(x[0])
                off = x[2] if len(x) > 2 else audit["audit"].get("clock", x[1])
                was = here.get(code)
                here[code] = (min(x[1] / 60, was[0]) if was else x[1] / 60, max(off / 60, was[1]) if was else off / 60)
        self.why = collections.defaultdict(dict)   # train -> {station: the word for most of its wait}
        for w in audit.get("station_waits", []):
            if w["reasons"]:
                self.why[w["id"]][w["station"]] = max(w["reasons"].items(), key=lambda z: z[1])[0]
        self.rows = {"overtake": self.look(self.q.passers, self.overtake), "meeting": self.look(self.q.meets, self.meeting)}

    def starts(self, audit, least=4):
        """Trains that start at a station over `least` minutes late (those a trial held are left out):
        [(minutes, id, station, booked, road, cause, those on its booked road)]."""
        held = {h["train"] for h in (audit["audit"].get("plan") or {}).get("holds", [])}
        on = collections.defaultdict(list)
        for i, rows in audit["passages"].items():
            for x in rows:
                on[x[0]].append((x[1] / 60, x[2] / 60 if len(x) > 2 else 1e9, i))
        out = []
        self.starting = 0
        for s in self.day.services:
            v, gone = s.visits[0], audit["services"][s.id]["actual_departures"][0]
            if s.portal(0) or not v.road or s.id in held or gone < 0:
                continue
            self.starting += 1
            late = gone / 60 - s.dep(0)
            if late <= least:
                continue
            others, strange = [], False
            for a, b, o in sorted(on[v.road]):
                if o != s.id and a < s.dep(0) + late and b > s.dep(0) - 5:
                    road = next((w.road for w in self.day.by_id[o].visits if w.code == v.code), None)
                    strange |= road != v.road
                    others.append(f"{o} {hhmm(a)}-{hhmm(b)}" + ("" if road == v.road else f", booked on {road}"))
            cause = "its road was given to a train booked on another" if strange else "its road was taken by a train booked there" if others else "no train stood on its road"
            out.append((late, s.id, v.code, s.dep(0), v.road, cause, "; ".join(others)))
        return sorted(out, reverse=True)

    def look(self, booked, judge):
        out = []
        for (held, i), rows in sorted(booked.items()):
            for t, other in sorted(set(rows)):
                s, code = self.day.by_id[held], self.day.by_id[held].code(i)
                out.append((t, code, other, held) + judge(self.day.by_id[other], s, code, s.arr(i), s.dep(i)))
        return sorted(out)

    def off_time(self, s, code):
        """Minutes late on the road of a station (the front of the train), None if it never was there."""
        v = next((v for v in s.visits if v.code == code), None)
        got = self.at.get(s.id, {}).get(code)
        return None if v is None or got is None else got[0] - v.arr

    def order(self, a, b, code):
        """-1: a was off this station's road before b; 1: after; None: one was not there."""
        x, y = self.at.get(a.id, {}).get(code), self.at.get(b.id, {}).get(code)
        return None if not x or not y else (-1 if x[1] < y[1] else 1)

    def common(self, a, b):
        have = {v.code for v in b.visits}
        return [v.code for v in a.visits if v.code in have]

    def overtake(self, fast, slow, code, arr, dep):
        x, y = self.at.get(fast.id, {}).get(code), self.at.get(slow.id, {}).get(code)
        if not x or not y:
            return "not there", "one of the two has no time at this station", ""
        times = f"booked: {slow.id} {hhmm(arr)}-{hhmm(dep)}; run: {slow.id} {hhmm(y[0])}-{hhmm(y[1])}, {fast.id} {hhmm(x[0])}-{hhmm(x[1])}"
        if x[0] > y[0] and x[1] < y[1]:
            return "as booked", "", times
        # The order at every station both go over, before and after this one.
        line = self.common(fast, slow)
        seen = [(c, self.order(fast, slow, c)) for c in line]
        seen = [(c, o) for c, o in seen if o]
        k = next((k for k, (c, _) in enumerate(seen) if c == code), 0)
        late_f, late_s = self.off_time(fast, code) or 0, self.off_time(slow, code) or 0
        note = f"{times}; {fast.id} {late_f:+.0f} min, {slow.id} {late_s:+.0f} min there"
        behind = [c for c, o in seen if o == 1]
        ahead = [c for c, o in seen if o == -1]
        if behind and ahead:
            first = next(c for c, o in seen if o == -1)
            if first != code:
                return "elsewhere", self.cause(late_f, late_s), note + f"; done at {self.r.name(first)}"
        if x[1] < y[1] and x[0] <= y[0]:       # in first and off first: nothing left to overtake
            return "not done", "passer was already in front: " + self.cause(late_f, late_s), note
        after = [c for c, o in seen[k + 1:] if o == 1]
        said = self.why[slow.id].get(code, "")
        if x[0] < y[1]:
            return "not done", "both there together, the slower let out first", note + (f"; {said}" if said else "")
        tail = f"; still in front at the {len(after)} stations they share after it" if after else "; they share no station after it"
        return "not done", "slower gone before the passer came: " + self.cause(late_f, late_s), note + tail

    def cause(self, late_f, late_s):
        f = "passer late" if late_f > LATE else "passer early" if late_f < -LATE else ""
        s = "slower late" if late_s > LATE else "slower early" if late_s < -LATE else ""
        return " and ".join(x for x in (f, s) if x) or "both within 3 min of the plan"

    def meeting(self, come, wait, code, arr, dep):
        x, y = self.at.get(come.id, {}).get(code), self.at.get(wait.id, {}).get(code)
        if not x or not y:
            return "not there", "one of the two has no time at this station", ""
        note = f"booked: {wait.id} {hhmm(arr)}-{hhmm(dep)}; run: {wait.id} {hhmm(y[0])}-{hhmm(y[1])}, {come.id} {hhmm(x[0])}-{hhmm(x[1])}; {come.id} {self.off_time(come, code) or 0:+.0f} min, {wait.id} {self.off_time(wait, code) or 0:+.0f} min there"
        if x[0] < y[1] and y[0] < x[1]:
            return "as booked", "", note
        late = self.cause(self.off_time(come, code) or 0, self.off_time(wait, code) or 0).replace("passer", "the one coming").replace("slower", "the one waiting")
        for c in self.common(come, wait):
            a, b = self.at[come.id].get(c), self.at[wait.id].get(c)
            if c != code and a and b and a[0] < b[1] and b[0] < a[1]:
                return "elsewhere", late, note + f"; met at {self.r.name(c)}"
        return "not done", ("the one coming was through before the other came in: " if x[1] <= y[0] else "the one waiting was gone before the other came in: ") + late, note


def show(u, short=False):
    for what, rows in u.rows.items():
        n = collections.Counter(r[4] for r in rows)
        print(f"\n{what}s booked {len(rows)}: " + ", ".join(f"{k} {v}" for k, v in n.most_common()))
        for how in ("not done", "elsewhere", "not there"):
            part = [r for r in rows if r[4] == how]
            for cause, k in collections.Counter(r[5] for r in part).most_common():
                print(f"  {how}, {cause}: {k}")
                for t, code, a, b, _, c, note in part:
                    if c == cause and not short:
                        print(f"      {hhmm(t)} {u.r.name(code)}: {a} and {b}. {note}")


def show_starts(u, audit, short=False):
    rows = u.starts(audit)
    print(f"\nstarts at a station {u.starting}, over 4 min late {len(rows)}, {sum(r[0] for r in rows):.0f} min in all")
    for cause, k in collections.Counter(r[5] for r in rows).most_common():
        print(f"  {cause}: {k}, {sum(r[0] for r in rows if r[5] == cause):.0f} min")
        for late, i, code, at, road, c, who in rows:
            if c == cause and not short:
                print(f"      {late:.0f} min {i} {u.r.name(code)} {hhmm(at)} on {road}" + (f": {who}" if who else ""))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    passing = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--passing=")), None)
    if len(args) != 2:
        print(__doc__)
        return 2
    audit = json.load(open(os.path.join(args[1], "audit.json"), encoding="utf-8"))
    if not audit.get("passages"):
        print("This run did not note when each train was on each road (an audit made without day_run.gd).")
        return 1
    u = Undone(Day(args[0], passing=passing), audit)
    show(u, "--short" in sys.argv)
    show_starts(u, audit, "--short" in sys.argv)
    return 0


if __name__ == "__main__":
    sys.exit(main())
