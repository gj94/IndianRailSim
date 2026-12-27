"""Makes the author's fittings light: tools/blender/parts/cab_fittings.blend, in place.

    blender --background tools/blender/parts/cab_fittings.blend --python tools/blender/cab_slim.py

The source rounds the edges of every slat and screw with three steps, 188 triangles for a small
box. A driver sees them from half a metre and more. Here each loose piece is told by its form:
a box stays a box (large ones keep a step at the edges, round ones two or three), a screw head becomes a disc with a
line for its slot, wire gets five sides, a hoop fewer steps; what is left is thinned as a whole.
pick_cab_parts.py runs it after picking. Not twice on the same file: cushions and the like would be thinned again.
"""
import bpy, bmesh, math
from mathutils import Matrix, Vector

KEEP = {'cloth': .55}                                    # of the triangles of a piece that is no simple form, by paint
OTHERS = .30

def pieces(bm):
    seen = set(); out = []
    for f in bm.faces:
        if f in seen: continue
        todo = [f]; seen.add(f); piece = []
        while todo:
            g = todo.pop(); piece.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen: seen.add(h); todo.append(h)
        out.append(piece)
    return out

def points(piece): return list({v: None for f in piece for v in f.verts})
def tris(piece): return sum(len(f.verts) - 2 for f in piece)

def box(piece):
    """Its three half axes and middle, when it is a box with or without rounded edges."""
    sums = []
    for f in sorted(piece, key=lambda f: -f.calc_area()):
        for s in sums:
            if s[0].dot(f.normal) > .999: s[1] += f.calc_area(); break
        else: sums.append([f.normal.copy(), f.calc_area()])
    sums.sort(key=lambda s: -s[1]); axes = []
    for n, _ in sums:
        if all(abs(n.dot(a)) < .02 for a in axes): axes.append(n)
        if len(axes) == 3: break
    if len(axes) < 3: return None
    co = [v.co for v in points(piece)]; mid = Vector((0, 0, 0)); half = []
    for a in axes: lo, hi = min(c.dot(a) for c in co), max(c.dot(a) for c in co); half.append((hi - lo) / 2); mid += a * (lo + hi) / 2
    if min(half) < 1e-6: return None
    full = 8 * half[0] * half[1] * half[2]; got = sum(f.calc_center_median().dot(f.normal) * f.calc_area() for f in piece) / 3
    return (axes, half, mid) if got / full > .90 else None

def spread(co):
    """Middle, and the directions of a cloud of points with its half sizes, longest first."""
    mid = sum(co, Vector((0, 0, 0))) / len(co); import numpy as np
    a = np.array([c - mid for c in co]); w, v = np.linalg.eigh(a.T @ a); ax = [Vector(v[:, k]) for k in (2, 1, 0)]
    return mid, ax, [(max(c.dot(k) for c in co) - min(c.dot(k) for c in co)) / 2 for k in ax]

class Out:
    def __init__(self): self.v, self.f, self.m, self.s = [], [], [], []
    def add(self, v, f, m, s): b = len(self.v); self.v += [tuple(p) for p in v]; self.f += [tuple(b + i for i in q) for q in f]; self.m += [m] * len(f); self.s += [s] * len(f)

def wire(out, line, r, sides, mat, closed, ends=True):
    """A round rod or hoop through points."""
    n = len(line); v = []
    for i, p in enumerate(line):
        t = (line[(i + 1) % n] - line[i - 1]) if closed else (line[min(i + 1, n - 1)] - line[max(i - 1, 0)]); t.normalize()
        a = t.cross(wire.up).normalized(); b = t.cross(a); v += [p + r * (a * math.cos(2 * math.pi * k / sides) + b * math.sin(2 * math.pi * k / sides)) for k in range(sides)]
    f = [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) % n * sides + (k + 1) % sides, (i + 1) % n * sides + k) for i in range(n if closed else n - 1) for k in range(sides)]
    if not closed and ends: f += [tuple(range(sides))[::-1], tuple((n - 1) * sides + k for k in range(sides))]
    q = f[0]; middle = sum(v[:sides], Vector((0, 0, 0))) / sides; no = (v[q[1]] - v[q[0]]).cross(v[q[2]] - v[q[0]])
    if no.dot(v[q[0]] + v[q[1]] - middle * 2) < 0: f = [g[::-1] for g in f]
    out.add(v, f, mat, True)

