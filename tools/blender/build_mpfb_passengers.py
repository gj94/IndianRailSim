"""Realistic train and platform passengers from MPFB (MakeHuman) bodies.

Run in a background Blender whose user resources hold the MPFB extension plus
the CC0 asset packs (see docs/people.md):

  $env:BLENDER_USER_RESOURCES="E:/ClaudeWS/train-game/.local/mpfb/profile"
  blender.exe --background --python tools/blender/build_mpfb_passengers.py -- [--only=a,b] [--preview=dir]

Bodies, skins, eyes, eyebrows and hair are MPFB/MakeHuman CC0 assets. Every
garment (shirts, trousers, mundu, sari, churidar) is generated here as a shell
of the body or a convex drape around the posed legs. Each figure is posed,
merged, reduced and baked into one RGBA atlas. Vertex colour carries the data
the runtime shader (game/shaders/passenger_real.gdshader) needs:
  R  what the surface is: 0 skin, .25 hair, .4 worn or held by some only (spectacles, a wristwatch, a folded paper:
     the shader draws them for the people whose seed says so), .5 fixed colour (eyes,
     borders, bags), .75 lower garment, 1 upper garment (the shader recolours garments)
  G  limb: 0 none, .2 left leg, .4 right leg, .6 left arm, .8 right arm, 1 skirt
  B  how far the vertex follows the hip or shoulder joint (0..1, smooth across it)
  A  how far it follows the knee or elbow (0..1, smooth across it)
Joint positions go to manifest.json. Each GLB also holds two reduced meshes
(<name>_lod1 about 2800 triangles, <name>_lod2 about 700) on the same atlas.
"""
import bpy, bmesh, sys, math, json, importlib, os
from pathlib import Path
from mathutils import Vector, Matrix
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(os.environ.get('PAX_OUT') or ROOT / 'assets' / 'models' / 'people')   # (PAX_OUT: a trial build elsewhere)
SEAT_Z = .43      # buttock contact height above the floor (old figures used this seat)
FLOOR = [False]     # the figure being built sits on the floor with its legs crossed (pax_floor_*)
ON_FLOOR = ['woman_sari', 'man_mundu', 'elder_mundu', 'man_trousers']
SEAT_BACK = .12   # back of the pelvis behind the seat origin (posing frame, +Y = back)
SMOOTH_PASSES = 10  # relax garment shells so anatomy does not read through cloth
CURL = 1.0        # sign of the finger-curl rotation about each finger bone's X axis

def imp(path, key):
    for m in list(sys.modules):
        if m.endswith(path): return getattr(importlib.import_module(m), key)
    raise ValueError(path)
HS = imp('mpfb.services.humanservice', 'HumanService')
AS = imp('mpfb.services.assetservice', 'AssetService')
TS = imp('mpfb.services.targetservice', 'TargetService')

def srgb(c): return tuple((v/255)**2.2 for v in c)

# Kerala everyday clothing. Colours are sRGB 0-255.
PEOPLE = {
    'man_mundu': dict(gender=1, age=.55, weight=.6, muscle=.5, height=.45, skin='middleage_african_male', tone=(150,104,78),
        hair='short02', hair_colour='black', moustache=True, outfit='shirt_mundu', shirt=(150,180,205), pattern='check', sleeve=1.25, mundu=(236,230,214), border=(196,150,60)),
    'man_trousers': dict(gender=1, age=.42, weight=.45, muscle=.55, height=.55, skin='young_african_male', tone=(160,112,84),
        hair='short04', hair_colour='black', moustache=True, outfit='shirt_trousers', shirt=(120,40,48), pattern='check', sleeve=1.3, trousers=(52,54,60)),
    'man_phone': dict(gender=1, age=.4, weight=.4, muscle=.5, height=.6, skin='young_african_male', tone=(170,122,92),
        hair='short01', hair_colour='black', moustache=False, outfit='tee_jeans', shirt=(36,52,86), pattern='plain', sleeve=.5, trousers=(58,74,104), phone=True),
    'woman_sari': dict(gender=0, age=.5, weight=.6, muscle=.45, height=.4, skin='cutoff3d_indian_female_skin', tone=(150,103,78),
        hair='braid01', hair_colour='black', pottu=((168, 20, 30), .0045), earrings=True, jasmine=True, outfit='sari', sari=(128,22,48), border=(204,156,56), blouse=(128,22,48)),
    'woman_churidar': dict(gender=0, age=.42, weight=.45, muscle=.45, height=.5, skin='cutoff3d_indian_female_skin', tone=(162,112,84),
        hair='ponytail01', hair_colour='black', crown=True, pottu=((26, 16, 16), .003), earrings=True, outfit='churidar', kurta=(30,118,122), leggings=(226,214,190), pattern='plain', sleeve=1.25),
    'elder_mundu': dict(gender=1, age=.88, weight=.5, muscle=.35, height=.4, skin='old_african_male', tone=(140,98,74),
        hair='short02', hair_colour='grey', thin=True, moustache=True, outfit='shirt_mundu', shirt=(238,236,228), pattern='plain', sleeve=.55, mundu=(238,234,222), border=(205,190,150)),
    # Standing only (the platform waiting crowd): people a Kerala platform obviously has.
    'school_boy': dict(gender=1, age=.27, weight=.4, muscle=.4, height=.45, skin='young_african_male', tone=(158,110,82), standing_only=True,
        hair='short01', hair_colour='black', moustache=False, outfit='shirt_trousers', shirt=(232,236,240), pattern='plain', sleeve=.55, trousers=(34,44,84), carry='backpack'),
    'woman_bag': dict(gender=0, age=.36, weight=.5, muscle=.45, height=.45, skin='cutoff3d_indian_female_skin', tone=(166,116,86), standing_only=True,
        hair='long01', hair_colour='black', earrings=True, outfit='churidar', kurta=(176,88,40), leggings=(232,226,208), pattern='plain', sleeve=.55, carry='shoulder_bag'),
    'man_office': dict(gender=1, age=.66, weight=.78, muscle=.4, height=.5, skin='middleage_african_male', tone=(146,102,76), standing_only=True,
        hair='short03', hair_colour='salt', moustache=True, outfit='shirt_trousers', shirt=(222,228,236), pattern='stripe', sleeve=.55, trousers=(70,66,60), carry='office_bag'),
}
# Godot custom data and kind order are fixed: standing first, then seated.
STANDING = ['pax_'+k for k in PEOPLE]
SEATED = ['pax_seated_'+k for k in PEOPLE if not PEOPLE[k].get('standing_only')]

# ---------------------------------------------------------------- helpers
def clear():
    # A fresh empty file each figure; MPFB caches nothing across this.
    bpy.ops.wm.read_homefile(use_empty=True)

def asset(name, sub):
    p = AS.find_asset_absolute_path(name + ('' if name.endswith(('.mhclo', '.mhmat')) else '.mhclo'), asset_subdir=sub)
    if p is None: raise RuntimeError('missing MPFB asset ' + sub + '/' + name)
    return p

def bones(rig):
    bpy.context.view_layer.update()
    return {b.name: (rig.matrix_world @ b.head, rig.matrix_world @ b.tail) for b in rig.pose.bones}

def aim(rig, name, direction):
    """Rotate a pose bone so it points along a world direction (head fixed)."""
    bpy.context.view_layer.update()
    pb = rig.pose.bones[name]
    inv = rig.matrix_world.inverted().to_3x3()
    cur = (pb.tail - pb.head).normalized()
    want = (inv @ Vector(direction)).normalized()
    q = cur.rotation_difference(want)
    h = pb.head.copy()
    pb.matrix = Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()

def chain(rig, names, direction):
    for n in names: aim(rig, n, direction)

GROUPS = {
    'armL': lambda n: n.endswith('.L') and any(n.startswith(p) for p in ['shoulder01', 'upperarm', 'lowerarm', 'wrist', 'finger', 'metacarpal']),
    'armR': lambda n: n.endswith('.R') and any(n.startswith(p) for p in ['shoulder01', 'upperarm', 'lowerarm', 'wrist', 'finger', 'metacarpal']),
    'legL': lambda n: n.endswith('.L') and any(n.startswith(p) for p in ['upperleg', 'lowerleg', 'foot', 'toe']),
    'legR': lambda n: n.endswith('.R') and any(n.startswith(p) for p in ['upperleg', 'lowerleg', 'foot', 'toe']),
    'head': lambda n: n in ['head', 'jaw'] or any(n.startswith(p) for p in ['neck', 'eye', 'oris', 'tongue', 'levator', 'special', 'orbicularis', 'temporalis', 'oculi', 'risorius']),
}

def seg_dist(p, a, b):
    d = b - a; t = max(0, min(1, (p - a).dot(d) / d.length_squared))
    return (p - (a + d * t)).length

def classify_geo(obj, m):
    """Weights for legs/head/torso, but arms by distance from the arm bones, so
    sleeve cuts never leave weight-noise fragments on the forearm."""
    region = classify(obj)
    RAW[obj.name] = list(region)
    w = REST_MW.get(obj.name, obj.matrix_world)
    for i, v in enumerate(obj.data.vertices):
        p = w @ v.co
        for s in 'LR':
            sh, el, wr = m['shoulder' + s], m['elbow' + s], m['wrist' + s]
            tip = wr + (wr - el) * .5
            d = min(seg_dist(p, sh, el), seg_dist(p, el, wr), seg_dist(p, wr, tip))
            if d < .085 and arm_t(p, m, s) > .12:
                region[i] = 'arm' + s
            elif region[i] == 'arm' + s and arm_t(p, m, s) > .12:
                region[i] = 'torso'
    return region

RAW = {}     # object name -> regions by deform weights alone (fingers stay with their arm)
BONES = set()

def classify(obj):
    """Per-vertex dominant region from deform weights."""
    names = {g.index: g.name for g in obj.vertex_groups}
    region = []
    for v in obj.data.vertices:
        score = {}
        for g in v.groups:
            n = names.get(g.group, '')
            for k, test in GROUPS.items():
                if test(n): score[k] = score.get(k, 0) + g.weight
        # Only bone groups count: the basemesh also carries whole-body groups.
        total = sum(g.weight for g in v.groups if names.get(g.group, '') in BONES)
        best = max(score, key=score.get) if score else 'torso'
        region.append(best if score.get(best, 0) > .5 * max(total, 1e-6) else 'torso')
    return region

# ---------------------------------------------------------------- body
def make_person(key, p):
    m = TS.get_default_macro_info_dict()
    for k in ['gender', 'age', 'weight', 'muscle', 'height']: m[k] = p[k]
    m['proportions'] = .55
    m['race'] = {'asian': .22, 'caucasian': .43, 'african': .35}
    base = HS.create_human(macro_detail_dict=m)
    HS.set_character_skin(asset(p['skin'] + '.mhmat', 'skins'), base, skin_type='GAMEENGINE')
    rig = HS.add_builtin_rig(base, 'default')
    BONES.clear(); BONES.update(b.name for b in rig.data.bones)
    parts = []
    for name, sub, kind in [('low-poly', 'eyes', 'Eyes'), ('eyebrow001' if p['gender'] < .5 else 'eyebrow006', 'eyebrows', 'Eyebrows'), (p['hair'], 'hair', 'Hair')]:
        parts.append(HS.add_mhclo_asset(asset(name, sub), base, asset_type=kind, material_type='GAMEENGINE', subdiv_levels=0))
    return base, rig, parts

def rest_body(base, rig):
    """Rest-pose copy of the basemesh with shape keys and helper masks applied."""
    arm = [md for md in base.modifiers if md.type == 'ARMATURE']
    for md in arm: md.show_viewport = False
    for md in base.modifiers:
        if md.type == 'SUBSURF': md.show_viewport = False
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(base.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    for md in arm: md.show_viewport = True
    body = bpy.data.objects.new('body', mesh); bpy.context.collection.objects.link(body)
    body.matrix_world = base.matrix_world.copy()
    for g in base.vertex_groups:
        if g.name not in body.vertex_groups: body.vertex_groups.new(name=g.name)
    base.hide_viewport = True; base.hide_render = True
    return body

def measure(rig):
    b = bones(rig)
    hz = lambda n: b[n][0].z
    return dict(
        hip=hz('upperleg01.L'), waist=(hz('upperleg01.L') + hz('spine03')) / 2, chest=hz('spine02'), neck=hz('neck01'),
        shoulderL=b['upperarm01.L'][0], shoulderR=b['upperarm01.R'][0], elbowL=b['lowerarm01.L'][0], elbowR=b['lowerarm01.R'][0],
        wristL=b['wrist.L'][0], wristR=b['wrist.R'][0],
        knee=hz('lowerleg01.L'), ankle=hz('foot.L'), head=hz('head'),
        breast={n: b[n] for n in ['breast.L', 'breast.R'] if n in b})

def arm_t(co, m, side):
    """0 shoulder, 1 elbow, 2 wrist."""
    s = m['shoulder' + side]; e = m['elbow' + side]; w = m['wrist' + side]
    t = (Vector(co) - s).dot(e - s) / (e - s).length_squared
    if t <= 1: return t
    return 1 + (Vector(co) - e).dot(w - e) / (w - e).length_squared

def arm_plane(m, side, t):
    s = m['shoulder' + side]; e = m['elbow' + side]; w = m['wrist' + side]
    if t <= 1: return s + (e - s) * t, (e - s).normalized()
    return e + (w - e) * (t - 1), (w - e).normalized()

def sleeve_cuts(m, t):
    return [(*arm_plane(m, s, t), {'arm' + s}) for s in 'LR']

# ---------------------------------------------------------------- garments
REGION_CODE = {'torso': 0, 'head': 1, 'legL': 2, 'legR': 3, 'armL': 4, 'armR': 5}
CODE_REGION = {v: k for k, v in REGION_CODE.items()}

def shell(body, region, keep, offset, name, colour_fn, pattern='plain', thickness=0, cuts=()):
    """Copy of the rest body limited to keep(co, region), trimmed by clean planes
    (point, outward normal, regions or None) and pushed out along normals."""
    me = body.data.copy(); ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    ob.matrix_world = body.matrix_world.copy()
    for g in body.vertex_groups:
        if g.name not in ob.vertex_groups: ob.vertex_groups.new(name=g.name)
    bm = bmesh.new(); bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    world = body.matrix_world
    code = bm.verts.layers.int.new('region')
    for v in bm.verts: v[code] = REGION_CODE[region[v.index]]
    kill = [v for v in bm.verts if not keep(world @ v.co, region[v.index])]
    bmesh.ops.delete(bm, geom=kill, context='VERTS')
    inv = world.inverted()
    for cut in cuts:
        point, normal, regions = cut[:3]; split = len(cut) > 3
        faces = [f for f in bm.faces if regions is None or all(CODE_REGION[v[code]] in regions for v in f.verts)]
        if not faces: continue
        edges = list({e for f in faces for e in f.edges}); verts = list({v for f in faces for v in f.verts})
        lp = inv @ Vector(point); ln = (inv.to_3x3() @ Vector(normal)).normalized()
        cut = bmesh.ops.bisect_plane(bm, geom=faces + edges + verts, plane_co=lp, plane_no=ln, clear_outer=not split)
        # A colour line (the pallu's border): both sides get their own vertices, so the
        # two colours meet on the line instead of blending across a row of triangles.
        if split: bmesh.ops.split_edges(bm, edges=[e for e in cut['geom_cut'] if isinstance(e, bmesh.types.BMEdge)])
        loose = [v for v in bm.verts if not v.link_faces]
        if loose: bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.normal_update()
    # Colours from the rest surface, so borders follow the clean cut lines.
    cl = bm.verts.layers.float_color.new('cloth')
    for v in bm.verts: v[cl] = (*srgb(colour_fn(world @ colour_point(v))), 1)
    scale = 1 / max(world.to_scale())
    # Cloth bridges over anatomy: offset first, then relax the surface with the
    # border pinned, so chests and navels no longer read through the fabric.
    for v in bm.verts:
        v.co += v.normal * offset(world @ v.co) * scale
    # (The body has a hundred vertices in a square centimetre there: they crumpled any cloth over them.)
    bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if not v.is_boundary and any((world @ v.co - t).length < .05 for t in TIPS)], dist=.011 * scale)
    inner = [v for v in bm.verts if not v.is_boundary]
    from mathutils.bvhtree import BVHTree
    skin = bmesh.new(); skin.from_mesh(body.data)
    tree = BVHTree.FromBMesh(skin)
    gap = .006 * scale
    for _ in range(SMOOTH_PASSES):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        # Never sink into the skin: keep a minimum gap above the nearest body surface.
        for v in inner:
            hit, normal, _, dist = tree.find_nearest(v.co)
            if hit is None: continue
            depth = (v.co - hit).dot(normal)
            if depth < gap: v.co += normal * (gap - depth)
    skin.free()
    smooth_edges(bm)
    bm.normal_update()
    bm.to_mesh(me); bm.free()
    me.materials.clear(); me.materials.append(garment_material(name, pattern))
    if thickness:
        so = ob.modifiers.new('thick', 'SOLIDIFY'); so.thickness = thickness * scale; so.offset = -1
    return ob

def smooth_edges(bm, times=10):
    """Necklines, cuffs and hems as sewn: the open edge is relaxed along itself (pushed out
    along the body's normals it came out like a saw)."""
    ends = {}
    for v in bm.verts:
        if not v.is_boundary: continue
        near = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
        if len(near) == 2: ends[v] = near
    for _ in range(times):
        at = {v: v.co * .5 + (n[0].co + n[1].co) * .25 for v, n in ends.items()}
        for v, q in at.items(): v.co = q

