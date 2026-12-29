"""Paints what the wild plants beside the line are dressed in (weed_plants.py has the shapes, tree_models.gd says who wears
what): assets/models/scenery/trees/weed_{albedo,normal}.png, 4096 square, cells of 512. A plant is a row of four cells:
  leaves, the same in flower, open shoots or hanging strands, the same dead
sixteen of them (ROWS), the first eight on the left half of the map, the others on the right. Which grow where and
how that is known: docs/track-edges.md. Run as palm_maps.py is; one process a row."""
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
from leafpaint import Canvas, srgb, save_png, spread
from twig_maps import Spray, tufts, rosette, feathers, oval, lance, broad, STEM
from edge_maps import heart, round_, blade

OUT = Path(__file__).resolve().parents[3] / 'assets/models/scenery/trees'
SIZE = 512
ROWS = ['creeper', 'mikania', 'wedelia', 'morning_glory', 'fern', 'chromolaena', 'lantana', 'clerodendrum',
        'castor', 'macaranga', 'teak', 'avaram', 'calotropis', 'prosopis', 'cut', 'mimosa']
DEAD = srgb(122, 98, 62)


class Even(Spray):
    """Leaves of nearly one colour (the pale, waxy ones of calotropis: any spread of hue shows on them)."""
    def leaf(self, at, angle, length, half, colour, shape=lance, depth=1.0, fold=.32, rib=None, **more):
        rng = self.rng
        tone = colour * rng.uniform(.90, 1.08) * depth
        light = rng.uniform(-.06, .08)
        def paint(t, s): return (tone * (1.0 + light * np.sign(s) + .08 * (t - .5) - .12 * np.abs(s) ** 3)[..., None]).astype(np.float32)
        self.c.leaf((self.x0 + at[0], self.y0 + at[1]), angle, length, half, shape, paint, bend=rng.normal(0, .06), fold=fold, tilt=(rng.normal(0, .22), rng.normal(0, .2)), clip=self.clip, rib=.06, rib_colour=((tone * 1.22 if rib is None else rib * depth)).astype(np.float32), **more)


def triangle(t):
    """A leaf widest near its foot, with a long tip (communist green)."""
    t = np.clip(t, 0, 1)
    return np.where(t < .22, (t / .22) ** .7, (1 - np.clip((t - .22) / .78, 0, 1) ** 1.15))


def lobed(t):
    t = np.clip(t, 0, 1)
    return np.where(t < .55, .35 + .65 * (t / .55) ** 2.2, (1 - np.clip((t - .55) / .45, 0, 1) ** 1.4))


def spoon(t):
    """Widest beyond the middle (teak, calotropis)."""
    t = np.clip(t, 0, 1)
    return np.clip(np.sin(np.pi * t ** 1.35), 0, 1) ** .62 * np.clip(t * 9, .2, 1)


def disc(s, at, r, colour, light=.15):
    s.leaf(np.array(at) + [0, r], 0, 2 * r, r, colour, oval, 1.0, light, rib=colour)


def sheet_of(s, green, n, small, large, shape, wide=.48, reach=.92, turn=.75, fold=.22, dark=.42, spare=.18):
    """A closed sheet of leaves with a ragged edge."""
    rng = s.rng
    p = rng.uniform(-1, 1, (n * 3, 2))
    r, a = np.hypot(*p.T), np.arctan2(p[:, 1], p[:, 0])
    k1, k2 = rng.uniform(0, 6, 2)
    p = p[r < reach - .02 + .08 * np.sin(a * 5 + k1) + .07 * np.sin(a * 9 + k2)][:n]
    for i, q in enumerate(p):
        k = i / len(p)
        size = rng.uniform(small, large) * (1.12 - .25 * np.hypot(*q))
        hue = green * [rng.uniform(.88, 1.16), 1, rng.uniform(.8, 1.1)] * (1.16 if rng.random() < spare else 1.0)
        s.leaf(256 + q * 238, np.pi + rng.normal(0, turn), size, size * wide, hue, shape, dark + (1 - dark) * k ** 1.3, fold)


