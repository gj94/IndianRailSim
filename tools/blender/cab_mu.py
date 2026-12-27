"""What the driving cabs of ICF's multiple units have in common: build_cab_desk_memu.py and build_cab_desk_demu.py (gj94).

Both stand in the same shell (ir_memu_dmc, ir_demu_dpc: only the front leans differently), so the lining, the rear wall, the
desk's bent wall, the seats and the small things of the panels are made here once. A builder first calls `begin`, draws its
sheet with S, then `parts` with its front, and from then on room, desk, prints, faces, glass are the nodes it builds in.

Frame: the driver's. X right, Y ahead, Z up, metres, rail top 0; in the game (x, y, z) = (X, Z, -Y). Only the front cab.
"""
import bpy, math, os, sys
from mathutils import Vector, noise
from math import sin, cos, tan, pi, radians
import cab_paint_kit as kit
from cab_paint_kit import Frame, Part, board, lying, rounded, needle, lin, paint, finish

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
WORK = os.path.join(ROOT, '.local', 'cabs')
FAST = '--fast' in sys.argv


# --- colours ---------------------------------------------------------------------------
def colours():
    """The paints and finishes both have; a builder may give any of them another colour after it."""
    finish('paint', .46); finish('matt', .82); finish('plastic', .38); finish('metal', .34, .5)
    finish('print', .50, sheet=True); finish('face_air_glow', .42, sheet=True, glow=(.55, 1.0, .62)); finish('face_speed_glow', .42, sheet=True, glow=(1.0, .93, .78))
    finish('lamp_glow', .4, glow=(1.0, .95, .84)); finish('needle_glow', .5, glow=(.60, .80, .60)); finish('glass', .05, alpha=.04)
    paint('shell', '#cfccc3'); paint('plate', '#26304f'); paint('wall', '#d3d0c7'); paint('ceiling', '#dcd9cf'); paint('door', '#c8c5bd'); paint('cupboard', '#d1cec6')
    paint('box', '#a9b0ad'); paint('casting', '#7f8b84'); paint('red', '#a81410'); paint('yellow', '#d9a80c'); paint('grille', '#b4b9b7')
    paint('floor', '#5c6163', 'matt'); paint('rib', '#2b2e30', 'matt'); paint('blind', '#a39b88', 'matt'); paint('cushion', '#27466f', 'matt'); paint('piping', '#1b3354', 'matt')
    paint('dark', '#07090a', 'matt'); paint('rubber', '#121414', 'matt')
    paint('black', '#17191a', 'plastic'); paint('knob', '#101213', 'plastic'); paint('ivory', '#d8dbd2', 'plastic'); paint('diffuser', '#eef0ea', 'lamp_glow'); paint('ink', '#0e1012', 'plastic')
    paint('nickel', '#b6b5ae', 'metal'); paint('steel', '#c0c2c0', 'metal'); paint('alu', '#aeb1b2', 'metal')
    paint('print', ONE, 'print'); paint('dial', ONE, 'face_air_glow'); paint('speed', ONE, 'face_speed_glow'); paint('needle', '#dfe6da', 'needle_glow'); paint('pane', '#e6f0ec', 'glass')
    for n, c in (('l_red', '#3c0a08'), ('l_amber', '#4d2b0a'), ('l_blue', '#0f2744'), ('c_red', '#74110e'), ('c_yellow', '#b58716'), ('c_green', '#1b6335'), ('c_blue', '#1c4478'), ('c_amber', '#8f5212'), ('c_black', '#15171a')): paint(n, c, 'plastic')     # caps, unlit
ONE = (1.0, 1.0, 1.0)

# Colours of the drawings.
ALU, BLUE, PALE, BLACK, INK = lin('#bfc3c5'), lin('#24358c'), lin('#bfe8b6'), lin('#101213'), lin('#111314')
DIALWHITE, RED, GREY, YELLOW, WORN = lin('#e4e6df'), lin('#b8231a'), lin('#7f8b84'), lin('#e2b413'), lin('#d9dbd3')


