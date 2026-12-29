extends RefCounted
## Presentation-only night lighting for rolling stock: the headlight beam and
## lens glare, and the pools of window light coaches throw onto the lineside.
## Window spill uses projected decals (no per-window lights), registered here
## so day_night can fade them with darkness in one pass.
## The beam is the real one (docs/headlights.md). RDSO asks 3.2 lux on the track 305 m ahead, so
## the beam's middle is about 300,000 candela, and light falls with the square of the distance.
## NIGHT_EXPOSURE is how bright one lux looks by night (the game has no exposure of its own: the
## moon, the lamps on platforms and this share one picture).
const PEAK_CANDELA:=336000.0         # 3.2 lux at 305 m after the fade towards spot_range
const NIGHT_EXPOSURE:=.18
## The wide light round the beam: with the beam's own edge about 3,000 candela 7.5 degrees off
## the axis, 650 at 20, dying away towards 55.
const SPILL_CANDELA:=PEAK_CANDELA*.012
const MODE:=[0.0,.33,1.0]            # OFF, DIM, BRIGHT
## Beside daylight a headlight is nearly nothing of what it is to an eye used to the dark.
const DAY_SHARE:=.00013
## A headlamp over the windscreen would shine through the roof onto the desk under it (the flood casts no shadow):
## what is on the cabs' layer 2 alone is not lit by headlights (game/cab/desk.gd _layers()).
const NOT_IN_CABS:=0xFFFFFFFF & ~2
static var spills: Array[Decal]=[]
static var beams: Array[SpotLight3D]=[]
static var _night:=0.0
static var _textures:={}
static var _lens_material: ShaderMaterial

## `sides` (car frame): the lamp clusters either side of the nose where a train has its headlights
## there and not on its centre line (the Vande Bharat's, game/ported_train_view.gd lamp_sides). The
## light itself stays on the centre line (one shadowed beam: from the cab the lit track is the
## same); the glare on each lamp and the beam's glow in the rain (weather_beams.gd, meta "glows")
## come from the clusters.
## `height`: the lamp's, over the rail top (game/headlamp_places.gd has each vehicle's).
static func headlight(car: Node3D, z: float, facing_back: bool, sides: Array = [], height: float = 1.99) -> SpotLight3D:
	var lamp:=SpotLight3D.new()
	lamp.name="Headlight"
	lamp.position=Vector3(0,height,z)
	if facing_back:lamp.rotation.y=PI
	# A pencil of light laid along the track, its axis on the rails AIM metres ahead. Its shape
	# comes from a projector (_beam_pattern); the cone only has to hold the pattern.
	lamp.set_meta("height",height)
	lamp.rotation.x=-dip(height,2)
	lamp.spot_range=BEAM_RANGE
	lamp.spot_attenuation=2.0
	lamp.light_color=Color("fff4e0")
	lamp.set_meta("beam_mode",2)
	lamp.light_energy=beam_energy(2)
	# Only a trace of the beam in the haze: more, and the air just ahead of the
	# lamp glows as a white bloom in the middle of the driver's view (R63).
	lamp.light_volumetric_fog_energy=.0012
	# Rail heads are polished steel and shine back down the beam; the narrow
	# beam no longer reaches mast steel well off the track, which glowed like
	# neon tubes at .3 when the cone was 34 degrees across.
	lamp.light_specular=.25
	# Kept out of global illumination: a moving lamp re-lit the GI probes all
	# round the train (by day too) for a bounce nobody sees from the cab.
	lamp.light_bake_mode=Light3D.BAKE_DISABLED
	# Real shadows of masts, signals and platforms in the beam, faded with
	# distance so only nearby trains pay for a shadow map.
	_shape(lamp,_night>.3)
	lamp.shadow_bias=.06
	lamp.shadow_normal_bias=1.5
	lamp.distance_fade_enabled=true;lamp.distance_fade_begin=450;lamp.distance_fade_length=150
	lamp.distance_fade_shadow=SHADOW_REACH
	lamp.light_cull_mask=NOT_IN_CABS
	if not preload("res://game/train_shadow_shapes.gd").OLD:lamp.shadow_caster_mask=0xFFFFFFFF&~preload("res://game/track_view.gd").UNDERFOOT
	car.add_child(lamp)
	beams.append(lamp)
	var glows:=[]
	var to_lamp:=lamp.transform.affine_inverse()
	for p: Vector3 in sides:glows.append(to_lamp*p)
	if glows.is_empty():glows=[Vector3.ZERO]
	else:lamp.set_meta("glows",glows)
	for at: Vector3 in glows:
		var lens:=MeshInstance3D.new()
		lens.name="HeadlightGlare" if lamp.get_child_count()==0 else "HeadlightGlare%d" % (lamp.get_child_count()+1)
		var quad:=QuadMesh.new();quad.size=Vector2(1,1)   # the shader sizes it
		lens.mesh=quad
		lens.rotation=Vector3(-lamp.rotation.x,0,0)   # points along the track, as the far lamps do
		lens.position=at+Vector3(0,0,-.05)
		lens.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.material_override=_lens()
		lamp.add_child(lens)
	var flood:=SpotLight3D.new()
	flood.name="HeadlightFlood"
	# The light every such lamp throws wide of its beam. From the same place, with no shadow (so no projector can shape
	# it: the soft cone below does).
	flood.position=Vector3.ZERO
	# Turned a little to the ground: upwards it lit every raindrop near the train, right up the
	# sky (28 December 2026), and the crowns beside the line.
	flood.rotation.x=-FLOOD_DIP
	flood.spot_range=FLOOD_RANGE
	flood.spot_angle=FLOOD_HALF_ANGLE
	# Godot 4.7: a larger value is a softer, more centre-weighted cone.
	flood.spot_angle_attenuation=7.7
	flood.spot_attenuation=2.0
	flood.light_color=Color("fff4e0")
	flood.light_energy=flood_energy(2)
	flood.light_volumetric_fog_energy=0.0
	flood.light_specular=.1
	flood.light_bake_mode=Light3D.BAKE_DISABLED
	flood.shadow_enabled=false
	flood.light_cull_mask=NOT_IN_CABS
	flood.distance_fade_enabled=true;flood.distance_fade_begin=250;flood.distance_fade_length=100
	lamp.add_child(flood)
	return lamp

