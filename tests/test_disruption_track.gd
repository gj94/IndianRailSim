extends RefCounted
## Points and track that fail (docs/disruptions/points.md): disruptions/kinds/points_stuck.gd,
## track_occupied.gd, rail_fracture.gd, and what the dispatcher is told of the roads that are
## lost (disruptions/roads.gd).
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Roads := preload("res://disruptions/roads.gd")
const Registry := preload("res://disruptions/registry.gd")

func _start(w: RailWorld, kind: String, place: Dictionary, minutes: float = 30.0) -> RailWorld:
	var made := Disruptions.choose(w, {mode = "one", kind = kind, place = place, minutes = minutes, seed = 1})
	assert(made.ok, made.reason)
	return w

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 5): w.step(.2)

func _texts(w: RailWorld, reader: String) -> String:
	return "\n".join(w.disruptions.feed.rows.filter(func(r): return reader in r.to).map(func(r): return r.text))

func _points(w: RailWorld, node: String) -> Dictionary: return Registry.kind("points_stuck").place_at(w, node)

# --- what stuck points take away ----------------------------------------------------------

func test_stuck_points_cut_off_the_road_they_do_not_lie_for():
	var w := Trial.single_line()
	var gone := Roads.lost(w, {PA_b = false})
	if gone != {into = {"PA_P2|-1": true}, out = {"PA_P2|1": true}}: return "lost: %s" % gone
	if not Roads.every_way_stays(w, {PA_b = false}): return "one road is left for each way, but the place is refused"
	if Roads.every_way_stays(w, {PA_b = false}, ["PA_P1"]): return "no way is left through PA, and it is taken for a place"
	var told := Roads.told(w, {PA_b = false})
	return true if told == "Trains from EA cannot get to platform 2; platform 1 can still be reached. No way out to EA from platform 2." else told

func test_no_plan_sends_a_train_onto_a_road_stuck_points_cut_off():
	var w := _start(Trial.single_line(), "points_stuck", {points = "PA_b", station = "PA", where = "at PA"})
	var y: Train = w.trains.Y; var x: Train = w.trains.X
	var st: Dictionary = preload("res://sim/line_frames.gd").by_code(w, "PA")
	var planner = w.dispatcher()._planner
	if planner._receiving_roads(w, y, st, "PA_EA_M2", -1, ["PA_P1", "PA_P2"]).size() != 2: return "too early"
	w.step(.2)
	if planner._receiving_roads(w, y, st, "PA_EA_M2", -1, ["PA_P1", "PA_P2"]) != ["PA_P1"]: return "a plan counts on platform 2 for a train from EA"
	# In from the other side, and no way out again.
	if not w.disruptions.cut_off(w.trains.V, "PA_P2", 1): return "V may be sent onto platform 2, which it could not leave towards NA"
	return not w.disruptions.cut_off(w.trains.V, "PA_P1", 1) and not w.disruptions.cut_off(x, "PA_P1", 1)

func test_points_shut_for_work_let_no_road_over_them():
	var w := _start(Trial.small_line(), "points_stuck", _points(Trial.small_line(), "MRT_LE"))
	w.disruptions.runs[0].block("MRT_LE", "test")
	w.step(.2); w.step(1.0)
	for option in w.route_options("MRT-HE"):
		if w.route_reason("MRT-HE", option.destination).is_empty(): return "a road over the points could be set to " + option.destination
	return w.route_reason("MRT-HW", w.route_options("MRT-HW")[0].destination).is_empty()

# --- the pointsman ------------------------------------------------------------------------

## Runs until a request of this sort is open: its row, or {}.
func _asked(w: RailWorld, what: String, seconds: int) -> Dictionary:
	for i in seconds:
		_run(w, 1)
		for r in w.disruptions.authority.open():
			if r.what == what: return r
	return {}

func test_points_are_wound_over_by_hand_when_a_train_cannot_go_on():
	var w := _start(Trial.single_line(), "points_stuck", {points = "PA_b", station = "PA", where = "at PA"}, 60)
	var lay: bool = w.graph.switches.PA_b.reversed
	var asked := _asked(w, "wind", 1500)
	if asked.is_empty(): return "nobody asked for the points"
	if w.disruptions.runs[0].stage != "worked by hand" or w.disruptions.runs[0].lasted() < 240.0: return "asked before the pointsman was there"
	w.disruptions.authority.answer(asked.number, false)
	_run(w, 170)
	if w.graph.switches.PA_b.reversed != lay: return "wound over against the player's word"
	asked = _asked(w, "wind", 300)
	if asked.is_empty(): return "not asked again"
	w.disruptions.authority.answer(asked.number, true)
	_run(w, 60)
	if w.graph.switches.PA_b.reversed != lay: return "wound over at once"
	_run(w, 200)
	if w.graph.switches.PA_b.reversed == lay: return "not wound over"
	var t: Train = w.trains[asked.train]; var at := t.odometer
	_run(w, 120)
	return true if t.odometer > at + 50.0 else "%s still stands: %s" % [t.id, w.dispatcher().states[t.id].reason]