def strands(s, green, count, small, large, shape, wide=.46, apart=15, up=False, edge=40):
    """Strands hanging from the upper edge, or shoots standing up from the lower one with leaves in pairs."""
    rng = s.rng
    todo = [(edge + (512 - 2 * edge) * (i + rng.uniform(.2, .8)) / count, rng.uniform(210, 480)) for i in range(count)]
    rng.shuffle(todo)
    for i, (x, L) in enumerate(todo):
        depth = .55 + .45 * i / max(count - 1, 1)
        sway = rng.normal(0, 26 if edge < 60 else 12)
        at = lambda f: np.array([x + sway * f * f, 508 - L * f if up else 4 + L * f])
        s.stem(at(0), at(1), 2.6 if up else 1.6, 1.2 * depth, 0)
        for j, f in enumerate(np.arange(.10 if up else .02, 1.001, apart / L)):
            size = rng.uniform(small, large) * ((.55 + .75 * np.sin(np.pi * np.clip(f * .8 + .12, 0, 1))) if up else (1.05 - .4 * f))
            hue = green * [rng.uniform(.9, 1.15), 1, .95]
            if up:
                face = .35 + .65 * abs(np.cos(j * 1.57 + i))
                for side in (-1, 1):
                    s.leaf(at(f), side * rng.uniform(.95, 1.45), size * face, size * wide, hue, shape, depth * rng.uniform(.8, 1.05), .24)
            else:
                s.leaf(at(f) + rng.normal(0, 7, 2), np.pi + rng.normal(0, .8), size, size * wide, hue, shape, depth * rng.uniform(.8, 1.05), .22)
        if up:
            for a in (-.5, .1, .6):
                s.leaf(at(1), a, large * .6, large * .6 * wide, green * 1.15, shape, depth, .3)
    return todo


def heads(s, n, draw, box=(70, 442, 60, 420), apart=52):
    """Flower heads where they are seen: draw(at, size)."""
    rng, spots = s.rng, []
    for _ in range(4000):
        if len(spots) == n: break
        p = np.array([rng.uniform(box[0], box[1]), rng.uniform(box[2], box[3])])
        if np.hypot((p[0] - 256) / 215, (p[1] - 246) / 215) < 1 and all(np.hypot(*(p - o)) > apart for o in spots): spots.append(p)
    for p in spots: draw(p, rng.uniform(.8, 1.2))


def fluff(s, colours, dots, wide, r):
    """A head of many small flowers (mikania, communist green, clerodendrum)."""
    def draw(at, k):
        for i in range(dots):
            a, d = s.rng.uniform(0, 6.283), np.sqrt(s.rng.random()) * wide * k
            disc(s, at + np.array([np.cos(a) * d, np.sin(a) * d * .62]), r * s.rng.uniform(.7, 1.25), colours[s.rng.integers(len(colours))] * s.rng.uniform(.86, 1.06))
    return draw


def daisy(s, petal, middle, r, n=9):
    def draw(at, k):
        flat = s.rng.uniform(.6, 1)
        for i in range(n):
            a = i * 2 * np.pi / n + s.rng.normal(0, .1)
            s.leaf(at, a, r * k * (flat + (1 - flat) * abs(np.sin(a))), r * k * .24, petal * s.rng.uniform(.9, 1.06), oval, 1.0, .1, rib=petal)
        disc(s, at, r * k * .26, middle)
    return draw


def lantana_head(s):
    warm = [(srgb(206, 108, 134), srgb(226, 188, 92)), (srgb(214, 122, 58), srgb(230, 190, 70)), (srgb(214, 176, 196), srgb(232, 206, 120))]
    def draw(at, k):
        outer, inner = warm[s.rng.integers(3)]
        for ring, m, c in ((9, 9, outer), (4.5, 6, inner)):
            for i in range(m):
                a = i * 2 * np.pi / m
                s.leaf(at + np.array([np.sin(a), -np.cos(a)]) * ring * .45 * k, a, ring * k, 2.9 * k, c, oval, 1.0, .1, rib=c)
    return draw


def trumpet(s, colour, throat, r):
    def draw(at, k):
        flat = s.rng.uniform(.55, 1)
        for i in range(5):
            a = i * 1.2566 + s.rng.uniform(0, .2)
            s.leaf(at, a, r * k * (flat + (1 - flat) * abs(np.cos(a))), r * k * .55, colour * s.rng.uniform(.92, 1.06), broad, 1.0, .15, rib=colour * 1.15)
        disc(s, at, r * k * .24, throat)
    return draw


