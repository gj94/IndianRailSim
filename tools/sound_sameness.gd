extends SceneTree
## Records the fixed stretch of train sound (tests/sound_sameness_scene.gd).
##   godot --headless --path . --script res://tools/sound_sameness.gd -- --digest=<file> [--dump=<file>] [--frames=N]
## --digest writes the per-frame digest tests/test_sound_sameness.gd compares with
## (tests/sound_sameness.digest); --dump writes every mixer value as text, to diff two runs;
## --profile prints the named parts' time (platform_audio.gd part_us).
const Scene := preload("res://tests/sound_sameness_scene.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var digest_path := ""
	var dump_path := ""
	var frames := 2100
	var profiling := "--profile" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--digest="): digest_path = arg.trim_prefix("--digest=")
		if arg.begins_with("--dump="): dump_path = arg.trim_prefix("--dump=")
		if arg.begins_with("--frames="): frames = int(arg.trim_prefix("--frames="))
	var began := Time.get_ticks_msec()
	var log: Array = Scene.run(frames, profiling)
	print("ran %d frames in %d ms" % [frames, Time.get_ticks_msec() - began])
	if profiling:
		var parts: Dictionary = Scene.Sound.part_us
		var keys := parts.keys()
		keys.sort_custom(func(a, b): return parts[a] > parts[b])
		for key in keys: print("  %-12s %8.3f ms a frame" % [key, parts[key] * .001 / frames])
	var total := 0
	for entries: Array in log: total += entries.size()
	print("%d mixer values" % total)
	if not digest_path.is_empty():
		var file := FileAccess.open(digest_path, FileAccess.WRITE)
		for line in Scene.digest(log): file.store_line(line)
		file.close()
	if not dump_path.is_empty():
		var file := FileAccess.open(dump_path, FileAccess.WRITE)
		for frame in log.size():
			for entry in log[frame]: file.store_line("%d %s" % [frame, var_to_str(entry).replace("\n", " ")])
		file.close()
	quit(0)
