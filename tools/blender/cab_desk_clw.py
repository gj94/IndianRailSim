"""The driver's desk of the Chittaranjan three-phase locomotives: the WAP7's, and with it the
WAP5's (docs/cabs/wap7.md, docs/cabs/wap5.md: the same panels, word for word).

Original geometry and drawing by gj94, after the photographs and manuals listed there (looked
at only; nothing was copied from them). Colours, screws and finish follow the author's own cab
(wap7_photoreal_v02, components/cab_interiors.py). Built in the WAP7's place: its desk top at
2.423 m, its board A 8.80 m ahead; another cab moves it with cab_kit.shift().
"""
from cab_kit import *


# --- the drawings ----------------------------------------------------------------------

A_W, A_H, C_W, B_W = 700, 320, 640, 322      # millimetres
SPEED_R = 92.0
DDU_W, DDU_H, SCREEN_W, SCREEN_H = 338, 229, 226, 169.5     # 1.07 times the real unit (316 x 214, 10.4 inches)

SWITCHES_A = [('ZPT', -170, ('', '')), ('BLDJ', -122, ('OFF', 'ON')), ('BLCP', -74, ('OFF', 'MAN')), ('BLHO', -26, ('OFF', 'ON')), ('ZTEL', 45, ('OFF', 'ON'))]
LAMPS_A = [('LSDJ', 45, 'red'), ('LSHO', 120, 'amber'), ('LSP', 195, 'amber'), ('LSAF', 270, 'red')]
BUTTONS_A = [('BPCS', 105, 'green'), ('BPPB', 165, 'red'), ('BPVR', 225, 'yellow')]
SWITCHES_C1 = [('ZLC', 82), ('ZLI', 124), ('ZLDD', 166)]
SWITCHES_C2 = [('BLPR', 104, ('R', 'F')), ('ZPRD', 148, ('FULL', 'DIM')), ('ZLFW', 199, ('OFF', 'ON')), ('ZLFR', 241, ('OFF', 'ON'))]

def ticks(cx, cy, r, a0, a1, n, big, mid, sizes, widths, colour):
    """Strokes inwards from r, from a0 to a1 degrees clockwise from the top."""
    for i in range(n + 1):
        a = radians(a0 + (a1 - a0) * i / n); k = 0 if i % big == 0 else 1 if mid and i % mid == 0 else 2; q = r - sizes[k]
        S.line(cx + q * sin(a), cy + q * cos(a), cx + r * sin(a), cy + r * cos(a), widths[k], colour)

# What a WAP5 of about 2020 has otherwise on the same desk (docs/cabs/wap5.md): a black parking brake gauge, a red
# ball on the horn stick with its two tones named. build_cab_desk_wap5.py sets it.
WAP5 = False
# What a WAG-9 has otherwise (docs/cabs/wag9.md): a pale square speedometer with small keys under its dial, and no
# hotel load, so that the holes of its lamp and its switch are stopped. build_cab_desk_wag9.py sets it.
WAG9 = False
MEMOTEL = False           # that speedometer alone (the Amrit Bharat's WAP5)
MEMO = (.36, .47, .45)      # that speedometer's housing

def draw():
    # Board A: ground and lettering of the whole black plate.
    S.rect('A', A_W, A_H, 3.9, BLACK)
    for n, x, _ in LAMPS_A:
        if not (WAG9 and n == 'LSHO'): S.text(n, x, 76, 7.2)
    S.text('UBA', -285, 25, 6.6); S.text('U', -202, 1, 6.6); S.text('BOGIE 1', -138, 1, 6.6); S.text('BOGIE 2', -74, 1, 6.6)
    S.text('LSVW', 240, -12, 7.2); S.text('LSCE', -316, -76, 7.2)
    S.text('ZBAN', 45, -10, 7.2); S.text('OFF', 58, 37, 4.6, align='LEFT'); S.text('ON', 58, 21, 4.6, align='LEFT')
    S.text('BL', -252, -84, 7.2); S.text('C', -266, -31, 4.6); S.text('OFF', -252, -27, 4.6); S.text('D', -238, -31, 4.6)
    for n, x, (a, b) in SWITCHES_A:
        if WAG9 and n == 'BLHO': continue
        S.text(n, x, -97, 7.2); S.text(a, x + 11.5, -47, 4.4, align='LEFT'); S.text(b, x + 11.5, -63, 4.4, align='LEFT')
        if n == 'BLCP': S.text('AUTO', x + 11.5, -55, 4.4, align='LEFT')
        if n == 'BLHO': S.text('0', x + 11.5, -55, 4.4, align='LEFT')
    for n, x, _ in BUTTONS_A: S.text(n, x, -90, 7.2)
    # Board C, the part right of the display unit.
    S.rect('C', 300, A_H, 3.9, BLACK)
    o = 170  # its middle, from the middle of the board
    for n, x in SWITCHES_C1:
        S.text(n, x - o, 62, 6.4); S.text('OFF', x - o + 11, 110, 4.2, align='LEFT'); S.text('ON', x - o + 11, 94, 4.2, align='LEFT')
    for n, x, (a, b) in SWITCHES_C2:
        S.text(n, x - o, -90, 6.4); S.text(a, x - o + 11, -42, 4.2, align='LEFT'); S.text(b, x - o + 11, -58, 4.2, align='LEFT')
        if n == 'BLPR': S.text('OFF', x - o + 11, -50, 4.2, align='LEFT')
    S.text('LSFI', 58 - o, 0, 6.4); S.text('BPFA', 58 - o, -76, 6.4); S.text('BPFL', 288 - o, -116, 6.4)
    # Air gauges: black dials, white figures.
    air_dial('BC', 7, 1, 5, ['PRESSURE', 'BRAKE CYLINDERS'], ('BOGIE 1', 'BOGIE 2'))
    air_dial('MRFP', 12, 2, 4, ['PRESSURE'], ('MAIN RES.', 'FEED PIPE'))
    S.rect('BP', 124, 124, 5, BLACK); r = 54.5
    S.arc(0, 0, r - .5, r, -135, 135, IVORY); ticks(0, 0, r, -135, 135, 70, 10, 5, (6.4, 4.4, 2.8), (.9, .6, .5), IVORY)
    for i in range(8): a = radians(-135 + 270 * i / 7); S.text(str(i), 41.5 * sin(a), 41.5 * cos(a), 6.6)
    S.text('PRESSURE', 0, 24, 3.8); S.text('BRAKE PIPE', 0, 17.5, 4.6); S.text('kg/cm²', 0, -23, 4.6)
    S.rect('AF', 124, 124, 5, WHITE); ticks(0, 0, 55, -135, 135, 50, 5, 0, (6.5, 4, 3.8), (.8, .5, .45), INK)
    S.text('AIR FLOW', 0, 25, 4.6, INK); S.text('INTO BRAKE PIPE', 0, 18.5, 3.2, INK); S.text('MIN', -26, -39, 3.6, INK); S.text('MAX', 26, -39, 3.6, INK)
    ground, ink = (BLACK, IVORY) if WAP5 else (WHITE, INK)
    S.rect('PB', 104, 104, 5, ground); ticks(0, 0, 45, -135, 135, 40, 5, 0, (5.5, 4, 3.2), (.7, .5, .4), ink)
    S.text('PARK BRAKE' if WAP5 else 'PARKING BRAKE', 0, 17, 3.7, ink); S.text('kg/cm²', 0, -20, 3.7, ink)
    # Upright meters.
    S.rect('UBA', 88, 88, 5, WHITE); cx, cy, r = -26, -26, 58
    S.arc(cx, cy, r - 6.5, r - .5, 54, 66, GREEN); S.arc(cx, cy, r - .5, r, 0, 90, INK); ticks(cx, cy, r, 0, 90, 30, 10, 5, (8, 5.5, 3.6), (.8, .6, .45), INK)
    for i in range(4): a = radians(30 * i); S.text(str(i * 50), cx + (r + 5.6) * sin(a), cy + (r + 5.6) * cos(a), 5.6, INK, wide=.78)
    S.text('V', cx + 18, cy + 17, 9, INK)
    S.rect('U', 46, 112, 5, WHITE); S.box(12, -40 + 80 * 23.5 / 30, 4, 80 * 7 / 30, GREEN); scale(30, 10, lambda i: str(i)); S.text('kV', -10, 49.5, 5.2, INK)
    for n in ('B1', 'B2'):
        S.rect(n, 46, 112, 5, WHITE); S.box(12, 20, 4, 40, GREEN); S.box(12, -20, 4, 40, RED)
        scale(20, 5, lambda i: str(abs(i - 10) * 10)); S.text('TE', -12, 49.5, 4.6, INK); S.text('BE', -12, -49.5, 4.6, INK); S.text('%', 12, 49.5, 5, INK)
    speedometer(); throttle_plate(); a9_plate(); display_unit()
    for n, t, w in [('p_panel_b', 'PANEL B', 46), ('p_panel_a', 'PANEL A', 46), ('p_panel_c', 'PANEL C', 46), ('p_horn', 'HORN', 40), ('p_throttle', 'THROTTLE', 48),
                    ('p_reverser', 'REVERSER', 48), ('p_a9', 'AUTO BRAKE', 54), ('p_sa9', 'LOCO BRAKE', 54)]:
        S.rect(n, w, 11, 5, BLACK); S.text(t, 0, 0, 5.0)
    S.rect('p_pb', 60, 11, 5, DESK)
    if WAP5: S.text('PB', 0, 0, 7.2, INK)
    else: S.text('AR', -19, 0, 7.2, INK); S.text('PR', 19, 0, 7.2, INK)
    S.rect('stop', 88, 88, 5, YELLOW); word = 'EMERGENCY STOP'
    for i, ch in enumerate(word): a = -88 + 176 * i / (len(word) - 1); S.text(ch, 34.2 * sin(radians(a)), 34.2 * cos(radians(a)), 7.4, INK, turn=-a, bold=.03)

