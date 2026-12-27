"""The DEMU's working cab, desk and room: assets/models/cabs/demu_desk.glb, its one drawn sheet inside.

    blender --background --factory-startup --python tools/blender/build_cab_desk_demu.py [-- --fast --keep-sheet --save]

The driving cab of a 1600 HP diesel-electric power car: a cream desk with dark blue plates, two displays before the driver.
Original geometry and drawing by gj94, after the pictures and texts listed in docs/cabs/demu.md (looked at only; nothing was
copied from them). What it shares with the MEMU's cab is in cab_mu.py.

Frame: the driver's. X right, Y ahead, Z up, metres, rail top 0; in the game (x, y, z) = (X, Z, -Y). Only the front cab.
"""
import os, sys
from mathutils import Vector
from math import sin, cos, pi, radians
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_paint_kit as kit
import cab_mu as mu
from cab_paint_kit import Frame, Part, board, lying, rounded, needle, lin, paint, finish
S = mu.begin()
from cab_mu import *

OUT = os.path.join(ROOT, 'assets', 'models', 'cabs', 'demu_desk.glb')
finish('vinyl', .50); finish('tread', .42, .12, sheet=True)
paint('shell', '#d9d5c8'); paint('plate', '#1a2a4e'); paint('wall', '#d5d3ca'); paint('ceiling', '#dfddd5'); paint('door', '#93a19c'); paint('blue_door', '#3b7295')
paint('cupboard', '#d3d0c5'); paint('sunk', '#84919a'); paint('cushion', '#6f8592', 'vinyl'); paint('piping', '#3d4c57', 'vinyl'); paint('tread', '#d9dcdb', 'tread'); paint('foot', '#3a3f42')
paint('pis', '#7fc3d8'); paint('drum', '#bdb9aa'); paint('red', '#b3201a'); paint('slat', '#c9b991', 'matt'); paint('slat2', '#6f5539', 'matt'); paint('paper', '#e6e5de', 'matt'); paint('bezel', '#8d9290', 'plastic')
paint('l_green', '#0c2c14', 'plastic'); paint('orange', '#c9790f', 'plastic'); paint('clear', '#cfd8d8', 'paint')
NAVY, LIME, WHITE = lin('#16264a'), lin('#c3d463'), lin('#eceee8')


# --- the drawings (millimetres) --------------------------------------------------------
BUTTONS = [[('ENGINE START', 'c_green'), ('ENGINE STOP', 'c_red'), ('SPARE', 'c_blue')], [('FLASHER LIGHT', 'c_blue'), ('EP BRAKE|SUPPLY', 'c_blue'), ('HEAD CODE', 'c_blue')], [('P.B RELEASE', 'c_green'), ('P.B APPLY', 'c_red'), ('CAB FAN (D)', 'c_blue')]]
LEDS = [['', 'ENG. ON', 'TRACTION|CTL SW ON', 'EXC. ON', '', 'FAULT'], ['', '', 'ENGINE|ALARM', '', 'PRK.BRK.|APPLIED', 'FAULT']]       # '': not legible in the pictures

def framed(name, words, w, h, at, size=3.0):
    """A white plate with a blue line round it and blue words at the height `at`."""
    S.rect(name, w, h, 4.4, WHITE); S.edge(w - 1.6, h - 1.6, .5, BLUE, WHITE, 2.5); lines = words.split('|')
    for i, t in enumerate(lines): S.text(t, 0, at + (len(lines) - 1) * size * .7 - i * size * 1.4, size, BLUE, most=w - 5, bold=.03)

