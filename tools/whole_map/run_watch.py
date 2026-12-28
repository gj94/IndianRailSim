"""What a running day's log says that is worth a line at once: long waits, trains that wait for each other in a circle,
four that stand at neighbouring stations, the end. disturbed_days.py uses it; by hand:

  py -I tools/whole_map/run_watch.py <folder with day folders> [...]      looks every 45 s until all have ended"""
import glob
import json
import os
import re
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from day_model import Railway  # noqa: E402

STEPS = (15, 25, 40)      # minutes of one wait that are told
LOCKED = 600              # seconds from which standing trains are looked at together


def station(road):
    return re.split(r"_P\d|_", road)[0]


def crowds(rows, near, least=LOCKED):
    """Four or more trains that stand over `least` seconds at a station and one neighbour of it: {trains: (a, b)}."""
    at = {}
    for w in rows:
        if w["wait"] >= least:
            at.setdefault(station(w["road"]), set()).add(w["id"])
    return {frozenset(at[a] | at.get(b, set())): (a, b) for a in at for b in list(near.get(a, ())) + [a] if len(at[a] | at.get(b, set())) >= 4}


def rings(rows, least=LOCKED):
    """Trains that wait for each other in a circle, each for `least` seconds or more, by what the dispatcher says."""
    by = {w["id"]: w for w in rows if w["wait"] >= least}
    to = {i: {x for x in re.findall(r"\(([A-Z]\d+)\)", w["reason"]) if x in by and x != i} for i, w in by.items()}

    def reach(i):
        seen, todo = set(), list(to[i])
        while todo:
            x = todo.pop()
            if x not in seen:
                seen.add(x)
                todo += to[x]
        return seen
    far = {i: reach(i) for i in by}
    return {frozenset(j for j in far[i] if i in far[j]) for i in by if i in far[i]}


class Watch:
    def __init__(self, near=None):
        self.near, self.seen = near if near is not None else Railway().near, set()

    def look(self, name, log):
        """New lines about this run, and whether it has ended."""
        out, clock, ended = [], "?", False

        def say(key, text):
            if (name, key) not in self.seen:
                self.seen.add((name, key))
                out.append(f"{name} {clock} {text}")
        for line in open(log, encoding="utf-8", errors="replace"):
            if " complete=" in line:
                clock = line.split()[0]
            elif line.startswith("WAITS "):
                try:
                    rows = json.loads(line[6:])
                except ValueError:       # still being written
                    continue
                for who, (a, b) in crowds(rows, self.near).items():
                    say(f"crowd {a} {b}", f"FOUR STAND at {a}/{b}: " + self.words(rows, who))
                for ring in rings(rows):
                    say(f"ring {sorted(ring)}", "LOCK-UP? they wait for each other: " + self.words(rows, ring))
                for w in rows:
                    for m in STEPS:
                        if w["wait"] >= m * 60:
                            say(f"{w['id']} {w['road']} {m}", f"{w['id']} waits {w['wait'] / 60:.0f} min on {w['road']}: {w['reason'][:170]}")
            elif line.startswith("AUDIT"):
                ended = True
                say("end", line.strip()[:300])
            elif "SCRIPT ERROR" in line:
                say(line[:80], line.strip()[:200])
        return out, ended

    def words(self, rows, who):
        return "; ".join(f"{w['id']} {w['wait'] / 60:.0f} min on {w['road']} ({w['reason'][:110]})" for w in rows if w["id"] in who)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    watch = Watch()
    while True:
        ends = []
        for log in sorted(g for a in sys.argv[1:] for g in glob.glob(os.path.join(a, "*", "log.txt"))):
            lines, ended = watch.look(os.path.basename(os.path.dirname(log)), log)
            ends.append(ended)
            for x in lines:
                print(x, flush=True)
        if all(ends):
            break
        time.sleep(45)
