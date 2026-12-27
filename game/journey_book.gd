extends Node
## Keeps the record of the player's journeys while the game runs, files each one in the
## logbook as it ends, and shows the report and the logbook (docs/journey-report.md).
## A child of the journey tools (game/journey_tools.gd). It only reads the railway.
const Record := preload("res://game/journey_record.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Logbook := preload("res://persistence/logbook.gd")
const Pages := preload("res://game/journey_pages.gd")
const Drive := preload("res://game/drive_session.gd")
const MODAL := "journey_report"
## Driving less than this (seconds) is no journey of the player's.
const DROVE := 30.0
## A ride this long is kept too, not judged.
const RODE := 300.0
## A terminated train waits this long for its passengers before the journey is closed anyway.
const UNLOAD_LIMIT := 600.0
const RETRY := 30.0

var game
var logbook := Logbook.new()
var records := {}                    # train id -> Record
var latest := {}                     # the last journey filed: {id, report}
var unfiled: Array = []              # finished reports the disk refused; tried again, and saved
var page: Pages
var _skipped := false
var _note := ""                      # why the next record begins late (a save without one)
var _offer := false                  # the report opens as soon as nothing is in the way
var _retry := 0.0
var drive: Drive                     # a short drive under way or just ended (docs/disruptions/drives.md)
var _brief := false                  # what is asked is shown once the journey is on the screen

## The game's journey book, or null (a tool or a test without the journey tools).
static func of(owner):
	var tools = owner.get("journey_tools")
	return tools.get("book") if tools != null else null

func _ready() -> void:
	if game.get("hud") != null and game.hud.has_signal("action_requested"): game.hud.action_requested.connect(action)
	_take_drive()

func _process(delta: float) -> void:
	if page != null and page.visible and game.hud.modal != MODAL: page.hide()
	if game.get_tree().get_meta("benchmark", false): return
	if game.time_skip != null and game.time_skip.running(): return
	look()
	if _brief and game.hud.modal == "pause" and game.get("_geographic_loading") != true:
		_brief = false
		_open(func(): page.show_drive(drive.drive, [["Start driving", "report:resume"], ["Pause menu", "report:pause"]]))
	if not unfiled.is_empty():
		_retry -= delta
		if _retry <= 0.0: _retry = RETRY; _file_again()
	if _offer and game.hud.modal.is_empty() and not game.dispatcher._root.visible and not latest.is_empty():
		_offer = false
		if game.own_train_id() == latest.report.service: open_report(latest.report)

# --- Recording --------------------------------------------------------------------------

## One look at every train on record: the player's own each frame, the others (left, or parked
## while another is driven) once a second.
func look() -> void:
	var w: RailWorld = game.world
	if w == null: return
	var own: String = game.own_train_id()
	if not own.is_empty() and not records.has(own) and Record.recordable(w, own):
		var fresh := Record.new()
		fresh.begin(w, own, _note)
		records[own] = fresh
	_note = ""
	for id: String in records.keys():
		var record: Record = records[id]
		if id != own:
			# A ride stepped off, or a train hardly touched, is no journey.
			if record.data.time.driven < DROVE: records.erase(id); continue
			if not _skipped and w.clock_seconds() - record.data.clock < Record.LOOK_EVERY: continue
		var t: Train = w.trains.get(id)
		record.observe(w, Record.DRIVEN if id == own and t != null and not t.automatic else Record.AUTO, _skipped)
		if drive != null and drive.look(record, w): _drive_over(record)
		var end: String = record.ended(w)
		if end.is_empty(): continue
		if end == "terminus" and record.unloading(w) and w.clock_seconds() - record.data.calls[-1].arr < UNLOAD_LIMIT: continue
		_finish(id, "left" if end == "removed" else end)
	_skipped = false

## The time skip has given the railway back: what went by was not driven by anyone here.
func skipped() -> void:
	_skipped = true
	look()

## Whether a report was waiting to open; the caller offers it instead.
func ready_to_show() -> bool:
	var waiting := _offer
	_offer = false
	return waiting

func _finish(id: String, end: String) -> void:
	var record: Record = records[id]
	records.erase(id)
	# A short drive that ended at this very call has told it all already.
	if int(record.data.get("told", -1)) >= record.data.calls.size() - 1: return
	var time: Dictionary = record.data.time
	if time.driven < DROVE and time.auto + time.skipped < RODE: return
	_file(record.report(game.world, end))
	var own: bool = id == game.own_train_id()
	# Off the map, game/boundary_arrival.gd opens it once it has moved the camera.
	_offer = own and time.driven >= DROVE and end == "terminus"
	if not own and not latest.id.is_empty(): game.hud.toast("%s has ended its journey · its report is in the logbook" % id)
	elif own and not _offer and end == "terminus": game.hud.toast("Journey complete · Pause → Journey report")

## Into the logbook, and `latest`.
func _file(report: Dictionary) -> void:
	report.finished_at = Time.get_datetime_string_from_system(false, true)
	report.build = preload("res://game/build_version.gd").current()
	report.timetable = str(game.get_tree().get_meta("timetable_id", ""))
	report.assessment = Rules.assess(report)
	latest = {id = "", report = report}
	var filed: Dictionary = logbook.add(report)
	if filed.ok: latest.id = filed.id
	else:
		unfiled.append(report); _retry = RETRY
		game.hud.toast("The journey report could not be written; it is kept and tried again. " + filed.reason, true)

# --- A short drive (game/drive_session.gd) -------------------------------------------------------------

## The drive this journey was started for, handed over by its start (persistence/short_drives.gd).
func _take_drive() -> void:
	var tree: SceneTree = game.get_tree()
	if not tree.has_meta(Drive.Drives.KEY): return
	var staged = tree.get_meta(Drive.Drives.KEY); tree.remove_meta(Drive.Drives.KEY)
	drive = Drive.begin(staged)
	if drive != null and (game.get("train") == null or game.train.id != drive.drive.service): drive = null
	_brief = drive != null
	_drive_card()

func _drive_card() -> void:
	if drive == null or drive.ended or not game.hud is CanvasLayer: return
	var card: Control = preload("res://game/drive_card.gd").new()
	card.book = self
	game.hud.add_child(card)

## At its last call: the report opens, the train is still the player's.
func _drive_over(record: Record) -> void:
	drive.ended = true
	record.data.told = int(drive.drive.last)
	_file(drive.report(record, game.world))
	_offer = record.data.service == game.own_train_id()

func _file_again() -> void:
	for report: Dictionary in unfiled.duplicate():
		var filed: Dictionary = logbook.add(report)
		if not filed.ok: return
		unfiled.erase(report)
		if latest.get("report") == report: latest.id = filed.id

# --- Saved with a journey (game/save_load.gd) ------------------------------------------------

func to_save() -> Dictionary:
	var kept := []
	for record: Record in records.values(): kept.append(record.data.duplicate(true))
	return {version = Record.VERSION, records = kept, latest = str(latest.get("id", "")), unfiled = unfiled.duplicate(true),
		drive = drive.to_save() if drive != null else null}

## `saved`: the session's journey record, null for a save made before there was one: the record
## then begins at the moment of the load, and says so.
func restore(saved) -> void:
	records.clear(); latest = {}; unfiled = []; _offer = false; drive = null
	_note = "old_save"
	if not saved is Dictionary: return
	_note = ""
	var kept = saved.get("records")
	for entry in kept if kept is Array else []:
		var record := Record.new()
		if record.resume(entry) and game.world.trains.has(record.data.service) and record.data.clock <= game.world.clock_seconds() + .001:
			records[record.data.service] = record
		else: _note = "damaged"
	drive = Drive.from_save(saved.get("drive"))
	if drive != null and not records.has(drive.drive.service): drive = null
	_drive_card()
	var waiting = saved.get("unfiled")
	for report in waiting if waiting is Array else []:
		if report is Dictionary and report.has("calls"): unfiled.append(report)
	var id := str(saved.get("latest", ""))
	if not id.is_empty():
		var read: Dictionary = logbook.read(id.validate_filename())
		if read.ok: latest = {id = id, report = read.report}

# --- The pages ---------------------------------------------------------------------------------

## The page's and the pause menu's choices (the HUD's `action_requested`).
func action(command: String) -> void:
	match command:
		"report:open": open_current()
		"report:last":
			if not latest.is_empty(): open_report(latest.report)
		"report:logbook": _open(func(): page.show_logbook())
		"report:resume": _close(); game._set_paused(false)
		"drive:next", "drive:again", "drive:list": _leave_for(command)

## From a drive's report to another drive, by way of Home, which starts it at once
## (game/launch_home.gd). A drive still under way asks first, as Restart does.
func _leave_for(command: String) -> void:
	if drive == null: return
	if not drive.ended: game._request_action("restart"); return
	var wanted: String = drive.drive.id
	if command == "drive:next": wanted = str(_next_drive().get("id", ""))
	game.get_tree().set_meta(Drive.Drives.AGAIN, "" if command == "drive:list" else wanted)
	_close()
	game._return_to_landing()

func _next_drive() -> Dictionary:
	var day := preload("res://persistence/operating_days.gd").definition(str(game.get_tree().get_meta("timetable_id", "")))
	return Drive.Drives.after(Drive.Drives.kept(day).drives, drive.drive.id, Drive.Drives.results(logbook.entries().rows))

## The report of the journey under way, or of the one that has just ended.
func open_current() -> void:
	var own: String = game.own_train_id()
	if records.has(own):
		var record: Record = records[own]
		var report: Dictionary = record.report(game.world, "")
		report.finished_at = ""
		report.assessment = Rules.assess(report)
		open_report(report)
	elif not latest.is_empty(): open_report(latest.report)
	else: game.hud.toast("No journey to report on yet: take a train with a timetable")

func open_report(report: Dictionary) -> void:
	var choices := []
	if report.has("drive") and drive != null and drive.ended:
		var next := _next_drive()
		if not next.is_empty(): choices.append(["Next drive: " + str(next.title), "drive:next"])
		choices.append_array([["This drive again", "drive:again"], ["All short drives", "drive:list"], ["Carry on with this train", "report:resume"]])
	elif str(report.end.kind).is_empty():
		choices = [["Back to the journey", "report:resume"]]
		if drive != null and not drive.ended: choices.append(["Start this drive again", "drive:again"])
	elif str(report.end.kind) == "boundary": choices = [["Open Dispatch: choose another train", "skip:dispatch"]]
	else: choices = [["Carry on", "report:resume"], ["Open Dispatch: choose another train", "skip:dispatch"]]
	choices.append_array([["Logbook", "report:logbook"], ["Pause menu", "report:pause"]])
	_open(func(): page.show_report(report, choices))

func _open(fill: Callable) -> void:
	if game.hud.modal != MODAL:
		game._set_paused(true)
		game.dispatcher.set_open(false)
		game._restore_ui()
		game.hud.show_modal(MODAL)
	if page == null:
		page = Pages.new(logbook)
		game.hud._shade.add_child(page)
		page.closed.connect(back)
		page.acted.connect(_chosen)
		# The HUD and the controller move among the page's own choices.
		page.built.connect(func(): game.hud._buttons = page.actions)
	# The HUD's own dialog is empty for a page it does not know; this one takes its place.
	game.hud._dialog.visible = false
	page.show()
	fill.call()

func _chosen(command: String) -> void:
	if command == "report:pause": back()
	elif command.begins_with("report:"): action(command)
	else: game.hud.action_requested.emit(command)

## B / Esc (the page first goes back within itself): the pause menu.
func back() -> void:
	game.hud.show_modal("pause", game.labels_enabled)
	page.hide()

func _close() -> void:
	game.hud.show_modal("")
	if page != null: page.hide()

## The train has left the map (game/boundary_arrival.gd): its report, if there is one.
func show_end() -> bool:
	look()
	_offer = false
	if latest.is_empty() or latest.report.service != game.train.id or str(latest.report.end.kind) != "boundary": return false
	open_report(latest.report)
	return true

# --- Leaving -------------------------------------------------------------------------------------

## A journey that has reached its last call is over, whether or not the player waited for the
## passengers to get off.
func _exit_tree() -> void:
	if game == null or game.world == null or game.get_tree().get_meta("benchmark", false): return
	for id: String in records.keys():
		var end: String = records[id].ended(game.world)
		if end in ["terminus", "boundary"]: _finish(id, end)
	_file_again()
	# "Restart" of a short drive starts the drive, not its service from the beginning.
	var tree: SceneTree = game.get_tree()
	if drive != null and str(tree.get_meta("launch_service", "")) == drive.drive.service:
		for key in ["launch_service", "launch_passenger", "launch_depot"]:
			if tree.has_meta(key): tree.remove_meta(key)
		tree.set_meta(Drive.Drives.AGAIN, drive.drive.id)
