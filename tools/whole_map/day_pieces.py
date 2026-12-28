"""A day run as pieces side by side: an answer about a changed timetable.

  py -I tools/whole_map/day_pieces.py run <pack.json> <out folder> [--jobs=3] [--pieces=6] [--warm=60]
        [--late=<audit.json>|none] [--typical] [--states=<folder>] [--plan=<disturbed day.json>] [--only=2,3] [--ring-guard] [--extra="--enable-rule=x"]
      cuts the day into pieces of about equal work, runs them (at most --jobs at once), and writes
      <out>/audit.json as a whole day's run would, for trial_board.py, day_trial_report.py and the rest.
      Without --states each piece starts from the plan: an hour (--warm) before it counts, every train that
      should be on the way is put at the next station it passes, as late there as in the earlier run --late
      (default: the installed day's; --typical: only as late as its class is), and starts from a stand. With --states (a folder of T<seconds>.bin written by an earlier run of THE SAME pack) each piece
      goes on from the saved state itself: exact, if nothing else has changed; for a changed dispatcher.
  py -I tools/whole_map/day_pieces.py merge <pack.json> <out folder>       again from the pieces already run
  py -I tools/whole_map/day_pieces.py agree <audit.json> <audit.json>
      how well two runs of one pack agree, train by train (the first a run in pieces, the second whole)

What it shows and what it cannot: docs/whole-map/checks.md. Names nothing of the map."""
import collections
import ctypes
import json
import os
import random
import statistics
import subprocess
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import made_of  # noqa: E402
from day_model import CLASSES, CLASS_NAME, ROOT, Day, hhmm  # noqa: E402

GODOT = os.path.join(ROOT, ".local", "godot", "Godot_v4.7.2-stable_win64_console.exe")
OVERRUN = 25.0  # minutes a piece runs on after it stops counting, for trains that come in late
WITHIN = {"V": 10, "S": 20, "M": 30, "L": 45}


def free_gb():
    class Status(ctypes.Structure):
        _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [(n, ctypes.c_ulonglong) for n in ("total", "free", "tp", "fp", "tv", "fv", "x")]
    s = Status()
    s.length = ctypes.sizeof(s)
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(s))
    return s.free / 2 ** 30


