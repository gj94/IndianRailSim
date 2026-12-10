"""Station forecourts (agent `forecourt`, 10 Dec 2026; docs/station-forecourt.md).

What stands on the ground in front of and beside a Kerala station building: a tin
two-wheeler shed with its rows of scooters and motorcycles, tea and snack stalls with
awnings, a push-cart stall, the prepaid auto stand's board on its posts, a laterite
platform round a big tree's trunk, a flat steel parcel hand cart with gunny parcels
and cartons, flex banners tied to bamboo frames, a pay-and-park board, a cement
water tank on legs for the railway quarters.

Original, generic geometry in metres (Godot axes: X width, Y up, front -Z), the kit's
single-surface format (colour per vertex, material category in vertex alpha). Printed
faces (the stall and auto stand boards) are drawn at runtime from
assets/textures/village_signs.png (game/station_forecourt.gd). No brands, no logos, no
real people, no party colours.

Build (BACKGROUND Blender only; take .local/scenery-agents/import.lock first):
  blender --background --factory-startup --python tools/blender/scenery_forecourt.py
Writes assets/models/scenery/forecourt_*.glb, masters in art/scenery/, and merges their
entries into assets/models/scenery/manifest.json.
"""
import math, random, sys, json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from mathutils import Vector, Matrix
import build_scenery
from build_scenery import Geometry, IVORY, CONCRETE, DARK, STEEL, WOOD, RUST
from scenery_landmarks import ellipsoid
from scenery_village import corrugated, sheet

GI=(.50,.52,.50); TIN=(.42,.40,.36); RUSTY_TIN=(.40,.24,.15); LATERITE=(.50,.25,.14)
TYRE=(.035,.035,.035); CHROME=(.62,.63,.62); SEAT=(.05,.045,.04); BAMBOO=(.52,.44,.27)
GUNNY=(.40,.31,.19); CARTON=(.44,.31,.17); RED_OXIDE=(.42,.12,.08); WHITE=(.82,.81,.76)
BIKE_PAINT=[(.08,.10,.12),(.60,.06,.05),(.10,.18,.45),(.70,.70,.68),(.05,.05,.05),(.30,.32,.34),(.55,.42,.08),(.12,.30,.22),(.75,.75,.72)]


def wheel(g,x,y,z,r,width=.09,sides=10):
    g.cylinder((x-width/2,y,z),(x+width/2,y,z),r,'detail',TYRE,sides)
    g.cylinder((x-width/2-.005,y,z),(x+width/2+.005,y,z),r*.45,'metal',CHROME,6)


def two_wheeler(g,p,angle,colour,scooter):
    """A motorcycle or scooter about 1.9 m long, its length along local z, on its side stand
    (leaning a little), at p (ground), turned by angle about Y."""
    with g.at(p,angle):
        lean=Matrix.Rotation(.08,3,'Z')
        def q(v): return tuple(lean @ Vector(v))
        r=.25 if scooter else .31
        for z in [-.66,.66]:
            c=q((0,r,z)); g.cylinder((c[0]-.05,c[1],c[2]),(c[0]+.05,c[1],c[2]),r,'detail',TYRE,10)
        if scooter:
            g.box(q((0,.42,.30)),(.36,.38,.75),'metal',colour,lean)          # rear body
            g.box(q((0,.30,-.20)),(.28,.10,.55),'metal',(.12,.12,.12),lean)  # floor board
            g.box(q((0,.62,-.52)),(.30,.62,.16),'metal',colour,lean)         # leg shield
            g.box(q((0,.66,.30)),(.30,.10,.62),'detail',SEAT,lean)           # seat
            g.beam(q((0,.90,-.58)),q((0,1.05,-.60)),.06,'metal',(.12,.12,.12))
            g.beam(q((-.32,1.06,-.60)),q((.32,1.06,-.60)),.035,'metal',CHROME)
            g.box(q((0,.98,-.66)),(.22,.14,.06),'metal',colour,lean)         # headlamp cowl
        else:
            g.box(q((0,.62,-.12)),(.24,.26,.48),'metal',colour,lean)         # tank
            g.box(q((0,.70,.38)),(.26,.10,.62),'detail',SEAT,lean)           # seat
            g.box(q((0,.42,.08)),(.20,.26,.40),'metal',(.16,.16,.16),lean)   # engine
            g.beam(q((0,.36,.18)),q((.12,.30,.78)),.05,'metal',CHROME)       # silencer
            g.beam(q((0,.31,-.66)),q((0,.92,-.48)),.04,'metal',CHROME)       # fork
            g.beam(q((-.36,.98,-.46)),q((.36,.98,-.46)),.03,'metal',CHROME)  # handlebar
            g.box(q((0,.84,-.58)),(.16,.16,.10),'metal',(.15,.15,.15),lean)  # headlamp
            g.box(q((0,.62,.70)),(.22,.06,.30),'metal',colour,lean)          # mudguard
        # Mirrors.
        for x in [-.26,.26]: g.beam(q((x*.8,1.0,-.52)),q((x,1.18,-.54)),.015,'metal',CHROME)


