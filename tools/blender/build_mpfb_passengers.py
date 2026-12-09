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
  R  what the surface is: 0 skin, .25 hair, .5 fixed colour (eyes, borders, bags),
     .75 lower garment, 1 upper garment (the shader recolours garments per person)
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
OUT = ROOT / 'assets' / 'models' / 'people'
SEAT_Z = .43      # buttock contact height above the floor (old figures used this seat)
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
        hair='braid01', hair_colour='black', outfit='sari', sari=(128,22,48), border=(204,156,56), blouse=(128,22,48)),
    'woman_churidar': dict(gender=0, age=.42, weight=.45, muscle=.45, height=.5, skin='cutoff3d_indian_female_skin', tone=(162,112,84),
        hair='ponytail01', hair_colour='black', outfit='churidar', kurta=(30,118,122), leggings=(226,214,190), pattern='plain', sleeve=1.25),
    'elder_mundu': dict(gender=1, age=.88, weight=.5, muscle=.35, height=.4, skin='old_african_male', tone=(140,98,74),
        hair='short02', hair_colour='grey', moustache=True, outfit='shirt_mundu', shirt=(238,236,228), pattern='plain', sleeve=.55, mundu=(238,234,222), border=(205,190,150)),
    # Standing only (the platform waiting crowd): people a Kerala platform obviously has.
    'school_boy': dict(gender=1, age=.27, weight=.4, muscle=.4, height=.45, skin='young_african_male', tone=(158,110,82), standing_only=True,
        hair='short01', hair_colour='black', moustache=False, outfit='shirt_trousers', shirt=(232,236,240), pattern='plain', sleeve=.55, trousers=(34,44,84), carry='backpack'),
    'woman_bag': dict(gender=0, age=.36, weight=.5, muscle=.45, height=.45, skin='cutoff3d_indian_female_skin', tone=(166,116,86), standing_only=True,
        hair='long01', hair_colour='black', outfit='churidar', kurta=(176,88,40), leggings=(232,226,208), pattern='plain', sleeve=.55, carry='shoulder_bag'),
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
    bm.normal_update()
    bm.to_mesh(me); bm.free()
    me.materials.clear(); me.materials.append(garment_material(name, pattern))
    if thickness:
        so = ob.modifiers.new('thick', 'SOLIDIFY'); so.thickness = thickness * scale; so.offset = -1
    return ob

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

def drape(name, points, colour_fn, pattern, voxel=.014, pleats=None):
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
    me.materials.append(garment_material(name, pattern))
    paint(ob, colour_fn)
    return ob

