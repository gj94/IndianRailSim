extends RefCounted
## People, animals and level crossings (docs/disruptions/lineside.md): the alarm chain, animals on the
## line, a gate that will not close, a passenger taken ill. Each on the base's small line and
## single line, and what each promises: no train meets an animal or an unguarded road.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Lineside := preload("res://disruptions/lineside.gd")
const Places := preload("res://disruptions/places.gd")

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 10): w.step(.1)

## Animals and a road over both tracks in the middle of the small line's western section.
static func _cattle(w: RailWorld, edge: String, s: float = 200.0) -> Dictionary: return Registry.kind("animals_on_line").place(w, edge, s, "cattle", 600.0, 3)
static func _road(w: RailWorld, edge: String, s: float = 200.0) -> Dictionary:
	var tracks := Lineside.tracks_beside(w, edge, s)
	return {crossing = "lc:test", number = 7, edge = edge, edges = tracks.keys(), tracks = tracks, where = Places.words(w, edge)}

func _open_line(w: RailWorld) -> Array:
	var edges := w.graph.edges.keys().filter(func(e): return Places.station(w, e).is_empty() and w.graph.edges[e].length > 300.0)
	edges.sort()
	return edges

func test_a_place_takes_in_every_track_beside_it_and_the_way_to_it():
	var w := Trial.small_line()
	var tracks := Lineside.tracks_beside(w, "W_E2", 200.0)
	if tracks.size() != 2: return "tracks beside: " + str(tracks)
	var near := Lineside.leading(w, tracks)
	if not near.has("W_E2|1") or near.has("W_E2|-1"): return "ways in: " + str(near.keys())
	var t: Train = w.trains.T1
	_run(w, 200)
	for x: Train in w.active_trains():
		var metres := Lineside.metres_to(w, x, tracks, near)
		if metres < INF and metres > 300.0:
			_run(w, 5)
			var after := Lineside.metres_to(w, x, tracks, near)
			return true if absf(metres - after) < 200.0 and after <= metres else "%s: %f then %f" % [x.id, metres, after]
	return "no train on its way to it: %s" % t.path[0].edge

## Asked every second of a run: is an animal on the line near a train, or a train on a road that is not stopped?
static func promises(w: RailWorld, report: Dictionary) -> void:
	if w.disruptions == null: return
	for run in w.disruptions.active_runs():
		for id: String in run.data.get("trains", {}):
			var t: Train = w.trains[id]
			var metres: float = run.data.trains[id].at - t.odometer
			if run.data.get("on", false) and metres < 85.0 and metres > -t.length: report.unsafe.append("%s: animals %d m before %s" % [w.clock_text(), metres, id])
			if run.state.kind == "crossing_fails" and metres < -1.0 and run.data.trains[id].state in ["", "coming", "waiting"]: report.unsafe.append("%s: %s over the road before it was stopped" % [w.clock_text(), id])
			if run.state.kind == "crossing_fails" and run.data.trains[id].state == "going" and absf(metres) < 15.0 and t.speed * 3.6 > 9.5: report.unsafe.append("%s: %s over the road at %d km/h" % [w.clock_text(), id, roundi(t.speed * 3.6)])

## A sweep: `kind` on a made-up line at each of `places` (the kind's own choice when empty) and from each of
## `moments`; true, or the first that went wrong.
static func sweep(build: Callable, kind: String, places: Array, moments: Array, minutes: int, how: Dictionary = {}):
	for at in (places if not places.is_empty() else [{}]):
		for after in moments:
			var w: RailWorld = build.call()
			var place: Dictionary = at.duplicate()
			if place.has("road"): place = _road(w, place.road, place.get("s", 200.0))
			elif place.has("cattle"): place = _cattle(w, place.cattle, place.get("s", 200.0))
			var options := {mode = "one", kind = kind, after = after, seed = after}
			if not place.is_empty(): options.place = place
			var report := Trial.run(w, options, {minutes = minutes, finish = true, watch = promises}.merged(how, true))
			if how.get("tell", false): print("%s %s after %s: %s, late %.1f, notices %d, over %s" % [kind, at, after, report.ok, report.late, report.notices.size(), report.over.map(func(o): return roundi((o.ended - o.began) / 60.0))])
			if not report.ok: return "%s %s after %d s: %s" % [kind, at, after, report.text]
	return true

