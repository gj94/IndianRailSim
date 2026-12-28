"""Paints the leaf sprays of the broad-leaved trees and bushes: assets/models/scenery/trees/twig_{albedo,normal}.png,
4 by 4 cells of 512 pixels (CELLS below, from the upper left), each a spray growing up from the middle of its
lower edge; and bark_{albedo,normal}.png, which repeats. Run as palm_maps.py is."""
import sys
from pathlib import Path
import numpy as np
from leafpaint import Canvas, srgb, noise, from_height, save_png

OUT = Path(__file__).resolve().parents[3] / 'assets/models/scenery/trees'
SIZE = 512
CELLS = ['mango', 'mango_flush', 'jack', 'jack_open',
         'rubber', 'rubber_open', 'neem', 'neem_open',
         'fine', 'fine_open', 'thorn', 'thorn_open',
         'teak', 'bush', 'bush_flower', 'bush_long']
STEM = srgb(92, 82, 58)


def lance(t):
    return np.sin(np.pi * np.clip(t, 0, 1) ** .85) ** .75

def oval(t):
    return np.sqrt(np.clip(1 - (2 * np.clip(t, 0, 1) ** .9 - 1) ** 2, 0, 1)) ** .9

def broad(t):
    return np.clip(np.sin(np.pi * np.clip(t, 0, 1) ** .72), 0, 1) ** .6


