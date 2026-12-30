extends RefCounted
## The road vehicles of game/geographic_road_traffic.gd: a Kerala road mix built in code
## (no imported models): Maruti-style hatchbacks and saloons, MPVs, auto-rickshaws,
## motorcycles and scooters with their riders, KSRTC and private buses, painted goods
## lorries and Tata Ace mini-trucks. Each kind has a near mesh (a few hundred triangles,
## drawn within NEAR metres) and a far mesh (boxes, a few dozen), for one MultiMesh each.
##
## Liveries (reference photographs, Dec 2026): KSRTC red with a yellow band under the
## windows; private buses by the State Transport Authority's 2018 code, blue (mofussil),
## green (city) or maroon (limited stop) with three off-white lines along the bottom;
## autos black and yellow, the CNG ones green and yellow, the electric ones white and
## blue; cars mostly white and silver; lorry cabs orange, yellow, blue or red over a
## varnished wooden body with a painted band, loads under a tarpaulin.
##
## Vertex colour alpha holds a surface class (CLASS_* / 15) that
## game/shaders/road_vehicle.gdshader reads: PAINT takes the instance's paint colour,
## ACCENT its accent colour, HEAD and TAIL light up at night (TAIL also under braking).
## Front faces -Z; the origin is on the ground at the middle of the vehicle's length.

const FIXED := 0
const PAINT := 1
const ACCENT := 2
const GLASS := 3
const HEAD := 4
const TAIL := 5
const RUBBER := 6
const CHROME := 7
const SKIN := 8
const AMBER := 9
const LIT_GLASS := 10
const LEG := 11

## Kinds, their size (length, wheelbase) and how they move. `two` for two-wheelers
## (they keep to the left edge), `heavy` for buses and lorries (only on roads 5 m wide or more).
const KINDS := {
	"hatchback": {length=3.85,accel=1.9,heavy=false,two=false},
	"sedan": {length=3.99,accel=1.8,heavy=false,two=false},
	"mpv": {length=4.70,accel=1.6,heavy=false,two=false},
	"auto_rickshaw": {length=2.64,accel=1.3,heavy=false,two=false},
	"motorcycle": {length=2.0,accel=2.2,heavy=false,two=true},
	"scooter": {length=1.8,accel=2.0,heavy=false,two=true},
	"ksrtc_bus": {length=10.6,accel=1.0,heavy=true,two=false},
	"private_bus": {length=10.4,accel=1.1,heavy=true,two=false},
	"lorry": {length=7.6,accel=.8,heavy=true,two=false},
	"mini_truck": {length=3.8,accel=1.3,heavy=false,two=false},
	# A bicycle and its rider (game/road_life.gd, docs/road-life.md): rides the road's edge.
	"cycle": {length=1.75,accel=.9,heavy=false,two=true},
	# A motorcycle on its stand, nobody on it (parked outside shops; never in the traffic).
	"parked_bike": {length=2.0,accel=1.0,heavy=false,two=true},
}
## Where each kind's head and tail lamps are (the night glow cards stand there).
const LAMPS := {
	"hatchback": {head=[Vector3(-.59,.58,-1.95),Vector3(.59,.58,-1.95)],tail=[Vector3(-.69,.70,1.95),Vector3(.69,.70,1.95)]},
	"sedan": {head=[Vector3(-.60,.58,-2.02),Vector3(.60,.58,-2.02)],tail=[Vector3(-.70,.70,2.02),Vector3(.70,.70,2.02)]},
	"mpv": {head=[Vector3(-.65,.80,-2.37),Vector3(.65,.80,-2.37)],tail=[Vector3(-.75,.86,2.37),Vector3(.75,.86,2.37)]},
	"auto_rickshaw": {head=[Vector3(0,.92,-1.25)],tail=[Vector3(-.5,.62,1.37),Vector3(.5,.62,1.37)]},
	"motorcycle": {head=[Vector3(0,.96,-.68)],tail=[Vector3(0,.80,.95)]},
	"scooter": {head=[Vector3(0,1.02,-.80)],tail=[Vector3(0,.74,.98)]},
	"ksrtc_bus": {head=[Vector3(-.85,.66,-5.35),Vector3(.85,.66,-5.35)],tail=[Vector3(-1.05,.80,5.33),Vector3(1.05,.80,5.33)]},
	"private_bus": {head=[Vector3(-.85,.66,-5.25),Vector3(.85,.66,-5.25)],tail=[Vector3(-1.05,.80,5.23),Vector3(1.05,.80,5.23)]},
	"lorry": {head=[Vector3(-.86,1.05,-3.84),Vector3(.86,1.05,-3.84)],tail=[Vector3(-.95,1.12,3.83),Vector3(.95,1.12,3.83)]},
	"mini_truck": {head=[Vector3(-.59,.95,-1.93),Vector3(.59,.95,-1.93)],tail=[Vector3(-.65,.70,1.93),Vector3(.65,.70,1.93)]},
	"cycle": {head=[],tail=[]},   # unlit, as they are
	"parked_bike": {head=[],tail=[]},
}
const ORDER := ["hatchback","sedan","mpv","auto_rickshaw","motorcycle","scooter","ksrtc_bus","private_bus","lorry","mini_truck","cycle","parked_bike"]

## Accent colours by index (the shader has the same table).
const ACCENTS := [Color(.035,.035,.035),Color(.93,.72,.07),Color(.10,.42,.20),Color(.90,.89,.84),
	Color(.70,.07,.05),Color(.09,.22,.62),Color(.42,.06,.10),Color(.86,.80,.62),
	Color(.55,.12,.40),Color(.95,.45,.06),Color(.25,.55,.70),Color(.45,.40,.32),
	Color(.62,.64,.62),Color(.80,.18,.25),Color(.20,.30,.20),Color(.60,.30,.15)]

