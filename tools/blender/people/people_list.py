"""Who the heads are: settings of the base shape, the skin, the hair. (Nobody real: numbers and noise.)"""
import math
import numpy as np
import hair as H, worn as W

def w01(mesh, k, line, s):
    at, n = H.woman_back(mesh, k, line, part=0.0, knot=(0, 1.0, -.50), volume=.0045, seed=1); H.baby(mesh, k, line, 16, 1, reach=130); H.bun(mesh, k, at, n, .033, 1); W.studs(mesh, k); W.pottu(mesh, k)
def m01(mesh, k, line, s):
    H.man_short(mesh, k, line, part=.034, top=.0145, seed=2, cards=85, back_cards=52); H.moustache(mesh, s, k, 1.0, 2, paint=hasattr(s, 'lin')); W.spectacles(mesh, k); W.sandal(mesh, k, 2)
def w02(mesh, k, line, s):
    at, n = H.woman_back(mesh, k, line, part=.012, knot=(0, 1.0, -.42), volume=.0062, seed=3, relaxed=.002); H.baby(mesh, k, line, 18, 3, reach=130); H.plait(mesh, k, at, n, .36, .0100, 3); W.studs(mesh, k, .0024); W.pottu(mesh, k, .0024)

# --- the rest of the set
def drawn(s): return hasattr(s, 'lin')
def w03(mesh, k, line, s):      # an old woman: thin grey hair in a small knot
    at, n = H.woman_back(mesh, k, line, part=0.0, knot=(0, 1.0, -.55), volume=.0022, seed=5, wisps=12); H.baby(mesh, k, line, 14, 5, reach=130); H.bun(mesh, k, at, n, .023, 5); W.studs(mesh, k, .0032); W.spectacles(mesh, k, some=0, wide=.0225, high=.0170, square=.55)
SCARF4 = dict(high=.041, wide=.0660, low=.003)
def w04(mesh, k, line, s): W.scarf(mesh, k, 4, **SCARF4)
def w05(mesh, k, line, s):      # a young woman with her hair open
    H.loose(mesh, k, line, part=-.018, length=.215, volume=.0085, seed=6, wave=.003); H.baby(mesh, k, line, 12, 6, reach=110); W.studs(mesh, k, .0022)
def w06(mesh, k, line, s):      # a heavy woman, bun with jasmine
    at, n = H.woman_back(mesh, k, line, part=0.0, knot=(0, 1.0, -.40), volume=.0040, seed=8); H.baby(mesh, k, line, 14, 8, reach=130); H.bun(mesh, k, at, n, .037, 8); up = np.array((0, 0, 1.0)); a = np.cross(up, n); a /= np.linalg.norm(a); b = np.cross(n, a)
    W.jasmine(mesh, k, [(at + (a * math.cos(w) * 1.05 + b * math.sin(w)) * (.041 + .004 * (i % 2)) + n * (.007 + .004 * (i % 2)), n + .8 * (a * math.cos(w) + b * math.sin(w))) for i, w in enumerate(np.linspace(-.35, math.pi + .35, 60))], size=.0040, seed=8); W.studs(mesh, k, .0034); W.pottu(mesh, k, .0042)
def w07(mesh, k, line, s):      # thin, long face, pony tail, spectacles
    at, n = H.woman_back(mesh, k, line, part=-.022, knot=(0, 1.0, -.16), volume=.0050, seed=9); H.baby(mesh, k, line, 18, 9, reach=130); H.ponytail(mesh, k, at, n, .27, 9); W.studs(mesh, k, .0020); W.spectacles(mesh, k, some=0, wide=.0240, high=.0150, square=.85)
def w08(mesh, k, line, s):      # grey hair cut short
    H.man_short(mesh, k, line, part=-.030, top=.0090, side=.0058, nape=.0050, seed=11, cards=60, back_cards=60, full=1.0); W.studs(mesh, k, .0026)
def w09(mesh, k, line, s):      # an older woman under a scarf
    W.scarf(mesh, k, 9, high=.034, wide=.0635, low=.006, fold=1.5)
def m02(mesh, k, line, s):      # young: short sides, longer top, a trimmed beard
    H.man_short(mesh, k, line, part=-.037, top=.0165, side=.0018, nape=.0012, seed=22, cards=100, back_cards=50, wild=1.3); H.beard(mesh, s, k, .0045, 2, 170, dense=.8, paint=drawn(s)); H.moustache(mesh, s, k, .55, 2, wide=.92, paint=drawn(s))
def m03(mesh, k, line, s):      # old, bald over the top
    if drawn(s): H.cropped(s, k)
    H.moustache(mesh, s, k, 1.1, 3, grey=.75, wide=.92, paint=drawn(s))