# --- the drawings (millimetres) --------------------------------------------------------
S = None
PITCH, ROW = 41.0, 49.0
def begin():
    global S
    bpy.ops.wm.read_factory_settings(use_empty=True); os.makedirs(WORK, exist_ok=True); colours()
    S = kit.S = kit.Sheet(4096, BLACK); return S

def places(row): return [(-(len(row) - 1) / 2 + i) * PITCH for i in range(len(row))]
def angles(marks): return (-45, 45) if len(marks) == 2 else (-32, 0, 32)

def strip(name, row):
    """A label strip: bright metal, a thin blue line round it, blue letters."""
    w = len(row) * PITCH + 7
    S.rect(name, w, ROW - 1, 4.4, ALU); S.edge(w - 1.6, ROW - 2.6, .45, BLUE, ALU, 2)
    for (label, kind, *_), x in zip(row, places(row)):
        lines = label.split('|')
        for i, t in enumerate(lines): S.text(t, x, (-18.0 if len(lines) == 1 else -16.4) - i * 3.5, 2.9, BLUE, most=PITCH - 2.5, bold=.03)
        if isinstance(kind, tuple):
            for t, a in zip(kind, angles(kind)): S.text(t, x + (13.8 if len(kind) == 2 else 24.0) * sin(radians(a)), 6 + 13.0 * cos(radians(a)) + (.0 if a else 1.2), 2.7, BLUE, bold=.03)

def small_plate(name, words, w=52, h=11, px=4.4):
    S.rect(name, w, h, px, ALU); S.edge(w - 1, h - 1, .4, BLUE, ALU, 1.2); S.text(words, 0, 0, 5.0, BLUE, most=w - 5, bold=.03)

def air_dial(name, top, words, marks=(), fine=5, ink=PALE, ground=BLACK, k=1.0):
    """An air gauge's face over 270 degrees; `k`: a smaller one of the same drawing."""
    S.rect(name, 106, 106, 5.6, ground); S.rects[name] = S.rects[name][:4] + (106 * k, 106 * k); r = 48
    S.arc(0, 0, r - .5, r, -135, 135, ink); S.arc(0, 0, r - 6.4, r - 6.0, -135, 135, ink)
    S.ticks(0, 0, r, -135, 135, top * fine, fine, 0, (8.5, 4, 5.0), (1.1, .6, .5), ink)
    for i in range(top + 1): a = radians(-135 + 270 * i / top); S.text(str(i), 34.0 * sin(a), 34.0 * cos(a), 7.0 if top < 10 else 6.0, ink, bold=.03)
    for m in marks:
        a = radians(-135 + 270 * m / top); s, c = sin(a), cos(a); S.poly([(40 * s, 40 * c), (47.6 * s - 2.0 * c, 47.6 * c + 2.0 * s), (47.6 * s + 2.0 * c, 47.6 * c - 2.0 * s)], RED)
    S.edge(20, 9, .5, ink, ground, 0, 0, 16); S.text(words, 0, 16, 4.8, ink); S.text('kg/cm²', 0, -21, 4.6, ink)

def picture(name):
    """The sheet as a file, drawn unless --keep-sheet."""
    path = os.path.join(WORK, name)
    if '--keep-sheet' not in sys.argv or not os.path.exists(path): S.render(path, FAST)
    return path


# --- the shell of the vehicle, from inside ---------------------------------------------
# Read from the vehicle's model: its front leans back in two steps and turns into the sides over 30 cm.

def between(table, x):
    if x <= table[0][0]: return table[0][1]
    for (a, b), (c, d) in zip(table, table[1:]):
        if x <= c: return b + (d - b) * (x - a) / (c - a)
    return table[-1][1]

FRONT = []        # (height, how far ahead the lining may be), given to `parts`
def front(z): return between(FRONT, z)
FROM_FRONT = [(0, .018), (1.28, .018), (1.36, .032), (1.44, .060)]                                       # |x| -> how far behind that the lining is
TO_SIDE = [(.060, 1.440), (.088, 1.478), (.125, 1.508), (.160, 1.530), (.220, 1.548), (.300, 1.558)]      # behind the front -> |x| of the lining
def lining_front(x, z): return Vector((x, front(z) - between(FROM_FRONT, abs(x)), z))
def lining_side(s, y, z): return Vector((s * between(TO_SIDE, front(z) - y), y, z))

