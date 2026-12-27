"""The WDP4D's working cab, desk and room: assets/models/cabs/wdp4d_desk.glb.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wdp4d.py -- [--fast --keep-sheet --save --tally]

One light grey desk across the whole cab under a shelf: Siemens screens in dark blue panels, three air gauges in a blue one, the
throttle drum at the far left and the brake unit right of the papers. The locomotive has a cab at each end, both alike; this room fits
both: the rear cab of the vehicle's model is 15 cm shorter and its side windows stand 7 cm off, so the room is as long as the
shorter one and its side windows are as wide as both leave free.
Original geometry and drawing by gj94, after the videos listed in docs/cabs/wdp4.md (looked at only; nothing was copied from them).
Places on the desk are (q from the cab's left wall, d back from the front wall). The common parts are in cab_gm.py.
"""
import bpy, os, sys
from mathutils import Vector
from math import sin, cos, tan, pi, radians, atan2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_paint_kit as kit, cab_gm as gm
from cab_paint_kit import Frame, Part, lying, rounded, needle, lin, paint
from cab_gm import WHITE, INK, RED, GREEN, YELLOW, BLACK, WORN, FLOOR

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
KEY = 'wdp4d'; FAST = '--fast' in args
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'cabs', KEY + '_desk.glb'); WORK = os.path.join(ROOT, '.local', 'cabs')
os.makedirs(os.path.dirname(OUT), exist_ok=True); os.makedirs(WORK, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

H = gm.Shell(10.556, 8.404, 1.509, 1.350, (8.835, 9.812), (1.29, 1.50))
F, B, L = H.F, H.B, -H.X
gm.colours()
paint('desk', '#a9a79f', 'shell'); paint('shelf', '#7b7870', 'shell'); paint('navy', '#27323f', 'shell'); paint('blue', '#1f4d92', 'shell'); paint('screen_frame', '#403f3b', 'shell')
paint('ring', '#161513', 'shell'); paint('glass_off', '#23292c', 'metal'); paint('teal', '#2f9c93', 'metal')

NAVY = lin('#27323f'); FRAME = lin('#403f3b'); KEYCAP = lin('#605f59')
S = kit.S = gm.Sheet(3072, BLACK)

def draw():
    gm.draw_air(S); gm.draw_drum(S, NAVY); gm.draw_brakes(S)
    # The frame of a screen, 290 x 240, and its keys; the picture's place is a hole in the drawing only.
    S.rect('FRAME', 290, 240, 4.4, FRAME)
    def key(x, y, w=21, h=15): S.box(x, y, w, h, BLACK, 2.5); S.box(x, y, w - 1.2, h - 1.2, KEYCAP, 2)
    line = lambda pts, w=1.1: [S.line(a, b, c, d, w, WHITE) for (a, b), (c, d) in zip(pts, pts[1:])]
    for i in range(10):
        x = -122 + 23.2 * i; key(x, 106); key(x, -106); S.text(str((i + 1) % 10), x, -106, 9, WHITE, bold=.04)
        o = lambda *p: line([(x + a, 106 + b) for a, b in p])
        if i == 0: o((6, 0), (-6, 0)); o((-2, 4), (-6, 0), (-2, -4))
        elif i == 1: o((-3, -5), (-3, 5), (5, 3), (-3, 0))
        elif i == 2: S.text('i', x, 106, 10, WHITE, bold=.06)
        elif i == 3: S.edge(13, 8, 1, WHITE, KEYCAP, 0, x, 106)
        elif i in (4, 5): S.text('V>0' if i == 4 else 'V=0', x, 106, 6, WHITE, most=17, bold=.03)
        elif i == 7:
            S.disc(x, 106, 2.6, WHITE, 20)
            for k in range(8): a = k * pi / 4; line([(x + 4 * cos(a), 106 + 4 * sin(a)), (x + 6 * cos(a), 106 + 6 * sin(a))], .9)
        elif i == 8: S.disc(x, 106, 4.8, WHITE, 28); S.box(x + 2.6, 106, 5.2, 8.2, KEYCAP)
        elif i == 9: S.edge(6, 8, .9, WHITE, KEYCAP, 0, x - 3, 106); S.edge(6, 8, .9, WHITE, KEYCAP, 0, x + 2.5, 104.5)
    for i in range(6):
        y = 74 - 27 * i; key(129, y, 19, 20); o = lambda *p: line([(129 + a, y + b) for a, b in p])
        if i == 0: S.text('C', 129, y, 10, WHITE, bold=.05)
        elif i == 1: o((-2, 5), (3, 0), (-2, -5))
        elif i == 2: o((2, 5), (-3, 0), (2, -5))
        elif i == 3: o((-5, -2), (0, 3), (5, -2))
        elif i == 4: o((-5, 2), (0, -3), (5, 2))
        else: o((5, 5), (5, 0), (-5, 0)); o((-2, 3), (-5, 0), (-2, -3))
    # Right of each screen: the alerter, a loudspeaker, a small locked door.
    S.rect('ALERT', 104, 240, 4.4, NAVY); S.edge(100, 236, .8, WORN, NAVY, 3); S.text('ALERTER', 0, 105, 8.5, WHITE, bold=.03)
    for x, w in ((-32, 'LT-1'), (0, 'RESET'), (32, 'LT-2')): S.text(w, x, 58, 5.4, WHITE)
    S.disc(0, -22, 40, lin('#1b232d'))
    for ring in range(1, 6):
        for i in range(6 * ring): a = 2 * pi * i / (6 * ring); S.disc(6.8 * ring * cos(a), -22 + 6.8 * ring * sin(a), 2.1, BLACK, 10)
    S.disc(0, -22, 2.1, BLACK, 10); S.edge(86, 34, .8, BLACK, NAVY, 2, 0, -94)
    for n, a in (('n_mr', 'MAIN RES'), ('n_bc', 'BRAKE CYL'), ('n_bp', 'BRAKE PIPE')): S.rect(n, 76, 11, 5.0, lin('#1f4d92')); S.text(a, 0, 0, 7.4, WHITE, most=72, bold=.03)
    S.rect('GAUGES', 380, 40, 3.4, WHITE); S.box(0, 0, 376, 36, lin('#1f4d92'))
    for x, a, b in ((-122, 'RED - MAIN RES', 'WHITE - EQ RES'), (0, 'RED - BC BOGIE 1', 'WHITE - BC BOGIE 2'), (122, 'RED - FEED PIPE', 'WHITE - BRAKE PIPE')): S.text(a, x, 7, 7.4, WHITE, most=112, bold=.02); S.text(b, x, -7, 7.4, WHITE, most=112, bold=.02)
    S.rect('WIPE', 100, 30, 4.0, NAVY)
    for x, w in ((-26, 'LEFT'), (26, 'RIGHT')): S.text(w, x, -7, 6, WHITE)
    S.text('WIPER', 0, 7, 7, WHITE, bold=.03)
    S.rect('CCB', 74, 20, 4.4, lin('#0b2016')); S.edge(72, 18, .6, lin('#1d2b23'), lin('#0b2016')); S.text('- -     - -     - -', 0, 0, 9, lin('#2f7a4a'))
    S.rect('BREAK', 290, 60, 3.0, NAVY)
    for i, w in enumerate(('CAB FAN', 'CAB LAMP', 'HOT PLATE', 'SPARE')): S.text(w, -96 + 38 * i, 20, 5, WHITE, most=34)
    S.text('OFF    ON', 92, 20, 6, WHITE)
    S.rect('FP', 64, 64, 4.4, BLACK); S.ticks(0, 0, 29, -135, 135, 50, 10, 5, (5, 3.4, 2.4), (.9, .6, .4), WHITE)
    for i in range(0, 11, 2): a = radians(-135 + 27 * i); S.text(str(i), 19 * sin(a), 19 * cos(a), 5.4, WHITE)
    S.text('F.P.', 0, -13, 5.4, WHITE, bold=.03)
    S.rect('PLATE', 210, 110, 2.6, WHITE); S.box(0, 40, 204, 24, lin('#1f4d92')); S.text('ENGINE CONTROL', 0, 40, 11, WHITE, bold=.04)
    for i in range(5): S.line(-94, 18 - 14 * i, 40 + 30 * sin(i * 2.1), 18 - 14 * i, 2.4, lin('#6d6b63'))
    S.rect('NOTICE', 210, 150, 2.4, lin('#d8d6cc')); S.edge(204, 144, .8, INK, lin('#d8d6cc')); S.text('INSTRUCTIONS TO CREW', 0, 58, 9, INK, bold=.03)
    for i in range(8): S.line(-90, 40 - 13 * i, 60 + 30 * sin(i * 2.3), 40 - 13 * i, 2.6, lin('#6d6b63'))
    S.rect('CHART', 150, 250, 2.0, lin('#cfccbf'))
    for i in range(17): S.line(-66, 112 - 14 * i, 66 if i % 6 == 0 else 24 + 40 * sin(i * 1.9), 112 - 14 * i, 2.8 if i % 6 == 0 else 2.0, lin('#6d6b63'))
    S.rect('PAPER', 200, 270, 2.0, lin('#d6d4ca')); S.text('CAUTION ORDER', 0, 118, 9, INK, bold=.03)
    for i in range(16): S.line(-88, 100 - 14 * i, 52 + 34 * sin(i * 1.7), 100 - 14 * i, 2.0, lin('#7c7a72'))

draw(); S.lay(); draw()
SHEET_PNG = os.path.join(WORK, KEY + '_sheet.png')
if '--keep-sheet' not in args or not os.path.exists(SHEET_PNG): S.render(SHEET_PNG, FAST)

room = Part('Room'); D = Part('Desk'); P = Part('Prints'); A = Part('Faces'); G = Part('Glass')
part = lambda name, fr: Part(name, fr)
gm.room(room, H)

# --- the desk --------------------------------------------------------------------------------
W = 2 * H.X                      # from wall to wall
FAR, NEAR = 2.735, 2.705         # the top's height at the panels' foot and at the driver's edge
FOOT, EDGE = .430, .840          # their distance from the front wall
HEAD, UNDER = .318, 3.012        # the panels' upper edge, under the shelf
SHELF, LIP = 3.046, .385         # the shelf's top, its rounded edge
LEAN = atan2(FOOT - HEAD, UNDER - FAR); TALL = (UNDER - FAR) / cos(LEAN)
X = lambda q: L + q
on = lambda q, d, turn=0.0: Frame((X(q), F - d, NEAR + (FAR - NEAR) * (EDGE - d) / (EDGE - FOOT)), (1, 0, 0), (0, EDGE - FOOT, FAR - NEAR)).sub(turn=turn)
def front(q, u, out=0.0, yaw=0.0):
    """On the leaning wall of panels, u up from its foot; yaw turns it to the driver's right hand (degrees)."""
    a = radians(yaw); r = Vector((cos(a), sin(a), 0)); ahead = Vector((-sin(a), cos(a), 0)); return Frame((X(q), F - FOOT, FAR), r, ahead * sin(LEAN) + Vector((0, 0, cos(LEAN)))).sub(0, u, out)

along = [X(-.001) + (W + .002) * i / 16 for i in range(17)]
def run(points, mat, flip=True): D.loft([[Vector((x, F - d, z)) for d, z in points] for x in along], mat, closed=False, flip=flip)
run([(FOOT + .004, FAR - .004), ((FOOT + HEAD) / 2, (FAR + UNDER) / 2), (HEAD, UNDER)], 'desk')                                       # the wall behind the panels
r = .017; edge = [(LIP + r * sin(t), SHELF - r + r * cos(t)) for t in (pi * i / 6 for i in range(7))]
run([(HEAD - .02, SHELF - 2 * r), (LIP, SHELF - 2 * r)], 'shelf'); run(edge[::-1], 'shelf'); run([(LIP, SHELF), (.20, SHELF), (.045, SHELF), (.012, SHELF - .012)], 'shelf')
D.panel(lambda x, d: on(x - L, d).c, [(X(-.004), EDGE), (X(W + .004), EDGE), (X(W + .004), FOOT - .004), (X(-.004), FOOT - .004)], [], 'desk', .10, flip=True)
e = .022; run(([(EDGE + e * sin(t), NEAR - e + e * cos(t)) for t in (0, pi / 6, pi / 3, pi / 2)] + [(EDGE + e, NEAR - .075), (EDGE + e - .010, NEAR - .086), (EDGE - .10, NEAR - .086)])[::-1], 'desk')
# Under it: a wall with doors, a pipe for the feet.
KNEE = .52; D.panel(lambda x, z: Vector((x, F - KNEE, z)), [(X(0), FLOOR), (X(W), FLOOR), (X(W), NEAR - .07), (X(0), NEAR - .07)], [], 'desk', .16)
for a, b in ((1.10, 1.58), (1.60, 2.02), (2.48, 2.94)): c = H.ahead(X((a + b) / 2), 2.32, F - KNEE); D.block(c, b - a, .58, .010, 'desk', .003, 1); D.block(c.sub((a - b) / 2 + .05, .12, .010), .020, .060, .010, 'knob', .003, 1)
for a, b in ((.03, 1.05), (2.06, 2.45)): D.rod((X(a), F - KNEE - .10, FLOOR + .13), (X(b), F - KNEE - .10, FLOOR + .13), .017, .017, 'gun', 12)
D.box((X(1.06), F - EDGE + .03, FLOOR), (X(1.09), F - KNEE, NEAR - .07), 'desk', .003, 1)

def grab(f, w):
    """A black grab handle, upright on a panel."""
    D.bent([f.p(0, -w / 2, 0), f.p(0, -w / 2, .026), f.p(0, w / 2, .026), f.p(0, w / 2, 0)], .0045, 'black', 8, .010)

def station(q, yaw, live):
    """A screen, 290 x 240, and right of it the panel with alerter and loudspeaker."""
    u = .137; f = front(q, u, .020, yaw); D.slab(f, rounded(.292, .242, .010, n=3), -.05, .012, 'screen_frame', .003); P.quad(f, .288, .238, 'print', 'FRAME', .0124)
    s = f.sub(-.0135, -.0005, .0128)
    if live: n = Part('Screen_1', s); n.quad(s, .222, .1665, 'dark')
    else: D.quad(s, .222, .1665, 'glass_off')
    for a, b, w, h in ((0, .0855, .230, .004), (0, -.0855, .230, .004), (-.1135, 0, .004, .175), (.1135, 0, .004, .175)): D.block(s.sub(a, b, -.001), w, h, .004, 'black', .0008, 1)
    grab(f.sub(-.153, 0, -.006), .11)

def alerter(q, yaw, live):
    f = front(q, .137, .014, yaw); D.slab(f, rounded(.108, .242, .005, n=2), -.05, .004, 'navy', .001); P.quad(f, .104, .238, 'print', 'ALERT', .0044)
    for a in (-1, 1):
        for b in (-1, 1): D.screw(f.sub(a * .048, b * .115, .0042), .0036, 40 * a + b * 20)
    for i, x in enumerate((-.032, 0, .032)):
        g = f.sub(x, .080, .0044)
        D.lathe(g, [(.0125, 0), (.0125, .004), (.0100, .0055), (.0098, .003)], 'steel', 22, False)
        q_ = Part('Lamp_alerter_%d' % (1 if i == 0 else 2), g) if live and i != 1 else D
        q_.lathe(g, [(.0098, .002), (.0098, .007), (.0080, .0095), (0, .0110)] if i != 1 else [(.0096, .002), (.0096, .0095), (.0085, .0105), (0, .0106)], 'off_amber' if i != 1 else 'teal', 20)
    D.lathe(f.sub(.028, -.094, .0044), [(.006, 0), (.006, .003), (0, .0034)], 'nickel', 14)

station(.225, 16, False); alerter(.440, 8, False)
station(.665, 0, True); alerter(.878, 0, True)
station(1.950, 0, False); alerter(2.163, 0, False)

# Three air gauges on a strong blue panel, then the wiper valves.
f = front(1.150, .137, .006); D.slab(f, rounded(.400, .242, .006, n=2), -.03, .004, 'blue', .0012)
for a in (-1, 1):
    for b in (-1, 1): D.screw(f.sub(a * .190, b * .112, .004), .0042, 30 * a + b * 40)
    grab(f.sub(a * .1965, 0, .004), .12)
P.quad(f.sub(0, -.088), .380, .040, 'print', 'GAUGES', .0044)
for q, red, white in ((-.122, 'mr', 'er'), (0, 'bc1', 'bc2'), (.122, 'fp', 'bp')):
    g = f.sub(q, .022, .004); D.lathe(g, [(.0585, 0), (.0585, .006), (.0560, .0080), (.0520, .0070), (.0505, .0020)], 'ring', 40, False); A.disc(g, .0500, 'dial', 'AIR', .0024, 48); G.lathe(g, [(.0505, .0076)], 'pane', 36)
    g = g.sub(0, 0, .0034); needle(Part('Needle_' + red, g), g, .038, 'needle_red', .013, .0036, .0046, 0, 136.5, .0008); g = g.sub(0, 0, .0010); needle(Part('Needle_' + white, g), g, .037, 'needle', .014, .0026, .0042, 0, 133.5, .0008)
f = front(1.425, .170, .004); D.slab(f, rounded(.118, .110, .005, n=2), -.03, .004, 'navy', .001); P.quad(f.sub(0, .032), .100, .030, 'print', 'WIPE', .0044)
for i, x in enumerate((-.026, .026)):
    g = f.sub(x, -.018, .004); q = Part('Handle_wiper', g) if i == 0 else D; q.lathe(g, [(.0190, 0), (.0190, .004), (.0165, .006), (.0175, .008), (.0175, .026), (.0160, .029), (0, .0295)], 'alu', 24); q.block(g.sub(0, .009, .0292), .0022, .012, .0012, 'dark', 0, 1)
f = front(1.640, .137, .004); D.slab(f, rounded(.250, .242, .005, n=2), -.03, .004, 'desk', .001)
for a in (-1, 1):
    for b in (-1, 1): D.screw(f.sub(a * .115, b * .112, .004), .0040, 20 * a + b * 40)
D.lathe(f.sub(0, .03, .004), [(.034, 0), (.034, .004), (.030, .006), (.026, .003), (0, .003)], 'gun', 28)
# At the assistant's right: breakers, a red rocker, a turning switch.
f = front(2.400, .137, .004); D.slab(f, rounded(.310, .242, .005, n=2), -.03, .004, 'navy', .001); P.quad(f.sub(0, .070), .290, .060, 'print', 'BREAK', .0044); f = f.sub(0, 0, .004)
for i in range(4): g = f.sub(-.096 + .038 * i, .050); D.block(g, .030, .046, .020, 'black', .002, 1); D.block(g.sub(0, .006, .018), .011, .016, .014, 'gun', .002, 1)
g = f.sub(.092, .046); D.block(g, .034, .040, .006, 'black', .002, 1); D.block(g.sub(0, 0, .004), .024, .030, .010, 'b_red', .003, 1)
g = f.sub(.0, -.050); D.lathe(g, [(.030, 0), (.030, .005), (.024, .007), (.022, .020)], 'knob', 26); D.block(g.sub(0, 0, .012).sub(turn=-38), .014, .064, .018, 'knob', .004, 2)
for x in (-.085, .085): D.lathe(f.sub(x, -.050), [(.014, 0), (.014, .010), (.010, .012), (0, .012)], 'black', 18)
f = front(2.780, .137, .004); D.slab(f, rounded(.400, .242, .005, n=2), -.03, .004, 'desk', .001); D.lathe(f.sub(-.17, 0, .004), [(.007, 0), (.007, .004), (0, .0045)], 'nickel', 14)

# On the top: drum on a blue plate, three buttons on a plate that slants away, papers, the brake unit, a selector on a blue plate.
g = on(.150, .610); D.slab(g, rounded(.240, .350, .006, n=2), 0, .003, 'navy', .001); gm.drum(D, P, part, on(.135, .610).sub(0, 0, .003))
f = on(.335, .640, -14); D.slab(f, rounded(.092, .300, .006, n=2), 0, .005, 'navy', .0012); f = f.sub(0, 0, .005)
for a in (-1, 1): D.screw(f.sub(.030, a * .140), .0040, 40 * a)
def mushroom(q, g, col): q.lathe(g, [(.0120, .006), (.0120, .016), (.0225, .019), (.0235, .024), (.0200, .031), (.0100, .0345), (0, .035)], col, 28)
for v, col in ((-.090, 'b_blue'), (.090, 'b_amber')): g = f.sub(0, v); D.lathe(g, [(.0190, 0), (.0190, .006), (.0150, .008), (.0125, .008)], 'steel', 26, False); mushroom(Part('Button_horn', g) if v < 0 else D, g, col)
g = f.sub(0, .002); D.block(g, .040, .040, .008, 'black', .002, 1); D.block(g.sub(0, 0, .006), .031, .031, .010, 'b_blue', .003, 2)
g = on(.545, .650, -4); D.block(g, .205, .275, .004, 'panel', .001, 1); P.quad(g.sub(0, -.004), .200, .270, 'print', 'PAPER', .0065, 4); D.quad(g.sub(.003, -.002), .200, .270, 'paper', None, .0055)
c = g.sub(0, .118, .006); D.block(c, .120, .034, .004, 'steel', .002, 1); D.rod(c.p(-.045, .012, .008), c.p(.045, .012, .008), .0055, .0055, 'nickel', 12); D.slab(Frame(c.p(0, .006, .012), c.r, c.u * .8 + c.n * .6), rounded(.030, .062, .014), 0, .005, 'steel', .002)
gm.brakes(D, P, part, on(.905, .635), 'alu', 'knob')
c = on(.905, .472); D.block(c, .160, .052, .040, 'black', .004, 1); g = Frame(c.p(0, -.026, .022), c.r, c.n); P.quad(g, .074, .020, 'print', 'CCB', .0006)
f = on(1.170, .640); D.slab(f, rounded(.180, .250, .006, n=2), 0, .004, 'blue', .001); f = f.sub(0, 0, .004)
for a in (-1, 1):
    for b in (-1, 1): D.screw(f.sub(a * .078, b * .112), .0042, 30 * a + b * 40)
D.lathe(f, [(.040, 0), (.040, .006), (.030, .010), (.028, .030), (.022, .034)], 'knob', 30); D.bent([f.p(0, 0, .022), f.p(.02, -.03, .036), f.p(.055, -.085, .040)], .0095, 'knob', 12, .02); D.lathe(Frame(f.p(.050, -.078, .0395), f.n, Vector(f.r * .84 + f.u * .54)), [(.0095, 0), (.014, .006), (.014, .034), (.008, .042), (0, .043)], 'knob', 18)
g = on(2.02, .640, 3); D.block(g, .205, .275, .004, 'panel', .001, 1); D.quad(g.sub(.003, -.002), .200, .270, 'paper', None, .0055)
for q, col in ((2.36, 'b_blue'), (2.44, 'b_amber')): g = on(q, .600); D.lathe(g, [(.0190, 0), (.0190, .006), (.0150, .008), (.0125, .008)], 'steel', 20, False); mushroom(D, g, col)

# --- the room's things -----------------------------------------------------------------------
for x, r_ in ((-.040, .009), (.040, .009)): room.tube([H.slope(x, z).p(0, 0, .014) for z in (3.05, 3.40)] + [H.slope(x, z).p(0, 0, .014) for z in (3.70, 3.93)], r_, 'trim', 8)
c = H.slope(0, 3.52); D.block(c, .100, .110, .055, 'black', .006, 2); g = c.sub(0, .004, .055); D.lathe(g, [(.0380, 0), (.0380, .005), (.0350, .007), (.0330, .002)], 'ring', 34, False); A.disc(g, .0325, 'dial', 'FP', .0022, 40); g = g.sub(0, 0, .0036); needle(Part('Needle_feed', g), g, .024, 'needle', .008, .0024, .0034, 0, 135, .0006)
gm.fan(room, H.slope(.0, 3.80).p(0, 0, .16), (-.75, F - 1.05, 3.25), H.slope(0, 3.80).p(0, 0, .02))
gm.ceiling_lamp(room, (H.crown + B) / 2 + .20, H)
gm.aid_box(room, H.behind(1.10, 3.05)); gm.extinguisher(room, 1.36, B + .13)
for s in (-1, 1): gm.door(room, H, s)
# The wall behind: a shallow cupboard with doors, an engine control panel, notices.
DEEP = .10; Y = B + DEEP; HALF = .905; top = lambda x: H.roof_at(x) - .012
line = [(-HALF, FLOOR), (HALF, FLOOR), (HALF, top(HALF)), (.45, top(.45)), (0, top(0)), (-.45, top(.45)), (-HALF, top(HALF))]
room.panel(lambda x, z: Vector((x, Y, z)), line, [], 'cupboard', .15, flip=True)
for a, b in zip(line, line[1:] + line[:1]): room.add([(a[0], B, a[1]), (b[0], B, b[1]), (b[0], Y, b[1]), (a[0], Y, a[1])], [(3, 2, 1, 0)], 'cupboard')
for i, x in enumerate((.60, 0, -.60)): gm.leaf(room, H.behind(x, 3.50, Y), .585, .84, -1 if i == 0 else 1); gm.leaf(room, H.behind(x, 2.53, Y), .585, 1.00, 1 if i == 2 else -1)
face = lambda x, z: H.behind(x, z, Y + .0165)
c = face(-.60, 3.54); D.block(c, .300, .300, .014, 'navy', .004, 1); P.quad(c.sub(0, .080), .210, .110, 'print', 'PLATE', .0144)
g = c.sub(-.085, -.075, .014); D.block(g, .066, .066, .008, 'b_yellow', .003, 1); D.lathe(g.sub(0, 0, .008), [(.013, 0), (.013, .012), (.024, .015), (.024, .023), (.017, .028), (0, .029)], 'b_red', 24)
for x in (.0, .085): g = c.sub(x, -.075, .014); D.lathe(g, [(.024, 0), (.024, .005), (.020, .018)], 'knob', 22); D.block(g.sub(0, 0, .012).sub(turn=-30 + 300 * x), .012, .050, .018, 'knob', .003, 2)
prints = P; prints.quad(face(0, 3.42), .210, .150, 'print', 'NOTICE', .0008); prints.quad(face(.62, 3.60), .150, .250, 'print', 'CHART', .0008); prints.quad(face(.12, 2.60), .150, .250, 'print', 'CHART', .0008)

gm.seat(room, -.755, F - 1.30, 1); gm.seat(room, .72, F - 1.32, 1, 5)
gm.finish_up(KEY, S, SHEET_PNG, OUT, FAST)
if '--save' in args: bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, KEY + '_desk.blend'))
