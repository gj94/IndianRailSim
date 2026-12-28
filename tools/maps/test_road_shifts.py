"""The rules of road_shifts.py on a small made-up place: a track along z = 0, a street beside it, posts in the street."""
import math
import unittest

from road_shifts import CLEAR, EASE, Map, Net, find, plan, shifts
from shifted_roads import apply
from shapely.geometry import LineString, Point, box
from shapely.strtree import STRtree


def street(way, line, **tags):
    return dict(tile=(0, 0), id=way, nth=0, part=0, tags=dict(highway="residential", **tags), line=line, half=1.8)


def place(roads, posts=((100, 3), (150, 3)), obstacles=()):
    area = Map.__new__(Map)
    area.posts, area.post_shapes = list(posts), [Point(p) for p in posts]
    area.rails = [LineString([(x, 0), (x+20, 0)]) for x in range(-100, 400, 20)]
    area.obstacles = [("house", box(-900, -900, -899, -899), .3), *obstacles]
    area.roads = roads
    area.post_tree, area.rail_tree = STRtree(area.post_shapes), STRtree(area.rails)
    area.obstacle_tree = STRtree([o[1] for o in area.obstacles])
    net = Net(roads)
    hits, moved = plan(area, net, log=lambda *a, **k: None)
    return area, net, hits, moved


class RoadShiftsTest(unittest.TestCase):
    def test_the_street_goes_round_its_posts_and_comes_back(self):
        area, net, hits, moved = place([street("a", [(0, 4), (300, 4)])])
        self.assertEqual(len(hits), 2)
        self.assertEqual(find(area, moved), [])
        for n, (dx, dz) in moved.items():
            self.assertGreaterEqual(dz, 0)             # away from the track
            self.assertLess(abs(dx), .001)
            self.assertGreater(net.at[n][0], 100-EASE-.01)
            self.assertLess(net.at[n][0], 150+EASE+.01)
        full = [d[1] for n, d in moved.items() if 100 <= net.at[n][0] <= 150]
        self.assertTrue(all(abs(d-(3-4+1.8+CLEAR)) < .001 for d in full))

    def test_a_side_street_stays_joined_and_eases_out(self):
        area, net, hits, moved = place([street("a", [(0, 4), (300, 4)]), street("b", [(125, 4), (125, 90)])])
        tiles = shifts(area, net, moved)
        a, b = (tiles["0_0"][w][0][2] for w in "ab")
        joint = (b[0], b[1])
        self.assertIn(joint, [(a[k], a[k+1]) for k in range(0, len(a), 2)])
        self.assertGreater(joint[1], 5)
        self.assertEqual((b[-2], b[-1]), (125, 90))

    def test_nothing_moves_into_a_house_or_at_a_crossing_or_bridge(self):
        _, _, hits, moved = place([street("a", [(0, 4), (300, 4)])], obstacles=[("house", box(90, 6, 160, 12), .3)])
        self.assertEqual({h["stays"] for h in hits}, {"house in the way"})
        self.assertEqual(moved, {})
        _, _, hits, moved = place([street("a", [(0, 4), (110, 4), (112, -20)])], posts=[(100, 3)])
        self.assertEqual([h["stays"] for h in hits], ["the road crosses the line here"])
        _, _, hits, moved = place([street("a", [(0, 4), (300, 4)], bridge="yes")])
        self.assertEqual({h["stays"] for h in hits}, {"a bridge or another level"})

    def test_a_street_on_the_rails_is_left_out(self):
        area = Map.__new__(Map)
        area.undrawn, area.obstacles, area.roads = {"a"}, [], []
        road = lambda way: dict(kind="road", id=way, tags=dict(highway="residential"), geometry=dict(type="LineString", coordinates=[[0, 4], [300, 4]]))
        area.read(0, 0, [road("a"), road("b")], True, lambda line: line.distance(Point(100, 3)) < 60)
        self.assertEqual([r["id"] for r in area.roads], ["b"])

    def test_a_road_that_turns_off_does_not_pull_the_straight_road_into_a_kink(self):
        from road_course import Course
        # One way comes down and turns into the main street; the other half of the main street is another way.
        area, net, _, _ = place([street("a", [(100, 100), (100, 40), (160, 40)]), street("b", [(40, 40), (100, 40)])], posts=[(900, 900)])
        course = Course(area, net, [], log=lambda *a, **k: None)
        course.measure()
        course.relax()
        for line in course.lines().values():
            for x, z in line:
                if abs(x-100) > .1:
                    self.assertLess(abs(z-40), .05, line)

    def test_a_street_ends_round_before_the_track_and_leaves_no_stub(self):
        import json, tempfile
        from pathlib import Path
        from types import SimpleNamespace
        from road_course import end_at_ramps
        roads = [street("a", [(0, -40), (0, 60)]), street("b", [(30, -8), (30, 60)])]
        zones = [([(-.01, 0), (.01, 0)], 11.0), ([(29.99, 0), (30.01, 0)], 11.0), ([(29.99, 32), (30.01, 32)], 11.0)]
        path = Path(tempfile.mkdtemp())/"cuts.json"
        path.write_text(json.dumps(dict(zones=zones, ways=dict(a=[0], b=[1, 2]))), encoding="utf8")
        lines, caps = end_at_ramps(SimpleNamespace(roads=roads), {}, [path])
        self.assertEqual([[round(v) for v in part[k]] for part in lines[0] for k in (0, -1)], [[0, -40], [0, -12], [0, 12], [0, 60]])
        self.assertEqual([[round(v) for v in part[0]] for part in lines[1]], [[30, 44]])    # nothing of the 8 m between the two cuts
        self.assertEqual(len(caps), 3)
        tile, _, _, points = caps[0]
        self.assertEqual(tile, (0, -1))
        self.assertAlmostEqual(max(z for _, z in points), -12.01+1.8, 1)

    def test_apply_puts_the_line_in_its_own_piece(self):
        road = lambda: dict(kind="road", id="a", geometry=dict(type="LineString", coordinates=[[0, 0], [9, 0]]))
        from types import SimpleNamespace
        from road_course import pack
        roads = [dict(tile=(1, 2), id="a", nth=1, part=0)]
        tiles = pack(SimpleNamespace(roads=roads), {0: [[(512, 1024), (516, 1026), (521, 1024)], [(540, 1024), (560, 1024)]]})
        features = apply((1, 2), [road(), road()], tiles)
        self.assertEqual(features[0]["geometry"]["coordinates"], [[0, 0], [9, 0]])
        self.assertEqual(features[1]["geometry"], dict(type="MultiLineString", coordinates=[[[0, 0], [4, 2], [9, 0]], [[28, 0], [48, 0]]]))


if __name__ == "__main__":
    unittest.main()
