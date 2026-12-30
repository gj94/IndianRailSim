"""How people sit, stand and walk: every pose and movement of the passengers, made by numbers.

  "C:/Program Files/Blender Foundation/Blender 5.2/5.2/python/bin/python.exe" tools/blender/people/poses.py [--out=DIR]
  then  godot --headless --path . --script res://tools/bake_passenger_poses.gd     (poses.bin -> assets/models/passengers/poses.res)

Writes poses.bin (float32: rows x 94 bones x 2 texels x 4: turn x y z w; place x y z, -) and poses.json
(clips, sets, joints). A clip is a closed loop of moments; what differs between people (which one, when they
change, looking about, blinking, wind) is the shader's (game/shaders/passenger_motion.gdshaderinc).
tools/blender/people/pose_sheet.py draws them on the grey bodies. Axes: Y up, facing -Z, right +X.
"""
import sys, math, json, struct
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent))
from posekit import *
from recorded import Move, trunk, arm, middle, hand_frame, lap_place, lap_back

TAU = math.tau
BODY = {s: Body(s) for s in 'MWC'}
SIT_HIP = {'M': (.528, .038), 'W': (.520, .027), 'C': (.515, .03)}
NARROW = {'C': .025}      # (a child's back is that much thinner: they sit farther back; the seated cut of the outfits stays)
FLAT = {'thumb': .1, 'index': (-.12, -.16, -.1), 'middle': (-.1, -.14, -.1), 'ring': (-.08, -.1, -.08), 'little': (-.06, -.08, -.05)}
SOFT = {'thumb': .15, 'index': (.12, .15, .1), 'middle': (.2, .22, .15), 'ring': (.27, .28, .2), 'little': (.3, .32, .22)}
CUP = {'thumb': .25, 'index': (.35, .45, .3), 'middle': (.42, .5, .35), 'ring': (.48, .55, .4), 'little': (.5, .55, .4)}
FIST = {'thumb': (.35, .5, .5), 'index': (1.05, 1.25, .7), 'middle': (1.1, 1.3, .75), 'ring': (1.15, 1.3, .75), 'little': (1.15, 1.25, .75)}
HOLD_PHONE = {'thumb': (.15, .25, .2), 'index': (.45, .55, .35), 'middle': (.55, .65, .4), 'ring': (.62, .7, .45), 'little': (.62, .65, .4)}
PINCH = {'thumb': (.3, .35, .2), 'index': (.75, .7, .3), 'middle': (.85, .8, .4), 'ring': (.9, .85, .45), 'little': (.9, .85, .45)}

CLIPS = []      # [name, frames, seconds, function, options]
def clip(name, frames=12, seconds=11.0, **o):
    def add(f): CLIPS.append((name, frames, seconds, f, o)); return f
    return add

# ================================================================ sitting
MOVES = {}
def move(name, flip=False):
    if (name, flip) not in MOVES: MOVES[name, flip] = Move(name, flip)
    return MOVES[name, flip]
def who(b, name):
    n = ('m' if b.sex == 'M' else 'f') + name if name[0] == '_' else name; return {'f_hold_bag_idle': 'f_hold_bag_idle_01'}.get(n, n)

def limit_head(p, most=.95):
    """No head is turned farther against the chest than a neck does it easily."""
    q = qmul(p.local['neck'], p.local['head']); angle = 2 * math.acos(min(1.0, abs(q[0])))
    if angle > most:
        for n in ('neck', 'head'): p.local[n] = slerp(V(1, 0, 0, 0), p.local[n], most / angle)
        p.refresh()

LEAN = .17      # how far who leans back does so, more than the recorded person on a chair: until the shoulder blades touch a backrest .16 m behind the hips
SILL = .765     # window sills of all coaches are .74 to .79 m over the soles, their wall .24 to .36 m from the middle of the seat (tools/measure_seats.gd)
def sit(b, t, slide=0.0, recline=LEAN, bend=0.0, side=0.0, turn=0.0, yaw=0.0, seed=1, knees=(.10, .10), feet=None, breath=1.0, second=None):
    """Somebody on a seat: the trunk of a recorded person sitting at ease (the pelvis rolled back, the back round, the chest
    over it), changed by so much; feet on the floor. `slide`: that far forward on the seat."""
    if recline > .1: recline += slide * 2.3 + (.05 if b.sex == 'M' else .01)      # (who slides forward leans farther to reach the backrest)
    y, z = SIT_HIP[b.sex]; z += NARROW.get(b.sex, 0); p = Pose(b, (0, y - slide * .06, z - slide)); m = move(who(b, '_sit_chair_idle_waiting_01')); P, Q = m.at(0.4)
    # (without that person's own small lean to one side)
    even = lambda q: unit(q + q * V(1, 1, -1, -1)); trunk(p, m, {k: even(v) for k, v in Q.items()})
    air = math.sin(TAU * t * 3) * breath; drift = noise(t, seed, 1.0)
    p.tilt = qmul(_ypr0(yaw, -recline + .008 * drift, side * .3), p.tilt)
    for n, k in (('spine1', .38), ('spine2', .34), ('chest', .28)):
        p.local[n] = qmul(_ypr0(turn * k, (bend + .010 * drift - .010 * air) * k, (side * .7 + .010 * noise(t, seed + 7, 1.0)) * k), p.local[n])
    p.refresh(); p.shoulders('L', .012 * air).shoulders('R', .012 * air); feet = feet or {}
    for s in 'LR':
        f = dict(ahead=.03, out=0.0, pitch=0.0, yaw=.14, lift=0.0, toes=0.0); f.update(feet.get('all', {})); f.update(feet.get(s, {}))
        spread = knees[0 if s == 'L' else 1]; sx = SIDE[s]; flat = f['lift'] == 0 and f['pitch'] == 0 and b.sex != 'M'
        pitch = f['pitch'] - (.20 if flat else 0.0)
        ank = V(sx * (spread + f['out']), b.ankle + f['lift'] + (.014 if flat else 0.0), z - slide - b.thigh * .97 - f['ahead'])
        p.foot(s, ank, pitch=pitch, yaw=f['yaw'], knee=V(sx * (spread * 1.25 - .085) * 2.2, 1, -.55), toes=f['toes'] - min(pitch, 0) * .9)
    return p
_ypr0 = ypr

def lean_back(p, angle):
    """The trunk back by `angle` about the hips; the head stays as it looked, the neck half."""
    neck, head = p.turn['neck'], p.turn['head']; p.tilt = qmul(_ypr0(0, -angle, 0), p.tilt); p.refresh()
    neck = qmul(_ypr0(0, -angle * .5, 0), neck); p.local['neck'] = unit(qmul(conj(p.turn['chest']), neck)); p.local['head'] = unit(qmul(conj(neck), qmul(_ypr0(0, -angle * .15, 0), head))); p.refresh()

def seated_as(b, name, second, flip=False, legs=None, lean=LEAN):
    """A recorded person on our seat: trunk, head, legs, arms and fingers. `legs`: those of another moment (name, second)."""
    m = move(who(b, name), flip); P, Q = m.at(second); y, z = SIT_HIP[b.sex]; z += NARROW.get(b.sex, 0); p = Pose(b, (0, y, z)); trunk(p, m, Q); lean_back(p, lean); limit_head(p)
    LP, LQ = move(who(b, legs[0]), flip).at(legs[1]) if legs else (P, Q); h = middle(LP); k = (b.thigh + b.shin) / (np.linalg.norm(LP['L Thigh'] - LP['L Calf']) + np.linalg.norm(LP['L Calf'] - LP['L Foot'])); hip = V(0, y, z)
    for s in 'LR':
        a = LP[s + ' Foot'] - h; ank = hip + a * k; ank[1] = b.ankle + (LP[s + ' Foot'][1] - .107) + (.014 if b.sex != 'M' else 0); ank[2] = max(ank[2], z - .56)
        kn = LP[s + ' Calf'] - (LP[s + ' Thigh'] + LP[s + ' Foot']) / 2; p.foot(s, ank, knee=kn); q = LQ[s + ' Foot']
        p.set['foot_' + s] = qmul(q, about(V(1, 0, 0), -.20)) if b.sex != 'M' else q; p.local['toe_' + s] = about(V(1, 0, 0), .18 if b.sex != 'M' else 0); p.refresh()
    for s in 'LR': arm(p, m, P, Q, s, True)
    return p

def long_clip(name, move_name, step=3.5, legs=None, flip=False, every=(0, None), lean=LEAN, **o):
    """A whole recording (or its seconds from .. to, whose end runs over into its beginning), `step` moments a second."""
    CLIPS.append([name, None, None, dict(move=move_name, step=step, legs=legs, flip=flip, every=every, lean=lean), o])
long_clip('sit_ease', '_sit_chair_idle_neutral_01', still=1)
long_clip('sit_wait', '_sit_chair_idle_waiting_01', still=1)
long_clip('sit_relaxed', '_sit_chair_idle_relaxed_01', legs=('_sit_chair_idle_neutral_01', 1.0), still=1)
long_clip('sit_look', '_sit_chair_idle_look_around', lean=.04, still=1)

def rest_hands(p, t, along=(.52, .55), across=(.0, .0), over=.112, curl=SOFT, inward=.35, seed=3):
    """Both hands lying on the thighs."""
    for i, s in enumerate('LR'):
        sx = SIDE[s]; at = p.thigh_top(s, along[i], across[i] * sx, over)
        d = p.at['shin_' + s] - p.at['thigh_' + s]
        p.hand(s, at + V(0, .002 * noise(t, seed + i, 1.0), 0), unit(d) + V(-sx * inward, -.12, 0), V(-sx * .18, -1, .05), V(sx * 1.0, -.1, .55), curl)
    return p

