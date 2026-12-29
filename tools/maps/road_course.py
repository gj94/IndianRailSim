"""The course of every road near the line: curves instead of corners, square crossings, side streets that meet the road
they join, and nothing on the ballast (docs/road-shifts.md).

The map gives a road as straight pieces between survey points a few to a hundred metres apart. This works out the line
the road is drawn on. It starts from the map's line (with the shifts off the posts and off the ballast), straightens
it over the level crossings, turns side streets that join at a sharp angle, and then lets the whole network settle like
a set of thin rods held to the map by springs: a wide road is a stiff rod, a lane a soft one. Roads stay joined because
they share their points. Whatever would bring a road into a house, a platform, a post or a track is held at the map's
line. The result is written to assets/models/scenery/road-shifts.json; the map data (data/routes) is not changed.

  <python with shapely and scipy> tools/maps/road_course.py [--output=<json>] [--report=<json>]

Run tools/export_scenery_context.gd first, then this, then road_surfaces.py twice (the coast's file and --extension)."""
import argparse
import base64
from collections import Counter, defaultdict
import json
import math
from pathlib import Path
import pickle
import struct
import time
from types import SimpleNamespace
import zlib

import numpy as np
from scipy.sparse import coo_matrix, diags
from scipy.sparse.linalg import splu

from shifted_roads import MORE, gates
from road_shifts import (Map, Net, plan, find, raised, is_road, MOST, ROOT, OUTPUT, LineString, Point, STRtree)

CORRIDOR = 300.0    # roads this near a track (they are drawn to 220 m)
# How stiff a road is: about the length over which a bend is spread, in metres.
STIFF = dict(motorway=16, trunk=13, primary=11, secondary=9, tertiary=7, motorway_link=9, trunk_link=8, primary_link=7,
             secondary_link=6, tertiary_link=5, unclassified=5, residential=4.5, living_street=4, service=3.5,
             track=4, footway=2.5, path=2.5, pedestrian=2.5, cycleway=2.5)
RANK = dict(motorway=0, trunk=1, primary=2, secondary=3, tertiary=4, unclassified=5, residential=5, living_street=6,
            service=7, track=8)
FAR = dict(motorway=6, trunk=6, primary=5, secondary=4.5, tertiary=4)     # the farthest a road leaves the map's line
FAR_LANE = 3.0
SIDE_ANGLE = 58.0   # a side street that joins at less than this is turned
SIDE_LEAST = 12.0   # below this it runs beside the road it joins: left alone
CROSS_ANGLE = 68.0  # a level crossing sharper than this is turned
CROSS_TURN = 26.0   # by no more than this
CROSS_STRAIGHT = 10.0   # straight for this long beyond the outer rails
PAST_BARRIER = 2.5     # and at least this far past each barrier
DECK_BEND = 12.0       # degrees within 20 m: a bridge over the tracks that turns more is spread out
DECK_BEND_ADDED = 8.0  # the same on a bridge that the map has not (decks_over.py)
DECK_NEAR = 40.0       # within this of the outer tracks
DECK_REACH = 100.0     # over this length of road beyond the outer tracks
DECK_LEFT = {"w256080313b", "w378516707"}   # but these are left: a hairpin follows, and one long curve would close it up
DECK_FAR = 7.0         # and may leave the map's line by this for it
DECK_STRAIGHT = 14.0    # an overbridge runs straight this far beyond the outer tracks
TURN = math.radians(5.0)    # the drawn line bends by no more than this at one point


def kind(tags):
    return tags.get("highway", "")


def rank(tags):
    return RANK.get(kind(tags).removesuffix("_link"), 9)


def through_pairs(net):
    """{node: [(a, b)]}: which arms go on into which at each point. The rest end there."""
    arms = defaultdict(list)
    for i, r in enumerate(net.roads):
        stops = r["stops"]
        for k, (n, p, _) in enumerate(stops):
            for j in (k-1, k+1):
                if 0 <= j < len(stops):
                    m, q, _ = stops[j]
                    arms[n].append((m, i, math.atan2(q[1]-p[1], q[0]-p[0])))
    out = {}
    for n, found in arms.items():
        seen, own = set(), []
        for a in found:             # the same piece of road can be in two tiles
            if a[0] not in seen:
                seen.add(a[0])
                own.append(a)
        pairs = []
        for x in range(len(own)):
            for y in range(x+1, len(own)):
                a, b = own[x], own[y]
                turn = abs(math.degrees((a[2]-b[2]+math.pi) % (2*math.pi)-math.pi))
                turn = 180-turn
                ra, rb = net.roads[a[1]], net.roads[b[1]]
                if len(own) == 2:
                    limit = 125
                else:
                    limit = 80 if ra["id"] == rb["id"] else 50
                if turn > limit:
                    continue
                cost = turn+12*abs(rank(ra["tags"])-rank(rb["tags"]))-(15 if ra["id"] == rb["id"] else 0)
                pairs.append((cost, a, b))
        used, best = set(), []
        for _, a, b in sorted(pairs, key=lambda q: (q[0], q[1][0], q[2][0])):
            if a[0] in used or b[0] in used:
                continue
            used |= {a[0], b[0]}
            best.append((a[0], b[0]))
        out[n] = best
    return out


def settle(net, target, stiff, hold, pairs, lengths):
    """The network as rods held to `target` by springs. hold[n]: how much harder a point is held than usual."""
    count = len(target)
    ds = np.zeros(count)
    for (a, b), d in lengths.items():
        ds[a] += d*.5
        ds[b] += d*.5
    ds = np.maximum(ds, .2)
    rows, cols, vals = [], [], []
    k = 0
    for n, own in pairs.items():
        for a, b in own:
            la, lb = max(lengths[min(a, n), max(a, n)], .5), max(lengths[min(b, n), max(b, n)], .5)
            w = stiff[n]**2/math.sqrt((la+lb)*.5)
            rows += [k, k, k]
            cols += [a, n, b]
            vals += [w/la, -w*(1/la+1/lb), w/lb]
            k += 1
    bend = coo_matrix((vals, (rows, cols)), shape=(k, count)).tocsr()
    spring = diags(ds*hold)
    solve = splu((bend.T@bend+spring).tocsc())
    return np.column_stack([solve.solve(ds*hold*target[:, i]) for i in (0, 1)])


