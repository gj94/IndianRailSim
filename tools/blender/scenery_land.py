"""Working land and water beside the line: agent `land` (docs/land-scenery.md).

Original geometry authored in metres (Godot frame: X, Y up, front faces -Z), vertex
coloured, no textures. BACKGROUND Blender only, through build_land_scenery.py:

  blender --background --factory-startup --python tools/blender/build_land_scenery.py [-- --only=a,b]

Trees (impostor-baked, 'bark'/'leaves' surfaces):
  land_rubber_tree        Hevea in a Kerala smallholding: straight grey trunk, tapping panel
                          with the half-spiral cut, latex cup and polythene rain guard,
                          forking at 3-4 m into a high narrow crown of leaf whorls
  land_areca_palm         arecanut: a very thin ringed trunk 12-13 m, green crownshaft,
                          a small crown of arching pinnate fronds, a nut bunch
  land_areca_pepper_palm  the same palm used as a standard for a black pepper vine
Props (one 'architecture' surface each):
  land_hay_kuna           a Kerala straw stack (vaikkol kuna) built round a pole
  land_pump_shed          a paddy pump house on the bund, its outlet pipe to the canal
  land_scarecrow          a stake, an old shirt and a painted pot
  land_duck_flock         about forty Kuttanad ducks (mostly brown, some white)
  land_cheena_vala        a Chinese fishing net on its cantilever, net raised
  land_kettuvallam        a rice barge with its arched woven-mat roof
  land_hyacinth_mat       a floating mat of water hyacinth in flower
  land_laterite_stack     stacks of cut laterite blocks
  land_rubber_smokehouse  a smallholder's smoke shed with latex sheets drying on rods
"""
import math
import random
from mathutils import Vector
from build_scenery import Geometry, CONCRETE, WOOD, DARK
from scenery_vegetation import leaf, curved_branch
from scenery_landmarks import ellipsoid


# ---- helpers ---------------------------------------------------------------

def face(g, pts, kind, colour, outward=None, both=False, smooth=False):
    """A polygon; with `outward` its winding is fixed so the front faces that way."""
    pts = [Vector(p) for p in pts]
    if outward is not None:
        n = Vector((0, 0, 0))
        for i in range(len(pts)):
            n += pts[i].cross(pts[(i + 1) % len(pts)])
        if n.dot(Vector(outward)) < 0: pts = list(reversed(pts))
    g.mesh(pts, [tuple(range(len(pts)))], kind, colour, smooth)
    if both: g.mesh(list(reversed(pts)), [tuple(range(len(pts)))], kind, colour, smooth)


def blade(g, base, tip, width, colour, kind='detail', droop=0.0):
    """A two-sided leaf (props use the culled architecture surface)."""
    a, b = Vector(base), Vector(tip); d = b - a
    side = d.cross(Vector((0, 1, 0)))
    if side.length < 1e-4: side = Vector((1, 0, 0))
    side.normalize()
    mid = a + d * .45 + Vector((0, width * .2 - droop, 0))
    pts = [a, mid - side * width * .5, b, mid + side * width * .5]
    g.mesh(pts, [(0, 1, 2, 3)], kind, colour)
    g.mesh(list(reversed(pts)), [(0, 1, 2, 3)], kind, colour)


def revolve(g, profile, kind, colour_at, sides=16, rng=None, wobble=0.0, centre=(0, 0, 0), smooth=True):
    """Surface of revolution round Y from a (radius, y) profile, bottom to top."""
    c = Vector(centre); verts = []; cols = []
    for j, (r, y) in enumerate(profile):
        for i in range(sides):
            a = i * math.tau / sides
            k = 1.0 + (rng.uniform(-wobble, wobble) if rng is not None and 0 < j < len(profile) - 1 else 0.0)
            verts.append(c + Vector((math.cos(a) * r * k, y, math.sin(a) * r * k)))
            cols.append(colour_at(j, i))
    for j in range(len(profile) - 1):
        for i in range(sides):
            a = j * sides + i; b = j * sides + (i + 1) % sides
            quad = [verts[a], verts[a + sides], verts[b + sides], verts[b]]
            col = cols[a]
            mid = sum(quad, Vector((0, 0, 0))) / 4
            face(g, quad, kind, col, mid - Vector((c.x, mid.y, c.z)), smooth=smooth)


def rock(g, p, r, colour, rng):
    """A lumpy granite boulder (a squashed, jittered octahedron-ish ellipsoid)."""
    p = Vector(p); verts = []
    rings = [(-1.0, .0), (-.45, .85), (.35, 1.0), (.9, .45)]
    sides = 6
    for y, rad in rings:
        for i in range(sides):
            a = i * math.tau / sides + y
            k = rng.uniform(.8, 1.15)
            verts.append(p + Vector((math.cos(a) * r * rad * k, y * r * .8, math.sin(a) * r * rad * k)))
    top = p + Vector((0, r * .95, 0))
    for j in range(len(rings) - 1):
        for i in range(sides):
            a = j * sides + i; b = j * sides + (i + 1) % sides
            q = [verts[a], verts[a + sides], verts[b + sides], verts[b]]
            mid = sum(q, Vector((0, 0, 0))) / 4
            face(g, q, 'detail', colour, mid - p)
    base = (len(rings) - 1) * sides
    for i in range(sides):
        q = [verts[base + i], top, verts[base + (i + 1) % sides]]
        face(g, q, 'detail', colour, Vector((0, 1, 0)))


# ---- rubber -----------------------------------------------------------------

