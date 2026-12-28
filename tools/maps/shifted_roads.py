"""The roads as the game draws them: a map tile with the lines of road-shifts.json in place (docs/road-shifts.md).

game/road_shifts.gd does the same in the game. Whatever reads the roads of data/routes/*/tiles goes through apply()."""
import base64
from collections import Counter
import json
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT/"assets/models/scenery/road-shifts.json"
MORE = 128      # a line with this added to its number is one more piece of that line: a street ends at a ramp and goes on beyond
_table = None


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


def apply(key, features, table=None):
    """The features of tile (x, z), the moved roads in their new place. Changes the list's own features."""
    global _table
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
