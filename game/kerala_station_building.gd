extends RefCounted
## Kerala station buildings, drawn into the station chunk's batch as one surface
## ("station_building", game/shaders/kerala_station_building.gdshader).
##
## Four types by station size, all in the Southern Railway Kerala idiom: lime-
## plastered cream or ochre walls on a maroon plinth, Mangalore-tile hipped roofs
## with teak fascias, arched windows in white surrounds, a gabled entrance porch
## (the Kerala "mukhappu", teak gable with the station clock) carrying the big
## yellow trilingual nameboard. The heritage type (Thiruvananthapuram Central) is
## two storeys of coursed granite with an arcade, a clock tower and parapets.
##   halt      small booking office with a platform veranda
##   roadside  long single-storey building, veranda to the platform
##   large     two-storey central block, single-storey wings, big porch
##   heritage  TVC
## The plan (station_precinct_plan.gd) owns the footprint: envelope() sizes it,
## the back of the building stands on the outer platform's rear edge and the
## porch faces the forecourt (local -z).
const Words := preload("res://game/label_words.gd")
const KIND := "station_building"
## The raised floors: the same material in a mesh of their own, which stays out of the bounced light (gi_participation.gd).
const FLOOR_KIND := "station_building_floor"
## The roofs too, and in the bounced light a flat lid stands in for each one that people walk under (_lid).
const ROOF_KIND := "station_building_roof"
const LID_KIND := "station_light_lid"
const LID_ROW := 8.0/3.0
const PH := "res://assets/polyhaven/%s/%s_%s_2k.jpg"
enum {PLAIN, WALL, TILE, METAL, GLASS, TRIM, STONE, WOOD, FLOOR, SIGN}
const CREAM := Color(.88,.77,.52)
const OCHRE := Color(.86,.63,.31)
const PALE := Color(.90,.86,.72)
const MAROON := Color(.42,.11,.08)
const WHITE := Color(.91,.89,.83)
const DARK := Color(.09,.11,.12)
const TEAK := Color(.33,.19,.10)
const SOFFIT := Color(.26,.16,.10)
const GRANITE := Color(.64,.53,.38) # warm buff dressed stone (TVC)
const COURSE := Color(.47,.38,.28) # darker string courses and cornices
const FLOOR_GREY := Color(.60,.58,.53)
const YELLOW := Color(.96,.78,.10)
const TILE_PAINT := Color(1,1,1)
## Buildings that keep their imported model: Nagercoil Jn (Tamil Nadu, outside
## the Kerala idiom), Viranialur's open shelters, the closed Tirunettur and the
## ERS depot workshop.
const KEEP_MODEL := ["NCJ","VRLR","TNU","ERS_WORKSHOP"]
const Regions := preload("res://game/scenery_regions.gd")
const Drips := preload("res://game/weather_drip_edges.gd")

## Southern Railway's Tamil Nadu stations on the Palakkad line (Ettimadai to
## Coimbatore): the same plan and colours, but "Madras terrace" flat roofs behind
## a plastered parapet and a flat porch with a raised pediment for the clock,
## instead of Kerala's Mangalore-tile hips and teak gable (docs/tamil-nadu-look.md).
static func tamil(station: Dictionary) -> bool:
	if preload("res://game/tamil_towns.gd").OFF:return false
	if str(station.get("state",""))!="TN":return false
	var at=station.get("origin",null)
	if not (at is Vector3):return false
	return Regions.tamil_nadu(at.x,at.z)>.5

static func make_materials() -> Dictionary:
	var m:=ShaderMaterial.new()
	m.shader=load("res://game/shaders/kerala_station_building.gdshader")
	m.set_shader_parameter("wall_albedo",load(PH%["plastered_wall","plastered_wall","diff"]))
	m.set_shader_parameter("wall_normal",load(PH%["plastered_wall","plastered_wall","nor_gl"]))
	m.set_shader_parameter("roof_albedo",load(PH%["roof_tiles","roof_tiles","diff"]))
	m.set_shader_parameter("roof_normal",load(PH%["roof_tiles","roof_tiles","nor_gl"]))
	m.set_shader_parameter("roof_rough",load(PH%["roof_tiles","roof_tiles","rough"]))
	return {station_building=m,station_building_floor=m,station_building_roof=m,station_light_lid=m}

static func replaces(code: String) -> bool:
	if OS.get_environment("TRAIN_GAME_IMPORTED_STATIONS")=="1":return false # GPU comparisons only
	return not code in KEEP_MODEL

## A junction cabin (Shoranur 'A'/'B', Ernakulam 'C'/'D'): a block station with no
## platforms. The layout marks it `cabin`; its name says so as well.
static func is_cabin(station: Dictionary) -> bool:
	if bool(station.get("cabin",false)):return true
	return not bool(station.get("passenger_open",true)) and str(station.get("name","")).to_lower().ends_with("cabin")

static func style(station: Dictionary,id: String="") -> String:
	if is_cabin(station):return "cabin"
	if id=="TVC" or (id=="" and station.code=="TVC"):return "heritage"
	if id=="ERS_EAST":return "large"
	# A further line's stations name their class (docs/rest-of-map.md, `class`).
	if id=="" and str(station.get("class","")) in ["halt","roadside","large","heritage"]:return str(station["class"])
	if station.get("major",false):return "large"
	if station.get("through_halt",false):return "halt"
	return "roadside"

## Building envelope (along the platform, across) for a plan; `source` is the
## imported assembly's footprint, Vector2.ZERO for a station without one.
static func envelope(station: Dictionary,id: String,source: Vector2) -> Vector2:
	var kind:=style(station,id)
	var depth: float=_depth(kind)
	match kind:
		"cabin":return Vector2(7.6,5.4)
		"heritage":return Vector2(clampf(source.x-30,90,170),depth)
		"large":
			if id=="ERS_EAST":return Vector2(60,depth)
			return Vector2(clampf(source.x-4,64,118) if source.x>0 else 84.0,depth)
		"halt":return Vector2(clampf(source.x,12,18) if source.x>0 else 14.0,depth)
	var long: float=36.0 if station.get("platform_tracks",[]).size()>=3 else 28.0
	return Vector2(clampf(source.x-2,26,46) if source.x>0 else long,depth)

## Total depth: platform veranda + rooms + entrance porch.
static func _depth(kind: String) -> float:
	match kind:
		"heritage":return 16.0+4.0
		"large":return 15.0+6.5
		"halt":return 2.4+6.0+2.8
	return 2.4+9.0+4.2