## Eraniel, 18:12 on the day: a train waiting at the home signal stands within the points'
## clearance, and they could not be wound over for ten minutes, for the very train that needed it.
func test_a_train_waiting_before_the_points_does_not_keep_them_from_being_wound():
	var w := Trial.single_line()
	var y: Train = w.trains.Y
	w.place_train(y, "PA_EA_M0", 61.0, -1)
	y.timetable.index = 1; y.timetable.at_stop = false
	w.graph.switches.PA_b.clearance = 80.0
	var free: bool = Registry.kind("points_stuck")._free(w, "PA_b")
	if w.throw_switch("PA_b").ok: return "Y does not stand near the points: the test shows nothing"
	w.place_train(y, "PA_EA_M0", 40.0, -1)
	return free and not Registry.kind("points_stuck")._free(w, "PA_b")

func test_points_are_not_wound_for_a_train_that_would_wait_for_the_line_anyway():
	var w := Trial.single_line()
	var kind = Registry.kind("points_stuck")
	var option: Dictionary = w.route_options("PA-S1")[0]
	w.place_train(w.trains.Y, "PA_EA_M2", 500.0, 1)
	if not kind._way_clear(w, option): return "a train running on ahead the same way is no hindrance"
	w.place_train(w.trains.Y, "PA_EA_M2", 500.0, -1)
	return not kind._way_clear(w, option)

func test_the_desk_can_have_the_points_wound_over_unasked():
	var w := _start(Trial.small_line(), "points_stuck", _points(Trial.small_line(), "MRT_LE"), 60)
	var kind = Registry.kind("points_stuck")
	_run(w, 5)
	var run = w.disruptions.runs[0]; var lay: bool = w.graph.switches.MRT_LE.reversed
	if kind.order(run).ok: return "wound over by nobody"
	run.data.man = 0.0
	_run(w, 2)
	if not kind.order(run).ok or kind.order(run).ok: return "not wound over, or twice at once"
	_run(w, 170)
	if w.graph.switches.MRT_LE.reversed == lay: return "they lie as before"
	return true if w.graph.edges.values().any(func(e): return absf(e.speed_limit - 15.0 / 3.6) < .01) or kind.near(w, "MRT_LE").is_empty() else "trains run over them at full speed"

func test_a_changed_platform_is_told_to_driver_and_passengers():
	var w := _start(Trial.single_line(), "points_stuck", {points = "PA_b", station = "PA", where = "at PA"}, 45)
	_run(w, 1500)
	return true if _texts(w, "driver").contains("At PA you are taken to platform") and _texts(w, "passengers").contains("comes in on platform") else _texts(w, "passengers")

## Given another platform in the very step in which it leaves the stop before: told once to driver and passengers. Nobody is told when
## the platform stays.
func test_a_platform_changed_at_departure_is_told_once():
	const Platforms := preload("res://disruptions/platforms.gd")
	for changes in [true, false]:
		var w := Trial.small_line()
		Disruptions.choose(w, {mode = "one", seed = 1})
		w.disruptions.start("points_stuck", {place = _points(w, "MRT_LE"), after = 100000.0})
		var run = w.disruptions.runs[0]
		var t: Train = null; var code := ""; var was := false; var other := ""
		for second in 1800:
			_run(w, 1)
			if t == null:
				for x: Train in w.active_trains():
					if x.timetable != null and x.timetable.at_stop and x.timetable.index == 1:
						t = x; code = str(x.timetable.stop_ahead().block).get_slice("_P", 0); was = true; break
				if t == null: continue
			if was and not t.timetable.at_stop:
				was = false
				if changes:
					var call: Dictionary = t.timetable.stop_ahead(); var roads: Array = preload("res://sim/line_frames.gd").by_code(w, code).platform_tracks
					other = roads.filter(func(r): return Roads.name_of(w, r) != Roads.name_of(w, call.block))[0]
			if not other.is_empty(): t.timetable.stop_ahead().block = other # (the dispatcher has its own mind here)
			Platforms.watch(run, code, func(_t, _r, _d): return true, "a test")
			if not was and second % 60 == 59: break
		if t == null or was: return "no train stood before a station"
		for to in ["driver", "passengers"]:
			var told: int = w.disruptions.feed.rows.filter(func(r): return to in r.to and r.train == t.id and "a test" in r.text).size()
			if told != (0 if other.is_empty() else 1): return "%s: told %d times%s" % [to, told, "" if not other.is_empty() else " though nothing changed"]
	return true