def apply_modifiers(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    old = ob.data; ob.modifiers.clear(); ob.data = me
    if old.users == 0: bpy.data.meshes.remove(old)

def garment_material(name, pattern):
    """Bake-time cloth: painted colour times a woven, checked or striped pattern."""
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
        l.new(out, fm.inputs[6]); l.new(fr.outputs['Result'], fm.inputs[7]); out = fm.outputs[2]
    if pattern in ['check', 'stripe']:
        sep = n.new('ShaderNodeSeparateXYZ'); l.new(tex.outputs['Object'], sep.inputs[0])
        def band(axis, freq):
            m1 = n.new('ShaderNodeMath'); m1.operation = 'MULTIPLY'; m1.inputs[1].default_value = freq
            l.new(sep.outputs[axis], m1.inputs[0])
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
    def torso_cuts(lo, sleeve, collar=.015, drop=0.0):
        cuts = [(Vector((0, 0, lo)), Vector((0, 0, -1)), None), (Vector((0, 0, neck + collar)), Vector((0, 0, 1)), None)]
        if drop:
            # Front neckline: a plane tilted down towards the chest.
            cuts.append((Vector((0, -.06, neck + collar - drop)), Vector((0, -1, 1.4)).normalized(), {'torso', 'head'}))
        return cuts + sleeve_cuts(m, sleeve)
    if p['outfit'] in ['shirt_mundu', 'shirt_trousers', 'tee_jeans']:
        lo = hip - .13 if p['outfit'] == 'shirt_mundu' else hip - .035
        keep = torso_shell(lo, p['sleeve'], .035 if p['outfit'] != 'tee_jeans' else .02)
        def off(co):
            hang = max(0, min(1, (chest - co.z) / (chest - lo)))
            return .009 + .022 * hang
        shirt = p['shirt']
        def col(co):
            if p['outfit'] != 'tee_jeans' and co.y < 0 and abs(co.x) < .009 and co.z < neck - .03: return tuple(v * .85 for v in shirt)
            return shirt
        cuts = torso_cuts(lo, p['sleeve'], .02, .0 if p['outfit'] == 'tee_jeans' else .03)
        made.append(shell(body, region, keep, off, 'shirt', col, p['pattern'], cuts=cuts))
        covers.append(lambda co, r, keep=keep, ins=inside(cuts): keep(co, r) and ins(co, r))
    if p['outfit'] in ['shirt_trousers', 'tee_jeans']:
        def keep(co, r): return co.z < waist + .05 and co.z > m['ankle'] - .02 and r not in ['armL', 'armR', 'head'] and (r != 'torso' or abs(co.x) < reach)
        made.append(shell(body, region, keep, lambda co: .011 + .012 * max(0, (m['knee'] - co.z) / (m['knee'] - m['ankle'])), 'trousers', lambda co: p['trousers'],
            cuts=[(Vector((0, 0, waist + .01)), Vector((0, 0, 1)), None), (Vector((0, 0, m['ankle'] + .035)), Vector((0, 0, -1)), None)]))
        covers.append(lambda co, r: keep(co, r) and co.z > m['ankle'] + .06)
    if p['outfit'] == 'churidar':
        # Standing, the kurta below the waist is one drape (drapes()), so it hangs straight
        # from the hips instead of ballooning out under a shell cut at the hip.
        lo = hip - .1 if p.get('_seated') else waist - .02
        keep = torso_shell(lo, p['sleeve'], .07)
        cuts = torso_cuts(lo, p['sleeve'], .01, .05)
        made.append(shell(body, region, keep, lambda co: .01 + .012 * max(0, min(1, (chest - co.z) / (chest - lo))), 'kurta', lambda co: p['kurta'], p['pattern'], cuts=cuts))
        covers.append(lambda co, r, keep=keep, ins=inside(cuts): keep(co, r) and ins(co, r))
        def keep_l(co, r): return co.z < waist + .04 and co.z > m['ankle'] - .02 and r not in ['armL', 'armR', 'head'] and (r != 'torso' or abs(co.x) < reach)
        made.append(shell(body, region, keep_l, lambda co: .005, 'leggings', lambda co: p['leggings'], thickness=0,
            cuts=[(Vector((0, 0, m['knee'] + .12)), Vector((0, 0, 1)), None), (Vector((0, 0, m['ankle'] + .02)), Vector((0, 0, -1)), None)]))
        covers.append(lambda co, r: keep_l(co, r) and co.z > m['ankle'] + .05)
    if p['outfit'] == 'sari':
        # Blouse: short sleeves, cropped below the bust.
        lo = chest - .09
        keep = torso_shell(lo, .5, .09)
        cuts = torso_cuts(lo, .5, .005, .07)
        made.append(shell(body, region, keep, lambda co: .01, 'blouse', lambda co: p['blouse'], cuts=cuts))
        covers.append(lambda co, r, keep=keep, ins=inside(cuts): keep(co, r) and ins(co, r))
        # Pallu: diagonal from the left shoulder to the right hip, front and back.
        sw = abs(m['shoulderL'].x)
        top = m['shoulderL'].z + .03
        base_z = waist - .05; H = top - base_z
        k = .66 * H / (2 * sw); z0 = base_z + .75 * H
        n = Vector((-k, 0, 1)).normalized(); p0 = Vector((0, 0, z0))
        def pallu_keep(co, r):
            if r in ['armL', 'armR'] and arm_t(co, m, r[-1]) > .32: return False
            if r == 'head' or co.z > neck + .02 or co.z < base_z: return False
            return (co - p0).dot(n) < .05
        def pallu_col(co):
            return p['border'] if (co - p0).dot(n) > -.047 else p['sari']
        made.append(shell(body, region, pallu_keep, lambda co: .017 + .01 * max(0, min(1, (chest - co.z) / .2)), 'pallu', pallu_col, thickness=.003,
            cuts=[(p0, n, None), (p0 - n * .045, n, None, 'split')] + sleeve_cuts(m, .3)))
    return made, covers

def leg_points(body, region, m, lo, hi, z_override=None):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg); me = ev.to_mesh()
    rest = body.data.vertices
    def ok(i):
        q = REST_MW.get(body.name, body.matrix_world) @ rest[i].co
        return lo <= q.z <= hi and (region[i] in ['legL', 'legR'] or (region[i] == 'torso' and abs(q.x) < .2))
    pts = [ev.matrix_world @ me.vertices[i].co for i in range(len(rest)) if ok(i)]
    ev.to_mesh_clear()
    return pts

