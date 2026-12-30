"""Heads of the new passengers, first step: the shape. MPFB base (CC0) + its face targets + our own modelling."""
import bpy, sys, os
from pathlib import Path
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import skeleton as sk
from bodies import coords, ramp

def target_dir():
    m = next(m for m in list(sys.modules) if m.endswith('mpfb.services.targetservice'))
    return Path(sys.modules[m].__file__).resolve().parents[1] / 'data' / 'targets'

def add_targets(base, wanted):
    """wanted: {'nose/nose-width2': .3 (minus = the opposite), 'eyes/eye-bag': .4 (both sides), 'asym/asym-jaw-1-l': .2}"""
    TS = sk.imp('mpfb.services.targetservice', 'TargetService'); root = target_dir()
    pairs = [('-incr', '-decr'), ('-up', '-down'), ('-out', '-in'), ('-forward', '-backward'), ('-convex', '-concave')]
    for key, value in wanted.items():
        folder, name = key.split('/'); value = float(value)
        stems = [name] if (root / folder / (name + '.target.gz')).exists() else []
        if not stems:
            for plus, minus in pairs:
                for pre in ('', 'l-', 'r-'):
                    f = pre + name + (plus if value > 0 else minus)
                    if (root / folder / (f + '.target.gz')).exists(): stems.append(f)
                if stems: break
        if not stems: raise ValueError('no target ' + key)
        for f in stems: TS.load_target(base, str(root / folder / (f + '.target.gz')), weight=abs(value), name=folder + '.' + f)

class Head:
    """The skin of a head in the STAND bind pose, all 13,380 points of the base mesh (numbers stay the same for every head)."""
    pass

def shape(sex, macros=None, targets=None, race=None):
    bpy.ops.wm.read_homefile(use_empty=True)
    h = Head(); h.sex = sex
    base, rig = sk.human(sex); std = sk.to_bind(base, rig, sex); body = coords(std.data)
    for o in (base, rig, std): bpy.data.objects.remove(o)
    ch = dict(macros or {})
    if race: ch['race'] = race
    base, rig = sk.human(sex, **ch)
    # (The rig is made for the finished face: eyes and jaw sit where they do then.)
    bpy.data.objects.remove(rig)
    add_targets(base, targets or {})
    bpy.context.view_layer.update()
    HS = sk.imp('mpfb.services.humanservice', 'HumanService'); rig = HS.add_builtin_rig(base, 'default')
    names = {g.index: g.name for g in base.vertex_groups if g.name in ('lips', 'ears', 'scalp', 'fingernails', 'toenails')}
    h.groups = {n: np.zeros(13380, bool) for n in names.values()}
    for v in base.data.vertices[:13380]:
        for g in v.groups:
            if g.group in names: h.groups[names[g.group]][v.index] = True
    ob = sk.to_bind(base, rig, sex); me = ob.data
    at = coords(me); neck = sk.canon()[sex]['joints']['neck'][2]
    # Below the neck every head of a sex is the standard body.
    k = ramp(neck + .005, neck + .045, at[:, 2] * .5 + body[:, 2] * .5)
    ys = at[:, 1]; k = np.where((ys < -.05) & (body[:, 2] > neck + .02), np.maximum(k, ramp(neck + .02, neck + .03, body[:, 2])), k)
    h.at = body + (at - body) * k[:, None]; h.body = body; h.k = k
    h.faces = [tuple(p.vertices) for p in me.polygons]
    uv = np.zeros(len(me.loops) * 2); me.uv_layers.active.data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
    h.uv = [uv[list(p.loop_indices)] for p in me.polygons]
    h.rows = sk.get_weights(ob); h.joints = {n: np.array(list(v)) for n, v in ob['joints'].items()}; h.neck = neck
    # The eyeballs of the base mesh: centre and radius.
    for s, g in (('L', 'helper-l-eye'), ('R', 'helper-r-eye')):
        full = eye_points(base, rig, g, sex)
        c = (full.max(0) + full.min(0)) / 2; h.joints['eye_' + s] = c; setattr(h, 'eye_r_' + s, float((full.max(0) - full.min(0)).max() / 2))
    for o in (base, rig, ob): bpy.data.objects.remove(o)
    return h

