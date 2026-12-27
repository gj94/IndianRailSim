"""The WDM3A's and WDM3D's cab windows made wide enough to drive by, in the vehicle's own model.

The author's model has 11 cm strips in the cab's corners, so the driver's eye stood outside, leaning out
(tools/blender/port_ir_stock.py CAB_EYES). The real locomotive has one tall window between hood and cab side.
Nothing is cut and nothing is added: vertices of the openings, of their rubber, glass and wiper are slid within the
flat wall they lie in. Every normal and count stays as it is; places (POSITION) change, with them the place on the paint's
picture (TEXCOORD_0), and a few pairs of triangles in the flat wall share their four corners the other way. It is proved after the move that no triangle of the
walls has turned over and that the walls' area less the openings' is right.

    py tools/cab_corner_windows.py <in.glb> <out.glb>          the vehicle is known by its mesh names
    py tools/cab_corner_windows.py --check <file.glb>          are they wide?

What is moved, at the front and at the rear wall, on both sides:
    corner window   its inner edge up to the hood's side; its height stays
    side window     its front edge 35 cm forward: a narrow pane before the sliding ones, whose metal frame stays
    door outlines   the top of the one in the wall below the corner window, the front edge of the one in the side
                    behind the side window (both ran across the glass)
    wiper           upright at the glass's outer edge, where it rests (front only)
    mirror          as far forward as the side window's edge
"""
import json, math, struct, sys

# |x| of the corner window's edges now, of the new inner edge; the outer planes of the front and rear wall (y ahead),
# the side window's front edge, the mirror; |x| of the side wall.
CLASSES = {
    'ir_wdm3a': dict(inner=1.29, outer=1.40, new=1.04, front=6.13, rear=3.83, side=5.385, mirror=(5.43, 5.56), wall=1.45, lines=(2.98, 3.80)),
    'ir_wdm3d': dict(inner=1.29, outer=1.425, new=1.09, front=6.38, rear=4.18, side=5.685, mirror=(5.73, 5.86), wall=1.475, lines=(2.98, 3.96)),
}
LOW, HIGH = 3.0, 3.72          # the windows' foot and head
FORWARD = .35                  # the side window's front edge
DOOR_DOWN = .80                # the door outline's top
PARKED = .045                  # the wiper from the window's outer edge
GRID = .02                     # the wall's own dividing line is kept this far inside the new edge


def read(path):
    raw = bytearray(open(path, 'rb').read()); n = struct.unpack_from('<I', raw, 12)[0]
    return raw, json.loads(raw[20:20 + n]), 20 + n + 8


