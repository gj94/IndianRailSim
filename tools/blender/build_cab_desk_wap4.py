"""The WAP4's working cab, desk and room: assets/models/cabs/wap4_desk.glb, its one drawn sheet inside.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wap4.py [-- --fast --keep-sheet --save]

Original geometry and drawing by gj94, after the photographs listed in docs/cabs/wap4.md (looked at only;
nothing was copied from them): the "generation B" desk of about 2000-2006, one curved hood, light grey.
The room stands a finger's breadth inside the vehicle's own shell and hides its bare walls.

Frame: the driver's, as in build_cab_desk_wap7.py, whose tools (sheet, frames, solids) this script uses:
X right, Y forward, Z up, metres, rail top 0. An instrument lies in a board: x right in it, y up it, z out of it.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
_wap7 = open(os.path.join(HERE, 'build_cab_desk_wap7.py'), encoding='utf-8').read()
exec(compile(_wap7[:_wap7.index('# --- the drawings')], 'cab tools (build_cab_desk_wap7.py)', 'exec'))
from mathutils.geometry import delaunay_2d_cdt

SHEET = 3072
# Linear colours, light to mid grey as in the Arakkonam locomotives.
DESK = (.355, .385, .365)
WALL = (.400, .425, .400)
CEIL = (.520, .530, .490)
PLATE = (.250, .300, .265)      # the grey-green of the display and the speed recorder
LETTER = (.60, .030, .016)      # the red letters of the controller's plate

_material = material
def material(name, *a, **k): _material(name, *a, **k); MATS[name].name = 'wap4desk_' + name


# --- the drawings ----------------------------------------------------------------------

class Packed(Sheet):
    """The sheet with its rectangles laid the tallest first: `draw` is run once to learn their sizes."""
    def plan(self, drawing):
        sizes = {}
        class Learn:
            def rect(_, name, w, h, px, colour): sizes[name] = (int(math.ceil(h * px)), int(math.ceil(w * px)))
            def __getattr__(_, name): return lambda *a, **k: None
        global S
        S = Learn(); drawing(); S = self; self.places = {}; x = y = row = 0
        for name, (h, w) in sorted(sizes.items(), key=lambda i: (-i[1][0], -i[1][1])):
            if x + w + 8 > SHEET: x = 0; y += row + 8; row = 0
            self.places[name] = (x, y); x += w + 8; row = max(row, h)
        print('WAP4DESK sheet filled to', y + row, 'of', SHEET); assert y + row + 8 <= SHEET, 'sheet full'

    def rect(self, name, w, h, px, colour): self.x, self.y = self.places[name]; self.row = 0; super().rect(name, w, h, px, colour)

S = Packed()

def ticks(cx, cy, r, a0, a1, n, big, mid, sizes, widths, colour):
    """Strokes inwards from r, from a0 to a1 degrees clockwise from the top."""
    for i in range(n + 1):
        a = radians(a0 + (a1 - a0) * i / n); k = 0 if i % big == 0 else 1 if mid and i % mid == 0 else 2; q = r - sizes[k]
        S.line(cx + q * sin(a), cy + q * cos(a), cx + r * sin(a), cy + r * cos(a), widths[k], colour)

FIG = (.72, .74, .60)       # figures of the air gauges, a little yellow
def air_dial(name, R, top, step, fine, words, unit='kg/cm²'):
    """0 at half past seven, the greatest at half past four, clockwise."""
    S.rect(name, 2 * R + 6, 2 * R + 6, 5.0, BLACK); r = R - 2.0; k = R / 56.0
    ticks(0, 0, r, -135, 135, top * fine, fine * step, fine if step > 1 else fine // 2, (7.5 * k, 5.2 * k, 3.4 * k), (1.3 * k, .8 * k, .6 * k), FIG)
    for i in range(0, top + 1, step): a = radians(-135 + 270.0 * i / top); S.text(str(i), (r - 14.5 * k) * sin(a), (r - 14.5 * k) * cos(a), 8.4 * k, FIG)
    for i, w in enumerate(words): S.text(w, 0, (20 - i * 6.6) * k, 4.8 * k, FIG)
    S.text(unit, 0, -23 * k, 4.8 * k, FIG)

MW, MH, SCALE = 58, 118, 96         # a meter's window and the length of its scale, millimetres
CWHITE, CRED, CGREEN, CYELLOW, CORANGE = (.70, .72, .66), (.50, .022, .012), (.03, .30, .10), (.74, .50, .02), (.70, .20, .02)
def meter_scale(name, strip, left, right, unit, unit2=''):
    """`strip`: [colour, from, to] in 0..1 of the height; figures [height, text] of the left and the right scale."""
    S.rect(name, MW, MH, 5.0, BLACK); y = lambda t: -SCALE / 2 + SCALE * t; x = -8 if right else -14
    for c, a, b in strip: S.box(-23.5, (y(a) + y(b)) / 2, 6, y(b) - y(a), c)
    def column(figures, x, side, many):
        S.line(x, y(0), x, y(1), .5, IVORY)
        for i in range(many + 1): S.line(x, y(i / many), x + side * 3.6, y(i / many), .45, IVORY)
        for t, f in figures: S.line(x, y(t), x + side * 6.5, y(t), 1.0, IVORY); S.text(f, x + side * 8.0, y(t), 6.4, IVORY, align='LEFT' if side > 0 else 'RIGHT', wide=.78)
    column(left, x, 1, 25)
    if right: column(right, 9.5, 1, 30)
    S.text(unit, -17.5 if right else 19, 54.5, 5.0)
    if unit2: S.text(unit2, 21, 54.5, 5.0)

BL_TOP = ['BLDJ', 'BLRDJ', 'BLSN', 'BLSN', 'BLPV', 'BLCP', 'BLCPD', 'BLVMT']
BL_LOW = ['BLRA', 'BPSW', 'BLZLF', 'BLLM', 'BLPRR', 'BLPRF', 'BLPRD', 'BLLF']
BL_W, BL_H, BL_PITCH = 218, 164, 25.0
WORDS_TOP = ['CIRCUIT|BREAKER', 'CLOSE|BREAKER', 'NEUTRAL|SECTION', '', 'PANTO', 'COMPR.|AUTO', 'COMPR.|DIRECT', 'BLOWERS']
WORDS_LOW = ['REAR|LAMP', 'STONE|SIGNAL', 'RED|MARKER', 'CORRIDOR|LIGHT', 'HEAD LT|REAR', 'HEAD LT|FRONT', 'HEAD LT|DIMMER', 'MARKER']
LAMPS = [('LSRSI', 'RECTIFIER', 'yellow'), ('LSB', 'BRAKING', 'yellow'), ('LSP', 'SLIPPING', 'red'), ('LSOL', 'M.U. SIGNAL', 'yellow'), ('LSDBR', 'DYN. BRAKE', 'red'),
    ('LSDJ', 'CIRC. BREAKER', 'red'), ('LSCHBA', 'BATT. CHARGER', 'green'), ('LSGR', 'TAP CHANGER', 'green'), ('LSFL', 'FLASHER', 'yellow'), ('LSSIT', 'STATIC CONV.', 'yellow')]
LAMP_W, LAMP_H = 84, 222
DISP_W, DISP_H = 196, 228
SPW, SPH, SPR = 206, 262, 86.0
WHEEL_MARKS = [('0', 0), ('−', 35), ('N', 80), ('+', 120), ('P', -30), ('N', -80), ('+/−', -120)]     # clockwise from the driver's side
PLATES = [('p_bp', 'BP', 22), ('p_ar', 'AR   PR', 38), ('p_bc', 'BC', 22), ('p_mr', 'MR   FP', 38), ('p_afi', 'AFI', 24), ('p_a9', 'A9', 30), ('p_sa9', 'REL    SA9    APP', 78), ('p_horn', 'HORN', 34),
    ('p_mps', 'MPS', 28), ('p_mpj', 'MPJ', 28), ('p_zpt', 'ZPT', 28), ('p_way', 'TRACTION  ←  →  BRAKING', 128), ('p_bpp', 'BPP-2', 34), ('p_bpr', 'BPR-2', 34), ('p_bpt', 'BPT-2', 34), ('p_bpq', 'BPQD-2', 34),
    ('p_zlc', 'ZLC1     ZLC2', 72), ('p_am', 'AM-4  TM-4', 58), ('p_u1', 'U-5  TM-5', 58), ('p_u2', 'U-6  TM-6', 58), ('p_ua', 'UA-2', 58)]
def lamp_at(i): return (-20 if i < 5 else 20), 82 - 38 * (i % 5)

def draw():
    air_dial('BP', 57, 7, 1, 10, ['BRAKE PIPE'])
    air_dial('AR', 43, 10, 2, 5, ['AR', 'PR'])
    air_dial('BC', 43, 6, 1, 10, ['BRAKE CYL.'])
    air_dial('MR', 43, 10, 2, 5, ['MAIN RES.', 'FEED PIPE'])
    S.rect('AFI', 92, 92, 5.0, BLACK); ticks(0, 0, 41, -135, 135, 60, 5, 0, (6.5, 4, 3.4), (.9, .5, .5), FIG); S.text('AIR FLOW', 0, 15, 4.0, FIG); S.text('INDICATOR', 0, 9, 3.6, FIG)
    zero = .40; k = (1 - zero) / 1.5      # the current meter brakes below its zero, pulls above
    meter_scale('AM', [(CWHITE, zero + 1.2 * k, 1), (CRED, zero + .8 * k, zero + 1.2 * k), (CGREEN, zero, zero + .8 * k), (CYELLOW, zero - .25 * k, zero), (CRED, zero - .7 * k, zero - .25 * k), (CWHITE, 0, zero - .7 * k)],
        [(zero + 1.5 * k, '1.5'), (zero + k, '1'), (zero + .5 * k, '0.5'), (zero, '0'), (zero - .5 * k, '0.5'), (zero - k, '1')], None, 'kA')
    for n in ('UM1', 'UM2'):
        meter_scale(n, [(CWHITE, .944, 1), (CGREEN, .444, .944), (CYELLOW, 0, .444)], [(v / 900, str(v)) for v in (0, 200, 400, 600, 800)], None, 'V')
    meter_scale('UA', [(CRED, 27 / 35, 1), (CGREEN, 17 / 35, 27 / 35), (CORANGE, 0, 17 / 35)], [(v / 35, str(v)) for v in range(0, 36, 5)], [(v / 600, str(v)) for v in range(0, 601, 100)], 'kV', 'V')
    for n, t, w in PLATES: S.rect(n, w, 10, 5, BLACK); S.text(t, 0, 0, 5.2, LETTER if n == 'p_way' else IVORY)
    # Switch box: names by the switches, the label window between the rows.
    S.rect('BL', BL_W, BL_H, 4.3, BLACK)
    for row, y in ((BL_TOP, 25), (BL_LOW, -25)):
        for i, n in enumerate(row):
            if i == 3 and n == 'BLSN': continue
            S.text(n, (i - 3.5) * BL_PITCH + (BL_PITCH / 2 if n == 'BLSN' else 0), y, 4.8, wide=.72)
    S.rect('BLWIN', 202, 32, 6.0, (.55, .50, .36))
    for row, y in ((WORDS_TOP, 8), (WORDS_LOW, -8)):
        for i, w in enumerate(row):
            x = (i - 3.5) * BL_PITCH + (BL_PITCH / 2 if w.startswith('NEUTRAL') else 0); rows = w.split('|')
            for j, t in enumerate(rows): S.text(t, x, y + (len(rows) - 1) * 2.2 - j * 4.4, 3.3, INK, wide=.70, bold=.03)
    for i in range(1, 8): S.line((i - 4) * BL_PITCH, -16, (i - 4) * BL_PITCH, 0 if i == 3 else 16, .4, INK)
    S.line(-101, 0, 101, 0, .4, INK)
    # Signal lamps.
    S.rect('LB', LAMP_W, LAMP_H, 4.6, BLACK); S.text('SIGNAL LAMP BOX (LED)', 0, 103, 4.6, wide=.80)
    for i, (n, w, _) in enumerate(LAMPS): x, y = lamp_at(i); S.text(n, x, y - 14.5, 4.2, wide=.80); S.text(w, x, y - 20, 2.9, wide=.78)
    # Display panel.
    S.rect('DP', DISP_W, DISP_H, 3.7, PLATE); w = IVORY
    S.text('FAULT  DISPLAY', 0, 104, 6.0, w); S.box(-14, 68, 138, 48, (.02, .024, .022), 2); S.text('ALARM', 74, 54, 4.6, w)
    for i, t in enumerate(('MENU', 'up', 'down', 'ENTER', 'ACK')):
        x = -72 + i * 36
        if t == 'up': S.poly([(x - 3, 11), (x + 3, 11), (x, 16)], w)
        elif t == 'down': S.poly([(x - 3, 16), (x, 11), (x + 3, 16)], w)
        else: S.text(t, x, 13, 4.4, w)
    S.box(-20, -50, 122, 74, (.02, .02, .02), 3); S.text('NOTCH', -20, -94, 7.0, w)
    for y in (-14, -60): S.text('ON', 72, y, 4.4, w); S.text('OFF', 72, y - 32, 4.4, w)
    # Speed recorder.
    S.rect('SP', SPW, SPH, 4.3, PLATE); y0 = 34; r = SPR
    S.disc(0, y0, r + 3, (.05, .055, .055)); S.disc(0, y0, r, WHITE); ticks(0, y0, r - 3, -120, 120, 90, 10, 5, (11.5, 8, 4.4), (1.9, 1.1, .7), INK)
    for i in range(10): a = radians(-120 + 240 * i / 9.0); S.text(str(i * 20), 61 * sin(a), y0 + 61 * cos(a), 11.0, INK, wide=.82, bold=.03)
    S.text('Km/h.', 0, y0 + 33, 8.4, INK); S.box(0, y0 - 44, 70, 24, INK, 2)
    S.text('OVER SPD', -80, 122, 4.4, w); S.text('FAULT', 82, 122, 4.4, w); S.text('SPEED  TIME  DISTANCE  RECORDER', 0, -66, 5.4, w, wide=.9)
    # The controller's round plate, red letters.
    S.rect('MP', 272, 272, 3.2, BLACK); S.arc(0, 0, 132, 133.4, 0, 360, (.10, .11, .11))
    for t, a in WHEEL_MARKS:
        x, y = -sin(radians(a)), -cos(radians(a)); S.text(t, 120 * x, 120 * y, 15 if len(t) == 1 else 12, LETTER, bold=.05); S.line(104 * x, 104 * y, 110 * x, 110 * y, 1.6, LETTER)
    # Crescents of the small levers.
    S.rect('MPSP', 96, 116, 4.0, BLACK)
    for i in range(5): a = radians(48 - 24 * i); S.text(str(i), -24 + 58 * cos(a), 58 * sin(a), 8.0); S.line(-24 + 46 * cos(a), 46 * sin(a), -24 + 51 * cos(a), 51 * sin(a), 1.2, IVORY)
    S.rect('MPJP', 96, 100, 4.0, BLACK)
    for t, d in (('F', 40), ('0', 0), ('R', -40)): a = radians(d); S.text(t, -24 + 58 * cos(a), 58 * sin(a), 9.5); S.line(-24 + 46 * cos(a), 46 * sin(a), -24 + 51 * cos(a), 51 * sin(a), 1.2, IVORY)
    S.rect('ZPTP', 122, 122, 4.0, BLACK); S.text('PANTOS', 0, -46, 7.0)
    for t, d in (('2', 45), ('0', 0), ('1', -45)): a = radians(d); S.text(t, -48 * sin(a), 48 * cos(a), 9.5)
    # Ceiling sheet with small round holes; stencils on the back wall.
    S.rect('PERF', 250, 250, 1.8, CEIL)
    for i in range(12):
        for j in range(12): S.disc((i - 5.5) * 20.8, (j - 5.5) * 20.8, 3.4, (.03, .032, .03), 14)
    S.rect('STENCIL', 420, 170, 1.0, WALL); S.text('LOCO NO 22352', 0, 52, 32, INK, wide=.8); S.text('CLASS WAP-4', 0, 0, 26, INK, wide=.8); S.text('GEAR RATIO 23-58', 0, -50, 26, INK, wide=.8)
    S.rect('DANGER', 150, 90, 3.0, (.55, .42, .03)); S.text('DANGER', 0, 25, 17, RED, bold=.05); S.text('25000 VOLTS', 0, -4, 12, INK); S.text('LOWER PANTOS BEFORE ENTRY', 0, -27, 6.2, INK)

S.plan(draw); draw()
os.makedirs(OUT, exist_ok=True)
SHEET_PNG = os.path.join(ROOT, '.local', 'cabs', 'wap4_sheet.png')
os.makedirs(os.path.dirname(SHEET_PNG), exist_ok=True)
if '--keep-sheet' not in sys.argv or not os.path.exists(SHEET_PNG): S.render(SHEET_PNG)
img = bpy.data.images.load(SHEET_PNG); img.name = 'sheet'

material('desk', DESK, .48)
material('wall', WALL, .56)
material('board', BLACK, .52, sheet=img)
for n, light in (('air', (.80, 1.0, .62)), ('meter', (1.0, .78, .42)), ('speed', (.30, 1.0, .42)), ('labels', (1.0, .42, .05))): material('face_%s_glow' % n, WHITE, .42, sheet=img, glow=light)
material('black', BLACK, .50)
material('plastic', (.012, .013, .013), .38)
material('rubber', (.015, .017, .016), .74)
material('dark', (.003, .004, .004), .85)
material('nickel', (.50, .49, .46), .38, .45)
material('steel', (.58, .60, .59), .30, .5)
material('cast', (.150, .165, .160), .52, .15)      # the brake valves' bodies
material('brass', (.50, .37, .13), .34, .5)
material('red', RED, .30)
material('yellow', (.74, .50, .03), .30)
material('needle_glow', (.70, .72, .55), .5, glow=(.55, .72, .42))
material('ink', INK, .5)
material('pointer', (.62, .030, .014), .45)
# Glass with no light behind it: deep and dull, as in the WAP7, so that nobody takes it for lit.
material('lens_red', (.026, .0016, .0012), .26)
material('lens_yellow', (.040, .0225, .0018), .26)
material('lens_green', (.0022, .021, .0065), .26)
material('cloth', (.085, .105, .125), .92)
material('glass', (.9, .95, .93), .05, alpha=.035)
material('lamp_glow', (.80, .80, .74), .5, glow=(1.0, .96, .86))


# --- tools of this cab -----------------------------------------------------------------

def screw(self, fr, r=.0042, turn=30.0, mat='nickel'):
    """A slotted round head, of fewer corners than the WAP7's: there are many."""
    self.lathe(fr, [(r, 0), (r * .92, .0015), (r * .5, .0024)], mat, 10); q = fr.sub(turn=turn); w, h = r * .82, r * .13
    self.add([q.p(-w, -h, .00245), q.p(w, -h, .00245), q.p(w, h, .00245), q.p(-w, h, .00245)], [(0, 1, 2, 3)], 'dark')
