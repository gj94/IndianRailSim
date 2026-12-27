"""Prepare render-only road bridge/approach profiles; never edits railway inputs.

Run tools/export_scenery_context.gd first. Uses the same local Shapely/Numpy
dependencies as the existing map tools. Profiles are reconstruction from OSM,
SRTM and the rendered railway, not surveyed road elevations.
"""
from __future__ import annotations
import argparse
from collections import defaultdict, deque
import hashlib
import heapq
import json
import math
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".local/kerala-route/python"))
from shapely.geometry import LineString, Point, Polygon, box, shape
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree
from shapely import affinity
from road_network import build_road_network, junction_aprons, junction_seeds

GRADE = .075
UNDER_ROAD_CLEARANCE = 6.8  # 5.5 m headroom, girder and soffit over a road beneath a deck
# Ground cut for a road under a dry rail bridge: kept equal to the constants of
# game/geographic_earthworks.gd `underpass` (the game's ground), station fix 1 Dec 2026.
UNDERPASS_NEAR = 6.0
UNDERPASS_DEPTH = 6.4
UNDERPASS_VERGE = 2.0
UNDERPASS_GRADE = .075
UNDERPASS_FLAT = 6.0
UNDERPASS_REACH = 160.0
UNDERPASS_END = 20.0
UNBRIDGED_REACH = 4.0      # a road this near a track without a bridge crosses it: no underpass
UNDERPASS_TRACK_BED = 4.5  # half the track bed a cutting may never take
UNDERPASS_SKIP = ("footway", "path", "steps", "cycleway", "pedestrian", "bridleway", "corridor", "platform")
UNDERPASS_WIDTHS = dict(motorway=10.0, trunk=9.0, primary=8.0, secondary=6.5, tertiary=5.5,
                        residential=4.5, service=3.6, track=2.8)
STEP = 6.0
# Matches game/geographic_road_surface.gd WIDTHS (road class widths, 4 Dec 2026).
WIDTHS = dict(motorway=10, trunk=9, primary=7.5, secondary=6.5, tertiary=5.0,
              unclassified=3.6, residential=3.6, living_street=3.2, service=3.0, footway=1.5, path=1, track=2.6,
              trunk_link=6.5, primary_link=6.0, secondary_link=5.5, tertiary_link=4.5)
DEFAULT_WIDTH = 3.6


def file_digest(path):
    data = path.read_bytes()
    if path.suffix != ".bin":
        data = data.replace(b"\r\n", b"\n")
    return hashlib.sha256(data).hexdigest()


def smoothstep(a, b, value):
    t = max(0, min(1, (value-a)/(b-a)))
    return t*t*(3-2*t)

def station_walkway(tags, geometry, station_tree):
    """Station civil models supply footbridges/stairs; don't add asphalt copies."""
    return (tags.get("highway") in ("footway", "path", "pedestrian")
            and tags.get("bridge", "no") != "no"
            and len(station_tree.query(geometry, predicate="intersects")) > 0)


PASSES = 64
# Scenery of the second line. A tile there replaces the coast's of the same key.
INLAND = ROOT/"data/routes/kerala_inland"


# Scenery of the line north of Ernakulam (R73). Its tiles replace both others'.
NORTH = ROOT/"data/routes/kerala_north"


# The Dindigul and Pollachi lines (`--extension`): their own profile file, read by the game
# only with one of the lines built. A tile the coast's roots hold as well stays in the main file.
COAST = ROOT/"data/routes/kerala_coast"
DINDIGUL = ROOT/"data/routes/kerala_dindigul"
POLLACHI = ROOT/"data/routes/kerala_pollachi"
# Elevation as game/geographic_data.gd looks it up: the first root that has the tile.
ELEVATION_ROOTS = [COAST, INLAND, NORTH] + [ROOT/f"data/routes/kerala_{n}" for n in ("palakkad", "nilambur", "guruvayur", "dindigul", "pollachi")]


def tile_paths(source):
    if source == DINDIGUL:
        held = {p.name for root in (COAST, INLAND, NORTH) for p in (root/"tiles").glob("*.json")}
        found = {p.name: p for root in (DINDIGUL, POLLACHI) for p in (root/"tiles").glob("*.json") if p.name not in held}
        return sorted(found.values(), key=lambda p: p.name)
    extra = {}
    if source == ROOT/"data/routes/kerala_coast":
        for root in (INLAND, NORTH):
            if root.exists(): extra.update({p.name: p for p in (root/"tiles").glob("*.json")})
    return [p for p in sorted((source/"tiles").glob("*.json")) if p.name not in extra] + sorted(extra.values(), key=lambda p: p.name)


def elevation_path(source, tx, tz):
    if source == DINDIGUL:
        paths = [root / f"elevation/{tx}_{tz}.bin" for root in ELEVATION_ROOTS]
        return next((p for p in paths if p.exists()), paths[0])
    path = source / f"elevation/{tx}_{tz}.bin"
    if path.exists() or source != ROOT/"data/routes/kerala_coast": return path
    inland = INLAND / f"elevation/{tx}_{tz}.bin"
    return inland if inland.exists() else NORTH / f"elevation/{tx}_{tz}.bin"


