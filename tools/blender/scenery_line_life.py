"""Animals and loose props for the life beside the line (game/line_life.gd, docs/line-life.md).

Original geometry: each animal is a few chains of metaballs along its bones (body, neck and
head, tail, four legs), meshed, reduced and joined with a few plain parts (horns, ears, a
comb). No textures. The game's shader (game/shaders/line_life_animal.gdshader) moves the
parts, so every vertex says which part it belongs to and how far along it:

  vertex colour  RGB the baked light-neutral colour, A how much of the coat colour it takes
                 (1 coat, 0 fixed: hooves, horns, muzzle, eyes, comb)
  UV.x           the part: (code + .5) / 8 with 0 body, 1 neck and head, 2 tail, 3 leg front
                 left, 4 front right, 5 hind left, 6 hind right
  UV.y           how far the vertex follows that part's joint (0 at the joint .. 1 beyond it)

Animals face Blender +Y (Godot -Z), feet on the ground at the origin. Joints, sizes and
triangle counts go to assets/models/line_life/line_life.json and, for the game, to
game/line_life_models.gd.

  blender --background --factory-startup --python tools/blender/scenery_line_life.py [-- --only=cow,goat]
"""
import bpy, bmesh, json, math, sys
from pathlib import Path
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'assets' / 'models' / 'line_life'
BODY, HEAD, TAIL, FL, FR, HL, HR = range(7)


def V(x, y, z):
    return Vector((x, y, z))


# ---------------------------------------------------------------------------- metaballs

def ball_mesh(chains, resolution, k):
    """chains: [[(point, radius), ...], ...] -> a mesh whose limbs have about those radii."""
    mb = bpy.data.metaballs.new('ll_mb')
    mb.resolution = resolution
    mb.render_resolution = resolution
    mb.threshold = 0.6
    ob = bpy.data.objects.new('ll_mb', mb)
    bpy.context.scene.collection.objects.link(ob)
    for chain in chains:
        for (a, ra), (b, rb) in zip(chain[:-1], chain[1:]):
            n = max(1, math.ceil((b - a).length / (0.45 * min(ra, rb))))
            for i in range(n + 1):
                t = i / n
                el = mb.elements.new(type='BALL')
                el.co = a.lerp(b, t)
                el.radius = (ra + (rb - ra) * t) * k
                el.stiffness = 2.0
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bpy.data.metaballs.remove(mb)
    return me


def calibrate():
    """The factor from a limb's wanted radius to its metaballs' radius (measured on a rod)."""
    k = 1.6
    for _ in range(3):
        me = ball_mesh([[(V(0, -.5, 0), .1), (V(0, .5, 0), .1)]], .02, k)
        radii = [math.hypot(v.co.x, v.co.z) for v in me.vertices if abs(v.co.y) < .2]
        got = sum(radii) / max(1, len(radii))
        bpy.data.meshes.remove(me)
        k *= .1 / got
    return k


def reduce(me, triangles):
    ob = bpy.data.objects.new('ll_tmp', me)
    bpy.context.scene.collection.objects.link(ob)
    have = sum(len(p.vertices) - 2 for p in me.polygons)
    mod = ob.modifiers.new('d', 'DECIMATE')
    mod.ratio = min(1.0, triangles / max(1, have))
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return out


# ---------------------------------------------------------------------------- plain parts

def cone(bm, a, b, ra, rb, sides=6):
    """A tapered rod from a to b; returns its vertices."""
    axis = (b - a).normalized()
    side = axis.cross(V(0, 0, 1) if abs(axis.z) < .9 else V(1, 0, 0)).normalized()
    other = axis.cross(side)
    ring_a, ring_b = [], []
    for i in range(sides):
        ang = 2 * math.pi * i / sides
        out = side * math.cos(ang) + other * math.sin(ang)
        ring_a.append(bm.verts.new(a + out * ra))
        ring_b.append(bm.verts.new(b + out * rb))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((ring_a[i], ring_a[j], ring_b[j], ring_b[i]))
    bm.faces.new(ring_b)
    bm.faces.new(list(reversed(ring_a)))
    return ring_a + ring_b


def blob(bm, centre, size, turn=None, rings=4, sides=6):
    """A squashed ball (an ear, an eye, a comb)."""
    made = bmesh.ops.create_uvsphere(bm, u_segments=sides, v_segments=rings, radius=1.0)['verts']
    m = Matrix.Translation(centre) @ (turn or Matrix.Identity(4)) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    for v in made:
        v.co = m @ v.co
    return made