def lap(p, y=.09, z=-.17, x=0.0):
    """The middle of the lap."""
    a = (p.at['thigh_L'] + p.at['thigh_R']) / 2; return a + V(x, y, z)

def clasped(p, t, at, seed=5):
    """One hand in the other on the lap: the left below, the right over it."""
    p.hand('L', at + V(-.018, .012, .012), V(.86, -.18, -.48), V(.12, .98, .18), V(-1, -.35, .5), CUP)
    p.hand('R', at + V(.012, .042, -.006), V(-.84, -.12, -.52), V(-.06, -.98, .12), V(1, -.35, .5), CUP)
    return p

def on_thigh(p, t, s, along=.5, across=0.0, inward=.45, curl=SOFT, over=.112):
    """One hand lying on its thigh."""
    sx = SIDE[s]; d = p.at['shin_' + s] - p.at['thigh_' + s]
    return p.hand(s, p.thigh_top(s, along, across * sx, over) + V(0, .002 * noise(t, 3 + ord(s), 1.0), 0), unit(d) + V(-sx * inward, -.12, 0), V(-sx * .18, -1, .05), V(sx * .8, -.3, .75), curl)

@clip('sit_lap')
def _(b, t): return rest_hands(sit(b, t, recline=.05, seed=1).look_level(.03, .05), t)

@clip('sit_clasped', seconds=12.5)
def _(b, t):
    p = sit(b, t, side=.02, seed=11, feet={'L': dict(ahead=.05), 'R': dict(ahead=-.02)})
    p.look_level(-.06, .08, .02); return clasped(p, t, lap(p, .118, -.135))

@clip('sit_slump', seconds=13.0)
def _(b, t):
    # Slid down in the seat, the legs before them.
    w = b.sex == 'W'; k = .10 if w else .15
    p = sit(b, t, slide=.045, recline=.26, bend=.10, side=-.04, seed=21, knees=(k, k * 1.1), feet={'all': dict(ahead=.12, yaw=.22), 'L': dict(ahead=.07)})
    p.look_level(.05, .12, -.03); return clasped(p, t, lap(p, .118, -.135))

@clip('sit_ankles', seconds=12.0)
def _(b, t):
    p = sit(b, t, slide=.02, side=.03, seed=31, knees=(.085, .085),
        feet={'L': dict(ahead=.15, out=-.055, yaw=.05, pitch=.02, lift=.0), 'R': dict(ahead=.235, out=-.115, yaw=.32, pitch=.20, lift=.030)})
    p.look_level(.08, .06); return rest_hands(p, t, (.40, .47), (-.02, 0), .112, SOFT, .55, 33)

@clip('sit_fold', seconds=12.0)
def _(b, t):
    p = sit(b, t, slide=.02, side=-.02, seed=41, knees=(.12, .12) if b.sex != 'W' else (.09, .09), feet={'L': dict(ahead=.08)})
    folded(p, t); return p.look_level(-.05, .08)

@clip('sit_arms', seconds=13.0)
def _(b, t):
    # Forearms on the armrests of a chair car (.72 over the soles, .24 to either side).
    p = sit(b, t, slide=.02, side=.02, seed=45, feet={'R': dict(ahead=.10)})
    for s in 'LR':
        sx = SIDE[s]; out = .235; p.hand(s, V(sx * (out - .005), .735 + .022, -.20 if b.sex == 'M' else -.17), V(-sx * .10, -.10, -1), V(-sx * .15, -1, 0), V(sx * 1.2, -.35, .6), SOFT)
    return p.look_level(.05, .06)

def folded(p, t, lift=0.0):
    """Arms folded over the chest: the right hand in the left elbow, the left hand under the right upper arm."""
    c = p.at['chest']; f = lambda v: rot(p.turn['chest'], v); w = .92 if p.b.sex == 'W' else 1.0
    p.shoulders('L', 0, .10).shoulders('R', 0, .10)
    p.hand('L', c + f(V(.118 * w, -.075 + lift, -.178)), f(V(1, .10, .12)), f(V(-.05, -.1, 1)), f(V(-1, -.75, -.15)), SOFT)
    p.hand('R', c + f(V(-.150 * w, -.045 + lift, -.185)), f(V(-1, .16, .22)), f(V(-.15, -.35, 1)), f(V(1, -.75, -.15)), CUP)
    return p

def _window(b, t, s, how):
    """Beside the window on side s: the elbow on the sill. `how`: 'sill' the forearm along it, 'chin' the cheek in the hand."""
    o = 'L' if s == 'R' else 'R'; sx = SIDE[s]; small = b.sex != 'M'; chin = how == 'chin'
    p = sit(b, t, slide=.01, recline=.12 if not chin else .06, side=sx * (.10 if small else .06) if not chin else sx * (.20 if small else .15), turn=sx * .10, seed=51 if chin else 57, feet={o: dict(ahead=.09), s: dict(ahead=-.01)})
    p.shoulders(s, .10 if not small else .16, .04); elbow = V(sx * .29, SILL + .045, -.02 if not chin else -.09)
    if chin:
        p.look_level(sx * .50, .03, sx * .16)
        at = p.at['head'] + rot(p.turn['head'], V(sx * .066, -.012, -.070)); far = at - elbow      # (the fingers curled at the cheek bone, the heel of the hand at the jaw)
        p.hand(s, at, unit(far) + V(-sx * .1, .3, .15), V(-sx * .9, .1, .35), elbow - (p.at['arm_' + s] + at) / 2, CUP)
    else:
        p.look_level(sx * .75, .04, sx * .03); reach = .255 if not small else .215
        p.hand(s, V(sx * .295, SILL + .030, elbow[2] - reach), V(-sx * .10, -.06, -1), V(-sx * .08, -1, 0), elbow - (p.at['arm_' + s] + V(sx * .29, SILL, elbow[2] - reach)) / 2, SOFT)
    return on_thigh(p, t, o)

for _s in 'LR':
    clip('sit_sill_' + _s, seconds=12.0)(lambda b, t, s=_s: _window(b, t, s, 'sill'))
    clip('sit_chin_' + _s, seconds=14.0)(lambda b, t, s=_s: _window(b, t, s, 'chin'))

@clip('sit_phone', seconds=9.0, eyes=2, prop=1)
def _(b, t):
    # The commonest of all: leaning back, the phone before the chest, the head bent over it.
    p = sit(b, t, slide=.02, recline=.15, bend=.04, seed=61, side=.02, feet={'L': dict(ahead=.07)}); p.look_level(.05, .62, .02); k = b.upper / BODY['M'].upper
    e = p.at['head']; at = e + V(.045, -.245 * k, -.255 * k); tap = max(0.0, math.sin(TAU * t * 5)) * .10
    p.hand('R', at, V(-.38, .72, -.58), V(-.45, .52, .72), V(.55, -1, .30), dict(HOLD_PHONE, thumb=(.15 + tap, .3 + tap, .2)))
    return on_thigh(p, t, 'L', .38, -.02, .8)

@clip('sit_phone_low', seconds=11.0, eyes=2, prop=1)
def _(b, t):
    # Both hands at it, on the lap.
    p = sit(b, t, slide=.01, recline=.12, bend=.10, seed=65, side=-.02); p.look_level(-.02, .80, -.03); at = lap(p, .200, -.205, .012); tap = max(0.0, math.sin(TAU * t * 7)) * .10
    p.hand('R', at, V(-.42, .50, -.76), V(-.42, .66, .62), V(1, -.8, .5), dict(HOLD_PHONE, thumb=(.15 + tap, .3 + tap, .2)))
    return p.hand('L', at + V(-.020, -.034, .004), V(.55, .38, -.74), V(.36, .74, .56), V(-1, -.8, .5), CUP)

@clip('sit_call', seconds=10.0, prop=1, talks=1)
def _(b, t):
    p = sit(b, t, recline=.13, side=.05, turn=.06, seed=71); p.look_level(-.10, .05, .08); p.shoulders('R', .08, .05); return at_ear(p, on_thigh(p, t, 'L'))
def at_ear(p, _p=None):
    """The phone along the cheek, its upper end at the right ear."""
    along = unit(V(.05, .62, .76)); at = V((.090 if p.b.sex == 'M' else .084) + .036, .037, 0) - along * .062      # (the ear is .037 above the head joint; the phone runs from it to the corner of the mouth, .03 out of the palm)
    return p.hand('R', p.at['head'] + rot(p.turn['head'], at), rot(p.turn['head'], along), rot(p.turn['head'], V(-1, .02, .06)), V(.50, -1, -.35), HOLD_PHONE)

@clip('sit_paper', seconds=13.0, eyes=2, prop=2)
def _(b, t):
    p = sit(b, t, slide=.01, recline=.14, bend=.02, seed=81, feet={'R': dict(ahead=.09)}); turnp = noise(t, 83, 1.0) * .03; p.look_level(turnp * 3, .42); k = b.upper / BODY['M'].upper
    w = .185 if b.sex == 'M' else .17; mid = lap(p, .235 * k, -.27 * k); tilt = ypr(0, -.70, 0)      # (the paper stands on the lap, its top away from them)
    for s in 'LR':
        sx = SIDE[s]; p.hand(s, mid + rot(tilt, V(sx * w, -.02, .012)) + V(0, .004 * noise(t, 85 + ord(s), 1.0), 0), V(-sx * .60, .62, -.50), V(-sx * .55, -.30, -.78), V(sx * .7, -1, .4), PINCH)
    p.paper = (mid, tilt); return p

