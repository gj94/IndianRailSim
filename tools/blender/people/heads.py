"""The heads of the new passengers: head_<name>.glb, its three maps and json (contract: people.md, part A).

  export BLENDER_USER_RESOURCES=<a copy of .local/mpfb/profile>
  blender --background --python tools/blender/people/heads.py -- [--only=w01,m01] [--quick] [--out=assets/models/passengers] [--work=DIR]
  <godot> --headless --path . --script res://tools/people_webp.gd -- DIR assets/models/passengers [head_w01,...]      (PNG -> WebP)
"""
import bpy, sys, os, json, math, time
from pathlib import Path
import math
import numpy as np
from mathutils import Vector
HERE = Path(__file__).resolve().parent; ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
import skeleton as sk, raster as R, face as F, skin as S, hair as H, worn as W
from bodies import ramp
from people_list import HEADS

SIZE = 2048
CLOCK = [time.time()]
def tick(what): print('HEAD %-18s %.1f s' % (what, time.time() - CLOCK[0]), flush=True); CLOCK[0] = time.time()

def skin_mesh(h, s, mesh, line, k, part, want=4900, hidden=None, bald=False):
    """The skin's triangles into `mesh`, without what lies well under the hair; the face stays as it is, neck, shoulders and scalp get fewer."""
    at = s.high_at; inside = line.height(at[:len(h.at)]) if line else np.full(len(h.at), -1.0); px0 = part if part is not None else 9; faces, uv = [], []; hid = hidden(at[:len(h.at)]) if hidden else None
    if bald: inside = np.full(len(h.at), -1.0)      # (skin shows there: all of it stays)
    for f, u in zip(s.faces, s.new):      # (at the back it reaches further up under the hair: a head that bows showed a gap between the two)
        if line and min(inside[list(f)]) > (.058 if min(at[i][1] for i in f) > k.c[1] + .015 else .022) and min(abs(at[i][0] - px0) for i in f) > .014 and min(at[i][2] for i in f) > h.neck + .03: continue
        if hid is not None and hid[list(f)].all(): continue
        faces.append(f); uv += [(q[0] / SIZE, 1 - q[1] / SIZE) for q in u]
    if line:      # under the hair the scalp lies a little deeper, or coarse triangles of it would come through
        deep = ramp(.001, .010, inside) * (1 - .6 * ramp(.012, .004, np.abs(at[:len(h.at), 0] - px0))) * ramp(h.neck + .05, h.neck + .07, at[:len(h.at), 2]) * (1 - np.asarray(h.groups['ears'], float)); at = at.copy(); at[:len(h.at)] -= s.high_no[:len(h.at)] * (.0032 * deep)[:, None]
    used = sorted({i for f in faces for i in f}); new = {i: j for j, i in enumerate(used)}; me = bpy.data.meshes.new('skin'); me.from_pydata(at[used].tolist(), [], [tuple(new[i] for i in f) for f in faces]); lay = me.uv_layers.new(name='uv'); lay.data.foreach_set('uv', np.array(uv).ravel())
    ob = bpy.data.objects.new('skin', me); bpy.context.scene.collection.objects.link(ob); g = ob.vertex_groups.new(name='fewer'); m = s.m; e = m['eye']; f_ = m['f']
    count_ = {}
    for q in faces:
        for a, b in zip(q, q[1:] + q[:1]): count_[(min(a, b), max(a, b))] = count_.get((min(a, b), max(a, b)), 0) + 1
    rim = {i for e_, c in count_.items() if c == 1 for i in e_}      # where the skin ends: at the lips and lids it must not draw back, or one looks into the head
    for j, i in enumerate(used):
        p = at[i]; near = np.hypot(p[0] / 1.1, p[2] - e[2] + .03 * f_) / f_; face = ramp(.075, .055, near) * ramp(.055, .03, p[1] - e[1]); w = (1 - .97 * face) * (.45 if p[2] < h.neck + .05 else 1.0); w *= .55 if h.groups['ears'][i] else 1.0; w *= .3 if bald and p[2] > e[2] + .02 else 1.0;
        if line and i < len(h.at) and p[2] > h.neck + .045:      # along the edge of the hair and down the nape it stays round, or the hair stands off it or lets it through
            q_ = inside[i] if not bald else line.height(p[None])[0]; w *= .25 if p[1] < e[1] + .06 and p[2] > e[2] + .02 and -.012 < q_ < .030 else .22 if p[1] > e[1] + .06 and -.07 < q_ < .014 else 1.0
        eye = min(np.hypot(p[0] - m['eye_' + q][0], p[2] - m['eye_' + q][2]) for q in 'LR'); w = 0.0 if (eye < .017 * f_ and face > .5) or (i in rim and near < .075 and p[1] < e[1] + .05) else w; g.add([j], float(w), 'REPLACE')
    count = sum(len(f) - 2 for f in faces); bpy.context.view_layer.objects.active = ob
    if count > want:
        t = ob.modifiers.new('t', 'TRIANGULATE'); t.quad_method = 'SHORTEST_DIAGONAL'; bpy.ops.object.modifier_apply(modifier='t'); md = ob.modifiers.new('d', 'DECIMATE'); md.ratio = want / count; md.vertex_group = 'fewer'; md.vertex_group_factor = 1.0; bpy.ops.object.modifier_apply(modifier='d')
    me = ob.data; near = KD(at[:len(h.at)], used); index = {}; A, N, P, B, tri = [], [], [], [], []; me.calc_loop_triangles(); lu = np.zeros(len(me.loops) * 2); me.uv_layers['uv'].data.foreach_get('uv', lu); lu = lu.reshape(-1, 2)
    if count > want: mend_seams(me, lu, faces, uv, at, s)
    for t in me.loop_triangles:
        ids = []
        for i, l in zip(t.vertices, t.loops):
            key = (i, round(lu[l][0] * 4096), round(lu[l][1] * 4096))
            if key not in index:
                p = np.array(me.vertices[i].co); index[key] = len(A); A.append(p); q_, _, i_ = k.near(p); N.append(k._smooth(q_, i_) if near(p)[1] > 1e-5 else s.high_no[near(p)[0]]); P.append((lu[l][0] * SIZE, (1 - lu[l][1]) * SIZE)); B.append(h.rows[near(p)[0]])
            ids.append(index[key])
        tri.append(tuple(ids))
    tri = unfold(A, N, tri); bpy.data.objects.remove(ob); mesh.add(A, N, P, tri, 0, bone=B); return len(tri)

