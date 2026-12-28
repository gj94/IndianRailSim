"""Counts what looks wrong in the course of the roads near the line, worst first (docs/road-shifts.md).

  <python with shapely and scipy> tools/maps/survey_roads.py [--map] [--file=<road-shifts.json>] [--list=12]

--map counts on the map's own lines, without assets/models/scenery/road-shifts.json."""
import argparse
from collections import Counter, defaultdict
import json
import math

import numpy as np

import shifted_roads
from road_course import CORRIDOR, kind, rank, through_pairs
from road_shifts import (COAST, DINDIGUL, Net, raised, is_road, ROOT, WIDTHS, DEFAULT_WIDTH, LineString, Point, STRtree, box, tile_paths)

LEAST = {0: 60, 1: 45, 2: 30, 3: 25, 4: 15}     # the radius of the middle line a bend of this class has at least, metres
LEAST_LANE = 6


def read(context, table):
    rails = [LineString([(a[0], a[2]), (b[0], b[2])]) for r in context["rails"]
             for a, b in zip(r["points"], r["points"][1:]) if math.hypot(b[0]-a[0], b[2]-a[2]) > .001]
    tree, roads = STRtree(rails), []
    for source in (COAST, DINDIGUL):
        for path in tile_paths(source):
            tx, tz = map(int, path.stem.split("_"))
            if not len(tree.query(box(tx*512-CORRIDOR, tz*512-CORRIDOR, (tx+1)*512+CORRIDOR, (tz+1)*512+CORRIDOR))):
                continue
            features = json.loads(path.read_text(encoding="utf8")).get("features", [])
            for f in shifted_roads.apply((tx, tz), features, table):
                tags = f.get("tags", {})
                if f["kind"] != "road" or kind(tags) in ("proposed", "construction", "steps") or tags.get("tunnel", "no") != "no":
                    continue
                for points in shifted_roads.pieces(f["geometry"]):
                    line = [(tx*512+p[0], tz*512+p[1]) for p in points]
                    if len(line) > 1 and LineString(line).length > .01 and len(tree.query(LineString(line), predicate="dwithin", distance=220)):
                        roads.append(dict(tile=(tx, tz), id=f["id"], nth=0, part=0, tags=tags, line=line,
                                          half=WIDTHS.get(kind(tags), DEFAULT_WIDTH)*.5))
    return roads, rails, tree


