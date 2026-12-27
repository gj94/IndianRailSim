"""The textures of chaos mode's water, mud, earth and gauge post, computed (docs/chaos-nature.md). No photographs.

    C:\\TrainGameTTS\\venv\\Scripts\\python.exe tools/chaos-textures/make_textures.py

flood_noise.png  256: the water's ripples: r, g slope of a seamless field, b its height, a a finer field (foam, leaves)
mud.png          512: a patch of silt left behind: colour, cover in alpha, ragged at its edge
mud_orm.png      512: the same patch's occlusion, roughness, metal (wet in the hollows)
scar.png         512x1024: fresh earth down a bank: colour and cover, top to toe
gauge.png        64x512: the marked post: centimetres over and under the rail
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "textures", "chaos")
os.makedirs(OUT, exist_ok=True)


def field(shape, rng, slope, lo=1.0, hi=1e9):
    """Seamless noise: a spectrum falling as 1 / f^slope between lo and hi cycles a tile."""
    fy = np.fft.fftfreq(shape[0]) * shape[0]; fx = np.fft.rfftfreq(shape[1]) * shape[1]
    f = np.hypot(fy[:, None], fx[None, :]); a = np.where((f >= lo) & (f <= hi), np.maximum(f, 1) ** -slope, 0)
    y = np.fft.irfft2(a * np.exp(2j * np.pi * rng.random(a.shape)), shape)
    return y / y.std()


def u(x, k=2.6): return np.clip(x / (2 * k) + .5, 0, 1)
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def save(name, *c, mode): Image.fromarray(np.round(np.clip(np.dstack(c), 0, 1) * 255).astype(np.uint8), mode).save(os.path.join(OUT, name), optimize=True)


rng = np.random.default_rng(71)
h = field((256, 256), rng, 1.35, 3, 40); gx = np.roll(h, -1, 1) - np.roll(h, 1, 1); gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
save("flood_noise.png", u(gx / gx.std(), 3.2), u(gy / gy.std(), 3.2), u(h), u(field((256, 256), rng, .9, 6, 90)), mode="RGBA")

N = 512; v, w = np.mgrid[0:N, 0:N] / (N - 1) * 2 - 1
a = field((N, N), rng, 1.6, 1, 60); b = field((N, N), rng, 1.0, 5, 200); c = field((N, N), rng, 1.9, 2, 24)
edge = np.minimum(1 - np.abs(w), (1 - np.abs(v)) * 1.0)
cover = step(.0, .30, edge + .07 * a) * np.clip(.62 + .22 * a + .16 * b, .12, 1) * step(0, .05, edge)
tone = .5 + .16 * c + .10 * b
base = np.array([.40, .285, .19]); dark = np.array([.23, .165, .115])
rgb = [np.clip(dark[k] + (base[k] - dark[k]) * tone * 1.3, 0, 1) for k in range(3)]
save("mud.png", *rgb, cover * .92, mode="RGBA")
wet = step(-.4, 1.2, -c + .3 * a)
save("mud_orm.png", np.ones((N, N)), .78 - .42 * wet, np.zeros((N, N)), mode="RGB")

H = 1024; v, w = np.mgrid[0:H, 0:N].astype(float); v /= H - 1; w = w / (N - 1) * 2 - 1
a = field((H, N), rng, 1.7, 1, 40); b = field((H, N), rng, .9, 8, 220)
run = np.abs(np.fft.irfft2(np.fft.rfft2(field((H, N), rng, .6, 6, 200)) * np.exp(-(np.fft.fftfreq(H)[:, None] * 70) ** 2), (H, N)))
run = (run - run.mean()) / run.std()
half = .34 + .42 * v ** .8                                          # narrow where it broke away, wide at the toe
cover = step(-.10, .10, half - np.abs(w) + .10 * a + .035 * b) * step(0, .07, v + .03 * a) * step(0, .10, 1 - v)
tone = np.clip(.52 + .10 * run + .16 * b + .15 * a, 0, 1)
red = np.array([.56, .285, .16]); deep = np.array([.27, .12, .07])
rgb = [deep[k] + (red[k] - deep[k]) * tone for k in range(3)]
pale = step(1.1, 2.0, field((H, N), rng, 1.2, 10, 60))[..., None] * .5; rgb = np.dstack(rgb) * (1 - pale) + np.array([.62, .50, .36]) * pale
save("scar.png", rgb[..., 0], rgb[..., 1], rgb[..., 2], cover, mode="RGBA")

im = Image.new("RGB", (64 * 4, 512 * 4), (232, 230, 222)); d = ImageDraw.Draw(im)
font = ImageFont.load_default(size=74)
# 512 px = 1.6 m of post: +0.6 m at the top, -1.0 m at the foot, the rail's top at 0.
y = lambda cm: (60 - cm) / 160 * 2048
for cm in range(-100, 60, 10):
    if (cm // 10) % 2 == 0: d.rectangle([0, y(cm + 10), 70, y(cm)], fill=(20, 20, 22))
    for k in range(2, 10, 2): d.line([70, y(cm + k), 104, y(cm + k)], fill=(20, 20, 22), width=7)
    if cm % 20 == 0:
        t = "%d" % abs(cm); col = (190, 24, 20) if cm >= 0 else (20, 20, 22)
        d.text((250 - d.textlength(t, font=font), y(cm) - 86), t, fill=col, font=font); d.line([70, y(cm), 256, y(cm)], fill=col, width=10 if cm else 22)
g = np.asarray(im.resize((64, 512), Image.LANCZOS)).astype(float) / 255
st = u(field((512, 64), rng, 1.3, 2, 30))[..., None]; low = np.linspace(0, 1, 512)[:, None, None]
g = g * (1 - .25 * st) * (1 - low * .35 * np.array([.4, .8, 1.0]))
Image.fromarray((g * 255).astype(np.uint8)).save(os.path.join(OUT, "gauge.png"), optimize=True)
for f in sorted(os.listdir(OUT)):
    if f.endswith(".png"): print(f, Image.open(os.path.join(OUT, f)).size, os.path.getsize(os.path.join(OUT, f)) // 1024, "KB")

# bark.png: old fissured bark, a metre round by a metre along (v), grey: the tree's own colour is on its corners.
N = 512; r2 = np.random.default_rng(12)
yy, xx = np.mgrid[0:N, 0:N] / N
warp = field((N, N), r2, 1.6, 1, 24); fine = field((N, N), r2, .7, 20, 200)
def ridges(across, along, seed):
    """Long cells: how far to the nearest crack, seamless."""
    q = np.random.default_rng(seed); best = np.full((N, N), 9.0); second = np.full((N, N), 9.0)
    X = xx + .012 * warp; Y = yy + .05 * np.roll(warp, 200, 0)
    for i in range(across):
        for j in range(along):
            cx = (i + q.random()) / across; cy = (j + q.random()) / along
            dx = np.abs(X - cx); dx = np.minimum(dx, 1 - dx) * across; dy = np.abs(Y - cy) % 1; dy = np.minimum(dy, 1 - dy) * along
            d = np.hypot(dx, dy); second = np.where(d < best, best, np.minimum(second, d)); best = np.minimum(best, d)
    return second - best
plate = step(.02, .34, ridges(17, 5, 3)) * .75 + step(.02, .3, ridges(34, 11, 5)) * .25
tone = np.clip(.34 + .62 * plate + .05 * fine + .05 * warp, 0, 1)
lichen = step(.9, 1.7, np.roll(warp, 77, 1))[..., None] * .35
colour = tone[..., None] * np.array([1.0, .96, .90]) * (1 - lichen) + lichen * np.array([.86, .92, .84]) * (.6 + .4 * tone[..., None])
Image.fromarray(np.round(np.clip(colour, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "bark.png"), optimize=True)
gx = (np.roll(plate + .06 * fine, -1, 1) - np.roll(plate + .06 * fine, 1, 1)) * 1.6; gy = (np.roll(plate + .06 * fine, -1, 0) - np.roll(plate + .06 * fine, 1, 0)) * 1.6
nz = 1 / np.sqrt(1 + gx ** 2 + gy ** 2); save("bark_nor.png", .5 - .5 * gx * nz, .5 + .5 * gy * nz, .5 + .5 * nz, mode="RGB")
