extends RefCounted
## The base of the disruptions (docs/disruptions/base.md): choosing, effects on the railway,
## authority, saving. Each kind has a test of its own beside its file.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Places := preload("res://disruptions/places.gd")

## A kind for these tests: states whatever its place says, for as long as it is told.
class Told extends "res://disruptions/kind.gd":
	func id() -> String: return "told"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		for effect in run.place.effects:
			for key in run.place.effects[effect]: run._state(effect, key, run.place.effects[effect][key])
	func answered(run, request: Dictionary) -> void: run.data[request.what] = request.answer

## The worked example of docs/disruptions/base.md, word for word but for `class`.
class ChainPulled extends "res://disruptions/kind.gd":
	func id() -> String: return "chain_pulled_example"
	func weight(_w: RailWorld) -> float: return 0.0
	func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
		var trains := Places.running(w, ctx.train).filter(func(t): return t.speed > 10.0)
		if trains.is_empty(): return {}
		return {train = trains[ctx.rng.randi_range(0, trains.size() - 1)].id}
	func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(4.0, 9.0)
	func begin(run) -> void:
		run.stand(run.place.train, "the alarm chain was pulled", true)
		run.tell(["driver"], "Brake pipe pressure lost: somebody has pulled the chain. Stop.", run.place.train)
		run.tell(["desk"], "%s has stopped: alarm chain pulled." % run.place.train, run.place.train)
	func tick(run) -> void:
		if run.stage == "" and run.train(run.place.train).speed < .1:
			run.stage = "the guard is looking"
			run.data.found = run.chance() < .3
	func end(run) -> void:
		run.tell(["driver", "desk"], "Chain reset. Go on.", run.place.train, "clear")

func _init() -> void:
	Registry.add(Told.new()); Registry.add(ChainPulled.new())
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Registry.remove("told"); Registry.remove("chain_pulled_example")

func _with(effects: Dictionary, minutes: float = 5.0, w: RailWorld = null) -> RailWorld:
	if w == null: w = Trial.small_line()
	var made := Disruptions.choose(w, {mode = "one", kind = "told", place = {effects = effects}, minutes = minutes})
	assert(made.ok, made.reason)
	return w

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 10): w.step(.1)

## A train standing at signal `sid` within `seconds`.
func _stands_at(w: RailWorld, sid: String, seconds: float) -> Train:
	for i in int(seconds):
		_run(w, 1)
		for t: Train in w.active_trains():
			if t.speed < .05 and t.odometer > 100.0 and w.next_signal(t).get("id", "") == sid: return t
	return null

func test_nothing_is_there_until_it_is_chosen_and_none_puts_it_all_back():
	var plain := Trial.small_line(); var w := Trial.small_line()
	if w.disruptions != null: return "a railway starts with disruptions"
	if not Disruptions.choose(w, {mode = "none"}).ok or w.disruptions != null: return "'none' made something"
	_run(plain, 60); _run(w, 60)
	if Snapshot.capture(w).has("disruptions"): return "a save without disruptions names them"
	if Trial.world_hash(plain) != Trial.world_hash(w): return "choosing none changed the railway"
	var t: Train = w.trains.T1; var speed := t.max_speed; var power := t.max_power
	var limit: float = w.graph.edges.W_E2.speed_limit
	_with({edge_speed = {W_E2 = 5.0}, train_speed = {T1 = 10.0}, train_power = {T1 = .5}, signals = {"MRT-HE": "x"}, standing = {T2 = ["x", true]}, shut = {MRT_P2 = "x"}}, 5.0, w)
	_run(w, 3)
	if t.max_speed != 10.0 or t.max_power != power * .5 or w.graph.edges.W_E2.speed_limit != 5.0 or not w.trains.T2.emergency: return "the effects did not reach the railway"
	Disruptions.choose(w, {mode = "none"})
	var engine = w.dispatcher()
	return w.disruptions == null and t.max_speed == speed and t.max_power == power and w.graph.edges.W_E2.speed_limit == limit and not w.trains.T2.emergency \
		and engine.inhibited_signals.is_empty() and engine.operator_holds.is_empty() and engine.future_clearances.blocked.is_empty()

