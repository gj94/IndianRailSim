"""Pictures of the Chennai EMU's coaches or of the whole train (to check the work; never compared by a tool).

  blender -b --factory-startup --python render_emu.py -- <masters folder> <out folder> <dmc|tc|tl|train> <view,view> [samples] [width]
"""
import sys, time
from math import pi, radians
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index('--') + 1:]
folder, out, what, views = Path(args[0]), Path(args[1]), args[2], args[3].split(',')
samples = int(args[4]) if len(args) > 4 else 32
width = int(args[5]) if len(args) > 5 else 1600
RAKE = [('dmc', 0), ('tl', 1), ('tc', 0), ('dmc', 0), ('tc', 1), ('tc', 0), ('tc', 1), ('tc', 0), ('dmc', 1), ('tc', 1), ('tl', 0), ('dmc', 1)]
# eye, target, lens, inside. The cab is towards +y.
VIEWS = {
    'front': ((-1.8, 24, 2.3), (0, 10, 2.25), 62, 0), 'quarter': ((-8.5, 20.5, 2.9), (0, 5.0, 2.1), 36, 0), 'quarter_left': ((8.5, 20.5, 2.9), (0, 5.0, 2.1), 36, 0),
    'side': ((-42, 0, 2.9), (0, 0, 2.3), 66, 0), 'side_right': ((42, 0, 2.9), (0, 0, 2.3), 66, 0), 'rear': ((-7.5, -20, 2.9), (0, -5, 2.1), 36, 0),
    'near': ((-3.9, 13.4, 2.7), (-.6, 10.2, 2.35), 28, 0), 'door': ((-5.4, 1.6, 2.6), (-1.8, 3.2, 2.2), 30, 0), 'roof': ((-7, 14, 8), (0, 5.5, 3.6), 36, 0),
    'under': ((-7, 3, 1.0), (0, 0, .8), 26, 0), 'letters': ((-6.0, -8.4, 2.6), (-1.8, -7.8, 2.4), 36, 0), 'first': ((-5.6, 8.2, 2.6), (-1.8, 8.6, 2.5), 34, 0),
    'aisle': ((0, -9.6, 2.85), (0, 0, 2.35), 18, 1), 'aisle_back': ((0, 5.6, 2.85), (0, -5, 2.35), 18, 1), 'bay': ((.1, -3.9, 2.8), (-1.5, -5.9, 2.0), 17, 1), 'vestibule': ((1.0, -1.7, 2.8), (-1.6, -4.6, 2.1), 16, 1),
    'cab': ((0, 8.75, 2.95), (0, 10.4, 2.3), 15, 1), 'eye': ((.62, 9.26, 2.72), (.5, 20, 1.9), 17, 1),
    'train': ((-9.8, 27, 3.3), (0, -4, 2.0), 38, 0), 'train_far': ((-42, 62, 15), (0, -52, 1), 40, 0), 'station': ((-5.2, 30, 3.0), (-.2, -30, 2.4), 60, 0),
}
if what == 'train':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sets = {}
    for kind in ('dmc', 'tc', 'tl'):
        with bpy.data.libraries.load(str(folder / f'CHN_EMU_{kind.upper()}.blend'), link=True) as (src, dst): dst.collections = [c for c in src.collections if c.startswith('CHN')]
        sets[kind] = dst.collections[0]
    for i, (kind, back) in enumerate(RAKE):
        e = bpy.data.objects.new(f'car {i + 1}', None); bpy.context.scene.collection.objects.link(e)
        e.instance_type, e.instance_collection = 'COLLECTION', sets[kind]
        e.matrix_world = Matrix.Translation((0, -21.6 * i, 0)) @ Matrix.Rotation(pi if back else 0, 4, 'Z')
else:
    bpy.ops.wm.open_mainfile(filepath=str(folder / f'CHN_EMU_{what.upper()}.blend'), load_ui=False, use_scripts=False)
sc = bpy.context.scene


def light(kind, at, power, size=(.5, .2), aim=None, colour=(1, .97, .93)):
    d = bpy.data.lights.new('l', kind); d.energy, d.color = power, colour
    if kind == 'AREA': d.shape = 'RECTANGLE'; d.size, d.size_y = size
    o = bpy.data.objects.new('l', d); sc.collection.objects.link(o); o.location = at
    if aim: o.rotation_euler = (Vector(aim) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    return o


def sheet(name, verts, faces, colour, rough=.95):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces)
    m = bpy.data.materials.new(name); m.use_nodes = True; p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = (*colour, 1); p.inputs['Roughness'].default_value = rough
    me.materials.append(m); o = bpy.data.objects.new(name, me); sc.collection.objects.link(o)


world = bpy.data.worlds.new('w'); sc.world = world; world.use_nodes = True
back = world.node_tree.nodes['Background']; back.inputs[0].default_value = (.55, .70, .95, 1)
F = 700
sheet('ground', [(-F, -F, -.45), (F, -F, -.45), (F, F, -.45), (-F, F, -.45)], [(0, 1, 2, 3)], (.20, .19, .12))
sheet('ballast', [(x, y, z) for y in (-F, F) for x, z in ((-3.4, -.44), (-1.75, -.19), (1.75, -.19), (3.4, -.44))], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6)], (.22, .20, .18))
v, f = [], []
for i in range(-460, 80):
    y = i * .6; n = len(v)
    v += [(x, y + a, z) for a in (-.12, .12) for x in (-1.37, 1.37) for z in (-.20, -.13)]
    f += [tuple(n + q for q in face) for face in ((1, 3, 7, 5), (0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3))]
sheet('sleepers', v, f, (.36, .34, .31), .9)
for s in (-1, 1): sheet('rail', [(s * .873 + a, y, z) for y in (-F, F) for a, z in ((-.035, 0), (.035, 0), (.035, -.13), (-.035, -.13))], [(0, 1, 5, 4), (1, 2, 6, 5), (3, 0, 4, 7)], (.32, .28, .25), .4)
sun = light('SUN', (0, 0, 20), 3.5, colour=(1, .95, .86)); sun.data.angle = radians(1)
if any(VIEWS[q][3] for q in views):
    for y in range(-9, 11, 2): light('AREA', (0, y, 3.66), 14, (.5, 1.2))
cam = bpy.data.cameras.new('cam'); cam.clip_start = .02; cam.clip_end = 1500
c = bpy.data.objects.new('cam', cam); sc.collection.objects.link(c); sc.camera = c
sc.render.engine = 'CYCLES'; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 6; sc.cycles.use_adaptive_sampling = True
sc.render.threads_mode = 'FIXED'; sc.render.threads = 4
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = width, round(width * 9 / 16), 100
sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'
sc.render.image_settings.file_format = 'JPEG'; sc.render.image_settings.quality = 92; sc.render.use_persistent_data = True
for view in views:
    t = time.time(); eye, at, lens, inside = VIEWS[view]
    c.location = eye; cam.lens = lens; c.rotation_euler = (Vector(at) - c.location).to_track_quat('-Z', 'Y').to_euler()
    back.inputs[1].default_value = .55 if inside else .9; sc.view_settings.exposure = .5 if inside else .25
    sun.rotation_euler = Vector((12 if eye[0] < 0 else -12, -9 if eye[1] > -1 else 9, -12)).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = str(out / f'chn_{what}_{view}.jpg'); bpy.ops.render.render(write_still=True)
    print('RENDERED', sc.render.filepath, round(time.time() - t, 1), 's', flush=True)