def scale(steps, big_every, name):
    """An upright scale 80 mm high, figures left of it."""
    S.line(0, -40, 0, 40, .5, INK)
    for i in range(steps + 1):
        y = -40 + 80 * i / steps; big = i % big_every == 0
        S.line(0, y, 8 if big else 4.8, y, .8 if big else .45, INK)
        if big: S.text(name(i), -2.2, y, 5.4, INK, align='RIGHT', wide=.78)

def air_dial(name, top, figure, fine, words, sides):
    """Two scales back to back: both zeros at the bottom, 170 degrees up each side."""
    S.rect(name, 124, 124, 5, BLACK); r = 54.5
    for s in (-1, 1):
        S.arc(0, 0, r - .5, r, s * 175, s * 5, IVORY); ticks(0, 0, r, s * 175, s * 5, top * fine, fine * figure, fine, (6.4, 4.6, 2.8), (.9, .7, .5), IVORY)
        for i in range(0, top + 1, figure): a = radians(s * (175 - 170.0 * i / top)); S.text(str(i), 42 * sin(a) + s * (1.4 if i in (0, top) else 0), 42 * cos(a), 5.8, wide=.8)
    for i, w in enumerate(words): S.text(w, 0, 27 - i * 6.2, 3.7)
    S.text(sides[0], -20, -10.5, 3.2); S.text(sides[1], 20, -10.5, 3.2); S.text('kg/cm²', 0, -24, 4.2)

SPEED_UP = .024             # that dial's middle above the housing's

def speedometer():
    """The instrument's black front: dial, number window, two rows of yellow keys."""
    if (WAG9 or MEMOTEL): S.rect('SP', 226, 246, 4.6, MEMO); y0 = SPEED_UP * 1000; r = SPEED_R
    else: S.rect('SP', 216, 288, 4.6, BLACK); y0 = 38; r = SPEED_R
    S.disc(0, y0, r + 3.2, (.05, .055, .055)); S.disc(0, y0, r, WHITE)
    ticks(0, y0, r - 3, -120, 120, 90, 10, 5, (12, 8.5, 4.6), (1.9, 1.1, .7), INK)
    for i in range(10): a = radians(-120 + 240 * i / 9.0); S.text(str(i * 20), 65.5 * sin(a), y0 + 65.5 * cos(a), 11.6, INK, wide=.82, bold=.03)
    S.text('km/h', 0, y0 + 36, 9.5, INK); S.box(0, y0 - 47, 64, 25, INK, 2)
    if (WAG9 or MEMOTEL):
        for i in range(5): S.text('1234E'[i], -66 + 23 * i, -90, 4.6, INK)
        return
    S.box(-88, 128, 7, 7, (.05, .3, .1), 3.4); S.box(88, 128, 7, 7, (.05, .3, .1), 3.4)
    S.box(0, -121, 196, 34, (.03, .032, .032), 3); S.box(62, -121, 24, 18, (.10, .11, .11), 2); S.text('MEMORY', -40, -121, 5)

