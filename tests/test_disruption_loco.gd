extends RefCounted
## The train itself fails (docs/disruptions/loco.md): short of power, a fault the driver mends,
## and a complete failure.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Engines := preload("res://disruptions/engines.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Places := preload("res://disruptions/places.gd")

static func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 10): w.step(.1)

## The small line with its trains under way.
static func _moving() -> RailWorld:
	var w := Trial.small_line(); _run(w, 240); return w

static func _single(after: float) -> Callable:
	return func() -> RailWorld:
		var w := Trial.single_line()
		_run(w, after)
		return w

## A run of `kind` on a train that runs, with this in its place.
func _start(w: RailWorld, kind: String, place: Dictionary = {}):
	var t: Train = Engines.draw(w, {rng = RandomNumberGenerator.new()})
	place.train = t.id
	var made := Disruptions.choose(w, {mode = "one", kind = kind, place = place})
	assert(made.ok, made.reason)
	return made.run

func test_what_sort_of_engine_a_train_has():
	var t := Train.new("X", 100.0)
	var seen := {}
	for choice in Stock.CHOICES:
		Stock.configure(t, choice); seen[choice] = Engines.sort(t)
	if seen.lhb != "electric" or seen.icf_wdm3a != "diesel" or seen.antyodaya != "diesel" or seen.ab2 != "pair" or seen.vb16 != "vande" or seen.memu3 != "memu" or seen.demu != "demu": return str(seen)
	var weak = Registry.kind("weak_engine"); var fault = Registry.kind("engine_fault"); var failed = Registry.kind("engine_failed")
	for sort in seen.values():
		if not weak.FAULTS.has(sort) or not failed.WHY.has(sort): return "nothing written for " + sort
		for action in fault.ORDER[sort]:
			if not fault.ACTIONS.has(action) or not fault.SIGNS.has(action): return "no such thing to try: " + action
	return Engines.sort(Train.new("Y", 100.0)) == "memu"

func test_a_weak_engine_is_slower_gives_way_and_is_put_right_at_a_call():
	var w := _moving()
	var run = _start(w, "weak_engine", {fault = 1})
	var t: Train = run.train(run.place.train)
	var power := t.max_power; var speed := t.max_speed; var priority := t.dispatch_priority
	run.state.ends = w.clock_seconds() + 60.0
	_run(w, 2)
	if t.max_power >= power or t.max_speed >= speed: return "nothing changed"
	if t.dispatch_priority >= priority: return "it keeps its place in the order"
	for i in 3000:
		_run(w, 1)
		if run.phase == "over": break
	if run.phase != "over" or w.clock_seconds() < run.state.ends: return "it did not end: " + run.phase
	if not Engines.at_a_call(t): return "the engine was put right on the way"
	_run(w, 1)
	return true if t.max_power == power and t.max_speed == speed and t.dispatch_priority == priority else "not put back"

## The right thing at once: no longer without power than it takes.
func test_a_driver_who_reads_his_instruments_mends_it_soon():
	var w := _moving()
	var run = _start(w, "engine_fault", {cause = "other_pantograph"}); var kind = run.kind()
	var t: Train = run.train(run.place.train); t.automatic = false
	_run(w, 2)
	if t.max_power != 0.0: return "it still has power"
	var offers: Array = kind.offers(run).map(func(o): return o.id)
	if offers != kind.ORDER[Engines.sort(t)]: return "offered: " + str(offers)
	if kind.attempt(run, "restart_control").ok: return "tried at speed what needs a stand"
	if not kind.attempt(run, "other_pantograph").ok: return "it could not be tried"
	if not kind.offers(run).is_empty() or kind.doing(run).left < 50.0: return "two things at a time"
	_run(w, 63)
	return true if run.phase == "over" and t.max_power > 0.0 and t.speed > 5.0 else "not mended: " + run.stage

