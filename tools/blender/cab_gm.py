"""What the cabs of the WDP4, WDP4B and WDP4D have in common: the room inside the vehicles' shell, the throttle drum, the
brake unit, the air gauges, seats and fans. Used by build_cab_desk_wdp4.py and build_cab_desk_wdp4d.py.

Original geometry and drawing by gj94, after the pictures and videos listed in docs/cabs/wdp4.md (looked at only; nothing
was copied from them). Frame: the driver's. X right, Y ahead, Z up, metres, rail top 0; in the game (x, y, z) = (X, Z, -Y).
"""
import bpy, math, random
from mathutils import Vector, noise
from math import sin, cos, tan, pi, radians
import cab_paint_kit as kit
from cab_paint_kit import Frame, Part, board, lying, rounded, needle, lin, paint, finish

FLOOR = 1.96                    # .24 m above the vehicle's own sheet: guessed, so that the seated driver looks over the sills
LOW, HIGH = 3.06, 3.90          # the windscreens' foot and head
SKIN = .012                     # this room's walls stand inside the shell's lining by so much


# --- the drawn sheet --------------------------------------------------------------------
class Sheet(kit.Sheet):
    """Drawn twice: the first time only the sizes are noted, so that the rectangles can be laid out as fine as the sheet allows."""
    def __init__(self, size, ground): super().__init__(size, ground); self.sizes = {}; self.dry = True; self.places = {}; self.finer = 1.0
    def rect(self, name, w, h, px, colour):
        if self.dry: self.cur = (0, 0, px); self.sizes[name] = (w * px, h * px); return
        px *= self.finer
        self.x, self.y = self.places[name]; self.row = 0; super().rect(name, w, h, px, colour)
    def poly(self, *a):
        if not self.dry: super().poly(*a)
    def arc(self, *a):
        if not self.dry: super().arc(*a)
    def text(self, *a, **k):
        if not self.dry: super().text(*a, **k)
    def lay(self):
        self.finer = next(q / 100 for q in range(170, 50, -1) if any(self.fit(q / 100, way) for way in (0, 1, 2))); self.dry = False; print('SHEET %.2f times as fine' % self.finer)
    def fit(self, finer, way):
        free = [(0, 0, self.size, self.size)]; self.places = {}      # each piece goes into the free place it fills best
        for name, (w, h) in sorted(self.sizes.items(), key=lambda q: (-max(q[1]), q[0])):
            w = math.ceil(w * finer) + 9; h = math.ceil(h * finer) + 9; fits = [f for f in free if f[2] >= w and f[3] >= h]
            if not fits: return False
            f = min(fits, key=lambda q: min(q[2] - w, q[3] - h)); free.remove(f); x, y, a, b = f; self.places[name] = (x, y)
            free += [(x + w, y, a - w, h), (x, y + h, a, b - h)] if (a - w < b - h, a - w > b - h, max(a - w, 1) * h < w * max(b - h, 1))[way] else [(x + w, y, a - w, b), (x, y + h, w, b - h)]
        return True


# --- colours ----------------------------------------------------------------------------
def colours():
    finish('paint', .52); finish('matt', .84); finish('plastic', .38); finish('metal', .34, .55); finish('shell', .58)
    finish('print', .52, sheet=True); finish('face_air_glow', .40, sheet=True, glow=(1.0, .93, .74)); finish('face_speed_glow', .40, sheet=True, glow=(1.0, .95, .80))
    finish('needle_glow', .5, glow=(.80, .74, .58)); finish('red_glow', .5, glow=(.70, .10, .05)); finish('glass', .05, alpha=.05)
    for name, c, f in (
        ('wall', '#b8ac8d', 'paint'), ('ceiling', '#a9a088', 'paint'), ('door', '#b1a585', 'paint'), ('cupboard', '#c3bda6', 'paint'), ('trim', '#9d9276', 'paint'), ('pale', '#cbc7b6', 'paint'),
        ('red', '#a01a12', 'paint'), ('green', '#1d7a3c', 'paint'), ('cross', '#e8e8e0', 'paint'), ('panel', '#413e39', 'paint'),
        ('floor', '#3a3933', 'matt'), ('rib', '#232321', 'matt'), ('cushion', '#2c2926', 'matt'), ('piping', '#11100e', 'matt'), ('dark', '#060708', 'matt'), ('rubber', '#141311', 'matt'), ('paper', '#d3d0c4', 'matt'), ('cloth', '#1c3a2d', 'matt'),
        ('casting', '#34322e', 'paint'), ('black', '#1a1917', 'plastic'), ('knob', '#100f0d', 'plastic'), ('ivory', '#d8dbd2', 'plastic'), ('diffuser', '#dfe0d4', 'plastic'), ('ink', '#0e1012', 'plastic'), ('orange', '#c2551a', 'plastic'),
        ('nickel', '#a9a8a0', 'metal'), ('steel', '#c0c2c0', 'metal'), ('alu', '#b4b7b8', 'metal'), ('gun', '#5e5c57', 'metal'), ('brass', '#a5853f', 'metal'), ('copper', '#8a5a3c', 'metal'),
        # deep, dull glass: what a lamp looks like that is off
        ('off_red', '#3a0f0b', 'plastic'), ('off_white', '#70736c', 'plastic'), ('off_amber', '#331b07', 'plastic'), ('off_green', '#0b2a24', 'plastic'), ('off_blue', '#0c2350', 'plastic'),
        ('b_yellow', '#d8b013', 'plastic'), ('b_blue', '#1a5f8f', 'plastic'), ('b_amber', '#a8690c', 'plastic'), ('b_red', '#a3301a', 'plastic')): paint(name, c, f)
    one = (1.0, 1.0, 1.0)
    paint('print', one, 'print'); paint('dial', one, 'face_air_glow'); paint('speed', one, 'face_speed_glow'); paint('needle', '#e9e8e0', 'needle_glow'); paint('needle_red', '#d23a22', 'red_glow'); paint('pane', '#e6f0ec', 'glass')

