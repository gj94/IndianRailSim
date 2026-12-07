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
