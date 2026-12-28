extends RefCounted
## Job C Stage 2: services that start on the map come out of a depot through an
## exit signal and run empty, at the lowest priority, to the highest-numbered free
## platform; services ending at a depot station take the highest-numbered free
## platform too (sim/depot_starts.gd, priority_dispatch._terminal_platform).
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Timetable := preload("res://sim/timetable.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const DepotStarts := preload("res://sim/depot_starts.gd")
const Lifecycle := preload("res://sim/service_lifecycle.gd")
const Pack := preload("res://sim/service_pack.gd")


## A fresh railway with no trains (built once; the tests put back what they change).
func world() -> RailWorld:
	var w := Kerala.build_traffic()
	w.trains.clear()
	w.dispatcher().future_clearances.enabled = false
	w.dispatcher().rules.own_road = false # the platforms by number; with the rule, the booked one (below)
	return w

## Rule own_road (27 Dec 2026): the platform it is booked on when that is free, else as before.
func test_with_own_road_the_rake_goes_to_the_platform_it_is_booked_on():
	for taken in [false, true]:
		var w := world()
		w.dispatcher().rules.own_road = true
		if taken: w.place_train(Train.new("Z", 150.0), "TVC_P3", 300.0, -1)
		var t := service(w, "S1", "TVC_P3", -1, "TVCN_P1", DepotStarts.LEAD - 1.0)
		if taken: w.place_train(w.trains.Z, "TVC_P3", 300.0, -1)
		Lifecycle.update(w)
		if t.lifecycle != "active": return "Not started: " + t.status
		if t.timetable.stops[0].block != ("TVC_P5" if taken else "TVC_P3"): return "Booked on 3, %s, it runs to %s" % ["taken" if taken else "free", t.timetable.stops[0].block]
	return true

## A service booked from `origin` (leaving in edge direction `dir`) to `to`,
## departing `leaves_in` seconds from now; not yet on the map.
func service(w: RailWorld, id: String, origin: String, dir: int, to: String, leaves_in: float, priority: int = 60) -> Train:
	var t := Train.new(id, 180.0)
	t.dispatch_priority = priority; t.automatic = true
	w.place_train(t, origin, Berth.marker(w, t, origin, dir), dir)
	var tt := Timetable.new()
	tt.departure = w.clock_seconds() + leaves_in
	tt.stops = [{block=origin, name=origin, direction=dir, s=t.head_s, minutes_from_origin=0.0, dwell_minutes=0.0},
		{block=to, name=to, direction=dir, s=Berth.marker(w, t, to, dir), minutes_from_origin=30.0, dwell_minutes=0.0}]
	tt.actual_arrivals.assign([-1.0, -1.0]); tt.actual_departures.assign([-1.0, -1.0])
	t.timetable = tt
	t.lifecycle = "scheduled"
	return t

func test_fifty_six_exit_signals_each_reach_every_platform_road_of_its_station():
	var w := world()
	var count := 0
	for id: String in w.signals:
		if not id.ends_with("-X"): continue
		count += 1
		var road: String = w.signals[id].edge
		if not w.depots.has(road): return id + " is not on a depot road"
		if int(w.signals[id].dir) != -int(w.depots[road].direction): return id + " does not face out of the depot"
		var code: String = w.depots[road].station
		var reached := {}
		for option in w.route_options(id): reached[option.edges[-1].edge] = true
		for st in w.stations:
			if st.code != code: continue
			for platform: String in st.platform_tracks:
				if not reached.has(platform): return id + " cannot reach " + platform
	if count != 56: return "Expected 56 exit signals (14 depot groups of 4 roads), found %d" % count
	return true

func test_a_northbound_start_at_thiruvananthapuram_comes_out_of_the_south_depot_to_platform_5():
	var w := world()
	var t := service(w, "S1", "TVC_P3", -1, "TVCN_P1", DepotStarts.LEAD - 1.0)
	Lifecycle.update(w)
	if t.lifecycle != "active": return "Not started: " + t.status
	if not t.path[0].edge.begins_with("TVC_DEPOT_R"): return "Started on " + t.path[0].edge + ", not a depot road south of the station"
	if t.timetable.stops[0].block != "TVC_P5": return "Runs to " + t.timetable.stops[0].block + ", not the highest-numbered platform"
	if t.timetable.at_stop or t.timetable.index != 0: return "Should be on its way to call 0"
	if t.dispatch_priority != DepotStarts.EMPTY_PRIORITY or not DepotStarts.positioning(t): return "Not an empty move of the lowest priority"
	if w.occupancy().has("TVC_P3"): return "The booked platform is occupied by the depot start"
	return true

func test_the_rake_waits_in_the_depot_until_the_early_lead_only_when_the_station_has_room():
	var w := world()
	# Its depot's way out crosses the Nemom single line: the longer leads apply.
	var lead: Array = DepotStarts.leads(w, DepotStarts.exits(w, "TVC", -1))
	if float(lead[1]) != DepotStarts.SINGLE_LINE_EARLY_LEAD: return "South depot not seen as crossing a single line"
	var t := service(w, "S1", "TVC_P3", -1, "TVCN_P1", float(lead[1]) - 1.0)
	# Fill all but one other platform: no longer "empty anyway".
	var n := 0
	for road in ["TVC_P1", "TVC_P2", "TVC_P4"]:
		var other := Train.new("O%d" % n, 180.0); n += 1
		w.place_train(other, road, Berth.marker(w, other, road, -1), -1)
	Lifecycle.update(w)
	if t.lifecycle != "scheduled": return "Brought out early although the station is nearly full"
	for id in ["O0", "O1", "O2"]: w.trains.erase(id)
	Lifecycle.update(w)
	if t.lifecycle != "active" or not DepotStarts.positioning(t): return "Not brought out early with the station empty"
	return true

func test_at_its_platform_the_rake_is_the_service_again():
	var w := world()
	var t := service(w, "S1", "TVC_P3", -1, "TVCN_P1", DepotStarts.LEAD - 1.0, 65)
	Lifecycle.update(w)
	t.timetable.at_stop = true
	preload("res://sim/depot_workings.gd").update(w, t)
	if t.dispatch_priority != 65 or not t.depot.is_empty(): return "Priority %d, depot %s" % [t.dispatch_priority, str(t.depot)]
	return true

func test_with_no_depot_road_free_the_service_appears_on_its_booked_platform_as_before():
	var w := world()
	var t := service(w, "S1", "TVC_P3", -1, "TVCN_P1", Lifecycle.PREPARATION - 1.0)
	var n := 0
	for road: String in DepotStarts.exits(w, "TVC", -1):
		var other := Train.new("O%d" % n, 180.0); n += 1
		var sig: Dictionary = w.signals[road + "-X"]
		w.place_train(other, road, sig.s - sig.dir * 10.0, int(sig.dir))
	if n != 4: return "Expected four depot roads behind a northbound start, found %d" % n
	Lifecycle.update(w)
	if t.lifecycle != "active" or t.path[0].edge != "TVC_P3" or DepotStarts.positioning(t): return "Expected the old start on TVC_P3, got %s on %s" % [t.lifecycle, t.path[0].edge]
	return true

func test_kottayam_has_no_depot_and_starts_as_before():
	var w := world()
	var t := service(w, "S1", "KTYM_P3", -1, "ERS_P2", DepotStarts.LEAD - 1.0)
	Lifecycle.update(w)
	if t.lifecycle != "scheduled": return "Kottayam start brought on early: " + t.path[0].edge
	return true

func test_the_rake_runs_out_of_the_depot_to_its_platform_under_signals():
	var w := world()
	w.dispatcher().enabled = true
	var t := service(w, "S1", "TVC_P3", -1, "TVCN_P1", DepotStarts.LEAD - 1.0)
	Lifecycle.update(w)
	var first: String = t.path[0].edge
	for i in 1200:
		w.step(1.0)
		if not DepotStarts.positioning(t): break
	if DepotStarts.positioning(t): return "Still coming out of the depot after 20 minutes: " + t.status + " on " + t.path[0].edge
	if t.path[0].edge != "TVC_P5" or not t.timetable.at_stop: return "Stopped on " + t.path[0].edge
	if not w.events.is_empty(): return "Events: " + str(w.events)
	if w.clock_seconds() > t.timetable.departure: return "Reached its platform after departure time"
	return first.begins_with("TVC_DEPOT_R")

func test_a_service_ending_at_a_depot_station_takes_the_highest_numbered_free_platform():
	var w := world()
	w.dispatcher().enabled = true
	# Northbound into Thiruvananthapuram Central from Nemom, ending there.
	var t := Train.new("E1", 180.0)
	t.dispatch_priority = 40; t.automatic = true
	var home := ""
	for id: String in w.signals:
		var sig: Dictionary = w.signals[id]
		if w.route_options(id).any(func(o): return o.edges[-1].edge == "TVC_P1" and o.edges[-1].dir == -1) and not w.depots.has(sig.edge) and not sig.edge.begins_with("TVC_P"):
			home = id; break
	if home.is_empty(): return "No home signal for northbound arrivals"
	var sig: Dictionary = w.signals[home]
	w.place_train(t, sig.edge, sig.s - sig.dir * 20.0, int(sig.dir))
	var tt := Timetable.new()
	tt.departure = w.clock_seconds() - 600
	tt.stops = [{block=t.path[0].edge, name="here", direction=int(sig.dir), s=t.head_s, minutes_from_origin=0.0, dwell_minutes=0.0},
		{block="TVC_P1", name="Thiruvananthapuram Central", direction=-1, s=Berth.marker(w, t, "TVC_P1", -1), minutes_from_origin=10.0, dwell_minutes=0.0}]
	tt.actual_arrivals.assign([w.clock_seconds() - 600, -1.0]); tt.actual_departures.assign([w.clock_seconds() - 600, -1.0])
	tt.index = 1; tt.at_stop = false
	t.timetable = tt
	var options: Array = w.dispatcher()._planner.candidates(w, t, home)
	var best := {}
	for o in options:
		if o.available: best = o; break
	if best.is_empty(): return "No route offered"
	if best.stop.get("block", "") != "TVC_P5": return "Ends on " + str(best.stop.get("block", best.option.edges[-1].edge))
	return true

func test_the_shipped_service_files_are_signed_for_this_layout_and_load():
	for file in ["kerala-coast-overtakes-v2.json", "kerala-coast-100-through-services.json"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/" + file))
		var built := Pack.build(data)
		if not built.ok: return file + ": " + built.reason
	return true

## The K1 +10 min day of 1 Dec 2026 (combined candidate), 12:08: automatic routes
## set southwards on the Thiruvananthapuram Central - Nemom single line for an
## empty train going into the south depot (whose access is part of that line)
## were still set when S028 came north, and stood against it for good.
func test_automatic_routes_set_against_the_locked_direction_are_cleared():
	var w := world()
	var south := ["TVC_NEM_M0-SA", "TVC_NEM_M1-SA", "TVC_NEM_M2-SA", "TVC_NEM_M3-SA"]
	for sid in south:
		var options: Array = w.route_options(sid)
		if options.size() != 1: return sid + " has %d routes" % options.size()
		var result: Dictionary = w.set_route(sid, options[0].destination)
		if not result.ok: return "Could not set " + sid + ": " + result.reason
	var t := Train.new("S028", 180.0)
	t.automatic = true
	w.place_train(t, "TVC_NEM_M5", 600.0, -1)
	w._next_auto_update = 0.0
	w._update_automatic_blocks()
	for sid in south:
		if not w.signals[sid].route.is_empty(): return sid + " still set southwards with the line locked north"
	if w.signals["TVC_NEM_M5-NA"].route.is_empty(): return "S028's automatic signal still has no route"
	return true

func test_the_rule_is_on_in_the_dispatcher():
	return Kerala.build_traffic().dispatcher().rules.get("depot_starts", false)