WHITE, INK, RED, GREEN, YELLOW, BLACK, WORN = lin('#e6e6dd'), lin('#111314'), lin('#c02a1c'), lin('#2aa24a'), lin('#d8a51c'), lin('#0c0e0f'), lin('#cfd1c8')


# --- drawings both desks have (millimetres) -------------------------------------------------
def draw_air(S, name='AIR'):
    """0-14 kg/cm2 inside, 0-200 lb/in2 outside, zero at the lower left, 270 degrees."""
    S.rect(name, 100, 100, 5.4, BLACK); at = lambda v: radians(-135 + 270 * v)
    S.arc(0, 0, 36.4, 37.0, -135, 135, WHITE); S.ticks(0, 0, 37, -135, 135, 70, 10, 5, (6.0, 4.0, 2.6), (1.2, .8, .5), WHITE)
    S.ticks(0, 0, 41.6, -135, 135, 40, 4, 2, (4.4, 3.4, 2.2), (.9, .6, .4), WHITE)
    for i in range(0, 15, 2): a = at(i / 14); S.text(str(i), 24.0 * sin(a), 24.0 * cos(a), 7.8, WHITE, bold=.03)
    for i in list(range(10, 191, 20)) + [200]:
        a = at(i / 200); S.text(str(i), 45.4 * sin(a), 45.4 * cos(a), 3.1, WHITE, turn=-math.degrees(a) if abs(a) < 2 else 0, bold=.02)
    S.text('kg/cm²', 0, -22, 3.8, WHITE); S.text('lb/in²', 0, -28, 3.8, WHITE)

def draw_flow(S):
    """Air flow indicator: 0-14, nine degrees each, zero at the upper left, black."""
    ink = WHITE; S.rect('FLOW', 100, 100, 5.0, BLACK)
    S.ticks(0, 0, 44, -63, 63, 14, 2, 0, (6, 6, 4), (1.3, 1.0, .8), ink)
    for i in range(0, 15, 2): a = radians(-63 + 9 * i); S.text(str(i), 31 * sin(a), 31 * cos(a), 7.6, ink, bold=.03)
    S.arc(0, 0, 39, 44, 66, 92, RED); S.text('AIR FLOW INDICATOR', 0, -17, 4.6, WHITE, most=66, bold=.03)

def seven(S, text, x, y, h, colour):
    S.text(text, x, y, h, colour, bold=.02)


# --- the shell of the vehicles, read from their models (the lining's inner faces) --------------
class Shell:
    """front, back: the lining of the end walls; side: of the side walls; pane: the windscreens' outer edge; glass: the side window."""
    def __init__(self, front, back, side, pane, glass, rear):
        self.F, self.B, self.X = front - SKIN, back + SKIN, side - SKIN
        self.front, self.back, self.side, self.pane, self.glass, self.rear = front, back, side, pane, glass, rear
        k = self.X / 1.421                     # the arc of the roof is as much wider as the cab is
        self.roof = [(self.X, 3.967)] + [(x * k, z - SKIN) for x, z in ((1.374, 4.034), (1.176, 4.088), (.855, 4.129), (.450, 4.153), (0, 4.160))]
        # The front wall from the floor up: upright, then leaning back, then the roof's slope. (z, y)
        self.lean = [(FLOOR, self.F), (2.972, self.F), (3.06, self.F - .036), (3.967, self.F - .036 - .907 * tan(radians(22.4)))]
        self.crown = front - .644 - .010       # where the roof is at its full height
    def roof_at(self, x):
        t = self.roof[::-1]; x = abs(x)
        for (a, b), (c, d) in zip(t, t[1:]):
            if x <= c: return b + (d - b) * (x - a) / (c - a)
        return t[-1][1]
    def y(self, z):
        t = self.lean
        for (a, b), (c, d) in zip(t, t[1:]):
            if z <= c: return b + (d - b) * (z - a) / (c - a)
        return t[-1][1]
    def chamfer(self, x): return max(0.0, abs(x) - (self.X - .036)) * .92         # the corners are cut off
    def slope(self, x, z=LOW, out=0.0):
        """A place on the leaning wall, its front to the driver."""
        a = radians(22.4); return Frame((x, self.y(z), z), (1, 0, 0), (0, -sin(a), cos(a))).sub(0, 0, out)
    def ahead(self, x, z, y=None): return Frame((x, self.F if y is None else y, z), (1, 0, 0), (0, 0, 1))
    def behind(self, x, z, y=None): return Frame((x, self.B if y is None else y, z), (-1, 0, 0), (0, 0, 1))
    def sideways(self, s, y, z): return Frame((s * self.X, y, z), (0, -s, 0), (0, 0, 1))


