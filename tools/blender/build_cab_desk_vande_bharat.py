"""The working driver's desk of the Vande Bharat driving car (docs/cabs/vande-bharat.md, docs/cabs/system.md).

  blender --background --factory-startup --python tools/blender/build_cab_desk_vande_bharat.py

Writes assets/models/cabs/vande_bharat_desk.glb, with the lettering and the dial faces in one picture inside it.
Metres in the vehicle's own frame: here X is the driver's right, Y ahead, Z up, rail top 0; in the game
(x, y, z) = (X, Z, -Y). Everything is made here from numbers: sizes and places are read from the maker's
drawings of the desk (the desk manual's figures 2, 8, 9, 10 and 16), the looks from the research. No drawing, picture
or text block of theirs is in it.

A part that moves is a node of its own, its origin the pivot, its own axes (in the game) x to the right in its
panel, y up in its panel, z out of the panel towards the driver.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, 'assets', 'models', 'cabs', 'vande_bharat_desk.glb')
WORK = os.path.join(ROOT, '.local', 'vbcab')
os.makedirs(os.path.dirname(OUT), exist_ok=True)
os.makedirs(WORK, exist_ok=True)
FONT = 'C:/Windows/Fonts/arialbd.ttf'      # drawn into the picture; no font file goes into the game
SIZE = 4096                                # of the picture
DETAIL = .95                               # so that all of it fits

bpy.ops.wm.read_factory_settings(use_empty=True)


def lin(hexcolour):
    h = hexcolour.lstrip('#')
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255
        out.append(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4)
    return (*out, 1.0)


# Colours, as seen on a screen. The body is the present cab's own.
BODY = '#5b7181'
CHAR = '#2f3539'        # upright panels
PLATE = '#a2a6a9'       # switch plates on the table
DARKPLATE = '#3c4144'   # the controller's own plate
BLACK = '#15171a'
RUBBER = '#0d0f11'
WHITE = '#dfe3df'
INK = '#17191b'
SILVER = '#c6cacb'
STEEL = '#a9adaf'
GREYKEY = '#6d7378'
RED, YELLOW, GREEN, BLUE, CLEAR = '#b01612', '#d9a90c', '#1f8a40', '#1769ad', '#aab2b5'
# A lamp that is off: deep, dull glass, plainly another thing than a lit one.
DIM = {'red': '#3a0c09', 'yellow': '#4a3a08', 'green': '#0b2a15', 'blue': '#0b2340', 'clear': '#3c4143'}
DIM.update({YELLOW: DIM['yellow'], BLUE: DIM['blue'], '#c9ced0': DIM['clear']})


# --- Shapes ------------------------------------------------------------------------------------
class Frame:
    """A panel's plane: a to the right, b up in it, h out of it towards the driver."""
    def __init__(s, o, u, v):
        s.o = Vector(o); s.u = Vector(u).normalized(); s.v = Vector(v).normalized(); s.n = s.u.cross(s.v).normalized()

    def p(s, a, b, h=0.0):
        return s.o + s.u * a + s.v * b + s.n * h

    def at(s, a, b, h=0.0):
        return Frame(s.p(a, b, h), s.u, s.v)

    def turned(s, degrees):
        """The same plane, turned about its normal (counter-clockwise as seen)."""
        c, k = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        return Frame(s.o, s.u * c + s.v * k, s.v * c - s.u * k)

    def basis(s):
        # In Blender the node's x is the panel's right, z its up, y into it: in the game x, y and out.
        m = Matrix((s.u, -s.n, s.v)).transposed().to_4x4()
        m.translation = s.o
        return m


class Part:
    all = {}

    def __init__(s, name, frame=None):
        s.name = name; s.frame = frame; s.verts = []; s.faces = []
        Part.all[name] = s

    def face(s, points, mat, colour=WHITE, uvs=None):
        k = len(s.verts)
        s.verts.extend(points)
        s.faces.append((list(range(k, k + len(points))), mat, lin(colour), uvs))

    def grid(s, rows, mat, colour, closed=True):
        """Rings of points, each counter-clockwise as seen from ahead of the row order."""
        k = len(s.verts); n = len(rows[0]); c = lin(colour)
        for r in rows: s.verts.extend(r)
        for i in range(len(rows) - 1):
            for j in range(n if closed else n - 1):
                j2 = (j + 1) % n
                s.faces.append(([k + i * n + j, k + i * n + j2, k + (i + 1) * n + j2, k + (i + 1) * n + j], mat, c, None))
        return k


STILL = Part('Desk')


def rounded(points, r, inset=0.0, n=5):
    """A polygon (counter-clockwise) with its corners rounded, moved inwards by `inset` (< r)."""
    out = []; m = len(points)
    for i in range(m):
        p, a, b = Vector(points[i]), Vector(points[i - 1]), Vector(points[(i + 1) % m])
        da, db = (a - p).normalized(), (b - p).normalized()
        half = math.acos(max(-1, min(1, da.dot(db)))) / 2
        centre = p + (da + db).normalized() * (r / math.sin(half))
        na, nb = Vector((da.y, -da.x)), Vector((-db.y, db.x))   # outwards of the two sides
        # (counter-clockwise: the side before the corner runs along -da, its outside is to its right)
        na = Vector((-da.y, da.x)); nb = Vector((db.y, -db.x))
        t0 = math.atan2(na.y, na.x); t1 = math.atan2(nb.y, nb.x)
        while t1 < t0: t1 += math.tau
        for k in range(n + 1):
            t = t0 + (t1 - t0) * k / n
            out.append(centre + Vector((math.cos(t), math.sin(t))) * (r - inset))
    return out


def rect(a, b, w, h):
    return [(a - w / 2, b - h / 2), (a + w / 2, b - h / 2), (a + w / 2, b + h / 2), (a - w / 2, b + h / 2)]


def plate(part, fr, points, r, h0, h1, mat='plastic', colour=CHAR, bevel=.0012, region=None, n=5, top=True):
    """A flat piece with rounded corners and a broken edge; `region`: its face is that part of the picture."""
    low = rounded(points, r, 0, n); high = rounded(points, r, bevel, n)
    rows = [[fr.p(q.x, q.y, h0) for q in low], [fr.p(q.x, q.y, h1 - bevel) for q in low], [fr.p(q.x, q.y, h1) for q in high]]
    part.grid(rows, mat, colour)
    if top: part.face(rows[-1], 'print' if region else mat, colour, [region.uv(q.x, q.y) for q in high] if region else None)


def turned(part, fr, a, b, profile, mat='plastic', colour=BLACK, n=32, region=None, face_mat=None):
    """Turned about the panel's normal; the profile (radius, height) runs from the outside up and in."""
    rows = []
    top = profile[-1][0] < 1e-6
    for r, h in (profile[:-1] if top else profile):
        rows.append([fr.p(a + r * math.cos(i * math.tau / n), b + r * math.sin(i * math.tau / n), h) for i in range(n)])
    k = part.grid(rows, mat, colour)
    if top:
        r = profile[-2][0]
        last = rows[-1]
        if abs(profile[-1][1] - profile[-2][1]) < 1e-6:
            uvs = [region.uv(r * math.cos(i * math.tau / n), r * math.sin(i * math.tau / n)) for i in range(n)] if region else None
            part.face(last, face_mat or mat, colour, uvs)
        else:
            c = len(part.verts); part.verts.append(fr.p(a, b, profile[-1][1])); base = k + (len(rows) - 1) * n
            for i in range(n):
                part.faces.append(([base + i, base + (i + 1) % n, c], mat, lin(colour), None))


def tube(part, points, r, mat='plastic', colour=BLACK, n=12, caps=True):
    pts = [Vector(p) for p in points]; radii = r if isinstance(r, (list, tuple)) else [r] * len(pts)
    rows = []; a = None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if a is None: a = t.orthogonal().normalized()
        a = (a - t * a.dot(t)).normalized(); b = t.cross(a)
        rows.append([p + (a * math.cos(j * math.tau / n) + b * math.sin(j * math.tau / n)) * radii[i] for j in range(n)])
    part.grid(rows, mat, colour)
    if caps:
        part.face(list(reversed(rows[0])), mat, colour); part.face(rows[-1], mat, colour)


def curve(points, steps=6):
    p = [Vector(points[0])] + [Vector(x) for x in points] + [Vector(points[-1])]; out = []
    for j in range(1, len(p) - 2):
        a, b, c, d = p[j - 1:j + 3]
        for i in range(steps):
            t = i / steps
            out.append(.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3))
    return out + [p[-2]]


