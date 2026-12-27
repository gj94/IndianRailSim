"""The MEMU's working cab, desk and room: assets/models/cabs/memu_desk.glb, its one drawn sheet inside.

    blender --background --factory-startup --python tools/blender/build_cab_desk_memu.py [-- --fast --keep-sheet --save]

The driving cab of a three-phase MEMU from ICF with the usual electronic desk, white to light grey with dark blue plates.
Original geometry and drawing by gj94, after the pictures and texts listed in docs/cabs/memu.md (looked at only; nothing was
copied from them). It stands inside the shell of the vehicle's own model (ir_memu_dmc) and leaves its window openings free.

Frame: the driver's. X right, Y ahead, Z up, metres, rail top 0; in the game (x, y, z) = (X, Z, -Y). Only the front cab.
"""
import os, sys
from mathutils import Vector
from math import sin, cos, pi, radians
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_paint_kit as kit
import cab_mu as mu
from cab_paint_kit import Frame, Part, board, lying, rounded, needle, lin
S = mu.begin()
from cab_mu import *

OUT = os.path.join(ROOT, 'assets', 'models', 'cabs', 'memu_desk.glb')


# --- the drawings (millimetres) --------------------------------------------------------
# Rows of buttons and switches: (name below, positions above, or the colour of a button, the node when it moves or lights).
LEFT = [
    [('CAB LIGHT', ('OFF', 'ON'), 'Switch_cab_light'), ('CAB FAN', ('OFF', 'ON')), ('CAB LIGHT|EMR', ('OFF', 'ON')), ('CAB LIGHT|SPOT', ('OFF', 'ON')), ('STEP LIGHT', ('OFF', 'ON'))],
    [('AUDIO|VISUAL', 'c_yellow'), ('FLASHER', 'c_yellow'), ('PB RELEASE', 'c_green'), ('PB APPLY', 'c_blue'), ('USB PORT', 'usb')],
    [('HL MAIN', ('OFF', 'BR', 'DIM'), 'Switch_headlight'), ('HL AUX.', ('OFF', 'BR', 'DIM')), ('WIPER|SELECTION', ('L', 'B', 'R')), ('WIPER SPEED|CONTROL', ('LOW', 'PARK', 'HIGH'), 'Switch_wiper_speed')],
    [('TEST', 'c_blue'), ('HEAD LIGHT|FAILURE', 'c_yellow'), ('SINGLE UNIT|OPERATION', 'c_yellow'), ('WASHER|PUMP', 'c_blue')],
    [('SB1', 'c_yellow'), ('SB2', 'c_red'), ('STBY', 'c_red'), ('WIPER', ('OFF', 'ON'), 'Switch_wiper')],
]
STOP = [[('PANTO', ('UP', 'DN')), ('ENS', 'c_yellow')], [('MC', ('ON', 'OFF')), ('CRUISE|CONTROL', 'c_yellow')], [('FAULT|RESET', 'c_red'), ('SPARE', 'c_blue')]]
LAMPS = [
    [('TCN|FAILURE', 'l_red'), ('EMR|BRAKE', 'l_red', 'Lamp_emr_brake'), ('EMR OFF', 'l_red')],
    [('MIN.1 BR|APPLIED', 'l_red', 'Lamp_brake'), ('AWS SER|BRAKE', 'l_amber'), ('AWS EMR|BRAKE', 'l_red')],
    [('NOT ALL|PANTO UP', 'l_amber'), ('NOT ALL|MC ON', 'l_amber'), ('MIN.1|AS FAILED', 'l_amber')],
    [('RDM', 'l_blue'), ('MIN.1|PANTO UP', 'l_blue', 'Lamp_panto'), ('MIN.1|MC ON', 'l_blue')],
]
GUARD = [
    [('STEP LIGHT', ('OFF', 'ON')), ('CAB LIGHT|SPOT', ('OFF', 'ON')), ('CAB LIGHT|EMR', ('OFF', 'ON')), ('CAB FAN', ('OFF', 'ON')), ('CAB LIGHT', ('OFF', 'ON'))],
    [('BLIND PLUG', 'c_black'), ('BLIND PLUG', 'c_black'), ('EMR LIGHT|OFF', 'c_red'), ('50% LIGHT|ON', 'c_blue'), ('100% LIGHT|ON', 'c_blue')],
    [('VENT ON|AUTO', 'c_blue'), ('VENT 100%|MAN ON', 'c_blue'), ('VENT 50%|MAN ON', 'c_blue'), ('FANS ON', 'c_blue')],
]

