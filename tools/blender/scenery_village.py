"""Kerala village and roadside life seen from the train (agent `village`, 9 Dec 2026).

Original, generic geometry authored in metres (Godot axes: X width, Y up, front -Z),
in the kit's single-surface architecture format (colour per vertex, material category
in vertex alpha). Backyard vignettes (washing lines, wash stones, firewood, husk heaps,
tanks on stands, lean-to sheds, tarpaulin heaps, laterite and sand for a building job,
a half-built concrete house) and roadside pieces (an advertising hoarding, a
kurishupalli, a wayside shrine, a petty shop, a bus waiting shed, a lottery umbrella, a
panchayat tap and a pole transformer). Printed faces (hoarding, shop and shed boards)
are drawn at runtime from assets/textures/village_signs.png (game/village_signs.gd).
No brands, no logos, no party colours.

Build (BACKGROUND Blender only, one build at a time across agents: take the lock):
  blender --background --factory-startup --python tools/blender/scenery_village.py
It writes assets/models/scenery/village_*.glb, the masters in art/scenery/ and merges
their entries into assets/models/scenery/manifest.json. build_scenery.py also builds them.
"""
import math, random, sys, json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from mathutils import Vector, Matrix
import build_scenery
from build_scenery import Geometry, IVORY, CONCRETE, DARK, STEEL, WOOD, RUST
from scenery_landmarks import ellipsoid

LATERITE=(.50,.25,.14); LATERITE_CUT=(.58,.31,.18); GRANITE=(.34,.33,.31)
GI=(.50,.52,.50); BAMBOO=(.52,.44,.27); ASBESTOS=(.56,.56,.52); TIN=(.42,.40,.36)
BLUE_TARP=(.08,.22,.55); WET=(.27,.27,.25); SAND=(.66,.56,.40); METAL_CHIPS=(.42,.42,.40)
REBAR=(.24,.14,.09)


def face(g,pts,out,kind,colour):
    """A flat polygon, wound to face `out` (Godot axes)."""
    p=[Vector(v) for v in pts]
    n=(p[1]-p[0]).cross(p[2]-p[0])
    if n.dot(Vector(out))<0: p=list(reversed(p))
    g.mesh([tuple(v) for v in p],[tuple(range(len(p)))],kind,colour)


def sheet(g,a,b,c,d,kind,colour):
    """A two-sided thin sheet (cloth, tarp, board): one face each way."""
    n=(Vector(b)-Vector(a)).cross(Vector(d)-Vector(a))
    face(g,[a,b,c,d],n,kind,colour); face(g,[a,b,c,d],-n,kind,colour)


def sag(x,x0,x1,y0,y1,dip):
    t=(x-x0)/(x1-x0)
    return y0+(y1-y0)*t-dip*4*t*(1-t)


def garment(g,x,y,width,drop,colour,z=0.0,style='plain',trim=None,lean=0.0,rng=None):
    """One piece folded over the line at (x, y). A plain piece hangs in three strips with
    a ripple, a slightly uneven hem and a little lean in the breeze; shirts hang by the
    shoulders with their sleeves down. Colours are washed out a little, as cotton in sun."""
    rng=rng or random.Random(int(x*100)+int(drop*1000))
    colour=tuple(v*.82+.04 for v in colour)
    lean=lean+rng.uniform(-.08,.08)
    if style=='shirt':
        tilt=Matrix.Rotation(rng.uniform(-.06,.06),3,'Z')@Matrix.Rotation(lean,3,'X')
        g.box((x,y-.36,z),(width,.70,.035),'detail',colour,tilt)
        for s in [-1,1]:
            g.box((x+s*(width/2+.06),y-.30,z+.01),(.20,.42,.03),'detail',colour,Matrix.Rotation(s*.18,3,'Z')@tilt)
        g.box((x,y-.03,z),(.16,.06,.05),'detail',tuple(v*.8 for v in colour))
        return
    # Folded over the wire: three strips each side, the hem a few centimetres uneven.
    for k in range(3):
        sw=width/3; sx=x-width/2+sw*(k+.5)
        d=drop*rng.uniform(.93,1.05)
        for side in [-1,1]:
            zz=z+side*(.018+.012*((k+ (1 if side>0 else 0))%2))
            rot=Matrix.Rotation(lean+side*.03,3,'X')
            g.box((sx,y-d/2,zz),(sw+.004,d,.012),'detail',colour,rot)
            if trim is not None:
                g.box((sx,y-d+.06,zz),(sw+.006,.09,.016),'detail',tuple(v*.82+.04 for v in trim),rot)
    g.cylinder((x-width/2,y,z),(x+width/2,y,z),.022,'detail',colour,5)


def mud_patch(g,cx,cz,rx,rz,seed,colour=(.16,.12,.085),wet=(.10,.085,.07)):
    """Bare trodden earth, dark where the water runs off: two irregular discs on the ground."""
    rng=random.Random(seed)
    for (scale,c,y) in [(1.0,colour,.012),(.55,wet,.02)]:
        pts=[]
        for i in range(14):
            a=i*math.tau/14; r=rng.uniform(.75,1.1)*scale
            pts.append((cx+math.cos(a)*rx*r,y,cz+math.sin(a)*rz*r))
        face(g,pts,(0,1,0),'detail',c)


def clothes_line(g,x0,x1,y,dip,pieces,z=0.0):
    """Posts are the caller's; the wire and what hangs on it."""
    steps=10
    for i in range(steps):
        xa=x0+(x1-x0)*i/steps; xb=x0+(x1-x0)*(i+1)/steps
        g.beam((xa,sag(xa,x0,x1,y,y,dip),z),(xb,sag(xb,x0,x1,y,y,dip),z),.012,'metal',(.20,.20,.19))
    rng=random.Random(int(x0*10+x1*100+y*1000))
    for x,w,drop,colour,style,trim in pieces:
        garment(g,x,sag(x,x0,x1,y,y,dip)-.01,w,drop,colour,z+rng.uniform(-.02,.02),style,trim,rng=rng)