def eye_points(base, rig, group, sex):
    off = [md for md in base.modifiers if md.type == 'MASK']
    for md in off: md.show_viewport = False
    gi = base.vertex_groups[group].index
    ids = [v.index for v in base.data.vertices if any(g.group == gi for g in v.groups)]
    ob = sk.to_bind(base, rig, sex)
    for md in off: md.show_viewport = True
    p = coords(ob.data)[ids]; bpy.data.objects.remove(ob); return p

def subdivided(at, faces, uv, levels, more=()):
    """Catmull-Clark points, faces and UVs; the first len(at) points are those of the coarse mesh."""
    me = bpy.data.meshes.new('s'); me.from_pydata(at.tolist(), [], faces); lay = me.uv_layers.new(name='uv')
    lay.data.foreach_set('uv', np.concatenate(uv).ravel())
    for k, u in enumerate(more): me.uv_layers.new(name='uv%d' % (k + 2)).data.foreach_set('uv', np.concatenate(u).ravel())
    ob = bpy.data.objects.new('s', me); bpy.context.collection.objects.link(ob)
    md = ob.modifiers.new('s', 'SUBSURF'); md.levels = levels; md.render_levels = levels; md.uv_smooth = 'PRESERVE_BOUNDARIES'
    dg = bpy.context.evaluated_depsgraph_get(); out = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    bpy.data.objects.remove(ob); return out

# ---------------------------------------------------------------- looking at it (Cycles on the processor, clay)
def preview(items, path, size=(420, 520), views=(0, 38, 90), samples=24, lens=.30, focus=None, light=1.0):
    """items: [[objects]] one list a row's column; each is seen from every view."""
    s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = samples; s.cycles.use_denoising = True
    s.render.resolution_x, s.render.resolution_y = size; s.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.55, .6, .7, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .7 * light
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); s.collection.objects.link(cam); s.camera = cam; cam.data.lens = 85
    key = bpy.data.objects.new('key', bpy.data.lights.new('key', 'AREA')); s.collection.objects.link(key); key.data.energy = 22 * light; key.data.size = .6
    files = []
    for n, obs in enumerate(items):
        for x in bpy.data.objects:
            if x.type == 'MESH': x.hide_render = x not in obs
        c = Vector(focus[n] if focus else (0, -.03, 1.5))
        for a in views:
            r = np.radians(a); d = Vector((np.sin(r), -np.cos(r), .04)); cam.location = c + d * (lens * 85 / 36 * 1.05)
            cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
            key.location = c + Vector((-.9, -1.1, .9)); key.rotation_euler = (c - key.location).to_track_quat('-Z', 'Y').to_euler()
            f = '%s-%d-%d.png' % (path, n, a); s.render.filepath = f; bpy.ops.render.render(write_still=True); files.append(f)
    sheet(files, path + '.jpg', len(views)); 
    for f in files: os.remove(f)

def sheet(files, out, cols):
    import OpenImageIO as oiio
    im = [oiio.ImageBuf(f).get_pixels(oiio.UINT8)[:, :, :3] for f in files]
    while len(im) % cols: im.append(np.zeros_like(im[0]))
    a = np.concatenate([np.concatenate(im[i:i + cols], 1) for i in range(0, len(im), cols)], 0)
    b = oiio.ImageBuf(oiio.ImageSpec(a.shape[1], a.shape[0], 3, oiio.UINT8)); b.set_pixels(oiio.ROI(), np.ascontiguousarray(a)); b.write(out)