class Shape:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var at := Transform3D.IDENTITY

	## A flat polygon (convex, in order) facing away from `inside`.
	func face(points: Array, colour: Color, kind: int, inside: Vector3) -> void:
		var p: Array[Vector3]=[]
		for q in points:p.append(at*(q as Vector3))
		var middle:=Vector3.ZERO
		for q in p:middle+=q
		middle/=p.size()
		var normal:=(p[1]-p[0]).cross(p[2]-p[0])
		if normal.length_squared()<1e-12:
			normal=(p[2]-p[0]).cross(p[-1]-p[0])
			if normal.length_squared()<1e-12:return
		normal=normal.normalized()
		var out:=middle-at*inside
		# Godot's front faces wind clockwise as seen from outside.
		var flip:=normal.dot(out)<0.0
		if flip:normal=-normal
		var tone:=Color(colour.r,colour.g,colour.b,kind/15.0)
		for i in range(1,p.size()-1):
			var tri:=[p[0],p[i],p[i+1]]
			if not flip:tri=[p[0],p[i+1],p[i]]
			for q in tri:
				v.append(q);n.append(normal);c.append(tone)

	func box(centre: Vector3, size: Vector3, colour: Color, kind: int, faces: int=63) -> void:
		var h:=size*.5
		var corners:=[]
		for s in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,1,-1),Vector3(-1,1,-1),Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)]:
			corners.append(centre+s*h)
		var quads:=[[0,1,2,3],[4,5,6,7],[0,4,7,3],[1,5,6,2],[0,1,5,4],[3,2,6,7]]
		for i in 6:
			if faces&(1<<i)==0:continue
			var q: Array=quads[i]
			face([corners[q[0]],corners[q[1]],corners[q[2]],corners[q[3]]],colour,kind,centre)

	## Lofts a closed outline (points in x, y) along z: sections [[z, outline], ...].
	## `colours`: one [colour, kind] per outline edge, or a single one for all.
	func loft(sections: Array, colours: Array, caps: bool=true) -> void:
		var centre:=Vector3.ZERO;var count:=0
		for s in sections:
			for q: Vector2 in s[1]:centre+=Vector3(q.x,q.y,s[0]);count+=1
		centre/=count
		for k in range(1,sections.size()):
			var a: Array=sections[k-1][1];var b: Array=sections[k][1]
			var za: float=sections[k-1][0];var zb: float=sections[k][0]
			var local:=Vector3(centre.x,centre.y,(za+zb)*.5)
			for i in a.size():
				var j:=(i+1)%a.size()
				var style: Array=colours[i] if colours.size()==a.size() else colours[0]
				face([Vector3(a[i].x,a[i].y,za),Vector3(a[j].x,a[j].y,za),Vector3(b[j].x,b[j].y,zb),Vector3(b[i].x,b[i].y,zb)],style[0],style[1],local)
		if caps:
			for end in [0,sections.size()-1]:
				var ring: Array=sections[end][1];var z: float=sections[end][0]
				var pts:=[]
				for q: Vector2 in ring:pts.append(Vector3(q.x,q.y,z))
				var style: Array=colours[0]
				face(pts,style[0],style[1],Vector3(centre.x,centre.y,z+(1.0 if end==0 else -1.0)))

	## A wheel on an axle along x: tyre, its side walls and a hub.
	func wheel(x: float, y: float, z: float, radius: float, width: float, sides: int=10, hub: Color=Color(.32,.33,.32)) -> void:
		var outer:=signf(x) if x!=0.0 else 1.0
		var ring_a:=[];var ring_b:=[]
		for i in sides:
			var a:=TAU*(i+.5)/sides
			ring_a.append(Vector3(x-width*.5,y+cos(a)*radius,z+sin(a)*radius))
			ring_b.append(Vector3(x+width*.5,y+cos(a)*radius,z+sin(a)*radius))
		var centre:=Vector3(x,y,z)
		for i in sides:
			var j:=(i+1)%sides
			face([ring_a[i],ring_b[i],ring_b[j],ring_a[j]],Color(.035,.035,.035),RUBBER,centre)
		face(ring_a,Color(.04,.04,.04),RUBBER,centre+Vector3(1,0,0))
		face(ring_b,Color(.04,.04,.04),RUBBER,centre-Vector3(1,0,0))
		# The hub (rim) on the outer side.
		var face_x:=x+outer*(width*.5+.004)
		var rim:=[]
		for i in 8:
			var a:=TAU*(i+.5)/8
			rim.append(Vector3(face_x,y+cos(a)*radius*.62,z+sin(a)*radius*.62))
		face(rim,hub,CHROME,Vector3(x,y,z))

	func mesh() -> ArrayMesh:
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=v;arrays[Mesh.ARRAY_NORMAL]=n;arrays[Mesh.ARRAY_COLOR]=c
		var result:=ArrayMesh.new()
		if v.is_empty():return result
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return result

## An octagonal outline from `bottom` to `top`, `half` wide, corners cut by `cut`.
static func octagon(half: float, bottom: float, top: float, cut: float=-1.0, top_half: float=-1.0) -> Array:
	if cut<0.0:cut=minf(.1,(top-bottom)*.22)
	if top_half<0.0:top_half=half
	return [Vector2(-half+cut,bottom),Vector2(half-cut,bottom),Vector2(half,bottom+cut),Vector2(top_half,top-cut),
		Vector2(top_half-cut,top),Vector2(-top_half+cut,top),Vector2(-top_half,top-cut),Vector2(-half,bottom+cut)]

## A rounded head with its hair, facing -Z, `r` its half height.
static func head(s: Shape,c: Vector3,r: float) -> void:
	s.loft([[c.z-r*.85,octagon(r*.5,c.y-r*.55,c.y+r*.5,r*.18)],[c.z-r*.4,octagon(r*.8,c.y-r*.95,c.y+r*.85,r*.32)],
		[c.z+r*.45,octagon(r*.8,c.y-r*.85,c.y+r*.85,r*.32)],[c.z+r*.9,octagon(r*.45,c.y-r*.45,c.y+r*.45,r*.15)]],[[FLESH,SKIN]])
	s.loft([[c.z-r*.55,octagon(r*.84,c.y+r*.35,c.y+r*.98,r*.3)],[c.z+r*.95,octagon(r*.84,c.y-r*.2,c.y+r*.92,r*.3)]],[[HAIR,FIXED]])

static var _cache:={}
static var _lock:=Mutex.new()