def bucket(g,p,colour,r=.17,h=.30):
    g.cylinder(p,(p[0],p[1]+h,p[2]),r*.82,'detail',colour,10,r)
    g.cylinder((p[0],p[1]+h-.02,p[2]),(p[0],p[1]+h+.01,p[2]),r+.012,'detail',colour,10)


def pot(g,p,colour,r=.16):
    """A round-bellied water pot (kudam)."""
    ellipsoid(g,(p[0],p[1]+r,p[2]),(r,r*.95,r),'metal' if colour==GI else 'detail',colour,10,5)
    g.cylinder((p[0],p[1]+r*1.75,p[2]),(p[0],p[1]+r*2.2,p[2]),r*.42,'detail',colour,8,r*.55)


def log(g,a,b,r,colour=(.36,.24,.14)):
    g.cylinder(a,b,r,'wood',colour,5)


def corrugated(g,x0,x1,z0,z1,y0,y1,colour,kind='metal',pitch=.17,amp=.025):
    """A corrugated sheet from (x0,y0,z0) to (x1,y1,z1): ridges along z (the fall)."""
    n=max(2,int((x1-x0)/pitch))
    for i in range(n):
        xa=x0+(x1-x0)*i/n; xb=x0+(x1-x0)*(i+1)/n; xm=(xa+xb)/2
        up=amp if i%2==0 else -amp
        for (p,q) in [((xa,0),(xm,up)),((xm,up),(xb,0))]:
            a=(p[0],y0+p[1],z0); b=(q[0],y0+q[1],z0); c=(q[0],y1+q[1],z1); d=(p[0],y1+p[1],z1)
            sheet(g,a,b,c,d,kind,colour)


# --- backyard vignettes ------------------------------------------------------------

def village_yard_wash():
    """Washing line between a weathered wooden pole and a rusty GI pipe with a T, the
    granite washing stone on its laterite base in a patch of wet, trodden mud, a standpipe
    tap, bucket, mug and pots."""
    g=Geometry('village_yard_wash'); rng=random.Random(11)
    POLE=(.19,.13,.08)
    g.cylinder((-2.75,0,0),(-2.72,1.1,.02),.042,'wood',POLE,6)
    g.cylinder((-2.72,1.1,.02),(-2.7,2.12,0),.036,'wood',POLE,6)
    g.cylinder((2.75,0,0),(2.76,2.1,0),.024,'metal',RUST,6)
    g.beam((2.6,2.06,0),(2.92,2.06,0),.024,'metal',RUST)
    clothes_line(g,-2.7,2.75,2.04,.24,[
        (-2.15,.60,1.05,(.80,.79,.74),'plain',(.80,.58,.16)),     # mundu, kasavu border
        (-1.40,.62,.0,(.17,.33,.62),'shirt',None),
        (-.55,.95,1.20,(.55,.07,.16),'plain',(.85,.66,.18)),     # sari, folded
        (.35,.48,.62,(.88,.74,.22),'plain',None),                # thorthu towel
        (.95,.42,.0,(.86,.86,.82),'shirt',None),
        (1.62,.70,1.30,(.16,.46,.36),'plain',(.10,.28,.22)),     # nightie
        (2.28,.34,.40,(.86,.40,.52),'plain',None)])
    # Trodden mud round the washing stone (no slab: the ground itself, wet near the stone).
    mud_patch(g,0,1.3,1.3,.95,71)
    g.box((-.35,.30,1.55),(.95,.52,.55),'masonry',LATERITE)
    g.box((-.35,.62,1.50),(1.0,.14,.62),'detail',GRANITE,Matrix.Rotation(-.22,3,'X'))
    g.cylinder((.55,0,1.75),(.55,.85,1.75),.022,'metal',GI,6)
    g.beam((.55,.82,1.75),(.55,.82,1.58),.025,'metal',(.62,.50,.22))
    bucket(g,(.55,.08,1.25),(.10,.33,.65))
    bucket(g,(.15,.08,.85),(.70,.14,.10),.08,.11)
    pot(g,(-.95,.08,.95),GI,.17)
    pot(g,(.82,.08,.88),(.60,.15,.11),.15)
    # The run-off channel scratched in the mud.
    g.box((1.15,.022,1.25),(.9,.01,.14),'detail',(.09,.08,.07))
    return g


def village_yard_line():
    """A longer washing line from a wooden pole to a rusty pipe, held up in the middle by a
    forked stick, sheets and a lungi drying."""
    g=Geometry('village_yard_line')
    g.cylinder((-3.3,0,0),(-3.27,2.22,.02),.04,'wood',(.19,.13,.08),6)
    g.cylinder((3.3,0,0),(3.31,2.2,0),.024,'metal',RUST,6)
    g.beam((3.15,2.16,0),(3.45,2.16,0),.024,'metal',RUST)
    mud_patch(g,-3.3,0,.4,.35,73,(.20,.16,.11),(.17,.13,.09))
    g.cylinder((.1,0,.45),(.1,1.86,0),.022,'wood',(.30,.24,.15),5)   # prop
    clothes_line(g,-3.27,3.3,2.15,.30,[
        (-2.65,1.05,1.15,(.84,.84,.80),'plain',None),           # bedsheet
        (-1.60,.90,1.10,(.20,.30,.52),'plain',(.75,.20,.18)),  # lungi, checked border
        (-.70,.60,.0,(.80,.52,.18),'shirt',None),
        (.05,.55,.0,(.60,.62,.66),'shirt',None),
        (.85,.90,1.35,(.10,.45,.55),'plain',(.90,.80,.30)),
        (1.75,.75,.95,(.70,.18,.30),'plain',None),
        (2.60,.52,.52,(.95,.95,.90),'plain',(.20,.30,.65))])
    return g


