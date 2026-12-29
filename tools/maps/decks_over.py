"""Bridges for the wide roads that must go over the rails though the map has no bridge there (wide_roads.py: over, ramps, station).

    python tools/maps/decks_over.py        -> assets/models/scenery/road-decks.json

A row is one road's deck: its line on the map's road, from 12 m before the first track to 12 m past the last, in a cutting from
bank to bank. shifted_roads.py and game/road_shifts.gd cut the road there and call the piece a bridge; ramps, piers and
parapets then come as for the map's own bridges. Where a ramp has no room (a house in its strip, the next wide road or the
road's end too near) there is no bridge: the road ends on both sides of the line (`ends`). docs/road-shifts.md. Map data (c) OpenStreetMap contributors, ODbL 1.0."""
import json, math, sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import substring
from shapely.strtree import STRtree
import road_surfaces as S
import gates_at_bridges as G
import wide_roads as W
from road_shifts import houses

FILE = W.ROOT/"assets/models/scenery/road-decks.json"
PAST = S.LEVEL_BEYOND  # m from the outer track, square to it, to the deck's end
FARTHEST = 45.0     # m of road beyond the outer track at most
ALONG = 120.0       # and at most this far where it runs beside them
ROOM_BESIDE = 4.0   # m from its edge to that track
YARD = 60.0         # tracks this near each other along the road are under one deck
ROOM = .083         # the steepest ramp: before the next wide road it must be down to HIGH_JOIN
SHED = 20.0         # m2: a hut this small may go for a ramp, a house not
HIGHEST = 12.0      # m from the land to the deck: more than this is no road bridge but a hill
PIER = 3.2          # m a pier keeps from the middle of a track
SPAN = 48.0         # the longest girders between two piers
KINDS = ("over", "ramps", "station")


def reach(line, marks, cut, along=lambda p, q: False):
    """(from, to) in metres along the line for tracks at `marks` [(m, sine of the angle)]. `cut`: whether the land at a place
    is dug for the railway. `along`: whether the road from a place to the next runs along a track: there it could not come down."""
    low, high = min(marks), max(marks)
    out = []
    for (m, sine), way in ((low, -1), (high, 1)):
        k = PAST/max(sine, .4)
        at = lambda s: line.interpolate(min(max(m+way*s, 0.0), line.length))
        while k < FARTHEST and cut(at(k)) or k < ALONG and along(at(k), at(k+4)):
            k += 1.0
        out.append(m+way*k)
    return out[0], out[1]


def chain(first, ways):
    """The road as one line: `first` [points] with the wide roads that go on straight at its ends, and [(way, from, to)]."""
    line, parts = list(first[1]), [(first[0], list(first[1]))]
    for end in (0, 1):
        used, long = {first[0]}, LineString(line).length
        for _ in range(4):
            tip, prev = (line[-1], line[-2]) if end else (line[0], line[1])
            d = (tip[0]-prev[0], tip[1]-prev[1])
            best = None
            for way, pts in ways:
                for own in (pts, pts[::-1]):
                    if way in used and len(used) == 1 and pts == first[1] or math.dist(own[0], tip) > .3 or len(own) < 2 or own == line[-len(own):]:
                        continue
                    e = (own[1][0]-own[0][0], own[1][1]-own[0][1])
                    c = (d[0]*e[0]+d[1]*e[1])/((math.hypot(*d)*math.hypot(*e)) or 1)
                    if c > .7 and (best is None or c > best[0]):
                        best = c, way, own
            if not best or LineString(line).length-long > 400:
                break
            used.add(best[1])
            if end:
                line += best[2][1:]
                parts.append((best[1], best[2]))
            else:
                line = best[2][::-1][:-1]+line
                parts.insert(0, (best[1], best[2][::-1]))
    return line, parts


def ramps(line, ends, lift, tags):
    """[(length of the strip a ramp may take, the shortest it can be)] on both sides; `lift`: m from the land to the deck there."""
    grade = S.GRADES.get(tags.get("highway"), S.GRADE)
    return [(max(0.0, h)/grade, max(0.0, h-S.HIGH_JOIN)/ROOM) for h in lift]