def land_rubber_tree():
    """Hevea brasiliensis as tapped in a Kerala smallholding, about 15 m."""
    rng = random.Random(4417); g = Geometry('land_rubber_tree')
    fork = 3.6
    lean = Vector((.22, 0, .05))
    trunk = [lean * (t * t) + Vector((math.sin(t * 2.3) * .04, fork * t, 0)) for t in [i / 6 for i in range(7)]]
    # Smooth ash-grey bark, darker at the foot, mottled (rings of slightly different grey).
    for i in range(6):
        t0 = i / 6; t1 = (i + 1) / 6
        tone = rng.uniform(.97, 1.03) * (.88 if i == 0 else 1.0)
        g.cylinder(trunk[i], trunk[i + 1], .155 - .03 * t0 + (.035 if i == 0 else 0), 'bark', (.37 * tone, .36 * tone, .33 * tone), 9, .155 - .03 * t1)
    # Root flare: low swellings running into the ground.
    for k in range(5):
        a = k * math.tau / 5 + .3
        d = Vector((math.cos(a), 0, math.sin(a)))
        g.cylinder(d * .10 + Vector((0, .30, 0)), d * .30 + Vector((0, -.10, 0)), .085, 'bark', (.30, .28, .25), 5, .05)
    # Lichen patches: pale grey-green flakes on the bark.
    for k in range(9):
        a = rng.uniform(0, math.tau); y = rng.uniform(.4, fork - .3)
        r = .158 - .03 * (y / fork) + .006
        n = Vector((math.cos(a), 0, math.sin(a))); s = Vector((-n.z, 0, n.x))
        c = Vector((0, y, 0)) + lean * ((y / fork) ** 2) + n * r
        w = rng.uniform(.05, .09); h = rng.uniform(.10, .22)
        face(g, [c - s * w + Vector((0, -h, 0)), c + s * w + Vector((0, -h, 0)), c + s * w + Vector((0, h, 0)), c - s * w + Vector((0, h, 0))],
             'bark', (.55, .56, .50), n)
    # Tapping panel on the -Z face: renewed bark below the half-spiral cut, the cut
    # itself white with latex, the vertical channel, spout and cup.
    panel_lo, cut_hi, cut_lo = .62, 1.42, 1.06
    steps = 8
    def on_trunk(a, y, out=0.0):
        r = .158 - .03 * (y / fork) + out
        return Vector((math.cos(a) * r, y, math.sin(a) * r)) + lean * ((y / fork) ** 2)
    for i in range(steps):
        a0 = -math.pi * .5 - math.pi * .5 + math.pi * i / steps
        a1 = -math.pi * .5 - math.pi * .5 + math.pi * (i + 1) / steps
        y0 = cut_hi + (cut_lo - cut_hi) * i / steps; y1 = cut_hi + (cut_lo - cut_hi) * (i + 1) / steps
        mid_a = (a0 + a1) * .5; n = Vector((math.cos(mid_a), 0, math.sin(mid_a)))
        # Renewed bark: brown, below the cut down to the panel's foot.
        face(g, [on_trunk(a0, panel_lo, .004), on_trunk(a1, panel_lo, .004), on_trunk(a1, y1 - .012, .004), on_trunk(a0, y0 - .012, .004)],
             'bark', (.27, .19, .13), n)
        # The cut: a narrow band of fresh latex-white.
        face(g, [on_trunk(a0, y0 - .014, .007), on_trunk(a1, y1 - .014, .007), on_trunk(a1, y1 + .012, .007), on_trunk(a0, y0 + .012, .007)],
             'bark', (.86, .84, .76), n)
        # Old cuts: a few faint ridges on the renewed bark.
        for k in range(1, 4):
            d = k * .14
            if y1 - d < panel_lo + .02: continue
            face(g, [on_trunk(a0, y0 - d - .006, .006), on_trunk(a1, y1 - d - .006, .006), on_trunk(a1, y1 - d + .006, .006), on_trunk(a0, y0 - d + .006, .006)],
                 'bark', (.20, .14, .10), n)
    a_end = 0.0  # the cut's low end, on the +X side of the panel
    n_end = Vector((math.cos(a_end), 0, math.sin(a_end)))
    face(g, [on_trunk(a_end - .07, cut_lo - .01, .008), on_trunk(a_end + .07, cut_lo - .01, .008), on_trunk(a_end + .07, .56, .008), on_trunk(a_end - .07, .56, .008)],
         'bark', (.70, .68, .60), n_end)
    spout = on_trunk(a_end, .55, .02)
    g.beam(spout, spout + n_end * .07 + Vector((0, -.02, 0)), .025, 'bark', (.55, .55, .52), .006)
    cup = on_trunk(a_end, .40, .09)
    g.cylinder(cup + Vector((0, -.06, 0)), cup + Vector((0, .05, 0)), .07, 'bark', (.06, .06, .06), 8, .085)
    g.cylinder(cup + Vector((0, .048, 0)), cup + Vector((0, .052, 0)), .082, 'bark', (.88, .86, .78), 8, .082)  # latex in the cup
    g.beam(cup + Vector((0, .05, 0)) - n_end * .08, cup + Vector((0, .07, 0)), .008, 'bark', (.45, .45, .42))
    # Rain guard: a polythene skirt above the cut, flaring out and down.
    sides = 12
    for i in range(sides):
        a0 = i * math.tau / sides; a1 = (i + 1) * math.tau / sides
        top0 = on_trunk(a0, 1.70, .01); top1 = on_trunk(a1, 1.70, .01)
        bot0 = on_trunk(a0, 1.50, .13); bot1 = on_trunk(a1, 1.50, .13)
        n = Vector((math.cos((a0 + a1) * .5), .6, math.sin((a0 + a1) * .5)))
        face(g, [top0, top1, bot1, bot0], 'bark', (.68, .70, .69), n, both=True)
    # Limbs: three ascending from the fork, sub-branches, a high crown of leaf whorls.
    top = trunk[-1]
    whorls = []
    for limb in range(3):
        a = limb * math.tau / 3 + rng.uniform(-.3, .3)
        out = Vector((math.cos(a), 0, math.sin(a)))
        length = rng.uniform(7.5, 9.5)
        pts = [top]
        for k in range(1, 6):
            t = k / 5
            pts.append(top + out * (1.6 * t + .9 * t * t) * (length / 9) + Vector((0, length * t, 0)) + Vector((rng.uniform(-.15, .15), 0, rng.uniform(-.15, .15))))
        curved_branch(g, pts, .10, 'bark', (.34, .33, .30), .025, 6)
        for k in range(2, 6):
            whorls.append((pts[k], out))
            if k in (2, 3, 4):
                side = Vector((-out.z, 0, out.x)) * (1 if (k + limb) % 2 else -1)
                tip = pts[k] + (side * .7 + out * .5) * rng.uniform(1.6, 2.4) + Vector((0, rng.uniform(1.0, 2.0), 0))
                g.cylinder(pts[k], tip, .035, 'bark', (.33, .32, .29), 4, .012)
                whorls.append((tip, (side + out).normalized()))
                whorls.append((pts[k].lerp(tip, .55) + Vector((0, .3, 0)), (side + out).normalized()))
    # Leaf whorls: trifoliate leaves bunched at the shoot tips, dark and glossy,
    # drooping, in tiers. Those on the branches, then more filling a crown about
    # 6 m across from 6.5 to 14 m (a plantation's crowns close over the rows).
    crown_c = top + Vector((.35, 6.6, 0)); crown_r = Vector((3.0, 3.6, 3.0))
    while len(whorls) < 62:
        u = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if u.length > 1.0 or u.length < .45: continue
        whorls.append((crown_c + Vector((u.x * crown_r.x, u.y * crown_r.y, u.z * crown_r.z)), Vector((u.x, 0, u.z)).normalized() if abs(u.x) + abs(u.z) > .05 else Vector((1, 0, 0))))
    for centre, out in whorls:
        c = centre + Vector((rng.uniform(-.3, .3), rng.uniform(-.2, .3), rng.uniform(-.3, .3)))
        for n in range(6):
            theta = n * math.tau / 6 + rng.uniform(-.25, .25)
            d = (Vector((math.cos(theta), rng.uniform(-.6, -.15), math.sin(theta))) + out * .35).normalized()
            tone = rng.uniform(.8, 1.2)
            roll = rng.random()
            colour = (.22, .13, .03) if roll < .03 else ((.090 * tone, .140 * tone, .036 * tone) if roll < .22 else (.042 * tone, .082 * tone, .022 * tone))
            leaf(g, c, c + d * rng.uniform(.70, .92), rng.uniform(.28, .36), colour, rng.uniform(-.5, .5))
    return g