def village_yard_fuel():
    """Split firewood stacked against a tin sheet on two posts, dry coconut fronds,
    a heap of husks and shells drying for the hearth."""
    g=Geometry('village_yard_fuel'); rng=random.Random(23)
    # Lean-to cover: two posts and a rusty tin sheet.
    for x in [-1.25,1.25]: g.cylinder((x,0,.55),(x,1.55,.55),.045,'wood',(.30,.22,.14),6)
    corrugated(g,-1.45,1.45,.75,-.45,1.62,1.25,RUST)
    for row in range(4):
        for i in range(9):
            x=-1.05+i*.26+rng.uniform(-.03,.03); y=.08+row*.15
            log(g,(x,y,-.05+rng.uniform(-.05,.05)),(x+rng.uniform(-.04,.04),y,.62+rng.uniform(-.06,.06)),.075,(rng.uniform(.30,.44),rng.uniform(.20,.28),.13))
    # Dry fronds (ola) leaning on the post.
    for i in range(5):
        a=(1.45+i*.07,0,.9-i*.05); b=(1.0+i*.05,2.2-i*.1,1.0)
        g.beam(a,b,.06,'wood',(.47,.38,.22))
        for k in range(6):
            t=.2+k*.13; p=Vector(a).lerp(Vector(b),t)
            sheet(g,tuple(p),tuple(p+Vector((.45,-.18,.05))),tuple(p+Vector((.45,-.12,.08))),tuple(p+Vector((0,.06,.03))),'wood',(.55,.45,.27))
    # Husk heap and shells.
    ellipsoid(g,(-.2,0,-1.1),(.85,.32,.6),'wood',(.40,.27,.15),10,4)
    for i in range(26):
        a=rng.uniform(0,math.tau); r=rng.uniform(0,.8)
        p=Vector((-.2+math.cos(a)*r,.1+(.8-r)*.32,-1.1+math.sin(a)*r*.7))
        d=Vector((rng.uniform(-1,1),rng.uniform(-.2,.3),rng.uniform(-1,1))).normalized()
        g.cylinder(tuple(p),tuple(p+d*.24),.085,'wood',(rng.uniform(.42,.55),rng.uniform(.28,.36),.17),5,.035)
    for i in range(6):
        p=(1.0+rng.uniform(-.3,.3),.05,-1.0+rng.uniform(-.3,.3))
        ellipsoid(g,p,(.07,.05,.07),'wood',(.26,.16,.09),6,3)
    return g


def village_yard_tank():
    """A black 1000 l tank on a brick and concrete stand with its pipe and tap, a
    tarpaulin pulled over a heap beside it, weighted with stones and a tyre."""
    g=Geometry('village_yard_tank')
    for x in [-.55,.55]:
        for z in [-.55,.55]: g.box((x,.85,z),(.30,1.7,.30),'masonry',(.62,.55,.47))
    g.box((0,1.76,0),(1.5,.14,1.5),'masonry',CONCRETE)
    build_scenery.tank(g,(0,1.83,0),.58,1.15)
    g.cylinder((.62,.2,.2),(.62,1.9,.2),.03,'detail',(.85,.85,.82),6)
    g.beam((.62,.75,.2),(.62,.75,-.05),.03,'metal',(.62,.50,.22))
    mud_patch(g,.62,-.1,.45,.4,79)
    # Tarpaulin heap: a draped pyramid over firewood or a stored bike.
    x0,x1,z0,z1=1.1,2.7,-.75,.65; top=1.05
    pts=[(x0,.02,z0),(x1,.02,z0),(x1,.02,z1),(x0,.02,z1)]
    ridge=[(x0+.35,top,(z0+z1)/2),(x1-.3,top*.92,(z0+z1)/2)]
    face(g,[pts[0],pts[1],ridge[1],ridge[0]],(0,.5,-1),'detail',BLUE_TARP)
    face(g,[pts[2],pts[3],ridge[0],ridge[1]],(0,.5,1),'detail',BLUE_TARP)
    face(g,[pts[1],pts[2],ridge[1]],(1,.5,0),'detail',(.07,.20,.50))
    face(g,[pts[3],pts[0],ridge[0]],(-1,.5,0),'detail',(.07,.20,.50))
    for p in [(x0+.1,.08,z0+.05),(x1-.1,.08,z0+.05),(x1-.1,.08,z1-.05),(x0+.1,.08,z1-.05)]:
        ellipsoid(g,p,(.14,.09,.12),'masonry',LATERITE,7,3)
    ring=[]
    g.cylinder((1.9,top*.9,-.05),(1.9,top*.9+.14,-.05),.32,'detail',(.08,.08,.08),10)
    return g