def survey(roads, rails, tree, sites):
    net = Net(roads, step=1e9)
    pairs = through_pairs(net)
    at = np.array(net.at)
    rows = defaultdict(list)
    best = {n: min((net.roads[i]["tags"] for i in used), key=rank) for n, used in net.uses.items()}
    def walk(a, b, far):
        s, out = math.dist(at[a], at[b]), [b]
        while s < far:
            on = [y if x == a else x for x, y in pairs.get(b, []) if a in (x, y)]
            if not on or on[0] in out:
                break
            a, b = b, on[0]
            s += math.dist(at[a], at[b])
            out.append(b)
        return out
    for n, own in pairs.items():
        near = len(tree.query(Point(at[n]), predicate="dwithin", distance=220)) > 0
        if not near:
            continue
        for a, b in own:
            u, v = at[n]-at[a], at[b]-at[n]
            la, lb = math.hypot(*u), math.hypot(*v)
            if la < .05 or lb < .05:
                continue
            turn = math.degrees(math.atan2(u[0]*v[1]-u[1]*v[0], u@v))
            tags = best[n]
            wide = rank(tags) <= 3
            if abs(turn) > (12 if wide else 25):
                rows["corner, wide road" if wide else "corner, lane"].append((abs(turn), n))
            # The bend over a car's length or two against what this class of road has.
            back, on = walk(n, a, 6), walk(n, b, 6)
            total = turn
            for path in (back, on):
                chain = [n]+path
                for x, y, z in zip(chain, chain[1:], chain[2:]):
                    p, q = at[y]-at[x], at[z]-at[y]
                    w = math.degrees(math.atan2(p[0]*q[1]-p[1]*q[0], p@q))
                    total += w if path is on else -w
            radius = 12/max(1e-6, math.radians(abs(total)))
            if radius < LEAST.get(rank(tags), LEAST_LANE) and abs(total) > 20:
                rows["bend too tight, wide road" if wide else "bend too tight, lane"].append((abs(total), n))
            m = b
            for x, y in pairs.get(m, []):
                if n in (x, y) and lb < 9:
                    w = at[y if x == n else x]-at[m]
                    other = math.degrees(math.atan2(v[0]*w[1]-v[1]*w[0], v@w))
                    if turn*other < 0 and min(abs(turn), abs(other)) > 14:
                        rows["zigzag"].append((min(abs(turn), abs(other)), n))
        paired = {m for q in own for m in q}
        if own and len(net.links[n]) > 2:
            for m in net.links[n]:
                if m in paired:
                    continue
                i = next(i for i in net.uses[n] if i in net.uses[m])
                if raised(net.roads[i]["tags"]) or kind(net.roads[i]["tags"]).endswith("_link") or not is_road(net.roads[i]["tags"]):
                    continue
                end = at[walk(n, m, 8)[-1]]
                v, angle = end-at[n], 0
                for q in own:       # where two roads cross, the one it meets more squarely
                    t = at[q[1]]-at[q[0]]
                    size = math.hypot(*t)*math.hypot(*v)
                    if size > .01:
                        angle = max(angle, math.degrees(math.acos(min(1, abs(t@v)/size))))
                if angle:
                    if angle < 45:
                        rows["street joins at under 45 degrees"].append((90-angle, n))
    # Over the tracks: the angle, and how far the road leaves a straight line within 10 m of the outer rails.
    lines = STRtree([LineString(r["line"]) for r in roads])
    for site in sites:
        p, road = Point(site["point"][0], site["point"][2]), np.array(site["road"])
        near = [int(i) for i in lines.query(p, predicate="dwithin", distance=8) if is_road(roads[int(i)]["tags"]) and not raised(roads[int(i)]["tags"])]
        if not near:
            rows["crossing with no road"].append((1, (p.x, p.y)))
            continue
        track = np.array(site["track"])
        angle, bent = 90, 0
        reach = site["span"]/2+10
        for i in near:
            pts = roads[i]["line"]
            for a, b in zip(pts, pts[1:]):
                v = np.array(b)-np.array(a)
                size = math.hypot(*v)
                if size < .5 or LineString([a, b]).distance(p) > reach or abs(v@road)/size < .6:
                    continue
                x = math.degrees(math.acos(min(1, abs(v@track)/size/math.hypot(*track))))
                if LineString([a, b]).distance(p) < 1.5:
                    angle = min(angle, x)
                bent = max(bent, math.degrees(math.acos(min(1, abs(v@road)/size))))
        if angle < 45:
            rows["crossing under 45 degrees"].append((90-angle, (p.x, p.y)))
        if bent > 8:
            rows["road bends on the crossing or within 10 m"].append((bent, (p.x, p.y)))
    # Over the line on a mapped bridge.
    seen = []
    for n, own in pairs.items():
        if not own or not any(raised(roads[i]["tags"]) for i in net.uses[n]):
            continue
        if not len(tree.query(Point(at[n]), predicate="dwithin", distance=25)):
            continue
        for a, b in own:
            # Between the direction of the 12 m before and that of the 12 m after.
            u, v = at[n]-at[walk(n, a, 12)[-1]], at[walk(n, b, 12)[-1]]-at[n]
            turn = abs(math.degrees(math.atan2(u[0]*v[1]-u[1]*v[0], u@v)))
            if turn > 10:
                rows["bend on a deck within 25 m of a track"].append((turn, n))
    # On the ballast.
    length = 0
    for r in roads:
        if raised(r["tags"]):
            continue
        for a, b in zip(r["line"], r["line"][1:]):
            v, size = (b[0]-a[0], b[1]-a[1]), math.dist(a, b)
            if size < .01:
                continue
            line = LineString([a, b])
            for k in tree.query(line, predicate="dwithin", distance=r["half"]+4.0):
                (x, y), (z, w) = rails[int(k)].coords
                if abs(v[0]*(z-x)+v[1]*(w-y)) > .9*size*rails[int(k)].length:
                    length += size
                    rows["road on the ballast"].append((size, a))
                    break
    # A curve drawn with many points is one bend, not many.
    for name in ("bend on a deck within 25 m of a track", "bend too tight, wide road", "bend too tight, lane"):
        kept = []
        for turn, n in sorted(rows[name], reverse=True):
            if all(math.dist(at[n], at[m]) > 40 for _, m in kept):
                kept.append((turn, n))
        rows[name] = kept
    rows["road on the ballast"].insert(0, (length, "metres in all"))
    return rows, at


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--context", default=ROOT/".local/scenery-context.json")
    parser.add_argument("--map", action="store_true")
    parser.add_argument("--file")
    parser.add_argument("--list", type=int, default=8)
    parser.add_argument("--json")
    parser.add_argument("--report", help="road_course.py's report: how the crossings were turned")
    args = parser.parse_args()
    table = {} if args.map else (json.load(open(args.file, encoding="utf8"))["tiles"] if args.file else None)
    roads, rails, tree = read(json.load(open(args.context, encoding="utf8")), table)
    sites = json.load(open(ROOT/"data/terrain/level_crossings.json", encoding="utf8"))["crossings"]
    if args.report:
        turned = json.load(open(args.report, encoding="utf8"))["crossings"]
        for site in sites:
            site["road"] = turned.get(site["id"], [site["road"]])[0]
    rows, at = survey(roads, rails, tree, sites)
    print(f"{len(roads)} road pieces")
    where = lambda n: tuple(round(float(v)) for v in (at[n] if isinstance(n, (int, np.integer)) else n)) if not isinstance(n, str) else n
    for name, found in sorted(rows.items()):
        found.sort(key=lambda r: -r[0])
        print(f"{name}: {len(found)}; " + ", ".join(f"{v:.0f}@{where(n)}" for v, n in found[:args.list]))
    if args.json:
        json.dump({k: [[round(float(v), 1), where(n)] for v, n in f] for k, f in rows.items()}, open(args.json, "w"))
