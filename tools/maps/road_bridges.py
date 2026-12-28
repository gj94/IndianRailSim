"""Decks, ramps and piers of every raised road: assets/open_trackside/works/road_bridges.json (docs/road-bridges.md).

The road's course and level come from the maps' tiles and road-surfaces*.json. This tool looks at each raised road as a
whole and says what stands there: where the deck is an open span, where a ramp between walls, how wide each side of it is,
and where a pier or an abutment stands and which way it faces. game/road_bridge_works.gd draws it and reads the heights
from the same profiles, so a road that only changes its level a little needs no new file.

Run after road_surfaces.py (also with --extension), with the same Python: tools/maps/road_bridges.py
"""
from __future__ import annotations
import argparse
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".local/kerala-route/python"))
import numpy as np
from shapely.geometry import LineString, Point, Polygon, box, shape
from shapely.strtree import STRtree
from shapely import affinity
import road_surfaces as R
import shifted_roads

OUTPUT = ROOT/"assets/open_trackside/works/road_bridges.json"
WIDTHS, DEFAULT_WIDTH = R.WIDTHS, R.DEFAULT_WIDTH
# Half the width of deck and ramp, out to out, by road class. As road_bridge_works.gd reads them from the file.
HALVES = dict(motorway=6.0, trunk=6.0, primary=5.75, secondary=5.25, tertiary=4.25)
SMALL = 3.75
FOOT = ("footway", "path", "steps", "cycleway", "pedestrian", "bridleway", "corridor")
FOOT_HALF = 1.6
BARRIER = .45
RAISED = 1.2           # as geographic_road_surface.gd: a road this far over the ground is drawn as an engineered deck
DEPTH = 2.2            # road surface to soffit over the railway
TRACK_ROOM = 2.9       # a pier's face from the middle of a track, at least
TRACK_LAND = 5.5       # no ramp nearer to a track than this
STEP = 1.0
DECK, RAMP = 0, 1
CONCRETE, STEEL, TRUSS, SLAB = 0, 1, 2, 3
PIER_TWIN, PIER_HAMMER, PIER_WALL, ABUTMENT, TRESTLE = 0, 1, 2, 3, 4


def half_of(tags):
    kind = str(tags.get("highway", ""))
    if kind in FOOT:
        return FOOT_HALF
    road = WIDTHS.get(kind, DEFAULT_WIDTH)*.5
    return max(HALVES.get(kind, SMALL), road+1.6 if kind.endswith("_link") else 0)


def roll(name, salt=0):
    return int.from_bytes(hashlib.md5(f"{name}/{salt}".encode()).digest()[:4], "big")/2**32


class Map:
    """What the tiles hold round the raised roads."""
    def __init__(self, source, keys):
        self.tags, self.roads, self.water, self.buildings = {}, [], [], []
        for path in R.tile_paths(source):
            tx, tz = map(int, path.stem.split("_"))
            if (tx, tz) not in keys:
                continue
            for f in shifted_roads.apply((tx, tz), json.loads(path.read_bytes()).get("features", [])):
                kind, tags = f["kind"], f["tags"] if "tags" in f else {}
                if kind == "road":
                    self.tags[f["id"]] = tags
                    if (tags.get("highway") in ("proposed", "construction", "steps") or tags.get("tunnel", "no") != "no"
                            or tags.get("railway") == "platform" or float(tags.get("layer", 0)) < 0):
                        continue
                    for line in shifted_roads.pieces(f["geometry"]):
                        points = [(x+tx*512, z+tz*512) for x, z in line]
                        self.roads += [(f["id"], LineString(pair)) for pair in zip(points, points[1:]) if math.dist(*pair) > .01]
                elif kind == "water":
                    g = affinity.translate(shape(f["geometry"]), tx*512, tz*512)
                    self.water.append(g if g.is_valid else g.buffer(0))
                elif kind == "building":
                    g = affinity.translate(shape(f["geometry"]), tx*512, tz*512)
                    self.buildings.append(g if g.is_valid else g.buffer(0))
                elif kind == "stream" and tags.get("tunnel", "no") == "no" and tags.get("covered") != "yes":
                    self.water.append(affinity.translate(shape(f["geometry"]), tx*512, tz*512).buffer(4 if tags.get("waterway") == "river" else 1.2, cap_style=2))
        self.water = [w for w in self.water if not w.is_empty]


