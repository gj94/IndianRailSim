extends RefCounted
## Tamil Nadu's built look beside the Palakkad line from Walayar eastwards
## (docs/tamil-nadu-look.md): flat RCC-roofed houses with a parapet and a black
## roof tank, painted in strong colours or left bare cement, often with an outside
## staircase; low white village houses with a red-ochre band, a tiled or thatched
## roof and a thinnai (the raised front veranda), cattle sheds and haystacks; small
## striped shrines and a painted gopuram in the towns; tea stalls under tin awnings;
## godowns along the line at Podanur and the approach to Coimbatore, textile mills
## with north-light roofs and a brick chimney; shop boards and wall adverts in
## Tamil (game/tamil_sign_words.gd).
##
## Everything is drawn into the tile's own architecture batch (one surface) or the
## tile's sign surface (one more, only where there are Tamil signs). Seeded from
## absolute metres, like the Kerala homesteads. Where scenery_regions.tamil_nadu()
## is 0 nothing here is called or nothing is drawn.
const Regions := preload("res://game/scenery_regions.gd")
const Words := preload("res://game/tamil_sign_words.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const Budget := preload("res://game/railway_render_budget.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")

const WALL := 1.0/15.0
const TILE := 2.0/15.0
const METAL := 3.0/15.0
const GLASS := 4.0/15.0
const PLAIN := 8.0/15.0
const WOOD := 9.0/15.0
const DISTEMPER := 10.0/15.0
## Strong house colours of Tamil Nadu towns, and bare cement.
const PAINTS := [Color(.18,.60,.64),Color(.86,.34,.52),Color(.52,.76,.22),Color(.94,.52,.16),
	Color(.50,.38,.74),Color(.95,.80,.18),Color(.26,.46,.84),Color(.62,.61,.58),Color(.58,.57,.54),
	Color(.92,.91,.86),Color(.90,.42,.30),Color(.40,.72,.55)]
const BOARDS := [Color(.78,.09,.07),Color(.07,.21,.60),Color(.95,.76,.08),Color(.08,.46,.19),
	Color(.95,.95,.91),Color(.52,.07,.38),Color(.95,.44,.05),Color(.10,.10,.10)]

static func _h(a: float,b: float,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(a*4.0),roundi(b*4.0),salt)),100000))/100000.0

# --- where -------------------------------------------------------------------

## Tamil Nadu weight 0..1 at an absolute point, from a 64 m lattice cached per tile.
## Measuring aid: TAMIL_LOOK_OFF=1 builds the new lines' towns as R106 did (the
## Kerala look everywhere, no industry), for before/after pictures at one checkout.
static var OFF:=OS.has_environment("TAMIL_LOOK_OFF")

static func tn(c,abs_at: Vector2) -> float:
	if OFF:return 0.0
	if not c.has_meta("tn_cells"):
		# Most tiles are nowhere near Tamil Nadu: one look at the tile's middle and
		# corners decides whether the lattice is needed at all.
		var o:=Vector2(c.origin.x,c.origin.z)
		var any:=false
		for p in [Vector2(256,256),Vector2(-200,-200),Vector2(712,-200),Vector2(-200,712),Vector2(712,712)]:
			if Regions.tamil_nadu(o.x+p.x,o.y+p.y)>0.0:any=true;break
		c.set_meta("tn_cells",{} if any else false)
	var cells=c.get_meta("tn_cells")
	if not cells is Dictionary:return 0.0
	var key:=Vector2i(floori(abs_at.x/64.0),floori(abs_at.y/64.0))
	if not cells.has(key):
		cells[key]=Regions.tamil_nadu((key.x+.5)*64.0,(key.y+.5)*64.0)
	return cells[key]

## The houses' Tamil Nadu weight (scenery_regions.tamil_country): the state, and
## before the border eastern Palakkad's flat-roofed border villages, rising from
## Kanjikode. Cached on a 64 m lattice per tile like tn().
static func country(c,abs_at: Vector2) -> float:
	if OFF:return 0.0
	if not c.has_meta("country_cells"):
		var o:=Vector2(c.origin.x,c.origin.z)
		var any:=false
		for p in [Vector2(256,256),Vector2(-200,-200),Vector2(712,-200),Vector2(-200,712),Vector2(712,712)]:
			if Regions.tamil_country(o.x+p.x,o.y+p.y)>0.0:any=true;break
		c.set_meta("country_cells",{} if any else false)
	var cells=c.get_meta("country_cells")
	if not cells is Dictionary:return 0.0
	var key:=Vector2i(floori(abs_at.x/64.0),floori(abs_at.y/64.0))
	if not cells.has(key):
		cells[key]=Regions.tamil_country((key.x+.5)*64.0,(key.y+.5)*64.0)
	return cells[key]

## True for a tile with any Tamil Nadu in or around it.
static func tile_in_tn(c) -> bool:
	tn(c,Vector2(c.origin.x,c.origin.z))
	return c.get_meta("tn_cells") is Dictionary

## Reserve forest weight, cached the same way (homesteads and shop rows stay out).
static func forest(c,abs_at: Vector2) -> float:
	if not c.has_meta("forest_cells"):
		var o:=Vector2(c.origin.x,c.origin.z)
		var any:=Regions.on_new_lines(o.x+256,o.y+256)
		c.set_meta("forest_cells",{} if any else false)
	var cells=c.get_meta("forest_cells")
	if not cells is Dictionary:return 0.0
	var key:=Vector2i(floori(abs_at.x/64.0),floori(abs_at.y/64.0))
	if not cells.has(key):
		cells[key]=Regions.ghat_forest((key.x+.5)*64.0,(key.y+.5)*64.0)
	return cells[key]

# --- signs ---------------------------------------------------------------------

## The tile's sign builder (Tamil lettering on boards), finished by finish_signs().
static func _signs(c):
	if not c.has_meta("tn_signs"):c.set_meta("tn_signs",MeshBuilder.new())
	return c.get_meta("tn_signs")

## A board face with word `index` of game/tamil_sign_words.gd: corners bottom-left,
## bottom-right, top-right, top-left seen from the front; `dark_ink` for light boards.
static func lettering(c,a: Vector3,b: Vector3,d: Vector3,e: Vector3,normal: Vector3,index: int,board: Color,dark_ink: bool) -> void:
	var r: Rect2=Words.cell(index)
	var u0:=r.position.x;var u1:=r.end.x
	# Lettering reads left to right for someone facing the board.
	if (b-a).dot(Vector3.UP.cross(normal))<0:var t:=u0;u0=u1;u1=t
	var uv:=[Vector2(u0,r.end.y),Vector2(u1,r.end.y),Vector2(u1,r.position.y),Vector2(u0,r.position.y)]
	var colour:=Color(board.r,board.g,board.b,1.0 if dark_ink else 0.0)
	_signs(c).quad("tn_sign",a,b,d,e,normal,colour,uv)