def palmate(s, green, n, r, lobes=8):
    """Castor: each leaf eight long lobes round the end of a red stalk."""
    rng = s.rng
    spots = []
    for _ in range(4000):
        q = rng.uniform(-1, 1, 2)
        p = np.array([256, 226]) + q * (165, 150)
        if np.hypot(*q) < 1 and all(np.hypot(*(p - o)) > r * .92 for o in spots): spots.append(p)
        if len(spots) == n: break
    for p in spots:
        s.stem(np.array([256 + rng.normal(0, 8), 508]), p, 3.4, 1.0, rng.normal(0, .1))
    for i, p in enumerate(spots):
        lean, depth = rng.uniform(.6, 1), .62 + .38 * i / len(spots)
        turn = np.arctan2(p[0] - 256, 400 - p[1]) + rng.normal(0, .3)
        tone = green * rng.uniform(.86, 1.14) * ([1.18, .84, .8] if rng.random() < .2 else [1, 1, 1])
        for k in range(lobes):
            a = turn + (k - (lobes - 1) / 2) * 5.0 / lobes
            L = r * (1 - .30 * abs(k - (lobes - 1) / 2) / (lobes / 2)) * (lean + (1 - lean) * abs(np.cos(a - turn)))
            s.leaf(p, a, L, L * .185, tone, spoon, depth, .3)


def giants(s, green, n, small, large, wide, shape, foot=(256, 508), droop=.35, veins=.16):
    """Few big leaves with their ribs, from one stem (teak, macaranga, clerodendrum)."""
    rng, spots = s.rng, []
    for _ in range(4000):
        q = rng.uniform(-1, 1, 2)
        p = np.array([256, 240]) + q * (min(170, 250 - large * .62), 160)
        if np.hypot(*q) < 1 and all(np.hypot(*(p - o)) > small * .55 for o in spots): spots.append(p)
        if len(spots) == n: break
    foot = np.array(foot, float)
    s.stem(foot, (257, 240), 5, .9)
    for i, p in enumerate(spots): s.stem(np.array([257, 250 + rng.uniform(0, 170)]), p, 2.4, 1.0, rng.normal(0, .1))
    for i, p in enumerate(spots):
        d = p - np.array([256.0, 390.0])
        a = np.arctan2(d[0], -d[1]); a += np.sign(a) * rng.uniform(0, 2 * droop)
        size, tone = rng.uniform(small, large), green * rng.uniform(.86, 1.14) * (.6 + .4 * i / max(len(spots) - 1, 1))
        rib = tone * 1.32 + np.array([.03, .035, .012])
        def paint(t, u, tone=tone, light=rng.uniform(-.08, .12)):
            return (tone * (1 + light * np.sign(u) - .12 * np.abs(u) ** 3 + .08 * (t - .5))[..., None]).astype(np.float32)
        back = p - np.array([np.sin(a), -np.cos(a)]) * size * .30
        s.c.leaf((s.x0 + back[0], s.y0 + back[1]), a, size, size * wide, shape, paint, fold=.22, tilt=(rng.normal(0, .3), rng.normal(0, .25)), clip=s.clip, rib=.05, rib_colour=rib.astype(np.float32), veins=veins, vein_count=8)


def fronds(s, green, n, L0, L1, leaflet):
    """Fern: long fronds that arch out of the lower middle, each leaflet a small feather."""
    rng = s.rng
    for i in range(n):
        a = rng.uniform(-1.5, 1.5)
        L = rng.uniform(L0, L1)
        root = np.array([256 + rng.normal(0, 90), 300 + rng.uniform(-60, 200) - 60 * abs(a)])
        depth, bend = .5 + .5 * i / n, .22 * np.sign(a) * rng.uniform(.4, 1.2)
        d = np.array([np.sin(a), -np.cos(a)]); p = np.array([-d[1], d[0]])
        tone = green * rng.uniform(.86, 1.14)
        s.stem(root, root + d * L, 1.6, 1.0 * depth, bend)
        for f in np.linspace(.10, .99, int(L / 7.5)):
            at = root + d * L * f + p * bend * L * f * f
            size = leaflet * np.sin(np.pi * (.12 + .86 * f)) ** .7
            for side in (-1, 1): s.leaf(at, a + side * 1.25 + 2 * bend * f, size, 3.6, tone, lance, depth, .2)


