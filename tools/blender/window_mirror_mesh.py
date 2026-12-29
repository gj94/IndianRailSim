"""The arithmetic of tools/bake_window_mirrors.gd (docs/window-mirrors.md); runs in a background Blender for its numpy.

    blender --background --factory-startup --python tools/blender/window_mirror_mesh.py -- <work folder>/<model>

Reads <model>.tri (every triangle of the coach, metres), <model>.pic (colour and depth from the points of view) and
<model>.json. The drawings become a cloud of coloured points. A triangle no point lies on was never seen in a window and
goes; the rest is drawn together in a grid of `cell` metres, long edges are cut to `edge` metres so that the light can
change along a wall, and each corner takes the colour of the points about it that face the same way.
Writes <model>.mesh: vertex count, index count, positions, colours (square root of a quarter of the light), indices.
"""
import json, sys
import numpy as np

path = sys.argv[sys.argv.index("--") + 1]
info = json.load(open(path + ".json"))
S = info["side"]
LIGHTS = info.get("lights", 1)      # colour pictures a point of view (a cab has two: its desk alone, its ceiling lamp;
                                    # a Vande Bharat car too: in its blue dress, in the orange one)
OFFSET = 4096
name = path.replace("\\", "/").split("/")[-1]
RACKS = not name.startswith("cab_") and any(k in name for k in ("_gs", "_2s", "emu_"))   # luggage racks of slats


def key3(p, cell):
    q = np.floor(p / cell).astype(np.int64) + OFFSET
    return (q[..., 0] << 28) | (q[..., 1] << 14) | q[..., 2]


def facing(n):
    """The nearest of the six directions of each normal."""
    a = np.abs(n).argmax(-1)
    return a * 2 + (np.take_along_axis(n, a[..., None], -1)[..., 0] > 0)


def means(keys, values):
    """Unique keys, and the mean of the values of each."""
    order = np.argsort(keys, kind="stable")
    k = keys[order]
    first = np.flatnonzero(np.r_[True, k[1:] != k[:-1]])
    return k[first], np.add.reduceat(values[order], first, axis=0) / np.diff(np.r_[first, len(k)])[:, None]


def look(table, keys):
    at = np.minimum(np.searchsorted(table[0], keys), len(table[0]) - 1)
    return at, table[0][at] == keys


# The drawings as a cloud of points: where, which way it faces, how bright.
tan = np.tan(np.radians(info["fov"]) / 2)
c = (np.arange(S) + .5) / S * 2 - 1
X, Y = np.meshgrid(c * tan, -c * tan)
places, ways, lights = [], [], []
picture = S * S * 8
with open(path + ".pic", "rb") as f:
    for cam in info["cameras"]:
        colour = np.concatenate([np.frombuffer(f.read(picture), np.float16).reshape(S, S, 4)[..., :3] for _ in range(LIGHTS)], -1).astype(np.float32)
        if LIGHTS == 2 and info["adds"]: colour[..., 3:] = np.maximum(colour[..., 3:] - colour[..., :3], 0)   # what the ceiling lamp adds
        d = np.frombuffer(f.read(S * S * 4), np.float32).reshape(S, S)
        o = np.array(cam[:3]); bx, by, bz = (np.array(cam[i:i + 3]) for i in (3, 6, 9))
        p = o + (X * d)[..., None] * bx + (Y * d)[..., None] * by - d[..., None] * bz
        n = np.cross(p[1:-1, 2:] - p[1:-1, :-2], p[2:, 1:-1] - p[:-2, 1:-1])
        q = p[1:-1, 1:-1]; dd = d[1:-1, 1:-1]
        size = np.linalg.norm(n, axis=-1)
        n = n / np.maximum(size, 1e-12)[..., None]
        ray = q - o; ray /= np.maximum(np.linalg.norm(ray, axis=-1), 1e-9)[..., None]
        flip = (n * ray).sum(-1) > 0
        n[flip] = -n[flip]
        slant = -(n * ray).sum(-1)
        # (Not at the edge of a thing, nor too far off: there a pixel covers more than a cell.)
        near = (dd > .03) & (dd < 14.0) & (slant > .12) & (np.abs(d[1:-1, 2:] - d[1:-1, :-2]) < .12 * dd + .02) & (np.abs(d[2:, 1:-1] - d[:-2, 1:-1]) < .12 * dd + .02)
        places.append(q[near].astype(np.float32)); ways.append(facing(n[near]).astype(np.int8)); lights.append(np.minimum(colour[1:-1, 1:-1][near], 4.0))
P = np.concatenate(places); W = np.concatenate(ways).astype(np.int64); L = np.concatenate(lights)
del places, ways, lights
seen = np.unique(np.concatenate([key3(P + np.array(o) * .01, .02) for o in ((0, 0, 0), (1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))]))

T = np.fromfile(path + ".tri", np.float32).reshape(-1, 3, 3)
total = len(T)
wall = max(abs(p) for p in info["planes"]) + .05
T = T[np.abs(T[..., 0]).min(1) < wall]


