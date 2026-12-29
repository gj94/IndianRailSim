"""The pictures for the billboards of the plants of damp ground, drawn by the processor: what tools/bake_tree_cards.gd does
in a window, for the models of damp_plants.py and weed_plants.py (these in every dress of weeds.json, one under the other). Writes the same raw passes to .local/trees/cards; then run cards.py.
  python cpu_cards.py [damp|weed] [name start]"""
import json
import struct
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
import damp_plants
import weed_plants
from damp_plants import OUT

ROOT = Path(__file__).resolve().parents[3]
MAPS, CARDS = ROOT / 'assets/models/scenery/trees', OUT / 'cards'
VIEWS, TILE, OVER = 16, 128, 4


def png(path):
    """An 8-bit png of save_png (or any plain one), 0..1."""
    raw = Path(path).read_bytes()
    at, data = 8, b''
    while at < len(raw):
        n, tag = struct.unpack('>I4s', raw[at:at + 8])
        if tag == b'IHDR':
            w, h, _, kind = struct.unpack('>IIBB', raw[at + 8:at + 18])
        if tag == b'IDAT':
            data += raw[at + 8:at + 8 + n]
        at += n + 12
    c = {0: 1, 2: 3, 4: 2, 6: 4}[kind]
    rows = np.frombuffer(zlib.decompress(data), np.uint8).reshape(h, w * c + 1)
    out = np.zeros((h, w * c), np.uint8)
    for y in range(h):
        line, f = rows[y, 1:], rows[y, 0]
        if f == 0: out[y] = line
        elif f == 2: out[y] = line + (out[y - 1] if y else 0)
        else: raise ValueError(f'{path}: filter {f}')
    return out.reshape(h, w, c).astype(np.float32) / 255


def straight(c): return np.where(c > .04045, ((c + .055) / 1.055) ** 2.4, c / 12.92)
def coded(c): return np.where(c > .0031308, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - .055, c * 12.92)
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def read(path):
    raw = Path(path).read_bytes()
    size = struct.unpack('<I', raw[:4])[0]
    at, parts = 4 + size, []
    for s in json.loads(raw[4:at])['surfaces']:
        got = []
        for kind, count, wide in (('<f4', s['vertices'], 3), ('<f4', s['vertices'], 3), ('<f4', s['vertices'], 4), ('<f4', s['vertices'], 2), ('<f4', s['vertices'], 4), ('<i4', s['indices'], 1)):
            got.append(np.frombuffer(raw, kind, count * wide, at).reshape(-1, wide)); at += count * wide * 4
        parts.append((s['name'], *got[:5], got[5].reshape(-1, 3)))
    return parts


def look(mip, uv, level):
    """The map at `uv`, the nearest pixel of a coarser copy: four samples a pixel smooth it afterwards."""
    a = mip[min(max(level, 0), len(mip) - 1)]
    h, w = a.shape[:2]
    return a[np.clip((uv[:, 1] % 1 * h).astype(int), 0, h - 1), np.clip((uv[:, 0] % 1 * w).astype(int), 0, w - 1)]


def smaller(a):
    out = [a]
    while min(out[-1].shape[:2]) > 8:
        b = out[-1]; h, w = b.shape[0] // 2, b.shape[1] // 2
        out.append(b[:h * 2, :w * 2].reshape(h, 2, w, 2, -1).mean((1, 3)))
    return out