# ---------------------------------------------------------------------------- an animal

def build(name, spec, k):
    chains = spec['chains']
    me = ball_mesh([c['points'] for c in chains], spec.get('resolution', .03), k)
    me = reduce(me, spec['triangles'])
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    bm.verts.ensure_lookup_table()
    col = bm.loops.layers.float_color.new('Col')
    uv = bm.loops.layers.uv.new('UVMap')
    tags = {}

    def nearest(p):
        best = (1e9, 0, 0.0)
        for index, c in enumerate(chains):
            pts = c['points']
            total = sum((pts[i + 1][0] - pts[i][0]).length for i in range(len(pts) - 1))
            run = 0.0
            for (a, ra), (b, rb) in zip(pts[:-1], pts[1:]):
                ab = b - a
                t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
                d = (p - (a + ab * t)).length - (ra + (rb - ra) * t)
                if d < best[0]:
                    best = (d, index, (run + ab.length * t) / max(total, 1e-6))
                run += ab.length
        return best

    coat = spec.get('coat', (.8, .8, .8))
    for v in bm.verts:
        _, index, along = nearest(v.co)
        c = chains[index]
        part = c['part']
        ramp = c.get('ramp', (0.0, 1.0))
        weight = 0.0 if part == BODY else max(0.0, min(1.0, (along - ramp[0]) / max(ramp[1] - ramp[0], 1e-6)))
        colour = list(coat) + [1.0]
        # Lighter underneath, a little darker along the back.
        shade = 1.0 + .1 * max(-1.0, min(1.0, (spec['belly'] - v.co.z) / .25)) if 'belly' in spec else 1.0
        colour[:3] = [min(1.0, x * shade) for x in colour[:3]]
        for rule in spec.get('paint', []):
            if rule['part'] == part and rule['from'] <= along <= rule.get('to', 1.0) and v.co.z <= rule.get('below', 1e9):
                colour = list(rule['colour']) + [rule.get('coat', 0.0)]
        tags[v] = (part, weight, colour)
    for extra in spec.get('extras', []):
        if extra['shape'] == 'cone':
            made = cone(bm, extra['a'], extra['b'], extra['ra'], extra['rb'], extra.get('sides', 5))
        else:
            made = blob(bm, extra['at'], extra['size'], extra.get('turn'))
        for v in made:
            tags[v] = (extra.get('part', HEAD), extra.get('weight', 1.0), list(extra['colour']) + [extra.get('coat', 0.0)])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
        for loop in f.loops:
            part, weight, colour = tags[loop.vert]
            loop[col] = colour
            # (The glTF exporter turns V over: the game reads the weight as written here.)
            loop[uv].uv = ((part + .5) / 8.0, 1.0 - weight)
    out = bpy.data.meshes.new(name)
    bm.to_mesh(out)
    bm.free()
    ob = bpy.data.objects.new(name, out)
    bpy.context.scene.collection.objects.link(ob)
    lo = [min(v.co[i] for v in out.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in out.vertices) for i in range(3)]
    info = {'triangles': len(out.polygons), 'godot_min': [lo[0], lo[2], -hi[1]], 'godot_max': [hi[0], hi[2], -lo[1]]}
    for key, p in spec['pivots'].items():
        info[key] = [p.x, p.z, -p.y]
    for key in ('graze', 'stride', 'speed', 'coats', 'patchy'):
        if key in spec:
            info[key] = spec[key]
    return ob, info