## {near: ArrayMesh, far: ArrayMesh} for a kind (built once).
static func meshes(kind: String) -> Dictionary:
	_lock.lock()
	if not _cache.has(kind):
		var near:=Shape.new();var far:=Shape.new()
		match kind:
			"hatchback":_car(near,far,3.85,1.70,1.50,2.45,.29,"hatch")
			"sedan":_car(near,far,3.99,1.73,1.50,2.45,.29,"saloon")
			"mpv":_car(near,far,4.70,1.83,1.80,2.75,.33,"mpv")
			"auto_rickshaw":_auto(near,far)
			"motorcycle":_two_wheeler(near,far,false)
			"scooter":_two_wheeler(near,far,true)
			"ksrtc_bus":_bus(near,far,false)
			"private_bus":_bus(near,far,true)
			"lorry":_lorry(near,far)
			"mini_truck":_mini_truck(near,far)
			"cycle":load("res://game/road_life.gd").cycle(near,far)
			"parked_bike":_two_wheeler(near,far,false,false)
		_cache[kind]={near=near.mesh(),bare=_bare(kind),far=far.mesh(),near_triangles=near.v.size()/3,far_triangles=far.v.size()/3}
	var result: Dictionary=_cache[kind]
	_lock.unlock()
	return result

## A two-wheeler or an auto-rickshaw without the rider, for whom one of the new passengers sits there (game/road_life.gd riders()); null of any other kind.
static func _bare(kind: String) -> ArrayMesh:
	var near:=Shape.new()
	if kind=="cycle":
		load("res://game/road_life.gd").cycle(near,Shape.new(),false)
	elif kind=="auto_rickshaw":
		_auto(near,Shape.new(),false)
	elif kind in ["motorcycle","scooter"]:
		_two_wheeler(near,Shape.new(),kind=="scooter",false)
	else:
		return null
	return near.mesh()

const DARK := Color(.05,.05,.05)
const GREY := Color(.22,.23,.23)
const PLATE := Color(.92,.92,.88)
const PLATE_YELLOW := Color(.95,.78,.12)
const KHAKI := Color(.55,.47,.30)
const FLESH := Color(.42,.27,.17)
const HAIR := Color(.03,.03,.03)
const CREAM := Color(.88,.86,.76)

## A car: lower body lofted along its length, glasshouse, lamps, wheels.
static func _car(s: Shape, f: Shape, length: float, width: float, height: float, wheelbase: float, r: float, style: String) -> void:
	var l:=length*.5;var w:=width*.5
	var front_axle:=-l+(length-wheelbase)*.52
	var rear_axle:=front_axle+wheelbase
	var belt:=.86 if style!="mpv" else 1.02
	var nose_top:=belt-(.16 if style!="mpv" else .10)
	var sections:=[]
	# z, half width, bottom, top
	var rows:=[[-l,w-.14,.32,nose_top-.06],[-l+.12,w-.05,.26,nose_top],[-l+.55,w,.22,belt-.05],[front_axle+.55,w,.22,belt],
		[rear_axle-.35,w,.22,belt+.02],[l-.22,w-.03,.25,belt+.01],[l-.06,w-.09,.30,belt-.04],[l,w-.16,.36,belt-.10]]
	for row in rows:sections.append([row[0],octagon(row[1],row[2],row[3])])
	s.loft(sections,[[Color.WHITE,PAINT]])
	# Glasshouse: from the windscreen's foot to the rear; the roof shorter and narrower.
	# Bonnet about a metre long; a short raked boot on the saloon, an upright tail on the MPV.
	var screen_foot:=-l+(1.0 if style=="mpv" else 1.05)
	var rear_foot:=l-.18 if style=="hatch" else (l-.08 if style=="mpv" else l-.55)
	var roof_front:=screen_foot+(.60 if style=="mpv" else .68)
	var roof_back:=rear_foot-(.20 if style=="hatch" else (.06 if style=="mpv" else .45))
	var top:=height-.02;var wb:=w-.05;var wt:=w-.20
	var c:=Vector3(0,(belt+top)*.5,(screen_foot+rear_foot)*.5)
	var fl:=Vector3(-wb,belt,screen_foot);var fr:=Vector3(wb,belt,screen_foot)
	var rl:=Vector3(-wb,belt,rear_foot);var rr:=Vector3(wb,belt,rear_foot)
	var tfl:=Vector3(-wt,top,roof_front);var tfr:=Vector3(wt,top,roof_front)
	var trl:=Vector3(-wt,top,roof_back);var trr:=Vector3(wt,top,roof_back)
	s.face([fl,fr,tfr,tfl],Color.WHITE,GLASS,c)
	s.face([rl,rr,trr,trl],Color.WHITE,GLASS,c)
	s.face([fl,rl,trl,tfl],Color.WHITE,GLASS,c)
	s.face([fr,rr,trr,tfr],Color.WHITE,GLASS,c)
	s.face([tfl,tfr,trr,trl],Color.WHITE,PAINT,c-Vector3(0,1,0))
	# Pillars (black B pillar, body-coloured A and C), a roof rail on the MPV.
	for side in [-1.0,1.0]:
		var mid:=lerpf(roof_front,roof_back,.42)
		s.box(Vector3(side*(lerpf(wb,wt,.5)+.012),(belt+top)*.5,mid),Vector3(.03,top-belt-.04,.09),DARK,FIXED)
		if style=="mpv":s.box(Vector3(side*(wt-.08),top+.04,(roof_front+roof_back)*.5),Vector3(.04,.05,roof_back-roof_front-.2),GREY,CHROME)
		# Mirror.
		s.box(Vector3(side*(w+.07),belt+.12,screen_foot+.1),Vector3(.12,.10,.06),Color.WHITE,PAINT)
	# Saloon boot deck.
	if style=="saloon":
		s.face([Vector3(-wb,belt+.02,rear_foot),Vector3(wb,belt+.02,rear_foot),Vector3(wb,belt+.04,l-.05),Vector3(-wb,belt+.04,l-.05)],Color.WHITE,PAINT,Vector3(0,0,(rear_foot+l)*.5))
	# Lamps, grille, plates.
	for side in [-1.0,1.0]:
		s.box(Vector3(side*(w-.26),nose_top-.12,-l+.07),Vector3(.30,.12,.04),Color(.95,.95,.9),HEAD)
		s.box(Vector3(side*(w-.16),belt-.16,l-.04),Vector3(.18,.17,.04),Color(.75,.05,.04),TAIL)
		s.box(Vector3(side*(w-.10),nose_top-.13,-l+.12),Vector3(.06,.05,.03),Color(1,.55,.1),AMBER)
	s.box(Vector3(0,.48,-l+.02),Vector3(.62,.16,.04),DARK,FIXED)
	s.box(Vector3(0,.37,-l-.005),Vector3(.50,.12,.02),PLATE,FIXED)
	s.box(Vector3(0,.55,l+.005),Vector3(.50,.12,.02),PLATE,FIXED)
	for z in [front_axle,rear_axle]:
		for side in [-1.0,1.0]:s.wheel(side*(w-.10),r,z,r,.19)
	# Far: two boxes, wheels as dark blocks, the lamps.
	f.box(Vector3(0,(.24+belt)*.5,0),Vector3(width,belt-.24,length),Color.WHITE,PAINT)
	f.box(Vector3(0,(belt+top)*.5,(screen_foot+rear_foot)*.5),Vector3(width-.18,top-belt,rear_foot-screen_foot),Color.WHITE,GLASS)
	f.box(Vector3(0,top-.01,(roof_front+roof_back)*.5),Vector3(width-.36,.03,roof_back-roof_front),Color.WHITE,PAINT,32)
	for z in [front_axle,rear_axle]:f.box(Vector3(0,r,z),Vector3(width-.06,r*1.9,r*1.9),DARK,RUBBER,15)
	for side in [-1.0,1.0]:
		f.box(Vector3(side*(w-.26),nose_top-.12,-l-.01),Vector3(.30,.12,.02),Color(.95,.95,.9),HEAD,1)
		f.box(Vector3(side*(w-.16),belt-.16,l+.01),Vector3(.18,.17,.02),Color(.75,.05,.04),TAIL,2)

