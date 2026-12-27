"""Turn the Vande Bharat's inside-out side boxes right side out (background Blender).

The source models the bodysides as closed boxes, 10 cm thick, whose faces all look
inwards. A double-sided material still draws them, but the visibility bake
(bake_train_occlusion.py) cast its rays along those normals, into the box: the
white side came out as if no sky reached it, dark grey beside its own roof.

A box is turned only when there is no doubt: a closed shell (every edge used once
each way) that encloses a negative volume, in the outside paint of the body. Its
triangles are reversed, its normals negated, and its vertices baked again with the
same rays as the rest of the vehicle. The geometry files stay as they were: the
corrected streams go into <key>_detail/facing.bin.

A side sheet's corners lie behind window rubbers, door frames and the waist line,
where they see nothing, and a panel of two triangles spreads that dark all over the
open sheet between. So a corner here takes the light of the bare sheet just beside
it, the part that is seen. The white door leaves, outward all along but smeared the
same way, get this too. Every other vertex, triangle, position, UV and baked value
is untouched.

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/turn_inside_out_sides.py -- vb_mc vb_dtc ...
Then import (docs/train-fidelity.md). tools/check_side_facing.py audits the result.
"""
import hashlib
import json
import math
import struct
import sys
import time
from pathlib import Path

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bake_train_occlusion import ASSETS, accessor, placements, read_model  # noqa: E402

PAINT = ('_VB02_white', '_VB02_blue', '_VB02_alloy')  # bodyside, waist line, sole bar
LEAST_AREA = .3   # m2, a whole box
SIDE = 1.3        # m from the middle: the bodyside, not underframe boxes
BESIDE = (.04, .08, .15, .25, .4)  # m from a corner, where its sheet is looked at
COVER = .12       # m, a trim in front of the sheet


def components(n, a, b):
    label = np.arange(n)
    while True:
        before = label.copy()
        low = np.minimum(label[a], label[b])
        for at in (before[a], before[b], a, b):
            np.minimum.at(label, at, low)
        while True:
            short = label[label]
            if (short == label).all():
                break
            label = short
        if (before == label).all():
            break
    names, index = np.unique(label, return_inverse=True)
    return len(names), index.ravel()


def inside_out(position, triangles):
    """Per triangle, whether it belongs to a closed side box turned inside out."""
    points, weld = np.unique(np.rint(position / 1e-4).astype(np.int64), axis=0, return_inverse=True)
    points = points * 1e-4
    welded = weld.ravel()[triangles]
    count, shell = components(len(points), np.concatenate((welded[:, 0], welded[:, 1])), np.concatenate((welded[:, 1], welded[:, 2])))
    face = shell[welded[:, 0]]
    corner = position[triangles]
    cross = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
    size = np.maximum(np.bincount(shell, minlength=count), 1)
    centre = np.stack([np.bincount(shell, points[:, k], count) / size for k in range(3)], 1)
    volume = np.bincount(face, np.einsum('ij,ij->i', corner[:, 0] - centre[face], cross) / 6, count)
    area = np.bincount(face, np.linalg.norm(cross, axis=1) / 2, count)
    # Closed: each edge is walked once each way.
    edge = np.concatenate((welded[:, [0, 1]], welded[:, [1, 2]], welded[:, [2, 0]]))
    way = np.where(edge[:, 0] < edge[:, 1], 1, -1)
    edge = np.sort(edge, 1)
    _, which = np.unique(edge[:, 0] * len(points) + edge[:, 1], return_inverse=True)
    which = which.ravel()
    loose = np.bincount(np.tile(face, 3), (np.bincount(which, way)[which] != 0).astype(float), count)
    turned = (volume < 0) & (loose == 0) & (area > LEAST_AREA) & (np.abs(centre[:, 0]) > SIDE)
    return turned[face], int(turned.sum()), float(area[turned].sum())


def rays(samples):
    # bake_train_occlusion.py's cosine-weighted hemisphere.
    out = []
    for i in range(samples):
        radius = math.sqrt((i + .5) / samples)
        angle = i * math.pi * (3 - math.sqrt(5))
        out.append((radius * math.cos(angle), radius * math.sin(angle), math.sqrt(1 - radius * radius)))
    return out


