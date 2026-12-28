"""The WAG-9's working cab: assets/models/cabs/wag9_desk.glb. The desk and the whole room round it.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wag9.py [-- --fast --keep-sheet --save]

The desk is the WAP7's (cab_desk_clw.py: both locomotives have the same panels), set into this cab.
The room is built here (cab_room.py), after docs/cabs/wag9.md and the openings of the game's wag9 body, which
were measured in its Blender master; seats, fans, lamps, door and pedals are the author's own from the WAP7 cab
(parts/cab_fittings.blend). Original geometry by gj94.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_kit as K, cab_desk_clw as Desk
from cab_kit import *
from cab_room import Room

DY, DZ = .10, .11                   # from the WAP7's place to this one
FLOOR_Z = 1.812                     # just over the body's own floor
WALL = (.400, .425, .415)           # light grey, the desk a darker one: 31082 was grey (docs/cabs/wag9.md)
GREY = (.235, .262, .262)

K.begin('wag9')
Desk.WAG9 = True; Desk.DESK = GREY
Desk.draw()
S.rect('log', 190, 34, 3, GREY); S.text('LOGBOOK HOLDER', 0, 0, 13, INK, wide=.8)
img = K.sheet_image(); Desk.materials(img)
material('charcoal', (.023, .030, .029), .55)
material('alu', (.40, .43, .43), .34, .45)
material('wall', WALL, .54)
material('ceiling', (.60, .61, .58), .60)
material('seam', (.012, .014, .015), .57)
material('cloth', (.075, .080, .082), .86, sheet=K.check_cloth('cloth', (.036, .039, .041), (.135, .143, .146), 64, 16))
material('diffuser', (.78, .80, .73), .38)
material('floor', (.044, .048, .046), .62)
material('motor', (.30, .33, .33), .42)
material('hose', (.02, .10, .30), .45)

desk, faces, glass = Desk.desk_parts(back=9.200, back_top=2.700, speedometer=(8.985, 9.183))
K.shift((0, DY, DZ))
part, fit = Part('Room'), Part('Fittings'); part.far = fit.far = True
part.speck((0, 8.90, 2.62)); fit.speck((0, 8.91, 2.62))

R = Room(part, y0=9.550 - .020, z0=2.03, lean=.245, sweep=0.0, sill=2.72, low=2.40, floor=FLOOR_Z, back=6.978, side=1.450, skirt=8.70,
    pane=(.6825, 2.850, 3.560, 1.155, .035),
    turn=[(1.285, 0), (1.345, -.006), (1.385, -.017), (1.414, -.034), (1.435, -.060), (1.446, -.092), (1.450, -.130)],
    cove=[(1.450, 3.495), (1.410, 3.520), (1.285, 3.562), (1.200, 3.588)],
    door=dict(y=(7.115, 7.715), top=3.470, glass=(7.405, 3.025, .405, .787, .030), rail=7.835, lock=1),
    win=dict(y=(7.970, 8.750), z=(2.725, 3.468), r=.030),
    wall_screws=[(7.02, 2.5), (7.02, 3.3), (7.84, 2.2), (8.86, 2.65), (8.86, 3.1), (8.86, 3.42), (7.84, 3.42)])
R.front_wall(seal='rubber')
for s in (-1, 1):
    g, u, h = R.side_wall(s)
    borrow(fit, 'socket', (-.022, .20, .42) if s < 0 else (.022, .20, .42), about=(0, 0, 0), scale=(1 if s < 0 else -1, 1, 1))
    pipe = g.sub(u(8.90), 0, .012); part.rod(pipe.p(0, h(FLOOR_Z), 0), pipe.p(0, h(3.49), 0), .0095, .0095, 'wall', 14)
    for z in (2.65, 3.05, 3.40): part.block(g.sub(u(8.90), h(z), 0), .050, .018, .0235, 'alu', .003); part.screw(g.sub(u(8.90) + .018, h(z), .0235), .0042, 30)
R.coves(); R.ceiling_floor(seams=(7.55, 8.35), ribs=(10, 7.12, .13))
wall = R.back_wall(.724, 3.500)

borrow(fit, 'rear_door', (0, R.back - 7.262, FLOOR_Z - 1.609), about=(0, 7.262, 1.609), scale=(1, 1, (3.496 - FLOOR_Z) / (3.515 - 1.609)), glass=glass)
# Covers over the cable ways, held by screws; behind the driver a locker with slots, a coat hook; behind the assistant the extinguisher.
for s in (-1, 1):
    for z, tall in ((2.13, .56), (2.95, .84)):
        c = wall.sub(s * .90, z - 2.70); part.block(c, .94, tall, .012, 'wall', .004)
        for i in (-1, 0, 1):
            for v in (-1, 1): part.screw(c.sub(i * .435, v * (tall / 2 - .030), .012), .0056, 50 * i + 25 * v)
box = wall.sub(.90, .28, .012); part.block(box, .44, .50, .120, 'desk', .008, 3); part.block(box.sub(0, 0, .120), .41, .47, .004, 'desk', .002, 1)
for i in range(6): part.block(box.sub(0, .12 + .018 * i, .124), .24, .006, .0012, 'dark', .0004, 1)
part.block(box.sub(-.165, -.02, .124), .020, .062, .012, 'charcoal', .004)
for x in (-.52, -1.28): hook = wall.sub(x, .72); part.block(hook, .030, .055, .004, 'alu', .001, 1); part.rod(hook.p(0, -.010, 0), hook.p(0, .010, .050), .0045, .0045, 'steel', 12)
ext = FLOOR(1.31, R.back + .110, FLOOR_Z + .03)
part.lathe(ext, [(.070, 0), (.074, .006), (.074, .40), (.066, .44), (.040, .468), (.022, .478), (.022, .50)], 'red', 36); part.rod(ext.p(0, 0, .50), ext.p(0, 0, .55), .017, .014, 'brass', 18)
part.block(ext.sub(0, .020, .545), .026, .110, .012, 'charcoal', .004); part.block(ext.sub(0, .025, .575), .026, .100, .008, 'charcoal', .003); part.lathe(ext, [(.0755, .20), (.0755, .225)], 'alu', 36, cap=False)

# --- the desk under the hood ---------------------------------------------------------------
TOP_Z = 2.423 + DZ; EDGE = 8.415 + DY; BACK = R.front(R.sill) - .006; S_ = R.side
R.slab(EDGE, TOP_Z)
part.block(Frame((0, EDGE + .040, TOP_Z - .150), (1, 0, 0), (0, 0, 1)), 2 * S_ - .04, .150, .020, 'desk', .004)
for s in (-1, 1): part.block(FLOOR(s * (S_ - .065), (EDGE + .16 + BACK) / 2, FLOOR_Z), .130, BACK - EDGE - .16, TOP_Z - .07 - FLOOR_Z, 'desk', .005)
# The author's fittings stood on a floor 0.80 m under its desk top; here it is 0.72 m.
UP = FLOOR_Z - 1.635
low = lambda name, at, k, **q: borrow(fit, name, (at, DY, UP), about=(0, 0, 1.635), scale=(1, 1, k), **q)
low('pedestal', 0, (TOP_Z - .070 - FLOOR_Z) / (2.365 - 1.635)); low('footboard', 0, .92); low('heater', 0, .92)
for x in (-.295, 0, .295): borrow(fit, 'pedal', (x, DY, UP - .012))
part.quad(Frame((0, 7.0, 0), (1, 0, 0), (0, 0, 1)).sub(.170, 2.330, -(8.493 + DY - 7.0) + .0006), .190, .034, 'board', 'log')
part.panel(Frame((0, BACK - .02, (FLOOR_Z + TOP_Z) / 2), (1, 0, 0), (0, 0, 1)), [(-S_, -.36), (S_, -.36), (S_, .33), (-S_, .33)], [], 'wall', .14)
# The wiper's motor on the wall under the right-hand glass, near the pillar, with its air pipes; the hand lever over panel A.
m = Vector((.360, BACK - .062, 2.665)); part.rod(m + Vector((-.075, 0, 0)), m + Vector((.075, 0, 0)), .044, .044, 'motor', 32); part.lathe(Frame(m + Vector((-.075, 0, 0)), (0, 1, 0), (0, 0, 1)), [(.044, 0)], 'motor', 32)
for x in (-.062, .062): part.rod(m + Vector((x - .009, 0, 0)), m + Vector((x + .009, 0, 0)), .050, .050, 'motor', 32); part.lathe(Frame(m + Vector((x + .009, 0, 0)), (0, 1, 0), (0, 0, 1)), [(.050, 0)], 'motor', 32)
part.block(Frame(m + Vector((0, .060, 0)), (1, 0, 0), (0, 0, 1)), .110, .075, .030, 'motor', .004)
for x, mat in ((-.035, 'hose'), (.035, 'rubber')): a = m + Vector((x, -.030, -.030)); part.rod(a, Vector((a.x, a.y - .010, TOP_Z)), .0055, .0055, mat, 12)

# --- the author's fittings ------------------------------------------------------------------
borrow(fit, 'seat', (.02, .02, UP), tile=.036); borrow(fit, 'seat', (1.44, -.06, UP), tile=.036)
C = R.cove[-1][1]
for s in (1, -1):
    m = (s, 1, 1)
    borrow(fit, 'ceiling_light', (0, -.18, C - 3.572), scale=m); borrow(fit, 'task_lamp', (s * .10, -.03, C - 3.451), scale=m)
    borrow(fit, 'blind', (-s * .012, .045, .012), scale=m)
    # The fan, on a bracket from the ceiling, as far in the corner as it goes.
    at = Vector((-s * 1.225, 8.930, 3.400)); borrow(fit, 'fan', at - Vector((-s * 1.177, 8.735, 3.308)), scale=m)
    j = Vector((-s * 1.262, 8.990, 3.455)); f = Vector((-s * 1.262, 8.940, 3.566)); fit.rod(j, f, .0085, .0085, 'alu', 16); fit.ball(j, .020, 'alu', 20, 12); fit.lathe(Frame(f, (-1, 0, 0), (0, 1, 0)), [(.034, 0), (.034, .006), (.014, .010)], 'alu', 28)
borrow(fit, 'ceiling_vent', (0, .10, C - 3.567))

K.finish(baked=True)
