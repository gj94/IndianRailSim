extends RefCounted
## The timetable builder app's logic without its window (docs/tt-builder-app.md): what
## a time cell reads, the edits on a document, undo and redo, and "fill realistic times".

const Times := preload("res://tools/tt_builder/app/times.gd")
const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Model := preload("res://tools/tt_builder/app/model.gd")
const Fill := preload("res://tools/tt_builder/app/fill.gd")
const Document := preload("res://tools/tt_builder/core/document.gd")
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")

static var _cat = null


static func _catalogue():
	if _cat == null:
		_cat = Catalogue.load()
	return _cat


func _t(h: int, m: int, s := 0) -> int:
	return h * 3600 + m * 60 + s


func _service(id: String, calls: Array) -> Dictionary:
	var s := {"id": id, "name": "Test " + id, "stock": "memu3", "calls": []}
	for c in calls:
		s.calls.append(Ops.new_call(c[0], c[1] if c.size() > 1 else "", c[2] if c.size() > 2 else -1, c[3] if c.size() > 3 else -1, c[4] if c.size() > 4 else false))
	return s


func test_time_cells_read_every_form() -> Variant:
	var core := Callable(Document, "parse_time")
	var prev := _t(6, 0)
	var cases := [["0615", _t(6, 15)], ["615", _t(6, 15)], ["6:15", _t(6, 15)], ["06:15:30", _t(6, 15, 30)],
		["6.15", _t(6, 15)], ["061530", _t(6, 15, 30)], ["+3", _t(6, 3)], ["+1:30", _t(6, 1, 30)], ["+90s", _t(6, 1, 30)],
		["+2.5", _t(6, 2, 30)], ["", -1], ["D2 06:15", _t(30, 15)], ["30:15", _t(30, 15)], ["00:30+1", _t(24, 30)]]
	for c in cases:
		var r := Times.parse_cell(c[0], prev, core)
		if not r.ok or r.value != c[1]:
			return "%s read as %s, expected %d" % [c[0], str(r), c[1]]
	# A time well before the one before it is the next morning.
	var late := Times.parse_cell("00:15", _t(23, 50), core)
	if late.value != _t(24, 15):
		return "00:15 after 23:50 should be the next day, got %d" % late.value
	for bad in ["25:61", "abc", "6:5", "+x"]:
		if Times.parse_cell(bad, prev, core).ok:
			return "%s should not read as a time" % bad
	if Times.parse_cell("+3", -1, core).ok:
		return "+3 with no time before it should not read"
	if Times.clock_text(_t(24, 30)) != "00:30+1" or Times.duration_text(_t(1, 5)) != "1h05" or Times.duration_text(90) != "1:30":
		return "clock or duration text"
	return true


func test_services_add_duplicate_delete_move() -> Variant:
	var doc := Document.new_document("T")
	var a := Ops.add_service(doc, Ops.new_service(doc, "memu3"))
	var b := Ops.add_service(doc, Ops.new_service(doc, "lhb"))
	if doc.services[a].id != "S001" or doc.services[b].id != "S002":
		return "ids %s %s" % [doc.services[a].id, doc.services[b].id]
	doc.services[0].calls = _service("x", [["ERS", "", -1, _t(6, 0)], ["ALLP", "", _t(7, 0), -1]]).calls
	var c := Ops.duplicate_service(doc, 0)
	if c != 1 or doc.services[1].id != "S003" or doc.services[1].name != doc.services[0].name + " copy" or doc.services[1].calls != doc.services[0].calls:
		return "duplicate: %s" % str(doc.services[1])
	doc.services[1].calls[0].dep = 1
	if doc.services[0].calls[0].dep == 1:
		return "a duplicate shares its calls with the original"
	if Ops.move_service(doc, 0, 1) != 1 or doc.services[1].id != "S001":
		return "move down"
	if Ops.move_service(doc, 0, -1) != 0:
		return "move above the top"
	Ops.delete_service(doc, 1)
	if Ops.index_of(doc, "S001") != -1 or doc.services.size() != 2:
		return "delete"
	return true


func test_calls_keep_the_ends_clean() -> Variant:
	var s := _service("S1", [["ERS", "", -1, _t(6, 0)], ["ALLP", "", _t(7, 0), -1]])
	# A call added after the last: the old last keeps its arrival, the new last has no departure.
	Ops.insert_call(s, 2, Ops.new_call("KYJ", "", _t(7, 40), _t(7, 45)))
	if s.calls[2].dep != -1 or s.calls[1].arr != _t(7, 0):
		return "after appending: %s" % str(s.calls)
	# Deleting the first call: the new first has no arrival and stops.
	s.calls[1].pass = true
	Ops.delete_call(s, 0)
	if s.calls[0].arr != -1 or s.calls[0].pass:
		return "after deleting the first: %s" % str(s.calls[0])
	if Ops.move_call(s, 0, 1) != 1 or s.calls[0].station != "KYJ" or s.calls[0].arr != -1:
		return "move call: %s" % str(s.calls)
	return true