def seen(h):
    """Faces of the head and bib that anybody can see from outside (not the mouth, the sockets, the ear's canal)."""
    from mathutils.bvhtree import BVHTree
    import math
    from skin import island
    neck = h.neck; axis_y = sk.canon()[h.sex]['joints']['neck'][1]
    pts = [Vector(p) for p in h.at]; faces = list(h.faces); pts2 = list(pts)
    for s in 'LR':
        c = h.joints['eye_' + s]; r = getattr(h, 'eye_r_' + s) * .985; n0 = len(pts2)
        for i in range(13):
            for j in range(24):
                a = math.pi * i / 12; b = math.tau * j / 24; pts2.append(Vector((c[0] + r * math.sin(a) * math.cos(b), c[1] + r * math.cos(a), c[2] + r * math.sin(a) * math.sin(b))))
        for i in range(12):
            for j in range(24): faces.append((n0 + i * 24 + j, n0 + i * 24 + (j + 1) % 24, n0 + (i + 1) * 24 + (j + 1) % 24, n0 + (i + 1) * 24 + j))
    tree = BVHTree.FromPolygons(pts2, faces, epsilon=0.0)
    g = (1 + 5 ** .5) / 2; dirs = []
    for i in range(160):
        z = 1 - 2 * (i + .5) / 160; q = math.sqrt(1 - z * z); dirs.append(Vector((math.cos(math.tau * i / g) * q, math.sin(math.tau * i / g) * q, z)))
    from mathutils.kdtree import KDTree
    own = np.nonzero(h.groups['ears'])[0]; ears = KDTree(len(own)); [ears.insert(Vector(h.at[i]), int(i)) for i in own]; ears.balance()
    keep = []
    for i, f in enumerate(h.faces):
        q = [pts[k] for k in f]; c = sum(q, Vector()) / len(q)
        if c.z < neck - .14 or abs(c.x) > .13: continue
        if c.z < neck + .01:      # the bib: 13 cm down in front, 10 behind, 9 to the sides
            low = neck - (.13 if c.y < axis_y else .10) * math.sqrt(max(0, 1 - (c.x / .108) ** 2))
            if c.z < low or abs(c.x) > .108: continue
        if c.z < neck + .075 and island(h.uv[i]) in ('head', 'body'): keep.append(i); continue      # throat, neck and shoulders are whole
        if abs(c.x) > .03 and c.z < neck + .115 and island(h.uv[i]) == 'head': keep.append(i); continue      # the corner of the jaw and under it
        if abs(c.x) > .035 and island(h.uv[i]) == 'head' and ears.find(c)[2] < .024: keep.append(i); continue      # behind the ear: one looks in there when it stands off
        n = (q[2] - q[0]).cross(q[3 % len(q)] - q[1]).normalized(); start = c + n * 2e-4; open_ = 0
        for d in dirs:
            if d.dot(n) > .05 and tree.ray_cast(start, d, .6)[0] is None:
                open_ += 1
                if open_ > 1: keep.append(i); break
    # Small holes (a bent face hides its own middle): a face whose neighbours are mostly seen is seen.
    edge = {}
    for i, f in enumerate(h.faces):
        for a, b in zip(f, f[1:] + f[:1]): edge.setdefault((min(a, b), max(a, b)), []).append(i)
    keep = set(keep)
    for _ in range(3):
        more = [i for i, f in enumerate(h.faces) if i not in keep and sum(any(k in keep for k in edge[(min(a, b), max(a, b))] if k != i) for a, b in zip(f, f[1:] + f[:1])) >= len(f) - 1]
        keep |= set(more)
    # What is left as a small island in the middle of seen skin is a hole too (nape, throat).
    kind = {i: island(h.uv[i]) for i in range(len(h.faces))}; todo = {i for i in range(len(h.faces)) if i not in keep and kind[i] in ('head', 'body')}
    while todo:
        part, stack = set(), [todo.pop()]; whole = True
        while stack:
            i = stack.pop(); part.add(i); f = h.faces[i]
            for a, b in zip(f, f[1:] + f[:1]):
                n = edge[(min(a, b), max(a, b))]
                if len(n) < 2: whole = False
                for k in n:
                    if k in todo: todo.discard(k); stack.append(k)
                    elif k not in keep and k not in part: whole = False
        if whole and len(part) <= 24 and all((lambda c: c[2] < h.neck + .10 or (abs(c[0]) > .035 and c[2] < h.joints['eye_L'][2] - .055))(np.mean([h.at[j] for j in h.faces[i]], axis=0)) for i in part): keep |= part
    return sorted(keep)

def coarse(h, s):
    """The game's mesh: the base mesh's points on the smooth surface, its normals, the atlas UVs."""
    from skin import to_uv
    ids = sorted({i for f in s.faces for i in f}); at = s.high_at; no = s.high_no
    # (Blender's subdivision keeps the coarse points first, in their order.)
    me = bpy.data.meshes.new('low'); new = {k: n for n, k in enumerate(ids)}
    me.from_pydata([at[i].tolist() for i in ids], [], [tuple(new[i] for i in f) for f in s.faces])
    me.uv_layers.new(name='uv').data.foreach_set('uv', np.concatenate([to_uv(u) for u in s.new]).ravel())
    for p in me.polygons: p.use_smooth = True
    me.normals_split_custom_set_from_vertices([no[i].tolist() for i in ids]); me.update()
    return me, ids
