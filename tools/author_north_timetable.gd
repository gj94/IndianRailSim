extends SceneTree
## Author the day for the map continued to Kozhikode (R73) from the R72 day:
## every train keeps its booked times at and south of Ernakulam, and the
## trains of the old north portal gain a leg to the Kozhikode portal.
## <godot> --headless --path . --script res://tools/author_north_timetable.gd [-- --base=res://... --output=res://...]
var BASE := "res://art/timetables/kerala-coast-overtakes-r72.json"
var PATH := "res://art/timetables/kerala-coast-overtakes-v2.json"
func _initialize() -> void:call_deferred("run")
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--base="):BASE = arg.trim_prefix("--base=")
		if arg.begins_with("--output="):PATH = arg.trim_prefix("--output=")
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BASE))
	var w = load("res://sim/layouts/kerala_coast.gd").build(true)
	var day: Dictionary = load("res://tools/timetables/kerala_overtakes.gd").north_pack(w, base)
	if not day.ok:printerr(day.reason);quit(1);return
	var checked: Dictionary = load("res://sim/service_pack.gd").build(day.data)
	if not checked.ok:printerr(checked.reason);quit(1);return
	print("services=%d northern_legs=%d planned_overtakes=%d unresolved=%d late=%s" % [day.data.services.size(), day.legs, day.overtakes.size(), day.unresolved.size(), str(day.late)])
	for u in day.unresolved:print("UNRESOLVED ", u.train, " ", u.conflict)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(day.data, " ") + "\n");file.close()
	print("AUTHORED ", PATH)
	quit()
