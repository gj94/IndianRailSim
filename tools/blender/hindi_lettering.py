"""Sets the Hindi of the gj94 stock anew where it was set letter by letter (background Blender).

The masters set their Hindi with Blender's text object. That puts one letter behind the other and
knows no Devanagari: a short i stands behind its consonant instead of before it, and letters that
join stay apart with a stroke under them. On the noses of the EMU, MEMU and DEMU the font had no
Devanagari at all, and the words are nine empty boxes.

  blender --background --factory-startup --python-exit-code 1 --python tools/blender/hindi_lettering.py -- [--mend] [model ...]

Each word of hindi_words.json (tools/hindi_words.gd: shaped by Godot's text server) is set here again in
the masters' way, and both pictures are laid over every line of letters: the one that fits says which word
the line is and how it was set. --mend puts the shaped word in the place of one set letter by letter:
same middle, foot, letter height, depth and material. Without --mend the exit code is 1 when a line is wrong.
The boxes get the width they had. Then import. docs/coach-detail.md.
"""
import json
import struct
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lettering import ASSETS, catalogue, document, frame, pieces, rows, stream, surfaces  # noqa: E402

SHAPED = json.loads((Path(__file__).resolve().parent / 'hindi_words.json').read_text(encoding='utf-8'))
SAME = ('गरीब रथ', 'हमसफर', 'भारतीय')   # these come out right letter by letter
NOSE = 'भारतीय रेल'   # nine boxes, six and three: as many as this has letters and signs, and it is what the sides say
NOSES = ('ir_emu_dmc', 'ir_memu_dmc', 'ir_demu_dpc')
METRE = 3.     # the paint's own texture repeats after three metres
EAVES = {'ir_garibrath_3a': 3.28, 'ir_pantry': 3.28}   # the class names ran up behind the gutter, which cut the tops off: they come down to below it
ROWS, WIDE = 24, 400


def drawing(points, triangles, box=None):
    """Which cells of a grid over the box are ink; the box is the ink's own if not given."""
    low, high = box if box is not None else (points.min(0), points.max(0))
    q = (points - low) / np.maximum(high - low, 1e-9) * [WIDE, ROWS]
    x, y = np.meshgrid(np.arange(WIDE) + .5, np.arange(ROWS) + .5)
    ink = np.zeros((ROWS, WIDE), bool)
    for a, b, c in q[triangles]:
        left, right = max(int(min(a[0], b[0], c[0])), 0), int(max(a[0], b[0], c[0])) + 1
        s = np.s_[:, left:right]
        e = [(v[0] - u[0]) * (y[s] - u[1]) - (v[1] - u[1]) * (x[s] - u[0]) for u, v in ((a, b), (b, c), (c, a))]
        ink[s] |= ((e[0] >= 0) & (e[1] >= 0) & (e[2] >= 0)) | ((e[0] <= 0) & (e[1] <= 0) & (e[2] <= 0))
    return ink


def alike(a, b):
    return (a & b).sum() / max((a | b).sum(), 1)


def as_set_by_blender(word):
    """The word as the masters set it: points, triangles, and the height of a plain letter at that size."""
    def flat(text):
        curve = bpy.data.curves.new('t', 'FONT')
        curve.body = text
        o = bpy.data.objects.new('t', curve)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.update()
        mesh = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        mesh.calc_loop_triangles()
        found = np.array([v.co[:2] for v in mesh.vertices]), np.array([t.vertices[:] for t in mesh.loop_triangles])
        bpy.data.objects.remove(o)
        return found
    points, triangles = flat(word)
    plain = flat('ल')[0]
    return points - [0, plain[:, 1].min()], triangles, float(np.ptp(plain[:, 1]))


