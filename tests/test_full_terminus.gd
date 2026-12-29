extends RefCounted
## A terminus with every road in use (28 Dec 2026, Kollam on the fourth edition's trial day): rule
## ends_anywhere (no train is held to be passed by one that ends its run beside it) and rule own_lead
## (the rake comes out a little sooner to the road it is booked on).
const Starts := preload("res://tests/test_depot_starts.gd")
const Departs := preload("res://tests/test_overtake_departs.gd")
const DepotStarts := preload("res://sim/depot_starts.gd")
const Lifecycle := preload("res://sim/service_lifecycle.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Frames := preload("res://sim/line_frames.gd")

## L042 stands at Thiruvananthapuram North, double line beyond; M062 is running in behind it.
func _held_for(ends: bool, rule: bool) -> String:
	var f: Dictionary = Departs.new().fixture(0.0)
	var w: RailWorld = f.w; var o: Train = f.overtaker
	w.dispatch_holds.clear()
	w.dispatcher().rules.ends_anywhere = rule
	o.timetable.at_stop = false
	if ends: o.timetable.stops.resize(1)
	w.place_train(o, "TVP_P2", 100.0, -1)
	return Policy.conflict(w, f.held, Frames.by_code(w, "TVCN")).get("other", "")

func test_no_train_waits_on_double_line_to_be_passed_by_one_that_goes_no_further():
	if _held_for(true, false) != "M062": return "not held without the rule: rework this test"
	if _held_for(true, true) != "": return "held for a train that ends its run beside it"
	return true if _held_for(false, true) == "M062" else "not held for one that goes on"

## S1 is booked from platform 3 and three other platforms are taken, so two are free: fewer than the
## early lead asks for. `before`: how long before its departure it is asked, in seconds.
func _comes_out(before: float, rule: bool, change: Callable = func(_w): pass) -> String:
	var s := Starts.new()
	var w: RailWorld = s.world()
	w.dispatcher().rules.own_road = true; w.dispatcher().rules.own_lead = rule
	w.clock_start = 8.0 * 3600.0 - w.time # a whole ten seconds
	var n := 0
	for road in ["TVC_P1", "TVC_P2", "TVC_P4"]:
		var o := Train.new("O%d" % n, 180.0); n += 1
		w.place_train(o, road, 300.0, -1)
	var t: Train = s.service(w, "S1", "TVC_P3", -1, "TVCN_P1", before)
	change.call(w)
	Lifecycle.update(w)
	return t.timetable.stops[0].block if t.lifecycle == "active" else ""

func test_the_rake_comes_out_sooner_its_own_road_first():
	var lead := float(DepotStarts.leads(Starts.new().world(), ["TVC_DEPOT_RM_ROAD1"])[0])
	if _comes_out(lead + 100.0, false) != "": return "comes out without the rule: rework this test"
	if _comes_out(lead + DepotStarts.OWN_LEAD + 100.0, true) != "": return "comes out before its time"
	var road := _comes_out(lead + 100.0, true)
	if road != "TVC_P3": return "expected it on its way to platform 3, got '%s'" % road
	return true

func test_to_no_road_another_is_booked_on_first():
	var lead := float(DepotStarts.leads(Starts.new().world(), ["TVC_DEPOT_RM_ROAD1"])[0])
	# (Platforms 3 and 5 are the two that are free.)
	var road := _comes_out(lead + 100.0, true, func(w): w.place_train(Train.new("Z", 150.0), "TVC_P3", 300.0, -1))
	if road != "TVC_P5": return "its own road taken, expected it on its way to platform 5, got '%s'" % road
	# X, far away, is booked to call on platform 3 ten minutes before S1 leaves (its next call is elsewhere).
	var caller := func(w, minutes: float, also_5: bool):
		if also_5: Starts.new().service(w, "Y", "TVC_P5", -1, "TVCN_P1", lead + 50.0) # to start there just before S1
		var x: Train = Starts.new().service(w, "X", "KZK_P1", 1, "TVC_P3", 60.0)
		x.lifecycle = "active"; x.timetable.departure = w.clock_seconds() - 60.0
		x.timetable.at_stop = true
		x.timetable.stops[1].minutes_from_origin = (lead + 160.0) / 60.0 - minutes
		x.timetable.stops.insert(1, {block = "TVCN_P1", name = "TVCN_P1", direction = 1, s = 100.0, minutes_from_origin = 5.0, dwell_minutes = 1.0})
		x.timetable.actual_arrivals.append(-1.0); x.timetable.actual_departures.append(-1.0)
	road = _comes_out(lead + 100.0, true, caller.bind(10.0, false))
	if road != "TVC_P5": return "platform 3 booked by another first, expected platform 5, got '%s'" % road
	road = _comes_out(lead + 100.0, true, caller.bind(10.0, true))
	if road != "": return "comes out onto platform %s, both booked by others first" % road
	return true if _comes_out(lead + 100.0, true, caller.bind(-10.0, false)) == "TVC_P3" else "kept in for a train booked there after it has left"

## Rule near_call: platform 3 is the only free road, and X, at Kollam 65 km away, is to call on it next,
## `minutes` before S1 leaves.
func _road_kept(minutes: float, rule: bool) -> String:
	return _comes_out(1100.0, false, func(w):
		w.dispatcher().rules.near_call = rule
		w.place_train(Train.new("Z", 150.0), "TVC_P5", 300.0, -1)
		var x: Train = Starts.new().service(w, "X", "QLN_P1", 1, "TVC_P3", -60.0)
		x.lifecycle = "active"; x.timetable.at_stop = true
		x.timetable.stops[1].minutes_from_origin = (1100.0 + 60.0) / 60.0 - minutes)

func test_no_road_is_kept_for_a_train_far_away_that_is_booked_there_later():
	if _road_kept(-20.0, false) != "": return "not kept without the rule: rework this test"
	var road := _road_kept(-20.0, true)
	if road != "TVC_P3": return "expected it on its way to platform 3, got '%s'" % road
	return true if _road_kept(5.0, true) == "" else "takes a road another is booked on before it leaves"