# ---- areca and pepper -------------------------------------------------------

def _areca(name, seed, pepper=False):
    rng = random.Random(seed); g = Geometry(name)
    height = 12.4
    lean = Vector((rng.uniform(.25, .6), 0, rng.uniform(-.2, .2)))
    def axis(t):
        return lean * (t ** 1.6) + Vector((math.sin(t * 2.6) * .05, height * t, 0))
    rings = 16
    for i in range(rings):
        t0 = i / rings; t1 = (i + 1) / rings
        upper = t0 > .82
        light = i % 2 == 0
        colour = (.20, .25, .13) if upper else ((.25, .24, .21) if light else (.23, .22, .19))
        g.cylinder(axis(t0), axis(t1), .085 - .02 * t0, 'bark', colour, 7, .085 - .02 * t1)
    crown = axis(1.0)
    # Smooth green crownshaft.
    g.cylinder(crown, crown + Vector((0, 1.15, 0)), .095, 'leaves', (.17, .27, .07), 7, .07)
    head = crown + Vector((0, 1.15, 0))
    # Fronds: arching pinnate leaves, leaflets hanging from the rachis.
    for frond in range(9):
        theta = frond * 2.399963 + rng.uniform(-.1, .1)
        direction = Vector((math.cos(theta), 0, math.sin(theta)))
        across = Vector((-direction.z, 0, direction.x))
        length = rng.uniform(2.3, 2.9)
        lift = 2.4 if frond < 3 else (1.5 if frond < 7 else .5)
        def along(t, length=length, lift=lift, direction=direction):
            return head + direction * length * t * (1.0 if lift < 2 else .6) + Vector((0, length * (lift * t - (lift * .55 + .5) * t * t), 0))
        pts = [along(i / 6) for i in range(7)]
        dry = frond == 8
        curved_branch(g, pts, .025, 'leaves', (.36, .30, .16) if dry else (.16, .25, .07), .006, 4)
        for side in (-1, 1):
            for i in range(8):
                t = .12 + i * .105
                p = along(t)
                span = (.45 + .45 * math.sin(math.pi * t)) * rng.uniform(.85, 1.1)
                tip = p + across * side * span * .55 + direction * span * .35 + Vector((0, -span * .7, 0))
                tone = rng.uniform(.85, 1.15)
                colour = (.34, .27, .12) if dry else (.055 * tone, .11 * tone, .028 * tone)
                leaf(g, p, tip, rng.uniform(.07, .095), colour, rng.uniform(-.3, .3))
    # The nut bunch below the crownshaft: green and ripening orange nuts.
    for bunch in range(2):
        a = bunch * 2.6 + .4
        b = crown + Vector((math.cos(a) * .22, -.25 - bunch * .2, math.sin(a) * .22))
        ripe = bunch == 0
        g.cylinder(crown + Vector((math.cos(a) * .08, .05, math.sin(a) * .08)), b, .02, 'bark', (.42, .38, .20), 4)
        for k in range(9):
            q = b + Vector((rng.uniform(-.14, .14), rng.uniform(-.28, .02), rng.uniform(-.14, .14)))
            colour = (.62, .32, .06) if ripe and k % 3 else (.24, .36, .08)
            g.cylinder(q - Vector((0, .03, 0)), q + Vector((0, .03, 0)), .03, 'bark', colour, 5, .024)
    if pepper:
        # Black pepper trained up the palm: a bushy column of glossy heart-shaped
        # leaves to about 6.5 m, thinner near its top, two vine stems spiralling,
        # a few hanging spikes of green and reddening berries.
        for stem in range(2):
            pts = []
            for k in range(14):
                t = k / 13
                a = stem * math.pi + t * 5.5
                pts.append(axis(t * .52) + Vector((math.cos(a) * .11, 0, math.sin(a) * .11)))
            curved_branch(g, pts, .018, 'bark', (.22, .20, .12), .01, 3)
        for k in range(160):
            y_t = rng.uniform(.02, .55)
            a = rng.uniform(0, math.tau)
            fullness = 1.0 - (y_t / .55) ** 2 * .55
            r = .10 + rng.uniform(.05, .32) * fullness
            c = axis(y_t) + Vector((math.cos(a) * r, 0, math.sin(a) * r))
            d = Vector((math.cos(a), rng.uniform(-.8, -.2), math.sin(a))).normalized()
            tone = rng.uniform(.8, 1.2)
            leaf(g, c, c + d * rng.uniform(.24, .32), rng.uniform(.18, .23), (.038 * tone, .090 * tone, .024 * tone), rng.uniform(-.6, .6))
        for k in range(10):
            t = rng.uniform(.08, .45); a = rng.uniform(0, math.tau)
            c = axis(t) + Vector((math.cos(a) * .3, 0, math.sin(a) * .3))
            red = k % 4 == 0
            g.cylinder(c, c + Vector((0, -.13, 0)), .016, 'leaves', (.45, .10, .04) if red else (.16, .26, .06), 4, .010)
    return g


