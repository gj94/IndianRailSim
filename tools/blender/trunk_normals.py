"""Corrects the wood's normals in the scenery tree models, in place.

A trunk or branch in these models is a chain of capped cylinders. Their normals were smoothed over
the end caps too, so every piece was lit bright at one end and dark at the other: hard black and
white bands round the trunks. Here each vertex takes its normal from the sides alone.
Only the NORMAL numbers of the SC_bark surfaces change; run it again and nothing more changes.

  <blender python> tools/blender/trunk_normals.py assets/models/scenery/rain_tree.glb ...
"""
import json
import struct
import sys

import numpy as np

KINDS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}


def view(doc, data, number):
    a = doc['accessors'][number]
    b = doc['bufferViews'][a['bufferView']]
    width = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    kind = KINDS[a['componentType']]
    assert not b.get('byteStride') or b['byteStride'] == width * np.dtype(kind).itemsize
    start = b.get('byteOffset', 0) + a.get('byteOffset', 0)
    return np.frombuffer(data, kind, a['count'] * width, start).reshape(-1, width)


def pieces(points, tri):
    """A number for each vertex: which connected piece it belongs to (joined by position)."""
    _, same = np.unique(np.round(points, 5), axis=0, return_inverse=True)
    same = same.reshape(-1)
    label = np.arange(same.max() + 1)
    t = same[tri]
    while True:
        low = label[t].min(1)
        new = label.copy()
        for k in range(3):
            np.minimum.at(new, t[:, k], low)
        new = new[new]
        if (new == label).all():
            return same, label[same]
        label = new


def correct(points, tri, normals):
    same, piece = pieces(points, tri)
    p, q, r = (points[tri[:, k]].astype(float) for k in range(3))
    face = np.cross(q - p, r - p)
    size = np.linalg.norm(face, axis=1)
    unit = face / np.maximum(size, 1e-12)[:, None]
    side = np.ones(len(tri), bool)
    order = np.argsort(piece[tri[:, 0]], kind='stable')
    starts = np.flatnonzero(np.diff(np.r_[-1, piece[tri[order, 0]]]))
    capped = 0
    for group in np.split(order, starts[1:]):
        u = unit[group]
        near = u @ u.T
        alike = (near > .9995).sum(1)
        best = int(alike.argmax())
        if alike[best] < 3:
            continue  # not a capped cylinder
        cap = np.abs(near[best]) > .985
        if cap.all():
            continue
        side[group[cap]] = False
        capped += 1
    total = np.zeros((same.max() + 1, 3))
    # Weighted by the corner's angle, so a quad's two triangles count as one face.
    corners = [(p, q, r), (q, r, p), (r, p, q)]
    for k, (a, b, c) in enumerate(corners):
        u, v = b - a, c - a
        angle = np.arccos(np.clip((u * v).sum(1) / np.maximum(np.linalg.norm(u, axis=1) * np.linalg.norm(v, axis=1), 1e-12), -1, 1))
        np.add.at(total, same[tri[side, k]], unit[side] * angle[side, None])
    made = total[same]
    length = np.linalg.norm(made, axis=1)
    out = normals.astype(float).copy()
    good = length > 1e-6
    out[good] = made[good] / length[good, None]
    return out.astype(np.float32), capped


for path in sys.argv[1:]:
    raw = bytearray(open(path, 'rb').read())
    head = struct.unpack('<I', raw[12:16])[0]
    doc = json.loads(raw[20:20 + head])
    base = 20 + head + 8
    data = memoryview(raw)[base:]
    for mesh in doc['meshes']:
        for part in mesh['primitives']:
            if 'bark' not in doc['materials'][part['material']]['name']:
                continue
            points = view(doc, data, part['attributes']['POSITION'])
            tri = view(doc, data, part['indices']).reshape(-1, 3).astype(np.int64)
            old = view(doc, data, part['attributes']['NORMAL'])
            new, capped = correct(points, tri, old)
            turned = np.degrees(np.arccos(np.clip((new * old).sum(1), -1, 1)))
            print('%s: %d vertices, %d cylinders, normals turned by %.0f degrees at the median, %.0f at most' % (
                path.replace('\\', '/').split('/')[-1], len(points), capped, np.median(turned), turned.max()))
            a = doc['accessors'][part['attributes']['NORMAL']]
            start = base + doc['bufferViews'][a['bufferView']].get('byteOffset', 0) + a.get('byteOffset', 0)
            raw[start:start + new.nbytes] = new.tobytes()
    del data
    open(path, 'wb').write(raw)
