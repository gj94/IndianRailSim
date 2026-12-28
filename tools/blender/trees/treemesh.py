"""Triangles for the trees, kept as numpy arrays and written as a plain file that tools/build_trees.gd turns
into meshes. y is up, metres. Vertex colour: rgb a tint (0.5 leaves the map as it is), a the light that
reaches the place (1 open, 0 none)."""
import json
import struct
import numpy as np


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


class Mesh:
    def __init__(self):
        self.parts = {}

    def _part(self, name):
        return self.parts.setdefault(name, dict(p=[], n=[], t=[], uv=[], c=[], i=[], count=0))

    def grid(self, surface, points, uv, colour, flip=False, normal=None):
        """points (rows, cols, 3), uv (rows, cols, 2), colour (rows, cols, 4) or one colour."""
        P = np.asarray(points, float)
        UV = np.asarray(uv, float)
        r, c = P.shape[:2]
        C = np.broadcast_to(np.asarray(colour, float), (r, c, 4))
        du = np.gradient(P, axis=1)
        dv = np.gradient(P, axis=0)
        u_step = np.gradient(UV[..., 0], axis=1)
        v_step = np.gradient(UV[..., 1], axis=0)
        if normal is None:
            N = unit(np.cross(du, dv))
            if flip:
                N = -N
        else:
            N = unit(np.broadcast_to(normal, P.shape))
        tangent = du * np.sign(u_step)[..., None]
        T = unit(tangent - N * (tangent * N).sum(-1, keepdims=True))
        up = -dv * np.sign(v_step)[..., None]  # the picture's up
        w = np.sign((np.cross(N, T) * up).sum(-1))
        w[w == 0] = 1
        part = self._part(surface)
        base = part['count']
        idx = np.arange(r * c).reshape(r, c) + base
        a, b, d, e = idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, 1:].ravel(), idx[1:, :-1].ravel()
        # clockwise seen from the front, as Godot has it
        front = np.stack([a, d, b, a, e, d], -1) if not flip else np.stack([a, b, d, a, d, e], -1)
        # whichever way the picture lies, the winding follows the normal
        part['p'].append(P.reshape(-1, 3)); part['n'].append(N.reshape(-1, 3))
        part['t'].append(np.concatenate([T.reshape(-1, 3), w.reshape(-1, 1)], 1))
        part['uv'].append(UV.reshape(-1, 2)); part['c'].append(C.reshape(-1, 4))
        part['i'].append(front.reshape(-1)); part['count'] += r * c

    def tube(self, surface, path, radii, sides, uv_rect, colour, v_scale=None, cap=False, start=0.0):
        """A round stem along `path`; uv_rect u0, u1, v0, v1 (or v by length / v_scale)."""
        path = np.asarray(path, float)
        radii = np.asarray(radii, float)
        tangent = unit(np.gradient(path, axis=0))
        side = np.array([1.0, 0, 0]) if abs(tangent[0][0]) < .9 else np.array([0, 0, 1.0])
        rows, uv = [], []
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
        u0, u1, v0, v1 = uv_rect
        for k in range(len(path)):
            side = unit(side - tangent[k] * np.dot(side, tangent[k]))
            other = np.cross(tangent[k], side)
            a = np.linspace(0, 2 * np.pi, sides + 1)
            rows.append(path[k] + radii[k] * (np.cos(a)[:, None] * side + np.sin(a)[:, None] * other))
            v = v1 - (run[k] / v_scale) if v_scale else v1 + (v0 - v1) * run[k] / max(run[-1], 1e-6)
            uv.append(np.stack([np.linspace(u0, u1, sides + 1), np.full(sides + 1, v + start)], -1))
        P = np.array(rows)
        C = np.asarray(colour, float)
        if C.ndim == 2:
            C = np.repeat(C[:, None], sides + 1, 1)
        N = unit(P - path[:, None])
        self.grid(surface, P, np.array(uv), C, normal=N, flip=True)

    def ball(self, surface, centre, radius, rings, sides, uv_rect, colour, axis=(0, 1, 0), long=1.15):
        u0, u1, v0, v1 = uv_rect
        lat = np.linspace(0, np.pi, rings + 1)
        lon = np.linspace(0, 2 * np.pi, sides + 1)
        n = np.stack([np.sin(lat)[:, None] * np.cos(lon), np.repeat(np.cos(lat)[:, None], sides + 1, 1), np.sin(lat)[:, None] * np.sin(lon)], -1)
        y = unit(axis); x = unit(np.cross(y, [.31, .2, .9])); z = np.cross(x, y)
        n = n[..., :1] * x + n[..., 1:2] * y * long + n[..., 2:] * z
        uv = np.stack(np.broadcast_arrays(np.linspace(u0, u1, sides + 1)[None], np.linspace(v0, v1, rings + 1)[:, None]), -1)
        self.grid(surface, np.asarray(centre) + n * radius, uv, colour, normal=unit(n), flip=False)

    def triangles(self):
        return sum(sum(len(i) for i in p['i']) // 3 for p in self.parts.values())

    def bounds(self):
        p = np.concatenate([np.concatenate(x['p']) for x in self.parts.values()])
        return p.min(0), p.max(0)

    def fix_winding(self):
        """Every triangle clockwise as seen from the side its normal points to."""
        for part in self.parts.values():
            p = np.concatenate(part['p']); n = np.concatenate(part['n'])
            i = np.concatenate(part['i']).reshape(-1, 3)
            a, b, c = p[i[:, 0]], p[i[:, 1]], p[i[:, 2]]
            face = np.cross(b - a, c - a)
            wrong = (face * n[i].sum(1)).sum(1) > 0  # counter-clockwise from the front
            i[wrong] = i[wrong][:, ::-1]
            area = np.linalg.norm(face, axis=1)
            part['i'] = [i[area > 1e-9].reshape(-1)]

    def write(self, path, plain=()):
        self.fix_winding()
        head, blob = [], b''
        for name, part in self.parts.items():
            p = np.concatenate(part['p']).astype('<f4')
            i = np.concatenate(part['i']).astype('<i4')
            arrays = [p.tobytes()]
            if name not in plain:
                arrays += [np.concatenate(part[k]).astype('<f4').tobytes() for k in ['n', 't', 'uv', 'c']]
            arrays.append(i.tobytes())
            head.append(dict(name=name, vertices=len(p), indices=len(i), plain=name in plain))
            blob += b''.join(arrays)
        h = json.dumps(dict(surfaces=head)).encode()
        h += b' ' * (-len(h) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<I', len(h)) + h + blob)
