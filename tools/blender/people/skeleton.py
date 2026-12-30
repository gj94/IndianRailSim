"""The skeleton of the new passengers (docs/people.md; contract: 94 bones in a fixed order).

Runs in a background Blender with the MPFB profile (see build_mpfb_passengers.py). Import it:

  sys.path.insert(0, '<repo>/tools/blender/people'); import skeleton as sk
  base, rig = sk.human('W', weight=.6)                  # an MPFB human, joints not yet standard
  body = sk.to_bind(base, rig, 'W')                     # mesh in the STAND bind pose, our vertex groups
  body_sit = sk.to_bind(base, rig, 'W', sit=True)       # the same body in the SIT bind pose
  sk.skirt_weights(cloth, 'W')                          # a standing sari / mundu / kurta skirt
  sk.export([full, lod1, lod2], 'W', '<path>/fit_sari01.glb', sit=False)

  blender ... --python tools/blender/people/skeleton.py -- --canon      writes skeleton.json
  blender ... --python tools/blender/people/skeleton.py -- [--given=DIR] --bodies=DIR writes body_{M,W,C}.blend
Everything here is in Blender's frame: metres, Z up, the person faces -Y, their left is +X.
export() turns it to the game's: Y up, facing -Z, their left is -X.
"""
import bpy, sys, math, json, importlib, struct, os
from pathlib import Path
from mathutils import Vector, Matrix, Quaternion
import numpy as np

HERE = Path(__file__).resolve().parent
SOLE = .013            # thickness of a sandal: bare soles are this far over the ground
FINGERS = ['thumb', 'index', 'middle', 'ring', 'little']
SKIRT_COLS, SKIRT_ROWS = 8, 3     # columns from the front (0) round over the person's LEFT (2) to the back (4) and right (6)

def _bones():
    out = [('pelvis', None), ('spine1', 'pelvis'), ('spine2', 'spine1'), ('chest', 'spine2'), ('neck', 'chest'), ('head', 'neck'),
           ('jaw', 'head'), ('eye_L', 'head'), ('eye_R', 'head'), ('lid_L', 'head'), ('lid_R', 'head')]
    for s in 'LR':
        out += [('clav_' + s, 'chest'), ('arm_' + s, 'clav_' + s), ('arm2_' + s, 'arm_' + s), ('fore_' + s, 'arm2_' + s), ('fore2_' + s, 'fore_' + s), ('hand_' + s, 'fore2_' + s)]
        for f in FINGERS:
            for k in (1, 2, 3): out.append(('%s%d_%s' % (f, k, s), 'hand_' + s if k == 1 else '%s%d_%s' % (f, k - 1, s)))
    for s in 'LR':
        out += [('thigh_' + s, 'pelvis'), ('shin_' + s, 'thigh_' + s), ('foot_' + s, 'shin_' + s), ('toe_' + s, 'foot_' + s)]
    for c in range(SKIRT_COLS):
        for r in range(SKIRT_ROWS): out.append(('skirt%d_%d' % (c, r), 'pelvis' if r == 0 else 'skirt%d_%d' % (c, r - 1)))
    out += [('pallu1', 'chest'), ('pallu2', 'pallu1'), ('pallu3', 'pallu2'), ('hair1', 'head'), ('hair2', 'hair1'), ('hair3', 'hair2'),
            ('prop_R', 'hand_R'), ('prop_L', 'hand_L'), ('prop_lap', 'pelvis')]
    return out
BONES = _bones()
NAMES = [b[0] for b in BONES]
INDEX = {n: i for i, n in enumerate(NAMES)}
PARENT = dict(BONES)