def throttle_plate():
    S.rect('TH', 128, 236, 4.6, BLACK)
    for i, t in enumerate(['TE MAX', '2/3', '1/3', '0', '1/3', '2/3', 'BE MAX']):
        y = -34 + (3 - i) * 18.67; long = i in (0, 3, 6)
        S.line(-15 if long else -9, y, 8, y, 1.5, IVORY); S.text(t, -18.5 if long else -12.5, y, 7.0 if long else 6.0, align='RIGHT')
    S.text('TE', -48, -6, 6.4); S.text('BE', -48, -62, 6.4)
    for t, y in (('R', 97), ('0', 78), ('F', 59)): S.text(t, 50, y, 7.6)

A9_MARKS = [('RELEASE', 0), ('RUNNING', 20), ('INITIAL|APPL.', 46), ('FULL|SERVICE', 116), ('EMERGENCY', 137), ('NEUTRAL', 163)]
def a9_plate():
    S.rect('A9', 200, 200, 4.4, BLACK)
    for t, a in A9_MARKS:
        # Degrees anticlockwise from the driver's side, seen from above.
        x, y = sin(radians(a)), -cos(radians(a)); S.line(43 * x, 43 * y, 55 * x, 55 * y, 1.2, IVORY)
        turn = a - 90; rows = t.split('|')
        for i, w in enumerate(rows):
            off = (len(rows) - 1) * 3.6 - i * 7.2; nx, ny = -sin(radians(turn)), cos(radians(turn))
            S.text(w, 58 * x + nx * off, 58 * y + ny * off, 5.6, align='LEFT', turn=turn, wide=.76)

def display_unit():
    S.rect('DDU', DDU_W, DDU_H, 4.0, BLACK); x = -18; faint = (.36, .37, .36)
    S.text('DRIVER DISPLAY UNIT', x, 98.5, 8.4, faint, wide=1.05, bold=.03)
    S.box(x, 0, SCREEN_W + 5, SCREEN_H + 5, (.004, .004, .004), 1.5)
    orange, grey = (.72, .20, .02), (.27, .29, .29)
    S.text('USB', 131, 56, 6.4, faint); S.box(131, 18, 40, 60, orange, 2); S.box(131, -53, 40, 79, grey, 2)
    keys = [('ESC', 'up'), ('HOME', 'down'), ('MENU', 'enter')]; low = [('CLEAR', 'HOME'), ('sun', 'up'), ('more', 'down'), ('less', 'enter')]
    for rows, top, ground in ((keys, 37, orange), (low, -25, grey)):
        for j, pair in enumerate(rows):
            for i, k in enumerate(pair):
                kx, ky = 122 + 18.5 * i, top - 18.6 * j; S.box(kx, ky, 15.4, 14.8, INK, 2.4); S.box(kx, ky, 14.2, 13.6, ground, 2.0)
                if k == 'up': S.poly([(kx - 4.4, ky - 3.2), (kx + 4.4, ky - 3.2), (kx, ky + 4)], INK)
                elif k == 'down': S.poly([(kx - 4.4, ky + 3.2), (kx, ky - 4), (kx + 4.4, ky + 3.2)], INK)
                elif k == 'enter':
                    S.line(kx - 2, ky - 1, kx + 4.6, ky - 1, 1.3, INK); S.line(kx + 4, ky - 1, kx + 4, ky + 3.6, 1.3, INK); S.poly([(kx - 5, ky - 1), (kx - 1.6, ky - 3.6), (kx - 1.6, ky + 1.6)], INK)
                elif k == 'sun':
                    S.arc(kx, ky, 2.0, 3.0, 0, 360, INK)
                    for a in range(8): q = radians(45 * a); S.line(kx + 3.9 * sin(q), ky + 3.9 * cos(q), kx + 5.6 * sin(q), ky + 5.6 * cos(q), .7, INK)
                elif k in ('more', 'less'):
                    S.arc(kx, ky + 1.2, 3.0, 3.8, 0, 360, INK); S.arc(kx, ky + 1.2, 0, 3.4, 0, 180, INK); S.line(kx - 1.6, ky - 4.8, kx + 1.6, ky - 4.8, .9, INK)
                    if k == 'more': S.line(kx, ky - 6.2, kx, ky - 3.4, .9, INK)
                else: S.text(k, kx, ky, 3.6, INK, wide=.72, bold=.05)

def materials(img):
    material('desk', DESK, .46)
    material('board', BLACK, .52, sheet=img)
    for n, light in (('air', (.62, 1.0, .74)), ('meter', (1.0, .56, .16)), ('speed', (.30, 1.0, .42))): material('face_%s_glow' % n, WHITE, .42, sheet=img, glow=light)
    material('black', BLACK, .52)
    material('plastic', (.012, .013, .013), .38)
    material('rubber', (.015, .017, .016), .74)
    material('dark', (.003, .004, .004), .85)
    material('nickel', (.50, .49, .46), .38, .45)     # part metal only: there is little in a cab for it to mirror
    material('steel', (.58, .60, .59), .28, .5)
    material('brass', (.50, .37, .13), .34, .5)
    material('ivory', IVORY, .6)
    material('cream', CREAM, .5)
    material('needle_glow', (.70, .72, .66), .5, glow=(.43, .72, .49))      # luminous, as the figures
    material('ink', INK, .5)
    material('red', RED, .22)
    material('amber', (.74, .24, .012), .22)
    material('yellow', (.74, .50, .03), .24)

    # Glass with no light behind it: deep and dull, so that nobody takes it for lit.
    material('red_off', (.026, .0016, .0012), .26)
    material('amber_off', (.040, .0125, .0016), .26)
    material('green_off', (.0022, .021, .0065), .26)
    material('yellow_off', (.085, .052, .0042), .26)
    material('valve', (.62, .40, .015), .36)
    if (WAG9 or MEMOTEL): material('memo', MEMO, .42)
    material('glass', (.9, .95, .93), .05, alpha=.035)


# --- the desk --------------------------------------------------------------------------

