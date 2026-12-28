extends Node3D
## Headlight beams in the rain (docs/weather.md): the glowing cone ahead of your own train at
## night in heavy rain, and the glare and cone of an oncoming one. For the four headlight
## beams nearest the camera (game/train_night_lights.gd keeps every beam), a cone mesh round
## the beam drawn with game/shaders/weather_beam.gdshader, which works out the light the rain
## scatters out of the beam along each view ray. Only while it rains, and only at night does
## it show (the same light by day is lost in the daylight). Presentation only.
const WeatherState := preload("res://game/weather_state.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const MAX_BEAMS := 4
## Cones drawn at most: a beam shining from two lamps either side of a nose (the Vande Bharat's,
## meta "glows" on the lamp) takes one for each.
const MAX_CONES := 6
const LENGTH := 140.0
const RANGE := 700.0
## The cone drawn round a beam: a little wider than the lamp's 12 degrees, so the soft edge
## fits inside it.
const HALF_ANGLE := 15.0
## Light scattered by rain at full rate (heavy .75, stormy 1) for a bright headlight.
## (.009 until 7 December 2026: head out at night in a storm it laid a flat grey sheet over the
## track ahead, hiding the ballast the lamp lights. Rain in a headlight shows as lit streaks
## and a faint glow near the lamp, not as fog: a quarter of it.)
## (.0022 was still a plain grey disc over the track head out, the same evening: .0009. That was per unit
## of the lamp's energy, 105 then.)
const GAIN := .0945
var rain
var _cones: Array[MeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _scan := 0.0
var _chosen: Array = []
var _phase := 0.0
var _log := "--weather-log" in OS.get_cmdline_user_args()

func _ready() -> void:
	top_level=true
	var mesh:=CylinderMesh.new()
	mesh.top_radius=.02
	mesh.bottom_radius=LENGTH*tan(deg_to_rad(HALF_ANGLE))
	mesh.height=LENGTH
	mesh.radial_segments=24
	mesh.rings=1
	mesh.cap_top=false
	mesh.cap_bottom=true
	var shader:=preload("res://game/shaders/weather_beam.gdshader")
	for i in MAX_CONES:
		var cone:=MeshInstance3D.new();cone.name="Beam%d" % i
		cone.mesh=mesh
		var m:=ShaderMaterial.new();m.shader=shader
		m.set_shader_parameter("cos_half_angle",cos(deg_to_rad(HALF_ANGLE)))
		m.set_shader_parameter("length_m",LENGTH)
		cone.material_override=m
		cone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		cone.top_level=true
		cone.visible=false
		add_child(cone)
		_cones.append(cone);_materials.append(m)

## Development cost (µs).
var cost_us := 0

func _process(delta: float) -> void:
	var began:=Time.get_ticks_usec()
	_frame(delta)
	cost_us=Time.get_ticks_usec()-began

func _frame(delta: float) -> void:
	var cam:=get_viewport().get_camera_3d()
	var night: float=rain.driver._night() if rain!=null and rain.driver!=null else 0.0
	var density:=smoothstep(.1,1.0,WeatherState.rain)*(1.0-WeatherState.shelter)*smoothstep(.2,.8,night)
	if cam==null or density<=.005 or (rain!=null and not rain.parts.get("beams",true)):
		if _cones.any(func(c):return c.visible):
			for c in _cones:c.visible=false
		return
	_phase+=delta
	_scan-=delta
	if _scan<=0.0:
		_scan=.4
		_chosen=_choose(cam.global_position)
		if _log:print("WEATHER beams: %d of %d lamps chosen, density %.2f" % [_chosen.size(),NightLights.beams.size(),density])
	# Each chosen lamp's sources: its lamp clusters (two either side of a nose), else the lamp.
	var sources:=[]
	for lamp in _chosen:
		if not is_instance_valid(lamp) or not (lamp as SpotLight3D).is_visible_in_tree():continue
		var glows: Array=(lamp as SpotLight3D).get_meta("glows",[Vector3.ZERO])
		for g: Vector3 in glows:sources.append([lamp,g,1.0/glows.size()])
	for i in MAX_CONES:
		var cone:=_cones[i]
		if i>=sources.size():
			cone.visible=false;continue
		var lamp: SpotLight3D=sources[i][0]
		var share: float=sources[i][2]
		var at:=lamp.global_transform*(sources[i][1] as Vector3)
		var d:=-lamp.global_basis.z.normalized()
		# The cylinder's top (its point) at the lamp, its axis down the beam.
		var y:=-d
		var x:=y.cross(Vector3.UP if absf(y.y)<.99 else Vector3.RIGHT).normalized()
		var z:=x.cross(y)
		cone.global_transform=Transform3D(Basis(x,y,z),at+d*LENGTH*.5)
		cone.visible=true
		var m:=_materials[i]
		m.set_shader_parameter("lamp_position",at)
		m.set_shader_parameter("lamp_direction",d)
		m.set_shader_parameter("colour",Vector3(lamp.light_color.r,lamp.light_color.g,lamp.light_color.b))
		m.set_shader_parameter("strength",NightLights.level(lamp)*GAIN*density*(1.0+.4*WeatherState.gust)*share)
		m.set_shader_parameter("sheet_phase",_phase)

## The lit headlight beams within range, nearest first.
func _choose(eye: Vector3) -> Array:
	var found:=[]
	for lamp in NightLights.beams:
		if not is_instance_valid(lamp) or not lamp.is_inside_tree() or not lamp.is_visible_in_tree() or NightLights.level(lamp)<.05:continue
		var d:=lamp.global_position.distance_to(eye)
		if d<RANGE:found.append([d,lamp])
	found.sort_custom(func(a,b):return a[0]<b[0])
	var out:=[]
	for f in found.slice(0,MAX_BEAMS):out.append(f[1])
	return out
