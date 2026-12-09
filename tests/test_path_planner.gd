extends RefCounted
## Offline path planner for the Coastal Overtakes day (tools/timetables).
const Planner := preload("res://tools/timetables/path_planner.gd")

# Five stations 10 km apart; B and D have a loop (two roads each way).
func _line(single: bool) -> Planner:
	var stations := []
	for i in 5:
		var loop := i in [1, 3] or i in [0, 4]
		var n := 2 if loop else 1
		stations.append({code="ABCDE"[i], s=i * 10000.0, roads={1:n, -1:n}, faces={1:1, -1:1}, loops={1:n - 1, -1:n - 1}, total=n})
	return Planner.new(stations, [single, single, single, single], [20.0, 20.0, 20.0, 20.0])

func _train(id: String, direction: int, departure: float, stopping: bool, priority: int) -> Dictionary:
	var calls := []
	var order := [0, 1, 2, 3, 4] if direction > 0 else [4, 3, 2, 1, 0]
	for i in order:
		if stopping or i in [0, 4]:calls.append({station=i, s=i * 10000.0, dwell=60.0, boundary=""})
	return {id=id, direction=direction, priority=priority, departure=departure, fixed=true, calls=calls, accel_s=30.0, decel_s=30.0}

func test_slower_train_is_booked_into_a_loop_for_a_faster_follower():
	var p := _line(false)
	p.add(_train("EXP", 1, 900.0, false, 75))
	var local := p.add(_train("LOC", 1, 600.0, true, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	var passes := p.overtakes()
	if passes.size() != 1 or passes[0].passer != "EXP" or passes[0].passed != "LOC":return "Expected one EXP>LOC pass, got " + str(passes)
	if not passes[0].station in ["B", "D"]:return "Pass must be at a loop, not " + passes[0].station
	var held := 0.0
	for k in local.holds:held += local.holds[k]
	return held > 0.0

func test_opposing_trains_cross_only_at_a_crossing_station():
	var p := _line(true)
	var a := p.add(_train("UP", 1, 600.0, false, 75))
	var b := p.add(_train("DN", -1, 600.0, true, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	# Their single-line block occupations must not overlap.
	var mine: Array = p._blocks(b.nodes, b)
	var theirs: Array = p._blocks(a.nodes, a)
	for x in mine:
		for y in theirs:
			if x.lo < y.hi and y.lo < x.hi and x.start < y.end and y.start < x.end:return "Overlapping single-line blocks"
	return not b.holds.is_empty() or b.start_shift > 0.0

func test_an_earlier_planned_train_is_never_moved():
	var p := _line(false)
	var first := p.add(_train("EXP", 1, 900.0, false, 75))
	var before: Array = first.dep.duplicate()
	p.add(_train("LOC", 1, 600.0, true, 30))
	return first.dep == before and first.holds.is_empty()

## The single legs the station model does not carry (separate_legs, the new day's
## Ernakulam Jn-D cabin leg): a train running in over the leg to end its journey
## is booked to stand at its last call before it until the train booked out over
## the leg at the same time has cleared it. Nothing else moves.
func test_single_leg_holds_the_terminating_train_for_the_one_running_out():
	var p := _line(false)
	p.legs = [[0, 1]]
	var out := p.add(_train("OUT", 1, 2000.0, false, 75))
	var into := p.add(_train("IN", -1, 600.0, true, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	var before_out: Array = out.dep.duplicate()
	var before_in: Array = into.arr.duplicate()
	if not p._legs_meet(p._leg_uses(out.nodes, out)[0], p._leg_uses(into.nodes, into)[0]):return "The two are not booked over the leg together: rework this test"
	var booked := p.separate_legs()
	if booked.size() != 1 or booked[0].train != "IN" or booked[0].at != "B" or booked[0].other != "OUT":return "Expected IN to stand at B for OUT, got " + str(booked)
	if out.dep != before_out or not out.holds.is_empty():return "The train running out was moved"
	var a: Dictionary = p._leg_uses(out.nodes, out)[0]
	var b: Dictionary = p._leg_uses(into.nodes, into)[0]
	if p._legs_meet(a, b):return "Still booked over the leg together"
	if b.start < a.end + Planner.LEG_MARGIN:return "IN leaves B %.0f s after OUT reaches it" % (b.start - a.end)
	# Only its times from B on moved.
	for i in 3:
		if into.arr[i] != before_in[i]:return "IN moved before B"
	if into.arr[-1] <= before_in[-1]:return "IN's last arrival did not move"
	return p.legs_left.is_empty()

## A train that runs on beyond the leg's station is not held (its whole path
## would move): the pair stays as booked and is listed.
func test_single_leg_leaves_a_through_train_alone():
	var p := _line(false)
	p.legs = [[1, 2]]
	var out := p.add(_train("OUT", 1, 1500.0, false, 75))
	var into := p.add(_train("IN", -1, 600.0, true, 30))
	var before: Array = into.dep.duplicate()
	if not p._legs_meet(p._leg_uses(out.nodes, out)[0], p._leg_uses(into.nodes, into)[0]):return "The two are not booked over the leg together: rework this test"
	if not p.separate_legs().is_empty():return "A through train was held"
	if into.dep != before:return "IN moved"
	return p.legs_left.size() == 1 and p.legs_left[0].into == "IN" and p.legs_left[0].out == "OUT"

## The refuge road (path_planner.gd refuge_road): a double line where `poor` has no
## loop long enough for a 400 m train, only the other line's main, and the other
## loop station a loop on its own side.
func _refuge_line(poor: int) -> Planner:
	var p := _line(false)
	for i in p.stations.size():
		var short := i == poor
		var r := {"double": true}
		for d in [1, -1]:r[d] = {loop=0.0 if short else 600.0, own_loop=0.0 if short else 600.0, other_main=600.0}
		p.stations[i].refuge = r
	p.refuge_road = true
	return p

func _long(t: Dictionary) -> Dictionary:
	t.length = 400.0
	return t

## Where the local is passed without the rule (B or D) and its stand there.
func _baseline_pass() -> Dictionary:
	var p := _line(false)
	p.add(_train("EXP", 1, 900.0, false, 75))
	var local := p.add(_train("LOC", 1, 600.0, true, 30))
	var passes := p.overtakes()
	if passes.size() != 1:return {}
	var station: int = "ABCDE".find(passes[0].station)
	var i: int = local.index[station]
	return {station=station, from=local.arr[i], to=local.dep[i]}

## A non-stop opposing train timed to be at `station` at `time`.
func _opposing(p: Planner, station: int, time: float) -> Dictionary:
	var t := _long(_train("OPP", -1, 0.0, false, 75))
	var nodes: Array = p._nodes(t)
	var free: Dictionary = p._times(t, nodes, {}, 0.0)
	t.departure = time - free.arr[p._index_of(nodes, station)]
	return t

func test_refuge_road_moves_the_overtake_away_from_a_main_the_other_line_needs():
	var base := _baseline_pass()
	if base.is_empty():return "No single pass without the rule: rework this test"
	var p := _refuge_line(base.station)
	p.add(_opposing(p, base.station, (base.from + base.to) * .5))
	p.add(_long(_train("EXP", 1, 900.0, false, 75)))
	p.add(_long(_train("LOC", 1, 600.0, true, 30)))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	# Passed elsewhere, or held at its start until EXP has gone: not here.
	for o in p.overtakes():
		if o.station == "ABCDE"[base.station]:return "Still passed at " + o.station + " with OPP due"
	return p.refuges.is_empty()

func test_refuge_road_books_a_clear_stand_and_holds_a_later_opposing_train():
	var base := _baseline_pass()
	if base.is_empty():return "No single pass without the rule: rework this test"
	var p := _refuge_line(base.station)
	p.add(_long(_train("EXP", 1, 900.0, false, 75)))
	var local := p.add(_long(_train("LOC", 1, 600.0, true, 30)))
	if p.refuges.size() != 1 or p.refuges[0].station != base.station or p.refuges[0].train != "LOC":return "Expected LOC's stand recorded, got " + str(p.refuges)
	if not local.nodes[local.index[base.station]].get("refuge_clear", false):return "Stand not marked clear"
	var before: Array = local.dep.duplicate()
	var opp := p.add(_opposing(p, base.station, (base.from + base.to) * .5))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	if local.dep != before:return "LOC moved"
	var j: int = opp.index[base.station]
	var r: Dictionary = p.refuges[0]
	if opp.arr[j] < r.to + Planner.REFUGE_MARGIN and opp.arr[j] + 30.0 > r.from - Planner.REFUGE_MARGIN:return "OPP still runs through during the stand"
	return opp.holds.size() + int(opp.start_shift > 0.0) > 0

func test_refuge_road_off_changes_nothing():
	var a := _line(false)
	var b := _refuge_line(1)
	b.refuge_road = false
	for p in [a, b]:
		p.add(_long(_train("EXP", 1, 900.0, false, 75)))
		p.add(_long(_train("LOC", 1, 600.0, true, 30)))
	return a.planned[1].dep == b.planned[1].dep and b.refuges.is_empty()

## The single legs read from the layout (kerala_overtakes.layout_legs): a two-way
## single section between stations that are not neighbours and not a junction
## section already booked as single; never a one-way section or a neighbour pair.
func test_single_legs_are_read_from_the_layout():
	var Gen := load("res://tools/timetables/kerala_overtakes.gd")
	var stations := []
	for code in ["A", "B", "C", "D", "J"]:stations.append({code=code})
	var sections := [
		{a="A", b="B", tracks=1}, # neighbours: the station model's own single line
		{a="B", b="J", tracks=1}, # a leg
		{a="B", b="J", tracks=1, one_way=true}, # a one-way section beside it
		{a="C", b="J", tracks=2}, # double
		{a="A", b="J", tracks=1}] # a junction section the planner books (pair_single)
	var w := {stations=stations, scenery={route={sections=sections}}}
	var legs: Array = Gen.layout_legs(w, {"0|4": true})
	return legs == [["B", "J"]]

## Without legs the step does nothing, and trains the same way over a leg are
## left to the headway rules.
func test_single_leg_step_is_for_opposing_trains_only():
	var p := _line(false)
	p.add(_train("EXP", 1, 900.0, false, 75))
	if not p.separate_legs().is_empty():return "A stand booked with no legs"
	p.legs = [[0, 1]]
	var local := p.add(_train("LOC", 1, 600.0, true, 30))
	var before: Array = local.dep.duplicate()
	return p.separate_legs().is_empty() and local.dep == before and p.legs_left.is_empty()

## Running times from physics (path_planner.gd `booker`): a stand-in booker gives a
## run 100 s a station, 50 s more for each end it stops at, and half a second over,
## and says which runs it was asked for.
class FlatBooker:
	extends RefCounted
	var asked: Array = []
	var refuse := false
	func booked(_t, _key: String, stations: Array, stop_a: bool, stop_b: bool, _clock: float) -> Array:
		# Once for each run (the planner asks again for each departure it tries).
		if not asked.has([stations, stop_a, stop_b]):asked.append([stations.duplicate(), stop_a, stop_b])
		if refuse:return []
		var out := [0.0]
		for k in range(1, stations.size()):out.append(k * 100.0 + (50.0 if stop_a else 0.0) + (50.0 if stop_b and k == stations.size() - 1 else 0.0) + .5)
		return out
	## One block signal halfway between each two stations: sighted 20 s before the
	## head passes it, its block cleared (the tail past the next signal) `clear` s after.
	var clear := 300.0
	func signals(t, key: String, stations: Array, stop_a: bool, stop_b: bool, clock: float) -> Array:
		var at := booked(t, key, stations, stop_a, stop_b, clock)
		var out := []
		for k in range(1, stations.size()):
			var head: float = (float(at[k - 1]) + float(at[k])) * .5
			out.append(["%d>%d" % [stations[k - 1], stations[k]], head, head - 20.0, head + clear, k - 1])
		return out

func _booked(t: Dictionary) -> Dictionary:
	t.sim = Train.new(t.id, 1.0)
	t.sim_key = t.id
	return t

## A stopping train is timed stop to stop by the booker, each time rounded up to
## the planner's step (200.5 s -> 204 s), its dwells as booked.
func test_booker_times_each_run_from_stop_to_stop():
	var p := _line(false)
	var b := FlatBooker.new()
	p.booker = b
	var local := p.add(_booked(_train("LOC", 1, 600.0, true, 30)))
	if b.asked.size() != 4 or b.asked.any(func(x): return x[0].size() != 2 or not x[1] or not x[2]):return "Expected four stop-to-stop runs, got " + str(b.asked)
	for i in range(1, 5):
		if local.arr[i] != local.dep[i - 1] + 204.0:return "Run %d booked %.1f s" % [i, local.arr[i] - local.dep[i - 1]]
		if i < 4 and local.dep[i] != local.arr[i] + 60.0:return "Dwell at %d is %.1f s" % [i, local.dep[i] - local.arr[i]]
	return local.dep[0] == 600.0

## A train that runs through is one run, its stations passed timed on the way.
func test_booker_times_the_stations_passed_within_the_run():
	var p := _line(false)
	var b := FlatBooker.new()
	p.booker = b
	var express := p.add(_booked(_train("EXP", 1, 900.0, false, 75)))
	if b.asked.size() != 1 or b.asked[0][0] != [0, 1, 2, 3, 4]:return "Expected one run over all five, got " + str(b.asked)
	# 150.5, 250.5, 350.5 and 500.5 s, rounded up to 6 s.
	var want := [156.0, 252.0, 354.0, 504.0]
	for i in range(1, 5):
		if express.arr[i] != 900.0 + want[i - 1]:return "Station %d at +%.1f s" % [i, express.arr[i] - 900.0]
		if i < 4 and express.dep[i] != express.arr[i]:return "It stands at a station it passes"
	return true

## A run the booker cannot route is timed as before, leg by leg; without a booker,
## or for a train that carries no `sim`, nothing changes.
func test_booker_leaves_what_it_cannot_route_to_the_old_timing():
	var old := _line(false)
	var plain := old.add(_train("LOC", 1, 600.0, true, 30))
	var p := _line(false)
	var b := FlatBooker.new()
	b.refuse = true
	p.booker = b
	var refused := p.add(_booked(_train("LOC", 1, 600.0, true, 30)))
	for i in 5:
		# Each leg rounded up to the step: at most 6 s a leg later.
		if refused.arr[i] < plain.arr[i] - .001 or refused.arr[i] > plain.arr[i] + 6.0 * i + .001:return "Station %d: %.1f against %.1f" % [i, refused.arr[i], plain.arr[i]]
	var q := _line(false)
	q.booker = FlatBooker.new()
	var unbooked := q.add(_train("LOC", 1, 600.0, true, 30))
	return unbooked.arr == plain.arr and unbooked.dep == plain.dep and q.booker.asked.is_empty()

## Block signals (signal_headway): a train following another is held until it sights
## each signal only after the one ahead has cleared the block beyond it, here 320 s
## behind where the stations' HEADWAY asks 180 s; held once, at its start, with no
## technical halt where it runs through.
func test_signal_headway_keeps_a_follower_off_restrictive_signals():
	for once in [false, true]:
		var p := _line(false)
		p.booker = FlatBooker.new()
		p.signal_headway = true
		p.hold_once = once
		var lead := p.add(_booked(_train("LEAD", 1, 600.0, false, 75)))
		var follow := p.add(_booked(_train("FOLLOW", 1, 700.0, false, 75)))
		if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
		for x: Array in follow.signals:
			var o: Array = lead.signal_of[x[0]]
			if float(x[2]) < float(o[3]):return "FOLLOW sights %s %.0f s before LEAD has cleared it" % [x[0], float(o[3]) - float(x[2])]
		if follow.nodes.any(func(n): return n.get("technical", false)):return "A technical halt for a signal"
		if follow.holds.size() != 0 or follow.start_shift < 180.0:return "Expected one later start, got holds %s and a shift of %.0f s" % [follow.holds, follow.start_shift]
	# Off: only the stations' headway.
	var q := _line(false)
	q.booker = FlatBooker.new()
	q.add(_booked(_train("LEAD", 1, 600.0, false, 75)))
	var plain := q.add(_booked(_train("FOLLOW", 1, 700.0, false, 75)))
	return plain.dep[0] - 600.0 < 320.0

## hold_once: a train held for one ahead at a station is held once for the rest of
## their common way, at its last call before the conflict.
func test_hold_once_books_one_hold_at_a_call():
	var p := _line(false)
	p.hold_once = true
	var lead := p.add(_train("LEAD", 1, 600.0, true, 30))
	var follow := p.add(_train("FOLLOW", 1, 700.0, true, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	for i in follow.nodes.size():
		var j: int = lead.index[follow.nodes[i].station]
		if follow.arr[i] - lead.arr[j] < Planner.HEADWAY - .001:return "FOLLOW %.0f s behind at %d" % [follow.arr[i] - lead.arr[j], i]
	return follow.holds.size() + int(follow.start_shift > 0.0) == 1 and not follow.nodes.any(func(n): return n.get("technical", false))

## leg_margin_out: where the train running in cannot stand before the leg (it does
## not call there), the one running out starts later, from the leg's station, once
## the other is in and leg_margin_out has passed. Nothing else moves.
func test_single_leg_starter_waits_for_the_train_running_in():
	var p := _line(false)
	p.legs = [[0, 1]]
	p.leg_margin_out = 120.0
	var out := p.add(_train("OUT", 1, 2400.0, false, 75))
	var into := p.add(_train("IN", -1, 600.0, false, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	var before: Array = into.arr.duplicate()
	if not p._legs_meet(p._leg_uses(out.nodes, out)[0], p._leg_uses(into.nodes, into)[0]):return "The two are not booked over the leg together: rework this test"
	var booked := p.separate_legs()
	if booked.size() != 1 or booked[0].train != "OUT" or booked[0].kind != "leg_start" or booked[0].other != "IN":return "Expected OUT to start later for IN, got " + str(booked)
	if into.arr != before:return "IN was moved"
	if out.dep[0] < into.arr[-1] + 120.0:return "OUT leaves %.0f s after IN is in" % (out.dep[0] - into.arr[-1])
	return p.legs_left.is_empty()

## The booker in mode "floor": its times are only a floor under the planner's own. A
## run the planner books slower keeps its time; a run it books faster than the floor
## is lengthened to it, and what follows moves by as much.
class FloorBooker:
	extends RefCounted
	var mode := "floor"
	var per_run := 0.0
	func booked(_t, _key: String, stations: Array, _stop_a: bool, _stop_b: bool, _clock: float) -> Array:
		var out := [0.0]
		for k in range(1, stations.size()):out.append(per_run * k / (stations.size() - 1))
		return out

func test_floor_booker_lengthens_only_runs_booked_too_fast():
	var plain := _line(false).add(_train("LOC", 1, 600.0, true, 30))
	var p := _line(false)
	var b := FloorBooker.new()
	b.per_run = 100.0
	p.booker = b
	var kept := p.add(_booked(_train("LOC", 1, 600.0, true, 30)))
	if kept.arr != plain.arr or kept.dep != plain.dep:return "A floor under every run changed the times"
	var q := _line(false)
	var c := FloorBooker.new()
	c.per_run = (plain.arr[1] - plain.dep[0]) + 100.0
	q.booker = c
	var longer := q.add(_booked(_train("LOC", 1, 600.0, true, 30)))
	for i in range(1, 5):
		if longer.arr[i] - longer.dep[i - 1] < c.per_run - .001:return "Run %d still booked %.1f s" % [i, longer.arr[i] - longer.dep[i - 1]]
	return longer.arr[1] - longer.dep[0] == Planner._step_up(c.per_run)

## dispatch_loops: a train is passed only at a station the dispatcher treats as a loop
## (pass_loop). Without the rule LOC is passed at B; with it B is passed by, and LOC
## is passed at D or starts behind EXP.
func test_dispatch_loops_books_the_overtake_where_the_dispatcher_makes_it():
	for on in [false, true]:
		var p := _line(false)
		p.stations[1].pass_loop = false
		p.dispatch_loops = on
		p.add(_train("EXP", 1, 900.0, false, 75))
		p.add(_train("LOC", 1, 600.0, true, 30))
		if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
		var at: Array = p.overtakes().map(func(x):return x.station)
		if not on and at != ["B"]:return "Without the rule the pass is at B (rework this test), got " + str(at)
		if on and "B" in at:return "With the rule LOC is passed at B"
	return true

## ahead_margin: a slower train running ahead of a higher-ranked one keeps the
## clearance plus the margin at every station where it is ahead.
func test_ahead_margin_keeps_a_slower_train_further_ahead():
	var p := _line(false)
	p.ahead_margin = 240.0
	var exp := p.add(_train("EXP", 1, 900.0, false, 75))
	var local := p.add(_train("LOC", 1, 600.0, true, 30))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	for i in range(1, local.nodes.size()):
		var j: int = exp.index[local.nodes[i].station]
		if local.dep[i] < exp.dep[j] and exp.arr[j] - local.arr[i] < Planner.HEADWAY + 240.0 - .001:return "LOC only %.0f s ahead at %d" % [exp.arr[j] - local.arr[i], i]
	return true

## caught_start: a train caught by a faster one that joins its way after its start,
## before any station where it could be passed, starts later, behind it, instead of
## being left unresolved.
func test_caught_start_starts_a_train_behind_one_joining_its_way():
	for on in [false, true]:
		var p := _line(false)
		p.caught_start = on
		var exp := {id="EXP", direction=1, priority=75, departure=1250.0, fixed=true, calls=[{station=2, s=20000.0, dwell=0.0, boundary=""}, {station=4, s=40000.0, dwell=0.0, boundary=""}], accel_s=30.0, decel_s=30.0}
		var e := p.add(exp)
		var request := _train("LOC", 1, 0.0, true, 30)
		request.slots = [0]
		var local := p.add(request)
		if not on:
			if p.unresolved.is_empty():return "Without the rule LOC is resolved (rework this test)"
			continue
		if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
		if local.start_shift <= 0.0:return "LOC does not start later"
		if local.arr[2] < e.dep[0] + Planner.HEADWAY - .001:return "LOC at C %.0f s after EXP left" % (local.arr[2] - e.dep[0])
	return true
## crossing_margin: opposing trains on a single-line block are kept that far apart (60 s
## by default, as before).
func test_crossing_margin_keeps_opposing_trains_apart_on_a_block():
	for margin in [60.0, 300.0]:
		var p := _line(true)
		p.crossing_margin = margin
		var a := p.add(_train("UP", 1, 600.0, false, 75))
		var b := p.add(_train("DN", -1, 600.0, true, 30))
		if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
		for x in p._blocks(b.nodes, b):
			for y in p._blocks(a.nodes, a):
				if x.lo < y.hi and y.lo < x.hi and x.start < y.end + margin and y.start < x.end + margin:return "Blocks %.0f s apart with a margin of %.0f" % [maxf(x.start - y.end, y.start - x.end), margin]
	return true

## single_stand_cap: a crossing wait longer than the cap is not booked at a station on
## the single line; a train that began on the single line starts later instead.
func test_single_stand_cap_moves_a_long_crossing_wait_to_the_start():
	var plain := _line(true)
	plain.add(_train("UP", 1, 600.0, false, 75))
	var dn: Dictionary = _train("DN", -1, 600.0, true, 30)
	dn.fixed = false
	var held := plain.add(dn)
	var waited := 0.0
	for k in held.holds:waited += held.holds[k]
	if waited < 60.0:return "No crossing wait to move: rework this test"
	var p := _line(true)
	p.single_stand_cap = 30.0
	p.add(_train("UP", 1, 600.0, false, 75))
	var moved := p.add(dn.duplicate(true))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	for k in moved.holds:
		if k > 0 and moved.holds[k] > 30.0:return "Still %.0f s at node %d" % [moved.holds[k], k]
	return moved.start_shift > 0.0

## shared_run_holds: the hold for a train that catches this one is looked for only back
## along the way both run together up to the conflict. OTHER runs A, then by another
## way to D and E; caught at D (no loop there), LOC was held at its start A, where the
## two were last together before their ways parted.
func test_shared_run_holds_stop_where_the_ways_part():
	for on in [false, true]:
		var p := _line(false)
		p.stations[3].loops = {1: 0, -1: 0}
		p.shared_run_holds = on
		var other := {id="OTHER", direction=1, priority=75, departure=700.0, fixed=true, slots=[0],
			calls=[{station=0, s=0.0, dwell=0.0, boundary=""}, {station=4, s=40000.0, dwell=0.0, boundary=""}],
			path=[{station=0, s=0.0}, {station=3, s=30000.0}, {station=4, s=40000.0}], accel_s=30.0, decel_s=30.0}
		p.add(other)
		var request := _train("LOC", 1, 600.0, true, 30)
		var nodes: Array = p._nodes(request)
		var plan: Dictionary = p._times(request, nodes, {}, 0.0)
		var at: int = p._hold_node(request, nodes, plan, {kind="caught", node=3, other="OTHER", delay=0.0})
		if not on and at != 0:return "Without the rule the hold is at the start (rework this test), got %d" % at
		if on and at >= 0:return "With the rule no hold before the ways part, got node %d" % at
	return true

## Caps by kind of station (cap_loop here): no stand at a call longer than the cap where
## an earlier place (or a later start) can take the wait; without the cap the wait is
## booked in one stand.
func test_stand_cap_moves_a_long_wait_to_an_earlier_place():
	var plain := _line(false)
	plain.add(_train("E1", 1, 800.0, false, 75))
	plain.add(_train("E2", 1, 1000.0, false, 75))
	var request := _train("LOC", 1, 600.0, true, 30)
	request.slots = [0]
	request.fixed = false
	var one: Dictionary = plain.add(request.duplicate(true))
	var longest := 0.0
	for k in one.holds:longest = maxf(longest, one.holds[k])
	if longest + 60.0 <= 420.0:return "The wait without a cap is only %.0f s (rework this test)" % longest
	var p := _line(false)
	p.cap_loop = 420.0
	p.add(_train("E1", 1, 800.0, false, 75))
	p.add(_train("E2", 1, 1000.0, false, 75))
	var capped: Dictionary = p.add(request.duplicate(true))
	if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
	for k in capped.holds:
		if int(k) > 0 and float(capped.holds[k]) + 60.0 > 420.0 + 1.0:return "A stand of %.0f s at node %d" % [capped.holds[k] + 60.0, k]
	return true

## cap_retime: a train with a fixed departure still booked over a cap (stand_caps) is
## tried a little earlier or later, and leaves where its waits beyond the caps are least.
func test_cap_retime_moves_a_departure_to_keep_within_the_caps():
	var excess := []
	for on in [false, true]:
		var p := _line(false)
		p.stand_caps = {"loop": [5, 5, 5]}
		p.cap_retime = on
		p.cap_tolerance = 3600.0
		p.cap_start = 0.0
		p.add(_train("E1", 1, 800.0, false, 75))
		p.add(_train("E2", 1, 1000.0, false, 75))
		var request := _train("LOC", 1, 600.0, true, 30)
		request.slots = [0]
		request.fixed = false
		var local := p.add(request)
		if not p.unresolved.is_empty():return "Unresolved: " + str(p.unresolved)
		var e := 0.0
		for k in local.holds:
			if int(k) > 0:e += maxf(0.0, float(local.holds[k]) - 300.0)
		excess.append(e)
		if on and e < excess[0] and local.slot == 0.0:return "Less beyond the caps without a move"
	if excess[0] <= 0.0:return "Nothing over the cap without the rule (rework this test)"
	return excess[1] < excess[0]

## cap_journey: a journey's third and later holds over 10 min count against the caps
## (_cap_excess), its two longest do not.
func test_cap_journey_counts_a_third_long_hold():
	var p := _line(false)
	p.stand_caps = {"loop": [60, 60, 60]}
	var attempt := {holds={1: 900.0, 2: 700.0, 3: 800.0}, nodes=[{station=0}, {station=1}, {station=2}, {station=3}, {station=4}]}
	var train := {priority=30}
	if p._cap_excess(train, attempt) != 0.0:return "Counted without the rule"
	p.cap_journey = true
	return is_equal_approx(p._cap_excess(train, attempt), 100.0)