def land_areca_palm(): return _areca('land_areca_palm', 3307)
def land_areca_pepper_palm(): return _areca('land_areca_pepper_palm', 5129, True)


# ---- paddy country ----------------------------------------------------------

def land_hay_kuna():
    """Vaikkol kuna: rice straw stacked round a pole on a stick platform, the
    lower body bulging, the top drawn in to a weathered grey cap round the pole."""
    rng = random.Random(611); g = Geometry('land_hay_kuna')
    # Platform of sticks and coconut-frond butts keeping the straw off the wet ground.
    for k in range(14):
        a = k * math.tau / 14 + rng.uniform(-.1, .1)
        d = Vector((math.cos(a), 0, math.sin(a)))
        g.cylinder(d * .2 + Vector((0, .08, 0)), d * 1.75 + Vector((0, .05, 0)), .045, 'wood', (.24, .19, .13), 4)
    profile = [(1.55, .10), (1.85, .45), (2.02, 1.0), (2.04, 1.7), (1.92, 2.4), (1.62, 3.05), (1.18, 3.65), (.70, 4.2), (.28, 4.65), (.09, 4.85)]
    def colour(j, i):
        t = j / (len(profile) - 1)
        straw = (.36, .28, .12); grey = (.24, .21, .15)
        w = min(1.0, max(0.0, (t - .45) / .45))
        n = rng.uniform(.9, 1.1)
        c = tuple((straw[k] * (1 - w) + grey[k] * w) * n for k in range(3))
        return c if j > 0 else (.22, .18, .10)
    revolve(g, profile, 'detail', colour, 24, rng, .04, (0, 0, 0))
    # Loose straw hanging at the foot and pulled-out wisps.
    for k in range(26):
        a = rng.uniform(0, math.tau)
        d = Vector((math.cos(a), 0, math.sin(a)))
        y = rng.uniform(.4, 1.6)
        r = 1.85 + .18 * math.sin(min(1.0, y / 1.7) * math.pi * .5)
        base = d * r + Vector((0, y, 0))
        blade(g, base, base + d * rng.uniform(.15, .3) + Vector((0, -rng.uniform(.25, .5), 0)), .09, (.40, .31, .14))
    # The pole through the top, capped with an old clay pot.
    g.cylinder((0, 0, 0), (0, 5.5, 0), .06, 'wood', (.28, .22, .15), 6, .045)
    g.cylinder((0, 5.25, 0), (0, 5.45, 0), .14, 'detail', (.35, .17, .09), 8, .09)
    return g


def land_pump_shed():
    """A Kuttanad padasekharam pump house: a small plastered shed on the bund, a steel
    door, an asbestos-sheet roof, a big rusted outlet pipe over the bund (+Z) into the
    canal, a meter board and the supply pole."""
    rng = random.Random(87); g = Geometry('land_pump_shed')
    W, D, H = 2.6, 2.2, 2.15
    lime = (.62, .61, .55); moss = (.30, .32, .22)
    g.box((0, .15, 0), (W + .5, .3, D + .5), 'masonry', CONCRETE)
    for y0, y1, c in [(.3, .75, moss), (.75, H, lime)]:
        h = y1 - y0
        g.box((0, y0 + h / 2, -D / 2 + .08), (W, h, .16), 'masonry', c)
        g.box((0, y0 + h / 2, D / 2 - .08), (W, h, .16), 'masonry', c)
        g.box((-W / 2 + .08, y0 + h / 2, 0), (.16, h, D - .32), 'masonry', c)
        g.box((W / 2 - .08, y0 + h / 2, 0), (.16, h, D - .32), 'masonry', c)
    # Steel door (front, -Z) and a grilled vent.
    g.box((-.35, 1.05, -D / 2 - .01), (.85, 1.6, .04), 'metal', (.13, .26, .30))
    g.box((.75, 1.65, -D / 2 - .01), (.55, .32, .03), 'detail', DARK)
    for k in range(4): g.box((.55 + k * .13, 1.65, -D / 2 - .03), (.02, .32, .02), 'metal', (.25, .25, .24))
    # Meter board on the side wall.
    g.box((-W / 2 - .03, 1.6, .2), (.04, .5, .4), 'wood', (.30, .22, .14))
    g.box((-W / 2 - .07, 1.62, .2), (.06, .2, .16), 'detail', (.75, .75, .70))
    # Single-pitch asbestos sheet roof, falling to the back, corrugations as ridges.
    y_front, y_back = H + .45, H + .1
    for k in range(9):
        x = -W / 2 - .3 + k * (W + .6) / 9
        w = (W + .6) / 9
        g.mesh([(x, y_front, -D / 2 - .35), (x + w * .5, y_front + .04, -D / 2 - .35), (x + w * .5, y_back + .04, D / 2 + .35), (x, y_back, D / 2 + .35)], [(0, 1, 2, 3)], 'detail', (.46, .46, .43))
        g.mesh([(x + w * .5, y_front + .04, -D / 2 - .35), (x + w, y_front, -D / 2 - .35), (x + w, y_back, D / 2 + .35), (x + w * .5, y_back + .04, D / 2 + .35)], [(0, 1, 2, 3)], 'detail', (.40, .40, .37))
    g.box((0, (y_front + y_back) / 2 - .05, 0), (W + .6, .03, D + .7), 'detail', (.22, .22, .20))
    # Outlet: through the back wall, along the bund and down into the canal, a
    # concrete apron where it falls.
    rust = (.30, .15, .07)
    g.cylinder((.4, .7, D / 2 - .2), (.4, .7, D / 2 + 2.2), .17, 'metal', rust, 10)
    g.cylinder((.4, .7, D / 2 + 2.2), (.4, .2, D / 2 + 3.0), .17, 'metal', rust, 10)
    g.cylinder((.4, .2, D / 2 + 3.0), (.4, -.6, D / 2 + 3.35), .17, 'metal', rust, 10)
    g.box((.4, .55, D / 2 + 1.3), (.5, .3, .3), 'masonry', CONCRETE)
    g.box((.4, -.25, D / 2 + 3.3), (1.2, .5, 1.0), 'masonry', (.40, .40, .36))
    # Water pouring from the pipe mouth.
    g.mesh([(.25, -.55, D / 2 + 3.5), (.55, -.55, D / 2 + 3.5), (.6, -1.1, D / 2 + 3.9), (.2, -1.1, D / 2 + 3.9)], [(0, 1, 2, 3), (3, 2, 1, 0)], 'glass', (.55, .60, .58))
    # Supply pole with its cable to the shed.
    g.box((-W / 2 - 1.1, 3.0, -.6), (.16, 6.0, .16), 'masonry', CONCRETE)
    g.beam((-W / 2 - 1.6, 5.6, -.6), (-W / 2 - .6, 5.6, -.6), .06, 'metal', (.25, .25, .24))
    g.beam((-W / 2 - 1.1, 5.5, -.6), (-W / 2 - .05, 2.3, .1), .012, 'detail', DARK)
    return g


