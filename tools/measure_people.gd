extends "res://tools/people_stand.gd"
## What the new people cost against the old and against nobody, same place, same camera, in both orders (docs/people.md):
##   <godot> --path . --resolution 3840x2160 --disable-vsync --script res://tools/measure_people.gd -- [options]
##   --places=coach,platform,platform_night   (default these; also coach_night, coach_window, coach_window_night)      --count=240    counted for each turn
##   --near=2 --mid=14   metres to which the new people have the full and the middle mesh (to see what it costs)   --no-shadow   none for anybody
## The first run after a change to a shader counts for nothing: the card uses a slow general form of it until its own is made.
##   --out=<folder>  a picture of each turn, --full: at the size it is drawn as well
##   --as=<file>   that in the place of passenger_figure.gdshaderinc from the start: the only fair way to compare two forms (one put in
##                 while it runs never gets the card's fast form: the same text cost 3 ms more)
##   --people=170                   on the platform, within 70 m; in the coach every seat of the cars within reach is taken, 140 at most
## Drawn as the game does it: one batch a piece and level, levels by lod_for(), a plain shadow for whoever stands up to the middle
## level and none for the seated. Says too what loading all pieces takes and how much video memory they hold.
const TURNS := ["none", "old", "new", "new", "old", "none"]
var _groups := {}
const SIZES := {4096: 21.3, 2048: 5.33, 1024: 1.33, 512: .33}      # MB of a BC7 map with its smaller copies
var _wanted := []      # who is to be drawn: after the loading was timed

func _initialize() -> void:
	for text: String in OS.get_cmdline_user_args():
		if text.begins_with("--as="):
			var body := FileAccess.get_file_as_string(text.trim_prefix("--as=")); var top := "shader_type spatial;\nrender_mode %s;\n" % "cull_back"
			for one: Array in [[People.CLOTH, ""], [People.HEAD, "#define HAIR\n"], [People.SHADER, "#define HAIR\n#define CUTS\n"]]: (one[0] as Shader).code = top + one[1] + body
	_loading()
	super._initialize()
	var places := []
	for p: String in str(args.get("places", "coach,platform,platform_night")).split(","): places.append("cost_" + p)
	args.views = ",".join(places)

func _frame(place: Dictionary, name: String) -> bool:
	if not name.begins_with("cost_"): return super._frame(place, name)
	var what := name.trim_prefix("cost_")
	super._frame(place, {coach = "st_coach_day_1.5_0", coach_night = "st_coach_night_1.5_0", coach_window = "st_coach_day_1.5_0", coach_window_night = "st_coach_night_1.5_0", platform = "st_noon_1.5_0", platform_night = "st_lamp_1.5_0"}[what])
	for node in _shown: node.queue_free()
	_shown.clear(); _view_now = name
	_groups = {none = [], old = [], new = []}
	if what.begins_with("coach"):
		var mine := _at_window() if what.contains("window") else -1
		var cars := []
		for c in view.cars.size():
			for i in play.train.passengers.cars[c].seats.size(): play.train.passengers.cars[c].seats[i] = -1
			cars.append(c)
		var seats := []
		for c: int in cars:
			var list: Array = view.specs[c].passengers
			for i in list.size():
				var s: Dictionary = list[i]
				var at: Transform3D = view.cars[c].global_transform * Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized()), Vector3(s.position[0], s.position[1], s.position[2]))
				var d := at.origin.distance_to(cam.global_position)
				if d > .51 and d < 100.0 and c * 1000 + i != mine: seats.append([d, c * 1000 + i, at])
		seats.sort()
		_wanted = [seats.slice(0, 140), true, 0.0]
	else:
		var spot: Array = _spots[what != "platform"]; var r := RandomNumberGenerator.new(); r.seed = 11; var list := []
		var forward: Vector3 = world.graph.tangent(spot[0], spot[1], 1); forward.y = 0; forward = forward.normalized(); var out: Vector3 = forward.cross(Vector3.UP) * spot[3]
		for i in int(str(args.get("people", "170"))):
			var along := r.randf_range(-6.0, 70.0)
			var ground: Vector3 = world.graph.position(spot[0], spot[1]) + forward * along + out * r.randf_range(1.6, 5.5) + Vector3.UP * 1.27 - wv.coordinate_origin
			var at := Transform3D(Basis(Vector3.UP, r.randf() * TAU), ground)
			if at.origin.distance_to(cam.global_position) > .8: list.append([at.origin.distance_to(cam.global_position), i, at])
		list.sort()
		_wanted = [list, false, 65536.0 if what != "platform" else 128.0]
	return true

