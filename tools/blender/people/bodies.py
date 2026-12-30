"""The standard bodies every outfit of the new passengers is laid on: motion's bodies (skeleton.py: same joints,
stand and sit bind pose), evened out like a tailor's dummy, with the soft shapes slim, broad and old.

  export BLENDER_USER_RESOURCES=<a copy of .local/mpfb/profile>
  blender --background --python tools/blender/people/bodies.py -- [--out=E:/ClaudeWS/tg-data/pax-shared] [--only=M,W,C]

body_{M,W,C}.blend: body_X, body_X_sit (our 94 vertex groups; shape keys slim / broad / old: joints stay where they
are and nothing within 14 cm of the neck's axis moves), armatures pax_X, pax_X_sit. Building steps only: never
exported or shown. MPFB / MakeHuman base mesh, CC0.
"""
import bpy, sys
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import skeleton as sk

SOFT = {'slim': dict(weight=.18, muscle=.45), 'broad': dict(weight=1.0, muscle=.42), 'old': dict(age=.8, muscle=.35, weight=.66)}
BELLY = {'slim': -.006, 'broad': .04, 'old': .03}      # metres in front at the navel: what the settings leave out

def coords(me):
    a = np.zeros(len(me.vertices) * 3); me.vertices.foreach_get('co', a); return a.reshape(-1, 3)
