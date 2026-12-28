"""The Amrit Bharat's WAP5: its working cab, assets/models/cabs/ab2_wap5_desk.glb. The desk and the whole room round it.

    blender --background --factory-startup --python tools/blender/build_cab_desk_ab2_wap5.py [-- --fast --keep-sheet --save]

The desk is the WAP5's (cab_desk_clw.py), set into the streamlined cab. The room is built here (cab_room.py),
after docs/cabs/ab2_wap5.md and the openings of the game's ab2_wap5 body, which were measured in its model: one wide
raked windscreen, slanting corners, a three-cornered window ahead of the door. Seats, lamps, door and pedals are the
author's own from the WAP7 cab (parts/cab_fittings.blend). Original geometry by gj94.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_kit as K, cab_desk_clw as Desk
from cab_kit import *
from cab_room import Room, soft, hoop

DY, DZ = -.02, .10                  # from the WAP7's place to this one
FLOOR_Z = 1.764                     # just over the body's own floor
WALL = (.560, .575, .550)           # the pale grey of the model's own cab
LEAN, NOSE, FLAT = .79, 1.10, 1.005 # the windscreen's rake; how fast the corners fall back; half the flat of the front

class Nose(Room):
    """A room whose front is flat in the middle and falls back to both sides at a slant; one windscreen."""
    def front(self, z, x=0.0): return 9.087 - LEAN * (z - 2.8) - NOSE * max(0.0, abs(x) - FLAT)

    def middle(self, wall='wall'):
        """The flat of the front with the windscreen's opening, its frame and seal."""
        R = self.part; lo, hi, w, rad = self.glass; m = (lo + hi) / 2; k = math.sqrt(1 + LEAN ** 2); tall = (hi - lo) * k; top = self.cove[-1]; bend = self.cove[-2]
        f = Frame((0, self.front(m), m), (1, 0, 0), (0, -LEAN / k, 1 / k)); v = lambda z: (z - m) * k
        line = [(-FLAT, v(self.sill)), (FLAT, v(self.sill)), (FLAT, v(bend[1])), (top[0], v(top[1]) + .008), (-top[0], v(top[1]) + .008), (-FLAT, v(bend[1]))]
        R.panel(f, line, [rounded(w, tall, rad, 8)], wall, .10)
        R.band(f, w, tall, rad, [(.040, 0), (.040, .007), (.035, .010), (.012, .010), (.009, .008)], wall, 8)
        R.band(f, w, tall, rad, [(.013, .007), (.012, .0135), (.007, .015), (.002, .0135), (-.002, .0155), (-.009, .012), (-.0105, .003)], 'rubber', 8)
        ring = rounded(w - .021, tall - .021, rad - .0105, 8); n = len(ring)
        p = [f.p(x, y - d * LEAN, .003 - d) for d in (0, .052) for x, y in ring]; q = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]; a, b, c = (p[i] for i in q[0][:3])
        R.add(p, q if (b - a).cross(c - a).dot(f.p() - a) > 0 else [t[::-1] for t in q], 'rubber', None, True)
        for i in range(12):
            for s in (-1, 1): R.screw(f.sub((i - 5.5) * w * .085, s * (tall / 2 + .025), .010), .0046, 47 * i)
        return f, v

R = Nose(None, sill=2.690, low=2.40, floor=FLOOR_Z, back=7.245, side=1.495, skirt=8.45, y0=0, z0=0, lean=LEAN, sweep=0, glass=(2.768, 3.515, 1.815, .045),
    turn=[(FLAT, 0), (1.13, 0), (1.26, 0), (1.38, 0), (1.45, -.006), (1.480, -.018), (1.495, -.050)],
    cove=[(1.495, 3.610), (1.462, 3.690), (1.360, 3.750), (FLAT, 3.815), (.960, 3.822)],
    door=dict(y=(7.325, 7.940), top=3.560, glass=(7.625, 2.985, .425, .730, .040), lock=1),
    win=dict(y=(8.055, 8.455), z=(2.625, 3.160), r=.022, shape=[(8.062, 2.625), (8.455, 2.625), (8.195, 3.160), (8.062, 3.160)]),
    wall_screws=[(7.27, 2.5), (7.27, 3.3), (8.00, 2.2), (8.52, 2.60), (8.00, 3.40)])
R.k = LEAN

K.begin('ab2_wap5')
Desk.WAP5 = Desk.MEMOTEL = True
Desk.draw()
for n in ('HT', 'LT'): S.rect('p_' + n, 26, 11, 4, (.012, .012, .013)); S.text(n, 0, 0, 5.4)
S.rect('log', 190, 34, 3, DESK); S.text('LOGBOOK HOLDER', 0, 0, 13, INK, wide=.8)
img = K.sheet_image(); Desk.materials(img)
material('charcoal', (.023, .030, .029), .55)
material('alu', (.40, .43, .43), .34, .45)
material('wall', WALL, .54)
material('ceiling', (.66, .67, .64), .60)
material('seam', (.008, .009, .010), .57)
material('cloth', (.060, .064, .068), .86, sheet=K.check_cloth('cloth', (.024, .027, .031), (.092, .098, .106), 64, 16))
material('diffuser', (.78, .80, .73), .38)
material('floor', (.052, .058, .062), .62)
material('hose', (.02, .10, .30), .45)

desk, faces, glass = Desk.desk_parts(back=9.085, back_top=2.690, taper=.215,
    speedometer=(-1.100, 8.590, 2.998, .62, lambda x, z: R.front(z + DZ, x) - DY + .004))