# --- The picture: lettering and dial faces -----------------------------------------------------
class Region:
    all = {}

    def __init__(s, name, w, h, scale, base):
        s.name, s.w, s.h, s.scale, s.base = name, w, h, scale * 1000 * DETAIL, base   # scale in pixels a millimetre
        s.pw, s.ph = math.ceil(w * s.scale) + 8, math.ceil(h * s.scale) + 8
        s.ops = []; s.under = []; s.x = s.y = 0
        Region.all[name] = s

    def uv(s, a, b):
        """A spot of the picture; where it lies there is known when all of it is packed."""
        return (s, a, b)

    def place(s, a, b):
        return ((s.x + s.pw / 2 + a * s.scale) / SIZE, (s.y + s.ph / 2 + b * s.scale) / SIZE)

    def poly(s, points, colour): s.ops.append(('poly', [tuple(p)[:2] for p in points], colour))
    def rect(s, a, b, w, h, colour, r=0.0):
        s.poly(rounded(rect(a, b, w, h), r) if r else rect(a, b, w, h), colour)
    def disc(s, a, b, r, colour, n=64):
        s.poly([(a + r * math.cos(i * math.tau / n), b + r * math.sin(i * math.tau / n)) for i in range(n)], colour)
    def line(s, a, b, a2, b2, w, colour):
        d = Vector((a2 - a, b2 - b)).normalized() * (w / 2); q = Vector((-d.y, d.x))
        s.poly([(a + q.x, b + q.y), (a - q.x, b - q.y), (a2 - q.x, b2 - q.y), (a2 + q.x, b2 + q.y)][::-1], colour)
    def arc(s, a, b, r, w, t0, t1, colour):
        """A band, angles in degrees clockwise from the top."""
        n = max(4, int(abs(t1 - t0) / 3))
        for i in range(n):
            x0, x1 = (math.radians(t0 + (t1 - t0) * k / n) for k in (i, i + 1))
            q = lambda t, rr: (a + rr * math.sin(t), b + rr * math.cos(t))
            s.poly([q(x0, r - w / 2), q(x1, r - w / 2), q(x1, r + w / 2), q(x0, r + w / 2)], colour)
    def text(s, words, a, b, cap, colour, align='CENTER', turn=0.0, width=0.0):
        """`cap`: the height of a capital; several lines with a line break; no wider than `width`."""
        s.ops.append(('text', words, a, b, cap, colour, align, turn, width))
    def soft(s, a, b, r, reach=.006, dark=.55):
        """The dusk round a fitting that stands on the panel."""
        base = lin(s.base)
        for i in range(7):
            t = i / 6; k = 1 - (1 - dark) * t * t
            s.under.append(('disc_lin', a, b, r + reach * (1 - t), tuple(c * k for c in base[:3]) + (1,)))


def pack():
    """Every region its place in the picture: the largest first, each where it leaves the least over."""
    free = [(0, 0, SIZE, SIZE)]
    for r in sorted(Region.all.values(), key=lambda r: -max(r.pw, r.ph)):
        fits = [(min(w - r.pw, h - r.ph), y, x) for x, y, w, h in free if w >= r.pw and h >= r.ph]
        if not fits: print('AREA %.2f' % (sum(q.pw * q.ph for q in Region.all.values()) / SIZE ** 2))
        assert fits, 'the picture is full at ' + r.name
        _, r.y, r.x = min(fits)
        left = []
        for x, y, w, h in free:
            if r.x >= x + w or r.x + r.pw <= x or r.y >= y + h or r.y + r.ph <= y: left.append((x, y, w, h)); continue
            if r.x > x: left.append((x, y, r.x - x, h))
            if r.x + r.pw < x + w: left.append((r.x + r.pw, y, x + w - r.x - r.pw, h))
            if r.y > y: left.append((x, y, w, r.y - y))
            if r.y + r.ph < y + h: left.append((x, r.y + r.ph, w, y + h - r.y - r.ph))
        inside = lambda p, q: p[0] >= q[0] and p[1] >= q[1] and p[0] + p[2] <= q[0] + q[2] and p[1] + p[3] <= q[1] + q[3]
        left = list(dict.fromkeys(left))
        free = [p for p in left if not any(p != q and inside(p, q) for q in left)]
    print('PICTURE %d parts, %.0f %% used' % (len(Region.all), 100 * sum(r.pw * r.ph for r in Region.all.values()) / SIZE ** 2))


# --- Fittings ----------------------------------------------------------------------------------
def screw(fr, a, b, r=.0042, h=0.0):
    turned(STILL, fr, a, b, [(r, h), (r, h + .0014), (r * .82, h + .0022), (r * .5, h + .0022), (r * .42, h + .0008), (0, h + .0008)], 'metal', STEEL, 14)


def bezel(fr, a, b, r, lens, region=None, colour=SILVER):
    if region: region.soft(a, b, r)
    turned(STILL, fr, a, b, [(r, 0), (r, .003), (r * .93, .0050), (lens + .0016, .0056), (lens + .0006, .0040), (lens + .0006, .0015)], 'metal', colour, 32)


def lens(part, fr, a, b, r, colour, h=.0015):
    turned(part, fr, a, b, [(r, h), (r, h + .0042), (r * .88, h + .0062), (r * .62, h + .0074), (r * .3, h + .0080), (0, h + .0081)], 'gloss', colour, 24)


def lamp(fr, a, b, colour, region, words, name=None, r=.0172, rl=.0120, drop=.0252, ink=WHITE, cap=.0034, width=.052):
    """A round lamp with its words below. With a name it is a part that can light; without, it stays dark."""
    bezel(fr, a, b, r, rl, region)
    part = Part(name, fr.at(a, b)) if name else STILL
    lens(part, fr, a, b, rl, DIM[colour] if colour in DIM else colour)
    if words: region.text(words, a, b - drop, cap, ink, width=width)


def push(fr, a, b, colour, region, words, name=None, r=.0205, drop=.0245, ink=INK, cap=.0032, width=.05):
    """A large plain push button."""
    region.soft(a, b, r)
    turned(STILL, fr, a, b, [(r, 0), (r, .004), (r * .93, .0060), (r * .80, .0062), (r * .78, .003)], 'gloss', colour, 36)
    part = Part(name, fr.at(a, b)) if name else STILL
    turned(part, fr, a, b, [(r * .77, .001), (r * .77, .0090), (r * .68, .0110), (r * .3, .0104), (0, .0102)], 'gloss', colour, 36)
    if words: region.text(words, a, b - drop, cap, ink, width=width)


def mushroom(fr, a, b, region, words, drop=.0265, ink=INK, r=.0205):
    region.soft(a, b, r * .95, .008)
    turned(STILL, fr, a, b, [(.0155, 0), (.0155, .003), (.0140, .0045), (.0098, .0045), (.0098, .014)], 'metal', SILVER, 28)
    turned(STILL, fr, a, b, [(.0100, .012), (r * .86, .0150), (r, .0185), (r, .0235), (r * .94, .0275), (r * .80, .0296), (0, .0296)], 'gloss', RED, 36, arrows, 'print')
    region.text(words, a, b - drop, .0032, ink, width=.05)


def rotary(fr, a, b, region, words, marks, name=None, at=0.0, r=.0170, ink=INK, drop=.0245, reach=.0225, cap=.0030):
    """A round switch with a black grip. `at`: where it stands at rest, degrees clockwise from the top.
    `marks`: (degrees, words) round it."""
    bezel(fr, a, b, r, r * .68, region)
    part = Part(name, fr.at(a, b)) if name else STILL
    g = fr.at(a, b).turned(-at)
    turned(part, g, 0, 0, [(r * .66, .001), (r * .66, .0085), (r * .60, .0100), (0, .0100)], 'plastic', BLACK, 28)
    plate(part, g, rect(0, r * .16, r * .50, r * 1.75), r * .2, .009, .0205, 'plastic', BLACK, .0022, n=3)
    plate(part, g, rect(0, r * .55, r * .11, r * .82), r * .04, .0200, .0207, 'plastic', WHITE, .0001, n=1)
    if words: region.text(words, a, b - drop, .0032, ink, width=.054)
    for deg, word in marks:
        t = math.radians(deg)
        region.text(word, a + math.sin(t) * reach, b + math.cos(t) * reach, cap, ink)


def needle(name, fr, a, b, length, tail, width, h, colour, at, hub=.0045, tip=.25):
    """A pointer turning about (a, b); at rest it stands `at` degrees clockwise from the top."""
    part = Part(name, fr.at(a, b)); g = fr.at(a, b, h).turned(-at)
    w = width / 2
    pts = [Vector(p) for p in [(-w * .8, -tail), (w * .8, -tail), (w, 0), (w * tip, length), (-w * tip, length), (-w, 0)]]
    low = [g.p(q.x, q.y, 0) for q in pts]; high = [g.p(q.x, q.y, .0008) for q in pts]
    part.grid([low, high], 'plastic', colour); part.face(high, 'plastic', colour)
    turned(part, g, 0, 0, [(hub, 0), (hub, .0014), (hub * .8, .0022), (0, .0022)], 'plastic', colour, 20)
    return part


# --- The panels -------------------------------------------------------------------------------
TABLE = 2.022
deskfr = Frame((0, 0, TABLE), (1, 0, 0), (0, 1, 0))
main = Frame((0, 10.33, 2.162), (1, 0, 0), (0, .18, .983666))
HIGH = .268
FACE = .013        # the panels' faces over the fascia's own plane

arrows = Region('arrows', .036, .036, 5, RED)
arrows.arc(0, 0, .0102, .0017, 20, 110, '#e8d9a0'); arrows.arc(0, 0, .0102, .0017, 140, 230, '#e8d9a0'); arrows.arc(0, 0, .0102, .0017, 260, 350, '#e8d9a0')
for t in (110, 230, 350):
    x = math.radians(t); d = math.radians(t + 24)
    arrows.poly([(.0077 * math.sin(x), .0077 * math.cos(x)), (.0102 * math.sin(d), .0102 * math.cos(d)), (.0127 * math.sin(x), .0127 * math.cos(x))][::-1], '#e8d9a0')


