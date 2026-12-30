"""Posing the skeleton of skeleton.py with numbers: joints, reaching hands and feet, cloth over legs.
Plain numpy (Blender's own python.exe has it); no Blender needed. Used by poses.py.

Everything here is in the game's axes: metres, Y up, the person faces -Z, their right is +X.
A pose is {turn: quaternion (w x y z) of every bone against the STAND bind pose, at: place of its joint}.
"""
import json, math
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
FINGERS = ['thumb', 'index', 'middle', 'ring', 'little']

def _bones():      # (as skeleton.py; a test in tests/test_people_models.gd compares names through poses.json)
    out = [('pelvis', None), ('spine1', 'pelvis'), ('spine2', 'spine1'), ('chest', 'spine2'), ('neck', 'chest'), ('head', 'neck'),
           ('jaw', 'head'), ('eye_L', 'head'), ('eye_R', 'head'), ('lid_L', 'head'), ('lid_R', 'head')]
    for s in 'LR':
        out += [('clav_' + s, 'chest'), ('arm_' + s, 'clav_' + s), ('arm2_' + s, 'arm_' + s), ('fore_' + s, 'arm2_' + s), ('fore2_' + s, 'fore_' + s), ('hand_' + s, 'fore2_' + s)]
        for f in FINGERS:
            for k in (1, 2, 3): out.append(('%s%d_%s' % (f, k, s), 'hand_' + s if k == 1 else '%s%d_%s' % (f, k - 1, s)))
    for s in 'LR': out += [('thigh_' + s, 'pelvis'), ('shin_' + s, 'thigh_' + s), ('foot_' + s, 'shin_' + s), ('toe_' + s, 'foot_' + s)]
    for c in range(8):
        for r in range(3): out.append(('skirt%d_%d' % (c, r), 'pelvis' if r == 0 else 'skirt%d_%d' % (c, r - 1)))
    return out + [('pallu1', 'chest'), ('pallu2', 'pallu1'), ('pallu3', 'pallu2'), ('hair1', 'head'), ('hair2', 'hair1'), ('hair3', 'hair2'),
                  ('prop_R', 'hand_R'), ('prop_L', 'hand_L'), ('prop_lap', 'pelvis')]
BONES = _bones(); NAMES = [b[0] for b in BONES]; INDEX = {n: i for i, n in enumerate(NAMES)}; PARENT = dict(BONES)
MAIN = [b for b in BONES if not b[0].startswith(('thumb', 'index', 'middle', 'ring', 'little', 'skirt', 'eye', 'lid', 'jaw', 'pallu', 'hair', 'prop'))]
SIDE = {'L': -1.0, 'R': 1.0}

def V(*a): return np.array(a, float)
def unit(v): v = np.asarray(v, float); return v / max(math.sqrt(float(np.dot(v, v))), 1e-9)
def cross(a, b):
    a0, a1, a2 = float(a[0]), float(a[1]), float(a[2]); b0, b1, b2 = float(b[0]), float(b[1]), float(b[2])
    return np.array([a1*b2 - a2*b1, a2*b0 - a0*b2, a0*b1 - a1*b0])
def qmul(a, b):
    w, x, y, z = a.tolist(); W, X, Y, Z = b.tolist()
    return np.array([w*W - x*X - y*Y - z*Z, w*X + x*W + y*Z - z*Y, w*Y - x*Z + y*W + z*X, w*Z + x*Y - y*X + z*W])
def conj(q): return np.array([q[0], -q[1], -q[2], -q[3]])
def rot(q, v):
    w, x, y, z = q.tolist(); a, b, c = float(v[0]), float(v[1]), float(v[2])
    i = 2*(y*c - z*b); j = 2*(z*a - x*c); k = 2*(x*b - y*a)
    return np.array([a + w*i + y*k - z*j, b + w*j + z*i - x*k, c + w*k + x*j - y*i])
def about(axis, angle): a = unit(axis) * math.sin(angle / 2); return np.array([math.cos(angle / 2), a[0], a[1], a[2]])
def slerp(a, b, t):
    d = float(np.dot(a, b))
    if d < 0: b = -b; d = -d
    if d > .9995: return unit(a + (b - a) * t)
    h = math.acos(d); return (a * math.sin((1 - t) * h) + b * math.sin(t * h)) / math.sin(h)
