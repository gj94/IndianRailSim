extends "res://tools/look_cab.gd"
## Out of a passenger's window (docs/window-mirrors.md): a train of the game standing or running in its own scenery, light and
## weather, its people in their seats, the camera at a seat. On top of look_cab.gd and land_look.gd:
##   <godot> --path . --resolution 1600x900 --script res://tools/look_window.gd -- --at=between:KYJ-OCR --stock=lhb --coach=lhb_3a \
##       --views=win_0,win_0_40 --aa --time=21:00 --states=dry:0,0,0,0,clear,clear
##   --coach=<model>    the first car of that model in the rake (default the first with seats)
##   --empty            nobody in the seats
##   --before=<m>       the train stands this far before the place (at a signal: signal:<CODE>#<n>); --aspect=red|yellow|green
##   --mirror=both      each picture without the mirror too (<name>+plain.png)
##   --turned=<deg>    the head turned: <name>+fresh.png and, with the glass drawn before the turn, <name>+kept.png
##   --gpu-glass=<n>    n rounds of 50 frames with the sealed glass from outside as it was and as it is; a WINDOWGPU line
##   --gpu-turned=<n>   the same with and without the sheets of glass turned round (game/turned_panes.gd)
##   --gpu-mirror=<n>   n rounds of 60 frames with and without in turn; a WINDOWGPU line
##   --rake=passenger   the ICF or LHB rake with 2S coaches
##   A state's weather level may carry an hour: dusk:0,0,0,0,clear,clear@18:30 (one run, many hours),
##   then an aspect for the signals and a word for no mirror: plain:0,0,0,0,clear,clear@21.00@yellow@off
##   Place tunnel:<id>  the front of the train 60 m short of the far end of a tunnel (data/terrain/tunnels.json)
## Views: win_<seat>[_<degrees>[_<x~y~z>]]: from the seat, turned from straight out towards the train's front, the head moved
## metres to the right, up and forward in the coach's own frame. Before it <model>!, for a coach of that model. Those of look_cab.gd too.
## out_<metres>[_<full|far>]: that coach from outside, from the sunny side; beyond 200 m with a long lens, as the game draws it
## there, or in full, or in its far form (--side=1|-1, --ahead=, --rise= where from; --bare without plants, which mostly hide it). "@off" of a state then shows the sealed glass as it was before game/sealed_glass.gd.
const Crowd := preload("res://game/passenger_crowd.gd")
var crowd: Node3D
var _car := -1

func _make(place: Dictionary) -> void:
	if args.has("before"):
		var way := int(str(args.get("dir", "1")).to_int()); var there := _along(place.edge, place.s, -way, float(args.before))
		place = place.duplicate(); place.edge = there.edge; place.s = there.s
	# (The road behind a train on a one-way line leads the wrong way: allowed while it is put down, or its tail finds no track.)
	var one_way := {}
	for id: String in world.graph.edges:
		one_way[id] = world.graph.edges[id].allowed_dir; world.graph.edges[id].allowed_dir = 0
	# The farthest coach that is looked at stands at the place, the train before it.
	var farthest := 0
	if "!" in str(args.get("views", "")):
		var rake: Array = Fleet.formation(str(args.stock), str(args.get("rake", "")))
		for name: String in str(args.views).split(","):
			for i in rake.size():
				if rake[i].model == name.get_slice("!", 0): farthest = maxi(farthest, i); break
	if farthest > 0:
		var on := _along(place.edge, place.s, int(str(args.get("dir", "1")).to_int()), farthest * 23.5)
		place = place.duplicate(); place.edge = on.edge; place.s = on.s
	super._make(place)
	for id: String in one_way: world.graph.edges[id].allowed_dir = one_way[id]
	if args.has("where"):
		print("LOOKWINDOW place %s %.0f, path %s, length %.0f, farthest %d" % [place.edge, place.s, play.train.path.map(func(e): return "%s %.0f" % [e.edge, world.graph.edges[e.edge].length]), play.train.length, farthest])
		print("LOOKWINDOW steps ", range(1, view.cars.size()).map(func(i): return roundi(view.cars[i].global_position.distance_to(view.cars[i - 1].global_position))))
	for i in range(1, farthest + 1):
		if view.cars[i].global_position.distance_to(view.cars[i - 1].global_position) < 12.0: print("LOOKWINDOW ERROR: coach %d stands in coach %d" % [i, i - 1])
	var want := str(args.get("coach", ""))
	for i in view.formation.size():
		if (want.is_empty() and not view.specs[i].passengers.is_empty()) or view.formation[i].model == want: _car = i; break
	if _car < 0: print("LOOKWINDOW ERROR: no %s in this train" % want); _car = 0
	view.passenger_coach = _car