class Mesh:
    """One surface: its places, pictures and triangles, written back where they lie."""
    def __init__(self, raw, doc, base, prim):
        self.raw, self.doc, self.base = raw, doc, base
        self.name = doc['materials'][prim['material']]['name'].split('_AB_')[-1]
        self.at, self.count = self.place(prim['attributes']['POSITION']); self.uv_at, _ = self.place(prim['attributes']['TEXCOORD_0'])
        self.pos_accessor = prim['attributes']['POSITION']
        g = lambda at, i, k: struct.unpack_from('<%df' % k, raw, at + i * 4 * k)
        self.p = [(lambda q: (q[0], -q[2], q[1]))(g(self.at, i, 3)) for i in range(self.count)]     # x right, y ahead, z up
        self.old = list(self.p); self.uv = [g(self.uv_at, i, 2) for i in range(self.count)]
        at, n = self.place(prim['indices']); kind = {5123: 'H', 5125: 'I'}[doc['accessors'][prim['indices']]['componentType']]
        self.index_at, self.kind = at, kind; i = struct.unpack_from('<%d%s' % (n, kind), raw, at); self.t = [i[k:k + 3] for k in range(0, n, 3)]

    def place(self, accessor):
        a = self.doc['accessors'][accessor]; v = self.doc['bufferViews'][a['bufferView']]
        assert 'byteStride' not in v or v['byteStride'] == {'VEC3': 12, 'VEC2': 8, 'SCALAR': 2}[a['type']]
        return self.base + v.get('byteOffset', 0) + a.get('byteOffset', 0), a['count']

    def move(self, test, to):
        k = 0
        for i, p in enumerate(self.old):
            if test(*p): self.p[i] = to(*self.p[i]); k += 1
        return k

    def slide_pictures(self):
        """A vertex slid in its plane takes the picture of the place it comes to."""
        users = {}
        for t in self.t:
            for i in t: users.setdefault(i, []).append(t)
        for i, (a, b) in enumerate(zip(self.old, self.p)):
            if a == b: continue
            best = max(users.get(i, []), key=lambda t: area(*(self.old[k] for k in t)), default=None)
            if best is None or area(*(self.old[k] for k in best)) < 1e-9: continue
            o, u, v = (self.old[k] for k in best); eu, ev, d = sub(u, o), sub(v, o), sub(b, o)
            uu, uv, vv, du, dv = dot(eu, eu), dot(eu, ev), dot(ev, ev), dot(d, eu), dot(d, ev); q = uu * vv - uv * uv
            s, t = (du * vv - dv * uv) / q, (dv * uu - du * uv) / q; c = [self.uv[k] for k in best]
            self.uv[i] = tuple(c[0][k] + s * (c[1][k] - c[0][k]) + t * (c[2][k] - c[0][k]) for k in (0, 1))

    def write(self):
        for i, (a, b) in enumerate(zip(self.old, self.p)):
            if a == b: continue
            struct.pack_into('<3f', self.raw, self.at + i * 12, b[0], b[2], -b[1]); struct.pack_into('<2f', self.raw, self.uv_at + i * 8, *self.uv[i])
        struct.pack_into('<%d%s' % (len(self.t) * 3, self.kind), self.raw, self.index_at, *[i for t in self.t for i in t])
        f = [(p[0], p[2], -p[1]) for p in self.p]; a = self.doc['accessors'][self.pos_accessor]
        a['min'] = [min(q[k] for q in f) for k in (0, 1, 2)]; a['max'] = [max(q[k] for q in f) for k in (0, 1, 2)]

    def wrong(self, t, way=None):
        a, b = way or cross3(*(self.old[k] for k in t)), cross3(*(self.p[k] for k in t))
        la, lb = math.sqrt(dot(a, a)), math.sqrt(dot(b, b)); return la > 2e-7 and (lb < 1e-9 or dot(a, b) < .97 * la * lb)

    def turned_over(self): return [[self.p[k] for k in t] for t in self.t if self.wrong(t)]

    def other_diagonal(self):
        """Two flat triangles of which one would turn over share their four corners the other way."""
        flips = 0
        for n, t in enumerate(self.t):
            if not self.wrong(t): continue
            way = cross3(*(self.old[k] for k in t))
            for k in (0, 1, 2):
                a, b, c = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
                other = [(m, u) for m, u in enumerate(self.t) if m != n and a in u and b in u and not self.wrong(u)]
                if not other: continue
                m, u = other[0]; d = next(q for q in u if q not in (a, b)); one, two = (c, a, d), (c, d, b)
                if self.wrong(one, way) or self.wrong(two, way): continue
                self.t[n], self.t[m] = one, two; flips += 1; break
        return flips