def ours(name):
    """Which of our bones a bone of MPFB's default rig belongs to."""
    s = name[-1] if name.endswith(('.L', '.R')) else ''
    n = name[:-2] if s else name
    if n in ('root', 'pelvis'): return 'pelvis'
    if n in ('spine05', 'spine04'): return 'spine1'
    if n in ('spine03', 'spine02'): return 'spine2'
    if n in ('spine01', 'breast'): return 'chest'
    if n.startswith('neck'): return 'neck'
    if n in ('clavicle', 'shoulder01'): return 'clav_' + s
    if n == 'upperarm01': return 'arm_' + s
    if n == 'upperarm02': return 'arm2_' + s
    if n == 'lowerarm01': return 'fore_' + s
    if n == 'lowerarm02': return 'fore2_' + s
    if n == 'wrist' or n.startswith('metacarpal'): return 'hand_' + s
    if n.startswith('finger'): return '%s%s_%s' % (FINGERS[int(n[6]) - 1], n[8], s)
    if n.startswith('upperleg'): return 'thigh_' + s
    if n.startswith('lowerleg'): return 'shin_' + s
    if n == 'foot': return 'foot_' + s
    if n.startswith('toe'): return 'toe_' + s
    if n == 'eye': return 'eye_' + s
    if n == 'orbicularis03': return 'lid_' + s
    if n == 'jaw' or n.startswith('tongue') or n in ('special04', 'oris01', 'oris02', 'oris07') or (n == 'oris06' and s): return 'jaw'
    return 'head'

# The bone of MPFB's rig whose head is the joint of ours.
SOURCE = {'pelvis': 'root', 'spine1': 'spine05', 'spine2': 'spine03', 'chest': 'spine01', 'neck': 'neck01', 'head': 'head', 'jaw': 'jaw'}
for _s in 'LR':
    SOURCE.update({'eye_' + _s: 'eye.' + _s, 'lid_' + _s: 'orbicularis03.' + _s, 'clav_' + _s: 'clavicle.' + _s, 'arm_' + _s: 'upperarm01.' + _s, 'arm2_' + _s: 'upperarm02.' + _s,
        'fore_' + _s: 'lowerarm01.' + _s, 'fore2_' + _s: 'lowerarm02.' + _s, 'hand_' + _s: 'wrist.' + _s, 'thigh_' + _s: 'upperleg01.' + _s, 'shin_' + _s: 'lowerleg01.' + _s,
        'foot_' + _s: 'foot.' + _s, 'toe_' + _s: 'toe2-1.' + _s})
    for _i, _f in enumerate(FINGERS):
        for _k in (1, 2, 3): SOURCE['%s%d_%s' % (_f, _k, _s)] = 'finger%d-%d.%s' % (_i + 1, _k, _s)

# The three standard bodies: the macros of today's pax_man_trousers, pax_woman_churidar, pax_school_boy.
BODIES = {'M': dict(gender=1, age=.42, weight=.45, muscle=.55, height=.55), 'W': dict(gender=0, age=.42, weight=.45, muscle=.45, height=.5), 'C': dict(gender=1, age=.27, weight=.4, muscle=.4, height=.45)}
RACE = {'asian': .22, 'caucasian': .43, 'african': .35}
# Where the hips are when seated (game frame y, z of today's seated figures: seat contact .43 m).
SIT_HIP = {'M': (.528, .038), 'W': (.520, .027), 'C': (.515, .03)}

def imp(path, key):
    for m in list(sys.modules):
        if m.endswith(path): return getattr(importlib.import_module(m), key)
    raise ValueError(path)

def human(sex, **changes):
    """An MPFB human and its default rig; changes: age, weight, muscle ... of the soft shape."""
    HS = imp('mpfb.services.humanservice', 'HumanService'); TS = imp('mpfb.services.targetservice', 'TargetService')
    m = TS.get_default_macro_info_dict()
    m.update(BODIES[sex]); m.update({k: v for k, v in changes.items() if k != 'race'})
    m['proportions'] = changes.get('proportions', .55); m['race'] = dict(changes.get('race', RACE))
    base = HS.create_human(macro_detail_dict=m)
    rig = HS.add_builtin_rig(base, 'default')
    return base, rig

def aim(rig, name, direction):
    bpy.context.view_layer.update()
    pb = rig.pose.bones[name]
    want = (rig.matrix_world.inverted().to_3x3() @ Vector(direction)).normalized()
    q = (pb.tail - pb.head).normalized().rotation_difference(want)
    h = pb.head.copy()
    pb.matrix = Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()