static func finish_signs(c) -> void:
	if not c.has_meta("tn_signs"):return
	var builder=c.get_meta("tn_signs")
	c.remove_meta("tn_signs")
	if builder.surfaces.is_empty():return
	var material=c.assets.finishes.get("tn_sign") if c.assets!=null else null
	if material==null:return
	builder.finish(c.root,{"tn_sign":material},"TamilSigns")

# --- frames ----------------------------------------------------------------------

## A building frame: x along the frontage, z away from the road (the front face is
## at local z = -depth/2 and faces -z), y absolute height.
class Frame:
	var p: Vector3
	var x: Vector3
	var z: Vector3
	var basis: Basis
	func _init(centre: Vector2,along: Vector2,out: Vector2) -> void:
		x=Vector3(along.x,0,along.y).normalized();z=Vector3(out.x,0,out.y).normalized()
		if x.cross(Vector3.UP).dot(z)<0:x=-x
		z=x.cross(Vector3.UP)
		basis=Basis(x,Vector3.UP,z)
		p=Vector3(centre.x,0,centre.y)
	func at(lx: float,y: float,lz: float) -> Vector3:
		return p+x*lx+z*lz+Vector3.UP*y

static func _box(c,f: Frame,lx: float,y0: float,y1: float,lz: float,sx: float,sz: float,colour: Color,kind: String="architecture") -> void:
	c.batch.box(kind,f.at(lx,(y0+y1)*.5,lz),Vector3(sx,y1-y0,sz),colour,f.basis)

static func _face(c,f: Frame,lx0: float,lx1: float,y0: float,y1: float,lz: float,normal: Vector3,colour: Color,kind: String="architecture") -> void:
	c.batch.quad(kind,f.at(lx0,y0,lz),f.at(lx1,y0,lz),f.at(lx1,y1,lz),f.at(lx0,y1,lz),normal,colour)

static func _paint(colour: Color,category: float) -> Color:
	return Color(colour.r,colour.g,colour.b,category)

# --- houses ----------------------------------------------------------------------

## Width and depth of a Tamil Nadu house for a plot (before rotation).
static func house_size(roll: float,village: bool) -> Vector2:
	if village:return Vector2(lerpf(6.5,9.0,fmod(roll*7.31,1.0)),lerpf(6.0,7.5,fmod(roll*3.17,1.0))+1.8)
	return Vector2(lerpf(6.5,9.5,fmod(roll*7.31,1.0)),lerpf(8.0,11.0,fmod(roll*3.17,1.0)))

## Coimbatore's built-up area (centre near the junction, about 5 km across the
## line's side of the city) and Podanur's, in absolute metres: the stations'
## positions on the Palakkad line (lines/palakkad.json at CBE and PTJ).
const URBAN := [[Vector2(72864,-114405),5200.0],[Vector2(75367,-110703),2600.0],[Vector2(70317,-103659),1100.0],
	# The Dindigul line's towns (Madurai and Tirunelveli are cities) and the Pollachi line's.
	[Vector2(199108,3868),5600.0],[Vector2(155999,135475),4200.0],[Vector2(159142,138133),2600.0],[Vector2(153656,137058),1800.0],
	[Vector2(173755,85692),1900.0],[Vector2(178977,66203),1500.0],[Vector2(182670,39861),1900.0],[Vector2(186035,14579),1300.0],
	[Vector2(194128,8539),1900.0],[Vector2(185016,-44101),3000.0],[Vector2(76869,-76321),2300.0],[Vector2(104246,-68308),1900.0],
	[Vector2(133954,-55265),1700.0],[Vector2(158611,-58334),1200.0]]

## 0..1: how urban a point in Tamil Nadu is (1 in Coimbatore, fading out).
static func urban(abs_at: Vector2) -> float:
	var best:=0.0
	for u in URBAN:
		best=maxf(best,1.0-smoothstep(float(u[1])*.55,float(u[1]),abs_at.distance_to(u[0])))
	return best

## Village or town house? Villages away from the towns, towns near the stations.
static func village(c,abs_at: Vector2) -> bool:
	var towns: Array=preload("res://game/kerala_towns.gd")._towns(c)
	var town: float=maxf(preload("res://game/kerala_towns.gd").intensity(towns,abs_at),urban(abs_at))
	return _h(abs_at.x,abs_at.y,71)>town*2.2+.35

## Reserve forest where nobody builds: the ghat forest away from station towns.
static func reserve(c,abs_at: Vector2) -> bool:
	if OFF:return false
	if forest(c,abs_at)<=.45:return false
	var towns: Array=preload("res://game/kerala_towns.gd")._towns(c)
	return preload("res://game/kerala_towns.gd").intensity(towns,abs_at)<.04