Part.screw = screw

desk, faces, glass, room = Part('Desk'), Part('Faces'), Part('Glass'), Part('Room')
# Godot 4.7 uses the vertex colours of every surface of a mesh but the first: a speck inside the hood is the first.
for part in (desk, faces, room): part.add([Vector((-.6, 8.5, 2.8)), Vector((-.599, 8.5, 2.8)), Vector((-.6, 8.5, 2.801))], [(0, 1, 2)], 'dark')
HOLDERS, frames = {}, {}

def moving(name, fr, holder):
    """A moving part: its own node about its pivot, in the frame of its board."""
    if holder not in frames:
        e = bpy.data.objects.new('Frame_' + holder, None); bpy.context.scene.collection.objects.link(e); e.matrix_world = HOLDERS[holder].matrix(); frames[holder] = e
    return Part(name, fr, holder)

def bolt(part, fr, r=.0070, h=.0048, mat='steel'):
    """A hexagon head on its washer."""
    part.lathe(fr, [(r * 1.6, 0), (r * 1.25, .0014)], mat, 8, cap=False)
    part.add([fr.p(q * cos(radians(60 * k)), q * sin(radians(60 * k)), z) for q, z in ((r, .0010), (r, h)) for k in range(6)], [(k, (k + 1) % 6, (k + 1) % 6 + 6, k + 6) for k in range(6)] + [tuple(range(6, 12))], mat)

