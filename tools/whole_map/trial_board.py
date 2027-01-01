"""Finished trials side by side: the new day, the present day and the 550 candidate in one table for the owner.

  py -I tools/whole_map/trial_board.py <name>:<pack.json>=<run>[,<run>...] [<name>:<pack.json>=...] [--each] [--mixed] [--owner] [--out=<file.md>]
      a run is a folder with audit.json (or the file): of disturbed_days.py, day_pieces.py, day_trials.sh or the
      installed day. The run as booked must be named calm (or normal, or be the first of the list); the others are
      disturbed days. One column a plan; runs of one column must be of one map, dispatcher and pack (made_of.json). --each adds one table a run: the acceptance of each day.
      --owner prints only what an owner asks for, with the makes under the table and the gaps told in a run's note.json.
  py -I tools/whole_map/trial_board.py waits <pack.json> <run> [--over=15]     every long wait, where and why
Limits (the owner's): Vande Bharat 10 min late, superfast 20, mail 30, stopping 45; a wait 30 min at a major
station, 20 at a small one; every train finishes; no stand-still. A wait at a signal counts by the station the
train waits for, and is shown on its own too: it looks worse to the player than a stand at a platform. Read-only."""
import collections
import json
import os
import re
import statistics
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import made_of  # noqa: E402
from day_model import CLASSES, CLASS_NAME, Day, hhmm  # noqa: E402
from day_quality import Quality  # noqa: E402

LIMIT = {"V": 10, "S": 20, "M": 30, "L": 45}
WAIT_MAJOR, WAIT_SMALL, WAIT_SMALL_WISH = 30, 20, 15