def chains(rows, tags):
    """Raised rows joined into whole roads: at a fork the straightest way on. Yields lists of (row, forward)."""
    at = defaultdict(list)
    def key(row, end):
        k = 1 if end == 0 else 4
        return row[k], row[k+1], round(row[k+2], 1)
    for i, row in enumerate(rows):
        at[key(row, 0)].append((i, 0));at[key(row, 1)].append((i, 1))
    def direction(i, end):
        r = rows[i];d = (r[4]-r[1], r[5]-r[2]) if end == 0 else (r[1]-r[4], r[2]-r[5])
        n = math.hypot(*d) or 1
        return d[0]/n, d[1]/n
    foot = [tags.get(r[0], {}).get("highway") in FOOT for r in rows]
    mate = {}
    for ends in at.values():
        pairs = []
        for x in range(len(ends)):
            for y in range(x+1, len(ends)):
                a, b = ends[x], ends[y]
                if a[0] == b[0] or foot[a[0]] != foot[b[0]]:
                    continue
                da, db = direction(*a), direction(*b)
                straight = -(da[0]*db[0]+da[1]*db[1])
                same = rows[a[0]][0] == rows[b[0]][0]
                if straight > (.7 if len(ends) > 2 else -.2):
                    pairs.append((-(straight+(.05 if same else 0)), a, b))
        for _, a, b in sorted(pairs):
            if a not in mate and b not in mate:
                mate[a], mate[b] = b, a
    used, out = set(), []
    order = [i for i in range(len(rows)) if (i, 0) not in mate or (i, 1) not in mate]+list(range(len(rows)))
    for i in order:
        if i in used:
            continue
        end = 0 if (i, 0) not in mate else 1
        chain, here = [], (i, end)
        while here is not None and here[0] not in used:
            used.add(here[0]);chain.append((here[0], here[1] == 0))
            here = mate.get((here[0], 1-here[1]))
        out.append(chain)
    return out


class Chain:
    def __init__(self, rows, chain, base, tags):
        self.rows = [rows[i] for i, _ in chain];self.forward = [f for _, f in chain]
        pts = []
        for (i, f) in chain:
            r = rows[i];a, b = ((r[1], r[2], r[3]), (r[4], r[5], r[6]))
            if not f: a, b = b, a
            if not pts: pts.append(a)
            pts.append(b)
        self.p = np.array([q[:2] for q in pts]);self.y = np.array([q[2] for q in pts])
        self.g = np.array([base(tuple(q[:2])) for q in pts])
        self.s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(self.p, axis=0).T))])
        self.length = float(self.s[-1])
        self.tags = [tags.get(r[0], {}) for r in self.rows]
        self.half = np.array([half_of(t) for t in self.tags])
        self.road = np.array([WIDTHS.get(t.get("highway"), DEFAULT_WIDTH)*.5 for t in self.tags])
        self.foot = self.tags[0].get("highway") in FOOT
        self.name = min(r[0] for r in self.rows)+"/%d" % round(float(self.p[:, 0].min()))

    def at(self, s):
        return np.array([np.interp(s, self.s, self.p[:, 0]), np.interp(s, self.s, self.p[:, 1])])

    def dir(self, s, reach=2.0):
        a, b = self.at(max(0, s-reach)), self.at(min(self.length, s+reach))
        d = b-a;n = math.hypot(*d) or 1
        return d/n

    def edge(self, s):
        return min(len(self.rows)-1, max(0, int(np.searchsorted(self.s, s, side="right"))-1))

    def h(self, s): return float(np.interp(s, self.s, self.y))
    def ground(self, s): return float(np.interp(s, self.s, self.g))


def ring(at, along, half_along, across, half_across):
    a, c = along*half_along, across*half_across
    return Polygon([at-a-c, at+a-c, at+a+c, at-a+c])


def spans(length, bad, prefer, longest, free_ends=(True, True)):
    """Where the piers of a deck `length` long stand (metres from its start); `bad`: what a pier at each metre costs beyond its span."""
    n = int(round(length/STEP))
    if n < 2:
        return []
    step = length/n
    cost = np.full(n+1, np.inf);prev = np.full(n+1, -1);cost[0] = 0
    reach = np.arange(1, n+1)*step
    each = ((reach-prefer)/prefer)**2+np.where(reach > longest, ((reach-longest)/8.0)**2+1.5, 0)+np.where(reach < 7, (7-reach)*.6, 0)+.02
    for j in range(1, n+1):
        i0 = max(0, j-int(110/step))
        c = cost[i0:j]+each[j-np.arange(i0, j)-1]
        k = int(np.argmin(c))
        cost[j], prev[j] = c[k]+(bad[min(len(bad)-1, int(round(j*step/STEP)))] if j < n else 0), i0+k
    out, j = [], prev[n]
    while j > 0:
        out.append(j*step);j = prev[j]
    return out[::-1]


loose = []


