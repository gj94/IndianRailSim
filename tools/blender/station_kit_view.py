"""Contact sheet of the platform kit from its raw arrays, to judge shapes before they go into the game (CPU, background):
  blender --background --factory-startup --python tools/blender/station_kit_view.py -- <out.png> <kind,kind,...> [lod]"""
import bpy, sys, json, math
from pathlib import Path
from mathutils import Vector
ROOT = Path(__file__).resolve().parents[2]
out, names, *rest = sys.argv[sys.argv.index('--') + 1:]
lod = int(rest[0]) if rest else 0
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
mat = bpy.data.materials.new('kit'); mat.use_nodes = True; nt = mat.node_tree; b = nt.nodes['Principled BSDF']
col = nt.nodes.new('ShaderNodeVertexColor'); col.layer_name = 'c'; mix = nt.nodes.new('ShaderNodeMixRGB'); mix.blend_type = 'MULTIPLY'; mix.inputs[0].default_value = 1
nt.links.new(col.outputs[0], mix.inputs[1]); mix.inputs[2].default_value = (1, 1, 1, 1)
png = ROOT / 'assets/textures/station_kit.png'
if png.exists():
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(str(png)); nt.links.new(t.outputs[0], mix.inputs[2])
nt.links.new(mix.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .55
per = 6; kinds = names.split(','); cell = 3.6
for i, name in enumerate(kinds):
    d = json.loads((ROOT / ('.local/stations/kit/%s-%d.json' % (name, lod))).read_text()); s = d['stride']; v = d['v']; N = len(v) // s
    # Game axes (x along, y up, z back) to Blender's, seen from -z. The engine's front is clockwise, Blender's is not.
    P = [(-v[q * s], v[q * s + 2], v[q * s + 1]) for q in range(N)]
    low = min(p[2] for p in P); f = [d['i'][q:q + 3][::-1] for q in range(0, len(d['i']), 3)]
    m = bpy.data.meshes.new(name); m.from_pydata(P, [], f); m.materials.append(mat)
    c = m.color_attributes.new('c', 'FLOAT_COLOR', 'POINT'); uv = m.uv_layers.new(name='uv')
    for q in range(N): c.data[q].color = (v[q * s + 6], v[q * s + 7], v[q * s + 8], 1)
    for l in m.loops: q = l.vertex_index; uv.data[l.index].uv = (v[q * s + 10], 1 - v[q * s + 11])
    m.normals_split_custom_set_from_vertices([(-v[q * s + 3], v[q * s + 5], v[q * s + 4]) for q in range(N)])
    o = bpy.data.objects.new(name, m); o.location = (i % per * cell, 0, -(i // per) * 3.6 + (-low if low < -.05 else 0)); o.rotation_euler = (0, 0, math.radians(-24)); sc.collection.objects.link(o)
    g = bpy.data.meshes.new('g'); gx, gz = i % per * cell, -(i // per) * 3.6 - .002; g.from_pydata([(gx - 1.75, -1.6, gz), (gx + 1.75, -1.6, gz), (gx + 1.75, 1.7, gz), (gx - 1.75, 1.7, gz)], [], [(0, 1, 2, 3)]); sc.collection.objects.link(bpy.data.objects.new('g', g))
rows = (len(kinds) + per - 1) // per; cols = min(per, len(kinds))
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.sensor_fit = 'HORIZONTAL'; cam.ortho_scale = cols * cell; co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co
mid = Vector(((cols - 1) * cell / 2, 0, -(rows - 1) * 1.8 + 1.25)); el = math.radians(17); co.location = mid + Vector((0, -30 * math.cos(el), 30 * math.sin(el))); co.rotation_euler = (math.pi / 2 - el, 0, 0)
sun = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN')); sun.data.energy = 3; sun.rotation_euler = (math.radians(48), 0, math.radians(-35)); sc.collection.objects.link(sun)
w = bpy.data.worlds.new('w'); w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.62, .70, .80, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .8; sc.world = w
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 16; sc.render.threads_mode = 'FIXED'; sc.render.threads = 10; sc.view_settings.view_transform = 'Standard'
sc.render.resolution_x = cols * 420; sc.render.resolution_y = rows * 420; sc.render.filepath = str(Path(out).resolve()); bpy.ops.render.render(write_still=True)
print('VIEW', out)