def wire(part, points, r, mat, n=6, closed=False):
    """A round bar along points."""
    P = [Vector(p) for p in points]; m = len(P); v, f = [], []; side = None
    for i, p in enumerate(P):
        a, b = P[i - 1] if i or closed else p, P[(i + 1) % m] if i + 1 < m or closed else p; d = (b - a).normalized()
        side = d.orthogonal().normalized() if side is None else (side - d * side.dot(d)).normalized(); up = d.cross(side)
        for k in range(n): t = 2 * pi * k / n; v.append(p + (side * cos(t) + up * sin(t)) * r)
    for i in range(m if closed else m - 1):
        for k in range(n): f.append((i * n + k, i * n + (k + 1) % n, ((i + 1) % m) * n + (k + 1) % n, ((i + 1) % m) * n + k))
    if not closed: f += [tuple(range(n))[::-1], tuple((m - 1) * n + k for k in range(n))]
    part.add(v, f, mat, None, True)

def cushion(part, fr, w, h, d, r, mat, n=4):
    """A box rounded alike on every edge, standing on the board."""
    half = (w / 2, h / 2, d / 2)
    def steps(e): q = [e - r + r * math.tan(radians(45.0 * k / n)) for k in range(n + 1)]; return [-x for x in q[::-1]] + q
    for ax in range(3):
        a, b = (ax + 1) % 3, (ax + 2) % 3; A, B2 = steps(half[a]), steps(half[b]); m = len(B2)
        for s in (-1, 1):
            v = []
            for x in A:
                for y in B2:
                    q = [0.0] * 3; q[ax] = s * half[ax]; q[a] = x; q[b] = y; i = [max(-half[k] + r, min(half[k] - r, q[k])) for k in range(3)]; o = Vector([q[k] - i[k] for k in range(3)]).normalized() * r
                    v.append(fr.p(i[0] + o[0], i[1] + o[1], i[2] + o[2] + d / 2))
            f = [(i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1) for i in range(len(A) - 1) for j in range(m - 1)]
            part.add(v, f if s > 0 else [q[::-1] for q in f], mat, None, True)

def around(fr, r, n, h=0.0): return [fr.p(r * cos(2 * pi * i / n), r * sin(2 * pi * i / n), h) for i in range(n)]

def rounded(x0, y0, x1, y1, r, n=5):
    out = []
    for cx, cy, s in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)):
        for j in range(n + 1): a = radians(s + 90.0 * j / n); out.append((cx + r * cos(a), cy + r * sin(a)))
    return out

def sheet_metal(part, fr, outline, holes, mat, cell=.10):
    """A flat wall with openings, cut into cells so that light and shade have somewhere to sit."""
    pts, edges = [], []
    def inside(p, ring):
        hit = False
        for (x0, y0), (x1, y1) in zip(ring, ring[1:] + ring[:1]):
            if (y0 > p[1]) != (y1 > p[1]) and p[0] < (x1 - x0) * (p[1] - y0) / (y1 - y0) + x0: hit = not hit
        return hit
    def add(ring):
        b = len(pts)
        for (x0, y0), (x1, y1) in zip(ring, ring[1:] + ring[:1]):
            n = max(1, int(math.hypot(x1 - x0, y1 - y0) / cell))
            for k in range(n): pts.append((x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n))
        m = len(pts) - b; edges.extend((b + k, b + (k + 1) % m) for k in range(m))
    for ring in [outline] + holes: add(ring)
    rim = list(pts)
    xs, ys = [p[0] for p in outline], [p[1] for p in outline]; nx, ny = int((max(xs) - min(xs)) / cell), int((max(ys) - min(ys)) / cell)
    for i in range(1, nx):
        for j in range(1, ny):
            p = (min(xs) + (max(xs) - min(xs)) * i / nx, min(ys) + (max(ys) - min(ys)) * j / ny)
            if inside(p, outline) and not any(inside(p, h) for h in holes) and min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in rim) > cell * .4: pts.append(p)
    v, _, tri, *_ = delaunay_2d_cdt([Vector(p) for p in pts], edges, [], 0, 1e-6)
    keep = []
    for t in tri:
        c = (sum(v[k][0] for k in t) / 3, sum(v[k][1] for k in t) / 3)
        if inside(c, outline) and not any(inside(c, h) for h in holes):
            a, b, d = (v[k] for k in t); keep.append(tuple(t) if (b[0] - a[0]) * (d[1] - a[1]) - (b[1] - a[1]) * (d[0] - a[0]) > 0 else tuple(t)[::-1])
    part.add([fr.p(p[0], p[1]) for p in v], keep, mat)

def ring_strip(part, fr, a, ha, b, hb, mat):
    """Between two rings of as many points, anticlockwise: `a` at height ha, `b` at hb."""
    n = len(a); part.add([fr.p(x, y, ha) for x, y in a] + [fr.p(x, y, hb) for x, y in b], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], mat, None, True)

def lettered(part, fr, rect, at, inset=.004, mat='board', cut=6):
    """The drawing `rect` on a plate, its rim left bare."""
    w, h = S.rects[rect][4] * .001, S.rects[rect][5] * .001; a, b = inset / w, inset / h; nx, ny = max(1, int(cut * w / max(w, h))), max(1, int(cut * h / max(w, h))); v, uv, f = [], [], []
    for j in range(ny + 1):
        for i in range(nx + 1): s, t = a + (1 - 2 * a) * i / nx, b + (1 - 2 * b) * j / ny; v.append(fr.p((s - .5) * w, (t - .5) * h, at)); uv.append(S.uv(rect, s, t))
    for j in range(ny):
        for i in range(nx): k = j * (nx + 1) + i; f.append((k, k + 1, k + nx + 2, k + nx + 1))
    part.add(v, f, mat, uv)

def label(part, fr, rect):
    """An engraved plate, a rivet at each end."""
    w, h = S.rects[rect][4] * .001, S.rects[rect][5] * .001
    part.block(fr, w + .012, h, .0014, 'dark', .0003, 1); part.quad(fr, w, h - .0004, 'board', rect, .0016)
    for s in (-1, 1): part.lathe(fr.sub(s * (w / 2 + .003), 0, .0014), [(.0019, 0), (.0015, .0009), (0, .0011)], 'nickel', 8)


# --- the room --------------------------------------------------------------------------
# The shell (docs/cabs/wap4.md, section 11): side walls at x = 1.488, floor 1.72, back wall 6.925, front 8.722 up to
# z = 2.616, from there leaning back to 8.525 at 3.70. The lining stands about 2 cm inside of it.
WX, FLOOR_Z, BACK_Y, KNEE, EAVES = 1.470, 1.7215, 6.936, 2.616, 3.690
LEAN = (8.722 - 8.525) / (3.700 - 2.616)
def front(z): return 8.702 - LEAN * max(0.0, z - KNEE)
# Above the windscreens it bends in a little more: the water on the body's outside is drawn up to 3 cm inwards.
COVE, IN = 3.650, .030
def lining(z): return front(z) - IN * max(0.0, (z - COVE) / (EAVES - COVE))
SLOPE = Frame((0, front(KNEE), KNEE), (1, 0, 0), (0, -LEAN, 1))
def up_slope(z): return (z - KNEE) * math.sqrt(1 + LEAN * LEAN)
CORNER, CX = .175, 1.345
W0, W1 = up_slope(3.020), up_slope(3.620)
WINDOWS = [(-1.210, W0, -.150, W1), (.150, W0, 1.210, W1)]
def left_wall(y, z, n=0.0): return Frame((-WX + n, y, z), (0, 1, 0), (0, 0, 1))
def right_wall(y, z, n=0.0): return Frame((WX - n, y, z), (0, -1, 0), (0, 0, 1))
def back_wall(x, z, n=0.0): return Frame((x, BACK_Y + n, z), (-1, 0, 0), (0, 0, 1))

def loop(w, by, r=.085): return rounded(w[0] - by, w[1] - by, w[2] + by, w[3] + by, max(.01, r + by), 6)
sheet_metal(room, SLOPE, [(-CX, 0), (CX, 0), (CX, up_slope(COVE)), (-CX, up_slope(COVE))], [loop(w, .0235) for w in WINDOWS], 'wall', .11)
sheet_metal(room, Frame((0, front(0), 0)), [(-CX, FLOOR_Z), (CX, FLOOR_Z), (CX, KNEE), (-CX, KNEE)], [], 'wall', .20)
v = [(-CX + 2 * CX * i / 20, lining(z), z) for z in (COVE, EAVES) for i in range(21)]; room.add(v, [(i, i + 1, i + 22, i + 21) for i in range(20)], 'wall')
for s in (-1, 1):       # the slanting corners beside the windscreens
    for heights in ([FLOOR_Z, 2.02, 2.32, KNEE], [KNEE, 2.75, 2.88, 3.01, 3.14, 3.27, 3.40, 3.53, COVE, EAVES]):
        v, f = [], []; m = len(heights) - 1
        for z in heights:
            for i in range(3): t = i / 2; v.append((s * (CX + (WX - CX) * t), lining(z) - CORNER * t, z))
        for j in range(m):
            for i in range(2): k = j * 3 + i; q = (k, k + 1, k + 4, k + 3); f.append(q if s > 0 else q[::-1])
        room.add(v, f, 'wall')
    # Their seams: a flat bar with bolts from the hood to the ceiling.
    a, b = Vector((s * (CX - .004), front(2.62) - .002, 2.62)), Vector((s * (CX - .004), front(COVE) - .002, COVE)); g = Frame((a + b) / 2, (1, 0, 0), b - a)
    room.block(g, .030, (b - a).length, .005, 'wall', .0015, 1)
    for j in range(9): bolt(room, g.sub(0, (j - 4) * .120, .005))
# Rubber round each windscreen, up to the glass, hiding the red edge of the opening.
for w in WINDOWS:
    for a, ha, b, hb in ((.024, 0, .020, .007), (.020, .007, .0, .010), (.0, .010, -.007, .004), (-.007, .004, -.007, -.0385)): ring_strip(room, SLOPE, loop(w, a), ha, loop(w, b), hb, 'rubber')