def room(R, h):
    """Walls, windows, ceiling and floor. The holes are the shell's own; black rubber runs through the wall to the glass."""
    F, B, X = h.F, h.B, h.X
    # Front wall below the glass, and the leaning part with both windscreens.
    at = lambda x, z: Vector((x, h.y(z) - h.chamfer(x), z))
    R.panel(at, [(-X, FLOOR), (-X + .036, FLOOR), (X - .036, FLOOR), (X, FLOOR), (X, 2.972), (-X, 2.972)], [], 'wall', .13)
    wide, tall = h.pane - .08, HIGH - LOW; mid = (h.pane + .08) / 2
    hole = lambda s, o=0.0, n=6: rounded(wide + 2 * o, tall + 2 * o, .068 + o, s * mid, (LOW + HIGH) / 2, n)
    R.panel(at, [(-X, 2.972), (X, 2.972), (X, 3.967), (-X, 3.967)], [hole(-1, .001), hole(1, .001)], 'wall', .12)
    sa, ca = sin(radians(22.4)), cos(radians(22.4)); n = Vector((0, -ca, -sa))
    for s in (-1, 1):
        ring = lambda o, d: [at(u, v) + n * d for u, v in hole(s, o, 7)]
        R.loft([ring(.030, 0), ring(.030, .008), ring(.024, .014), ring(.002, .014), ring(-.006, .007), ring(-.006, -.034)], 'rubber')
    # From the leaning wall up to the roof's arc, the arc, two ribs.
    arc = [(-a, b) for a, b in h.roof] + h.roof[::-1][1:]
    top = [Vector((x, h.y(3.967) - h.chamfer(x), 3.967)) for x, z in arc]
    mids = [[t.lerp(Vector((x, h.crown, z)), k) for t, (x, z) in zip(top, arc)] for k in (0, .5, 1)]
    R.loft(mids, 'ceiling', closed=False)
    lines = [[Vector((x, h.crown + (B - h.crown) * i / 10, z)) for x, z in arc] for i in range(11)]; R.loft(lines, 'ceiling', closed=False)
    for y in (h.crown - .02, (h.crown + B) / 2 - .05):
        inner = arc[1:-1]; R.loft([[Vector((x, y + p, z + q)) for x, z in inner] for p, q in ((.022, .002), (.022, -.022), (-.022, -.022), (-.022, .002))], 'trim', closed=False)
    # Side walls with the long sliding window: a black frame, two panes one behind the other, a latch between.
    a, b = h.glass; lo, hi = 2.98, 3.70
    for s in (-1, 1):
        side = lambda y, z: Vector((s * X, y, z))
        loop = rounded(b - a + .004, hi - lo + .004, .06, (a + b) / 2, (lo + hi) / 2)
        slope = [(h.y(z) - .033, z) for z in (2.972, 3.967)]
        R.panel(side, [(B + .032, FLOOR), (F - .033, FLOOR), slope[0], slope[1], (h.crown, 3.967), (B + .032, 3.967)], [loop], 'wall', .12, flip=s > 0)
        ring = lambda o, d: [Vector((s * (X - d), u, v)) for u, v in rounded(b - a + 2 * o, hi - lo + 2 * o, .058 + o, (a + b) / 2, (lo + hi) / 2, 5)]
        R.loft([ring(.026, 0), ring(.026, .009), ring(.020, .013), ring(.002, .013), ring(-.006, .006), ring(-.006, -.020)], 'rubber', flip=s > 0)
        P = lambda q: s * (X + q); m = (a + b) / 2
        def bar(y0, y1, z0, z1, q0, q1, mat='black'): R.box((min(P(q0), P(q1)), y0, z0), (max(P(q0), P(q1)), y1, z1), mat, .002, 1)
        for y0, y1, q in ((a + .006, m + .018, .010), (m - .018, b - .006, .000)):
            for y in (y0, y1 - .026): bar(y, y + .026, lo + .008, hi - .008, q - .005, q + .005)
            for z in (lo + .008, hi - .032): bar(y0, y1, z, z + .024, q - .005, q + .005)
        c = Frame((P(-.004), m - .005, 3.34), (0, -s, 0), (0, 0, 1)); R.slab(c, rounded(.042, .20, .018), 0, .018, 'knob', .004); R.slab(c.sub(0, 0, .018), rounded(.024, .110, .012), 0, .016, 'gun', .004); R.rod(c.p(0, -.03, .03), c.p(0, -.03, .046), .007, .006, 'steel', 12)
        # Arm rest under the window, a seam in the sheet.
        R.box((min(P(0), P(-.058)), a + .04, 2.925), (max(P(0), P(-.058)), b - .02, 2.958), 'cushion', .012, 2)
        for y in (B + .44, b + .055): bar(y - .018, y + .018, FLOOR, 2.92 if y < b else 2.96, .001, -.012, 'trim')
        bar(a - .02, h.y(3.80) - .06, 3.755, 3.785, .001, -.016, 'trim')
    # Rear wall with the two narrow windows of the shell.
    x0, x1 = h.rear; hole = lambda s, o=0.0: rounded(x1 - x0 + 2 * o, .72 + 2 * o, .055 + o, s * (x0 + x1) / 2, 3.36, 4)
    ends = lambda x, z: Vector((x, B + h.chamfer(x), z))
    R.panel(ends, [(-X, FLOOR), (X, FLOOR)] + h.roof + [(-x, z) for x, z in h.roof[::-1][1:]], [hole(s, .001) for s in (-1, 1)], 'wall', .14, flip=True)
    for s in (-1, 1):
        def ring(o, d): return [Vector((max(.004 - X, min(X - .004, p.x)), p.y + d, p.z)) for p in (ends(u, v) for u, v in hole(s, o))]
        R.loft([ring(.020, 0), ring(.020, .008), ring(.014, .012), ring(.001, .012), ring(-.005, .006), ring(-.005, -(h.B - h.back) - .008)], 'rubber', flip=True)
    R.panel(lambda x, y: Vector((x, y, FLOOR)), [(-X, B + .033), (-X + .036, B), (X - .036, B), (X, B + .033), (X, F - .033), (X - .036, F), (-X + .036, F), (-X, F - .033)], [], 'floor', .14)
    for i in range(14): R.box((-.50, B + .32 + i * .085, FLOOR - .002), (1.00, B + .346 + i * .085, FLOOR + .004), 'rib', .0015, 1)


