extends RefCounted
## The player's finished journeys, one file each in user://logbook (docs/journey-report.md).
## A file is a marker line, the SHA-256 of the rest, then the report as JSON. Finishing a
## journey writes one new file and touches no other, so nothing that goes wrong can cost
## more than one report. A file that cannot be read is left where it is and said to be
## unreadable; one made by a newer version is left alone.
const Record := preload("res://game/journey_record.gd")
const Rules := preload("res://game/journey_assessment.gd")
const MAGIC := "TRAINGAME-JOURNEY"
const VERSION := 1
const ENDING := ".journey"
const MAX_BYTES := 4 * 1024 * 1024

var directory := "user://logbook"

func _init(root: String = "user://logbook") -> void:
	directory = root

static func problem(reason: String) -> Dictionary:
	return {ok = false, reason = reason}

## What every report has; a file from an older version is given what it lacks.
static func shape() -> Dictionary:
	var fields := Record.blank()
	fields.erase("work")
	fields.merge({end = {kind = "", clock = -1.0, place = ""}, end_late = 0.0, finished_at = "", build = "", timetable = "", assessment = {}})
	return fields

static func _digest(text: String) -> String:
	return text.sha256_text()

## Files a finished journey: {ok, reason, id}. Written beside its place, read back, then moved
## into it, so a file in the logbook is always whole. Filing the same report twice (a retry)
## leaves one.
func add(report: Dictionary) -> Dictionary:
	var kept := report.duplicate(true)
	kept.erase("work")
	kept.version = VERSION
	var id := "%s-%s" % [str(kept.get("finished_at", "")).replace("-", "").replace(":", "").replace(" ", "-").replace("T", "-"), str(kept.get("uid", "")).validate_filename()]
	var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if error != OK: return problem("Cannot create the logbook folder: " + error_string(error))
	var target := path(id)
	var body := JSON.stringify(kept, "", true, true)
	if FileAccess.file_exists(target) and read_file(target).ok: return {ok = true, reason = "", id = id}
	var temporary := target + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return problem("Cannot write the logbook: " + error_string(FileAccess.get_open_error()))
	file.store_string("%s\n%s\n%s" % [MAGIC, _digest(body), body])
	file.flush()
	error = file.get_error(); file.close()
	if error != OK or not read_file(temporary).ok: return problem("The report could not be written whole")
	error = DirAccess.rename_absolute(temporary, target)
	if error != OK: return problem("Cannot put the report in the logbook: " + error_string(error))
	return {ok = true, reason = "", id = id}

func path(id: String) -> String:
	return directory.path_join(id + ENDING)

func read(id: String) -> Dictionary:
	return read_file(path(id))

## {ok, reason, newer, report}
func read_file(file_path: String) -> Dictionary:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null: return problem("The report cannot be opened")
	if file.get_length() > MAX_BYTES: return problem("The report is too large to be one")
	var bytes := file.get_buffer(file.get_length()); file.close()
	var text := bytes.get_string_from_utf8()
	if text.get_slice("\n", 0) != MAGIC: return problem("This is not a journey report")
	var digest := text.get_slice("\n", 1)
	var body := text.substr(MAGIC.length() + digest.length() + 2)
	if _digest(body) != digest: return problem("The report is damaged")
	var parsed = JSON.parse_string(body)
	if not parsed is Dictionary or not parsed.get("service") is String or not parsed.get("calls") is Array: return problem("The report is incomplete")
	if int(parsed.get("version", 0)) > VERSION: return {ok = false, newer = true, reason = "Made by a newer version of the game"}
	var report := Record.filled(parsed, shape())
	var call_shape := {name = "", kind = "stop", booked_arr = -1.0, booked_dep = -1.0, arr = -1.0, dep = -1.0, by = "", left_by = "", result = "",
		offset = 0.0, final = -1.0, peak = -1.0, emergency = false, early = 0.0}
	for i in report.calls.size():
		if not report.calls[i] is Dictionary: return problem("The report is incomplete")
		report.calls[i] = Record.filled(report.calls[i], call_shape)
	if report.calls.is_empty(): return problem("The report is incomplete")
	for list in ["waits", "passes", "signals", "incidents"]: report[list] = report[list].filter(func(row): return row is Dictionary)
	# A report keeps the result it was given; one without (or with one this version cannot
	# show) is judged by today's rules.
	if not report.assessment.get("headline") is String or not report.assessment.get("areas") is Array: report.assessment = Rules.assess(report)
	return {ok = true, reason = "", report = report}

