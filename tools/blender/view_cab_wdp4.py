"""Looks at the WDP4's, WDP4B's or WDP4D's working cab in its vehicle, in the background (Cycles, no window).

    blender --background --factory-startup --python tools/blender/view_cab_wdp4.py -- <vehicle.glb> <desk.glb> <out folder> wdp4|wdp4b|wdp4d
        [--view=name,...] [--night] [--check] [--turn=Node:x|y|z:degrees,...] [--w=960] [--samples=24] [--net]

The vehicle's body is kept, its old interior and its wipers are left out, upright bars stand before the glass as the game draws them
(game/stone_guards.gd); --net leaves the vehicle's own. A face seen from behind, which the game does not draw, is bright pink.
--check lists what of the desk lies outside the vehicle's lining. A track, a second one beside it and a signal stand ahead.
"""
import bpy, math, os, sys
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
args = sys.argv[sys.argv.index('--') + 1:]
VEHICLE, DESK, OUT, KEY = args[:4]
opt = {a[2:].split('=')[0]: a.split('=', 1)[-1] for a in args[4:]}
F = 10.544 if KEY == 'wdp4d' else 8.68; B = F - 2.05
E = Vector([float(q) for q in opt['eye'].split(',')]) if 'eye' in opt else Vector((-.70 if KEY == 'wdp4' else -.755, F - 1.08, 3.30))
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=VEHICLE)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and 'INTERIOR' in o.name: bpy.data.objects.remove(o)
hide = bpy.data.materials.new('hide'); hide.use_nodes = True; hide.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0
import bmesh
for o in bpy.data.objects:
    if o.type != 'MESH' or 'BODY' not in o.name: continue
    names = [m.name for m in o.data.materials]
    for i, n in enumerate(names):
        if n.endswith('_AB_Mesh') and 'net' not in opt: o.data.materials[i] = hide
    black = [i for i, n in enumerate(names) if n.endswith('_AB_Black')]; bm = bmesh.new(); bm.from_mesh(o.data)      # the wipers: thin slanting sticks on the glass
    gone = [f for f in bm.faces if f.material_index in black and all(3.05 < v.co.z < 3.86 and .4 < abs(v.co.x) < .95 and abs(abs(v.co.y) - (F - .1)) < .30 for v in f.verts)]
    bmesh.ops.delete(bm, geom=gone, context='FACES'); bm.to_mesh(o.data); bm.free()
before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=DESK)
mine = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
for t in opt.get('turn', '').split(',') if 'turn' in opt else []:
    name, axis, deg = t.split(':'); o = bpy.data.objects[name]; a = math.radians(float(deg))      # the game's axes: x right, y up, z to the driver
    o.rotation_mode = 'QUATERNION'; o.rotation_quaternion = o.rotation_quaternion @ Matrix.Rotation(a, 3, {'x': (1, 0, 0), 'y': (0, 0, 1), 'z': (0, -1, 0)}[axis]).to_quaternion()
bpy.context.view_layer.update()
if 'check' in opt:
    v = []; f = []
    for o in bpy.data.objects:
        if o in before and o.type == 'MESH' and 'BODY' in o.name:
            keep = {i for i, m in enumerate(o.data.materials) if m.name.endswith('_AB_CabWall')}; n = len(v); v += [o.matrix_world @ p.co for p in o.data.vertices]; f += [tuple(n + i for i in p.vertices) for p in o.data.polygons if p.material_index in keep]
    shell = BVHTree.FromPolygons(v, f); bad = 0; worst = {}
    for o in mine:
        for p in o.data.vertices:
            w = o.matrix_world @ p.co
            for middle in (Vector((0, F - 1.0, 3.3)),):
                d = w - middle; hit = shell.ray_cast(middle, d.normalized(), d.length)
                if hit[0] is not None and hit[3] < d.length - .012 and abs(w.x) < 2: bad += 1; k = o.name; worst.setdefault(k, []).append((round(d.length - hit[3], 3), tuple(round(c, 3) for c in w)))
    print('OUTSIDE %d points' % bad)
    for k, q in worst.items(): print('  ', k, len(q), sorted(q)[-4:])
