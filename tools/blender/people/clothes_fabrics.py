"""The cloth itself: weaves of colour, checks, stripes, prints, borders (contract: pax/CONTRACT.md A2b). All drawn here, no pictures of others.

  blender --background --factory-startup --python tools/blender/people/clothes_fabrics.py [-- --only=name,name] [--sheet=<file.jpg>]

Writes assets/models/passengers/fabrics/<nn>_<name>.webp (1024 x 1024, tiling; alpha 1 = takes the person's colour, painted
neutral about 230; alpha 0 = as painted) and fabrics.json in layer order. Then tools/pack_people.gd.
Shirt cloth is .32 x .32 m; saris, mundus and shawls have their whole height with the woven borders along v (v = 0 the hem).
"""
import bpy, sys, os, json, math
from pathlib import Path
import numpy as np
HERE = Path(__file__).resolve().parent; OUT = HERE.parents[2] / 'assets' / 'models' / 'passengers' / 'fabrics'
N, S = 1024, 2                       # texels, drawn finer and brought down
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
arg = lambda n, d=None: next((a.split('=', 1)[1] if '=' in a else True for a in ARGS if a.split('=')[0] == '--' + n), d)
rgb = lambda h: np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255.
GOLD, GOLD2 = rgb('b8924a'), rgb('d9bd7c')
st = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))

