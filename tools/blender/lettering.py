"""Finds lettering that reads backwards in the vehicle models, and mends it (background Blender).

The letters are geometry: one small flat or thinly extruded piece each. Every surface is taken
apart into its connected pieces; flat letter-sized ones that stand in a row make a line. Each
piece is drawn to a 10 x 10 picture and compared with the letters of the fonts the models use
(--glyphs writes them), as it is and mirrored, in the four quarter turns; the line takes the
reading that fits all its pieces best. A line reads from the side it can be seen from: the
side its faces look to, or for a letter with two faces (and for the authored materials, which
draw both sides) the side with free air in front of it, asked with rays.

  blender --background --factory-startup --python-exit-code 1 --python tools/blender/lettering.py -- [--mend] [--list] [model ...]
  blender ... -- --glyphs        # the letters again, into tools/blender/lettering_glyphs.json

--mend mirrors a backwards line in place about its own middle: positions and normals of its
vertices, and the order of its triangles. A line that reads right but whose only faces look at
the wall, so that nobody sees it, is mirrored through its own depth. A line that hangs in the
open and is also seen from behind is moved to the wall (ONTO_WALL). No file grows by more than the
record goes into the model (extras.lettering) and the catalogue, so that the audit against the
source masters (tools/check_coach_port.py) and the next reader know. Then import.
Without --mend the exit code is 1 when a line cannot be read. docs/coach-detail.md.
"""
import hashlib
import json
import struct
import sys
import time
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bake_train_occlusion import ASSETS, DTYPES, WIDTHS, placements  # noqa: E402
from turn_inside_out_sides import components  # noqa: E402

GLYPHS = Path(__file__).resolve().parent / 'lettering_glyphs.json'
MODELS = ASSETS.parent
GRID = 10
CAP = .3       # a piece that is no letter costs this much and no more
FITS = .06    # a line whose pieces lie this close to letters is lettering
SURE = .03     # by so much the backwards reading must be the better one
# Latin letters: Blender's own font (LHB, ICF, WAP-7, WAG), Arial (gj94 stock), Bahnschrift (the early models).
# With the curve steps they were made at: an O of eight corners is not a round one.
FONTS = (('', 12), ('', 1), ('', 2), ('C:/Windows/Fonts/arialbd.ttf', 12), ('C:/Windows/Fonts/arial.ttf', 12), ('C:/Windows/Fonts/bahnschrift.ttf', 12))
LETTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/-&abdeghkmnoprstuv'


def document(path):
    raw = path.read_bytes()
    size, = struct.unpack_from('<I', raw, 12)
    doc = json.loads(raw[20:20 + size])
    return doc, [bytearray((path.parent / b['uri']).read_bytes()) if 'uri' in b else bytearray(raw[28 + size:]) for b in doc['buffers']]


def stream(doc, buffers, index):
    """An accessor as an array that writes through to its buffer."""
    entry = doc['accessors'][index]
    view = doc['bufferViews'][entry['bufferView']]
    kind = np.dtype({5120: '<i1', 5122: '<i2', **DTYPES}[entry['componentType']])
    width = WIDTHS[entry['type']]
    return np.ndarray((entry['count'], width), dtype=kind, buffer=buffers[view['buffer']],
                      offset=view.get('byteOffset', 0) + entry.get('byteOffset', 0),
                      strides=(view.get('byteStride', kind.itemsize * width), kind.itemsize))


def surfaces(doc, buffers):
    for node, mesh, transform in placements(doc):
        m = np.array(transform, dtype=np.float64)
        for primitive in doc['meshes'][mesh]['primitives']:
            material = doc['materials'][primitive['material']] if 'material' in primitive else {}
            position = stream(doc, buffers, primitive['attributes']['POSITION']).astype(float) @ m[:3, :3].T + m[:3, 3]
            triangles = stream(doc, buffers, primitive['indices']).reshape(-1, 3).astype(np.int64)
            yield {'node': doc['nodes'][node].get('name', ''), 'material': material.get('name', ''), 'both': material.get('doubleSided', False),
                   'primitive': primitive, 'matrix': m, 'position': position, 'triangles': triangles}