def drapes(key, p, body, region, m, seated):
    made = []
    def slab(lo, hi): return leg_points(body, region, m, lo, hi)
    if p['outfit'] in ['shirt_mundu', 'sari']:
        top = m['waist'] + (.03 if p['outfit'] == 'sari' else .0)
        bottom = m['ankle'] - (.06 if p['outfit'] == 'sari' else -.03)
        groups = [slab(m['knee'] - .02, top), slab(m['ankle'] - .1, m['knee'] + .06)]
        if not seated: groups = [slab(m['ankle'] - .1, top)]
        groups = [inflate(g, .022) for g in groups if len(g) > 4]
        def col(co):
            border = p['border']; base = p['mundu'] if p['outfit'] == 'shirt_mundu' else p['sari']
            return border if co.z < (.075 if not seated else .07) and co.z > .025 else base
        pleats = None
        if False:   # pleats cut a dark groove down the front once the drape was reduced
            def pleats(co):
                if co.y > -.05 or abs(co.x) > .12 or co.z > m['hip'] - .05: return Vector()
                return Vector((0, -abs(math.sin(co.x * 70)) * .01, 0))
        made.append(drape('skirt', groups, col, 'drape', pleats=pleats))
        cut_floor(made[-1], bottom if not seated else .012)
        hem = min(v.co.z for v in made[-1].data.vertices)
        base = p['mundu'] if p['outfit'] == 'shirt_mundu' else p['sari']
        band = hem + (.05 if p['outfit'] == 'shirt_mundu' else .09)
        split_at(made[-1], band)
        paint(made[-1], lambda co: p['border'] if co.z < band else base)
    if p['outfit'] == 'churidar':
        top = m['hip'] - .07 if seated else m['waist'] + .01
        groups = [slab(m['knee'] - .04, top)] if seated else [slab(m['knee'] - .08, top)]
        groups = [inflate(g, .02) for g in groups if len(g) > 4]
        made.append(drape('kurta_skirt', groups, lambda co: p['kurta'], 'drape'))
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

def soften_body(body, m):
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
    for _ in range(3):
        tree = KDTree(len(bm.verts))
        for v in bm.verts: tree.insert(v.co, v.index)
        tree.balance()
        moved = {}
        for v in soft:
            total = Vector(); weight = 0
            for co, i, d in tree.find_range(v.co, .05):
                g = math.exp(-(d / .022) ** 2); total += co * g; weight += g
            moved[v] = total / weight
        for v, co in moved.items(): v.co = co
    bm.to_mesh(body.data); bm.free(); body.data.update()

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
            chain(rig, ['upperarm01.' + s, 'upperarm02.' + s], (sx * .2, -.32, -1))
            chain(rig, ['lowerarm01.' + s, 'lowerarm02.' + s], (sx * -.12, -1, -.3))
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
        delta = Vector((0, SEAT_BACK - back, SEAT_Z - bottom))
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

