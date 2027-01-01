"""The drawings tools/far_without_window.gd makes the far forms from: each side of a car without light.

  blender -b --factory-startup --python far_pictures.py -- <folder of the port's copies> <folder of its .json> <key> ...

Four of every side, as tools/bake_far_trains.gd takes them: colour; shade, lit glass and roughness;
metal; the way the surface faces. Written as bare RGBA floats, colour times cover, top row first.
"""
import json, sys
from pathlib import Path
import bpy, numpy as np
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index('--') + 1:]
cars, folder, keys = Path(args[0]), Path(args[1]), args[2:]
masters = lambda v: Vector((-v[2], -v[0], v[1]))        # the game's frame -> the masters'


def chooser():
    """One of four colours, by a number that is the same for every material."""
    g = bpy.data.node_groups.new('far data', 'ShaderNodeTree')
    for n in 'ABCD': g.interface.new_socket(n, in_out='INPUT', socket_type='NodeSocketColor')
    g.interface.new_socket('Out', in_out='OUTPUT', socket_type='NodeSocketColor')
    a, b = g.nodes.new('NodeGroupInput'), g.nodes.new('NodeGroupOutput')
    k = g.nodes.new('ShaderNodeValue'); k.name = 'which'; last = a.outputs[0]
    for i in (1, 2, 3):
        over = g.nodes.new('ShaderNodeMath'); over.operation = 'GREATER_THAN'; over.inputs[1].default_value = i - .5
        mix = g.nodes.new('ShaderNodeMix'); mix.data_type = 'RGBA'
        g.links.new(k.outputs[0], over.inputs[0]); g.links.new(over.outputs[0], mix.inputs['Factor'])
        rgba = [q for q in mix.inputs if q.type == 'RGBA']
        g.links.new(last, rgba[0]); g.links.new(a.outputs[i], rgba[1]); last = next(q for q in mix.outputs if q.type == 'RGBA')
    g.links.new(last, b.inputs[0])
    return g


def lay_bare(m, pick, glow):
    """The material's own colour, roughness and metal as light, through whatever graph makes them."""
    m.use_nodes = True
    t, n, l = m.node_tree, m.node_tree.nodes, m.node_tree.links
    out = next((q for q in n if q.type == 'OUTPUT_MATERIAL' and q.is_active_output), None) or n.new('ShaderNodeOutputMaterial')
    p = next((q for q in n if q.type == 'BSDF_PRINCIPLED'), None)
    use = n.new('ShaderNodeGroup'); use.node_tree = pick
    def give(socket, to, plain=(.5, .5, .5, 1)):
        if socket is None: to.default_value = plain
        elif socket.is_linked: l.new(socket.links[0].from_socket, to)
        else:
            v = socket.default_value
            to.default_value = tuple(v) if hasattr(v, '__len__') else (v, v, v, 1)
    get = lambda name: p.inputs.get(name) if p else None
    clear = p is not None and (get('Transmission Weight').default_value > .3 or get('Alpha').default_value < .9) or 'glass' in m.name.lower()
    colour = use.inputs['A']
    if clear:        # a coach's glass is mostly the dark behind it
        mix = n.new('ShaderNodeMix'); mix.data_type = 'RGBA'; mix.inputs['Factor'].default_value = .10
        a, b = [q for q in mix.inputs if q.type == 'RGBA']; a.default_value = (.06, .06, .06, 1); give(get('Base Color'), b)
        l.new(next(q for q in mix.outputs if q.type == 'RGBA'), colour)
    else: give(get('Base Color'), colour)
    near, far = n.new('ShaderNodeAmbientOcclusion'), n.new('ShaderNodeAmbientOcclusion')
    near.inputs['Distance'].default_value, far.inputs['Distance'].default_value = .55, 5
    mean = n.new('ShaderNodeMath'); mean.operation = 'MULTIPLY_ADD'; mean.inputs[1].default_value = .5
    half = n.new('ShaderNodeMath'); half.operation = 'MULTIPLY'; half.inputs[1].default_value = .5
    l.new(far.outputs['AO'], half.inputs[0]); l.new(near.outputs['AO'], mean.inputs[0]); l.new(half.outputs[0], mean.inputs[2])
    three = n.new('ShaderNodeCombineColor'); three.inputs[1].default_value = glow
    l.new(mean.outputs[0], three.inputs[0]); rough = get('Roughness')
    if rough is None: three.inputs[2].default_value = .5
    elif rough.is_linked: l.new(rough.links[0].from_socket, three.inputs[2])
    else: three.inputs[2].default_value = rough.default_value
    l.new(three.outputs[0], use.inputs['B']); give(get('Metallic'), use.inputs['C'], (0, 0, 0, 1))
    geo = n.new('ShaderNodeNewGeometry'); sm = n.new('ShaderNodeVectorMath'); sm.operation = 'MULTIPLY_ADD'
    sm.inputs[1].default_value = sm.inputs[2].default_value = (.5, .5, .5)
    l.new(geo.outputs['Normal'], sm.inputs[0]); l.new(sm.outputs[0], use.inputs['D'])
    e = n.new('ShaderNodeEmission'); l.new(use.outputs[0], e.inputs[0])
    for q in list(out.inputs['Surface'].links) + list(out.inputs['Displacement'].links): l.remove(q)
    seen = e.outputs[0]; alpha = get('Alpha')
    if not clear and alpha is not None and alpha.is_linked:        # dirt laid over the paint: what is under it shows through
        mix, air = n.new('ShaderNodeMixShader'), n.new('ShaderNodeBsdfTransparent')
        l.new(alpha.links[0].from_socket, mix.inputs[0]); l.new(air.outputs[0], mix.inputs[1]); l.new(seen, mix.inputs[2]); seen = mix.outputs[0]
    l.new(seen, out.inputs['Surface'])
    return clear