room = desk = prints = faces = glass = None
def parts(front_):
    global FRONT, room, desk, prints, faces, glass
    FRONT = front_; room = Part('Room'); desk = Part('Desk'); prints = Part('Prints'); faces = Part('Faces'); glass = Part('Glass')
    return room, desk, prints, faces, glass
FLOOR, BACK, HEAD, CEIL, HEADER = 1.262, 8.955, 3.085, 3.400, 10.02
SIDE_TOP, COVE = 3.180, 1.360
GLASS_X, GLASS_Z, GLASS_W, GLASS_H = .72, 2.62, 1.15, .85     # the openings in the vehicle's shell
PANE_Y, PANE_Z, PANE_W, PANE_H = 9.92, 2.60, .60, .75

def lining():
    """Front, sides and ceiling, the openings in black rubber, the box over the glass."""
    hole = lambda x: rounded(GLASS_W + .02, GLASS_H + .02, .08, x, GLASS_Z)
    room.panel(lining_front, [(-1.44, 1.90), (1.44, 1.90), (1.44, HEAD), (-1.44, HEAD)], [hole(-GLASS_X), hole(GLASS_X)], 'wall', .10)
    for x in (-GLASS_X, GLASS_X):
        ring = lambda o, d: [lining_front(u, v) + Vector((0, -d, 0)) for u, v in rounded(GLASS_W + 2 * o, GLASS_H + 2 * o, .07 + o, x, GLASS_Z, 5)]
        room.loft([ring(.024, 0), ring(.024, .008), ring(.017, .012), ring(-.002, .012), ring(-.008, .006), ring(-.008, -.040)], 'rubber')
    for s in (-1, 1):
        outline = [(BACK, 1.25)] + [(front(z) - .060, z) for z in (1.25, 1.6, 2.1, 3.0, 3.05, HEAD)] + [(BACK, HEAD)]
        room.panel(lambda y, z: lining_side(s, y, z), outline, [rounded(PANE_W + .02, PANE_H + .02, .07, PANE_Y, PANE_Z)], 'wall', .10, flip=s > 0)
        ring = lambda o, d: [lining_side(s, u, v) + Vector((-s * d, 0, 0)) if d is not None else Vector((s * 1.594, u, v)) for u, v in rounded(PANE_W + 2 * o, PANE_H + 2 * o, .06 + o, PANE_Y, PANE_Z, 5)]
        room.loft([ring(.020, 0), ring(.020, .008), ring(.014, .011), ring(-.002, .011), ring(-.007, .005), ring(-.007, None)], 'rubber', flip=s > 0)
        # Above the window line: the strip to the cove, and the cove.
        row = lambda x, z, y1: [Vector((s * x, BACK + (y1 - BACK) * i / 10, z)) for i in range(11)]
        room.loft([row(1.556, HEAD, HEADER + .058), row(1.556, SIDE_TOP, HEADER + .042), row(COVE, CEIL, HEADER)], 'wall', closed=False, flip=s > 0)
    # Ceiling, the box over the glass, its underside.
    room.panel(lambda x, y: Vector((x, y, CEIL)), [(-COVE, BACK), (COVE, BACK), (COVE, HEADER), (-COVE, HEADER)], [], 'ceiling', .12, flip=True)
    section = [(-1.556, HEAD), (1.556, HEAD), (1.556, SIDE_TOP), (COVE, CEIL), (-COVE, CEIL), (-1.556, SIDE_TOP)]
    slope = lambda z: HEADER + .058 * (CEIL - z) / (CEIL - HEAD)
    room.panel(lambda x, z: Vector((x, slope(z), z)), section, [], 'ceiling', .10)
    right = [(between(TO_SIDE, d), front(HEAD) - d) for d in (.22, .16, .125, .09)] + [(x, lining_front(x, HEAD).y) for x in (1.44, 1.36, 1.28)]
    room.panel(lambda x, y: Vector((x, y, HEAD)), [(-1.556, slope(HEAD)), (1.556, slope(HEAD))] + right + [(-x, y) for x, y in right[::-1]], [], 'ceiling', .12, flip=True)