def land_scarecrow():
    """A stake and crossbar, an old shirt and a mundu, a clay pot face (+Z front)."""
    g = Geometry('land_scarecrow')
    g.cylinder((0, 0, 0), (0, 2.0, 0), .03, 'wood', (.30, .24, .16), 5)
    g.beam((-.65, 1.45, 0), (.65, 1.45, 0), .035, 'wood', (.30, .24, .16))
    # Shirt: a faded check shirt hung on the bar, sleeves along it.
    shirt = (.42, .24, .20)
    g.box((0, 1.12, 0), (.48, .62, .16), 'detail', shirt)
    for s in (-1, 1): g.box((s * .42, 1.40, 0), (.42, .14, .14), 'detail', (.38, .22, .18))
    g.box((0, .66, 0), (.42, .34, .12), 'detail', (.70, .68, .60))  # mundu
    # Pot head: whitewashed, a painted face on the +Z side.
    g.cylinder((0, 1.5, 0), (0, 1.62, 0), .07, 'detail', (.35, .18, .10), 8, .13)
    g.cylinder((0, 1.62, 0), (0, 1.86, 0), .13, 'detail', (.80, .78, .72), 8, .09)
    for x in (-.05, .05): g.box((x, 1.76, .118), (.035, .03, .01), 'detail', DARK)
    g.box((0, 1.68, .124), (.08, .018, .01), 'detail', (.50, .08, .05))
    # Straw hair.
    for k in range(7):
        a = k * .9
        blade(g, (0, 1.84, 0), (math.cos(a) * .18, 1.78, math.sin(a) * .18), .05, (.52, .45, .27))
    return g


def land_duck_flock():
    """About forty ducks of a Kuttanad flock, feeding in a loose drift 8 m long:
    mostly brown Chara and Chemballi, some white."""
    rng = random.Random(4006); g = Geometry('land_duck_flock')
    placed = []
    while len(placed) < 40:
        x = rng.uniform(-4.2, 4.2); z = rng.uniform(-1.9, 1.9)
        if (x / 4.2) ** 2 + (z / 1.9) ** 2 > 1.0: continue
        if any((x - px) ** 2 + (z - pz) ** 2 < .35 ** 2 for px, pz in placed): continue
        placed.append((x, z))
    for n, (x, z) in enumerate(placed):
        a = rng.uniform(-.7, .7) + (math.pi if n % 5 == 0 else 0.0)
        white = rng.random() < .22
        body = (.80, .79, .74) if white else ((.36, .27, .17) if n % 2 else (.29, .23, .15))
        head = body if white else ((.12, .16, .10) if n % 3 == 0 else (.26, .21, .14))
        s = rng.uniform(.9, 1.1)
        feeding = rng.random() < .4
        with g.at((x, 0, z), a):
            # Body: a plump ellipsoid along +Z, the tail cocked up behind.
            ellipsoid(g, (0, .15 * s, .02 * s), (.105 * s, .085 * s, .20 * s), 'detail', body, 6, 4)
            g.beam((0, .17 * s, .17 * s), (0, .23 * s, .26 * s), .05 * s, 'detail', body)
            if feeding:
                g.beam((0, .16 * s, -.18 * s), (0, .07 * s, -.30 * s), .06 * s, 'detail', head)
                g.beam((0, .06 * s, -.30 * s), (0, .03 * s, -.37 * s), .04 * s, 'detail', (.62, .45, .14))
            else:
                g.beam((0, .17 * s, -.16 * s), (0, .32 * s, -.21 * s), .055 * s, 'detail', body)
                g.box((0, .34 * s, -.23 * s), (.07 * s, .07 * s, .10 * s), 'detail', head)
                g.box((0, .33 * s, -.31 * s), (.04 * s, .025 * s, .07 * s), 'detail', (.62, .45, .14))
    return g


# ---- backwater ---------------------------------------------------------------