def _stand(rig):
    for s, sx in (('L', 1), ('R', -1)):
        for n in ('upperleg01.', 'upperleg02.', 'lowerleg01.', 'lowerleg02.'): aim(rig, n + s, (sx * .018, 0, -1))
        for n in ('upperarm01.', 'upperarm02.'): aim(rig, n + s, (sx * .364, .02, -1))
        for n in ('lowerarm01.', 'lowerarm02.'): aim(rig, n + s, (sx * .27, -.16, -1))
        aim(rig, 'wrist.' + s, (sx * .20, -.12, -1))
        for f in range(1, 6):
            for j in range(1, 4):
                pb = rig.pose.bones['finger%d-%d.%s' % (f, j, s)]
                pb.rotation_mode = 'XYZ'; pb.rotation_euler.x += .12 if f == 1 else (.2 if j == 1 else .26)
    bpy.context.view_layer.update()

def make_canon():
    """The standard joints of the three bodies in the STAND bind pose, and every MPFB bone's matrix there."""
    out = {}
    for sex in BODIES:
        bpy.ops.wm.read_homefile(use_empty=True)
        base, rig = human(sex)
        _stand(rig)
        dg = bpy.context.evaluated_depsgraph_get(); ev = base.evaluated_get(dg); me = ev.to_mesh()
        # (Helpers and joint cubes of the MakeHuman base come after the skin's 13380 vertices; masks take them away.)
        low = min((ev.matrix_world @ v.co).z for v in me.vertices); ev.to_mesh_clear()
        up = Vector((0, 0, SOLE - low))
        mats = {pb.name: [list(r) for r in (Matrix.Translation(up) @ rig.matrix_world @ pb.matrix)] for pb in rig.pose.bones}
        joints = {n: Vector([mats[SOURCE[n]][k][3] for k in range(3)]) for n in SOURCE}
        out[sex] = dict(mpfb=mats, joints={n: list(v) for n, v in extra_joints(joints).items()})
    (HERE / 'skeleton.json').write_text(json.dumps(out, separators=(',', ':')))
    return out

def extra_joints(j):
    """Joints of the bones that no body has: skirt, pallu, plait, held things."""
    j = dict(j)
    hip = (j['thigh_L'] + j['thigh_R']) / 2; knee = (j['shin_L'] + j['shin_R']) / 2; hem = Vector((hip.x, hip.y, .09))
    for c in range(SKIRT_COLS):
        a = c * math.tau / SKIRT_COLS
        for r, (at, rad) in enumerate(((hip - Vector((0, 0, .06)), .155), (knee, .165), (hem, .175))):
            j['skirt%d_%d' % (c, r)] = Vector((at.x + math.sin(a) * rad, at.y - math.cos(a) * rad * .85, at.z))
    nk = j['neck']; x = j['arm_L'].x * .55
    j['pallu1'] = Vector((x, nk.y + .10, nk.z - .06)); j['pallu2'] = Vector((x, nk.y + .13, (nk.z + hip.z) / 2)); j['pallu3'] = Vector((x, nk.y + .14, hip.z))
    hd = j['head']
    j['hair1'] = Vector((0, hd.y + .10, hd.z - .01)); j['hair2'] = Vector((0, nk.y + .11, nk.z - .10)); j['hair3'] = Vector((0, nk.y + .12, nk.z - .26))
    for s in 'LR': j['prop_' + s] = (j['middle1_' + s] + j['hand_' + s]) / 2 + Vector((0, -.02, 0))
    j['prop_lap'] = hip + Vector((0, -.22, .09))
    return j

_canon = None
def canon():
    global _canon
    if _canon is None: _canon = json.loads((HERE / 'skeleton.json').read_text())
    return _canon