def desk_parts(back=9.10, back_top=2.783, speedometer=(8.985, 9.20), taper=0.0):
    """Builds it all; gives the standing parts back: desk, faces, glass. `back`, `back_top`: where the
    hood ends towards the windscreen, and how high; `speedometer`: its front and the pillar behind it,
    or (x, y, z, yaw, wall): its middle, how it is turned, and y of the wall behind it at (x, z), where there is no pillar;
    `taper`: how much nearer to the middle the hood's left end is at the windscreen, in a cab with a nose."""
    desk = Part('Desk'); faces = Part('Faces'); glass = Part('Glass')
    # Godot 4.7 uses the vertex colours of every surface of a mesh but the first: a speck inside the hood is the first.
    for part in (desk, faces): part.add([Vector((0, 8.95, 2.60)), Vector((.001, 8.95, 2.60)), Vector((0, 8.95, 2.601))], [(0, 1, 2)], 'dark')
    TILT = .30
    BASE, TOP, BACK = 2.421, 2.835, back        # the hood stands on the present desk top (2.423)
    BACK_TOP = back_top                          # its lid falls towards the windscreen, so that no more of the track is hidden than before
    MID = (BASE + TOP) / 2

    class Face:
        """One side of the hood: a board, and where its plane is at a height."""
        def __init__(self, x, y, yaw): self.f = board((x, y, MID), yaw, TILT)
        def line(self, z): return self.f.p(0, (z - MID) / cos(TILT)), self.f.r

    def cross(a, b, z):
        (p, r), (q, s) = a.line(z), b.line(z); d = r.x * s.y - r.y * s.x; t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / d; return p + r * t

    YB, YC, WA, WB, WC = .50, -.42, .722, .352, .668
    LEFT, RIGHT, AHEAD = -.980, -.980 + WA, 8.800
    fa = Face((LEFT + RIGHT) / 2, AHEAD, 0.0)
    fb = Face(LEFT - cos(YB) * WB / 2, AHEAD - sin(YB) * WB / 2, YB)
    fc = Face(RIGHT + cos(YC) * WC / 2, AHEAD + sin(YC) * WC / 2, YC)
    def edge(z):
        e = [fb.line(z)[0] - fb.f.r * WB / 2, cross(fb, fa, z), cross(fa, fc, z), fc.line(z)[0] + fc.f.r * WC / 2]
        return [Vector((p.x, p.y, z)) for p in e]

    def strip(lo, hi, mat, cell=.03):
        """The painted steel between two outlines, in cells."""
        for a, b, c, d in zip(lo, lo[1:], hi[1:], hi):
            n = max(1, int((b - a).length / cell)); m = max(1, int((d - a).length / cell)); v = []; f = []
            for j in range(m + 1):
                for i in range(n + 1): s, t = i / n, j / m; v.append((a.lerp(b, s)).lerp(d.lerp(c, s), t))
            for j in range(m):
                for i in range(n): k = j * (n + 1) + i; f.append((k, k + 1, k + n + 2, k + n + 1))
            desk.add(v, f, mat)

    lo, hi = edge(BASE), edge(TOP)
    strip(lo, hi, 'desk')
    # Ends, back and lid. The lid's lip stands out over the boards and turns down.
    for p, q, order in ((lo[0], hi[0], (0, 1, 2, 3, 4)), (lo[3], hi[3], (4, 3, 2, 1, 0))):
        t = taper if order[0] == 0 else 0.0
        desk.add([p, q, Vector((q.x + t * (hi[1].y - q.y) / (BACK - q.y), hi[1].y, TOP)), Vector((q.x + t, BACK, BACK_TOP)), Vector((p.x + t, BACK, BASE))], [order], 'desk')
    desk.add([(lo[0].x + taper, BACK, BASE), (lo[3].x, BACK, BASE), (hi[3].x, BACK, BACK_TOP), (hi[0].x + taper, BACK, BACK_TOP)], [(3, 2, 1, 0)], 'desk')
    LIP = .030
    def offset(points, by):
        """The outline moved towards the driver."""
        out = []
        for i, p in enumerate(points):
            ns = [Vector((f.f.n.x, f.f.n.y, 0)).normalized() for f in ([fb], [fb, fa], [fa, fc], [fc])[i]]
            n = sum(ns, Vector((0, 0, 0))).normalized(); out.append(p + n * by / n.dot(ns[0]))
        return out
    front, inner = offset(hi, LIP), offset(hi, LIP - .006)
    front[0].x -= .012; front[3].x += .012
    # Three sheets meeting in fine seams, each held by screws.
    FALL = (TOP - BACK_TOP) / (BACK - hi[1].y)
    def lid(p, up=0.0): return Vector((p.x, p.y, TOP + up - FALL * max(0.0, p.y - hi[1].y)))
    sheets = [[front[0], front[1], Vector((front[1].x, BACK + .01, 0)), Vector((front[0].x + taper, BACK + .01, 0))],
        [front[1], front[2], Vector((front[2].x, BACK + .01, 0)), Vector((front[1].x, BACK + .01, 0))], [front[2], front[3], Vector((front[3].x, BACK + .01, 0)), Vector((front[2].x, BACK + .01, 0))]]
    for sheet in sheets:
        # Level over the boards, bent along the line of board A, falling from there.
        a0, b0, c0, d0 = (q + Vector((s, 0, 0)) for q, s in zip(sheet, (.0006, -.0006, -.0006, .0006))); Y = hi[1].y
        ring = [a0, b0, b0.lerp(c0, (Y - b0.y) / (c0.y - b0.y)), c0, d0, a0.lerp(d0, (Y - a0.y) / (d0.y - a0.y))]
        bm = bmesh.new(); under, over = [bm.verts.new(lid(q)) for q in ring], [bm.verts.new(lid(q, .012)) for q in ring]
        for f in ((0, 1, 2, 5), (5, 2, 3, 4)): bm.faces.new([over[k] for k in f]); bm.faces.new([under[k] for k in f])
        for k in range(6): bm.faces.new((under[k], under[(k + 1) % 6], over[(k + 1) % 6], over[k]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle() > .5], offset=.002, segments=2, affect='EDGES', profile=.5); desk.from_bm(bm, 'desk')
        for u, w in ((.06, .10), (.94, .10), (.06, .90), (.94, .90), (.5, .93)):
            a0, a1 = sheet[0].lerp(sheet[1], u), sheet[3].lerp(sheet[2], u); q = a0.lerp(a1, w)
            desk.screw(Frame(lid(q, .0118), (1, 0, 0), (0, 1, -FALL if q.y > hi[1].y else 0)), .0060, (u * 500 + w * 300) % 180)
    for a, b, c, d in zip(front, front[1:], inner[1:], inner): desk.prism([Vector((q.x, q.y, TOP - .010)) for q in (a, b, c, d)], (0, 0, .012), 'desk')
    for f, n in ((fb, 'p_panel_b'), (fa, 'p_panel_a'), (fc, 'p_panel_c')):
        p = f.f.p(0, (TOP - MID) / cos(TILT)); g = Frame((p.x, p.y, 0), f.f.r, (-f.f.r.y, f.f.r.x, 0)).sub(0, -.004); desk.plate(Frame(lid(g.c, .0122), g.r, g.u), n)

    # Where the middle of a black plate stands on its board.
    DOWN = (TOP - MID) / cos(TILT) - .028 - A_H * .0005
    A, B, C = fa.f.sub(0, DOWN), fb.f.sub(-.002, DOWN), fc.f.sub(.002, DOWN)
    T = .004   # the plate's thickness
    HOLDERS.update({'A': A, 'B': B, 'C': C})
    def black_plate(fr, w, h, screws):
        desk.block(fr, w, h, T, 'black', .0012, 2)
        for x, y in screws: desk.screw(fr.sub(x, y, T), .0052, (x * 900 + y * 500) % 180)

    # Board A.
    black_plate(A, A_W * .001, A_H * .001, [(-.334, .146), (0, .148), (.334, .146), (-.334, -.146), (-.02, -.148), (.334, -.146)])
    desk.quad(A, A_W * .001 - .003, A_H * .001 - .003, 'board', 'A', T + .0002, 24)
    a = lambda x, y: A.sub(x * .001, y * .001, T)
    # (The caps of two are nodes of their own: a line in the description lights them.)
    def stopped(fr):       # a hole of the standard plate with nothing in it: a flat black stopper
        desk.lathe(fr, [(.0125, 0), (.0125, .0022), (.0112, .0034), (0, .0036)], 'plastic', 28)
    for n, x, col in LAMPS_A:
        if WAG9 and n == 'LSHO': stopped(a(x, 103)); continue
        desk.lamp(a(x, 103), col + '_off', cap=moving('Lamp_lsdj', a(x, 103), 'A') if n == 'LSDJ' else None)
    desk.lamp(a(240, 16), 'amber_off', cap=moving('Lamp_lsvw', a(240, 16), 'A')); desk.lamp(a(-316, -48), 'amber_off', .0135)
    for n, x, col in BUTTONS_A: desk.button(a(x, -60), col + '_off')
    for x, y in [(82, 34), (165, 58), (200, -5), (8, 62), (-330, 0), (-224, -20), (312, 58)]: desk.screw(a(x, y), .0046, x % 180)
    desk.switch_base(a(45, 29)); desk.switch_lever(a(45, 29), -22)
    for n, x, _ in SWITCHES_A:
        if WAG9 and n == 'BLHO': stopped(a(x, -55)); continue
        desk.switch_base(a(x, -55)); desk.switch_lever(a(x, -55), -22 if n in ('ZTEL', 'BLHO') else 0)
    # Key switch of the cab in use, turned to D.
    k = a(-252, -53); desk.lathe(k, [(.0135, 0), (.0135, .004), (.0118, .0062), (.0105, .0062)], 'steel', 32); desk.lathe(k, [(.0098, .003), (.0098, .0075), (0, .0078)], 'nickel', 24)
    g = k.sub(0, 0, 0, -38); desk.block(g, .0022, .0085, .020, 'brass', .0004, 1, at=.0075); desk.block(g, .0030, .024, .021, 'nickel', .0025, 2, at=.026)
    ring = k.p(0, -.004, .044)
    for i in range(20):
        p, q = (ring + Vector((.012 * sin(2 * pi * j / 20), -.002, -.012 + .012 * cos(2 * pi * j / 20))) for j in (i, i + 1)); desk.rod(p, q, .0007, .0007, 'steel', 6)
    # Emergency stop.
    e = a(300, -82); desk.lathe(e, [(.0405, 0), (.0405, .0012)], 'black', 64); desk.disc(e, .0405, 'board', 'stop', .0014)
    desk.lathe(e, [(.0165, .001), (.0165, .014), (.0135, .015), (.0135, .024)], 'black', 32)
    desk.lathe(e, [(.0135, .022), (.0205, .0235), (.0225, .0265), (.0225, .0310), (.0212, .0350), (.0170, .0385), (.0100, .0405), (0, .0412)], 'red', 40)

    def meter(fr, w, h, rect, frame, fw=.0065):
        """A panel meter: a deep frame, the dial in it, glass over."""
        o, i = (w / 2, h / 2), (w / 2 - fw, h / 2 - fw); d = .014; v, f = [], []
        for (x, y), z in [(o, 0), (o, d - .0015), ((o[0] - .0015, o[1] - .0015), d), ((i[0] + .001, i[1] + .001), d), (i, .0062)]:
            v += [fr.p(s * x, t * y, z) for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for k in range(4):
            for j in range(4): f.append((k * 4 + j, k * 4 + (j + 1) % 4, k * 4 + 4 + (j + 1) % 4, k * 4 + 4 + j))
        desk.add(v, f, frame); faces.quad(fr, i[0] * 2, i[1] * 2, 'face_meter_glow', rect, .0062, 4); glass.quad(fr, i[0] * 2, i[1] * 2, 'glass', None, .0118)

    meter(a(-285, 84), .101, .101, 'UBA', 'plastic'); meter(a(-202, 72), .059, .125, 'U', 'plastic')
    meter(a(-138, 72), .059, .125, 'B1', 'cream'); meter(a(-74, 72), .059, .125, 'B2', 'cream')
    def pointer(name, x, y0=0.0):
        f = a(x, 72).sub(.0070, y0, .0078); q = moving(name, f, 'A'); q.block(f, .025, .0017, .0008, 'ink', .0002, 1)
    pointer('Needle_bogie_1', -138); pointer('Needle_bogie_2', -74); pointer('Needle_line_volts', -202, -.040)
    f = a(-285, 84).sub(-.026, -.026, .0078); q = moving('Needle_battery', f, 'A'); q.block(f.sub(0, .024), .0016, .062, .0008, 'ink', .0002, 1); q.lathe(f, [(.0085, 0), (.0085, .0022), (.007, .003)], 'plastic', 24)

    # Board B: four square instruments on one black plate.
    black_plate(B, B_W * .001, A_H * .001, [(-.154, .152), (.154, .152), (-.154, -.152), (.154, -.152)])
    DIAL = .0575
    def needle(name, fr, holder, length, mat, tail=.012, wide=.0032, hub=.0052, up=0.0, rest=0.0):
        """Drawn at `rest` degrees anticlockwise from the top."""
        q = moving(name, fr, holder); g = fr.sub(turn=rest)
        q.add([g.p(-wide * .5, -tail, up), g.p(wide * .5, -tail, up), g.p(wide * .55, length * .55, up), g.p(0, length, up), g.p(-wide * .55, length * .55, up)], [(0, 1, 2, 3, 4)], mat)
        q.lathe(g, [(hub, up - .0010), (hub, up + .0018), (hub * .7, up + .0030)], mat, 24)
    def gauge(fr, rect, white=False, r=DIAL, square=.150):
        if square:
            desk.block(fr, square, square, .0060, 'black', .0022, 2)
            for x in (-1, 1):
                for y in (-1, 1): desk.screw(fr.sub(x * (square / 2 - .011), y * (square / 2 - .011), .0060), .0046, 50 * x + 20 * y)
        desk.lathe(fr, [(r + .0085, .005), (r + .0085, .0115), (r + .0070, .0140), (r + .0020, .0150), (r + .0008, .0140), (r, .0062)], 'plastic', 64, cap=False)
        if white: desk.lathe(fr, [(r + .0016, .0148), (r + .0006, .0156), (r - .0004, .0148)], 'steel', 64, cap=False)
        faces.disc(fr, r + .0006, 'face_air_glow', rect, .0066); glass.lathe(fr, [(r + .0004, .0128)], 'glass', 48); return fr.sub(0, 0, .0085)
    b = lambda x, y: B.sub(x * .001, y * .001, T)
    g = gauge(b(-77.5, 77.5), 'BC'); needle('Needle_bc_1', g.sub(-.0085), 'B', .0440, 'needle_glow', rest=175); needle('Needle_bc_2', g.sub(.0085), 'B', .0440, 'needle_glow', rest=-175)
    g = gauge(b(77.5, 77.5), 'MRFP'); needle('Needle_mr', g.sub(-.0085), 'B', .0440, 'needle_glow', rest=175); needle('Needle_fp', g.sub(.0085), 'B', .0440, 'needle_glow', rest=-175)
    g = gauge(b(77.5, -77.5), 'BP'); needle('Needle_bp', g, 'B', .0480, 'needle_glow', .014, rest=135)
    g = gauge(b(-77.5, -77.5), 'AF', True); needle('Needle_flow_mark', g, 'B', .0470, 'red', .010, .0022, .004, rest=128); needle('Needle_flow', g.sub(0, 0, .0022), 'B', .0480, 'ink', .016, rest=135)

    # Parking brake gauge in its own sloping box, left of B.
    PB = board((-1.360, 8.585, 2.505), .62, .42); HOLDERS['PB'] = PB
    desk.block(PB.sub(0, 0, -.13), .138, .165, .13, 'desk', .003, 2)
    g = PB.sub(0, -.006); desk.lathe(g, [(.062, 0), (.062, .004), (.060, .0055), (.0475, .0055)], 'black', 56, cap=False)
    for t in (30, 150, 270): desk.screw(g.sub(.054 * cos(radians(t)), .054 * sin(radians(t)), .0055), .0036, t)
    gauge(g, 'PB', not WAP5, .0445, 0); needle('Needle_parking', g.sub(0, 0, .0085), 'PB', .036, 'needle_glow' if WAP5 else 'ink', .010, rest=135)
    desk.quad(PB.sub(0, .070), .060, .011, 'board', 'p_pb', .0004)

    # Board C: the display unit, then switches, lamps and the buzzer.
    black_plate(C, C_W * .001, A_H * .001, [(-.308, .150), (.308, .150), (-.308, -.150), (.03, -.150), (.308, -.150)])
    desk.quad(C.sub(.170 - .0015), .300 - .003, A_H * .001 - .003, 'board', 'C', T + .0002, 18)
    c = lambda x, y: C.sub(x * .001, y * .001, T)
    D = c(-146, 0); HOLDERS['DDU'] = D
    desk.block(D, DDU_W * .001, DDU_H * .001, .0100, 'black', .0030, 3); desk.quad(D, DDU_W * .001 - .006, DDU_H * .001 - .006, 'board', 'DDU', .0102, 10)
    for x in (-1, 1):
        for y in (-.082, .082): desk.block(D.sub(x * .1645, y, .0085), .0095, .0085, .0019, 'dark', .0004, 1); desk.screw(D.sub(x * .1630, y, .0098), .0040, 70 * x)
    for x, y, w, h in [(-18, 87.5, 234, 3), (-18, -87.5, 234, 3), (-133.5, 0, 3, 178), (97.5, 0, 3, 178)]: desk.block(D.sub(x * .001, y * .001, .0100), w * .001, h * .001, .0016, 'plastic', .0008, 2)
    u = D.sub(.131, .081, .0102); desk.lathe(u, [(.0150, 0), (.0150, .0020), (.0136, .0034), (.0100, .0034)], 'steel', 36); desk.block(u.sub(0, 0, .0034), .0020, .0180, .0010, 'dark', .0002, 1)
    f = D.sub(-.018, 0, .0108); q = moving('Screen_ddu', f, 'DDU'); q.quad(f, SCREEN_W * .001, SCREEN_H * .001, 'dark')
    for n, x in SWITCHES_C1:
        f = c(x, 102); desk.switch_base(f)
        if n == 'ZLDD': desk.switch_lever(f, -22)
        else: q = moving('Switch_' + n.lower(), f, 'C'); q.switch_lever(f, 0)
    for n, x, _ in SWITCHES_C2:
        f = c(x, -50); desk.switch_base(f)
        if n in ('ZLFW', 'ZLFR'): desk.switch_lever(f, -22)
        else: q = moving('Switch_' + n.lower(), f, 'C'); q.switch_lever(f, 0)
    desk.lamp(c(58, 24), 'red_off', .0142); desk.button(c(58, -46), 'amber_off', .0135)
    z = c(256, 96); desk.block(z, .104, .104, .0040, 'black', .0014, 2)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(z.sub(x * .044, y * .044, .0040), .0042, 35 * x)
    desk.lathe(z, [(.0190, .0040), (.0180, .0052), (.0165, .0052)], 'nickel', 40); desk.lathe(z, [(.0165, .0050), (.0120, .0068), (0, .0078)], 'nickel', 32)
    for i in range(4):
        for r in (.0255, .0315):
            v, f2 = [], []
            for j in range(9):
                t = radians(90 * i + 14 + 62 * j / 8); v += [z.p((r - .0017) * cos(t), (r - .0017) * sin(t), .0043), z.p((r + .0017) * cos(t), (r + .0017) * sin(t), .0043)]
                if j: f2.append((2 * j - 2, 2 * j - 1, 2 * j + 1, 2 * j))
            desk.add(v, f2, 'nickel')
    k = c(288, -86); desk.lathe(k, [(.0165, 0), (.0165, .006), (.0145, .008), (.0145, .013), (.0130, .016), (0, .0165)], 'amber', 32); desk.block(k.sub(0, 0, .010, 25), .0068, .030, .013, 'amber', .0024, 3)
    for x, y in [(36, 58), (200, 62), (100, 0), (175, -2), (225, 8), (308, 20)]: desk.screw(c(x, y), .0044, x * 3 % 180)

    # The left end of the desk: the step with the A9, and the lower one beside the seat with the SA9.
    desk.block(FLOOR(-1.2650, 8.360, 1.655), .330, .270, 2.4248 - 1.655, 'desk', .006, 3)
    desk.block(FLOOR(-1.2750, 8.135, 1.655), .300, .215, 2.255 - 1.655, 'desk', .006, 3)
    for x, y, zz, t in ((-1.100, 8.265, 2.36, 20), (-1.100, 8.265, 1.75, 50), (-1.100, 8.455, 1.75, 80), (-1.125, 8.06, 2.20, 70), (-1.125, 8.06, 1.75, 10), (-1.125, 8.21, 1.75, 35)):
        desk.screw(Frame((x, y, zz), (0, 1, 0), (0, 0, 1)), .006, t)
    P9 = FLOOR(-1.250, 8.400, 2.4250); HOLDERS['A9'] = P9
    desk.block(P9, .200, .200, .0030, 'black', .0012, 2); desk.quad(P9, .197, .197, 'board', 'A9', .0032, 8)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(P9.sub(x * .082, y * .082, .0030), .0064, 45 * x)
    desk.lathe(P9, [(.040, .003), (.040, .024), (.0385, .026)], 'black', 48); desk.lathe(P9, [(.0385, .026), (.0385, .0315), (.0365, .033)], 'nickel', 48)
    for t in (20, 200): desk.lathe(P9.sub(.030 * cos(radians(t)), .030 * sin(radians(t)), .033), [(.0042, 0), (.0042, .0012), (0, .0014)], 'dark', 12)
    RUN = 20.0      # the handle is drawn in Running
    f = P9.sub(0, 0, .033); q = moving('Handle_a9', f, 'A9'); h = f.sub(turn=RUN)     # its own "down" is where the lever points
    q.lathe(f, [(.0190, 0), (.0190, .014), (.0205, .016), (.0205, .032), (.0190, .0355), (.0120, .0368), (0, .0370)], 'steel', 40)
    q.lathe(h.sub(-.024, .012), [(.0078, 0), (.0078, .017), (.0066, .019), (0, .0194)], 'nickel', 20)
    q.rod(h.p(0, -.015, .018), h.p(0, -.036, .020), .0105, .0088, 'steel', 24); q.rod(h.p(0, -.030, .0195), h.p(0, -.098, .029), .0062, .0062, 'steel', 20)
    q.ball(h.p(0, -.108, .0305), .0205, 'plastic'); desk.plate(FLOOR(-1.135, 8.268, 2.4250), 'p_a9')
    # SA9: a yellow valve with a black grip. It stands still.
    P2 = FLOOR(-1.270, 8.140, 2.2552)
    desk.block(P2, .170, .170, .0030, 'black', .0012, 2)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(P2.sub(x * .072, y * .072, .0030), .0056, 45 * y); desk.screw(P2.sub(x * .040, y * .040, .0185), .0048, 20 * x)
    desk.block(P2, .106, .106, .0075, 'valve', .010, 3, at=.003); desk.block(P2, .102, .102, .0070, 'valve', .010, 3, at=.0115)
    desk.lathe(P2, [(.0400, .0180), (.0400, .046), (.0370, .050), (.0290, .051)], 'valve', 48); desk.lathe(P2, [(.0270, .050), (.0270, .062), (.0240, .066)], 'rubber', 40); desk.lathe(P2, [(.0180, .066), (.0180, .078)], 'valve', 6)
    h = P2.sub(turn=-32); desk.block(h.sub(0, -.004, .072), .030, .046, .016, 'valve', .005, 3); desk.rod(h.p(0, -.022, .080), h.p(0, -.034, .079), .0085, .0085, 'steel', 20)
    desk.lathe(Frame(h.p(0, -.032, .079), h.r, h.n * .98 + h.u * .2), [(.0090, 0), (.0115, .006), (.0125, .030), (.0120, .048), (.0085, .057), (0, .060)], 'plastic', 24)
    desk.plate(FLOOR(-1.165, 8.046, 2.2552), 'p_sa9')

    # Horn sticks: a ribbed boot, a short stalk, a black ball. The driver's moves.
    def horn(x, y, name):
        f = FLOOR(x, y, 2.423); desk.lathe(f, [(.0400, 0), (.0400, .003), (.0385, .0042)], 'nickel', 40)
        for t in range(45, 360, 90): desk.screw(f.sub(.034 * cos(radians(t)), .034 * sin(radians(t)), .0042), .0032, t)
        boot = [(.0290, .0042)]
        for i in range(5): r = .0290 - .0042 * i; zz = .0055 + .0056 * i; boot += [(r, zz), (r - .0006, zz + .0030), (r - .0050, zz + .0040)]
        desk.lathe(f, boot, 'rubber', 36); g = f.sub(0, 0, .020); q = desk
        if name: HOLDERS['HORN'] = f; q = moving(name, g, 'HORN')
        q.rod(g.p(), g.p(0, 0, .058), .0042, .0042, 'steel', 18); q.ball(g.p(0, 0, .068), .0145, 'red' if WAP5 else 'plastic', 28, 16)
    horn(-1.012, 8.640, 'Handle_horn'); horn(.893, 8.691, '')
    desk.plate(FLOOR(-1.012, 8.578, 2.4232), 'p_horn')
    if WAP5: desk.plate(FLOOR(-.950, 8.668, 2.4232), 'p_HT'); desk.plate(FLOOR(-.950, 8.624, 2.4232), 'p_LT')

    # Throttle and reverser on one black plate, at the driver's right hand.
    TH = FLOOR(-.262, 8.572, 2.4232); HOLDERS['TH'] = TH
    desk.block(TH, .128, .236, .0030, 'black', .0012, 2); desk.quad(TH, .125, .233, 'board', 'TH', .0032, 8)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(TH.sub(x * .055, y * .109, .0030), .0052, 60 * y + 20 * x)
    SLOT = .024                 # right of the plate's middle; the marks stand left of it
    desk.block(TH.sub(SLOT, -.034), .0200, .136, .0036, 'dark', .0030, 2)
    PIV = .118                  # the pivot, below the plate: the marks lie 25.4 degrees either side of 0
    f = TH.sub(SLOT, -.034, -PIV); q = moving('Handle_throttle', f, 'TH')
    # The bright curved shoe that fills the slot, the stalk and the ball.
    v, fs = [], []; R = PIV + .0052
    for i in range(17):
        t = radians(-29 + 58 * i / 16); v += [f.p(-.0072, R * sin(t), R * cos(t)), f.p(.0072, R * sin(t), R * cos(t))]
        if i: fs.append((2 * i - 2, 2 * i - 1, 2 * i + 1, 2 * i))
    q.add(v, fs, 'steel', None, True)
    g = f.sub(0, 0, PIV); q.lathe(g, [(.0105, .004), (.0095, .010), (.0066, .016), (.0062, .110)], 'steel', 24); q.lathe(g, [(.0092, .106), (.0100, .110), (.0092, .118)], 'plastic', 24)
    q.ball(f.p(0, 0, PIV + .134), .0245, 'plastic', 40, 24)
    f = TH.sub(.022, .078, .0030); desk.lathe(f, [(.0175, 0), (.0175, .010), (.0155, .0125)], 'plastic', 36)
    g = f.sub(0, 0, .0125); q = moving('Handle_reverser', g, 'TH')
    q.lathe(g, [(.0165, 0), (.0165, .012), (.0145, .0145), (0, .0150)], 'plastic', 36); q.block(g.sub(-.034, 0, .0015), .066, .0145, .0105, 'plastic', .0045, 3); q.block(g.sub(.0135, 0, .004), .016, .0052, .005, 'ivory', .0006, 1)
    desk.plate(FLOOR(-.372, 8.600, 2.4232), 'p_throttle'); desk.plate(FLOOR(-.372, 8.655, 2.4232), 'p_reverser')

    # The speedometer: a grey sheet-steel box on the pillar, turned to the driver, its top slotted.
    own = len(speedometer) > 2; SP = board(speedometer[:3], speedometer[3], .04) if own else board((.004, speedometer[0], 3.052), -.30, .04); HOLDERS['SP'] = SP
    W, H = (.262, .282) if (WAG9 or MEMOTEL) else (.262, .336)
    lower = [SP.p(s * W / 2, -H / 2, -.022) for s in (-1, 1)]; upper = [SP.p(s * W / 2, H / 2, -.022) for s in (-1, 1)]
    bl = [Vector((p.x, speedometer[1], p.z + .012)) for p in lower]; bu = [Vector((p.x, speedometer[1], p.z + .062)) for p in upper]
    if own:
        def back_to(p, up):
            q = p.copy(); step = Vector((-SP.n.x, -SP.n.y, 0)).normalized() * .002
            while q.y < speedometer[4](q.x, p.z + up): q += step
            return Vector((q.x, q.y, p.z + up))
        bl, bu = [back_to(p, .012) for p in lower], [back_to(p, .040) for p in upper]
    bm = bmesh.new(); vs = [bm.verts.new(p) for p in (lower[0], lower[1], upper[1], upper[0], bl[0], bl[1], bu[1], bu[0])]
    for f in ((0, 1, 2, 3), (1, 5, 6, 2), (5, 4, 7, 6), (4, 0, 3, 7), (3, 2, 6, 7), (4, 5, 1, 0)): bm.faces.new([vs[k] for k in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.005, segments=3, affect='EDGES', profile=.5); desk.from_bm(bm, 'desk')
    t0, t1 = (upper[0] + upper[1]) / 2, (bu[0] + bu[1]) / 2; along = t1 - t0; g = Frame(t0 + along * .5, SP.r, along)
    for j in range(8): desk.block(g.sub(-.077 + j * .022, 0, -.0006), .0065, along.length * .62, .0010, 'dark', .0003, 1)
    if (WAG9 or MEMOTEL): speed_face(SP, desk, faces, glass, needle, W, H); return desk, faces, glass
    desk.block(SP, W - .024, H - .030, .022, 'black', .006, 3, at=-.022)
    desk.quad(SP, .216, .288, 'board', 'SP', .0002, 10)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(SP.sub(x * .108, y * .142), .0056, 30 * x + 15 * y)
    dial = SP.sub(0, .038, .0004); r = SPEED_R * .001
    faces.disc(dial, r, 'face_speed_glow', 'SP', .0002, 72, .038)       # the dial again, as a face that glows
    desk.lathe(dial, [(r + .0060, 0), (r + .0060, .0075), (r + .0040, .0092), (r + .0012, .0092), (r, .0004)], 'plastic', 72, cap=False); glass.lathe(dial, [(r + .0006, .0078)], 'glass', 64)
    needle('Needle_speed', dial.sub(0, 0, .0032), 'SP', .0760, 'ink', .020, .0052, .0105)
    f = SP.sub(0, .038 - .047, .0016); q = moving('Screen_speed_window', f, 'SP'); q.quad(f, .058, .020, 'dark')
    for j in range(2):
        for i in range(8): desk.block(SP.sub(-.0735 + .021 * i, -.0735 - .0165 * j), .0172, .0130, .0026, 'yellow', .0014, 2)
    desk.lathe(SP.sub(.062, -.121), [(.0075, 0), (.0075, .004), (.0060, .0052), (0, .0054)], 'nickel', 24)
    return desk, faces, glass

def speed_face(SP, desk, faces, glass, needle, W, H):
    """The pale square recorder: a dial with its small window, a row of keys and a lock under it."""
    desk.block(SP, W - .012, H - .012, .024, 'memo', .008, 3, at=-.022); g = SP.sub(0, 0, .002)
    desk.quad(g, .226, .246, 'board', 'SP', .0002, 10)
    for x in (-1, 1):
        for y in (-1, 1): desk.screw(g.sub(x * .110, y * .122), .0050, 30 * x + 15 * y)
    dial = g.sub(0, SPEED_UP, .0004); r = SPEED_R * .001
    faces.disc(dial, r, 'face_speed_glow', 'SP', .0002, 72, SPEED_UP)
    desk.lathe(dial, [(r + .0085, 0), (r + .0085, .0060), (r + .0060, .0095), (r + .0012, .0095), (r, .0004)], 'black', 72, cap=False); glass.lathe(dial, [(r + .0006, .0078)], 'glass', 64)
    needle('Needle_speed', dial.sub(0, 0, .0032), 'SP', .0760, 'ink', .020, .0052, .0105)
    f = g.sub(0, SPEED_UP - .047, .0016); q = moving('Screen_speed_window', f, 'SP'); q.quad(f, .058, .020, 'dark')
    for i in range(5): desk.block(g.sub(-.066 + .023 * i, -.103), .0150, .0115, .0030, 'cream', .0016, 2)
    desk.lathe(g.sub(.074, -.101), [(.0095, 0), (.0095, .0040), (.0080, .0052), (0, .0054)], 'nickel', 24); desk.block(g.sub(.074, -.101, .0050), .0018, .0090, .0006, 'dark', .0002, 1)
