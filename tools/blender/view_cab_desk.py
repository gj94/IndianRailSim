"""Looks at a working cab in its vehicle, in the background (Cycles, no window), and checks that it stays inside.

    blender --background --factory-startup --python tools/blender/view_cab_desk.py -- <vehicle.glb> <desk.glb> <out folder> [--check] [--view=name,...] [--night] [--w=960]

The vehicle's own body is kept, its interior meshes are left out. Views: seat (the driver's eye, the game's 70 degrees), down,
left, right, back, wide, lamps, brake, hands, room, front (from outside). --check lists what of the desk lies outside the vehicle's body.
"""
import bpy, math, os, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_paint_kit

args = sys.argv[sys.argv.index('--') + 1:]
VEHICLE, DESK, OUT = args[:3]
opt = {a[2:].split('=')[0]: a.split('=')[-1] for a in args[3:]}
EYE = Vector([float(q) for q in opt.get('eye', '-.70,9.42,2.57').split(',')])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=VEHICLE)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and 'INTERIOR' in o.name: bpy.data.objects.remove(o)
body = bpy.data.objects['Visual_BODY_PIVOT']
shell = BVHTree.FromPolygons([body.matrix_world @ v.co for v in body.data.vertices], [p.vertices for p in body.data.polygons])
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=DESK)
mine = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
if 'check' in opt:
    middle = Vector((0, EYE.y, 2.75)); bad = 0
    for o in mine:
        out = cab_paint_kit.outside(shell, middle, [o.matrix_world @ v.co for v in o.data.vertices])
        if out:
            bad += len(out); p, by = max(out, key=lambda q: q[1]); print('OUTSIDE', o.name, len(out), 'worst %.3f m at' % by, [round(c, 3) for c in p])
    print('CHECK', 'nothing outside' if not bad else '%d points outside' % bad)
s = bpy.context.scene
s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = int(opt.get('samples', 24)); s.cycles.use_denoising = True; s.cycles.max_bounces = 6
s.render.threads_mode = 'FIXED'; s.render.threads = 12
w = int(opt.get('w', 960)); s.render.resolution_x = w; s.render.resolution_y = w * 9 // 16
s.view_settings.view_transform = 'Standard'
night = 'night' in opt
world = bpy.data.worlds.new('w'); s.world = world; world.use_nodes = True
world.node_tree.nodes['Background'].inputs[0].default_value = (.55, .68, .85, 1); world.node_tree.nodes['Background'].inputs[1].default_value = .01 if night else 1.1
def light(kind, at, energy, size=.5, colour=(1, 1, 1), towards=None):
    l = bpy.data.lights.new('l', kind); l.energy = energy; l.color = colour
    if kind == 'AREA': l.size = size
    if kind == 'POINT': l.shadow_soft_size = size
    o = bpy.data.objects.new('l', l); o.location = at; s.collection.objects.link(o)
    if towards: o.rotation_euler = (Vector(towards) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
if not night: light('SUN', (5, 20, 20), 2.4, towards=(-3, 5, 0)); light('POINT', (0, 9.5, 3.2), 14, .25)      # what the game's fill light does in a cab
ground = bpy.data.meshes.new('g'); ground.from_pydata([(-60, 11, 0), (60, 11, 0), (60, 300, 0), (-60, 300, 0)], [], [(0, 1, 2, 3)])
gm = bpy.data.materials.new('g'); gm.use_nodes = True; gm.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (.12, .17, .07, 1); ground.materials.append(gm)
s.collection.objects.link(bpy.data.objects.new('g', ground))
for m in bpy.data.materials:
    if m.use_nodes and 'glow' in m.name and 'Principled BSDF' in m.node_tree.nodes: m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = .5 if night else 0
    if 'Glass' in m.name and m.use_nodes and 'Principled BSDF' in m.node_tree.nodes: m.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = .06
cam = bpy.data.cameras.new('c'); cam.sensor_fit = 'VERTICAL'; cam.clip_start = .02; co = bpy.data.objects.new('c', cam); s.collection.objects.link(co); s.camera = co
E = EYE
VIEWS = dict(seat=(E, E + Vector((0, 1, -.06)), 70), down=(E, E + Vector((0, .70, -.55)), 70), left=(E, E + Vector((-.75, .45, -.25)), 70), right=(E, E + Vector((1.2, .7, -.35)), 70), hands=(E, (-.36, 9.86, 1.98), 38), brake=(E, (-1.30, 9.90, 2.02), 38),
    lamps=(E, (-.40, 10.2, 2.15), 32), switches=(E, (-1.30, 10.15, 2.15), 32), back=((-.2, 10.0, 2.75), (.0, 8.9, 2.2), 80), chair=((.1, 10.0, 2.6), (.7, 9.2, 2.1), 40), wide=((.0, 9.02, 2.95), (0, 10.3, 2.15), 85), room=((1.3, 9.05, 2.9), (-.6, 10.2, 2.0), 80), guard=((.75, 9.4, 2.6), (.85, 10.3, 2.1), 70), front=((-3.2, 15.0, 2.6), (0, 10.4, 2.4), 32), ceiling=((0, 9.1, 2.3), (0, 9.9, 3.5), 85))
os.makedirs(OUT, exist_ok=True)
for name in opt.get('view', 'seat,down,wide').split(','):
    at, to, field = VIEWS[name]; co.location = at; co.rotation_euler = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y').to_euler(); cam.angle = math.radians(field)
    s.render.filepath = os.path.join(os.path.abspath(OUT), name + ('-night' if night else '') + '.png'); bpy.ops.render.render(write_still=True); print('VIEW', s.render.filepath)
