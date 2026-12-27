extends "res://disruptions/kind.gd"
## A set of points at a station will not move. Roads over them as they lie are worked as
## usual; the others are cut off, and the dispatcher takes trains to the roads that are left.
## A pointsman walks out with the crank handle: from then on he winds them over by hand when a
## train cannot get on otherwise (the dispatcher's desk is asked, and is answered for after a
## while), and trains run slowly over points wound by hand. Until the fitter has mended them.
##
## Only points that leave every way through the station a road (Roads.every_way_stays()).
const Places := preload("res://disruptions/places.gd")
const Roads := preload("res://disruptions/roads.gd")
const Platforms := preload("res://disruptions/platforms.gd")
## Assumed: how long he takes to wind a set of points over, clamp and padlock it, and the
## speed over points without their motor and detection.
const WIND := 150.0
const BY_HAND_KMH := 15.0
const NO_ANSWER := "they give no answer from the cabin"
const CAUSES := [["a stone is jammed at the blade", "the stone is out"], ["the point motor has burnt out", "the motor has been changed"],
	["the rod to the blade is bent", "the rod has been changed"], ["the cable to the motor is broken", "the cable has been joined"]]
## A train that has another road, only taken at the moment, waits this long for it first.
const PATIENCE := 300.0
const TRIES := 4 # sets of points looked at for a place: it is done within a step of the game

func id() -> String: return "points_stuck"
func title() -> String: return "Points failure"

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	# Points on the way of trains that come soon; most often those that cut off a road where
	# many trains are booked.
	var nodes := {}
	for ahead: Dictionary in Places.track_ahead(w, ctx, 1500.0, 15000.0):
		for node: String in [w.graph.edges[ahead.edge].a, w.graph.edges[ahead.edge].b]:
			if w.graph.switches.has(node): nodes[node] = true
	var ids := nodes.keys(); ids.sort()
	var fair := []
	while not ids.is_empty() and fair.size() < TRIES:
		var node: String = ids.pop_at(ctx.rng.randi_range(0, ids.size() - 1))
		var lie := {node: w.graph.switches[node].reversed}
		if Roads.every_way_stays(w, lie): fair.append([.1 + pow(booked(w, lie), 2), node])
	return place_at(w, Roads.drawn(fair, ctx.rng)) if not fair.is_empty() else {}

static func place_at(w: RailWorld, node: String) -> Dictionary:
	for sid: String in Roads.over(w, node):
		for edge: String in [w.signals[sid].edge] + w.route_options(sid).map(func(o): return o.edges[-1].edge):
			var st := Places.station(w, edge)
			if not st.is_empty(): return {points = node, station = st.code, where = "at " + str(st.name)}
	return {}

## How many trains are booked over a road these points cut off for them, while they may last.
static func booked(w: RailWorld, lie: Dictionary) -> int:
	var gone := Roads.lost(w, lie)
	return Roads.calls_booked(w, 2700.0, func(stop):
		var key := "%s|%d" % [stop.block, stop.direction]
		return gone.into.has(key) or gone.out.has(key))

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(25.0, 50.0)
## Seconds until the pointsman is there.
func walk(run) -> float: return 240.0 + 240.0 * run.chance()

func begin(run) -> void:
	run.data.lasts = (run.ends_at() - run.now()) / 60.0
	run.data.cause = int(run.chance() * CAUSES.size())
	run.data.looked = -1
	_fail(run)

## They fail lying so that every way through the station still has a road; a while is waited for that.
func _fail(run) -> void:
	var w: RailWorld = run.world()
	var node: String = run.place.points
	var reversed: bool = w.graph.switches[node].reversed
	if run.lasted() > 1800.0:
		run.finish()
		return
	if run.data.looked == int(reversed): return
	run.data.looked = int(reversed)
	var lie := {node: reversed}
	if not Roads.every_way_stays(w, lie): return
	run.stage = "stuck"
	run.data.lie = reversed
	run.data.man = run.now() + walk(run)
	run.data.hold = 0.0
	run.end_in(run.data.lasts)
	run.stick_points(node, NO_ANSWER)
	run.tell(["desk"], "Points %s %s will not move: %s. %s A pointsman is on his way with the crank handle." % [node, run.place.where, NO_ANSWER, Roads.told(w, lie)])
	run.tell(["passengers"], "Trains %s may use another platform than usual, because a set of points has failed. Listen for the announcements." % run.place.where)