def m04(mesh, k, line, s):      # round face, hair thinning at the temples
    H.man_short(mesh, k, line, part=-.030, top=.0085, side=.0034, seed=4, cards=70, back_cards=48); H.moustache(mesh, s, k, .8, 4, wide=1.0, paint=drawn(s))
def m05(mesh, k, line, s):      # curls and a full beard
    H.crop(mesh, k, line, top=.024, side=.0065, seed=5, tufts=170, curl=True, long=(.016, .026), rise=.30); H.beard(mesh, s, k, .015, 5, 200, cheek=.3, paint=drawn(s)); H.moustache(mesh, s, k, 1.0, 5, wide=1.05, paint=drawn(s))
def m06(mesh, k, line, s):      # prayer cap, grey beard
    H.crop(mesh, k, line, top=.002, side=.0034, seed=6, tufts=0); W.cap(mesh, k, line, seed=6); H.beard(mesh, s, k, .024, 6, 280, cheek=.1, paint=drawn(s), grey=.6); H.moustache(mesh, s, k, .5, 6, grey=.5, paint=drawn(s))
def m07(mesh, k, line, s):      # a student, wavy hair falling to the side
    H.man_short(mesh, k, line, part=-.024, top=.0185, side=.0055, nape=.0045, seed=7, cards=150, back_cards=95, full=1.15, wild=2.0)
def m08(mesh, k, line, s):      # an office man, clean-shaven
    H.man_short(mesh, k, line, part=.036, top=.0115, side=.0036, seed=8, cards=85, back_cards=50); W.spectacles(mesh, k, some=0, wide=.0242, high=.0160, square=.9)
def c01(mesh, k, line, s): H.man_short(mesh, k, line, part=.030, top=.0085, side=.0030, nape=.0018, seed=21, cards=60, back_cards=50)
def c02(mesh, k, line, s):
    at, n = H.woman_back(mesh, k, line, part=0.0, knot=(0, 1.0, -.34), volume=.0050, seed=22); H.baby(mesh, k, line, 10, 22, reach=130); H.plait(mesh, k, at, n, .22, .0092, 22)

def T(text):
    """'nose/nose-hump .1, ...' with the folder left out where the name says it."""
    of = dict(eye='eyes', eyebrows='eyebrows', nose='nose', mouth='mouth', chin='chin', cheek='cheek', head='head', ear='ears', forehead='forehead', neck='neck', asym='asym'); out = {}
    for q in text.replace('\n', ' ').split(','):
        if q.strip(): name, v = q.split(); out[of[name.split('-')[0]] + '/' + name] = float(v)
    return out

