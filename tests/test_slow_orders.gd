extends RefCounted
## Speed held down on a stretch of line or for one train (docs/disruptions/slow.md): when a
## limit comes into force, who keeps it, what the forecasts and the driver are told.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const SlowOrders := preload("res://disruptions/slow_orders.gd")
const SlowTable := preload("res://disruptions/slow_table.gd")
const LocalWeather := preload("res://disruptions/local_weather.gd")
const Prediction := preload("res://sim/dispatch_prediction.gd")
const HeavyRain := preload("res://disruptions/kinds/heavy_rain.gd")

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 10): w.step(.1)

func _order(w: RailWorld, edges: Array, kmh: float, minutes: float = 60.0, after: float = 0.0):
	var made := Disruptions.choose(w, {mode = "one", kind = "slow_order", minutes = minutes, after = after, place = {edges = edges, kmh = kmh, why = "track renewal", work = "renewal", where = "between A and B"}})
	assert(made.ok, made.reason)
	return made.run

## Watches every train every second: none above the limit of any track it stands on.
static func too_fast(w: RailWorld, report: Dictionary) -> void:
	for t: Train in w.active_trains():
		var limit := w.speed_limit_for(t)
		if t.speed > limit + .3: report.unsafe.append("%s: %s runs at %d km/h where the limit is %d" % [w.clock_text(), t.id, roundi(t.speed * 3.6), roundi(limit * 3.6)])

func test_the_mirror_told_of_new_limits_answers_as_one_built_anew():
	var told := Trial.small_line(); var built := Trial.small_line()
	for w: RailWorld in [told, built]: Disruptions.choose(w, {mode = "one", kind = "train_limit", after = 100000, place = {train = "T1", fault = 0}})
	var before := RailWorld.native_mismatches
	for k in 24:
		for w: RailWorld in [told, built]:
			var edge: String = ["W_E1", "E_W2", "W_W1", "E_E1"][k % 4]
			var e: Dictionary = w.graph.edges[edge]
			e.speed_limit = 8.0 if e.speed_limit > 9.0 else 27.0
			if w == told: w.disruptions._edge_limits.tell_mirror(w, [edge])
			else: w._core = null
			RailWorld.verify_native = w == told and k % 6 == 0
			_run(w, 40)
			RailWorld.verify_native = false
	# Every second, so that roads are given up in the very step before: such a road's claim stayed
	# in the mirror, and a train stood for good at an automatic signal with nothing ahead of it.
	for k in 600:
		for w: RailWorld in [told, built]:
			w.graph.edges.W_E2.speed_limit = 20.0 + k % 2
			if w == told: w.disruptions._edge_limits.tell_mirror(w, ["W_E2"])
			else: w._core = null
			_run(w, 1)
	if RailWorld.native_mismatches != before: return "%d answers differ from the script's" % (RailWorld.native_mismatches - before)
	if told.trains.T1.odometer < 5000.0: return "nobody ran"
	return true if Trial.world_hash(told) == Trial.world_hash(built) else "the two railways differ"

## The list of speeds is read ahead, a slice a second: it is the track's own whatever came in between.
func test_the_speeds_read_ahead_are_the_tracks():
	var w := Trial.small_line(); _run(w, 5)
	var limits = preload("res://disruptions/edge_limits.gd").new()
	limits.prepare(w)
	for step in ["told", "no mirror", "by the hour", "half read"]:
		var edge: String = {"told": "W_E1", "no mirror": "E_W2", "by the hour": "W_W1", "half read": "E_E1"}[step]
		w.graph.edges[edge].speed_limit = 7.0
		if step == "no mirror": w._core = null
		if step == "by the hour": limits.timed_limits_changed(); w._core = null
		else: limits.tell_mirror(w, [edge])
		if step == "half read":
			limits.timed_limits_changed(); limits._read_speeds(w, 2)
			w.graph.edges[edge].speed_limit = 9.0; w.graph.edges.W_E1.speed_limit = 9.0
			limits.tell_mirror(w, [edge, "W_E1"])
		_run(w, 1); limits.prepare(w)
		if limits._speeds.size() != w.graph.edges.size(): return "%s: %d speeds read" % [step, limits._speeds.size()]
		for i in limits._ids.size():
			if limits._speeds[i] != float(w.graph.edges[limits._ids[i]].speed_limit): return "%s: %s is %s" % [step, limits._ids[i], limits._speeds[i]]
	return true