def quadruped(length, height, girth, neck, head, leg_r, tail_len, tail_up=False, hump=0.0, droop=0.0, snout=1.0, chest=1.0, tail_r=None):
    """Chains of a four-legged animal `height` at the shoulder, `length` from chest to rump."""
    front = length * .5
    back = -length * .5
    half = girth * .5
    top = height * .97
    mid = top - half
    belly = mid - half
    shoulder = V(0, front * .82, mid + girth * .06)
    rump = V(0, back * .88, mid + girth * .02)
    body = [(rump, half * .92), (V(0, 0, mid - girth * .03), half * 1.04), (shoulder, half * chest)]
    if hump > 0:
        body.append((V(0, front * .78, top + hump * .4), hump))
    neck_base = V(0, front * .95, mid + girth * .22)
    poll = neck_base + V(0, neck * .72, neck * .62 - droop)
    muzzle = poll + V(0, head * .86, -head * .5)
    neck_chain = [(neck_base, half * .5), (neck_base.lerp(poll, .55), half * .36), (poll, head * .3), (poll + V(0, head * .45, -head * .2), head * .3 * snout), (muzzle, head * .2 * snout)]
    tail_root = V(0, back * 1.02, mid + girth * .36)
    if tail_up:
        tail = [(tail_root, tail_r or leg_r * .5), (tail_root + V(0, -tail_len * .35, tail_len * .8), (tail_r or leg_r * .5) * .8)]
    else:
        tail = [(tail_root, tail_r or leg_r * .45), (tail_root + V(0, -tail_len * .16, -tail_len * .55), (tail_r or leg_r * .4) * .8), (tail_root + V(0, -tail_len * .14, -tail_len), (tail_r or leg_r * .5) * 1.1)]
    legs = []
    for side, parts in ((-1, (FL, HL)), (1, (FR, HR))):
        x = side * half * .62
        knee = height * .33
        legs.append({'part': parts[0], 'ramp': (0.0, .16), 'points': [(V(x, front * .78, mid - girth * .1), leg_r * 1.9), (V(x, front * .8, knee), leg_r * 1.02), (V(x, front * .8, leg_r * 1.05), leg_r)]})
        legs.append({'part': parts[1], 'ramp': (0.0, .16), 'points': [(V(x, back * .8, mid - girth * .06), leg_r * 2.3), (V(x, back * .98, knee * 1.12), leg_r * 1.05), (V(x, back * .9, leg_r * 1.05), leg_r)]})
    chains = [{'part': BODY, 'points': body}, {'part': HEAD, 'ramp': (0.0, .55), 'points': neck_chain}, {'part': TAIL, 'ramp': (0.0, .8), 'points': tail}] + legs
    pivots = {'neck': neck_base, 'tail': tail_root, 'front': V(0, front * .79, mid - girth * .1), 'hind': V(0, back * .82, mid - girth * .06), 'poll': poll, 'muzzle': muzzle}
    return chains, pivots, belly