# --- small things ---------------------------------------------------------------------------
def hinges(R, fr, w, h, way, mat='gun'):
    for y in (-h * .36, h * .36): g = fr.sub(way * w / 2, y); R.rod(g.p(0, -.04, .004), g.p(0, .04, .004), .0070, .0070, mat, 8); R.block(g.sub(-way * .020), .034, .066, .004, mat, .001, 1)

def leaf(R, fr, w, h, way=-1, mat='cupboard'):
    """A steel door with a folded edge."""
    R.block(fr, w, h, .016, mat, .005, 2); R.quad(fr, w - .012, h - .012, mat, None, .0163, 6); hinges(R, fr.sub(0, 0, .014), w, h, way)
    g = fr.sub(-way * (w / 2 - .035), 0, .016); R.block(g, .026, .064, .010, 'gun', .003, 1); R.block(g.sub(0, 0, .010), .010, .046, .014, 'knob', .003, 1)

def handrail(R, a, b, out, r=.011, mat='steel'):
    a, b, out = Vector(a), Vector(b), Vector(out); R.bent([a, a + out, b + out, b], r, mat, 10)
    for p in (a, b): d = out.normalized(); s = d.orthogonal(); R.lathe(Frame(p, s, d.cross(s)), [(r * 2, 0), (r * 2, .004), (r * 1.2, .008)], mat, 14)

def door(R, h, s):
    """The rear door beside the hood, its narrow window the shell's."""
    x0 = h.rear[0] - .33; w = h.X - .040 - x0; c = h.behind(s * (x0 + w / 2), (FLOOR + 3.86) / 2, h.B); tall = 3.86 - FLOOR - .03
    R.block(c.sub(s * (w / 2 + .012)), .022, tall + .05, .014, 'trim', .003, 1)      # (the window reaches into the corner: no post there)
    R.block(c.sub(0, tall / 2 + .012), w + .046, .022, .014, 'trim', .003, 1)
    R.block(c.sub(0, -.42), w - .06, tall * .42, .006, 'door', .003, 1)
    g = c.sub(s * w * .28, .05, .001); R.block(g, .034, .12, .006, 'gun', .002, 1); R.rod(g.p(0, .02, 0), g.p(0, .02, .036), .008, .008, 'steel', 10); R.block(g.sub(-s * .035, .02, .028), .095, .016, .012, 'steel', .004, 1)

