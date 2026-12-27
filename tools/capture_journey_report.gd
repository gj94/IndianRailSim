extends SceneTree
## Pictures of the journey report and the logbook alone: one control in a small window, no
## railway and no scenery, so any graphics card can draw it (docs/journey-report.md).
##   <godot> --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/capture_journey_report.gd
##     -- --logbook=<folder of .journey files> --out=<folder> [--entry=<part of a file name>] [--home]
## --home: the Home screen too (its Logbook choice).
func _initialize() -> void: call_deferred("run")

func _arg(name: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--" + name + "="): return argument.trim_prefix("--" + name + "=")
	return fallback

func _shot(out: String, label: String) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	var path := out.path_join("%s-%dx%d.png" % [label, picture.get_width(), picture.get_height()])
	picture.save_png(path)
	print("saved ", path)

func run() -> void:
	var out := _arg("out", ProjectSettings.globalize_path("res://.local/journey-report"))
	DirAccess.make_dir_recursive_absolute(out)
	var book := preload("res://persistence/logbook.gd").new(_arg("logbook", "user://logbook"))
	var page := preload("res://game/journey_pages.gd").new(book)
	root.add_child(page)
	page.show_logbook()
	await _shot(out, "logbook")
	var wanted := _arg("entry", "")
	for row: Dictionary in book.entries().rows:
		if not wanted.is_empty() and not wanted in row.id: continue
		var end: String = row.report.end.kind
		page.show_report(row.report, [["Open Dispatch: choose another train" if end == "boundary" else "Carry on", "report:resume"], ["Logbook", "report:logbook"], ["Pause menu", "report:pause"]])
		await _shot(out, "report-" + str(row.report.service))
		if wanted.is_empty(): break
	if "--home" in OS.get_cmdline_user_args():
		page.hide()
		var home: Control = load("res://game/launch_home.gd").new(); root.add_child(home); home.open()
		await _shot(out, "home")
	quit()