## A Bajaj-style auto-rickshaw: painted front cowl, black canvas hood, the driver in khaki.
static func _auto(s: Shape, f: Shape, driver: bool=true) -> void:
	# Floor pan and lower body (accent: the black, green or blue lower half).
	s.loft([[-1.30,octagon(.18,.30,.62,.06)],[-1.10,octagon(.40,.28,.80,.08)],[-.80,octagon(.56,.28,.90,.08)],
		[-.55,octagon(.58,.28,.82,.08)],[1.18,octagon(.62,.30,.86,.08)],[1.32,octagon(.55,.34,.86,.08)]],[[Color.WHITE,ACCENT]])
	# Front cowl (paint), the windscreen above it.
	s.loft([[-1.20,octagon(.30,.62,.98,.07)],[-.98,octagon(.48,.72,1.08,.07)],[-.80,octagon(.56,.82,1.10,.06)]],[[Color.WHITE,PAINT]])
	s.face([Vector3(-.52,1.10,-.80),Vector3(.52,1.10,-.80),Vector3(.48,1.58,-.74),Vector3(-.48,1.58,-.74)],Color.WHITE,GLASS,Vector3(0,1.3,0))
	# Hood: a black canvas roof on its frame, sides open, a band of paint at the front.
	var arch:=[Vector2(-.64,1.46),Vector2(-.60,1.62),Vector2(-.42,1.73),Vector2(0,1.77),Vector2(.42,1.73),Vector2(.60,1.62),Vector2(.64,1.46)]
	s.loft([[-.82,arch],[1.30,arch]],[[Color(.035,.04,.035),FIXED]])
	s.box(Vector3(0,1.60,-.80),Vector3(1.26,.10,.06),Color.WHITE,PAINT)
	# Rear panel to the roof, frame tubes at the corners, side curtains rolled up.
	s.box(Vector3(0,1.15,1.27),Vector3(1.22,.62,.05),Color(.035,.04,.035),FIXED)
	for x in [-.61,.61]:
		for z in [-.78,1.25]:s.box(Vector3(x,1.15,z),Vector3(.04,.60,.04),GREY,CHROME)
		s.box(Vector3(x,1.40,.25),Vector3(.06,.06,1.0),Color(.06,.06,.06),FIXED)
	# Seats, the driver (khaki uniform), handlebar.
	s.box(Vector3(0,.95,.85),Vector3(1.10,.18,.50),Color(.10,.07,.05),FIXED)
	s.box(Vector3(0,1.22,1.10),Vector3(1.10,.45,.10),Color(.10,.07,.05),FIXED)
	s.box(Vector3(0,.95,-.20) if driver else Vector3(0,.76,-.16),Vector3(.40,.12,.38),Color(.10,.07,.05),FIXED)
	# (Rounded since 13 Dec 2026, as the two-wheelers' riders: game/road_life.gd.)
	var life=load("res://game/road_life.gd")
	if driver:
		life.torso(s,Vector3(0,1.02,-.20),Vector3(0,1.52,-.25),KHAKI,FIXED,KHAKI)
		life.limb(s,Vector3(0,1.52,-.25),Vector3(0,1.60,-.25),.045,FLESH,SKIN)
		head(s,Vector3(0,1.68,-.25),.11)
		for x in [-1.0,1.0]:
			life.limb(s,Vector3(x*.19,1.47,-.25),Vector3(x*.25,1.22,-.62),.045,KHAKI,FIXED)
			life.limb(s,Vector3(x*.09,1.03,-.22),Vector3(x*.13,1.00,-.62),.07,KHAKI,FIXED)
	s.box(Vector3(0,1.20,-.66) if driver else Vector3(0,1.06,-.70),Vector3(.68,.035,.035),DARK,FIXED)
	# Lamps and plates (yellow: a vehicle for hire).
	s.box(Vector3(0,.92,-1.205),Vector3(.20,.14,.04),Color(.95,.95,.9),HEAD)
	for x in [-.25,.25]:s.box(Vector3(x,.96,-1.15),Vector3(.06,.05,.03),Color(1,.55,.1),AMBER)
	for x in [-.50,.50]:s.box(Vector3(x,.62,1.33),Vector3(.12,.10,.04),Color(.75,.05,.04),TAIL)
	s.box(Vector3(0,.50,1.335),Vector3(.40,.12,.02),PLATE_YELLOW,FIXED)
	s.wheel(0,.20,-.95,.20,.11,8)
	for x in [-.58,.58]:s.wheel(x,.20,.75,.20,.12,8)
	# Far.
	f.box(Vector3(0,.60,.05),Vector3(1.20,.64,2.5),Color.WHITE,ACCENT)
	f.box(Vector3(0,1.00,-.98),Vector3(1.0,.22,.40),Color.WHITE,PAINT,63)
	f.box(Vector3(0,1.55,.25),Vector3(1.28,.42,2.1),Color(.035,.04,.035),FIXED)
	f.box(Vector3(0,.92,-1.30),Vector3(.20,.14,.02),Color(.95,.95,.9),HEAD,1)
	f.box(Vector3(0,.62,1.32),Vector3(1.0,.10,.02),Color(.75,.05,.04),TAIL,2)
	f.box(Vector3(0,.20,.75),Vector3(1.28,.40,.40),DARK,RUBBER,15)