K.shift((0, DY, DZ))
part, fit = Part('Room'), Part('Fittings'); part.far = fit.far = True; R.part = part
part.speck((0, 8.70, 2.62)); fit.speck((0, 8.71, 2.62))

wind, v_of = R.middle()
R.corners()
for s in (-1, 1):
    g, u, h = R.side_wall(s)
    borrow(fit, 'socket', (-.067, -.62, .37) if s < 0 else (.067, -.62, .37), about=(0, 0, 0), scale=(1 if s < 0 else -1, 1, 1))
R.coves(); R.ceiling_floor(seams=(7.95,), ribs=(8, 7.38, .13), to=8.560)
last = [(-R.side, 8.560), (R.side, 8.560), (R.side, 8.565), (FLAT, 9.10), (-FLAT, 9.10), (-R.side, 8.565)]; part.add([Vector((x, y, FLOOR_Z)) for x, y in last], [(0, 1, 2, 3, 4, 5)], 'floor')
wall = R.back_wall(.724, 3.500)
borrow(fit, 'rear_door', (0, R.back - 7.262, FLOOR_Z - 1.609), about=(0, 7.262, 1.609), scale=(1, 1, (3.496 - FLOOR_Z) / (3.515 - 1.609)), glass=glass)
# Covers over the cable ways, held by screws; behind the driver a locker with slots; behind the assistant the extinguisher.
for s in (-1, 1):
    for z, tall in ((2.10, .58), (2.98, .92)):
        c = wall.sub(s * .925, z - 2.70); part.block(c, .97, tall, .012, 'wall', .004)
        for i in (-1, 0, 1):
            for q in (-1, 1): part.screw(c.sub(i * .450, q * (tall / 2 - .030), .012), .0056, 50 * i + 25 * q)
box = wall.sub(.93, .28, .012); part.block(box, .44, .50, .030, 'desk', .008, 3); part.block(box.sub(0, 0, .030), .41, .47, .004, 'desk', .002, 1)
for i in range(6): part.block(box.sub(0, .12 + .018 * i, .034), .24, .006, .0012, 'dark', .0004, 1)
part.block(box.sub(-.165, -.02, .034), .020, .062, .012, 'charcoal', .004)
for x in (-.52, -1.28): hook = wall.sub(x, .72); part.block(hook, .030, .055, .004, 'alu', .001, 1); part.rod(hook.p(0, -.010, 0), hook.p(0, .010, .050), .0045, .0045, 'steel', 12)
ext = FLOOR(1.40, R.back + .085, FLOOR_Z + .03)
part.lathe(ext, [(.070, 0), (.074, .006), (.074, .40), (.066, .44), (.040, .468), (.022, .478), (.022, .50)], 'red', 36); part.rod(ext.p(0, 0, .50), ext.p(0, 0, .55), .017, .014, 'brass', 18)
part.block(ext.sub(0, .020, .545), .026, .110, .012, 'charcoal', .004); part.block(ext.sub(0, .025, .575), .026, .100, .008, 'charcoal', .003); part.lathe(ext, [(.0755, .20), (.0755, .225)], 'alu', 36, cap=False)

# --- the desk under the hood ---------------------------------------------------------------
TOP_Z = 2.423 + DZ; EDGE = 8.415 + DY; BACK = R.front(R.sill) - .006; S_ = R.side; SIDE_Y = R.front(R.sill, S_)
R.slab(EDGE, TOP_Z)
part.block(Frame((0, EDGE + .040, TOP_Z - .150), (1, 0, 0), (0, 0, 1)), 2 * S_ - .04, .150, .020, 'desk', .004)
for s in (-1, 1): part.block(FLOOR(s * (S_ - .065), (EDGE + .16 + SIDE_Y - .10) / 2, FLOOR_Z), .130, max(.02, SIDE_Y - .10 - EDGE - .16), TOP_Z - .07 - FLOOR_Z, 'desk', .005)
UP = FLOOR_Z - 1.635
low = lambda name, at, k, **q: borrow(fit, name, (at, DY, UP), about=(0, 0, 1.635), scale=(1, 1, k), **q)
low('pedestal', 0, (TOP_Z - .070 - FLOOR_Z) / (2.365 - 1.635)); low('footboard', 0, .97); low('heater', 0, .97)
for x in (-.295, 0, .295): borrow(fit, 'pedal', (x, DY, UP - .006))
part.quad(Frame((0, 7.0, 0), (1, 0, 0), (0, 0, 1)).sub(.170, 2.322, -(8.493 + DY - 7.0) + .0006), .190, .034, 'board', 'log')
# The plain wall behind the desk's opening for the legs, with the nose's corners.
plan = [(-S_, R.front(R.sill, S_) - .05)] + [(x, R.front(R.sill, x)) for x in (-1.44, -FLAT, FLAT, 1.44)] + [(S_, R.front(R.sill, S_) - .05)]; n = len(plan)
part.add([Vector((x, y - .02, z)) for z in (FLOOR_Z, TOP_Z) for x, y in plan], [(i, i + 1, i + 1 + n, i + n) for i in range(n - 1)], 'wall')

# --- the author's fittings ------------------------------------------------------------------
borrow(fit, 'seat', (.02, .05, UP), tile=.036); borrow(fit, 'seat', (1.42, .06, UP), tile=.036)      # room behind them to the side doors
C = R.cove[-1][1]
for s in (1, -1):
    m = (s, 1, 1); borrow(fit, 'ceiling_light', (0, -.30, C - 3.572), scale=m); borrow(fit, 'task_lamp', (s * .10, -.92, C - 3.451), scale=m)
borrow(fit, 'ceiling_vent', (0, 0, C - 3.567))

K.finish(baked=True)
