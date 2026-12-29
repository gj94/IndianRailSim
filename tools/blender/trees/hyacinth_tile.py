"""Paints a closed mat of water hyacinth from above, 2 m square, seamless: assets/textures/water_plants/
hyacinth_{col,nor}.png, 1024 square. Alpha is the leaves' height, 0..1 (game/shaders/water_mat.gdshader cuts the mat's
edge along it, so it ends in leaves). Rosettes of round glossy leaves of 6 to 12 cm on swollen stalks, old yellow and
brown ones under them, dark water between. Run as palm_maps.py is."""
from pathlib import Path
import numpy as np
from leafpaint import srgb, save_png

OUT = Path(__file__).resolve().parents[3] / 'assets/textures/water_plants'
N, METRES = 1024, 2.0
PX = N / METRES
rng = np.random.default_rng(733)
col = np.zeros((N, N, 3), np.float32) + srgb(26, 30, 16)
nor = np.zeros((N, N, 3), np.float32)
nor[..., 2] = 1
high = np.zeros((N, N), np.float32)


def leaf(x, y, way, length, width, z, tilt, colour, vein, dead=False):
    """A blade from its stalk at (x, y) in pixels towards `way`, rising by `tilt` over its length."""
    r = int(length + 3)
    ix, iy = np.meshgrid(np.arange(-r, r + 1), np.arange(-r, r + 1))
    px, py = ix + round(x) - x, iy + round(y) - y
    c, s = np.cos(way), np.sin(way)
    t = (px * c + py * s) / length
    side = (-px * s + py * c) / width
    half = np.sqrt(np.clip(1 - (2 * t - 1) ** 2, 0, 1)) * np.where(t < .5, 1.0, 1 - .16 * (2 * t - 1) ** 2)
    ok = (t > 0) & (t < 1) & (np.abs(side) < half)
    if dead:
        ok &= np.sin(t * 19 + side * 7 + x) > -.75
    u = np.clip(np.abs(side) / np.maximum(half, 1e-3), 0, 1)
    cup = .015 * u ** 2                                         # the rim stands up a little
    h = z + tilt * t + cup
    gx, gy = (round(x) + ix) % N, (round(y) + iy) % N
    ok &= h > high[gy, gx]
    if not ok.any():
        return
    a, b = gy[ok], gx[ok]
    high[a, b] = h[ok]
    tt, uu, ss = t[ok], u[ok], side[ok]
    lines = np.clip(1 - np.abs(np.sin(ss * 13)) * 4, 0, 1) * .10  # fine veins that run with the blade
    shade = (.80 + .28 * tt + .10 * (1 - uu)) * (1 - .22 * np.clip((uu - .9) * 10, 0, 1))
    out = colour * shade[:, None]
    out = out * (1 - lines[:, None]) + vein * lines[:, None]
    foot = np.clip(1 - tt * 5, 0, 1)[:, None] * .5
    col[a, b] = out * (1 - foot) + vein * foot
    lean, roll = rng.normal(-.12, .16), np.sign(ss) * uu * -.42
    nx, ny = lean * c - roll * s, lean * s + roll * c
    n = np.stack([nx, -ny, np.ones_like(nx)], 1)
    nor[a, b] = n / np.linalg.norm(n, axis=1, keepdims=True)


fresh, vein = srgb(86, 116, 50), srgb(122, 142, 82)
# Rosettes, scattered evenly: the best of some tries each.
spots = []
for i in range(230):
    tries = rng.uniform(0, N, (24, 2))
    if spots:
        d = np.abs(tries[:, None] - np.array(spots)[None])
        d = np.minimum(d, N - d)
        tries = tries[np.argmax(np.hypot(d[..., 0], d[..., 1]).min(1))][None]
    spots.append(tries[0])
for layer in range(3):                                          # old leaves lie lowest
    for x, y in spots:
        stand = rng.uniform(.0, .18)
        for k in range([5, 6, 4][layer]):
            a = rng.uniform(0, 2 * np.pi)
            size = rng.uniform(.060, .118) * PX * [1.0, 1.0, .82][layer]
            off = rng.uniform(.012, .055) * PX * [1.7, 1.0, .35][layer]
            colour = fresh * [rng.uniform(.84, 1.14), rng.uniform(.92, 1.08), rng.uniform(.8, 1.15)] * [.60, .86, 1.10][layer]
            dead = layer == 0 and rng.random() < .30
            if dead:
                colour = srgb(116, 94, 52) if rng.random() < .6 else srgb(78, 58, 36)
            elif rng.random() < .025:
                colour = srgb(140, 134, 62)
            leaf(x + np.cos(a) * off, y + np.sin(a) * off, a + rng.normal(0, .3), size, size * rng.uniform(.40, .50),
                 [.08, .34, .55][layer] + stand + rng.uniform(0, .10), rng.uniform(.01, .05), colour.astype(np.float32), vein, dead)
lit = np.clip(.42 + high * .85, 0, 1.1)[..., None]               # dark between the leaves
save_png(OUT / 'hyacinth_col.png', np.clip(col * lit, 0, 1), np.clip(high, 0, 1))
save_png(OUT / 'hyacinth_nor.png', nor * .5 + .5)
print('covered', float((high > .05).mean()), 'mean', (col * lit).mean((0, 1)))
