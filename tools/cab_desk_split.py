"""Take named parts of a cab out of the vehicle's joined interior mesh (background Blender).

The working desk (docs/cabs/system.md) stands where the resting one is hidden, so what it
replaces has to be a node of its own: Visual_CAB_A_DESK_REST beside Visual_CAB_A_INTERIOR.
Only index lists are new (<key>_detail/desk.bin). Every vertex, split normal, UV, author
coordinate and baked light stays where it is, byte for byte; each new list names a stretch
of the same streams. The two halves together have exactly the triangles of the old mesh.

Which triangle came from which object of the author's is found as tools/blender/
port_tf3_assets.py joined them: the same objects in the same order, their polygons in order,
material by material. That is then proved: each corner of each triangle must lie on a vertex
of the object it is given to (world place of the author's .blend, within 0.02 mm).

  blender --background --factory-startup --python-exit-code 1 --python tools/cab_desk_split.py -- <key> <source.blend> [pattern ...]
Patterns are names of source objects, * for anything; without any, `replaces` of the class's
description is read (game/cab/classes.gd's file). --list prints the cab's objects and stops.
--undo puts the old index lists back. A second run starts from the undivided cab again.
Then import. -- --check <key> audits what is installed.

Vehicles whose author's objects are not at hand (the gj94 locomotives and units: one joined mesh for
both cabs and the machine room) are divided by place instead. The class's description says
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.5, 1.2, -9.6), to = Vector3(1.5, 3.9, -7.0)}
the front cab's box in the vehicle's frame; where the vehicle has two driver's eyes the rear cab is
that box turned about (not with `front_only = true`: only the front cab has a desk). Every connected piece whose middle (of its bounding box) lies inside goes to
Visual_CAB_A_DESK_REST (_B_), whole, so a box may hold a desk or the whole room. What only reaches
into the box stays, and is listed (--list lists without writing, and what is taken too):
  blender ... --python tools/cab_desk_split.py -- <key> [--list]
A body may have faces outside the glass that are turned inwards: nobody sees them from outside, but they stand before the
driver's side windows. `blinds = {mesh = "Visual_BODY_PIVOT", material = "LocoPanel", beyond = 1.565}` takes such faces of that
material, no nearer to the middle than `beyond`, along the room's length, to Visual_CAB_A_DESK_REST_BLINDS, hidden with the desk.
"""
import fnmatch
import hashlib
import json
import os
import re
import struct
import sys
from pathlib import Path

try:
    import numpy as np   # (Blender has it; `undivided` alone does without)
except ImportError:
    np = None

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'assets/models/ported'
CABS = {'wap7': ['CAB_A_INTERIOR', 'CAB_B_INTERIOR'], 'vb_dtc': ['CAB_INTERIOR'], 'wag9': ['CAB_A', 'CAB_B'], 'wag12b_a': ['CAB_INTERIOR'], 'wag12b_b': ['CAB_INTERIOR']}


def rest_of(group):
    """The resting desk's name. The WAG-9's cab is one node with its shell: CAB_A, no INTERIOR in it."""
    return group.replace('INTERIOR', 'DESK_REST') if 'INTERIOR' in group else group + '_DESK_REST'


