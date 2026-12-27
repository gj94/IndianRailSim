extends SceneTree
## Every screen that shows the whole map, from a railway built afresh (no prepared day):
## the plan map north up and turned, the straightened diagram, the weather overview and
## Home. Windowed. Writes <--out>/screen-*.png and prints what each redraw costs.
##   Godot --path . --resolution 1600x900 --script res://tools/capture_map_screens.gd -- [--out=res://.local/pictures/screens] [--state=<T.bin>]
var out := "res://.local/pictures/screens"

func _initialize() -> void:
	_run.call_deferred()

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("screen-%s.png" % name))

func _run() -> void:
	var state := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--state="): state = arg.trim_prefix("--state=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var w: RailWorld
	if state.is_empty(): w = preload("res://sim/layouts/kerala_coast.gd").build(true)
	else:
		var restored := preload("res://sim/world_snapshot.gd").restore(FileAccess.open_compressed(state, FileAccess.READ, FileAccess.COMPRESSION_ZSTD).get_var())
		if not restored.ok: printerr(restored.reason); quit(1); return
		w = restored.world
	var codes: Array = w.stations.map(func(s): return s.code)
	var map = preload("res://game/dispatch_plan_map.gd").new()
	map.world = w
	root.add_child(map)
	map.position = Vector2.ZERO
	for size: Vector2 in [Vector2(1100, 620), Vector2(1600, 900)]:
		map.size = size
		for view: Array in [["north", false, true, -1, 0.0], ["turned", true, true, -1, 0.0], ["south", false, true, codes.find("TEN"), 190000.0],
				["coast", false, true, codes.find("KTYM"), 140000.0], ["ncj", false, true, codes.find("NCJ"), 9000.0], ["pgt", false, true, codes.find("PGT"), 9000.0],
				["dg", false, true, codes.find("DG"), 9000.0], ["mdu", false, true, codes.find("MDU"), 3600.0], ["diagram", false, false, -1, 0.0], ["diagram-dg", false, false, codes.find("DG"), 9000.0], ["diagram-mid", false, false, codes.find("MDU"), 160000.0]]:
			if size.x > 1200 and str(view[0]) not in ["north", "turned", "diagram"]: continue
			map.set_geographic(view[2])
			map.set_turned(view[1])
			map.focus_station(int(view[3]))
			if float(view[4]) > 0.0: map.span = view[4]
			map.queue_redraw()
			await _shot("%s-%d" % [view[0], size.x])
			print("SCREEN %s %d span=%.0f km draw_ms=%.2f" % [view[0], size.x, map.span / 1000.0, map.draw_ms])
	map.queue_free()
	var weather = preload("res://game/weather_overview.gd").new()
	root.add_child(weather)
	weather.size = Vector2(700, 800)
	weather.choice = "changing"
	weather.settle()
	for i in 40: await process_frame
	weather.settle()
	await _shot("weather")
	print("SCREEN weather says: ", weather.places_text)
	weather.queue_free()
	change_scene_to_file("res://game/launch.tscn")
	for i in 90: await process_frame
	await _shot("home")
	print("SCREEN F1: ", preload("res://game/map_words.gd").way(w))
	quit()
