"""The disturbed days a plan has to stand: the same misfortunes for every plan, so that plans can be compared.

  py -I tools/whole_map/disturbed_days.py list <pack.json>                    what goes wrong on each day, in words
  py -I tools/whole_map/disturbed_days.py write <pack.json> <folder> [day ..] <folder>/<day>.json for day_run.gd --plan=
  py -I tools/whole_map/disturbed_days.py run <pack.json> <out> [day ..] [--jobs=3] [--ring-guard] [--pieces=0] [--extra=..]
      whole days, --jobs at once: <out>/<day>/audit.json, log <out>/<day>/log.txt. Then trial_board.py.
      --script=watch_wide.gd: the days with the counter for wide trains looking on; the same days, some minutes more.
      --pieces=6: each day in pieces (day_pieces.py); quicker, and a delay does not reach the next piece.
  py -I tools/whole_map/disturbed_days.py accept <pack.json> <out> [--jobs=4] [--passing=<file>] [--first=evening,knot] [--leave=calm]
      the whole acceptance in one command: the six days and knot, then <out>/report.md. Given again after a break it runs
      only what is missing, each day from the last state it saved, every two hours (--report-only: nothing, and reports on what is there), and refuses a folder with runs of another map, dispatcher or pack.
Long waits and possible lock-ups are told as they come (run_watch.py). With under 2 GB free no day is started; under
1.5 GB (--keep-free=) for a minute the youngest one is stopped and run again later.

The acceptance set is the six days of SET. One more, knot, is aimed at four trains locking each other up on a
single line, and is drawn from the plan itself. A misfortune is written as a place and a time, not as a train:
"a mail from Kollam towards Kayamkulam at about 14:20 is 12 minutes late". Whichever train of the plan is
nearest to that is the one, so the present day, the candidate and the new plan each meet the same. The draws
come from the day's own seed and never depend on the plan. Names no station and no train; the two slow sections of
the day "slow" were drawn once and are kept in slow_day.json."""
import json
import os
import random
import subprocess
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import day_pieces  # noqa: E402
import run_watch  # noqa: E402
import made_of  # noqa: E402
from day_model import CLASS_NAME, ROOT, Day, hhmm  # noqa: E402

# day: (seed, trains held by class, minutes from-to, hours from-to, slow sections, long stands)
SET = {
    "calm": dict(seed=0, late={}),
    "usual": dict(seed=11, late={"V": 1, "S": 3, "M": 4, "L": 4}, minutes=(5, 20), hours=(5, 22)),
    "usual2": dict(seed=12, late={"V": 1, "S": 3, "M": 4, "L": 4}, minutes=(5, 20), hours=(5, 22)),
    "slow": dict(seed=13, late={"S": 1, "M": 2, "L": 2}, minutes=(5, 15), hours=(5, 22), slow=True),
    "stands": dict(seed=14, late={"S": 1, "M": 2, "L": 2}, minutes=(5, 15), hours=(5, 22), stands=3),
    "evening": dict(seed=15, late={"V": 2, "S": 5, "M": 7, "L": 6}, minutes=(10, 20), hours=(14.5, 21)),
}
WORDS = {
    "calm": "as booked", "usual": "twelve trains of all classes 5 to 20 min late", "usual2": "the same with other trains and places",
    "slow": "two sections at 45 km/h, four hours each, and five trains late", "stands": "three trains stand 20 to 25 min at a major station, and five are late",
    "evening": "twenty trains 10 to 20 min late between 14:30 and 21:00",
}
# The two holds every day since R99 was tried with, for the comparison with older tables only.
OLD = {"k10": ("K1", 10), "m10": ("M014", 10)}
WORDS["knot"] = "four trains brought together at each of the closest places where they could lock each other up"
MINUTES_LONG = (20, 25)
# The slow sections, written down: drawn by the traffic of some timetable they would change with that timetable.
SLOW_DAY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "slow_day.json")


