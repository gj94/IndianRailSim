"""A picture of plants from .local/trees/*.tree, drawn by Blender on the processor alone (no graphics card):
  blender --background --factory-startup --python tools/blender/trees/picture.py -- <out.png> <maps: damp|edge|garden|twig> <Name_0,Name_1,...> [columns] [spacing m] [eye height] [distance m]
A name that ends in .gltf is a model of assets/models/trackside, for comparing."""
import json
import struct
import sys
from pathlib import Path
import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
args = sys.argv[sys.argv.index('--') + 1:]
out, maps, names = args[0], args[1], args[2].split(',')
cols, gap, eye, away = (int(args[3]) if len(args) > 3 else 3), *(float(args[k]) if len(args) > k else v for k, v in ((4, 3.2), (5, 1.9), (6, 7.0)))
TREES = ROOT / 'assets/models/scenery/trees'
scene = bpy.context.scene
for o in list(scene.objects):
    bpy.data.objects.remove(o)


def material(name, colour, leaf):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    n.clear()
    tex = n.new('ShaderNodeTexImage'); tex.image = bpy.data.images.load(str(TREES / f'{colour}_albedo.png'))
    tint = n.new('ShaderNodeVertexColor'); tint.layer_name = 'tint'
    mul = n.new('ShaderNodeVectorMath'); mul.operation = 'MULTIPLY'
    two = n.new('ShaderNodeVectorMath'); two.operation = 'SCALE'; two.inputs['Scale'].default_value = 2.0
    l.new(tex.outputs['Color'], mul.inputs[0]); l.new(tint.outputs['Color'], mul.inputs[1]); l.new(mul.outputs[0], two.inputs[0])
    body = n.new('ShaderNodeBsdfPrincipled'); body.inputs['Roughness'].default_value = .55; body.inputs['Specular IOR Level'].default_value = .3
    l.new(two.outputs[0], body.inputs['Base Color'])
    end = n.new('ShaderNodeOutputMaterial')
    if not leaf:
        l.new(body.outputs[0], end.inputs[0]); return m
    back = n.new('ShaderNodeBsdfTranslucent'); l.new(two.outputs[0], back.inputs['Color'])
    mix = n.new('ShaderNodeMixShader'); mix.inputs[0].default_value = .35
    l.new(body.outputs[0], mix.inputs[1]); l.new(back.outputs[0], mix.inputs[2])
    cut = n.new('ShaderNodeMath'); cut.operation = 'GREATER_THAN'; cut.inputs[1].default_value = .5
    l.new(tex.outputs['Alpha'], cut.inputs[0])
    clear = n.new('ShaderNodeBsdfTransparent'); hide = n.new('ShaderNodeMixShader')
    l.new(cut.outputs[0], hide.inputs[0]); l.new(clear.outputs[0], hide.inputs[1]); l.new(mix.outputs[0], hide.inputs[2]); l.new(hide.outputs[0], end.inputs[0])
    return m


def read(path):
    raw = Path(path).read_bytes()
    size = struct.unpack('<I', raw[:4])[0]
    at, parts = 4 + size, []
    def take(count, kind, wide):
        nonlocal at
        a = np.frombuffer(raw, kind, count * wide, at).reshape(-1, wide); at += count * wide * 4
        return a
    for s in json.loads(raw[4:4 + size])['surfaces']:
        n = s['vertices']
        p = take(n, '<f4', 3)
        rest = (None,) * 4 if s['plain'] else (take(n, '<f4', 3), take(n, '<f4', 4), take(n, '<f4', 2), take(n, '<f4', 4))
        parts.append((s['name'], p, *rest, take(s['indices'], '<i4', 1).reshape(-1, 3)))
    return parts


leaf, wood = material('leaf', maps, True), material('wood', 'bark', False)
for k, name in enumerate(names):
    if name.endswith('.gltf'):
        bpy.ops.import_scene.gltf(filepath=str(ROOT / 'assets/models/trackside' / name))
        for o in bpy.context.selected_objects:
            if o.parent is None:
                o.location = ((k % cols - (cols - 1) / 2) * gap, (k // cols) * gap, 0)
        continue
    for part, p, n, t, uv, c, i in read(ROOT / f'.local/trees/{name}.tree'):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(np.stack([p[:, 0], -p[:, 2], p[:, 1]], -1).tolist(), [], i[:, ::-1].tolist())
        flat = i[:, ::-1].reshape(-1)
        layer = mesh.uv_layers.new(name='uv')
        layer.data.foreach_set('uv', np.stack([uv[flat, 0], 1 - uv[flat, 1]], -1).astype(np.float32).ravel())
        tint = mesh.color_attributes.new('tint', 'FLOAT_COLOR', 'CORNER')
        tint.data.foreach_set('color', c[flat].astype(np.float32).ravel())
        mesh.normals_split_custom_set_from_vertices(np.stack([n[:, 0], -n[:, 2], n[:, 1]], -1).tolist())
        mesh.materials.append(leaf if part == 'leaf' else wood)
        o = bpy.data.objects.new(name, mesh); scene.collection.objects.link(o)
        o.location = ((k % cols - (cols - 1) / 2) * gap, (k // cols) * gap, 0)
rows = (len(names) - 1) // cols + 1
bpy.ops.mesh.primitive_plane_add(size=80)
earth = bpy.data.materials.new('earth'); earth.use_nodes = True
earth.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.12, .10, .055, 1); earth.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1
bpy.context.object.data.materials.append(earth)
bpy.ops.object.light_add(type='SUN', rotation=(np.radians(38), np.radians(-22), 0)); bpy.context.object.data.energy = 3.6; bpy.context.object.data.angle = .01
scene.world = bpy.data.worlds.new('sky'); scene.world.use_nodes = True
scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.55, .68, .85, 1); scene.world.node_tree.nodes['Background'].inputs[1].default_value = 1.1
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); scene.collection.objects.link(cam); scene.camera = cam
from mathutils import Vector
target = Vector((0, (rows - 1) * gap * .5, .55)); cam.location = (0, -away, eye)
cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler(); cam.data.lens = 26
scene.render.engine = 'CYCLES'; scene.cycles.device = 'CPU'; scene.cycles.samples = 40; scene.cycles.use_denoising = True; scene.cycles.transparent_max_bounces = 24
scene.render.resolution_x, scene.render.resolution_y = 1500, 850
scene.view_settings.view_transform = 'AgX'
scene.render.filepath = out; bpy.ops.render.render(write_still=True)