def dressed(parts, worn, d, of):
    """The leaves of a wild plant as game/shaders/tree_leaf.gdshaderinc weed_wear draws them, one plant of the middling sort."""
    own, rows = (d + .5) / of, []
    row, dead = worn['row'], min(worn['dead'] * (1.4 if worn['dead'] > .8 else 1), 1)
    bloom = worn['flower'] * (.5 if worn['season'] else .92)
    for name, P, N, T, UV, C, I in parts:
        solid = np.zeros(len(P), bool)
        if name == 'leaf':
            UV, C, P = UV.copy(), C.copy(), P.copy()
            roll = np.modf(np.abs(np.sin(np.stack([C[:, :3] @ [127.1, 311.7, 74.7], C[:, :3] @ [269.5, 183.3, 246.1]], -1) + own * 91) * 43758.5453))[0]
            withered = roll[:, 0] > 1 - dead
            soft = worn['map'] == 'weed' and worn['dead'] < .8 and (row <= 3 or row == 15)
            if soft: # (dry leaves run out into the green, as the shader's weed_dry)
                n = .5 + .22 * (np.sin(P[:, 0] * 4.3 + own * 41) + np.sin(P[:, 2] * 4.9 + P[:, 1] * 2.7 + own * 67) + .6 * np.sin(P[:, 0] * 9.1 - P[:, 2] * 7.3 + own * 23))
                k = np.clip((n - .3) / .6, 0, 1); dry = np.minimum(dead * (.1 + k * k * (3 - 2 * k)), .26)
                withered[:] = False
                cell = worn['leaf'][row % 8 * 512:(row % 8 + 1) * 512, (row > 7) * 2048:(row > 7) * 2048 + 512]
                mean = (cell[..., :3] * cell[..., 3:]).sum((0, 1)) / cell[..., 3].sum()
                faded = mean @ [.30, .59, .11] * np.array([1.34, .92, .44]) / mean
            if worn['map'] == 'weed':
                slot = np.floor(UV[:, 0]); u = UV[:, 0] - slot
                solid = slot > 6.5
                u = np.where((roll[:, 1] < .5) & ~solid, 1 - u, u)
                leaf = np.where(withered, 3, np.where(roll[:, 0] < bloom, 1, 0))
                new = np.where(solid, 0, np.where(slot < .5, leaf, np.where(slot > 3.5, np.where(withered, 3, 0), np.where((slot == 2) & (worn['dead'] > 0), np.where(withered, 3, 2), slot))))
                UV = np.stack([(new + u + 4 * (row > 7)) / 8, (row % 8 + UV[:, 1]) / 8], -1)
            elif worn['map'] == 'edge':
                low = UV[:, 1] > .499; plume = low & (UV[:, 0] > .625) & (UV[:, 0] < .6876)
                P[plume & (roll[:, 0] > bloom)] = 0
                UV[:, 0] += np.where(low & ~plume & withered, np.where(UV[:, 0] < .25, .25, .0625), 0)
            C[:, :3] *= worn['tint']
            if soft: C[:, :3] *= 1 + (dry * .8 * .8)[:, None] * (faded - 1)
        rows.append((name, P, N, T, UV, C, I, solid))
    return rows


