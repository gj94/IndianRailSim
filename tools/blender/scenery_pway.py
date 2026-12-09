"""Permanent-way lineside buildings of an Indian Railways main line (agent pway,
docs/pway-scenery.md): the track maintainers' (gangmen's) tool hut and their open rest
shelter of old rails. Original geometry in metres; no reference photo pixels.
Run through build_scenery.py in BACKGROUND Blender, never an interactive session:
  blender.exe --background --factory-startup --python tools/blender/build_scenery.py -- --only=pway_gang_hut,pway_rest_shelter
Coordinates are Godot metres: X width, Y up, the front (towards the track) faces -Z.
The hut's painted board (GANG No. / SSE/P.WAY/<station>) is not in the model: the game
draws it from its own atlas (game/pway_scenery.gd), at BOARD below.
"""
import math
from mathutils import Matrix
import build_scenery
from build_scenery import Geometry

# Clean distemper (scenery_architecture.gdshader category 10), not the house palette that
# tints masonry (category 1) pink, blue or mint per instance: railway buildings are cream.
build_scenery.SURFACE_IDS.setdefault('plaster',10)

CREAM=(.84,.75,.50)        # Southern Railway's lineside buildings: cream / yellow ochre
MAROON=(.40,.17,.11)       # the dado and door frames, Indian red
SLAB=(.58,.57,.53)         # RCC, weathered
PLINTH=(.50,.49,.45)
STEEL_DOOR=(.20,.29,.27)
RAIL=(.16,.12,.09)         # old rails, tarred and rusting
SHEET=(.50,.50,.47)        # galvanised sheet gone dull
TOOL=(.12,.12,.12)
HANDLE=(.42,.30,.17)
BLUE_DRUM=(.08,.24,.52)

# Board on the hut's front wall, model space: centre, width, height (game/pway_scenery.gd).
BOARD=((.88,2.12,-1.512),1.24,.64)

W=3.6; D=3.0; BASE=.44; TOP=2.99; T=.23