BAG = (.30, .150, .11)      # a handbag on the lap: wide, high, deep (game/passenger_things.gd has the same)
@clip('sit_bag', seconds=12.0, prop=3)
def _(b, t):
    # Leaning back, the bag on the lap against the belly, the hands lying on it; looking a little to one side.
    p = sit(b, t, slide=.015, recline=LEAN, side=.015, seed=91, knees=(.088, .088), feet={'L': dict(ahead=.05), 'R': dict(ahead=.0)}); p.look_level(.22 + .10 * noise(t, 93, 1.0), .05, .02)
    tip = ypr(0, -.16, 0); base = lap(p, .056, -.195); p.bag = (base, tip); top = base + rot(tip, V(0, BAG[1], 0))
    # (the hands lie on it, one over the other: it rests on the lap by itself)
    p.hand('L', top + V(-.038, .018, .000), V(.62, -.16, -.76), V(.04, -1, .16), V(-1, -.8, .45), SOFT)
    return p.hand('R', top + V(.028, .042, -.010), V(-.80, -.16, -.56), V(.0, -1, .14), V(1, -.8, .45), SOFT)

@clip('sit_doze_down', seconds=10.0, eyes=1, still=1)
def _(b, t):
    # Chin on the chest, shoulders slack; the head sinks and is caught again.
    p = sit(b, t, slide=.03, recline=.20, bend=.05, side=-.05, seed=111, breath=1.7, knees=(.12, .14) if b.sex == 'M' else (.09, .10), feet={'all': dict(ahead=.07, yaw=.2)})
    p.shoulders('L', -.05, .10).shoulders('R', -.05, .10); nod = .84 + .10 * smooth(.1, .75, t) * (1 - smooth(.82, .88, t)); p.look_level(-.12, nod, -.20, .55); return clasped(p, t, lap(p, .118, -.135))

@clip('sit_doze_side', seconds=11.0, eyes=1, still=1)
def _(b, t):
    # The head has sunk to one side.
    p = sit(b, t, slide=.03, recline=.20, bend=.02, side=.05, seed=115, breath=1.7, feet={'all': dict(ahead=.06, yaw=.2)}); p.shoulders('L', -.05, .08).shoulders('R', -.05, .08)
    p.look_level(.16, .42 + .02 * math.sin(TAU * t * 3), .46, .55); return rest_hands(p, t, (.40, .36), (-.02, -.03), .112, CUP, .75, 113)

def _doze_window(b, t, s):
    """Asleep against the window: the temple at the glass .36 m from the middle of the seat."""
    sx = SIDE[s]; roll = .10
    for _ in range(12):
        p = sit(b, t, slide=.03, recline=.17, side=sx * roll, turn=sx * .06, seed=117, breath=1.7, feet={'all': dict(ahead=.05, yaw=.2)}); p.shoulders('L', -.04, .08).shoulders('R', -.04, .08); p.look_level(sx * .20, .30 + .015 * math.sin(TAU * t * 3), sx * (.30 + roll), .55)
        side = (p.at['head'] + rot(p.turn['head'], V(sx * .072, .085, -.01)))[0] * sx
        if side > .352: break
        roll += (.36 - side) * .9
    return clasped(p, t, lap(p, .118, -.135))
for _s in 'LR': clip('sit_doze_' + _s, seconds=11.0, eyes=1, still=1)(lambda b, t, s=_s: _doze_window(b, t, s))

def _talk(b, t, s):
    o = 'L' if s == 'R' else 'R'; sx = SIDE[s]
    p = sit(b, t, recline=.06, bend=.02, side=sx * .04, turn=sx * .30, yaw=sx * .06, seed=121, feet={s: dict(ahead=-.02, yaw=.3)})
    p.look_level(sx * .85, .03, -sx * .04)
    on_thigh(p, t, o)
    beat = smooth(-.2, .5, math.sin(TAU * t)) ; small = noise(t, 125, 1.0, ((3, .5), (5, .4), (8, .3)))
    rest = p.thigh_top(s, .45, 0, .112); air_ = lap(p, .27, -.26, sx * .10); at = rest + (air_ - rest) * beat + V(sx * .02, .03, .0) * small * beat
    f = unit(slerpv(unit(V(-sx * .3, -.12, -1)), unit(V(-sx * .35, .35, -.85)), beat)); q = unit(slerpv(V(-sx * .15, -1, .05), unit(V(-sx * .65, .72, .2)), beat))
    return p.hand(s, at, f, q, V(sx, -.6, .4), {k: tuple(mix(a, c, beat) for a, c in zip(_t(SOFT[k]), _t(CUP[k]))) for k in SOFT})
def _t(v): return v if isinstance(v, tuple) else (v * .85, v, v * .75)
def slerpv(a, b, t):
    q = slerp(V(1, 0, 0, 0), swing(a, b), t); return rot(q, unit(a))
for _s in 'LR': clip('sit_talk_' + _s, frames=16, seconds=9.0, talks=1)(lambda b, t, s=_s: _talk(b, t, s))

@clip('sit_forward', seconds=12.0)
def _(b, t):
    # Forearms on the thighs, hands between the knees.
    k = .17 if b.sex != 'W' else .11
    p = sit(b, t, recline=-.42, bend=.30, seed=131, knees=(k, k), feet={'all': dict(ahead=-.02, yaw=.2)}); p.look_level(.10, .14)
    m = (p.at['shin_L'] + p.at['shin_R']) / 2 + V(0, .035, -.01 if b.sex != 'W' else .03)
    p.hand('L', m + V(-.012, 0, .02), V(.72, -.45, -.5), V(.45, .75, -.1), V(-1, -.4, .2), CUP)
    return p.hand('R', m + V(.02, .028, .0), V(-.75, -.42, -.5), V(-.25, -.95, .1), V(1, -.4, .2), CUP)

@clip('sit_crossed', seconds=13.0, plain=1)
def _(b, t):
    # One thigh over the other (trousers only).
    p = sit(b, t, slide=.02, side=-.03, turn=.05, seed=141, knees=(.075, .06), feet={'L': dict(ahead=.0, yaw=.08)})
    h = p.at['thigh_R']; swingf = .012 * noise(t, 143, 1.0, ((2, .6), (5, .4)))
    p.foot('R', h + V(-.165, -.135, -b.thigh * .86 - .150 + swingf), pitch=-.10, yaw=-.10, knee=V(-.30, 1, -.25)); p.look_level(.05, .06)
    k = p.at['shin_R'] * .75 + p.at['thigh_R'] * .25
    p.hand('L', k + V(-.02, .105, .02), V(.75, -.25, -.55), V(.1, -1, .1), V(-1, -.3, .4), SOFT); return p.hand('R', k + V(.035, .105, .10), V(-.35, -.2, -.9), V(-.05, -1, .1), V(1, -.2, .5), SOFT)

# ================================================================ standing
def planted(b, flip):
    """Where the feet of all who stand are: as recorded, on the same two spots in every way of standing (turned round for `flip`),
    so nobody's soles slide when they change from one to another."""
    P, Q = move(who(b, '_idle_neutral_02'), flip).at(0); k = (b.thigh + b.shin) / (np.linalg.norm(P['L Thigh'] - P['L Calf']) + np.linalg.norm(P['L Calf'] - P['L Foot'])); mid = (P['L Foot'] + P['R Foot']) / 2
    return {s: V((P[s + ' Foot'] - mid)[0] * k, b.ankle, b.hip_z + (P[s + ' Foot'] - mid)[2] * k) for s in 'LR'}, k, mid

def standing_as(b, name, second, flip=False, arms='LR', keep=1.0):
    m = move(who(b, name), flip); P, Q = m.at(second); feet, k, mid = planted(b, flip); own = (P['L Foot'] + P['R Foot']) / 2
    p = Pose(b); trunk(p, m, Q); limit_head(p)
    # The hips as far over the standing leg as recorded, and as high as that leg reaches.
    h = middle(P) - own; hip = V(h[0] * k, 0, b.hip_z + h[2] * k); up = [feet[s][1] + (P[s + ' Thigh'] - P[s + ' Foot'])[1] * k for s in 'LR']; hip[1] = sum(up) / 2; p.root = hip - V(0, b.hip_y, b.hip_z); p.refresh()
    for _ in range(8):
        over = max(np.linalg.norm(p.at['thigh_' + s] - feet[s]) - (b.thigh + b.shin) * .9985 for s in 'LR')
        if over <= 0: break
        p.root = p.root - V(0, over * 1.02 + 1e-4, 0); p.refresh()
    ref = move(who(b, '_idle_neutral_02'), flip).at(0)[1]
    for s in 'LR':
        kn = P[s + ' Calf'] - (P[s + ' Thigh'] + P[s + ' Foot']) / 2; d = unit(P[s + ' Foot'] - P[s + ' Thigh']); kn = kn - d * np.dot(kn, d)
        p.foot(s, feet[s], yaw=.14, knee=unit(kn) + V(0, 0, -.35))
    for s in arms: arm(p, m, P, Q, s, False)
    return p

def stand(b, t, weight=.6, turn=0.0, bend=0.0, seed=201, sway=1.0):
    """At ease on one leg (`weight` below 0 the left, above 0 the right), the other knee slack: recorded; the arms are still to be put."""
    flip = weight > 0; p = standing_as(b, '_gestic_listen_neutral_01', .4 + .5 * sway * (1 + math.sin(TAU * t)), flip, '')
    p.local['spine2'] = qmul(_ypr0(turn, bend, 0), p.local['spine2']); air = math.sin(TAU * t * 3)
    p.refresh(); p.shoulders('L', .012 * air).shoulders('R', .012 * air); return p