def draw():
    # (Tall ones first: the sheet is filled in rows.)
    recorder()
    # Glass front of the driver's display.
    S.rect('DDU', 285, 226, 4.4, lin('#0c0e10'))
    for i, t in enumerate(('L1', 'L2', 'L3')): S.text(t, -135, 34 - 24 * i, 4.0, lin('#9aa09d')); S.disc(-126, 34 - 24 * i, 1.9, lin('#3a1512') if i == 1 else lin('#2a2f2d'))
    # The black plate of the master controller and the reverser. The slot's middle is at x = 40.
    S.rect('TP', 156, 250, 4.4, lin('#17191a'))
    S.text('DRIVING', 9, 58, 6.0, WORN, turn=90); S.text('0', 14, 20, 8.5, WORN); S.text('BRAKING', 9, -24, 6.0, WORN, turn=90); S.text('EB', 14, -60, 7.5, WORN)
    for s in (-1, 1): S.poly([(40 + s * 20, 24), (40 + s * 20, 66), (40 + s * 26, 66)], WORN); S.poly([(40 + s * 20, 16), (40 + s * 20, -40), (40 + s * 26, -40)], WORN)
    for t, y in (('FWD', -4), ('0', -30), ('REV', -56)): S.text(t, -1, y, 5.8, WORN)
    S.text('ON', -58, 112, 5.4, WORN); S.text('RDM', -18, 112, 5.4, WORN)
    # The brake handle's fan: bearings clockwise from straight ahead, seen from above.
    S.rect('BR', 236, 236, 4.0, lin('#9a9d9c')); ink = lin('#1c1e20')
    S.arc(0, 0, 63, 63.8, 180, 318, ink)
    for t, b in (('RELEASE', 315), ('LAP', 248), ('AUTO', 232), ('EMERGENCY', 183)):
        x, y = sin(radians(b)), cos(radians(b)); S.line(59 * x, 59 * y, 70 * x, 70 * y, 1.6, ink); S.text(t, 90 * x, 90 * y, 6.2, ink, turn=270 - b, most=36, bold=.03)
    air_dial('MRBP', 14, 'MR-BP', (5, 6, 7), 5); air_dial('BC', 5, 'B.C', (), 10); air_dial('PB', 7, 'P.B.', (5.3,), 10); air_dial('BP', 7, 'B.P.', (), 10)
    for key, rows in (('L', LEFT), ('C', STOP), ('A', LAMPS), ('G', GUARD)):
        for i, row in enumerate(rows): strip('%s%d' % (key, i), row)
    for n, t, w in [('p_mrbp', 'MR - BP', 52), ('p_bc', 'BC', 52), ('p_pb', 'PARKING BRAKE', 64), ('p_mic', 'MICROPHONE', 56), ('p_horn', 'HORN', 40), ('p_tft', 'TFT DISPLAY', 56),
                    ('p_bp', 'BP GAUGE', 56), ('p_hoot', 'ELECTRONIC HOOTER', 84), ('p_hmm', 'HMM UNIT', 56), ('p_ebl', 'EMERGENCY BRAKE', 90), ('p_micsw', 'MICROPHONE SWITCH', 70), ('p_radio', 'TRAIN RADIO', 60)]: small_plate(n, t, w)
    small_plate('p_rec', 'SPEED RECORDER', 78, 8.6)
    S.rect('p_emr', 11, 40, 4.4, ALU); S.edge(10, 39, .4, BLUE, ALU, 1.2); S.text('EMR OFF', 0, 0, 5.0, BLUE, turn=90, bold=.03)
    # The top of the red button: white arrows round.
    S.rect('stopcap', 44, 44, 6, RED)
    for k in range(4):
        a = 90 * k + 12; S.arc(0, 0, 12.4, 15.2, a, a + 48, WORN); b = radians(a + 48); s, c = sin(b), cos(b)
        S.poly([(10.2 * s, 10.2 * c), (17.4 * s, 17.4 * c), (13.8 * s + 5.4 * c, 13.8 * c - 5.4 * s)], WORN)
    rear_wall()

