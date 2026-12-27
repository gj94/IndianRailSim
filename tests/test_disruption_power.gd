extends RefCounted
## The overhead line without power (docs/disruptions/power.md): a trip, lightning, damaged
## wires. Electric trains and diesels mixed.
const Trial := preload("res://tests/disruption_trial.gd")
const Overhead := preload("res://disruptions/overhead.gd")
const Places := preload("res://disruptions/places.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const WeatherState := preload("res://game/weather_state.gd")

## Every second train a diesel.
static func _small() -> RailWorld:
	var w := Trial.small_line()
	for id in ["T1", "T4"]: Stock.configure(w.trains[id], "lhb_wdp4d", "express")
	return w

static func _single() -> RailWorld:
	var w := Trial.single_line()
	# (The family's name alone: a made-up line has no platforms for passengers.)
	for id in ["V", "Y"]: w.trains[id].stock_kind = "demu"
	return w

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 10): w.step(.1)

## A trip over everything around `edge`, now.
func _trip(w: RailWorld, edge: String, minutes: float) -> void:
	var made := Disruptions.choose(w, {mode = "one", kind = "power_trip", place = Overhead.feed(w, edge).merged({edge = edge}), minutes = minutes, seed = 3})
	assert(made.ok, made.reason)

func test_a_demu_is_a_diesel():
	var t := Train.new("X", 100.0)
	var wrong := []
	for kind: String in Stock.CHOICES:
		t.stock_kind = "ported:" + kind
		var diesel: bool = kind in ["demu", "antyodaya", "ddeck", "lhb_vista"] or kind.contains("_wd")
		if Places.electric(t) == diesel: wrong.append(kind)
	return true if wrong.is_empty() else "taken for the wrong sort: " + ", ".join(wrong)

func test_the_line_is_divided_by_rule_and_every_track_has_one_feed():
	var w := Trial.single_line()
	var seen := {}
	for edge: String in w.graph.edges:
		var feed := Overhead.feed(w, edge)
		if edge not in feed.edges: return edge + " is not in its own length"
		for other: String in feed.edges:
			if seen.get(other, feed.where) != feed.where: return "%s is fed twice: %s and %s" % [other, seen[other], feed.where]
			seen[other] = feed.where
	# Stations are 7.2 km apart: a post at every second one, just beyond its home signal.
	if seen.WA_KA_M1 != "between WA and PA" or seen.PA_EA_M1 != "between PA and NA": return "divided at the wrong places: " + str(seen)
	return seen.PA_P1 == seen.WA_KA_M1 and seen.PA_EA_M0 == seen.PA_P1

func test_an_electric_train_does_not_start_on_a_dead_line_and_a_diesel_does():
	var w := _small(); _trip(w, "W_E1", 9)
	_run(w, 400)
	var electric := ["T2", "T3", "T5", "T6"].filter(func(id): return w.disruptions.dead.has(w.trains[id].path[0].edge))
	if electric.is_empty(): return "no electric train there"
	for id in electric:
		if w.trains[id].odometer > .01: return id + " started without power"
		if w.trains[id].timetable.at_stop and not w.signals[w.next_signal(w.trains[id]).id].route.is_empty(): return "a road is kept for %s, which cannot go" % id
		if not str(w.dispatcher().states[id].reason).contains("the power is off"): return "the desk is not told why %s stands: %s" % [id, w.dispatcher().states[id].reason]
		if Overhead.line_kv(w, w.trains[id]) != 0.0 or not Overhead.lowered(w, w.trains[id]): return "the voltmeter of %s shows power" % id
	if w.trains.T1.odometer < 100.0: return "the diesel did not go"
	if Overhead.line_kv(w, w.trains.T1) >= 0.0: return "a diesel has a line voltmeter"
	return true if w.events.is_empty() else str(w.events)

## The power goes just as the road out of the station has been set for an electric train.
func test_a_road_set_for_a_train_that_cannot_go_is_given_back():
	var w := _small()
	for i in 6000:
		w.step(.05)
		for id in ["T2", "T3", "T5", "T6"]:
			var t: Train = w.trains[id]
			var sid: String = w.next_signal(t).get("id", "")
			if not t.timetable.at_stop or t.speed > 0.0 or sid.is_empty() or w.signals[sid].route.is_empty(): continue
			_trip(w, t.path[0].edge, 6)
			_run(w, 8)
			if not w.signals[sid].route.is_empty(): return "the road from %s stays set for %s" % [sid, id]
			if not w.disruptions.shut.is_empty(): return "track stays shut: " + str(w.disruptions.shut)
			_run(w, 1500)
			return true if t.odometer > 1000.0 and w.events.is_empty() else "%s did not go afterwards: %s" % [id, t.status]
	return "no road was ever set for a train at a stand"

