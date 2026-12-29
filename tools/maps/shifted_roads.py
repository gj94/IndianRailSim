"""The roads as the game draws them: a map tile with the lines of road-shifts.json in place (docs/road-shifts.md).

game/road_shifts.gd does the same in the game. Whatever reads the roads of data/routes/*/tiles goes through apply()."""
import base64
from collections import Counter
import json
import math
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT/"assets/models/scenery/road-shifts.json"
WORKS = ROOT/"assets/models/scenery/crossing-works.json"
ADDED = Path(__file__).with_name("added_gates.json")
MORE = 128      # a line with this added to its number is one more piece of that line: a street ends at a ramp and goes on beyond
_table = None


def works():
    """The gates that stood on railway bridges (gates_at_bridges.py): {under, moved, dropped, dug}."""
    return json.loads(WORKS.read_text(encoding="utf8")) if WORKS.exists() else {}


def mapped():
    """The gates of the map that the game had not (added_gates.py), as rows of data/terrain/level_crossings.json."""
    return json.loads(ADDED.read_text(encoding="utf8"))["added"] if ADDED.exists() else []


def gates(rows, under=False, added=True):
    """The map's level crossings as they are built: none on a railway bridge. `under`: also the places where a road goes
    below a bridge, marked `under`. `added`: with those of the map that the game had not. A crossing that is not in the
    map's place has that in `was`."""
    found, out = works(), []
    gone = {r["id"] for r in found.get("dropped", [])}
    below, moved = ({r["id"]: r for r in found.get(k, [])} for k in ("under", "moved"))
    for row in rows:
        if row["id"] in gone or row["id"] in below and not under:
            continue
        new = below.get(row["id"], moved.get(row["id"]))
        if new:
            row = dict(row, was=row["point"], point=new["point"], shift=new["shift"], track=new.get("track", row["track"]), under=row["id"] in below)
        out.append(row)
    return out+(mapped() if added else [])


def pieces(geometry):
    """A geometry's lines as lists of points, in the order the file counts them."""
    return [geometry["coordinates"]] if geometry["type"] == "LineString" else (
        geometry["coordinates"] if geometry["type"] == "MultiLineString" else [])


def unpack(row):
    """{(road id, which one of that id in the tile, which line of it): [[x, z], ...]} of one tile's text."""
    raw = zlib.decompress(base64.b64decode(row[1]))
    count, at, out = struct.unpack_from("<H", raw)[0], 2, {}
    for _ in range(count):
        size = raw[at]
        way = raw[at+1:at+1+size].decode()
        nth, part, points = struct.unpack_from("<HBH", raw, at+1+size)
        at += 6+size
        flat = struct.unpack_from(f"<{points*2}H", raw, at)
        at += points*4
        while (way, nth, part) in out:
            part += .001        # (several more pieces of one line)
        out[way, nth, part] = [[round(flat[k]/100-64, 2), round(flat[k+1]/100-64, 2)] for k in range(0, points*2, 2)]
    return out


DECKS = ROOT/"assets/models/scenery/road-decks.json"
_decks = None


