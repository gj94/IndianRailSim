"""Original dry-country and forest plants for the new lines (docs/regional-scenery.md).

BACKGROUND Blender only. Metre-scale Godot coordinates (X, Y up, Z), vertex-coloured
'bark' and 'leaves' surfaces like scenery_vegetation.py, no textures. Each is
kept to a few thousand triangles: forests need thousands of them, and beyond
about 70 m they are eight-view billboards (bake_scenery_impostors.py).

  palmyra_palm  Borassus flabellifer: tall straight dark trunk, round crown of
                stiff fan leaves, a skirt of dry leaves (Tamil Nadu and the Palakkad plain)
  neem_tree     a dense rounded dry-country shade tree (neem, tamarind)
  thorn_scrub   Prosopis juliflora / Acacia: multi-stemmed, open, feathery
  teak_tree     tall straight trunk, high small crown of very large leaves
  bamboo_clump  a clump of arching culms with leaf sprays

Build:  blender --background --factory-startup --python tools/blender/build_regional_flora.py
"""
import math, random
from mathutils import Vector
from build_scenery import Geometry
from scenery_vegetation import leaf, curved_branch


def _fan(g, centre, direction, radius, colour, rng, segments=11):
    """A palmyra fan leaf: a stiff, pleated blade spreading on from its stalk's end
    (about 200 degrees of a circle round the stalk's direction), slightly cupped."""
    d = direction.normalized()
    up = Vector((0, 1, 0))
    side = d.cross(up)
    if side.length < .01: side = Vector((1, 0, 0))
    side.normalize()
    side = side * math.cos(rng.uniform(-.5, .5)) + d.cross(side).normalized() * math.sin(rng.uniform(-.5, .5))
    cup = d.cross(side).normalized()
    verts = [centre]
    span = math.radians(rng.uniform(190, 230))
    for i in range(segments + 1):
        a = -span / 2 + span * i / segments
        dirv = side * math.sin(a) + d * math.cos(a)
        r = radius * (1.0 if i % 2 == 0 else .92)
        # Pleats: alternate ribs stand out of the blade; the blade cups a little.
        lift = cup * (radius * ((.09 if i % 2 else -.03) + .18 * abs(math.sin(a))))
        droop = Vector((0, -radius * .12 * (1 - math.cos(a)), 0))
        verts.append(centre + dirv * r + lift + droop)
    faces = [(0, i, i + 1) for i in range(1, segments + 1)]
    g.mesh(verts, faces, 'leaves', colour)


def palmyra_palm():
    rng = random.Random(4417); g = Geometry('palmyra_palm')
    height = 15.5
    lean = Vector((rng.uniform(-.25, .25), 0, rng.uniform(-.25, .25)))
    trunk = []
    for i in range(14):
        t = i / 13
        trunk.append(lean * t + Vector((0, height * t, 0)))
    # Dark, nearly straight trunk: swollen foot, a slight mid swelling.
    for i in range(len(trunk) - 1):
        t = i / (len(trunk) - 1)
        r = .36 - .12 * t + .05 * math.sin(t * math.pi * 1.1) + (.12 * (1 - t / .08) if t < .08 else 0)
        r2 = .36 - .12 * (t + 1 / 13) + .05 * math.sin((t + 1 / 13) * math.pi * 1.1)
        g.cylinder(trunk[i], trunk[i + 1], r, 'bark', (.085, .075, .062), 9, r2)
    crown = trunk[-1]
    # Old leaf bases on the top of the trunk.
    g.cylinder(crown - Vector((0, 1.6, 0)), crown + Vector((0, .3, 0)), .34, 'bark', (.13, .10, .065), 8, .30)
    leaves = 42
    for k in range(leaves):
        theta = k * 2.399963 + rng.uniform(-.1, .1)
        level = k / leaves
        # Upper leaves stand up, lower ones spread and droop: a round head, closed
        # underneath by the oldest green leaves hanging out and down.
        elevation = math.radians(84 - 118 * level + rng.uniform(-9, 9))
        direction = Vector((math.cos(theta) * math.cos(elevation), math.sin(elevation), math.sin(theta) * math.cos(elevation)))
        stalk = rng.uniform(1.6, 2.4)
        base = crown + Vector((0, rng.uniform(-.25, .3), 0))
        end = base + direction * stalk
        g.cylinder(base, end, .045, 'bark', (.10, .09, .05), 4, .03)
        dead = level > .93
        colour = (.10, .075, .04) if dead else (rng.uniform(.06, .085), rng.uniform(.105, .14), rng.uniform(.045, .065))
        _fan(g, end, direction if not dead else Vector((direction.x, -1.2, direction.z)), rng.uniform(1.25, 1.6), colour, rng)
    # The skirt: dead leaves hanging close below the head, grey-brown, folded down.
    for k in range(9):
        theta = k * math.tau / 9 + rng.uniform(-.25, .25)
        base = crown + Vector((math.cos(theta) * .3, -.35, math.sin(theta) * .3))
        end = base + Vector((math.cos(theta) * .35, -rng.uniform(.9, 1.4), math.sin(theta) * .35))
        g.cylinder(base, end, .04, 'bark', (.12, .095, .06), 4, .03)
        _fan(g, end, Vector((math.cos(theta) * .2, -1, math.sin(theta) * .2)), rng.uniform(.7, .95), (.11, .085, .05), rng, 7)
    return g