func _place(text: String) -> Dictionary:
	if not text.begins_with("tunnel:"): return super._place(text)
	for t: Dictionary in preload("res://game/geographic_tunnels.gd").all():
		if t.id != text.trim_prefix("tunnel:"): continue
		var s: float = t.end - 60.0; var best := {}
		for id: String in world.graph.edges:
			var e: Dictionary = world.graph.edges[id]
			if "_DEPOT_" in id or not e.has("chainage_start") or s < minf(e.chainage_start, e.chainage_end) or s > maxf(e.chainage_start, e.chainage_end): continue
			if best.is_empty() or absf(e.lateral) < absf(best.e.lateral): best = {id = id, e = e}
		if best.is_empty(): return {}
		var along: float = (s - best.e.chainage_start) / (best.e.chainage_end - best.e.chainage_start) * best.e.length
		return {tag = "tunnel_" + t.id, point = world.graph.position(best.id, along), edge = best.id, s = along}
	return {}

func _level(level: String) -> void:
	var more := level.split("@")
	if more.size() > 1: world.clock_start = _clock(more[1].replace(".", ":")) - world.time
	if more.size() > 2: args["aspect"] = more[2]
	var mirror = play.find_child("NightMirror", true, false) if play != null else null
	if mirror != null and not args.has("gpu-mirror"): mirror.hidden = more.size() > 3
	if view != null: _old_glass(more.size() > 3)
	super._level(level.get_slice("@", 0))

func _people() -> void:
	if crowd != null or args.has("empty"): return
	for person in preload("res://game/passenger_figures.gd").PEOPLE: preload("res://game/passenger_figures.gd").figure("pax_" + person)
	crowd = Crowd.new(); play.add_child(crowd); crowd.setup(play); play.passenger_crowd = crowd
	var service := {cars = [], side = 1, door_open = 0.0, phase = "none", events = [], left = [], road = "", visit = 0, elapsed = 0.0}
	var next := 7
	for i in view.formation.size():
		var seats := []; var ids := []
		for s in view.specs[i].passengers.size():
			next = (next * 7919 + 131) % 104729
			seats.append(next % 100 - 45); ids.append(next)
		service.cars.append({model = view.formation[i].model, seats = seats, ids = ids})
	play.train.passengers = service
	# The faces at the windows (game/train_life.gd) ask the game whether the crowd draws a coach's seats. Without one they stayed,
	# people of their own making, in the same seats: two men in one at noon, one at dusk, when fewer faces show.
	var life = preload("res://game/train_life.gd")._manager
	if life != null and not args.has("faces-too"): life._game_checked = true; life._game = play

func _process(delta: float) -> bool:
	super._process(delta)
	if crowd != null: crowd.update()
	# (An outside camera near a coach lights its lamps, as game/main.gd does.)
	if view != null and _view_now.begins_with("out_") and cam != null: view.look_inside(cam.global_position)
	return false

## (Just before the frame is drawn: the railway sets its own signals every frame, and plants come as they are loaded.)
func _show_aspect() -> void:
	if args.has("bare") and view != null and _view_now.begins_with("out_"):
		for node: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
			if node.visible and node.get_parent() != crowd and not ["track", "sleeper", "rail", "ballast"].any(func(w: String) -> bool: return w in str(node.name).to_lower()) and not view.cars.any(func(c: Node) -> bool: return c.is_ancestor_of(node)): node.visible = false
	if args.has("aspect") and wv != null:
		var shows := ["red", "yellow", "green"].find(str(args.aspect))
		for sid in wv.signal_lamps: preload("res://game/signal_asset.gd").apply(wv.signal_lamps[sid], shows)

