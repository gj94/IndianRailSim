"""Level crossings the map has on our tracks and the game had not -> added_gates.json (beside this tool).

    python tools/maps/added_gates.py [--wide]       --wide: only those of the wide roads (wide_roads.json, rule "gate")

Reads map_gates.json (wide_roads.py --nodes) and .local/scenery-context.json. build_level_crossings.gd --course and the road
tools take the rows after those of data/terrain/level_crossings.json (shifted_roads.py gates()). A gate that cannot stand is
left out with its reason, counted in `left`. The rules are in docs/road-shifts.md."""
import argparse, json, math, sys
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

HERE = Path(__file__).parent
ROOT = HERE.parents[1]
OUT = HERE/"added_gates.json"
SAME = 20.0         # a gate of the game this near is the same gate
CLUSTER = 30.0      # the map has a node on each track: one crossing
ON_ROAD = 3.0       # the road that runs through the map's node
REACH = 25.0        # its tracks are looked for this far each way
SHALLOW = .94       # a road beside the rails, no crossing
PLATFORM = 4.0      # m of room to a platform
STATION = 12.0      # and to a station's buildings and yards
BLADES, BEHIND = 34.0, 3.0  # the length of a set of points from where the roads part, and before it
BRIDGE = 50.0       # a road bridge over the tracks this near has taken the gate's place
SHIFT = 30          # a gate may move this far along the line to be clear of the station
IN_CUTTING = "in a cutting"
MOVES = ("between a station's platforms", "in a station's buildings", "on a set of points")
SIDE = (15, 25, 40, 60, 80, 100)
CUTTING = 5.5       # as build_level_crossings.gd _in_deep_cut: here the land bridges the cutting
STEEP = 1/15        # the steepest climb from the land to the rails
FOOT = {"footway", "path", "steps", "pedestrian", "cycleway", "proposed", "construction", ""}


def climb(rail, land):
    """The gradient of the road from the land to the rails: the gentlest over the places it can start from. `land`: {m: height}."""
    return min(abs(rail-h)/m for m, h in land.items())


def points_of(rails):
    """The ground of each set of points: [polygon]. `rails`: [[(x, z)]]. Where three tracks meet, two leave the same way."""
    ends = defaultdict(list)
    for line in rails:
        for own in (line, line[::-1]):
            ends[round(own[0][0], 1), round(own[0][1], 1)].append(own)
    out = []
    for own in ends.values():
        if len(own) < 3:
            continue
        way = []
        for line in own:
            q = LineString(line).interpolate(min(8.0, LineString(line).length))
            n = math.hypot(q.x-line[0][0], q.y-line[0][1]) or 1
            way.append(((q.x-line[0][0])/n, (q.y-line[0][1])/n))
        for i in range(len(own)):
            other = [k for k in range(len(own)) if k != i and way[i][0]*way[k][0]+way[i][1]*way[k][1] > .9]
            line = LineString(own[i])
            long = BLADES if other else BEHIND
            part = LineString([line.interpolate(s) for s in (0, *[k*4.0 for k in range(1, int(long/4)+1) if k*4 < line.length], min(long, line.length))])
            out.append(part.buffer(1.8, cap_style=2))
    return out