## Draws every replaced building of a station into `batch` (chunk-local frame).
static func build(batch,geo,world: RailWorld,station: Dictionary,origin: Vector3,root: Node3D) -> void:
	var road: String=station.platform_tracks[0]
	var floor_y: float=world.graph.position(road,preload("res://sim/berth_clearance.gd").heart(world.graph.edges[road])).y+1.26
	for plan: Dictionary in preload("res://game/station_building_places.gd").plans(world,station):
		if not replaces(plan.id):continue
		var p: Vector3=plan.building-origin
		preload("res://game/geographic_station_foundation.gd").draw(batch,geo,p,plan.basis,plan.footprint,origin)
		var d:=Drawer.new(batch,Transform3D(plan.basis,p))
		var plinth: float=clampf(floor_y-plan.building.y,.45,2.2)
		draw_building(d,root,station,style(station,plan.id),plan.footprint,plinth,hash(plan.id))
		# Rain off the eaves and hip corners (game/weather_drip_edges.gd), in route metres.
		for drip: Array in d.drips:
			Drips.add("building:"+String(station.code)+":"+String(plan.id),drip[0]+origin,drip[1]+origin,drip[2],drip[3],drip[4])

## The building in its own frame: x along the platform, y up from the ground,
## z towards the tracks; the back (+z) stands at footprint.y/2.
static func draw_building(d: Drawer,root: Node3D,station: Dictionary,kind: String,footprint: Vector2,plinth: float,seed_value: int) -> void:
	var length: float=footprint.x
	var back: float=footprint.y*.5
	var front: float=-footprint.y*.5
	var wall: Color=OCHRE if seed_value%3==0 else CREAM
	# (The wall to the platform: at the back of a large building, behind the veranda of a small one.)
	if kind!="cabin":d.cover=Vector2(back-(0.0 if kind in ["large","heritage"] else 2.4)-.05,plinth)
	match kind:
		"heritage":_heritage(d,root,station,length,back,front,plinth)
		"large":_large(d,root,station,length,back,front,plinth,wall)
		"halt":_simple(d,root,station,length,back,front,plinth,wall,3.5,2.4,2.8,6.0)
		"cabin":_cabin(d,root,station,length,back,front,plinth,wall)
		_:_simple(d,root,station,length,back,front,plinth,wall,4.2,2.4,4.2,10.0)

# --- building types -----------------------------------------------------------

## Single-storey booking office: platform veranda, tiled hipped roof, gabled porch.
static func _simple(d: Drawer,root: Node3D,station: Dictionary,length: float,back: float,front: float,f: float,wall: Color,height: float,veranda: float,porch: float,porch_width: float) -> void:
	var zb: float=back-veranda
	var zf: float=front+porch
	var x0: float=-length*.5;var x1: float=length*.5
	_plinth(d,x0,x1,zf,back,f)
	_block(d,x0,x1,zf,zb,f,height,wall)
	var pitch:=.58
	var tn:=tamil(station)
	if tn:_terrace(d,x0,x1,zf,zb,f+height,wall)
	else:_hip_roof(d,x0-.8,x1+.8,zf-.8,zb+.3,f+height,pitch)
	_veranda(d,x0,x1,zb,back,f,height,wall,tn)
	# Front: entrance in the middle, arched windows either side.
	var bays:=_bays(length,3.3)
	for x in bays:
		if absf(x)<porch_width*.5+.4:continue
		_window(d,Vector3(x,f+.95,zf),Vector3.RIGHT,Vector3.FORWARD,1.15,1.55)
	_door(d,Vector3(0,f,zf),Vector3.RIGHT,Vector3.FORWARD,1.8,2.7,true)
	# Back: doors to the platform alternate with windows.
	var i:=0
	# The way in from the platform: glazed double doors in the middle.
	_door(d,Vector3(0,f,zb),Vector3.LEFT,Vector3.BACK,1.8,2.7,true)
	for x in bays:
		if absf(x)<1.8:continue
		if i%2==0:_door(d,Vector3(x,f,zb),Vector3.LEFT,Vector3.BACK,1.3,2.5,false)
		else:_window(d,Vector3(x,f+.95,zb),Vector3.LEFT,Vector3.BACK,1.15,1.55)
		i+=1
	for side in [-1.0,1.0]:
		var depth: float=zb-zf
		if depth>5.0:
			_window(d,Vector3(side*length*.5,f+.95,(zf+zb)*.5),Vector3(0,0,side),Vector3(side,0,0),1.1,1.5)
	_porch(d,root,station,0.0,porch_width,zf,front,f,2.7 if porch_width<7.0 else 2.9,wall,porch_width>7.0)

## Two-storey centre with the booking hall behind a large porch; tiled wings.
static func _large(d: Drawer,root: Node3D,station: Dictionary,length: float,back: float,front: float,f: float,wall: Color) -> void:
	var porch:=6.5
	var zf: float=front+porch
	var zb: float=back
	var centre: float=minf(26.0,length*.36)
	var h:=4.6
	var x0: float=-length*.5;var x1: float=length*.5
	var tn:=tamil(station)
	_plinth(d,x0,x1,zf,zb,f)
	# Wings, then the taller centre over them.
	for side in [-1.0,1.0]:
		var a: float=side*centre*.5;var b: float=side*length*.5
		_block(d,minf(a,b),maxf(a,b),zf+.6,zb,f,h,wall)
		if tn:_terrace(d,minf(a,b),maxf(a,b),zf+.6,zb,f+h,wall)
		else:_hip_roof(d,minf(a,b)-(.8 if side<0 else 0.0),maxf(a,b)+(.8 if side>0 else 0.0),zf-.2,zb+.8,f+h,.58)
		for x in _bays(absf(b-a)-1.0,3.4):
			var at: float=(a+b)*.5+x
			_window(d,Vector3(at,f+1.0,zf+.6),Vector3.RIGHT,Vector3.FORWARD,1.2,1.7)
			_window(d,Vector3(at,f+1.0,zb),Vector3.LEFT,Vector3.BACK,1.2,1.7)
		_window(d,Vector3(b,f+1.0,(zf+zb)*.5),Vector3(0,0,side),Vector3(side,0,0),1.2,1.7)
	_block(d,-centre*.5,centre*.5,zf,zb,f,h*2,wall)
	d.box(Vector3(0,f+h+.12,zf-.06),Vector3(centre+.2,.26,.2),WHITE,TRIM)
	if tn:_terrace(d,-centre*.5,centre*.5,zf,zb,f+h*2,wall,1.4)
	else:_hip_roof(d,-centre*.5-.9,centre*.5+.9,zf-.9,zb+.9,f+h*2,.58)
	for x in _bays(centre-2.0,3.4):
		_window(d,Vector3(x,f+h+.9,zf),Vector3.RIGHT,Vector3.FORWARD,1.2,1.8)
		_window(d,Vector3(x,f+h+.9,zb),Vector3.LEFT,Vector3.BACK,1.2,1.8)
		if absf(x)>6.5:_window(d,Vector3(x,f+1.0,zf),Vector3.RIGHT,Vector3.FORWARD,1.2,1.7)
		if absf(x)>2.0:_door(d,Vector3(x,f,zb),Vector3.LEFT,Vector3.BACK,1.6,2.8,false)
	for x in [-4.0,0.0,4.0]:_door(d,Vector3(x,f,zf),Vector3.RIGHT,Vector3.FORWARD,2.2,3.2,true)
	_door(d,Vector3(0,f,zb),Vector3.LEFT,Vector3.BACK,2.4,3.2,true)
	_porch(d,root,station,0.0,14.0,zf,front,f,3.3,wall,true)

