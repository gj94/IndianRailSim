"""The room of a freight locomotive's cab: walls to the windows of the game's body, ceiling, floor, the
wall behind, a desk slab. Used by build_cab_desk_wag9.py, build_cab_desk_wag12b.py and build_cab_desk_ab2_wap5.py, each with the
measures of its own body; made after the room of build_cab_desk_wap5.py.

Original geometry by gj94. Frame and parts: cab_kit.py (X right, Y forward, Z up, rail top 0).
"""
from cab_kit import *


def soft(pts, r, n=6):
    """The corners of a shape with straight sides made round, anticlockwise."""
    if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1])) < 0: pts = pts[::-1]
    out = []; k = len(pts)
    for i in range(k):
        p, a, b = (Vector(q) for q in (pts[i], pts[i - 1], pts[(i + 1) % k])); u, w = (a - p).normalized(), (b - p).normalized()
        half = u.angle(w) / 2; d = r / math.tan(half); c = p + (u + w).normalized() * (r / math.sin(half)); s, e = p + u * d - c, p + w * d - c
        t = s.angle_signed(e); turn = lambda q: Vector((s.x * cos(q) + s.y * sin(q), s.y * cos(q) - s.x * sin(q)))
        if (turn(t) - e).length > 1e-5: t = -t
        out += [tuple(c + turn(t * j / n)) for j in range(n + 1)]
    return out


def hoop(part, fr, pts, profile, mat, smooth=True):
    """Part.band round any shape: (how far outside it, how high), from the outer foot over to the inner."""
    k = len(pts); q = [Vector(p) for p in pts]; out = []
    for i in range(k):
        a, b = (q[i] - q[i - 1]).normalized(), (q[(i + 1) % k] - q[i]).normalized(); m = Vector((a.y + b.y, -a.x - b.x)).normalized(); out.append(m / max(.3, m.dot(Vector((a.y, -a.x)))))
    v = [fr.p(p.x + m.x * o, p.y + m.y * o, z) for o, z in profile for p, m in zip(q, out)]
    part.add(v, [(j * k + i, j * k + (i + 1) % k, (j + 1) * k + (i + 1) % k, (j + 1) * k + i) for j in range(len(profile) - 1) for i in range(k)], mat, None, smooth)