class Ground:
    def __init__(self, context, source):
        self.source = source
        self.tiles = {}
        self.segments = context["ground_segments"]
        self.lines = [LineString([(s["a"][0], s["a"][2]), (s["b"][0], s["b"][2])]) for s in self.segments]
        self.tree = STRtree(self.lines)
        self.zones = context["zones"]
        self.zone_shapes = [Polygon(z["ring"]) for z in self.zones]
        self.zone_tree = STRtree(self.zone_shapes)
        self.station_bins = context["station_bins"]
        self.formation_bins = defaultdict(list)
        for region in context["formation_regions"]:
            for k in range(math.floor((region["start"]-280)/500), math.floor((region["end"]+280)/500)+1):
                self.formation_bins[k].append(region)
        self.bridges = context["bridges"]
        self.bridge_bins = defaultdict(list)
        for span in self.bridges:
            for k in range(math.floor(span["start"]/500), math.floor(span["end"]/500)+1):
                self.bridge_bins[k].append(span)

    def dem(self, x, z):
        key = (math.floor(x/4096), math.floor(z/4096))
        if key not in self.tiles:
            path = elevation_path(self.source, key[0], key[1])
            self.tiles[key] = path.read_bytes() if path.exists() else b""
        data = self.tiles[key]
        if not data:
            return 0.0
        u, v = (x-key[0]*4096)/32, (z-key[1]*4096)/32
        ix, iz = min(127, max(0, math.floor(u))), min(127, max(0, math.floor(v)))
        def at(cx, cz):
            return struct.unpack_from("<h", data, 4+(cz*129+cx)*2)[0]*.1
        return (at(ix, iz)*(1-(u-ix))+at(ix+1, iz)*(u-ix))*(1-(v-iz)) + (at(ix, iz+1)*(1-(u-ix))+at(ix+1, iz+1)*(u-ix))*(v-iz)

    def nearest(self, p):
        i = int(self.tree.nearest(p))
        s, line = self.segments[i], self.lines[i]
        t = line.project(p, normalized=True) if line.length else 0
        return s, line.distance(p), s["a"][1]*(1-t)+s["b"][1]*t, s["s"]*(1-t)+s.get("end_s", s["s"]+line.length)*t

    def set_underpasses(self, roads, water_polygons):
        """Roads passing under a dry rail-bridge span (station fix, 1 Dec 2026).

        Mirrors game/geographic_earthworks.gd `underpass_roads`: a road, other
        than paths and ways tagged bridge or tunnel, whose line comes within
        UNDERPASS_NEAR of a bridge span's centre line; its crossing C is the
        nearest such point, y_C the rail level there; skipped when C is in water.
        """
        water_tree = STRtree(water_polygons) if water_polygons else None
        self.underpass_rows = []
        for way, tags, line in roads:
            kind = str(tags.get("highway", ""))
            if (kind in UNDERPASS_SKIP or str(tags.get("bridge", "no")) != "no"
                    or str(tags.get("tunnel", "no")) != "no"):
                continue
            if not len(self.tree.query(line.buffer(UNDERPASS_NEAR), predicate="intersects")):
                continue
            # As the game: 2 m samples along each segment near the railway; the
            # crossing is the sample nearest a bridged rail (within 6 m), and
            # samples within UNBRIDGED_REACH of a rail without a bridge block it.
            best, unbridged = None, []
            coords = list(line.coords)
            for a, b in zip(coords, coords[1:]):
                length = math.dist(a, b)
                mid = Point((a[0]+b[0])*.5, (a[1]+b[1])*.5)
                if self.nearest(mid)[1] > length*.5+UNDERPASS_NEAR:
                    continue
                count = max(1, math.ceil(length/2.0))
                for k in range(count+1):
                    q = Point(a[0]+(b[0]-a[0])*k/count, a[1]+(b[1]-a[1])*k/count)
                    seg, distance, rail_y, chain = self.nearest(q)
                    if self.rail_bridge(seg, chain):
                        if distance < UNDERPASS_NEAR and (best is None or distance < best[0]):
                            best = (distance, q, rail_y)
                    elif distance < UNBRIDGED_REACH:
                        unbridged.append(q)
            if best is None:
                continue
            # The bridge must carry every track the road passes under.
            if any(q.distance(best[1]) <= UNDERPASS_REACH for q in unbridged):
                continue
            if water_tree is not None and any(water_polygons[int(w)].contains(best[1])
                                              for w in water_tree.query(best[1])):
                continue
            half = UNDERPASS_WIDTHS.get(kind.removesuffix("_link"), 4.5)*.5
            self.underpass_rows.append((line, half, best[1], best[2]))
        self.underpass_tree = STRtree([row[2] for row in self.underpass_rows]) if self.underpass_rows else None

    def rail_bridge(self, seg, chain):
        """As the game's nearest_rail().bridge: a bridge span at this chainage, not a depot road."""
        return not seg.get("depot") and any(b["start"] <= chain <= b["end"] for b in self.bridge_bins[math.floor(chain/500)])

    def underpass(self, p, h, nearest=None):
        """Ground cut under a dry rail bridge for a road passing beneath (as the game's ground)."""
        tree = getattr(self, "underpass_tree", None)
        if tree is None:
            return h
        # Never from under a track that is not on a bridge: its whole flat
        # formation is kept (game: Earthworks.underpass, UNDERPASS_TRACK_BED).
        seg, distance, _, chain = nearest or self.nearest(p)
        if not self.rail_bridge(seg, chain):
            plain = seg.get("depot") or seg.get("yard")
            bed = 12.0 if plain else self.formation_width(chain)
            if distance < max(UNDERPASS_TRACK_BED, bed):
                return h
        for i in tree.query(p, predicate="dwithin", distance=UNDERPASS_REACH):
            line, half, crossing, rail_y = self.underpass_rows[int(i)]
            to_c = p.distance(crossing)
            floor = (rail_y-UNDERPASS_DEPTH+UNDERPASS_GRADE*max(0.0, to_c-UNDERPASS_FLAT)
                     + max(0.0, to_c-(UNDERPASS_REACH-UNDERPASS_END)))
            if floor >= h:
                continue
            h = min(h, floor+max(0.0, line.distance(p)-half-UNDERPASS_VERGE))
        return h

    def height(self, p):
        x, z = p.x, p.y
        h = self.dem(x, z)
        s, distance, rail_y, chain = self.nearest(p)
        width = 12 if s.get("depot") or s.get("yard") else self.formation_width(chain)
        bridge = not s.get("depot") and any(b["start"] <= chain <= b["end"] for b in self.bridge_bins[math.floor(chain/500)])
        h = formation_grade(h, rail_y, distance, width, bridge, s.get("depot") or s.get("yard"))
        h = self.underpass(p, h, (s, distance, rail_y, chain))
        best, target = 0, h
        for i in self.zone_tree.query(p.buffer(14)):
            zone = self.zones[int(i)]
            if zone["halt"]:
                continue
            dx, dz = x-zone["centre"][0], z-zone["centre"][1]
            along = abs(dx*zone["x"][0]+dz*zone["x"][1])-zone["extent"][0]/2
            across = dx*zone["z"][0]+dz*zone["z"][1]
            if across > zone["extent"][1]/2:
                continue
            weight = 1-smoothstep(0, 12, max(along, -across-zone["extent"][1]/2))
            if weight > best:
                best, target = weight, zone["height"]
        return h+(target-h)*best

    def formation_width(self, chain):
        width = 14.0
        for region in self.formation_bins[math.floor(chain/500)]:
            outside = max(region["start"]-chain, chain-region["end"])
            weight = 1-smoothstep(0, 280, outside)
            width = max(width, 14+(region["width"]-14)*weight)
        return width


