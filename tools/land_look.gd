extends "res://tools/look_wet.gd"
## The land in the weather (docs/wet-weather.md "The land in the rain"): tools/look_wet.gd's
## places and views, each pictured at several states of the ground water map in one run.
## Windowed:
##   <godot> --path . --resolution 1600x900 --script res://tools/land_look.gd -- --at=between:KYJ-OCR --views=low,cab --time=15:00 --states=dry:0,0,0,0;start:.3,.05,0,.6
## Options on top of look_wet.gd's:
##   --states=<name>:<film>,<saturation>,<supply>,<rain>;...   the ground water at every place
##         (weather_ground.gdshaderinc's four values) and optionally a sky preset of game/weather.gd
##         (clear, hazy, overcast, monsoon) after a fifth comma and a game weather level (clear,
##         light, medium, heavy, stormy: rain in the air, splashes) after a sixth, one picture each (<place>-<time>-<view>-<name>.png);
##         default dry, the first minutes of a shower, a steady hour, three hours of downpour and
##         half an hour after the steady hour (the water model's numbers): dry:0,0,0,0,clear;start:.45,.05,0,.8,monsoon;hour:.85,.7,.6,.8,monsoon;downpour:1,1,.95,1,monsoon;after:.25,.6,.3,0,overcast
##   --settle=<frames>   frames at each state before its picture (default 45: rings and flow move)
##   --swap=<from>=<to>,...   replace shaders (res:// paths) on every material of the scene before
##         the pictures: a working copy in .local/ seen in the real scenery before it is swapped in
##   --seq=<n>           also n frames 1/30 s apart at each state (motion: flow, surges, rings)
##   --ab=<dirA>,<dirB>  after the last state, the GPU cost of two sets of shaders in turn: every
##         material whose shader's file is in dirA or dirB takes that folder's file of the same name,
##         A and B alternating for --rounds=<n> (default 16) rounds of 60 frames; LANDAB lines
##         with the p10 / median / p90 GPU ms of each (p10 is the least disturbed by other programs) (alternating cancels other programs' load drifting)
const STATES := "dry:0,0,0,0,clear,clear;start:.45,.05,0,.8,monsoon,heavy;hour:.85,.7,.6,.8,monsoon,heavy;downpour:1,1,.95,1,monsoon,stormy;after:.25,.6,.3,0,overcast,clear"

func _settle(first: bool) -> void:
	await super._settle(first)
	if args.has("swap"):
		_swap()
		for i in 20: await process_frame
	# The ground water map's history in (a few seconds at most with a fixed level).
	var waited := 0
	while not bool(preload("res://game/weather_ground.gd").map_ready) and waited < 300:
		await process_frame; waited += 1
	var out: String = str(args.get("out", "res://.local/look"))
	var view: String = _view_now
	for item: String in str(args.get("states", STATES)).split(";", false):
		var name := item.get_slice(":", 0)
		var v := item.get_slice(":", 1).split(",")
		var g := Vector4(v[0].to_float(), v[1].to_float(), v[2].to_float(), v[3].to_float())
		_land_ground(g)
		if v.size() > 5:
			# The game's weather at a fixed level: rain in the air, splashes, sky and light.
			_level(v[5])
		elif v.size() > 4 and wv.get("day_night") != null:
			wv.day_night.weather = preload("res://game/weather.gd").preset(v[4])
			wv.day_night.update(wv.world.clock_seconds(), true)
		for i in int(args.get("settle", "45")):
			RenderingServer.global_shader_parameter_set("weather_ground_here", g)
			await process_frame
		await RenderingServer.frame_post_draw
		var file := "%s/%s-%s-%s-%s.png" % [out, _tag_now, str(args.get("time", "12:00")).replace(":", ""), view.replace("@", ""), name]
		root.get_texture().get_image().save_png(file)
		print("LANDLOOK %s %s %s %s -> %s" % [_tag_now, view, name, g, ProjectSettings.globalize_path(file)])
		for i in int(args.get("seq", "0")):
			var until := Time.get_ticks_msec() + 33
			while Time.get_ticks_msec() < until: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(file.trim_suffix(".png") + "-%02d.png" % i)
	if args.has("ab"): await _ab()