func test_the_wrong_thing_costs_its_time_and_a_player_who_does_nothing_gets_help():
	var w := _moving()
	var run = _start(w, "engine_fault", {cause = "restart_control"}); var kind = run.kind()
	var t: Train = run.train(run.place.train); t.automatic = false
	_run(w, 1)
	kind.attempt(run, "reset_breaker"); _run(w, 42)
	if run.phase == "over" or run.data.tried != ["reset_breaker"]: return "the wrong thing mended it"
	if kind.offers(run).any(func(o): return o.id == "reset_breaker"): return "offered again"
	t.controller = -.5; _run(w, 120)
	if t.speed > .01: return "it did not stop"
	_run(w, 900)
	if run.phase != "over": return "nobody mended it: %s %s" % [run.stage, run.data]
	return t.max_power > 0.0 and not t.emergency

## Every cause there is, for each sort of stock, on six trains at once: AI drivers mend them by
## themselves in a likely time.
func test_ai_drivers_mend_every_fault_in_a_likely_time():
	var longest := 0.0; var shortest := INF
	var order: Dictionary = Registry.kind("engine_fault").ORDER
	for choice in ["lhb", "icf_wdm3a", "vb8", "memu3"]:
		var w := _moving(); var runs := []
		var trains := Places.running(w)
		for i in trains.size():
			var t: Train = trains[i]
			t.stock_kind = "ported:" + choice; t.rake_profile = Stock.resolve_profile(choice)
			var made: Dictionary = Disruptions.choose(w, {mode = "one", kind = "engine_fault", seed = i, place = {train = t.id, cause = order[Engines.sort(t)][i % order[Engines.sort(t)].size()]}})
			runs.append(made.run)
		var from := w.clock_seconds()
		for i in 2400:
			_run(w, 1)
			var open: Array = runs.filter(func(r): return r.phase != "over" and not r.data.get("limping", false))
			for r in runs:
				if r in open or r.data.has("took"): continue
				r.data.took = (w.clock_seconds() - from) / 60.0
				longest = maxf(longest, r.data.took); shortest = minf(shortest, r.data.took)
			if open.is_empty(): break
		for r in runs:
			if not r.data.has("took"): return "%s, %s: not mended (%s, %s)" % [choice, r.place.cause, r.stage, r.data]
			var t: Train = r.train(r.place.train)
			if t.max_power <= 0.0 or w.disruptions.standing.has(t.id): return "%s, %s: no power afterwards" % [choice, r.place.cause]
		if not w.events.is_empty(): return str(w.events)
	return true if shortest >= 1.5 and longest >= 8.0 and longest < 25.0 else "from %.1f to %.1f min" % [shortest, longest]

func test_a_failed_train_stands_clear_of_points_is_fetched_and_stands_aside():
	var w := _moving()
	var run = _start(w, "engine_failed")
	var t: Train = run.train(run.place.train); var speed := t.max_speed
	var stages := []; var aside := ""; var fastest := 0.0; var known := 0; var kind = run.kind()
	for i in 9000:
		_run(w, 1)
		if stages.is_empty() or stages[-1] != run.stage:
			stages.append(run.stage)
			known += int(kind.expected(run) > w.clock_seconds())
		if run.stage == "help is on its way":
			if kind.expected(run) >= 0.0: return "nobody can say yet when it is over"
			if t.speed > .01: return "it moves without an engine"
			for k in t.path.size() - 1:
				if w.graph.switches.has(w.graph.entry_node(t.path[k].edge, t.path[k].dir)): return "it stands on points"
			for node: String in w.graph.switches:
				if w._train_near_switch(t, node): return "nobody can turn the points at %s" % node
			if not w.dispatcher().operator_holds.has(t.id): return "the dispatcher counts on it"
		if run.stage == "on its way to a station": fastest = maxf(fastest, t.speed)
		if run.stage == "standing aside" and t.speed < .01: aside = t.path[0].edge
		if run.phase == "over": break
	if run.phase != "over": return "it did not end: %s" % [stages]
	if stages != ["failing", "stopping", "waiting for an answer", "help is on its way", "coupling up", "on its way to a station", "standing aside"]: return str(stages)
	if known != 1: return "the end is known %d times" % known
	if fastest > 40.0 / 3.6 + .1: return "hauled at %d km/h" % (fastest * 3.6)
	if Places.station(w, aside).is_empty() or not Places.keeps_a_way(w, [aside]): return "it stands aside on " + aside
	_run(w, 2)
	if t.max_speed != speed or t.emergency or not w.dispatcher().inhibited_signals.is_empty() or not w.dispatcher().operator_holds.is_empty(): return "not put back"
	return true if w.events.is_empty() else str(w.events)

