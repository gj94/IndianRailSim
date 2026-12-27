"""Where a road crosses over the railway on a bridge: data/terrain/road_overbridges.json, for what
a train sounds like under one (docs/structure-sounds.md). From the mapped roads and railways in the
scenery tiles that the game draws the bridges from (game/geographic_road_surface.gd).

    py tools/find_road_overbridges.py

A road over the railway: tagged as a bridge, not a level below, meeting in plan a railway that is
not itself on a bridge or in a tunnel. The ways of one bridge (two carriageways, a split way)
within 4 m along the track are one. Every value is in absolute metres, as the crossings' are.
"""
import json, math, os, sys

ROOT = "data/routes"
# As the game draws them (game/geographic_road_surface.gd WIDTHS); others 4 m.
WIDTHS = {"motorway": 10, "trunk": 9, "primary": 7.5, "secondary": 6.5, "tertiary": 5}
FOOT = {"footway", "path", "steps", "pedestrian", "cycleway", "corridor", "proposed", "construction", ""}


def lines(g):
    return g["coordinates"] if g["type"] == "MultiLineString" else [g["coordinates"]] if g["type"] == "LineString" else []


def layer(tags):
    try: return float(tags.get("layer", "0"))
    except ValueError: return 0.0


def segments(features, kind, keep, ox, oz):
    for f in features:
        if f["kind"] != kind or not keep(f["tags"]): continue
        for line in lines(f["geometry"]):
            for a, b in zip(line, line[1:]):
                yield f, (a[0] + ox, a[1] + oz), (b[0] + ox, b[1] + oz)


def crossing(a, b, c, d):
    r = (b[0] - a[0], b[1] - a[1]); s = (d[0] - c[0], d[1] - c[1])
    k = r[0] * s[1] - r[1] * s[0]
    if abs(k) < 1e-9: return None
    t = ((c[0] - a[0]) * s[1] - (c[1] - a[1]) * s[0]) / k
    u = ((c[0] - a[0]) * r[1] - (c[1] - a[1]) * r[0]) / k
    return (a[0] + r[0] * t, a[1] + r[1] * t) if 0 <= t <= 1 and 0 <= u <= 1 else None


def unit(a, b):
    n = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
    return [round((b[0] - a[0]) / n, 4), round((b[1] - a[1]) / n, 4)]


def main():
    found = []
    seen = set()
    for route in sorted(os.listdir(ROOT)):
        folder = os.path.join(ROOT, route, "tiles")
        if not os.path.isdir(folder): continue
        for name in sorted(os.listdir(folder)):
            if not name.endswith(".json"): continue
            tile = json.load(open(os.path.join(folder, name), encoding="utf8"))
            x, z = (int(v) for v in name[:-5].split("_"))
            features = tile["features"]
            over = lambda t: t.get("bridge", "no") != "no" and t.get("highway", "") not in FOOT and layer(t) >= 0
            under = lambda t: t.get("railway", "") == "rail" and t.get("bridge", "no") == "no" and t.get("tunnel", "no") == "no"
            roads = list(segments(features, "road", over, x * 512.0, z * 512.0))
            if not roads: continue
            rails = list(segments(features, "rail", under, x * 512.0, z * 512.0))
            for f, a, b in roads:
                for g, c, d in rails:
                    p = crossing(a, b, c, d)
                    if p is None: continue
                    key = (f["id"], round(p[0]), round(p[1]))
                    if key in seen: continue
                    seen.add(key)
                    found.append({"point": [round(p[0], 2), round(p[1], 2)], "road": unit(a, b), "track": unit(c, d),
                                  "width": WIDTHS.get(f["tags"]["highway"], 4), "way": f["id"]})
    # The tracks of one line: one bridge.
    out = []
    for item in found:
        for other in out:
            to = (item["point"][0] - other["point"][0], item["point"][1] - other["point"][1])
            along = abs(to[0] * other["track"][0] + to[1] * other["track"][1])
            if math.hypot(*to) < 60 and along < 4 + .5 * abs(other["track"][0] * other["road"][0] + other["track"][1] * other["road"][1]) * math.hypot(*to) * 2:
                other["width"] = max(other["width"], item["width"]); other["tracks"] += 1
                break
        else:
            out.append({**item, "tracks": 1})
    with open("data/terrain/road_overbridges.json", "w", newline="\n") as f:
        f.write('{"source":"tools/find_road_overbridges.py from the mapped roads and railways of the scenery tiles (OpenStreetMap contributors)","bridges":[\n')
        f.write(",\n".join(json.dumps(o, separators=(",", ":")) for o in out))
        f.write("\n]}\n")
    print(len(found), "meetings,", len(out), "bridges")


if __name__ == "__main__":
    main()
