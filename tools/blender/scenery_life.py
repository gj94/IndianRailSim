"""Lineside life and places of worship for the geographic Kerala corridor.

Original, generic designs authored in metres (front faces -Z): a Kerala-style
temple, a coastal church and a mosque sized to typical mapped footprints, plus
zebu cattle, goats, egrets and villagers in mundu. Not replicas of any real
site. Run through build_scenery.py in a BACKGROUND Blender:
  blender --background --factory-startup --python tools/blender/build_scenery.py -- --only=kerala_church,...
"""
import math
from mathutils import Vector
from build_scenery import Geometry, IVORY, CONCRETE, WOOD, DARK
from scenery_landmarks import ellipsoid
from scenery_kerala import hip_roof
from scenery_people import oval_limb, person, cloth

WHITE=(.80,.80,.75); CREAM=(.74,.68,.52); GRANITE=(.40,.39,.36); GLASS=(.10,.14,.17)
TILE=(.47,.22,.12); COPPER=(.22,.40,.34); BRASS=(.60,.44,.16); LATERITE=(.52,.29,.18)
MOSQUE_GREEN=(.15,.38,.27)


def quad(g,a,b,c,d,kind,colour,both=False):
    g.mesh([a,b,c,d],[(0,1,2,3)]+([(3,2,1,0)] if both else []),kind,colour)


def gable_roof(g,w,z0,z1,eave,rise,colour=TILE,over=.45):
    """Pitched roof running along Z; underside closed so eaves never vanish."""
    x=w/2+over; r=eave+rise
    quad(g,(-x,eave,z0),(-x,eave,z1),(0,r,z1),(0,r,z0),'roof',colour)
    quad(g,(x,eave,z1),(x,eave,z0),(0,r,z0),(0,r,z1),'roof',colour)
    quad(g,(0,r-.12,z0),(0,r-.12,z1),(-x,eave-.12,z1),(-x,eave-.12,z0),'wood',(.16,.09,.05))
    quad(g,(0,r-.12,z1),(0,r-.12,z0),(x,eave-.12,z0),(x,eave-.12,z1),'wood',(.16,.09,.05))
    g.beam((0,r+.05,z0),(0,r+.05,z1),.16,'roof',tuple(v*.8 for v in colour))
    for z in [z0,z1]: g.beam((-x,eave,z),(0,r,z),.12,'wood',(.16,.09,.05),.24); g.beam((x,eave,z),(0,r,z),.12,'wood',(.16,.09,.05),.24)


def gable_end(g,w,z,eave,rise,colour,facing):
    """Triangular wall closing a gable; facing +1 (+Z) or -1 (-Z)."""
    a=(-w/2,eave,z); b=(w/2,eave,z); c=(0,eave+rise,z)
    g.mesh([a,b,c] if facing>0 else [b,a,c],[(0,1,2)],'masonry',colour)


