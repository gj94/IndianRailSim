import unittest

from book_observed_waits import book


def service(sid, category):
    return {"id": sid, "journey": {"category": category}, "stops": [
        {"block": "A_P1", "name": "A", "minutes_from_origin": 0.0, "dwell_minutes": 0.0},
        {"block": "B_P1", "name": "B", "minutes_from_origin": 10.0, "dwell_minutes": 1.0},
        {"block": "C_P1", "name": "C", "minutes_from_origin": 20.0, "dwell_minutes": 1.0},
        {"block": "D_P1", "name": "D", "minutes_from_origin": 30.0, "dwell_minutes": 0.0}]}


class BookObservedWaitsTests(unittest.TestCase):
    def setUp(self):
        self.pack = {"services": [service("L1", "local"), service("V1", "vb")]}
        self.audit = {"station_waits": [
            {"id": "L1", "call": 1, "seconds": 430.0},   # sidelined for the VB at B
            {"id": "L1", "call": 2, "seconds": 30.0},    # brief: ignored
            {"id": "L1", "call": 0, "seconds": 900.0},   # late start: not booked
            {"id": "V1", "call": 1, "seconds": 300.0}]}  # faster category keeps times

    def test_long_wait_becomes_booked_dwell_and_shifts_later_calls(self):
        result, changes = book(self.pack, self.audit, {"local"}, 120)
        stops = result["services"][0]["stops"]
        self.assertEqual(stops[1]["dwell_minutes"], 1.0 + 8)
        self.assertEqual([s["minutes_from_origin"] for s in stops], [0.0, 10.0, 28.0, 38.0])
        self.assertEqual(len(changes), 1)

    def test_other_categories_and_original_pack_unchanged(self):
        result, _ = book(self.pack, self.audit, {"local"}, 120)
        self.assertEqual(result["services"][1], self.pack["services"][1])
        self.assertEqual(self.pack["services"][0]["stops"][1]["dwell_minutes"], 1.0)

    def test_excluded_station_is_left_unbooked(self):
        result, changes = book(self.pack, self.audit, {"local"}, 120, {"B"})
        self.assertEqual(changes, [])
        self.assertEqual(result["services"][0]["stops"], self.pack["services"][0]["stops"])


if __name__ == "__main__":
    unittest.main()