def formation_grade(natural, rail_y, distance, width, bridge=False, yard=False):
    """Kept in parity with geographic_earthworks.gd; checked against route samples."""
    target = rail_y-.8 if bridge else rail_y-.15
    run = 58 if bridge or yard else max(18, min(90, 12+abs(natural-target)*2.5))
    graded = target+(natural-target)*smoothstep(width, width+run, distance)
    return min(natural, graded) if bridge else graded


def propagate(nodes, links, base, seeds, grade=GRADE):
    """Smallest connected-road uplift satisfying a bounded approach gradient."""
    heights = dict(seeds)
    queue = [(-h, node) for node, h in seeds.items()]
    heapq.heapify(queue)
    while queue:
        neg, node = heapq.heappop(queue)
        h = -neg
        if h < heights.get(node, -math.inf)-1e-7:
            continue
        for other, length in links[node]:
            candidate = h-grade*length
            if candidate > base[other]+.015 and candidate > heights.get(other, -math.inf)+1e-7:
                heights[other] = candidate
                heapq.heappush(queue, (-candidate, other))
    return heights


def water_edge_seeds(edges, base, heights, waters, water_heights, water_tree):
    """Keep an already raised deck's full width clear at its water-side ends.

    The centreline can leave a skewed bank before the outside deck corner does.
    Do not create a new bridge for an ordinary ground road's overlapping verge.
    """
    result = {}
    for edge in edges:
        a, b = edge["a"], edge["b"]
        ha, hb = heights.get(a, base[a]), heights.get(b, base[b])
        if not edge.get("structure") and max(ha-base[a], hb-base[b]) <= 1.2:
            continue
        ribbon = edge["line"].buffer(edge["width"]*.5+.25, cap_style=2)
        levels = [water_heights[int(i)] for i in water_tree.query(ribbon, predicate="intersects")
                  if water_heights[int(i)] is not None and ribbon.intersection(waters[int(i)]).area > .01]
        if not levels:
            continue
        floor = max(levels)+1.2
        for n, h in [(a, ha), (b, hb)]:
            if floor > h+.001:
                result[n] = max(result.get(n, -math.inf), floor)
    return result


