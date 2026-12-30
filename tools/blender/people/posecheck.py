"""Does somebody's skin touch what it should? Skins a body with every moment of the poses, as the shader does, and measures.

  blender's python tools/blender/people/posecheck.py --data=<folder of poses.bin, poses.json, grey_M.glb ..> [--sex=MWC] [--clips=sit]
For a sitting clip: how far the back is from the backrest (at the hips, the loins, the blades, the back of the head), how deep
the seat is pressed, the soles above the floor, hands into or above the thighs, hands into the trunk. Metres; - means into it.
"""
import sys, json, struct
from pathlib import Path
import numpy as np
BACKREST = .16; CUSHION = .455       # (tools/measure_seats.gd has the same two)

def glb(path):
    raw = Path(path).read_bytes(); n = struct.unpack('<I', raw[12:16])[0]; g = json.loads(raw[20:20 + n]); b = raw[28 + n:]
    def acc(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; t = {5126: 'f4', 5121: 'u1', 5123: 'u2', 5125: 'u4'}[a['componentType']]; k = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
        off = v.get('byteOffset', 0) + a.get('byteOffset', 0); w = np.dtype(t).itemsize * k; st = v.get('byteStride', w)
        d = np.frombuffer(b, np.uint8, count=st * (a['count'] - 1) + w, offset=off); d = np.lib.stride_tricks.as_strided(d, (a['count'], w), (st, 1)).copy(); r = np.frombuffer(d.tobytes(), '<' + t).reshape(a['count'], k)
        return r / {'u1': 255, 'u2': 65535}[t] if a.get('normalized') else r
    p = g['meshes'][0]['primitives'][0]['attributes']; return acc(p['POSITION']).astype(float), acc(p['JOINTS_0']).astype(int), acc(p['WEIGHTS_0']).astype(float)
def qrot(q, v): u = 2 * np.cross(q[..., :3], v); return v + q[..., 3:4] * u + np.cross(q[..., :3], u)
def qmul(a, b): return np.concatenate([a[..., 3:4] * b[..., :3] + b[..., 3:4] * a[..., :3] + np.cross(a[..., :3], b[..., :3]), a[..., 3:4] * b[..., 3:4] - np.sum(a[..., :3] * b[..., :3], -1, keepdims=True)], -1)

class Skin:
    def __init__(self, data, sex, sit):
        self.info = json.loads((Path(data) / 'poses.json').read_text()); self.b = self.info['bodies'][sex.lower()]; self.names = self.info['bones']
        self.rows = np.fromfile(Path(data) / 'poses.bin', '<f4').reshape(self.info['rows'], len(self.names), 2, 4)
        self.v, self.j, self.w = glb(Path(data) / ('grey_%s%s.glb' % (sex, '_sit' if sit else ''))); self.rest = np.array(self.b['sit_joints' if sit else 'joints']); self.sit = sit; self.over = np.array(self.info['over_chest'], bool)
        self.part = np.array(self.names)[self.j[np.arange(len(self.j)), self.w.argmax(1)]]
    def bones(self, row):
        q = self.rows[row, :, 0].astype(float).copy(); p = self.rows[row, :, 1, :3].astype(float).copy(); c = self.names.index('chest'); o = self.over
        p[o] = p[c] + qrot(np.repeat(q[c][None], o.sum(), 0), p[o]); q[o] = qmul(np.repeat(q[c][None], o.sum(), 0), q[o]); at = p.copy()
        if self.sit:
            for n, t in self.b['sit_turns'].items(): i = self.names.index(n); t = np.array(t); q[i] = qmul(q[i], np.array([-t[0], -t[1], -t[2], t[3]]))
        return q, p
    def pose(self, row):
        q, p = self.bones(row); r = np.zeros_like(self.v)
        for k in range(4): b = self.j[:, k]; r += self.w[:, k:k + 1] * (p[b] + qrot(q[b], self.v - self.rest[b]))
        return r, p

def starts(part, *n): return np.array([x.startswith(n) for x in part])
def main():
    a = dict(x[2:].split('=', 1) for x in sys.argv[1:] if '=' in x); data = a.get('data', '.')
    for sex in a.get('sex', 'MW'):
        s = Skin(data, sex, True); hy, hz = s.info['bodies'][sex.lower()]['sit_joints'][s.names.index('thigh_L')][1:3]
        trunk = starts(s.part, 'pelvis', 'spine', 'chest'); head = starts(s.part, 'head', 'neck'); hand = {x: starts(s.part, 'hand_' + x, *[f + k + '_' + x for f in ('thumb', 'index', 'middle', 'ring', 'little') for k in '123']) for x in 'LR'}; sole = starts(s.part, 'foot', 'toe'); under = starts(s.part, 'pelvis', 'thigh')
        print('%s  hips at y %.3f z %.3f' % (sex, hy, hz)); print('  %-14s| backrest: hips loins blades head | seat  | soles L R    | over the thigh L R | to the trunk L R | arm lowest L R | head aside' % 'clip')
        for c in s.b['clips']:
            if not c['name'].startswith(a.get('clips', 'sit')) or not c['name'].startswith('sit'): continue
            got = []
            for f in range(0, c['frames'], max(1, c['frames'] // 8)):
                v, p = s.pose(c['row'] + f); t = v[trunk]; plane = hz + BACKREST; h = lambda lo, hi, m=t: plane - m[(m[:, 1] > hy + lo) & (m[:, 1] < hy + hi)][:, 2].max(); g = lambda n: p[s.names.index(n)]
                row = [h(-.05, .08), h(.12, .22), h(.33, .45), plane - v[head][:, 2].max(), v[under & (v[:, 2] > hz - .12)][:, 1].min() - CUSHION]
                row += [v[starts(s.part, 'foot_' + k, 'toe_' + k)][:, 1].min() for k in 'LR']
                for x in 'LR':      # palm and fingers over the surface of the nearer thigh; and from the trunk's axis
                    m = v[hand[x]]; best = []
                    for y in 'LR':
                        a0, d = g('thigh_' + y), g('shin_' + y) - g('thigh_' + y); u = np.clip((m - a0) @ d / (d @ d), 0, 1); best.append(np.linalg.norm(m - a0 - u[:, None] * d, axis=1) - (.088 + (.062 - .088) * u))
                    row.append(np.minimum(*best).min())
                for x in 'LR':
                    m = v[hand[x]]; lo, hi = g('pelvis'), g('chest'); d = hi - lo; u = np.clip((m - lo) @ d / (d @ d), 0, 1.3); off = m - lo - u[:, None] * d; wide = .15 if sex == 'M' else .13; row.append((np.sqrt((off[:, 0] / wide) ** 2 + (off[:, 2] / .115) ** 2) - 1).min() * .115)
                row += [v[starts(s.part, 'fore_' + k, 'fore2_' + k, 'arm2_' + k, 'hand_' + k)][:, 1].min() for k in 'LR'] + [np.abs(v[head][:, 0]).max()]; got.append(row)
            m = np.median(got, 0); print('  %-14s|        %5.2f %5.2f  %5.2f %5.2f | %5.3f | %5.3f %5.3f |    %5.3f %5.3f     | %5.2f %5.2f | %5.3f %5.3f | %4.2f' % ((c['name'],) + tuple(m)))
if __name__ == '__main__': main()