def round_piece(line):
    """Whether a line is an arc of a small circle (a roundabout in pieces): it turns one way all along, by 80 degrees or
    more, on a radius under 25 m."""
    turns = []
    for a, b, c in zip(line, line[1:], line[2:]):
        u, v = (b[0]-a[0], b[1]-a[1]), (c[0]-b[0], c[1]-b[1])
        turns.append(math.atan2(u[0]*v[1]-u[1]*v[0], u[0]*v[0]+u[1]*v[1]))
    total = abs(sum(turns))
    return (len(turns) > 2 and total > math.radians(80) and max(map(abs, turns)) < math.radians(55)
            and abs(total-sum(map(abs, turns))) < .1 and LineString(line).length/total < 25)


def sharpest(line, step=2.0, half=10.0):
    """The most degrees a line turns within 20 m."""
    if len(line) < 2:
        return 0.0
    line = LineString(line)
    most = 0.0
    for s in np.arange(half, line.length-half+.01, step):
        a, b, c = (line.interpolate(v) for v in (s-half, s, s+half))
        u, v = (b.x-a.x, b.y-a.y), (c.x-b.x, c.y-b.y)
        most = max(most, abs(math.degrees(math.atan2(u[0]*v[1]-u[1]*v[0], u[0]*v[0]+u[1]*v[1]))))
    return most


def barriers(site, reach):
    """How far the road runs straight before and after a gate's middle: at least past its barrier on either side. (Where a
    second line lies beside the first, the span of its own tracks ends well before the far barrier.)"""
    z = [g[0] for g in site.get("gates", [])] or [0.0]
    return max(reach, max(z)+PAST_BARRIER), max(reach, PAST_BARRIER-min(z))


