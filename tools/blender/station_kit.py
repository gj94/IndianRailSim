"""The platform kit: what stands, hangs and lies on a South Indian platform (docs/station-life.md). All original, judged
against photographs listed in docs/station-life-plan.md. No company's names.

  blender --background --factory-startup --python tools/blender/station_kit.py [-- --only=barrow_sacks,chairs --view=<folder>]
writes .local/stations/kit/<kind>-<lod>.json; then  <godot> --headless --path . --script res://tools/bake_station_kit.gd
packs them into assets/models/stations/station_kit.res. --view renders each kind near and far (Cycles, a small picture)."""
import sys, json, math, random
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).parent))
import station_kit_lib as lib
from station_kit_lib import Kit, V, rot
for n, c in json.loads((ROOT / 'tools/station_kit_atlas.json').read_text(encoding='utf-8')).items():
    x, y, w, h = c['r']; e = 1.0
    lib.ATLAS[n] = ((x + e) / 2048, (y + e) / 4096, (x + w - e) / 2048, (y + h - e) / 4096)
KINDS = {}
def kind(f):
    KINDS[f.__name__] = f; return f

STEEL, GALV, DARK = (.62, .64, .65), (.66, .68, .68), (.10, .10, .11)
NAVY, WHITE, RED = (.10, .14, .30), (.88, .88, .85), (.62, .10, .08)
WOOD, RUST, RUBBER = (.42, .29, .18), (.34, .19, .12), (.05, .05, .055)
CEMENT, ORANGE, TEAL = (.60, .58, .54), (.80, .38, .18), (.10, .52, .46)

def wheel(k, c, r, w, col, hub=STEEL, spokes=0, axis='z', tyre=True):
    k.push(c, rot('X', 90) if axis == 'z' else rot('Z', 90))
    t = r * (.22 if tyre else .10)
    k.lathe((0, 0, 0), [(r - t, -w / 2), (r - t * .25, -w / 2), (r, -w * .28), (r, w * .28), (r - t * .25, w / 2), (r - t, w / 2)], RUBBER if tyre else col, .85 if tyre else .5, 0 if tyre else .5, 20)
    if spokes and not k.lod:
        k.lathe((0, 0, 0), [(r - t, w * .3), (r - t - .012, w * .3), (r - t - .012, -w * .3), (r - t, -w * .3)], col, .5, .5, 20)
        for i in range(spokes):
            a = math.tau * i / spokes
            k.rod((math.cos(a) * r * .14, 0, math.sin(a) * r * .14), (math.cos(a) * (r - t), 0, math.sin(a) * (r - t)), .011, col, .5, .4, 5, caps=False)
    else:
        for y, s in ((w * .3, 1), (-w * .3, -1)):
            k.lathe((0, 0, 0), [(r - t, y), (r * .35, y + s * w * .12), (0, y + s * w * .12)][::s], col, .5, .4, 16)
    k.lathe((0, 0, 0), [(0, -w * .62), (r * .15, -w * .62), (r * .15, w * .62), (0, w * .62)], hub, .4, .6, 10, far=False)
    k.pop()

# ------------------------------------------------------------------------------------------------ seats

@kind
def chairs(k):
    """Four perforated steel seats on a beam (Alappuzha)."""
    for x in (-.86, .86):
        k.box((x, .02, 0), (.05, .035, .62), DARK, .5, .4)
        k.box((x, .20, .02), (.05, .36, .06), DARK, .5, .4)
    k.box((0, .37, .02), (2.12, .06, .06), DARK, .5, .4)
    for i in range(4):
        x = -.84 + i * .56
        n = 1 if k.lod else 5
        prof = [(-.24, .425), (-.12, .418), (.06, .412), (.17, .43), (.22, .50), (.27, .68), (.315, .86)]
        if k.lod: prof = [prof[0], prof[3], prof[4], prof[6]]
        tot = 0
        for (z0, y0), (z1, y1) in zip(prof, prof[1:]):
            L = math.hypot(z1 - z0, y1 - y0)
            for s in (1, -1):
                d = .006 * s; ny, nz = (z1 - z0) / L * -1, (y1 - y0) / L
                q = [(x + .245, y0 - ny * d * -1, z0 + nz * -d), (x - .245, y0 - ny * d * -1, z0 + nz * -d), (x - .245, y1 - ny * d * -1, z1 + nz * -d), (x + .245, y1 - ny * d * -1, z1 + nz * -d)]
                k.poly(q if s > 0 else q[::-1], (1, 1, 1), .35, .75, pic='perf', uv=[(0, tot), (1, tot), (1, tot + L * 1.6), (0, tot + L * 1.6)] if s > 0 else [(0, tot + L * 1.6), (1, tot + L * 1.6), (1, tot), (0, tot)])
            tot += L * 1.0 if tot + L * 1.6 < 1 else -tot + 0.
            if tot + .3 > 1: tot = 0
        k.tube([(x - .25, .425, -.24), (x + .25, .425, -.24)], .013, STEEL, .3, .8, 6)
        k.tube([(x - .22, .86, .315), (x - .2, .875, .318), (x + .2, .875, .318), (x + .22, .86, .315)], .013, STEEL, .3, .8, 6)
    for i in range(5):
        x = -1.12 + i * .56
        k.tube([(x, .40, .12), (x, .56, .13), (x, .635, .06), (x, .64, -.08), (x, .60, -.20), (x, .50, -.235), (x, .425, -.22)], .012, STEEL, .3, .8, 6, far=i in (0, 4))
    k.block(-1.14, -.3, 1.14, .33)

@kind
def bench_steel(k):
    """Red slats on cast ends, a back to it (reference frame 63)."""
    for x in (-.72, .72):
        k.box((x, .03, .02), (.07, .06, .46), CEMENT, .9)
        k.tube([(x, .06, -.17), (x, .40, -.20)], .022, DARK, .5, .3, 6); k.tube([(x, .06, .17), (x, .42, .17), (x, .62, .21), (x, .88, .27)], .022, DARK, .5, .3, 6)
        k.box((x, .405, -.01), (.045, .03, .42), DARK, .5, .3)
        k.tube([(x, .40, -.20), (x, .62, -.19), (x, .64, -.05), (x, .64, .20)], .016, DARK, .5, .3, 6, far=False)
    for i in range(5): k.box((0, .435, -.18 + i * .083), (1.82, .028, .066), RED, .45, 0, .005, tint=1)
    for i in range(4): k.box((0, .545 + i * .092, .195 + i * .022), (1.82, .068, .024), RED, .45, 0, .005, m=rot('X', 13), tint=1)
    k.block(-.92, -.24, .92, .30)

@kind
def bench_orange(k):
    """A concrete bench with a terracotta top on two blocks, its corners knocked about (Kollam)."""
    k.box((0, .435, 0), (1.86, .09, .50), ORANGE, .55, 0, .018, tint=1)
    k.box((0, .378, 0), (1.80, .03, .45), CEMENT, .9, far=False)
    for x in (-.60, .60):
        k.box((x, .20, 0), (.34, .37, .38), (.46, .60, .68), .8, 0, .014, tint=2)
        k.box((x, .025, 0), (.38, .05, .42), (.30, .29, .27), .95)
    k.box((-.90, .452, -.22), (.07, .05, .07), CEMENT, .95, 0, .02, rot('Y', 35), far=False)
    k.block(-.93, -.25, .93, .25)

@kind
def bench_granite(k):
    k.box((0, .43, 0), (1.86, .055, .50), (.075, .075, .085), .12, 0, .008)
    for x in (-.62, .62):
        k.box((x, .205, 0), (.09, .39, .42), (.10, .10, .11), .16, 0, .006)
    k.box((0, .22, .02), (1.15, .26, .05), (.10, .10, .11), .2, far=False)
    k.box((0, .012, 0), (1.5, .024, .5), CEMENT, .9, far=False)
    k.block(-.93, -.25, .93, .25)

@kind
def stool_red(k):
    """Two moulded plastic stools, one inside the other."""
    for j, y in enumerate((0, .05)):
        k.lathe((0, y, 0), [(.155, .43), (.165, .45), (.15, .465), (0, .46)], RED, .4, 0, 12, tint=1, far=j == 1)
        for i in range(4):
            a = math.tau * (i + .5) / 4
            k.rod((math.cos(a) * .20, y, math.sin(a) * .20), (math.cos(a) * .14, y + .44, math.sin(a) * .14), .026, RED, .4, 0, 4, .02, tint=1, far=j == 0)
        k.lathe((0, y, 0), [(.172, .20), (.168, .23)], RED, .4, 0, 12, tint=1, far=False)
    k.block(-.2, -.2, .2, .2)

# ---------------------------------------------------------------------------------------------- parcels

def bed(k, L=2.3, W=1.12, h=.56, col=(.25, .33, .30)):
    """The iron platform barrow of every parcel office: plank bed in an angle frame, four iron wheels."""
    k.box((0, h, 0), (L, .05, W), WOOD, .9, 0, .004, pics={'y+': 'plank'})
    for z in (-W / 2, W / 2): k.box((0, h - .03, z), (L + .04, .09, .035), col, .6, .3, tint=1)
    for x in (-L / 2, L / 2): k.box((x, h - .03, 0), (.035, .09, W), col, .6, .3, tint=1)
    for x in (-L * .33, L * .33):
        k.box((x, h - .12, 0), (.07, .09, W * .86), RUST, .8, .2)
        k.rod((x, .19, -W * .47), (x, .19, W * .47), .022, RUST, .7, .4, 6)
        for z in (-W * .36, W * .36):
            wheel(k, (x, .19, z), .19, .055, RUST, RUST, 6, tyre=False); k.box((x, h - .22, z * .82), (.05, .22, .05), RUST, .8, .2, far=False)
    # The pull bar, let down in front.
    k.tube([(L / 2, h - .08, -.20), (L / 2 + .12, h - .02, -.05), (L / 2 + .16, h + .42, 0)], .016, col, .6, .3, 6, tint=1); k.tube([(L / 2, h - .08, .20), (L / 2 + .12, h - .02, .05), (L / 2 + .16, h + .42, 0)], .016, col, .6, .3, 6, far=False, tint=1)
    k.rod((L / 2 + .16, h + .43, -.17), (L / 2 + .16, h + .43, .17), .017, col, .6, .3, 6, tint=1)
    # Rails at the back end.
    for z in (-W / 2 + .03, 0, W / 2 - .03): k.rod((-L / 2 + .02, h, z), (-L / 2 + .02, h + .72, z), .017, col, .6, .3, 6, tint=1)
    for y in (.38, .72): k.rod((-L / 2 + .02, h + y, -W / 2 + .03), (-L / 2 + .02, h + y, W / 2 - .03), .017, col, .6, .3, 6, tint=1)
    k.block(-L / 2 - .05, -W / 2 - .04, L / 2 + .22, W / 2 + .04)

@kind
def barrow(k): bed(k)

@kind
def barrow_sacks(k):
    bed(k); r = k.r
    y = .585
    for lay, row in enumerate(([(-.62, -.27), (-.62, .27), (.16, -.27), (.16, .27), (.80, 0)], [(-.55, -.24), (-.55, .24), (.18, -.22), (.20, .24)], [(-.38, 0), (.25, .02)])):
        for x, z in row:
            turn = 90 if (x, z) == (.80, 0) else r.uniform(-6, 6)
            k.sack((x + r.uniform(-.02, .02), y + lay * .20, z), (.80, .25, .50), r.choice([(.72, .66, .52), (.80, .79, .74), (.66, .56, .40), (.70, .74, .76)]), rot('Y', turn) @ rot('X', r.uniform(-4, 4)))
    k.box((.2, y + .02, -.56), (.34, .22, .004), WHITE, .9, 0, 0, pics={'z-': 'weave'}, far=False)

def bottles(k, at, nx, nz, top=True):
    """A shrink-wrapped pack of water bottles: caps, shoulders, one belt of labels, the film over it."""
    px = .078
    k.push(at)
    w, d = nx * px, nz * px
    k.box((0, .10, 0), (w, .17, d), (.66, .78, .84), .12, 0, .012)
    k.box((0, .115, 0), (w + .006, .075, d + .006), (1, 1, 1), .2, 0, 0, pics={'z-': 'label0', 'z+': 'label0', 'x+': 'label0', 'x-': 'label0'}, skip='y+ y-')
    for i in range(nx):
        for j in range(nz):
            x, z = (i - (nx - 1) / 2) * px, (j - (nz - 1) / 2) * px
            if k.lod or (not top and 0 < i < nx - 1 and 0 < j < nz - 1): continue      # under another pack only the rim shows
            k.lathe((x, .18, z), [(.036, 0), (.015, .052), (.015, .062)], (.72, .84, .90), .1, 0, 5)
            k.lathe((x, .24, z), [(.017, 0), (.017, .022), (0, .022)], (.12, .32, .72), .4, 0, 5)
    if k.lod: k.box((0, .215, 0), (w * .94, .06, d * .94), (.45, .58, .76), .2)
    k.pop()

@kind
def barrow_water(k):
    """The flat cart with motor tyres that brings packs of water to the stalls (Ernakulam, frame 45)."""
    L, W, h = 2.2, 1.1, .62
    k.box((0, h, 0), (L, .035, W), (.36, .40, .42), .55, .5)
    for z in (-W / 2, W / 2): k.box((0, h - .05, z), (L, .08, .04), (.16, .28, .42), .55, .3, tint=1)
    for x in (-.72, .72):
        k.rod((x, .24, -W * .5), (x, .24, W * .5), .03, DARK, .6, .4, 6); k.box((x, .43, 0), (.09, .30, .62), (.16, .28, .42), .6, .3, tint=1)
        for z in (-.46, .46): wheel(k, (x, .24, z), .24, .13, (.70, .70, .68), DARK)
    k.tube([(L / 2, h - .02, -.35), (L / 2 + .16, h + .10, -.34), (L / 2 + .22, h + .50, -.32), (L / 2 + .22, h + .50, .32), (L / 2 + .16, h + .10, .34), (L / 2, h - .02, .35)], .018, (.16, .28, .42), .5, .3, 6, tint=1)
    r = k.r
    for lay in range(3):
        for i in range(4 if lay < 2 else 2):
            for j in range(2):
                bottles(k, (-.78 + i * .50 + r.uniform(-.015, .015) + (.12 if lay == 2 else 0), h + .02 + lay * .268, -.255 + j * .49 + r.uniform(-.01, .01)), 6, 5, top=lay == 2 or (lay == 1 and i > 1))
    k.block(-L / 2 - .03, -.56, L / 2 + .26, .56)

