"""Verge growth card atlas (agent verge, docs/verge-scenery.md).

Paints assets/textures/verge/verge_atlas.png: 1024 x 1024 RGBA, eight cells of 512 x 256
(two columns, four rows), each the side view of a clump of Kerala lineside growth for the
alpha-tested clump cards of game/verge_growth.gd. Everything is drawn here from code
(blades as tapered Bezier strokes, leaves as analytic shapes); no photographs, no
downloaded textures. Colours are sRGB.

Cells (variant = row * 2 + column):
  0 rank guinea grass, green tussock with a ragged top
  1 rank elephant / guinea grass, yellowing tips and seed stalks
  2 dry rank grass, straw over a green foot (dry stretches)
  3 Chromolaena-type weed shrub: stems with paired leaves, a ragged mass
  4 creeper mound (Mikania): heart leaves smothering a bush, a few blades through it
  5 low cess weeds: short grass and small broad leaves (the first metre beside the path)
  6 colocasia (taro) in a wet hollow: arrow leaves on long stalks over sedge
  7 wet sedge and fern: arching fronds

Run (numpy is Blender's; the system Python has none):
  "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
      --python tools/blender/scenery_verge.py -- [--out=assets/textures/verge/verge_atlas.png]
"""
import math
import os
import struct
import sys
import zlib

import numpy as np

SS = 2                      # supersampling
CELL_W, CELL_H = 512, 256   # final cell size
W, H = CELL_W * SS, CELL_H * SS


def srgb(r, g, b):
    return np.array([r, g, b], dtype=np.float32)


class Canvas:
    def __init__(self):
        self.rgb = np.zeros((H, W, 3), np.float32)
        self.a = np.zeros((H, W), np.float32)

    def stamp(self, x, y, r, col, alpha=1.0):
        """A filled disc (radius r px, soft 1 px edge) of colour col over what is there."""
        x0, x1 = int(max(0, math.floor(x - r - 1))), int(min(W, math.ceil(x + r + 2)))
        y0, y1 = int(max(0, math.floor(y - r - 1))), int(min(H, math.ceil(y + r + 2)))
        if x0 >= x1 or y0 >= y1:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1]
        d = np.sqrt((xx + .5 - x) ** 2 + (yy + .5 - y) ** 2)
        cov = np.clip(r + .5 - d, 0, 1) * alpha
        self._over(y0, y1, x0, x1, cov, col)

    def _over(self, y0, y1, x0, x1, cov, col):
        if np.ndim(col) == 1:
            col = col[None, None, :]
        a = self.a[y0:y1, x0:x1]
        self.rgb[y0:y1, x0:x1] = self.rgb[y0:y1, x0:x1] * (1 - cov[..., None]) + col * cov[..., None]
        self.a[y0:y1, x0:x1] = a + cov * (1 - a)

    def blade(self, base, ctrl, tip, w0, c0, c1, rng, w_tip=.32):
        """A tapered stroke along a quadratic Bezier from base to tip."""
        (bx, by), (cx, cy), (tx, ty) = base, ctrl, tip
        length = math.hypot(cx - bx, cy - by) + math.hypot(tx - cx, ty - cy)
        n = max(4, int(length / 1.2))
        for i in range(n + 1):
            t = i / n
            x = (1 - t) ** 2 * bx + 2 * (1 - t) * t * cx + t * t * tx
            y = (1 - t) ** 2 * by + 2 * (1 - t) * t * cy + t * t * ty
            w = w0 * ((1 - t) ** .8 * (1 - w_tip) + w_tip)
            col = c0 * (1 - t) + c1 * t
            # A midrib: one side of the blade a little darker (it faces away from the light).
            self.stamp(x, y, max(.55, w * .5), col)

    def leaf(self, cx, cy, length, width, angle, col, rib=.75, heart=0.0, tip=1.0):
        """An analytic leaf: pointed ellipse (heart > 0 gives a cordate base), its stalk end at
        (cx, cy), pointing along angle (radians, 0 = right, y down). Lit lighter on the upper
        half, a darker midrib."""
        ca, sa = math.cos(angle), math.sin(angle)
        reach = length + width
        x0, x1 = int(max(0, cx - reach)), int(min(W, cx + reach + 1))
        y0, y1 = int(max(0, cy - reach)), int(min(H, cy + reach + 1))
        if x0 >= x1 or y0 >= y1:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
        dx, dy = xx + .5 - cx, yy + .5 - cy
        u = (dx * ca + dy * sa) / length          # 0 at the stalk, 1 at the tip
        v = (-dx * sa + dy * ca) / (width * .5)   # -1..1 across
        # Half-width profile: widest a third of the way, pointed tip, rounded or cordate base.
        prof = np.clip(np.maximum(np.sin(np.clip(u, 0, 1) * math.pi), 0) ** .75 * (1 - .35 * np.clip(u - .4, 0, 1) * tip), 0, 1)
        if heart > 0:
            prof = np.maximum(prof, np.clip(1 - (u + .08) ** 2 / .04, 0, 1) * heart)
            inside_u = (u > -.15) & (u < 1)
        else:
            inside_u = (u > 0) & (u < 1)
        edge = (prof - np.abs(v)) * width * .5    # px inside the edge
        cov = np.clip(edge + .5, 0, 1) * inside_u
        if not cov.any():
            return
        shade = 1.0 + .18 * np.clip(-v, -1, 1) * np.sign(ca + 1e-3)
        midrib = 1 - .25 * np.clip(1 - np.abs(v) * width * .5 / 1.2, 0, 1) * (u > .05)
        colour = col[None, None, :] * (shade * midrib)[..., None]
        self._over(y0, y1, x0, x1, cov.astype(np.float32), colour)

    def finish(self, ground_dark=.5):
        """Darken the foot (self-shadowed clump), then bleed colour into the clear pixels so
        mip levels and alpha edges carry foliage colour, not black."""
        rows = np.linspace(0, 1, H, dtype=np.float32)[:, None, None]
        self.rgb *= ground_dark + (1 - ground_dark) * np.clip((1 - rows) * 1.6, 0, 1) ** .7
        rgb, a = self.rgb.copy(), self.a.copy()
        filled = a > .01
        acc = np.where(filled[..., None], rgb, 0)
        for _ in range(24):
            if filled.all():
                break
            s = np.zeros_like(acc)
            n = np.zeros(a.shape, np.float32)
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                s += np.roll(np.roll(acc, dy, 0), dx, 1)
                n += np.roll(np.roll(filled.astype(np.float32), dy, 0), dx, 1)
            grow = (~filled) & (n > 0)
            acc[grow] = s[grow] / n[grow][:, None]
            filled = filled | grow
        mean = rgb[a > .5].mean(0) if (a > .5).any() else np.array([.2, .3, .1])
        acc[~filled] = mean
        self.rgb = acc
        return self

    def downsample(self):
        rgb = self.rgb.reshape(CELL_H, SS, CELL_W, SS, 3).mean((1, 3))
        a = self.a.reshape(CELL_H, SS, CELL_W, SS).mean((1, 3))
        return np.concatenate([rgb, a[..., None]], 2)


