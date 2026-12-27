"""The new services of a candidate day by stretch of line and hour, and as a list
(docs/extension-plan.md, section 13).

  py -I tools/extension_day_table.py <candidate pack.json> [--list]
Read-only."""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DAY = {s["id"]: s for s in json.load(open(os.path.join(ROOT, "art", "timetables", "kerala-round-the-clock.json"), encoding="utf-8"))["services"]}
# Stretch, and the pairs of stations (or portals beside them) a train on it calls at or runs between.
A = ["NCJ", "TEN", "MDU", "DG"]
STRETCHES = [("Nagercoil–Tirunelveli", "NCJ", "TEN"), ("Tirunelveli–Madurai", "TEN", "MDU"), ("Madurai–Dindigul", "MDU", "DG"),
             ("Dindigul–Pollachi", "DG", "POY"), ("Pollachi–Palakkad", "POY", "PGT"), ("Pollachi–Coimbatore", "POY", "CBE"),
             ("Tiruchendur branch", "TEN", "PCO"), ("Tenkasi branch", "TEN", "TYT"), ("Tuticorin branch", "MEJ", "PYM"), ("Rameswaram branch", "MDU", "MES")]
BINS = [(0, 3), (3, 6), (6, 9), (9, 12), (12, 15), (15, 18), (18, 21), (21, 24)]


def minutes(s):
    h, m = map(int, s["departure"].split(":"))
    return h * 60 + m


def code(stop):
    return stop["block"].split("_P")[0]


def hhmm(m):
    return f"{int(m // 60) % 24:02d}:{int(m % 60):02d}"


def main():
    pack = json.load(open(sys.argv[1], encoding="utf-8"))["services"]
    new = [s for s in pack if s["id"] not in DAY]
    longer = [s for s in pack if s["id"] in DAY and s["stops"] != DAY[s["id"]]["stops"]]
    print(f"{len(pack)} services: {len(DAY)} of the day ({len(longer)} of them carried further), {len(new)} new")
    print("| Stretch | " + " | ".join(f"{a:02d}–{b:02d}" for a, b in BINS) + " | All | VB / SF / Mail / Local |")
    print("|---|" + "---|" * (len(BINS) + 2))
    for name, a, b in STRETCHES:
        row, kinds = [0] * len(BINS), {k: 0 for k in "VSML"}
        for s in new + longer:
            codes = [code(x) for x in s["stops"]]
            if a not in codes or b not in codes:
                continue
            i, j = sorted((codes.index(a), codes.index(b)))
            if name == "Pollachi–Coimbatore" and "PGT" in codes[i:j]:
                continue
            t = minutes(s) + s["stops"][i]["minutes_from_origin"] + s["stops"][i]["dwell_minutes"]
            row[int(t % 1440 // 180)] += 1
            kinds[s["id"][0]] += 1
        print(f"| {name} | " + " | ".join(str(x) if x else "" for x in row) + f" | {sum(row)} | {kinds['V']} / {kinds['S']} / {kinds['M']} / {kinds['L']} |")
    if "--list" in sys.argv:
        print("| No. | Train | From | To | Stops | Stock |\n|---|---|---|---|---|---|")
        for s in sorted(new + longer, key=lambda s: ("VSML".index(s["id"][0]), int(s["id"][1:]))):
            j = s["journey"]
            end = minutes(s) + s["stops"][-1]["minutes_from_origin"]
            tag = "" if s in new else " (carried further)"
            print(f"| {s['id']} | {s['name'].replace(j['origin'] + '–' + j['destination'] + ' ', '')}{tag} | {j['origin']} {hhmm(minutes(s))} | {j['destination']} {hhmm(end)} | {len(s['stops'])} | {s['stock']} |")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    sys.stdout.reconfigure(encoding="utf-8")
    main()
