extends "res://tools/look.gd"
## tools/look.gd in the wet (docs/wet-weather.md): the same places and views, with the weather
## set for the run. Windowed:
##   <godot> --path . --resolution 1600x900 --script res://tools/look_wet.gd -- --at=SRTL --views=low,cab --time=22:00 --wet=1,1,.75 [--weather=monsoon] [--ssr]
## Options on top of look.gd's:
##   --wet=<w>,<p>,<r>   wetness, standing water, rain rate (each 0..1); "dry" or none = clear
##   --weather=<preset>  the sky and light of a game/weather.gd preset (clear, hazy, overcast, monsoon)
##   --ssr               screen-space reflections on (the wet setting's High/Epic choice)
##   --frames=<n>        before each picture, n frames about 1/30 s apart (seq<k>-NN.png): drips,
##                       splashes and raindrop rings in motion
##   --coaches=<m,m,...> a standing rake on the first place's track, from 6 m ahead of it, in its
##                       detailed finish (ported models: icf_sl, icf_3a, lhb_3a, wap7, ...): wet
##                       stock and drips from its gutters, without a timetable
## Views on top of look.gd's (at a station): platform (a passenger on the first platform's
## floor, under the shed, looking along it), platform-open (the same at the open end, past
## the sheds), platform@<m> (<m> metres along from the middle), forecourt (the station's
## frontage from its road).
var _configured := false
var _sequence := 0

func _settle(first: bool) -> void:
	if not _configured:
		_configured = true
		_configure()
	await super._settle(first)
	await _ground_ready()
	if args.has("frames"):
		var out: String = str(args.get("out", "res://.local/look"))
		for i in int(str(args.frames)):
			var until := Time.get_ticks_msec() + 33
			while Time.get_ticks_msec() < until: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/seq%d-%02d.png" % [out, _sequence, i])
		print("LOOKWET frames seq%d: %s" % [_sequence, args.frames])
		_sequence += 1

## Waits until the ground water map holds the weather at the camera (game/weather_ground.gd
## map_ready), at most `seconds`; says so when it was not reached.
func _ground_ready(seconds: float = 30.0) -> bool:
	if not ResourceLoader.exists("res://game/weather_ground.gd"): return true
	var ground: Script = load("res://game/weather_ground.gd")
	if ground.get("map_ready") == null: return true
	for i in 5: await process_frame # map_ready is worked out once a frame
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(ground.get("map_ready")):
		if Time.get_ticks_msec() > until:
			print("GROUNDWAIT the ground water map was not ready after %.0f s: picture taken anyway" % seconds)
			return false
		await process_frame
	return true

func _configure() -> void:
	var wet_node: Node = stage.find_child("WeatherWet", true, false)
	var text := str(args.get("wet", "dry"))
	if wet_node != null and text != "dry":
		var parts := text.split(",")
		wet_node.override = Vector3(parts[0].to_float(), parts[mini(1, parts.size() - 1)].to_float(), parts[mini(2, parts.size() - 1)].to_float())
		# The stand-in headlight is not on a train view: wet its beam here (weather_reflections.gd).
		for beam in lamp_car.find_children("Headlight", "SpotLight3D", true, false):
			preload("res://game/weather_reflections.gd").wet_beam(beam, wet_node.override.x)
	if args.has("coaches"): _coaches(wet_node)
	# Under TAA, mark the drips as the game does in rain (game/weather_rain_taa.gd, the rain
	# agent's compositor pass), or TAA smears them into long trails.
	if args.has("aa") and text != "dry":
		var taa: CompositorEffect = preload("res://game/weather_rain_taa.gd").new()
		taa.enabled = true
		cam.compositor = Compositor.new()
		cam.compositor.compositor_effects = [taa]
	if args.has("weather") and wv.get("day_night") != null:
		var preset: Dictionary = preload("res://game/weather.gd").preset(str(args.weather))
		wv.day_night.weather = preset
		wv.day_night.update(wv.world.clock_seconds(), true)
	var env := _environment()
	if env != null and args.has("ssr"):
		env.ssr_enabled = true
		env.ssr_max_steps = 64
		env.ssr_fade_in = .15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = .25
	print("LOOKWET wet=%s weather=%s ssr=%s" % [text, str(args.get("weather", "-")), str(args.has("ssr"))])