GRID = [(a, b, 10 - a - b) for a in range(11) for b in range(11 - a)]
def mend_seams(me, lu, faces, uv, at, s):
    """Where thinning joins two vertices across a seam, a triangle ends up between two patches of the atlas, on nothing (a dark
    triangle on the neck). Such a triangle, and no other, is moved onto the patch of one of its corners."""
    from mathutils.kdtree import KDTree
    paint = np.zeros((SIZE, SIZE), np.float32); w = s.where; paint[w[:, 0], w[:, 1]] = 1; paint = R.blur(paint, 4) > .02; places = {}; n = 0
    for f in faces:
        for i in f: places.setdefault((i, round(uv[n][0] * SIZE), round(uv[n][1] * SIZE)), uv[n]); n += 1
    keys = list(places); tree = KDTree(len(keys)); [tree.insert(Vector(at[k[0]]), j) for j, k in enumerate(keys)]; tree.balance(); mended = 0
    bare = lambda q: not paint[min(SIZE - 1, max(0, int((1 - q[1]) * SIZE))), min(SIZE - 1, max(0, int(q[0] * SIZE)))]
    for t in me.loop_triangles:
        q = lu[list(t.loops)]
        if not any(bare((a * q[0] + b * q[1] + c * q[2]) / (a + b + c)) for a, b, c in GRID): continue
        p = [np.array(me.vertices[i].co) for i in t.vertices]; best = None
        for g in range(3):      # all three onto the patch of one of them: the one that moves them least
            if bare(q[g]): continue
            new = [q[g]] * 3; cost = 0.0
            for k in range(3):
                if k == g: continue
                far = np.linalg.norm(p[k] - p[g]) * 9000 / SIZE + 30 / SIZE
                got = next(((places[keys[j]], d) for _, j, d in tree.find_n(Vector(p[k]), 60) if np.linalg.norm(np.array(places[keys[j]]) - q[g]) < far and not any(bare(q[g] + (np.array(places[keys[j]]) - q[g]) * u) for u in (.2, .35, .5, .65, .8, 1))), None)
                if got is None: cost = 9.0; break
                new[k] = got[0]; cost += got[1]
            if cost < 9.0 and (best is None or cost < best[0]): best = (cost, new)
        if best is None: print('HEAD bare triangle left at', np.round(p[0], 3)); continue
        for k in range(3): lu[t.loops[k]] = best[1][k]
        mended += 1
    if mended: print('HEAD mended', mended, 'triangles at the seams')

