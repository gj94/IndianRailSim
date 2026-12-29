"""Station fixes of 1 December 2026 (group "raised"): decks and side roads reach the ground.
Run from tools/maps with the .local/kerala-route/python dependencies on PYTHONPATH."""
import math
from pathlib import Path
import unittest
from road_surfaces import bank_interpolation, settle_dead_ends, level_forks


def chain(n, step=6.0):
    nodes = [(i*step, 0.0) for i in range(n)]
    links = {i: [] for i in range(n)}
    for i in range(n-1):
        links[i].append((i+1, step));links[i+1].append((i, step))
    return nodes, links


class StationFixRaisedTest(unittest.TestCase):
    def test_deck_runs_straight_between_abutments_at_different_levels(self):
        # A 60 m deck from a hill (24.5 m) to a forecourt (12.5 m): no longer flat at 24.85.
        edges = [dict(a=i, b=i+1, length=6.0) for i in range(10)]
        base = [24.5]+[12.0]*9+[12.5]
        deck = bank_interpolation(list(range(10)), edges, [0, 10], base)
        self.assertAlmostEqual(deck[0], 24.85, places=3)
        self.assertAlmostEqual(deck[10], 12.85, places=3)
        self.assertAlmostEqual(deck[5], 18.85, places=3)

    def test_level_abutments_keep_the_former_flat_deck(self):
        edges = [dict(a=i, b=i+1, length=6.0) for i in range(4)]
        deck = bank_interpolation(list(range(4)), edges, [0, 4], [10.0, 3, 3, 3, 10.0])
        self.assertTrue(all(abs(h-10.35) < 1e-6 for h in deck.values()))

    def test_short_raised_side_road_ramps_to_the_ground(self):
        # Junction (node 0) 4 m up on a deck; a 48 m service road ends in a field.
        nodes, links = chain(9)
        links[0].append((99, 6.0));links[0].append((98, 6.0))  # the through road
        base = {i: 10.0 for i in range(9)};base.update({98: 10.0, 99: 10.0})
        heights = {i: 14.0-.075*6*i for i in range(9)}
        ramped, detached, cut = settle_dead_ends(nodes, links, base, heights, fixed=set())
        self.assertFalse(detached)
        self.assertAlmostEqual(ramped[8], 10.0, places=6)
        self.assertTrue(all(ramped[i] >= ramped[i+1] for i in range(1, 8)))

    def test_stub_too_short_to_ramp_is_detached_at_ground(self):
        # A 3 m stub off a junction 3.4 m up (Ernakulam w1357955923).
        nodes = [(0.0, 0.0), (3.3, 0.0)]
        links = {0: [(1, 3.3), (98, 6.0), (99, 6.0)], 1: [(0, 3.3)]}
        base = {0: 9.4, 1: 9.4, 98: 9.4, 99: 9.4}
        ramped, detached, cut = settle_dead_ends(nodes, links, base, {0: 12.8, 1: 12.55}, fixed=set())
        self.assertEqual(detached, {1})
        self.assertEqual(cut, {(0, 1)})

    def test_side_road_over_a_railway_ramps_only_beyond_the_tracks(self):
        nodes, links = chain(20)
        links[0].append((99, 6.0));links[0].append((98, 6.0))
        base = {i: 10.0 for i in range(20)};base.update({98: 10.0, 99: 10.0})
        heights = {i: 20.0 for i in range(20)}
        over = lambda p, q: max(p[0], q[0]) <= 12.0  # tracks under the first two edges
        ramped, detached, cut = settle_dead_ends(nodes, links, base, heights, fixed=set(), over_rail=over)
        self.assertFalse(detached)
        self.assertNotIn(1, ramped)
        self.assertNotIn(2, ramped)
        self.assertAlmostEqual(ramped[19], 10.0, places=6)