def bridge(ob, lo, hi, side, front=.22, back=.3, narrow=2.5, pull=0.0, who=None, fade=.05):
    """Cloth is stretched over what it covers, it does not follow it in: across the chest from
    one side to the other, and from the bust and the shoulder blades it falls (`front`, `back`:
    how fast it may come in again, metres a metre) and does not cling to what is below them."""
    w = ob.matrix_world; inv = w.inverted()
    step = .01; nx = int(2 * side / step) + 1; nz = int((hi - lo) / step) + 1
    at = [w @ v.co for v in ob.data.vertices]
    inside = [abs(q.x) < side and lo - .005 < q.z < hi + .005 and (who is None or who(k)) for k, q in enumerate(at)]
    mid = sum(q.y for q, i in zip(at, inside) if i) / max(1, sum(inside))
    for face, fall in ((-1, front), (1, back)):
        far = np.full((nz, nx), -9.0)     # how far out the garment is, in cells of its silhouette
        for q, i in zip(at, inside):
            if not i or (q.y - mid) * face < 0: continue
            a = (q.x + side) / step; b = (q.z - lo) / step
            for r_ in (int(b), int(b) + 1):
                for c_ in (int(a), int(a) + 1):
                    if 0 <= r_ < nz and 0 <= c_ < nx: far[r_, c_] = max(far[r_, c_], (q.y - mid) * face)
        # What stands out alone and narrow (a nipple, a button of a navel) is not what cloth lies on.
        R = int(narrow); disc = [(i, j) for i in range(-R, R + 1) for j in range(-R, R + 1) if i * i + j * j <= narrow * narrow]
        for least in (True, False):
            pad = np.pad(far, R, mode='edge'); known = pad > -1
            pad = np.where(known, pad, 9.0 if least else -9.0)
            stack = np.stack([pad[R + i:nz + R + i, R + j:nx + R + j] for i, j in disc])
            far = np.where(far > -1, stack.min(0) if least else stack.max(0), far)
        for r_ in range(nz):
            have = [c for c in range(nx) if far[r_, c] > -1]
            if len(have) < 3: continue
            # The line pulled tight across this row (its upper convex hull).
            line = []
            for c in have:
                while len(line) > 1 and (far[r_, line[-1]] - far[r_, line[-2]]) * (c - line[-2]) <= (far[r_, c] - far[r_, line[-2]]) * (line[-1] - line[-2]): line.pop()
                line.append(c)
            for a, b in zip(line, line[1:]):
                for c in range(a, b + 1): far[r_, c] = max(far[r_, c], far[r_, a] + (far[r_, b] - far[r_, a]) * (c - a) / (b - a))
        for r_ in range(nz - 2, -1, -1):
            hangs = (far[r_ + 1] - fall * step) * (far[r_ + 1] > -1) + -9.0 * (far[r_ + 1] <= -1)
            far[r_] = np.where(far[r_] > -1, np.maximum(far[r_], hangs), far[r_])
        soft = far.copy()
        for _ in range(4):
            pad = np.pad(soft, 1, mode='edge'); ok = np.pad(far > -1, 1, mode='edge').astype(float)
            total = sum(pad[1 + i:nz + 1 + i, 1 + j:nx + 1 + j] * ok[1 + i:nz + 1 + i, 1 + j:nx + 1 + j] for i in (-1, 0, 1) for j in (-1, 0, 1))
            count = sum(ok[1 + i:nz + 1 + i, 1 + j:nx + 1 + j] for i in (-1, 0, 1) for j in (-1, 0, 1))
            soft = np.where(far > -1, total / np.maximum(count, 1), far)
        for k, (q, i) in enumerate(zip(at, inside)):
            if not i or (q.y - mid) * face < 0: continue
            a = min(max((q.x + side) / step, 0), nx - 1.001); b = min(max((q.z - lo) / step, 0), nz - 1.001)
            c0 = int(a); r0 = int(b); u = a - c0; t = b - r0
            cells = [soft[r0, c0], soft[r0, c0 + 1], soft[r0 + 1, c0], soft[r0 + 1, c0 + 1]]
            if min(cells) < -1: continue
            want = (cells[0] * (1 - u) + cells[1] * u) * (1 - t) + (cells[2] * (1 - u) + cells[3] * u) * t
            here = (q.y - mid) * face
            want = max(want, here - pull)
            if want == here: continue
            keep = smooth(side, side - fade, abs(q.x)) * smooth(hi, hi - .05, q.z)
            ob.data.vertices[k].co = inv @ Vector((q.x, q.y + (want - here) * keep * face, q.z))
    if pull:
        bm = bmesh.new(); bm.from_mesh(ob.data); bm.verts.ensure_lookup_table()
        # (Fading out at both ends: the neck and the waist are seen.)
        for band_, times in ((.0, 5), (.03, 8)):
            zone = [v for v in bm.verts if lo + .06 + band_ < (w @ v.co).z < hi - .05 - band_ and abs((w @ v.co).x) < side - .03 and (who is None or who(v.index))]
            for _ in range(times): bmesh.ops.smooth_vert(bm, verts=zone, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.to_mesh(ob.data); bm.free()
    ob.data.update()

def in_vee(q, neck, grow=0.0):
    """The opening of a shirt with its top button undone."""
    return q.y < 0 and q.z > neck - .062 - grow + abs(q.x) * 1.9 and abs(q.x) < .06 and q.z < neck + .06

def open_vee(ob, neck):
    bm = bmesh.new(); bm.from_mesh(ob.data)
    w = ob.matrix_world; inv = w.inverted()
    for s_ in (1, -1):
        near = [f for f in bm.faces if (w @ f.calc_center_median()).y < 0 and abs((w @ f.calc_center_median()).x) < .08 and (w @ f.calc_center_median()).z > neck - .1 and (w @ f.calc_center_median()).x * s_ > -.02]
        geom = near + list({e for f in near for e in f.edges}) + list({v for f in near for v in f.verts})
        normal = Vector((-s_ * 1.9, 0, 1)).normalized()
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=inv @ Vector((0, 0, neck - .062)), plane_no=(inv.to_3x3() @ normal).normalized())
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if in_vee(w @ f.calc_center_median(), neck)], context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    smooth_edges(bm, 3)
    bm.to_mesh(ob.data); bm.free()

def shirt_collar(ob, neck):
    """The collar as an object of its own: a stand round the neck and the fall turned down over
    it, to two points either side of the open throat. It lies on the shirt, not in it."""
    from mathutils.bvhtree import BVHTree
    w = ob.matrix_world
    tree = BVHTree.FromPolygons([w @ v.co for v in ob.data.vertices], [tuple(q.vertices) for q in ob.data.polygons])
    bm = bmesh.new(); bm.from_mesh(ob.data)
    ring = [w @ v.co for v in bm.verts if v.is_boundary and (w @ v.co).z > neck - .07 and abs((w @ v.co).x) < .11]
    bm.free()
    if len(ring) < 12: return None
    cx = 0.0; cy = (min(q.y for q in ring) + max(q.y for q in ring)) / 2
    count = 44; gap = .2     # (radians of open throat either side of the front)
    def spot(a):
        best = min(ring, key=lambda q: abs((math.atan2(q.x - cx, -(q.y - cy)) - a + math.pi) % math.tau - math.pi) + (0 if q.z > neck - .045 else .4))
        return best
    rows = [[], [], [], []]
    for k in range(count + 1):
        a = gap + (math.tau - 2 * gap) * k / count
        a = a if a <= math.pi else a - math.tau
        near = [q for q in ring if abs((math.atan2(q.x - cx, -(q.y - cy)) - a + math.pi) % math.tau - math.pi) < .22 and q.z > neck - .05]
        if not near: near = [spot(a)]
        radius = sum(math.hypot(q.x - cx, q.y - cy) for q in near) / len(near)
        z = neck + .012 - .016 * smooth(1.2, .2, abs(a))
        out = Vector((math.sin(a), -math.cos(a), 0))
        front = smooth(1.15, .25, abs(a))
        foot = Vector((cx, cy, 0)) + out * (radius + .001)
        top = foot + out * -.001 + Vector((0, 0, z + .017))
        fold = foot + out * .006 + Vector((0, 0, z + .014))
        drop = .034 + .03 * front
        tip = foot + out * (.017 + .012 * front) + Vector((0, 0, z + .014 - drop))
        def lay(q, least):
            hit, normal, _, dist = tree.find_nearest(q)
            if hit is None: return q
            if normal.dot(hit - Vector((cx, cy, hit.z))) < 0 and abs(normal.z) < .7: normal = -normal
            depth = (q - hit).dot(normal)
            return q + normal * (least - depth) if depth < least else q
        tip = lay(tip, .005)
        middle = lay(fold.lerp(tip, .5) + out * .003, .006)
        rows[0].append(foot + Vector((0, 0, z - .012))); rows[1].append(top); rows[2].append(middle); rows[3].append(tip)
    for row in rows:
        for _ in range(3):
            soft = [row[0]] + [row[i] * .5 + (row[i - 1] + row[i + 1]) * .25 for i in range(1, len(row) - 1)] + [row[-1]]
            row[:] = soft
    me = bpy.data.meshes.new('collar'); made = bpy.data.objects.new('collar', me); bpy.context.collection.objects.link(made)
    bm = bmesh.new()
    vs = [[bm.verts.new(q) for q in row] for row in rows]
    for a, b in zip(vs, vs[1:]):
        for i in range(count): bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    bm.to_mesh(me); bm.free()
    return made

def collar(ob, neck):
    """A shirt's turned-down collar: the neckline's edge folded out and down, deepest at the
    two points either side of the opening at the throat, nothing at the opening itself."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    w = ob.matrix_world; inv = w.inverted()
    edge = [e for e in bm.edges if e.is_boundary and all((w @ v.co).z > neck - .075 and abs((w @ v.co).x) < .1 for v in e.verts)]
    if len(edge) < 6:
        bm.free(); return
    ring = {v for e in edge for v in e.verts}
    cy = sum((w @ v.co).y for v in ring) / len(ring)
    made = {}
    for v in ring:
        q = w @ v.co
        out = Vector((q.x, q.y - cy, 0))
        front = max(0.0, -out.y / max(out.length, 1e-4))            # 1 at the throat, 0 at the sides
        gap = smooth(.004, .022, abs(q.x)) if q.y < cy else 1.0      # the opening
        depth = (.03 + .028 * front * smooth(.0, .05, abs(q.x))) * gap
        if depth < .003: continue
        tip = q + out.normalized() * (.008 + .012 * (1 - front)) + Vector((0, -.004 * front, -depth))
        made[v] = bm.verts.new(inv @ tip, v)
    for e in edge:
        a, b = e.verts
        if a in made and b in made: bm.faces.new((a, b, made[b], made[a]))
        elif a in made: bm.faces.new((a, b, made[a]))
        elif b in made: bm.faces.new((a, b, made[b]))
    bm.normal_update()
    bm.to_mesh(ob.data); bm.free()

def colour_point(v):
    """Where a vertex takes its colour: on an open edge, from the faces it belongs to."""
    if v.is_boundary and v.link_faces:
        return sum((f.calc_center_median() for f in v.link_faces), Vector()) / len(v.link_faces)
    return v.co

def paint(ob, colour_fn):
    attr = ob.data.color_attributes.get('cloth') or ob.data.color_attributes.new('cloth', 'FLOAT_COLOR', 'POINT')
    w = ob.matrix_world
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.verts.ensure_lookup_table()
    at = [w @ colour_point(v) for v in bm.verts]
    bm.free()
    for i, q in enumerate(at):
        attr.data[i].color = (*srgb(colour_fn(q)), 1)

def split_at(ob, z):
    """An edge loop at height z with separate vertices above and below (a border line)."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    cut = bmesh.ops.bisect_plane(bm, geom=bm.faces[:] + bm.edges[:] + bm.verts[:], plane_co=Vector((0, 0, z)), plane_no=Vector((0, 0, 1)))
    bmesh.ops.split_edges(bm, edges=[e for e in cut['geom_cut'] if isinstance(e, bmesh.types.BMEdge)])
    bm.to_mesh(ob.data); bm.free()

def drape(name, points, colour_fn, pattern, voxel=.014, pleats=None, fold_top=None, shape=None):
    """Convex cloth around posed leg points (mundu, sari skirt, kurta skirt)."""
    me = bpy.data.meshes.new(name); ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    hulls = []
    for group in points:
        bm = bmesh.new()
        for p in group: bm.verts.new(p)
        bmesh.ops.convex_hull(bm, input=bm.verts)
        hulls.append(bm)
    merged = bmesh.new()
    for bm in hulls:
        tmp = bpy.data.meshes.new('tmp'); bm.to_mesh(tmp); merged.from_mesh(tmp); bpy.data.meshes.remove(tmp); bm.free()
    merged.to_mesh(me); merged.free()
    rm = ob.modifiers.new('remesh', 'REMESH'); rm.mode = 'VOXEL'; rm.voxel_size = voxel
    sm = ob.modifiers.new('smooth', 'SMOOTH'); sm.iterations = 6; sm.factor = .6
    apply_modifiers(ob)
    me = ob.data
    if pleats:
        for v in me.vertices:
            v.co += pleats(v.co)
    if shape: shape(ob)
    me.materials.append(garment_material(name, pattern, fold_top))
    paint(ob, colour_fn)
    return ob

