"""Port the user's Amrit Bharat 2.0 rake (gj94/Amrit-Bharat) into the imported fleet.

Background Blender only. The pinned source file is opened with scripts disabled
and never saved over. Each vehicle is copied into the fleet converter's frame
(front +X, rail top Z = 0) as `.local/ab2-normalized/<id>.blend`, with the
pivot empties the fleet adapter expects:

  <ID>_ROOT > BODY_PIVOT > shell, exterior, decals, glass, doors
                         > PASSENGER_INTERIOR / CAB_MACHINERY_INTERIOR
                         > PANTO_<F|R>_LOWER_PIVOT > _ELBOW_PIVOT > _HEAD_LEVEL_PIVOT
            > BOGIE_FRONT_PIVOT / BOGIE_REAR_PIVOT > frame, AXLE_* pivots
            > COUPLING_FRONT / COUPLING_REAR, CAB_EYE_CAMERA_REFERENCE_*, PAX_* seats

The walk-only collision mesh is dropped (no runtime physics bodies). No
geometry is simplified; the adapter culls interiors beyond 100 m and Godot
generates distance LODs. Then `port_tf3_assets.convert` writes the GLB and the
manifest entry, and this script adds pantograph kinematics, the aisle and
coupling offsets.

  blender --background --factory-startup --python tools/blender/port_amrit_bharat.py [-- ab2_sl ...]
"""
import bpy
import hashlib
import json
import math
import sys
from pathlib import Path
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import port_tf3_assets as fleet

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / '.local/amrit-bharat-source'
NORMALIZED = ROOT / '.local/ab2-normalized'
PIN = json.loads((ROOT / 'tools/ab2_sources.json').read_text())
# Source front is +Y; the fleet converter expects front +X.
TURN = Matrix.Rotation(-math.pi / 2, 4, 'Z')
CONTACT = 5.6          # contact wire above rail top, as game/ported_train_view.gd
ZF = 1.32              # coach floor (scripts/coach.py)
PITCH, Y0 = 1.74, -8.7  # coach bay pitch and first bay boundary
WI = 1.57              # inner half-width


def blob_sha(raw):
    return hashlib.sha1(f'blob {len(raw)}\0'.encode() + raw).hexdigest()


def empty(name, world, parent=None):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.empty_display_size = .2
    if parent:
        ob.parent = parent
    ob.matrix_world = world
    return ob


def reparent(ob, parent):
    world = ob.matrix_world.copy()
    ob.parent = parent
    ob.matrix_world = world


def seat(name, x, y, facing, parent):
    """Seat marker in source coordinates; local +X points the way the passenger faces."""
    rot = Matrix.Rotation(math.pi / 2 if facing > 0 else -math.pi / 2, 4, 'Z')
    return empty(name, Matrix.Translation((x, y, ZF + .05)) @ rot, parent)


def coach_seats(kind, parent):
    """PAX_ markers from the source bay layout (scripts/coach.py)."""
    bays = []
    if kind in ('SL', 'GS'):
        bays = [(Y0 + i * PITCH, Y0 + (i + 1) * PITCH) for i in range(10)]
    elif kind == 'SLRD':
        bays = [(6.5, 8.4)]
    n = 0
    for y0, y1 in bays:
        yc = (y0 + y1) / 2
        # Main bay: two facing berths/benches, three places each, against the
        # partitions on the -X side of the aisle; the aisle is x 0.38..0.98.
        for ym, face in ((y0 + .33, 1), (y1 - .33, -1)):
            for x in (-1.22, -.66, -.10):
                seat(f'PAX_{n:03d}', x, ym, face, parent); n += 1
        # Side berth / side seats beyond the aisle, one place each way.
        for ym, face in (((y0 + yc) / 2, 1), ((yc + y1) / 2, -1)):
            seat(f'PAX_{n:03d}', 1.30, ym, face, parent); n += 1
    return n