@kind
def barrow_cartons(k):
    bed(k); r = k.r; y = .585
    for x, z, w, h, d, b in ((-.72, -.24, .62, .42, .5, 0), (-.70, .28, .58, .36, .46, 0), (-.05, -.22, .60, .5, .5, 0), (-.02, .30, .5, .44, .42, 0), (.62, -.16, .52, .34, .6, 0), (-.68, -.2, .5, .32, .42, .42), (-.04, -.18, .46, .3, .42, .5), (-.35, .25, .56, .3, .42, .44)):
        k.box((x, y + b + h / 2, z), (w, h, d), (.55, .40, .26), .9, 0, .006, rot('Y', r.uniform(-7, 7)), pics={s: 'carton' for s in ('z-', 'z+', 'x+', 'x-')})
    k.sack((.66, y, .34), (.72, .24, .42), (.72, .66, .52), rot('Y', 8))
    # A net of cord over the load.
    for x in (-.8, -.35, .1): k.tube([(x, y - .03, -.58), (x, y + .5, -.52), (x + .03, y + .84, -.2), (x + .02, y + .80, .2), (x, y + .4, .54), (x, y - .03, .58)], .008, (.10, .30, .55), .8, 0, 4, far=False)

@kind
def sacks(k):
    """Sacks waiting for the parcel van, stacked by the wall, one that has slid off."""
    r = k.r
    for lay, xs in enumerate(((-.84, 0, .84), (-.44, .42), (.02,))):
        for x in xs: k.sack((x, lay * .22, .02 + r.uniform(-.03, .03)), (.86, .27, .54), r.choice([(.74, .68, .54), (.82, .81, .76), (.62, .52, .36)]), rot('Y', r.uniform(-7, 7)))
    k.sack((1.36, 0, -.06), (.8, .26, .5), (.80, .79, .74), rot('Y', 64))
    k.block(-1.28, -.32, 1.68, .34)

@kind
def fish_boxes(k):
    """White foam boxes of fish and ice tied with tape, blue crates, and the wet they stand in (the coast's own parcel)."""
    r = k.r; foam = (.90, .92, .92)
    def foam_box(x, y, z, a, tape=(.62, .45, .22)):
        m = rot('Y', a)
        k.push((x, y, z), m)
        k.box((0, .15, 0), (.60, .30, .42), foam, .85, 0, .02); k.box((0, .325, 0), (.62, .05, .44), foam, .85, 0, .012)
        for s in (-.15, .15): k.box((s, .18, 0), (.05, .356, .45), tape, .35, 0, 0)
        k.box((0, .16, -.213), (.16, .10, .002), (1, 1, 1), .8, 0, 0, pics={'z-': 'news2'}, far=False)
        k.pop()
    for i, (x, z) in enumerate(((-.70, 0), (-.04, .03), (.62, -.02))):
        for lay in range((3, 2, 3)[i]): foam_box(x + r.uniform(-.02, .02), lay * .35, z, r.uniform(-4, 4))
    for lay in range(2):
        k.push((1.22, lay * .30, .02), rot('Y', r.uniform(-4, 4)))
        k.box((0, .02, 0), (.52, .03, .38), (.08, .24, .55), .5, tint=1)
        for z, x in ((-.19, 0), (.19, 0)):
            for y in (.07, .15, .23): k.box((x, y, z), (.52, .045, .016), (.08, .24, .55), .5, tint=1)
            for xx in (-.25, 0, .25): k.box((xx, .15, z), (.03, .27, .022), (.08, .24, .55), .5, tint=1, far=False)
        for x in (-.255, .255): k.box((x, .15, 0), (.016, .24, .38), (.08, .24, .55), .5, tint=1)
        k.pop()
    k.block(-1.02, -.25, 1.5, .27)

@kind
def bike_packed(k):
    """A motorcycle packed for the parcel van: straw and gunny round tank, forks and seat, a label tied on."""
    j = (.56, .45, .30)
    for x in (-.64, .66): wheel(k, (x, .30, 0), .30, .09, (.55, .56, .57), STEEL, 9)
    k.tube([(.66, .30, .07), (.54, .62, .07), (.42, .92, .06)], .022, STEEL, .3, .7, 6); k.tube([(.66, .30, -.07), (.54, .62, -.07), (.42, .92, -.06)], .022, STEEL, .3, .7, 6)
    k.box((.02, .40, 0), (.36, .30, .24), (.28, .29, .30), .5, .5, .03); k.rod((.05, .5, 0), (.10, .66, 0), .08, (.30, .31, .32), .5, .5, 8, far=False)
    k.tube([(.12, .27, -.12), (-.1, .22, -.14), (-.5, .27, -.15), (-.82, .32, -.15)], .036, STEEL, .3, .7, 7)
    k.box((-.36, .36, .10), (.56, .06, .04), DARK, .5, .4, far=False)
    k.sack((.10, .60, 0), (.66, .30, .36), j, rot('Z', 6), .25)             # the tank
    k.sack((-.44, .66, 0), (.76, .18, .30), j, rot('Z', -3), .2)             # the seat
    k.sack((.52, .72, 0), (.44, .24, .30), (.62, .50, .34), rot('Z', 70), .3)  # the forks and lamp
    k.rod((.40, .98, -.36), (.36, 1.02, 0), .02, j, .9, 0, 6); k.rod((.40, .98, .36), (.36, 1.02, 0), .02, j, .9, 0, 6)
    k.sack((.40, .93, -.33), (.18, .09, .09), j, rot('Y', 90)); k.sack((.40, .93, .33), (.18, .09, .09), j, rot('Y', 90))
    k.lathe((-.64, .30, 0), [(.31, -.10), (.335, -.10), (.335, .10), (.31, .10)], (.16, .17, .20), .4, .2, 14, m=rot('X', 90), far=False)
    k.box((-.92, .55, 0), (.03, .10, .16), (.7, .1, .08), .3, far=False); k.rod((-.1, .2, .14), (-.22, .0, .30), .012, DARK, .5, .4, 5)
    k.box((.02, .60, -.20), (.13, .09, .004), WHITE, .9, 0, 0, rot('Z', 8), pics={'z-': 'news1'}, far=False)
    for x in (-.55, -.3, 0, .22): k.lathe((x, .72 if x < -.2 else .74, 0), [(.155, -.006), (.162, 0), (.155, .006)], (.75, .70, .55), .9, 0, 9, m=rot('Z', 90), far=False)
    k.block(-.97, -.38, .97, .38)

@kind
def line_boxes(k):
    """Guards' and drivers' steel boxes, set down where the next man joins (Ernakulam)."""
    r = k.r
    def bx(x, y, z, a, col):
        k.push((x, y, z), rot('Y', a))
        k.box((0, .19, 0), (.52, .36, .30), col, .45, .35, .012); k.box((0, .365, 0), (.53, .05, .31), tuple(c * .92 for c in col), .45, .35, .008)
        for s in (-.17, .17): k.box((s, .33, -.158), (.05, .08, .012), STEEL, .35, .7, far=False)
        k.box((0, .15, -.152), (.26, .11, .002), WHITE, .7, 0, 0); k.tube([(.268, .20, -.07), (.292, .24, -.06), (.292, .24, .06), (.268, .20, .07)], .007, DARK, .4, .5, 4, far=False)
        for sx in (-.24, .24):
            for sz in (-.13, .13): k.box((sx, .012, sz), (.03, .024, .03), DARK, .7, far=False)
        k.pop()
    grey, green = (.66, .68, .68), (.20, .30, .24)
    bx(-.45, 0, .02, 6, grey); bx(-.42, .39, .0, -5, (.55, .57, .58)); bx(.30, 0, -.05, -14, grey); bx(.95, 0, .06, 9, green)
    k.block(-.75, -.22, 1.25, .25)

@kind
def milk_cans(k):
    for i, (x, z, h) in enumerate(((-.36, .03, 1), (.0, .10, 1), (.34, -.02, 1), (-.16, -.28, .8), (.20, -.30, .8))):
        k.lathe((x, 0, z), [(.165 * h, 0), (.17 * h, .02), (.17 * h, .40 * h), (.10 * h, .52 * h), (.10 * h, .57 * h), (.125 * h, .58 * h), (.125 * h, .62 * h), (0, .635 * h)], (.70, .71, .71), .35, .7, 14)
        k.tube([(x - .16 * h, .36 * h, z), (x - .20 * h, .46 * h, z), (x - .12 * h, .54 * h, z)], .009, STEEL, .4, .7, 4, far=False)
        k.lathe((x, 0, z), [(.174 * h, .14), (.178 * h, .15), (.174 * h, .16)], STEEL, .4, .7, 14, far=False)
    k.block(-.55, -.45, .53, .29)

@kind
def mail_bags(k):
    """The mail: canvas bags tied at the neck on a two-wheeled hand truck and on the floor beside it."""
    r = k.r; canvas = [(.66, .62, .50), (.58, .56, .46), (.42, .47, .36), (.70, .68, .60)]
    for z in (-.42, .42):
        k.tube([(-.62, .30, z), (.55, .16, z), (.62, .05, z)], .018, (.12, .22, .34), .55, .3, 6, tint=1); k.tube([(-.62, .30, z), (-1.02, .62, z * .9)], .016, (.12, .22, .34), .55, .3, 6, tint=1)
        wheel(k, (.10, .16, z * 1.16), .16, .05, STEEL, DARK)
    k.rod((-1.02, .62, -.38), (-1.02, .62, .38), .016, DARK, .7, .1, 6); k.rod((.10, .16, -.5), (.10, .16, .5), .014, RUST, .7, .4, 6)
    for x in (-.5, -.15, .2, .52): k.box((x, .30 - (x + .62) * .12, 0), (.07, .02, .84), WOOD, .9)
    k.rod((-.60, .0, -.40), (-.60, .30, -.42), .014, DARK, .6, .3, 5); k.rod((-.60, .0, .40), (-.60, .30, .42), .014, DARK, .6, .3, 5)
    for i, (x, y, z, a) in enumerate(((-.12, .30, -.20, 4), (-.10, .30, .22, -7), (-.18, .52, .02, 9), (.40, .22, .0, 84))): k.sack((x, y, z), (.86 if i < 3 else .74, .28, .42), canvas[i % 4], rot('Y', a), .2, plain=True)
    k.sack((-.30, .72, .06), (.70, .22, .36), canvas[2], rot('Y', -14), .2, plain=True)
    k.sack((1.10, 0, -.02), (.82, .30, .44), canvas[0], rot('Y', 72), .2, plain=True); k.sack((1.14, .24, .06), (.66, .24, .38), canvas[3], rot('Y', 40), .2, plain=True)
    k.box((1.02, .40, -.20), (.12, .08, .003), WHITE, .9, 0, 0, pics={'z-': 'news1'}, far=False)
    k.block(-1.06, -.52, 1.42, .50)

@kind
def linen_bags(k):
    """Bed linen for the air-conditioned coaches: big white and blue laundry bundles waiting for a train."""
    r = k.r
    rows = (((-.95, 0, -.05), 6), ((-.22, 0, .02), -9), ((.52, 0, -.03), 12), ((1.20, 0, .05), 70), ((-.58, .40, .0), -5), ((.18, .41, -.02), 14), ((-.20, .78, .02), 3))
    for i, (at, a) in enumerate(rows): k.sack(at, (.76, .46, .60), (.94, .95, .96) if i not in (2, 4) else (.34, .46, .62), rot('Y', a), .26, tint=0 if i not in (2, 4) else 1, plain=True)
    for x, y in ((-.95, .47), (.52, .47), (.18, .88)): k.lathe((x, y - .03, -.02), [(.05, 0), (.035, .05), (.075, .10), (.05, .13), (0, .12)], (.80, .80, .80), .95, 0, 8, far=False)
    k.block(-1.36, -.34, 1.56, .36)

@kind
def wheelchair(k):
    """The station's wheelchair, folded open by the wall."""
    blue = (.10, .16, .34)
    for z in (-.29, .29):
        wheel(k, (-.06, .30, z), .30, .035, STEEL, STEEL, 14); k.lathe((-.06, .30, z + (.035 if z > 0 else -.035)), [(.255, -.006), (.268, 0), (.255, .006)], STEEL, .3, .8, 20, m=rot('X', 90), far=False)
        wheel(k, (.40, .09, z * .86), .09, .03, DARK, DARK)
        k.tube([(-.24, .94, z * .84), (-.24, .30, z * .84), (.34, .30, z * .84), (.40, .18, z * .84)], .012, STEEL, .3, .8, 6); k.tube([(-.24, .70, z * .84), (.18, .70, z * .84), (.24, .64, z * .84), (.24, .48, z * .84), (-.22, .48, z * .84)], .012, STEEL, .3, .8, 6)
        k.tube([(-.24, .94, z * .84), (-.38, .96, z * .84)], .014, DARK, .7, 0, 6); k.box((-.02, .72, z * .84), (.32, .03, .05), DARK, .7, 0, .008)
        k.tube([(.24, .48, z * .84), (.44, .18, z * .7), (.50, .10, z * .7)], .011, STEEL, .3, .8, 6); k.box((.54, .10, z * .52), (.14, .015, .17), DARK, .7, 0, 0, rot('Z', 12))
    k.box((0, .485, 0), (.44, .03, .47), blue, .8, 0, .012, tint=1); k.box((-.235, .70, 0), (.025, .40, .47), blue, .8, 0, .01, tint=1)
    k.box((-.252, .78, 0), (.004, .16, .34), WHITE, .8, 0, 0)
    k.rod((-.1, .20, -.24), (.1, .46, .24), .010, STEEL, .3, .8, 5, far=False); k.rod((-.1, .20, .24), (.1, .46, -.24), .010, STEEL, .3, .8, 5, far=False)
    k.block(-.44, -.36, .64, .36)