def edges_of(day, pieces, warm):
    """Cut times (minutes) that share the work: a step costs the more the more trains run (about to the power 1.4)."""
    last = max(s.end for s in day.services) + 20
    grid = [m for m in range(0, int(last), 10)]
    cost = [10 + len(day.running(m)) ** 1.4 for m in grid]
    goal, cuts, done = sum(cost) / pieces, [0.0], 0.0
    for m, c in zip(grid, cost):
        if done >= goal * len(cuts) and len(cuts) < pieces:
            cuts.append(float(m // 30 * 30))
        done += c
    return cuts + [float(last)]


def clock_text(minutes):
    s = int(round(minutes * 60)) % 86400
    return f"{s // 3600:02d}:{s % 3600 // 60:02d}:{s % 60:02d}"


def cut(day, start, end, warm, late=None, holds=None):
    """The pack of one piece, and where each of its trains begins: {train: index in its own calls of the piece's second stop}."""
    r = day.railway
    t0 = max(0.0, start - warm) if start > 0 else 0.0
    until = end + OVERRUN
    rows, begins = [], {}
    for s in day.services:
        if s.start >= until + 30 or s.end <= t0:
            continue
        if s.start >= t0:
            row = dict(s.row)
            begins[s.id] = 0
            rows.append(row)
            continue
        # Where it can stand: a signalled station, its road long enough; better one without a depot, or it would
        # come out of the depot as if it began there.
        fit = [v for v in s.visits[:-1] if v.dep >= t0 and r.stations[v.code]["kind"] != "halt" and not r.stations[v.code]["cabin"]
               and r.road[v.road]["face"] and r.road[v.road]["room"] >= s.length + 2]
        found = next((v for v in fit if not r.stations[v.code]["depot"]), fit[0] if fit else None)
        if found is None:
            continue
        v = found
        k = v.stop + 1 if v.stop is not None else next(i for i in range(len(s.stops)) if s.arr(i) > v.dep)
        offset = v.dep - s.start
        first = {"block": v.road, "name": r.name(v.code), "direction": v.way_out, "dwell_minutes": 0.0, "minutes_from_origin": 0.0}
        rest = []
        for i in range(k, len(s.stops)):
            stop = dict(s.stops[i])
            stop["minutes_from_origin"] = round(stop["minutes_from_origin"] - offset, 4)
            rest.append(stop)
        if not rest or rest[0]["minutes_from_origin"] <= 0:
            continue
        row = dict(s.row)
        row["departure"], row["day"] = clock_text(v.dep), 1 + int(round(v.dep * 60) // 86400)
        row["stops"] = [first] + rest
        begins[s.id] = k
        rows.append(row)
        minutes = late.of(s, v) if late else 0
        if minutes >= 1:
            holds.append({"train": s.id, "call": 0, "minutes": round(minutes, 1)})
    here = {row["id"] for row in rows}
    for row in rows:
        stops = []
        for stop in row["stops"]:
            if stop.get("passers"):
                stop = dict(stop)
                stop["passers"] = [p for p in stop["passers"] if p in here]
                if not stop["passers"]:
                    del stop["passers"]
            stops.append(stop)
        row["stops"] = stops
    pack = {k: v for k, v in day.pack.items() if k != "services"}
    pack["world_start"], pack["day"] = clock_text(t0)[:5], 1 + int(t0 // 1440)
    pack["services"] = rows
    return pack, begins


class Lateness:
    """How late a train is when a piece puts it on the way. From an earlier run: its own lateness there, if that run
    had this train on this way; else, or with own=False, that of some train of its class as long on the road.
    Without it trains begin on time and a piece is far too kind: half the lateness is still missing hours later."""

    def __init__(self, path, own=True):
        self.rows, self.pool = {}, collections.defaultdict(list)
        self.own, self.counts = own, collections.Counter()
        for sid, m in json.load(open(path, encoding="utf-8"))["services"].items():
            cls = sid[0] if sid[0] in CLASSES else "L"
            for i, (stop, got) in enumerate(zip(m["booked_stops"], m["actual_departures"])):
                if got < 0 or i == len(m["booked_stops"]) - 1:
                    continue
                into = stop["minutes_from_origin"] + stop["dwell_minutes"]
                late = max(0.0, (got - m["departure"]) / 60 - into)
                self.rows[(sid, stop["block"].split("_")[0])] = late
                self.pool[(cls, self.age(into))].append(late)

    @staticmethod
    def age(minutes):
        return 0 if minutes < 60 else 1 if minutes < 180 else 2

    def of(self, s, v):
        if self.own and v.stop != 0:
            for k in range(s.visits.index(v), -1, -1):
                late = self.rows.get((s.id, s.visits[k].code))
                if late is not None and s.visits[k].stop is not None:
                    self.counts["own"] += 1
                    return late
        pool = self.pool.get((s.cls, self.age(v.dep - s.start))) or self.pool.get((s.cls, 0)) or [0.0]
        self.counts["drawn"] += 1
        return random.Random(f"{s.id} {v.code}").choice(pool)


def plan_for(plan, begins):
    """What goes wrong, in the piece's own call numbers."""
    holds = []
    for h in plan.get("holds", []):
        if h["train"] not in begins:
            continue
        k = begins[h["train"]]
        if k == 0:
            holds.append(h)
        elif h["call"] >= k:
            holds.append({**h, "call": h["call"] - k + 1})
    return {**plan, "holds": holds}


def run(pack_path, out, opts):
    day = Day(pack_path)
    os.makedirs(out, exist_ok=True)
    warm = float(opts.get("warm", 60))
    cuts = edges_of(day, int(opts.get("pieces", 6)), warm)
    plan = json.load(open(opts["plan"], encoding="utf-8")) if opts.get("plan") else {}
    only = [int(x) for x in opts["only"].split(",")] if opts.get("only") else range(1, len(cuts))
    made_of.write(out, pack_path, day.railway.environment)
    # How late trains are when they are put on the way.
    source = opts.get("late", os.path.join(ROOT, "data", "timetables", "round_the_clock", "audit.json"))
    late = None if source == "none" or opts.get("states") else Lateness(source, "typical" not in opts)
    waiting, meta = [], {"late": "none" if late is None else source, "pack": os.path.abspath(pack_path), "cuts": cuts, "warm": warm, "states": opts.get("states", ""), "plan": plan, "pieces": {}}
    for n in only:
        start, end = cuts[n - 1], cuts[n]
        folder = os.path.join(out, f"piece-{n}")
        os.makedirs(folder, exist_ok=True)
        args = [f"--output={folder.replace(os.sep, '/')}", f"--until={int((end + OVERRUN) // 60)}:{int((end + OVERRUN) % 60):02d}"]
        if opts.get("states"):
            piece_pack, begins = os.path.abspath(pack_path), {s.id: 0 for s in day.services}
            if start > 0:
                args.append(f"--from-state={os.path.join(opts['states'], 'T%06d.bin' % round(start * 60))}".replace(os.sep, "/"))
        else:
            placed_late = []
            pack, begins = cut(day, start, end, warm, late, placed_late)
            piece_pack = os.path.join(folder, "pack.json")
            json.dump(pack, open(piece_pack, "w", encoding="utf-8"), ensure_ascii=False)
        mine = plan_for(plan, begins) if plan else {}
        if not opts.get("states") and placed_late:
            # A train that something happens to at its first call here has that and not both.
            busy = {h["train"] for h in mine.get("holds", []) if h["call"] == 0}
            mine = {**mine, "holds": mine.get("holds", []) + [h for h in placed_late if h["train"] not in busy]}
        if mine:
            json.dump(mine, open(os.path.join(folder, "plan.json"), "w", encoding="utf-8"))
            args.append("--plan=" + os.path.join(folder, "plan.json").replace(os.sep, "/"))
        args.append("--pack=" + piece_pack.replace(os.sep, "/"))
        if "ring-guard" in opts:
            args.append("--ring-guard")
        args += opts.get("extra", "").split()
        meta["pieces"][n] = {"from": start, "to": end, "begins": begins}
        waiting.append((n, folder, args))
    json.dump(meta, open(os.path.join(out, "pieces.json"), "w", encoding="utf-8"))
    if late:
        print(f"put on the way: {late.counts['own']} trains as late as in the earlier run, {late.counts['drawn']} as late as their class", flush=True)
    # The longest work first is the best use of the places.
    env = dict(os.environ, TRAIN_GAME_NATIVE_CORE="1", **day.railway.environment)
    env.setdefault("APPDATA", os.path.join(out, "appdata"))
    began, running, failed = time.time(), {}, []
    print(f"{len(waiting)} pieces cut at " + " ".join(hhmm(c) for c in cuts) + f", {opts.get('jobs', 3)} at once", flush=True)
    while waiting or running:
        while waiting and len(running) < int(opts.get("jobs", 3)):
            if free_gb() < 2.0 and running:
                break
            n, folder, args = waiting.pop(0)
            log = open(os.path.join(folder, "log.txt"), "w", encoding="utf-8")
            running[n] = (subprocess.Popen([GODOT, "--headless", "--path", ROOT, "--script", "res://tools/whole_map/day_run.gd", "--"] + args, stdout=log, stderr=log, env=env, cwd=ROOT), time.time(), folder)
        time.sleep(1)
        for n, (p, t, folder) in list(running.items()):
            if p.poll() is None:
                continue
            del running[n]
            tail = [x for x in open(os.path.join(folder, "log.txt"), encoding="utf-8", errors="replace") if x.startswith("AUDIT")]
            print(f"piece {n} ({hhmm(meta['pieces'][n]['from'])} to {hhmm(meta['pieces'][n]['to'])}) took {(time.time() - t) / 60:.1f} min: {tail[-1].strip() if tail else 'FAILED, see ' + folder + '/log.txt'}", flush=True)
            if p.returncode:
                failed.append(n)
    print(f"all pieces in {(time.time() - began) / 60:.1f} min" + (f"; not right: {failed}" if failed else ""), flush=True)
    merge(pack_path, out)
    return 1 if failed else 0


def merge(pack_path, out):
    day = Day(pack_path)
    meta = json.load(open(os.path.join(out, "pieces.json"), encoding="utf-8"))
    services, stations, signals, history, events, missing = {}, [], [], [], [], collections.Counter()
    wall, peak, longest = 0.0, 0, 0.0
    for s in day.services:
        n = len(s.stops)
        services[s.id] = {"name": s.name, "priority": s.row.get("priority", 50), "departure": s.start * 60, "booked_stops": s.stops, "wait_seconds": 0.0, "max_wait_seconds": 0.0,
                          "actual_arrivals": [-1.0] * n, "actual_departures": [-1.0] * n, "arrival_delay": -1, "stabled": False}
    pieces = sorted(meta["pieces"].items(), key=lambda x: int(x[0]))
    texts = []
    for n, p in pieces:
        path = os.path.join(out, f"piece-{n}", "audit.json")
        if not os.path.exists(path):
            texts.append(f"piece {n} has no audit")
            continue
        d = json.load(open(path, encoding="utf-8"))
        a = d["audit"]
        wall += a["wall_seconds"]
        peak = max(peak, a["peak_active"])
        if a["events"] or not a["ok"]:
            texts.append(f"piece {n}: {a['report']}")
            events += a["events"]
        lo, hi = p["from"], p["to"]
        for sid, got in d["services"].items():
            k, s = p["begins"][sid], day.by_id[sid]
            shift = k - 1 if k else 0          # the piece's call i is the train's call i + shift
            for i in range(len(got["actual_arrivals"])):
                j = i + shift
                if k and i == 0:
                    continue
                if lo <= s.arr(j) < hi:
                    services[sid]["actual_arrivals"][j] = got["actual_arrivals"][i]
                    services[sid]["actual_departures"][j] = got["actual_departures"][i]
        for rows, into in ((d["station_waits"], stations), (d["signal_waits"], signals)):
            for w in rows:
                k = p["begins"][w["id"]]
                j = min(int(w["call"]) + (k - 1 if k else 0), len(day.by_id[w["id"]].stops) - 1)
                if k and w["call"] == 0 or not lo <= day.by_id[w["id"]].arr(j) < hi:
                    continue
                into.append({**w, "call": j, "piece": int(n)})
        history += [h for h in d.get("history", []) if lo * 60 <= h["time"] < hi * 60]
    for w in stations + signals:
        m = services[w["id"]]
        m["wait_seconds"] += w["seconds"]
        m["max_wait_seconds"] = max(m["max_wait_seconds"], w["seconds"])
        longest = max(longest, w["seconds"])
    finished = 0
    covered = lambda t: any(p["from"] <= t < p["to"] for n, p in pieces if os.path.exists(os.path.join(out, f"piece-{n}", "audit.json")))
    total = 0
    for s in day.services:
        if not covered(s.end):
            continue
        total += 1
        m = services[s.id]
        if m["actual_arrivals"][-1] >= 0:
            m["arrival_delay"], m["stabled"] = max(0.0, m["actual_arrivals"][-1] - s.end * 60), True
            finished += 1
        else:
            missing[s.id] += 1
    audit = {"ok": not events and not texts, "report": "; ".join(texts) or "A day in pieces", "in_pieces": True, "cuts": meta["cuts"], "states": meta["states"], "maximum_wait": longest, "wall_seconds": wall, "clock": meta["cuts"][-1] * 60,
             "events": events, "finished": finished, "total": total, "peak_active": peak, "delay": 0.0, "delay_service": "", "plan": meta["plan"], "not_finished": sorted(missing)}
    json.dump({"audit": audit, "services": services, "stations": [], "history": history, "station_waits": stations, "signal_waits": signals}, open(os.path.join(out, "audit.json"), "w", encoding="utf-8"), ensure_ascii=False)
    print(f"{out}: {finished} of {total} ended in their pieces, {len(events)} events, longest wait {longest / 60:.1f} min, {wall / 60:.0f} min of running in all" + (f"; not ended: {', '.join(sorted(missing))}" if missing else "") + ("; " + "; ".join(texts) if texts else ""))


def lateness(m, i=-1):
    a = m["actual_arrivals"][i] if m["actual_arrivals"] else -1
    return None if a < 0 else (a - m["departure"] - m["booked_stops"][i]["minutes_from_origin"] * 60) / 60


def agree(a_path, b_path):
    a, b = (json.load(open(p if p.endswith(".json") else os.path.join(p, "audit.json"), encoding="utf-8")) for p in (a_path, b_path))
    ends = [(i, lateness(a["services"][i]), lateness(b["services"][i])) for i in b["services"] if i in a["services"]]
    ends = [(i, max(0, x), max(0, y)) for i, x, y in ends if x is not None and y is not None]
    calls = []
    for i, m in b["services"].items():
        for k in range(1, len(m["booked_stops"])):
            if i in a["services"] and k < len(a["services"][i]["actual_arrivals"]):
                x, y = lateness(a["services"][i], k), lateness(m, k)
                if x is not None and y is not None:
                    calls.append((i, k, x, y))

    def close(rows):
        gaps = [abs(x - y) for *_, x, y in rows]
        return f"same to a second {100 * sum(g < .02 for g in gaps) / len(gaps):.0f} %, within 2 min {100 * sum(g <= 2 for g in gaps) / len(gaps):.0f} %, 5 min {100 * sum(g <= 5 for g in gaps) / len(gaps):.0f} %, 10 min {100 * sum(g <= 10 for g in gaps) / len(gaps):.0f} %, furthest {max(gaps):.0f} min"
    print(f"{len(ends)} trains at their last call: {close(ends)}")
    print(f"{len(calls)} calls: {close(calls)}")
    print("| | in pieces | whole |\n|---|---|---|")
    for c in CLASSES:
        mine = [(x, y) for i, x, y in ends if (i[0] if i[0] in CLASSES else "L") == c]
        if mine:
            print(f"| {CLASS_NAME[c]}: within {WITHIN[c]} min, mean, worst | " + " | ".join(f"{100 * sum(v[k] <= WITHIN[c] for v in mine) / len(mine):.0f} %, {statistics.mean(v[k] for v in mine):.1f}, {max(v[k] for v in mine):.0f}" for k in (0, 1)) + " |")
    print("| all, at every call: mean | " + " | ".join(f"{statistics.mean(max(0, v[k]) for v in calls):.2f}" for k in (2, 3)) + " |")
    print("| all: mean | " + " | ".join(f"{statistics.mean(v[k] for v in ends):.2f}" for k in (1, 2)) + " |")
    if a["audit"].get("in_pieces"):
        folder = a_path if os.path.isdir(a_path) else os.path.dirname(a_path)
        meta = json.load(open(os.path.join(folder, "pieces.json"), encoding="utf-8"))
        spans = [(p["from"], p["to"]) for n, p in meta["pieces"].items() if os.path.exists(os.path.join(folder, f"piece-{n}", "audit.json"))]
    else:
        spans = [(-1, 1e9)]

    def inside(w):
        m = b["services"][w["id"]]
        at = m["departure"] / 60 + m["booked_stops"][min(int(w["call"]), len(m["booked_stops"]) - 1)]["minutes_from_origin"]
        return any(lo <= at < hi for lo, hi in spans)
    rows = [sorted((w for w in x["station_waits"] + x["signal_waits"] if inside(w)), key=lambda w: -w["seconds"]) for x in (a, b)]
    print("| waits over 10 / 20 / 30 min | " + " | ".join(" / ".join(str(sum(w["seconds"] > m * 60 for w in r)) for m in (10, 20, 30)) for r in rows) + " |")
    print("| hours of waiting | " + " | ".join(f"{sum(w['seconds'] for w in r) / 3600:.1f}" for r in rows) + " |")
    print("| the longest | " + " | ".join("; ".join(f"{w['id']} {w['station']} {w['seconds'] / 60:.0f}" for w in r[:8]) for r in rows) + " |")
    apart = sorted(ends, key=lambda x: -abs(x[1] - x[2]))[:12]
    print("furthest apart at the last call (pieces, whole): " + "; ".join(f"{i} {x:.0f}, {y:.0f}" for i, x, y in apart))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict((a[2:].split("=", 1) + [""])[:2] for a in sys.argv[1:] if a.startswith("--"))
    if len(args) == 3 and args[0] == "run":
        sys.exit(run(args[1], args[2], opts))
    if len(args) == 3 and args[0] == "merge":
        merge(args[1], args[2])
    elif len(args) == 3 and args[0] == "agree":
        agree(args[1], args[2])
    else:
        print(__doc__)
        sys.exit(2)