## The beam's shadow and its shape go together: Godot 4.7 draws a spot light's
## projector only while the light casts a shadow (with none, the projector
## lamp gives no light at all). By night the lamp casts its shadow and the
## projector shapes the beam; at dusk and by day, with no shadow, a plain
## narrow cone stands in for it.
static func _shape(lamp: SpotLight3D,shadowed: bool) -> void:
	lamp.shadow_enabled=shadowed
	lamp.light_projector=_beam_pattern() if shadowed else null
	lamp.spot_angle=BEAM_HALF_ANGLE if shadowed else 7.0
	lamp.spot_angle_attenuation=.1 if shadowed else 3.2   # (flat to the edge; half at 2.3 degrees)

## A lamp beyond SHADOW_REACH of the camera casts no shadow (distance_fade_shadow),
## so its projector would leave it dark: the train's view says when its lamp is
## near the camera, and a far lamp gets the plain narrow cone.
static func set_near(lamp: SpotLight3D,near: bool) -> void:
	if bool(lamp.get_meta("near",true))==near:return
	lamp.set_meta("near",near)
	_shape(lamp,near and _night>.3)

const SHADOW_REACH := 140.0

## Beam geometry. The cone is only the frame of the projector pattern below.
const BEAM_HALF_ANGLE := 12.0
const BEAM_RANGE := 620.0
const AIM := 305.0                   # metres ahead where the beam's axis meets the rails
const DIM_DIP := .026                # radians the dim filament points lower (1.5 degrees)
const FLOOD_HALF_ANGLE := 55.0
const FLOOD_RANGE := 75.0
const FLOOD_DIP := .35               # radians below the beam
const PATTERN_SIZE := 128
static var _beam_texture: ImageTexture

## How far below level a lamp `height` over the rails points: bright, to the track AIM metres
## ahead; dim, at the track about 80 m ahead (the second filament shines downwards).
static func dip(height: float, mode: int) -> float:
	return atan(height/AIM)+(DIM_DIP if mode==1 else 0.0)

## The beam's strength `off` degrees from its axis, 1 in the middle: half at 2.3 degrees, a
## hundredth at 7.5 (the wide light beyond is the flood's).
static func beam_shape(off: float) -> float:
	return exp(-pow(off/2.8,2.0))+.0075*(1.0-smoothstep(6.0,BEAM_HALF_ANGLE,off))

