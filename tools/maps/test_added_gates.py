import unittest
from added_gates import climb, points_of
from shapely.geometry import Point


class Rules(unittest.TestCase):
    def test_a_road_climbs_as_gently_as_it_can(self):
        self.assertAlmostEqual(climb(10.0, {15: 9.0, 60: 7.0}), .05)
        self.assertGreater(climb(10.0, {15: 4.0, 80: 2.0}), 1/15)

    def test_points_lie_where_two_tracks_leave_the_same_way(self):
        # From (0, 0) one track goes west and two go east.
        ground = points_of([[(-100, 0), (0, 0)], [(0, 0), (100, 0)], [(0, 0), (100, 8)]])
        inside = lambda x, z: any(g.contains(Point(x, z)) for g in ground)
        self.assertTrue(inside(20, 1))
        self.assertFalse(inside(90, 3))
        self.assertFalse(inside(-60, 0))
        self.assertEqual(points_of([[(-100, 0), (0, 0)], [(0, 0), (100, 0)]]), [])


if __name__ == "__main__":
    unittest.main()
