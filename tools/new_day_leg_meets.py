"""Booked meets of opposing trains over the two single legs of the new day.

Usage: py -I tools/new_day_leg_meets.py [pack] [--window=8]

The Ernakulam Jn-D cabin leg (every train between Ernakulam Jn and the Kottayam
line) and Shoranur's Thrissur leg (Shoranur-B cabin: every train calling at
Shoranur from or towards Thrissur) are single line. When opposing trains reach
the two ends within a few minutes of each other the dispatcher may hold each
for the other (docs/new-day.md, the waits pass). This lists, from the pack's
booked times, each train's time at the leg's junction station (departure onto
the leg, or arrival off it) and every opposing pair within --window minutes.
Read-only; booked times only (lateness on the day widens the window).
"""
import json
import sys

KOTTAYAM = {"TRTR", "KFE", "MNTT", "KPTM", "PVRD", "VARD", "KDTY", "KRPP", "ETM", "KFQ", "KTYM", "CGV", "CGY",
            "TRVL", "CNGR", "CYN", "MVLK", "KYJ", "ERSD"}
THRISSUR_SIDE = {"VTK", "MUC", "WKI", "MGK", "PNQ", "TCR", "OLR", "PUK", "NYI", "IJK", "CKI", "AWY", "ERN", "ERS",
                 "GUV", "AMLR", "KUC", "AFK", "IPL", "KLMR", "DINR", "KRAN", "CWR"}


def minutes(text):
    h, m = text.split(":")
    return int(h) * 60 + int(m)


def clock(m):
    m = int(round(m)) % 1440
    return f"{m // 60:02d}:{m % 60:02d}"


def uses(pack):
    """(time at the junction station, leg, 'out'/'in', id) for every use of either leg."""
    out = []
    for s in pack["services"]:
        stops = s["stops"]
        d0 = minutes(s["departure"])
        codes = [st["block"].split("_")[0] for st in stops]
        for i, c in enumerate(codes):
            arr = d0 + stops[i]["minutes_from_origin"]
            dep = arr + stops[i]["dwell_minutes"]
            nxt = codes[i + 1] if i + 1 < len(codes) else None
            prv = codes[i - 1] if i > 0 else None
            if c == "ERS":
                if nxt in KOTTAYAM:
                    out.append((dep, "ERS-D cabin", "out", s["id"]))
                if prv in KOTTAYAM:
                    out.append((arr, "ERS-D cabin", "in", s["id"]))
            if c == "SRR":
                if nxt in THRISSUR_SIDE:
                    out.append((dep, "SRR-B cabin", "out", s["id"]))
                if prv in THRISSUR_SIDE:
                    out.append((arr, "SRR-B cabin", "in", s["id"]))
    return sorted(out)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    window = 8.0
    for a in sys.argv[1:]:
        if a.startswith("--window="):
            window = float(a.split("=", 1)[1])
    pack = json.load(open(args[0] if args else "art/timetables/kerala-round-the-clock.json", encoding="utf-8"))
    u = uses(pack)
    for leg in ("ERS-D cabin", "SRR-B cabin"):
        rows = [x for x in u if x[1] == leg]
        pairs = []
        for i, a in enumerate(rows):
            for b in rows[i + 1:]:
                if b[0] - a[0] > window:
                    break
                if a[2] != b[2]:
                    pairs.append((a, b))
        print(f"{leg}: {len(rows)} uses, {len(pairs)} opposing pairs within {window:.0f} min")
        for a, b in pairs:
            print(f"  {clock(a[0])} {a[3]} {a[2]:3} | {clock(b[0])} {b[3]} {b[2]:3}")


if __name__ == "__main__":
    main()