for _s, _f in (('L', False), ('R', True)):      # (the leg they stand on)
    long_clip('stand_ease_' + _s, '_idle_neutral_02', step=3, flip=_f, still=1)
    long_clip('stand_wait_' + _s, '_idle_waiting_01', flip=_f, still=1)
    long_clip('stand_listen_' + _s, '_gestic_listen_neutral_01', step=4, flip=_f)
long_clip('stand_chat', '_gestic_talk_neutral_02', step=6, talks=1, still=1)
long_clip('stand_text', '_cell_phone_textmessage', step=3.5, every=(4.5, 17.0), eyes=2, prop=1, still=1)
long_clip('stand_call', 'm_cell_phone_talk_01', step=3.5, every=(4.5, 27.0), prop=1, talks=1, still=1)
long_clip('stand_carry', '_hold_bag_idle', step=4, prop=4, still=1)

def loose(p, s, t, seed=211, fore=.30, out=.12, curl=SOFT):
    """An arm hanging as arms do: a little bent, the palm to the thigh and turned back."""
    sx = SIDE[s]; n = .02 * noise(t, seed + ord(s), 1.0)
    return p.arm(s, V(sx * out, -1, .06 + n), V(sx * (out * .35), -1, -fore + n), twist=.25, curl=curl)

@clip('stand_behind', seconds=13.0)
def _(b, t):
    p = stand(b, t, -1, seed=231); c = p.at['pelvis'] + rot(p.turn['pelvis'], V(0, .055, .105 if b.sex == 'M' else .115))
    p.shoulders('L', 0, -.12).shoulders('R', 0, -.12)
    p.hand('L', c + V(-.01, 0, .012), V(.88, -.35, .10), V(.05, .1, 1), V(-1, -.2, .85), CUP)
    p.hand('R', c + V(.0, .015, .040), V(-.88, -.35, .10), V(-.05, .15, 1), V(1, -.2, .85), CUP); return p.look_level(0, .02)
@clip('stand_front', seconds=12.0)
def _(b, t):
    p = stand(b, t, -1, bend=.03, seed=241); c = p.at['pelvis'] + rot(p.turn['pelvis'], V(0, .015, -.222 if b.sex != 'W' else -.208))      # (over a loose shirt)
    p.hand('L', c + V(-.012, 0, .022), V(.80, -.62, -.10), V(.12, .05, 1), V(-1, -.2, .5), CUP)
    p.hand('R', c + V(.018, .018, -.012), V(-.78, -.62, -.05), V(.0, -.05, 1), V(1, -.2, .5), CUP); return p.look_level(0, .07)
def _hip(b, t, s):
    o = 'L' if s == 'R' else 'R'; sx = SIDE[s]
    p = stand(b, t, sx * .85, seed=251); c = p.at['pelvis'] + rot(p.turn['pelvis'], V(sx * (.158 if b.sex == 'M' else .150), .105, -.01))
    p.hand(s, c, V(-sx * .30, -.42, -.85), V(-sx * .95, -.15, .10), V(sx, .0, .55), {'all': (.5, .55, .35), 'thumb': .1}); loose(p, o, t, fore=.26); return p.look_level(0, .04)
for _s in 'LR': clip('stand_hip_' + _s, seconds=12.0)(lambda b, t, s=_s: _hip(b, t, s))
@clip('stand_fold', seconds=13.0)
def _(b, t):
    p = stand(b, t, -1, seed=261); folded(p, t); return p.look_level(0, .04)
# At an open coach door (game/train_life.gd): upright rails stand at both jambs, a forearm before them and to the side.
def rail(p, b, s, ahead=.40, aside=.36, high=-.10, fingers=(-.35, .10, -.93), palm=(-.90, .0, .42), elbow=(.55, -1, .30)):
    """The fist round an upright rail, the thumb up: the place hangs on the feet, not on the chest, so it stays while they sway."""
    sx = SIDE[s]; k = b.upper / BODY['M'].upper; at = V(sx * aside * k, b.rest['arm_' + s][1] + high * k, b.hip_z - ahead * k)
    return p.hand(s, at, V(sx * fingers[0], *fingers[1:]), V(sx * palm[0], *palm[1:]), V(sx * elbow[0], *elbow[1:]), FIST)
def _rail(b, t, s, turn, look, seed):
    p = stand(b, t, -1 if s == 'R' else 1, turn=turn, seed=seed, sway=.6); rail(p, b, s); loose(p, 'L' if s == 'R' else 'R', t, fore=.28)
    return p.look_level(look + .10 * noise(t, seed, 1.0), .05)
for _s, _o in (('L', 1), ('R', -1)):
    clip('door_rail_' + _s, frames=16, seconds=15.0, still=1)(lambda b, t, s=_s: _rail(b, t, s, .0, .0, 291))
    clip('door_watch_' + _s, frames=16, seconds=17.0, still=1)(lambda b, t, s=_s, o=_o: _rail(b, t, s, o * .10, o * .42, 293))      # (looking along the train, away from that hand)
def _lean(b, t, s):
    # Leaning out to look ahead along the train: the rear hand stretched back to the rail, shoulder outside the door (they stand facing out, tilted by at_rail).
    o = 'L' if s == 'R' else 'R'; to = -SIDE[s]; p = stand(b, t, -1 if s == 'L' else 1, bend=.02, turn=to * .32, seed=301, sway=.4); loose(p, o, t, fore=.35)
    rail(p, b, s, ahead=.05, aside=.55, high=-.12, fingers=(.85, .12, -.50), palm=(-.45, .0, -.90), elbow=(.05, -.55, 1.0)); return p.look_level(to * (1.02 + .14 * noise(t, 303, 1.0)), .04)
for _s in 'LR': clip('door_lean_' + _s, frames=16, seconds=16.0, still=1)(lambda b, t, s=_s: _lean(b, t, s))
@clip('door_rails', frames=16, seconds=14.0, still=1)
def _(b, t):
    p = stand(b, t, -1, bend=.05, seed=295, sway=.5); rail(p, b, 'L', high=-.02); rail(p, b, 'R', high=-.16); return p.look_level(.12 * noise(t, 295, 1.0), .06)
def _step(b, t, s):
    # In the doorway, feet on the footboard below: a hand on the rail beside, the other on the thigh.
    o = 'L' if s == 'R' else 'R'; sx = SIDE[s]; k = b.upper / BODY['M'].upper
    p = sit(b, t, slide=.0, recline=-.04, bend=.10, side=sx * .03, seed=297, knees=(.11, .13), feet={'L': dict(ahead=.05), 'R': dict(ahead=-.02)}); on_thigh(p, t, o, along=.62)
    p.hand(s, V(sx * .33 * k, b.rest['arm_' + s][1] - b.hip_y + SIT_HIP[b.sex][0] - .02 * k, SIT_HIP[b.sex][1] - .34 * k), V(-sx * .35, .10, -.93), V(-sx * .90, .0, .42), V(sx * .8, -1, .35), FIST)
    return p.look_level(-sx * (.10 + .25 * noise(t, 299, 1.0)), .10)
for _s in 'LR': clip('sit_step_' + _s, frames=16, seconds=16.0, still=1)(lambda b, t, s=_s: _step(b, t, s))
# On the floor of a platform, the back to the wall (game/platform_settled.gd): the origin is on the floor under the hips.
def _floor(b, t, seed, recline=.10, bend=.10):
    y, z = SIT_HIP[b.sex]; p = sit(b, t, recline=recline, bend=bend, seed=seed); p.root = p.root + V(0, .092 - y, -z); p.refresh(); return p
def tailor(p):
    """The legs crossed: knees out and low, each ankle under the other shin, the feet on their outer edges."""
    b = p.b; k = (b.thigh + b.shin) / (BODY['M'].thigh + BODY['M'].shin)
    for s, front in (('L', .10), ('R', .0)):
        sx = SIDE[s]; hip = p.at['thigh_' + s]; ank = V(-sx * .13 * k, .066, hip[2] - (.27 + front) * k)
        p.foot(s, ank, knee=V(sx * 1.0, .16, -.30)); p.set['foot_' + s] = frame(V(0, 0, -1), V(sx, 0, 0), V(-sx * .72, -.05, -.62), V(sx * .1, -1, -.12)); p.refresh()
    return p
@clip('sit_cross_lap', frames=16, seconds=14.0, still=1)
def _(b, t):
    p = tailor(_floor(b, t, 311)); k = b.upper / BODY['M'].upper; clasped(p, t, V(0, .185, p.at['thigh_L'][2] - .20 * k)); return p.look_level(.10 * noise(t, 311, 1.0), .10)
@clip('sit_cross_knees', frames=16, seconds=15.0, still=1)
def _(b, t):
    p = tailor(_floor(b, t, 313, bend=.16))
    for s in 'LR':
        sx = SIDE[s]; kn = p.at['shin_' + s]; p.hand(s, kn + V(-sx * .02, .085, .01), V(sx * .30, -.35, -.88), V(sx * .10, -.95, -.25), V(sx * .8, -.5, .5), SOFT)
    return p.look_level(.22 * noise(t, 313, 1.0), .05)