func tick(run) -> void:
	var w: RailWorld = run.world()
	var node: String = run.place.points
	match run.stage:
		"":
			_fail(run)
			return
		"stuck":
			if run.now() >= run.data.man:
				run.stage = "worked by hand"
				run.stick_points(node, CAUSES[run.data.cause][0])
				run.tell(["desk"], "The pointsman is at points %s %s: %s. Until they are mended he can wind them over by hand when a train needs it; that takes about %d minutes, and trains then run over them at %d km/h." % [node, run.place.where, CAUSES[run.data.cause][0], ceili(WIND / 60.0), roundi(BY_HAND_KMH)])
		"worked by hand":
			if int(run.now()) % 5 == 0 and run.now() >= run.data.hold: _ask(run)
		"being wound over": _wind(run)
	var control = run.control()
	Platforms.watch(run, run.place.station, func(t, road, dir): return control.cut_off(t, road, dir), "a set of points has failed")

func _ask(run) -> void:
	var t := waits_for_points(run.world(), run.place.points)
	if t == null: return
	run.data.hold = run.now() + 60.0
	run.ask("wind", t.id, "%s stands at signal %s and cannot go on with points %s as they lie. May the pointsman wind them over by hand?" % [t.id, run.world().next_signal(t).id, run.place.points], 45.0)
	run.tell(["passengers"], "We are waiting for a set of points that has to be turned by hand. We go on in a few minutes.", t.id)

func answered(run, request: Dictionary) -> void:
	if run.stage != "worked by hand": return
	if request.answer != "given":
		run.data.hold = run.now() + 180.0
		return
	order(run)

## The pointsman winds them over now: a train cannot go on, or the player at the desk wants
## them the other way. {ok, reason}
func order(run) -> Dictionary:
	if run.stage == "stuck": return {ok = false, reason = "The pointsman is still on his way"}
	if run.stage != "worked by hand": return {ok = false, reason = "The points are being wound over already" if run.stage == "being wound over" else "The points work"}
	run.data.want = not run.world().graph.switches[run.place.points].reversed
	run.stage = "being wound over"
	run.data.until = run.now() + WIND
	run.block(run.place.points, "the pointsman is winding them over")
	run.lift("points", run.place.points)
	return {ok = true, reason = ""}

## Nothing runs over them meanwhile. They go over when no road is set over them and no train is
## on them, as when a road is set (RailWorld._route_reason): one that waits at the signal
## before them is not in the way, though a set of points may not be thrown by itself in front of it.
func _wind(run) -> void:
	if run.now() < run.data.until: return
	var w: RailWorld = run.world()
	var node: String = run.place.points
	var over: bool = w.graph.switches[node].reversed == run.data.want
	if not over and _free(w, node):
		w.graph.switches[node].reversed = run.data.want
		over = true
	if not over and run.now() < run.data.until + 600.0: return
	run.stage = "worked by hand"
	run.data.hold = run.now() + 180.0 # the train he did it for goes first
	run.stick_points(node, CAUSES[run.data.cause][0])
	run.lift("shut", node)
	run.lift("edge_speed")
	if run.data.want != run.data.lie and over or run.data.want == run.data.lie and not over: run.limit_speed(near(w, node), BY_HAND_KMH)
	if over: run.tell(["desk"], "Points %s %s are wound over and clamped. %s" % [node, run.place.where, Roads.told(w, {node: run.data.want})], "", "info")
	else: run.tell(["desk"], "Points %s %s could not be wound over: there was always a train on them. They lie as before." % [node, run.place.where])