## A motorcycle (or a scooter) with its rider, helmet in the paint colour, shirt in the accent.
static func _two_wheeler(s: Shape, f: Shape, scooter: bool, rider: bool=true) -> void:
	var r:=.27 if scooter else .31
	var front:=-.62;var rear:=.62
	s.wheel(0,r,front,r,.09,10)
	s.wheel(0,r,rear,r,.11,10)
	if scooter:
		# Apron and leg shield, floorboard, the rounded rear body.
		s.loft([[-.74,octagon(.17,.32,1.02,.05,.14)],[-.58,octagon(.20,.36,1.04,.05,.16)]],[[Color.WHITE,PAINT]])
		s.box(Vector3(0,.34,-.18),Vector3(.30,.08,.70),DARK,FIXED)
		s.loft([[.02,octagon(.14,.40,.62,.06)],[.22,octagon(.18,.38,.73,.07)],[.78,octagon(.17,.42,.74,.07)],[.92,octagon(.11,.50,.70,.05)]],[[Color.WHITE,PAINT]])
		s.box(Vector3(0,.76,.42),Vector3(.30,.08,.66),Color(.06,.06,.06),FIXED)
		s.box(Vector3(0,1.05,-.64),Vector3(.40,.07,.12),Color.WHITE,PAINT)
		for side in [-1.0,1.0]:
			s.box(Vector3(side*.19,1.05,-.56),Vector3(.05,.04,.14),DARK,FIXED)
			s.box(Vector3(side*.28,1.05,-.49),Vector3(.15,.032,.034),DARK,FIXED)      # the grips, swept back
			s.box(Vector3(side*.27,1.19,-.55),Vector3(.12,.075,.02),DARK,FIXED);s.box(Vector3(side*.22,1.11,-.55),Vector3(.014,.12,.014),DARK,FIXED)
		s.box(Vector3(0,1.02,-.76),Vector3(.14,.10,.05),Color(.95,.95,.9),HEAD)
		s.box(Vector3(0,.74,.94),Vector3(.14,.07,.04),Color(.75,.05,.04),TAIL)
	else:
		# Frame, engine, tank, seat, handlebar, headlamp, tail.
		s.box(Vector3(0,.48,0),Vector3(.26,.30,.42),Color(.12,.12,.12),FIXED)
		s.box(Vector3(.16,.38,.38),Vector3(.08,.08,.62),Color(.55,.55,.53),CHROME)
		s.loft([[-.40,octagon(.12,.72,.92,.04)],[-.30,octagon(.16,.70,.98,.05)],[.02,octagon(.15,.70,.94,.05)]],[[Color.WHITE,PAINT]])
		s.box(Vector3(0,.78,.30),Vector3(.24,.08,.62),Color(.06,.06,.06),FIXED)
		s.box(Vector3(0,.72,.72),Vector3(.18,.07,.36),Color.WHITE,PAINT)
		s.box(Vector3(0,.70,front+.18),Vector3(.05,.62,.05),GREY,CHROME)
		s.box(Vector3(0,1.02,-.44),Vector3(.36,.035,.04),DARK,FIXED)
		for side in [-1.0,1.0]:
			s.box(Vector3(side*.19,1.02,-.385),Vector3(.035,.035,.13),DARK,FIXED)
			s.box(Vector3(side*.28,1.02,-.33),Vector3(.17,.034,.036),DARK,FIXED)      # the grips, swept back
			s.box(Vector3(side*.27,1.18,-.41),Vector3(.12,.075,.02),DARK,FIXED);s.box(Vector3(side*.22,1.10,-.41),Vector3(.014,.14,.014),DARK,FIXED)
			s.box(Vector3(side*.16,.33,.02),Vector3(.12,.03,.05),DARK,FIXED)          # the footrests
		s.box(Vector3(0,.96,-.62),Vector3(.15,.13,.08),Color(.95,.95,.9),HEAD)
		s.box(Vector3(0,.80,.90),Vector3(.12,.06,.05),Color(.75,.05,.04),TAIL)
	# The rider: trousers, shirt, arms to the bars, helmet.
	# (None on a parked one: road life, docs/road-life.md. LEG is the left shin: the shader
	# puts that foot down when the machine stands.)
	var seat:=.80 if scooter else .82
	var hip_z:=.30 if scooter else .28
	if rider:
		# Rounded since 13 Dec 2026 (game/road_life.gd limb(), torso(): the riders stand at the
		# level crossings' gates a few metres from the train, beside the people on foot).
		var life=load("res://game/road_life.gd")
		var lean:=.05 if scooter else .12
		var trousers:=Color(.10,.11,.16)
		var bar:=Vector3(0,1.05,-.50) if scooter else Vector3(0,1.02,-.34)
		life.torso(s,Vector3(0,seat+.05,hip_z),Vector3(0,seat+.60,hip_z-lean-.04),Color.WHITE,ACCENT,trousers)
		for side in [-1.0,1.0]:
			var knee:=Vector3(side*.17,seat-.02,hip_z-.42)
			life.limb(s,Vector3(side*.10,seat+.05,hip_z-.04),knee,.078,trousers,FIXED)
			life.limb(s,knee,Vector3(side*.16,.40,hip_z-(.42 if scooter else .50)),.055,trousers,LEG if side<0.0 else FIXED)
			var elbow:=Vector3(side*.26,seat+.33,hip_z-lean-.24)
			life.limb(s,Vector3(side*.21,seat+.55,hip_z-lean-.04),elbow,.05,Color.WHITE,ACCENT)
			life.limb(s,elbow,bar+Vector3(side*.29,.02,.03),.038,FLESH,SKIN)
		life.limb(s,Vector3(0,seat+.60,hip_z-lean-.04),Vector3(0,seat+.72,hip_z-lean-.04),.05,FLESH,SKIN)
		s.loft([[hip_z-lean-.18,octagon(.11,seat+.72,seat+.96,.06)],[hip_z-lean-.06,octagon(.15,seat+.70,seat+1.02,.07)],[hip_z-lean+.12,octagon(.14,seat+.70,seat+.98,.07)]],[[Color.WHITE,PAINT]])
		s.box(Vector3(0,seat+.86,hip_z-lean-.185),Vector3(.20,.10,.02),Color(.05,.07,.08),GLASS)
	# Far: the machine and the rider as blocks.
	f.box(Vector3(0,.55,0),Vector3(.24,.70,1.9),Color(.10,.10,.10),FIXED)
	if rider:
		f.box(Vector3(0,seat+.36,hip_z),Vector3(.40,.56,.28),Color.WHITE,ACCENT)
		f.box(Vector3(0,seat+.80,hip_z-.05),Vector3(.26,.26,.28),Color.WHITE,PAINT)
	f.box(Vector3(0,.98,-.98),Vector3(.15,.13,.02),Color(.95,.95,.9),HEAD,1)
	f.box(Vector3(0,.80,.96),Vector3(.12,.06,.02),Color(.75,.05,.04),TAIL,2)