func test_stuck_points_on_a_small_line():
	return Trial.passes(Trial.small_line, {mode = "one", kind = "points_stuck", seed = 2, after = 200, minutes = 25}, {minutes = 60, save_at = 12, finish = true})

func test_stuck_points_on_a_single_line_with_crossings():
	for after in [10, 900]:
		# (Once: that a run repeats, through a save too, the small line shows.)
		var result := Trial.run(Trial.single_line(), {mode = "one", kind = "points_stuck", seed = after, after = after, minutes = 30}, {minutes = 125, finish = true})
		if not result.ok: return "after %d s: %s" % [after, result.text]
	return true

# --- a road that shows occupied -------------------------------------------------------------

func test_a_road_that_shows_occupied_is_used_when_there_is_no_other():
	# X stands at PA's platform 1 for good, and Y is off towards it. (The road fails before one is set
	# for Y at PA: one that is set or used shows its failure only afterwards.)
	var w := Trial.single_line()
	w.dispatcher().operator_holds.X = true
	w.trains.V.lifecycle = "stored"; w.trains.V.path = []
	var y: Train = w.trains.Y
	for i in 900:
		_run(w, 1)
		if y.speed > 1.0: break
	if y.speed <= 1.0 or not w.route_holder("PA_P2").is_empty(): return "Y never left EA, or has its road at PA already"
	_start(w, "track_occupied", {edge = "PA_P2", station = "PA", where = "at PA"}, 60)
	for i in 900:
		_run(w, 1)
		if y.path.any(func(p): return p.edge == "PA_P2"): break
	if w.disruptions.runs[0].stage.is_empty(): return "the road never failed"
	if not y.path.any(func(p): return p.edge == "PA_P2"): return "Y was given leave and still stands: %s" % w.dispatcher().states.Y.reason
	return true if y.max_speed < 5.0 and w.events.is_empty() else "it came in at full speed"

func test_a_road_that_shows_occupied_on_a_small_line():
	return Trial.passes(Trial.small_line, {mode = "one", kind = "track_occupied", seed = 1, after = 200, minutes = 20}, {minutes = 60, save_at = 12, finish = true})

func test_a_road_that_shows_occupied_on_a_single_line_with_crossings():
	for after in [10, 900]:
		var result := Trial.run(Trial.single_line(), {mode = "one", kind = "track_occupied", seed = after, after = after, minutes = 30}, {minutes = 125, finish = true})
		if not result.ok: return "after %d s: %s" % [after, result.text]
	return true

# --- a cracked rail ----------------------------------------------------------------------------

func test_a_cracked_rail_holds_one_way_and_lets_trains_through_in_batches():
	var w := Trial.small_line()
	var place: Dictionary = Registry.kind("rail_fracture").place_at(w, "W_E2")
	if place.get("held_at", "") != "CPM": return "place: %s" % place
	_start(w, "rail_fracture", place, 60)
	var run = w.disruptions.runs[0]
	_run(w, 1)
	run.data.false_alarm = false
	var stages := []
	var other_way := false
	for i in 5400:
		_run(w, 1)
		if stages.is_empty() or stages[-1] != run.stage: stages.append(run.stage)
		var on: bool = w.occupancy().has("W_E2")
		if on and run.stage == "nothing passes": return "a train runs over the cracked rail"
		if on and run.stage == "new rail" and run.data.next > 0.0: return "a train runs over the track while a rail is changed"
		if on and w.trains[w.occupancy().W_E2].speed > 30.0 / 3.6 + .5: return "a train runs over it at %.0f km/h" % (w.trains[w.occupancy().W_E2].speed * 3.6)
		if w.occupancy().has("W_W2"): other_way = true
		if run.phase == "over": break
	if stages != ["nothing passes", "trains pass slowly", "new rail", "last trains slowly"]: return "it went %s" % [stages]
	if not other_way: return "the other line did not go on working"
	_run(w, 2)
	return true if w.graph.edges.W_E2.speed_limit > 25.0 else "the limit was left behind"

func test_a_cracked_rail_on_a_small_line():
	return Trial.passes(Trial.small_line, {mode = "one", kind = "rail_fracture", seed = 1, after = 100}, {minutes = 100, save_at = 20, finish = true})

func test_a_cracked_rail_is_never_where_waiting_trains_shut_a_single_line():
	var w := Trial.single_line()
	for edge: String in w.graph.edges:
		if not Registry.kind("rail_fracture").place_at(w, edge).is_empty(): return "chosen on " + edge
	return Registry.kind("rail_fracture").pick(w, {rng = RandomNumberGenerator.new(), train = "", control = null}) == {}