func test_unknown_choices_are_refused():
	var w := Trial.small_line()
	return not Disruptions.choose(w, {mode = "worse"}).ok and not Disruptions.choose(w, {mode = "one", kind = "nonsense"}).ok and not Disruptions.choose(w, {mode = "few", kinds = ["nonsense"]}).ok and w.disruptions == null

func test_the_folder_finds_its_kinds():
	if not Registry.kinds().has("signal_held"): return "the example kind was not found"
	for id in Registry.kinds():
		var kind = Registry.kind(id)
		if kind.id() != id or kind.title().is_empty(): return "kind without a name: " + id
	return true

func test_a_signal_held_at_danger_is_passed_on_an_authority_only():
	var w := _with({signals = {"MRT-HE": "test"}}, 30)
	var t := _stands_at(w, "MRT-HE", 900)
	if t == null: return "no train came to the signal"
	if not w.signals["MRT-HE"].route.is_empty(): return "a route was set past a failed signal"
	_run(w, 5)
	var open: Array = w.disruptions.authority.open(t.id)
	if open.size() != 1 or open[0].signal_id != "MRT-HE": return "no authority was asked for: " + str(open)
	if not str(w.dispatcher().states[t.id].reason).contains("stays at danger: test"): return "the desk is not told why: " + str(w.dispatcher().states[t.id].reason)
	if not w.disruptions.authority.answer(open[0].number, true).ok: return "the answer was not taken"
	_run(w, 3)
	if w.signals["MRT-HE"].route.is_empty(): return "given, but no road was set"
	if w.aspect("MRT-HE") != RailWorld.Aspect.RED: return "the failed signal shows a proceed aspect"
	var fastest := 0.0; var from := t.odometer
	while t.odometer < from + 400.0 and w.time < 2000.0:
		_run(w, 1); fastest = maxf(fastest, t.speed)
	if t.odometer < from + 400.0: return "the train did not go on: " + t.status
	if fastest > 15.0 / 3.6 + .3: return "ran past the signal at %.0f km/h" % (fastest * 3.6)
	if not w.events.is_empty(): return "a safety event: " + str(w.events)
	_run(w, 240)
	return true if t.max_speed > 20.0 else "the caution never ended"

func test_a_refused_authority_keeps_the_train_and_is_asked_again():
	var w := _with({signals = {"MRT-HE": "test"}}, 60)
	var t := _stands_at(w, "MRT-HE", 900)
	_run(w, 3)
	w.disruptions.authority.answer(w.disruptions.authority.open(t.id)[0].number, false)
	_run(w, 100)
	if not w.signals["MRT-HE"].route.is_empty(): return "passed after a refusal"
	_run(w, 40)
	if w.disruptions.authority.open(t.id).is_empty(): return "not asked again"
	_run(w, 90)
	return true if not w.signals["MRT-HE"].owner.is_empty() else "nobody answered and the train stands for good"

func test_track_that_shows_occupied_is_passed_the_same_way_and_no_plan_counts_on_it():
	var w := _with({shows = {W_E2 = "test"}}, 40)
	if w.dispatcher().future_clearances.owner("W_E2") != "": return "too early"
	_run(w, 2)
	if w.dispatcher().future_clearances.owner("W_E2").is_empty(): return "plans may count on a track that shows occupied"
	var t := _stands_at(w, "W-AE2", 900)
	if t == null: return "no train stopped at the automatic signal before it"
	_run(w, 200)
	return true if t.path.any(func(p): return p.edge in ["W_E2", "W_E3"]) and w.events.is_empty() else "%s did not go on: %s" % [t.id, t.status]

func test_points_that_stay_as_they_lie_leave_the_other_road_open():
	var w := Trial.small_line()
	var lie: bool = w.graph.switches.MRT_LE.reversed
	_with({points = {MRT_LE = "test"}}, 90, w)
	_run(w, 1500)
	if w.graph.switches.MRT_LE.reversed != lie: return "stuck points moved"
	if w.throw_switch("MRT_LE").ok: return "stuck points were thrown by hand"
	return true if w.trains.T1.odometer > 8000.0 else "nobody got by over the points as they lie"

