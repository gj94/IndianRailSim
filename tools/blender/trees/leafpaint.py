"""Paints leaves into texture maps with numpy alone (no pictures from outside).

A Canvas holds colour, cover and a tangent-space normal at several samples a pixel. `leaf` stamps one
leaf: a curved midrib, a width along it, a fold about the midrib, its own colour. Used by palm_maps.py and
twig_maps.py; run with Blender's own Python, which has numpy:
  "C:/Program Files/Blender Foundation/Blender 5.2/5.2/python/bin/python.exe" tools/blender/trees/<script>.py
"""
import struct
import zlib
import numpy as np


def srgb(r, g, b):
    return np.array([r, g, b], dtype=np.float32) / 255.0


class Canvas:
    def __init__(self, w, h, ss=3):
        self.w, self.h, self.ss = w, h, ss
        self.colour = np.zeros((h * ss, w * ss, 3), np.float32)
        self.cover = np.zeros((h * ss, w * ss), np.float32)
        self.normal = np.zeros((h * ss, w * ss, 3), np.float32)
        self.normal[..., 2] = 1.0

    def leaf(self, base, angle, length, half_width, profile, colour, bend=0.0, fold=.4, tilt=(0.0, 0.0), clip=None, veins=0.0, vein_count=9, rib=.10, rib_colour=None, cut=None, wrap=False, torn=None):
        """base x, y in pixels (y down); angle 0 points up the picture, clockwise; bend: how far the tip
        leaves the straight line, as a share of the length; clip x0, y0, x1, y1 in pixels."""
        ss = self.ss
        x, y = base
        L, W = float(length), float(half_width)
        d = np.array([np.sin(angle), -np.cos(angle)])
        p = np.array([-d[1], d[0]])  # to the right of the direction of growth
        reach = abs(bend) * L + W + 2
        ends = np.array([[x, y], [x + d[0] * L, y + d[1] * L]])
        x0, y0 = np.floor(ends.min(0) - reach).astype(int)
        x1, y1 = np.ceil(ends.max(0) + reach).astype(int)
        cx0, cy0, cx1, cy1 = clip if clip is not None else (0, 0, self.w, self.h)
        if not wrap:
            x0, x1 = max(x0, cx0), min(x1, cx1)
        y0, y1 = max(y0, cy0), min(y1, cy1)
        if x1 <= x0 or y1 <= y0:
            return
        gx = (np.arange(x0 * ss, x1 * ss) + .5) / ss - x
        gy = (np.arange(y0 * ss, y1 * ss) + .5) / ss - y
        gx, gy = np.meshgrid(gx, gy)
        t = (gx * d[0] + gy * d[1]) / L
        q = gx * p[0] + gy * p[1] - bend * L * np.clip(t, 0, 1) ** 2
        inside = (t > 0) & (t < 1)
        tc = np.clip(t, 0, 1)
        width = W * profile(tc)
        s = q / np.maximum(width, 1e-3)
        mask = inside & (np.abs(s) < 1)
        if cut is not None:
            mask &= cut(tc, s)
        if not mask.any():
            return
        c = colour(tc, s)
        a = np.abs(s)
        slope = np.sign(s) * fold * np.clip(a * 6, 0, 1)
        if veins:
            slope_t = veins * np.sin((tc * vein_count - a * .9) * 2 * np.pi)
            c = c * (1.0 + .25 * veins * np.cos((tc * vein_count - a * .9) * 2 * np.pi))[..., None]
        else:
            slope_t = 0.0
        if rib_colour is not None:
            on = np.clip(1.0 - a * width / np.maximum(rib * W, .3), 0, 1)[..., None]
            c = c * (1 - on) + rib_colour * on
        # leaf space (right, along, out) to picture space (x right, y up)
        nr = slope + tilt[0]
        nt = slope_t + tilt[1]
        n = np.stack([nr * p[0] + nt * d[0], -(nr * p[1] + nt * d[1]), np.ones_like(nr)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        rows = np.arange(y0 * ss, y1 * ss)
        cols = np.arange(x0 * ss, x1 * ss)
        if wrap:
            span = (cx1 - cx0) * ss
            cols = (cols - cx0 * ss) % span + cx0 * ss
        iy, ix = np.nonzero(mask)
        ry, rx = rows[iy], cols[ix]
        self.colour[ry, rx] = c[iy, ix]
        self.normal[ry, rx] = n[iy, ix]
        self.cover[ry, rx] = 1.0

    def shade(self, x0, y0, x1, y1, factor):
        """Darkens a part (what lies under the next layer)."""
        ss = self.ss
        self.colour[y0 * ss:y1 * ss, x0 * ss:x1 * ss] *= factor

    def finish(self):
        ss, h, w = self.ss, self.h, self.w
        def down(a):
            return a.reshape(h, ss, w, ss, -1).mean((1, 3))
        cover = down(self.cover[..., None])[..., 0]
        weight = np.maximum(cover, 1e-6)[..., None]
        colour = down(self.colour * self.cover[..., None]) / weight
        normal = down(self.normal * self.cover[..., None]) / weight
        colour, normal = spread(colour, cover), spread(normal, cover)
        normal[..., 2] = np.maximum(normal[..., 2], .05)
        normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        return colour, cover, normal


def spread(value, cover):
    """Colour under the empty parts, so that no mip level mixes in black: push-pull."""
    levels = []
    v, c = value * cover[..., None], cover.copy()
    while min(v.shape[0], v.shape[1]) > 1:
        levels.append((v, c))
        h, w = (v.shape[0] // 2) * 2, (v.shape[1] // 2) * 2
        v = v[:h, :w].reshape(h // 2, 2, w // 2, 2, -1).mean((1, 3))
        c = c[:h, :w].reshape(h // 2, 2, w // 2, 2).mean((1, 3))
    out = v / np.maximum(c, 1e-6)[..., None]
    for v, c in reversed(levels):
        up = np.repeat(np.repeat(out, 2, 0), 2, 1)
        up = np.pad(up, ((0, v.shape[0] - up.shape[0]), (0, v.shape[1] - up.shape[1]), (0, 0)), mode='edge')
        k = np.clip(c, 0, 1)[..., None]
        out = np.where(k > 0, v / np.maximum(k, 1e-6) * k + up * (1 - k), up)
    return out


def noise(h, w, cells, rng, octaves=4, wrap=True, stretch=(1, 1)):
    """Smooth noise 0..1 that repeats at the edges."""
    total = np.zeros((h, w), np.float32)
    weight, size = 1.0, np.array(cells, float) * np.array(stretch)
    norm = 0.0
    for _ in range(octaves):
        ny, nx = max(int(round(size[0])), 1), max(int(round(size[1])), 1)
        grid = rng.random((ny, nx)).astype(np.float32)
        yy = np.arange(h) / h * ny
        xx = np.arange(w) / w * nx
        y0, x0 = yy.astype(int), xx.astype(int)
        fy, fx = (yy - y0)[:, None], (xx - x0)[None]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a, b = grid[y0 % ny][:, x0 % nx], grid[y0 % ny][:, (x0 + 1) % nx]
        c, d = grid[(y0 + 1) % ny][:, x0 % nx], grid[(y0 + 1) % ny][:, (x0 + 1) % nx]
        total += weight * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        norm += weight
        weight *= .5
        size = size * 2
    return total / norm


def from_height(height, scale):
    """A normal map (y up) from a height field that repeats at the edges."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * scale
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * scale
    n = np.stack([-dx, dy, np.ones_like(height)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def save_png(path, *channels):
    """channels: float arrays 0..1, (h, w, 3) and maybe (h, w)."""
    a = np.concatenate([c if c.ndim == 3 else c[..., None] for c in channels], -1)
    a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)
    h, w, n = a.shape
    up = a.copy()
    up[1:] = a[1:] - a[:-1]
    raw = np.concatenate([np.full((h, 1), 2, np.uint8), up.reshape(h, -1)], 1).tobytes()
    def chunk(tag, data):
        return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, {1: 0, 3: 2, 4: 6}[n], 0, 0, 0)) +
                chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))
    print('MAP', path, w, h)