def forecourt_bike_shed():
    """A two-wheeler parking shed: GI pipe posts, a single-pitch roof of rusty corrugated
    sheet on purlins, a rough concrete floor, and two rows of scooters and motorcycles
    parked nose-in, close together. Length 10 m along x, 4.6 m deep; the open side faces
    -Z."""
    g=Geometry('forecourt_bike_shed'); rng=random.Random(41); w,d=10.0,4.6
    g.box((0,.04,0),(w+.3,.08,d+.3),'masonry',(.40,.39,.36))
    for x in [-w/2+.1,-w/6,w/6,w/2-.1]:
        g.cylinder((x,0,-d/2+.15),(x,2.55,-d/2+.15),.045,'metal',GI,8)
        g.cylinder((x,0,d/2-.15),(x,2.25,d/2-.15),.045,'metal',GI,8)
        g.beam((x,2.58,-d/2+.1),(x,2.27,d/2-.1),.07,'metal',(.30,.30,.28))
    for z,y in [(-d/2+.15,2.62),(0,2.47),(d/2-.15,2.31)]:
        g.beam((-w/2-.1,y,z),(w/2+.1,y,z),.06,'metal',(.30,.30,.28))
    corrugated(g,-w/2-.25,w/2+.25,-d/2-.35,d/2+.25,2.70,2.34,RUSTY_TIN,'metal',.2,.025)
    # A back sheet to 1 m, rusty and dented.
    corrugated(g,-w/2,w/2,d/2-.12,d/2-.12,.15,1.15,(.36,.30,.24),'metal',.2,.02)
    for i in range(11):
        x=-w/2+.6+i*.88+rng.uniform(-.08,.08)
        two_wheeler(g,(x,.08,.6+rng.uniform(-.1,.1)),math.pi+rng.uniform(-.12,.12),rng.choice(BIKE_PAINT),rng.random()<.55)
    for i in range(7):
        x=-w/2+1.0+i*1.25+rng.uniform(-.1,.1)
        if rng.random()<.15: continue
        two_wheeler(g,(x,.08,-1.15+rng.uniform(-.1,.1)),rng.uniform(-.15,.15),rng.choice(BIKE_PAINT),rng.random()<.55)
    # A helmet left on a seat and a parking attendant's chair and table at one end.
    ellipsoid(g,(-.2,1.05,.6),(.14,.12,.16),'detail',(.75,.72,.20),8,4)
    g.box((w/2-.5,.75,-1.6),(.7,.04,.5),'wood',(.36,.25,.14))
    for x in [-.3,.3]:
        for z in [-.2,.2]: g.beam((w/2-.5+x,.08,-1.6+z),(w/2-.5+x,.75,-1.6+z),.04,'wood',(.30,.21,.12))
    red=(.62,.10,.08); c=(w/2-.5,0,-2.15)
    g.box((c[0],.43,c[2]),(.45,.04,.42),'detail',red)
    g.box((c[0],.68,c[2]-.2),(.45,.45,.04),'detail',red,Matrix.Rotation(.15,3,'X'))
    for x in [-.2,.2]:
        for z in [-.18,.18]: g.beam((c[0]+x,0,c[2]+z),(c[0]+x*.9,.43,c[2]+z*.9),.035,'detail',red)
    # Pay-and-park board on the end post (painted: yellow field, black panel).
    g.box((w/2+.05,1.9,-d/2+.15),(.05,.7,1.1),'detail',(.95,.80,.15))
    g.box((w/2+.08,1.9,-d/2+.15),(.02,.18,.9),'detail',(.06,.06,.06))
    g.box((w/2+.08,2.1,-d/2+.15),(.02,.08,.7),'detail',(.06,.06,.06))
    return g


