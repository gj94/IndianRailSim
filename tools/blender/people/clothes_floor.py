"""Outfits for whoever sits cross-legged on the floor of a platform or a coach.

The cloth of the seated cut goes on down: seat and all sink away, the knees open, the shins fold in (the pose
`sit_cross_lap` of poses.py), and it is left to fall over the knees and on to the floor. The piece is written in the
same SIT bind pose as every seated cut: each vertex goes back there by the very turns that the game applies, so that
in that pose it lies exactly where it fell. The legs' cloth hangs from the pelvis alone: such a piece is for the
poses with crossed legs only (its file ends in _floor_sit).
"""
import numpy as np
from mathutils import Quaternion, Matrix
import clothes_kit as kit, skeleton as sk
smooth = kit.smooth
UP = ('clav', 'arm', 'fore', 'hand', 'thumb', 'index', 'middle', 'ring', 'little', 'neck', 'head', 'jaw', 'eye', 'lid', 'prop', 'hair', 'pallu')      # these go with the chest: the arms hang as in the bind pose
LEGS = ('thigh', 'shin', 'foot', 'toe', 'skirt')

class Way:
    """From the seat (0) to the floor (1): where every bone is, and what it does to a point of the SIT bind pose."""
    def __init__(self, sex, clip='sit_cross_lap'):
        import poses
        g2b = np.array([(-1., 0, 0), (0, 0, 1), (0, 1, 0)]); b = poses.BODY[sex]; turn, at = poses.finish(next(f for n, _, _, f, _ in poses.CLIPS if n == clip)(b, 0)); I = poses.INDEX
        self.rest = {n: np.array(v[:], float) for n, v in sk.canon()[sex]['joints'].items()}; self.sit = {n: (q.copy(), np.array(v[:], float)) for n, (q, v) in sk.sit_turns(sex).items()}
        self.q = {n: Matrix((g2b @ np.array(Quaternion(turn[I[n]]).to_matrix()) @ g2b.T).tolist()).to_quaternion() for n in sk.NAMES if n in I and n in self.sit}; self.at = {n: g2b @ np.asarray(at[I[n]], float) for n in self.q}; self.names = [n for n in sk.NAMES if n in self.q]; self.memo = {}
    def frames(self, f):
        """{bone: (R, t)}: x -> R x + t for points of the seated bind pose."""
        if f not in self.memo:
            R, J, out = {}, {}, {}
            for n in self.names:
                if n.startswith(UP): out[n] = out['chest']; continue
                R[n] = np.array(self.sit[n][0].slerp(self.q[n], f).to_matrix()); p = sk.PARENT[n]
                while p and p not in R: p = sk.PARENT[p]
                J[n] = J[p] + R[p] @ (self.rest[n] - self.rest[p]) if p and p != 'root' and f < 1 else self.sit[n][1] * (1 - f) + self.at[n] * f
                A = R[n] @ np.array(self.sit[n][0].to_matrix()).T; out[n] = A, J[n] - A @ self.sit[n][1]
            self.memo = {f: out}
        return self.memo[f]
    def blend(self, w, f=1):
        F = self.frames(f); A = np.zeros((len(w), 3, 3)); t = np.zeros((len(w), 3)); s = np.zeros(len(w))
        for n in self.names:
            k = w[:, sk.INDEX[n]]; m = k > 0
            if m.any(): A[m] += k[m, None, None] * F[n][0]; t[m] += k[m, None] * F[n][1]; s[m] += k[m]
        s = np.maximum(s, 1e-6); return A / s[:, None, None], t / s[:, None]
    def bend(self, x, w, f=1): A, t = self.blend(w, f); return np.einsum('nij,nj->ni', A, x) + t
    def back(self, x, w, *normals):
        A, t = self.blend(w); B = np.linalg.inv(A); out = [np.einsum('nij,nj->ni', B, x - t)]
        for n in normals: q = np.einsum('nji,nj->ni', A, n); out.append(q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9))
        return out

def body_on(seated, way):
    """The seated body, down on the floor."""
    b = object.__new__(type(seated)); b.__dict__ = dict(seated.__dict__); b.v = way.bend(seated.v.astype(float), seated.w).astype(np.float32); F = way.frames(1); b.j = {n: (F[n][0] @ np.array(j[:], float) + F[n][1] if n in F else np.array(j[:], float)) for n, j in seated.j.items()}; return b

def go_down(c, seated, way, tidy=None, near=.0036, n=64, each=.03, keep=.35):
    """c: what is worn, on `seated` (with shoes and all); it feels itself, the body and the floor."""
    c.vel = c.vel * 0; pins = dict(c.pins); one = np.eye(len(sk.NAMES)); line = np.array(seated.j['spine2'][:])[2]; to = lambda f: {i: (way.bend(np.array(q, float)[None], one[[sk.INDEX['chest' if q[2] > line else 'pelvis']]], f)[0], k) for i, (q, k) in pins.items()}
    for k in range(1, n + 5):
        f = float(smooth(0, 1, min(k / n, 1))); v = way.bend(seated.v.astype(float), seated.w, f); sd = kit.Sdf(seated, h=.006, blur=1.2, pad=.10, v=v.astype(np.float32), band=.016, inside=.034); c.pins = to(f); c.run(each, sd, damp=2.5, self_r=near, mu=.35)
    if tidy:      # trousers: from the knee on they start smooth and fall again
        from clothes_wardrobe import calm_legs, seat_turn; before, body = tidy; a, b = c.parts[0]; one = object.__new__(type(before)); one.__dict__ = dict(before.__dict__); one.x = c.x[a:b].copy(); F = way.frames(1); T = seat_turn(seated.sex, body); calm_legs(one, before, body, {s: (F['shin_' + s][0] @ R, F['shin_' + s][0] @ t + F['shin_' + s][1]) for s, (R, t) in T.items()}); c.x[a:b] = one.x
    down = body_on(seated, way); c.crease(keep, .03); sd = kit.Sdf(down, blur=1.5); c.x = sd.push_out(c.x, .003, 8); c.x[:, 2] = np.maximum(c.x[:, 2], .003); c.vel = c.vel * 0; c.run(.8, sd, damp=3, self_r=near, mu=.4); c.run(.4, sd, damp=10, self_r=near, mu=.4); return c

def hold(w):
    """The legs' cloth goes with the pelvis."""
    legs = [i for i, n in enumerate(sk.NAMES) if n.startswith(LEGS)]; w = np.array(w, float); w[:, sk.INDEX['pelvis']] += w[:, legs].sum(1); w[:, legs] = 0; return w

def to_bind(ob, way):
    """A finished mesh goes back into the SIT bind pose, its normals with it."""
    me = ob.data; n = len(me.vertices); w = np.zeros((n, len(sk.NAMES))); names = [g.name for g in ob.vertex_groups]
    for v in me.vertices:
        for g in v.groups: w[v.index, sk.INDEX[names[g.group]]] = g.weight
    x = np.zeros(n * 3); me.vertices.foreach_get('co', x); li = np.zeros(len(me.loops), int); me.loops.foreach_get('vertex_index', li); N = np.array([q.vector[:] for q in me.corner_normals]); x = way.back(x.reshape(-1, 3), w)[0]; N = way.back(x[li], w[li], N)[1]
    me.vertices.foreach_set('co', x.ravel()); me.update(); me.normals_split_custom_set(N.tolist())
