extends RefCounted
## Goods locomotives in the timetable: a WAG-9 before passenger coaches, and an engine alone on its
## way between two yards, with nobody aboard (docs/light-engines.md).
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_station_only_an_engine_alone_calls_at_stays_quiet", "test_an_engine_alone_runs_from_yard_to_yard_with_nobody_aboard", "test_no_passenger_is_ill_or_pulls_the_alarm_on_an_engine_alone"]
const Stock := preload("res://sim/stock/ported_stock.gd")
const Pack := preload("res://sim/service_pack.gd")
const Board := preload("res://game/station_board.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
static var _plan := {}

## Kayamkulam to Kollam and back by night: a WAG-9 alone, a WAG-12B alone, and a WAG-9 with coaches.
static func _pack(only: Array = []) -> Dictionary:
	if _plan.is_empty():
		_plan = JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-round-the-clock.json"))
		_plan.services = [
			_row("E1", "wag9", "00:40", 100, [["Kayamkulam Junction", "KYJ_P3", 1, 0], ["Kollam Junction", "QLN_P1", 1, 35]]),
			_row("E2", "wag12", "00:40", 120, [["Kollam Junction", "QLN_P2", -1, 0], ["Kayamkulam Junction", "KYJ_P5", -1, 35]]),
			_row("W1", "icf_wag9", "00:50", 100, [["Kayamkulam Junction", "KYJ_P3", 1, 0], ["Karunagappalli", "KPY_P1", 1, 14, 2], ["Kollam Junction", "QLN_P3", 1, 45]])]
		_plan.world_start = "00:19"
	var pack: Dictionary = _plan.duplicate()
	if not only.is_empty(): pack.services = _plan.services.filter(func(row): return row.id in only)
	return pack

static func _row(id: String, stock: String, departure: String, speed: int, calls: Array) -> Dictionary:
	var stops := []
	for call in calls:
		stops.append({name = call[0], block = call[1], direction = call[2], minutes_from_origin = call[3], dwell_minutes = call[4] if call.size() > 4 else 0})
	return {id = id, name = "Light engine" if Stock.light_engine(stock) else "Passenger", day = 1, departure = departure, stock = stock,
		rake = Stock.profiles(stock)[0], priority = 30, speed_limit_kmh = speed, scheduled_entry = true, stops = stops,
		journey = {origin = calls[0][0], destination = calls[-1][0], category = "local", representative = true}}

static func _world(only: Array = []) -> Dictionary:
	Kerala.todays_railway(false)
	var made := Pack.build(_pack(only))
	if made.ok:
		for t: Train in made.world.trains.values(): t.automatic = true
		made.world.dispatcher().manual_service = ""
		made.world.dispatcher().enabled = true
	return made

func test_a_goods_engine_alone_is_told_from_a_train():
	for choice: String in Stock.CHOICES:
		var alone: bool = Stock.formation(choice).all(func(car): return car.model in Stock.LOCOMOTIVES)
		if Stock.light_engine(choice) != alone: return choice + ": an engine alone or not?"
		if Stock.light_engine("ported:" + choice) != alone: return choice + ": the same by its full name"
	return true

func test_the_goods_engines_have_their_own_length_weight_and_speed():
	for row in [["wag9", 20.562, 123000.0, 100.0], ["wag12", 38.6, 180000.0, 120.0]]:
		var t := Train.new("A", 100.0)
		Stock.configure(t, row[0])
		if absf(t.length - row[1]) > .5: return "%s is %.2f m long" % [row[0], t.length]
		if not is_equal_approx(t.mass, row[2]): return "%s weighs %.0f kg" % [row[0], t.mass]
		if absf(t.max_speed * 3.6 - row[3]) > .01 or absf(Stock.top_speed_kmh(row[0]) - row[3]) > .01: return "%s: %.1f km/h" % [row[0], t.max_speed * 3.6]
		if not t.can_change_ends: return row[0] + " has a cab at each end"
	# In front of coaches it has its own length, not the WAP-7's.
	for base in ["icf", "lhb"]:
		var more := Stock.length_of(base + "_wag9") - Stock.length_of(base)
		if is_zero_approx(more) or absf(more) > .5: return "%s: %.3f m longer than with the WAP-7" % [base, more]
	return true

func test_the_driver_can_stand_up_in_a_goods_engine():
	preload("res://game/cab/floors.gd").add()   # (the game does it when it builds a train, ported_train_view.gd)
	var floors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/cab/floors.gd").FILE))
	for model in ["wag9", "wag12b_a", "wag12b_b"]:
		var nav = preload("res://game/gangway_connection.gd").navigation(model, [], floors[model].closed)
		if nav.nearest(Vector2(-.76, -7.78), false, 2.5, 40).is_empty(): return model + ": nowhere to stand"
		if not floors[model].open.gangway_ends.is_empty(): return model + ": a way through to the coaches"
	return true

func test_they_are_drawn_with_a_cab_at_each_end():
	for choice in ["icf_wag9", "wag9", "wag12"]:
		var w: RailWorld = preload("res://sim/layouts/ported_fleet.gd").build(choice)
		var t: Train = w.trains.T1
		var holder := Node3D.new()
		Engine.get_main_loop().root.add_child(holder)
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(t, w.graph, holder, null)
		view.update()
		var why := ""
		if view.gangways == null or view.gangways.get("bridges") == null: why = "the gangways were not made"
		if view.cars.size() != Stock.formation(choice).size(): why = "%d vehicles" % view.cars.size()
		if view.passenger_coaches().is_empty() != Stock.light_engine(choice): why = "coaches with seats: %s" % [view.passenger_coaches()]
		var raised := 0
		for contacts in view.panto_contacts: raised += contacts.size()
		if raised != 1: why = "%d pantographs up" % raised
		if Stock.light_engine(choice):
			var before: Transform3D = view.cab_transform()
			if not t.reverse(w.graph): why = "cannot change ends"
			view.update()
			var after: Transform3D = view.cab_transform()
			if before.origin.distance_to(after.origin) < 10.0 or before.basis.z.dot(after.basis.z) > -.9: why = "the driver did not change cabs: %.1f m" % before.origin.distance_to(after.origin)
		holder.free()
		if not why.is_empty(): return "%s: %s" % [choice, why]
	return true

func test_the_browser_finds_them():
	var library = preload("res://game/journey_library.gd").new()
	for row in [["wag9", "goods", true], ["wag12", "goods", true], ["icf_wag9", "goods", true], ["icf_wag9", "icf", true], ["lhb_wag9", "lhb", true],
		["icf_wag9", "diesel", false], ["wag9", "icf", false], ["icf", "goods", false], ["icf_wdm3a", "goods", false]]:
		if library.in_group(row[1], row[0]) != row[2]: return "%s in the group %s" % [row[0], row[1]]
	if library.STOCK_KEYS.size() != library.STOCK_LABELS.size(): return "a group without a name"
	for row in [["wag12", "wag-12b"], ["wag12", "light engine"], ["wag9", "wag9"], ["icf_wag9", "wag-9 icf"]]:
		if not library.accepts({id = "E1", name = "", stock = row[0]}, "standard", row[1]): return "%s is not found by '%s'" % row
	return true

func test_an_engine_alone_runs_from_yard_to_yard_with_nobody_aboard():
	var made := _world()
	if not made.ok: return made.reason
	var w: RailWorld = made.world
	var seen := {}
	var at_doors := 0
	var restored := false
	while w.clock_seconds() < 1.6 * 3600.0:
		w.step(1.0)
		for id in ["E1", "E2"]:
			var t: Train = w.trains[id]
			if not t.passengers.is_empty(): return "%s %s: passengers aboard" % [w.clock_text(), id]
			if t.lifecycle != "scheduled": seen[id + str(t.depot.get("phase", "running"))] = true
		if w.trains.W1.passengers.get("phase", "") == "exchange": at_doors += 1
		if int(w.time) % 300 == 0:
			for code in ["KYJ", "QLN"]:
				for kind in ["departures", "arrivals"]:
					for row in Board.rows(w, code, kind, w.clock_seconds()):
						if str(row.id).begins_with("E"): return "%s: %s is on the board of %s" % [w.clock_text(), row.id, code]
		if not restored and w.clock_seconds() > .9 * 3600.0:
			restored = true
			var back := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(w))))
			if not back.ok: return "not loaded again: " + str(back.get("reason", ""))
			w = back.world
	for id in ["E1", "E2"]:
		var t: Train = w.trains[id]
		if not seen.has(id + "positioning"): return id + " did not come out of a yard"
		var tt = t.completed_timetable
		if tt == null: return "%s has not arrived: %s" % [id, t.status]
		if tt.actual_arrivals[-1] - tt.planned_arrival(1) > 300.0: return "%s came %.0f s late" % [id, tt.actual_arrivals[-1] - tt.planned_arrival(1)]
		if t.depot.get("phase", "") != "stabled": return "%s was not put away: %s, %s" % [id, t.depot.get("phase", "-"), t.status]
	if at_doors == 0: return "the train with coaches took nobody"
	return true

