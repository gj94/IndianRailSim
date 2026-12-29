"""worth.py: the order of worth of the trains added on 27 December 2026, for the planner: worth.txt.
  python worth.py        reads catalogue.json, writes worth.txt; run make_catalogue.py again after it
A pair counts as one. Points: 3 for every train it would overtake or be overtaken by at the catalogue's times (the spare
ones count a third) and 1 for every 25 km here. First come the pairs without which a kind of engine or unit has
fewer than four trains, then the real ones, then the made-up ones."""
import collections
import os

import check_catalogue
import railway

HERE = os.path.dirname(os.path.abspath(__file__))
MARK = "# ---- Added for the fuller day"
SOUTH = "# ==== The Tamil Nadu side"


def main():
    r = railway.Railway()
    rows = railway.load(os.path.join(HERE, "catalogue.json"))["services"]
    by_key = {x["key"]: x for x in rows}
    text = open(os.path.join(HERE, "trains.txt"), encoding="utf-8").read().split(MARK)[1]
    new = [tuple(line.split("|")[:2]) for line in text.splitlines()[1:] if "|" in line and line[0] != "#"]
    new += [("N-ERSKTYM",), ("56722", "56721"), ("X-CBENCJ", "X-NCJCBE")]
    south = open(os.path.join(HERE, "locals.txt"), encoding="utf-8").read().split(SOUTH)[1]
    lines = [line.split("|") for line in south.splitlines() if "|" in line and line[0] != "#"]
    new += [(a[0], b[0]) for a, b in zip(lines[::2], lines[1::2]) if a[3] not in check_catalogue.LIGHT]
    at, way = {}, {}
    for x in rows:
        at[x["key"]] = {}
        for c, m in r.schedule(x)[0]:
            at[x["key"]].setdefault(c, m)
        way[x["key"]] = list(at[x["key"]])

    def meetings(a, b):
        """Whether a passes b or b passes a: they share a way and change places on it."""
        A, B = at[a], at[b]
        common = [c for c in way[a] if c in B]
        if len(common) < 3 or B[common[0]] > B[common[-1]]:
            return False
        return any((A[common[0]] - B[common[0]] - o) * (A[common[-1]] - B[common[-1]] - o) < 0 for o in (-1440, 0, 1440))

    kinds = collections.Counter(x["stock"] for x in rows)
    order = []
    for pair in new:
        met = [(k, o) for k in pair for o in at if o != k and meetings(k, o)]
        points = sum(1 if by_key[o]["must"] == "spare" else 3 for _, o in met) + sum(r.km(r.expand(by_key[k]["route"])[0]) for k in pair) / 25
        few = any(kinds[by_key[k]["stock"]] - len(pair) < check_catalogue.FEWEST for k in pair)
        made_up = all(by_key[k]["evidence"] == "invented" for k in pair)
        order.append((not few, made_up, -points, pair, {k: sum(1 for a, _ in met if a == k) for k in pair}))
    order.sort(key=lambda o: o[:4])
    lines = ["%d|%s|%d|%d" % (n, k, -points, met[k]) for n, (_, _, points, pair, met) in enumerate(order, 1) for k in pair]
    with open(os.path.join(HERE, "worth.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write("# Made by worth.py. place|train|points of the pair|trains it passes or is passed by at the catalogue's times\n" + "\n".join(lines) + "\n")
    print(len(order), "pairs,", len(lines), "trains")


if __name__ == "__main__":
    main()