## A bus: KSRTC (red with the yellow band) or a private bus (paint by the colour code,
## three off-white lines, an accent sweep under the windows and an accent route board).
static func _bus(s: Shape, f: Shape, private: bool) -> void:
	var l:=5.30 if not private else 5.20
	var w:=1.27
	var front_axle:=-l+2.0;var rear_axle:=front_axle+5.4
	var floor_y:=.42;var sill:=1.38;var head:=2.36;var top:=3.02
	# Lower body, window band (glass with pillars), upper body and the curved roof.
	s.loft([[-l,octagon(w-.02,floor_y,sill,.06)],[l,octagon(w-.02,floor_y,sill,.06)]],[[Color.WHITE,PAINT]])
	s.box(Vector3(0,(sill+head)*.5,0),Vector3(w*2-.06,head-sill,l*2-.12),Color.WHITE,LIT_GLASS,63-1-2)
	var roof:=[Vector2(-w,head),Vector2(w,head),Vector2(w,top-.18),Vector2(w-.18,top-.02),Vector2(.4,top+.03),Vector2(-.4,top+.03),Vector2(-w+.18,top-.02),Vector2(-w,top-.18)]
	s.loft([[-l,roof],[l,roof]],[[Color.WHITE,PAINT]])
	# Window pillars, painted like the body.
	var z:=-l+1.05
	while z<l-.6:
		for side in [-1.0,1.0]:s.box(Vector3(side*(w-.005),(sill+head)*.5,z),Vector3(.03,head-sill,.12),Color.WHITE,PAINT,12)
		z+=1.10
	# Livery bands.
	for side in [-1.0,1.0]:
		if private:
			for y in [.56,.66,.76]:s.box(Vector3(side*(w-.005),y,0),Vector3(.02,.035,l*2-.4),CREAM,FIXED,12)
			s.box(Vector3(side*(w-.003),sill-.10,0),Vector3(.02,.14,l*2-.5),Color.WHITE,ACCENT,12)
		else:
			s.box(Vector3(side*(w-.003),sill-.12,0),Vector3(.02,.20,l*2-.12),Color(.96,.76,.10),FIXED,12)
	# Doors on the left (kerb) side: front behind the front wheel, rear ahead of the back wheel.
	for door in [front_axle+.75,rear_axle-1.5]:
		s.box(Vector3(-w-.006,(floor_y+head)*.5+.15,door),Vector3(.02,head-floor_y-.25,.85),Color(.05,.06,.06),FIXED,12)
	# Front: two-piece windscreen, route board, lamps, bumper. Rear: window, lamps.
	s.face([Vector3(-w+.08,sill-.05,-l-.01),Vector3(w-.08,sill-.05,-l-.01),Vector3(w-.08,head+.02,-l-.01),Vector3(-w+.08,head+.02,-l-.01)],Color.WHITE,GLASS,Vector3(0,1.5,0))
	s.box(Vector3(0,(sill+head)*.5,-l-.02),Vector3(.06,head-sill+.05,.02),DARK,FIXED)
	s.box(Vector3(0,head+.28,-l-.015),Vector3(1.9,.32,.03),Color.WHITE,ACCENT if private else FIXED)
	if not private:s.box(Vector3(0,head+.28,-l-.03),Vector3(1.5,.18,.01),Color(.95,.62,.10),AMBER)
	s.box(Vector3(0,.36,-l-.04),Vector3(w*2,.22,.12),DARK,FIXED)
	s.box(Vector3(0,.62,-l-.01),Vector3(.70,.30,.03),Color(.10,.10,.10),FIXED)
	s.box(Vector3(0,.56,-l-.03),Vector3(.50,.13,.02),PLATE_YELLOW,FIXED)
	for side in [-1.0,1.0]:
		for x in [.95,.75]:s.box(Vector3(side*x,.66,-l-.03),Vector3(.17,.15,.03),Color(.95,.95,.9),HEAD)
		s.box(Vector3(side*1.05,.92,-l-.03),Vector3(.12,.08,.03),Color(1,.55,.1),AMBER)
		s.box(Vector3(side*1.05,.80,l+.02),Vector3(.14,.24,.03),Color(.75,.05,.04),TAIL)
		s.box(Vector3(side*(w+.12),head-.05,-l+.25),Vector3(.06,.30,.16),DARK,FIXED)
	s.face([Vector3(-w+.15,sill+.15,l+.01),Vector3(w-.15,sill+.15,l+.01),Vector3(w-.15,head-.05,l+.01),Vector3(-w+.15,head-.05,l+.01)],Color.WHITE,GLASS,Vector3(0,1.5,0))
	s.box(Vector3(0,.36,l+.04),Vector3(w*2,.20,.10),DARK,FIXED)
	for side in [-1.0,1.0]:
		# The tyres stand just proud of the body side, in front of their arches
		# (house_wear.gd's switch gives back the old bus exactly).
		var arches:=preload("res://game/house_wear.gd").enabled()
		s.wheel(side*(w-(.11 if arches else .16)),.50,front_axle,.50,.28,12)
		s.wheel(side*(w-(.20 if arches else .22)),.50,rear_axle,.50,.46,12)
		if not arches:continue
		# Wheel arches: the dark well each wheel turns in, and the black rubber skirt
		# along the sill between them (docs/house-weathering.md).
		for z_arch in [front_axle,rear_axle]:
			s.face([Vector3(side*(w-.012),floor_y,z_arch-.62),Vector3(side*(w-.012),floor_y,z_arch+.62),Vector3(side*(w-.012),1.08,z_arch+.48),Vector3(side*(w-.012),1.08,z_arch-.48)],Color(.035,.035,.035),FIXED,Vector3(0,.8,z_arch))
		s.box(Vector3(side*(w+.006),floor_y+.05,(front_axle+rear_axle)*.5),Vector3(.02,.10,rear_axle-front_axle-1.3),Color(.06,.06,.06),FIXED,12)
	# Far.
	f.box(Vector3(0,(floor_y+sill)*.5,0),Vector3(w*2,sill-floor_y,l*2),Color.WHITE,PAINT)
	f.box(Vector3(0,(sill+head)*.5,0),Vector3(w*2-.04,head-sill,l*2-.04),Color.WHITE,LIT_GLASS)
	f.box(Vector3(0,(head+top)*.5,0),Vector3(w*2,top-head,l*2),Color.WHITE,PAINT)
	if not private:f.box(Vector3(0,sill-.12,0),Vector3(w*2+.02,.20,l*2+.02),Color(.96,.76,.10),FIXED,15)
	else:f.box(Vector3(0,sill-.10,0),Vector3(w*2+.02,.14,l*2+.02),Color.WHITE,ACCENT,15)
	for z2 in [front_axle,rear_axle]:f.box(Vector3(0,.48,z2),Vector3(w*2-.1,.92,1.0),DARK,RUBBER,15)
	for side in [-1.0,1.0]:
		f.box(Vector3(side*.85,.66,-l-.02),Vector3(.40,.15,.02),Color(.95,.95,.9),HEAD,1)
		f.box(Vector3(side*1.05,.80,l+.02),Vector3(.14,.24,.02),Color(.75,.05,.04),TAIL,2)