func test_repeat_every_n_minutes() -> Variant:
	var doc := Document.new_document("T")
	doc.services.append(_service("S001", [["ERS", "", -1, _t(6, 0)], ["SRTL", "", _t(6, 35), _t(6, 36)], ["ALLP", "", _t(7, 0), -1]]))
	doc.services[0].name = "Alappuzha MEMU 06:00"
	var made := Ops.repeat_service(doc, 0, 30 * 60, _t(6, 0), _t(8, 0))
	# 06:00 is the original's own: 06:30, 07:00, 07:30, 08:00.
	if made.size() != 4 or doc.services.size() != 5:
		return "made %d copies" % made.size()
	var third: Dictionary = doc.services[3]
	if third.calls[0].dep != _t(7, 30) or third.calls[1].arr != _t(8, 5) or third.calls[2].arr != _t(8, 30):
		return "the 07:30 copy's times: %s" % str(third.calls)
	if third.name != "Alappuzha MEMU 07:30":
		return "name %s" % third.name
	var ids := {}
	for s in doc.services:
		ids[s.id] = true
	if ids.size() != 5:
		return "ids are not unique"
	if not Ops.repeat_service(doc, 0, 0, _t(6, 0), _t(8, 0)).is_empty():
		return "a step of 0 should make nothing"
	return true


func test_return_working_mirrors_the_times() -> Variant:
	var doc := Document.new_document("T")
	doc.services.append(_service("S001", [["ERS", "ERS_P1", -1, _t(6, 0)], ["TUVR", "", -1, _t(6, 20), true], ["SRTL", "", _t(6, 35), _t(6, 37)], ["ALLP", "ALLP_P1", _t(7, 0), -1]]))
	var at := Ops.return_working(doc, 0, 15 * 60, false)
	var back: Dictionary = doc.services[at]
	var stations: Array = back.calls.map(func(c): return c.station)
	if stations != ["ALLP", "SRTL", "TUVR", "ERS"]:
		return "stations %s" % str(stations)
	# Leaves at 07:15; SRTL 23 min later (the run reversed) with the same dwell; arrives 08:15.
	if back.calls[0].dep != _t(7, 15) or back.calls[0].arr != -1:
		return "first call %s" % str(back.calls[0])
	if back.calls[1].arr != _t(7, 38) or back.calls[1].dep != _t(7, 40):
		return "SRTL %s" % str(back.calls[1])
	if not back.calls[2].pass or back.calls[2].dep != _t(7, 55) or back.calls[2].arr != -1:
		return "the pass keeps its one time in the same field: %s" % str(back.calls[2])
	if back.calls[3].arr != _t(8, 15) or back.calls[3].dep != -1:
		return "last call %s" % str(back.calls[3])
	if back.calls[0].platform != "ALLP_P1" or back.calls[3].platform != "":
		return "platforms: the terminus keeps its own, the rest are the dispatcher's: %s" % str(back.calls)
	if back.stock != "memu3" or back.id == "S001":
		return "stock or id"
	return true


func test_passing_stations_from_the_path() -> Variant:
	var cat = _catalogue()
	if not cat.ok:
		return "catalogue: " + cat.error
	var s := _service("S1", [["ERS", "", -1, _t(6, 0)], ["ALLP", "", _t(7, 0), -1]])
	var expected: Array = cat.path("ERS", "ALLP").stations
	var n := Ops.insert_all_passing(cat, s)
	if n != expected.size() - 2 or s.calls.size() != expected.size():
		return "inserted %d for a path of %d" % [n, expected.size()]
	for i in range(1, s.calls.size() - 1):
		if not s.calls[i].pass or s.calls[i].station != expected[i] or s.calls[i].arr != -1 or s.calls[i].dep != -1:
			return "call %d: %s" % [i, str(s.calls[i])]
	if Ops.insert_all_passing(cat, s) != 0:
		return "a second time should insert nothing"
	return true