def runs_of(flags):
    out, i = [], 0
    while i < len(flags):
        j = i
        while j < len(flags) and flags[j] == flags[i]:
            j += 1
        out.append([i, j, bool(flags[i])]);i = j
    return out


def build(files, context):
    ways, supports, arches, report = defaultdict(list), defaultdict(list), defaultdict(list), []
    loose.clear()
    rails = []
    for road in context["rails"]:
        for a, b in zip(road["points"], road["points"][1:]):
            if math.hypot(b[0]-a[0], b[2]-a[2]) >= .001:
                rails.append((a, b))
    print(f"{len(rails)} pieces of track", flush=True)
    platforms = [Polygon(p["ring"]) for p in context["platforms"]]+[Polygon(z["building"]) for z in context["zones"]]
    platform_tree = STRtree(platforms)
    rail_lines = [LineString([(a[0], a[2]), (b[0], b[2])]) for a, b in rails]
    rail_tree = STRtree(rail_lines)
    for source, path in files:
        ground = R.Ground(context, source)
        data = json.loads(path.read_text())
        walk = set(data["station_pedestrian_ways"])
        memo = {}
        def base(q):
            if q not in memo: memo[q] = ground.height(Point(q))
            return memo[q]
        rows = [r for r in data["segments"] if r[0] not in walk and math.hypot(r[4]-r[1], r[5]-r[2]) > .01
                and (r[7] or max(r[3]-base((r[1], r[2])), r[6]-base((r[4], r[5]))) > RAISED)]
        keys = {(math.floor(r[k]/512)+dx, math.floor(r[k+1]/512)+dz) for r in rows for k in (1, 4) for dx in (-1, 0, 1) for dz in (-1, 0, 1)}
        area = Map(source, keys)
        level = defaultdict(list)
        for r in data["segments"]: level[r[0]].append(r)
        def level_of(way, p):
            best, y = .3, None
            for r in level.get(way, ()):
                if abs(r[1]-p[0]) > 8 and abs(r[4]-p[0]) > 8: continue
                dx, dz = r[4]-r[1], r[5]-r[2];n = dx*dx+dz*dz
                t = max(0, min(1, ((p[0]-r[1])*dx+(p[1]-r[2])*dz)/max(1e-9, n)))
                d = math.hypot(r[1]+dx*t-p[0], r[2]+dz*t-p[1])
                if d < best: best, y = d, r[3]+(r[6]-r[3])*t
            return base((round(float(p[0]), 1), round(float(p[1]), 1)))+.07 if y is None else y
        roads = [r for r in area.roads if r[0] not in walk]
        road_tree = STRtree([r[1] for r in roads]);water_tree = STRtree(area.water) if area.water else None
        cs = [Chain(rows, c, base, area.tags) for c in chains(rows, area.tags)]
        deck_lines, deck_of = [], []
        for ci, c in enumerate(cs):
            for i in range(len(c.rows)):
                deck_lines.append(LineString(c.p[i:i+2]));deck_of.append((ci, i))
        deck_tree = STRtree(deck_lines)
        # Ends in the air that meet nothing: faults of the roads' course, listed for whoever owns it.
        for ci, c in enumerate(cs):
            for x, k in ((0.0, 0), (c.length, -1)):
                if c.y[k]-c.g[k] < 2.5: continue
                tip = Point(c.p[k])
                if any(deck_of[int(i)][0] != ci and abs(cs[deck_of[int(i)][0]].y[deck_of[int(i)][1]]-c.y[k]) < 1.6 for i in deck_tree.query(tip, predicate="dwithin", distance=1.0)): continue
                j = rail_tree.query_nearest(tip, max_distance=2000, return_distance=True)
                loose.append(dict(at=[round(float(v), 1) for v in c.p[k]], way=c.rows[k][0], road=c.tags[k].get("highway"), air=round(float(c.y[k]-c.g[k]), 1),
                                  length=round(c.length), rail=round(float(j[1][0]), 1) if len(j[1]) else None))
        print(f"{path.name}: {len(rows)} raised pieces, {len(cs)} roads, {len(roads)} pieces of road round them", flush=True)
        for ci, c in enumerate(cs):
            one(c, ci, cs, deck_lines, deck_of, deck_tree, rails, rail_lines, rail_tree, platforms, platform_tree,
                roads, road_tree, area.water, water_tree, level_of, ways, supports, arches, report)
    return ways, supports, arches, report


