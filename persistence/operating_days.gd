extends RefCounted
## Separate immutable baselines. Selecting one never edits another timetable or save.
## Only the latest timetable ships (Dec 2026): Kerala Round the Clock on the
## Predictive V2 dispatcher. Older days were retired with the station crossovers;
## their data and authoring tools remain in git history.
##
## What a shipped day is called, says of itself and how many services it has are on its card,
## `starts/day.json`, which the installer works out from the timetable pack
## (tools/install-day.mjs, tools/lib/day-card.mjs): a new day needs no edit here. The words
## below stand for a day without a card (the one of 24 December 2026 was installed before
## there were any).
const CARD := "day.json"
const CARD_FORMAT := "train-game-day/1"
const PLACES := [
	{id="round_the_clock",name="Kerala Long Haul 458",description="A whole day on the whole map, planned afresh so that trains go where real ones go: 458 services, with every mail, superfast and Vande Bharat on a long route, most of them to or from beyond the map: north of Kozhikode, east of Coimbatore up the Palakkad Gap, south of Nagercoil. Two in three of the through expresses run by Kottayam, the rest by the coast; only the real short expresses (Jan Shatabdi, Venad, Vanchinad, the Guruvayur Intercity, Rajya Rani) stay inside. Locals turn at Kollam and Alappuzha, with stopping trains on the Nilambur and Guruvayur branches and the Palakkad line, and one full-length local overnight from Nagercoil to Kozhikode. Eight Vande Bharat pairs on six routes are kept clear: slower trains are booked into the passing loops for them, and a late train makes up time at its stops. The single lines, the coast's two and the branches, still decide much of the day; your driving changes the outcome.",
		starts="res://data/timetables/round_the_clock/starts",times="res://data/timetables/round_the_clock/times",count=458,dispatcher="predictive"}]
static var SHIPPED: Array = PLACES.map(described)
## User timetables (the timetable builder's game hook, docs/tt-builder.md): days
## prepared with tools/tt_builder in user://timetables/user_<name>/ (day.json,
## starts/, times/), listed after the shipped day only when the game runs with the
## environment variable TRAIN_GAME_USER_TIMETABLES=1. Without it DAYS is SHIPPED.
const USER_ROOT := "user://timetables"
const USER_SWITCH := "TRAIN_GAME_USER_TIMETABLES"
static var DAYS: Array = SHIPPED + (user_days() if OS.get_environment(USER_SWITCH) == "1" else [])

## The card in a day's starts folder, or {}.
static func card(starts: String) -> Dictionary:
	var path := starts.path_join(CARD)
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return data if data is Dictionary and data.get("format") == CARD_FORMAT else {}

static func described(day: Dictionary) -> Dictionary:
	var out := day.duplicate()
	var shown := card(day.starts)
	if shown.is_empty():return out
	out.name = str(shown.get("name", day.name)); out.description = str(shown.get("description", day.description)); out.count = int(shown.get("count", day.count))
	return out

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