def jitter(rng, c, k=.12):
    return np.clip(c * (1 + rng.uniform(-k, k, 3)) * rng.uniform(.85, 1.12), 0, 1)


# Greens of monsoon Kerala, sRGB.
DEEP = srgb(.12, .19, .07)       # bottle green in the shade
MID = srgb(.25, .34, .13)        # olive
FRESH = srgb(.34, .43, .17)
YELLOW = srgb(.52, .50, .27)
STRAW = srgb(.70, .62, .38)
TAN = srgb(.55, .47, .27)
LEAF = srgb(.16, .26, .09)
LEAF_LIGHT = srgb(.26, .35, .15)
DUSTY = srgb(.36, .40, .31)       # grey-green, dust from the ballast
DEAD = srgb(.42, .34, .22)        # dead stalks
CREEPER = srgb(.25, .37, .13)
TARO = srgb(.19, .33, .18)


def tussocks(cv, rng, n_tufts, blades, height, spread, tones, tips, ground=H - 2, seed_stalks=0.0,
             lean=(.15, .6), width=(3.4, 6.0), x_range=(.08, .92), spread_h=(.42, 1.0)):
    """Grass: tussocks across the card, blades fountaining from each foot."""
    feet = sorted(rng.uniform(x_range[0], x_range[1], n_tufts) * W)
    for fx in feet:
        h_t = height * rng.uniform(*spread_h)
        for _ in range(blades):
            bx = fx + rng.normal(0, spread * .35)
            out = (bx - fx) / max(spread, 1) + rng.normal(0, .55)
            h = h_t * rng.uniform(.35, 1.08)
            lean_k = rng.uniform(*lean) * (1 if out >= 0 else -1) * min(1.6, abs(out) + .3)
            tip = (bx + lean_k * h * rng.uniform(.6, 1.3), ground - h * (1 - .35 * abs(lean_k)))
            ctrl = (bx + lean_k * h * .15, ground - h * .65)
            c0 = jitter(rng, tones[rng.integers(len(tones))]) * .7
            c1 = jitter(rng, tips[rng.integers(len(tips))])
            cv.blade((bx, ground), ctrl, tip, rng.uniform(*width), c0, c1, rng)
            if rng.random() < seed_stalks:
                sx = bx + rng.normal(0, 6)
                stip = (sx + rng.normal(0, h * .12), ground - h * rng.uniform(1.0, 1.25))
                cv.blade((sx, ground), (sx, ground - h * .6), stip, 1.6, jitter(rng, TAN) * .8, jitter(rng, STRAW), rng)
                for k in range(6):
                    t = .7 + k * .05
                    px = sx * (1 - t) + stip[0] * t
                    py = ground * (1 - t) + stip[1] * t
                    cv.blade((px, py), (px + rng.normal(0, 4), py - 6), (px + rng.normal(0, 10), py - rng.uniform(8, 18)),
                             1.3, jitter(rng, STRAW), jitter(rng, STRAW), rng)