def sit_turns(sex):
    """{bone: (rotation, joint)} of the SIT bind pose against STAND, for every bone. Everything over
    the hips is only moved; thighs forward, shins down, feet flat."""
    j = {n: Vector(v) for n, v in canon()[sex]['joints'].items()}
    y, z = SIT_HIP[sex]; hip = (j['thigh_L'] + j['thigh_R']) / 2
    move = Vector((0, z - hip.y, y - hip.z))
    out = {n: (Quaternion(), v + move) for n, v in j.items()}
    for s, sx in (('L', 1), ('R', -1)):
        q1 = _swing(j['shin_' + s] - j['thigh_' + s], Vector((sx * .08, -1, -.06))); q2 = _swing(j['foot_' + s] - j['shin_' + s], Vector((sx * .02, -.10, -1)))
        h = j['thigh_' + s] + move; k = h + q1 @ (j['shin_' + s] - j['thigh_' + s]); f = k + q2 @ (j['foot_' + s] - j['shin_' + s])
        out['thigh_' + s] = (q1, h); out['shin_' + s] = (q2, k); out['foot_' + s] = (Quaternion(), f); out['toe_' + s] = (Quaternion(), f + j['toe_' + s] - j['foot_' + s])
    return out

def _swing(a, b):
    """The turn that takes direction a to b: about X as far as it goes, then the small rest sideways,
    so knees and toes keep facing forward."""
    a = a.normalized(); b = b.normalized()
    q = Quaternion((1, 0, 0), math.atan2(b.y, -b.z) - math.atan2(a.y, -a.z))
    return (q @ a).rotation_difference(b) @ q

def rest_copy(ob):
    """`ob` with shape keys and masks applied but no armature, as a new object with its vertex groups."""
    off = [md for md in ob.modifiers if md.type in ('ARMATURE', 'SUBSURF')]
    for md in off: md.show_viewport = False
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    for md in off: md.show_viewport = True
    new = bpy.data.objects.new(ob.name + '_bind', me); bpy.context.collection.objects.link(new)
    new.matrix_world = ob.matrix_world.copy()
    for g in ob.vertex_groups:
        if g.name not in new.vertex_groups: new.vertex_groups.new(name=g.name)
    return new

def to_bind(ob, rig, sex, sit=False):
    """Any MPFB object on `rig` (body, eyes, hair, clothes): a copy with its joints at the standard
    places, in the bind pose, with our 94 vertex groups (4 a vertex, sum 1). Faces keep their own shape and
    eyes; the copy's eye and jaw joints are kept as ob['joints'] for export()."""
    if 'pax_fit' not in rig: _fit(rig, sex)
    new = rest_copy(ob)
    md = new.modifiers.new('fit', 'ARMATURE'); md.object = rig; md.use_vertex_groups = True
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(new.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    me.transform(new.matrix_world)
    out = bpy.data.objects.new(ob.name + ('_sit' if sit else '_stand'), me); bpy.context.collection.objects.link(out)
    groups = [g.name for g in new.vertex_groups]
    bpy.data.objects.remove(new)
    own = {b.name for b in rig.data.bones}
    neck = canon()[sex]['joints']['neck'][2]; rows = []
    for v in me.vertices:
        w = {}
        for g in v.groups:
            if g.group < len(groups) and groups[g.group] in own: w[ours(groups[g.group])] = w.get(ours(groups[g.group]), 0) + g.weight
        rows.append(w or {'head' if v.co.z > neck else 'pelvis': 1.0})
    out['sex'] = sex; out['sit'] = sit
    out['joints'] = {n: list(rig.matrix_world @ rig.pose.bones[SOURCE[n]].head) for n in ('eye_L', 'eye_R', 'lid_L', 'lid_R', 'jaw')}
    set_weights(out, rows)
    if sit: sit_down(out, sex)
    return out

def _fit(rig, sex):
    mats = canon()[sex]['mpfb']
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for eb in rig.data.edit_bones: eb.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    inv = rig.matrix_world.inverted()
    def walk(b, face):
        if not face:
            rig.pose.bones[b.name].matrix = inv @ Matrix(mats[b.name]); bpy.context.view_layer.update()
        for c in b.children: walk(c, face or b.name == 'head')
    for b in rig.data.bones:
        if b.parent is None: walk(b, False)
    rig['pax_fit'] = 1
    bpy.context.view_layer.update()

def set_weights(ob, rows):
    """rows: one {bone name: weight} a vertex. Keeps the four heaviest, sum 1."""
    ob.vertex_groups.clear()
    groups = [ob.vertex_groups.new(name=n) for n in NAMES]
    for i, w in enumerate(rows):
        best = sorted(w.items(), key=lambda e: -e[1])[:4]; total = sum(x for _, x in best) or 1.0
        for n, x in best:
            if x / total > .004: groups[INDEX[n]].add([i], x / total, 'REPLACE')

def get_weights(ob):
    names = [g.name for g in ob.vertex_groups]
    return [{names[g.group]: g.weight for g in v.groups if g.weight > 0} for v in ob.data.vertices]

def sit_down(ob, sex):
    """Bends a mesh in the STAND bind pose into the SIT bind pose by its weights (a start for modelling and simulation)."""
    turns = sit_turns(sex); j = {n: Vector(v) for n, v in canon()[sex]['joints'].items()}
    for v, w in zip(ob.data.vertices, get_weights(ob)):
        p = Vector()
        for n, x in w.items():
            if n.startswith('skirt'): n = 'pelvis'
            q, at = turns[n]; p += x * (at + q @ (v.co - j[n]))
        v.co = p
    if 'joints' in ob:
        y, z = SIT_HIP[sex]; hip = (j['thigh_L'] + j['thigh_R']) / 2
        ob['joints'] = {n: [a[0], a[1] + z - hip.y, a[2] + y - hip.z] for n, a in [(n, list(a)) for n, a in ob['joints'].items()]}

def copy_weights(ob, src):
    """Weights of the nearest place on the surface of `src` (a body in the same bind pose)."""
    from mathutils.bvhtree import BVHTree
    from mathutils.interpolate import poly_3d_calc
    tree = BVHTree.FromPolygons([v.co for v in src.data.vertices], [tuple(p.vertices) for p in src.data.polygons]); have = get_weights(src); rows = []
    for v in ob.data.vertices:
        at, _, face, _ = tree.find_nearest(v.co)
        ids = src.data.polygons[face].vertices; w = {}
        for i, x in zip(ids, poly_3d_calc([src.data.vertices[k].co for k in ids], at)):
            for n, y in have[i].items(): w[n] = w.get(n, 0) + x * y
        rows.append(w)
    set_weights(ob, rows); ob['sex'] = src.get('sex', 'M'); ob['sit'] = src.get('sit', False)

def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a))); return t * t * (3 - 2 * t)