func test_suggestions_apply() -> Variant:
	var s := _service("S1", [["ERS", "", -1, _t(6, 0)], ["SRTL", "", _t(6, 35), _t(6, 35)], ["ALLP", "", _t(7, 0), -1]])
	if not Ops.apply_suggestion(s, 1, {"dep": float(_t(6, 36))}) or typeof(s.calls[1].dep) != TYPE_INT or s.calls[1].dep != _t(6, 36):
		return "dep suggestion: %s" % str(s.calls[1])
	if Ops.apply_suggestion(s, 1, {}) or Ops.apply_suggestion(s, 9, {"arr": 1}):
		return "nothing to apply"
	Ops.apply_suggestion(s, -1, {"stock": "lhb"})
	return true if s.stock == "lhb" else "service suggestion"


func test_undo_redo_and_clean_state() -> Variant:
	var model = Model.new()
	model.reset(Document.new_document("T"), "x.ttb.json")
	if model.dirty or model.can_undo():
		return "a fresh document is clean"
	model.edit("Add", func(doc): return Ops.add_service(doc, Ops.new_service(doc, "memu3")), true)
	model.edit("Rename", func(doc): doc.services[0].name = "A")
	if not model.dirty or model.selected != 0 or model.undo_label() != "Rename":
		return "after two edits: dirty %s selected %d" % [model.dirty, model.selected]
	model.edit("Nothing", func(_doc): pass)
	if model.undo_label() != "Rename":
		return "an edit that changes nothing is not an undo step"
	model.undo()
	if model.doc.services[0].name == "A" or model.redo_label() != "Rename":
		return "undo rename"
	model.undo()
	if not model.doc.services.is_empty() or model.dirty:
		return "undone to the saved state should be clean"
	model.redo()
	model.redo()
	if model.doc.services[0].name != "A" or not model.dirty:
		return "redo"
	model.mark_saved("y.ttb.json")
	if model.dirty or model.path != "y.ttb.json":
		return "saved"
	model.undo()
	if not model.dirty:
		return "undoing past the save is a change"
	model.edit("Rename", func(doc): doc.services[0].name = "B")
	if model.can_redo():
		return "a new edit clears redo"
	return true


func test_fill_realistic_times() -> Variant:
	var s := _service("S1", [["ERS", "", -1, _t(6, 0)], ["TNU", "", -1, -1, true], ["KUMM", "", -1, -1, true], ["SRTL", "", _t(6, 20), _t(6, 22)], ["ALLP", "", -1, -1]])
	# A made-up minimum run: 300 s a section and 60 s for each stop at an end.
	var run := func(_stock: String, stations: Array, a: bool, b: bool) -> Dictionary:
		var sections := []
		for i in stations.size() - 1:
			sections.append({"from": stations[i], "to": stations[i + 1], "seconds": 300.0})
		return {"ok": true, "seconds": 300.0 * (stations.size() - 1) + (60.0 if a else 0.0) + (60.0 if b else 0.0), "by_section": sections, "error": ""}
	var r := Fill.fill_times(s, run, 0.1, 60, true, true)
	if not r.ok:
		return r.error
	# ERS to SRTL: 3 sections, 1020 s, +10% = 1122 s, 06:18:42 up to 06:19.
	if s.calls[3].arr != _t(6, 19):
		return "SRTL arrival %s" % Document.time_text(s.calls[3].arr)
	# The longer dwell (2 min) is kept: 06:21. Then 420 s + 10% = 462 s: 06:28:42, 06:29.
	if s.calls[3].dep != _t(6, 21) or s.calls[4].arr != _t(6, 29) or s.calls[4].dep != -1:
		return "SRTL and ALLP: %s %s" % [str(s.calls[3]), str(s.calls[4])]
	# The passes: where the sections put them in the minimum run (300 and 600 of 1020 s),
	# stretched to the run as timed (1140 s), on the half minute: 335 s and 671 s.
	if s.calls[1].dep != _t(6, 5, 30) or s.calls[2].dep != _t(6, 11) or s.calls[1].arr != -1:
		return "passing times %s %s" % [Document.time_text(s.calls[1].dep), Document.time_text(s.calls[2].dep)]
	# The checks' dwell for a stop wins over a shorter one given: 2:30 at SRTL.
	var again := _service("S3", [["ERS", "", -1, _t(6, 0)], ["SRTL", "", _t(6, 20), _t(6, 21)], ["ALLP", "", -1, -1]])
	Fill.fill_times(again, run, 0.1, 60, false, true, {1: 150})
	if again.calls[1].dep - again.calls[1].arr != 180:
		return "the checks' 2:30 dwell, on whole minutes, is 3:00: %s" % str(again.calls[1])
	var none := _service("S2", [["ERS"], ["ALLP"]])
	if Fill.fill_times(none, run, 0.1, 60, true, true).ok:
		return "no first departure: nothing to fill from"
	return true