func test_blocked_and_closed_track_keeps_trains_out_even_with_an_authority():
	for effects in [{shut = {W_E0 = "test"}}, {closed = {W_E2 = ["test", "all"]}}]:
		var w := _with(effects, 10)
		_run(w, 480)
		for id in ["T1", "T2"]:
			if w.trains[id].path[0].dir == 1 and w.trains[id].path[0].edge.begins_with("W_"): return "%s was let out onto it (%s)" % [id, effects]
		if not w.disruptions.authority.requests.is_empty(): return "an authority was asked for a blocked line"
	return true

func test_electric_trains_lose_power_and_diesels_run_on():
	var w := Trial.small_line()
	preload("res://sim/stock/ported_stock.gd").configure(w.trains.T1, "lhb_wdp4d", "express")
	if Places.electric(w.trains.T1) or not Places.electric(w.trains.T2): return "which trains are electric"
	var edges := {}
	for id in ["T1", "T2"]: edges[w.trains[id].path[0].edge] = "test"
	_with({dead = edges}, 5, w)
	_run(w, 2)
	if w.trains.T1.max_power <= 0.0 or w.trains.T2.max_power != 0.0: return "power: %s %s" % [w.trains.T1.max_power, w.trains.T2.max_power]
	_run(w, 320)
	return w.trains.T2.max_power > 0.0

func test_a_train_stood_still_goes_on_afterwards_and_is_not_counted_on():
	var w := Trial.small_line(); _run(w, 240)
	var t: Train = w.active_trains().filter(func(x): return x.speed > 10.0)[0]
	_with({standing = {t.id: ["test", false]}}, 6, w)
	_run(w, 120)
	if t.speed > .01 or not t.emergency: return "%s still runs at %.1f m/s" % [t.id, t.speed]
	if not w.dispatcher().operator_holds.has(t.id): return "the dispatcher still counts on it"
	if w.release_emergency(t.id).ok: return "its brake could be released"
	var at := t.odometer
	_run(w, 300)
	return true if t.odometer > at + 100.0 and not t.emergency and w.dispatcher().operator_holds.is_empty() and w.events.is_empty() else "it did not go on: " + t.status

func test_an_operators_own_holds_are_left_alone():
	var w := Trial.small_line()
	w.dispatcher().operator_holds.T1 = true; w.dispatcher().inhibited_signals["MRT-HE"] = true
	_with({unreliable = {T1 = "test", T2 = "test"}, signals = {"MRT-HE": "test"}}, 1, w)
	_run(w, 5)
	if not w.dispatcher().operator_holds.has("T2"): return "no hold on the unreliable train"
	_run(w, 70)
	return w.dispatcher().operator_holds == {T1 = true} and w.dispatcher().inhibited_signals == {"MRT-HE": true}

func test_a_kinds_own_request_is_answered_by_itself():
	var w := _with({}, 10); _run(w, 2)
	var run = w.disruptions.runs[0]
	run.ask("go_on", "T1", "May T1 go on?", 30.0); run.ask("go_on", "T1", "May T1 go on?", 30.0)
	if w.disruptions.authority.open().size() != 1: return "asked twice"
	_run(w, 40)
	return run.data == {go_on = "given"} and w.disruptions.authority.requests.is_empty()

func test_a_day_drawn_from_a_seed_repeats_whenever_it_is_joined():
	var drawn := []
	for start in [0, 0, 900]:
		var w := Trial.small_line(); w.time = start
		Disruptions.choose(w, {mode = "bad", seed = 5, kinds = ["signal_failed"]})
		var c = w.disruptions; var slots := []
		for clock in range(int(w.clock_seconds()), int(w.clock_start) + 6 * 3600):
			w.time = clock - w.clock_start; c._draw(w)
			for r in c.runs: slots.append([r.state.starts, r.place])
			c.runs.clear()
		drawn.append(slots)
	if drawn[0].size() < 6: return "a bad day drew only %d in six hours" % drawn[0].size()
	if drawn[0] != drawn[1]: return "the same seed drew another day"
	return true if drawn[2].is_empty() == false and drawn[2] == drawn[0].slice(drawn[0].size() - drawn[2].size()) else "joined later, the day differs"