@clip('sit_knees_up', frames=16, seconds=16.0, still=1)
def _(b, t):
    # Knees drawn up before the chest, the forearms on them, one hand round the other wrist.
    p = _floor(b, t, 315, recline=.02, bend=.26); k = (b.thigh + b.shin) / (BODY['M'].thigh + BODY['M'].shin)
    for s in 'LR': p.foot(s, V(SIDE[s] * .12 * k, b.ankle, p.at['thigh_' + s][2] - .40 * k), yaw=.12, knee=V(SIDE[s] * .22, 1, -.1))
    m = (p.at['shin_L'] + p.at['shin_R']) / 2
    p.hand('L', m + V(.02, .035, -.115) * k, V(.80, -.45, -.25), V(.1, -.35, .93), V(-1, -.25, .1), CUP); p.hand('R', m + V(-.055, .005, -.135) * k, V(-.80, -.45, -.20), V(-.1, -.30, .95), V(1, -.25, .1), CUP)
    return p.look_level(.18 * noise(t, 317, 1.0), .06)
@clip('stand_bag', seconds=13.0, prop=4)
def _(b, t):
    p = stand(b, t, -1, seed=281); p.arm('R', V(.15, -1, .03), V(.09, -1, -.06), twist=.1, curl=FIST); loose(p, 'L', t, fore=.3); return p.look_level(0, .04)
@clip('stand_umbrella', frames=1, seconds=8.0)
def _(b, t):
    # Quite still, so that the umbrella (a thing of its own, game/weather_umbrellas.gd) stays in the hand.
    p = stand(b, 0, -1, seed=287, sway=0); loose(p, 'L', 0); loose(p, 'R', 0); return p.look_level(0, .03)
@clip('sit_umbrella', frames=1, seconds=8.0)
def _(b, t): return rest_hands(sit(b, 0, recline=.06, seed=1, breath=0).look_level(0, .03), 0)
# ================================================================ things done with the arms alone, over any pose (chest and trunk of these rows are read by nobody)
def _over(b, seated=False):
    p = Pose(b); p.spine(.08); return p
def _umbrella(b, t, s, seated=False):
    # The grip in the fist before the shoulder: hold_point() in game/passenger_motion.gd reads the hand from here.
    p = _over(b); sx = SIDE[s]; c = p.at['chest']; k = b.upper / BODY['M'].upper
    at = c + V(sx * .135 * k, (.075 if not seated else .02) * k, -.265 * k)
    p.hand(s, at, V(-sx * .75, .05, -.62), V(-sx * .55, .0, .83), V(sx * .8, -1, .25), FIST); loose(p, 'L' if s == 'R' else 'R', t); return p
clip('arm_umbrella', frames=4, seconds=8.0)(lambda b, t: _both(b, t))
def _both(b, t):
    p = _over(b); k = b.upper / BODY['M'].upper; c = p.at['chest']
    for s in 'LR':
        sx = SIDE[s]; p.hand(s, c + V(sx * .135 * k, .055 * k, -.265 * k), V(-sx * .75, .05, -.62), V(-sx * .55, .0, .83), V(sx * .8, -1, .25), FIST)
    return p
@clip('arm_watch', frames=4, seconds=8.0)
def _(b, t):
    p = _over(b); c = p.at['chest']; k = b.upper / BODY['M'].upper
    p.hand('L', c + V(.02, -.045, -.265) * k, V(.93, .05, -.25), V(-.05, -.75, .60), V(-1, -.45, .1), CUP); loose(p, 'R', t); return p
@clip('arm_fan', frames=8, seconds=.9)
def _(b, t):
    p = _over(b); c = p.at['chest']; k = b.upper / BODY['M'].upper; w = math.sin(TAU * t)
    loose(p, 'L', t); return p.hand('R', c + V(.11 + .045 * w, .02, -.25) * k, V(-.35 + .35 * w, .85, -.35), V(-.8, .15, .6 + .2 * w), V(1, -1, .2), PINCH)
@clip('arm_talk', frames=16, seconds=6.0)
def _(b, t):
    p = _over(b); c = p.at['chest']; k = b.upper / BODY['M'].upper; a = noise(t, 301, 1.0, ((1, .5), (3, .4), (5, .3))); e = noise(t, 302, 1.0, ((2, .5), (4, .4), (7, .3)))
    loose(p, 'L', t); return p.hand('R', c + V(.15 + .04 * a, -.15 + .05 * e, -.27) * k, V(-.4 + .2 * a, .4 + .2 * e, -.85), unit(V(-.6, .55 + .3 * e, .3)), V(1, -1, .35), CUP)
@clip('arm_brace', frames=4, seconds=6.0)
def _(b, t):
    # A fast train goes by: one hand holds the cloth down, the other arm stays close.
    p = _over(b); c = p.at['chest']; k = b.upper / BODY['M'].upper
    p.hand('R', c + V(.05, -.24, -.17) * k, V(-.8, -.55, -.15), V(.0, .0, 1), V(1, -.3, .4), CUP); return loose(p, 'L', t, fore=.45, out=.06)
@clip('arm_hunch', frames=4, seconds=6.0)
def _(b, t): p = _over(b); p.shoulders('L', .16, .1).shoulders('R', .16, .1); return folded(p, t)
@clip('arm_carry', frames=4, seconds=6.0)
def _(b, t):
    # Something heavy in the hand while walking: the arm hangs still.
    p = _over(b)
    for s in 'LR': p.arm(s, V(SIDE[s] * .15, -1, .02), V(SIDE[s] * .08, -1, -.08), twist=.1, curl=FIST)
    return p
# What the working people of a station do with their arms (game/platform_life_figures.gd). The shader has room for 64 clips that a pose
# set can name; these are never in a set, only laid over an arm by their rows, so they stay the last ones here.
@clip('arm_flag', frames=4, seconds=5.0)
def _(b, t):
    # The flag shown to a train: the arm straight out before them and to the side, the fist round the stick, the thumb up.
    p = _over(b); r = (b.upper + b.fore) * .97; k = math.sin(TAU * t) * .006; loose(p, 'L', t)
    return p.hand('R', p.at['arm_R'] + V(.62, .0 + k, -.78) * (r + .06), V(.55, -.20, -.81), V(-.82, .0, -.57), V(.7, -1, .2), FIST)
@clip('arm_load', frames=4, seconds=6.0)
def _(b, t):
    # A load on the head, one hand flat against its side.
    p = _over(b); loose(p, 'L', t); return p.hand('R', p.at['head'] + V(.262, .255, -.03), V(-.12, 1, -.15), V(-1, -.10, .0), V(1, -.35, -.55), FLAT)
@clip('arm_wave', frames=16, seconds=1.3)
def _(b, t):
    p = _over(b); k = b.upper / BODY['M'].upper; w = math.sin(TAU * t); loose(p, 'L', t)
    return p.hand('R', p.at['arm_R'] + V(.17 + .10 * w, .42, -.16) * k, V(.05 + .42 * w, 1, -.08), V(.0, .08, -1), V(1, -.8, .1), FLAT)
@clip('arm_sweep', frames=4, seconds=6.0)
def _(b, t):
    # Both hands on the pole of a long broom, which goes from before the breast to the floor ahead.
    p = _over(b); k = b.upper / BODY['M'].upper; top = p.at['chest'] + V(.03, -.20, -.21) * k; along = V(0, -.680, -.733)
    p.hand('R', top, V(-.82, -.42, -.39), V(-.35, .20, .92), V(1, -.6, .4), FIST); return p.hand('L', top + along * .21 * k, V(.82, -.42, -.39), V(.20, -.62, .75), V(-1, -.6, .4), FIST)
# What people do beside the line (game/line_life.gd, whose materials have a list of clips of their own: never in a set either).
def stoop(b, pitch, bend, back=.17, drop=.05, wide=.14, turn=0.0, stagger=.05):
    """Bent at the hips, which go back as the trunk goes forward, the knees a little slack, both feet flat."""
    k = b.hip_y / BODY['M'].hip_y; p = Pose(b, V(0, b.hip_y - drop * k, b.hip_z + back * k)); p.pelvis(pitch); p.spine(bend, 0, turn)
    for s in 'LR': p.foot(s, V(SIDE[s] * wide * k, b.ankle, b.hip_z + (stagger if s == 'R' else -stagger) * k), yaw=.16, knee=V(SIDE[s] * .15, .1, -1))
    return p
def fist_on(axis, palm):
    """(fingers, palm) of a right hand closed round a rod, the thumb along `axis`; `palm` where the palm faces, about."""
    d = unit(axis); n = unit(np.asarray(palm, float) - d * np.dot(palm, d)); return cross(n, d), n
@clip('work_field', frames=24, seconds=5.4, eyes=2)
def _(b, t):
    # Transplanting: the left hand keeps the bunch by the knee, the right takes from it and sets into the mud, twice in a round, right and left.
    k = b.hip_y / BODY['M'].hip_y; u = (t * 2) % 1; far = .12 if t < .5 else -.04; p = stoop(b, 1.24 + .05 * math.sin(TAU * t), .50, .21, .17)
    bunch = V(-.12, .40, -.30) * k; mud = V(far, .20, -.38) * k; d = smooth(.08, .42, u) * (1 - smooth(.56, .94, u)); at = bunch + (mud - bunch) * d + V(.09 * k * (1 - d), .03 * k * math.sin(math.pi * d), 0)
    p.hand('L', bunch, V(.35, -.60, -.70), V(.75, .0, .55), V(-1, .3, .3), CUP); return p.hand('R', at, V(-.15, -.88, -.42), V(-.75, .1, .5), V(1, .4, .3), PINCH).look(0, -.30)