def twigs(s, tone, n, length, forks=5):
    """Bare dead stems."""
    rng = s.rng
    def go(at, a, L, w, left):
        end = at + np.array([np.sin(a), -np.cos(a)]) * L
        s.c.leaf((s.x0 + at[0], s.y0 + at[1]), a, L, w, lambda t: 1 - .45 * t, lambda t, u: (tone * rng.uniform(.8, 1.15) * (1.05 - .4 * np.abs(u))[..., None]).astype(np.float32), fold=.8, clip=s.clip, bend=rng.normal(0, .06))
        if left:
            for _ in range(2 if rng.random() < .75 else 3): go(at + (end - at) * rng.uniform(.45, 1), a + rng.normal(0, .55), L * rng.uniform(.5, .8), max(w * .62, .9), left - 1)
    for i in range(n): go(np.array([256 + rng.normal(0, 60), 508.0]), rng.normal(0, .42), length * rng.uniform(.7, 1.1), 4.2, forks)


def litter(s, tones, n, small, large):
    rng = s.rng
    for i in range(n):
        q = rng.uniform(-1, 1, 2)
        if np.hypot(*q) > .97: continue
        s.leaf(256 + q * 240, rng.uniform(0, 6.283), rng.uniform(small, large), rng.uniform(2, 11), tones[rng.integers(len(tones))], lance, .5 + .5 * i / n, .4)


def pad(s, green):
    """One pad of a prickly pear with its tufts of spines."""
    rng = s.rng
    def paint(t, u):
        dot = np.exp(-((np.abs(((t * 8 + np.round(u * 3) * .5) % 1) - .5) * 5) ** 2 + (np.abs((u * 3 + .5) % 1 - .5) * 3.4) ** 2))
        return (green * (1.05 - .25 * u * u + .12 * u)[..., None] * (1 - .35 * dot)[..., None] + srgb(190, 176, 128) * (dot ** 6)[..., None]).astype(np.float32)
    s.c.leaf((s.x0 + 256, s.y0 + 505), 0, 498, 196, lambda t: np.clip(np.sin(np.pi * np.clip(t, 0, 1) ** 1.25), 0, 1) ** .5, paint, fold=.12, clip=s.clip, rib=.02)
    for _ in range(150):
        t, u = rng.uniform(.08, .97), rng.uniform(-.98, .98)
        w = 196 * np.clip(np.sin(np.pi * t ** 1.25), 0, 1) ** .5
        s.c.leaf((s.x0 + 256 + u * w, s.y0 + 505 - 498 * t), rng.uniform(-1.6, 1.6), rng.uniform(16, 34), 1.0, lance, lambda t, u: np.broadcast_to(srgb(206, 196, 160), (*t.shape, 3)).astype(np.float32), clip=s.clip)


