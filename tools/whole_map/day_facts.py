"""What a day did besides being on time: trains that overtake ten or are overtaken ten times, engines alone, ended trains
no yard road could take, what ran at the peak, what a step cost, and the spells in which steps were dear.
  py -I tools/whole_map/day_facts.py <pack.json> <run folder> [<run folder> ..] [--passing=<file>]
Overtakes booked are counted as day_quality.py counts them (give the planner's passing times if there are any); overtakes made are read from the times each train recorded, so
one made at another station than booked counts, and so does one nobody booked. Names nothing of the map.
A spell is ten minutes that took much longer to work out than those around them: a mean by three hours hides them, a
player does not. Which train and which question: probes/dear_steps.gd, given the seconds told here, writes dear.json."""
import collections
import json
import os
import statistics
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import trial_board  # noqa: E402
from day_model import CLASSES, CLASS_NAME, Day, hhmm  # noqa: E402
from day_quality import Quality  # noqa: E402

MANY = 10
SPELL = 1.6                      # times the ten minutes around it
PART = {"service_entry": "may a train start", "d.predictive": "the forecast", "d.evaluate": "which train may go", "e.candidates": "which roads a train may take",
        "native_begin": "the step's beginning", "fused_trains": "the driving"}
ALONE = ("wag9", "wag12")        # stock that is an engine with nobody aboard (sim/stock/ported_stock.gd LIGHT_ENGINES)


def booked(day):
    """{(who overtakes, who is overtaken)}: as day_quality.py and undone.py count them, where the ways part too."""
    pairs = collections.Counter()
    for (slow, _), rows in Quality(day).passers.items():
        for _, fast in rows:
            pairs[(fast, slow)] += 1
    return pairs


def counts(pairs):
    over, under = collections.Counter(), collections.Counter()
    for (fast, slow), n in pairs.items():
        over[fast] += n
        under[slow] += n
    return over, under


def where_ways_join(run):
    """Overtakes trial_board.py leaves out: the two come to a station by different ways and go on the same way, one there
    first and away last. {(station, who overtakes, who is overtaken)}"""
    r, by, out = run.day.railway, collections.defaultdict(list), set()
    for i, rows in run.passages.items():
        codes = [r.at.get(x[0]) for x in rows]
        for k in range(1, len(rows) - 1):
            if len(rows[k]) > 2:
                by[(codes[k], codes[k + 1])].append((rows[k][1], rows[k][2], i, codes[k - 1]))
    for (code, _), rows in by.items():
        for a, b, slow, one in rows:
            out |= {(code, fast, slow) for c, d, fast, other in rows if a < c and d < b and one != other}
    return out


def alone(row):
    return str(row.get("stock", "")).split(":")[-1] in ALONE


def spells(rows, least=30.0):
    """[(from, to, seconds taken, seconds usual)]: the ten minutes of audit "minutes" far dearer than the three before and
    after, those side by side put together."""
    each = [(a[0], b[0], b[2] - a[2]) for a, b in zip([[0, 0, 0.0]] + rows, rows)]
    out = []
    for i, (begin, end, took) in enumerate(each):
        usual = statistics.median(x[2] for x in each[max(0, i - 3):i + 4])
        if took <= max(least, SPELL * usual):
            continue
        if out and out[-1][1] == begin:
            begin, _, before, u = out.pop()
            took, usual = took + before, usual + u
        out.append((begin, end, took, usual))
    return out


def spell_lines(folder, rows):
    found = spells(rows)
    file = os.path.join(folder, "dear.json")
    known = json.load(open(file, encoding="utf-8")) if os.path.exists(file) else []
    out = [f"spells of dear steps: {len(found)}, {sum(x[2] - x[3] for x in found):.0f} s more than usual in all" + (f"  (for the trains: dear_steps.gd {folder} " + " ".join(f"{x[0]}-{x[1]}" for x in found) + ")" if found and not known else "")]
    for begin, end, took, usual in found:
        line = f"  {hhmm(begin / 60)} to {hhmm(end / 60)}: {took:.0f} s, usual {usual:.0f}"
        for k in known:
            if k["from"] >= end or k["to"] <= begin or not k["dear"]:
                continue
            line += f"; {k['dear']} dear steps from {hhmm(k['first'] / 60)} to {hhmm(k['last'] / 60)}, up to {k['most_ms']:.0f} ms" + (f" (else {k['usual_ms']:.0f})" if k['usual_ms'] > 0 else "") + ", mostly " + PART.get(top := max(k["parts"], key=lambda p: k["parts"][p][1]), top)
            line += "".join(f"; {i} at {x['road']}, booked {hhmm(x['departure'] / 60)}: {x['kind']}, {x['most_ms']:.0f} ms at most, refused {x['refused']:.0f} of {x['asked']:.0f}" for i, x in k["starts"].items())
        out.append(line)
    return out


