extends RefCounted
## A stopping train the length of the whole map has 72 calls: the service browser's page, the driver's
## card, the journey record, its report and the logbook hold them all.
const Launch := preload("res://game/launch.gd")
const Pages := preload("res://game/journey_pages.gd")
const Record := preload("res://game/journey_record.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Logbook := preload("res://persistence/logbook.gd")
const LineAhead := preload("res://game/line_ahead.gd")
const Drive := preload("res://tests/journey_drive.gd")
const CALLS := 72
const FOLDER := "res://.local/many-stops-test"

func _calls() -> Array:
	var rows := []
	for i in CALLS:
		rows.append({name = "Stop %d" % (i + 1), kind = "stop", booked_arr = 30000.0 + i * 600, booked_dep = 30060.0 + i * 600, arr = 30010.0 + i * 600 if i > 0 else -1.0,
			dep = 30070.0 + i * 600 if i < CALLS - 1 else -1.0, by = "driven" if i > 0 else "before", left_by = "driven", result = "served",
			offset = 2.0, final = .2, peak = .5, emergency = false, early = 0.0})
	return rows

func test_the_report_and_the_logbook_hold_72_calls():
	var r := Record.blank()
	r.erase("work")
	r.merge({uid = "L1-1", service = "L1", name = "Long Passenger", origin = "Stop 1", destination = "Stop 72", finished_at = "2026-12-26 10:00:00",
		end = {kind = "terminus", clock = 72600.0, place = "at Stop 72"}, end_late = 10.0}, true)
	r.time.driven = 42000.0; r.metres.driven = 500000.0; r.calls = _calls()
	r.assessment = Rules.assess(r)
	var folder := ProjectSettings.globalize_path(FOLDER)
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	var book := Logbook.new(FOLDER)
	var filed := book.add(r)
	if not filed.ok: return filed.reason
	var read := book.read(filed.id)
	if not read.ok or read.report.calls.size() != CALLS: return "the logbook gives back %s" % [read.get("reason", read.report.calls.size() if read.ok else "nothing")]
	var pages := Pages.new(book)
	(Engine.get_main_loop() as SceneTree).root.add_child(pages)
	pages.show_report(read.report, [["Close", "close"]])
	var table: Node = pages.calls_scroll.get_child(0)
	var cells := table.get_child_count(); var last: String = table.get_child(cells - 6).text
	pages.free()
	return true if cells == 6 * (CALLS + 1) and last == "Stop 72" else "%d cells, the last row is %s" % [cells, last]

func test_the_browser_lists_72_calls():
	var browser = Launch.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(browser)
	var calls := []
	for i in CALLS: calls.append({name = "Stop %d" % (i + 1), arrival = 30000.0 + i * 600, departure = 30060.0 + i * 600, distance_m = i * 8000.0})
	var row := {id = "L1", name = "Long Passenger", origin = "Stop 1", destination = "Stop 72", stock = "icf", departure = 30060.0, start_clock = 30000.0, duration = 42540.0,
		stops = CALLS, cars = 12, average_kmh = 48.0, distance_m = 568000.0, calls = calls, file = "L1.bin"}
	browser.services = [row]; browser.facts = {}; browser.traffic_data = {}
	browser.period = 0; browser.search.text = ""; browser.library.stock = ""; browser.library.through_only = false; browser.library.favourites_only = false
	browser.refresh(); browser._select(0)
	var cells: int = browser.calls_grid.get_child_count()
	browser.free() # (at once: a page left in the tree takes Escape from the tests after it)
	return true if cells == 3 * (CALLS + 1) else "%d cells for %d calls" % [cells, CALLS]

## A real train whose list of calls is long: K1's own, with the calls it has made repeated before them.
func test_the_record_and_the_card_follow_a_train_with_72_calls():
	var d := Drive.new(2)
	var tt = d.t.timetable
	var more: int = CALLS - tt.stops.size()
	if more <= 0: return true
	var before: Array = []
	for i in more: before.append(tt.stops[0].duplicate(true))
	var early := []; for i in more: early.append(tt.departure)
	tt.stops = before + tt.stops; tt.index += more
	for key in ["actual_arrivals", "actual_departures"]:
		var list = tt.get(key); var fill = list.duplicate(); fill.clear()
		for i in more: fill.append(early[i])
		fill.append_array(list); tt.set(key, fill)
	var card := LineAhead.new().ahead(d.w, d.t)
	if card.rows.is_empty() or card.rows.size() > 4: return "the card shows %d rows" % card.rows.size()
	d.begin()
	if d.record.data.calls.size() != CALLS: return "the record begins with %d calls" % d.record.data.calls.size()
	var again := Record.new()
	return true if again.resume(d.record.data.duplicate(true)) and again.data.calls.size() == CALLS else "the record does not go on after a load"