class Course:
    def __init__(self, area, net, sites, log=print):
        self.area, self.net, self.log = area, net, log
        self.sites = sites
        self.notes = Counter()
        self.at = np.array(net.at)
        self.disp = np.zeros_like(self.at)
        self.fixed = {}             # node: exact place (level crossings, decks over the tracks)
        self.turned = {}            # site id: new road direction
        self.course = {}            # site id: direction of a road joined over the tracks
        self.curved = set()         # points of bridges that turn hard near the tracks
        self.decks = []             # (way, x, z, how far it moved)

    def measure(self):
        """Lengths and arms, made again whenever a road is joined elsewhere."""
        net = self.net
        net.links, net.uses = defaultdict(dict), defaultdict(set)
        self.lengths = {}
        for i, r in enumerate(net.roads):
            for (a, p, _), (b, q, _) in zip(r["stops"], r["stops"][1:]):
                if a == b:
                    continue
                d = math.dist(p, q)
                net.links[a][b] = net.links[b][a] = d
                self.lengths[min(a, b), max(a, b)] = d
            for n, _, _ in r["stops"]:
                net.uses[n].add(i)
        self.pairs = through_pairs(net)

    def walk(self, start, first, far):
        """[(node, metres)] from start through `first` along the road that goes on, up to `far` metres."""
        out, last, here, s = [], start, first, self.net.links[start][first]
        seen = {start, first}
        out.append((here, s))
        while s < far:
            on = [b if a == last else a for a, b in self.pairs[here] if last in (a, b)]
            if not on or on[0] in seen:
                break
            last, here = here, on[0]
            seen.add(here)
            s += self.net.links[last][here]
            out.append((here, s))
        return out

    # -- level crossings
    def join_ends(self):
        """The map's road often stops at the track and goes on beyond it as another piece: over a gate site they are one road."""
        from scipy.spatial import cKDTree
        net, joined = self.net, 0
        ends = [n for n in net.uses if len(net.links[n]) == 1
                and all(is_road(net.roads[i]["tags"]) and not raised(net.roads[i]["tags"]) for i in net.uses[n])]
        tree = cKDTree(self.at[ends])
        for site in self.sites:
            p, best = np.array([site.get("was", site["point"])[k] for k in (0, 2)]), None
            near = [ends[k] for k in tree.query_ball_point(p, site["span"]*.5+22) if len(net.links[ends[k]]) == 1]
            for a in near:
                for b in near:
                    gap = self.at[b]-self.at[a]
                    size = math.hypot(*gap)
                    if a >= b or not .1 < size < 34 or net.uses[a] & net.uses[b]:
                        continue
                    # Both pieces point at each other, and the gap or an end lies at the gates.
                    u, v = (self.at[n]-self.at[next(iter(net.links[n]))] for n in (a, b))
                    if u@gap < .5*size*math.hypot(*u) or -(v@gap) < .5*size*math.hypot(*v):
                        continue
                    far = LineString([self.at[a], self.at[b]]).distance(Point(p))
                    if far < site["span"]*.5+8 and (best is None or size < best[0]):
                        best = (size, a, b)
            if best is None:
                continue
            _, a, b = best
            # The road's direction over the tracks is that of the two pieces together.
            u, v = self.at[a], self.at[b]
            reach = site["span"]*.5+8
            line = self.behind(a, reach)[::-1]+self.behind(b, reach)
            d = np.array(line[-1])-np.array(line[0])
            d = d/math.hypot(*d)
            if d@np.array(site["road"]) < 0:
                d = -d
            self.course[site["id"]] = d
            i = next(iter(net.uses[a]))
            stops = net.roads[i]["stops"]
            count = max(1, math.ceil(math.dist(self.at[a], self.at[b])/4))
            fresh = []
            for g in range(1, count):
                fresh.append((len(net.at), tuple(self.at[a]+(self.at[b]-self.at[a])*g/count), False))
                net.at.append(fresh[-1][1])
            fresh.append((b, tuple(self.at[b]), True))
            net.roads[i]["stops"] = stops+fresh if stops[-1][0] == a else fresh[::-1]+stops
            net.roads[i]["joined"] = True
            self.grown()
            joined += 1
        self.log(f"{joined} crossings where the map's road was in two pieces joined over the tracks", flush=True)
        self.measure()

    def behind(self, end, far):
        """The points of the road from a dead end, up to `far` metres back."""
        out, s, last, here = [self.at[end]], 0.0, end, next(iter(self.net.links[end]))
        while True:
            s += self.net.links[last][here]
            out.append(self.at[here])
            if s >= far:
                return out
            on = [n for n in self.net.links[here] if n != last]
            if len(on) != 1:
                return out
            last, here = here, on[0]

    def grown(self):
        more = np.array(self.net.at[len(self.at):]).reshape(-1, 2)
        self.at = np.vstack([self.at, more])
        self.disp = np.vstack([self.disp, np.zeros_like(more)])

    def crossings(self):
        """Every gate site: straight over the tracks and 10 m beyond, and squarer where the map crosses at a slant."""
        from scipy.spatial import cKDTree
        tree = cKDTree(self.at)
        done = 0
        for site in self.sites:
            p = np.array([site["point"][0], site["point"][2]])
            road = self.course.get(site["id"], np.array(site["road"])/math.hypot(*site["road"]))
            track = np.array(site["track"])/math.hypot(*site["track"])
            best = None
            # (a gate moved off a railway bridge: the road is still where the map has it)
            was = np.array([site["was"][0], site["was"][2]]) if "was" in site else p
            for n in tree.query_ball_point(was, 9):
                for a, b in self.pairs.get(n, []):
                    t = self.at[b]-self.at[a]
                    size = math.hypot(*t)
                    if size < .1 or abs(t@road)/size < .8:
                        continue
                    if not any((is_road(self.net.roads[i]["tags"]) or "was" in site and kind(self.net.roads[i]["tags"]) == "track") and not raised(self.net.roads[i]["tags"]) for i in self.net.uses[n]):
                        continue
                    d = math.dist(self.at[n], was)
                    if best is None or d < best[0]:
                        best = (d, n, a, b) if t@road > 0 else (d, n, b, a)
            if best is None:
                self.notes["crossing with no road through it"] += 1
                if "was" in site:
                    self.log(f"NO ROAD at the moved gate {site['id']}", flush=True)
                continue
            _, n, back, on = best
            half = site["span"]*.5
            angle = math.degrees(math.acos(min(1, abs(road@track))))
            across = road-track*(road@track)
            across /= math.hypot(*across)
            wide = min(rank(self.net.roads[i]["tags"]) for i in self.net.uses[n]) <= 3
            turn = min(CROSS_TURN*(.7 if wide else 1), max(0, CROSS_ANGLE-angle))
            sign = 1 if road[0]*across[1]-road[1]*across[0] > 0 else -1
            width = next(self.net.roads[i]["half"] for i in self.net.uses[n])
            for part in (1, .66, .33, 0):
                g = math.radians(turn*part)*sign
                d = np.array([road[0]*math.cos(g)-road[1]*math.sin(g), road[0]*math.sin(g)+road[1]*math.cos(g)])
                reach = half*math.sin(math.radians(angle))/max(.3, math.sin(math.radians(angle+turn*part)))+CROSS_STRAIGHT
                ribbon = LineString([p-d*(reach+4), p+d*(reach+4)])
                if part == 0 or not self.blocked(ribbon, width+.8):
                    break
            if turn > 4 and part < 1:
                self.notes["crossing turned less, a house in the way" if part else "crossing not turned, a house in the way"] += 1
            if turn*part > .5 or site["id"] in self.course:
                self.turned[site["id"]] = ([round(float(v), 4) for v in d], round(angle, 1), round(angle+turn*part, 1))
            base = float((self.at[n]-p)@road)
            if site.get("shift", 0) > 3 or "was" in site and not site.get("under"):
                self.swing(p, d, n, back, on, *barriers(site, reach-CROSS_STRAIGHT+4.0), base)
            else:
                self.straighten(p, d, n, back, on, *barriers(site, reach), base, 60.0 if wide else 30.0)
            done += 1
        self.log(f"{done} of {len(self.sites)} crossings straight, {len(self.turned)} turned; {dict(self.notes)}", flush=True)

    def swing(self, p, d, n, back, on, before, after, base):
        """A gate moved along the line: the road leaves its own line in one easy curve, goes straight over the tracks at
        the new place and comes back to it. For each side the curve that keeps clear of the houses and turns least sharply.
        Returns the sharpest turn's radius and the houses still in the way."""
        moved, worst, hits = {n: p+d*base}, 99.0, set()
        for first, side, reach in ((on, 1, after), (back, -1, before)):
            path = [(n, 0.0)]+self.walk(n, first, 130)
            core = [(m, s) for m, s in path if s+side*base <= reach+.1] or path[:1]
            for m, s in core:
                moved[m] = p+d*(base+side*s)
            rest, best = path[len(core):], None
            for goal in (22, 30, 40, 52, 66, 82, 100):
                far = [k for k, (_, s) in enumerate(rest) if s >= goal+core[-1][1]]
                if not far or far[0]+1 >= len(rest):
                    if best is None and len(rest) > 2:
                        far = [len(rest)-2]
                    else:
                        continue
                last = far[0]
                a, b = moved[core[-1][0]], self.at[rest[last][0]]
                t = self.at[rest[last+1][0]]-self.at[rest[last-1][0]]
                t, size = t/max(.01, math.hypot(*t)), math.dist(a, b)
                for pull in (.7, 1.0, 1.4):
                    u = np.linspace(0, 1, 41)[:, None]
                    curve = ((2*u**3-3*u**2+1)*a+(u**3-2*u**2+u)*d*side*size*pull+(3*u**2-2*u**3)*b+(u**3-u**2)*t*size*pull)
                    step = np.hypot(*np.diff(curve, axis=0).T)
                    run = np.concatenate([[0], np.cumsum(step)])
                    turn = np.abs((np.diff(np.unwrap(np.arctan2(*np.diff(curve, axis=0).T)))))
                    radius = float((np.minimum(step[1:], step[:-1])/np.maximum(turn, 1e-6)).min())
                    share = (np.array([s for _, s in rest[:last+1]])-core[-1][1])/(rest[last][1]-core[-1][1])*run[-1]
                    places = np.stack([np.interp(share, run, curve[:, k]) for k in (0, 1)], axis=1)
                    line = LineString(np.vstack([[a], places]))
                    half = max(self.net.roads[i]["half"] for i in self.net.uses[n])
                    was = LineString([self.at[m] for m, _ in core[-1:]+rest[:last+1]])
                    blocked = {int(o) for o in self.area.obstacle_tree.query(line, predicate="dwithin", distance=half+.4)
                               if self.area.obstacles[int(o)][0] != "water" and was.distance(self.area.obstacles[int(o)][1]) > half+.4}
                    rails = len(self.area.rail_tree.query(LineString(places[min(2, len(places)-1):]) if len(places) > 3 else Point(places[-1]), predicate="dwithin", distance=half+2.6))
                    cost = len(blocked)*40+max(0.0, 14.0-radius)*4+(60 if rails else 0)+goal*.15
                    if best is None or cost < best[0]:
                        best = (cost, {m: places[k] for k, (m, _) in enumerate(rest[:last+1])}, radius, blocked)
            if best is not None:
                moved.update(best[1])
                worst, hits = min(worst, best[2]), hits | best[3]
        moved = {m: q for m, q in moved.items() if m not in self.fixed}
        self.fixed.update(moved)
        # The streets that join it are drawn along, and are their own again after 30 m.
        for m, (s, _, start) in self.net.reach(list(moved), 30.0).items():
            if m not in moved and m not in self.fixed:
                t = s/30.0
                self.disp[m] = (moved[start]-self.at[start])*(1-t*t*(3-2*t))
        for m, q in moved.items():
            self.disp[m] = q-self.at[m]
        self.log(f"gate moved along the line at {p.round()}: turns of {worst:.0f} m at least, houses in the way {[(round(self.area.obstacles[o][1].centroid.x), round(self.area.obstacles[o][1].centroid.y)) for o in hits]}", flush=True)
        return worst, hits

    def straighten(self, p, d, n, back, on, before, after, base, ease):
        """Puts the road through node n on the line p + d*s, from -before to +after metres, and fades that out."""
        core = {n: p+d*base}
        for first, side, reach in ((on, 1, after), (back, -1, before)):
            for m, s in self.walk(n, first, reach+6):
                if s+side*base > reach+2.6 or m in core:
                    break
                core[m] = p+d*(base+side*s)
        core = {m: q for m, q in core.items() if m not in self.fixed}
        self.fixed.update(core)
        found = self.net.reach(list(core), ease)
        for m, (s, _, start) in found.items():
            t = s/ease
            shift = (core[start]-self.at[start])*(1-t*t*(3-2*t))
            if m in core:
                self.disp[m] = shift
            elif m not in self.fixed and math.hypot(*shift) > max(.02, math.hypot(*self.disp[m])):
                self.disp[m] = shift

    def blocked(self, line, near):
        for o in self.area.obstacle_tree.query(line, predicate="dwithin", distance=near):
            what = self.area.obstacles[int(o)][0]
            if what != "water":
                return what
        return None

    # -- overbridges
    def overbridges(self):
        """A road on a mapped bridge over the tracks runs straight over all of them and DECK_STRAIGHT metres beyond."""
        stiff, _, hold = self.rods()
        self.soft = settle(self.net, self.at+self.disp, stiff, hold, self.pairs, self.lengths)     # about how the roads will lie
        cuts = defaultdict(list)
        for r in self.net.roads:
            if not raised(r["tags"]):
                continue
            for (a, p, _), (b, q, _) in zip(r["stops"], r["stops"][1:]):
                if a == b:
                    continue
                line = LineString([p, q])
                for k in self.area.rail_tree.query(line, predicate="intersects"):
                    c = line.intersection(self.area.rails[int(k)])
                    c = Point(getattr(c, "geoms", [c])[0].coords[0])
                    cuts[a].append((b, line.project(c)))
        done = set()
        for a in sorted(cuts):
            if a in done or a in self.fixed:
                continue
            b, first = cuts[a][0]
            # Along the road both ways: every cut within 60 m of the last belongs to the same bridge.
            path = [(a, 0.0)]
            ahead = self.walk(a, b, 260)
            behind = []
            for x, y in self.pairs[a]:
                if b in (x, y):
                    behind = self.walk(a, y if x == b else x, 260)
            order = [(n, -s) for n, s in reversed(behind)]+path+ahead
            place = {n: s for n, s in order}
            marks = []
            for n, s in order:
                for m, d in cuts.get(n, []):
                    if m in place:
                        marks.append(s+d*(1 if place[m] > s else -1))
            near = [first]
            grown = True
            while grown:
                more = [m for m in marks if m not in near and min(abs(m-v) for v in near) < 60]
                grown = bool(more)
                near += more
            low, high = min(near)-DECK_STRAIGHT, max(near)+DECK_STRAIGHT
            if self.spread(order, min(near), max(near)):
                self.notes["overbridge that turns hard, one long curve"] += 1
                done.update(n for n, s in order if low-20 <= s <= high+20)
                continue
            inside = [(n, s) for n, s in order if low <= s <= high]
            done.update(n for n, s in order if low-20 <= s <= high+20)
            if len(inside) < 2:
                continue
            ends = [np.array([np.interp(v, [s for _, s in order], [self.at[n][k] for n, _ in order]) for k in (0, 1)]) for v in (low, high)]
            size = math.dist(*ends)
            if size < 5:
                continue
            d = (ends[1]-ends[0])/size
            mid = self.at[[n for n, _ in inside]].mean(axis=0)
            p = mid-d*((mid-ends[0])@d)+0
            off = max(abs((self.at[n]-p)[0]*d[1]-(self.at[n]-p)[1]*d[0]) for n, _ in inside)
            if any(len(self.pairs.get(n, ())) > 1 or len([m for m in self.net.links[n] if is_road(self.net.roads[next(iter(self.net.uses[n] & self.net.uses[m]))]["tags"])]) > 2 for n, _ in inside):
                self.notes["overbridge with roads joining over the tracks, left as mapped"] += 1
                continue
            if off > 6 or size < .8*(high-low):
                self.notes["overbridge on a real curve, left curved"] += 1
                continue
            core = {n: p+d*((s-low)*size/(high-low)) for n, s in inside if n not in self.fixed}
            self.fixed.update(core)
            found = self.net.reach(list(core), 40.0)
            for m, (s, _, start) in found.items():
                t = s/40.0
                shift = (core[start]-self.at[start])*(1-t*t*(3-2*t))
                if m in core or (m not in self.fixed and math.hypot(*shift) > max(.02, math.hypot(*self.disp[m]))):
                    self.disp[m] = shift
            way = next(self.net.roads[i]["id"] for i in self.net.uses[a] if raised(self.net.roads[i]["tags"]))
            self.decks.append((way, round(float(mid[0])), round(float(mid[1])), round(float(off), 2)))
        self.log(f"{len(self.decks)} decks straight over the tracks, {sum(k[3] > .3 for k in self.decks)} of them moved more than 0.3 m; {dict(self.notes)}", flush=True)

    def spread(self, order, first, last):
        """Notes the points of a bridge's road that turns hard near the tracks: relax() makes one long curve of it. Whether it does."""
        if any(self.net.roads[i]["id"] in DECK_LEFT for n, s in order if first-DECK_NEAR <= s <= last+DECK_NEAR for i in self.net.uses[n]):
            return False
        own = [(n, s) for n, s in order if first-DECK_REACH <= s <= last+DECK_REACH]
        near = [n for n, s in own if first-DECK_NEAR <= s <= last+DECK_NEAR]
        if len(near) > 2 and all(self.alone(n) for n, _ in own) and sharpest([self.soft[n] for n in near]) > (DECK_BEND if not self.added(near) else DECK_BEND_ADDED):
            self.curved.update(n for n, _ in own)
            return True
        return False

    def added(self, nodes):
        """A bridge of decks_over.py: its piece is named as the road with a "b"."""
        return any(self.net.roads[i]["id"].endswith("b") for n in nodes for i in self.net.uses[n])

    def alone(self, n):
        """Not on one half of a road: the other half lies close beside it."""
        return not any(self.net.roads[i]["tags"].get("oneway", "no") != "no" for i in self.net.uses[n] if is_road(self.net.roads[i]["tags"]))

    # -- side streets
    def side_streets(self):
        """A street that joins at a sharp angle leaves its line a few metres before and comes in nearly square."""
        net, turned = self.net, 0
        near_site = set(self.fixed)
        for n in list(net.uses):
            pairs = self.pairs.get(n, [])
            if not pairs or len(net.links[n]) < 3 or n in near_site:
                continue
            paired = {m for q in pairs for m in q}
            for first in [m for m in net.links[n] if m not in paired]:
                own = [i for i in net.uses[n] if i in net.uses[first]]
                if len(own) != 1:
                    continue
                r = net.roads[own[0]]
                stops = r["stops"]
                if raised(r["tags"]) or kind(r["tags"]).endswith("_link"):
                    continue
                if n not in (stops[0][0], stops[-1][0]) or stops[0][0] == stops[-1][0]:
                    continue
                order = stops if stops[0][0] == n else stops[::-1]
                here = self.at[n]
                b, c = pairs[0]
                main = next((net.roads[i] for i in net.uses[n] if i in net.uses[b]), None)
                if main is None or raised(main["tags"]):
                    continue
                t = self.at[c]-self.at[b]
                t = t/math.hypot(*t)
                s, probe = 0.0, here
                for (_, p, _), (_, q, _) in zip(order, order[1:]):
                    s += math.dist(p, q)
                    probe = np.array(q)
                    if s >= 8:
                        break
                v = probe-here
                if math.hypot(*v) < 1:
                    continue
                v = v/math.hypot(*v)
                angle = math.degrees(math.acos(min(1, abs(v@t))))
                if not SIDE_LEAST < angle < SIDE_ANGLE:
                    continue
                through = [(n, 0.0)]+self.walk(n, c if v@t > 0 else b, 60)
                line = LineString([self.at[m] for m, _ in through])
                want = main["half"]+r["half"]+5
                k = None
                for j in range(1, len(order)):
                    m, q, _ = order[j]
                    if len(net.links[m]) != 2 and j < len(order)-1:
                        k = -1
                        break               # another street joins it here
                    if line.distance(Point(q)) >= want:
                        k = j
                        break
                if k == -1:
                    self.notes["side street not turned, another street joins it there"] += 1
                    continue
                if k is None:
                    self.notes["side street too close to the road it joins to be turned"] += 1
                    continue
                q = np.array(order[k][1])
                foot = line.project(Point(q))-want*.36          # comes in at about 70 degrees
                j, far = min(((m, abs(s-foot)) for m, s in through), key=lambda x: x[1])
                if j == n or far > 4 or j in near_site or any(raised(net.roads[i]["tags"]) for i in net.uses[j]):
                    self.notes["side street not turned, no room on the road it joins"] += 1
                    continue
                new = LineString([self.at[j], q])
                if new.length > 40 or self.blocked(new, r["half"]+.5):
                    self.notes["side street not turned, a house in the way"] += 1
                    continue
                if len(self.area.rail_tree.query(new, predicate="dwithin", distance=r["half"]+5)):
                    self.notes["side street not turned, a track in the way"] += 1
                    continue
                steps = max(1, math.ceil(new.length/4.0))
                fresh = [(j, tuple(self.at[j]), True)]
                for g in range(1, steps):
                    fresh.append((len(net.at), tuple(self.at[j]+(q-self.at[j])*g/steps), False))
                    net.at.append(fresh[-1][1])
                order = fresh+order[k:]
                r["stops"] = order if stops[0][0] == n else order[::-1]
                self.grown()
                r["joined"] = True
                net.uses[j].add(own[0])     # (the rest is measured again below)
                turned += 1
        self.log(f"{turned} side streets turned; {dict(self.notes)}", flush=True)
        self.measure()

    # -- the settling
    def rods(self):
        """How stiff each point's road is, how far it may leave the map's line and how hard it is held to it."""
        net, count = self.net, len(self.at)
        stiff, far, hold = np.full(count, 2.5), np.full(count, FAR_LANE), np.ones(count)
        for r in net.roads:
            s, f = STIFF.get(kind(r["tags"]), 3.5), FAR.get(kind(r["tags"]).removesuffix("_link"), FAR_LANE)
            for n, _, _ in r["stops"]:
                stiff[n], far[n] = max(stiff[n], s), max(far[n], f)
        for r in net.roads:
            if raised(r["tags"]):
                # A bridge has no tight bend: it may leave the map's line further for that, and is held straighter.
                # (Not one half of a road: its other half is close beside it.)
                alone = is_road(r["tags"]) and r["tags"].get("oneway", "no") == "no" and r["tags"].get("junction") != "roundabout"
                for n, _, _ in r["stops"]:
                    stiff[n], far[n] = stiff[n]*(1.8 if alone else 1.0), 4.0 if alone else 1.5
        for r in net.roads:
            # A turning circle or a small island keeps its size.
            if r["tags"].get("junction") == "roundabout" or r["line"][0] == r["line"][-1] or round_piece(r["line"]):
                for n, _, _ in r["stops"]:
                    stiff[n] = 1.5
        for n in self.curved:
            stiff[n], far[n] = max(stiff[n], 9.0)*2.5, DECK_FAR
        for n in range(count):
            if len(net.links.get(n, ())) == 1:
                hold[n] = 40.0
        return stiff, far, hold

    def relax(self):
        import shapely
        net = self.net
        count = len(self.at)
        target = self.at+self.disp
        stiff, far, hold = self.rods()
        for n, p in self.fixed.items():
            target[n] = p
            hold[n] = 1e5
        used = np.array([n in net.uses for n in range(count)])
        edges = np.array(sorted(self.lengths))
        width, drives, above = np.zeros(len(edges)), np.zeros(len(edges), bool), np.zeros(len(edges), bool)
        index = {tuple(e): k for k, e in enumerate(edges.tolist())}
        for r in net.roads:
            for (a, _, _), (b, _, _) in zip(r["stops"], r["stops"][1:]):
                if a != b:
                    k = index[min(a, b), max(a, b)]
                    width[k] = max(width[k], r["half"])
                    drives[k] |= is_road(r["tags"])
                    above[k] |= raised(r["tags"]) and a in self.curved      # (over the track: only houses are in its way)

        def lines(at):
            return shapely.linestrings(np.stack([at[edges[:, 0]], at[edges[:, 1]]], axis=1))
        was = lines(target)
        rails, posts = np.array(self.area.rails), np.array(self.area.post_shapes)
        shapes = np.array([o[1] for o in self.area.obstacles])
        gap = np.array([o[2] for o in self.area.obstacles])
        crosses = np.zeros(len(edges), bool)
        crosses[self.area.rail_tree.query(was, predicate="intersects")[0]] = True
        checks = ((self.area.obstacle_tree, shapes, gap, drives), (self.area.rail_tree, rails, np.full(len(rails), 4.6), ~crosses & ~above),
                  (self.area.post_tree, posts, np.full(len(posts), .25), ~above))
        for turn in range(14):
            at = settle(net, target, stiff, hold, self.pairs, self.lengths)
            at[~used] = target[~used]
            bad = np.hypot(*(at-target).T)/far
            now = lines(at)
            wrong = np.zeros(len(edges), bool)
            for tree, own, need, only in checks:
                e, o = tree.query(now, predicate="dwithin", distance=width+need.max())
                keep = only[e]
                e, o = e[keep], o[keep]
                d = shapely.distance(now[e], own[o])
                hit = d < width[e]+need[o]
                e, o, d = e[hit], o[hit], d[hit]
                before = shapely.distance(was[e], own[o])
                worse = d < before-.03
                inside = np.flatnonzero((before == 0) & (d == 0))
                if len(inside):
                    a, b = (shapely.area(shapely.intersection(own[o[inside]], shapely.buffer(x[e[inside]], width[e[inside]]))) for x in (now, was))
                    worse[inside] = a > b+.3
                wrong[e[worse]] = True
            nodes = np.zeros(count, bool)
            nodes[edges[wrong].ravel()] = True
            over = (bad > 1.02) & used
            self.log(f"settling {turn+1}: {int(over.sum())} points too far from the map, {int(wrong.sum())} pieces in the way", flush=True)
            if not over.any() and not wrong.any():
                break
            grow = np.ones(count)
            grow[over] = np.minimum(8, bad[over]**2*1.15)
            grow[nodes] = 6.0
            # A point's neighbours are held harder too, or the bend only moves along.
            for _ in range(2):
                wide = grow.copy()
                m = np.maximum(grow[edges[:, 0]], grow[edges[:, 1]])*.6
                np.maximum.at(wide, edges[:, 0], m)
                np.maximum.at(wide, edges[:, 1], m)
                grow = wide
            hold = np.minimum(1e5, hold*grow)
        else:
            self.log("the rest is held at the map's line", flush=True)
            at[nodes] = target[nodes]
        self.place, self.target = at, target

    # -- the drawn lines
    def lines(self):
        """{road index: [(x, z)]} for every road whose line is not the map's."""
        net, at, out = self.net, self.place, {}

        def neighbour(n, m):
            for a, b in self.pairs.get(n, []):
                if m in (a, b):
                    return b if m == a else a
            return None

        def tangent(n, back, on):
            p = at[n]
            if back is None or on is None:
                d = at[on]-p if back is None else p-at[back]
            else:
                u, v = p-at[back], at[on]-p
                a, b = max(1e-6, math.hypot(*u)), max(1e-6, math.hypot(*v))
                d = u/a*b+v/b*a
            size = math.hypot(*d)
            return d/size if size > 1e-9 else None
        for i, r in enumerate(net.roads):
            stops = [r["stops"][0]]+[b for a, b in zip(r["stops"], r["stops"][1:]) if a[0] != b[0]]
            ids = [s[0] for s in stops]
            if len(ids) < 2:
                continue
            step = TURN*.5 if self.curved.intersection(ids) else (TURN if rank(r["tags"]) <= 3 else TURN*1.5)
            marks = {n for n in ids if len(net.uses[n]) > 1 or len(net.links[n]) != 2}
            # The way into a point and the way out of it. They are one unless the road turns off there while another
            # road goes straight on: then its own corner stays a corner, or it would pull the straight road into a kink.
            t = [tangent(n, ids[k-1], neighbour(n, ids[k-1])) if k else None for k, n in enumerate(ids)]
            out_of = [tangent(n, neighbour(n, ids[k+1]), ids[k+1]) if k < len(ids)-1 else None for k, n in enumerate(ids)]
            points = [(at[ids[0]], True)]
            for k in range(1, len(ids)):
                p, q, a, b = at[ids[k-1]], at[ids[k]], out_of[k-1], t[k]
                size = math.dist(p, q)
                if size > .3 and a is not None and b is not None:
                    chord = (q-p)/size
                    bend = max(self.angle(a, chord), self.angle(chord, b), self.angle(a, b))
                    if bend < math.radians(75):
                        n = min(10, math.ceil(bend/step))
                        for g in range(1, n):
                            f = g/n
                            points.append(((2*f**3-3*f**2+1)*p+(f**3-2*f**2+f)*size*a+(3*f**2-2*f**3)*q+(f**3-f**2)*size*b, False))
                points.append((q, ids[k] in marks))
            # Both pieces of a road end square to the same line where they meet: no notch between them.
            for end, k, way in ((0, 1, 1), (-1, -2, -1)):
                n = ids[end]
                own = out_of[0] if end == 0 else t[-1]
                if own is not None and len(points) > 1 and neighbour(n, ids[k]) is not None and math.dist(points[end][0], points[k][0]) > .6:
                    points.insert(1 if end == 0 else len(points)-1, (at[n]+own*.2*way, True))
            thin = self.thin(points)
            if len(thin) < 2:
                self.notes["road shorter than a hand"] += 1
                continue
            if r.get("joined") or len(points) > len(ids) or max(math.dist(at[n], self.at[n]) for n in ids) > .03:
                out[i] = thin
        return out

    @staticmethod
    def angle(a, b):
        return abs(math.atan2(a[0]*b[1]-a[1]*b[0], a[0]*b[0]+a[1]*b[1]))

    @staticmethod
    def thin(points, slack=.02):
        """Without the points a straight line passes within `slack` of; marked points stay."""
        keep, k = [points[0][0]], 0
        while k < len(points)-1:
            j = k+1
            while j < len(points)-1 and not points[j][1]:
                a, b = points[k][0], points[j+1][0]
                d = b-a
                size = math.hypot(*d)
                if not 1e-6 < size < 60 or any(abs((p[0]-a[0])*d[1]-(p[1]-a[1])*d[0])/size > slack for p, _ in points[k+1:j+1]):
                    break
                j += 1
            keep.append(points[j][0])
            k = j
        out = []
        for p in keep:
            if not out or math.dist(out[-1], p) > .015:
                out.append((float(p[0]), float(p[1])))
        return out


