extends RefCounted
## The Cherthala wait (delayed day with the spread dispatcher cycle, 1 Dec 2026),
## as replayed with tools/replay_day_window.gd. M064, a northbound express, stood
## at Cherthala road 1 under an advisory hold "until V006 overtakes". Roads 2 and
## 3 were occupied (M009, L078), so V006, coming up from Tiruvizha, had no road
## to be received on and could not arrive to overtake anyone; M064 kept its hold
## while L078 beside it was let go first, and stood 63 minutes.
## Rule `overtake_road`: no overtake hold while the overtaker, still on its way,
## has no road to be received on at that station.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Policy := preload("res://sim/priority_dispatch.gd")

func fixture(with_m009: bool = true) -> Dictionary:
	var w := Kerala.build_traffic()
	w.dispatcher().future_clearances.enabled = false
	w.trains.clear()
	var station: Dictionary = w.stations.filter(func(s): return s.code == "SRTL")[0]
	var held := _train(w, "M064", 60, "SRTL_P1")
	_train(w, "L078", 30, "SRTL_P3")
	if with_m009: _train(w, "M009", 60, "SRTL_P2", 1)
	# The overtaker, northbound on the single line from Tiruvizha, short of the home.
	var approach := ""
	for id: String in w.graph.edges:
		if id.begins_with("SRTL_TRVZ_M") and w.single_line_sections.has(id) and (approach.is_empty() or w.graph.edges[id].chainage_start < w.graph.edges[approach].chainage_start): approach = id
	var overtaker := Train.new("V006", 180.0)
	overtaker.dispatch_priority = 90; overtaker.automatic = true
	w.place_train(overtaker, approach, overtaker.length + 150.0, -1)
	w.dispatch_holds["M064"] = {other="V006", station="SRTL", chainage=station.s, kind="overtake", direction=-1, created=w.time, window=240.0}
	return {w=w, station=station, held=held, overtaker=overtaker}

func _train(w: RailWorld, id: String, priority: int, road: String, direction: int = -1) -> Train:
	var t := Train.new(id, 180.0)
	t.dispatch_priority = priority; t.automatic = true
	var length: float = w.graph.edges[road].length
	w.place_train(t, road, 80.0 if direction == -1 else length - 80.0, direction)
	return t

func test_a_full_station_has_no_road_for_the_overtaker():
	var f := fixture(); var w: RailWorld = f.w
	if Policy.overtaker_has_road(w, f.overtaker, f.station, "SRTL_P1"): return "A road was found at a station with every road occupied"
	return true

func test_the_hold_is_dropped_when_the_overtaker_cannot_be_received():
	var f := fixture(); var w: RailWorld = f.w
	Policy.update(w)
	if w.dispatch_holds.has("M064"): return "M064 is still held for an overtake that cannot happen"
	return true

func test_the_hold_stays_while_a_road_is_free():
	var f := fixture(false); var w: RailWorld = f.w
	if not Policy.overtaker_has_road(w, f.overtaker, f.station, "SRTL_P1"): return "Road 2 is free but was not offered to the overtaker"
	# Whatever the rest of the policy decides here, this rule must not change it.
	var off := fixture(false); off.w.dispatcher().rules.overtake_road = false
	Policy.update(w); Policy.update(off.w)
	if w.dispatch_holds.has("M064") != off.w.dispatch_holds.has("M064"): return "The rule changed a hold whose overtaker has a road"
	return true

func test_an_overtaker_already_in_the_station_keeps_the_hold():
	var f := fixture(); var w: RailWorld = f.w
	var off := fixture(); off.w.dispatcher().rules.overtake_road = false
	w.dispatch_holds["M064"].arrived = true; off.w.dispatch_holds["M064"].arrived = true
	Policy.update(w); Policy.update(off.w)
	if w.dispatch_holds.has("M064") != off.w.dispatch_holds.has("M064"): return "The rule dropped a hold for an overtake already in progress"
	return true

func test_the_rule_can_be_switched_off():
	var f := fixture(); var w: RailWorld = f.w
	var on := fixture()
	w.dispatcher().rules.overtake_road = false
	Policy.update(w); Policy.update(on.w)
	if not w.dispatch_holds.has("M064"): return "Fixture is not held by anything but this rule: nothing to switch off"
	if on.w.dispatch_holds.has("M064"): return "Rule on did not drop the hold"
	return true