func _settle(first: bool) -> void:
	if not RenderingServer.frame_pre_draw.is_connected(_show_aspect): RenderingServer.frame_pre_draw.connect(_show_aspect)
	await super._settle(first)
	if play == null: return
	var mirror = play.find_child("NightMirror", true, false)
	if args.has("mirror"):
		mirror.hidden = true
		for i in 12: await process_frame
		await RenderingServer.frame_post_draw
		var file := "%s/%s-%s-%s+plain.png" % [str(args.get("out", "res://.local/look")), _tag_now, str(args.get("time", "12:00")).replace(":", ""), _view_now]
		root.get_texture().get_image().save_png(file)
		mirror.hidden = false
		for i in 20: await process_frame
	if args.has("turned"):
		# The head turned by so many degrees: once with the glass drawn for it (+fresh), once with what was drawn before the turn (+kept).
		var at := cam.global_transform; var to := at * Transform3D(Basis(Vector3(.3, 1, 0).normalized(), deg_to_rad(float(args.turned))), Vector3.ZERO)
		var name := "%s/%s-%s-%s" % [str(args.get("out", "res://.local/look")), _tag_now, str(args.get("time", "12:00")).replace(":", ""), _view_now]
		cam.global_transform = to
		for i in 20: await RenderingServer.frame_post_draw
		mirror.always = true
		for i in 3: await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(name + "+fresh.png")
		cam.global_transform = at
		for i in 6: await RenderingServer.frame_post_draw
		mirror.always = false; mirror._since = 0; cam.global_transform = to
		await RenderingServer.frame_post_draw
		print("LOOKWINDOW kept: %d frames since the picture, turned %s" % [mirror._since, mirror._over[0].get_shader_parameter("turned")])
		root.get_texture().get_image().save_png(name + "+kept.png")
		cam.global_transform = at
	if args.has("gpu-turned"):
		var rid := root.get_viewport_rid(); var times := [[], []]; var turned: Array = root.find_children("Visual_TURNED_PANES", "MeshInstance3D", true, false)
		RenderingServer.viewport_set_measure_render_time(rid, true); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for round in int(args["gpu-turned"]):
			for k in [0, 1] if round % 2 == 0 else [1, 0]:
				for node: MeshInstance3D in turned: node.visible = k == 1
				for i in 12: await RenderingServer.frame_post_draw
				for i in 50:
					await RenderingServer.frame_post_draw
					times[k].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		for t: Array in times: t.sort()
		print("WINDOWGPU turned panes (%d cars) %s %s: without %.3f ms, with %.3f ms (%+.3f)" % [turned.size(), _tag_now, _view_now, times[0][times[0].size() / 2], times[1][times[1].size() / 2], times[1][times[1].size() / 2] - times[0][times[0].size() / 2]])
	if args.has("gpu-glass"):
		var rid := root.get_viewport_rid(); var times := [[], []]
		RenderingServer.viewport_set_measure_render_time(rid, true); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for round in int(args["gpu-glass"]):
			for k in [0, 1] if round % 2 == 0 else [1, 0]:
				_old_glass(k == 0)
				for i in 12: await RenderingServer.frame_post_draw
				for i in 50:
					await RenderingServer.frame_post_draw
					times[k].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		for t: Array in times: t.sort()
		print("WINDOWGPU outside glass %s %s: old %.3f ms, new %.3f ms (%+.3f)" % [_tag_now, _view_now, times[0][times[0].size() / 2], times[1][times[1].size() / 2], times[1][times[1].size() / 2] - times[0][times[0].size() / 2]])
	if args.has("hitch"): await _hitch()
	if args.has("room"): await _room(mirror)
	if args.has("gpu-mirror"):
		# The window's own time and the small picture's.
		var rid := root.get_viewport_rid(); var ways := ["without", "with", "nobody mirrored", "only the panes", "with MSAA", "coarse", "as in play, still"]; var times := [[], [], [], [], [], [], []]; var own := [[], [], [], [], [], [], []]
		RenderingServer.viewport_set_measure_render_time(rid, true); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for round in int(args["gpu-mirror"]):
			for k in range(7) if round % 2 == 0 else range(6, -1, -1):
				mirror.hidden = k == 0
				await process_frame; await process_frame
				while k > 0 and mirror._panes == null: await process_frame
				for i in 25: await RenderingServer.frame_post_draw
				var small := RID() if mirror.picture == null else mirror.picture.get_viewport_rid() as RID
				if small.is_valid(): RenderingServer.viewport_set_measure_render_time(small, true)
				mirror.always = k != 6
				if k > 0:
					mirror.picture.msaa_3d = Viewport.MSAA_2X if k == 4 else Viewport.MSAA_DISABLED
					mirror.fine = 0.0 if k == 5 else 3.6; mirror._seen_from = []
					mirror._images.visible = k != 3
					for node: Node3D in mirror._images.find_children("People*", "", true, false): node.visible = k != 2
				for i in 5: await RenderingServer.frame_post_draw
				for i in 50:
					await RenderingServer.frame_post_draw
					# (Not drawn this frame: it says the last time it took.)
					var extra := RenderingServer.viewport_get_measured_render_time_gpu(small) if k > 0 and small.is_valid() and (mirror.always or mirror._since == 0) else 0.0
					times[k].append(RenderingServer.viewport_get_measured_render_time_gpu(rid) + extra); own[k].append(extra)
		# The script's own time a frame, still and with the head moving.
		if view.passenger_on:
			var took := [0, 0]
			for k in 2:
				for i in 100:
					if k == 1: mirror._seen_from = []; mirror._drawn = []
					var began := Time.get_ticks_usec(); mirror.update(_car, 0.0); took[k] += Time.get_ticks_usec() - began
			print("WINDOWCPU %s %s: %.3f ms a frame still, %.3f ms with the head moving" % [_tag_now, _view_now, took[0] / 100000.0, took[1] / 100000.0])
		for t: Array in times + own: t.sort()
		for k in 7: print("WINDOWGPU %s %s %s: %s %.3f ms (%+.3f, in the mean %+.3f), of it the small picture %.3f" % [_tag_now, _view_now, root.size, ways[k], times[k][times[k].size() / 2], times[k][times[k].size() / 2] - times[0][times[0].size() / 2], _mean(times[k]) - _mean(times[0]), own[k][own[k].size() / 2]])