def end_at_ramps(net, lines, files):
    """Ends the streets of road_surfaces.py --cuts at the foot of the ramps' walls and before the tracks.
    {road index: [line, ...]}, and the rounded ends as `corners` gives them."""
    import shapely
    ways = defaultdict(list)
    for path in files:
        data = json.loads(open(path, encoding="utf8").read())
        zones = [LineString(points).buffer(room+1.0) for points, room in data["zones"]]
        for way, own in data["ways"].items():
            ways[way] += [zones[k] for k in own]
    caps = []
    out, count = {i: [line] for i, line in lines.items()}, 0
    for i, r in enumerate(net.roads):
        if r["id"] not in ways:
            continue
        line = LineString(lines.get(i, r["line"]))
        own = [z for z in ways[r["id"]] if z.intersects(line)]
        if not own:
            continue
        rest = line.difference(shapely.union_all(own))
        # (What is left between two cuts, with neither end of its own, or as a stub, leads nowhere.)
        ends = (Point(line.coords[0]), Point(line.coords[-1]))
        parts = [list(g.coords) for g in getattr(rest, "geoms", [rest]) if g.length > 12 and (g.length > 25 or min(g.distance(p) for p in ends) < .01)]
        out[i] = parts
        for part in parts:
            for p, q in ((part[0], part[1]), (part[-1], part[-2])):
                if min(math.dist(p, e.coords[0]) for e in ends) > .01:
                    caps.append(round_end(r, p, q))
        count += 1
    print(f"{count} pieces of street end at the foot of a ramp or before the track", flush=True)
    return out, caps