def gang_hut():
    g=Geometry('pway_gang_hut')
    # Plinth and a step up to the door.
    g.box((0,BASE/2,0),(W+.4,BASE,D+.4),'detail',PLINTH)
    g.box((-.8,.12,-D/2-.42),(1.25,.24,.5),'detail',PLINTH)
    h=TOP-BASE; zf=-D/2+T/2; zb=D/2-T/2
    door=(-1.25,-.35); door_top=BASE+2.05
    # Front wall around the door, the back wall with a high vent, the side walls.
    g.box(((-W/2+door[0])/2,BASE+h/2,zf),(door[0]+W/2,h,T),'plaster',CREAM)
    g.box(((door[1]+W/2)/2,BASE+h/2,zf),(W/2-door[1],h,T),'plaster',CREAM)
    g.box(((door[0]+door[1])/2,(door_top+TOP)/2,zf),(door[1]-door[0],TOP-door_top,T),'plaster',CREAM)
    g.box((0,BASE+h/2,zb),(W,h,T),'plaster',CREAM)
    win=(-.42,.42); wy=(1.42,2.28)
    for side in [-1,1]:
        x=side*(W/2-T/2); inner=D-2*T
        if side<0:
            g.box((x,BASE+h/2,0),(T,h,inner),'plaster',CREAM)
            continue
        g.box((x,BASE+h/2,(-inner/2+win[0])/2),(T,h,win[0]+inner/2),'plaster',CREAM)
        g.box((x,BASE+h/2,(win[1]+inner/2)/2),(T,h,inner/2-win[1]),'plaster',CREAM)
        g.box((x,(BASE+wy[0])/2,0),(T,wy[0]-BASE,win[1]-win[0]),'plaster',CREAM)
        g.box((x,(wy[1]+TOP)/2,0),(T,TOP-wy[1],win[1]-win[0]),'plaster',CREAM)
        # The window: dark room behind, five bars, a sill, one shutter open against the wall.
        g.box((x-.06,(wy[0]+wy[1])/2,0),(.02,wy[1]-wy[0],win[1]-win[0]),'glass',(.05,.06,.06))
        for i in range(1,6):
            z=win[0]+i*(win[1]-win[0])/6
            g.cylinder((x+.04,wy[0],z),(x+.04,wy[1],z),.011,'metal',(.10,.11,.10),5)
        g.box((x+.14,wy[0]-.03,0),(.16,.06,.98),'detail',SLAB)
        g.box((x+.15,(wy[0]+wy[1])/2,win[1]+.42),(.03,wy[1]-wy[0]-.04,.42),'wood',(.18,.32,.24))
    # Indian-red dado 0.9 m high, a skin just proud of the plaster (not over the door).
    dado=.9; skin=.012
    g.box(((-W/2+door[0])/2,BASE+dado/2,-D/2-skin/2),(door[0]+W/2+.02,dado,skin),'plaster',MAROON)
    g.box(((door[1]+W/2)/2,BASE+dado/2,-D/2-skin/2),(W/2-door[1]+.02,dado,skin),'plaster',MAROON)
    g.box((0,BASE+dado/2,D/2+skin/2),(W+.02,dado,skin),'plaster',MAROON)
    for side in [-1,1]: g.box((side*(W/2+skin/2),BASE+dado/2,0),(skin,dado,D+.02),'plaster',MAROON)
    # Flat RCC roof slab with a drip edge, a low parapet, a sunshade (chajja) over the door.
    g.box((0,TOP+.08,0),(W+.46,.16,D+.46),'detail',SLAB)
    for side in [-1,1]:
        g.box((side*(W/2+.13),TOP+.30,0),(.12,.28,D+.46),'detail',SLAB)
        g.box((0,TOP+.30,side*(D/2+.17)),(W+.46,.28,.12),'detail',SLAB)
    g.box((-.8,door_top+.30,-D/2-.27),(1.5,.08,.56),'detail',SLAB)
    g.cylinder((W/2+.12,TOP+.12,D/2-.4),(W/2+.42,TOP+.05,D/2-.4),.04,'detail',(.30,.31,.29),6)  # spout
    # The steel door in its Indian-red frame, a hasp and padlock.
    g.box(((door[0]+door[1])/2,(BASE+door_top)/2,-D/2+.07),(door[1]-door[0],door_top-BASE,.04),'metal',STEEL_DOOR)
    for x in [door[0]-.035,door[1]+.035]: g.box((x,(BASE+door_top)/2,-D/2-.01),(.07,door_top-BASE+.07,.05),'detail',MAROON)
    g.box(((door[0]+door[1])/2,door_top+.035,-D/2-.01),(door[1]-door[0]+.14,.07,.05),'detail',MAROON)
    for y in [BASE+.55,BASE+1.5]: g.box(((door[0]+door[1])/2,y,-D/2+.045),(door[1]-door[0]-.08,.05,.012),'metal',(.16,.22,.21))
    g.box((door[1]-.12,BASE+1.05,-D/2+.035),(.05,.12,.03),'metal',(.55,.50,.30))
    # A wooden bench under the board.
    bx,_,_=BOARD[0]
    g.box((bx,.46,-D/2-.42),(1.5,.05,.34),'wood',(.36,.24,.13))
    for x in [bx-.6,bx+.6]: g.box((x,.22,-D/2-.42),(.07,.44,.28),'wood',(.30,.20,.11))
    # Tool rack against the left wall: two posts and a rail, crowbars, shovels, a pick,
    # ballast beaters and keyman's hammer leaning on it.
    x=-W/2-.18
    for z in [-.95,.75]: g.box((x,.75,z),(.06,1.5,.06),'wood',HANDLE)
    g.box((x,1.38,-.1),(.05,.06,1.85),'wood',HANDLE)
    tools=[(-.82,'bar'),(-.66,'bar'),(-.5,'bar'),(-.3,'shovel'),(-.05,'shovel'),(.18,'pick'),(.38,'beater'),(.55,'beater')]
    for z,kind in tools:
        foot=(x-.32,.02,z); head=(x+.05,1.55,z+.04)
        if kind=='bar':
            g.cylinder(foot,(x+.03,1.72,z),.016,'metal',TOOL,6)
        elif kind=='shovel':
            g.cylinder((x-.22,.34,z),head,.019,'wood',HANDLE,6)
            g.box((x-.27,.17,z),(.04,.34,.25),'metal',(.20,.19,.17),Matrix.Rotation(-.2,3,'Z'))
        elif kind=='pick':
            g.cylinder((x-.25,.08,z),head,.022,'wood',HANDLE,6)
            g.beam((x+.03,1.48,z-.32),(x+.03,1.52,z+.36),.035,'metal',TOOL)
        else:
            g.cylinder((x-.25,.12,z),head,.020,'wood',HANDLE,6)
            g.box((x-.26,.1,z),(.07,.16,.07),'metal',TOOL)
    # A blue water drum by the front corner, its lid.
    g.cylinder((W/2+.5,0,-D/2+.3),(W/2+.5,.88,-D/2+.3),.29,'detail',BLUE_DRUM,14)
    g.cylinder((W/2+.5,.88,-D/2+.3),(W/2+.5,.92,-D/2+.3),.17,'detail',BLUE_DRUM,10)
    return g