## The ground water map at every place: the old globals and GROUND's fixed-level override
## (wetness, standing water, rain), then the four values themselves written as
## weather_ground_here every frame (the saturation the override would step towards slowly).
func _land_ground(g: Vector4) -> void:
	var ground: Node = stage.find_child("WeatherGround", true, false)
	if ground != null and "override" in ground:
		ground.override = Vector3(g.x, g.z, g.w)
	var wet_node: Node = stage.find_child("WeatherWet", true, false)
	if wet_node != null:
		wet_node.override = Vector3(g.x, g.z, g.w)
		for beam in lamp_car.find_children("Headlight", "SpotLight3D", true, false):
			preload("res://game/weather_reflections.gd").wet_beam(beam, g.x)

var _view_now := ""
var _tag_now := ""
func _frame(place: Dictionary, view: String) -> bool:
	_view_now = view
	_tag_now = str(place.tag)
	if view.begins_with("off:"):
		# off:side|up|along>side|up|along (| not commas: views are comma-separated): metres from the place in the track's own frame
		# (side + to the right of the track's + direction), eye > target.
		var parts := view.trim_prefix("off:").split(">")
		var e := parts[0].split("|"); var t := parts[1].split("|")
		var g: TrackGraph = world.graph
		var f: Vector3 = g.tangent(place.edge, place.s, 1); f.y = 0; f = f.normalized()
		var side := f.cross(Vector3.UP)
		var p: Vector3 = place.point
		var origin: Vector3 = wv.coordinate_origin
		lamp_car.visible = false
		var eye := p + side * e[0].to_float() + Vector3.UP * e[1].to_float() + f * e[2].to_float()
		var target := p + side * t[0].to_float() + Vector3.UP * t[1].to_float() + f * t[2].to_float()
		cam.aim(eye - origin, target - origin)
		_view_now = "off"
		return true
	return super._frame(place, view)

var _game: Node = null
func _level(level: String) -> void:
	var W := preload("res://game/weather.gd")
	if _game == null:
		_game = preload("res://tools/weather_look.gd").Stand.new()
		_game.name = "WeatherGame"; _game.wv = wv; _game.world = world; _game.cam = cam
		root.add_child(_game)
	W.apply(_game, level, preload("res://game/railway_render_budget.gd").haze(2200.0, wv.get("horizon") != null))
	var driver = _game.get_node("Weather")
	driver.choice = W.canonical(level)
	driver.snap()

func _ab() -> void:
	var dirs: PackedStringArray = str(args.ab).split(",")
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var times := [[], []]
	for round in int(args.get("rounds", "16")):
		for k in 2:
			_swap_dir(dirs[k])
			for i in 30: await RenderingServer.frame_post_draw
			for i in 60:
				await RenderingServer.frame_post_draw
				times[k].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for k in 2:
		times[k].sort()
		print("LANDAB %s %s %s gpu p10 %.2f ms  median %.2f ms  p90 %.2f ms" % [_tag_now, _view_now, dirs[k], times[k][int(times[k].size() * .1)], times[k][times[k].size() / 2], times[k][int(times[k].size() * .9)]])

## Every material whose shader file name is in `dir` takes that folder's shader.
func _swap_dir(dir: String) -> void:
	var names := {}
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gdshader"): names[f] = load(dir + "/" + f)
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		var mats: Array = [gi.material_override, gi.material_overlay]
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
			for i in (node as MeshInstance3D).get_surface_override_material_count():
				mats.append((node as MeshInstance3D).get_surface_override_material(i))
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count(): mats.append(mesh.surface_get_material(i))
		for m in mats:
			var sm := m as ShaderMaterial
			while sm != null:
				if sm.shader != null and names.has(sm.shader.resource_path.get_file()) and sm.shader != names[sm.shader.resource_path.get_file()]:
					sm.shader = names[sm.shader.resource_path.get_file()]
				sm = sm.next_pass as ShaderMaterial

func _swap() -> void:
	var pairs := {}
	for item: String in str(args.swap).split(",", false):
		var from := item.get_slice("=", 0)
		var shader: Shader = load(item.get_slice("=", 1))
		if shader != null: pairs[from] = shader
	var swapped := 0
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = []
		var gi := node as GeometryInstance3D
		mats.append(gi.material_override)
		mats.append(gi.material_overlay)
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
			for i in (node as MeshInstance3D).get_surface_override_material_count():
				mats.append((node as MeshInstance3D).get_surface_override_material(i))
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count(): mats.append(mesh.surface_get_material(i))
		for m in mats:
			var sm := m as ShaderMaterial
			while sm != null:
				if sm.shader != null and pairs.has(sm.shader.resource_path):
					sm.shader = pairs[sm.shader.resource_path]; swapped += 1
				sm = sm.next_pass as ShaderMaterial
	print("LANDLOOK swapped %d materials" % swapped)