## Projector of the main beam: round, as a reflector lamp's is, with no cut-off.
static func _beam_pattern() -> ImageTexture:
	if _beam_texture==null:
		_beam_texture=_pattern(func(x: float,y: float)->float:
			return beam_shape(rad_to_deg(atan(sqrt(x*x+y*y)*tan(deg_to_rad(BEAM_HALF_ANGLE))))))
	return _beam_texture

## A small greyscale projector image from f(x, y), x and y in -1..1, y up. Made
## once (128 x 128, about 8 ms) and shared by every headlight.
static func _pattern(f: Callable) -> ImageTexture:
	var n:=PATTERN_SIZE
	var data:=PackedByteArray();data.resize(n*n*3)
	for row in n:
		var y:=1.0-(float(row)+.5)/float(n)*2.0
		for col in n:
			var x:=(float(col)+.5)/float(n)*2.0-1.0
			# Round cone: the corners of the square lie outside it.
			var v:=0.0 if x*x+y*y>1.0 else clampf(float(f.call(x,y)),0.0,1.0)
			var b:=int(round(pow(v,1.0/2.2)*255.0))   # stored as sRGB
			var i:=(row*n+col)*3
			data[i]=b;data[i+1]=b;data[i+2]=b
	return ImageTexture.create_from_image(Image.create_from_data(n,n,false,Image.FORMAT_RGB8,data))

## The lamp's glare (game/shaders/train_lamp_glare.gdshader): the same point
## of light the far lamps draw (far_train_lights.gd) for trains not drawn, so a
## train coming into range keeps its light without a jump.
static func _lens() -> ShaderMaterial:
	if _lens_material==null:
		_lens_material=ShaderMaterial.new()
		_lens_material.shader=GlareShader
	return _lens_material

static func _tail() -> ShaderMaterial:
	if _tail_material==null:
		_tail_material=ShaderMaterial.new()
		_tail_material.shader=GlareShader
		_tail_material.set_shader_parameter("lamp_tint",TAIL_TINT)
		_tail_material.set_shader_parameter("flashing",true)
	return _tail_material

## A plain red flashing tail glare at the middle of a car end, at buffer height:
## the view lights it only on a last vehicle with no marks or cab tail lamps of its
## own (game/coach_ends.gd draws those, lens and glare). Glare only, no light.
static func tail_lamp(car: Node3D, z: float, facing_back: bool) -> MeshInstance3D:
	var lamp:=MeshInstance3D.new()
	lamp.name="TailLamp"
	var quad:=QuadMesh.new();quad.size=Vector2(1,1)
	lamp.mesh=quad
	lamp.position=Vector3(0,TAIL_HEIGHT,z)
	# The glare points along -Z: outward from the coach end.
	if facing_back:lamp.rotation.y=PI
	lamp.scale=Vector3.ONE*TAIL_SCALE   # a smaller lamp than the headlight (the shader reads the scale)
	lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.material_override=_tail()
	lamp.visible=false
	car.add_child(lamp)
	return lamp

const TAIL_TINT := Color(1.0,.06,.03)
const TAIL_SCALE := .6
const TAIL_HEIGHT := 1.25           # over the body origin (rail top)
const GlareShader := preload("res://game/shaders/train_lamp_glare.gdshader")
static var _tail_material: ShaderMaterial
static var _steady_tail_material: ShaderMaterial

## The glare of a red tail lamp at a given place: the last coach's LED flasher
## (flashing) or a cab's own tail lamps (steady). `end` +1 points the glare along the
## parent's +z, -1 along its -z. Shown with its parent (game/coach_ends.gd).
static func tail_glare(parent: Node3D, at: Vector3, end: int, flashing: bool, size: float) -> MeshInstance3D:
	var lamp:=MeshInstance3D.new()
	lamp.name="TailGlare"
	var quad:=QuadMesh.new();quad.size=Vector2(1,1)
	lamp.mesh=quad
	lamp.position=at
	# The glare points along its -Z.
	if end>0:lamp.rotation.y=PI
	lamp.scale=Vector3.ONE*size
	lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if flashing:lamp.material_override=_tail()
	else:
		if _steady_tail_material==null:
			_steady_tail_material=ShaderMaterial.new()
			_steady_tail_material.shader=GlareShader
			_steady_tail_material.set_shader_parameter("lamp_tint",TAIL_TINT)
		lamp.material_override=_steady_tail_material
	parent.add_child(lamp)
	return lamp