## A flat-roofed RCC house: plinth, painted walls, sunshades over the windows, a
## parapet, a black roof tank and (often) an outside staircase up one side.
static func flat_house(c,centre: Vector2,along: Vector2,out: Vector2,width: float,depth: float,storeys: int,seed: float,low: float,high: float) -> void:
	var f:=Frame.new(centre,along,out)
	var paint: Color=PAINTS[int(seed*997.0)%PAINTS.size()]
	var wall:=_paint(paint,DISTEMPER)
	var trim:=_paint(Color(.93,.92,.88) if paint.get_luminance()<.7 else Color(.55,.30,.24),DISTEMPER)
	var floor_y:=high+.35
	var top:=floor_y+3.0*storeys
	var stair:=storeys>=2 or _h(centre.x,seed*31.0,5)<.45
	var side:=-1.0 if seed<.5 else 1.0
	var bw:=width-(1.1 if stair else 0.0)
	var bx:=-side*(.55 if stair else 0.0)
	# Plinth (red oxide or grey) and the body.
	_box(c,f,bx,low-.5,floor_y,0,bw+.12,depth+.12,_paint(Color(.50,.24,.18) if seed>.6 else Color(.48,.47,.45),PLAIN))
	_box(c,f,bx,floor_y,top,0,bw,depth,wall)
	# Roof slab with a drip edge, parapet with a coping.
	_box(c,f,bx,top,top+.18,0,bw+.36,depth+.36,_paint(Color(.66,.65,.61),WALL))
	var ph:=.85
	for edge in [[bx,-depth*.5,bw,.16],[bx,depth*.5,bw,.16],[bx-bw*.5,0.0,.16,depth],[bx+bw*.5,0.0,.16,depth]]:
		_box(c,f,edge[0],top+.18,top+.18+ph,edge[1],edge[2],edge[3],wall)
		_box(c,f,edge[0],top+.18+ph,top+.30+ph,edge[1],edge[2]+.08,edge[3]+.08,trim,"architecture_detail")
	# Front: door on the ground floor, windows with sunshades on every floor.
	var front:=-depth*.5-.03
	var n:=-f.z
	var columns:=maxi(2,floori((bw-.6)/2.4))
	var door:=int(seed*53.0)%columns
	for level in storeys:
		var y0:=floor_y+3.0*level
		for column in columns:
			var cx:=bx+((column+.5)/columns-.5)*(bw-.6)
			if level==0 and column==door:
				_face(c,f,cx-.5,cx+.5,y0,y0+2.15,front,n,_paint(Color(.30,.18,.10),WOOD))
				_box(c,f,cx,y0+2.25,y0+2.33,-depth*.5-.35,1.5,.7,trim,"architecture_detail")
				continue
			var glass:=Color(_h(centre.x+level,centre.y+column,23),.17,.18,GLASS)
			_face(c,f,cx-.6,cx+.6,y0+.9,y0+2.2,front,n,glass)
			# Window grille bars and the chajja over it.
			for k in 3:
				var gx:=cx-.6+.3*(k+1)
				_face(c,f,gx-.02,gx+.02,y0+.9,y0+2.2,front-.02,n,_paint(Color(.12,.12,.12),0.0),"architecture_detail")
			_box(c,f,cx,y0+2.3,y0+2.38,-depth*.5-.3,1.6,.6,trim,"architecture_detail")
	# Floor band between storeys.
	for level in range(1,storeys):
		_box(c,f,bx,floor_y+3.0*level-.08,floor_y+3.0*level+.08,-depth*.5-.06,bw+.1,.14,trim,"architecture_detail")
	# Sides and back: one window a floor.
	for level in storeys:
		var y0:=floor_y+3.0*level
		for s in [-1.0,1.0]:
			var lx: float=bx+s*(bw*.5+.03)
			c.batch.quad("architecture",f.at(lx,y0+1.0,-.5),f.at(lx,y0+1.0,.5),f.at(lx,y0+2.1,.5),f.at(lx,y0+2.1,-.5),f.x*s,Color(_h(centre.x+s,y0,29),.17,.18,GLASS))
		_face(c,f,bx+.6,bx-.6,y0+1.0,y0+2.1,depth*.5+.03,f.z,Color(_h(centre.y,y0,31),.17,.18,GLASS))
	# Roof: black plastic tank (now and then a blue or white one) on a little stand,
	# and a stair cabin where there is no outside staircase.
	var tank_colour:=Color(.05,.05,.06,0) if seed>.18 else (Color(.15,.30,.62,0) if seed>.09 else Color(.86,.86,.82,0))
	var tx:=bx+lerpf(-bw*.25,bw*.25,_h(seed,centre.y,7))
	_box(c,f,tx,top+.18,top+.75,depth*.25,1.1,1.1,_paint(Color(.55,.54,.50),WALL),"architecture_detail")
	_box(c,f,tx,top+.75,top+1.95,depth*.25,1.05,1.05,tank_colour)
	if storeys>=2 and not stair:
		_box(c,f,bx-bw*.25,top+.18,top+2.5,depth*.1,2.2,2.6,wall)
	if stair:
		# Straight flight up the side strip from the front to the first floor or terrace.
		var sx:=side*(width*.5-.55)
		var rise:=3.0 if storeys==1 else 3.0
		var run:=minf(depth-1.2,rise/.72)
		var z0:=-depth*.5+.5
		var a:=f.at(sx,floor_y-.2,z0);var b:=f.at(sx,floor_y+rise,z0+run)
		var step_colour:=_paint(Color(.60,.59,.56),WALL)
		c.batch.beam("architecture",a,b,.95,step_colour,.22)
		# Treads for the near view.
		var steps:=int(rise/.2)
		for k in steps:
			var t:=(k+.5)/steps
			c.batch.box("architecture_detail",a.lerp(b,t)+Vector3.UP*.12,Vector3(.9,.06,.26),step_colour,f.basis)
		# Parapet wall on the open side of the flight, in the house colour.
		var o:=f.x*side*.45
		c.batch.beam("architecture",a+o+Vector3.UP*.45,b+o+Vector3.UP*.45,.12,wall,.75)
		_box(c,f,sx,floor_y+rise-.1,floor_y+rise+.1,z0+run+.6,1.0,1.2,step_colour)
	# Now and then a kolam at the door: a white square drawn on the ground.
	if _h(centre.y,seed,41)<.5:
		var kx: float=bx+((door+.5)/columns-.5)*(bw-.6)
		var k0:=f.at(kx-.7,low+.06,-depth*.5-1.0);var k1:=f.at(kx+.7,low+.06,-depth*.5-1.0)
		var k2:=f.at(kx+.7,low+.06,-depth*.5-2.4);var k3:=f.at(kx-.7,low+.06,-depth*.5-2.4)
		c.batch.quad("architecture_detail",k0,k1,k2,k3,Vector3.UP,Color(.95,.94,.90,PLAIN))

## A low village house: lime-washed walls with a red-ochre band, a tiled (or
## thatched) gable roof carried forward over the thinnai, the raised veranda.
static func village_house(c,centre: Vector2,along: Vector2,out: Vector2,width: float,depth: float,seed: float,low: float,high: float) -> void:
	var f:=Frame.new(centre,along,out)
	var floor_y:=high+.45
	var thinnai:=1.8
	var zf:=-depth*.5+thinnai
	var wall_h:=2.7
	var white:=_paint(Color(.93,.91,.85) if seed>.25 else Color(.90,.78,.56),DISTEMPER)
	var ochre:=_paint(Color(.62,.24,.14),PLAIN)
	_box(c,f,0,low-.5,floor_y,0,width,depth,_paint(Color(.55,.52,.48),PLAIN))
	_box(c,f,0,floor_y,floor_y+wall_h,(zf+depth*.5)*.5,width-.2,depth*.5-zf,white)
	_box(c,f,0,floor_y,floor_y+.75,(zf+depth*.5)*.5,width-.14,depth*.5-zf+.06,ochre,"architecture_detail")
	# The thinnai: a raised platform each side of the door, posts carry the eave.
	_box(c,f,0,floor_y,floor_y+.06,-depth*.5+thinnai*.5,width,thinnai,_paint(Color(.45,.18,.12),PLAIN),"architecture_detail")
	for px in [-width*.5+.25,-1.0,1.0,width*.5-.25]:
		_box(c,f,px,floor_y,floor_y+2.25,-depth*.5+.2,.18,.18,_paint(Color(.32,.20,.12),WOOD))
	_face(c,f,-.5,.5,floor_y,floor_y+2.0,zf-.03,-f.z,_paint(Color(.30,.18,.10),WOOD))
	for wx in [-width*.3,width*.3]:
		_face(c,f,wx-.4,wx+.4,floor_y+1.0,floor_y+1.8,zf-.03,-f.z,Color(_h(centre.x+wx,centre.y,13),.17,.18,GLASS))
	# Gable roof, ridge along the frontage, front slope down over the thinnai.
	var thatch:=seed<.3
	var roof:=Color(.46,.37,.23,0.0) if thatch else Color(.80,.52,.40,TILE)
	var eave_f:=floor_y+2.25
	var eave_b:=floor_y+wall_h
	var ridge:=floor_y+wall_h+depth*.30
	var zr:=(zf+depth*.5)*.5-.3
	var w:=width*.5+.35
	var a:=f.at(-w,eave_f,-depth*.5-.35);var b:=f.at(w,eave_f,-depth*.5-.35)
	var r0:=f.at(-w,ridge,zr);var r1:=f.at(w,ridge,zr)
	var d0:=f.at(-w,eave_b,depth*.5+.4);var d1:=f.at(w,eave_b,depth*.5+.4)
	var n_front:=(b-a).cross(r0-a).normalized()
	if n_front.y<0:n_front=-n_front
	var n_back:=(d0-d1).cross(r1-d1).normalized()
	if n_back.y<0:n_back=-n_back
	c.batch.quad("architecture",a,b,r1,r0,n_front,roof)
	c.batch.quad("architecture",d1,d0,r0,r1,n_back,roof)
	c.batch.quad("architecture",a,b,r1,r0,-n_front,_paint(Color(.30,.20,.12),WOOD))
	c.batch.quad("architecture",d1,d0,r0,r1,-n_back,_paint(Color(.30,.20,.12),WOOD))
	# Gable ends.
	for s in [-1.0,1.0]:
		var gx: float=s*(width*.5-.1)
		c.batch.triangle("architecture",f.at(gx,eave_b,zf),f.at(gx,eave_b,depth*.5-.1),f.at(gx,ridge-.25,zr),f.x*s,white)
	if not thatch:
		c.batch.beam("architecture_detail",r0+Vector3.UP*.06,r1+Vector3.UP*.06,.22,Color(.55,.30,.20,TILE),.14)