## The camera on a window seat, as a passenger looks along the coach most of the time; who sits there is told, and left out.
func _at_window() -> int:
	var list: Array = view.specs[_car].passengers; var best := -1; var most := -INF
	for i in list.size():
		var s: Dictionary = list[i]; var ahead: float = -s.position[2] * signf(s.forward[2])
		var worth := absf(s.position[0]) * 10.0 + minf(ahead, 6.0)
		if worth > most: most = worth; best = i
	var one: Dictionary = list[best]; var forward := Vector3(one.forward[0], 0, one.forward[2]).normalized()
	var eye := Vector3(one.position[0], one.position[1] + 1.17, one.position[2]); var car: Transform3D = view.cars[_car].global_transform
	_aim(car * eye, car * (eye + forward * 4.0 + Vector3(-signf(eye.x) * 1.3, -.35, 0)))
	cam.fov = 70
	return _car * 1000 + best

func _fill(places: Array, seated: bool, flags: float) -> void:
	for who: String in ["old", "new"]:
		var batches := {}; var plain := 0; var stand_ins := 0
		for one: Array in places:
			var id: int = one[1] * 37 + 5; var role: String = Figures.rider(id)
			var pieces: Array = People.cast(role, id, seated) if who == "new" else []
			# (Whoever has no clothes made yet is counted in those of another, or the new people would look cheaper than they'll be.)
			if who == "new" and pieces.is_empty() and not args.has("as-in-game"):
				for other: String in ["man_mundu", "woman_churidar", "woman_sari"]:
					if pieces.is_empty(): pieces = People.cast(other, id, seated); stand_ins += 1 if not pieces.is_empty() else 0
			if who == "new" and pieces.is_empty(): plain += 1
			var names: Array = People.with_cut(pieces) if not pieces.is_empty() else [Figures.kind(role, seated)]
			var mid := float(str(args.get("mid", Figures.LOD_MID_NEW)))
			var near: float = float(str(args.get("near", Figures.LOD_NEAR_NEW))) if who == "new" else Figures.LOD_NEAR
			var level := 0 if one[0] <= near else 1 if one[0] <= (mid if who == "new" else Figures.LOD_MID) else 2
			var data := Figures.custom(Figures.seed_of(id), 0, 0, 0); data.a += flags; var at: Transform3D = one[2]
			if pieces.size() > 1 and seated:
				var way: Dictionary = People.sitting(id, pieces, view.formation[one[1] / 1000].model, one[1] % 1000)
				data.g = way.g; at = at * way.place
				if way.thing != "" and level < 2: names = names + [way.thing]
			if who == "new" and one[0] > Figures.LOD_FAR_NEW and People.whole(names) != "": names = [People.whole(names)]
			for name: String in names:
				if level == 2: name = People.far(name)
				if level > Figures.figure(name).get("last", 9): continue
				for key: Array in [[name, level]] + ([[name, 3]] if not Figures.figure(name).has("last") and not seated and level < 2 and not args.has("no-shadow") else []):
					batches.get_or_add(key, []).append([at * Figures.figure(name).pose, data])
		for key: Array in batches:
			var f: Dictionary = Figures.figure(key[0]); var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
			mm.mesh = f.meshes[key[1] if key[1] < 3 else f.meshes.size() - 1]; mm.instance_count = batches[key].size()
			for i in batches[key].size(): mm.set_instance_transform(i, batches[key][i][0]); mm.set_instance_custom_data(i, batches[key][i][1])
			var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.layers = 3; node.visible = false
			if not str(key[0]).begins_with("pax_"): node.material_override = f.get("shadow", f.material) if key[1] == 3 else f.material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if key[1] == 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stage.add_child(node); _groups[who].append(node); _shown.append(node)
		print("COST %s %s: %d people in %d batches%s" % [_view_now, who, places.size(), batches.size(), (", %d of them still old figures" % plain if plain > 0 else "") + (", %d in the clothes of another role" % stand_ins if stand_ins > 0 else "")])
	Figures.set_time(12.0)