class Run:
    def __init__(self, day, path):
        self.day, self.path = day, path
        folder = path if os.path.isdir(path) else os.path.dirname(path)
        self.name = os.path.basename(os.path.normpath(folder)) if os.path.isdir(path) else os.path.basename(path).rsplit(".", 1)[0]
        d = json.load(open(os.path.join(path, "audit.json") if os.path.isdir(path) else path, encoding="utf-8"))
        a = self.audit = d["audit"]
        self.services = d["services"]
        self.made = made_of.read(path)
        self.passages = d.get("passages", {})
        self.late, self.missing = {}, []
        for s in day.services:
            m = self.services.get(s.id)
            got = m["actual_arrivals"][-1] if m and m.get("actual_arrivals") else -1
            if got is None or got < 0:
                self.missing.append(s.id)
            else:
                self.late[s.id] = got / 60 - s.end
        self.held = {h["train"]: h["minutes"] for h in (a.get("plan") or {}).get("holds", [])}
        if a.get("delay"):
            self.held[a["delay_service"]] = a["delay"] / 60
        r = day.railway
        # Rows: minutes, train, where, why, call, out at a signal?
        self.major, self.small, self.signals = [], [], []
        for w in d["station_waits"] + d["signal_waits"]:
            code, out, where = self.place(w)
            row = (w["seconds"] / 60, w["id"], where, max(w["reasons"], key=w["reasons"].get) if w["reasons"] else "", w.get("call", 0), out)
            (self.major if code and r.major(code) else self.small).append(row)
            if out:
                self.signals.append(row)
        for rows in (self.major, self.small, self.signals):
            rows.sort(key=lambda x: -x[0])
        # Trains that ended, but whose rakes stand on a road since no yard took them: [(id, road, arrival in minutes)]. The game does not call
        # such a day finished (ok=false), so it can be neither recorded nor installed; a train without an end is `missing`, not here.
        self.standing = [] if a.get("ok", True) else [(i, road, self.services[i]["actual_arrivals"][-1] / 60) for i, road in re.findall(r"(\S+) at ([A-Z]\w+)", a.get("report", ""))
            if i in self.services and i not in self.missing and not self.services[i].get("stabled", True)]
        self.stood_still = "" if a.get("ok", True) or not self.missing else a.get("report", "stopped")

    def place(self, w):
        """(station a wait counts by, out at a signal?, words). On a station's road it is that station; out on the
        line or at a junction's cabin it is the station the train waits for: the next on its way, halts too."""
        r, block = self.day.railway, w["station"]
        # Until 27 Dec 2026 the recorder cut "PLL_PGT_D6" to "PLL" where the next station begins with P. Such a wait is
        # known by its signal, and by the train never having stood at that station for so long.
        signal = w.get("signal_id") or ""
        if signal.startswith(block + "_P") and not any(r.at.get(x[0]) == block and len(x) > 2 and x[2] - x[1] >= w["seconds"] - 4 for x in self.passages.get(w["id"], ())):
            block = signal.split("-")[0]
        if "_PORTAL_" in block and block.split("_")[0] in r.stations:
            return block.split("_")[0], True, f"the border before {r.name(block.split('_')[0])}"
        if block in r.stations and not r.stations[block]["cabin"]:
            return block, False, r.name(block)
        if "_DEPOT_" in block and block.split("_")[0] in r.stations:
            return block.split("_")[0], False, f"the depot at {r.name(block.split('_')[0])}"     # a rake not let out
        s = self.day.by_id[w["id"]]
        parts = [c for c in block.split("_")[:2] if c in r.stations]
        call = min(w.get("call", 0), len(s.stops) - 1)
        after = None
        for k, v in enumerate(s.visits):
            if v.stop is not None and v.stop >= call and after is None:
                after = k                      # the call it is on its way to
        after = len(s.visits) - 1 if after is None else after
        here = None
        for k in range(after, -1, -1):
            if len(parts) == 2 and k and {s.visits[k - 1].code, s.visits[k].code} == set(parts):
                here = k
                break
            if len(parts) == 1 and s.visits[k].code == parts[0]:
                here = k + 1
                break
        if here is None:
            here = after
        ahead = next((v.code for v in s.visits[here:] if not r.stations[v.code]["cabin"]), s.visits[after].code)
        return ahead, True, f"a signal before {r.name(ahead)}"

    def of(self, cls):
        return [(max(0.0, self.late[s.id]), s.id) for s in self.day.services if s.cls == cls and s.id in self.late]

    def within(self, cls):
        all_of = [s for s in self.day.services if s.cls == cls]
        return 100 * sum(x <= LIMIT[cls] for x, _ in self.of(cls)) / max(1, len(all_of))

    def spread(self, calm):
        """What a disturbed day does to the trains nothing was done to, against the same plan's calm day."""
        mine = [(max(0, self.late[i]) - max(0, calm.late[i]), i) for i in self.late if i in calm.late and i not in self.held]
        put_in = sum(self.held.values())
        return dict(put_in=put_in, later=sum(x > 5 for x, _ in mine), sooner=sum(x < -5 for x, _ in mine), net=sum(x for x, _ in mine), worst=max(mine, default=(0, "-")),
                    kept=sum(max(0, self.late.get(i, 0)) for i in self.held))

    def overtakes(self):
        """Overtakes made: both trains over the station the same way, one on first and off last. None if the run did not note it."""
        if not self.passages:
            return None
        by = collections.defaultdict(list)
        r = self.day.railway
        for sid, rows in self.passages.items():
            codes = [r.at.get(x[0]) for x in rows]
            for k in range(1, len(rows) - 1):
                if len(rows[k]) > 2:
                    by[(codes[k], codes[k - 1], codes[k + 1])].append((rows[k][1], rows[k][2], sid))
        made = set()
        for (code, _, _), rows in by.items():
            rows.sort()
            for i, (a, b, x) in enumerate(rows):
                for c, d, y in rows[i + 1:]:
                    if c >= b:
                        break
                    if d < b and x != y:
                        made.add((code, y, x))
        return made

    def faults(self):
        out = []
        if self.missing:
            out.append(f"{len(self.missing)} trains did not finish")
        if self.standing:
            out.append(f"ok=false: {len(self.standing)} rakes still stand on a road")
        if self.audit.get("events"):
            out.append(f"{len(self.audit['events'])} safety events")
        if self.stood_still:
            out.append("the day stood still: " + self.stood_still[:80])
        if self.major and self.major[0][0] > WAIT_MAJOR:
            out.append(f"{self.major[0][1]} waits {self.major[0][0]:.0f} min at {self.major[0][2]}")
        if self.small and self.small[0][0] > WAIT_SMALL:
            out.append(f"{self.small[0][1]} waits {self.small[0][0]:.0f} min at {self.small[0][2]}")
        return out