@kind
def clean_cart(k):
    """The cleaners' trolley: a drum on wheels, two buckets, mops and a long broom leaning in it."""
    grn = (.10, .36, .20)
    k.lathe((0, .14, 0), [(.25, 0), (.27, .03), (.30, .74), (.315, .78), (.29, .78), (.25, .10)], grn, .5, 0, 16, tint=1)
    for a in (45, 135, 225, 315): wheel(k, (math.cos(math.radians(a)) * .22, .07, math.sin(math.radians(a)) * .22), .07, .035, DARK, STEEL)
    for i, (x, z, lean, h) in enumerate(((-.12, .10, -7, 1.62), (.06, .14, 5, 1.55), (.14, .02, 13, 1.70))):
        k.push((x, .25, z), rot('Z', -lean) @ rot('X', -5)); k.rod((0, 0, 0), (0, h, 0), .013, (.72, .55, .32) if i else (.2, .4, .66), .7, 0, 6)
        if i < 2: k.lathe((0, h, 0), [(.02, -.02), (.06, .03), (.09, .13), (.06, .22), (0, .24)], (.72, .70, .64), .95, 0, 9)
        else: k.box((0, h + .02, 0), (.42, .05, .06), WOOD, .8); k.box((0, h + .08, 0), (.40, .09, .05), (.66, .54, .30), .95)
        k.pop()
    for i, x in enumerate((.50, .82)):
        k.lathe((x, 0, -.04 + i * .06), [(.12, 0), (.15, .28), (.158, .285), (.14, .28), (.115, .02)], ((.60, .10, .08), (.10, .25, .58))[i], .45, 0, 14); k.lathe((x, .19, -.04 + i * .06), [(.135, 0), (0, 0)], (.30, .32, .30), .1, 0, 12, far=False)
        k.tube([(x - .15, .27, -.04 + i * .06), (x - .10, .38, -.06 + i * .06), (x + .10, .38, -.06 + i * .06), (x + .15, .27, -.04 + i * .06)], .005, STEEL, .3, .8, 4, far=False)
    k.sack((-.46, 0, .02), (.44, .52, .40), (.07, .07, .08), rot('Y', 20), .3, plain=True)
    k.block(-.70, -.34, 1.0, .36)

@kind
def crates(k):
    """A stall's empties: plastic bottle crates in two stacks, cartons folded flat behind them, a gas cylinder."""
    r = k.r; cols = [(.62, .10, .08), (.62, .10, .08), (.74, .55, .08), (.10, .24, .52)]
    for j, (x, n) in enumerate(((-.62, 5), (-.12, 3))):
        for i in range(n):
            k.push((x + r.uniform(-.012, .012), i * .27, r.uniform(-.01, .01)), rot('Y', r.uniform(-4, 4))); c = cols[(i + j) % 3]
            for z in (-.15, .15):
                for y in (.03, .13, .24): k.box((0, y, z), (.44, .045, .014), c, .5, tint=1)
            for xx in (-.215, .215):
                k.box((xx, .06, 0), (.014, .10, .30), c, .5, tint=1); k.box((xx, .24, 0), (.014, .045, .30), c, .5, tint=1)
                for z in (-.15, .15): k.box((xx, .13, z), (.022, .26, .022), c, .5, tint=1)
            k.box((0, .012, 0), (.43, .018, .30), c, .5, tint=1)
            if i == n - 1 and not k.lod:
                for bx in range(6):
                    for bz in range(4):
                        if r.random() < .8: k.lathe((-.175 + bx * .07, .02, -.105 + bz * .07), [(.028, 0), (.028, .15), (.011, .22), (.012, .25), (0, .25)], r.choice([(.14, .30, .16), (.56, .66, .64), (.30, .16, .06)]), .12, 0, 6, far=False)
            k.pop()
    for i in range(5): k.box((-.36 + i * .012, .42 + i * .004, .20 + i * .012), (.90, .80, .008), (.55, .40, .26), .92, 0, 0, rot('X', -7 - i) @ rot('Z', i * 1.5 - 3), pics={'z-': 'carton'})
    k.lathe((.42, 0, .02), [(.13, 0), (.13, .03), (.155, .06), (.16, .12), (.16, .44), (.13, .53), (.05, .565), (.04, .60), (0, .60)], (.60, .10, .08), .45, .3, 16)
    k.lathe((.42, .55, .02), [(.115, 0), (.12, .01), (.12, .12), (.112, .12)], (.60, .10, .08), .45, .3, 14)
    k.block(-.88, -.20, .60, .34)

@kind
def stools_stack(k):
    """Moulded chairs of the stall, stacked, and a short pile of stools."""
    for i in range(6):
        k.push((-.28 + i * .012, i * .085, 0), rot('X', 0)); c = (.62, .12, .10)
        k.box((0, .42, 0), (.43, .025, .42), c, .4, 0, .01, tint=1); k.box((0, .64, .215), (.42, .40, .022), c, .4, 0, .01, rot('X', 9), tint=1)
        for x in (-.20, .20): k.tube([(x, .43, -.18), (x, .62, -.16), (x, .63, .12), (x, .70, .22)], .014, c, .4, 0, 5, tint=1)
        if i in (0, 1) or not k.lod:
            for x in (-.19, .19):
                for z in (-.18, .19): k.rod((x * 1.08, 0 if i == 0 else .30, z * 1.10), (x, .42, z), .018, c, .4, 0, 5, tint=1)
        k.pop()
    for j in range(4):
        y = j * .06
        k.lathe((.36, y, .02), [(.155, .43), (.165, .45), (.15, .465), (0, .46)], (.12, .28, .56), .4, 0, 12)
        for i in range(4):
            a = math.tau * (i + .5) / 4
            if j == 0 or not k.lod: k.rod((.36 + math.cos(a) * .20, y, .02 + math.sin(a) * .20), (.36 + math.cos(a) * .14, y + .44, .02 + math.sin(a) * .14), .02, (.12, .28, .56), .4, 0, 4, .016)
    k.block(-.54, -.24, .58, .34)

@kind
def luggage_heap(k):
    """A family's things put down together: cases, a duffel, a bucket with a lid, a rolled mat, a carton with rope."""
    def case_(x, z, w, h, d, c, a, y=0):
        k.push((x, y, z), rot('Y', a)); k.box((0, h * .5 + .04, 0), (w, h, d), c, .5, 0, .03)
        for i in range(3): k.box((-w * .3 + i * w * .3, h * .5 + .04, -d * .5 - .003), (.02, h * .86, .008), tuple(q * .7 for q in c), .5, 0, 0, far=False)
        for xx in (-w * .36, w * .36): k.lathe((xx, .0, 0), [(.0, 0), (.03, .0), (.03, .05), (0, .05)], DARK, .7, 0, 6, far=False)
        k.tube([(-w * .22, h + .04, d * .3), (-w * .22, h + .34, d * .3), (w * .22, h + .34, d * .3), (w * .22, h + .04, d * .3)], .009, STEEL, .3, .7, 4, far=False); k.pop()
    case_(-.72, .06, .46, .66, .27, (.10, .15, .32), 8); case_(-.22, .10, .42, .58, .25, (.42, .07, .10), -5)
    k.sack((.40, 0, .02), (.78, .36, .36), (.09, .10, .11), rot('Y', 6), .12, tie=False, plain=True); k.box((.40, .345, .02), (.30, .02, .05), (.5, .08, .07), .8, 0, 0, rot('Y', 6), far=False)
    k.sack((.38, .32, .05), (.60, .28, .32), (.52, .20, .10), rot('Y', -12), .15, tie=False, plain=True)
    k.box((.98, .17, .04), (.42, .34, .34), (.55, .40, .26), .92, 0, .006, rot('Y', 12), pics={'z-': 'carton', 'x+': 'carton', 'x-': 'carton'})
    k.tube([(.76, .17, -.16), (.98, .35, -.15), (1.19, .17, -.10)], .007, (.72, .62, .36), .9, 0, 4, far=False)
    k.lathe((-.48, 0, -.26), [(.10, 0), (.135, .24), (.14, .25), (.14, .27), (.03, .285), (0, .285)], (.12, .42, .30), .45, 0, 13); k.lathe((.02, 0, -.24), [(.075, 0), (.075, .22), (.05, .24), (0, .25)], (.74, .75, .75), .25, .8, 12)
    k.rod((.70, .40, .12), (1.30, .42, .06), .075, (.62, .42, .16), .95, 0, 10)
    k.block(-1.0, -.42, 1.34, .28)

# ------------------------------------------------------------------------------------------------ stalls

def packets(k, x0, x1, y, z, n, first, both=True, turn=0):
    """A strip of packets hung from a rail."""
    for i in range(n):
        x = x0 + (x1 - x0) * (i + .5) / n; w = (x1 - x0) / n * .92; h = w * 1.35
        a = k.r.uniform(-5, 5)
        k.push((x, y - h / 2, z), rot('Y', turn) @ rot('Z', a * .4))
        nm = 'chips%d' % ((first + i) % 16)
        if k.lod: k.box((0, 0, 0), (w, h, .02), (1, 1, 1), .3, 0, 0, pics={'z-': nm, 'z+': nm}, skip='x+ x- y+ y-')
        else:
            t = .018; f = [(-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0)]
            m = [(-w * .32, -h * .34, -t), (w * .32, -h * .34, -t), (w * .32, h * .34, -t), (-w * .32, h * .34, -t)]
            for s in (1, -1):
                uv = lambda p: (.5 - s * p[0] / w, .5 - p[1] / h)      # (read from either side)
                mm = [(p[0], p[1], p[2] * s) for p in m]
                for a0 in range(4):
                    b0 = (a0 + 1) % 4; q = [f[b0], f[a0], mm[a0], mm[b0]]
                    if s < 0: q = q[::-1]
                    k.poly(q, (1, 1, 1), .25, 0, pic=nm, uv=[uv(p) for p in q])
                q = mm[::-1] if s > 0 else mm
                k.poly(q, (1, 1, 1), .25, 0, pic=nm, uv=[uv(p) for p in q])
        k.pop()

def jar(k, x, y, z, fill, h=.20, r=.062):
    k.lathe((x, y, z), [(r, 0), (r * 1.03, .01), (r * 1.03, h * .74), (r * .8, h * .84)], fill, .12, 0, 10)
    k.lathe((x, y + h * .84, z), [(r * .86, 0), (r * .86, h * .14), (0, h * .16)], (.70, .10, .08), .4, 0, 10, tint=1)

def bottle(k, x, y, z, n, h=.24):
    col = [(.72, .84, .90), (.16, .05, .03), (.92, .42, .06), (.55, .80, .25), (.30, .06, .24), (.92, .62, .08)][n]
    k.lathe((x, y, z), [(.034, 0), (.034, h * .30), (.034, h * .62), (.014, h * .86), (.014, h * .92)], col, .1, 0, 8, pic='label%d' % n, picseg=1)
    k.lathe((x, y + h * .91, z), [(.017, 0), (.017, h * .09), (0, h * .09)], [(.1, .3, .7), (.7, .08, .06), (.9, .4, .1), (.1, .5, .2), (.8, .8, .8), (.1, .5, .2)][n], .4, 0, 7, far=False)

def fruit(k, c, r, col, n=1):
    k.lathe(c, [(0, -r), (r * .7, -r * .7), (r, 0), (r * .7, r * .7), (0, r * .9)], col, .4, 0, 8)

def bananas(k, x, y, z, col=(.86, .66, .10)):
    """A bunch hung by its stalk, hands of fruit curling up."""
    k.rod((x, y, z), (x, y - .52, z), .018, (.35, .42, .15), .8, 0, 5)
    rings = 6 if not k.lod else 3
    for ring in range(rings):
        yy = y - .09 - ring * (.40 / rings); R = .125 - .055 * ring / rings
        for i in range(9 if not k.lod else 5):
            a = math.tau * (i + ring * .5) / (9 if not k.lod else 5) + k.r.uniform(-.1, .1); c, s = math.cos(a), math.sin(a); q = k.r.uniform(.9, 1.1) * R
            g = k.r.choice([col, tuple(e * .88 for e in col), tuple(e * .95 for e in col)])
            k.tube([(x + c * .02, yy - .01, z + s * .02), (x + c * q * .85, yy - .045, z + s * q * .85), (x + c * q * 1.2, yy + .0, z + s * q * 1.2), (x + c * q * 1.22, yy + .075, z + s * q * 1.22)], .019 if not k.lod else .030, g, .5, 0, 6 if not k.lod else 4)
            if not k.lod: k.box((x + c * q * 1.22, yy + .083, z + s * q * 1.22), (.012, .016, .012), (.10, .08, .04), .8, 0, 0)

def lamp_lit(k, a, b, r=.016):
    k.rod(a, b, r, (1, .96, .86), .4, -1.0, 6, caps=False)

