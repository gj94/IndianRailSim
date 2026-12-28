"""Looks at a working cab in its vehicle, in the background (Cycles, no window), and checks that it stays inside.

    blender --background --factory-startup --python tools/blender/view_cab_desk.py -- <vehicle.glb> <desk.glb> <out folder> [--check] [--view=name,...] [--night] [--w=960]

The vehicle's own body is kept, its interior meshes are left out. Views: seat (the driver's eye, the game's 70 degrees), down,
left, right, back, wide, lamps, brake, hands, room, front (from outside). --check lists what of the desk lies outside the vehicle's body.
"""
import bpy, math, os, re, sys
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
    if o.type == 'MESH' and ('INTERIOR' in o.name or 'DESK_REST' in o.name): bpy.data.objects.remove(o)
bpy.context.view_layer.update()
# The gj94 stock has one body; a WAG has a body, cabs with their shell and doors.
hull = [bpy.data.objects[n] for n in ('Visual_BODY_PIVOT',) if n in bpy.data.objects] or [o for o in bpy.data.objects if o.type == 'MESH' and re.match(r'Visual_(BODY|CAB_A|CAB_1_DOOR|DOOR_|GLASS)', o.name)]
v, f = [], []
for o in hull: b = len(v); v += [o.matrix_world @ q.co for q in o.data.vertices]; f += [tuple(b + k for k in p.vertices) for p in o.data.polygons]
shell = BVHTree.FromPolygons(v, f)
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
if not night: light('SUN', (5, 20, 20), 2.4, towards=(-3, 5, 0)); light('POINT', (0, EYE.y + .08, 3.2), 14, .25)      # what the game's fill light does in a cab
ground = bpy.data.meshes.new('g'); ground.from_pydata([(-60, 11, 0), (60, 11, 0), (60, 300, 0), (-60, 300, 0)], [], [(0, 1, 2, 3)])
gm = bpy.data.materials.new('g'); gm.use_nodes = True; gm.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (.12, .17, .07, 1); ground.materials.append(gm)
s.collection.objects.link(bpy.data.objects.new('g', ground))
for m in bpy.data.materials:
    if m.use_nodes and 'glow' in m.name and 'Principled BSDF' in m.node_tree.nodes: m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = .5 if night else 0
    if 'Glass' in m.name and m.use_nodes and 'Principled BSDF' in m.node_tree.nodes: m.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = .06
# The game draws no backs of sheets: a livery sheet over a window is seen through from inside.
for m in bpy.data.materials:
    if 'BSDF' in ''.join(n.name for n in m.node_tree.nodes) and any(m.name in [q.name for q in o.data.materials if q] for o in hull) :
        t = m.node_tree; out = t.nodes.get('Material Output'); link = out.inputs[0].links[0].from_socket; g = t.nodes.new('ShaderNodeNewGeometry'); mix = t.nodes.new('ShaderNodeMixShader'); clear = t.nodes.new('ShaderNodeBsdfTransparent')
        t.links.new(g.outputs['Backfacing'], mix.inputs[0]); t.links.new(link, mix.inputs[1]); t.links.new(clear.outputs[0], mix.inputs[2]); t.links.new(mix.outputs[0], out.inputs[0])
cam = bpy.data.cameras.new('c'); cam.sensor_fit = 'VERTICAL'; cam.clip_start = .02; co = bpy.data.objects.new('c', cam); s.collection.objects.link(co); s.camera = co
E = EYE
VIEWS = dict(seat=(E, E + Vector((0, 1, -.06)), 70), down=(E, E + Vector((0, .70, -.55)), 70), left=(E, E + Vector((-.75, .45, -.25)), 70), right=(E, E + Vector((1.2, .7, -.35)), 70), hands=(E, (-.36, 9.86, 1.98), 38), brake=(E, (-1.30, 9.90, 2.02), 38),
    ahead=(E + Vector((0, 0, 0)), E + Vector((.55, 1, -.30)), 75), near=(E + Vector((.1, .1, 0)), E + Vector((.1, .72, -.62)), 62), behind=(E + Vector((.7, .50, .12)), E + Vector((.65, -1.0, -.45)), 85), across=(E + Vector((-.55, -.9, .12)), E + Vector((1.2, .5, -.55)), 80), over=(E + Vector((.7, -1.1, -.6)), E + Vector((.7, .3, .4)), 85), legs=(E + Vector((.1, -.35, -.75)), E + Vector((.1, .9, -1.1)), 70), dial=(E, E + Vector((.72, .95, -.02)), 26), panel_a=(E, E + Vector((.08, .62, -.50)), 36), panel_c=(E, E + Vector((.85, .70, -.55)), 36), panel_b=(E, E + Vector((-.50, .50, -.50)), 36),
    lamps=(E, (-.40, 10.2, 2.15), 32), switches=(E, (-1.30, 10.15, 2.15), 32), back=((-.2, 10.0, 2.75), (.0, 8.9, 2.2), 80), chair=((.1, 10.0, 2.6), (.7, 9.2, 2.1), 40), wide=((.0, 9.02, 2.95), (0, 10.3, 2.15), 85), room=((1.3, 9.05, 2.9), (-.6, 10.2, 2.0), 80), guard=((.75, 9.4, 2.6), (.85, 10.3, 2.1), 70), front=((-3.2, 15.0, 2.6), (0, 10.4, 2.4), 32), ceiling=((0, 9.1, 2.3), (0, 9.9, 3.5), 85))
os.makedirs(OUT, exist_ok=True)
if 'own' in opt:      # more views: name:x,y,z>x,y,z,degrees;...
    for q in opt['own'].split(';'):
        n, r = q.split(':'); a, b = r.split('>'); b = [float(c) for c in b.split(',')]; VIEWS[n] = ([float(c) for c in a.split(',')], b[:3], b[3])
for name in opt.get('view', 'seat,down,wide').split(','):
    at, to, field = VIEWS[name]; at = Vector(at); co.location = at; co.rotation_euler = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y').to_euler(); cam.angle = math.radians(field)
    s.render.filepath = os.path.join(os.path.abspath(OUT), name + ('-night' if night else '') + '.png'); bpy.ops.render.render(write_still=True); print('VIEW', s.render.filepath)