## Thiruvananthapuram Central: coursed granite, two storeys, arcade, clock tower.
static func _heritage(d: Drawer,root: Node3D,station: Dictionary,length: float,back: float,front: float,f: float) -> void:
	var zf: float=front+4.0
	var zb: float=back
	var x0: float=-length*.5;var x1: float=length*.5
	var h1:=5.2;var h2:=4.6
	var top: float=f+h1+h2
	_plinth(d,x0,x1,front,zb,f,GRANITE.darkened(.25))
	d.box(Vector3(0,(f+top)*.5,(zf+zb)*.5),Vector3(length,top-f,zb-zf),GRANITE,STONE,true)
	_parapet(d,x0,x1,zf,zb,top)
	# Low tiled roofs behind the parapets.
	for side in [-1.0,1.0]:
		_hip_roof(d,minf(side*10.6,side*(length*.5-10.6)),maxf(side*10.6,side*(length*.5-10.6)),zf+.5,zb-.5,top+.05,.32)
	for y in [f+h1]:
		for z in [zf,zb]:d.box(Vector3(0,y,z),Vector3(length+.3,.32,.36),COURSE,STONE)
	# Arcade on the forecourt side, arched windows above and to the platform.
	for x in _bays(length-4.0,4.2):
		if absf(x)<11.0:continue
		_arch_opening(d,Vector3(x,f,zf),Vector3.RIGHT,Vector3.FORWARD,2.6,2.6)
		_window(d,Vector3(x,f+h1+.8,zf),Vector3.RIGHT,Vector3.FORWARD,1.4,1.9,PALE)
		_door(d,Vector3(x,f,zb),Vector3.LEFT,Vector3.BACK,1.8,3.2,false)
		_window(d,Vector3(x,f+h1+.8,zb),Vector3.LEFT,Vector3.BACK,1.4,1.9,PALE)
	# End pavilions with tiled hip roofs.
	for side in [-1.0,1.0]:
		var cx: float=side*(length*.5-5.0)
		d.box(Vector3(cx,(f+top+1.6)*.5,(zf+zb)*.5-.8),Vector3(10.2,top+1.6-f,zb-zf+1.6),GRANITE,STONE,true)
		_hip_roof(d,cx-5.8,cx+5.8,zf-2.4,zb+.6,top+1.6,.45)
		_window(d,Vector3(cx,f+h1+.8,zf-1.6),Vector3.RIGHT,Vector3.FORWARD,1.6,2.2,PALE)
		_arch_opening(d,Vector3(cx,f,zf-1.6),Vector3.RIGHT,Vector3.FORWARD,2.8,2.8)
	# Central tower: three arches to the forecourt, the board, the clock.
	var tz: float=zf-4.0
	var tower_top: float=top+5.0
	d.box(Vector3(0,(f+tower_top)*.5,(tz+zb)*.5),Vector3(20.0,tower_top-f,zb-tz),GRANITE,STONE,true)
	_plinth(d,-10.2,10.2,front,tz,f,GRANITE.darkened(.25))
	for x in [-5.5,0.0,5.5]:_arch_opening(d,Vector3(x,f,tz),Vector3.RIGHT,Vector3.FORWARD,3.4 if x==0.0 else 2.8,3.4)
	for x in [-6.0,-2.0,2.0,6.0]:_window(d,Vector3(x,f+h1+3.4,tz),Vector3.RIGHT,Vector3.FORWARD,1.2,1.7,PALE)
	_steps(d,-7.0,7.0,front,f)
	_arch_opening(d,Vector3(0,f,zb),Vector3.LEFT,Vector3.BACK,3.4,3.4)
	_board(d,root,station,Vector3(0,f+h1+1.2,tz),Vector3.RIGHT,Vector3.FORWARD,15.0,1.7)
	_clock(d,Vector3(0,tower_top-1.6,tz),Vector3.FORWARD,1.0)
	_parapet(d,-10.0,10.0,tz,zb,tower_top)
	_hip_roof(d,-6.0,6.0,tz+2.0,zb-2.0,tower_top+.9,.55)
	d.box(Vector3(0,tower_top+.45,(tz+zb)*.5),Vector3(12.4,.9,zb-tz-3.6),GRANITE,STONE,true)

## A two-storey signal cabin: rendered ground floor (the relay and battery room)
## on a maroon plinth, the glazed operating floor over it with a balcony to the
## tracks (+z), a tiled hipped roof, and the cabin's name board on the track side.
static func _cabin(d: Drawer,root: Node3D,station: Dictionary,length: float,back: float,front: float,f: float,wall: Color) -> void:
	var x0: float=-length*.5;var x1: float=length*.5
	var z0: float=front;var z1: float=back-1.2
	var low:=minf(f,.6)
	_plinth(d,x0,x1,z0,z1,low)
	var g:=3.3
	_block(d,x0,x1,z0,z1,low,g,wall)
	for x in [x0+1.6,x1-1.6]:
		_window(d,Vector3(x,low+1.0,z0),Vector3.RIGHT,Vector3.FORWARD,.9,1.2)
	_door(d,Vector3(0,low,z0),Vector3.RIGHT,Vector3.FORWARD,1.1,2.4,false)
	# Outside stair up the end wall to the operating floor.
	for k in 14:
		var t:=float(k)/14.0
		d.box(Vector3(x1+.6,low+t*g+.1,z0+.6+t*(z1-z0-1.2)),Vector3(1.0,.2,.32),FLOOR_GREY,FLOOR)
	# Operating floor: corner posts, sill wall, glazing all round, a deep cornice.
	var y0:=low+g
	var h:=2.9
	d.box(Vector3(0,y0+.08,(z0+z1)*.5+.6),Vector3(length+.2,.16,z1-z0+1.2),FLOOR_GREY,FLOOR)
	d.box(Vector3(0,y0+.5,(z0+z1)*.5),Vector3(length,.9,z1-z0),wall,WALL,true)
	for x in [x0,x1]:
		for z in [z0,z1]:d.box(Vector3(x,y0+h*.5,z),Vector3(.3,h,.3),WHITE,TRIM,true)
	d.quad(Vector3(x0,y0+1.0,z1+.01),Vector3(x1,y0+1.0,z1+.01),Vector3(x1,y0+h-.3,z1+.01),Vector3(x0,y0+h-.3,z1+.01),Vector3.BACK,DARK,GLASS)
	d.quad(Vector3(x1,y0+1.0,z0-.01),Vector3(x0,y0+1.0,z0-.01),Vector3(x0,y0+h-.3,z0-.01),Vector3(x1,y0+h-.3,z0-.01),Vector3.FORWARD,DARK,GLASS)
	for sx in [-1.0,1.0]:
		var ex: float=sx*(length*.5+.01)
		d.quad(Vector3(ex,y0+1.0,z0),Vector3(ex,y0+1.0,z1),Vector3(ex,y0+h-.3,z1),Vector3(ex,y0+h-.3,z0),Vector3(sx,0,0),DARK,GLASS)
	d.box(Vector3(0,y0+h-.15,(z0+z1)*.5),Vector3(length,.3,z1-z0),wall,WALL,true)
	for x in _bays(length-.6,1.2):
		d.box(Vector3(x,y0+1.0+(h-1.3)*.5,z1+.03),Vector3(.07,h-1.3,.05),WHITE,TRIM)
		d.box(Vector3(x,y0+1.0+(h-1.3)*.5,z0-.03),Vector3(.07,h-1.3,.05),WHITE,TRIM)
	# Balcony to the tracks with a railing.
	d.box(Vector3(0,y0+1.0,z1+.6),Vector3(length,.05,.05),WHITE,TRIM)
	for x in _bays(length,1.0):d.box(Vector3(x,y0+.55,z1+1.15),Vector3(.05,.9,.05),WHITE,TRIM)
	d.box(Vector3(0,y0+1.0,z1+1.15),Vector3(length,.06,.06),WHITE,TRIM)
	_hip_roof(d,x0-.7,x1+.7,z0-.7,z1+1.4,y0+h,.5)
	# The name board on the track side, under the eaves of the relay room.
	_board(d,root,station,Vector3(0,low+g-.55,z1),Vector3.LEFT,Vector3.BACK,minf(length-.6,5.6),.62)