def recolour(mat, gain=None, hair=None, moustache=None, cap=None):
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
        mul = n.new('ShaderNodeMix'); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs['Factor'].default_value = 1
        l.new(bw.outputs[0], mul.inputs[6]); mul.inputs[7].default_value = (*hair, 1)
        src = mul.outputs[2]
    if moustache is not None:
        # Dark upper-lip hair painted from object-space position.
        geo = n.new('ShaderNodeNewGeometry'); sep = n.new('ShaderNodeSeparateXYZ'); l.new(geo.outputs['Position'], sep.inputs[0])
        cx, cz, front, _ = moustache
        def win(axis, c, half, soft):
            a = n.new('ShaderNodeMath'); a.operation = 'SUBTRACT'; a.inputs[1].default_value = c; l.new(sep.outputs[axis], a.inputs[0])
            b = n.new('ShaderNodeMath'); b.operation = 'ABSOLUTE'; l.new(a.outputs[0], b.inputs[0])
            r = n.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = half; r.inputs['From Max'].default_value = half + soft
            r.inputs['To Min'].default_value = 1; r.inputs['To Max'].default_value = 0; l.new(b.outputs[0], r.inputs['Value'])
            return r.outputs['Result']
        fx = win(0, 0, .02, .008); fz = win(2, cz, .0035, .005)
        fy = n.new('ShaderNodeMath'); fy.operation = 'GREATER_THAN'; fy.inputs[1].default_value = front; l.new(sep.outputs[1], fy.inputs[0])
        m1 = n.new('ShaderNodeMath'); m1.operation = 'MULTIPLY'; l.new(fx, m1.inputs[0]); l.new(fz, m1.inputs[1])
        m2 = n.new('ShaderNodeMath'); m2.operation = 'MULTIPLY'; l.new(m1.outputs[0], m2.inputs[0]); l.new(fy.outputs[0], m2.inputs[1])
        m3 = n.new('ShaderNodeMath'); m3.operation = 'MULTIPLY'; m3.inputs[1].default_value = .8; l.new(m2.outputs[0], m3.inputs[0])
        mix = n.new('ShaderNodeMix'); mix.data_type = 'RGBA'; l.new(m3.outputs[0], mix.inputs['Factor'])
        l.new(src, mix.inputs[6]); mix.inputs[7].default_value = (*moustache[3], 1)
        src = mix.outputs[2]
    l.new(src, bsdf.inputs['Base Color'])

HAIR = {'black': (.05, .04, .032), 'grey': (.55, .54, .52), 'salt': (.2, .19, .18)}

def eyes_brown(eye_obj):
    path = AS.find_asset_absolute_path('brown_eye.png', asset_subdir='eyes/materials') or str(Path(AS.find_asset_absolute_path('brown.mhmat', asset_subdir='eyes/materials')).parent / 'brown_eye.png')
    for mat in eye_obj.data.materials:
        for node in mat.node_tree.nodes:
            if node.type == 'TEX_IMAGE' and node.image and 'eye' in node.image.name.lower():
                node.image = bpy.data.images.load(path, check_existing=True)

