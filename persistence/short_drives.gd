extends RefCounted
## The list of the day's short drives and the start of one (docs/disruptions/drives.md).
##
## The list is found once for a day and kept. The build finds it, drives every one and leaves
## `drives.json` beside the day's prepared starts (tools/prove_drives.gd). A day that has none,
## or one that no longer fits (`stamp`: a day made again, a user's own), is read when the page
## is first opened, in a second or two on a thread, and kept in user://drives.
const Day := preload("res://persistence/drive_day.gd")
const Map := preload("res://persistence/drive_map.gd")
const Finder := preload("res://persistence/drive_finder.gd")
const Troubles := preload("res://persistence/drive_troubles.gd")
const Days := preload("res://persistence/operating_days.gd")
const Starts := preload("res://persistence/service_starts.gd")
const Times := preload("res://persistence/railway_times.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const FORMAT := "train-game-drives"
const VERSION := 1
const FILE := "drives.json"
const KEPT := "user://drives"
const KEY := "short_drive"           # the tree's meta, from the start of a drive to its journey
const AGAIN := "launch_drive"        # and from a journey to Home: the drive to start at once

static func shipped_path(day: Dictionary) -> String:
	return str(day.starts).path_join(FILE)

static func kept_path(day: Dictionary, root: String = KEPT) -> String:
	return root.path_join(str(day.id).validate_filename() + ".json")

## The list for this day if one is kept that fits it: {ok, reason, drives, proved}.
static func kept(day: Dictionary, root: String = KEPT) -> Dictionary:
	var stamp := Day.stamp(day)
	for path: String in [shipped_path(day), kept_path(day, root)]:
		if not FileAccess.file_exists(path): continue
		var read := decode(FileAccess.get_file_as_string(path), stamp)
		if read.ok: return read
	return {ok = false, reason = "No list of short drives fits this day yet.", drives = [], proved = false}

static func decode(text: String, stamp: String) -> Dictionary:
	var json := JSON.new()
	var data = json.data if json.parse(text) == OK else null
	var bad := {ok = false, reason = "The list of short drives is of another day.", drives = [], proved = false}
	if not data is Dictionary or data.get("format") != FORMAT or data.get("version") != VERSION: return bad
	if data.get("rules") != Finder.RULES or data.get("stamp") != stamp or not data.get("drives") is Array: return bad
	var drives := []
	for entry in data.drives:
		if valid(entry): drives.append(entry)
	if drives.is_empty() and not data.drives.is_empty(): return bad
	return {ok = true, reason = "", drives = drives, proved = data.get("proved", false) == true}

static func encode(drives: Array, stamp: String, proved: bool) -> String:
	return JSON.stringify({format = FORMAT, version = VERSION, rules = Finder.RULES, stamp = stamp, proved = proved, drives = drives}, "\t", true, true) + "\n"

## Finds the day's drives now (one or two seconds: call it on a thread).
## `kinds`: the disruptions some of them are offered with (none given: those proved on the shipped day),
## `per_kind` drives of each.
static func find(day: Dictionary, spare: float = 1.0, kinds = null, per_kind: int = 1) -> Dictionary:
	var read := Day.installed(day)
	if not read.ok: return {ok = false, reason = read.reason, drives = [], proved = false}
	var drives := Finder.new(read, Map.installed()).find(spare)
	var troubles := Troubles.offer(drives, proved_kinds() if kinds == null else kinds, per_kind)
	return {ok = true, reason = "", drives = (troubles.slice(0, Troubles.MOST) if kinds == null else troubles) + drives, proved = false}

## The disruptions somebody has driven a drive of the shipped day with, whatever day is played now.
static func proved_kinds() -> Array:
	var path := shipped_path(Days.definition("round_the_clock"))
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var kinds := []
	if not data is Dictionary or data.get("proved") != true or not data.get("drives") is Array: return kinds
	for d in data.drives:
		if not valid(d) or d.disruption.is_empty() or d.disruption.kind in kinds: continue
		kinds.append(d.disruption.kind)
	return kinds

## The kept list, or a new one found and kept.
static func load_list(day: Dictionary, root: String = KEPT) -> Dictionary:
	var had := kept(day, root)
	if had.ok: return had
	var found := find(day)
	if not found.ok: return found
	# As it will be read the next time: every number a float.
	var text := encode(found.drives, Day.stamp(day), false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	var file := FileAccess.open(kept_path(day, root), FileAccess.WRITE)
	if file != null: file.store_string(text); file.close()
	return decode(text, Day.stamp(day))

## A drive as the list has it. What a file or a save says is checked before it is used.
static func valid(drive) -> bool:
	if not drive is Dictionary: return false
	for key in ["id", "kind", "title", "words", "service", "train", "stock", "from", "to", "state"]:
		if not drive.get(key) is String: return false
	for key in ["first", "last", "state_clock", "clock", "leaves", "arrives", "minutes", "km", "stops"]:
		if not (drive.get(key) is float or drive.get(key) is int) or not is_finite(drive[key]) or drive[key] < 0: return false
	if not drive.service.is_valid_identifier() or drive.last <= drive.first or drive.clock < drive.state_clock: return false
	if not drive.get("goals") is Array or not drive.get("promise") is Dictionary or not drive.get("disruption") is Dictionary or not drive.get("weather") is Dictionary: return false
	for goal in drive.goals:
		if not goal is Dictionary or not goal.get("kind") is String: return false
		if goal.kind in ["arrive", "clear"] and (not goal.get("by") is float and not goal.get("by") is int or not goal.has("call")): return false
	return Troubles.valid(drive.disruption)

## One drive of the list: what the logbook knows it by. A day made again gives other clocks.
static func key(drive: Dictionary) -> String:
	return "%s@%d" % [drive.id, int(drive.clock)]

# --- The start -----------------------------------------------------------------------------------

## The railway at the moment the player takes over, ready for the journey (Days.stage_start):
## the recorded state, run on under the AI as the made day ran, until then. For a loading
## thread. `progress` is told the clock; `cancelled` is asked between steps.
static func prepare(drive: Dictionary, day: Dictionary, progress: Callable = Callable(), cancelled: Callable = Callable()) -> Dictionary:
	if not valid(drive): return Snapshot.error("This drive cannot be read.")
	var loaded := _state(drive, day)
	if not loaded.ok: return loaded
	var w: RailWorld = loaded.world
	if w.dispatcher().predictive.enabled != (day.dispatcher == "predictive"): return Snapshot.error("The prepared start uses a different dispatcher. Update the game.")
	var shown := -INF
	while w.clock_seconds() < drive.clock - .0005:
		if cancelled.is_valid() and cancelled.call(): return Snapshot.error("Loading cancelled.")
		w.step(minf(.25, drive.clock - w.clock_seconds()))
		if progress.is_valid() and w.clock_seconds() - shown >= 5.0:
			shown = w.clock_seconds(); progress.call(shown)
	var t: Train = w.trains.get(drive.service)
	if t == null or t.lifecycle != "active" or t.service_complete or t.timetable == null: return Snapshot.error("%s is not on the railway then." % drive.service)
	if t.timetable.index != int(drive.first) or not t.timetable.at_stop or t.speed > .01: return Snapshot.error("%s is not standing at %s then." % [drive.service, drive.from])
	var wrong := Troubles.begin(w, drive)
	if not wrong.is_empty(): return Snapshot.error(wrong)
	Starts.select(w, drive.service)
	return {ok = true, reason = "", world = w, service = str(drive.service), mode = "departure", timetable_id = day.id, passenger_start = false, short_drive = drive}

static func _state(drive: Dictionary, day: Dictionary) -> Dictionary:
	if drive.state == "start":
		var starts := Starts.catalogue(day.starts)
		if not starts.ok: return starts
		for row: Dictionary in starts.data.services:
			if row.id == drive.service: return Starts.load_start(row, day.starts)
		return Snapshot.error("Selected service is missing.")
	var times := Times.catalogue(day.times)
	if not times.ok: return times
	for row: Dictionary in times.data.states:
		if row.id == drive.state: return Times.load_state(row, day.times)
	return Snapshot.error("The recorded state of this drive is missing.")

## Hands a prepared drive to the journey scene about to open (game/main.gd reads the start,
## game/journey_book.gd the drive).
static func stage(tree: SceneTree, prepared: Dictionary) -> void:
	Days.stage_start(tree, prepared)
	tree.set_meta(KEY, prepared.short_drive)
	var weather: Dictionary = prepared.short_drive.weather
	if weather.has("preset"): preload("res://game/weather_driver.gd").hand_weather(str(weather.preset), int(weather.get("seed", 0)), {})
	# What goes wrong on a drive is on its railway already, or nothing does: the choice made on Home is for
	# ordinary journeys (game/disruption_screens.gd).

# --- What the player has done with them ----------------------------------------------------------------

## The best result of every drive in the logbook (`rows` as Logbook.entries() gives them):
## key -> {tries, done, rank, headline, own_loss, when, id}. Worked out, never stored.
static func results(rows: Array) -> Dictionary:
	var found := {}
	for row: Dictionary in rows:
		var drive = row.report.get("drive")
		if not drive is Dictionary or not drive.get("key") is String: continue
		var best: Dictionary = found.get_or_add(drive.key, {tries = 0, done = false, rank = -1, headline = "", own_loss = INF, when = "", id = ""})
		best.tries += 1
		if drive.get("done", false) == true: best.done = true
		var rank := int(drive.get("rank", 0)); var own := float(drive.get("own_loss", INF))
		if rank > best.rank or (rank == best.rank and own < best.own_loss):
			best.rank = rank; best.own_loss = own; best.headline = str(drive.get("headline", "")); best.when = str(row.report.get("finished_at", "")); best.id = str(row.id)
	return found

## The drive to offer after this one: the next in the list not yet done, else simply the next.
static func after(drives: Array, id: String, done: Dictionary = {}) -> Dictionary:
	if drives.is_empty(): return {}
	var at := -1
	for i in drives.size():
		if drives[i].id == id: at = i; break
	for step in range(1, drives.size()):
		var next: Dictionary = drives[posmod(at + step, drives.size())]
		if not done.get(key(next), {}).get("done", false): return next
	return drives[posmod(at + 1, drives.size())]
