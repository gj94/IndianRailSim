extends RefCounted
## Separate immutable baselines. Selecting one never edits another timetable or save.
## Only the latest timetable ships (Dec 2026): Kerala Round the Clock on the
## Predictive V2 dispatcher. Older days were retired with the station crossovers;
## their data and authoring tools remain in git history.
const SHIPPED := [
	{id="round_the_clock",name="Kerala Round the Clock 475",description="A day that never stops, on the whole map: from beyond Kozhikode to beyond Nagercoil, through Kottayam, up the Palakkad Gap to Coimbatore, and along the Nilambur and Guruvayur branches. 475 services, with long-distance mails, superfasts and via-Kottayam expresses running through the night in both directions, and the first locals out before five in the morning. Locals, MEMUs and mails are booked into loops while expresses and seven Vande Bharat pairs go by on the main line; some trains take the chords past Shoranur and Ernakulam Junction, and twelve change ends there and carry on. The busiest stretches carry more than ninety trains at once; the single lines, the coast's two and the branches, decide much of the day. Trains are held only where a real timetable would hold them; your driving changes the outcome.",
		starts="res://data/timetables/round_the_clock/starts",times="res://data/timetables/round_the_clock/times",count=475,dispatcher="predictive"}]
## User timetables (the timetable builder's game hook, docs/tt-builder.md): days
## prepared with tools/tt_builder in user://timetables/user_<name>/ (day.json,
## starts/, times/), listed after the shipped day only when the game runs with the
## environment variable TRAIN_GAME_USER_TIMETABLES=1. Without it DAYS is SHIPPED.
const USER_ROOT := "user://timetables"
const USER_SWITCH := "TRAIN_GAME_USER_TIMETABLES"
static var DAYS: Array = SHIPPED + (user_days() if OS.get_environment(USER_SWITCH) == "1" else [])

## The user timetables in `root`: [{id, name, description, starts, times, count,
## dispatcher, user}]. A folder counts only with a day.json ("ttb-day/1") naming
## it; its catalogues are checked when it is chosen (available()).
static func user_days(root: String = USER_ROOT) -> Array:
	var days := []
	var dir := DirAccess.open(root)
	if dir == null:return days
	var names := Array(dir.get_directories())
	names.sort()
	for name: String in names:
		var folder := root.path_join(name)
		var path := folder.path_join("day.json")
		var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if not data is Dictionary or data.get("format")!="ttb-day/1" or data.get("id")!=name or not name.begins_with("user_"):continue
		if not (data.get("count") is float or data.get("count") is int) or int(data.count)<1 or data.get("dispatcher") not in ["classic","predictive"]:continue
		days.append({id=name,name=str(data.get("name",name)).left(80),description=str(data.get("description","")).left(600),
			starts=folder.path_join("starts"),times=folder.path_join("times"),count=int(data.count),dispatcher=str(data.dispatcher),user=true})
	return days

static func index_of(id: String) -> int:
	for i in DAYS.size():
		if DAYS[i].id==id:return i
	return 0

static func definition(id: String) -> Dictionary:
	return DAYS[index_of(id)]

static func available(id: String) -> bool:
	var day:=definition(id)
	var starts:=preload("res://persistence/service_starts.gd").catalogue(day.starts)
	var times:=preload("res://persistence/railway_times.gd").catalogue(day.times)
	return starts.ok and times.ok and starts.data.services.size()==day.count and starts.data.get("dispatcher","classic")==day.dispatcher and times.data.get("dispatcher","classic")==day.dispatcher

static func stage_start(tree: SceneTree,choice: Dictionary) -> void:
	# Capture the selected day before clearing the previous journey's metadata.
	# Departure loaders carry an explicit ID; time-browser entries inherit it.
	choice.timetable_id=definition(str(choice.get("timetable_id",tree.get_meta("timetable_id","round_the_clock")))).id
	for key in preload("res://game/save_load.gd").META:
		if tree.has_meta(key):tree.remove_meta(key)
	tree.set_meta("prepared_start",choice)