def forecourt_bikes_loose():
    """Five two-wheelers parked in the open in a ragged row (about 4.6 m long along x),
    noses toward -Z."""
    g=Geometry('forecourt_bikes_loose'); rng=random.Random(77)
    for i in range(5):
        two_wheeler(g,(-1.9+i*.95+rng.uniform(-.08,.08),0,rng.uniform(-.15,.15)),math.pi+rng.uniform(-.2,.2),rng.choice(BIKE_PAINT),rng.random()<.5)
    return g


def forecourt_tea_stall():
    """A tea and snack stall facing -Z: a painted plank and tin box on a plinth, an open
    front with a counter of glass jars and a steel tea boiler, banana bunches and snack
    strips hanging under a striped tarpaulin awning on bamboo poles, a bench in front.
    The name board over the opening is drawn at runtime (front face z = -1.02,
    y 2.30-2.78, x -1.15..1.15); the lit back panel too (station_forecourt.gd)."""
    g=Geometry('forecourt_tea_stall'); w,d=2.8,2.0; body=(.62,.52,.20)
    g.box((0,.12,0),(w+.3,.24,d+.3),'masonry',CONCRETE)
    g.box((0,1.30,d/2-.06),(w,2.1,.12),'wood',body)
    for x in [-w/2+.06,w/2-.06]: g.box((x,1.30,0),(.12,2.1,d),'wood',body)
    g.box((0,.62,-d/2+.12),(w,.76,.24),'wood',(.20,.36,.55))
    g.box((0,1.02,-d/2+.05),(w+.1,.06,.55),'wood',(.36,.25,.14))
    g.box((0,2.40,0),(w+.2,.08,d+.1),'metal',TIN)
    g.box((0,2.54,-d/2+.02),(w-.4,.56,.06),'detail',(.10,.10,.10))  # board frame
    # Glass jars and the boiler on the counter.
    for i in range(6): g.cylinder((-1.1+i*.3,1.05,-d/2+.15),(-1.1+i*.3,1.33,-d/2+.15),.09,'glass',(.55,.62,.58),8)
    g.cylinder((.95,1.05,-d/2+.3),(.95,1.55,-d/2+.3),.16,'metal',CHROME,12)
    g.cylinder((.95,1.55,-d/2+.3),(.95,1.62,-d/2+.3),.08,'metal',CHROME,8)
    # Shelves of packets inside.
    rng=random.Random(9)
    for y in [1.45,1.85]:
        g.box((0,y,d/2-.3),(w-.3,.03,.35),'wood',(.36,.25,.14))
        for k in range(9):
            g.box((-1.1+k*.27,y+.12,d/2-.3),(.2,.22,.12),'detail',rng.choice([(.85,.20,.12),(.95,.75,.10),(.15,.45,.75),(.20,.60,.25),(.9,.9,.85)]))
    # Striped tarpaulin awning on bamboo poles, sagging a little.
    stripes=[(.10,.30,.62),(.85,.82,.70)]
    n=8
    for i in range(n):
        x0=-w/2-.2+(w+.4)*i/n; x1=-w/2-.2+(w+.4)*(i+1)/n
        sheet(g,(x0,2.36,-d/2),(x1,2.36,-d/2),(x1,1.98,-d/2-1.5),(x0,1.98,-d/2-1.5),'detail',stripes[i%2])
        sheet(g,(x1,2.36,-d/2),(x0,2.36,-d/2),(x0,1.98,-d/2-1.5),(x1,1.98,-d/2-1.5),'detail',stripes[i%2])
    for x in [-w/2-.15,w/2+.15]: g.beam((x,.24,-d/2-1.45),(x,2.0,-d/2-1.48),.05,'wood',BAMBOO)
    for x in [-.95,-.6,1.2]:
        ellipsoid(g,(x,1.62,-d/2-.35),(.13,.30,.13),'detail',(.62,.62,.16),8,4)
        g.cylinder((x,1.9,-d/2-.35),(x,2.3,-d/2-.35),.012,'detail',(.3,.3,.2),4)
    for k in range(8):
        g.box((-.35+k*.13,1.72,-d/2-.6),(.10,.6,.012),'detail',[(.85,.20,.12),(.95,.75,.10),(.15,.45,.75),(.20,.60,.25)][k%4])
    g.box((0,.46,-d/2-1.9),(2.0,.06,.38),'wood',(.36,.25,.14))
    for x in [-.85,.85]: g.box((x,.22,-d/2-1.9),(.06,.44,.32),'wood',(.30,.21,.12))
    # A blue plastic water drum and a bin beside.
    g.cylinder((w/2+.45,0,.4),(w/2+.45,.85,.4),.28,'detail',(.08,.22,.55),12)
    g.cylinder((-w/2-.4,0,.3),(-w/2-.4,.6,.3),.2,'detail',(.12,.40,.18),10)
    return g