def share(x):
    """A percentage that only says 100 when it is."""
    return f"{min(99, round(x)) if x < 100 else 100} %"


def table(rows, heads, out):
    out.append("| " + " | ".join(heads) + " |")
    out.append("|" + "---|" * len(heads))
    for row in rows:
        out.append("| " + " | ".join(str(x) for x in row) + " |")
    out.append("")


def one(run, calm):
    rows = [("Finished, safety events", f"{len(run.late)} of {len(run.day.services)}, {len(run.audit.get('events', []))}"),
            ("Run without a break", "yes" if not run.audit.get("resumed") else "no, went on from " + ", ".join(x[:5] for x in run.audit["resumed"]))]
    for c in CLASSES:
        got = run.of(c)
        worst = max(got, default=(0, "-"))
        rows.append((f"{CLASS_NAME[c]} within {LIMIT[c]} min; mean; worst", f"{share(run.within(c))}; {statistics.mean([x for x, _ in got] or [0]):.1f}; {worst[0]:.0f} ({worst[1]})"))
    rows.append(("All trains, mean late (min)", f"{statistics.mean([max(0, x) for x in run.late.values()] or [0]):.2f}"))
    for name, some, limit in (("major station or outside it", run.major, WAIT_MAJOR), ("small station or outside it", run.small, WAIT_SMALL)):
        rows.append((f"Longest wait, {name} (limit {limit})", "; ".join(f"{x[0]:.0f} {x[1]} {x[2]}" for x in some[:2]) or "-"))
    rows.append(("Of these the longest at a signal, not in a station", "; ".join(f"{x[0]:.0f} {x[1]} {x[2]}" for x in run.signals[:2]) or "-"))
    waits = run.major + run.small
    rows.append(("Waits at a signal over 10 / 20 min", f"{sum(x[0] > 10 for x in run.signals)} / {sum(x[0] > 20 for x in run.signals)}"))
    rows.append(("Waits over 20 / 30 min", f"{sum(x[0] > 20 for x in waits)} / {sum(x[0] > 30 for x in waits)}"))
    rows.append((f"Waits over {WAIT_SMALL_WISH} min at small places", str(sum(x[0] > WAIT_SMALL_WISH for x in run.small))))
    rows.append(("Waiting in all (h)", f"{sum(x[0] for x in waits) / 60:.1f}"))
    if run is not calm and calm is not None and run.held:
        s = run.spread(calm)
        rows.append(("Delay put in; left on those trains at the end (min)", f"{s['put_in']:.0f}; {s['kept']:.0f}"))
        rows.append(("Other trains over 5 min later / sooner than on the calm day", f"{s['later']} / {s['sooner']}"))
        rows.append(("Lateness the others gained in all (min); the worst of them", f"{s['net']:+.0f}; {s['worst'][1]} {s['worst'][0]:+.0f}"))
    else:
        rows += [("Delay put in; left on those trains at the end (min)", "-"), ("Other trains over 5 min later / sooner than on the calm day", "-"), ("Lateness the others gained in all (min); the worst of them", "-")]
    faults = run.faults()
    rows.append(("Verdict", "; ".join(faults) if faults else "good"))
    return rows


OWNERS_ROWS = ("Trains (", "Train-km a day", "Stations with a call", "Booked waits, hours", "Overtakes booked", "Most trains running at once", "Disturbed days tried",
               "Every train finished", "Stand-stills, safety events", *[f"{CLASS_NAME[c]} within" for c in CLASSES], "All trains, mean late", "Longest wait at a major", "Longest wait at a small")