# ---------------------------------------------------------------- merge, reduce, bake
def freeze(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    me.transform(obj.matrix_world)
    out = bpy.data.objects.new(obj.name + '_frozen', me); bpy.context.collection.objects.link(out)
    return out

LIMB = {'legL': .2, 'legR': .4, 'armL': .6, 'armR': .8}
SKIN, HAIRC, FIXED, LOWER, UPPER = 0.0, .25, .5, .75, 1.0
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

def reduce(ob, target, protect=False):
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
    name = ('pax_seated_' if seated else 'pax_') + key
    base, rig, parts = make_person(key, p)
    body = rest_body(base, rig)
    m = measure(rig)
    region = classify_geo(body, m)
    ghost = body.copy(); ghost.data = body.data.copy(); bpy.context.collection.objects.link(ghost)
    ghost_region = list(region)
    soften_body(body, m)
    garments, covers = outfit(key, p, body, region, rig, m)
    if p['outfit'] in ['shirt_mundu', 'sari']: covers.append(lambda co, r: r in ['legL', 'legR', 'torso'] and m['ankle'] + .08 < co.z < m['hip'] - .02)
    cover_body(body, region, covers)
    region = classify_geo(body, m)
    bind(body, rig); bind(ghost, rig)
    for g in garments: bind(g, rig)
    pose(rig, p, seated, m)
    place(rig, ghost, ghost_region, seated, m['knee'], m['hip'])
    if seated:
        settle_feet(rig, ghost, ghost_region)
    if not seated:
        rig.location.z += SOLE; bpy.context.view_layer.update()
    skirts = drapes(key, p, ghost, ghost_region, m, seated)
    footwear = sandals(ghost, ghost_region, m, seated)
    # Chest front and back (posed), for what is worn on the back.
    chest_pts = [q for q in leg_points(ghost, ghost_region, m, m['chest'] - .04, m['chest'] + .1) if abs(q.x) < .1]
    depth = (min(q.y for q in chest_pts), max(q.y for q in chest_pts)) if chest_pts else (-.1, .1)
    J = joints(rig)
    pivots = walk_pivots(J)
    bpy.data.objects.remove(ghost, do_unlink=True)
    # Materials for the bake.
    tint_skin(body, p)
    mouth = bones(rig)
    if p.get('moustache'):
        # Bake-time world position after the final 180 degree turn (front = +Y).
        lip = mouth['oris01'][0]
        front = -min(b[0].y for n, b in mouth.items() if n.startswith('oris')) - .025
        for mat in body.data.materials:
            if mat: recolour(mat, moustache=(0, lip.z + .011, front, tuple(v * .7 for v in HAIR[p['hair_colour']])))
    for part in parts:
        if part is None: continue
        kind = part.get('mpfb_asset_type', '') if hasattr(part, 'get') else ''
        for mat in part.data.materials:
            if mat is None: continue
            lname = (part.name + mat.name).lower()
            if 'eyebrow' in lname or any(h in lname for h in ['short0', 'braid', 'ponytail', 'bob', 'long', 'afro']):
                recolour(mat, hair=HAIR['black' if 'eyebrow' in lname and p['hair_colour'] == 'salt' else p['hair_colour']])
        if 'eye' in part.name.lower() and 'brow' not in part.name.lower(): eyes_brown(part)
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
        render_preview(preview / (name + '_close.png'), seated, (b['head'][0] + b['wrist.R'][0]) / 2)
    # Freeze everything into world space and merge.
    frozen = []
    def add(obj, fn, budget, protect=False, cloth_kind=None):
        f = freeze(obj)
        for uv in f.data.uv_layers: uv.name = 'orig'
        if not f.data.uv_layers: f.data.uv_layers.new(name='orig')
        cloth = f.data.color_attributes.get('cloth')
        n0 = len(obj.data.vertices); rw = REST_MW.get(obj.name, obj.matrix_world)
        rest = [rw @ v.co for v in obj.data.vertices]
        src = [(v.co.copy(), fn(i, v.co, cloth.data[i].color if cloth else None, rest[i % n0])) for i, v in enumerate(f.data.vertices)]
        write_tags(f, src)
        if budget: reduce(f, budget, protect)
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
    add(body, lambda i, co, c, q: (SKIN, *limb_tag(anim_region(rest_region[i], body_raw[i], q, m) if i < len(rest_region) else 'torso', co, J)), 4800, True)
    for g in garments:
        greg = classify_geo(g, m); graw = RAW[g.name]
        lower_garment = g.name.split('.')[0] in ['trousers', 'leggings']
        def garment_fn(i, co, c, q, greg=greg, graw=graw, lower_garment=lower_garment):
            code, b, a = limb_tag(anim_region(greg[i % len(greg)], graw[i % len(graw)], q, m), co, J)
            # A shirt or kurta tail hangs like the skirt or mundu below it: between the legs.
            if not lower_garment and code in (LIMB['legL'], LIMB['legR']): code, b, a = skirt_tag(co, J, seated)
            return (BORDER if is_border(c, REF) else (LOWER if lower_garment else UPPER), code, b, a)
        # The pallu keeps full density: decimation would saw its straight border.
        # The blouse keeps every vertex: its neckline went ragged when reduced.
        add(g, garment_fn, 1500 if g.name.startswith('pallu') else (0 if g.name.startswith('blouse') else 1300), True, LOWER if lower_garment else UPPER)
    for s in skirts:
        kind = LOWER if p['outfit'] == 'shirt_mundu' else UPPER
        add(s, lambda i, co, c, q, kind=kind: (BORDER if is_border(c, REF) else kind, *skirt_tag(co, J, seated)), 1600, True, kind)
    for index, part in enumerate(parts):
        if part is not None:
            add(part, lambda i, co, c, q, k=(HAIRC if index == 2 else FIXED): (k, 0, 0, 0), 0)
            print('PAX_PART', part.name, sum(len(q.vertices) - 2 for q in frozen[-1].data.polygons), flush=True)
    if phone: add(phone, lambda i, co, c, q: (FIXED, LIMB['armR'], 1, 1), 0)
    for ob, limb in carried(p, J, depth) + footwear:
        add(ob, lambda i, co, c, q, limb=limb: (FIXED, limb, 1 if limb else 0, 1 if limb else 0), 0)
    for o in list(bpy.data.objects):
        if o not in frozen: bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for f in frozen: f.select_set(True)
    bpy.context.view_layer.objects.active = frozen[0]
    bpy.ops.object.join()
    fig = bpy.context.active_object; fig.name = name
    fig.data.transform(Matrix.Rotation(math.pi, 4, 'Z'))   # face +Y = Godot -Z
    for poly in fig.data.polygons: poly.use_smooth = True
    info = bake_and_export(fig, name, seated)
    info['pivots'] = pivots
    c01 = lambda c: [round(v / 255, 4) for v in c]
    info['upper'] = c01(upper); info['lower'] = c01(lower); info['outfit'] = p['outfit']; info['reference'] = c01(REF)
    if p.get('phone'): info['arm_r_held'] = True
    if p.get('carry'): info['carry'] = p['carry']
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

def carried(p, J, depth):
    """Things people carry, as simple original geometry: [(object, limb code that moves it)]."""
    kind = p.get('carry'); out = []
    if kind == 'backpack':
        sh = (J['shoulderL'] + J['shoulderR']) / 2
        front, back = depth
        out.append((box('bag', (.25, .12, .31), Vector((0, back + .055, sh.z - .2)), (38, 66, 124)), 0))
        out.append((box('bag_pocket', (.18, .035, .14), Vector((0, back + .125, sh.z - .27)), (28, 50, 96)), 0))
        for s in 'LR':
            x = J['shoulder' + s].x * .62
            out.append((box('strap' + s, (.035, .01, .27), Vector((x, front - .004, sh.z - .11)), (24, 26, 34), (math.radians(4), 0, 0)), 0))
            out.append((box('strap_top' + s, (.035, back - front + .02, .01), Vector((x, (front + back) / 2, sh.z + .034)), (24, 26, 34)), 0))
    if kind == 'shoulder_bag':
        sh = J['shoulderR']; hip = J['hipR']
        x = sh.x * 1.02
        out.append((box('bag', (.07, .24, .17), Vector((x * 1.14, sh.y + .11, hip.z + .07)), (92, 54, 30)), 0))
        out.append((box('strap', (.01, .03, sh.z - hip.z - .12), Vector((x * 1.08, sh.y + .08, (sh.z + hip.z) / 2 + .1)), (70, 40, 24)), 0))
    if kind == 'office_bag':
        w = J['wristL']
        out.append((box('bag', (.085, .36, .26), Vector((w.x, w.y - .01, w.z - .25)), (40, 34, 30)), LIMB['armL']))
        out.append((box('handle', (.02, .12, .05), Vector((w.x, w.y - .01, w.z - .105)), (26, 22, 20)), LIMB['armL']))
    for ob, _ in out: apply_modifiers(ob)
    return out

def render_preview(path, seated, focus=None):
    sc = bpy.context.scene; sc.render.engine = 'BLENDER_EEVEE'; sc.render.resolution_x = 700; sc.render.resolution_y = 900
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[1].default_value = .9
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    cam.location = (.9, -3.2, 1.05 if not seated else .8); cam.rotation_euler = (math.radians(88), 0, math.radians(15)); cam.data.lens = 50
    if focus is not None:
        cam.location = focus + Vector((.25, -.95, .05))
        cam.rotation_euler = (focus - cam.location).to_track_quat('-Z', 'Y').to_euler(); cam.data.lens = 60
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30)); sc.collection.objects.link(sun)
    sc.render.filepath = str(path); bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam); bpy.data.objects.remove(sun)

