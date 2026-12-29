"""Paints the leaves of the plants of damp ground and shade: assets/models/scenery/trees/damp_{albedo,normal}.png,
2048 by 1024 (BOX in damp_plants.py has the same places):
  0..512      a taro leaf, 640 high, its stalk joins at (256, 450); below it an old yellow one, 384 by 384
  512..1024   an elephant-ear leaf (Alocasia), 640 high, stalk at (768, 500); below it 512 by 384: spare, a fern's young frond
  1024..1280  a frond of the wet-ditch fern (Christella): leaflets cut into lobes
  1280..1472  a frond of the sword fern (Nephrolepis): plain narrow leaflets
  1472..1600  a screwpine leaf, 1600..1664 a dry one
  1664..2048  upper half: seven screwpine leaves in a fan, for far off; lower half: the same, dry and hanging
Run as palm_maps.py is."""
from pathlib import Path
import numpy as np
from leafpaint import Canvas, srgb, save_png

OUT = Path(__file__).resolve().parents[3] / 'assets/models/scenery/trees'
rng = np.random.default_rng(411)


def ear(c, x0, y0, w, h, join, green, vein, lobe, point, wavy, old=False):
    """A heart-shaped leaf with two lobes behind the place its stalk joins (`join`, a share of its length from the back)."""
    L, W = h - 12.0, w * .5 - 8
    def profile(t):
        back = np.clip(t / join, 0, 1)
        front = np.clip((t - join) / (1 - join), 0, 1)
        a = lobe + (1 - lobe) * np.sin(back * np.pi * .5) ** .8
        b = np.clip(1 - front ** point, 0, 1) ** 1.05
        edge = 1 + wavy * np.sin(t * 23) + wavy * .6 * np.sin(t * 41 + 1)
        return np.where(t < join, a * np.clip(t * 16, 0, 1) ** .5, b) * edge
    def notch(t, s):
        gap = np.clip(1 - t / (join * .86), 0, 1) ** .75 * (.62 * lobe + .06) / np.clip(t * 16, .02, 1) ** .5
        keep = (np.abs(s) > gap) | (t > join * .86)
        if old:
            keep &= ~((np.abs(s) > .72) & (np.sin(t * 31 + np.sign(s) * 2) > .55))
        return keep
    def paint(t, s):
        x = s * W * profile(t)
        y = (t - join) * L
        ax = np.abs(x)
        # side veins leave the midrib and run forward; behind the stalk they spread from it into the lobes
        run = (y - ax * .55) / (L * .105)
        side = np.abs(run - np.round(run)) * L * .105
        lines = np.clip(1.5 - side / (1.4 + 1.0 * np.clip(1 - ax / W, 0, 1)), 0, 1) * (y > ax * .10)
        ang = np.arctan2(ax, -y + 1e-3)
        lobes = np.abs(ang - .52) * np.hypot(ax, y)
        lines = np.maximum(lines, np.clip(1.6 - lobes / 2.4, 0, 1) * (y < 0))
        ang2 = np.abs(ang - 1.05) * np.hypot(ax, y)
        lines = np.maximum(lines, .8 * np.clip(1.6 - ang2 / 1.8, 0, 1) * (y < 0))
        swell = .05 * np.cos(run * 2 * np.pi) * np.clip((y - ax * .1) / 30, 0, 1)
        k = 1.0 - swell + .10 * (t - .5) - .10 * np.abs(s) ** 4
        col = green * k[..., None]
        rim = np.clip((np.abs(s) - .955) * 30, 0, 1)[..., None] * .5
        col = col * (1 - rim) + vein * .8 * rim
        if old:
            burn = np.clip((np.abs(s) - .55 + .2 * np.sin(t * 17)) * 3, 0, 1)[..., None]
            col = col * (1 - burn) + srgb(126, 88, 48) * burn
        # round the place where the stalk joins, a pale star
        star = np.clip(1 - np.hypot(ax, y) / (L * .11), 0, 1) ** 1.5 * .55
        lines = np.clip(lines * .62 + star, 0, .9)[..., None]
        return (col * (1 - lines) + vein * lines).astype(np.float32)
    c.leaf((x0 + w * .5, y0 + h - 5.0), 0.0, L, W, profile, paint, fold=.16, clip=(x0 + 3, y0 + 3, x0 + w - 3, y0 + h - 3), veins=0.0, rib=.035, rib_colour=(vein * 1.05).astype(np.float32), cut=notch)
    # the quilted swelling between the veins, in the normal map alone
    ss = c.ss
    ys, xs = slice(int(y0 * ss), int((y0 + h) * ss)), slice(int(x0 * ss), int((x0 + w) * ss))
    gy, gx = np.mgrid[ys, xs] / ss
    x, y = gx - (x0 + w * .5), (y0 + h - 5.0 - join * L) - gy
    ax = np.abs(x)
    run = (y - ax * .55) / (L * .105)
    bump = .15 * np.sin(run * 2 * np.pi) * (y > ax * .1)
    n = c.normal[ys, xs]
    n[..., 0] += -bump * .5 * np.sign(x)
    n[..., 1] += bump
    n /= np.linalg.norm(n, axis=-1, keepdims=True)