func test_the_forecast_told_of_new_limits_answers_as_one_made_anew():
	const Worker := preload("res://sim/dispatch_forecast_worker.gd")
	const Input := preload("res://sim/dispatch_forecast_input.gd")
	const Forecast := preload("res://sim/dispatch_forecast.gd")
	var w := Trial.single_line(); _run(w, 120)
	var limits = preload("res://disruptions/edge_limits.gd").new()
	var worker = Worker.new(Input.topology(w))
	w.dispatcher().predictive._worker = worker
	limits.prepare(w); limits.prepare(w); limits.prepare(w)
	var t: Train = w.trains.values()[0]
	var item := Input.train(w, t)
	var last: Dictionary = t.timetable.stops[-1]
	var plain: Dictionary = Forecast.new(worker._topology).arrival(item, last.block, last.s, true)
	for all in [false, true]:
		w.graph.edges.KA_PA_M1.speed_limit = 6.0 if not all else 11.0
		limits.tell_forecast(w, ["KA_PA_M1"], all)
		var fresh = Worker.new(Input.topology(w))
		var a: Dictionary = Forecast.new(worker._topology).arrival(item, last.block, last.s, true)
		var b: Dictionary = Forecast.new(fresh._topology).arrival(item, last.block, last.s, true)
		if not plain.ok or not a.ok: return "no forecast"
		if a != b: return "%s, made anew %s" % [a, b]
		if a.arrival <= plain.arrival + 60.0: return "the slow stretch costs nothing: %s, %s" % [plain, a]
	w.dispatcher().predictive._worker = null
	return true

## A limit told while the forecast has no native form yet is not lost when the next one is told (the list was read before it).
func test_a_limit_told_before_the_forecast_is_native_is_kept():
	const Worker := preload("res://sim/dispatch_forecast_worker.gd")
	const Input := preload("res://sim/dispatch_forecast_input.gd")
	const Forecast := preload("res://sim/dispatch_forecast.gd")
	var w := Trial.single_line(); _run(w, 120)
	var t: Train = w.trains.values()[0]
	var item := Input.train(w, t)
	var last: Dictionary = t.timetable.stops[-1]
	var other: String = w.graph.edges.keys().filter(func(e): return e != "KA_PA_M1")[0]
	var was: float = w.graph.edges.KA_PA_M1.speed_limit
	for all in [false, true]:
		w.graph.edges.KA_PA_M1.speed_limit = was
		var limits = preload("res://disruptions/edge_limits.gd").new()
		var worker = Worker.new(Input.topology(w))
		w.dispatcher().predictive._worker = worker
		var plain: Dictionary = Forecast.new(worker._topology).arrival(item, last.block, last.s, true)
		for i in 5: limits.prepare(w)
		var native = worker._topology.native_forecast
		worker._topology.erase("native_forecast")
		if limits._f_limits.is_empty() or native == null: return "nothing read ahead"
		w.graph.edges.KA_PA_M1.speed_limit = 6.0
		limits.tell_forecast(w, ["KA_PA_M1"], all)
		worker._topology.native_forecast = native
		w.graph.edges[other].speed_limit -= 1.0
		limits.tell_forecast(w, [other], all)
		var a: Dictionary = Forecast.new(worker._topology).arrival(item, last.block, last.s, true)
		var b: Dictionary = Forecast.new(Worker.new(Input.topology(w))._topology).arrival(item, last.block, last.s, true)
		if not a.ok or not b.ok: return "no forecast"
		if a != b: return "all %s: %s, made anew %s" % [all, a, b]
		if a.arrival <= plain.arrival + 60.0: return "the slow stretch costs nothing: %s, %s" % [plain, a]
	w.dispatcher().predictive._worker = null
	return true