# --- parts ------------------------------------------------------------------

static func _bays(length: float,pitch: float) -> Array:
	var count:=maxi(1,floori(length/pitch))
	var out:=[]
	for i in count:out.append((i-(count-1)*.5)*pitch)
	return out

## Raised floor: maroon plinth, white cap, floor slab.
static func _plinth(d: Drawer,x0: float,x1: float,z0: float,z1: float,f: float,colour: Color=MAROON) -> void:
	d.kind=FLOOR_KIND
	d.box(Vector3((x0+x1)*.5,f*.5-.05,(z0+z1)*.5),Vector3(x1-x0,f+.1,z1-z0),colour,TRIM)
	d.box(Vector3((x0+x1)*.5,f-.04,(z0+z1)*.5),Vector3(x1-x0+.16,.1,z1-z0+.16),FLOOR_GREY,FLOOR)
	d.kind=KIND

## The rooms: plastered walls, a maroon dado and a white cornice.
static func _block(d: Drawer,x0: float,x1: float,z0: float,z1: float,f: float,height: float,wall: Color) -> void:
	d.box(Vector3((x0+x1)*.5,f+height*.5,(z0+z1)*.5),Vector3(x1-x0,height,z1-z0),wall,WALL,true)
	d.box(Vector3((x0+x1)*.5,f+.45,(z0+z1)*.5),Vector3(x1-x0+.06,.9,z1-z0+.06),MAROON,TRIM,true)
	d.box(Vector3((x0+x1)*.5,f+height-.15,(z0+z1)*.5),Vector3(x1-x0+.24,.3,z1-z0+.24),WHITE,TRIM,true)
	for x in [x0,x1]:
		for z in [z0,z1]:d.box(Vector3(x,f+height*.5,z),Vector3(.5,height,.5),WHITE,TRIM,true)

## Platform veranda: posts on the platform's rear edge and a tiled lean-to roof.
static func _veranda(d: Drawer,x0: float,x1: float,zb: float,back: float,f: float,height: float,wall: Color,tn: bool=false) -> void:
	var low: float=f+3.05
	var high: float=f+height-.35
	for x in _bays(x1-x0-.6,3.3)+[x0+.3,x1-.3]:
		d.box(Vector3(x,(f+low)*.5,back-.25),Vector3(.32,low-f,.32),wall,WALL,true)
		d.box(Vector3(x,f+.3,back-.25),Vector3(.4,.6,.4),MAROON,TRIM,true)
	_lid(d,x0-.3,x1+.3,zb,back+.35,maxf(low+.23,high))
	d.kind=ROOF_KIND
	if tn:
		# A flat RCC slab on the posts, with a plastered fascia.
		d.box(Vector3(0,low+.08,(zb+back+.35)*.5),Vector3(x1-x0+.6,.18,back+.35-zb),Color(.60,.58,.54),FLOOR)
		d.box(Vector3(0,low+.02,back+.30),Vector3(x1-x0+.7,.42,.14),wall,WALL,true)
		d.kind=KIND
		return
	d.box(Vector3(0,low-.12,back-.25),Vector3(x1-x0,.24,.3),TEAK,WOOD)
	d.ground=f
	_lean_to(d,x0-.3,x1+.3,zb,back+.35,high,low-.05)
	d.ground=0.0
	d.kind=KIND

## What the bounced light has in place of a roof that ends at `top`: a flat sheet, never in the picture and with no shadow, at the next height
## where a row of light probes stands (every 4/3 m near the eye, every 8/3 m beyond 16 m). With the roof itself in, the row above
## it stood in the open and lit the wall below it: a pale band with a hard edge under the roof, .3 to 1.2 m high by the
## roof's height in the rows (docs/performance.md).
static func _lid(d: Drawer,x0: float,x1: float,z0: float,z1: float,top: float) -> void:
	var base: float=d.xf.origin.y
	var y: float=ceilf((base+top+.05)/LID_ROW)*LID_ROW+.12-base
	d.kind=LID_KIND
	var a:=Vector3(x0,y,z0);var b:=Vector3(x1,y,z0);var c:=Vector3(x1,y,z1);var e:=Vector3(x0,y,z1)
	d.quad(a,b,c,e,Vector3.UP,SOFFIT,WOOD)
	d.quad(e,c,b,a,Vector3.DOWN,SOFFIT,WOOD)
	d.kind=KIND

static func _lean_to(d: Drawer,x0: float,x1: float,z0: float,z1: float,y0: float,y1: float) -> void:
	var a:=Vector3(x0,y0,z0);var b:=Vector3(x1,y0,z0);var c:=Vector3(x1,y1,z1);var e:=Vector3(x0,y1,z1)
	_roof_plane(d,e,c,b,a)
	d.beam(e,c,.06,.26,TEAK,WOOD)