def land_cheena_vala():
    """Cheena vala, a Chinese fishing net: a deck on posts at the bank (+Z), a
    cantilevered spar pivoting on an A-frame, a king post with stays, the net hung
    from four bamboo arms at the spar's water end (-Z), raised, and the stones on
    ropes that balance it at the shore end. Model y 0 = water level."""
    rng = random.Random(9091); g = Geometry('land_cheena_vala')
    teak = (.30, .25, .19); bamboo = (.46, .40, .25); rope = (.30, .26, .18); net = (.11, .10, .09)
    # Deck on posts, half over the water.
    for x in (-1.4, 0, 1.4):
        for z in (-1.6, .4, 2.4):
            g.cylinder((x, -1.2, z), (x, 1.05, z), .08, 'wood', (.24, .20, .15), 6)
    for k in range(11):
        z = -1.8 + k * .43
        g.box((0, 1.1, z), (3.3, .07, .38), 'wood', (.33, .27, .19) if k % 3 else (.27, .22, .16))
    # A-frame pivot.
    pivot = Vector((0, 3.1, 0))
    for x in (-.75, .75):
        g.cylinder((x, 1.1, -.6), (x * .25, 3.1, 0), .07, 'wood', teak, 6)
        g.cylinder((x, 1.1, .6), (x * .25, 3.1, 0), .07, 'wood', teak, 6)
    g.cylinder((-.3, 3.1, 0), (.3, 3.1, 0), .06, 'wood', (.20, .17, .13), 6)
    # The spar: water end up (net raised).
    slope = .34
    back = pivot + Vector((0, -slope * 5.8, 5.8))
    tip = pivot + Vector((0, slope * 12.5, -12.5))
    g.cylinder(back, pivot, .22, 'wood', teak, 8, .24)
    g.cylinder(pivot, tip, .24, 'wood', teak, 8, .12)
    # A second, lighter spar lashed beside the first.
    g.cylinder(back + Vector((.3, .05, 0)), tip + Vector((.12, -.3, 1.5)), .10, 'wood', (.36, .30, .22), 6, .06)
    # King post across the spar at the pivot, with stays to both ends.
    king = pivot + Vector((0, 6.2, 1.9))
    g.cylinder(pivot, king, .09, 'wood', teak, 6, .06)
    for q in [tip, pivot.lerp(tip, .55), back, pivot.lerp(back, .5)]:
        g.beam(king, q, .022, 'detail', rope)
    # Four arms from the tip to the net's corners, the net hung between them.
    corners = []
    for sx, sz in [(-1, -1), (1, -1), (1, 1), (-1, 1)]:
        corner = tip + Vector((sx * 6.2, -4.3, sz * 6.2))
        pts = [tip.lerp(corner, f) + Vector((sx * .0, 1.6 * math.sin(math.pi * f) , 0)) for f in (0, .25, .5, .75, 1.0)]
        curved_branch(g, pts, .10, 'wood', bamboo, .05, 6)
        corners.append(corner)
    def net_point(u, v):
        top = corners[0].lerp(corners[1], u); bottom = corners[3].lerp(corners[2], u)
        p = top.lerp(bottom, v)
        sag = 3.0 * (1 - (2 * u - 1) ** 2) * (1 - (2 * v - 1) ** 2)
        return p - Vector((0, sag, 0))
    lines = 11; seg = 8
    for k in range(lines):
        f = k / (lines - 1)
        edge = k in (0, lines - 1)
        for j in range(seg):
            a, b = j / seg, (j + 1) / seg
            g.beam(net_point(f, a), net_point(f, b), .05 if edge else .028, 'detail', rope if edge else net)
            g.beam(net_point(a, f), net_point(b, f), .05 if edge else .028, 'detail', rope if edge else net)
    # Ropes from the tip to the corners (the arms are lashed and braced).
    for corner in corners: g.beam(tip + Vector((0, .2, 0)), corner, .02, 'detail', rope)
    # Counterweights: granite stones on ropes from the shore end of the spar.
    for k in range(7):
        t = .25 + k * .11
        top = pivot.lerp(back, t)
        drop = rng.uniform(.6, 1.4)
        stone = top - Vector((0, drop, 0))
        g.beam(top, stone + Vector((0, .2, 0)), .02, 'detail', rope)
        rock(g, stone, rng.uniform(.18, .27), (.39, .38, .35), rng)
    # Haul rope from the spar to a cleat on the deck, a lamp post at the deck's edge.
    g.beam(pivot.lerp(back, .9), (1.2, 1.15, 2.2), .02, 'detail', rope)
    g.cylinder((1.5, 1.1, -1.7), (1.5, 2.9, -1.7), .04, 'wood', (.25, .21, .15), 5)
    g.box((1.5, 2.85, -1.85), (.12, .18, .12), 'metal', (.20, .20, .18))
    return g