DIAL_R, DIAL_UP = 66.0, 54.0
def recorder():
    """The speed recorder's door: dial, text window, type plate, lock, keys, the yellow strip."""
    S.rect('REC', 178, 278, 5.4, GREY); y0 = DIAL_UP
    S.disc(0, y0, DIAL_R + 3, lin('#1a1d1c')); S.disc(0, y0, DIAL_R, DIALWHITE)
    S.ticks(0, y0, DIAL_R - 2, -120, 120, 80, 5, 0, (9.0, 5, 4.6), (1.3, .8, .6), INK)
    for i in range(9): a = radians(-120 + 30 * i); S.text(str(i * 20), 47 * sin(a), y0 + 47 * cos(a), 8.0, INK, bold=.03)
    S.text('Km/h.', 0, y0 + 24, 6.0, INK)
    S.edge(48, 17, 1.6, INK, lin('#8d9b8c'), 1, 0, y0 - 31)
    for x, t in ((-74, 'OVER SPD'), (74, 'FAULT')): S.text(t, x, 132, 3.2, INK, most=22); S.disc(x, 125, 2.6, lin('#5a1512') if x < 0 else lin('#6a5212'))
    S.box(-28, -26, 96, 15, INK, 1); S.text('SPEED TIME DISTANCE RECORDER', -28, -23, 3.4, WORN, most=88); S.text('0 - 160 KMPH', -28, -29, 3.2, WORN)
    S.disc(52, -26, 7.5, lin('#b9bcb8')); S.box(52, -26, 1.6, 8, INK)
    S.edge(122, 78, 1.8, YELLOW, lin('#1e5f66'), 3, -26, -84)
    words = [['1', '2', '3', 'TRAIN|LOAD'], ['4', '5', '6', 'DISPLAY'], ['7', '8', '9', 'DRIVER|ID'], ['', '0', '', 'TRAIN|NUM']]
    for j, row in enumerate(words):
        for i, t in enumerate(row):
            w = 21 if i == 3 else 15; x, y = -76 + i * 18.5 + (3 if i == 3 else 0), -57 - 18 * j
            S.box(x, y, w, 13.5, INK, 2)
            for k, q in enumerate(t.split('|')): S.text(q, x, y + (2.4 if '|' in t else 0) - 5 * k, 3.1 if i == 3 else 7, YELLOW, most=w - 2, bold=.03)
    for y, t in ((-66, 'CANCEL'), (-102, 'ENTER')): S.box(21, y, 14, 32, INK, 2); S.text(t, 21, y, 4.2, YELLOW, turn=90, bold=.03)
    S.box(62, -84, 38, 78, YELLOW, 2)
    for i, t in enumerate(('MEMORY', 'FREEZE', '', 'BREAK THIS', 'GLASS TO', 'OPERATE')): S.text(t, 62, -54 - 6.2 * i, 4.4 if i < 2 else 3.4, INK, most=34, bold=.03)
    S.edge(24, 20, 1.0, INK, lin('#c9d2cd'), 2, 62, -108)

BREAKERS = [['SIGNAL BELL', 'HEAD LIGHT', 'DRIVER CAB LIGHTS', 'SPEED INDICATOR', 'TRAIN RADIO', 'TCMS DISPLAY'],
    ['TAIL LIGHT', 'FLASHER LIGHT', 'CAB FAN', 'WIPER', 'HOOTER', 'DESK LIGHT'], ['BRAKE CONTROL', 'PANTO CONTROL', 'CAB VENT', 'PA AMPLIFIER', 'STEP LIGHT', 'SPARE']]
SWITCHES = [['BASIC UNIT 1', 'BASIC UNIT 2', 'BASIC UNIT 3', 'BASIC UNIT 4', 'BASIC UNIT 5'], ['SPARE', 'CAB OCCUPY|SELECTOR', 'ICS|BY PASS', 'BRAKE APPLIED|LOOP', 'EMERGENCY|BRAKE LOOP'],
    ['PA ACSTL|SELECTION', 'START ALL|MAC.', 'BATTERY|SUPPLY', 'BATTERY|PROTECTION', 'DRIVER|AUTHENTICATION']]
def rear_wall():
    label, white = lin('#22346c'), lin('#e8eae6')
    for j, row in enumerate(BREAKERS):
        S.rect('B%d' % j, 420, 26, 2.4, label)
        for i, t in enumerate(row): S.text(t, -175 + 70 * i, 0, 6.4, white, most=64, bold=.03)
    for j, row in enumerate(SWITCHES):
        S.rect('W%d' % j, 420, 26, 2.4, label)
        for i, t in enumerate(row):
            for k, q in enumerate(t.split('|')): S.text(q, -164 + 82 * i, (5 if '|' in t else 0) - 10 * k, 6.0, white, most=74, bold=.03)

draw()
SHEET_PNG = picture('memu_sheet.png')