var _across := {}
func _old_glass(old: bool) -> void:
	for car: Array in view.glass:
		for pane: Dictionary in car:
			var m := pane.exterior as ShaderMaterial
			if m == null or (not _across.has(m) and m.get_shader_parameter("sealed_across") == null): continue
			if not _across.has(m): _across[m] = m.get_shader_parameter("sealed_across")
			m.set_shader_parameter("sealed_across", Vector4() if old else _across[m])

func _outside(name: String) -> bool:
	var parts := name.split("_"); var metres := parts[1].to_float(); var how := parts[2] if parts.size() > 2 else "far" if metres > 200.0 else "full"
	view.set_cab_view(false); view.set_passenger_view(false); view.passenger_seat = false; play.cam.mode = 0
	for i in view.cars.size():
		preload("res://game/far_train.gd").show(view.far_forms[i], how == "far")
		for mesh in view.interior_meshes[i]: mesh.visible = metres < 65.0
	var car: Transform3D = view.cars[_car].global_transform; var side := float(args.get("side", "1"))
	var from := car * (Vector3(side * .8, .0, float(args.get("ahead", ".6"))).normalized() * (metres + 1.6) + Vector3(0, 2.4 + metres * float(args.get("rise", ".03")), 0))
	cam.near = .05; cam.fov = clampf(rad_to_deg(2.0 * atan(5.5 / metres)), 4.0, 60.0)
	cam.global_transform = Transform3D(Basis.looking_at(car * Vector3(0, 2.2, 0) - from, Vector3.UP), from)
	return true