def kerala_church():
    """White coastal church: nave with tiled gable roof and a tall stepped facade."""
    g=Geometry('kerala_church'); L=22.0; W=10.0
    g.box((0,.3,0),(W+.8,.6,L+.6),'masonry',CONCRETE)
    g.box((0,3.6,.6),(W,6.0,L-1.2),'masonry',WHITE)
    gable_roof(g,W,-10.2,L/2+.2,6.6,3.4)
    gable_end(g,W,L/2-.01,6.6,3.4,WHITE,1)
    for side in [-1,1]:
        for i in range(6):
            z=-7.2+i*3.2
            g.box((side*(W/2+.02),3.0,z),(.06,2.4,.95),'glass',GLASS)
            ellipsoid(g,(side*(W/2+.02),4.2,z),(.03,.47,.47),'glass',GLASS,10,5)
            g.box((side*(W/2+.12),3.6,z+1.6),(.25,6.0,.36),'masonry',CREAM)
        g.box((side*(W/2+.1),6.45,.6),(.22,.3,L-1.2),'masonry',CREAM)
    # Facade: tall front with stepped pediment, pilasters, door, rose window, cross.
    zf=-L/2+.3
    g.box((0,6.3,zf),(W+1.2,11.4,.7),'masonry',WHITE)
    g.box((0,12.6,zf),(7.0,1.2,.7),'masonry',WHITE)
    g.box((0,13.7,zf),(3.6,1.0,.7),'masonry',WHITE)
    for y,w in [(4.5,W+1.5),(8.6,W+1.5),(12.05,W+1.5),(13.25,7.3),(14.25,3.9)]:
        g.box((0,y,zf-.08),(w,.28,.86),'masonry',CREAM)
    for x in [-5.3,-2.1,2.1,5.3]:
        g.box((x,6.3,zf-.45),(.55,11.4,.3),'masonry',CREAM)
    g.box((0,1.95,zf-.37),(1.9,2.9,.06),'wood',(.20,.11,.05))
    ellipsoid(g,(0,3.4,zf-.37),(.95,.55,.03),'wood',(.20,.11,.05),12,6)
    g.cylinder((0,9.9,zf-.36),(0,9.9,zf-.40),1.0,'glass',GLASS,20)
    g.cylinder((0,9.9,zf-.33),(0,9.9,zf-.37),1.22,'masonry',CREAM,20)
    for x in [-3.7,3.7]:
        for y in [2.4,6.4]:
            g.box((x,y,zf-.37),(.85,2.1,.06),'glass',GLASS)
            ellipsoid(g,(x,y+1.05,zf-.37),(.43,.32,.03),'glass',GLASS,10,5)
    g.box((0,15.4,zf),(.22,2.2,.22),'masonry',WHITE)
    g.box((0,15.9,zf),(1.2,.22,.22),'masonry',WHITE)
    for step in range(3):
        g.box((0,.08+step*.1,zf-1.0-step*.35),(4.0,.16+step*.2,.4),'masonry',CONCRETE)
    return g


def kerala_mosque():
    """White mosque: flat-roofed prayer hall, green dome and two front minarets."""
    g=Geometry('kerala_mosque'); L=16.0; W=12.0
    g.box((0,.25,0),(W+.6,.5,L+.6),'masonry',CONCRETE)
    g.box((0,3.0,.4),(W-.4,5.0,L-1.6),'masonry',WHITE)
    g.box((0,5.55,.4),(W,.25,L-1.2),'masonry',MOSQUE_GREEN)
    for x,z,sx,sz in [(0,-L/2+1.0,W,.25),(0,L/2-.2,W,.25),(-W/2+.1,.4,.25,L-1.2),(W/2-.1,.4,.25,L-1.2)]:
        g.box((x,6.05,z),(sx,.75,sz),'masonry',WHITE)
    zf=-L/2+.8
    for x in [-3.2,0,3.2]:
        g.box((x,2.0,zf-.02),(1.7,3.0,.06),'detail',DARK)
        ellipsoid(g,(x,3.5,zf-.02),(.86,.75,.04),'detail',DARK,12,6)
        g.box((x,.25+3.0+.95,zf-.06),(2.1,.22,.08),'masonry',MOSQUE_GREEN)
        for s in [-1,1]: g.box((x+s*1.0,2.4,zf-.06),(.18,3.9,.10),'masonry',MOSQUE_GREEN)
    for side in [-1,1]:
        for z in [-3.5,0.5,4.5]:
            g.box((side*(W/2-.18),2.6,z),(.06,1.8,1.0),'glass',GLASS)
            ellipsoid(g,(side*(W/2-.18),3.5,z),(.04,.5,.5),'masonry',MOSQUE_GREEN,10,5)
    g.cylinder((0,5.6,1.0),(0,6.9,1.0),2.6,'masonry',WHITE,24)
    ellipsoid(g,(0,6.9,1.0),(2.75,2.6,2.75),'roof',MOSQUE_GREEN,24,12)
    g.cylinder((0,9.4,1.0),(0,10.3,1.0),.06,'metal',BRASS,8)
    ellipsoid(g,(0,9.75,1.0),(.16,.16,.16),'metal',BRASS,10,6)
    for i in range(7):
        a=-1.2+i*.4
        g.box((math.sin(a)*.28,10.6+math.cos(a)*.28,1.0),(.08,.08,.05),'metal',BRASS)
    for x in [-W/2+.9,W/2-.9]:
        z=-L/2+.9
        g.cylinder((x,.5,z),(x,15.0,z),.62,'masonry',WHITE,8,.5)
        for y in [5.0,9.4,13.2]:
            g.cylinder((x,y,z),(x,y+.3,z),.95,'masonry',WHITE,12)
            g.cylinder((x,y+.3,z),(x,y+1.0,z),.92,'masonry',MOSQUE_GREEN,12)
            g.cylinder((x,y+.3,z),(x,y+.95,z),.55,'detail',DARK,8)
        g.cylinder((x,15.0,z),(x,15.6,z),.55,'masonry',WHITE,10)
        ellipsoid(g,(x,15.6,z),(.6,.7,.6),'roof',MOSQUE_GREEN,12,6)
        g.cylinder((x,16.2,z),(x,17.0,z),.04,'metal',BRASS,6)
    return g