def _cluster(g, centre, size, colour, rng, count=6, length=(.35, .6)):
    """A spray of small leaves round a point (a few cards in different directions)."""
    for i in range(count):
        theta = rng.uniform(0, math.tau)
        phi = rng.uniform(-.5, 1.0)
        d = Vector((math.cos(theta) * math.cos(phi), math.sin(phi), math.sin(theta) * math.cos(phi)))
        base = centre + Vector((rng.uniform(-size, size), rng.uniform(-size * .6, size * .6), rng.uniform(-size, size)))
        tip = base + d * rng.uniform(*length)
        leaf(g, base, tip, rng.uniform(.22, .34), colour, rng.uniform(-1, 1))


def neem_tree():
    """Neem or tamarind: a short stout trunk and a dense, rounded dark crown, 9-11 m."""
    rng = random.Random(5521); g = Geometry('neem_tree')
    fork = Vector((.1, 1.9, -.05))
    curved_branch(g, [Vector((0, 0, 0)), Vector((.05, 1.0, 0)), fork], .32, 'bark', (.16, .14, .11), .24, 9)
    crown_c = Vector((0, 5.5, 0))
    for major in range(6):
        a = major * math.tau / 6 + rng.uniform(-.3, .3)
        out = Vector((math.cos(a), 0, math.sin(a)))
        end = fork + out * rng.uniform(2.0, 3.0) + Vector((0, rng.uniform(2.4, 4.0), 0))
        mid = fork.lerp(end, .5) + Vector((0, -.2, 0))
        curved_branch(g, [fork, mid, end], .17, 'bark', (.17, .15, .11), .06, 7)
    for i in range(285):
        # Points through a rounded crown 9 m across and 6 m deep that comes down to
        # about 2.7 m: neem and tamarind are domes of dense leaf, not umbrellas.
        theta = rng.uniform(0, math.tau); u = rng.uniform(-.92, 1)
        r = math.sqrt(max(0, 1 - u * u)) * rng.uniform(.7, 1.0)
        p = crown_c + Vector((math.cos(theta) * r * 4.5, u * (2.9 if u < 0 else 3.0), math.sin(theta) * r * 4.5))
        tone = rng.uniform(.85, 1.15)
        _cluster(g, p, .5, (.032 * tone, .078 * tone, .019 * tone), rng, 5, (.65, 1.0))
    return g