def cloth_open(mesh, keep, h, size, rays=40):
    """How open each vertex of a scarf is, spread over its place in the atlas."""
    from mathutils.bvhtree import BVHTree
    ids = [i for i, q in enumerate(mesh.kind) if q == 120]; tree = BVHTree.FromPolygons([Vector(p) for p in mesh.at], [t for t in mesh.tri]); rng = np.random.default_rng(1); d = rng.normal(0, 1, (rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True); val = []
    for i in ids:
        p, n = np.array(mesh.at[i]), np.array(mesh.no[i]); q = d * np.where(d @ n < 0, -1, 1)[:, None]; w = q @ n; val.append(1 - sum(b for a, b in zip(q, w) if tree.ray_cast(Vector(p + n * .0015 + a * .001), Vector(a), .09)[0] is not None) / w.sum())
    px = np.array([(mesh.uv[i][0] * SIZE, (1 - mesh.uv[i][1]) * SIZE) for i in ids]); num = np.zeros((SIZE // 8, SIZE // 8), np.float32); den = num.copy(); x, y = np.clip((px / 8).astype(int), 0, SIZE // 8 - 1).T; np.add.at(num, (y, x), np.array(val, np.float32)); np.add.at(den, (y, x), 1); num, den = R.blur(num, 2.2), R.blur(den, 2.2); near = num / np.maximum(den, 1e-6); near[den < 1e-5] = 1
    return np.clip(.25 + .75 * R.blur(np.kron(near, np.ones((8, 8), np.float32)), 4), 0, 1)

def KD(at, ids):
    from mathutils.kdtree import KDTree
    t = KDTree(len(ids))
    for i in ids: t.insert(Vector(at[i]), i)
    t.balance(); 
    def f(p): c, i, d = t.find(Vector(p)); return i, d
    return f

def to_blender(mesh, name):
    # (Every triangle is wound the way its normals look: the game turns the normals of a triangle that it sees from behind, and hair lit from inside is black.)
    A, N, T = np.array(mesh.at), np.array(mesh.no), np.array(mesh.tri); back = (np.cross(A[T[:, 1]] - A[T[:, 0]], A[T[:, 2]] - A[T[:, 0]]) * N[T].sum(1)).sum(1) < 0; T[back] = T[back][:, ::-1]; mesh.tri = [tuple(int(i) for i in t) for t in T]
    me = bpy.data.meshes.new(name); me.from_pydata(mesh.at, [], mesh.tri); me.update()
    lay = me.uv_layers.new(name='uv'); lv = np.zeros(len(me.loops), int); me.loops.foreach_get('vertex_index', lv); lay.data.foreach_set('uv', np.array(mesh.uv)[lv].ravel()); two = me.uv_layers.new(name='uv2'); flat = np.zeros((len(mesh.at), 2)); [flat.__setitem__(i, q) for i, q in mesh.two.items()]; two.data.foreach_set('uv', flat[lv].ravel()); me.uv_layers.active = lay
    c = me.color_attributes.new('what', 'FLOAT_COLOR', 'POINT'); col = np.zeros((len(mesh.at), 4)); col[:, 0] = np.array(mesh.kind) / 255; col[:, 1] = (np.array(mesh.kind) == 120) * 240 / 255; col[:, 2] = np.array(mesh.some) / 255; col[:, 3] = np.clip(np.array(mesh.loose, float), 0, 1) if max(mesh.loose, default=0) <= 1 else np.clip(np.array(mesh.loose, float), 0, 255) / 255
    c.data.foreach_set('color', col.ravel()); me.color_attributes.active_color = c
    for p in me.polygons: p.use_smooth = True
    me.normals_split_custom_set_from_vertices(mesh.no); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); return ob

def occlusion(h, s, mesh, keep, size=1024, samples=96):
    """How open each place of the skin is, with hair, eyes and shoulders where they are."""
    skin = H.Mesh(); rest = H.Mesh(); kinds = np.array(mesh.kind)
    def part(keep):
        m = H.Mesh(); ids = np.nonzero(keep)[0]; new = -np.ones(len(kinds), int); new[ids] = np.arange(len(ids)); m.add(np.array(mesh.at)[ids], np.array(mesh.no)[ids], np.zeros((len(ids), 2)), [tuple(new[i] for i in t) for t in mesh.tri if keep[t[0]]], 0); m.uv = [mesh.uv[i] for i in ids]; return m
    a = to_blender(part(kinds == 0), 'ao_skin'); b = to_blender(part(kinds != 0), 'ao_rest')
    # (What the head carries itself would lie in its own shade.)
    own = set(keep); low = [f for i, f in enumerate(h.faces) if i not in own and h.body[list(f)][:, 2].max() < h.neck - .02]; me = bpy.data.meshes.new('body'); me.from_pydata(h.body.tolist(), [], low); body = bpy.data.objects.new('ao_body', me); bpy.context.scene.collection.objects.link(body)
    img = bpy.data.images.new('ao', size, size, float_buffer=True); m = bpy.data.materials.new('ao'); m.use_nodes = True; t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = img; m.node_tree.nodes.active = t; a.data.materials.append(m)
    # Hair lets some light by: single cards count half.
    g = bpy.data.materials.new('half'); g.use_nodes = True; nt = g.node_tree; mix = nt.nodes.new('ShaderNodeMixShader'); tr = nt.nodes.new('ShaderNodeBsdfTransparent'); mix.inputs[0].default_value = .6; nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(nt.nodes['Principled BSDF'].outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], nt.nodes['Material Output'].inputs[0]); b.data.materials.append(g)
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = samples; w = bpy.data.worlds.new('w'); sc.world = w; w.light_settings.distance = .11
    bpy.ops.object.select_all(action='DESELECT'); a.select_set(True); bpy.context.view_layer.objects.active = a; bpy.ops.object.bake(type='AO', margin=6)
    x = np.zeros(size * size * 4, np.float32); img.pixels.foreach_get(x); x = x.reshape(size, size, 4)[::-1, :, 0]
    for o in (a, b, body): bpy.data.objects.remove(o)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE] + .5; big = R.sample(R.blur(x, 1), xx.ravel() * size / SIZE, yy.ravel() * size / SIZE).reshape(SIZE, SIZE); return np.clip(big, 0, 1)