@clip('work_wash', frames=20, seconds=1.9, eyes=2)
def _(b, t):
    # Both hands swing the wet cloth up over the head and beat it on the stone before them.
    k = b.hip_y / BODY['M'].hip_y; u = smooth(.10, .55, t) * (1 - smooth(.60, .80, t)); p = stoop(b, mix(.80, .22, u), mix(.38, -.04, u), mix(.15, .04, u), mix(.06, .03, u), .16, 0, .09)
    mid = (p.at['arm_L'] + p.at['arm_R']) / 2; a = mix(-.95, 1.15, u); way = V(.10 * u, math.sin(a), -math.cos(a)); r = (b.upper + b.fore) * mix(.94, .72, math.sin(math.pi * min(u * 1.05, 1)) * .5 + .5 * u)
    for s in 'LR':
        sx = SIDE[s]; p.hand(s, mid + way * r + V(sx * .035 * k, 0, 0), V(-sx * .15, way[1], way[2]), V(-sx, .0, .05), V(sx * 1, -.5, .2), FIST)
    return p.look_level(0, mix(.55, .15, u))
def _bar(b, u, pitch, bend):
    k = b.hip_y / BODY['M'].hip_y; p = stoop(b, pitch, bend, mix(.10, .03, u), mix(.07, .02, u), .15, 0, .08); at = V(.05, 1.02 + .24 * u, -.44) * k; f, n = fist_on((0, 1, 0), (-.9, 0, .42))
    p.hand('R', at, f, n, V(1, -.4, .3), FIST); return p.hand('L', at + V(0, -.27, 0) * k, f * V(-1, 1, 1), n * V(-1, 1, 1), V(-1, -.4, .3), FIST)
@clip('work_bar', frames=20, seconds=2.7, eyes=2)
def _(b, t): u = smooth(.05, .50, t) * (1 - smooth(.60, .76, t)); return _bar(b, u, mix(.62, .20, u), mix(.34, .10, u)).look_level(0, .50)
@clip('work_bar_rest', frames=8, seconds=11.0)
def _(b, t):
    # At ease, the bar upright beside them.
    p = stand(b, t, .8, seed=331, sway=.3); k = b.hip_y / BODY['M'].hip_y; f, n = fist_on((0, 1, 0), (-.9, 0, .42)); loose(p, 'L', t)
    return p.hand('R', V(.33, 1.02, -.24) * k, f, n, V(.6, -1, .4), FIST).look_level(0, .03)
@clip('work_sweep', frames=20, seconds=2.6, eyes=2)
def _(b, t):
    w = math.sin(TAU * t); p = stoop(b, .28, .24, .06, .03, .13, .30 * w, .10); k = b.upper / BODY['M'].upper; q = p.turn['chest']; c = p.at['chest']; along = unit(V(.10 * w, -.72, -.69)); top = c + rot(q, V(.02, -.20, -.21) * k)
    p.hand('R', top, V(-.82, -.42, -.39), V(-.35, .20, .92), V(1, -.6, .4), FIST); p.hand('L', top + along * .18 * k, V(.82, -.42, -.39), V(.20, -.62, .75), V(-1, -.6, .4), FIST)
    return p.look_level(.18 * w, .55)
@clip('work_cast', frames=16, seconds=9.0)
def _(b, t):
    p = stand(b, t, -.8, seed=341, sway=.3); k = b.upper / BODY['M'].upper; f, n = fist_on((0, .40, -.92), (-1, 0, 0)); loose(p, 'L', t, fore=.5)
    return p.hand('R', V(b.rest['arm_R'][0] - .02 * k, b.rest['arm_R'][1] - (.24 - .012 * noise(t, 341, 1.0)) * k, b.hip_z - .36 * k), f, n, V(.7, -1, .3), FIST).look_level(0, .14)
@clip('work_play', frames=20, seconds=1.25)
def _(b, t):
    # A child who cannot stand still: from one leg to the other, the arms anywhere.
    k = b.hip_y / BODY['M'].hip_y; two = (t * 2) % 1; up = 4 * two * (1 - two) * .10; land = max(0.0, 1 - min(two, 1 - two) * 7); w = math.sin(TAU * t); p = Pose(b, V(.03 * w * k, b.hip_y + (up - .035 - .05 * land) * k, b.hip_z)); p.pelvis(.05, .05 * w, .12 * w); p.spine(.06, -.08 * w, -.16 * w)
    for s in 'LR':
        sx = SIDE[s]; high = max(0.0, w * -sx) * .17; p.foot(s, V(sx * .10 * k, b.ankle + (up + high) * k, b.hip_z + high * .5 * k), pitch=-.5 * min(1, high * 6 + up * 5), yaw=.12)
        v = math.sin(TAU * (t + (.12 if s == 'L' else .55))); p.arm(s, V(sx * (.75 + .30 * v), -.60 + .45 * v, -.25), V(sx * (.45 + .30 * v), .25 + .60 * v, -.75), twist=.2, curl=SOFT)
    return p.look_level(.10 * w, .02)
@clip('sit_ride', frames=20, seconds=1.2)
def _(b, t):
    # On a roadster bicycle whose saddle is where the seat of a chair is (ll_bicycle): the crank .14 m before the hips' mark and .20 under the feet's floor.
    p = sit(b, 0, recline=-.24 if b.sex == 'M' else -.40, bend=.20 if b.sex == 'M' else .28, seed=351, breath=0)
    for s in 'LR':
        a = TAU * (t + (.5 if s == 'L' else 0)); sx = SIDE[s]; p.foot(s, V(sx * .105, -.20 + .165 * math.cos(a) + b.ankle + .02, -.14 - .165 * math.sin(a) + .11), pitch=-.10 - .22 * math.sin(a), knee=V(sx * .10, .4, -1))
        p.hand(s, V(sx * .235, .535, -.50), V(0, .43, -.90), V(0, -.90, -.43), V(sx, -.6, .4), FIST)
    return p.look_level(0, .02)
def _astride(b, t, bars, pegs, recline, bend, down=None, seed=361):
    """On a two-wheeler (game/road_vehicles.gd): grips and the soles of the feet, as places from the middle of the seat's floor; `down`: where the left foot stands when it waits."""
    p = sit(b, t, recline=recline, bend=bend, seed=seed, breath=.6)
    for s in 'LR':
        sx = SIDE[s]; x, y, z = down if down is not None and s == 'L' else pegs; low = down is not None and s == 'L'; tip = low and b.sex != 'M'      # (shorter legs reach the road with the ball of the foot)
        p.foot(s, V(sx * x, y + b.ankle + (.095 if tip else .03 if low else 0), z), pitch=-.55 if tip else -.12 if low else .05, yaw=.25 if low else .12, knee=V(sx * (.5 if low else .32), .35, -1), toes=.5 if tip else .12 if low else 0)
        p.hand(s, V(sx * bars[0], bars[1], bars[2]), V(sx * -.10, .30, -.95), V(0, -.94, -.34), V(sx * .8, -.8, .3), FIST)
    return p.look_level(0, .02)
@clip('sit_moto', frames=4, seconds=4)
def _(b, t): return _astride(b, t, (.29, .655, -.49), (.17, -.03, -.13), -.22, .22)
@clip('sit_moto_stop', frames=4, seconds=5)
def _(b, t): return _astride(b, t, (.29, .655, -.49), (.17, -.03, -.13), -.16, .20, down=(.30, -.37, -.08), seed=363)
@clip('sit_scoot', frames=4, seconds=4)
def _(b, t): return _astride(b, t, (.28, .69, -.55 if b.sex == 'M' else -.50), (.11, .03, -.34 if b.sex == 'M' else -.30), -.16 if b.sex == 'M' else -.24, .16, seed=365)
@clip('sit_scoot_stop', frames=4, seconds=5)
def _(b, t): return _astride(b, t, (.28, .69, -.55 if b.sex == 'M' else -.50), (.11, .03, -.34 if b.sex == 'M' else -.30), -.12 if b.sex == 'M' else -.22, .14, down=(.27, -.35, -.12), seed=367)
@clip('sit_ride_stop', frames=4, seconds=5)
def _(b, t): return _astride(b, t, (.235, .535, -.50), (.105, -.06, -.16), -.22 if b.sex == 'M' else -.38, .20, down=(.24, -.415, -.06), seed=369)

# ================================================================ walking
DUTY = .62; LEVELS = 7; PHASES = 24; LEVEL = .26     # stride (two steps) from 0 to 1.56 m in seven, a cycle in 24 moments
SHIFT = .055; RISE = .20; EARLY = .06      # the feet that far behind the middle of the hips; when the heel leaves the ground
def push_of(phase, push): return push * (smooth(DUTY - RISE, DUTY + .10, phase) * (1 - EARLY) + EARLY * smooth(DUTY - .32, DUTY - .10, phase))
def foot_path(b, phase, stride, skirt):
    """The ankle against the middle of the hips (ahead, height) and the pitch of the foot. On the ground the sole does not
    move: the foot rolls from the heel, lies flat, and rises over the ball with the toes left flat. Times and angles as in
    the recorded walks: heel down with the toes 22 degrees up, flat after an eighth of the cycle, the heel leaves the ground
    slowly from two fifths on and quickly from a half, 60 degrees when the toes leave."""
    amp = min(stride / 1.2, 1.15); r = b.rest; a = stride * (DUTY * .5 - SHIFT)
    toe = V(r['toe_L'][2] - r['foot_L'][2], r['toe_L'][1] - b.ankle); heel = V(.052, -b.ankle + .010)     # from the ankle: (back, up)
    strike, push = ((.38, 1.05) if not skirt else (.16, .62)); strike *= amp; push *= amp
    def at(p, pitch):
        # The foot turned about whichever part of it is on the ground: (back, up); toes up turns ahead up.
        x = -(a - stride * p); c, s = math.cos(pitch), math.sin(pitch); piv = heel if pitch > 0 else toe; v = -piv
        return V(x + piv[0] + c * v[0] + s * v[1], b.ankle + piv[1] - s * v[0] + c * v[1])
    down = lambda q: strike * (1 - smooth(0, .12, q)) - push_of(q, push)
    if phase < DUTY: pitch = down(phase); p = at(phase, pitch); return -p[0], p[1], pitch
    u = (phase - DUTY) / (1 - DUTY); e = 1e-3; p0 = at(DUTY, down(DUTY)); p1 = at(0.0, strike)
    v0 = (p0 - at(DUTY - e, down(DUTY - e))) / e * (1 - DUTY); v1 = (at(e, down(e)) - p1) / e * (1 - DUTY) * .3
    h = ((2*u**3 - 3*u*u + 1), (u**3 - 2*u*u + u), (3*u*u - 2*u**3), (u**3 - u*u)); p = p0 * h[0] + v0 * h[1] + p1 * h[2] + v1 * h[3]
    lift = (.035 if not skirt else .024) * amp * math.sin(math.pi * u) ** 2
    pitch = mix(down(DUTY), -push, smooth(0, .25, u)); pitch = mix(pitch, strike, smooth(.25, .92, u)); return -p[0], p[1] + lift, pitch

