extends RefCounted
const Watchdog := preload("res://game/hang_watchdog.gd")

func _rows(path: String) -> Array:
	var out:=[]
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return out
	while not file.eof_reached():
		var line:=file.get_line()
		if not line.is_empty():out.append(JSON.parse_string(line))
	return out

func test_a_silent_main_loop_is_recorded_with_its_last_stage_then_recovery():
	var dir:="user://test-hang-watchdog"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if FileAccess.file_exists(dir+"/hang.jsonl"):DirAccess.remove_absolute(ProjectSettings.globalize_path(dir+"/hang.jsonl"))
	var watch:=Watchdog.new()
	watch.start({build="test"},dir)
	watch.at("stream_activate","tile:1:2")
	OS.delay_msec(Watchdog.STALL_MS+900) # the main thread "hangs" here
	watch.at("process")
	OS.delay_msec(900)
	watch.close()
	var rows:=_rows(dir+"/hang.jsonl")
	if rows.size()<3:return "Expected session, stall and recovery lines, got %s" % [rows]
	if rows[0].event!="session" or rows[0].build!="test":return "First line should be the session header"
	if rows[1].event!="stall" or rows[1].stage!="stream_activate" or rows[1].detail!="tile:1:2":return "Stall must name the last stage: %s" % [rows[1]]
	if rows[2].event!="recovered" or rows[2].stage!="stream_activate":return "Recovery must be recorded: %s" % [rows[2]]
	return true

func test_a_beating_main_loop_writes_nothing():
	var dir:="user://test-hang-watchdog-quiet"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if FileAccess.file_exists(dir+"/hang.jsonl"):DirAccess.remove_absolute(ProjectSettings.globalize_path(dir+"/hang.jsonl"))
	var watch:=Watchdog.new()
	watch.start({build="test"},dir)
	for i in 12:
		watch.at("process");OS.delay_msec(100)
	watch.close()
	if FileAccess.file_exists(dir+"/hang.jsonl"):return "No stall, so no hang log"
	return true