def flat_colours(col, orm):
    for name, (c, ro) in {'gold': ((.72, .42, .09), .25), 'frame': ((.018, .016, .016), .3), 'pottu': ((.30, .012, .018), .7), 'paste': ((.56, .40, .22), .9), 'flower': ((.80, .78, .66), .6), 'steel': ((.55, .55, .56), .25), 'glass': ((.02, .02, .022), .05), 'black': ((.012, .010, .010), .5), 'cloth': ((.7, .7, .7), .9)}.items():
        x, y = H.FLAT[name]; col[y:y + 44, x:x + 44] = (*R.to_srgb(np.array(c)), 1); orm[y:y + 44, x:x + 44] = (1, ro, 0, 0)

def build(name, out, work, quick=False):
    d = HEADS[name]; h = F.shape(d['sex'], d['macros'], d['targets'], d.get('race')); h.canon = {n: np.array(v) for n, v in sk.canon()[h.sex]['joints'].items()}; tick(name + ' shape')
    keep = F.seen(h); s = S.surface(h, keep)
    if quick: s.m = S.marks(h); s.look = d['look']      # (the shape of the hair only: the maps of the last full run stay)
    else: S.paint(h, s, d['look'])
    tick('skin')
    k = H.Skull(h, s); line = H.Hairline(k, **d.get('line', {})); mesh = H.Mesh()
    if not quick: H.paint_scalp(s, k, line, **d.get('scalp', {})); H.brows(s, k, **d['brows']) if d.get('brows') and not quick else None
    if not quick: H.lid_paint(s, k, .6 if d['sex'] == 'M' else .9)
    if d.get('slim') and not quick: H.slim_brows(s, k, d['slim'])
    if d.get('stubble') and not quick: H.stubble(s, k, **d['stubble'])
    tick('painted hair')
    n0 = skin_mesh(h, s, mesh, line, k, (d.get('scalp', {}).get('part') or (None,))[0], hidden=d['covered'](k) if 'covered' in d else None, bald=d.get('scalp', {}).get('bald') is not None, want=d.get('skin', 4900)); iris = {}
    for q in 'LR': iris[q] = H.eyeball(mesh, k, q, d.get('gaze', (0, 0)))
    eyes_end = len(mesh.tri); H.lashes(mesh, k, d.get('lashes', 1.0)); n1 = len(mesh.tri)
    d['hair'](mesh, k, line, s); print('HEAD triangles: skin %d, eyes and lashes %d, hair and the rest %d, all %d' % (n0, n1 - n0, len(mesh.tri) - n1, len(mesh.tri))); tick('hair')
    if quick == 'light': light(h, s, mesh, keep, work, 'head_' + name, d.get('grey', 0))
    if quick: return finish(d, h, mesh, name, out, work, lower(d, h, mesh, k, line, s, eyes_end))
    # --- maps
    skin_only = H.Mesh(); kinds = np.array(mesh.kind); ids = np.nonzero(kinds == 0)[0]; skin_only.add(np.array(mesh.at)[ids], np.array(mesh.no)[ids], np.zeros((len(ids), 2)), [t for t in mesh.tri if kinds[t[0]] == 0], 0); skin_only.uv = [mesh.uv[i] for i in ids]
    low = to_blender(skin_only, 'low'); nor, ok = S.normal_map(s, low.data); bpy.data.objects.remove(low); tick('normals')
    ao = occlusion(h, s, mesh, keep); tick('occlusion')
    col = np.zeros((SIZE, SIZE, 4), np.float32); col[..., :3] = R.to_srgb(s.lin); col[..., 3] = 1; wide = s.mask
    orm = np.stack([np.where(wide, ao, 1), R.fill(S.full(s, s.rough), wide), R.fill(S.full(s, s.thin), wide), np.zeros((SIZE, SIZE))], 2); orm[..., 0] = R.fill(np.where(wide, ao, 1).astype(np.float32), wide)
    strips_into(col, orm, nor, d.get('grey', 0))
    if 120 in kinds:      # a scarf takes the strips' room: white (no wear), open, and its fabric shows
        x0, x1, y0, y1 = W.CLOTH; cloth = np.zeros((SIZE, SIZE), bool); cloth[y0 - 4:y1 + 4, x0 - 4:x1 + 4] = True; col[cloth] = 1; nor[cloth] = (0, 0, 1); orm[cloth] = (1, .8, .55, 1); orm[..., 0] = np.where(cloth, cloth_open(mesh, keep, h, ao.shape[0]), orm[..., 0])
    e = np.zeros((SIZE, SIZE), bool); e[1940:, 1300:] = True; nor[e] = (0, 0, 1)
    for q in 'LR': H.paint_eye(col, orm, nor, q, *iris[q], seed=d['look'].get('seed', 1), **d.get('eyes', {}))
    flat_colours(col, orm); tick('maps')
    out.mkdir(parents=True, exist_ok=True); full = 'head_' + name
    R.write(work / (full + '_colour.png'), col); R.write(work / (full + '_normal.png'), nor * .5 + .5); R.write(work / (full + '_orm.png'), orm)
    tick('files')
    finish(d, h, mesh, name, out, work, lower(d, h, mesh, k, line, s, eyes_end))