def railway_edge_seeds(edges, base, heights, rail_tree, rail_heights, overhead_tree, overhead_heights, raised=None):
    """Extend real railway flyovers across widened yards and their OHE spans."""
    result = {}
    for edge in edges:
        a, b = edge["a"], edge["b"]
        ha, hb = heights.get(a, base[a]), heights.get(b, base[b])
        if max(ha-base[a], hb-base[b]) <= .01:
            if raised is None or (a not in raised and b not in raised):
                continue
            # Any other raised road already above the rails where it passes
            # over them is carried clear of the wires too, rather than left
            # crossing a yard or depot fan a few metres up (station fix).
            ha, hb = raised.get(a, base[a]), raised.get(b, base[b])
            over = [int(ri) for ri in rail_tree.query(edge["line"].buffer(edge["width"]*.5+1, cap_style=2), predicate="intersects")]
            if not over or min(ha, hb) <= max(max(rail_heights[ri]) for ri in over)+.52:
                continue
        ribbon = edge["line"].buffer(edge["width"]*.5+3.0, cap_style=2)
        floor = -math.inf
        for ri in rail_tree.query(ribbon, predicate="intersects"):
            floor = max(floor, max(rail_heights[int(ri)])+10.0)
        for oi in overhead_tree.query(ribbon, predicate="intersects"):
            floor = max(floor, overhead_heights[int(oi)]+.85)
        for n, h in [(a, ha), (b, hb)]:
            if floor > h+.001:
                result[n] = max(result.get(n, -math.inf), floor)
    return result


def bank_interpolation(group, edges, banks, base):
    """Deck level between abutments: straight along the deck, blended by
    inverse distance along the structure where it branches. With no bank, or
    banks at one level, this is the former flat deck at bank height+0.35."""
    vertices = {n for ei in group for n in (edges[ei]["a"], edges[ei]["b"])}
    if not banks:
        flat = max(base[n] for n in vertices)+.35
        return {n: flat for n in vertices}
    adjacency = defaultdict(list)
    for ei in group:
        e = edges[ei]
        adjacency[e["a"]].append((e["b"], e["length"]));adjacency[e["b"]].append((e["a"], e["length"]))
    weight, total = defaultdict(float), defaultdict(float)
    for bank in banks:
        level = base[bank]+.35
        distance, queue = {bank: 0.0}, [(0.0, bank)]
        while queue:
            d, n = heapq.heappop(queue)
            if d > distance.get(n, math.inf):
                continue
            for other, length in adjacency[n]:
                if d+length < distance.get(other, math.inf):
                    distance[other] = d+length
                    heapq.heappush(queue, (d+length, other))
        for n, d in distance.items():
            w = 1/max(d, .001)
            weight[n] += w;total[n] += w*level
    top = max(base[b] for b in banks)+.35
    return {n: (total[n]/weight[n] if weight[n] else top) for n in vertices}


DEAD_END_GRADE = .10   # a raised side road may ramp this steeply to reach the ground (was .15 until 2 Dec 2026: 1 in 7 read as roads climbing for no reason)
DEAD_END_LIFT = .3     # metres above ground that count as left hanging


def settle_dead_ends(nodes, links, base, heights, fixed, max_grade=DEAD_END_GRADE, lift=DEAD_END_LIFT,
                     over_rail=lambda a, b: False):
    """Bring raised dead-end branches to the ground (station fix, 1 Dec 2026).

    A side road that leaves a raised road at a junction inherits its height and
    descends at GRADE; if it ends first it is left hanging in mid-air. Ramp it
    straight down to the ground at its end when that needs at most `max_grade`,
    otherwise detach it: it stays at ground level and does not climb to the deck.
    Returns (changed heights, detached node set, detached junction edges).
    """
    detached, cut = set(), set()
    changed = {}
    neighbours = {n: {o for o, _ in links[n]} for n in links}
    for d in list(heights):
        if len(neighbours.get(d, ())) != 1 or d in fixed or heights[d]-base[d] <= lift:
            continue
        path, prev, cur, junction = [d], None, d, None
        while True:
            nxt = [o for o in neighbours[cur] if o != prev]
            if cur != d and (len(neighbours[cur]) != 2 or cur in fixed):
                junction = cur
                break
            if not nxt or nxt[0] in path:
                break
            prev, cur = cur, nxt[0]
            path.append(cur)
        if junction is None:
            continue
        path.pop()  # the junction keeps its own height
        chain = [junction]+path[::-1]
        # A branch carried over a railway keeps its clearance height there and
        # only ramps down beyond its last crossing; it is never detached.
        crossed = [k for k in range(len(chain)-1) if over_rail(nodes[chain[k]], nodes[chain[k+1]])]
        if crossed:
            if crossed[-1]+1 >= len(chain)-1:
                continue
            chain = chain[crossed[-1]+1:]
            junction, path = chain[0], chain[1:][::-1]
        hj = heights.get(junction, base[junction])
        dist = [0.0]
        for a, b in zip(chain, chain[1:]):
            dist.append(dist[-1]+math.dist(nodes[a], nodes[b]))
        run, drop = dist[-1], hj-base[d]
        if run <= 0 or drop <= lift:
            continue
        if drop/run <= max_grade:
            for n, s in zip(chain[1:], dist[1:]):
                changed[n] = max(base[n], hj-drop*s/run)
        elif not crossed:
            detached.update(path)
            cut.add((junction, chain[1]))
    return changed, detached, cut