def apply_modifiers(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    old = ob.data; ob.modifiers.clear(); ob.data = me
    if old.users == 0: bpy.data.meshes.remove(old)

def garment_material(name, pattern, fold_top=None, sewn=None):
    """Bake-time cloth: painted colour times a woven, checked or striped pattern. `sewn` (neck
    height, hem height, breast pocket's middle x, z): a shirt's front edge with its buttons and
    the pocket's seam, drawn at their places in the finished figure (front = +Y)."""
    mat = bpy.data.materials.new('cloth_' + name); mat.use_nodes = True
    nt = mat.node_tree; n = nt.nodes; l = nt.links
    bsdf = n['Principled BSDF']
    col = n.new('ShaderNodeAttribute'); col.attribute_name = 'cloth'
    tex = n.new('ShaderNodeTexCoord')
    weave = n.new('ShaderNodeTexNoise'); weave.inputs['Scale'].default_value = 260; weave.inputs['Detail'].default_value = 2
    l.new(tex.outputs['Object'], weave.inputs['Vector'])
    shade = n.new('ShaderNodeMapRange'); shade.inputs['To Min'].default_value = .9; shade.inputs['To Max'].default_value = 1.06
    l.new(weave.outputs['Fac'], shade.inputs['Value'])
    mul = n.new('ShaderNodeMix'); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs['Factor'].default_value = 1
    l.new(col.outputs['Color'], mul.inputs[6]); l.new(shade.outputs['Result'], mul.inputs[7])
    out = mul.outputs[2]
    if pattern == 'drape':
        # Long vertical folds of hanging cotton.
        mp = n.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1, 1, .08)
        l.new(tex.outputs['Object'], mp.inputs['Vector'])
        fold = n.new('ShaderNodeTexNoise'); fold.inputs['Scale'].default_value = 22; fold.inputs['Detail'].default_value = 1
        l.new(mp.outputs['Vector'], fold.inputs['Vector'])
        fr = n.new('ShaderNodeMapRange'); fr.inputs['From Min'].default_value = .3; fr.inputs['From Max'].default_value = .7
        fr.inputs['To Min'].default_value = .8; fr.inputs['To Max'].default_value = 1.05
        l.new(fold.outputs['Fac'], fr.inputs['Value'])
        fm = n.new('ShaderNodeMix'); fm.data_type = 'RGBA'; fm.blend_type = 'MULTIPLY'; fm.inputs['Factor'].default_value = 1
        if fold_top is not None:
            # No folds where the cloth leaves the garment above it: the two must meet in one colour.
            sz = n.new('ShaderNodeSeparateXYZ'); l.new(tex.outputs['Object'], sz.inputs[0])
            fade = n.new('ShaderNodeMapRange'); fade.interpolation_type = 'SMOOTHSTEP'
            fade.inputs['From Min'].default_value = fold_top - .26; fade.inputs['From Max'].default_value = fold_top - .04
            fade.inputs['To Min'].default_value = 1; fade.inputs['To Max'].default_value = 0
            l.new(sz.outputs[2], fade.inputs['Value']); l.new(fade.outputs['Result'], fm.inputs['Factor'])
        l.new(out, fm.inputs[6]); l.new(fr.outputs['Result'], fm.inputs[7]); out = fm.outputs[2]
    if pattern in ['check', 'stripe']:
        sep = n.new('ShaderNodeSeparateXYZ'); l.new(tex.outputs['Object'], sep.inputs[0])
        # The threads run along the cloth: across it by x in front and behind and by y on the flanks,
        # up it by z, over the shoulders by y (by x alone the checks swelled into rings at the sides).
        nrm = n.new('ShaderNodeSeparateXYZ'); l.new(tex.outputs['Normal'], nrm.inputs[0])
        def way(kind, a, b=None):
            k = n.new('ShaderNodeMath'); k.operation = kind
            for i, v in enumerate((a, b)):
                if v is None: continue
                if isinstance(v, (int, float)): k.inputs[i].default_value = v
                else: l.new(v, k.inputs[i])
            return k.outputs[0]
        def pick(test, yes, no):
            return way('ADD', way('MULTIPLY', yes, test), way('MULTIPLY', no, way('SUBTRACT', 1.0, test)))
        flank = way('GREATER_THAN', way('ABSOLUTE', nrm.outputs[0]), way('MULTIPLY', way('ABSOLUTE', nrm.outputs[1]), 1.15))
        flat = way('GREATER_THAN', way('ABSOLUTE', nrm.outputs[2]), .74)
        coords = (pick(way('MULTIPLY', flank, way('SUBTRACT', 1.0, flat)), sep.outputs[1], sep.outputs[0]), None, pick(flat, sep.outputs[1], sep.outputs[2]))
        def band(axis, freq):
            m1 = n.new('ShaderNodeMath'); m1.operation = 'MULTIPLY'; m1.inputs[1].default_value = freq
            l.new(coords[axis], m1.inputs[0])
            s = n.new('ShaderNodeMath'); s.operation = 'SINE'; l.new(m1.outputs[0], s.inputs[0])
            g = n.new('ShaderNodeMath'); g.operation = 'GREATER_THAN'; g.inputs[1].default_value = .55; l.new(s.outputs[0], g.inputs[0])
            return g
        a = band(2, 260)
        lines = a
        if pattern == 'check':
            b = band(0, 260); mx = n.new('ShaderNodeMath'); mx.operation = 'MAXIMUM'
            l.new(a.outputs[0], mx.inputs[0]); l.new(b.outputs[0], mx.inputs[1]); lines = mx
        dark = n.new('ShaderNodeMix'); dark.data_type = 'RGBA'; dark.blend_type = 'MIX'
        l.new(lines.outputs[0], dark.inputs['Factor']); l.new(out, dark.inputs[6])
        lighter = n.new('ShaderNodeMix'); lighter.data_type = 'RGBA'; lighter.blend_type = 'MULTIPLY'; lighter.inputs['Factor'].default_value = 1
        l.new(out, lighter.inputs[6]); lighter.inputs[7].default_value = (.62, .62, .66, 1)
        l.new(lighter.outputs[2], dark.inputs[7]); out = dark.outputs[2]
    if sewn is not None:
        neck, hem, px, pz = sewn
        pos = n.new('ShaderNodeSeparateXYZ'); l.new(tex.outputs['Object'], pos.inputs[0])
        def op(kind, a, b=None, c=None):
            m_ = n.new('ShaderNodeMath'); m_.operation = kind
            for i, v in enumerate((a, b, c)):
                if v is None: continue
                if isinstance(v, (int, float)): m_.inputs[i].default_value = v
                else: l.new(v, m_.inputs[i])
            return m_.outputs[0]
        less = lambda a, b: op('LESS_THAN', a, b)
        x, y, z = pos.outputs[0], pos.outputs[1], pos.outputs[2]
        ahead = op('GREATER_THAN', y, .02)
        edge = less(op('ABSOLUTE', op('SUBTRACT', x, .016)), .0014)                       # the front's edge
        stitch = op('MULTIPLY', less(op('ABSOLUTE', op('ADD', x, .013)), .0008), .6)       # and its stitching
        up_ = op('SUBTRACT', op('MODULO', op('SUBTRACT', neck + 2 * .088 - .075, z), .088), .044)
        button = less(op('SQRT', op('ADD', op('MULTIPLY', x, x), op('MULTIPLY', up_, up_))), .0056)
        qx = op('ABSOLUTE', op('SUBTRACT', x, px)); qz = op('ABSOLUTE', op('SUBTRACT', z, pz))
        box_ = lambda hx, hz: op('MULTIPLY', less(qx, hx), less(qz, hz))
        pocket = op('MULTIPLY', op('SUBTRACT', box_(.0545, .0605), box_(.052, .058)), .8)
        mouth = op('MULTIPLY', op('MULTIPLY', less(qx, .053), less(op('ABSOLUTE', op('SUBTRACT', z, pz + .058)), .0022)), 1.0)
        dark = op('MULTIPLY', op('MAXIMUM', op('MAXIMUM', op('MAXIMUM', edge, stitch), button), op('MAXIMUM', pocket, mouth)), ahead)
        seam = n.new('ShaderNodeMix'); seam.data_type = 'RGBA'; seam.blend_type = 'MULTIPLY'
        l.new(op('MULTIPLY', dark, .5), seam.inputs['Factor']); l.new(out, seam.inputs[6]); seam.inputs[7].default_value = (.12, .12, .13, 1)
        out = seam.outputs[2]
    l.new(out, bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = .9
    return mat

def outfit(key, p, body, region, rig, m):
    """Rest-pose shells; returns the objects and body-cover predicate."""
    made = []; covers = []
    hip, waist, chest, neck = m['hip'], m['waist'], m['chest'], m['neck']
    def side_of(co): return 'L' if co.x > 0 else 'R'
    def sleeve_ok(co, r, sleeve): return r not in ['armL', 'armR'] or arm_t(co, m, r[-1]) < sleeve
    reach = abs(m['shoulderL'].x) + .06
    def torso_shell(lo, sleeve, collar_drop=.0):
        def keep(co, r):
            if r == 'head' and co.z > neck + .03: return False
            if co.z < lo - .05 or co.z > neck + .05: return False
            if r == 'torso' and abs(co.x) > reach and co.z < chest: return False
            if r in ['legL', 'legR'] and co.z < hip - .2: return False
            return sleeve_ok(co, r, sleeve + .25)
        return keep
    def inside(cuts, margin=.006):
        """Body vertex lies well inside the kept side of every trimming plane."""
        def test(co, r):
            for cut in cuts:
                if len(cut) > 3: continue
                point, normal, regions = cut[:3]
                if regions is not None and r not in regions: continue
                if (co - Vector(point)).dot(Vector(normal)) > -margin: return False
            return True
        return test
    def torso_cuts(lo, sleeve, collar=.015, drop=0.0, whole=False):
        cuts = [(Vector((0, 0, lo)), Vector((0, 0, -1)), None), (Vector((0, 0, neck + collar)), Vector((0, 0, 1)), None)]
        if drop:
            # Front neckline: a plane tilted down towards the chest. `whole` cuts every face it
            # meets: limited to the trunk it left a notch where the shoulder's faces begin.
            # (Whole, it is steeper: it must come out through the top of the collar before it reaches the shoulders.)
            cuts.append((Vector((0, -.06, neck + collar - drop)), Vector((0, -1, 1.0 if whole else 1.4)).normalized(), None if whole else {'torso', 'head'}))
        return cuts + sleeve_cuts(m, sleeve)
    if p['outfit'] in ['shirt_mundu', 'shirt_trousers', 'tee_jeans']:
        # (Standing, the shirt below the waist is one drape, drapes(): a shell of the body follows
        # each thigh by itself, and its hem came out through the mundu in slits.)
        tail = hip - .13 if p['outfit'] == 'shirt_mundu' else hip - .075
        lo = (hip - .13 if p['outfit'] == 'shirt_mundu' else hip - .035) if p.get('_seated') else waist - .09
        keep = torso_shell(lo, p['sleeve'], .035 if p['outfit'] != 'tee_jeans' else .02)
        def off(co):
            hang = max(0, min(1, (chest - co.z) / (chest - lo)))
            # (Its last hand's breadth goes in under the tail, below the line where they meet: the
            # trunk leans, and at the back a shorter one left a slit.)
            under = 0.0 if p.get('_seated') else smooth(waist - .045, lo, co.z)
            return .009 + .022 * hang * (1 - .9 * under)
        shirt = p['shirt']
        def col(co): return shirt
        buttoned = p['outfit'] != 'tee_jeans'
        cuts = torso_cuts(lo, p['sleeve'], .012 if buttoned else -.004, .0 if buttoned else .022)
        made.append(shell(body, region, keep, off, 'shirt', col, p['pattern'], cuts=cuts))
        p['_sewn'] = (neck, tail, -.085, chest + .005) if buttoned else None
        bridge(made[-1], lo, neck - .02, abs(m['shoulderL'].x) * .95, .12, .16)
        if buttoned:
            open_vee(made[-1], neck)
            band = shirt_collar(made[-1], neck)
            made[-1].data.materials.clear(); made[-1].data.materials.append(garment_material('shirt', p['pattern'], sewn=p['_sewn']))
            if band is not None:
                for g in made[-1].vertex_groups: band.vertex_groups.new(name=g.name)
                carry_weights(made[-1], band)
                band.data.materials.append(garment_material('collar', p['pattern'])); paint(band, col)
                made.append(band)
        covers.append(lambda co, r, keep=keep, ins=inside(cuts), vee=buttoned: keep(co, r) and ins(co, r) and not (vee and in_vee(co, neck, .016)))
    if p['outfit'] in ['shirt_trousers', 'tee_jeans']:
        def keep(co, r): return co.z < waist + .05 and co.z > m['ankle'] - .02 and r not in ['armL', 'armR', 'head'] and (r != 'torso' or abs(co.x) < reach)
        made.append(shell(body, region, keep, lambda co: .011 + .012 * max(0, (m['knee'] - co.z) / (m['knee'] - m['ankle'])), 'trousers', lambda co: p['trousers'],
            cuts=[(Vector((0, 0, waist + .01)), Vector((0, 0, 1)), None), (Vector((0, 0, m['ankle'] + .035)), Vector((0, 0, -1)), None)]))
        covers.append(lambda co, r: keep(co, r) and co.z > m['ankle'] + .06)
    if p['outfit'] == 'churidar':
        # Standing, the kurta below the waist is one drape (drapes()), so it hangs straight
        # from the hips instead of ballooning out under a shell cut at the hip.
        lo = hip - .1 if p.get('_seated') else waist - .09
        keep = torso_shell(lo, p['sleeve'], .07)
        cuts = torso_cuts(lo, p['sleeve'], .01, .04, True)
        made.append(shell(body, region, keep, lambda co: .01 + .012 * max(0, min(1, (chest - co.z) / (chest - lo))) * (1 - (0.0 if p.get('_seated') else .9 * smooth(waist - .045, lo, co.z))), 'kurta', lambda co: p['kurta'], p['pattern'], cuts=cuts))
        bridge(made[-1], lo, neck - .04, abs(m['shoulderL'].x) * .95, .2, .25)
        covers.append(lambda co, r, keep=keep, ins=inside(cuts): keep(co, r) and ins(co, r))
        def keep_l(co, r): return co.z < waist + .04 and co.z > m['ankle'] - .02 and r not in ['armL', 'armR', 'head'] and (r != 'torso' or abs(co.x) < reach)
        made.append(shell(body, region, keep_l, lambda co: .005, 'leggings', lambda co: p['leggings'], thickness=0,
            cuts=[(Vector((0, 0, m['knee'] + .12)), Vector((0, 0, 1)), None), (Vector((0, 0, m['ankle'] + .02)), Vector((0, 0, -1)), None)]))
        covers.append(lambda co, r: keep_l(co, r) and co.z > m['ankle'] + .05)
    if p['outfit'] == 'sari':
        # Blouse: short sleeves, cropped below the bust.
        lo = chest - .09
        keep = torso_shell(lo, .5, .09)
        cuts = torso_cuts(lo, .5, -.012, .04, True)
        made.append(shell(body, region, keep, lambda co: .01 + .006 * smooth(-.02, .05, co.y), 'blouse', lambda co: p['blouse'], cuts=cuts))
        bridge(made[-1], lo, neck - .06, abs(m['shoulderL'].x) * .95, .6, .6)
        covers.append(lambda co, r, keep=keep, ins=inside(cuts): keep(co, r) and ins(co, r))
        # (The rest of the sari is draped over the posed figure: sari_front, pallu_tail.)
    return made, covers

def carry_weights(src, ob):
    """A piece sewn to a garment moves as the garment does at the nearest place."""
    from mathutils.kdtree import KDTree
    tree = KDTree(len(src.data.vertices)); w = src.matrix_world
    for v in src.data.vertices: tree.insert(w @ v.co, v.index)
    tree.balance()
    for v in ob.data.vertices:
        _, i, _ = tree.find(ob.matrix_world @ v.co)
        for g in src.data.vertices[i].groups: ob.vertex_groups[g.group].add([v.index], g.weight, 'REPLACE')

def clear_of(ob, under, gap, posed=False):
    """Pushes a garment out wherever it is not at least `gap` outside the one worn under it."""
    from mathutils.bvhtree import BVHTree
    w = under.matrix_world; mine = ob.matrix_world; inv = mine.inverted()
    at = posed_points(under) if posed else [w @ v.co for v in under.data.vertices]
    tree = BVHTree.FromPolygons(at, [tuple(q.vertices) for q in under.data.polygons])
    for v in ob.data.vertices:
        q = mine @ v.co
        hit, normal, _, dist = tree.find_nearest(q)
        if hit is None or dist > .06: continue
        depth = (q - hit).dot(normal)
        if depth < gap: v.co = inv @ (q + normal * (gap - depth))
    ob.data.update()

def slim_under(ob, hem, by=.024):
    """Trouser legs under a skirt that hangs over them: thinner above its hem and gone a hand's
    breadth higher, so that a knee put forward does not come through the skirt."""
    at = posed_points(ob); inv = ob.matrix_world.inverted().to_3x3()
    side = [q.x > 0 for q in at]
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.verts.ensure_lookup_table()
    for left in (True, False):
        ring = [q for q, s_ in zip(at, side) if s_ == left and hem - .05 < q.z < hem + .12]
        if not ring: continue
        mid = sum(ring, Vector()) / len(ring)
        for v in bm.verts:
            q = at[v.index]
            if side[v.index] != left: continue
            out = Vector((q.x - mid.x, q.y - mid.y, 0))
            if out.length > 1e-4: v.co -= inv @ (out.normalized() * by * smooth(hem - .004, hem + .03, q.z))
    gone = [at[v.index].z > hem + .11 for v in bm.verts]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(gone[v.index] for v in f.verts)], context='FACES_ONLY')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(ob.data); bm.free()

def gone_inside(ob, over, least=.009, below=.025):
    """What is worn under a closed drape goes where the drape lies over it: the reduced meshes move
    both by about a centimetre, and it must not come through in those either. On the under side, where
    the legs come out, it goes on `below` further in."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(posed_points(over), [tuple(q.vertices) for q in over.data.polygons])
    hidden = []
    for q in posed_points(ob):
        hit, normal, _, _ = tree.find_nearest(q)
        hidden.append(hit is not None and (q - hit).dot(normal) < -(least if normal.z > -.3 else below))
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.verts.ensure_lookup_table()
    before = len(bm.faces)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(hidden[v.index] for v in f.verts)], context='FACES_ONLY')
    # (A scrap left by itself in a fold is no garment.)
    seen = set(); scraps = []
    for first in bm.faces:
        if first in seen: continue
        seen.add(first); stack = [first]; island = []
        while stack:
            f = stack.pop(); island.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen: seen.add(g); stack.append(g)
        if len(island) < before * .04: scraps += island
    if scraps: bmesh.ops.delete(bm, geom=scraps, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    print('PAX_UNDER', ob.name, before, '->', len(bm.faces), flush=True)
    bm.to_mesh(ob.data); bm.free()

def cut_below(ob, z, way=-1):
    """A hem: everything below `z` (above it, `way` 1) goes, and the edge is a clean line."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.bisect_plane(bm, geom=bm.faces[:] + bm.edges[:] + bm.verts[:], plane_co=Vector((0, 0, z)), plane_no=Vector((0, 0, way)), clear_outer=True)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    smooth_edges(bm, 4)
    bm.to_mesh(ob.data); bm.free()

