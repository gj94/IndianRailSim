"""Paints the leaves of what grows wild along the line: assets/models/scenery/trees/edge_{albedo,normal}.png, 2048 by
1024, cells of 512 (edge_plants.py has the same places):
  creeper   a closed sheet of small heart-shaped leaves with a ragged edge (Mikania, ivy gourd, morning glory)
  hang      strands of the same hanging from the upper edge
  lantana   rough small leaves with round heads of flowers, yellow within pink
  big       the large round leaves of a pioneer of cleared ground (Macaranga, castor)
  cane      tall grass as a fan, for far off (guinea and elephant grass); cane_dry the same, dead
  four strips, 128 wide: one blade, one dead blade, a feathery head, a dead leaf stem
  thorn     sprays of tiny leaflets with much air (Prosopis, Acacia)
Run as palm_maps.py is."""
from pathlib import Path
import numpy as np
from leafpaint import Canvas, srgb, save_png
from twig_maps import Spray, tufts, rosette, feathers, oval, SIZE

OUT = Path(__file__).resolve().parents[3] / 'assets/models/scenery/trees'
CELLS = ['creeper', 'hang', 'lantana', 'big', 'cane', 'cane_dry', 'strips', 'thorn']


def heart(t):
    """Two round lobes behind, a drawn-out tip."""
    t = np.clip(t, 0, 1)
    return np.where(t < .28, .55 + .45 * np.sin(t / .28 * np.pi * .5), (1 - np.clip((t - .28) / .72, 0, 1) ** 1.35)) * np.clip(t * 14, 0, 1) ** .5


def round_(t):
    return np.sqrt(np.clip(1 - (2 * np.clip(t, 0, 1) - .92) ** 2 / 1.17, 0, 1)) * np.clip((1 - t) * 6, 0, 1) ** .6


def blade(t):
    return np.clip(t * 9, .35, 1) * np.clip(1 - t, 0, 1) ** .42


def creeper(s, green):
    rng = s.rng
    n = 520
    p = rng.uniform(-1, 1, (n * 3, 2))
    r = np.hypot(*p.T)
    a = np.arctan2(p[:, 1], p[:, 0])
    edge = .90 + .08 * np.sin(a * 5 + 1) + .07 * np.sin(a * 9 + 2.2)
    p = p[r < edge][:n]
    for i, q in enumerate(p):
        k = i / len(p)
        depth = .42 + .58 * k ** 1.3
        size = rng.uniform(19, 31) * (1.12 - .25 * np.hypot(*q))
        hue = green * [rng.uniform(.88, 1.16), 1, rng.uniform(.8, 1.1)] * (1.16 if rng.random() < .18 else 1.0)
        s.leaf(256 + q * 238, np.pi + rng.normal(0, .75), size * 1.55, size * .74, hue, heart, depth, .22)


def hang(s, green):
    rng = s.rng
    strands = []
    for i in range(11):
        x = 40 + 432 * (i + rng.uniform(.2, .8)) / 11
        strands.append((x, rng.uniform(190, 470)))
    rng.shuffle(strands)
    for i, (x, L) in enumerate(strands):
        depth = .55 + .45 * i / 10
        sway = rng.normal(0, 24)
        at = lambda f: np.array([x + sway * f * f, 4 + L * f])
        s.stem(at(0), at(1), 1.6, 1.1 * depth, 0)
        for f in np.arange(.02, 1, 15 / L):
            size = rng.uniform(17, 27) * (1.05 - .45 * f)
            s.leaf(at(f) + rng.normal(0, 7, 2), np.pi + rng.normal(0, .8), size * 1.55, size * .72, green * [rng.uniform(.9, 1.15), 1, .95], heart, depth * rng.uniform(.8, 1.05), .22)


def lantana(s, green):
    rng = s.rng
    tufts(s, 30, rosette(s, green, 44, 14, 8, oval), 58)
    for _ in range(13):
        at = 256 + rng.uniform(-1, 1, 2) * (150, 150) - (0, 30)
        warm = rng.random() < .5
        outer, inner = (srgb(206, 108, 134), srgb(226, 188, 92)) if warm else (srgb(214, 122, 58), srgb(230, 190, 70))
        for ring, m, c in ((8, 8, outer), (3.5, 5, inner)):
            for k in range(m):
                a = k * 2 * np.pi / m
                s.leaf(at + np.array([np.sin(a), -np.cos(a)]) * ring * .45, a, ring * .95, 2.6, c, oval, 1.0, .1)


def big(s, green):
    rng = s.rng
    foot = np.array([256.0, 508.0])
    spots = []
    for _ in range(3000):
        q = rng.uniform(-1, 1, 2)
        p = np.array([256, 232]) + q * (186, 176)
        if np.hypot(*q) < 1 and all(np.hypot(*(p - o)) > 74 for o in spots):
            spots.append(p)
        if len(spots) == 15:
            break
    s.stem(foot, (258, 250), 4.5, .9)
    for i, p in enumerate(spots):
        s.stem(np.array([257, 250 + rng.uniform(0, 170)]), p, 2.2, 1.0, rng.normal(0, .1))
    for i, p in enumerate(spots):
        d = p - np.array([256.0, 400.0])
        a = np.arctan2(d[0], -d[1])
        a += np.sign(a) * rng.uniform(.3, .9)
        size = rng.uniform(80, 116)
        depth = .6 + .4 * i / 14
        tone = green * rng.uniform(.85, 1.15) * depth
        rib = tone * 1.35 + np.array([.03, .035, .01])
        def paint(t, u, tone=tone, light=rng.uniform(-.08, .12)):
            return (tone * (1 + light * np.sign(u) - .12 * np.abs(u) ** 3 + .08 * (t - .5))[..., None]).astype(np.float32)
        back = p - np.array([np.sin(a), -np.cos(a)]) * size * .28
        s.c.leaf((s.x0 + back[0], s.y0 + back[1]), a, size, size * .47, round_, paint, fold=.2, tilt=(rng.normal(0, .3), rng.normal(0, .25)), clip=s.clip, rib=.05, rib_colour=rib.astype(np.float32), veins=.16, vein_count=7)


