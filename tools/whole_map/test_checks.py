"""Do the checks see what they are for? Each test spoils a good day in one way and asks for that finding.
  py -I tools/whole_map/test_checks.py            (seconds, no Godot)
Every case is first asked of the day unspoilt, so a check that always cries out fails too."""
import collections
import copy
import json
import os
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import day_pieces  # noqa: E402
import disturbed_days  # noqa: E402
import run_watch  # noqa: E402
import undone  # noqa: E402
import made_of  # noqa: E402
import trial_board  # noqa: E402
from day_model import ROOT, Day, railway_for  # noqa: E402
from day_quality import FEWEST, KINDS, Quality  # noqa: E402

def of_the_old_day(*path):
    """A file of the timetables of December 2026 out of git: it stays what it was, whatever day is shipped now."""
    kept = os.path.join(OLD_FILES.name, path[-1])
    if not os.path.exists(kept):
        told = subprocess.run(["git", "-C", ROOT, "show", "a7d0d330:" + "/".join(path)], capture_output=True, check=True)
        open(kept, "wb").write(told.stdout)
    return kept


OLD_FILES = tempfile.TemporaryDirectory()
OLD_PACK = ("art", "timetables", "kerala-round-the-clock.json")
OLD_AUDITS = ("data", "timetables", "round_the_clock")
# The good day the tests spoil: the 550 trains that were the candidate then.
PACK = of_the_old_day("art", "timetables", "kerala-extension-candidate.json")
GOOD = json.load(open(PACK, encoding="utf-8"))
RAILWAY = railway_for(GOOD["layout_signature"])


def day_of(pack):
    f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8")
    json.dump(pack, f)
    f.close()
    try:
        return Day(f.name, RAILWAY)
    finally:
        os.unlink(f.name)


BASE = Quality(day_of(GOOD))


def texts(q, check, train):
    return [f.text for f in q.found[check] if train in f.trains]


def spoilt(check, train, spoil):
    """The finding is there after `spoil`, and was not before."""
    before = texts(BASE, check, train)
    pack = copy.deepcopy(GOOD)
    spoil({s["id"]: s for s in pack["services"]}, pack)
    after = [t for t in texts(Quality(day_of(pack)), check, train) if t not in before]
    assert after, f"{check} says nothing of {train} (before: {before[:2]})"
    return after[0]


def longer(row, i, minutes):
    row["stops"][i]["dwell_minutes"] += minutes
    for stop in row["stops"][i + 1:]:
        stop["minutes_from_origin"] += minutes


def small_call(sid):
    s = BASE.day.by_id[sid]
    return next((i for i in range(2, len(s.stops) - 1) if not RAILWAY.major(s.code(i)) and s.stops[i]["dwell_minutes"] <= 1), None)


def quiet_local():
    return next(s for s in BASE.day.services if s.cls == "L" and len(s.stops) > 12 and small_call(s.id) and s.id not in {t for c in ("small_halts", "no_reason") for f in BASE.found[c] for t in f.trains})


def test_long_stand_at_a_small_station():
    sid = quiet_local().id
    return spoilt("small_halts", sid, lambda by, p: longer(by[sid], small_call(sid), 23))


def test_two_trains_met_on_single_line():
    # A train of a single line started so that it meets the one it crosses half a station early.
    for (sid, i), rows in sorted(BASE.meets.items()):
        s = BASE.day.by_id[sid]
        if i < 1 or i >= len(s.stops) - 2 or s.stops[i]["dwell_minutes"] < 6:
            continue

        def spoil(by, p):
            stop = by[sid]["stops"][i]
            stop["dwell_minutes"] -= 5
            for x in by[sid]["stops"][i + 1:]:
                x["minutes_from_origin"] -= 5
        try:
            return spoilt("single_line", sid, spoil)
        except AssertionError:
            continue
    raise AssertionError("no crossing could be spoilt")


def test_a_name_that_does_not_fit():
    s = next(s for s in BASE.day.services if s.cls == "M" and not any(s.ends_off()) and s.id not in {t for f in BASE.found["names"] for t in f.trains})
    other = next(st["name"] for st in RAILWAY.stations.values() if st["code"] not in (s.code(0), s.code(len(s.stops) - 1)) and st["kind"] == "major")
    return spoilt("names", s.id, lambda by, p: by[s.id]["journey"].update(destination=other))