# --- the room ---------------------------------------------------------------------------
FRONT = [(1.30, 10.613), (1.60, 10.621), (2.10, 10.619), (3.00, 10.337), (3.05, 10.316), (3.20, 10.243), (3.40, 10.127)]
room, desk, prints, faces, glass = mu.parts(FRONT)
lining()
room.panel(lambda x, z: Vector((x, BACK, z)), whole, [], 'wall', .12, flip=True)
room.panel(lambda x, z: Vector((x, 8.893, z)), whole, [], 'wall', .30)
room.panel(lambda x, y: Vector((x, y, FLOOR)), [(-1.556, 8.89), (1.556, 8.89), (1.556, 10.30), (-1.556, 10.30)], [], 'floor', .12)
for i in range(20): room.box((-1.02, 9.10 + i * .034, FLOOR - .002), (1.02, 9.120 + i * .034, FLOOR + .004), 'rib', .0015, 1)      # ribbed mat
leaf(behind(0, BACK, FLOOR + .965), .66, 1.90); leaf(ahead(0, 8.893, FLOOR + .965), .66, 1.90)
for s in (-1, 1): leaf(sideways(s, 9.245, FLOOR + .900), .53, 1.78)

# Behind the driver the breakers behind glass, behind the guard the switches.
DEEP = .075
for s in (-1, 1):
    room.box((s * .98 - .50, BACK - .002, FLOOR + .02), (s * .98 + .50, BACK + DEEP, 2.88), 'cupboard', .006)
    for k, x in enumerate((-.25, .25)):
        c = behind(s * .98 + x, BACK + DEEP, 1.62); room.block(c, .485, .66, .008, 'cupboard', .003); louvres(c.sub(0, -.18, .008), .34, .20, 8); latch(c.sub(.20 if k else -.20, .10, .008))
c = behind(-.98, BACK + DEEP, 2.42)
room.block(c, .52, .72, .004, 'dark', .001, 1)
for x, y, w, h in ((-.265, 0, .03, .76), (.265, 0, .03, .76), (0, .365, .4998, .03), (0, -.365, .4998, .03)): room.block(c.sub(x, y), w, h, .040, 'cupboard', .003)
latch(c.sub(.265, 0, .040))
for j in range(3):
    y = .20 - .21 * j; prints.quad(c.sub(0, y + .062, .0055), .42, .026, 'print', 'B%d' % j, 0, 6); room.block(c.sub(0, y - .01), .44, .012, .006, 'alu', .001, 1)
    for i in range(12): q = c.sub(-.1925 + .035 * i, y - .008, .006); room.block(q, .0305, .070, .012, 'ivory', 0); room.block(q.sub(0, 0, .012), .009, .015, .009, 'knob' if (i * 7 + j) % 5 else 'c_blue', 0)
glass.quad(c, .50, .70, 'pane', None, .034)

c = behind(.98, BACK + DEEP, 2.42)
room.block(c, .52, .72, .006, 'cupboard', .003)
for j, row in enumerate(SWITCHES):
    y = .19 - .19 * j; prints.quad(c.sub(0, y - .045, .0075), .42, .026, 'print', 'W%d' % j, 0, 6)
    for i, t in enumerate(row):
        g = c.sub(-.164 + .082 * i, y, .006); desk.bezel(g, .0140, n=12)
        if t.startswith('START'): desk.cap(g, 'c_yellow', .0140, 12)
        else: rotary(desk, g, 45 if i % 2 else 0, n=12)


# --- the instrument wall and the desk top ----------------------------------------------
# In plan two shallow bows, one before each seat, meeting in a bare corner piece at the pillar.
BOW = [('switches', 34, .250), ('display', 14, .305), ('gauges', 0, .445), ('lamps', -10, .148), ('recorder', -32, .460)]
F = {}; chain = []
x, y = 0.0, 0.0; pts = [(0, 0)]
for n, yaw, w in BOW: x += w * cos(radians(yaw)); y += w * sin(radians(yaw)); pts.append((x, y))
ox, oy = -.050 - pts[-1][0], 10.245 - pts[2][1]
for (n, yaw, w), a, b in zip(BOW, pts, pts[1:]):
    m = Vector(((a[0] + b[0]) / 2 + ox, (a[1] + b[1]) / 2 + oy, MID)); F[n] = board(m, radians(yaw), TILT); F['g_' + n] = board((-m.x, m.y, m.z), radians(-yaw), TILT)
F['corner'] = board((0, pts[-1][1] + oy, MID), 0, TILT)
ORDER = [n for n, *_ in BOW] + ['corner'] + ['g_' + n for n, *_ in BOW[::-1]]
CELLS = [4, 5, 7, 3, 8, 2, 8, 3, 7, 5, 4]
def near(x): return 9.775 - .10 * ((abs(x) - .72) / .72) ** 2       # the desk's front edge
wall_and_desk(Wall(F, ORDER, CELLS), near)