def round_end(road, p, q):
    """The half circle of tar at a street's end `p`; `q`: the point of the street before it."""
    size = math.dist(p, q)
    ux, uz, half = (p[0]-q[0])/size, (p[1]-q[1])/size, road["half"]
    middle = (p[0]-ux*.05, p[1]-uz*.05)
    arc = []
    for k in range(9):
        t = math.pi*(k/8-.5)
        arc.append((p[0]+half*(ux*math.cos(t)-uz*math.sin(t)), p[1]+half*(uz*math.cos(t)+ux*math.sin(t))))
    return (math.floor(p[0]/512), math.floor(p[1]/512)), road["id"], road["id"], [middle]+arc


BRIDGES = ROOT/"assets/open_trackside/works/road_bridges.json"


def straight(line, j, step, angle, most=18.0, off=.5):
    """How far a road leaves point j of its line along one direction, within `off` metres of it."""
    at, u, s = line[j], (math.cos(angle), math.sin(angle)), 0.0
    n = j+step
    while 0 <= n < len(line):
        x, y = line[n][0]-at[0], line[n][1]-at[1]
        if abs(x*u[1]-y*u[0]) > off or s >= most:
            break
        s = x*u[0]+y*u[1]
        n += step
    return min(s, most)


def corners(roads, lines, up=()):
    """The rounded corners where roads meet: [(tile, wider road, other road, [(x, z)])], the outline of each patch of tar
    between two roads' edges and an arc that touches both. `lines`: {road index: [line, ...]}, else the map's line."""
    ends = defaultdict(list)        # place: [(road index, line, place in it)]
    inside = defaultdict(list)
    key = lambda p: (round(p[0]*20), round(p[1]*20))
    own = {}
    for i, r in enumerate(roads):
        if not is_road(r["tags"]):
            continue
        for k, line in enumerate(lines.get(i, [r["line"]])):
            if len(line) < 2:
                continue
            own[i, k] = line
            for j in (0, len(line)-1):
                ends[key(line[j])].append((i, k, j))
    for (i, k), line in own.items():
        for j in range(1, len(line)-1):
            if key(line[j]) in ends:
                inside[key(line[j])].append((i, k, j))
    out, seen = [], set()

    def arm(i, k, j, step):
        """Direction and length of a road leaving a joint: over its first few metres."""
        line, s, at = own[i, k], 0.0, own[i, k][j]
        far = roads[i]["half"]*1.2+3
        q, n = at, j
        while 0 <= n+step < len(line):
            d = math.dist(line[n], line[n+step])
            if s+d >= far:
                f = (far-s)/d
                q = (line[n][0]+(line[n+step][0]-line[n][0])*f, line[n][1]+(line[n+step][1]-line[n][1])*f)
                s = far
                break
            s += d
            n += step
            q = line[n]
        size = math.dist(at, q)
        if size < 2:
            return None
        angle = math.atan2(q[1]-at[1], q[0]-at[0])
        return angle, max(s, straight(line, j, step, angle)) if roads[i]["id"] in up else s, i
    for place, found in ends.items():
        own_arms = [arm(i, k, j, 1 if j == 0 else -1) for i, k, j in found]
        for i, k, j in inside.get(place, []):
            own_arms += [arm(i, k, j, 1), arm(i, k, j, -1)]
        own_arms = sorted(a for a in own_arms if a)
        # The same piece from two tiles is one arm.
        arms = [a for n, a in enumerate(own_arms) if n == 0 or a[0]-own_arms[n-1][0] > .05]
        if len(arms) < 3:
            continue
        at = own[found[0][:2]][found[0][2]]
        for n, a in enumerate(arms):
            b = arms[(n+1) % len(arms)]
            gap = (b[0]-a[0]) % (2*math.pi)
            if not math.radians(28) < gap < math.radians(150):
                continue
            ha, hb = roads[a[2]]["half"], roads[b[2]]["half"]
            ua, ub = (math.cos(a[0]), math.sin(a[0])), (math.cos(b[0]), math.sin(b[0]))
            # Edges of the two roads on the sides that face each other, and where they cross.
            sin = math.sin(gap)
            ta, tb = (hb+ha*math.cos(gap))/sin, (ha+hb*math.cos(gap))/sin
            x = (at[0]+ua[0]*ta-ua[1]*ha, at[1]+ua[1]*ta+ua[0]*ha)
            big = max(ha, hb)
            radius = 7.0 if big > 3.4 else (5.0 if big > 2.4 else 3.2)
            most = 7.0
            if roads[a[2]]["id"] in up and roads[b[2]]["id"] in up:     # (as wide as the deck with its footpath needs)
                radius, most = max(radius, 8.0), 10.0
            run = min(radius/math.tan(gap/2), most, max(0.0, a[1]-ta), max(0.0, b[1]-tb))
            if run < .6:
                continue
            radius = run*math.tan(gap/2)
            p, q = (x[0]+ua[0]*run, x[1]+ua[1]*run), (x[0]+ub[0]*run, x[1]+ub[1]*run)
            c = (p[0]-ua[1]*radius, p[1]+ua[0]*radius)
            t0, t1 = math.atan2(p[1]-c[1], p[0]-c[0]), math.atan2(q[1]-c[1], q[0]-c[0])
            sweep = (t1-t0+math.pi) % (2*math.pi)-math.pi
            steps = max(2, math.ceil(abs(sweep)/math.radians(18)))
            arc = [(c[0]+radius*math.cos(t0+sweep*g/steps), c[1]+radius*math.sin(t0+sweep*g/steps)) for g in range(steps+1)]
            mark = key(x)
            if mark in seen:
                continue
            seen.add(mark)
            first, second = (roads[a[2]], roads[b[2]])
            out.append(((math.floor(x[0]/512), math.floor(x[1]/512)), first["id"], second["id"], [x]+arc))
    return out