def strips_into(col, orm, nor, grey=0.0):
    """The strands' part of the three maps."""
    A, V, HT, T, G = H.strands(); G = np.clip(.5 + .50 * (R.blur(G, 1.1) - .5) + .10 * (R.blur(np.random.default_rng(4).random(G.shape).astype(np.float32), 7) - .5) * 8, 0, 1)
    # Which hairs are grey: spread evenly over 0..1 (they lay so close together that a head was all white or all black).
    x0, x1, y0, y1 = H.STRIP['full']; full = G[y0 + 60:y1 - 60, x0:x1]; at_ = np.linspace(0, 1, 65); G = np.interp(G, np.quantile(full, at_) + at_ * 1e-6, at_).astype(np.float32); G = .5 + .11 * (G - .5)      # (the shader's step from dark to grey is .1 to .15 wide: so each hair is a mixture, and neighbours are alike)
    area = np.zeros((SIZE, SIZE), bool)
    for x0, x1, y0, y1 in H.STRIP.values(): area[y0 - 2:y1 + 2, x0 - 2:x1 + 2] = True
    area[H.TOP - 4:, :1022] = True
    # (Gaps take the grey of the strand beside them, for the smaller levels. Strands differ a little only: dark hair is one mass.)
    grown = R.fill(V.astype(np.float32), A > .25, 40); V = (.5 + (.50 if grey else 1.0) * (np.where(A > .25, V, grown) - .5)) * (1 - .30 * ramp(.16, .0, T));      # (darker at the roots)
    g = R.to_srgb(np.clip(.2159 * (.30 + 1.4 * V), 0, 1)); col[area] = np.stack([g, g, g, A], 2)[area]
    orm[area] = np.stack([np.clip(.62 + .42 * HT, 0, 1), .44 + .12 * (1 - V), T, G], 2)[area]
    dh = R.blur(HT, 1); gx = (np.roll(dh, -1, 1) - np.roll(dh, 1, 1)) * 1.0; n_ = np.stack([-gx, np.zeros_like(gx), np.ones_like(gx)], 2); n_ /= np.linalg.norm(n_, axis=2, keepdims=True); nor[area] = n_[area]