def sari_front(under, J, m, colour, border):
    """The sari across the front: out of the skirt at the right hip, round the front and up to the
    left shoulder, its gold edge uppermost. Laid on the posed trunk as a net round it: at every
    direction and height as far out as what is under it reaches, pulled tight over hollows.
    Returns the object and the edge's slope and height at the middle."""
    sh = J['shoulderL']; w0 = abs(sh.x); floor = m['waist'] - .032
    cy = sum(q.y for q in under) / len(under)
    a0, a1 = math.radians(-128), math.radians(97); nu, nv = 44, 20      # (0 = straight ahead, + to the left)
    step = .012; nz = int((sh.z + .02 - floor) / step) + 1
    field = np.zeros((nz, nu + 1))
    for q in under:
        a = math.atan2(q.x, -(q.y - cy)); rr = math.hypot(q.x, q.y - cy)
        c = (a - a0) / (a1 - a0) * nu; j = (q.z - floor) / step
        for jj in range(int(j) - 1, int(j) + 3):
            for cc in range(int(c) - 1, int(c) + 3):
                if 0 <= jj < nz and 0 <= cc <= nu and abs(jj - j) < 1.4 and abs(cc - c) < 1.7: field[jj, cc] = max(field[jj, cc], rr)
    for j in range(nz):
        for c in range(nu + 1):
            if field[j, c] == 0: field[j, c] = max([field[jj, cc] for jj in range(max(0, j - 2), min(nz, j + 3)) for cc in range(max(0, c - 3), min(nu + 1, c + 4))] or [0])
    close_in = field.copy()
    # Tight across hollows, and falling from the bust.
    for j in range(nz):
        row = field[j].copy()
        for c in range(nu + 1):
            for d in range(1, 9):
                l_, r_ = max(0, c - d), min(nu, c + d)
                row[c] = max(row[c], (field[j, l_] * (r_ - c) + field[j, r_] * (c - l_)) / max(1, r_ - l_))
        field[j] = row
    for j in range(nz - 2, -1, -1): field[j] = np.maximum(field[j], field[j + 1] - .3 * step)
    for _ in range(3):
        pad = np.pad(field, 1, mode='edge')
        field = np.maximum(field, sum(pad[1 + i:nz + 1 + i, 1 + j:nu + 2 + j] for i in (-1, 0, 1) for j in (-1, 0, 1)) / 9)
    # (Where it comes up out of the skirt it lies on the waist.)
    for j in range(nz):
        k = smooth(m['waist'] + .0, m['waist'] + .06, floor + j * step)
        field[j] = field[j] * k + close_in[j] * (1 - k)
    def reach(a, z):
        c = min(max((a - a0) / (a1 - a0) * nu, 0), nu - .001); j = min(max((z - floor) / step, 0), nz - 1.001)
        c0, j0 = int(c), int(j); u, t = c - c0, j - j0
        return (field[j0, c0] * (1 - u) + field[j0, c0 + 1] * u) * (1 - t) + (field[j0 + 1, c0] * (1 - u) + field[j0 + 1, c0 + 1] * u) * t
    xs, zs = w0 * .46, sh.z + .012      # (from there pallu_tail takes it over the shoulder)
    slope = (zs - (m['waist'] + .055)) / (xs + w0 * .82)
    def crest(a):
        # How high the edge is in this direction: x where it crosses, found by going out along it.
        z = zs
        for _ in range(12):
            x = math.sin(a) * reach(a, min(z, sh.z)); want = min(zs, zs + (x - xs) * slope)
            z = z * .4 + want * .6
        if a > math.radians(62): z = zs - (zs - (sh.z - .15)) * smooth(math.radians(62), math.radians(84), a)
        if a < math.radians(-75): z -= (z - floor - .02) * smooth(math.radians(-75), a0, a)
        return max(z, floor + .02)
    tops = [crest(a0 + (a1 - a0) * i / nu) for i in range(nu + 1)]
    grid_ = []
    for i in range(nu + 1):
        a = a0 + (a1 - a0) * i / nu; top = tops[i]; col_ = []
        # (Its width is across the edge, however steep that is here.)
        i0, i1 = max(0, i - 1), min(nu, i + 1); ai = lambda q: a0 + (a1 - a0) * q / nu
        run = abs(math.sin(ai(i1)) * reach(ai(i1), tops[i1]) - math.sin(ai(i0)) * reach(ai(i0), tops[i0]))
        deep = .042 * min(1.6, math.hypot(1, (tops[i1] - tops[i0]) / max(run, .004)))
        for j in range(nv + 1):
            down = deep * j / 3 if j <= 3 else deep + (top - deep - floor) * (j - 3) / (nv - 3)
            z = max(top - down, floor)
            # Folds run with the edge, gathered towards the shoulder, spread at the hip.
            fold = (.5 + .5 * math.sin(j * 1.45 + .8 * math.sin(i * .14))) * .0045 * smooth(2.5, 5, j) * smooth(floor + .02, floor + .12, z)
            rr = reach(a, z) + .006 + .009 * smooth(m['waist'], m['waist'] + .05, z) + fold
            col_.append(Vector((math.sin(a) * rr, cy - math.cos(a) * rr, z)))
        grid_.append(col_)
    me = bpy.data.meshes.new('pallu_front'); ob = bpy.data.objects.new('pallu_front', me); bpy.context.collection.objects.link(ob)
    bm = bmesh.new(); cl = bm.verts.layers.float_color.new('cloth')
    # (Its top under the shoulder's folds is cloth: the edge goes on up the inner side of those.)
    first = next((i for i in range(nu + 1) if i > nu // 2 and tops[i] > zs - .012), nu)
    for i0, i1, j0, j1, tone in ((0, first, 0, 3, border), (first, nu, 0, 3, colour), (0, nu, 3, nv, colour)):
        vs = [[bm.verts.new(grid_[i][j]) for j in range(j0, j1 + 1)] for i in range(i0, i1 + 1)]
        for row in vs:
            for v in row: v[cl] = (*srgb(tone), 1)
        for r0, r1 in zip(vs, vs[1:]):
            for j in range(j1 - j0):
                if (r0[j].co - r0[j + 1].co).length + (r1[j].co - r1[j + 1].co).length < .0015: continue
                bm.faces.new((r0[j], r0[j + 1], r1[j + 1], r1[j]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.normal_update(); bm.to_mesh(me); bm.free()
    me.materials.append(garment_material('pallu_front', 'plain'))
    return ob, (slope, zs - xs * slope)

def pallu_tail(torso, skirt, J, m, depth, colour, border, bottom):
    """The end of a sari: from the left shoulder it falls loose down the back in soft folds,
    past the hip, a gold band across its end. Front is -Y here."""
    sh = J['shoulderL']; hip = m['hip']; front, back = depth
    x0 = sh.x * .5; x1 = sh.x * 1.04
    under = [q for q in torso if q.z > hip - .02 and -.02 < q.x < sh.x * 1.15] + [w_ for w_ in skirt if w_.z > bottom - .03 and w_.x > -.02]
    nu, rows = 18, []
    over = {}
    for i in range(nu + 1):
        u = i / nu; x = x0 + (x1 - x0) * u
        # Over the top of the shoulder from the front edge of the band.
        crest = [q for q in torso if abs(q.x - min(x, sh.x * .92)) < .02 and q.z > sh.z - .07 and abs(q.y - sh.y) < .05]
        zc = max((q.z for q in crest), default=sh.z + .02); yc = next((q.y for q in crest if q.z == zc), 0.0)
        over[i] = (x, yc, zc)
    for k in range(3):   # (read off scattered points: evened out)
        over = {i: tuple(sum(over[j][c] for j in range(max(0, i - 2), min(nu, i + 2) + 1)) / len(range(max(0, i - 2), min(nu, i + 2) + 1)) if c else over[i][0] for c in range(3)) for i in over}
    grid_ = []
    heights = [None] * 6 + [sh.z - .02 - (sh.z - .02 - bottom) * t / 19 for t in range(20)]
    out = [None] * (nu + 1)
    for j, z in enumerate(heights):
        row = []
        for i in range(nu + 1):
            u = i / nu; x, yc, zc = over[i]
            xs = sh.x * .7 + (x - sh.x * .7) * .8
            wave = .003 * math.sin(u * math.tau * 3.2 + .7)
            if j < 3:
                # Up from the chest, over the end of the cloth that comes across it.
                zf = sh.z + (-.045, -.014, .014)[j]
                y = min((q.y for q in torso if abs(q.x - xs) < .024 and abs(q.z - zf) < .014), default=yc - .05)
                row.append(Vector((xs, y + (.02, -.001, -.008)[j] - wave, zf))); continue
            if j < 6:
                y = yc + (-.018, .008, .03)[j - 3]
                lies = max((q.z for q in torso if abs(q.x - xs) < .024 and abs(q.y - y) < .016 and q.z > sh.z - .1), default=zc)
                row.append(Vector((xs, y, lies + .012 + wave))); continue
            fall = (sh.z - z) / (sh.z - bottom)
            # Narrower at the shoulder, where it is gathered; it opens as it falls.
            wide = .8 + .2 * smooth(0, .8, fall)
            xx = sh.x * .7 + (x - sh.x * .7) * wide
            near = [q.y for q in under if abs(q.x - xx) < .025 and abs(q.z - z) < .022]
            y = max(near, default=out[i] if out[i] is not None else back) + .016
            # It hangs from what stands out farthest above, coming in only slowly.
            y = max(y, (out[i] - .0035) if out[i] is not None else y)
            out[i] = y
            fold = math.sin(u * math.tau * 3.2 + .7 + .5 * math.sin(fall * 2.4)) * (.006 + .009 * fall)
            row.append(Vector((xx, y + abs(fold) * .4 + fold * .6 + .006, z + .012 * math.sin(u * 5.0) * smooth(.8, 1, fall))))
        grid_.append(row)
    for _ in range(2):
        for j in range(7, len(grid_) - 1):
            for i in range(nu + 1): grid_[j][i].y = grid_[j][i].y * .5 + (grid_[j - 1][i].y + grid_[j + 1][i].y) * .25
    for j in range(6):
        for _ in range(2):
            ys = [q.y for q in grid_[j]]; zs_ = [q.z for q in grid_[j]]
            for i in range(1, nu): grid_[j][i].y = (ys[i - 1] + 2 * ys[i] + ys[i + 1]) / 4; grid_[j][i].z = (zs_[i - 1] + 2 * zs_[i] + zs_[i + 1]) / 4
    me = bpy.data.meshes.new('pallu_tail'); ob = bpy.data.objects.new('pallu_tail', me); bpy.context.collection.objects.link(ob)
    bm = bmesh.new(); cl = bm.verts.layers.float_color.new('cloth')
    last = len(grid_) - 1
    def strip(a, b, tone, i0=0, i1=nu):
        vs = [[bm.verts.new(q) for q in grid_[j][i0:i1 + 1]] for j in range(a, b + 1)]
        for row in vs:
            for v in row: v[cl] = (*srgb(tone), 1)
        for r0, r1 in zip(vs, vs[1:]):
            for i in range(i1 - i0): bm.faces.new((r0[i], r1[i], r1[i + 1], r0[i + 1]))
    # (The gold edge that came across the front runs down its inner side.)
    strip(0, last - 3, border, 0, 4); strip(0, last - 3, colour, 4, nu); strip(last - 3, last - 1, border); strip(last - 1, last, colour)
    bm.normal_update(); bm.to_mesh(me); bm.free()
    me.materials.append(garment_material('pallu_tail', 'plain'))
    return ob

def leg_points(body, region, m, lo, hi, z_override=None, only=None):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg); me = ev.to_mesh()
    rest = body.data.vertices
    def ok(i):
        q = REST_MW.get(body.name, body.matrix_world) @ rest[i].co
        return lo <= q.z <= hi and (only is None or region[i] in only) and (region[i] in ['legL', 'legR'] or (region[i] == 'torso' and abs(q.x) < .2))
    pts = [ev.matrix_world @ me.vertices[i].co for i in range(len(rest)) if ok(i)]
    ev.to_mesh_clear()
    return pts

def hug(ob, target, z_lo, z_hi, lift=.0025, grow=None, only=None):
    """Draws the top of a drape in onto the garment it hangs from (from nothing at z_lo to
    all the way at z_hi), so the two are one surface there instead of a ledge round the hips.
    With `grow` (height -> lift) the drape is only ever let out to meet the garment, never
    drawn in: a mundu swells a few millimetres to close the gap under a shirt's hem."""
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get(); ev = target.evaluated_get(dg); me = ev.to_mesh()
    tree = BVHTree.FromPolygons([ev.matrix_world @ v.co for v in me.vertices], [tuple(q.vertices) for q in me.polygons if only is None or all(only(i) for i in q.vertices)])
    ev.to_mesh_clear()
    cx = sum(v.co.x for v in ob.data.vertices) / len(ob.data.vertices); cy = sum(v.co.y for v in ob.data.vertices) / len(ob.data.vertices)
    for v in ob.data.vertices:
        w = smooth(z_lo, z_hi, v.co.z)
        if w <= 0: continue
        out = Vector((v.co.x - cx, v.co.y - cy, 0))
        if out.length < 1e-4: continue
        hit = tree.find_nearest(v.co)[0]
        if hit is None: continue
        at = hit + out.normalized() * ((lift(v.co.z) if callable(lift) else lift) if grow is None else grow(v.co.z))
        if grow is not None and Vector((at.x - v.co.x, at.y - v.co.y, 0)).dot(out) <= 0: continue
        v.co.x += (at.x - v.co.x) * w; v.co.y += (at.y - v.co.y) * w
    if grow is None: iron(ob, z_lo)

def iron(ob, z_lo):
    """The dents ironed out above z_lo (neighbours can find two places of a bent garment nearest)."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    near = [v for v in bm.verts if v.co.z > z_lo and not v.is_boundary]
    for _ in range(8): bmesh.ops.smooth_vert(bm, verts=near, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=False)
    bm.to_mesh(ob.data); bm.free()

def drapes(key, p, body, region, m, seated, garments=()):
    made = []
    if p['outfit'] in ('shirt_mundu', 'shirt_trousers', 'tee_jeans') and not seated:
        # The shirt from the waist down: it hangs straight from the widest there is, open below.
        shirt = next(g for g in garments if g.name.startswith('shirt'))
        hem = m['hip'] - (.13 if p['outfit'] == 'shirt_mundu' else .075)
        group = inflate(leg_points(body, region, m, hem - .05, m['waist'] + .012), .026)
        tail = drape('shirt_tail', [group], lambda co: p['shirt'], p['pattern'], voxel=.011, shape=lambda ob: hug(ob, shirt, m['waist'] - .16, m['waist'] - .045, .004))
        trousers = next((g for g in garments if g.name.startswith('trousers')), None)
        if trousers is not None: clear_of(tail, trousers, .013, True); iron(tail, hem - .04)
        cut_below(tail, hem); cut_below(tail, m['waist'] - .02, 1)
        tail.data.materials.clear(); tail.data.materials.append(garment_material('shirt_tail', p['pattern'], sewn=p.get('_sewn')))
        made.append(tail)
    def slab(lo, hi): return leg_points(body, region, m, lo, hi)
    if p['outfit'] in ['shirt_mundu', 'sari']:
        top = m['waist'] + (.03 if p['outfit'] == 'sari' else .0)
        bottom = m['ankle'] - (.06 if p['outfit'] == 'sari' else -.03)
        groups = [slab(m['knee'] - .02, top), slab(m['ankle'] - .1, m['knee'] + .06)]
        if not seated: groups = [slab(m['ankle'] - .1, top)]
        if FLOOR[0]:
            # Legs crossed: the cloth lies on each thigh and each shin by itself and sags between them.
            part = lambda lo, hi, who: leg_points(body, region, m, lo, hi, only=who)
            groups = [part(m['hip'] - .16, top, ('legL', 'legR', 'torso'))]
            for leg in ('legL', 'legR'):
                thigh = part(m['knee'] - .03, m['hip'] - .02, (leg,)); shin = part(m['ankle'] + .05, m['knee'] + .05, (leg,))
                groups += [thigh + [Vector((q.x, q.y, max(.014, q.z - .06))) for q in thigh[::3]], shin + [Vector((q.x, q.y, .014)) for q in shin[::3]]]
        groups = [inflate(g, .022 if not FLOOR[0] else .019) for g in groups if len(g) > 4]
        def col(co):
            border = p['border']; base = p['mundu'] if p['outfit'] == 'shirt_mundu' else p['sari']
            return border if co.z < (.075 if not seated else .07 if not FLOOR[0] else .034) and co.z > .025 else base
        pleats = None
        if False:   # pleats cut a dark groove down the front once the drape was reduced
            def pleats(co):
                if co.y > -.05 or abs(co.x) > .12 or co.z > m['hip'] - .05: return Vector()
                return Vector((0, -abs(math.sin(co.x * 70)) * .01, 0))
        # A sari's skirt is drawn in under the cloth across the body, so the two are one
        # garment at the hips and not a skirt with a ledge round its top.
        pallu = next((g for g in garments if g.name.startswith('pallu')), None)
        # The skirt is drawn in to the waist, the cloth across the front comes up out of it.
        shape = (lambda ob: hug(ob, body, m['waist'] - .2, m['waist'] - .04, .017, only=lambda i: region[i] in ('torso', 'legL', 'legR'))) if p['outfit'] == 'sari' and not seated else None
        shirt = next((g for g in made if g.name.startswith('shirt_tail')), None)
        if shirt is not None and not seated:
            # Under the shirt the mundu stays under it, at the hem close behind it (it stood off
            # like a shelf) and higher up well inside.
            hem = m['hip'] - .13
            shape = lambda ob: hug(ob, shirt, hem - .12, hem - .006, lift=lambda z: -(.005 + .16 * min(.06, max(0.0, z - hem))))
        made.append(drape('skirt', groups, col, 'drape', pleats=pleats, fold_top=m['waist'] if p['outfit'] == 'sari' and shape else None, shape=shape))
        if p['outfit'] == 'sari' and not seated: cut_below(made[-1], m['waist'] - .008, 1)   # the tuck: a clean fold over the cloth that comes out of it
        # (Its waistband is under the shirt and never seen; it showed through at the back.)
        if shirt is not None and not seated: cut_below(made[-1], hem + .09, 1)
        if seated:
            # (The shirt's tail lies on the thighs under the skirt's edge and came up through it in
            # two coloured slits.)
            tail = next((g for g in garments if g.name.startswith('shirt')), None)
            if tail is not None:
                for _ in range(3 if not FLOOR[0] else 0): clear_of(made[-1], tail, .012, True)
                cut_below(tail, m['hip'] - .02)   # (what lies on the thighs: the skirt is over all of it)
                gone_inside(tail, made[-1], .003)
        cut_floor(made[-1], bottom if not seated else .012)
        hem = min(v.co.z for v in made[-1].data.vertices)
        base = p['mundu'] if p['outfit'] == 'shirt_mundu' else p['sari']
        band = hem + ((.05 if p['outfit'] == 'shirt_mundu' else .09) if not FLOOR[0] else .022)
        split_at(made[-1], band)
        paint(made[-1], lambda co: p['border'] if co.z < band else base)
    if p['outfit'] == 'churidar':
        top = m['hip'] - .07 if seated else m['waist'] + .01
        groups = [slab(m['knee'] - .04, top)] if seated else [slab(m['knee'] - .08, top)]
        groups = [inflate(g, .02) for g in groups if len(g) > 4]
        kurta = next((g for g in garments if g.name.startswith('kurta')), None)
        shape = (lambda ob: hug(ob, kurta, m['waist'] - .16, m['waist'] - .045, .004)) if kurta is not None and not seated else None
        made.append(drape('kurta_skirt', groups, lambda co: p['kurta'], 'drape', fold_top=None if seated else m['waist'], shape=shape))
        if not seated:
            cut_below(made[-1], m['waist'] - .02, 1); cut_below(made[-1], min(v.co.z for v in made[-1].data.vertices) + .022)
            leggings = next((g for g in garments if g.name.startswith('leggings')), None)
            if leggings is not None: slim_under(leggings, min(v.co.z for v in made[-1].data.vertices))
        else:
            # Sitting, the drape is wider than the legs but not higher, and its smoothing draws it
            # in: the leggings came out through it in a white patch on each thigh.
            leggings = next((g for g in garments if g.name.startswith('leggings')), None)
            if leggings is not None:
                clear_of(made[-1], leggings, .011, True)
                gone_inside(leggings, made[-1])
    return made

def inflate(points, d):
    c = sum(points, Vector()) / len(points)
    out = []
    for q in points:
        r = Vector((q.x - c.x, q.y - c.y, 0))
        out.append(q + (r.normalized() * d if r.length > 1e-4 else Vector()))
    return out

def cut_floor(ob, z):
    if z < 0: return
    bm = bmesh.new(); bm.from_mesh(ob.data)
    for v in bm.verts:
        if v.co.z < z: v.co.z = z
    bm.to_mesh(ob.data); bm.free()

def cover_body(body, region, covers):
    bm = bmesh.new(); bm.from_mesh(body.data); bm.verts.ensure_lookup_table()
    w = body.matrix_world
    hidden = [any(c(w @ v.co, region[v.index]) for c in covers) for v in bm.verts]
    faces = [f for f in bm.faces if all(hidden[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=faces, context='FACES_ONLY')
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.to_mesh(body.data); bm.free()

def hide_skirt_legs(body, region, m, top):
    bm = bmesh.new(); bm.from_mesh(body.data); bm.verts.ensure_lookup_table()
    w = body.matrix_world
    hidden = [region[v.index] in ['legL', 'legR', 'torso'] and m['ankle'] + .07 < (w @ v.co).z < top for v in bm.verts]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(hidden[v.index] for v in f.verts)], context='FACES_ONLY')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(body.data); bm.free()

REST_MW = {}
TIPS = []    # the two points of the chest of the figure being built (rest pose)

def soften_body(body, m, passes=3):
    """Clothes are derived from the body, so first relax the anatomy they would
    otherwise print (nipples, crotch). This body surface is hidden under cloth."""
    bm = bmesh.new(); bm.from_mesh(body.data); bm.verts.ensure_lookup_table()
    deform = bm.verts.layers.deform.active
    groups = {g.name: g.index for g in body.vertex_groups}
    breast = [groups[n] for n in ['breast.L', 'breast.R'] if n in groups]
    w = body.matrix_world
    tips = [b[1] for n, b in m.get('breast', {}).items()]
    soft = []
    for v in bm.verts:
        co = w @ v.co
        bw = sum(v[deform].get(g, 0) for g in breast) if deform else 0
        near = min((co - t).length for t in tips) if tips else 1
        chest_front = m['chest'] - .2 < co.z < m['neck'] - .05 and co.y < -.02 and abs(co.x) < .2
        if bw > .05 or near < .12 or chest_front or (m['hip'] - .14 < co.z < m['hip'] + .02 and abs(co.x) < .09):
            soft.append(v)
    # Spatial (not topological) smoothing: the mesh is very dense at the
    # nipples, so neighbour averaging would barely move them.
    from mathutils.kdtree import KDTree
    reach, sigma = (.075, .036) if tips else (.05, .022)
    for _ in range(passes):
        tree = KDTree(len(bm.verts))
        for v in bm.verts: tree.insert(v.co, v.index)
        tree.balance()
        moved = {}
        for v in soft:
            total = Vector(); weight = 0
            for co, i, d in tree.find_range(v.co, reach):
                g = math.exp(-(d / sigma) ** 2); total += co * g; weight += g
            moved[v] = total / weight
        # (Fading out towards the neckline: that skin is seen.)
        for v, co in moved.items(): v.co = v.co.lerp(co, smooth(m['neck'] - .05, m['neck'] - .12, (w @ v.co).z))
    bm.to_mesh(body.data); bm.free(); body.data.update()
    # What moves the chest is evened out too: the breast bones hold their few vertices still while
    # the arms, lowered, draw the skin round them back, and they stood out through every garment.
    at = [w @ v.co for v in body.data.vertices]
    zone = [i for i, q in enumerate(at) if m['waist'] < q.z < m['neck'] - .05 and q.y < .02 and abs(q.x) < .2]
    cells = {}
    for i in zone: cells.setdefault((round(at[i].x / .012), round(at[i].y / .012), round(at[i].z / .012)), i)
    few = list(cells.values()); tree = KDTree(len(few))
    for i in few: tree.insert(at[i], i)
    tree.balance()
    had = {i: {g.group: g.weight for g in body.data.vertices[i].groups} for i in few}
    fresh = {}
    for i in zone:
        total = {}; weight = 0
        for co, k, d in tree.find_range(at[i], .06):
            g = math.exp(-(d / .032) ** 2); weight += g
            for name, value in had[k].items(): total[name] = total.get(name, 0) + value * g
        if weight > 0: fresh[i] = {k: v / weight for k, v in total.items()}
    for i, groups_ in fresh.items():
        fadeout = smooth(m['neck'] - .05, m['neck'] - .1, at[i].z)
        mine = {g.group: g.weight for g in body.data.vertices[i].groups}
        for k in set(mine) | set(groups_):
            body.vertex_groups[k].add([i], mine.get(k, 0) * (1 - fadeout) + groups_.get(k, 0) * fadeout, 'REPLACE')

def bind(ob, rig):
    REST_MW[ob.name] = ob.matrix_world.copy()
    mw = ob.matrix_world.copy()
    ob.parent = rig; ob.matrix_parent_inverse = rig.matrix_world.inverted(); ob.matrix_world = mw
    md = ob.modifiers.new('rig', 'ARMATURE'); md.object = rig
    # Solidify must follow the pose, so armature goes first.
    ob.modifiers.move(len(ob.modifiers) - 1, 0)

# ---------------------------------------------------------------- pose
def pose(rig, p, seated, m):
    L, R = 1, -1
    for s, sx in [('L', L), ('R', R)]:
        if seated:
            chain(rig, ['upperarm01.' + s, 'upperarm02.' + s], (sx * .2, -.32, -1) if not FLOOR[0] else (sx * .30, -.40, -1))
            chain(rig, ['lowerarm01.' + s, 'lowerarm02.' + s], (sx * -.12, -1, -.3) if not FLOOR[0] else (sx * (.10 if s == 'L' else -.45), -1, -.42))
        else:
            # Feet under the hips, not planted wide.
            chain(rig, ['upperleg01.' + s, 'upperleg02.' + s, 'lowerleg01.' + s, 'lowerleg02.' + s], (sx * .018, 0, -1))
            chain(rig, ['upperarm01.' + s, 'upperarm02.' + s], (sx * .14, .02, -1))
            chain(rig, ['lowerarm01.' + s, 'lowerarm02.' + s], (sx * .05, -.2, -1))
        aim(rig, 'wrist.' + s, (sx * .03, -.1 if not seated else -1, -1 if not seated else -.45))
    # Relaxed, slightly curled fingers instead of a flat splayed hand.
    for s in 'LR':
        for f in range(1, 6):
            for j in range(1, 4):
                pb = rig.pose.bones.get('finger%d-%d.%s' % (f, j, s))
                if pb is None: continue
                pb.rotation_mode = 'XYZ'
                pb.rotation_euler.x += CURL * (.25 if f == 1 else (.35 if j == 1 else .5))
        bpy.context.view_layer.update()
    if p.get('phone'):
        chain(rig, ['upperarm01.R', 'upperarm02.R'], (-.1, -.38, -1))
        chain(rig, ['lowerarm01.R', 'lowerarm02.R'], (.45, -.75, .55))
        aim(rig, 'wrist.R', (.3, -.8, .5))
    if seated:
        for s, sx in [('L', L), ('R', R)]:
            if FLOOR[0]:
                # Knees out and low, each shin drawn in under the other thigh.
                chain(rig, ['upperleg01.' + s, 'upperleg02.' + s], (sx * .92, -.80, .06))
                chain(rig, ['lowerleg01.' + s, 'lowerleg02.' + s], (-sx * .95, -.10 - (.24 if s == 'L' else 0), -.09))
                aim(rig, 'foot.' + s, (-sx * .8, -.5, -.3)); continue
            chain(rig, ['upperleg01.' + s, 'upperleg02.' + s], (sx * .08, -1, -.08))
            chain(rig, ['lowerleg01.' + s, 'lowerleg02.' + s], (sx * .02, -.12, -1))
            aim(rig, 'foot.' + s, (sx * .05, -1, -.25))

def place(rig, body, region, seated, knee, hip):
    """Seat contact (or feet) on the floor plan the old figures used."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg); me = ev.to_mesh()
    co = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    rest = [REST_MW.get(body.name, body.matrix_world) @ v.co for v in body.data.vertices]
    if seated:
        thigh = [c for c, r, q in zip(co, region, rest) if r in ['legL', 'legR'] and knee + .05 < q.z < hip]
        bottom = min(c.z for c in thigh)
        back = max(c.y for c, r in zip(co, region) if r == 'torso')
        delta = Vector((0, SEAT_BACK - back, (SEAT_Z if not FLOOR[0] else .012) - (bottom if not FLOOR[0] else min(c.z for c in co))))
    else:
        delta = Vector((0, 0, -min(c.z for c in co)))
    rig.location += delta
    bpy.context.view_layer.update()

def settle_feet(rig, body, region):
    """Tilt shins forward until the soles touch, never below the floor."""
    for step in range(14):
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get(); ev = body.evaluated_get(dg); me = ev.to_mesh()
        low = min((ev.matrix_world @ v.co).z for v, r in zip(me.vertices, region) if r in ['legL', 'legR'])
        ev.to_mesh_clear()
        print('PAX_FEET', step, round(low, 3), flush=True)
        if low >= -.005: return low
        t = .12 + .06 * (step + 1)
        for s, sx in [('L', 1), ('R', -1)]:
            chain(rig, ['lowerleg01.' + s, 'lowerleg02.' + s], (sx * .02, -t, -1))
            aim(rig, 'foot.' + s, (sx * .05, -1, -.25))
    return low

# ---------------------------------------------------------------- materials for baking
def tint_skin(body, p):
    for mat in body.data.materials:
        if mat is None or not mat.use_nodes: continue
        # Palms and soles are far lighter than the rest in these skins: after the gain they
        # came out near white (a pale mitten of a hand). Nothing is lighter than 1.3 x the tone.
        recolour(mat, gain_for(mat, p['tone']), cap=tuple(min(1.0, v * 1.3) for v in srgb(p['tone'])))

def gain_for(mat, tone):
    img = next((n.image for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image), None)
    if img is None: return (1, 1, 1)
    px = np.array(img.pixels[:]).reshape(-1, 4)[::97, :3]
    keep = px[(px.sum(1) > .15)]
    mean = np.median(keep, 0) if len(keep) else np.ones(3)
    # Image pixels are sRGB-encoded for 8-bit images; gains are applied in linear.
    lin = mean ** 2.2
    target = np.array(srgb(tone))
    return tuple(np.clip(target / np.maximum(lin, 1e-3), .3, 4))

def recolour(mat, gain=None, hair=None, moustache=None, cap=None, dots=(), strands=False, bald=None, crown=None, scalp=None):
    nt = mat.node_tree; n = nt.nodes; l = nt.links
    bsdf = next((x for x in n if x.type == 'BSDF_PRINCIPLED'), None)
    if bsdf is None or not bsdf.inputs['Base Color'].is_linked: return
    src = bsdf.inputs['Base Color'].links[0].from_socket
    if gain is not None:
        mul = n.new('ShaderNodeMix'); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs['Factor'].default_value = 1
        l.new(src, mul.inputs[6]); mul.inputs[7].default_value = (*gain, 1)
        src = mul.outputs[2]
    if cap is not None:
        dk = n.new('ShaderNodeMix'); dk.data_type = 'RGBA'; dk.blend_type = 'DARKEN'; dk.inputs['Factor'].default_value = 1
        l.new(src, dk.inputs[6]); dk.inputs[7].default_value = (*cap, 1)
        src = dk.outputs[2]
    if hair is not None:
        bw = n.new('ShaderNodeRGBToBW'); l.new(src, bw.inputs[0])
        level = bw.outputs[0]
        if strands:
            # Locks and strands keep their light and dark (it was one flat black cap).
            lv = n.new('ShaderNodeMapRange'); lv.inputs['From Min'].default_value = .08; lv.inputs['From Max'].default_value = .42
            lv.inputs['To Min'].default_value = .1; lv.inputs['To Max'].default_value = .5; lv.clamp = True
            l.new(bw.outputs[0], lv.inputs['Value']); level = lv.outputs['Result']
        mul = n.new('ShaderNodeMix'); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs['Factor'].default_value = 1
        l.new(level, mul.inputs[6]); mul.inputs[7].default_value = (*hair, 1)
        src = mul.outputs[2]
    if (strands or bald is not None or crown is not None) and bsdf.inputs['Alpha'].is_linked:
        # The edge of the hair: fine streaks running down eat into its soft border, so the
        # hairline, the fringe and the nape end in strands and not in one smooth line.
        alpha = bsdf.inputs['Alpha'].links[0].from_socket
        geo = n.new('ShaderNodeNewGeometry')
        if strands:
            mp = n.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (780, 780, 30)
            l.new(geo.outputs['Position'], mp.inputs['Vector'])
            noise = n.new('ShaderNodeTexNoise'); noise.inputs['Scale'].default_value = 1; noise.inputs['Detail'].default_value = 1
            l.new(mp.outputs['Vector'], noise.inputs['Vector'])
            st = n.new('ShaderNodeMapRange'); st.inputs['From Min'].default_value = .36; st.inputs['From Max'].default_value = .64
            st.inputs['To Min'].default_value = .5; st.inputs['To Max'].default_value = 1.0; st.clamp = True
            l.new(noise.outputs['Fac'], st.inputs['Value'])
            # Only where the hair's own alpha is already giving out: the body of the hair stays whole.
            edge = n.new('ShaderNodeMapRange'); edge.inputs['From Min'].default_value = .72; edge.inputs['From Max'].default_value = .96
            edge.inputs['To Min'].default_value = 1; edge.inputs['To Max'].default_value = 0
            l.new(alpha, edge.inputs['Value'])
            eat = n.new('ShaderNodeMix'); eat.data_type = 'FLOAT'; l.new(edge.outputs['Result'], eat.inputs[0]); eat.inputs[2].default_value = 1.0; l.new(st.outputs['Result'], eat.inputs[3])
            am = n.new('ShaderNodeMath'); am.operation = 'MULTIPLY'; l.new(alpha, am.inputs[0]); l.new(eat.outputs[0], am.inputs[1])
            alpha = am.outputs[0]
        if bald is not None:
            # Thin on top: towards a point on the crown the hair is fewer and fewer strands over
            # the scalp (never a hole: the shader's soft edge leaves single hairs of it).
            point, inner, outer = bald
            dist = n.new('ShaderNodeVectorMath'); dist.operation = 'DISTANCE'; dist.inputs[1].default_value = point
            l.new(geo.outputs['Position'], dist.inputs[0])
            th = n.new('ShaderNodeMapRange'); th.inputs['From Min'].default_value = inner; th.inputs['From Max'].default_value = outer
            th.inputs['To Min'].default_value = .18; th.inputs['To Max'].default_value = 1
            l.new(dist.outputs['Value'], th.inputs['Value'])
            mp2 = n.new('ShaderNodeMapping'); mp2.inputs['Scale'].default_value = (1300, 240, 1300)
            l.new(geo.outputs['Position'], mp2.inputs['Vector'])
            fine = n.new('ShaderNodeTexNoise'); fine.inputs['Scale'].default_value = 1; fine.inputs['Detail'].default_value = 0
            l.new(mp2.outputs['Vector'], fine.inputs['Vector'])
            sparse = n.new('ShaderNodeMapRange'); sparse.inputs['From Min'].default_value = .42; sparse.inputs['From Max'].default_value = .62
            sparse.inputs['To Min'].default_value = 0; sparse.inputs['To Max'].default_value = 1.6
            l.new(fine.outputs['Fac'], sparse.inputs['Value'])
            # strands x how much hair is left here, never above the hair's own alpha
            few = n.new('ShaderNodeMath'); few.operation = 'MULTIPLY'; few.use_clamp = True; l.new(sparse.outputs['Result'], few.inputs[0]); l.new(th.outputs['Result'], few.inputs[1])
            keep = n.new('ShaderNodeMath'); keep.operation = 'MAXIMUM'; l.new(few.outputs[0], keep.inputs[0])
            full = n.new('ShaderNodeMapRange'); full.inputs['From Min'].default_value = outer * .8; full.inputs['From Max'].default_value = outer
            full.inputs['To Min'].default_value = 0; full.inputs['To Max'].default_value = 1
            l.new(dist.outputs['Value'], full.inputs['Value']); l.new(full.outputs['Result'], keep.inputs[1])
            bm_ = n.new('ShaderNodeMath'); bm_.operation = 'MULTIPLY'; l.new(alpha, bm_.inputs[0]); l.new(keep.outputs[0], bm_.inputs[1])
            alpha = bm_.outputs[0]
        if crown is not None:
            # Hair drawn back into a ponytail leaves no gap on the crown.
            point, radius = crown
            dist = n.new('ShaderNodeVectorMath'); dist.operation = 'DISTANCE'; dist.inputs[1].default_value = point
            l.new(geo.outputs['Position'], dist.inputs[0])
            fill = n.new('ShaderNodeMapRange'); fill.inputs['From Min'].default_value = radius * .6; fill.inputs['From Max'].default_value = radius
            fill.inputs['To Min'].default_value = 1; fill.inputs['To Max'].default_value = 0
            l.new(dist.outputs['Value'], fill.inputs['Value'])
            mx = n.new('ShaderNodeMath'); mx.operation = 'MAXIMUM'; l.new(alpha, mx.inputs[0]); l.new(fill.outputs['Result'], mx.inputs[1])
            alpha = mx.outputs[0]
        l.new(alpha, bsdf.inputs['Alpha'])
    if scalp is not None:
        # Under the hair the skin is the hair's colour (cropped roots), above the hairline and
        # behind the ears: where the hair's edge thins to strands, or parts, it is dark
        # beneath and not a patch of bare scalp.
        z_front, y_back, z_nape, colour = scalp
        geo = n.new('ShaderNodeNewGeometry'); sep = n.new('ShaderNodeSeparateXYZ'); l.new(geo.outputs['Position'], sep.inputs[0])
        top = n.new('ShaderNodeMapRange'); top.inputs['From Min'].default_value = z_front - .008; top.inputs['From Max'].default_value = z_front + .008
        top.inputs['To Min'].default_value = 0; top.inputs['To Max'].default_value = 1; l.new(sep.outputs[2], top.inputs['Value'])
        behind = n.new('ShaderNodeMapRange'); behind.inputs['From Min'].default_value = y_back - .008; behind.inputs['From Max'].default_value = y_back + .008
        behind.inputs['To Min'].default_value = 1; behind.inputs['To Max'].default_value = 0; l.new(sep.outputs[1], behind.inputs['Value'])
        above = n.new('ShaderNodeMapRange'); above.inputs['From Min'].default_value = z_nape - .008; above.inputs['From Max'].default_value = z_nape + .008
        above.inputs['To Min'].default_value = 0; above.inputs['To Max'].default_value = 1; l.new(sep.outputs[2], above.inputs['Value'])
        back = n.new('ShaderNodeMath'); back.operation = 'MULTIPLY'; l.new(behind.outputs['Result'], back.inputs[0]); l.new(above.outputs['Result'], back.inputs[1])
        either = n.new('ShaderNodeMath'); either.operation = 'MAXIMUM'; l.new(top.outputs['Result'], either.inputs[0]); l.new(back.outputs[0], either.inputs[1])
        amount = n.new('ShaderNodeMath'); amount.operation = 'MULTIPLY'; amount.inputs[1].default_value = .92; l.new(either.outputs[0], amount.inputs[0])
        mix = n.new('ShaderNodeMix'); mix.data_type = 'RGBA'; l.new(amount.outputs[0], mix.inputs['Factor'])
        l.new(src, mix.inputs[6]); mix.inputs[7].default_value = (*colour, 1)
        src = mix.outputs[2]
    for point, radius, colour in dots:
        # A round mark on the skin (a pottu), from its place in the finished figure.
        geo = n.new('ShaderNodeNewGeometry')
        dist = n.new('ShaderNodeVectorMath'); dist.operation = 'DISTANCE'; dist.inputs[1].default_value = point
        l.new(geo.outputs['Position'], dist.inputs[0])
        r = n.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = radius * .8; r.inputs['From Max'].default_value = radius * 1.1
        r.inputs['To Min'].default_value = 1; r.inputs['To Max'].default_value = 0; l.new(dist.outputs['Value'], r.inputs['Value'])
        mix = n.new('ShaderNodeMix'); mix.data_type = 'RGBA'; l.new(r.outputs['Result'], mix.inputs['Factor'])
        l.new(src, mix.inputs[6]); mix.inputs[7].default_value = (*srgb(colour), 1)
        src = mix.outputs[2]
    if moustache is not None:
        # Dark upper-lip hair painted from object-space position.
        geo = n.new('ShaderNodeNewGeometry'); sep = n.new('ShaderNodeSeparateXYZ'); l.new(geo.outputs['Position'], sep.inputs[0])
        cx, cz, front = moustache[:3]
        def win(axis, c, half, soft):
            a = n.new('ShaderNodeMath'); a.operation = 'SUBTRACT'; a.inputs[1].default_value = c; l.new(sep.outputs[axis], a.inputs[0])
            b = n.new('ShaderNodeMath'); b.operation = 'ABSOLUTE'; l.new(a.outputs[0], b.inputs[0])
            r = n.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = half; r.inputs['From Max'].default_value = half + soft
            r.inputs['To Min'].default_value = 1; r.inputs['To Max'].default_value = 0; l.new(b.outputs[0], r.inputs['Value'])
            return r.outputs['Result']
        # Full over the lip, drooping and thinning to the corners of the mouth.
        half = moustache[4] if len(moustache) > 4 else .0035
        ax = n.new('ShaderNodeMath'); ax.operation = 'ABSOLUTE'; l.new(sep.outputs[0], ax.inputs[0])
        hup = n.new('ShaderNodeVectorMath'); hup.operation = 'DOT_PRODUCT'; hup.inputs[1].default_value = moustache[5] if len(moustache) > 5 else (0, 0, 1)
        l.new(geo.outputs['Position'], hup.inputs[0])
        droop = n.new('ShaderNodeMath'); droop.operation = 'MULTIPLY_ADD'; droop.inputs[1].default_value = .22; l.new(ax.outputs[0], droop.inputs[0]); l.new(hup.outputs['Value'], droop.inputs[2])
        fx = win(0, 0, .021, .009)
        dz = n.new('ShaderNodeMath'); dz.operation = 'SUBTRACT'; dz.inputs[1].default_value = cz; l.new(droop.outputs[0], dz.inputs[0])
        az = n.new('ShaderNodeMath'); az.operation = 'ABSOLUTE'; l.new(dz.outputs[0], az.inputs[0])
        rz = n.new('ShaderNodeMapRange'); rz.inputs['From Min'].default_value = half * .55; rz.inputs['From Max'].default_value = half * 1.25
        rz.inputs['To Min'].default_value = 1; rz.inputs['To Max'].default_value = 0; l.new(az.outputs[0], rz.inputs['Value'])
        fz = rz.outputs['Result']
        fy = n.new('ShaderNodeMath'); fy.operation = 'GREATER_THAN'; fy.inputs[1].default_value = front; l.new(sep.outputs[1], fy.inputs[0])
        m1 = n.new('ShaderNodeMath'); m1.operation = 'MULTIPLY'; l.new(fx, m1.inputs[0]); l.new(fz, m1.inputs[1])
        m2 = n.new('ShaderNodeMath'); m2.operation = 'MULTIPLY'; l.new(m1.outputs[0], m2.inputs[0]); l.new(fy.outputs[0], m2.inputs[1])
        # Hairs, not paint: streaks down it let a little skin through.
        mp = n.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1100, 300, 260)
        l.new(geo.outputs['Position'], mp.inputs['Vector'])
        hn = n.new('ShaderNodeTexNoise'); hn.inputs['Scale'].default_value = 1; hn.inputs['Detail'].default_value = 1
        l.new(mp.outputs['Vector'], hn.inputs['Vector'])
        hr = n.new('ShaderNodeMapRange'); hr.inputs['From Min'].default_value = .3; hr.inputs['From Max'].default_value = .62
        hr.inputs['To Min'].default_value = .8; hr.inputs['To Max'].default_value = 1.0
        l.new(hn.outputs['Fac'], hr.inputs['Value'])
        m3 = n.new('ShaderNodeMath'); m3.operation = 'MULTIPLY'; l.new(hr.outputs['Result'], m3.inputs[1]); l.new(m2.outputs[0], m3.inputs[0])
        mix = n.new('ShaderNodeMix'); mix.data_type = 'RGBA'; l.new(m3.outputs[0], mix.inputs['Factor'])
        l.new(src, mix.inputs[6]); mix.inputs[7].default_value = (*moustache[3], 1)
        src = mix.outputs[2]
    l.new(src, bsdf.inputs['Base Color'])

HAIR = {'black': (.05, .04, .032), 'grey': (.55, .54, .52), 'salt': (.2, .19, .18)}

def eyes_brown(eye_obj):
    """Dark brown eyes: the stock brown iris reads red at a few metres and the veined white
    reads pink. Whites become a quiet off-white, the iris nearly black-brown with a darker
    rim, and each eye gets a small catch-light beside the pupil."""
    path = AS.find_asset_absolute_path('brown_eye.png', asset_subdir='eyes/materials') or str(Path(AS.find_asset_absolute_path('brown.mhmat', asset_subdir='eyes/materials')).parent / 'brown_eye.png')
    img = bpy.data.images.get('eye_dark')
    if img is None:
        src = bpy.data.images.load(path, check_existing=True)
        w, h = src.size
        px = np.array(src.pixels[:], dtype=np.float32).reshape(h, w, 4)
        rgb = px[..., :3]; lum = rgb @ np.array([.3, .5, .2], dtype=np.float32)
        iris = ((rgb[..., 0] > rgb[..., 1] * 1.3) & (lum < .5)) | (lum < .14)
        white = np.clip(lum / .74, .72, 1.04)[..., None] * np.array([.79, .77, .74], dtype=np.float32)
        dark = np.clip(lum / .22, .25, 1.5)[..., None] * np.array([.2, .125, .08], dtype=np.float32)
        out = np.where(iris[..., None], dark, white)
        ys, xs = np.nonzero(iris)
        if len(xs):
            first = xs - ys > np.median(xs - ys)
            yy, xx = np.mgrid[0:h, 0:w]
            for pick in (first, ~first):
                if not pick.any(): continue
                cx, cy = xs[pick].mean(), ys[pick].mean(); r = math.sqrt(pick.sum() / math.pi)
                # A darker ring round the iris, then the catch-light up and to one side of the pupil.
                d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
                ring = np.clip(1 - np.abs(d - r * .97) / (r * .08), 0, 1)[..., None]
                out = out * (1 - .4 * ring)
                glint = np.exp(-(((xx - (cx - r * .3)) ** 2 + (yy - (cy + r * .32)) ** 2) / (r * .25) ** 2))[..., None]
                out = out * (1 - glint) + np.array([.96, .96, .94], dtype=np.float32) * glint
        px[..., :3] = out
        img = bpy.data.images.new('eye_dark', w, h, alpha=True)
        img.pixels[:] = px.ravel()
    for mat in eye_obj.data.materials:
        for node in mat.node_tree.nodes:
            if node.type == 'TEX_IMAGE' and node.image and 'eye' in node.image.name.lower():
                node.image = img

def bolder(mat, radius, gain=2.2):
    """Grows the drawn hairs of an eyebrow (alpha) by `radius` pixels: the stock brows are a
    pencil line that the atlas loses altogether."""
    for node in mat.node_tree.nodes:
        if node.type != 'TEX_IMAGE' or node.image is None: continue
        src = node.image; w, h = src.size
        if w * h == 0: continue
        px = np.array(src.pixels[:], dtype=np.float32).reshape(h, w, 4)
        a = px[..., 3].copy()
        if a.min() > .98: a = 1 - px[..., :3].mean(2)      # no alpha: dark strokes on white
        for _ in range(radius):
            g = a.copy()
            g[1:, :] = np.maximum(g[1:, :], a[:-1, :]); g[:-1, :] = np.maximum(g[:-1, :], a[1:, :])
            g[:, 1:] = np.maximum(g[:, 1:], a[:, :-1]); g[:, :-1] = np.maximum(g[:, :-1], a[:, 1:])
            a = g * .97
        px[..., 3] = np.clip(a * gain, 0, 1)
        px[..., :3] = 1.0      # (the strokes are black on black: the hair colour could not tint them)
        img = bpy.data.images.new(src.name + '_bold', w, h, alpha=True)
        img.pixels[:] = px.ravel()
        node.image = img

def widen_brows(part, k):
    """The stock eyebrow is a ribbon two millimetres high: a pencil line. Each side is made
    `k` times as high about its own middle line (and stays on the slope of the brow)."""
    w = part.matrix_world; inv = w.inverted()
    at = [w @ v.co for v in part.data.vertices]
    for i, q in enumerate(at):
        near = [o for o in at if (o.x > 0) == (q.x > 0) and abs(o.x - q.x) < .0045]
        cz = sum(o.z for o in near) / len(near); cy = sum(o.y for o in near) / len(near)
        part.data.vertices[i].co = inv @ Vector((q.x, cy + (q.y - cy) * k - .0008, cz + (q.z - cz) * k))
    part.data.update()

def posed_points(ob):
    dg = bpy.context.evaluated_depsgraph_get(); ev = ob.evaluated_get(dg); me = ev.to_mesh()
    pts = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return pts

def face_landmarks(pts, region, J, up):
    """Where things are on the posed face (front is -Y here), read off the profile down its
    middle in the head's own frame (`up` along the head, `fwd` out of the face; the head is
    seldom held plumb): nose tip, foot of the nose, top of the upper lip, the ears.
    `h` values are heights along `up` from the world origin, as the bake's paint uses them."""
    head = [q for q, r in zip(pts, region) if r == 'head' and q.z > J['neck'].z + .03]
    up = Vector((0, up.y, up.z)).normalized()
    fwd = Vector((0, -up.z, up.y))
    if fwd.y > 0: fwd = -fwd
    hs = [q.dot(up) for q in head]; lo = min(hs); hi = max(hs); H = hi - lo
    prof = {}; where = {}
    for q in head:
        if abs(q.x) > .007: continue
        k = round(q.dot(up) / .002)
        if k not in prof or q.dot(fwd) > prof[k]: prof[k] = q.dot(fwd); where[k] = q
    keys = sorted(prof)
    near = lambda h: min(keys, key=lambda k: abs(k * .002 - h))
    mid = [k for k in keys if lo + .25 * H < k * .002 < lo + .7 * H]
    tip = max(mid, key=lambda k: prof[k])
    sm = lambda k: (prof.get(k - 1, prof[k]) + prof[k] + prof.get(k + 1, prof[k])) / 3
    # Down from the tip: the profile falls back to the foot of the nose, comes forward to the
    # upper lip, falls back into the mouth.
    sub = tip - 7
    for k in range(tip - 3, tip - 16, -1):
        if k - 1 in prof and k in prof and sm(k - 1) > sm(k) + .0002: sub = k; break
    lip = sub - 6
    for k in range(sub - 2, sub - 14, -1):
        if k - 1 in prof and k in prof and sm(k - 1) < sm(k) - .0002: lip = k; break
    out = dict(tip_h=tip * .002, sub_h=sub * .002, lip_h=lip * .002, lip_f=prof[lip], up=up, fwd=fwd, top=max(q.z for q in head), ears={},
        at=lambda h: where[near(h)], tip=where[tip])
    for s in (1, -1):
        side = [q for q in head if q.x * s > 0 and out['sub_h'] - .03 < q.dot(up) < out['tip_h'] + .06]
        if not side: continue
        far = max(abs(q.x) for q in side)
        ear = [q for q in side if abs(q.x) > far - .016]
        ey = sum(q.y for q in ear) / len(ear)
        ear = [q for q in side if abs(q.x) > far - .024 and abs(q.y - ey) < .028]
        low = sorted(ear, key=lambda q: q.z)[:4]
        out['ears'][s] = dict(lobe=sum(low, Vector()) / len(low), y=ey, x=far * s, top=max(q.z for q in ear))
    print('PAX_FACE', 'tip', round(out['tip_h'], 4), 'sub', round(out['sub_h'], 4), 'lip', round(out['lip_h'], 4), 'up', tuple(round(v, 3) for v in up), 'head', round(lo, 3), round(hi, 3), flush=True)
    return out

def solid(name, verts, faces, colour):
    me = bpy.data.meshes.new(name); ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        try: bm.faces.new([vs[i] for i in f])
        except ValueError: pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me); bm.free()
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*srgb(colour), 1)
    me.materials.append(mat)
    return ob