FORK_ANGLE = math.radians(45)  # carriageways parting at less than this overlap for metres
FORK_LIFT = 1.2                # only engineered (raised) forks are levelled


def level_forks(nodes, links, base, heights, widths, max_angle=FORK_ANGLE, reach=40.0):
    """Give raised roads that part at a narrow fork one level while they overlap.

    Station fix, 1 Dec 2026 (TVC east flyover): two carriageways leaving one
    node 20 m up fell at different rates, so where their ribbons still overlap
    one stood up to 0.5 m above the other as a wedge (each ribbon is a plane
    along its own axis). Over the overlap length both arms stay level with the
    fork, then fall away. Returns seeds {node: fork height}.
    """
    result = {}
    neighbours = {n: [o for o, _ in links[n]] for n in links}
    for n, h in heights.items():
        arms = neighbours.get(n, [])
        if len(arms) < 3 or h-base[n] <= FORK_LIFT:
            continue
        walks = []
        for first in arms:
            chain, dist, prev, cur = [], 0.0, n, first
            while True:
                dist += math.dist(nodes[prev], nodes[cur])
                if dist > reach:
                    break
                chain.append((cur, dist))
                nxt = [o for o in neighbours.get(cur, []) if o != prev]
                if len(nxt) != 1:
                    break
                prev, cur = cur, nxt[0]
            if chain:
                d = (nodes[first][0]-nodes[n][0], nodes[first][1]-nodes[n][1])
                walks.append((first, math.atan2(d[1], d[0]), chain, widths.get((n, first), 4)))
        for i in range(len(walks)):
            for j in range(i+1, len(walks)):
                fi, ai, ci, wi = walks[i];fj, aj, cj, wj = walks[j]
                angle = abs((ai-aj+math.pi) % (2*math.pi)-math.pi)
                if angle >= max_angle or angle < 1e-3:
                    continue
                length = min(reach, (wi+wj)*.5/math.sin(angle)+2.0)

                for chain in (ci, cj):
                    for node, s in chain:
                        if s > length:
                            break
                        if h > heights.get(node, base[node])+.005:
                            result[node] = max(result.get(node, -math.inf), h)
    return result