def kerala_temple():
    """Kerala temple compound: laterite wall, gatehouse, flagstaff, mandapam and sanctum."""
    g=Geometry('kerala_temple'); L=20.0; W=14.0
    for x,z,sx,sz in [(0,L/2-.25,W,.5),(-W/2+.25,0,.5,L),(W/2-.25,0,.5,L),(-4.4,-L/2+.25,5.2,.5),(4.4,-L/2+.25,5.2,.5)]:
        g.box((x,.8,z),(sx,1.6,sz),'masonry',LATERITE)
        g.box((x,1.7,z),(sx+.2,.2,sz+.2),'roof',TILE)
    g.box((0,.06,0),(W-1,.12,L-1),'masonry',(.47,.40,.30))
    # Gatehouse (gopuram, Kerala style): two pillared tiers under tiled hip roofs.
    zg=-L/2+.9
    for x in [-1.6,1.6]:
        for z in [zg-.9,zg+.9]:
            g.box((x,1.6,z),(.35,3.2,.35),'masonry',WHITE)
    with g.at((0,0,zg)):
        hip_roof(g,4.6,3.4,3.2,1.0)
        g.box((0,4.3,0),(2.6,.7,2.0),'wood',(.25,.13,.06))
        hip_roof(g,3.2,2.4,4.6,.9)
    # Flagstaff (dhwajasthambam) and lamp tower (deepasthambam).
    zs=-3.8
    g.box((0,.45,zs),(1.3,.9,1.3),'masonry',GRANITE)
    g.box((0,1.1,zs),(.9,.4,.9),'masonry',GRANITE)
    g.cylinder((0,1.3,zs),(0,11.0,zs),.17,'metal',BRASS,12,.10)
    for y in [3.0,5.0,7.0,9.0]: g.cylinder((0,y,zs),(0,y+.12,zs),.24,'metal',BRASS,12)
    for i in range(3): g.box((0,10.3-i*.25,zs),(.9-i*.2,.08,.18),'metal',BRASS)
    xl=3.4
    g.cylinder((xl,0,zs-.5),(xl,.5,zs-.5),.55,'masonry',GRANITE,12)
    g.cylinder((xl,.5,zs-.5),(xl,3.6,zs-.5),.16,'metal',BRASS,10,.10)
    for i in range(6):
        y=.9+i*.5; r=.62-i*.08
        g.cylinder((xl,y,zs-.5),(xl,y+.08,zs-.5),r,'metal',BRASS,14)
    # Namaskara mandapam: square pillared pavilion with a pyramidal tiled roof.
    zm=0.4
    g.box((0,.35,zm),(4.6,.5,4.6),'masonry',GRANITE)
    for x in [-1.9,1.9]:
        for z in [zm-1.9,zm+1.9]:
            g.box((x,1.8,z),(.32,2.6,.32),'wood',(.27,.14,.06))
    with g.at((0,0,zm)):
        hip_roof(g,5.4,5.4,3.1,1.7)
    # Sreekovil: granite plinth, laterite walls and a two-tier copper roof.
    zs2=5.6
    g.box((0,.45,zs2),(6.4,.9,6.4),'masonry',GRANITE)
    for y in [.2,.55,.85]: g.box((0,y,zs2),(6.6,.1,6.6),'masonry',(.35,.34,.32))
    g.box((0,2.6,zs2),(5.4,3.4,5.4),'masonry',LATERITE)
    for x in [-1.8,0,1.8]:
        g.box((x,2.5,zs2-2.72),(.32,3.2,.08),'masonry',CREAM)
    g.box((0,2.1,zs2-2.73),(1.3,2.2,.06),'wood',(.30,.16,.06))
    with g.at((0,0,zs2)):
        hip_roof(g,7.6,7.6,4.3,1.3,COPPER)
        g.box((0,5.9,0),(4.0,.9,4.0),'wood',(.24,.12,.06))
        hip_roof(g,5.6,5.6,6.3,1.9,COPPER)
        g.cylinder((0,8.1,0),(0,8.5,0),.22,'metal',BRASS,10)
        ellipsoid(g,(0,8.75,0),(.28,.35,.28),'metal',BRASS,10,6)
        g.cylinder((0,9.05,0),(0,9.55,0),.06,'metal',BRASS,6,.01)
    return g


