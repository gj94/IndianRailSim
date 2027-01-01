"""The Chennai suburban EMU's working cab, desk and room: assets/models/cabs/chn_emu_desk.glb, its one drawn sheet inside.

    blender --background --factory-startup --python tools/blender/build_cab_desk_chn_emu.py [-- --fast --keep-sheet --save]

The motorman's cab of a conventional 25 kV EMU with tap changer and direct-current motors, light green all over. Original
geometry and drawing by gj94, after the papers and pictures listed in docs/cabs/chn_emu.md (looked at only; nothing was
copied from them). It stands inside the shell of the vehicle's own model (ir_chn_dmc) and leaves its window openings free.

Frame: the driver's. X right, Y ahead, Z up, metres, rail top 0; in the game (x, y, z) = (X, Z, -Y). Only the front cab.
"""
import os, sys
from mathutils import Vector
from math import sin, cos, tan, pi, radians
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import cab_paint_kit as kit
import cab_mu as mu
from cab_paint_kit import Frame, Part, board, lying, rounded, needle, lin, paint
S = mu.begin()
from cab_mu import *

OUT = os.path.join(ROOT, 'assets', 'models', 'cabs', 'chn_emu_desk.glb')
# The shell from inside (tools/blender/chennai_emu/layout.py and build_chn_emu.py).
mu.FLOOR, mu.BACK, mu.CEIL = FLOOR, BACK, CEIL = 1.226, 8.605, 3.50
HL, SHEET, WALL = 10.363, .045, 1.765
HEAD, HEADER, SILL = 3.24, 9.93, 2.335
DZ, NEAR, FOOT, TOP = 2.03, 9.70, 9.985, 2.325         # the desk: height, front edge, foot of the instrument panel, its top
SEAT_X = .92

# Paint: one light green over everything, as in every picture; the names are cab_mu's.
for n, c in (('shell', '#a2c0b0'), ('wall', '#a9c6b6'), ('door', '#9cbbab'), ('cupboard', '#9fbead'), ('ceiling', '#d8d5c4'), ('box', '#6f7f79'), ('casting', '#87918d')): paint(n, c)
paint('breakers', '#2f5a42'); paint('cabinet', '#8fb09f'); paint('cushion', '#3f6ea3', 'matt'); paint('piping', '#335a86', 'matt'); paint('cream', '#e4dcc0', 'plastic'); paint('brass', '#9a7a3c', 'metal')
paint('arm', '#a9adab', 'metal'); paint('paper', '#e2dfd2', 'matt'); paint('handset', '#a5261c', 'plastic'); paint('l_green', '#0f3a20', 'plastic')
YELLOWTAG, GREEN = lin('#dfb01c'), lin('#93b2a2')


# --- the drawings (millimetres) --------------------------------------------------------
def tag(name, words, w, h=9.0, size=4.2, ground=ALU, ink=INK, px=4.4):
    """An engraved plate."""
    S.rect(name, w, h, px, ground); S.edge(w - 1, h - 1, .3, ink, ground, 1.0)
    lines = words.split('|')
    for i, t in enumerate(lines): S.text(t, 0, ((len(lines) - 1) / 2 - i) * size * 1.45, size, ink, most=w - 4, bold=.03)

def many(polys, colour):
    """A lot of small quads as one mesh: the treads of the floor."""
    S.z += .01; me = bpy.data.meshes.new('m'); v = [(*S.at(*p), S.z) for q in polys for p in q]
    me.from_pydata(v, [], [tuple(range(4 * i, 4 * i + 4)) for i in range(len(polys))]); me.materials.append(S.mat(colour)); S.scene.collection.objects.link(bpy.data.objects.new('m', me))

KEYS = [['PANTO|RAISE', 'PANTO|LOWER', 'ABB|CLOSE', 'ABB|TRIP', 'COMPR.|START', 'COMPR.|TRIP', 'O/L|RESET'],
        ['LIGHTS|ON', 'LIGHTS|OFF', 'FANS|ON', 'FANS|OFF', 'EP|SUPPLY', 'TAIL|LIGHT', 'CAB|LIGHT']]
BREAKERS = [['CONTROL', 'EP', 'HEAD LIGHT', 'BELL', 'SPARE'], ['CONTROL', 'FLASHER', 'CAB LIGHT', 'CAB FAN', 'SPARE']]
WINDOWS = [[('ABB OPEN', 'l_red'), ('RECTIFIER|FUSE BLOWN', 'l_red'), ('MOTOR|SWITCHES', 'diffuser_off'), ('AUX RECT|FUSE BLOWN', 'l_red'), ('CHARGER|FAILURE', 'l_red')],
           [('UNIT FAULT', 'l_amber'), ('AUTO|WARNING', 'l_amber'), ('OVERLOAD', 'l_red'), ('EP|APPLIED', 'l_green', 'Lamp_ep'), ('BRAKE|CONTINUITY', 'l_green')]]
paint('diffuser_off', '#8b8f8a', 'plastic')
GUARD = [['BELL', 'ALARM', 'FLASHER'], ['LIGHTS|ON', 'LIGHTS|OFF', 'SPARE'], ['FANS|ON', 'FANS|OFF', 'SPARE'], ['CAB|LIGHT', 'CAB|FAN', 'SPARE']]
DIAL_R, DIAL_UP = 62.0, 38.0