def draw():
    # (Tall ones first: the sheet is filled in rows.)
    S.rect('UNIT', 296, 224, 4.4, lin('#131415'))
    for i, t in enumerate(('L1', 'L2', 'L3')): S.disc(-137, 62 - 10.5 * i, 1.7, lin('#3a1512') if i == 1 else lin('#2a2f2d')); S.text(t, -129, 62 - 10.5 * i, 3.4, lin('#9aa09d'))
    # The brake handle's fan: bearings clockwise from straight ahead, seen from above.
    S.rect('BR', 236, 236, 4.0, NAVY); S.arc(0, 0, 63, 63.8, 146, 280, WHITE)
    for t, b in (('RELEASE', 275), ('EP', 230), ('LAP', 212), ('AUTO', 195), ('EMERGENCY', 150)):
        x, y = sin(radians(b)), cos(radians(b)); S.line(59 * x, 59 * y, 70 * x, 70 * y, 1.6, WHITE); S.text(t, 90 * x, 90 * y, 6.2, WHITE, turn=270 - b, most=36, bold=.03)
    pis()
    # Chequer plate: pairs of raised strokes, each pair across its neighbours.
    S.rect('TREAD', 360, 360, 2.3, lin('#a2a5a4')); up, down = lin('#d6d8d6'), lin('#6e7172')
    for j in range(12):
        for i in range(12):
            a = pi / 4 if (i + j) % 2 else -pi / 4; x, y = -165 + 30 * i, -165 + 30 * j
            for k in (-1, 0, 1):
                cx, cy = x - sin(a) * 6.5 * k, y + cos(a) * 6.5 * k; dx, dy = cos(a) * 11, sin(a) * 11
                S.line(cx - dx + .8, cy - dy - 1.1, cx + dx + .8, cy + dy - 1.1, 3.4, down); S.line(cx - dx, cy - dy, cx + dx, cy + dy, 2.4, up)
    # The black plate of the master controller; the throttle's slot has its middle at x = 90.
    S.rect('MC', 330, 172, 4.4, lin('#17191a')); w = lin('#c9cbc4')
    S.text('MASTER CONTROLLER', 0, 76, 5.4, w); S.text('LOCK', -34, -48, 4.8, w); S.text('UNLOCK', 8, -30, 4.8, w); S.text('THROTTLE', 56, 0, 4.8, w, turn=90)
    for i in range(9): y = 42 - 10.5 * i; S.line(66, y, 72 if i % 4 else 74, y, .9, w); S.text(str(i), 62.6, y, 4.2 if i % 4 == 0 else 3.2, w)
    air_dial('MRBP', 14, 'MR-BP', (), 5, LIME); air_dial('BC', 5, 'B.C.', (), 10, lin('#a5d4a2')); air_dial('PB', 10, 'P.B.', (), 5, lin('#d8f5d8'), lin('#0d6a33'), .72)
    # Speed indicator: 0 to 160 over 248 degrees.
    S.rect('SPD', 92, 92, 6.0, lin('#111415')); S.arc(0, 0, 31, 41, -127, 127, lin('#3c4546')); S.ticks(0, 0, 41, -124, 124, 32, 2, 0, (9.5, 5, 5.5), (1.2, .7, .7), WHITE)
    for i in range(17): a = radians(-124 + 15.5 * i); S.text(str(10 * i), 26 * sin(a), 26 * cos(a), 4.2, WHITE, bold=.03, wide=.74)
    S.text('km/h', 0, -26, 5.0, WHITE)
    # The strip of twelve lamps, all dark.
    S.rect('LEDS', 192, 68, 6.0, lin('#0d0f10')); S.text('12-LED INDICATION PANEL', 0, 27, 4.0, w)
    for j, row in enumerate(LEDS):
        for i, t in enumerate(row):
            x, y = -70 + 28 * i, 11 - 22 * j; S.box(x, y, 24, 14, lin('#161a19'), 1); c = lin('#5a2a26') if j and i > 1 else lin('#3b5138')
            for k, q in enumerate(t.split('|')): S.text(q, x, y + (2.6 if '|' in t else 0) - 5.2 * k, 3.0, c, most=22)
    for row in BUTTONS:
        for t, c in row: framed('b_' + t, t, 41, 46, -17.0, 2.9)
    framed('b_GL', 'GAUGE LIGHT', 37, 46, -18.5, 3.0); framed('b_LED', 'LED TEST', 32, 36, -13, 3.2); framed('b_AMB', '', 24, 24, 0)
    # Wiper switch, isolation switch, the plates whose names nobody could read.
    S.rect('WIP', 136, 66, 4.4, WHITE); S.edge(134, 64, .5, BLUE, WHITE, 3); S.text('WIPER CONTROL', 57, 0, 3.6, BLUE, turn=-90, bold=.03, most=58); S.text('SWITCH', 51.5, 0, 3.6, BLUE, turn=-90, bold=.03)
    for t, b in (('P', 305), ('O', 270), ('W', 235)): x, y = sin(radians(b)), cos(radians(b)); S.line(-14 + 21 * x, 21 * y, -14 + 31 * x, 31 * y, .7, BLUE); S.text(t, -14 + 36.5 * x, 36.5 * y, 5.0, BLUE)
    S.arc(33, 0, 11, 12.6, -120, 120, BLUE)
    S.rect('ISO', 104, 92, 4.4, ALU); S.edge(102, 90, .5, BLUE, ALU, 3); S.text('ISOLATION SWITCH', 6, -37, 4.4, BLUE, bold=.03)
    for t, x, y in (('IS', -40, 22), ('IDLE', -2, 37), ('RUN', 38, 26)): S.text(t, x, y, 4.4, BLUE)
    for n, t, w_, h in [('p_mrbp', 'MR - BP GAUGE', 50, 14), ('p_buz', 'BUZZER', 48, 13), ('p_pbg', 'PARKING|BRAKE GAUGE', 50, 15), ('p_pis', 'PIS DISPLAY', 54, 12), ('p_bc', 'BC GAUGE', 44, 12), ('p_spd', 'SPEED INDICATOR', 52, 14), ('p_mic', 'PIS-MIC', 56, 11), ('p_bp', 'BP GAUGE', 50, 13)]:
        framed(n, t, w_, h, 0, 3.8 if '|' in t else 4.4)
    S.rect('PAPER', 148, 205, 2.4, lin('#e3e2da')); g = lin('#9a9c98')
    for i in range(20): S.line(-66, 84 - 9 * i, 66, 84 - 9 * i, .5, g)
    for x in (-66, -38, 6, 34, 66): S.line(x, 84, x, -87, .5, g)
    S.box(0, 93, 90, 6, g)
    # Rear wall: strips of the breakers, the battery switch.
    for n, words in (('CB0', ('APC CB (6A)', 'SPARE (6A)', 'SPARE (80A)', 'CERF1 CB (6A)', 'CRRL CB (6A)')), ('CB1', ('LS2 CB (6A)', 'SPARE (32A)', 'SPARE (16A)', 'CERF2 CB (6A)', 'ERL CB (6A)'))):
        S.rect(n, 420, 34, 2.4, INK); S.edge(416, 30, 1.0, WORN, INK, 4); S.text('CAB-ENGINE-RADIATOR ROOM CB', 0, 7, 8.0, WORN, bold=.03)
        for i, t in enumerate(words): S.text(t, -164 + 82 * i, -7, 6.4, WORN, most=76, bold=.03)
    S.rect('BIS', 118, 130, 3.6, INK); S.text('BIS 110 HANDLE', 0, 56, 9.0, WORN, bold=.03); S.text('ON', 0, 43, 6.0, WORN); S.box(0, -13, 104, 96, lin('#dcdeda'), 2); S.text('ON', 12, 27, 6.0, INK); S.text('OFF', -42, -13, 5.0, INK)
    S.rect('MFS', 34, 74, 3.6, YELLOW)
    for i, t in enumerate(('MEMORY', 'FREEZE', '', 'BREAK', 'THIS', 'GLASS TO', 'OPERATE')): S.text(t, 0, 28 - 8.6 * i, 5.0, INK, most=30, bold=.03)
    S.rect('EST', 96, 24, 3.6, YELLOW); S.text('EMERGENCY STOP', 0, 0, 8.4, RED, most=88, bold=.04)