def kerala_shrine():
    """Small Kerala shrine: sanctum with a two-tier roof, front porch and brass lamp."""
    g=Geometry('kerala_shrine')
    g.box((0,.12,0),(6.6,.24,9.0),'masonry',(.47,.40,.30))
    zs=1.4
    g.box((0,.4,zs),(5.2,.8,5.2),'masonry',GRANITE)
    for y in [.18,.5,.78]: g.box((0,y,zs),(5.35,.09,5.35),'masonry',(.35,.34,.32))
    g.box((0,2.2,zs),(4.2,2.9,4.2),'masonry',LATERITE)
    g.box((0,1.85,zs-2.12),(1.1,2.0,.06),'wood',(.30,.16,.06))
    for x in [-1.4,1.4]: g.box((x,2.1,zs-2.12),(.26,2.6,.07),'masonry',CREAM)
    with g.at((0,0,zs)):
        hip_roof(g,6.0,6.0,3.6,1.1,COPPER)
        g.box((0,4.9,0),(3.0,.7,3.0),'wood',(.24,.12,.06))
        hip_roof(g,4.2,4.2,5.2,1.5,COPPER)
        g.cylinder((0,6.7,0),(0,7.0,0),.17,'metal',BRASS,10)
        ellipsoid(g,(0,7.2,0),(.22,.28,.22),'metal',BRASS,10,6)
    zp=-2.3
    g.box((0,.35,zp),(3.4,.4,2.6),'masonry',GRANITE)
    for x in [-1.4,1.4]:
        for z in [zp-1.0,zp+1.0]: g.box((x,1.6,z),(.24,2.2,.24),'wood',(.27,.14,.06))
    with g.at((0,0,zp)): hip_roof(g,4.0,3.2,2.7,1.0)
    g.cylinder((2.4,0,-3.9),(2.4,.3,-3.9),.35,'masonry',GRANITE,10)
    g.cylinder((2.4,.3,-3.9),(2.4,2.0,-3.9),.09,'metal',BRASS,8,.06)
    for i in range(4): g.cylinder((2.4,.6+i*.38,-3.9),(2.4,.65+i*.38,-3.9),.36-i*.06,'metal',BRASS,12)
    return g


# ---- Animals -------------------------------------------------------------