## A cattle shed (thatch or tin on posts) and a haystack beside a village house.
static func cattle_yard(c,f_centre: Vector2,along: Vector2,out: Vector2,seed: float,y: float) -> void:
	var f:=Frame.new(f_centre,along,out)
	for px in [-1.8,1.8]:
		for pz in [-1.3,1.3]:
			_box(c,f,px,y,y+(2.3 if pz<0 else 1.9),pz,.14,.14,_paint(Color(.34,.24,.15),WOOD),"architecture_detail")
	var tin:=seed>.55
	var roof:=Color(.62,.62,.60,METAL) if tin else Color(.55,.45,.29,0.0)
	var a:=f.at(-2.1,y+2.35,-1.6);var b:=f.at(2.1,y+2.35,-1.6);var d:=f.at(2.1,y+1.9,1.6);var e:=f.at(-2.1,y+1.9,1.6)
	var n:=(b-a).cross(e-a).normalized()
	if n.y<0:n=-n
	c.batch.quad("architecture",a,b,d,e,n,roof)
	c.batch.quad("architecture",a,b,d,e,-n,roof)
	# Haystack: a straw stack, round and pointed, beside the shed.
	var hp:=f.at(4.2,y,0)
	_cone(c,"architecture",hp,1.6,2.0,3.6,Color(.70,.58,.33,0.0))

## A round stack: a cylinder of `body` metres under a cone, eight sides.
static func _cone(c,kind: String,base: Vector3,radius: float,body: float,height: float,colour: Color) -> void:
	var sides:=8
	for i in sides:
		var a0:=TAU*i/sides;var a1:=TAU*(i+1)/sides
		var p0:=base+Vector3(cos(a0),0,sin(a0))*radius;var p1:=base+Vector3(cos(a1),0,sin(a1))*radius
		var mid:=Vector3(cos((a0+a1)*.5),0,sin((a0+a1)*.5))
		c.batch.quad(kind,p0,p1,p1+Vector3.UP*body,p0+Vector3.UP*body,mid,colour)
		var tip:=base+Vector3.UP*height
		var n:=(mid*(height-body)+Vector3.UP*radius).normalized()
		c.batch.triangle(kind,p0+Vector3.UP*body,p1+Vector3.UP*body,tip,n,colour)

## A round tank or silo of `sides` faces (industry, kilns): base centre, radius, height.
static func cylinder(batch,kind: String,base: Vector3,radius: float,height: float,colour: Color,sides: int=10,roof: bool=true) -> void:
	for i in sides:
		var a0:=TAU*i/sides;var a1:=TAU*(i+1)/sides
		var p0:=base+Vector3(cos(a0),0,sin(a0))*radius;var p1:=base+Vector3(cos(a1),0,sin(a1))*radius
		batch.quad(kind,p0,p1,p1+Vector3.UP*height,p0+Vector3.UP*height,Vector3(cos((a0+a1)*.5),0,sin((a0+a1)*.5)),colour)
		if roof:batch.triangle(kind,p0+Vector3.UP*height,p1+Vector3.UP*height,base+Vector3.UP*(height+radius*.25),Vector3.UP,colour)

# --- shrines, gopurams, stalls -----------------------------------------------------

## A small wayside shrine: a sanctum with red-and-white striped walls, a painted
## vimana in three tiers and a gilt kalasam; the front faces -z.
static func shrine(c,centre: Vector2,along: Vector2,out: Vector2,y: float,seed: float) -> void:
	var f:=Frame.new(centre,along,out)
	var white:=_paint(Color(.95,.93,.88),DISTEMPER)
	var red:=_paint(Color(.72,.16,.10),DISTEMPER)
	_box(c,f,0,y-.4,y+.5,0,3.6,3.6,_paint(Color(.55,.52,.48),PLAIN))
	_box(c,f,0,y+.5,y+2.8,.3,2.8,2.8,white)
	# Vertical red stripes on the three visible faces (temple walls in Tamil Nadu).
	for k in 5:
		var sx:=-1.12+k*.56
		_face(c,f,sx-.13,sx+.13,y+.5,y+2.8,.3-1.43,-f.z,red,"architecture_detail")
		c.batch.quad("architecture_detail",f.at(1.43,y+.5,sx+.3-.13),f.at(1.43,y+.5,sx+.3+.13),f.at(1.43,y+2.8,sx+.3+.13),f.at(1.43,y+2.8,sx+.3-.13),f.x,red)
		c.batch.quad("architecture_detail",f.at(-1.43,y+.5,sx+.3+.13),f.at(-1.43,y+.5,sx+.3-.13),f.at(-1.43,y+2.8,sx+.3-.13),f.at(-1.43,y+2.8,sx+.3+.13),-f.x,red)
	_face(c,f,-.45,.45,y+.5,y+2.1,.3-1.42,-f.z,_paint(Color(.08,.07,.06),0.0))
	# Porch slab on two pillars.
	_box(c,f,0,y+2.6,y+2.8,-1.6,2.8,1.4,white)
	for px in [-1.2,1.2]:_box(c,f,px,y+.5,y+2.6,-2.1,.22,.22,white)
	var colours:=[Color(.95,.78,.15),Color(.20,.55,.80),Color(.85,.30,.45),Color(.35,.70,.35)]
	var w:=2.6;var level:=y+2.8
	for tier in 3:
		var col: Color=colours[(tier+int(seed*7.0))%colours.size()]
		_box(c,f,0,level,level+.75,.3,w,w,_paint(col,DISTEMPER))
		_box(c,f,0,level+.75,level+.85,.3,w+.15,w+.15,white,"architecture_detail")
		level+=.85;w*=.72
	_cone(c,"architecture",f.at(0,level,.3),.55,.3,1.1,_paint(Color(.95,.72,.20),METAL))
	_box(c,f,0,level+1.0,level+1.5,.3,.14,.14,_paint(Color(.95,.72,.20),METAL),"architecture_detail")

