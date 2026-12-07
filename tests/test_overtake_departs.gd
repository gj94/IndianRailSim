extends RefCounted
## Thiruvananthapuram North on the shipped day (R85, 17:37): L042, a northbound
## passenger train, finished its call on road 2, the up main, and was held "until
## M062 overtakes". M062 stood on road 3 for a booked 13-minute call, so L042
## waited 13 minutes on the main, and V008 coming through found it blocked.
## Rule `overtake_departs`: the hold is judged by when the overtaker leaves.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Timetable := preload("res://sim/timetable.gd")

func fixture(m062_waits: float) -> Dictionary:
	var w := Kerala.build_traffic()
	w.dispatcher().future_clearances.enabled = false
	w.trains.clear()
	var station: Dictionary = w.stations.filter(func(s): return s.code == "TVCN")[0]
	var held := _train(w, "L042", 30, "TVCN_P2", -10.0)
	var overtaker := _train(w, "M062", 55, "TVCN_P3", m062_waits)
	w.dispatch_holds["L042"] = {other="M062", station="TVCN", chainage=station.s, kind="overtake", direction=held.path[0].dir, created=w.time, window=240.0, arrived=true}
	return {w=w, held=held, overtaker=overtaker}

## A northbound train standing at its call on `road`, free to leave `leaves_in`
## seconds from now, calling next at Kazhakuttam.
func _train(w: RailWorld, id: String, priority: int, road: String, leaves_in: float) -> Train:
	var t := Train.new(id, 180.0)
	t.dispatch_priority = priority; t.automatic = true
	var e: Dictionary = w.graph.edges[road]
	var dir: int = -1 if float(e.chainage_end) > float(e.chainage_start) else 1
	w.place_train(t, road, 80.0 if dir == -1 else float(e.length) - 80.0, dir)
	var tt := Timetable.new()
	tt.departure = w.clock_seconds() + leaves_in
	tt.stops = [{block=road, name=road, direction=dir, s=t.head_s, minutes_from_origin=0.0, dwell_minutes=0.0},
		{block="KZK_P2", name="Kazhakuttam", direction=dir, s=200.0, minutes_from_origin=9.0, dwell_minutes=1.0},
		{block="ERS_P1", name="Ernakulam", direction=dir, s=10.0, minutes_from_origin=240.0, dwell_minutes=0.0}]
	tt.index = 0; tt.at_stop = true
	t.timetable = tt
	return t

func test_a_parked_overtaker_does_not_keep_the_held_train():
	var f := fixture(780.0); var w: RailWorld = f.w
	Policy.update(w)
	if w.dispatch_holds.get("L042", {}).get("other", "") == "M062": return "L042 is still held for M062, which stands here 13 more minutes"
	return true

func test_the_rule_off_keeps_the_old_hold():
	var f := fixture(780.0); var w: RailWorld = f.w
	w.dispatcher().rules.overtake_departs = false
	Policy.update(w)
	if w.dispatch_holds.get("L042", {}).get("other", "") != "M062": return "Fixture is not held by anything but this rule: nothing to switch off"
	return true

func test_an_overtaker_about_to_leave_keeps_the_hold():
	var f := fixture(60.0); var w: RailWorld = f.w
	var off := fixture(60.0); off.w.dispatcher().rules.overtake_departs = false
	Policy.update(w); Policy.update(off.w)
	if w.dispatch_holds.has("L042") != off.w.dispatch_holds.has("L042"): return "The rule changed a hold whose overtaker leaves within a minute"
	return true

func test_dwell_left_reads_the_call_being_made():
	var f := fixture(780.0); var w: RailWorld = f.w
	var st: Dictionary = w.stations.filter(func(s): return s.code == "TVCN")[0]
	var left := Policy.dwell_left(w, f.overtaker, st)
	if absf(left - 780.0) > 1.0: return "dwell_left %.1f, expected 780" % left
	if Policy.dwell_left(w, f.overtaker, w.stations.filter(func(s): return s.code == "KZK")[0]) != 60.0: return "Booked dwell at the next call not read"
	return true
