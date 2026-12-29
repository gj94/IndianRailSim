"""No level crossing on a railway bridge (docs/road-shifts.md, "Gates at railway bridges").

The map has roads beside a stream that pass under the railway in the stream's own opening, but no word that they do, and
the game set a gate on the deck. This finds every gate on a deck and settles what becomes of it:
  under    the road runs below, in the opening, clear of the abutments and the stream; there is no gate.
  moved    there is no room below, or no way down: the gate stands on firm ground beyond the abutment.
  dropped  the road ends at the track: it stops before it.
Then `--cuts`, on the roads as they are drawn (road-shifts.json): how deep the road, the streets that join it and the
stream beside it lie, until they meet the land. The result is assets/models/scenery/crossing-works.json, read by
road_course.py, build_level_crossings.gd, road_surfaces.py and the game (crossing_banks.gd, subway_works.gd).

  <python with shapely> tools/maps/gates_at_bridges.py            before road_course.py
  <python with shapely> tools/maps/gates_at_bridges.py --cuts     after it"""
import argparse
from collections import defaultdict
import heapq
import json
import math
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

import road_surfaces as S
import shifted_roads

ROOT = S.ROOT
WORKS = ROOT/"assets/models/scenery/crossing-works.json"
SITES = ROOT/"data/terrain/level_crossings.json"
BRIDGES = ROOT/"assets/open_trackside/works/rail_bridges.json"
MAIN = ("motorway", "trunk", "primary", "secondary")
CLEAR = 3.6             # m of air over a lane under the girders (a limited-height subway, with its gauge); our choice
CLEAR_MAIN = 4.4        # over a main road
GIRDER = (1.0, 1.1)     # m from the rails to the girders' underside: a shallow deck (lane, main road)
SINK = 7.0              # a road goes under where this much is enough to get it down from the land beside the line,
SINK_STREAM = 8.0       # or this much beside a stream: the land there is lower than the survey's 32 m grid says
WALL_ROOM = .8          # m between a road's edge and an abutment
STREAM_ROOM = 2.3       # m from a road's edge to the middle of the stream: the low wall and half the stream
BESIDE = 2.0            # a gate whose road runs nearer to an opening than this is moved too
FIRM = 8.0             # m from the opening to the road's edge at a moved gate
RISE = 1/11             # a sunk road's ramps
STREAM_RISE = 1/30     # a stream comes up to the land this gently, or as steep as it must before the next road over it
STREAM_STEEP = 1/8
FLOOR = 3.2             # m beside a sunk road, level with it: a drain, the wall that holds the land (1.2 m from the road) and the
                        # earth behind it. (With less the terrain's 2 m grid came through the wall in teeth.)
BED = .6                # the stream's bed under the road beside it
FAR = 220.0


def parts(geometry):
    kind, c = geometry.get("type"), geometry.get("coordinates", [])
    return [c] if kind == "LineString" else c if kind in ("MultiLineString", "Polygon") else [r for p in c for r in p] if kind == "MultiPolygon" else []