def places(day, least):
    """Where trains run: (from, to) links in the middle of each stretch, weighted by the present traffic."""
    r, out = day.railway, []
    for key, chain in r.stretches.items():
        if len(chain) < 4:
            continue
        k = len(chain) // 2
        for a, b in ((chain[k - 1], chain[k]), (chain[k], chain[k - 1])):
            out.append((a, b, key))
    return out


def risky_meets(day, within=30):
    """Two trains each way within `within` minutes at two neighbouring stations of a single line where some road has
    no platform: there four trains can stand against each other. [(minutes apart, a, b, [(time, train, station)])],
    the closest first."""
    r, out = day.railway, []
    for pair in r.pair_single:
        a, b = sorted(pair, key=r.order.index)
        if all(q["face"] for c in (a, b) for q in r.stations[c]["roads"]) or r.stations[a]["cabin"] or r.stations[b]["cabin"]:
            continue

        def bound(here, there):
            return sorted((s.visits[k].arr, s.id, here) for s, k in day.at_station[here] if 0 < k < len(s.visits) - 1 and s.visits[k + 1].code == there)
        up, down = bound(a, b), bound(b, a)
        fours = [up[i:i + 2] + down[j:j + 2] for i in range(len(up) - 1) for j in range(len(down) - 1)]
        for four in fours:
            apart = max(x[0] for x in four) - min(x[0] for x in four)
            if apart <= within and len({x[1] for x in four}) == 4:
                out.append((apart, a, b, four))
    return sorted(out, key=lambda x: (x[0], x[1]))


def knot(day, most=6):
    """A day aimed at the lock-up of four on a single line: at the closest such places (each train once) the earlier
    trains are held so that all four come in together. Not one of the six: it is drawn from the plan itself."""
    r, holds, used, skipped = day.railway, [], set(), []
    for apart, a, b, four in risky_meets(day):
        if len({i for h in holds for i in h["for"]}) >= 4 * most:
            break
        if used & {x[1] for x in four}:
            continue
        last, mine = max(x[0] for x in four), []
        for t, i, here in four:
            if last - t < 1:
                continue
            s = day.by_id[i]
            k = next(k for k, v in enumerate(s.visits) if v.code == here and abs(v.arr - t) < .01)
            calls = [v.stop for v in s.visits[:k] if v.stop is not None]
            if not calls and not s.portal(0):
                break
            call = calls[-1] if calls else 0
            mine.append({"train": i, "call": call, "minutes": round(last - t, 1), "for": [x[1] for x in four],
                         "why": f"{i} {s.name} leaves {r.name(s.code(call))} {last - t:.0f} min late, booked {hhmm(s.dep(call))}: with {', '.join(x[1] for x in four if x[1] != i)} at {r.name(a)} and {r.name(b)} about {hhmm(last)}"})
        else:
            used |= {x[1] for x in four}
            holds += mine
            continue
        skipped.append(f"{r.name(a)} and {r.name(b)} about {hhmm(last)}: a train that could not be held")
    return {"day": "knot", "holds": holds, "slow": [], "skipped": skipped}


