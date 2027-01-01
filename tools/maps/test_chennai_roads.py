"""The two rules that chennai_roads.py adds to the shared road tools (docs/chennai/scenery.md): python tools/maps/test_chennai_roads.py"""
import json
import os
from pathlib import Path
import tempfile
import unittest

import chennai_roads as C
from shapely.geometry import LineString


class Rules(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory(dir=os.environ.get("CHENNAI_SCENERY_WORK")); self.was = C.CONTEXT, C.LOCAL, C.tile_paths
        C.LOCAL = Path(self.dir.name); C.CONTEXT = C.LOCAL/"context.json"
        C.CONTEXT.write_text(json.dumps(dict(rails=[dict(id="T", points=[[0, 5, -200], [0, 5, 200]])])), encoding="utf8")

    def tearDown(self):
        C.CONTEXT, C.LOCAL, C.tile_paths = self.was; self.dir.cleanup()

    def left(self, highway, line, circle=None, half=1.8):
        """What is left of a road beside a track along x = 0, the shared cut (a circle of 4 m about the crossing) taken first."""
        cuts = dict(zones=[[[[-.01, 0], [.01, 0]], 3.0]], ways={"w": [0]}) if circle else dict(zones=[], ways={})
        got = C.off_the_ballast([dict(id="w", tags=dict(highway=highway), half=half, line=line)], {}, cuts)
        rest = LineString(line)
        for points, room in cuts["zones"]+got["zones"]: rest = rest.difference(LineString(points).buffer(room+1.0))
        return rest

    def test_a_street_that_ends_aslant_at_the_line_keeps_off_the_ballast(self):
        rest = self.left("residential", [[-20, -80], [20, 80]], True)
        self.assertGreater(rest.length, 100)
        self.assertGreater(rest.distance(LineString([(0, -200), (0, 200)])), 1.8*2+2.75)

    def test_a_street_over_a_gate_stays_whole(self):
        self.assertAlmostEqual(self.left("residential", [[-20, -80], [20, 80]]).length, LineString([[-20, -80], [20, 80]]).length)

    def test_a_footpath_stops_only_where_it_lies_along_the_track(self):
        aslant, across = [[-12, -80], [12, 80]], [[-80, -40], [80, 40]]
        self.assertGreater(self.left("footway", aslant, half=.75).distance(LineString([(0, -200), (0, 200)])), .75*2+2.75)
        self.assertAlmostEqual(self.left("footway", across, half=.75).length, LineString(across).length)

    def links(self, height):
        """A lane of 10 m between two carriageways, one 11 m up and the other at `height`."""
        tile = C.LOCAL/"0_0.json"
        tile.write_text(json.dumps(dict(features=[dict(id="lane", kind="road", tags={}, geometry=dict(type="LineString", coordinates=[[100, 100], [110, 100]]))])), encoding="utf8")
        C.tile_paths = lambda source: [tile]
        rows = [["a", 100, 50, 11.0, 100, 150, 11.0, 0], ["b", 110.2, 50, height, 110.2, 150, height, 0]]
        return C.short_links(rows, [dict(way="lane", other="a", point=[100, 100])])

    def test_a_lane_between_two_raised_roads_lies_at_their_height(self):
        rows = self.links(10.5)
        self.assertEqual([rows[0][3], rows[-1][6]], [11.0, 10.5])
        self.assertAlmostEqual(sum(r[4]-r[1] for r in rows), 10.0, places=2)

    def test_a_lane_that_would_be_a_wall_stays_on_the_ground(self):
        self.assertEqual(self.links(5.0), [])


if __name__ == "__main__":
    unittest.main()
