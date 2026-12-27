"""The WAP5's working cab: assets/models/cabs/wap5_desk.glb. The desk and the whole room round it.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wap5.py [-- --fast --keep-sheet --save]

The desk is the WAP7's (cab_desk_clw.py: the real ones have the same panels, word for word), set
into this cab. The room is built here, after docs/cabs/wap5.md and the openings of the game's
ir_wap5 body; seats, fan, lamps, door and pedals are the author's own from the WAP7 cab
(parts/cab_fittings.blend). Original geometry by gj94.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_kit as K, cab_desk_clw as Desk
from cab_kit import *

DY, DZ = -.84, .06                  # from the WAP7's place to this one
FLOOR_Z, CEILING, BACK_WALL, SIDE = 1.752, 3.600, 6.034, 1.505
WALL = (.46, .455, .345)            # olive cream, as the locomotive of about 2020 (research, section 2)

K.begin('wap5')
Desk.WAP5 = True
Desk.draw()
for n in ('HT', 'LT'): S.rect('p_' + n, 26, 11, 4, (.012, .012, .013)); S.text(n, 0, 0, 5.4)
S.rect('log', 190, 34, 3, DESK); S.text('LOGBOOK HOLDER', 0, 0, 13, INK, wide=.8)
S.rect('vcu', 330, 22, 3.4, DESK); S.text('VCU RESET PROVIDED  (A/D SIDE)', 0, 0, 10.5, (.30, .02, .015), wide=.9)
img = K.sheet_image(); Desk.materials(img)
material('charcoal', (.023, .030, .029), .55)
material('alu', (.40, .43, .43), .34, .45)
material('wall', WALL, .54)
material('ceiling', (.60, .60, .53), .60)
material('seam', (.010, .028, .075), .57)
material('cloth', (.05, .10, .22), .82, sheet=K.check_cloth('cloth', (.020, .055, .185), (.52, .56, .58)))
material('diffuser', (.78, .80, .73), .38)
material('floor', (.052, .060, .055), .62)
material('rust', (.115, .040, .022), .60)       # the reddish edge of the windscreens' sealing
material('motor', (.60, .55, .40), .42)
material('hose', (.02, .10, .30), .45)

desk, faces, glass = Desk.desk_parts(back=9.085, back_top=2.700, speedometer=(8.870, 9.010))
K.shift((0, DY, DZ))

room, fit = Part('Room'), Part('Fittings'); room.far = fit.far = True
room.speck((0, 8.10, 2.62)); fit.speck((0, 8.11, 2.62))

# --- the front wall: it leans back with the windscreens ---------------------------------
LEAN = math.atan2(.4, .95)                                                   # of the body's front
def front(z, inside=.055): return 8.44 - max(0.0, z - 2.55) * .4 / .95 - inside
MIDZ = 3.09
W = Frame((0, front(MIDZ), MIDZ), (1, 0, 0), (0, -sin(LEAN), cos(LEAN)))     # out: towards the driver
v_of = lambda z: (z - MIDZ) / cos(LEAN)
SILL = 2.64
PANE_W, PANE_H, PANE_R = 1.130, .7594 - .010, .078
hole = lambda x: [(x + px, py) for px, py in rounded(PANE_W, PANE_H, PANE_R, 8)]
lo, hi = v_of(SILL), v_of(CEILING + .01)
room.panel(W, [(-1.285, lo), (1.285, lo), (1.285, hi), (-1.285, hi)], [hole(-.70), hole(.70)], 'wall', .10)
room.block(W.sub(0, v_of(3.560)), 2.572, .085, .022, 'wall', .004)            # a rail over the windscreens, where the body's front bends in to the roof
# Its corners, round to the side walls.
NEAR = .170                                                                  # the side walls end so far short of it
# Just inside the body's own corner, which was measured: 1.40 to the side it is 26 mm back, 1.44 65, 1.50 134.
turn = [(1.285, -.003), (1.320, -.015), (1.360, -.025), (1.390, -.036), (1.412, -.051), (1.436, -.073), (1.461, -.099), (1.486, -.131), (SIDE, -NEAR)]
high = lambda x, z: max(0.0, z - 3.45) * .12 * min(1.0, (x - 1.285) / .04)      # near the roof the body comes further in
for s in (-1, 1):
    n, w = 9, len(turn); v = []
    for i in range(n + 1): z = SILL + (CEILING + .01 - SILL) * i / n; v += [Vector((s * x, front(z) + y - high(x, z), z)) for x, y in turn]
    q = [(w * i + k, w * i + k + 1, w * (i + 1) + k + 1, w * (i + 1) + k) for i in range(n) for k in range(w - 1)]
    room.add(v, q if s > 0 else [f[::-1] for f in q], 'wall', None, True)
# Below the sill it stands upright, down to the desk.
low = [Vector((s * x, front(SILL) + y, z)) for z in (2.40, SILL) for s, (x, y) in [(-1, p) for p in turn[::-1]] + [(1, p) for p in turn]]
room.add(low, [(i, i + 1, i + 1 + 2 * len(turn), i + 2 * len(turn)) for i in range(2 * len(turn) - 1)], 'wall')
room.block(Frame((0, front(SILL) - .012, SILL), (1, 0, 0), (0, 0, 1)), 2.58, .030, .012, 'wall', .003)
for x in (-.70, .70):
    fr = W.sub(x, 0)
    room.band(fr, PANE_W, PANE_H, PANE_R, [(.052, 0), (.052, .008), (.046, .011), (.012, .011), (.009, .009)], 'wall', 8)
    room.band(fr, PANE_W, PANE_H, PANE_R, [(.013, .008), (.012, .0145), (.007, .016), (.002, .0145)], 'rust', 8)
    room.band(fr, PANE_W, PANE_H, PANE_R, [(.0035, .014), (-.002, .0165), (-.009, .013), (-.0105, .004)], 'rubber', 8)
    # On to the glass it runs level, as the body's opening is cut, not square to the leaning wall.
    ring = rounded(PANE_W - .021, PANE_H - .021, PANE_R - .0105, 8); n = len(ring); v = [fr.p(px, py - k * math.tan(LEAN), .004 - k) for k in (0, .056) for px, py in ring]
    q = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]; a, b, c = (v[k] for k in q[0][:3])
    room.add(v, q if (b - a).cross(c - a).dot(fr.p(0, 0, 0) - a) > 0 else [f[::-1] for f in q], 'rubber', None, True)
    for i in range(7):
        for v in (-1, 1): room.screw(fr.sub(-.51 + .17 * i, v * (PANE_H / 2 + .030), .011), .0050, 47 * i)
    for i in range(4):
        for u in (-1, 1): room.screw(fr.sub(u * (PANE_W / 2 + .030), -.27 + .18 * i, .011), .0050, 61 * i)

# --- the side walls ----------------------------------------------------------------------
DOOR, DOOR_TOP, WIN = (6.55, 7.15), 3.50, (7.35, 7.80, 2.70, 3.38)      # the body's window runs on into the round corner
for s in (-1, 1):
    # Along the wall, seen from inside: right is ahead at the left wall and astern at the right one.
    g = Frame((s * SIDE, 7.0, 2.70), (0, -s, 0), (0, 0, 1)); u = lambda y: -s * (y - 7.0); h = lambda z: z - 2.70
    line = [(BACK_WALL, FLOOR_Z), (front(SILL) - NEAR, FLOOR_Z), (front(SILL) - NEAR, SILL), (front(CEILING) - NEAR, CEILING), (BACK_WALL, CEILING)]
    line = [(u(y), h(z)) for y, z in line]; line = line if s < 0 else line[::-1]
    dw, dh = DOOR[1] - DOOR[0], DOOR_TOP - FLOOR_Z - .02; dc = (u((DOOR[0] + DOOR[1]) / 2), h((FLOOR_Z + .02 + DOOR_TOP) / 2))
    ww, wh = WIN[1] - WIN[0] - .008, WIN[3] - WIN[2] - .008; wc = (u((WIN[0] + WIN[1]) / 2), h((WIN[2] + WIN[3]) / 2))
    room.panel(g, line, [[(x + dc[0], y + dc[1]) for x, y in rounded(dw, dh, .06, 6)], [(x + wc[0], y + wc[1]) for x, y in rounded(ww, wh, .066, 6)]], 'wall', .14)
    # The door: its own lining, a window, a kicking plate, jambs round it.
    room.band(g, dw, dh, .06, [(.040, 0), (.040, .009), (.036, .012), (.004, .012), (0, .009), (0, -.012)], 'wall', 6, about=dc)
    room.band(g, dw, dh, .06, [(.0, .004), (-.006, .003), (-.010, -.002), (-.010, -.010)], 'rubber', 6, about=dc)
    glass_w, glass_h, gz = .400, .523, h(3.0744)
    room.panel(g, [(x + dc[0], y + dc[1]) for x, y in rounded(dw - .006, dh - .006, .058, 6)], [[(x + dc[0], y + gz) for x, y in rounded(glass_w - .008, glass_h - .008, .046, 6)]], 'wall', .14, at=-.008)
    room.band(g, glass_w - .008, glass_h - .008, .046, [(.026, -.008), (.025, -.001), (.018, .002), (.004, .002), (-.004, -.003), (-.004, -.044)], 'rubber', 6, about=(dc[0], gz))
    kick = g.sub(dc[0], h(2.02), -.008); room.block(kick, dw - .06, .36, .0022, 'alu', .0008, 1)
    for i in (-1, 0, 1):
        for v in (-1, 1): room.screw(kick.sub(i * .245, v * .165, .0022), .0046, 33 * i + 20 * v)
    lock = g.sub(u(DOOR[0] + .085), h(2.52), -.008); room.block(lock, .070, .165, .012, 'alu', .003); room.block(lock.sub(0, .035, .012), .020, .020, .020, 'steel', .003)
    room.block(lock.sub(-s * -.045, .035, .026), .120, .018, .014, 'steel', .006, 3); room.lathe(lock.sub(0, -.045, .012), [(.012, 0), (.012, .003), (0, .0035)], 'brass', 24)
    for k in (.14, .50, .86): room.rod(g.p(u(DOOR[1] - .004), h(FLOOR_Z + dh * k - .05), .010), g.p(u(DOOR[1] - .004), h(FLOOR_Z + dh * k + .05), .010), .0085, .0085, 'steel', 14)
    grab = g.sub(u(DOOR[1] + .085), h(2.60)); room.rod(grab.p(0, -.28, .052), grab.p(0, .28, .052), .0115, .0115, 'steel', 18)
    for v in (-.27, .27): room.rod(grab.p(0, v, 0), grab.p(0, v, .052), .0105, .0105, 'steel', 14); room.lathe(grab.sub(0, v), [(.024, 0), (.024, .004), (.012, .006)], 'steel', 22)
    # The sliding window: a frame, two panes in rails, a catch.
    room.band(g, ww, wh, .066, [(.030, 0), (.030, .010), (.027, .013), (.006, .013), (0, .010)], 'wall', 6, about=wc)
    room.band(g, ww, wh, .066, [(.003, .011), (-.002, .012), (-.010, .008), (-.012, 0), (-.012, -.044)], 'rubber', 6, about=wc)
    w0 = g.sub(wc[0], wc[1], -.022)
    for v in (-1, 1): room.block(w0.sub(0, v * (wh / 2 - .014), 0), ww - .05, .016, .022, 'alu', .002)
    ahead, astern = -s * ww * .25, s * ww * .25
    for m, n in ((ahead, .012), (astern, -.002)):
        for e in (-1, 1): room.block(w0.sub(m + e * (ww * .25 - .008), 0, n), .022, wh - .045, .010, 'alu', .002)
    room.block(w0.sub(astern - s * .0 - (-s) * .0, -.05, .008), .030, .075, .016, 'charcoal', .004)
    # Skirting, a socket, a pipe up the wall with its clips.
    room.block(g.sub(u((BACK_WALL + 6.50) / 2), h(FLOOR_Z + .045), 0), 6.50 - BACK_WALL, .085, .010, 'rubber', .003)
    room.block(g.sub(u((7.20 + 7.95) / 2), h(FLOOR_Z + .045), 0), .75, .085, .010, 'rubber', .003)
    borrow(fit, 'socket', (-.090, -1.02, .30) if s < 0 else (.090, -1.02, .30), about=(0, 0, 0), scale=(1 if s < 0 else -1, 1, 1))
    pipe = g.sub(u(6.30), 0, .012); room.rod(pipe.p(0, h(FLOOR_Z), 0), pipe.p(0, h(CEILING), 0), .0095, .0095, 'wall', 14)
    for z in (2.05, 2.65, 3.25): room.block(g.sub(u(6.30), h(z), 0), .050, .018, .0235, 'alu', .003); room.screw(g.sub(u(6.30) + .018, h(z), .0235), .0042, 30)
    for y in (6.18, 7.25, 8.0):
        for z in (2.45, 3.52):
            if y < 7.6 or z < 3: room.screw(g.sub(u(y), h(z)), .0060, y * 90)
    # A cove between wall and ceiling.
    y0, y1, y2 = BACK_WALL, front(CEILING - .055) - NEAR, front(CEILING) - .088; n = 14      # its two edges end in the corner's round
    v = [p for i in range(n + 1) for p in (Vector((s * SIDE, y0 + (y1 - y0) * i / n, CEILING - .055)), Vector((s * (SIDE - .055), y0 + (y2 - y0) * i / n, CEILING)))]
    room.add(v, [((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) if s > 0 else (2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1)) for i in range(n)], 'ceiling')

# --- ceiling, floor, the wall behind -------------------------------------------------------
top = Frame((0, 7.0, CEILING), (-1, 0, 0), (0, 1, 0)); edge = front(CEILING) - 7.0
room.panel(top, [(-SIDE, BACK_WALL - 7.0), (SIDE, BACK_WALL - 7.0), *[(x + .006, edge + y + .014) for x, y in turn[::-1]], *[(-x - .006, edge + y + .014) for x, y in turn]], [], 'ceiling', .14)
for y in (6.62, 7.24):
    room.block(top.sub(0, y - 7.0), 2 * SIDE - .12, .040, .004, 'ceiling', .0015, 1)
    for i in range(7): room.screw(top.sub(-1.32 + .44 * i, y - 7.0, .004), .0050, 40 * i)
under = FLOOR(0, 7.0, FLOOR_Z); room.panel(under, [(-SIDE, BACK_WALL - 7.0), (SIDE, BACK_WALL - 7.0), (SIDE, 1.345), (-SIDE, 1.345)], [], 'floor', .14)
for s in (-1, 1): room.block(FLOOR(s * (SIDE - .055), 6.85, FLOOR_Z), .110, .62, .006, 'alu', .002)
for i in range(9): room.block(FLOOR(0, 6.12 + .16 * i, FLOOR_Z), .62, .012, .0025, 'rubber', .001, 1)
wall = Frame((0, BACK_WALL, 2.70), (-1, 0, 0), (0, 0, 1)); behind = Frame((0, BACK_WALL - .050, 2.70), (1, 0, 0), (0, 0, 1))
gap = [(-.362, FLOOR_Z - 2.70 + .002), (.362, FLOOR_Z - 2.70 + .002), (.362, 3.565 - 2.70), (-.362, 3.565 - 2.70)]
for f in (wall, behind): room.panel(f, [(-SIDE, FLOOR_Z - 2.70), (SIDE, FLOOR_Z - 2.70), (SIDE, CEILING - 2.70), (-SIDE, CEILING - 2.70)], [gap], 'wall', .14)
for s in (-1, 1): room.quad(Frame((s * .362, BACK_WALL - .025, (FLOOR_Z + 3.565) / 2), (0, s, 0), (0, 0, 1)), .050, 3.565 - FLOOR_Z, 'wall', None, 0, 8)
room.quad(Frame((0, BACK_WALL - .025, 3.565), (-1, 0, 0), (0, 1, 0)), .724, .050, 'wall', None, 0, 6)
borrow(fit, 'rear_door', (0, BACK_WALL - 7.262, FLOOR_Z - 1.609), about=(0, 7.262, 1.609), scale=(1, 1, (3.560 - FLOOR_Z) / (3.515 - 1.609)), glass=glass)
for s in (-1, 1):       # covers over the cable ways, held by screws; at the driver's side a locker with slots
    for z, tall in ((2.09, .60), (2.98, .86)):
        c = wall.sub(s * .93, z - 2.70); room.block(c, .98, tall, .012, 'wall', .004)
        for i in (-1, 0, 1):
            for v in (-1, 1): room.screw(c.sub(i * .455, v * (tall / 2 - .030), .012), .0056, 50 * i + 25 * v)
box = wall.sub(-.93, .22, .012); room.block(box, .46, .52, .150, 'desk', .008, 3); room.block(box.sub(0, 0, .150), .43, .49, .004, 'desk', .002, 1)
for i in range(6): room.block(box.sub(0, .13 + .018 * i, .154), .24, .006, .0012, 'dark', .0004, 1)
room.block(box.sub(.17, -.02, .154), .020, .062, .012, 'charcoal', .004)
ext = FLOOR(1.33, BACK_WALL + .115, FLOOR_Z + .03)      # the extinguisher, in the corner behind the assistant
room.lathe(ext, [(.070, 0), (.074, .006), (.074, .40), (.066, .44), (.040, .468), (.022, .478), (.022, .50)], 'red', 36); room.rod(ext.p(0, 0, .50), ext.p(0, 0, .55), .017, .014, 'brass', 18)
room.block(ext.sub(0, .020, .545), .026, .110, .012, 'charcoal', .004); room.block(ext.sub(0, .025, .575), .026, .100, .008, 'charcoal', .003); room.lathe(ext, [(.0755, .20), (.0755, .225)], 'alu', 36, cap=False)

# --- the desk under the hood ---------------------------------------------------------------
TOP_Z = 2.423 + DZ; EDGE = 8.415 + DY; BACK = front(SILL) - .006
prof = [(BACK, TOP_Z), (EDGE + .016, TOP_Z), (EDGE, TOP_Z - .014), (EDGE, TOP_Z - .068), (EDGE + .014, TOP_Z - .078), (BACK, TOP_Z - .078)]
def slab(x0, x1, y_max):
    for i in range(10):
        a, b = x0 + (x1 - x0) * i / 10, x0 + (x1 - x0) * (i + 1) / 10; n = len(prof); v = [Vector((x, min(y, y_max), z)) for x in (a, b) for y, z in prof]
        # the top in cells, so that the hood's shade lies on it
        for j in range(8):
            q = [Vector((x, EDGE + .016 + (y_max - EDGE - .016) * t / 8, TOP_Z)) for t in (j, j + 1) for x in (a, b)]; room.add(q, [(0, 1, 3, 2)], 'desk')
        room.add(v, [(k, k + n, k + 1 + n, k + 1) for k in range(1, n - 1)], 'desk', None, True)
slab(-SIDE, SIDE, BACK)
room.block(Frame((0, EDGE + .040, TOP_Z - .150), (1, 0, 0), (0, 0, 1)), 2 * SIDE - .04, .150, .020, 'desk', .004)
for s in (-1, 1): room.block(FLOOR(s * (SIDE - .065), (EDGE + .16 + BACK) / 2, FLOOR_Z), .130, BACK - EDGE - .16, TOP_Z - .07 - FLOOR_Z, 'desk', .005)
borrow(fit, 'pedestal', (0, DY, .110)); borrow(fit, 'footboard', (0, DY, .115)); borrow(fit, 'heater', (0, DY, .115))
for x in (-.295, 0, .295): borrow(fit, 'pedal', (x, DY, .115))
room.quad(Frame((0, 7.0, 0), (1, 0, 0), (0, 0, 1)).sub(.170, 2.300, -(8.493 + DY - 7.0) + .0006), .190, .034, 'board', 'log')
room.quad(Frame((0, BACK - .0006, 2.578), (1, 0, 0), (0, 0, 1)).sub(.86), .330, .022, 'board', 'vcu')
# The plain wall behind the desk's opening for the legs.
room.panel(Frame((0, BACK - .02, 2.08), (1, 0, 0), (0, 0, 1)), [(-SIDE, -.33), (SIDE, -.33), (SIDE, .34), (-SIDE, .34)], [], 'wall', .14)
# The wiper's motor on the wall under the right-hand glass, near the pillar, with its air pipes; the hand lever over panel A.
m = Vector((.335, BACK - .062, 2.585)); room.rod(m + Vector((-.075, 0, 0)), m + Vector((.075, 0, 0)), .044, .044, 'motor', 32); room.lathe(Frame(m + Vector((-.075, 0, 0)), (0, 1, 0), (0, 0, 1)), [(.044, 0)], 'motor', 32)
for x in (-.062, .062): room.rod(m + Vector((x - .009, 0, 0)), m + Vector((x + .009, 0, 0)), .050, .050, 'motor', 32); room.lathe(Frame(m + Vector((x + .009, 0, 0)), (0, 1, 0), (0, 0, 1)), [(.050, 0)], 'motor', 32)
room.block(Frame(m + Vector((0, .060, 0)), (1, 0, 0), (0, 0, 1)), .110, .075, .030, 'motor', .004)
for x, mat in ((-.035, 'hose'), (.035, 'rubber')):
    a = m + Vector((x, -.030, -.030)); b = Vector((a.x, a.y - .010, TOP_Z)); room.rod(a, b, .0055, .0055, mat, 12)
r0 = Vector((-.300, 8.235, 2.735)); r1 = r0 + Vector((.012, -.020, .150)); room.rod(r0, r1, .0032, .0032, 'steel', 12); room.ball(r1, .0095, 'plastic', 20, 12); room.lathe(FLOOR(*r0), [(.012, -.012), (.012, .006), (.006, .010)], 'nickel', 20)

# --- the author's fittings ------------------------------------------------------------------
SEAT = -.92
borrow(fit, 'seat', (.14, SEAT, FLOOR_Z - 1.635), tile=.050); borrow(fit, 'seat', (1.42, SEAT - .06, FLOOR_Z - 1.635), tile=.050)
for s in (1, -1):
    m = (s, 1, 1)
    borrow(fit, 'ceiling_light', (0, -1.12, CEILING - 3.572), scale=m); borrow(fit, 'task_lamp', (s * .14, -1.085, CEILING - 3.451), scale=m)
    borrow(fit, 'blind', (-s * .030, -1.150, .045), scale=m)
    # The fan, on a bracket from the ceiling, as far in the corner as it goes: little of the glass is behind it.
    at = Vector((-s * 1.262, 7.860, 3.437)); was = Vector((-1.177, 8.735, 3.308)); borrow(fit, 'fan', at - Vector((-s * 1.177, 8.735, 3.308)), scale=m)
    j = Vector((-s * 1.307, 7.930, 3.492)); f = Vector((-s * 1.317, 7.875, CEILING)); fit.rod(j, f, .0085, .0085, 'alu', 16); fit.ball(j, .020, 'alu', 20, 12); fit.lathe(Frame(f, (-1, 0, 0), (0, 1, 0)), [(.034, 0), (.034, .006), (.014, .010)], 'alu', 28)
borrow(fit, 'ceiling_vent', (0, -.98, CEILING - 3.567))

K.finish(baked=True)