## Every report, newest first: {rows: [{id, report}], unreadable: [file names], newer: count}.
func entries() -> Dictionary:
	var result := {rows = [], unreadable = [], newer = 0}
	if not DirAccess.dir_exists_absolute(directory): return result
	var names := Array(DirAccess.get_files_at(directory))
	# The game stopped between writing a report and moving it into place: it is whole.
	for name: String in names.duplicate():
		if not name.ends_with(ENDING + ".tmp"): continue
		var place := directory.path_join(name.trim_suffix(".tmp"))
		if not FileAccess.file_exists(place) and read_file(directory.path_join(name)).ok and DirAccess.rename_absolute(directory.path_join(name), place) == OK:
			names.append(name.trim_suffix(".tmp"))
	for name: String in names:
		if not name.ends_with(ENDING): continue
		var kept := read_file(directory.path_join(name))
		if kept.ok: result.rows.append({id = name.trim_suffix(ENDING), report = kept.report})
		elif kept.get("newer", false): result.newer += 1
		else: result.unreadable.append(name)
	result.rows.sort_custom(func(a, b): return a.id > b.id if a.report.finished_at == b.report.finished_at else a.report.finished_at > b.report.finished_at)
	return result

## Every journey once: one finished again from a save made before its end counts as its
## newest finish. (`rows` newest first, as `entries` gives them.)
static func once_each(rows: Array) -> Array:
	var seen := {}
	return rows.filter(func(row):
		var uid: String = row.report.uid
		if uid.is_empty(): return true
		if seen.has(uid): return false
		seen[uid] = true
		return true)

## Sums over the logbook, never stored.
static func totals(rows: Array) -> Dictionary:
	var sum := {journeys = 0, driven_s = 0.0, driven_m = 0.0, stops = 0, gentle = 0, passengers = 0, signals = 0, well_driven = 0, judged = 0, won = 0.0}
	for row: Dictionary in once_each(rows):
		var r: Dictionary = row.report
		sum.journeys += 1
		sum.driven_s += r.time.driven; sum.driven_m += r.metres.driven
		sum.won += maxf(0.0, -Rules.own_loss(r))
		for call: Dictionary in Rules.driven_stops(r):
			if call.result != "served": continue
			sum.stops += 1
			if Rules.stop_feel(call) == "gentle": sum.gentle += 1
		sum.signals += r.signals.filter(func(s): return s.get("by", "") == "driven").size()
		if not r.assessment.get("judged", false): continue
		sum.judged += 1
		sum.passengers += int(r.passengers.get("carried", 0))
		if r.assessment.get("tone", "") == Rules.GOOD: sum.well_driven += 1
	return sum

## The best of each kind so far: [{title, value, id, service}].
static func bests(rows: Array) -> Array:
	var found := {}
	var streak := 0; var best_streak := 0; var streak_row := {}
	var ordered := once_each(rows); ordered.reverse()
	for row: Dictionary in ordered:
		var r: Dictionary = row.report
		if not r.assessment.get("judged", false): continue
		_best(found, "drive", r.metres.driven, row)
		_best(found, "won", -Rules.own_loss(r) if -Rules.own_loss(r) >= 60.0 else 0.0, row)
		var stops := Rules.driven_stops(r)
		var gentle := stops.filter(func(c): return c.result == "served" and Rules.stop_feel(c) == "gentle")
		if gentle.size() == stops.size(): _best(found, "gentle", gentle.size(), row)
		if stops.size() >= 5 and stops.all(func(c): return c.result == "served"):
			var from_mark := 0.0
			for c: Dictionary in stops: from_mark += absf(c.offset)
			_best(found, "mark", 1000.0 - from_mark / stops.size(), row)
		streak = streak + 1 if r.assessment.get("tone", "") == Rules.GOOD else 0
		if streak > best_streak: best_streak = streak; streak_row = row
	var result := []
	for kind in [["drive", "Longest drive"], ["gentle", "Most stops, all gentle"], ["mark", "Closest to the mark"], ["won", "Most time won back"]]:
		if not found.has(kind[0]): continue
		var value: float = found[kind[0]].value
		var text: String = {"drive": "%.1f km" % (value / 1000.0), "gentle": Rules.plural(roundi(value), "stop"), "mark": "%.1f m on average" % (1000.0 - value), "won": Rules.span(value)}[kind[0]]
		result.append({title = kind[1], value = text, id = found[kind[0]].row.id, service = found[kind[0]].row.report.service})
	if best_streak > 1: result.append({title = "Well-driven runs in a row", value = str(best_streak), id = streak_row.id, service = streak_row.report.service})
	return result

static func _best(found: Dictionary, kind: String, value: float, row: Dictionary) -> void:
	if value > 0.0 and (not found.has(kind) or value > found[kind].value): found[kind] = {value = value, row = row}