def decks():
    """{(x, z) of the tile: [{way, line}]}: the bridges that the map has not (decks_over.py)."""
    global _decks
    if _decks is None:
        _decks = {}
        for row in json.loads(DECKS.read_text(encoding="utf8"))["decks"] if DECKS.exists() else []:
            middle = [(row["line"][0][k]+row["line"][-1][k])/2 for k in (0, 1)]
            _decks.setdefault((int(middle[0]//512), int(middle[1]//512)), []).append(row)
    return _decks


LEVELS = ROOT/"assets/open_trackside/works/water_levels.json"
_levels = None


def levels():
    """{way: level} of the waters that stand as high as their neighbour, not as the map data says (water_levels.py)."""
    global _levels
    if _levels is None:
        _levels = json.loads(LEVELS.read_text(encoding="utf8"))["levels"] if LEVELS.exists() else {}
    return _levels


def bridged(key, features, table=None):
    """The features of tile (x, z) with those bridges: the road is cut at a deck's ends and the piece between, named as the
    road with a "b", is a bridge. Every reader of a tile's roads calls it first, before it counts lines."""
    rows = (decks() if table is None else table).get((int(key[0]), int(key[1])), [])
    if not rows:
        return features
    out = []
    for f in features:
        own = [[(p[0]-key[0]*512, p[1]-key[1]*512) for p in r["line"]] for r in rows if r["way"] == f.get("id")] if f["kind"] == "road" else []
        if not own:
            out.append(f)
            continue
        rest, over = pieces(f["geometry"]), []
        for deck in own:
            left = []
            for line in rest:
                a, b = (_along(line, p) for p in (deck[0], deck[-1]))
                if a[1] > .5 or b[1] > .5:
                    left.append(line)
                    continue
                lo, hi, long = min(a[0], b[0]), max(a[0], b[0]), _stations(line)[-1]
                lo, hi = 0.0 if lo < 3 else lo, long if long-hi < 3 else hi
                over.append(_part(line, lo, hi))
                left += [_part(line, u, v) for u, v in ((0.0, lo), (hi, long)) if v > u]
            rest = left
        if not over:
            out.append(f)
            continue
        if rest:
            out.append(dict(f, geometry=dict(type="LineString", coordinates=rest[0]) if len(rest) == 1 else dict(type="MultiLineString", coordinates=rest)))
        out += [dict(f, id=f["id"]+"b", tags=dict(f["tags"], bridge="yes", layer="1"), geometry=dict(type="LineString", coordinates=line)) for line in over]
    features[:] = out
    return features


def _stations(line):
    """The metres along the line to each of its points."""
    out = [0.0]
    for a, b in zip(line, line[1:]):
        out.append(out[-1]+math.hypot(b[0]-a[0], b[1]-a[1]))
    return out


def _along(line, p):
    """(metres along the line to its nearest place to p, how far that is)."""
    best = (0.0, math.inf)
    for a, b, s in zip(line, line[1:], _stations(line)):
        dx, dz = b[0]-a[0], b[1]-a[1]
        long = math.hypot(dx, dz) or 1.0
        t = min(1.0, max(0.0, ((p[0]-a[0])*dx+(p[1]-a[1])*dz)/(long*long)))
        far = math.hypot(a[0]+dx*t-p[0], a[1]+dz*t-p[1])
        if far < best[1]-1e-6:
            best = s+long*t, far
    return best


def _part(line, a, b):
    """The line from a to b metres."""
    marks = _stations(line)
    def at(m):
        k = next((i for i in range(1, len(marks)-1) if marks[i] >= m), len(marks)-1)
        t = (m-marks[k-1])/((marks[k]-marks[k-1]) or 1.0)
        return [round(line[k-1][n]+(line[k][n]-line[k-1][n])*t, 2) for n in (0, 1)]
    return [at(a)]+[list(p[:2]) for p, m in zip(line, marks) if a+.05 < m < b-.05]+[at(b)]


def apply(key, features, table=None):
    """The features of tile (x, z), the moved roads in their new place. Changes the list's own features."""
    global _table
    features = bridged(key, features)
    for f in features:
        if f["kind"] == "water" and f.get("id") in levels():
            f["water_height"] = levels()[f["id"]]
    if table is None:
        if _table is None:
            _table = json.loads(OUTPUT.read_text(encoding="utf8"))["tiles"] if OUTPUT.exists() else {}
        table = _table
    row = table.get(f"{int(key[0])}_{int(key[1])}")
    if not row:
        return features
    lines = unpack(row)
    count = Counter()
    for f in features:
        if f["kind"] != "road":
            continue
        nth = count[f["id"]]    # a road can be in a tile more than once
        count[f["id"]] += 1
        for part, points in enumerate(pieces(f["geometry"])):
            if (f["id"], nth, part) in lines:
                points[:] = lines[f["id"], nth, part]
        more = [line for (way, n, part), line in lines.items() if part >= MORE and way == f["id"] and n == nth]
        if more:
            f["geometry"] = dict(type="MultiLineString", coordinates=pieces(f["geometry"])+more)
        # A piece that lies under a ramp for all its length has no points left.
        if f["geometry"]["type"] == "MultiLineString":
            f["geometry"]["coordinates"] = [q for q in f["geometry"]["coordinates"] if len(q) > 1]
    features[:] = [f for f in features if f["kind"] != "road" or f["geometry"]["coordinates"]]
    return features