def animals():
    out = {}
    # A Kerala crossbred cow: light-boned, a small hump, short horns.
    chains, pivots, belly = quadruped(1.3, 1.2, .7, .5, .5, .058, .8, hump=.1, droop=.08, chest=.96)
    poll, muzzle = pivots['poll'], pivots['muzzle']
    out['ll_cow'] = {'chains': chains, 'pivots': pivots, 'belly': belly, 'triangles': 1000, 'resolution': .028, 'coat': (.86, .84, .8),
        'graze': 1.25, 'stride': .62, 'speed': .8, 'patchy': .45,
        'coats': [[.86, .82, .74], [.5, .33, .2], [.32, .22, .15], [.12, .11, .1], [.72, .62, .5], [.62, .42, .26]],
        'paint': [{'part': FL, 'from': .86, 'colour': (.3, .28, .27), 'coat': 1.0}, {'part': FR, 'from': .86, 'colour': (.3, .28, .27), 'coat': 1.0}, {'part': HL, 'from': .86, 'colour': (.3, .28, .27), 'coat': 1.0}, {'part': HR, 'from': .86, 'colour': (.3, .28, .27), 'coat': 1.0},
                  {'part': HEAD, 'from': .9, 'colour': (.42, .36, .34), 'coat': 1.0}, {'part': TAIL, 'from': .82, 'colour': (.3, .27, .25), 'coat': 1.0}],
        'extras': [{'shape': 'cone', 'a': poll + V(s * .075, -.02, .1), 'b': poll + V(s * .2, -.05, .25), 'ra': .026, 'rb': .008, 'colour': (.42, .4, .34)} for s in (-1, 1)]
                + [{'shape': 'blob', 'at': poll + V(s * .16, -.05, .02), 'size': (.085, .03, .05), 'turn': Matrix.Rotation(s * -.5, 4, 'Y'), 'colour': (.8, .78, .74), 'coat': 1.0} for s in (-1, 1)]
                + [{'shape': 'blob', 'at': poll + V(s * .1, .14, -.01), 'size': (.018, .022, .02), 'colour': (.04, .04, .04)} for s in (-1, 1)]}
    # A water buffalo: heavier, lower head, long horns swept back.
    chains, pivots, belly = quadruped(1.5, 1.3, .84, .5, .56, .07, .85, droop=.2, snout=1.15, chest=1.0)
    poll = pivots['poll']
    out['ll_buffalo'] = {'chains': chains, 'pivots': pivots, 'belly': belly, 'triangles': 1000, 'resolution': .03, 'coat': (.8, .8, .8),
        'graze': 1.05, 'stride': .66, 'speed': .75, 'patchy': 0.0,
        'coats': [[.085, .085, .09], [.11, .105, .1], [.07, .07, .075], [.13, .12, .115], [.09, .09, .095], [.1, .095, .09]],
        'paint': [{'part': p, 'from': .86, 'colour': (.5, .5, .5), 'coat': 1.0} for p in (FL, FR, HL, HR)] + [{'part': HEAD, 'from': .9, 'colour': (.6, .6, .6), 'coat': 1.0}],
        'extras': [{'shape': 'cone', 'a': poll + V(s * .1, -.03, .08), 'b': poll + V(s * .34, -.22, .14), 'ra': .045, 'rb': .03, 'colour': (.2, .19, .18)} for s in (-1, 1)]
                + [{'shape': 'cone', 'a': poll + V(s * .34, -.22, .14), 'b': poll + V(s * .4, -.46, .26), 'ra': .03, 'rb': .008, 'colour': (.2, .19, .18)} for s in (-1, 1)]
                + [{'shape': 'blob', 'at': poll + V(s * .19, -.06, -.03), 'size': (.1, .03, .055), 'turn': Matrix.Rotation(s * -.9, 4, 'Y'), 'colour': (.8, .8, .8), 'coat': 1.0} for s in (-1, 1)]
                + [{'shape': 'blob', 'at': poll + V(s * .11, .15, -.03), 'size': (.018, .022, .02), 'colour': (.03, .03, .03)} for s in (-1, 1)]}
    # A goat (the Malabari of Kerala): leggy, drooping ears, a short tail carried up.
    chains, pivots, belly = quadruped(.66, .68, .32, .26, .26, .028, .12, tail_up=True, tail_r=.022, droop=.03)
    poll = pivots['poll']
    out['ll_goat'] = {'chains': chains, 'pivots': pivots, 'belly': belly, 'triangles': 620, 'resolution': .016, 'coat': (.84, .82, .78),
        'graze': 1.3, 'stride': .34, 'speed': .9, 'patchy': .6,
        'coats': [[.84, .8, .72], [.14, .12, .11], [.44, .3, .2], [.62, .5, .38], [.2, .16, .14], [.8, .76, .7]],
        'paint': [{'part': p, 'from': .88, 'colour': (.3, .28, .27), 'coat': 1.0} for p in (FL, FR, HL, HR)] + [{'part': HEAD, 'from': .93, 'colour': (.45, .4, .38), 'coat': 1.0}],
        'extras': [{'shape': 'cone', 'a': poll + V(s * .035, -.02, .06), 'b': poll + V(s * .06, -.1, .15), 'ra': .014, 'rb': .004, 'colour': (.3, .28, .25)} for s in (-1, 1)]
                + [{'shape': 'blob', 'at': poll + V(s * .075, -.01, -.045), 'size': (.02, .035, .07), 'turn': Matrix.Rotation(s * .35, 4, 'Y'), 'colour': (.8, .78, .74), 'coat': 1.0} for s in (-1, 1)]
                + [{'shape': 'blob', 'at': poll + V(s * .05, .07, -.005), 'size': (.01, .012, .011), 'colour': (.04, .04, .04)} for s in (-1, 1)]}
    # A village dog: lean, prick ears, a tail curled up over the back.
    chains, pivots, belly = quadruped(.6, .5, .22, .16, .21, .024, .26, tail_up=True, snout=.85, tail_r=.02, droop=.02)
    poll = pivots['poll']
    out['ll_dog'] = {'chains': chains, 'pivots': pivots, 'belly': belly, 'triangles': 560, 'resolution': .014, 'coat': (.84, .82, .78),
        'graze': .5, 'stride': .42, 'speed': 1.9, 'patchy': .3,
        'coats': [[.62, .46, .3], [.72, .6, .44], [.16, .14, .13], [.5, .36, .24], [.82, .78, .7], [.4, .3, .22]],
        'paint': [{'part': HEAD, 'from': .95, 'colour': (.25, .22, .22), 'coat': 1.0}],
        'extras': [{'shape': 'cone', 'a': poll + V(s * .045, -.03, .04), 'b': poll + V(s * .06, -.035, .13), 'ra': .03, 'rb': .005, 'sides': 4, 'colour': (.78, .76, .72), 'coat': 1.0} for s in (-1, 1)]
                + [{'shape': 'blob', 'at': poll + V(s * .04, .06, .0), 'size': (.009, .011, .01), 'colour': (.04, .04, .04)} for s in (-1, 1)]}
    # A hen: a plump body carried forward, neck, small head, a fan of a tail, two legs.
    body = [(V(0, -.07, .2), .075), (V(0, .03, .19), .085), (V(0, .09, .22), .06)]
    neck_base = V(0, .09, .24)
    head = V(0, .14, .34)
    neck_chain = [(neck_base, .042), (head, .032), (head + V(0, .035, -.005), .014)]
    tail = [(V(0, -.1, .23), .045), (V(0, -.17, .33), .03)]
    legs = [{'part': part, 'ramp': (0.0, .2), 'points': [(V(x, .0, .15), .022), (V(x, .01, .07), .009), (V(x, .03, .012), .011)]} for x, part in ((-.04, FL), (.04, FR))]
    out['ll_hen'] = {'chains': [{'part': BODY, 'points': body}, {'part': HEAD, 'ramp': (0.0, .6), 'points': neck_chain}, {'part': TAIL, 'ramp': (0.0, .7), 'points': tail}] + legs,
        'pivots': {'neck': neck_base, 'tail': V(0, -.1, .23), 'front': V(0, .0, .15), 'hind': V(0, .0, .15), 'poll': head, 'muzzle': head + V(0, .04, -.005)},
        'triangles': 300, 'resolution': .009, 'coat': (.84, .82, .78), 'graze': 1.5, 'stride': .12, 'speed': .45, 'patchy': .2,
        'coats': [[.5, .3, .16], [.82, .8, .74], [.12, .11, .1], [.62, .4, .2], [.4, .22, .12], [.7, .56, .36]],
        'paint': [{'part': FL, 'from': .3, 'colour': (.62, .5, .2)}, {'part': FR, 'from': .3, 'colour': (.62, .5, .2)}, {'part': HEAD, 'from': .9, 'colour': (.7, .55, .2)}],
        'extras': [{'shape': 'blob', 'at': head + V(0, .0, .03), 'size': (.006, .022, .016), 'colour': (.7, .1, .08)}, {'shape': 'blob', 'at': head + V(0, .028, -.022), 'size': (.006, .008, .012), 'colour': (.7, .1, .08)}]}
    return out