def pantograph(prefix, front):
    """Two-link inverse kinematics for the raised (wire) and lowered poses.

    Source pivots sit on the hinges, modelled raised. Rotations are about the
    car's X axis (Godot frame: y up, z = -source y). Returns per-node local
    rotation.x for [lower arm, upper arm, head] in each pose.
    """
    def g(v):
        # Converter frame (front +X) to Godot: (x, y, z) -> (-y, z, -x).
        return Vector((0.0, v.z, -v.x))
    low = bpy.data.objects[prefix + 'LowerArm']
    up = bpy.data.objects[prefix + 'UpperArm']
    head = bpy.data.objects[prefix + 'Head']
    hinge, elbow, pivot = (g(o.matrix_world.translation) for o in (low, up, head))
    top = max((head.matrix_world @ v.co).z for v in head.data.vertices)
    head_offset = top - head.matrix_world.translation.z
    l1 = (elbow - hinge).length
    l2 = (pivot - elbow).length

    def ang(v):
        return math.atan2(v.z, v.y)

    rest_lower = ang(elbow - hinge)
    rest_upper = ang(pivot - elbow)
    # The elbow is on the side it was modelled on, relative to hinge->head.
    side = 1 if (elbow - hinge).cross(pivot - hinge).x > 0 else -1

    def solve(height):
        target = Vector((0.0, height, pivot.z))
        d_vec = target - hinge
        d = min(max(d_vec.length, abs(l1 - l2) + .005), l1 + l2 - .005)
        base = ang(d_vec)
        inner = math.acos((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d))
        lower = base - side * inner
        e = hinge + Vector((0.0, math.cos(lower), math.sin(lower))) * l1
        upper = ang(target - e)
        r_lower = lower - rest_lower
        r_upper = (upper - rest_upper) - r_lower
        return [round(r_lower, 6), round(r_upper, 6), round(-(r_lower + r_upper), 6)]

    raised = solve(CONTACT - head_offset)
    # Housed: both arms folded nearly flat, lower arm towards its elbow end.
    fwd = 1 if elbow.z > hinge.z else -1
    e = math.radians(4)
    low_l = ang(Vector((0.0, math.sin(e), fwd * math.cos(e))))
    low_u = ang(Vector((0.0, math.sin(e), -fwd * math.cos(e))))
    r_lower = low_l - rest_lower
    r_upper = (low_u - rest_upper) - r_lower
    lowered = [round(r_lower, 6), round(r_upper, 6), round(-(r_lower + r_upper), 6)]
    return dict(nodes=[f'PANTO_{"F" if front else "R"}_{s}' for s in ('LOWER_PIVOT', 'ELBOW_PIVOT', 'HEAD_LEVEL_PIVOT')],
                rear=not front, rotations=[raised, lowered], base=round(hinge.y, 4), arms=round(l1 + l2, 4),
                lower_angle=0.0, sign=1, head_top_modelled=round(top, 4))


# The user found the source weathering too heavy (2026-11-30): the loco's dirt
# overlay keeps DIRT of its opacity, the blotchy paint maps PAINT of their
# contrast around their mean, and panel waviness WAVINESS of its strength. Applied to the packed images before export.
DIRT = .35
PAINT = .5
WAVINESS = .3  # sheet-metal normal map strength; full strength read as blotchy grime