def sheet_points(position, normal, triangles, wanted):
    """For each wanted vertex, points on its own flat sheet close beside it, with weights."""
    def key(v):
        return tuple(np.rint(position[v] / 1e-3).astype(int)) + tuple(np.rint(normal[v] * 12).astype(int))
    names = {v: key(v) for v in np.unique(triangles).tolist()}
    around = {}
    for row in triangles.tolist():
        for k in range(3):
            around.setdefault(names[row[k]], []).append((row[k], row[(k + 1) % 3], row[(k + 2) % 3]))
    out = {}
    for v in wanted.tolist():
        if names[v] in out:
            continue
        points = [(position[v], 1.0)]
        for a, b, c in around[names[v]]:
            for share in (.1, .5, .9):
                along = position[b] * (1 - share) + position[c] * share - position[a]
                length = float(np.linalg.norm(along))
                for d in BESIDE:
                    if d < length * .6:
                        points.append((position[a] + along * (d / length), .1 / (.1 + d)))
        out[names[v]] = points
    return names, out


def turn(key):
    started = time.monotonic()
    path, doc, buffers = read_model(key)
    extras = doc.setdefault('extras', {})
    assert 'train_occlusion' in extras, 'Bake it first: ' + key
    assert 'side_facing' not in extras, 'Already turned: ' + key
    samples = extras['train_occlusion']['samples']
    index = json.loads((ASSETS / (key + '_detail/materials.json')).read_text())
    glass = {m['name'] for m in index['materials'] if m['glass']}
    solid, faces, work, count = [], [], [], 0
    for node, mesh, transform in placements(doc):
        matrix = np.array(transform, dtype=np.float64)
        normal_matrix = np.linalg.inv(matrix[:3, :3]).T
        for primitive in doc['meshes'][mesh]['primitives']:
            attributes = primitive['attributes']
            role = doc['materials'][primitive['material']]['name']
            position = accessor(doc, buffers, attributes['POSITION']) @ matrix[:3, :3].T + matrix[:3, 3]
            triangles = accessor(doc, buffers, primitive['indices']).reshape(-1, 3).astype(np.int64)
            if not (role in glass or any(s in role.lower() for s in ('decal', '_art_', 'legend'))):
                solid.append(position)
                faces.append(triangles + count)
                count += len(position)
            if role.endswith(PAINT):
                name = doc['nodes'][node].get('name', '')
                flip, boxes, area = inside_out(position, triangles)
                if boxes or 'DOOR' in name and role.endswith('_VB02_white'):
                    work.append((primitive, name, role, position, normal_matrix, triangles, flip, boxes, area))
    assert work, 'Nothing to turn: ' + key
    tree = BVHTree.FromPolygons(np.concatenate(solid).tolist(), np.concatenate(faces).tolist(), all_triangles=True)
    del solid, faces
    directions = rays(samples)
    baked = bytearray((ASSETS / (key + '_detail/occlusion.bin')).read_bytes())
    streams, report, slot = bytearray(), [], len(doc['buffers'])

    def stream(like, values, target):
        while len(streams) % 4:
            streams.append(0)
        raw = values.tobytes()
        doc['bufferViews'].append({'buffer': slot, 'byteOffset': len(streams), 'byteLength': len(raw), 'target': target})
        streams.extend(raw)
        # min and max (POSITION only) do not apply to these two.
        doc['accessors'].append({**{k: v for k, v in like.items() if k in ('componentType', 'count', 'type', 'normalized')},
            'bufferView': len(doc['bufferViews']) - 1})
        return len(doc['accessors']) - 1

    for primitive, name, role, position, normal_matrix, triangles, flip, boxes, area in work:
        attributes = primitive['attributes']
        order = np.array(accessor(doc, buffers, primitive['indices'])).reshape(-1, 3)
        order[flip] = order[flip][:, [0, 2, 1]]
        normal = np.array(accessor(doc, buffers, attributes['NORMAL']))
        mine = np.unique(triangles[flip])
        assert not np.isin(mine, triangles[~flip]).any(), 'A vertex shared with another shell'
        # The normals must be the triangles' own, inwards: else this is another fault.
        corner = position[triangles[flip]]
        cross = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
        world = normal @ normal_matrix.T
        agree = np.einsum('ij,ij->i', cross, world[triangles[flip]].sum(1)) >= 0
        assert not boxes or agree.mean() > .999, 'Normals and triangles disagree'
        normal[mine] = -normal[mine]
        world[mine] = -world[mine]
        world /= np.maximum(np.linalg.norm(world, axis=1, keepdims=True), 1e-10)
        # Its vertices' visibility again, along the normals it has now.
        colour = doc['accessors'][attributes['COLOR_0']]
        view = doc['bufferViews'][colour['bufferView']]
        assert doc['buffers'][view['buffer']]['uri'] == key + '_detail/occlusion.bin' and 'byteStride' not in view
        base = view.get('byteOffset', 0) + colour.get('byteOffset', 0)
        lit = mine
        if not boxes:  # a door leaf: its outer face
            used = np.unique(triangles)
            lit = used[(np.abs(position[used, 0]) > 1.5) & (world[used, 0] * position[used, 0] > .8 * np.abs(position[used, 0]))]
        names, beside = sheet_points(position, world, triangles, lit)
        done, before, after = {}, [], []
        for vertex in lit.tolist():
            value = done.get(names[vertex])
            if value is None:
                n = Vector(world[vertex])
                t = n.cross(Vector((0, 1, 0)) if abs(n.y) < .9 else Vector((1, 0, 0))).normalized()
                b = n.cross(t)
                seen, plain = np.zeros(3), None
                for p, weight in beside[names[vertex]]:
                    start = Vector(p) + n * .003
                    covered = tree.ray_cast(start, n, COVER)[0] is not None
                    if covered and plain is not None:
                        continue
                    near = far = 0.0
                    for dx, dy, dz in directions:
                        hit, _, _, distance = tree.ray_cast(start, t * dx + b * dy + n * dz, 5.0)
                        if hit is not None:
                            near += max(0.0, 1.0 - distance / .55)
                            far += max(0.0, 1.0 - distance / 5.0)
                    light = np.array((1 - near / samples, 1 - far / samples))
                    if plain is None:
                        plain = light  # the vertex itself, as the baker does
                    if not covered:
                        seen += (light[0] * weight, light[1] * weight, weight)
                light = seen[:2] / seen[2] if seen[2] > 0 else plain
                value = done[names[vertex]] = (round(255 * float(light[0])), round(255 * float(light[1])))
            at = base + vertex * 4
            before.append(baked[at + 1])
            after.append(value[1])
            baked[at:at + 2] = bytes(value)
        entry = {'node': name, 'material': role, 'boxes': boxes, 'area_m2': round(area, 1), 'triangles': int(flip.sum())}
        report.append(entry)
        print('TURNED' if boxes else 'LIT', key, entry, 'sky seen %.2f -> %.2f' % (np.mean(before) / 255, np.mean(after) / 255), flush=True)
        if not boxes:
            continue
        # The authored accessors stay in the file, for the audit to turn back to.
        entry['was'] = {'indices': primitive['indices'], 'NORMAL': attributes['NORMAL']}
        primitive['indices'] = stream(doc['accessors'][primitive['indices']], order, 34963)
        attributes['NORMAL'] = stream(doc['accessors'][attributes['NORMAL']], normal, 34962)
    uri = key + '_detail/facing.bin'
    doc['buffers'].append({'uri': uri, 'byteLength': len(streams)})
    extras['side_facing'] = {'version': 1, 'turned': report}
    (ASSETS / uri).write_bytes(streams)
    (ASSETS / (key + '_detail/occlusion.bin')).write_bytes(baked)
    encoded = json.dumps(doc, separators=(',', ':')).encode()
    encoded += b' ' * (-len(encoded) % 4)
    path.write_bytes(struct.pack('<III', 0x46546c67, 2, 20 + len(encoded)) + struct.pack('<II', len(encoded), 0x4e4f534a) + encoded)
    return key, extras['side_facing'], time.monotonic() - started


def catalogue(done):
    # Read and written once at the end, in the file's own style.
    path = ASSETS / 'manifest.json'
    listing = json.loads(path.read_text())
    for key, facing, _ in done:
        spec = listing[key]
        spec['output_sha256'] = hashlib.sha256((ASSETS / (key + '.glb')).read_bytes()).hexdigest()
        spec['dependencies'].append({'uri': key + '_detail/facing.bin'})
        for entry in spec['dependencies']:
            if entry['uri'].endswith(('/facing.bin', '/occlusion.bin')):
                raw = (ASSETS / entry['uri']).read_bytes()
                entry.update(byteLength=len(raw), sha256=hashlib.sha256(raw).hexdigest())
        spec['side_facing'] = {'version': 1, 'triangles': sum(t['triangles'] for t in facing['turned'])}
    path.write_text(json.dumps(listing, indent=2) + '\n', newline='\n')


if __name__ == '__main__':
    keys = sys.argv[sys.argv.index('--') + 1:]
    assert keys and all(k.startswith('vb_') for k in keys)
    done = [turn(key) for key in keys]
    catalogue(done)
    for key, _, seconds in done:
        print('TURN_DONE', key, round(seconds), 'seconds', flush=True)