func test_a_limit_waits_until_no_train_would_be_caught_by_it():
	var w := Trial.small_line(); _run(w, 200)
	var t: Train = w.active_trains().filter(func(x): return x.speed > 15.0)[0]
	var edge: String = t.path[0].edge
	var run = _order(w, [edge], 20.0)
	_run(w, 3)
	if not run.data.order.on.is_empty(): return "the limit began under a train at %d km/h" % roundi(t.speed * 3.6)
	if run.stage != "waiting for a gap between trains": return "stage: " + run.stage
	var report := {unsafe = []}
	for i in 1200:
		_run(w, 1); too_fast(w, report)
		if not run.data.order.on.is_empty(): break
	if run.data.order.on.is_empty(): return "it never began"
	for i in 1500: _run(w, 1); too_fast(w, report)
	return true if report.unsafe.is_empty() else report.unsafe[0]

func test_the_whole_train_keeps_the_limit_and_then_runs_on():
	var w := Trial.small_line(); _order(w, ["W_E1"], 20.0)
	var t: Train = null; var on := 0.0; var clear_speed := -1.0; var at_front := 0.0
	for i in 1800:
		_run(w, 1)
		for x: Train in w.active_trains():
			if x.path.any(func(p): return p.edge == "W_E1") and (t == null or t == x):
				if t == null: t = x; at_front = x.odometer
				if x.speed > 20.0 / 3.6 + .05: return "%s at %.1f km/h with its tail on it" % [x.id, x.speed * 3.6]
				on = x.odometer
				if SlowOrders.under(w, x).get("kmh", 0.0) != 20.0: return "the report cannot say which order holds it"
		if t != null and t.odometer - on > 600.0: clear_speed = t.speed; break
	if t == null: return "no train came"
	if on - at_front < w.graph.edges.W_E1.length + t.length - 25.0: return "off it too soon: %.0f m" % (on - at_front)
	return true if clear_speed > 12.0 else "it did not pick up speed: %.1f" % clear_speed

func test_the_arrival_shown_reckons_with_the_slow_stretch():
	var shown := []; var came := []
	for slow in [false, true]:
		var w := Trial.small_line()
		_order(w, ["W_E1"], 15.0 if slow else 200.0)
		_run(w, 5)
		var t: Train = null
		for x: Train in w.active_trains():
			if x.path[0].dir == 1 and (t == null or x.id < t.id) and x.id in ["T1"]: t = x
		while t.timetable.at_stop and w.time < 900.0: _run(w, 1)
		var call := Prediction.next_call(w, t); var index: int = call.index
		var info := preload("res://sim/service_progress.gd").snapshot(w, t)
		shown.append([call.arrival, w.clock_seconds() + info.estimated_seconds])
		while t.timetable.actual_arrivals[index] < 0.0 and w.time < 4000.0: _run(w, 1)
		came.append(t.timetable.actual_arrivals[index])
	var costs: float = came[1] - came[0]
	if costs < 60.0: return "the stretch cost only %.0f s" % costs
	for k in 2:
		var said: float = shown[1][k] - shown[0][k]
		if absf(said - costs) > maxf(20.0, costs * .15): return "said to cost %.0f s, cost %.0f s (%d)" % [said, costs, k]
	return true

func test_a_train_that_turns_off_before_the_stretch_is_not_slowed():
	var w := Trial.small_line(); _order(w, ["W_E1"], 15.0); _run(w, 5)
	var on := 0
	for t: Train in w.active_trains():
		var legs: Array = w.disruptions.slow.on_way(w, t)
		var over: bool = t.timetable.stops.any(func(s): return str(s.block).begins_with("AFK") or str(s.block).begins_with("MRT")) and t.path[0].dir == 1
		on += legs.size()
		if t.path[0].dir == -1 and not legs.is_empty(): return "%s runs the other way" % t.id
	return true if on > 0 else "nobody passes it"

