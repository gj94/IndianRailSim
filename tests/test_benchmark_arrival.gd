extends RefCounted
## The benchmark's arrival (game/performance_benchmark.gd ARRIVAL) is still a short run in
## to a busy station on the installed day. A re-made day can move its train: on the
## 446-service day S023 at 08:50 was no longer there and the benchmark fell back to a
## 20 km run (R109, 6 Dec 2026). The train is also followed in under AI, as the benchmark
## runs it: on the 448-service day M108 at 09:55 met every condition at its start, then stood
## 26 s 1.2 km out and found one train left at the station (R115). If this fails, pick another
## with tools/find_benchmark_arrival.gd and follow the candidates in
## (tools/follow_benchmark_arrival.gd).
## Longest the run in may take, and the longest stand on the way (a signal check, not a hold).
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_the_arrival_train_is_a_few_kilometres_from_its_station_with_trains_there"]
const RUN_IN_SECONDS := 420.0
const STAND_ON_THE_WAY := 15.0
const Bench := preload("res://game/performance_benchmark.gd")
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func test_the_arrival_train_is_a_few_kilometres_from_its_station_with_trains_there():
	Kerala.todays_railway(false)
	var catalogue := Times.catalogue()
	if not catalogue.ok: return "no catalogue: " + str(catalogue.reason)
	var clock := Clock.parse_time(Bench.ARRIVAL.clock)
	for row: Dictionary in catalogue.data.states:
		if absf(row.clock - clock) > .5: continue
		var w: RailWorld = Times.load_state(row).world
		if not Times.available(w).any(func(t): return t.id == Bench.ARRIVAL.service): return "%s is not running at %s" % [Bench.ARRIVAL.service, Bench.ARRIVAL.clock]
		var t: Train = w.trains[Bench.ARRIVAL.service]
		var tt = t.timetable
		var call := -1
		for i in range(tt.index + (1 if tt.at_stop else 0), tt.stops.size()):
			if not tt.stops[i].has("boundary"): call = i; break
		if call < 0 or tt.stops[call].name != Bench.ARRIVAL.station: return "%s's next call is not %s" % [t.id, Bench.ARRIVAL.station]
		var stop: Dictionary = tt.stops[call]
		var place: Vector3 = w.graph.position(stop.block, float(stop.s))
		var to_go := w.graph.position(t.path[0].edge, t.head_s).distance_to(place)
		if to_go < 1500.0 or to_go > 6000.0: return "%.0f m to go, not a short run in" % to_go
		if _standing(w, t, place) < 2: return "only %d trains standing at %s" % [_standing(w, t, place), Bench.ARRIVAL.station]
		# Followed in under AI, every train automatic as in the made day.
		var elapsed := 0.0
		var stood := 0.0
		while elapsed < RUN_IN_SECONDS:
			w.step(.5); elapsed += .5
			if tt.index >= call and tt.at_stop: break
			var out := w.graph.position(t.path[0].edge, t.head_s).distance_to(place)
			stood = stood + .5 if t.speed < .28 and out > 200.0 else 0.0
			if stood > STAND_ON_THE_WAY: return "%s stands %.0f m out of %s after %.0f s: %s" % [t.id, out, Bench.ARRIVAL.station, elapsed, str(w.dispatcher().states.get(t.id, {}).get("reason", t.status)).substr(0, 120)]
		if not (tt.index >= call and tt.at_stop): return "%s is not at its platform after %.0f s" % [t.id, RUN_IN_SECONDS]
		var there := _standing(w, t, place)
		return true if there >= 2 else "only %d trains standing at %s when %s arrives" % [there, Bench.ARRIVAL.station, t.id]
	return "no prepared state at " + Bench.ARRIVAL.clock

static func _standing(w: RailWorld, t: Train, place: Vector3) -> int:
	var standing := 0
	for other: Train in w.active_trains():
		if other != t and not other.path.is_empty() and other.speed < .5 and w.graph.position(other.path[0].edge, other.head_s).distance_to(place) < 600.0: standing += 1
	return standing
