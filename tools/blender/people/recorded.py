"""Recorded people (Microsoft Rocketbox, MIT) on our skeleton: how they sit, wait and talk.

  blender --background --factory-startup --python tools/blender/people/recorded.py -- --from=<folder of .fbx>
writes moves.npz (joints of the movements we use, ten moments a second); poses.py reads it with `Move`.
The recordings are of other bodies: turns are taken over, lengths are ours, and where a hand lies on a thigh,
at the head or in the other hand it is put there again on our body. Axes as posekit.py: Y up, facing -Z, right +X.
"""
import sys, math
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent))
HERE = Path(__file__).resolve().parent
USED = ['m_idle_neutral_02', 'f_idle_neutral_02', 'm_idle_waiting_01', 'f_idle_waiting_01', 'm_hold_bag_idle', 'f_hold_bag_idle_01',
        'm_gestic_listen_neutral_01', 'f_gestic_listen_neutral_01', 'm_gestic_talk_neutral_02', 'f_gestic_talk_neutral_02',
        'm_cell_phone_textmessage', 'f_cell_phone_textmessage', 'm_cell_phone_talk_01',
        'm_sit_chair_idle_neutral_01', 'f_sit_chair_idle_neutral_01', 'm_sit_chair_idle_relaxed_01', 'f_sit_chair_idle_relaxed_01',
        'm_sit_chair_idle_waiting_01', 'f_sit_chair_idle_waiting_01', 'm_sit_chair_idle_look_around', 'f_sit_chair_idle_look_around']
JOINTS = ['Pelvis', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head'] + ['%s %s' % (s, n) for s in 'LR' for n in
         ['Clavicle', 'UpperArm', 'Forearm', 'Hand'] + ['Finger%d%s' % (f, k) for f in range(5) for k in ('', '1', '2', 'Nub')] + ['Thigh', 'Calf', 'Foot', 'Toe0']]

def read(folder):
    import bpy
    out = dict(joints=np.array(JOINTS))
    for name in USED:
        bpy.ops.wm.read_homefile(use_empty=True); bpy.ops.wm.fbx_import(filepath=str(Path(folder) / (name + '.max.fbx')))
        ob = next(o for o in bpy.data.objects if o.type == 'ARMATURE'); sc = bpy.context.scene; bones = [ob.pose.bones['Bip01 ' + j] for j in JOINTS]
        last = int(max(a.frame_range[1] for a in bpy.data.actions)); first = int(min(a.frame_range[0] for a in bpy.data.actions)); P = []; Q = []
        for k in range(first, last + 1, 3):
            sc.frame_set(k); m = [ob.matrix_world @ b.matrix for b in bones]
            P.append([(-x.translation.x, x.translation.z, x.translation.y) for x in m])
            d = [a.to_quaternion() for a in m]      # (as they are: an importer's own rest pose is the first moment of each file; `Move` measures all against the standing one)
            Q.append([(q.w, -q.x, q.z, q.y) for q in d])
        out[name + ':P'] = np.array(P, np.float32).round(4); out[name + ':Q'] = np.array(Q, np.float32).round(4)
        print('RECORDED', name, len(P))
    np.savez_compressed(HERE / 'moves.npz', **out)

if __name__ == '__main__':
    read(next(a[7:] for a in sys.argv if a.startswith('--from=')))