# --- rear wall, floor, doors -----------------------------------------------------------
def ahead(x, y, z): return Frame((x, y, z), (1, 0, 0), (0, 0, 1))        # its front towards the driver's back: the passage side of a wall, the front of a cupboard
def behind(x, y, z): return Frame((x, y, z), (-1, 0, 0), (0, 0, 1))      # its front looks ahead: the rear wall as seen from the desk
def sideways(s, y, z, x=1.556): return Frame((s * x, y, z), (0, -s, 0), (0, 0, 1))      # on a side wall, its front into the cab
whole = [(-1.556, 1.25), (1.556, 1.25), (1.556, SIDE_TOP), (COVE, CEIL), (-COVE, CEIL), (-1.556, SIDE_TOP)]
def leaf(fr, w, h, colour='door', fields=(-1, 1)):
    """A steel door in its frame: leaf, two pressed fields, handle, lock and hinges."""
    for x, y, a, b in ((-w / 2 - .02, 0, .04, h + .08), (w / 2 + .02, 0, .04, h + .08), (0, h / 2 + .02, w, .04)): room.block(fr.sub(x, y), a, b, .016, 'wall', .003, 1)
    room.block(fr, w - .008, h - .008, .010, colour, .003)
    for s in fields: room.block(fr.sub(0, s * h * .24), w - .16, h * .36, .005, colour, .0024, 1, at=.009); room.quad(fr.sub(0, s * h * .24), w - .166, h * .36 - .006, colour, None, .0142, 8)
    room.quad(fr, w - .014, h - .014, colour, None, .0102, 14)
    k = fr.sub(w / 2 - .055, -.02, .010); room.slab(k, rounded(.036, .150, .012), 0, .004, 'nickel')
    room.lathe(k.sub(0, .030), [(.010, .003), (.010, .026)], 'steel', 16); room.block(k.sub(-.045, .030, .020), .115, .018, .012, 'steel', .004); room.lathe(k.sub(0, -.040), [(.008, .003), (.008, .009), (0, .009)], 'steel', 16)
    for y in (-h * .36, 0, h * .36): room.rod(fr.p(-w / 2, y - .05, .014), fr.p(-w / 2, y + .05, .014), .009, .009, 'nickel', 12)

def louvres(fr, w, h, n, colour='cupboard'):
    room.block(fr, w, h, .006, colour, .002)
    for i in range(n): room.block(Frame(fr.p(0, -h / 2 + h * (i + .5) / n, .004), fr.r, fr.u * .8 + fr.n * .6), w - .05, h / n * .72, .0035, 'grille' if colour == 'cupboard' else colour, .001, 1)
def latch(fr): room.lathe(fr, [(.013, 0), (.013, .005), (.010, .008)], 'knob', 12); room.block(fr.sub(0, 0, .007), .004, .018, .006, 'knob', 0)

# --- the small things of a panel --------------------------------------------------------
def rotary(q, fr, turn=0.0, long=False, n=16):
    """A black knob with a white line at its mark, `turn` degrees anticlockwise from the top."""
    g = fr.sub(turn=turn)
    q.lathe(g, [(.0104, .003), (.0100, .0092)], 'knob', n)
    a, b = (-.030, .0105) if long else (-.0105, .0105)
    q.block(g.sub(0, (a + b) / 2, .0085), .0072, b - a, .0105, 'knob', .0014, 1); q.quad(g.sub(0, .0060), .0015, .0075, 'ivory', None, .0192)

def devices(fr, key, row, long=(), n=16):
    """The things on one label strip."""
    w, h = S.rects[key][4] * .001, S.rects[key][5] * .001
    prints.slab(fr, rounded(w, h, .0025, n=2), 0, .0016, 'alu', .0003, 'print', key)
    for (label, kind, *node), x in zip(row, places(row)):
        g = fr.sub(x * .001, 0, .0016)
        if isinstance(kind, tuple):
            desk.bezel(g, n=n); at = angles(kind)[1 if 'WIPER S' in label else 0]
            q = Part(node[0], g) if node else desk
            rotary(q, g, -at, label in long, n)
        elif kind == 'usb':
            desk.block(g, .026, .026, .006, 'knob', .002)
            for y in (-.005, .005): desk.block(g.sub(0, y, .006), .014, .0055, .0004, 'dark', 0, 1)
        else:
            desk.bezel(g, n=n); q = Part(node[0], g) if node else desk; q.cap(g, kind, n=n)