## A town temple's gopuram: a granite base with the doorway, then tapering tiers
## crowded with painted figures (bands of colour from the cab), a barrel top with
## kalasams. About 18 m high. Front faces -z.
static func gopuram(c,centre: Vector2,along: Vector2,out: Vector2,y: float,seed: float) -> void:
	var f:=Frame.new(centre,along,out)
	var stone:=_paint(Color(.66,.60,.50),WALL)
	_box(c,f,0,y-.5,y+5.5,0,9.0,6.0,stone)
	_face(c,f,-1.2,1.2,y,y+4.2,-3.03,-f.z,_paint(Color(.07,.06,.05),0.0))
	var bands:=[Color(.95,.80,.30),Color(.85,.35,.45),Color(.30,.60,.85),Color(.45,.75,.40),Color(.95,.55,.25),Color(.70,.45,.80)]
	var w:=8.6;var dz:=5.6;var level:=y+5.5
	for tier in 6:
		var col: Color=bands[(tier+int(seed*11.0))%bands.size()]
		_box(c,f,0,level,level+1.7,0,w,dz,_paint(col,DISTEMPER))
		_box(c,f,0,level+1.7,level+1.95,0,w+.5,dz+.4,_paint(Color(.93,.90,.82),DISTEMPER),"architecture_detail")
		# Niches: darker panels on the front and back of each tier.
		for k in 3:
			var nx:=(k-1)*w*.3
			_face(c,f,nx-.35,nx+.35,level+.25,level+1.45,-dz*.5-.03,-f.z,_paint(col.darkened(.45),DISTEMPER),"architecture_detail")
			_face(c,f,nx+.35,nx-.35,level+.25,level+1.45,dz*.5+.03,f.z,_paint(col.darkened(.45),DISTEMPER),"architecture_detail")
		level+=1.95;w-=.9;dz-=.55
	# Barrel-vaulted crown (shala) and a row of gilt kalasams.
	_box(c,f,0,level,level+1.4,0,w+.6,dz*.7,_paint(Color(.90,.55,.25),DISTEMPER))
	for k in 5:
		var kx:=(k-2)*(w+.2)/5.0
		_box(c,f,kx,level+1.4,level+2.2,0,.22,.22,_paint(Color(.95,.72,.20),METAL))

## A tea stall: a small painted kiosk with an open front, a tin awning on poles,
## a bench and its board in Tamil. Front faces -z.
static func tea_stall(c,centre: Vector2,along: Vector2,out: Vector2,y: float,seed: float) -> void:
	var f:=Frame.new(centre,along,out)
	var paint:=_paint(PAINTS[int(seed*31.0)%PAINTS.size()],DISTEMPER)
	_box(c,f,0,y-.3,y+.2,0,3.0,2.6,_paint(Color(.50,.48,.45),PLAIN))
	_box(c,f,0,y+.2,y+2.5,.2,2.8,2.2,paint)
	_face(c,f,-1.1,1.1,y+.9,y+2.2,-.93,-f.z,Color(_h(centre.x,centre.y,3),.17,.18,GLASS))
	_box(c,f,0,y+.2,y+.95,-1.05,2.8,.3,_paint(Color(.80,.78,.72),PLAIN),"architecture_detail")
	# Tin awning sloping out over the front, on two thin poles.
	var a:=f.at(-1.7,y+2.6,-.9);var b:=f.at(1.7,y+2.6,-.9);var d:=f.at(1.7,y+2.15,-2.7);var e:=f.at(-1.7,y+2.15,-2.7)
	var n:=(b-a).cross(e-a).normalized()
	if n.y<0:n=-n
	var tin:=Color(.62,.62,.60,METAL) if seed>.4 else Color(.55,.30,.22,METAL)
	c.batch.quad("architecture",a,b,d,e,n,tin)
	c.batch.quad("architecture",a,b,d,e,-n,tin)
	for px in [-1.6,1.6]:_box(c,f,px,y,y+2.15,-2.6,.06,.06,_paint(Color(.25,.25,.25),METAL),"architecture_detail")
	c.batch.box("architecture_detail",f.at(0,y+.45,-2.2),Vector3(2.0,.08,.4),_paint(Color(.35,.22,.12),WOOD),f.basis)
	# Board over the awning.
	var board: Color=BOARDS[int(seed*7919.0)%BOARDS.size()]
	_box(c,f,0,y+2.6,y+3.3,-.85,2.9,.08,_paint(board,PLAIN))
	lettering(c,f.at(-1.4,y+2.63,-.9),f.at(1.4,y+2.63,-.9),f.at(1.4,y+3.27,-.9),f.at(-1.4,y+3.27,-.9),-f.z,1,board,board.get_luminance()>.5)

# --- town rows (kerala_towns.gd calls these for its units in Tamil Nadu) -------------

static func paint_for(seed: float) -> Color:
	var p: Color=PAINTS[int(seed*997.0)%PAINTS.size()]
	return Color(p.r*.85,p.g*.85,p.b*.85,DISTEMPER)

## The shop board's Tamil lettering on its front face.
static func shop_sign(c,left: Vector3,right: Vector3,height: float,y: float,normal: Vector3,seed: float,board: Color) -> void:
	var index:=int(seed*7717.0)%Words.SHOPS
	var up:=Vector3.UP*height*.5
	var a:=left+Vector3.UP*y-up;var b:=right+Vector3.UP*y-up
	lettering(c,a+normal*.06,b+normal*.06,b+normal*.06+up*2.0,a+normal*.06+up*2.0,normal,index,board,board.get_luminance()>.5)

## A wall advert on a side wall or a compound wall: field colour and a Tamil word.
static func advert(c,a: Vector3,b: Vector3,height: float,normal: Vector3,seed: float) -> void:
	var field: Color=BOARDS[int(seed*7919.0)%BOARDS.size()]
	var index: int=Words.ADVERTS[int(seed*313.0)%Words.ADVERTS.size()]
	var up:=Vector3.UP*height
	lettering(c,a+normal*.02,b+normal*.02,b+normal*.02+up,a+normal*.02+up,normal,index,field,field.get_luminance()>.5)

