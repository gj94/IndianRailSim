"""Moves the middle line of roads that the map draws through the railway's overhead posts or on its ballast
(docs/road-shifts.md). The first step of road_course.py, which makes the file; this has no run of its own.

Where a road runs beside the line, the map's line of it is often a metre or three too near the track. This works out a
new place for those stretches, a little farther from the track and eased in and out. A stretch stays as it is where the
new road would meet a house, a platform or station ground, water, a track or another post, or where a crossing or bridge
is near; road_course.py's report lists each with the reason. A street that lies on the rails is not drawn at all
(road_surfaces.py): it stays where it is, and stays undrawn."""
from collections import Counter, defaultdict
import heapq
import json
import math
import struct
import zlib

from scipy.spatial import cKDTree

from shifted_roads import OUTPUT, bridged, pieces
from road_surfaces import (ROOT, COAST, DINDIGUL, WIDTHS, DEFAULT_WIDTH, file_digest, smoothstep, tile_paths,
                           LineString, Point, Polygon, STRtree, affinity, box, shape, ways_on_track)

NOT_ROADS = ("proposed", "construction", "steps", "footway", "path", "cycleway", "track", "pedestrian")
IN_ROAD = .2        # a post this near the edge counts as standing in the road
CLEAR = .5          # metres from the road's edge to the post when it has moved
TIGHT = .25         # where that does not fit
MOST = 7.0          # no road moves farther
EASE = 30.0         # metres over which a move begins and ends
STEP = 5.0          # points along a road that moves
JOIN = 60.0         # posts this near each other along a road make one stretch
CROSSING = 25.0     # no move this near a place where the road crosses a track, or a bridge
RAIL_CLEAR = 2.2    # the road's edge to a track's middle
HOUSE_CLEAR = .3    # the road's edge to a house
REACH = 60.0        # roads this near a post are looked at


def is_road(tags):
    return tags.get("highway") not in NOT_ROADS and tags.get("tunnel", "no") == "no"


def raised(tags):
    return tags.get("bridge", "no") != "no" or str(tags.get("layer", "0")) not in ("0", "")