def village_shed():
    """A lean-to shed of asbestos sheets on wooden posts, a laterite back wall, sacks,
    an old tyre, a ladder, a bicycle's worth of clutter and a plastic chair."""
    g=Geometry('village_shed'); w,d=3.4,2.3
    g.box((0,.06,0),(w+.2,.12,d+.2),'masonry',CONCRETE)
    g.box((0,.75,d/2-.1),(w,1.3,.22),'masonry',LATERITE)
    for x in [-w/2+.1,w/2-.1]:
        g.box((x,1.1,d/2-.1),(.12,2.2,.12),'wood',(.30,.21,.12))
        g.box((x,1.0,-d/2+.1),(.12,2.0,.12),'wood',(.30,.21,.12))
    g.beam((-w/2,2.08,-d/2+.1),(w/2,2.08,-d/2+.1),.1,'wood',(.30,.21,.12))
    g.beam((-w/2,2.3,d/2-.1),(w/2,2.3,d/2-.1),.1,'wood',(.30,.21,.12))
    corrugated(g,-w/2-.2,w/2+.2,d/2+.15,-d/2-.35,2.38,2.08,ASBESTOS,'masonry',.2,.03)
    for i,(x,z) in enumerate([(-1.1,.6),(-.75,.62),(-.92,.25)]):
        g.box((x,.38 if i<2 else .55,z),(.42,.55,.32),'detail',(.78,.74,.62))
    g.cylinder((.7,.12,.7),(.7,.30,.7),.32,'detail',(.06,.06,.06),12)
    g.cylinder((.7,.30,.7),(.7,.31,.7),.2,'detail',(.12,.12,.12),12)
    for x in [1.25,1.6]: g.beam((x,.05,.9),(x-.1,2.1,1.0),.04,'wood',BAMBOO)
    for k in range(6): g.beam((1.24-k*.017,.35+k*.3,.92),(1.59-k*.017,.35+k*.3,.92),.03,'wood',BAMBOO)
    # A red plastic chair in front.
    c=(-.2,0,-1.0); red=(.62,.10,.08)
    g.box((c[0],.43,c[2]),(.45,.04,.42),'detail',red)
    g.box((c[0],.68,c[2]+.2),(.45,.45,.04),'detail',red,Matrix.Rotation(-.15,3,'X'))
    for x in [-.2,.2]:
        for z in [-.18,.18]: g.beam((c[0]+x,0,c[2]+z),(c[0]+x*.9,.43,c[2]+z*.9),.035,'detail',red)
    return g


def village_materials():
    """Material for a house extension: laterite blocks stacked in fives, a sand heap,
    a heap of metal (broken stone) and steel rods on blocks."""
    g=Geometry('village_materials'); rng=random.Random(31)
    for sx,sz,rows in [(-1.4,0,6),(-.4,.1,5)]:
        for r in range(rows):
            for i in range(2):
                for j in range(3):
                    if r==rows-1 and (i+j)%3==0: continue
                    g.box((sx+i*.41+rng.uniform(-.01,.01),.1+r*.2,sz+j*.21),(.39,.19,.2),'masonry',(rng.uniform(.48,.58),rng.uniform(.23,.30),.15))
    ellipsoid(g,(1.2,0,.2),(1.1,.55,.9),'masonry',SAND,12,5)
    ellipsoid(g,(1.0,0,-1.3),(.7,.35,.6),'masonry',METAL_CHIPS,10,4)
    for k in range(8):
        g.cylinder((-1.8,.32,-1.2+k*.025),(1.8,.32,-1.2+k*.025),.008,'metal',REBAR,4)
    for x in [-1.4,0,1.4]: g.box((x,.15,-1.1),(.2,.3,.3),'masonry',(.55,.27,.15))
    return g


def village_halfbuilt():
    """A two-storey house going up: plinth, columns with starter bars, the first-floor
    slab on eucalyptus props, laterite walls part-way, bars bristling from the slab."""
    g=Geometry('village_halfbuilt'); rng=random.Random(41); w,d=8.4,7.2
    g.box((0,.3,0),(w+.3,.6,d+.3),'masonry',(.47,.40,.33))
    cols=[(x,z) for x in [-w/2,0,w/2] for z in [-d/2,0,d/2]]
    for x,z in cols:
        g.box((x,.6+1.55,z),(.3,3.1,.3),'masonry',(.60,.60,.56))
        for dx in [-.08,.08]:
            for dz in [-.08,.08]:
                g.cylinder((x+dx,3.8,z+dz),(x+dx*1.4,4.7+rng.uniform(-.1,.1),z+dz*1.4),.009,'metal',REBAR,4)
    g.box((0,3.82,0),(w+.6,.18,d+.6),'masonry',(.62,.62,.58))
    # Walls: laterite to sill and lintel heights in places, openings left.
    for side,length,axis,height in [(-1,w,'x',2.2),(1,w,'x',1.2),(-1,d,'z',2.8),(1,d,'z',.8)]:
        n=int(length/.4)
        for i in range(n):
            t=-length/2+.2+i*.4
            if axis=='x' and side<0 and -1.4<t<-.4: continue      # door
            if axis=='x' and side<0 and 1.6<t<2.8 and False: continue
            rows=int(height/.2)
            for r in range(rows):
                if axis=='x' and side<0 and 1.4<t<2.6 and .9<r*.2<2.1: continue  # window
                p=(t,.7+r*.2,side*d/2) if axis=='x' else (side*w/2,.7+r*.2,t)
                size=(.39,.19,.2) if axis=='x' else (.2,.19,.39)
                if rng.random()<.04: continue
                g.box(p,size,'masonry',(rng.uniform(.48,.58),rng.uniform(.23,.31),.15))
    # Props under the slab and the bars of the next floor.
    for i in range(14):
        x=-w/2+.6+(i%7)*1.2; z=-1.8 if i<7 else 1.8
        g.cylinder((x,.6,z),(x+.03,3.72,z),.045,'wood',(.52,.44,.33),5)
    for i in range(12):
        x=-w/2+.4+i*.7
        g.cylinder((x,3.91,-d/2-.1),(x,4.05,-d/2+.6),.008,'metal',REBAR,4)
    # A bamboo ladder to the slab and a stack of blocks in front.
    for x in [2.4,2.8]: g.beam((x,.6,-d/2-1.5),(x,3.95,-d/2-.1),.05,'wood',BAMBOO)
    for k in range(9): g.beam((2.4,.9+k*.35,-d/2-1.5+k*.15),(2.8,.9+k*.35,-d/2-1.5+k*.15),.03,'wood',BAMBOO)
    return g


# --- roadside ------------------------------------------------------------------------