def forecourt_cart_stall():
    """A push-cart snack stall facing -Z: a steel cart on two cycle wheels and a prop, a
    glass case of fried snacks, a kerosene-stove box, a big striped umbrella."""
    g=Geometry('forecourt_cart_stall'); w,d=1.8,1.0
    for x in [-w/2+.1,w/2-.1]:
        g.cylinder((x-.02,.33,.1),(x+.02,.33,.1),.33,'detail',TYRE,12)
        g.cylinder((x-.025,.33,.1),(x+.025,.33,.1),.08,'metal',CHROME,6)
    g.beam((0,.06,-.35),(0,.66,-.35),.06,'metal',GI)
    g.box((0,.78,0),(w,.08,d),'metal',(.55,.56,.55))
    g.box((0,.70,0),(w,.12,d),'wood',(.70,.15,.10))
    g.box((-.3,1.05,.0),(1.1,.46,.7),'glass',(.55,.62,.58))
    g.box((-.3,1.29,.0),(1.12,.03,.72),'metal',CHROME)
    rng=random.Random(3)
    for k in range(10):
        g.box((-.75+k*.1,.92,rng.uniform(-.2,.2)),(.08,.05,.08),'detail',(.72,.42,.10))
    g.box((.55,.95,.1),(.45,.28,.4),'metal',(.25,.25,.25))
    g.cylinder((.55,1.1,.1),(.55,1.2,.1),.16,'metal',(.08,.08,.08),10)
    for x in [-w/2,w/2]: g.beam((x,.78,-d/2),(x*1.25,.9,-d/2-.6),.03,'metal',GI)
    g.cylinder((.0,.78,.35),(.0,2.35,.35),.025,'metal',GI,6)
    cols=[(.85,.15,.10),(.95,.80,.15),(.15,.45,.75),(.95,.95,.92)]
    n=8; r=1.25; top=(0,2.55,.35)
    for i in range(n):
        a0=i*math.tau/n; a1=(i+1)*math.tau/n
        p0=(r*math.cos(a0),2.15,.35+r*math.sin(a0)); p1=(r*math.cos(a1),2.15,.35+r*math.sin(a1))
        g.mesh([top,p1,p0],[(0,1,2)],'detail',cols[i%4])
        g.mesh([top,p0,p1],[(0,1,2)],'detail',cols[i%4])
    return g