def beam(name, a, b, width, height, colour, up=Vector((0, 0, 1))):
    """A bar of rectangular section from a to b."""
    a = Vector(a); b = Vector(b); t = (b - a).normalized()
    w = t.cross(up); w = w.normalized() if w.length > 1e-5 else Vector((1, 0, 0))
    h = w.cross(t).normalized()
    c = [a + w * sx * width / 2 + h * sz * height / 2 for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    d = [q + (b - a) for q in c]
    return solid(name, c + d, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], colour)

def ribbon(name, points, width, thick, colour, centre):
    """A strap along a path, lying on the body: flat side towards `centre(point)`."""
    pts = [Vector(q) for q in points]
    for _ in range(2):   # round the corners
        nxt = [pts[0]]
        for a, b in zip(pts, pts[1:]): nxt += [a.lerp(b, .25), a.lerp(b, .75)]
        pts = nxt + [pts[-1]]
    verts = []; faces = []
    for i, q in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        r = q - centre(q); r = (r - t * r.dot(t)).normalized()
        w = t.cross(r).normalized()
        verts += [q - w * width / 2, q + w * width / 2, q + w * width / 2 + r * thick, q - w * width / 2 + r * thick]
        if i:
            o = (i - 1) * 4
            faces += [(o + k, o + (k + 1) % 4, o + 4 + (k + 1) % 4, o + 4 + k) for k in range(4)]
    return solid(name, verts, faces, colour)