DTYPES = {5121: '<u1', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
WIDTHS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
NEAR = 2e-5   # m


def read_glb(path):
    raw = path.read_bytes()
    size, kind = struct.unpack_from('<II', raw, 12)
    assert kind == 0x4e4f534a
    return json.loads(raw[20:20 + size])


def inside(path):
    """What follows the document in the .glb: its own buffer (a chunk with its header), or nothing."""
    raw = path.read_bytes()
    return raw[20 + struct.unpack_from('<I', raw, 12)[0]:]


def write(path, data):
    # Never into the old file: other copies of the work folder may share it (hard links).
    part = path.with_suffix(path.suffix + '.part')
    part.write_bytes(data)
    os.replace(part, path)


def write_glb(path, doc):
    encoded = json.dumps(doc, separators=(',', ':')).encode()
    encoded += b' ' * (-len(encoded) % 4)
    own = inside(path)
    write(path, struct.pack('<III', 0x46546c67, 2, 20 + len(encoded) + len(own)) + struct.pack('<II', len(encoded), 0x4e4f534a) + encoded + own)


def buffers_of(doc, key):
    return [np.memmap(ASSETS / b['uri'], dtype=np.uint8, mode='r') if 'uri' in b
            else np.frombuffer(inside(ASSETS / (key + '.glb')), dtype=np.uint8, offset=8) for b in doc['buffers']]


def accessor(doc, buffers, index):
    a = doc['accessors'][index]
    v = doc['bufferViews'][a['bufferView']]
    dtype = np.dtype(DTYPES[a['componentType']])
    width = WIDTHS[a['type']]
    start = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    assert v.get('byteStride', dtype.itemsize * width) == dtype.itemsize * width
    return np.frombuffer(buffers[v['buffer']], dtype=dtype, count=a['count'] * width, offset=start).reshape(a['count'], width)


def undivided(doc):
    """The document as it was before any split (a copy)."""
    doc = json.loads(json.dumps(doc))
    was = doc.get('extras', {}).pop('cab_desk', None)
    if was is None:
        return doc
    for name, primitives in was['interiors'].items():
        node = next(n for n in doc['nodes'] if n.get('name') == name)
        doc['meshes'][node['mesh']]['primitives'] = primitives
    kept = was['counts']['nodes']
    for node in doc['nodes'][:kept]:
        if 'children' in node:
            node['children'] = [c for c in node['children'] if c < kept]
    for kind, count in was['counts'].items():
        del doc[kind][count:]
    return doc


def node_named(doc, name):
    return next(i for i, n in enumerate(doc['nodes']) if n.get('name') == name)


def world_of(doc, index):
    def matrix(node):
        x, y, z, w = node.get('rotation', [0, 0, 0, 1])
        out = np.eye(4)
        out[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                       [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                       [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
        out[:3, :3] = out[:3, :3] @ np.diag(node.get('scale', [1, 1, 1]))
        out[:3, 3] = node.get('translation', [0, 0, 0])
        return out
    parents = {c: i for i, n in enumerate(doc['nodes']) for c in n.get('children', [])}
    total = np.eye(4)
    while index is not None:
        total = matrix(doc['nodes'][index]) @ total
        index = parents.get(index)
    return total


# ---- the author's objects (in Blender) ----
def source_parts(key, blend, groups):
    """group -> [(object name, {material: triangles}, vertices in the vehicle's frame)] in the order they were joined."""
    import bpy
    import math
    from mathutils import Matrix
    sys.path.insert(0, str(ROOT / 'tools/blender'))
    import passage_clearance
    to_vehicle = Matrix.Rotation(-math.pi / 2, 4, 'X') @ Matrix.Rotation(math.pi / 2, 4, 'Z')
    bpy.ops.wm.open_mainfile(filepath=str(blend), load_ui=False, use_scripts=False)
    root = next(o for o in bpy.data.objects if o.type == 'EMPTY' and not o.parent and 'ROOT' in o.name.upper())
    objects = [root, *root.children_recursive]
    graph = bpy.context.evaluated_depsgraph_get()
    out = {g: [] for g in groups}
    for ob in objects:
        if ob.type not in {'MESH', 'FONT', 'CURVE'} or ob.hide_render or any(c.hide_render for c in ob.users_collection):
            continue
        parent = ob.parent
        while parent and parent.type != 'EMPTY':
            parent = parent.parent
        group = parent.name if parent else ''
        if key.startswith('vb_') and ob.parent and ob.parent.name == 'BODY' and ob.name.startswith('VB02_CAB_'):
            group = 'CAB_INTERIOR'   # (as the converter regrouped them)
        if group not in out:
            continue
        evaluated = ob.evaluated_get(graph)
        mesh = evaluated.to_mesh(preserve_all_data_layers=True, depsgraph=graph)
        if mesh and len(mesh.vertices):
            counts = {}
            for polygon in mesh.polygons:
                material = mesh.materials[polygon.material_index] if polygon.material_index < len(mesh.materials) else None
                name = key + '_' + material.name if material else None
                counts[name] = counts.get(name, 0) + len(polygon.vertices) - 2
            places = np.array([to_vehicle @ passage_clearance.position(key, ob.name, ob.matrix_world @ v.co) for v in mesh.vertices], dtype=np.float64)
            out[group].append((ob.name, counts, places))
        evaluated.to_mesh_clear()
    return out


def furthest(points, places):
    """The greatest distance of any point from the nearest of `places`."""
    from mathutils.kdtree import KDTree
    tree = KDTree(len(places))
    for i, p in enumerate(places):
        tree.insert(p, i)
    tree.balance()
    return max(tree.find(p)[2] for p in points)


# ---- the split ----
class Lists:
    def __init__(self, doc, uri):
        self.doc, self.data, self.slot = doc, bytearray(), len(doc['buffers'])
        doc['buffers'].append({'uri': uri, 'byteLength': 0})

    def indices(self, values, top):
        kind, code = ('<u2', 5123) if top < 65535 else ('<u4', 5125)
        raw = values.astype(kind).tobytes()
        self.data.extend(b'\0' * (-len(self.data) % 4))
        self.doc['bufferViews'].append({'buffer': self.slot, 'byteOffset': len(self.data), 'byteLength': len(raw), 'target': 34963})
        self.data.extend(raw)
        self.doc['accessors'].append({'bufferView': len(self.doc['bufferViews']) - 1, 'componentType': code, 'count': int(values.size), 'type': 'SCALAR'})
        self.doc['buffers'][self.slot]['byteLength'] = len(self.data)
        return len(self.doc['accessors']) - 1


def part_of(doc, buffers, lists, primitive, triangles):
    """The primitive with these triangles only: the stretch of the vertex streams they use, and a new list."""
    low, high = int(triangles.min()), int(triangles.max())
    out = dict(primitive, attributes={})
    for name, index in primitive['attributes'].items():
        old = doc['accessors'][index]
        size = np.dtype(DTYPES[old['componentType']]).itemsize * WIDTHS[old['type']]
        new = dict(old, byteOffset=old.get('byteOffset', 0) + low * size, count=high - low + 1)
        if name == 'POSITION':
            stretch = accessor(doc, buffers, index)[low:high + 1]
            new['min'], new['max'] = [float(v) for v in stretch.min(0)], [float(v) for v in stretch.max(0)]
        doc['accessors'].append(new)
        out['attributes'][name] = len(doc['accessors']) - 1
    out['indices'] = lists.indices(triangles.ravel() - low, high - low)
    return out


def split(key, blend, patterns, listing=False):
    path = ASSETS / (key + '.glb')
    doc = undivided(read_glb(path))
    buffers = buffers_of(doc, key)
    parts = source_parts(key, blend, CABS[key])
    if listing:
        for group in CABS[key]:
            for name, counts, places in parts[group]:
                print('PART', group, name, sum(counts.values()), 'at', np.round((places.min(0) + places.max(0)) / 2, 2).tolist())
        return
    record = {'version': 1, 'replaces': patterns, 'counts': {k: len(doc[k]) for k in ('nodes', 'meshes', 'accessors', 'bufferViews', 'buffers')}, 'interiors': {}, 'triangles': {}}
    lists = Lists(doc, key + '_detail/desk.bin')
    used = set()
    for group in CABS[key]:
        members = parts[group]
        chosen = [any(fnmatch.fnmatchcase(name, p) for p in patterns) for name, _, _ in members]
        used |= {p for p in patterns for name, _, _ in members if fnmatch.fnmatchcase(name, p)}
        index = node_named(doc, 'Visual_' + group)
        mesh = doc['meshes'][doc['nodes'][index]['mesh']]
        matrix = world_of(doc, index)
        record['interiors']['Visual_' + group] = mesh['primitives']
        stay, rest, worst = [], [], 0.0
        seen = {name: 0 for name, _, _ in members}
        for primitive in mesh['primitives']:
            role = doc['materials'][primitive['material']]['name']
            triangles = accessor(doc, buffers, primitive['indices']).reshape(-1, 3).astype(np.int64)
            position = accessor(doc, buffers, primitive['attributes']['POSITION']).astype(np.float64)
            position = position @ matrix[:3, :3].T + matrix[:3, 3]
            take = np.zeros(len(triangles), dtype=bool)
            at = 0
            for (name, counts, places), wanted in zip(members, chosen):
                n = counts.get(role, 0)
                if not n:
                    continue
                own = np.unique(triangles[at:at + n])
                off = furthest(position[own], places)
                assert off < NEAR, '%s: a triangle of %s lies %.5f m from every vertex of it' % (role, name, off)
                worst = max(worst, off)
                take[at:at + n] = wanted
                seen[name] += n
                at += n
            assert at == len(triangles), '%s: %d triangles, the source objects have %d' % (role, len(triangles), at)
            if take.any():
                rest.append(primitive if take.all() else part_of(doc, buffers, lists, primitive, triangles[take]))
            if not take.all():
                stay.append(primitive if not take.any() else part_of(doc, buffers, lists, primitive, triangles[~take]))
        assert rest and stay, group + ': nothing to divide'
        taken = sum(seen[name] for (name, _, _), wanted in zip(members, chosen) if wanted)
        assert all(seen[name] == sum(counts.values()) for name, counts, _ in members)
        mesh['primitives'] = stay
        doc['meshes'].append({'name': key + '_' + rest_of(group), 'primitives': rest})
        node = {k: v for k, v in doc['nodes'][index].items() if k != 'children'}
        doc['nodes'].append(dict(node, name='Visual_' + rest_of(group), mesh=len(doc['meshes']) - 1))
        parent = next(n for n in doc['nodes'] if index in n.get('children', []))
        parent['children'].append(len(doc['nodes']) - 1)
        record.setdefault('rests', {})['Visual_' + group] = [doc['nodes'][-1]['name']]
        record['triangles'][group] = [sum(seen.values()) - taken, taken]
        print('SPLIT', key, group, '%d objects taken of %d, %d triangles stay, %d taken, worst corner %.7f m' % (sum(chosen), len(members), sum(seen.values()) - taken, taken, worst), flush=True)
    for pattern in patterns:
        assert pattern in used, 'No object is named ' + pattern
    install(key, doc, record, lists)


def install(key, doc, record, lists):
    doc.setdefault('extras', {})['cab_desk'] = record
    (ASSETS / (key + '_detail')).mkdir(exist_ok=True)
    write(ASSETS / (key + '_detail/desk.bin'), bytes(lists.data))
    write_glb(ASSETS / (key + '.glb'), doc)
    catalogue(key)
    check(key)


# ---- by place ----
def pieces(position, triangles):
    """The number of the connected piece each triangle belongs to (corners at one place count as joined)."""
    _, spot = np.unique(np.round(position, 5), axis=0, return_inverse=True)
    corners = spot.reshape(-1)[triangles]
    label = np.arange(corners.max() + 1)
    while True:
        least = label[corners].min(1)
        new = label.copy()
        for c in range(3):
            np.minimum.at(new, corners[:, c], least)
        new = new[new]
        if np.array_equal(new, label):
            return label[corners[:, 0]]
        label = new


def split_room(key, room, listing=False):
    path = ASSETS / (key + '.glb')
    doc = undivided(read_glb(path))
    buffers = buffers_of(doc, key)
    name, low, high = room
    index = node_named(doc, name)
    mesh, matrix = doc['meshes'][doc['nodes'][index]['mesh']], world_of(doc, index)
    low, high = np.minimum(low, high), np.maximum(low, high)
    boxes = {'A': (low, high)}
    if len(json.loads((ASSETS / 'manifest.json').read_text())[key]['eyes']) > 1 and not re.search(r'\bfront_only\s*=\s*true', script_of(key)):
        turn = np.array([-1, 1, -1])
        boxes['B'] = (np.minimum(low * turn, high * turn), np.maximum(low * turn, high * turn))
    record = {'version': 1, 'room': [name, low.tolist(), high.tolist()], 'counts': {k: len(doc[k]) for k in ('nodes', 'meshes', 'accessors', 'bufferViews', 'buffers')},
              'interiors': {name: mesh['primitives']}, 'triangles': {}, 'rests': {name: []}}
    lists = Lists(doc, key + '_detail/desk.bin')
    stay, rests, total = [], {b: [] for b in boxes}, 0
    for primitive in mesh['primitives']:
        role = doc['materials'][primitive['material']]['name']
        triangles = accessor(doc, buffers, primitive['indices']).reshape(-1, 3).astype(np.int64)
        position = accessor(doc, buffers, primitive['attributes']['POSITION']).astype(np.float64)
        position = position @ matrix[:3, :3].T + matrix[:3, 3]
        total += len(triangles)
        piece = pieces(position, triangles)
        order = np.argsort(piece, kind='stable')
        starts = np.flatnonzero(np.r_[True, np.diff(piece[order]) != 0])
        corner = position[triangles]
        least = np.minimum.reduceat(corner.min(1)[order], starts)
        most = np.maximum.reduceat(corner.max(1)[order], starts)
        number = np.empty(len(triangles), dtype=np.int64)
        number[order] = np.repeat(np.arange(len(starts)), np.diff(np.r_[starts, len(triangles)]))
        left = np.ones(len(triangles), dtype=bool)
        for end, (a, b) in boxes.items():
            middle = (least + most) / 2
            within = ((middle >= a) & (middle <= b)).all(1)
            across = ((most > a) & (least < b)).all(1) & ~within
            for i in np.flatnonzero(across | (within if listing else False)):
                print('TAKEN' if within[i] else 'STAYS', end, role, int((number == i).sum()), 'triangles', np.round(least[i], 2).tolist(), 'to', np.round(most[i], 2).tolist())
            take = within[number]
            left &= ~take
            if take.any():
                rests[end].append(primitive if take.all() else part_of(doc, buffers, lists, primitive, triangles[take]))
                record['triangles'][end] = record['triangles'].get(end, 0) + int(take.sum())
        if left.any():
            stay.append(primitive if left.all() else part_of(doc, buffers, lists, primitive, triangles[left]))
    print('SPLIT', key, name, 'taken', record['triangles'], 'of', total, 'triangles', flush=True)
    if listing:
        return
    assert stay and all(rests.values()), 'Nothing to divide'
    mesh['primitives'] = stay
    parent = next(n for n in doc['nodes'] if index in n.get('children', []))
    for end, primitives in rests.items():
        label = 'Visual_CAB_%s_DESK_REST' % end
        doc['meshes'].append({'name': key + label[6:], 'primitives': primitives})
        node = {k: v for k, v in doc['nodes'][index].items() if k != 'children'}
        doc['nodes'].append(dict(node, name=label, mesh=len(doc['meshes']) - 1))
        parent['children'].append(len(doc['nodes']) - 1)
        record['rests'][name].append(label)
    blinds = blinds_of(key)
    if blinds:
        split_blinds(key, doc, buffers, lists, record, blinds, low, high)
    install(key, doc, record, lists)


def split_blinds(key, doc, buffers, lists, record, blinds, low, high):
    name, material, beyond = blinds
    index = node_named(doc, name)
    mesh, matrix = doc['meshes'][doc['nodes'][index]['mesh']], world_of(doc, index)
    record['interiors'][name] = mesh['primitives']
    stay, rest, taken = [], [], 0
    for primitive in mesh['primitives']:
        if not doc['materials'][primitive['material']]['name'].endswith(material):
            stay.append(primitive)
            continue
        triangles = accessor(doc, buffers, primitive['indices']).reshape(-1, 3).astype(np.int64)
        position = accessor(doc, buffers, primitive['attributes']['POSITION']).astype(np.float64)
        corner = (position @ matrix[:3, :3].T + matrix[:3, 3])[triangles]
        normal = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
        across, along = corner[:, :, 0], corner[:, :, 2]
        length = np.maximum(np.linalg.norm(normal, axis=1), 1e-12)
        take = (np.abs(across).min(1) >= beyond) & (normal[:, 0] * across.mean(1) < -.9 * length * np.abs(across.mean(1)))
        take &= (along.min(1) < high[2]) & (along.max(1) > low[2])
        taken += int(take.sum())
        if take.any():
            rest.append(primitive if take.all() else part_of(doc, buffers, lists, primitive, triangles[take]))
        if not take.all():
            stay.append(part_of(doc, buffers, lists, primitive, triangles[~take]) if take.any() else primitive)
    assert taken and stay, 'No blinds'
    mesh['primitives'] = stay
    label = 'Visual_CAB_A_DESK_REST_BLINDS'
    doc['meshes'].append({'name': key + label[6:], 'primitives': rest})
    doc['nodes'].append(dict({k: v for k, v in doc['nodes'][index].items() if k != 'children'}, name=label, mesh=len(doc['meshes']) - 1))
    next(n for n in doc['nodes'] if index in n.get('children', []))['children'].append(len(doc['nodes']) - 1)
    record['rests'][name] = [label]
    print('BLINDS', key, taken, 'triangles', flush=True)


def undo(key):
    path = ASSETS / (key + '.glb')
    write_glb(path, undivided(read_glb(path)))
    (ASSETS / (key + '_detail/desk.bin')).unlink(missing_ok=True)
    catalogue(key)
    print('UNDONE', key)


def catalogue(key):
    path = ASSETS / 'manifest.json'
    listing = json.loads(path.read_text())
    spec = listing[key]
    spec['output_sha256'] = hashlib.sha256((ASSETS / (key + '.glb')).read_bytes()).hexdigest()
    uri = key + '_detail/desk.bin'
    had = 'dependencies' in spec
    spec['dependencies'] = [d for d in spec.get('dependencies', []) if d['uri'] != uri]
    spec.pop('cab_desk', None)
    record = read_glb(ASSETS / (key + '.glb')).get('extras', {}).get('cab_desk')
    if record:
        raw = (ASSETS / uri).read_bytes()
        spec['dependencies'].append({'uri': uri, 'byteLength': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()})
        spec['cab_desk'] = {'version': 1, 'triangles': record['triangles']}
    elif had and not spec['dependencies']:
        del spec['dependencies']
    write(path, (json.dumps(listing, indent=2) + '\n').encode())


def corners(doc, buffers, primitives):
    """material -> its triangles, each as three places in the vertex stream (sorted rows)."""
    out = {}
    for primitive in primitives:
        views = {n: doc['accessors'][a] for n, a in primitive['attributes'].items()}
        first = {}
        for name, a in views.items():
            size = np.dtype(DTYPES[a['componentType']]).itemsize * WIDTHS[a['type']]
            assert a.get('byteOffset', 0) % size == 0
            first[name] = a.get('byteOffset', 0) // size
        assert len(set(first.values())) == 1, 'The streams of a vertex do not start together'
        triangles = accessor(doc, buffers, primitive['indices']).reshape(-1, 3).astype(np.int64)
        assert triangles.max() < min(a['count'] for a in views.values())
        streams = tuple(sorted((n, a['bufferView']) for n, a in views.items()))
        out.setdefault((primitive['material'], streams), []).append(triangles + first['POSITION'])
    return {k: np.array(sorted(map(tuple, np.concatenate(v)))) for k, v in out.items()}


def check(key):
    """The installed split against the undivided cab: nothing but index lists differs, no triangle lost or twice."""
    doc = read_glb(ASSETS / (key + '.glb'))
    record = doc['extras']['cab_desk']
    before = undivided(doc)
    old, new = buffers_of(before, key), buffers_of(doc, key)
    assert doc['buffers'][:-1] == before['buffers'] and doc['buffers'][-1]['uri'].endswith('/desk.bin')
    assert doc['accessors'][:len(before['accessors'])] == before['accessors'] and doc['bufferViews'][:len(before['bufferViews'])] == before['bufferViews']
    for name in record['interiors']:
        whole = before['meshes'][before['nodes'][node_named(before, name)]['mesh']]['primitives']
        halves = [doc['meshes'][doc['nodes'][node_named(doc, n)]['mesh']]['primitives'] for n in (name, *record.get('rests', {}).get(name, [name.replace('INTERIOR', 'DESK_REST')]))]
        a, b = corners(before, old, whole), corners(doc, new, sum(halves, []))
        assert a.keys() == b.keys() and all(np.array_equal(a[k], b[k]) for k in a), name
        reach = [sum(doc['accessors'][p['attributes']['POSITION']]['count'] for p in h) for h in halves]
        print('CHECKED', key, name, sum(map(len, a.values())), 'triangles, the same; vertices sent %s of %d' % (' + '.join(map(str, reach)), sum(before['accessors'][p['attributes']['POSITION']]['count'] for p in whole)))
    listing = json.loads((ASSETS / 'manifest.json').read_text())[key]
    assert listing['output_sha256'] == hashlib.sha256((ASSETS / (key + '.glb')).read_bytes()).hexdigest()
    for d in listing['dependencies']:
        assert hashlib.sha256((ASSETS / d['uri']).read_bytes()).hexdigest() == d['sha256'], d['uri']
    print('CHECKED', key, 'every stream has the bytes the catalogue names')


def script_of(key):
    found = re.search(r'^\s*%s\s*=\s*"res://([^"]+)"' % key, (ROOT / 'game/cab/classes.gd').read_text(encoding='utf-8'), re.M)
    assert found, key + ' has no line in game/cab/classes.gd'
    return re.sub(r'#[^\n]*', '', (ROOT / found.group(1)).read_text(encoding='utf-8'))


def room_of(key):
    """`room` of the class's description: (mesh node, least corner, greatest corner)."""
    vector = r'Vector3\(([^)]*)\)'
    found = re.search(r'\broom\s*=\s*\{\s*mesh\s*=\s*"([^"]+)"\s*,\s*from\s*=\s*' + vector + r'\s*,\s*to\s*=\s*' + vector, script_of(key))
    assert found, 'No `room = {mesh = "...", from = Vector3(...), to = Vector3(...)}` for ' + key
    return found.group(1), *(np.array([float(v) for v in found.group(i).split(',')]) for i in (2, 3))


def blinds_of(key):
    """`blinds` of the class's description, or None: (mesh node, material, distance from the middle)."""
    found = re.search(r'\bblinds\s*=\s*\{\s*mesh\s*=\s*"([^"]+)"\s*,\s*material\s*=\s*"([^"]+)"\s*,\s*beyond\s*=\s*([\d.]+)', script_of(key))
    return (found.group(1), found.group(2), float(found.group(3))) if found else None


def described(key):
    text = script_of(key)
    found = re.search(r'replaces\s*=\s*\[(.*?)\]', text, re.S)
    assert found, 'No `replaces` for ' + key
    return re.findall(r'"([^"]+)"', found.group(1))


if __name__ == '__main__':
    arguments = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    if arguments[0] == '--check':
        for name in arguments[1:]:
            check(name)
    elif arguments[0] == '--undo':
        for name in arguments[1:]:
            undo(name)
    else:
        listing = '--list' in arguments
        arguments = [a for a in arguments if a != '--list']
        if arguments[0] not in CABS:
            split_room(arguments[0], room_of(arguments[0]), listing)
        else:
            split(arguments[0], arguments[1], arguments[2:] or ([] if listing else described(arguments[0])), listing)
