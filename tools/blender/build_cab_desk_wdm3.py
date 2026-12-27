"""The WDM3A's and WDM3D's working cab, desk and room: assets/models/cabs/wdm3a_desk.glb and wdm3d_desk.glb.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wdm3.py -- wdm3a|wdm3d [--fast --keep-sheet --save --tally]

One cab for both: the later dark grey desk, L-shaped round the driver at the left, short hood leading. Different are the
speedometer and the throttle's grip, and the shell round it: the 3D's is higher. Original geometry and drawing by gj94,
after the pictures and texts listed in docs/cabs/wdm3.md (looked at only; nothing was copied from them). It stands inside
the shell of the vehicle's own model, whose windows tools/cab_corner_windows.py has widened, and leaves them free.

Frame: the driver's. X right, Y ahead, Z up, metres, rail top 0; in the game (x, y, z) = (X, Z, -Y). Places on the desk
are given as (x, d, z) with d back from the front wall.
"""
import bpy, math, os, random, sys
from mathutils import Vector, noise
from math import sin, cos, tan, pi, radians
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_paint_kit as kit
from cab_paint_kit import Frame, Part, board, lying, rounded, needle, lin, paint, finish

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
KEY = next((a for a in args if a in ('wdm3a', 'wdm3d')), 'wdm3a'); THREE_D = KEY == 'wdm3d'
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'cabs', KEY + '_desk.glb'); WORK = os.path.join(ROOT, '.local', 'cabs')
FAST = '--fast' in args
os.makedirs(os.path.dirname(OUT), exist_ok=True); os.makedirs(WORK, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

# --- the shell, read from the vehicles' models (inner faces) ----------------------------
if THREE_D: FRONT, BACK, SIDE, WALL, WINDOW, PANE, ROOF = 6.334, 4.226, 1.428, 4.006, (1.09, 1.425), (4.635, 6.035), [(1.428, 4.006), (1.376, 4.062), (1.180, 4.115), (.860, 4.156), (.452, 4.181), (0, 4.188)]
else: FRONT, BACK, SIDE, WALL, WINDOW, PANE, ROOF = 6.084, 3.876, 1.403, 3.850, (1.04, 1.40), (4.335, 5.735), [(1.403, 3.850), (1.354, 3.903), (1.162, 3.956), (.846, 3.997), (.445, 4.021), (0, 4.028)]
FLOOR = 1.98             # 0.22 m above the vehicle's own sheet: guessed, so that the seated driver looks over the sills
LOW, HIGH = 3.00, 3.72   # the corner windows
SASH = 5.385 if not THREE_D else 5.685       # where the sliding windows begin

# --- colours ---------------------------------------------------------------------------
finish('paint', .50); finish('matt', .84); finish('plastic', .40); finish('metal', .36, .55); finish('shell', .58)
finish('print', .52, sheet=True); finish('face_air_glow', .40, sheet=True, glow=(1.0, .93, .74)); finish('face_speed_glow', .40, sheet=True, glow=(1.0, .95, .80))
finish('needle_glow', .5, glow=(.30, .05, .03)); finish('glass', .05, alpha=.05)
paint('wall', '#b9c1a6'); paint('ceiling', '#c6ccb6'); paint('door', '#b2bba0'); paint('cupboard', '#b0b99e'); paint('box', '#a8b09a'); paint('pale', '#cfd2bf')
# (Dark grey a little on the warm side: by day the sky lights it blue.)
paint('desk', '#34312d', 'shell'); paint('desk_worn', '#4c4945', 'shell'); paint('valve', '#6e7a70'); paint('casting', '#7c8780'); paint('blue', '#8fb0c4'); paint('red', '#9c1711'); paint('orange', '#b8560f')
paint('floor', '#38342c', 'matt'); paint('rib', '#211f1b', 'matt'); paint('cushion', '#1f4672', 'matt'); paint('pad', '#1a1816', 'matt'); paint('dark', '#07090a', 'matt'); paint('rubber', '#141311', 'matt'); paint('paper', '#c9c5b4', 'matt'); paint('cloth', '#8a2f22', 'matt')
paint('black', '#17191a', 'plastic'); paint('knob', '#0e1011', 'plastic'); paint('ivory', '#d8dbd2', 'plastic'); paint('diffuser', '#e6e8de', 'plastic'); paint('ink', '#0e1012', 'plastic'); paint('wood', '#8a5f35', 'plastic'); paint('shellseat', '#23508a', 'plastic')
paint('nickel', '#a9a8a0', 'metal'); paint('steel', '#c0c2c0', 'metal'); paint('alu', '#a6aaab', 'metal'); paint('brass', '#a5853f', 'metal'); paint('gun', '#5b5f60', 'metal')
ONE = (1.0, 1.0, 1.0)
paint('print', ONE, 'print'); paint('dial', ONE, 'face_air_glow'); paint('speed', ONE, 'face_speed_glow'); paint('needle', '#16100f', 'needle_glow'); paint('needle_red', '#8c140e', 'needle_glow'); paint('pane', '#e6f0ec', 'glass')
for n, c in (('c_red', '#7a120e'), ('c_green', '#125a2b'), ('c_blue', '#1b4f92'), ('c_yellow', '#b38a14'), ('horn_red', '#c03a36'), ('off_red', '#2e0c0a'), ('off_green', '#0b2113'), ('off_amber', '#33200a')): paint(n, c, 'plastic')

WHITE, INK, RED, GREEN, YELLOW, TAPE, GREY, BLACK, WORN = lin('#e3e4dc'), lin('#111314'), lin('#b3201a'), lin('#1f8a3e'), lin('#e0b41c'), lin('#d8b63c'), lin('#7c8780'), lin('#121415'), lin('#d5d7cd')
BLUE, BRASS, LED = lin('#8fb0c4'), lin('#a5853f'), lin('#57f08a')

# --- the drawings (millimetres) --------------------------------------------------------
class Sheet(kit.Sheet):
    """Drawn twice: the first time only the sizes are noted, so that the rectangles can be laid out by height."""
    def __init__(self, size, ground): super().__init__(size, ground); self.sizes = {}; self.dry = True; self.places = {}; self.finer = 1.0
    def rect(self, name, w, h, px, colour):
        if self.dry: self.cur = (0, 0, px); self.sizes[name] = (w * px, h * px); return
        px *= self.finer
        self.x, self.y = self.places[name]; self.row = 0; super().rect(name, w, h, px, colour)
    def poly(self, pts, colour):
        if not self.dry: super().poly(pts, colour)
    def arc(self, *a):
        if not self.dry: super().arc(*a)
    def text(self, *a, **k):
        if not self.dry: super().text(*a, **k)
    def lay(self):
        """As fine as the sheet allows."""
        self.finer = next(q / 100 for q in range(160, 60, -1) if any(self.fit(q / 100, way) for way in (0, 1, 2))); self.dry = False; print('SHEET %.2f times as fine' % self.finer)
    def fit(self, finer, way):
        free = [(0, 0, self.size, self.size)]; self.places = {}      # each piece goes into the free place it fills best
        for name, (w, h) in sorted(self.sizes.items(), key=lambda q: (-max(q[1]), q[0])):
            w = math.ceil(w * finer) + 9; h = math.ceil(h * finer) + 9; fits = [f for f in free if f[2] >= w and f[3] >= h]
            if not fits: return False
            f = min(fits, key=lambda q: min(q[2] - w, q[3] - h)); free.remove(f); x, y, a, b = f; self.places[name] = (x, y)
            free += [(x + w, y, a - w, h), (x, y + h, a, b - h)] if (a - w < b - h, a - w > b - h, max(a - w, 1) * h < w * max(b - h, 1))[way] else [(x + w, y, a - w, b), (x, y + h, w, b - h)]
        return True
S = kit.S = Sheet(3072, BLACK)
PIV, STEP = .185, 4.0          # the throttle's pivot under its plate, degrees from notch to notch

def clock(name, top, word, unit='kg/cm²', numbers=1, fine=5, marks=(), size=104):
    """A round white gauge, zero at the lower left, 270 degrees. Figures as large as fit: they are read from .85 m."""
    S.rect(name, size, size, 4.4, WHITE); r = 46
    S.arc(0, 0, r - .7, r, -135, 135, INK); n = top * fine; S.ticks(0, 0, r, -135, 135, n, fine * numbers, fine if numbers > 1 else 0, (8.5, 6.0, 4.0), (1.7, 1.1, .7), INK)
    for i in range(0, top + 1, numbers): a = radians(-135 + 270 * i / top); S.text(str(i), 28.5 * sin(a), 28.5 * cos(a), 11.0 if numbers > 1 else 9.6, INK, bold=.06)
    for m in marks: a = radians(-135 + 270 * m / top); s, c = sin(a), cos(a); S.poly([(37 * s, 37 * c), (46 * s - 2.2 * c, 46 * c + 2.2 * s), (46 * s + 2.2 * c, 46 * c - 2.2 * s)], RED)
    S.text(word, 0, -29, 6.4, INK, most=36, bold=.04)
    if unit: S.text(unit, 0, 13, 5.0, INK)

def speedometer():
    """The plate of the box: dial 0-160 over 240 degrees, keys below."""
    w, h, y0 = (216, 256, 42) if THREE_D else (206, 246, 40); back = lin('#1a1c1d')
    S.rect('SPEED', w, h, 3.8, back); r = 76
    if THREE_D:
        S.edge(84, 21, 1.4, lin('#3a3e40'), lin('#050706'), 1.5, 0, -52)
        for x, t in ((-86, 'STATUS'), (86, 'OVER SPEED')): S.text(t, x, 119, 4.0, WORN, most=34)
        keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 'F1', 'F2', 'MODE', 'UP', 'DOWN', 'ENTER']
        for i, t in enumerate(keys):
            x, y = -87.5 + 25 * (i % 8), -80 - 25 * (i // 8); S.box(x, y, 21, 20, YELLOW, 3); S.text(t, x, y, 6.6 if len(t) < 3 else 4.2, INK, most=18, bold=.03)
    else:
        keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 'SET', 'UP', 'DOWN', 'MODE', 'ENTER']
        for i, t in enumerate(keys):
            x, y = -78 + 39 * (i % 5), -56 - 24 * (i // 5); S.box(x, y, 33, 19, lin('#2f6cb8'), 3); S.text(t, x, y, 6.8 if len(t) < 3 else 5.0, WORN, most=28, bold=.03)
    S.rect('DIAL', 154, 154, 4.4, WHITE)
    S.arc(0, 0, r - 3.0, r - 2.3, -120, 120, INK); S.ticks(0, 0, r - 2.6, -120, 120, 80, 5, 0, (11, 6, 5.6), (1.8, 1.0, .8), INK)
    for v in range(0, 161, 10 if THREE_D else 20): a = radians(-120 + 1.5 * v); S.text(str(v), 51.5 * sin(a), 51.5 * cos(a), 8.8 if THREE_D else 12.0, INK, bold=.06, wide=.78 if THREE_D else .86)
    S.text('km/h', 0, 24, 7.0, INK)
    if not THREE_D: S.edge(48, 20, 1.6, INK, lin('#050706'), 1.5, 0, -34)

def draw():
    speedometer()
    clock('MR', 10, 'M.R.', numbers=2, marks=(8, 10)); clock('BC', 7, 'B.C.'); clock('BP', 10, 'F.P. / B.P.', numbers=2, marks=(5, 6)); clock('AFI', 15, 'AIR FLOW', '', 5, 1, (1,))
    # The load meter: zones, no figures. Its pointer turns about a point near the foot.
    S.rect('LM', 96, 96, 4.4, WHITE); y0 = -34
    for a, b, c in ((-45, 15, GREEN), (15, 27, YELLOW), (27, 45, RED)): S.arc(0, y0, 62, 70, a, b, c)
    S.arc(0, y0, 61, 62, -45, 45, INK); S.ticks(0, y0, 62, -45, 45, 15, 5, 0, (9, 5, 5), (1.4, .9, .8), INK); S.text('LOAD', 0, -2, 9, INK, bold=.05); S.text('AMPERES', 0, -14, 5.4, INK)
    S.rect('AMM', 104, 104, 3.2, WHITE); S.arc(0, 0, 45, 46, -120, 120, INK); S.ticks(0, 0, 46, -120, 120, 20, 5, 0, (10, 6, 6), (1.6, 1.0, .9), INK)
    for i, t in enumerate(('150', '75', '0', '75', '150')): a = radians(-120 + 60 * i); S.text(t, 29 * sin(a), 29 * cos(a), 6.6, INK, bold=.03)
    S.text('BATTERY', 0, -26, 6, INK); S.text('A', 0, 14, 7, INK)
    # Angled part: lamp strip, plate of the headlamp switch.
    S.rect('LEDS', 118, 27, 5.0, lin('#2a2825')); S.edge(116, 25, .5, WORN, lin('#2a2825'), 1.5); S.text('8 LED INDICATION PANEL', 0, -7.2, 4.2, WORN, most=106, bold=.03)
    S.rect('HEAD', 156, 104, 4.6, lin('#1f1d1b')); S.edge(153, 101, .6, WORN, lin('#1f1d1b'), 2); S.text('TWIN BEAM HEAD LAMP SWITCH', 0, 43.5, 5.2, WORN, most=140, bold=.03)
    for i, t in enumerate(('OFF|FRONT & REAR', 'DIM|REAR', 'DIM|FRONT', 'BRIGHT|REAR', 'BRIGHT|FRONT', 'DIM|FRONT & REAR', 'BRIGHT|FRONT & REAR')):
        a = radians(-135 + 45 * i); x, y = sin(a), cos(a); S.line(27 * x, 27 * y - 4, 32 * x, 32 * y - 4, 1.2, WORN)
        side = 'CENTER' if abs(x) < .1 else 'RIGHT' if x < 0 else 'LEFT'
        for k, q in enumerate(t.split('|')): S.text(q, 35.5 * x, 36 * y - 2 - 4.6 * k, 3.5, WORN, side, most=36, bold=.03)
    for n, t in (('t_afi', 'AFI'), ('t_bp', 'FP  BP'), ('t_mr', 'MR'), ('t_bc', 'BC'), ('t_lm', 'LM'), ('t_a9', 'A 9'), ('t_sa9', 'S A 9'), ('t_c1', 'MFPB'), ('t_c2', 'GF'), ('t_c3', 'MCB 2'), ('t_c4', 'MUSD')):
        blue = n == 't_lm'; S.rect(n, 34, 11, 4.4, lin('#2d58a4') if blue else TAPE); S.text(t, 0, 0, 8.0, WORN if blue else INK, most=30, bold=.06)
    # Throttle and reverser.
    S.rect('THR', 112, 268, 4.0, lin('#1e1d1b')); S.edge(108, 264, .7, WORN, lin('#1e1d1b'), 4); S.text('IDLE', 33, 0, 6.0, WORN, bold=.03); S.text('POWER', -40, -62, 6.4, WORN, turn=90, bold=.03); S.text('BRAKE', -40, 62, 6.4, WORN, turn=90, bold=.03)
    for i in range(1, 9): y = -PIV * tan(radians(STEP * i)) * 1000; S.line(15, y, 24, y, 1.1, WORN); S.text(str(i), 31, y, 6.4, WORN, bold=.03)
    S.poly([(-26, -26), (-22, -26), (-22, -96), (-34, -96)], WORN); S.poly([(-26, 26), (-22, 26), (-22, 96), (-34, 96)], WORN)
    S.rect('REV', 116, 100, 4.0, lin('#1e1d1b')); S.edge(113, 97, .6, WORN, lin('#1e1d1b'), 4)
    for t, y in (('FWD', 38), ('OFF', 12), ('REV', -38)): S.text(t, 42 if t != 'OFF' else 46, y, 6.4, WORN, bold=.03)
    back()

def back():
    plate, white = lin('#23282a'), WORN
    for n, words in (('b0', ['MB 1', 'MB 2', 'MFPB', 'MCPB']), ('b1', ['MCB 1', 'MCB 2', 'AGFB', 'MLB', 'MRB', 'ECB']), ('b2', ['LB 1', 'LB 2', 'FAN', 'RADIO'])):
        w = 45 * len(words); S.rect(n, w, 13, 3.2, plate)
        for i, t in enumerate(words): S.text(t, -w / 2 + 22.5 + 45 * i, 0, 5.6, white, most=40, bold=.03)
    S.rect('b3', 210, 13, 3.2, plate)
    for i, t in enumerate(('ALARM', 'START', 'STOP')): S.text(t, -70 + 70 * i, 0, 6.6, white, bold=.03)
    S.rect('ECS', 96, 118, 3.4, BRASS); S.edge(92, 114, .7, INK, BRASS, 3); S.text('ENGINE CONTROL', 0, 47, 5.6, INK, most=84); S.text('IDLE', -30, 24, 6.6, INK, bold=.03); S.text('RUN', 30, 24, 6.6, INK, bold=.03)
    S.rect('PC', 300, 176, 3.0, lin('#2a2f32')); S.edge(292, 168, .8, lin('#6d7476'), lin('#2a2f32'), 4); S.edge(230, 62, 3, lin('#101213'), lin('#04110a'), 2, -16, 42)
    for i in range(4): S.text('-- -- -- -- -- --', -16, 62 - 13.5 * i, 6.4, LED)
    for i in range(20):
        x, y = -118 + 26.5 * (i % 10), -22 - 30 * (i // 10); S.box(x, y, 22, 22, lin('#8d9698'), 3); S.text(['F1', 'F2', 'F3', 'F4', 'F5', '1', '2', '3', '4', '5', 'SHFT', 'CLR', 'DIM', 'BRT', 'ENT', '6', '7', '8', '9', '0'][i], x, y, 6.2, INK, most=18, bold=.03)
    S.rect('GOV', 196, 236, 3.0, BLUE); S.edge(190, 230, .8, INK, BLUE, 4); S.text('MICRO CONTROLLER BASED GOVERNOR', 0, 102, 6.0, INK, most=172, bold=.03); S.edge(150, 44, 3, INK, lin('#04110a'), 2, 0, 66)
    for i in range(2): S.text('-- -- -- -- --', 0, 75 - 18 * i, 8, LED)
    for x, t in ((-52, 'READY'), (52, 'SHUTDOWN')): S.text(t, x, 16, 5.6, INK, bold=.03)
    for i in range(12): x, y = -60 + 28 * (i % 4), -14 - 28 * (i // 4); S.box(x, y, 23, 21, lin('#33383b'), 3); S.text('123A456B789C'[i], x, y, 8, WORN, bold=.03)
    S.box(66, -60, 26, 36, GREEN, 3); S.text('RESET', 66, -60, 6.0, WORN, turn=90, bold=.03)
    S.rect('NOTE', 150, 100, 3.0, WHITE); S.edge(146, 96, .8, RED, WHITE, 2); S.text('CAUTION', 0, 33, 11, RED, bold=.04)
    for i, t in enumerate(('SWITCH OFF THE BATTERY', 'BEFORE OPENING THIS DOOR')): S.text(t, 0, 8 - 14 * i, 7.0, INK, most=132)
    S.text('440 V  A.C.', 0, -32, 8, RED, bold=.03)
    S.rect('CARD', 130, 180, 2.4, lin('#d9d6c6'))
    S.text('LOCO PILOT CHECK LIST', 0, 80, 6.0, INK, most=116)
    for i in range(13): S.line(-56, 66 - 11 * i, 30 + 17 * sin(i * 2.7), 66 - 11 * i, 1.6, lin('#7a786f')); S.edge(6, 6, .8, INK, lin('#d9d6c6'), 0, 56, 66 - 11 * i)

draw(); S.lay(); draw()
SHEET_PNG = os.path.join(WORK, KEY + '_sheet.png')
if '--keep-sheet' not in args or not os.path.exists(SHEET_PNG): S.render(SHEET_PNG, FAST)

room = Part('Room'); body = Part('Desk'); prints = Part('Prints'); faces = Part('Faces'); glass = Part('Glass')


# --- the room -------------------------------------------------------------------------
def between(table, x):
    if x <= table[0][0]: return table[0][1]
    for (a, b), (c, d) in zip(table, table[1:]):
        if x <= c: return b + (d - b) * (x - a) / (c - a)
    return table[-1][1]
RIDGE = ROOF[::-1]
def roof(x): return between(RIDGE, abs(x))
BEND = SIDE - .046
def ends(x, front=True): k = max(0.0, abs(x) - BEND) * .85; return FRONT - k if front else BACK + k      # the walls' corners are cut off
MIDDLE = (WINDOW[0] + WINDOW[1]) / 2; WIDE = WINDOW[1] - WINDOW[0]; TALL = HIGH - LOW
COVE = .222             # the roof comes down to the front wall over this

for front in (True, False):
    at = lambda x, z: Vector((x, ends(x, front), z)); out = -1 if front else 1
    top = [(SIDE, WALL)] + ([(1.354, WALL), (-1.354, WALL)] if front else [(x, z) for x, z in ROOF[1:]] + [(-x, z) for x, z in RIDGE[1:-1]]) + [(-SIDE, WALL)]
    room.panel(at, [(-SIDE, FLOOR), (SIDE, FLOOR)] + top, [rounded(WIDE - .002, TALL - .002, .055, s * MIDDLE, 3.36) for s in (-1, 1)], 'wall', .11, flip=not front)
    for s in (-1, 1):
        # Black rubber round the glass, through the wall.
        def ring(o, d, deep=None):
            loop = [at(u, v) for u, v in rounded(WIDE + 2 * o, TALL + 2 * o, .055 + o, s * MIDDLE, 3.36, 5)]
            return [Vector((max(-SIDE, min(SIDE, p.x)), p.y + out * d, p.z)) if deep is None else Vector((p.x, (FRONT if front else BACK) - out * deep, p.z)) for p in loop]
        room.loft([ring(.026, 0), ring(.026, .008), ring(.019, .013), ring(.000, .013), ring(-.007, .007), ring(-.007, 0, .024 if front else .020)], 'rubber', flip=not front)
for s in (-1, 1):
    side = lambda y, z: Vector((s * SIDE, y, z)); k = .039
    loop = rounded(PANE[1] - PANE[0] + .004, .724, .06, (PANE[0] + PANE[1]) / 2, 3.34)
    room.panel(side, [(BACK + k, FLOOR), (FRONT - k, FLOOR), (FRONT - k, WALL), (BACK + k, WALL)], [loop], 'wall', .11, flip=s > 0)
    ring = lambda o, d: [Vector((s * (SIDE - d), u, v)) for u, v in rounded(PANE[1] - PANE[0] + 2 * o, .72 + 2 * o, .058 + o, (PANE[0] + PANE[1]) / 2, 3.34, 5)]
    room.loft([ring(.022, 0), ring(.022, .007), ring(.016, .011), ring(.001, .011), ring(-.006, .006), ring(-.006, -.018)], 'rubber', flip=s > 0)
    # Sliding windows in bare aluminium: two sashes, one behind the other; before them the narrow fixed pane.
    X = lambda q: s * (SIDE + q)
    room.box((min(X(-.012), X(.020)), SASH - .016, 2.984), (max(X(-.012), X(.020)), SASH + .016, 3.696), 'alu', .003, 1)
    half = (SASH - PANE[0]) / 2
    for a, b, q in ((PANE[0] + .006, PANE[0] + half + .02, .012), (PANE[0] + half - .02, SASH - .014, .002)):
        lo, hi = min(X(q - .005), X(q + .005)), max(X(q - .005), X(q + .005))
        for y in (a, b - .030): room.box((lo, y, 2.988), (hi, y + .030, 3.692), 'alu', .002, 1)
        for z in (2.988, 3.662): room.box((lo, a, z), (hi, b, z + .030), 'alu', .002, 1)
    room.box((min(X(-.010), X(-.018)), SASH - .075, 3.27), (max(X(-.010), X(-.018)), SASH - .050, 3.37), 'knob', .003, 1)
    # The padded sill for the arm, a seam and stiffeners in the side sheet.
    lo, hi = min(X(0), X(-.062)), max(X(0), X(-.062))
    room.box((lo, PANE[0] + .05, 2.935), (hi, SASH + .02, 2.972), 'pad', .012, 3)
    for y in (BACK + .52, SASH + .06):
        for a, b in ((FLOOR, 2.93), (3.75, WALL - .01)): room.box((min(X(.001), X(-.018)), y - .020, a), (max(X(.001), X(-.018)), y + .020, b), 'wall', .004, 1)
# Ceiling, its slope down to the front wall, two ribs.
rows = [[Vector((x, y, z)) for x, z in [(-a, b) for a, b in ROOF] + RIDGE[1:]] for y in [BACK + (FRONT - COVE - BACK) * i / 12 for i in range(13)]]
room.loft(rows, 'ceiling', closed=False, flip=True)
low = [Vector((max(-1.354, min(1.354, p.x)) if abs(p.x) < SIDE - .001 else p.x, ends(p.x), WALL)) for p in rows[-1]]
# (Its middle hangs a centimetre: the vehicle's own sheet comes through a straight slope on the left.)
room.loft([rows[-1], [a.lerp(b, .5) - Vector((0, 0, .012)) for a, b in zip(rows[-1], low)], low], 'ceiling', closed=False, flip=True)
for y in (BACK + .78, FRONT - .62):
    line = [(-a, b) for a, b in ROOF[1:]] + RIDGE[1:-1]
    room.loft([[Vector((x, y + p, z + q)) for x, z in line] for p, q in ((-.022, .002), (-.022, -.030), (.022, -.030), (.022, .002))], 'ceiling', closed=False, flip=True)
room.panel(lambda x, y: Vector((x, y, FLOOR)), [(-SIDE, BACK + .04), (-BEND, BACK), (BEND, BACK), (SIDE, BACK + .04), (SIDE, FRONT - .04), (BEND, FRONT), (-BEND, FRONT), (-SIDE, FRONT - .04)], [], 'floor', .13)
for i in range(16): room.box((-.42, BACK + .36 + i * .078, FLOOR - .002), (1.0, BACK + .384 + i * .078, FLOOR + .004), 'rib', .0015, 1)

def ahead(x, y, z): return Frame((x, y, z), (1, 0, 0), (0, 0, 1))        # its front looks back, at the driver
def behind(x, y, z): return Frame((x, y, z), (-1, 0, 0), (0, 0, 1))      # its front looks ahead
def sideways(s, y, z, x=SIDE): return Frame((s * x, y, z), (0, -s, 0), (0, 0, 1))      # on a side wall, its front into the cab
def hasp(fr):
    room.block(fr, .085, .024, .004, 'gun', .001, 1); room.tube([fr.p(.020, -.009, .004), fr.p(.020, -.009, .018), fr.p(.020, .009, .018), fr.p(.020, .009, .004)], .0032, 'steel', 6); room.block(fr.sub(.020, -.026, .008), .026, .030, .012, 'brass', .004, 2)
def hinges(fr, w, h, way):
    for y in (-h * .36, h * .36): g = fr.sub(way * w / 2, y, .014); room.rod(g.p(0, -.04, .004), g.p(0, .04, .004), .0075, .0075, 'gun', 10); room.block(g.sub(-way * .022), .036, .070, .004, 'gun', .001, 1)
def latch(fr): room.block(fr, .030, .070, .010, 'gun', .003, 1); room.block(fr.sub(0, 0, .010), .010, .050, .014, 'knob', .003, 1)
def leaf(fr, w, h, way=-1, mat='door'):
    """A steel cupboard door with a folded edge."""
    room.block(fr, w, h, .016, mat, .005, 2); room.quad(fr, w - .012, h - .012, mat, None, .0163, 8); hinges(fr, w, h, way)

# Front wall: the solid middle with its doors into the short hood.
Y = FRONT - .001
for x, w in ((-.255, .47), (.255, .47)): leaf(ahead(x, Y, 2.80), w, 1.36, -1 if x < 0 else 1)
for x, y, w, h in ((0, 0, .040, 1.369), (-.515, 0, .040, 1.44), (.515, 0, .040, 1.44), (0, .705, .989, .040), (0, -.705, .989, .040)): room.block(ahead(x, Y, 2.80).sub(0, y), w, h, .012, 'wall', .003, 1)
for z in (.36, -.36): hasp(ahead(0, Y, 2.80).sub(0, z, .016))
for i in range(9): room.block(Frame((.255, Y - .016, 2.36 + .026 * i), (1, 0, 0), (0, .5, .87)), .30, .020, .003, 'door', .001, 1)
prints.quad(ahead(-.255, Y - .0168, 3.18), .150, .100, 'print', 'NOTE')
# Pipes and cables between doors and window, the wiper's motor above the glass with its hose and small valve.
for x, r, m in ((-.585, .011, 'wall'), (-.625, .008, 'gun')):
    room.tube([(x, Y - .020, 2.95), (x, Y - .020, WALL - .02)], r, m, 8)
    for z in (3.30, 3.62): room.block(ahead(x, Y, z), .046, .018, .034, 'gun', .003, 1)
for s in (-1, 1):
    x = s * (MIDDLE - .02); u = s * (WINDOW[0] - .065); room.block(ahead(x, Y, 3.800), .13, .066, .055, 'casting', .010, 2); room.lathe(ahead(x, Y - .055, 3.800), [(.024, 0), (.024, .012), (.018, .018), (0, .019)], 'gun', 18)
    room.bent([(x - s * .055, Y - .030, 3.800), (u, Y - .030, 3.800), (u, Y - .018, 3.40), (u, Y - .018, 3.23)], .0055, 'rubber', 8)
    g = ahead(u, Y, 3.205); room.block(g, .040, .055, .030, 'brass', .006, 2); room.lathe(g.sub(0, 0, .030), [(.006, 0), (.006, .014), (.017, .015), (.017, .024), (.012, .028)], 'knob', 16)

# On the assistant's side: hand brake wheel, a hung box.
c = ahead(.800, Y - .002, 2.70); room.block(c, .20, .26, .060, 'box', .012, 2); room.lathe(c, [(.050, .058), (.046, .085), (.024, .090), (.024, .150)], 'gun', 24)
w = c.sub(0, 0, .142); R = .205
room.tube([w.p(R * cos(2 * pi * i / 36), R * sin(2 * pi * i / 36), .030) for i in range(36)], .0125, 'pale', 8, closed=True)
for i in range(5): a = 2 * pi * i / 5 + .3; room.tube([w.p(.030 * cos(a), .030 * sin(a), .010), w.p(.11 * cos(a), .11 * sin(a), .008), w.p(R * cos(a), R * sin(a), .030)], .0095, 'pale', 8)
room.lathe(w, [(.038, 0), (.038, .018), (.028, .026), (0, .027)], 'pale', 20); g = w.sub(R * .82, R * .57, .030); room.rod(g.p(0, 0, 0), g.p(0, 0, .080), .013, .015, 'pale', 14)
room.box((.755, Y - .030, FLOOR), (.845, Y, 2.57), 'box', .006, 1)
g = ahead(.80, Y, 3.40); room.block(g, .26, .20, .075, 'pale', .008, 2); room.block(g.sub(0, .07, .075), .245, .003, .002, 'gun', 0, 1); room.block(g.sub(0, -.015, .075), .100, .100, .0014, 'c_green', .0005, 1); room.block(g.sub(0, -.015, .0764), .060, .018, .0016, 'ivory', .0005, 1); room.block(g.sub(0, -.015, .0764), .018, .060, .0018, 'ivory', .0005, 1)

# Doors at the rear of both sides.
for s in (-1, 1):
    w = PANE[0] - .045 - (BACK + .06); y = BACK + .06 + w / 2; c = sideways(s, y, (FLOOR + 3.70) / 2); h = 3.70 - FLOOR - .03
    for k in (-1, 1): room.block(c.sub(k * (w / 2 + .006)), .022, h + .03, .014, 'wall', .003, 1)
    room.block(c, w - .010, h, .008, 'door', .003, 1); room.quad(c, w - .02, h - .02, 'door', None, .0082, 10); room.block(c.sub(0, -.15, .008), w - .12, h * .5, .004, 'door', .002, 1)
    g = c.sub(s * -.10, .02, .008); room.block(g, .036, .13, .006, 'gun', .002, 1); room.rod(g.p(0, .02, 0), g.p(0, .02, .036), .008, .008, 'steel', 10); room.block(g.sub(s * .035, .02, .028), .095, .016, .012, 'steel', .004, 1)
    room.bent([(s * SIDE, PANE[0] - .020, 2.36), (s * (SIDE - .045), PANE[0] - .020, 2.38), (s * (SIDE - .045), PANE[0] - .020, 2.86), (s * SIDE, PANE[0] - .020, 2.88)], .010, 'steel', 8)


# --- behind the driver: the electrical cupboard -------------------------------------------
DEEP, HALF = .235, .985; Y = BACK + DEEP
top = lambda x: roof(x) - .035
line = [(-HALF, FLOOR), (HALF, FLOOR), (HALF, top(HALF)), (.5, top(.5)), (0, top(0)), (-.5, top(.5)), (-HALF, top(HALF))]
room.panel(lambda x, z: Vector((x, Y, z)), line, [], 'cupboard', .13, flip=True)
for a, b in zip(line, line[1:] + line[:1]): room.add([(a[0], BACK, a[1]), (b[0], BACK, b[1]), (b[0], Y, b[1]), (a[0], Y, a[1])], [(0, 1, 2, 3)], 'cupboard')
for i in range(4):
    x = -.7275 + .485 * i; c = behind(x, Y, 0); a = lambda u: top(x - u) - .055; way = 1 if i % 2 else -1
    room.slab(c, [(-.230, 3.300), (.230, 3.300), (.230, a(.230)), (0, a(0)), (-.230, a(-.230))], 0, .016, 'door', .004)
    g = behind(x, Y, 3.55); hinges(g, .462, .45, way); latch(g.sub(-way * .19, -.02, .016))
    c = behind(x, Y, 2.48); leaf(c, .462, .90, way); latch(c.sub(-way * .19, .05, .016))
    if i in (1, 2):
        for j in range(8): room.block(Frame(c.p(0, -.30 + .030 * j, .016), c.r, c.u * .87 + c.n * .5), .30, .024, .003, 'door', .001, 1)
prints.quad(behind(-.2425, Y + .0167, 2.72), .150, .100, 'print', 'NOTE')
K = behind(0, Y, 3.115); room.block(K, 1.95, .245, .012, 'box', .004, 1); K = K.sub(0, 0, .012)
def breaker(q, fr, on=True):
    """A black miniature breaker with its lever."""
    q.block(fr, .024, .062, .022, 'black', .003, 1); q.block(fr.sub(0, .009 if on else -.009, .020), .011, .020, .013, 'knob', .002, 1); q.quad(fr.sub(0, -.022), .013, .005, 'ivory', None, .0222)
for name, u, n in (('b0', -.655, 4), ('b1', -.450, 6), ('b2', .565, 4)):
    prints.quad(K.sub(u, -.062), .045 * n, .013, 'print', name, .0006)
    for i in range(n): breaker(body, K.sub(u - .045 * (n - 1) / 2 + .045 * i, -.012), (i * 3 + n) % 7 != 0)
g = K.sub(-.860, .020); body.lathe(g, [(.056, 0), (.056, .012), (.052, .018), (.045, .018), (.044, .010)], 'black', 28, False); faces.disc(g, .0445, 'dial', 'AMM', .010, 28); needle(body, g.sub(0, 0, .0125), .034, 'ink', .008, .003, .005)
prints.quad(K.sub(-.225, -.062), .210, .013, 'print', 'b3', .0006)
for u, c in ((-.295, 'c_yellow'), (-.225, 'c_green'), (-.155, 'c_red')): body.bezel(K.sub(u, -.010), .0140, 'steel', 18); body.lathe(K.sub(u, -.010), [(.0135, .004), (.0135, .013), (.011, .016), (0, .0165)], c, 18)
g = K.sub(-.020, 0); prints.quad(g, .096, .118, 'print', 'ECS', .0008); body.lathe(g.sub(0, -.012), [(.027, 0), (.025, .012), (.020, .015)], 'black', 24); body.block(g.sub(0, -.012, .015).sub(turn=-35), .014, .062, .020, 'knob', .004, 2)
g = K.sub(.245, 0); body.block(g, .306, .182, .030, 'black', .005, 1); prints.quad(g, .300, .176, 'print', 'PC', .0303, 4)
g = K.sub(.815, .0); body.block(g, .200, .240, .062, 'blue', .006, 2); prints.quad(g, .196, .236, 'print', 'GOV', .0623, 4)
for u, c in ((-.052, 'off_green'), (.052, 'off_red')): body.button(g.sub(u, .032, .062), c, .0065, 'steel', 12)
# Alarm bell at the corner, an extinguisher.
room.lathe(behind(HALF - .10, Y + .016, roof(HALF) - .13), [(.012, 0), (.012, .014), (.055, .016), (.054, .026), (.040, .040), (.016, .048), (0, .049)], 'steel', 28)
c = (-HALF - .085, BACK + .085, FLOOR); room.lathe(lying(*c), [(.055, 0), (.062, .008), (.062, .40), (.050, .44), (.020, .465), (.020, .49)], 'red', 24); room.block(lying(c[0], c[1], c[2] + .485), .030, .095, .024, 'knob', .004); room.tube([(c[0], c[1] + .03, c[2] + .495), (c[0] - .055, c[1] + .055, c[2] + .43), (c[0] - .058, c[1] + .06, c[2] + .12)], .008, 'rubber', 8)


# --- the desk --------------------------------------------------------------------------
TOP, RIM = 2.720, 2.945                      # the desk's top, the panel's upper edge
LEAN = .105                                  # the panel leans back by this over its height
TILT = math.atan2(LEAN, RIM - TOP); INNER = -.455
PLAN = [(-SIDE + .004, .260), (-.765, .260), (-.630, .395), (INNER, .395)]      # the panel's foot, from the window to the inner end
NEAR = .680; LEG = .860
def xy(p): return Vector((p[0], FRONT - p[1]))
def offset(path, o):
    """A line in plan moved by o to its right (towards the driver), its corners mitred."""
    out = []
    for i, p in enumerate(path):
        n = []
        if i: d = (p - path[i - 1]).normalized(); n.append(Vector((d.y, -d.x)))
        if i + 1 < len(path): d = (path[i + 1] - p).normalized(); n.append(Vector((d.y, -d.x)))
        m = (n[0] + n[-1]).normalized(); out.append(p + m * (o / max(.3, m.dot(n[0]))))
    return out
def soften(path, radius, n=4):
    out = [path[0]]
    for i, (a, k, b) in enumerate(zip(path, path[1:], path[2:])):
        r = radius[i] if isinstance(radius, tuple) else radius; u = k + (a - k).normalized() * min(r, (a - k).length * .45); v = k + (b - k).normalized() * min(r, (b - k).length * .45)
        out += [u.lerp(k, t / n).lerp(k.lerp(v, t / n), t / n) for t in range(n + 1)]
    return out + [path[-1]]
def cut(path, size=.10):
    out = [path[0]]
    for a, b in zip(path, path[1:]): n = max(1, round((b - a).length / size)); out += [a.lerp(b, i / n) for i in range(1, n + 1)]
    return out
def level(points, z): return [Vector((p.x, p.y, z)) for p in points]

def desk(live):
    """One of the two desks. Live: what moves is a node of its own; else it stands in the desk's mesh."""
    D, P_, F_, G_ = (body, prints, faces, glass) if live else (Part('Desk_2'), Part('Prints_2'), Part('Faces_2'), None)
    seg = lambda n: n if live else max(8, int(n * .6))
    part = lambda name, fr: Part(name, fr) if live else D
    foot = cut(soften([xy(p) for p in PLAN], (.012, .046), 6), .09)
    # The panel, the thick round lip over it, the shelf behind up to the wall.
    D.loft([level(offset(foot, -LEAN * i / 5), TOP + (RIM - TOP) * i / 5) for i in range(6)], 'desk', closed=False)
    lip = [(-.103, RIM - .004), (-.072, RIM - .002), (-.050, RIM + .006), (-.042, RIM + .018), (-.044, RIM + .031), (-.056, RIM + .042), (-.078, RIM + .047), (-.104, RIM + .047)]
    rows = [level(offset(foot, o), z) for o, z in lip]; D.loft(rows[:4], 'desk', closed=False); D.loft(rows[3:5], 'desk_worn', closed=False); D.loft(rows[4:], 'desk', closed=False)
    back = [Vector((p.x, FRONT - .001, RIM + .047)) for p in rows[-1]]; back[0].y = ends(back[0].x) - .001
    D.loft([[a.lerp(b, t) for a, b in zip(rows[-1], back)] for t in (0, .5, 1)], 'desk', closed=False)
    # The top with its rounded near edge, down the inner side.
    edge = cut(soften([xy(p) for p in ((-SIDE + .004, NEAR), (-.700, NEAR), (-.700, LEG), (INNER, LEG), (INNER, .395))], .035), .12)
    r = .016; near_ = [p for p in offset(edge, -r) if p.y < FRONT - .40]
    D.panel(lambda x, y: Vector((x, y, TOP)), [tuple(p) for p in near_] + [(INNER - r, FRONT - .395)] + [tuple(p) for p in foot[::-1] if p.x < INNER - r - .004], [], 'desk', .075)
    D.loft([level(offset(edge, o), z) for o, z in ((-.05, TOP - .058), (-.006, TOP - .058), (0, TOP - .050), (0, TOP - r))], 'desk', closed=False)
    D.loft([level(offset(edge, -r + r * sin(a)), TOP - r + r * cos(a)) for a in (pi / 2, pi / 3, pi / 6, 0)], 'desk_worn', closed=False)
    # The inner side of the raised part, the cabinet under the short arm, the open place for the feet.
    q = [(FRONT, TOP - .06), (FRONT, RIM + .047)] + [(w[-1].y, w[-1].z) for w in rows[::-1]] + [(FRONT - .395, TOP), (FRONT - .395, TOP - .06)]
    D.add([(INNER, y, z) for y, z in q], [tuple(range(len(q)))], 'desk')
    D.box((-.690, FRONT - LEG + .015, FLOOR), (INNER - .006, FRONT - .001, TOP - .052), 'desk', .005, 1); D.box((-.685, FRONT - LEG + .025, FLOOR), (INNER - .002, FRONT - .001, FLOOR + .06), 'rubber', .002, 1)
    D.box((-SIDE + .001, FRONT - .235, FLOOR), (-.69, FRONT - .225, TOP + .02), 'desk', 0, 1); D.box((-SIDE + .001, FRONT - .60, FLOOR), (-SIDE + .035, FRONT - .235, TOP - .03), 'desk', .003, 1)
    c = ahead((-.690 + INNER - .006) / 2, FRONT - LEG + .015, FLOOR + .38); D.block(c, .205, .58, .008, 'desk', .003, 1); D.lathe(c.sub(-.075, .05, .008), [(.010, 0), (.010, .006), (.007, .009)], 'nickel', 12)
    D.rod((-1.30, FRONT - .31, FLOOR + .13), (-.70, FRONT - .31, FLOOR + .13), .016, .016, 'gun', 12)

    fronts = lambda x, y=0.0: board((x, FRONT - .260 + LEAN / 2, (TOP + RIM) / 2), 0, TILT).sub(0, y)
    m = (xy(PLAN[1]) + xy(PLAN[2])) / 2; h = LEAN / 2; angled = board((m.x + h * sin(radians(45)), m.y + h * cos(radians(45)), (TOP + RIM) / 2), radians(-45), TILT)
    tape = lambda fr, name: P_.quad(fr, .034, .011, 'print', name, .0006)

    # Five gauges in one row.
    def gauge(fr, rect):
        D.lathe(fr, [(.0555, 0), (.0555, .006), (.0535, .010), (.0480, .0115), (.0462, .0105), (.0460, .0030)], 'black', seg(36), False)
        for t in (45, 135, 225, 315) if live else (): D.screw(fr.sub(.0515 * cos(radians(t)), .0515 * sin(radians(t)), .0098), .0026, t)
        F_.disc(fr, .0462, 'dial', rect, .0032, seg(44))
        if live: G_.lathe(fr, [(.0460, .0095)], 'pane', 32)
        return fr.sub(0, 0, .0052)
    up, tag = .012, -.060
    g = gauge(fronts(-1.318, up), 'AFI'); n = part('Needle_afi', g); needle(n, g, .036, 'needle_red', .010, .0024, .0050, 0, 135, .0006); D.lathe(g, [(.0065, .001), (.0065, .004), (0, .0045)], 'brass', 14); tape(fronts(-1.318, tag), 't_afi')
    g = gauge(fronts(-1.198, up), 'BP'); n = part('Needle_fp', g); needle(n, g, .031, 'needle_red', .010, .0026, .0050, 0, 137, .0006); g = g.sub(0, 0, .0018); n = part('Needle_bp', g); needle(n, g, .036, 'needle', .010, .0026, .0046, 0, 133, .0006); tape(fronts(-1.198, tag), 't_bp')
    g = gauge(fronts(-1.078, up), 'MR'); n = part('Needle_mr', g); needle(n, g, .036, 'needle', .010, .0026, .0050, 0, 135, .0006); tape(fronts(-1.078, tag), 't_mr')
    g = gauge(fronts(-.958, up), 'BC'); n = part('Needle_bc', g); needle(n, g, .036, 'needle', .010, .0026, .0050, 0, 135, .0006); tape(fronts(-.958, tag), 't_bc')
    f = fronts(-.838, up)
    for x, y, w, hh in ((-.050, 0, .010, .110), (.050, 0, .010, .110), (0, .050, .0902, .010), (0, -.050, .0902, .010)): D.block(f.sub(x, y), w, hh, .017, 'black', .002, 1)
    F_.quad(f, .092, .092, 'dial', 'LM', .0040); g = f.sub(0, -.0326, .0075); n = part('Needle_load', g); needle(n, g, .060, 'needle', .010, .0026, .0060, 0, 0 if live else 45, .0006); D.block(f.sub(0, -.038, .0100), .090, .016, .0030, 'black', .001, 1)
    if live: G_.quad(f, .090, .090, 'pane', None, .0145)
    tape(fronts(-.838, tag), 't_lm')

    # The angled part: lamp strip, four breakers behind guards, the headlamp switch.
    f = angled.sub(0, .068); P_.slab(f.sub(.026, 0), rounded(.116, .026, .002, n=2), 0, .003, 'black', .0006, 'print', 'LEDS')
    for i in range(8): D.lathe(f.sub(-.0265 + .015 * i, .0040, .003), [(.0032, 0), (.0032, .0022), (.0020, .0036), (0, .0040)], ('off_green', 'off_red', 'off_amber')[(0, 1, 1, 2, 1, 2, 1, 0)[i]], 10)
    D.button(f.sub(-.0735, 0), 'c_green', .0068, 'steel', 14); D.button(f.sub(-.0500, 0), 'off_amber', .0056, 'steel', 14)
    for i, t in enumerate(('t_c1', 't_c2', 't_c3', 't_c4')):
        g = angled.sub(-.066 + .044 * i, .022); D.block(g, .020, .046, .014, 'black', .002, 1); D.block(g.sub(0, .006, .012), .010, .017, .014, 'knob', .002, 1)
        for a in (-1, 1): D.block(g.sub(a * .0145, 0), .003, .046, .025, 'gun', .001, 1)
        P_.quad(g.sub(0, -.0305), .031, .0085, 'print', t, .0007)
    f = angled.sub(0, -.062); P_.slab(f, rounded(.150, .098, .003, n=2), 0, .0025, 'black', .0006, 'print', 'HEAD')
    g = f.sub(0, -.004, .0025); D.lathe(g, [(.0215, 0), (.0205, .006), (.0160, .008)], 'knob', seg(28)); n = part('Switch_headlamp', g); a = g.sub(turn=135)      # at rest its mark points at OFF
    n.lathe(a, [(.0150, .007), (.0150, .013), (.0130, .015)], 'knob', seg(24)); n.block(a.sub(0, .004, .012), .0125, .050, .018, 'knob', .0040, 2); n.quad(a.sub(0, .020), .0022, .014, 'ivory', None, .0302)
    # The last piece of the panel: a blank plate, a socket.
    f = board(((PLAN[2][0] + INNER) / 2 + .012, FRONT - .395 + LEAN / 2, (TOP + RIM) / 2), 0, TILT); D.block(f.sub(0, .030), .115, .080, .003, 'desk_worn', .001, 1)
    for a in (-1, 1):
        for b in (-1, 1): D.screw(f.sub(a * .050, .030 + b * .032, .003), .0036, 40 * a + b * 25)
    D.lathe(f.sub(0, -.062), [(.021, 0), (.021, .008), (.017, .012), (.012, .012), (.012, .002), (0, .002)], 'knob', seg(20))

    # Brake valves: a grey-green body in the desk top, an upright lever with a collar.
    for name, x, label in (('Handle_a9', -1.310, 't_a9'), ('Handle_sa9', -1.195, 't_sa9')):
        b = lying(x, FRONT - .475, TOP); D.lathe(b, [(.058, 0), (.058, .006), (.050, .010), (.045, .012), (.045, .058), (.041, .066), (.026, .070)], 'valve', seg(36))
        for t in range(6) if live else (): D.hexagon(b.sub(.0515 * cos(radians(60 * t)), .0515 * sin(radians(60 * t)), .006), .0042, .004)
        P_.quad(Frame(b.p(0, -.0462, .036), (1, 0, 0), (0, 0, 1)), .034, .011, 'print', label, .0004)
        g = b.sub(0, 0, .062); q = part(name, g); t = radians(26); u = Vector((0, -sin(t), cos(t))); s_ = lambda r_: g.c + u * r_      # at rest it leans to the driver
        q.lathe(Frame(g.p(-.020), (0, 1, 0), (0, 0, 1)), [(.019, 0), (.021, .003), (.021, .037), (.019, .040)], 'valve', seg(24)); q.rod(g.p(-.0201), g.p(-.020), .019, .019, 'valve', seg(24))
        q.rod(s_(.010), s_(.100), .0085, .0070, 'gun', seg(16)); q.rod(s_(.082), s_(.092), .0135, .0135, 'nickel', seg(18)); q.lathe(Frame(s_(.092), (1, 0, 0), (0, cos(t), sin(t))), [(.0100, 0), (.0125, .004), (.0135, .030), (.0125, .066), (.0085, .074), (0, .0755)], 'knob', seg(20))

    # Throttle: a raised plate, a slot towards the driver, wide in the middle; a cranked bright stem.
    t = lying(-.945, FRONT - .478, TOP); D.slab(t, rounded(.116, .272, .010), 0, .016, 'desk_worn', .003); P_.slab(t, rounded(.110, .266, .008), .015, .0175, 'black', .0005, 'print', 'THR'); t = t.sub(0, 0, .0175)
    slot = [(.006, .105), (.0085, .02), (.013, .010), (.013, -.010), (.0085, -.02), (.0085, -.125)]; slot += [(-a, b) for a, b in slot[::-1]]; D.add([t.p(a, b, .0004) for a, b in slot[::-1]], [tuple(range(len(slot)))], 'dark')
    g = t.sub(0, 0, -PIV); q = part('Handle_throttle', g)       # turns below the desk; upright at idle, towards the driver for power
    q.tube([g.p(0, 0, PIV - .004), g.p(0, 0, PIV + .040), g.p(-.004, .002, PIV + .062), g.p(-.022, .006, PIV + .092), g.p(-.026, .007, PIV + .108), g.p(-.026, .007, PIV + .118)], .0075, 'steel', seg(12))
    q.lathe(Frame(g.p(-.026, .007, PIV + .110), (1, 0, 0), (0, 1, 0)), [(.0080, 0), (.0140, .003), (.0165, .012), (.0150, .034), (.0170, .062), (.0180, .078), (.0150, .092), (.0080, .098), (0, .099)], 'knob' if THREE_D else 'wood', seg(22))
    # Reverser: a level lever with a ball on an upright pin in a round well.
    v = lying(-.790, FRONT - .520, TOP); P_.slab(v.sub(.012, 0), rounded(.112, .096, .008), 0, .004, 'black', .0008, 'print', 'REV'); D.lathe(v.sub(-.020, 0, .004), [(.030, 0), (.030, .010), (.026, .013), (.020, .012), (.018, .002)], 'gun', seg(28), False); D.lathe(v.sub(-.020, 0, .004), [(.018, .003), (0, .003)], 'dark', 16)
    g = v.sub(-.020, 0, .006); q = part('Handle_reverser', g); q.lathe(g, [(.0095, 0), (.0095, .030), (.0125, .032), (.0125, .046), (.0090, .049), (0, .050)], 'steel', seg(20)); q.rod(g.p(.006, 0, .039), g.p(.066, 0, .043), .0062, .0052, 'steel', seg(12)); q.ball(g.p(.074, 0, .0436), .0125, 'knob', seg(18), 10)
    # Horn: two buttons side by side near the edge.
    v = lying(-.805, FRONT - .632, TOP); D.block(v, .088, .046, .012, 'desk_worn', .004, 1); n = part('Button_horn', v.sub(0, 0, .012))
    for a in (-1, 1): g = v.sub(a * .020, 0, .012); D.lathe(g, [(.0165, 0), (.0165, .004), (.0145, .006), (.0135, .004)], 'steel', seg(20), False); n.lathe(g, [(.0130, .001), (.0130, .011), (.0110, .0135), (0, .0140)], 'horn_red', seg(20))

    # The speedometer in its box, standing on the shelf at the inner end, turned to the driver.
    W, H = (.224, .264) if THREE_D else (.214, .254); s = board((-.612, FRONT - (.200 if live else .350), RIM + .062 + H / 2), radians(-38), radians(6)); shell = 'black' if THREE_D else 'casting'
    D.block(s.sub(0, 0, -.115), W, H, .115, shell, .007, 2)
    for a in (-1, 1): D.block(Frame(s.p(a * .070, -H / 2 + .004, -.060), s.r, s.n), .024, .070, .022, 'gun', .002, 1)
    for a, b, w, hh in ((-1, 0, .007, H), (1, 0, .007, H), (0, 1, W - .0142, .007), (0, -1, W - .0142, .007)): D.block(s.sub(a * (W / 2 - .0035), b * (H / 2 - .0035), -.004), w, hh, .0075, shell, .002, 1)
    P_.quad(s, W - .012, H - .012, 'print', 'SPEED', .0010, 10); y0 = .042 if THREE_D else .040; k = (W - .012) / (.216 if THREE_D else .206); dial = s.sub(0, y0 * k, .0010)
    D.lathe(dial, [(.0805, 0), (.0805, .0060), (.0785, .0078), (.0755, .0072), (.0745, .0002)], 'black', seg(48), False)
    if live: G_.lathe(dial, [(.0755, .0060)], 'pane', 40)
    F_.disc(dial, .0755, 'speed', 'DIAL', .0006, seg(48)); g = dial.sub(0, 0, .0030); n = part('Needle_speed', g); needle(n, g, .062, 'needle', .016, .0044, .0090, 0, 0 if live else 120, .0010)
    if live: a = s.sub(0, -.052 * k, .0016) if THREE_D else dial.sub(0, -.034 * .98, .0014); n = Part('Screen_speed', a); n.quad(a, *((.0780, .0170) if THREE_D else (.0430, .0160)), 'dark')
    if THREE_D:
        for a, c in ((-1, 'off_green'), (1, 'off_red')): D.button(s.sub(a * .086, .106, .0010), c, .0050, 'steel', 12)
    else:
        for a in (-1, 1): D.tube([s.p(a * .05, -H / 2 + .01, -.09), s.p(a * .055, -H / 2 - .030, -.075), s.p(a * .070, -H / 2 - .055, -.030), s.p(a * .085, -H / 2 - .066, -.050)], .0075, 'rubber', 8)
    for a in (-1, 1): D.bent([s.p(a * .03 + .05, .02, -.110), (-.505 + a * .012, FRONT - .035, RIM + .19), (-.505 + a * .012, FRONT - .030, RIM + .04)], .007, 'rubber', 8)

    if live:       # what lies about: a check list in a clip, a walkie-talkie
        g = lying(-.575, FRONT - .690, TOP, -7); D.block(g, .150, .215, .004, 'wood', .002, 1); P_.quad(g.sub(0, -.006), .130, .180, 'print', 'CARD', .0048); D.block(g.sub(0, .098, .004), .070, .018, .010, 'steel', .003, 1)
        g = lying(-.535, FRONT - .490, TOP, 12); D.block(g, .056, .110, .030, 'knob', .006, 2); D.block(g.sub(0, .028, .030), .036, .024, .001, 'casting', .0004, 1); D.rod(g.p(.018, .050, .015), g.p(.018, .085, .045), .0055, .0040, 'knob', 10)
        for i in range(4): D.block(g.sub(0, -.006 - .010 * i, .030), .036, .004, .0008, 'dark', 0, 1)
    else:          # turned about to the other end of the room
        for q in (D, P_, F_): q.v = [Vector((-p.x, FRONT + BACK - p.y, p.z)) for p in q.v]
desk(True); desk(False)


# --- seats, lamp, fans ------------------------------------------------------------------
def seat(x, y, way, z=FLOOR):
    """A high shell chair on a swivel foot; way 1 looks ahead."""
    f = Frame((x, y, z), (way, 0, 0), (0, way, 0))
    room.lathe(f, [(.17, 0), (.17, .012), (.050, .030), (.040, .045), (.040, .25), (.055, .255), (.055, .37), (.10, .385)], 'gun', 24); room.tube([f.p(.06, .02, .33), f.p(.20, .05, .31), f.p(.25, .06, .32)], .007, 'steel', 8); room.ball(f.p(.255, .06, .322), .014, 'knob', 12, 8)
    def shell(o):
        rows = []
        for v, u_, w, dip in ((.235, .395, .20, .0), (.20, .415, .235, .012), (.05, .430, .245, .028), (-.10, .435, .240, .030), (-.185, .455, .230, .028), (-.225, .52, .222, .032), (-.250, .66, .222, .040), (-.275, .82, .215, .040), (-.300, .98, .190, .030), (-.312, 1.06, .150, .020), (-.316, 1.095, .09, .012)):
            back = v < -.19; row = []
            for i in range(9): t = -1 + i / 4; b = dip * abs(t) ** 2.4 * 1.6; row.append(f.p(t * w, v + (b if back else 0) - (o if back else 0), u_ + (0 if back else b) - (0 if back else o)))
            rows.append(row)
        return rows
    a, b = shell(0), shell(.012); room.loft(a, 'shellseat', closed=False, flip=True); room.loft(b, 'shellseat', closed=False)
    room.tube([r[0] for r in a] + a[-1][1:-1] + [r[-1] for r in a[::-1]] + a[0][1:-1][::-1], .0085, 'shellseat', 6, closed=True)
    room.block(f.sub(0, .02, .432), .37, .36, .040, 'cushion', .018, 3)
    g = Frame(f.p(0, -.262, .745), -f.r, f.n - f.u * .155); room.block(g, .335, .42, .040, 'cushion', .015, 3)
seat(-1.02, FRONT - 1.08, 1); seat(1.00, BACK + 1.10, 1)
c = Frame((0, (FRONT + BACK) / 2, roof(0) + .001), (1, 0, 0), (0, -1, 0)); room.lathe(c, [(.125, 0), (.125, .020), (.112, .030), (.104, .026)], 'alu', 32, False); room.lathe(c, [(.106, .022), (.090, .044), (.050, .056), (0, .060)], 'diffuser', 32)

def fan(at, towards, foot, r=.135):
    n = (Vector(towards) - Vector(at)).normalized(); s_ = Vector((0, 0, 1)).cross(n).normalized(); f = Frame(at, s_, n.cross(s_))
    room.lathe(f, [(0, -.085), (.034, -.083), (.040, -.074), (.040, -.012), (.030, .0)], 'knob', 20)
    for i in range(3):
        a = 2 * pi * i / 3; v = []
        for k in range(5): q = .024 + (r - .040) * k / 4; w = .50 - .05 * k; v += [f.p(q * cos(a - w), q * sin(a - w), .004), f.p(q * cos(a + w), q * sin(a + w), .026)]
        g = [(2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2) for k in range(4)]; room.add(v, g, 'gun', None, True); room.add(v, [q[::-1] for q in g], 'gun', None, True)
    room.lathe(f, [(.026, -.002), (.026, .030), (.018, .036), (0, .037)], 'knob', 16)
    circle = lambda q, h, n=26: [f.p(q * cos(2 * pi * i / n), q * sin(2 * pi * i / n), h) for i in range(n)]
    for q, h, t in ((r, .012, .0032), (r * .76, .044, .0014), (r * .50, .050, .0014)): room.tube(circle(q, h), t, 'nickel', 4, closed=True)
    for i in range(16): a = 2 * pi * i / 16; room.tube([f.p(q * cos(a), q * sin(a), h) for q, h in ((.034, .052), (r * .7, .046), (r * .96, .030), (r, .010), (r * .8, -.030), (.036, -.055))], .0013, 'nickel', 3, False)
    a, b = f.p(0, 0, -.06), Vector(foot); room.tube([a, a.lerp(b, .5) + Vector((0, 0, .01)), b], .009, 'knob', 8); room.block(Frame(foot, (1, 0, 0), (0, 0, 1)), .070, .070, .012, 'knob', .003, 1)
fan((-.80, FRONT - .165, 3.655), (-1.08, FRONT - 1.05, 3.20), (-.80, FRONT - .001, 3.70)); fan((.80, FRONT - .165, 3.66), (.95, FRONT - 1.05, 3.20), (.80, FRONT - .001, 3.735))
# A steel pipe with a switch for lamp and fan.
room.bent([(-.44, FRONT - .02, WALL - .010), (-.44, FRONT - .02, 3.66)], .008, 'wall', 8); room.block(ahead(-.44, FRONT - .001, 3.625), .060, .080, .035, 'ivory', .004, 1); room.block(ahead(-.44, FRONT - .036, 3.625), .012, .022, .008, 'ivory', .002, 1)


# --- into the scene --------------------------------------------------------------------
img = bpy.data.images.load(SHEET_PNG); img.name = 'sheet'
def grime(p, n):
    """Boots and oil low down, a cloudiness of the paint elsewhere."""
    low = max(0.0, min(1.0, (FLOOR + .80 - p.z) / .70)); cloud = noise.noise(p * 2.7) * .5 + noise.noise(p * 8.0) * .35
    return 1.0 - .30 * low * (.6 + .4 * noise.noise(p * 7.0)) - .10 * max(0.0, cloud) * 2
objects = kit.build(KEY + 'desk_', img, 24 if FAST else 128, reach=.38, floor=.20, grime=grime)
def clear_walls():
    """The sheets of the walls and doors have a corner each eleven centimetres: a hinge or a pipe beside one would darken
    all the paint about it. Their shade is taken again with only the large things in the way."""
    from mathutils.bvhtree import BVHTree
    big_v, big_f, sheets = [], [], {}
    for part in (room, body):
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
        if part is room: sheets = {find(i) for i in range(len(part.v))} & big; root = [find(i) for i in range(len(part.v))]
    tree = BVHTree.FromPolygons(big_v, big_f); rng = random.Random(11); seen = {}
    dirs = [Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized() for _ in range(24 if FAST else 160)]
    me = next(o for o in objects if o.name == 'Room').data; col = me.color_attributes['Shade']; normals = me.corner_normals
    for p, m in zip(me.polygons, room.m):
        name = room.names[m]
        if name not in ('wall', 'door', 'cupboard', 'ceiling') or root[p.vertices[0]] not in sheets: continue
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index; n = normals[li].vector.normalized(); key = (vi, round(n.x, 2), round(n.y, 2), round(n.z, 2))
            if key not in seen:
                q = room.v[vi] + n * .0008; free = total = 0.0
                for d in dirs:
                    w = d.dot(n)
                    if w <= .02: continue
                    total += w; hit = tree.ray_cast(q, d, .38); free += w if hit[0] is None else w * min(1.0, hit[3] / .38) ** .7
                seen[key] = max(.20, free / max(total, 1e-6)) * grime(room.v[vi], n)
            c = kit.PALETTE[name][0]; col.data[li].color = (*(x * seen[key] for x in c), 1)
clear_walls()
total = 0
for p in Part.all: total += p.triangles(); print('PART %-20s %6d' % (p.name, p.triangles()))
print('TOTAL %d triangles, %d nodes, %d materials' % (total, len(Part.all), len({m.name for o in objects for m in o.data.materials})))
if kit.TALLY:
    lines = open(__file__, encoding='utf8').read().split('\n')
    for line, n in sorted(Part.tally.items(), key=lambda q: -q[1])[:40]: print('%6d  %4d  %s' % (n, line, lines[line - 1].strip()[:110]))
kit.export(OUT)
if '--save' in args: bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, KEY + '_desk.blend'))