class Spray:
    def __init__(self, canvas, cell, seed):
        self.c, self.rng = canvas, np.random.default_rng(seed)
        self.x0, self.y0 = (cell % 4) * SIZE, (cell // 4) * SIZE
        self.clip = (self.x0 + 3, self.y0 + 3, self.x0 + SIZE - 3, self.y0 + SIZE - 3)

    def stem(self, a, b, width, tone=1.0, bend=0.0):
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        L = np.hypot(*d)
        angle = np.arctan2(d[0], -d[1])
        self.c.leaf((self.x0 + a[0], self.y0 + a[1]), angle, L, width, lambda t: 1.0 - .55 * t, lambda t, s: np.broadcast_to(STEM * tone, (*t.shape, 3)) * (1 - .35 * np.abs(s))[..., None], bend=bend, fold=.8, clip=self.clip)

    def leaf(self, at, angle, length, half, colour, shape=lance, depth=1.0, fold=.32, rib=None, **more):
        """depth: 1 on top, less for what lies behind."""
        rng = self.rng
        tone = colour * rng.uniform(.80, 1.18) * np.array([rng.uniform(.92, 1.12), 1.0, rng.uniform(.85, 1.1)]) * depth
        light = rng.uniform(-.10, .14)
        def paint(t, s):
            k = 1.0 + light * np.sign(s) + .10 * (t - .5) - .16 * np.abs(s) ** 3
            return (tone[None, None] * k[..., None]).astype(np.float32)
        ribbed = (tone * 1.28 + np.array([.03, .035, .01])) if rib is None else rib * depth
        tilt = (rng.normal(0, .30), rng.normal(0, .26))
        self.c.leaf((self.x0 + at[0], self.y0 + at[1]), angle, length, half, shape, paint, bend=rng.normal(0, .09), fold=fold, tilt=tilt, clip=self.clip, rib=.09, rib_colour=ribbed.astype(np.float32), **more)


def tufts(s, count, draw, apart=92, wide=(218, 212), middle=(256, 226), dark=.62, stem=2.2):
    """Separate tufts scattered over the cell with sky between them, each at the end of its own twig. A spray drawn as
    one full fan reads as a single huge leaf from a train; broken up like this the cards lose their outlines.
    draw(at, along, depth): one tuft, `along` the way its twig points."""
    rng = s.rng
    spots = []
    for _ in range(4000):
        if len(spots) == count:
            break
        q = rng.uniform(-1, 1, 2)
        if np.hypot(*q) > 1:
            continue
        p = np.array(middle) + q * wide
        if all(np.hypot(*(p - o)) > apart * rng.uniform(.8, 1.15) for o in spots):
            spots.append(p)
    foot, fork = np.array([256.0, 508.0]), np.array([256.0 + rng.normal(0, 12), 370.0])
    s.stem(foot, fork, 3.4, .8)
    spots.sort(key=lambda p: rng.random())
    for i, p in enumerate(spots):
        root = fork + (np.array(middle) - fork) * rng.uniform(.0, .8)
        s.stem(root, p, stem, .8, rng.normal(0, .08))
    for i, p in enumerate(spots):
        d = p - np.array([256.0, 380.0])
        depth = dark + (1 - dark) * (i + .5) / len(spots)
        draw(p, np.arctan2(d[0], -d[1]), depth ** .8)


def rosette(s, colour, length, half, per, shape=lance, flush=None, droop=.25, fold=.32):
    """Leaves round the end of a twig (mango, jackfruit, cashew, banyan, teak)."""
    rng = s.rng
    def draw(at, along, depth):
        young = flush is not None and rng.random() < .45
        tone = rng.uniform(.88, 1.12)
        for ring, share, dim in ((1.0, .6, .62), (.80, .4, 1.0)):
            n = max(int(per * share + .5), 2)
            for j in range(n):
                a = along + (j + rng.uniform(-.3, .3)) / n * 2 * np.pi
                a += np.sin(a) * droop                # what points sideways hangs
                flat = .55 + .45 * abs(np.cos(a - along)) # the ones towards the eye are foreshortened
                c = flush if young and ring < 1 else colour
                s.leaf(at + rng.normal(0, 3, 2), a, length * ring * flat * rng.uniform(.8, 1.15), half * rng.uniform(.7, 1.0), c * tone, shape, depth * dim, fold)
    return draw


def threes(s, colour, length, half, per):
    """Rubber: three leaflets hanging from the end of a long stalk."""
    rng = s.rng
    def draw(at, along, depth):
        for j in range(per):
            a = along + rng.uniform(-1.6, 1.6)
            stalk = at + np.array([np.sin(a), -np.cos(a)]) * rng.uniform(14, 44)
            s.stem(at, stalk, 1.3, 1.5 * depth)
            down = a + (np.pi - abs(a)) * np.sign(a) * rng.uniform(.2, .6)
            dim = .6 + .4 * j / max(per - 1, 1)
            for q in (-.62, .62, 0):
                s.leaf(stalk, down + q + rng.normal(0, .1), length * rng.uniform(.8, 1.1), half * rng.uniform(.7, 1.0), colour, oval, depth * dim)
    return draw


def feathers(s, colour, leaflets, length, half, frond, per, shape=lance, fan=1.5):
    """Leaves made of a row of leaflets on each side (neem, tamarind, rain tree, thorn)."""
    rng = s.rng
    def draw(at, along, depth):
        for j in range(per):
            a = along + fan * ((j + rng.uniform(.1, .9)) / per * 2 - 1)
            L = frond * rng.uniform(.75, 1.15)
            bend = rng.normal(0, .12) + .10 * np.sign(np.sin(a))
            dim = .62 + .38 * ((j * 7) % per) / max(per - 1, 1)
            tone = colour * rng.uniform(.88, 1.12)
            step = np.array([np.sin(a), -np.cos(a)]); across = np.array([-step[1], step[0]])
            s.stem(at, at + step * L + across * bend * L, 1.0, 1.3 * depth, 0)
            for m in range(leaflets):
                k = .10 + .90 * m / (leaflets - 1)
                p = at + step * L * k + across * bend * L * k * k
                size = np.sin(np.pi * (.18 + .74 * k)) ** .5
                for side in (-1, 1):
                    s.leaf(p, a + side * np.radians(rng.uniform(48, 72)), length * size * rng.uniform(.85, 1.1), half, tone, shape, depth * dim, .2)
    return draw


def paint():
    c = Canvas(SIZE * 4, SIZE * 4, 2)
    green = dict(mango=srgb(56, 82, 36), jack=srgb(54, 84, 36), rubber=srgb(84, 112, 50), neem=srgb(82, 112, 50), fine=srgb(72, 100, 46), thorn=srgb(98, 112, 66), teak=srgb(100, 122, 62), bush=srgb(72, 106, 44))
    def cell(name):
        return Spray(c, CELLS.index(name), 100 + CELLS.index(name))
    s = cell('mango'); tufts(s, 15, rosette(s, green['mango'], 92, 12.5, 11), 88)
    s = cell('mango_flush'); tufts(s, 12, rosette(s, green['mango'] * 1.1, 90, 12.5, 11, flush=srgb(140, 92, 58)), 98)
    s = cell('jack'); tufts(s, 20, rosette(s, green['jack'], 66, 18, 9, oval), 76)
    s = cell('jack_open'); tufts(s, 16, rosette(s, green['jack'] * 1.12, 64, 18, 8, oval), 84)
    s = cell('rubber'); tufts(s, 12, threes(s, green['rubber'], 66, 15, 4), 96)
    s = cell('rubber_open'); tufts(s, 9, threes(s, green['rubber'] * 1.08, 66, 15, 4), 108)
    s = cell('neem'); tufts(s, 14, feathers(s, green['neem'], 7, 30, 5.0, 92, 5, fan=2.4), 90)
    s = cell('neem_open'); tufts(s, 11, feathers(s, green['neem'] * 1.1, 7, 30, 5.0, 94, 5, fan=2.4), 102)
    s = cell('fine'); tufts(s, 21, feathers(s, green['fine'], 10, 15, 3.8, 74, 5, oval, 2.4), 72)
    s = cell('fine_open'); tufts(s, 17, feathers(s, green['fine'] * 1.12, 10, 15, 3.8, 74, 5, oval, 2.4), 82)
    s = cell('thorn'); tufts(s, 27, feathers(s, green['thorn'], 8, 12, 3.6, 50, 6, oval), 64)
    s = cell('thorn_open'); tufts(s, 20, feathers(s, green['thorn'] * 1.08, 8, 12, 3.6, 50, 6, oval), 76)
    s = cell('teak'); tufts(s, 7, rosette(s, green['teak'], 108, 38, 6, broad, fold=.22), 130, (180, 180))
    s = cell('bush'); tufts(s, 27, rosette(s, green['bush'], 52, 16, 9, oval), 64)
    s = cell('bush_flower')
    tufts(s, 25, rosette(s, green['bush'] * .95, 52, 16, 9, oval), 66)
    for _ in range(9):
        at = s.rng.uniform(80, 420, 2)
        hue = srgb(176, 44, 40)
        for k in range(5):
            s.leaf(at, k * 1.2566 + s.rng.uniform(0, .3), 21, 10, hue, broad, 1.0, .1)
    s = cell('bush_long'); tufts(s, 21, rosette(s, green['bush'] * 1.1, 76, 10, 11, droop=.4), 74)
    colour, cover, normal = c.finish()
    print('MAP cover', {n: round(float(cover[(i // 4) * SIZE:(i // 4 + 1) * SIZE, (i % 4) * SIZE:(i % 4 + 1) * SIZE].mean()), 2) for i, n in enumerate(CELLS)})
    save_png(OUT / 'twig_albedo.png', colour, cover)
    save_png(OUT / 'twig_normal.png', normal * .5 + .5)


def bark():
    """Grey-brown bark with long broken furrows and lichen; 1024 high by 512 round."""
    rng = np.random.default_rng(5)
    h, w = 1024, 512
    furrow = noise(h, w, (6, 14), rng, 4)
    plate = noise(h, w, (24, 18), rng, 4)
    deep = np.clip(np.abs(furrow - .5) * 5.0, 0, 1) ** .7
    height = deep * .75 + plate * .5
    tone = .62 + .5 * height / height.max()
    lichen = np.clip((noise(h, w, (7, 5), rng, 4) - .56) * 5, 0, 1)[..., None]
    base = srgb(112, 98, 80) * tone[..., None]
    base = base * (1 - .5 * lichen) + srgb(142, 142, 126) * tone[..., None] * .5 * lichen
    base *= (.88 + .24 * noise(h, w, (4, 3), rng, 3))[..., None]
    save_png(OUT / 'bark_albedo.png', base)
    save_png(OUT / 'bark_normal.png', from_height(height, 2.6) * .5 + .5)


if __name__ == '__main__':
    if '--bark' not in sys.argv:
        paint()
    if '--twigs' not in sys.argv:
        bark()
