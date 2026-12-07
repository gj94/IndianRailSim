extends SceneTree
## Counts, over an operating day, how often a train runs through a station on a
## slower road (a loop or siding) at a station where it has no booked call
## (1 December 2026, the Thiruvananthapuram North report).
##
## The day runs as tools/prepare_timetable_variant.gd runs it (2 s calls,
## forecasts in step, every train automatic). A road counts as a loop for a
## direction when another platform road of that station, usable in the same
## direction, has a higher speed limit. Each pass is sorted into:
##   ran     - the train never stopped on the loop;
##   held    - it stopped there (the dispatcher's overtake or crossing loop, or a wait);
## and, for both, whether the fastest road was free when the train entered.
## Each loop pass is also put down to one cause, checked in this order:
##   done     - a crossing or overtake with it at this station was recorded;
##   planned  - it was held, or its forecast plan named this station, on entry,
##              but nothing was recorded (the plan dissolved);
##   blocked  - its own main (road 1 one way, 2 the other) held another train;
##   routing  - none of these: the route itself took it round the loop.
##
##   --pack=<pack.json> [--delay=600 --delay-at=27000 --delay-service=K1] [--route-by-length]
const Pack := preload("res://sim/service_pack.gd")
const Policy := preload("res://sim/priority_dispatch.gd")

func _initialize() -> void:call_deferred("run")

func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="):return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	if "--route-by-length" in OS.get_cmdline_user_args():RailWorld.route_cost_by_time = false
	var decoded: Dictionary = Pack.decode(FileAccess.get_file_as_string(option("pack", "res://art/timetables/kerala-coast-overtakes-v2.json")))
	if not decoded.ok:printerr(decoded.reason); quit(1); return
	var w: RailWorld = decoded.world
	w.dispatcher().predictive.configure(true, false)
	w.dispatcher().predictive.offline_workers = 4
	w.dispatcher().enabled = true
	for t: Train in w.trains.values():t.automatic = true
	w.dispatcher().manual_service = ""
	var delay := float(option("delay", "0")); var delay_at := float(option("delay-at", "0")); var service := option("delay-service", "K1")
	# Station of each platform road, and the fastest road of each station per direction.
	var road_station := {}
	var fastest := {}
	for st: Dictionary in w.stations:
		for road: String in st.platform_tracks:
			road_station[road] = st
			for dir in [1, -1]:
				if not w.graph.allows(road, dir):continue
				var key: String = st.code + str(dir)
				var limit: float = w.graph.edges[road].speed_limit
				if not fastest.has(key) or limit > fastest[key].limit + 0.01:fastest[key] = {limit = limit, roads = [road]}
				elif absf(limit - fastest[key].limit) <= 0.01:fastest[key].roads.append(road)
	var visits := {} # train id -> {station, road, dir, stopped, main_free}
	var rows := {}   # station code -> counters
	var began := Time.get_ticks_msec()
	var end_clock := 86400.0 * float(decoded.get("day", 1.0)) + 6 * 3600.0
	while w.events.is_empty():
		var held: bool = delay > 0 and w.time >= delay_at and w.time < delay_at + delay
		if w.trains.has(service):
			w.trains[service].automatic = not held
			if held:w.trains[service].controller = -1
		w.step(2.0)
		var occ := w.occupancy()
		var active := 0
		for t: Train in w.active_trains():
			active += 1
			var edge: String = t.path[0].edge
			var visit: Dictionary = visits.get(t.id, {})
			if not visit.is_empty() and visit.road != edge:
				_close(visit, t, rows, fastest)
				visits.erase(t.id); visit = {}
			if visit.is_empty() and road_station.has(edge):
				var st: Dictionary = road_station[edge]
				var key: String = st.code + str(t.path[0].dir)
				var main_free := false
				if fastest.has(key):
					for road in fastest[key].roads:
						if not occ.has(road) or occ[road] == t.id:main_free = true
				var own_main: String = st.code + "_P" + str(1 if Policy._single_both(w, st) or t.path[0].dir == 1 else 2)
				var planned: bool = w.dispatch_holds.get(t.id, {}).get("station", "") == st.code or w.dispatcher().predictive.road(w, t, st.code) != ""
				visits[t.id] = {station = st.code, road = edge, dir = t.path[0].dir, stopped = false, main_free = main_free,
					planned = planned, blocked = occ.has(own_main) and occ[own_main] != t.id, history = w.dispatch_history.size(), done = false}
				visit = visits[t.id]
			if not visit.is_empty():
				for k in range(maxi(0, mini(visit.history, w.dispatch_history.size())), w.dispatch_history.size()):
					var h: Dictionary = w.dispatch_history[k]
					if h.station == visit.station and (h.train == t.id or h.other == t.id):visit.done = true
				visit.history = w.dispatch_history.size()
				visit = visits[t.id]
			if not visit.is_empty() and t.speed < .1:visit.stopped = true
		if active == 0 and w.trains.values().all(func(t):return t.lifecycle != "scheduled"):break
		if w.clock_seconds() > end_clock:break
	var codes := rows.keys(); codes.sort()
	var total := {passes = 0, ran = 0, ran_main_free = 0, held = 0, held_main_free = 0, done = 0, planned = 0, blocked = 0, routing = 0}
	print("LOOPS station  non-calling passes  through a loop: ran (main free) / stopped there (main free)  | done planned blocked routing")
	for code in codes:
		var r: Dictionary = rows[code]
		for k in total:total[k] += r[k]
		if r.ran + r.held > 0:
			print("LOOPS %-6s %5d   %4d (%d) / %4d (%d)  | %3d %3d %3d %3d   roads %s" % [code, r.passes, r.ran, r.ran_main_free, r.held, r.held_main_free, r.done, r.planned, r.blocked, r.routing, str(r.roads)])
	print("LOOPS total  %5d   %4d (%d) / %4d (%d)  | %3d %3d %3d %3d" % [total.passes, total.ran, total.ran_main_free, total.held, total.held_main_free, total.done, total.planned, total.blocked, total.routing])
	print("LOOPS done clock=%s events=%d route_by_time=%s wall=%.0fs" % [w.clock_text(), w.events.size(), RailWorld.route_cost_by_time, (Time.get_ticks_msec() - began) * .001])
	quit()

func _close(visit: Dictionary, t: Train, rows: Dictionary, fastest: Dictionary) -> void:
	# Booked to call at this station? Then it is not a passing train here.
	if t.timetable != null:
		for stop: Dictionary in t.timetable.stops:
			if str(stop.block).get_slice("_P", 0) == visit.station:return
	if not rows.has(visit.station):rows[visit.station] = {passes = 0, ran = 0, ran_main_free = 0, held = 0, held_main_free = 0, done = 0, planned = 0, blocked = 0, routing = 0, roads = {}}
	var r: Dictionary = rows[visit.station]
	r.passes += 1
	var key: String = visit.station + str(visit.dir)
	if not fastest.has(key) or visit.road in fastest[key].roads:return
	r.roads[visit.road] = int(r.roads.get(visit.road, 0)) + 1
	var cause: String = "done" if visit.done else ("planned" if visit.planned else ("blocked" if visit.blocked else "routing"))
	r[cause] += 1
	print("LOOPPASS %s %s %s %s %s" % [t.id, visit.station, visit.road, cause, "stopped" if visit.stopped else "ran"])
	if visit.stopped:
		r.held += 1
		if visit.main_free:r.held_main_free += 1
	else:
		r.ran += 1
		if visit.main_free:r.ran_main_free += 1