def lines(parts):
    """Every line of letters with the loose signs above and below it: part, triangles, reader's axes, flat points."""
    for n, part in enumerate(parts):
        flat = [p for p in pieces(part) if p['h'] < .6 and p['w'] < 1.3]
        for row in rows(flat):
            if len(row) < 2 or max(p['h'] for p in row) < .03:
                continue
            normal = row[0]['normal']
            right, up = frame(normal)
            def span(p):
                q = part['position'][np.unique(part['triangles'][p['mine']])]
                return np.array([(q @ right).min(), (q @ up).min(), (q @ normal).min()]), np.array([(q @ right).max(), (q @ up).max(), (q @ normal).max()])
            low, high = (np.array(v) for v in zip(*(span(p) for p in row)))
            low, high = low.min(0), high.max(0)
            tall = high[1] - low[1]
            mine = list(row)
            for p in flat:   # an e above, a dot, a u below: too far from the line for a row of plain letters
                if any(p is r for r in row) or np.dot(p['normal'], normal) < .99:
                    continue
                a, b = span(p)
                if a[0] > low[0] - .02 and b[0] < high[0] + .02 and b[1] > low[1] - .7 * tall and a[1] < high[1] + .7 * tall and abs(a[2] - low[2]) < .003:
                    mine.append(p)
            triangles = np.unique(np.concatenate([p['mine'] for p in mine]))
            q = part['position']
            yield {'part': n, 'mine': triangles, 'normal': normal, 'right': right, 'up': up, 'pieces': len(mine),
                   'flat': np.c_[q @ right, q @ up], 'deep': q @ normal, 'triangles': part['triangles'][triangles]}


def look(parts, key, known):
    seen = set()
    for line in lines(parts):
        used = np.unique(line['triangles'])
        mark = (line['part'], tuple(used[:3]), len(used))
        if mark in seen:
            continue
        seen.add(mark)
        low, high = line['flat'][used].min(0), line['flat'][used].max(0)
        size = high - low
        place = np.unique(line['triangles'], return_inverse=True)[1].reshape(-1, 3)
        ink = None
        best = (.85, None)
        for (word, shaped), (points, plain, picture, ratio) in known.items():
            if abs(size[0] / size[1] / ratio - 1) > .02:
                continue
            if ink is None:
                ink = drawing(line['flat'][used], place)
            best = max(best, (alike(ink, picture), (word, shaped)), key=lambda b: b[0])
        if best[1]:
            points, plain, *_ = known[best[1]]
            scale = size[0] / np.ptp(points[:, 0])
            yield {**line, 'word': best[1][0], 'ok': best[1][1] or best[1][0] in SAME, 'fits': best[0], 'low': low, 'high': high,
                   'foot': low[1] - points[:, 1].min() * scale, 'letter': plain * scale}
        else:
            if key in NOSES and line['pieces'] == 9 and len(place) == 288 and abs(size[0] - .509) < .001:   # nine frames of 32 triangles
                letter = size[0] / np.ptp(np.array(SHAPED[NOSE]['points'])[:, 0])
                yield {**line, 'word': NOSE, 'ok': False, 'fits': 0., 'low': low, 'high': high, 'foot': (low[1] + high[1] - letter) / 2, 'letter': letter, 'boxes': True}


def solid(line, eaves=None):
    """The shaped word as a thin plate in the line's place: a face to the reader and the edges round it."""
    word = SHAPED[line['word']]
    flat = np.array(word['points']) * line['letter'] + [(line['low'][0] + line['high'][0]) / 2, line['foot']]
    if eaves:
        flat[:, 1] -= max(0., flat[:, 1].max() - eaves)
    face = np.array(word['triangles']).reshape(-1, 3)
    used = np.unique(line['triangles'])
    front, back = line['deep'][used].max(), line['deep'][used].min()
    right, up, normal = line['right'], line['up'], line['normal']
    def at(points, deep):
        return np.outer(points[:, 0], right) + np.outer(points[:, 1], up) + deep * np.asarray(normal)
    edges = {}
    for a, b in np.concatenate([face[:, [0, 1]], face[:, [1, 2]], face[:, [2, 0]]]).tolist():
        if (b, a) in edges:
            del edges[(b, a)]
        else:
            edges[(a, b)] = True
    rim = np.array(list(edges))
    out = flat[rim[:, 1]] - flat[rim[:, 0]]
    out = np.c_[out[:, 1], -out[:, 0]] / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)
    n, m = len(flat), len(rim)
    a, b = flat[rim[:, 0]], flat[rim[:, 1]]
    position = np.concatenate([at(flat, front), at(a, front), at(b, front), at(a, back), at(b, back)])
    side = np.outer(out[:, 0], right) + np.outer(out[:, 1], up)
    normals = np.concatenate([np.tile(normal, (n, 1)), side, side, side, side])
    uv = np.concatenate([flat, a, b, a, b]) / METRE * [1, -1]
    k = np.arange(m) + n
    triangles = np.concatenate([face, np.c_[k, k + 2 * m, k + m], np.c_[k + m, k + 2 * m, k + 3 * m]])
    return position, normals, uv, triangles


