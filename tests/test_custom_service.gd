extends RefCounted
## Custom services (docs/custom-service.md): the quick check against the railway itself, the
## start table, the start, the kept list, and the page with pad and keys. Trips to the end:
## tools/check_custom_service.gd.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_start_leaves_and_is_saved"]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Check := preload("res://game/custom/check.gd")
const Roads := preload("res://game/custom/road_model.gd")
const StartRoads := preload("res://game/custom/start_roads.gd")
const Start := preload("res://game/custom/start.gd")
const Services := preload("res://game/custom/services.gd")
const Consists := preload("res://game/custom/consists.gd")
const Rules := preload("res://game/custom/rules.gd")
const Page := preload("res://game/custom/page.gd")
const Days := preload("res://persistence/operating_days.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Reversal := preload("res://sim/reversal.gd")

func _model() -> Dictionary:
	Kerala.todays_railway(false)
	return Roads.model()

func _day() -> Dictionary: return StartRoads.of_day(Days.definition(Days.DAYS[0].id))

## A day with no trains in it.
func _empty() -> Dictionary: return {ok = true, reason = "", held = {}, ids = {}, clocks = range(0, 86400, 300).map(func(s): return float(s))}

func _plan(rake: String, stops: Array, road: String = "") -> Dictionary:
	return {id = "MY001", name = "Test", rake = rake, type = "mail", priority = 0, road = road,
		stops = stops.map(func(s): return {code = s[0], arr = s[1] if s.size() > 1 else -1, stand = s[2] if s.size() > 2 else 2})}

func test_the_checks_are_the_timetable_tools_own() -> Variant:
	for name in ["routing", "running"]:
		var here := FileAccess.get_file_as_string("res://game/custom/%s.gd" % name); var there := FileAccess.get_file_as_string("res://tools/tt_builder/check/%s.gd" % name)
		var bare := func(text: String): return "\n".join(Array(text.replace("\r", "").split("\n")).filter(func(line): return not line.contains("preload(")))
		if bare.call(here) != bare.call(there): return "game/custom/%s.gd differs from tools/tt_builder/check/%s.gd: carry the change over" % [name, name]
	return true

func test_prepared_roads_are_the_railways() -> Variant:
	var m := _model()
	var w := Kerala.lay_out(true)
	var fresh := Roads.from_world(w)
	if var_to_bytes(m) != var_to_bytes(fresh): return "the kept road model is not this railway's: run tools/prepare_railway.gd"
	var other: Dictionary = preload("res://tools/tt_builder/check/network.gd").from_world(w)
	for id: String in other.edges: other.edges[id] = other.edges[id].slice(0, 4) # without the single line's section
	for part in ["order", "links", "edges"]:
		if var_to_bytes(other[part]) != var_to_bytes(fresh[part]): return "%s differ from the timetable tool's" % part
	return true

func test_what_passes_the_railway_accepts() -> Variant:
	var m := _model(); var day := _empty(); var w := Kerala.lay_out(true)
	var ends: Array = m.order.filter(func(c): return Check.terminal(m, c)); var any: Array = m.order.filter(func(c): return Check.callable(m, c))
	var rng := RandomNumberGenerator.new(); rng.seed = 733
	var passed := 0
	var tries := maxi(80, int(OS.get_environment("CUSTOM_SERVICES_TRIED"))) # more for a thorough look
	for i in tries:
		var stops := [[ends[rng.randi() % ends.size()], rng.randi_range(5, 1400)]]
		for k in rng.randi_range(0, 2): stops.append([any[rng.randi() % any.size()]])
		stops.append([ends[rng.randi() % ends.size()]])
		var plan := _plan(Consists.LIST[i % Consists.LIST.size()].id, stops)
		var r := Check.look(m, plan, day)
		if r.route.state != "good" or not r.ok: continue
		passed += 1
		var t := Consists.train(Consists.find(plan.rake), "MY001")
		t.path = [{edge = r.stops[0].road, dir = r.stops[0].direction}]; w.trains[t.id] = t
		var said := w.set_timetable(t.id, Check.timetable(r)); w.trains.erase(t.id)
		if not said.ok: return "%s passed the check, the railway says: %s" % [stops, said.reason]
	print("custom services: %d of %d passed the check, the railway takes them all" % [passed, tries])
	return true if passed >= 20 else "only %d of %d passed" % [passed, tries]

func test_refused_with_the_right_words() -> Variant:
	var m := _model(); var day := _empty()
	for case in [
		["lhb", [["VELI", 600], ["TVC"]], "", "route", "halt"],
		["lhb", [["ERS", 600], ["VELI"]], "", "route", "halt"],
		["lhb", [["ERS", 600]], "", "route", "ends"],
		["lhb", [["ERS", 600], ["ERS"], ["TVC"]], "", "route", "twice"],
		["lhb", [["ERS", 600], ["TVC"]], "ERS_P3", "fits", "too short"],
		["vb16", [["CLT", 600], ["DG"]], "", "route", "without turning round"],
		["lhb", [["ERS", 1], ["TVC"]], "", "start", "between"]]:
		var r := Check.look(m, _plan(case[0], case[1], case[2]), day)
		if r.ok or not str(r[case[3]].text).contains(case[4]): return "%s: %s" % [case, r[case[3]]]
	# The offer mends it.
	var plan := _plan("vb16", [["CLT", 600], ["DG"]]); var r := Check.look(m, plan, day)
	if r.route.offers.is_empty(): return "no station to turn at was offered"
	plan.stops.insert(int(r.route.offers[0].set.at), {code = r.route.offers[0].set.insert, arr = -1, stand = 1})
	r = Check.look(m, plan, day)
	if not r.ok or not r.stops[1].reverse: return "the offered turn does not help: %s" % r.route
	return true if r.stops[1].stand == int(Reversal.default_minutes(Consists.train(Consists.find("vb16")))) else "no time to turn round"

func test_times_that_cannot_be_kept_come_later() -> Variant:
	var m := _model(); var day := _empty()
	var free := Check.look(m, _plan("lhb", [["ERS", 600], ["ALLP", -1, 4], ["KYJ", -1, 3], ["TVC"]]), day)
	var least: Array = free.stops.map(func(s): return s.arr)
	# The first leg ten minutes too tight, the second with twenty to spare, the third as asked.
	var r := Check.look(m, _plan("lhb", [["ERS", 600], ["ALLP", least[1] - 10, 4], ["KYJ", least[2] + 20, 3], ["TVC", least[3] + 60]]), day)
	if not r.ok or r.times.state != "changed": return str(r.times)
	if r.stops[1].arr != least[1] or r.stops[1].stand != 4: return "the tight leg: %s" % r.stops[1]
	if r.stops[2].arr != least[2] + 20 or r.stops[3].arr != least[3] + 60: return "a possible time was changed"
	return true if r.minutes == least[3] + 60 - 600 and free.minutes >= free.green else "%s %s" % [r.minutes, free]

func test_the_start_table() -> Variant:
	var m := _model(); var day := _day()
	if not day.ok: return day.reason
	var tried := 0
	for road: String in day.held:
		if not m.roads.has(road) or not m.roads[road].face or m.stations[m.roads[road].station].halt: continue
		for row: Array in day.held[road]:
			if row[0] < 7200.0 or row[0] > 72000.0 or not is_finite(row[1]): continue
			var at := ceilf(row[0] / 60.0) * 60.0
			if StartRoads.in_the_way(day, road, at).is_empty(): return "%s: %s is not in the way at %s" % [road, row, at]
			var next := StartRoads.next_free(day, road, at)
			if next > 0.0 and not StartRoads.in_the_way(day, road, next).is_empty(): return "%s is not free at %s" % [road, next]
			tried += 1; break
	return true if tried > 50 else "only %d platforms tried" % tried

## What the railway refused, the check knows from then on.
func test_a_refused_platform_is_remembered() -> Variant:
	var m := _model(); var plan := _plan("lhb", [["ERS", 620], ["TVC"]], "ERS_P2")
	var before := _day()
	if not Check.look(m, plan, before).ok: return "ERS platform 2 is not free at 10:20 in this day: choose another for this test"
	StartRoads.refuse(Days.definition(Days.DAYS[0].id), "ERS_P2", 620 * 60.0, "X1")
	var r := Check.look(m, plan, _day()); var untouched := Check.look(m, plan, before)
	StartRoads._kept = before
	if not untouched.ok: return "the table being read was changed"
	return true if not r.ok and r.start.text.contains("X1") and not r.start.offers.is_empty() else str(r.start)

func test_a_start_leaves_and_is_saved() -> Variant:
	_model(); _own_file()
	var made := Start.prepare({plan = _plan("lhb", [["ERS", 620], ["ALLP"], ["TVC"]]), passenger_start = true}, Days.DAYS[0].id)
	if not made.ok: return made.reason
	var w: RailWorld = made.world; var t: Train = w.trains.MY001
	if t.speed > 0.0 or t.lifecycle != "active" or made.service != "MY001" or not made.passenger_start: return "not standing ready: %s" % t.status
	if t.dispatch_priority != 55: return "priority %s" % t.dispatch_priority
	var data := Snapshot.capture(w, {}); var again := Snapshot.restore(bytes_to_var(var_to_bytes(data)))
	if not again.ok or var_to_bytes(Snapshot.capture(again.world, {})) != var_to_bytes(data): return "saved and loaded it is another railway: %s" % again.reason
	w.dispatcher().enabled = true
	while w.clock_seconds() < 620 * 60 + 90 and float(t.timetable.actual_departures[0]) < 0.0: w.step(.2)
	if float(t.timetable.actual_departures[0]) < 620 * 60: return "did not leave on time: %s" % t.status
	return true if Services.last_played("MY001").get("rake") == "lhb" else "not kept for Restart"

func test_a_day_train_keeps_its_number() -> Variant:
	_model(); _own_file()
	var day := _day(); var plan := _plan("lhb", [["ERS", 620], ["TVC"]]); plan.id = day.ids.keys()[0]
	var made := Start.prepare({plan = plan}, Days.DAYS[0].id)
	return true if not made.ok and made.reason.contains("of its own") else str(made.reason)

func _own_file() -> void:
	Services.file = "user://test_custom_services.json"
	for end in ["", ".damaged", ".new"]:
		if FileAccess.file_exists(Services.file + end): DirAccess.remove_absolute(Services.file + end)

func test_kept_services() -> Variant:
	_own_file()
	var plan := _plan("vb8", [["ERS", 620], ["TVC", 800, 3]]); plan.name = "  Evening [b]\n"
	if not Services.keep(plan).is_empty(): return "not kept"
	var all := Services.load_all()
	if all.services.size() != 1 or all.services[0].stops[1].arr != 800 or all.services[0].name != "Evening  b": return "came back as %s" % [all.services]
	if Services.fresh(all, {MY002 = true}).id != "MY003": return "number %s" % Services.fresh(all, {MY002 = true}).id
	Services.started(plan); Services.remove("MY001")
	if not Services.load_all().services.is_empty() or Services.last_played("MY001").is_empty(): return "Restart lost its service"
	for bad in ["{", "[]", "{\"format\":\"train-game-custom-services\",\"version\":9}"]:
		var out := FileAccess.open(Services.file, FileAccess.WRITE); out.store_string(bad); out.close()
		all = Services.load_all()
		if all.note.is_empty() or not all.services.is_empty() or not FileAccess.file_exists(Services.file + ".damaged"): return "a damaged file: %s" % bad
	for entry in [null, 3, {}, {id = "a b", stops = []}, {id = "MY1", stops = [3]}, {id = "MY1", stops = [{code = "ERS", arr = "x"}]}]:
		if not Services.sound(entry).is_empty(): return "taken as sound: %s" % [entry]
	return true

## A train too wide for the railway as it is (sim/fouling.gd) is not offered, nor run from a list kept from another day.
func test_a_wide_train_is_offered_only_with_its_line() -> Variant:
	var Stock := preload("res://sim/stock/ported_stock.gd")
	var kept: bool = Kerala.chennai_line; var said := ""
	for on: bool in [false, true]:
		Kerala.chennai_line = on
		var wide := Consists.offered().filter(func(row): return Stock.half_width(row.stock) > preload("res://sim/track_fouling.gd").HALF)
		if wide.is_empty() == on: said = "with the line %s: %d wide trains" % ["on" if on else "off", wide.size()]
		if Consists.find("emu_chn").is_empty() == on: said = "find() with the line %s" % ["on" if on else "off"]
	Kerala.chennai_line = kept
	return true if said.is_empty() else said

func test_the_list_of_trains() -> Variant:
	for row: Dictionary in Consists.LIST:
		var t := Consists.train(row)
		if t.length < 50.0 or t.max_speed > float(row.kmh) / 3.6 + .01: return "%s: %s m, %s m/s" % [row.id, t.length, t.max_speed]
		if Rules.type_of(row.type).id != row.type: return "%s: no type %s" % [row.id, row.type]
	return true

# --- the page --------------------------------------------------------------------------

func _wait(page) -> bool:
	for i in 12000:
		page._process(0.0)
		if page._worker == null and not page.checking(): return true
		OS.delay_msec(5)
	return false

func _key(code: Key, ctrl: bool = false) -> InputEventKey:
	var e := InputEventKey.new(); e.keycode = code; e.pressed = true; e.ctrl_pressed = ctrl
	if code >= KEY_0 and code <= KEY_9: e.unicode = code
	return e

func test_the_page_with_pad_and_keys() -> Variant:
	_model(); _own_file()
	var root: Window = Engine.get_main_loop().root
	var page = Page.new(); root.add_child(page)
	var fault = _drive_page(page)
	page.queue_free(); root.remove_child(page)
	return fault

func _pick(page, code: String) -> bool:
	if not page.picker.visible: return false
	page.picker.search.text = code; page.picker._fill(null)
	for i in page.picker.there.size():
		if page.picker.there[i].get("value", "") == code: page.picker._choose(i); page.picker.pad_button(JOY_BUTTON_A); return true
	return false

func _drive_page(page) -> Variant:
	var played := []
	page.play.connect(func(row, passenger): played.append([row, passenger]))
	page.open(Days.DAYS[0].id)
	if not _wait(page): return "the first check does not end"
	# A new one begins at Ernakulam at the next five minutes; the end and a stop are added with the pad.
	if page.plan.stops.size() != 1 or page.plan.stops[0].code != "ERS" or page.plan.stops[0].arr % 5 != 0 or page.plan.rake != "lhb": return "a new service: %s" % page.plan
	page._leave_at(620)
	page.pad_button(JOY_BUTTON_X)
	if not _pick(page, "TVC"): return "TVC cannot be added"
	page._focus = "stop:0:name"; page.pad_button(JOY_BUTTON_X)
	if not _pick(page, "ALLP") or page.plan.stops.map(func(s): return s.code) != ["ERS", "ALLP", "TVC"]: return "stops %s" % [page.plan.stops]
	if not _wait(page) or not page.result.ok: return "not ready: %s" % Start.fault(page.result)
	# A time: ten minutes on with the pad, then typed, then back to the earliest.
	var soonest: int = page.result.stops[1].arr
	page.edit("stop:1:arr"); page.pad_button(JOY_BUTTON_DPAD_UP); page.pad_button(JOY_BUTTON_DPAD_RIGHT); page.pad_button(JOY_BUTTON_A)
	if page.plan.stops[1].arr != soonest + 11: return "the pad made it %s, not %s" % [page.plan.stops[1].arr, soonest + 11]
	page.edit("stop:1:arr")
	for c in [KEY_1, KEY_0, KEY_2, KEY_5]: page.key(_key(c))
	if page.plan.stops[1].arr != 625 or not page.editing.is_empty(): return "typed 10:25, got %s" % page.plan.stops[1].arr
	if not _wait(page) or page.result.stops[1].arr != soonest or page.result.times.state != "changed": return "10:25 was not moved"
	page.edit("stop:1:arr"); page.pad_button(JOY_BUTTON_Y)
	if page.plan.stops[1].arr != -1: return "Y does not give the earliest"
	if not _wait(page): return "no end"
	page.edit("stop:1:stand"); page.key(_key(KEY_UP)); page.key(_key(KEY_ESCAPE))
	if page.plan.stops[1].stand != Rules.STAND and page.plan.stops[1].stand != Rules.STAND_MAJOR: return "Esc did not put the stand back"
	# Moved, removed.
	page._focus = "stop:1:name"; page.pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	if page.plan.stops[2].code != "ALLP": return "RB does not move a stop"
	page.key(_key(KEY_UP, true))
	if page.plan.stops[1].code != "ALLP": return "Ctrl+Up does not move it back"
	if not _wait(page): return "no end"
	page._focus = "stop:1:name"; page.pad_button(JOY_BUTTON_Y)
	if page.plan.stops.size() != 2: return "Y does not remove a stop"
	if not _wait(page): return "no end"
	# Kept, opened again, driven.
	page.save()
	page.start_new(); if not _wait(page) or page.plan.id == "MY001": return "New has the old number"
	page.open_mine(); page.picker.pad_button(JOY_BUTTON_A)
	if page.plan.id != "MY001" or not _wait(page): return "the kept service does not open"
	page.pad_button(JOY_BUTTON_START)
	if played.size() != 1: return "Start does not start: %s" % Start.fault(page.result)
	var row: Dictionary = played[0][0]
	if row.id != "MY001" or row.calls.size() != 2 or row.name.is_empty() or absf(row.departure - 620 * 60) > .1: return "handed on %s" % row
	# Back: first out of a list, then of the page.
	var left := [0]; page.closed.connect(func(): left[0] += 1)
	page.pick_type(); page.back()
	if left[0] != 0 or page.picker.visible: return "B does not close the list"
	page.back()
	return true if left[0] == 1 else "B does not leave the page"
