"""Where the rake of every train without a next train (`forms`) goes, before any day is run:
    python rakes_end.py <model.json> <pack.json> <plan.json> [--late=15]
The game counts a train as finished when its rake is in a yard or off the map; a rake that finds no yard keeps the whole day from
being finished, and such a day can be neither recorded nor installed. So each such train must
  - end on a road where the game lets it end (`ends`, or a road with a way into the station's own yard), and
  - have a yard road within REACH that takes its kind and length and is free when it comes, also `--late` minutes early or late.
Yard roads are given out in the order of the day; a rake that ends holds its road until it counts as inside the shed, one that starts
from HOURS_OUT before it leaves. From the plan alone. Ends with 1 if a rake has no place; a road that the game does not take is a fault
only where every road that it does take is booked then, else the game changes the platform by itself, and it is only named."""
import heapq, json, sys

REACH = 100000.0      # metres to a yard, as sim/yard_turn.gd
INSIDE = 600          # seconds until a rake in a yard is inside the shed
UNLOAD = 300          # seconds at the platform before it goes
OUT = 1800            # a rake that starts stands in the yard so long before
DRAWN_UP = 900        # and at its platform so long before
SPEED = 10.0          # metres a second, empty, as sim/yard_turn.gd reckons (600 m a minute)
DAY = 86400


def clock(t):
    return "%02d:%02d" % (t // 3600 % 24, t % 3600 // 60)


def holds(kind, unit, stock):
    of = "hauled" if not unit["change_ends"] else "emu" if stock.split("_")[0] == "emu" else "sets"
    return kind == "any" or of in kind.split("+") or ("units" in kind.split("+") and of != "hauled")


def room(road):
    return max(0, road["hi"] - road["lo"] if road["face"] else road["phi"] - road["plo"])


def berths(station, way, unit, stock, road, dirs):
    """Yard roads that take the unit, from or to that platform road: {yard road: metres}."""
    out, by = {}, (station.get("yard") or {}).get(way, {})
    for d in dirs:
        for u in by.get(str(d), {}).get(road, ()):
            if u["room"] >= unit["length"] - .01 and holds(u["stock"], unit, stock):
                out[u["at"]] = min(u["metres"], out.get(u["at"], 1e9))
    return out


def yards(model, of, road, way, unit, stock, reach=REACH):
    """[(metres, yard road)] that the rake gets to over the tracks from a platform road, entered in direction `way`, the nearest first.
    It may change ends where it stands and, if it can do so by itself, once more on the way."""
    S, best, out = model["stations"], {}, {}
    heap = [(0.0, 0, road, way), (0.0, 0, road, -way)]
    while heap:
        d, changes, r, at = heapq.heappop(heap)
        if best.get((r, at), 9) <= changes:
            continue
        best[(r, at)] = changes
        for y, m in berths(S[of[r]], "end", unit, stock, r, (at,)).items():
            out[y] = min(out.get(y, 1e9), d + m)
        for l in model["links"].get(f"{r}|{at}", ()):
            m = next((g[1] for g in model["graph"][of[r]] if g[0] == of[l[0]]), None)
            if m is not None and d + m <= reach:
                heapq.heappush(heap, (d + m, changes, l[0], l[1]))
        if r != road and changes < 1 and unit["change_ends"] and model["roads"][r]["face"] and room(model["roads"][r]) >= unit["length"]:
            heapq.heappush(heap, (d, changes + 1, r, -at))
    return sorted((m, y) for y, m in out.items() if m <= reach)


def ending(model, pack, plan, late=900):
    S = model["stations"]
    of = {r: i for i, s in enumerate(S) for r in s["roads"]}
    key, used, faults, named, looked = {v["id"]: k for k, v in plan.items()}, {}, [], [], 0
    formed, stands = {s["forms"] for s in pack if s.get("forms")}, {}
    for k, v in plan.items():
        for n, x in enumerate(v["stands"]):       # (a rake that starts is drawn up beforehand)
            stands.setdefault(x[1], []).append((x[2] - (DRAWN_UP if n == 0 and x[2] == x[3] else 0), x[3], k))
    def free(road, a, b):
        return not any(a < y and x < b for x, y in used.get(road, ()))
    moves = []
    for s in pack:
        if s["id"] not in key:
            continue
        unit, st = model["fleet"][f"{s['stock']}|{s['rake']}|{min(s['speed_limit_kmh'], 130)}"] if f"{s['stock']}|{s['rake']}|{min(s['speed_limit_kmh'], 130)}" in model["fleet"] else next(
            v for k, v in model["fleet"].items() if k.startswith(f"{s['stock']}|{s['rake']}|")), plan[key[s["id"]]]["stands"]
        if s["stops"][0].get("boundary") is None and s["id"] not in formed:
            moves.append((st[0][3] - OUT, 0, s, unit, st[0]))
        if s["stops"][-1].get("boundary") is None and not s.get("forms"):
            moves.append((st[-1][2], 1, s, unit, st[-1]))
    for t, ends, s, unit, x in sorted(moves, key=lambda m: (m[0], m[1], m[2]["id"])):
        k, road, here = key[s["id"]], x[1], of[x[1]]
        if not ends:
            for r in berths(S[here], "start", unit, s["stock"], road, (1, -1)):
                if free(r, t, t + OUT):
                    used.setdefault(r, []).append((t, t + OUT)); break
            continue
        looked += 1
        way = int(s["stops"][-1]["direction"])
        good = set(S[here]["ends"].get(str(way)) or S[here]["roads"])
        if unit["change_ends"]:
            good |= {r for r in S[here]["roads"] if berths(S[here], "end", unit, s["stock"], r, (1, -1))}
        good = {r for r in good if model["roads"][r].get("face") and room(model["roads"][r]) >= unit["length"] - .01}
        if road not in good:
            busy = {r: q for r in good for q in stands.get(r, ()) if q[2] != k and any(q[0] + m < t + UNLOAD and t - 60 < q[1] + m for m in (-DAY, 0, DAY))}
            text = f"{k} ends on {road} at {clock(t)}: the game takes {', '.join(sorted(good)) or 'no road'}"
            if len(busy) == len(good):
                faults.append(text + "; booked then: " + ", ".join(f"{r} by {q[2]} {clock(q[0])}-{clock(q[1])}" for r, q in sorted(busy.items())))
            else:
                named.append(text)
        there, by_road = None, yards(model, of, road, way, unit, s["stock"])
        for metres, r in by_road:
            a = t + UNLOAD + metres / SPEED
            if free(r, a - late, a + INSIDE + late):
                there = (r, a); break
        if there:
            used.setdefault(there[0], []).append((there[1], there[1] + INSIDE))
        else:
            faults.append(f"{k} ({s['stock']}, {unit['length']:.0f} m) ends on {road} at {clock(t)}: " + ("every yard road within 100 km is taken then" if by_road else "no yard within 100 km that it gets to takes it") + ", and it has no next train")
    return faults, named, looked


if __name__ == "__main__":
    model, pack, plan = (json.load(open(p, encoding="utf-8")) for p in sys.argv[1:4])
    late = next((int(a[7:]) for a in sys.argv[4:] if a.startswith("--late=")), 15)
    faults, named, looked = ending(model, pack["services"], plan["trains"], late * 60)
    print(f"{looked} rakes without a next train looked at: {len(faults)} at fault, {len(named)} on a road the game will change by itself")
    print("\n".join(["  FAULT " + x for x in faults] + ["  " + x for x in named]))
    sys.exit(1 if faults else 0)