func _frame(place: Dictionary, view: String) -> bool:
	if not view.begins_with("platform") and view != "forecourt": return super._frame(place, view)
	var g: TrackGraph = world.graph
	var station: Dictionary = {}
	for st in world.stations:
		if place.edge in st.platform_tracks: station = st; break
	if station.is_empty(): return false
	var origin: Vector3 = wv.coordinate_origin
	lamp_car.visible = false
	if view == "forecourt":
		var plans: Array = preload("res://game/station_precinct_plan.gd").entries(wv.geo.station_sites, station)
		if plans.is_empty(): return false
		var plan: Dictionary = plans[0]
		var basis: Basis = plan.basis
		var eye: Vector3 = plan.building + basis * Vector3(-plan.half * .5, 0, plan.outer - 2.0)
		eye.y = _ground(eye) + 1.6
		cam.aim(eye - origin, plan.building + Vector3.UP * 3.0 - origin)
		return true
	var face: Dictionary = {}
	for f in preload("res://game/station_platform_bands.gd").faces(station):
		if f.edge == place.edge and preload("res://game/station_platform_bands.gd").usable(f): face = f; break
	if face.is_empty(): return false
	var s: float = place.s
	if view.begins_with("platform@"): s += view.trim_prefix("platform@").to_float()
	if view == "platform-open":
		var span: Vector2 = preload("res://sim/berth_clearance.gd").platform_span(world, face.edge)
		var shed: Vector2 = preload("res://game/station_platform_civil.gd").shed_span(g, station, face)
		s = minf(span.y - 6.0, shed.x + shed.y + 14.0) if shed.y > 0.0 else span.y - 30.0
	s = clampf(s, 0.0, g.edges[face.edge].length)
	var f: Vector3 = g.tangent(face.edge, s, 1)
	var right: Vector3 = f.cross(Vector3.UP) * float(face.platform_side)
	var base: Vector3 = g.position(face.edge, s) + right * (2.02 + minf(2.2, float(face.platform_width) * .45))
	var eye := base + Vector3.UP * (1.26 + 1.65)
	var look := -f if view == "platform-open" else f
	cam.aim(eye - origin, eye + look * 40.0 - right * 1.5 - Vector3.UP * 2.2 - origin)
	print("LOOK platform %s of %s at %.0f m" % [face.edge, station.code, s])
	return true

## A standing rake for --coaches, handed to the drips as a stand-in train view.
func _coaches(wet_node: Node) -> void:
	var g: TrackGraph = world.graph
	var place: Dictionary = _first_place
	var origin: Vector3 = wv.coordinate_origin
	var cars: Array = []
	var formation: Array = []
	var s: float = float(place.s) + 6.0
	for model_name: String in str(args.coaches).split(",", false):
		var scene: PackedScene = load("res://assets/models/ported/%s.glb" % model_name)
		if scene == null: printerr("LOOKWET no model ", model_name); continue
		var model: Node3D = scene.instantiate()
		var car := Node3D.new(); car.name = "LookCoach_" + model_name
		stage.add_child(car); car.add_child(model)
		if model_name == "wap7": preload("res://game/wap7_detail.gd").apply(model)
		else: preload("res://game/authored_vehicle_materials.gd").apply(model, model_name, false)
		var box := AABB(); var first := true
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var local: AABB = model.transform * (mesh.transform if mesh.get_parent() == model else model.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
			box = local if first else box.merge(local); first = false
		var pitch: float = box.size.z + .9
		var centre: float = s + pitch * .5
		var a: Vector3 = g.position(place.edge, clampf(centre - 2.0, 0.0, g.edges[place.edge].length))
		var b: Vector3 = g.position(place.edge, clampf(centre + 2.0, 0.0, g.edges[place.edge].length))
		car.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), g.position(place.edge, centre) - origin + Vector3.UP * .5)
		cars.append(car); formation.append({model = model_name, pitch = pitch})
		s += pitch
		print("LOOKWET coach %s, %.1f m, at %.0f m on %s" % [model_name, pitch, centre, place.edge])
	var stand_in := {train_views = {"LOOK": {cars = cars, formation = formation}}, world = {trains = {}}}
	wet_node.drips.game = stand_in
	wet_node.reflections.game = stand_in

var _first_place := {}
func _place(text: String) -> Dictionary:
	var found := super._place(text)
	if _first_place.is_empty(): _first_place = found
	return found

func _environment() -> Environment:
	for node in root.find_children("*", "WorldEnvironment", true, false):
		return (node as WorldEnvironment).environment
	return cam.get_world_3d().environment if cam != null else null