# Side walls, with the door and the window beside the driver.
DOOR, SIDE = (7.080, 1.760, 7.680, 3.620), (7.820, 2.980, 8.300, 3.600)
for wall, s in ((left_wall, 1), (right_wall, -1)):
    fr = Frame((-WX * s, 0, 0), (0, s, 0), (0, 0, 1))
    fix = lambda pts: [(s * x, y) for x, y in pts][::s]
    grow = lambda q, by, r, n=4: fix(rounded(q[0] - by, q[1] - by, q[2] + by, q[3] + by, r + by, n))
    outline = [(BACK_Y, FLOOR_Z), (front(FLOOR_Z) - CORNER, FLOOR_Z), (front(KNEE) - CORNER, KNEE), (front(EAVES) - CORNER, EAVES), (BACK_Y, EAVES)]
    sheet_metal(room, fr, fix(outline), [grow(DOOR, 0, .05, 3), grow(SIDE, 0, .090)], 'wall', .16)
    # Window: a steel frame, the opening lined to the glass.
    for a, ha, b, hb in ((.028, 0, .026, .006), (.026, .006, 0, .006), (0, .006, -.002, -.036)): ring_strip(room, fr, grow(SIDE, a, .090), ha, grow(SIDE, b, .090), hb, 'steel')
    # The sliding pane's upright and its handle, a small fixed pane ahead of it.
    room.block(wall(8.135, 3.290, -.020), .022, .616, .012, 'steel', .002, 1); room.block(wall(8.095, 3.22, -.012), .014, .090, .020, 'plastic', .003, 1)
    room.block(wall(8.06, 2.972), .50, .016, .020, 'steel', .002, 1); room.block(wall(8.06, 3.615), .64, .014, .026, 'steel', .002, 1)
    # The slatted shutter, pushed back.
    room.block(wall(7.815, 3.29, .008), .135, .640, .006, 'wall', .001, 1)
    for j in range(17): g = wall(7.815, 3.29 + (j - 8) * .036, .016); room.block(Frame(g.c, g.r, g.n * .5 + g.u), .118, .030, .003, 'wall', 0)
    # Door: a grey leaf before the vehicle's red one, its window open.
    leaf = Frame((-(WX + .013) * s, 0, 0), (0, s, 0), (0, 0, 1)); V = (7.186, 2.882, 7.574, 3.438)
    sheet_metal(room, leaf, grow((7.068, 1.740, 7.692, 3.632), 0, .045, 3), [grow(V, 0, .085)], 'wall', .18)
    ring_strip(room, fr, grow(DOOR, 0, .05, 3), 0, grow(DOOR, 0, .05, 3), -.016, 'rubber')
    for a, ha, b, hb in ((.016, 0, .014, .004), (.014, .004, 0, .004), (0, .004, 0, -.022)): ring_strip(room, leaf, grow(V, a, .085), ha, grow(V, b, .085), hb, 'rubber')
    for z in (2.02, 2.62): room.block(wall(7.38, z, -.013), .52, .034, .010, 'wall', .002, 1)
    q = wall(7.60, 2.52, -.010); room.block(q, .034, .110, .010, 'cast', .003, 1); room.lathe(q, [(.012, .010), (.012, .024)], 'steel', 12); room.block(q.sub(-.040 * s, 0, .022), .100, .016, .010, 'steel', .004, 2)
    for z in (1.95, 2.70, 3.44): room.block(wall(7.096, z), .022, .085, .010, 'cast', .002, 1)
    # Upright ribs with their bolts, the rail under the windows.
    for y, z0, z1 in ((7.020, FLOOR_Z, EAVES), (7.735, FLOOR_Z, 2.94), (8.375, FLOOR_Z, 3.62)):
        g = wall(y, (z0 + z1) / 2); room.block(g, .038, z1 - z0, .012, 'wall', .003, 1); n = int((z1 - z0) / .22)
        for j in range(n): bolt(room, g.sub(0, (j - (n - 1) / 2) * .21, .012))
    g = wall(8.055, 2.885); room.block(g, .62, .040, .012, 'wall', .003, 1)
    for j in range(4): bolt(room, g.sub((j - 1.5) * .17, 0, .012))
    # Skirting, and pipes with their clips.
    room.block(wall(7.72, FLOOR_Z + .055), 1.55, .110, .008, 'black', .002, 1)
    for k, r in enumerate((.011, .008)):
        x = -s * (WX - .020 - k * .004); d = -CORNER - .045 + k * .030; wire(room, [(x, front(z) + d, z) for z in (FLOOR_Z, KNEE, 3.0, 3.60)] + [(x + s * .02, front(3.69) + d - .02, 3.70)], r, 'steel' if k else 'wall', 8)
    for z in (2.72, 3.10, 3.45): room.block(Frame((-s * (WX - .012), front(z) - CORNER - .030, z), (0, s, 0), (0, 0, 1)), .075, .016, .022, 'cast', .003, 1)

# (the back wall's sheet itself follows with the ceiling)
# Back wall: beside the door to the machine room, cupboards with tall oval panes.
for s in (-1, 1):
    CW, CH, CD = .900, 1.56, .115; c = back_wall(s * .905, 2.66); room.block(c, CW, CH, CD, 'desk', .006, 2)
    for k in (-1, 1):
        d = c.sub(k * CW * .25, 0, CD); room.block(d, CW * .5 - .014, CH - .030, .010, 'desk', .004, 1)
        o = [(.095 * cos(2 * pi * i / 28), .49 * (1 if sin(2 * pi * i / 28) > 0 else -1) * abs(sin(2 * pi * i / 28)) ** .8) for i in range(28)]
        big, small = [(x * 1.16, y * 1.035) for x, y in o], [(x * 1.06, y * 1.012) for x, y in o]
        ring_strip(room, d, big, .010, small, .015, 'rubber'); ring_strip(room, d, small, .015, o, .0125, 'rubber'); room.add([d.p(x, y, .0118) for x, y in o], [tuple(range(28))], 'dark')
        for j in range(4):      # relays behind the glass
            for i in (-1, 1): room.block(d.sub(i * .032, .30 - j * .20, .0105), .044, .090, .0030, ('cast', 'plastic', 'brass', 'nickel')[(j + (i > 0)) % 4], 0)
        glass.add([d.p(x, y, .0140) for x, y in o], [tuple(range(28))], 'glass')
        h = d.sub(-k * (CW * .25 - .035), -.10, .010); room.lathe(h, [(.013, 0), (.013, .008), (.007, .010), (.007, .018)], 'steel', 14); room.block(h.sub(0, -.018, .016), .012, .060, .008, 'steel', .003, 1)
        for z in (-.62, 0, .62): room.block(d.sub(k * (CW * .25 - .012), z, .004), .016, .070, .012, 'cast', .003, 1)
room.quad(back_wall(-.90, 3.560, .003), .420, .170, 'board', 'STENCIL'); room.quad(back_wall(0, 3.30, -.0145), .150, .090, 'board', 'DANGER')
# Door to the machine room (the vehicle's own leaf): its frame, handle and kicking plate.
for x in (-.366, .366): room.block(back_wall(x, 2.70), .040, 1.95, .016, 'desk', .003, 1)
room.block(back_wall(0, 3.672), .77, .040, .016, 'desk', .003, 1); room.block(back_wall(0, 1.90, -.0160), .60, .26, .002, 'steel', .0006, 1)
h = back_wall(-.27, 2.68, -.0160); room.block(h, .040, .130, .008, 'cast', .003, 1); room.lathe(h, [(.011, .008), (.011, .034)], 'steel', 12); room.block(h.sub(.040, 0, .030), .105, .016, .011, 'steel', .004, 2)

# Ceiling: perforated sheets following the roof, bent down to the windscreens.
SECTION = [(-WX, 3.680), (-1.440, 3.765), (-1.345, 3.822), (-1.175, 3.872), (-.940, 3.906), (-.5, 3.930), (0, 3.938), (.5, 3.930), (.940, 3.906), (1.175, 3.872), (1.345, 3.822), (1.440, 3.765), (WX, 3.680)]
sheet_metal(room, back_wall(0, 0), [(-WX, FLOOR_Z), (-.372, FLOOR_Z), (-.372, 3.668), (.372, 3.668), (.372, FLOOR_Z), (WX, FLOOR_Z)] + SECTION[::-1], [], 'wall', .16)
sheet_metal(room, back_wall(0, 0, -.0155), [(-.353, 1.733), (.353, 1.733), (.353, 3.656), (-.353, 3.656)], [], 'desk', .18)
def along(t):
    runs = [math.dist(a, b) for a, b in zip(SECTION, SECTION[1:])]; d = t * sum(runs)
    for (a, b), l in zip(zip(SECTION, SECTION[1:]), runs):
        if d <= l + 1e-9: return a[0] + (b[0] - a[0]) * d / l, a[1] + (b[1] - a[1]) * d / l
        d -= l
    return SECTION[-1]
YS = [BACK_Y + (7.95 - BACK_Y) * i / 4 for i in range(5)] + [8.155, 8.340, 8.482]
FALLS = [0] * 5 + [.25, .50, 1.0]
NX = 14
def roof(a, b):
    """a of the way across, b in rows of YS."""
    i = min(int(b), len(YS) - 2); t = b - i; x, z = along(a); fall = FALLS[i] + (FALLS[i + 1] - FALLS[i]) * t; y = YS[i] + (YS[i + 1] - YS[i]) * t
    if y > 8.25: y = min(y, lining(EAVES) + .008 - max(0.0, (abs(x) - CX) / (WX - CX)) * CORNER)
    return Vector((x, y, z - fall * (z - 3.680)))
for j in range(len(YS) - 1):
    for i in range(NX):
        cells = [(a, b) for b in (0, .5, 1) for a in (0, .5, 1)]
        room.add([roof((i + a) / NX, j + b) for a, b in cells], [(k, k + 3, k + 4, k + 1) for k in (0, 1, 3, 4)], 'board', [S.uv('PERF', a, b) for a, b in cells], True)
for b in (0.02, 2, 4, 5.5):        # the seams: flat bars across, screwed
    for k in range(12):
        p, q = roof(k / 12, b), roof((k + 1) / 12, b); g = Frame((p + q) / 2, q - p, (0, -1, 0)); room.block(g, (q - p).length + .003, .030, .004, 'wall', .001, 1); bolt(room, g.sub(0, 0, .004), .0050, .0034)