def facts(day, folder):
    run = trial_board.Run(day, folder)
    out = [f"== {run.name}: {run.audit['finished']} of {run.audit['total']} finished, {len(run.audit['events'])} safety events; {run.audit['report'][:90]}"]
    every = [x for x in run.late.values()]
    out.append(f"late at the end, mean in min: all {statistics.mean(max(0, x) for x in every):.2f}; " + ", ".join(
        f"{CLASS_NAME[c]} {statistics.mean(x for x, _ in run.of(c)):.2f} ({run.within(c):.0f} % in time)" for c in CLASSES if run.of(c)))
    for rows, limit in ((run.major, trial_board.WAIT_MAJOR), (run.small, trial_board.WAIT_SMALL)):
        for x in rows:
            if x[0] > limit:
                out.append(f"OVER {limit} min: {x[1]} {x[0]:.1f} min at {x[2]}: {x[3][:150]}")
    # Most at once: with the rakes on their way to a start and the ended trains on their way to a yard in it.
    rows = run.audit["minutes"]
    top = max(rows, key=lambda x: x[1])
    split = f", of them {top[4]} rakes on their way to a start and {top[5]} ended trains" if len(top) > 4 else " (this run did not note the rakes apart)"
    out.append(f"most at once {run.audit['peak_active']}, rakes and ended trains counted; at the fullest ten minutes ({hhmm(top[0] / 60)}) {top[1]}{split}")
    # Overtakes.
    plan = booked(day)
    made = collections.Counter((fast, slow) for _, fast, slow in run.overtakes() or ())
    out.append(f"overtakes: booked {sum(plan.values())}, made {sum(made.values())}; booked pairs made somewhere {sum(1 for p in plan if made[p])} of {len(plan)}; pairs nobody booked {sum(1 for p in made if p not in plan)}")
    joined = where_ways_join(run)
    out.append(f"  besides, made where two ways join (counted in the next two lines, not above): {len(joined)}")
    made += collections.Counter((fast, slow) for _, fast, slow in joined)
    for word, a, b in (("overtake", counts(plan)[0], counts(made)[0]), ("are overtaken", counts(plan)[1], counts(made)[1])):
        ids = sorted({i for i in a if a[i] >= MANY} | {i for i in b if b[i] >= MANY}, key=lambda i: (-a[i], -b[i], i))
        out.append(f"  {word} {MANY} times or more, booked {sum(a[i] >= MANY for i in ids)}, made {sum(b[i] >= MANY for i in ids)}: " + (", ".join(f"{i} {a[i]}/{b[i]}" for i in ids) or "none") + "  (booked/made)")
    # Engines alone.
    lone = [row for row in day.pack["services"] if alone(row)]
    if not lone:
        out.append("engines alone: none in this plan")
    for row in lone:
        i = row["id"]
        waits = sorted((x for x in run.major + run.small if x[1] == i), reverse=True)
        out.append(f"engine alone {i} {row['stock']} {row['departure']} {row['name']}: " + (f"{run.late[i]:.1f} min late at the end" if i in run.late else "DID NOT FINISH")
                   + (f", longest wait {waits[0][0]:.1f} min at {waits[0][2]}" if waits else ""))
    # Yards that could not take an ended train.
    noted = {i: m["no_yard"] for i, m in run.services.items() if m.get("no_yard")}
    by = collections.defaultdict(list)
    for i, n in noted.items():
        by[day.railway.at.get(n["road"], n["road"])].append((n["seconds"] / 60, i, n["since"] / 60))
    if len(rows[-1]) <= 4:
        out.append("no yard road for an ended train: not noted by this run")
    else:
        out.append(f"no yard road for an ended train: {len(noted)} trains, {sum(n['seconds'] for n in noted.values()) / 60:.0f} min in all")
        for code, some in sorted(by.items(), key=lambda x: -sum(y[0] for y in x[1])):
            some.sort(reverse=True)
            out.append(f"  {day.railway.name(code) if code in day.railway.stations else code}: {len(some)} trains, {sum(x[0] for x in some):.0f} min; longest " + ", ".join(f"{i} {m:.0f} min from {hhmm(at)}" for m, i, at in some[:4]))
    left = [i for i, m in run.services.items() if not m.get("stabled")]
    if left:
        out.append(f"  never put away: {', '.join(left[:20])}")
    # Steps of 2 s of the railway's time: their cost by the clock, side by side runs only.
    before = [0, 0, 0]
    part = collections.defaultdict(list)
    for x in rows:
        part[int(x[0] // 10800) * 3].append((x[2] - before[2]) / max(1, (x[0] - before[0]) / 2) * 1000)
        before = x
    out.append("a step of 2 s, ms by three hours: " + ", ".join(f"{h:02d}h {statistics.mean(v):.0f}" for h, v in sorted(part.items())) + f"; slowest {max(x[3] for x in rows)} ms; the day {run.audit['wall_seconds'] / 60:.0f} min")
    out += spell_lines(folder, rows)
    return out


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    from day_model import railway_for
    files = [x for x in sys.argv[1:] if not x.startswith("--")]
    times = next((x[10:] for x in sys.argv if x.startswith("--passing=")), None)
    the_day = Day(files[0], railway_for(json.load(open(files[0], encoding="utf-8")).get("layout_signature")), passing=times)
    for one in files[1:]:
        print("\n".join(facts(the_day, one)))
