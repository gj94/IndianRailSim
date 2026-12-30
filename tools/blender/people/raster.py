"""Drawing maps in numpy: triangles to texels, lines, blurs, noise. (Blender's Python has neither scipy nor PIL.)
Pixel rows run downwards; UV v runs upwards: row = (1 - v) * size."""
import numpy as np, os, sys
from concurrent.futures import ThreadPoolExecutor
if sys.platform == 'win32':
    import ctypes; ctypes.windll.kernel32.SetPriorityClass(ctypes.windll.kernel32.GetCurrentProcess(), 0x8000)     # (above normal: the fast cores)
_pool = ThreadPoolExecutor(12)

def spread(fn, p, *a):
    """fn on slices of p, side by side (numpy lets go of the interpreter)."""
    n = max(1, min(48, len(p) // 40000)); parts = list(_pool.map(lambda q: fn(q, *a), np.array_split(p, n)))
    return tuple(np.concatenate(x) for x in zip(*parts)) if isinstance(parts[0], tuple) else np.concatenate(parts)

def triangles(px, tri, size, values):
    """px (n, 2) corner positions in pixels (x, y), tri (t, 3) into px, values {name: (n, k) array}.
    Returns a mask and {name: (h, w, k)}."""
    h, w = size; P = px[tri].astype(np.float32)
    lo = np.floor(P.min(1) - .5).astype(int); hi = np.ceil(P.max(1) + .5).astype(int)
    span = np.maximum((hi - lo).max(1) + 1, 1); face = np.full(h * w, -1, np.int32); bary = np.zeros((h * w, 3), np.float32); best = np.full(h * w, -1e9, np.float32)
    a, b, c = P[:, 0], P[:, 1], P[:, 2]
    det = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (b[:, 1] - a[:, 1]); ok = np.abs(det) > 1e-9
    done = 0
    for n in (4, 6, 8, 12, 16, 24, 32, 48, 64, 96, 128, 256, 512, 1024, 2048, 4096):
        who = np.nonzero((span > done) & (span <= n) & ok)[0]; done = n
        if not len(who): continue
        for part in np.array_split(who, max(1, len(who) * n * n // 6000000)):
            gx, gy = np.meshgrid(np.arange(n), np.arange(n)); x = lo[part, 0][:, None] + gx.ravel()[None]; y = lo[part, 1][:, None] + gy.ravel()[None]
            fx = x + .5; fy = y + .5; A, B, C, D = a[part][:, None], b[part][:, None], c[part][:, None], det[part][:, None]
            u = ((fx - A[..., 0]) * (C[..., 1] - A[..., 1]) - (C[..., 0] - A[..., 0]) * (fy - A[..., 1])) / D
            v = ((B[..., 0] - A[..., 0]) * (fy - A[..., 1]) - (fx - A[..., 0]) * (B[..., 1] - A[..., 1])) / D
            inside = np.minimum(np.minimum(u, v), 1 - u - v)
            hit = (inside > -.02) & (x >= 0) & (y >= 0) & (x < w) & (y < h)
            t = np.broadcast_to(part[:, None], hit.shape)[hit]; at = (y * w + x)[hit]; s = inside[hit]
            order = np.argsort(s, kind='stable'); at, t, s = at[order], t[order], s[order]; bu, bv = u[hit][order], v[hit][order]
            better = s > best[at]; at, t, s, bu, bv = at[better], t[better], s[better], bu[better], bv[better]
            best[at] = s; face[at] = t; bary[at] = np.stack([1 - bu - bv, bu, bv], 1)
    mask = face >= 0; f = tri[face[mask]]; w3 = bary[mask]; out = {}
    for k, val in values.items():
        val = np.asarray(val, np.float32); val = val[:, None] if val.ndim == 1 else val
        r = np.zeros((h * w, val.shape[1]), np.float32); r[mask] = (val[f] * w3[..., None]).sum(1); out[k] = r.reshape(h, w, -1)
    return mask.reshape(h, w), out

def fill(a, mask, times=24):
    """Lets the colour run on beyond the edges of the islands, for the mipmaps."""
    a = a.copy(); m = mask.copy()
    if a.ndim == 2: return fill(a[..., None], mask, times)[..., 0]
    for _ in range(times):
        s = np.zeros_like(a); n = np.zeros(m.shape, np.float32)
        m[0] = m[-1] = False; m[:, 0] = m[:, -1] = False      # (nothing runs round to the other side)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            mm = np.roll(m, (dy, dx), (0, 1)); s += np.roll(a, (dy, dx), (0, 1)) * mm[..., None]; n += mm
        new = ~m & (n > 0); a[new] = s[new] / n[new][:, None]; m |= new
    return a

def blur(a, sigma, mask=None):
    """Gaussian by three box blurs; with a mask nothing outside it counts."""
    if mask is not None:
        m = mask.astype(np.float32); mm = m if a.ndim == 2 else m[..., None]
        k = blur(m, sigma); k = k if a.ndim == 2 else k[..., None]
        return blur(a * mm, sigma) / np.maximum(k, 1e-4)
    r = max(1, int(round(sigma * 1.0))); a = a.astype(np.float32)
    for axis in (0, 1):
        for _ in range(3):
            p = np.concatenate([np.repeat(np.take(a, [0], axis), r + 1, axis), a, np.repeat(np.take(a, [-1], axis), r, axis)], axis)
            c = np.cumsum(p, axis, dtype=np.float64); n = a.shape[axis]; k = 2 * r + 1
            a = ((np.take(c, np.arange(k, k + n), axis) - np.take(c, np.arange(0, n), axis)) / k).astype(np.float32)
    return a

def sample(img, x, y):
    """Bilinear, x and y in pixels."""
    h, w = img.shape[:2]; x = np.clip(x - .5, 0, w - 1.001); y = np.clip(y - .5, 0, h - 1.001); i = x.astype(int); j = y.astype(int); u = (x - i)[..., None]; v = (y - j)[..., None]
    img = img if img.ndim == 3 else img[..., None]
    return (img[j, i] * (1 - u) + img[j, i + 1] * u) * (1 - v) + (img[j + 1, i] * (1 - u) + img[j + 1, i + 1] * u) * v

def _hash(ix, iy, iz, seed):
    n = (ix.astype(np.int64) * 73856093) ^ (iy.astype(np.int64) * 19349663) ^ (iz.astype(np.int64) * 83492791) ^ (seed * 2654435761)
    n = (n ^ (n >> 13)) * 1274126177 & 0x7fffffff; n = (n ^ (n >> 16)) * 668265263 & 0x7fffffff
    return (n ^ (n >> 15)) & 0xffffff

def noise(p, cell, seed=0, octaves=1): return spread(_noise, p, cell, seed, octaves)
def _noise(p, cell, seed, octaves):
    """Value noise in space, about -1..1; p (n, 3) in metres."""
    out = np.zeros(len(p), np.float32); amp = 1.0; tot = 0
    for o in range(octaves):
        q = p / cell * 2 ** o + 37.7 * (seed + o); i = np.floor(q).astype(int); f = (q - i).astype(np.float32); f = f * f * (3 - 2 * f); r = np.zeros(len(p), np.float32)
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                    r += w * (_hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed + o) / 8388608.0 - 1).astype(np.float32)
        out += r * amp; tot += amp; amp *= .55
    return out / tot * 1.6

def cells(p, cell, seed=0): return spread(_cells, p, cell, seed)
def _cells(p, cell, seed):
    """Distance to the nearest and second nearest of scattered points, in cells, and a random number of the nearest."""
    q = p / cell; i = np.floor(q).astype(int); d1 = np.full(len(p), 9.0, np.float32); d2 = d1.copy(); who = np.zeros(len(p), np.float32)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = i + (dx, dy, dz); s = np.zeros(len(p), np.float32)
                for k in range(3): s += ((c[:, k] + _hash(c[:, 0], c[:, 1], c[:, 2], seed + 11 * k) / 16777216.0 - q[:, k]) ** 2).astype(np.float32)
                near = s < d1; d2 = np.where(near, d1, np.minimum(d2, s)); who = np.where(near, (_hash(c[:, 0], c[:, 1], c[:, 2], seed + 77) / 16777216.0).astype(np.float32), who); d1 = np.where(near, s, d1)
    return np.sqrt(d1), np.sqrt(d2), who

def strokes(canvas, pts, width, value, soft=.6):
    """Lines: pts (n, k, 2) in pixels, width (n, k) in pixels, value (n, k): how much hair is laid there. Added to canvas by screen."""
    h, w = canvas.shape; seg = np.linalg.norm(np.diff(pts, axis=1), axis=2).sum(1); steps = np.maximum(2, np.ceil(seg / .7)).astype(int)
    lay = np.zeros(h * w, np.float32)
    for n in np.unique(np.ceil(steps / 8).astype(int) * 8):
        who = np.nonzero(np.ceil(steps / 8).astype(int) * 8 == n)[0]
        for part in np.array_split(who, max(1, len(who) * n * 9 // 8000000)):
            t = np.linspace(0, pts.shape[1] - 1.001, n); i = t.astype(int); f = (t - i)[None, :, None]
            p = pts[part][:, i] * (1 - f) + pts[part][:, i + 1] * f; f = f[..., 0]
            wd = width[part][:, i] * (1 - f) + width[part][:, i + 1] * f; va = value[part][:, i] * (1 - f) + value[part][:, i + 1] * f
            gap = (seg[part] / n)[:, None]
            x = np.floor(p[..., 0]).astype(int); y = np.floor(p[..., 1]).astype(int); s = np.maximum(wd, .45) * soft
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    xx = x + dx; yy = y + dy; ok = (xx >= 0) & (yy >= 0) & (xx < w) & (yy < h)
                    d = (xx + .5 - p[..., 0]) ** 2 + (yy + .5 - p[..., 1]) ** 2
                    g = np.exp(-d / (2 * s * s)) * va * np.minimum(1, gap / (s * 2.5)) * np.minimum(1, wd / .45)
                    np.add.at(lay, (yy * w + xx)[ok], g[ok].astype(np.float32))
    canvas += (1 - canvas) * (1 - np.exp(-lay.reshape(h, w) * 1.3))
    return canvas

def read(path):
    import OpenImageIO as oiio
    a = oiio.ImageBuf(str(path)).get_pixels(oiio.FLOAT); return a[..., :3] if a.shape[2] >= 3 else a

def write(path, a, eight=True):
    """a: 0..1 as it is to stand in the file (sRGB already applied)."""
    import OpenImageIO as oiio
    a = np.ascontiguousarray(np.clip(np.asarray(a), 0, 1) * 255 + .5).astype(np.uint8); a = a if a.ndim == 3 else a[..., None]
    spec = oiio.ImageSpec(a.shape[1], a.shape[0], a.shape[2], oiio.UINT8); spec.attribute('oiio:UnassociatedAlpha', 1)      # (or it divides the colour by alpha on writing)
    b = oiio.ImageBuf(spec); b.set_pixels(oiio.ROI(), np.ascontiguousarray(a)); part = str(path)[:-4] + '.part' + str(path)[-4:]
    if not b.write(part): raise OSError('not written: %s %s' % (part, b.geterror()))
    os.replace(part, str(path))      # (whole or not at all: a build that is stopped leaves no half picture)

def to_srgb(x): x = np.clip(x, 0, 1); return np.where(x < .0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - .055)
def to_linear(x): return np.where(x < .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4)