## A goods lorry: painted cab with its crown board, varnished wooden body with a painted
## band, a load under a tarpaulin, twin rear wheels.
static func _lorry(s: Shape, f: Shape) -> void:
	var l:=3.80;var w:=1.22
	var front_axle:=-2.75;var rear_axle:=1.55
	# Chassis.
	s.box(Vector3(0,.82,.2),Vector3(1.0,.22,7.2),DARK,FIXED)
	# Cab: lower front with the grille, the cabin, windscreen, crown board above it.
	s.loft([[-l,octagon(w,.62,1.62,.06)],[-2.05,octagon(w,.62,1.62,.06)]],[[Color.WHITE,PAINT]])
	s.loft([[-l+.08,octagon(w-.02,1.62,2.62,.05,w-.08)],[-2.05,octagon(w-.02,1.62,2.66,.05,w-.06)]],[[Color.WHITE,PAINT]])
	s.face([Vector3(-w+.10,1.72,-l+.07),Vector3(w-.10,1.72,-l+.07),Vector3(w-.14,2.38,-l+.13),Vector3(-w+.14,2.38,-l+.13)],Color.WHITE,GLASS,Vector3(0,2.0,-2.9))
	for side in [-1.0,1.0]:
		s.face([Vector3(side*(w+.002),1.78,-3.55),Vector3(side*(w+.002),1.78,-2.55),Vector3(side*(w-.05),2.42,-2.55),Vector3(side*(w-.05),2.42,-3.45)],Color.WHITE,GLASS,Vector3(0,2.0,-3.0))
		s.box(Vector3(side*(w+.16),2.0,-3.55),Vector3(.05,.42,.22),DARK,FIXED)
	s.box(Vector3(0,2.78,-l+.20),Vector3(w*2-.06,.34,.36),Color.WHITE,ACCENT)
	s.box(Vector3(0,1.18,-l-.01),Vector3(1.05,.50,.04),GREY,CHROME)
	s.box(Vector3(0,.66,-l-.06),Vector3(w*2+.02,.22,.14),DARK,FIXED)
	s.box(Vector3(0,.88,-l-.02),Vector3(.50,.13,.02),PLATE_YELLOW,FIXED)
	for side in [-1.0,1.0]:
		s.box(Vector3(side*.86,1.05,-l-.02),Vector3(.24,.18,.03),Color(.95,.95,.9),HEAD)
		s.box(Vector3(side*1.12,1.30,-l-.02),Vector3(.10,.08,.03),Color(1,.55,.1),AMBER)
	# Body: deck, wooden sides with a painted band, tailboard, the tarpaulined load.
	var b0:=-1.95;var b1:=l
	s.box(Vector3(0,1.02,(b0+b1)*.5),Vector3(w*2,.16,b1-b0),Color(.18,.12,.07),FIXED)
	for side in [-1.0,1.0]:
		s.box(Vector3(side*(w-.04),1.62,(b0+b1)*.5),Vector3(.08,1.04,b1-b0),Color(.36,.21,.10),FIXED)
		s.box(Vector3(side*(w+.002),1.88,(b0+b1)*.5),Vector3(.02,.22,b1-b0-.1),Color.WHITE,ACCENT,12)
		var zz:=b0+.4
		while zz<b1:
			s.box(Vector3(side*(w+.004),1.62,zz),Vector3(.02,1.04,.06),Color(.22,.13,.06),FIXED,12)
			zz+=.9
	s.box(Vector3(0,1.62,b0+.04),Vector3(w*2,1.04,.08),Color(.36,.21,.10),FIXED)
	s.box(Vector3(0,1.62,b1-.04),Vector3(w*2,1.04,.08),Color(.36,.21,.10),FIXED)
	s.box(Vector3(0,1.70,b1+.002),Vector3(1.8,.40,.02),Color.WHITE,ACCENT,2)
	var hump:=[Vector2(-w+.04,2.14),Vector2(w-.04,2.14),Vector2(w-.06,2.55),Vector2(w-.32,2.86),Vector2(-w+.32,2.86),Vector2(-w+.06,2.55)]
	s.loft([[b0+.10,hump],[b1-.10,hump]],[[Color(.11,.22,.30),FIXED]])
	for side in [-1.0,1.0]:
		s.box(Vector3(side*.95,1.12,b1+.01),Vector3(.18,.14,.03),Color(.75,.05,.04),TAIL)
		s.box(Vector3(side*(w-.22),.70,-.2),Vector3(.30,.40,.70),Color(.12,.12,.12),FIXED)
	s.box(Vector3(0,.82,b1+.03),Vector3(.50,.13,.02),PLATE_YELLOW,FIXED)
	for side in [-1.0,1.0]:
		s.wheel(side*(w-.18),.50,front_axle,.50,.28,12)
		s.wheel(side*(w-.26),.50,rear_axle,.50,.48,12)
		s.wheel(side*(w-.26),.50,rear_axle+1.0,.50,.48,12)
	# Far.
	f.box(Vector3(0,1.62,-2.95),Vector3(w*2,2.0,1.7),Color.WHITE,PAINT)
	f.box(Vector3(0,2.05,-l-.005),Vector3(w*2-.2,.60,.02),Color.WHITE,GLASS,1)
	f.box(Vector3(0,2.78,-3.6),Vector3(w*2,.34,.36),Color.WHITE,ACCENT)
	f.box(Vector3(0,1.62,(b0+b1)*.5),Vector3(w*2,1.10,b1-b0),Color(.36,.21,.10),FIXED)
	f.box(Vector3(0,1.88,(b0+b1)*.5),Vector3(w*2+.02,.22,b1-b0+.02),Color.WHITE,ACCENT,15)
	f.box(Vector3(0,2.50,(b0+b1)*.5),Vector3(w*2-.1,.72,b1-b0-.2),Color(.11,.22,.30),FIXED)
	for z2 in [front_axle,rear_axle+.5]:f.box(Vector3(0,.50,z2),Vector3(w*2-.1,1.0,1.0 if z2<0 else 2.0),DARK,RUBBER,15)
	for side in [-1.0,1.0]:
		f.box(Vector3(side*.86,1.05,-l-.02),Vector3(.24,.18,.02),Color(.95,.95,.9),HEAD,1)
		f.box(Vector3(side*.95,1.12,b1+.02),Vector3(.18,.14,.02),Color(.75,.05,.04),TAIL,2)