class Tiles:
    def __init__(self, drawn):
        self.drawn, self.paths, self.kept = drawn, {}, {}
        for source in (S.COAST, S.DINDIGUL):
            for p in S.tile_paths(source):
                self.paths[p.stem] = p

    def near(self, at, far):
        """[(kind, id, tags, [points])] of the tiles within `far` metres."""
        out = []
        for tx in range(math.floor((at[0]-far)/512), math.floor((at[0]+far)/512)+1):
            for tz in range(math.floor((at[1]-far)/512), math.floor((at[1]+far)/512)+1):
                key = f"{tx}_{tz}"
                if key not in self.kept:
                    own = []
                    if key in self.paths:
                        features = json.loads(self.paths[key].read_text(encoding="utf8"))["features"]
                        if self.drawn:
                            features = shifted_roads.apply((tx, tz), features)
                        for f in features:
                            for line in parts(f.get("geometry") or {}):
                                line = [(p[0]+tx*512, p[1]+tz*512) for p in line]
                                if len(line) > 1:
                                    own.append((f["kind"], f.get("id"), f.get("tags", {}), line))
                    self.kept[key] = own
                out += self.kept[key]
        box = Polygon([(at[0]+x*far, at[1]+z*far) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        return [f for f in out if LineString(f[3]).intersects(box)]


class Opening:
    """A railway bridge's opening in plan: s along the line from its first abutment, o to the right of it."""

    def __init__(self, row):
        line = row["bed"]["line"]
        self.row, self.a, z = row, (line[0][0], line[0][2]), (line[-1][0], line[-1][2])
        self.long = math.dist(self.a, z)
        self.u = ((z[0]-self.a[0])/self.long, (z[1]-self.a[1])/self.long)
        self.wide = row["bed"]["wide"]
        self.rail = line[0][1]

    def place(self, p):
        d = (p[0]-self.a[0], p[1]-self.a[1])
        return d[0]*self.u[0]+d[1]*self.u[1], -d[0]*self.u[1]+d[1]*self.u[0]

    def at(self, s, o):
        return self.a[0]+self.u[0]*s-self.u[1]*o, self.a[1]+self.u[1]*s+self.u[0]*o

    def deck(self, more=0.0):
        left, right = self.wide
        return Polygon([self.at(s, o) for s, o in ((0, -left-more), (self.long, -left-more), (self.long, right+more), (0, right+more))])


def grounds(context, sites=None):
    """The land at x, z of whichever survey has it."""
    own = [(s, S.Ground(context, s)) for s in (S.COAST, S.DINDIGUL)]

    def of(p):
        for source, ground in own:
            if S.elevation_path(source, math.floor(p[0]/4096), math.floor(p[1]/4096)).exists():
                return ground
        return own[0][1]
    return of


def beside(line, stream, near):
    """How many metres of `line` lie within `near` of a stream."""
    return line.intersection(stream.buffer(near)).length


_solid = None


def solid():
    """The houses as the game draws them, and a tree of them."""
    global _solid
    if _solid is None:
        from road_shifts import houses
        drawn = list(houses()[0])
        _solid = drawn, STRtree(drawn)
    return _solid


class Bend:
    """The roads round a gate, to see which houses stand in their way when the gate moves (road_course.py straighten())."""

    def __init__(self, site, at, tiles):
        places, links, own = network(tiles, at, 130)
        self.places, self.own, self.run = places, own, {}
        near = [n for n in range(len(places)) if any(own[min(n, m), max(n, m)][0] == site["way"] for m in links[n])]
        queue = [(0.0, min(near, key=lambda n: math.dist(places[n], at)))]
        while queue:
            run, n = heapq.heappop(queue)
            if n not in self.run:
                self.run[n] = run
                for m, size in links[n].items():
                    heapq.heappush(queue, (run+size, m))
        self.solid, self.tree = solid()
        self.core = site["span"]*.5+10

    def houses(self, shift):
        best = 99
        for factor in (3.5, 2.8, 2.2, 1.7):
            size, found = max(30.0, factor*math.hypot(*shift)), set()

            def at(n):
                t = min(1.0, max(0.0, self.run.get(n, 999)-self.core)/size)
                k = 1-t*t*(3-2*t)
                return self.places[n][0]+shift[0]*k, self.places[n][1]+shift[1]*k
            for (a, b), (_, half) in self.own.items():
                if min(self.run.get(a, 999), self.run.get(b, 999)) < size+self.core:
                    line = LineString([at(a), at(b)])
                    for i in self.tree.query(line, predicate="dwithin", distance=half+.3):
                        if LineString([self.places[a], self.places[b]]).distance(self.solid[int(i)]) > half+.3:
                            found.add(int(i))
            best = min(best, len(found))
        return best


def settle(site, opening, tiles, land, rails):
    """What becomes of one gate on the deck: a row, and why."""
    P = (site["point"][0], site["point"][2])
    s, o = opening.place(P)
    half, d = site["width"]*.5, site["road"]
    sine = max(.5, abs(d[1]*opening.u[0]-d[0]*opening.u[1]))
    # How far along the line the road goes for each metre across it: it must be clear of the abutments under every track.
    along_, across_ = d[0]*opening.u[0]+d[1]*opening.u[1], -d[0]*opening.u[1]+d[1]*opening.u[0]
    skew = along_/across_ if abs(across_) > .35 else 0.0
    leans = [skew*(q-o) for q in (3.0-opening.wide[0], opening.wide[1]-3.0)]
    main = site["highway"].removesuffix("_link") in MAIN
    near = tiles.near(P, 120)
    streams = [LineString(f[3]) for f in near if f[0] == "stream"]
    own = [LineString(f[3]) for f in near if f[0] == "road"]
    row = dict(id=site["id"], way=site["way"], width=site["width"], start=opening.row["start"])
    # A road that ends at the track has no other side to go to.
    for side in (-1, 1):
        beyond = Point(P[0]+d[0]*side*(site["span"]*.5+12), P[1]+d[1]*side*(site["span"]*.5+12))
        if not any(w.distance(beyond) < 6 for w in own):
            return "dropped", row, "the road ends at the track"
    wet = any(w.intersects(opening.deck()) for w in streams)
    depth = round((CLEAR_MAIN if main else CLEAR)+GIRDER[main], 2)
    sink = max(depth-min(opening.rail-land((P[0]+d[0]*side*k, P[1]+d[1]*side*k)) for k in (25, 35, 45, 60)) for side in (-1, 1))
    why = None
    if not site.get("mapped", True):
        why = "a culvert the map does not name"
    elif sink > (SINK_STREAM if wet else SINK):
        why = f"it would have to sink {sink:.1f} m"
    else:
        road = LineString([(P[0]-d[0]*60, P[1]-d[1]*60), (P[0]+d[0]*60, P[1]+d[1]*60)])
        way = [LineString(f[3]) for f in near if f[1] == site["way"]]
        along = max((sum(beside(w.intersection(Point(P).buffer(60)), t, half+1.0) for w in way) for t in streams), default=0)
        if along > 25:
            why = f"the stream runs in the road's own place for {along:.0f} m"
    if why is None:
        edge = half/sine+WALL_ROOM
        free = [k*.1 for k in range(int(opening.long*10)+1) if all(edge <= k*.1+lean <= opening.long-edge for lean in leans)]
        for w in streams:
            cut = w.intersection(LineString([opening.at(-20, 0), opening.at(opening.long+20, 0)]))
            for q in [cut] if cut.geom_type == "Point" else getattr(cut, "geoms", []):
                m = opening.place(q.coords[0])[0]
                free = [k for k in free if abs(k-m) > (half+STREAM_ROOM)/sine]
        if free:
            best = min(free, key=lambda k: abs(k-s))
            p = opening.at(best, o)
            row.update(point=[round(p[0], 2), opening.rail, round(p[1], 2)], road=d, depth=depth, clear=CLEAR_MAIN if main else CLEAR, shift=round(abs(best-s), 1))
            return "under", row, f"sinks {sink:.1f} m"
        why = "no room beside the stream"
    best = None
    bend = Bend(site, P, tiles)
    for side in (-1, 1):
        for more in (0, 3, 6, 9, 12, 16):
            to = -(FIRM+half/sine+more) if side < 0 else opening.long+FIRM+half/sine+more
            q = opening.at(to, 0)
            line = min(rails, key=lambda r: r.distance(Point(P)))
            # On the same track, as far beside it as the gate's middle was.
            here = line.project(Point(P))
            forward = (to-s)*(1 if (line.interpolate(min(line.length, here+1)).x-line.interpolate(max(0, here-1)).x)*opening.u[0]
                              + (line.interpolate(min(line.length, here+1)).y-line.interpolate(max(0, here-1)).y)*opening.u[1] > 0 else -1)
            on = line.project(line.interpolate(max(0, min(line.length, here+forward))))
            a, b = line.interpolate(max(0, on-1)), line.interpolate(min(line.length, on+1))
            size = math.dist((a.x, a.y), (b.x, b.y))
            t = ((b.x-a.x)/size, (b.y-a.y)/size)
            c, old = line.interpolate(on), line.interpolate(here)
            q = (c.x+P[0]-old.x, c.y+P[1]-old.y)
            ribbon = LineString([(q[0]-d[0]*(site["span"]*.5+12), q[1]-d[1]*(site["span"]*.5+12)), (q[0]+d[0]*(site["span"]*.5+12), q[1]+d[1]*(site["span"]*.5+12))])
            hit = len(solid()[1].query(ribbon, predicate="dwithin", distance=half+.5))+bend.houses((q[0]-P[0], q[1]-P[1]))+sum(ribbon.distance(w) < half+1 for w in streams)
            # A road that comes from high land over a cutting would need a bridge, not a gate.
            high = max(0.0, max(land((q[0]+d[0]*k, q[1]+d[1]*k)) for k in (-8, 0, 8))-opening.rail-3.0)
            cost = hit*5+high*20+abs(to-s)      # (road_course.py leads the bend past most of them)
            if best is None or cost < best[0]:
                best = (cost, q, t, hit, abs(to-s))
    _, q, t, hit, shift = best
    row.update(point=[round(q[0], 2), site["point"][1], round(q[1], 2)], track=[round(v, 4) for v in t], road=d, shift=round(shift, 1))
    if hit:
        why += f"; {hit} houses or streams in the way whichever place"
    return "moved", row, why


def plan(context):
    bridges = [Opening(b) for b in json.loads(BRIDGES.read_text(encoding="utf8"))["bridges"] if b.get("bed")]
    mapped = {round(b["start"]): b.get("mapped_bridge") for b in context["bridges"]}
    of = grounds(context)
    tiles, rails = Tiles(False), [LineString([(p[0], p[2]) for p in r["points"]]) for r in context["rails"] if len(r["points"]) > 1]
    out = dict(note="Made by tools/maps/gates_at_bridges.py; see docs/road-shifts.md", under=[], moved=[], dropped=[], dug=[])
    for site in json.loads(SITES.read_text(encoding="utf8"))["crossings"]:
        P = (site["point"][0], site["point"][2])
        for bridge in bridges:
            if math.dist(P, bridge.a) > bridge.long+40:
                continue
            s, o = bridge.place(P)
            sine = max(.5, abs(site["road"][1]*bridge.u[0]-site["road"][0]*bridge.u[1]))
            gap = max(-s, s-bridge.long)-site["width"]*.5/sine
            if gap > BESIDE or not -bridge.wide[0]-8 < o < bridge.wide[1]+8:
                continue
            known = bool(mapped.get(round(bridge.row["start"])))
            what, row, why = settle(dict(site, mapped=known), bridge, tiles, lambda p: of(p).dem(*p), rails)
            out[what].append(row)
            if what == "under":
                row["bridge"] = bridge
            print(f"{what:8}{site['id']:22}{site['highway']:13}{why}; {row.get('shift', 0)} m along the line", flush=True)
            break
    # The other roads through the same opening: they lie as deep, or the stream between them would stand over one of them.
    known = {(r["start"], r["way"]) for r in out["under"]}
    for row in list(out["under"]):
        bridge = row.pop("bridge")
        middle = LineString([bridge.at(0, 0), bridge.at(bridge.long, 0)])
        for kind, way, tags, line in tiles.near(bridge.at(bridge.long*.5, 0), bridge.long*.5+20):
            hit = LineString(line).intersection(middle) if kind == "road" else None
            if (hit is None or hit.is_empty or tags.get("highway") in S.FOOT+("proposed", "construction") or tags.get("bridge", "no") != "no"
                    or tags.get("tunnel", "no") != "no" or (row["start"], way) in known):
                continue
            known.add((row["start"], way))
            p = hit.representative_point()
            main = tags["highway"].removesuffix("_link") in MAIN
            out["under"].append(dict(id=f"{row['id']}/{way}", way=way, start=row["start"], shift=0, road=row["road"], beside=1,
                                     width=S.WIDTHS.get(tags["highway"], 3.6), point=[round(p.x, 2), bridge.rail, round(p.y, 2)],
                                     clear=CLEAR_MAIN if main else CLEAR, depth=round((CLEAR_MAIN if main else CLEAR)+GIRDER[main], 2)))
            print(f"under   {row['id']}: also {way} ({tags['highway']}) in the same opening", flush=True)
    return out


# -- how deep they lie
def network(tiles, at, far=FAR):
    """The drawn roads round a place as points 3 m apart: places, {point: {point: metres}}, {(a, b): (way, half)}."""
    lines = [f for f in tiles.near(at, far) if f[0] == "road" and f[2].get("highway") not in S.FOOT+("proposed", "construction", "steps")
             and f[2].get("bridge", "no") == "no" and f[2].get("tunnel", "no") == "no"]
    ends = [(p, i) for i, f in enumerate(lines) for p in (f[3][0], f[3][-1])]
    places, links, own = [], defaultdict(dict), {}
    cells = defaultdict(list)

    def node(p):
        k = (round(p[0]), round(p[1]))
        for x in (-1, 0, 1):
            for z in (-1, 0, 1):
                for n in cells[k[0]+x, k[1]+z]:
                    if math.dist(places[n], p) < .15:
                        return n
        cells[k].append(len(places))
        places.append(p)
        return len(places)-1
    for i, f in enumerate(lines):
        line, stops = LineString(f[3]), []
        run = 0.0
        for a, b in zip(f[3], f[3][1:]):
            size = math.dist(a, b)
            n = max(1, math.ceil(size/3))
            stops += [(run+size*k/n, (a[0]+(b[0]-a[0])*k/n, a[1]+(b[1]-a[1])*k/n)) for k in range(n)]
            run += size
        stops.append((run, f[3][-1]))
        stops += [(line.project(Point(p)), p) for p, j in ends if j != i and line.distance(Point(p)) < .15]
        stops.sort(key=lambda q: q[0])
        last = None
        for _, p in stops:
            n = node(p)
            if last is not None and n != last:
                links[last][n] = links[n][last] = math.dist(places[last], places[n])
                own[min(last, n), max(last, n)] = (f[1], S.WIDTHS.get(str(f[2].get("highway", "")).removesuffix("_link"), 3.6)*.5)
            last = n
    return places, links, own


def ramp(places, links, start, floor, flat, rise, land, far, stop=lambda p: False):
    """{point: depth} from `start` outward: level for `flat` metres, then up at `rise` until it meets the land."""
    out, queue = {}, [(0.0, start)]
    level = {}
    while queue:
        run, n = heapq.heappop(queue)
        if n in level or run > far:
            continue
        y, ground = floor+max(0.0, run-flat)*rise, land(places[n])
        level[n] = min(y, ground)
        if y >= ground and run > flat or stop(places[n]):
            continue
        out[n] = run
        for m, size in links[n].items():
            heapq.heappush(queue, (run+size, m))
    return level, out


def chains(level, inner, links, own):
    """The points of a ramp as lines, one for each stretch of one road."""
    left = {(min(a, b), max(a, b)) for a in inner for b in links[a] if b in level}
    out = []
    while left:
        a, b = min(left)
        left.discard((a, b))
        line, way = [a, b], own[a, b]
        for end in (0, -1):
            while True:
                here = line[end]
                on = [m for m in links[here] if (min(m, here), max(m, here)) in left and own[min(m, here), max(m, here)] == way]
                if not on:
                    break
                left.discard((min(on[0], here), max(on[0], here)))
                line.insert(0, on[0]) if end == 0 else line.append(on[0])
        out.append((way, line))
    return out


def stream_rise(line, mid, way, flat, roads, floor, land):
    """How steeply a dug stream climbs: the bank of a road that crosses it is not dug away."""
    part = [line.interpolate(mid+way*s) for s in range(0, 190, 4) if 0 <= mid+way*s <= line.length]
    if len(part) < 2:
        return STREAM_RISE
    part = LineString(part)
    over = [part.project(part.intersection(r).representative_point()) for r in roads if part.intersects(r)]
    over = min([s for s in over if s > flat+8], default=None)
    if over is None:
        return STREAM_RISE
    p = part.interpolate(over).coords[0]
    return min(STREAM_STEEP, max(STREAM_RISE, (land(p)-floor)/(over-flat-4)))


def cuts(context, works):
    S.WORKS_DUG = False     # (the land before anything is dug here)
    of = grounds(context)

    def land(p):
        return of(p).height(Point(p))
    tiles = Tiles(True)
    bridges = {round(b["start"], 2): Opening(b) for b in json.loads(BRIDGES.read_text(encoding="utf8"))["bridges"] if b.get("bed")}
    rails = STRtree([LineString([(a[0], a[2]), (b[0], b[2])]) for r in context["rails"] for a, b in zip(r["points"], r["points"][1:]) if a != b])
    works["dug"], report = [], []
    for row in works["under"]:
        at, bridge = (row["point"][0], row["point"][2]), bridges[round(row["start"], 2)]
        deck, floor = bridge.deck(2.0), row["point"][1]-row["depth"]
        places, links, own = network(tiles, at)
        near = [n for n in range(len(places)) if any(own[min(n, m), max(n, m)][0] == row["way"] for m in links[n])]
        if not near:
            print("NO ROAD", row["id"])
            continue
        start = min(near, key=lambda n: math.dist(places[n], at))
        off = math.dist(places[start], at)

        def track(p):
            return not deck.contains(Point(p)) and len(rails.query(Point(p), predicate="dwithin", distance=5.0)) > 0
        flat = sum(bridge.wide)*.5+1.0
        level, inner = ramp(places, links, start, floor, flat, RISE, land, 130, track)
        at_track = [n for n in level if track(places[n])]
        longest = 0
        for (way, half), line in chains(level, inner, links, own):
            path = [[round(places[n][0], 2), round(places[n][1], 2), round(level[n], 2)] for n in line]
            if LineString([p[:2] for p in path]).length > .5:
                works["dug"].append(dict(id=row["id"], way=way, kind="road", half=round(half+FLOOR, 2), side=3.0, width=round(half*2, 1), cut=path))
        longest = max(inner.values(), default=0)
        # The stream in the same opening lies lower than the road all along it.
        wet = 0
        streams = [f for f in tiles.near(at, FAR) if f[0] == "stream" and not row.get("beside")]
        dug = {(d["id"].split("/")[0], d["way"]) for d in works["dug"]}
        roads = [LineString(f[3]) for f in tiles.near(at, 220) if f[0] == "road" and f[2].get("bridge", "no") == "no" and (row["id"], f[1]) not in dug]
        for f in streams:
            line = LineString(f[3])
            hit = line.intersection(LineString([bridge.at(0, 0), bridge.at(bridge.long, 0)]))
            for q in [hit] if hit.geom_type == "Point" else getattr(hit, "geoms", []):
                mid, path = line.project(Point(q.coords[0])), []
                for way in (-1, 1):
                    side, run, rise = [], 0.0, stream_rise(line, mid, way, flat, roads, floor-BED, land)
                    while run < 190 and 0 <= mid+way*run <= line.length:
                        p = line.interpolate(mid+way*run).coords[0]
                        y, ground = floor-BED+max(0.0, run-flat)*rise, land(p)
                        side.append([round(p[0], 2), round(p[1], 2), round(min(y, ground-.2), 2)])
                        if y >= ground-.2 and run > flat:
                            break
                        run += 4.0
                    path = side[::-1]+path[1:] if way < 0 else path[:-1]+side if path else side
                    wet += run
                works["dug"].append(dict(id=row["id"], way=f[1], kind="stream", half=1.8, side=1.0, cut=path))
        print(f"{row['id']:22}{off:5.1f} m off its place, roads dug to {longest:4.0f} m, {sum(d['id'] == row['id'] and d['kind'] == 'road' for d in works['dug'])} pieces, "
              f"stream {wet:.0f} m{', reaches a TRACK' if at_track else ''}", flush=True)
    return works


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--context", default=ROOT/".local/scenery-context.json")
    parser.add_argument("--cuts", action="store_true")
    args = parser.parse_args()
    context = json.loads(Path(args.context).read_text(encoding="utf8"))
    works = cuts(context, json.loads(WORKS.read_text(encoding="utf8"))) if args.cuts else plan(context)
    WORKS.write_text(json.dumps(works, separators=(",", ":"))+"\n", encoding="utf8", newline="\n")
    print({k: len(v) for k, v in works.items() if k != "note"})