class Room:
    """`at`: front(z) = y0 - lean * (z - z0), `sweep` metres back for each metre from the middle; sill, ceiling, floor, back,
    side; pane = (x of the middle, z from, z to, width, corner radius); turn: the round of the corner,
    (x, metres behind the front there), its last point on the side wall; cove: (x, z) from the side wall up
    to the ceiling, its last point but one at the corner's first x; door and win: see sides()."""
    deep = (.046, .044)         # how far the linings of the door's glass and of the side window go out to the skin
    def __init__(self, part, **k):
        self.__dict__.update(k); self.part = part; self.k = self.lean
        self.x0 = self.turn[0][0]; self.near = -self.turn[-1][1]

    def front(self, z, x=0.0): return self.y0 - self.lean * (z - self.z0) - self.sweep * abs(x)

    def half(self, s):
        """The plane of the front wall on one side, and where a point of it (x, z) is in it."""
        r = Vector((1, -s * self.sweep, 0)).normalized(); u = Vector((0, -self.lean, 1)); u -= r * u.dot(r)
        c = self.pane[0] * s; m = (self.pane[1] + self.pane[2]) / 2; f = Frame((c, self.front(m, c), m), r, u)
        def loc(x, z): d = Vector((x, self.front(z, x), z)) - f.c; return d.dot(f.r), d.dot(f.u)
        return f, loc

    def front_wall(self, wall='wall', seal='rust', frame=True, screws=True):
        R = self.part; cx, z_lo, z_hi, w, rad = self.pane; tall = (z_hi - z_lo) * math.sqrt(1 + self.lean ** 2); self.tall = tall
        cx1, cz1 = self.cove[-2]; cx2, cz2 = self.cove[-1]
        for s in (-1, 1):
            f, loc = self.half(s); e = self.x0
            pts = [(0, self.sill), (e, self.sill), (e, cz1), (cx2, cz2), (cx2, cz2 + .008), (0, cz2 + .008)]
            line = [loc(s * x, z) for x, z in pts]; line = line if s > 0 else line[::-1]
            R.panel(f, line, [rounded(w, tall, rad, 6)], wall, .10)
            if frame:
                fr = f
                R.band(fr, w, tall, rad, [(.040, 0), (.040, .007), (.035, .010), (.012, .010), (.009, .008)], wall, 6)
                R.band(fr, w, tall, rad, [(.013, .007), (.012, .0135), (.007, .015), (.002, .0135)], seal, 6)
                R.band(fr, w, tall, rad, [(.0035, .013), (-.002, .0155), (-.009, .012), (-.0105, .003)], 'rubber', 6)
                # On to the glass it runs level, as the body's opening is cut, not square to the leaning wall.
                ring = rounded(w - .021, tall - .021, max(.004, rad - .0105), 6); n = len(ring); lean = self.lean
                v = [fr.p(px, py - k * lean, .003 - k) for k in (0, .060) for px, py in ring]
                q = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]; a, b, c = (v[k] for k in q[0][:3])
                R.add(v, q if (b - a).cross(c - a).dot(fr.p(0, 0, 0) - a) > 0 else [t[::-1] for t in q], 'rubber', None, True)
                if screws:
                    for i in range(7):
                        for v in (-1, 1): R.screw(fr.sub((i - 3) * w * .150, v * (tall / 2 + .025), .010), .0046, 47 * i)
                    for i in range(4): R.screw(fr.sub(-s * (w / 2 + .025), (i - 1.5) * tall * .26, .010), .0046, 61 * i)
        self.corners(wall)

    def corners(self, wall='wall'):
        R = self.part; cz1 = self.cove[-2][1]
        # The corners, round to the side walls; near the roof they follow the cove.
        for s in (-1, 1):
            top = cz1; n, w_ = 9, len(self.turn); v = []; low = self.cove[0][1]
            for i in range(n + 1):
                z = self.sill + (top - self.sill) * i / n; k = (self.reach(z) - self.x0) / (self.side - self.x0)
                v += [Vector((s * (self.x0 + (x - self.x0) * k), self.front(z, x) + y, z)) for x, y in self.turn]
            q = [(w_ * i + k, w_ * i + k + 1, w_ * (i + 1) + k + 1, w_ * (i + 1) + k) for i in range(n) for k in range(w_ - 1)]
            R.add(v, q if s > 0 else [t[::-1] for t in q], wall, None, True)
        # Below the sill it stands upright, down to the desk.
        t = self.turn; row = [(-1, p) for p in t[::-1]] + [(-1, (0.0, 0.0))] + [(1, p) for p in t]
        low = [Vector((s * x, self.front(self.sill, x) + y, z)) for z in (self.low, self.sill) for s, (x, y) in row]; m = len(row)
        R.add(low, [(i, i + 1, i + 1 + m, i + m) for i in range(m - 1)], wall)

    def reach(self, z):
        """How far out the side of the room is at a height."""
        c = self.cove
        if z <= c[0][1]: return self.side
        for (x0, z0), (x1, z1) in zip(c, c[1:]):
            if z <= z1: return x0 + (x1 - x0) * (z - z0) / (z1 - z0)
        return c[-1][0]

    def side_wall(self, s, wall='wall', line_mat='alu', kick=True):
        """One side: the panel, with door and window cut out, as seen from inside. Gives its frame and two rulers back."""
        R = self.part; S_ = self.side; Z0 = 2.70
        g = Frame((s * S_, 7.0, Z0), (0, -s, 0), (0, 0, 1)); u = lambda y: -s * (y - 7.0); h = lambda z: z - Z0
        top = self.cove[0][1]; near = self.near; fx = self.turn[-1][0]
        line = [(self.back, self.floor), (self.front(self.sill, fx) - near, self.floor), (self.front(self.sill, fx) - near, self.sill), (self.front(top, fx) - near, top), (self.back, top)]
        line = [(u(y), h(z)) for y, z in line]; line = line if s < 0 else line[::-1]
        d, w = self.door, self.win; dw, dh = d['y'][1] - d['y'][0], d['top'] - self.floor - .015; dc = (u(sum(d['y']) / 2), h((self.floor + .015 + d['top']) / 2))
        ww, wh = w['y'][1] - w['y'][0], w['z'][1] - w['z'][0]; wc = (u(sum(w['y']) / 2), h(sum(w['z']) / 2)); wr = w['r']
        shape = soft([(u(y), h(z)) for y, z in w['shape']], wr) if 'shape' in w else None      # a fixed pane of another shape
        R.panel(g, line, [[(x + dc[0], y + dc[1]) for x, y in rounded(dw, dh, .045, 6)], shape or [(x + wc[0], y + wc[1]) for x, y in rounded(ww, wh, wr, 6)]], wall, .14)
        # The door: its own lining, a window, a kicking plate, a lock, hinges, a rail beside it.
        R.band(g, dw, dh, .045, [(.034, 0), (.034, .008), (.030, .011), (.004, .011), (0, .008), (0, -.012)], wall, 6, about=dc)
        R.band(g, dw, dh, .045, [(.0, .004), (-.006, .003), (-.010, -.002), (-.010, -.010)], 'rubber', 6, about=dc)
        gy, gz, gw, gh, gr = d['glass']; gc = (u(gy), h(gz))
        R.panel(g, [(x + dc[0], y + dc[1]) for x, y in rounded(dw - .006, dh - .006, .043, 6)], [[(x + gc[0], y + gc[1]) for x, y in rounded(gw, gh, gr, 6)]], wall, .14, at=-.008)
        R.band(g, gw, gh, gr, [(.024, -.008), (.023, -.001), (.017, .002), (.004, .002), (-.004, -.003), (-.004, -self.deep[0])], 'rubber', 6, about=gc)
        if kick:
            p = g.sub(dc[0], h(self.floor + .23), -.008); R.block(p, dw - .06, .36, .0022, line_mat, .0008, 1)
            for i in (-1, 0, 1):
                for v in (-1, 1): R.screw(p.sub(i * (dw / 2 - .055), v * .165, .0022), .0046, 33 * i + 20 * v)
        a = d.get('lock', 1)       # the lock's side: 1 ahead, -1 behind
        y_lock, y_hinge = (d['y'][1] - .075, d['y'][0]) if a > 0 else (d['y'][0] + .075, d['y'][1])
        lock = g.sub(u(y_lock), h(self.floor + .78), -.008); R.block(lock, .066, .160, .012, line_mat, .003); R.block(lock.sub(0, .035, .012), .020, .020, .020, 'steel', .003)
        R.block(lock.sub(s * a * .045, .035, .026), .120, .018, .014, 'steel', .006, 3); R.lathe(lock.sub(0, -.045, .012), [(.012, 0), (.012, .003), (0, .0035)], 'brass', 24)
        for k in (.14, .50, .86):
            y = y_hinge + a * .004; R.rod(g.p(u(y), h(self.floor + dh * k - .05), .010), g.p(u(y), h(self.floor + dh * k + .05), .010), .0085, .0085, 'steel', 14)
        if d.get('rail'):
            grab = g.sub(u(d['rail']), h(self.floor + .85)); R.rod(grab.p(0, -.30, .050), grab.p(0, .30, .050), .0115, .0115, 'steel', 18)
            for v in (-.29, .29): R.rod(grab.p(0, v, 0), grab.p(0, v, .050), .0105, .0105, 'steel', 14); R.lathe(grab.sub(0, v), [(.024, 0), (.024, .004), (.012, .006)], 'steel', 22)
        if shape:
            hoop(R, g, shape, [(.028, 0), (.028, .009), (.025, .012), (.006, .012), (0, .009)], wall)
            hoop(R, g, shape, [(.003, .010), (-.002, .011), (-.010, .007), (-.012, 0), (-.012, -self.deep[1])], 'rubber')
            self.skirting(g, u, h); return g, u, h
        # The sliding window: a frame, two panes in rails, a catch.
        R.band(g, ww, wh, wr, [(.028, 0), (.028, .009), (.025, .012), (.006, .012), (0, .009)], wall, 6, about=wc)
        R.band(g, ww, wh, wr, [(.003, .010), (-.002, .011), (-.010, .007), (-.012, 0), (-.012, -self.deep[1])], 'rubber', 6, about=wc)
        w0 = g.sub(wc[0], wc[1], .018 - self.deep[1])
        for v in (-1, 1): R.block(w0.sub(0, v * (wh / 2 - .014), 0), ww - .04, .016, .022, line_mat, .002)
        ahead, astern = -s * ww * .25, s * ww * .25
        for m, n in ((ahead, .012), (astern, -.002)):
            for e in (-1, 1): R.block(w0.sub(m + e * (ww * .25 - .008), 0, n), .020, wh - .045, .010, line_mat, .002)
        R.block(w0.sub(astern, -wh * .10, .008), .026, .070, .016, 'charcoal', .004)
        # An arm rest along the sill, as high as the window lets it.
        R.block(Frame((s * (S_ - .020), sum(w['y']) / 2, w['z'][0] - .050), (1, 0, 0), (0, 1, 0)), .055, ww * .86, .032, 'rubber', .010, 3)
        self.skirting(g, u, h); return g, u, h

    def skirting(self, g, u, h):
        R = self.part; d = self.door
        for a, b in ((self.back, d['y'][0] - .036), (d['y'][1] + .036, self.skirt)):
            if b > a + .03: R.block(g.sub(u((a + b) / 2), h(self.floor + .040), 0), b - a, .075, .009, 'rubber', .003)
        for y, z in self.wall_screws: R.screw(g.sub(u(y), h(z)), .0056, y * 90)

    def coves(self, mat='ceiling'):
        R = self.part; n = 14; c = self.cove
        for s in (-1, 1):
            ends = [self.front(z, x) - (self.near if i < len(c) - 1 else 0.0) for i, (x, z) in enumerate(c)]; w = len(c)
            v = [Vector((s * x, self.back + (e - self.back) * i / n, z)) for i in range(n + 1) for (x, z), e in zip(c, ends)]
            q = [(w * i + k, w * i + k + 1, w * (i + 1) + k + 1, w * (i + 1) + k) for i in range(n) for k in range(w - 1)]
            R.add(v, q if s > 0 else [t[::-1] for t in q], mat)
            (xa, za), (xb, zb) = c[-2], c[-1]
            tri = [Vector((s * xa, self.front(za, xa) - self.near, za)), Vector((s * xb, self.front(zb, xb), zb)), Vector((s * xa, self.front(za, xa), za))]
            R.add(tri, [(0, 1, 2) if s > 0 else (2, 1, 0)], mat)

    def ceiling_floor(self, seams=(), mat='ceiling', floor='floor', to=None, ribs=(0, 0, 0)):
        R = self.part; x, z = self.cove[-1]; e = self.front(z, x) - 7.0; m = self.front(z) - 7.0
        top = Frame((0, 7.0, z), (-1, 0, 0), (0, 1, 0)); R.panel(top, [(-x, self.back - 7.0), (x, self.back - 7.0), (x, e + .003), (0, m + .003), (-x, e + .003)], [], mat, .14)
        for y in seams:
            R.block(top.sub(0, y - 7.0), 2 * x - .02, .036, .0035, mat, .0015, 1)
            for i in range(7): R.screw(top.sub((i - 3) * x * .30, y - 7.0, .0035), .0046, 40 * i)
        under = FLOOR(0, 7.0, self.floor); S_ = self.side; to = to or self.front(self.sill) - .10
        R.panel(under, [(-S_, self.back - 7.0), (S_, self.back - 7.0), (S_, to - 7.0), (-S_, to - 7.0)], [], floor, .14)
        for s in (-1, 1): R.block(FLOOR(s * (S_ - .050), sum(self.door['y']) / 2, self.floor), .100, self.door['y'][1] - self.door['y'][0], .005, 'alu', .002)
        n, y, step = ribs
        for i in range(n): R.block(FLOOR(0, y + step * i, self.floor), .62, .012, .0025, 'rubber', .001, 1)

    def back_wall(self, gap_w, gap_top, wall='wall', deep=.045):
        """The wall behind, with the opening for its door. Gives its frame back (right: the driver's left)."""
        R = self.part; b = Frame((0, self.back, 2.70), (-1, 0, 0), (0, 0, 1)); h = lambda z: z - 2.70; c = self.cove; w = gap_w / 2
        line = [(-self.side, h(self.floor)), (self.side, h(self.floor))] + [(x, h(z)) for x, z in c] + [(-x, h(z)) for x, z in c[::-1]]
        R.panel(b, line, [[(-w, h(self.floor) + .002), (w, h(self.floor) + .002), (w, h(gap_top)), (-w, h(gap_top))]], wall, .14)
        mid = (self.floor + gap_top) / 2
        for s in (-1, 1): R.quad(Frame((s * w, self.back - deep / 2, mid), (0, s, 0), (0, 0, 1)), deep, gap_top - self.floor, wall, None, 0, 8)
        R.quad(Frame((0, self.back - deep / 2, gap_top), (-1, 0, 0), (0, 1, 0)), gap_w, deep, wall, None, 0, 6)
        return b

    def slab(self, edge, top, thick=.078, mat='desk', lip=.016, x=None):
        """The desk's top from wall to wall, its edge rounded, cut in cells so that shade lies on it."""
        R = self.part; X = x or self.side; n = 10
        back = lambda q: self.front(self.sill, q) - .006
        prof = [(None, top), (edge + lip, top), (edge, top - lip * .85), (edge, top - thick + .010), (edge + .014, top - thick), (None, top - thick)]
        for i in range(n):
            a, b = -X + 2 * X * i / n, -X + 2 * X * (i + 1) / n; m = len(prof)
            v = [Vector((q, back(q) if y is None else y, z)) for q in (a, b) for y, z in prof]
            for j in range(8): R.add([Vector((q, edge + lip + (back(q) - edge - lip) * t / 8, top)) for t in (j, j + 1) for q in (a, b)], [(0, 1, 3, 2)], mat)
            R.add(v, [(k, k + m, k + 1 + m, k + 1) for k in range(1, m - 1)], mat, None, True)