def grass(s, tones, count, low, heads=0):
    rng = s.rng
    order = np.linspace(.5, 1.0, count)
    for k in order:
        a = rng.normal(0, .34)
        L = rng.uniform(300, 500) * np.cos(a * .7)
        tone = tones[rng.integers(len(tones))] * rng.uniform(.82, 1.15) * k
        def paint(t, u, tone=tone):
            f = np.clip(t * 2.6, 0, 1)[..., None]
            c = low * k * (1 - f) + tone * f
            return (c * (1 - .16 * np.abs(u) + .10 * np.sign(u))[..., None]).astype(np.float32)
        s.c.leaf((s.x0 + 256 + rng.normal(0, 17), s.y0 + 510), a, L, rng.uniform(3.4, 5.4), blade, paint, bend=np.sign(a + rng.normal(0, .1)) * rng.uniform(.03, .34), fold=.35, tilt=(rng.normal(0, .3), rng.normal(0, .2)), clip=s.clip, rib=.2, rib_colour=(tone * 1.3).astype(np.float32))


def strips(s, tones):
    rng = s.rng
    for i, (tone, low) in enumerate(tones):
        x = s.x0 + i * 128 + 64
        clip = (x - 61, s.y0 + 3, x + 61, s.y0 + 509)
        if i < 2:
            def paint(t, u, tone=tone, low=low):
                f = np.clip(t * 3, 0, 1)[..., None]
                streak = 1 + .05 * np.sin(u * 34) - .16 * np.abs(u) + .08 * np.sign(u)
                return ((low * (1 - f) + tone * f) * streak[..., None]).astype(np.float32)
            s.c.leaf((x, s.y0 + 509), 0, 502, 52, blade, paint, fold=.4, clip=clip, rib=.12, rib_colour=(tone * 1.35).astype(np.float32))
        elif i == 2:
            s.c.leaf((x, s.y0 + 509), 0, 480, 3, lambda t: 1 - .6 * t, lambda t, u: np.broadcast_to(low, (*t.shape, 3)).astype(np.float32), clip=clip)
            for f in np.sort(rng.uniform(.30, .98, 420)):
                side = rng.choice([-1, 1])
                L = 62 * np.sin(np.pi * np.clip((f - .27) / .75, 0, 1)) ** .6 + 8
                c = tone * rng.uniform(.8, 1.12)
                s.c.leaf((x, s.y0 + 509 - 480 * f), side * rng.uniform(.25, .95), L, 1.5, oval, lambda t, u, c=c: np.broadcast_to(c, (*t.shape, 3)).astype(np.float32), clip=clip, tilt=(side * .3, 0))
        else:
            for q in (-26, 0, 24):
                s.c.leaf((x + q, s.y0 + 509), rng.normal(0, .02), 500, 7, lambda t: 1 - .7 * t, lambda t, u: (tone * (1 - .3 * np.abs(u))[..., None]).astype(np.float32), clip=clip, fold=.6)


def main():
    c = Canvas(2048, 1024, 2)
    cell = lambda name: Spray(c, CELLS.index(name), 700 + CELLS.index(name))
    vine = srgb(98, 134, 54)
    creeper(cell('creeper'), vine)
    hang(cell('hang'), vine)
    lantana(cell('lantana'), srgb(92, 124, 56))
    big(cell('big'), srgb(112, 142, 62))
    straw, dead = srgb(152, 134, 86), srgb(178, 158, 108)
    grass(cell('cane'), [srgb(112, 144, 58), srgb(98, 132, 54), srgb(128, 150, 70)], 95, srgb(120, 116, 66))
    grass(cell('cane_dry'), [dead, srgb(164, 142, 94), srgb(190, 172, 124), srgb(142, 138, 84)], 85, srgb(130, 108, 70))
    strips(cell('strips'), [(srgb(110, 142, 58), srgb(128, 122, 70)), (dead, straw), (srgb(196, 184, 160), srgb(150, 140, 90)), (srgb(150, 128, 88), straw)])
    s = cell('thorn')
    tufts(s, 24, feathers(s, srgb(104, 120, 70), 8, 13, 3.4, 54, 6, oval), 70)
    colour, cover, normal = c.finish()
    print('MAP cover', {n: round(float(cover[(i // 4) * SIZE:(i // 4 + 1) * SIZE, (i % 4) * SIZE:(i % 4 + 1) * SIZE].mean()), 2) for i, n in enumerate(CELLS)})
    save_png(OUT / 'edge_albedo.png', colour, cover)
    save_png(OUT / 'edge_normal.png', normal * .5 + .5)


if __name__ == '__main__':
    main()