def light(h, s, mesh, keep, work, full, grey):
    """--light: the shape anew; in the finished maps only the occlusion of the skin and the strands (a minute instead of five)."""
    maps = {}
    for q in ('_colour', '_normal', '_orm'):
        i = bpy.data.images.load(str(work / (full + q + '.png'))); i.colorspace_settings.name = 'Non-Color'; i.alpha_mode = 'CHANNEL_PACKED'; x = np.zeros(SIZE * SIZE * 4, np.float32); i.pixels.foreach_get(x); maps[q] = x.reshape(SIZE, SIZE, 4)[::-1].copy(); bpy.data.images.remove(i)
    col, nor, orm = maps['_colour'], maps['_normal'][..., :3] * 2 - 1, maps['_orm']
    wide = s.mask; ao = R.fill(np.where(wide, occlusion(h, s, mesh, keep), 1).astype(np.float32), wide); near = R.blur(wide.astype(np.float32), 3) > .02
    for x0, x1, y0, y1 in H.STRIP.values(): near[y0 - 2:y1 + 2, x0 - 2:x1 + 2] = False
    near[H.TOP - 4:, :1022] = False; near[1940:, 1300:] = False; scarf = 120 in mesh.kind
    if scarf: x0, x1, y0, y1 = W.CLOTH; near[y0 - 4:y1 + 4, x0 - 4:x1 + 4] = False
    orm[..., 0] = np.where(near, ao, orm[..., 0])
    if not scarf:
        low = {q: v[1940:, 1300:].copy() for q, v in (('c', col), ('n', nor), ('o', orm))}; strips_into(col, orm, nor, grey); col[1940:, 1300:], nor[1940:, 1300:], orm[1940:, 1300:] = low['c'], low['n'], low['o']
        flat_colours(col, orm)
    R.write(work / (full + '_colour.png'), col); R.write(work / (full + '_normal.png'), nor * .5 + .5); R.write(work / (full + '_orm.png'), orm); tick('occlusion and strands alone')

def is_cut(mesh, t):
    """True for a triangle that needs the strands' alpha: cards, lashes, lenses, and the first and last band of a shell, where it breaks up into hairs."""
    if mesh.kind[t[0]] != 80: return mesh.kind[t[0]] == 240
    x0, x1, y0, y1 = H.STRIP['full']; x = [mesh.uv[i][0] * SIZE for i in t]; v = [((1 - mesh.uv[i][1]) * SIZE - y0) / (y1 - y0) for i in t]
    return max(x) > x1 + 2 or min(v) < .028 or max(v) > .905

def mesh_strip(mesh, t):
    """True for cards of moustache and beard, which are few and must keep their shape."""
    x0, _, y0, _ = H.STRIP['stache']; return mesh.uv[t[0]][0] * SIZE >= x0 - 1 and (1 - mesh.uv[t[0]][1]) * SIZE >= y0 - 1

def part(mesh, tris):
    """Those triangles as a mesh of their own."""
    ids = sorted({i for t in tris for i in t}); new = {i: j for j, i in enumerate(ids)}; m = H.Mesh()
    for a in ('at', 'no', 'uv', 'kind', 'some', 'loose', 'bone'): setattr(m, a, [getattr(mesh, a)[i] for i in ids])
    m.tri = [tuple(new[i] for i in t) for t in tris]; m.two = {new[i]: q for i, q in mesh.two.items() if i in new}; return m

def unfold(at, no, tris):
    """Thinning now and then lays the skin over itself in a small fold (one triangle the wrong way round): in the baked light it
    shades itself and is a black speck. The edge it shares with the triangle over it is laid the other way, and the skin is flat."""
    at, no = np.asarray(at, float), np.asarray(no, float); tris = [tuple(t) for t in tris]; mended = left = 0
    def right(t):
        x = np.cross(at[t[1]] - at[t[0]], at[t[2]] - at[t[0]]); n = no[list(t)].sum(0); return float(x @ n) / max(np.linalg.norm(x) * np.linalg.norm(n), 1e-15), np.linalg.norm(x) / 2 * 1e6
    for _ in range(4):
        edge = {(t[i], t[(i + 1) % 3]): n for n, t in enumerate(tris) for i in range(3)}; used = set(); left = 0
        for n, t in enumerate(tris):
            r, size = right(t)
            if r > -.05 or size < .3 or n in used: continue
            best = None
            for i in range(3):
                a, c, d = t[i], t[(i + 1) % 3], t[(i + 2) % 3]; m = edge.get((c, a))      # (the neighbour runs along c-a; b is its far corner)
                if m is None or m == n or m in used: continue
                b = next(q for q in tris[m] if q not in (a, c)); one, two = (a, b, d), (b, c, d); low = min(right(one)[0], right(two)[0])
                if low > 0 and (best is None or low > best[0]): best = (low, m, one, two)
            if best is None: left += 1; continue
            tris[n], tris[best[1]] = best[2], best[3]; used |= {n, best[1]}; mended += 1
        if not used: break
    if mended or left: print('HEAD folds in the skin: mended', mended, 'left', left)
    return tris