## A gabled porch on columns: teak gable with the clock, yellow board on the beam.
static func _porch(d: Drawer,root: Node3D,station: Dictionary,cx: float,width: float,zf: float,front: float,f: float,clear: float,wall: Color,clock: bool) -> void:
	var zp: float=front+.35
	_plinth(d,cx-width*.5,cx+width*.5,zp,zf,f)
	var board_h: float=1.05 if width<7 else (1.35 if width<12 else 1.8)
	var beam_bottom: float=f+clear
	var eave: float=beam_bottom+board_h+.35
	for x in [cx-width*.5+.3,cx+width*.5-.3]:
		for z in [zp+.3,zf-.2]:
			d.box(Vector3(x,(f+beam_bottom)*.5,z),Vector3(.5,beam_bottom-f,.5),wall,WALL,true)
			d.box(Vector3(x,f+.35,z),Vector3(.62,.7,.62),MAROON,TRIM,true)
			d.box(Vector3(x,beam_bottom-.12,z),Vector3(.64,.24,.64),WHITE,TRIM,true)
	if width>=12:
		for x in [cx-width*.18,cx+width*.18]:
			d.box(Vector3(x,(f+beam_bottom)*.5,zp+.3),Vector3(.5,beam_bottom-f,.5),wall,WALL,true)
	_lid(d,cx-width*.5,cx+width*.5,zp,zf,eave)
	d.kind=ROOF_KIND
	# Deep beam round the porch carries the board.
	d.box(Vector3(cx,(beam_bottom+eave)*.5,zp+.2),Vector3(width,eave-beam_bottom,.4),WHITE,TRIM,true)
	for x in [cx-width*.5+.2,cx+width*.5-.2]:
		d.box(Vector3(x,(beam_bottom+eave)*.5,(zp+zf)*.5),Vector3(.4,eave-beam_bottom,zf-zp),WHITE,TRIM,true)
	d.box(Vector3(cx,beam_bottom+.02,(zp+zf)*.5),Vector3(width-.4,.06,zf-zp),SOFFIT,WOOD)
	_board(d,root,station,Vector3(cx,(beam_bottom+eave)*.5,zp),Vector3.RIGHT,Vector3.FORWARD,width-.7,board_h)
	d.kind=KIND
	_steps(d,cx-width*.5+.6,cx+width*.5-.6,zp,f)
	d.kind=ROOF_KIND
	if tamil(station):
		_flat_porch(d,cx,width,zp,zf,eave,wall,clock)
		d.kind=KIND
		return
	# Gable roof, ridge running back into the main roof.
	var over:=.7
	var half: float=width*.5+over
	var pitch:=.62
	var ridge: float=eave+half*pitch
	var z_front: float=zp-.5
	var z_back: float=zf+1.2
	var left_e:=Vector3(cx-half,eave,z_front);var left_b:=Vector3(cx-half,eave,z_back)
	var right_e:=Vector3(cx+half,eave,z_front);var right_b:=Vector3(cx+half,eave,z_back)
	var top_f:=Vector3(cx,ridge,z_front);var top_b:=Vector3(cx,ridge,z_back)
	_roof_plane(d,left_e,left_b,top_b,top_f,true)
	_roof_plane(d,right_b,right_e,top_f,top_b,true)
	d.beam(top_f+Vector3.UP*.08,top_b+Vector3.UP*.08,.26,.18,Color(.55,.30,.20),TILE)
	# Back gable wall where the porch roof rises out of the main roof.
	d.tri(Vector3(cx-half,eave,z_back),Vector3(cx+half,eave,z_back),Vector3(cx,ridge,z_back),Vector3.BACK,wall,WALL)
	# The mukhappu: teak boarding in the gable, barge boards and a finial.
	var g0:=Vector3(cx-width*.5,eave,zp-.25);var g1:=Vector3(cx+width*.5,eave,zp-.25)
	var g2:=Vector3(cx,eave+width*.5*pitch,zp-.25)
	d.tri(g0,g1,g2,Vector3.FORWARD,TEAK,WOOD)
	for i in range(1,4):
		var y: float=eave+width*.5*pitch*i/4.0
		var w: float=width*(1.0-float(i)/4.0)
		d.box(Vector3(cx,y,zp-.3),Vector3(w,.07,.06),Color(.20,.11,.06),WOOD)
	d.beam(left_e+Vector3(0,.05,0),top_f+Vector3(0,.05,0),.32,.12,Color(.22,.12,.06),WOOD)
	d.beam(right_e+Vector3(0,.05,0),top_f+Vector3(0,.05,0),.32,.12,Color(.22,.12,.06),WOOD)
	d.box(top_f+Vector3(0,.45,.05),Vector3(.14,.9,.14),Color(.72,.56,.22),METAL)
	if clock:_clock(d,Vector3(cx,eave+width*.5*pitch*.38,zp-.32),Vector3.FORWARD,minf(.75,width*.06))
	d.kind=KIND

## Steps from the forecourt up to the floor along the front edge z0.
static func _steps(d: Drawer,x0: float,x1: float,z0: float,f: float) -> void:
	var count:=clampi(ceili(f/.17),1,12)
	var rise: float=f/count
	for i in count:
		var top: float=f-(i+1)*rise
		if top<=.02:break
		d.box(Vector3((x0+x1)*.5,top*.5,z0-.15-i*.3),Vector3(x1-x0,top,.3),FLOOR_GREY,FLOOR)

## Madras terrace roof over the walls x0..x1, z0..z1 at height y: a flat slab with a
## plastered parapet in the wall colour, a white coping and rain spouts.
static func _terrace(d: Drawer,x0: float,x1: float,z0: float,z1: float,y: float,wall: Color,parapet: float=.95) -> void:
	d.box(Vector3((x0+x1)*.5,y+.11,(z0+z1)*.5),Vector3(x1-x0+.3,.22,z1-z0+.3),Color(.86,.84,.78),TRIM,true)
	d.box(Vector3((x0+x1)*.5,y+.24,(z0+z1)*.5),Vector3(x1-x0-.2,.04,z1-z0-.2),Color(.50,.47,.43),FLOOR)
	var t:=.22
	for side in [[Vector3((x0+x1)*.5,0,z0),Vector3(x1-x0,0,t)],[Vector3((x0+x1)*.5,0,z1),Vector3(x1-x0,0,t)],
			[Vector3(x0,0,(z0+z1)*.5),Vector3(t,0,z1-z0)],[Vector3(x1,0,(z0+z1)*.5),Vector3(t,0,z1-z0)]]:
		var c: Vector3=side[0];var s: Vector3=side[1]
		d.box(Vector3(c.x,y+.22+parapet*.5,c.z),Vector3(s.x,parapet,s.z),wall,WALL,true)
		d.box(Vector3(c.x,y+.22+parapet+.05,c.z),Vector3(s.x+.1,.1,s.z+.1),WHITE,TRIM,true)
	# Rain spouts through the parapet on the long sides.
	for x in _bays(x1-x0-2.0,7.0):
		for z in [z0-.25,z1+.25]:
			d.box(Vector3((x0+x1)*.5+x,y+.30,z),Vector3(.14,.12,.5),Color(.30,.30,.30),METAL)