def pack_corners(found):
    tiles = defaultdict(list)
    for tile, a, b, points in found:
        ox, oz = tile[0]*512, tile[1]*512
        flat = [round((v-o+64)*100) for p in points for v, o in zip(p, (ox, oz))]
        a, b = a.encode(), b.encode()
        tiles[tile].append(struct.pack("<B", len(a))+a+struct.pack("<B", len(b))+b+struct.pack(f"<B{len(flat)}H", len(points), *flat))
    out = {}
    for tile, rows in sorted(tiles.items()):
        raw = struct.pack("<H", len(rows))+b"".join(rows)
        out[f"{tile[0]}_{tile[1]}"] = [len(raw), base64.b64encode(zlib.compress(raw, 9)).decode()]
    return out


def pack(net, lines):
    """{"x_z": [bytes, text]}: the new lines of a tile, as shifted_roads.unpack and game/road_shifts.gd read them."""
    tiles = defaultdict(list)
    for i, k, line in [(i, k, line) for i, own in lines.items() for k, line in enumerate(own or [[]])]:
        r = net.roads[i]
        ox, oz = r["tile"][0]*512, r["tile"][1]*512
        way = r["id"].encode()
        flat = [round((v-o+64)*100) for p in line for v, o in zip(p, (ox, oz))]
        if flat and (min(flat) < 0 or max(flat) > 65535):
            raise SystemExit(f"{r['id']} in {r['tile']}: a point too far outside its tile")
        tiles[r["tile"]].append(struct.pack("<B", len(way))+way+struct.pack(f"<HBH{len(flat)}H", r["nth"], r["part"] if k == 0 else MORE+r["part"], len(line), *flat))
    out = {}
    for key, rows in sorted(tiles.items()):
        raw = struct.pack("<H", len(rows))+b"".join(rows)
        out[f"{key[0]}_{key[1]}"] = [len(raw), base64.b64encode(zlib.compress(raw, 9)).decode()]
    return out