def houses(root=ROOT/"assets/open_trackside"):
    """Footprints of the packs' houses (docs/open-trackside-data.md, format 2): (polygons, tiles that have them)."""
    index = json.loads((root/"index.json").read_text(encoding="utf8"))
    out, full = [], set()
    for key, (pack, at, size, *_) in index["tiles"].items():
        i, j = map(int, key.split("_"))
        full.add((i, j))
        with open(root/f"{index['packs'][pack]}.bin", "rb") as f:
            f.seek(at)
            b = zlib.decompress(f.read(size))
        for q in range(struct.unpack("<H", b[:2])[0]):
            x, z, w, d, turn = struct.unpack("<hhHHH", b[10+22*q:20+22*q])
            a = turn/65536*math.pi
            cx, cz, c, s = i*512+x/40, j*512+z/40, math.cos(a), math.sin(a)
            corner = [(sx*w/200, sz*d/200) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            out.append(Polygon([(cx+u*c-v*s, cz+u*s+v*c) for u, v in corner]))
    return out, full


class Map:
    """The mapped roads near the railway's posts, and what a road must keep off."""

    def __init__(self, context, reach=None):
        """`reach`: roads this near a track; without it the roads near a post."""
        self.posts = sorted({(round(o["a"][0], 2), round(o["a"][1], 2)) for o in context["overhead"]})
        self.post_shapes = [Point(p) for p in self.posts]
        self.post_tree = STRtree(self.post_shapes)
        self.rails = [LineString([(a[0], a[2]), (b[0], b[2])]) for road in context["rails"]
                      for a, b in zip(road["points"], road["points"][1:]) if math.hypot(b[0]-a[0], b[2]-a[2]) > .001]
        self.rail_tree = STRtree(self.rails)
        self.obstacles = []   # (what, polygon, how near a road's edge may come)
        for p in context["platforms"]:
            self.obstacles.append(("platform", Polygon(p["ring"]), .3))
        for z in context["zones"]:
            self.obstacles.append(("station ground", Polygon(z["ring"]), 0.0))
        drawn, full = houses()
        self.obstacles += [("house", h, HOUSE_CLEAR) for h in drawn]
        self.roads, self.inputs = [], []
        self.undrawn = self.on_the_rails()
        tree, far = (self.post_tree, REACH) if reach is None else (self.rail_tree, reach)

        def near(shape_):
            return len(tree.query(shape_, predicate="dwithin", distance=far)) > 0
        for source in (COAST, DINDIGUL):
            for path in tile_paths(source):
                tx, tz = map(int, path.stem.split("_"))
                tile = Polygon([(tx*512, tz*512), (tx*512+512, tz*512), (tx*512+512, tz*512+512), (tx*512, tz*512+512)])
                if not near(tile):
                    continue
                self.inputs.append(path)
                self.read(tx, tz, bridged((tx, tz), json.loads(path.read_text(encoding="utf8")).get("features", [])), (tx, tz) in full, near)
        self.obstacle_tree = STRtree([o[1] for o in self.obstacles])

    def on_the_rails(self):
        """Ways that road_surfaces.py leaves out, by its own rule on the map's own lines (each source by itself, as there)."""
        out = set()
        for source in (COAST, DINDIGUL):
            lines = []
            for path in tile_paths(source):
                tx, tz = map(int, path.stem.split("_"))
                if not len(self.rail_tree.query(box(tx*512-350, tz*512-350, tx*512+862, tz*512+862))):
                    continue
                for f in bridged((tx, tz), json.loads(path.read_text(encoding="utf8")).get("features", [])):
                    if f["kind"] != "road":
                        continue
                    tags = f["tags"]
                    if (tags.get("highway") in ("proposed", "construction", "steps") or tags.get("tunnel", "no") != "no"
                            or tags.get("railway") == "platform" or float(tags.get("layer", 0)) < 0):
                        continue
                    for points in pieces(f["geometry"]):
                        line = LineString([(tx*512+p[0], tz*512+p[1]) for p in points])
                        if line.length > .01:
                            lines.append((f["id"], tags, line))
            out |= set(ways_on_track(lines, self.rails, self.rail_tree))
        return out

    def read(self, tx, tz, features, full, near):
        count = Counter()
        for f in features:
            kind = f["kind"]
            if kind == "water" or (kind == "building" and not full):
                g = affinity.translate(shape(f["geometry"]), tx*512, tz*512)
                if g.geom_type in ("Polygon", "MultiPolygon"):
                    self.obstacles.append((kind if kind == "water" else "house", g if g.is_valid else g.buffer(0), 0.0 if kind == "water" else HOUSE_CLEAR))
            if kind != "road":
                continue
            nth = count[f["id"]]      # a road can be in a tile more than once
            count[f["id"]] += 1
            if f["id"] in self.undrawn:
                continue
            for part, points in enumerate(pieces(f["geometry"])):
                line = [(tx*512+p[0], tz*512+p[1]) for p in points]
                if len(line) > 1 and LineString(line).length > .01 and near(LineString(line)):
                    self.roads.append(dict(tile=(tx, tz), id=f["id"], nth=nth, part=part, tags=f["tags"], line=line,
                                           half=WIDTHS.get(f["tags"].get("highway"), DEFAULT_WIDTH)*.5))


class Net:
    """Every road as points at most STEP apart, joined where roads meet (road_network.py joins the same places)."""

    def __init__(self, roads, step=STEP):
        self.roads = roads
        self.at, self.links, self.uses = [], defaultdict(dict), defaultdict(set)
        lines = [LineString(r["line"]) for r in roads]
        tree = STRtree(lines)
        extra = defaultdict(list)
        for i, r in enumerate(roads):
            for end in (r["line"][0], r["line"][-1]):
                for j in tree.query(Point(end), predicate="dwithin", distance=.02):
                    j = int(j)
                    if j != i and raised(roads[j]["tags"]) == raised(r["tags"]):
                        extra[j].append((lines[j].project(Point(end)), end))
        ids = {}
        def node(p):
            for dx in (0, -.02, .02):
                for dz in (0, -.02, .02):
                    n = ids.get((round((p[0]+dx)*25), round((p[1]+dz)*25)))
                    if n is not None and math.dist(self.at[n], p) <= .03:
                        return n
            ids[(round(p[0]*25), round(p[1]*25))] = len(self.at)
            self.at.append(p)
            return len(self.at)-1
        for i, r in enumerate(roads):
            s, stops = 0.0, [(0.0, r["line"][0], True)]
            for a, b in zip(r["line"], r["line"][1:]):
                length = math.dist(a, b)
                n = max(1, math.ceil(length/step))
                stops += [(s+length*k/n, (a[0]+(b[0]-a[0])*k/n, a[1]+(b[1]-a[1])*k/n), k == n) for k in range(1, n+1)]
                s += length
            stops += [(d, p, True) for d, p in extra[i] if .02 < d < s-.02]
            stops.sort(key=lambda q: q[0])
            r["stops"] = []
            for _, p, own in stops:
                n = node(p)
                if r["stops"] and r["stops"][-1][0] == n:
                    continue
                r["stops"].append((n, p, own))
            for (a, p, _), (b, q, _) in zip(r["stops"], r["stops"][1:]):
                self.links[a][b] = self.links[b][a] = math.dist(p, q)
            for n, _, _ in r["stops"]:
                self.uses[n].add(i)

    def reach(self, starts, far, allowed=None):
        """{node: (metres, node before it, where it came from)} within `far` of any start."""
        found, queue = {}, [(0.0, n, None, n) for n in starts]
        heapq.heapify(queue)
        while queue:
            d, n, before, start = heapq.heappop(queue)
            if n in found:
                continue
            found[n] = (d, before, start)
            for m, length in self.links[n].items():
                if m not in found and d+length <= far and (allowed is None or m in allowed):
                    heapq.heappush(queue, (d+length, m, n, start))
        return found


def nearest(tree, shapes, p):
    i = int(tree.nearest(p))
    return shapes[i], shapes[i].distance(p)


def find(area, moved=None):
    """Posts that stand in a road, as posts_in_roads.py counts them: one row for each road a post stands in."""
    lines = [LineString(r["line"]) if moved is None else
             LineString([(p[0]+moved.get(n, (0, 0))[0], p[1]+moved.get(n, (0, 0))[1]) for n, p, _ in r["stops"]]) for r in area.roads]
    tree, out = STRtree(lines), []
    for post, p in zip(area.posts, area.post_shapes):
        rows = {}
        for i in tree.query(p, predicate="dwithin", distance=6):
            r = area.roads[int(i)]
            if is_road(r["tags"]) and lines[i].distance(p) < r["half"]+IN_ROAD:
                # (A road is cut at every tile's border: only the nearest piece of it counts.)
                key = r["id"]
                if key not in rows or lines[i].distance(p) < rows[key][0]:
                    rows[key] = (lines[i].distance(p), int(i))
        out += [dict(post=post, road=i) for _, i in rows.values()]
    return out


def plan(area, net, log=print, beside=False):
    """The posts in the way and the shifts that clear them. `beside`: also roads that lie on the ballast (`on_ballast`)."""
    hits = find(area)
    lines = [LineString(r["line"]) for r in area.roads]
    # Where nothing may move: roads crossing a track and mapped bridges, with CROSSING metres of road on either side.
    still, bridge = set(), set()
    for r, line in zip(area.roads, lines):
        if raised(r["tags"]):
            bridge.update(n for n, _, _ in r["stops"])
            continue
        for ri in area.rail_tree.query(line, predicate="intersects"):
            cut = line.intersection(area.rails[int(ri)])
            for c in getattr(cut, "geoms", [cut]):
                q = Point(c.coords[0])
                still.add(min(r["stops"], key=lambda s: math.dist(s[1], (q.x, q.y)))[0])
    crossings, bridges = net.reach(still, CROSSING), net.reach(bridge, CROSSING)
    for h in hits:
        r = area.roads[h["road"]]
        line, p = lines[h["road"]], Point(h["post"])
        s = line.project(p)
        q, a, b = line.interpolate(s), line.interpolate(max(0, s-3)), line.interpolate(min(line.length, s+3))
        h["way"], h["name"], h["class"] = r["id"], r["tags"].get("name", ""), r["tags"].get("highway")
        h["node"] = min(r["stops"], key=lambda k: math.dist(k[1], (q.x, q.y)))[0]
        if raised(r["tags"]) or h["node"] in bridges:
            h["stays"] = "a bridge or another level"
        elif h["node"] in crossings:
            h["stays"] = "the road crosses the line here"
        else:
            rail, _ = nearest(area.rail_tree, area.rails, p)
            foot = rail.interpolate(rail.project(p))
            along = (b.x-a.x, b.y-a.y)
            size = math.hypot(*along)
            normal = (-along[1]/size, along[0]/size)
            away = normal[0]*(p.x-foot.x)+normal[1]*(p.y-foot.y)
            if abs(away) < .5*p.distance(foot):     # the road runs away from the track, not beside it
                h["stays"] = "the road does not run beside the line"
                continue
            h["normal"] = normal if away > 0 else (-normal[0], -normal[1])
            h["offset"] = (p.x-q.x)*h["normal"][0]+(p.y-q.y)*h["normal"][1]+r["half"]
            if h["offset"]+CLEAR > MOST:
                h["stays"] = f"more than {MOST:.0f} m to move"
    if beside:
        hits += on_ballast(area, net, crossings, bridges)
    moved = {}
    clear = {id(h): CLEAR for h in hits}
    for turn in range(400):
        moving = [h for h in hits if "stays" not in h]
        moved = spread(net, moving, clear)
        tree = cKDTree([h["post"] for h in moving]) if moving else None
        wrong = check(area, net, moved)
        blame = {}
        for node, why in wrong:
            far, k = tree.query(net.at[node])
            if far < JOIN+EASE+30:
                h = moving[int(k)]
                blame.setdefault(id(h), (h, why))
                if h.get("ballast"):        # every few metres there is one of these: a whole stretch answers at once
                    for k in tree.query_ball_point(net.at[node], 9+turn*2):
                        if moving[k].get("ballast"):
                            blame.setdefault(id(moving[k]), (moving[k], why))
        if wrong and not blame:
            raise RuntimeError(f"No stretch answers for {wrong[:3]}")
        if not blame:
            break
        for h, why in blame.values():
            if clear[id(h)] > TIGHT and not h.get("ballast"):
                clear[id(h)] = TIGHT
            else:
                h["stays"] = why
        log(f"round {turn+1}: {len(wrong)} points in the way, {len(blame)} posts answer for them", flush=True)
    else:
        raise RuntimeError("the shifts did not settle")
    return hits, moved


BALLAST = 4.75      # from a track's middle to a road's edge: the drawn bank's shoulder, the road's own verge and a hand's breadth


def on_ballast(area, net, crossings, bridges):
    """Rows like a post's for roads that run beside the outermost track with an edge on its ballast: they were drawn as strips."""
    out, seen = [], set()
    for i, r in enumerate(area.roads):
        if raised(r["tags"]) or r["tags"].get("tunnel", "no") != "no" or r["tags"].get("highway") in ("proposed", "construction", "steps"):
            continue
        stops = r["stops"]
        for k, (n, p, _) in enumerate(stops):
            if n in seen or n in crossings or n in bridges:
                continue
            at = Point(p)
            if not len(area.rail_tree.query(at, predicate="dwithin", distance=r["half"]+BALLAST)):
                continue
            seen.add(n)
            rail, far = nearest(area.rail_tree, area.rails, at)
            foot = rail.interpolate(rail.project(at))
            a, b = stops[max(0, k-1)][1], stops[min(len(stops)-1, k+1)][1]
            (rx, rz), (sx, sz) = rail.coords
            size, length = math.dist(a, b), rail.length
            if size < .01 or far < .3 or abs((b[0]-a[0])*(sx-rx)+(b[1]-a[1])*(sz-rz)) < .9*size*length:
                continue
            h = dict(post=(p[0], p[1]), road=i, way=r["id"], name=r["tags"].get("name", ""), ballast=True, node=n,
                     normal=((p[0]-foot.x)/far, (p[1]-foot.y)/far), offset=r["half"]+BALLAST-CLEAR-far)
            h["class"] = r["tags"].get("highway")
            out.append(h)
    return out


def spread(net, moving, clear):
    """{node: (dx, dz)}: full at the posts, straight between posts of one stretch, eased out over EASE beyond."""
    at = {}
    close = set()
    for h in moving:
        if h.get("ballast"):
            close.add(h["node"])
        m = h["offset"]+clear[id(h)]
        d = (h["normal"][0]*m, h["normal"][1]*m)
        if h["node"] not in at or math.hypot(*d) > math.hypot(*at[h["node"]]):
            at[h["node"]] = d
    core = dict(at)
    for n, d in at.items():
        found = net.reach([n], STEP*2.2 if n in close else JOIN)
        for m in found:
            e = at.get(m)
            if e is None or m <= n or d[0]*e[0]+d[1]*e[1] <= 0:
                continue
            total, k = found[m][0], m
            while k is not None:
                t = found[k][0]/total if total else 0
                v = (d[0]+(e[0]-d[0])*t, d[1]+(e[1]-d[1])*t)
                if k not in at and (k not in core or math.hypot(*v) > math.hypot(*core[k])):
                    core[k] = v
                k = found[k][1]
    out = dict(core)
    for n, d in core.items():
        if all(m in core for m in net.links[n]):
            continue
        # Only from the ends and side streets: the inside of a stretch is all in `core`.
        for k, (far, _, _) in net.reach([n], EASE).items():
            if k in core:
                continue
            w = 1-smoothstep(0, EASE, far)
            v = (d[0]*w, d[1]*w)
            if math.hypot(*v) > .01 and (k not in out or math.hypot(*v) > math.hypot(*out[k])):
                out[k] = v
    return out


def check(area, net, moved):
    """[(node, reason)] where the moved roads would meet something they did not meet before."""
    wrong, seen = [], set()
    touched = {i for n in moved for i in net.uses[n]}
    new = {}
    for i in touched:
        r = area.roads[i]
        new[i] = [(p[0]+moved.get(n, (0, 0))[0], p[1]+moved.get(n, (0, 0))[1]) for n, p, _ in r["stops"]]
    for i in touched:
        r = area.roads[i]
        half, drives = r["half"], is_road(r["tags"])
        for k, ((a, p, _), (b, q, _)) in enumerate(zip(r["stops"], r["stops"][1:])):
            if a not in moved and b not in moved:
                continue
            far = max(math.hypot(*moved.get(n, (0, 0))) for n in (a, b))
            node = max((a, b), key=lambda n: math.hypot(*moved.get(n, (0, 0))))
            was, now = LineString([p, q]), LineString([new[i][k], new[i][k+1]])
            if raised(r["tags"]):
                if far > .02: wrong.append((node, "a bridge or another level"))
                continue
            if far > .05:
                for ri in area.rail_tree.query(now, predicate="dwithin", distance=half+RAIL_CLEAR):
                    rail = area.rails[int(ri)]
                    if rail.intersects(was) or rail.distance(now) < rail.distance(was)-.01:
                        wrong.append((node, "the road crosses the line here" if rail.intersects(was) else "a track in the way"));break
            if not drives:
                continue
            for oi in area.obstacle_tree.query(now, predicate="dwithin", distance=half+.4):
                what, shape_, gap = area.obstacles[int(oi)]
                d = shape_.distance(now)
                if d < half+gap and d < shape_.distance(was)-.02:
                    wrong.append((node, what+" in the way"));break
                if d == 0 and shape_.intersection(now.buffer(half)).area > shape_.intersection(was.buffer(half)).area+.3:
                    wrong.append((node, what+" in the way"));break
            for pi in area.post_tree.query(now, predicate="dwithin", distance=half+.05):
                post = area.post_shapes[int(pi)]
                if post.distance(now) < half+.05 and post.distance(now) < post.distance(was)-.01:
                    wrong.append((node, "another post in the way"));break
    return wrong


def shifts(area, net, moved):
    """The new lines: {"x_z": {road id: [[nth, part, [x, z, ...]], ...]}}, tile coordinates in metres."""
    out = defaultdict(lambda: defaultdict(list))
    for i in sorted({i for n in moved for i in net.uses[n]}):
        r = area.roads[i]
        ox, oz = r["tile"][0]*512, r["tile"][1]*512
        flat, stops = [], r["stops"]
        for k, (n, p, own) in enumerate(stops):
            around = [stops[j][0] for j in (k-1, k, k+1) if 0 <= j < len(stops)]
            if not own and not any(j in moved for j in around):
                continue
            d = moved.get(n, (0, 0))
            flat += [round(p[0]+d[0]-ox, 3), round(p[1]+d[1]-oz, 3)]
        out[f"{r['tile'][0]}_{r['tile'][1]}"][r["id"]].append([r["nth"], r["part"], flat])
    return out