## The Tamil Nadu porch: a flat slab over the posts, a parapet and a stepped
## pediment in the middle carrying the clock (Southern Railway TN stations).
static func _flat_porch(d: Drawer,cx: float,width: float,zp: float,zf: float,eave: float,wall: Color,clock: bool) -> void:
	d.box(Vector3(cx,eave+.1,(zp+zf)*.5-.15),Vector3(width+.4,.2,zf-zp+.3),Color(.86,.84,.78),TRIM,true)
	var top: float=eave+.2
	d.box(Vector3(cx,top+.4,zp-.2),Vector3(width+.4,.8,.2),wall,WALL,true)
	d.box(Vector3(cx,top+.85,zp-.2),Vector3(width+.5,.1,.3),WHITE,TRIM,true)
	for side in [-1.0,1.0]:
		d.box(Vector3(cx+side*(width*.5+.1),top+.4,(zp+zf)*.5),Vector3(.2,.8,zf-zp),wall,WALL,true)
	var pw: float=minf(width*.42,5.0)
	var ph: float=1.5 if clock else 1.0
	d.box(Vector3(cx,top+.8+ph*.5,zp-.2),Vector3(pw,ph,.3),wall,WALL,true)
	d.box(Vector3(cx,top+.8+ph+.06,zp-.2),Vector3(pw+.2,.12,.4),WHITE,TRIM,true)
	d.box(Vector3(cx,top+.8+ph+.35,zp-.2),Vector3(pw*.45,.5,.3),wall,WALL,true)
	d.box(Vector3(cx,top+.8+ph+.62,zp-.2),Vector3(pw*.45+.16,.08,.38),WHITE,TRIM,true)
	if clock:_clock(d,Vector3(cx,top+.8+ph*.5,zp-.36),Vector3.FORWARD,minf(.6,ph*.38))

static func _parapet(d: Drawer,x0: float,x1: float,z0: float,z1: float,top: float) -> void:
	d.box(Vector3((x0+x1)*.5,top+.03,(z0+z1)*.5),Vector3(x1-x0-.2,.04,z1-z0-.2),Color(.36,.35,.33),FLOOR)
	for pair in [[Vector3((x0+x1)*.5,0,z0),Vector3(x1-x0,0,.35)],[Vector3((x0+x1)*.5,0,z1),Vector3(x1-x0,0,.35)],
			[Vector3(x0,0,(z0+z1)*.5),Vector3(.35,0,z1-z0)],[Vector3(x1,0,(z0+z1)*.5),Vector3(.35,0,z1-z0)]]:
		var c: Vector3=pair[0];var s: Vector3=pair[1]
		d.box(Vector3(c.x,top+.55,c.z),Vector3(s.x,1.1,s.z),GRANITE,STONE,true)
		d.box(Vector3(c.x,top+1.15,c.z),Vector3(s.x+.12,.14,s.z+.12),COURSE,STONE,true)

## Hipped roof over the eave rectangle, Mangalore tiles, teak fascia, soffit.
static func _hip_roof(d: Drawer,x0: float,x1: float,z0: float,z1: float,y: float,pitch: float) -> void:
	d.kind=ROOF_KIND
	var w: float=x1-x0;var depth: float=z1-z0
	var run: float=minf(w,depth)*.5
	var rise: float=run*pitch
	var zc: float=(z0+z1)*.5;var xc: float=(x0+x1)*.5
	var a:=Vector3(x0,y,z0);var b:=Vector3(x1,y,z0);var c:=Vector3(x1,y,z1);var e:=Vector3(x0,y,z1)
	var r0:=Vector3(x0+run,y+rise,zc) if w>=depth else Vector3(xc,y+rise,z0+run)
	var r1:=Vector3(x1-run,y+rise,zc) if w>=depth else Vector3(xc,y+rise,z1-run)
	if w>=depth:
		_roof_plane(d,a,b,r1,r0)
		_roof_plane(d,c,e,r0,r1)
		_roof_tri(d,e,a,r0)
		_roof_tri(d,b,c,r1)
	else:
		_roof_plane(d,b,c,r1,r0)
		_roof_plane(d,e,a,r0,r1)
		_roof_tri(d,a,b,r0)
		_roof_tri(d,c,e,r1)
	var ridge_colour:=Color(.55,.30,.20)
	if r0.distance_to(r1)>.1:d.beam(r0+Vector3.UP*.07,r1+Vector3.UP*.07,.24,.16,ridge_colour,TILE)
	for pair in [[a,r0],[e,r0 if w>=depth else r1],[b,r1 if w>=depth else r0],[c,r1]]:
		d.beam(pair[0]+Vector3.UP*.06,pair[1]+Vector3.UP*.06,.2,.12,ridge_colour,TILE)
	for pair in [[a,b],[b,c],[c,e],[e,a]]:
		d.beam(pair[0]-Vector3.UP*.08,pair[1]-Vector3.UP*.08,.05,.24,TEAK,WOOD)
	d.kind=KIND

## A tiled plane eave(a,b) to ridge(c,e), with its soffit underneath. UV: metres
## along the eave and down the slope.
static func _roof_plane(d: Drawer,a: Vector3,b: Vector3,c: Vector3,e: Vector3,_gable: bool=false) -> void:
	var along: Vector3=(b-a).normalized()
	var n: Vector3=(b-a).cross(e-a).normalized()
	if n.y<0:n=-n
	var down: Vector3=n.cross(along).normalized()
	if down.y>0:down=-down
	var uv:=[]
	for p in [a,b,c,e]:uv.append(Vector2((p-a).dot(along),-(p-a).dot(down)))
	d.quad(a,b,c,e,n,TILE_PAINT,TILE,uv)
	var o: Vector3=-n*.06
	d.quad(a+o,b+o,c+o,e+o,-n,SOFFIT,WOOD,uv)
	d.eave(a,b,down)

static func _roof_tri(d: Drawer,a: Vector3,b: Vector3,top: Vector3) -> void:
	var along: Vector3=(b-a).normalized()
	var n: Vector3=(b-a).cross(top-a).normalized()
	if n.y<0:n=-n
	var down: Vector3=n.cross(along).normalized()
	if down.y>0:down=-down
	var uv:=[]
	for p in [a,b,top]:uv.append(Vector2((p-a).dot(along),-(p-a).dot(down)))
	d.tri(a,b,top,n,TILE_PAINT,TILE,uv)
	var o: Vector3=-n*.06
	d.tri(a+o,b+o,top+o,-n,SOFFIT,WOOD,uv)
	d.eave(a,b,down)

