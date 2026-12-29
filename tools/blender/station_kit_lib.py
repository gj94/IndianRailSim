"""Geometry for the platform kit (tools/blender/station_kit.py, docs/station-life.md): plain polygons with a colour,
a finish and, where wanted, a piece of the shared picture (assets/textures/station_kit.png).

Axes are the game's own: x along the platform, y up from the floor, z away from the track (a thing's front looks to -z).
Every model is made twice from the same description: near (`lod` 0, chamfered edges, small parts) and far (`lod` 1)."""
import math, random
from mathutils import Vector as V, Matrix
from mathutils.bvhtree import BVHTree

ATLAS = {}          # name -> (u0, v0, u1, v1), filled by station_kit.py from station_kit_atlas.json
WHITE = (.004, .004)


def lin(c):
    return tuple(x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c[:3])


def rot(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis)


class Kit:
    def __init__(self, name, lod, seed=1):
        self.name, self.lod = name, lod
        self.polys = []            # (points, normals or None, colour, rough, metal, uvs or None, words, tint)
        self.r = random.Random(seed)
        self.stack = [(Matrix.Identity(3), V((0, 0, 0)))]
        self.blocks = []           # what the walker walks round: (x0, z0, x1, z1)

    # -- frames
    def push(self, at=(0, 0, 0), m=None):
        a, o = self.stack[-1]
        self.stack.append((a @ (m or Matrix.Identity(3)), o + a @ V(at)))

    def pop(self):
        self.stack.pop()

    def _p(self, p):
        a, o = self.stack[-1]
        return o + a @ V(p)

    def _n(self, n):
        return (self.stack[-1][0] @ V(n)).normalized()

    # -- one polygon; points run anticlockwise seen from outside
    glow = 0.   # how strongly what is drawn now is lit at night by a lamp close over it (a stall's inside)
    def poly(self, pts, col, rough=.7, metal=0., pic=None, uv=None, normals=None, words=False, tint=0, both=False):
        if self.glow and metal > -self.glow: metal = -self.glow if metal < .5 else metal
        pts = [self._p(p) for p in pts]
        ns = [self._n(n) for n in normals] if normals else None
        if pic and not uv:
            u0, v0, u1, v1 = ATLAS[pic]
            uv = [(u0, v1), (u1, v1), (u1, v0), (u0, v0)] if len(pts) == 4 else None
        elif pic:
            u0, v0, u1, v1 = ATLAS[pic]
            uv = [(u0 + (u1 - u0) * a, v0 + (v1 - v0) * b) for a, b in uv]
        self.polys.append((pts, ns, lin(col), rough, metal, uv, words, tint))
        if both:
            self.polys.append((pts[::-1], [-n for n in ns[::-1]] if ns else None, lin(col), rough, metal, uv[::-1] if uv else None, words, tint))

    # -- solids
    def box(self, c, s, col, rough=.7, metal=0., bev=.006, m=None, pics=None, tint=0, skip='', far=True, words=False):
        """pics: {'-z': name, ...} the picture on a side. skip: sides left out, e.g. 'y-'."""
        if self.lod and not far:
            return
        self.push(c, m)
        hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
        b = 0. if self.lod else min(bev, hx * .6, hy * .6, hz * .6)
        pics = pics or {}
        sides = {'x+': ((1, 0, 0), (0, 0, -1), (0, 1, 0), hx, hz, hy), 'x-': ((-1, 0, 0), (0, 0, 1), (0, 1, 0), hx, hz, hy),
                 'z+': ((0, 0, 1), (1, 0, 0), (0, 1, 0), hz, hx, hy), 'z-': ((0, 0, -1), (-1, 0, 0), (0, 1, 0), hz, hx, hy),
                 'y+': ((0, 1, 0), (1, 0, 0), (0, 0, -1), hy, hx, hz), 'y-': ((0, -1, 0), (1, 0, 0), (0, 0, 1), hy, hx, hz)}
        for k, (n, u, w, d, hu, hw) in sides.items():
            if k in skip.split():
                continue
            n, u, w = V(n), V(u), V(w)
            p = [n * d + u * a * (hu - b) + w * e * (hw - b) for a, e in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            self.poly(p, (1, 1, 1) if k in pics else col, rough, metal, pic=pics.get(k), words=words and k in pics, tint=0 if k in pics else tint)
        if b:
            h = (hx, hy, hz)
            for ax in range(3):
                o1, o2 = (ax + 1) % 3, (ax + 2) % 3
                for s1 in (-1, 1):
                    for s2 in (-1, 1):
                        q = []
                        for e, (d1, d2) in ((-1, (0, b)), (1, (0, b)), (1, (b, 0)), (-1, (b, 0))):
                            v = [0, 0, 0]
                            v[ax] = e * (h[ax] - b); v[o1] = s1 * (h[o1] - d1); v[o2] = s2 * (h[o2] - d2)
                            q.append(V(v))
                        n1 = [0, 0, 0]; n1[o1] = s1
                        n2 = [0, 0, 0]; n2[o2] = s2
                        ns = [n1, n1, n2, n2]
                        nn = (q[1] - q[0]).cross(q[2] - q[0])
                        want = V(n1) + V(n2)
                        if nn.dot(want) < 0:
                            q, ns = q[::-1], ns[::-1]
                        self.poly(q, tuple(min(1, x * 1.06 + .01) for x in col), rough * .9, metal, normals=ns, tint=tint)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        q = [V((sx * hx, sy * (hy - b), sz * (hz - b))), V((sx * (hx - b), sy * hy, sz * (hz - b))), V((sx * (hx - b), sy * (hy - b), sz * hz))]
                        if (q[1] - q[0]).cross(q[2] - q[0]).dot(V((sx, sy, sz))) < 0:
                            q = q[::-1]
                        self.poly(q, col, rough, metal, tint=tint)
        self.pop()

    def rod(self, a, b, r, col, rough=.5, metal=0., seg=8, r2=None, caps=True, far=True, tint=0, lift=False):
        if self.lod and not far:
            return
        seg = max(4, seg // 2) if self.lod else seg
        a, b = V(a), V(b); d = b - a
        if d.length < 1e-6:
            return
        z = d.normalized(); u = z.orthogonal().normalized(); w = z.cross(u); r2 = r if r2 is None else r2
        dirs = [u * math.cos(math.tau * i / seg) + w * math.sin(math.tau * i / seg) for i in range(seg)]
        for i in range(seg):
            n, m = dirs[i], dirs[(i + 1) % seg]
            self.poly([a + n * r, a + m * r, b + m * r2, b + n * r2], col, rough, metal, normals=[n, m, m, n], tint=tint)
        if caps:
            if r > .004: self.poly([a + x * r for x in dirs[::-1]], col, rough, metal, tint=tint)
            if r2 > .004: self.poly([b + x * r2 for x in dirs], col, rough, metal, tint=tint)

    def tube(self, pts, r, col, rough=.5, metal=0., seg=6, far=True, tint=0):
        if self.lod and not far:
            return
        seg = max(3, seg // 2) if self.lod else seg
        pts = [V(p) for p in pts]
        if self.lod and len(pts) > 4:
            pts = pts[::2] + ([pts[-1]] if len(pts) % 2 == 0 else [])
        rings = []; ref = None
        for i, p in enumerate(pts):
            t = ((pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])).normalized()
            u = t.orthogonal().normalized() if ref is None else (ref - t * ref.dot(t)).normalized()
            ref = u; w = t.cross(u)
            rings.append([(p, u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg)) for k in range(seg)])
        for A, B in zip(rings, rings[1:]):
            for k in range(seg):
                (p, n), (_, m) = A[k], A[(k + 1) % seg]; (q, o), (_, s) = B[k], B[(k + 1) % seg]
                self.poly([p + n * r, p + m * r, q + s * r, q + o * r], col, rough, metal, normals=[n, m, s, o], tint=tint)

    def lathe(self, c, prof, col, rough=.5, metal=0., seg=14, cols=None, m=None, far=True, tint=0, pic=None, picseg=None, sx=1., sz=1., words=False):
        """prof: [(radius, height)...] from the bottom up. cols: a colour for each step. pic: a picture round step `picseg`."""
        if self.lod and not far:
            return
        seg = max(5, seg // 2) if self.lod else seg
        self.push(c, m)
        ang = [(math.cos(math.tau * i / seg) * sx, math.sin(math.tau * i / seg) * sz) for i in range(seg + 1)]
        for j in range(len(prof) - 1):
            (r0, y0), (r1, y1) = prof[j], prof[j + 1]
            cc = cols[j] if cols else col
            dy, dr = y1 - y0, r1 - r0; L = math.hypot(dy, dr) or 1
            for i in range(seg):
                (c0, s0), (c1, s1) = ang[i], ang[i + 1]
                p = [(r0 * c0, y0, r0 * s0), (r1 * c0, y1, r1 * s0), (r1 * c1, y1, r1 * s1), (r0 * c1, y0, r0 * s1)]
                n0, n1 = (c0 * dy / L, -dr / L, s0 * dy / L), (c1 * dy / L, -dr / L, s1 * dy / L)
                ns = [n0, n0, n1, n1]
                has = pic is not None and j == picseg
                uv = [(1 - i / seg, 1), (1 - i / seg, 0), (1 - (i + 1) / seg, 0), (1 - (i + 1) / seg, 1)] if has else None
                if r0 < 1e-5: p, ns, uv = p[1:], ns[1:], None
                elif r1 < 1e-5: p, ns, uv = [p[0], p[1], p[3]], [ns[0], ns[1], ns[3]], None
                self.poly(p, (1, 1, 1) if has else cc, rough, metal, pic=pic if has else None, uv=uv, normals=ns, tint=0 if has else tint, words=words and has)
        self.pop()

    def sack(self, c, s, col, m=None, lump=.12, rough=.92, tint=0, tie=True, seg=10, far=True, plain=False):
        """A filled sack lying on its broad side: a squared-off egg, sagging at the foot, its ends gathered. `plain`: cloth
        without a print or a weave to see."""
        if self.lod and not far:
            return
        self.push(c, m)
        nu, nv = (6, 4) if self.lod else (seg, 7)
        rr = random.Random(hash((round(c[0], 3), round(c[1], 3), round(c[2], 3))) & 0xffff)
        ph = [rr.uniform(0, 6.28) for _ in range(6)]
        def pt(i, j):
            a = math.tau * i / nu; t = -1 + 2 * j / nv
            w = max(0., 1 - abs(t) ** 3.2) ** .5
            sq = lambda x: math.copysign(abs(x) ** .62, x)
            k = 1 + lump * .5 * (math.sin(a * 2 + t * 3 + ph[0]) + math.sin(a * 3 - t * 5 + ph[1])) * w
            y = sq(math.sin(a)) * w * k
            if y < -.72: y = -.72 - (y + .72) * .1
            return V((t * s[0] / 2 * (1 - .03 * rr.random() * 0), (y + .72) * s[1] / 1.72, sq(math.cos(a)) * w * k * s[2] / 2))
        g = [[pt(i, j) for i in range(nu)] for j in range(nv + 1)]
        def nrm(i, j):
            A = g[j][(i + 1) % nu] - g[j][i - 1]; B = g[min(j + 1, nv)][i] - g[max(j - 1, 0)][i]
            n = B.cross(A)
            if n.length < 1e-9: return V((1 if j == nv else -1, 0, 0))
            n.normalize()
            o = g[j][i] - V((g[j][i].x * .9, s[1] * .42, 0))
            return n if n.dot(o) >= 0 else -n
        N = [[nrm(i, j) for i in range(nu)] for j in range(nv + 1)]
        # Jute or woven plastic, by its colour; the cloth's own colour comes from the picture.
        jute = col[0] > col[2] * 1.22
        mean = (.57, .46, .31) if jute else (.82, .81, .77)
        cloth = tuple(min(1., c / e) for c, e in zip(col, mean))
        for j in range(nv):
            for i in range(nu):
                k = (i + 1) % nu
                at = lambda a, b: (b / nv, a / nu)
                uv = [at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)]
                q = [g[j][i], g[j + 1][i], g[j + 1][k], g[j][k]]; ns = [N[j][i], N[j + 1][i], N[j + 1][k], N[j][k]]
                if (q[1] - q[0]).cross(q[3] - q[0]).dot(ns[0] + ns[2]) < 0 or (j == 0 and (q[1] - q[2]).length < 0):
                    q, ns, uv = q[::-1], ns[::-1], uv[::-1]
                self.poly(q, col if tint or plain else cloth, rough, 0., pic=None if tint or plain else ('jute' if jute else 'weave'), uv=None if tint or plain else uv, normals=ns, tint=tint)
        if tie and not self.lod:
            for e in (-1, 1):
                self.lathe((e * s[0] * .49, s[1] * .42, 0), [(.018, 0), (.03, .03), (.055, .09), (.0, .075)], tuple(x * .9 for x in col), rough, 0, 7, m=rot('Z', -90 * e))
        self.pop()

    def leaf(self, a, b, w, col, droop=.0, rough=.45, fold=.35, tint=0):
        """A leaf from a to b, w wide, folded along its rib; seen from both sides."""
        a, b = V(a), V(b); d = b - a; side = d.cross(V((0, 1, 0)))
        if side.length < 1e-4: side = V((1, 0, 0))
        side.normalize(); up = side.cross(d).normalized()
        mid = a.lerp(b, .5) + up * d.length * droop * .5; l = mid + side * w / 2 + up * w * fold; r = mid - side * w / 2 + up * w * fold
        for q in ([a, r, mid], [r, b, mid], [a, mid, l], [mid, b, l]) if not self.lod else ([a, r, b], [a, b, l]):
            self.poly(q, col, rough, 0., both=True, tint=tint)

    def corrugated(self, a, b, c, d, col, pitch=.13, amp=.02, rough=.6, metal=.2, under=None, tint=0, thick=True):
        """A corrugated sheet a-b (eave) to d-c, ribs from a-d to b-c."""
        a, b, c, d = map(V, (a, b, c, d)); n = (b - a).cross(d - a).normalized(); L = (b - a).length
        k = 1 if self.lod else max(2, round(L / pitch) * 2)
        for i in range(k):
            t0, t1 = i / k, (i + 1) / k
            h0, h1 = (amp if i % 2 else -amp, amp if (i + 1) % 2 else -amp) if not self.lod else (0, 0)
            q = [a.lerp(b, t0) + n * h0, a.lerp(b, t1) + n * h1, d.lerp(c, t1) + n * h1, d.lerp(c, t0) + n * h0]
            self.poly(q, col, rough, metal, tint=tint)
            self.poly(q[::-1], under or tuple(x * .8 for x in col), rough, metal)

    def block(self, x0, z0, x1, z1):
        self.blocks.append((round(x0, 3), round(z0, 3), round(x1, 3), round(z1, 3)))

    # -- the finished arrays
    def finish(self, ground=True, rays=40):
        tris = []
        for pts, ns, col, rough, metal, uv, words, tint in self.polys:
            for i in range(1, len(pts) - 1):
                p = (pts[0], pts[i], pts[i + 1])
                g = (p[1] - p[0]).cross(p[2] - p[0])
                if g.length < 1e-10: continue
                g.normalize()
                tris.append((p, (ns[0], ns[i], ns[i + 1]) if ns else (g, g, g), col, rough, metal, (uv[0], uv[i], uv[i + 1]) if uv else None, words, tint, g))
        verts, faces = [], []
        for t in tris:
            faces.append((len(verts), len(verts) + 1, len(verts) + 2)); verts.extend(t[0])
        lo = min(v.y for v in verts)
        if ground:
            k = len(verts); verts.extend([V((-20, lo - .002, -20)), V((20, lo - .002, -20)), V((20, lo - .002, 20)), V((-20, lo - .002, 20))]); faces += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
        tree = BVHTree.FromPolygons(verts, faces)
        rr = random.Random(7); dirs = []
        while len(dirs) < rays:
            d = V((rr.uniform(-1, 1), rr.uniform(-1, 1), rr.uniform(-1, 1)))
            if .05 < d.length < 1: dirs.append(d.normalized())
        cache = {}
        def ao(p, n, inward):
            key = (round(p.x, 3), round(p.y, 3), round(p.z, 3), round(n.x, 1), round(n.y, 1), round(n.z, 1))
            if key in cache: return cache[key]
            o = p + n * .012 + inward * .012; got = tot = 0.
            for d in dirs:
                w = d.dot(n)
                if w <= .05: continue
                tot += w
                h = tree.ray_cast(o, d, .9)
                got += w if h[0] is None else w * min(1., h[3] / .9) ** .6 * .75
            cache[key] = got / tot if tot else 1.
            return cache[key]
        key_of, out, idx = {}, [], []
        for p, ns, col, rough, metal, uv, words, tint, g in tris:
            cen = (p[0] + p[1] + p[2]) / 3
            for k in (0, 2, 1):                    # (the engine's front is clockwise)
                inward = cen - p[k]
                if inward.length > 1e-6: inward.normalize()
                a = ao(p[k], ns[k], inward)
                a = .38 + .62 * a
                t = uv[k] if uv else WHITE
                v = (round(p[k].x, 4), round(p[k].y, 4), round(p[k].z, 4), round(ns[k].x, 3), round(ns[k].y, 3), round(ns[k].z, 3),
                     *(round(c * a, 4) for c in col), 1 if words else 0, round(t[0], 5), round(t[1], 5), round(rough, 2), round(metal, 2), tint, round(a, 3))
                if v not in key_of: key_of[v] = len(out); out.append(v)
                idx.append(key_of[v])
        return out, idx
