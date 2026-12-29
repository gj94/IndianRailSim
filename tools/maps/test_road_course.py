import unittest
from types import SimpleNamespace
from road_course import DECK_BEND, DECK_LEFT, PAST_BARRIER, Course, barriers, sharpest


class Rules(unittest.TestCase):
    def test_the_road_is_straight_past_both_barriers(self):
        # (z runs against the road: -18 lies after the middle)
        site = dict(gates=[[-18.0, -2.95, 1.0], [1.0, 2.95, -1.0]])
        self.assertEqual(barriers(site, 13.5), (13.5, 18.0+PAST_BARRIER))
        self.assertEqual(barriers(dict(gates=[[-7.0, 0, 1], [16.0, 0, -1]]), 13.5), (16.0+PAST_BARRIER, 13.5))
        self.assertEqual(barriers({}, 13.5), (13.5, 13.5))

    def test_a_bridge_with_a_corner_becomes_one_curve(self):
        self.assertEqual(sharpest([(0, 0), (50, 0)]), 0)
        self.assertAlmostEqual(sharpest([(0, 0), (50, 0), (50, 50)]), 90, delta=1)
        course = object.__new__(Course)
        course.alone, course.added = (lambda n: True), (lambda nodes: False)
        course.net = SimpleNamespace(roads=[dict(id="w1")], uses={n: [0] for n in range(5)})
        course.soft, course.curved = [(0, 0), (25, 0), (50, 0), (70, 15), (90, 30)], set()
        order = [(0, 0.0), (1, 25.0), (2, 50.0), (3, 75.0), (4, 100.0)]
        self.assertTrue(course.spread(order, 45, 55) and course.curved == {0, 1, 2, 3, 4})
        course.soft, course.curved = [(0, 0), (25, 0), (50, 0), (75, 1), (100, 2)], set()
        self.assertFalse(course.spread(order, 45, 55) or course.curved)
        self.assertGreater(DECK_BEND, 2)

    def test_the_named_bridges_get_no_long_curve(self):
        course = object.__new__(Course)
        course.alone, course.added = (lambda n: True), (lambda nodes: False)
        course.soft, order = [(0, 0), (25, 0), (50, 0), (70, 15), (90, 30)], [(0, 0.0), (1, 25.0), (2, 50.0), (3, 75.0), (4, 100.0)]
        for name in ("w1", *DECK_LEFT):
            course.net, course.curved = SimpleNamespace(roads=[dict(id=name)], uses={n: [0] for n in range(5)}), set()
            self.assertEqual(course.spread(order, 45, 55), name == "w1")


if __name__ == "__main__":
    unittest.main()
