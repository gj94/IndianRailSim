"""The wide roads (tertiary and above) that cross the rails with neither a bridge nor a gate, and what becomes of each.

    python tools/maps/wide_roads.py --nodes <raw map .osm.pbf>      the map's own gates beside our tracks -> map_gates.json
    python tools/maps/wide_roads.py <log of road_surfaces.py>...    the roads in its output -> wide_roads.json, and the table

Both files lie beside this tool. The rules are in docs/road-shifts.md, "Wide roads across the rails"; first match wins.
Needs .local/scenery-context.json (tools/export_scenery_context.gd). Map data (c) OpenStreetMap contributors, ODbL 1.0."""
import argparse, ast, json, math, re, sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

HERE = Path(__file__).parent
ROOT = HERE.parents[1]
NODES, ROADS = HERE/"map_gates.json", HERE/"wide_roads.json"
ON_TRACK = 12.0     # a gate of the map this near one of our tracks is a gate on it
SAME = 20.0         # the map's gate is this road's
OURS = 25.0         # a gate of the game this near: the road is a piece of that crossing
OLD = 100.0         # a bridge or a gate of the game this near has replaced the road
TWIN = 12.0         # a bridge this near over a cutting: the road is its other carriageway
SIDE = (25, 40, 60) # where the land beside the line is read
UNDER, OVER = 3.0, -4.0
CLEAR = 5.0         # m from the rails to a road that already goes over them
HEIGHTS = [ROOT/"assets/models/scenery"/n for n in ("road-surfaces.json", "road-surfaces-extension.json")]
RULES = dict(ours="a piece of a crossing that has its gate", gate="the map has a gate", longer="the bridge of the map goes on: the road is over the rails already", old="old road: a bridge or a gate within 100 m",
             under="under the railway", bank="a bank with no bridge of ours in it: the road ends", over="over it from bank to bank", ramps="a bridge with ramps", station="a bridge at a station",
             end="nothing in the map: the road ends")


def rule(row):
    """What becomes of a road. `row`: gate_map, gate, bridge (m to the nearest), land [m the rails lie over the land, two
    sides], clear (m from the rails up to the road as it is drawn, or None), deck (the railway has a bridge there), kind, oneway, tracks, station."""
    if row["gate"] <= OURS:
        return "ours"
    if row["gate_map"] is not None and row["gate_map"] <= SAME:
        return "gate"
    if max(row["land"]) <= OVER and row["bridge"] < TWIN:
        return "over"
    if (row.get("clear") or 0) >= CLEAR:
        return "longer"
    if min(row["bridge"], row["gate"]) < OLD:
        return "old"
    if row["deck"]:
        return "under"
    if min(row["land"]) >= UNDER:
        return "bank"
    if max(row["land"]) <= OVER:
        return "over"
    if row["kind"].split("_")[0] in ("motorway", "trunk", "primary") or row["oneway"]:
        return "ramps"
    if row["station"] or row["tracks"] >= 3:
        return "station"
    return "end"


def rails(context):
    return [(LineString([(a[0], a[2]), (b[0], b[2])]), (a[1]+b[1])/2, r["id"]) for r in context["rails"]
            for a, b in zip(r["points"], r["points"][1:]) if (a[0], a[2]) != (b[0], b[2])]


def map_gates(source, context):
    import osmium
    from kerala_route import xy
    tree, out = STRtree([s[0] for s in rails(context)]), []
    for n in osmium.FileProcessor(str(source), osmium.osm.NODE).with_filter(osmium.filter.KeyFilter("railway")):
        if n.tags.get("railway") != "level_crossing":
            continue
        at = [round(v, 1) for v in xy(n.location.lon, n.location.lat)]
        if len(tree.query(Point(at), predicate="dwithin", distance=ON_TRACK)):
            out.append(dict(node=n.id, at=at, **{k: n.tags[t] for k, t in (("barrier", "crossing:barrier"), ("access", "access"), ("layer", "layer")) if t in n.tags}))
    return sorted(out, key=lambda r: r["node"])


def listed(logs):
    out = {}
    for log in logs:
        for m in re.finditer(r"wide roads cross.*?: (\{.*\})", Path(log).read_text(encoding="utf8")):
            out.update(ast.literal_eval(m[1]))
    return out


def clearances(ways, context, files):
    """{way: m from the rails up to the road at its lowest crossing}, from the road heights as they are."""
    seg, out = rails(context), {}
    tree = STRtree([s[0] for s in seg])
    for path in files:
        for way, ax, az, ah, bx, bz, bh, _ in json.loads(Path(path).read_text(encoding="utf8"))["segments"]:
            if way in ways:
                line = LineString([(ax, az), (bx, bz)])
                for i in tree.query(line, predicate="intersects"):
                    out[way] = min(out.get(way, math.inf), round((ah+bh)/2-seg[int(i)][1], 1))
    return out