## A Tata Ace style mini-truck: a small cab over the front wheels and an open deck.
static func _mini_truck(s: Shape, f: Shape) -> void:
	var l:=1.90;var w:=.75
	s.loft([[-l,octagon(w-.06,.42,1.10,.08,w-.08)],[-l+.18,octagon(w,.40,1.22,.08)],[-.55,octagon(w,.40,1.22,.08)]],[[Color.WHITE,PAINT]])
	var c:=Vector3(0,1.5,-1.2)
	s.face([Vector3(-w+.04,1.22,-l+.18),Vector3(w-.04,1.22,-l+.18),Vector3(w-.08,1.78,-l+.40),Vector3(-w+.08,1.78,-l+.40)],Color.WHITE,GLASS,c)
	for side in [-1.0,1.0]:
		s.face([Vector3(side*w,1.22,-l+.18),Vector3(side*w,1.22,-.55),Vector3(side*(w-.04),1.80,-.55),Vector3(side*(w-.04),1.80,-l+.40)],Color.WHITE,GLASS,c)
		s.box(Vector3(side*(w+.06),1.30,-l+.30),Vector3(.04,.16,.10),DARK,FIXED)
		s.box(Vector3(side*(w-.02),1.50,-.95),Vector3(.03,.58,.06),Color.WHITE,PAINT)
	s.face([Vector3(-w+.08,1.80,-l+.40),Vector3(w-.08,1.80,-l+.40),Vector3(w-.04,1.80,-.55),Vector3(-w+.04,1.80,-.55)],Color.WHITE,PAINT,c-Vector3(0,1,0))
	s.face([Vector3(-w+.04,1.22,-.55),Vector3(w-.04,1.22,-.55),Vector3(w-.04,1.80,-.55),Vector3(-w+.04,1.80,-.55)],Color.WHITE,PAINT,c)
	# Open deck with drop sides and a load of sacks.
	s.box(Vector3(0,.72,.67),Vector3(w*2,.10,2.45),GREY,FIXED)
	for side in [-1.0,1.0]:s.box(Vector3(side*(w-.02),.92,.67),Vector3(.04,.32,2.45),Color.WHITE,PAINT)
	s.box(Vector3(0,.92,1.88),Vector3(w*2,.32,.04),Color.WHITE,PAINT)
	s.box(Vector3(0,.92,-.53),Vector3(w*2,.32,.04),Color.WHITE,PAINT)
	for k in 3:
		s.box(Vector3(0,.98,.15+k*.62),Vector3(1.1,.38,.52),Color(.62,.56,.42),FIXED)
	s.box(Vector3(0,.40,-l-.01),Vector3(.40,.11,.02),PLATE_YELLOW,FIXED)
	for side in [-1.0,1.0]:
		s.box(Vector3(side*(w-.16),.95,-l-.005),Vector3(.18,.10,.03),Color(.95,.95,.9),HEAD)
		s.box(Vector3(side*(w-.10),.70,1.90),Vector3(.10,.14,.03),Color(.75,.05,.04),TAIL)
		s.wheel(side*(w-.10),.30,-1.30,.30,.16,10)
		s.wheel(side*(w-.10),.30,1.10,.30,.16,10)
	# Far.
	f.box(Vector3(0,1.10,-1.22),Vector3(w*2,1.40,1.36),Color.WHITE,PAINT)
	f.box(Vector3(0,1.52,-l-.005),Vector3(w*2-.1,.50,.02),Color.WHITE,GLASS,1)
	f.box(Vector3(0,.85,.67),Vector3(w*2,.36,2.45),Color.WHITE,PAINT)
	f.box(Vector3(0,1.05,.70),Vector3(1.1,.30,1.8),Color(.62,.56,.42),FIXED,32)
	for z2 in [-1.30,1.10]:f.box(Vector3(0,.30,z2),Vector3(w*2-.04,.60,.60),DARK,RUBBER,15)
	for side in [-1.0,1.0]:
		f.box(Vector3(side*(w-.16),.95,-l-.02),Vector3(.18,.10,.02),Color(.95,.95,.9),HEAD,1)
		f.box(Vector3(side*(w-.10),.70,1.91),Vector3(.10,.14,.02),Color(.75,.05,.04),TAIL,2)