HIPS = {}
def hip_drop(b, stride, skirt):
    """How far the hips of a walker are below standing, so that both legs reach the ground all through the cycle: one even
    curve (lowest just after the heel comes down, highest over the standing leg), never a jerk where a leg runs out."""
    key = (b.sex, round(stride, 3), skirt)
    if key not in HIPS:
        amp = min(stride / 1.2, 1.3); bob = .015 * amp * amp * b.hip_y / .92; need = .004
        for i in range(96):
            ph = i / 96; ah, y, _ = foot_path(b, ph, stride, skirt); reach = (b.thigh + b.shin) * (.9985 - .0016 * min(amp, 1))
            high = math.sqrt(max(reach ** 2 - ah ** 2 - .01 ** 2, .01)) + y; need = max(need, b.hip_y - high - bob * math.cos(2 * TAU * (ph - .02)))
        HIPS[key] = (need + .0008 * amp, bob)
    return HIPS[key]

def walk_moment(b, stride, phase, skirt):
    amp = min(stride / 1.2, 1.15); w = b.sex == 'W'; c, s = math.cos(TAU * phase), math.sin(TAU * phase); wide = .092 * (1 - .28 * min(amp, 1)) * b.hip_y / .92
    paths = {'L': foot_path(b, phase % 1, stride, skirt), 'R': foot_path(b, (phase + .5) % 1, stride, skirt)}; low, bob = hip_drop(b, stride, skirt)
    hip = V(-.018 * amp * math.sin(TAU * (phase - .06)), b.hip_y - low - bob * math.cos(2 * TAU * (phase - .02)), b.hip_z)
    yaw = .085 * amp * c * (.7 if skirt else 1); roll = (.040 if not w else .058) * amp * math.sin(TAU * phase + .3)
    p = Pose(b, hip); p.pelvis(.01 * amp, -roll, yaw); p.spine(.0 if w else -.02, roll * .9, -yaw - .10 * amp * c)
    for sd in 'LR':
        ah, y, pitch = paths[sd]; sx = SIDE[sd]
        p.foot(sd, V(sx * wide, y, b.hip_z - ah), pitch=pitch, yaw=.09, knee=V(sx * .04, 0, -1), toes=max(0.0, -pitch) if not (phase + (.5 if sd == 'R' else 0)) % 1 > DUTY else max(0.0, -pitch) * .35)
    for sd in 'LR':
        # Arms hang and swing: a tenth of a turn in all, the forearm a little later than the upper arm.
        sx = SIDE[sd]; g = 1 if sd == 'R' else -1; sw = g * math.cos(TAU * (phase - .02)) * amp; lag = g * math.cos(TAU * (phase - .08)) * amp
        ahead = (.17 if not w else .21) * sw - .05; el = ahead + .24 + .05 * amp + .10 * max(0.0, lag) + .04 * lag; out = .11
        p.shoulders(sd, 0, .04 * sw); p.arm(sd, V(sx * out, -math.cos(ahead), -math.sin(ahead)), V(sx * .03, -math.cos(el), -math.sin(el)), twist=.12, curl=SOFT)
    p.look_level(.02 * math.sin(TAU * phase), .03 + .008 * math.cos(2 * TAU * phase)); return p

# ================================================================ which poses go together: a person keeps to one set and changes within it
SETS = [      # name, [(clip, share)] at most 4
    ('sit_quiet', [('sit_ease', 3), ('sit_wait', 3), ('sit_clasped', 2), ('sit_relaxed', 2)]),
    ('sit_easy', [('sit_relaxed', 4), ('sit_slump', 3), ('sit_ease', 2), ('sit_forward', 1)]),
    ('sit_folded', [('sit_fold', 4), ('sit_ankles', 2), ('sit_wait', 1), ('sit_slump', 1)]),
    ('sit_curious', [('sit_look', 2), ('sit_ankles', 2), ('sit_ease', 2), ('sit_lap', 2)]),
    ('sit_armrests', [('sit_arms', 5), ('sit_wait', 2), ('sit_clasped', 1)]),
    ('sit_window_L', [('sit_sill_L', 5), ('sit_chin_L', 3), ('sit_clasped', 1)]),
    ('sit_window_R', [('sit_sill_R', 5), ('sit_chin_R', 3), ('sit_clasped', 1)]),
    # (whoever holds a thing holds it all the time: nothing appears in a hand or goes from it)
    ('sit_with_phone', [('sit_phone', 3), ('sit_phone_low', 2)]),
    ('sit_calling', [('sit_call', 1)]),
    ('sit_reading', [('sit_paper', 1)]),
    ('sit_with_bag', [('sit_bag', 1)]),
    ('sit_dozing', [('sit_doze_down', 2), ('sit_doze_side', 1)]),
    ('sit_dozing_L', [('sit_doze_L', 1)]),
    ('sit_dozing_R', [('sit_doze_R', 1)]),
    ('sit_talking_L', [('sit_talk_L', 6), ('sit_lap', 1), ('sit_clasped', 1)]),
    ('sit_talking_R', [('sit_talk_R', 6), ('sit_lap', 1), ('sit_clasped', 1)]),
    ('sit_bench', [('sit_forward', 3), ('sit_look', 3), ('sit_lap', 3)]),      # (without a backrest)
    ('sit_bench_phone', [('sit_phone_low', 1)]),
    ('sit_crossed', [('sit_crossed', 6), ('sit_ankles', 1), ('sit_fold', 1)]),
    # (within a set all stand on the same leg: feet stay where they are)
    ('stand_loose', [('stand_wait_L', 3), ('stand_ease_L', 3), ('stand_listen_L', 2)]),
    ('stand_loose_R', [('stand_wait_R', 3), ('stand_ease_R', 3), ('stand_listen_R', 2)]),
    ('stand_behind', [('stand_behind', 5), ('stand_ease_L', 1), ('stand_wait_L', 2)]),
    ('stand_front', [('stand_front', 5), ('stand_listen_L', 2), ('stand_fold', 1)]),
    ('stand_folded', [('stand_fold', 6), ('stand_ease_L', 1), ('stand_wait_L', 1)]),
    ('stand_hip', [('stand_hip_L', 3), ('stand_ease_L', 2), ('stand_wait_L', 2)]),
    ('stand_with_phone', [('stand_text', 1)]),
    ('stand_calling', [('stand_call', 1)]),
    ('stand_with_bag', [('stand_carry', 3), ('stand_bag', 1)]),
    ('stand_talking', [('stand_chat', 4), ('stand_listen_L', 2)]),
    # (at a coach's door; the hand stays on the rail)
    ('door_rail_L', [('door_rail_L', 3), ('door_watch_L', 3)]),
    ('door_rail_R', [('door_rail_R', 3), ('door_watch_R', 3)]),
    ('door_rails', [('door_rails', 1)]),
    ('door_lean_L', [('door_lean_L', 1)]),
    ('door_lean_R', [('door_lean_R', 1)]),
    ('door_step_L', [('sit_step_L', 1)]),
    ('door_step_R', [('sit_step_R', 1)]),
    # (on the floor)
    ('floor_crossed', [('sit_cross_lap', 3), ('sit_cross_knees', 3)]),
    ('floor_knees', [('sit_knees_up', 1)]),
]

def finish(p, plumb=False):
    """The bones no pose sets by hand: plait and pallu, what is held."""
    b = p.b; turn, at = p.done(); rel = lambda bone, v: at[INDEX[bone]] + rot(turn[INDEX[bone]], v)
    for s in 'LR':
        k = INDEX['prop_' + s]; h = INDEX['hand_' + s]; turn[k] = turn[h]; at[k] = at[h] + rot(turn[h], b.grip[s] - b.rest['hand_' + s])
        if plumb: turn[k] = frame(b.point[s], b.palm[s], V(0, -1, 0), rot(turn[h], b.palm[s]) * V(1, 0, 1))      # (a bag hangs straight down whatever the hand does)
    k = INDEX['prop_lap']; q, a = turn[INDEX['pelvis']], at[INDEX['pelvis']]
    if hasattr(p, 'paper'): at[k], turn[k] = p.paper
    elif hasattr(p, 'bag'): at[k], turn[k] = p.bag
    else: turn[k] = q; at[k] = a + rot(q, b.rest['prop_lap'] - b.rest['pelvis'])
    return turn, at