def follow(q, h):
    """Hair that lies on the skin goes with it. All of it hung on the head alone, the skin of the nape goes half with the neck:
    when a head bent over a phone, the hair rose off the nape like a cap and one saw through under it."""
    ids = [i for i, b in enumerate(q.bone) if q.kind[i] == 80 and b == {'head': 1.0}]
    if not ids: return
    body = [n for n in sk.NAMES if n in ('neck', 'chest', 'spine1', 'spine2', 'pelvis') or n.startswith('clav_')]; W = np.array([[r.get(n, 0.0) for n in body] for r in h.rows])
    from mathutils.kdtree import KDTree
    tree = KDTree(len(h.at)); [tree.insert(Vector(p), i) for i, p in enumerate(h.at)]; tree.balance(); found = [tree.find_n(Vector(q.at[i]), 8) for i in ids]; D, J = np.array([[a[2] for a in n] for n in found]), np.array([[a[1] for a in n] for n in found]); w = 1 / np.maximum(D, .0015) ** 2; share = (W[J] * w[..., None]).sum(1) / w.sum(1)[:, None] * ramp(.030, .010, D[:, 0])[:, None]
    for i, s_ in zip(ids, share):
        if s_.sum() > .004: q.bone[i] = {'head': 1 - float(s_.sum()), **{n: float(x) for n, x in zip(body, s_) if x > .002}}

def finish(d, h, mesh, name, out, work, less):
    """Solid meshes for every level, and what has to be cut out of its cards apart (<name>_cut, only seen from near)."""
    full = 'head_' + name; levels = []; cut = [is_cut(mesh, t) for t in mesh.tri]; names = [full, full + '_lod1', full + '_lod2', full + '_lod3', full + '_cut', full + '_cut_lod1']
    whole = [part(mesh, [t for t, c in zip(mesh.tri, cut) if not c])] + [a for a, _ in less] + [part(mesh, [t for t, c in zip(mesh.tri, cut) if c]), less[0][1]]
    for name_, q in zip(names, whole):
        if not q.tri: continue
        follow(q, h)
        if name_[-5:] in ('_lod1', '_lod2'): q.tri = unfold(q.at, q.no, [t for t in q.tri if q.kind[t[0]] == 0]) + [t for t in q.tri if q.kind[t[0]] != 0]
        ob = to_blender(q, name_); sk.set_weights(ob, list(q.bone)); ob['joints'] = {n: [float(x) for x in v] for n, v in h.joints.items()}; ob['sex'] = h.sex; levels.append(ob)
    info = sk.export(levels, h.sex, out / (full + '.glb'), facts={'age': d['age'], 'lid_shut': round(H.lid_shut(h), 3), 'hair': d['hair_kind'], **d.get('facts', {}), **({'grey': d['grey']} if 'grey' in d else {})}); info['sex'] = full[5]; info['tris'], info['cut'] = info['tris'][:4], info['tris'][4:]; (out / (full + '.part.json')).write_text(json.dumps(info, indent=1) + '\n'); os.replace(out / (full + '.part.json'), out / (full + '.json')); print('HEAD', full, info['tris'], 'cut', info['cut'], flush=True)
    bpy.data.libraries.write(str(work / (full + '.blend')), set(levels)); tick('export')

def thin(mesh, tris, count, into, bone=None):
    """Those triangles of `mesh` in about `count`, added to `into`: seams of the atlas stay shut."""
    where, ids, A, src = {}, {}, [], []; F_, U = [], []
    for t in tris:
        q = []
        for i in t:
            key = tuple(np.round(np.array(mesh.at[i]) * 1e5).astype(int))
            if key not in where: where[key] = len(A); A.append(mesh.at[i]); src.append(i)
            q.append(where[key])
        if len(set(q)) == 3: F_.append(q); U += [mesh.uv[i] for i in t]
    me = bpy.data.meshes.new('t'); me.from_pydata(A, [], F_); lay = me.uv_layers.new(name='uv'); lay.data.foreach_set('uv', np.array(U).ravel()); ob = bpy.data.objects.new('t', me); bpy.context.scene.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
    if count < len(F_): md = ob.modifiers.new('d', 'DECIMATE'); md.ratio = count / len(F_); bpy.ops.object.modifier_apply(modifier='d')
    me = ob.data; near = KD(A, range(len(A))); me.calc_loop_triangles(); lu = np.zeros(len(me.loops) * 2); me.uv_layers['uv'].data.foreach_get('uv', lu); lu = lu.reshape(-1, 2); index = {}; at, no, px, bone, kind, some, tri = [], [], [], [], 0, 0, []; two = {}; first = len(into.at)
    for t in me.loop_triangles:
        q = []
        for i, l in zip(t.vertices, t.loops):
            key = (i, round(lu[l][0] * 4096), round(lu[l][1] * 4096))
            if key not in index: j = src[near(me.vertices[i].co)[0]]; index[key] = len(at); at.append(tuple(me.vertices[i].co)); no.append(mesh.no[j]); px.append((lu[l][0] * SIZE, (1 - lu[l][1]) * SIZE)); bone.append(mesh.bone[j]); two.update({first + index[key]: mesh.two[j]} if j in mesh.two else {}); kind, some = mesh.kind[j], mesh.some[j]
            q.append(index[key])
        tri.append(tuple(q))
    into.add(at, no, px, tri, kind, some=some, bone=bone); into.two.update(two); bpy.data.objects.remove(ob); return len(tri)