# Below the desk: cupboards left, in the middle and right, an open place for each pair of feet.
for lo, hi, leaves in ((-1.545, -1.06, 1), (-.36, .36, 2), (1.06, 1.545, 1)):
    room.box((lo, 9.86, FLOOR), (hi, 10.42, DESK_Z - .055), 'shell', .006); room.box((lo + .01, 9.875, FLOOR - .001), (hi - .01, 10.40, FLOOR + .07), 'rubber', .002)
    for i in range(leaves):
        w = (hi - lo - .02) / leaves; c = ahead(lo + .01 + w * (i + .5), 9.86, FLOOR + .345); room.block(c, w - .010, .50, .009, 'shell', .003)
        for y in (.17, -.17): latch(c.sub((w / 2 - .045) * (-1 if i else 1), y, .009))
room.panel(lambda x, z: Vector((x, 10.36, z)), [(-1.07, FLOOR), (1.07, FLOOR), (1.07, DESK_Z - .05), (-1.07, DESK_Z - .05)], [], 'shell', .15)
for s in (-1, 1):
    g = Frame((s * .71, 10.16, FLOOR + .075), (1, 0, 0), (0, .88, .30)); room.block(g, .60, .34, .010, 'grille', .003)
    for i in range(9): room.block(g.sub(0, -.14 + .035 * i, .010), .56, .008, .003, 'rib', 0)
    if s < 0: room.block(g.sub(.17, .02, .022), .085, .13, .012, 'grille', .004); room.rod(g.p(.17, .07, .004), g.p(.17, .07, .024), .010, .010, 'steel', 12)

# 1. The switch panel at the left.
f = blue(F['switches'], .226, .262, 0, -.014)
for i, row in enumerate(LEFT): devices(f.sub(0, (2 - i) * ROW * .001), 'L%d' % i, row, ('HL MAIN', 'HL AUX.'))

# 2. The driver's display.
f = blue(F['display'], .298, .268, 0, -.012)
D = f.sub(0, .010); desk.block(D, .285, .226, .0175, 'glasskey' if 'glasskey' in kit.PALETTE else 'black', .003, 2)
prints.quad(D, .279, .220, 'print', 'DDU', .0177, 10)
for a in (-1, 1):
    for b in (-1, 1): desk.hexagon(D.sub(a * .1345, b * .1050, .0175), .0052, .0035)
C_ = D.sub(.006, .002)
for x, y, w, h in ((0, .0825, .222, .005), (0, -.0825, .222, .005), (-.1085, 0, .005, .170), (.1085, 0, .005, .170)): desk.block(C_.sub(x, y, .0170), w, h, .0022, 'black', .0008, 1)
q = Part('Screen_display', C_.sub(0, 0, .0182)); q.quad(q.frame, .2110, .1585, 'dark'); label(f, 'p_tft', 0, -.1195)

# 3. Stop button, pantograph and motor coach switches; the air gauges.
f = blue(F['gauges'], .094, .262, -.1735, -.014)
g = f.sub(-.008, .088); desk.lathe(g, [(.0315, 0), (.0315, .009), (.0290, .012), (.0220, .012)], 'yellow', 40, False); desk.lathe(g, [(.0125, .006), (.0125, .022)], 'knob', 24, False)
desk.lathe(g, [(.0125, .020), (.0215, .0215), (.0230, .0240), (.0230, .0300), (.0215, .0330)], 'red', 40, False); prints.disc(g, .0216, 'print', 'stopcap', .0330, 40)
label(f, 'p_emr', .0365, .088)
for i, row in enumerate(STOP): devices(f.sub(0, .024 - i * ROW * .001), 'C%d' % i, row, ('PANTO', 'MC'))
f = blue(F['gauges'], .336, .238, .0475, -.002)
g = gauge(f.sub(-.084, .014), 'MRBP'); air_needle('Needle_bp', g, .036); air_needle('Needle_mr', g, .041, .0022); label(f, 'p_mrbp', -.084, -.084)
g = gauge(f.sub(.084, .014), 'BC'); air_needle('Needle_bc', g); label(f, 'p_bc', .084, -.084)

# 4. The lamps.
f = blue(F['lamps'], .140, .216, 0, -.004)
for i, row in enumerate(LAMPS): devices(f.sub(0, (1.5 - i) * ROW * .001), 'A%d' % i, row)

# 5. Speed recorder, parking brake gauge, microphone, train radio.
f = blue(F['recorder'], .450, .318, 0, -.010, .016)
g = f.sub(-.119, .004); desk.block(g, .200, .294, .030, 'casting', .008, 3); K = g.sub(0, 0, .030)
prints.slab(K, rounded(.178, .272, .006, n=2), -.002, .0040, 'casting', .0010, 'print', 'REC')
for a in (-1, 1):
    for b in (-1, 1): desk.hexagon(K.sub(a * .0905, b * .1375), .0068, .0050)