func test_trains_start_again_one_after_the_other():
	var w := _small(); _trip(w, "W_E1", 3)
	_run(w, 178)
	var stood: int = w.disruptions.runs[0].data.stood.size()
	if stood < 2: return "only %d stood" % stood
	var braked := {}
	for t: Train in w.active_trains():
		if t.emergency: braked[t.id] = true
	if braked.size() < 2: return "only %d held by their brakes" % braked.size()
	var starts := []
	for i in 240:
		_run(w, 1)
		var let_go: Array = braked.keys().filter(func(id): return not w.trains[id].emergency)
		if let_go.size() > 1: return "at once: " + str(let_go)
		for id in let_go: starts.append(w.time); braked.erase(id)
	if not braked.is_empty(): return "never let go: " + str(braked.keys())
	for i in range(1, starts.size()):
		if starts[i] - starts[i - 1] < Overhead.GAP - 1.5: return "too close together: " + str(starts)
	return w.disruptions.runs.is_empty()

func test_a_train_that_rolls_gets_to_live_wire_by_itself():
	var w := _small(); _run(w, 330)
	var t: Train = w.active_trains().filter(func(x): return Places.electric(x) and x.speed > 15.0)[0]
	var plan := Overhead.outlook(w, t, {t.path[0].edge: true})
	if plan.how != "through": return "it would not get out: " + str(plan)
	var made := Disruptions.choose(w, {mode = "one", kind = "power_trip", place = {edge = t.path[0].edge, edges = [t.path[0].edge], where = "here"}, minutes = 8})
	_run(w, 2)
	var speed := t.speed
	_run(w, 20)
	if t.speed >= speed: return "it did not lose speed without power"
	_run(w, 200)
	return true if made.ok and t.max_power > 0.0 and w.disruptions.feed.since(0, "driver", t.id).any(func(r): return r.text.contains("live again")) else "no word to the driver, or no power after it"

func test_the_way_a_train_rolls_is_the_way_the_railway_rolls_it():
	var t := Train.new("X", 100.0); t.speed = 15.0
	var far := Overhead.reach(t); var gone := 0.0
	for i in 200000:
		t.update_speed(.05); gone += t.speed * .05
		if t.speed <= 0.0: break
	return true if absf(gone - far) < far * .01 else "said %.0f m, rolled %.0f m" % [far, gone]

## A train that is too slow to get out is stopped where it is in nobody's way: in the last station
## it reaches, before the signal, with no road kept beyond it.
func test_a_train_that_cannot_get_out_stops_in_a_station():
	var w := _single()
	var t: Train = w.trains.I
	t.timetable.stops[1].block = "PA_P1"; t.timetable.stops[1].s = w.graph.edges.PA_P1.length - 100.0
	while t.path[0].edge != "WA_KA_M1": _run(w, 1)
	var dead := {}
	for edge in w.graph.edges: dead[edge] = true
	for speed in [13.0, 10.0]:
		t.speed = speed
		var plan := Overhead.outlook(w, t, dead)
		if plan.how != ("station" if speed > 11.0 else "signal"): return "at %d m/s: %s" % [speed, plan]
	t.speed = 13.0
	Disruptions.choose(w, {mode = "one", kind = "power_trip", place = {edge = "WA_KA_M1", edges = dead.keys(), where = "everywhere"}, minutes = 40})
	_run(w, 1500)
	if t.speed > .001: return "it still runs"
	if Places.station(w, t.path[0].edge).get("code", "") != "KA" or t.path.size() > 1: return "it stands on " + str(t.path)
	return true if w.signals[w.next_signal(t).id].route.is_empty() and w.events.is_empty() else "a road is kept for it, or: " + str(w.events)

func test_damaged_wires_keep_electric_trains_out_and_let_diesels_by():
	var w := _single()
	var tracks := [Overhead.track_between(w, "KA_PA_M1")]
	if tracks[0] != ["KA_PA_M0", "KA_PA_M1", "KA_PA_M2"]: return "the length between two stations: " + str(tracks[0])
	Disruptions.choose(w, {mode = "one", kind = "wires_damaged", minutes = 40, seed = 2, place = {edge = "KA_PA_M1", tracks = tracks, edges = tracks[0], down = false, caught = 0, where = Overhead.ends_in_words(w, tracks[0])}})
	var diesels := {}
	for i in 2300:
		_run(w, 1)
		for t: Train in w.active_trains():
			if t.id == "O" or not t.path[0].edge.begins_with("KA_PA"): continue # O was on the line already
			if Places.electric(t): return "%s, electric, was let in after %d s" % [t.id, i]
			diesels[t.id] = true
	if diesels.is_empty(): return "no diesel went by"
	return w.disruptions.feed.rows.any(func(r): return r.text.contains("between KA and PA") and "desk" in r.to)