def loft(g,sections,colour,sides=18,kind='detail'):
    """Smooth body along Z from (z, centre_y, half_width, half_height[, belly]) rings."""
    vertices=[]
    for z,cy,rx,ry,*rest in sections:
        belly=rest[0] if rest else 1.0
        for i in range(sides):
            a=i*math.tau/sides; s=math.sin(a)
            vertices.append((math.cos(a)*rx,cy+s*ry*(belly if s<0 else 1.0),z))
    n=len(sections); faces=[tuple(reversed(range(sides))),tuple(range((n-1)*sides,n*sides))]
    for r in range(n-1):
        for i in range(sides):
            a=r*sides+i; b=r*sides+(i+1)%sides
            faces.append((a,b,b+sides,a+sides))
    g.mesh(vertices,faces,kind,colour,True)

def cow(name,body,grazing=False,dark=(.10,.09,.08)):
    g=Geometry(name)
    loft(g,[(-.80,1.00,.08,.10),(-.74,1.00,.22,.30),(-.58,1.02,.31,.38,1.1),(-.30,1.03,.36,.40,1.15),
        (0,1.0,.39,.38,1.25),(.30,1.02,.38,.37,1.15),(.56,1.07,.33,.34,1.05),(.76,1.09,.24,.27),(.86,1.08,.10,.12)],body,20)
    ellipsoid(g,(0,1.33,-.44),(.15,.17,.22),'detail',tuple(v*.92 for v in body),12,7)
    if grazing: neck=(0,.48,-1.02); muzzle=(0,.12,-1.18)
    else: neck=(0,1.0,-.96); muzzle=(0,.80,-1.38)
    oval_limb(g,(0,1.10,-.58),neck,.22,.15,'detail',body,14)
    ellipsoid(g,(0,.80 if not grazing else .70,-.78),(.06,.24,.2),'detail',body,10,6)
    oval_limb(g,neck,muzzle,.14,.10,'detail',body,12)
    ellipsoid(g,muzzle,(.10,.09,.09),'detail',dark,10,6)
    d=(Vector(muzzle)-Vector(neck)).normalized()
    top=Vector(neck)+d*.06+Vector((0,.09,0))
    for s in [-1,1]:
        g.cylinder(top+Vector((s*.08,0,0)),top+Vector((s*.15,.16,.02)),.03,'detail',(.30,.27,.22),6,.012)
        ellipsoid(g,tuple(top+Vector((s*.17,-.05,.06))),(.09,.04,.06),'detail',body,8,4)
        for z,r,thigh in [(-.48,.10,.95),(.52,.13,1.0)]:
            hip=(s*.21,thigh,z); knee=(s*.20,.46,z+(.02 if z<0 else .06)); hoof=(s*.20,.07,z+.03)
            oval_limb(g,hip,knee,r,r*.55,'detail',body,10)
            oval_limb(g,knee,hoof,r*.5,r*.42,'detail',body,8)
            ellipsoid(g,(s*.20,.05,z+.05),(.055,.05,.07),'detail',dark,8,4)
    g.cylinder((0,1.20,.86),(0,.55,.98),.025,'detail',body,6,.018)
    ellipsoid(g,(0,.48,.99),(.05,.1,.05),'detail',dark,8,4)
    return g
def cow_white(): return cow('cow_white',(.68,.66,.60))
def cow_brown_grazing(): return cow('cow_brown_grazing',(.20,.105,.05),True)
def cow_grey_grazing(): return cow('cow_grey_grazing',(.42,.41,.39),True)