def frame(normal):
    """Right and up as somebody sees them who looks at the side `normal` points out of."""
    up = np.array((0, 1, 0.)) if abs(normal[1]) < .9 else np.array((0, 0, -1.))
    up = up - normal * (up @ normal)
    up /= np.linalg.norm(up)
    return np.cross(up, normal), up


def picture(corners, right, up):
    """How much of each cell of the piece's own box is covered, and the box's width over height."""
    x, y = corners @ right, -(corners @ up)
    x0, y0, w, h = x.min(), y.min(), np.ptp(x), np.ptp(y)
    fine = GRID * 4
    x, y = (x - x0) / max(w, 1e-9) * fine, (y - y0) / max(h, 1e-9) * fine
    gx, gy = np.meshgrid(np.arange(fine) + .5, np.arange(fine) + .5)
    covered = np.zeros((fine, fine), bool)
    for a, b in zip(x, y):
        d = (b[1] - b[2]) * (a[0] - a[2]) + (a[2] - a[1]) * (b[0] - b[2])
        if abs(d) < 1e-9:
            continue
        u = ((b[1] - b[2]) * (gx - a[2]) + (a[2] - a[1]) * (gy - b[2])) / d
        v = ((b[2] - b[0]) * (gx - a[2]) + (a[0] - a[2]) * (gy - b[2])) / d
        covered |= (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6)
    return covered.reshape(GRID, 4, GRID, 4).mean((1, 3)), w / max(h, 1e-9)


def write_glyphs():
    out = []
    for path, steps in FONTS:
        for letter in LETTERS:
            curve = bpy.data.curves.new('letter', 'FONT')
            if path:
                curve.font = bpy.data.fonts.load(path, check_existing=True)
            curve.body, curve.resolution_u = letter, steps
            shape = bpy.data.objects.new('letter', curve)
            bpy.context.scene.collection.objects.link(shape)
            bpy.context.view_layer.update()
            mesh = shape.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
            mesh.calc_loop_triangles()
            corners = np.array([[mesh.vertices[v].co[:] for v in t.vertices] for t in mesh.loop_triangles])
            cells, wide = picture(corners, np.array((1., 0, 0)), np.array((0, 1., 0)))
            out.append({'letter': letter, 'font': Path(path).stem or 'Blender', 'wide': round(float(wide), 3),
                        'cells': ''.join('%x' % round(c * 15) for c in cells.ravel())})
            bpy.data.objects.remove(shape)
    GLYPHS.write_text('[\n' + ',\n'.join(json.dumps(g) for g in out) + '\n]\n', newline='\n')
    print('GLYPHS', len(out))


class Letters:
    """The letters under the eight ways a piece can lie: four quarter turns, each also mirrored."""

    def __init__(self):
        known = json.loads(GLYPHS.read_text())
        cells = np.array([[int(c, 16) / 15 for c in g['cells']] for g in known]).reshape(-1, GRID, GRID)
        wide = np.array([g['wide'] for g in known])
        self.names = [g['letter'] for g in known]
        self.ways = []
        for backwards in (False, True):
            for turn in range(4):
                a = cells[:, :, ::-1] if backwards else cells
                self.ways.append((backwards, turn, np.rot90(a, turn, (1, 2)).reshape(len(a), -1), 1 / wide if turn % 2 else wide))

    def costs(self, pieces):
        """Per way: what each piece lacks from its nearest letter, and that letter."""
        cells = np.array([p['cells'].ravel() for p in pieces])
        wide = np.array([p['wide'] for p in pieces])
        out = []
        for backwards, turn, a, w in self.ways:
            d = np.abs(cells[:, None] - a[None]).mean(2) + .25 * np.abs(np.log(wide[:, None] / w[None]))
            out.append((backwards, turn, np.minimum(d.min(1), CAP), ''.join(self.names[i] if d[k, i] < FITS else '?' for k, i in enumerate(d.argmin(1)))))
        return out