def village_hoarding():
    """A 6.6 x 2.5 m roadside hoarding on two steel stanchions with a rear truss, a
    catwalk and two lamp arms. Its printed face is drawn at runtime (z = -0.17)."""
    g=Geometry('village_hoarding'); grey=(.42,.44,.42); W,H,B=6.6,2.5,2.6
    for x in [-1.9,1.9]:
        g.box((x,.25,.3),(.6,.5,.9),'masonry',CONCRETE)
        g.box((x,(B+H)/2+.2,.25),(.22,B+H,.22),'metal',grey)
        g.beam((x,.5,1.25),(x,B+1.2,.3),.12,'metal',grey)
        g.box((x,.4,1.25),(.4,.3,.4),'masonry',CONCRETE)
    g.box((0,B+H/2,-.08),(W,H,.12),'metal',(.16,.17,.17))           # face backing
    g.box((0,B+H/2,.05),(W+.1,H+.1,.06),'metal',(.40,.38,.34))       # rusty back sheet
    for y in [B+.1,B+H/2,B+H-.1]: g.beam((-W/2,y,.12),(W/2,y,.12),.08,'metal',grey)
    for x in [-W/2,-1.0,1.0,W/2]: g.beam((x,B,.12),(x,B+H,.12),.07,'metal',grey)
    for i in range(6):
        x=-W/2+i*W/6; g.beam((x,B,.14),(x+W/6,B+H,.14),.04,'metal',grey)
    # Frame round the face and the catwalk below it.
    for y in [B-.03,B+H+.03]: g.box((0,y,-.12),(W+.12,.08,.1),'metal',grey)
    for x in [-W/2-.03,W/2+.03]: g.box((x,B+H/2,-.12),(.08,H+.12,.1),'metal',grey)
    g.box((0,B-.2,-.35),(W,.05,.6),'metal',(.30,.31,.30))
    g.beam((-W/2,B+.55,-.62),(W/2,B+.55,-.62),.035,'metal',grey)
    for x in [-2.0,2.0]:
        g.beam((x,B+H+.02,-.1),(x,B+H+.45,-.9),.05,'metal',grey)
        g.box((x,B+H+.42,-.95),(.38,.1,.22),'metal',(.20,.21,.21))
    return g


def village_kurishupalli():
    """A roadside cross chapel: a small whitewashed room with a glazed, arched front
    behind a grille, a stepped pediment with a cross, a candle stand before it."""
    g=Geometry('village_kurishupalli'); white=(.82,.82,.78); blue=(.30,.48,.66)
    w,d,h=2.4,2.2,2.5
    g.box((0,.2,0),(w+.6,.4,d+.9),'masonry',CONCRETE)
    g.box((0,.4+h/2,.15),(w,h,d-.3),'masonry',white)
    # Front: pilasters, glazed arch, grille and the pediment.
    z=-d/2-.0
    g.box((0,.4+h/2,z+.12),(w,h,.24),'masonry',white)
    g.box((0,.4+.95,z-.005),(1.2,1.7,.02),'glass',(.10,.14,.17))
    ellipsoid(g,(0,.4+1.8,z-.005),(.6,.35,.01),'glass',(.10,.14,.17),10,4)
    for i in range(7): g.box((-.54+i*.18,.4+1.0,z-.04),(.025,1.85,.025),'metal',(.15,.15,.15))
    for y in [.6,1.4,2.0]: g.box((0,.4+y,z-.04),(1.15,.03,.03),'metal',(.15,.15,.15))
    for x in [-w/2+.12,w/2-.12]: g.box((x,.4+h/2,z-.05),(.24,h,.12),'masonry',blue)
    g.box((0,.4+h+.12,z+.05),(w+.3,.24,.4),'masonry',blue)
    g.box((0,.4+h+.62,z+.1),(1.6,.8,.24),'masonry',white)
    g.box((0,.4+h+1.17,z+.1),(.8,.35,.24),'masonry',white)
    g.box((0,.4+h+1.7,z+.1),(.12,.8,.12),'masonry',white)
    g.box((0,.4+h+1.85,z+.1),(.5,.1,.12),'masonry',white)
    # Low roof behind and candle stand.
    g.box((0,.4+h+.05,.25),(w+.2,.12,d-.1),'masonry',(.55,.55,.52))
    g.box((0,.85,-d/2-.75),(.7,.06,.4),'metal',(.12,.12,.12))
    g.cylinder((0,.4,-d/2-.75),(0,.85,-d/2-.75),.03,'metal',(.12,.12,.12),6)
    for i in range(5): g.cylinder((-.25+i*.12,.88,-d/2-.75),(-.25+i*.12,.98+.02*(i%2),-d/2-.75),.012,'detail',(.92,.90,.80),5)
    return g


def village_shrine():
    """A wayside Hindu shrine: a laterite platform, a small cream sanctum with a red
    door frame under an orange, ribbed dome on a cream drum (as the lane shrines seen
    from the coast line), a brass lamp, a stone lamp-post and an offering box."""
    g=Geometry('village_shrine')
    g.box((0,.3,0),(2.2,.6,2.2),'masonry',LATERITE)
    g.box((0,.62,0),(2.3,.06,2.3),'masonry',(.58,.55,.50))
    g.box((0,.65+.6,.2),(1.0,1.2,1.0),'masonry',(.86,.80,.62))
    g.box((0,.65+.5,-.31),(.45,.75,.02),'detail',(.06,.05,.04))
    for x in [-.33,.33]: g.box((x,.65+.62,-.33),(.1,1.0,.06),'masonry',(.62,.18,.10))
    g.box((0,1.88,.2),(1.4,.1,1.4),'masonry',(.86,.80,.62))
    g.cylinder((0,1.93,.2),(0,2.15,.2),.62,'masonry',(.88,.82,.62),12)
    ellipsoid(g,(0,2.15,.2),(.66,.55,.66),'masonry',(.86,.42,.14),12,6)
    for i in range(8):
        a=i*math.tau/8
        g.beam((math.cos(a)*.62,2.15,.2+math.sin(a)*.62),(math.cos(a)*.1,2.68,.2+math.sin(a)*.1),.05,'masonry',(.92,.80,.50))
    g.cylinder((0,2.66,.2),(0,2.98,.2),.05,'metal',(.62,.46,.18),6)
    g.cylinder((0,.65,-.75),(0,.95,-.75),.05,'metal',(.66,.50,.20),6,.03)
    g.cylinder((0,.95,-.75),(0,.99,-.75),.12,'metal',(.66,.50,.20),8)
    g.cylinder((.85,.65,-.75),(.85,2.0,-.75),.09,'masonry',GRANITE,8,.06)
    for y in [1.2,1.6,2.0]: g.cylinder((.85,y,-.75),(.85,y+.05,-.75),.2,'masonry',GRANITE,8)
    g.box((-.8,.9,-.8),(.32,.5,.3),'metal',(.55,.10,.08))
    return g