## Arched window on a wall: `at` is the sill centre on the wall face, `along` runs
## across the wall, `out` points out of it.
static func _window(d: Drawer,at: Vector3,along: Vector3,out: Vector3,width: float,rect: float,surround: Color=WHITE) -> void:
	var r: float=width*.5
	var face: Vector3=at+out*.045 # (clear of the dado, which stands .03 off the wall)
	var spring: Vector3=face+Vector3.UP*rect
	d.quad(face-along*r,face+along*r,spring+along*r,spring-along*r,out,DARK,GLASS)
	_fan(d,spring,along,out,r,DARK,GLASS)
	# Glazing bars: a mullion, a transom and the fanlight's spokes.
	var bar:=face+out*.012
	d.quad(bar-along*.025,bar+along*.025,bar+along*.025+Vector3.UP*(rect+r),bar-along*.025+Vector3.UP*(rect+r),out,Color(.85,.84,.80),TRIM)
	for y in [rect*.5,rect]:
		var p: Vector3=bar+Vector3.UP*y
		d.quad(p-along*r-Vector3.UP*.025,p+along*r-Vector3.UP*.025,p+along*r+Vector3.UP*.025,p-along*r+Vector3.UP*.025,out,Color(.85,.84,.80),TRIM)
	# Surround: jambs, sill, arch band.
	for s in [-1.0,1.0]:
		d.slab(at+along*s*(r+.08)+Vector3.UP*rect*.5+out*.05,along,out,.16,rect,.1,surround,TRIM)
	d.slab(at+Vector3.UP*-.06+out*.1,along,out,width+.36,.12,.2,surround,TRIM)
	_ring(d,at+Vector3.UP*rect+out*.07,along,out,r,r+.16,surround,TRIM)

## Door: timber leaves (or a glazed, lit entrance) in a white architrave.
static func _door(d: Drawer,at: Vector3,along: Vector3,out: Vector3,width: float,height: float,entrance: bool) -> void:
	var r: float=width*.5
	var face: Vector3=at+out*.045 # (clear of the dado, which stands .03 off the wall)
	var rect: float=height-r
	var colour: Color=Color(.12,.14,.14) if entrance else Color(.20,.30,.24)
	var category: int=GLASS if entrance else WOOD
	d.quad(face-along*r,face+along*r,face+along*r+Vector3.UP*rect,face-along*r+Vector3.UP*rect,out,colour,category)
	_fan(d,face+Vector3.UP*rect,along,out,r,DARK,GLASS)
	if not entrance:
		var split:=face+out*.01
		d.quad(split-along*.03,split+along*.03,split+along*.03+Vector3.UP*rect,split-along*.03+Vector3.UP*rect,out,Color(.10,.14,.11),WOOD)
	for s in [-1.0,1.0]:
		d.slab(at+along*s*(r+.09)+Vector3.UP*rect*.5+out*.05,along,out,.18,rect,.1,WHITE,TRIM)
	_ring(d,at+Vector3.UP*rect+out*.07,along,out,r,r+.18,WHITE,TRIM)

## Open arch of an arcade: a dark recess in a pale stone surround.
static func _arch_opening(d: Drawer,at: Vector3,along: Vector3,out: Vector3,width: float,rect: float) -> void:
	var r: float=width*.5
	var face: Vector3=at+out*.045 # (clear of the dado, which stands .03 off the wall)
	d.quad(face-along*r,face+along*r,face+along*r+Vector3.UP*rect,face-along*r+Vector3.UP*rect,out,Color(.14,.13,.11),GLASS)
	_fan(d,face+Vector3.UP*rect,along,out,r,Color(.14,.13,.11),GLASS)
	for s in [-1.0,1.0]:
		d.slab(at+along*s*(r+.14)+Vector3.UP*rect*.5+out*.06,along,out,.28,rect,.12,PALE,TRIM)
	_ring(d,at+Vector3.UP*rect+out*.08,along,out,r,r+.3,PALE,TRIM)
	d.slab(at+Vector3.UP*(rect+r+.42)+out*.08,along,out,.36,.5,.14,PALE,TRIM)

static func _fan(d: Drawer,centre: Vector3,along: Vector3,out: Vector3,r: float,colour: Color,category: int) -> void:
	var steps:=7
	for i in steps:
		var a0: float=PI*i/steps;var a1: float=PI*(i+1)/steps
		var p0: Vector3=centre+along*cos(a0)*r+Vector3.UP*sin(a0)*r
		var p1: Vector3=centre+along*cos(a1)*r+Vector3.UP*sin(a1)*r
		d.tri(centre,p0,p1,out,colour,category)

static func _ring(d: Drawer,centre: Vector3,along: Vector3,out: Vector3,inner: float,outer: float,colour: Color,category: int) -> void:
	var steps:=7
	for i in steps:
		var a0: float=PI*i/steps;var a1: float=PI*(i+1)/steps
		var u0:=along*cos(a0)+Vector3.UP*sin(a0);var u1:=along*cos(a1)+Vector3.UP*sin(a1)
		d.quad(centre+u0*inner,centre+u1*inner,centre+u1*outer,centre+u0*outer,out,colour,category)

## Station clock: white dial, black rim, hands at ten past ten.
static func _clock(d: Drawer,centre: Vector3,out: Vector3,r: float) -> void:
	var along: Vector3=out.cross(Vector3.UP).normalized()
	var steps:=12
	for i in steps:
		var a0: float=TAU*i/steps;var a1: float=TAU*(i+1)/steps
		var u0:=along*cos(a0)+Vector3.UP*sin(a0);var u1:=along*cos(a1)+Vector3.UP*sin(a1)
		d.tri(centre+out*.04,centre+out*.04+u0*r,centre+out*.04+u1*r,out,Color(.94,.93,.88),PLAIN)
		d.quad(centre+out*.05+u0*r,centre+out*.05+u1*r,centre+out*.05+u1*(r+.1),centre+out*.05+u0*(r+.1),out,DARK,METAL)
	for hand in [[deg_to_rad(60.0),.75],[deg_to_rad(150.0),.55]]:
		var dir: Vector3=along*cos(hand[0])+Vector3.UP*sin(hand[0])
		var side: Vector3=out.cross(dir).normalized()*.035
		var p:=centre+out*.06
		d.quad(p-side,p+side,p+side+dir*r*hand[1],p-side+dir*r*hand[1],out,DARK,PLAIN)

