"""One level for one lake (docs/road-shifts.md, "Water beside the railway").

The map draws a lake or a river in pieces, and each piece had the level of its own lowest ground: where two of them
touched, the water had a step with a wall in it. Pieces that touch get the lowest level of them all where they are one
water: the same name, or no more than STEP apart. Ponds with a bank between them and a greater step keep theirs.

  <python with shapely> tools/maps/water_levels.py [-v]

Writes assets/open_trackside/works/water_levels.json: {way: level}, only what differs from the map data. It is read
wherever a tile is read (shifted_roads.py and game/water_levels.gd)."""
import json
from pathlib import Path
import sys

from shapely.geometry import shape
from shapely.strtree import STRtree
from shapely.affinity import translate

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT/"assets/open_trackside/works/water_levels.json"
STEP = 2.0      # m between two pieces of one water, at most
TOUCH = .3      # m between their edges
ALONG = 1.0     # m of edge in common


def joined(pieces):
    """{way: level} for [(way, name, level, shape)]: the common level of the pieces that are one water."""
    tree = STRtree([p[3] for p in pieces])
    pairs = []
    for i, (way, name, level, own) in enumerate(pieces):
        near = own.buffer(TOUCH)
        for j in tree.query(near, predicate="intersects"):
            other = pieces[int(j)]
            if other[0] <= way:
                continue
            long = near.intersection(other[3].boundary).length
            if long >= ALONG:
                pairs.append((not (name and name == other[1]), -long, way, other[0]))
    levels, group = {}, {}
    for way, _, level, _ in pieces:
        levels[way] = min(level, levels.get(way, level))
        group[way] = [way]
    for apart, _, a, b in sorted(pairs):
        if group[a] is group[b]:
            continue
        own = [levels[w] for w in group[a]+group[b]]
        if apart and max(own)-min(own) > STEP:
            continue
        group[a] += group[b]
        for w in group[b]:
            group[w] = group[a]
    return {way: min(levels[w] for w in own) for way, own in group.items()}


def main():
    import road_surfaces as S
    pieces, paths = [], {}
    for source in (S.COAST, S.DINDIGUL):
        for p in S.tile_paths(source):
            paths[p.stem] = p
    for stem, p in sorted(paths.items()):
        x, z = map(int, stem.split("_"))
        for f in json.loads(p.read_text(encoding="utf8")).get("features", []):
            if f["kind"] == "water":
                own = shape(f["geometry"]).buffer(0)
                if not own.is_empty:
                    pieces.append((f["id"], f.get("tags", {}).get("name", ""), float(f.get("water_height", 0.0)), translate(own, x*512, z*512)))
    was = {}
    for way, _, level, _ in pieces:
        was.setdefault(way, set()).add(round(level, 2))
    # (A river with a level of its own in each tile, down a hill, keeps them.)
    level = joined([p for p in pieces if len(was[p[0]]) == 1])
    out = {way: round(v, 2) for way, v in sorted(level.items()) if was[way] != {round(v, 2)}}
    OUTPUT.write_text(json.dumps(dict(source="tools/maps/water_levels.py", levels=out), separators=(",", ":"))+"\n", encoding="utf8", newline="\n")
    drop = sorted(((max(was[w])-v, w) for w, v in out.items()), reverse=True)
    print(f"{len(level)} waters, {sum(len(v) > 1 for v in was.values())} with several levels of their own; {len(out)} get the level of their neighbour, "
          f"by {drop[len(drop)//2][0]:.1f} m in the middle, {drop[0][0]:.1f} m at most ({drop[0][1]})")
    if "-v" in sys.argv:
        for d, w in drop[:30]:
            print("  ", w, was[w], "->", out[w])


if __name__ == "__main__":
    main()