def seat(R, x, y, way=1, turn=0.0):
    """A black high-backed chair with arm rests on a round foot; way 1 looks ahead."""
    f = Frame((x, y, FLOOR), (way, 0, 0), (0, way, 0)).sub(turn=turn)
    R.lathe(f, [(.19, 0), (.19, .014), (.070, .034), (.052, .06), (.052, .28), (.075, .285), (.075, .33), (.13, .345)], 'gun', 28)
    R.tube([f.p(.10, .03, .31), f.p(.26, .06, .30), f.p(.30, .07, .31)], .007, 'steel', 8); R.ball(f.p(.305, .072, .312), .014, 'knob', 12, 8)
    def pad(rows, mat='cushion'):
        """A soft slab through rows of (centre, half width, half thickness, up, across)."""
        rings = []
        for c, w, t, u in rows: rings.append([c + f.r * w * (abs(cos(a)) ** .45) * (1 if cos(a) > 0 else -1) + u * t * (abs(sin(a)) ** .7) * (1 if sin(a) > 0 else -1) for a in (2 * pi * i / 28 for i in range(28))])
        flip = (rows[-1][0] - rows[0][0]).cross(f.r).dot(rows[0][3]) < 0
        R.loft(rings, mat, flip=flip)
        for r, k in ((rings[0], flip), (rings[-1], not flip)): R.add(r, [tuple(range(28)) if k else tuple(range(28))[::-1]], mat, None, True)
    up = f.n; far = f.u
    pad([(f.p(0, v, .425 + d), w, t, up) for v, d, w, t in ((-.235, .0, .20, .030), (-.215, .0, .225, .055), (-.10, .0, .238, .064), (.05, .0, .240, .066), (.17, .004, .236, .064), (.225, .000, .222, .050), (.245, -.006, .200, .026))])
    lean = lambda k: f.p(0, -.235 - .16 * k, .52 + .74 * k)
    pad([(lean(k), w, t, (far + up * .20).normalized()) for k, w, t in ((-.05, .19, .028), (.0, .220, .050), (.10, .236, .060), (.35, .240, .058), (.60, .232, .056), (.78, .215, .058), (.90, .185, .052), (.97, .150, .036), (1.0, .115, .018))])
    for s in (-1, 1):
        g = f.sub(s * .285, -.02, .60); R.block(Frame(g.p(0, 0, 0), f.r, f.u), .055, .30, .045, 'cushion', .016, 2); R.bent([f.p(s * .24, -.20, .40), f.p(s * .285, -.20, .42), f.p(s * .285, -.16, .605)], .011, 'gun', 8)

def fan(R, at, towards, foot, r=.125):
    n = (Vector(towards) - Vector(at)).normalized(); s_ = Vector((0, 0, 1)).cross(n).normalized(); f = Frame(at, s_, n.cross(s_))
    R.lathe(f, [(0, -.085), (.034, -.083), (.040, -.074), (.040, -.012), (.030, .0)], 'knob', 18)
    for i in range(3):
        a = 2 * pi * i / 3; v = []
        for k in range(5): q = .024 + (r - .036) * k / 4; w = .50 - .05 * k; v += [f.p(q * cos(a - w), q * sin(a - w), .004), f.p(q * cos(a + w), q * sin(a + w), .026)]
        g = [(2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2) for k in range(4)]; R.add(v, g, 'gun', None, True); R.add(v, [q[::-1] for q in g], 'gun', None, True)
    R.lathe(f, [(.026, -.002), (.026, .030), (.018, .036), (0, .037)], 'knob', 14)
    circle = lambda q, h, n=24: [f.p(q * cos(2 * pi * i / n), q * sin(2 * pi * i / n), h) for i in range(n)]
    for q, h, t in ((r, .012, .0032), (r * .76, .044, .0014), (r * .50, .050, .0014)): R.tube(circle(q, h), t, 'nickel', 4, closed=True)
    for i in range(14): a = 2 * pi * i / 14; R.tube([f.p(q * cos(a), q * sin(a), h) for q, h in ((.034, .052), (r * .7, .046), (r * .96, .030), (r, .010), (r * .8, -.030), (.036, -.055))], .0013, 'nickel', 3, False)
    a, b = f.p(0, 0, -.06), Vector(foot); R.tube([a, a.lerp(b, .5) + Vector((0, 0, .01)), b], .009, 'knob', 8)

def aid_box(R, c):
    """First aid: a white cross on green."""
    R.block(c, .24, .18, .070, 'green', .008, 2); R.block(c.sub(0, 0, .070), .072, .022, .0016, 'cross', .0004, 1); R.block(c.sub(0, 0, .070), .022, .072, .0018, 'cross', .0004, 1)

def extinguisher(R, x, y):
    c = lying(x, y, FLOOR); R.lathe(c, [(.055, 0), (.062, .008), (.062, .40), (.050, .44), (.020, .465), (.020, .49)], 'red', 22); R.block(c.sub(0, 0, .485), .030, .095, .024, 'knob', .004); R.tube([c.p(0, .03, .495), c.p(-.055, .055, .43), c.p(-.058, .06, .12)], .008, 'rubber', 8)

def ceiling_lamp(R, y, h):
    """The lamp box in the middle of the ceiling, with its grille. The diffuser is a part of its own: it glows with the lamp."""
    c = Frame((0, y, h.roof_at(.1) + .004), (1, 0, 0), (0, -1, 0)); R.block(c, .34, .20, .060, 'trim', .010, 2)
    R.block(c.sub(0, 0, .060), .30, .16, .010, 'diffuser', .004, 1)
    for i in range(7): R.block(c.sub(-.126 + .042 * i, 0, .068), .006, .165, .008, 'gun', .001, 1)


# --- levers -----------------------------------------------------------------------------------
IDLE, STEP = 8.0, 7.5            # degrees from upright, towards the driver; from notch to notch
MIDDLE = -18.0                   # the reverser's grip in its middle place: it leans away, clear of the cranked lever
RUN, DIRECT = 32.0, 34.0         # the two brake handles at rest