def spectacles(eyes, face, colour=(26, 24, 24)):
    """Frames on the nose and ears (front is -Y): two rims, a bridge, two sides. No lenses."""
    out = []
    left = [q for q in eyes if q.x > 0]; right = [q for q in eyes if q.x <= 0]
    if len(left) < 4 or len(right) < 4 or len(face['ears']) < 2: return out
    centres = [sum(g, Vector()) / len(g) for g in (left, right)]
    eye_front = min(q.y for q in eyes); ez = (centres[0].z + centres[1].z) / 2
    yf = min(eye_front - .009, face['at'](Vector((0, eyes[0].y, ez + .004)).dot(face['up'])).y - .004)
    rx, rz, t, depth, n = .0235, .0185, .0026, .0035, 16
    for c in centres:
        verts = []; faces = []
        cx = c.x * 1.04
        for i in range(n):
            a = math.tau * i / n
            ux = math.copysign(abs(math.cos(a)) ** .72, math.cos(a)); uz = math.copysign(abs(math.sin(a)) ** .72, math.sin(a))
            for grow in (t / 2, -t / 2):
                for y in (yf, yf + depth):
                    verts.append(Vector((cx + ux * (rx + grow), y, ez - .002 + uz * (rz + grow))))
        for i in range(n):
            o = i * 4; q = ((i + 1) % n) * 4
            faces += [(o, q, q + 2, o + 2), (o + 1, o + 3, q + 3, q + 1), (o, o + 1, q + 1, q), (o + 2, q + 2, q + 3, o + 3)]
        out.append(solid('rim', verts, faces, colour))
        s = 1 if c.x > 0 else -1
        ear = face['ears'][s]
        hinge = Vector((cx + s * (rx + .001), yf + depth / 2, ez + .006))
        out.append(beam('side', hinge, Vector((ear['x'] - s * .012, ear['y'] + .006, ez + .008)), .0045, .0022, colour, Vector((s, 0, 0))))
    bx = abs(centres[0].x * 1.04) - rx
    out.append(beam('bridge', Vector((-bx, yf + depth / 2, ez + .005)), Vector((bx, yf + depth / 2, ez + .005)), .003, .004, colour, Vector((0, 0, 1))))
    return out

def folded_paper(J):
    """A newspaper folded long, in the right hand: some people fan themselves with it
    (the shader gives it to them and moves the arm)."""
    wr = J['wristR']; d = (wr - J['elbowR']).normalized()
    grip = wr + d * .075
    x = Vector((1, 0, 0))
    flat = d.cross(x).normalized()
    out = [beam('paper', grip - d * .035 + flat * .012, grip + d * .17 + flat * .012, .007, .105, (196, 191, 176), x)]
    for k, shade in ((.04, (120, 118, 112)), (.085, (160, 158, 150)), (.125, (150, 148, 142))):
        out.append(beam('paper_print', grip + d * k + flat * .0165, grip + d * (k + .028) + flat * .0165, .002, .085, shade, x))
    return out

def shoulder_towel(torso, J, depth):
    """A thorthu over the left shoulder, as half the men in a mundu carry one: a band of thin
    white cotton from the chest over the shoulder and down the back, a coloured line near
    each end. (Some have it: the shader picks them.)"""
    sh = J['shoulderL']; front, back = depth
    x = sh.x * .66
    mid_y = (front + back) / 2
    gap = .03     # over the shirt
    path = [on_front(torso, x, sh.z - d, gap, front, .04) for d in (.3, .24, .18, .12, .06)] + list(reversed(over_shoulder(torso, x, gap - .006, sh.z))) + [on_back(torso, x, sh.z - d, gap, back, .04) for d in (.05, .1, .15, .2, .25)]
    centre = lambda q: Vector((q.x * .25, mid_y, min(q.z, sh.z - .08)))
    out = [ribbon('towel', path, .115, .005, (236, 234, 224), centre)]
    for a, b in ((0, 1), (len(path) - 1, len(path) - 2)):
        p0 = path[a].lerp(path[b], .3); p1 = path[a].lerp(path[b], .55)
        out.append(ribbon('towel_line', [p0, p1], .117, .0065, (150, 44, 40), centre))
    return out

def jasmine(hair_pts, colour=(232, 224, 196)):
    """A short garland of jasmine tucked in where the plait begins: three close rows of small
    buds, a centimetre each, a little yellowed."""
    top = max(q.z for q in hair_pts)
    upper = [q for q in hair_pts if q.z > top - .12]
    mid_y = sum(q.y for q in upper) / max(1, len(upper))
    me = bpy.data.meshes.new('jasmine'); ob = bpy.data.objects.new('jasmine', me); bpy.context.collection.objects.link(ob)
    bm = bmesh.new()
    count = 0
    for row in range(3):
        z = top - .175 - row * .009
        band = [q for q in hair_pts if abs(q.z - z) < .012 and q.y > mid_y + .02 and abs(q.x) < .05]
        if len(band) < 6: continue
        for k in range(13):
            x = -.042 + k * .007 + (.0035 if row % 2 else 0)
            near = [q for q in band if abs(q.x - x) < .012]
            if not near: continue
            q = max(near, key=lambda q: q.y)
            h = math.sin(k * 12.9898 + row * 78.233) * 43758.5453; h -= math.floor(h)
            c = Vector((x, q.y + .0015, z + .003 * (h - .5)))
            # A bud: a small double pyramid, longer than it is wide, tipped at random.
            r = .0033; long = .0058
            axis = Vector((h - .5, .6, .8 + .4 * h)).normalized()
            u = axis.cross(Vector((1, 0, 0))).normalized(); v = axis.cross(u)
            ring = [bm.verts.new(c + (u * math.cos(a) + v * math.sin(a)) * r) for a in (0, math.tau / 3, 2 * math.tau / 3)]
            tips = [bm.verts.new(c + axis * long), bm.verts.new(c - axis * long * .6)]
            for i in range(3):
                bm.faces.new((ring[i], ring[(i + 1) % 3], tips[0])); bm.faces.new((ring[(i + 1) % 3], ring[i], tips[1]))
            count += 1
    if count < 8:
        bm.free(); bpy.data.objects.remove(ob); return []
    bm.to_mesh(me); bm.free()
    mat = bpy.data.materials.new('jasmine'); mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*srgb(colour), 1)
    me.materials.append(mat)
    return [ob]

def wristwatch(pts, region, J, seated):
    """A watch on the left wrist: a strap round it and a round-cornered case on its back."""
    wr = J['wristL']; el = J['elbowL']; axis = (wr - el).normalized()
    ring = [q for q, r in zip(pts, region) if r == 'armL' and -.034 < (q - wr).dot(axis) < -.012 and (q - wr).length < .07]
    if len(ring) < 8: return []
    def radial(q):
        r = (q - wr) - axis * (q - wr).dot(axis)
        return r
    band = [q + radial(q).normalized() * .0028 for q in ring if radial(q).length > 1e-4]
    strap = hull('watch_strap', band, (38, 28, 22))
    want = Vector((0, 0, 1)) if seated else Vector((1, -.25, 0))
    out = (want - axis * want.dot(axis)).normalized()
    reach = max(radial(q).dot(out) for q in ring)
    mid = wr - axis * .023 + out * (reach + .0035)
    side = axis.cross(out).normalized()
    pts8 = [mid + axis * a * .014 + side * b * .014 + out * c for a in (-1, 1) for b in (-1, 1) for c in (-.004, .0035)]
    case = hull('watch_case', pts8, (150, 148, 140))
    face8 = [mid + axis * a * .0105 + side * b * .0105 + out * c for a in (-1, 1) for b in (-1, 1) for c in (.003, .0045)]
    dial = hull('watch_dial', face8, (232, 230, 220))
    return [strap, case, dial]

# ---------------------------------------------------------------- merge, reduce, bake
def freeze(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    me.transform(obj.matrix_world)
    out = bpy.data.objects.new(obj.name + '_frozen', me); bpy.context.collection.objects.link(out)
    return out

LIMB = {'legL': .2, 'legR': .4, 'armL': .6, 'armR': .8}
SKIN, HAIRC, FIXED, LOWER, UPPER = 0.0, .25, .5, .75, 1.0
OPTIONAL = .4  # spectacles, a wristwatch: in every figure, drawn by the shader for some people only
BORDER = .56   # a garment's border: fixed colour to the shader, but known as cloth to the reduced meshes
REF = (235, 235, 235)
GARMENT_KEYS = ['shirt', 'kurta', 'sari', 'blouse', 'trousers', 'leggings', 'mundu']

def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a))); return t * t * (3 - 2 * t)

def joints(rig):
    """Posed joint positions (world, before the final turn)."""
    b = bones(rig); o = {}
    for s in 'LR':
        o['hip' + s] = b['upperleg01.' + s][0]; o['knee' + s] = b['lowerleg01.' + s][0]; o['ankle' + s] = b['foot.' + s][0]
        o['shoulder' + s] = b['upperarm01.' + s][0]; o['elbow' + s] = b['lowerarm01.' + s][0]; o['wrist' + s] = b['wrist.' + s][0]
    o['neck'] = b['neck01'][0]; o['head'] = b['head'][0]; o['chest'] = b['spine02'][0]
    return o

def limb_tag(region, co, J):
    """G limb code, B hip/shoulder weight, A knee/elbow weight of a posed point."""
    if region in ('legL', 'legR'):
        s = region[-1]; hip, knee, ankle = J['hip' + s], J['knee' + s], J['ankle' + s]
        return (LIMB[region], smooth(.0, .16, (co - hip).dot((knee - hip).normalized())), smooth(-.06, .06, (co - knee).dot((ankle - knee).normalized())))
    if region in ('armL', 'armR'):
        s = region[-1]; sh, el, wr = J['shoulder' + s], J['elbow' + s], J['wrist' + s]
        return (LIMB[region], smooth(.08, .36, (co - sh).dot(el - sh) / (el - sh).length_squared), smooth(-.05, .05, (co - el).dot((wr - el).normalized())))
    return (0, 0, 0)

def anim_region(r, raw, q, m):
    """The limb a vertex moves with: `r` as the garments were cut (classify_geo), `raw` by
    deform weights (fingertips lie too far from the arm bones for classify_geo), and
    anything else below the hips with the leg of its side."""
    if r in ('armL', 'armR', 'head'): return r
    if raw in ('armL', 'armR') and q.z < m['chest']: return raw
    if q.z < m['hip'] + .01: return 'legL' if q.x > 0 else 'legR'
    return r

def skirt_tag(co, J, seated):
    if seated: return (1, 0, 0)
    hip = (J['hipL'].z + J['hipR'].z) / 2; knee = (J['kneeL'].z + J['kneeR'].z) / 2
    return (1, smooth(hip + .02, hip - .16, co.z), smooth(knee + .06, knee - .06, co.z))

def is_border(colour, base, least=.03):
    """A garment vertex painted in another hue than the garment (kasavu, sari border)."""
    a = np.array(colour[:3]) + 1e-4; b = np.array(srgb(base)) + 1e-4
    return float(np.abs(a / a.sum() - b / b.sum()).max()) > least

def retag(ob, src, prefer_cloth=False):
    """Vertex data from the nearest tagged source vertex: decimation would blend limb codes.
    Where two sources share a place (the two sides of a border line) the one nearer the
    blended value the vertex carries now wins, so a border keeps its side."""
    from mathutils.kdtree import KDTree
    tree = KDTree(len(src))
    for i, (co, _) in enumerate(src): tree.insert(co, i)
    tree.balance()
    attr = ob.data.color_attributes.get('Col')
    had = attr is not None
    if not had: attr = ob.data.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
    for i, v in enumerate(ob.data.vertices):
        near = tree.find_n(v.co, 4)
        best = near[0][1]
        if had and len(near) > 1:
            # Among the nearest few, the one whose surface kind is closest to the blend here.
            now = attr.data[i].color[0]
            close = [n for n in near if n[2] < near[0][2] + .012]
            best = min(close, key=lambda n: (abs(src[n[1]][1][0] - now) > .13, n[2]))[1]
            # A reduced mesh's big triangles reach across border lines: untinted light
            # cloth would show as white specks,
            # so a border vertex takes the garment's own kind when cloth is near.
            if prefer_cloth and abs(src[best][1][0] - BORDER) < .02:
                cloth = [n for n in tree.find_n(v.co, 12) if src[n[1]][1][0] > .7 and n[2] < .06]
                if cloth: best = cloth[0][1]
        attr.data[i].color = src[best][1]

def write_tags(ob, src):
    attr = ob.data.color_attributes.get('Col') or ob.data.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
    for i, (_, colour) in enumerate(src): attr.data[i].color = colour

def reduce(ob, target, protect=False, keep=None):
    """Collapse to about `target` triangles; `protect` keeps open edges (cuffs, hems,
    necklines, border lines) from being eaten into a saw edge."""
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if tris > target:
        md = ob.modifiers.new('reduce', 'DECIMATE'); md.ratio = target / tris; md.use_collapse_triangulate = True
        if protect:
            bm = bmesh.new(); bm.from_mesh(ob.data)
            edge = [v.index for v in bm.verts if v.is_boundary]
            bm.free()
            # The modifier collapses high weights first: everything 1, open edges 0.
            group = ob.vertex_groups.new(name='keep_edges')
            group.add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')
            if keep:
                # Hands and faces are looked at: they give up far fewer of their triangles.
                for i, v in enumerate(ob.data.vertices):
                    k = keep(v.co)
                    if k < 1: group.add([i], k, 'REPLACE')
            if edge: group.add(edge, 0.0, 'REPLACE')
            md.vertex_group = group.name; md.vertex_group_factor = 20.0
        apply_modifiers(ob)