# --- placing the extras (kerala_roadside.gd calls this once a detailed tile) -------

static var _boards: Array = []
static var _boards_loaded := false
static var _lock := Mutex.new()

static func _border_boards() -> Array:
	_lock.lock()
	if not _boards_loaded:
		_boards_loaded=true
		var path:="res://data/scenery/tn-border-boards.json"
		if FileAccess.file_exists(path):
			var data=JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary:_boards=data.get("boards",[])
	_lock.unlock()
	return _boards

## Ground heights at a footprint if the plot is free: Vector2(low, high), or
## Vector2(INF, INF) when something is in the way.
static func _site(c,ring: PackedVector2Array,centre: Vector2,rail_min: float,slope: float=1.6) -> Vector2:
	var none:=Vector2(INF,INF)
	for p in ring:
		if p.x<2 or p.y<2 or p.x>510 or p.y>510:return none
		if c._class_at(p.x,p.y) in [4,5,8]:return none
	var absolute:=centre+Vector2(c.origin.x,c.origin.z)
	var rail: Dictionary=c.geo.nearest_rail(absolute.x,absolute.y)
	if rail.distance<rail_min or rail.distance>Budget.CORRIDOR_WIDTH:return none
	if StationSites.contains(c.geo.station_sites,absolute.x,absolute.y,12):return none
	if StationSites.intersect(c.geo.station_sites,ring,c.origin):return none
	if not c.occupancy.clear_polygon(ring,1.0):return none
	if not c.mapped_road_clearance.clear_polygon(ring,.5):return none
	if not c.mapped_rail_clearance.clear_polygon(ring,6.0):return none
	for water in c.water_levels:
		if c._inside(centre,water.geometry):return none
	if c.geo.vegetation_clearance!=null:
		var envelope:=PackedVector2Array()
		for p in ring:envelope.append(p+Vector2(c.origin.x,c.origin.z))
		if not c.geo.vegetation_clearance.clear_polygon(envelope,1.0):return none
	var low:=INF;var high:=-INF
	for p in ring:
		var h: float=c._ground(p.x,p.y)
		if not is_finite(h):return none
		low=minf(low,h);high=maxf(high,h)
	if high-low>slope:return none
	return Vector2(low,high)

static func _ring(centre: Vector2,along: Vector2,out: Vector2,width: float,depth: float) -> PackedVector2Array:
	var ring:=PackedVector2Array()
	for corner in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
		ring.append(centre+along*corner.x*width+out*corner.y*depth)
	return ring

## Direction along the railway at a tile-local point (unit), from the distance field.
static func _rail_along(c,p: Vector2) -> Vector2:
	var o:=Vector2(c.origin.x,c.origin.z)+p
	var dx: float=c.geo.nearest_rail(o.x+3,o.y).distance-c.geo.nearest_rail(o.x-3,o.y).distance
	var dz: float=c.geo.nearest_rail(o.x,o.y+3).distance-c.geo.nearest_rail(o.x,o.y-3).distance
	var away:=Vector2(dx,dz)
	# Beyond the distance field's reach both distances are INF and the difference NaN:
	# no direction (what normalized() fell back to, without its warning and backtrace).
	if not away.is_finite():return Vector2.ZERO
	if away.length()<.01:return Vector2.RIGHT
	away=away.normalized()
	return Vector2(-away.y,away.x)

static func extras(c) -> Dictionary:
	var counts:={stalls=0,shrines=0,gopurams=0,godowns=0,mills=0,borders=0}
	if OFF:return counts
	_borders(c,counts)
	_timber(c,counts)
	if not tile_in_tn(c):return counts
	var origin:=Vector2(c.origin.x,c.origin.z)
	var towns: Array=preload("res://game/kerala_towns.gd")._towns(c)
	var Town:=preload("res://game/kerala_towns.gd")
	# Tea stalls and shrines face the lanes: candidates on an absolute 70 m lattice
	# along each road, a few per tile.
	for feature in c.tile_features:
		if feature.kind!="road" or feature.tags.get("bridge","no")!="no" or feature.tags.get("tunnel","no")!="no":continue
		var highway: String=feature.tags.get("highway","")
		if not highway in ["primary","secondary","tertiary","unclassified","residential","trunk","service"]:continue
		var half: float=preload("res://game/geographic_road_surface.gd").width_of(feature.tags)*.5
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var length:=a.distance_to(b)
				if length<12:continue
				var along:=(b-a)/length
				var first:=ceilf((a+origin).dot(along)/70.0)*70.0
				var t:=first-(a+origin).dot(along)
				while t<length-4:
					var at:=a+along*t;t+=70.0
					var abs_at:=at+origin
					if tn(c,abs_at)<.5 or reserve(c,abs_at):continue
					var roll:=_h(abs_at.x,abs_at.y,113)
					var side:=1.0 if _h(abs_at.y,abs_at.x,127)<.5 else -1.0
					var out:=Vector2(-along.y,along.x)*side
					var town: float=Town.intensity(towns,abs_at)
					if roll<.10 and counts.stalls<4:
						var centre:=at+out*(half+3.3)
						var ring:=_ring(centre,along,out,3.6,4.6)
						var heights:=_site(c,ring,centre,22.0,.8)
						if is_finite(heights.x):
							tea_stall(c,centre+out*.9,along,out,heights.y,roll*9.0)
							c.occupancy.add_polygon(ring,.3,"tea_stall");counts.stalls+=1
					elif roll>.955 and counts.shrines<2:
						var centre:=at+out*(half+4.5)
						var ring:=_ring(centre,along,out,4.4,6.0)
						var heights:=_site(c,ring,centre,26.0,.8)
						if is_finite(heights.x):
							shrine(c,centre+out*.5,along,out,heights.y+.1,roll)
							c.occupancy.add_polygon(ring,.3,"shrine");counts.shrines+=1
					elif roll>.90 and town>.35 and counts.gopurams<1 and highway in ["primary","secondary","tertiary","trunk"]:
						var centre:=at+out*(half+9.0)
						var ring:=_ring(centre,along,out,11.0,14.0)
						var heights:=_site(c,ring,centre,40.0,1.2)
						if is_finite(heights.x):
							gopuram(c,centre-out*3.0,along,out,heights.y,roll)
							# The temple behind the tower: a low walled court.
							var f:=Frame.new(centre,along,out)
							_box(c,f,0,heights.x-.4,heights.y+3.2,3.6,10.6,6.4,_paint(Color(.90,.86,.76),DISTEMPER))
							c.occupancy.add_polygon(ring,.5,"gopuram");counts.gopurams+=1
	_industry(c,counts,towns)
	return counts