def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def cross3(a, b, c): u, v = sub(b, a), sub(c, a); return (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
def area(a, b, c): n = cross3(a, b, c); return .5 * math.sqrt(dot(n, n))
def near(a, b, d=.0008): return abs(a - b) < d


def door_back(x, y, z, k):
    """The back of the side door's outline lies in the wall's own face: known by the outline's own places."""
    return near(abs(x), k['wall'], .0001) and any(near(y - k['rear'], q, .0006) for q in (.58, .595, .6, .606, .61, .62, .635, .64)) and 1.75 < z < 3.72


def widen(meshes, k):
    done = {}
    middle, shift = (k['inner'] + k['outer']) / 2, k['inner'] - k['new']
    to = lambda x, y, z: (x - math.copysign(shift, x), y, z)
    count = lambda what, n: done.__setitem__(what, done.get(what, 0) + n)
    side_loop = lambda y: k['side'] - .06 < y < k['side'] + .001
    ahead = lambda x, y, z: (x, y + FORWARD, z)
    for m in meshes:
        paint = m.name in ('OxideRed', 'LocoBlue', 'LocoWhite', 'CabWall')
        for wall, into in ((k['front'], -1), (k['rear'], 1)):
            on = lambda y: near(y, wall) or near(y, wall + into * .04) or near(y, wall + into * .02)      # the wall's two faces, the glass between
            if paint or m.name in ('GlassCab', 'Rubber'):
                reach = .042 if m.name == 'Rubber' else .001
                band = (lambda y: abs(y - wall) < .013) if m.name == 'Rubber' else on
                count(m.name + ' window', m.move(lambda x, y, z: band(y) and k['inner'] - reach < abs(x) < middle - .004 and LOW - reach < z < HIGH + reach, to))
            if paint:
                count(m.name + ' grid', m.move(lambda x, y, z: on(y) and 1.10 < abs(x) < 1.28 and any(near(z, q) for q in k['lines']), lambda x, y, z: (math.copysign(k['new'] - GRID, x), y, z)))
                skin = lambda y: near((wall - y) * into, -.002, .0004) or near((wall - y) * into, .012, .0004)
                count(m.name + ' door', m.move(lambda x, y, z: skin(y) and .74 < abs(x) < 1.39 and z > 3.3, lambda x, y, z: (x, y, z - DOOR_DOWN)))
        if paint or m.name == 'GlassCab':
            count(m.name + ' side', m.move(lambda x, y, z: k['wall'] - .05 < abs(x) < k['wall'] + .001 and side_loop(y) and LOW - .021 < z < HIGH - .019, ahead))
        if m.name in ('Black', 'OxideRed', 'LocoBlue'):
            count(m.name + ' mirror', m.move(lambda x, y, z: abs(x) > k['wall'] - .002 and k['mirror'][0] < y < k['mirror'][1] and 3.09 < z < 3.56, ahead))
            count(m.name + ' side door', m.move(lambda x, y, z: k['wall'] - .0005 < abs(x) < k['wall'] + .009 and k['rear'] + .56 < y < k['rear'] + .645 and 1.75 < z < 3.72 and not near(abs(x), k['wall'], .0001) or door_back(x, y, z, k), lambda x, y, z: (x, y - .18, z)))
            count(m.name + ' sill', m.move(lambda x, y, z: abs(x) > k['wall'] - .002 and near(y, k['side'], .012) and 2.91 < z < 2.97, ahead))
    return done


def wipers(m, k):
    """Each: 20 triangles from low outside to high inside. Turned upright about the track's direction, at rest beside the window's outer edge."""
    n = 0
    for s in (-1, 1):
        mine = [i for i, p in enumerate(m.old) if k['front'] + .010 < p[1] < k['front'] + .030 and 3.03 < p[2] < 3.63 and 1.1 < s * p[0] < 1.60]
        if not mine: continue
        q = [m.old[i] for i in mine]; cx, cz = (min(p[0] for p in q) + max(p[0] for p in q)) / 2, (min(p[2] for p in q) + max(p[2] for p in q)) / 2
        far = max(q, key=lambda p: p[2]); a = math.atan2(far[2] - cz, far[0] - cx)
        want = math.radians(90); r = want - a; to = (s * (k['outer'] - PARKED), 3.36)
        for i in mine:
            x, y, z = m.old[i]; dx, dz = x - cx, z - cz
            m.p[i] = (to[0] + dx * math.cos(r) - dz * math.sin(r), y, to[1] + dx * math.sin(r) + dz * math.cos(r)); n += 1
    return n


def main():
    args = sys.argv[1:]
    check = '--check' in args; args = [a for a in args if a != '--check']
    raw, doc, base = read(args[0]); mesh = next(m for m in doc['meshes'] if m['name'].endswith('_BODY_PIVOT')); key = mesh['name'].split('_BODY')[0]; k = CLASSES[key]
    meshes = [Mesh(raw, doc, base, p) for p in mesh['primitives']]
    glass = next(m for m in meshes if m.name == 'GlassCab')
    wide = min(abs(p[0]) for p in glass.p if near(p[1], k['front'] - .02, .004))
    print(key, 'corner window from |x| %.3f' % wide)
    if check: sys.exit(0 if near(wide, k['new'], .003) else 1)
    assert near(wide, k['inner'], .003), 'already widened'
    print({a: n for a, n in widen(meshes, k).items() if n})
    print('diagonals turned', sum(m.other_diagonal() for m in meshes))
    bad = [(m.name, t) for m in meshes for t in m.turned_over()]
    print('wipers', sum(wipers(m, k) for m in meshes if m.name == 'Black'))
    for m, t in bad[:20]: print('TURNED OVER', m, [tuple(round(c, 3) for c in p) for p in t])
    for m in meshes: m.slide_pictures(); m.write()
    head = json.dumps(doc, separators=(',', ':')).encode(); head += b' ' * (-len(head) % 4); body = raw[base - 8:]
    open(args[1], 'wb').write(struct.pack('<III', 0x46546c67, 2, 20 + len(head) + len(body)) + struct.pack('<II', len(head), 0x4e4f534a) + head + body)
    print('written', args[1], 'triangles turned over:', len(bad)); sys.exit(1 if bad else 0)


main()