class Site:
    def __init__(self, context, rows):
        import gates_at_bridges as G
        self.of, self.tiles = G.grounds(context), G.Tiles(False)
        rails = [[(p[0], p[2]) for i, p in enumerate(r["points"]) if i == 0 or (p[0], p[2]) != (r["points"][i-1][0], r["points"][i-1][2])] for r in context["rails"]]
        self.seg = [(LineString([a, b]), h, k) for k, (line, r) in enumerate(zip(rails, context["rails"])) if len(line) > 1
                    for a, b, h in zip(line, line[1:], [p[1] for p in r["points"]])]
        self.tree = STRtree([s[0] for s in self.seg])
        self.platforms = STRtree([Polygon(p["ring"]) for p in context["platforms"]])
        self.zones = STRtree([Polygon(z["ring"]) for z in context["zones"]])
        self.points = STRtree(points_of([r for r in rails if len(r) > 1]))
        self.ours = STRtree([Point(r["point"][0], r["point"][2]) for r in rows])

    def row(self, nodes):
        """(row, None) or (None, why not) for the map's nodes of one crossing."""
        from road_surfaces import WIDTHS
        at = Point(sum(n["at"][0] for n in nodes)/len(nodes), sum(n["at"][1] for n in nodes)/len(nodes))
        if any(len(self.ours.query(Point(n["at"]), predicate="dwithin", distance=SAME)) for n in nodes):
            return None, "the game has this gate"
        if any(n.get("access") in ("private", "no") for n in nodes):
            return None, "a private crossing of a depot or works"
        near = [f for f in self.tiles.near((at.x, at.y), 90) if f[0] == "road"]
        level = [f for f in near if f[2].get("highway", "") not in FOOT and f[2].get("bridge", "no") == "no" and f[2].get("tunnel", "no") == "no"
                 and float(f[2].get("layer", 0) or 0) == 0]
        own = sorted((min(LineString(f[3]).distance(Point(n["at"])) for n in nodes), -WIDTHS.get(f[2]["highway"], 3.6), f[1]) for f in level)
        own = [w for d, _, w in own if d <= ON_ROAD]
        if not own:
            return None, "only a footpath, or no road in our map"
        lines = [LineString(f[3]) for f in level if f[1] in own]
        hits = []
        for line in lines:
            for i in self.tree.query(line, predicate="intersects"):
                p = self.seg[int(i)][0].intersection(line).representative_point()
                if p.distance(at) <= REACH and all(p.distance(h[0]) > .5 for h in hits):
                    hits.append((p, self.seg[int(i)][1], line, self.seg[int(i)][0]))
        if not hits:
            return None, "the road meets none of our tracks"
        hits.sort(key=lambda h: h[0].distance(at))
        p, _, line, track = hits[0]
        k = line.project(p)
        a, b = line.interpolate(max(0, k-4)), line.interpolate(min(line.length, k+4))
        n = math.hypot(b.x-a.x, b.y-a.y) or 1
        d = ((b.x-a.x)/n, (b.y-a.y)/n)
        (ax, az), (bx, bz) = track.coords
        t = ((bx-ax)/track.length, (bz-az)/track.length)
        if abs(d[0]*t[0]+d[1]*t[1]) > SHALLOW:
            return None, "the road runs beside the rails"
        # The outer tracks along the road: the gates stand outside both.
        along = [(h[0].x-p.x)*d[0]+(h[0].y-p.y)*d[1] for h in hits]
        middle, span = (max(along)+min(along))*.5, max(along)-min(along)
        c = Point(p.x+d[0]*middle, p.y+d[1]*middle)
        tags = next(f[2] for f in level if f[1] == own[0])
        width = WIDTHS.get(tags["highway"], 3.6)
        if len(self.ours.query(c, predicate="dwithin", distance=SAME)):
            return None, "the game has this gate"
        rail = sum(h[1] for h in hits)/len(hits)
        why = self.fault(c, d, span, width, rail, near)
        was, moved = c, 0
        if why in MOVES:
            # As a gate on a railway bridge: along the line to the nearest free place, its road bent to it.
            for s in sorted(range(-SHIFT, SHIFT+1, 2), key=abs):
                q = Point(was.x+t[0]*s, was.y+t[1]*s)
                if not self.fault(q, d, span, width, rail, near) and not len(self.ours.query(q, predicate="dwithin", distance=SAME)):
                    c, moved, why = q, s, None
                    break
        if why:
            return None, why
        extra = dict(was=[round(was.x, 2), round(rail, 2), round(was.y, 2)], shift=moved) if moved else {}
        return dict(id=f"lc:{round(c.x)}:{round(c.y)}", point=[round(c.x, 2), round(rail, 2), round(c.y, 2)], road=[round(v, 4) for v in d],
                    track=[round(v, 4) for v in t], span=round(span, 2), tracks=len(hits), width=width, highway=tags["highway"], way=own[0],
                    node=nodes[0]["node"], **extra), None

    def fault(self, c, d, span, width, rail, near):
        """Why no gate can stand at c across a road that runs along d, or None."""
        strip = LineString([(c.x+d[0]*q, c.y+d[1]*q) for q in (-span*.5-4, span*.5+4)]).buffer(width*.5+1.0, cap_style=2)
        if len(self.platforms.query(strip, predicate="dwithin", distance=PLATFORM)):
            return "between a station's platforms"
        if len(self.zones.query(c, predicate="dwithin", distance=STATION)):
            return "in a station's buildings"
        if len(self.points.query(strip, predicate="intersects")):
            return "on a set of points"
        if any(f[2].get("bridge", "no") != "no" and f[2].get("highway", "") not in FOOT and any(
                self.seg[int(i)][0].intersection(LineString(f[3])).distance(c) <= BRIDGE for i in self.tree.query(LineString(f[3]), predicate="intersects")) for f in near):
            return "a road bridge has taken its place"
        ground = self.of((c.x, c.y))
        beside = ground.nearest(c)
        if beside[1] < 8 and ground.rail_bridge(beside[0], beside[3]):
            return "on a railway bridge"
        if ground.dem(c.x, c.y)-(rail-.15) >= CUTTING:
            return IN_CUTTING
        for z in (-1, 1):
            land = {q: ground.dem(c.x+d[0]*z*(q+span*.5), c.y+d[1]*z*(q+span*.5)) for q in SIDE}
            if climb(rail, land) > STEEP:
                return "the rails lie too high or too low for the road"
        return None