for y in (-.09, .09): desk.rod(K.p(-.0905, y - .018, .003), K.p(-.0905, y + .018, .003), .0042, .0042, 'casting', 10)
dial = K.sub(0, DIAL_UP * .001, .0040); r = DIAL_R * .001
faces.disc(dial, r, 'speed', 'REC', .0004, 72, DIAL_UP * .001)
desk.lathe(dial, [(r + .0055, 0), (r + .0055, .0075), (r + .0040, .0090), (r + .0010, .0090), (r, .0002)], 'black', 56, False); glass.lathe(dial, [(r, .0072)], 'pane', 48)
q = Part('Needle_speed', dial.sub(0, 0, .0030)); needle(q, q.frame, .055, 'ink', .016, .0042, .0085, 0, 120, .0012)
q.lathe(q.frame.sub(turn=120).sub(0, -.0155), [(.0055, -.0002), (.0055, .0008), (0, .0009)], 'ink', 20)
desk.block(dial.sub(0, -.031), .052, .021, .0012, 'black', .0006, 1); desk.quad(dial.sub(0, -.031), .046, .015, 'casting', None, .0014)
label(K.sub(0, 0, .0040), 'p_rec', 0, .1318)
g = gauge(f.sub(.062, -.058), 'PB'); air_needle('Needle_pb', g); label(f, 'p_pb', .062, -.1435)
g = f.sub(.020, .068); desk.lathe(g, [(.0210, 0), (.0210, .008), (.0180, .012), (.0090, .014)], 'knob', 28)
neck = [g.p(0, 0, .012), g.p(0, .004, .035), g.p(-.004, .020, .062), g.p(-.012, .045, .080), g.p(-.022, .066, .098)]; desk.tube(neck, .0040, 'knob', 10)
desk.lathe(Frame(neck[-1], g.r, (g.u * -.7 + g.n * .5)), [(.0060, -.004), (.0105, .002), (.0112, .020), (.0095, .028), (0, .031)], 'rubber', 20); label(f, 'p_mic', .024, .036)
g = f.sub(.090, .076); desk.bezel(g, .0120); rotary(desk, g, 0); label(f, 'p_micsw', .096, .107)
g = f.sub(.180, .010); desk.block(g, .078, .250, .026, 'black', .005, 2); w = g.sub(0, .080, .026); desk.block(w, .062, .038, .0015, 'casting', .001, 1)
for j in range(5):
    for i in range(3): desk.block(g.sub(-.021 + .021 * i, .036 - .020 * j, .025), .0165, .0140, .0032, 'grille' if j else 'c_blue', .0014, 1)
for i in range(3): desk.block(g.sub(-.021 + .021 * i, -.088, .025), .0165, .030, .0035, 'grille', .0014, 1)
label(f, 'p_radio', .180, .1425)

# --- the guard's side: nothing of it moves
f = blue(F['g_switches'], .226, .262, 0, -.014)
for i, row in enumerate(GUARD): devices(f.sub(0, (2 - i) * ROW * .001), 'G%d' % i, row, n=12)
desk.slab(f.sub(0, -.075), rounded(.208, .088, .004), 0, .0016, 'alu', .0003)
f = blue(F['g_display'], .200, .268, 0, -.012)
for y in (.060, -.060):
    g = f.sub(0, y + .010); desk.block(g, .150, .098, .030, 'black', .004, 2); desk.lathe(g.sub(-.035, 0, .030), [(.032, 0), (.032, .003), (.028, .004), (0, .002)], 'knob', 32)
    for a in range(4): desk.lathe(g.sub(-.035, 0, .0325 + .0002 * a), [(.0045 + .0065 * a + .0012, 0), (.0045 + .0065 * a, .0009)], 'rubber', 28, False)
    desk.cap(g.sub(.045, .022, .026), 'c_red', .008); label(f, 'p_hoot', 0, y - .050)
f = blue(F['g_gauges'], .380, .262, 0, -.014)
g = gauge(f.sub(.090, .020), 'BP'); air_needle('Needle_bp_guard', g); label(f, 'p_bp', .090, -.080)
g = f.sub(-.090, .004); desk.block(g, .170, .220, .060, 'casting', .006, 2); desk.block(g.sub(0, .040, .060), .120, .070, .004, 'black', .002, 1)
for i in range(4): desk.lathe(g.sub(-.045 + .030 * i, -.055, .060), [(.008, 0), (.008, .010), (0, .011)], 'knob', 16)
f = blue(F['g_lamps'], .140, .216, 0, -.004); desk.block(f.sub(0, .016), .112, .130, .014, 'black', .004, 2); desk.block(f.sub(0, .050, .014), .086, .034, .0015, 'casting', .0008, 1)
for i in range(4): desk.block(f.sub(-.030 + .020 * i, .004, .013), .015, .013, .003, 'grille', .001, 1)
for i in range(2): desk.block(f.sub(-.020 + .040 * i, -.024, .013), .034, .013, .003, 'c_blue', .001, 1)
label(f, 'p_hmm', 0, -.074)
blue(F['g_recorder'], .300, .240, 0, 0, .016)