def pis():
    """The passenger information unit: a light blue front, a darker band, a text window, white keys and dark keys."""
    blue_, band, key = lin('#7fc3d8'), lin('#2f7fae'), lin('#e4e8e6'); S.rect('PIS', 166, 204, 4.4, blue_); S.box(0, 52, 166, 40, band); S.edge(82, 28, 2, INK, lin('#66705f'), 1, 0, 52)
    S.edge(112, 98, 1.0, band, blue_, 3, 0, -34)
    for i, t in enumerate(('1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#')): x, y = -17 + 17 * (i % 3), 4 - 12.5 * (i // 3); S.box(x, y, 14.5, 10, key, 1.5); S.text(t, x, y, 5.4, INK)
    for j in range(2):
        for i in range(4): x, y = -25.5 + 17 * i, -51 - 14 * j; S.box(x, y, 15, 11, key, 1.5); S.box(x, y, 7 if j else 9, 2.2, band)
    for s in (-1, 1):
        for k in range(2): S.disc(s * 44, 2 - 10 * k, 1.5, lin('#24404a'))
draw()
SHEET_PNG = picture('demu_sheet.png')


# --- the room --------------------------------------------------------------------------
FRONT = [(1.30, 10.613), (1.60, 10.621), (2.20, 10.620), (3.08, 10.464), (3.10, 10.457), (3.20, 10.417), (3.40, 10.320)]
room, desk, prints, faces, glass = mu.parts(FRONT)
lining()
room.panel(lambda x, z: Vector((x, BACK, z)), whole, [], 'wall', .12, flip=True)
def tread(fr, nx, ny, w=.36):
    """Chequer plate, laid in squares about the frame's middle."""
    for i in range(nx):
        for j in range(ny): room.quad(fr.sub((i - (nx - 1) / 2) * w, (j - (ny - 1) / 2) * w), w, w, 'tread', 'TREAD', 0, 3)
tread(lying(0, BACK + .690, FLOOR), 9, 4, .3455)

# Rear wall: the engine room's door with its louvre and a bow handle, cream cupboards with sunk grey plates.
E_ = behind(0, BACK, FLOOR + .965); leaf(E_, .66, 1.90, fields=(1,)); louvres(E_.sub(0, -.48, .010), .46, .62, 14, 'door')
room.bent([E_.p(-.20, -.02, .010), E_.p(-.20, -.02, .055), E_.p(.10, -.02, .055), E_.p(.10, -.02, .010)], .0085, 'steel', 12)
for s in (-1, 1): leaf(sideways(s, 9.245, FLOOR + .900), .53, 1.78, 'blue_door')
DEEP = .075
for s in (-1, 1):
    room.box((s * .98 - .50, BACK - .002, FLOOR + .02), (s * .98 + .50, BACK + DEEP, 2.88), 'cupboard', .006)
    for k, x in enumerate((-.25, .25)): c = behind(s * .98 + x, BACK + DEEP, 1.60); room.block(c, .485, .62, .008, 'cupboard', .003); latch(c.sub(.20 if k else -.20, .10, .008)); latch(c.sub(.20 if k else -.20, -.20, .008))
def sunk(x, z, w, h):
    """A grey plate in a frame, a screw in each corner. Returns its middle."""
    c = behind(x, BACK + DEEP, z); room.block(c, w, h, .004, 'sunk', .001, 1)
    for x_, y, a, b in ((-w / 2, 0, .022, h + .022), (w / 2, 0, .022, h + .022), (0, h / 2, w, .022), (0, -h / 2, w, .022)): room.block(c.sub(x_, y), a, b, .016, 'cupboard', .003, 1)
    for a in (-1, 1):
        for b in (-1, 1): room.hexagon(c.sub(a * (w / 2 - .028), b * (h / 2 - .028), .004), .0065, .005)
    return c.sub(0, 0, .004)
for x, z, ids in ((.98, 2.60, ('CB0', 'CB1')), (.98, 2.18, ('CB1', 'CB0')), (-.98, 2.18, ('CB0', 'CB1'))):
    c = sunk(x, z, .56, .36)
    for k, y in enumerate((.105, -.105)): prints.quad(c.sub(0, y, .001), .42, .034, 'print', ids[k], 0, 6)
    room.block(c, .47, .012, .008, 'alu', .001, 1)
    for i in range(13):
        q = c.sub(-.216 + .036 * i, 0, .006); room.block(q, .0345, .104, .030, 'ivory', 0); room.block(q.sub(0, .036, .030), .0345, .006, .0004, 'red', 0); room.block(q.sub(0, 0, .030), .0345, .040, .006, 'ivory', 0)
        room.block(q.sub(0, .010 if (i * 5) % 7 else -.010, .034), .026, .013, .016, 'knob', .002, 1)
c = sunk(-.98, 2.60, .56, .36)
prints.slab(c.sub(-.150, 0), rounded(.118, .130, .003, n=1), 0, .003, 'black', .0004, 'print', 'BIS'); g = c.sub(-.150, -.013, .003)
room.lathe(g, [(.036, 0), (.036, .012), (.030, .020), (0, .020)], 'knob', 32); room.block(g.sub(0, -.018, .018), .024, .100, .028, 'knob', .004); room.block(g.sub(0, .004, .046), .010, .034, .001, 'ivory', 0, 1)
prints.quad(c.sub(-.030, .010, .002), .034, .074, 'print', 'MFS', 0, 4); prints.quad(c.sub(.110, .120, .001), .096, .024, 'print', 'EST', 0, 4)
g = c.sub(.110, .040); room.lathe(g, [(.030, 0), (.030, .010), (.018, .012), (.018, .024)], 'yellow', 28, False); room.lathe(g, [(.018, .022), (.034, .026), (.036, .034), (.030, .044), (0, .046)], 'red', 32)
g = c.sub(.110, -.080); room.block(g, .074, .074, .010, 'ivory', .003); room.lathe(g, [(.030, .010), (.030, .030), (.026, .034), (0, .034)], 'ivory', 8)


# --- the instrument wall and the desk top ----------------------------------------------
# In plan a shallow bow about the driver; past the speed indicator it turns away, then faces the assistant.
BOW = [('air', 26, .500), ('left', 8, .375), ('right', -4, .375), ('pis', -9, .245), ('leds', -14, .255), ('speed', -18, .250), ('bare', 14, .360), ('g_left', 2, .360), ('g_right', -20, .500)]
F = {}; x, y = -END, 9.974
for n, yaw, w in BOW: a = radians(yaw); F[n] = board((x + w / 2 * cos(a), y + w / 2 * sin(a), MID), a, TILT); x += w * cos(a); y += w * sin(a)
def near(x): return 9.775 - .10 * (((x * x + .02) ** .5 - .72) / .72) ** 2       # the desk's front edge, bent round each seat
wall_and_desk(Wall(F, [n for n, *_ in BOW], [6, 5, 5, 4, 4, 4, 4, 4, 6]), near)

# Below the desk: cupboards with blue fields left, in the middle and right, an open place for each pair of feet.
for lo, hi, leaves in ((-1.545, -1.13, 1), (-.28, .36, 2), (1.06, 1.545, 1)):
    room.box((lo, 9.86, FLOOR), (hi, 10.42, DESK_Z - .055), 'shell', .006); room.box((lo + .01, 9.875, FLOOR - .001), (hi - .01, 10.40, FLOOR + .07), 'rubber', .002)
    for i in range(leaves):
        w = (hi - lo - .02) / leaves; c = ahead(lo + .01 + w * (i + .5), 9.86, FLOOR + .345); room.block(c, w - .010, .50, .009, 'shell', .003); room.slab(c, rounded(w - .075, .43, .030), .008, .0105, 'plate', .001)
        for k in (.19, -.19): latch(c.sub((w / 2 - .022) * (-1 if i else 1), k, .009))
room.panel(lambda x, z: Vector((x, 10.36, z)), [(-1.14, FLOOR), (1.07, FLOOR), (1.07, DESK_Z - .05), (-1.14, DESK_Z - .05)], [], 'shell', .15)
for x_, w in ((-.705, .84), (.71, .69)):
    g = Frame((x_, 10.16, FLOOR + .085), (1, 0, 0), (0, .88, .36)); room.block(g, w, .36, .008, 'foot', .002, 1); tread(g.sub(0, 0, .0085), 2, 1, .345 if w < .7 else .36)

def square(f, x, y, colour, frame=None, dy=.006, size=.0205, name=None):
    """A square button in a grey surround, on its lettered plate when it has one."""
    g = f.sub(x, y)
    if frame: w, h = S.rects[frame][4] * .001, S.rects[frame][5] * .001; prints.slab(g, rounded(w, h, .003, n=2), 0, .0012, 'ivory', .0003, 'print', frame); g = g.sub(0, dy, .0012)
    desk.block(g, size * 1.42, size * 1.42, .0095, 'bezel', .0030, 1); desk.block(g.sub(0, 0, .0085), size, size, .0050, colour, .0012, 1); return g

# 1. The air gauges.
f = blue(F['air'], .290, .244, .060, -.006)
g = gauge(f.sub(-.055, .016), 'MRBP'); air_needle('Needle_bp', g, .036); air_needle('Needle_mr', g, .041, .0022); label(f, 'p_mrbp', -.052, -.086)
g = gauge(f.sub(.077, .040), 'PB', .72); air_needle('Needle_pb', g, .029); label(f, 'p_pbg', .070, -.026)
square(f, .015, .102, 'orange', 'b_AMB', 0, .0125); label(f, 'p_buz', .022, -.086)
for q in range(3):
    for i in range(max(1, 7 * q)): a = 2 * pi * i / max(1, 7 * q); desk.lathe(f.sub(.026 + .008 * q * cos(a), -.062 + .0065 * q * sin(a)), [(.0017, .0002)], 'dark', 6)
square(f, .112, -.074, 'c_blue', 'b_GL')

# 2, 3. The two displays, the same unit twice.
for n in ('left', 'right'):
    f = blue(F[n], .338, .256, 0, -.004); desk.block(f, .296, .224, .0150, 'black', .003, 2); prints.quad(f, .290, .218, 'print', 'UNIT', .0152, 10)
    for a in (-1, 1):
        for b in (-1, 1): desk.screw(f.sub(a * .137, b * .102, .0150), .0046, 40 * a + 25 * b)
    C_ = f.sub(.014, -.004)
    for x_, y_, w, h in ((0, .0825, .222, .005), (0, -.0825, .222, .005), (-.1085, 0, .005, .170), (.1085, 0, .005, .170)): desk.block(C_.sub(x_, y_, .0145), w, h, .0022, 'black', .0008, 1)
    q = Part('Screen_' + n, C_.sub(0, 0, .0157)); q.quad(q.frame, .2110, .1585, 'dark')

# 4. Passenger information.
f = blue(F['pis'], .205, .256, 0, -.004); prints.slab(f.sub(0, .010), rounded(.166, .204, .004, n=2), 0, .010, 'pis', .001, 'print', 'PIS'); g = f.sub(0, .010, .0100)
desk.block(g.sub(0, .052), .080, .027, .0008, 'dark', .0003, 1); desk.quad(g.sub(0, .052), .076, .023, 'casting', None, .0010)
for i in range(12): desk.block(g.sub(-.017 + .017 * (i % 3), .004 - .0125 * (i // 3), -.0010), .0148, .0103, .0009, 'ivory', 0)
desk.block(g.sub(.044, -.030), .010, .024, .004, 'knob', .001, 1); label(f, 'p_pis', 0, -.1085)

# 5. Twelve lamps, brake cylinder gauge.
f = blue(F['leds'], .224, .262, 0, -.004); prints.slab(f.sub(0, .091), rounded(.192, .068, .003, n=1), 0, .0025, 'black', .0004, 'print', 'LEDS')
for a in (-1, 1):
    for b in (-1, 1): desk.screw(f.sub(a * .091, .091 + b * .028, .0025), .0030, 50 * a + 20 * b)
g = gauge(f.sub(-.024, -.030), 'BC'); air_needle('Needle_bc', g); square(f, .083, .032, 'orange', 'b_LED', .004, .0125); label(f, 'p_bc', .078, -.112)

# 6. Speed indicator.
f = blue(F['speed'], .205, .262, 0, -.004); g = f.sub(0, .022)
desk.lathe(g, [(.0600, 0), (.0600, .0045), (.0585, .0060), (.0470, .0060)], 'black', 40, False)
for t in (45, 135, 225, 315): desk.screw(g.sub(.0535 * cos(radians(t)), .0535 * sin(radians(t)), .0060), .0034, t)
desk.lathe(g, [(.0475, .0060), (.0475, .0130), (.0460, .0145), (.0435, .0145), (.0425, .0072)], 'black', 40, False); faces.disc(g, .0428, 'speed', 'SPD', .0072, 56); glass.lathe(g, [(.0428, .0130)], 'pane', 40)
q = Part('Needle_speed', g.sub(0, 0, .0090)); needle(q, q.frame, .0360, 'needle', .010, .0030, .0040, 0, 124, .0008); q.lathe(q.frame, [(.0095, .0012), (.0095, .0024), (0, .0026)], 'ink', 24); label(f, 'p_spd', 0, -.064)

# 7. The assistant's side: one gauge and a loudspeaker. Guessed; nothing of it moves.
f = blue(F['g_right'], .260, .230, -.020, -.006); g = gauge(f.sub(-.045, .010), 'BC'); air_needle('Needle_bc_guard', g); label(f, 'p_bc', -.045, -.090)
g = f.sub(.075, .020); desk.lathe(g, [(.036, 0), (.036, .004), (.033, .006), (0, .006)], 'black', 32)
for q in range(1, 4):
    for i in range(6 * q): a = 2 * pi * i / (6 * q); desk.lathe(g.sub(.0085 * q * cos(a), .0085 * q * sin(a)), [(.0018, .0062)], 'grille', 5)
square(f, .075, -.060, 'c_red', None)

# --- on the desk ------------------------------------------------------------------------
def soft(points, r):
    """An outline with its corners rounded."""
    out = []; p = [Vector(q) for q in points]
    for a, k, b in zip(p[-1:] + p[:-1], p, p[1:] + p[:1]): u, v = k + (a - k).normalized() * r, k + (b - k).normalized() * r; out += [u.lerp(k, t).lerp(k.lerp(v, t), t) for t in (0, .25, .5, .75, 1)]
    return [(q.x, q.y) for q in out]
def plate_on_desk(f, loop, screws):
    desk.slab(f, loop, 0, .0030, 'plate', .0008)
    for i, (x, y) in enumerate(screws): desk.screw(f.sub(x, y, .0030), .0034, 40 * i)
    return f.sub(0, 0, .0030)

# Far left: the telephone's socket and a steel lever whose name nobody could read.
f = lying(-1.450, 9.806, DESK_Z); f = plate_on_desk(f, rounded(.140, .200, .016), [(a * .060, b * .090) for a in (-1, 1) for b in (-1, 1)])
PLUG = f.sub(-.026, .052); desk.lathe(PLUG, [(.019, 0), (.019, .004), (.014, .006), (.014, .020), (.011, .022), (.011, .046), (.006, .052), (.006, .060)], 'nickel', 20)
g = f.sub(.012, -.036); desk.slab(g, rounded(.090, .080, .006), 0, .0016, 'ivory', .0004); desk.lathe(g, [(.017, .0016), (.017, .012), (.013, .016), (.012, .034), (0, .036)], 'steel', 24); desk.rod(g.p(0, 0, .028), g.p(-.018, .040, .044), .0055, .0050, 'steel', 14); desk.lathe(Frame(g.p(-.018, .040, .044), g.r, (g.u * -.4 + g.n * .9)), [(.0085, -.004), (.0100, .004), (.0095, .034), (0, .038)], 'knob', 18)

# The brake handle over its blue fan, at rest in RELEASE: to the left and a little near.
B = lying(-1.130, 9.930, DESK_Z); fan_ = [(.114 * sin(radians(b)), .114 * cos(radians(b))) for b in range(292, 126, -9)] + [(.040 * sin(radians(b)), .040 * cos(radians(b))) for b in range(120, -70, -15)]
prints.slab(B, fan_, 0, .0030, 'plate', .0005, 'print', 'BR')
for b in (286, 252, 190, 134): desk.screw(B.sub(.105 * sin(radians(b)), .105 * cos(radians(b)), .0030), .0036, b)
brake_handle(B.sub(0, 0, .0030), 85)

# A form on the desk, the narrow strip: two buttons, a knob, a button; no name legible.
g = lying(-.970, 9.893, DESK_Z); prints.quad(g, .148, .205, 'print', 'PAPER', .0012, 4)
f = lying(-.868, 10.010, DESK_Z); desk.slab(f, rounded(.054, .196, .004), 0, .0060, 'alu', .0010); f = f.sub(0, 0, .0060)
for a in (-1, 1): desk.screw(f.sub(0, a * .092), .0028, 50 * a)
square(f, 0, .066, 'c_blue'); square(f, 0, .028, 'c_blue'); square(f, 0, -.062, 'c_green')
g = f.sub(0, -.018); desk.lathe(g, [(.0125, 0), (.0125, .003), (.0095, .004), (.0085, .017), (.0070, .019), (0, .019)], 'knob', 20); desk.quad(g.sub(0, .004), .0015, .008, 'ivory', None, .0193)

# Master controller: red reverser knob, key, throttle.
M = lying(-.665, 10.030, DESK_Z); M = plate_on_desk(M, rounded(.366, .212, .016), [(a * .174, b * .097) for a in (-1, 1) for b in (-1, 1)])
desk.slab(M, rounded(.334, .176, .006), 0, .0030, 'black', .0010); prints.slab(M, rounded(.330, .172, .005), .0026, .0034, 'black', .0003, 'print', 'MC'); M = M.sub(0, 0, .0034)
for a in (-1, 1):
    for b in (-1, 1): desk.screw(M.sub(a * .157, b * .078), .0040, 30 * a + 50 * b)
SX, PIV, REST, DRUM = .090, .024, -28.0, .054
for s in (-1, 1): desk.block(M.sub(SX + s * .0172, 0), .0014, .106, .0014, 'dark', 0)
q = Part('Handle_throttle', M.sub(SX, 0, -PIV)); m = q.frame; a = radians(REST); m = Frame(m.c, m.r, m.u * cos(a) + m.n * sin(a))      # idle: leaning away from the driver
q.lathe(Frame(m.p(-.0155, 0, 0), m.u, m.n), [(0, 0), (DRUM - .003, 0), (DRUM, .002), (DRUM, .029), (DRUM - .003, .031), (0, .031)], 'drum', 44)
q.lathe(m, [(.0115, DRUM - .003), (.0110, DRUM + .004), (.0085, DRUM + .007), (.0080, .150)], 'steel', 20)
q.lathe(Frame(m.p(-.0560, 0, .158), m.u, m.n), [(0, 0), (.0100, .0008), (.0135, .0050), (.0140, .0140)], 'steel', 28, False); q.lathe(Frame(m.p(.0560, 0, .158), m.u, -m.n), [(0, 0), (.0100, .0008), (.0135, .0050), (.0140, .0140)], 'steel', 28, False)
q.lathe(Frame(m.p(-.0425, 0, .158), m.u, m.n), [(.0138, 0), (.0152, .002), (.0160, .0425), (.0152, .083), (.0138, .085)], 'knob', 28, False); q.lathe(m.sub(0, 0, .134), [(.0080, 0), (.0118, .004), (.0122, .016)], 'knob', 20, False)
g = M.sub(-.093, .012); desk.lathe(g, [(.024, 0), (.024, .003), (.020, .005)], 'nickel', 32); desk.block(M.sub(-.093, .062), .040, .016, .0012, 'alu', .0005, 1)
q = Part('Handle_reverser', g.sub(0, 0, .005)); m = q.frame; q.lathe(m, [(.0190, 0), (.0200, .002), (.0195, .010), (.0170, .012), (0, .012)], 'red', 32)
q.prism([m.p(-.030, -.013, .008), m.p(.024, -.011, .008), m.p(.036, 0, .008), m.p(.024, .011, .008), m.p(-.030, .013, .008)], m.n * .026, 'red', .0030)
g = M.sub(-.034, -.024); desk.lathe(g, [(.0115, 0), (.0115, .004), (.0095, .006), (0, .006)], 'nickel', 24); k = g.sub(turn=-55); desk.block(k, .0024, .008, .012, 'steel', .0004, 1); desk.slab(Frame(k.p(-.0011, 0, .024), k.u, k.n), rounded(.022, .026, .008, n=3), 0, .0022, 'steel', .0004)

# Nine buttons, wiper switch, microphone, isolation switch.
f = lying(-.298, 9.985, DESK_Z, -7); f = plate_on_desk(f, rounded(.330, .238, .016), [(a * .156, b * .110) for a in (-1, 1) for b in (-1, 1)])
for j, row in enumerate(BUTTONS):
    for i, (t, c) in enumerate(row): g = square(f, -.128 + .0425 * i, .086 - .0475 * j, c, 'b_' + t)
g = f.sub(-.0855, -.069); prints.slab(g, rounded(.136, .066, .004, n=2), 0, .0014, 'ivory', .0003, 'print', 'WIP'); g = g.sub(-.014, 0, .0014)
desk.lathe(g, [(.0185, 0), (.0185, .003), (.0165, .004)], 'steel', 28); q = Part('Switch_wiper', g.sub(0, 0, .004)); m = q.frame
q.lathe(m, [(.0160, 0), (.0160, .020), (.0148, .022), (0, .022)], 'steel', 32); q.rod(m.p(-.010, 0, .014), m.p(-.056, 0, .020), .0030, .0026, 'steel', 12); q.ball(m.p(-.060, 0, .0205), .0085, 'knob', 18, 10)
g = f.sub(-.0525, -.069, .0014); q = Part('Switch_wiper_speed', g); m = q.frame.sub(turn=120); q.lathe(m, [(.0070, 0), (.0070, .010), (.0055, .012), (.0042, .024), (0, .025)], 'knob', 16); q.quad(m.sub(0, .0045), .0014, .0045, 'ivory', None, .0122)
g = f.sub(.052, .086); desk.lathe(g, [(.0180, 0), (.0180, .006), (.0140, .010), (.0110, .040), (.0080, .052)], 'knob', 24); label(f, 'p_mic', .096, .058)
neck = [g.p(0, 0, .045), g.p(.001, .002, .100), g.p(.004, .004, .150), g.p(.009, .002, .195), g.p(.013, -.006, .235)]; desk.tube(neck, .0052, 'rib', 10)
desk.lathe(Frame(neck[-1], g.r, (g.u * .9 + g.n * .3)), [(.0060, -.004), (.0115, .004), (.0130, .012), (.0130, .046), (.0110, .054), (0, .056)], 'rubber', 20)
g = f.sub(.096, -.012); prints.slab(g, rounded(.104, .092, .004, n=2), 0, .0018, 'alu', .0003, 'print', 'ISO'); g = g.sub(0, .004, .0018)
desk.lathe(g, [(.0150, 0), (.0150, .009), (.0135, .010)], 'red', 24, False); desk.lathe(g, [(.0125, .004), (.0125, .058), (.0145, .060), (.0145, .076), (.0125, .078), (.0060, .078), (.0060, .070), (0, .070)], 'steel', 24)
desk.rod(g.p(-.010, 0, .068), g.p(-.056, -.004, .072), .0045, .0040, 'steel', 14); desk.ball(g.p(-.062, -.005, .0725), .0115, 'knob', 20, 12)

# Right: a plate that narrows, on it a lever without a legible name (perhaps the horn) and a red button.
f = lying(.110, 9.940, DESK_Z); f = plate_on_desk(f, soft([(-.200, -.078), (.030, -.112), (.222, -.058), (.236, -.020), (-.200, .098)], .020), [(-.184, .078), (-.184, -.062), (.034, -.094), (.212, -.034)])
g = f.sub(-.090, .004, 0, -8); desk.slab(g, rounded(.108, .088, .006), 0, .0018, 'ivory', .0004); desk.lathe(g, [(.0240, .0018), (.0240, .010), (.0200, .018), (.0130, .026), (.0130, .034), (0, .036)], 'steel', 32)
desk.rod(g.p(.006, 0, .028), g.p(-.040, .010, .038), .0080, .0070, 'steel', 16); desk.ball(g.p(-.043, .0105, .0385), .0115, 'steel', 20, 12); square(f, .060, -.006, 'c_red', None, 0, .024)

# The telephone on the left wall, before the window, its cord to the plug.
g = sideways(-1, 10.335, 2.480, 1.552); desk.block(g, .055, .120, .016, 'knob', .005, 2)
h = g.sub(0, .010, .020); desk.block(h, .036, .165, .020, 'knob', .009, 2)
for s in (-1, 1): desk.lathe(Frame(h.p(0, s * .072, -.004), h.r, h.u), [(.026, 0), (.027, .004), (.026, .026), (.022, .030), (0, .030)], 'knob', 24)
way = [h.p(0, -.090, .012), Vector((-1.505, 10.300, 2.336)), Vector((-1.490, 10.150, 2.326)), Vector((-1.478, 10.020, 2.330)), Vector((-1.474, 9.950, 2.190)), PLUG.p(0, 0, .055)]; n = 300; line = []
way = [way[0] * 2 - way[1]] + way + [way[-1] + Vector((0, 0, -.1))]
for i in range(n + 1):      # over the shelf, round its lip and down
    t = i / n * (len(way) - 3); k = min(int(t), len(way) - 4); t -= k; a, b, c, d = way[k:k + 4]; p = (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t ** 3) * .5
    u = (c - b).normalized(); v = u.cross(Vector((1, 0, 0))).normalized(); w = 2 * pi * 30 * i / n; q = .0055 * min(1, i / 30, (n - i) / 30); line.append(p + Vector((1, 0, 0)) * q * cos(w) + v * q * sin(w))
desk.tube(line, .0019, 'rubber', 3)


# --- seats, ceiling, side windows --------------------------------------------------------
def vinyl_seat(x, y):
    """A thick cushion and one high back in blue-grey vinyl, on a round column with a square foot plate."""
    z = FLOOR; room.block(lying(x, y, z), .34, .34, .012, 'foot', .003, 1)
    for a in (-1, 1):
        for b in (-1, 1): room.hexagon(lying(x + a * .14, y + b * .14, z + .012), .009, .009)
    room.lathe(lying(x, y, z + .010), [(.095, 0), (.080, .020), (.050, .050), (.045, .20), (.060, .27), (.075, .335)], 'foot', 28); room.block(lying(x, y, z + .345), .32, .32, .030, 'foot', .006, 1)
    room.rod((x + .10, y + .02, z + .33), (x + .290, y - .10, z + .31), .007, .007, 'steel', 10); room.ball((x + .295, y - .105, z + .31), .015, 'knob', 14, 8)
    room.block(lying(x, y + .010, z + .372), .50, .47, .115, 'cushion', .045, 4); up = Vector((0, -.14, 1)); f = Frame((x, y - .205, z + .455), (-1, 0, 0), up)
    room.block(f.sub(0, .340, -.040), .48, .74, .115, 'cushion', .050, 5); room.block(f.sub(0, .330, -.050), .42, .66, .020, 'cushion', .008, 2)
    edge = lambda w, h, r: [(a, b) for a, b in rounded(w, h, r, n=4)]
    for at in (-.0255, .0605): room.tube([f.p(a, .340 + b, at) for a, b in edge(.451, .711, .040)], .0045, 'piping', 6, closed=True)
    c = lying(x, y + .010, z + .474); room.tube([c.p(a, b, 0) for a, b in edge(.474, .444, .036)], .0045, 'piping', 6, closed=True)
vinyl_seat(-.70, 9.315); vinyl_seat(.70, 9.315)

down = lambda x, y, z=CEIL: Frame((x, y, z), (1, 0, 0), (0, -1, 0))
for s in (-1, 1):
    c = down(s * .80, 9.36); room.block(c, .34, .20, .030, 'wall', .008, 2); room.block(c.sub(0, 0, .030), .29, .15, .010, 'diffuser', .004, 2)      # a square lamp
c = down(0, 9.72); room.lathe(c, [(.052, 0), (.052, .010), (.044, .014), (.040, .034), (.024, .050), (0, .054)], 'clear', 28); room.lathe(c, [(.060, 0), (.060, .006), (.050, .008)], 'nickel', 28, False)      # a round glass lamp
for q in range(4):      # the loudspeaker's holes
    for i in range(max(1, 7 * q)): a = 2 * pi * i / max(1, 7 * q); room.lathe(down(-.30 + .030 * q * cos(a), 9.30 + .030 * q * sin(a)), [(.0040, .0008)], 'dark', 6)
f = fan(Vector((-.12, 9.10, 3.245)), (-.62, 9.44, 2.66), .150, 'knob'); room.tube([f.p(0, 0, -.060), Vector((-.10, 9.06, 3.33)), Vector((-.10, 9.06, CEIL))], .011, 'knob', 10); room.block(down(-.10, 9.06), .08, .08, .012, 'knob', .003, 1)
# The long box over the glass: lockers, and at its right end a small box with four lamps.
up = Vector((0, -.058, .315)).normalized(); mid = Vector((0, HEADER + .029, (HEAD + CEIL) / 2))
for x_ in (-.72, 0, .72):
    c = Frame(mid + Vector((x_, 0, 0)), (1, 0, 0), up); room.block(c.sub(0, -.004), .700, .262, .007, 'ceiling', .003)
    for a in (-1, 1): latch(c.sub(a * .30, -.095, .007)); room.rod(c.p(a * .24 - .03, .126, .008), c.p(a * .24 + .03, .126, .008), .006, .006, 'nickel', 10)
c = Frame(mid + Vector((1.225, 0, -.010)), (1, 0, 0), up); room.block(c, .150, .210, .090, 'box', .006, 2)
for i in range(4): g = c.sub(-.032 + .064 * (i % 2), .040 - .080 * (i // 2), .090); room.lathe(g, [(.014, 0), (.014, .006), (.010, .008)], 'nickel', 16, False); room.lathe(g, [(.0105, .004), (.009, .012), (0, .014)], 'l_red' if i % 2 else 'l_green', 16)
# The holder for papers on the pillar.
p, q_ = lining_front(0, 2.46), lining_front(0, 2.86); c = Frame((p + q_) / 2, (1, 0, 0), q_ - p); room.block(c, .175, .260, .004, 'clear', .001, 1); room.block(c.sub(0, -.010, .004), .148, .205, .001, 'paper', 0)
for x_, y_, w, h in ((-.0835, 0, .008, .260), (.0835, 0, .008, .260), (0, -.126, .160, .008)): room.block(c.sub(x_, y_, .004), w, h, .008, 'grille', .001, 1)

side_windows()
for s in (-1, 1):      # a slatted blind inside, half let down
    room.box((s * 1.545 - .012, PANE_Y - .30, 2.955), (s * 1.545 + .012, PANE_Y + .30, 2.990), 'clear', .003, 1)
    for i in range(7): room.block(Frame((s * 1.547, PANE_Y, 2.935 - .032 * i), (0, -s, 0), (-s * .25, 0, 1)), .575, .030, .003, 'slat2' if i in (2, 5) else 'slat', 0)
    room.box((s * 1.545 - .008, PANE_Y - .29, 2.705), (s * 1.545 + .008, PANE_Y + .29, 2.722), 'alu', .002, 1)
extinguisher(.435, BACK + .055, FLOOR + .10)

finish_cab('demudesk_', SHEET_PNG, OUT, 'demu_desk.blend')