def village_petty_shop():
    """A petti kada: a painted wooden kiosk with its top flap propped up as an awning,
    sweet jars, hanging banana bunches and snack strips, a bench before it. The name
    board over the flap is drawn at runtime (front face z = -1.06, y 2.35-2.85)."""
    g=Geometry('village_petty_shop'); rng=random.Random(5); body=(.18,.42,.50); w,d=2.6,1.9
    g.box((0,.15,0),(w+.2,.3,d+.2),'masonry',CONCRETE)
    g.box((0,1.15,.2),(w,1.7,d-.4),'wood',body)
    g.box((0,.65,-d/2+.1),(w,.7,.2),'wood',body)
    g.box((0,1.03,-d/2+.05),(w+.1,.06,.5),'wood',(.36,.25,.14))
    g.box((0,1.6,-d/2+.25),(w-.2,1.0,.02),'detail',(.08,.07,.06))
    g.box((0,2.1,.1),(w+.4,.06,d+.3),'metal',TIN)
    corrugated(g,-w/2-.2,w/2+.2,-d/2,-d/2-1.05,2.08,1.95,(.62,.14,.10))
    for x in [-w/2-.05,w/2+.05]: g.beam((x,1.0,-d/2-1.0),(x,1.95,-d/2-1.03),.04,'wood',(.30,.21,.12))
    g.box((0,2.6,-d/2+.05),(w+.1,.55,.06),'detail',(.10,.10,.10))      # board frame
    for i in range(5): g.cylinder((-.9+i*.3,1.06,-d/2+.1),(-.9+i*.3,1.32,-d/2+.1),.08,'detail',(.62,.66,.60),8)
    for x in [-1.05,1.0]:
        ellipsoid(g,(x,1.55,-d/2-.35),(.13,.32,.13),'detail',(.55,.62,.18),8,4)
        g.cylinder((x,1.86,-d/2-.35),(x,2.05,-d/2-.35),.012,'detail',(.3,.3,.2),4)
    for k in range(10):
        x=-.65+k*.14; c=[(.85,.20,.12),(.95,.75,.10),(.15,.45,.75),(.20,.60,.25)][k%4]
        g.box((x,1.55,-d/2-.6),(.11,.75,.012),'detail',c)
    g.box((0,.42,-d/2-1.6),(1.8,.06,.35),'wood',(.36,.25,.14))
    for x in [-.75,.75]: g.box((x,.2,-d/2-1.6),(.06,.4,.3),'wood',(.30,.21,.12))
    return g


def village_bus_shed():
    """A panchayat bus waiting shed: painted concrete posts and half back wall, a
    sloping slab roof with a fascia board (its words drawn at runtime: front face
    z = -1.31, y 2.62-3.02), a bench."""
    g=Geometry('village_bus_shed'); paint=(.80,.78,.62); trim=(.35,.55,.60); w,d=4.2,2.0
    g.box((0,.1,0),(w+.4,.2,d+.4),'masonry',CONCRETE)
    g.box((0,1.05,d/2-.1),(w,1.9,.2),'masonry',paint)
    for x in [-w/2+.12,w/2-.12]:
        for z in [-d/2+.15,d/2-.1]: g.box((x,1.4,z),(.22,2.6 if z<0 else 2.4,.22),'masonry',trim)
    g.box((0,2.75,-.05),(w+.5,.16,d+.6),'masonry',(.68,.67,.62),Matrix.Rotation(.08,3,'X'))
    g.box((0,2.82,-d/2-.3),(w+.5,.42,.06),'masonry',trim)
    g.box((0,.48,d/2-.45),(w-.5,.08,.45),'masonry',(.55,.55,.52))
    for x in [-1.4,0,1.4]: g.box((x,.27,d/2-.45),(.15,.4,.35),'masonry',(.55,.55,.52))
    for x in [-w/2+.3,w/2-.3]: g.box((x,1.35,d/2-.2),(.5,.6,.02),'detail',(.85,.30,.15) if x<0 else (.15,.40,.70))
    return g


def village_lottery():
    """A lottery seller's pitch: a big striped umbrella, a folding stand of ticket
    strips and a plastic chair."""
    g=Geometry('village_lottery')
    g.cylinder((0,0,0),(0,2.3,0),.025,'metal',GI,6)
    cols=[(.80,.12,.10),(.90,.86,.78),(.95,.70,.10),(.12,.32,.65)]
    n=8; r=1.3
    for i in range(n):
        a0=i*math.tau/n; a1=(i+1)*math.tau/n
        p0=(math.cos(a0)*r,1.95,math.sin(a0)*r); p1=(math.cos(a1)*r,1.95,math.sin(a1)*r)
        face(g,[(0,2.35,0),p1,p0],(0,1,0),'detail',cols[i%4])
        face(g,[(0,2.33,0),p0,p1],(0,-1,0),'detail',cols[i%4])
    g.box((0,.9,-.55),(1.1,.75,.04),'wood',(.35,.25,.15),Matrix.Rotation(-.25,3,'X'))
    for k in range(5):
        for j in range(7):
            c=[(.95,.55,.70),(.95,.90,.40),(.55,.85,.60),(.60,.75,.95)][(k+j)%4]
            g.box((-.45+j*.15,.65+k*.13,-.62+k*.03),(.12,.1,.01),'detail',c,Matrix.Rotation(-.25,3,'X'))
    for x in [-.5,.5]: g.beam((x,0,-.75),(x,.75,-.5),.025,'metal',GI)
    red=(.15,.30,.60)
    g.box((.3,.43,.45),(.45,.04,.42),'detail',red)
    g.box((.3,.68,.65),(.45,.45,.04),'detail',red)
    for x in [.1,.5]:
        for z in [.27,.63]: g.beam((x,0,z),(x,.43,z),.035,'detail',red)
    return g