## "A few": it fails at a stop where others go round it, and nothing is closed for it.
func test_with_a_few_a_failing_train_reaches_a_stop_where_others_can_pass():
	var w := _moving()
	var run = _start(w, "engine_failed")
	w.disruptions.mode = "few"
	var t: Train = run.train(run.place.train); var stood := false; var stages := []
	for i in 9000:
		_run(w, 1)
		if run.phase == "over": break
		if run.stage not in stages: stages.append(run.stage)
		if not w.disruptions.closed.is_empty(): return "the line is closed for it: " + run.stage
		if run.stage == "help is on its way":
			stood = true
			if not Engines.at_a_call(t) or not Engines.others_can_pass(w, t): return "it stands on " + t.path[0].edge
	return true if stood and run.phase == "over" and not stages.has("on its way to a station") and w.events.is_empty() else str([stages, w.events])

func test_the_desk_may_send_fitters_instead():
	var w := _moving()
	var run = _start(w, "engine_failed"); var t: Train = run.train(run.place.train)
	for i in 900:
		_run(w, 1)
		if not w.disruptions.authority.open(t.id).is_empty(): break
	var open: Array = w.disruptions.authority.open(t.id)
	if open.is_empty() or not w.disruptions.authority.answer(open[0].number, false).ok: return "nobody was asked"
	while run.stage == "waiting for an answer": _run(w, 1)
	var from := w.clock_seconds()
	while run.phase == "active" and run.stage in ["help is on its way", "coupling up"]: _run(w, 5)
	var took := (w.clock_seconds() - from) / 60.0
	return true if run.data.help == "fitters" and took >= 34.0 and t.max_speed < 26.0 / 3.6 else "%s after %.0f min" % [run.data, took]

## The player's own train only where it is named: control.gd does so where the choice says so.
func test_the_players_own_train_fails_only_where_the_choice_allows_it():
	for kind in ["weak_engine", "engine_fault", "engine_failed"]:
		var w := _moving()
		for t: Train in w.trains.values(): t.automatic = false
		var c = Disruptions.new(w); var made = Registry.kind(kind)
		var ctx := {rng = RandomNumberGenerator.new(), train = "", control = c}
		if not made.pick(w, ctx).is_empty(): return kind + " took the player's train"
		ctx.train = "T1" if made.pick(w, ctx.merged({train = "T1"}, true)) != {} else "T2"
		if made.pick(w, ctx).is_empty(): return kind + " finds no train where it is named"
	var w := _moving()
	Disruptions.choose(w, {mode = "bad", seed = 1, own_train = true})
	var loaded := preload("res://sim/world_snapshot.gd").restore(preload("res://sim/world_snapshot.gd").capture(w))
	return loaded.ok and loaded.world.disruptions.own_train

## The same day to the last bit, through a save in the middle of each.
func test_each_on_the_small_line_through_a_save():
	for row in [["weak_engine", 10, 25], ["engine_fault", 3, 25], ["engine_failed", 30, 100]]:
		var result = Trial.passes(_moving, {mode = "one", kind = row[0], seed = 4, after = 20, minutes = 12}, {minutes = row[2], save_at = row[1]})
		if not result is bool: return "%s saved at %d: %s" % [row[0], row[1], result]
	return true

## (Many more moments and seeds were run by hand: docs/disruptions/loco.md.)
func test_each_on_the_single_line_from_several_moments():
	for row in [["weak_engine", 400.0], ["engine_fault", 900.0], ["engine_failed", 60.0], ["engine_failed", 900.0]]:
		var built: RailWorld = _single(row[1]).call()
		var result := Trial.run(built, {mode = "one", kind = row[0], seed = int(row[1]), after = 5}, {minutes = 170, finish = true})
		if not result.ok: return "%s after %d s: %s" % [row[0], row[1], result.text]
	return true