# Lamp in its box, the housing of the headlights above the windscreens.
def under_roof(x, y, z): return Frame((x, y, z), (1, 0, 0), (0, -1, 0))
room.block(under_roof(0, 7.45, 3.925), .62, .150, .045, 'wall', .006, 2); room.block(under_roof(0, 7.45, 3.881), .56, .105, .012, 'lamp_glow', .005, 2)
g = under_roof(0, 8.325, 3.96); room.block(g, .660, .500, .272, 'wall', .010, 3)
for x in (-.28, 0, .28):
    for y in (-.19, .19): bolt(room, g.sub(x, y, .272))
g = Frame((0, 8.075, 3.80)); room.block(g, .40, .13, .004, 'wall', .001, 1)
for x in (-.24, .24): bolt(room, g.sub(x))

# Fan in its round wire cage, high in the driver's corner.
c = Vector((-1.285, 8.225, 3.500)); n = (Vector((-.66, 7.72, 3.30)) - c).normalized(); r = Vector((0, 0, 1)).cross(n).normalized(); fan = Frame(c, r, n.cross(r))
room.lathe(fan.sub(0, 0, -.085), [(.024, 0), (.040, .006), (.043, .050), (.030, .066), (.010, .070), (.010, .082)], 'cast', 20)
for k in range(4):
    f = fan.sub(0, 0, .002, 90 * k + 20); v = [f.p(.018, -.012, -.006), f.p(.060, -.040, -.012), f.p(.108, -.036, -.010), f.p(.112, .022, .010), f.p(.060, .026, .010), f.p(.018, .012, .006)]
    room.add(v, [(0, 1, 4, 5), (1, 2, 3, 4)], 'steel'); room.add(v, [(5, 4, 1, 0), (4, 3, 2, 1)], 'steel')
room.lathe(fan.sub(0, 0, .012), [(.020, -.010), (.020, .008), (.012, .014), (0, .015)], 'plastic', 16)
for r, h in ((.132, 0), (.128, .028), (.100, .040), (.070, .045), (.040, .047), (.128, -.028), (.088, -.050)): wire(room, around(fan, r, 28, h), .0013 if r != .132 else .0030, 'steel', 4, True)
for k in range(14):
    t = 2 * pi * k / 14; wire(room, [fan.p(r * cos(t), r * sin(t), h) for r, h in ((.026, .048), (.070, .046), (.108, .038), (.131, .016), (.133, 0), (.128, -.028), (.088, -.051), (.044, -.056))], .0011, 'steel', 3)
room.lathe(fan.sub(0, 0, .046), [(.028, 0), (.028, .004), (0, .006)], 'cast', 20)
wire(room, [fan.p(0, 0, -.080), fan.p(0, .05, -.125), Vector((-1.42, 8.36, 3.64)), Vector((-1.455, 8.33, 3.70))], .010, 'cast', 8)

# Heater by the driver's side wall: a black upright box with slots.
g = left_wall(7.905, 2.12); room.block(g, .20, .62, .085, 'black', .006, 2)
for j in range(15): room.quad(g.sub(0, (j - 7) * .034, .0853), .150, .009, 'dark')
# Seats: cloth, high backs, on a post with its crank.
for s in (-1, 1):
    x = s * .66; room.lathe(FLOOR(x, 7.44, FLOOR_Z), [(.150, 0), (.150, .012), (.060, .030), (.048, .040), (.048, .48), (.062, .50), (.062, .64)], 'black', 20)
    room.block(FLOOR(x, 7.44, 2.36), .40, .38, .025, 'black', .004, 1); cushion(room, FLOOR(x, 7.45, 2.385), .47, .46, .095, .034, 'cloth')
    k = Frame((x, 7.235, 2.80), (1, 0, 0), (0, -.10, 1)); k = Frame(k.c, -k.r, k.u); cushion(room, k, .45, .74, .085, .034, 'cloth'); cushion(room, k.sub(0, .455), .30, .16, .080, .034, 'cloth')
    for t in (-.14, .14): wire(room, [(x + t, 7.40, 2.37), (x + t, 7.21, 2.37), (x + t, 7.175, 2.42), (x + t, 7.115, 3.0)], .011, 'black', 8)
    h = Vector((x + .062, 7.44, 2.22)); wire(room, [h, h + Vector((.10, 0, 0)), h + Vector((.10, -.09, .02)), h + Vector((.16, -.09, .02))], .007, 'steel', 8)
    for e in (-1, 1): room.block(FLOOR(x + e * .255, 7.38, 2.60), .055, .30, .035, 'plastic', .012, 3); wire(room, [(x + e * .255, 7.24, 2.62), (x + e * .235, 7.20, 2.62)], .010, 'black', 8)


# --- the desk --------------------------------------------------------------------------

LEFT_TOP, MID_TOP, RIGHT_TOP, LOW_TOP = 2.640, 2.745, 2.705, 2.600
def upright(x, y, z): return Frame((x, y, z))       # a face towards the driver
def body(x0, x1, y0, y1, top):
    """A closed box: its upper part, a set-back lower part with doors."""
    x, w = (x0 + x1) / 2, x1 - x0; desk.block(FLOOR(x, (y0 + y1) / 2, 2.440), w - .002, y1 - y0, top - 2.440, 'desk', .007, 3)
    desk.block(FLOOR(x, (y0 + .070 + y1) / 2, FLOOR_Z), w - .004, y1 - y0 - .070, 2.445 - FLOOR_Z, 'desk', .004, 1); n = max(1, round(w / .36))
    for i in range(n):
        g = upright(x0 + w * (i + .5) / n, y0 + .070, 2.09); desk.block(g, w / n - .040, .60, .006, 'desk', .003, 1)
        desk.lathe(g.sub(w / n * .5 - .045, .20, .006), [(.012, 0), (.012, .003), (.006, .004), (.006, .012), (.011, .014), (.011, .020)], 'steel', 14)
        for u in (-1, 1):
            for v in (-1, 1): bolt(desk, g.sub(u * (w / n * .5 - .036), v * .275, .006), .0050, .0036)
XL, XM, XR, XE, FY, RY = -WX + .003, -1.015, -.285, .045, 7.940, 7.990
body(XL, XM, 7.880, 8.300, LEFT_TOP); body(XM, XR, FY, 8.360, MID_TOP); body(XR, XE, RY, 8.330, RIGHT_TOP)
# The assistant's plain low desk, room for the legs under it.
XA = (XE + WX) / 2
desk.block(FLOOR(XA, 8.375, LOW_TOP - .035), WX - XE - .004, .635, .035, 'desk', .006, 3); desk.block(upright(XA, 8.085, LOW_TOP - .085), WX - XE - .010, .100, .018, 'desk', .004, 1)
desk.block(upright(XA, 8.690, 2.15), WX - XE - .01, .86, .030, 'desk', .003, 1); desk.block(Frame((WX - .030, 8.38, 2.14), (0, -1, 0), (0, 0, 1)), .60, .84, .022, 'desk', .003, 1)
for x in (.30, .80, 1.25): bolt(desk, upright(x, 8.067, LOW_TOP - .085))

# The hood: five upright boards in one shallow curve, leaning back a little under a narrow lip.
TOP, BOTTOM, HOOD_BASE, TILT = 3.030, 2.750, 2.590, .150
MIDZ = (TOP + BOTTOM) / 2
BOARDS = [('G', .350, .47), ('M', .348, .12), ('B', .250, -.09), ('L', .098, -.21), ('D', .222, -.40)]
class Board:
    def __init__(self, c, yaw, w): self.f = board((c.x, c.y, MIDZ), yaw, TILT); self.w = w
    def line(self, z): return self.f.p(0, (z - MIDZ) / cos(TILT)), self.f.r
def cross(a, b, z):
    (p, r), (q, s) = a.line(z), b.line(z); d = r.x * s.y - r.y * s.x; t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / d; return p + r * t
B = {}; p = Vector((-1.285, 8.172))
for n, w, yaw in BOARDS: q = p + Vector((cos(yaw), sin(yaw))) * w; B[n] = Board((p + q) / 2, yaw, w); p = q
row = [B[n] for n, _, _ in BOARDS]
def edge(z):
    e = [row[0].line(z)[0] - row[0].f.r * row[0].w / 2] + [cross(a, b, z) for a, b in zip(row, row[1:])] + [row[-1].line(z)[0] + row[-1].f.r * row[-1].w / 2]
    return [Vector((p.x, p.y, z)) for p in e]
def strip(part, lo, hi, mat, cell=.035):
    for a, b, c, d in zip(lo, lo[1:], hi[1:], hi):
        n = max(1, int((b - a).length / cell)); m = max(1, int((d - a).length / cell)); v = []; f = []
        for j in range(m + 1):
            for i in range(n + 1): s, t = i / n, j / m; v.append((a.lerp(b, s)).lerp(d.lerp(c, s), t))
        for j in range(m):
            for i in range(n): k = j * (n + 1) + i; f.append((k, k + 1, k + n + 2, k + n + 1))
        part.add(v, f, mat)
lo, hi = edge(HOOD_BASE), edge(TOP)
strip(desk, lo, hi, 'desk')
LID_BACK = 2.988; WALL_Y = front(LID_BACK) - .002
for p, q, order in ((lo[0], hi[0], (0, 1, 2, 3)), (lo[-1], hi[-1], (3, 2, 1, 0))):
    desk.add([p, q, Vector((q.x, WALL_Y, LID_BACK)), Vector((p.x, front(HOOD_BASE) - .002, HOOD_BASE))], [order], 'desk')
def offset(points, by):
    out = []
    for i, p in enumerate(points):
        ns = [Vector((b.f.n.x, b.f.n.y, 0)).normalized() for b in row[max(0, i - 1):i + 1]]
        n = sum(ns, Vector((0, 0, 0))).normalized(); out.append(p + n * by / n.dot(ns[0]))
    return out