def skirt_weights(ob, sex, only=None, from_top=None):
    """Standing cloth that hangs from the waist: the 24 skirt bones by where a vertex is, blended
    into what weights it has (or the pelvis) between `from_top` (default: 2 cm over the hip joints) and 14 cm lower."""
    j = {n: Vector(v) for n, v in canon()[sex]['joints'].items()}
    hip = (j['thigh_L'] + j['thigh_R']) / 2; top = from_top if from_top is not None else hip.z + .02
    z = [j['skirt0_%d' % r].z for r in range(3)]
    rows = get_weights(ob) if len(ob.vertex_groups) else [{} for _ in ob.data.vertices]
    for i, v in enumerate(ob.data.vertices):
        if only and not only(v): continue
        p = v.co; k = smooth(top, top - .14, p.z)
        if k <= 0: continue
        a = (math.atan2(p.x - hip.x, -(p.y - hip.y) / .85) / math.tau * SKIRT_COLS) % SKIRT_COLS; c0 = int(a) % SKIRT_COLS; c1 = (c0 + 1) % SKIRT_COLS; u = a - int(a)
        r = 0 if p.z > z[1] else 1; t = max(0.0, min(1.0, (z[r] - p.z) / (z[r] - z[r + 1])))
        new = {}
        for c, x in ((c0, 1 - u), (c1, u)):
            for rr, y in ((r, 1 - t), (r + 1, t)):
                if x * y > 0: new['skirt%d_%d' % (c, rr)] = x * y * k
        old = rows[i] or {'pelvis': 1.0}; total = sum(old.values())
        if k < 1:
            for n, x in old.items(): new[n] = new.get(n, 0) + x / total * (1 - k)
        rows[i] = new
    set_weights(ob, rows)