def lower(d, h, mesh, k, line, s, lashes):
    """Levels 1 (4 to 14 m), 2 (beyond) and 3 (the shadow): skin and eyes thinned, the hair laid again as closed shells, what is worn thinned or left off."""
    out = []; kinds = np.array(mesh.kind); of = lambda q: [t for i, t in enumerate(mesh.tri) if kinds[t[0]] == q and i < lashes]
    inside = line.height(np.array(mesh.at)); bald = d.get('scalp', {}).get('bald') is not None; bare = [t for t in of(0) if bald or min(inside[list(t)]) < (.050 if min(mesh.at[i][1] for i in t) > k.c[1] + .015 else .012) or mesh.at[t[0]][2] < h.neck + .04]
    for level, most, eye in ((1, 2500, 110), (2, 1000, 56), (3, 200, 12)):
        H.LEVEL = level; got = H.Mesh(); new = H.Mesh(); hair = H.Mesh(); d['hair'](hair, k, line, s); H.LEVEL = 0; hk = np.array(hair.kind); mine = [t for t in hair.tri if hk[t[0]] == 80]; budget = {1: 1400, 2: 380, 3: 78}[level]; soft = H.Mesh(); cards = [t for t in mine if is_cut(hair, t)] if level == 1 else []; face = [t for t in cards if mesh_strip(hair, t)]; own = set(face); cards = [t for t in cards if t not in own]; own |= set(cards); body = [t for t in mine if t not in own] if own else mine; n = thin(hair, body, budget if not cards else 700, new) if body else 0; n += thin(hair, cards, max(200, budget - n - len(face)), soft) if cards else 0; n += len(face)
        if face: q_ = part(hair, face); soft.add(q_.at, q_.no, [(u * SIZE, (1 - v) * SIZE) for u, v in q_.uv], q_.tri, 80, bone=q_.bone)
        cloth = [t for t in hair.tri if hk[t[0]] == 120 or (hk[t[0]] == 160 and hair.some[t[0]] == 0)]
        if level == 3 and cloth: n += thin(hair, cloth, 90, new)
        if level < 3:      # each thing by itself, or it would be thinned away with its neighbour
            groups = {}
            for t in hair.tri:
                if hk[t[0]] != 80: groups.setdefault((hair.kind[t[0]], hair.some[t[0]]), []).append(t)
            for (kind, some), ts in groups.items():
                if kind == 240 and level > 1: continue
                n += thin(hair, ts, {200: 24 // level, 240: 24 // level, 160: 180 // level if some == 16 else {1: 150, 2: 70}[level] if some == 160 else {1: 260, 2: 120}[level] if some == 0 else 20 // level, 120: {1: 760, 2: 330}[level]}.get(kind, 40), soft if kind == 240 else new)
        n += thin(mesh, of(40), eye, new); a = len(new.at); n += thin(mesh, bare, most - n - 4, new); at = np.array(new.at[a:]); deep = {1: .001, 2: .003, 3: .006}[level] * ramp(.0, .012, line.height(at)) * ramp(h.neck + .04, h.neck + .06, at[:, 2]); new.at[a:] = (at - np.array(new.no[a:]) * deep[:, None]).tolist(); print('HEAD level', level, len(new.tri), 'hair', len(mine)); out.append((new, soft))
    return out

if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []; only = None; quick = 'light' if '--light' in args else '--quick' in args; out = ROOT / 'assets' / 'models' / 'passengers'; work = Path('E:/ClaudeWS/tg-data/pax-faces/work')
    for a in args:
        if a.startswith('--only='): only = a[7:].split(',')
        if a.startswith('--out='): out = Path(a[6:])
        if a.startswith('--work='): work = Path(a[7:])
    work.mkdir(parents=True, exist_ok=True)
    for name in HEADS:
        if only is None or name in only: build(name, out, work, quick)