func _moving() -> RailWorld:
	var w := Trial.small_line(); _run(w, 240); return w

func test_no_animal_and_no_open_road_is_ever_in_front_of_a_train():
	for kind in ["crossing_fails", "animals_on_line"]:
		var at := {road = "W_E1"} if kind == "crossing_fails" else {cattle = "W_E1"}
		var result = sweep(Trial.small_line, kind, [at], [60], 65)
		if not result is bool: return result
		at = {road = "KA_PA_M1", s = 2000.0} if kind == "crossing_fails" else {cattle = "KA_PA_M1", s = 2000.0}
		result = sweep(Trial.single_line, kind, [at], [10], 110)
		if not result is bool: return result
	return true

func test_the_chain_and_the_ill_passenger_on_the_single_line():
	for kind in ["chain_pulled", "passenger_ill"]:
		var result = sweep(Trial.single_line, kind, [], [10, 900], 110)
		if not result is bool: return result
	return true

## The worst place on the single line: across the points of a station where two trains are to cross.
func test_a_chain_pulled_across_the_points_of_a_crossing_station_does_not_lock_the_line():
	return sweep(Trial.single_line, "chain_pulled", [{train = "X", pull_on = "PA_EA_M0"}, {train = "I", pull_on = "KA_P1"}], [5], 110)

func test_saved_and_loaded_in_the_middle_of_each():
	for row in [["crossing_fails", {road = "W_E1"}, 14], ["animals_on_line", {cattle = "W_E1"}, 9], ["chain_pulled", {}, 4], ["passenger_ill", {}, 6]]:
		var w := _moving()
		var place: Dictionary = row[1]
		if place.has("road"): place = _road(w, place.road)
		elif place.has("cattle"): place = _cattle(w, place.cattle)
		var options := {mode = "one", kind = row[0], seed = 3, after = 5, minutes = 12 if row[0] != "passenger_ill" else 5}
		if not place.is_empty(): options.place = place
		var result = Trial.passes(_moving, options, {minutes = 45, save_at = row[2], patience = 12, watch = promises})
		if not result is bool: return "%s: %s" % [row[0], result]
	return true

func _run_of(w: RailWorld): return w.disruptions.runs[0]

## Drive a train by hand towards the place: `at` metres before it, hands off, until it is `past` it.
func _by_hand(w: RailWorld, kind: String, place: Dictionary, speed: float) -> Train:
	Disruptions.choose(w, {mode = "one", kind = kind, place = place, minutes = 60, seed = 1})
	var t: Train
	for i in 1500:
		_run(w, 1)
		for id in _run_of(w).data.get("trains", {}):
			var row: Dictionary = _run_of(w).data.trains[id]
			if row.at - w.trains[id].odometer > 1800.0 and w.trains[id].speed > speed: t = w.trains[id]
		if t != null: break
	if t != null: t.automatic = false
	return t

func test_a_driver_at_the_controls_is_told_and_never_touched_and_the_animals_leave_before_him():
	var w := Trial.small_line()
	var t := _by_hand(w, "animals_on_line", _cattle(w, "W_E2"), 15.0)
	if t == null: return "nobody came"
	var run = _run_of(w); var seen := false; var report := {unsafe = []}; var ordered := false
	var row: Dictionary = run.data.trains[t.id]
	for i in 400:
		# Full power, whatever is asked: he does not slow down at all.
		t.controller = 1.0 if t.speed < 25.0 else 0.0
		_run(w, 1)
		seen = seen or run.data.on and row.at - t.odometer > 0.0 and row.at - t.odometer < 1200.0
		ordered = ordered or not Lineside.orders(w, t.id).is_empty()
		promises(w, report)
		if row.state == "past": break
	if not seen: return "there was nothing on the line before him"
	if not report.unsafe.is_empty(): return report.unsafe[0]
	if run.states("train_speed", t.id) or run.states("standing", t.id) or t.emergency: return "the train was held for him"
	if not ordered: return "no order for the cab"
	var told: Array = w.disruptions.feed.since(0, "driver", t.id).map(func(r): return r.text)
	return true if told.any(func(x): return x.contains("on the line")) and told.any(func(x): return x.contains("was asked for")) else str(told)