## The big yellow board: black-edged yellow panel, Malayalam/Hindi/English.
static func _board(d: Drawer,root: Node3D,station: Dictionary,centre: Vector3,along: Vector3,out: Vector3,width: float,height: float) -> void:
	d.slab(centre+out*.04,along,out,width+.16,height+.16,.06,Color(.06,.06,.05),PLAIN)
	d.slab(centre+out*.08,along,out,width,height,.03,YELLOW,SIGN)
	if root==null:return
	var Nameboard:=preload("res://game/station_nameboard.gd")
	var rows: Array=Nameboard.lines(station)
	var font: Font=Nameboard.font()
	# Label3D reads towards its +Z: a right-handed frame with +Z out of the board.
	var basis:=Basis(Vector3.UP.cross(out).normalized(),Vector3.UP,out)
	var row_height: float=height*(.37 if rows.size()==3 else .5)
	var step: float=height*(.31 if rows.size()==3 else .42)
	for index in rows.size():
		var label:=Label3D.new()
		label.name="BuildingName_"+str(index)
		Words.put(label,&"font",font);Words.put(label,&"font_size",96);Words.put(label,&"text",rows[index])
		var m: Vector2=Nameboard.measure(rows[index])
		var measured:=maxf(1,m.x)
		Words.put(label,&"pixel_size",minf(row_height/m.y,(width-.6)/measured))
		Words.put(label,&"modulate",Color(.035,.035,.025));Words.put(label,&"outline_size",0)
		Words.put(label,&"double_sided",false)
		label.position=d.xf*(centre+out*.11+Vector3.UP*((rows.size()-1)*step*.5-index*step))
		label.basis=d.xf.basis*basis
		label.visibility_range_end=420
		root.add_child(label)

# --- geometry in the building's frame ------------------------------------------

class Drawer:
	var batch
	var xf: Transform3D
	var kind:=KIND
	## Eaves for the rain (game/weather_drip_edges.gd): [a, b, out, fall, kind] in the
	## batch's frame; `ground` is the height (building frame) the water falls to.
	var drips:=[]
	var ground:=0.0
	func _init(target,transform: Transform3D) -> void:
		batch=target;xf=transform
	## A tiled eave from a to b (building frame), the roof falling towards `down`;
	## its ends are the corners where the hips pour.
	func eave(a: Vector3,b: Vector3,down: Vector3) -> void:
		var out: Vector3=xf.basis*Vector3(down.x,0,down.z)
		var fall: float=a.y-ground
		if fall<.8:return
		drips.append([xf*a,xf*b,out,fall,1])
		for corner: Vector3 in [a,b]:drips.append([xf*corner,xf*corner,out,fall,2])
	static func paint(colour: Color,category: int,covered: bool=false) -> Color:
		return Color(colour.r,colour.g,colour.b,(category*17+(6 if covered else 0))/255.0)
	## Where the wall to the platform stands (z) and the floor before it (y): what is here or nearer to the
	## tracks and not on top of a roof lies under the platform's roof or the veranda, and gets the daylight
	## thrown in there (roof_bounce.gdshaderinc; 6/255 in the alpha says so, the category still reads the same).
	var cover:=Vector2(INF,0.0)
	func covered(points: Array,n: Vector3) -> bool:
		if n.z<-.5:return false
		for p: Vector3 in points:
			if p.z<cover.x or (n.y>.3 and p.y>cover.y+1.5):return false
		return true
	static func project(p: Vector3,n: Vector3) -> Vector2:
		var m:=n.abs()
		if m.y>=m.x and m.y>=m.z:return Vector2(p.x,p.z)
		if m.x>=m.z:return Vector2(p.z,p.y)
		return Vector2(p.x,p.y)
	func quad(a: Vector3,b: Vector3,c: Vector3,e: Vector3,n: Vector3,colour: Color,category: int,uv: Array=[]) -> void:
		if uv.size()!=4:uv=[project(a,n),project(b,n),project(c,n),project(e,n)]
		batch.quad(kind,xf*a,xf*b,xf*c,xf*e,xf.basis*n,paint(colour,category,covered([a,b,c,e],n)),uv)
	func tri(a: Vector3,b: Vector3,c: Vector3,n: Vector3,colour: Color,category: int,uv: Array=[]) -> void:
		if uv.size()!=3:uv=[project(a,n),project(b,n),project(c,n)]
		batch.triangle(kind,xf*a,xf*b,xf*c,xf.basis*n,paint(colour,category,covered([a,b,c],n)),uv)
	## Axis-aligned box in the building frame; no bottom face. `walls` uses wall
	## UVs (metres) on the sides, so plaster keeps its scale.
	func box(c: Vector3,s: Vector3,colour: Color,category: int,_walls: bool=false) -> void:
		var h:=s*.5
		var x0:=c.x-h.x;var x1:=c.x+h.x;var y0:=c.y-h.y;var y1:=c.y+h.y;var z0:=c.z-h.z;var z1:=c.z+h.z
		quad(Vector3(x0,y0,z1),Vector3(x1,y0,z1),Vector3(x1,y1,z1),Vector3(x0,y1,z1),Vector3.BACK,colour,category)
		quad(Vector3(x1,y0,z0),Vector3(x0,y0,z0),Vector3(x0,y1,z0),Vector3(x1,y1,z0),Vector3.FORWARD,colour,category)
		quad(Vector3(x0,y0,z0),Vector3(x0,y0,z1),Vector3(x0,y1,z1),Vector3(x0,y1,z0),Vector3.LEFT,colour,category)
		quad(Vector3(x1,y0,z1),Vector3(x1,y0,z0),Vector3(x1,y1,z0),Vector3(x1,y1,z1),Vector3.RIGHT,colour,category)
		quad(Vector3(x0,y1,z1),Vector3(x1,y1,z1),Vector3(x1,y1,z0),Vector3(x0,y1,z0),Vector3.UP,colour,category)
	## A thin panel on a wall: `along` across, `out` its normal; size along x height x thickness.
	func slab(c: Vector3,along: Vector3,out: Vector3,width: float,height: float,thick: float,colour: Color,category: int) -> void:
		var u:=along*width*.5;var v:=Vector3.UP*height*.5;var t:=out*thick*.5
		quad(c+t-u-v,c+t+u-v,c+t+u+v,c+t-u+v,out,colour,category)
		quad(c-t-u+v,c-t+u+v,c+t+u+v,c+t-u+v,Vector3.UP,colour,category)
		quad(c-t-u-v,c-t-u+v,c+t-u+v,c+t-u-v,-along,colour,category)
		quad(c-t+u-v,c+t+u-v,c+t+u+v,c-t+u+v,along,colour,category)
	## A rectangular member from a to b (width across, depth vertical).
	func beam(a: Vector3,b: Vector3,width: float,depth: float,colour: Color,category: int) -> void:
		var along:=(b-a)
		var length:=along.length()
		if length<.01:return
		along/=length
		var side:=along.cross(Vector3.UP)
		if side.length()<.01:side=Vector3.RIGHT
		side=side.normalized()
		var up:=side.cross(along).normalized()
		var w:=side*width*.5;var h:=up*depth*.5
		var uv:=[Vector2(0,0),Vector2(length,0),Vector2(length,depth),Vector2(0,depth)]
		quad(a-w+h,b-w+h,b+w+h,a+w+h,up,colour,category,uv)
		quad(a-w-h,b-w-h,b-w+h,a-w+h,-side,colour,category,uv)
		quad(a+w-h,b+w-h,b+w+h,a+w+h,side,colour,category,uv)
		quad(a-w-h,b-w-h,b+w-h,a+w-h,-up,colour,category,uv)