# --- the instrument wall and the desk top ----------------------------------------------
TILT, TOP_Z, DESK_Z = radians(18), 2.305, 1.965
MID = (TOP_Z + DESK_Z) / 2
END = 1.553
class Wall:
    """Flat boards side by side, each turned by its yaw, bent round at their meetings. F: name -> Frame; order: from the left; cells: columns of each."""
    def __init__(self, F, order, cells): self.F, self.order, self.cells = F, order, cells

    def outline(self, z, out=0.0):
        """The wall in plan at a height, moved towards the driver by `out`; its corners rounded; always as many points."""
        lines = []
        for n in self.order:
            f = self.F[n]; h = Vector((f.n.x, f.n.y)).normalized(); p = f.p(0, (z - MID) / cos(TILT)); lines.append((Vector((p.x, p.y)) + h * out, Vector((f.r.x, f.r.y))))
        def meet(a, b):
            (p, r), (q, s) = a, b; d = r.x * s.y - r.y * s.x; return p + r * (((q.x - p.x) * s.y - (q.y - p.y) * s.x) / d)
        knots = [lines[0][0] + lines[0][1] * ((-END - lines[0][0].x) / lines[0][1].x)] + [meet(a, b) for a, b in zip(lines, lines[1:])] + [lines[-1][0] + lines[-1][1] * ((END - lines[-1][0].x) / lines[-1][1].x)]
        cuts = [[knots[0]]]
        for a, k, b in zip(knots, knots[1:], knots[2:]):
            u, v = (a - k).normalized(), (b - k).normalized(); t = min(.045 * tan((pi - u.angle(v)) / 2), .02); p, q = k + u * t, k + v * t
            cuts.append([p.lerp(k, s).lerp(k.lerp(q, s), s) for s in (0, .25, .5, .75, 1)])
        cuts.append([knots[-1]]); out_ = []
        for a, b, n in zip(cuts, cuts[1:], self.cells): out_ += a; out_ += [a[-1].lerp(b[0], i / n) for i in range(1, n)]
        return out_ + cuts[-1]

def rows(points, z): return [Vector((p.x, p.y, z)) for p in points]

def wall_and_desk(w, near):
    """The wall `w` with its lip and shelf to the glass, the desk top before it; near(x): the desk's front edge."""
    outline = w.outline
    wall = [rows(outline(DESK_Z - .004 + (TOP_Z - .013 - DESK_Z) * i / 8), DESK_Z - .004 + (TOP_Z - .013 - DESK_Z) * i / 8) for i in range(9)]
    desk.loft(wall, 'shell', closed=False)
    lip = [(.000, TOP_Z - .017), (.008, TOP_Z - .015), (.015, TOP_Z - .008), (.016, TOP_Z + .001), (.012, TOP_Z + .008), (.003, TOP_Z + .012), (-.012, TOP_Z + .012)]
    lipped = [rows(outline(TOP_Z, o), z) for o, z in lip]
    sill = [Vector((max(-1.44, min(1.44, p.x)) if abs(p.x) < 1.44 else math.copysign(1.53, p.x), 0, 2.175)) for p in lipped[-1]]
    for p in sill: p.y = lining_front(max(-1.44, min(1.44, p.x)), 2.175).y - (.09 if abs(p.x) > 1.44 else 0) + .004
    desk.loft(lipped + [[a.lerp(b, t) for a, b in zip(lipped[-1], sill)] for t in (.34, .67, 1)], 'shell', closed=False)
    foot = outline(DESK_Z); edge_ = [Vector((p.x, near(p.x), DESK_Z)) for p in foot]
    R = .018
    top = [[a.lerp(Vector((p.x, p.y, DESK_Z)), t) for a, p in zip([e + Vector((0, R, 0)) for e in edge_], foot)] for t in (0, .33, .67, 1)]
    nose = [[e + Vector((0, R - R * sin(a), -R + R * cos(a))) for e in edge_] for a in (pi / 2, pi / 3, pi / 6)]
    apron = [[e + Vector((0, d, h)) for e in edge_] for d, h in ((.30, -.060), (.030, -.060), (.004, -.060), (0, -.054))]
    desk.loft(apron + nose + top, 'shell', closed=False)

