"""The free floor of a cab whose room is new (docs/walking.md, docs/cabs/system.md).

The walking grids of data/interiors were baked from the whole vehicles. A working cab that brings
its own seats and walls (`room` in its description) leaves the old grid wrong in the cab. This bakes
only the rows of the cab again, from the models the game itself draws: the vehicle without its
resting cab, and the desk's model in its place, turned for the rear cab. All other rows stay.

blender --background --factory-startup --python tools/blender/bake_cab_floor.py -- \
    <key> <desk.glb or -> <z from> <z to> <floor height> [--one] [--compare] [--own --doors=x,z[;x,z]]
z: along the front cab as the game has it, towards the front negative. --one: no rear cab.
"-" as the desk: the vehicle as it is. --compare: write nothing, say how the rows differ.
--own: a vehicle without grids in data/interiors (the WAGs: nobody could stand up in them). Its grids are made
new, with nothing but its cabs in them, and go to assets/models/cabs/floors.json, which game/cab/floors.gd adds
to the others; data/interiors stays as it is. --over (instead of --own): a vehicle whose grids are in data/interiors gets
changed copies of them in the same file, which stand in place of the old ones (the Amrit Bharat's WAP5). --doors: the front cab's side doors on the right of the vehicle,
as platform_walk.gd wants them; the left ones and the rear cab's are made from them.
"""
import bpy, json, math, os, sys
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2]
RADIUS = .16
HEIGHTS = (1.72, 1.08)
args = sys.argv[sys.argv.index('--') + 1:]
flags = [a for a in args if a.startswith('--')]
key, desk, z0, z1, level = [a for a in args if not a.startswith('--')]
z0, z1, level = float(z0), float(z1), float(level)


def triangles(path, skip):
    """All triangles of a .glb in the game's own axes."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / path))
    out = []
    for ob in bpy.context.scene.objects:
        if ob.type != 'MESH' or skip in ob.name: continue
        ob.data.calc_loop_triangles()
        pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
        pts = [Vector((p.x, p.z, -p.y)) for p in pts]        # glTF: x, up, towards the back
        out += [tuple(pts[i] for i in t.vertices) for t in ob.data.loop_triangles]
    return out


def near(tri, low, high):
    return (max(p.z for p in tri) > low and min(p.z for p in tri) < high and max(p.y for p in tri) > 1.0
            and min(p.y for p in tri) < 3.9 and min(p.x for p in tri) < 1.8 and max(p.x for p in tri) > -1.8)


def tree(tris):
    verts = [p for t in tris for p in t]
    return BVHTree.FromPolygons(verts, [(i, i + 1, i + 2) for i in range(0, len(verts), 3)], all_triangles=True)


vehicle = triangles(f'assets/models/ported/{key}.glb', 'DESK_REST' if desk != '-' else '\0')
own = triangles(desk, '\0') if desk != '-' else []
cabs = [(z0, z1, own)]
if '--one' not in flags:
    cabs.append((-z1, -z0, [tuple(Vector((-p.x, p.y, -p.z)) for p in t) for t in own]))

OWN = ROOT / 'assets/models/cabs/floors.json'
own_file = '--own' in flags or '--over' in flags
if '--over' in flags:
    floors = json.loads(OWN.read_text(encoding='utf-8')) if OWN.exists() else {}
    floors[key] = dict(over=True, **{state: json.loads((ROOT / 'data/interiors' / name).read_text(encoding='utf-8'))[key] for state, name in (('closed', 'walkways.json'), ('open', 'walkways_open.json'))})
elif own_file:
    pin = json.loads((ROOT / 'assets/models/ported/manifest.json').read_text(encoding='utf-8'))[key]
    floors = json.loads(OWN.read_text(encoding='utf-8')) if OWN.exists() else {}
    def empty(step, origin, width, rows, **more):
        return dict(step=step, radius=RADIUS, heights=list(HEIGHTS), origin=origin, width=width, side_doors=[], standing=['0' * width] * rows, crouching=['0' * width] * rows,
            floor_mm=[[0] * width for _ in range(rows)], source_sha256=pin['source_sha256'], source_revision=pin.get('source_revision', ''), **more)
    half = 9.52
    spots = [tuple(float(q) for q in d.split(',')) for f in flags if f.startswith('--doors=') for d in f[8:].split(';')]
    doors = [dict(point=[s * x, e * z], source_object=n) for x, z in spots for e, n in ((1, 'front'), (-1, 'rear')) if e > 0 or '--one' not in flags for s in (1, -1)]
    floors[key] = dict(closed=empty(.08, [-1.48, -half], 37, 238), open=empty(.04, [-1.5, -half], 75, 476, open_doors=[], gangway_ends=[], gangway_floor=1.34, gangway_join=11.65), doors=doors)

for name in ('walkways.json', 'walkways_open.json'):
    path = OWN if own_file else ROOT / 'data/interiors' / name
    data = floors if own_file else json.loads(path.read_text(encoding='utf-8'))
    grid = data[key]['closed' if name == 'walkways.json' else 'open'] if own_file else data[key]
    step, origin = grid['step'], grid['origin']
    for low, high, desk_tris in cabs:
        tris = [t for t in vehicle + desk_tris if near(t, low - .5, high + .5)]
        hull = tree(tris)
        floor = tree([t for t in tris if all(abs(p.y - level) <= .06 for p in t)
                      and abs((t[1] - t[0]).cross(t[2] - t[0]).normalized().y) > .6])
        changed = [0, 0]
        for row in range(len(grid['standing'])):
            z = origin[1] + (row + .5) * step
            if not low <= z <= high: continue
            line, levels = ['', ''], []
            for col in range(grid['width']):
                x = origin[0] + (col + .5) * step
                hit = floor.ray_cast(Vector((x, 2.0, z)), Vector((0, -1, 0)), .8)[0]
                at = hit.y if hit else 0
                levels.append(round(at * 1000))
                for state, height in enumerate(HEIGHTS):
                    clear = hit is not None
                    if clear:
                        top = hull.ray_cast(Vector((x, at + height, z)), Vector((0, -1, 0)), height + .04)[0]
                        clear = top is not None and top.y <= at + .10
                    if clear:
                        count = math.ceil((height - 2 * RADIUS - .05) / .08)
                        for i in range(count + 1):
                            up = RADIUS + .05 + i * (height - 2 * RADIUS - .05) / count
                            found = hull.find_nearest(Vector((x, at + up, z)), RADIUS + .006)
                            if found[0] is not None and found[3] < RADIUS + .005:
                                clear = False; break
                    line[state] += '1' if clear else '0'
            line[1] = ''.join('1' if '1' in pair else '0' for pair in zip(*line))
            for state, mask in enumerate((grid['standing'], grid['crouching'])):
                changed[state] += sum(a != b for a, b in zip(mask[row], line[state]))
                if '--show' in flags and state == 0 and name == 'walkways.json': print('%6.2f  %s  %s' % (z, mask[row], line[0]))
                mask[row] = line[state]
            grid['floor_mm'][row] = levels
        print('CAB_FLOOR', key, name, 'z %.2f to %.2f' % (low, high), 'cells changed: standing %d, crouching %d' % tuple(changed), flush=True)
    if '--compare' not in flags:
        grid['cab_from'] = desk
        spare = path.with_suffix('.new')
        spare.write_text(json.dumps(data, separators=(',', ':')) + '\n', encoding='utf-8')
        os.replace(spare, path)        # (never into the file: the copies of the project share it)
