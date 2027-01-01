"""The level of a wide river beside the railway, without steps (docs/road-shifts.md, "Water beside the railway").

A river mapped as one area has a level of its own in each tile of the map: the lowest ground there. That follows it down
a hill, but the ground data is rough, and where the ground of two tiles differs by some metres the water had a step with
a wall of earth in it, right across the Kaveri beside the railway's bridge. Here, in the tiles within NEAR of one where a
track meets the river, a tile's water lies at most FALL over that of the next one (so low that no wall is drawn between
them: geographic_water_bank.gd water_goes_on()). It is only ever lowered. A greater step than MOST is left: the ground falls there.

  <python> tools/maps/river_levels.py

Reads data/routes/kerala_chennai/tiles, writes assets/open_trackside/works/river_levels-chennai.json:
{way: {"<level in the map data>:<points of its outline>": level}}, by which game/water_levels.gd knows a piece of river
again; and "bridges", {<first chainage, whole metres>: level}, the lowest water under a railway bridge there, where its piers stand
(game/rail_bridge_works.gd). Read with the line into Chennai only."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BRIDGES = ROOT/"assets/open_trackside/works/rail_bridges-chennai.json"
OUTPUT = ROOT/"assets/open_trackside/works/river_levels-chennai.json"
FALL = .09      # m from tile to tile, at most
MOST = 4.0      # m; a greater step stays
NEAR = 2        # tiles


def eased(levels, near):
    """{tile: level} of one river, lowered in the tiles `near` until no two neighbours of them differ by more than FALL."""
    out = {tile: levels[tile] for tile in near}
    todo = sorted(out)
    while todo:
        x, z = todo.pop()
        for n in ((x+1, z), (x-1, z), (x, z+1), (x, z-1)):
            if n in out and out[n] > out[x, z]+FALL+1e-6 and levels[n]-levels[x, z] <= MOST:
                out[n] = round(out[x, z]+FALL, 2)
                todo.append(n)
    return out


def main():
    rivers, pieces, rails = {}, {}, set()
    for p in sorted((ROOT/"data/routes/kerala_chennai/tiles").glob("*.json")):
        text = p.read_text(encoding="utf8")
        water = '"water"' in text
        if not water and '"rail"' not in text:
            continue
        tile = tuple(map(int, p.stem.split("_")))
        for f in json.loads(text).get("features", []):
            if f["kind"] == "rail":
                rails.add(tile)
            elif f["kind"] == "water":
                level = float(f.get("water_height", 0.0))
                own = rivers.setdefault(f["id"], {})
                own[tile] = min(level, own.get(tile, level))
                pieces.setdefault(f["id"], []).append((tile, level, len(f["geometry"]["coordinates"][0])))
    table, lowered = {}, {}
    for way, levels in sorted(rivers.items()):
        if len(set(levels.values())) < 2:
            continue
        met = [t for t in levels if t in rails]
        near = {t for t in levels if any(max(abs(t[0]-m[0]), abs(t[1]-m[1])) <= NEAR for m in met)}
        now, rows = eased(levels, near), {}
        for tile, level, points in pieces[way]:
            if tile in now and now[tile] < level-.005:
                key = f"{level:g}:{points}"
                rows[key] = min(now[tile], rows.get(key, 1e9))
                lowered[tile] = min(rows[key], lowered.get(tile, 1e9))
        if rows:
            table[way] = dict(sorted(rows.items()))
            print(way, len(near), "of", len(levels), "tiles near a track, lowered by up to %.1f m" % max(float(k.split(":")[0])-v for k, v in rows.items()))
    under = {}
    for row in json.loads(BRIDGES.read_text(encoding="utf8"))["bridges"]:
        if row.get("water") is None or "bed" not in row:
            continue
        levels = [lowered[t] for t in {(int(p[0]//512), int(p[2]//512)) for p in row["bed"]["line"]} if t in lowered]
        if levels and min(levels) < row["water"]-.005:
            under[str(round(row["start"]))] = min(levels)
            print("bridge", round(row["start"]), row["water"], "->", min(levels))
    OUTPUT.write_text(json.dumps(dict(source="tools/maps/river_levels.py", rivers=table, bridges=under), separators=(",", ":"))+"\n", encoding="utf8", newline="\n")


if __name__ == "__main__":
    main()
