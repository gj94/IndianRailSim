extends SceneTree
## Depot and yard tracks on the dispatcher's plan map, and the rakes on them: every
## installed time state (or every --every'th) is loaded, each train standing or moving on
## a depot or yard track is found, and both maps are asked whether they draw that track
## and that train where it is: the plan map where it was laid at true scale and in view
## with the train's part of it when centred on the train; the straightened diagram in
## view and no longer than twice the track (a track across two lines' strips was not).
##   <godot> --headless --path . --script res://tools/survey_plan_map_depots.gd [-- --every=6 --shot=E:/out]
## --shot=<folder>: also saves a picture of the map (windowed run) at the first state each
## depot or yard track has a train on it.
const Times := preload("res://persistence/railway_times.gd")
const Footprint := preload("res://sim/train_footprint.gd")

static func yard_edge(w: RailWorld, id: String) -> bool:
	if w.depots.has(id) or w.graph.edges[id].has("depot"): return true
	for word in ["DEPOT", "YARD", "SIDING", "STABL", "PIT", "HEADSHUNT", "_RK_", "_RM_"]:
		if word in id: return true
	return false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var every := 6; var shot := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--every="): every = maxi(1, int(arg.get_slice("=", 1)))
		if arg.begins_with("--shot="): shot = arg.get_slice("=", 1)
	var catalogue := Times.catalogue()
	if not catalogue.ok:
		print("no catalogue: ", catalogue.reason); quit(1); return
	var states: Array = catalogue.data.states
	var map = preload("res://game/dispatch_plan_map.gd").new()
	map.size = Vector2(1100, 620)
	var diagram = preload("res://game/dispatch_canvas.gd").new()
	diagram.size = Vector2(1100, 620)
	var seen_edges := {}
	var problems := 0
	var looked := 0
	for k in range(0, states.size(), every):
		var state: Dictionary = Times.load_state(states[k])
		if not state.ok: print("state %d does not load: %s" % [k, state.get("reason", "")]); continue
		var w: RailWorld = state.world
		if map.world != w:
			map.world = w; map._index()
			diagram.world = w; diagram._index()
			if not map.is_inside_tree(): root.add_child(map)
		var clock: String = w.clock_text()
		for t: Train in w.active_trains():
			var on := []
			for interval in Footprint.intervals(w.graph, t):
				if yard_edge(w, interval.edge): on.append(interval)
			if on.is_empty(): continue
			looked += 1
			for interval in on:
				var id: String = interval.edge
				var notes := []
				var length: float = w.graph.edges[id].length
				var mid: float = (interval.from_s + interval.to_s) * .5 / length
				if not map._medges.has(id): notes.append("track not on the plan map")
				else:
					map.centre = Vector2.ZERO; map.span = 100.0; map._sync()
					for f in [interval.from_s / length, mid, interval.to_s / length]:
						var laid: Vector3 = w.graph.position(id, length * f)
						var apart: float = map._edge_world(id, f).distance_to(Vector2(laid.x, laid.z))
						if apart > .5: notes.append("plan map %.1f m from the track" % apart); break
					map.focus_train(t.id); map.span = 2300.0; map._sync()
					var p: Vector2 = map._edge_p(id, mid)
					if not Rect2(Vector2.ZERO, map.size).grow(map.size.x * 1.5).has_point(p): notes.append("plan map: its part far out of view centred on the train")
				diagram.focus_train(t.id)
				var e: Dictionary = diagram._edges[id]
				if absf(e.end - e.start) > length * 2.0 + 50.0: notes.append("diagram draws it %.0f km long" % (absf(e.end - e.start) / 1000.0))
				if not seen_edges.has(id):
					seen_edges[id] = true
					print("TRACK %s first at %s: %s %s (%s)" % [id, clock, t.id, t.status, "OK" if notes.is_empty() else ", ".join(notes)])
					if not shot.is_empty(): await _picture(map, t, id, shot)
				if not notes.is_empty():
					problems += 1
					print("  %s %s on %s: %s" % [clock, t.id, id, ", ".join(notes)])
	var all_yards := []
	if map.world != null:
		for id: String in map.world.graph.edges:
			if yard_edge(map.world, id): all_yards.append(id)
	diagram.free()
	print("DEPOTS %d trains on depot or yard tracks in %d states; %d of %d such tracks used; %d problems" % [looked, ceili(states.size() / float(every)), seen_edges.size(), all_yards.size(), problems])
	quit(0 if problems == 0 else 1)

func _picture(map, t: Train, id: String, folder: String) -> void:
	map.focus_train(t.id); map.span = 1600.0; map._sync(); map.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty(): return
	var scale_by := image.get_width() / 1600.0
	DirAccess.make_dir_recursive_absolute(folder)
	image.get_region(Rect2i(0, 0, roundi(1100 * scale_by), roundi(620 * scale_by))).save_png("%s/%s-%s.png" % [folder, id, t.id])