def settle_all(args, began):
    area = Map(json.loads(open(args.context, encoding="utf8").read()), CORRIDOR)
    area.roads = [r for r in area.roads if kind(r["tags"]) not in ("proposed", "construction") and r["tags"].get("tunnel", "no") == "no"]
    if args.area:
        x, z, far = map(float, args.area.split(","))
        area.roads = [r for r in area.roads if LineString(r["line"]).distance(Point(x, z)) < far]
    print(f"{len(area.roads)} road pieces, {len(area.obstacles)} houses, platforms and waters, {time.time()-began:.0f} s", flush=True)
    net = Net(area.roads)
    print(f"{len(net.at)} points, {time.time()-began:.0f} s", flush=True)
    hits, moved = plan(area, net, beside=True)
    print(f"{sum('ballast' in h and 'stays' not in h for h in hits)} places moved off the ballast, "
          f"{Counter(h['stays'] for h in hits if 'ballast' in h and 'stays' in h).most_common()} stay, {time.time()-began:.0f} s", flush=True)
    course = Course(area, net, gates(json.loads(open(args.sites, encoding="utf8").read())["crossings"], under=True))
    for n, d in moved.items():
        course.disp[n] = d
    course.measure()
    course.join_ends()
    course.crossings()
    course.overbridges()
    course.side_streets()
    course.relax()
    print(f"settled, {time.time()-began:.0f} s", flush=True)
    lines = course.lines()
    off = np.hypot(*(course.place-course.at).T)
    print(f"off the map's line: median {np.median(off):.2f}, 99% {np.percentile(off, 99):.1f}, most {off.max():.1f} m", flush=True)
    keep = ("post", "way", "name", "class", "stays", "ballast")
    with open(args.report, "w", encoding="utf8") as f:
        json.dump(dict(notes=course.notes, crossings=course.turned, decks=course.decks, posts=[{k: h[k] for k in keep if k in h} for h in hits]), f, indent=1)
    return net, lines


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--context", default=ROOT/".local/scenery-context.json")
    parser.add_argument("--sites", default=ROOT/"data/terrain/level_crossings.json")
    parser.add_argument("--output", default=OUTPUT)
    parser.add_argument("--report", default=ROOT/".local/road-course-report.json")
    parser.add_argument("--cuts", nargs="*", help="what road_surfaces.py --cuts wrote: streets to end at a ramp")
    parser.add_argument("--area", help="x,z,metres: only the roads there, for a trial")
    parser.add_argument("--keep", default=ROOT/".local/road-course.pickle", help="the settled lines, read again with --cuts")
    args = parser.parse_args()
    began = time.time()
    if args.cuts:
        roads, lines = pickle.loads(Path(args.keep).read_bytes())
        net = SimpleNamespace(roads=roads)
        lines, caps = end_at_ramps(net, lines, args.cuts)
    else:
        caps = []
        net, lines = settle_all(args, began)
        Path(args.keep).write_bytes(pickle.dumps(([{k: r[k] for k in ("tile", "id", "nth", "part", "line", "tags", "half")} for r in net.roads], lines)))
        lines = {i: [line] for i, line in lines.items()}
    tiles = pack(net, lines)
    up = set(json.loads(BRIDGES.read_text(encoding="utf8"))["ways"]) if BRIDGES.exists() else set()
    rounded = corners(net.roads, lines, up)+caps
    print(f"{len(rounded)} corners rounded where roads meet, {len(caps)} street ends", flush=True)
    text = json.dumps(dict(revision=2, note="Made by tools/maps/road_course.py; see docs/road-shifts.md", tiles=tiles, corners=pack_corners(rounded)), separators=(",", ":"), sort_keys=True)+"\n"
    with open(args.output, "w", encoding="utf8", newline="\n") as f:
        f.write(text)
    print(f"{len(lines)} road pieces in {len(tiles)} tiles with a new line, {sum(len(k) for own in lines.values() for k in own)} points, {len(text)/1e6:.1f} MB; {time.time()-began:.0f} s", flush=True)
