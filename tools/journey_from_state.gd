extends SceneTree
## The real journey (game/main.tscn) from a saved railway state file, for looking at a place
## when the shipped day's prepared states do not fit the railway (after a map change, before
## the day is made again): the state comes from
##   tools/prepare_timetable_variant.gd ... --save-at=07:00     (<output>/at/T025200.bin)
## The place, driver, weather and so on are the developer launcher's flags (docs/dev-launcher.md);
## --ui-tour=<file> walks it (tools/ui_tour.gd). Windowed.
##   Godot --path . --resolution 1600x900 --script res://tools/journey_from_state.gd -- --state=res://.local/day/at/T025200.bin --dev-view=platform:MDU
const Dev := preload("res://game/dev_launch.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Times := preload("res://persistence/railway_times.gd")

func _initialize() -> void:
	_start.call_deferred()

func _start() -> void:
	var path := ""
	var flags := []
	var service := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--state="): path = arg.trim_prefix("--state=")
		elif arg.begins_with("--train="): service = arg.trim_prefix("--train=")
		elif arg.begins_with("--dev-"): flags.append(arg)
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null: printerr("no state at ", path); quit(1); return
	var restored := Snapshot.restore(file.get_var())
	if not restored.ok: printerr("state: ", restored.reason); quit(1); return
	var parsed := Dev.parse(flags if not flags.is_empty() else ["--dev-view=cab"])
	if not parsed.ok: printerr(parsed.reason); quit(1); return
	var w: RailWorld = restored.world
	var placed := Dev._place({ok = true, dev = true, world = w, mode = "ride", timetable_id = "round_the_clock", passenger_start = false}, parsed.request)
	if not placed.ok: printerr(placed.reason); quit(1); return
	var running: Array = Times.available(w)
	var spot: Dictionary = placed.get("spot", {})
	if spot.has("eye"):
		var at: Vector3 = spot.eye
		running.sort_custom(func(a, b): return w.graph.position(a.path[0].edge, a.head_s).distance_squared_to(at) < w.graph.position(b.path[0].edge, b.head_s).distance_squared_to(at))
	else: running.sort_custom(func(a, b): return a.speed > b.speed)
	placed.service = service if not service.is_empty() else running[0].id
	placed.chosen = service.is_empty()
	print("JOURNEY %s at %s, %d running" % [placed.service, w.clock_text(), running.size()])
	Dev.stage(self, placed, parsed.request)
	load("res://tools/ui_tour.gd").start(self)
	change_scene_to_file("res://game/main.tscn")