def square_meter(name, top, step, label, words, fine):
    """A square panel meter: its needle turns about the lower right corner, a quarter round."""
    S.rect(name, 86, 86, 6.0, DIALWHITE); cx, cy, r = 26, -27, 58
    S.arc(cx, cy, r - .5, r, -90, 0, INK); S.ticks(cx, cy, r + 5, -90, 0, fine, fine // (top // step), 0, (5.4, 2.8, 2.8), (.8, .4, .4), INK)
    for i in range(top // step + 1):
        a = radians(-90 + 90 * i / (top // step)); S.text(str(i * step), cx + (r - 6.5) * sin(a) + (3 if i == 0 else 0), cy + (r - 6.5) * cos(a) + (2.6 if i == 0 else 0), 4.6, INK, bold=.03)
    S.text(words, -6, -12, 9.5, INK, bold=.02); S.text(label, -10, -33, 3.2, INK)

def recorder():
    """The speed recorder's door: white dial 0 to 120, 2 degrees for a km/h, small text window, name, lock and keys."""
    S.rect('REC', 172, 240, 5.4, lin('#87918d')); y0 = DIAL_UP
    S.disc(0, y0, DIAL_R + 3, lin('#1a1d1c')); S.disc(0, y0, DIAL_R, DIALWHITE)
    S.ticks(0, y0, DIAL_R - 2, -120, 120, 60, 5, 0, (9.0, 5, 4.6), (1.3, .8, .6), INK)
    for i in range(7): a = radians(-120 + 40 * i); S.text(str(i * 20), 44 * sin(a), y0 + 44 * cos(a), 8.4, INK, bold=.03)
    S.text('km/h', 0, y0 + 22, 6.0, INK); S.edge(40, 14, 1.4, INK, lin('#31402f'), 1, 0, y0 - 29)
    for x, t in ((-70, 'OVER SPD'), (70, 'FAULT')): S.text(t, x, 113, 3.2, INK, most=22); S.disc(x, 106, 2.6, lin('#5a1512') if x < 0 else lin('#6a5212'))
    S.box(0, -34, 120, 13, INK, 1); S.text('SPEED AND DISTANCE RECORDER', 0, -34, 4.0, WORN, most=112)
    for j in range(3):
        for i in range(5): S.box(-52 + 17 * i, -56 - 17 * j, 13.5, 12.5, INK, 2); S.text('1234567890'[5 * j + i] if j < 2 else ('C', 'M', 'P', 'D', 'E')[i], -52 + 17 * i, -56 - 17 * j, 5.6, WORN)
    S.edge(26, 46, 1.0, INK, lin('#767f7b'), 2, 56, -73)

def draw():
    # (Tall ones first: the sheet is filled in rows.)
    recorder()
    S.rect('GUARD', 200, 330, 3.4, GREEN)
    for j, row in enumerate(GUARD):
        for i, t in enumerate(row):
            for k, q in enumerate(t.split('|')): S.text(q, -60 + 60 * i, 104 - 76 * j - 6.4 * k, 4.8, INK, most=54, bold=.03)
    # The master controller's top: the four places of its arm, counted from the driver, and the reverser's three.
    S.rect('MASTER', 200, 262, 4.0, lin('#6d7471')); cx, cy = HINGE[0] * 1000, HINGE[1] * 1000
    for t, k in (('OFF', 0), ('SH', 1), ('HALF', 2), ('FULL', 3)):
        a = radians(REST + STEP * k); x, y = cx + 70 * cos(a), cy + 70 * sin(a); S.line(cx + 40 * cos(a), cy + 40 * sin(a), cx + 58 * cos(a), cy + 58 * sin(a), 1.4, WORN); S.text(t, x, y, 6.0, WORN, bold=.03)
    cx, cy = KEYHOLE[0] * 1000, KEYHOLE[1] * 1000
    for t, b in (('R', 45), ('O', 0), ('F', -45)): S.text(t, cx + 34 * sin(-radians(b)), cy + 34 * cos(radians(b)), 7.0, WORN, bold=.03)
    # The brake controller's sector of brass.
    S.rect('BRAKE', 250, 250, 4.0, lin('#a98b4e')); ink = lin('#201a10'); S.arc(0, 0, 70, 70.8, 178, 322, ink)
    for t, b in (('RELEASE', 315), ('FULL EP', 270), ('LAP', 243), ('AUTO', 220), ('EMERGENCY', 190)):
        x, y = sin(radians(b)), cos(radians(b)); S.line(66 * x, 66 * y, 77 * x, 77 * y, 1.6, ink); S.text(t, 99 * x, 99 * y, 6.4, ink, turn=270 - b, most=40, bold=.03)
    # Chequer plate: worn bright treads on dark steel, turned about from one to the next.
    S.rect('PLATE', 3560, 1700, .56, lin('#4e514f')); bars = []
    for j in range(-28, 29):
        for i in range(-60, 61):
            x, y = i * 29.5, j * 29.5; a = radians(45 if (i + j) % 2 else -45); c, s = cos(a), sin(a)
            bars.append([(x + u * c - v * s, y + u * s + v * c) for u, v in ((-13, -2.6), (13, -2.6), (13, 2.6), (-13, 2.6))])
    many(bars, lin('#868984'))
    S.rect('BRK', 360, 250, 3.4, lin('#2f5a42'))
    for j, row in enumerate(BREAKERS):
        for i, t in enumerate(row): S.box(-140 + 70 * i, (28 if j == 0 else -88), 62, 11, ALU, 1); S.text(t, -140 + 70 * i, (28 if j == 0 else -88), 5.0, INK, most=56, bold=.03)
    S.rect('TIMES', 150, 205, 3.0, lin('#e2dfd2')); S.text('WORKING TIMES', 0, 90, 7, INK)
    for i in range(24): y = 76 - 7 * i; S.line(-66, y - 3, 66, y - 3, .25, INK); S.box(-38 + (i * 7 % 9), y, 44, 2.2, lin('#4a4a46')); S.box(22, y, 14, 2.2, lin('#4a4a46')); S.box(48, y, 14, 2.2, lin('#4a4a46'))
    air_dial('MRBP', 14, 'MR  BP', (5, 7), 5); air_dial('BC', 5, 'B.C.', (), 10); air_dial('G_BP', 7, 'B.P.', (5,), 10, k=.8); air_dial('G_BC', 5, 'B.C.', (), 10, k=.8)
    square_meter('M_BAT', 150, 50, 'BATTERY', 'V', 30); square_meter('M_KV', 30, 10, 'LINE', 'kV', 30); square_meter('M_A', 600, 200, 'MOTORS 1, 3', 'A', 30)
    S.rect('KEYS', 390, 150, 4.0, lin('#8d8f88'))
    for j, row in enumerate(KEYS):
        for i, t in enumerate(row):
            for k, q in enumerate(t.split('|')): S.text(q, -162 + 54 * i, (17 if j == 0 else -51) - 6.6 * k, 4.6, INK, most=50, bold=.03)
    S.rect('ANN', 352, 128, 4.0, lin('#a9ada8')); S.edge(350, 126, .5, INK, lin('#a9ada8'), 2)
    for j, row in enumerate(WINDOWS):
        for i, (t, *_) in enumerate(row):
            for k, q in enumerate(t.split('|')): S.text(q, -136 + 68 * i, (11 if j == 0 else -48) - 6.2 * k, 4.5, INK, most=62, bold=.03)
    S.rect('LIGHT', 74, 74, 4.4, lin('#8d8f88'))
    for t, a in (('OFF', 45), ('DIM', 0), ('BRIGHT', -45)): S.text(t, -27 * sin(radians(a)), 27 * cos(radians(a)), 4.4, INK, bold=.03)
    S.text('HEAD LIGHT', 0, -29, 4.6, INK, bold=.03)
    S.rect('WIPE', 84, 84, 4.4, lin('#8d8f88')); S.arc(0, 0, 25, 25.6, -5, 125, INK)
    for t, a in (('OFF', 0), ('1', 40), ('2', 80), ('3', 120)): S.text(t, 32 * sin(radians(a)), 32 * cos(radians(a)), 5.0, INK, bold=.03)
    S.text('WIPER', 0, -34, 5.0, INK, bold=.03)
    for n, t, w in (('t_mrbp', 'MAIN RESERVOIR  BRAKE PIPE', 110), ('t_bc', 'BRAKE CYLINDER', 76), ('t_bell', 'SIGNAL BELL', 62), ('t_fan', 'CAB FAN', 46), ('t_flash', 'FLASHER', 46),
                    ('t_reset', 'ALARM|CANCEL', 40), ('t_em', 'EMERGENCY BRAKE', 92), ('t_gbp', 'BRAKE PIPE', 56), ('t_gbc', 'BRAKE CYLINDER', 56), ('t_horn', 'HORN', 40), ('t_tel', 'GUARD', 40)): tag(n, t, w, 14 if '|' in t else 9)
    tag('t_brake', 'BRAKE|CONTROLLER', 150, 62, 15, YELLOWTAG, INK, 3.0); tag('t_danger', 'DANGER|25000 VOLTS', 220, 90, 20, lin('#b3221a'), lin('#e8e6da'), 2.4)
    S.rect('SPEED', 420, 60, 2.4, lin('#d9d2b8')); S.edge(414, 54, 1.2, lin('#8f2418'), lin('#d9d2b8'), 3); S.text('MAX. SPEED 100 km/h', 0, 0, 27, lin('#8f2418'), most=380, bold=.02)

HINGE, KEYHOLE = (.030, .062), (-.052, -.070)      # on the master controller's top: the arm's upright, the reverser's key
REST, STEP = 268, 30          # the arm at OFF points at the driver; 30 degrees to the right for each place (guessed)
draw()
SHEET_PNG = picture('chn_emu_sheet.png')


# --- the room ---------------------------------------------------------------------------
SIL = [(1.0, .03), (1.25, 0), (2.0, 0), (2.3, .02), (3.2, .10), (3.42, .15)]
def front(z): return HL - between(SIL, z) - SHEET - .014
CORNER = [(1.50, 0), (1.60, .010), (1.68, .038), (1.73, .090), (WALL, .175)]
room, desk, prints, faces, glass = mu.parts([(z, front(z)) for z, _ in SIL])
lf = lambda x, z: Vector((x, front(z), z))
GX, GZ, GW, GH = 0, 2.755, 2.72, .84
room.panel(lf, [(-1.50, FLOOR), (1.50, FLOOR), (1.50, HEAD), (-1.50, HEAD)], [rounded(GW + .02, GH + .02, .10, GX, GZ)], 'wall', .10)
heights = [FLOOR + (HEAD - FLOOR) * i / 18 for i in range(19)]
for s in (-1, 1): room.loft([[Vector((s * x, front(z) - d, z)) for z in heights] for x, d in CORNER], 'wall', closed=False, flip=s < 0)
ring = lambda o, d: [lf(u, v) + Vector((0, -d, 0)) for u, v in rounded(GW + 2 * o, GH + 2 * o, .09 + o, GX, GZ, 6)]
room.loft([ring(.028, 0), ring(.028, .009), ring(.020, .014), ring(.000, .014), ring(-.006, .007), ring(-.006, -.030)], 'rubber')
DOOR_Y, DOOR_W, PANE = 8.973, .62, (.44, .66, 2.62)
for s in (-1, 1):
    side = lambda y, z: Vector((s * WALL, y, z))
    room.panel(side, [(BACK, FLOOR)] + [(front(z) - .175, z) for z in heights] + [(BACK, HEAD)], [rounded(PANE[0] + .02, PANE[1] + .02, .05, DOOR_Y, PANE[2])], 'wall', .10, flip=s > 0)
    # The way up to the ceiling.
    row = lambda x, z: [Vector((s * x, BACK + (HEADER - BACK) * i / 12, z)) for i in range(13)]
    room.loft([row(WALL, HEAD), row(1.70, 3.33), row(1.55, 3.42), row(1.30, CEIL)], 'ceiling', closed=False, flip=s > 0)
SECTION = [(-WALL, HEAD), (WALL, HEAD), (1.70, 3.33), (1.55, 3.42), (1.30, CEIL), (-1.30, CEIL), (-1.55, 3.42), (-1.70, 3.33)]
room.panel(lambda x, y: Vector((x, y, CEIL)), [(-1.30, BACK), (1.30, BACK), (1.30, HEADER), (-1.30, HEADER)], [], 'ceiling', .12, flip=True)
room.panel(lambda x, z: Vector((x, HEADER, z)), SECTION, [], 'wall', .10)
under = [(x, front(HEAD) - d) for x, d in CORNER]
room.panel(lambda x, y: Vector((x, y, HEAD)), [(-WALL, HEADER), (WALL, HEADER)] + under[::-1] + [(-x, y) for x, y in under], [], 'wall', .12, flip=True)
room.panel(lambda x, z: Vector((x, BACK, z)), [(-WALL, FLOOR), (WALL, FLOOR)] + SECTION[1:] + [SECTION[0]], [], 'wall', .12, flip=True)
plan = lambda z: [(x, front(z) - d) for x, d in CORNER[::-1]] + [(-x, front(z) - d) for x, d in CORNER]      # the front wall's line at a height, right to left
room.panel(lambda x, y: Vector((x, y, FLOOR)), [(-WALL - .005, BACK - .01), (WALL + .005, BACK - .01)] + plan(FLOOR), [], 'print', .12, rect='PLATE')

# The rear wall: a door to the equipment room, a cupboard on each side of it.
leaf(behind(0, BACK, FLOOR + .985), .66, 1.88); c = behind(0, BACK + .012, FLOOR + 1.46); room.block(c, .24, .10, .003, 'red', .001, 1); prints.quad(c, .22, .09, 'print', 't_danger', .0035)
for s in (-1, 1):
    x0 = 1.13
    room.box((s * x0 - .56, BACK - .002, FLOOR + .02), (s * x0 + .56, BACK + .060, 3.10), 'cupboard', .006)
    for k in (-1, 1):
        for z, h in ((1.90, 1.26), (2.80, .50)):
            c = behind(s * x0 + k * .275, BACK + .060, z); room.block(c, .525, h, .009, 'cupboard', .003)
            for q in (-1, 0, 1): room.block(c.sub(q * .15, 0, .008), .030, h - .14, .006, 'cupboard', .0028, 1)
            room.block(c.sub(k * .225, 0, .009), .020, .060, .022, 'steel', .003, 1); room.block(c.sub(k * .225, -.030, .020), .030, .012, .012, 'nickel', .002, 1)
extinguisher(1.62, BACK + .125, FLOOR + .03)

# The side doors: a window in a bright frame, a bar across it, pressed fields and a small louvre below, handle and bolt.
for s in (-1, 1):
    f = sideways(s, DOOR_Y, FLOOR, WALL); w, h = DOOR_W, 1.90
    for x, y, a, b in ((-w / 2 - .018, h / 2 + .018, .036, h + .036), (w / 2 + .018, h / 2 + .018, .036, h + .036), (0, h + .018, w, .036)): room.block(f.sub(x, y), a, b, .018, 'door', .004, 1)
    room.panel(lambda u, v: f.p(u, v, .010), [(-w / 2, .01), (w / 2, .01), (w / 2, h), (-w / 2, h)], [rounded(PANE[0] + .02, PANE[1] + .02, .05, 0, PANE[2] - FLOOR)], 'door', .10)
    hole = lambda o, d: [f.p(u, v, d) for u, v in rounded(PANE[0] + 2 * o, PANE[1] + 2 * o, .05 + o, 0, PANE[2] - FLOOR, 5)]
    room.loft([hole(.026, .010), hole(.026, .018), hole(.020, .022), hole(.002, .022), hole(-.004, .016), hole(-.004, -.030)], 'alu')
    for y in (.30, .72): room.block(f.sub(0, y, .010), w - .14, .30, .005, 'door', .0024, 1)
    for i in range(5): room.block(f.sub(0, .24 + .030 * i, .014), w - .20, .014, .006, 'breakers', .002, 1)
    room.block(f.sub(0, PANE[2] - FLOOR - .02, .004), PANE[0], .030, .012, 'alu', .003, 1); room.block(f.sub(0, PANE[2] - FLOOR + .006, .014), .10, .018, .012, 'knob', .003, 1)
    k = f.sub(s * (w / 2 - .07), .98, .010); room.slab(k, rounded(.044, .150, .010), 0, .005, 'nickel'); room.lathe(k.sub(0, .030), [(.010, .003), (.010, .034)], 'steel', 16); room.block(k.sub(-s * .050, .030, .026), .125, .018, .012, 'steel', .004)
    room.rod(f.p(s * (w / 2 - .05), 1.60, .022), f.p(s * (w / 2 - .05), 1.80, .022), .008, .008, 'steel', 12)
    for y in (.25, .95, 1.65): room.rod(f.p(-s * w / 2, y - .05, .020), f.p(-s * w / 2, y + .05, .020), .010, .010, 'nickel', 12)
    room.bent([(s * WALL, 9.345, 1.75), (s * (WALL - .055), 9.345, 1.78), (s * (WALL - .055), 9.345, 2.55), (s * WALL, 9.345, 2.58)], .011, 'steel', 12)

# Ceiling: lamp, square loudspeaker, black fan; the white roller blind; straps of the destination box the coach itself has.
for s in (-1, 1):
    c = Frame((s * .80, 9.45, CEIL), (1, 0, 0), (0, -1, 0)); room.lathe(c, [(.105, 0), (.105, .012), (.092, .020)], 'nickel', 32, False); room.lathe(c, [(.092, .012), (.086, .036), (.060, .056), (.030, .064), (0, .066)], 'diffuser', 32)
c = Frame((.30, 9.62, CEIL), (1, 0, 0), (0, -1, 0)); room.block(c, .20, .20, .014, 'ceiling', .004)
for i in range(7): room.block(c.sub(0, -.066 + .022 * i, .014), .15, .010, .003, 'grille', 0)
at = Vector((-.25, 9.18, 3.34)); room.rod((-.25, 9.18, CEIL), (-.25, 9.18, 3.40), .030, .022, 'knob', 16); fan(at, (-.75, 9.60, 2.60), .17, 'knob')
y = 10.035; room.rod((-1.36, y, 3.205), (1.36, y, 3.205), .020, .020, 'ceiling', 20); room.rod((-1.36, y + .012, 3.150), (1.36, y + .012, 3.150), .006, .006, 'nickel', 10)
room.panel(lambda x, z: Vector((x, y + .012, z)), [(-1.34, 3.15), (1.34, 3.15), (1.34, 3.20), (-1.34, 3.20)], [], 'ceiling', .2)
for x in (-1.38, 1.38): room.box((x - .010, y - .03, 3.170), (x + .010, y + .03, HEAD), 'knob', .003, 1)


# --- the desk --------------------------------------------------------------------------
LEFT, RIGHT = -1.275, WALL
R = .030
desk.panel(lambda x, y: Vector((x, y, DZ)), [(LEFT, NEAR + R), (RIGHT, NEAR + R)] + [(x, y + .004) for x, y in plan(DZ) if x > LEFT] + [(LEFT, front(DZ) + .004)], [], 'shell', .10)
edge_ = lambda y, z: [Vector((LEFT + (RIGHT - LEFT) * i / 24, y, z)) for i in range(25)]
desk.loft([edge_(NEAR + .09, DZ - 2 * R)] + [edge_(NEAR + R - R * sin(radians(a)), DZ - R - R * cos(radians(a))) for a in range(0, 181, 20)], 'shell', closed=False)
desk.quad(Frame(((LEFT + RIGHT) / 2, 9.98, DZ - 2 * R), (-1, 0, 0), (0, 1, 0)), RIGHT - LEFT, .40, 'shell', None, 0, 12)

# The instrument panel: a box on the desk, a straight part before the driver and one turned towards them; the shelf over it reaches the glass.
TILT_, YAW = radians(24), radians(-14); LEAN = (TOP - DZ) * tan(TILT_); HIGH = (TOP - DZ) / cos(TILT_)
AX0, AX1, BW = -.790, .190, .400
P1 = Vector((AX1, FOOT)); P2 = P1 + Vector((cos(YAW), sin(YAW))) * BW; back = Vector((-sin(YAW), cos(YAW))) * LEAN
T1 = Vector((AX1 + back.x + (LEAN - back.y) / sin(YAW) * cos(YAW), FOOT + LEAN)); T2 = P2 + back
A = board((0, FOOT + LEAN / 2, (DZ + TOP) / 2), 0, TILT_); m = (P1 + P2) / 2 + back / 2; B = board((m.x, m.y, (DZ + TOP) / 2), YAW, TILT_)
uA = lambda p, v: (p.x, v); half = HIGH / 2
desk.panel(lambda u, v: A.p(u, v), [(AX0, -half), (AX1, -half), (T1.x, half), (AX0, half)], [], 'shell', .07)
desk.panel(lambda u, v: B.p(u, v), [(-BW / 2, -half), (BW / 2, -half), (BW / 2, half), ((T1 - T2).dot(Vector((cos(YAW), sin(YAW)))) + BW / 2, half)], [], 'shell', .07)
END_Y = front(2.30) + .004
desk.panel(lambda x, y: Vector((x, y, TOP)), [(AX0, FOOT + LEAN), (T1.x, T1.y), (T2.x, T2.y), (T2.x, END_Y), (AX0, END_Y)], [], 'shell', .08)
desk.panel(lambda y, z: Vector((AX0, y, z)), [(FOOT, DZ), (END_Y, DZ), (END_Y, TOP), (FOOT + LEAN, TOP)], [], 'shell', .08, flip=True)
desk.add([(P2.x, P2.y, DZ), (P2.x, END_Y, DZ), (T2.x, END_Y, TOP), (T2.x, T2.y, TOP)], [(0, 1, 2, 3)], 'shell')
desk.tube([(AX0, FOOT + LEAN, TOP - .003), (T1.x, T1.y, TOP - .003), (T2.x, T2.y, TOP - .003), (T2.x, END_Y, TOP - .003)], .006, 'shell', 10)
desk.tube([(AX0, FOOT, DZ + .002), (P1.x, P1.y, DZ + .002), (P2.x, P2.y, DZ + .002)], .005, 'rubber', 8)
for x in (AX0 + .02, -.28, AX1 - .02): desk.hexagon(A.sub(x, half - .020), .0050, .0040); desk.hexagon(A.sub(x, -half + .020), .0050, .0040)

# Air gauges, black, near the brake controller.
def big_gauge(fr, rect, k=1.22): return gauge(fr, rect, k), k
kit.S.rects.update({n: kit.S.rects[n][:4] + (106 * 1.22, 106 * 1.22) for n in ('MRBP', 'BC')})
g, k = big_gauge(A.sub(-.672, .022), 'MRBP'); air_needle('Needle_bp', g, .044); air_needle('Needle_mr', g, .050, .0022); label(A, 't_mrbp', -.672, -.098)
g, k = big_gauge(A.sub(-.462, .022), 'BC'); air_needle('Needle_bc', g, .050); label(A, 't_bc', -.462, -.098)

# Three square meters over the lamps.
def meter(fr, rect, node):
    desk.block(fr, .100, .100, .020, 'black', .003, 2); faces.quad(fr, .086, .086, 'speed', rect, .0205); g = fr.sub(.026, -.027, .0235)
    desk.slab(fr.sub(.028, -.0325, .0200), rounded(.026, .018, .004), 0, .0060, 'black', .001)
    q = Part(node, g); needle(q, g, .057, 'ink', .004, .0016, .0036, -.0010, 90, .0004); glass.quad(fr, .088, .088, 'pane', None, .0270)
    for a, b, w, h in ((0, .047, .100, .007), (0, -.047, .100, .007), (.047, 0, .007, .088), (-.047, 0, .007, .088)): desk.block(fr.sub(a, b, .0195), w, h, .0085, 'black', .0012, 1)
MX = -.105
for x, r, n in ((-.115, 'M_BAT', 'Needle_battery'), (0, 'M_KV', 'Needle_line'), (.115, 'M_A', 'Needle_motor')): meter(A.sub(MX + x, .090), r, n)
f = A.sub(MX, -.056); w, h = .352, .128; prints.slab(f, rounded(w, h, .004), 0, .0050, 'alu', .0008, 'print', 'ANN')
for a in (-1, 1):
    for b in (-1, 1): desk.screw(f.sub(a * .170, b * .058, .0050), .0034, 50 * a + 30 * b)
for j, row in enumerate(WINDOWS):
    for i, (t, colour, *node) in enumerate(row):
        g = f.sub(-.136 + .068 * i, .034 - .059 * j, .0050); desk.block(g, .046, .026, .0060, 'black', .0015, 1); q = Part(node[0], g) if node else desk; q.block(g, .040, .020, .0030, colour, .0012, 1, at=.0055)

# The panel of breakers, dark green, two rows of toggles.
f = B.sub(.010, 0); prints.slab(f, rounded(.360, .250, .006), 0, .0040, 'breakers', .0010, 'print', 'BRK')
for a in (-1, 1):
    for b in (-1, 1): desk.screw(f.sub(a * .170, b * .115, .0040), .0040, 50 * a + 30 * b)
def toggle(fr, up=True, colour='knob'):
    desk.block(fr, .024, .034, .006, 'black', .002, 1); a = radians(28 if up else -28); g = Frame(fr.p(0, 0, .004), fr.r, fr.u * cos(a) - fr.n * sin(a)); desk.rod(g.c, g.p(0, 0, .034), .0042, .0060, colour, 12)
for j in range(2):
    for i in range(5): toggle(f.sub(-.140 + .070 * i, .070 - .116 * j, .0040), (i + 2 * j) % 4 != 3)

# --- on the desk ------------------------------------------------------------------------
# The bank of tumbler switches in two rows; the last one is the cab light's.
K = lying(-.545, 9.855, DZ); prints.slab(K, rounded(.390, .150, .006), 0, .0080, 'casting', .0014, 'print', 'KEYS')
for a in (-1, 1):
    for b in (-1, 1): desk.screw(K.sub(a * .187, b * .067, .0080), .0040, 50 * a + 30 * b)
def tumbler(q, fr):
    a = radians(20); g = Frame(fr.c, fr.r, fr.u * cos(a) - fr.n * sin(a)); q.block(g, .0100, .0150, .040, 'knob', .0020, 1, at=.002); q.block(g, .0190, .0190, .014, 'knob', .0040, 2, at=.036)
for j, row in enumerate(KEYS):
    for i, t in enumerate(row):
        g = K.sub(-.162 + .054 * i, .040 - .068 * j, .0080); desk.block(g, .020, .036, .0040, 'black', .0010, 1); g = g.sub(0, 0, .0020)
        tumbler(Part('Switch_cab_light', g) if t.startswith('CAB') else desk, g)
# Head light, wiper and the button that quiets the alarm.
g = lying(-.245, 9.850, DZ); prints.slab(g, rounded(.074, .074, .004), 0, .0030, 'casting', .0008, 'print', 'LIGHT'); g = g.sub(0, -.002, .0030); desk.lathe(g, [(.0190, 0), (.0190, .006), (.0170, .008)], 'nickel', 28)
q = Part('Switch_headlight', g); q.lathe(g, [(.0140, .006), (.0140, .014), (.0125, .016)], 'knob', 24); q.block(g.sub(turn=45).sub(0, .004), .0110, .044, .016, 'knob', .003, 2, at=.013); q.quad(g.sub(turn=45).sub(0, .017), .0018, .0120, 'ivory', None, .0293)
g = lying(-.130, 9.850, DZ); prints.slab(g, rounded(.084, .084, .004), 0, .0030, 'casting', .0008, 'print', 'WIPE'); g = g.sub(0, 0, .0030); desk.lathe(g, [(.0200, 0), (.0200, .010), (.0140, .014), (.0110, .030)], 'brass', 28)
q = Part('Handle_wiper', g); q.lathe(g, [(.0110, .029), (.0170, .031), (.0190, .036), (.0190, .042), (.0165, .046), (0, .047)], 'brass', 28); q.block(g, .0050, .052, .0060, 'brass', .002, 1, at=.040); q.quad(g.sub(0, .019), .0022, .0130, 'red', None, .0465)
desk.tube([g.p(0, .018, .010), g.p(0, .060, .010), g.p(0, .110, .010), g.p(0, .128, .004)], .0050, 'brass', 10)
g = lying(-.020, 9.850, DZ); desk.lathe(g, [(.0210, 0), (.0210, .005), (.0170, .008)], 'nickel', 28); desk.lathe(g, [(.0140, .006), (.0140, .013), (.0110, .016), (0, .017)], 'red', 24); label(g, 't_reset', 0, -.036)
g = lying(.075, 9.850, DZ); desk.lathe(g, [(.0200, 0), (.0200, .006), (.0170, .009)], 'knob', 28); desk.lathe(g, [(.0110, .008), (.0110, .016), (0, .018)], 'ivory', 20); label(g, 't_bell', 0, -.034)
# A bracket with the working times.
g = Frame((-.98, 10.225, 2.345), (1, 0, 0), (0, .50, .87)); desk.block(g, .165, .215, .004, 'box', .001, 1)
for a, b, w, h in ((-.085, 0, .006, .215), (.085, 0, .006, .215), (0, -.107, .176, .006)): desk.block(g.sub(a, b), w, h, .012, 'box', .001, 1)
prints.quad(g, .150, .205, 'print', 'TIMES', .0050, 3); desk.rod((-.98, 10.25, 2.27), (-.98, 10.29, 2.24), .008, .008, 'box', 10)
c = Frame((-1.02, front(2.16) - .003, 2.155), (1, 0, 0), (0, 0, 1)); prints.quad(c, .390, .056, 'print', 'SPEED', 0, 4)

# The guard's side: a handset, the emergency brake's red handle.
g = lying(1.02, 9.90, DZ, 18); desk.block(g, .080, .150, .030, 'box', .005, 2)
for a in (-.052, .052): desk.lathe(g.sub(0, a, .030), [(.026, 0), (.028, .010), (.024, .024), (0, .028)], 'handset', 24)
desk.block(g.sub(0, 0, .046), .026, .150, .020, 'handset', .007, 2); desk.tube([g.p(.02, -.07, .036), g.p(.06, -.10, .012), g.p(.10, -.06, .008), g.p(.11, .02, .008), g.p(.06, .08, .008)], .0040, 'rubber', 8); label(g, 't_tel', 0, -.092)
g = lying(1.46, 9.90, DZ); desk.lathe(g, [(.050, 0), (.050, .012), (.034, .018), (.034, .050), (.026, .056)], 'red', 32); desk.block(g.sub(0, 0, .050), .030, .030, .024, 'red', .006, 2); desk.rod(g.p(0, 0, .062), g.p(-.120, -.040, .066), .0100, .0125, 'red', 18); desk.ball(g.p(-.125, -.042, .066), .017, 'red', 20, 12); label(g, 't_em', 0, -.074)
desk.tube([g.p(0, .040, .020), g.p(0, .120, .020), g.p(0, .200, .020), g.p(0, .28, .020)], .013, 'cabinet', 14)

# --- the brake controller at the left hand ------------------------------------------------
BX, BY, BZ = -1.505, 9.815, 2.215
room.box((-1.762, 9.625, FLOOR), (LEFT + .006, 10.02, BZ - .022), 'cabinet', .022, 3); desk.box((-1.763, 9.618, BZ - .024), (LEFT + .012, 10.03, BZ), 'casting', .008, 2)
c = ahead(BX - .01, 9.625, 2.02); room.block(c, .152, .064, .002, 'yellow', .0006, 1); prints.quad(c, .150, .062, 'print', 't_brake', .0024)
room.bent([ahead(BX, 9.625, 1.70).p(-.075, 0, 0), ahead(BX, 9.625, 1.70).p(-.075, 0, .040), ahead(BX, 9.625, 1.70).p(.075, 0, .040), ahead(BX, 9.625, 1.70).p(.075, 0, 0)], .008, 'cabinet', 10)
for x in (-.18, .18): room.hexagon(ahead(BX + x, 9.625, 2.12), .010, .008, 'nickel')
g = lying(BX, BY, BZ); sector = [(.122 * sin(radians(b)), .122 * cos(radians(b))) for b in range(332, 170, -9)] + [(.044 * sin(radians(b)), .044 * cos(radians(b))) for b in range(166, -28, -15)]
prints.slab(g, sector, 0, .0050, 'brass', .0008, 'print', 'BRAKE')
for b in (324, 252, 180): desk.screw(g.sub(.114 * sin(radians(b)), .114 * cos(radians(b)), .0050), .0036, b)
mu.brake_handle(g.sub(0, 0, .004), 45)
# The key of the brake's isolating valve, beside it.
g = lying(-1.345, 9.955, BZ); desk.lathe(g, [(.022, 0), (.022, .008), (.016, .012), (.016, .022)], 'brass', 24); desk.block(g.sub(turn=30), .010, .060, .010, 'nickel', .003, 1, at=.020)

# --- the master controller at the right hand -----------------------------------------------
M = lying(-1.045, 9.880, DZ); room.box((-1.145, 9.80, FLOOR), (-.945, 10.06, DZ - .055), 'cabinet', .012, 2)
desk.slab(M, rounded(.205, .270, .024), 0, .070, 'casting', .010); prints.slab(M, rounded(.176, .240, .016), .069, .0740, 'casting', .0010, 'print', 'MASTER'); M = M.sub(0, 0, .0740)
for a in (-1, 1):
    for b in (-1, 1): desk.hexagon(M.sub(a * .078, b * .110), .0062, .0050)
g = M.sub(*KEYHOLE); desk.lathe(g, [(.0260, 0), (.0260, .008), (.0215, .013)], 'nickel', 32); q = Part('Handle_reverser', g.sub(0, 0, .013)); m = q.frame
q.lathe(m, [(.0180, 0), (.0180, .012), (.0150, .015), (0, .015)], 'steel', 28); q.block(m.sub(0, .010), .0110, .058, .0090, 'steel', .003, 2, at=.012); q.quad(m.sub(0, .030), .0020, .0120, 'red', None, .0214)
g = M.sub(*HINGE); desk.lathe(g, [(.0340, 0), (.0340, .010), (.0250, .016), (.0230, .030)], 'steel', 32)
# The upright turns with the arm; the arm hinges in its fork: let go, a spring holds it up; pressed down it lies level.
PIV, UP, LONG = .052, 30, .158
q = Part('Handle_master', g.sub(0, 0, .030, REST - 90)); m = q.frame
q.lathe(m, [(.0215, 0), (.0215, .008), (.0180, .012)], 'arm', 28)
for s in (-1, 1): q.block(m.sub(s * .0165, 0, .006), .0080, .036, .032, 'arm', .003, 2)
q.rod(m.p(-.024, 0, PIV - .026), m.p(.024, 0, PIV - .026), .0052, .0052, 'nickel', 14)
a = radians(UP); h = Frame(m.p(0, 0, PIV - .026), m.r, m.u * cos(a) + m.n * sin(a)); q = Part('Handle_grip', h); q.under = 'Handle_master'
q.prism([h.p(-.0120, -.022, -.009), h.p(.0120, -.022, -.009), h.p(.0120, .040, -.011), h.p(.0100, LONG - .012, -.006), h.p(-.0100, LONG - .012, -.006), h.p(-.0120, .040, -.011)], h.n * .019, 'arm', .0035)
# The knob stands upright when the arm is pressed down.
k = h.sub(0, LONG, -.012); q.lathe(k, [(.0150, 0), (.0165, .004), (.0165, .022), (.0140, .026)], 'arm', 28); q.lathe(k, [(.0125, .024), (.0125, .036), (.0140, .046), (.0205, .056), (.0275, .064), (.0300, .074), (.0290, .084), (.0225, .093), (.0120, .098), (0, .099)], 'cream', 36, False)

# --- the speed recorder on the pillar at the left, turned to the driver ---------------------
G = board((-1.585, 9.925, 2.795), radians(50), 0); desk.block(G.sub(0, 0, -.070), .196, .270, .066, 'casting', .010, 3); K = G
prints.slab(K, rounded(.172, .240, .008), -.006, .0040, 'casting', .0010, 'print', 'REC')
for a in (-1, 1):
    for b in (-1, 1): desk.hexagon(K.sub(a * .0895, b * .1240, -.004), .0060, .0050)
dial = K.sub(0, DIAL_UP * .001, .0040); r = DIAL_R * .001; faces.disc(dial, r, 'speed', 'REC', .0004, 72, DIAL_UP * .001)
desk.lathe(dial, [(r + .0060, 0), (r + .0060, .0080), (r + .0042, .0098), (r + .0010, .0098), (r, .0002)], 'black', 56, False); glass.lathe(dial, [(r, .0078)], 'pane', 48)
q = Part('Needle_speed', dial.sub(0, 0, .0032)); needle(q, q.frame, .052, 'ink', .016, .0046, .0085, 0, 120, .0012)
desk.lathe(K.sub(.056, -.060, .0040), [(.0075, 0), (.0075, .004), (0, .005)], 'nickel', 16)
for i in range(9): a = radians(-120 + 30 * i); desk.block(dial.sub((r - .0010) * sin(a), (r - .0010) * cos(a), .0030), .0042, .0042, .0018, 'c_green', 0, 1)
desk.tube([G.p(0, -.135, -.04), G.p(0, -.20, -.045), G.p(.01, -.30, -.05), G.p(.01, -.40, -.05), G.p(0, -.50, -.06)], .010, 'rubber', 10)
desk.box((-1.768, 9.84, 2.70), (-1.70, 9.94, 2.86), 'casting', .006, 1)
# Under it on the wall: the cab fan's and the flasher's switches, the bell push.
f = sideways(-1, 9.52, 2.62, WALL); desk.slab(f, rounded(.170, .120, .006), 0, .0040, 'cabinet', .0010)
for x, n in ((-.042, 't_fan'), (.042, 't_flash')): toggle(f.sub(x, .016, .0040), x < 0); label(f.sub(0, 0, .0030), n, x * 1.05, -.034)

# --- the guard's column at the right -------------------------------------------------------
f = sideways(1, 9.640, 2.70, WALL); prints.slab(f, rounded(.200, .330, .006), 0, .0060, 'cabinet', .0012, 'print', 'GUARD')
for a in (-1, 1):
    for b in (-1, 1): desk.screw(f.sub(a * .092, b * .157, .0060), .0040, 50 * a + 30 * b)
for j, row in enumerate(GUARD):
    for i, t in enumerate(row):
        g = f.sub(-.060 + .060 * i, .128 - .076 * j, .0060)
        if j == 0: desk.button(g, ('c_green', 'c_red', 'c_amber')[i], .0110)
        else: toggle(g, (i + j) % 2 == 0, 'red' if i < 2 else 'knob')
for y, rect, node, n in ((2.420, 'G_BP', 'Needle_bp_guard', 't_gbp'), (2.225, 'G_BC', 'Needle_bc_guard', 't_gbc')):
    g = sideways(1, 9.640, y, WALL); desk.slab(g, rounded(.150, .180, .010), 0, .0040, 'cabinet', .0010); air_needle(node, gauge(g.sub(0, .012, .0040), rect, .8), .033); label(g.sub(0, 0, .0040), n, 0, -.072)

# --- under the desk ------------------------------------------------------------------------
room.box((-.30, 9.80, FLOOR + .05), (1.762, 10.12, DZ - .062), 'cupboard', .006); room.box((-.29, 9.83, FLOOR - .002), (1.76, 10.11, FLOOR + .055), 'rubber', .002)
for i in range(4):
    w = 2.05 / 4; c = ahead(-.295 + w * (i + .5), 9.80, FLOOR + .395); room.block(c, w - .012, .66, .009, 'cupboard', .003)
    for q in (-1, 0, 1): room.block(c.sub(q * .13, 0, .008), .034, .52, .006, 'cupboard', .0028, 1)
    room.block(c.sub((w / 2 - .045) * (-1 if i % 2 else 1), .10, .009), .018, .070, .020, 'steel', .003, 1)
room.tube([(-.93, 10.16, FLOOR + .14), (-.31, 10.16, FLOOR + .14)], .014, 'steel', 12)
# The horn's pedal, a treadle on a valve.
g = Frame((-.690, 9.900, FLOOR + .036), (1, 0, 0), (0, .94, .34)); room.box((-.750, 9.835, FLOOR - .002), (-.630, 10.02, FLOOR + .016), 'cabinet', .004, 1); room.box((-.725, 9.955, FLOOR + .010), (-.655, 10.015, FLOOR + .060), 'casting', .008, 2)
q = Part('Button_horn', g); q.block(g.sub(0, .050), .090, .150, .010, 'steel', .003, 2)
for i in range(6): q.block(g.sub(0, -.006 + .022 * i, .010), .076, .008, .003, 'rubber', .001, 1)
q.rod(g.p(-.050, 0, .002), g.p(.050, 0, .002), .007, .007, 'nickel', 12)
room.tube([(-.69, 10.01, FLOOR + .04), (-.69, 10.12, FLOOR + .04), (-.69, 10.24, FLOOR + .04)], .011, 'cabinet', 10)

# --- two plain seats on a bent post ---------------------------------------------------------
def seat_(x, y):
    room.block(lying(x + .02, y - .16, FLOOR), .16, .16, .012, 'cabinet', .003); room.bent([(x + .02, y - .16, FLOOR + .01), (x + .02, y - .16, FLOOR + .24), (x, y, FLOOR + .42), (x, y, FLOOR + .60)], .030, 'cabinet', 18, .10)
    room.block(lying(x, y, FLOOR + .595), .30, .28, .020, 'rib', .004); room.block(lying(x, y, FLOOR + .612), .43, .40, .075, 'cushion', .026, 3)
    for a in (-1, 1): room.block(Frame((x + a * .17, y - .20, FLOOR + .62), (1, 0, 0), (0, -.16, 1)), .026, .30, .010, 'rib', .003, 1)
    b = Frame((x, y - .215, FLOOR + .885), (-1, 0, 0), (0, -.13, 1)); room.block(b, .41, .36, .065, 'cushion', .026, 3, at=-.03); room.block(b, .41, .012, .067, 'piping', .004, 1, at=-.030)
seat_(-SEAT_X, 9.05); seat_(SEAT_X, 9.05)

finish_cab('chnemudesk_', SHEET_PNG, OUT, 'chn_emu_desk.blend')
