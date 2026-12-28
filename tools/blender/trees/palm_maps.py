"""The coconut palm's maps: leaflets, dry leaflets, midrib, crown parts; and its ringed trunk.
Writes assets/models/scenery/trees/palm_{leaf,bark}_{albedo,normal}.png. See leafpaint.py for how to run it.

palm_leaf, 2048 x 2048, y down; one leaflet strip covers half a frond, its leaflets rooted at the lower edge:
  0..576     green leaflets, close        (LEAFLETS of them side by side)
  576..1152  green leaflets, looser, with gaps
  1152..1664 dry leaflets: narrow, curled, broken, some gone
  1664..2048 parts: midrib 0..256, fibre 256..768, flower stalk 768..1280, nut 1280..1536, dry spathe 1536..1792
"""
import sys
from pathlib import Path
import numpy as np
from leafpaint import Canvas, srgb, noise, from_height, save_png

OUT = Path(__file__).resolve().parents[3] / 'assets/models/scenery/trees'
W = 2048
LEAFLETS = 64
PITCH = W / LEAFLETS
rng = np.random.default_rng(1207)


def blade(t):
    """A leaflet: narrow at its foot, soon at full width, drawn out to a point."""
    return np.minimum(np.minimum(.45 + t * 4.5, 1.0), np.maximum((1.0 - t) * 1.55, 0.0) ** .8)


def strip(canvas, y0, y1, kind):
    room = (y1 - y0) - 8
    order = rng.permutation(LEAFLETS)
    # Leaflets hang together in small bunches, with a gap between one bunch and the next: that is what still
    # shows of them far off, when a single leaflet is thinner than a pixel.
    bunch, left = np.zeros(LEAFLETS), np.zeros(LEAFLETS)
    i = 0
    while i < LEAFLETS:
        n = int(rng.integers(3, 6) if kind == 'close' else rng.integers(2, 5))
        middle = i + (n - 1) * .5
        for k in range(i, min(i + n, LEAFLETS)):
            bunch[k] = (middle - k) * PITCH * (.50 if kind == 'close' else .75) + rng.normal(0, 4)
        i += n
    for k in order:
        x = (k + .5) * PITCH
        if kind == 'dry':
            if rng.random() < .16:
                continue
            length = room * rng.uniform(.45, .96)
            w = PITCH * rng.uniform(.20, .40)
            tone = rng.uniform(.75, 1.2)
            foot, tip = srgb(136, 112, 66) * tone, srgb(112, 82, 50) * tone
            lean, bend = rng.normal(0, .05), rng.normal(0, .10)
        else:
            length = room * rng.uniform(.84, .985) * (1.0 if rng.random() > .08 else .8)
            w = PITCH * rng.uniform(.42, .54) if kind == 'close' else PITCH * rng.uniform(.34, .46)
            tone = rng.uniform(.80, 1.16)
            warm = rng.uniform(-1, 1)
            foot = srgb(104 + 9 * warm, 124, 58 - 6 * warm) * tone
            tip = srgb(82 + 8 * warm, 106, 45 - 4 * warm) * tone
            lean, bend = bunch[k] * .35 / room, bunch[k] * .65 / room + rng.normal(0, .008)
        burnt = rng.random() < (.30 if kind != 'dry' else 0.0)
        burn = srgb(150, 124, 72)

        def colour(t, s, foot=foot, tip=tip, burnt=burnt, kind=kind, k=k):
            c = foot + (tip - foot) * np.clip(t * 1.6, 0, 1)[..., None]
            c = c * (1.0 + .10 * np.sin(s * 9 + k) * (np.abs(s) > .15))[..., None]     # its long veins
            c = c * (1.0 - .16 * np.clip((np.abs(s) - .7) * 3.3, 0, 1))[..., None]     # darker edges
            if burnt:
                dry = np.clip((t - .88) * 12, 0, 1)[..., None]
                c = c * (1 - dry) + burn * dry
            return c
        canvas.leaf((x, y1 - 2), lean, length, w, blade, colour, bend=bend, fold=.55 if kind != 'dry' else .9,
                    tilt=(rng.normal(0, .12), rng.normal(0, .05)), clip=(0, y0, W, y1), rib=.12,
                    rib_colour=srgb(150, 156, 88) if kind != 'dry' else srgb(168, 140, 92), wrap=True)


def fill(canvas, x0, y0, x1, y1, colour, normal=None, cover=None):
    ss = canvas.ss
    at = np.s_[y0 * ss:y1 * ss, x0 * ss:x1 * ss]
    canvas.colour[at] = colour
    canvas.cover[at] = 1.0 if cover is None else cover
    if normal is not None:
        canvas.normal[at] = normal