def forecourt_auto_stand():
    """The prepaid auto stand: a board frame on two GI posts (its face drawn at runtime:
    front z = -.06, y 2.15-2.75, x -1.2..1.2), a painted kerb line and a bench under a
    small tin roof where the drivers wait."""
    g=Geometry('forecourt_auto_stand')
    for x in [-1.3,1.3]: g.cylinder((x,0,0),(x,2.9,0),.04,'metal',GI,8)
    g.box((0,2.45,.0),(2.6,.7,.06),'metal',(.15,.15,.15))
    # Drivers' shelter behind.
    for x in [-1.0,1.0]:
        for z in [.6,1.9]: g.cylinder((x,0,z),(x,2.25 if z<1 else 2.05,z),.035,'metal',GI,6)
    corrugated(g,-1.2,1.2,.45,2.05,2.3,2.05,(.10,.30,.55),'metal',.2,.02)
    g.box((0,.44,1.6),(1.8,.06,.38),'wood',(.36,.25,.14))
    for x in [-.75,.75]: g.box((x,.2,1.6),(.06,.4,.32),'wood',(.30,.21,.12))
    # Kerb stones painted black and white along the rank.
    for i in range(8):
        g.box((-3.5+i*1.0,.08,-.4),(.98,.16,.2),'masonry',(.85,.84,.80) if i%2==0 else (.08,.08,.08))
    return g


def forecourt_tree_platform():
    """A laterite and cement platform round a big tree's trunk (the tree is placed
    separately): two rings, the lower 0.45 m high and 2.6 m across in radius, the top
    plastered and painted, a red-oxide band, a little shrine stone and lamp, a bench
    sitting place. Centre at the origin."""
    g=Geometry('forecourt_tree_platform'); n=18
    def ring(r0,r1,y0,y1,colour,kind='masonry'):
        for i in range(n):
            a0=i*math.tau/n; a1=(i+1)*math.tau/n
            c0,s0,c1,s1=math.cos(a0),math.sin(a0),math.cos(a1),math.sin(a1)
            g.mesh([(r1*c0,y0,r1*s0),(r1*c1,y0,r1*s1),(r1*c1,y1,r1*s1),(r1*c0,y1,r1*s0)],[(0,3,2,1)],kind,colour)
            g.mesh([(r0*c0,y1,r0*s0),(r1*c0,y1,r1*s0),(r1*c1,y1,r1*s1),(r0*c1,y1,r0*s1)],[(0,3,2,1)],kind,(.62,.60,.55))
    ring(.65,2.6,-.2,.30,LATERITE)
    ring(.65,2.6,.30,.42,RED_OXIDE)
    ring(.65,1.7,.42,.75,WHITE)
    ring(.65,1.7,.75,.82,RED_OXIDE)
    g.box((1.15,.95,.0),(.22,.26,.16),'masonry',(.20,.20,.20))
    g.cylinder((1.15,1.08,.0),(1.15,1.16,.0),.08,'metal',(.70,.55,.18),8)
    for k in range(4):
        a=k*1.7+.4
        g.box((2.1*math.cos(a),.48,2.1*math.sin(a)),(.2,.08,.2),'detail',(.55,.40,.20))
    return g