def owners(rows, plans):
    """The rows an owner asks for, and under them what each column was made of. A run may have a note.json beside it for what its
    record cannot say: `cells` {start of a row's name: text} replace that column's cell (marked *), `made` and `under` are printed below."""
    notes = []
    for p in plans:
        path = os.path.join(p[3].path if os.path.isdir(p[3].path) else os.path.dirname(p[3].path), "note.json")
        notes.append(json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {})
    kept = []
    for row in rows:
        if not row[0].startswith(OWNERS_ROWS):
            continue
        cells = [next((text + " *" for start, text in note.get("cells", {}).items() if row[0].startswith(start)), cell) for cell, note in zip(row[1:], notes)]
        kept.append([row[0], *cells])
    out = []
    table(kept, ["", *[p[0] for p in plans]], out)
    for p, note in zip(plans, notes):
        makes = note.get("made") or ", ".join(f"{part} {made_of.words(p[3].made, part)}" for part in ("map", "dispatcher", "pack"))
        out += [f"- **{p[0]}**: {makes}." + (f" * {note['under']}" if note.get("under") else "")]
    if any(len({made_of.key(p[3].made, part) for p in plans}) > 1 for part in ("map", "dispatcher")):
        out += ["", "The columns do not share one map and dispatcher: the difference between them is not the timetable's alone."]
    return out + [""]


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict((a[2:].split("=", 1) + [""])[:2] for a in sys.argv[1:] if a.startswith("--"))
    if len(args) == 3 and args[0] == "waits":
        run = Run(Day(args[1]), args[2])
        for w in sorted(run.major + run.small, key=lambda x: -x[0]):
            if w[0] > float(opts.get("over") or 15):
                print(f"{w[0]:5.1f} {w[1]:5} {'signal ' if w[5] else 'station'} limit {WAIT_MAJOR if w in run.major else WAIT_SMALL}{'  OVER' if w[0] > (WAIT_MAJOR if w in run.major else WAIT_SMALL) else ''}  {w[2]}: {w[3][:160]}")
        return 0
    if not args or not all("=" in a and ":" in a for a in args):
        print(__doc__)
        return 2
    plans, out = [], []
    for a in args:
        head, runs = a.split("=", 1)
        name, pack = head.split(":", 1)
        day = Day(pack)
        got = [Run(day, p) for p in runs.split(",")]
        for part in ("map", "dispatcher", "pack"):
            makes = {made_of.key(x.made, part) for x in got}
            if len(makes) > 1:
                print(f"{name}: these runs are not of one {part}: " + ", ".join(f"{x.name} {made_of.words(x.made, part)}" for x in got) + ". Not compared" + (" ... done all the same, as --mixed asks." if "mixed" in opts else "; --mixed does it all the same."))
                if "mixed" not in opts:
                    return 1
        calm = next((x for x in got if x.name in ("calm", "normal", "audit")), got[0])
        plans.append((name, day, got, calm, Quality(day)))
    rows = []

    def line(title, value):
        cells = []
        for p in plans:
            try:
                cells.append(value(*p))
            except (ValueError, ZeroDivisionError, IndexError):     # nothing of the kind in these runs
                cells.append("-")
        rows.append([title] + cells)

    def rough(got, calm):
        return [x for x in got if x is not calm]

    facts = [dict(p[4].facts()) for p in plans]
    for k in ("Trains (Vande Bharat / superfast / mail / stopping)", "Train-km a day", "Stations with a call, of the open ones", "Stopping trains over 200 km", "Booked waits, hours (share at major stations)", "Longest booked stand, small / major station", "Overtakes booked (of which where the ways part)"):
        rows.append([k] + [f[k] for f in facts])
    rows[:0] = [[f"Made of: {part}", *[made_of.words(p[3].made, part) for p in plans]] for part in ("map", "dispatcher", "pack")]
    line("Booked stands over 15 min at small stations", lambda n, d, g, c, q: len(q.found["small_halts"]))
    line("Overtakes made on the calm day (at stations, same way on)", lambda n, d, g, c, q: "not noted" if c.overtakes() is None else len(c.overtakes()))
    line("Most trains running at once", lambda n, d, g, c, q: c.audit["peak_active"])
    line("Disturbed days tried", lambda n, d, g, c, q: f"{len(rough(g, c))}: " + ", ".join(x.name for x in rough(g, c)) if rough(g, c) else "none")
    line("Every train finished, on every day", lambda n, d, g, c, q: "yes" if not any(x.missing for x in g) else "no: " + ", ".join(f"{x.name} {len(x.missing)}" for x in g if x.missing))
    line("Rakes left on a road at the end, for which the game says ok=false (road, since)", lambda n, d, g, c, q: "; ".join(f"{x.name}, ok=false: " + ", ".join(f"{i} on {road} since {int(t) // 60 % 24:02d}:{int(t) % 60:02d}" for i, road, t in x.standing)
        for x in g if x.standing) or "none")
    line("Stand-stills, safety events", lambda n, d, g, c, q: f"{sum(bool(x.stood_still) for x in g)}, {sum(len(x.audit.get('events', [])) for x in g)}")
    for cls in CLASSES:
        line(f"{CLASS_NAME[cls]} within {LIMIT[cls]} min: calm / disturbed days, mean (worst day)", lambda n, d, g, c, q, k=cls: f"{share(c.within(k))}" + (f" / {share(statistics.mean(x.within(k) for x in rough(g, c)))} ({share(min(x.within(k) for x in rough(g, c)))})" if rough(g, c) else ""))
    line("All trains, mean late in min: calm / disturbed", lambda n, d, g, c, q: f"{statistics.mean(max(0, x) for x in c.late.values()):.1f}" + (f" / {statistics.mean(statistics.mean(max(0, y) for y in x.late.values()) for x in rough(g, c)):.1f}" if rough(g, c) else ""))
    line(f"Longest wait at a major station or outside it (limit {WAIT_MAJOR}): calm / worst day", lambda n, d, g, c, q: f"{c.major[0][0]:.0f}" + (f" / {max(x.major[0][0] for x in rough(g, c)):.0f}" if rough(g, c) else ""))
    line(f"Longest wait at a small station or outside it (limit {WAIT_SMALL}): calm / worst day", lambda n, d, g, c, q: f"{c.small[0][0]:.0f}" + (f" / {max(x.small[0][0] for x in rough(g, c)):.0f}" if rough(g, c) else ""))
    line("Of these the longest at a signal, not in a station: calm / worst day", lambda n, d, g, c, q: f"{c.signals[0][0]:.0f}" + (f" / {max(x.signals[0][0] for x in rough(g, c)):.0f}" if rough(g, c) else ""))
    line("Waits at a signal over 10 min a day: calm; disturbed, mean", lambda n, d, g, c, q: f"{sum(w[0] > 10 for w in c.signals)}" + (f"; {statistics.mean(sum(w[0] > 10 for w in x.signals) for x in rough(g, c)):.1f}" if rough(g, c) else ""))
    line("Waits over 20 / 30 min a day: calm; disturbed, mean", lambda n, d, g, c, q: " / ".join(str(sum(w[0] > m for w in c.major + c.small)) for m in (20, 30)) + ("; " + " / ".join(f"{statistics.mean(sum(w[0] > m for w in x.major + x.small) for x in rough(g, c)):.1f}" for m in (20, 30)) if rough(g, c) else ""))
    line("Minutes others lose for a minute of delay put in", lambda n, d, g, c, q: f"{sum(x.spread(c)['net'] for x in rough(g, c)) / sum(x.spread(c)['put_in'] for x in rough(g, c)):+.1f}")
    line("Other trains over 5 min later, a disturbed day", lambda n, d, g, c, q: f"{statistics.mean(x.spread(c)['later'] for x in rough(g, c)):.0f}")
    line("Days without a fault", lambda n, d, g, c, q: f"{sum(not x.faults() for x in g)} of {len(g)}")
    for part in ("map", "dispatcher"):
        makes = {made_of.key(p[3].made, part) for p in plans}
        if len(makes) > 1 or None in makes:
            out += [f"**The columns do not share one {part}** ({', '.join(p[0] + ' ' + made_of.words(p[3].made, part) for p in plans)}): the difference between them is not the timetable's alone.", ""]
    pieces = [p[0] for p in plans if any(x.audit.get("in_pieces") for x in p[2])]
    table(rows, ["", *[p[0] for p in plans]], out)
    if pieces:
        out += [f"Run in pieces, so good to within what docs/whole-map/checks.md says of that: {', '.join(pieces)}.", ""]
    if "each" in opts:
        for name, day, got, calm, _ in plans:
            out += [f"### {name}, day by day", ""]
            sheets = [dict(one(x, calm)) for x in got]
            table([[k] + [s[k] for s in sheets] for k in sheets[0]], [""] + [x.name for x in got], out)
    if "owner" in opts:
        out = owners(rows, plans)
    text = "\n".join(out)
    print(text)
    if opts.get("out"):
        open(opts["out"], "w", encoding="utf-8", newline="\n").write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
