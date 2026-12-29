import unittest
from wide_roads import rule


def row(**given):
    return {**dict(gate=999.0, gate_map=None, bridge=999.0, land=[0.5, 0.5], deck=False, kind="tertiary", oneway=False, tracks=2, station=False), **given}


class Rules(unittest.TestCase):
    def test_the_maps_gate_goes_before_everything_guessed(self):
        self.assertEqual(rule(row(gate_map=3.0, bridge=40.0)), "gate")
        self.assertEqual(rule(row(gate_map=3.0, tracks=5, station=True)), "gate")
        self.assertEqual(rule(row(gate_map=45.0)), "end")

    def test_a_piece_of_our_own_crossing_stays(self):
        self.assertEqual(rule(row(gate=8.0, gate_map=2.0)), "ours")

    def test_a_road_beside_its_bridge_is_the_old_one(self):
        self.assertEqual(rule(row(bridge=60.0, land=[5.0, 5.0])), "old")
        self.assertEqual(rule(row(gate=80.0)), "old")

    def test_the_other_half_of_a_bridge_over_a_cutting_goes_over(self):
        self.assertEqual(rule(row(bridge=5.0, land=[-14.0, -12.0])), "over")
        self.assertEqual(rule(row(bridge=60.0, land=[-14.0, -12.0])), "old")

    def test_a_road_that_goes_on_from_a_bridge_is_not_the_old_one(self):
        self.assertEqual(rule(row(bridge=60.0, clear=9.6)), "longer")
        self.assertEqual(rule(row(kind="primary", clear=9.6)), "longer")
        self.assertEqual(rule(row(bridge=60.0, clear=.4)), "old")
        self.assertEqual(rule(row(gate=8.0, clear=9.6)), "ours")

    def test_the_land_decides_without_a_gate(self):
        self.assertEqual(rule(row(land=[3.5, 4.0])), "bank")
        self.assertEqual(rule(row(land=[3.5, 4.0], deck=True)), "under")
        self.assertEqual(rule(row(land=[-5.0, -4.5])), "over")
        self.assertEqual(rule(row(land=[-5.0, 1.0])), "end")

    def test_a_road_nothing_speaks_for_ends(self):
        self.assertEqual(rule(row()), "end")
        self.assertEqual(rule(row(kind="primary")), "ramps")
        self.assertEqual(rule(row(tracks=4)), "station")


if __name__ == "__main__":
    unittest.main()
