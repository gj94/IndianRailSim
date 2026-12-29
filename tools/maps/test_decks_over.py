import json
import unittest
from decks_over import FILE, bare, chain, longest, reach
from shapely.geometry import LineString
from shapely.strtree import STRtree
from shifted_roads import bridged, pieces
from wide_roads import ROADS


class Rules(unittest.TestCase):
    def test_a_deck_goes_past_the_outer_tracks_and_over_a_cutting_from_bank_to_bank(self):
        line = LineString([(0, 0), (200, 0)])
        self.assertEqual(reach(line, [(90, 1.0), (105, 1.0)], lambda p: False), (78.0, 117.0))
        self.assertEqual(reach(line, [(90, .5), (105, .5)], lambda p: False), (66.0, 129.0))
        self.assertEqual(reach(line, [(100, 1.0)], lambda p: 70 < p.x < 121), (70.0, 121.0))
        # (and past the place where the road runs beside a track)
        self.assertEqual(reach(line, [(100, 1.0)], lambda p: False, lambda p, q: p.x > 100 and p.x < 150), (88.0, 150.0))

    def test_no_bridge_where_a_pier_would_stand_in_a_track(self):
        road = LineString([(0, 0), (200, 0)])
        across, flat = [LineString([(100, -50), (100, 50)])], [LineString([(0, -8), (200, 8)])]
        self.assertEqual(bare(road, 80, 120, 4, across, STRtree(across)), 7)
        self.assertGreater(bare(road, 0, 200, 4, flat, STRtree(flat)), 100)

    def test_of_two_decks_on_one_road_the_longer_stays(self):
        a, b, c = (dict(way=w, line=[[x, 0], [y, 0]]) for w, x, y in (("w1", 0, 20), ("w1", 0, 80), ("w1", 90, 120)))
        self.assertEqual(longest([a, b, c]), [b, c])

    def test_the_road_goes_on_in_the_next_way_but_not_in_a_side_road(self):
        first = ("a", [(0, 0), (50, 0)])
        line, parts = chain(first, [first, ("b", [(50, 0), (90, 5)]), ("c", [(50, 0), (50, 60)])])
        self.assertEqual(line, [(0, 0), (50, 0), (90, 5)])
        self.assertEqual([p[0] for p in parts], ["a", "b"])

    def test_the_road_is_cut_where_its_deck_ends(self):
        tags = dict(highway="secondary")
        road = lambda pts: dict(kind="road", id="w1", tags=tags, geometry=dict(type="LineString", coordinates=pts))
        table = {(1, 0): [dict(way="w1", line=[[552, 10], [592, 10]])]}
        out = bridged((1, 0), [road([[0, 10], [60, 10], [100, 10]]), dict(kind="stream", id="w1")], table)
        self.assertEqual([f["id"] for f in out], ["w1", "w1b", "w1"])
        self.assertEqual(pieces(out[0]["geometry"]), [[[0, 10], [40, 10]], [[80, 10], [100, 10]]])
        self.assertEqual((out[1]["geometry"]["coordinates"], out[1]["tags"]["bridge"], tags.get("bridge")), ([[40, 10], [60, 10], [80, 10]], "yes", None))
        # (a stump of less than 3 m goes with the deck; the same road elsewhere stays)
        out = bridged((1, 0), [road([[82, 10], [38, 10]]), road([[0, 90], [100, 90]])], table)
        self.assertEqual([f["id"] for f in out], ["w1b", "w1"])

    def test_each_road_that_needs_a_bridge_has_one_or_ends_or_lies_over_a_tunnel(self):
        need = {r["way"] for r in json.loads(ROADS.read_text(encoding="utf8"))["roads"] if r["rule"] in ("over", "ramps", "station")}
        file = json.loads(FILE.read_text(encoding="utf8"))
        have = {d["way"] for d in file["decks"]} | {d["of"] for d in file["decks"]} | set(file["tunnel"]) | set(file["high"]) | set(file["ends"])
        self.assertEqual(need-have, set())


if __name__ == "__main__":
    unittest.main()