def slim(o):
    me = o.data; bm = bmesh.new(); bm.from_mesh(me); bm.normal_update(); names = [m.name[5:] for m in me.materials]; out = Out(); rest = []; all_of = pieces(bm); was = sum(tris(p) for p in all_of)
    dark = next((i for i, n in enumerate(names) if n.startswith('Black recesses')), None); heads = []
    for p in all_of:                                      # the screw heads first: their slots go with them
        if names[p[0].material_index].startswith('Satin screw'):
            mid, ax, half = spread([v.co for v in points(p)])
            if tris(p) > 60 and half[0] < .015 and half[2] < half[0] * .6 and abs(half[0] - half[1]) < half[0] * .15: heads.append((p, mid, ax[2], half[0], half[2]))
    slots = {}
    for i, (p, mid, n, r, h) in enumerate(heads):
        for q in all_of:
            if dark is None or q[0].material_index != dark or q in slots.values(): continue
            b = box(q)
            if b and max(b[1]) < r * 1.2 and (b[2] - mid).length < r: slots[i] = q; break
    done = {id(h[0]) for h in heads} | {id(q) for q in slots.values()}
    whole = sum((v.co for v in bm.verts), Vector((0, 0, 0))) / max(1, len(bm.verts))
    for i, (p, mid, n, r, h) in enumerate(heads):
        q = slots.get(i); turn = None
        if q:
            axes, half, m = box(q); turn = max(zip(half, axes), key=lambda t: t[0])[1]; n = n if (m - mid).dot(n) > 0 else -n
        elif (mid - whole).dot(n) < 0: n = -n
        a = (turn or n.orthogonal()).normalized(); b = n.cross(a); k = 10
        ring = [mid + r * (a * math.cos(2 * math.pi * j / k) + b * math.sin(2 * math.pi * j / k)) for j in range(k)]
        out.add([c - n * h for c in ring] + [c + n * h for c in ring], [(j, (j + 1) % k, k + (j + 1) % k, k + j) for j in range(k)], p[0].material_index, True); out.add([c + n * h for c in ring], [tuple(range(k))], p[0].material_index, False)
        if dark is not None: t = mid + n * (h + .00008); out.add([t - a * r * .8 - b * r * .13, t + a * r * .8 - b * r * .13, t + a * r * .8 + b * r * .13, t - a * r * .8 + b * r * .13], [(0, 1, 2, 3)], dark, False)
    for p in all_of:
        if id(p) in done: continue
        mat, soft = p[0].material_index, p[0].smooth; co = [v.co for v in points(p)]; b = box(p) if tris(p) > 44 else None
        if b:
            axes, half, mid = b; one = bmesh.new(); bmesh.ops.create_cube(one, size=2.0)
            if axes[0].cross(axes[1]).dot(axes[2]) < 0: axes[2] = -axes[2]
            for v in one.verts: v.co = mid + sum((axes[k] * half[k] * v.co[k] for k in range(3)), Vector((0, 0, 0)))
            one.normal_update()
            # How round its edges are: how far it falls short of a sharp corner, on each pair of sides.
            short = sorted((half[i] + half[j] - max((c - mid).dot(axes[i]) * a + (c - mid).dot(axes[j]) * b for c in co for a in (-1, 1) for b in (-1, 1))) / (2 - math.sqrt(2)) for i, j in ((0, 1), (0, 2), (1, 2)))[1]
            r = min(short, min(half) * .95); soft = r > .008
            if soft or (max(half) > .075 and min(half) > .008): bmesh.ops.bevel(one, geom=one.edges[:], offset=max(r, .001), segments=3 if r > .02 else 2 if soft else 1, affect='EDGES', profile=.5)
            one.verts.index_update(); out.add([v.co for v in one.verts], [[v.index for v in f.verts] for f in one.faces], mat, soft); one.free(); continue
        mid, ax, half = spread(co)
        if tris(p) == 512 and soft:                       # a hoop: 32 steps of 8 sides
            n = ax[2]; flat = [(c - mid) - n * (c - mid).dot(n) for c in co]; far, near = max(c.length for c in flat), min(c.length for c in flat); R, r = (far + near) / 2, (far - near) / 2
            if r < R * .2 and abs(half[2] - r) < r * .3:
                k = 16 if R < .06 else 24 if R < .10 else 32 if r < .004 else 44; wire.up = n; a = n.orthogonal().normalized(); c = n.cross(a)
                wire(out, [mid + R * (a * math.cos(2 * math.pi * j / k) + c * math.sin(2 * math.pi * j / k)) for j in range(k)], r, 5 if r < .004 else 6, mat, True); continue
        if 20 < tris(p) and half[0] > 4 * half[1]:        # a straight rod
            d = [((c - mid) - ax[0] * (c - mid).dot(ax[0])).length for c in co]; r = max(d)
            if abs(half[1] - half[2]) < r * .15 and sum(q > r * .8 for q in d) > .6 * len(d):
                wire.up = ax[1]; wire(out, [mid - ax[0] * half[0], mid + ax[0] * half[0]], r, 5 if r < .004 else 10, mat, False); continue
        if 44 < tris(p) and soft and half[0] > 15 * half[1] and half[2] < .002:      # a bent wire
            k = 5 if half[0] > .1 else 3; line = []
            for j in range(k):
                x = half[0] * (2 * j / (k - 1) - 1); by = sorted(co, key=lambda c: abs((c - mid).dot(ax[0]) - x))[:8]; c = sum(by, Vector((0, 0, 0))) / len(by); line.append(c + ax[0] * (x - (c - mid).dot(ax[0])))
            wire.up = ax[1]; wire(out, line, half[2], 5, mat, False, False); continue
        rest.append(p)
    for p in rest:
        mat, soft = p[0].material_index, p[0].smooth; at = {v: i for i, v in enumerate(points(p))}
        me2 = bpy.data.meshes.new('one'); me2.from_pydata([v.co for v in at], [], [[at[v] for v in f.verts] for f in p])
        if tris(p) > 120:
            t = bpy.data.objects.new('one', me2); bpy.context.scene.collection.objects.link(t); keep = KEEP.get('cloth') if names[mat] == 'Blue vinyl crew seat' else OTHERS
            d = t.modifiers.new('d', 'DECIMATE'); d.ratio = max(keep, 40 / tris(p)); me2 = bpy.data.meshes.new_from_object(t.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        out.add([v.co for v in me2.vertices], [tuple(q.vertices) for q in me2.polygons], mat, soft)
    bm.free(); new = bpy.data.meshes.new(o.name); new.from_pydata(out.v, [], out.f)
    for m in me.materials: new.materials.append(m)
    for q, m, s in zip(new.polygons, out.m, out.s): q.material_index = m; q.use_smooth = s
    o.data = new; new.name = me.name; now = sum(len(q.vertices) - 2 for q in new.polygons); print('SLIM', o.name, was, '->', now, 'pieces', len(all_of), 'thinned', len(rest)); return now

if __name__ == '__main__':
    made = [o for o in bpy.data.objects if o.type == 'MESH' and o.name != 'one']; total = sum(slim(o) for o in made); print('SLIM all', total)
    bpy.data.libraries.write(bpy.data.filepath, set(made), compress=True)