func _frame(place: Dictionary, name: String) -> bool:
	if not "win_" in name and not "out_" in name: return super._frame(place, name)
	if view == null: _make(place)
	if "!" in name:
		var want := name.get_slice("!", 0); name = name.get_slice("!", 1); _car = -1
		for i in view.formation.size():
			if view.formation[i].model == want: _car = i; break
		if _car < 0: print("LOOKWINDOW ERROR: no %s in this train" % want); return false
	lamp_car.visible = false
	_view_now = name; _tag_now = str(args.get("tag", str(view.formation[_car].model)))
	_people()
	if name.begins_with("out_"): return _outside(name)
	var parts := name.split("_")
	var seat := parts[1].to_int(); var turn := parts[2].to_float() if parts.size() > 2 else 0.0
	view.set_cab_view(false); view.passenger_seat = true; view.passenger_seat_index = seat; view.passenger_coach = _car
	view.set_passenger_view(true); play.cam.mode = 2
	var spec: Dictionary = view.specs[_car].passengers[seat]
	if crowd != null: play.train.passengers.cars[_car].seats[seat] = -1
	var eye := Vector3(spec.position[0], spec.position[1] + 1.12, spec.position[2])
	var seated := eye
	if parts.size() > 3: var d := parts[3].split("~"); eye += Vector3(d[0].to_float(), d[1].to_float(), d[2].to_float())
	var out := Vector3(signf(eye.x) if absf(eye.x) > .3 else 1.0, -.03, 0).rotated(Vector3.UP, 0.0)
	var a := deg_to_rad(turn); out = Vector3(out.x * cos(a), -.03, -sin(a))
	# No degrees given: at the middle of the nearest pane on that side.
	if parts.size() < 3 or parts[2].is_empty():
		var copy = load("res://assets/models/ported/mirror/%s.res" % view.formation[_car].model); var best := INF; var way := signf(out.x)
		for side: Dictionary in copy.get_meta("sides"):
			for w: Rect2 in side.windows:
				var at := Vector3(side.sign * side.plane, w.get_center().y, w.get_center().x); var off := absf(at.z - eye.z) + (0.0 if side.sign == way else 100.0) + (5.0 if w.get_area() < .1 else 0.0)
				if off < best: best = off; out = at - seated
		if absf(out.z) > absf(out.x) * 1.4: out.z = signf(out.z) * absf(out.x) * 1.4
		print("LOOKWINDOW %s seat %d: eye %s, looks %s" % [view.formation[_car].model, seat, eye, out])
	var car: Transform3D = view.cars[_car].global_transform
	cam.near = .05; cam.fov = float(args.get("fov", "70"))
	cam.global_transform = Transform3D(Basis.looking_at(car.basis * out, car.basis.y), car * eye)
	return true

## --hitch: how long single frames take while a coach is entered for the first time at night, its panes come into view, and go
## again; with --no-window-mirrors in a second run to compare. WINDOWHITCH lines.
func _hitch() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var mirror = play.find_child("NightMirror", true, false); var at := cam.global_transform; var away := at * Transform3D(Basis(Vector3.UP, PI * .5), Vector3.ZERO)
	print("WINDOWREADY %.1f ms" % mirror.ready_ms)
	var steps := []
	for i in view.formation.size():
		if view.specs[i].passengers.size() > 0 and not steps.any(func(s): return view.formation[s[0]].model == view.formation[i].model): steps.append([i, "enter"])
	# --hitch-first=lhb_1a: this one is entered first.
	if args.has("hitch-first"): steps.sort_custom(func(a, b): return view.formation[a[0]].model == str(args["hitch-first"]) and view.formation[b[0]].model != str(args["hitch-first"]))
	var rid := root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(rid, true)
	const MADE := [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]
	play.cam.mode = 1; view.set_passenger_view(false); view.set_cab_view(true)
	for i in 60: await RenderingServer.frame_post_draw
	for step: Array in steps:
		var car: int = step[0]; var seat: Dictionary = view.specs[car].passengers[0]; var frame: Transform3D = view.cars[car].global_transform
		var eye := frame * Vector3(seat.position[0], seat.position[1] + 1.12, seat.position[2]); var side := signf(seat.position[0]) if absf(seat.position[0]) > .3 else 1.0
		var out := Transform3D(Basis.looking_at(frame.basis * Vector3(side, 0, -.4).normalized(), frame.basis.y), eye); var aisle := Transform3D(Basis.looking_at(frame.basis * Vector3(0, -1, -.05).normalized(), frame.basis.z), eye)
		for part in ["enter", "turn away", "turn back"]:
			var script := Time.get_ticks_usec()
			if part == "enter":
				view.set_cab_view(false); view.passenger_seat = true; view.passenger_seat_index = 0; view.passenger_coach = car; view.set_passenger_view(true); play.cam.mode = 2
			cam.global_transform = aisle if part == "turn away" else out
			script = Time.get_ticks_usec() - script
			var took := []; var why := []; var last := Time.get_ticks_usec(); var made := MADE.map(func(m): return Performance.get_monitor(m))
			for i in 90:
				await process_frame
				var now := Time.get_ticks_usec(); took.append((now - last) * .001); last = now
				var new := MADE.map(func(m): return Performance.get_monitor(m)); var more := []
				for k in new.size(): more.append(int(new[k] - made[k]))
				made = new
				why.append("frame set-up %.1f, scene on the processor %.1f, graphics card %.1f, own scripts %.1f ms, programs made %s" % [RenderingServer.get_frame_setup_time_cpu(), RenderingServer.viewport_get_measured_render_time_cpu(rid), RenderingServer.viewport_get_measured_render_time_gpu(rid), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, more])
			var worst := 0
			for i in took.size(): if took[i] > took[worst]: worst = i
			var sorted := took.duplicate(); sorted.sort()
			print("WINDOWHITCH %s, %s: worst %.1f ms (frame %d), next %.1f, median %.1f; mirror %s" % [view.formation[car].model, part, took[worst], worst, sorted[-2], sorted[45], "off" if mirror.off else "on"])
			if part == "enter":
				print("WINDOWWHY %s: switching the view %.1f ms" % [view.formation[car].model, script * .001])
				for i in 5: print("WINDOWWHY %s frame %d: %.1f ms; %s" % [view.formation[car].model, i, took[i], why[i]])