def ramp(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def samples(at, size=.007, extra=None):
    """One point a cell: every piece of the surface counts by its area, however dense the mesh is there."""
    key = np.floor(at / size).astype(int)
    _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel(); n = np.bincount(inv)
    a = at if extra is None else np.column_stack([at, extra])
    return np.stack([np.bincount(inv, a[:, k]) / n for k in range(a.shape[1])], 1)

def weights_of(ob, *names):
    ids = {g.index for g in ob.vertex_groups if g.name.startswith(names)}
    return np.array([sum(g.weight for g in v.groups if g.group in ids) for v in ob.data.vertices])

def mannequin(body, sex):
    """Evened out as a tailor's dummy: by place, not by neighbours (the mesh is a hundred times denser at some
    spots); smoothing out and back (Taubin), so that the girth stays."""
    from mathutils.kdtree import KDTree
    j = sk.canon()[sex]['joints']; neck, hip = j['neck'][2], j['thigh_L'][2]
    at = coords(body.data); z = at[:, 2]; x = np.abs(at[:, 0])
    trunk = weights_of(body, 'pelvis', 'spine', 'chest', 'thigh', 'neck') > .5
    f = ramp(neck - .04, neck - .11, z) * ramp(hip - .2, hip - .1, z) * trunk * ramp(.2, .15, x)
    who = np.nonzero(f > .01)[0]
    # The seat and the cleft between the legs first, wide; then everything once more, finer.
    for wide, sigma, times in ((ramp(hip - .16, hip - .08, z) * ramp(hip + .12, hip + .02, z), .032, 6), (np.ones(len(at)), .026, 5 if sex == 'W' else 7)):
        for step in range(times * 2):
            pts = samples(at); tree = KDTree(len(pts))
            for i, q in enumerate(pts): tree.insert(q, i)
            tree.balance(); gain = 1.0 if step % 2 == 0 else -.72
            new = at.copy()
            for i in who:
                if wide[i] < .01: continue
                near = tree.find_range(at[i], sigma * 2.2)
                if not near: continue
                k = [n[1] for n in near]; g = np.exp(-(np.array([n[2] for n in near]) / sigma) ** 2)
                new[i] = at[i] + ((pts[k] * g[:, None]).sum(0) / g.sum() - at[i]) * gain * f[i] * wide[i]
            at = new
    body.data.vertices.foreach_set('co', at.ravel()); body.data.update()

def soft_shapes(body, sex, plain):
    """The same joints in the same pose from other settings: how far each point moves along the surface's normal, evened."""
    j = sk.canon()[sex]['joints']; at = coords(body.data); n = np.zeros(at.size); body.data.vertices.foreach_get('normal', n); n = n.reshape(-1, 3)
    fixed = weights_of(body, 'head', 'jaw', 'eye', 'lid', 'hand', 'thumb', 'index', 'middle', 'ring', 'little', 'foot', 'toe')
    trunk = weights_of(body, 'pelvis', 'spine', 'chest', 'neck') > .5
    axis = np.hypot(at[:, 0], at[:, 1] - j['neck'][1])
    keep = np.where(at[:, 2] > j['neck'][2] - .13, ramp(.14, .21, axis), 1.0) * (1 - np.clip(fixed * 1.5, 0, 1)) * (at[:, 2] < j['neck'][2] + .01)
    navel = (j['spine1'][2] + j['spine2'][2]) / 2 - .01
    body.shape_key_add(name='Basis')
    for name, change in SOFT.items():
        base, rig = sk.human(sex, **change); other = sk.to_bind(base, rig, sex)
        d = np.clip(((coords(other.data) - plain) * n).sum(1), -.03, .06)
        out = np.zeros(len(d))
        for part in (trunk, ~trunk):
            p = samples(at[part], .012, d[part])
            for i in np.nonzero(part)[0]:
                g = np.exp(-((p[:, :3] - at[i]) ** 2).sum(1) / .03 ** 2); out[i] = (g * p[:, 3]).sum() / g.sum()
        front = np.clip(-n[:, 1], 0, 1) ** .7
        out += trunk * BELLY[name] * np.exp(-((at[:, 2] - navel) / .11) ** 2) * (front + .35 * np.clip(1 - front, 0, 1) * (np.abs(n[:, 2]) < .6))
        k = body.shape_key_add(name=name); k.data.foreach_set('co', (at + n * (out * keep)[:, None]).ravel()); k.value = 0
        print('SOFT', sex, name, round(float((out * keep).min()), 3), round(float((out * keep).max()), 3), flush=True)
        for o in (base, rig, other): bpy.data.objects.remove(o)

def make(sex, folder):
    bpy.ops.wm.read_homefile(use_empty=True)
    base, rig = sk.human(sex); body = sk.to_bind(base, rig, sex); body.name = body.data.name = 'body_' + sex
    for o in (base, rig): bpy.data.objects.remove(o)
    plain = coords(body.data)
    mannequin(body, sex)
    if sex != 'C': soft_shapes(body, sex, plain)
    seat = body.copy(); seat.data = body.data.copy(); bpy.context.collection.objects.link(seat); seat.name = seat.data.name = 'body_' + sex + '_sit'
    turns = sk.sit_turns(sex); joint = {n: np.array(v) for n, v in sk.canon()[sex]['joints'].items()}
    rows = sk.get_weights(seat); names = list(turns); W = np.zeros((len(rows), len(names))); index = {n: i for i, n in enumerate(names)}
    for i, w in enumerate(rows):
        for n, x in w.items(): W[i, index['pelvis' if n.startswith('skirt') else n]] += x
    def sit(at):
        out = np.zeros_like(at)
        for n, k in index.items():
            if W[:, k].any():
                q, to = turns[n]; out += W[:, k:k + 1] * ((at - joint[n]) @ np.array(q.to_matrix()).T + np.array(to))
        return out
    keys = seat.data.shape_keys.key_blocks if seat.data.shape_keys else []
    for k in keys:
        a = np.zeros(len(rows) * 3); k.data.foreach_get('co', a); k.data.foreach_set('co', sit(a.reshape(-1, 3)).ravel())
    seat.data.vertices.foreach_set('co', sit(coords(body.data)).ravel()); seat.data.update()
    seat['sit'] = True
    for sit_ in (False, True): sk.make_rig(sex, sit_).name = 'pax_' + sex + ('_sit' if sit_ else '')
    for o in (body, seat): o.data.materials.clear()
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(folder) / ('body_%s.blend' % sex)), compress=True)
    print('BODY', sex, len(body.data.vertices), flush=True)

if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    out = 'E:/ClaudeWS/tg-data/pax-shared'; only = 'MWC'
    for a in args:
        if a.startswith('--out='): out = a[6:]
        if a.startswith('--only='): only = a[7:]
    for s in 'MWC':
        if s in only: make(s, out)
