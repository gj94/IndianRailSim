"""Paints the fan of the palmyra, the banana's blade and the bamboo's leaves:
assets/models/scenery/trees/garden_{albedo,normal}.png, 2048 by 1024:
  0..1024     a palmyra fan, its stalk joins at (512, 700)
  1024..1536  a green banana blade, foot at the lower edge
  1536..2048  upper half: a bamboo spray; lower half: a dry banana blade"""
from pathlib import Path
import numpy as np
from leafpaint import Canvas, srgb, save_png
from twig_maps import Spray, tufts, rosette

OUT = Path(__file__).resolve().parents[3] / 'assets/models/scenery/trees'
rng = np.random.default_rng(77)


def fan(c):
    """Some 56 stiff blades from one point, joined to half their length, free and split at the tips."""
    hub = np.array([512.0, 640.0])
    n = 54
    for layer in range(2):
        for k in range(layer, n, 2):
            a = np.radians(-150 + 300 * (k + .5) / n) + rng.normal(0, .012)
            L = (500 - 60 * abs(np.sin(a * .5)) ** 2) * rng.uniform(.90, 1.0) * (1.0 if abs(a) < 2.2 else .86)
            L = min(L, 355 / max(-np.cos(a), .05)) if np.cos(a) < 0 else L
            tone = srgb(104, 124, 74) * rng.uniform(.84, 1.12) * (.88 if layer == 0 else 1.0)
            def paint(t, s, tone=tone):
                k = .80 + .30 * np.clip(t * 2, 0, 1) - .22 * np.abs(s)
                dry = np.clip((t - .90) * 9, 0, 1)[..., None]
                return tone * k[..., None] * (1 - dry) + srgb(150, 128, 82) * dry
            c.leaf(hub, a, L, 25, lambda t: np.minimum(np.clip(t * 2.05, .10, 1), np.clip((1 - t) * 2.6, 0, 1)), paint, bend=rng.normal(0, .02), fold=.55, clip=(3, 3, 1021, 1021), rib=.12, rib_colour=(tone * 1.25).astype(np.float32))


def blade(c, x0, y0, w, h, dry):
    """One banana leaf: a thick pale midrib, fine veins across, the wind's tears down to it."""
    foot = np.array([x0 + w / 2, y0 + h - 6.0])
    cuts = {}
    for side in (-1, 1):
        at, list_ = .10, []
        while at < .97:
            at += rng.uniform(.03, .13) if not dry else rng.uniform(.02, .07)
            list_.append((at, rng.uniform(.015, .055) * (1 if not dry else 1.6), rng.uniform(.06, .8)))
        cuts[side] = list_
    def cut(t, s):
        keep = np.ones(t.shape, bool)
        for side in (-1, 1):
            for at, wide, deep in cuts[side]:
                a = np.abs(s)
                line = at + .10 * a  # the veins run a little forward
                keep &= ~((np.sign(s) == side) & (a > deep) & (np.abs(t - line) < wide * (a - deep)))
        return keep
    base = srgb(92, 128, 46) if not dry else srgb(142, 108, 62)
    def paint(t, s):
        a = np.abs(s)
        vein = np.sin((t - .10 * a) * 420) * .05
        k = 1.0 + vein - .12 * a + .10 * np.sin(t * 9 + np.sign(s))
        rim = np.clip((a - .93) * 14, 0, 1)[..., None] * .5
        return base * k[..., None] * (1 - rim) + srgb(140, 116, 66) * rim
    shape = lambda t: np.minimum(np.clip(.12 + (t - .05) * 6.5, .10, 1), np.clip((1 - t) * 6.0, 0, 1) ** .5) * (.88 + .12 * np.sin(np.pi * t))
    c.leaf(foot, 0.0, h - 14, w * .46, shape, paint, bend=0.0, fold=.30, clip=(x0 + 3, y0 + 3, x0 + w - 3, y0 + h - 3), rib=.075, rib_colour=srgb(158, 172, 96) if not dry else srgb(120, 92, 56), cut=cut)


def bamboo(c):
    s = Spray(c, 0, 9)
    s.x0, s.y0 = 1536, 0
    s.clip = (1539, 3, 2045, 509)
    tufts(s, 19, rosette(s, srgb(118, 138, 62), 78, 6.2, 9, droop=.55), 80, stem=1.6)


def main():
    c = Canvas(2048, 1024, 2)
    fan(c)
    blade(c, 1024, 0, 512, 1024, False)
    bamboo(c)
    blade(c, 1536, 512, 512, 512, True)
    colour, cover, normal = c.finish()
    save_png(OUT / 'garden_albedo.png', colour, cover)
    save_png(OUT / 'garden_normal.png', normal * .5 + .5)


if __name__ == '__main__':
    main()