func _mean(a: Array) -> float: return a.reduce(func(x, y): return x + y, 0.0) / a.size()

## --room: is the mirrored room as bright as the real one? Each pane near the seat, whole: the light copy with its people as the
## pane's picture has them, and the real coach as that glass sees it (from the eye turned over in the pane), both in linear light,
## before the glass takes its share; the room also with the lamps' shadows weaker. WINDOWROOM lines, and a picture of each pane:
## room as it is, room without shadows, copy.
func _room(mirror) -> void:
	const DARK := [-1.0, 1.0, .6, .3, 0.0] # (-1: as the game has them)
	var car: Transform3D = view.cars[_car].global_transform; var model: String = view.formation[_car].model
	var eye: Vector3 = car.affine_inverse() * cam.global_position; var held := cam.global_transform
	var shots := []
	for i in 2:
		var shot := SubViewport.new(); shot.use_hdr_2d = true; shot.world_3d = root.world_3d if i == 0 else mirror.picture.find_world_3d(); shot.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for what in ["positional_shadow_atlas_size", "positional_shadow_atlas_16_bits", "positional_shadow_atlas_quad_0", "positional_shadow_atlas_quad_1", "positional_shadow_atlas_quad_2", "positional_shadow_atlas_quad_3"]: shot.set(what, root.get(what))
		root.add_child(shot)
		var eyes := Camera3D.new(); shot.add_child(eyes); eyes.cull_mask = cam.cull_mask if i == 0 else 0xFFFFF; eyes.current = true
		var env: Environment = ((cam.environment if cam.environment != null else root.world_3d.environment) if i == 0 else mirror._camera.environment).duplicate()
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.tonemap_exposure = 1.0; env.glow_enabled = false; env.adjustment_enabled = false
		eyes.environment = env; if i == 0: eyes.attributes = cam.attributes
		shots.append([shot, eyes])
	var kept = load("res://assets/models/ported/mirror/%s.res" % model)
	# [angle: light of the room per shadow, of the copy, points, points where the copy is brighter; the same of people alone]
	var sums := {}; var sheets := []; var were := []
	for lamp: OmniLight3D in view._interior_fixtures: were.append(lamp.shadow_opacity)
	for side: Dictionary in kept.get_meta("sides"):
		if side.sign * eye.x < 0.0: continue
		var plane: float = side.sign * side.plane; var away := absf(plane - eye.x)
		for w: Rect2 in side.windows:
			if w.size.y < .14 or absf(w.get_center().x - eye.z) > 2.6: continue
			var middle := Vector3(plane, w.get_center().y, w.get_center().x); var size := Vector2i(480, maxi(int(480 * w.size.y / w.size.x), 16))
			cam.global_transform = Transform3D(Basis.looking_at(car.basis * (middle - eye), car.basis.y), car * eye)
			var images := []
			for k in DARK.size() + 2:
				var real: bool = k < DARK.size(); var shot: SubViewport = shots[0 if real else 1][0]; var eyes: Camera3D = shots[0 if real else 1][1]; shot.size = size
				if real:
					for i in 4: view._interior_fixtures[i].shadow_opacity = DARK[k] if DARK[k] >= 0.0 else were[i]
					eyes.global_transform = car * Transform3D(Basis.looking_at(Vector3(-side.sign, 0, 0), Vector3.UP), Vector3(2.0 * plane - eye.x, eye.y, eye.z))
				else: eyes.global_transform = Transform3D(Basis.looking_at(Vector3(side.sign, 0, 0), Vector3.UP), eye)
				eyes.set_frustum(w.size.y, Vector2((middle.z - eye.z) * (-side.sign if real else side.sign), middle.y - eye.y), away + .03, 60.0)
				for i in 14 if k in [0, 5] else 5: await process_frame
				if not real:
					# (All of the copy, and in the last turn only the people.)
					for one: Dictionary in mirror._sides:
						one.image.visible = one.plane == side.plane
						for piece: Array in one.pieces: piece[0].transparency = 0.0; piece[0].visible = k == DARK.size(); piece[1].visible = false
				await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
				var image := shot.get_texture().get_image(); image.convert(Image.FORMAT_RGBF)
				if not real: image.flip_x()
				images.append(image)
			for i in 4: view._interior_fixtures[i].shadow_opacity = were[i]
			for one: Dictionary in mirror._sides: one.image.visible = true
			mirror._seen_from = []
			for y in range(0, size.y, 3): for x in range(0, size.x, 3):
				# (Seen from outside: the picture's left is towards +z on the right-hand side.)
				var z: float = middle.z + (x / float(size.x) - .5) * w.size.x * signf((Basis.looking_at(Vector3(-side.sign, 0, 0), Vector3.UP).x).z)
				var degrees := rad_to_deg(atan(Vector2(z - eye.z, w.end.y - w.size.y * y / size.y - eye.y).length() / away))
				var bins := ["all"]
				if degrees < 30.0: bins.append("straight")
				if degrees > 52.0 and degrees < 68.0: bins.append("at 60")
				if images[6].get_pixel(x, y).get_luminance() > .004: bins = ["people"]
				var row := []
				for image: Image in images: row.append(image.get_pixel(x, y).get_luminance())
				for name in bins:
					if not sums.has(name): sums[name] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0, 0, 0]
					for i in 6: sums[name][i] += row[i]
					sums[name][6] += 1; sums[name][7] += int(row[5] > row[0] * 1.3 + .01); sums[name][8] += int(row[5] > row[2] * 1.3 + .01)
			sheets.append([images[0], images[4], images[5]])
	for name: String in sums:
		var s: Array = sums[name]; var n: float = s[6]
		print("WINDOWROOM %s %s %s: room %.3f (shadows at 1 %.3f, .6 %.3f, .3 %.3f, none %.3f); copy %.3f (%.2f of the room, %.2f at .6); copy clearly brighter on %.0f %% now, %.0f %% at .6; %d points" % [model, _view_now, name, s[0] / n, s[1] / n, s[2] / n, s[3] / n, s[4] / n, s[5] / n, s[5] / maxf(s[0], .001), s[5] / maxf(s[2], .001), 100.0 * s[7] / n, 100.0 * s[8] / n, n])
	var high := 0; for sheet: Array in sheets: high += sheet[0].get_height() + 6
	var whole := Image.create(480 * 3 + 12, maxi(high, 8), false, Image.FORMAT_RGBF); var top := 0
	for sheet: Array in sheets:
		for i in 3: whole.blit_rect(sheet[i], Rect2i(Vector2i.ZERO, sheet[i].get_size()), Vector2i(i * 486, top))
		top += sheet[0].get_height() + 6
	for y in whole.get_height(): for x in whole.get_width(): var c := whole.get_pixel(x, y); whole.set_pixel(x, y, Color(sqrt(clampf(c.r * 2.0, 0, 1)), sqrt(clampf(c.g * 2.0, 0, 1)), sqrt(clampf(c.b * 2.0, 0, 1))))
	whole.convert(Image.FORMAT_RGB8); DirAccess.make_dir_recursive_absolute(str(args.get("out"))); whole.save_png("%s/room-%s-%s.png" % [args.get("out"), model, _view_now])
	cam.global_transform = held
	for one in shots: one[0].queue_free()