ATLAS = 2048
LODS = [('_lod1', 2800), ('_lod2', 700)]

def bake_and_export(fig, name, seated):
    me = fig.data
    atlas = me.uv_layers.new(name='atlas')
    me.uv_layers.active = atlas
    me.uv_layers['orig'].active_render = True
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.004, scale_to_bounds=False)
    # Faces and hands get more texels than trouser legs.
    bm = bmesh.from_edit_mesh(me); uv = bm.loops.layers.uv['atlas']
    top = max(v.co.z for v in bm.verts)
    for f in bm.faces:
        z = sum(v.co.z for v in f.verts) / len(f.verts)
        if z > top - .27:
            for loop in f.loops: loop[uv].uv *= 2.4
    bmesh.update_edit_mesh(me)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, margin=.003)
    bpy.ops.object.mode_set(mode='OBJECT')
    # Image textures keep sampling their original UVs while the bake writes into the atlas.
    colour = bpy.data.images.new(name + '_c', ATLAS, ATLAS, alpha=False)
    alpha = bpy.data.images.new(name + '_a', ATLAS, ATLAS, alpha=False); alpha.colorspace_settings.name = 'Non-Color'
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 1; sc.cycles.device = 'CPU'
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
    rgba[:, 3] = np.where(a > .5, 1.0, 0.0)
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
        reduce(d, target); retag(d, src, True)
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
    OUT.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2) + '\n')

if __name__ == '__main__':
    main()