# --- on the desk ------------------------------------------------------------------------
# The driver's brake handle, bare steel, over its fan of marks: at rest in RELEASE, far left.
B = lying(-1.315, 9.840, DESK_Z); sector = [(.114 * sin(radians(b)), .114 * cos(radians(b))) for b in range(328, 166, -9)] + [(.040 * sin(radians(b)), .040 * cos(radians(b))) for b in range(160, -30, -15)]
desk.slab(B, [(1.09 * x + .004, 1.09 * y) for x, y in sector], 0, .010, 'plate', .002); prints.slab(B.sub(0, 0, .010), sector, 0, .0022, 'alu', .0005, 'print', 'BR')
for b in (322, 282, 200, 172): desk.screw(B.sub(.105 * sin(radians(b)), .105 * cos(radians(b)), .0122), .0036, b)
brake_handle(B.sub(0, 0, .012), 45)

# Horn.
g = lying(-.545, 9.835, DESK_Z); desk.slab(g, rounded(.080, .096, .010), 0, .0030, 'plate', .0008); label(g.sub(0, 0, .0030), 'p_horn', 0, -.035)
for a in (-1, 1): desk.screw(g.sub(a * .032, .040, .0030), .0034, 60 * a)
g = g.sub(0, .008, .0030); desk.lathe(g, [(.0225, 0), (.0225, .010), (.0205, .013), (.0150, .013)], 'casting', 36); q = Part('Button_horn', g)
q.lathe(g, [(.0130, .008), (.0130, .022), (.0215, .0235), (.0230, .0265), (.0230, .0310), (.0200, .0355), (.0120, .0385), (0, .0395)], 'yellow', 40)
# A paper clip.
g = lying(-.86, 9.905, DESK_Z, -8); desk.block(g, .055, .030, .003, 'steel', .001, 1); desk.rod(g.p(-.024, .006, .006), g.p(.024, .006, .006), .0045, .0045, 'nickel', 12); desk.block(Frame(g.p(0, -.004, .007), g.r, g.u * .97 - g.n * .15), .050, .040, .0016, 'steel', .0006, 1)

# Master controller and reverser on their black plate at the right hand.
P = lying(-.335, 9.885, DESK_Z); desk.slab(P, rounded(.156, .250, .008), 0, .0045, 'black', .0010); prints.slab(P, rounded(.153, .247, .007), .0040, .0050, 'black', .0003, 'print', 'TP')
P = P.sub(0, 0, .0050)
for a in (-1, 1):
    for b in (-1, 1): desk.screw(P.sub(a * .070, b * .117), .0040, 30 * a + 50 * b)
SX, ZERO, PIV = .040, .020, .085
desk.block(P.sub(SX, ZERO - .012), .0300, .152, .0012, 'dark', .0005, 1)
for s in (-1, 1): desk.block(P.sub(SX + s * .0155, ZERO - .012), .0016, .152, .0024, 'nickel', .0006, 1)
q = Part('Handle_master', P.sub(SX, ZERO, -PIV)); m = q.frame; R_ = PIV + .0100
arc = [radians(-52 + 4 * i) for i in range(27)]; q.add([m.p(x, R_ * sin(a), R_ * cos(a)) for a in arc for x in (-.0125, .0125)], [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(26)], 'knob', None, True)
for s in (-1, 1): q.add([m.p(s * .0125 + x, (R_ + .0012) * sin(a), (R_ + .0012) * cos(a)) for a in arc for x in (-.0012, .0012)], [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(26)], 'nickel', None, True)
q.lathe(m, [(.0125, R_ - .002), (.0115, R_ + .006), (.0072, R_ + .010), (.0070, PIV + .088)], 'steel', 24)
# The grip turns on the stem: the dead man's device, 25 degrees clockwise while the train runs.
q = Part('Handle_grip', m.sub(0, 0, PIV + .074)); q.under = 'Handle_master'
g = Frame(m.p(-.0625, 0, PIV + .095), m.u, m.n); q.lathe(g, [(0, 0), (.0085, .0008), (.0118, .004), (.0126, .012), (.0142, .045), (.0145, .0625), (.0142, .080), (.0126, .113), (.0118, .121), (.0085, .1242), (0, .125)], 'knob', 28)
q.lathe(m.sub(0, 0, PIV + .074), [(.0072, 0), (.0110, .004), (.0112, .016)], 'knob', 20, False)
g = P.sub(-.038, -.030); desk.lathe(g, [(.0215, 0), (.0215, .004), (.0195, .006)], 'nickel', 32); q = Part('Handle_reverser', g.sub(0, 0, .006)); m = q.frame
q.lathe(m, [(.0170, 0), (.0170, .010), (.0155, .012), (0, .012)], 'knob', 28); q.prism([m.p(-.017, -.011, .008), m.p(.026, -.004, .008), m.p(.026, .004, .008), m.p(-.017, .011, .008)], m.n * .021, 'knob', .0020); q.block(m.sub(.014, 0, .029), .018, .0018, .0005, 'ivory', 0, 1)
g = P.sub(-.038, .082); desk.block(g, .050, .044, .026, 'nickel', .003, 2); desk.block(g.sub(0, .003, .026), .046, .036, .0030, 'steel', .0010, 1); desk.rod(g.p(-.022, .021, .027), g.p(.022, .021, .027), .0036, .0036, 'nickel', 10)