def upright(name, a, w, scale, words, screws=True):
    """One dark panel of the front, its face a part of the picture."""
    fr = main.at(a, 0, FACE)
    reg = Region(name, w, HIGH, scale, CHAR)
    plate(STILL, fr, rect(0, 0, w + .010, HIGH + .010), .014, -.012, -.0045, 'plastic', RUBBER, .001)
    plate(STILL, fr, rect(0, 0, w, HIGH), .012, -.006, 0, 'plastic', CHAR, .0010, reg)
    if screws:
        for x in (-1, 1):
            for y in (-1, 1): screw(fr, x * (w / 2 - .010), y * (HIGH / 2 - .010))
    if words: reg.text(words, 0, -HIGH / 2 + .0085, .0034, WHITE)
    return fr, reg


def display(fr, w, h, sw, sh, name=None, dy=0.0):
    """A screen in its deep black case; with a name the glass is a screen of the game."""
    plate(STILL, fr, rect(0, dy, w, h), .012, 0, .018, 'plastic', BLACK, .003)
    # The raised frame round the glass, then the glass lying lower.
    outer = [Vector(p) for p in rect(0, dy, sw + .034, sh + .034)]; inner = [Vector(p) for p in rect(0, dy, sw, sh)]
    ro = rounded([tuple(p) for p in outer], .008, 0, 4); ri = rounded([tuple(p) for p in inner], .002, 0, 4)
    rows = [[fr.p(q.x, q.y, .018) for q in ro], [fr.p(q.x, q.y, .0215) for q in rounded([tuple(p) for p in outer], .008, .0025, 4)],
            [fr.p(q.x, q.y, .0215) for q in rounded([tuple(p) for p in rect(0, dy, sw + .010, sh + .010)], .004, 0, 4)], [fr.p(q.x, q.y, .0182) for q in ri]]
    STILL.grid(rows, 'plastic', '#22262a')
    part = Part(name, fr.at(0, dy, .0183)) if name else STILL
    q = rect(0, dy, sw + .002, sh + .002)
    part.face([fr.p(x, y, .0183) for x, y in q], 'glass', '#05070a', [(0, 0), (1, 0), (1, 1), (0, 1)] if name else None)
    for x in (-1, 1):
        for y in (-1, 1): screw(fr, x * (w / 2 - .013), dy + y * (h / 2 - .010), .0046, .018)

# 3. The train screen.
fr, reg = upright('tcms', -.801, .342, 1.6, 'TFT DISPLAY')
display(fr, .311, .236, .2112, .1584, 'Screen_train', .004)
for i in range(3): turned(STILL, fr, -.134, .068 - .010 * i, [(.0022, .018), (.0022, .0190), (0, .0190)], 'gloss', ['#2d7a3c', '#5d6468', '#5d6468'][i], 10)

# 4. Kavach: its place, its keys, its screen switched off.
fr, reg = upright('tcas', -.439, .342, 2.6, 'TCAS / KAVACH')
plate(STILL, fr, rect(0, .017, .312, .214), .010, 0, .016, 'plastic', '#26292c', .003)
plate(STILL, fr, rect(0, .026, .232, .164), .006, .012, .0185, 'plastic', BLACK, .002)
STILL.face([fr.p(x, y, .0187) for x, y in rect(0, .026, .214, .146)], 'glass', '#05070a')
for i in range(6):
    for x in (-1, 1):
        plate(STILL, fr, rect(x * .1345, .0905 - i * .0258, .022, .0165), .003, .014, .0195, 'plastic', GREYKEY, .0016, n=3)
for i in range(7):
    plate(STILL, fr, rect(-.093 + i * .031, -.0725, .022, .0125), .003, .014, .0190, 'plastic', GREYKEY, .0016, n=3)
for i, c in enumerate([BLACK, GREEN, GREEN, BLUE, RED]):
    x = -.090 + i * .045
    reg.soft(x, -.1055, .012, .004)
    turned(STILL, fr, x, -.1055, [(.0120, 0), (.0120, .003), (.0108, .0045), (.0088, .0045), (.0086, .002)], 'metal', SILVER, 26)
    turned(STILL, fr, x, -.1055, [(.0084, .001), (.0084, .0085), (.0070, .0100), (0, .0100)], 'gloss', c, 24)

# 5. The speed recorder.
fr, reg = upright('speed', -.127, .237, 1.6, 'SPEED RECORDER')
CASE = '#b3bbb9'
plate(STILL, fr, rect(0, .003, .195, .234), .004, 0, .008, 'plastic', CASE, .002)
rec = Region('recorder', .141, .198, 4.6, '#c1c9c6')
plate(STILL, fr, rect(0, .003, .147, .204), .003, .008, .0100, 'plastic', '#7f8886', .001)
plate(STILL, fr, rect(0, .003, .141, .198), .002, .010, .0125, 'plastic', '#c1c9c6', .0006, top=False)
STILL.face([fr.p(x, y + .003, .0125) for x, y in rect(0, 0, .1398, .1968)], 'print', WHITE, [rec.uv(x, y) for x, y in rect(0, 0, .1398, .1968)])
for x in (-1, 1):
    for y in (-1, 1): screw(fr, x * .084, .003 + y * .108, .0072, .008)
f2 = fr.at(0, .003, .0125)
DY = .0315                                  # the dial's middle
DIALR = .0605
speed = Region('speed_dial', .126, .126, 7.0, '#e9ece6')
speed.disc(0, 0, .0605, '#e9ece6', 128)
speed.arc(0, 0, .0588, .0006, -121, 121, INK)
for i in range(0, 101):
    v = i * 2; t = math.radians(-120 + 1.2 * v)
    big, mid = v % 20 == 0, v % 10 == 0
    r0 = .0500 if big else (.0530 if mid else .0552)
    speed.line(r0 * math.sin(t), r0 * math.cos(t), .0590 * math.sin(t), .0590 * math.cos(t), .0013 if big else (.0009 if mid else .0005), INK)
    if big: speed.text(str(v), .0415 * math.sin(t), .0415 * math.cos(t), .0062, INK)
