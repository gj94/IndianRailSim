"""Reads finished packs back and tests every house and tree near the line against the tracks and platforms the game lays
and against the mapped roads (docs/open-trackside-data.md).

  "C:/Program Files/Blender Foundation/Blender 5.2/5.2/python/bin/python.exe" tools/maps/open_trackside_check.py [--packs=<folder>] [--only=<pack>]

Prints how many stand where they must not, and the worst with their places for tools/look.gd. Ends with 1 if there are any."""
import math
import os
import struct
import sys
import zlib

from open_trackside_sources import ARGS, ROOT, TILE, load
import numpy as np
import shapely
from shapely.geometry import LineString
from open_trackside import ROAD_HALF, TALL_TRUNK, TRUNK, Tracks, lines, rect_polygon, tile_path

NEAREST_HOUSE = 4.4   # a house 6.5 m from a track (LOOP_SIDE) may step back from a road by this much; a train is 1.6 m to a side
PACKS = ARGS.get('packs', ROOT + '/assets/open_trackside')


def near_things(index):
    houses, trees = [], []
    for key, (pack, at, size, *_) in index['tiles'].items():
        if 'only' in ARGS and index['packs'][pack] != ARGS['only']:
            continue
        i, j = map(int, key.split('_'))
        with open(f"{PACKS}/{index['packs'][pack]}.bin", 'rb') as f:
            f.seek(at)
            b = zlib.decompress(f.read(size))
        h, border, t = struct.unpack('<3H', b[:6])
        for q in range(h):
            r = struct.unpack('<hhHHH', b[10 + 22 * q:20 + 22 * q])
            houses.append((i * TILE + r[0] / 40, j * TILE + r[1] / 40, r[2] / 100, r[3] / 100, r[4] / 65536 * math.pi))
        o = 10 + 22 * (h + border)
        if t:
            xy = np.frombuffer(b, '<u2', t * 2, o).reshape(2, t) / 127
            tall = np.frombuffer(b, np.uint8, t, o + 4 * t) / 5
            trees.append(np.column_stack([i * TILE + xy[0], j * TILE + xy[1], tall]))
    return houses, np.concatenate(trees)


def roads(index):
    out, half = [], []
    for key in index['tiles']:
        i, j = map(int, key.split('_'))
        path = tile_path((i, j))
        for f in load(path)['features'] if path else []:
            tags = f.get('tags', {})
            wide = ROAD_HALF.get(tags.get('highway', ''), 2.0)
            if f['kind'] != 'road' or wide < 1.5 or tags.get('highway') in ('proposed', 'construction', 'steps', 'pedestrian') or tags.get('tunnel', 'no') != 'no':
                continue
            for l in lines(f['geometry']):
                if len(l) > 1:
                    out.append(LineString([(i * TILE + q[0], j * TILE + q[1]) for q in l]))
                    half.append(wide)
    return shapely.STRtree(out), np.array(half)


def tell(what, bad, at, total, show=8):
    print('%-52s %6d of %d' % (what, len(bad), total), flush=True)
    for v, k in sorted(bad)[:show]:
        print('      %6.2f  xz:%.0f,%.0f' % (v, at[k][0], at[k][1]))
    return len(bad)


def main():
    index, tracks = load(PACKS + '/index.json'), Tracks()
    houses, trees = near_things(index)
    boxes = np.array([rect_polygon(*h) for h in houses])
    points = shapely.points(trees[:, 0], trees[:, 1])
    platforms = shapely.STRtree(tracks.platforms)
    wrong = 0
    d = tracks.distance(boxes)
    wrong += tell('houses under %.1f m from a track' % (NEAREST_HOUSE), [(d[k], k) for k in np.nonzero(d < NEAREST_HOUSE)[0]], houses, len(houses))
    a, b = platforms.query(boxes, predicate='intersects')
    wrong += tell('houses on a platform', [(-boxes[k].intersection(platforms.geometries[p]).area, k) for k, p in zip(a, b)], houses, len(houses))
    d = tracks.distance(points)
    tall = trees[:, 2] > 6
    wrong += tell('trees over 6 m under %.1f m from a track' % (TALL_TRUNK - .3), [(d[k], k) for k in np.nonzero(tall & (d < TALL_TRUNK - .3))[0]], trees, int(tall.sum()))
    wrong += tell('other trees under %.1f m from a track' % (TRUNK - .3), [(d[k], k) for k in np.nonzero(~tall & (d < TRUNK - .3))[0]], trees, int((~tall).sum()))
    a, b = platforms.query(points, predicate='intersects')
    wrong += tell('trees on a platform', [(0, k) for k in a], trees, len(trees))
    tree, half = roads(index)
    a, b = tree.query(boxes, predicate='dwithin', distance=float(half.max()))
    deep = shapely.area(shapely.intersection(boxes[a], shapely.buffer(tree.geometries[b], half[b], cap_style='flat')))
    worst = {}
    for k, v in zip(a, deep):
        if v > .5:
            worst[k] = max(v, worst.get(k, 0))
    wrong += tell('houses more than 0.5 m2 in a mapped road', [(-v, k) for k, v in worst.items()], houses, len(houses))
    a, b = tree.query(points, predicate='dwithin', distance=float(half.max()))
    deep = half[b] - shapely.distance(points[a], tree.geometries[b])
    wrong += tell('trees more than 0.3 m into a mapped road', [(-v, k) for k, v in {k: v for k, v in zip(a, deep) if v > .3}.items()], trees, len(trees))
    print('ALL GOOD' if not wrong else '%d WRONG' % wrong)
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