HEADS = {
    'w01': dict(sex='W', macros=dict(age=0.64, weight=0.6, muscle=0.4),
        targets={'mouth/mouth-lowerlip-middle-up': 0.15,
        'mouth/mouth-trans-backward': 0.35,
        'eyes/eye-height3': -0.05,
        'nose/nose-hump': 0.12,
        'nose/nose-scale-depth': 0.2,
        'cheek/cheek-inner': -0.35,
        'head/head-scale-depth': 0.15,
        'head/head-oval': 0.35,
        'mouth/mouth-lowerlip-height': -0.55,
        'mouth/mouth-upperlip-height': -0.65,
        'head/head-scale-horiz': -0.5,
        'head/head-round': 0,
        'head/head-fat': 0,
        'head/head-scale-vert': -0.12,
        'cheek/cheek-volume': 0.05,
        'cheek/cheek-bones': 0.5,
        'neck/neck-double': 0.3,
        'neck/neck-scale-horiz': 0.15,
        'chin/chin-jaw-drop': 0.15,
        'chin/chin-width': -0.35,
        'chin/chin-prominent': 0.12,
        'nose/nose-width2': -0.05,
        'nose/nose-width3': 0.05,
        'nose/nose-flaring': -0.1,
        'nose/nose-scale-vert': 0.1,
        'nose/nose-point-width': 0.1,
        'eyes/eye-bag': 0.45,
        'eyes/eye-height2': -0.12,
        'eyes/eye-scale': 0.1,
        'eyes/eye-eyefold': -0.3,
        'eyes/eye-corner2': -0.25,
        'mouth/mouth-laugh-lines': -0.55,
        'mouth/mouth-upperlip-volume': -0.45,
        'mouth/mouth-lowerlip-volume': -0.5,
        'mouth/mouth-scale-horiz': -0.3,
        'mouth/mouth-scale-vert': -0.15,
        'mouth/mouth-angles': 0,
        'mouth/mouth-cupidsbow': 0.2,
        'forehead/forehead-scale-vert': -0.3,
        'forehead/forehead-nubian': -0.2,
        'eyebrows/eyebrows-trans': -0.45,
        'asym/asym-jaw-1-l': 0.35,
        'asym/asym-mouth-1-r': 0.3,
        'asym/asym-eye-2-l': 0.35,
        'asym/asym-cheek-1-r': 0.4,
        'asym/asym-nose-1-l': 0.25,
        'asym/asym-brown-1-l': 0.4},
        age='middle', hair_kind='bun', grey=0.0, look=dict(skins={'mid_female': .6, 'deep_male': .3}, photos={'f01': 1.0}, age=.55, seed=1, rings=.55), line=dict(high=.064, oval=.010), scalp=dict(part=(.0, -9, .03)), gaze=(.02, .05), eyes=dict(tired=.45), hair=w01),
    'm01': dict(sex='M', macros=dict(age=0.72, weight=0.58, muscle=0.45),
        targets={'mouth/mouth-trans-backward': 0.15,
        'head/head-square': 0.15,
        'head/head-fat': 0.12,
        'head/head-scale-vert': -0.1,
        'cheek/cheek-inner': -0.3,
        'cheek/cheek-bones': 0.35,
        'cheek/cheek-volume': 0.12,
        'neck/neck-double': 0.25,
        'chin/chin-jaw-drop': 0.3,
        'chin/chin-width': 0.15,
        'nose/nose-width2': 0.25,
        'nose/nose-width3': 0.45,
        'nose/nose-width1': 0.2,
        'nose/nose-flaring': 0.3,
        'nose/nose-hump': 0.2,
        'nose/nose-point-width': 0.3,
        'nose/nose-volume': 0.2,
        'nose/nose-point': -0.15,
        'eyes/eye-bag': 0.45,
        'eyes/eye-height2': -0.06,
        'eyes/eye-height3': 0.05,
        'eyes/eye-eyefold': -0.4,
        'eyes/eye-corner2': -0.35,
        'mouth/mouth-laugh-lines': -0.7,
        'mouth/mouth-upperlip-volume': 0.2,
        'mouth/mouth-lowerlip-volume': 0.0,
        'mouth/mouth-angles': -0.15,
        'mouth/mouth-scale-horiz': -0.05,
        'ears/ear-scale': 0.35,
        'ears/ear-lobe': 0.4,
        'ears/ear-wing': 0.25,
        'forehead/forehead-scale-vert': -0.15,
        'eyebrows/eyebrows-trans-down': 0.2,
        'neck/neck-scale-horiz': -0.1,
        'asym/asym-jaw-2-r': 0.35,
        'asym/asym-mouth-2-l': 0.35,
        'asym/asym-eye-3-r': 0.35,
        'asym/asym-cheek-2-l': 0.4,
        'asym/asym-nose-2-r': 0.35,
        'asym/asym-brown-2-r': 0.4,
        'asym/asym-ear-1-l': 0.4},
        age='middle', hair_kind='short', grey=0.0, look=dict(skins={'deep_male': .7, 'old_male': .35}, photos={'m05': {'all': 1.0, 'chin': 0}, 'f01': {'all': 0, 'chin': 1}}, age=.75, man=True, seed=2, rings=.7, lip=(-.35, -.55, -.42)), line=dict(high=.071, recess=.006, side=-.026), scalp=dict(density=.92), stubble=dict(amount=.55, grey=.3), gaze=(-.02, .05), eyes=dict(tired=.7, yellow=.6), hair=m01),
    'w02': dict(sex='W', macros=dict(age=0.47, weight=0.5, muscle=0.4),
        targets={'mouth/mouth-lowerlip-middle-up': 0.15,
        'mouth/mouth-trans-backward': 0.4,
        'eyebrows/eyebrows-trans': -0.35,
        'eyes/eye-height3': -0.05,
        'head/head-scale-depth': 0.1,
        'cheek/cheek-inner': -0.2,
        'mouth/mouth-lowerlip-height': -0.6,
        'mouth/mouth-upperlip-height': -0.7,
        'chin/chin-width': -0.35,
        'head/head-scale-horiz': -0.4,
        'head/head-oval': 0.45,
        'head/head-fat': -0.1,
        'head/head-scale-vert': -0.12,
        'cheek/cheek-volume': 0.08,
        'cheek/cheek-bones': 0.4,
        'chin/chin-jaw-drop': -0.25,
        'chin/chin-triangle': 0.25,
        'chin/chin-prominent': 0.1,
        'nose/nose-width2': -0.2,
        'nose/nose-width3': -0.05,
        'nose/nose-flaring': -0.2,
        'nose/nose-point-width': -0.05,
        'nose/nose-scale-vert': 0.05,
        'nose/nose-curve': -0.05,
        'eyes/eye-scale': 0.2,
        'eyes/eye-height2': -0.1,
        'eyes/eye-corner2': 0.1,
        'eyes/eye-eyefold': -0.1,
        'eyes/eye-bag': 0.12,
        'mouth/mouth-upperlip-volume': -0.45,
        'mouth/mouth-lowerlip-volume': -0.5,
        'mouth/mouth-scale-horiz': -0.35,
        'mouth/mouth-cupidsbow': 0.35,
        'mouth/mouth-angles': 0.05,
        'forehead/forehead-scale-vert': -0.25,
        'forehead/forehead-nubian': -0.1,
        'asym/asym-jaw-2-l': 0.25,
        'asym/asym-mouth-1-l': 0.25,
        'asym/asym-eye-4-r': 0.3,
        'asym/asym-cheek-1-l': 0.3,
        'asym/asym-nose-3-r': 0.25,
        'asym/asym-brown-1-r': 0.3},
        age='young', hair_kind='plait', grey=0.0, look=dict(skins={'young_female': .6, 'deep_male': .22}, photos={'f06': 1.0}, lip_calm=.75, age=.12, seed=3, rings=.3), line=dict(high=.061, oval=.008), scalp=dict(part=(.012, -9, .02)), gaze=(.03, .04), eyes=dict(tired=.2, yellow=.1), hair=w02),
}