def goat(name,body,grazing=False,patch=None):
    g=Geometry(name)
    loft(g,[(-.40,.58,.05,.06),(-.34,.58,.12,.15),(-.15,.57,.17,.19,1.15),(.10,.56,.18,.18,1.2),(.32,.58,.15,.15),(.42,.60,.06,.07)],body,14)
    if patch: ellipsoid(g,(.02,.58,.18),(.175,.15,.18),'detail',patch,10,6)
    neck=(0,.30,-.48) if grazing else (0,.72,-.48)
    head=(0,.10,-.58) if grazing else (0,.70,-.70)
    oval_limb(g,(0,.62,-.28),neck,.09,.07,'detail',body,10)
    oval_limb(g,neck,head,.07,.045,'detail',body,10)
    ellipsoid(g,head,(.045,.04,.05),'detail',(.10,.09,.08),8,4)
    for s in [-1,1]:
        g.cylinder(Vector(neck)+Vector((s*.04,.06,0)),Vector(neck)+Vector((s*.07,.15,.10)),.018,'detail',(.25,.22,.18),5,.005)
        ellipsoid(g,tuple(Vector(neck)+Vector((s*.10,0,.02))),(.08,.025,.04),'detail',body,8,4)
        for z in [-.26,.30]:
            oval_limb(g,(s*.09,.50,z),(s*.09,.02,z),.05,.025,'detail',body,8)
    g.cylinder((0,.70,.42),(0,.78,.50),.025,'detail',body,5,.01)
    return g

def goat_black(): return goat('goat_black',(.05,.045,.04),True)
def goat_brown(): return goat('goat_brown',(.19,.10,.05),False,(.70,.68,.62))

def egret(name,foraging=False):
    g=Geometry(name); white=(.86,.86,.82)
    ellipsoid(g,(0,.50,0),(.085,.10,.19),'detail',white,10,6)
    ellipsoid(g,(0,.48,.17),(.05,.05,.12),'detail',white,8,4)
    base=(0,.56,-.13)
    if foraging: mid=(0,.58,-.26); head=(0,.42,-.36); tip=(0,.30,-.44)
    else: mid=(0,.72,-.12); head=(0,.85,-.18); tip=(0,.83,-.31)
    oval_limb(g,base,mid,.035,.028,'detail',white,8)
    oval_limb(g,mid,head,.028,.024,'detail',white,8)
    ellipsoid(g,head,(.032,.034,.05),'detail',white,8,4)
    g.cylinder(head,tip,.011,'detail',(.80,.62,.12),6,.002)
    for s in [-1,1]:
        g.cylinder((s*.035,.46,.02),(s*.035,0,.0),.009,'detail',(.08,.07,.06),5)
    return g

def egret_standing(): return egret('egret_standing')
def egret_foraging(): return egret('egret_foraging',True)


def villager(name,shirt,mundu=(.82,.80,.72),umbrella=False):
    g=person(Geometry(name),colour=shirt,bag=False)
    # Mundu: a wrapped white cloth from the waist to just above the ankles.
    cloth(g,[(.10,.235,.185,0),(.40,.225,.175,0),(.75,.205,.15,0),(.93,.17,.12,0)],mundu,.035)
    g.beam((-.16,.92,-.11),(.10,.92,-.12),.03,'detail',tuple(v*.8 for v in mundu))
    if umbrella:
        hand=(.255,.85,-.07)
        g.cylinder(hand,(.255,2.05,-.07),.012,'metal',(.05,.05,.05),6)
        verts=[(.255,2.15,-.07)]
        for i in range(12):
            a=i*math.tau/12
            verts.append((.255+math.cos(a)*.52,1.86,-.07+math.sin(a)*.52))
        faces=[(0,1+(i+1)%12,1+i) for i in range(12)]+[(0,1+i,1+(i+1)%12) for i in range(12)]
        g.mesh(verts,faces,'detail',(.03,.03,.035))
    return g

def villager_mundu(): return villager('villager_mundu',(.62,.62,.58))
def villager_umbrella(): return villager('villager_umbrella',(.30,.36,.42),umbrella=True)
def villager_checked(): return villager('villager_checked',(.45,.18,.12),(.30,.34,.52))

FACTORIES=[kerala_church,kerala_mosque,kerala_temple,kerala_shrine,cow_white,cow_brown_grazing,cow_grey_grazing,
    goat_black,goat_brown,egret_standing,egret_foraging,villager_mundu,villager_umbrella,villager_checked]