def thorn_scrub():
    """Prosopis juliflora / Acacia scrub: several crooked stems, an open flat-topped
    crown of fine pale foliage, 3-4.5 m; you see through it."""
    rng = random.Random(6133); g = Geometry('thorn_scrub')
    for stem in range(7):
        a = stem * math.tau / 7 + rng.uniform(-.3, .3)
        out = Vector((math.cos(a), 0, math.sin(a)))
        base = out * rng.uniform(.05, .3)
        knee = base + out * rng.uniform(.4, .9) + Vector((0, rng.uniform(1.0, 1.6), 0))
        top = knee + out * rng.uniform(.6, 1.4) + Vector((rng.uniform(-.3, .3), rng.uniform(1.0, 2.2), rng.uniform(-.3, .3)))
        curved_branch(g, [base, knee, top], .075, 'bark', (.10, .085, .06), .02, 5)
        for twig in range(5):
            start = knee.lerp(top, rng.uniform(.3, 1.0))
            d = Vector((rng.uniform(-1, 1), rng.uniform(-.1, .5), rng.uniform(-1, 1))).normalized()
            end = start + d * rng.uniform(.6, 1.3)
            g.cylinder(start, end, .02, 'bark', (.11, .09, .06), 3, .006)
            for k in range(3):
                p = start.lerp(end, .4 + k * .3)
                _cluster(g, p, .3, (.07, .10, .03), rng, 5, (.3, .5))
    return g


def teak_tree():
    """Teak: a tall straight trunk, branching high, a narrow crown of very large leaves; 16-18 m."""
    rng = random.Random(7741); g = Geometry('teak_tree')
    height = 11.0
    trunk = [Vector((math.sin(t * 2.1) * .12, height * t, math.sin(t * 2.7) * .1)) for t in [i / 6 for i in range(7)]]
    curved_branch(g, trunk, .27, 'bark', (.20, .18, .15), .13, 8)
    top = trunk[-1]
    for major in range(9):
        a = major * 2.399 + rng.uniform(-.3, .3)
        out = Vector((math.cos(a), 0, math.sin(a)))
        start = trunk[4].lerp(top, rng.uniform(0, 1))
        end = start + out * rng.uniform(1.6, 2.8) + Vector((0, rng.uniform(2.0, 4.6), 0))
        curved_branch(g, [start, start.lerp(end, .5) + Vector((0, .3, 0)), end], .10, 'bark', (.21, .19, .15), .03, 5)
        for k in range(14):
            p = start.lerp(end, rng.uniform(.25, 1.0)) + Vector((rng.uniform(-.7, .7), rng.uniform(-.5, .7), rng.uniform(-.7, .7)))
            for n in range(4):
                theta = rng.uniform(0, math.tau)
                d = Vector((math.cos(theta), rng.uniform(-.6, .3), math.sin(theta))).normalized()
                tone = rng.uniform(.85, 1.15)
                dry = rng.random() < .12
                colour = (.15, .10, .035) if dry else (.050 * tone, .095 * tone, .022 * tone)
                leaf(g, p, p + d * rng.uniform(.8, 1.1), rng.uniform(.55, .7), colour, rng.uniform(-.8, .8))
    return g


def bamboo_clump():
    """A clump of thorny bamboo (Bambusa bambos): about 24 culms, 11-14 m, arching out."""
    rng = random.Random(8857); g = Geometry('bamboo_clump')
    for culm in range(24):
        a = rng.uniform(0, math.tau)
        out = Vector((math.cos(a), 0, math.sin(a)))
        base = out * rng.uniform(.1, 1.1)
        length = rng.uniform(10.5, 14.0)
        arch = rng.uniform(.25, .55) * (1 if rng.random() > .15 else .1)
        pts = []
        for i in range(8):
            t = i / 7
            pts.append(base + out * length * arch * t * t + Vector((0, length * t * (1 - .25 * arch * t), 0)))
        curved_branch(g, pts, .055, 'bark', (.19, .19, .07), .02, 4)
        for i in range(3, 8):
            p = pts[i - 1].lerp(pts[min(i, 7)], .5)
            for s in [-1, 1]:
                d = (out * .6 + Vector((-out.z, 0, out.x)) * s * .8 + Vector((0, -.25, 0))).normalized()
                tip = p + d * rng.uniform(.9, 1.5)
                g.cylinder(p, tip, .012, 'bark', (.15, .17, .06), 3, .004)
                for k in range(5):
                    q = p.lerp(tip, .2 + k * .2)
                    leaf(g, q, q + Vector((d.x * .3, -.45, d.z * .3)) + Vector((rng.uniform(-.25, .25), 0, rng.uniform(-.25, .25))),
                        .13, (.055, .10, .025), rng.uniform(-1, 1))
    return g


FACTORIES = [palmyra_palm, neem_tree, thorn_scrub, teak_tree, bamboo_clump]
