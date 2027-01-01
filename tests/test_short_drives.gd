extends RefCounted
## The short drives (docs/disruptions/drives.md): the finder on a small made-up day, the goals
## and whose fault a late arrival is, a drive from its start to its report in the journey book,
## and the list that ships with the day.
const Map := preload("res://persistence/drive_map.gd")
const Day := preload("res://persistence/drive_day.gd")
const Finder := preload("res://persistence/drive_finder.gd")
const Drives := preload("res://persistence/short_drives.gd")
const Goals := preload("res://game/drive_goals.gd")
const Session := preload("res://game/drive_session.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Record := preload("res://game/journey_record.gd")
const Logbook := preload("res://persistence/logbook.gd")
const Drive := preload("res://tests/journey_drive.gd")
const Book := preload("res://tests/test_journey_book.gd")
const FOLDER := "res://.local/journey-tests/drives"
const NOON := 43200.0

# --- A made-up day ---------------------------------------------------------------------------

## Eight stations five kilometres apart on one line, A to H; single beyond E. F is 200 m up.
func _map(single_from: int = 4) -> Dictionary:
	var stations := []; var sections := []
	for i in 8:
		stations.append({code = "ABCDEFGH"[i], name = "Town " + "ABCDEFGH"[i], s = i * 5000.0, height = 200.0 if i >= 5 else 0.0, point = [i * 5000.0, 0.0]})
		if i > 0: sections.append({a = "ABCDEFGH"[i - 1], b = "ABCDEFGH"[i], start = i * 5000.0 - 4500.0, end = i * 5000.0 - 500.0, tracks = 1 if i > single_from else 2})
	return Map.from(stations, sections, [{start = 5600.0, end = 6000.0}, {start = 10600.0, end = 10900.0}])

## A service calling at `calls`: [[station index, arrival, departure]], seconds from `from`.
func _service(id: String, calls: Array, from: float = NOON, stock: String = "icf", category: String = "local") -> Dictionary:
	var row := {id = id, name = "Service " + id, stock = stock, cars = 12, start_clock = from + calls[0][2] - 100.0, origin = "Town A", destination = "Town H",
		journey = {category = category, origin = "Town A", destination = "Town H"}, calls = []}
	for call: Array in calls:
		row.calls.append({name = "Town " + "ABCDEFGH"[call[0]], arrival = from + call[1], departure = from + call[2], distance_m = absf(call[0] - calls[0][0]) * 5000.0})
	return row

## Every five minutes of the day.
func _states() -> Array:
	return range(0, 300).map(func(i): return {id = "T%06d" % (i * 300), clock = i * 300.0})

func _find(rows: Array, events: Array = [], map: Dictionary = _map()) -> Array:
	return Finder.new(Day.from(rows, _states(), events, {}), map).find()

func _of(drives: Array, kind: String) -> Array:
	return drives.filter(func(d): return d.kind == kind)

## Slow: leaves B on the minute after a state, stands seven minutes in D while the express goes by.
func _slow() -> Dictionary:
	return _service("SLOW", [[0, 0, 0], [1, 300, 360], [2, 720, 750], [3, 1140, 1560], [4, 1920, 1950], [5, 2280, 2310]])

func _pass(at: float, kind: String, station: int, other: String = "FAST") -> Dictionary:
	return {time = NOON + at, cleared = NOON + at + 20.0, kind = kind, a = "SLOW", b = other, overtaker = other, station = "ABCDEFGH"[station], location = "Town " + "ABCDEFGH"[station]}

func _fast() -> Dictionary:
	return _service("FAST", [[0, 900, 900], [6, 2400, 2430]], NOON, "lhb", "superfast")

func test_a_train_held_in_a_loop_is_found_with_its_goal():
	var loops := _of(_find([_slow(), _fast()], [_pass(1440.0, "overtake", 3)]), "loop")
	if loops.size() != 1: return "found %d" % loops.size()
	var d: Dictionary = loops[0]
	if d.service != "SLOW" or d.promise.other != "FAST" or d.promise.by_you or d.promise.at != 3: return str(d)
	var clear: Dictionary = d.goals[0]
	if clear.kind != "clear" or clear.call != 3 or clear.by > NOON + 1440.0 - 60.0 or clear.by < NOON + 1140.0 + 30.0: return "to be clear by: " + str(clear)
	if not "Town D" in d.title or not "Service FAST" in d.words: return "words: %s | %s" % [d.title, d.words]
	var running: float = d.arrives - d.leaves
	if running < 1200.0 or running > 2700.0: return "%.0f s long" % running
	return true if Drives.valid(JSON.parse_string(JSON.stringify(d))) else "not a drive a file can hold"

func test_an_overtake_with_no_time_to_get_clear_is_not_offered():
	# The express is on the slow train's heels: nothing the player could do about it.
	return true if _of(_find([_slow(), _fast()], [_pass(1200.0, "overtake", 3)]), "loop").is_empty() else "offered"

func test_a_crossing_counts_only_on_single_line():
	var meet := _pass(1440.0, "crossing", 3)
	if not _of(_find([_slow(), _fast()], [meet]), "crossing").is_empty(): return "a meeting on double line"
	var found := _of(_find([_slow(), _fast()], [meet], _map(2)), "crossing")
	return true if found.size() == 1 and found[0].promise.kind == "crossing" else "single line: %d" % found.size()

func test_the_overtaking_train_has_its_own_drive():
	var rows := [_slow(), _service("FAST", [[0, 0, 900], [3, 1500, 1530], [6, 2400, 2430]], NOON, "lhb", "superfast")]
	var found := _of(_find(rows, [_pass(1440.0, "overtake", 3)]), "overtake")
	return true if found.size() == 1 and found[0].service == "FAST" and found[0].promise.by_you and found[0].promise.other == "SLOW" else str(found)

func test_a_drive_begins_at_a_stand_soon_after_a_recorded_state():
	var found := _find([_slow(), _fast()], [_pass(1440.0, "overtake", 3)])
	if found.is_empty(): return "none"
	for d: Dictionary in found:
		if d.clock - d.state_clock > Finder.LEAD: return "%s is %d s from its state" % [d.id, d.clock - d.state_clock]
		if d.leaves - d.clock < Finder.TAKE_OVER_LEAST: return "no time to take over: " + d.id
	# Its calls half way between two states are no start: with none near, there is no drive.
	var day := Day.from([_slow(), _fast()], [{id = "T000000", clock = 0.0}], [_pass(1440.0, "overtake", 3)], {})
	for d: Dictionary in Finder.new(day, _map()).find():
		if d.state != "start": return "begun from a state long before: " + d.id
	return true

func test_kinds_come_from_the_timetable_the_map_and_the_clock():
	var stopping := _service("MANY", [[0, 0, 0], [1, 240, 270], [2, 500, 530], [3, 760, 790], [4, 1020, 1050], [5, 1280, 1310], [6, 1540, 1570]])
	var found := _find([stopping])
	if _of(found, "stopping").size() != 1 or _of(found, "stopping")[0].stops != 6: return "stopping: " + str(_of(found, "stopping"))
	if _of(found, "climb").is_empty() and _of(_find([_service("UP", [[0, 0, 0], [5, 1500, 1530]])]), "climb").is_empty(): return "no climb"
	if _of(_find([_service("UP", [[0, 0, 0], [5, 1500, 1530]])]), "bridges").is_empty(): return "no bridges"
	if not _of(_find([_service("UP", [[0, 0, 0], [5, 1500, 1530]], 0.0)]), "bridges").is_empty(): return "bridges to look at, in the dark"
	if _of(_find([_service("OWL", [[0, 0, 0], [2, 700, 730], [4, 1500, 1530]], 3600.0)]), "night").size() != 1: return "no night"
	if _of(_find([_service("LARK", [[0, 0, 0], [2, 1100, 1130], [4, 2400, 2430]], 20700.0)]), "dawn").size() != 1: return "no dawn"
	if _of(_find([_service("BULLET", [[0, 0, 0], [7, 1300, 1330]], NOON, "vb8", "vb")]), "fast").size() != 1: return "no fast run"
	return true if _of(_find([_service("PLOD", [[0, 0, 0], [7, 2600, 2630]], NOON, "vb8", "vb")]), "fast").is_empty() else "a slow one called fast"

func test_rain_is_promised_only_where_the_weather_has_it():
	var rows := range(6).map(func(i): return _service("WET%d" % i, [[0, 0, 0], [2, 700, 730], [4, 1300, 1330], [6, 1900, 1930]], NOON + i * 3600.0))
	for d: Dictionary in _of(_find(rows), "rain"):
		var places := PackedVector2Array([Vector2(0, 0), Vector2(30000, 0)]); var clocks := PackedFloat64Array([d.leaves, d.arrives])
		var share: float = Finder.Weather.make(d.weather.preset, int(d.weather.seed)).forecast_run(places, clocks).rain_share
		return true if share > .3 else "rain for only %.2f of the way" % share
	return "no rain in any seed"

func test_the_list_does_not_say_the_same_thing_twice():
	var rows := []
	for i in 30: rows.append(_service("R%d" % i, [[0, 0, 0], [1, 240, 270], [2, 500, 530], [3, 760, 790], [4, 1020, 1050], [5, 1280, 1310], [6, 1540, 1570]], NOON + 1800.0 * (i % 10)))
	var found := _find(rows); var trains := {}
	for d: Dictionary in found:
		if trains.has(d.service): return d.service + " twice"
		trains[d.service] = true
	return true if _of(found, "stopping").size() <= Finder.KINDS.stopping[1] else "too many of one kind"

# --- The goal ------------------------------------------------------------------------------------

func _record(late: float, lost: Dictionary, auto: float = 0.0) -> Array:
	var r := Record.blank(); r.erase("work")
	r.merge({uid = "K9-1", service = "K9", name = "Night Mail", origin = "Here", destination = "There", finished_at = "2026-12-25 10:00:00", end = {kind = "drive", clock = 0.0, place = ""}, end_late = late}, true)
	r.time.driven = 1800.0; r.time.auto = auto; r.lost.merge(lost, true)
	for i in 3: r.calls.append({name = "ABC"[i], kind = "stop", booked_arr = 900.0 * i, booked_dep = 900.0 * i + 60.0, arr = 900.0 * i + (late if i == 2 else 0.0), dep = 900.0 * i + 60.0 if i < 2 else -1.0,
		by = "driven", left_by = "driven", result = "served", offset = 0.0, final = .2, peak = .5, emergency = false, early = 0.0})
	r.assessment = Rules.assess(r)
	return [r, r]

func _goal_drive() -> Dictionary:
	return {id = "K9-0-2-stopping", kind = "stopping", title = "Two stops", service = "K9", clock = 0.0, first = 0, last = 2, to = "C", edge = false, promise = {},
		goals = [{kind = "arrive", call = 2, by = 1920.0}, {kind = "stops"}, {kind = "signals"}]}

func test_a_goal_is_met_missed_or_forgiven_by_whose_the_delay_is():
	var said := []
	for run: Array in [[60.0, {}, 0.0], [700.0, {railway = 680.0, driver = 20.0}, 0.0], [700.0, {driver = 700.0}, 0.0], [0.0, {}, 900.0]]:
		var r := _record(run[0], run[1], run[2])
		said.append(Goals.judge(_goal_drive(), "k", r[0], r[1], {}))
	if not said[0].done or said[0].rank != 3: return "to time: " + str(said[0])
	if not said[1].done or not "not yours" in said[1].goals[0].note: return "the railway's delay: " + str(said[1])
	if said[2].done or said[2].goals[0].met or said[2].rank != 1: return "the driver's own: " + str(said[2])
	# In time, but a stop was run through, or the limit was.
	var skipped := _record(0.0, {}); skipped[0].calls[1].result = "missed"
	if Goals.judge(_goal_drive(), "k", skipped[0], skipped[1], {}).goals.any(func(g): return g.met and g.text != "No signal passed at danger"): return "a stop left out was forgiven"
	var fast := _record(0.0, {}); fast[0].speed.over_s = 200.0; fast[0].speed.worst = 8.0
	if Goals.judge(_goal_drive(), "k", fast[0], fast[1], {}).goals[0].met: return "speeding was forgiven"
	return true if not said[3].counted and not said[3].done and said[3].rank == 0 else "driven by the AI: " + str(said[3])

func test_a_goal_on_the_way_is_judged_by_the_loss_up_to_it():
	var d := _goal_drive(); d.goals = [{kind = "clear", call = 1, name = "B", by = 800.0}]
	var r := _record(0.0, {driver = 500.0}) # lost afterwards
	if not Goals.judge(d, "k", r[0], r[1], {"1": 10.0}).done: return "blamed for what came later"
	return true if not Goals.judge(d, "k", r[0], r[1], {"1": 90.0}).done else "its own loss forgiven"

# --- A drive in a journey --------------------------------------------------------------------------

## K1 of the coast traffic, calls 1 to 3 of its five.
func _k1_drive(d: Drive) -> Dictionary:
	var tt = d.t.timetable
	return {id = "K1-1-3-stopping", kind = "stopping", title = "Two stops", words = "Go.", service = "K1", train = "Passenger", stock = "icf", cars = 10, from = tt.stops[1].name, to = tt.stops[3].name, edge = false,
		first = 1, last = 3, state = "T000000", state_clock = 0.0, clock = d.w.clock_seconds(), leaves = tt.planned_departure(1), arrives = tt.planned_arrival(3), minutes = 20, km = 10.0, stops = 2, weather = {}, promise = {}, disruption = {},
		goals = [{kind = "arrive", call = 3, by = tt.planned_arrival(3) + 300.0}, {kind = "stops"}, {kind = "signals"}]}

func test_a_drive_ends_at_its_last_call_with_its_own_report():
	var d := Drive.new(5)
	d.recording = false; d.ai()
	while d.t.timetable.index < 1 or not d.t.timetable.at_stop: d.step()
	d.hand()
	Engine.get_main_loop().set_meta(Drives.KEY, _k1_drive(d))
	var helper := Book.new()
	var game = helper._open(d, FOLDER); var book = game.journey_tools.book
	var said = _driven(d, helper, game, book)
	helper._close(game)
	if said is String: return said
	var tree: SceneTree = Engine.get_main_loop()
	var again := str(tree.get_meta(Drives.AGAIN, "")); if tree.has_meta(Drives.AGAIN): tree.remove_meta(Drives.AGAIN)
	return true if again == "K1-1-3-stopping" and not tree.has_meta("launch_service") else "Restart starts " + again

func _driven(d: Drive, helper, game, book):
	if book.drive == null or Engine.get_main_loop().has_meta(Drives.KEY): return "the book did not take the drive"
	helper._drive(d, book, 60)
	# What is asked, before it begins.
	game.hud.show_modal("pause"); book._process(.02)
	if game.hud.modal != book.MODAL or not book.page.visible: return "no briefing"
	book.action("report:resume")
	# Half way, saved and loaded.
	helper._drive(d, book, 3000, func(): return d.t.timetable.actual_departures[2] >= 0.0)
	var saved: Dictionary = bytes_to_var(var_to_bytes(book.to_save()))
	if book.drive.marks.size() != 1: return "marks: " + str(book.drive.marks)
	book.restore(saved)
	if book.drive == null or book.drive.marks.size() != 1: return "the drive was lost in a save"
	helper._drive(d, book, 3000, func(): return book.drive.ended)
	if d.t.timetable.index != 3 or not d.t.timetable.at_stop: return "ended at call %d" % d.t.timetable.index
	var report: Dictionary = book.latest.report
	if report.calls.size() != 3 or report.end.kind != "drive" or not report.drive.done: return "report: %s" % str(report.drive)
	if Rules.driven_stops(report).size() != 2: return "%d stops" % Rules.driven_stops(report).size()
	if book.latest.id.is_empty(): return "not in the logbook"
	book._process(.02)
	if game.hud.modal != book.MODAL: return "the report did not open"
	if not book.page.actions.get_children().any(func(b): return b.get_meta("action") == "drive:again"): return "no way to try again"
	var results := Drives.results(book.logbook.entries().rows)
	var kept: Dictionary = results.values()[0]
	if results.size() != 1 or not kept.done or kept.tries != 1: return "results: " + str(results)
	# Carried on: the train goes to its own end, and the journey's report is one more, not two.
	helper._drive(d, book, 3000, func(): return not book.records.has("K1"))
	if book.logbook.entries().rows.size() != 2 or book.latest.report.has("drive"): return "afterwards: %d reports" % book.logbook.entries().rows.size()
	if Logbook.totals(book.logbook.entries().rows).journeys != 1: return "counted twice"
	Engine.get_main_loop().set_meta("launch_service", "K1")
	return true

func test_a_start_that_is_not_there_is_refused_not_guessed():
	if Drives.valid({}) or Drives.valid(null) or Drives.valid({id = "x"}): return "taken for a drive"
	var d := _k1_drive(Drive.new(5)); d.state = "T999999"
	var day := preload("res://persistence/operating_days.gd").definition("round_the_clock")
	return true if not Drives.prepare(d, day).ok else "started"

func test_the_next_drive_is_one_not_done_yet():
	var list := ["a", "b", "c"].map(func(id): return {id = id, clock = 1.0})
	if Drives.after(list, "a").id != "b" or Drives.after(list, "c").id != "a": return "not the next"
	return true if Drives.after(list, "a", {"b@1": {done = true}}).id == "c" else "one already done"

# --- The list that ships -------------------------------------------------------------------------------

func test_the_day_ships_a_list_that_fits_it():
	var day := preload("res://persistence/operating_days.gd").definition("round_the_clock")
	var read := Drives.decode(FileAccess.get_file_as_string(Drives.shipped_path(day)), Day.stamp(day))
	if not read.ok: return "the day's drives.json is of another day or missing: tools/prove_drives.gd --find --prove --install"
	if not read.proved or read.drives.size() < 30: return "%d drives, proved %s" % [read.drives.size(), read.proved]
	var kinds := {}; var stock := {}; var hours := {}; var lines := {}; var ids := {}
	for d: Dictionary in read.drives:
		kinds[d.kind] = true; stock[d.stock] = true; hours[int(fposmod(d.clock, 86400.0) / 14400.0)] = true; lines[d.line] = true; ids[d.id] = true
		if d.arrives - d.leaves < Finder.SHORTEST or d.arrives - d.leaves > Finder.LONGEST: return "%s is %.0f s" % [d.id, d.arrives - d.leaves]
	if ids.size() != read.drives.size(): return "an id twice"
	# Four in five of the kinds of train the day has (10 on the whole-map day, 14 on the one before it).
	var has := {}
	for service: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-round-the-clock.json")).services: has[service.stock] = true
	return true if kinds.size() >= 9 and stock.size() >= ceili(has.size() * .8) and hours.size() == 6 and lines.size() >= 4 else "kinds %d, stock %d, hours %d, lines %d" % [kinds.size(), stock.size(), hours.size(), lines.size()]

func test_a_rake_that_only_a_spare_drive_has_gets_a_place():
	var one := func(id: String, kind: String, stock: String, pick: int, disruption := {}): return [{id = id, kind = kind, stock = stock, pick = pick, disruption = disruption}, {}]
	var kept := [one.call("a", "climb", "icf", 1), one.call("b", "climb", "icf", 4), one.call("c", "climb", "demu", 7), one.call("d", "rain", "icf", 9), one.call("e", "trouble", "icf", 8, {kind = "cattle"})]
	preload("res://tools/prove_drives.gd").every_rake(kept, [one.call("f", "climb", "icf", 20), one.call("g", "climb", "ab2", 21), one.call("h", "night", "vb8", 22), one.call("i", "trouble", "tejas", 23, {kind = "tree"})])
	var ids := kept.map(func(k): return k[0].id)
	return true if ids == ["a", "g", "c", "d", "e"] else "%s" % [ids]

func test_a_list_of_another_day_is_not_used():
	var text := Drives.encode([], "one", true)
	return true if Drives.decode(text, "one").ok and not Drives.decode(text, "another").ok and not Drives.decode("{", "one").ok else "used"

func test_the_page_shows_the_list_by_kind_and_starts_what_is_chosen():
	var page = preload("res://game/drive_page.gd").new()
	Engine.get_main_loop().root.add_child(page)
	var said = _page(page)
	page.free()
	return said

func _page(page):
	var a := _k1_drive(Drive.new(5)); var b := a.duplicate(true); b.id = "K1-1-3-night"; b.kind = "night"; b.title = "At night"
	page.show_list([a, b], {Drives.key(a): {tries = 2, done = true, rank = 3, headline = "Done", own_loss = 0.0, when = "2026-12-25 10:00:00", id = "x"}})
	if page.rows.get_child_count() != 2 or page.kinds() != ["", "stopping", "night"]: return "rows %d, kinds %s" % [page.rows.get_child_count(), page.kinds()]
	page.navigate(Vector2i.LEFT)
	if page.kind != "night" or page.rows.get_child_count() != 1: return "left goes to " + page.kind
	if page.navigate(Vector2i.DOWN): return "took the way down from Home"
	b.state = "T999999"
	page.rows.get_child(0).pressed.emit()
	if not page.busy(): return "nothing began"
	page.back() # given up: the list again, nothing staged
	while page.busy(): OS.delay_msec(5); page._process(.01)
	return true if page.starting.is_empty() and not page._busy.visible and not Engine.get_main_loop().has_meta(Drives.KEY) else "still starting"