class Cloth:
    """A tile of size (w, h) metres: `tone` the person's colour (1 = as given), over it paint with its own colour."""
    def __init__(self, name, w, h, seed=0, slub=.05, **facts):
        self.name, self.w, self.h, self.facts = name, w, h, facts; n = N * S; self.r = np.random.default_rng(100 + seed)
        self.u, self.v = np.meshgrid((np.arange(n) + .5) / n * w, (np.arange(n) + .5) / n * h); self.tone = np.ones((n, n)); self.paint = np.zeros((n, n, 3)); self.cover = np.zeros((n, n))
        # threads are never quite even: long flecks along both ways
        if slub:
            for ax, long_ in ((0, 24), (1, 24)):
                k = self.r.normal(size=(n // 2, n // long_) if ax == 0 else (n // long_, n // 2)); big = np.repeat(np.repeat(k, 2 if ax == 0 else long_, 0), long_ if ax == 0 else 2, 1); big = big[:n, :n]; big = np.pad(big, ((0, n - big.shape[0]), (0, n - big.shape[1])), 'wrap')
                m = long_ // 2; q = np.cumsum(np.concatenate([big, np.take(big, range(m), 1 if ax == 0 else 0)], 1 if ax == 0 else 0), 1 if ax == 0 else 0); a = np.roll(q, -m, 1 if ax == 0 else 0); d = (a - q); d = d[:n, :n] / m; d[np.abs(d) > 4] = 0; self.tone *= 1 + min(slub, .05) * .22 * d     # (hardly: the threads themselves are the weave layer's)
    def lay(self, mask, colour=None, tone=None):
        """Paint of its own colour (colour), or the person's colour darker or lighter (tone)."""
        m = np.clip(mask, 0, 1)
        if tone is not None: self.tone *= 1 - m + m * tone; self.cover *= 1 - m
        else: self.paint = self.paint * (1 - m[..., None]) + np.asarray(colour) * m[..., None]; self.cover = self.cover * (1 - m) + m
    # lines across the tile: positions and widths in metres, wrapped
    def lines(self, axis, at, wide, soft=.0003):
        c, L = (self.u, self.w) if axis == 'u' else (self.v, self.h); m = np.zeros_like(c)
        for p in np.atleast_1d(at): d = np.abs((c - p + L / 2) % L - L / 2); m = np.maximum(m, st(wide / 2 + soft, wide / 2 - soft, d))
        return m
    def band(self, a, b, soft=.0004): return st(a - soft, a + soft, self.v) * st(b + soft, b - soft, self.v)
    def grid(self, nu, nv, shift=True, jitter=0.0, area=(0, 1)):
        out = []
        for j in range(nv):
            for i in range(nu): out.append((((i + (.5 if shift and j % 2 else 0) + .25) / nu) * self.w + self.r.normal() * jitter, (area[0] + (j + .5) / nv * (area[1] - area[0])) * self.h + self.r.normal() * jitter))
        return out
    def scatter(self, count, apart):
        out = []
        for _ in range(count * 60):
            p = self.r.random(2) * (self.w, self.h)
            if all(math.hypot((p[0] - q[0] + self.w / 2) % self.w - self.w / 2, (p[1] - q[1] + self.h / 2) % self.h - self.h / 2) > apart for q in out): out.append(tuple(p))
            if len(out) == count: break
        return out
    def stamp(self, places, size, shape, turns=None):
        """shape(x, y) -> distance inside (positive in the figure), x, y in units of size. Returns the mask."""
        n = N * S; m = np.zeros((n, n)); px, py = self.w / n, self.h / n; ku, kv = int(size * 1.3 / px) + 2, int(size * 1.3 / py) + 2
        for k, (a, b) in enumerate(places):
            t = turns[k] if turns is not None else 0; i0, j0 = int(a / px), int(b / py); I = np.arange(i0 - ku, i0 + ku + 1); J = np.arange(j0 - kv, j0 + kv + 1); X, Y = np.meshgrid((I + .5) * px - a, (J + .5) * py - b); c, s = math.cos(t), math.sin(t); d = shape((X * c + Y * s) / size, (-X * s + Y * c) / size) * size
            ix = np.ix_(J % n, I % n); m[ix] = np.maximum(m[ix], st(-.0004, .0004, d))
        return m
    def picture(self):
        t = self.tone / self.tone[self.cover < .5].mean() if (self.cover < .5).any() else self.tone; base = np.repeat(np.clip(t * 230 / 255., 0, 1)[..., None], 3, 2) if self.facts.get('level', True) else np.repeat(np.clip(self.tone * 230 / 255., 0, 1)[..., None], 3, 2)
        c = self.cover[..., None]; a = np.concatenate([base * (1 - c) + self.paint * c, 1 - c], 2); return a.reshape(N, S, N, S, 4).mean((1, 3))

# figures, in units of their size: positive inside
disc = lambda r=1.0: lambda x, y: r - np.hypot(x, y)
def petals(k=5, inner=.35, deep=.45, turn=0.0): return lambda x, y: (inner + (1 - inner) * np.abs(np.cos(k / 2 * (np.arctan2(y, x) + turn))) ** deep) - np.hypot(x, y)
leaf = lambda w=.35: lambda x, y: np.minimum(w * (1 - y ** 2) - np.abs(x), 1 - np.abs(y))
def paisley(x, y): r = np.hypot(x - .05, y + .25); a = .55 - r; bend = x - .55 * np.clip(y, 0, 1) ** 2; b = np.minimum(.42 * (1 - np.clip(y, -.2, 1)) ** .8 - np.abs(bend), np.minimum(1 - y, y + .25)); return np.maximum(a, b)
diamond = lambda a=.7: lambda x, y: 1 - np.abs(x) / a - np.abs(y)
def sprig(x, y): return np.maximum.reduce([.055 - np.abs(x) + np.minimum(0, .8 - np.abs(y)) * 9] + [leaf(.5)(((x - c) * math.cos(t) + (y - d) * math.sin(t)) * 2.3, (-(x - c) * math.sin(t) + (y - d) * math.cos(t)) * 2.3) * .43 for c, d, t in ((0, .62, 0), (.33, .2, -.9), (-.33, .02, .9), (.3, -.35, -.9))])

def border(c, wide, colour, edge=GOLD, both=True, motif=None):
    """A woven border at the hem and at the other selvedge, with its fine lines of thread."""
    sides = [0, 1] if both else [0]
    for s in sides:
        a = (lambda x: x) if s == 0 else (lambda x: c.h - x); lo, hi = sorted((a(0), a(wide))); c.lay(c.band(lo - .01, hi), colour)
        for p, w in ((wide, .003), (wide + .006, .0012), (.004, .002)): lo, hi = sorted((a(p - w), a(p))); c.lay(c.band(lo, hi), edge)
        if motif is not None: n = max(4, int(c.w / (wide * .8))); c.lay(c.stamp([((i + .5) / n * c.w, a(wide * .52)) for i in range(n)], wide * .26, motif), edge)

DROP = 1.15
def shirt_plain(): return Cloth('shirt_plain', .32, .32, 1, .07, weave=0, sheen=.05, rough=.85, through=.25)
def shirt_check_small():
    c = Cloth('shirt_check_small', .32, .32, 2, .06, weave=0, sheen=.05, rough=.85, through=.2); k = np.arange(32) * .01
    for ax in 'uv': c.lay(c.lines(ax, k, .0022, .0004) * .75, tone=.70)
    return c
def shirt_check_large():
    c = Cloth('shirt_check_large', .32, .32, 3, .06, weave=0, sheen=.05, rough=.85, through=.2); k = np.arange(8) * .04
    for ax in 'uv': c.lay(c.lines(ax, k, .012, .0005) * .5, tone=.62); c.lay(c.lines(ax, k + .02, .0016) * .8, rgb('ece8dc')); c.lay(c.lines(ax, k + .010, .0010) * .7, tone=.5)
    return c
def shirt_stripe():
    c = Cloth('shirt_stripe', .32, .32, 4, .05, weave=0, sheen=.06, rough=.82, through=.2); c.lay(c.lines('u', np.arange(40) * .008, .0014) * .8, tone=.58); return c
def shirt_stripe_wide():
    c = Cloth('shirt_stripe_wide', .32, .32, 5, .05, weave=0, sheen=.06, rough=.82, through=.2); k = np.arange(16) * .02
    c.lay(c.lines('u', k, .0036) * .7, tone=.66); c.lay(c.lines('u', k + .004, .0008) * .8, tone=.5); c.lay(c.lines('u', k + .012, .0012) * .7, rgb('f0ece2')); return c
def shirt_print():
    c = Cloth('shirt_print', .32, .32, 6, .05, weave=0, sheen=.05, rough=.84, through=.2); p = c.scatter(90, .024); c.lay(c.stamp(p, .009, sprig, c.r.random(len(p)) * 6.28) * .85, tone=.62); q = c.scatter(120, .02); c.lay(c.stamp(q, .0016, disc()), rgb('efe9dd')); return c
def mundu(name, seed, stripes, sheen=.08):
    c = Cloth(name, .575, DROP, seed, .035, weave=0, sheen=sheen, rough=.9, through=.35)
    for a, b, col in stripes: c.lay(c.band(a, b), col); c.lay(c.band(DROP - b, DROP - a), col)
    return c
def lungi_check():
    c = Cloth('lungi_check', .48, DROP, 11, .07, weave=5, sheen=.03, rough=.9, through=.15); k = np.arange(6) * .08; kv = np.arange(14) * DROP / 14
    for ax, q in (('u', k), ('v', kv)): c.lay(c.lines(ax, q, .030, .0005) * .55, tone=.5); c.lay(c.lines(ax, q + .038, .003) * .85, rgb('e6e0d0')); c.lay(c.lines(ax, q + .046, .0014) * .8, tone=.45)
    return c
def lungi_stripe():
    c = Cloth('lungi_stripe', .48, DROP, 12, .07, weave=5, sheen=.03, rough=.9, through=.15); k = np.arange(12) * .04; c.lay(c.lines('u', k, .012, .0006) * .6, tone=.55); c.lay(c.lines('u', k + .018, .0022) * .8, rgb('ddd6c4')); return c
def sari_buta():
    c = Cloth('sari_buta', .575, DROP, 13, .07, weave=5, sheen=.18, rough=.75, through=.12); p = c.grid(8, 14, area=(.08, .92)); c.lay(c.stamp(p, .0085, paisley) * .92, rgb('d8c08e')); c.lay(c.stamp(p, .0028, disc()), tone=.7); border(c, .05, rgb('7a5a2c') * .9, GOLD2, motif=diamond(.8)); return c
def sari_floral():
    c = Cloth('sari_floral', .575, DROP, 14, .03, weave=6, sheen=.12, rough=.72, through=.3); p = c.scatter(120, .055); t = c.r.random(len(p)) * 6.28
    c.lay(c.stamp([(a + .013 * math.cos(q), b + .013 * math.sin(q)) for (a, b), q in zip(p, t)], .012, leaf(.4), t - 1.57) * .8, tone=.55); c.lay(c.stamp(p, .012, petals(5), t) * .95, rgb('e4cfc0')); c.lay(c.stamp(p, .0035, disc()), rgb('b06a50')); q = c.scatter(260, .03); c.lay(c.stamp(q, .0022, disc()) * .8, rgb('e8dccb')); border(c, .035, rgb('3c3440'), rgb('c9b58c')); return c
def sari_check():
    c = Cloth('sari_check', .60, DROP, 15, .09, weave=5, sheen=.06, rough=.88, through=.2); k = np.arange(12) * .05; kv = np.arange(23) * .05
    for ax, q in (('u', k), ('v', kv)): c.lay(c.lines(ax, q, .0022) * .8, rgb('e2d6b8')); c.lay(c.lines(ax, q + .005, .001) * .6, tone=.6)
    border(c, .06, rgb('5a2630'), GOLD2); return c
def sari_plain():
    c = Cloth('sari_plain', .575, DROP, 16, .05, weave=6, sheen=.16, rough=.7, through=.25); border(c, .045, rgb('a58448'), GOLD2, motif=petals(6)); return c
def sari_silk():
    c = Cloth('sari_silk', .575, DROP, 17, .05, weave=3, sheen=.55, rough=.5, through=.05); p = c.grid(6, 9, area=(.13, .9)); c.lay(c.stamp(p, .011, petals(8, .3, .7)), GOLD); c.lay(c.stamp(p, .0035, disc()), tone=.7); border(c, .085, GOLD * .85, GOLD2, motif=paisley); return c
def kurta_flowers():
    c = Cloth('kurta_flowers', .40, .40, 18, .05, weave=0, sheen=.05, rough=.85, through=.2); p = c.scatter(110, .028); t = c.r.random(len(p)) * 6.28; c.lay(c.stamp([(a + .006 * math.cos(q), b + .006 * math.sin(q)) for (a, b), q in zip(p, t)], .007, leaf(.38), t - 1.57) * .85, tone=.55); c.lay(c.stamp(p, .0058, petals(5), t), rgb('e8dcc6')); c.lay(c.stamp(p, .0017, disc()), rgb('b9853f')); return c
def kurta_block():
    c = Cloth('kurta_block', .40, .40, 19, .06, weave=0, sheen=.04, rough=.87, through=.2); p = c.grid(8, 10); c.lay(c.stamp(p, .0135, paisley, [.3] * len(p)) * .9, rgb('e4d5b4')); c.lay(c.stamp(p, .0068, paisley, [.3] * len(p)), rgb('8c3f2e')); q = [(a + .025, b) for a, b in p]; c.lay(c.stamp(q, .0022, disc()), rgb('e4d5b4')); c.w = c.h = .28; return c
def kurta_trellis():
    c = Cloth('kurta_trellis', .40, .40, 20, .05, weave=0, sheen=.05, rough=.85, through=.2); f = 2 * np.pi / .05; w = np.abs(np.cos(c.u * f / 2) * np.cos(c.v * f / 2)); c.lay(st(.10, .04, w) * .8, tone=.62); p = [((i + .5 * (1 + 0)) * .05, (j + .5) * .05) for i in range(8) for j in range(8)]; c.lay(c.stamp([(a - .025, b - .025) for a, b in p], .0062, petals(4, .4)), rgb('e7dcc8')); c.w = c.h = .17; return c
def kurta_dots():
    c = Cloth('kurta_dots', .32, .32, 21, .05, weave=0, sheen=.06, rough=.84, through=.2); c.lay(c.stamp(c.grid(20, 24), .0021, disc()), rgb('eee6d6')); return c
def handloom(): return Cloth('handloom', .40, .40, 22, .16, weave=5, sheen=.04, rough=.9, through=.2)
def dupatta():
    c = Cloth('dupatta', .40, .90, 23, .05, weave=6, sheen=.10, rough=.75, through=.5); border(c, .022, rgb('a88a52'), GOLD2); c.lay(c.stamp(c.grid(5, 11, area=(.05, .95)), .0036, diamond(.8)) * .9, rgb('d4bf90')); return c
def dupatta_dyed():
    c = Cloth('dupatta_dyed', .40, .90, 24, .05, weave=6, sheen=.08, rough=.78, through=.5); p = c.scatter(150, .035); m = c.stamp(p, .009, disc()) - c.stamp(p, .006, disc()); c.lay(m * .75, rgb('efe6d2')); c.lay(c.stamp(p, .002, disc()) * .8, rgb('efe6d2')); c.lay(c.band(-.01, .035) * .8, tone=.55); c.lay(c.band(.865, .91) * .8, tone=.55); return c
def twill(): return Cloth('twill', .32, .32, 25, .05, weave=1, sheen=.05, rough=.8, through=0)
def denim(): return Cloth('denim', .32, .32, 26, .14, weave=4, sheen=.02, rough=.9, through=0)
def knit(): return Cloth('knit', .32, .32, 27, .03, weave=2, sheen=.03, rough=.9, through=.1)
def knit_stripe():
    c = Cloth('knit_stripe', .32, .32, 28, .03, weave=2, sheen=.03, rough=.9, through=.1); k = np.arange(8) * .04; c.lay(c.lines('v', k, .012), tone=.55); c.lay(c.lines('v', k + .011, .002), rgb('ece8de')); return c
def uniform_check():
    c = Cloth('uniform_check', .32, .32, 29, .05, weave=0, sheen=.04, rough=.86, through=.15); k = np.arange(20) * .016
    for ax in 'uv': c.lay(c.lines(ax, k, .006, .0004) * .5, tone=.62)
    return c
def crepe(): return Cloth('crepe', .32, .32, 30, .03, weave=6, sheen=.10, rough=.75, through=.05)
def satin(): return Cloth('satin', .32, .32, 31, .03, weave=3, sheen=.35, rough=.55, through=.05)

ALL = [shirt_plain, shirt_check_small, shirt_check_large, shirt_stripe, shirt_stripe_wide, shirt_print,
    lambda: mundu('mundu_line', 7, [(.004, .0105, rgb('7a2f33')), (.0135, .0155, rgb('7a2f33'))]), lambda: mundu('mundu_gold', 8, [(.003, .016, GOLD), (.019, .021, GOLD2)], .15),
    lambda: mundu('mundu_green', 9, [(.004, .012, rgb('34503c')), (.015, .017, rgb('b8924a'))]), lambda: mundu('kasavu', 10, [(.002, .038, GOLD), (.043, .046, GOLD2)], .2),
    lungi_check, lungi_stripe, sari_buta, sari_floral, sari_check, sari_plain, sari_silk, kurta_flowers, kurta_block, kurta_trellis, kurta_dots, handloom, dupatta, dupatta_dyed, twill, denim, knit, knit_stripe, uniform_check, crepe, satin]

if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True); (OUT / '.gdignore').touch(); rows = []; seen = []; only = arg('only') and arg('only').split(',')
    sc = bpy.context.scene; f = sc.render.image_settings; f.file_format = 'WEBP'; f.color_mode = 'RGBA'; f.quality = 95; sc.view_settings.view_transform = 'Raw' if 'Raw' in [v.name for v in sc.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Standard'
    for i, fn in enumerate(ALL):
        c = fn(); q = c.facts; file = '%02d_%s.webp' % (i, c.name); rows.append({'name': c.name, 'file': file, 'size': [c.w, c.h], 'offset': [0, 0], 'sheen': q['sheen'], 'rough': q['rough'], 'weave': q['weave'], 'through': q['through']})
        if only and c.name not in only: continue
        a = c.picture().astype(np.float32); im = bpy.data.images.new(c.name, N, N, alpha=True); im.colorspace_settings.name = 'Non-Color'; im.alpha_mode = 'CHANNEL_PACKED'; im.pixels.foreach_set(a.ravel()); im.file_format = 'WEBP'; im.filepath_raw = str(OUT / file); im.save(quality=95); bpy.data.images.remove(im); seen.append(a)
        k = a[..., 3] > .9; print('FABRIC %02d %-18s tinted part %.0f%%, mean %.0f' % (i, c.name, 100 * k.mean(), 255 * a[..., :3][k].mean()), flush=True)
    (OUT / 'fabrics.json').write_text(json.dumps(rows, indent=1), newline='\n')
    if arg('sheet'):
        T = np.array([.45, .62, .75]); w = 8; h = -(-len(seen) // w); big = np.zeros((h * 260, w * 260, 4), np.float32); big[..., 3] = 1
        for k, a in enumerate(seen): b = a[:1024, :1024].reshape(256, 4, 256, 4, 4).mean((1, 3)); y, x = (h - 1 - k // w) * 260, (k % w) * 260; big[y:y + 256, x:x + 256, :3] = b[..., :3] * (1 - b[..., 3:] + b[..., 3:] * T)
        im = bpy.data.images.new('sheet', big.shape[1], big.shape[0]); im.pixels.foreach_set(big.ravel()); im.file_format = 'JPEG'; im.filepath_raw = arg('sheet'); im.save()