class UnderpassTest(unittest.TestCase):
    """The generator's ground under a dry rail bridge equals the game's
    (game/geographic_earthworks.gd `underpass`, the earth agent's rule)."""
    def test_no_underpass_where_the_road_also_crosses_a_track_without_a_bridge(self):
        g, Point = self.ground(dict(highway="primary"), x=62)  # 2 m beyond the span's end
        self.assertEqual(g.underpass_rows, [])
        self.assertEqual(g.underpass(Point(62, 30), 9.0), 9.0)

    def test_cut_never_takes_the_bed_of_a_track_without_a_bridge(self):
        g, Point = self.ground(dict(highway="primary"), x=58)
        self.assertEqual(len(g.underpass_rows), 1)
        self.assertLess(g.underpass(Point(58, 5), 9.0), 9.0)       # under the span
        self.assertEqual(g.underpass(Point(61, 1), 9.0), 9.0)      # beside the unbridged track

    def ground(self, tags, water=(), x=50):
        from road_surfaces import Ground
        from shapely.geometry import LineString, Point
        context = dict(ground_segments=[dict(a=[0, 10.0, 0], b=[100, 10.0, 0], s=0.0, end_s=100.0, bridge=False)],
                       zones=[], station_bins={}, formation_regions=[], bridges=[dict(start=40.0, end=60.0)])
        g = Ground(context, Path("."))
        g.set_underpasses([("road", tags, LineString([(x, -200), (x, 200)]))], list(water))
        return g, Point

    def test_road_under_a_rail_bridge_gets_the_cut_floor_and_ramps(self):
        g, Point = self.ground(dict(highway="primary"))
        self.assertAlmostEqual(g.underpass(Point(50, 0), 9.0), 10.0-6.4)
        self.assertAlmostEqual(g.underpass(Point(50, 50), 9.0), 10.0-6.4+.075*44)
        # 1:1 walls beyond the road half width and 2 m verge
        self.assertAlmostEqual(g.underpass(Point(57, 0), 9.0), 10.0-6.4+.075*1+1.0)
        self.assertEqual(g.underpass(Point(50, 170), 9.0), 9.0)

    def test_paths_bridges_and_wet_crossings_are_not_cut(self):
        from shapely.geometry import box
        for tags in (dict(highway="footway"), dict(highway="primary", bridge="yes")):
            g, Point = self.ground(tags)
            self.assertEqual(g.underpass(Point(50, 0), 9.0), 9.0)
        g, Point = self.ground(dict(highway="primary"), water=[box(40, -10, 60, 10)])
        self.assertEqual(g.underpass(Point(50, 0), 9.0), 9.0)

    def test_beside_water_a_road_under_the_railway_stays_dry_or_ends(self):
        from shapely.geometry import LineString, box
        road = [("road", dict(highway="tertiary"), LineString([(50, -200), (50, 200)]))]
        canal, far = box(57, -50, 80, 50), box(70, -50, 80, 50)
        g, Point = self.ground(dict(highway="tertiary"))
        for water, level, floor in ((canal, 2.0, 3.6), (canal, 4.5, 4.8), (far, 7.0, 3.6)):
            g.set_underpasses(road, [water], [level])
            self.assertEqual(g.drowned, [])
            self.assertAlmostEqual(g.underpass(Point(50, 0), 9.0), floor)
        # it climbs at 1 in 5, and the cutting goes on along the next road
        parts = [("road", dict(highway="tertiary"), LineString([(50, -12), (50, 12)])), ("next", dict(highway="tertiary"), LineString([(50, 12), (50, 100)]))]
        g.set_underpasses(parts, [canal], [4.5])
        self.assertAlmostEqual(g.underpass(Point(50, 21), 9.0), 4.8+.2*15)
        g.set_underpasses(road, [canal], [5.4])         # 5.7 to the girders at 8.0: 2.3 m
        self.assertEqual((g.underpass_rows, [w for w, _ in g.drowned]), ([], ["road"]))

    def test_the_road_that_cannot_pass_goes_with_the_bridge_that_begins_there(self):
        from road_surfaces import ends_by_the_water
        from shapely.geometry import LineString, Point
        from shapely.strtree import STRtree
        # the town - under the railway at x = 0 - a bridge from 10 to 40 - the far bank; a footpath, and a road apart from it
        edge = lambda way, a, b, bridge=False, kind="tertiary": dict(way=way, a=a, b=b, explicit=bridge, tags=dict(highway=kind),
                                                                      line=LineString([(a, 0), (b, 0)]))
        edges = [edge("r", -40, -15), edge("r", -15, -5), edge("r", -5, 5), edge("s", 5, 10), edge("b", 10, 25, True), edge("b", 25, 40, True),
                 edge("t", 40, 60), edge("p", 5, 6, kind="footway"), edge("x", 7, 8)]
        gone = ends_by_the_water(edges, STRtree([e["line"] for e in edges]), "r", Point(0, 0))
        self.assertEqual([(e["way"], e["a"]) for e in gone], [("r", -15), ("r", -5), ("s", 5), ("b", 10), ("b", 25)])


class ForkTest(unittest.TestCase):
    def fork(self, spread_deg):
        # Node 0 raised 20 m; a trunk north and two 8 m carriageways parting by spread_deg.
        nodes, links = [(0.0, 0.0), (0.0, -6.0)], {0: [(1, 6.0)], 1: [(0, 6.0)]}
        heights, base, widths = {0: 20.0, 1: 20.45}, {0: 10.0, 1: 10.0}, {(0, 1): 8, (1, 0): 8}
        arms = []
        for sign in (-1, 1):
            angle = math.radians(90+sign*spread_deg/2)
            prev = 0
            arm = []
            for k in range(1, 6):
                n = len(nodes);nodes.append((math.cos(angle)*5*k, math.sin(angle)*5*k));links[n] = []
                links[prev].append((n, 5.0));links[n].append((prev, 5.0))
                widths[(prev, n)] = widths[(n, prev)] = 8
                heights[n] = 20.0-.075*5*k;base[n] = 10.0;arm.append(n);prev = n
            arms.append(arm)
        return nodes, links, base, heights, widths, arms

    def test_narrow_raised_fork_stays_level_while_the_carriageways_overlap(self):
        nodes, links, base, heights, widths, arms = self.fork(39)
        seeds = level_forks(nodes, links, base, heights, widths)
        overlap = 8/math.sin(math.radians(39))+2  # 14.7 m: nodes at 5 and 10 m
        for arm in arms:
            for k, n in enumerate(arm):
                if 5*(k+1) <= overlap:
                    self.assertAlmostEqual(seeds[n], 20.0)
                else:
                    self.assertNotIn(n, seeds)

    def test_wide_junctions_and_ground_forks_are_left_alone(self):
        nodes, links, base, heights, widths, arms = self.fork(90)
        self.assertEqual(level_forks(nodes, links, base, heights, widths), {})
        nodes, links, base, heights, widths, arms = self.fork(30)
        self.assertEqual(level_forks(nodes, links, {n: 19.5 for n in base}, heights, widths), {})


if __name__ == "__main__":
    unittest.main()