static func _free(w: RailWorld, node: String) -> bool:
	if w.routed_signals().any(func(sig): return sig.route.any(func(e): return e.switch == node)): return false
	for t: Train in w.active_trains():
		if not w._train_near_switch(t, node): continue
		var ahead := w.next_signal(t)
		if ahead.is_empty() or not w._train_waiting_before_point(t, node, ahead.id): return false
	return true

## The short track at the points: a limit there does not slow a whole block or platform road.
static func near(w: RailWorld, node: String) -> Array:
	var sw: Dictionary = w.graph.switches[node]
	return [sw.trunk, sw.normal, sw.reverse].filter(func(e): return Places.station(w, e).is_empty() and not w.depots.has(e) and w.graph.edges[e].length < 400.0)

## The train that has waited longest for a road these points cut off, when nothing else will
## get it on: null when there is none.
static func waits_for_points(w: RailWorld, node: String) -> Train:
	var engine = w.dispatcher()
	var lie := {node: w.graph.switches[node].reversed}
	var other := {node: not lie[node]}
	var gone := {}; var gone_then := {}
	var best: Train = null
	var longest := 0.0
	for t: Train in w.active_trains():
		var waited: float = engine.waited_seconds(w, t)
		if t.speed > .1 or waited < 60.0 or waited <= longest or t.emergency or t.timetable == null or t.timetable.missed_stop: continue
		if t.service_complete and not preload("res://sim/depot_workings.gd").active(t): continue
		if t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time(): continue
		var ahead := w.next_signal(t)
		if ahead.is_empty() or ahead.distance > 500.0 or not w.signals[ahead.id].route.is_empty() or w.is_automatic(ahead.id): continue
		if gone.is_empty(): gone = Roads.lost(w, lie); gone_then = Roads.lost(w, other)
		var call: Dictionary = t.timetable.stop_ahead()
		# (First what is quick to ask and is so for no train far away; whether another road is free takes milliseconds.)
		var options: Array = w.route_options(ahead.id)
		if not options.any(func(o): return _cut(w, t, o, lie, gone) and not _cut(w, t, o, other, gone_then) and Roads.leads_to(w, o, call) and _way_clear(w, o)): continue
		if options.any(func(o): return not _cut(w, t, o, lie, gone) and Roads.leads_to(w, o, call) and (waited < PATIENCE or w.route_reason(ahead.id, o.destination).is_empty())): continue
		best = t
		longest = waited
	return best

## Nothing but the points in the way: no train on it, nor one coming over the single line (at
## Eraniel they were wound over for a train that then had to wait for one already on the line,
## which needed them as they had lain).
static func _way_clear(w: RailWorld, option: Dictionary) -> bool:
	var occupied: Dictionary = w.occupancy()
	var ways: Dictionary = w.single_line_directions() if option.edges.any(func(e): return w.single_line_sections.has(e.edge)) else {}
	for e: Dictionary in option.edges:
		if occupied.has(e.edge) or int(ways.get(w.single_line_sections.get(e.edge, ""), e.dir)) != int(e.dir): return false
	return true

static func _cut(w: RailWorld, t: Train, option: Dictionary, lie: Dictionary, gone: Dictionary) -> bool:
	if Roads.against(option, lie): return true
	var last: Dictionary = option.edges[-1]
	var st := Places.station(w, last.edge)
	return not st.is_empty() and Roads.useless(w, t, last.edge, last.dir, preload("res://sim/reversal.gd").out_direction(t, st, last.dir), lie, gone)

func can_end(run) -> bool: return run.stage != "being wound over"

func end(run) -> void:
	if run.stage.is_empty(): return
	run.tell(["desk"], "Points %s %s work again: %s. Every road can be used." % [run.place.points, run.place.where, CAUSES[run.data.cause][1]], "", "clear")
	run.tell(["passengers"], "The points %s have been mended. Trains use their usual platforms again." % run.place.where, "", "clear")