speed.text('km/h', 0, .0225, .0050, INK)
rec.disc(0, DY, DIALR + .003, '#8e9795', 96)
turned(STILL, f2, 0, DY, [(DIALR + .0022, 0), (DIALR + .0022, .0042), (DIALR + .0008, .0050), (DIALR - .0006, .0050), (DIALR - .0008, .0012)], 'metal', '#8d9291', 72)
# The face is cut off by the strip below it: a circle with its lower part left out.
cut = -.0335
t0 = math.acos(-cut / DIALR)                # from the bottom
ring = [(DIALR * math.sin(t), -DIALR * math.cos(t)) for t in [t0 + (math.tau - 2 * t0) * i / 90 for i in range(91)]]
STILL.face([f2.p(x, y + DY, .0014) for x, y in ring], 'dial', WHITE, [speed.uv(x, y) for x, y in ring])
STILL.face([f2.p(x, y + DY - .0225, .0030) for x, y in rect(0, 0, .058, .0205)], 'glass', '#1b2422')
plate(STILL, f2, rect(0, DY - .0225, .062, .0245), .002, .001, .0028, 'plastic', '#3b4343', .0006, n=2)
needle('Needle_speed', f2, 0, DY, .0510, .0125, .0036, .0042, INK, -120, .0052, .18)
plate(STILL, f2, rect(0, -.0190, .1175, .0290), .003, 0, .0085, 'plastic', '#8f1d18', .002)
label = Region('strip', .070, .017, 3, WHITE)
STILL.face([f2.p(x - .009, y - .0190, .0087) for x, y in rect(0, 0, .070, .017)], 'print', WHITE, [label.uv(x, y) for x, y in rect(0, 0, .070, .017)])
turned(STILL, f2, .0385, -.0175, [(.0090, .008), (.0090, .0098), (.0075, .0110), (0, .0110)], 'metal', STEEL, 24)
plate(STILL, f2, rect(.0385, -.0175, .0016, .0130), .0006, .0108, .0113, 'plastic', INK, .0001, n=1)
keys = Region('keypad', .089, .0455, 6.0, '#2f6fae')
keys.rect(0, 0, .0855, .0420, '#d9c84a', .004); keys.rect(0, 0, .0843, .0408, '#2f6fae', .0036)
for i, k in enumerate(['0', '1', '2', '3', '4', '5', '6', '7', '8', '9']):
    x, y = -.0315 + (i % 5) * .0130, .0125 - (i // 5) * .0122
    keys.rect(x, y, .0102, .0092, INK, .0014); keys.text(k, x, y, .0040, WHITE)
for i, k in enumerate(['LOAD', 'DISP', 'DRIVER\nNUM', 'TRAIN\nNUM']):
    x = -.0302 + i * .0166
    keys.rect(x, -.0119, .0136, .0092, INK, .0014); keys.text(k, x, -.0119, .0017, WHITE, width=.0122)
for i, k in enumerate(['CANCEL', 'ENTER']):
    keys.rect(.0350, .0095 - i * .0190, .0098, .0160, INK, .0014); keys.text(k, .0350, .0095 - i * .0190, .0017, WHITE, turn=90)
plate(STILL, f2, rect(-.0170, -.0660, .089, .0455), .004, 0, .0016, 'plastic', '#2f6fae', .0004, n=3, top=False)
STILL.face([f2.p(x - .0170, y - .0660, .0017) for x, y in rect(0, 0, .0875, .0440)], 'print', WHITE, [keys.uv(x, y) for x, y in rect(0, 0, .0875, .0440)])
rec.rect(.0490, -.0660, .0215, .0465, '#d8b21c', .0015)
rec.text('MEMORY\nFREEZE', .0490, -.0480, .0022, INK, width=.019)
rec.line(.0385, -.0535, .0595, -.0535, .0008, INK)
rec.text('BREAK\nTHIS GLASS\nTO WORK\nTHE SWITCH', .0490, -.0705, .0021, INK, width=.019)
for x in (-1, 1): rec.disc(x * .0585, .0720, .0024, '#3e8f4c'); rec.rect(x * .0585, .0665, .0125, .0032, WHITE)
for x, y in [(-.034, .0905), (.036, .0905), (-.0605, .0850), (.0605, .0850), (-.0605, .0035), (.0605, .0035), (-.0605, -.0380), (.0605, -.0380), (-.0605, -.0930), (-.016, -.0930), (.0350, -.0930), (.0605, -.0930)]:
    rec.disc(x, y, .0028, '#98a09e'); rec.line(x - .0017, y, x + .0017, y, .0005, INK); rec.line(x, y - .0017, x, y + .0017, .0005, INK)
plate(STILL, f2, rect(.0490, .0880, .0125, .0190), .001, 0, .006, 'metal', STEEL, .001, n=2)
plate(STILL, f2, rect(.0490, .0870, .0045, .0110), .001, .005, .0075, 'plastic', WHITE, .0006, n=2)

# 6. The sixteen lamps.
fr, reg = upright('lamps', .151, .272, 4.0, None)
LAMPS = [
    [('NOT ALL\nPANTO UP', 'yellow', None), ('NOT ALL\nVCB CLOSED', 'yellow', None), ('EMR BRAKE', 'red', 'Lamp_emr_brake'), ('EMR OFF', 'red', None)],
    [('MIN 1 PB\nAPPLIED', 'red', None), ('MIN 1 AS\nFAILED', 'yellow', None), ('MIN 1 BRK\nAPPLIED', 'red', 'Lamp_brake'), ('MIN 1 DOOR\nOPENED', 'red', 'Lamp_door_open')],
    [('AC FAULT', 'red', None), ('SPARE', 'clear', None), ('MIN 1 VCB\nCLOSED', 'blue', None), ('RDM', 'blue', None)],
    [('OHE\nAVAILABLE', 'green', None), ('ALL DOORS\nCLOSED', 'green', 'Lamp_doors_closed'), ('SINGLE UNIT\nOPERATION', 'yellow', None), ('TCN FAILURE', 'red', None)]]
for j, row in enumerate(LAMPS):
    for i, (words, colour, name) in enumerate(row):
        lamp(fr, -.0828 + i * .0552, .1005 - j * .0600, colour, reg, words, name)

# 7. The communication screen and its lamps.
fr, reg = upright('mcp', .456, .303, 2.8, 'MCP UNIT')
for i, (words, colour, name) in enumerate([('MIN 1\nPANTO UP', 'blue', 'Lamp_panto'), ('SPARE', 'clear', None), ('SPARE', 'clear', None), ('SPARE', 'clear', None), ('MIN 1 PO', 'yellow', None)]):
    lamp(fr, -.1106 + i * .0553, .0985, colour, reg, words, name)
plate(STILL, fr, rect(0, -.0350, .251, .148), .009, 0, .014, 'plastic', '#8b9195', .003)
plate(STILL, fr, rect(-.0220, -.0320, .168, .097), .003, .0135, .0150, 'plastic', BLACK, .0008, n=3)
STILL.face([fr.p(x, y, .0152) for x, y in rect(-.0220, -.0320, .1565, .0865)], 'glass', '#05070a')
plate(STILL, fr, rect(.0880, -.0140, .034, .062), .003, .0135, .0200, 'plastic', BLACK, .002, n=3)
grille = Region('grille', .036, .036, 4, '#8b9195')
for i in range(-3, 4):
    for j in range(-3, 4):
        if i * i + j * j <= 10: grille.disc(i * .0042, j * .0042, .0015, INK, 12)
STILL.face([fr.p(x + .0880, y - .0740, .0142) for x, y in rect(0, 0, .034, .034)], 'print', WHITE, [grille.uv(x, y) for x, y in rect(0, 0, .034, .034)])
for x in (-1, 1):
    for y in (-1, 1): screw(fr, x * .118, -.0350 + y * .0665, .0040, .014)

# 8. The camera screen.
fr, reg = upright('cctv', .801, .342, 1.6, 'TFT DISPLAY')
display(fr, .311, .236, .2112, .1584, None, .004)
for i in range(3): turned(STILL, fr, -.134, .068 - .010 * i, [(.0022, .018), (.0022, .0190), (0, .0190)], 'gloss', '#5d6468', 10)

# --- The corners and the wings ----------------------------------------------------------------
LEAN = math.radians(12)
P = [(-.985, 10.285), (-1.235, 10.055), (-1.345, 9.665)]       # the feet of the upright faces, left


def corner(p, q):
    """A panel's frame from foot p (the viewer's left) to q, leaning back; its origin the middle of its foot."""
    u = Vector((q[0] - p[0], q[1] - p[1], 0)).normalized(); flat = Vector((u.y, -u.x, 0))
    v = Vector((0, 0, 1)) * math.cos(LEAN) - flat * math.sin(LEAN)
    return Frame(((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, TABLE), u, v)


def side_panel(name, fr, points, scale):
    xs = [p[0] for p in points]; ys = [p[1] for p in points]
    reg = Region(name, 2 * max(map(abs, xs)), 2 * max(ys), scale, CHAR)
    f = fr.at(0, 0, .010)
    grow = lambda p, d: (p[0] + (d if p[0] > 0 else -d), p[1] + (d if p[1] > .05 else -d))
    plate(STILL, f, [grow(p, .005) for p in points], .012, -.014, -.0045, 'plastic', RUBBER, .001)
    plate(STILL, f, points, .010, -.006, 0, 'plastic', CHAR, .0010, reg)
    cx, cy = sum(xs) / 4, sum(ys) / 4
    for x, y in points:
        screw(f, x + (.011 if x < cx else -.011), y + (.012 if y < cy else -.014))
    return f, reg


def gauge(fr, a, b, r, region, words, unit, marks=14):
    """A round air gauge: dark face, yellow-green scale 0 to 14, white needles."""
    region.soft(a, b, r, .007)
    turned(STILL, fr, a, b, [(r, 0), (r, .013), (r * .96, .0165), (r * .84, .0165), (r * .80, .012), (r * .795, .0055)], 'plastic', BLACK, 56)
    dr = r * .80
    face = Region('dial_' + region.name + '_' + words, 2 * dr + .002, 2 * dr + .002, 6.0, '#121517')
    face.disc(0, 0, dr, '#121517', 96)
    G = '#c9d64a'
    face.arc(0, 0, dr * .90, dr * .012, -135, 135, G)
    for i in range(marks * 5 + 1):
        t = math.radians(-135 + 270 * i / (marks * 5)); big = i % 5 == 0
        r0 = dr * (.76 if big else .84)
        face.line(r0 * math.sin(t), r0 * math.cos(t), dr * .90 * math.sin(t), dr * .90 * math.cos(t), dr * (.024 if big else .012), G)
        n = i // 5
        if big and (n % 2 == 0 or r > .075): face.text(str(n), dr * .62 * math.sin(t), dr * .62 * math.cos(t), dr * .115, G)
    face.text(unit, 0, dr * .30, dr * .095, G); face.text(words, 0, -dr * .40, dr * .12, WHITE)
    ringpts = [(dr * math.cos(i * math.tau / 56), dr * math.sin(i * math.tau / 56)) for i in range(56)]
    STILL.face([fr.p(a + x, b + y, .0056) for x, y in ringpts], 'dial', WHITE, [face.uv(x, y) for x, y in ringpts])
    for t in (90, 210, 330): screw(fr, a + r * .90 * math.cos(math.radians(t)), b + r * .90 * math.sin(math.radians(t)), .0028, .0163)
    return dr


# 2. The two air gauges.
cl = corner(P[1], P[0])
f, reg = side_panel('gauges', cl, [(-.135, .014), (.135, .014), (.135, .240), (-.135, .194)], 2.6)
for x, y, words, names in [(.058, .166, 'BC-AR', ('Needle_bc', 'Needle_ar')), (-.058, .096, 'MR-BP', ('Needle_mr', 'Needle_bp'))]:
    dr = gauge(f, x, y, .0600, reg, words, 'kg/cm²')
    needle(names[0], f, x, y, dr * .80, dr * .2, .0030, .0070, WHITE, -135, .0042)
    needle(names[1], f, x, y, dr * .62, dr * .2, .0044, .0092, WHITE, -135, .0036, .5)
reg.text('BC-AR GAUGE', .070, .0985, .0032, WHITE); reg.text('MR-BP GAUGE', -.058, .0285, .0032, WHITE)
plate(STILL, f, rect(.092, .058, .046, .044), .004, 0, .010, 'plastic', BLACK, .002, n=3)
plate(STILL, f, rect(.092, .058, .034, .008), .002, .009, .0112, 'plastic', '#2a2e31', .001, n=2)
reg.text('USB PORT', .092, .0285, .0032, WHITE)

# 1. The left wing: lights, wiper, battery.
wl = corner(P[2], P[1])
f, reg = side_panel('wing_left', wl, [(-.185, .013), (.182, .013), (.182, .203), (-.185, .072)], 3.6)
two = lambda: [(-45, 'OFF'), (45, 'ON')]
rotary(f, -.150, .047, reg, 'CAB LIGHT (D)', two(), 'Switch_cab_light', -45, ink=WHITE, drop=.0225, reach=.0235)
rotary(f, -.092, .047, reg, 'CAB EMY LIGHT', two(), None, -45, ink=WHITE, drop=.0225, reach=.0235)
rotary(f, -.034, .047, reg, 'SPOT LIGHT (D)', two(), None, -45, ink=WHITE, drop=.0225, reach=.0235)
rotary(f, .026, .047, reg, 'HL BR/DIM', [(-45, 'OFF'), (0, 'BR'), (45, 'DIM')], 'Switch_headlight', -45, ink=WHITE, drop=.0225, reach=.0235)
bezel(f, -.058, .0985, .0150, .0100, reg); lens(STILL, f, -.058, .0985, .0100, DIM['blue'])
reg.text('BAT V TEST', -.058, .0800, .0030, WHITE)
wx, wy = .004, .1165
reg.soft(wx, wy, .026, .006)
plate(STILL, f, rect(wx, wy, .042, .042), .003, 0, .004, 'plastic', BLACK, .001, n=3)
wip = Region('wiper', .042, .042, 6, BLACK)
for a_, b_, t_ in [(0, .0170, 'OFF'), (.0163, 0, 'INT'), (0, -.0170, 'SLOW'), (-.0163, 0, 'FAST')]: wip.text(t_, a_, b_, .0026, WHITE)
STILL.face([f.p(x + wx, y + wy, .0041) for x, y in rect(0, 0, .0400, .0400)], 'print', WHITE, [wip.uv(x, y) for x, y in rect(0, 0, .0400, .0400)])
part = Part('Switch_wiper', f.at(wx, wy))
g = f.at(wx, wy)
turned(part, g, 0, 0, [(.0115, .003), (.0112, .0085), (.0104, .0095), (0, .0095)], 'metal', STEEL, 28)
plate(part, g, rect(0, .0010, .0085, .0215), .003, .009, .0195, 'metal', STEEL, .002, n=3)
plate(part, g, rect(0, .0070, .0016, .0080), .0005, .0190, .0197, 'plastic', INK, .0001, n=1)
reg.text('WIPER CONTROL', wx, .0895, .0030, WHITE)
vx, vy = .122, .1130
reg.soft(vx, vy, .058, .006, .7)
plate(STILL, f, rect(vx, vy, .090, .090), .003, 0, .009, 'plastic', BLACK, .002, n=3)
volt = Region('volts', .080, .080, 5, '#e9ece6')
VC = (0, -.028)
for i in range(31):
    t = math.radians(-46 + 92 * i / 30); big = i % 10 == 0; r0 = .0440 if big else (.0465 if i % 5 == 0 else .0480)
    volt.line(VC[0] + r0 * math.sin(t), VC[1] + r0 * math.cos(t), VC[0] + .0510 * math.sin(t), VC[1] + .0510 * math.cos(t), .0010 if big else .0005, INK)
    if big: volt.text(str(i * 5), VC[0] + .0375 * math.sin(t), VC[1] + .0375 * math.cos(t), .0048, INK)
volt.arc(VC[0], VC[1], .0510, .0005, -46, 46, INK); volt.text('V', 0, -.008, .0090, INK)
volt.rect(0, -.0345, .080, .011, BLACK)
STILL.face([f.p(x + vx, y + vy, .0092) for x, y in rect(0, 0, .0790, .0790)], 'dial', WHITE, [volt.uv(x, y) for x, y in rect(0, 0, .0790, .0790)])
needle('Needle_volts', f, vx + VC[0], vy + VC[1], .0470, .003, .0022, .0102, INK, -46, .0030)
reg.text('VOLTMETER', vx, .0600, .0032, WHITE)

# 9. The assistant's brake pipe gauge.
R = [(-x, y) for x, y in P]
f, reg = side_panel('gauge_bp', corner(R[0], R[1]), [(-.135, .014), (.135, .014), (.135, .194), (-.135, .240)], 2.2)
dr = gauge(f, -.022, .121, .0850, reg, 'BP', 'kg/cm²')
needle('Needle_bp_assistant', f, -.022, .121, dr * .80, dr * .2, .0036, .0070, WHITE, -135, .0050)
reg.text('BP GAUGE', -.022, .0245, .0034, WHITE)

# 10. The right wing: the doors.
f, reg = side_panel('wing_right', corner(R[1], R[2]), [(-.182, .013), (.185, .013), (.185, .072), (-.182, .203)], 2.4)
for i, w_ in enumerate(['DOOR OPEN\nLEFT', 'DOOR OPEN\nLEFT', 'DOOR OPEN\nRIGHT', 'DOOR OPEN\nRIGHT']):
    lamp(f, -.150 + i * .044, .138 if i < 3 else .1330, 'green', reg, w_, None, .0145, .0100, .0205, WHITE, .0026, .040)
for i, (w_, c_) in enumerate([('DOOR\nENABLE', 'yellow'), ('DOOR\nCLOSE', 'blue'), ('RMPU ON', 'yellow')]):
    lamp(f, -.150 + i * .044, .080, c_, reg, w_, None, .0145, .0100, .0205, WHITE, .0026, .040)
rotary(f, .000, .072, reg, 'RMPU CONTROL', two(), None, -45, .0145, WHITE, .0205, .0205, .0026)
rotary(f, .060, .046, reg, 'CAB AC', two(), None, -45, .0145, WHITE, .0205, .0205, .0026)

# --- The table --------------------------------------------------------------------------------
NEAR, FARY = 9.905, 10.252              # the plates' edges
MID = (NEAR + FARY) / 2
DEEP = FARY - NEAR


def table_plate(name, a, w, scale, words):
    fr = deskfr.at(a, MID, .006)
    reg = Region(name, w, DEEP, scale, PLATE)
    plate(STILL, fr, rect(0, 0, w + .006, DEEP + .006), .017, -.006, -.0035, 'plastic', RUBBER, .0006)
    plate(STILL, fr, rect(0, 0, w, DEEP), .015, -.005, 0, 'plastic', PLATE, .0012, reg)
    for x in (-1, 1):
        for y in (-1, 1): screw(fr, x * (w / 2 - .012), y * (DEEP / 2 - .013))
    if words: reg.text(words, 0, -DEEP / 2 + .023, .0042, INK)
    return fr, reg


# 6.1 The brake controller: the air brake by hand, the back-up.
fr, reg = table_plate('brake', -.863, .151, 2.6, None)
bx, by = .006, -.036
reg.rect(bx, by, .017, .096, '#0b0c0d', .008)
reg.text('BRAKE CONTROLLER', 0, -.1290, .0040, INK, width=.125)
for y, w_ in [(.030, 'REL'), (-.036, 'HOLD'), (-.080, 'APP')]: reg.text(w_, .044, y, .0032, INK); reg.line(.020, y, .029, y, .0008, INK)
piv = fr.at(bx, by, -.030)
part = Part('Handle_brake_controller', piv)
tube(part, [piv.p(0, 0, .022), piv.p(0, 0, .112)], .0052, 'metal', STEEL, 16)
turned(part, piv, 0, 0, [(.0056, .1095), (.0125, .1130), (.0160, .1185), (.0172, .1245), (.0160, .1310), (.0125, .1365), (.0070, .1400), (0, .1412)], 'gloss', BLACK, 28)
# The slot's lips, and a dark floor under them.
plate(STILL, fr, rect(bx, by, .0215, .1005), .0095, 0, .0016, 'plastic', BLACK, .0006, n=5, top=False)
STILL.face([fr.p(q.x, q.y, .0011) for q in rounded(rect(bx, by, .0205, .0995), .009)], 'plastic', '#050606')

# 6.2 The plate of driving switches.
fr, reg = table_plate('driving', -.606, .322, 3.9, None)
C1, C2, C3 = -.0248, .0350, .0950
Rw = [.1267, .0764, .0262, -.0234, -.0730, -.1230]
kw = dict(ink=INK, cap=.0030, width=.056, drop=.0238)
lamp(fr, -.0900, Rw[0], 'green', reg, 'SIGNAL EXCHANGE\nLIGHT GREEN (D)', **{**kw, 'width': .060})
lamp(fr, C1, Rw[0], 'red', reg, 'SIGNAL EXCHANGE\nLIGHT RED (D)', **kw)
mushroom(fr, C2, Rw[0], reg, 'EMR OFF', .0250)
lamp(fr, C3, Rw[0], 'red', reg, 'VCD LAMP (D)', **kw)
lamp(fr, C1, Rw[1], '#c9ced0', reg, 'ATO ENABLE', **kw)
rotary(fr, C2, Rw[1], reg, 'PANTO', [(-52, 'UP'), (-128, 'DOWN')], None, 90)
lamp(fr, C3, Rw[1], YELLOW, reg, 'SIGNAL BELL (D)', **kw)
lamp(fr, C1, Rw[2], YELLOW, reg, 'FLASHER (D)', **kw)
rotary(fr, C2, Rw[2], reg, 'MC', [(-52, 'ON'), (-128, 'OFF')], None, 0)
push(fr, C3, Rw[2], YELLOW, reg, 'HORN HIGH TONE (D)', 'Button_horn_high', width=.056)
lamp(fr, C1, Rw[3], BLUE, reg, 'FAULT RESET', **kw)
rotary(fr, C2, Rw[3], reg, 'PANTO MODE', [(-62, 'POS-1'), (62, 'POS-3')], None, 0, reach=.0245, cap=.0027)
push(fr, C3, Rw[3], YELLOW, reg, 'HORN LOW TONE (D)', 'Button_horn_low', width=.056)
mushroom(fr, C1, Rw[4], reg, 'EMR BRAKE (D)', .0250)
lamp(fr, C2, Rw[4], YELLOW, reg, 'PAS ACK', **kw)
push(fr, C3, Rw[4], RED, reg, 'VCD ACK (D)')
lamp(fr, C1, Rw[5], 'yellow', reg, 'CRUISE CONTROL', **kw)
lamp(fr, C2, Rw[5], 'yellow', reg, 'ENS', **kw)
push(fr, C3, Rw[5], RED, reg, 'VCD RESET')
# A clip for papers at the left of the plate.
plate(STILL, fr, rect(-.1035, .0780, .098, .026), .003, 0, .0022, 'metal', STEEL, .0008, n=3)
plate(STILL, fr, rect(-.1035, .0830, .090, .012), .003, .002, .0075, 'plastic', BLACK, .002, n=3)

# 6.3 The master controller.
fr, reg = table_plate('master', -.221, .406, 1.7, 'MASTER CONTROLLER')
inner = Region('master_inner', .368, .242, 3.9, DARKPLATE)
plate(STILL, fr, rect(0, 0, .368, .242), .006, 0, .0035, 'plastic', DARKPLATE, .0010, inner)
f3 = fr.at(0, 0, .0035)
for x in (-1, 1):
    for y in (-1, 1): screw(f3, x * .177, y * .114, .0048)
kx, ky = -.0525, .064
inner.soft(kx, ky, .0135, .005)
for x, y, w_ in [(-.0275, 0, 'RDM'), (0, .0205, '0'), (.0255, 0, 'ON')]: inner.text(w_, kx + x, ky + y, .0048, WHITE)
turned(STILL, f3, kx, ky, [(.0130, 0), (.0130, .0040), (.0118, .0055), (.0085, .0055), (.0083, .0040), (0, .0040)], 'metal', STEEL, 32)
part = Part('Switch_key', f3.at(kx, ky)); g = f3.at(kx, ky)
turned(part, g, 0, 0, [(.0080, .003), (.0080, .0050), (0, .0050)], 'metal', SILVER, 24)
plate(part, g, rect(0, 0, .0022, .0085), .0008, .0048, .020, 'metal', STEEL, .0004, n=1)
bow = Frame(g.p(0, 0, .0325), g.v, g.n)     # the bow of the key stands upright
turned(part, Frame(bow.o - bow.n * .0012, bow.u, bow.v), 0, 0, [(.0118, 0), (.0118, .0024), (0, .0024)], 'metal', STEEL, 22)
turned(part, Frame(bow.o + bow.n * .0012, -bow.u, bow.v), 0, 0, [(.0118, 0), (.0118, .0024), (0, .0024)], 'metal', STEEL, 22)
rx, ry = -.1147, 0
inner.soft(rx, ry, .0155, .006)
for y, w_ in [(.0165, 'FWD'), (0, '0'), (-.0165, 'REV')]: inner.text(w_, rx + .0330, ry + y, .0048, WHITE)
turned(STILL, f3, rx, ry, [(.0155, 0), (.0155, .0030), (.0145, .0040), (0, .0040)], 'metal', STEEL, 32)
part = Part('Handle_reverser', f3.at(rx, ry)); g = f3.at(rx, ry)
turned(part, g, 0, 0, [(.0125, .0035), (.0125, .0172), (0, .0172)], 'metal', STEEL, 28)
# A block on the hub: its square end points at the marks, the round end is the grip.
grip = [(.0150, -.0088), (.0150, .0088)] + [(-.0360 - .0088 * math.sin(t * math.pi / 8), .0088 * math.cos(t * math.pi / 8)) for t in range(9)]
plate(part, g, grip, 0, .0168, .0325, 'metal', STEEL, .0016)
plate(part, g, rect(.0100, 0, .0070, .0014), .0004, .0324, .0328, 'plastic', WHITE, .0001, n=1)
# The T-handle: far is power, near is brake.
mx, my = .0985, 0
# It comes out of a raised arch round its own pivot, 22 mm below the plate.
inner.soft(mx, my, .030, .010)
def arch(radius, reach, foot):
    """The arch from the side: along the travel, and up."""
    top = [(radius * math.sin(math.radians(d)), radius * math.cos(math.radians(d)) - .022) for d in range(-reach, reach + 1, 6)]
    return ([(-foot, 0)] + top + [(foot, 0)])[::-1]
for x0, x1 in [(-.0205, -.0075), (.0075, .0205)]:
    plate(STILL, Frame(f3.p(mx + x0, my, 0), f3.v, f3.n), arch(.0530, 48, .0455), 0, 0, x1 - x0, 'metal', STEEL, .0010)
    plate(STILL, Frame(f3.p(mx + x1, my, 0), -f3.v, f3.n), arch(.0530, 48, .0455), 0, 0, x1 - x0, 'metal', STEEL, .0010)
plate(STILL, Frame(f3.p(mx - .0076, my, 0), f3.v, f3.n), arch(.0515, 48, .0445), 0, 0, .0152, 'plastic', '#0b0c0d', .0001)
for d in range(-46, 47, 4):                  # the brush that closes its slot
    q = Frame(f3.p(mx, my + .0515 * math.sin(math.radians(d)), .0515 * math.cos(math.radians(d)) - .022), f3.u, f3.v * math.cos(math.radians(d)) - f3.n * math.sin(math.radians(d)))
    plate(STILL, q, rect(0, 0, .0148, .0026), .0006, -.0004, .0008, 'plastic', '#17191b', .0003, n=1)
gx = mx - .0360
inner.poly([(gx, .0060), (gx + .0008, .0060), (gx + .0008, .0460), (gx - .0085, .0460)], WHITE)
inner.poly([(gx - .0050, -.0330), (gx + .0008, -.0330), (gx + .0008, -.0060), (gx, -.0060)], WHITE)
inner.rect(gx - .0022, -.0410, .0060, .0100, RED)
inner.line(gx - .0060, 0, gx + .0010, 0, .0010, WHITE)
inner.text('DRIVING', gx - .0150, .0265, .0046, WHITE, turn=90); inner.text('BRAKING', gx - .0150, -.0215, .0046, WHITE, turn=90)
inner.text('0', gx - .0230, .0020, .0048, WHITE); inner.text('EB', gx - .0230, -.0425, .0048, WHITE)
piv = f3.at(mx, my, -.022)
part = Part('Handle_master', piv)
tube(part, [piv.p(0, 0, .045), piv.p(0, 0, .055), piv.p(0, 0, .118)], [.0070, .0092, .0088], 'metal', STEEL, 24)
turned(part, piv, 0, 0, [(.0072, .0500), (.0108, .0545), (.0118, .0570), (.0112, .0595), (.0090, .0605)], 'metal', SILVER, 28)
L_ = .0510
bar = [(-L_, .0085), (-L_ + .0014, .0118), (-L_ + .0050, .0138), (-L_ + .012, .0143), (-.018, .0139), (0, .0136), (.018, .0139), (L_ - .012, .0143), (L_ - .0050, .0138), (L_ - .0014, .0118), (L_, .0085)]
tube(part, [piv.p(x, 0, .1330) for x, r_ in bar], [r_ for x, r_ in bar], 'metal', STEEL, 32)
turned(part, piv, 0, 0, [(.0118, .1100), (.0126, .1160), (.0130, .1230), (.0060, .1330)], 'metal', STEEL, 26)

# 6.4 The shunting plate.
fr, reg = table_plate('shunting', .1145, .140, 2.8, None)
reg.poly(rounded(rect(0, 0, .096, .322), .012), INK); reg.poly(rounded(rect(0, 0, .0944, .3204), .0112), PLATE)
Y = lambda px: DEEP / 2 - (px - 520) * .0013
turned(STILL, fr, 0, Y(556), [(.0145, 0), (.0145, .004), (.0130, .0055), (.0095, .0055), (0, .0055)], 'metal', STEEL, 28)
plate(STILL, fr.at(0, Y(556)).turned(45), rect(0, 0, .0020, .013), .0008, .0054, .0060, 'plastic', INK, .0002, n=1)
reg.text('NORMAL', -.026, Y(541), .0029, INK); reg.text('SHUNTING', .026, Y(541), .0029, INK); reg.text('MODE SELECTOR', 0, Y(573), .0030, INK)
rotary(fr, 0, Y(597), reg, 'TE / BE', [(-62, '33%'), (0, '67%'), (62, '100%')], None, 0, .0150, INK, .0205, .0215, .0026)
rotary(fr, 0, Y(637), reg, 'DIRECTION', [(-62, 'FWD'), (0, '0'), (62, 'REV')], None, 0, .0150, INK, .0205, .0215, .0026)
kw = dict(ink=INK, cap=.0030, width=.056, drop=.0225)
lamp(fr, 0, Y(675), 'yellow', reg, 'SPEED LIMIT', **kw); lamp(fr, 0, Y(713), 'red', reg, 'BRAKE', **kw); lamp(fr, 0, Y(751), 'green', reg, 'DRIVE', **kw)
reg.text('SHUNTING OPERATION', .0410, 0, .0042, INK, turn=90)

# 6.5 The assistant's plate.
fr, reg = table_plate('assistant', .4075, .399, 2.2, None)
X = lambda i: -.0920 + .0600 * i           # its columns from the second on
Y4 = [.0915, .0370, -.0175, -.0735]
kw = dict(ink=INK, cap=.0029, width=.056, drop=.0232)
rotary(fr, X(0), Y4[0], reg, 'CAB LIGHT (A)', two(), None, -45, .0155, INK, .0225, .0225, .0026)
lamp(fr, X(1), Y4[0], BLUE, reg, 'LAMP TEST', **kw)
rotary(fr, X(2), Y4[0], reg, 'SPOT LIGHT (A)', two(), None, -45, .0155, INK, .0225, .0225, .0026)
mushroom(fr, X(3), Y4[0], reg, 'EMR BRAKE (A)', .0245, r=.0190)
rotary(fr, X(0), Y4[1], reg, 'MICROPHONE', [(-45, 'TR'), (45, 'PA')], None, 0, .0155, INK, .0225, .0225, .0026)
rotary(fr, X(1), Y4[1], reg, 'LIGHTS ON', [(-45, '50%'), (45, '100%')], None, 0, .0155, INK, .0225, .0225, .0026)
rotary(fr, X(2), Y4[1], reg, 'MARKER\nLIGHT RED', two(), None, -45, .0155, INK, .0235, .0225, .0026)
rotary(fr, X(3), Y4[1], reg, 'MARKER\nLIGHT WHITE', two(), None, -45, .0155, INK, .0235, .0225, .0026)
lamp(fr, X(0), Y4[2], YELLOW, reg, 'SIGNAL BELL (A)', **kw); lamp(fr, X(1), Y4[2], 'red', reg, 'TPWS', **kw)
lamp(fr, X(2), Y4[2], YELLOW, reg, 'FLASHER (A)', **kw); lamp(fr, X(3), Y4[2], 'red', reg, 'VCD LAMP (A)', **kw)
lamp(fr, X(-1), Y4[3], 'green', reg, 'SIGNAL EXCHANGE\nLIGHT GREEN (A)', **kw); lamp(fr, X(0), Y4[3], 'red', reg, 'SIGNAL EXCHANGE\nLIGHT RED (A)', **kw)
push(fr, X(1), Y4[3], YELLOW, reg, 'HORN HIGH TONE (A)', width=.056); push(fr, X(2), Y4[3], YELLOW, reg, 'HORN LOW TONE (A)', width=.056)
push(fr, X(3), Y4[3], RED, reg, 'VCD ACK (A)')
for a_ in (-.1520, .1500):                  # the two microphones
    reg.soft(a_, .011, .0195, .006); reg.text('MICROPHONE', a_, -.0205, .0028, INK)
    turned(STILL, fr, a_, .011, [(.0195, 0), (.0195, .004), (.0165, .0085), (.0085, .0110), (.0080, .026), (.0060, .0275)], 'plastic', BLACK, 32)
    neck = curve([fr.p(a_, .011, .02), fr.p(a_, .012, .12), fr.p(a_, .006, .215), fr.p(a_, -.022, .268), fr.p(a_, -.056, .288)], 7)
    # A ribbed neck: every ring a little thicker.
    fine = curve(neck, 3)
    tube(STILL, fine, [.0050 if i % 2 else .0042 for i in range(len(fine))], 'plastic', BLACK, 10)
    d = (neck[-1] - neck[-3]).normalized(); e = neck[-1]
    foam = Frame(e, d.orthogonal(), d.cross(d.orthogonal()))
    turned(STILL, foam, 0, 0, [(.0060, -.002), (.0150, .000), (.0168, .006), (.0170, .040), (.0150, .052), (.0095, .058), (0, .0595)], 'foam', '#c9b45a', 24)
# A second clip, before the camera screen.
clip = deskfr.at(.790, 10.17)
plate(STILL, clip, rect(0, 0, .098, .026), .003, 0, .0022, 'metal', STEEL, .0008, n=3)
plate(STILL, clip, rect(0, .005, .090, .012), .003, .002, .0075, 'plastic', BLACK, .002, n=3)

# --- The body of the desk that is new: the table top and the hoods of the wings ----------------
half = [(0, 9.878), (.72, 9.878), (.86, 9.870), (.95, 9.845), (1.015, 9.795), (1.055, 9.72), (1.085, 9.640), (1.115, 9.602),
        (1.150, 9.592), (1.375, 9.592), (1.410, 9.602), (1.425, 9.640), (1.448, 10.41), (1.33, 11.12), (1.07, 11.31), (.60, 11.36), (0, 11.37)]
outline = half[1:-1] + [(-x, y) for x, y in reversed(half[1:-1])]
bm = bmesh.new()
low = [bm.verts.new((x, y, 1.945)) for x, y in outline]; high = [bm.verts.new((x, y, TABLE)) for x, y in outline]
bm.faces.new(list(reversed(low))); bm.faces.new(high)
for i in range(len(outline)):
    j = (i + 1) % len(outline); bm.faces.new([low[i], low[j], high[j], high[i]])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6]
bmesh.ops.bevel(bm, geom=edges, offset=.022, segments=5, profile=.5, affect='EDGES', clamp_overlap=True)
bm.verts.index_update(); k = len(STILL.verts)
STILL.verts.extend(v.co.copy() for v in bm.verts)
for f_ in bm.faces: STILL.faces.append(([k + v.index for v in f_.verts], 'body', lin(BODY), None))
bm.free()

for side in (1, -1):
    # Sections along the feet of the panels: foot, outer foot, height.
    sections = [((-.930, 10.320), (-.960, 10.560), .262), ((-.985, 10.287), (-1.120, 10.560), .262), ((-1.110, 10.172), (-1.330, 10.470), .243),
                ((-1.235, 10.057), (-1.436, 10.240), .216), ((-1.290, 9.861), (-1.434, 9.930), .156), ((-1.345, 9.667), (-1.424, 9.680), .096),
                ((-1.352, 9.632), (-1.420, 9.636), .060), ((-1.356, 9.612), (-1.416, 9.612), .014)]
    normals = [None, None, None, None, None, None, None, None]
    rows = []
    for (foot, out, high_) in sections:
        b0 = Vector((foot[0], foot[1], TABLE - .004)); o0 = Vector((out[0], out[1], TABLE - .004))
        d = (o0 - b0); w_ = d.length; d.normalize(); up = Vector((0, 0, 1)); s_ = math.tan(LEAN)
        z = high_ + .004
        prof = [(0, 0), (s_ * max(z - .014, 0), max(z - .014, 0)), (s_ * z - .011, max(z - .013, .001)), (s_ * z - .015, max(z - .008, .002)), (s_ * z - .013, max(z - .001, .003)),
                (s_ * z - .004, z + .005), (s_ * z + .014, z + .008), (min(s_ * z + .05, w_ * .75), z + .006), (w_ - .022, z - .004), (w_ - .006, max(z - .020, .002)), (w_, max(z - .045, .001)), (w_, 0)]
        row = [b0 + d * x + up * y for x, y in prof]
        if side < 0: row = [Vector((-p.x, p.y, p.z)) for p in row]
        rows.append(row)
    k = len(STILL.verts); n = len(rows[0])
    for r_ in rows: STILL.verts.extend(r_)
    for i in range(len(rows) - 1):
        for j in range(n - 1):
            quad = [k + i * n + j, k + i * n + j + 1, k + (i + 1) * n + j + 1, k + (i + 1) * n + j]
            STILL.faces.append((quad if side > 0 else quad[::-1], 'body', lin(BODY), None))
    cap_ = [k + (len(rows) - 1) * n + j for j in range(n)]
    STILL.faces.append((cap_ if side > 0 else cap_[::-1], 'body', lin(BODY), None))

# --- Below the table, the middle pedestal ------------------------------------------------------
fr = Frame((0, 10.034, 1.655), (1, 0, 0), (0, 0, 1))
reg = Region('pedestal', .446, .571, 1.2, '#8f9497')
plate(STILL, fr, rect(0, 0, .460, .585), .012, -.004, .002, 'plastic', RUBBER, .001)
plate(STILL, fr, rect(0, 0, .446, .571), .008, 0, .008, 'plastic', '#8f9497', .0015, reg)
f = fr.at(0, 0, .008)
reg.soft(-.066, .110, .028); turned(STILL, f, -.066, .110, [(.028, 0), (.028, .010), (.024, .016), (.022, .034), (.016, .040), (0, .042)], 'gloss', RED, 28)
plate(STILL, f, rect(.072, .110, .076, .078), .004, 0, .006, 'plastic', '#c9c1a0', .0015, n=3)
for i, w_ in enumerate(['FAULT BUZZER', 'PAS ALARM BUZZER', 'VCD BUZZER', 'SIGNAL BELL']):
    x, y = -.066 + .138 * (i % 2), -.030 - .145 * (i // 2)
    plate(STILL, f, rect(x, y, .118, .102), .004, 0, .016, 'plastic', BLACK, .003, n=3)
    plate(STILL, f, rect(x, y, .084, .080), .004, .015, .019, 'plastic', '#33383c', .002, n=3)
    reg.text(w_, x, y - .064, .0060, INK, width=.11)
for y in (.215, -.205): plate(STILL, f, rect(-.165, y, .090, .030), .003, 0, .010, 'plastic', BLACK, .002, n=3)
for x in (-1, 1):
    for y in (-1, 1): screw(f, x * .213, y * .275)


# --- The picture is drawn ----------------------------------------------------------------------
def draw():
    pack()
    scene = bpy.data.scenes.new('picture'); mats = {}

    def material(c):
        key = tuple(round(x, 5) for x in c)
        if key not in mats:
            m = bpy.data.materials.new('ink'); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
            e = nt.nodes.new('ShaderNodeEmission'); o = nt.nodes.new('ShaderNodeOutputMaterial'); e.inputs[0].default_value = c
            nt.links.new(e.outputs[0], o.inputs[0]); mats[key] = m
        return mats[key]

    verts, faces, which = [], [], []; names = []; layer = [0]; K = .001

    def poly(points, c):
        m = material(c)
        if m not in names: names.append(m)
        layer[0] += 1; k = len(verts)
        verts.extend((x * K, y * K, layer[0] * 2e-5) for x, y in points); faces.append(tuple(range(k, k + len(points)))); which.append(names.index(m))

    font = bpy.data.fonts.load(FONT)
    probe = bpy.data.curves.new('probe', 'FONT'); probe.font = font; probe.body = 'H'; probe.size = 1
    po = bpy.data.objects.new('probe', probe); scene.collection.objects.link(po)
    win = bpy.context.window
    layer_view = scene.view_layers[0]
    layer_view.update(); cap1 = po.dimensions.y
    for r in Region.all.values():
        X0, Y0 = r.x + r.pw / 2, r.y + r.ph / 2
        poly([(r.x, r.y), (r.x + r.pw, r.y), (r.x + r.pw, r.y + r.ph), (r.x, r.y + r.ph)], lin(r.base))
        for op in r.under + r.ops:
            if op[0] == 'poly': poly([(X0 + a * r.scale, Y0 + b * r.scale) for a, b in op[1]], lin(op[2]))
            elif op[0] == 'disc_lin':
                a, b, rr, c = op[1:]
                poly([(X0 + (a + rr * math.cos(i * math.tau / 48)) * r.scale, Y0 + (b + rr * math.sin(i * math.tau / 48)) * r.scale) for i in range(48)], c)
            else:
                words, a, b, cap, colour, align, turn, width = op[1:]
                cu = bpy.data.curves.new('t', 'FONT'); cu.font = font; cu.body = words; cu.size = cap / cap1 * r.scale * K
                cu.align_x = align; cu.space_line = .92; cu.space_character = 1.02
                cu.materials.append(material(lin(colour)))
                o = bpy.data.objects.new('t', cu); scene.collection.objects.link(o)
                layer_view.update()
                fit = min(1.0, width * r.scale * K / max(o.dimensions.x, 1e-9)) if width else 1.0
                lines = words.count('\n') + 1
                # The block's middle, measured on capitals: the first line's foot is the origin.
                gap = cu.size * .92
                bbox_mid = (cap / cap1 * cap1 * r.scale * K - gap * (lines - 1)) / 2
                layer[0] += 1
                m = Matrix.Translation(((X0 + a * r.scale) * K, (Y0 + b * r.scale) * K, layer[0] * 2e-5)) @ Matrix.Rotation(math.radians(turn), 4, 'Z') @ Matrix.Diagonal((fit, 1, 1, 1)) @ Matrix.Translation((0, -bbox_mid, 0))
                o.matrix_world = m
    bpy.data.objects.remove(po)
    me = bpy.data.meshes.new('flat'); me.from_pydata(verts, [], faces)
    for m in names: me.materials.append(m)
    me.polygons.foreach_set('material_index', which)
    scene.collection.objects.link(bpy.data.objects.new('flat', me))
    cam = bpy.data.cameras.new('cam'); cam.type = 'ORTHO'; cam.ortho_scale = SIZE * K; cam.clip_end = 10
    co = bpy.data.objects.new('cam', cam); co.location = (SIZE * K / 2, SIZE * K / 2, 3); scene.collection.objects.link(co); scene.camera = co
    scene.render.engine = 'CYCLES'; scene.cycles.device = 'CPU'; scene.cycles.samples = 16; scene.cycles.use_denoising = False; scene.cycles.use_adaptive_sampling = False
    scene.cycles.max_bounces = 0; scene.cycles.filter_width = 1.2
    scene.render.resolution_x = scene.render.resolution_y = SIZE; scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'Standard'; scene.view_settings.look = 'None'
    scene.render.image_settings.file_format = 'PNG'; scene.render.image_settings.color_mode = 'RGB'; scene.render.image_settings.color_depth = '8'; scene.render.dither_intensity = 0
    path = os.path.join(WORK, 'print.png'); scene.render.filepath = path
    bpy.ops.render.render(write_still=True, scene=scene.name)
    return path


def build(name, material_of):
    """A part as an object: its own frame, its faces sorted by material."""
    part = Part.all[name]; basis = part.frame.basis() if part.frame else Matrix.Identity(4); back = basis.inverted()
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(back @ v) for v in part.verts], [], [f[0] for f in part.faces])
    kinds = []
    for f in part.faces:
        if f[1] not in kinds: kinds.append(f[1])
    for k in kinds: me.materials.append(material_of[k])
    uv = me.uv_layers.new(name='UVMap'); col = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
    for poly, (ids, mat, colour, uvs) in zip(me.polygons, part.faces):
        poly.material_index = kinds.index(mat); poly.use_smooth = True
        for n, li in enumerate(poly.loop_indices):
            col.data[li].color = colour
            if uvs:
                q = uvs[n]
                uv.data[li].uv = q[0].place(q[1], q[2]) if isinstance(q[0], Region) else q
    me.set_sharp_from_angle(angle=math.radians(38))
    me.validate(); me.update()
    o = bpy.data.objects.new(name, me); o.matrix_world = basis
    bpy.context.scene.collection.objects.link(o)
    return o, sum(len(f[0]) - 2 for f in part.faces)