s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.samples = int(opt.get('samples', 24)); s.cycles.use_denoising = True; s.render.threads_mode = 'FIXED'; s.render.threads = int(opt.get('threads', 10))
s.render.resolution_x = int(opt.get('w', 960)); s.render.resolution_y = s.render.resolution_x * 9 // 16; s.view_settings.view_transform = 'AgX'
night = 'night' in opt
s.world = bpy.data.worlds.new('w'); s.world.use_nodes = True; s.world.node_tree.nodes['Background'].inputs[0].default_value = (.004, .005, .009, 1) if night else (.55, .70, .92, 1)
def light(kind, at, energy, size=.1, colour=(1, 1, 1), towards=None):
    l = bpy.data.lights.new('l', kind); l.energy = energy; l.color = colour
    if kind == 'POINT': l.shadow_soft_size = size
    o = bpy.data.objects.new('l', l); o.location = at; s.collection.objects.link(o)
    if towards: o.rotation_euler = (Vector(towards) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
if not night: light('SUN', (5, 20, 20), 2.6, towards=(-3, 5, 0)); light('POINT', (0, F - 1.1, 3.75), 10, .25)
elif opt['night'] == 'lamp': light('POINT', (0, F - 1.2, 3.85), 8, .08, (1, .86, .66))
def plain(name, verts, faces, colour, glow=0):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); m = bpy.data.materials.new(name); m.use_nodes = True; q = m.node_tree.nodes['Principled BSDF']; q.inputs[0].default_value = (*colour, 1)
    if glow: q.inputs['Emission Color'].default_value = (*colour, 1); q.inputs['Emission Strength'].default_value = glow
    me.materials.append(m); s.collection.objects.link(bpy.data.objects.new(name, me))
def strip(name, x0, x1, y0, y1, z, colour): plain(name, [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], [(0, 1, 2, 3)], colour)
def post(name, x, y, z0, z1, r, colour, glow=0): plain(name, [(x + a, y + b, z) for z in (z0, z1) for a, b in ((-r, -r), (r, -r), (r, r), (-r, r))], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)], colour, glow)
strip('grass', -80, 80, 12, 500, -.7, (.10, .16, .06))
for c in (0, -5.3):
    strip('ballast', c - 1.9, c + 1.9, -20, 500, -.35, (.28, .25, .22))
    for i in range(160): strip('sleeper', c - 1.37, c + 1.37, 12 + i * .65, 12.25 + i * .65, -.20, (.45, .44, .41))
    for a in (-.87, .80): strip('railhead', c + a, c + a + .07, 0, 500, 0, (.55, .53, .52)); strip('railfoot', c + a - .03, c + a + .10, 0, 500, -.12, (.25, .18, .14))
post('signal', -2.6, 160, -.5, 5.6, .09, (.6, .6, .6)); post('head', -2.6, 160, 4.4, 5.9, .24, (.02, .02, .02)); post('lamp', -2.6, 159.72, 4.6, 4.85, .12, (1, .05, .02), 6)
if 'net' not in opt:            # as game/stone_guards.gd: 14 upright bars and one across, 5 mm
    mid, wide = (.68, 1.27) if KEY == 'wdp4' else (.715, 1.37)
    y = lambda z: F + .088 - (z - 3.02) * math.tan(math.radians(23.3))
    def stick(a, b, r=.0025):
        a, b = Vector(a), Vector(b); d = (b - a).normalized(); u = d.orthogonal().normalized(); w = d.cross(u); plain('bar', [p + (u * math.cos(t * math.pi / 3) + w * math.sin(t * math.pi / 3)) * r for p in (a, b) for t in range(6)], [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)], (.02, .02, .02))
    for e in (-1, 1):
        for i in range(14): x = e * mid - wide / 2 + wide * (i + 1) / 15; stick((x, y(3.02), 3.02), (x, y(3.94), 3.94))
        stick((e * mid - wide / 2, y(3.12), 3.12), (e * mid + wide / 2, y(3.12), 3.12))