def put(doc, buffers, views, index, array, target):
    """An accessor gets new contents, in a view of its own."""
    entry = doc['accessors'][index]
    if 'min' in entry:
        entry['min'], entry['max'] = [float(v) for v in array.min(0)], [float(v) for v in array.max(0)]
    entry.pop('byteOffset', None)
    entry['count'] = len(array)
    doc['bufferViews'].append({'buffer': 0, 'byteOffset': 0, 'byteLength': array.nbytes, 'target': target})
    entry['bufferView'] = len(doc['bufferViews']) - 1
    views[entry['bufferView']] = array.tobytes()


def mend(path, doc, buffers, parts, wrong):
    record, views, grown = [], {}, 0
    assert 'uri' not in doc['buffers'][0]
    for n in sorted({line['part'] for line in wrong}):
        part = parts[n]
        primitive = part['primitive']
        names = primitive['attributes']
        assert set(names) == {'POSITION', 'NORMAL', 'TEXCOORD_0'}, names
        for index in [*names.values(), primitive['indices']]:
            assert sum(index in [*p['attributes'].values(), p['indices']] for m in doc['meshes'] for p in m['primitives']) == 1, 'Shared with another surface'
        assert sum(n.get('mesh') is not None and primitive in doc['meshes'][n['mesh']]['primitives'] for n in doc['nodes']) == 1, 'Drawn more than once'
        old = {name: np.array(stream(doc, buffers, index)) for name, index in names.items()}
        order = np.array(stream(doc, buffers, primitive['indices'])).reshape(-1, 3).astype(np.int64)
        keep = np.ones(len(order), bool)
        back = np.linalg.inv(part['matrix'])
        fresh = {name: [] for name in names}
        added = []
        gone = np.zeros(len(old['POSITION']), bool)
        for line in [w for w in wrong if w['part'] == n]:
            keep[line['mine']] = False
            gone[np.unique(line['triangles'])] = True
        assert not gone[order[keep]].any(), 'A corner shared with something that is no letter'
        base = int((~gone).sum())
        for line in [w for w in wrong if w['part'] == n]:
            position, normals, uv, triangles = solid(line, EAVES.get(path.stem))
            fresh['POSITION'].append((position @ back[:3, :3].T + back[:3, 3]).astype('<f4'))
            fresh['NORMAL'].append((normals @ part['matrix'][:3, :3]).astype('<f4'))
            fresh['TEXCOORD_0'].append(uv.astype('<f4'))
            added.append(triangles + base)
            base += len(position)
            grown += len(triangles) - len(line['mine'])
            record.append({'node': part['node'], 'material': part['material'], 'says': line['word'], 'was': 'boxes' if line.get('boxes') else 'letter by letter',
                           'middle': np.round([*(line['low'] + line['high']) / 2, line['deep'][line['triangles']].mean()], 3).tolist(), 'triangles': len(triangles)})
        renamed = np.cumsum(~gone) - 1
        for name, index in names.items():
            assert old[name].dtype == np.dtype('<f4')
            put(doc, buffers, views, index, np.concatenate([old[name][~gone], *fresh[name]]), 34962)
        merged = np.concatenate([renamed[order[keep]], *added]).reshape(-1, 1)
        entry = doc['accessors'][primitive['indices']]
        entry['componentType'] = 5123 if base < 65535 else 5125
        put(doc, buffers, views, primitive['indices'], merged.astype('<u2' if base < 65535 else '<u4'), 34963)
    # The embedded buffer anew, without what nothing asks for any more.
    asked = {a['bufferView'] for a in doc['accessors'] if 'bufferView' in a} | {i['bufferView'] for i in doc.get('images', []) if 'bufferView' in i}
    assert not any('sparse' in a for a in doc['accessors'])
    data, kept, number = bytearray(), [], {}
    for i, view in enumerate(doc['bufferViews']):
        if i not in asked:
            continue
        number[i] = len(kept)
        kept.append(view)
        if view['buffer']:
            continue
        raw = views.get(i) or buffers[0][view.get('byteOffset', 0):view.get('byteOffset', 0) + view['byteLength']]
        data += b'\0' * (-len(data) % 4)
        view['byteOffset'] = len(data)
        data += raw
    data += b'\0' * (-len(data) % 4)
    doc['bufferViews'] = kept
    for entry in [*doc['accessors'], *doc.get('images', [])]:
        if 'bufferView' in entry:
            entry['bufferView'] = number[entry['bufferView']]
    doc['buffers'][0]['byteLength'] = len(data)
    doc.setdefault('extras', {}).setdefault('lettering', {'version': 1, 'turned': []}).setdefault('hindi', []).extend(record)
    encoded = json.dumps(doc, separators=(',', ':')).encode()
    encoded += b' ' * (-len(encoded) % 4)
    path.write_bytes(struct.pack('<III', 0x46546c67, 2, 28 + len(encoded) + len(data)) + struct.pack('<II', len(encoded), 0x4e4f534a) + encoded + struct.pack('<II', len(data), 0x004e4942) + bytes(data))
    return record, grown