def cut(tri, extra, limit):
    """Halves triangles at their longest edge until none is longer than the limit."""
    done, done_x = [], []
    for _ in range(24):
        e = np.linalg.norm(tri - np.roll(tri, -1, 1), axis=-1)
        long = e.max(1) > limit
        done.append(tri[~long]); done_x.append(extra[~long])
        tri, extra, e = tri[long], extra[long], e[long]
        if not len(tri): break
        i = e.argmax(1); r = np.arange(len(tri))
        a, b, d = tri[r, i], tri[r, (i + 1) % 3], tri[r, (i + 2) % 3]
        m = (a + b) / 2
        tri = np.concatenate([np.stack([a, m, d], 1), np.stack([m, b, d], 1)]); extra = np.concatenate([extra, extra])
    return np.concatenate(done), np.concatenate(done_x)


def on_a_point(tri, seen, size):
    hit = np.zeros(len(tri), bool)
    for w in ((1/3, 1/3, 1/3), (.8, .1, .1), (.1, .8, .1), (.1, .1, .8)):
        k = key3(tri[:, 0] * w[0] + tri[:, 1] * w[1] + tri[:, 2] * w[2], size)
        at = np.minimum(np.searchsorted(seen, k), len(seen) - 1)
        hit |= seen[at] == k
    return hit


pieces, source = cut(T, np.arange(len(T)), .12)
keep = np.zeros(len(T), bool)
keep[source[on_a_point(pieces, seen, .02)]] = True
del pieces, source
T = T[keep]


def narrow(tri, cell):
    """Which corners belong to the slats and bars of a luggage rack: in the grid they would fold up and be gone."""
    e = np.linalg.norm(tri - np.roll(tri, -1, 1), axis=-1).max(1)
    area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=-1)
    thin = (e > .6) & (area < e * cell) & (tri[..., 1].min(1) > 2.6)
    place = key3(tri.reshape(-1, 3), .002)
    return np.isin(place, np.unique(place[np.repeat(thin, 3)]))


def sizes(cell): return (cell, cell * 2, cell * 5, cell * 14)


def tone(where, w, tables, CELL, any_way=False):
    """The light at each place on a surface that faces the way w: (light, found). `any_way`: else of what is about it."""
    light = np.zeros((len(where), 3 * LIGHTS)); have = np.zeros(len(where), bool)
    for table, s, all_ways in [(t, s, False) for t, s in zip(tables, sizes(CELL))] + ([(tables[-1], CELL * 3, True)] if any_way else []):
        todo = np.flatnonzero(~have)
        if not len(todo): break
        at, hit = look(table, key3(where[todo], s) * 8 + (0 if all_ways else w[todo]))
        light[todo[hit]] = table[1][at[hit]]; have[todo[hit]] = True
    return light, have


def copy(CELL, EDGE, STEP):
    """The light copy with a grid of CELL metres, its edges cut to EDGE where the light is more than STEP off: corners, colours, ways."""
    tables = [means(key3(P, s) * 8 + W, L) for s in sizes(CELL)] + [means(key3(P, CELL * 3) * 8, L)]
    # Drawn together in the grid.
    k = key3(T.reshape(-1, 3), CELL) * 2
    if RACKS:
        fine = narrow(T, CELL)
        k[fine] = key3(T.reshape(-1, 3)[fine], CELL / 2) * 2 + 1
    cells, inverse = np.unique(k, return_inverse=True)
    count = np.bincount(inverse)
    centre = np.stack([np.bincount(inverse, T.reshape(-1, 3)[:, i]) / count for i in range(3)], 1)
    F = inverse.reshape(-1, 3)
    F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
    F = F[np.unique(np.sort(F, 1), axis=0, return_index=True)[1]]
    tri = centre[F]
    area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=-1)
    tri = tri[area > 1e-6]
    # Which side of each is seen: the one points about it face, or both (a curtain). Each side is a triangle of its own that
    # shows from there only: the two sheets of a thin partition have fallen together in the grid.
    way = facing(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]))
    # (Asked all over a triangle, not at its middle: that of a big panel may be hidden by a berth.)
    parts, of = cut(tri, np.arange(len(tri)), CELL * 6)
    middle = key3(parts.mean(1), CELL * 2) * 8
    front, behind = np.zeros(len(tri), bool), np.zeros(len(tri), bool)
    front[of[look(tables[1], middle + way[of])[1]]] = True
    behind[of[look(tables[1], middle + (way[of] ^ 1))[1]]] = True
    behind |= ~front                # neither: the side the model itself shows (Godot's front runs clockwise)
    tri = np.concatenate([tri[front], tri[behind][:, ::-1]]); way = np.concatenate([way[front], way[behind] ^ 1])
    same = np.concatenate([np.sort(key3(tri, CELL / 4), 1), way[:, None]], 1)
    one = np.unique(same, axis=0, return_index=True)[1]
    tri, way = tri[one], way[one]
    # Long edges are cut where the light half way is not the mean of the light at the ends.
    done, done_way = [], []
    for turn in range(24):
        r = np.arange(len(tri)); after = np.roll(tri, -1, 1)
        long = np.linalg.norm(tri - after, axis=-1)
        ends = tone(tri.reshape(-1, 3), np.repeat(way, 3), tables, CELL)[0].reshape(-1, 3, 3 * LIGHTS)
        half = tone(((tri + after) / 2).reshape(-1, 3), np.repeat(way, 3), tables, CELL)[0].reshape(-1, 3, 3 * LIGHTS)
        off = np.abs(np.sqrt(half) - np.sqrt((ends + np.roll(ends, -1, 1)) / 2)).max(-1)
        want = np.where((long > EDGE) & ((off > STEP) | (long > 1.6)), long, 0.0)
        i = want.argmax(1); split = want[r, i] > 0
        done.append(tri[~split]); done_way.append(way[~split])
        tri, way, i = tri[split], way[split], i[split]
        if not len(tri): break
        r = np.arange(len(tri)); a, b, d = tri[r, i], tri[r, (i + 1) % 3], tri[r, (i + 2) % 3]; m = (a + b) / 2
        tri = np.concatenate([np.stack([a, m, d], 1), np.stack([m, b, d], 1)]); way = np.concatenate([way, way])
    tri, way = np.concatenate(done), np.concatenate(done_way)
    corner = tri.reshape(-1, 3); w = np.repeat(way, 3)
    light, have = tone(corner, w, tables, CELL)
    # A corner behind something (a big panel goes on behind a berth) takes the light of the triangle's other corners.
    light, have = light.reshape(-1, 3, 3 * LIGHTS), have.reshape(-1, 3)
    known = have.sum(1); some = (known > 0) & (known < 3)
    mean = (light * have[..., None]).sum(1) / np.maximum(known, 1)[:, None]
    light[some] = np.where(have[some][..., None], light[some], mean[some][:, None])
    light = light.reshape(-1, 3 * LIGHTS); have = np.repeat(known > 0, 3)
    rest = np.flatnonzero(~have)
    if len(rest): light[rest], have[rest] = tone(corner[rest], w[rest], tables, CELL, True)
    whole = have.reshape(-1, 3).all(1)
    sel = np.repeat(whole, 3)
    corner, light, w = corner[sel], light[sel], w[sel]
    code = np.clip(np.round(np.sqrt(np.clip(light, 0, 4) / 4) * 255), 0, 255).astype(np.uint8)
    return corner, code, w