def draw_drum(S, plate=BLACK):
    S.rect('DRUM', 44, 40, 6.0, plate); S.edge(43, 39, .5, WORN, plate, 2); S.text('IDLE', -4, -9, 6.0, WORN, bold=.03); S.text('SET UP', 0, 10, 5.4, WORN, bold=.03)
    S.rect('REVERSER', 40, 9, 6.0, plate); S.text('REVERSER', 0, 0, 5.2, WORN, most=36, bold=.03)
    S.rect('NOTCHES', 11, 110.9, 6.0, BLACK)        # the ring of figures seen through the small window
    for i in range(9): S.text(str(i) if i else 'I', 0, 10.08 * (i - 4), 6.6, WHITE, bold=.05)

def drum(D, P, part, fr, seg=lambda n: n):
    """The throttle drum on its plate: axis across, the lever in the right slot, the reverser's grip in the left one.
    `fr` lies on the desk, up = ahead. Its handles turn about the drum's axis: towards the driver = power."""
    D.slab(fr, rounded(.196, .270, .008), 0, .012, 'casting', .002)
    for a in (-1, 1):
        for b in (-1, 1): D.screw(fr.sub(a * .084, b * .120, .012), .0045, 30 * a + b * 40)
    r = .080; ax = fr.sub(0, .004, .016); place = lambda x, t, q=r: ax.p(x, q * -sin(radians(t)), q * cos(radians(t)))      # t: degrees from upright, towards the driver
    def band(x0, x1, q, mat, t0=-96, t1=96, n=26):
        n = seg(n); D.loft([[place(x, t0 + (t1 - t0) * i / n, q) for i in range(n + 1)] for x in (x0, x1)], mat, closed=False)
    def cheek(x, q0, q1, way, mat):
        n = seg(26); a = [place(x, -96 + 192 * i / n, q0) for i in range(n + 1)]; b = [place(x, -96 + 192 * i / n, q1) for i in range(n + 1)]
        D.loft([a, b], mat, closed=False, flip=way > 0)
    # From the left: end, slot of the reverser, bright band, slot of the throttle, body, end.
    e = [-.082, -.066, -.038, -.020, -.004, .080]
    band(e[0], e[1], r, 'casting'); band(e[2], e[3], r, 'casting'); band(e[2] + .001, e[3] - .001, r + .0006, 'alu', 6, 64, 12); band(e[1], e[2], r - .016, 'dark'); band(e[3], e[4], r - .016, 'dark')
    for x, way in ((e[1], 1), (e[2], -1), (e[3], 1), (e[4], -1)): cheek(x, r - .016, r - (.0018 if x == e[4] else 0), way, 'casting')       # the body's facets are coarser than its cheek's
    for x, way in ((e[0], -1), (e[5], 1)):
        n = seg(26); loop = [place(x, -96 + 192 * i / n) for i in range(n + 1)]; D.add(loop, [tuple(range(n + 1))[::way]], 'casting')
        if way > 0: D.lathe(Frame(ax.p(x, 0, .004), fr.u, fr.n), [(.070, -.001), (.070, .004), (.064, .007)], 'black', seg(40))
    win = 40.0; w = radians(4.0) * r; at = lambda x, v: place(x, math.degrees(v / r))
    D.panel(at, [(e[4], -radians(96) * r), (e[5], -radians(96) * r), (e[5], radians(96) * r), (e[4], radians(96) * r)], [[(.014, radians(win) * r - w), (.026, radians(win) * r - w), (.026, radians(win) * r + w), (.014, radians(win) * r + w)]], 'casting', .030 if seg(10) == 10 else .06, flip=True)
    # The plate IDLE - SET UP: its reading way is from the driver up over the drum.
    rows = 5; v, uv, f = [], [], []
    for i in range(rows + 1):
        for k in (0, 1): v.append(place(.030 + .044 * k, 26 - 28.6 * i / rows, r + .0007)); uv.append(P_uv('DRUM', k, i / rows))
        if i: b = 2 * i - 2; f.append((b, b + 1, b + 3, b + 2))
    P.add(v, f, 'print', uv)
    P.quad(Frame(fr.p(-.050, -.112, .012), fr.r, fr.u), .040, .009, 'print', 'REVERSER', .0006)

    g = Frame(ax.c, fr.r, fr.n)                             # x right, y up, z to the driver
    d = lambda t, x, q: ax.p(x, -q * sin(radians(t)), q * cos(radians(t)))
    q = part('Handle_throttle', g); t = IDLE
    out = (d(t, 0, 1) - d(t, 0, 0)).normalized()
    q.bent([d(t, -.012, r - .020), d(t, -.012, r + .026), d(t, -.072, r + .058), d(t, -.072, r + .100)], .0070, 'knob', seg(12), .022)
    q.lathe(Frame(d(t, -.072, r + .086), fr.r, out.cross(fr.r)), [(.0085, 0), (.0135, .004), (.0165, .020), (.0205, .044), (.0215, .058), (.0185, .072), (.0110, .080), (0, .0825)], 'knob', seg(24))
    if part is not None and seg(10) == 10:                 # the figures under the window
        n = 22; v, uv, f = [], [], []
        for i in range(n + 1):
            k = i / n                                      # figure i stands under the window when the lever has gone i steps
            for s in (0, 1): v.append(d(win - (11 * k - 1.5) * STEP, .0145 + .011 * s, r - .003)); uv.append(P_uv('NOTCHES', s, k))
            if i: b = 2 * i - 2; f.append((b, b + 1, b + 3, b + 2))
        q.add(v, f, 'print', uv)
    # The reverser: an upright ribbed grip with an orange rim, that can be taken out.
    q = part('Handle_reverser', g); m = (d(MIDDLE, 0, 1) - d(MIDDLE, 0, 0)).normalized(); f_ = Frame(d(MIDDLE, -.052, r - .014), fr.r, m.cross(fr.r))
    q.slab(f_, rounded(.017, .024, .006, n=3), 0, .030, 'gun', .002); q.slab(f_.sub(0, 0, .030), rounded(.024, .032, .009, n=4), 0, .086, 'knob', .003)
    for s in (-1, 1): q.block(Frame(f_.p(s * .0120, 0, .072), f_.u * s, f_.n), .0050, .072, .0022, 'black', .0008, 1)
    q.lathe(f_.sub(0, 0, .1155), [(.0090, 0), (.0090, .0012), (.0062, .0014)], 'orange', seg(18), False); q.lathe(f_.sub(0, 0, .1156), [(.0062, 0), (0, .0002)], 'dark', 12)