LIP = .034
outer, under = offset(hi, LIP), offset(hi, LIP - .004)
for q in (outer, under): q[0].x -= .010; q[-1].x += .010
FAR = max(p.y for p in hi)
def lid(p, up=0.0): return Vector((p.x, p.y, TOP + up - (TOP - LID_BACK) * max(0.0, p.y - FAR) / (WALL_Y - FAR)))
# The lid: one sheet with a seam at every bend, falling from the boards to the windscreen.
for a, b in zip(outer, outer[1:]):
    a0, b0 = a.lerp(b, .002), a.lerp(b, .998); ring = [a0, b0, Vector((b0.x, FAR, 0)), Vector((b0.x, WALL_Y, 0)), Vector((a0.x, WALL_Y, 0)), Vector((a0.x, FAR, 0))]
    desk.add([lid(q, .008) for q in ring], [(0, 1, 2, 5), (5, 2, 3, 4)], 'desk'); desk.add([lid(q) for q in ring], [(5, 2, 1, 0)], 'desk')
    for u in (.12, .88):
        for w in (.02, .92): q = a.lerp(b, u); q = Vector((q.x, q.y + (WALL_Y - q.y) * w + (.012 if w < .1 else 0), 0)); desk.screw(Frame(lid(q, .008), (1, 0, 0), (0, 1, -.15 if q.y > FAR else 0)), .0052, u * 200 + w * 70)
at = lambda pts, z: [Vector((p.x, p.y, z)) for p in pts]
strip(desk, at(outer, TOP - .020), at(outer, TOP + .008), 'desk', .05)        # the lip turned down
strip(desk, at(under, TOP - .020)[::-1], at(under, TOP)[::-1], 'desk', .08)
for p, s in ((0, 1), (-1, -1)):
    a = outer[p]; e = [at([a], TOP - .020)[0], at([a], TOP + .008)[0], lid(Vector((a.x, FAR, 0)), .008), lid(Vector((a.x, WALL_Y, 0)), .008), lid(Vector((a.x, WALL_Y, 0))), lid(Vector((a.x, FAR, 0)), -.004), Vector((a.x, a.y + .010, TOP - .020))]
    desk.add(e, [tuple(range(7))[::s]], 'desk')

UP, T = -.004, .004
def black_plate(fr, w, h, mat='black'):
    desk.block(fr, w, h, T, mat, .0012, 2)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(fr.sub(x * (w / 2 - .009), y * (h / 2 - .009), T), .0046, x * 40 + y * 25 + 30)

def needle(name, fr, holder, length, mat, tail=.010, wide=.0030, hub=.0050, up=0.0, rest=0.0):
    """Drawn at `rest` degrees anticlockwise from the top."""
    q = moving(name, fr, holder); g = fr.sub(turn=rest)
    q.add([g.p(-wide * .5, -tail, up), g.p(wide * .5, -tail, up), g.p(wide * .55, length * .55, up), g.p(0, length, up), g.p(-wide * .55, length * .55, up)], [(0, 1, 2, 3, 4)], mat)
    q.lathe(g, [(hub, up - .0010), (hub, up + .0016), (hub * .7, up + .0026)], mat, 18)

# Air gauges: a black board turned to the driver.
G = B['G'].f.sub(.004, UP); HOLDERS['G'] = G
black_plate(G, .334, .262)
def gauge(x, y, r, rect):
    fr = G.sub(x, y, T)
    desk.lathe(fr, [(r + .0085, 0), (r + .0085, .013), (r + .0068, .0165), (r + .0022, .0175), (r + .0008, .0165), (r, .0060)], 'plastic', 48, cap=False)
    for a in (45, 135, 225, 315): desk.screw(fr.sub((r + .0046) * cos(radians(a)), (r + .0046) * sin(radians(a)), .0168), .0018, a)
    faces.disc(fr, r + .0006, 'face_air_glow', rect, .0064, 40); glass.lathe(fr, [(r + .0004, .0150)], 'glass', 32)
    return fr.sub(0, 0, .0085)
def small_needle(name, g, mat='needle_glow', length=.0350, up=0.0, wide=.0026, rest=135): needle(name, g.sub(0, 0, up), 'G', length, mat, .009, wide, .0040, rest=rest)
g = gauge(-.090, .0600, .0570, 'BP'); needle('Needle_bp', g, 'G', .0475, 'needle_glow', .013, .0036, .0055, rest=135)
g = gauge(.052, .066, .0430, 'AFI'); small_needle('Needle_flow_mark', g, 'red', wide=.0020, rest=118); small_needle('Needle_flow', g, up=.0020)
g = gauge(-.110, -.0735, .0430, 'AR'); small_needle('Needle_ar', g); small_needle('Needle_pr', g, 'pointer', .0280, .0022)
g = gauge(.000, -.0745, .0430, 'BC'); small_needle('Needle_bc', g)
g = gauge(.110, -.0735, .0430, 'MR'); small_needle('Needle_mr', g); small_needle('Needle_fp', g, 'pointer', .0280, .0022)
for n, x, y in (('p_bp', -.020, .119), ('p_afi', .118, .118), ('p_ar', -.112, -.0142), ('p_bc', .000, -.0156), ('p_mr', .112, -.0142)): label(desk, G.sub(x, y, T), n)
# Their pipes, out of the board's foot into the block.
for x in (-.118, -.100, .0, .100, .118): q = G.sub(x, -.131, .010); desk.lathe(Frame(q.c, q.r, q.n), [(.0065, -.002), (.0065, .012), (.0045, .013), (.0045, .055)], 'brass', 10, cap=False)

# The four upright meters, curved scales behind bulging glass.
M = B['M'].f.sub(0, UP + .004); HOLDERS['M'] = M
def bulge(part, fr, w, h, mat, rect, at, high, n=12):
    v, uv, f = [], [], []
    for j in range(n + 1):
        t = j / n; z = at + high * (1 - (2 * t - 1) ** 2)
        for i in (0, 1): v.append(fr.p((i - .5) * w, (t - .5) * h, z)); uv.append(S.uv(rect, i, t) if rect else (i, t))
        if j: k = 2 * j; f.append((k - 2, k - 1, k + 1, k))
    part.add(v, f, mat, uv, True)
HIGH = .012
def on_scale(t): u = SCALE * (t - .5) / MH; return u * MH * .001, .0065 + HIGH * (1 - (2 * u) ** 2)
for i, (n, plate) in enumerate((('AM', 'p_am'), ('UM1', 'p_u1'), ('UM2', 'p_u2'), ('UA', 'p_ua'))):
    f = M.sub((i - 1.5) * .0845, -.006); w, h = .076, .168
    # Housing: a cap above and below a sunken scale, curved cheeks at the sides.
    for s in (-1, 1):
        desk.block(f.sub(0, s * (h / 2 - .0125)), w, .025, .016, 'plastic', .004, 2); desk.screw(f.sub(0, s * (h / 2 - .011), .016), .0050, 20 + i * 35)
        v, q = [], []
        for j in range(13):
            t = j / 12; y = (t - .5) * MH * .001; z = .010 + (HIGH + .004) * (1 - (2 * t - 1) ** 2); x0, x1 = s * MW * .0005, s * w / 2; v += [f.p(x0, y, .003), f.p(x0, y, z), f.p(x1, y, z - .002), f.p(x1, y, 0)]
            if j:
                for m in range(3): k = 4 * j + m; e = (k - 4, k - 3, k + 1, k); q.append(e if s > 0 else e[::-1])
        desk.add(v, q, 'plastic', None, True)
    bulge(faces, f, MW * .001, MH * .001, 'face_meter_glow', n, .0062, HIGH); bulge(glass, f, MW * .001, MH * .001, 'glass', None, .0108, HIGH + .003)
    label(desk, f.sub(0, h / 2 + .014), plate)
    def pointer(name, t, x, w): y, z = on_scale(t); a = f.sub(x, y, z + .0012); q = moving(name, a, 'M'); q.block(a, w, .0022, .0008, 'pointer', .0002, 1)
    if n == 'AM': pointer('Needle_am', .40, -.0195, .017)
    elif n == 'UA': pointer('Needle_ua_line', 0, -.0165, .020); pointer('Needle_ua_aux', 0, .0085, .012)
    else: pointer('Needle_' + n.lower(), 0, -.0195, .017)

# Switch box: eight levers above, eight below, the label window between; the key of the box at its right.
K = B['B'].f.sub(-.010, UP + .012); HOLDERS['B'] = K
desk.block(K, BL_W * .001, BL_H * .001, .020, 'black', .003, 2); lettered(desk, K, 'BL', .0203)
for x in (-1, 1):
    for y in (-1, 1): desk.screw(K.sub(x * .1035, y * .0765, .020), .0036, 30 * x + 60 * y)
desk.block(K.sub(0, 0, .0195), .206, .036, .0040, 'plastic', .001, 1); faces.quad(K.sub(0, 0, .0238), .202, .032, 'face_labels_glow', 'BLWIN', 0, 4); glass.quad(K.sub(0, 0, .0250), .202, .032, 'glass')
def lever(part, fr, angle, w=.0165, mat='plastic'):
    """A key like a piano's, about the point `fr`; positive: its end down."""
    a = radians(angle); g = Frame(fr.c, fr.r, fr.u * cos(a) + fr.n * sin(a)); part.block(g, w * .82, .0110, .016, mat, .0015, 1, at=-.002); part.block(g.sub(0, 0, .010), w, .0170, .020, mat, .0030, 2)
ON, OFF = 14, -14
for names, y in ((BL_TOP, .055), (BL_LOW, -.055)):
    for i, n in enumerate(names):
        f = K.sub((i - 3.5) * BL_PITCH * .001, y, .0200); desk.block(f, .0190, .026, .0014, 'dark', .0004, 1); f = f.sub(0, 0, .002)
        if n in ('BLPRF', 'BLPRD'): lever(moving('Switch_' + n.lower(), f, 'B'), f, 0)
        # The breaker's own, the compressors and the blowers stand as in any running engine; the rest off.
        else: lever(desk, f, ON if n in ('BLDJ', 'BLCP', 'BLVMT') else OFF, mat='red' if n == 'BLSN' else 'plastic')
desk.block(K.sub(-.025, .063, .042), .034, .010, .0060, 'red', .002, 1)     # the bar that joins the two of BLSN
k = K.sub(.1155, -.050); desk.lathe(k, [(.0130, 0), (.0130, .016), (.0105, .019)], 'nickel', 20); desk.block(k.sub(0, -.020, .012), .008, .050, .006, 'steel', .002, 1); desk.ball(k.p(0, -.048, .016), .0080, 'steel', 14, 8)