def pieces(corner, code, w):
    """Cut across the coach into lengths of LENGTH, so that what is not in view is not drawn; each with one vertex for a place and way."""
    middle = corner.reshape(-1, 3, 3)[:, :, 2].mean(1)
    slot = np.clip(np.floor((middle - FROM) / LENGTH).astype(int), 0, max(int((TO - FROM) / LENGTH + .5) - 1, 0))
    for n in np.unique(slot):
        sel = np.repeat(slot == n, 3); c, k, ways = corner[sel], code[sel], w[sel]
        place = np.round(c * 1000).astype(np.int64) + (1 << 15)
        one = (place[:, 2] << 40) | (place[:, 1] << 24) | (place[:, 0] << 4) | ways
        _, first, index = np.unique(one, return_index=True, return_inverse=True)
        # For a small file: whole millimetres, corners and triangles in order. Godot keeps a corner as a share of the mesh's box in
        # 65535 steps: with two more corners (the last two, in no triangle) that make the box 4.1 or 8.2 m, a millimetre is 16 or 8.
        t = index.reshape(-1, 3); r = np.arange(len(t)); lead = t.argmin(1)
        t = np.stack([t[r, (lead + j) % 3] for j in range(3)], 1)
        t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
        t = t[np.lexsort((t[:, 2], t[:, 1], t[:, 0]))]
        v = (place[first] - (1 << 15)) * .001; low = v.min(0)
        box = np.where(v.max(0) - low < 4.09, 65535 / 16000, 65535 / 8000)
        yield np.concatenate([v + .00002, low[None], (low + box)[None]]).astype(np.float32), np.concatenate([k[first], np.zeros((2, k.shape[1]), np.uint8)]), t.reshape(-1).astype(np.int32)


LENGTH = 3.4
FROM, TO = T[:, :, 2].mean(1).min(), T[:, :, 2].mean(1).max()   # (the same lengths for the fine and the coarse copy)
sets = [list(pieces(*copy(*(info["cell"], info["edge"], .07)))), list(pieces(*copy(*(info["cell"] * 2.4, .6, .12))))]
with open(path + ".mesh", "wb") as f:
    np.array([len(sets), LIGHTS] + [len(x) for x in sets], np.uint32).tofile(f)
    for one in sets:
        for v, c, index in one:
            np.array([len(v), len(index)], np.uint32).tofile(f)
            v.tofile(f)
            for i in range(LIGHTS): np.concatenate([c[:, i * 3:i * 3 + 3], np.full((len(c), 1), 255, np.uint8)], 1).tofile(f)
            index.tofile(f)
print("MIRRORMESH %s: %d points, %d of %d triangles seen; drawn together %s triangles, %s vertices" % (name, len(P), keep.sum(), total, [sum(len(x[2]) for x in one) // 3 for one in sets], [sum(len(x[0]) for x in one) for one in sets]))