def tone_down_weathering():
    for image in bpy.data.images:
        if image.name in ('AB_tex_dirt_band', 'AB_tex_dirt_streak'):
            px = list(image.pixels)
            for i in range(3, len(px), 4):
                px[i] *= DIRT
        elif image.name in ('AB_tex_paint', 'AB_tex_paint_loco'):
            px = list(image.pixels)
            for c in range(3):
                mean = sum(px[c::4]) / (len(px) // 4)
                for i in range(c, len(px), 4):
                    px[i] = mean + (px[i] - mean) * PAINT
        else:
            continue
        image.pixels[:] = px
        image.update()
        image.pack()
    for material in bpy.data.materials:
        for node in (material.node_tree.nodes if material.node_tree else []):
            if node.type == 'NORMAL_MAP':
                node.inputs['Strength'].default_value *= WAVINESS


def normalize(entry):
    key, name = entry['id'], entry['object']
    path = SOURCE / PIN['source']
    raw = path.read_bytes()
    assert blob_sha(raw) == PIN['files'][0]['sha'], 'Source does not match tools/ab2_sources.json'
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    tone_down_weathering()
    src = bpy.data.objects[name]
    tree = [src, *src.children_recursive]
    for ob in list(bpy.data.objects):
        if ob not in tree:
            bpy.data.objects.remove(ob, do_unlink=True)
    to_new = TURN @ Matrix.Translation(-src.matrix_world.translation)
    worlds = {ob: to_new @ ob.matrix_world for ob in tree}
    for ob in tree:
        ob.parent = None
    # The adapter drives pivots by replacing their transforms, as in the TF3
    # masters, so every object keeps an axis-aligned (translation-only) frame:
    # bake each world rotation into its own single-user mesh data.
    for ob in tree:
        world = worlds[ob]
        if ob.type == 'MESH':
            if ob.data.users > 1:
                ob.data = ob.data.copy()
            ob.data.transform(world.to_3x3().normalized().to_4x4())
        ob.matrix_world = Matrix.Translation(world.translation)
    bpy.context.view_layer.update()
    P = name + '_'
    root = empty(key.upper() + '_ROOT', Matrix.Identity(4))
    body = empty('BODY_PIVOT', Matrix.Identity(4), root)
    loco = key == 'ab2_wap5'
    interior = empty('CAB_MACHINERY_INTERIOR' if loco else 'PASSENGER_INTERIOR', Matrix.Identity(4), body)
    extra = {}
    if loco:
        extra['pantographs'] = [pantograph(P + 'PantoF_', True), pantograph(P + 'PantoR_', False)]
    removed = set()
    for ob in tree:
        if ob == src:
            continue
        n = ob.name.removeprefix(P)
        if n.endswith('-colonly'):
            removed.add(n)
            bpy.data.objects.remove(ob, do_unlink=True)
        elif n == 'Interior':
            reparent(ob, interior)
        elif n in ('BogieF', 'BogieR'):
            ob.name = 'BOGIE_FRONT_PIVOT' if n == 'BogieF' else 'BOGIE_REAR_PIVOT'
            reparent(ob, root)
    for end in ('F', 'R'):
        bogie = bpy.data.objects['BOGIE_FRONT_PIVOT' if end == 'F' else 'BOGIE_REAR_PIVOT']
        side = 'FRONT' if end == 'F' else 'REAR'
        reparent(bpy.data.objects[f'{P}Bogie{end}_Frame'], bogie)
        for i in (1, 2):
            wheels = bpy.data.objects[f'{P}Bogie{end}_Wheelset{i}']
            pivot = empty(f'AXLE_{side}_{"AB"[i - 1]}_PIVOT', Matrix.Translation(wheels.matrix_world.translation), bogie)
            reparent(wheels, pivot)
    if loco:
        for end in ('F', 'R'):
            parts = [bpy.data.objects[f'{P}Panto{end}_{s}'] for s in ('Base', 'LowerArm', 'UpperArm', 'Head')]
            parent = body
            reparent(parts[0], body)
            for part, label in zip(parts[1:], ('LOWER_PIVOT', 'ELBOW_PIVOT', 'HEAD_LEVEL_PIVOT')):
                pivot = empty(f'PANTO_{end}_{label}', Matrix.Translation(part.matrix_world.translation), parent)
                reparent(part, pivot)
                parent = pivot
    live = [o for o in bpy.data.objects if o.parent is None and o not in (root, src)]
    for ob in live:
        reparent(ob, body)
    # Coupling faces: the source's extreme vertices near coupler height.
    xs = []
    for ob in [o for o in root.children_recursive if o.type == 'MESH']:
        for v in ob.data.vertices:
            w = ob.matrix_world @ v.co
            if abs(w.y) < .25 and .85 < w.z < 1.25:
                xs.append(w.x)
    front, rear = max(xs), min(xs)
    empty('COUPLING_FRONT', Matrix.Translation((front, 0, 1.05)), root)
    empty('COUPLING_REAR', Matrix.Translation((rear, 0, 1.05)), root)
    extra['coupling'] = dict(front=round(front, 4), rear=round(rear, 4))
    if loco:
        # Driver's seat on the left of each cab (scripts/loco.py cab seats).
        empty('CAB_EYE_CAMERA_REFERENCE_FRONT', Matrix.Translation((7.55, .62, 3.2)), root)
        empty('CAB_EYE_CAMERA_REFERENCE_REAR', Matrix.Translation((-7.0, -.70, 3.2)), root)
    else:
        kind = name.removeprefix('AB2_')
        # Source X/Y seats rotate with everything else: build them in source
        # coordinates, then turn them into the converter frame.
        holder = empty('SEATS_SOURCE', Matrix.Identity(4))
        count = coach_seats(kind, holder)
        for ob in list(holder.children):
            world = TURN @ ob.matrix_world
            ob.parent = root
            ob.matrix_world = world
        bpy.data.objects.remove(holder, do_unlink=True)
        extra['seats'] = count
        extra['aisle'] = .68
    bpy.data.objects.remove(src, do_unlink=True)
    bpy.context.view_layer.update()
    NORMALIZED.mkdir(parents=True, exist_ok=True)
    out = NORMALIZED / f'{key}.blend'
    bpy.ops.wm.save_as_mainfile(filepath=str(out), compress=False, copy=True)
    return out, extra


def main():
    selected = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    report_path = fleet.OUT / 'manifest.json'
    report = json.loads(report_path.read_text())
    for entry in PIN['models']:
        if selected and entry['id'] not in selected:
            continue
        out, extra = normalize(entry)
        raw = out.read_bytes()
        local_pin = dict(revision=PIN['revision'], files=[dict(path=out.name, sha=blob_sha(raw))])
        result = fleet.convert(dict(id=entry['id'], path=out.name), NORMALIZED, local_pin, False)
        source = (SOURCE / PIN['source']).read_bytes()
        result.update(source=PIN['repository'] + '/' + PIN['source'], source_sha256=hashlib.sha256(source).hexdigest(),
                      source_revision=PIN['revision'], family='ab2')
        result.update({k: v for k, v in extra.items() if k != 'pantographs'})
        if 'pantographs' in extra:
            result['pantographs'] = extra['pantographs']
        report[entry['id']] = result
        report_path.write_text(json.dumps(report, indent=2) + '\n')
        print('AB2', entry['id'], 'triangles', result['triangles'], 'pitch', result['pitch'], 'coupling', extra['coupling'], flush=True)


if __name__ == '__main__':
    main()