def test_an_express_cut_short():
    s = next(s for s in BASE.day.services if s.cls == "S" and not s.portal(0) and s.km > 300)

    def spoil(by, p):
        k = next(i for i in range(1, len(s.stops)) if RAILWAY.major(s.code(i)))
        by[s.id]["stops"] = by[s.id]["stops"][:k + 1]
    return spoilt("short_expresses", s.id, spoil)


def test_more_trains_than_roads():
    code = next(c for c in RAILWAY.order if len(RAILWAY.stations[c]["roads"]) == 2 and len(BASE.day.at_station[c]) > 60 and RAILWAY.kind(c) == "wayside")
    here = [(s, v.stop) for s, k in BASE.day.at_station[code] for v in [s.visits[k]] if v.stop is not None and 0 < v.stop < len(s.stops) - 1 and v.way_in == 1][:3]

    def spoil(by, p):
        at = here[0][0].arr(here[0][1])
        for s, i in here:
            longer(by[s.id], i, 12)
            t = (at - (s.arr(i) - s.start)) % 1440
            by[s.id]["departure"] = f"{int(t // 60):02d}:{int(t % 60):02d}"
            by[s.id]["day"] = 1
    before = len(BASE.found["no_road"])
    pack = copy.deepcopy(GOOD)
    spoil({s["id"]: s for s in pack["services"]}, pack)
    got = [f.text for f in Quality(day_of(pack)).found["no_road"] if RAILWAY.name(code) in f.text]
    assert got and not [f for f in BASE.found["no_road"] if RAILWAY.name(code) in f.text], before
    return got[0]


def test_hours_with_nothing():
    q = BASE
    row = max((x for x in q.stretch_rows if x["links"] > 3), key=lambda x: x["trains"])
    chain = RAILWAY.stretches[row["stretch"]]
    a, b = (chain[1], chain[2]) if row["way"] == 1 else (chain[2], chain[1])
    gone = {x[2].id for x in q.day.on_link[(a, b)] if 600 < x[0] < 800}
    pack = copy.deepcopy(GOOD)
    pack["services"] = [s for s in pack["services"] if s["id"] not in gone]
    got = [f.text for f in Quality(day_of(pack)).found["empty_hours"] if f.text.startswith(row["name"])]
    assert len(got) > len([f for f in q.found["empty_hours"] if f.text.startswith(row["name"])]), row["name"]
    return got[0]


def test_a_stock_that_never_comes_back():
    ends = [s for s in BASE.day.services if s.cls == "V" and not s.portal(len(s.stops) - 1)]
    code = ends[0].code(len(ends[0].stops) - 1)
    gone = {s.id for s in ends if s.code(len(s.stops) - 1) == code}
    pack = copy.deepcopy(GOOD)
    pack["services"] = [s for s in pack["services"] if s["id"] not in gone]
    got = [f.text for f in Quality(day_of(pack)).found["balance"] if RAILWAY.name(code) in f.text and "Vande" in f.text]
    assert got and not [f for f in BASE.found["balance"] if RAILWAY.name(code) in f.text and "Vande" in f.text]
    return got[0]


def test_a_kind_of_train_with_too_few():
    pack = copy.deepcopy(GOOD)
    kind = next(k for k in KINDS if sum(s["stock"] == k for s in pack["services"]) > FEWEST)
    left = [s for s in pack["services"] if s["stock"] == kind][FEWEST - 1:]
    for s in left:
        s["stock"] = next(k for k in KINDS if k != kind)
    q = Quality(day_of(pack))
    assert any(f.text.startswith(kind + ":") for f in q.found["few_of_kind"]) and q.verdict("few_of_kind") == "fail"
    assert not any(f.text.startswith(kind + ":") for f in BASE.found["few_of_kind"])