def make(day, name):
    if name == "knot":
        return knot(day)
    if name in OLD:
        train, minutes = OLD[name]
        s = day.by_id[train]
        return {"day": name, "holds": [{"train": train, "call": 0, "minutes": minutes, "why": f"{train} {s.name} leaves {minutes} min late"}], "slow": []}
    spec = SET[name]
    draw = random.Random(spec["seed"])
    r = day.railway
    spots = places(day, 8)
    holds, slow, used, skipped = [], [], set(), []

    def pick(cls, a, b, clock):
        rows = [x for x in day.on_link.get((a, b), []) if x[2].cls == cls and x[2].id not in used and x[0] < 1440]
        rows = [x for x in rows if abs(x[0] - clock) <= (240 if cls == "V" else 120)]
        return min(rows, key=lambda x: (abs(x[0] - clock), x[2].id)) if rows else None

    def hold(cls, minutes, clock, spot_order, long=False):
        # The first place of the drawn order where this plan has such a train at about that hour.
        for a, b, _key in spot_order:
            x = pick(cls, a, b, clock)
            if x is None:
                continue
            s, k = x[2], x[3]
            calls = [v.stop for v in s.visits[:k] if v.stop is not None and (r.major(v.code) or v.first)]
            if long:
                calls = [i for i in calls if i > 0]
            if not calls and not (s.portal(0) and not long):
                continue
            call = calls[-1] if calls else 0
            used.add(s.id)
            where = r.name(s.code(call)) if not s.portal(call) else f"beyond {r.name(s.code(call))}"
            holds.append({"train": s.id, "call": call, "minutes": minutes,
                          "why": f"{s.id} {s.name} ({CLASS_NAME[cls]}) " + (f"stands {minutes} min longer at {where}, booked away {hhmm(s.dep(call))}" if long else f"{'comes from' if s.portal(call) else 'leaves'} {where} {minutes} min late, booked {hhmm(s.dep(call))}")})
            return
        skipped.append(f"no {CLASS_NAME[cls]} train to delay at about {hhmm(clock)}")

    # Every draw is made whether it is used or not, so the days stay the same for every plan.
    for cls in "VSML":
        for _ in range(spec.get("late", {}).get(cls, 0)):
            minutes = draw.randint(*spec["minutes"])
            clock = 60 * draw.uniform(*spec["hours"])
            order = spots[:]
            draw.shuffle(order)
            hold(cls, minutes, clock, order)
    for _ in range(spec.get("stands", 0)):
        minutes = draw.randint(*MINUTES_LONG)
        clock = 60 * draw.uniform(7, 21)
        cls = draw.choice("SMML")
        order = spots[:]
        draw.shuffle(order)
        hold(cls, minutes, clock, order, True)
    for x in json.load(open(SLOW_DAY, encoding="utf-8"))["slow"] if spec.get("slow") else ():
        a, b = x["between"]
        if not any({a, b} == set(pair) for chain in r.stretches.values() for pair in zip(chain, chain[1:])):
            raise SystemExit(f"{SLOW_DAY}: {a} and {b} are not neighbouring stations on this map")
        slow.append({**x, "why": f"{x['kmh']} km/h between {r.name(a)} and {r.name(b)}, both ways, {hhmm(x['from'])} to {hhmm(x['to'])}"})
    return {"day": name, "holds": holds, "slow": slow, "skipped": skipped}


def stop(process):
    """Ends a day this tool started. The console program starts the real one as its child, so both have to go."""
    subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"], capture_output=True)
    process.wait()