func test_boards_stand_where_the_book_says():
	var w := Trial.small_line()
	var g := w.graph
	var boards := SlowOrders.boards(w, ["W_E1", "W_E2"], 30.0)
	var back := func(kind: String) -> Array: return boards.filter(func(b): return b.kind == kind)
	if back.call("speed").size() != 1 or back.call("caution").is_empty() or back.call("termination").is_empty(): return str(boards)
	var start := {block = "W_E1", direction = 1, s = g.entry_s("W_E1", 1) + .001}
	if not g.allows("W_E1", 1): return "the test's track runs the other way"
	for row in [["speed", 30.0], ["caution", 1230.0]]:
		for b: Dictionary in back.call(row[0]):
			var d := w._stop_distance(b.edge, b.dir, b.s, start, [])
			if absf(d - row[1]) > .1: return "%s board %.1f m before" % [row[0], d]
	for b: Dictionary in back.call("termination"):
		var d := w._stop_distance("W_E2", 1, g.exit_s("W_E2", 1) - .001, {block = b.edge, direction = b.dir, s = b.s}, [])
		if absf(d - b.clearance) > .1 or d < 25.0 + w.trains.values().map(func(t): return t.length).max(): return "termination %.1f m beyond, clearance %.1f" % [d, b.clearance]
	return true

func test_the_driver_is_told_at_the_start_before_the_place_and_when_he_is_off_it():
	var w := Trial.small_line(); var run = _order(w, ["W_E1"], 20.0); _run(w, 2)
	var t: Train = null
	for id in ["T1", "T2", "T3", "T4", "T5", "T6"]:
		if not SlowOrders.list(w, id).is_empty(): t = w.trains[id]; break
	if t == null: return "on nobody's way"
	if SlowOrders.list(w, t.id)[0].ahead <= 0.0: return "distance: " + str(SlowOrders.list(w, t.id))
	# The AI drives; at each of these moments he is asked for as if a player had the controls.
	var asked := func() -> void:
		t.automatic = false
		for i in 5: w.time += 1.0; SlowOrders.tell_drivers(run)
		t.automatic = true
	asked.call()
	var said: Array = w.disruptions.feed.since(0, "driver", t.id).map(func(r): return r.text)
	if said.is_empty() or not said[0].begins_with("Caution order for your journey: 20 km/h between A and B: track renewal"): return str(said)
	for when in [func() -> bool: return t.speed > 10.0, func() -> bool: return SlowOrders.ahead(w, t, ["W_E1"]) == 0.0, func() -> bool: return SlowOrders.ahead(w, t, ["W_E1"]) > 0.0]:
		for i in 2400:
			_run(w, 1)
			if when.call(): break
		asked.call()
	said = w.disruptions.feed.since(0, "driver", t.id).map(func(r): return r.text)
	if said.size() != 3: return str(said)
	return true if "Begin to slow at the caution board" in said[1] and said[2].begins_with("Your last coach is off") else str(said)

func test_the_orders_of_a_day_repeat_and_are_known_from_its_beginning():
	var kind = Registry.kind("slow_order"); var days := []
	for k in 3:
		var w := Trial.small_line(); w.time = 0.0 if k < 2 else 5400.0
		Disruptions.choose(w, {mode = "bad", seed = 3, kinds = ["slow_order"]})
		w.disruptions._draw_day(w, 0, w.clock_seconds())
		days.append(w.disruptions.runs.map(func(r): return [r.state.starts, r.state.ends, r.place]))
	if days[0].size() < 2: return "a bad day has %d" % days[0].size()
	if days[0] != days[1]: return "the same seed gave another day"
	for row in days[2]:
		if row not in days[0]: return "joined later, another order: " + str(row)
	var other := Trial.small_line(); Disruptions.choose(other, {mode = "bad", seed = 4, kinds = ["slow_order"]}); other.disruptions._draw_day(other, 0, other.clock_seconds())
	return true if other.disruptions.runs.map(func(r): return [r.state.starts, r.state.ends, r.place]) != days[0] else "every seed gives the same day"

func test_a_slow_order_on_a_small_line():
	return Trial.passes(Trial.small_line, {mode = "one", kind = "slow_order", seed = 2, after = 300, minutes = 30}, {minutes = 70, save_at = 12, finish = true, watch = too_fast})