func test_a_station_only_an_engine_alone_calls_at_stays_quiet():
	Kerala.todays_railway(false)
	var pack := _pack(["W1"])
	pack.services = pack.services + [_row("E3", "wag9", "02:00", 100, [["Shoranur Junction", "SRR_P5", 1, 0], ["Thrissur", "TCR_P1", 1, 45]])]
	var made := Pack.build(pack)
	if not made.ok: return made.reason
	var w: RailWorld = made.world
	var calls := preload("res://game/station_calls.gd")
	calls.know(w)
	if not calls.quiet(w.graph, Board.station(w, "TCR")): return "Thrissur waits for an engine alone"
	if calls.quiet(w.graph, Board.station(w, "QLN")): return "Kollam has a train with passengers"
	return true

func test_no_passenger_is_ill_or_pulls_the_alarm_on_an_engine_alone():
	var made := _world()
	if not made.ok: return made.reason
	var w: RailWorld = made.world
	while w.clock_seconds() < 3540.0: w.step(1.0)
	var rng := RandomNumberGenerator.new()
	var drawn := {}
	for kind in ["chain_pulled", "passenger_ill"]:
		var trouble = load("res://disruptions/kinds/%s.gd" % kind).new()
		for i in 40:
			rng.seed = i
			for name in ["", "E1", "E2"]:
				var found: Dictionary = trouble.pick(w, {rng = rng, train = name})
				if str(found.get("train", "")).begins_with("E"): return "%s on %s" % [kind, found.train]
				if not found.is_empty(): drawn[kind] = true
	if not drawn.has("chain_pulled"): return "no alarm chain on the train with coaches either: nothing was tried"
	return true