def crossings(nodes):
    """The map's nodes, those of one crossing together."""
    tree, of, out = STRtree([Point(n["at"]) for n in nodes]), {}, []
    for i, n in enumerate(nodes):
        if i in of:
            continue
        of[i], queue, own = len(out), [i], []
        while queue:
            k = queue.pop()
            own.append(nodes[k])
            for o in tree.query(Point(nodes[k]["at"]), predicate="dwithin", distance=CLUSTER):
                if int(o) not in of:
                    of[int(o)] = len(out)
                    queue.append(int(o))
        out.append(own)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wide", action="store_true")
    ap.add_argument("--context", default=str(ROOT/".local/scenery-context.json"))
    o = ap.parse_args()
    read = lambda p: json.loads(Path(p).read_text(encoding="utf8"))
    import shifted_roads
    base = read(ROOT/"data/terrain/level_crossings.json")["crossings"]
    # (A gate taken away at a railway bridge does not come back.)
    rows = shifted_roads.gates(base, under=True, added=False)+base
    site, out, left, wide = Site(read(o.context), rows), [], [], STRtree([Point(r["at"]) for r in read(HERE/"wide_roads.json")["roads"] if r["rule"] == "gate"])
    for nodes in crossings(read(HERE/"map_gates.json")["gates"]):
        row, why = site.row(nodes)
        if why == "the game has this gate":
            continue
        at = nodes[0]["at"] if row is None else (row["point"][0], row["point"][2])
        big = len(wide.query(Point(at), predicate="dwithin", distance=SHIFT+15)) > 0
        if o.wide and not big:
            continue
        if row and any(math.dist(at, (r["point"][0], r["point"][2])) < SAME for r in out):
            continue
        if row:
            out.append(row)
        else:
            left.append(dict(node=nodes[0]["node"], at=[round(v) for v in at], why=why))
    OUT.write_text('{"note": "Made by tools/maps/added_gates.py from the gates of the map ((c) OpenStreetMap contributors, ODbL 1.0).",\n"added": [\n%s\n],\n"left": [\n%s\n]}\n'
                   % (",\n".join(map(json.dumps, out)), ",\n".join(map(json.dumps, left))), encoding="utf8", newline="\n")
    print(len(out), "gates added,", len(left), "left out:", dict(Counter(r["why"] for r in left)))
    print(dict(Counter(r["highway"] for r in out)), "tracks", dict(Counter(r["tracks"] for r in out)))


if __name__ == "__main__":
    main()
