import json
import unittest

from shapely.geometry import box

from water_levels import OUTPUT, joined


class Levels(unittest.TestCase):
    def test_pieces_of_one_lake_get_its_lowest_level(self):
        out = joined([("a", "Lake", 3.8, box(0, 0, 10, 10)), ("b", "Lake", 2.0, box(10, 0, 20, 10)), ("c", "", 1.0, box(20, 0, 30, 10))])
        self.assertEqual(out, {"a": 2.0, "b": 2.0, "c": 1.0})

    def test_one_name_is_one_water_whatever_the_step(self):
        self.assertEqual(joined([("a", "Lake", 6.0, box(0, 0, 10, 10)), ("b", "Lake", 2.0, box(10, 0, 20, 10))])["a"], 2.0)

    def test_ponds_that_do_not_touch_or_stand_much_higher_keep_theirs(self):
        out = joined([("a", "", 6.0, box(0, 0, 10, 10)), ("b", "", 2.0, box(10, 0, 20, 10)), ("c", "", 5.5, box(0, 11, 10, 20))])
        self.assertEqual(out, {"a": 6.0, "b": 2.0, "c": 5.5})

    def test_a_chain_of_small_steps_does_not_add_up(self):
        out = joined([(str(k), "", 1.5*k, box(10*k, 0, 10*k+10, 10)) for k in range(4)])
        self.assertLessEqual(max(1.5*k-out[str(k)] for k in range(4)), 2.0)

    def test_paravur_has_one_level(self):
        self.assertEqual(json.loads(OUTPUT.read_text(encoding="utf8"))["levels"]["a276606578"], 2.0)


if __name__ == "__main__":
    unittest.main()