def one(c, ci, cs, deck_lines, deck_of, deck_tree, rails, rail_lines, rail_tree, platforms, platform_tree, roads, road_tree,
        waters, water_tree, level_of, ways, supports, arches, report):
    n = max(1, int(round(c.length/STEP)))
    s = np.linspace(0, c.length, n+1)
    y = np.interp(s, c.s, c.y);air = y-np.interp(s, c.s, c.g)
    p = np.stack([np.interp(s, c.s, c.p[:, 0]), np.interp(s, c.s, c.p[:, 1])], 1)
    d = np.stack([c.dir(v) for v in s]);across = np.stack([-d[:, 1], d[:, 0]], 1)
    edges = np.array([c.edge(v) for v in s])
    half, road = c.half[edges].copy(), c.road[edges]
    # 1. Each side as wide as its class, but never over the next road at the same level.
    sides = []
    middle = LineString(c.p)
    near = [int(i) for i in deck_tree.query(middle.buffer(13), predicate="intersects") if deck_of[int(i)][0] != ci]
    for sign in (1, -1):
        w = half.copy()
        for i in near:
            oc, oi = cs[deck_of[i][0]], deck_of[i][1]
            a, b = oc.p[oi], oc.p[oi+1];ya, yb = oc.y[oi], oc.y[oi+1]
            e = b-a;m = max(1e-9, float(e@e))
            t = np.clip(((p-a)@e)/m, 0, 1)
            q = a+t[:, None]*e
            v = q-p
            gap = np.hypot(v[:, 0], v[:, 1])
            level = np.abs(ya+(yb-ya)*t-y) < 1.6
            side = (v*across).sum(1)*sign
            # Where the two meet, only the side an arm of the other road leaves on is open; one that goes on ahead opens none.
            leaves, ahead = (across@e)*sign/math.sqrt(m), (d@e) > 0
            meets = ((t < 1) & (leaves > np.where(ahead, .35, .08))) | ((t > 0) & (-leaves > np.where(ahead, .08, .35)))
            hit = level & (gap < half+oc.half[oi]+.1) & ((side > gap*.6) | ((gap < .5) & meets))
            w = np.where(hit, np.minimum(w, np.maximum(road, np.where(gap > road+oc.road[oi]+.6, gap*.5-.04, road))), w)
        sides.append(w)
    left, right = sides    # left: towards (-dz, dx)
    # 2. What is under it.
    wide = np.maximum(left, right)
    foot = c.foot
    body = middle.buffer(max(half)+30)
    rail_near = [int(i) for i in rail_tree.query(body, predicate="intersects")]
    tracks = [(rail_lines[i], rails[i]) for i in rail_near if min(rails[i][0][1], rails[i][1][1]) < y.max()-4.0]
    under = []
    own = {r[0] for r in c.rows}
    for i in road_tree.query(middle.buffer(max(half)+1.5), predicate="intersects"):
        way, line = roads[int(i)]
        if way in own and len(own) == 1:
            continue
        hit = line.intersection(middle.buffer(max(half)+1.5))
        if hit.is_empty: continue
        q = hit.interpolate(.5, normalized=True) if hit.geom_type == "LineString" else hit.centroid
        k = int(np.argmin(np.hypot(p[:, 0]-q.x, p[:, 1]-q.y)))
        if y[k]-level_of(way, (q.x, q.y)) > 3.2:
            under.append((line, cs_width(way, c, cs, roads)))
    under_tree = STRtree([u[0] for u in under]) if under else None
    track_tree = STRtree([t[0] for t in tracks]) if tracks else None
    needed = np.zeros(n+1, bool);over = np.zeros(n+1, bool);wet = np.zeros(n+1, bool)
    lines = [LineString([p[k]-across[k]*(right[k]+.2), p[k]+across[k]*(left[k]+.2)]) for k in range(n+1)]
    for k, line in enumerate(lines):
        if track_tree is not None and len(track_tree.query(line, predicate="dwithin", distance=TRACK_LAND)):
            needed[k] = True
            over[k] = len(track_tree.query(line, predicate="dwithin", distance=1.7)) > 0
        if not needed[k] and under_tree is not None:
            needed[k] = any(line.distance(under[int(i)][0]) < under[int(i)][1]+1.2 for i in under_tree.query(line, predicate="dwithin", distance=7))
        if water_tree is not None and len(water_tree.query(line, predicate="intersects")):
            needed[k] = wet[k] = True
        if not needed[k] and air[k] > 3 and len(platform_tree.query(line, predicate="intersects")):
            needed[k] = True
    # 3. Deck or ramp. Walls up to 5 to 7 m, as the embankment's owner chose; then open spans.
    tall = 4.6+2.4*roll(c.name, 1) if not foot else 1.2
    deck = needed | (air > tall)
    for a, b, on in runs_of(deck):
        if not on and (b-a)*STEP < (14 if a > 0 and b <= n else 4): deck[a:b] = True
    for a, b, on in runs_of(deck):
        if on and (b-a)*STEP < 8 and not needed[a:b].any(): deck[a:b] = False
    # A deck reaches a little past what it spans, to an abutment clear of it.
    grown = deck.copy()
    for a, b, on in runs_of(deck):
        if on: grown[max(0, a-2):min(n+1, b+2)] = True
    deck = grown
    style_roll, pier_roll = roll(c.name, 2), roll(c.name, 3)
    old = roll(c.name, 4) < .4
    look = int(old) | int(roll(c.name, 8)*4) << 1 | int(roll(c.name, 9)*4) << 3    # the barrier's age, the concrete's tone, the steel's paint
    any_track = bool(over.any())
    vertex = sorted(set(np.round(np.concatenate([c.s, [s[a] for a, _, _ in runs_of(deck)], s[::6], [c.length]]), 3)))
    for a, b, is_deck in runs_of(deck):
        s0, s1 = s[a] if a else 0.0, s[min(n, b)]
        if s1-s0 < .5: continue
        depth, style, piers = 0.0, CONCRETE, []
        lo = slice(a, min(n+1, b+1))
        if is_deck:
            span_all = s1-s0
            # Which way a pier at each metre faces, and whether it can stand there.
            portals = {}
            faces, bad, why = [], np.zeros(b-a+1, bool), np.zeros(b-a+1, int)
            kinds = PIER_TWIN if pier_roll < .5 or foot else (PIER_HAMMER if pier_roll < .82 else PIER_WALL)
            for k in range(a, min(n, b)+1):
                cap, reach, near_track = across[k], max(left[k], right[k]), INF
                if track_tree is not None:
                    i = track_tree.query_nearest(Point(p[k]), max_distance=26, return_distance=True)
                    if len(i[0]):
                        t = tracks[int(i[0][0])][1];near_track = float(i[1][0])
                        e = np.array([t[1][0]-t[0][0], t[1][2]-t[0][2]]);e = e/np.hypot(*e)
                        sine = abs(float(e[0]*d[k][1]-e[1]*d[k][0]))
                        if sine > .42 and not foot:
                            cap = e if float(e@across[k]) > 0 else -e
                            reach = reach/sine
                faces.append((cap, reach, near_track))
                thick = np.array([-cap[1], cap[0]])
                body_ring = ring(p[k], thick, .75, cap, reach-.3)
                if track_tree is not None and len(track_tree.query(body_ring, predicate="dwithin", distance=TRACK_ROOM)): bad[k-a] = True;why[k-a] = 1
                elif under_tree is not None and any(body_ring.distance(under[int(i)][0]) < under[int(i)][1]+.5 for i in under_tree.query(body_ring, predicate="dwithin", distance=7)): bad[k-a] = True;why[k-a] = 2
                elif len(platform_tree.query(body_ring, predicate="intersects")): bad[k-a] = True;why[k-a] = 3
                if bad[k-a] and not foot:
                    # Two columns beside what lies under, with a longer cap beam: a portal.
                    clear = []
                    for o in np.arange(-reach-3.0, reach+3.01, .5):
                        spot = Point(p[k]+cap*o)
                        if track_tree is not None and len(track_tree.query(spot, predicate="dwithin", distance=TRACK_ROOM+.62)): continue
                        if under_tree is not None and any(spot.distance(under[int(i)][0]) < under[int(i)][1]+1.1 for i in under_tree.query(spot, predicate="dwithin", distance=7)): continue
                        if len(platform_tree.query(spot, predicate="dwithin", distance=.8)): continue
                        clear.append(float(o))
                    low_o, high_o = [o for o in clear if o <= -reach*.2], [o for o in clear if o >= reach*.2]
                    if low_o and high_o:
                        u, v = min(low_o, key=lambda o: abs(o+reach*.55)), min(high_o, key=lambda o: abs(o-reach*.55))
                        crosses = track_tree is not None and len(track_tree.query(LineString([p[k]+cap*u, p[k]+cap*v]), predicate="dwithin", distance=2.6))
                        if not crosses: portals[k-a] = (u, v)
            low = float(np.min(air[lo]))
            big = c.half[c.edge((s0+s1)/2)] >= 5
            prefer = 12.0 if foot else ((24 if big else 18)+8*roll(c.name, 5) if air[lo].max() > 5 else 15+6*roll(c.name, 5))
            piers = spans(span_all, np.array([0 if not bad[k] else 1.2 if k in portals else 80.0 for k in range(len(bad))]), prefer, 26 if foot else 38)
            for k in portals: bad[k] = False
            bounds = [0.0]+piers+[span_all]
            longest = max(q-r for r, q in zip(bounds, bounds[1:]))
            if foot: depth, style = .45, TRUSS
            elif over[lo].any(): depth, style = DEPTH, (STEEL if style_roll < .3 else CONCRETE)
            else:
                depth = min(DEPTH, max(.7, longest/15))
                clear = float(np.percentile(air[lo], 35))
                depth = min(depth, max(.55, clear-(1.0 if wet[lo].any() else 2.6)))
                if depth < 1.0: style = SLAB
            if not foot:
                for r, q in zip(bounds, bounds[1:]):
                    k0, k1 = a+int(r), min(n, a+int(q))
                    turn = abs(math.degrees(math.atan2(d[k0][0]*d[k1][1]-d[k0][1]*d[k1][0], float(d[k0]@d[k1]))))
                    # A span too long for girders hangs from a pair of arches, and so do some of the newer bridges.
                    if over[k0:k1+1].any() and turn < 9 and (q-r > 40 or q-r > 27 and roll(c.name, 6) < .16 and not old):
                        arches[f"{math.floor(c.at(s0+r)[0]/512)}_{math.floor(c.at(s0+r)[1]/512)}"].append(
                            [c.rows[c.edge(s0+(r+q)/2)][0], look | int(roll(c.name, 7) < .5) << 5,
                             [v for t in np.linspace(s0+r, s0+q, max(8, int(round((q-r)/4.5)))+1) for v in corner(c, t, s, left, right)]])
            for x in piers:
                k = min(len(faces)-1, max(0, int(round(x/STEP))))
                cap, reach, near_track = faces[k]
                q = c.at(s0+x)
                sine = max(.4, abs(float(cap[0]*c.dir(s0+x)[1]-cap[1]*c.dir(s0+x)[0])))
                kind = TRESTLE if foot else (PIER_TWIN if kinds == PIER_HAMMER and sine < .94 else kinds)
                put(supports, q, cap, left[min(n, a+k)]/sine, right[min(n, a+k)]/sine, PIER_TWIN if k in portals else kind, depth, c.rows[c.edge(s0+x)][0], look, *portals.get(k, ()))
            for end, x in ((0, s0), (1, s1)):
                k = min(n, a if end == 0 else b)
                q = c.at(min(max(x+(.45 if end == 0 else -.45), 0), c.length))
                if x < .01 or x > c.length-.01:
                    # A road that leaves another bridge in the air needs no wall under the join, nor does one that ends over a track.
                    tip = Point(c.at(x))
                    if any(deck_of[int(i)][0] != ci and abs(cs[deck_of[int(i)][0]].y[deck_of[int(i)][1]]-c.h(x)) < 1.6
                           for i in deck_tree.query(tip, predicate="dwithin", distance=1.0)): continue
                    if track_tree is not None and len(track_tree.query(tip, predicate="dwithin", distance=max(half)+2.6)): continue
                if h_air(c, x) > .9 and not foot:
                    put(supports, q, across[k], left[k], right[k], ABUTMENT, depth, c.rows[c.edge(min(max(x+(.45 if end == 0 else -.45), .01), c.length-.01))][0], look, -1 if end == 0 else 1)
            if over[lo].any():
                km = int(a+np.argmax(over[lo]))
                rails_over = [q-r for r, q in zip(bounds, bounds[1:]) if over[a+int(r):a+int(q)+1].any()]
                report.append(dict(at=[round(float(v), 1) for v in p[km]], way=c.rows[c.edge(s[km])][0], road=c.tags[c.edge(s[km])].get("highway"),
                                   length=round(c.length), deck=round(span_all), rail_span=round(max(rails_over), 1), piers=len(piers),
                                   in_the_way=int(sum(bad[int(round(x/STEP))] for x in piers)), why=[int(why[int(round(x/STEP))]) for x in piers if bad[int(round(x/STEP))]], longest=round(longest, 1)))
        # 4. The road's own pieces with this run's section, cut where the section changes.
        cuts = [v for v in vertex if s0+.02 < v < s1-.02]
        marks = [s0]+cuts+[s1]
        current = None
        for u, v in zip(marks, marks[1:]):
            way = c.rows[c.edge((u+v)/2)][0]
            if current is None or current[0] != way:
                current = [way, [int(not is_deck), style, round(depth, 2), look], []]
                ways[way].append(current[1]+[current[2]])
                current[2] += corner(c, u, s, left, right)
            current[2] += corner(c, v, s, left, right)