def pieces(surface):
    """The flat, letter-sized connected pieces of a surface."""
    position, triangles = surface['position'], surface['triangles']
    if not len(triangles):
        return []
    points, weld = np.unique(np.rint(position / 1e-5).astype(np.int64), axis=0, return_inverse=True)
    welded = weld.ravel()[triangles]
    count, shell = components(len(points), np.concatenate((welded[:, 0], welded[:, 1])), np.concatenate((welded[:, 1], welded[:, 2])))
    face = shell[welded[:, 0]]
    corner = position[triangles]
    cross = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
    area = np.linalg.norm(cross, axis=1) / 2
    low, high = np.full((count, 3), 1e9), np.full((count, 3), -1e9)
    for k in range(3):
        np.minimum.at(low, face, corner[:, k])
        np.maximum.at(high, face, corner[:, k])
    size = (high - low).max(1)
    number = np.bincount(face, minlength=count)
    order = np.argsort(face, kind='stable')
    start = np.searchsorted(face[order], np.arange(count + 1))
    out = []
    for i in np.nonzero((size > .003) & (size < 1.6) & (number >= 2) & (number < 4000))[0]:
        mine = order[start[i]:start[i + 1]]
        a = area[mine]
        if a.sum() < 1e-9:
            continue
        unit = cross[mine] / np.maximum(2 * a, 1e-15)[:, None]
        # The way most of it faces. Its largest triangle need not lie that way: the rim of a finely cut 3 has larger ones than its face.
        main = np.linalg.eigh((unit * a[:, None]).T @ unit)[1][:, 2]
        leads = np.abs(unit @ np.array([unit[a.argmax()], unit[np.abs(unit @ main).argmax()]]).T) > .98
        flat = leads[:, 0] if a[leads[:, 0]].sum() >= a[leads[:, 1]].sum() else leads[:, 1]
        lead = unit[np.nonzero(flat)[0][a[flat].argmax()]]
        along = np.sign(unit[flat] @ lead)
        normal = (unit[flat] * (along * a[flat])[:, None]).sum(0)
        normal /= np.linalg.norm(normal)
        points = corner[mine].reshape(-1, 3)
        depth = np.ptp(points @ normal)
        right, up = frame(normal)
        w, h = np.ptp(points @ right), np.ptp(points @ up)
        if depth > .025 or max(w, h) < .0025 or depth > .5 * max(w, h):
            continue
        out.append({'mine': mine, 'flat': mine[flat], 'seat': corner[mine[flat][a[flat].argmax()]].mean(0), 'normal': normal, 'looks': (along * a[flat]).sum() / a[flat].sum(), 'middle': (points.min(0) + points.max(0)) / 2,
                    'w': w, 'h': h, 'right': right, 'up': up})
    return out


