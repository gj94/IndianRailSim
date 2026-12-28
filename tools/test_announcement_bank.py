"""python tools/test_announcement_bank.py: clip numbers of the announcement bank last from day to day."""
import os, sys, tempfile, unittest
from unittest import mock
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "announcements"))
import build_bank, texts

class Bank(unittest.TestCase):
    def test_a_new_name_shifts_no_recording(self):
        known = {"B": "name_000", "D": "name_001"}
        got = build_bank.slugs(["A", "B", "C", "D"], known)
        self.assertEqual((got["B"], got["D"]), ("name_000", "name_001"))
        self.assertEqual(sorted([got["A"], got["C"]]), ["name_002", "name_003"])

    def test_the_number_of_a_name_that_went_is_not_given_again(self):
        self.assertEqual(build_bank.slugs(["A"], {"B": "name_004"}, {"name_009"}), {"A": "name_010"})

    def test_a_list_half_spoken_keeps_its_numbers(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(build_bank, "GIVEN", os.path.join(folder, "names.json")):
            first = build_bank.slugs(["A", "B"], build_bank.given(), {"name_004"})
            build_bank.give(first)
            again = build_bank.slugs(["A", "AA", "B"], build_bank.given(), {"name_004", "name_005", "name_006"})
        self.assertEqual({"A": "name_005", "AA": "name_007", "B": "name_006"}, again)

    def test_the_installed_day_keeps_every_number_of_the_bank(self):
        _, names, missing = build_bank.script(["en"])
        known = build_bank.bank()["names"]
        self.assertEqual([n for n in names if n in known and names[n] != known[n]], [])
        self.assertEqual(missing, [])

    def test_the_new_lines_places_are_said_in_every_language(self):
        for lang in ("ml", "hi", "ta", "en"):
            self.assertIsNotNone(texts.name(lang, "Mettupalayam", "Rameswaram", "Pearl City Superfast Express", "Dindigul Junction"), lang)

if __name__ == "__main__":
    unittest.main()