# --- Footbridges -----------------------------------------------------------------------------------------------------------

FOOT_UP = 8.2          # floor over the highest rail
FOOT_REACH = 4.7       # the landing's middle from the middle of the outermost track
LANDING, STAIR, STAIR_HALF = 1.7, 18.5, 1.25
OWN = {"w387642178"}   # Pattambi: the station's own footbridge stands 30 m away (station_platform_civil.gd bridge_plan)


def footbridges(context, files):
    """A mapped foot or cycle bridge over the tracks, built as one is: straight across at right angles, with a stair at either
    end beside the line. The map's own line wanders and says nothing of the stairs. Rows by tile: [x0, z0, x1, z1, floor height,
    stair direction at each end (x, z, x, z), look, [trestles, m from the first end]]."""
    out, seen = defaultdict(list), []
    rails = [(a, b) for road in context["rails"] for a, b in zip(road["points"], road["points"][1:]) if math.hypot(b[0]-a[0], b[2]-a[2]) >= .001]
    lines = [LineString([(a[0], a[2]), (b[0], b[2])]) for a, b in rails];tree = STRtree(lines)
    solid = [Polygon(p["ring"]) for p in context["platforms"]]+[Polygon(z["building"]) for z in context["zones"]]
    for source, path in files:
        data = json.loads(path.read_text());walk = set(data["station_pedestrian_ways"])
        found, others = [], []
        raised = [(r[0], LineString([(r[1], r[2]), (r[4], r[5])])) for r in data["segments"] if r[7] and math.hypot(r[4]-r[1], r[5]-r[2]) > .01]
        raised_tree = STRtree([r[1] for r in raised])
        for tile in R.tile_paths(source):
            tx, tz = map(int, tile.stem.split("_"))
            for f in json.loads(tile.read_bytes()).get("features", []):
                t = f.get("tags", {})
                if f["kind"] != "road" or t.get("highway") not in FOOT or t.get("bridge", "no") == "no" or f["id"] in OWN or "ndergr" in t.get("name", ""): continue
                for line in shifted_roads.pieces(f["geometry"]):
                    g = LineString([(x+tx*512, z+tz*512) for x, z in line])
                    if f["id"] in walk: others.append(g);continue
                    hits = [int(i) for i in tree.query(g, predicate="intersects")]
                    if hits: found.append((f["id"], np.mean([g.intersection(lines[i]).centroid.coords[0] for i in hits], axis=0), hits))
        keys = {(math.floor(p[0]/512)+dx, math.floor(p[1]/512)+dz) for _, p, _ in found for dx in (-1, 0, 1) for dz in (-1, 0, 1)}
        area = Map(source, keys)
        road_tree = STRtree([r[1] for r in area.roads])
        blocks = solid+area.buildings+area.water;block_tree = STRtree(blocks)
        for way, centre, hits in sorted(found, key=lambda r: r[0]):
            if any(math.dist(centre, q) < 40 for q in seen) or any(g.distance(Point(centre)) < 40 for g in others): continue
            # A path mapped along a road bridge is that bridge's own footpath.
            if any(area.tags.get(raised[int(i)][0], {}).get("highway", "footway") not in FOOT for i in raised_tree.query(Point(centre), predicate="dwithin", distance=11)):
                print(f"{way} at {centre.round()} is the footpath of a road bridge");continue
            seen.append(centre)
            a, b = rails[hits[0]];along = np.array([b[0]-a[0], b[2]-a[2]]);along /= np.hypot(*along)
            axis = np.array([-along[1], along[0]])
            # The tracks it goes over: the crossed one's neighbours, as long as they lie close.
            ray = LineString([centre-axis*160, centre+axis*160])
            at = sorted((float((np.array(ray.intersection(lines[int(i)]).centroid.coords[0])-centre)@axis), max(rails[int(i)][0][1], rails[int(i)][1][1])) for i in tree.query(ray, predicate="intersects"))
            k = min(range(len(at)), key=lambda i: abs(at[i][0]));lo = hi = k
            while lo > 0 and at[lo][0]-at[lo-1][0] < 15: lo -= 1
            while hi+1 < len(at) and at[hi+1][0]-at[hi][0] < 15: hi += 1
            floor = max(h for _, h in at[lo:hi+1])+FOOT_UP
            def trouble(shape, room):
                n = sum(6.0 for i in tree.query(shape, predicate="dwithin", distance=2.7))
                n += sum(min(4.0, 1+blocks[int(i)].intersection(shape).area) for i in block_tree.query(shape, predicate="intersects"))
                return n+sum(3.0 for i in road_tree.query(shape, predicate="dwithin", distance=room) if area.tags.get(area.roads[int(i)][0], {}).get("highway") not in FOOT)
            ends, stairs, bad = [], [], 0
            for sign, edge in ((-1, at[lo][0]), (1, at[hi][0])):
                best = None
                for more in np.arange(0, 24.1, 1.5):
                    q = centre+axis*(edge+sign*(FOOT_REACH+more))
                    landing = trouble(ring(q, axis, LANDING, along, LANDING), 2.2)
                    for d, extra in ((along, .2*roll(way, 1)), (-along, .1), (axis*sign, 1.5)):
                        side = np.array([-d[1], d[0]])
                        cost = landing+trouble(ring(q+d*(LANDING+STAIR/2), d, STAIR/2, side, STAIR_HALF+.2), 2.2)+extra+more*.12
                        if best is None or cost < best[0]: best = (cost, q, d)
                bad += best[0] > 5;ends.append(best[1]);stairs.append(best[2])
            length = float(np.hypot(*(ends[1]-ends[0])))
            stop = np.array([0.0 if trouble(ring(ends[0]+axis*x, axis, .9, along, 1.7), 1.9) == 0 else 60.0 for x in np.arange(0, length+STEP, STEP)])
            piers = spans(length, stop, 16.0, 26.0)
            tile = f"{math.floor(ends[0][0]/512)}_{math.floor(ends[0][1]/512)}"
            out[tile].append([round(float(v), 2) for v in (*ends[0], *ends[1], floor)]+[round(float(v), 4) for v in (*stairs[0], *stairs[1])]
                             +[int(roll(way, 2)*4), [round(x, 1) for x in piers]])
            print(f"footbridge {way} at {centre.round()}: {hi-lo+1} tracks, {length:.0f} m, {len(piers)} trestles between, {bad} stairs in the way of something", flush=True)
    return out