for key in keys:
    told = json.loads((folder / (key + '.json')).read_text())
    bpy.ops.wm.open_mainfile(filepath=str(cars / (key + '.blend')), load_ui=False, use_scripts=False)
    s = bpy.context.scene; s.world = bpy.data.worlds.new('dark'); s.world.use_nodes = True
    s.world.node_tree.nodes['Background'].inputs[1].default_value = 0
    s.render.engine = 'CYCLES'; s.cycles.samples = 48; s.cycles.use_denoising = False; s.cycles.use_adaptive_sampling = False; s.cycles.max_bounces = 0
    s.cycles.pixel_filter_type = 'BOX'; s.cycles.filter_width = 1.0
    s.render.threads_mode, s.render.threads, s.render.film_transparent, s.render.use_persistent_data = 'FIXED', 4, True, True
    s.render.resolution_percentage = 100; s.view_settings.view_transform = 'Raw'
    s.render.image_settings.file_format, s.render.image_settings.color_mode, s.render.image_settings.color_depth = 'OPEN_EXR', 'RGBA', '32'
    shown = set(told['shown']); used = set(); count = 0
    for o in bpy.data.objects:
        if o.type not in {'MESH', 'FONT', 'CURVE'}: continue
        up = o.parent
        while up and up.type != 'EMPTY': up = up.parent
        if not up or up.name not in shown: o.hide_render = True; continue
        count += not o.hide_render; used |= {q.material for q in o.material_slots if q.material}
    pick = chooser(); glass = [m.name for m in used if lay_bare(m, pick, told['glows'].get(m.name) or 0.0)]
    c = bpy.data.cameras.new('far'); c.type = 'ORTHO'; c.clip_start, c.clip_end = .05, 80
    cam = bpy.data.objects.new('far', c); s.collection.objects.link(cam); s.camera = cam
    temp = folder / 'side.exr'; seen = []
    for k in range(4):
        pick.nodes['which'].outputs[0].default_value = k
        for q in told['charts']:
            axes = [masters(q[a]) for a in ('right', 'up', 'back')]; m = Matrix.Identity(4)
            for i, a in enumerate(axes): m.col[i].xyz = a
            m.translation = masters(q['at']); cam.matrix_world = m; c.ortho_scale = max(q['w'], q['h']) / q['scale']
            s.render.resolution_x, s.render.resolution_y, s.render.filepath = q['w'], q['h'], str(temp)
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(str(temp)); px = np.array(im.pixels[:], dtype=np.float32).reshape(q['h'], q['w'], 4)[::-1].copy(); bpy.data.images.remove(im)
            if k == 3:      # from the car's frame to the drawing's, looking at us
                a = px[..., 3:4]; n = px[..., :3] * 2 - a; n = np.stack([n @ np.array(v) for v in axes], -1)
                n = np.where(n[..., 2:] < 0, -n, n); px[..., :3] = (n + a) / 2
            px.tofile(folder / f"{key}_{k}_{q['x']}_{q['y']}.raw")
            if q['y'] == 0: seen.append(np.round(px[px[..., 3] > .9][:, :3].mean(0), 3).tolist())
    print('BUILT far drawings', key, count, 'objects', len(used), 'materials', len(glass), 'glass; mean of a side', seen, flush=True)