# Signal lamps: ten round domes in two columns.
L = B['L'].f.sub(0, UP - .001); HOLDERS['L'] = L
desk.block(L, LAMP_W * .001 + .004, LAMP_H * .001 + .004, .012, 'black', .002, 2); lettered(desk, L, 'LB', .0122, .002)
for i, (n, _, colour) in enumerate(LAMPS):
    x, y = lamp_at(i); f = L.sub(x * .001, y * .001, .0122); desk.lathe(f, [(.0110, 0), (.0110, .003), (.0096, .0042)], 'nickel', 24, cap=False)
    q = moving('Lamp_' + n.lower(), f, 'L') if n in ('LSGR', 'LSB') else desk
    q.lathe(f, [(.0095, .0010), (.0095, .0060), (.0088, .0092), (.0066, .0118), (.0036, .0131), (0, .0135)], 'lens_' + colour, 24)

# Display: the text window, its keys, the red number of the notch.
D = B['D'].f.sub(.002, UP); HOLDERS['D'] = D
desk.block(D, DISP_W * .001, DISP_H * .001, .010, 'cast', .002, 2); lettered(desk, D, 'DP', .0102, .002, cut=8)
for x in (-1, 1):
    for y in (-1, 1): desk.screw(D.sub(x * .089, y * .105, .0102), .0042, 25 * x + 70 * y)
f = D.sub(-.014, .068, .0106); q = moving('Screen_text', f, 'D'); q.quad(f, .130, .040, 'dark')
for i in range(5): desk.block(D.sub(-.072 + .036 * i, .027, .0102), .024, .015, .0042, 'lens_yellow' if i == 4 else 'plastic', .002, 2)
desk.lathe(D.sub(.074, .070, .0102), [(.0085, 0), (.0085, .003), (.0070, .0060), (0, .0085)], 'lens_red', 18)
f = D.sub(-.020, -.050, .0106); q = moving('Screen_notch', f, 'D'); q.quad(f, .112, .064, 'dark')
for x, y, w, h in ((-20, -13.5, 126, 3), (-20, -86.5, 126, 3), (-82, -50, 3, 76), (42, -50, 3, 76)): desk.block(D.sub(x * .001, y * .001, .0100), w * .001, h * .001, .0024, 'plastic', .0008, 1)
for y in (-.030, -.076): t = D.sub(.072, y, .0102); desk.lathe(t, [(.0075, 0), (.0075, .0025), (.0045, .0030), (.0045, .0060)], 'nickel', 14); desk.rod(t.p(0, 0, .005), t.p(0, -.006, .021), .0022, .0030, 'steel', 10)


# --- on the desk -----------------------------------------------------------------------

# The controller's wheel, almost flat on its column; it stands at 0, the pointer to the driver.
P = Frame((-.735, 8.085, MID_TOP + .015), (1, 0, 0), (0, cos(.10), sin(.10))); HOLDERS['MP'] = P
desk.lathe(P, [(.136, -.020), (.136, .002), (.1345, .004)], 'black', 56); desk.disc(P, .1345, 'board', 'MP', .0043, 56)
for a in (57, 123, 213, 327): desk.screw(P.sub(.126 * cos(radians(a)), .126 * sin(radians(a)), .0043), .0042, a + 20)
desk.lathe(P, [(.046, .004), (.044, .014), (.030, .020), (.026, .046)], 'cast', 32)
f = P.sub(0, 0, .046); q = moving('Handle_notch', f, 'MP'); R = .094
v, fc = [], []
for i in range(56):
    a = 2 * pi * i / 56
    for k in range(10): t = 2 * pi * k / 10; v.append(f.p((R + .0100 * cos(t)) * cos(a), (R + .0100 * cos(t)) * sin(a), .012 + .0085 * sin(t))); fc.append((i * 10 + k, ((i + 1) % 56) * 10 + k, ((i + 1) % 56) * 10 + (k + 1) % 10, i * 10 + (k + 1) % 10))
q.add(v, fc, 'plastic', None, True)
for a in (90, 210, 330):
    g = f.sub(turn=a - 90); q.prism([g.p(-.0110, .018, .006), g.p(.0110, .018, .006), g.p(.0075, R - .004, .008), g.p(-.0075, R - .004, .008)], f.n * .0085, 'plastic', .002, 2)
q.lathe(f, [(.0270, 0), (.0270, .014), (.0225, .0200), (.0120, .0225), (.0120, .0260), (.0085, .0285), (0, .0290)], 'plastic', 32); q.lathe(f, [(.0080, .0286), (.0070, .0310), (0, .0318)], 'nickel', 6)
q.prism([f.p(-.0105, -.020, .006), f.p(.0105, -.020, .006), f.p(0, -.083, .011)], f.n * .009, 'red', .001, 1)       # the pointer
label(desk, upright(-.735, FY, MID_TOP - .022), 'p_way')

def boss(fr, mat, r=.020, h=.022): desk.lathe(fr, [(r * 1.25, 0), (r * 1.25, .004), (r, .007), (r, h), (r * .8, h + .003)], mat, 24)
# MPS, field weakening: a black ball on a brass boss. It stands at 0, the far mark.
f = FLOOR(-.485, 8.215, MID_TOP); desk.block(f.sub(.016), .096, .116, .002, 'dark', .001, 1); lettered(desk, f.sub(.016), 'MPSP', .0022, .001); g = f.sub(-.008, 0, .002); boss(g, 'brass')
h = g.sub(0, 0, .020, 48); desk.lathe(g, [(.0125, .022), (.0125, .034), (.009, .037)], 'steel', 20); desk.rod(h.p(0, 0, .008), h.p(.055, 0, .016), .0055, .0048, 'steel', 12); desk.ball(h.p(.064, 0, .018), .0125, 'plastic', 20, 12)
label(desk, f.sub(-.075, .040), 'p_mps')
# MPJ, the reverser: a removable handle. At 0 it points right, forward is away from the driver.
f = FLOOR(-.485, 8.040, MID_TOP); HOLDERS['MPJ'] = f; desk.block(f.sub(.016), .096, .100, .002, 'dark', .001, 1); lettered(desk, f.sub(.016), 'MPJP', .0022, .001); g = f.sub(-.008, 0, .002); boss(g, 'cast', .021, .020)
h = g.sub(0, 0, .0235); q = moving('Handle_reverser', h, 'MPJ'); q.lathe(h, [(.0150, 0), (.0150, .012), (.0125, .0150), (0, .0155)], 'steel', 24); q.block(h.sub(.034, 0, .002), .062, .0115, .0085, 'steel', .003, 2)
q.lathe(h.sub(.062, 0, .0095), [(.0060, 0), (.0080, .008), (.0085, .030), (.0060, .040), (0, .042)], 'plastic', 16); label(desk, f.sub(-.075, -.030), 'p_mpj')
# ZPT, the pantographs, on the right block.
f = FLOOR(-.125, 8.095, RIGHT_TOP); HOLDERS['ZPT'] = f; desk.lathe(f, [(.061, 0), (.061, .003)], 'black', 40); desk.disc(f, .0605, 'board', 'ZPTP', .0032, 40); boss(f.sub(0, 0, .003), 'cast', .018, .018)
h = f.sub(0, 0, .024); q = moving('Handle_zpt', h, 'ZPT'); q.lathe(h, [(.0130, 0), (.0130, .012), (.010, .015), (0, .0155)], 'steel', 20); q.rod(h.p(0, 0, .007), h.p(0, .044, .013), .0050, .0045, 'steel', 12); q.ball(h.p(0, .051, .014), .0105, 'plastic', 18, 10)
label(desk, f.sub(0, -.076), 'p_zpt')
# Cab lights, on the front of the right block.
g = upright(-.120, RY, 2.575); HOLDERS['ZLC'] = g; desk.block(g, .20, .10, .003, 'black', .001, 1); label(desk, g.sub(0, -.034, .003), 'p_zlc')
for x, name in ((-.030, 'Switch_zlc'), (.030, '')):
    t = g.sub(x, .008, .003); desk.lathe(t, [(.0100, 0), (.0100, .003), (.0060, .0040), (.0060, .0070)], 'nickel', 16); q = moving(name, t.sub(0, 0, .005), 'ZLC') if name else desk
    b = t.p(0, 0 if name else .009, .024); q.rod(t.p(0, 0, .005), b, .0028, .0040, 'steel', 10); q.ball(b, .0042, 'steel', 10, 6)
# Push buttons in bright rings on the front of the middle block, and one (BPSW2) beside the wheel.
def push(g, mat): desk.lathe(g, [(.0190, 0), (.0190, .006), (.0165, .009), (.0140, .009), (.0135, .006)], 'steel', 24, cap=False); desk.lathe(g, [(.0132, .004), (.0132, .008), (.010, .0095), (0, .0100)], mat, 20)
for x, n, m in ((-.950, 'p_bpp', 'lens_green'), (-.885, 'p_bpr', 'lens_red'), (-.415, 'p_bpt', 'lens_yellow'), (-.350, 'p_bpq', 'plastic')): g = upright(x, FY, 2.650); push(g, m); label(desk, g.sub(0, -.034), n)
push(FLOOR(-.945, 8.155, MID_TOP), 'red')

# The two brake valves on the left block, cast bodies with a handle lying flat; the red one is the train brake.
def valve(f, base=.050, h=.108):
    desk.lathe(f, [(base * 1.18, 0), (base * 1.18, .010), (base * 1.05, .014), (base * .80, .024), (base * .74, .062), (base * .90, .070), (base * .92, .094), (base * .70, h - .006), (base * .40, h)], 'cast', 32)
    for a in range(4): t = radians(45 + 90 * a); bolt(desk, f.sub(base * cos(t), base * sin(t), .013), .0055, .0060)
    for a in range(6): t = radians(60 * a); bolt(desk, f.sub(base * .74 * cos(t), base * .74 * sin(t), .0950), .0036, .0040)
    for a in (20, 160): t = radians(a); d = f.r * cos(t) + f.u * sin(t); desk.rod(f.c + d * base * .7 + f.n * .042, f.c + d * base * 1.35 + f.n * .042, .012, .012, 'cast', 14)