def survey(ways, context, clear):
    import gates_at_bridges as G, road_surfaces as S
    of, tiles, seg = G.grounds(context), G.Tiles(False), rails(context)
    tree = STRtree([s[0] for s in seg])
    # (not the gates that added_gates.py took from the map for these very roads)
    added = [(g["point"][0], g["point"][2]) for g in json.loads((HERE/"added_gates.json").read_text(encoding="utf8"))["added"]] if (HERE/"added_gates.json").exists() else []
    ours = STRtree([Point(g["point"][0], g["point"][2]) for g in json.loads(
        (ROOT/"assets/models/scenery/level-crossings.json").read_text(encoding="utf8"))["crossings"]
        if all(math.dist(a, (g["point"][0], g["point"][2])) > 2 for a in added)])
    mapped = STRtree([Point(n["at"]) for n in json.loads(NODES.read_text(encoding="utf8"))["gates"]])
    zones = STRtree([Polygon(z["ring"]) for z in context["zones"]])
    far = lambda t, p: round(float(t.geometries[t.nearest(p)].distance(p)), 1)
    out = []
    for way, at in sorted(ways.items()):
        near = tiles.near(at, 260)
        own = [f for f in near if f[0] == "road" and f[1] == way]
        hit = next(((seg[int(i)], LineString(f[3])) for f in own for i in tree.query(LineString(f[3]), predicate="intersects")), None)
        if hit is None:
            continue
        (track, rail, _), line = hit
        p, tags = track.intersection(line).representative_point(), own[0][2]
        k = line.project(p)
        a, b = line.interpolate(max(0, k-5)), line.interpolate(min(line.length, k+5))
        n = math.hypot(b.x-a.x, b.y-a.y) or 1
        d, ground = ((b.x-a.x)/n, (b.y-a.y)/n), of((p.x, p.y))
        land = [round(rail-sum(ground.dem(p.x+d[0]*q*z, p.y+d[1]*q*z) for q in SIDE)/len(SIDE), 1) for z in (-1, 1)]
        across = LineString([(p.x-d[0]*25, p.y-d[1]*25), (p.x+d[0]*25, p.y+d[1]*25)])
        beside = ground.nearest(p)
        bridge = [LineString(f[3]).distance(p) for f in near if f[0] == "road" and f[2].get("bridge", "no") != "no"
                  and f[2].get("highway") not in S.FOOT and len(tree.query(LineString(f[3]), predicate="dwithin", distance=8))]
        row = dict(way=way, at=[round(p.x), round(p.y)], kind=tags["highway"], land=land,
                   tracks=len({seg[int(i)][2] for i in tree.query(across, predicate="intersects")}),
                   bridge=round(min(bridge+[999.0]), 1), gate=min(999.0, far(ours, p)), clear=clear.get(way), gate_map=(lambda v: v if v < 60 else None)(far(mapped, p)),
                   deck=bool(beside[1] < 8 and ground.rail_bridge(beside[0], beside[3])), oneway=tags.get("oneway") == "yes",
                   station=len(zones.query(p, predicate="dwithin", distance=60)) > 0)
        row["rule"] = rule(row)
        out.append(row)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("logs", nargs="*")
    ap.add_argument("--nodes")
    ap.add_argument("--heights", nargs=2, default=HEIGHTS)
    ap.add_argument("--context", default=str(ROOT/".local/scenery-context.json"))
    o = ap.parse_args()
    context = json.loads(Path(o.context).read_text(encoding="utf8"))
    write = lambda path, key, note, rows: path.write_text('{"note": %s,\n"%s": [\n%s\n]}\n' % (
        json.dumps(note), key, ",\n".join(json.dumps(r) for r in rows)), encoding="utf8", newline="\n")
    if o.nodes:
        rows = map_gates(o.nodes, context)
        write(NODES, "gates", "Nodes railway=level_crossing of the map within %g m of our tracks (%s). (c) OpenStreetMap contributors, ODbL 1.0."
              % (ON_TRACK, Path(o.nodes).name), rows)
        print(len(rows), "gates of the map on our tracks")
    if o.logs:
        # (A road that has its bridge, its gate or its end is no longer in the output: it stays in the file.)
        known = {r["way"]: r for r in json.loads(ROADS.read_text(encoding="utf8"))["roads"]} if ROADS.exists() else {}
        ways = {**{w: r["at"] for w, r in known.items()}, **{w: at for w, at in listed(o.logs).items() if not w.endswith("b")}}
        # (one that ends now has no height at the rails: what it had stays in the file)
        clear = {**{w: r.get("clear") for w, r in known.items()}, **clearances(ways, context, o.heights)}
        rows = survey(ways, context, clear)
        write(ROADS, "roads", "Made by tools/maps/wide_roads.py; the rules are in docs/road-shifts.md. Metres to the nearest bridge, gate of the game and gate of the map.", rows)
        count = Counter(r["rule"] for r in rows)
        print("| what | roads |\n|---|---:|\n"+"\n".join(f"| {RULES[k]} | {count[k]} |" for k in RULES if count[k])+f"\n| together | {len(rows)} |")


if __name__ == "__main__":
    main()