def rows(found):
    """Pieces of one surface that stand in a row on one plane."""
    if not found:
        return []
    middle = np.array([p['middle'] for p in found])
    normal = np.array([p['normal'] for p in found])
    wide = np.array([p['w'] for p in found])
    size = np.array([max(p['w'], p['h']) for p in found])
    parent = list(range(len(found)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    cells = {}
    for i, c in enumerate(middle):
        cells.setdefault(tuple(np.floor(c / .35).astype(int)), []).append(i)
    for i, p in enumerate(found):
        g = np.floor(middle[i] / .35).astype(int)
        near = np.array([j for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1) for j in cells.get((g[0] + a, g[1] + b, g[2] + c), ()) if j > i], dtype=int)
        if not len(near):
            continue
        away = middle[near] - middle[i]
        big, small = np.maximum(size[near], size[i]), np.minimum(size[near], size[i])
        same = (np.abs(normal[near] @ p['normal']) > .97) & (np.abs(away @ p['normal']) < .012 + .15 * np.linalg.norm(away, axis=1)) & (big < 6 * small)
        same &= (np.abs(away @ p['up']) < .75 * big) & (np.abs(away @ p['right']) < .5 * (wide[near] + wide[i]) + .9 * big)
        for j in near[same]:
            a, b = root(i), root(int(j))
            if a != b:
                parent[a] = b
    out = {}
    for i in range(len(found)):
        out.setdefault(root(i), []).append(found[i])
    return list(out.values())


def read(path, letters):
    """Every line of lettering of a model: what it says, from which side, and whether backwards."""
    doc, buffers = document(path)
    index = path.parent / (path.stem + '_detail/materials.json')
    authored = {m['name'] for m in json.loads(index.read_text())['materials']} if index.exists() else set()
    parts = list(surfaces(doc, buffers))
    lines, others = [], []
    for number, part in enumerate(parts):
        for row in rows(pieces(part)):
            if len(row) > 400:
                continue  # a net or a grille
            front = row[0]['normal']
            right, up = frame(front)
            for p in row:
                p['cells'], p['wide'] = picture(part['position'][part['triangles'][p['mine']]], right, up)
            if path.stem in ONTO_WALL:
                others.append((number, row))
            ways = letters.costs(row)
            costs = [w[2].mean() for w in ways]
            level = abs(front[1]) > .9
            best = {side: min((costs[k], k) for k, w in enumerate(ways) if w[0] == side and (level or len(row) > 1 or w[1] == 0)) for side in (False, True)}
            right_cost, back_cost = best[False][0], best[True][0]
            if min(right_cost, back_cost) > FITS:
                continue  # no lettering
            said = ways[min(best.values())[1]][3]
            # One digit in white is a berth; an 8 is nearly its own mirror picture, but its lower half is the larger.
            berth = len(row) == 1 and said in '12345679' and min(right_cost, back_cost) < .03 and max(right_cost, back_cost) > .1
            berth |= len(row) == 1 and said == '8' and part['material'].endswith('AB_White') and abs(right_cost - back_cost) > .005
            if abs(right_cost - back_cost) < SURE and not berth:
                continue  # its own mirror picture
            if sum(c.isalnum() and c != 'I' for c in said) < 2 and not berth:
                continue  # a bar at a slant is a stroke, not a word; one letter alone is left to the eye
            lines.append({'part': number, 'row': row, 'front': front, 'best': best, 'ways': ways})
    if not lines:
        return doc, buffers, parts, []
    count, points, faces, owner = 0, [], [], []
    for number, part in enumerate(parts):
        points.append(part['position'])
        faces.append(part['triangles'] + count)
        owner.append(np.full(len(part['triangles']), number))
        count += len(part['position'])
    owner = np.concatenate(owner)
    tree = BVHTree.FromPolygons(np.concatenate(points).tolist(), np.concatenate(faces).tolist(), all_triangles=True)
    out = []
    for line in lines:
        part, row, front = parts[line['part']], line['row'], line['front']
        looks = np.mean([p['looks'] * np.sign(p['normal'] @ front) for p in row])
        air = []
        for way in (front, -front):
            free = []
            for p in row[:12]:
                # From the letter's outermost layer on that side.
                outmost = (part['position'][part['triangles'][p['mine']]].reshape(-1, 3) @ way).max()
                at = begin = p['seat'] + way * (outmost - p['seat'] @ way + .0004)
                seen = .6
                for _ in range(6):
                    hit, _, face, _ = tree.ray_cast(Vector(at), Vector(way), .6)
                    if hit is None:
                        break
                    if owner[face] != line['part']:
                        seen = (hit - Vector(begin)).length
                        break
                    at = np.array(hit) + way * .0004
                free.append(seen)
            air.append(float(np.mean(free)))
        two_sided = part['both'] or part['material'] in authored
        right_cost, right_way = line['best'][False]
        back_cost, back_way = line['best'][True]
        reads = 1 if right_cost < back_cost else -1  # the side it reads right from
        seen, away = 1 if air[0] > air[1] else -1, False
        if abs(looks) > .5 and (not two_sided or abs(air[0] - air[1]) < .01):
            # A face drawn from one side only is read from there. But where that side lies on the wall and the word
            # reads right through its back, the face is turned away: the reader sees the letters' rims and no letters.
            seen = int(np.sign(looks))
            away = seen != reads and air[0 if seen < 0 else 1] >= air[0 if seen > 0 else 1]
            seen = -seen if away else seen
        hidden = max(air) < .005   # something lies on both sides of it: a berth number inside its cushion
        # Drawn from both sides and nothing behind it: it hangs in the open, and one side reads it backwards.
        through = two_sided and min(air) > .5
        backwards, away = (seen != reads or through) and not hidden, away and not hidden
        if through:
            seen = reads
        way = line['ways'][back_way if back_cost < right_cost else right_way]
        across, _ = frame(front * seen)
        order = np.argsort([p['middle'] @ (across if way[1] % 2 == 0 else -frame(front * seen)[1]) for p in row])
        if (backwards and not through) and way[1] % 2 == 0 or way[1] == 2:
            order = order[::-1]
        out.append({**line, 'seen': front * seen, 'air': air if seen > 0 else air[::-1], 'backwards': bool(backwards), 'away': away, 'hidden': hidden, 'through': through, 'says': ''.join(way[3][i] for i in order), 'turn': way[1],
                    'cost': (round(float(min(right_cost, back_cost)), 3), round(float(max(right_cost, back_cost)), 3))})
    # What hangs in the open beside such a line goes with it: a 1 or an 8, which tell nothing alone, and the dots of the i.
    for number, row in others:
        plane = [l for l in out if l['through'] and l['part'] == number]
        if any(abs((row[0]['middle'] - l['row'][0]['middle']) @ l['seen']) < .001 and abs(row[0]['middle'][1] - l['row'][0]['middle'][1]) < .06 for l in plane) and not any(row is l['row'] for l in out):
            out.append({**plane[0], 'row': row, 'says': 'and %d more' % len(row), 'cost': (0, 0)})
    return doc, buffers, parts, out


# Backwards, but behind a lining, a wall or a gauge where nobody sees them (looked at in pictures).
OUT_OF_SIGHT = ('PANTRY/STO?GE', 'SPEEDRECORDER', 'CABI', 'CAB2')
# Signs of the ICF coaches that hung in the open, and how far away the wall is that they belong on: the names of the cabins of
# the 1A, just under the header of the doorway, and the numbers of the bays, beside the end of the partition. In the 2A, which has
# curtains, that end is free only above their rail.
ONTO_WALL = {'icf_1a': (.0425, .11, 0.), 'icf_sl': (.030, 0., -.444), 'icf_3a': (.030, 0., -.55), 'icf_2a': (.030, .176, -.55)}


def mend(path, doc, buffers, parts, lines):
    record = []
    for line in lines:
        part = parts[line['part']]
        primitive = part['primitive']
        mine = np.concatenate([p['mine'] for p in line['row']])
        index = stream(doc, buffers, primitive['indices'])
        order = index.reshape(-1, 3).copy()
        vertices = np.unique(order[mine]).astype(np.int64)
        others = np.ones(len(order), bool)
        others[mine] = False
        assert not np.isin(order[others], vertices).any(), 'A vertex shared with something that is no letter'
        users = [p for m in doc['meshes'] for p in m['primitives'] if p['attributes']['POSITION'] == primitive['attributes']['POSITION']]
        assert len(users) == 1 and sum(n.get('mesh') is not None and primitive in doc['meshes'][n['mesh']]['primitives'] for n in doc['nodes']) == 1, 'Drawn more than once'
        assert not (line['backwards'] and line['away'])
        # Mirrored along the line itself, about its middle, in the model's metres,
        right, up = frame(line['seen'])
        along = up if line['turn'] % 2 else right
        if line['away']:   # or through its own depth: the letters stay as they read, and turn their faces to the reader
            along = line['seen']
        where = part['position'][vertices]
        middle = ((where @ along).min() + (where @ along).max()) / 2
        turned = where - 2 * np.outer(where @ along - middle, along)
        if line['through']:   # right as it is, in the wrong place: put on the wall beside it
            turned = where + ONTO_WALL[path.stem]
        m = part['matrix']
        back = np.linalg.inv(m)
        stream(doc, buffers, primitive['attributes']['POSITION'])[vertices] = (turned @ back[:3, :3].T + back[:3, 3]).astype('<f4')
        if line['through']:
            record.append({'node': part['node'], 'material': part['material'], 'says': line['says'], 'moved': list(ONTO_WALL[path.stem]), 'triangles': len(mine), 'vertices': len(vertices),
                           'middle': np.round(where.mean(0), 3).tolist()})
            continue
        normals = stream(doc, buffers, primitive['attributes']['NORMAL'])
        world = normals[vertices].astype(float) @ back[:3, :3]
        world -= 2 * np.outer(world @ along, along)
        normals[vertices] = (world @ m[:3, :3]).astype('<f4')
        assert 'TANGENT' not in primitive['attributes']
        order[mine] = order[mine][:, [0, 2, 1]]
        index[:] = order.reshape(index.shape)
        record.append({'node': part['node'], 'material': part['material'], 'says': line['says'], 'faced_the_wall': line['away'], 'triangles': len(mine), 'vertices': len(vertices),
                       'middle': np.round(where.mean(0), 3).tolist(), 'along': np.round(along, 4).tolist()})
    doc.setdefault('extras', {}).setdefault('lettering', {'version': 1, 'turned': []})['turned'] += record
    # The box of a mended surface can only have changed by a hair, but it is part of the format.
    for line in lines:
        entry = doc['accessors'][parts[line['part']]['primitive']['attributes']['POSITION']]
        now = stream(doc, buffers, parts[line['part']]['primitive']['attributes']['POSITION'])
        entry['min'], entry['max'] = [float(v) for v in now.min(0)], [float(v) for v in now.max(0)]
    for entry, data in zip(doc['buffers'], buffers):
        if 'uri' in entry:
            target = path.parent / entry['uri']
            if target.read_bytes() != data:
                target.write_bytes(data)
    encoded = json.dumps(doc, separators=(',', ':')).encode()
    encoded += b' ' * (-len(encoded) % 4)
    tail = b''
    for entry, data in zip(doc['buffers'], buffers):
        if 'uri' not in entry:
            tail = struct.pack('<II', len(data), 0x004e4942) + bytes(data)
    path.write_bytes(struct.pack('<III', 0x46546c67, 2, 20 + len(encoded) + len(tail)) + struct.pack('<II', len(encoded), 0x4e4f534a) + encoded + tail)
    return record


def catalogue(done):
    path = ASSETS / 'manifest.json'
    listing = json.loads(path.read_text())
    for key, record in done.items():
        spec = listing[key]
        spec['output_sha256'] = hashlib.sha256((ASSETS / (key + '.glb')).read_bytes()).hexdigest()
        for entry in spec.get('dependencies', []):
            raw = (ASSETS / entry['uri']).read_bytes()
            entry.update(byteLength=len(raw), sha256=hashlib.sha256(raw).hexdigest())
        spec['lettering'] = {'version': 1, 'turned': [r['says'] for r in record]}
    path.write_text(json.dumps(listing, indent=2) + '\n', newline='\n')


if __name__ == '__main__':
    asked = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    if '--glyphs' in asked:
        write_glyphs()
        sys.exit(0)
    names = [a for a in asked if not a.startswith('--')]
    models = [p for folder in ('.', 'ported', 'cabs') for p in sorted((MODELS / folder).glob('*.glb')) if not p.name.startswith(('station_', 'palm'))]
    models = [p for p in models if not names or p.stem in names or any(n.endswith('*') and p.stem.startswith(n[:-1]) for n in names)]
    letters, done, bad = Letters(), {}, 0
    for path in models:
        started = time.monotonic()
        doc, buffers, parts, lines = read(path, letters)
        for line in lines:
            if line['backwards'] and line['says'] in OUT_OF_SIGHT and path.stem.startswith(('vb_', 'wap7')):
                line['backwards'], line['hidden'] = False, True
        wrong = [l for l in lines if l['backwards'] or l['away']]
        bad += len(wrong)
        for line in lines if '--list' in asked else wrong:
            part = parts[line['part']]
            print(('BACKWARDS' if line['backwards'] else 'READS') + (' FACE TO THE WALL' if line['away'] else ' HIDDEN' if line['hidden'] else ' FROM BEHIND, NO WALL' if line['through'] else ''), path.stem, repr(line['says']), 'turn', line['turn'], 'cost', *line['cost'], 'air %.3f %.3f' % tuple(line['air']),
                  part['material'], part['node'], np.round(np.mean([p['middle'] for p in line['row']], 0), 2).tolist(), 'to', np.round(line['seen'], 1).tolist(), flush=True)
        print('LETTERING', path.relative_to(MODELS).as_posix(), len(lines), 'lines,', sum(l['backwards'] for l in lines), 'backwards,', sum(l['away'] for l in lines), 'face to the wall, %.0f s' % (time.monotonic() - started), flush=True)
        if wrong and '--mend' in asked:
            done[path.stem] = mend(path, doc, buffers, parts, wrong)
            assert path.parent == ASSETS
    if done:
        catalogue(done)
    if bad and not done:
        sys.exit(1)