def build(key, seated, preview=None):
    clear()
    # Garments are baked in one light neutral; the shader gives each person a colour from the
    # figure's palette (game/passenger_figures.gd). The colours in PEOPLE are the palette's first.
    p = dict(PEOPLE[key])
    worn = {k: p[k] for k in GARMENT_KEYS if k in p}
    for k in worn: p[k] = REF
    p['_seated'] = seated
    upper = worn.get('shirt') or worn.get('kurta') or worn.get('sari'); lower = worn.get('mundu') or worn.get('trousers') or worn.get('leggings') or upper
    name = ('pax_floor_' if FLOOR[0] else 'pax_seated_' if seated else 'pax_') + key
    base, rig, parts = make_person(key, p)
    if parts[1] is not None: widen_brows(parts[1], p.get('brow', 2.3 if p['gender'] > .5 else 1.35))
    body = rest_body(base, rig)
    if p.get('crown'):
        w_ = body.matrix_world; inv_ = w_.inverted()
        top_ = max((w_ @ v.co).z for v in body.data.vertices)
        for v in body.data.vertices:
            q = w_ @ v.co
            if q.z > top_ - .06:
                q.z -= .012 * smooth(top_ - .06, top_ - .02, q.z); v.co = inv_ @ q
    m = measure(rig)
    TIPS[:] = [min((body.matrix_world @ v.co for v in body.data.vertices), key=lambda q: (q - t[1]).length) for t in m['breast'].values()]
    region = classify_geo(body, m)
    ghost = body.copy(); ghost.data = body.data.copy(); bpy.context.collection.objects.link(ghost)
    ghost_region = list(region)
    soften_body(body, m)
    # (As if in a bodice or a vest: nothing points through the cloth.)
    bridge(body, m['waist'], m['neck'] - .06, .24, .8, .9, 3.6 if p['gender'] < .5 else 2.6, .025, lambda i: region[i] == 'torso', .02)
    garments, covers = outfit(key, p, body, region, rig, m)
    if p['outfit'] in ['shirt_mundu', 'sari']: covers.append(lambda co, r: r in ['legL', 'legR', 'torso'] and m['ankle'] + (.08 if seated else .03) < co.z < m['hip'] - .02)
    if p['outfit'] in ['shirt_mundu', 'shirt_trousers', 'tee_jeans', 'sari'] and not seated:
        covers.append(lambda co, r: r in ['legL', 'legR', 'torso'] and m['hip'] - .04 < co.z < m['waist'] - (.05 if p['outfit'] == 'sari' else .01))
    cover_body(body, region, covers)
    region = classify_geo(body, m)
    bind(body, rig); bind(ghost, rig)
    for g in garments: bind(g, rig)
    pose(rig, p, seated, m)
    place(rig, ghost, ghost_region, seated, m['knee'], m['hip'])
    if seated and not FLOOR[0]:
        settle_feet(rig, ghost, ghost_region)
    if not seated:
        rig.location.z += SOLE; bpy.context.view_layer.update()
    skirts = drapes(key, p, ghost, ghost_region, m, seated, garments)
    footwear = sandals(ghost, ghost_region, m, seated)
    # Chest front and back (posed), for what is worn on the back.
    chest_pts = [q for q in leg_points(ghost, ghost_region, m, m['chest'] - .04, m['chest'] + .1) if abs(q.x) < .1]
    depth = (min(q.y for q in chest_pts), max(q.y for q in chest_pts)) if chest_pts else (-.1, .1)
    J = joints(rig)
    pivots = walk_pivots(J)
    ghost_pts = posed_points(ghost)
    head_bone = bones(rig)['head']
    face = face_landmarks(ghost_pts, ghost_region, J, head_bone[1] - head_bone[0])
    face_mid_y = sum(q.y for q, r in zip(ghost_pts, ghost_region) if r == 'head') / max(1, sum(1 for r in ghost_region if r == 'head'))
    eye_pts = posed_points(parts[0]) if parts[0] is not None else []
    brow_pts = posed_points(parts[1]) if parts[1] is not None else []
    hair_pts = posed_points(parts[2]) if parts[2] is not None else []
    torso_pts = [q for q, r in zip(ghost_pts, ghost_region) if r == 'torso' or (r in ('armL', 'armR') and q.z > J['chest'].z)]
    if p['outfit'] == 'sari':
        # (Sitting, the trunk is lower by as much as the hips are.)
        at_ = dict(m); low = (J['hipL'].z + J['hipR'].z) / 2 - m['hip'] if seated else 0.0
        at_['hip'] += low; at_['waist'] += low
        cloth_pts = [q for g in garments for q, r in zip(posed_points(g), classify_geo(g, m)) if r == 'torso']
        trunk = [q for q, r in zip(ghost_pts, ghost_region) if r == 'torso'] + cloth_pts
        if seated: trunk = [q for q in trunk if q.z > at_['waist'] - .05 and q.y > depth[0] - .03]   # (not the lap)
        front_, p['_line'] = sari_front(trunk, J, at_, p['sari'], p['border'])
        torso_pts += posed_points(front_)
        skirts.append(front_)
        skirts.append(pallu_tail(torso_pts + cloth_pts, [q for g in skirts for q in posed_points(g)], J, at_, depth, p['sari'], p['border'], at_['hip'] + (.03 if seated else -.2)))
    extras = [(ob, OPTIONAL, 0) for ob in spectacles(eye_pts, face)] + [(ob, OPTIONAL, LIMB['armL']) for ob in wristwatch(ghost_pts, ghost_region, J, seated)]
    if not p.get('phone'):
        extras += [(ob, OPTIONAL, LIMB['armR']) for ob in folded_paper(J)]
    if p['outfit'] == 'shirt_mundu':
        # (Marked with the left leg's code, which nothing optional else uses: the shader knows it as the towel.)
        extras += [(ob, OPTIONAL, LIMB['legL']) for ob in shoulder_towel(torso_pts, J, depth)]
    if p.get('jasmine') and hair_pts:
        extras += [(ob, FIXED, 0) for ob in jasmine(hair_pts)]
    if p.get('earrings'):
        for s_ in face['ears']:
            lobe = face['ears'][s_]['lobe']
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=.0036, location=lobe + Vector((s_ * .0025, -.001, .001)))
            stud = bpy.context.active_object; stud.name = 'stud'
            gold = bpy.data.materials.new('gold'); gold.use_nodes = True
            gold.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*srgb((224, 178, 62)), 1)
            stud.data.materials.append(gold)
            extras.append((stud, FIXED, 0))
    bpy.data.objects.remove(ghost, do_unlink=True)
    # Materials for the bake.
    tint_skin(body, p)
    # Marks on the skin, at their places in the finished figure (after the final half turn: front = +Y).
    dots = []
    if p.get('pottu') and brow_pts:
        brow = sum(brow_pts, Vector()) / len(brow_pts)
        spot = face['at'](brow.dot(face['up']) + .006)
        dots.append(((-spot.x, -spot.y, spot.z), p['pottu'][1], p['pottu'][0]))
    tash = None
    if p.get('moustache'):
        # From the foot of the nose to the top of the lip.
        # (Heights along the head's own axis, which the half turn leaves as (0, -up.y, up.z).)
        tash = (0, (face['sub_h'] + face['lip_h']) / 2 + .001, -face['at'](face['lip_h']).y - .03, (.15, .15, .16) if p['hair_colour'] == 'grey' else tuple(v * .75 for v in HAIR[p['hair_colour']]), (face['sub_h'] - face['lip_h']) / 2 + .0008, (0, -face['up'].y, face['up'].z))
    scalp = None
    # (Tried and left off: with a cap under the hair it only drew a grey band along the hairline.)
    if p.get('paint_scalp') and brow_pts and len(face['ears']) == 2 and not p.get('thin'):
        brow_z = sum(q.z for q in brow_pts) / len(brow_pts)
        ear_y = sum(e['y'] for e in face['ears'].values()) / 2; lobe_z = sum(e['lobe'].z for e in face['ears'].values()) / 2
        scalp = (brow_z + p.get('hairline', .5) * (face['top'] - brow_z), -(ear_y + .016), lobe_z + .012, tuple(v * 1.6 for v in HAIR[p['hair_colour']]))
    print('PAX_SCALP', scalp, len(brow_pts), list(face['ears'].keys()), [m_.name for m_ in body.data.materials if m_], flush=True)
    for mat in body.data.materials:
        if mat and (tash or dots or scalp): recolour(mat, moustache=tash, dots=dots, scalp=scalp)
    bald = None
    if p.get('thin') and hair_pts:
        top = max(q.z for q in hair_pts); crown = [q for q in hair_pts if q.z > top - .03]
        cx = sum(q.x for q in crown) / len(crown); cy = sum(q.y for q in crown) / len(crown)
        bald = ((-cx, -(cy + .025), top - .006), .02, .085)
    crown = None
    if p.get('crown') and hair_pts:
        top = max(q.z for q in hair_pts); high = [q for q in hair_pts if q.z > top - .03]
        crown = ((-sum(q.x for q in high) / len(high), -sum(q.y for q in high) / len(high), top - .01), .075)
    if parts[0] is not None: eyes_brown(parts[0])
    for part in parts:
        if part is None: continue
        kind = part.get('mpfb_asset_type', '') if hasattr(part, 'get') else ''
        for mat in part.data.materials:
            if mat is None: continue
            lname = (part.name + mat.name).lower()
            if 'eyebrow' in lname:
                bolder(mat, 2 if p['gender'] > .5 else 1)
                recolour(mat, hair=HAIR['black' if p['hair_colour'] == 'salt' else p['hair_colour']])
            elif any(h in lname for h in ['short0', 'braid', 'ponytail', 'bob', 'long', 'afro']):
                recolour(mat, hair=HAIR[p['hair_colour']], strands=True, bald=bald, crown=crown)

    phone = None
    if p.get('phone'):
        b = bones(rig)['wrist.R']
        d = (b[1] - b[0]).normalized()
        bpy.ops.mesh.primitive_cube_add(size=1)
        phone = bpy.context.active_object; phone.scale = (.072, .008, .148)
        phone.location = b[1] + d * .045 + Vector((0, 0, .02))
        phone.rotation_euler = (math.radians(-60), 0, math.radians(-15))
        pm = bpy.data.materials.new('phone'); pm.use_nodes = True
        pm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.01, .012, .014, 1)
        phone.data.materials.append(pm)
    if preview:
        render_preview(preview / (name + '.png'), seated)
        b = bones(rig)
        chest_ = (b['neck01'][0] + b['spine03'][0]) / 2
        render_preview(preview / (name + '_close.png'), seated, chest_ + Vector((0, 0, .02)), Vector((.25, -1.05, .12)))
        render_preview(preview / (name + '_back.png'), seated, chest_ - Vector((0, 0, .1)), Vector((.45, 1.3, .15)))
        if p['outfit'] == 'sari':
            render_preview(preview / (name + '_right.png'), seated, chest_ - Vector((0, 0, .12)), Vector((-.9, -.75, .1)))
            render_preview(preview / (name + '_left.png'), seated, chest_ - Vector((0, 0, .05)), Vector((.95, .3, .45)))
        render_preview(preview / (name + '_neck.png'), seated, b['neck01'][0], Vector((-.18, -.55, .12)))
    # Freeze everything into world space and merge.
    frozen = []
    def add(obj, fn, budget, protect=False, cloth_kind=None, keep=None):
        f = freeze(obj)
        for uv in f.data.uv_layers: uv.name = 'orig'
        if not f.data.uv_layers: f.data.uv_layers.new(name='orig')
        cloth = f.data.color_attributes.get('cloth')
        n0 = len(obj.data.vertices); rw = REST_MW.get(obj.name, obj.matrix_world)
        rest = [rw @ v.co for v in obj.data.vertices]
        src = [(v.co.copy(), fn(i, v.co, cloth.data[i].color if cloth else None, rest[i % n0])) for i, v in enumerate(f.data.vertices)]
        write_tags(f, src)
        if budget: reduce(f, budget, protect, keep)
        retag(f, src)
        if cloth_kind is not None and f.data.color_attributes.get('cloth'):
            # Border or cloth from the very colours the bake will use on this reduced mesh,
            # so an untinted vertex never sits on light cloth (a white wedge under the pallu).
            painted = f.data.color_attributes['cloth']; col = f.data.color_attributes['Col']
            for i in range(len(f.data.vertices)):
                c = list(col.data[i].color); c[0] = BORDER if is_border(painted.data[i].color, REF, .045 if p['outfit'] == 'shirt_mundu' else .12) else cloth_kind
                col.data[i].color = c
        if os.environ.get('PAX_DEBUG'):
            from collections import Counter
            print('PAX_TAGS', obj.name, len(obj.data.vertices), len(src), Counter(round(t[1], 1) for _, t in src), Counter(round(c.color[1], 1) for c in f.data.color_attributes['Col'].data), flush=True)
        frozen.append(f)
    rest_region = region
    # Region per frozen body vertex: recompute from the rest copy's order (topology unchanged by armature).
    body_raw = RAW.get(body.name, rest_region)
    def looked_at(co):
        for side in 'LR':
            wr = J['wrist' + side]; el = J['elbow' + side]
            if (co - wr).length < .2 and (co - wr).dot((wr - el).normalized()) > -.03: return .06
        if co.z > J['head'].z - .1 and co.y < face_mid_y: return .15
        # The ears, the nape and the rim of the hole there is under the hair: reduced like the rest
        # they became triangles up to 17 cm long, right through the head and out of the hair.
        if co.z > J['head'].z - .06: return .15
        return 1.0
    add(body, lambda i, co, c, q: (SKIN, *limb_tag(anim_region(rest_region[i], body_raw[i], q, m) if i < len(rest_region) else 'torso', co, J)), 6300 if p['outfit'] in ('sari', 'shirt_mundu') else 7000, True, keep=looked_at)
    # There is no scalp under the hair, and reducing the body left a few long triangles
    # spanning that hole: skin sails standing out of the hair at a temple or the crown.
    bm = bmesh.new(); bm.from_mesh(frozen[-1].data)
    sails = [f_ for f_ in bm.faces if min(v.co.z for v in f_.verts) > J['head'].z + .03 and max(e.calc_length() for e in f_.edges) > .024]
    if sails:
        bmesh.ops.delete(bm, geom=sails, context='FACES')
        bm.to_mesh(frozen[-1].data)
    print('PAX_SAILS', len(sails), flush=True)
    bm.free()
    for g in garments:
        greg = classify_geo(g, m); graw = RAW[g.name]
        lower_garment = g.name.split('.')[0] in ['trousers', 'leggings']
        def garment_fn(i, co, c, q, greg=greg, graw=graw, lower_garment=lower_garment, pallu_cloth=g.name.startswith('pallu'), on_neck=g.name.startswith('collar')):
            code, b, a = limb_tag(anim_region(greg[i % len(greg)], graw[i % len(graw)], q, m), co, J)
            # A shirt or kurta tail hangs like the skirt or mundu below it: between the legs.
            if not lower_garment and code in (LIMB['legL'], LIMB['legR']): code, b, a = skirt_tag(co, J, seated)
            # The cloth across the shoulder lies on the trunk: tied to the arm it crumpled whenever the arm was posed.
            if pallu_cloth or on_neck: code, b, a = 0, 0, 0
            return (BORDER if is_border(c, REF) else (LOWER if lower_garment else UPPER), code, b, a)
        # The pallu keeps full density: decimation would saw its straight border.
        # The blouse keeps every vertex: its neckline went ragged when reduced.
        # A collar is all edges: nothing near the neck of a shirt is collapsed.
        at_neck = (lambda co: .0 if co.z > J['neck'].z - .075 and abs(co.x - J['neck'].x) < .12 else 1.0) if g.name.startswith('shirt') else None
        add(g, garment_fn, 1500 if g.name.startswith('pallu') else (0 if g.name.startswith(('blouse', 'collar')) else 1500), True, LOWER if lower_garment else UPPER, keep=at_neck)
    for s in skirts:
        kind = LOWER if s.name.startswith('skirt') and p['outfit'] == 'shirt_mundu' else UPPER
        loose = s.name.startswith('pallu_')
        # (The loose end lies on the back: above the hip it goes with the trunk.)
        add(s, lambda i, co, c, q, kind=kind, loose=loose: (BORDER if is_border(c, REF) else kind, *((0, 0, 0) if loose and co.z > m['hip'] + .02 else skirt_tag(co, J, seated))), 0 if loose else (900 if s.name.startswith('shirt_tail') else 1600), True, kind)
    for index, part in enumerate(parts):
        if part is not None:
            add(part, lambda i, co, c, q, k=(FIXED if index == 0 else HAIRC): (k, 0, 0, 0), 0)
            print('PAX_PART', part.name, sum(len(q.vertices) - 2 for q in frozen[-1].data.polygons), flush=True)
    if parts[2] is not None:
        # MPFB leaves no scalp under a hair mesh, and the stock hair has gaps (a crown, a
        # parting, the edge of a ponytail) through which one saw into the head. A cap under
        # it: the hair's own shape over the skull, drawn in a little and much reduced; the
        # colour of the roots, or of skin where the hair is thin.
        cap_ob = parts[2].copy(); cap_ob.data = parts[2].data.copy(); cap_ob.name = 'scalp'; bpy.context.collection.objects.link(cap_ob)
        posed = posed_points(cap_ob)
        bm = bmesh.new(); bm.from_mesh(cap_ob.data); bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if posed[v.index].z < J['head'].z + .035], context='VERTS')
        if len(bm.verts) > 12:
            mid = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
            for v in bm.verts: v.co = mid + (v.co - mid) * .95
            bm.to_mesh(cap_ob.data); bm.free()
            cap_mat = bpy.data.materials.new('scalp'); cap_mat.use_nodes = True
            cap_mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*(srgb(p['tone']) if p.get('thin') else tuple(v * .3 for v in HAIR[p['hair_colour']])), 1)
            cap_ob.data.materials.clear(); cap_ob.data.materials.append(cap_mat)
            add(cap_ob, lambda i, co, c, q, k=(SKIN if p.get('thin') else HAIRC): (k, 0, 0, 0), 320)
        else:
            bm.free()
    if phone: add(phone, lambda i, co, c, q: (FIXED, LIMB['armR'], 1, 1), 0)
    for ob, limb in carried(p, J, depth, torso_pts) + footwear:
        kind = LOWER if ob.name.startswith('bag_body') else FIXED
        add(ob, lambda i, co, c, q, limb=limb, kind=kind: (kind, limb, 1 if limb else 0, 1 if limb else 0), 0)
    for ob, kind, limb in extras:
        moves = limb in (LIMB['armL'], LIMB['armR'])
        add(ob, lambda i, co, c, q, limb=limb, kind=kind, moves=moves: (kind, limb, 1 if moves else 0, 1 if moves else 0), 0)
    for o in list(bpy.data.objects):
        if o not in frozen: bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for f in frozen: f.select_set(True)
    bpy.context.view_layer.objects.active = frozen[0]
    bpy.ops.object.join()
    fig = bpy.context.active_object; fig.name = name
    fig.data.transform(Matrix.Rotation(math.pi, 4, 'Z'))   # face +Y = Godot -Z
    for poly in fig.data.polygons: poly.use_smooth = True
    HANDS.clear()
    for s_ in 'LR':
        q = J['wrist' + s_] + (J['wrist' + s_] - J['elbow' + s_]).normalized() * .08
        HANDS.append(Vector((-q.x, -q.y, q.z)))
    info = bake_and_export(fig, name, seated)
    info['pivots'] = pivots
    c01 = lambda c: [round(v / 255, 4) for v in c]
    info['upper'] = c01(upper); info['lower'] = c01(lower); info['outfit'] = p['outfit']; info['reference'] = c01(REF)
    if p.get('phone'): info['arm_r_held'] = True
    if p.get('_line'): info['pallu_line'] = [round(p['_line'][0], 4), round(p['_line'][1], 4)]   # its slope, its height at the middle (the figure's x is mirrored by the last turn)
    if p.get('carry'): info['carry'] = p['carry']
    info['tone'] = list(p['tone'])
    return info