# ---------------------------------------------------------------------------- loose props

def paint(bm, made_faces, colour):
    col = bm.loops.layers.float_color.verify()
    for f in made_faces:
        for loop in f.loops:
            loop[col] = (colour[0], colour[1], colour[2], 1.0)


def tube(bm, a, b, r, colour, sides=5):
    before = set(bm.faces)
    cone(bm, a, b, r, r, sides)
    paint(bm, [f for f in bm.faces if f not in before], colour)


def box(bm, centre, half, colour, turn=None):
    before = set(bm.faces)
    made = bmesh.ops.create_cube(bm, size=2.0)['verts']
    m = Matrix.Translation(centre) @ (turn or Matrix.Identity(4)) @ Matrix.Diagonal((half[0], half[1], half[2], 1.0))
    for v in made:
        v.co = m @ v.co
    paint(bm, [f for f in bm.faces if f not in before], colour)


def wheel(bm, centre, radius, colour):
    """A bicycle wheel in the YZ plane: tyre, rim and a few spokes."""
    n = 14
    for i in range(n):
        a0 = 2 * math.pi * i / n
        a1 = 2 * math.pi * (i + 1) / n
        tube(bm, centre + V(0, math.cos(a0), math.sin(a0)) * radius, centre + V(0, math.cos(a1), math.sin(a1)) * radius, .018, colour, 4)
    for i in range(6):
        a0 = math.pi * i / 6
        d = V(0, math.cos(a0), math.sin(a0)) * (radius - .015)
        tube(bm, centre - d, centre + d, .003, (.6, .6, .58), 3)