def blue(f, w, h, x=0.0, y=0.0, r=.012):
    """A dark blue plate on the wall, a screw in each corner. Returns its middle, on its face."""
    desk.slab(f.sub(x, y), rounded(w, h, r), 0, .0030, 'plate', .0008)
    for a in (-1, 1):
        for b in (-1, 1): desk.screw(f.sub(x + a * (w / 2 - .0065), y + b * (h / 2 - .0065), .0030), .0034, 37 * a + 60 * b + x * 900)
    return f.sub(x, y, .0030)

def label(f, name, x, y, turn=0.0):
    w, h = S.rects[name][4] * .001, S.rects[name][5] * .001; g = f.sub(x, y)
    prints.slab(g, rounded(w, h, .0015, n=1), 0, .0014, 'alu', .0003, 'print', name)
    if w > .03:
        for s in (-1, 1): desk.lathe(g.sub(s * (w / 2 - .0028), 0, .0012), [(.0011, 0), (.0008, .0008)], 'nickel', 6)

def gauge(fr, rect, k=1.0):
    """A round air gauge on a black flange with three screws. Returns the plane of its needles."""
    size = lambda rows_: [(r * k, h) for r, h in rows_]
    desk.lathe(fr, size([(.0735, 0), (.0735, .0045), (.0715, .0060), (.0560, .0060)]), 'black', 40, False)
    for t in (90, 210, 330): desk.screw(fr.sub(.0650 * k * cos(radians(t)), .0650 * k * sin(radians(t)), .0060), .0036, t)
    desk.lathe(fr, size([(.0570, .0060), (.0570, .0150), (.0555, .0165), (.0525, .0165), (.0515, .0072)]), 'black', 40, False)
    faces.disc(fr, .0516 * k, 'dial', rect, .0072, 56); glass.lathe(fr, size([(.0516, .0142)]), 'pane', 40); return fr.sub(0, 0, .0090)

def air_needle(name, fr, long=.041, up=0.0): q = Part(name, fr.sub(0, 0, up)); needle(q, q.frame, long, 'needle', .012, .0034, .0056, 0, 135, .0008)


def brake_handle(B, turn):
    """The driver's brake handle, bare steel, on its fan of marks; drawn turned anticlockwise from straight ahead."""
    desk.lathe(B, [(.034, 0), (.034, .006), (.028, .009), (.0235, .010), (.0235, .066), (.021, .068)], 'nickel', 36)
    q = Part('Handle_brake', B.sub(0, 0, .068)); h = q.frame.sub(turn=turn)
    q.lathe(h, [(.0220, 0), (.0350, .004), (.0350, .012), (.0320, .020), (.0240, .026), (.0150, .028)], 'steel', 40); q.lathe(h, [(.0125, .027), (.0125, .036), (.0105, .038)], 'nickel', 6); q.lathe(h, [(.0052, .037), (.0052, .043), (0, .0435)], 'steel', 16)
    q.rod(h.p(0, .026, .012), h.p(0, .058, .013), .0100, .0088, 'steel', 20)
    g = Frame(h.p(0, .054, .013), h.r, -h.n); q.lathe(Frame(g.c, h.n, h.r), [(.0088, 0), (.0118, .003), (.0126, .012), (.0126, .088), (.0110, .098), (.0060, .102), (0, .103)], 'steel', 28)


