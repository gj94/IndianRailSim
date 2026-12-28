"""The WAG-12B's working cab: assets/models/cabs/wag12b_desk.glb. The desk and the whole room round it, for both sections.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wag12b.py [-- --fast --keep-sheet --save]

A desk with a console bent round the driver: gauges at the left, two displays ahead, switches at the right, the brake
handles under the left hand and the power handle under the right (docs/cabs/wag12b.md says what of it is known and what
is not). The room is cab_room.py with the openings of the game's wag12b_a body, measured in its Blender master (the posts and panels beside its windows stand 14 cm in from the skin and stay: the walls are laid before them); seats,
lamps, blinds, door and pedals are the author's own from the WAP7 cab (parts/cab_fittings.blend). Original geometry by gj94.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_kit as K, cab_desk_clw as Clw
from cab_kit import *
from cab_room import Room

FLOOR_Z = 1.616                     # just over the ribs of the body's own floor
TOP, HOOD, EDGE = 2.360, 2.605, 8.000   # the table, the console's lid, the table's edge towards the driver
WALL = (.515, .515, .465)           # warm light grey
DESK = (.235, .275, .298)           # blue-grey
CONSOLE = (.105, .120, .127)        # the console, darker
FACE = (.046, .050, .052)          # the boards stand under the lid: any darker and by day they are one black hole
PALE = (.90, .92, .89)

K.begin('wag12b'); K.DARKEST = .55
# --- the drawings ---------------------------------------------------------------------------
def label(name, *rows, w=52, h=None, ground=FACE, ink=PALE, size=4.5):
    h = h or (3.0 + 5.4 * len(rows)); S.rect('l_' + name, w, h, 9, ground)
    for i, t in enumerate(rows): S.text(t, 0, (len(rows) - 1) * 2.7 - i * 5.4, size, ink, wide=.84)
Clw.air_dial('BPFP', 10, 2, 5, ('BRAKE PIPE', 'FEED PIPE'), ('BP', 'FP')); Clw.air_dial('MRBC', 10, 2, 5, ('MAIN RES.', 'BRAKE CYL.'), ('MR', 'BC'))
S.rect('BP', 124, 124, 5, BLACK); r = 54.5; S.arc(0, 0, r - .5, r, -135, 135, IVORY); Clw.ticks(0, 0, r, -135, 135, 50, 5, 0, (6.4, 4.6, 2.8), (.9, .7, .5), IVORY)
for i in range(0, 11, 2): a = radians(-135 + 27 * i); S.text(str(i), 41 * sin(a), 41 * cos(a), 6.2, wide=.8)
S.text('BRAKE PIPE', 0, 18, 4.2); S.text('kg/cm²', 0, -30, 4.4)
S.rect('stop', 88, 88, 5, YELLOW)
for i, ch in enumerate('EMERGENCY STOP'): a = -88 + 176 * i / 13; S.text(ch, 34.2 * sin(radians(a)), 34.2 * cos(radians(a)), 7.4, INK, turn=-a, bold=.03)
# The power handle's plate: away from the driver more power. The scale stands left of the slot.
S.rect('TB', 108, 206, 5, FACE); S.text('TRACTION', 0, 95, 5.4, PALE); S.text('%', -36, 84, 4.6, PALE)
for i in range(11): y = -46 + 11.6 * i; S.line(-22, y, -14 if i % 5 else -10, y, .9 if i % 5 == 0 else .6, PALE); (S.text(str(i * 10), -25, y, 5.0, PALE, align='RIGHT') if i % 5 == 0 else None)
S.text('0', 30, -46, 6.0, PALE); S.text('ELECTRIC BRAKE', 0, -95, 4.6, PALE); S.poly([(-20, -56), (-14, -56), (-17, -84)], PALE)
# The train brake's: away released, near applied, last the emergency.
S.rect('AB', 104, 176, 5, FACE); S.text('AUTO BRAKE', 0, 80, 5.0, PALE)
for t, y in (('RELEASE', 52), ('RUNNING', 34), ('MIN. SERVICE', 14), ('FULL SERVICE', -26)): S.line(-6, y, 2, y, .9, PALE); S.text(t, 4.5, y, 3.5, PALE, align='LEFT', wide=.76)
S.poly([(-4, 11), (0, 11), (-1, -23), (-3, -23)], PALE); S.box(23, -52, 50, 9, (.48, .02, .012), 1); S.text('EMERGENCY', 23, -52, 4.6, WHITE)
S.rect('DB', 88, 96, 5, FACE); S.text('LOCO BRAKE', 0, 41, 4.8, PALE); S.text('REL', 0, 31, 3.6, PALE); S.text('APPLY', 0, -37, 3.6, PALE)
for n, rows in (('REV', ('F', '0', 'R')),): S.rect('REV', 58, 84, 6, FACE); [S.text(t, -19, 22 - 22 * i, 6.0, PALE) for i, t in enumerate(rows)]; S.text('REVERSER', 0, 36, 4.0, PALE)
for n, rows in (('horn', ('HORN',)), ('vcd', ('VIGILANCE',)), ('panto', ('PANTO',)), ('vcb', ('MAIN', 'BREAKER')), ('reset', ('FAULT', 'RESET')), ('sand', ('SAND',)), 
        ('comp', ('COMPR.',)), ('blow', ('BLOWER',)), ('park', ('PARKING', 'BRAKE')), ('neutral', ('NEUTRAL', 'SECTION')), ('emg', ('EMERGENCY', 'BRAKE')), ('brk', ('BRAKES', 'APPLIED')),
        ('slip', ('WHEEL', 'SLIP'))): label(n, *rows)
def rotary_plate(name, title, marks):
    S.rect('r_' + name, 60, 60, 8, FACE); S.text(title, 0, -25, 4.9, PALE, wide=.8)
    for t, a in marks: S.line(15.5 * sin(radians(a)), 15.5 * cos(radians(a)), 19 * sin(radians(a)), 19 * cos(radians(a)), .8, PALE); S.text(t, 24.5 * sin(radians(a)), 22.5 * cos(radians(a)), 4.2, PALE, wide=.78)
rotary_plate('head', 'HEAD LAMP', (('OFF', -50), ('DIM', 0), ('FULL', 50))); rotary_plate('cab', 'CAB LAMP', (('OFF', -35), ('ON', 35)))
rotary_plate('wipe', 'WIPER', (('OFF', -75), ('INT', -25), ('SLOW', 25), ('FAST', 75)))
S.rect('id', 150, 30, 5, (.60, .62, .60)); S.text('WAG-12B', -34, 0, 11, INK); S.text('60027', 42, 0, 11, INK)
S.rect('fire_ext', 120, 40, 5, (.50, .022, .012)); S.text('FIRE EXTINGUISHER', 0, 0, 9, WHITE, wide=.74)
S.rect('aid', 90, 40, 5, (.03, .30, .10)); S.text('FIRST AID', 0, 0, 11, WHITE)
S.rect('volts', 90, 90, 5, YELLOW); S.poly([(-32, -22), (32, -22), (0, 34)], INK); S.poly([(-26, -18.5), (26, -18.5), (0, 27)], YELLOW); S.poly([(4, 17), (-9, -2), (-1, -2), (-4, -15), (9, 3), (1, 3)], INK); S.text('25 000 V', 0, -33, 8, INK)
img = K.sheet_image(); Clw.DESK = DESK; Clw.materials(img)
# By day no light the game has reaches the boards under the lid; a trace of their own stands in for what a cab's walls throw back.
LIFT = .11; own = lambda c: tuple(LIFT * k for k in c)
bpy.data.materials.remove(K.MATS['board']); material('board', BLACK, .52, sheet=img, glow=(LIFT,) * 3)
material('console', CONSOLE, .50, glow=own(CONSOLE)); material('face', FACE, .46, glow=own(FACE))
material('charcoal', (.023, .030, .029), .55); material('alu', (.40, .43, .43), .34, .45)
material('wall', WALL, .56); material('ceiling', (.60, .61, .58), .60); material('seam', (.010, .013, .018), .57)
material('cloth', (.045, .055, .080), .86, sheet=K.check_cloth('cloth', (.022, .030, .050), (.060, .075, .115), 64, 16))
material('diffuser', (.78, .80, .73), .38); material('floor', (.052, .058, .062), .66); material('mat', (.020, .022, .022), .82)
material('cord', (.014, .015, .015), .5); material('screen_off', (.006, .008, .010), .16); material('white', (.66, .67, .64), .45)

desk, faces, glass = Part('Desk'), Part('Faces'), Part('Glass')
part, fit = Part('Room'), Part('Fittings'); part.far = fit.far = True
for q in (desk, faces): q.speck((0, 8.75, 2.45))
part.speck((0, 8.90, 2.42)); fit.speck((0, 8.91, 2.42))

# --- the room --------------------------------------------------------------------------------
R = Room(part, y0=8.958, z0=2.67, lean=.252, sweep=.068, sill=2.530, low=2.300, floor=FLOOR_Z, back=5.925, side=1.382, skirt=8.10, deep=(.155, .118),
    pane=(.670, 2.668, 3.602, 1.100, .040),
    turn=[(1.322, 0), (1.344, -.005), (1.362, -.016), (1.374, -.032), (1.380, -.047), (1.382, -.060)],
    cove=[(1.382, 3.590), (1.362, 3.622), (1.322, 3.655), (1.240, 3.685)],
    door=dict(y=(6.112, 6.868), top=3.500, glass=(6.480, 2.890, .400, .815, .040), rail=6.990, lock=1),
    win=dict(y=(7.138, 8.522), z=(2.602, 3.540), r=.035),
    wall_screws=[(5.98, 2.4), (5.98, 3.2), (7.03, 1.9), (7.70, 2.25), (8.46, 2.25), (7.03, 3.56), (7.80, 3.57)])
R.front_wall(seal='rubber', screws=False)
for s in (-1, 1):
    g, u, h = R.side_wall(s)
    # A shallow cover along the wall under the window, with a socket and a cup holder in it.
    c = g.sub(u(7.62), h(2.22)); part.block(c, .92, .30, .016, 'wall', .005)
    for i in (-1, 0, 1):
        for v in (-1, 1): part.screw(c.sub(i * .43, v * .125, .016), .0050, 40 * i + 25 * v)
    borrow(fit, 'socket', (.054, -.48, .13) if s < 0 else (-.054, -.48, .13), about=(0, 0, 0), scale=(1 if s < 0 else -1, 1, 1))
R.coves(); R.ceiling_floor(seams=(6.62, 7.70), ribs=(9, 6.06, .13))
wall = R.back_wall(.784, 3.330)
borrow(fit, 'rear_door', (0, R.back - 7.262, FLOOR_Z - 1.609), about=(0, 7.262, 1.609), scale=(1, 1, (3.326 - FLOOR_Z) / (3.515 - 1.609)), glass=glass)
low_z = lambda z: z - 2.70
# Behind the driver a tall cabinet of breakers, behind the assistant one for clothes; both flat, clear of the side doors.
for s in (1, -1):
    c = wall.sub(s * .885, low_z(2.52)); part.block(c, .80, 1.56, .105, 'wall', .008, 3)
    for v, tall in ((.40, .70), (-.38, .72)):
        d = c.sub(0, v, .105); part.block(d, .74, tall, .010, 'wall', .004); part.block(d.sub(-s * .325, 0, .010), .026, .110, .016, 'charcoal', .005)
        for e in (-1, 1): part.rod(d.p(s * .366, e * tall * .36 - .04, .012), d.p(s * .366, e * tall * .36 + .04, .012), .007, .007, 'alu', 12)
    for i in range(7): part.block(c.sub(0, -.62 + .016 * i, .1152), .30, .006, .0012, 'dark', .0004, 1)
v = wall.sub(.885, low_z(3.13), .1152); part.quad(v.sub(.20, .02), .090, .090, 'board', 'volts', .0004)
for i in range(8): part.block(wall.sub(.70 + .034 * i, low_z(2.84), .1150), .018, .050, .010, 'plastic', .001, 1)
part.quad(wall.sub(-.885, low_z(3.10), .1158), .110, .049, 'board', 'aid'); part.block(wall.sub(-.885, low_z(3.41)), .46, .16, .12, 'white', .010, 3)
for x in (-.47, .47): hook = wall.sub(x, .62); part.block(hook, .030, .055, .004, 'alu', .001, 1); part.rod(hook.p(0, -.010, 0), hook.p(0, .010, .050), .0045, .0045, 'steel', 12)
ext = FLOOR(-.560, R.back + .185, FLOOR_Z + .02)
part.lathe(ext, [(.066, 0), (.070, .006), (.070, .36), (.062, .40), (.038, .426), (.022, .436), (.022, .455)], 'red', 36); part.rod(ext.p(0, 0, .455), ext.p(0, 0, .50), .017, .014, 'brass', 18)
part.block(ext.sub(0, .020, .495), .026, .110, .012, 'charcoal', .004); part.block(ext.sub(0, .025, .525), .026, .100, .008, 'charcoal', .003); part.lathe(ext, [(.0715, .20), (.0715, .225)], 'alu', 36, cap=False)

# --- the table and what is under it ---------------------------------------------------------
BACK = lambda x, z=2.53: R.front(z, x) - .006; S_ = R.side
R.slab(EDGE, TOP, thick=.060)
part.block(Frame((0, EDGE + .045, TOP - .130), (1, 0, 0), (0, 0, 1)), 2 * S_ - .04, .140, .020, 'desk', .004)
for s in (-1, 1): part.block(FLOOR(s * (S_ - .070), (EDGE + .14 + BACK(1.4)) / 2, FLOOR_Z), .140, BACK(1.4) - EDGE - .14, TOP - .055 - FLOOR_Z, 'desk', .005)
UP, DY, k = FLOOR_Z - 1.635, -.415, (TOP - .055 - FLOOR_Z) / (2.365 - 1.635)
low = lambda name, at, k, **q: borrow(fit, name, (at, DY, UP), about=(0, 0, 1.635), scale=(1, 1, k), **q)
low('pedestal', .02, k); low('footboard', .09, .92); low('heater', 0, .92)
for x in (-.205, .090, .385): borrow(fit, 'pedal', (x, DY, UP - .012))
for s in (-1, 1): part.panel(Frame((s * S_ / 2, BACK(S_ / 2) - .02, (FLOOR_Z + TOP) / 2), (1, -s * R.sweep, 0), (0, 0, 1)), [(-S_ / 2, -.37), (S_ / 2, -.37), (S_ / 2, .33), (-S_ / 2, .33)], [], 'wall', .16)

# --- the console ------------------------------------------------------------------------------
# Its foot on the table, five straight pieces: gauges, displays, switches, the end towards the assistant, the assistant's part.
TILT = 42.0; RUN = (HOOD - TOP) * math.tan(radians(TILT))
class Line:
    """One side in plan: from a towards b; `run`: how far its top stands back."""
    def __init__(self, a, b, run): self.a, self.d, self.run = Vector((*a, 0)), (Vector((*b, 0)) - Vector((*a, 0))).normalized(), run; self.away = Vector((-self.d.y, self.d.x, 0))
    def at(self, k): return self.a + self.away * self.run * k
def meet(l, m, k, z):
    p, q, r, s = l.at(k), m.at(k), l.d, m.d; t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / (r.x * s.y - r.y * s.x); e = p + r * t; return Vector((e.x, e.y, z))
A0, A1, B1, C1, D0 = (-S_, 8.070), (-1.050, 8.285), (-.290, 8.285), (.060, 8.055), (.085, 8.520)
lines = [Line((-S_, 8.6), (-S_, 8.0), 0), Line(A0, A1, RUN), Line(A1, B1, RUN), Line(B1, C1, RUN), Line(C1, D0, 0), Line(D0, (S_, 8.520), .115), Line((S_, 8.0), (S_, 8.6), 0)]
foot = [meet(a, b, 0, TOP) for a, b in zip(lines, lines[1:])]; head = [meet(a, b, 1, HOOD) for a, b in zip(lines, lines[1:])]
def skin(a, b, c, d, mat, cell=.035):
    n, m = max(1, int((b - a).length / cell)), max(1, int((d - a).length / cell)); v = [(a.lerp(b, i / n)).lerp(d.lerp(c, i / n), j / m) for j in range(m + 1) for i in range(n + 1)]
    desk.add(v, [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(m) for i in range(n)], mat)
for i in range(5): skin(foot[i], foot[i + 1], head[i + 1], head[i], 'console')
# The lid: a sheet with a turned lip over the boards, back to the wall under the windscreens.
LIP, THICK = .016, .013
over = []
for i, p in enumerate(head):
    a, b = lines[i], lines[i + 1]; la, lb = Line((0, 0), (1, 0), 0), Line((0, 0), (1, 0), 0)
    for q, l in ((la, a), (lb, b)): q.d, q.away = l.d, l.away; q.a = l.at(1) - l.away * (LIP if l.run or l is lines[4] else 0); q.run = 0
    over.append(meet(la, lb, 0, HOOD + THICK))
back = [Vector((x, R.front(HOOD, x) + .012, 0)) for x in (S_, 0, -S_)]
lid = Frame((0, 8.5, HOOD + THICK), (1, 0, 0), (0, 1, 0)); desk.panel(lid, [(p.x, p.y - 8.5) for p in over + back], [], 'console', .06)
for a, b in zip(over, over[1:]):
    d = Vector((0, 0, THICK + .006)); desk.add([a - d, b - d, b - Vector((0, 0, .002)), a - Vector((0, 0, .002))], [(0, 1, 2, 3)], 'console'); n = (b - a).cross(Vector((0, 0, 1))).normalized() * -.002
    desk.add([a - Vector((0, 0, .002)), b - Vector((0, 0, .002)), b + n, a + n], [(0, 1, 2, 3)], 'console', None, True)
    e = (b - a).cross(Vector((0, 0, 1))).normalized() * -(LIP + .004); desk.add([a - d, b - d, b - d + e, a - d + e], [(3, 2, 1, 0)], 'console')
for x in (-1.20, -.95, -.70, -.45, -.20, .35, .60, .85, 1.10):     # the air for the windscreens
    for i in range(4): desk.block(lid.sub(x, R.front(HOOD, x) - 8.5 - .050 - .013 * i, .0002), .150, .0062, .0008, 'dark', .0003, 1)

# It is of four sheets, screwed down along their seams; on it a ledge for papers under the pillar.
for x in (-1.050, -.290, .085, .735):
    y0, y1 = max(p.y for p in head[1:3]) - 8.5 + .012 if x < 0 else head[4].y - 8.5 + .012, R.front(HOOD, x) - 8.5 - .10
    desk.block(lid.sub(x, (y0 + y1) / 2, .0001), .0016, y1 - y0, .0004, 'dark', 0, 1)
    for e in (-1, 1):
        for y in (y0 + .02, y1 - .02): desk.screw(lid.sub(x + e * .014, y, 0), .0048, 300 * x + 50 * e)

def board_on(i, h=.300, yawed=True):
    """The board on piece i of the console: its middle, and how wide it may be."""
    a, b, c, d = foot[i], foot[i + 1], head[i + 1], head[i]; l = lines[i + 1]; along = lambda p: (p - a).dot(l.d)
    x0, x1 = max(0, along(d)), min((b - a).length, along(c)); m = a + l.d * (x0 + x1) / 2 + l.away * l.run / 2 + Vector((0, 0, (HOOD - TOP) / 2))
    return board(m, math.atan2(l.d.y, l.d.x), math.atan2(l.run, HOOD - TOP)), x1 - x0
A, wa = board_on(0); B, wb = board_on(1); C, wc = board_on(2); D, wd = board_on(4)
print('BOARDS', *('%.3f' % q for q in (wa, wb, wc, wd)))
def plate(fr, w, h):
    desk.block(fr, w, h, .0035, 'face', .0015, 2)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(fr.sub(x * (w / 2 - .009), y * (h / 2 - .009), .0035), .0042, 40 * x + 25 * y)
    return fr.sub(0, 0, .0035)
A, B, C, D = plate(A, wa - .014, .290), plate(B, wb - .014, .290), plate(C, wc - .014, .290), plate(D, wd - .10, .235)
HOLDERS.update({'A': A, 'B': B, 'C': C, 'D': D})

def words(fr, name):
    w, h = (q * .001 for q in S.rects['l_' + name][4:]); desk.quad(fr, w, h, 'board', 'l_' + name, .0003)
def lamp(fr, name, colour, node=None, holder=None):
    """A square lit legend: a dark frame, a cap; its words under it."""
    desk.block(fr, .030, .030, .0060, 'plastic', .0022, 2); cap = moving(node, fr, holder) if node else desk
    cap.block(fr, .0225, .0225, .0030, colour, .0014, 2, at=.0055); words(fr.sub(0, -.0245), name)
def push(fr, name, colour, node=None, holder=None):
    desk.lathe(fr, [(.0165, 0), (.0165, .0050), (.0155, .0065), (.0130, .0065), (.0126, .0045)], 'alu', 36); cap = moving(node, fr, holder) if node else desk
    cap.lathe(fr, [(.0122, .0030), (.0122, .0085), (.0112, .0098), (0, .0102)], colour, 32); words(fr.sub(0, -.0255), name)
def rotary(fr, name, node, holder, at=0.0):
    desk.quad(fr, .060, .060, 'board', 'r_' + name, .0003); desk.lathe(fr, [(.0140, 0), (.0140, .0030), (.0125, .0042)], 'alu', 32)
    q = moving(node, fr, holder) if node else desk; g = fr.sub(turn=at)
    q.lathe(g, [(.0118, .0040), (.0112, .0130), (.0100, .0145), (0, .0148)], 'plastic', 32); q.block(g.sub(0, .0022), .0072, .0285, .0110, 'plastic', .0024, 2, at=.0085); q.block(g.sub(0, .0112), .0014, .0085, .0004, 'ivory', 0, 1, at=.0195)
def mushroom(fr):
    desk.lathe(fr, [(.0405, 0), (.0405, .0012)], 'black', 64); desk.disc(fr, .0405, 'board', 'stop', .0014)
    desk.lathe(fr, [(.0165, .001), (.0165, .014), (.0135, .015), (.0135, .024)], 'black', 32); desk.lathe(fr, [(.0135, .022), (.0205, .0235), (.0225, .0265), (.0225, .0310), (.0212, .0350), (.0170, .0385), (.0100, .0405), (0, .0412)], 'red', 40)
DIAL = .0475
def gauge(fr, rect):
    r = DIAL; desk.lathe(fr, [(r + .0100, 0), (r + .0100, .0065), (r + .0080, .0090), (r + .0020, .0098), (r + .0008, .0090), (r, .0025)], 'plastic', 64, cap=False)
    # (The drawing is of a dial 57.5 mm in radius: made smaller as a whole.)
    k = r / .0575; w = S.rects[rect][4] * .001; ring = [(cos(2 * pi * i / 64), sin(2 * pi * i / 64)) for i in range(64)]
    faces.add([fr.p(0, 0, .003)] + [fr.p(r * 1.01 * x, r * 1.01 * y, .003) for x, y in ring], [(0, 1 + i, 1 + (i + 1) % 64) for i in range(64)], 'face_air_glow', [S.uv(rect, .5, .5)] + [S.uv(rect, .5 + r / k * x / w, .5 + r / k * y / w) for x, y in ring])
    glass.lathe(fr, [(r + .0004, .0084)], 'glass', 48); return fr.sub(0, 0, .0046)
def needle(name, fr, holder, length, rest, tail=.011, wide=.0030, hub=.0046):
    q = moving(name, fr, holder); g = fr.sub(turn=rest)
    q.add([g.p(-wide * .5, -tail), g.p(wide * .5, -tail), g.p(wide * .55, length * .55), g.p(0, length), g.p(-wide * .55, length * .55)], [(0, 1, 2, 3, 4)], 'needle_glow'); q.lathe(g, [(hub, -.0008), (hub, .0016), (hub * .7, .0026)], 'needle_glow', 24)

# The gauges, three lamps under them.
g = gauge(A.sub(-.064, .050), 'MRBC'); needle('Needle_mr', g.sub(-.0070), 'A', .0370, 175); needle('Needle_bc', g.sub(.0070), 'A', .0370, -175)
g = gauge(A.sub(.064, .050), 'BPFP'); needle('Needle_bp', g.sub(-.0070), 'A', .0370, 175); needle('Needle_fp', g.sub(.0070), 'A', .0370, -175)
lamp(A.sub(-.076, -.070), 'emg', 'red_off', 'Lamp_emergency', 'A'); lamp(A.sub(0, -.070), 'brk', 'amber_off', 'Lamp_brake', 'A'); lamp(A.sub(.076, -.070), 'slip', 'amber_off')
# The two displays: a flat housing, keys along the foot and up both sides.
SW, SH = .2560, .1920
for x, name in ((-.186, 'drive'), (.186, 'loco')):
    d = B.sub(x, .010); HOLDERS[name] = d; desk.block(d, .340, .256, .0110, 'plastic', .0060, 3)
    desk.quad(d.sub(0, .012), SW + .014, SH + .014, 'screen_off', None, .0112); q = moving('Screen_' + name, d.sub(0, .012, .0116), name); q.quad(d.sub(0, .012, .0116), SW, SH, 'dark')
    for i in range(10): desk.block(d.sub(-.1215 + .027 * i, -.111, .0106), .0200, .0125, .0030, 'charcoal', .0014, 2); desk.block(d.sub(-.1215 + .027 * i, -.111, .0137), .0070, .0012, .0002, 'ivory', 0, 1)
    for s in (-1, 1):
        for i in range(6): desk.block(d.sub(s * .1535, .082 - .028 * i, .0106), .0135, .0180, .0030, 'charcoal', .0014, 2)
# Switches and buttons at the right.
rotary(C.sub(-.110, .094), 'head', 'Switch_headlight', 'C', 50); rotary(C.sub(-.045, .094), 'cab', 'Switch_cab_light', 'C', 35)
rotary(C.sub(.020, .094), 'wipe', 'Switch_wiper', 'C', 75); mushroom(C.sub(.094, .088))
for i, (n, col, node) in enumerate((('panto', 'green_off', 'Lamp_panto'), ('vcb', 'green_off', None), ('neutral', 'yellow_off', None), ('reset', 'amber_off', None))): push(C.sub(-.102 + .068 * i, .014), n, col, node, 'C')
for i, (n, col) in enumerate((('comp', 'green_off'), ('blow', 'green_off'), ('sand', 'yellow_off'), ('park', 'red_off'))): push(C.sub(-.102 + .068 * i, -.072), n, col)
# The assistant's side: air, a gauge of the brake pipe, a stop of their own.
for x in (-.42, .02):
    for i in range(9): desk.block(D.sub(x, .072 - .018 * i, 0), .330, .0085, .0040, 'plastic', .0012, 1); desk.block(D.sub(x, .063 - .018 * i, 0), .326, .0060, .0006, 'dark', 0, 1)
g = gauge(D.sub(.315, .010), 'BP'); needle('Needle_bp_assistant', g, 'D', .0390, 135); mushroom(D.sub(.455, .010))
desk.quad(Frame((.004, R.front(2.80) - .003, 2.80), (1, 0, 0), (0, -R.lean, 1)), .120, .024, 'board', 'id', .001)

# --- on the table ------------------------------------------------------------------------------
def on_table(x, y, w, d, rect, holder=None):
    f = FLOOR(x, y, TOP); desk.block(f, w, d, .0030, 'face', .0012, 2); desk.quad(f, w - .003, d - .003, 'board', rect, .0032, 8)
    for a in (-1, 1):
        for b in (-1, 1): desk.screw(f.sub(a * (w / 2 - .008), b * (d / 2 - .008), .0030), .0040, 60 * a + 20 * b)
    if holder: HOLDERS[holder] = f
    return f
PIV = .110
def lever(f, name, holder, x, y0, y1, grip):
    """A handle that swings fore and aft about a point under the table; at rest it stands upright at (x, y0 .. y1's zero)."""
    desk.block(f.sub(x, (y0 + y1) / 2), .0150, y1 - y0, .0036, 'dark', .0030, 2)
# Power and electric brake, under the right hand.
T = on_table(-.268, 8.112, .108, .206, 'TB', 'TB'); lever(T, '', '', .010, -.092, .078, None)
f = T.sub(.010, -.046, -PIV); q = moving('Handle_power', f, 'TB'); q.rod(f.p(0, 0, PIV - .004), f.p(0, 0, PIV + .070), .0075, .0060, 'steel', 24)
q.block(f.sub(0, 0, PIV - .003), .0125, .046, .0075, 'steel', .003, 2); q.lathe(f.sub(0, 0, PIV + .058), [(.0105, 0), (.0120, .004), (.0110, .012)], 'plastic', 28)
q.block(f.sub(0, .002, PIV + .066), .058, .036, .040, 'plastic', .012, 4); q.block(f.sub(-.0292, .004, PIV + .080), .003, .012, .014, 'red', .001, 1)
# The direction.
V = on_table(-.392, 8.170, .058, .084, 'REV', 'REV'); f = V.sub(.006, -.004, -.060); desk.block(V.sub(.006, -.004), .0110, .056, .0036, 'dark', .003, 2)
q = moving('Handle_reverser', f, 'REV'); q.rod(f.p(0, 0, .058), f.p(0, 0, .094), .0046, .0040, 'steel', 18); q.ball(f.p(0, 0, .100), .0105, 'plastic', 24, 14)
# The train's brake and the locomotive's own, under the left.
T = on_table(-1.095, 8.092, .104, .176, 'AB', 'AB'); desk.block(T.sub(-.022, -.006), .0150, .142, .0036, 'dark', .0030, 2)
f = T.sub(-.022, .034, -PIV); q = moving('Handle_brake', f, 'AB'); q.rod(f.p(0, 0, PIV - .004), f.p(0, 0, PIV + .062), .0075, .0058, 'steel', 24); q.block(f.sub(0, 0, PIV - .003), .0125, .046, .0075, 'steel', .003, 2)
q.lathe(f.sub(0, 0, PIV + .056), [(.0100, 0), (.0150, .006), (.0168, .020), (.0160, .038), (.0110, .048), (0, .051)], 'red', 32)
T = on_table(-1.243, 8.062, .088, .096, 'DB'); f = T.sub(0, -.004); desk.lathe(f, [(.0230, .003), (.0215, .0060), (.0150, .0120), (.0090, .0200), (.0060, .0220)], 'rubber', 32); desk.rod(f.p(0, 0, .020), f.p(0, 0, .062), .0050, .0042, 'steel', 18); desk.ball(f.p(0, 0, .070), .0130, 'plastic', 26, 16)
# Horn and vigilance, flat in the table to either side of the driver's knees; between them a mat to write on, a clip.
for x, n, col, node in ((-.955, 'horn', 'yellow', 'Button_horn'), (-.392, 'vcd', 'white', None)):
    f = FLOOR(x, 8.075, TOP); desk.block(f.sub(0, -.006), .058, .066, .0025, 'face', .0012, 2); HOLDERS['T_' + n] = f.sub(0, 0, .0025)
    push(f.sub(0, 0, .0025), n, col, node, 'T_' + n)
m = FLOOR(-.690, 8.145, TOP); desk.block(m, .330, .225, .0030, 'mat', .0012, 2); desk.block(m.sub(0, .095, .003), .085, .018, .006, 'steel', .002, 2); desk.block(m.sub(0, -.006, .003), .210, .190, .0012, 'white', 0, 1)
for i in range(9): desk.block(m.sub(0, .062 - .017 * i, .0042), .180, .0008, .0002, 'ink', 0, 1)
# The telephone, on the table beside the end of the console.
h = FLOOR(.245, 8.310, TOP).sub(turn=-8); desk.block(h, .092, .215, .038, 'plastic', .010, 3); desk.block(h.sub(0, 0, .038), .046, .150, .018, 'charcoal', .008, 3)
for v in (-.078, .078): desk.block(h.sub(0, v, .038), .056, .058, .026, 'charcoal', .011, 3)
prev = None
for i in range(97):
    t = i / 96; a = 2 * pi * 16 * t; p = h.p(.052 + .006 * cos(a) + .030 * sin(pi * t), -.085 + .17 * t, .012 + .006 * sin(a))
    if prev is not None: desk.rod(prev, p, .0016, .0016, 'cord', 6)
    prev = p

# --- the author's fittings ------------------------------------------------------------------
borrow(fit, 'seat', (.090, -.510, UP), tile=.036); borrow(fit, 'seat', (1.470, -.590, UP), tile=.036)
top = R.cove[-1][1]
for s in (1, -1):
    m = (s, 1, 1)
    borrow(fit, 'ceiling_light', (0, -.62, top - 3.572), scale=m); borrow(fit, 'task_lamp', (s * .30, -.60, top - 3.451), scale=m)
    # The blinds, turned with the glass, which falls back towards the corners.
    c = Vector((-.670, 9.074, 3.373)); by = Vector((s * -.670, 8.652, 3.415)) - Vector((c.x * s, c.y, c.z)) + Vector((c.x * s - c.x, 0, 0))
    borrow(fit, 'blind', by, about=c, scale=m, turn=s * math.degrees(math.atan(R.sweep)))
for y in (-.78, -1.38): borrow(fit, 'ceiling_vent', (0, y, top - 3.567))

K.finish(baked=True)
