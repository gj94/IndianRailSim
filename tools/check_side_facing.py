"""Audit of tools/blender/turn_inside_out_sides.py: only the facing of the side boxes changed.

For each vehicle with `side_facing` in the manifest: the authored index and normal
streams are still in the file, the corrected ones differ from them only in the
order of the turned triangles and the sign of those triangles' own normals, and
nothing else in the document moved. `turned_back` gives the document as it was
before, for check_train_occlusion.py to compare with the source port.
"""
import copy
import json
import struct
from array import array
from pathlib import Path

from cab_desk_split import undivided

ASSETS = Path(__file__).resolve().parents[1] / 'assets/models/ported'
CODES = {5123: 'H', 5125: 'I', 5126: 'f'}
WIDTHS = {'SCALAR': 1, 'VEC3': 3}


def document(path):
    raw = path.read_bytes()
    length, = struct.unpack_from('<I', raw, 12)
    return json.loads(raw[20:20 + length])


def values(doc, index, files):
    entry = doc['accessors'][index]
    view = doc['bufferViews'][entry['bufferView']]
    uri = doc['buffers'][view['buffer']]['uri']
    if uri not in files:
        files[uri] = (ASSETS / uri).read_bytes()
    out = array(CODES[entry['componentType']])
    width = WIDTHS[entry['type']]
    size = out.itemsize * width
    start = view.get('byteOffset', 0) + entry.get('byteOffset', 0)
    stride = view.get('byteStride', size)
    raw = files[uri]
    if stride == size:
        out.frombytes(raw[start:start + size * entry['count']])
    else:
        for k in range(entry['count']):
            out.frombytes(raw[start + k * stride:start + k * stride + size])
    return out


def turned_back(doc):
    """The document before the boxes were turned, and how many triangles they have."""
    doc = undivided(doc)  # tools/cab_desk_split.py, the last to have been at it
    facing = doc['extras']['side_facing']
    assert facing['version'] == 1
    old = copy.deepcopy(doc)
    del old['extras']['side_facing']
    slot = len(doc['buffers']) - 1
    assert doc['buffers'][slot]['uri'].endswith('_detail/facing.bin')
    old['buffers'].pop()
    first_view = next(i for i, v in enumerate(doc['bufferViews']) if v['buffer'] == slot)
    assert all(v['buffer'] == slot for v in doc['bufferViews'][first_view:])
    first = next(i for i, a in enumerate(doc['accessors']) if a['bufferView'] >= first_view)
    assert all(a['bufferView'] >= first_view for a in doc['accessors'][first:])
    del old['bufferViews'][first_view:], old['accessors'][first:]
    entries = [t for t in facing['turned'] if t['boxes']]
    files, triangles = {}, 0
    changed = [p for mesh in old['meshes'] for p in mesh['primitives'] if p['indices'] >= first or p['attributes']['NORMAL'] >= first]
    assert len(changed) == len(entries) > 0
    for primitive, entry in zip(changed, entries):
        assert old['materials'][primitive['material']]['name'] == entry['material']
        was = entry['was']
        now, before = values(doc, primitive['indices'], files), values(doc, was['indices'], files)
        assert len(now) == len(before)
        turned, count = set(), 0
        for k in range(0, len(now), 3):
            a, b = now[k:k + 3], before[k:k + 3]
            if a != b:
                assert (a[0], a[1], a[2]) == (b[0], b[2], b[1]), 'A triangle was not only reversed'
                turned.update(a)
                count += 1
        assert count == entry['triangles']
        now, before = values(doc, primitive['attributes']['NORMAL'], files), values(doc, was['NORMAL'], files)
        for vertex in range(len(now) // 3):
            sign = -1 if vertex in turned else 1
            for k in range(vertex * 3, vertex * 3 + 3):
                assert now[k] == sign * before[k], 'A normal was not only negated'
        primitive['indices'] = was['indices']
        primitive['attributes']['NORMAL'] = was['NORMAL']
        triangles += count
    return old, triangles


if __name__ == '__main__':
    catalogue = json.loads((ASSETS / 'manifest.json').read_text())
    keys = [k for k, spec in catalogue.items() if 'side_facing' in spec]
    assert sorted(keys) == sorted(k for k in catalogue if k.startswith('vb_')), 'Every Vande Bharat vehicle'
    for key in keys:
        doc = document(ASSETS / (key + '.glb'))
        _, triangles = turned_back(doc)
        assert catalogue[key]['side_facing'] == {'version': 1, 'triangles': triangles}
        area = sum(t['area_m2'] for t in doc['extras']['side_facing']['turned'])
        print(f'FACING_PASS {key}: {triangles} triangles turned, {area:.0f} m2, everything else as authored')
