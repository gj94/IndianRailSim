extends RefCounted
## The timetable builder's game hook (docs/tt-builder.md, "The game hook"):
## persistence/operating_days.gd lists user timetables only when the game runs with
## TRAIN_GAME_USER_TIMETABLES=1; the shipped day is unchanged either way.
const Days := preload("res://persistence/operating_days.gd")
const Export := preload("res://tools/tt_builder/core/export_game.gd")
const ROOT := "user://tt_builder_tests/timetables"

func test_the_shipped_day_is_unchanged():
	# The shipped day's count changes with each re-made day (446, then 448 in R115);
	# test_operating_days.gd holds it to the installed pack.
	if Days.SHIPPED.size() != 1:return "Shipped days: %d" % Days.SHIPPED.size()
	var day: Dictionary = Days.SHIPPED[0]
	if day.id != "round_the_clock" or int(day.count) < 1 or day.dispatcher != "predictive" or day.starts != "res://data/timetables/round_the_clock/starts" or day.times != "res://data/timetables/round_the_clock/times":
		return "Shipped day changed: %s" % day
	if OS.get_environment(Days.USER_SWITCH) != "1":
		if Days.DAYS != Days.SHIPPED:return "Without %s the days are not the shipped day alone: %s" % [Days.USER_SWITCH, Days.DAYS.map(func(d): return d.id)]
	elif Days.DAYS.slice(0, 1) != Days.SHIPPED:return "The shipped day is not first"
	if Days.definition("round_the_clock") != day or Days.definition("user_missing").id != "round_the_clock":return "Definitions changed"
	return true

static func _write(path: String, value) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(value, "\t"))

## A prepared folder as the preparation writes it, with catalogues only (the saved
## states themselves are not read until a journey starts).
static func _prepared(folder: String) -> void:
	var engine: String = Engine.get_version_info().string
	var call := func(name, at): return {name = name, arrival = at, departure = at, distance_m = 0.0}
	_write(folder.path_join("starts/catalogue.json"), {version = 1, engine = engine, complete = true, dispatcher = "predictive", services = [
		{id = "S1", name = "Ernakulam Junction - Thrissur", origin = "Ernakulam Junction", destination = "Thrissur", stock = "memu3", file = "S1.bin", sha256 = "0",
			departure = 21600.0, start_clock = 21300.0, duration = 5400.0, stops = 2, cars = 8, distance_m = 74000.0, average_kmh = 50.0,
			calls = [call.call("Ernakulam Junction", 21600.0), call.call("Thrissur", 27000.0)]}]})
	_write(folder.path_join("times/catalogue.json"), {version = 1, engine = engine, complete = true, dispatcher = "predictive",
		states = [{id = "T018000", file = "T018000.bin", sha256 = "0", clock = 18000.0}, {id = "T018300", file = "T018300.bin", sha256 = "0", clock = 18300.0}]})
	_write(folder.path_join("pack.json"), {format = "train-game-services", name = "Hook fixture", dispatcher = "predictive", services = [{id = "S1"}]})

func test_user_days_lists_installed_timetables_only():
	DirAccess.make_dir_recursive_absolute(ROOT)
	var prepared := "user://tt_builder_tests/prepared"
	_prepared(prepared)
	var installed := Export.install(prepared, prepared.path_join("pack.json"), ROOT)
	if not installed.ok or installed.id != "user_hook_fixture":return "Install: %s" % installed
	# Folders that are not user timetables are skipped.
	_write(ROOT.path_join("user_no_day/starts/catalogue.json"), {})
	_write(ROOT.path_join("round_the_clock/day.json"), {format = "ttb-day/1", id = "round_the_clock", name = "Impostor", count = 1, dispatcher = "predictive"})
	_write(ROOT.path_join("user_wrong_id/day.json"), {format = "ttb-day/1", id = "user_other", name = "Wrong", count = 1, dispatcher = "predictive"})
	var days := Days.user_days(ROOT)
	var ids: Array = days.map(func(d): return d.id)
	if ids != ["user_hook_fixture"]:return "User days: %s" % [ids]
	var day: Dictionary = days[0]
	if day.name != "Hook fixture" or day.count != 1 or day.dispatcher != "predictive" or day.starts != ROOT.path_join("user_hook_fixture/starts") or not day.user:return "Day: %s" % day
	if not Days.user_days("user://tt_builder_tests/nowhere").is_empty():return "A missing folder listed days"
	# Chosen, the day is available as the shipped one is: its catalogues are checked.
	Days.DAYS.append(day)
	var available := Days.available(day.id)
	var defined: Dictionary = Days.definition(day.id)
	Days.DAYS.pop_back()
	if not available or defined.id != day.id:return "The installed day is not available: %s" % defined
	if Days.DAYS.any(func(d): return d.id == day.id):return "DAYS was not put back"
	return true

func test_install_refuses_a_rehearsal_without_saved_states():
	var rehearsal := "user://tt_builder_tests/rehearsal"
	_write(rehearsal.path_join("starts/catalogue.json"), {version = 1, complete = false, services = []})
	_write(rehearsal.path_join("pack.json"), {format = "train-game-services", name = "Rehearsal", services = [{id = "S1"}]})
	var installed := Export.install(rehearsal, rehearsal.path_join("pack.json"), ROOT)
	if installed.ok:return "Installed a folder without saved states"
	return true