def box(name, size, location, colour, rotation=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.active_object; ob.name = name; ob.scale = size; ob.location = location; ob.rotation_euler = rotation
    bev = ob.modifiers.new('bevel', 'BEVEL'); bev.width = .012; bev.segments = 2
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*srgb(colour), 1)
    ob.data.materials.append(mat)
    return ob

SOLE = .013

def hull(name, points, colour):
    me = bpy.data.meshes.new(name); ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    bm = bmesh.new()
    for q in points: bm.verts.new(q)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bm.to_mesh(me); bm.free()
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*srgb(colour), 1)
    me.materials.append(mat)
    return ob

def sandals(ghost, ghost_region, m, seated):
    """Chappals: a sole under each foot and a band over the instep, from the posed foot."""
    out = []
    pts = leg_points(ghost, ghost_region, m, -1, m['ankle'] - .015)
    for side in 'LR':
        foot = [q for q in pts if (q.x > 0) == (side == 'L')]
        if len(foot) < 12: continue
        low = min(q.z for q in foot)
        cx = sum(q.x for q in foot) / len(foot); cy = sum(q.y for q in foot) / len(foot)
        def out_from(q, d):
            r = Vector((q.x - cx, q.y - cy, 0))
            return Vector((q.x, q.y, 0)) + (r.normalized() * d if r.length > 1e-4 else Vector())
        under = [q for q in foot if q.z < low + .028]
        top = low + .002 if seated else low
        sole = [out_from(q, .005) + Vector((0, 0, z)) for q in under for z in (top - SOLE if not seated else low - .001, top + .003)]
        out.append((hull('sole' + side, sole, (34, 28, 24)), LIMB['leg' + side]))
        front = min(q.y for q in foot); back = max(q.y for q in foot); length = back - front
        band = [q for q in foot if front + .36 * length < q.y < front + .5 * length and q.z > low + .008]
        if len(band) > 6:
            strap = [out_from(q, .004) + Vector((0, 0, q.z + .003)) for q in band] + [out_from(q, .004) + Vector((0, 0, low + .004)) for q in band]
            out.append((hull('strap' + side, strap, (70, 46, 30)), LIMB['leg' + side]))
    return out

def pillow(name, size, location, colour, taper=0.0, round_=6.0, cuts=4):
    """A stuffed bag: a box with every corner rounded, narrower and thinner towards the top."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        q = v.co
        k = (abs(q.x) ** round_ + abs(q.y) ** round_ + abs(q.z) ** round_) ** (1 / round_)
        q /= max(k, 1e-6)
        up = max(0.0, q.z)
        v.co = Vector((q.x * size[0] / 2 * (1 - taper * up * up), q.y * size[1] / 2 * (1 - 1.6 * taper * up * up), q.z * size[2] / 2))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob); ob.location = location
    for poly in me.polygons: poly.use_smooth = True
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*srgb(colour), 1)
    me.materials.append(mat)
    return ob

def on_front(torso, x, z, gap, fallback, reach=.035):
    """A point `gap` in front of the posed body at (x, z) (front is -Y here)."""
    near = [q.y for q in torso if abs(q.x - x) < reach and abs(q.z - z) < reach]
    return Vector((x, (min(near) if near else fallback) - gap, z))

def on_back(torso, x, z, gap, fallback, reach=.035):
    near = [q.y for q in torso if abs(q.x - x) < reach and abs(q.z - z) < reach]
    return Vector((x, (max(near) if near else fallback) + gap, z))

def over_shoulder(torso, x, gap, fallback_z, count=7):
    """Points from the back of the shoulder at `x` over its top to the front, `gap` above
    the body all the way (a strap lies on a shoulder; it does not bridge it)."""
    column = [q for q in torso if abs(q.x - x) < .03 and q.z > fallback_z - .09]
    if len(column) < 6: return [Vector((x, 0, fallback_z + gap))]
    y0 = min(q.y for q in column); y1 = max(q.y for q in column)
    out = []
    for k in range(count):
        y = y1 + (y0 - y1) * (k + .5) / count
        near = [q.z for q in column if abs(q.y - y) < .022]
        if not near: continue
        out.append(Vector((x, y, max(near) + gap)))
    return out

def carried(p, J, depth, torso=()):
    """Things people carry, as simple original geometry: [(object, limb code that moves it)]."""
    kind = p.get('carry'); out = []
    if kind == 'backpack':
        # A school bag: a stuffed body (it takes the trousers' colour, so bags differ), a front
        # pocket, a grab loop, and two straps that go over the shoulders, down the chest and
        # back under the arms to the bottom of the bag.
        sh = (J['shoulderL'] + J['shoulderR']) / 2
        front, back = depth
        def skin(x, z, reach=.035):
            near = [q.y for q in torso if abs(q.x - x) < reach and abs(q.z - z) < reach]
            return (min(near), max(near)) if near else (front, back)
        def top(x, y):
            near = [q.z for q in torso if abs(q.x - x) < .03 and abs(q.y - y) < .05]
            return max(near) if near else sh.z + .02
        mid_y = (front + back) / 2
        bz = sh.z - .2
        out.append((pillow('bag_body', (.27, .135, .36), Vector((0, back + .082, bz)), REF, taper=.22), 0))
        out.append((pillow('bag_pocket', (.2, .06, .17), Vector((0, back + .15, bz - .075)), (52, 54, 60), taper=.1, cuts=3), 0))
        out.append((beam('bag_zip', Vector((-.105, back + .149, bz + .06)), Vector((.105, back + .149, bz + .06)), .008, .006, (24, 24, 28), Vector((0, 1, 0))), 0))
        out.append((ribbon('bag_loop', [Vector((-.03, back + .07, bz + .17)), Vector((-.02, back + .07, bz + .205)), Vector((.02, back + .07, bz + .205)), Vector((.03, back + .07, bz + .17))], .018, .006, (30, 30, 34), lambda q: Vector((0, back + .07, bz + .15))), 0))
        for s in 'LR':
            x = J['shoulder' + s].x * .6
            over = over_shoulder(torso, x, .017, sh.z)
            path = [Vector((x, back + .03, sh.z - .05))] + over
            path += [on_front(torso, x * k, sh.z - d, .021, front) for d, k in ((.04, 1.0), (.09, 1.0), (.14, 1.03), (.19, 1.1), (.24, 1.22))]
            path += [Vector((x * 1.62, mid_y - .01, sh.z - .3)), Vector((x * 1.3, back + .03, sh.z - .345))]
            out.append((ribbon('strap' + s, path, .034, .006, (30, 30, 34), lambda q: Vector((q.x * .25, mid_y, min(q.z, sh.z - .06)))), 0))
    if kind == 'shoulder_bag':
        # A soft bag behind the right hip on a strap worn across the body from the left
        # shoulder: it lies on the chest and the back and never has to pass an arm.
        shl = J['shoulderL']; shr = J['shoulderR']; hip = J['hipR']
        front, back = depth
        mid_y = (front + back) / 2
        bag = Vector((shr.x * 1.16, mid_y + .085, hip.z + .05))
        out.append((pillow('bag', (.085, .25, .2), bag, (96, 56, 32), taper=.12, cuts=3), 0))
        out.append((pillow('bag_flap', (.092, .252, .1), bag + Vector((0, 0, .055)), (78, 44, 26), taper=.0, cuts=2), 0))
        x0 = shl.x * .72
        over = over_shoulder(torso, x0, .015, shl.z)
        z0 = shl.z - .04; z1 = bag.z + .1; x1 = shr.x * .92
        down = lambda fn, gap: [fn(torso, x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, gap, front if fn is on_front else back, .045) for t in (0.0, .17, .34, .5, .67, .84, 1.0)]
        path = [Vector((bag.x - .01, bag.y + .06, bag.z + .095))] + list(reversed(down(on_back, .018))) + over + down(on_front, .018) + [Vector((bag.x - .02, mid_y - .02, z1 - .01)), Vector((bag.x - .01, bag.y - .07, bag.z + .095))]
        out.append((ribbon('strap', path, .028, .006, (70, 40, 24), lambda q: Vector((q.x * .2, mid_y, min(q.z, shl.z - .06)))), 0))
    if kind == 'office_bag':
        # A soft-sided office bag: a full body, a flap down the front, two handles to the hand.
        w = J['wristL']
        c = Vector((w.x, w.y - .01, w.z - .26))
        out.append((pillow('bag', (.095, .38, .27), c, (40, 34, 30), taper=.08, round_=8.0, cuts=3), LIMB['armL']))
        out.append((pillow('bag_flap', (.103, .385, .15), c + Vector((0, 0, .062)), (30, 26, 24), taper=.0, round_=8.0, cuts=2), LIMB['armL']))
        out.append((beam('bag_clasp', c + Vector((math.copysign(.053, w.x), 0, -.005)), c + Vector((math.copysign(.053, w.x), 0, .02)), .03, .006, (150, 140, 110), Vector((0, 1, 0))), LIMB['armL']))
        for dy in (-.07, .07):
            grip = [c + Vector((0, dy, .125)), c + Vector((0, dy * .75, .17)), c + Vector((0, 0, .2)), c + Vector((0, -dy * .75, .17)) if False else c + Vector((0, dy * .2, .2))]
            out.append((ribbon('handle', [c + Vector((0, dy, .125)), c + Vector((0, dy * .8, .175)), c + Vector((0, dy * .25, .2)), c + Vector((0, 0, .2))], .014, .008, (24, 20, 18), lambda q: c), LIMB['armL']))
    for ob, _ in out: apply_modifiers(ob)
    return out

def render_preview(path, seated, focus=None, off=Vector((.25, -.95, .05))):
    sc = bpy.context.scene; sc.render.engine = 'BLENDER_EEVEE'; sc.render.resolution_x = 700; sc.render.resolution_y = 900
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[1].default_value = .9
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    cam.location = (.9, -3.2, 1.05 if not seated else .8); cam.rotation_euler = (math.radians(88), 0, math.radians(15)); cam.data.lens = 50
    if focus is not None:
        cam.location = focus + off
        cam.rotation_euler = (focus - cam.location).to_track_quat('-Z', 'Y').to_euler(); cam.data.lens = 60
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30) + (math.pi if off.y > 0 else 0)); sc.collection.objects.link(sun)
    sc.render.filepath = str(path); bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam); bpy.data.objects.remove(sun)

ATLAS = 2048
HANDS = []   # the wrists of the figure being baked (finished figure's coordinates)
LODS = [('_lod1', 2800), ('_lod2', 700)]

def bake_and_export(fig, name, seated):
    me = fig.data
    atlas = me.uv_layers.new(name='atlas')
    me.uv_layers.active = atlas
    me.uv_layers['orig'].active_render = True
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.004, scale_to_bounds=False)
    # Faces and hands get more texels than trouser legs: whole islands at a time (scaling
    # face by face tore every island that crossed the line, and its texture with it).
    bm = bmesh.from_edit_mesh(me); uv = bm.loops.layers.uv['atlas']
    bm.faces.index_update()
    top = max(v.co.z for v in bm.verts)
    seen = set()
    for first in bm.faces:
        if first.index in seen: continue
        seen.add(first.index); stack = [first]; island = []
        while stack:
            f = stack.pop(); island.append(f)
            for loop in f.loops:
                a1 = loop[uv].uv; a2 = loop.link_loop_next[uv].uv
                for other in loop.link_loops:
                    g = other.face
                    if g.index in seen: continue
                    b1 = other.link_loop_next[uv].uv if other.vert != loop.vert else other[uv].uv
                    b2 = other[uv].uv if other.vert != loop.vert else other.link_loop_next[uv].uv
                    if (a1 - b1).length < 1e-5 and (a2 - b2).length < 1e-5: seen.add(g.index); stack.append(g)
        head = 0; hands = 0
        for f in island:
            c = f.calc_center_median()
            if c.z > top - .27: head += 1
            elif HANDS and min((c - h).length for h in HANDS) < .13: hands += 1
        grow = 2.4 if head * 2 > len(island) else (1.7 if hands * 2 > len(island) else 1.0)
        if grow != 1.0:
            for f in island:
                for loop in f.loops: loop[uv].uv *= grow
    bmesh.update_edit_mesh(me)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, margin=.003)
    bpy.ops.object.mode_set(mode='OBJECT')
    # Image textures keep sampling their original UVs while the bake writes into the atlas.
    colour = bpy.data.images.new(name + '_c', ATLAS, ATLAS, alpha=False)
    alpha = bpy.data.images.new(name + '_a', ATLAS, ATLAS, alpha=False); alpha.colorspace_settings.name = 'Non-Color'
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 8; sc.cycles.device = 'CPU'
    sc.render.bake.margin = 6; sc.render.bake.use_clear = True
    def wire(channel):
        for mat in me.materials:
            if mat is None: continue
            nt = mat.node_tree; n = nt.nodes; l = nt.links
            for node in n:
                if node.type == 'UVMAP': node.uv_map = 'orig'
            out = next(x for x in n if x.type == 'OUTPUT_MATERIAL' and x.is_active_output)
            bsdf = next((x for x in n if x.type == 'BSDF_PRINCIPLED'), None)
            em = n.get('bake_emit') or n.new('ShaderNodeEmission'); em.name = 'bake_emit'
            for link in list(em.inputs['Color'].links): l.remove(link)
            sock = bsdf.inputs['Base Color' if channel == 'c' else 'Alpha'] if bsdf else None
            if sock is not None and sock.is_linked: l.new(sock.links[0].from_socket, em.inputs['Color'])
            elif sock is not None:
                v = sock.default_value
                em.inputs['Color'].default_value = (*v[:3], 1) if channel == 'c' else (v, v, v, 1)
            else:
                em.inputs['Color'].default_value = (1, 1, 1, 1)
            l.new(em.outputs[0], out.inputs['Surface'])
            tgt = n.get('bake_target') or n.new('ShaderNodeTexImage'); tgt.name = 'bake_target'
            tgt.image = colour if channel == 'c' else alpha
            n.active = tgt
    bpy.context.view_layer.objects.active = fig; fig.select_set(True)
    wire('c'); bpy.ops.object.bake(type='EMIT')
    wire('a'); bpy.ops.object.bake(type='EMIT')
    rgba = np.array(colour.pixels[:]).reshape(-1, 4)
    a = np.array(alpha.pixels[:]).reshape(-1, 4)[:, 0]
    # Soft where the hair's edge is soft (the shader breaks that edge into strands); everything else is in or out.
    rgba[:, 3] = np.clip((a - .05) / .9, 0.0, 1.0)
    out_img = bpy.data.images.new(name, ATLAS, ATLAS, alpha=True)
    out_img.pixels[:] = rgba.ravel()
    OUT.mkdir(parents=True, exist_ok=True)
    import tempfile
    out_img.filepath_raw = str(Path(tempfile.gettempdir()) / (name + '.png')); out_img.file_format = 'PNG'; out_img.save()
    # Final single material, atlas UV only.
    for uvl in [u for u in me.uv_layers if u.name != 'atlas']: me.uv_layers.remove(uvl)
    me.materials.clear()
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    n = mat.node_tree.nodes; l = mat.node_tree.links
    tex = n.new('ShaderNodeTexImage'); tex.image = out_img
    bsdf = n['Principled BSDF']; l.new(tex.outputs['Color'], bsdf.inputs['Base Color']); l.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
    bsdf.inputs['Roughness'].default_value = .8
    me.materials.append(mat)
    for c in list(me.color_attributes):
        if c.name != 'Col': me.color_attributes.remove(c)
    me.color_attributes.active_color = me.color_attributes['Col']
    # Reduced meshes on the same atlas for people further away (game/passenger_figures.gd).
    src = [(v.co.copy(), tuple(me.color_attributes['Col'].data[i].color)) for i, v in enumerate(me.vertices)]
    lods = []
    for suffix, target in LODS:
        d = fig.copy(); d.data = me.copy(); d.name = name + suffix; d.data.name = name + suffix; bpy.context.collection.objects.link(d)
        # Nobody reads spectacles, a watch or a paper at this distance; a white towel over a
        # shoulder they do, so the first reduced mesh keeps it (whole: it is all edges).
        towel = lambda colour: abs(colour[0] - OPTIONAL) < .03 and abs(colour[1] - LIMB['legL']) < .05
        gone = lambda colour: abs(colour[0] - OPTIONAL) < .03 and not (suffix == '_lod1' and towel(colour))
        bm = bmesh.new(); bm.from_mesh(d.data)
        kinds = bm.verts.layers.float_color.get('Col') or bm.verts.layers.color.get('Col')
        if kinds is not None:
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if gone(v[kinds])], context='VERTS')
            bm.to_mesh(d.data)
        bm.free()
        col = d.data.color_attributes['Col']
        held = {i for i in range(len(d.data.vertices)) if towel(col.data[i].color)}
        tris = sum(len(q.vertices) - 2 for q in d.data.polygons)
        if tris > target:
            md = d.modifiers.new('reduce', 'DECIMATE'); md.ratio = target / tris; md.use_collapse_triangulate = True
            if held:
                group = d.vertex_groups.new(name='keep_towel')
                group.add(list(range(len(d.data.vertices))), 1.0, 'REPLACE'); group.add(list(held), 0.0, 'REPLACE')
                md.vertex_group = group.name; md.vertex_group_factor = 20.0
            apply_modifiers(d)
        retag(d, [q for q in src if not gone(q[1])], True)
        for c in list(d.data.color_attributes):
            if c.name != 'Col': d.data.color_attributes.remove(c)
        d.data.color_attributes.active_color = d.data.color_attributes['Col']
        for poly in d.data.polygons: poly.use_smooth = True
        lods.append(d)
    bpy.ops.object.select_all(action='DESELECT'); fig.select_set(True); bpy.context.view_layer.objects.active = fig
    for d in lods: d.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + '.glb')), export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
        export_normals=True, export_texcoords=True, export_materials='EXPORT', export_vertex_color='ACTIVE', export_all_vertex_colors=False,
        export_image_format='WEBP', export_image_quality=90)
    co = np.array([v.co[:] for v in me.vertices])
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    lo, hi = co.min(0), co.max(0)
    info = {'triangles': int(tris), 'lod_triangles': [int(sum(len(q.vertices) - 2 for q in d.data.polygons)) for d in lods], 'seated': seated, 'godot_min': [float(lo[0]), float(lo[2]), float(-hi[1])], 'godot_max': [float(hi[0]), float(hi[2]), float(-lo[1])],
            'source': 'MPFB 2.0.18 body and CC0 MakeHuman skins/hair/eyes; garments generated', 'front': '-Z', 'units': 'metres'}
    print('PAX_ASSET', name, info, flush=True)
    return info

def walk_pivots(J):
    """Joint positions after posing, in Godot coordinates (x mirrored by the final turn)."""
    g = lambda v: [round(float(-v.x), 5), round(float(v.z), 5), round(float(v.y), 5)]
    return {(k[:-1] + '_' + k[-1] if k[-1] in 'LR' else k): g(v) for k, v in J.items()}

def main():
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    only = None; preview = None
    for a in args:
        if a.startswith('--only='): only = a[7:].split(',')
        if a.startswith('--preview='): preview = Path(a[10:]); preview.mkdir(parents=True, exist_ok=True)
    manifest_path = OUT / 'manifest.json'
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    for key in PEOPLE:
        for seated in [False, True]:
            name = ('pax_seated_' if seated else 'pax_') + key
            if only and name not in only and key not in only: continue
            if seated and PEOPLE[key].get('standing_only'): continue
            manifest[name] = build(key, seated, preview)
    for key in ON_FLOOR:
        if only and 'pax_floor_' + key not in only: continue
        FLOOR[0] = True; manifest['pax_floor_' + key] = build(key, True, preview); FLOOR[0] = False
    OUT.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2) + '\n')

if __name__ == '__main__':
    main()