def prepare(context, source, output, report_path, context_path):
    ground = Ground(context, source)
    rail_lines, rail_heights = [], []
    for road in context["rails"]:
        for a, b in zip(road["points"], road["points"][1:]):
            if math.hypot(b[0]-a[0], b[2]-a[2]) < .001:
                continue
            rail_lines.append(LineString([(a[0], a[2]), (b[0], b[2])]))
            rail_heights.append((a[1], b[1]))
    rail_tree = STRtree(rail_lines)
    overhead_lines = [LineString([o["a"],o["b"]]) for o in context.get("overhead",[])]
    overhead_heights = [o["height"] for o in context.get("overhead",[])]
    overhead_tree = STRtree(overhead_lines)
    features, waters, water_heights = [], [], []
    station_shapes = [Polygon(p["ring"]) for p in context["platforms"]] + ground.zone_shapes
    station_labels = [p["station"] for p in context["platforms"]] + [z["id"] for z in context["zones"]]
    station_tree = STRtree(station_shapes)
    station_walkways = defaultdict(set)
    digest = hashlib.sha256()
    inputs = {}
    paths = tile_paths(source)
    for path in paths:
        tx, tz = map(int, path.stem.split("_"))
        # Include approach connections well outside the visible 220 m strip.
        if not len(ground.tree.query(box(tx*512-350, tz*512-350, (tx+1)*512+350, (tz+1)*512+350))):
            continue
        raw = path.read_bytes()
        digest.update(path.name.encode());digest.update(raw)
        inputs[path.relative_to(ROOT).as_posix()] = file_digest(path)
        tile = json.loads(raw)
        for feature in tile.get("features", []):
            kind = feature["kind"]
            if kind not in ("road", "water", "stream"):
                continue
            geometry = affinity.translate(shape(feature["geometry"]), tx*512, tz*512)
            if kind == "water":
                if not geometry.is_valid:
                    geometry = geometry.buffer(0)
                if not geometry.is_empty:
                    waters.append(geometry);water_heights.append(feature.get("water_height", 0))
            elif kind == "stream":
                tags = feature["tags"]
                if tags.get("tunnel", "no") != "no" or tags.get("covered") == "yes":
                    continue
                width = 4 if tags.get("waterway") == "river" else 1.2
                waters.append(geometry.buffer(width, cap_style=2))
                water_heights.append(None)
            else:
                tags = feature["tags"]
                if station_walkway(tags, geometry, station_tree):
                    for i in station_tree.query(geometry, predicate="intersects"):
                        station_walkways[feature["id"]].add(station_labels[int(i)])
                if (tags.get("highway") in ("proposed", "construction", "steps") or tags.get("tunnel", "no") != "no"
                        or tags.get("railway") == "platform" or float(tags.get("layer",0)) < 0):
                    continue
                for line in getattr(geometry, "geoms", [geometry]):
                    if line.length > .01:
                        features.append((feature["id"], tags, line))
    water_tree = STRtree(waters)
    nodes, network_edges, junctions = build_road_network(
        [row for row in features if row[0] not in station_walkways], STEP)
    edges, links = [], defaultdict(list)
    for way, tags, na, nb in network_edges:
        p, q = nodes[na], nodes[nb]
        segment = LineString([p, q])
        explicit = tags.get("bridge", "no") != "no"
        wet = [int(i) for i in water_tree.query(segment, predicate="intersects")]
        # A crossing needs the centreline over water, not just its verge.
        wet = [i for i in wet if waters[i].intersection(segment).length > .05]
        levels = [water_heights[i] for i in wet if water_heights[i] is not None]
        edges.append(dict(way=way, a=na, b=nb, length=segment.length, explicit=explicit,
                          wet=bool(wet), water=max(levels) if levels else None,
                          width=WIDTHS.get(tags.get("highway"), DEFAULT_WIDTH), line=segment,
                          layer=float(tags.get("layer", 0))))
        links[na].append((nb, segment.length));links[nb].append((na, segment.length))
    print(f"Road network: {len(nodes)} vertices, {len(edges)} segments", flush=True)
    edge_tree = STRtree([e["line"] for e in edges])
    aprons = junction_aprons(nodes, network_edges, links, junctions, WIDTHS)
    ground.set_underpasses(features, [w for w, level in zip(waters, water_heights) if level is not None])
    print(f"Underpass roads: {len(ground.underpass_rows)}", flush=True)
    base = [ground.height(Point(p))+.07 for p in nodes]
    structural = defaultdict(list)
    for i, edge in enumerate(edges):
        if edge["explicit"] or edge["wet"]:
            structural[edge["a"]].append(i);structural[edge["b"]].append(i)
    used, seeds, rail_seeds, groups = set(), {}, {}, []
    for i, edge in enumerate(edges):
        if i in used or not (edge["explicit"] or edge["wet"]):
            continue
        queue, group = [i], []
        while queue:
            ei = queue.pop()
            if ei in used:
                continue
            used.add(ei);group.append(ei)
            e = edges[ei]
            for node in (e["a"], e["b"]):
                for other in structural[node]:
                    # Adjacent differently named OSM ways are one deck.
                    if other not in used:
                        queue.append(other)
        vertices = {n for ei in group for n in (edges[ei]["a"], edges[ei]["b"])}
        length = sum(edges[ei]["length"] for ei in group)
        explicit = any(edges[ei]["explicit"] for ei in group)
        # A long untagged submerged line is ambiguous. Do not invent a viaduct;
        # renderer will omit its wet fragments and the audit records it.
        if not explicit and length > 100:
            groups.append(dict(kind="unresolved_water",length=round(length,2),ways=sorted({edges[ei]["way"] for ei in group}),
                               centre=[round(sum(nodes[n][axis] for n in vertices)/len(vertices),3) for axis in (0,1)]))
            continue
        banks = [n for n in vertices if any(other not in vertices for other, _ in links[n])]
        floor = max(base[n] for n in (banks or vertices))+.35
        # The deck runs straight between its abutments instead of standing at
        # the highest one's level (station fix: a flyover landing on a hill at
        # one end hung 12 m over the other end's forecourt).
        deck = bank_interpolation(group, edges, banks, base)
        water_floor = -math.inf
        known_water = [edges[ei]["water"] for ei in group if edges[ei]["water"] is not None]
        if known_water:
            water_floor = max(known_water)+1.2
        if any(edges[ei]["wet"] and edges[ei]["water"] is None for ei in group):
            # Open stream geometry follows local ground rather than a surveyed
            # water datum. Leave air below the 0.4 m deck, not a submerged soffit.
            water_floor = max(water_floor, max(base[n] for n in vertices)+1.0)
        floor = max(floor, water_floor)
        rail_crossings = set()
        # Railway clearance is needed over the tracks, not along the whole deck:
        # a long overbridge crests over the railway and falls towards its ends,
        # as real ones do (station fix: a flat deck at wire height pushed its
        # approaches into the Thiruvananthapuram forecourt car park).
        crossing = {}
        if explicit:
            for ei in group:
                e = edges[ei]
                need = -math.inf
                for ri in rail_tree.query(e["line"].buffer(e["width"]*.5+1), predicate="intersects"):
                    ri = int(ri);rail_crossings.add(ri)
                    # Clearance includes contact/messenger wires and deck soffit.
                    need = max(need, max(rail_heights[ri])+10.0)
                for oi in overhead_tree.query(e["line"].buffer(e["width"]*.5+3), predicate="intersects"):
                    need = max(need, overhead_heights[int(oi)]+.85)
                for n in (e["a"], e["b"]):
                    crossing[n] = max(crossing.get(n, -math.inf), need)
        # The former flat deck: every node at the highest requirement. No node
        # is raised above it; the rules above only let parts of the deck fall.
        floor = max([floor]+[crossing[n] for n in crossing])
        if explicit:
            # A lowered deck must still clear mapped roads passing beneath it.
            for ei in group:
                e = edges[ei]
                for oi in edge_tree.query(e["line"].buffer(e["width"]*.5+1), predicate="intersects"):
                    other = edges[int(oi)]
                    if (other["explicit"] or other["layer"] >= e["layer"] or int(oi) in used
                            or {other["a"], other["b"]} & vertices):
                        continue
                    need = min(floor, max(base[other["a"]], base[other["b"]])+UNDER_ROAD_CLEARANCE)
                    for n in (e["a"], e["b"]):
                        crossing[n] = max(crossing.get(n, -math.inf), need)
        for node in vertices:
            seeds[node] = max(seeds.get(node, -math.inf), water_floor, deck[node], base[node],
                              crossing.get(node, -math.inf))
            if rail_crossings:
                rail_seeds[node] = max(rail_seeds.get(node, -math.inf), seeds[node])
        for ei in group:
            edges[ei]["structure"] = True
        groups.append(dict(kind="rail_overbridge" if rail_crossings else ("mapped_bridge" if explicit else "inferred_culvert"),
                           length=round(length,2),height=round(floor,3),ways=sorted({edges[ei]["way"] for ei in group}),
                           centre=[round(sum(nodes[n][axis] for n in vertices)/len(vertices),3) for axis in (0,1)]))
    heights = propagate(nodes, links, base, seeds)
    rail_lifts = propagate(nodes, links, base, rail_seeds)
    # A profile ends on a ground-height node too. Its visual cross-slope blend
    # can otherwise pass through an adjacent, entirely ground-level junction.
    profile_boundaries = {n for edge in edges
                          if edge['a'] in heights or edge['b'] in heights or edge.get('structure')
                          for n in (edge['a'],edge['b'])}
    water_edge_nodes = set()
    railway_edge_nodes = set()
    junction_nodes = set()
    # Sixteen passes settled the coast alone; the hillier inland corridor
    # (R71) chains more bridge approaches together.
    for iteration in range(PASSES):
        extra = water_edge_seeds(edges, base, heights, waters, water_heights, water_tree)
        water_edge_nodes.update(extra)
        level_junctions = junction_seeds(aprons, base, heights, profile_boundaries)
        junction_nodes.update(level_junctions)
        for node, height in level_junctions.items():
            extra[node] = max(extra.get(node, -math.inf), height)
        railway = railway_edge_seeds(edges, base, rail_lifts, rail_tree, rail_heights, overhead_tree, overhead_heights,
                                     raised=heights)
        railway_edge_nodes.update(railway)
        print(f"clearance pass {iteration+1}: {len(extra)} water/junction and {len(railway)} railway corrections", flush=True)
        if not extra and not railway:
            break
        for node, height in railway.items():
            rail_seeds[node] = max(rail_seeds.get(node, -math.inf), height)
            extra[node] = max(extra.get(node, -math.inf), height)
        for node, height in extra.items():
            seeds[node] = max(seeds.get(node, -math.inf), height)
        heights = propagate(nodes, links, base, seeds)
        rail_lifts = propagate(nodes, links, base, rail_seeds)
    else:
        raise RuntimeError(f"Road clearance constraints did not settle in {PASSES} passes; no profile was written.")
    link_widths = {}
    for edge in edges:
        link_widths[(edge["a"], edge["b"])] = link_widths[(edge["b"], edge["a"])] = edge["width"]
    forks = level_forks(nodes, links, base, heights, link_widths)
    if forks:
        for node, height in forks.items():
            seeds[node] = max(seeds.get(node, -math.inf), height)
        heights = propagate(nodes, links, base, seeds)
    print(f"forks: {len(forks)} nodes levelled with the carriageway they part from", flush=True)
    fixed = {n for edge in edges if edge.get("structure") for n in (edge["a"], edge["b"])}
    def over_rail(p, q):
        return len(rail_tree.query(LineString([p, q]).buffer(3.0), predicate="intersects")) > 0
    ramped, detached, cut = settle_dead_ends(nodes, links, base, heights, fixed, over_rail=over_rail)
    heights.update(ramped)
    for n in detached:
        heights.pop(n, None)
    print(f"dead ends: {len(ramped)} nodes ramped to the ground, {len(detached)} detached", flush=True)
    rows, biggest = [], 0
    for edge in edges:
        a, b = edge["a"], edge["b"]
        if a not in heights and b not in heights and not edge.get("structure"):
            continue
        if (a, b) in cut or (b, a) in cut:
            continue
        ha, hb = max(base[a], heights.get(a, base[a])), max(base[b], heights.get(b, base[b]))
        biggest = max(biggest, ha-base[a], hb-base[b])
        rows.append([edge["way"], *nodes[a], round(ha,4), *nodes[b], round(hb,4), int(edge.get("structure", False))])
    for tx, tz in ground.tiles:
        path = elevation_path(source, tx, tz)
        inputs[path.relative_to(ROOT).as_posix()] = file_digest(path) if path.exists() else None
    for name in ["tools/maps/road_surfaces.py", "tools/maps/road_network.py", "tools/export_scenery_context.gd", "game/geographic_data.gd",
                 "game/geographic_scenery_chunk.gd",
                 "game/station_precinct_plan.gd", "game/geographic_road_surface.gd", "game/geographic_road_profiles.gd",
                 "game/geographic_road_reservations.gd", "game/geographic_road_junctions.gd", "game/geographic_polygon_difference.gd",
                 "game/geographic_earthworks.gd", "game/geographic_ground_ribbon.gd", "game/geographic_road_support.gd",
                 "game/geographic_shore_cells.gd",
                 "game/geographic_shore_context.gd",
        "game/geographic_formation_support.gd",
                 "game/geographic_road_finishes.gd", "tools/maps/road_finishes.py", "assets/models/scenery/road-finishes.json"]:
        inputs[name] = file_digest(ROOT/name)
    result = dict(revision=1, source_sha256=digest.hexdigest(), grade=GRADE,
                  context_sha256=file_digest(context_path), inputs=inputs,
                  tile_names_sha256=hashlib.sha256("\n".join(sorted(p.name for p in (ROOT/"data/routes/kerala_coast/tiles").glob("*.json"))).encode()).hexdigest(),
                  inland_tile_names_sha256=hashlib.sha256("\n".join(sorted(p.name for p in (INLAND/"tiles").glob("*.json"))).encode()).hexdigest(),
                  north_tile_names_sha256=hashlib.sha256("\n".join(sorted(p.name for p in (NORTH/"tiles").glob("*.json"))).encode()).hexdigest(),
                  extension_tile_names_sha256=hashlib.sha256("\n".join(p.name for p in tile_paths(DINDIGUL)).encode()).hexdigest(),
                  note="OSM/SRTM rendering reconstruction; no railway/simulation inputs changed",
                  station_pedestrian_ways=sorted(station_walkways),
                  support_posts=sorted({(round(o[key][0],3),round(o[key][1],3))
                                        for o in context.get("overhead",[]) for key in ("a","b")}),
                  segments=rows)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result,separators=(",",":"))+"\n", encoding="utf8")
    report = dict(vertices=len(nodes),edges=len(edges),profile_segments=len(rows),structures=groups,
                  junctions=junctions, connected_junctions=len(junctions),
                  level_junction_nodes=len(junction_nodes),
                  junction_aprons=len(aprons),largest_junction_apron_nodes=max(map(len,aprons),default=0),
                  maximum_junction_apron_span=round(max((math.hypot(
                      max(nodes[n][0] for n in region)-min(nodes[n][0] for n in region),
                      max(nodes[n][1] for n in region)-min(nodes[n][1] for n in region))
                      for region in aprons),default=0),2),
                  water_edge_nodes=len(water_edge_nodes),railway_edge_nodes=len(railway_edge_nodes),
                  dead_end_ramped_nodes=len(ramped),dead_end_detached_nodes=len(detached),
                  clearance_rounds=iteration,maximum_uplift=round(biggest,3),
                  file_bytes=output.stat().st_size,source_sha256=digest.hexdigest())
    report["omitted_station_walkways"] = [
        dict(way=way, stations=sorted(station_walkways[way])) for way in sorted(station_walkways)]
    report_path.write_text(json.dumps(report,indent=2)+"\n",encoding="utf8")
    print(json.dumps({k:v for k,v in report.items() if k not in ("structures", "junctions")}),flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--context",type=Path,default=ROOT/".local/scenery-context.json")
    parser.add_argument("--source",type=Path,default=ROOT/"data/routes/kerala_coast")
    parser.add_argument("--output",type=Path,default=ROOT/"assets/models/scenery/road-surfaces.json")
    parser.add_argument("--report",type=Path,default=ROOT/".local/road-surfaces-report.json")
    parser.add_argument("--extension",action="store_true",help="the Dindigul and Pollachi lines' own file")
    args = parser.parse_args()
    if args.extension:
        args.source, args.output = DINDIGUL, ROOT/"assets/models/scenery/road-surfaces-extension.json"
        args.report = ROOT/".local/road-surfaces-extension-report.json"
    prepare(json.loads(args.context.read_text(encoding="utf8")),args.source,args.output,args.report,args.context)