def dead_stalks(cv, rng, n, height):
    """Dead and broken stems: straight brown stalks, some snapped and leaning, some with a
    seed head: the uneven, spiky top of rank growth."""
    for _ in range(n):
        bx = rng.uniform(.04, .96) * W
        h = height * rng.uniform(.5, 1.1)
        lean = rng.normal(0, .12)
        kink = (bx + lean * h * .6, H - 2 - h * rng.uniform(.45, .75))
        col = jitter(rng, DEAD if rng.random() < .6 else STRAW, .1) * rng.uniform(.6, .95)
        cv.blade((bx, H - 2), ((bx + kink[0]) / 2, (H - 2 + kink[1]) / 2), kink, 2.0, col * .7, col, rng, w_tip=.7)
        if rng.random() < .4:   # snapped: the top hangs off sideways
            side = 1 if rng.random() < .5 else -1
            tip = (kink[0] + side * h * rng.uniform(.25, .5), kink[1] + h * rng.uniform(-.1, .25))
        else:
            tip = (kink[0] + lean * h * .5, kink[1] - h * rng.uniform(.25, .45))
        cv.blade(kink, ((kink[0] + tip[0]) / 2, (kink[1] + tip[1]) / 2 - 2), tip, 1.6, col, col * 1.08, rng, w_tip=.5)
        if rng.random() < .35:  # a seed head
            for k in range(7):
                cv.blade(tip, (tip[0] + rng.normal(0, 5), tip[1] - 5), (tip[0] + rng.normal(0, 12), tip[1] - rng.uniform(6, 20)),
                         1.2, jitter(rng, STRAW, .1) * .85, jitter(rng, TAN, .1), rng)


def cell_rank_green(rng):
    cv = Canvas()
    tussocks(cv, rng, 6, 120, H * .95, 60, [DEEP, MID, MID], [MID, FRESH, DUSTY, YELLOW * .9], seed_stalks=.04, spread_h=(.35, 1.0))
    tussocks(cv, rng, 10, 26, H * .45, 60, [DEEP, MID], [MID, FRESH])
    dead_stalks(cv, rng, 8, H * .95)
    return cv.finish()


def cell_rank_yellowing(rng):
    """Tall rank grass going to seed: seed heads, broken and leaning stems over it."""
    cv = Canvas()
    tussocks(cv, rng, 6, 100, H * .85, 60, [DEEP, MID], [FRESH, YELLOW, YELLOW, MID, DUSTY], seed_stalks=.12, spread_h=(.3, 1.0))
    tussocks(cv, rng, 9, 24, H * .45, 60, [DEEP, MID], [MID, YELLOW])
    dead_stalks(cv, rng, 22, H * .98)
    return cv.finish()


def cell_dry(rng):
    cv = Canvas()
    tussocks(cv, rng, 9, 60, H * .85, 80, [MID * .9, TAN], [STRAW, YELLOW, TAN, STRAW], seed_stalks=.05,
             width=(2.2, 4.4))
    tussocks(cv, rng, 8, 20, H * .4, 60, [DEEP, MID], [MID, YELLOW])
    return cv.finish(ground_dark=.58)