else:
    from posekit import *
    _data = None
    def data():
        global _data
        if _data is None: _data = dict(np.load(HERE / 'moves.npz'))
        return _data

    class Move:
        """One recording. `at(second)` gives {joint: place} and {joint: turn}, coming round at its end; `flip`: the mirror image."""
        def __init__(self, name, flip=False):
            d = data(); self.P = d[name + ':P'].astype(float); self.Q = d[name + ':Q'].astype(float); self.names = [str(x) for x in d['joints']]; self.flip = flip
            self.seconds = len(self.P) / 10.0; ref = 'm_idle_neutral_02' if name[0] == 'm' else 'f_idle_neutral_02'
            stand = d[ref + ':Q'][0].astype(float)        # at ease on both feet, looking ahead: our bind pose
            self.Q = np.array([[unit(qmul(q, conj(s))) for q, s in zip(row, stand)] for row in self.Q])
        def at(self, second):
            n = len(self.P) - 1; x = (second * 10.0) % n; a = int(x); f = x - a; b = a + 1; P = self.P[a] * (1 - f) + self.P[b] * f; Q = {}; R = {}
            for i, j in enumerate(self.names):
                q = self.Q[a, i]; r = self.Q[b, i]; q = unit(q * (1 - f) + (r if np.dot(q, r) > 0 else -r) * f); p = P[i]
                if self.flip:
                    j = {'L': 'R', 'R': 'L'}[j[0]] + j[1:] if j[1] == ' ' else j; p = p * V(-1, 1, 1); q = q * V(1, 1, -1, -1)
                Q[j] = q; R[j] = p
            return R, Q

    def hand_frame(P, s):
        h = P[s + ' Hand']; m = P[s + ' Finger2']; n = unit(cross(P[s + ' Finger1'] - h, P[s + ' Finger4'] - h)) * (1 if s == 'R' else -1)
        return unit(m - h), n, h + (m - h) * .72 + n * .022
    def middle(P): return (P['L Thigh'] + P['R Thigh']) / 2

    def lap_axes(aL, aR, kL, kR):
        o = (aL + aR) / 2; k = (kL + kR) / 2; along = unit(k - o); right = aR - aL; right = unit(right - along * np.dot(right, along)); return o, along, unit(cross(right, along)), right, np.linalg.norm(k - o)
    def lap_place(at, legs):
        """A place over the lap as (along the thighs 0..1, across in thighs, height above them)."""
        o, al, up, ri, long = lap_axes(*legs); d = at - o; u = float(np.dot(d, al)) / long; wide = mix(np.dot(legs[1] - o, ri), np.dot(legs[3] - o, ri), min(max(u, 0), 1))
        return u, float(np.dot(d, ri)) / max(wide, .04), float(np.dot(d, up))
    def lap_back(c, legs, high=1.0):
        o, al, up, ri, long = lap_axes(*legs); u, w, h = c; wide = max(mix(np.dot(legs[1] - o, ri), np.dot(legs[3] - o, ri), min(max(u, 0), 1)), .04)
        return o + al * u * long + ri * w * wide + up * h * high

    def trunk(p, move, Q, head=1.0, upright=0.0, level=None):
        """Pelvis, spine, neck and head as recorded, against how the same person stands at ease (which is our bind pose, upright)."""
        T = {n: Q[n] for n in ('Pelvis', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head')}
        if upright: T = {n: slerp(q, V(1, 0, 0, 0), upright) for n, q in T.items()}
        p.tilt = T['Pelvis']; prev = T['Pelvis']
        for ours, n in (('spine1', 'Spine'), ('spine2', 'Spine1'), ('chest', 'Spine2'), ('neck', 'Neck'), ('head', 'Head')):
            p.local[ours] = unit(qmul(conj(prev), T[n])); prev = T[n]
        p.refresh()

    def arm(p, move, P, Q, s, seated, touch=1.0, hands=None):
        """The arm as recorded; the palm goes back to the thigh, the head or the hip it touched."""
        b = p.b; p.local['clav_' + s] = unit(qmul(conj(Q['Spine2']), Q[s + ' Clavicle'])); p.refresh()
        sh, el, wr = P[s + ' UpperArm'], P[s + ' Forearm'], P[s + ' Hand']; point, palm, grip = hand_frame(P, s)
        q_hand = frame(b.point[s], b.palm[s], point, palm); own = p.at['arm_' + s] + unit(el - sh) * b.upper + unit(wr - el) * b.fore + rot(q_hand, b.grip[s] - b.rest['hand_' + s])
        near = 0.0
        if seated and touch:
            legs = [P[x] for x in ('L Thigh', 'R Thigh', 'L Calf', 'R Calf')]; mine = [p.at[x] for x in ('thigh_L', 'thigh_R', 'shin_L', 'shin_R')]
            c = lap_place(grip, legs); near = touch * (1 - smooth(.13, .30, c[2])); own = own * (1 - near) + lap_back(c, mine, .95) * near
        hq = Q['Head']; rel = rot(conj(hq), grip - P['Head']); close = (1 - smooth(.17, .27, np.linalg.norm(rel - V(0, .05, -.03)))) * touch
        if close > 0: own = own * (1 - close) + (p.at['head'] + rot(p.turn['head'], rel)) * close
        pole = el - (sh + wr) / 2; pole = pole - unit(wr - sh) * np.dot(pole, unit(wr - sh))
        if np.linalg.norm(pole) < .012: pole = V(SIDE[s] * .3, -.2, 1)
        p.hand(s, own, point, palm, pole)
        # Fingers: each bone as it lay against the hand.
        base_t = p.turn['hand_' + s]; back = conj(base_t); prev = V(1, 0, 0, 0)
        for f, name in enumerate(FINGERS):
            prev = V(1, 0, 0, 0)
            for k in (1, 2, 3):
                bone = '%s%d_%s' % (name, k, s); a = P['%s Finger%d%s' % (s, f, ['', '1', '2'][k - 1])]; e = P['%s Finger%d%s' % (s, f, ['1', '2', 'Nub'][k - 1])]
                r = b.rest; was = (r['%s%d_%s' % (name, k + 1, s)] - r[bone]) if k < 3 else (r[bone] - r['%s%d_%s' % (name, k - 1, s)])
                now = rot(back, unit(e - a)); q = swing(was, now); p.local[bone] = unit(qmul(conj(prev), q)); prev = q
        p.refresh(); return p