if __name__ == '__main__':
    asked = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    names = [a for a in asked if not a.startswith('--')]
    known = {}
    for word, shaped in SHAPED.items():
        points, triangles, plain = as_set_by_blender(word)
        flat = np.array(shaped['points'])
        for right, p, t, letter in ((True, flat, np.array(shaped['triangles']).reshape(-1, 3), 1.), (False, points, triangles, plain)):
            known[word, right] = p, letter, drawing(p, t), np.ptp(p[:, 0]) / np.ptp(p[:, 1])
    bad, done = 0, {}
    for path in sorted([*ASSETS.glob('ab2_*.glb'), *ASSETS.glob('ir_*.glb')]):
        if names and path.stem not in names:
            continue
        doc, buffers = document(path)
        parts = list(surfaces(doc, buffers))
        wrong = []
        for line in look(parts, path.stem, known):
            part, right = parts[line['part']], line['ok']
            print('HINDI', path.stem, part['node'], part['material'], line['word'], 'right' if right else 'BOXES' if line.get('boxes') else 'LETTER BY LETTER', 'fits %.3f' % line['fits'],
                  'letter %.3f' % line['letter'], 'middle', np.round((line['low'] + line['high']) / 2, 2).tolist(), 'triangles', len(line['mine']), flush=True)
            if not right:
                wrong.append(line)
        bad += len(wrong)
        if wrong and '--mend' in asked:
            done[path.stem] = mend(path, doc, buffers, parts, wrong)
    if done:
        turned = {key: json.loads((ASSETS / 'manifest.json').read_text())[key].get('lettering', {}).get('turned', []) for key in done}
        catalogue({key: [] for key in done})
        listing = json.loads((ASSETS / 'manifest.json').read_text())
        for key, (record, grown) in done.items():
            listing[key]['triangles'] += grown
            listing[key]['lettering'].update(turned=turned[key], hindi=[r['says'] for r in record])
        (ASSETS / 'manifest.json').write_text(json.dumps(listing, indent=2) + '\n', newline='\n')
    print('WRONG', bad, 'MENDED', sum(len(r) for r, _ in done.values()))
    sys.exit(1 if bad and not done else 0)