P_uv = lambda rect, a, b: kit.S.uv(rect, a, b)

def draw_brakes(S, ground=BLACK):
    """The plate of the brake unit. The words at the left scale are those of a WDP4B (V2 @54)."""
    S.rect('BRAKES', 150, 244, 4.6, ground); S.edge(146, 240, 1.5, WORN, ground, 3)
    for word, x in (('AUTO', -36), ('DIR', 48)): S.text(word, x, 52, 8, WORN, turn=-90, bold=.03)
    for x, y in ((-36, -12), (48, -12)): S.text('BRAKE', x, y, 8, WORN, turn=-90, bold=.03)
    for t, a in (('EMER', -40), ('FS', -20), ('MIN', 22), ('RUN', 32), ('REL', 41)): S.text(t, -70, -BR * radians(a) * 1000, 6.0, WORN, 'LEFT', bold=.03)
    for t, a in (('FULL', -34), ('REL', 34)): S.text(t, 70, -BR * radians(a) * 1000, 6.6, WORN, 'RIGHT', bold=.03)

BR = .162                        # the round top of the brake unit
def brakes(D, P, part, fr, grip='alu', knob='knob', seg=lambda n: n):
    """Automatic brake left, engine brake right. The top is a piece of a cylinder; the handles turn about its axis."""
    ax = fr.sub(0, 0, -.098); place = lambda x, t, q=BR: ax.p(x, -q * sin(radians(t)), q * cos(radians(t)))
    T = 43.0; n = seg(16); xs = [-.075, .075]
    D.slab(fr, rounded(.236, .292, .006), 0, .006, 'black', .0015)
    for a in (-1, 1):
        for b in (-1, 1): D.screw(fr.sub(a * .110, b * .137, .006), .0042, 30 * a + b * 40)
    v, uv, f = [], [], []
    for i in range(n + 1):
        for k in (0, 1): v.append(place(xs[k], T - 2 * T * i / n)); uv.append(P_uv('BRAKES', k, .5 + BR * radians(-T + 2 * T * i / n) / .244))
        if i: b = 2 * i - 2; f.append((b, b + 1, b + 3, b + 2))
    P.add(v, f, 'print', uv, True)
    for k, way in ((0, 1), (1, -1)):
        x = xs[k]; loop = [place(x, T - 2 * T * i / n) for i in range(n + 1)] + [fr.p(x, .117, .002), fr.p(x, -.117, .002)]; D.add(loop, [tuple(range(n + 3))[::way]], 'black')
    for y in (-1, 1): D.block(fr.sub(0, y * .1155, .004), .1504, .021, .0185, 'black', .0015, 1)
    g = Frame(ax.c, fr.r, fr.n)
    def cover(q, x0, x1, t):
        """The bright round cover the stem comes out of; it goes with the handle."""
        m = seg(16); a = [[place(x, t + 30 - 60 * i / m, BR - .004) for i in range(m + 1)] for x in (x0, x1)]; q.loft(a, 'alu', closed=False, flip=True)
        for loop, way in ((a[0], 1), (a[1], -1)): q.add(loop + [place(x0 if way > 0 else x1, t, BR - .045)], [tuple(range(m + 2))[::way]], 'alu')
    q = part('Handle_auto', g); cover(q, -.104, -.078, RUN); s_ = lambda x, q_, t=RUN: place(x, t, q_)
    q.tube([s_(-.091, BR - .02), s_(-.094, BR + .032), s_(-.104, BR + .062)], .0075, 'gun', seg(12))
    a, b = s_(-.082, BR + .066), s_(-.202, BR + .070); d = (b - a).normalized(); up = (s_(0, 1) - s_(0, 0)).normalized()
    q.lathe(Frame(a, up, d.cross(up)), [(0, 0), (.0165, .0005), (.0190, .004), (.0195, .030), (.0170, .064), (.0140, .098), (.0125, .112), (.0085, .118), (0, .1185)], grip, seg(26))
    q = part('Handle_direct', g); cover(q, .078, .104, DIRECT); s_ = lambda x, q_, t=DIRECT: place(x, t, q_)
    q.rod(s_(.091, BR - .02), s_(.091, BR + .070), .0075, .0070, 'gun', seg(14)); up = (s_(0, 1) - s_(0, 0)).normalized()
    f_ = Frame(s_(.091, BR + .048), fr.r, up.cross(fr.r)); q.lathe(f_, [(.0100, 0), (.0175, .002), (.0175, .008), (.0100, .012), (.0090, .020), (.0130, .026), (.0250, .034), (.0275, .042), (.0265, .050), (.0180, .058), (0, .061)], knob, seg(28))
    # A small turning switch in a box of its own: lead or trail.
    c = fr.sub(.090, -.106, .006); D.block(c, .058, .050, .016, 'black', .004, 1)
    for a, b, w, h in ((-1, 0, .003, .050), (1, 0, .003, .050), (0, 1, .058, .003), (0, -1, .058, .003)): D.block(c.sub(a * .0265, b * .0225, .016), w, h, .0015, 'steel', 0, 1)
    D.lathe(c.sub(0, 0, .016), [(.014, 0), (.013, .008), (.010, .010)], 'knob', seg(18)); D.block(c.sub(0, 0, .022).sub(turn=52), .012, .044, .014, 'knob', .003, 1)