def forecourt_parcels():
    """By the parcel office: a flat steel hand cart on four small wheels with its handle,
    loaded with gunny-wrapped parcels and cartons tied with string, more parcels and a
    crate stacked on the ground beside it. Length along x (about 3.6 m together)."""
    g=Geometry('forecourt_parcels'); rng=random.Random(12)
    g.box((0,.52,0),(2.0,.06,1.0),'metal',(.35,.36,.34))
    for x in [-1.0,1.0]: g.beam((x,.55,-.5),(x,.55,.5),.05,'metal',(.30,.30,.28))
    for x in [-.75,.75]:
        for z in [-.42,.42]: g.cylinder((x,.2,z-.04),(x,.2,z+.04),.2,'detail',TYRE,10)
    g.beam((1.0,.55,0),(1.55,1.1,0),.05,'metal',(.30,.30,.28))
    g.beam((1.55,1.1,-.35),(1.55,1.1,.35),.04,'metal',(.30,.30,.28))
    for i in range(7):
        x=-.75+(i%4)*.5+rng.uniform(-.05,.05); z=-.25 if i<4 else .25; y=.55+(.2 if i<4 else .45)
        if i>=4: x+=.25
        col=rng.choice([GUNNY,(.46,.40,.28),CARTON,(.60,.58,.52)])
        g.box((x,y+.02,z),(.46,.4 if i<4 else .45,.48),'detail',col)
    for i in range(6):
        x=-1.9+(i%3)*.55; y=.2+(i//3)*.4
        g.box((x+rng.uniform(-.04,.04),y,-.1),(.5,.4,.6),'detail',rng.choice([GUNNY,CARTON,(.46,.40,.28)]))
    g.box((-1.7,.25,.75),(.8,.5,.5),'wood',(.42,.30,.16))
    # A sack truck leaning on the stack.
    g.beam((-2.35,.05,-.1),(-2.55,1.25,-.1),.04,'metal',(.20,.35,.60))
    return g


def forecourt_banner():
    """A flex banner (3.6 x 1.5 m) tied to a bamboo frame on two legs, a little slack,
    printed in plain colour blocks (a felicitation or a festival notice: no text, no
    faces). Faces -Z."""
    g=Geometry('forecourt_banner')
    for x in [-1.9,1.9]: g.beam((x,0,0),(x*1.02,3.1,0),.07,'wood',BAMBOO)
    g.beam((-2.0,2.95,0),(2.0,2.95,0),.06,'wood',BAMBOO)
    g.beam((-2.0,1.35,0),(2.0,1.35,0),.06,'wood',BAMBOO)
    blocks=[((0,2.62,-.04),(3.6,.5,.02),(.72,.08,.07)),((0,2.06,-.04),(3.6,.62,.02),(.96,.94,.88)),((0,1.58,-.04),(3.6,.34,.02),(.10,.25,.60)),
            ((-1.2,2.06,-.055),(.9,.55,.01),(.95,.75,.12)),((.5,2.15,-.055),(2.0,.12,.01),(.10,.10,.10)),((.5,1.95,-.055),(1.6,.10,.01),(.10,.10,.10)),
            ((0,2.66,-.055),(2.6,.16,.01),(.98,.92,.60))]
    for p,s,c in blocks:
        g.box(p,s,'detail',c)
        back=(p[0],p[1],-p[2]*.2); g.box(back,(s[0],s[1],.01),'detail',(.55,.55,.55))
    return g


def forecourt_water_tank():
    """A railway quarters' water tank: a cylindrical cement tank on four legs with braces
    and a ladder, about 9 m to its top, stained grey-black."""
    g=Geometry('forecourt_water_tank'); h=6.2
    for x in [-1.4,1.4]:
        for z in [-1.4,1.4]:
            g.box((x,h/2,z),(.32,h,.32),'masonry',(.55,.54,.50))
    for y in [2.0,4.1]:
        for (a,b) in [((-1.4,-1.4),(1.4,-1.4)),((1.4,-1.4),(1.4,1.4)),((1.4,1.4),(-1.4,1.4)),((-1.4,1.4),(-1.4,-1.4))]:
            g.beam((a[0],y,a[1]),(b[0],y,b[1]),.22,'masonry',(.55,.54,.50))
    g.cylinder((0,h,0),(0,h+2.6,0),2.3,'masonry',(.46,.45,.42),18)
    g.cylinder((0,h+2.6,0),(0,h+2.9,0),2.35,'masonry',(.40,.39,.36),18,end_radius=.4)
    for k in range(14): g.beam((-1.6,k*.6,-1.6),(-1.4,k*.6,-1.6),.04,'metal',RUST)
    g.beam((-1.75,0,-1.6),(-1.75,8.5,-1.6),.04,'metal',RUST)
    g.cylinder((1.0,0,1.0),(1.0,h,1.0),.06,'metal',(.12,.12,.12),6)
    return g


FACTORIES=[forecourt_bike_shed,forecourt_bikes_loose,forecourt_tea_stall,forecourt_cart_stall,forecourt_auto_stand,
	forecourt_tree_platform,forecourt_parcels,forecourt_banner,forecourt_water_tank]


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