def bare(line, a, b, half, lines, tree):
    """The longest stretch of the road between a and b where no pier can stand: a track lies too near its feet."""
    most = run = 0.0
    for k in range(int(b-a)+1):
        p, q = line.interpolate(a+k), line.interpolate(min(line.length, a+k+1))
        n = math.hypot(q.x-p.x, q.y-p.y) or 1
        d = (-(q.y-p.y)/n*half, (q.x-p.x)/n*half)
        run = run+1 if len(tree.query(LineString([(p.x-d[0], p.y-d[1]), (p.x+d[0], p.y+d[1])]), predicate="dwithin", distance=PIER)) else 0.0
        most = max(most, run)
    return most


def longest(decks):
    """Of two decks on the same piece of road (each of its two crossings gave one) the longer."""
    out = []
    for d in sorted(decks, key=lambda d: -LineString(d["line"]).length):
        middle = LineString(d["line"]).interpolate(.5, normalized=True)
        if not any(o["way"] == d["way"] and LineString(o["line"]).distance(middle) < .5 for o in out):
            out.append(d)
    return [d for d in decks if d in out]


def make(rows, context):
    of, tiles, seg = G.grounds(context), G.Tiles(False), W.rails(context)
    lines = [s[0] for s in seg]
    tree = STRtree(lines)
    tunnels = json.loads(S.TUNNELS.read_text(encoding="utf8"))["tunnels"]
    decks, left = [], []
    gates = W.HERE/"added_gates.json"
    cuttings = [g["at"] for g in json.loads(gates.read_text(encoding="utf8"))["left"] if g["why"] == "in a cutting"] if gates.exists() else []
    homes, full = houses()
    home_tree = STRtree(homes)
    for row in rows:
        # (also where the map has a gate but our land a cutting: added_gates.py)
        kind = "over" if row["rule"] == "gate" and any(math.dist(row["at"], q) < 25 for q in cuttings) else row["rule"]
        if kind not in KINDS:
            continue
        at = Point(row["at"])
        near = [f for f in tiles.near(row["at"], 260) if f[0] == "road" and f[2].get("tunnel", "no") == "no"
                and f[2].get("highway") not in S.FOOT and S.rank(f[2]) <= 4]
        own = min((f for f in near if f[1] == row["way"]), key=lambda f: LineString(f[3]).distance(at), default=None)
        ground = of(row["at"])
        if own is None:
            left.append((row, "no road")); continue
        if S.in_tunnel(ground, at, tunnels):
            left.append((row, "the railway is in a tunnel: the road lies on the hill")); continue
        points, parts = chain((own[1], own[3]), [(f[1], f[3]) for f in near])
        line = LineString(points)
        marks = []
        for i in tree.query(line, predicate="intersects"):
            t = seg[int(i)][0]
            c = t.intersection(line).representative_point()
            m = line.project(c)
            a, b = line.interpolate(max(0, m-3)), line.interpolate(min(line.length, m+3))
            n = math.hypot(b.x-a.x, b.y-a.y)*t.length or 1
            (ax, az), (bx, bz) = t.coords
            marks.append((m, abs((b.x-a.x)*(bz-az)-(b.y-a.y)*(bx-ax))/n))
        marks.sort()
        here = line.project(at)
        group = [min(marks, key=lambda v: abs(v[0]-here))]
        for m in [v for v in marks if v[0] > group[0][0]]:
            if m[0]-group[-1][0] < YARD:
                group.append(m)
        for m in [v for v in marks[::-1] if v[0] < group[0][0]]:
            if group[0][0]-m[0] < YARD:
                group.insert(0, m)
        cut = lambda p: ground.dem(p.x, p.y)-ground.height(p) > 1.0
        flat = lambda p, q: S.lies_along((p.x, p.y), (q.x, q.y), S.WIDTHS.get(own[2]["highway"], S.DEFAULT_WIDTH), lines, tree, ROOM_BESIDE, cos=S.ALONG_COS_BIG)
        a, b = reach(line, group, cut if kind == "over" else lambda p: False, flat)
        a, b = max(0.0, a), min(line.length, b)
        # The next wide road that meets this one at the side.
        free = []
        ids = {p[0] for p in parts}
        for f in near:
            if f[1] in ids:
                continue
            for q in (f[3][0], f[3][-1]):
                if line.distance(Point(q)) < .3:
                    free.append(line.project(Point(q)))
        rail = max(seg[int(i)][1] for i in tree.query(substring(line, a, b), predicate="intersects"))
        lift = [rail+S.RAIL_LIFT-ground.dem(*line.interpolate(m).coords[0]) for m in (a, b)]
        strips = ramps(line, (a, b), lift, own[2])
        room = [min([a-m for m in free if m <= a+1]+[a]), min([m-b for m in free if m >= b-1]+[line.length-b])]
        why, free_of_piers = None, bare(line, a, b, S.WALLS.get(own[2]["highway"].removesuffix("_link"), 4.25)-1.5, lines, tree)
        if "-v" in sys.argv:
            print("  ", row["way"], "no pier for", free_of_piers, "m")
        if free_of_piers > SPAN:
            why = f"it runs along the tracks: no pier has room for {free_of_piers:.0f} m"
        elif max(lift) > HIGHEST:
            why = f"the rails lie so high that the deck would stand {max(lift):.0f} m over the land"
        elif any(have < need for have, (_, need) in zip(room, strips)):
            why = "no room for a ramp before the next road: %s of %s m" % ([round(v) for v in room], [round(n) for _, n in strips])
        elif max(lift) > .5:
            wide = S.WALLS.get(own[2]["highway"].removesuffix("_link"), 4.25)+.5
            strip = substring(line, max(0.0, a-strips[0][0]), min(line.length, b+strips[1][0])).buffer(wide, cap_style=2)
            hit = [int(i) for i in home_tree.query(strip, predicate="intersects") if homes[int(i)].area > SHED]
            hit = len(hit)+sum(1 for f in tiles.near(row["at"], 300) if f[0] == "building" and len(f[3]) > 3 and tuple(math.floor(v/512) for v in f[3][0][:2]) not in full and Polygon(f[3]).buffer(0).intersects(strip))
            if hit:
                why = f"{hit} houses in the way of its ramps"
                if "-v" in sys.argv:
                    print("  ", row["way"], [(round(homes[i].centroid.x), round(homes[i].centroid.y), round(homes[i].area), round(homes[i].intersection(strip).area, 1), round(homes[i].distance(line), 1)) for i in home_tree.query(strip, predicate="intersects")])
        if why:
            left.append((row, why)); continue
        bridges = {f[1] for f in near if f[2].get("bridge", "no") != "no"}
        for way, pts in parts:
            if way in bridges:
                continue
            piece = LineString(pts)
            lo, hi = sorted((line.project(Point(pts[0])), line.project(Point(pts[-1]))))
            lo, hi = max(lo, a), min(hi, b)
            if hi-lo < 1:
                continue
            own_line = [line.interpolate(lo)]+[Point(p) for p in points if lo+.5 < line.project(Point(p)) < hi-.5]+[line.interpolate(hi)]
            decks.append(dict(way=way, line=[[round(p.x, 2), round(p.y, 2)] for p in own_line], rule=kind, of=row["way"], tracks=len(group), lift=[round(v, 1) for v in lift]))
    return longest(decks), left


