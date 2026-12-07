extends RefCounted
## Cherthala and Vayalar on the K1 +10 min day (R85 with the spread dispatcher
## cycle, replayed with tools/replay_day_window.gd). Vayalar (two roads) held
## L057, southbound; M009, southbound too, was let into Vayalar's last road while
## Cherthala (three roads) held M064 and L078, both northbound for Vayalar, and
## L071 was on the single line coming into Cherthala's last road. Both stations
## were then full of trains waiting for each other, from 15:36 until L071's
## booked dwell ended at 15:48; L078 waited 51.8 minutes in all.
## Rule `mutual_lock` (dispatch_planner._fills_both_ends): M009 waits at Turavur,
## unless a train at the far station leaves the other way within three minutes.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Timetable := preload("res://sim/timetable.gd")

func fixture(l071: bool = true, l057_north: bool = false, l071_leaves: float = 840.0) -> Dictionary:
	var w := Kerala.build_traffic()
	w.dispatcher().future_clearances.enabled = false
	w.trains.clear()
	var vayalar: Dictionary = w.stations.filter(func(s): return s.code == "VAY")[0]
	_train(w, "L057", 30, "VAY_P1", -1 if l057_north else 1)
	_train(w, "M064", 60, "SRTL_P1", -1)
	_train(w, "L078", 30, "SRTL_P3", -1)
	if l071: _train(w, "L071", 30, "SRTL_P2", 1, l071_leaves)
	var m009 := _train(w, "M009", 60, "TUVR_P2", 1)
	# The single line M009 would enter towards Vayalar.
	var entry := ""
	for id: String in w.graph.edges:
		if id.begins_with("TUVR_VAY_M") and w.single_line_sections.has(id): entry = id; break
	return {w=w, vayalar=vayalar, m009=m009, entry=entry}

func _train(w: RailWorld, id: String, priority: int, road: String, along: int, leaves_in: float = 0.0) -> Train:
	var t := Train.new(id, 180.0)
	t.dispatch_priority = priority; t.automatic = true
	var e: Dictionary = w.graph.edges[road]
	var dir: int = along if float(e.chainage_end) > float(e.chainage_start) else -along
	w.place_train(t, road, 80.0 if dir == -1 else float(e.length) - 80.0, dir)
	var tt := Timetable.new()
	tt.departure = w.clock_seconds() + leaves_in
	# Northbound trains run on to Ernakulam, southbound to Kayamkulam.
	tt.stops = [{block=road, name=road, direction=dir, s=t.head_s, minutes_from_origin=0.0, dwell_minutes=0.0},
		{block="ERS_P1" if along == -1 else "KYJ_P1", name="end", direction=dir, s=10.0, minutes_from_origin=60.0, dwell_minutes=0.0}]
	t.timetable = tt
	return t

func _lock(f: Dictionary) -> Dictionary:
	var w: RailWorld = f.w
	var e: Dictionary = w.graph.edges[f.entry]
	var dir: int = 1 if float(e.chainage_end) > float(e.chainage_start) else -1
	return w.dispatcher()._planner._fills_both_ends(w, f.m009, f.vayalar, f.entry, dir, 0)

func test_entering_the_last_road_of_both_full_ends_is_refused():
	var f := fixture()
	if f.entry.is_empty(): return "No single line found between Turavur and Vayalar"
	var lock := _lock(f)
	if lock.is_empty(): return "M009 was admitted into Vayalar's last road with Cherthala full of trains for Vayalar"
	if not lock.reason.contains("Cherthala"): return "Unexpected reason: " + str(lock.reason)
	return true

func test_a_free_road_at_the_far_station_admits_the_train():
	var f := fixture(false)
	if not _lock(f).is_empty(): return "Refused although Cherthala keeps a free road"
	return true

func test_a_train_heading_back_out_of_the_receiving_station_admits_it():
	# L057 at Vayalar heading north can leave towards Turavur: no standstill.
	var f := fixture(true, true)
	if not _lock(f).is_empty(): return "Refused although the receiving station's occupant can leave the other way"
	return true

func test_a_far_train_about_to_leave_admits_the_train():
	# L071 leaving Cherthala southwards within a minute frees a road there.
	var f := fixture(true, false, 60.0)
	if not _lock(f).is_empty(): return "Refused although L071 leaves Cherthala within a minute"
	return true

func test_a_road_left_free_after_entry_admits_the_train():
	var f := fixture()
	var w: RailWorld = f.w
	var e: Dictionary = w.graph.edges[f.entry]
	var dir: int = 1 if float(e.chainage_end) > float(e.chainage_start) else -1
	if not w.dispatcher()._planner._fills_both_ends(w, f.m009, f.vayalar, f.entry, dir, 1).is_empty(): return "Refused although Vayalar keeps a road after M009 enters"
	return true

func test_the_rule_is_on_in_the_dispatcher():
	var w := Kerala.build_traffic()
	if not w.dispatcher().rules.get("mutual_lock", false): return "Rule mutual_lock is not on"
	return true