def paint(row):
    name = ROWS[row]
    c = Canvas(SIZE * 4, SIZE, 2)
    cell = lambda k: Spray(c, k, 900 + row * 4 + k)
    leaf, bloom, shoot, dead = (cell(k) for k in range(4))
    if name == 'creeper':
        g = srgb(98, 134, 54)
        for s in (leaf, bloom): sheet_of(s, g, 520, 30, 48, heart)
        heads(bloom, 13, trumpet(bloom, srgb(168, 134, 196), srgb(226, 214, 190), 13))
        strands(shoot, g, 11, 26, 42, heart)
        sheet_of(dead, DEAD, 330, 24, 44, heart, turn=1.6)
    elif name == 'mikania':
        g = srgb(124, 156, 58)
        sheet_of(leaf, g, 430, 34, 56, heart, .40)
        sheet_of(bloom, g * .97, 380, 34, 54, heart, .40)
        heads(bloom, 26, fluff(bloom, [srgb(226, 226, 204), srgb(206, 212, 180)], 26, 24, 3.6), apart=40)
        strands(shoot, g, 10, 30, 50, heart, .40, 19)
        sheet_of(dead, DEAD * 1.08, 300, 28, 48, heart, .36, turn=1.6)
    elif name == 'wedelia':
        g = srgb(86, 132, 50)
        for s in (leaf, bloom): sheet_of(s, g, 460, 34, 54, lobed, .36, turn=1.5)
        heads(bloom, 24, daisy(bloom, srgb(238, 186, 34), srgb(206, 140, 24), 15), apart=44)
        strands(shoot, g, 12, 32, 50, lobed, .34, 24, up=True, edge=54)
        sheet_of(dead, DEAD * .9, 300, 28, 46, lobed, .34, turn=2)
    elif name == 'morning_glory':
        g = srgb(94, 130, 50)
        for s in (leaf, bloom): sheet_of(s, g, 190, 68, 104, heart, .52, .86, .6)
        heads(bloom, 9, trumpet(bloom, srgb(158, 108, 182), srgb(214, 190, 214), 27), apart=80)
        strands(shoot, g, 8, 48, 84, heart, .52, 27)
        sheet_of(dead, DEAD, 170, 56, 90, heart, .44, .86, 1.4)
    elif name == 'fern':
        g = srgb(116, 148, 58)
        for s in (leaf, bloom): fronds(s, g, 34, 190, 330, 44)
        fronds(shoot, g * 1.06, 15, 240, 400, 46)
        fronds(dead, srgb(140, 104, 58), 20, 180, 320, 40)
    elif name == 'chromolaena':
        g = srgb(100, 136, 54)
        for s in (leaf, bloom): tufts(s, 26, rosette(s, g, 66, 21, 7, triangle), 66)
        heads(bloom, 24, fluff(bloom, [srgb(204, 200, 220), srgb(184, 178, 206), srgb(220, 218, 226)], 34, 25, 4.0), (60, 450, 40, 330), 44)
        strands(shoot, g, 7, 64, 88, triangle, .33, 44, up=True, edge=84)
        twigs(dead, srgb(124, 104, 78), 7, 210); tufts(dead, 14, rosette(dead, DEAD, 54, 13, 5, triangle, droop=.8), 90)
    elif name == 'lantana':
        g = srgb(90, 122, 54)
        for s in (leaf, bloom): tufts(s, 31, rosette(s, g, 46, 15, 8, oval), 58)
        heads(bloom, 22, lantana_head(bloom), apart=48)
        strands(shoot, g, 9, 44, 60, oval, .32, 30, up=True, edge=62)
        twigs(dead, srgb(112, 96, 74), 8, 190); tufts(dead, 15, rosette(dead, DEAD * .9, 38, 10, 5, oval, droop=.8), 84)
    elif name == 'clerodendrum':
        g = srgb(82, 120, 50)
        for s in (leaf, bloom): giants(s, g, 20, 120, 168, .40, heart)
        def panicle(at, k):
            fluff(bloom, [srgb(168, 74, 84), srgb(150, 96, 70)], 16, 40, 4.6)(at + [0, 8], k)
            for _ in range(13): daisy(bloom, srgb(232, 226, 222), srgb(196, 120, 128), 11, 5)(at + bloom.rng.normal(0, 1, 2) * [22, 15], k)
        heads(bloom, 6, panicle, (90, 420, 60, 260), 105)
        giants(shoot, g * 1.05, 12, 110, 160, .40, heart)
        twigs(dead, srgb(124, 108, 82), 5, 220); giants(dead, DEAD, 9, 90, 130, .30, heart, droop=.9)
    elif name == 'castor':
        g = srgb(88, 122, 56)
        for s in (leaf, bloom): palmate(s, g, 10, 122)
        def spike(at, k):
            for i in range(34): disc(bloom, at + [bloom.rng.normal(0, 7), -i * 3.2 * k + 50], 6.5, (srgb(150, 62, 50) if i > 12 else srgb(122, 128, 66)) * bloom.rng.uniform(.85, 1.1))
        heads(bloom, 3, spike, (110, 400, 90, 260), 120)
        palmate(shoot, g * [1.1, .96, .9], 7, 116)
        twigs(dead, srgb(140, 122, 92), 4, 260); palmate(dead, DEAD, 5, 96, 7)
    elif name == 'macaranga':
        g = srgb(110, 140, 62)
        for s in (leaf, bloom): giants(s, g, 17, 112, 150, .50, round_)
        fluffy = fluff(bloom, [srgb(150, 158, 92)], 30, 26, 3.4); heads(bloom, 9, fluffy, apart=80)
        giants(shoot, g * 1.07, 11, 104, 150, .50, round_)
        twigs(dead, srgb(140, 124, 98), 4, 260); giants(dead, DEAD * 1.1, 8, 90, 130, .42, round_, droop=.9)
    elif name == 'teak':
        g = srgb(108, 132, 66)
        for s in (leaf, bloom): giants(s, g, 9, 170, 226, .34, spoon, veins=.24)
        giants(shoot, g * [1.12, .98, .84], 7, 150, 210, .33, spoon, veins=.24)
        twigs(dead, srgb(146, 130, 104), 3, 280); giants(dead, srgb(140, 104, 66), 5, 170, 230, .27, spoon, droop=1.0, veins=.24)
    elif name == 'avaram':
        g = srgb(104, 126, 66)
        for s in (leaf, bloom): tufts(s, 20, feathers(s, g, 8, 26, 6.6, 84, 6, oval, 2.4), 78)
        heads(bloom, 26, lambda at, k: [disc(bloom, at + bloom.rng.normal(0, 9, 2), 8.5 * k, srgb(234, 176, 30) * bloom.rng.uniform(.86, 1.05)) for _ in range(9)], (50, 460, 40, 360), 44)
        tufts(shoot, 12, feathers(shoot, g * 1.06, 8, 26, 6.4, 84, 5, oval, 2.0), 96)
        twigs(dead, srgb(128, 112, 90), 8, 200)
    elif name == 'calotropis':
        g = srgb(140, 158, 122)
        leaf, bloom, shoot = (Even(c, k, 960 + k) for k in range(3))
        for s in (leaf, bloom, shoot): strands(s, g, 6 if s is not shoot else 4, 84, 108, spoon, .33, 47, up=True, edge=104)
        heads(bloom, 13, lambda at, k: [daisy(bloom, srgb(206, 188, 210), srgb(150, 118, 160), 11, 5)(at + bloom.rng.normal(0, 13, 2), k) for _ in range(7)], (60, 450, 40, 300), 66)
        twigs(dead, srgb(160, 148, 122), 5, 230); tufts(dead, 9, rosette(dead, srgb(156, 140, 94), 84, 20, 4, spoon, droop=.8), 120)
    elif name == 'prosopis':
        g = srgb(104, 120, 70)
        for s in (leaf, bloom): tufts(s, 24, feathers(s, g, 8, 13, 3.4, 54, 6, oval), 70)
        heads(bloom, 16, lambda at, k: [disc(bloom, at + [bloom.rng.normal(0, 2.5), i * 3.4], 4.4, srgb(190, 178, 92) * bloom.rng.uniform(.85, 1.1)) for i in range(15)], apart=70)
        tufts(shoot, 14, feathers(shoot, g * 1.08, 8, 13, 3.4, 56, 5, oval), 92)
        twigs(dead, srgb(134, 122, 104), 9, 200, 6)
    elif name == 'cut':
        straw = [srgb(150, 124, 76), srgb(126, 100, 62), srgb(172, 150, 100), srgb(104, 92, 54), srgb(112, 116, 62)]
        litter(leaf, straw, 760, 40, 120); litter(bloom, straw[:4], 420, 60, 190)
        twigs(shoot, srgb(132, 114, 86), 10, 180, 4)
        pad(dead, srgb(112, 134, 84))
    else: # touch-me-not and its big climbing cousin
        g = srgb(96, 130, 58)
        for s in (leaf, bloom): tufts(s, 30, feathers(s, g, 11, 15, 2.8, 50, 5, oval, 2.8), 60)
        heads(bloom, 28, fluff(bloom, [srgb(214, 142, 184), srgb(226, 172, 204)], 26, 9, 2.4), apart=42)
        tufts(shoot, 18, feathers(shoot, g * 1.06, 11, 15, 2.8, 52, 4, oval, 2.4), 78)
        twigs(dead, srgb(124, 92, 66), 10, 170, 5)
    colour, cover, normal = c.finish()
    print('MAP', name, [round(float(cover[:, k * SIZE:(k + 1) * SIZE].mean()), 2) for k in range(4)], [round(float(cover[236:276, k * SIZE + 236:k * SIZE + 276].mean()), 2) for k in range(4)], flush=True)
    return colour, cover, normal


def main():
    whole = [np.zeros((SIZE * 8, SIZE * 8, n), np.float32) for n in (3, 1, 3)]
    with ProcessPoolExecutor(8) as pool:
        for row, got in enumerate(pool.map(paint, range(len(ROWS)))):
            y, x = row % 8 * SIZE, row // 8 * SIZE * 4
            for a, b in zip(whole, got): a[y:y + SIZE, x:x + SIZE * 4] = b if b.ndim == 3 else b[..., None]
    save_png(OUT / 'weed_albedo.png', whole[0], whole[1])
    save_png(OUT / 'weed_normal.png', whole[2] * .5 + .5)


if __name__ == '__main__':
    main()