def parts(canvas):
    ss = canvas.ss
    y0, y1 = 1664, 2048
    H = (y1 - y0) * ss
    # The midrib: across it x (its upper, yellow-green face in the middle), along it y.
    w = 256 * ss
    x = np.abs(np.linspace(-1, 1, w))[None]
    grain = noise(H, w, (6, 40), rng, 4)
    c = srgb(150, 150, 74) * (1 - x[..., None] ** 1.5) + srgb(98, 112, 48) * x[..., None] ** 1.5
    fill(canvas, 0, y0, 256, y1, np.broadcast_to(c, (H, w, 3)) * (.86 + .28 * grain)[..., None])
    # Fibre: the brown net round the feet of the fronds.
    w = 512 * ss
    a = noise(H, w, (8, 60), rng, 4)
    b = noise(H, w, (60, 8), rng, 4)
    net = np.maximum(np.abs(a - .5), 0) < .10
    net |= np.abs(b - .5) < .08
    edge = np.linspace(0, 1, H)[:, None] + .35 * (noise(H, w, (3, 10), rng, 3) - .5) > .22
    c = srgb(118, 88, 56) * (.6 + .8 * noise(H, w, (30, 30), rng, 3))[..., None]
    fill(canvas, 256, y0, 768, y1, c, cover=(net & edge) | ((noise(H, w, (12, 12), rng, 3) > .52) & edge))
    # The flower stalk: a spray of thin cream branches from the lower middle.
    foot = (1024, y1 - 4)
    for k in range(46):
        turn = rng.uniform(-1, 1)
        length = 360 * rng.uniform(.6, .98) * (1 - .25 * abs(turn))
        tone = rng.uniform(.8, 1.1)
        body = srgb(196, 178, 104) * tone
        canvas.leaf((foot[0] + turn * 22, foot[1] - rng.uniform(0, 90)), turn * .85, length, rng.uniform(3.2, 5.4),
                    lambda t: 1.0 - .55 * t, lambda t, s, body=body: body * (1.0 + .3 * np.sin(t * 90))[..., None],
                    bend=turn * .2, fold=.7, clip=(768, y0, 1280, y1))
    # The nut's skin: green, worn yellow and brown towards the foot of the picture.
    w = 256 * ss
    v = np.linspace(0, 1, H)[:, None] + .5 * (noise(H, w, (5, 5), rng, 4) - .5)
    k = np.clip(v * 1.7 - .75, 0, 1)[..., None]
    c = srgb(112, 132, 58) * (1 - k) + srgb(158, 128, 66) * k
    fill(canvas, 1280, y0, 1536, y1, c * (.85 + .3 * noise(H, w, (20, 20), rng, 3))[..., None])
    # A dry spathe and the stubs of cut fronds.
    c = srgb(142, 112, 74) * (.6 + .7 * noise(H, w, (4, 40), rng, 4))[..., None]
    fill(canvas, 1536, y0, 1792, y1, c)
    fill(canvas, 1792, y0, 2048, y1, np.broadcast_to(srgb(124, 108, 82), (H, w, 3)) * (.7 + .5 * noise(H, w, (30, 10), rng, 4))[..., None])


def bark():
    """512 x 2048: once round the trunk across, about 2.4 m of it up. Leaf scars ring it every 5 to 9 cm."""
    w, h = 512, 2048
    y = np.arange(h)[:, None] / h
    around = np.arange(w)[None] / w
    wave = (noise(h, w, (6, 3), rng, 3) - .5) * .020 + .006 * np.sin(around * 2 * np.pi)
    height = np.zeros((h, w), np.float32)
    scars = 34
    edges = np.cumsum(rng.uniform(.6, 1.4, scars))
    edges = np.concatenate([[0], edges / edges[-1]])
    at = (y + wave) % 1.0
    ring = np.searchsorted(edges, at.ravel()).reshape(at.shape) - 1
    ring = np.clip(ring, 0, scars - 1)
    within = (at - edges[ring]) / (edges[ring + 1] - edges[ring])
    # each scar: a raised lip above, sloping back below
    height += np.where(within < .16, within / .16, 1.0 - (within - .16) * .75) * .9
    cracks = noise(h, w, (26, 70), rng, 4)
    crack = np.clip((.40 - cracks) * 7, 0, 1)
    fine = noise(h, w, (180, 60), rng, 3)
    height -= crack * .8
    height += (fine - .5) * .5
    tone = .80 + .35 * noise(h, w, (5, 3), rng, 4) + .22 * (fine - .5)
    c = srgb(148, 138, 122) * tone[..., None]
    c = c * (1 - .42 * np.clip(1 - within / .13, 0, 1) * (within < .13))[..., None]      # the dark line under each lip
    c = c * (1 - .42 * crack)[..., None]
    lichen = np.clip((noise(h, w, (16, 9), rng, 4) - .56) * 7, 0, 1)[..., None]
    c = c * (1 - .55 * lichen) + srgb(186, 186, 172) * .55 * lichen
    moss = np.clip((noise(h, w, (9, 4), rng, 4) - .58) * 6, 0, 1)[..., None]
    c = c * (1 - .35 * moss) + srgb(104, 112, 78) * .35 * moss
    save_png(OUT / 'palm_bark_albedo.png', c)
    save_png(OUT / 'palm_bark_normal.png', from_height(height, 1.5) * .5 + .5)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    canvas = Canvas(W, W, 3)
    strip(canvas, 0, 576, 'close')
    strip(canvas, 576, 1152, 'loose')
    strip(canvas, 1152, 1664, 'dry')
    parts(canvas)
    colour, cover, normal = canvas.finish()
    save_png(OUT / 'palm_leaf_albedo.png', colour, cover)
    save_png(OUT / 'palm_leaf_normal.png', normal * .5 + .5)
    bark()


main()