def main():
    context = json.loads((W.ROOT/".local/scenery-context.json").read_text(encoding="utf8"))
    decks, left = make(json.loads(W.ROADS.read_text(encoding="utf8"))["roads"], context)
    for d in decks:
        print(d["rule"], d["way"], "of", d["of"], round(LineString(d["line"]).length), "m", d["tracks"], "tracks, lift", d["lift"], d["line"][0])
    for r, why in left:
        print("none:", r["rule"], r["way"], r["at"], why)
    high = [r["way"] for r, why in left if "tunnel" not in why and (r.get("clear") or 0) >= W.CLEAR]
    ends = [r["way"] for r, why in left if "tunnel" not in why and r["way"] not in high]
    tunnel = [r["way"] for r, why in left if "tunnel" in why]
    FILE.write_text('{"note": "Made by tools/maps/decks_over.py (docs/road-shifts.md). tunnel: the railway is in a tunnel there, the road lies on the hill. high: the road is over the rails already and stays as it is. ends: no room for ramps, the road ends on both sides of the line.",\n"tunnel": %s,\n"high": %s,\n"ends": %s,\n"decks": [\n%s\n]}\n' % (json.dumps(tunnel), json.dumps(high), json.dumps(ends), ",\n".join(json.dumps(d) for d in decks)), encoding="utf8", newline="\n")


if __name__ == "__main__":
    main()
