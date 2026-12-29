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
from shapely.geometry import LineString, MultiLineString, Point, Polygon, box, shape
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree
from shapely import affinity
from road_network import build_road_network, junction_aprons, junction_seeds
import shifted_roads

GRADE = .05                 # a lane's ramp; roads of these classes rise less steeply (docs/road-shifts.md)
GRADES = {k+e: .04 for k in ("motorway", "trunk", "primary", "secondary") for e in ("", "_link")}
STEEP = .083                # where the road ends or meets another that must stay on the ground, no steeper than this
FOOT = ("footway", "path", "cycleway", "bridleway", "pedestrian", "steps")
STAIRS = .5                 # a foot bridge comes down by stairs
RAIL_LIFT = 9.6             # road surface over the track's line: girder 2.2 m, 7.4 m clear of it
FOOT_LIFT = 8.0
LEVEL_BEYOND = 12.0         # level over all the tracks and this far beyond the outer ones
UNDER_DECK = 5.0            # a street may pass under what is higher than this
DIP, DIP_RAMP = 150.0, 60.0 # no dip shorter than this on a bridge, on the ramps between two bridges
DRAWN = ROOT/"assets/models/scenery/level-crossings.json"
BANK_SIDE, CUT_SIDE = 1/6, .6   # game/crossing_banks.gd
TRACK_ROOM = 12.0           # a street that does not cross the line ends this far from the track
AIR_GRADE = .11            # a bridge whose road cannot reach the ground at this grade is left out
HIGH_JOIN = 1.5             # a side street that would join a ramp higher than this ends at the foot of its wall
# Half the width of a ramp or deck with its walls (game/road_bridge_works.gd).
WALLS = dict(motorway=6.0, trunk=6.0, primary=5.75, secondary=5.25, tertiary=4.25)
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
UNDERPASS_SHORE = 15.0      # water this near a road under the railway would run into its trench:
UNDERPASS_DRY = .3          # its floor lies this far over the water,
UNDERPASS_GIRDERS = (1.12, 2.0)     # and between it and the girders (rails to their underside: at least, and where rail_bridges.json has no `room`)
UNDERPASS_LEAST = 2.5       # is this much air, or the road ends on both sides of the line
UNDERPASS_STEEP = .2        # such a road climbs back to its ground at this grade, also along the next road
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


ALONG_COS = .9       # a road within about 25 degrees of a rail runs along it, it does not cross it
ALONG_COS_BIG = .975 # a main road can cross the line very flat (an interchange beside it): within 13 degrees
ALONG_SHARE = .5     # a way with this much of its length on the rails is not drawn at all
ALONG_LENGTH = 20.0
STUB_GRADE = .16     # the steepest ramp from a bridge to a road that goes on along the rails
# A mapped bridge of these stays wherever it runs: a flyover can stand over a yard lengthwise.
# A lane's or a path's bridge on the rails is the railway's own bridge, or a slab left alone.
FLYOVERS = {k+e for k in ("motorway", "trunk", "primary", "secondary") for e in ("", "_link")}


def lies_along(p, q, width, rail_lines, rail_tree, reach=1.3, cos=None):
    """Whether this piece of road lies lengthwise on a track (its edge over the sleepers).

    A path or street mapped on top of a track of the game's is a difference between two
    maps, not an overbridge: carried clear of the wires it became a footbridge hundreds of
    metres long over the running line (Kumaranallur, 27 December 2026).
    """
    length = math.hypot(q[0]-p[0], q[1]-p[1])
    if length < .01:
        return False
    middle = Point((p[0]+q[0])*.5, (p[1]+q[1])*.5)
    for ri in rail_tree.query(middle, predicate="dwithin", distance=width*.5+reach):
        (ax, az), (bx, bz) = rail_lines[int(ri)].coords
        rail = math.hypot(bx-ax, bz-az)
        if abs((q[0]-p[0])*(bx-ax)+(q[1]-p[1])*(bz-az)) > (cos or ALONG_COS)*length*rail:
            return True
    return False


def ways_on_track(features, rail_lines, rail_tree):
    """Ways that lie mostly on the rails: {way: (metres on the rails, metres in all)}."""
    lines = [line for _, _, line in features]
    close = {int(i) for i in rail_tree.query(lines, predicate="dwithin", distance=7.0)[0]} if lines else set()
    ways = {features[i][0] for i in close}
    on, total, least = defaultdict(float), defaultdict(float), {}
    for i, (way, tags, line) in enumerate(features):
        bridge = tags.get("bridge", "no") != "no"
        if way not in ways or (bridge and tags.get("highway") in FLYOVERS):
            continue
        least[way] = 5.0 if bridge else ALONG_LENGTH
        total[way] += line.length
        if i not in close:
            continue
        width = WIDTHS.get(tags.get("highway"), DEFAULT_WIDTH)
        points = [line.interpolate(k*line.length/n).coords[0] for n in [max(1, math.ceil(line.length/STEP))] for k in range(n+1)]
        for p, q in zip(points, points[1:]):
            # A path's bridge close beside the track is the walkway of the railway's own bridge.
            if lies_along(p, q, width, rail_lines, rail_tree, 4.0 if tags.get("bridge", "no") != "no" else 1.3):
                on[way] += math.hypot(q[0]-p[0], q[1]-p[1])
    return {w: (on[w], total[w]) for w in on if on[w] >= least[w] and on[w] >= ALONG_SHARE*total[w]}


PASSES = 64
# Scenery of the second line. A tile there replaces the coast's of the same key.
INLAND = ROOT/"data/routes/kerala_inland"


# Scenery of the line north of Ernakulam (R73). Its tiles replace both others'.
NORTH = ROOT/"data/routes/kerala_north"


# The further lines (Palakkad, Nilambur, Guruvayur, Dindigul, Pollachi; `--extension`): their own profile file, read by
# the game only with one of them built. A tile the coast's roots hold as well stays in the main file.
COAST = ROOT/"data/routes/kerala_coast"
DINDIGUL = ROOT/"data/routes/kerala_dindigul"
POLLACHI = ROOT/"data/routes/kerala_pollachi"
# Elevation as game/geographic_data.gd looks it up: the first root that has the tile.
ELEVATION_ROOTS = [COAST, INLAND, NORTH] + [ROOT/f"data/routes/kerala_{n}" for n in ("palakkad", "nilambur", "guruvayur", "dindigul", "pollachi")]


FURTHER = [ROOT/f"data/routes/kerala_{n}" for n in ("palakkad", "nilambur", "guruvayur", "dindigul", "pollachi")]