# --- seats, ceiling, blinds, side windows ------------------------------------------------
def seat(x, y):
    z = FLOOR; room.block(lying(x, y, z), .36, .36, .012, 'rib', .003)
    for a in (-1, 1):
        for b in (-1, 1): room.hexagon(lying(x + a * .15, y + b * .15, z + .012), .009, .009)
    room.lathe(lying(x, y, z + .010), [(.075, 0), (.072, .020), (.045, .035), (.045, .22), (.055, .23), (.055, .34)], 'rib', 28); room.block(lying(x, y, z + .345), .30, .30, .035, 'rib', .006)
    room.rod((x + .10, y + .02, z + .33), (x + .285, y + .06, z + .30), .007, .007, 'steel', 10); room.ball((x + .29, y + .06, z + .30), .015, 'knob', 14, 8)
    room.block(lying(x, y, z + .380), .48, .45, .105, 'cushion', .038, 4)
    for a in (-1, 1): room.block(lying(x + a * .165, y, z + .470), .012, .36, .017, 'piping', .004, 1)
    up = Vector((0, -.12, 1)); f = Frame((x, y - .205, z + .455), (-1, 0, 0), up)
    room.block(f.sub(0, .27, -.02), .46, .56, .095, 'cushion', .036, 4); room.block(f.sub(0, .640, -.012), .32, .19, .080, 'cushion', .032, 4)
    for a in (-1, 1): room.block(f.sub(a * .155, .27, .070), .012, .44, .009, 'piping', .004, 1)
    room.block(f.sub(0, .30, -.034), .40, .66, .020, 'rib', .008)
    for a in (-1, 1):
        room.block(Frame((x + a * .265, y - .03, z + .655), (1, 0, 0), (0, 1, 0)), .055, .30, .034, 'knob', .013, 2); room.block(Frame((x + a * .265, y - .17, z + .42), (1, 0, 0), (0, 1, 0)), .018, .040, .245, 'rib', .004)

def fan(at, towards, r=.125, blades='grille'):
    """A small caged cab fan on a bracket."""
    n = (Vector(towards) - Vector(at)).normalized(); s_ = Vector((0, 0, 1)).cross(n).normalized(); f = Frame(at, s_, n.cross(s_))
    room.lathe(f, [(0, -.075), (.030, -.074), (.036, -.066), (.036, -.010), (.028, .0)], 'knob', 24)
    for i in range(3):
        a = 2 * pi * i / 3; v = []
        for k in range(5):
            q = .024 + (r - .040) * k / 4; w = .50 - .05 * k; v += [f.p(q * cos(a - w), q * sin(a - w), .004), f.p(q * cos(a + w), q * sin(a + w), .026)]
        g = [(2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2) for k in range(4)]; room.add(v, g, blades, None, True); room.add(v, [q[::-1] for q in g], blades, None, True)
    room.lathe(f, [(.026, -.002), (.026, .030), (.018, .036), (0, .037)], 'knob', 24)
    circle = lambda q, h, n=28: [f.p(q * cos(2 * pi * i / n), q * sin(2 * pi * i / n), h) for i in range(n)]
    for q, h, t in ((r, .012, .0030), (r * .80, .043, .0014), (r * .55, .049, .0014), (r * .30, .052, .0014)): room.tube(circle(q, h), t, 'nickel', 5, closed=True)
    for i in range(20): a = 2 * pi * i / 20; room.tube([f.p(.036 * cos(a), .036 * sin(a), .052), f.p(r * .7 * cos(a), r * .7 * sin(a), .046), f.p(r * .96 * cos(a), r * .96 * sin(a), .030), f.p(r * cos(a), r * sin(a), .010), f.p(r * .8 * cos(a), r * .8 * sin(a), -.030), f.p(.034 * cos(a), .034 * sin(a), -.050)], .0012, 'nickel', 4, False)
    return f