def grime(p, n):
    """Boots and oil low down, a cloudiness of the paint elsewhere."""
    low = max(0.0, min(1.0, (FLOOR + .80 - p.z) / .70)); cloud = noise.noise(p * 2.7) * .5 + noise.noise(p * 8.0) * .35
    return 1.0 - .32 * low * (.6 + .4 * noise.noise(p * 7.0)) - .24 * max(0.0, cloud)


def clear_walls(objects, rays):
    """The sheets of walls, doors and desk have a corner each eleven centimetres or so: a hinge or a pipe beside one would darken all
    the paint about it. Their shade is taken again with only the large things in the way (as build_cab_desk_wdm3.py does it)."""
    from mathutils.bvhtree import BVHTree
    big_v, big_f, sheets = [], [], {}
    parts = [p for p in Part.all if p.name in ('Room', 'Desk')]
    for part in parts:
        up = list(range(len(part.v)))
        def find(i):
            while up[i] != i: up[i] = up[up[i]]; i = up[i]
            return i
        for f in part.f:
            for k in f[1:]: up[find(k)] = find(f[0])
        lo, hi = {}, {}
        for i, p in enumerate(part.v):
            k = find(i); a, b = lo.setdefault(k, list(p)), hi.setdefault(k, list(p))
            for n in range(3): a[n] = min(a[n], p[n]); b[n] = max(b[n], p[n])
        big = {k for k in lo if (q := sorted(b - a for a, b in zip(lo[k], hi[k])))[2] > .45 and q[1] > .14}
        base = len(big_v); big_v += part.v; big_f += [tuple(base + i for i in f) for f in part.f if find(f[0]) in big]
        sheets[part.name] = [find(i) in big for i in range(len(part.v))]
    tree = BVHTree.FromPolygons(big_v, big_f); rng = random.Random(11)
    dirs = [Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized() for _ in range(rays)]
    for part in parts:
        me = next(o for o in objects if o.name == part.name).data; col = me.color_attributes['Shade']; normals = me.corner_normals; seen = {}
        for p, m in zip(me.polygons, part.m):
            name = part.names[m]
            if name not in ('wall', 'door', 'cupboard', 'ceiling', 'desk') or not sheets[part.name][p.vertices[0]]: continue
            for li in p.loop_indices:
                vi = me.loops[li].vertex_index; n = normals[li].vector.normalized(); key = (vi, round(n.x, 2), round(n.y, 2), round(n.z, 2))
                if key not in seen:
                    q = part.v[vi] + n * .0008; free = total = 0.0
                    for d in dirs:
                        w = d.dot(n)
                        if w <= .02: continue
                        total += w; hit = tree.ray_cast(q, d, .38); free += w if hit[0] is None else w * min(1.0, hit[3] / .38) ** .7
                    seen[key] = max(.20, free / max(total, 1e-6)) * grime(part.v[vi], n)
                c = kit.PALETTE[name][0]; k = seen[key]; col.data[li].color = (c[0] * k, c[1] * k, c[2] * k, 1)


def finish_up(key, S, png, out, fast):
    img = bpy.data.images.load(png); img.name = 'sheet'
    objects = kit.build(key + 'desk_', img, 24 if fast else 128, reach=.38, floor=.20, grime=grime)
    clear_walls(objects, 24 if fast else 160)
    total = 0
    for p in Part.all: total += p.triangles(); print('PART %-20s %6d' % (p.name, p.triangles()))
    print('TOTAL %d triangles, %d nodes, %d materials' % (total, len(Part.all), len({m.name for o in objects for m in o.data.materials})))
    if kit.TALLY:
        import collections
        for line, n in sorted(Part.tally.items(), key=lambda q: -q[1])[:40]: print('%6d  line %s' % (n, line))
    kit.export(out)
