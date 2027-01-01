"""Rakes that stand on a road between two of their trains (`forms`), and every train that is booked on that road or must use it meanwhile:
    python standing.py <model.json> <pack.json> <plan.json> <passing.json>
From the plan alone and without the planner's own book of who is where: the ways of each train are looked for anew over the links of the railway,
from stand to stand, first with every road free, then without the roads on which a rake stands. A trial of a piece of the day cannot show such a
clash, since it cuts rakes from their next trains. Ends with 1 if there is one."""
import collections, json, sys

EDGE = 60  # seconds a train needs a road before and after its times there


def standing(pack, plan):
    """road -> [(from, until, train that came, train that goes)]"""
    key, rows = {v["id"]: k for k, v in plan.items()}, collections.defaultdict(list)
    for s in pack:
        if s.get("forms") in key:
            a, b = plan[key[s["id"]]]["stands"][-1], plan[key[s["forms"]]]["stands"][0]
            go = b[3] if b[3] >= a[2] else b[3] + 86400
            rows[a[1]].append((a[2], go, key[s["id"]], key[s["forms"]]))
            if a[1] != b[1]:
                rows[a[1]].append((a[2], go, key[s["id"]], "NOT THE SAME ROAD " + b[1]))
    return rows


def ways(model, stops, stands, doors, shut):
    """Whether a way leads over all stops, [(station, arr, dep)], on the booked roads, with shut(road, k) out of use. Else the first stop not reached."""
    at = None
    for k, (code, _a, _d) in enumerate(stops):
        may = [stands[k]] if k in stands else [r for r in model["of"][code] if not shut(r, k)]
        if k in doors:
            may = [r for r in may if r in doors[k]]
        if at is None:
            now = {(r, d) for r in may for d in (1, -1)}
        else:
            now = {(l[0], l[1]) for r, d in at for l in model["links"].get(f"{r}|{d}", ()) if l[0] in may and not any(e in model["road"] and e not in (r, l[0]) and shut(e, k) for e in l[2])}
        if k in stands:
            now |= {(r, -d) for r, d in now}     # it may change ends there
        if not now:
            return k
        at = now
    return None


def clashes(model, pack, plan, passing):
    found, unknown, rows, by = [], [], standing(pack, plan), {s["id"]: s for s in pack}
    reach = {r["road"]: r.get("reach") for p in model["portals"].values() for r in p["roads"].values()}
    for k, v in plan.items():
        s, stops = by[v["id"]], passing[v["id"]]
        # (the plan numbers the stations of a journey; the list of passing times has the same ones in the same order)
        stands = {x[0]: x[1] for x in v["stands"]}
        doors = {i % len(stops): reach[s["stops"][i]["block"]] for i in (0, -1) if reach.get(s["stops"][i]["block"])}
        for i in list(stands):                     # a portal train does not stand at its first or last station
            if i in doors and not any(c["block"] == stands[i] for c in s["stops"]):
                if stands[i] not in doors[i]:
                    found.append(f"{k}: booked on {stands[i]}, where its portal does not lead")
                del stands[i]
        def shut(road, n):
            _c, a, d = stops[n]
            return [r for r in rows.get(road, ()) if k not in r[2:] and any(a + m - EDGE < r[1] and r[0] < d + m + EDGE for m in (-86400, 0, 86400))]
        for n, road in stands.items():
            for r in shut(road, n):
                found.append(f"{k} is booked on {road} at {clock(stops[n][1])}: the rake of {r[2]} stands there {clock(r[0])} - {clock(r[1])} for {r[3]}")
        free = ways(model, stops, stands, doors, lambda r, n: False)
        if free is not None:
            unknown.append(f"{k}: no way found at {stops[free][0]}")
            continue
        n = ways(model, stops, stands, doors, shut)
        if n is not None:
            who = {f"{r[2]} on {x} {clock(r[0])} - {clock(r[1])} for {r[3]}" for m in range(max(0, n - 1), min(len(stops), n + 1)) for x in model["of"][stops[m][0]] for r in shut(x, m)}
            found.append(f"{k} has no way past {stops[n][0]} at {clock(stops[n][1])}: " + "; ".join(sorted(who)))
    return found, unknown, rows


def clock(t):
    return "%02d:%02d" % (t // 3600 % 24, t % 3600 // 60)


def read(model):
    model["of"] = {s["code"]: s["roads"] for s in model["stations"]}
    model["road"] = set(model["roads"])
    return model


if __name__ == "__main__":
    model, pack, plan, passing = (json.load(open(p, encoding="utf-8")) for p in sys.argv[1:5])
    found, unknown, rows = clashes(read(model), pack["services"], plan["trains"], passing)
    many = [r for l in rows.values() for r in l]
    print(f"{len(many)} rakes stand between two trains, {sum(r[1] - r[0] > 3600 for r in many)} of them over an hour; {len(plan['trains'])} trains looked at, {len(unknown)} without a way even on a free railway; {len(found)} clashes")
    print("\n".join("  " + x for x in found + unknown[:20]))
    sys.exit(1 if found or unknown else 0)