def run(pack, out, names, opts):
    day = Day(pack)
    jobs, waiting, running, bad = int(opts.get("jobs", 3)), list(names), {}, []
    os.makedirs(out, exist_ok=True)
    if int(opts.get("pieces", 0) or 0):
        for name in names:
            folder = os.path.join(out, name)
            os.makedirs(folder, exist_ok=True)
            plan = os.path.join(folder, "day.json")
            json.dump(make(day, name), open(plan, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
            print("==", name, flush=True)
            if day_pieces.run(pack, folder, {**opts, "plan": plan}):
                bad.append(name)
        return 1 if bad else 0
    env = dict(os.environ, TRAIN_GAME_NATIVE_CORE="1", **day.railway.environment)
    env.setdefault("APPDATA", os.path.join(out, "appdata"))
    keep = float(opts.get("keep-free") or 1.5)
    watch, low, last = run_watch.Watch(day.railway.near), 0, 0.0
    while waiting or running:
        # A number in the file <out>/jobs counts instead of --jobs, from the next start on.
        asked = os.path.join(out, "jobs")
        if os.path.exists(asked) and open(asked).read().strip().isdigit():
            jobs = max(1, int(open(asked).read()))
        # One start a minute: a day takes its memory only once the railway is laid out.
        while waiting and len(running) < jobs and (not running or day_pieces.free_gb() > 2.0 and time.time() - last > 60):
            last = time.time()
            name = waiting.pop(0)
            folder = os.path.join(out, name)
            os.makedirs(folder, exist_ok=True)
            plan = os.path.join(folder, "day.json")
            json.dump(make(day, name), open(plan, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
            if os.path.exists(os.path.join(folder, "audit.json")):       # of a run cut short: it must not pass for this one's
                os.remove(os.path.join(folder, "audit.json"))
            if "resume" not in opts and os.path.isdir(os.path.join(folder, "at")):       # and no later run may go on from these
                for x in os.listdir(os.path.join(folder, "at")):
                    if x.endswith(".record"):
                        os.remove(os.path.join(folder, "at", x))
            made_of.write(folder, pack, day.railway.environment)
            args = [f"--pack={os.path.abspath(pack)}", f"--output={os.path.abspath(folder)}", f"--plan={os.path.abspath(plan)}"] + (["--ring-guard"] if "ring-guard" in opts else []) + opts.get("extra", "").split()
            again = "resume" in opts and any(x.endswith(".record") for x in (os.listdir(os.path.join(folder, "at")) if os.path.isdir(os.path.join(folder, "at")) else ()))
            if again:
                args.append("--resume")
            log = open(os.path.join(folder, "log.txt"), "a" if again else "w", encoding="utf-8")
            running[name] = (subprocess.Popen([day_pieces.GODOT, "--headless", "--path", ROOT, "--script", "res://tools/whole_map/" + opts.get("script", "day_run.gd"), "--"] + [a.replace(os.sep, "/") for a in args], stdout=log, stderr=log, env=env, cwd=ROOT), time.time())
            open(os.path.join(folder, "pid"), "w").write(str(running[name][0].pid))
            print(f"{name} " + ("goes on from its last saved state" if again else "started"), flush=True)
        time.sleep(3)
        low = low + 1 if day_pieces.free_gb() < keep else 0
        if low >= 20 and len(running) > 1:
            name = max(running, key=lambda n: running[n][1])
            stop(running[name][0])
            del running[name]
            waiting.append(name)
            low, last = 0, time.time() + 600          # and ten minutes before the next start
            print(f"{name} stopped: under {keep:g} GB of memory free. It is run again later.", flush=True)
        looked = getattr(watch, "looked", 0)
        if time.time() - looked > 45:
            watch.looked = time.time()
            for name in running:
                for text in watch.look(name, os.path.join(out, name, "log.txt"))[0]:
                    if " AUDIT " not in text:
                        print(text, flush=True)
        for name, (p, began) in list(running.items()):
            if p.poll() is None:
                continue
            del running[name]
            tail = [x for x in open(os.path.join(out, name, "log.txt"), encoding="utf-8", errors="replace") if x.startswith("AUDIT")]
            print(f"{name} took {(time.time() - began) / 60:.0f} min: {tail[-1].strip() if tail else 'FAILED, see its log.txt'}", flush=True)
            if p.returncode:
                bad.append(name)
    return 1 if bad else 0


def still_running(folder):
    """The process number of a day in this folder that somebody left running (its starter was stopped, it was not)."""
    file = os.path.join(folder, "pid")
    pid = open(file).read().strip() if os.path.exists(file) else ""
    if not pid:
        return ""
    told = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/FO", "CSV", "/NH"], capture_output=True, text=True).stdout
    return pid if "godot" in told.lower() else ""


def ran_out(folder, asked_short=False):
    """Whether a day has run to its end (or to the hour asked for with --until, in a trial of the command)."""
    file = os.path.join(folder, "audit.json")
    if not os.path.exists(file):
        return False
    return asked_short or not json.load(open(file, encoding="utf-8"))["audit"].get("report", "").startswith("Stopped at ")


def accept(pack, out, opts):
    """The six days and knot, and one report on them."""
    here = os.path.dirname(os.path.abspath(__file__))
    day = Day(pack)
    names = list(SET) + (["knot"] if make(day, "knot")["holds"] else [])
    if "knot" not in names:
        print("knot: this plan has no place where four trains could lock each other up, so there is no such day")
    short = "--until=" in opts.get("extra", "")
    now, todo = made_of.now(pack, day.railway.environment), []
    for name in names:
        folder = os.path.join(out, name)
        was = made_of.read(folder)
        if was and any(made_of.key(was, part) != made_of.key(now, part) for part in made_of.PARTS | {"pack": 0}):
            print(f"{folder} holds a run of another make ({', '.join(part + ' ' + made_of.words(was, part) for part in ('map', 'dispatcher', 'pack'))}). Give another folder.")
            return 2
        pid = still_running(folder)
        if pid:
            print(f"{name} is still running in {folder}, process {pid}. Let it end or stop it first.")
            return 2
        if not was or not ran_out(folder, short):
            todo.append(name)
    first, leave = ([x for x in opts.get(o, "").split(",") if x] for o in ("first", "leave"))
    todo = [n for n in sorted(todo, key=lambda n: first.index(n) if n in first else len(first)) if n not in leave]
    if "report-only" in opts:
        todo = []
    print("to run: " + (", ".join(todo) or "nothing"), flush=True)
    opts = {"jobs": 4, **opts}
    opts["extra"] = (opts.get("extra", "") + " --save-at=" + ",".join(f"{h:02d}:00" for h in range(2, 31, 2))).strip()
    opts["resume"] = ""
    bad = run(pack, out, todo, opts) if todo else 0
    have = [n for n in names if ran_out(os.path.join(out, n), short)]
    text = []

    def tool(script, *args):
        done = subprocess.run([sys.executable, "-I", os.path.join(here, script), *args], capture_output=True, text=True, encoding="utf-8")
        text.append(done.stdout.strip() if done.returncode == 0 else f"{script} FAILED: {done.stdout.strip()[-400:]} {done.stderr.strip()[-600:]}")
    if [n for n in have if n in SET]:
        tool("trial_board.py", f"New day:{pack}=" + ",".join(os.path.join(out, n) for n in have if n in SET), "--each")
    for n in have:
        text.append(f"## {n}: {WORDS.get(n, n)}\n\nWaits over 15 min:\n")
        tool("trial_board.py", "waits", pack, os.path.join(out, n), "--over=15")
        text.append("What was booked and not carried out:\n")
        tool("undone.py", pack, os.path.join(out, n), "--short", *([f"--passing={opts['passing']}"] if opts.get("passing") else []))
    missing = [n for n in names if n not in have]
    if missing:
        text.insert(0, f"**Not complete: {', '.join(missing)} did not run to an audit.**")
    report = os.path.join(out, "report.md")
    open(report, "w", encoding="utf-8", newline="\n").write("\n\n".join(text) + "\n")
    print("report: " + report, flush=True)
    return 1 if bad or missing or any("FAILED" in x for x in text) else 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict((a[2:].split("=", 1) + [""])[:2] for a in sys.argv[1:] if a.startswith("--"))
    if len(args) >= 2 and args[0] == "list":
        day = Day(args[1])
        for name in args[2:] or SET:
            made = make(day, name)
            print(f"\n{name}: {WORDS.get(name, 'a hold of the older trials')}")
            for x in made["holds"] + made["slow"]:
                print("  - " + x["why"])
            for x in made.get("skipped", []):
                print("  (" + x + ")")
    elif len(args) >= 3 and args[0] == "write":
        day = Day(args[1])
        os.makedirs(args[2], exist_ok=True)
        for name in args[3:] or SET:
            json.dump(make(day, name), open(os.path.join(args[2], name + ".json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    elif len(args) >= 3 and args[0] == "run":
        sys.exit(run(args[1], args[2], args[3:] or list(SET), opts))
    elif len(args) == 3 and args[0] == "accept":
        sys.exit(accept(args[1], args[2], opts))
    else:
        print(__doc__)
        sys.exit(2)