def one(job):
    maps, name = job
    book = json.loads((MAPS / 'weeds.json').read_text())[name] if maps == 'weed' else None
    leaf = book['map'] if book else maps
    colour = {k: png(MAPS / f'{n}_albedo.png') for k, n in (('leaf', leaf), ('wood', 'bark'))}
    for k in colour: colour[k][..., :3] = straight(colour[k][..., :3])
    colour = {k: smaller(v) for k, v in colour.items()}
    bump = {k: smaller(png(MAPS / f'{n}_normal.png')) for k, n in (('leaf', leaf), ('wood', 'bark'))}
    plain = read(OUT / f'{name}_0.tree')
    all_ = np.concatenate([p[1] for p in plain])
    lo, hi = all_.min(0), all_.max(0); lo[1] = max(lo[1], 0)
    centre = (lo + hi) * .5
    side = max(np.hypot(all_[:, 0] - centre[0], all_[:, 2] - centre[2]).max() * 2.04, (hi[1] - lo[1]) * 1.03)
    S = TILE * OVER
    views, dresses = (8, book['dresses']) if book else (VIEWS, [None])
    files = [open(CARDS / f'{name}_{k}.raw', 'wb') for k in range(3)]
    for d, worn in enumerate(dresses):
        parts = dressed(plain, dict(worn, map=book['map'], leaf=colour['leaf'][0]), d, len(dresses)) if book else [(*p, np.zeros(len(p[1]), bool)) for p in plain]
        for v in range(views):
            a = 2 * np.pi * v / views
            right, out = np.array([np.cos(a), 0, -np.sin(a)]), np.array([np.sin(a), 0, np.cos(a)])
            depth = np.full((S, S), -np.inf, np.float32)
            image = np.zeros((3, S, S, 3), np.float32)
            for part, P, N, T, UV, C, I, solid in parts:
                q = P - centre
                x, y, z = (q @ right / side + .5) * S, (.5 - q[:, 1] / side) * S, q @ out
                B = np.cross(N, T[:, :3]) * T[:, 3:]
                for tri in I:
                    X, Y = x[tri], y[tri]
                    area = (X[1] - X[0]) * (Y[2] - Y[0]) - (X[2] - X[0]) * (Y[1] - Y[0])
                    if abs(area) < 1e-3: continue
                    x0, x1, y0, y1 = max(int(X.min()), 0), min(int(X.max()) + 2, S), max(int(Y.min()), 0), min(int(Y.max()) + 2, S)
                    if x1 <= x0 or y1 <= y0: continue
                    gx, gy = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
                    w1 = ((gx - X[0]) * (Y[2] - Y[0]) - (X[2] - X[0]) * (gy - Y[0])) / area
                    w2 = ((X[1] - X[0]) * (gy - Y[0]) - (gx - X[0]) * (Y[1] - Y[0])) / area
                    w0 = 1 - w1 - w2
                    on = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
                    if not on.any(): continue
                    W = np.stack([w0[on], w1[on], w2[on]], -1)
                    d = W @ z[tri]
                    iy, ix = np.nonzero(on); iy += y0; ix += x0
                    near = d > depth[iy, ix]
                    W, d, iy, ix = W[near], d[near], iy[near], ix[near]
                    if not len(d): continue
                    uv = W @ UV[tri]
                    big = colour[part][0].shape
                    span = abs(np.linalg.det((UV[tri][1:] - UV[tri][0]) * [big[1], big[0]])) / abs(area)
                    level = int(np.floor(.5 * np.log2(max(span, 1e-6)) + .5))
                    t = look(colour[part], uv, level)
                    if part == 'leaf':
                        k = (t[:, 3] >= .5) | solid[tri[0]]
                        W, d, iy, ix, uv, t = W[k], d[k], iy[k], ix[k], uv[k], t[k]
                        if not len(d): continue
                    c, n, tg, bi = W @ C[tri], W @ N[tri], W @ T[tri][:, :3], W @ B[tri]
                    if part == 'leaf':
                        # (clockwise is the front in Godot; here y runs down)
                        if (n @ out).mean() < 0: n, tg, bi = -n, -tg, -bi
                        light = (.80 + .28 * c[:, 3]) * (.62 + .38 * c[:, 3]) * (.40 + .80 * smooth(.20, .70, c[:, 3]))
                    else:
                        light = (.45 + .55 * c[:, 3]) * (.82 + .18 * c[:, 3])
                    m = look(bump[part], uv, level)[:, :3] * 2 - 1
                    mz = np.sqrt(np.maximum(1 - (m[:, :2] ** 2).sum(-1), 0))
                    n = tg * m[:, :1] + bi * m[:, 1:2] + n * mz[:, None]
                    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
                    depth[iy, ix] = d
                    image[0, iy, ix] = coded(np.clip(t[:, :3] * c[:, :3] * 2 * light[:, None], 0, 1))
                    image[1, iy, ix] = 1
                    image[2, iy, ix] = n * .5 + .5
            for k in range(3):
                files[k].write((np.clip(image[k], 0, 1) * 255 + .5).astype(np.uint8).tobytes())
    for f in files: f.close()
    note = dict(kind='tree_' + name, file=name, width=float(side), centre=[float(q) for q in centre], views=views, columns=8, tile=TILE, over=OVER)
    if book: note['palettes'] = len(dresses)
    (CARDS / f'{name}.json').write_text(json.dumps(note))
    return f'CARD {name}: {side:.2f} m wide'


def main():
    CARDS.mkdir(parents=True, exist_ok=True)
    maps = sys.argv[1] if len(sys.argv) > 1 else 'damp'
    only = sys.argv[2] if len(sys.argv) > 2 else ''
    plants = {'damp': damp_plants, 'weed': weed_plants}[maps].PLANTS
    with ProcessPoolExecutor(5) as pool:
        for said in pool.map(one, [(maps, name) for name in plants if name.startswith(only)]): print(said, flush=True)


if __name__ == '__main__':
    main()