def tile_paths(source):
    """The tile files of the coast's lines (COAST: with Kottayam and Kozhikode) or of the further lines (DINDIGUL), each
    from the folder the game reads it from: the last line that has it (game/geographic_data.gd inland_keys)."""
    names = {p.name for root in (COAST, INLAND, NORTH) for p in (root/"tiles").glob("*.json")}
    found = {p.name: p for root in [COAST, INLAND, NORTH]+FURTHER for p in (root/"tiles").glob("*.json")}
    return [p for name, p in sorted(found.items()) if (name in names) == (source != DINDIGUL)]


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

        self.bank_rows = []
        for row in json.loads(DRAWN.read_text(encoding="utf8"))["crossings"] if DRAWN.exists() else []:
            for kind in ("banks", "cuts"):
                for path in row.get(kind, []):
                    for a, b in zip(path, path[1:]):
                        if a[:2] != b[:2]:
                            self.bank_rows.append((LineString([a[:2], b[:2]]), a[2], b[2], row["width"]*.5+1.0, CUT_SIDE if kind == "cuts" else None))
        # Roads sunk under a railway bridge, and the stream beside them (gates_at_bridges.py).
        for row in shifted_roads.works().get("dug", []) if WORKS_DUG else []:
            for a, b in zip(row["cut"], row["cut"][1:]):
                if a[:2] != b[:2]:
                    self.bank_rows.append((LineString([a[:2], b[:2]]), a[2], b[2], row["half"], row["side"]))
        self.bank_tree = STRtree([r[0] for r in self.bank_rows]) if self.bank_rows else None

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

    def set_underpasses(self, roads, water_polygons, levels=None):
        """Roads passing under a dry rail-bridge span (station fix, 1 Dec 2026).

        Mirrors game/geographic_earthworks.gd `underpass_roads`: a road, other
        than paths and ways tagged bridge or tunnel, whose line comes within
        UNDERPASS_NEAR of a bridge span's centre line; its crossing C is the
        nearest such point, y_C the rail level there; skipped when C is in water.
        `levels` of the water: beside water the floor stays over it; where that leaves too little room under the girders
        there is no underpass, and the road ends (`drowned`: [(way, C)]).
        """
        water_tree = STRtree(water_polygons) if water_polygons else None
        self.underpass_rows, self.drowned, extra = [], [], []
        sunk = [(row["way"], Point(row["point"][0], row["point"][2])) for row in shifted_roads.works().get("under", [])]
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
            if best is None or any(name == way and best[1].distance(at) < 40 for name, at in sunk):   # (it has a cutting of its own)
                continue
            # The bridge must carry every track the road passes under.
            if any(q.distance(best[1]) <= UNDERPASS_REACH for q in unbridged):
                continue
            if water_tree is not None and any(water_polygons[int(w)].contains(best[1])
                                              for w in water_tree.query(best[1])):
                continue
            if water_tree is not None and levels is not None:
                near = [levels[int(w)] for w in water_tree.query(best[1], predicate="dwithin", distance=UNDERPASS_SHORE)]
                floor = max(near, default=-math.inf)+UNDERPASS_DRY
                if floor > best[2]-self.girders(best[1])-UNDERPASS_LEAST:
                    self.drowned.append((way, best[1]))
                    continue
                if floor+UNDERPASS_DEPTH > best[2]:
                    best = (best[0], best[1], floor+UNDERPASS_DEPTH)
                    extra.append((len(self.underpass_rows), way, line))
            half = UNDERPASS_WIDTHS.get(kind.removesuffix("_link"), 4.5)*.5
            self.underpass_rows.append((line, half, best[1], best[2]))
        # (a sunk road is an underpass as the others for the rules about roads, only its ground is dug elsewhere)
        self.sunk_rows = [(line, at) for name, at in sunk for way, tags, line in roads if way == name and line.distance(at) < 4.0]
        # The cuttings: a road just over the water climbs steeply, and its cutting goes on along the roads it leads into.
        steep = {k for k, _, _ in extra}
        self.trenches = [row+(UNDERPASS_STEEP if k in steep else UNDERPASS_GRADE,) for k, row in enumerate(self.underpass_rows)]
        for k, way, line in extra:
            _, _, crossing, rail_y = self.underpass_rows[k]
            for tags, other in next_roads(way, line, roads, crossing):
                self.trenches.append((other, UNDERPASS_WIDTHS.get(str(tags["highway"]).removesuffix("_link"), 4.5)*.5, crossing, rail_y, UNDERPASS_STEEP))
        self.underpass_tree = STRtree([row[2] for row in self.trenches]) if self.trenches else None

    def girders(self, p, path=ROOT/"assets/open_trackside/works/rail_bridges.json"):
        """How far the girders of the railway bridge at `p` reach below the rails (as the game's Earthworks.girders)."""
        if not hasattr(self, "rooms"):
            self.rooms = {round(r["start"]): r["room"] for r in json.loads(path.read_text(encoding="utf8"))["bridges"] if "room" in r}
        chain = self.nearest(p)[3]
        span = next((b for b in self.bridge_bins[math.floor(chain/500)] if b["start"] <= chain <= b["end"]), None)
        return max(UNDERPASS_GIRDERS[0], self.rooms.get(round(span["start"]), UNDERPASS_GIRDERS[1]) if span else 0)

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
            line, half, crossing, rail_y, grade = self.trenches[int(i)]
            to_c = p.distance(crossing)
            floor = (rail_y-UNDERPASS_DEPTH+grade*max(0.0, to_c-UNDERPASS_FLAT)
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
        return self.road_banks(p, h)+(target-h)*best

    def road_banks(self, p, h):
        """The banks and cuttings of the roads at level crossings, as game/crossing_banks.gd raise() lays them."""
        for i in self.bank_tree.query(p, predicate="dwithin", distance=40.0) if self.bank_tree is not None else ():
            line, y0, y1, half, side = self.bank_rows[int(i)]
            road = y0+(y1-y0)*line.project(p, normalized=True)
            beside = max(0.0, line.distance(p)-half)
            h = min(h, road+beside*side) if side is not None else max(h, road-beside*BANK_SIDE)
        return h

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


def rank(tags):
    return dict(motorway=0, trunk=1, primary=2, secondary=3, tertiary=4, unclassified=5, residential=5,
                living_street=6, service=7).get(str(tags.get("highway", "")).removesuffix("_link"), 9)


def rail_lift(tags):
    return FOOT_LIFT if tags.get("highway") in FOOT else RAIL_LIFT


def propagate(nodes, links, base, seeds, grade=GRADE, grades=None, cut=()):
    """Smallest connected-road uplift satisfying a bounded approach gradient. `grades`: {(a, b): grade} of single
    pieces; `cut`: pieces that carry nothing on."""
    heights = dict(seeds)
    queue = [(-h, node) for node, h in seeds.items()]
    heapq.heapify(queue)
    while queue:
        neg, node = heapq.heappop(queue)
        h = -neg
        if h < heights.get(node, -math.inf)-1e-7:
            continue
        for other, length in links[node]:
            if cut and (node, other) in cut:
                continue
            candidate = h-(grades.get((node, other), grade) if grades else grade)*length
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


def railway_edge_seeds(edges, base, heights, rail_tree, rail_heights, raised=None):
    """Extend real railway flyovers across widened yards."""
    result = {}
    for edge in edges:
        if edge.get("along") or edge.get("beside"):
            continue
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
            floor = max(floor, max(rail_heights[int(ri)])+edge.get("lift", RAIL_LIFT))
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
                     over_rail=lambda a, b: False, stubs=(), grades=None):
    """Bring raised dead-end branches to the ground (station fix, 1 Dec 2026).

    A side road that leaves a raised road at a junction inherits its height and
    descends at GRADE; if it ends first it is left hanging in mid-air. Ramp it
    straight down to the ground at its end when that needs at most `max_grade`,
    otherwise detach it: it stays at ground level and does not climb to the deck.
    `stubs` are ends where the road goes on along a track, on the ground: a branch over the
    rails to such an end is no overbridge, so all of it stays on the ground.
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
        if crossed and d in stubs:
            if junction in fixed:
                # It leads down from a bridge: a ramp to the ground, never a deck with no road to it.
                hj = heights.get(junction, base[junction])
                run = [math.dist(nodes[a], nodes[b]) for a, b in zip(chain, chain[1:])]
                if hj-base[d] <= STUB_GRADE*sum(run):
                    for k, n in enumerate(chain[1:], 1):
                        changed[n] = max(base[n], hj-(hj-base[d])*sum(run[:k])/sum(run))
                continue
            detached.update(path)
            cut.add((junction, chain[1]))
            continue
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
        if drop/run <= max(max_grade, max((grades or {}).get((a, b), 0) for a, b in zip(chain, chain[1:]))):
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


def through_arms(nodes, edges):
    """({node: [(a, b)]}: which piece of road goes on as which, {(node, neighbour): tags})."""
    from road_course import through_pairs

    class Net:
        roads = [dict(id=e["way"], tags=e["tags"], stops=[(e["a"], nodes[e["a"]], True), (e["b"], nodes[e["b"]], True)]) for e in edges]
    tags = {}
    for e in edges:
        tags[e["a"], e["b"]] = tags[e["b"], e["a"]] = e["tags"]
    return through_pairs(Net), tags


def along(start, first, far, links, pairs):
    """[(node, metres)] along the road that goes on from start through `first`."""
    length = {n: dict(own) for n, own in ((start, links[start]),)}
    out, last, here = [], start, first
    s, seen = length[start].get(first), {start, first}
    if s is None:
        return out
    out.append((here, s))
    while s < far:
        on = [b if a == last else a for a, b in pairs.get(here, []) if last in (a, b)]
        if not on or on[0] in seen:
            break
        step = dict(links[here]).get(on[0])
        if step is None:
            break
        last, here = here, on[0]
        seen.add(here)
        s += step
        out.append((here, s))
    return out


def level_over_tracks(groups, nodes, links, pairs, tags, seeds, rail_seeds):
    """One level over every track of a bridge and LEVEL_BEYOND metres past the outer ones."""
    for own in groups:
        todo = {n for n in own if n in seeds}
        while todo:
            start = todo.pop()
            level, zone, queue = seeds[start], {start}, [start]
            foot = all(tags.get((start, o), {}).get("highway") in FOOT for o, _ in links[start])
            beyond = 5.0 if foot else LEVEL_BEYOND
            while queue:
                n = queue.pop()
                for a, b in pairs.get(n, []):
                    for first in (a, b):
                        path = along(n, first, 60.0 if n in own else 0.0, links, pairs)
                        far = max((s for m, s in path if m in own), default=0)
                        for m, s in path:
                            if s <= far or s <= beyond+3:
                                if m not in zone:
                                    zone.add(m)
                                    if m in own:
                                        queue.append(m)
            level = max(seeds[n] for n in zone if n in own)
            for n in zone:
                seeds[n] = max(seeds.get(n, -math.inf), level)
                rail_seeds[n] = max(rail_seeds.get(n, -math.inf), level)
            todo -= zone


def beside(a, b, p, q, cos=.94):
    """Whether two pieces of road run the same way (within 20 degrees)."""
    u, v = (b[0]-a[0], b[1]-a[1]), (q[0]-p[0], q[1]-p[1])
    return abs(u[0]*v[0]+u[1]*v[1]) >= cos*math.hypot(*u)*math.hypot(*v)


def cliffs(edges, nodes, base, heights, most=2.0):
    """The pieces of lanes that would drop more than `most` in a few metres, down the side of a cutting or into an underpass:
    the lane ends at the top and at the foot."""
    level = lambda n: heights.get(n, base[n])
    return [e for e in edges if not e.get("structure") and not e.get("along") and rank(e["tags"]) >= 5 and e["tags"].get("highway") not in FOOT
            and abs(level(e["a"])-level(e["b"])) > most and abs(level(e["a"])-level(e["b"])) > .3*e["length"]]


def islands(edges, links, base, heights, cut, rail_tree, up=3.0):
    """The pieces of a bridge over the railway that stands in the air with all its roads: from no end of it a road reaches the
    ground. (An interchange on a hill that the terrain does not have.)"""
    lift = lambda n: heights.get(n, base[n])-base[n]
    over = {n for e in edges if e.get("structure") and lift(e["a"]) > up and len(rail_tree.query(e["line"], predicate="intersects")) for n in (e["a"], e["b"])}
    lone, seen = set(), set()
    for first in over:
        if first in seen:
            continue
        own, queue, down = {first}, [first], False
        while queue:
            n = queue.pop()
            down = down or lift(n) <= up
            for o, _ in links[n]:
                if o not in own and (n, o) not in cut and (o, n) not in cut:
                    own.add(o)
                    if lift(o) > up:
                        queue.append(o)
                    else:
                        down = True
        seen |= own
        if not down:
            lone |= own
    return [e for e in edges if e["a"] in lone and e["b"] in lone]


def comes_down(over, group, vertices, edges, nodes, links, base, rail_tree, rail_heights, edge_tree):
    """Whether a bridge over the railway has two ends from which a road can reach the ground: the deck past the tracks and
    what goes on from it are long enough for a ramp of AIR_GRADE. The map has decks that end over the tracks, and pieces of
    road a few metres long at the end of a deck."""
    top = max(max(rail_heights[int(k)]) for ei in over for k in rail_tree.query(edges[ei]["line"], predicate="intersects"))+RAIL_LIFT
    tracks = [edges[ei]["line"] for ei in over]
    good = []
    for n in vertices:
        inside = [o for o, _ in links[n] if o in vertices]
        outside = [o for o, _ in links[n] if o not in vertices]
        if len(inside) > 1 and not outside:
            continue
        at = Point(nodes[n])
        need = max(0.0, top-base[n])/AIR_GRADE-min(line.distance(at) for line in tracks)
        far, queue = {n: 0.0}, [n]
        while queue and max(far.values()) < need:
            m = queue.pop()
            for o, length in links[m]:
                if o not in vertices and far[m]+length > far.get(o, -1) and o not in far:
                    far[o] = far[m]+length
                    queue.append(o)
        # (The two halves of one bridge can end a few metres apart in the map: then the other half goes on.)
        if max(far.values()) >= need or any(edges[int(k)]["explicit"] and int(k) not in group
                                            for k in edge_tree.query(at, predicate="dwithin", distance=9.0)):
            good.append(at)
    # (Two ends, not one end with two roads.)
    return any(a.distance(b) > 8 for i, a in enumerate(good) for b in good[:i])


WORKS_DUG = True    # (gates_at_bridges.py: the land before the sunk roads are dug)
GATES = ROOT/"data/terrain/level_crossings.json"


def level_crossings(edges, edge_tree, rail_tree, path=GATES):
    """[(road's line at a level crossing, its place, half the length kept level, {nodes})]. The road there is at the
    height of the rails, also beside a flyover: no ramp reaches it and nothing carries it over the tracks."""
    out = []
    for site in shifted_roads.gates(json.loads(Path(path).read_text(encoding="utf8"))["crossings"]) if Path(path).exists() else []:
        at = Point(site["point"][0], site["point"][2])
        half = site["span"]*.5+8.0
        own = [edges[int(k)] for k in edge_tree.query(at, predicate="dwithin", distance=half+14)]
        own = [e for e in own if not e["explicit"] and e["tags"].get("highway") not in FOOT]
        # The road at the gates: the pieces that come within 4 m of the crossing's middle, and what goes on from them.
        core = [e for e in own if e["line"].distance(at) < 4.0]
        if not core:
            continue
        ends = {n for e in core for n in (e["a"], e["b"])}
        for _ in range(8):
            for e in own:
                if (e["a"] in ends) != (e["b"] in ends) and e["line"].distance(at) < half:
                    ends |= {e["a"], e["b"]}
        for e in own:
            if e["a"] in ends and e["b"] in ends:
                e["beside"] = True
        line = [LineString(e["line"].coords) for e in own if e["a"] in ends and e["b"] in ends]
        out.append((MultiLineString(line), at, half, ends))
    return out


def ends_at_the_line(path=ROOT/"tools/maps/wide_roads.json"):
    """The wide roads that end on both sides of the line: old roads beside their bridge, roads nothing in the map speaks
    for, and those whose gate cannot stand (at a gate that does stand no road is ended). A road that is clear over the
    rails already carries on from a bridge of the map: it does not end, or the bridge would hang in the air."""
    out = {r["way"] for r in json.loads(path.read_text(encoding="utf8"))["roads"] if r["rule"] in ("old", "end", "gate", "bank") and (r.get("clear") or 0) < 5} if path.exists() else set()
    # (and those whose bridge has no room for its ramps: decks_over.py)
    return out | set(json.loads(shifted_roads.DECKS.read_text(encoding="utf8"))["ends"]) if shifted_roads.DECKS.exists() else out


TUNNELS = ROOT/"data/terrain/tunnels.json"
TUNNEL_ROOM = 40.0          # as build_level_crossings.gd: over a tunnel and this far before its mouth a road goes over


def in_tunnel(ground, p, tunnels):
    """The railway is in a tunnel here, or just before its mouth."""
    seg, _, _, chain = ground.nearest(p)
    return not seg.get("depot") and any(t["start"]-TUNNEL_ROOM <= chain <= t["end"]+TUNNEL_ROOM for t in tunnels)


def stop_at_the_line(edges, links, nodes, rail_tree, rail_lines, gates, under, over=lambda p: False, wide=()):
    """Streets that cross the tracks where the map has no bridge, no gate and no railway bridge: [(piece, [places on the
    tracks])]. The street ends TRACK_ROOM before the track. (A main road goes over, and so does a street that is on a
    bridge or between gates a few metres on: a siding beside a level crossing has no gate of its own.) `under`: tree of the places where a road passes under the railway.
    `over`: whether the railway is in a tunnel at a place.
    `wide`: the ways that end although they are wide or a bridge is near (wide_roads.py)."""
    out = []
    bridge = {n for e in edges if e["explicit"] for n in (e["a"], e["b"])} | set(gates)
    for e in edges:
        if e["explicit"] or e["tags"].get("highway") in FOOT or rank(e["tags"]) <= 4 and e["way"] not in wide or (e["a"] in gates and e["b"] in gates):
            continue
        hit = rail_tree.query(e["line"], predicate="intersects")
        if not len(hit):
            continue
        places = [rail_lines[int(k)].intersection(e["line"]).representative_point() for k in hit]
        if all(over(p) for p in places):
            continue
        if under is not None and any(len(under.query(p, predicate="dwithin", distance=14.0)) for p in places):
            continue
        queue, seen, near = [(0.0, e["a"]), (0.0, e["b"])], set(), False
        while queue and not near and e["way"] not in wide:
            s, n = queue.pop()
            seen.add(n)
            near = n in bridge
            queue += [(s+d, o) for o, d in links[n] if o not in seen and s+d < 60]
        if not near:
            out.append((e, [(p.x, p.y) for p in places]))
    return out


def next_roads(way, line, roads, at, near=40.0):
    """[(tags, line)] of the roads on the ground that a road leads into at its ends within `near` of a place (as the game)."""
    out = []
    ends = [p for p in (line.coords[0], line.coords[-1]) if math.dist(p, (at.x, at.y)) < near]
    for other, tags, own in roads:
        if (other != way and str(tags.get("highway", "")) not in UNDERPASS_SKIP and str(tags.get("bridge", "no")) == "no" and str(tags.get("tunnel", "no")) == "no"
                and any(math.dist(p, q) < .3 for p in ends for q in (own.coords[0], own.coords[-1]))):
            out.append((tags, own))
    return out


def ends_by_the_water(edges, edge_tree, way, at, room=TRACK_ROOM):
    """The pieces of road that go when `way` cannot pass under the railway at `at`: what hangs together within `room`, and
    the whole of a bridge that begins there (it would lead nowhere)."""
    near = {int(k) for k in edge_tree.query(at, predicate="dwithin", distance=room)}
    out = {k for k in near if edges[k]["way"] == way}
    ends = {n for k in out for n in (edges[k]["a"], edges[k]["b"])}
    rest = [k for k, e in enumerate(edges) if k not in out and e["tags"].get("highway") not in FOOT and (k in near or e["explicit"])]
    grown = True
    while grown:
        more = [k for k in rest if k not in out and (edges[k]["a"] in ends or edges[k]["b"] in ends)]
        out |= set(more)
        ends |= {n for k in more for n in (edges[k]["a"], edges[k]["b"])}
        grown = bool(more)
    return [edges[k] for k in sorted(out)]


def shut_in(edges, links, nodes, rail_tree):
    """Pieces of road by the tracks with no way out: [[piece]]. All that hangs together is less than 150 m long and
    within 30 m of a track."""
    of, group, out = {}, defaultdict(list), []
    for start in list(links):
        if start in of:
            continue
        of[start] = start
        queue = [start]
        while queue:
            n = queue.pop()
            for o, _ in links[n]:
                if o not in of:
                    of[o] = start
                    queue.append(o)
    for e in edges:
        if not e.get("along") and e["a"] in of and e["tags"].get("highway") not in FOOT:
            group[of[e["a"]]].append(e)
    foot = {of[e["a"]] for e in edges if not e.get("along") and e["a"] in of and e["tags"].get("highway") in FOOT}
    for key, own in group.items():
        if key in foot or sum(e["length"] for e in own) > 150 or any(e["explicit"] for e in own):
            continue
        if all(len(rail_tree.query(Point(nodes[n]), predicate="dwithin", distance=30.0)) for e in own for n in (e["a"], e["b"])):
            out.append(own)
    return out


def steepen(groups, nodes, links, pairs, tags, base, seeds, grades, gates=(), decks=()):
    """A ramp comes down before the road it meets or its own end: steeper than its class where it must, at most AIR_GRADE."""
    changed = {}
    # (`decks`: every bridge; there also the lane that leaves its end beside the road that goes on.)
    beside = [(own, n, [(o, o) for o, _ in links[n] if o not in own and not any(o in q for q in pairs.get(n, []))]) for own in decks for n in own]
    for own, n, ways in [(own, n, pairs.get(n, [])) for own in groups for n in own]+[b for b in beside if b[2]]:
            for a, b in ways:
                for first in (a, b):
                    if first in own and seeds.get(first, 0) >= seeds.get(n, 0):
                        continue
                    path = along(n, first, 320.0, links, pairs)
                    if not path:
                        continue
                    main = tags[n, first]
                    if main.get("highway") in FOOT:
                        continue
                    top, start, room = seeds.get(n, base[n]), 0.0, None
                    for m, s in path:
                        if seeds.get(m, -math.inf) > top-.6:
                            top, start = max(top, seeds[m]), s
                        side = [tags.get((m, o), {}) for o, _ in links[m] if o not in {x for q in pairs.get(m, [])[:1] for x in q}]
                        if any(rank(t) <= min(4, rank(main)) for t in side) or len(links[m]) == 1 or m in gates:
                            room = (m, s)
                            break
                    if room is None:
                        continue
                    m, s = room
                    drop = top-base[m]
                    g = GRADES.get(main.get("highway"), GRADE)
                    run = s-start-8
                    if drop <= g*max(run, .1) or run < 5:
                        continue
                    g = min(AIR_GRADE, drop/run)
                    last = n
                    for k, t in path:
                        grades[last, k] = grades[k, last] = max(grades[last, k], g)
                        changed[last, k] = g
                        last = k
                        if k == m:
                            break
    return changed


def high_joins(heights, base, links, pairs, tags, structure, parted):
    """The side streets that would join a raised road more than HIGH_JOIN up: {(a, b), (b, a)} to take apart."""
    out = set()
    for n, h in heights.items():
        if h-base[n] <= HIGH_JOIN or len(links[n]) < 3:
            continue
        own = pairs.get(n, [])
        if not own:
            continue
        # The road that is up: the pair with a deck in it, else the widest.
        def weight(q):
            return (not any((n, x) in structure for x in q), -max(heights.get(x, base[x])-base[x] for x in q), min(rank(tags.get((n, x), {})) for x in q))
        main = min(own, key=weight)
        for o, _ in links[n]:
            if o in main or (n, o) in structure or (n, o) in parted:
                continue
            side = tags.get((n, o), {})
            if str(side.get("highway", "")).endswith("_link"):
                continue
            # It leads to another bridge: a slip road between two of them, or the arm of an interchange up there.
            path = [n]+[m for m, _ in along(n, o, 150.0, links, pairs)]
            if any((x, y) in structure for x, y in zip(path, path[1:])):
                continue
            if rank(side) <= 4 and rank(side) <= min(rank(tags.get((n, x), {})) for x in main):
                continue            # as big as the ramp's own road: they stay joined, and it rises to meet it
            out |= {(n, o), (o, n)}
    return out


def side_by_side(edges, edge_tree, nodes):
    """[(node, edge)]: the two carriageways of one road keep one level where they run side by side."""
    out = []
    big = [i for i, e in enumerate(edges) if rank(e["tags"]) <= 4 and e["tags"].get("oneway") in ("yes", "-1", "1")]
    ends = {}
    for i in big:
        for n in (edges[i]["a"], edges[i]["b"]):
            ends.setdefault(n, i)
    for n, i in ends.items():
        e, p = edges[i], Point(nodes[n])
        (ax, az), (bx, bz) = e["line"].coords
        for k in edge_tree.query(p, predicate="dwithin", distance=e["width"]+6):
            o = edges[int(k)]
            if o["way"] == e["way"] or n in (o["a"], o["b"]) or rank(o["tags"]) != rank(e["tags"]) or o["tags"].get("oneway") not in ("yes", "-1", "1"):
                continue
            (cx, cz), (dx, dz) = o["line"].coords
            if abs((bx-ax)*(dx-cx)+(bz-az)*(dz-cz)) < .94*e["length"]*o["length"]:
                continue
            t = o["line"].project(p)/max(.01, o["length"])
            if 0 < t < 1:
                out.append((n, o["a"], o["b"], t))
    return out


def twin_seeds(twins, base, heights):
    out = {}
    for n, a, b, t in twins:
        if a not in heights and b not in heights:
            continue
        ha, hb = heights.get(a, base[a]), heights.get(b, base[b])
        h = ha+(hb-ha)*t
        if h > heights.get(n, base[n])+.04 and h-base[n] > .3:
            out[n] = max(out.get(n, -math.inf), h)
    return out


def sunk_edges(edges, nodes):
    """{(a, b)}: the pieces of road that lie in a cutting under a railway bridge (gates_at_bridges.py). They are on the
    ground, but the bridge has to know how high they lie."""
    paths = [(r["way"], LineString([p[:2] for p in r["cut"]])) for r in shifted_roads.works().get("dug", []) if r["kind"] == "road"]
    tree = STRtree([p for _, p in paths]) if paths else None
    out = set()
    for e in edges if tree is not None else ():
        for k in tree.query(e["line"], predicate="dwithin", distance=.5):
            way, path = paths[int(k)]
            if way == e["way"] and all(path.distance(Point(nodes[n])) < .5 for n in (e["a"], e["b"])):
                out.add((e["a"], e["b"]))
    return out


def under_rail_bridges(links, nodes, base, heights, fixed, crossings):
    """A road that passes under a railway bridge is on the ground there, however near the next raised road is: no ramp
    or flood level lifts it into the girders. The same at a level crossing. `crossings`: [(road's line, place, half the
    length that is level)]. {node: height}."""
    tree = STRtree([Point(nodes[n]) for n in heights]) if heights else None
    raised, out = list(heights), {}
    for line, at, *half in crossings:
        half = half[0] if half else 4.0
        if tree is None:
            break
        near = [raised[int(k)] for k in tree.query(at, predicate="dwithin", distance=max(9.0, half))]
        near = [n for n in near if n not in fixed and line.distance(Point(nodes[n])) < .6]
        queue, seen = [(0.0, base[n], n) for n in near], set()
        while queue:
            d, foot, n = heapq.heappop(queue)
            if n in seen or n in fixed:
                continue
            seen.add(n)
            top = max(base[n], foot+max(0.0, d-min(half, 4.0))*STEEP)
            if out.get(n, heights.get(n, base[n])) > top:
                out[n] = top
            elif d > 12:
                continue
            for o, length in links[n]:
                if d+length < 160:
                    heapq.heappush(queue, (d+length, foot, o))
    return out


def no_steps(nodes, links, base, heights, pins, over, gates=()):
    """No road has a step: from one point to the next it climbs AIR_GRADE at most. Near `pins`, the places that have to
    stay on the ground (a level crossing, a road under a railway bridge), what is high comes down to them, except `over`,
    what crosses the tracks. Elsewhere what is low is raised. {node: height}."""
    out, own = {}, dict(heights)
    # A deck that begins where no ramp could lead from the ground here is none: the road stays down.
    over = set(over)
    for n in pins:
        queue, seen = [(0.0, n)], {n}
        while queue:
            s, a = heapq.heappop(queue)
            if a in over and own.get(a, base[a])-own.get(n, base[n]) > .3*s+1:
                chain = [a]
                while chain:
                    b = chain.pop()
                    if b in over:
                        over.discard(b)
                        chain += [o for o, _ in links.get(b, ())]
            for o, length in links.get(a, ()):
                if o not in seen and s+length < 40:
                    seen.add(o)
                    heapq.heappush(queue, (s+length, o))
    queue = [(own.get(n, base[n]), n, 0.0) for n in pins]
    heapq.heapify(queue)
    seen = set()
    while queue:
        top, n, far = heapq.heappop(queue)
        if n in seen:
            continue
        seen.add(n)
        for o, length in links.get(n, ()):
            cap = max(base[o], top+AIR_GRADE*length)
            if o in seen or o in pins or o in over:
                continue
            if own.get(o, base[o]) > cap+.01:
                own[o] = out[o] = cap
            if far+length < 110:
                heapq.heappush(queue, (cap, o, far+length))
    # (A place on the railway's bank, or one where the ground itself has a step, is ramped to as well.)
    seeds = {n: h for n, h in own.items() if n not in pins or n in gates}
    for n in heights:
        for o, length in links.get(n, ()):
            for a in (n, o):
                if a not in seeds and a not in pins and abs(base[n]-base[o]) > .3+AIR_GRADE*length:
                    seeds[a] = base[a]
    into = {(o, n) for n in pins for o, _ in links.get(n, ())}
    raised = propagate(nodes, defaultdict(list, links), base, seeds, grade=AIR_GRADE, cut=into)
    for n, h in raised.items():
        if n not in pins and h > own.get(n, base[n])+.01:
            out[n] = h
    return out


def fill_dips(heights, base, links, pairs, structure):
    """A bridge does not go up and down between the things it crosses: a dip shorter than DIP between two higher places
    is filled, a shorter one (DIP_RAMP) on the ramps between two bridges as well. {node: height}."""
    out = {}
    for n, h in heights.items():
        if h-base[n] < .3 or not pairs.get(n):
            continue
        a, b = max(pairs[n], key=lambda q: ((n, q[0]) in structure)+((n, q[1]) in structure))
        deck = (n, a) in structure or (n, b) in structure
        tops = []
        for first in (a, b):
            best, last = h, n
            for m, s in along(n, first, DIP if deck else DIP_RAMP, links, pairs):
                if m not in heights or s > DIP_RAMP and (last, m) not in structure:
                    break
                best, last = max(best, heights[m]), m
            tops.append(best)
        if min(tops) > h+.05:
            out[n] = min(tops)
    return out


def vertical_curves(links, base, heights, tags):
    """Round every crest and foot: the level is first carried on over the length of the curve and then averaged over
    it, so no point comes to lie lower than it did. Returns {node: height}."""
    def reach(n, far):
        found, queue = {n: 0.0}, [(0.0, n)]
        while queue:
            d, m = heapq.heappop(queue)
            if d > found[m]:
                continue
            for o, length in links[m]:
                if d+length <= far and d+length < found.get(o, math.inf):
                    found[o] = d+length
                    heapq.heappush(queue, (d+length, o))
        return found
    size = {}
    for n in heights:
        own = [tags.get((n, o), {}) for o, _ in links[n]]
        if own and all(t.get("highway") in FOOT for t in own):
            continue                # stairs have edges
        size[n] = 22.0 if own and min(map(rank, own)) <= 3 else 12.0
    near, away = {}, {}
    for n, far in size.items():
        if heights[n]-base[n] < .15:
            continue
        for m, d in reach(n, far*2).items():
            near[m] = max(near.get(m, 0), size[n])
            away[m] = min(away.get(m, math.inf), d)
    level = lambda n: max(base[n], heights.get(n, base[n]))
    balls = {n: reach(n, far) for n, far in near.items()}
    # (Only the raised road is carried on: rough ground beside it stays as it is.)
    wide = {n: max([level(n)]+[heights[m] for m in ball if m in heights and heights[m]-base[m] >= .15]) for n, ball in balls.items()}
    out = {}
    for n, ball in balls.items():
        far = near[n]
        total = weight = 0.0
        for m, d in ball.items():
            w = (1.02-d/far)*sum(length for _, length in links[m])      # (points stand at uneven distances)
            total += w*wide.get(m, level(m))
            weight += w
        if not weight:
            continue
        h = total/weight
        # Fades into the ground at the far end of the foot.
        fade = min(1.0, 2.0-away[n]/far)
        h = level(n)+(max(h, level(n))-level(n))*fade
        if h > base[n]+.01:
            out[n] = h
    return out


def prepare(context, source, output, report_path, context_path, parts=None):
    """`parts`: only write there which streets have to end at the foot of a ramp."""
    ground = Ground(context, source)
    rail_lines, rail_heights = [], []
    for road in context["rails"]:
        for a, b in zip(road["points"], road["points"][1:]):
            if math.hypot(b[0]-a[0], b[2]-a[2]) < .001:
                continue
            rail_lines.append(LineString([(a[0], a[2]), (b[0], b[2])]))
            rail_heights.append((a[1], b[1]))
    rail_tree = STRtree(rail_lines)
    features, waters, water_heights, below = [], [], [], []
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
        for feature in shifted_roads.apply((tx, tz), tile.get("features", [])):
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
                    if tags.get("highway") != "steps" and (tags.get("tunnel", "no") != "no" or float(tags.get("layer", 0)) < 0):
                        below.append(geometry)
                    continue
                for line in getattr(geometry, "geoms", [geometry]):
                    if line.length > .01:
                        features.append((feature["id"], tags, line))
    water_tree = STRtree(waters)
    on_track = ways_on_track(features, rail_lines, rail_tree)
    print(f"On the rails: {len(on_track)} ways not drawn, {sum(v[0] for v in on_track.values()):.0f} m", flush=True)
    nodes, network_edges, junctions = build_road_network(
        [row for row in features if row[0] not in station_walkways and row[0] not in on_track], STEP)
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
                          width=WIDTHS.get(tags.get("highway"), DEFAULT_WIDTH), line=segment, lift=rail_lift(tags), tags=tags,
                          layer=float(tags.get("layer", 0))))
        # Along a track a road stays on the ground: no deck climbs or continues over it.
        if not explicit and not wet and lies_along(p, q, edges[-1]["width"], rail_lines, rail_tree, cos=ALONG_COS_BIG if rank(tags) <= 4 else None):
            edges[-1]["along"] = True
            continue
        # Close beside a track it needs no clearance over it either: it comes down at the
        # ordinary grade instead of being held at wire height for as long as they run together.
        # (The reach takes in the masts: a path 6 m from the line climbed over every one of them.)
        # A mapped bridge beside the line (the road's own bridge over the same river) likewise,
        # unless its deck would stand in the way of a train at rail level.
        edges[-1]["beside"] = (lies_along(p, q, edges[-1]["width"], rail_lines, rail_tree, 6.5)
                               and not (explicit and lies_along(p, q, edges[-1]["width"], rail_lines, rail_tree, 1.9))
                               and not len(rail_tree.query(edges[-1]["line"], predicate="intersects")))
        links[na].append((nb, segment.length));links[nb].append((na, segment.length))
    print(f"Road network: {len(nodes)} vertices, {len(edges)} segments", flush=True)
    edge_tree = STRtree([e["line"] for e in edges])
    aprons = junction_aprons(nodes, network_edges, links, junctions, WIDTHS)
    ground.set_underpasses(features, [w for w, level in zip(waters, water_heights) if level is not None],
                           [level for level in water_heights if level is not None])
    print(f"Underpass roads: {len(ground.underpass_rows)}", flush=True)
    base = [ground.height(Point(p))+.07 for p in nodes]
    # A road with no bridge in the map that ends between the tracks or just past them is no overbridge: it stays on the
    # ground, up to the railway's boundary, also where the road it leaves is raised.
    piece = {}
    for i, e in enumerate(edges):
        piece[e["a"], e["b"]] = piece[e["b"], e["a"]] = i
    between = set()
    for d in list(links):
        if len(links[d]) != 1 or not len(rail_tree.query(Point(nodes[d]), predicate="dwithin", distance=25.0)):
            continue
        last, here, s, chain = None, d, 0.0, []
        while s < 160:
            on = [(o, length) for o, length in links[here] if o != last]
            if len(on) != 1 or (here, on[0][0]) not in piece or edges[piece[here, on[0][0]]]["explicit"]:
                break
            chain.append(piece[here, on[0][0]])
            last, here, s = here, on[0][0], s+on[0][1]
        crossed = [k for k, i in enumerate(chain) if len(rail_tree.query(edges[i]["line"], predicate="intersects"))]
        if crossed:
            between.add(d)
            for i in chain:
                edges[i]["beside"] = True
    print(f"{len(between)} roads end between the tracks: they stay on the ground", flush=True)
    crossings = level_crossings(edges, edge_tree, rail_tree)
    gates = {n for row in crossings for n in row[3]}
    print(f"{len(crossings)} level crossings kept at the height of the rails", flush=True)
    stops = defaultdict(list)       # {way: [(path, room)]}: where it is not drawn
    tunnels = json.loads(TUNNELS.read_text(encoding="utf8"))["tunnels"]
    stopped = stop_at_the_line(edges, links, nodes, rail_tree, rail_lines, gates, STRtree([row[2] for row in ground.underpass_rows]+[row[1] for row in ground.sunk_rows]) if ground.underpass_rows or ground.sunk_rows else None,
                               lambda p: in_tunnel(ground, p, tunnels), ends_at_the_line())
    low = {(way, round(at.x), round(at.y)): ends_by_the_water(edges, edge_tree, way, at) for way, at in ground.drowned}
    for (way, x, z), own in low.items():
        print(f"{way} at {x},{z} has no room between the water and the railway: it ends on both sides ({sorted({e['way'] for e in own})})", flush=True)
    ended = {id(e) for e, _ in stopped} | {id(e) for own in low.values() for e in own}
    wide = {e["way"]: [round(v) for v in nodes[e["a"]]] for e in edges if not e["explicit"] and id(e) not in ended and e["tags"].get("highway") not in FOOT and rank(e["tags"]) <= 4
            and not (e["a"] in gates and e["b"] in gates) and len(rail_tree.query(e["line"], predicate="intersects"))}
    print(f"{len(wide)} wide roads cross with no bridge and no gate in the map, left as they are: {wide}", flush=True)
    apart = set()
    for e, places in stopped:
        e["along"] = True
        apart |= {(e["a"], e["b"]), (e["b"], e["a"])}
        stops[e["way"]] += [([(x-.01, z), (x+.01, z)], TRACK_ROOM-1) for x, z in places]
    for e in [e for own in low.values() for e in own]:
        e.update(along=True, explicit=False, wet=False)     # (no deck is built there either)
        apart |= {(e["a"], e["b"]), (e["b"], e["a"])}
        stops[e["way"]].append(([nodes[e["a"]], nodes[e["b"]]], 2.0))
    links = defaultdict(list, {n: [(o, d) for o, d in own if (n, o) not in apart] for n, own in links.items()})
    scraps = shut_in(edges, links, nodes, rail_tree)
    for own in scraps:
        for e in own:
            e["along"] = True
            stops[e["way"]].append(([nodes[e["a"]], nodes[e["b"]]], 2.0))
    print(f"{len(stopped)} streets end before the track: no bridge and no gate in the map; {len(scraps)} pieces of road shut in between tracks left out", flush=True)
    structural = defaultdict(list)
    for i, edge in enumerate(edges):
        if edge["explicit"] or edge["wet"]:
            structural[edge["a"]].append(i);structural[edge["b"]].append(i)
    used, seeds, rail_seeds, groups, over_tracks, decks = set(), {}, {}, [], [], []
    foot_bridges, in_the_air = set(), set()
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
        # A foot bridge over the railway is built on its own, straight over the tracks (game/road_bridge_works.gd): its way
        # has no rows. Nor has a deck that ends in the air over the tracks, where the map has no more of it.
        on_foot = {ei for ei in group if edges[ei]["tags"].get("highway") in FOOT}
        over = {ei for ei in group if edges[ei]["explicit"] and not edges[ei].get("beside")
                and len(rail_tree.query(edges[ei]["line"], predicate="intersects"))}
        if over & on_foot:
            foot_bridges |= {edges[ei]["way"] for ei in on_foot}        # (its approaches as well)
            for ei in on_foot:
                edges[ei]["along"] = True
            group = [ei for ei in group if ei not in on_foot]
            over -= on_foot
            vertices = {n for ei in group for n in (edges[ei]["a"], edges[ei]["b"])}
            if not group:
                continue
        if over and not comes_down(over, group, vertices, edges, nodes, links, base, rail_tree, rail_heights, edge_tree):
            in_the_air |= {edges[ei]["way"] for ei in group}
            for ei in group:
                edges[ei]["along"] = True
                stops[edges[ei]["way"]].append(([nodes[edges[ei]["a"]], nodes[edges[ei]["b"]]], 2.0))
            continue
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
                if e.get("beside"):
                    continue
                need = -math.inf
                for ri in rail_tree.query(e["line"].buffer(e["width"]*.5+1), predicate="intersects"):
                    ri = int(ri);rail_crossings.add(ri)
                    # Clearance includes contact/messenger wires and deck soffit.
                    need = max(need, max(rail_heights[ri])+e["lift"])
                for n in (e["a"], e["b"]):
                    crossing[n] = max(crossing.get(n, -math.inf), need)
        if explicit:
            decks.append(vertices)
        over_tracks.append({n for n, h in crossing.items() if h > -math.inf})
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
                    if not e["line"].intersects(other["line"]) and beside(nodes[e["a"]], nodes[e["b"]], nodes[other["a"]], nodes[other["b"]]):
                        continue            # a service road along the bridge's foot does not pass under it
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
    print(f"{len(foot_bridges)} foot bridges over the railway without rows; {len(in_the_air)} decks that end over the tracks left out: {sorted(in_the_air)}", flush=True)
    ends, below = 0, STRtree(below)          # (`below`: where a road goes on under the line)
    for e in edges:
        if e["explicit"] or e.get("along") or e["tags"].get("highway") in FOOT or lies_along(nodes[e["a"]], nodes[e["b"]], e["width"], rail_lines, rail_tree, TRACK_ROOM):
            continue
        for n in (e["a"], e["b"]):
            if len({o for o, _ in links[n]}) == 1 and n not in gates and not len(below.query(Point(nodes[n]), predicate="dwithin", distance=1.5)):
                near = [rail_lines[int(k)] for k in rail_tree.query(Point(nodes[n]), predicate="dwithin", distance=TRACK_ROOM-.5)]
                if near:
                    line = min(near, key=lambda r: r.distance(Point(nodes[n])))
                    at = line.interpolate(line.project(Point(nodes[n])))
                    stops[e["way"]].append(([(at.x-.01, at.y), (at.x+.01, at.y)], TRACK_ROOM-1))
                    ends += 1
    print(f"{ends} streets that ended close to a track end {TRACK_ROOM:.0f} m from it", flush=True)
    pairs, arm_tags = through_arms(nodes, edges)
    grades = {}
    for e in edges:
        g = STAIRS if e["tags"].get("highway") in FOOT else GRADES.get(e["tags"].get("highway"), GRADE)
        grades[e["a"], e["b"]] = grades[e["b"], e["a"]] = g
    level_over_tracks(over_tracks, nodes, links, pairs, arm_tags, seeds, rail_seeds)
    steep = steepen(over_tracks, nodes, links, pairs, arm_tags, base, seeds, grades, gates, decks)
    print(f"ramps: {len(steep)} steeper than their class for want of room", flush=True)
    # Side streets stay on the ground under a ramp's wall.
    parted, structure = set(), {(e["a"], e["b"]) for e in edges if e.get("structure")}
    structure |= {(b, a) for a, b in structure}
    for turn in range(8):
        heights = propagate(nodes, links, base, seeds, grades=grades, cut=parted)
        more = high_joins(heights, base, links, pairs, arm_tags, structure, parted)
        if not more:
            break
        parted |= more
    print(f"side streets: {len(parted)//2} end at the foot of a ramp", flush=True)
    way_of = {}
    for e in edges:
        way_of[e["a"], e["b"]] = way_of[e["b"], e["a"]] = e["way"]
    # The network without those joints: everything below sees them apart.
    links = defaultdict(list, {n: [(o, d) for o, d in own if (n, o) not in parted] for n, own in links.items()})
    rail_lifts = propagate(nodes, links, base, rail_seeds, grades=grades)
    twins = side_by_side(edges, edge_tree, nodes)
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
        for node, height in twin_seeds(twins, base, heights).items():
            extra[node] = max(extra.get(node, -math.inf), height)
        railway = railway_edge_seeds(edges, base, rail_lifts, rail_tree, rail_heights, raised=heights)
        railway_edge_nodes.update(railway)
        print(f"clearance pass {iteration+1}: {len(extra)} water/junction and {len(railway)} railway corrections", flush=True)
        if not extra and not railway:
            break
        for node, height in railway.items():
            rail_seeds[node] = max(rail_seeds.get(node, -math.inf), height)
            extra[node] = max(extra.get(node, -math.inf), height)
        for node, height in extra.items():
            seeds[node] = max(seeds.get(node, -math.inf), height)
        heights = propagate(nodes, links, base, seeds, grades=grades)
        rail_lifts = propagate(nodes, links, base, rail_seeds, grades=grades)
    else:
        raise RuntimeError(f"Road clearance constraints did not settle in {PASSES} passes; no profile was written.")
    link_widths = {}
    for edge in edges:
        link_widths[(edge["a"], edge["b"])] = link_widths[(edge["b"], edge["a"])] = edge["width"]
    forks = level_forks(nodes, links, base, heights, link_widths)
    if forks:
        for node, height in forks.items():
            seeds[node] = max(seeds.get(node, -math.inf), height)
        heights = propagate(nodes, links, base, seeds, grades=grades)
    print(f"forks: {len(forks)} nodes levelled with the carriageway they part from", flush=True)
    dips = fill_dips(heights, base, links, pairs, structure)
    for node, height in dips.items():
        seeds[node] = max(seeds.get(node, -math.inf), height)
    heights = propagate(nodes, links, base, seeds, grades=grades)
    print(f"dips on bridges filled: {len(dips)} nodes", flush=True)
    fixed = {n for edge in edges if edge.get("structure") for n in (edge["a"], edge["b"])}
    def over_rail(p, q):
        return len(rail_tree.query(LineString([p, q]).buffer(3.0), predicate="intersects")) > 0
    stub_ends = {n for e in edges if e.get("along") for n in (e["a"], e["b"])} | between
    ramped, detached, cut = settle_dead_ends(nodes, links, base, heights, fixed, over_rail=over_rail,
                                              stubs=stub_ends, grades=grades)
    cut |= parted
    heights.update(ramped)
    for n in detached:
        heights.pop(n, None)
    own = {n: [(o, d) for o, d in near if (n, o) not in cut and (o, n) not in cut] for n, near in links.items()}
    over = set().union(*over_tracks) if over_tracks else set()
    steps = no_steps(nodes, own, base, heights, gates, over, gates)
    heights.update(steps)
    curved = vertical_curves(own, base, heights, arm_tags)
    print(f"vertical curves: {len(curved)} nodes", flush=True)
    heights.update(curved)
    low = under_rail_bridges(own, nodes, base, heights, fixed, [(row[0], row[2]) for row in ground.underpass_rows]+ground.sunk_rows+[row[:3] for row in crossings])
    print(f"under railway bridges and at level crossings: {len(low)} nodes brought down to the ground there", flush=True)
    heights.update(low)
    pins = {n for n, h in low.items() if h <= base[n]+.02 and n not in over} | gates
    more = no_steps(nodes, own, base, heights, pins, over, gates)
    heights.update(more)
    print(f"steps in a road: {len(steps)}+{len(more)} nodes raised or lowered", flush=True)
    left = [(round(abs(max(base[a], heights.get(a, base[a]))-max(base[b], heights.get(b, base[b]))), 2), round(nodes[a][0]), round(nodes[a][1]))
            for a in own for b, d in own[a] if a < b and (a in heights or b in heights)
            and abs(max(base[a], heights.get(a, base[a]))-max(base[b], heights.get(b, base[b]))) > .3+AIR_GRADE*d]
    print(f"steps left: {len(left)} {sorted(left, reverse=True)[:12]}", flush=True)
    print(f"dead ends: {len(ramped)} nodes ramped to the ground, {len(detached)} detached", flush=True)
    rows, biggest, too_low, sunk = [], 0, set(), sunk_edges(edges, nodes)
    print(f"pieces of road sunk under a railway bridge: {len(sunk)}", flush=True)
    for edge in edges:
        a, b = edge["a"], edge["b"]
        if edge.get("along") or (a not in heights and b not in heights and not edge.get("structure") and (a, b) not in sunk):
            continue
        if (a, b) in cut or (b, a) in cut:
            continue
        ha, hb = max(base[a], heights.get(a, base[a])), max(base[b], heights.get(b, base[b]))
        if (a, b) in sunk:      # (a hand over the ground, as every road)
            ha, hb = max(ha, base[a]+.1), max(hb, base[b]+.1)
        # What the map calls a bridge but lies at the height of a train is no bridge over the line: nothing is drawn there.
        if edge.get("structure"):
            hit = rail_tree.query(edge["line"], predicate="intersects")
            if len(hit) and -4.4 < min(ha, hb)-max(max(rail_heights[int(k)]) for k in hit) < 6.0:
                too_low.add(edge["way"])
                continue
        biggest = max(biggest, ha-base[a], hb-base[b])
        rows.append([edge["way"], *nodes[a], round(ha,4), *nodes[b], round(hb,4), int(edge.get("structure", False))])
    print(f"bridges at the height of a train left out: {sorted(too_low)}", flush=True)
    for tx, tz in ground.tiles:
        path = elevation_path(source, tx, tz)
        inputs[path.relative_to(ROOT).as_posix()] = file_digest(path) if path.exists() else None
    for name in ["tools/maps/road_surfaces.py", "tools/maps/road_network.py", "tools/maps/shifted_roads.py", "tools/export_scenery_context.gd", "game/geographic_data.gd",
                 "game/geographic_scenery_chunk.gd",
                 "game/station_precinct_plan.gd", "game/geographic_road_surface.gd", "game/geographic_road_profiles.gd",
                 "game/geographic_road_reservations.gd", "game/geographic_road_junctions.gd", "game/geographic_polygon_difference.gd",
                 "game/geographic_earthworks.gd", "game/geographic_ground_ribbon.gd", "game/geographic_road_support.gd",
                 "game/geographic_shore_cells.gd",
                 "game/geographic_shore_context.gd",
        "game/geographic_formation_support.gd",
                 "game/geographic_road_finishes.gd", "tools/maps/road_finishes.py", "assets/models/scenery/road-finishes.json",
                 "game/road_shifts.gd", "assets/models/scenery/road-shifts.json", "game/crossing_banks.gd", "assets/models/scenery/level-crossings.json",
                 "assets/models/scenery/crossing-works.json", "tools/maps/wide_roads.json", "tools/maps/added_gates.json", "assets/models/scenery/road-decks.json"]:
        inputs[name] = file_digest(ROOT/name)
    result = dict(revision=1, source_sha256=digest.hexdigest(), grade=GRADE,
                  context_sha256=file_digest(context_path), inputs=inputs,
                  tile_names_sha256=hashlib.sha256("\n".join(sorted(p.name for p in (ROOT/"data/routes/kerala_coast/tiles").glob("*.json"))).encode()).hexdigest(),
                  inland_tile_names_sha256=hashlib.sha256("\n".join(sorted(p.name for p in (INLAND/"tiles").glob("*.json"))).encode()).hexdigest(),
                  north_tile_names_sha256=hashlib.sha256("\n".join(sorted(p.name for p in (NORTH/"tiles").glob("*.json"))).encode()).hexdigest(),
                  extension_tile_names_sha256=hashlib.sha256("\n".join(p.name for p in tile_paths(DINDIGUL)).encode()).hexdigest(),
                  note="OSM/SRTM rendering reconstruction; no railway/simulation inputs changed",
                  station_pedestrian_ways=sorted(set(station_walkways) | set(on_track)),  # neither is drawn as a road
                  support_posts=sorted({(round(o[key][0],3),round(o[key][1],3))
                                        for o in context.get("overhead",[]) for key in ("a","b")}),
                  segments=rows)
    if parts is not None:
        for e in cliffs(edges, nodes, base, heights):
            stops[e["way"]].append(([nodes[e["a"]], nodes[e["b"]]], 1.0))
        for e in islands(edges, links, base, heights, cut, rail_tree):
            stops[e["way"]].append(([nodes[e["a"]], nodes[e["b"]]], 2.0))
        # Where streets end at a ramp (road_course.py --cuts): stretches of ramp with the room their walls take, and the
        # ways on the ground that would run into them. Under a deck more than UNDER_DECK up a street goes on.
        lift = lambda n: max(0.0, heights.get(n, base[n])-base[n])
        room = lambda tags: WALLS.get(tags.get("highway"), max(3.75, WIDTHS.get(tags.get("highway"), DEFAULT_WIDTH)*.5+1.6))
        zones, ways = [], defaultdict(set)
        for e in edges:
            a, b = e["a"], e["b"]
            if (a, b) in cut or e.get("along") or e["tags"].get("highway") in FOOT or max(lift(a), lift(b)) < HIGH_JOIN or min(lift(a), lift(b)) > UNDER_DECK:
                continue
            zones.append(([nodes[a], nodes[b]], room(e["tags"])))
        # (A road that is itself a ramp is never cut: it would leave its bridge standing without one.)
        climbs = {e["way"] for e in edges if max(lift(e["a"]), lift(e["b"])) >= HIGH_JOIN and (e["a"], e["b"]) not in cut}
        tree = STRtree([LineString(z[0]).buffer(z[1]) for z in zones])
        for e in edges:
            if e["way"] not in climbs and (max(lift(e["a"]), lift(e["b"])) < .6 or (e["a"], e["b"]) in cut):
                for k in tree.query(e["line"], predicate="intersects"):
                    ways[e["way"]].add(int(k))
        for a, b in sorted(parted):
            if lift(a) < HIGH_JOIN or way_of[a, b] in climbs:
                continue
            own = min(pairs.get(a, []), key=lambda q: -max(lift(x) for x in q), default=None)
            if own is None:
                continue
            path = [nodes[m] for m, _ in along(a, own[0], 20, links, pairs)][::-1]+[nodes[a]]+[nodes[m] for m, _ in along(a, own[1], 20, links, pairs)]
            if len(path) > 1:
                zones.append((path, room(arm_tags[a, own[0]])))
                ways[way_of[a, b]].add(len(zones)-1)
        for way, own in stops.items():
            for zone in own:
                zones.append(zone)
                ways[way].add(len(zones)-1)
        Path(parts).write_text(json.dumps(dict(zones=zones, ways={w: sorted(k) for w, k in ways.items()})), encoding="utf8")
        print(f"{len(ways)} streets to end at a ramp's wall", flush=True)
        return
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
    report["on_the_rails"] = [dict(way=w, on_track=round(a, 1), length=round(b, 1)) for w, (a, b) in sorted(on_track.items())]
    hanging = [(e["way"], *map(round, nodes[n]), round(heights[n]-base[n], 1), len(links[n]), n in fixed) for e in edges if e.get("along") for n in (e["a"], e["b"])
               if heights.get(n, base[n])-base[n] > 1.0]
    report["raised_ends_at_the_rails"] = hanging
    # A bridge's end that stands over 1.5 m up with no other raised piece of road at it.
    drawn = defaultdict(list)
    for edge in edges:
        a, b = edge["a"], edge["b"]
        if not (edge.get("along") or (a, b) in cut or (b, a) in cut or
                (a not in heights and b not in heights and not edge.get("structure"))):
            drawn[a].append(edge);drawn[b].append(edge)
    report["bridge_ends_with_no_road"] = [(drawn[n][0]["way"], *map(round, nodes[n]), round(heights[n]-base[n], 1))
        for n in fixed if n in heights and len(drawn[n]) == 1 and (n in stub_ends or len({o for o, _ in links[n]}) > 1) and heights[n]-base[n] > 1.5]
    print(f"bridge ends with no road: {len(report['bridge_ends_with_no_road'])}", flush=True)
    print(f"raised ends at the rails: {len(hanging)}", flush=True)
    # The gate (tools/verify-road-surfaces.mjs) wants none of them near a line.
    result["raised_ends_near_a_track"] = [r for r in report["bridge_ends_with_no_road"]+[h[:4] for h in hanging]
                                          if r[3] > 3 and len(rail_tree.query(Point(r[1], r[2]), predicate="dwithin", distance=60.0))]
    print(f"raised ends within 60 m of a track: {result['raised_ends_near_a_track']}", flush=True)
    output.write_text(json.dumps(result,separators=(",",":"))+"\n", encoding="utf8")
    report_path.write_text(json.dumps(report,indent=2)+"\n",encoding="utf8")
    print(json.dumps({k:v for k,v in report.items() if k not in ("structures", "junctions")}),flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--context",type=Path,default=ROOT/".local/scenery-context.json")
    parser.add_argument("--source",type=Path,default=ROOT/"data/routes/kerala_coast")
    parser.add_argument("--output",type=Path,default=ROOT/"assets/models/scenery/road-surfaces.json")
    parser.add_argument("--report",type=Path,default=ROOT/".local/road-surfaces-report.json")
    parser.add_argument("--cuts",type=Path,help="write only the streets that end at a ramp, for road_course.py --cuts")
    parser.add_argument("--extension",action="store_true",help="the further lines' own file")
    args = parser.parse_args()
    if args.extension:
        args.source, args.output = DINDIGUL, ROOT/"assets/models/scenery/road-surfaces-extension.json"
        args.report = ROOT/".local/road-surfaces-extension-report.json"
    prepare(json.loads(args.context.read_text(encoding="utf8")),args.source,args.output,args.report,args.context,args.cuts)