## Before anything else is made, or the game's crowd has read them already. What a start without them needs is not in it.
func _loading() -> void:
	RenderingServer.force_sync()
	var before := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED); var from := Time.get_ticks_usec()
	var names: Array = People.all_pieces(); var each := []
	for name: String in names:
		var began := Time.get_ticks_usec(); People.piece(name); each.append("%s %.0f" % [name, (Time.get_ticks_usec() - began) * .001])
	RenderingServer.force_sync()
	# (The engine's own count comes too late to be asked here.)
	var maps := {}; var total := 0.0
	for name: String in names:
		for map: String in ["colour_tex", "normal_tex", "orm_tex"]:
			var t = People.piece(name).material.get_shader_parameter(map)
			if t is Texture2D: maps[t] = SIZES.get(t.get_width(), 0.0)
	for t in maps: total += maps[t]
	print("COST their maps: %d, %.0f MB; the fabrics and weaves of all beside it" % [maps.size(), total])
	print("COST loading %d pieces: %.0f ms, %.0f MB of video memory (ms each: %s)" % [names.size(), (Time.get_ticks_usec() - from) * .001, (RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) - before) / 1048576.0, ", ".join(each)])

func _settle(first: bool) -> void:
	if _view_now.begins_with("cost_"):
		if not _wanted.is_empty(): _fill(_wanted[0], _wanted[1], _wanted[2]); _wanted = []
	if not _view_now.begins_with("cost_"): await super._settle(first); return
	await super._settle(false)      # (a minute: some scenery work never ends here, and both orders are measured)
	print("COST after %d s, scenery still at work: %s" % [Time.get_ticks_msec() / 1000, wv.loading or wv.has_pending_work()])
	var rid := root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(rid, true)
	var frames := int(str(args.get("count", "240"))); var all := {none = [], old = [], new = []}; var turns := []
	for who: String in (["none", "new"] if args.has("short") else TURNS):
		for g: String in _groups: for node: Node3D in _groups[g]: node.visible = g == who
		for i in 45: await process_frame
		if all[who].is_empty() and args.has("out"):      # (what was measured is what is to be seen: a shader that draws nothing is cheap)
			var picture := root.get_texture().get_image()
			if args.has("full"): picture.save_png(ProjectSettings.globalize_path(str(args.out)).path_join("%s_%s_full.png" % [_view_now, who]))
			picture.resize(1920, 1080)
			picture.save_jpg(ProjectSettings.globalize_path(str(args.out)).path_join("%s_%s.jpg" % [_view_now, who]), .9)
			for i in 30: await process_frame
		var gpu := []; var worst := 0.0; var last := Time.get_ticks_usec()
		for i in frames:
			await process_frame
			var now := Time.get_ticks_usec(); worst = maxf(worst, (now - last) * .001); last = now
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME); var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		all[who].append_array(gpu); gpu.sort()
		turns.append("%s %.2f" % [who, gpu[gpu.size() / 2]])
		print("COST %3d s %s %s: gpu median %.2f ms, 95%% %.2f, longest frame %.1f ms, %d draws, %.2f M triangles" % [Time.get_ticks_msec() / 1000, _view_now, who, gpu[gpu.size() / 2], gpu[int(gpu.size() * .95)], worst, draws, triangles * 1e-6])
	var m := {}
	for who: String in all: all[who].sort(); m[who] = all[who][all[who].size() / 2] if not all[who].is_empty() else 0.0
	if args.has("short"): return
	print("COST %s RESULT: old people %.2f ms, new people %.2f ms, more by %.2f ms (nobody %.2f; turns: %s)" % [_view_now, m.old - m.none, m.new - m.none, m.new - m.old, m.none, ", ".join(turns)])