## Window light on both sides of a passenger coach of length `pitch`.
static func window_spill(car: Node3D, pitch: float) -> void:
	for side in [-1,1]:
		# Each side of each coach gets its own pattern: curtains, passengers and
		# frames make real window light uneven from window to window.
		var texture:=_spill_texture(pitch,(car.get_instance_id()+side*7)%SPILL_VARIANTS)
		var decal:=Decal.new()
		decal.name="WindowSpill"
		# R63 playtest: the light reached 4.6 m from the coach and read as
		# too long and too bright. Window light falls off within 2-3 m.
		decal.size=Vector3(SPILL_REACH,4.0,maxf(4.0,pitch-1.2))
		decal.position=Vector3(side*(1.65+SPILL_REACH*.5),.2,0)
		if side<0:decal.rotation.y=PI    # texture x=0 (bright) always toward the coach
		decal.texture_emission=texture
		decal.emission_energy=0.0
		decal.albedo_mix=0.0
		decal.normal_fade=.55
		decal.upper_fade=.15;decal.lower_fade=.35
		decal.distance_fade_enabled=true;decal.distance_fade_begin=110;decal.distance_fade_length=50
		decal.cull_mask=1|preload("res://game/track_view.gd").UNDERFOOT
		decal.visible=_night>.02
		decal.emission_energy=_energy()
		car.add_child(decal)
		spills.append(decal)

## Headlights stay on by day (as in service) but daylight swamps them.
static func beam_energy(mode: int,dark: float=0.0) -> float:
	return PEAK_CANDELA*NIGHT_EXPOSURE*MODE[mode]*_share(dark)

static func flood_energy(mode: int,dark: float=0.0) -> float:
	return SPILL_CANDELA*NIGHT_EXPOSURE*MODE[mode]*_share(dark)

static func _share(dark: float) -> float:
	return pow(DAY_SHARE,1.0-maxf(_night,dark))

## In a tunnel by day the beam is what it is at night (docs/headlights.md "In a tunnel by day").
## `way`: metres to the mouth behind the lamp and to the one ahead (geographic_tunnels.gd depth()). It comes
## up over MOUTH metres and goes down before the far mouth.
const MOUTH:=25.0
## The plain cone there is wider and softer than in the open (half at 2.3 degrees still), or its edge drew a disc on
## the wall. It holds more light than the shaped beam, so less in the middle; and the pale walls throw light back,
## which nothing else here does: more of the wide light. Set by eye.
const BORE_HALF_ANGLE:=10.0
const BORE_SOFT:=4.24
const BORE_BEAM:=.6
const BORE_FLOOD:=3.0
static func bore_dark(way: Vector2) -> float:
	if way.x<0.0:return 0.0
	return smoothstep(0.0,MOUTH,way.x)*smoothstep(0.0,MOUTH*.6,way.y)

## A lamp's place, every frame (game/ported_train_view.gd). Its light ends at the far mouth, so the land in
## the sun beyond gets none of it. By day the lamp keeps its plain cone with no shadow (_shape): the walls hold
## the light, and a projector coming on makes the card build a new shader for every surface near it (91 at the
## first mouth, a frame of 52 ms) and draw a shadow map (28 December 2026).
static func set_bore(lamp: SpotLight3D,way: Vector2) -> void:
	var dark:=bore_dark(way) if _night<.999 else 0.0
	var was: float=lamp.get_meta("dark",0.0)
	if dark==0.0 and was==0.0:return
	lamp.set_meta("dark",dark)
	if not lamp.shadow_enabled and (dark>0.0)!=(was>0.0):
		if dark>0.0:lamp.spot_angle=BORE_HALF_ANGLE;lamp.spot_angle_attenuation=BORE_SOFT
		else:_shape(lamp,false)
	var flood: SpotLight3D=lamp.get_node_or_null("HeadlightFlood")
	lamp.spot_range=_reach(BEAM_RANGE,way.y,dark)
	if flood!=null:flood.spot_range=_reach(FLOOD_RANGE,way.y,dark)
	if dark!=was:
		_light(lamp)
		for lens in lamp.get_children():
			if lens is MeshInstance3D:lens.set_instance_shader_parameter("in_bore",dark)