## Godowns along the line at Podanur and on the approach to Coimbatore Junction,
## textile mills with north-light roofs and a brick chimney a little further out.
static func _industry(c,counts: Dictionary,towns: Array) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	var Town:=preload("res://game/kerala_towns.gd")
	var step:=96.0
	var lo:=Vector2i(floori(origin.x/step),floori(origin.y/step))
	for gz in range(lo.y,lo.y+6):
		for gx in range(lo.x,lo.x+6):
			var cell:=Vector2(gx,gz)*step+Vector2(_h(gx,gz,131),_h(gz,gx,137))*step*.6+Vector2.ONE*step*.2
			var at:=cell-origin
			if at.x<20 or at.y<20 or at.x>492 or at.y>492:continue
			if tn(c,cell)<.75:continue
			var town: float=maxf(Town.intensity(towns,cell),urban(cell))
			if town<.12:continue
			# A halt on the Dindigul and Pollachi lines has no mill or goods shed.
			if town<.4 and Regions.on_extension(cell.x,cell.y):continue
			var rail: Dictionary=c.geo.nearest_rail(cell.x,cell.y)
			var roll:=_h(cell.x,cell.y,139)
			var along:=_rail_along(c,at)
			var out:=Vector2(-along.y,along.x)
			# Facing the railway: out points away from it.
			var probe:=cell+out*4.0
			if c.geo.nearest_rail(probe.x,probe.y).distance<rail.distance:out=-out
			if rail.distance>=30 and rail.distance<70 and roll<.55 and counts.godowns<3:
				var w:=lerpf(32.0,56.0,_h(cell.y,cell.x,141));var d:=lerpf(13.0,18.0,roll)
				var centre:=at+out*(maxf(0.0,(40.0+d*.5)-rail.distance))
				var ring:=_ring(centre,along,out,w,d)
				var heights:=_site(c,ring,centre,30.0+d*.5,2.5)
				if is_finite(heights.x):
					godown(c,centre,along,out,w,d,heights.x,heights.y,roll)
					c.occupancy.add_polygon(ring,1.0,"godown");counts.godowns+=1
			elif rail.distance>=80 and rail.distance<200 and roll>.80 and counts.mills<1:
				var w:=lerpf(44.0,70.0,_h(cell.y,cell.x,149));var d:=lerpf(26.0,36.0,roll)
				var ring:=_ring(at,along,out,w+10,d+8)
				var heights:=_site(c,ring,at,60.0,3.0)
				if is_finite(heights.x):
					mill(c,at,along,out,w,d,heights.x,heights.y,roll)
					c.occupancy.add_polygon(ring,1.0,"mill");counts.mills+=1

## A railway godown: brick-and-plaster walls, a shallow AC-sheet gable roof with a
## loading verandah and rolling shutters facing the line (front = -z faces away
## from the road... here -z faces the railway).
static func godown(c,centre: Vector2,along: Vector2,out: Vector2,width: float,depth: float,low: float,high: float,seed: float) -> void:
	var f:=Frame.new(centre,-along,-out)
	var floor_y:=high+.9
	var wall:=_paint(Color(.74,.70,.60) if seed>.4 else Color(.62,.34,.26),WALL if seed>.4 else PLAIN)
	_box(c,f,0,low-.5,floor_y,0,width+.2,depth+.2,_paint(Color(.52,.50,.46),PLAIN))
	var h:=5.2
	_box(c,f,0,floor_y,floor_y+h,0,width,depth,wall)
	var sheet:=Color(.66,.66,.63,METAL) if seed>.3 else Color(.48,.30,.24,METAL)
	var ridge:=floor_y+h+depth*.16
	var w:=width*.5+.5
	for s in [-1.0,1.0]:
		var e0:=f.at(-w,floor_y+h,s*(depth*.5+.6));var e1:=f.at(w,floor_y+h,s*(depth*.5+.6))
		var r0:=f.at(-w,ridge,0);var r1:=f.at(w,ridge,0)
		var n:=(e1-e0).cross(r0-e0).normalized()
		if n.y<0:n=-n
		c.batch.quad("architecture",e0,e1,r1,r0,n,sheet)
		c.batch.quad("architecture",e0,e1,r1,r0,-n,sheet)
		c.batch.triangle("architecture",f.at(s*width*.5,floor_y+h,-depth*.5),f.at(s*width*.5,floor_y+h,depth*.5),f.at(s*width*.5,ridge-.1,0),f.x*s,wall)
	# Rolling shutters along the railway side, and a lean-to over the loading edge.
	var bays:=maxi(2,int(width/9.0))
	for k in bays:
		var bx:=((k+.5)/bays-.5)*width
		_face(c,f,bx-1.6,bx+1.6,floor_y,floor_y+3.4,-depth*.5-.03,-f.z,Color(.40,.42,.43,METAL))
	var a:=f.at(-width*.5,floor_y+4.0,-depth*.5);var b:=f.at(width*.5,floor_y+4.0,-depth*.5)
	var d:=f.at(width*.5,floor_y+3.4,-depth*.5-3.0);var e:=f.at(-width*.5,floor_y+3.4,-depth*.5-3.0)
	var n2:=(b-a).cross(e-a).normalized()
	if n2.y<0:n2=-n2
	c.batch.quad("architecture",a,b,d,e,n2,sheet)
	c.batch.quad("architecture",a,b,d,e,-n2,sheet)
	_box(c,f,0,low-.3,floor_y,-depth*.5-1.5,width,3.0,_paint(Color(.55,.53,.49),PLAIN))