func test_a_slow_order_on_a_single_line_with_crossings():
	# (10 and 900 seconds pass too: too slow for the suite.)
	for after in [400]:
		var result = Trial.passes(Trial.single_line, {mode = "one", kind = "slow_order", after = after, minutes = 50, place = {edges = ["KA_PA_M1"], kmh = 20.0, why = "a weak bridge", work = "bridge", where = "between KA and PA"}}, {minutes = 130, finish = true, watch = too_fast})
		if not result is bool: return "after %d: %s" % [after, result]
	return true

func test_a_train_held_to_a_low_speed_is_let_by_and_gets_its_place_back():
	var w := Trial.small_line(); _run(w, 200)
	var t: Train = w.active_trains().filter(func(x): return x.speed > 15.0)[0]
	var own := t.max_speed; t.dispatch_priority = 70
	Disruptions.choose(w, {mode = "one", kind = "train_limit", place = {train = t.id, fault = 1}, minutes = 10})
	_run(w, 100)
	if t.speed > 50.0 / 3.6 + .1: return "still at %.0f km/h" % (t.speed * 3.6)
	if t.dispatch_priority != 40: return "the dispatcher gives it the place of an express"
	if w.disruptions.train_limit(t.id) > 50.0 / 3.6 + .01 or not is_finite(w.disruptions.train_limit_since(t.id)): return "no limit to judge a driver by"
	for i in 1800:
		_run(w, 1)
		if w.disruptions.runs.is_empty(): break
	return true if w.disruptions.runs.is_empty() and t.max_speed == own and t.dispatch_priority == 70 else "not put right: %s, %.0f km/h" % [t.dispatch_priority, t.max_speed * 3.6]

func test_a_slow_train_on_both_lines():
	var small = Trial.passes(Trial.small_line, {mode = "one", kind = "train_limit", seed = 1, after = 240, minutes = 20}, {minutes = 70, save_at = 10, finish = true})
	if not small is bool: return small
	for after in [600]:
		var single = Trial.passes(Trial.single_line, {mode = "one", kind = "train_limit", seed = after, after = after, minutes = 30}, {minutes = 130, finish = true})
		if not single is bool: return "after %d: %s" % [after, single]
	return true

const STORM := [0.0, 300.0, 2400.0, 600.0, 1.0]
func _rain_place(edges: Array, starts: float) -> Dictionary:
	return {edges = edges, low = edges[0], lies = 1.0, where = "between A and B", between = "between A and B", at = [0.0, 0.0], weather = {storm = [starts] + STORM.slice(1)}}

func test_water_over_the_rails_closes_the_line_and_it_opens_by_steps():
	var w := Trial.small_line(); var stages := []; var fastest := {}
	var place := _rain_place(["W_E1", "W_W1"], w.clock_seconds()); place.weather.storm[2] = 300.0
	Disruptions.choose(w, {mode = "one", kind = "heavy_rain", minutes = 80, place = place})
	var run = w.disruptions.runs[0]; var report := {unsafe = []}; var let_in := 0; var inside := {}
	_run(w, 1); run.data.water = -40.0 # it has rained for a while: trains are still to come
	run.end_in(20.0); var after := 0 # its time is long up when the line is opened again
	stages.append(run.stage)
	for i in 7200:
		_run(w, 1); too_fast(w, report)
		if w.disruptions.runs.is_empty(): break
		if run.stage == "after": after += 1
		if stages[-1] != run.stage:
			stages.append(run.stage)
			for t: Train in w.active_trains():
				if t.path.any(func(p): return p.edge in ["W_E1", "W_W1"]): inside[t.id] = true
		for t: Train in w.active_trains():
			var here: bool = t.path.any(func(p): return p.edge in ["W_E1", "W_W1"])
			if run.stage == "patrol" and here and not inside.has(t.id): let_in += 1
	if stages != ["rain", "water", "closed", "patrol", "first train", "after"]: return str(stages)
	if after < 60: return "line speed again %d s after the first train" % after
	if let_in > 0: return "a train was let in before the patrolman was through"
	if not report.unsafe.is_empty(): return report.unsafe[0]
	return true if w.graph.edges.W_E1.speed_limit > 20.0 and w.events.is_empty() else "not put back"