def bicycle(on_stand):
    """An Indian roadster bicycle: black frame, carrier, chain case. Along Y, 1.8 m; on its
    stand, or with the stand folded up along the carrier stays (the one somebody rides)."""
    bm = bmesh.new()
    black, steel, saddle = (.045, .045, .05), (.5, .5, .5), (.2, .13, .08)
    r = .335
    rear, front = V(0, -.56, r), V(0, .56, r)
    wheel(bm, rear, r, (.06, .06, .06))
    wheel(bm, front, r, (.06, .06, .06))
    crank = V(0, -.1, .3)
    seat = V(0, -.22, .86)
    head_top = V(0, .37, .9)
    head_low = V(0, .41, .68)
    for a, b, rad in ((crank, seat, .016), (seat, head_top, .015), (crank, head_low, .017), (rear, crank, .011), (rear, seat, .01), (head_low, front, .012), (head_top, head_low, .018)):
        tube(bm, a, b, rad, black)
    tube(bm, head_top, head_top + V(0, -.02, .12), .012, steel)
    tube(bm, head_top + V(-.27, -.1, .12), head_top + V(.27, -.1, .12), .011, steel)
    box(bm, seat + V(0, -.03, .06), (.085, .13, .03), saddle)
    box(bm, rear + V(0, -.06, r + .09), (.08, .2, .008), black)                    # carrier
    box(bm, (crank + rear) * .5 + V(.03, 0, .02), (.006, .24, .05), black)         # chain case
    foot = V(.1, -.1, -r + .01) if on_stand else V(.08, -.3, .04)
    tube(bm, rear + V(.07, 0, 0), rear + foot, .008, steel)                        # stand
    tube(bm, rear + V(-.07, 0, 0), rear + V(-foot.x, foot.y, foot.z), .008, steel)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


def props():
    out = {}
    out['ll_bicycle'] = bicycle(True)
    out['ll_bicycle_ride'] = bicycle(False)
    # A plank bench on four legs (a tea shop's, a verandah's): 1.5 m long, seat at 0.45 m.
    bm = bmesh.new()
    wood = (.34, .24, .15)
    box(bm, V(0, 0, .43), (.75, .15, .02), wood)
    for x in (-.65, .65):
        for y in (-.11, .11):
            box(bm, V(x, y, .205), (.025, .025, .205), (.28, .2, .13))
    box(bm, V(0, 0, .2), (.65, .012, .02), (.28, .2, .13))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out['ll_bench'] = bm
    # A tether: a stake in the ground and a coil of coir rope.
    bm = bmesh.new()
    tube(bm, V(0, 0, 0), V(.03, .02, .4), .022, (.3, .22, .14))
    for i in range(8):
        a0, a1 = 2 * math.pi * i / 8, 2 * math.pi * (i + 1) / 8
        tube(bm, V(math.cos(a0) * .1, math.sin(a0) * .1, .02), V(math.cos(a1) * .1, math.sin(a1) * .1, .02), .012, (.6, .5, .32), 3)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out['ll_stake'] = bm
    return out


def main():
    only = None
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    for a in args:
        if a.startswith('--only='):
            only = set(a[7:].split(','))
    OUT.mkdir(parents=True, exist_ok=True)
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    manifest_path = OUT / 'line_life.json'
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    k = calibrate()
    print('LINELIFE metaball factor', round(k, 3), flush=True)
    made = []
    for name, spec in animals().items():
        if only and name not in only and name[3:] not in only:
            continue
        ob, info = build(name, spec, k)
        manifest[name] = info
        made.append(ob)
        print('LINELIFE_ASSET', name, info['triangles'], 'tris', [round(x, 2) for x in info['godot_min']], [round(x, 2) for x in info['godot_max']], flush=True)
    for name, bm in props().items():
        if only and name not in only and name[3:] not in only:
            bm.free()
            continue
        for f in bm.faces:
            f.smooth = False
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        made.append(ob)
        manifest[name] = {'triangles': len(me.polygons)}
        print('LINELIFE_ASSET', name, len(me.polygons), 'tris', flush=True)
    mat = bpy.data.materials.new('ll_paint')
    mat.use_backface_culling = True
    mat.use_nodes = True
    for ob in made:
        ob.data.materials.append(mat)
        ob.data.color_attributes.active_color = ob.data.color_attributes[0]
        ob.data.color_attributes.render_color_index = 0
    for ob in made:
        bpy.ops.object.select_all(action='DESELECT')
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=str(OUT / (ob.name + '.glb')), export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
            export_normals=True, export_texcoords=True, export_materials='EXPORT', export_vertex_color='ACTIVE', export_all_vertex_colors=False)
    manifest_path.write_text(json.dumps(manifest, indent=1))
    # The same as a script the game preloads: a JSON file beside the models would have to be
    # added to the export's include filter; a script is always in the game.
    lines = ['extends RefCounted', '## Joints, sizes, gaits and coats of the animals beside the line (docs/line-life.md).',
             '## Generated by tools/blender/scenery_line_life.py: do not edit by hand.', 'const MODELS := ' + json.dumps(manifest, indent=1), '']
    (ROOT / 'game' / 'line_life_models.gd').write_text('\n'.join(lines))
    print('LINELIFE done', len(made), flush=True)


main()