func test_lightning_comes_with_the_weather():
	var kind = Registry.kind("storm_trips"); var w := _small()
	var was := [WeatherState.choice, WeatherState.field]
	WeatherState.field = null; WeatherState.choice = "clear"
	var dry: float = kind.weight(w)
	WeatherState.choice = "stormy"
	var wet: float = kind.weight(w)
	var Field := preload("res://game/weather_field.gd")
	WeatherState.field = Field.make("break", 1)
	# (A field without storms anywhere near this little line: its middle is far out at sea.)
	for node in w.graph.nodes.values(): node.pos += Vector3(-3.0e6, 0, 0)
	var far: float = kind.weight(w)
	WeatherState.choice = was[0]; WeatherState.field = was[1]
	return true if dry == 0.0 and wet > 0.0 and far == 0.0 else "clear %s, stormy %s, no storm here %s" % [dry, wet, far]

func test_passengers_hear_every_few_minutes():
	var w := _small(); _trip(w, "W_E1", 14)
	_run(w, 30)
	var stands: Array = w.disruptions.runs[0].data.stood.keys()
	_run(w, 13 * 60)
	var kept := Overhead.kept_out(w.disruptions.runs[0])
	if stands.is_empty() or kept.is_empty(): return "nobody stands (%s) or waits outside (%s)" % [stands, kept]
	for id: String in stands + kept:
		var heard: Array = w.disruptions.feed.since(0, "passengers", id).filter(func(r): return r.train == id)
		if heard.size() < 2 or heard.size() > 5: return "%s heard %d times in 13 minutes" % [id, heard.size()]
	return true

## The native mirror is thrown away when a limit changes; the distances to stops kept in its form
## could then not be read by whoever asked in the same second (an authority at a held signal).
func test_a_slow_order_and_a_held_signal_in_the_same_second():
	var w := _small(); _run(w, 300)
	var t: Train = w.active_trains().filter(func(x): return not x.timetable.at_stop)[0]
	var stop: Dictionary = t.timetable.stop_ahead()
	var before: float = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, stop, [])
	Disruptions.choose(w, {mode = "one", kind = "signal_held", place = {signal_id = "MRT-HE", where = "x"}})
	w.disruptions.edge_speed = {W_E1 = 8.0}
	w.disruptions._limit_edges(w)
	return true if w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, stop, []) == before else "another distance"

func test_a_trip_on_the_double_line():
	return Trial.passes(_small, {mode = "one", kind = "power_trip", seed = 4, after = 200, minutes = 7}, {minutes = 60, save_at = 6, finish = true})

func test_damaged_wires_on_the_double_line():
	return Trial.passes(_small, {mode = "one", kind = "wires_damaged", seed = 5, train = "T2", after = 240, minutes = 25, place = _damaged(_small(), "W_E1", true, true)}, {minutes = 75, save_at = 12, finish = true})

static func _damaged(w: RailWorld, edge: String, both: bool, down: bool) -> Dictionary:
	var tracks := [Overhead.track_between(w, edge)]
	if both: tracks.append(Overhead.track_beside(w, edge))
	var edges := []
	for track in tracks: edges.append_array(track)
	return {edge = edge, tracks = tracks, edges = edges, down = down, caught = 1, where = Overhead.ends_in_words(w, tracks[0])}

func test_each_kind_on_the_single_line_from_three_moments():
	for after in [10, 400, 900]:
		var w := _single()
		for options in [{kind = "power_trip", minutes = 8, place = Overhead.feed(w, "KA_PA_M1").merged({edge = "KA_PA_M1"})},
				{kind = "storm_trips", minutes = 25, place = Overhead.feed(w, "PA_EA_M1").merged({edge = "PA_EA_M1"})},
				{kind = "wires_damaged", minutes = 30, place = _damaged(w, "KA_PA_M1", false, after == 400)}]:
			var result := Trial.run(_single(), options.merged({mode = "one", after = after, seed = after}), {minutes = 110, finish = true})
			if not result.ok: return "%s after %d: %s" % [options.kind, after, result.text]
	return true

func test_the_native_core_and_the_script_agree_without_power():
	RailWorld.verify_native = true
	var before := RailWorld.native_mismatches
	var w := _small(); _run(w, 200)
	Disruptions.choose(w, {mode = "one", kind = "wires_damaged", minutes = 12, seed = 3, place = _damaged(w, "W_E1", true, false)})
	_run(w, 900)
	RailWorld.verify_native = false
	return true if RailWorld.native_mismatches == before else "%d answers differ" % (RailWorld.native_mismatches - before)