def cell_weed_shrub(rng):
    """Chromolaena / Lantana-type weed bush: a ragged mound of branching stems carrying
    ovate leaves in pairs, densest inside, twigs and leaf pairs sticking out of its top."""
    cv = Canvas()
    tussocks(cv, rng, 8, 14, H * .4, 50, [DEEP, MID], [MID, FRESH])
    domes = [(rng.uniform(.1, .9) * W, H * rng.uniform(.5, .92), rng.uniform(.14, .28) * W) for _ in range(6)]

    def height_at(x):
        return max(math.sqrt(max(0.0, 1 - ((x - cx) / r) ** 2)) * h for cx, h, r in domes)
    # Stems inside the mound, branching up and out.
    for _ in range(30):
        bx = rng.uniform(.06, .94) * W
        h = height_at(bx) * rng.uniform(.6, 1.05)
        if h < 20:
            continue
        lean = rng.normal(0, .3)
        top = (bx + lean * h, H - 2 - h)
        stem_c = jitter(rng, srgb(.30, .30, .16)) * .6
        cv.blade((bx, H - 2), (bx + lean * h * .3, H - 2 - h * .55), top, 2.6, stem_c, stem_c, rng, w_tip=.5)
    # Leaves: many in the mound (darker deep inside), pairs on twigs at its surface.
    for i in range(1100):
        x = rng.uniform(.02, .98) * W
        top = height_at(x)
        if top < 10:
            continue
        depth = rng.uniform(0, 1) ** .55
        y = H - 2 - top * depth + rng.normal(0, 8)
        size = rng.uniform(16, 32)
        ang = -math.pi / 2 + rng.normal(0, 1.1)
        col = jitter(rng, LEAF_LIGHT if depth > .8 and rng.random() < .5 else LEAF, .12) * (.5 + .55 * depth)
        cv.leaf(x, y, size, size * .5, ang, col, tip=1.2)
    for _ in range(40):
        x = rng.uniform(.05, .95) * W
        top = height_at(x)
        if top < 20:
            continue
        y0 = H - 2 - top * rng.uniform(.85, 1.0)
        lean = rng.normal(0, .5)
        tip = (x + lean * 30, y0 - rng.uniform(15, 45))
        stem_c = jitter(rng, srgb(.30, .32, .15)) * .7
        cv.blade((x, y0), ((x + tip[0]) / 2, (y0 + tip[1]) / 2 - 4), tip, 1.6, stem_c, stem_c, rng, w_tip=.6)
        for k in range(3):
            t = .45 + k * .27
            px, py = x * (1 - t) + tip[0] * t, y0 * (1 - t) + tip[1] * t
            size = rng.uniform(16, 26) * (1.1 - .3 * t)
            for side in (-1, 1):
                cv.leaf(px, py, size, size * .5, math.atan2(-.5 - rng.uniform(0, .4), side) + rng.normal(0, .2),
                        jitter(rng, LEAF_LIGHT, .1) * rng.uniform(.85, 1.05), tip=1.2)
    return cv.finish()


def cell_creeper(rng):
    """Mikania smothering a bush: a rounded mound of overlapping heart leaves."""
    cv = Canvas()
    tussocks(cv, rng, 6, 12, H * .35, 50, [DEEP], [MID])
    # The mound's outline: a few overlapping domes.
    domes = [(rng.uniform(.12, .88) * W, H * rng.uniform(.55, .95), rng.uniform(.18, .32) * W) for _ in range(5)]
    def height_at(x):
        return max(math.sqrt(max(0.0, 1 - ((x - cx) / r) ** 2)) * h for cx, h, r in domes)
    for i in range(1400):
        x = rng.uniform(.02, .98) * W
        top = height_at(x)
        if top < 8:
            continue
        depth = rng.uniform(0, 1) ** .6           # 1 at the surface of the mound
        y = H - 2 - top * depth + rng.normal(0, 6)
        size = rng.uniform(14, 26)
        ang = -math.pi / 2 + rng.normal(0, .9)
        col = jitter(rng, CREEPER if depth > .75 else LEAF, .1) * (.5 + .42 * depth)
        cv.leaf(x, y, size, size * .8, ang, col, heart=.8, tip=.6)
    # Tendrils and a few grass blades poking through.
    tussocks(cv, rng, 5, 8, H * .9, 40, [MID], [FRESH, YELLOW], x_range=(.15, .85))
    return cv.finish(ground_dark=.48)