def make_rig(sex, sit=False, joints=None):
    """An armature of our bones in the bind pose (for the export and for looking at it)."""
    j = {n: Vector(v) for n, v in canon()[sex]['joints'].items()}
    if sit: j = {n: at for n, (q, at) in sit_turns(sex).items()}
    for n, v in (joints or {}).items(): j[n] = Vector(v)
    arm = bpy.data.armatures.new('pax'); rig = bpy.data.objects.new('pax', arm); bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for n, parent in BONES:
        eb = arm.edit_bones.new(n); eb.head = j[n]; eb.tail = j[n] + Vector((0, 0, .05))
        if parent: eb.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig

def export(objects, sex, path, sit=False, facts=None):
    """Writes meshes in the bind pose (weights = our groups) as one GLB the way the game reads it: no
    pictures, tangents, facing -Z, joint number = bone number; and <path>.json with sizes, joints and `facts`."""
    path = Path(path); own = {}
    for ob in objects:
        if 'joints' in ob and not sit: own = {n: list(a) for n, a in ob['joints'].items()}; break      # (faces are modelled standing)
    rig = make_rig(sex, sit, own)
    turn = Matrix.Rotation(math.pi, 4, 'Z')
    rig.data.transform(turn)
    made = []
    for ob in objects:
        me = ob.data.copy(); me.transform(ob.matrix_world); me.transform(turn)
        new = bpy.data.objects.new(ob.name, me); bpy.context.collection.objects.link(new)
        name = ob.name; ob.name = name + '_src'; new.name = name
        for g in ob.vertex_groups:
            if g.name not in new.vertex_groups: new.vertex_groups.new(name=g.name)
        new.parent = rig; md = new.modifiers.new('pax', 'ARMATURE'); md.object = rig
        made.append(new)
    bpy.ops.object.select_all(action='DESELECT')
    for o in made + [rig]: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path.with_suffix('.part.glb')), export_format='GLB', use_selection=True, export_yup=True, export_tangents=True, export_normals=True, export_texcoords=True,
        export_image_format='NONE', export_skins=True, export_def_bones=False, export_animations=False, export_morph=False, export_influence_nb=4, export_all_influences=False, export_apply=False,
        export_vertex_color='ACTIVE', export_all_vertex_colors=False)
    order_joints(path.with_suffix('.part.glb'))
    info = dict(facts or {}); info['sit'] = sit; info['sex'] = {'M': 'm', 'W': 'w', 'C': 'c'}[sex]
    info['tris'] = [sum(len(p.vertices) - 2 for p in o.data.polygons) for o in made]
    pts = np.array([v.co for v in made[0].data.vertices])
    info['min'] = [round(float(x), 4) for x in (pts[:, 0].min(), pts[:, 2].min(), (-pts[:, 1]).min())]
    info['max'] = [round(float(x), 4) for x in (pts[:, 0].max(), pts[:, 2].max(), (-pts[:, 1]).max())]
    if own: info['joints'] = {n: [round(-a[0], 5), round(a[2], 5), round(a[1], 5)] for n, a in own.items()}
    os.replace(path.with_suffix('.part.glb'), path); part = path.with_suffix('.part.json'); part.write_text(json.dumps(info, indent=1)); os.replace(part, path.with_suffix('.json'))      # (whole or not at all)
    for o in made: bpy.data.objects.remove(o)
    bpy.data.objects.remove(rig)
    for ob in objects:
        if ob.name.endswith('_src'): ob.name = ob.name[:-4]
    return info