def village_public_tap():
    """A panchayat street tap: a concrete post and apron with a brass tap and the
    pots and buckets lined up for water."""
    g=Geometry('village_public_tap')
    mud_patch(g,0,0,.95,.8,83)
    g.box((0,.03,.35),(.5,.06,.5),'masonry',CONCRETE)
    g.box((0,.5,.35),(.22,.9,.22),'masonry',(.70,.70,.66))
    g.beam((0,.82,.25),(0,.82,.05),.03,'metal',(.66,.50,.20))
    pot(g,(0,.1,-.05),GI,.16)
    pot(g,(.7,.0,-.3),(.12,.40,.62),.17)
    pot(g,(1.1,.0,-.25),(.75,.20,.12),.17)
    bucket(g,(1.45,0,-.2),(.85,.70,.10),.15,.27)
    return g


def village_transformer():
    """A distribution transformer on two concrete poles: platform, finned tank,
    bushings, an AB switch and drop-out fuses, and the low fence round the foot."""
    g=Geometry('village_transformer'); grey=(.52,.52,.48); conc=(.66,.66,.62)
    for x in [-1.25,1.25]: g.box((x,4.5,0),(.24,9.0,.18),'masonry',conc)
    for y in [3.2,3.35]: g.beam((-1.5,y,0),(1.5,y,0),.1,'metal',STEEL)
    g.box((0,3.42,0),(2.4,.06,1.0),'metal',STEEL)
    g.box((0,4.1,0),(1.1,1.3,.8),'metal',grey)
    for x in [-.5,.5]:
        for k in range(5): g.box((x*1.15,4.0,-.3+k*.15),(.12,1.0,.03),'metal',grey)
    for x in [-.35,0,.35]:
        g.cylinder((x,4.75,-.1),(x,5.15,-.1),.06,'detail',(.55,.35,.22),6)
        g.cylinder((x,5.15,-.1),(x*2.2,7.6,0),.008,'metal',(.12,.12,.12),4)
    for y in [7.6,8.6]: g.beam((-1.6,y,0),(1.6,y,0),.09,'metal',STEEL)
    for x in [-1.0,0,1.0]:
        g.cylinder((x,8.65,0),(x,8.85,0),.05,'detail',(.72,.70,.66),6)
        g.cylinder((x*.8,6.6,-.15),(x*.8,7.0,-.15),.04,'detail',(.72,.70,.66),6)
    for x in [-1.6,1.6]:
        for z in [-1.0,1.0]: g.cylinder((x,0,z),(x,1.5,z),.03,'metal',STEEL,5)
    for z in [-1.0,1.0]:
        for y in [.4,1.0,1.45]: g.beam((-1.6,y,z),(1.6,y,z),.015,'metal',STEEL)
    for x in [-1.6,1.6]:
        for y in [.4,1.0,1.45]: g.beam((x,y,-1.0),(x,y,1.0),.015,'metal',STEEL)
    g.box((0,2.3,-.12),(.45,.35,.02),'detail',(.85,.80,.20))
    return g


# Faded, dirty colours: plastic and paper after a few weeks in sun and rain.
LITTER=[(.50,.49,.45),(.42,.41,.38),(.36,.40,.44),(.50,.42,.42),(.42,.36,.26),(.10,.10,.10),(.46,.44,.32),(.30,.34,.30),(.55,.53,.48)]

def _flat_bits(g,rng,cx,cz,rx,rz,n,y0,height=0.0):
    """Flat scraps strewn over an ellipse: torn sheets, flattened packets and carry bags,
    paper, a few bottles lying on their side; most of them dull, a rare brighter fleck."""
    for i in range(n):
        u=rng.random()
        x=cx+(rng.random()*2-1)*rx; z=cz+(rng.random()*2-1)*rz*(1-.5*abs(x-cx)/rx)
        r=((x-cx)/rx)**2+((z-cz)/rz)**2
        if r>1: continue
        y=y0+height*(1-r)+rng.uniform(0,.015)
        c=rng.choice(LITTER)
        if rng.random()<.06: c=rng.choice([(.62,.22,.18),(.20,.36,.60),(.62,.55,.20)])
        rot=Matrix.Rotation(rng.uniform(0,3.14),3,'Y')@Matrix.Rotation(rng.uniform(-.25,.25),3,'X')
        if u<.78:
            g.box((x,y+.008,z),(rng.uniform(.10,.32),.012,rng.uniform(.07,.22)),'detail',c,rot)
        elif u<.92:
            ellipsoid(g,(x,y+.025,z),(rng.uniform(.08,.13),.035,rng.uniform(.07,.11)),'detail',c,5,2)
        else:
            a=rng.uniform(0,math.tau)
            g.cylinder((x,y+.03,z),(x+math.cos(a)*.22,y+.03,z+math.sin(a)*.22),.03,'detail',rng.choice([(.52,.58,.54),(.30,.40,.28)]),5)