A = FLOOR(-1.130, 7.975, LEFT_TOP); HOLDERS['A9'] = A; valve(A)
RUN = -42.0     # drawn in Running, left of the driver's side; to apply it goes towards the driver and on to the right
f = A.sub(0, 0, .108); q = moving('Handle_a9', f, 'A9'); h = f.sub(turn=RUN); q.lathe(f, [(.0210, 0), (.0210, .014), (.0180, .018), (.0100, .021), (0, .0215)], 'red', 28); q.lathe(f, [(.0070, .021), (.0070, .0245), (.0055, .0255)], 'nickel', 6)
q.prism([h.p(-.0130, -.012, .002), h.p(.0130, -.012, .002), h.p(.0085, -.086, .007), h.p(-.0085, -.086, .007)], f.n * .0115, 'red', .003, 2); q.lathe(h.sub(0, -.082, .013), [(.0085, 0), (.0115, .010), (.0120, .036), (.0095, .046), (0, .049)], 'red', 20)
label(desk, A.sub(.012, -.078), 'p_a9')
V2 = FLOOR(-1.335, 7.985, LEFT_TOP); valve(V2, .044, .096); h = V2.sub(0, 0, .096, 28); desk.lathe(h, [(.0180, 0), (.0180, .012), (.0150, .016), (0, .0185)], 'plastic', 24)
desk.prism([h.p(-.0110, -.010, .002), h.p(.0110, -.010, .002), h.p(.0075, -.076, .006), h.p(-.0075, -.076, .006)], h.n * .010, 'plastic', .003, 2); desk.ball(h.p(0, -.082, .013), .0130, 'plastic', 18, 10); label(desk, V2.sub(0, -.082), 'p_sa9')
# Horn: two small lever valves lying behind them. The lever is pressed down.
def lever_valve(f, name=''):
    desk.block(f, .034, .070, .006, 'cast', .002, 1); desk.lathe(Frame(f.p(0, .036, .020), f.r, f.n), [(.0110, 0), (.0135, .003), (.0135, .062), (.0110, .066)], 'brass', 20); desk.block(f.sub(0, .012, .030), .012, .020, .012, 'brass', .002, 1)
    g = f.sub(0, .012, .040); q = moving(name, g, 'HORN') if name else desk; q.block(g.sub(0, -.034), .0150, .086, .0055, 'red', .0022, 2); q.lathe(Frame(g.p(-.009, 0, -.001), g.n, g.u), [(.0035, 0), (.0035, .018)], 'steel', 10)
f = FLOOR(-1.085, 8.105, LEFT_TOP); HOLDERS['HORN'] = f; lever_valve(f, 'Handle_horn'); lever_valve(FLOOR(-1.150, 8.090, LEFT_TOP)); label(desk, FLOOR(-1.215, 8.085, LEFT_TOP), 'p_horn')

# On the ledge under each windscreen: the wiper's air motor, its pipes and a small hand lever.
for s in (-1, 1):
    y = front(2.99) - .055; z = LID_BACK + .017
    if s > 0: z = 2.965; desk.block(FLOOR(1.02, front(2.95) - .050, z - .012), .30, .105, .012, 'wall', .003, 1)
    f = FLOOR(s * .985, y, z); desk.block(f, .135, .052, .010, 'cast', .003, 1); b = Frame(f.p(-.052, 0, .032), f.u, f.n); desk.lathe(b, [(0, 0), (.0200, 0), (.0225, .004), (.0225, .096), (.0200, .100)], 'cast', 24)
    desk.rod(f.p(.010, .010, .036), f.p(.010, .050, .044), .010, .010, 'steel', 14); wire(desk, [f.p(.050, 0, .032), f.p(.085, 0, .034), f.p(.100, .012, .022), f.p(.100, .018, -.004)], .0045, 'brass', 8)
    v = f.sub(.140, -.002); desk.lathe(v, [(.0110, 0), (.0110, .016), (.0070, .018)], 'brass', 16); g = v.sub(0, 0, .018); q = desk
    if s < 0: HOLDERS['WIPE'] = v; q = moving('Handle_wiper', g, 'WIPE')
    q.lathe(g, [(.0065, 0), (.0065, .006), (0, .0068)], 'steel', 14); q.block(g.sub(.016, 0, .001), .040, .0080, .0045, 'red', .0015, 1)
# The assistant's side: a horn valve, a lever, the red flap of the emergency brake.
lever_valve(FLOOR(1.05, 8.24, LOW_TOP))
f = FLOOR(.70, 8.30, LOW_TOP); boss(f, 'cast', .022, .024); desk.rod(f.p(0, 0, .020), f.p(-.060, -.020, .038), .006, .005, 'steel', 12); desk.ball(f.p(-.070, -.023, .041), .013, 'plastic', 16, 10)
f = FLOOR(1.355, 8.21, LOW_TOP); desk.block(f, .070, .110, .034, 'cast', .005, 2); g = Frame(f.p(0, .04, .040), f.r, f.u * .94 + f.n * -.20); desk.block(g.sub(0, -.055), .058, .120, .008, 'red', .003, 2); desk.rod(f.p(0, .055, .016), f.p(0, .46, .016), .013, .013, 'steel', 12)

# The speed recorder: a grey-green box on a steel bracket on the pillar, turned to the driver.
SP = board((.020, 8.462, 3.235), -.50, .03); HOLDERS['SP'] = SP
W, H = SPW * .001 + .012, SPH * .001 + .012
desk.block(SP, W, H, .105, 'cast', .006, 3, at=-.101); lettered(desk, SP, 'SP', .0043, .002, cut=10)
g = Frame((0, front(3.235), 3.235), (1, 0, 0), (0, -LEAN, 1)); desk.block(g, .130, .220, .010, 'steel', .003, 1); desk.rod(SP.p(0, 0, -.095), g.p(0, 0, .005), .032, .032, 'steel', 20)
for x in (-1, 1):
    for y in (-1, 1): bolt(desk, g.sub(x * .050, y * .092, .010)); desk.screw(SP.sub(x * (W / 2 - .012), y * (H / 2 - .012), .004), .0042, 30 * x + 20 * y)
dial = SP.sub(0, .034, .0043); r = SPR * .001
faces.disc(dial, r, 'face_speed_glow', 'SP', .0004, 64, .034)
desk.lathe(dial, [(r + .0065, 0), (r + .0065, .0080), (r + .0045, .0098), (r + .0012, .0098), (r, .0006)], 'plastic', 64, cap=False); glass.lathe(dial, [(r + .0006, .0082)], 'glass', 48)
needle('Needle_speed', dial.sub(0, 0, .0034), 'SP', .0710, 'ink', .020, .0052, .0100)
f = SP.sub(0, .034 - .044, .0062); q = moving('Screen_speed_window', f, 'SP'); q.quad(f, .066, .020, 'dark')
for j in range(3):
    for i in range(6): desk.block(SP.sub(-.0675 + .027 * i, -.0815 - .0165 * j, .0043), .0210, .0125, .0028, 'plastic' if i < 5 else 'yellow', .0012, 1)
for x, m in ((-.080, 'lens_red'), (.082, 'lens_yellow')): desk.lathe(SP.sub(x, .108, .0043), [(.0055, 0), (.0055, .002), (.0040, .0050), (0, .0060)], m, 14)
wire(desk, [SP.p(.05, -.13, -.06), SP.p(.055, -.19, -.05), Vector((.05, front(2.98) - .03, 3.00)), Vector((.05, front(2.9) - .02, 2.90))], .008, 'rubber', 8)


# --- into the scene, shade, export -----------------------------------------------------

exec(compile(_wap7[_wap7.index('def build(part):'):_wap7.index('for o in list(bpy.context.scene.objects):')], 'cab tools (build_cab_desk_wap7.py)', 'exec'))
for o in list(bpy.context.scene.objects):
    if not o.name.startswith('Frame_'): bpy.data.objects.remove(o, do_unlink=True)
objects = [build(p) for p in Part.all]
bpy.context.view_layer.update()

def shade(objs, rays, reach=.42):
    """Occlusion into the vertex colours: how much of the room each point sees."""
    from mathutils.bvhtree import BVHTree
    import random
    random.seed(7); v, f = [], []
    for o in objs:
        if o.name.startswith(('Glass', 'Screen', 'Faces')): continue
        b = len(v); v += [o.matrix_world @ q.co for q in o.data.vertices]; f += [tuple(b + k for k in p.vertices) for p in o.data.polygons]
    b = len(v); v += [Vector(p) for p in ((-1.48, 6.93, 1.72), (1.48, 6.93, 1.72), (1.48, 8.7, 1.72), (-1.48, 8.7, 1.72))]; f.append((b, b + 1, b + 2, b + 3))      # the vehicle's floor
    tree = BVHTree.FromPolygons(v, f)
    dirs = [Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized() for _ in range(rays)]
    for o in objs:
        faced = o.name == 'Faces'; me = o.data; col = me.color_attributes.new('Shade', 'BYTE_COLOR', 'CORNER'); m3 = o.matrix_world.to_3x3(); seen = {}
        for li, loop in enumerate(me.loops):
            n = (m3 @ me.corner_normals[li].vector).normalized(); key = (loop.vertex_index, round(n.x, 2), round(n.y, 2), round(n.z, 2))
            if key not in seen:
                if o.name.startswith(('Glass', 'Screen')): seen[key] = 1.0
                else:
                    p = o.matrix_world @ me.vertices[loop.vertex_index].co + n * (.0075 if o.name == 'Room' else .0008); free = total = 0.0
                    for d in dirs:
                        w = d.dot(n)
                        if w <= .02: continue
                        total += w; hit = tree.ray_cast(p, d, reach)
                        free += w if hit[0] is None else w * min(1.0, hit[3] / reach) ** .7
                    k = free / max(total, 1e-6); seen[key] = max(.62 if faced else (.45 if o.parent else .30 if o.name == 'Room' else .18), k)
            k = seen[key]; col.data[li].color = (k, k, k, 1)

shade(objects, 20 if FAST else 128)
tris = 0
for o in objects:
    o.data.calc_loop_triangles(); tris += len(o.data.loop_triangles)
    if len(o.data.loop_triangles) > 1500: print('WAP4DESK', o.name, len(o.data.loop_triangles), len(o.data.materials), 'materials')
print('WAP4DESK triangles', tris, 'nodes', len(objects))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'wap4_desk.glb'), export_format='GLB', export_yup=True, export_animations=False, use_active_scene=True,
    export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_image_format='AUTO', export_cameras=False, export_lights=False)
if '--save' in sys.argv: bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, '.local', 'cabs', 'wap4_desk.blend'))
