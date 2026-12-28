"""The planned day in plain words, as Markdown, for docs/whole-map/planner.md: trains by class, the longest journeys,
the trains of each line, and the first and last trains at the large stations.

  py -I tools/timetables/whole_map/day_summary.py <pack.json> [--lines=dindigul,pollachi] [--write=docs/whole-map/planner.md]
--lines: lines whose trains are listed one by one.
--write puts it between the two marks in that file. Everything is read from the pack and the exported railway; the lines
are named after their large stations. A day counts from 03:00 to 03:00 here."""
import collections
import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "whole_map"))
from day_model import Day, hhmm  # noqa: E402

NAMES = {"V": "Vande Bharat", "S": "Superfast", "M": "Mail and express", "L": "Stopping"}
BEGIN, END = "<!-- day summary: begin -->", "<!-- day summary: end -->"
START = 180  # minutes


def clock(m):
    return hhmm(m % 1440).strip("+")


def calls(s):
    return [v for v in s.visits if v.stop is not None and not s.stops[v.stop].get("boundary")]


def main():
    pack = [a for a in sys.argv[1:] if not a.startswith("--")][0]
    write = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--write=")), "")
    told = [x for a in sys.argv if a.startswith("--lines=") for x in a.split("=", 1)[1].split(",")]
    day = Day(pack)
    rail, out = day.railway, []
    classes = collections.OrderedDict()
    for low in NAMES:
        rows = [s for s in day.services if s.cls == low]
        classes[low] = rows
    out += [f"{len(day.services)} trains a day, {sum(s.km for s in day.services):,.0f} train-km.", "",
            "| Class | Trains | Average journey on the map | Longest |", "|---|---|---|---|"]
    for low, rows in classes.items():
        far = max(rows, key=lambda s: (s.km, s.id))
        out.append(f"| {NAMES[low]} | {len(rows)} | {sum(s.km for s in rows) / len(rows):.0f} km | {far.km:.0f} km: {far.name} ({far.id}) |")

    out += ["", "**The longest journeys**, by class:", ""]
    for low, rows in classes.items():
        for s in sorted(rows, key=lambda s: (-s.km, s.id))[:4 if low in "SL" else 3]:
            a, b = s.visits[0], s.visits[-1]
            out.append(f"- {s.id} {s.name}: {rail.name(a.code)} {clock(a.dep)} to {rail.name(b.code)} {clock(b.arr)}, {s.km:.0f} km, {len(calls(s))} calls")

    lines = collections.defaultdict(list)
    for code, st in rail.stations.items():
        lines[st.get("line", "")].append(code)
    big = [(line, codes) for line, codes in lines.items() if line and len(codes) > 3]
    out += ["", "**The lines beside the main one.** A train counts for a line when it goes over at least half of it:", "",
            "| Line | Vande Bharat | Superfast | Mail | Stopping | First and last stopping train |", "|---|---|---|---|---|---|"]
    for line, codes in sorted(big, key=lambda x: -len(x[1])):
        here, over = set(codes), collections.defaultdict(list)
        for s in day.services:
            if len({v.code for v in s.visits} & here) * 2 >= len(here):
                over[s.cls].append(s)
        first = sorted((min((v.dep for v in s.visits if v.code in here)) - START) % 1440 + START for s in over["L"])
        out.append(f"| {line.capitalize()} | " + " | ".join(str(len(over[c])) for c in NAMES) + f" | {clock(first[0]) + ' and ' + clock(first[-1]) if first else '-'} |")

    for line in told:
        here = set(lines[line])
        rows = [s for s in day.services if len({v.code for v in s.visits} & here) * 2 >= len(here)]
        out += ["", f"**Trains of the {line.capitalize()} line**, over at least half of it:", ""]
        for low in NAMES:
            mine = sorted((s for s in rows if s.cls == low), key=lambda s: (s.start, s.id))
            if not mine:
                continue
            if low == "L":
                out.append(f"- {NAMES[low]}: " + "; ".join(f"{s.id} {rail.name(s.visits[0].code)} {clock(s.visits[0].dep)} to {rail.name(s.visits[-1].code)} {clock(s.visits[-1].arr)}" for s in mine) + ".")
            else:
                names = {s.name: (s.row["journey"]["origin"], s.row["journey"]["destination"]) for s in mine}
                said = []
                for name in sorted(names):
                    a, b = names[name]
                    kind = name.replace(f"{a}–{b} ", "", 1)
                    back = f"{b}–{a} {kind}"
                    if back in names and back < name:
                        continue
                    said.append(name + (" and back" if back in names and back != name else ""))
                out.append(f"- {NAMES[low]} ({len(mine)}): " + "; ".join(said) + ".")

    out += ["", "**First and last trains at the large stations**, from 3 in the morning. Expresses run all night on the main line, so the",
            "stopping trains are given by themselves:", "",
            "| Station | Trains that call | First train | Last train | First stopping train | Last stopping train |", "|---|---|---|---|---|---|"]
    for code in sorted((c for codes in lines.values() for c in codes if rail.major(c)), key=lambda c: rail.name(c)):
        rows = []
        for s, k in day.at_station[code]:
            v = s.visits[k]
            if v.stop is None or v is s.visits[-1] and not s.ends_off()[1]:
                continue
            rows.append(((v.dep - START) % 1440 + START, s))
        rows.sort(key=lambda x: (x[0], x[1].id))
        slow = [r for r in rows if r[1].cls == "L"]
        tell = lambda r: f"{clock(r[0])} to {r[1].row['journey']['destination']}"
        ends = [tell(rows[0]), tell(rows[-1])] if rows else ["-", "-"]
        ends += [tell(slow[0]), tell(slow[-1])] if slow else ["-", "-"]
        total = len({s.id for s, k in day.at_station[code] if s.visits[k].stop is not None})
        out.append(f"| {rail.name(code)} | {total} | " + " | ".join(ends) + " |")
    text = "\n".join(out)
    if not write:
        sys.stdout.reconfigure(encoding="utf-8")
        print(text)
        return
    whole = open(write, encoding="utf-8").read()
    if whole.count(BEGIN) != 1 or whole.count(END) != 1:
        sys.exit(f"{write} has not the two marks {BEGIN} {END}")
    a, rest = whole.split(BEGIN)
    with open(write, "w", encoding="utf-8", newline="\n") as f:
        f.write(a + BEGIN + "\n" + text + "\n" + END + rest.split(END)[1])


if __name__ == "__main__":
    main()