def order_joints(path):
    """Rewrites the GLB so that joint n of the skin is bone n of BONES, whatever order the exporter took."""
    raw = Path(path).read_bytes(); size = struct.unpack('<I', raw[12:16])[0]
    g = json.loads(raw[20:20 + size]); rest = 20 + size; blob = bytearray(raw[rest + 8:])
    kinds = {5121: np.uint8, 5123: np.uint16}
    done = set(); table = None
    for s in g.get('skins', []):
        names = [g['nodes'][k]['name'] for k in s['joints']]
        if sorted(names) != sorted(NAMES): raise RuntimeError('bones of the GLB differ: ' + str(set(names) ^ set(NAMES)))
        now = np.array([INDEX[n] for n in names])
        if table is not None and (now != table).any(): raise RuntimeError('two orders of joints')
        table = now; old = {n: i for i, n in enumerate(names)}
        if s['inverseBindMatrices'] not in done:
            done.add(s['inverseBindMatrices'])
            a = g['accessors'][s['inverseBindMatrices']]; v = g['bufferViews'][a['bufferView']]; at = v.get('byteOffset', 0) + a.get('byteOffset', 0)
            m = np.frombuffer(blob, np.float32, len(names) * 16, at).reshape(-1, 16).copy()
            blob[at:at + m.nbytes] = m[[old[n] for n in NAMES]].tobytes()
        nodes = {g['nodes'][k]['name']: k for k in s['joints']}
        s['joints'] = [nodes[n] for n in NAMES]
    for mesh in g['meshes']:
        for prim in mesh['primitives']:
            k = prim['attributes'].get('JOINTS_0')
            if k is None or k in done: continue
            done.add(k); a = g['accessors'][k]; v = g['bufferViews'][a['bufferView']]
            if v.get('byteStride'): raise RuntimeError('interleaved')
            at = v.get('byteOffset', 0) + a.get('byteOffset', 0); kind = kinds[a['componentType']]
            x = np.frombuffer(blob, kind, a['count'] * 4, at).copy(); blob[at:at + x.nbytes] = table[x].astype(kind).tobytes()
    text = json.dumps(g, separators=(',', ':')).encode(); text += b' ' * (-len(text) % 4)
    Path(path).write_bytes(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(blob)) + struct.pack('<I4s', len(text), b'JSON') + text + struct.pack('<I4s', len(blob), b'BIN\0') + bytes(blob))

def write_bodies(folder, given=None):
    """body_{M,W,C}.blend. `given`: a folder with the tailor's dummies of tools/blender/people/bodies.py (body_X with its
    shape keys on rig_X, MPFB's bones): their surface, brought into our two bind poses."""
    for sex in BODIES:
        bpy.ops.wm.read_homefile(use_empty=True)
        src = Path(given) / ('body_' + sex + '.blend') if given else None
        if src is not None and src.exists():
            with bpy.data.libraries.load(str(src)) as (a, b): b.objects = ['body_' + sex, 'rig_' + sex]
            base, rig = b.objects
            for o in (base, rig): bpy.context.collection.objects.link(o)
            base.name = 'given'; bpy.context.view_layer.update()
        else: base, rig = human(sex)
        dummy = src is not None and src.exists()
        blocks = [k.name for k in base.data.shape_keys.key_blocks] if dummy and base.data.shape_keys else []
        for sit in (False, True):
            made = None
            for n in blocks or [None]:
                for k in (base.data.shape_keys.key_blocks if n else []): k.value = float(k.name == n)
                one = to_bind(base, rig, sex, sit)
                if made is None:
                    made = one; made.name = 'body_' + sex + ('_sit' if sit else '')
                    if n: made.shape_key_add(name=n)
                else:
                    made.shape_key_add(name=n).data.foreach_set('co', [x for v in one.data.vertices for x in v.co]); bpy.data.objects.remove(one)
            for k in (made.data.shape_keys.key_blocks if blocks else []): k.value = 0
            make_rig(sex, sit).name = 'pax_' + sex + ('_sit' if sit else '')
        for o in (base, rig): bpy.data.objects.remove(o)
        bpy.ops.outliner.orphans_purge(do_recursive=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(Path(folder) / ('body_' + sex + '.blend')), compress=True)

if __name__ == '__main__' and '--' in sys.argv:
    given = None
    for a in sys.argv[sys.argv.index('--') + 1:]:
        if a == '--canon':
            for sex, d in make_canon().items():
                print('CANON', sex, {n: [round(-v[0], 3), round(v[2], 3), round(v[1], 3)] for n, v in d['joints'].items() if n in ('thigh_R', 'shin_R', 'foot_R', 'chest', 'arm_R', 'fore_R', 'hand_R', 'neck', 'head', 'middle1_R', 'middle3_R', 'thumb1_R')})
        if a.startswith('--given='): given = a[8:]
        if a.startswith('--bodies='): write_bodies(a[9:], given)