def village_dump():
    """A backyard dump at the railway's edge: many small flat pieces lying on the ground itself,
    dry leaves, plastic, paper, rags and a few split husks half sunk in, thicker in the middle
    (under 25 cm) and thinning out over the bare ground, with grass standing in its rim.
    Only three small dark lumps of swept leaves lie under the thick of it, apart from each other.
    (One skin out to a common rim, smooth or faceted, was a disc from a coach window.)"""
    g=Geometry('village_dump'); rng=random.Random(53)
    tops=[(-.55,.10,.40,.17),(.30,-.14,.34,.13),(.92,.18,.24,.08)]
    def height(x,z): return max(0.0,max(t*(1-((x-a)**2+(z-b)**2)/(r*r)) for a,b,r,t in tops))
    for cx,cz,r,top in tops:
        segments,rings=13,4; vertices=[]; lobes=[rng.uniform(.72,1.12) for _ in range(segments)]
        for j in range(rings+1):
            t=j/rings
            for i in range(segments):
                a=i*math.tau/segments+(j%2)*.24; q=r*t*lobes[i]*(rng.uniform(.88,1.12) if j else 0)
                vertices.append((cx+math.cos(a)*q,top*(1-t*t)+(rng.uniform(-.02,.02) if 0<j<rings else 0)-(.04 if j==rings else 0),cz+math.sin(a)*q))
        for j in range(rings):
            for i in range(segments):
                p=j*segments+i; q=j*segments+(i+1)%segments; u=p+segments; v=q+segments
                for tri in [(p,q,v),(p,v,u)]:
                    if j==0 and tri==(p,q,v): continue # (the middle ring is one point)
                    f=rng.uniform(.5,1.4); g.mesh([vertices[k] for k in tri],[(0,1,2)],'detail',[k*f for k in (.095,.066,.042)])
    def strewn(spread):
        """A place on the dump: thick in the middle, a ragged rim."""
        a=rng.uniform(0,math.tau); q=min(abs(rng.gauss(0,.5)),1.5)*spread*(1+.25*math.sin(3*a+.6)+.18*math.sin(5*a+2.1))
        return max(-2.35,min(2.35,math.cos(a)*q*1.55)),max(-.95,min(.95,math.sin(a)*q*.72))
    def piece(x,z,l,w,c,tilt,curl,lift):
        turn=Matrix.Rotation(rng.uniform(0,math.tau),3,'Y')@Matrix.Rotation(rng.uniform(-tilt,tilt),3,'X')
        at=Vector((x,height(x,z)+lift,z))
        face(g,[at+turn@Vector(v) for v in [(-l,curl,0),(0,0,w),(l,curl,0),(0,0,-w)]],(0,1,0),'detail',c)
    # Dry leaves: brown and grey-brown, a few still yellow, curled, lying every way.
    for i in range(820):
        x,z=strewn(1.0 if i%4 else 1.6); l=rng.uniform(.035,.095); f=rng.uniform(.4,1.45)
        c=(.24,.165,.060) if rng.random()<.07 else ((.120,.100,.075) if rng.random()<.35 else (.145,.088,.045))
        piece(x,z,l,l*rng.uniform(.3,.6),tuple(v*f for v in c),.5,.012,rng.uniform(.012,.05))
    # Plastic, paper and rags: small, crumpled (two pieces each way), dirtied; a few blown off.
    for i in range(70):
        x,z=strewn(.9 if i%4 else 1.7); l=rng.uniform(.03,.085); c=tuple(v*rng.uniform(.32,.62) for v in rng.choice(LITTER))
        for _ in range(2): piece(x+rng.uniform(-.03,.03),z+rng.uniform(-.03,.03),l*rng.uniform(.7,1.1),l*rng.uniform(.5,.9),c,.7,.02,rng.uniform(.02,.055))
    for i in range(4):
        x,z=strewn(.9); f=rng.uniform(.6,1.0)
        ellipsoid(g,(x,height(x,z)-.005,z),(.085,.04,.055),'detail',(.115*f,.084*f,.055*f),6,2)
    # Grass comes up through the rim, where nobody has swept.
    for i in range(34):
        a=rng.uniform(0,math.tau); q=rng.uniform(.72,1.12); x=math.cos(a)*q*1.75; z=math.sin(a)*q*.80
        for _ in range(9):
            d=rng.uniform(0,math.tau); h=rng.uniform(.10,.26); lean=rng.uniform(.03,.13); f=rng.uniform(.6,1.25)
            foot=Vector((x+rng.uniform(-.06,.06),-.01,z+rng.uniform(-.06,.06))); side=Vector((-math.sin(d),0,math.cos(d)))*.007
            tip=foot+Vector((math.cos(d)*lean,h,math.sin(d)*lean)); c=(.115*f,.150*f,.045*f) if rng.random()<.7 else (.25*f,.20*f,.09*f)
            for blade in [[foot-side,foot+side,tip],[foot+side,foot-side,tip]]: g.mesh(blade,[(0,1,2)],'detail',c)
    bucket(g,(1.45,-.06,.50),(.10,.14,.17),.14,.20)
    return g


def village_litter():
    """Litter strewn thin along the verge, about 7 x 1.6 m, flat in the grass."""
    g=Geometry('village_litter'); rng=random.Random(59)
    _flat_bits(g,rng,0,0,3.5,.8,52,0.0)
    return g


FACTORIES=[village_dump,village_litter,village_yard_wash,village_yard_line,village_yard_fuel,village_yard_tank,village_shed,
	village_materials,village_halfbuilt,village_hoarding,village_kurishupalli,village_shrine,
	village_petty_shop,village_bus_shed,village_lottery,village_public_tap,village_transformer]


def main():
    only=None
    if '--' in sys.argv:
        for arg in sys.argv[sys.argv.index('--')+1:]:
            if arg.startswith('--only='): only=set(arg[7:].split(','))
    for factory in FACTORIES:
        if only is None or factory.__name__ in only: build_scenery.save(factory())
    path=build_scenery.OUT/'manifest.json'
    prior=json.loads(path.read_text()) if path.exists() else {}
    prior.update(build_scenery.MANIFEST)
    path.write_text(json.dumps(prior,indent=2)+'\n')


if __name__=='__main__': main()