def land_kettuvallam():
    """A kettuvallam rice barge, 18 m: a deep curving hull of dark jack-wood planks
    with coir-stitched seams, high ends, the arched roof of woven palm mats on bamboo
    hoops over the middle two thirds, a punting pole on the roof. Along Z; y 0 = water."""
    rng = random.Random(1801); g = Geometry('land_kettuvallam')
    L, B = 18.0, 3.1
    n = 18
    hull = (.13, .09, .06); seam = (.36, .29, .18)
    def section(t, inside=False):
        z = (t - .5) * L
        e = abs(t - .5) * 2
        half = max(.06, B * .5 * (1 - e ** 2.4) ** .7)
        sheer = .95 + 1.25 * e ** 3.0
        keel = -.55 + .9 * e ** 2.6
        if inside:
            half = max(.03, half - .07)
            return [(-half, sheer, z), (-half * .75, keel + .2, z), (half * .75, keel + .2, z), (half, sheer, z)]
        return [(-half, sheer, z), (-half * .75, keel, z), (half * .75, keel, z), (half, sheer, z)]
    for i in range(n):
        a = section(i / n); b = section((i + 1) / n)
        ai = section(i / n, True); bi = section((i + 1) / n, True)
        for k in range(3):
            q = [a[k], b[k], b[k + 1], a[k + 1]]
            mid = sum((Vector(p) for p in q), Vector((0, 0, 0))) / 4
            out = Vector((mid.x, mid.y - .6, 0))
            face(g, q, 'wood', hull if (i + k) % 3 else (.15, .10, .07), out)
            qi = [ai[k], bi[k], bi[k + 1], ai[k + 1]]
            face(g, qi, 'wood', (.22, .15, .09), -out)
        for k in (0, 3):
            g.beam(a[k], b[k], .09, 'wood', (.10, .07, .05))
            # Coir stitching: a pale seam line along each side, below the gunwale.
            pa = Vector(a[k]).lerp(Vector(a[1 if k == 0 else 2]), .4); pb = Vector(b[k]).lerp(Vector(b[1 if k == 0 else 2]), .4)
            out = Vector((-.012 if k == 0 else .012, 0, 0))
            g.beam(pa + out * 3, pb + out * 3, .03, 'detail', seam)
    # Decks at both ends.
    for z0, z1 in [(-L / 2 + 1.2, -6.4), (6.4, L / 2 - 1.2)]:
        w = B * .5 * .78
        g.box((0, 1.0, (z0 + z1) / 2), (w * 2, .06, abs(z1 - z0)), 'wood', (.30, .22, .14))
    # Arched roof: woven mat on hoops from z -6 to 6.
    mat = (.45, .35, .19); mat_dark = (.36, .28, .15)
    bays = 12; arc = 10
    def roof(z, j):
        a = math.pi * j / arc
        return Vector((-math.cos(a) * (B * .5 + .05), 1.05 + math.sin(a) * 1.65, z))
    for bay in range(bays):
        z0 = -6 + bay * 1.0; z1 = z0 + 1.0
        for j in range(arc):
            q = [roof(z0, j), roof(z0, j + 1), roof(z1, j + 1), roof(z1, j)]
            mid = sum(q, Vector((0, 0, 0))) / 4
            c = mat if (bay + j) % 2 else mat_dark
            c = tuple(v * rng.uniform(.92, 1.06) for v in c)
            face(g, q, 'detail', c, Vector((mid.x, mid.y - 1.05, 0)))
            face(g, q, 'detail', (.16, .12, .07), Vector((-mid.x, -(mid.y - 1.05), 0)))
        for j in range(arc):
            g.beam(roof(z0, j) + Vector((0, .02, 0)), roof(z0, j + 1) + Vector((0, .02, 0)), .06, 'wood', (.28, .22, .12))
    # Punting pole on the roof, a coil of rope and a plank at the bow.
    g.cylinder((.3, 2.75, -7.5), (-.2, 2.74, 7.0), .035, 'wood', (.44, .38, .22), 5)
    g.cylinder((0, 1.04, 7.4), (0, 1.16, 7.4), .3, 'detail', (.38, .31, .19), 8, .2)
    return g


def land_hyacinth_mat():
    """A floating mat of water hyacinth about 6 by 3.5 m: a dense carpet of glossy,
    rounded, light-green leaves on swollen stalks, a few spikes of mauve flowers, a dark
    water-logged edge. y 0 = water."""
    rng = random.Random(77); g = Geometry('land_hyacinth_mat')
    def radius_at(a):
        return 1.0 + .2 * math.sin(a * 3 + 1.3) + .1 * math.sin(a * 5) 
    ring = []
    for i in range(22):
        a = i * math.tau / 22
        r = radius_at(a) + rng.uniform(-.05, .05)
        ring.append(Vector((math.cos(a) * 3.0 * r, .05, math.sin(a) * 1.75 * r)))
    centre = Vector((0, .08, 0))
    for i in range(len(ring)):
        face(g, [centre, ring[i], ring[(i + 1) % len(ring)]], 'detail', (.06, .11, .03), Vector((0, 1, 0)))
    def inside(x, z):
        a = math.atan2(z / 1.75, x / 3.0)
        return (x / 3.0) ** 2 + (z / 1.75) ** 2 < (radius_at(a) * .95) ** 2
    def round_leaf(base, d, length, width, colour):
        """A rounded leaf blade: a six-sided disc on its stalk, two-sided."""
        side = d.cross(Vector((0, 1, 0)))
        if side.length < 1e-4: side = Vector((1, 0, 0))
        side.normalize()
        up = side.cross(d).normalized()
        lift = up * width * .06
        pts = [base + d * length * .2,
               base + d * length * .45 + side * width * .5 + lift, base + d * length * .8 + side * width * .4 + lift,
               base + d * length,
               base + d * length * .8 - side * width * .4 + lift, base + d * length * .45 - side * width * .5 + lift]
        g.mesh(pts, [tuple(range(len(pts)))], 'detail', colour)
        g.mesh(list(reversed(pts)), [tuple(range(len(pts)))], 'detail', tuple(v * .8 for v in colour))
    rosettes = 0
    while rosettes < 56:
        x = rng.uniform(-3.4, 3.4); z = rng.uniform(-2.1, 2.1)
        if not inside(x, z): continue
        rosettes += 1
        base = Vector((x, .06, z))
        for k in range(3):
            a = k * math.tau / 3 + rng.uniform(-.5, .5)
            d = Vector((math.cos(a), rng.uniform(.5, 1.1), math.sin(a))).normalized()
            tone = rng.uniform(.85, 1.2)
            round_leaf(base, d, rng.uniform(.40, .52), rng.uniform(.32, .42), (.19 * tone, .34 * tone, .07 * tone))
    for k in range(8):
        while True:
            x = rng.uniform(-2.8, 2.8); z = rng.uniform(-1.6, 1.6)
            if inside(x, z): break
        base = Vector((x, .06, z)); top = base + Vector((rng.uniform(-.03, .03), rng.uniform(.34, .44), rng.uniform(-.03, .03)))
        g.beam(base, top, .02, 'detail', (.16, .27, .07))
        for f in range(3):
            p = base.lerp(top, .55 + f * .17)
            a = f * 2.2
            blade(g, p, p + Vector((math.cos(a) * .08, .02, math.sin(a) * .08)), .08, (.58, .50, .78) if f % 2 else (.52, .44, .74))
    return g


# ---- midland ---------------------------------------------------------------------

