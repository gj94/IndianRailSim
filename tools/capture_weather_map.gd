extends SceneTree
## The rain on the dispatcher's map (docs/weather.md "Choosing the weather"): a prepared time
## of the operating day with a weather preset's field over it, pictures at several scales and
## an hour later, and what the rain costs the main thread a frame with the map redrawing ten
## times a second as the desk does. Windowed for pictures (.local/weather-map-shots/map/),
## headless for the timings alone.
##   Godot --path . --resolution 1600x900 --script res://tools/capture_weather_map.gd [-- --preset=ghat_storms --seed=3 --clock=16:00]
const Times := preload("res://persistence/railway_times.gd")
const Field := preload("res://game/weather_field.gd")
const PlanMap := preload("res://game/dispatch_plan_map.gd")
const OUT := "res://.local/weather-map-shots/map"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var wanted := 16.0 * 3600.0
	var preset := "ghat_storms"
	var seed_value := 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clock="): wanted = float(arg.get_slice("=", 1).get_slice(":", 0)) * 3600.0 + float(arg.get_slice(":", 1)) * 60.0
		if arg.begins_with("--preset="): preset = arg.get_slice("=", 1)
		if arg.begins_with("--seed="): seed_value = int(arg.get_slice("=", 1))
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
	map.weather_field = Field.make(preset, seed_value)
	root.add_child(map)
	map.size = Vector2(1100, 620)
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(OUT)
	var codes: Array = w.stations.map(func(s): return s.code)
	var start: float = w.time
	for view in [["railway", -1, 0.0, 0.0], ["region", codes.find("SRR"), 90000.0, 0.0], ["section", codes.find("QLN"), 30000.0, 0.0], ["railway-later", -1, 0.0, 3600.0]]:
		w.time = start + view[3]
		map.focus_station(view[1])
		if view[2] > 0: map.span = view[2]
		# Let the worker make the picture for this view and clock.
		for i in 40:
			await process_frame
			if i > 3 and map.rain.clock == w.clock_seconds() and map.rain._task < 0 and map.rain._job_area_holds(map._seen): break
		map.queue_redraw()
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var scale_by := image.get_width() / 1600.0
			image.get_region(Rect2i(0, 0, roundi(1100 * scale_by), roundi(620 * scale_by))).save_png("%s/desk-%s-%s.png" % [OUT, preset, view[0]])
		print("RAIN %s clock %s  grid %.2f ms on the worker  pick-up %.3f ms  draw %.3f ms  storms %d" % [view[0], w.clock_text(), map.rain.work_ms, map.rain.pickup_ms, map.rain.draw_ms, map.rain.storms.size()])
	# A frame's share with the clock running at x16 and the map redrawing 10 times a second.
	map.focus_station(-1)
	var frames := 600
	var worst := 0.0
	var pictures: int = map.rain.pictures
	var total: float = map.rain.spent_ms
	for i in frames:
		w.time += 16.0 / 60.0
		var before: float = map.rain.spent_ms
		await process_frame
		worst = maxf(worst, map.rain.spent_ms - before)
	print("RAIN per frame over %d frames (x16): mean %.4f ms, worst %.3f ms, %d pictures" % [frames, (map.rain.spent_ms - total) / frames, worst, map.rain.pictures - pictures])
	map.rain.settle()
	PlanMap.show_rain = false
	var hidden: float = map.rain.spent_ms
	for i in 120:
		w.time += 16.0 / 60.0
		await process_frame
	print("RAIN hidden: %.4f ms over 120 frames" % (map.rain.spent_ms - hidden))
	PlanMap.show_rain = true
	map.queue_free()
	quit()