def materials(path):
    def make(name, rough, metal, coloured=True, image=None, glow=False, spec=.5):
        m = bpy.data.materials.new('vbdesk_' + name); m.use_nodes = True; m.use_backface_culling = True
        nt = m.node_tree; p = nt.nodes['Principled BSDF']; p.inputs['Roughness'].default_value = rough; p.inputs['Metallic'].default_value = metal
        if coloured:
            c = nt.nodes.new('ShaderNodeVertexColor'); c.layer_name = 'Col'; nt.links.new(c.outputs[0], p.inputs['Base Color'])
        if image:
            t = nt.nodes.new('ShaderNodeTexImage'); t.image = image; nt.links.new(t.outputs[0], p.inputs['Base Color'])
            if glow: nt.links.new(t.outputs[0], p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value = 1.0
        return m
    img = bpy.data.images.load(path)
    return {'body': make('body', .42, 0), 'plastic': make('plastic', .52, 0), 'gloss': make('gloss', .22, 0), 'foam': make('foam', .95, 0),
            'metal': make('metal', .34, .85), 'glass': make('glass', .07, 0), 'print': make('print', .55, 0, False, img), 'dial': make('dial_glow', .45, 0, False, img, True)}


path = os.path.join(WORK, 'print.png')
if '--keep-picture' in sys.argv and os.path.exists(path): pack()
else: draw()
mats = materials(path)
total = 0
top = bpy.data.objects.new('VandeBharatDesk', None); bpy.context.scene.collection.objects.link(top)
for name in Part.all:
    o, n = build(name, mats); total += n
    m = o.matrix_world.copy(); o.parent = top; o.matrix_world = m
    print('PART %-26s %6d triangles' % (name, n))
print('TOTAL %d triangles, %d parts' % (total, len(Part.all)))
for sc in list(bpy.data.scenes):
    if sc.name == 'picture': bpy.data.scenes.remove(sc)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_apply=False, export_vertex_color='MATERIAL', export_animations=False,
                          export_image_format='AUTO', export_materials='EXPORT', export_texcoords=True, export_normals=True, export_tangents=False)
print('WROTE', OUT, os.path.getsize(OUT))