def land_laterite_stack():
    """Cut laterite building blocks (about 39 x 23 x 23 cm) stacked by a house plot:
    one full stack, a part-used one, a few loose blocks."""
    rng = random.Random(9302); g = Geometry('land_laterite_stack')
    L, H, W = .39, .22, .23
    def block(x, y, z, along_x=True):
        tone = rng.uniform(.85, 1.12)
        base = (.56 * tone, .29 * tone, .16 * tone)
        if rng.random() < .15: base = (.40 * tone, .22 * tone, .14 * tone)
        size = (L, H, W) if along_x else (W, H, L)
        g.box((x + rng.uniform(-.01, .01), y + H / 2, z + rng.uniform(-.01, .01)), size, 'detail', base)
    # Full stack: 7 blocks long, 3 deep, 5 courses crossing.
    for c in range(5):
        if c % 2 == 0:
            for i in range(7):
                for j in range(3): block(-1.6 + i * (L + .015) + L / 2, c * (H + .005), -.4 + j * (W + .02), True)
        else:
            for i in range(11):
                for j in range(2): block(-1.6 + i * (W + .02) + W / 2, c * (H + .005), -.515 + L / 2 + j * (L + .02), False)
    # A part-used stack beside it.
    for c in range(3):
        count = 5 if c < 2 else 3
        for i in range(count):
            for j in range(2): block(1.75 + i * (L + .015), c * (H + .005), .2 + j * (W + .02), True)
    # Loose blocks and a broken one lying on the ground.
    for k in range(4):
        with g.at((rng.uniform(-1.6, 2.6), 0, rng.uniform(.9, 1.4)), rng.uniform(0, math.pi)):
            block(0, 0, 0, True)
    return g


def land_rubber_smokehouse():
    """A smallholder's rubber smoke shed (unplastered laterite, smoke-blackened tiles)
    with a sheet roller and latex sheets drying on bamboo rods in front (-Z)."""
    rng = random.Random(2610); g = Geometry('land_rubber_smokehouse')
    W, D, H = 3.6, 3.0, 2.3
    later = (.50, .27, .16); soot = (.20, .15, .12)
    for y0, y1, c in [(0, 1.5, later), (1.5, H, (.33, .21, .15))]:
        h = y1 - y0
        g.box((0, y0 + h / 2, -D / 2 + .1), (W, h, .2), 'detail', c)
        g.box((0, y0 + h / 2, D / 2 - .1), (W, h, .2), 'detail', c)
        g.box((-W / 2 + .1, y0 + h / 2, 0), (.2, h, D - .4), 'detail', c)
        g.box((W / 2 - .1, y0 + h / 2, 0), (.2, h, D - .4), 'detail', c)
    # Block courses: thin dark joints on the front face.
    for k in range(1, 9):
        g.box((0, k * .25, -D / 2 - .002), (W, .012, .01), 'detail', (.30, .17, .10))
    g.box((.9, .95, -D / 2 - .01), (.8, 1.8, .04), 'wood', (.22, .15, .09))
    # Gabled tiled roof along X, blackened by smoke, gaps at the ridge for the smoke.
    rise = 1.0; over = .45
    for s in (-1, 1):
        q = [(-W / 2 - over, H, s * (D / 2 + over)), (W / 2 + over, H, s * (D / 2 + over)), (W / 2 + over, H + rise, s * .12), (-W / 2 - over, H + rise, s * .12)]
        mid = Vector((0, H + rise / 2, s * D / 4))
        face(g, q, 'roof', (.30, .17, .11), Vector((0, 1, s)))
        face(g, q, 'wood', soot, Vector((0, -1, -s)))
    for x in (-W / 2, W / 2):
        face(g, [(x, H, -D / 2), (x, H, D / 2), (x, H + rise - .1, 0)], 'detail', (.33, .21, .15), Vector((x, 0, 0)))
    g.box((0, H + rise + .08, 0), (W + 2 * over, .09, .14), 'roof', (.22, .13, .09))
    # Drying rods on posts in front, sheets hanging: fresh cream, amber, smoked brown.
    for x in (-1.9, 1.9):
        g.cylinder((x, 0, -D / 2 - 1.6), (x, 2.1, -D / 2 - 1.6), .04, 'wood', (.40, .34, .20), 5)
    for row, z in enumerate((-D / 2 - 1.45, -D / 2 - 1.75)):
        g.beam((-1.95, 2.0 - row * .05, z), (1.95, 2.0 - row * .05, z), .035, 'wood', (.44, .38, .22))
        for k in range(8):
            x = -1.7 + k * .48 + rng.uniform(-.03, .03)
            kind = rng.random()
            colour = (.80, .76, .62) if kind < .4 else ((.58, .38, .13) if kind < .75 else (.34, .20, .08))
            top = 1.98 - row * .05
            g.box((x, top - .45, z), (.42, .9, .012), 'detail', colour)
            # Ribbed texture of the roller: a few horizontal lines.
            for r in range(3):
                g.box((x, top - .2 - r * .25, z - .008), (.40, .015, .004), 'detail', tuple(v * .85 for v in colour))
    # Hand sheeting roller on its stand, a tray beside it.
    g.box((-2.6, .45, -.6), (.5, .9, .5), 'wood', (.30, .23, .15))
    for y in (.95, 1.08):
        g.cylinder((-2.85, y, -.6), (-2.35, y, -.6), .06, 'metal', (.22, .22, .21), 8)
    g.beam((-2.3, 1.02, -.6), (-2.1, 1.25, -.6), .03, 'metal', (.22, .22, .21))
    g.box((-2.6, .1, -1.4), (.7, .2, .5), 'metal', (.55, .56, .55))
    return g


TREES = [land_rubber_tree, land_areca_palm, land_areca_pepper_palm]
PROPS = [land_hay_kuna, land_pump_shed, land_scarecrow, land_duck_flock, land_cheena_vala,
         land_kettuvallam, land_hyacinth_mat, land_laterite_stack, land_rubber_smokehouse]
FACTORIES = TREES + PROPS