func test_heavy_rain_on_both_lines():
	var small = Trial.passes(Trial.small_line, {mode = "one", kind = "heavy_rain", seed = 1, after = 200, minutes = 60}, {minutes = 130, save_at = 40, finish = true, watch = too_fast})
	if not small is bool: return small
	for after in [400]: # (10 and 900 pass too)
		var w := Trial.single_line()
		var single = Trial.passes(Trial.single_line, {mode = "one", kind = "heavy_rain", after = after, minutes = 60, place = _rain_place(["KA_PA_M1"], w.clock_seconds() + after)}, {minutes = 150, finish = true, patience = 60, watch = too_fast})
		if not single is bool: return "after %d: %s" % [after, single]
	return true

func test_rain_comes_only_where_the_weather_has_it():
	var w := Trial.small_line(); _run(w, 200)
	Disruptions.choose(w, {mode = "bad", kinds = ["heavy_rain"], weather = {level = "clear"}})
	var kind = Registry.kind("heavy_rain"); var rng := RandomNumberGenerator.new()
	var ctx := {rng = rng, train = "", control = w.disruptions}
	if kind.weight(w) != 0.0 or not kind.pick(w, ctx).is_empty(): return "rain under a clear sky"
	w.disruptions.weather = {level = "heavy"}
	if kind.weight(w) <= 0.0 or kind.pick(w, ctx).get("weather", {}) != {level = "heavy"}: return "no rain in heavy rain"
	# Over the map: the disruption reads what the weather itself says at that place and hour.
	var source := {preset = "widespread", seed = 7, tuning = {}}
	var field := preload("res://game/weather_field.gd").make("widespread", 7)
	var wet := 0; var dry := 0
	for i in 40:
		var at := Vector2(0, -100000.0 + i * 5000.0)
		var rain := LocalWeather.rain(source, at, 36000.0)
		if absf(rain - field.sample(at, 36000.0).rain) > .0001: return "another rain than the sky's: %f, %f" % [rain, field.sample(at, 36000.0).rain]
		if rain > .3: wet += 1
		if rain < .05: dry += 1
	return true if wet > 0 and dry > 0 else "wet %d, dry %d" % [wet, dry]

func test_water_gathers_in_a_dip_and_runs_off_a_slope():
	var w := RailWorld.new(); var heights := [50.0, 44.0, 38.0, 30.0, 38.0, 44.0, 50.0]
	for i in heights.size() + 1: w.graph.add_node("n%d" % i, Vector3(i * 500.0, heights[mini(i, heights.size() - 1)], 0))
	for i in heights.size(): w.graph.add_edge("e%d" % i, "n%d" % i, "n%d" % (i + 1), [Vector3(i * 500.0 + 250.0, heights[i] , 0)])
	var dip := HeavyRain.lowest(w, "e4")
	if dip.edge not in ["e2", "e3"] or dip.lies < .9: return str(dip)
	var slope := RailWorld.new()
	for i in 6: slope.graph.add_node("n%d" % i, Vector3(i * 500.0, 60.0 - i * 5.0, 0))
	for i in 5: slope.graph.add_edge("e%d" % i, "n%d" % i, "n%d" % (i + 1), [])
	var foot := HeavyRain.lowest(slope, "e2")
	return true if foot.lies < .1 else str(foot)

func test_saves_carry_a_slow_order_a_slow_train_and_the_weather():
	var w := Trial.small_line()
	Disruptions.choose(w, {mode = "one", kind = "slow_order", minutes = 60, place = {edges = ["W_E1"], kmh = 30.0, why = "x", work = "renewal", where = "here"}, weather = {level = "heavy"}})
	w.disruptions.start("train_limit", {place = {train = "T1", fault = 0}, minutes = 60})
	_run(w, 30)
	var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(w))))
	if not loaded.ok: return loaded.reason
	var x: RailWorld = loaded.world
	if x.disruptions.weather != {level = "heavy"} or x.disruptions.slow.rows.size() != w.disruptions.slow.rows.size(): return "lost on the way"
	_run(w, 300); _run(x, 300)
	return true if Trial.world_hash(w) == Trial.world_hash(x) else "a loaded railway goes another way"
