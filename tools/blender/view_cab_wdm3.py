"""Looks at the WDM3A's or WDM3D's working cab in its vehicle, in the background (Cycles, no window), and checks that it stays inside.

    blender --background --factory-startup --python tools/blender/view_cab_wdm3.py -- <vehicle.glb> <desk.glb> <out folder> wdm3a|wdm3d [--check] [--view=name,...] [--night] [--w=960] [--samples=24]

The vehicle's body is kept, its old interior meshes are left out. A track, a second one beside it and a signal stand ahead.
--check lists what of the desk lies outside the vehicle's body.
"""
import bpy, math, os, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_paint_kit

args = sys.argv[sys.argv.index('--') + 1:]
VEHICLE, DESK, OUT, KEY = args[:4]
opt = {a[2:].split('=')[0]: a.split('=')[-1] for a in args[4:]}
F = 6.334 if KEY == 'wdm3d' else 6.084; B = F - 2.208; H = .02 if KEY == 'wdm3d' else 0
E = Vector([float(q) for q in opt['eye'].split(',')]) if 'eye' in opt else Vector((-1.17, F - .92, 3.30 + H))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=VEHICLE)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and 'INTERIOR' in o.name: bpy.data.objects.remove(o)
solid = [o for o in bpy.data.objects if o.type == 'MESH' and 'GLASS' not in o.name.upper()]
v = []; f = []
for o in solid: n = len(v); v += [o.matrix_world @ p.co for p in o.data.vertices]; f += [tuple(n + i for i in p.vertices) for p in o.data.polygons]
shell = BVHTree.FromPolygons(v, f)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=DESK)
mine = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
if 'check' in opt:
    # From the middle of the room every point must be reached before the body's sheet is.
    bad = 0
    for o in mine:
        for middle in (Vector((0, (F + B) / 2, 3.35)),):
            out = [q for q in cab_paint_kit.outside(shell, middle, [o.matrix_world @ p.co for p in o.data.vertices]) if q[1] > .003]
            if out: bad += len(out); p, by = max(out, key=lambda q: q[1]); print('OUTSIDE', o.name, len(out), 'worst %.3f m at' % by, [round(c, 3) for c in p])
    lo = [min((o.matrix_world @ p.co)[k] for o in mine for p in o.data.vertices) for k in range(3)]; hi = [max((o.matrix_world @ p.co)[k] for o in mine for p in o.data.vertices) for k in range(3)]
    print('CHECK', 'nothing outside' if not bad else '%d points outside' % bad, [round(c, 3) for c in lo], [round(c, 3) for c in hi])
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
    if kind == 'POINT': l.shadow_soft_size = size
    o = bpy.data.objects.new('l', l); o.location = at; s.collection.objects.link(o)
    if towards: o.rotation_euler = (Vector(towards) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
if not night: light('SUN', (5, 20, 20), 2.4, towards=(-3, 5, 0)); light('POINT', (0, (F + B) / 2, 3.7), 12, .25)
elif opt['night'] == 'lamp' or 'lamp' in opt: light('POINT', (0, (F + B) / 2, 3.85), 9, .08, (1, .86, .66))
def plain(name, verts, faces, colour, glow=0):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); m = bpy.data.materials.new(name); m.use_nodes = True; q = m.node_tree.nodes['Principled BSDF']; q.inputs[0].default_value = (*colour, 1)
    if glow: q.inputs['Emission Color'].default_value = (*colour, 1); q.inputs['Emission Strength'].default_value = glow
    me.materials.append(m); s.collection.objects.link(bpy.data.objects.new(name, me))
def strip(name, x0, x1, y0, y1, z, colour): plain(name, [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], [(0, 1, 2, 3)], colour)
def post(name, x, y, z0, z1, r, colour, glow=0): plain(name, [(x + a, y + b, z) for z in (z0, z1) for a, b in ((-r, -r), (r, -r), (r, r), (-r, r))], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)], colour, glow)
strip('grass', -80, 80, 8, 500, -.7, (.10, .16, .06))
for c in (0, -5.3):
    strip('ballast', c - 1.9, c + 1.9, -20, 500, -.35, (.28, .25, .22))
    for i in range(160): strip('sleeper', c - 1.37, c + 1.37, 8 + i * .65, 8.25 + i * .65, -.20, (.45, .44, .41))
    for a in (-.87, .80): post('rail', c + a + .035, 260, -.2, 0, .035, (.35, .28, .24)); strip('railhead', c + a, c + a + .07, 0, 500, 0, (.55, .53, .52))
post('signal', -2.6, 160, -.5, 5.6, .09, (.6, .6, .6)); post('head', -2.6, 160, 4.4, 5.9, .24, (.02, .02, .02)); post('lamp', -2.6, 159.72, 4.6, 4.85, .12, (1, .05, .02), 6)
for m in bpy.data.materials:
    if m.use_nodes and 'Principled BSDF' in m.node_tree.nodes:
        q = m.node_tree.nodes['Principled BSDF']
        if 'glow' in m.name: q.inputs['Emission Strength'].default_value = .5 if night else 0
        if 'glass' in m.name.lower(): q.inputs['Alpha'].default_value = .05
cam = bpy.data.cameras.new('c'); cam.sensor_fit = 'VERTICAL'; cam.clip_start = .02; co = bpy.data.objects.new('c', cam); s.collection.objects.link(co); s.camera = co
at = lambda x, d, z: Vector((x, F - d, z))
VIEWS = dict(aid=(at(.5, 1.1, 3.4), at(.8, 0, 3.35), 40), end=(at(.25, .75, 3.15), at(-.455, .38, 2.80), 40), seat=(E, E + Vector((.12, 1, -.16)), 70), ahead=(E, E + Vector((0, 1, -.03)), 70), down=(E, E + Vector((.10, .70, -.62)), 70), left=(E, E + Vector((-.9, .45, -.25)), 70), right=(E, E + Vector((1.2, .7, -.30)), 70),
    gauges=(E, at(-1.08, .20, 2.83), 34), angled=(E, at(-.70, .30, 2.84), 30), speed=(E, at(-.612, .2, 3.12), 22), hands=(E, at(-.98, .5, 2.75), 46), back=(at(-.55, .75, 3.30), at(-.10, 2.2, 2.95), 78), board=(at(0, 1.05, 3.3), at(0, 2.0, 3.12), 60),
    room=(at(.45, 1.85, 3.50), at(-.65, .3, 2.75), 74), front=(at(.1, 1.95, 3.35), at(0, 0, 2.85), 72), other=(at(-.9, .5, 3.5), at(1.0, 1.9, 2.7), 70), chair=(at(.35, .65, 3.2), at(-1.0, 1.35, 2.6), 50), outside=(Vector((-2.4, F + 6, 3.4)), Vector((-.3, F - .5, 3.2)), 26), roof=(at(-.4, 1.9, 2.9), at(-.5, .2, 3.9), 70))
os.makedirs(OUT, exist_ok=True)
for name in opt.get('view', 'seat,down,room').split(','):
    a, to, field = VIEWS[name]; co.location = a; co.rotation_euler = (Vector(to) - Vector(a)).to_track_quat('-Z', 'Y').to_euler(); cam.angle_y = math.radians(field)
    s.render.filepath = os.path.join(os.path.abspath(OUT), KEY + '-' + name + ('-night' if night else '') + '.png'); bpy.ops.render.render(write_still=True); print('VIEW', s.render.filepath)
