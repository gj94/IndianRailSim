extends RefCounted
## Rule follow_main (sim/dispatch_engine.gd, _main_clearing) on the real railway: an
## express following another through the stations of a double line, a couple of
## minutes behind, is not sent through their loops because the one in front was
## still on the main when its entrance was prepared. docs/new-day.md, "A following
## train sent through the loop".
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
const Trial := preload("res://sim/trial_services.gd")
const Policy := preload("res://sim/priority_dispatch.gd")

## A road slower than this is a loop (the mains of the line run at 100 km/h and more).
const LOOP_LIMIT := 20.0

static func _world(clock: float) -> RailWorld:
	Rest.switches(Rest.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	Rest.switches([])
	w.clock_start = clock * 3600.0
	return w

## Two expresses from Thiruvananthapuram Central to Kollam, calling nowhere between,
## the second `gap` minutes behind the first. {loops = [platform roads under
## LOOP_LIMIT the second ran through], seconds = its running time, slowest = its
## lowest speed between the first 5 km and the last 5 km, done}.
func _pair(rule: bool, gap: int) -> Dictionary:
	var w := _world(11.9)
	w.dispatcher().rules.follow_main = rule
	var a := Trial.service(w, "A", "humsafar", [["TVC", -1], ["QLN", -1]], "12:00", 90.0, true)
	var b := Trial.service(w, "B", "humsafar", [["TVC", -1], ["QLN", -1]], "12:%02d" % gap, 90.0, true)
	if a == null or b == null: return {error = "not bookable %s %s" % [a, b]}
	a.dispatch_priority = 60; b.dispatch_priority = 60
	w.dispatcher().enabled = true
	var loops := []
	var slowest := INF
	var started := -1.0
	var run := 0.0
	var elapsed := 0.0
	while elapsed < 80.0 * 60.0:
		w.step(.5); elapsed += .5
		if not w.events.is_empty(): return {error = "events: %s" % [w.events.slice(0, 2)]}
		if b.lifecycle != "active": continue
		if b.service_complete or (b.timetable.at_stop and b.timetable.index > 0):
			return {loops = loops, seconds = w.clock_seconds() - started, slowest = slowest, done = true}
		if b.timetable.at_stop: continue
		if started < 0.0: started = w.clock_seconds()
		run += b.speed * .5
		var edge: String = b.path[0].edge
		var st: Dictionary = Policy.station(w, edge)
		if not st.is_empty() and edge in st.get("platform_tracks", []) and st.code not in ["TVC", "QLN"]:
			if float(w.graph.edges[edge].speed_limit) < LOOP_LIMIT and edge not in loops: loops.append(edge)
		var left: float = w._stop_distance(edge, b.path[0].dir, b.head_s, b.timetable.stop_ahead(), [])
		if run > 5000.0 and left > 5000.0: slowest = minf(slowest, b.speed)
	return {loops = loops, seconds = -1.0, slowest = slowest, done = false}

## Without the rule the second express is turned into a loop at some station on the
## way (at 35 km/h, the main empty when it gets there); with it, into none, and it
## is at Kollam sooner.
func test_a_following_express_keeps_to_the_main():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var before := _pair(false, 2)
	if before.has("error"): return before.error
	if not before.done: return "without the rule the second express did not arrive: %s" % [before]
	if before.loops.is_empty(): return "without the rule the second express no longer takes a loop: rework this test (%s)" % [before]
	var after := _pair(true, 2)
	if after.has("error"): return after.error
	if not after.done: return "the second express did not arrive: %s" % [after]
	if not after.loops.is_empty(): return "the second express ran through %s (without the rule: %s)" % [after.loops, before.loops]
	if after.seconds > before.seconds - 30.0: return "no time saved: %.0f s with the rule, %.0f s without" % [after.seconds, before.seconds]
	return true

## The rule never checks the follower: between stations it falls no lower than it
## does without the rule (the route is set before its braking distance from the home).
func test_the_follower_is_not_checked_by_waiting_for_the_main():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var before := _pair(false, 2)
	var after := _pair(true, 2)
	if before.has("error") or after.has("error"): return str(before.get("error", after.get("error", "")))
	if not before.done or not after.done: return "did not arrive: %s / %s" % [before, after]
	if after.slowest < before.slowest - .5: return "the second express fell to %.0f km/h on the way (without the rule: %.0f)" % [after.slowest * 3.6, before.slowest * 3.6]
	return true

## A wider gap (20 minutes): the entrance is prepared with the main already clear, so
## the rule has nothing to do and the run is the same with it and without.
func test_a_train_well_behind_runs_as_before():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var before := _pair(false, 20)
	var after := _pair(true, 20)
	if before.has("error") or after.has("error"): return str(before.get("error", after.get("error", "")))
	if not before.done or not after.done: return "did not arrive: %s / %s" % [before, after]
	if absf(before.seconds - after.seconds) > 1.0 or before.loops != after.loops: return "the run changed: %s / %s" % [before, after]
	return true