func test_animals_move_off_at_the_whistle():
	var gone := []
	for whistle in [false, true]:
		var w := Trial.small_line()
		var t := _by_hand(w, "animals_on_line", _cattle(w, "W_E2"), 15.0)
		var run = _run_of(w); var row: Dictionary = run.data.trains[t.id]
		row.shy = true
		for i in 300:
			var top := 6.0 if row.at - t.odometer < 1300.0 else 18.0
			t.controller = -1.0 if t.speed > top else .5
			if whistle and row.at - t.odometer < 1000.0: Lineside.whistled(w, t.id)
			_run(w, 1)
			if run.data.came and not run.data.on and row.has("seen"): break
		gone.append(row.at - t.odometer)
	return true if gone[1] > gone[0] + 100.0 else "metres left when they went: " + str(gone)

func test_a_driver_who_stops_short_is_waved_over_the_road():
	var w := Trial.small_line()
	var t := _by_hand(w, "crossing_fails", _road(w, "W_E2"), 15.0)
	if t == null: return "nobody came"
	var row: Dictionary = _run_of(w).data.trains[t.id]
	for i in 900:
		var metres: float = row.at - t.odometer
		var top: float = sqrt(maxf(0.0, metres - 60.0)) if row.state in ["coming", "waiting"] else 2.0
		t.controller = -1.0 if t.speed > top or metres < 65.0 and row.state != "going" else .5
		_run(w, 1)
		if row.state == "past": break
	var told: Array = w.disruptions.feed.since(0, "driver", t.id).map(func(r): return r.text)
	return true if row.state == "past" and told.any(func(x): return x.contains("Green")) and told[-1].begins_with("Clear of the road") else "%s %s" % [row, told]

func test_the_caution_is_kept_when_the_desk_says_so_and_still_ends():
	var w := Trial.small_line()
	Disruptions.choose(w, {mode = "one", kind = "animals_on_line", place = _cattle(w, "W_E1"), minutes = 8, seed = 1})
	var refused := 0
	for i in 5400:
		_run(w, 1)
		for r in w.disruptions.authority.open():
			if r.what == "clear": w.disruptions.authority.answer(r.number, false); refused += 1
		if w.disruptions.runs.is_empty(): break
	return true if refused > 0 and w.disruptions.runs.is_empty() else "refused %d times, still going: %s" % [refused, w.disruptions.runs.size()]

## What must never be said (the owner: nobody and nothing hurt), and that every notice is a plain sentence.
func test_the_words_are_calm():
	const NEVER := ["hurt", "injur", "dead", "death", "kill", "blood", "died", "struck", "accident", "victim"]
	for row in [["crossing_fails", {road = "W_E1"}], ["animals_on_line", {cattle = "W_E1"}], ["chain_pulled", {}], ["passenger_ill", {}]]:
		var w := _moving()
		var place: Dictionary = row[1]
		if place.has("road"): place = _road(w, place.road)
		elif place.has("cattle"): place = _cattle(w, place.cattle)
		var options := {mode = "one", kind = row[0], seed = 2, after = 5}
		if not place.is_empty(): options.place = place
		var report := Trial.run(w, options, {minutes = 25})
		if report.notices.is_empty(): return row[0] + " says nothing"
		for notice in report.notices:
			for word in NEVER:
				if notice.text.to_lower().contains(word): return notice.text
			if not notice.text.right(1) in [".", "?"] or notice.text.contains("%") or notice.text.contains("{"): return "not a sentence: " + notice.text
	return true

## An express that makes no call for a long time: it was drawn to be pulled "on leaving" and nothing ever happened.
func test_a_train_that_makes_no_call_for_long_has_its_chain_pulled_all_the_same():
	var w := Trial.small_line(); _run(w, 150)
	var t: Train = w.active_trains().filter(func(x): return x.speed > 10.0)[0]
	t.max_speed = 6.0 # so slow that its next call is far off
	Disruptions.choose(w, {mode = "one", kind = "chain_pulled", place = {train = t.id, moment = "leaving", wait = 15.0}, seed = 1})
	var call: int = t.timetable.index
	for i in 700:
		_run(w, 1)
		if t.emergency: break
	return true if t.emergency and t.timetable.index == call else "never pulled: %.0f m/s, call %d of %d" % [t.speed, t.timetable.index, call]