def cell_low(rng):
    cv = Canvas()
    tussocks(cv, rng, 14, 30, H * .42, 50, [DEEP, MID], [DUSTY, MID, YELLOW * .9], width=(2.0, 3.6))
    dead_stalks(cv, rng, 6, H * .55)
    for _ in range(70):
        x = rng.uniform(.04, .96) * W
        y = H - 2 - rng.uniform(0, H * .2)
        size = rng.uniform(10, 22)
        if x > .93 * W:
            continue
        cv.leaf(x, y, size, size * .6, -math.pi / 2 + rng.normal(0, .8), jitter(rng, DUSTY if rng.random() < .5 else LEAF_LIGHT, .12) * rng.uniform(.7, 1.05))
    return cv.finish(ground_dark=.58)


def cell_taro(rng):
    cv = Canvas()
    tussocks(cv, rng, 10, 18, H * .5, 50, [DEEP, MID], [MID, FRESH])
    for _ in range(16):
        bx = rng.uniform(.16, .84) * W
        h = H * rng.uniform(.45, .85)
        lean = rng.normal(0, .18)
        top = (bx + lean * h, H - 2 - h)
        cv.blade((bx, H - 2), (bx + lean * h * .2, H - 2 - h * .6), top, 4.0, jitter(rng, srgb(.35, .48, .22)) * .7,
                 jitter(rng, srgb(.40, .52, .25)), rng, w_tip=.6)
        size = rng.uniform(120, 190)
        # The blade hangs from the top of the stalk, its point down and outward.
        ang = math.pi / 2 + (.9 if lean > 0 else -.9) * rng.uniform(.6, 1.3)
        cv.leaf(top[0], top[1] - size * .25, size, size * .8, ang, jitter(rng, TARO, .08), heart=.9, tip=.8)
    return cv.finish()


def cell_sedge_fern(rng):
    cv = Canvas()
    tussocks(cv, rng, 10, 40, H * .7, 50, [DEEP, MID], [MID, FRESH], width=(2.0, 3.5), lean=(.3, .9))
    for _ in range(14):
        bx = rng.uniform(.06, .94) * W
        h = H * rng.uniform(.4, .75)
        side = 1 if rng.random() < .5 else -1
        tip = (bx + side * h * rng.uniform(.6, 1.0), H - 2 - h * rng.uniform(.35, .7))
        ctrl = (bx + side * h * .2, H - 2 - h * 1.05)
        rach = jitter(rng, srgb(.30, .42, .12)) * .8
        cv.blade((bx, H - 2), ctrl, tip, 2.4, rach, rach, rng, w_tip=.4)
        for k in range(16):
            t = .15 + .8 * k / 15
            px = (1 - t) ** 2 * bx + 2 * (1 - t) * t * ctrl[0] + t * t * tip[0]
            py = (1 - t) ** 2 * (H - 2) + 2 * (1 - t) * t * ctrl[1] + t * t * tip[1]
            size = 26 * (1.05 - t * .8)
            for s2 in (-1, 1):
                cv.leaf(px, py, size, size * .32, math.atan2(-.2 * s2 - .6, side * .3 + s2 * .6), jitter(rng, LEAF_LIGHT, .1) * (.8 + .2 * t))
    return cv.finish()


CELLS = [cell_rank_green, cell_rank_yellowing, cell_dry, cell_weed_shrub,
         cell_creeper, cell_low, cell_taro, cell_sedge_fern]


def write_png(path, rgba):
    h, w, _ = rgba.shape
    data = (np.clip(rgba, 0, 1) * 255 + .5).astype(np.uint8)
    raw = b"".join(b"\x00" + data[y].tobytes() for y in range(h))

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = "assets/textures/verge/verge_atlas.png"
    for a in argv:
        if a.startswith("--out="):
            out = a.split("=", 1)[1]
    atlas = np.zeros((CELL_H * 4, CELL_W * 2, 4), np.float32)
    for i, painter in enumerate(CELLS):
        rng = np.random.default_rng(1009 + i * 77)
        cell = painter(rng).downsample()
        r, c = divmod(i, 2)
        atlas[r * CELL_H:(r + 1) * CELL_H, c * CELL_W:(c + 1) * CELL_W] = cell
        print("verge cell", i, painter.__name__, "cover %.2f" % cell[..., 3].mean(), flush=True)
    write_png(out, atlas)
    print("wrote", out)
    for a in argv:
        if a.startswith("--preview="):
            bg = np.array([.80, .84, .88], np.float32)
            write_png(a.split("=", 1)[1], np.concatenate([atlas[..., :3] * atlas[..., 3:] + bg * (1 - atlas[..., 3:]),
                                                          np.ones_like(atlas[..., :1])], 2))


if __name__ == "__main__":
    main()
