"""The WDP4's and WDP4B's working cab, desk and room: assets/models/cabs/wdp4_desk.glb and wdp4b_desk.glb.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wdp4.py -- wdp4|wdp4b [--fast --keep-sheet --save --tally]

One dark desk with five round dials for both, driver at the left, short hood leading, and the second desk of the same cab for
running the other way, which stands still. The WDP4B's room is 15 cm wider, its speedometer shows lit figures.
Original geometry and drawing by gj94, after the pictures and videos listed in docs/cabs/wdp4.md (looked at only; nothing was copied
from them). It stands inside the shell of the vehicle's own model and leaves its windows free; the common parts are in cab_gm.py.
Places on the desk are (x from the cab's left wall, d back from the front wall).
"""
import bpy, os, sys
from mathutils import Vector
from math import sin, cos, pi, radians, atan2, hypot
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_paint_kit as kit, cab_gm as gm
from cab_paint_kit import Frame, Part, lying, rounded, needle, lin, paint
from cab_gm import WHITE, INK, RED, GREEN, YELLOW, BLACK, WORN, FLOOR

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
KEY = 'wdp4b' if 'wdp4b' in args else 'wdp4'; B4 = KEY == 'wdp4b'
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'cabs', KEY + '_desk.glb'); WORK = os.path.join(ROOT, '.local', 'cabs')
FAST = '--fast' in args
os.makedirs(os.path.dirname(OUT), exist_ok=True); os.makedirs(WORK, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

H = gm.Shell(8.692, 6.622, 1.509 if B4 else 1.433, 1.350 if B4 else 1.275, (7.012, 8.062), (1.29, 1.50 if B4 else 1.425))
F, B, L = H.F, H.B, -H.X
gm.colours()
paint('desk', '#302c25', 'shell'); paint('desk_worn', '#46433e', 'shell'); paint('ring', '#161513', 'shell')
paint('plate', '#8d8f8a' if B4 else '#282520', 'metal' if B4 else 'shell')

# --- the drawings (millimetres) ------------------------------------------------------------
S = kit.S = gm.Sheet(3072, BLACK)
LIGHTS = (('w_te', ['TE', 'LIMIT'], '#4f2c0d'), ('w_sand', ['SAND'], '#70736c'), ('w_slip', ['WHEEL', 'SLIP'], '#70736c'), ('w_flash', ['FLSHR', 'LAMP'], '#4f2c0d'), ('w_pcs', ['PCS', 'OPEN'], '#4a1412'), ('w_brake', ['BRAKE', 'WARN'], '#4f2c0d'))
ZONES = 22.5                     # the effort meter: degrees for each 100 kN, 300 for braking, 540 for pulling (guide, page 6)

def draw():
    gm.draw_air(S); gm.draw_flow(S); gm.draw_drum(S); gm.draw_brakes(S)
    if B4:
        S.rect('SPEED', 152, 152, 3.2, BLACK); S.edge(75, 43, .8, lin('#2a2d2e'), lin('#030404'), 2, 4.5, 7); S.text('km/h', 4.5, -30, 9, WORN)
    else:
        S.rect('SPEED', 152, 152, 5.4, BLACK); S.ticks(0, 0, 71, -135, 135, 80, 10, 5, (11, 8, 5), (1.9, 1.3, .9), WHITE)
        for v in range(0, 161, 20): a = radians(-135 + 270 * v / 160); S.text(str(v), 47 * sin(a), 48 * cos(a), 11.0 if v < 100 else 10.4, WHITE, bold=.035)
        S.text('km/h', 0, -31, 8.4, WHITE)
    S.rect('EFFORT', 152, 152, 5.0, BLACK); at = lambda kn: radians(ZONES * kn / 100)
    for a, b, c in ((-300, -200, RED), (-200, 0, YELLOW), (0, 360, GREEN), (360, 540, YELLOW)): S.arc(0, 0, 51, 57, ZONES * a / 100, ZONES * b / 100, c)
    S.ticks(0, 0, 69, -3 * ZONES, 5.4 * ZONES, 42, 5, 0, (9, 6, 5), (1.7, 1.0, .9), WHITE)
    for kn in range(-300, 501, 100): S.text(str(abs(kn)), 41 * sin(at(kn)), 41 * cos(at(kn)), 8.0, WHITE, bold=.03)
    for i, w in enumerate(('DYNAMIC', 'BRAKING', 'EFFORT')): S.text(w, -22, -22 - 7.2 * i, 5.0, WHITE, most=30)
    for i, w in enumerate(('TRACTIVE', 'EFFORT')): S.text(w, 20, -44 - 7.2 * i, 5.0, WHITE, most=30)
    S.text('kN', 0, 19, 7, WHITE)
    ground, ink = (lin('#8d8f8a'), INK) if B4 else (lin('#282520'), WORN)
    S.rect('RESVR', 400, 52, 3.6, ground)
    for x, a, b in ((-118, 'RED - MAIN RESVR.', 'WHITE - EQ RESVR.'), (12, 'RED BRAKE CYLINDER', 'WHITE BRAKE PIPE')): S.text(a, x, 9, 9.0, ink, most=112, bold=.02); S.text(b, x, -8, 9.0, ink, most=112, bold=.02)
    S.rect('WIPE1', 84, 26, 4.0, BLACK)
    for i, w in enumerate(('TO PARK WIPER ARM TURN', 'CONTROL VALVE FULLY COUNTER-', 'CLOCKWISE PAST THE', 'OFF POSITION')): S.text(w, 0, 9 - 6 * i, 3.4, WORN, most=80)
    S.rect('WIPE2', 62, 24, 4.0, ground)
    for i, w in enumerate(('WIPR - CAB END', 'WIPR - L/H END')): S.text(w, 0, 6 - 12 * i, 5.0, ink, most=56)
    for n, w, c in LIGHTS:           # off: dull
        S.rect(n, 30, 34, 6.0, lin(c))
        for i, t in enumerate(w): S.text(t, 0, (4.5 if len(w) > 1 else 0) - 9 * i, 5.6, INK, most=23, bold=.04)
    S.rect('ALERTER', 66, 20, 5.0, lin('#302c25')); S.text('ALERTER', 0, 2, 8, WORN, bold=.03)
    for n, w in (('l_sand', 'SAND'), ('l_h1', 'HORN - CAB END'), ('l_h2', 'HORN - L/H END'), ('l_d1', 'HDLT - CAB END'), ('l_d2', 'HDLT - L/H END'), ('l_dim', 'DIM'), ('l_brt', 'BRT'), ('l_reset', 'ALERTER RESET')):
        S.rect(n, 60 if len(w) > 5 else 18, 8, 4.6, lin('#413e39')); S.text(w, 0, 0, 4.6, WORN, most=56 if len(w) > 5 else 16)
    # The back wall.
    plate = lin('#121516'); lit = lin('#2fae98')
    S.rect('EM2000', 330, 300, 2.8, plate); S.edge(322, 292, 1.0, lin('#3d4446'), plate, 4); S.text('LOCOMOTIVE COMPUTER', 0, 126, 13, WORN, bold=.04)
    S.edge(250, 84, 3, lin('#050606'), lin('#04100e'), 2, 0, 62)
    for i in range(6): S.text('-- -- -- -- -- -- --', 0, 94 - 13 * i, 7.0, lit)
    for i, w in enumerate(('F1', 'F2', 'F3', 'F4')): S.box(-90 + 60 * i, -8, 44, 20, lin('#3a4245'), 3); S.text(w, -90 + 60 * i, -8, 9, WORN)
    for x, y, w in ((-104, -52, 'ON'), (-104, -84, 'OFF'), (-104, -116, 'HELP'), (0, -52, 'UP'), (0, -116, 'DOWN'), (-44, -84, 'LEFT'), (44, -84, 'RIGHT'), (106, -52, 'BRIGHT/DIM'), (106, -84, 'MAIN MENU'), (106, -116, 'SELECT')):
        S.box(x, y, 40 if abs(x) < 100 else 62, 22, lin('#30383a'), 3); S.text(w, x, y, 7.2, WORN, most=34 if abs(x) < 100 else 56)
    S.rect('ENGINE', 380, 340, 2.4, plate)
    for x, y, w in ((-110, 72, 'EMERGENCY STOP'), (12, 72, 'ENGINE START'), (128, 72, 'ISOLATION'), (0, -148, 'STOP        START        RUN')): S.text(w, x, y - 70 if y > 0 else y, 8.4, WORN, most=112)
    for i in range(7): S.text(('CTRL', 'FUEL', 'LTS', 'FAN', 'RADIO', 'ALTR', 'AUX')[i], -150 + 50 * i, 106, 7.0, WORN, most=40)
    S.rect('DANGER', 130, 88, 3.0, WHITE); S.box(0, 26, 124, 30, RED, 3); S.text('DANGER', 0, 26, 19, WHITE, bold=.05)
    for i, w in enumerate(('HIGH VOLTAGE', 'SHUT DOWN THE ENGINE', 'BEFORE OPENING')): S.text(w, 0, 0 - 13 * i, 8.4, INK, most=116)
    S.rect('NOTICE', 210, 150, 2.4, lin('#d8d6cc')); S.edge(204, 144, .8, INK, lin('#d8d6cc')); S.text('INSTRUCTIONS TO CREW', 0, 58, 9, INK, bold=.03)
    for i in range(8): S.line(-90, 40 - 13 * i, 60 + 30 * sin(i * 2.3), 40 - 13 * i, 2.6, lin('#6d6b63'))
    S.rect('CHART', 150, 250, 2.0, lin('#cfccbf'))
    for i in range(17): S.line(-66, 112 - 14 * i, 66 if i % 6 == 0 else 24 + 40 * sin(i * 1.9), 112 - 14 * i, 2.8 if i % 6 == 0 else 2.0, lin('#6d6b63'))
    S.rect('PAPER', 200, 270, 2.0, lin('#d6d4ca')); S.text('CAUTION ORDER', 0, 118, 9, INK, bold=.03)
    for i in range(16): S.line(-88, 100 - 14 * i, 52 + 34 * sin(i * 1.7), 100 - 14 * i, 2.0, lin('#7c7a72'))

draw(); S.lay(); draw()
SHEET_PNG = os.path.join(WORK, KEY + '_sheet.png')
if '--keep-sheet' not in args or not os.path.exists(SHEET_PNG): S.render(SHEET_PNG, FAST)

room = Part('Room'); body = Part('Desk'); prints = Part('Prints'); faces = Part('Faces'); glass = Part('Glass')
gm.room(room, H)


# --- the room's things -----------------------------------------------------------------------
# The door into the short hood, in the middle; pipes; the heater under the assistant's window.
c = H.ahead(.13, 2.46); room.block(c, .56, .97, .018, 'trim', .004, 1); gm.leaf(room, c.sub(0, 0, .010), .50, .90, 1, 'door'); room.block(c.sub(0, .12, .026), .34, .34, .005, 'door', .003, 1)
for i in range(7): room.block(Frame(c.p(0, -.17 - .030 * i, .028), c.r, c.u * .87 + c.n * .5), .32, .023, .003, 'door', .001, 1)
room.box((.52, F - .20, FLOOR), (H.X - .001, F, 2.50), 'trim', .010, 2)
for i in range(5): room.block(H.ahead(.95, 2.13 + .055 * i, F - .20), .64, .018, .004, 'dark', .001, 1)
room.box((.50, F - .235, 2.50), (H.X - .001, F, 2.535), 'panel', .010, 2)
gm.aid_box(room, H.ahead(1.12, 2.80)); gm.extinguisher(room, .47, F - .30)
for x, r in ((-.035, .010), (.030, .007)):
    room.tube([H.slope(x, z).p(0, 0, .014) for z in (3.03, 3.40, 3.76)] + [H.slope(x, 3.93).p(0, 0, .02)], r, 'trim', 8)
    for z in (3.18, 3.72): room.block(H.slope(x, z), .040, .016, .028, 'gun', .003, 1)
gm.fan(room, H.slope(.0, 3.80).p(0, 0, .16), (-.75, F - 1.05, 3.25), H.slope(0, 3.80).p(0, 0, .02))
gm.ceiling_lamp(room, (H.crown + B) / 2 + .26, H)
room.block(Frame((.42, (H.crown + B) / 2 - .32, H.roof_at(.5) + .006), (1, 0, 0), (0, -1, 0)), .26, .26, .030, 'trim', .008, 2)
for i in range(6): room.block(Frame((.42, (H.crown + B) / 2 - .32 - .10 + .040 * i, H.roof_at(.5) - .024), (1, 0, 0), (0, -1, 0)), .21, .016, .005, 'dark', .001, 1)
for s in (-1, 1):                # grab rails by the rear doors
    gm.door(room, H, s); gm.handrail(room, (s * H.X, 6.90, 2.40), (s * H.X, 6.90, 2.88), (-s * .055, 0, 0))

# Behind the driver: the electrical cupboard with the EM2000 display and the engine panel.
DEEP = .155; Y = B + DEEP; HALF = .905; top = lambda x: H.roof_at(x) - .012
line = [(-HALF, FLOOR), (HALF, FLOOR), (HALF, top(HALF)), (.45, top(.45)), (0, top(0)), (-.45, top(.45)), (-HALF, top(HALF))]
room.panel(lambda x, z: Vector((x, Y, z)), line, [], 'cupboard', .13, flip=True)
for a, b in zip(line, line[1:] + line[:1]): room.add([(a[0], B, a[1]), (b[0], B, b[1]), (b[0], Y, b[1]), (a[0], Y, a[1])], [(3, 2, 1, 0)], 'cupboard')
for i, x in enumerate((.60, 0, -.60)):
    gm.leaf(room, H.behind(x, 3.50, Y), .585, .84, -1 if i == 0 else 1); gm.leaf(room, H.behind(x, 2.53, Y), .585, 1.00, 1 if i == 2 else -1)
    if i != 1:
        for j in range(7): c = H.behind(x, 2.20 + .032 * j, Y + .016); room.block(Frame(c.c, c.r, c.u * .87 + c.n * .5), .36, .024, .003, 'cupboard', .001, 1)
face = lambda x, z: H.behind(x, z, Y + .0165)
c = face(0, 3.52); body.block(c, .336, .306, .034, 'black', .006, 2); prints.quad(c, .330, .300, 'print', 'EM2000', .0344, 3); prints.quad(face(0, 3.22), .210, .150, 'print', 'NOTICE', .0008)
c = face(-.60, 3.54); body.block(c, .386, .346, .012, 'black', .004, 1); prints.quad(c, .380, .340, 'print', 'ENGINE', .0124, 3)
g = c.sub(-.110, .056, .012); body.block(g, .078, .078, .010, 'b_red', .004, 1); body.lathe(g.sub(0, 0, .010), [(.015, 0), (.015, .014), (.027, .017), (.027, .026), (.020, .031), (0, .033)], 'b_red', 24)
g = c.sub(.012, .056, .012); body.block(g, .074, .074, .008, 'gun', .003, 1); body.lathe(g, [(.024, .008), (.022, .018)], 'knob', 22); body.block(g.sub(0, 0, .018).sub(turn=-30), .014, .052, .018, 'knob', .004, 2)
g = c.sub(.128, .056, .012); body.lathe(g, [(.030, 0), (.030, .006), (.024, .010), (.024, .026), (.018, .030)], 'steel', 26)
prints.quad(c.sub(0, -.078), .130, .088, 'print', 'DANGER', .0130)
for i in range(7): g = c.sub(-.150 + .050 * i, .138, .012); body.block(g, .020, .044, .016, 'knob', .002, 1); body.block(g.sub(0, .006 if i % 3 else -.006, .014), .010, .018, .012, 'black', .002, 1)
for x, r in ((-.12, .024), (-.03, .012), (.06, .024), (.14, .018)): g = c.sub(x, -.235); body.block(g, r * 2.4, r * 2.4, .010, 'gun', .003, 1); body.lathe(g.sub(0, 0, .010), [(r, 0), (r, .008), (r * .6, .010), (r * .6, .002), (0, .002)], 'black', 20)
prints.quad(face(.62, 3.60), .150, .250, 'print', 'CHART', .0008); prints.quad(face(.55, 3.24), .210, .150, 'print', 'NOTICE', .0008); prints.quad(face(.10, 2.60), .24, .30, 'print', 'CHART', .0008)


# --- the desk --------------------------------------------------------------------------------
LONG = 1.150                     # from the wall to its right end
FAR, NEAR = 2.725, 2.693         # height of the top at the hood's foot and at the driver's edge
FOOT, EDGE = .385, .800          # their distance from the front wall
RIM, LIP = 3.046, .262           # the hood's flat top and where it bends down
LOWER, UPPER = Vector((FOOT, FAR)), Vector((.285, 3.006))      # the hood's face, (d, z)
LEAN = atan2(FOOT - UPPER.x, UPPER.y - FAR); TALL = (UPPER - LOWER).length

def desk(live):
    """One of the two desks. Live: what moves is a node of its own; else it stands in the desk's mesh, turned about to the other end."""
    D, P, A, G = (body, prints, faces, glass) if live else (Part('Desk_2'), Part('Prints_2'), Part('Faces_2'), None)
    seg = (lambda n: n) if live else (lambda n: max(8, int(n * .55)))
    part = (lambda name, fr: Part(name, fr)) if live else (lambda name, fr: D)
    X = lambda q: L + q
    on = lambda q, d, turn=0.0: Frame((X(q), F - d, NEAR + (FAR - NEAR) * (EDGE - d) / (EDGE - FOOT)), (1, 0, 0), (0, EDGE - FOOT, FAR - NEAR)).sub(turn=turn)
    front = lambda q, u, out=0.0: Frame((X(q), F - FOOT, FAR), (1, 0, 0), (0, sin(LEAN), cos(LEAN))).sub(0, u, out)      # on the hood's face, u up from its foot
    # The hood: its face, the thick round edge, the flat top to the wall; the right end closed.
    n = 7; bend = [UPPER.lerp(Vector((UPPER.x - (RIM - UPPER.y) * sin(LEAN), RIM)), t).lerp(Vector((UPPER.x - (RIM - UPPER.y) * sin(LEAN), RIM)).lerp(Vector((LIP - .02, RIM)), t), t) for t in (i / n for i in range(n + 1))]
    prof = [LOWER + (UPPER - LOWER) * i / 4 for i in range(4)] + bend + [Vector((LIP - .12, RIM)), Vector((.045, RIM)), Vector((.022, RIM - .02))]
    xs = [X(-.004) + (LONG - .036) * i / 10 for i in range(11)]
    rows = [[Vector((x, F - p.x, p.y)) for p in prof] for x in xs]
    r = .014                     # the end's edge is broken
    rows.append([Vector((X(LONG - .040) + r, F - p.x - (.006 if p.y < RIM - .001 else 0), p.y - (.006 if p.y > UPPER.y else 0))) for p in prof])
    k = len(rows[0]); half = [(a, b) for a, b in ((0, 5), (4, 9), (8, k))]
    for a, b in half: D.loft([row[a:b] for row in rows], 'desk_worn' if a == 4 else 'desk', closed=False, flip=True)
    end = rows[-1] + [Vector((rows[-1][0].x, F - .022, FAR - .03))]; D.add(end, [tuple(range(len(end)))[::-1]], 'desk')
    # The top, its rounded near edge, the right end, the apron.
    R_ = X(LONG)
    D.panel(lambda x, d: on(x - L, d).c, [(X(-.004), EDGE), (R_ - .016, EDGE), (R_ - .016, .10), (X(LONG - .03), .10), (X(LONG - .03), FOOT - .004), (X(-.004), FOOT - .004)], [], 'desk', .10, flip=True)
    e = .020; edge = [(EDGE + e * sin(t), NEAR - e + e * cos(t)) for t in (0, pi / 6, pi / 3, pi / 2)] + [(EDGE + e, NEAR - .085), (EDGE + e - .010, NEAR - .098), (EDGE - .06, NEAR - .098)]
    path = lambda d, z, o: [Vector((X(-.004) + (LONG - .012) * i / 10, F - d, z)) for i in range(11)] + [Vector((R_ - .016 + o * .7, F - EDGE - o * .7, z)), Vector((R_ - .016 + o, F - EDGE + .004, z))] + [Vector((R_ - .016 + o, F - q, z if z < NEAR - .09 else z + (FAR - NEAR) * (EDGE - q) / (EDGE - FOOT))) for q in (.60, .40, .10)]
    rows = [path(d, z, d - EDGE) for d, z in edge]; D.loft(rows[1:4][::-1], 'desk_worn', closed=False); D.loft(rows[0:2][::-1], 'desk_worn', closed=False); D.loft(rows[3:][::-1], 'desk', closed=False)
    # Under it: a cabinet at the right, the back, a pipe for the feet, a box with switches at the driver's left knee.
    D.box((R_ - .20, F - .70, FLOOR), (R_ - .012, F - .03, NEAR - .09), 'desk', .006, 1); D.box((R_ - .205, F - .705, FLOOR), (R_ - .007, F - .03, FLOOR + .06), 'rubber', .002, 1)
    c = H.ahead(R_ - .106, 2.33, F - .70); D.block(c, .150, .44, .006, 'desk', .003, 1); D.lathe(c.sub(-.055, .08, .006), [(.010, 0), (.010, .006), (.007, .009)], 'nickel', 12)
    D.box((X(.001), F - .33, FLOOR), (R_ - .20, F - .32, FAR - .02), 'desk', 0, 1)
    D.rod((X(.02), F - .42, FLOOR + .12), (R_ - .21, F - .42, FLOOR + .12), .017, .017, 'gun', 12)
    D.box((X(.001), F - .76, 2.34), (X(.150), F - .32, NEAR - .09), 'desk', .005, 1)
    for i in range(4): c = H.ahead(X(.075), 2.545 - .045 * i, F - .76); D.lathe(c, [(.010, 0), (.010, .003), (.006, .006)], 'nickel', seg(12)); D.rod(c.p(0, 0, .004), c.p(0, .010 if i % 2 else -.010, .026), .0032, .0045, 'steel', seg(8))

    # Wiper valves.
    P.quad(front(.075, .272), .082, .0255, 'print', 'WIPE1', .0008); P.quad(front(.064, .186), .062, .024, 'print', 'WIPE2', .0008)
    for i, u in enumerate((.232, .140)):
        f = front(.058, u); D.lathe(f, [(.022, 0), (.022, .003), (.012, .005), (.012, .012)], 'gun', seg(24), False)
        q = part('Handle_wiper', f) if i == 0 else D
        q.lathe(f, [(.0170, .008), (.0185, .010), (.0185, .028), (.0170, .031), (0, .0315)], 'alu', seg(20)); q.block(f.sub(0, .010, .0312), .0022, .012, .0012, 'dark', 0, 1)

    # Three air gauges, let into the face.
    def gauge(q, rect):
        f = front(q, .186); D.lathe(f, [(.0590, 0), (.0590, .003), (.0560, .0045), (.0520, .0040), (.0505, .0005)], 'ring', seg(40), False)
        A.disc(f, .0500, 'dial', rect, .0012, seg(48))
        if live: G.lathe(f, [(.0505, .0042)], 'pane', 36)
        return f.sub(0, 0, .0022)
    for q, red, white in ((.178, 'mr', 'er'), (.296, 'bc', 'bp')):
        f = gauge(q, 'AIR'); n = part('Needle_' + red, f); needle(n, f, .038, 'needle_red', .013, .0036, .0046, 0, 136.5, .0008)
        f = f.sub(0, 0, .0010); n = part('Needle_' + white, f); needle(n, f, .037, 'needle', .014, .0026, .0042, 0, 133.5, .0008)
    f = gauge(.414, 'FLOW'); n = part('Needle_flow', f); needle(n, f, .034, 'needle', .0, .0030, .0046, 0, 63, .0008)      # white: the flow; red: what it is set to, at 8
    D.quad(f.sub(turn=-9).sub(0, .032), .0018, .022, 'needle_red', None, .0010); D.lathe(f, [(.0090, .0005), (.0090, .0052), (.0070, .0060), (.0030, .0060), (.0030, .0045), (0, .0045)], 'nickel', seg(22))
    f = front(.296, .083); P.slab(f, rounded(.400, .052, .002, n=2), 0, .0030, 'plate', .0008, 'print', 'RESVR')
    for a in (-1, 1): D.lathe(f.sub(a * .190, 0, .003), [(.0085, 0), (.0085, .004), (.0060, .0055), (0, .0056)], 'nickel', seg(16)); D.block(f.sub(a * .190, 0, .0085).sub(turn=40), .013, .0016, .0008, 'dark', 0, 1)

    # Speedometer and effort meter: a thick black ring with screws.
    def meter(q, rect, mat):
        f = front(q, .176); D.lathe(f, [(.0920, 0), (.0920, .008), (.0890, .0115), (.0820, .0125), (.0780, .0110), (.0760, .0020)], 'ring', seg(48), False)
        for t in (45, 135, 225, 315): D.screw(f.sub(.0850 * cos(radians(t)), .0850 * sin(radians(t)), .0118), .0036, t)
        A.disc(f, .0757, mat, rect, .0024, seg(56))
        if live: G.lathe(f, [(.0762, .0100)], 'pane', 44)
        return f.sub(0, 0, .0044)
    f = meter(.574, 'SPEED', 'speed')
    if B4:
        if live: a = f.sub(.0045, .007, -.0014); n = Part('Screen_speed', a); n.quad(a, .073, .041, 'dark')
        for x, m, r in ((-.030, 'knob', .010), (.034, 'pale', .0135)): D.bezel(front(.574 + x, .036), r, 'steel', seg(22)); D.lathe(front(.574 + x, .036), [(r, .0040), (r * .9, .0070), (0, .0085)], m, seg(20))
    else: n = part('Needle_speed', f); needle(n, f, .064, 'needle', .018, .0048, .0100, 0, 135, .0010); D.lathe(f, [(.0112, .0010), (.0112, .0042), (.0085, .0058), (0, .0060)], 'knob', seg(24))
    f = meter(.764, 'EFFORT', 'dial'); n = part('Needle_effort', f); needle(n, f, .058, 'needle', .018, .0044, .0095, 0, 0, .0010); D.lathe(f, [(.0112, .0010), (.0112, .0042), (.0085, .0058), (0, .0060)], 'knob', seg(24))

    # The plate at the right: six lamps in a raised frame, the alerter's light.
    f = front(.984, .150); D.slab(f, rounded(.196, .272, .004, n=2), 0, .0030, 'desk_worn' if B4 else 'desk', .0010)
    for a in (-1, 1):
        for b in (-1, 1): D.screw(f.sub(a * .088, b * .126, .003), .0048, 30 * a + 50 * b)
    c = f.sub(0, .050, .003); w, h = .148, .112
    for a, b, ww, hh in ((0, h / 2 - .0085, w, .017), (0, -h / 2 + .0085, w, .017), (0, 0, w, .014), (-w / 2 + .0095, 0, .019, h), (w / 2 - .0095, 0, .019, h), (-.0205, 0, .012, h), (.0205, 0, .012, h)): D.block(c.sub(a, b), ww, hh, .014 if ww > hh else .0136, 'ring', .002, 1)
    for i in range(6):
        g = c.sub((i % 3 - 1) * .0405, .0225 - .045 * (i // 3))
        (part('Lamp_pcs', g) if i == 4 and live else P).quad(g, .030, .034, 'print', LIGHTS[i][0], .006)
    c = f.sub(0, -.055, .003); D.lathe(c, [(.0250, 0), (.0250, .006), (.0215, .010), (.0205, .008)], 'steel', seg(28), False)
    n = part('Lamp_alerter', c); n.lathe(c, [(.0205, .006), (.0205, .013), (.0185, .019), (.0120, .023), (0, .0245)], 'off_amber', seg(26)); P.quad(f.sub(0, -.096), .066, .020, 'print', 'ALERTER', .0036)

    # On the top: throttle drum, brake unit, the plate with buttons and lamp switches, the alerter's reset, a clip with papers.
    gm.drum(D, P, part, on(.122, .555), seg)
    b = on(.358, .575); gm.brakes(D, P, part, b, 'alu' if B4 else 'pink', 'copper' if B4 else 'knob', seg)
    f = on(.618, .585); D.slab(f, rounded(.236, .370, .005, n=2), 0, .004, 'panel', .001); f = f.sub(0, 0, .004)
    for a in (-1, 1):
        for q in (-1, 1): D.screw(f.sub(a * .108, q * .172), .0044, 70 * a + q * 20)
    for i, (y, col, label) in enumerate(((.128, 'b_blue' if B4 else 'b_yellow', 'l_sand'), (.018, 'b_amber' if B4 else 'b_blue', 'l_h1' if live else 'l_h2'), (-.098, 'b_amber' if B4 else 'b_blue', 'l_h2' if live else 'l_h1'))):       # the far one is the end ahead
        g = f.sub(-.062, y); D.block(g, .046, .046, .009, 'steel' if B4 else 'black', .002, 1); q = part('Button_horn', g) if i == 1 else D
        q.block(g.sub(0, 0, .006), .038, .038, .013, col, .0035, 2); P.quad(g.sub(0, -.034), .060 if i else .018, .008, 'print', label, .0006)
    for i, y in enumerate((.090, -.045)):
        g = f.sub(.050, y); D.lathe(g, [(.030, 0), (.030, .004), (.024, .006)], 'knob', seg(30)); q = part('Switch_headlight', g) if i == 0 else D
        for t in (150, 270, 30): D.lathe(g.sub(.036 * cos(radians(t)), .036 * sin(radians(t))), [(.0050, 0), (.0050, .004), (.0030, .006), (0, .0065)], 'gun', seg(10))
        a = g; q.lathe(a, [(.0230, .006), (.0215, .020), (.0180, .024)], 'knob', seg(26)); q.block(a.sub(0, .002, .010), .0170, .072, .030, 'knob', .0045, 2); q.quad(a.sub(0, .026), .0024, .016, 'ivory', None, .0403)
        P.quad(g.sub(-.002, -.052), .060, .008, 'print', 'l_d1' if (i == 0) == live else 'l_d2', .0006); P.quad(g.sub(.044, .036), .018, .008, 'print', 'l_dim', .0006); P.quad(g.sub(.052, .002), .018, .008, 'print', 'l_brt', .0006)
    g = on(.215, .750); D.lathe(g, [(.0190, 0), (.0190, .010), (.0150, .013), (.0150, .024)], 'nickel', seg(26), False); D.lathe(g, [(.0130, .014), (.0130, .026), (.0215, .028), (.0225, .034), (.0190, .040), (0, .0415)], 'orange', seg(26)); P.quad(g.sub(.055, 0), .060, .008, 'print', 'l_reset', .0008)
    if live:
        g = on(.905, .590, -5); D.block(g, .205, .275, .004, 'panel', .001, 1); P.quad(g.sub(0, -.004), .200, .270, 'print', 'PAPER', .0065, 4); D.quad(g.sub(.003, -.002), .200, .270, 'paper', None, .0055)
        c = g.sub(0, .118, .006); D.block(c, .120, .034, .004, 'steel', .002, 1); D.rod(c.p(-.045, .012, .008), c.p(.045, .012, .008), .0055, .0055, 'nickel', 12); D.slab(Frame(c.p(0, .006, .012), c.r, c.u * .8 + c.n * .6), rounded(.030, .062, .014), 0, .005, 'steel', .002)
        g = on(.800, .735, 74); D.rod(g.p(-.006, -.065, .007), g.p(.006, .055, .007), .0042, .0042, 'red', 10); D.rod(g.p(.006, .055, .007), g.p(.0072, .068, .007), .0040, .0010, 'ivory', 10)
    else:
        for q in (D, P, A): q.v = [Vector((-p.x, F + B + DEEP - p.y, p.z)) for p in q.v]
paint('pink', '#b02a24', 'metal')
desk(True); desk(False)
room.box((HALF - .01, B, FLOOR), (H.X - .002, B + DEEP - .002, 2.60), 'trim', .004, 1); room.box((HALF - .01, B + .02, 2.96), (H.X - .002, B + DEEP + .03, 2.985), 'desk', .004, 1)      # behind the second desk

DRIVER = -.70 if not B4 else -.755
gm.seat(room, DRIVER, F - 1.20, 1); gm.seat(room, .66, F - .88, 1, -4)

gm.finish_up(KEY, S, SHEET_PNG, OUT, FAST)
if '--save' in args: bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, KEY + '_desk.blend'))
