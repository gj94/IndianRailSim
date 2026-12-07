"""Audit table for a made (or trial) day of Kerala Round the Clock (docs/new-day.md).

Usage: py -I tools/new_day_audit.py LABEL=<run folder or audit.json> [LABEL=...]

Prints one row per run: services finished/total, safety events, the longest
waits (minutes, service id and place), calls waiting over 10 / 20 / 30 minutes,
overtakes (places, overnight 22:00-05:00), crossings, then, per new line, the
services that call there or pass, each way, and the reversals made.
Read-only.
"""
import json
import os
import sys

# Station codes of each new line (data/routes/kerala_coast/lines/*.json).
LINES = {
    "Palakkad line": ["MNUR", "OTP", "LDY", "MNY", "PLL", "PGT", "KJKD", "WRA", "ETMD", "MDKI", "PTJ", "CBE"],
    "Nilambur branch": ["VDKS", "VPZ", "KZC", "CQA", "AAM", "PKQ", "MLTR", "TUV", "TDPM", "VNB", "NIL"],
    "Guruvayur branch": ["AMLR", "GUV"],
}


def clock(seconds):
    s = int(round(seconds)) % 86400
    return f"{s // 3600:02d}:{s % 3600 // 60:02d}"


def load(path):
    if os.path.isdir(path):
        path = os.path.join(path, "audit.json")
    return json.load(open(path, encoding="utf-8"))


def codes_of(data):
    # Booked stop roads are named <CODE>_P<n> or <CODE>_PORTAL_<lane>.
    out = {}
    for sid, s in data["services"].items():
        out[sid] = [str(stop.get("block", "")).split("_")[0] for stop in s.get("booked_stops", [])]
    return out


def summarise(label, data):
    a = data["audit"]
    waits = data["station_waits"] + data["signal_waits"]
    waits.sort(key=lambda w: -w["seconds"])
    top = ", ".join(f"{w['seconds'] / 60:.1f} ({w['id']} at {w['station']})" for w in waits[:5])
    over = [len([w for w in data["station_waits"] if w["seconds"] > m * 60]) for m in (10, 20, 30)]
    hist = data.get("history", [])
    ot = [h for h in hist if h["kind"] == "overtake"]
    cr = [h for h in hist if h["kind"] == "crossing"]
    night = [h for h in ot if (h["time"] % 86400) >= 79200 or (h["time"] % 86400) < 18000]
    print(f"| {label} | {a['finished']}/{a['total']} | {len(a['events'])} | {a['maximum_wait'] / 60:.1f} | {top} | "
          f"{over[0]} / {over[1]} / {over[2]} | {len(ot)} ({len(set(h['station'] for h in ot))}, {len(night)}) | {len(cr)} | "
          f"{a.get('peak_active', '-')} | {clock(a.get('clock', 0))} |")
    return ot, cr


def per_line(label, data):
    codes = codes_of(data)
    hist = data.get("history", [])
    print(f"\n{label}: services on each new line (booked to call there; each way by its first and last call on the line)")
    print("| Line | Services | Outward (from the junction) | Inward | Overtakes there | Crossings there |")
    print("|---|---:|---:|---:|---:|---:|")
    for name, line in LINES.items():
        out = inn = 0
        for sid, cs in codes.items():
            on = [i for i, c in enumerate(cs) if c in line]
            if not on:
                continue
            first, last = line.index(cs[on[0]]), line.index(cs[on[-1]])
            if first < last or (first == last and on[0] == len(cs) - 1):
                out += 1
            else:
                inn += 1
        ot = len([h for h in hist if h["kind"] == "overtake" and h["station"] in line])
        cr = len([h for h in hist if h["kind"] == "crossing" and h["station"] in line])
        print(f"| {name} | {out + inn} | {out} | {inn} | {ot} | {cr} |")
    chord = [sid for sid, cs in codes.items() if "ERN" in cs and any(c in cs for c in ("TRTR", "KTYM", "ETM")) and "ERS" not in cs]
    print(f"| Ernakulam chord (Ernakulam Town and the Kottayam line, not Ernakulam Jn) | {len(chord)} | | | | |")
    rev = []
    for sid, s in data["services"].items():
        for i, stop in enumerate(s.get("booked_stops", [])):
            if stop.get("reverse"):
                arr = s.get("actual_arrivals", [])
                dep = s.get("actual_departures", [])
                rev.append(f"{sid}@{str(stop['block']).split('_')[0]}"
                           + (f" {clock(arr[i])}-{clock(dep[i])}" if i < len(arr) and arr[i] >= 0 and i < len(dep) and dep[i] >= 0 else " (not made)"))
    print(f"Reversals booked: {len(rev)}: " + ", ".join(sorted(rev)))


def main():
    runs = []
    for arg in sys.argv[1:]:
        label, _, path = arg.partition("=")
        runs.append((label, load(path)))
    print("| Run | Finished | Safety events | Longest wait (min) | Five longest waits (min, service, place) | Calls waiting over 10 / 20 / 30 min | Overtakes (places, overnight) | Crossings | Peak trains | Last clock |")
    print("|---|---|---|---|---|---|---|---|---|---|")
    for label, data in runs:
        summarise(label, data)
    for label, data in runs:
        per_line(label, data)


if __name__ == "__main__":
    main()