# The guard's emergency brake lever and his horn stick.
g = lying(1.300, 9.850, DESK_Z); desk.slab(g, rounded(.130, .190, .012), 0, .034, 'plate', .004); label(g.sub(0, 0, .034), 'p_ebl', 0, -.082)
desk.block(g.sub(0, .016, .034), .018, .100, .001, 'dark', .0004, 1); desk.rod(g.p(0, .02, .030), g.p(0, .045, .125), .0070, .0065, 'ivory', 18); desk.rod(g.p(0, .045, .122), g.p(0, .062, .205), .0120, .0140, 'red', 24); desk.ball(g.p(0, .062, .206), .0142, 'red', 24, 10)
g = lying(1.455, 9.735, DESK_Z); desk.block(g, .075, .090, .045, 'box', .004, 2); desk.lathe(g.sub(0, .008, .045), [(.022, 0), (.020, .006), (.016, .010), (.013, .018), (.008, .022)], 'rubber', 24); desk.rod(g.p(0, .008, .060), g.p(0, .008, .118), .0035, .0035, 'steel', 12); desk.ball(g.p(0, .008, .124), .011, 'knob', 20, 10); label(Frame(g.p(0, -.0452, .022), (1, 0, 0), (0, 0, 1)), 'p_horn', 0, 0)


# --- seats, ceiling, blinds, side windows ------------------------------------------------
seat(-.70, 9.315); seat(.70, 9.315)

for s in (-1, 1):      # two lamps
    c = Frame((s * .66, 9.52, CEIL), (1, 0, 0), (0, -1, 0)); room.block(c, .62, .17, .040, 'wall', .008, 2); room.block(c.sub(0, 0, .040), .56, .115, .010, 'diffuser', .004, 2)
    c = Frame((s * .66, 9.76, CEIL), (1, 0, 0), (0, -1, 0)); room.lathe(c, [(.040, 0), (.040, .006), (.030, .026), (.022, .026), (.020, .010)], 'black', 28); room.lathe(c, [(.020, .012), (0, .014)], 'diffuser', 20)
c = Frame((0, 9.45, CEIL), (1, 0, 0), (0, -1, 0)); room.block(c, .46, .52, .008, 'wall', .003)      # the air outlet
for i in range(12): room.block(Frame(c.p(0, -.21 + .038 * i, .006), c.r, c.u * .75 + c.n * .66), .40, .032, .003, 'grille', .001, 1)
for a in (-1, 1):
    for b in (-1, 1): room.screw(c.sub(a * .215, b * .245, .008), .0045, 40 * a)

for s in (-1, 1):
    at = Vector((s * 1.31, 9.86, 3.130)); fan(at, (s * .70, 9.38, 2.62)); room.tube([at - Vector((0, -.045, -.030)), at + Vector((s * .02, .06, .10)), at + Vector((s * .02, .06, .20))], .010, 'knob', 10); room.block(Frame((s * 1.40, 9.92, 3.335), (1, 0, 0), (0, -1, 0)), .07, .07, .02, 'knob', .004)

blinds(); side_windows()
# A fire extinguisher on the rear wall, beside the passage door.
extinguisher(.435, BACK + .055, FLOOR + .10)

finish_cab('memudesk_', SHEET_PNG, OUT, 'memu_desk.blend')