for m in bpy.data.materials:
    if not m.use_nodes or 'Principled BSDF' not in m.node_tree.nodes: continue
    q = m.node_tree.nodes['Principled BSDF']; t = m.node_tree
    if 'desk_' in m.name and 'glass' not in m.name:
        if 'glow' in m.name: q.inputs['Emission Strength'].default_value = .5 if night else 0
        g = t.nodes.new('ShaderNodeNewGeometry'); e = t.nodes.new('ShaderNodeEmission'); e.inputs[0].default_value = (1, 0, .7, 1); e.inputs[1].default_value = .5; x = t.nodes.new('ShaderNodeMixShader')
        o = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL'); t.links.new(g.outputs['Backfacing'], x.inputs[0]); t.links.new(q.outputs[0], x.inputs[1]); t.links.new(e.outputs[0], x.inputs[2]); t.links.new(x.outputs[0], o.inputs[0])
    if 'glass' in m.name.lower(): q.inputs['Alpha'].default_value = .05
cam = bpy.data.cameras.new('c'); cam.sensor_fit = 'VERTICAL'; cam.clip_start = .02; co = bpy.data.objects.new('c', cam); s.collection.objects.link(co); s.camera = co
at = lambda x, d, z: Vector((x, F - d, z)); L = -1.421 if KEY == 'wdp4' else -1.497
VIEWS = dict(seat=(E, E + Vector((0, 1, -.16)), 76), ahead=(E, E + Vector((0, 1, -.03)), 76), down=(E, E + Vector((.04, .70, -.52)), 76), left=(E, E + Vector((-1, .45, -.20)), 76), right=(E, E + Vector((1.2, .7, -.24)), 76), behind=(E, E + Vector((.5, -1, -.12)), 76),
    dials=(E, at(L + .52, .33, 2.87), 40), meters=(E, at(L + .70, .33, 2.89), 26), hands=(E, at(L + .36, .56, 2.76), 44), hands2=(at(L + .75, .95, 3.12), at(L + .20, .55, 2.76), 46), plate=(at(L + .75, .95, 3.12), at(L + .72, .60, 2.72), 46), drum=(at(L + .34, .88, 3.02), at(L + .12, .55, 2.78), 40),
    slot=(at(L + .30, .72, 2.98), at(L + .11, .56, 2.80), 40), corner=(at(-.9, 1.2, 3.3), at(-1.4, 2.0, 3.0), 60),
    screen=(E, at(L + .665, .36, 2.88), 24), screens=(E, at(L + .55, .36, 2.88), 56), gauges=(at(-.45, 1.0, 3.25), at(L + 1.2, .36, 2.86), 46), mate=(at(.75, 1.08, 3.3), at(L + 2.3, .4, 2.80), 66),
    room=(at(1.0, 1.75, 3.55), at(-.6, .45, 2.65), 80), room2=(at(1.2, .35, 3.6), at(-.6, 1.7, 2.6), 80), back=(at(-.35, .55, 3.35), at(-.05, 2.0, 3.05), 82), rear=(at(-.9, .5, 3.55), at(1.0, 1.9, 2.6), 72), front=(at(.1, 1.75, 3.2), at(0, 0, 2.95), 86), roof=(at(-.6, 1.6, 2.8), at(.1, .6, 4.1), 80),
    outside=(Vector((-2.8, F + 7, 3.6)), Vector((-.1, F - .5, 3.0)), 28), side=(Vector((-7, F - .8, 3.4)), Vector((0, F - .8, 3.1)), 26))
os.makedirs(OUT, exist_ok=True)
for name in opt.get('view', 'seat,down').split(','):
    a, to, field = VIEWS[name]; co.location = a; co.rotation_euler = (Vector(to) - Vector(a)).to_track_quat('-Z', 'Y').to_euler(); cam.angle_y = math.radians(field)
    s.render.filepath = os.path.join(os.path.abspath(OUT), KEY + '-' + name + ('-night' if night else '') + '.png'); bpy.ops.render.render(write_still=True); print('VIEW', s.render.filepath)
