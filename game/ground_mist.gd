extends MeshInstance3D
## Ground mist: the thin white layer that lies over paddy, water and low ground on calm, clear, humid mornings and is
## gone when the sun has warmed the land (docs/ground-mist.md). One pass over the screen (shaders/ground_mist.gdshader), only in
## its hours; at every other time the node is hidden and costs nothing.
## Where it lies: each tile's builder works out, for squares of 32 m, the level the cold air has run together to and how
## much mist that land makes (tile(), read by nobody but this node). How much there is of it now: amount(), from the hour
## and the weather alone, so a loaded game has the mist it was saved with.
## No signal, board or gate is lost in it: beside the line its thick part ends under the driver's eye, and rises over it only
## in hollows from which none of them is looked out for; what is above is thin (VEIL). `through()` is the shader's sum again in
## code: tests/test_ground_mist.gd and tools/check_ground_mist.gd hold it to SEEN.
const Sight := preload("res://game/sight_lines.gd")
const WeatherState := preload("res://game/weather_state.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const Trees := preload("res://game/tree_models.gd")
const FAIR := ["clear","hazy","overcast"] # (no calendar: these weathers stand for the dry months, when Mikania and communist green flower)
const Regions := preload("res://game/verge_growth.gd")
const CELL := 32.0
const N := 16                    # cells of a tile
const TILES := 9                 # the map in the shader: so many tiles a side, round the camera
const POOL := 1.0                # m: how strongly the low places round a cell set its level
const UNDER_EYE := 2.6           # m over the track's reference (the driver's eye: 4.0) the thick part stays under
const ON_BANK := .22             # of the mist there would be, on the line itself
const ON_BANK_TOP := 1.2         # m over the track's reference, its top there
const OVER_EYE := 5.4            # and in the hollows where the train dives into it
const READ := ["signal","gate","speed_board","whistle_board"]
const CLEAR := .6                # m under every line of sight to one of them that the thick part keeps
const DEEP := 3.4                # m, the layer at its deepest over its pool
const LEAVES_FIRST := -2         # render_priority of every material drawn with alpha to coverage; tools/check_mist_order.gd looks for one that lacks it
const THICK := .045              # 1/m in the middle of it: one sees some 80 m
const VEIL := .0008              # 1/m over it, falling away in 3 m
const SEEN := .5                 # of a signal's light at 520 m must come through
static var OFF := OS.get_environment("TRAIN_GAME_NO_GROUND_MIST")=="1"
static var _fields := {}         # tile -> PackedFloat32Array: level (m), amount 0..1, the highest top (m), for each cell
static var _pictures := {}       # the same as an image of N x N
static var _lock := Mutex.new()
static var _revision := 0
static var _noise_texture: ImageTexture

var world_view
var material: ShaderMaterial
var _middle := Vector2i(1<<30,0)
var _shown_revision := -1
var _wait := 0.0
var _now := {thick=0.0,deep=0.0,broken=0.0}
var _image: Image
var _texture: ImageTexture
var _warm := 3

static func attach(root: Node,view) -> MeshInstance3D:
	if OFF:return null
	var node: MeshInstance3D=(load("res://game/ground_mist.gd") as GDScript).new()
	node.world_view=view;root.add_child(node);return node

# --- where it lies (builder threads) ------------------------------------------------------

static func tile(c) -> void:
	if OFF or c==null or c.geo==null:return
	var began:=Time.get_ticks_usec()
	var o:=Vector2(c.origin.x,c.origin.z);var side:=N+6;var ground:=PackedFloat32Array();ground.resize(side*side)
	for j in side:
		for i in side:
			var p:=Vector2(i-3,j-3)*CELL+Vector2.ONE*CELL*.5
			ground[j*side+i]=c._ground(p.x,p.y) if p.x>0 and p.y>0 and p.x<512 and p.y<512 else c.geo.ground_at(o.x+p.x,o.y+p.y)
	var makes:=PackedFloat32Array();makes.resize((N+2)*(N+2))
	for j in N+2:
		for i in N+2:
			var p:=Vector2(i-1,j-1)*CELL+Vector2.ONE*CELL*.5
			var sum:=0.0
			for q: Vector2 in [Vector2(-9,-9),Vector2(9,-9),Vector2(-9,9),Vector2(9,9)]:sum+=land(c._class_at(clampf(p.x+q.x,0,511),clampf(p.y+q.y,0,511)))
			makes[j*(N+2)+i]=sum*.25
	var over:=lowest_look(c.geo,o)
	var out:=PackedFloat32Array();out.resize(N*N*3)
	for j in N:
		for i in N:
			var h:=ground[(j+3)*side+i+3];var sum:=0.0;var weight:=0.0;var mist:=0.0
			for y in range(-3,4):
				for x in range(-3,4):
					var w:=exp(-(x*x+y*y)*.16);sum+=w*exp(clampf(h-ground[(j+3+y)*side+i+3+x],-40.0,40.0)/POOL);weight+=w
			for y in range(-1,2):
				for x in range(-1,2):mist+=makes[(j+1+y)*(N+2)+i+1+x]*(4.0 if x==0 and y==0 else (2.0 if x==0 or y==0 else 1.0))/16.0
			var level:=h-POOL*log(sum/weight)
			var a:=o+(Vector2(i,j)+Vector2.ONE*.5)*CELL
			# On a slope the cold air runs off; on ground well over what is round it there is none.
			mist*=1.0-smoothstep(1.2,4.5,h-level)
			mist*=lerpf(1.0,.25,Regions.dryness_at(a.x,a.y))
			var made:=mist
			# Beside a track the thick part stays under the driver's eye, but for the hollows where the train dives into it.
			var look:=INF
			for y in range(-1,2):
				for x in range(-1,2):look=minf(look,over[(j+1+y)*(N+2)+i+1+x])
			var rail: Dictionary=c.geo.nearest_rail(a.x,a.y);var off: float=rail.distance;var most:=1000.0+h
			if off<300.0:
				# It lies in the fields and on the water: on the bank of the line itself there is little, and low.
				var beside:=smoothstep(10.0,46.0,off);mist*=lerpf(ON_BANK,1.0,beside)
				most=float(rail.height)+lerpf(ON_BANK_TOP,UNDER_EYE,beside)+maxf(off-46.0,0.0)*.2
				var bank:=hollow(a)*(1.0-smoothstep(3.0,5.5,float(rail.height)-level)) if made>.12 and look==INF else 0.0
				if bank>0.0:
					bank*=1.0-smoothstep(70.0,190.0,off)
					level=lerpf(level,maxf(level,float(rail.height)+OVER_EYE-DEEP),bank);most=lerpf(most,float(rail.height)+OVER_EYE,bank);mist=lerpf(mist,maxf(mist,.9),bank)
			out[(j*N+i)*3]=level;out[(j*N+i)*3+1]=clampf(mist,0,1);out[(j*N+i)*3+2]=minf(most,look)
	var picture:=Image.create_from_data(N,N,false,Image.FORMAT_RGBF,out.to_byte_array());var key:=Vector2i(roundi(o.x/512.0),roundi(o.y/512.0))
	_lock.lock();_fields[key]=out;_pictures[key]=picture;_revision+=1;_lock.unlock()
	if c.root!=null:c.root.set_meta("ground_mist_usec",Time.get_ticks_usec()-began)

## How much mist a class of land makes: wet fields and water most, houses and their trees little.
static func land(kind: int) -> float:
	match kind:
		2:return 1.0
		4:return .85
		0:return .55
		1:return .35
		5,6,7,8:return .2
	return .4

## The lowest line of sight to a signal, a board or a gate over each cell of a tile and one round it, less what must stay free.
static func lowest_look(geo,o: Vector2) -> PackedFloat32Array:
	var out:=PackedFloat32Array();out.resize((N+2)*(N+2));out.fill(INF)
	var bins:=Sight.lines(geo,Rect2(o-Vector2.ONE*CELL,Vector2.ONE*(512.0+CELL*2.0)),READ);var first:=Vector2i(roundi(o.x/CELL)-1,roundi(o.y/CELL)-1)
	for bin: Vector2i in bins:
		var at:=bin-first
		if at.x<0 or at.y<0 or at.x>N+1 or at.y>N+1:continue
		var middle:=(Vector2(bin)+Vector2.ONE*.5)*CELL;var least:=INF
		for line: Array in bins[bin]:
			var d: Vector2=line[1]-line[0];var long:=d.length();var t: float=(middle-(line[0] as Vector2)).dot(d)/(long*long);var by:=CELL*.75/long
			least=minf(least,minf(lerpf(line[2],line[3],clampf(t-by,0,1)),lerpf(line[2],line[3],clampf(t+by,0,1))))
		out[at.y*(N+2)+at.x]=least-CLEAR
	return out

## Where a train may dive into it, 0..1: some 100 m of line (and only where he looks out for nothing: tile()).
static func hollow(a: Vector2) -> float:
	return smoothstep(.49,.55,Regions.noise(a.x,a.y,170.0,881))

static func at(a: Vector2) -> Vector3:
	var key:=Vector2i(floori(a.x/512.0),floori(a.y/512.0));_lock.lock();var got=_fields.get(key);_lock.unlock()
	if got==null:return Vector3(0,0,0)
	var i:=(clampi(floori((a.y-key.y*512.0)/CELL),0,N-1)*N+clampi(floori((a.x-key.x*512.0)/CELL),0,N-1))*3
	return Vector3(got[i],got[i+1],got[i+2])

# --- how much there is now ----------------------------------------------------------------

## {thick 0..1, deep m, broken 0..1 (the sun has opened holes in it)} at an hour under a sky. `fair` 0..1: clear and dry the
## evening before; `soaked`: rain fallen lately, which brings it on a calm morning in the wet months too.
static func amount(hour: float,rain: float,wind: float,cloud: float,soaked: float) -> Dictionary:
	var h:=fposmod(hour,24.0)
	var night:=smoothstep(2.8,5.3,h) if h<12.0 else 0.0
	var sun:=smoothstep(6.6,8.4,h) # (the sun rises about 06:20 all the year, sim/daylight.gd)
	var clear:=1.0-smoothstep(.35,.95,cloud)
	var humid:=clampf(.85+.25*soaked,0,1)
	var calm:=1.0-smoothstep(1.7,3.8,wind)
	var thick:=night*(1.0-sun)*lerpf(.22,1.0,clear)*humid*calm*(1.0-smoothstep(.02,.12,rain))
	return {thick=thick,deep=DEEP*night*lerpf(1.0,.45,sun)*lerpf(.6,1.0,thick),broken=smoothstep(6.3,8.1,h)}

func _weather() -> Dictionary:
	var dn=world_view.day_night if world_view!=null else null
	if dn==null or dn.state.is_empty():return {thick=0.0,deep=0.0,broken=0.0}
	return amount(float(dn.state.get("hour",12.0)),WeatherState.rain,WeatherState.wind.length(),float(dn.weather.get("overcast",0.0)),WeatherState.soil)

## The share of light that comes through between two points (absolute metres), with the banks at their thickest.
static func through(from: Vector3,to: Vector3,now: Dictionary) -> float:
	var long:=from.distance_to(to);var n:=maxi(8,ceili(long/8.0));var sum:=0.0
	for i in n:
		var p:=from.lerp(to,(i+.5)/n);var f:=at(Vector2(p.x,p.z))
		if f.y<=0.0:continue
		sum+=density(p.y,f,now)*long/n
	return exp(-sum)

static func density(y: float,f: Vector3,now: Dictionary) -> float:
	var top:=minf(f.x+float(now.deep)*(.45+.55*f.y),f.z)
	var body:=1.0-smoothstep(-.9,.35,y-top)
	return float(now.thick)*f.y*(THICK*body+VEIL*exp(-maxf(y-top,0.0)/3.0))

# --- the picture ---------------------------------------------------------------------------

func _init() -> void:
	name="GroundMist"
	var quad:=QuadMesh.new();quad.size=Vector2.ONE;mesh=quad
	material=ShaderMaterial.new();material.shader=load("res://game/shaders/ground_mist.gdshader")
	material.set_shader_parameter("thick_most",THICK);material.set_shader_parameter("veil",VEIL)
	material.set_shader_parameter("noise_map",_noise())
	# Leaves with soft edges (alpha to coverage) are drawn among the transparent things, and those are sorted by the middle of their
	# batch, which may lie behind the eye. So the order is fixed: leaves (LEAVES_FIRST), the mist, then glass, lamps' glow, smoke, rain.
	material.render_priority=-1
	material_override=material
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin=16384.0;custom_aabb=AABB(Vector3(-1,-1,-1),Vector3(2,2,2));ignore_occlusion_culling=true
	_image=Image.create(N*TILES,N*TILES,false,Image.FORMAT_RGBF);_texture=ImageTexture.create_from_image(_half())
	material.set_shader_parameter("mist_map",_texture)

static func _noise() -> ImageTexture:
	if _noise_texture==null:
		var image:=Image.create(64,64,false,Image.FORMAT_RG8)
		for y in 64:
			for x in 64:image.set_pixel(x,y,Color(Regions.hash01(x,y,883),Regions.hash01(x,y,887),0))
		_noise_texture=ImageTexture.create_from_image(image)
	return _noise_texture

func _process(delta: float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null:return
	_wait-=delta
	if _wait<=0.0:
		_wait=.25;_now=_weather();Trees.season(1.0 if WeatherState.choice in FAIR else .15)
		var on: bool=float(_now.thick)>.01
		if on:_map(cam)
		if visible!=on and _warm<=0:visible=on
		if on:_light()
	if _warm>0: # (drawn once and thrown away while the game loads: its pipeline is there before the first mist)
		_warm-=1;visible=true;material.set_shader_parameter("warm",_warm>0)
		if _warm==0:_wait=0.0
	if not visible:return
	global_position=cam.global_position
	material.set_shader_parameter("map_from",Vector2(_middle-Vector2i.ONE*(TILES/2))*512.0-Vector2(world_view.coordinate_origin.x,world_view.coordinate_origin.z))
	material.set_shader_parameter("base",-world_view.coordinate_origin.y)
	_lamps(cam)

## The cells round the camera as a small picture, put together anew when a tile has come or the camera is in another.
func _map(cam: Camera3D) -> void:
	var eye: Vector3=cam.global_position+world_view.coordinate_origin
	var middle:=Vector2i(floori(eye.x/512.0),floori(eye.z/512.0))
	if middle==_middle and _shown_revision==_revision:return
	_middle=middle;_image.fill(Color(eye.y-6.0,0,eye.y+100.0))
	_lock.lock();_shown_revision=_revision
	for y in TILES:
		for x in TILES:
			var picture=_pictures.get(middle+Vector2i(x-TILES/2,y-TILES/2))
			if picture!=null:_image.blit_rect(picture,Rect2i(0,0,N,N),Vector2i(x,y)*N)
	_lock.unlock();_texture.update(_half())

## (Half the numbers' width: the card reads it several times as fast. A step is .06 m at 100 m over the sea, .25 m at 400 m.)
func _half() -> Image:
	var out:=Image.create_from_data(_image.get_width(),_image.get_height(),false,Image.FORMAT_RGBF,_image.get_data());out.convert(Image.FORMAT_RGBAH);return out

func _light() -> void:
	var dn=world_view.day_night;var st: Dictionary=dn.state;var sun: Vector3=st.get("sun",Vector3.UP)
	var tint: Color=dn.sun_colour(float(st.elevation));var overcast:=float(dn.weather.get("overcast",0.0))
	material.set_shader_parameter("thick",_now.thick);material.set_shader_parameter("deep",_now.deep);material.set_shader_parameter("broken",_now.broken)
	# (It is as bright as the sky over the horizon it reflects: white by day, blue-grey before the sun.)
	material.set_shader_parameter("sky_light",preload("res://game/weather_air.gd").horizon_sky(float(st.elevation),sun.y,overcast,float(dn.deck_dark),float(st.clock_night))*1.05)
	material.set_shader_parameter("sun_light",Vector3(tint.r,tint.g,tint.b)*smoothstep(-.02,.12,sun.y)*(1.0-.95*overcast))
	material.set_shader_parameter("sun_way",sun)
	# It creeps along with what air there is; where it is follows from the clock.
	var clock:=float(st.get("hour",0.0))*3600.0;var way:=WeatherState.wind.normalized() if WeatherState.wind.length()>.05 else Vector2(.8,.6)
	material.set_shader_parameter("drift",Vector2(.13,.09)*clock+way*2.0)

## The two headlights that matter: the nearest burning ones.
func _lamps(cam: Camera3D) -> void:
	var found:=[]
	for lamp in NightLights.beams:
		if not is_instance_valid(lamp) or not lamp.is_visible_in_tree() or lamp.light_energy<=0.0:continue
		var d: float=lamp.global_position.distance_to(cam.global_position)
		if d<900.0:found.append([d,lamp])
	if found.size()>2:found.sort_custom(func(a,b):return a[0]<b[0])
	for i in 2:
		var lamp: SpotLight3D=found[i][1] if i<found.size() else null
		material.set_shader_parameter(["lamp_a","lamp_b"][i],Vector4(0,0,0,0) if lamp==null else Vector4(lamp.global_position.x,lamp.global_position.y,lamp.global_position.z,lamp.light_energy))
		if lamp!=null:material.set_shader_parameter(["way_a","way_b"][i],-lamp.global_basis.z.normalized())