def frame(a0, b0, a1, b1):
    """The turn that takes direction a0 to a1 and (as near as may be) b0 to b1."""
    def base(a, b):
        x = unit(a); z = unit(cross(x, b)); return np.stack([x, cross(z, x), z], 1)
    m = base(a1, b1) @ base(a0, b0).T; return from_matrix(m)
def from_matrix(m):
    t = np.trace(m)
    if t > 0: s = math.sqrt(t + 1) * 2; q = [s / 4, (m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s]
    else:
        i = int(np.argmax(np.diag(m))); j = (i + 1) % 3; k = (i + 2) % 3; s = math.sqrt(max(1 + m[i, i] - m[j, j] - m[k, k], 1e-12)) * 2
        q = [0, 0, 0, 0]; q[0] = (m[k, j] - m[j, k]) / s; q[i + 1] = s / 4; q[j + 1] = (m[j, i] + m[i, j]) / s; q[k + 1] = (m[k, i] + m[i, k]) / s
    return unit(np.array(q))
def swing(a, b):
    """The least turn from direction a to b."""
    a = unit(a); b = unit(b); d = float(np.dot(a, b))
    if d < -.9999: return about(V(1, 0, 0), math.pi)
    return unit(np.concatenate([[1 + d], cross(a, b)]))
def twist_of(q, axis):
    """How far q turns about `axis` (its twist)."""
    return 2 * math.atan2(float(np.dot(q[1:], unit(axis))), q[0])
def wrap(a): return (a + math.pi) % math.tau - math.pi
def smooth(a, b, x): t = min(1.0, max(0.0, (x - a) / (b - a))); return t * t * (3 - 2 * t)
def mix(a, b, t): return a + (b - a) * t
def noise(t, seed, period, parts=((1, .6), (2, .3), (3, .18))):
    """A slow irregular -1..1 that comes round after `period`."""
    r = np.random.RandomState(seed); return sum(a * math.sin(math.tau * (k * t / period + r.rand())) for k, a in parts)

class Body:
    """The measures of M, W or C and what a hand or a foot looks like in the bind pose."""
    def __init__(self, sex):
        raw = json.loads((HERE / 'skeleton.json').read_text())[sex]['joints']
        self.sex = sex; self.rest = {n: V(-raw[n][0], raw[n][2], raw[n][1]) for n in NAMES}; r = self.rest
        self.hip_y = (r['thigh_L'][1] + r['thigh_R'][1]) / 2; self.hip_z = r['thigh_L'][2]
        self.thigh = np.linalg.norm(r['shin_L'] - r['thigh_L']); self.shin = np.linalg.norm(r['foot_L'] - r['shin_L']); self.ankle = r['foot_L'][1]
        self.upper = np.linalg.norm(r['fore_L'] - r['arm_L']); self.fore = np.linalg.norm(r['hand_L'] - r['fore_L'])
        self.palm = {}; self.point = {}; self.grip = {}; self.hinge = {}; self.flex = {}
        for s in 'LR':
            h = r['hand_' + s]; i, m, l = r['index1_' + s], r['middle1_' + s], r['little1_' + s]
            n = unit(cross(i - h, l - h)) * (1 if s == 'R' else -1)
            if n[0] * SIDE[s] > 0: n = -n          # palms face the thighs in the bind pose
            self.palm[s] = n; self.point[s] = unit(m - h); self.grip[s] = h + (m - h) * .72 + n * .022
            self.hinge[s] = unit(cross(r['fore_' + s] - r['arm_' + s], h - r['fore_' + s]))
            for f in FINGERS:
                for k in (1, 2, 3):
                    a = r['%s%d_%s' % (f, k, s)]; b = r['%s%d_%s' % (f, k + 1, s)] if k < 3 else a + (a - r['%s2_%s' % (f, s)])
                    if f == 'thumb':
                        to = (r['middle1_' + s] * .6 + r['index1_' + s] * .4 + n * .035) - a
                        self.flex['%s%d_%s' % (f, k, s)] = unit(cross(b - a, to))
                    else: self.flex['%s%d_%s' % (f, k, s)] = unit(cross(b - a, n))

class Pose:
    """Build one: set the pelvis, bend spine and head, then reach with hands and feet. `done()` gives (turns, places)."""
    def __init__(self, body, hips=None):
        self.b = body; self.local = {n: V(1, 0, 0, 0) for n in NAMES}; self._turn = {}; self._at = {}; self.dirty = True
        self.root = V(0, 0, 0) if hips is None else V(hips[0], hips[1] - body.hip_y, hips[2] - body.hip_z)      # (hips: where the middle of the hip joints is)
        self.tilt = V(1, 0, 0, 0); self.set = {}
    # ---- the trunk (angles in radians: forward, to their right, turning to their right)
    def pelvis(self, pitch=0, roll=0, yaw=0):
        self.tilt = _ypr(yaw, pitch, roll); self.refresh(); return self
    def spine(self, bend=0, side=0, turn=0, share=(.38, .34, .28)):
        for n, k in zip(('spine1', 'spine2', 'chest'), share): self.local[n] = _ypr(turn * k, bend * k, side * k)
        self.refresh(); return self
    def look(self, turn=0, down=0, tilt=0, neck=.45):
        self.local['neck'] = _ypr(turn * neck, down * neck, tilt * neck); self.local['head'] = _ypr(turn * (1 - neck), down * (1 - neck), tilt * (1 - neck))
        self.refresh(); return self
    def look_level(self, turn=0, down=0, tilt=0, neck=.45):
        """The head as seen in the world, whatever the trunk does (turn against the pelvis)."""
        self.refresh(); chest = self.turn['chest']; want = _ypr(turn, down, tilt); rel = qmul(conj(chest), want)
        half = slerp(V(1, 0, 0, 0), rel, neck); self.local['neck'] = half; self.local['head'] = qmul(conj(half), rel); self.refresh(); return self
    def shoulders(self, side, up=0, forward=0):
        s = SIDE[side]; self.local['clav_' + side] = qmul(about(V(0, 0, 1), up * s), about(V(0, 1, 0), forward * s)); self.refresh(); return self
    # ---- arms
    def hand(self, side, at, fingers, palm, elbow, curl=None, grip=True, wrist=1.0):
        """Palm of `side` at a place, fingers pointing and palm facing as given, elbow towards the direction `elbow`."""
        self.refresh(); b = self.b; s = side
        q_hand = frame(b.point[s], b.palm[s], unit(fingers), unit(palm))
        wr = np.asarray(at, float) - rot(q_hand, b.grip[s] - b.rest['hand_' + s]) if grip else np.asarray(at, float)
        sh = self.at['arm_' + s]; d = wr - sh; reach = np.linalg.norm(d); most = (b.upper + b.fore) * .995
        self.short = max(0.0, reach - most)
        if reach > most: d *= most / reach; wr = sh + d; reach = most
        a = (b.upper ** 2 - b.fore ** 2 + reach ** 2) / (2 * reach); hgt = math.sqrt(max(b.upper ** 2 - a * a, 1e-8))
        pole = np.asarray(elbow, float); u = unit(d); pole = unit(pole - u * np.dot(pole, u)); el = sh + u * a + pole * hgt
        self._arm(s, el - sh, wr - el, q_hand)
        if curl is not None: self.curl(s, curl)
        self.refresh(); return self
    def arm(self, side, upper, fore, twist=0.0, bend=0.0, curl=None):
        """Arm by directions of upper arm and forearm; the hand goes on along the forearm (twist: palm turned about it, bend: towards the palm)."""
        self.refresh(); b = self.b; s = side; up = unit(upper); fo = unit(fore)
        hinge = cross(up, fo); hinge = unit(hinge) if np.linalg.norm(hinge) > .02 else self._hinge_guess(s, up)
        q_fore = frame(b.rest['hand_' + s] - b.rest['fore_' + s], b.hinge[s], fo, hinge)
        q_hand = qmul(about(fo, twist * SIDE[s]), q_fore)
        if bend: q_hand = qmul(about(cross(rot(q_hand, b.point[s]), rot(q_hand, b.palm[s])), bend), q_hand)
        self._arm(s, up, fo, q_hand, hinge)
        if curl is not None: self.curl(s, curl)
        self.refresh(); return self
    def _hinge_guess(self, s, up): return rot(swing(self.b.rest['fore_' + s] - self.b.rest['arm_' + s], up), self.b.hinge[s])
    def _arm(self, s, upper, fore, q_hand, hinge=None):
        b = self.b; r = b.rest; a0 = r['fore_' + s] - r['arm_' + s]; f0 = r['hand_' + s] - r['fore_' + s]
        if hinge is None:
            hinge = cross(upper, fore); hinge = unit(hinge) if np.linalg.norm(hinge) > 1e-3 * np.linalg.norm(upper) else self._hinge_guess(s, unit(upper))
        q_up = frame(a0, b.hinge[s], upper, hinge); q_fo = frame(f0, b.hinge[s], fore, hinge)
        # The upper arm's turn about itself comes in along its length; the hand's along the forearm.
        base = qmul(swing(rot(self.turn['clav_' + s], a0), upper), self.turn['clav_' + s])
        tw = wrap(twist_of(qmul(q_up, conj(base)), upper)); q_first = qmul(about(upper, tw * .45), base)
        th = wrap(twist_of(qmul(q_hand, conj(q_fo)), fore)); q_f1 = qmul(about(fore, th * .22), q_fo); q_f2 = qmul(about(fore, th * .72), q_fo)
        self.twist = getattr(self, 'twist', {}); self.twist[s] = (tw, th)
        for n, q in (('arm_', q_first), ('arm2_', q_up), ('fore_', q_f1), ('fore2_', q_f2), ('hand_', q_hand)): self.set[n + s] = q
    def curl(self, side, c, spread=0.0):
        """How far the fingers are bent: a number, or {finger: angle or (three angles)}; 'all' for those not named."""
        c = c if isinstance(c, dict) else {'all': c}
        for f in FINGERS:
            v = c.get(f, c.get('all', 0.0)); v = v if isinstance(v, (tuple, list)) else (v * .85, v, v * .75)
            for k in (1, 2, 3): self.local['%s%d_%s' % (f, k, side)] = about(self.b.flex['%s%d_%s' % (f, k, side)], v[k - 1])
        self.refresh(); return self
    # ---- legs
    def foot(self, side, at, pitch=0, yaw=0, knee=None, roll=0, toes=0):
        """Ankle of `side` at a place; foot turned out by `yaw`, toes up by `pitch`; knee towards the direction `knee`."""
        self.refresh(); b = self.b; s = side; h = self.at['thigh_' + s]; d = np.asarray(at, float) - h; reach = np.linalg.norm(d); most = (b.thigh + b.shin) * .9995
        if reach > most: d *= most / reach; reach = most
        a = (b.thigh ** 2 - b.shin ** 2 + reach ** 2) / (2 * reach); hgt = math.sqrt(max(b.thigh ** 2 - a * a, 0))
        pole = V(0, 0, -1) if knee is None else np.asarray(knee, float); u = unit(d); pole = unit(pole - u * np.dot(pole, u)); kn = h + u * a + pole * hgt
        hinge = unit(cross(pole, u)) * 1.0
        if hinge[0] < 0: hinge = -hinge
        t0 = b.rest['shin_' + s] - b.rest['thigh_' + s]; s0 = b.rest['foot_' + s] - b.rest['shin_' + s]
        self.set['thigh_' + s] = frame(t0, V(1, 0, 0), kn - h, hinge); self.set['shin_' + s] = frame(s0, V(1, 0, 0), h + d - kn, hinge)
        self.set['foot_' + s] = _ypr(yaw * SIDE[s], -pitch, roll * SIDE[s])
        self.local['toe_' + s] = about(V(1, 0, 0), toes); self.refresh(); return self
    # ---- putting together
    def refresh(self): self.dirty = True
    @property
    def turn(self):
        if self.dirty: self.work(MAIN)
        return self._turn
    @property
    def at(self):
        if self.dirty: self.work(MAIN)
        return self._at
    def work(self, bones):
        r = self.b.rest; T = self._turn; A = self._at; self.dirty = False
        for n, p in bones:
            if p is None: T[n] = self.tilt; hip = V(0, self.b.hip_y, self.b.hip_z); A[n] = hip + self.root + rot(self.tilt, r[n] - hip); continue
            A[n] = A[p] + rot(T[p], r[n] - r[p])
            T[n] = self.set[n] if n in self.set else qmul(T[p], self.local[n])
    def thigh_top(self, side, along, across=0.0, over=.075):
        """A place on the upper side of a thigh: 0 hip .. 1 knee, `across` to the person's right."""
        a, k = self.at['thigh_' + side], self.at['shin_' + side]; d = k - a; right = unit(cross(d, V(0, 1, 0))); up = cross(right, unit(d))
        return a + d * along + right * across + up * over
    def done(self):
        self.work(BONES); return np.array([self._turn[n] for n in NAMES]), np.array([self._at[n] for n in NAMES])

def _ypr(turn, bend, side):
    """turn: to their right, bend: forward, side: leaning to their right."""
    return qmul(about(V(0, 1, 0), -turn), qmul(about(V(0, 0, 1), -side), about(V(1, 0, 0), -bend)))
ypr = _ypr

# ---------------------------------------------------------------- hanging cloth
def leg_points(turn, at, body, side, y):
    """Where the leg is at height y: (x, z, radius)."""
    h, k, a = (at[INDEX[n + side]] for n in ('thigh_', 'shin_', 'foot_'))
    w = 1.0 if body.sex != 'W' else 1.04
    if y >= k[1]: t = (h[1] - y) / max(h[1] - k[1], .05); p = h + (k - h) * min(max(t, 0), 1); return p[0], p[2], mix(.088, .062, min(max(t, 0), 1)) * w
    t = min(max((k[1] - y) / max(k[1] - a[1], .05), 0), 1.0); p = k + (a - k) * t; calf = .014 + .016 * math.sin(math.pi * min(t / .6, 1)) if t < .6 else .014 * (1 - t) / .4      # (the calf is behind the bone)
    lean = min(np.linalg.norm(a - k) / max(k[1] - a[1], .05), 1.5)      # (a leaning leg is thicker in a level cut)
    return p[0], p[2] + calf * lean, mix(.064, .048, t) * w * lean

def legs_below(turn, at, body, above, y):
    """The legs from height `above` down to y, as the cloth at y must go round them: [(x, z, radius)]. (Cloth runs straight
    between two rows, so a calf can still stand out half way: outfits have no leg inside a closed skirt above the lower
    calf. Driving the hem out until nothing could come through made a ball gown of a mundu.)"""
    return [leg_points(turn, at, body, s, above + (y - above) * u) for s in 'LR' for u in (.7, 1.0)]

def far_out(turn, at, body, prev, y, d, room):
    """How far out along d the cloth must be at y so that it, straight from `prev` down, passes the legs half way too (saris: a
    calf leaning back stands out there)."""
    start = float(np.dot(prev, d)); out = -9.0
    for u in (.4, .6, .8, 1.0):
        for s in 'LR':
            x, z, rad = leg_points(turn, at, body, s, prev[1] + (y - prev[1]) * u); leg = float(x * d[0] + z * d[2]) + rad + room
            out = max(out, leg, min(start + (leg - start) / u, leg + .12))
    return out

def round_legs(points, legs, outward, room):
    """Eight points of the cloth round the legs at one height, moved out until no leg shows between two of them either
    (cloth is straight from one to the next). legs: (x, z, radius)."""
    for _ in range(12):
        for c in range(8):
            e = (c + 1) % 8; a, b = points[c], points[e]; along = (b - a) * V(1, 0, 1); size = np.linalg.norm(along)
            if size < 1e-4: continue
            along /= size; n = V(along[2], 0, -along[0])
            if np.dot(n, outward[c] + outward[e]) < 0: n = -n
            for x, z, rad in legs:
                off = V(x, 0, z) - a; u = np.dot(off, along) / size; over = np.dot(off * V(1, 0, 1), n) + rad + max((room[c] + room[e]) / 2 - .002, .004)
                if -.15 < u < 1.15 and over > 0:
                    u = min(max(u, 0), 1); k = over / ((1 - u) ** 2 + u * u)
                    points[c] = points[c] + outward[c] * k * (1 - u); points[e] = points[e] + outward[e] * k * u; a, b = points[c], points[e]
    return points

def skirts(rows, body, period_smooth=2, lag=0, ease=.90, over=False, more=0.0, behind=False):
    """behind: the cloth behind the legs clears the calf half way down too, that of whoever walks in a short lungi.
    more: farther from the legs by that much, for whoever bends (a kurta lies closer to them than a sari).
    over: the cloth hangs outside the ring of the joints (saris, long skirts), not inside it (mundu): then the joints lie on the legs.
    Sets the 24 skirt bones of consecutive moments (a closed loop) from the legs in them. rows: [(turn, at)]"""
    n = len(rows); hip0 = V(0, body.hip_y, body.hip_z); rest = body.rest
    place = np.zeros((n, 8, 3, 3))
    # Draped cloth lies on the legs, well inside the ring of the joints: what is between a joint and the leg at rest stays between them.
    stand = np.array([rest.get(k, V(0, 0, 0)) for k in INDEX]); room = np.zeros((8, 3))
    for c in range(8):
        for r in (1, 2):
            j = rest['skirt%d_%d' % (c, r)]; d = unit((rest['skirt%d_0' % c] - hip0) * V(1, 0, 1))
            room[c, r] = min(max(np.dot(j - hip0, d) - max(np.dot(V(x, 0, z) - hip0 * V(1, 0, 1), d) + rad for x, z, rad in (leg_points(None, stand, body, s, j[1]) for s in 'LR')), .012), .075) * (.75 if r == 1 else .4)
    if over: room[:] = 0; room[3:6] = (0, .035, .055)      # (the back of a sari lies that far inside the ring of the joints)
    room = room + more
    for i, (turn, at) in enumerate(rows):
        q = turn[INDEX['pelvis']]; mid = (at[INDEX['thigh_L']] + at[INDEX['thigh_R']]) / 2
        for c in range(8):
            first = rest['skirt%d_0' % c]; prev = mid + rot(q, first - hip0); direction = unit((first - hip0) * V(1, 0, 1)); d = unit(rot(q, direction) * V(1, 0, 1))
            place[i, c, 0] = prev
            for r in (1, 2):
                long = np.linalg.norm(rest['skirt%d_%d' % (c, r)] - rest['skirt%d_%d' % (c, r - 1)]); y = prev[1] - long
                own = rest['skirt%d_%d' % (c, r)] - hip0; out = np.linalg.norm(own * V(1, 0, 1)) * (ease if r == 1 else ease + .03)
                for _ in range(3):
                    # The cloth is drawn round both legs: as far out in this direction as the farther leg reaches, never closer than it hangs by itself.
                    far = far_out(turn, at, body, prev, y, d, room[c, r]) if (over or behind and direction[2] > .3) and r == 2 else max(np.dot(V(x, 0, z), d) + rad + room[c, r] for x, z, rad in legs_below(turn, at, body, prev[1], y))
                    centre = np.mean([V(x, 0, z) for x, z, _ in (leg_points(turn, at, body, s, y) for s in 'LR')], 0)
                    s_out = max(far, np.dot(centre, d) + out * .80)
                    if r == 2: s_out = max(s_out, np.dot(prev, d) + .010)      # (pushed out at the knee it falls straight from there: it never comes in again)
                    soft = .006 if over else .02; s_out = s_out + soft * math.exp(-max(s_out - far, 0) / soft)
                    side = centre - d * np.dot(centre, d)
                    p = side + d * s_out; gap = np.linalg.norm((p - prev) * V(1, 0, 1)); y = prev[1] - math.sqrt(max(long * long - min(gap, long * .9) ** 2, 1e-6))
                p = V(p[0], y, p[2]); place[i, c, r] = p; prev = p
    if n > 2 and period_smooth:
        for _ in range(period_smooth): place[:, :, 1:] = place[:, :, 1:] * .5 + (np.roll(place[:, :, 1:], 1, 0) + np.roll(place[:, :, 1:], -1, 0)) * .25
        if lag: place[:, :, 2] = place[:, :, 2] * (1 - lag) + np.roll(place[:, :, 2], 1, 0) * lag
        # (never through a leg after the smoothing)
        for i, (turn, at) in enumerate(rows):
            for c in range(8):
                d = unit((rest['skirt%d_0' % c] - hip0) * V(1, 0, 1)); d = unit(rot(turn[0], d) * V(1, 0, 1))
                for r in (1, 2):
                    p = place[i, c, r]; far = far_out(turn, at, body, place[i, c, 1], p[1], d, room[c, r]) if (over or behind and d[2] > .3) and r == 2 else max(np.dot(V(x, 0, z), d) + rad + room[c, r] for x, z, rad in legs_below(turn, at, body, place[i, c, r - 1][1], p[1]))
                    if np.dot(p, d) < far: place[i, c, r] = p + d * (far - np.dot(p, d))
            ways = [unit(rot(turn[0], unit((rest['skirt%d_0' % c] - hip0) * V(1, 0, 1))) * V(1, 0, 1)) for c in range(8)]
            for r in (1, 2):
                if r == 2:
                    for c in range(8): place[i, c, 2] = place[i, c, 2] + ways[c] * max(0.0, np.dot(place[i, c, 1] - place[i, c, 2], ways[c]) + .010)
                y = float(place[i, :, r, 1].mean()); place[i, :, r] = round_legs(place[i, :, r], legs_below(turn, at, body, float(place[i, :, r - 1, 1].mean()), y), ways, room[:, r])
    for i, (turn, at) in enumerate(rows):
        for c in range(8):
            for r in range(3):
                k = INDEX['skirt%d_%d' % (c, r)]; a, b = (r, r + 1) if r < 2 else (1, 2)
                was = rest['skirt%d_%d' % (c, b)] - rest['skirt%d_%d' % (c, a)]; now = place[i, c, b] - place[i, c, a]
                if r == 1: was = was + (rest['skirt%d_1' % c] - rest['skirt%d_0' % c]); now = now + place[i, c, 1] - place[i, c, 0]
                yaw = about(V(0, 1, 0), 2 * math.atan2(turn[0][2], turn[0][0]))
                turn[k] = qmul(swing(rot(yaw, was), now), yaw); at[k] = place[i, c, r]

def hang(rows, body, names, back, stiff=.35, sway=None):
    """A plait or a sari's end hanging from its first joint: falls straight down, lies on the back (`back(turn, at, y)` = how far behind)."""
    for i, (turn, at) in enumerate(rows):
        first = names[0]
        for a, b in zip(names, names[1:] + [None]):
            ka = INDEX[a]
            if b is None: turn[ka] = turn[INDEX[names[-2]]]; continue
            kb = INDEX[b]; was = body.rest[b] - body.rest[a]; stiff_dir = rot(turn[INDEX['chest']], was)
            d = unit(stiff_dir) * stiff + V(0, -1, 0) * (1 - stiff) * 1.0 + (sway(i, a) if sway else 0)
            p = at[ka] + unit(d) * np.linalg.norm(was); behind = back(turn, at, p)
            if p[2] < behind: p[2] = behind
            p = at[ka] + unit(p - at[ka]) * np.linalg.norm(was)
            turn[ka] = swing(was, p - at[ka]) if a != first else swing(was, p - at[ka]); at[kb] = p

def behind(body, gap):
    """The back of the trunk at a place's height: z of the surface plus `gap`."""
    def f(turn, at, p):
        ys = [at[INDEX[n]][1] for n in ('pelvis', 'spine2', 'chest', 'neck')]; zs = [at[INDEX[n]][2] for n in ('pelvis', 'spine2', 'chest', 'neck')]
        thick = [.10, .055, .06, .055] if body.sex == 'W' else [.10, .075, .07, .06]
        return float(np.interp(p[1], ys, [z + t for z, t in zip(zs, thick)])) + gap
    return f