def build(sex, log=True):
    b = BODY[sex]; rows = []; table = []
    for name, frames, seconds, f, o in CLIPS:
        first = len(rows); short = 0; tw = [0, 0]
        def note(p):
            nonlocal short
            rows.append(finish(p, o.get('prop') == 4)); short = max(short, getattr(p, 'short', 0))
            for s, v in getattr(p, 'twist', {}).items(): tw[0] = max(tw[0], abs(v[0])); tw[1] = max(tw[1], abs(v[1]))
        if isinstance(f, dict):
            m = move(who(b, f['move']), f['flip']); start, end = f['every']; whole = end is None; end = min(end or m.seconds - .1, m.seconds - .1); lap_s = 0 if whole else 1.5
            seconds = end - start - lap_s; frames = max(4, round(seconds * f['step'])); one = (lambda x: seated_as(b, f['move'], x, f['flip'], f['legs'], f['lean'])) if name.startswith('sit') else (lambda x: at_ear(standing_as(b, f['move'], x, f['flip'])) if name == 'stand_call' else standing_as(b, f['move'], x, f['flip']))
            for i in range(frames): note(one(start + seconds * i / frames))
            for i in range(frames):      # (the last second and a half runs into the beginning)
                x = seconds * i / frames
                if x < lap_s:
                    T0, A0 = rows[first + i]; T1, A1 = finish(one(start + seconds + x), o.get('prop') == 4); w = smooth(0, lap_s, x)
                    s_ = np.where(np.sum(T0 * T1, 1) < 0, -1.0, 1.0)[:, None]; T = T1 * (1 - w) + T0 * s_ * w; rows[first + i] = (T / np.linalg.norm(T, axis=1)[:, None], A1 * (1 - w) + A0 * w)
        else:
            for i in range(frames): note(f(b, i / frames))
        if name.startswith(('stand', 'work')): skirts(rows[first:], b, 0, more=.035 if name.startswith('work') and b.sex != 'M' else 0.0)
        hang(rows[first:], b, ['hair1', 'hair2', 'hair3'], behind(b, .012)); hang(rows[first:], b, ['pallu1', 'pallu2', 'pallu3'], behind(b, .02))
        table.append(dict(name=name, row=first, frames=frames, seconds=round(seconds, 3), eyes=o.get('eyes', 0), prop=o.get('prop', 0), talks=o.get('talks', 0), still=o.get('still', 0), plain=o.get('plain', 0)))
        if log and (short > .003 or tw[0] > 1.7 or tw[1] > 1.7): print('  look at', sex, name, 'out of reach by %.3f' % short, 'arm twist %.2f, forearm %.2f' % tuple(tw))
    walks = {}
    for skirt in (0, 1):
        walks['skirt' if skirt else 'plain'] = len(rows)
        for lv in range(LEVELS):
            first = len(rows)
            for i in range(PHASES): rows.append(finish(walk_moment(b, lv * LEVEL, i / PHASES, skirt)))
            if skirt: skirts(rows[first:], b, 2, .25, over=b.sex != 'M', behind=True)
            elif b.sex != 'M': skirts(rows[first:], b, 2, .15, more=.02)      # (a kurta's panels go with the thighs)
            swayp = lambda i, a, lv=lv: V(.05 * min(lv * LEVEL, 1) * math.sin(TAU * (i / PHASES - .12)), 0, .05 * min(lv * LEVEL, 1) * (1 + math.cos(2 * TAU * i / PHASES)) * .5)
            hang(rows[first:], b, ['hair1', 'hair2', 'hair3'], behind(b, .012), .35, swayp); hang(rows[first:], b, ['pallu1', 'pallu2', 'pallu3'], behind(b, .02), .3, swayp)
    # (A turn and its opposite sign are the same turn: neighbours in time get the same sign, so the shader may mix them plainly.)
    T = np.array([r[0] for r in rows]); A = np.array([r[1] for r in rows]); T[(T[:, :, 0] < 0)] *= -1
    chest = INDEX['chest']; upper = [i for i, n in enumerate(NAMES) if over_chest(n)]
    for i in range(len(T)):
        q = conj(T[i, chest]); c = A[i, chest].copy()
        for k in upper: A[i, k] = rot(q, A[i, k] - c); T[i, k] = qmul(q, T[i, k])
    T[(T[:, :, 0] < 0)] *= -1
    # Where the hand with an umbrella is, and the head over it: the arm of arm_umbrella on the trunk of the pose kept under one.
    row = {c['name']: c['row'] for c in table}; hold = {}
    for how in ('stand', 'sit'):
        r = row[how + '_umbrella']; on = lambda i, k: [round(float(x), 4) for x in A[r, chest] + rot(T[r, chest], A[i, INDEX[k]])]
        hold[how] = dict(hand=on(row['arm_umbrella'], 'prop_R'), down=on(r, 'prop_R'), head=on(r, 'head'))
    # The hands of the station's people, on the trunk of the same pose.
    for name in ('arm_flag', 'arm_load', 'arm_sweep', 'arm_carry'): r = row['stand_umbrella']; hold[name] = {s: [round(float(x), 4) for x in A[r, chest] + rot(T[r, chest], A[row[name], INDEX['prop_' + s]])] for s in 'LR'}
    # And where the hand on a coach's rail is, by the pose set (game/train_life.gd puts the person where that is at the rail).
    for way, name in [('door_%s_%s' % (w, s), '%s_%s' % ({'step': 'sit_step', 'rail': 'door_rail', 'lean': 'door_lean'}[w], s)) for w in ('rail', 'lean', 'step') for s in 'LR']:
        r = row[name]; i = INDEX['prop_' + name[-1]]; hold[way] = [round(float(x), 4) for x in A[r, chest] + rot(T[r, chest], A[r, i])]
    return T, A, table, walks, hold

def over_chest(n):
    """Bones whose rows are kept against the chest, so that arms and heads of one movement fit on the trunk of another."""
    return n in ('neck', 'head', 'jaw', 'eye_L', 'eye_R', 'lid_L', 'lid_R', 'prop_R', 'prop_L') or n.startswith(('clav', 'arm', 'fore', 'hand', 'thumb', 'index', 'middle', 'ring', 'little', 'hair', 'pallu'))

def sit_bind(sex):
    """The SIT bind pose of skeleton.py in the game's axes: turns of thighs and shins, joints of all bones."""
    b = BODY[sex]; r = b.rest; y, z = SIT_HIP[sex]; move = V(0, y - b.hip_y, z - b.hip_z); J = {n: r[n] + move for n in NAMES}; Q = {n: V(1, 0, 0, 0) for n in NAMES}
    def sw(a, d):
        a = unit(a); d = unit(d); q = about(V(1, 0, 0), -(math.atan2(-d[2], -d[1]) - math.atan2(-a[2], -a[1])) * -1); return qmul(swing(rot(q, a), d), q)
    for s in 'LR':
        sx = SIDE[s]; q1 = sw(r['shin_' + s] - r['thigh_' + s], V(sx * .08, -.06, -1)); q2 = sw(r['foot_' + s] - r['shin_' + s], V(sx * .02, -1, -.10))
        h = J['thigh_' + s]; k = h + rot(q1, r['shin_' + s] - r['thigh_' + s]); f = k + rot(q2, r['foot_' + s] - r['shin_' + s])
        Q['thigh_' + s] = q1; Q['shin_' + s] = q2; J['shin_' + s] = k; J['foot_' + s] = f; J['toe_' + s] = f + r['toe_' + s] - r['foot_' + s]
    return Q, J

def main():
    out = HERE
    for a in sys.argv[1:]:
        if a.startswith('--out='): out = Path(a[6:])
    data = []; info = dict(bones=NAMES, over_chest=[int(over_chest(n)) for n in NAMES], walk=dict(levels=LEVELS, phases=PHASES, stride=LEVEL, duty=DUTY), sets=[dict(name=n, clips=[c for c, _ in l], share=[w for _, w in l]) for n, l in SETS], bodies={})
    total = 0
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(3) as pool: built = dict(zip('MWC', pool.map(build, 'MWC')))
    for sex in 'MWC':
        T, A, table, walks, hold = built[sex]; n = len(T)
        block = np.zeros((n, len(NAMES), 2, 4), np.float32); block[:, :, 0] = T[:, :, [1, 2, 3, 0]]; block[:, :, 1, :3] = A; data.append(block)
        for c in table: c['row'] += total
        Q, J = sit_bind(sex); b = BODY[sex]
        info['bodies'][sex.lower()] = dict(clips=table, hold=hold, walk={k: v + total for k, v in walks.items()}, joints=[[round(float(x), 5) for x in b.rest[n_]] for n_ in NAMES], sit_joints=[[round(float(x), 5) for x in J[n_]] for n_ in NAMES],
            sit_turns={n_: [round(float(x), 6) for x in Q[n_][[1, 2, 3, 0]]] for n_ in NAMES if n_[:5] in ('thigh', 'shin_')}, grip={s: [round(float(x), 5) for x in b.grip[s]] for s in 'LR'}, point={s: [round(float(x), 5) for x in b.point[s]] for s in 'LR'}, palm={s: [round(float(x), 5) for x in b.palm[s]] for s in 'LR'}, hip=[round(b.hip_y, 5), round(b.hip_z, 5)])
        total += n
    all_ = np.concatenate(data); info['rows'] = total
    (out / 'poses.bin').write_bytes(all_.tobytes()); (out / 'poses.json').write_text(json.dumps(info, separators=(',', ':')))
    print('poses: %d rows, %.1f MB, %d clips' % (total, all_.nbytes / 1e6, len(CLIPS)))
if __name__ == '__main__': main()