def rail_post(g,base,top):
    """An old flat-bottomed rail stood on end: foot, web, head (a 52 kg section)."""
    x,y,z=base; h=top-y
    g.box((x,y+h/2,z),(.15,h,.012),'metal',RAIL)
    g.box((x,y+h/2,z),(.016,h,.156),'metal',RAIL)
    g.box((x,y+h/2,z+.06),(.07,h,.045),'metal',RAIL)


def rest_shelter():
    """The gang's open rest shelter: a concrete floor, old-rail posts, a sloping
    galvanised sheet roof, a low back wall and a concrete bench."""
    g=Geometry('pway_rest_shelter')
    w=3.4; d=2.4
    g.box((0,.08,0),(w+.3,.16,d+.3),'detail',PLINTH)
    front=2.45; back=2.05
    for x in [-w/2,w/2]:
        rail_post(g,(x,.16,-d/2),front)
        rail_post(g,(x,.16,d/2),back)
    # Purlins of old rail across the posts, the sheet over them with its corrugations.
    slope=math.atan2(front-back,d)
    rot=Matrix.Rotation(slope,3,'X')
    for z,y in [(-d/2,front),(d/2,back)]: g.box((0,y+.04,z),(w+.3,.08,.08),'metal',RAIL)
    g.box((0,(front+back)/2+.12,0),(w+.6,.025,d+.7),'metal',SHEET,rot)
    for i in range(int((w+.6)/.15)+1):
        xx=-(w+.6)/2+i*.15
        g.box((xx,(front+back)/2+.14,0),(.035,.025,d+.7),'metal',(.44,.44,.41),rot)
    # Low back wall of plastered brick, the bench along it.
    g.box((0,.16+.45,d/2-.08),(w,.9,.16),'plaster',CREAM)
    g.box((0,.16+.06,d/2+.005),(w+.01,.12,.17),'plaster',MAROON)
    g.box((0,.16+.42,d/2-.42),(w-.3,.07,.42),'detail',SLAB)
    for x in [-w/2+.4,0,w/2-.4]: g.box((x,.16+.2,d/2-.42),(.12,.4,.34),'detail',SLAB)
    # A clay water pot on a stand and a steel tiffin carrier on the bench.
    g.box((w/2-.5,.16+.3,-d/2+.35),(.36,.6,.36),'detail',SLAB)
    g.cylinder((w/2-.5,.76,-d/2+.35),(w/2-.5,1.02,-d/2+.35),.17,'detail',(.55,.30,.18),12,.08)
    g.cylinder((-.6,.66,d/2-.42),(-.6,.90,d/2-.42),.08,'metal',(.62,.62,.60),10)
    return g


FACTORIES=[gang_hut,rest_shelter]
# build_scenery.py saves under the factory's name; Geometry carries the asset name.
gang_hut.__name__='pway_gang_hut'; rest_shelter.__name__='pway_rest_shelter'