def corner(c, v, s, left, right):
    q = c.at(v)
    return [round(float(q[0]), 2), round(float(q[1]), 2), round(float(np.interp(v, s, left)), 2), round(float(np.interp(v, s, right)), 2)]


INF = math.inf


def h_air(c, x):
    return c.h(x)-c.ground(x)


_width = {}
def cs_width(way, c, cs, roads):
    if not _width:
        for other in cs:
            for r, w in zip(other.rows, other.road): _width[r[0]] = float(w)
    return _width.get(way, 2.2)


def put(supports, q, cap, left, right, kind, depth, way, look, *more):
    key = f"{math.floor(q[0]/512)}_{math.floor(q[1]/512)}"
    supports[key].append([round(float(q[0]), 2), round(float(q[1]), 2), round(float(cap[0]), 4), round(float(cap[1]), 4),
                          round(float(left), 2), round(float(right), 2), kind, round(depth, 2), way, look, *more])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--context", type=Path, default=ROOT/".local/scenery-context.json")
    parser.add_argument("--report", type=Path, default=ROOT/".local/road-bridges-report.json")
    args = parser.parse_args()
    context = json.loads(args.context.read_text(encoding="utf8"))
    ways, supports, arches, report = build([(R.COAST, ROOT/"assets/models/scenery/road-surfaces.json"),
                                    (R.DINDIGUL, ROOT/"assets/models/scenery/road-surfaces-extension.json")], context)
    foot = footbridges(context, [(R.COAST, ROOT/"assets/models/scenery/road-surfaces.json"), (R.DINDIGUL, ROOT/"assets/models/scenery/road-surfaces-extension.json")])
    near = {}
    for way, runs in ways.items():
        for run in runs:
            for k in range(0, len(run[4]), 4):
                x, z = run[4][k:k+2]
                for tx in {int((x-16)//512), int((x+16)//512)}:
                    for tz in {int((z-16)//512), int((z+16)//512)}:
                        near.setdefault(f"{tx}_{tz}", set()).add(way)
    near = {tile: sorted(near[tile]) for tile in sorted(near)}
    OUTPUT.write_text(json.dumps(dict(source="tools/maps/road_bridges.py", ways=ways, supports=supports, arches=arches, foot=foot, near=near), separators=(",", ":"))+"\n", encoding="utf8", newline="\n")
    args.report.write_text(json.dumps(report, indent=1), encoding="utf8")
    args.report.with_name("road-bridges-loose.json").write_text(json.dumps(sorted(loose, key=lambda r: r["rail"] or 9e9), indent=1), encoding="utf8")
    print(f"{len(loose)} ends in the air, {sum((r['rail'] or 9e9) < 60 for r in loose)} of them within 60 m of a track")
    print(f"{len(ways)} roads, {sum(map(len, supports.values()))} supports, {sum(map(len, arches.values()))} arches, {OUTPUT.stat().st_size/1e6:.1f} MB; "
          f"{len(report)} decks over tracks, {sum(r['in_the_way'] > 0 for r in report)} with a pier in the way, "
          f"{sum(r['rail_span'] > 45 for r in report)} spans over 45 m over a track")


if __name__ == "__main__":
    main()