def frond(c, x0, y0, w, h, pairs, half, lobed, green, along, slant, tip_pale=1.12, broken=.02):
    """A fern's frond: leaflets on both sides of a thin dark stalk, longest at `along` of its length."""
    foot, top = np.array([x0 + w * .5, y0 + h - 4.0]), y0 + 6.0
    L = foot[1] - top
    stalk = srgb(96, 84, 50)
    c.leaf(foot, 0.0, L, 3.4, lambda t: 1 - .75 * t, lambda t, s: np.broadcast_to(stalk, (*t.shape, 3)) * (1 - .4 * np.abs(s))[..., None], fold=.8, clip=(x0 + 2, y0 + 2, x0 + w - 2, y0 + h - 2))
    order = [(k, side) for k in range(pairs) for side in (-1, 1)]
    for k, side in order:
        f = .10 + .89 * ((k + .5 + .16 * side) / pairs)
        grow = np.interp(f, [.08, along * .55, along, .72, .92, 1], [.42, .86, 1, .74, .26, .05]) ** .95
        size = (w * .5 - 5) / np.sin(slant) * grow * rng.uniform(.93, 1.0)
        if rng.random() < broken:
            size *= rng.uniform(.3, .6)
        tone = green * rng.uniform(.86, 1.13) * (1 + (tip_pale - 1) * f) * np.array([rng.uniform(.95, 1.1), 1, .95])
        count = max(int(size / 7.5), 3)
        def shape(t, count=count):
            a = np.minimum(np.clip(t * 9 + .45, 0, 1), np.clip((1 - t) * 1.9, 0, 1) ** .75)
            return a * (1 - lobed * (.5 - .5 * np.cos(t * count * 2 * np.pi)) ** 1.6)
        def paint(t, s, tone=tone, count=count):
            k = 1 + .12 * np.cos(t * count * 2 * np.pi) - .18 * np.abs(s) + .08 * np.sign(s)
            return (tone * k[..., None]).astype(np.float32)
        c.leaf((foot[0] + side * 1.0, foot[1] - f * L), side * slant, size, half * (.55 + .45 * grow), shape, paint, bend=-side * rng.uniform(.02, .09), fold=.30, tilt=(rng.normal(0, .14), rng.normal(0, .14)), clip=(x0 + 2, y0 + 2, x0 + w - 2, y0 + h - 2), rib=.12, rib_colour=(tone * 1.22).astype(np.float32))


def strap(c, foot, angle, L, half, tone, clip, dry=False, bend=0.0):
    """One screwpine leaf: two stiff halves about a pale rib, prickles along both edges and a long thin tip."""
    teeth = max(int(L / 12), 10)
    shape = lambda t: np.minimum(np.clip(.72 + t * 2, 0, 1), np.clip((1 - t) * 1.55, 0, 1) ** .8) * (1 - .13 * np.modf(t * teeth)[0])
    def paint(t, s):
        k = 1.0 - .10 * np.abs(s) + .13 * np.sign(s) + .05 * np.sin(s * 19)
        col = tone * k[..., None]
        rim = np.clip((np.abs(s) - .86) * 9, 0, 1)[..., None] * .45
        tip = np.clip((t - .86) * 6, 0, 1)[..., None] * .7
        col = col * (1 - rim) + srgb(176, 178, 116) * rim
        return (col * (1 - tip) + srgb(140, 118, 74) * tip).astype(np.float32)
    c.leaf(foot, angle, L, half, shape, paint, bend=bend, fold=.62, clip=clip, rib=.13, rib_colour=(tone * 1.35).astype(np.float32))


def fan(c, x0, y0, w, h, dry):
    clip = (x0 + 3, y0 + 3, x0 + w - 3, y0 + h - 3)
    green = srgb(142, 120, 82) if dry else srgb(96, 122, 72)
    for k in [0, 6, 1, 5, 2, 4, 3]:
        a = (k - 3) / 3 * .62 + rng.normal(0, .03)
        L = (h - 14) * (1 - .10 * abs(k - 3) / 3) * rng.uniform(.9, 1)
        strap(c, (x0 + w * .5 + (k - 3) * 7, y0 + h - 6.0), a, L, 20, green * rng.uniform(.8, 1.14), clip, dry, bend=(k - 3) * .035)


def main():
    c = Canvas(2048, 1024, 2)
    ear(c, 0, 0, 512, 640, .30, srgb(74, 124, 48), srgb(168, 194, 122), .60, 1.75, .012)
    ear(c, 0, 640, 384, 384, .30, srgb(142, 134, 64), srgb(166, 156, 96), .60, 1.75, .02, old=True)
    ear(c, 512, 0, 512, 640, .22, srgb(74, 118, 48), srgb(146, 176, 100), .52, 1.95, .022)
    frond(c, 1024, 0, 256, 1024, 28, 19, .40, srgb(88, 124, 48), .42, np.radians(74))
    frond(c, 1280, 0, 192, 1024, 44, 12.5, .05, srgb(82, 120, 44), .45, np.radians(82))
    strap(c, (1536, 1019), 0.0, 1012, 60, srgb(96, 122, 72), (1474, 2, 1598, 1022))
    strap(c, (1632, 1019), 0.0, 1012, 28, srgb(146, 124, 84), (1602, 2, 1662, 1022), dry=True)
    fan(c, 1664, 0, 384, 512, False)
    fan(c, 1664, 512, 384, 512, True)
    colour, cover, normal = c.finish()
    save_png(OUT / 'damp_albedo.png', colour, cover)
    save_png(OUT / 'damp_normal.png', normal * .5 + .5)


if __name__ == '__main__':
    main()