func test_saves_carry_a_disruption_and_old_saves_load():
	var w := _with({edge_speed = {W_E2 = 5.0}, train_speed = {T1 = 9.0}}, 30); _run(w, 30)
	var saved := Snapshot.capture(w)
	var loaded := Snapshot.restore(saved)
	if not loaded.ok: return loaded.reason
	var x: RailWorld = loaded.world
	if x.disruptions == null or x.disruptions.runs.size() != 1 or x.graph.edges.W_E2.speed_limit != 5.0 or x.trains.T1.max_speed != 9.0: return "it did not carry on"
	Disruptions.choose(x, {mode = "none"})
	if x.trains.T1.max_speed < 20.0 or x.graph.edges.W_E2.speed_limit < 20.0: return "a loaded disruption is not put back"
	saved.erase("disruptions")
	if not Snapshot.restore(saved).ok: return "a save without disruptions does not load"
	for bad in [{}, 3, {version = 1}]:
		saved.disruptions = bad
		if Snapshot.restore(saved).ok: return "damaged disruptions were loaded"
	return true

func test_a_time_skip_goes_back_with_its_disruption():
	var w := _with({train_speed = {T1 = 9.0}}, 2); _run(w, 30)
	var History := preload("res://sim/skip_history.gd").new()
	var before := History.capture(w); var hash := Trial.world_hash(w)
	_run(w, 150)
	if w.trains.T1.max_speed < 20.0: return "it did not end"
	History.restore(w, before)
	return Trial.world_hash(w) == hash and w.disruptions.runs.size() == 1 and w.trains.T1.max_speed == 9.0

func test_the_example_on_a_small_line():
	return Trial.passes(Trial.small_line, {mode = "one", kind = "signal_held", seed = 1, after = 60}, {minutes = 60, save_at = 8, finish = true})

func test_the_example_on_a_single_line_with_crossings():
	for seed in 3:
		var result = Trial.passes(Trial.single_line, {mode = "one", kind = "signal_held", seed = seed, after = 90, minutes = 15}, {minutes = 110, finish = true})
		if not result is bool: return "seed %d: %s" % [seed, result]
	return true

func test_the_documents_example_kind():
	# (Chosen on a railway that runs: at first nobody is under way.)
	var moving := func() -> RailWorld:
		var w := Trial.small_line(); _run(w, 240); return w
	return Trial.passes(moving, {mode = "one", kind = "chain_pulled_example", seed = 2}, {minutes = 60, save_at = 1, finish = true})

func test_the_native_core_and_the_script_agree_with_every_effect_on():
	RailWorld.verify_native = true
	var before := RailWorld.native_mismatches
	var w := _with({signals = {"MRT-HE": "x"}, shows = {E_W2 = "x"}, points = {MRT_LE = "x"}, shut = {MRT_P4 = "x"}, closed = {E_E2 = ["x", "electric"]}, edge_speed = {W_E1 = 8.0, W_W1 = 12.0},
		train_speed = {T2 = 9.0}, train_power = {T3 = .3}, dead = {W_W3 = "x"}, standing = {T5 = ["x", false]}}, 12)
	_run(w, 1000)
	RailWorld.verify_native = false
	return true if RailWorld.native_mismatches == before else "%d answers differ" % (RailWorld.native_mismatches - before)

## A slow order on track whose limit also goes by the hour (the elephant limits).
func test_a_slow_order_and_a_limit_by_the_hour_both_hold():
	var w := Trial.small_line(); var e: Dictionary = w.graph.edges.W_E1
	e.base_limit = e.speed_limit
	var minute: float = fposmod(w.clock_seconds() / 60.0, 1440.0)
	w.timed_limits = [{id = "Z", edges = ["W_E1"], variants = [{variant = "slow", from = minute + 1.0, to = minute + 3.0, limit = 6.0}]}]
	_with({edge_speed = {W_E1 = 9.0}}, 5, w)
	var seen := []
	for until in [30, 90, 240, 400]:
		_run(w, until - w.time); seen.append(e.speed_limit)
	return true if seen == [9.0, 6.0, 9.0, e.base_limit] else "limits one after the other: " + str(seen)

## A block shut for 25 minutes in the middle of a single line where six trains have to cross: four
## of them stood for good, because the dispatcher took one just past its starter for one still at
## the station (DispatchPlanner._committed_routes).
func test_a_shut_single_line_comes_back_to_life():
	var result := Trial.run(Trial.single_line(), {mode = "one", kind = "told", place = {effects = {shut = {KA_PA_M1 = "test"}}}, after = 10, minutes = 25}, {minutes = 110, finish = true})
	return true if result.ok else result.text
