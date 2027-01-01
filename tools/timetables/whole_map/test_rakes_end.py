"""python test_rakes_end.py : rakes_end.py on a railway of four stations. Y has a yard that opens only on its far side; W has none."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rakes_end

UNIT = {"change_ends": True, "length": 100.0}
ROAD = {"face": True, "lo": 0, "hi": 300, "phi": 300, "plo": 0}


def model(sides=("1", "-1"), berths=1, far=20000.0):
    """W - V - Y in a row, metres `far` from W to V; the yard at Y is reached from Y_P1 entered in these directions."""
    way = {"Y_P1": [{"at": f"Y_YARD_{n}", "metres": 200.0, "room": 150.0, "stock": "any"} for n in range(berths)]}
    names = ("W", "V", "Y")
    return {"stations": [{"code": c, "roads": [f"{c}_P1", f"{c}_P2"], "ends": {"1": [f"{c}_P1"], "-1": [f"{c}_P1"]}, "yard": {"end": {d: way if c == "Y" and d in sides else {} for d in ("1", "-1")}, "start": {}}} for c in names],
            "graph": [[[1, far]], [[0, far], [2, 5000.0]], [[1, 5000.0]]], "roads": {f"{c}_P{n}": ROAD for c in names for n in (1, 2)}, "fleet": {"unit|fixed|110": UNIT},
            "links": {"W_P1|1": [["V_P1", 1, []]], "V_P1|1": [["Y_P1", 1, []]], "Y_P1|-1": [["V_P1", -1, []]], "V_P1|-1": [["W_P1", -1, []]]}}


def look(m, *trains):
    """Trains (key, road, time of the end, next train)."""
    pack = [{"id": k, "stock": "unit", "rake": "fixed", "speed_limit_kmh": 110, "stops": [{"boundary": "entry"}, {"block": r, "direction": 1}], **({"forms": n} if n else {})} for k, r, t, n in trains]
    return rakes_end.ending(m, pack, {k: {"id": k, "stands": [[0, r, t, t]]} for k, r, t, n in trains})


bad = 0
def ok(name, good, got=""):
    global bad
    bad += not good; print(("ok    " if good else "FAIL  ") + name, "" if good else got)


f, n, _ = look(model(), ("A", "W_P1", 36000, None)); ok("a rake finds the yard of the next station but one", not f and not n, f)
f, *_ = look(model(sides=()), ("A", "W_P1", 36000, None)); ok("a yard no track leads to from there does not count", len(f) == 1 and "that it gets to" in f[0], f)
f, *_ = look(model(far=120000.0), ("A", "W_P1", 36000, None)); ok("nor one farther than the game sends a rake", len(f) == 1, f)
f, *_ = look(model(sides=()), ("A", "W_P1", 36000, "B")); ok("a rake with a next train needs none", not f, f)
f, *_ = look(model(), ("A", "W_P1", 36000, None), ("B", "W_P1", 36900, None)); ok("two rakes a quarter of an hour apart do not fit one yard road", len(f) == 1 and f[0].startswith("B ") and "taken" in f[0], f)
f, *_ = look(model(berths=2), ("A", "W_P1", 36000, None), ("B", "W_P1", 36900, None)); ok("but two", not f, f)
f, n, _ = look(model(), ("A", "W_P2", 36000, None)); ok("a road where the game lets no train end is named", len(n) == 1, n)
f, n, _ = look(model(), ("A", "W_P2", 36000, None), ("B", "W_P1", 36060, "C")); ok("and is a fault while the right ones are booked", any("booked then" in x for x in f), (f, n))
print("%d FAILED" % bad if bad else "ALL PASSED"); sys.exit(bad > 0)
