extends SceneTree
## Pictures of the dispatcher's plan map at several scales, from a prepared time of
## the operating day, and a check of how closely it reproduces the laid track.
## Windowed, no 3D world. Writes .local/ui/shots/map-*.png.
##   Godot --path . --resolution 1600x900 --script res://tools/capture_plan_map.gd [-- --clock=17:30]
const Times := preload("res://persistence/railway_times.gd")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var wanted := 17.5 * 3600.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clock="): wanted = float(arg.get_slice("=", 1).get_slice(":", 0)) * 3600.0 + float(arg.get_slice(":", 1)) * 60.0
	var catalogue := Times.catalogue()
	if not catalogue.ok:
		print("no catalogue: ", catalogue.reason); quit(1); return
	var best: Dictionary = catalogue.data.states[0]
	for row: Dictionary in catalogue.data.states:
		if absf(float(row.clock) - wanted) < absf(float(best.clock) - wanted): best = row
	var result := Times.load_state(best)
	if not result.ok:
		print("no state: ", result.reason); quit(1); return
	var w: RailWorld = result.world
	var map = preload("res://game/dispatch_plan_map.gd").new()
	map.world = w
	root.add_child(map)
	map.position = Vector2.ZERO
	map.size = Vector2(1100, 620)
	await process_frame
	await process_frame
	# How closely does chainage-and-offset reproduce the track as laid?
	map.span = 100.0; map._sync()      # true scale
	var worst := 0.0; var total := 0.0; var count := 0; var worst_edge := ""
	for id in map._medges:
		for f in [0.0, .13, .5, .87, 1.0]:
			var laid: Vector3 = w.graph.position(id, w.graph.edges[id].length * f)
			var drawn: Vector2 = map._edge_world(id, f)
			var error := drawn.distance_to(Vector2(laid.x, laid.z))
			total += error; count += 1
			if error > worst: worst = error; worst_edge = id
	print("MAP edges=%d of %d  mean error %.2f m  worst %.1f m (%s)  k=%.2f" % [map._medges.size(), w.graph.edges.size(), total / maxf(1, count), worst, worst_edge, map._k])
	var codes: Array = w.stations.map(func(s): return s.code)
	var busiest := ""
	for t: Train in w.active_trains():
		if busiest.is_empty() or t.speed > w.trains[busiest].speed: busiest = t.id
	map.inspected_train = busiest
	DirAccess.make_dir_recursive_absolute("res://.local/ui/shots")
	for view in [["railway", -1, 0.0], ["region", codes.find("KTYM"), 140000.0], ["section", codes.find("QLN"), 30000.0], ["approach", codes.find("ERS"), 9000.0], ["ers", codes.find("ERS"), 3600.0], ["srr", codes.find("SRR"), 4200.0], ["tvc", codes.find("TVC"), 2400.0], ["ktym", codes.find("KTYM"), 3000.0], ["qln", codes.find("QLN"), 2200.0], ["close", codes.find("QLN"), 700.0], ["train", -2, 0.0]]:
		if view[1] == -2: map.focus_train(busiest)
		else: map.focus_station(view[1])
		if view[2] > 0: map.span = view[2]
		map.queue_redraw()
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var scale_by := image.get_width() / 1600.0
			image.get_region(Rect2i(0, 0, roundi(1100 * scale_by), roundi(620 * scale_by))).save_png("res://.local/ui/shots/map-%s.png" % view[0])
		# What a redraw costs: the desk redraws ten times a second while it is open.
		var idle := Time.get_ticks_usec()
		for i in 12: await process_frame
		idle = Time.get_ticks_usec() - idle
		var busy := Time.get_ticks_usec()
		for i in 12:
			map.queue_redraw()
			await process_frame
		busy = Time.get_ticks_usec() - busy
		print("MAP ", view[0], " span=", snappedf(map.span, 1), " labels=", map.last_labels.size(), " hidden=", map.hidden_labels, " hits=", map._hits.size(), " draw_ms=", snappedf(map.draw_ms, .01), " ", " ".join(map.draw_parts.keys().map(func(part): return "%s %.1f" % [part, map.draw_parts[part]])))
	map.set_turned(true)
	for view in [["turned-railway", -1, 0.0], ["turned-region", codes.find("KTYM"), 140000.0], ["turned-ers", codes.find("ERS"), 9000.0], ["turned-tvc", codes.find("TVC"), 2400.0], ["turned-qln", codes.find("QLN"), 2200.0]]:
		map.focus_station(view[1])
		if view[2] > 0: map.span = view[2]
		map.queue_redraw()
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var turned_image := root.get_texture().get_image()
			var turned_scale := turned_image.get_width() / 1600.0
			turned_image.get_region(Rect2i(0, 0, roundi(1100 * turned_scale), roundi(620 * turned_scale))).save_png("res://.local/ui/shots/map-%s.png" % view[0])
		print("MAP ", view[0], " span=", snappedf(map.span, 1), " draw_ms=", snappedf(map.draw_ms, .01))
	map.set_turned(false)
	# The straightened diagram at the same places, for comparison of cost.
	map.set_geographic(false)
	for view in [["railway", -1, 0.0], ["approach", codes.find("ERS"), 9000.0], ["srr", codes.find("SRR"), 4200.0], ["tvc", codes.find("TVC"), 2400.0]]:
		map.focus_station(view[1])
		if view[2] > 0: map.span = view[2]
		for i in 6:
			map.queue_redraw()
			await process_frame
		print("DIAGRAM ", view[0], " span=", snappedf(map.span, 1), " draw_ms=", snappedf(map.draw_ms, .01))
	quit()