CALM_W = 'eye-height2 -.20, eye-height3 -.10, mouth-upperlip-height -.65, mouth-lowerlip-height -.55, mouth-trans-backward .35, mouth-lowerlip-middle-up .15, mouth-scale-horiz -.25,'
HEADS.update({
    'w03': dict(sex='W', macros=dict(age=.93, weight=.36, muscle=.3), targets=T(CALM_W + 'head-oval .3, head-scale-horiz -.45, head-fat -.35, cheek-volume -.45, cheek-inner -.6, cheek-bones .8, chin-prominent .3, chin-width -.2, chin-jaw-drop .3, nose-hump .4, nose-scale-vert .3, nose-point -.35, nose-width2 -.1, nose-scale-depth .35, eye-bag .7, eye-height2 -.25, eye-eyefold -.6, eye-corner2 -.4, mouth-laugh-lines -.8, mouth-upperlip-volume -.6, mouth-lowerlip-volume -.6, mouth-angles -.25, ear-lobe .6, ear-scale .35, eyebrows-trans -.3, asym-jaw-1-r .5, asym-mouth-2-l .5, asym-eye-2-r .5, asym-nose-2-l .4'),
        age='old', hair_kind='bun', grey=0.7, race=dict(asian=.2, caucasian=.5, african=.3), look=dict(skins={'old_female': .85, 'deep_male': .15}, photos={'f02': .75}, age=1.0, seed=5, rings=.8, lip_calm=.85, own=.5), line=dict(high=.066, recess=.004), scalp=dict(dark=(.050, .043, .038), pale=.85, part=(0, -9, .03), density=.72), gaze=(.0, .04), eyes=dict(tired=.8, yellow=.7), hair=w03),
    'w04': dict(sex='W', macros=dict(age=.60, weight=.68, muscle=.35), targets=T(CALM_W + 'head-round .55, head-fat .35, cheek-volume .45, cheek-bones .1, chin-width .15, chin-height -.2, chin-jaw-drop -.1, neck-double .4, nose-width2 .15, nose-width3 .25, nose-point .3, nose-scale-vert -.25, nose-curve -.3, eye-scale .15, eye-trans .15, eye-corner1 .2, eye-bag .2, mouth-upperlip-volume .05, mouth-lowerlip-volume .05, mouth-angles .05, eyebrows-trans -.2, eyebrows-angle .2, asym-jaw-3-l .3, asym-eye-1-r .3, asym-brown-2-l .4'),
        age='middle', hair_kind='scarf', grey=0.0, look=dict(skins={'mid_female': .5, 'young_female': .3}, photos={'f06': {'all': .9, 'eyes': 0}, 'f02': {'all': 0, 'eyes': 1}}, age=.35, seed=6, rings=.4), line=dict(high=.066), scalp=dict(), brows=dict(thick=.8, sparse=.45, seed=6), gaze=(-.02, .04), eyes=dict(tired=.35), covered=lambda k: W.under_scarf(k, **SCARF4), hair=w04),
    'w05': dict(sex='W', macros=dict(age=.50, weight=.55, muscle=.4), targets=T(CALM_W + 'head-round .3, head-scale-horiz -.2, head-scale-vert -.1, cheek-volume .25, cheek-bones .3, chin-triangle .45, chin-width -.3, chin-height -.1, nose-width2 .2, nose-width3 .35, nose-point-width .3, nose-flaring .2, nose-scale-vert -.1, nose-curve -.15, eye-trans .1, eye-scale .15, eye-corner2 .25, mouth-upperlip-volume .15, mouth-lowerlip-volume .20, mouth-angles .1, forehead-scale-vert -.1, eyebrows-angle -.2, eyebrows-trans -.2, asym-jaw-2-r .3, asym-mouth-1-r .3, asym-nose-4-l .3, asym-brown-1-l .3'),
        age='young', hair_kind='loose', grey=0.0, race=dict(asian=.25, caucasian=.30, african=.45), look=dict(skins={'young_female': .5, 'deep_male': .35}, photos={'f02': 1.0}, age=.15, seed=7, rings=.35), line=dict(high=.063, oval=.006), scalp=dict(part=(-.018, -9, .03)), brows=dict(thick=.75, sparse=.5, seed=7), gaze=(.03, .03), eyes=dict(tired=.2, yellow=.15), hair=w05),
    'w06': dict(sex='W', macros=dict(age=.72, weight=.92, muscle=.35), targets=T(CALM_W + 'head-round .35, head-fat .75, head-square .2, cheek-volume .6, cheek-inner .1, chin-width .4, chin-jaw-drop .3, neck-double .6, neck-scale-horiz .3, nose-width1 .15, nose-width2 .4, nose-width3 .55, nose-flaring .4, nose-point-width .5, nose-volume .3, eye-bag .5, eye-scale -.05, eye-eyefold -.3, mouth-scale-horiz .05, mouth-upperlip-volume 0, mouth-lowerlip-volume .1, mouth-angles -.1, mouth-laugh-lines -.5, ear-lobe .5, eyebrows-trans -.3, asym-jaw-1-l .3, asym-mouth-2-r .4, asym-eye-3-l .4, asym-cheek-2-r .3'),
        age='middle', hair_kind='bun', grey=0.0, race=dict(asian=.15, caucasian=.30, african=.55), look=dict(skins={'deep_male': .6, 'mid_female': .3}, photos={'f01': {'all': .8, 'eyes': 0}, 'f02': {'all': 0, 'eyes': 1}}, age=.6, seed=8, rings=.75), line=dict(high=.062, recess=-.003), scalp=dict(part=(0, -9, .03)), brows=dict(thick=.9, sparse=.5, seed=8), gaze=(-.03, .05), eyes=dict(tired=.6, yellow=.5), hair=w06),
    'w07': dict(sex='W', macros=dict(age=.57, weight=.36, muscle=.4), targets=T(CALM_W + 'head-rectangular .4, head-oval .3, head-scale-horiz -.6, head-scale-vert .15, head-fat -.35, cheek-volume -.3, cheek-inner -.5, cheek-bones .5, chin-height .35, chin-width -.15, chin-prominent .2, nose-hump .35, nose-scale-vert .35, nose-width2 -.3, nose-width3 -.15, nose-scale-depth .3, nose-point -.1, eye-scale .05, eye-trans -.15, eye-bag .35, eye-corner2 -.1, mouth-upperlip-volume -.35, mouth-lowerlip-volume -.2, mouth-angles -.05, eyebrows-trans -.35, eyebrows-angle .25, ear-scale .2, ear-wing .3, asym-jaw-2-l .4, asym-nose-1-r .4, asym-eye-4-l .3'),
        age='middle', hair_kind='plait', grey=0.0, race=dict(asian=.15, caucasian=.65, african=.2), look=dict(skins={'mid_female': .5, 'old_female': .15}, photos={'f06': .6, 'f01': .4}, age=.4, seed=9, rings=.6), line=dict(high=.068, oval=.004), scalp=dict(part=(-.022, -9, .02)), brows=dict(thick=.7, sparse=.4, seed=9), gaze=(.02, .06), eyes=dict(tired=.4), hair=w07),
    'w08': dict(sex='W', macros=dict(age=.82, weight=.62, muscle=.4), targets=T(CALM_W + 'head-square .3, head-fat .2, cheek-volume .1, cheek-inner -.25, cheek-bones .4, chin-width .25, chin-jaw-drop .45, chin-cleft .1, neck-double .5, nose-hump .15, nose-width2 .1, nose-width3 .2, nose-point -.2, nose-scale-vert .15, nose-volume .25, eye-bag .6, eye-height2 -.2, eye-eyefold -.5, eye-corner2 -.3, mouth-scale-horiz .1, mouth-upperlip-volume -.4, mouth-lowerlip-volume -.3, mouth-angles -.1, mouth-laugh-lines -.7, ear-scale .2, ear-lobe .3, eyebrows-trans -.25, asym-jaw-3-r .4, asym-mouth-1-l .4, asym-brown-2-r .4'),
        age='old', hair_kind='short', grey=0.68, race=dict(asian=.25, caucasian=.55, african=.2), look=dict(skins={'old_female': .5, 'mid_female': .4}, photos={'f01': .5, 'f02': .5}, age=.8, seed=11, rings=.55), line=dict(high=.063), scalp=dict(dark=(.050, .043, .038), pale=.85, density=.85), gaze=(-.02, .03), eyes=dict(tired=.6, yellow=.4), hair=w08),
    'w09': dict(sex='W', macros=dict(age=.86, weight=.50, muscle=.35), targets=T(CALM_W + 'head-oval .4, head-scale-horiz -.35, cheek-volume -.15, cheek-inner -.4, cheek-bones .6, chin-triangle .3, chin-prominent .25, chin-jaw-drop .25, nose-hump .25, nose-width1 -.1, nose-width2 0, nose-width3 .1, nose-point -.4, nose-scale-depth .4, nose-scale-vert .1, eye-bag .6, eye-height2 -.2, eye-eyefold -.5, eye-corner2 -.2, eye-trans -.1, mouth-upperlip-volume -.5, mouth-lowerlip-volume -.4, mouth-angles -.15, mouth-laugh-lines -.7, eyebrows-trans -.35, asym-jaw-1-r .4, asym-eye-2-l .4, asym-nose-3-l .4'),
        age='old', hair_kind='scarf', grey=0.0, look=dict(skins={'old_female': .7, 'deep_male': .2}, photos={'f01': {'all': .6, 'eyes': 0, 'lip': 1}, 'f06': {'all': 0, 'eyes': .8}}, age=.9, seed=12, rings=.7), line=dict(high=.066), scalp=dict(), gaze=(.02, .05), eyes=dict(tired=.7, yellow=.6), covered=lambda k: W.under_scarf(k, high=.034, wide=.0635, low=.006), hair=w09),
    'm02': dict(sex='M', macros=dict(age=.47, weight=.40, muscle=.5), targets=T('head-oval .35, head-scale-horiz -.35, head-fat -.25, head-scale-depth .1, cheek-volume -.15, cheek-inner -.35, cheek-bones .5, chin-width -.1, chin-height .1, chin-prominent .15, nose-hump .2, nose-scale-vert .2, nose-width2 -.1, nose-width3 .1, nose-point-width .1, eye-height2 -.08, eye-corner2 .1, eye-scale .1, eye-bag .1, mouth-scale-horiz -.1, mouth-upperlip-volume .05, mouth-lowerlip-volume .1, mouth-trans-backward .1, eyebrows-trans -.25, ear-wing .35, ear-scale -.1, asym-jaw-1-l .3, asym-eye-1-l .3, asym-nose-1-r .4, asym-brown-1-r .3'),
        age='young', hair_kind='short', slim=.0034, grey=0.0, look=dict(skins={'young_male': .4, 'deep_male': .4}, photos={'m17': {'all': 1.0, 'chin': .4}}, age=.12, man=True, seed=22, rings=.3, lip=(-.32, -.52, -.42)), line=dict(high=.066, recess=.001, side=-.020), scalp=dict(sides=.35), stubble=dict(amount=.35), gaze=(.03, .04), eyes=dict(tired=.2, yellow=.1), hair=m02),
    'm03': dict(sex='M', macros=dict(age=.95, weight=.34, muscle=.35), targets=T('head-rectangular .25, head-scale-horiz -.35, head-fat -.45, head-scale-vert .05, cheek-volume -.55, cheek-inner -.75, cheek-bones .9, chin-prominent .35, chin-jaw-drop .3, chin-width -.1, chin-cleft .15, nose-hump .5, nose-scale-vert .4, nose-scale-depth .35, nose-point -.3, nose-width1 .1, nose-width3 .4, nose-volume .2, eye-bag .8, eye-height2 -.25, eye-eyefold -.7, eye-corner2 -.45, eye-push2 -.2, mouth-laugh-lines -.9, mouth-upperlip-volume -.4, mouth-lowerlip-volume -.3, mouth-angles -.2, mouth-trans-backward .2, ear-scale .6, ear-lobe .8, ear-wing .5, forehead-temple -.4, eyebrows-trans -.3, neck-scale-horiz -.35, asym-jaw-2-r .5, asym-mouth-1-l .5, asym-eye-2-r .5, asym-nose-2-l .5, asym-ear-2-r .4'),
        age='old', hair_kind='bald', grey=0.72, race=dict(asian=.1, caucasian=.45, african=.45), look=dict(skins={'old_male': .9}, photos={'m05': {'all': .6, 'chin': 0}}, age=1.0, man=True, seed=23, rings=.8, own=.5, lip=(-.35, -.50, -.40)), line=dict(high=.082, recess=.010), scalp=dict(dark=(.050, .043, .038), pale=.80, haze=.62, bald=.022, top=.0, density=.7), skin=5600, brows=dict(thick=.9, sparse=.45, seed=23, long=1.2, up=-.0068, dark=(.17, .16, .15)), stubble=dict(amount=.55, grey=.9), gaze=(-.02, .04), eyes=dict(tired=.9, yellow=.8), hair=m03),
    'm04': dict(sex='M', macros=dict(age=.62, weight=.84, muscle=.5), targets=T('head-round .5, head-fat .55, head-square .15, cheek-volume .5, cheek-bones .1, chin-width .35, chin-height -.15, chin-jaw-drop .1, neck-double .8, neck-scale-horiz .15, nose-width1 .1, nose-width2 .3, nose-width3 .4, nose-point .2, nose-point-width .4, nose-scale-vert -.2, nose-volume .3, nose-curve -.15, eye-height2 -.12, eye-scale -.1, eye-bag .35, eye-trans .1, mouth-scale-horiz -.1, mouth-upperlip-volume .15, mouth-lowerlip-volume .15, mouth-trans-backward .15, ear-scale .1, ear-lobe .3, eyebrows-trans -.2, eyebrows-angle -.2, asym-jaw-3-l .3, asym-mouth-2-r .4, asym-eye-4-r .4, asym-brown-2-l .4'),
        age='middle', hair_kind='short', slim=.0046, grey=0.0, look=dict(skins={'mid_male': .3, 'deep_male': .5}, photos={'m15': {'all': 1.0, 'chin': .3, 'eyes': .72}}, age=.4, man=True, seed=24, rings=.55, lip=(-.32, -.52, -.42)), line=dict(high=.078, recess=.014, side=-.010), scalp=dict(density=.60), stubble=dict(amount=.7), gaze=(.02, .05), eyes=dict(tired=.45, yellow=.35), hair=m04),
    'm05': dict(sex='M', macros=dict(age=.56, weight=.62, muscle=.6), targets=T('head-square .35, head-scale-horiz -.1, cheek-volume .05, cheek-inner -.2, cheek-bones .35, chin-width .25, chin-prominent .2, nose-hump .1, nose-width1 .2, nose-width2 .45, nose-width3 .6, nose-flaring .4, nose-point-width .4, nose-scale-depth .1, eye-height2 -.08, eye-bag .2, eye-corner2 -.1, eye-trans .05, mouth-upperlip-volume .25, mouth-lowerlip-volume .3, mouth-scale-horiz .1, mouth-trans-backward .1, forehead-nubian .15, eyebrows-trans -.35, ear-scale .1, asym-jaw-2-l .3, asym-mouth-1-r .4, asym-eye-3-l .3, asym-nose-4-r .4'),
        age='young', hair_kind='short', grey=0.0, race=dict(asian=.12, caucasian=.28, african=.60), look=dict(skins={'deep_male': .8}, photos={'m05': {'all': .9, 'chin': 0, 'eyes': 0}, 'm17': {'all': 0, 'eyes': 1}}, age=.25, man=True, seed=25, rings=.4, lip=(-.35, -.52, -.40)), line=dict(high=.066, recess=.0, side=-.018), scalp=dict(), gaze=(-.03, .03), eyes=dict(tired=.35, yellow=.3), hair=m05),
    'm06': dict(sex='M', macros=dict(age=.84, weight=.55, muscle=.45), targets=T('head-oval .25, head-scale-horiz -.2, cheek-volume -.1, cheek-inner -.4, cheek-bones .5, chin-jaw-drop .2, nose-hump .45, nose-scale-vert .25, nose-scale-depth .45, nose-width1 0, nose-width2 .1, nose-width3 .2, nose-point -.35, nose-volume .15, eye-height2 -.18, eye-bag .65, eye-eyefold -.5, eye-corner2 -.3, eye-trans -.1, mouth-upperlip-volume -.1, mouth-lowerlip-volume .05, mouth-angles .05, mouth-laugh-lines -.6, mouth-trans-backward .1, ear-scale .3, ear-lobe .4, eyebrows-trans -.3, asym-jaw-1-r .4, asym-mouth-2-l .3, asym-eye-1-r .4, asym-nose-3-r .4'),
        age='old', hair_kind='cap', grey=0.66, race=dict(asian=.15, caucasian=.65, african=.2), look=dict(skins={'old_male': .5, 'deep_male': .3}, photos={'m17': {'all': .5, 'chin': 0, 'eyes': 0}, 'm05': {'all': 0, 'eyes': .9}}, age=.8, man=True, seed=26, rings=.6, lip=(-.34, -.52, -.42)), line=dict(high=.076, recess=.006), scalp=dict(dark=(.050, .043, .038), pale=.70), brows=dict(thick=1.0, sparse=.4, seed=26, up=-.0068, dark=(.10, .095, .09)), gaze=(.02, .05), eyes=dict(tired=.6, yellow=.5), hair=m06),
    'm07': dict(sex='M', macros=dict(age=.43, weight=.42, muscle=.4), targets=T('head-invertedtriangular .35, head-oval .25, head-scale-horiz -.25, head-fat -.1, cheek-volume .05, cheek-bones .25, chin-triangle .35, chin-width -.3, chin-height -.1, nose-width1 .05, nose-width2 .1, nose-width3 .3, nose-point .15, nose-point-width .25, nose-scale-vert -.05, nose-curve -.1, eye-scale .2, eye-height2 -.05, eye-trans .15, eye-corner2 .2, mouth-scale-horiz -.2, mouth-upperlip-volume .1, mouth-lowerlip-volume .2, mouth-trans-backward .15, eyebrows-trans -.15, ear-wing .5, ear-scale .15, ear-lobe -.3, neck-scale-horiz -.3, asym-jaw-3-r .3, asym-mouth-1-l .3, asym-eye-4-l .3, asym-brown-1-l .4'),
        age='young', hair_kind='short', grey=0.0, race=dict(asian=.35, caucasian=.35, african=.3), look=dict(skins={'young_male': .6, 'young_female': .2}, photos={'m15': {'all': .6, 'eyes': 0, 'chin': 0}, 'm17': {'all': 0, 'eyes': .8}, 'f06': {'all': 0, 'chin': .6}}, age=.05, man=True, seed=27, rings=.25, lip=(-.26, -.50, -.40)), line=dict(high=.062, side=-.014), scalp=dict(), stubble=dict(amount=.18), gaze=(-.02, .06), eyes=dict(tired=.15, yellow=.05), hair=m07),
    'm08': dict(sex='M', macros=dict(age=.70, weight=.60, muscle=.45), targets=T('head-rectangular .45, head-scale-horiz -.3, head-scale-vert .1, cheek-volume .05, cheek-inner -.25, cheek-bones .3, chin-height .3, chin-width .15, chin-cleft .25, chin-jaw-drop .25, neck-double .35, nose-hump .3, nose-width1 -.1, nose-width2 -.05, nose-width3 .05, nose-scale-vert .3, nose-scale-depth .25, nose-point -.15, eye-height2 -.14, eye-bag .5, eye-eyefold -.35, eye-corner2 -.15, eye-trans -.15, mouth-scale-horiz .15, mouth-upperlip-volume -.35, mouth-lowerlip-volume -.15, mouth-angles -.05, mouth-laugh-lines -.45, mouth-trans-backward .2, ear-scale .15, ear-lobe .2, eyebrows-trans -.3, eyebrows-angle .2, asym-jaw-2-r .3, asym-mouth-2-l .4, asym-nose-1-l .4, asym-eye-2-l .3'),
        age='middle', hair_kind='short', grey=0.0, race=dict(asian=.12, caucasian=.70, african=.18), look=dict(skins={'mid_male': .55, 'deep_male': .2}, photos={'m17': {'all': .5, 'eyes': 0, 'chin': .2, 'lip': 0, 'stache': 0}, 'm15': {'all': .4, 'eyes': .62, 'chin': .2, 'lip': 0, 'stache': 0}, 'f02': {'all': 0, 'lip': .8, 'stache': .8}}, age=.55, man=True, seed=28, rings=.5, lip=(-.30, -.50, -.42)), line=dict(high=.073, recess=.008, side=-.012), scalp=dict(density=.9), stubble=dict(amount=.45, grey=.3), gaze=(.02, .04), eyes=dict(tired=.5, yellow=.35), hair=m08),
    # Schoolchildren, as plain as they are today.
    'c01': dict(sex='C', macros=dict(age=.27), targets=T('mouth-trans-backward .25, mouth-upperlip-height -.2, mouth-lowerlip-height -.2, mouth-lowerlip-middle-up .45, eye-height2 -.10, nose-width3 .15, ear-wing .25, asym-jaw-1-l .2, asym-brown-1-r .3'),
        age='young', hair_kind='short', grey=0.0, look=dict(skins={'young_male': .5}, photos={'f06': .5}, age=0.0, seed=41, rings=.1, lip=(-.24, -.46, -.36)), line=dict(high=.062), scalp=dict(), brows=dict(thick=.7, sparse=.5, seed=41), gaze=(.02, .04), eyes=dict(tired=.05, yellow=0), hair=c01),
    'c02': dict(sex='C', macros=dict(age=.27, gender=0), targets=T('mouth-trans-backward .25, mouth-upperlip-height -.2, mouth-lowerlip-height -.2, mouth-lowerlip-middle-up .15, eye-height2 -.10, nose-width3 .05, nose-scale-vert -.1, cheek-volume .15, asym-jaw-2-r .2, asym-brown-2-l .3'),
        age='young', hair_kind='plait', grey=0.0, look=dict(skins={'young_female': .5}, photos={'f02': .5}, age=0.0, seed=42, rings=.1, lip=(-.24, -.46, -.36)), line=dict(high=.062, oval=.006), scalp=dict(part=(0, -9, .03)), brows=dict(thick=.6, sparse=.4, seed=42), gaze=(-.02, .04), eyes=dict(tired=.05, yellow=0), hair=c02),
})
