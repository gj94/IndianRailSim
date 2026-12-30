"""Contact sheets of the poses on the grey bodies (for working on poses.py; not of the game's light).

  blender --background --python tools/blender/people/pose_sheet.py -- --data=<folder of poses.bin> --out=x.png [--sex=M] [--clips=sit_lap,..|walk|walk_skirt]
      [--moments=0,.5] [--turn=35] [--high=12] [--key=slim|broad|old] [--zoom=1.0]
Every clip is a column, every moment a row. Skins the bodies exactly as the shader does.
"""
import bpy, sys, json, math
from pathlib import Path
import numpy as np
from mathutils import Vector
sys.path.insert(0, str(Path(__file__).resolve().parent))
import posekit as pk
A = dict(a[2:].split('=', 1) for a in sys.argv[sys.argv.index('--') + 1:])
data = Path(A.get('data', str(Path(__file__).resolve().parent))); info = json.loads((data / 'poses.json').read_text()); raw = np.fromfile(data / 'poses.bin', np.float32).reshape(info['rows'], 94, 2, 4).astype(float)
sex = A.get('sex', 'M'); body = info['bodies'][sex.lower()]; clips = {c['name']: c for c in body['clips']}
bodies = {}
def load(sit):
    if sit in bodies: return bodies[sit]
    name = 'body_' + sex + ('_sit' if sit else '')
    with bpy.data.libraries.load('E:/ClaudeWS/tg-data/pax-shared/body_%s.blend' % sex) as (a, b): b.objects = [name]
    o = b.objects[0]; me = o.data
    src = me.shape_keys.key_blocks[A['key']].data if A.get('key') else me.vertices
    co = np.array([v.co for v in src]); w = np.zeros((len(co), 94)); names = [g.name for g in o.vertex_groups]
    for v in me.vertices:
        for g in v.groups: w[v.index, pk.INDEX[names[g.group]]] = g.weight
    bodies[sit] = (np.stack([-co[:, 0], co[:, 2], co[:, 1]], 1), w, [tuple(reversed(p.vertices)) for p in me.polygons]); return bodies[sit]
def qrot(q, v):    # q (n,4: x y z w)
    u = q[..., :3]; t = 2 * np.cross(u, v); return v + q[..., 3:] * t + np.cross(u, t)
def qm(a, b):
    ax, ay, az, aw = np.moveaxis(a, -1, 0); bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw*bx + ax*bw + ay*bz - az*by, aw*by - ax*bz + ay*bw + az*bx, aw*bz + ax*by - ay*bx + az*bw, aw*bw - ax*bx - ay*by - az*bz], -1)
def world(row):
    q = raw[row, :, 0].copy(); j = raw[row, :, 1, :3].copy(); up = np.array(info['over_chest'], bool); c = pk.INDEX['chest']
    j[up] = j[c] + qrot(np.repeat(q[c][None], up.sum(), 0), j[up]); q[up] = qm(np.repeat(q[c][None], up.sum(), 0), q[up]); return q, j
def skin(row, sit):
    v, w, faces = load(sit); q, j = world(row); r = np.array(body['sit_joints' if sit else 'joints'])
    for i, n in enumerate(pk.NAMES):
        if n[:4] in ('eye_', 'lid_') or n == 'jaw': j[i] = j[5] + qrot(q[5], r[i] - r[5]); q[i] = q[5]
        if sit and n in body['sit_turns']: b = np.array(body['sit_turns'][n]); q[i] = qm(q[i], b * [-1, -1, -1, 1])
    out = np.zeros_like(v)
    for i in range(94):
        k = w[:, i] > 0
        if k.any(): out[k] += w[k, i:i + 1] * (j[i] + qrot(np.repeat(q[i][None], k.sum(), 0), v[k] - r[i]))
    return out, faces, q, j
def put(name, v, faces, at, colour):
    me = bpy.data.meshes.new(name); me.from_pydata([(at[0] - p[0] * 1.0 * -1, p[2] * -1 * -1, p[1] + at[1]) for p in v], [], faces); me.shade_smooth()
    o = bpy.data.objects.new(name, me); o.color = colour; bpy.context.collection.objects.link(o); return o
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
want = A.get('clips', 'all'); moments = [float(x) for x in A.get('moments', '0').split(',')]
if want.startswith('walk'):
    first = body['walk']['skirt' if 'skirt' in want else 'plain'] + 24 * int(A.get('level', '5')); cols = [('w', first + int(k * 24 / 8), 24) for k in range(8)]; names = ['walk']
else:
    names = [n for n in clips if want in ('all',) or any(n.startswith(x) for x in want.split(','))]; cols = [(n, clips[n]['row'], clips[n]['frames']) for n in names]
print('SHEET', len(cols), names)
turn = math.radians(float(A.get('turn', 35))); high = math.radians(float(A.get('high', 12))); per = int(A.get('per', 8)); step = 1.15 if not want.startswith('walk') else 1.0
lines = []
for a in range(0, len(cols), per): lines += [(cols[a:a + per], m) for m in moments]
c, s = math.cos(turn), math.sin(turn)
for y, (line, m) in enumerate(lines):
    for x, (n, row, frames) in enumerate(line):
        sit = n.startswith('sit'); v, f, q, j = skin(row + int(m * frames) % frames, sit)
        def spin(v): return np.stack([c * v[:, 0] + s * v[:, 2], v[:, 1], -s * v[:, 0] + c * v[:, 2]], 1)
        put(n, spin(v), f, (x * step, -y * 1.9), (.75, .72, .68, 1))
        if 'skirt' in want or (n.startswith('stand') and A.get('skirt')):
            pts = np.array([j[pk.INDEX['skirt%d_%d' % (k, r)]] for r in range(3) for k in range(8)]); put('cloth', spin(pts), [(r * 8 + k, r * 8 + (k + 1) % 8, r * 8 + 8 + (k + 1) % 8, r * 8 + 8 + k) for r in range(2) for k in range(8)], (x * step, -y * 1.9), (.3, .5, .9, 1))
        boxes = [((-.45, 0, -.60), (.45, -.02, .30))] if not sit else [((-.27, .43, -.33), (.27, .36, .16)), ((-.27, 1.0, .125), (.27, .43, .16)), ((-.45, 0, -.60), (.45, -.02, .30))]
        for a, b in boxes:
            v8 = np.array([[(a, b)[i][0], (a, b)[k][1], (a, b)[l][2]] for i in (0, 1) for k in (0, 1) for l in (0, 1)]); put('seat', spin(v8), [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], (x * step, -y * 1.9), (.25, .35, .5, 1))
        if 'chest' in A: pass
sc = bpy.context.scene; sc.render.engine = 'BLENDER_WORKBENCH'; sc.display.shading.light = 'STUDIO'; sc.display.shading.color_type = 'OBJECT'; sc.display.shading.show_cavity = True; sc.display.shading.show_shadows = True
wide = per * step if len(cols) >= per else len(cols) * step; tall = len(lines) * 1.9
cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); bpy.context.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'
px = int(A.get('px', 240)); sc.render.resolution_x = int(wide / step * px); sc.render.resolution_y = int(sc.render.resolution_x * tall / wide); cam.data.ortho_scale = max(wide, tall)
mid = Vector(((wide - step) / 2, 0, .85 - (len(lines) - 1) * .95)); cam.location = mid + Vector((0, -20 * math.cos(high), 20 * math.sin(high))); cam.rotation_euler = (mid - cam.location).to_track_quat('-Z', 'Y').to_euler()
sc.render.filepath = A['out']; bpy.ops.render.render(write_still=True)