@kind
def stall_refresh(k):
    """The catering stall under every shed (Ernakulam, Kollam): steel counter with glass, shelves of packets behind,
    strips of chips hung in front, urn, jars, bottles, its name over it. 3.0 long, 1.5 deep; one serves from -z."""
    r = k.r; L, D, H = 3.0, 1.5, 2.65; g = (.10, .36, .26)
    k.box((0, .03, 0), (L, .06, D), CEMENT, .9)
    # Back and ends of painted sheet, half height in the ends.
    k.box((0, 1.25, D / 2 - .02), (L, 2.4, .04), g, .5, .1, tint=1)
    for x in (-L / 2 + .02, L / 2 - .02): k.box((x, 1.25, .28), (.04, 2.4, D - .60), g, .5, .1, tint=1)
    for x in (-L / 2 + .03, L / 2 - .03): k.box((x, 1.3, -D / 2 + .04), (.06, 2.5, .06), STEEL, .35, .6)
    # The counter: tiled front, steel top, a glass case on it.
    k.box((0, .50, -D / 2 + .22), (L - .1, .88, .36), WHITE, .3, 0, .004, pics={}, far=True)
    n = 6
    for i in range(n): k.poly([(-(L - .1) / 2 + (i + 1) * (L - .1) / n, .08, -D / 2 + .037), (-(L - .1) / 2 + i * (L - .1) / n, .08, -D / 2 + .037), (-(L - .1) / 2 + i * (L - .1) / n, .78, -D / 2 + .037), (-(L - .1) / 2 + (i + 1) * (L - .1) / n, .78, -D / 2 + .037)], (1, 1, 1), .2, 0, pic='tiles')
    k.box((0, .86, -D / 2 + .037), (L - .1, .14, .006), (.72, .12, .08), .4, 0, 0, tint=1)
    k.box((0, .965, -D / 2 + .20), (L - .04, .05, .48), (.76, .77, .78), .25, .8)
    k.glow = .16
    k.push((-.55, .99, -D / 2 + .17))
    for y in (0, .20, .40): k.box((0, y, 0), (1.5, .014, .32), STEEL, .3, .7)
    for x in (-.74, 0, .74):
        for z in (-.155, .155): k.box((x, .2, z), (.016, .42, .016), STEEL, .3, .7, far=False)
    for lvl in range(2):       # snacks on trays: vada, samosa, pazhampori, puffs
        for i in range(9 if not k.lod else 4):
            for j in range(3 if not k.lod else 1):
                x = -.66 + i * (.165 if not k.lod else .42); z = -.10 + j * .10
                c = [(.62, .36, .12), (.72, .46, .16), (.80, .52, .14), (.70, .50, .24)][(i // 3 + lvl) % 4]
                if (i // 3 + lvl) % 2: k.lathe((x, lvl * .2 + .035, z), [(.03, -.022), (.045, 0), (.03, .022), (.012, .012)], c, .8, 0, 7)
                else: k.box((x, lvl * .2 + .03, z), (.10, .036, .06), c, .8, 0, .014, rot('Y', r.uniform(-20, 20)))
    k.pop()
    # Urn, kettle, glasses, jars.
    k.lathe((.55, .99, -D / 2 + .22), [(.13, 0), (.14, .02), (.14, .40), (.10, .46), (.02, .48), (.02, .52), (0, .52)], (.80, .81, .82), .2, .85, 16)
    k.rod((.55, 1.06, -D / 2 + .08), (.55, 1.06, -D / 2 + .01), .012, (.7, .5, .2), .3, .8, 6, far=False)
    for i in range(5): k.lathe((.30 + (i % 3) * .075, .99, -D / 2 + .10 + (i // 3) * .08), [(.024, 0), (.032, .09), (.028, .09), (.02, .01)], (.80, .86, .84), .1, 0, 8, far=False)
    for i in range(5): jar(k, .80 + i * .145, .99, -D / 2 + .14, [(.80, .50, .16), (.70, .20, .10), (.86, .80, .60), (.45, .26, .12), (.88, .66, .14)][i])
    # Shelves on the back wall with packets, bottles and tins.
    for lvl, y in enumerate((.62, .98, 1.34, 1.70)):
        k.box((0, y, D / 2 - .20), (L - .16, .022, .32), (.80, .78, .70), .7)
        x = -L / 2 + .16
        while x < L / 2 - .16:
            if lvl == 1 or (lvl == 3 and x > .3): bottle(k, x, y + .012, D / 2 - .24, r.randrange(6)); x += .078 if not k.lod else .16
            elif lvl == 0: k.box((x + .05, y + .09, D / 2 - .22), (.115, .15, .09), (1, 1, 1), .5, 0, 0, pics={'z-': 'biscuit%d' % r.randrange(10)}, far=True); x += .125
            else:
                nm = 'chips%d' % r.randrange(16); k.box((x + .055, y + .095, D / 2 - .24), (.11, .16, .07), (1, 1, 1), .3, 0, .0, rot('X', -8), pics={'z-': nm}); x += .12
    k.poly([(L / 2 - .05, .1, D / 2 - .045), (-L / 2 + .05, .1, D / 2 - .045), (-L / 2 + .05, 2.25, D / 2 - .045), (L / 2 - .05, 2.25, D / 2 - .045)], (.72, .70, .60), .7)
    # Strips of packets from the front rail, and at the ends outside.
    k.glow = .07
    k.rod((-L / 2 + .05, 2.14, -D / 2 + .03), (L / 2 - .05, 2.14, -D / 2 + .03), .012, STEEL, .3, .7, 6)
    for i in range(7):
        x = (-1.42, -1.27, -1.12, -.20, .98, 1.13, 1.28)[i]
        for j in range(4 if i not in (3,) else 2): packets(k, x - .07, x + .07, 2.12 - j * .185, -D / 2 + .03 - .012 * (j % 2), 1, i * 5 + j * 3)
    for j in range(4):
        for z in (-.02, .16): k.push((L / 2 + .02, 0, z)); packets(k, -.07, .07, 2.05 - j * .185, 0, 1, j * 4 + int(z * 10), turn=90); k.pop()
    bananas(k, -L / 2 - .14, 2.10, -D / 2 + .20)
    k.glow = 0.
    # The fascia, its underside lit, and the sheet roof.
    k.box((0, 2.44, -D / 2 - .02), (L + .16, .36, .10), (.20, .20, .20), .5, 0, .006)
    k.poly([(L / 2 + .04, 2.29, -D / 2 - .075), (-L / 2 - .04, 2.29, -D / 2 - .075), (-L / 2 - .04, 2.60, -D / 2 - .075), (L / 2 + .04, 2.60, -D / 2 - .075)], (1, 1, 1), .4, -.12, pic='refresh', words=True)
    for x, nm in ((-L / 2 - .003, 'tea'), (L / 2 + .003, 'tea')):
        q = [(x, 2.32, D / 2 - .2), (x, 2.32, -D / 2 + .1), (x, 2.58, -D / 2 + .1), (x, 2.58, D / 2 - .2)]
        k.poly(q if x > 0 else [q[1], q[0], q[3], q[2]], (1, 1, 1), .4, -.10, pic=nm, words=True)
    lamp_lit(k, (-1.2, 2.24, -.25), (-.1, 2.24, -.25)); lamp_lit(k, (.2, 2.24, -.25), (1.3, 2.24, -.25))
    k.box((0, 2.27, .0), (L, .03, D - .05), (.75, .75, .70), .7)
    k.box((0, 2.64, .05), (L + .1, .04, D + .1), (.45, .47, .48), .6, .3)
    # Crates, a gas bottle and the bin beside it.
    k.lathe((L / 2 + .24, 0, .45), [(.13, 0), (.15, .04), (.15, .46), (.09, .56), (.09, .62)], (.68, .10, .07), .45, .2, 12)
    k.lathe((L / 2 + .22, 0, .02), [(.13, 0), (.16, .40), (.165, .42), (.15, .42), (.12, .03)], TEAL, .5, 0, 12, tint=2)
    for y in range(3): k.box((-L / 2 - .26, .14 + y * .27, .38), (.42, .25, .30), [(.70, .10, .08), (.10, .24, .55), (.70, .10, .08)][y], .5, 0, .01, rot('Y', r.uniform(-4, 4)))
    k.block(-L / 2 - .48, -D / 2 - .07, L / 2 + .40, D / 2)

@kind
def stall_books(k):
    """The book stall: sloping racks of magazines, newspapers in piles, books in rows behind."""
    r = k.r; L, D = 2.6, 1.3; c = (.12, .22, .40)
    k.box((0, .03, 0), (L, .06, D), CEMENT, .9)
    k.box((0, 1.2, D / 2 - .02), (L, 2.3, .04), c, .5, .1, tint=1)
    for x in (-L / 2 + .02, L / 2 - .02): k.box((x, 1.2, .12), (.04, 2.3, D - .28), c, .5, .1, tint=1)
    k.box((0, .42, -D / 2 + .24), (L - .06, .74, .42), WOOD, .7, tint=1)
    k.box((0, .80, -D / 2 + .22), (L, .03, .50), (.55, .40, .26), .6)
    k.glow = .15
    # Newspapers and magazines on the counter, spread like tiles.
    for i in range(12 if not k.lod else 8):
        x = -L / 2 + .12 + i * (L - .24) / (12 if not k.lod else 8) + .07
        k.box((x, .825 + (i % 3) * .006, -D / 2 + .10), (.17, .012 + .03 * (i % 4), .24), (.82, .80, .74), .8, 0, 0, rot('Y', r.uniform(-6, 6)), pics={'y+': 'news%d' % (i % 3) if i % 3 else 'cover%d' % (i % 24)})
    # The rack above it, leaning back: four rows of covers.
    for row in range(5):
        y, z = .98 + row * .245, -.02 + row * .075
        k.box((0, y - .125, z - .02), (L - .1, .02, .05), (.55, .40, .26), .6)
        n = 14 if not k.lod else 7
        for i in range(n):
            x = -L / 2 + .06 + (i + .5) * (L - .12) / n; w = (L - .12) / n * .92
            k.box((x, y, z), (w, .225, .008), (.9, .9, .85), .3, 0, 0, rot('X', -16), pics={'z-': 'cover%d' % r.randrange(24)}, skip='z+')
    # Hung in front, clipped to strings.
    for i in range(6):
        for j in range(3 if i in (0, 5) else 1):
            x = -L / 2 + .14 + i * (L - .28) / 5
            k.box((x, 2.10 - j * .255, -D / 2 + .02), (.17, .24, .006), (1, 1, 1), .3, 0, 0, rot('Z', r.uniform(-3, 3)), pics={'z-': 'cover%d' % ((i * 5 + j * 7) % 24), 'z+': 'cover%d' % ((i * 3 + j) % 24)}, skip='x+ x- y+ y-')
    k.glow = 0.
    k.rod((-L / 2, 2.23, -D / 2 + .02), (L / 2, 2.23, -D / 2 + .02), .01, STEEL, .3, .7, 5)
    for x in (-L / 2 + .02, L / 2 - .02): k.box((x, 1.55, -D / 2 + .02), (.04, 1.5, .04), STEEL, .35, .6)
    k.box((0, 2.40, -D / 2), (L + .1, .30, .08), c, .5, tint=1)
    k.poly([(L / 2, 2.27, -D / 2 - .044), (-L / 2, 2.27, -D / 2 - .044), (-L / 2, 2.54, -D / 2 - .044), (L / 2, 2.54, -D / 2 - .044)], (1, 1, 1), .4, -.12, pic='book', words=True)
    lamp_lit(k, (-.6, 2.21, -.3), (.6, 2.21, -.3)); k.box((0, 2.40, .04), (L + .06, .04, D), (.5, .5, .5), .6, .2)
    for i in range(3): k.box((-L / 2 - .20, .10 + i * .17, .30), (.30, .17, .40), (1, 1, 1), .8, 0, .004, rot('Y', r.uniform(-5, 5)), pics={'z-': 'newsstack', 'z+': 'newsstack', 'x+': 'newsstack', 'x-': 'newsstack', 'y+': 'news0'})
    k.block(-L / 2 - .38, -D / 2 - .06, L / 2 + .02, D / 2)

@kind
def fruit_cart(k):
    """The fruit seller's four-wheeled cart: heaps of oranges, apples, guavas, a melon, bananas on the rail, scales, a lamp."""
    r = k.r; L, W, h = 1.9, .95, .80
    k.box((0, h, 0), (L, .04, W), WOOD, .9, 0, .004, pics={'y+': 'plank'})
    for z in (-W / 2, W / 2): k.box((0, h + .05, z), (L, .11, .03), (.16, .42, .60), .6, tint=1)
    for x in (-L / 2, L / 2): k.box((x, h + .05, 0), (.03, .11, W), (.16, .42, .60), .6, tint=1)
    for x in (-L * .36, L * .36):
        for z in (-W * .40, W * .40): k.box((x, h - .28, z), (.05, .50, .05), (.16, .42, .60), .6, tint=1)
        k.rod((x, .28, -W * .48), (x, .28, W * .48), .018, DARK, .6, .4, 6)
        for z in (-W * .48, W * .48): wheel(k, (x, .28, z), .28, .045, (.45, .46, .46), DARK, 12)
    k.glow = .10
    heaps = [(-.68, -.18, (.90, .42, .06), .040), (-.30, -.20, (.70, .08, .08), .042), (.08, -.18, (.55, .66, .18), .042), (.46, -.20, (.92, .60, .10), .046), (-.66, .24, (.36, .10, .18), .030), (-.24, .22, (.62, .72, .25), .038), (.78, .15, (.10, .30, .10), .125)]
    for x, z, c, q in heaps:
        k.lathe((x, h + .02, z), [(.17, 0), (.185, .05), (.17, .05), (.15, .015)], (.55, .42, .26), .9, 0, 10, far=False)
        if q > .1:
            for dx, dz in ((0, 0), (-.02, -.26)): k.lathe((x + dx, h + .02 + q * .85, z + dz), [(0, -q * .85), (q * .7, -q * .6), (q, 0), (q * .7, q * .6), (0, q * .85)], c, .4, 0, 12)
            continue
        if k.lod: k.lathe((x, h + .03, z), [(.16, 0), (.12, .08), (0, .15)], c, .5, 0, 8); continue
        for lay, n, R in ((0, 9, .125), (1, 6, .078), (2, 3, .035), (3, 1, 0)):
            for i in range(n):
                a = math.tau * i / n + lay; v = r.uniform(.85, 1.1)
                fruit(k, (x + math.cos(a) * R, h + .05 + q + lay * q * 1.5, z + math.sin(a) * R), q, tuple(min(1, e * v) for e in c))
    k.glow = 0.
    for x in (-L / 2 + .04, L / 2 - .04): k.box((x, h + .62, W / 2 - .03), (.035, 1.2, .035), WOOD, .9)
    k.tube([(.05, h + 1.18, W / 2 - .03), (.05, h + 1.10, W / 2 - .10), (.05, h + .98, W / 2 - .12)], .005, DARK, .6, 0, 4, far=False); k.lathe((.05, h + .88, W / 2 - .12), [(0, 0), (.03, .02), (.035, .05), (.015, .09)], (1, .95, .8), .3, -1.6, 8)
    k.rod((-L / 2, h + 1.18, W / 2 - .03), (L / 2, h + 1.18, W / 2 - .03), .014, WOOD, .9, 0, 5)
    for x in (-.60, -.2, .25): bananas(k, x, h + 1.16, W / 2 - .05, (.86, .66, .10) if x < .2 else (.42, .56, .16))
    k.box((.62, h + .10, .28), (.26, .12, .24), (.75, .76, .76), .3, .7); k.box((.62, h + .175, .28), (.28, .02, .26), STEEL, .25, .8); k.box((.62, h + .11, .155), (.14, .05, .004), (.02, .03, .02), .2, far=False)
    k.poly([(L / 2 - .1, h - .30, -W / 2 - .02), (-L / 2 + .1, h - .30, -W / 2 - .02), (-L / 2 + .1, h - .04, -W / 2 - .02), (L / 2 - .1, h - .04, -W / 2 - .02)], (1, 1, 1), .6, 0, pic='fruit', words=True, both=True)
    for i, (x, z) in enumerate(((-.3, .05), (.25, .0))): k.box((x, .14, z), (.42, .26, .34), (.50, .36, .22), .9, 0, .004, pics={'z-': 'plank', 'z+': 'plank'}, far=False)
    k.block(-L / 2 - .02, -W / 2 - .05, L / 2 + .02, W / 2 + .05)

@kind
def tea_boiler(k):
    """A tea man's table: boiler, stove, milk pan, rows of glasses, buns under glass, two stools' room in front."""
    k.box((0, .78, 0), (1.5, .03, .62), (.74, .75, .76), .3, .7)
    for x in (-.70, .70):
        for z in (-.27, .27): k.box((x, .385, z), (.035, .77, .035), (.30, .34, .36), .5, .3)
    k.box((0, .22, 0), (1.42, .02, .55), (.5, .4, .28), .8); k.box((0, .52, .29), (1.42, .50, .015), (.74, .16, .10), .5, tint=1); k.box((0, .55, -.30), (1.42, .42, .012), (.74, .16, .10), .5, tint=1)
    k.poly([(.65, .40, -.31), (-.65, .40, -.31), (-.65, .68, -.31), (.65, .68, -.31)], (1, 1, 1), .5, 0, pic='tea', words=True)
    k.lathe((-.48, .80, .04), [(.15, 0), (.165, .03), (.165, .48), (.12, .56), (.05, .58), (.05, .78), (.07, .80), (0, .82)], (.72, .46, .20), .28, .85, 16)
    k.rod((-.48, .88, -.12), (-.48, .88, -.20), .014, (.8, .6, .25), .3, .8, 6, far=False)
    k.box((-.02, .84, .06), (.36, .09, .34), DARK, .6, .3); k.lathe((-.02, .89, .06), [(.13, 0), (.15, .10), (.155, .10), (.14, .015)], STEEL, .3, .8, 14); k.lathe((-.02, .97, .06), [(.138, 0), (0, .002)], (.92, .90, .84), .3, 0, 12)
    for i in range(12): k.lathe((.26 + (i % 6) * .075, .80, -.20 + (i // 6) * .08), [(.022, 0), (.030, .085), (.026, .085), (.018, .01)], (.78, .84, .82), .1, 0, 7, far=False)
    k.box((.48, .93, .13), (.44, .26, .26), (.70, .78, .78), .1); k.box((.48, 1.07, .13), (.46, .02, .28), STEEL, .3, .7)
    for i in range(3): k.box((.35 + i * .13, .90, .02), (.11, .06, .05), (.66, .40, .16), .7, 0, .015, far=False)
    k.rod((.30, .24, .05), (.30, .60, .05), .13, (.66, .10, .07), .45, .2, 10); k.lathe((-.3, .23, .0), [(.13, 0), (.15, .24), (.14, .24)], (.15, .35, .65), .5, 0, 10)
    k.block(-.77, -.34, .77, .33)

@kind
def umbrella_big(k):
    """A vendor's garden umbrella on a tyre rim, orange and white."""
    k.lathe((0, 0, 0), [(.26, 0), (.28, .05), (.20, .12), (.06, .14)], CEMENT, .9, 0, 12); k.rod((0, .1, 0), (0, 2.45, 0), .022, WHITE, .5, .2, 7)
    n = 8; R = 1.15
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
        c = [(.86, .40, .12), (.86, .85, .78)][i % 2]
        rings = [(0, 2.44), (R * .5, 2.32), (R, 2.02)]
        for (r0, y0), (r1, y1) in zip(rings, rings[1:]):
            q = [(r0 * math.cos(a0), y0, r0 * math.sin(a0)), (r0 * math.cos(a1), y0, r0 * math.sin(a1)), (r1 * math.cos(a1), y1, r1 * math.sin(a1)), (r1 * math.cos(a0), y1, r1 * math.sin(a0))]
            if r0 == 0: q = [q[0], q[2], q[3]]
            k.poly(q[::-1] if True else q, c, .85, 0, both=True, tint=1 if i % 2 == 0 else 0)
        q = [(R * math.cos(a0), 2.02, R * math.sin(a0)), (R * math.cos(a1), 2.02, R * math.sin(a1)), (R * math.cos(a1), 1.90, R * math.sin(a1)), (R * math.cos(a0), 1.90, R * math.sin(a0))]
        k.poly(q, c, .85, 0, both=True, tint=1 if i % 2 == 0 else 0)
        k.rod((0, 2.05, 0), (R * .5 * math.cos(a0), 2.30, R * .5 * math.sin(a0)), .006, STEEL, .4, .6, 4, far=False)
    k.block(-.28, -.28, .28, .28)

# ------------------------------------------------------------------------------------------------ water, waste, fire

@kind
def water_cooler(k):
    """The tiled drinking-water point: a tank behind a tiled wall, steel basin with a row of taps, its board (all stations)."""
    k.box((0, .40, .10), (1.9, .80, .50), WHITE, .3); k.box((0, .95, .28), (1.9, 1.5, .14), WHITE, .3)
    for i in range(4):
        x = -.95 + i * .475
        for y0, y1, z in ((0, .47, -.154), (.98, 1.45, .205), (1.45, 1.70, .205)):
            k.poly([(x + .475, y0, z), (x, y0, z), (x, y1, z), (x + .475, y1, z)], (1, 1, 1), .2, 0, pic='tiles')
    k.box((0, .80, .0), (1.86, .03, .50), STEEL, .25, .8); k.box((0, .70, .0), (1.74, .16, .40), (.50, .52, .53), .3, .7); k.box((0, .86, -.24), (1.86, .10, .02), STEEL, .25, .8)
    for i in range(5):
        x = -.72 + i * .36
        k.tube([(x, 1.16, .21), (x, 1.17, .10), (x, 1.15, .02), (x, 1.10, .01)], .013, (.74, .70, .55), .25, .8, 6); k.box((x, 1.20, .09), (.05, .012, .018), (.74, .70, .55), .25, .8, far=False)
    k.poly([(.90, 1.37, .20), (-.90, 1.37, .20), (-.90, 1.63, .20), (.90, 1.63, .20)], (1, 1, 1), .4, 0, pic='water', words=True)
    k.lathe((0, 1.74, .36), [(.40, 0), (.42, .06), (.42, .42), (.34, .54), (.14, .58), (.14, .63), (0, .64)], (.10, .10, .11), .5, 0, 20, sx=1.55, sz=.42); k.box((0, 1.72, .36), (1.4, .05, .30), CEMENT, .9)
    k.tube([(-.98, .02, .34), (-.98, 1.5, .34), (-.80, 1.80, .32)], .022, (.82, .82, .80), .5, 0, 6)
    k.box((0, .004, -.42), (2.1, .008, .62), (.20, .19, .17), .08, 0, 0)
    k.lathe((.62, .815, -.02), [(.03, 0), (.045, .09), (.04, .09)], STEEL, .25, .8, 8, far=False)
    k.block(-1.0, -.27, 1.0, .36)

@kind
def basin(k):
    """The steel funnel basin on a pedestal (Chengannur, Alappuzha) with its two taps."""
    k.box((0, .05, 0), (.42, .10, .42), CEMENT, .9, 0, .01); k.lathe((0, .10, 0), [(.075, 0), (.06, .10), (.06, .60)], (.62, .63, .62), .4, .5, 10)
    k.lathe((0, .68, 0), [(.07, 0), (.40, .26), (.41, .28), (.39, .28), (.06, .03), (0, .03)], (.72, .73, .73), .28, .8, 18)
    k.rod((0, .70, 0), (0, 1.16, 0), .022, STEEL, .3, .8, 7)
    for s in (-1, 1): k.tube([(0, 1.12, 0), (s * .10, 1.13, 0), (s * .14, 1.10, 0), (s * .14, 1.06, 0)], .013, (.74, .70, .55), .25, .8, 6); k.box((s * .08, 1.16, 0), (.02, .012, .05), STEEL, .25, .8, far=False)
    k.box((.05, .003, -.05), (1.1, .006, .9), (.24, .23, .20), .08, 0, 0)
    k.block(-.36, -.36, .36, .36)

@kind
def bins(k):
    """Two hooded bins, one blue, one green, on a pipe stand, 'use me' on both."""
    for i, (x, c) in enumerate(((-.30, (.10, .40, .20)), (.30, (.10, .26, .58)))):
        k.lathe((x, .16, 0), [(.15, 0), (.185, .52), (.19, .54)], c, .45, 0, 14)
        k.lathe((x, .70, 0), [(.195, 0), (.19, .06), (.13, .17), (0, .21)], c, .45, 0, 14); k.box((x, .775, -.15), (.18, .07, .06), (.02, .02, .02), .9, 0, 0, rot('X', 28))
        k.poly([(x + .10, .36, -.186), (x - .10, .36, -.186), (x - .10, .50, -.186), (x + .10, .50, -.186)], (1, 1, 1), .5, 0, pic='useme', words=True)
        k.rod((x - .22, .52, 0), (x + .22, .52, 0), .014, STEEL, .4, .6, 5, far=False)
    for x in (-.55, 0, .55): k.rod((x, 0, .05), (x, .56, .02), .018, (.80, .80, .30), .5, .3, 6); k.box((x, .01, 0), (.05, .02, .40), (.80, .80, .30), .5, .3, far=False)
    k.block(-.58, -.21, .58, .22)

@kind
def bin_round(k):
    """One big moulded bin with a swing lid, pink or teal (Ernakulam)."""
    k.lathe((0, 0, 0), [(.21, 0), (.215, .02), (.27, .66), (.285, .68), (.285, .71)], (.80, .28, .30), .45, 0, 16, tint=1); k.lathe((0, .71, 0), [(.285, 0), (.28, .05), (.20, .19), (0, .24)], (.70, .20, .24), .45, 0, 16, tint=1)
    k.box((0, .80, -.262), (.24, .15, .05), (.06, .06, .06), .7, 0, .004, rot('X', 24), far=True)
    k.block(-.29, -.29, .29, .29)

@kind
def fire_rack(k):
    """Four round-bottomed sand buckets on an iron stand with a tin roof, FIRE painted on them."""
    for x in (-.62, .62):
        for z in (-.13, .13): k.box((x, .62, z), (.035, 1.24, .035), RED, .5, .2)
    k.rod((-.62, 1.02, -.13), (.62, 1.02, -.13), .014, RED, .5, .2, 6); k.rod((-.62, .55, .13), (.62, .55, .13), .014, RED, .5, .2, 6)
    k.box((0, 1.30, -.12), (1.42, .02, .30), RED, .5, .2, m=rot('X', 22)); k.box((0, 1.30, .12), (1.42, .02, .30), RED, .5, .2, m=rot('X', -22))
    for i in range(4):
        x = -.45 + i * .30
        k.lathe((x, .62, -.03), [(0, 0), (.07, .03), (.105, .12), (.125, .26), (.13, .27), (.12, .27), (.115, .24), (0, .24)], (.74, .10, .07), .4, .1, 12, cols=[(.80, .78, .72), (.80, .78, .72), (.74, .10, .07), (.74, .10, .07), (.74, .10, .07), (.74, .10, .07), (.55, .44, .30)])
        k.tube([(x - .125, .88, -.03), (x - .09, 1.0, -.10), (x, 1.03, -.13), (x + .09, 1.0, -.10), (x + .125, .88, -.03)], .006, DARK, .5, .5, 4, far=False)
        k.poly([(x + .055, .72, -.142), (x - .055, .72, -.142), (x - .055, .765, -.152), (x + .055, .765, -.152)], (1, 1, 1), .5, 0, pic='fire', words=True)
    k.block(-.66, -.18, .66, .18)

@kind
def weigh_machine(k):
    """The person-weighing machine that has stood on platforms for ever: red box, big dial, coloured lamps, mirror."""
    k.box((0, .07, -.04), (.62, .14, .74), RED, .4, .1, .02, tint=1); k.box((0, .145, -.12), (.46, .015, .44), (.70, .71, .72), .3, .7, 0, pics={'y+': 'perf'})
    k.box((0, .82, .22), (.44, 1.36, .28), RED, .35, .1, .02, tint=1); k.box((0, 1.66, .20), (.62, .62, .32), RED, .35, .1, .03, tint=1)
    k.poly([(.23, 1.43, .035), (-.23, 1.43, .035), (-.23, 1.89, .035), (.23, 1.89, .035)], (1, 1, 1), .15, -.25, pic='dial'); k.box((0, .98, .075), (.30, .62, .008), (.60, .68, .72), .05, .9, 0)
    k.box((0, 2.06, .16), (.66, .19, .05), RED, .4, 0, .01, tint=1); k.poly([(.32, 1.975, .132), (-.32, 1.975, .132), (-.32, 2.145, .132), (.32, 2.145, .132)], (1, 1, 1), .4, -.2, pic='weigh', words=True)
    for i in range(10):
        a = math.tau * i / 10
        k.lathe((math.cos(a) * .27, 1.66 + math.sin(a) * .27, .03), [(.018, 0), (.012, .016), (0, .018)], [(1, .3, .1), (.2, .9, .3), (1, .8, .2)][i % 3], .3, -.8, 6, m=rot('X', -90), far=False)
    k.block(-.33, -.42, .33, .37)

# ------------------------------------------------------------------------------------------------ plants

def croton(k, at, h, n, cols, w=.07):
    r = k.r; k.push(at)
    n = n // 2 if k.lod else n
    for i in range(n):
        a = r.uniform(0, 6.283); t = r.random(); e = .25 + .95 * (1 - t); L = h * r.uniform(.30, .46); y = h * (.18 + .62 * t)
        b = (math.cos(a) * .03, y, math.sin(a) * .03); d = (b[0] + math.cos(a) * L * e, y + L * (1.15 - e * .7), b[2] + math.sin(a) * L * e)
        k.leaf(b, d, w * r.uniform(.8, 1.3) * (1.35 if k.lod else 1), r.choice(cols), .25)
    for s in range(3): k.rod((0, 0, 0), (r.uniform(-.08, .08) * h, h * .75, r.uniform(-.08, .08) * h), .012, (.30, .24, .16), .9, 0, 4, .006, far=False)
    k.pop()

def pot(k, x, z, R, h, col=(.60, .28, .17), tint=0):
    k.lathe((x, 0, z), [(R * .62, 0), (R * .92, h * .82), (R * 1.04, h * .84), (R * 1.04, h), (R * .88, h), (R * .84, h * .90), (0, h * .90)], col, .8, 0, 14, cols=[col, col, col, col, (.4, .2, .12), (.20, .14, .09)], tint=tint)

CROT = [(.12, .34, .10), (.62, .52, .12), (.60, .16, .10), (.22, .42, .12), (.75, .40, .12)]
FERN = [(.12, .38, .10), (.18, .46, .13), (.10, .30, .09)]

@kind
def pots(k):
    """Clay pots along the wall: croton, a fern palm, a snake plant (Changanassery at night)."""
    pot(k, -.62, 0, .19, .30); croton(k, (-.62, .27, 0), .62, 46, CROT)
    pot(k, 0, .03, .22, .34, (.72, .70, .66)); 
    for i in range(9 if not k.lod else 6):
        a = math.tau * i / 9 + .3; L = .52 + .1 * (i % 3); c, s = math.cos(a), math.sin(a); P = [(0, .30, .03), (c * L * .35, .30 + L * .75, .03 + s * L * .35), (c * L * .75, .30 + L * .98, .03 + s * L * .75), (c * L * 1.05, .30 + L * .80, .03 + s * L * 1.05)]
        k.tube(P, .006, (.25, .42, .15), .7, 0, 4, far=False)
        for seg in range(1, 4):
            for t in (.0, .5) if not k.lod else (.3,):
                p = V(P[seg - 1]).lerp(V(P[seg]), t + .2); sd = V((-s, 0, c))
                for q in (-1, 1): k.leaf(p, p + sd * q * .16 * (1.6 if k.lod else 1) + V((c * .08, -.02, s * .08)), .035 * (2.4 if k.lod else 1), k.r.choice(FERN), .1)
    pot(k, .60, -.02, .17, .26)
    for i in range(12 if not k.lod else 7):
        a = math.tau * i / 12; e = .06 + .05 * (i % 3)
        k.leaf((.60 + math.cos(a) * .05, .23, -.02 + math.sin(a) * .05), (.60 + math.cos(a) * (.05 + e), .23 + .42 + .12 * (i % 4) / 3, -.02 + math.sin(a) * (.05 + e)), .06, k.r.choice([(.16, .34, .14), (.40, .48, .16), (.12, .28, .12)]), 0)
    k.block(-.84, -.24, .80, .26)

@kind
def planter(k):
    """A round masonry tub, banded in white and red ochre, bougainvillea in flower spilling over it."""
    k.lathe((0, 0, 0), [(.40, 0), (.42, .06), (.42, .50), (.48, .52), (.48, .60), (.38, .60), (.38, .54), (0, .54)], WHITE, .85, 0, 18, cols=[(.55, .20, .14), (.86, .84, .78), (.55, .20, .14), (.55, .20, .14), (.55, .20, .14), CEMENT, (.24, .16, .10)])
    r = k.r; n = 420 if not k.lod else 90
    for i in range(9):
        a = math.tau * i / 9; L = r.uniform(.45, .75); k.tube([(0, .54, 0), (math.cos(a) * L * .4, .54 + L * .9, math.sin(a) * L * .4), (math.cos(a) * L, .60 + L * .75, math.sin(a) * L)], .010, (.30, .22, .14), .9, 0, 4, far=False)
    for i in range(n):
        a = r.uniform(0, 6.283); q = r.random() ** .5; R = .72 * q; y = .72 + .72 * (1 - q * q) * r.uniform(.45, 1.1); p = V((math.cos(a) * R, y, math.sin(a) * R))
        d = V((math.cos(a) * r.uniform(.3, 1), r.uniform(-.3, .8), math.sin(a) * r.uniform(.3, 1))).normalized()
        fl = r.random() < .42
        k.leaf(p, p + d * (.10 if fl else .12) * (1.9 if k.lod else 1), (.095 if fl else .075) * (2.0 if k.lod else 1), r.choice([(.72, .08, .36), (.80, .14, .46), (.62, .06, .30)]) if fl else r.choice(FERN), .1, tint=1 if fl else 0)
    k.block(-.46, -.46, .46, .46)

@kind
def tree_ring(k):
    """The seat round a platform tree: a plastered ring, red-oxide top, whitewashed side with a green band. The tree is the
    scenery's own (rain tree, neem, almond), its trunk comes up through the soil. 2.6 m across."""
    k.lathe((0, 0, 0), [(1.26, 0), (1.26, .12), (1.26, .24), (1.26, .42), (1.32, .43), (1.32, .49), (.86, .49), (.86, .36), (0, .40)], WHITE, .8, 0, 28, cols=[(.16, .40, .24), (.84, .83, .77), (.84, .83, .77), RED, (.52, .18, .12), (.52, .18, .12), CEMENT, (.26, .17, .10)])
    r = k.r
    for i in range(34 if not k.lod else 0):
        a = r.uniform(0, 6.283); R = r.uniform(.1, 1.55); y = .41 if R < .84 else (.492 if R < 1.3 else .004)
        k.poly([(math.cos(a) * R + dx, y + .002, math.sin(a) * R + dz) for dx, dz in ((-.05, 0), (0, .022), (.05, 0), (0, -.022))], r.choice([(.42, .28, .10), (.55, .40, .12), (.35, .32, .12)]), .8)
    k.block(-1.3, -1.3, 1.3, 1.3)

@kind
def garden_bed(k):
    """A bit of station garden: bricks set on edge, white and red by turns, earth, crotons, marigolds and a hibiscus. 3 x 1."""
    L, W = 3.0, 1.0; r = k.r
    k.box((0, .05, 0), (L - .1, .09, W - .1), (.28, .18, .11), .95, 0, 0, pics={'y+': 'soil'})
    n = 22 if not k.lod else 11
    for i in range(n):
        x = -L / 2 + (i + .5) * L / n
        for z in (-W / 2, W / 2): k.box((x, .085, z), (L / n * .9, .18, .085), WHITE if i % 2 else (.60, .20, .13), .85, 0, .008, rot('Z', 14) if not k.lod else None)
    for i in range(7 if not k.lod else 4):
        for x in (-L / 2, L / 2): k.box((x, .085, -W / 2 + (i + .5) * W / (7 if not k.lod else 4)), (.085, .18, W / 7 * .9), WHITE if i % 2 else (.60, .20, .13), .85, 0, .008)
    for x, z, h, c in ((-1.15, .15, .75, CROT), (-.45, .22, .9, [(.10, .34, .10), (.14, .40, .12)]), (.35, .15, .7, CROT), (1.10, .20, .85, [(.42, .08, .12), (.50, .12, .16), (.30, .06, .12)])): croton(k, (x, .08, z), h, 54, c, .075)
    for i in range(26 if not k.lod else 12):
        x, z = r.uniform(-1.4, 1.4), r.uniform(-.42, -.12); h = r.uniform(.14, .26)
        k.rod((x, .09, z), (x, .09 + h, z), .005, (.2, .4, .15), .8, 0, 3, caps=False, far=False); c = r.choice([(.92, .56, .06), (.88, .34, .04), (.94, .76, .12)])
        k.lathe((x, .09 + h, z), [(.012, -.012), (.045, .0), (.035, .018), (0, .024)], c, .7, 0, 6)
        for q in range(3 if not k.lod else 1): a = r.uniform(0, 6.28); k.leaf((x, .10, z), (x + math.cos(a) * .1, .17, z + math.sin(a) * .1), .04, r.choice(FERN), .1)
    for i in range(5): a = i * 1.3; k.leaf((-.45 + math.cos(a) * .22, .75 + .06 * i, .2 + math.sin(a) * .2), (-.45 + math.cos(a) * .32, .80 + .06 * i, .2 + math.sin(a) * .3), .10, (.80, .06, .08), .2)
    k.block(-L / 2 - .05, -W / 2 - .05, L / 2 + .05, W / 2 + .05)

# ------------------------------------------------------------------------------------------------ boards and hoardings

@kind
def hoarding(k):
    """A flex hoarding on two steel posts at the back of the platform; the picture changes (tint picks it)."""
    for x in (-1.25, 1.25):
        k.rod((x, 0, 0), (x, 2.95, 0), .04, (.50, .52, .54), .5, .5, 8); k.box((x, .06, 0), (.26, .12, .26), CEMENT, .9)
        k.rod((x, 1.6, .03), (x, .02, .55), .022, (.50, .52, .54), .5, .5, 6)
    k.box((0, 2.16, -.03), (3.0, 1.56, .05), (.40, .42, .44), .5, .4)
    k.poly([(1.47, 1.41, -.058), (-1.47, 1.41, -.058), (-1.47, 2.91, -.058), (1.47, 2.91, -.058)], (1, 1, 1), .45, 0, pic='flex0', tint=9)
    for x in (-.75, .75): k.tube([(x, 2.94, -.02), (x, 3.08, -.10), (x, 3.10, -.42)], .012, DARK, .5, .4, 5, far=False); k.box((x, 3.08, -.46), (.24, .05, .10), DARK, .5)
    k.block(-1.32, -.1, 1.32, .58)

@kind
def flex_hang(k):
    """An advertising board hung crosswise from the shed's runners: the origin is where it hangs, both faces read."""
    k.box((0, -.42, 0), (1.62, .84, .05), DARK, .5, .3)
    for s in (-1, 1): k.poly([(-.79 * s, -.82, .028 * s), (.79 * s, -.82, .028 * s), (.79 * s, -.02, .028 * s), (-.79 * s, -.02, .028 * s)], (1, 1, 1), .4, -.10, pic='flex0', tint=9)
    for x in (-.7, .7): k.rod((x, 0, 0), (x, .42, 0), .008, DARK, .5, .5, 4)

@kind
def notice_stand(k):
    """A steel stand with papers under wire glass: the notices of the week."""
    for x in (-.72, .72): k.box((x, .92, 0), (.05, 1.84, .05), (.12, .22, .42), .5, .2); k.box((x, .02, 0), (.06, .04, .56), (.12, .22, .42), .5, .2)
    k.box((0, 1.26, 0), (1.44, .98, .05), (.12, .22, .42), .5, .2); k.box((0, 1.82, 0), (1.56, .05, .24), (.12, .22, .42), .5, .2)
    for s in (-1, 1):
        for i in range(4):
            x = -.51 + i * .34; w, h = .30, .42; y = 1.36 + k.r.uniform(-.05, .05); z = .028 * s
            nm = ['poster%d' % ((i * 3 + (s > 0) * 5) % 8), 'news1', 'timetable', 'poster%d' % ((i + 4) % 8)][i % 4]
            k.push((x, y, z), rot('Z', k.r.uniform(-3, 3))); k.poly([(-w / 2 * s, -h / 2, 0), (w / 2 * s, -h / 2, 0), (w / 2 * s, h / 2, 0), (-w / 2 * s, h / 2, 0)], (1, 1, 1), .8, 0, pic=nm); k.pop()
        k.poly([(-.66 * s, .80, .027 * s), (.66 * s, .80, .027 * s), (.66 * s, .95, .027 * s), (-.66 * s, .95, .027 * s)], (1, 1, 1), .6, 0, pic='clean' if s < 0 else 'ticket', words=True)
    k.block(-.78, -.28, .78, .28)

def wallboard(k, w, h, y, pic, words=True, frame=(.30, .19, .11), lit=0.):
    """On a wall: the origin on the floor at the wall's face, which looks to -z."""
    k.box((0, y, -.02), (w + .08, h + .08, .035), frame, .6); k.poly([(w / 2, y - h / 2, -.042), (-w / 2, y - h / 2, -.042), (-w / 2, y + h / 2, -.042), (w / 2, y + h / 2, -.042)], (1, 1, 1), .5, -lit, pic=pic, words=words)

@kind
def wall_clean(k): wallboard(k, 2.6, .33, 1.0, 'clean')
@kind
def wall_line(k): wallboard(k, 2.6, .33, 1.0, 'line')
@kind
def wall_save(k): wallboard(k, 2.6, .33, 1.0, 'save')
@kind
def wall_green(k): wallboard(k, 2.6, .33, 1.0, 'green')
@kind
def wall_mural(k):
    for x, nm in ((-1.62, 'mural0'), (1.62, 'mural1')): k.poly([(x + 1.6, .12, -.012), (x - 1.6, .12, -.012), (x - 1.6, 1.12, -.012), (x + 1.6, 1.12, -.012)], (1, 1, 1), .9, 0, pic=nm)

@kind
def nameplate(k):
    """The diamond name plate of the photographs (Muthalamada, Karunagappalli, Tirunelveli): white with a thin blue edge, a
    slim red ring, a blue bar from corner to corner; lettered by the game. Origin its middle, facing -z, its back bare."""
    H = .36
    def dia(h, z): return [(0, -h, z), (-h, 0, z), (0, h, z), (h, 0, z)]
    k.poly(dia(H, -.014), (.13, .19, .50), .35, .1)
    k.poly(dia(H - .012, -.0155), (.93, .92, .89), .32, .1)
    if not k.lod:
        n = 28
        for i in range(n):
            a, b = math.tau * i / n, math.tau * (i + 1) / n
            k.poly([(-math.cos(t) * R, math.sin(t) * R, -.0165) for t, R in ((a, .112), (a, .145), (b, .145), (b, .112))], (.74, .13, .15), .35, .1)
    k.poly([(.305, -.048, -.018), (-.305, -.048, -.018), (-.305, .048, -.018), (.305, .048, -.018)], (.09, .17, .52), .35, .1)
    k.poly(dia(H, -.010)[::-1], (.42, .43, .42), .5, .4)
    for y in (-.20, .20): k.box((0, y, .02), (.05, .03, .05), DARK, .5, far=False)

# ------------------------------------------------------------------------------------------------ on the columns and under the roof

@kind
def column_gear(k):
    """What has been fixed to a column over the years: a switch box, conduits, a socket with a hanging wire, a horn speaker,
    an old bill stuck on. Origin the column's axis at the floor; the column is .2 square."""
    k.tube([(.115, .95, -.05), (.115, 4.6, -.05)], .013, (.80, .80, .78), .6, 0, 5); k.tube([(.115, .95, .01), (.115, 3.3, .01), (.115, 4.9, .04)], .010, (.20, .20, .21), .6, 0, 5, far=False)
    k.box((.15, 1.58, -.02), (.10, .34, .24), (.55, .58, .58), .45, .4, .01); k.box((.205, 1.62, -.02), (.008, .12, .06), DARK, .5, far=False); k.box((.14, 1.16, .0), (.07, .10, .10), WHITE, .5, far=False)
    k.tube([(.14, 1.12, .0), (.17, .96, .02), (.13, .82, .03), (.115, .95, .01)], .005, DARK, .6, 0, 4, far=False)
    for y in (1.9, 2.6, 3.3, 4.0): k.box((.112, y, -.02), (.012, .02, .12), STEEL, .4, .6, far=False)
    k.push((.0, 3.42, -.14), rot('X', -78)); k.lathe((0, 0, 0), [(.05, 0), (.055, .10), (.09, .20), (.19, .32), (.20, .33), (.17, .31), (.04, .12)], (.66, .68, .68), .45, .3, 14); k.pop()
    k.box((0, 1.72, -.103), (.17, .25, .002), WHITE, .8, 0, 0, rot('Z', 4), pics={'z-': 'poster2'}); k.box((-.02, 1.42, -.103), (.15, .19, .002), WHITE, .8, 0, 0, rot('Z', -6), pics={'z-': 'poster5'}, far=False)

@kind
def downpipe(k):
    """White PVC down a column, its shoe thrown out over the plinth, a stain under it (Haripad)."""
    p = (.80, .80, .77)
    k.tube([(0, 4.95, -.17), (0, 4.6, -.165), (0, .42, -.165), (0, .30, -.19), (0, .22, -.30), (0, .20, -.42)], .055, p, .5, 0, 10)
    for y in (.45, 2.2, 3.9): k.lathe((0, y, -.165), [(.056, 0), (.066, .01), (.066, .07), (.056, .08)], p, .5, 0, 10, far=False); k.box((0, y + .2, -.12), (.15, .03, .10), STEEL, .4, .5, far=False)
    k.box((.02, .003, -.62), (.42, .006, .52), (.16, .16, .13), .5, 0, 0)

@kind
def tube_light(k):
    """One bay of a shed's lighting: two twin battens 5 m apart on a conduit; lit at night. Origin where it hangs, along x."""
    k.rod((-6, -.02, 0), (6, -.02, 0), .013, (.55, .56, .55), .6, .2, 4)
    for c in (-2.5, 2.5):
        k.box((c, -.40, 0), (1.25, .06, .13), WHITE, .5, .1)
        for z in (-.04, .04): lamp_lit(k, (c - .60, -.445, z), (c + .60, -.445, z), .014)
        for x in (-.45, .45): k.rod((c + x, 0, 0), (c + x, -.37, 0), .007, DARK, .5, .5, 4)

@kind
def tv_pair(k):
    """Two screens back to back in a steel cage on a pole from the roof."""
    k.rod((0, 0, 0), (0, -.35, 0), .025, DARK, .5, .4, 6); k.box((0, -.66, 0), (1.06, .64, .16), DARK, .45, .2, .01)
    for s in (-1, 1): k.poly([(-.49 * s, -.94, .082 * s), (.49 * s, -.94, .082 * s), (.49 * s, -.39, .082 * s), (-.49 * s, -.39, .082 * s)], (1, 1, 1), .15, -.55, pic='tv')

# ------------------------------------------------------------------------------------------------ odds and ends

@kind
def cones(k):
    for x, z, t in ((-.35, 0, 0), (.4, .06, 0)):
        k.push((x, 0, z)); k.box((0, .015, 0), (.34, .03, .34), (.10, .10, .10), .8); k.lathe((0, .03, 0), [(.13, 0), (.10, .22), (.075, .40), (.03, .68), (0, .68)], (.86, .26, .06), .5, 0, 12, cols=[(.86, .26, .06), WHITE, (.86, .26, .06), (.86, .26, .06)]); k.pop()
    k.block(-.52, -.18, .58, .24)

@kind
def works_heap(k):
    """Somebody has been mending the platform: sand, a stack of tiles, a pan and spade, cement bags under blue sheet."""
    r = k.r
    k.lathe((-.75, 0, .05), [(.72, 0), (.55, .16), (.28, .36), (.08, .44), (0, .45)], (.62, .50, .34), .98, 0, 16)
    for i in range(3):
        for j in range(3 - (i == 2)): k.box((.32 + j * .33, .08 + i * .165, .22), (.31, .16, .31), (.56, .24, .18) if i % 2 else (.55, .53, .49), .9, 0, .004, rot('Y', r.uniform(-3, 3)))
    k.sack((1.05, 0, -.35), (.62, .22, .42), (.66, .66, .62), rot('Y', 12)); k.sack((1.02, .19, -.33), (.62, .22, .42), (.66, .66, .62), rot('Y', -5))
    k.lathe((.15, .01, -.34), [(.12, 0), (.24, .10), (.25, .10), (.22, .09), (.11, .015), (0, .015)], (.18, .18, .19), .6, .5, 12)
    k.rod((-.45, .30, -.05), (.15, 1.05, .28), .016, WOOD, .9, 0, 6); k.box((-.52, .20, -.09), (.20, .012, .26), (.40, .40, .40), .5, .5, 0, rot('Z', 50))
    k.block(-1.45, -.62, 1.42, .72)

@kind
def pallet_tarp(k):
    """Goods under a blue sheet weighted with stones and tied with rope (Kayamkulam, frame 68)."""
    r = k.r; b = (.08, .26, .58); n, m = (30, 18) if not k.lod else (8, 5)
    lump = [(r.uniform(-.7, .7), r.uniform(-.35, .35), r.uniform(.16, .34), r.uniform(.04, .16)) for _ in range(9)]
    def height(x, z):
        ex, ez = (1.05 - abs(x)) / .34, (.62 - abs(z)) / .26; e = max(0., min(1., min(ex, ez)))
        h = .66 * (e * e * (3 - 2 * e)) ** .7 + sum(q * math.exp(-((x - a) ** 2 + (z - c) ** 2) / w ** 2) for a, c, w, q in lump) * e
        folds = .022 * math.sin(math.atan2(z * 1.6, x) * 23 + 3 * h) * (1 - abs(2 * e - 1)) + .006 * math.sin(x * 31 + z * 17)
        return max(.012, h + folds)
    P = [[V((-1.08 + 2.16 * i / n, 0, -.65 + 1.3 * j / m)) for j in range(m + 1)] for i in range(n + 1)]
    def nor(p):
        d = .02; return V((height(p.x - d, p.z) - height(p.x + d, p.z), 2 * d, height(p.x, p.z - d) - height(p.x, p.z + d))).normalized()
    for row in P:
        for p in row: p.y = height(p.x, p.z)
    for i in range(n):
        for j in range(m):
            q = [P[i][j], P[i][j + 1], P[i + 1][j + 1], P[i + 1][j]]; k.poly(q, b, .32, normals=[nor(p) for p in q])
    for i in range(6): a = i * 1.05; k.box((math.cos(a) * 1.0, .07, math.sin(a) * .58), (.20, .13, .14), (.42, .38, .34), .95, 0, .03, rot('Y', a * 50))
    k.tube([(-1.0, .04, -.2), (-.7, .72, -.18), (0, .86, -.15), (.7, .74, -.2), (1.0, .04, -.22)], .010, (.75, .68, .45), .9, 0, 4)
    k.block(-1.1, -.66, 1.1, .66)

@kind
def wheelchair_ramp_sign(k):
    k.rod((0, 0, 0), (0, 2.2, 0), .025, STEEL, .4, .5, 7); k.box((0, 2.0, -.03), (.44, .44, .02), (.10, .22, .60), .4); k.box((0, 1.60, -.03), (.62, .16, .02), WHITE, .5, 0, 0, pics={'z-': 'smoke'}, words=True); k.box((0, .04, 0), (.24, .08, .24), CEMENT, .9)
    k.lathe((.02, 1.97, -.045), [(.07, 0), (.085, .004), (.07, .008)], WHITE, .5, 0, 12, m=rot('X', 90)); k.rod((.0, 2.12, -.046), (.0, 2.01, -.046), .016, WHITE, .5, 0, 5); k.rod((0, 2.01, -.046), (-.09, 2.0, -.046), .016, WHITE, .5, 0, 5)
    k.block(-.13, -.13, .13, .13)

@kind
def hand_pump(k):
    """The iron pump on its concrete ring at a halt, the ground round it wet."""
    g = (.16, .34, .30)
    k.lathe((0, 0, 0), [(.62, 0), (.62, .10), (.56, .10), (.54, .05), (0, .06)], CEMENT, .85, 0, 18); k.lathe((0, .05, 0), [(.085, 0), (.075, .04), (.06, .06), (.06, .62), (.09, .64), (.09, .98), (.10, 1.0), (0, 1.02)], g, .5, .3, 12)
    k.tube([(0, .72, -.08), (0, .74, -.24), (0, .68, -.34), (0, .60, -.36)], .028, g, .5, .3, 7); k.box((0, 1.05, .03), (.06, .16, .14), g, .5, .3); k.tube([(0, 1.12, -.12), (0, 1.10, .10), (0, .98, .55), (0, .92, .78)], .016, (.55, .56, .56), .4, .6, 6)
    k.box((0, .058, -.25), (.8, .006, .5), (.22, .21, .19), .06, 0, 0); k.lathe((.16, .06, -.36), [(.10, 0), (.13, .20), (.135, .21), (.12, .20), (.09, .01)], (.10, .40, .60), .5, 0, 12, tint=1)
    k.block(-.64, -.64, .64, .84)

# --------------------------------------------------------------------------- on the walls of the building (game/station_walls.gd)
# All of them flat against the wall, which looks to -z; the origin on the floor. Always drawn joined, so they are light.
FRAME, ALU = (.26, .16, .10), (.70, .71, .71)
def face(k, x, y, w, h, z, pic, words=False, rough=.55, lit=0., turn=0., col=(1, 1, 1), uv=None):
    k.push((x, y, z), rot('Z', turn)); k.poly([(w / 2, -h / 2, 0), (-w / 2, -h / 2, 0), (-w / 2, h / 2, 0), (w / 2, h / 2, 0)], col, rough, -lit, pic=pic, words=words, uv=uv); k.pop()
def case(k, w, h, y, col=FRAME, deep=.06, back=(.12, .26, .20), glass=True):
    """A shallow case with a raised rim, its papers behind glass."""
    k.poly([(w / 2, y - h / 2, -.012), (-w / 2, y - h / 2, -.012), (-w / 2, y + h / 2, -.012), (w / 2, y + h / 2, -.012)], back, .8)
    for sx in (-1, 1): k.box((sx * (w / 2 + .02), y, -deep / 2), (.045, h + .085, deep), col, .5, skip='z+')
    for sy in (-1, 1): k.box((0, y + sy * (h / 2 + .02), -deep / 2), (w, .045, deep), col, .5, skip='z+ x+ x-')
    if glass and w > 1.1: k.box((0, y, -deep + .008), (.028, h, .02), col, .5, skip='z+ y+ y-')
def header(k, w, y, pic, h=None): k.box((0, y, -.035), (w, h or w * .156, .03), (.2, .2, .2), .6, skip='z+', pics={'z-': pic}, words=True)

@kind
def w_chart(k):
    """The case with the reservation charts, long sheets pinned one over the other."""
    case(k, 1.42, 1.12, 1.62); header(k, 1.30, 2.32, 'h_chart')
    for i, x in enumerate((-.52, -.17, .19, .53)): face(k, x, 1.60 + k.r.uniform(-.05, .05), .36, .86 + k.r.uniform(-.1, .12), -.018 - .004 * (i % 2), 'chart%d' % (i % 2), turn=k.r.uniform(-1.6, 1.6), rough=.8)
@kind
def w_times(k): case(k, 1.50, 1.50, 1.66, ALU, .05, glass=False); face(k, 0, 1.66, 1.50, 1.50, -.02, 'timings'); header(k, 1.42, 2.58, 'h_time')
@kind
def w_fares(k): case(k, 1.02, 1.02, 1.62, ALU, .05, glass=False); face(k, 0, 1.62, 1.02, 1.02, -.02, 'farelist'); header(k, 1.02, 2.26, 'h_fare')
@kind
def w_notice(k):
    """The green baize board: circulars in two rows, two of them fresh."""
    case(k, 1.36, .98, 1.58); header(k, .94, 2.24, 'h_notice', .19)
    for r_ in (0, 1): face(k, 0, 1.80 - r_ * .45, 1.32, .40, -.018, 'papers', rough=.85, uv=[(1, 1), (0, 1), (0, 0), (1, 0)][::-1] if False else ([(0, 1), (.62, 1), (.62, 0), (0, 0)] if r_ else [(.38, 1), (1, 1), (1, 0), (.38, 0)]))
@kind
def w_map(k): case(k, 1.44, 1.08, 1.68, ALU, .045, glass=False); face(k, 0, 1.68, 1.44, 1.08, -.02, 'map')
def warns(k, a):
    for i, n in enumerate(a):
        x = (i - (len(a) - 1) / 2) * .66
        k.box((x, 1.66, -.014), (.60, .86, .02), ALU, .5, .2, skip='z+', pics={'z-': 'warn%d' % n})
@kind
def w_warn_a(k): warns(k, (0, 1))
@kind
def w_warn_b(k): warns(k, (5, 3))
@kind
def w_warn_c(k): warns(k, (2,))
@kind
def w_warn_d(k): warns(k, (4, 0))
@kind
def w_bills(k):
    """Papers pasted straight on the plaster, older ones torn off beneath them."""
    for i in range(9):
        n = i % 4; x, y = k.r.uniform(-.62, .62), k.r.uniform(1.15, 1.95); w, h = .30, .42; t = k.r.uniform(-7, 7)
        k.push((x, y, -.004 - i * .0014), rot('Z', t))
        if i < 5:   # what is left of one: a ragged corner
            a, b = k.r.uniform(.25, .6), k.r.uniform(.3, .7); q = [(0, 1), (1, 1), (1, a), (.72, a + .12), (.5, b), (.22, b - .1), (0, b)]
            k.poly([((.5 - u) * w, (.5 - v) * h, 0) for u, v in q], (.86, .83, .76), .9, 0, pic='bill%d' % n, uv=q)
        else: k.poly([(w / 2, -h / 2, 0), (-w / 2, -h / 2, 0), (-w / 2, h / 2, 0), (w / 2, h / 2, 0)], (1, 1, 1), .85, 0, pic='bill%d' % n)
        k.pop()
def painted(k, pic, w, h, y): face(k, 0, y, w, h, -.006, pic, True, .85)
@kind
def w_spit(k): painted(k, 'w_spit', 1.6, .22, 1.22)
@kind
def w_foot(k): painted(k, 'w_foot', 1.7, .2125, 1.95)
@kind
def w_bridge(k): painted(k, 'w_bridge', 1.7, .2125, 1.95)
@kind
def w_clean(k): painted(k, 'clean', 1.7, .2125, 1.95)
@kind
def w_ticket(k): painted(k, 'ticket', 1.7, .2125, 1.95)
@kind
def w_smoke(k): k.box((0, 1.92, -.012), (1.02, .16, .018), ALU, .5, skip='z+', pics={'z-': 'smoke'}, words=True)
@kind
def w_help(k): k.box((0, 1.78, -.015), (1.10, .55, .022), ALU, .5, .2, skip='z+', pics={'z-': 'help139'})
@kind
def w_fire(k):
    """The red cylinder on its hook, the plate over it."""
    k.box((0, 1.78, -.012), (.24, .32, .018), ALU, .5, skip='z+', pics={'z-': 'ext'}); k.box((0, 1.36, -.02), (.08, .12, .04), DARK, .5)
    k.lathe((0, .86, -.12), [(0, 0), (.075, 0), (.082, .04), (.082, .42), (.05, .50), (.028, .52), (.028, .56), (0, .57)], (.72, .06, .05), .35, 0, 14)
    k.box((0, 1.44, -.13), (.11, .03, .05), DARK, .5); k.tube([(.03, 1.41, -.13), (.10, 1.36, -.15), (.105, 1.10, -.17), (.09, .98, -.17)], .011, DARK, .6, 0, 5); k.box((0, 1.10, -.203), (.10, .16, .004), WHITE, .6, far=False)
@kind
def w_switch(k):
    """The switchboard: two boxes, a meter, pipes up the wall and the wires somebody added since."""
    k.box((-.18, 1.62, -.07), (.52, .52, .14), (.56, .58, .58), .6, .3, skip='z+', pics={'z-': 'switch'}); k.box((.32, 1.70, -.055), (.30, .36, .11), (.30, .33, .36), .6, .3, skip='z+'); k.box((.32, 1.75, -.112), (.18, .12, .006), (.80, .82, .78), .2, skip='z+')
    k.box((.30, 1.36, -.03), (.22, .14, .06), (.86, .85, .80), .5, skip='z+')
    for x, y0, h in ((-.32, 1.88, 1.75), (-.18, 1.88, 1.75), (.32, 1.88, 1.75)): k.box((x, y0 + h / 2, -.018), (.03, h, .03), (.78, .77, .72), .6, skip='z+')
    k.tube([(-.04, 1.88, -.03), (.02, 2.10, -.03), (-.02, 2.6, -.02), (.05, 3.62, -.02)], .009, DARK, .6, 0, 3); k.tube([(.30, 1.52, -.05), (.12, 1.47, -.04), (.08, 1.52, -.05)], .009, DARK, .6, 0, 3); k.box((-.18, .68, -.018), (.03, 1.36, .03), (.78, .77, .72), .6, skip='z+')
@kind
def w_aid(k):
    k.box((0, 1.56, -.08), (.44, .40, .16), WHITE, .5, skip='z+'); face(k, 0, 1.58, .22, .22, -.1635, 'cross'); k.box((0, 1.90, -.012), (.56, .117, .018), ALU, .5, skip='z+', pics={'z-': 'h_aid'}, words=True)
@kind
def w_complain(k):
    k.box((0, 1.40, -.09), (.34, .42, .18), (.72, .10, .08), .45, .1, skip='z+'); k.box((0, 1.53, -.182), (.20, .018, .004), DARK, .5, skip='z+'); k.box((0, 1.24, -.186), (.05, .06, .012), (.62, .52, .20), .4, .6, skip='z+'); k.box((0, 1.72, -.012), (.56, .117, .018), ALU, .5, skip='z+', pics={'z-': 'h_complain'}, words=True)
@kind
def w_counter(k):
    """A window in the wall with bars and a stone sill, a clerk behind it: enquiries."""
    k.box((0, 1.42, -.03), (1.10, 1.02, .05), WHITE, .6, skip='z+'); face(k, 0, 1.42, .92, .86, -.058, 'counter', rough=.3, lit=.35)
    k.box((0, .96, -.09), (1.20, .05, .17), (.12, .12, .13), .2, 0, .008); k.box((0, 2.10, -.05), (1.06, .30, .05), ALU, .5, skip='z+', pics={'z-': 'p_enquiry'}, words=True)
@kind
def w_cooler(k):
    """An air conditioner's outside half on its brackets, the pipes, and the water that has run down below it for years."""
    k.box((0, 2.95, -.21), (.82, .56, .30), (.80, .80, .77), .5, .1, skip='z+', pics={'z-': 'grille'})
    for x in (-.28, .28): k.box((x, 2.655, -.19), (.04, .03, .38), RUST, .7, .3); k.tube([(x, 2.65, -.36), (x, 2.42, -.01)], .012, RUST, .7, .3, 4)
    k.tube([(.41, 2.9, -.16), (.50, 2.86, -.10), (.50, 3.28, -.03), (.50, 3.5, .02)], .022, (.82, .82, .78), .7, 0, 5); k.tube([(-.34, 2.67, -.12), (-.36, 2.4, -.04), (-.35, 1.9, -.02)], .010, (.75, .75, .7), .6, 0, 3)
    for x, w, h in ((-.35, .055, 1.75), (-.30, .03, 1.1), (-.41, .035, .7)): k.poly([(x + w / 2, 1.9 - h, -.004), (x - w / 2, 1.9 - h, -.004), (x - w * .8, 1.92, -.004), (x + w * .8, 1.92, -.004)], (.34, .33, .25), .9)
@kind
def w_horn(k): k.box((0, 3.28, -.11), (.30, .30, .16), (.72, .72, .69), .6, skip='z+', pics={'z-': 'horn'}, m=rot('X', -14)); k.box((0, 3.30, -.02), (.06, .16, .06), DARK, .6, skip='z+')
@kind
def w_pipes(k):
    """Pipes and cables along the wall over the windows, a length between two of them (3.4 m, they meet end to end)."""
    for y, r, c in ((3.62, .020, (.80, .79, .74)), (3.69, .014, (.80, .79, .74))): k.box((0, y, -r), (3.42, r * 2, r * 2), c, .6, skip='z+ x+ x-')
    pts = [(-1.71 + i * .57, 3.555 - (.035 if i % 2 else 0.), -.012) for i in range(7)]; k.tube(pts, .008, DARK, .6, 0, 3) if not k.lod else [k.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, -.01), (.575, .014, .014), DARK, .6, skip='z+ x+ x- y-', m=rot('Z', math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])))) for a, b in zip(pts, pts[1:])]
    k.box((k.r.uniform(-.5, .5), 3.655, -.035), (.14, .14, .07), (.84, .83, .79), .6, skip='z+')
def plate(k, pic, w=1.42): k.box((0, 1.5, -.016), (w, w * .2857, .024), (.85, .85, .83), .45, .1, skip='z+', pics={'z-': pic}, words=True)
for _n in ('sm', 'wait', 'ladies', 'booking', 'parcel', 'cloak', 'toilet'):
    KINDS['p_' + _n] = (lambda n: lambda k: plate(k, 'p_' + n))(_n)
KINDS['p_rpf'] = lambda k: plate(k, 'p_rpf', 1.7) if False else k.box((0, 1.5, -.016), (1.70, .378, .024), (.85, .85, .83), .45, .1, skip='z+', pics={'z-': 'p_rpf'}, words=True)
def hung(k, pic):
    """Out from the wall on a bracket, to be read along the platform from both sides."""
    k.box((0, 2.92, -.62), (.035, .30, 1.05), ALU, .5, .1, pics={'x+': pic, 'x-': pic}, words=True); k.box((0, 3.10, -.56), (.03, .03, 1.12), DARK, .6)
    k.tube([(0, 3.10, -.95), (0, 3.42, -.02)], .010, DARK, .6, 0, 3)
for _n in ('sm', 'wait', 'parcel', 'cloak', 'toilet', 'enquiry'):
    KINDS['h_' + _n] = (lambda n: lambda k: hung(k, 'p_' + n))(_n)

PALETTE = {   # tint number -> four colours that the part takes by turns (1 the thing's main colour, 2 a second one)
 'bench_steel': {1: [RED, (.12, .26, .50), (.10, .38, .24), (.55, .30, .10)]}, 'bench_orange': {1: [ORANGE, (.66, .24, .18), (.62, .60, .55), (.78, .55, .22)], 2: [(.46, .60, .68), (.80, .76, .62), (.52, .66, .50), (.72, .70, .66)]},
 'stool_red': {1: [RED, (.12, .30, .62), (.80, .80, .76), (.10, .42, .26)]}, 'barrow': {1: [(.25, .33, .30), (.16, .24, .40), (.42, .16, .12), (.32, .32, .33)]}, 'barrow_water': {1: [(.16, .28, .42), (.44, .16, .12), (.18, .36, .24), (.40, .40, .40)]},
 'fish_boxes': {1: [(.08, .24, .55), (.60, .12, .10), (.08, .24, .55), (.10, .40, .24)]}, 'stall_refresh': {1: [(.10, .36, .26), (.62, .14, .10), (.12, .26, .50), (.80, .62, .18)], 2: [TEAL, (.80, .28, .30), (.10, .30, .60), (.12, .42, .20)]},
 'stall_books': {1: [(.12, .22, .40), (.42, .12, .10), (.14, .34, .28), (.40, .32, .20)]}, 'fruit_cart': {1: [(.16, .42, .60), (.60, .20, .14), (.18, .44, .24), (.74, .58, .20)]}, 'tea_boiler': {1: [(.74, .16, .10), (.12, .30, .54), (.14, .40, .26), (.76, .60, .20)]},
 'umbrella_big': {1: [(.86, .40, .12), (.70, .10, .10), (.12, .30, .60), (.12, .44, .24)]}, 'bin_round': {1: [(.80, .28, .30), TEAL, (.12, .30, .60), (.12, .42, .20)]}, 'weigh_machine': {1: [RED, RED, (.12, .26, .52), (.76, .56, .14)]},
 'planter': {1: [(.74, .10, .38), (.86, .82, .80), (.88, .42, .10), (.66, .10, .52)]}, 'hand_pump': {1: [(.10, .40, .60), RED, (.12, .42, .2), (.8, .78, .7)]},
}
for n in ('barrow_sacks', 'barrow_cartons'): PALETTE[n] = PALETTE['barrow']

PALETTE['mail_bags'] = {1: [(.12, .22, .34), (.20, .34, .24), (.36, .10, .08), (.25, .27, .28)]}; PALETTE['linen_bags'] = {1: [(.34, .46, .62), (.30, .48, .38), (.80, .81, .82)]}
PALETTE['clean_cart'] = {1: [(.10, .36, .20), (.10, .20, .44), (.52, .54, .54)]}; PALETTE['crates'] = {1: [(.62, .10, .08), (.74, .52, .08), (.10, .24, .52), (.12, .40, .22)]}
PALETTE['stools_stack'] = {1: [(.62, .12, .10), (.80, .78, .72), (.12, .28, .56), (.12, .40, .24)]}; PALETTE['wheelchair'] = {1: [(.10, .16, .34), (.08, .08, .09)]}

def main():
    args = dict(a.lstrip('-').split('=', 1) for a in sys.argv[sys.argv.index('--') + 1:]) if '--' in sys.argv else {}
    out = ROOT / '.local/stations/kit'; out.mkdir(parents=True, exist_ok=True)
    only = args.get('only', '').split(',') if args.get('only') else list(KINDS)
    only = [n for o in only for n in (KINDS if o == 'walls' else [o]) if o != 'walls' or n[:2] in ('w_', 'p_', 'h_')]
    for name in only:
        rows = []
        for lod in (0, 1):
            k = Kit(name, lod, sum(map(ord, name))); KINDS[name](k)
            v, i = k.finish(ground=name[:2] not in ('w_', 'p_', 'h_') and name not in ('flex_hang', 'tube_light', 'tv_pair', 'nameplate', 'column_gear', 'downpipe'), rays=40 if lod == 0 else 24)
            pal = {str(t): [[round(x, 4) for x in lib.lin(c)] for c in cs] for t, cs in PALETTE.get(name, {}).items()}
            base = {str(t): [round(x, 4) for x in lib.lin(cs[0])] for t, cs in PALETTE.get(name, {}).items()}
            if lod == 0: blocks = k.blocks
            (out / ('%s-%d.json' % (name, lod))).write_text(json.dumps(dict(kind=name, lod=lod, v=[x for r in v for x in r], stride=16, i=i, palette=pal, base=base, blocks=blocks), separators=(',', ':')))
            rows.append('%d tris / %d verts' % (len(i) // 3, len(v)))
        print('KIT %-18s %s' % (name, '   '.join(rows)), flush=True)

main()