static func _reach(whole: float,ahead: float,dark: float) -> float:
	return whole if dark<=0.0 else lerpf(clampf(ahead,1.0,whole),whole,_night)


## How strong a headlight looks, 1 for a bright one at night (weather_beams.gd's glow in rain).
static func level(lamp: SpotLight3D) -> float:
	return lamp.light_energy/(PEAK_CANDELA*NIGHT_EXPOSURE)

static func set_mode(lamp: SpotLight3D, mode: int) -> void:
	lamp.set_meta("beam_mode",mode)
	lamp.rotation.x=-dip(float(lamp.get_meta("height",1.99)),mode)
	_light(lamp)

static func _light(lamp: SpotLight3D) -> void:
	var mode: int=lamp.get_meta("beam_mode",2);var dark: float=lamp.get_meta("dark",0.0)
	var bore:=dark*(1.0-_night)
	lamp.light_energy=beam_energy(mode,dark)*lerpf(1.0,BORE_BEAM,bore)
	var flood: SpotLight3D=lamp.get_node_or_null("HeadlightFlood")
	if flood!=null:flood.light_energy=flood_energy(mode,dark)*lerpf(1.0,BORE_FLOOD,bore)

static func _energy() -> float:
	return .55*_night

static func set_night(night: float) -> void:
	if is_equal_approx(night,_night):return
	_night=night
	# The plain-glass stock's windows (Amrit Bharat, the gj94 coaches and units) glow with it.
	preload("res://game/fleet_surface.gd").set_night(night)
	var alive: Array[Decal]=[]
	for decal in spills:
		if not is_instance_valid(decal):continue
		decal.visible=night>.02
		decal.emission_energy=_energy()
		alive.append(decal)
	spills=alive
	# The beam's shadow map only matters once it is dark enough to see it.
	var lit: Array[SpotLight3D]=[]
	for lamp in beams:
		if not is_instance_valid(lamp):continue
		var want: bool=night>.3 and bool(lamp.get_meta("near",true))
		if lamp.shadow_enabled!=want:_shape(lamp,want)
		set_mode(lamp,int(lamp.get_meta("beam_mode",2)))
		lit.append(lamp)
	beams=lit

const SPILL_REACH := 3.0
const SPILL_VARIANTS := 4

## Soft, blurred window-shaped patches: brightest just beside the coach and
## falling off quickly away from it, one patch per window bay. Each bay has its
## own brightness (curtains drawn, passengers in the way) and the patches widen
## and blur as they spread, so they never read as a stencil.
static func _spill_texture(pitch: float,variant: int=0) -> ImageTexture:
	var bays:=maxi(4,roundi((pitch-3.0)/1.9))
	var key:=Vector2i(bays,variant)
	if _textures.has(key):return _textures[key]
	var rng:=RandomNumberGenerator.new();rng.seed=bays*131+variant*17+3
	var level:=[]
	for b in bays:
		var curtain: bool=rng.randf()<.15
		level.append(rng.randf_range(.1,.3) if curtain else rng.randf_range(.6,1.0))
	var w:=64;var h:=bays*24
	var image:=Image.create(w,h,false,Image.FORMAT_RGBA8)
	for y in h:
		var bay:=mini(y/24,bays-1)
		var along: float=fposmod(float(y)/24.0,1.0)
		for x in w:
			# x=0 is beside the coach; the light spreads, blurs and fades outward.
			var out: float=float(x)/float(w-1)
			var blur: float=.08+.22*out
			var window: float=smoothstep(.22-blur,.22+blur,along)*(1.0-smoothstep(.78-blur,.78+blur,along))
			var reach: float=exp(-out*out*7.0)*(1.0-smoothstep(.8,1.0,out))
			var spread: float=lerpf(window,.45,out*.7)
			var v: float=clampf(reach*spread*float(level[bay]),0,1)
			image.set_pixel(x,y,Color(1.0*v,.93*v,.78*v,1.0))
	var texture:=ImageTexture.create_from_image(image)
	_textures[key]=texture
	return texture