## A Coimbatore textile mill: red-brick walls, a saw-tooth (north-light) roof, a
## tall tapering brick chimney and its name painted on the gable wall.
static func mill(c,centre: Vector2,along: Vector2,out: Vector2,width: float,depth: float,low: float,high: float,seed: float) -> void:
	var f:=Frame.new(centre,along,out)
	var brick:=_paint(Color(.56,.26,.18),WALL) if seed>.5 else _paint(Color(.80,.76,.66),WALL)
	var floor_y:=high+.3
	var h:=6.5
	_box(c,f,0,low-.6,floor_y,0,width+.3,depth+.3,_paint(Color(.45,.42,.38),PLAIN))
	_box(c,f,0,floor_y,floor_y+h,0,width,depth,brick)
	# Long windows along both sides.
	for s in [-1.0,1.0]:
		for k in int(width/4.5):
			var wx:=-width*.5+2.25+k*4.5
			_face(c,f,wx-1.0,wx+1.0,floor_y+2.0,floor_y+4.6,s*(depth*.5+.03),f.z*s,Color(_h(wx,s,7),.17,.18,GLASS))
	# Saw-tooth roof: teeth across the depth, steep glazed faces all one way.
	var teeth:=maxi(3,int(depth/5.0))
	var pitch:=depth/teeth
	var top:=floor_y+h
	var sheet:=Color(.66,.66,.62,METAL)
	var glaze:=Color(.30,.36,.38,METAL)
	for k in teeth:
		var z0:=-depth*.5+k*pitch;var z1:=z0+pitch
		var a:=f.at(-width*.5,top,z0);var b:=f.at(width*.5,top,z0)
		var r0:=f.at(-width*.5,top+2.6,z1);var r1:=f.at(width*.5,top+2.6,z1)
		var g0:=f.at(-width*.5,top,z1);var g1:=f.at(width*.5,top,z1)
		var n:=(b-a).cross(r0-a).normalized()
		if n.y<0:n=-n
		c.batch.quad("architecture",a,b,r1,r0,n,sheet)
		c.batch.quad("architecture",g0,g1,r1,r0,f.z,glaze)
		for s in [-1.0,1.0]:
			var sx: float=s*width*.5
			c.batch.triangle("architecture",f.at(sx,top,z0),f.at(sx,top,z1),f.at(sx,top+2.6,z1),f.x*s,brick)
	# The chimney: three tapering brick drums, about 32 m, with a dark band at the top.
	var cp:=f.at(width*.5+4.0,0,depth*.2)
	var chimney:=_paint(Color(.52,.24,.16),WALL)
	_box(c,Frame.new(Vector2(cp.x,cp.z),along,out),0,low-.3,floor_y+2.0,0,4.0,4.0,chimney)
	cylinder(c.batch,"architecture",Vector3(cp.x,floor_y+2.0,cp.z),1.6,12.0,chimney,8,false)
	cylinder(c.batch,"architecture",Vector3(cp.x,floor_y+14.0,cp.z),1.35,11.0,chimney,8,false)
	cylinder(c.batch,"architecture",Vector3(cp.x,floor_y+25.0,cp.z),1.15,7.0,chimney,8,false)
	cylinder(c.batch,"architecture",Vector3(cp.x,floor_y+31.5,cp.z),1.25,.9,_paint(Color(.14,.12,.11),PLAIN),8,true)
	# The mill's name on the end wall facing the line, in Tamil (பஞ்சாலை, "mill").
	var ex:=-width*.5-.05
	lettering(c,f.at(ex,floor_y+h-2.6,-6.0),f.at(ex,floor_y+h-2.6,6.0),f.at(ex,floor_y+h-.8,6.0),f.at(ex,floor_y+h-.8,-6.0),-f.x,Words.MILL,Color(.92,.90,.84),true)

## The state border boards beside the line at the Walayar river bridge.
static func _borders(c,counts: Dictionary) -> void:
	for board: Dictionary in _border_boards():
		var x: float=float(board.x)-c.origin.x;var z: float=float(board.z)-c.origin.z
		if x<0 or z<0 or x>=512 or z>=512:continue
		var forward:=Vector2(float(board.forward[0]),float(board.forward[1]))
		if str(board.facing)=="westbound":forward=-forward
		# On the driver's left, 5 m from the track centre, facing the train.
		var left:=Vector2(forward.y,-forward.x)
		var p:=Vector2(x,z)+left*5.2
		var y: float=c._ground(p.x,p.y)
		if not is_finite(y):y=float(board.y)-.6
		var f:=Frame.new(p,left,forward) # local -z (the lettered face) faces the oncoming train
		var tamil_nadu:=str(board.facing)=="eastbound"
		var field:=Color(.06,.30,.58) if tamil_nadu else Color(.05,.40,.20)
		var w:=4.2;var h:=2.6;var bottom:=y+2.4
		for px in [-1.6,1.6]:_box(c,f,px,y-.3,bottom+h-.2,.08,.12,.12,_paint(Color(.30,.30,.32),METAL))
		_box(c,f,0,bottom,bottom+h,0,w+.12,.08,_paint(Color(.92,.92,.90),PLAIN))
		_box(c,f,0,bottom+.06,bottom+h-.06,-.03,w,.06,_paint(field,PLAIN))
		var zf:=-.07
		var rows: Array=[Words.BORDER_TAMIL,Words.BORDER_TAMIL+1,Words.BORDER_TN_ENGLISH] if tamil_nadu else [Words.BORDER_KERALA,Words.BORDER_KERALA_ENGLISH]
		var row_h:=(h-.3)/rows.size()
		for k in rows.size():
			var y1:=bottom+h-.15-row_h*k;var y0:=y1-row_h
			lettering(c,f.at(-w*.5+.1,y0,zf),f.at(w*.5-.1,y0,zf),f.at(w*.5-.1,y1,zf),f.at(-w*.5+.1,y1,zf),-f.z,rows[k],field,false)
		counts.borders+=1

## Nilambur Road: the teak depots by the station, logs stacked in long ricks on
## timber sleepers (the forest department's depot is beside the railway).
const NILAMBUR := Vector2(-5126,-145124)
static func _timber(c,counts: Dictionary) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	if Rect2(origin,Vector2(512,512)).grow(700).has_point(NILAMBUR)==false:return
	var step:=48.0
	var lo:=Vector2i(floori(origin.x/step),floori(origin.y/step))
	counts.timber=0
	for gz in range(lo.y,lo.y+11):
		for gx in range(lo.x,lo.x+11):
			var cell:=Vector2(gx,gz)*step+Vector2(_h(gx,gz,151),_h(gz,gx,157))*step*.5
			if cell.distance_to(NILAMBUR)>650.0 or counts.timber>=6:continue
			var at:=cell-origin
			if at.x<15 or at.y<15 or at.x>497 or at.y>497:continue
			var rail: Dictionary=c.geo.nearest_rail(cell.x,cell.y)
			if rail.distance<26 or rail.distance>110:continue
			var along:=_rail_along(c,at)
			var out:=Vector2(-along.y,along.x)
			var ring:=_ring(at,along,out,22.0,7.0)
			var heights:=_site(c,ring,at,24.0,1.2)
			if not is_finite(heights.x):continue
			log_rick(c,at,along,out,heights.x,_h(cell.x,cell.y,163))
			c.occupancy.add_polygon(ring,.5,"timber");counts.timber+=1

## A rick of teak logs: three or four layers of long logs, bark brown, ends pale.
static func log_rick(c,centre: Vector2,along: Vector2,out: Vector2,y: float,seed: float) -> void:
	var f:=Frame.new(centre,along,out)
	var bark:=_paint(Color(.36,.26,.18),WOOD)
	for k in 3:_box(c,f,-9.0+k*9.0,y-.2,y+.15,0,.3,6.6,_paint(Color(.30,.22,.15),WOOD),"architecture_detail")
	var layers:=3+int(seed*2.0)
	for layer in layers:
		var count:=8-layer
		for k in count:
			var z:=((k+.5)/count-.5)*(6.0-layer*.6)
			var r:=.32+_h(seed+layer,k,7)*.12
			var lift:=y+.15+r+layer*.62
			var length:=lerpf(16.0,20.0,_h(k,seed+layer,11))
			c.batch.beam("architecture",f.at(-length*.5,lift,z),f.at(length*.5,lift,z),r*2.0,bark,r*2.0)