def test_a_rake_of_last_night_serves_the_morning():
    # At a station without a depot every end is moved to a little after midnight and every start to later: none of
    # the starts needs a rake that stood there; the other way round all of them do.
    code = next(c for c in RAILWAY.order if RAILWAY.major(c) and not RAILWAY.stations[c]["depot"] and sum(s.cls != "L" and s.code(0) == c and not s.portal(0) for s in BASE.day.services) >= 2)
    n = {}
    for case, ends, starts in (("ends first", 1445, 300), ("starts first", 1740, 5)):
        pack = copy.deepcopy(GOOD)
        for row in pack["services"]:
            s = BASE.day.by_id[row["id"]]
            last = len(s.stops) - 1
            come, go = s.code(last) == code and not s.portal(last), s.code(0) == code and not s.portal(0)
            if come and not go:
                t = ends - (s.end - s.start)
                row["departure"], row["day"] = f"{int(t % 1440 // 60):02d}:{int(t % 60):02d}", 1 + int(t // 1440)
            elif go:
                row["departure"], row["day"] = f"{starts // 60:02d}:{starts % 60:02d}", 1
        n[case] = [f.text for f in Quality(day_of(pack)).found["bare_starts"] if f.text.startswith(RAILWAY.name(code))]
    assert n["starts first"] and (not n["ends first"] or len(n["ends first"][0]) < len(n["starts first"][0])), n
    return n["starts first"][0]


def test_all_the_overtakes_found_are_booked():
    booked = {(s.code(i), p, s.id) for s in BASE.day.services for i, stop in enumerate(s.stops) for p in stop.get("passers", [])}
    found = {(c, a.id, b.id) for _, c, a, b in BASE.day.overtakes}
    assert len(found) > 400 and found <= booked, sorted(found - booked)[:5]
    return f"{len(found)} of {len(booked)}"


def passing_file(rows):
    f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8")
    json.dump(rows, f)
    f.close()
    return f.name


def test_the_planners_passing_times_are_used():
    pack = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8")
    json.dump(GOOD, pack)
    pack.close()
    rows = {s.id: [[v.code, v.arr * 60, v.dep * 60] for v in s.visits] for s in BASE.day.services}
    s = next(s for s in BASE.day.services if s.cls == "S" and sum(v.stop is None for v in s.visits) > 10)
    k = next(i for i in range(3, len(s.visits)) if s.visits[i].stop is None and s.visits[i - 1].stop is None)
    rows[s.id][k][1] += 20
    rows[s.id][k][2] += 20
    good, other = passing_file(rows), passing_file({i: [[c, a + 60, d + 60] for c, a, d in x] for i, x in rows.items()})
    try:
        day, wrong = Day(pack.name, RAILWAY, good), Day(pack.name, RAILWAY, other)
    finally:
        for x in (pack.name, good, other):
            os.unlink(x)
    assert abs((day.by_id[s.id].visits[k].arr - s.visits[k].arr) * 60 - 20) < .1 and not day.by_id[s.id].visits[k].guess
    assert wrong.passing.startswith("NOT USED") and wrong.by_id[s.id].visits[k].guess and s.visits[k].guess
    q = Quality(day)
    assert not [f for f in q.found["tight_meets"] if f.guess] and [f for f in BASE.found["tight_meets"] if f.guess]
    assert q.verdict("tight_meets") == "fail" and BASE.verdict("tight_meets") == "pass"
    return day.passing


def test_a_piece_keeps_the_times():
    day = BASE.day
    pack, begins = day_pieces.cut(day, 720, 900, 60)
    moved = 0
    for row in pack["services"]:
        s, k = day.by_id[row["id"]], begins[row["id"]]
        start = day_pieces_start(row)
        for i, stop in enumerate(row["stops"]):
            if k and i == 0:
                assert start >= 660 - .01
                moved += 1
                continue
            j = i + (k - 1 if k else 0)
            assert stop["block"] == s.stops[j]["block"] and abs(start + stop["minutes_from_origin"] - s.arr(j)) < .02, (row["id"], i)
    running = {s.id for s in day.running(720)}
    assert moved > 50 and len(running - {r["id"] for r in pack["services"]}) <= 6, running - {r["id"] for r in pack["services"]}
    return f"{moved} trains put on the way"


def day_pieces_start(row):
    h, m, *s = row["departure"].split(":")
    return (int(row["day"]) - 1) * 1440 + int(h) * 60 + int(m) + (int(s[0]) / 60 if s else 0)


def test_a_wait_at_a_signal_counts_by_the_station_ahead():
    day = Day(of_the_old_day(*OLD_PACK), RAILWAY)
    run = trial_board.Run(day, of_the_old_day(*OLD_AUDITS, "audit.json"))

    def at(train, call, block):
        return run.place({"id": train, "call": call, "station": block})[:2]
    # Looked up by hand in the audit: before Shoranur on the line, at its cabin, before a small station, in a loop.
    assert at("M083", 7, "KRKD_SRR_D2") == ("SRR", True) and at("S044", 2, "SRRA") == ("SRR", True)
    assert at("L226", 2, "PNQ_AMLR_M0_C0") == ("PNQ", True) and at("M037", 18, "PUPR") == ("PUPR", False)
    assert at("S022", 3, "PNQ_TCR_D0") == ("TCR", True) and at("M024", 5, "SRRA_MNUR_U0") != ("MNUR", True)  # it comes from there
    assert at("L064", 0, "SRR_DEPOT_LU_ROAD2") == ("SRR", False)
    # A block of the line cut to the station behind, because the next one begins with P (M124 before Punkunnam): by its signal.
    cut = next(w for w in json.load(open(run.path, encoding="utf-8"))["signal_waits"] if w["id"] == "M124" and w["signal_id"] == "MGK_PNQ_D4-A")
    assert cut["station"] == "MGK" and cut["seconds"] > 200 and run.place(cut)[:2] == ("PNQ", True)
    run.passages = {"M124": [["MGK_P1", 0, 600]]}
    assert run.place(cut)[:2] == ("MGK", False)                        # it did stand there so long
    run.passages = {}
    for station in ("CBE", "CBE_PORTAL_U"):                            # before the border station, not the one behind it
        assert run.place({"id": "S018", "call": 0, "station": station, "signal_id": "CBE_PORTAL_U-E", "seconds": 98})[:2] == ("CBE", True)
    assert not run.major[0][0] > 30 and run.small[0][1] == "L025"
    return f"{len(run.signals)} waits at signals, the longest {run.signals[0][0]:.1f} min"


def test_rakes_left_on_a_road_are_named_and_no_pass():
    day = Day(of_the_old_day(*OLD_PACK), RAILWAY)
    with tempfile.TemporaryDirectory() as top:
        def told(stabled, arrived, ok=False):
            d = json.load(open(of_the_old_day(*OLD_AUDITS, "audit.json"), encoding="utf-8"))
            d["audit"].update(ok=ok, report="Traffic did not finish within two hours of the last booked arrival: M124 at VM_P8. Check occupied platforms.")
            d["services"]["M124"].update(stabled=stabled, **({} if arrived else {"actual_arrivals": [-1.0] * len(d["services"]["M124"]["actual_arrivals"])}))
            json.dump(d, open(os.path.join(top, "audit.json"), "w", encoding="utf-8"))
            return trial_board.Run(day, os.path.join(top, "audit.json"))
        run = told(False, True)
        assert [x[:2] for x in run.standing] == [("M124", "VM_P8")] and not run.missing and any("ok=false" in x for x in run.faults())
        run = told(False, False)
        assert not run.standing and run.missing == ["M124"] and any("did not finish" in x for x in run.faults())   # a train without an end is no standing rake
        assert not told(True, True, True).standing
    return "one rake named, one train without an end"


def test_runs_of_different_makes_are_not_put_in_one_column():
    import contextlib
    import io
    import shutil
    pack = of_the_old_day(*OLD_PACK)
    top = tempfile.mkdtemp()
    said = {}
    try:
        for name in ("calm", "usual"):
            os.mkdir(os.path.join(top, name))
            shutil.copy(of_the_old_day(*OLD_AUDITS, "audit.json" if name == "calm" else "disturbed-audit.json"), os.path.join(top, name, "audit.json"))
            made_of.write(os.path.join(top, name), pack)
        for case in ("same", "other"):
            if case == "other":
                file = os.path.join(top, "usual", "made_of.json")
                made = json.load(open(file, encoding="utf-8"))
                made["dispatcher"]["content"] = "another"
                json.dump(made, open(file, "w", encoding="utf-8"))
            text, before = io.StringIO(), sys.argv
            sys.argv = ["trial_board.py", f"P:{pack}={top}/calm,{top}/usual"]
            text.reconfigure = lambda **_: None
            with contextlib.redirect_stdout(text):
                code = trial_board.main()
            sys.argv = before
            said[case] = (code, text.getvalue())
        json.dump({"cells": {"Most trains running": "seven"}, "under": "Why seven."}, open(os.path.join(top, "calm", "note.json"), "w"))
        text, before = io.StringIO(), sys.argv
        sys.argv = ["trial_board.py", f"P:{pack}={top}/calm", "--owner"]
        text.reconfigure = lambda **_: None
        with contextlib.redirect_stdout(text):
            trial_board.main()
        sys.argv = before
        said["owner"] = text.getvalue()
    finally:
        shutil.rmtree(top)
    assert said["same"][0] == 0 and "Made of: dispatcher" in said["same"][1]
    assert said["other"][0] == 1 and "not of one dispatcher" in said["other"][1] and "Trains (" not in said["other"][1]
    owner = said["owner"]       # a gap told beside the run is in the cell and under the table, and so are the makes
    assert "at once | seven * |" in owner and "* Why seven." in owner and "Made of" not in owner and owner.index("dispatcher ") > owner.index("| Trains (")
    return said["other"][1].strip()[:150]


def test_day_minutes_under_a_night_limit():
    pack = os.path.join(ROOT, "art", "timetables", "kerala-whole-map.json")
    day = Day(pack)
    r = day.railway
    a, b = next(iter(r.timed)).split(">")
    day_, night = r.least(a, b, 12 * 60), r.least(a, b, 23 * 60)
    assert night > day_ + 2 and r.least(a, b, 30 * 60 - 1) == night and r.least("no", "where", 60) is None
    # The same run, by day in order and by night not; and long enough, in order by night too.
    s = next(s for s in day.services if any(x.code == a and y.code == b for x, y in zip(s.visits, s.visits[1:])))
    x, y = next((x, y) for x, y in zip(s.visits, s.visits[1:]) if x.code == a and y.code == b)
    s.visits, day.services = [x, y], [s]
    x.guess = y.guess = False
    q = Quality.__new__(Quality)
    said = []
    for at, minutes in ((12 * 60, day_), (23 * 60, day_), (23 * 60, night)):
        q.day, q.r, q.found = day, r, {"clock_limit": []}
        x.dep, y.arr = at, at + minutes
        q.clock_limits()
        said.append(len(q.found["clock_limit"]))
    assert said == [0, 1, 0], said
    return f"{r.name(a)} to {r.name(b)}: {day_:.0f} min by day, {night:.0f} by night"


def as_planned(day):
    """The audit of a run that keeps to the plan to the second."""
    return {"audit": {}, "station_waits": [], "services": {s.id: {"actual_departures": [s.dep(0) * 60]} for s in day.services},
            "passages": {s.id: [[v.road or v.code, v.arr * 60 - 5, v.dep * 60 + 5] for v in s.visits if (v.road or v.code) in day.railway.at] for s in day.services}}


def test_what_was_not_carried_out_and_why():
    day = Day(os.path.join(ROOT, "art", "timetables", "kerala-whole-map.json"))
    q = Quality(day)
    u = undone.Undone(day, as_planned(day), q)
    how = {k: collections.Counter(r[4] for r in rows) for k, rows in u.rows.items()}
    assert all(c["as booked"] > .97 * sum(c.values()) for c in how.values()), how
    assert not u.starts(as_planned(day))
    # One slower train an hour late at every place: none of its overtakes there, and it is the one to blame.
    count = collections.Counter(r[3] for r in u.rows["overtake"] if r[4] == "as booked")
    slow = count.most_common(1)[0][0]
    a = as_planned(day)
    a["passages"][slow] = [[r, x + 3600, y + 3600] for r, x, y in a["passages"][slow]]
    rows = [r for r in undone.Undone(day, a, q).rows["overtake"] if r[3] == slow]
    assert rows and all(r[4] != "as booked" and "slower late" in r[5] for r in rows), rows
    # A start twenty minutes late while a train booked elsewhere stands on its road.
    s = next(s for s in day.services if not s.portal(0) and s.visits[0].road and s.dep(0) > 600)
    other = next(o for o in day.services if o is not s and any(v.code == s.visits[0].code and v.road != s.visits[0].road for v in o.visits))
    a = as_planned(day)
    a["services"][s.id]["actual_departures"][0] += 1200
    a["passages"][other.id].append([s.visits[0].road, s.dep(0) * 60, s.dep(0) * 60 + 900])
    late = undone.Undone(day, a, q).starts(a)
    assert [(x[1], x[5]) for x in late] == [(s.id, "its road was given to a train booked on another")], late
    return f"{sum(how['overtake'].values())} overtakes, {sum(how['meeting'].values())} meetings; {slow} an hour late loses {len(rows)}"


def test_the_watch_sees_a_lock_up_and_no_queue():
    def row(i, road, wait, by):
        return {"id": i, "road": road, "wait": wait, "reason": f"Single line locked by Some Express ({by})"}
    near = {"AA": ["BB"], "BB": ["AA"]}
    locked = [row("M1", "AA_P1", 700, "M3"), row("M2", "AA_P2", 700, "M3"), row("M3", "BB_P1", 650, "M1"), row("M4", "BB_P2", 650, "M2")]
    assert run_watch.rings(locked) == {frozenset(("M1", "M3"))} and list(run_watch.crowds(locked, near)) == [frozenset(("M1", "M2", "M3", "M4"))]
    queue = [row("M1", "AA_P1", 700, "M3"), row("M2", "AA_P2", 700, "M1"), row("M3", "BB_P1", 100, "M1")]
    assert not run_watch.rings(queue) and not run_watch.crowds(queue, near)
    return "a circle and four standing are told, a queue is not"


def test_the_knot_brings_four_trains_together():
    day = Day(os.path.join(ROOT, "art", "timetables", "kerala-whole-map.json"))
    made = disturbed_days.make(day, "knot")
    late = {h["train"]: h for h in made["holds"]}
    assert len(late) == len(made["holds"]) >= 6 and all(1 <= h["minutes"] <= 30 for h in late.values())
    groups, places = {tuple(h["for"]) for h in late.values()}, disturbed_days.risky_meets(day)
    for four in groups:
        _, a, b, rows = next(x for x in places if tuple(y[1] for y in x[3]) == four)
        come = [t + (late[i]["minutes"] if i in late else 0) for t, i, _ in rows]
        assert max(come) - min(come) < 1.1 and [x[2] for x in rows] == [a, a, b, b], (four, come)
        for t, i, here in rows:                      # held before it gets there, and at a call of its own
            if i in late:
                assert day.by_id[i].dep(late[i]["call"]) <= t + .01
    return f"{len(groups)} places, {len(late)} trains held"


def test_the_disturbed_days_do_not_depend_on_the_plan():
    old = Day(of_the_old_day(*OLD_PACK), RAILWAY)
    a, b = disturbed_days.make(old, "evening"), disturbed_days.make(BASE.day, "evening")
    assert [x["minutes"] for x in a["holds"]] == [x["minutes"] for x in b["holds"]] and len(a["holds"]) == 20
    assert disturbed_days.make(BASE.day, "evening") == b
    assert a["holds"] != disturbed_days.make(old, "usual")["holds"]
    thin = copy.deepcopy(GOOD)
    thin["services"] = thin["services"][::3]
    new = Day(os.path.join(ROOT, "art", "timetables", "kerala-whole-map.json"))       # of a later map
    assert new.right_map and old.right_map and new.railway.signature != old.railway.signature
    where = [[x["between"] for x in disturbed_days.make(d, "slow")["slow"]] for d in (old, BASE.day, day_of(thin), new)]
    assert len(where[0]) == 2 and all(x == where[0] for x in where), where
    kept = json.load(open(disturbed_days.SLOW_DAY, encoding="utf-8"))["slow"]
    laid = [{k: v for k, v in x.items() if k != "why"} for x in disturbed_days.make(new, "slow")["slow"]]
    assert laid == kept, (laid, kept)
    return "twenty holds, the same minutes on both, and the same slow sections, as written down"


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    bad = 0
    for name, test in list(globals().items()):
        if name.startswith("test_"):
            try:
                print(f"ok    {name[5:].replace('_', ' ')}: {test()}"[:220])
            except (AssertionError, StopIteration, KeyError) as e:
                bad += 1
                print(f"FAIL  {name[5:].replace('_', ' ')}: {type(e).__name__} {e}")
    print("FAILED" if bad else "all right", bad or "")
    sys.exit(1 if bad else 0)
