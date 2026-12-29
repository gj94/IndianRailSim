"""The rules of gates_at_bridges.py on a small made-up place: a bridge along x from 0 to 30, its rails at 10 m."""
from types import SimpleNamespace
import unittest
from unittest import mock

import gates_at_bridges as G
import road_surfaces as S
from shapely.geometry import LineString, Point, box
from shapely.strtree import STRtree


class Place:
    def __init__(self, *features):
        self.features = list(features)

    def near(self, at, far):
        return self.features


def road(line, way="r", highway="residential"):
    return ("road", way, dict(highway=highway), line)


def stream(line):
    return ("stream", "s", {}, line)


BRIDGE = G.Opening(dict(start=0.0, bed=dict(line=[[0, 10, 0], [30, 10, 0]], wide=[7.0, 7.0])))
RAILS = [LineString([(-200, 0), (200, 0)])]


def gate(x, highway="residential", mapped=True):
    return dict(id="lc", way="r", width=4.0, highway=highway, span=4.0, point=[x, 10, 0], road=[0, 1], track=[1, 0], mapped=mapped)


def settle(site, *features, land=8.5, houses=()):
    houses = list(houses)
    with mock.patch.object(G, "_solid", (houses, STRtree(houses))):
        return G.settle(site, BRIDGE, Place(*features), lambda p: land, RAILS)


class Gates(unittest.TestCase):
    def test_a_lane_beside_the_stream_goes_below(self):
        what, row, _ = settle(gate(8), road([(8, -90), (8, 90)]), stream([(18, -90), (18, 90)]))
        self.assertEqual((what, row["depth"], row["shift"]), ("under", 4.6, 0))

    def test_it_keeps_clear_of_the_abutment_and_of_the_stream(self):
        _, row, _ = settle(gate(1), road([(1, -90), (1, 90)]), stream([(9, -90), (9, 90)]))
        self.assertGreaterEqual(row["point"][0], 2.8)
        self.assertLessEqual(row["point"][0], 9-4.3)

    def test_a_main_road_gets_the_full_height(self):
        _, row, _ = settle(gate(15, "secondary"), road([(15, -90), (15, 90)], highway="secondary"))
        self.assertEqual(row["clear"], 4.4)

    def test_from_high_land_the_gate_moves_to_firm_ground(self):
        what, row, _ = settle(gate(8), road([(8, -90), (8, 90)]), land=13)
        self.assertEqual(what, "moved")
        x = row["point"][0]
        self.assertTrue(x <= -G.FIRM or x >= 30+G.FIRM)
        self.assertAlmostEqual(row["point"][2], 0)

    def test_a_culvert_without_a_name_keeps_its_gate_beside_it(self):
        self.assertEqual(settle(gate(8, mapped=False), road([(8, -90), (8, 90)]))[0], "moved")

    def test_the_moved_gate_takes_the_side_without_houses(self):
        _, row, _ = settle(gate(14), road([(14, -90), (14, 90)]), land=13, houses=[box(-40, 6, -4, 20)])
        self.assertGreater(row["point"][0], 30)

    def test_a_road_that_ends_at_the_track_has_no_gate(self):
        self.assertEqual(settle(gate(8), road([(8, -90), (8, 1)]))[0], "dropped")

    def test_a_ramp_climbs_evenly_until_it_meets_the_land(self):
        places = [(0, k*3.0) for k in range(40)]
        links = {k: {j: 3.0 for j in (k-1, k+1) if 0 <= j < 40} for k in range(40)}
        level, _ = G.ramp(places, links, 0, 5.4, 6.0, 1/11, lambda p: 8.5, 130)
        self.assertEqual(level[0], 5.4)
        self.assertLessEqual(max(level[k+1]-level[k] for k in range(len(level)-1)), 3/11+1e-9)
        self.assertEqual(level[max(level)], 8.5)

    def test_the_road_to_a_moved_gate_is_one_easy_curve_past_the_houses(self):
        import numpy as np
        from road_course import Course
        n = 81      # a road along z over a track along x; its gate moves 20 m to the right
        course = Course.__new__(Course)
        course.at = np.array([(0.0, (k-40)*4.0) for k in range(n)])
        course.disp, course.fixed, course.log = np.zeros((n, 2)), {}, lambda *a, **k: None
        links = {k: {j: 4.0 for j in (k-1, k+1) if 0 <= j < n} for k in range(n)}
        course.pairs = {k: [(k-1, k+1)] for k in range(1, n-1)}
        course.net = SimpleNamespace(roads=[dict(half=1.8)], uses={k: {0} for k in range(n)}, links=links, reach=lambda *a: {})
        house = box(8, 30, 13, 36)
        course.area = SimpleNamespace(obstacles=[("house", house, .3)], obstacle_tree=STRtree([house]), rail_tree=STRtree([LineString([(-300, 0), (300, 0)])]))
        worst, hits = course.swing(np.array([20.0, 0.0]), np.array([0.0, 1.0]), 40, 39, 41, 8.0, 8.0, 0.0)
        line = LineString(course.at+course.disp)
        self.assertEqual(hits, set())
        self.assertGreater(house.distance(line), 1.8)
        self.assertGreater(worst, 12)
        self.assertLess(line.distance(Point(20, 0)), .01)
        self.assertLess(abs(course.disp[0][0])+abs(course.disp[-1][0]), .01)

    def test_only_the_pieces_in_the_cutting_count_as_sunk(self):
        nodes = {k: (0.0, k*3.0) for k in range(6)}
        edges = [dict(way="r", a=k, b=k+1, line=LineString([nodes[k], nodes[k+1]])) for k in range(5)]
        dug = dict(dug=[dict(way="r", kind="road", cut=[[0, 3, 5], [0, 9, 5.5]])])
        with mock.patch.object(S.shifted_roads, "works", lambda: dug):
            self.assertEqual(S.sunk_edges(edges, nodes), {(1, 2), (2, 3)})


if __name__ == "__main__":
    unittest.main()