def blinds():
    """Sun blinds: a pleated sheet on a rod, drawn up over the top of each glass."""
    for s in (-1, 1):
        y = front(3.02) - .075; a, b = s * .72 - .56, s * .72 + .56; room.rod((a - .03, y, 3.050), (b + .03, y, 3.050), .0055, .0055, 'nickel', 12)
        for x in (a - .03, b + .03): room.block(Frame((x, y + .03, 3.050), (1, 0, 0), (0, 0, 1)), .018, .030, .040, 'knob', .003)
        n = 44; sheet = lambda z, k: [Vector((a + (b - a) * i / n, y - .008 + .0050 * k * sin(i * 1.9) + .0030 * k * sin(i * .73), z + .004 * sin(i * .41))) for i in range(n + 1)]
        v = [sheet(3.050, .5), sheet(3.020, .9), sheet(2.985, 1.1), sheet(2.955, 1.2)]; room.loft(v, 'blind', closed=False, flip=True); room.loft([[p + Vector((0, .0025, 0)) for p in r_] for r_ in v], 'blind', closed=False)
        for i in range(15): c = Vector((a + .03 + (b - a - .06) * i / 14, y, 3.050)); room.tube([c + Vector((0, .0095 * cos(2 * pi * k / 8), .0095 * sin(2 * pi * k / 8))) for k in range(8)], .0012, 'steel', 3, closed=True)
        for x in (s * .72 - .28, s * .72 + .28): room.block(Frame((x, y - .012, 2.975), (1, 0, 0), (0, 0, 1)), .020, .060, .006, 'knob', .002)

def side_windows():
    """The side window's sliding half, a grab rail beside the door."""
    for s in (-1, 1):
        x = s * 1.577
        for z in (2.255, 2.600): room.box((x - .008, PANE_Y - .296, z - .013), (x + .008, PANE_Y + .296, z + .013), 'alu', .002, 1)
        for y in (-.283, .283): room.box((x - .008, PANE_Y + y - .013, 2.255), (x + .008, PANE_Y + y + .013, 2.600), 'alu', .002, 1)
        room.box((x - s * .014 - .006, PANE_Y - .06, 2.592), (x - s * .014 + .006, PANE_Y + .06, 2.606), 'knob', .002, 1); glass.quad(sideways(s, PANE_Y, 2.428, 1.577), .55, .33, 'pane')
        room.bent([(s * 1.553, 9.585, 1.62), (s * 1.505, 9.585, 1.65), (s * 1.505, 9.585, 2.10), (s * 1.553, 9.585, 2.13)], .0095, 'steel', 12)

def extinguisher(x, y, z):
    c = (x, y, z); room.lathe(lying(*c), [(.044, 0), (.050, .006), (.050, .330), (.040, .365), (.018, .385), (.018, .405)], 'red', 28); room.block(lying(c[0], c[1], c[2] + .40), .030, .085, .022, 'knob', .004); room.tube([(c[0], c[1] + .03, c[2] + .41), (c[0] + .05, c[1] + .045, c[2] + .36), (c[0] + .055, c[1] + .03, c[2] + .20)], .006, 'rubber', 8)


# --- into the scene --------------------------------------------------------------------
def grime(p, n):
    """Boots and mops low down, a cloudiness of the paint elsewhere."""
    low = max(0.0, min(1.0, (FLOOR + .70 - p.z) / .60)); cloud = noise.noise(p * 3.1) * .5 + noise.noise(p * 9.0) * .3
    return 1.0 - .22 * low * (.6 + .4 * noise.noise(p * 7.0)) - .07 * max(0.0, cloud) * 2

def finish_cab(prefix, sheet_png, out, blend):
    """Shade, count and export; with --save the .blend too."""
    img = bpy.data.images.load(sheet_png); img.name = 'sheet'
    objects = kit.build(prefix, img, 24 if FAST else 128, reach=.35, floor=.22, grime=grime)
    under = {p.name: p.under for p in Part.all if getattr(p, 'under', None)}      # a part that rides on another one
    for o in objects:
        if o.name in under: m = o.matrix_world.copy(); o.parent = bpy.data.objects[under[o.name]]; o.matrix_parent_inverse.identity(); o.matrix_basis = o.parent.matrix_world.inverted() @ m
    total = 0
    for p in Part.all: total += p.triangles(); print('PART %-24s %6d' % (p.name, p.triangles()))
    print('TOTAL %d triangles, %d nodes, %d materials' % (total, len(Part.all), len({m.name for o in objects for m in o.data.materials})))
    if kit.TALLY:
        lines = open(sys._getframe(1).f_code.co_filename, encoding='utf8').read().split('\n')
        for line, n in sorted(Part.tally.items(), key=lambda q: -q[1])[:45]: print('%6d  %4d  %s' % (n, line, lines[line - 1].strip()[:110]))
    kit.export(out)
    if '--save' in sys.argv: bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, blend))
