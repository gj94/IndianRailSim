extends RefCounted
## Timed depot supply. Future services do not occupy, reserve or render track.
## Entry is a scenario boundary at a free origin berth, not authority to move.
const PREPARATION := 120.0
const STORAGE_SECONDS := 600.0

## What service entry reads of the railway, kept while nothing changes it (perf:
## each service near its departure asked for the routed signals, the occupancy
## and the active trains afresh, several times over, and walked every locked
## route each time). One `seen` serves one update(), which empties it whenever a
## service starts: that is the only change made to the railway in between, so
## each answer is the one a fresh look would give. Without one, a call looks
## afresh as before.
static func seen_occupancy(w, seen: Dictionary) -> Dictionary:
	if not seen.has("occupancy") and not _seen_trains(w, seen): seen.occupancy = w.occupancy()
	return seen.occupancy

static func seen_active(w, seen: Dictionary) -> Array:
	if not seen.has("active") and not _seen_trains(w, seen): seen.active = w.active_trains()
	return seen.active

## Both of the above in one pass over the trains (RailTrack.list_active), when
## the world would look afresh (no step's lists kept): the list active_trains()
## makes and the dictionary occupancy() makes, in the same order. What `seen`
## holds already stays (it is the same railway until `seen` is emptied).
static func _seen_trains(w, seen: Dictionary) -> bool:
	if w._cache_occupancy or not w.native_core or w._core == null or w.verify_native: return false
	var occupancy := {}
	var active: Array = w._core.list_active(w.trains, occupancy)
	if not seen.has("active"): seen.active = active
	if not seen.has("occupancy"): seen.occupancy = occupancy
	return true

## Whether `road` is in a locked route. Only the signals whose routes can hold it are asked
## (Planner.road_signals), each road once in `seen` (perf, exact: this was a walk over every
## signal of the railway, 3,400, once a second while any service waited to start, for the few
## roads it asks about: 2 to 6 ms in that step; 27 Dec 2026).
static func reserved(w, seen: Dictionary, road: String) -> bool:
	if not seen.has("reserved"): seen.reserved = {}
	var known = seen.reserved.get(road)
	if known != null: return known
	var held := false
	for sid: String in w.dispatcher()._planner.road_signals(w, road):
		for r in w.signals[sid].route:
			if r.edge == road:
				held = true
				break
		if held: break
	seen.reserved[road] = held
	return held

## Whether a locked route starts from a signal on `road`, either way.
static func reserved_from(w, road: String) -> bool:
	for dir: int in [1, -1]:
		for sid: String in w._signals_on.get(w._key(road, dir), []):
			if not w.signals[sid].route.is_empty(): return true
	return false

## Where each active service calls next: block -> the trains calling there.
static func seen_calling(w, seen: Dictionary) -> Dictionary:
	if not seen.has("calling"):
		var by_block := {}
		for other: Train in seen_active(w, seen):
			if other.timetable == null or other.service_complete: continue
			var block = other.timetable.stop_ahead().block
			if not by_block.has(block): by_block[block] = []
			by_block[block].append(other)
		seen.calling = by_block
	return seen.calling

static func can_enter(w, t: Train, seen = null) -> bool:
	if seen == null: seen = {}
	var road: String = t.path[0].edge
	if seen_occupancy(w, seen).has(road): return false
	if not preload("res://sim/berth_clearance.gd").fits(w,t,road,t.head_s,t.path[0].dir): return false
	# Both tests need a route: only signals with one are looked at (Job D). A
	# route through this berth, or one departing it (which also needs the origin
	# clear): every routed signal has a route, so these are its roads and its edge.
	if reserved(w, seen, road) or reserved_from(w, road): return false
	if not w.dispatcher().future_clearances.owner(road).is_empty(): return false
	var station: Dictionary=preload("res://sim/priority_dispatch.gd").station(w,road)
	if station.is_empty():return true
	var occupied: Dictionary=seen_occupancy(w, seen)
	var free: Array=station.platform_tracks.filter(func(r):return r!=road and not occupied.has(r) and not reserved(w, seen, r))
	var claims:=[]
	var planner=w.dispatcher()._planner
	for other: Train in seen_active(w, seen):
		if other.path[0].edge in station.platform_tracks:continue
		var ns: Dictionary=w.next_signal(other)
		var route: Array=w.signals[ns.id].route if not ns.is_empty() else []
		if route.any(func(r):return r.edge in station.platform_tracks):continue
		# A junction route set for it ahead (several lines only, Planner.gates).
		if not planner.gates(w).is_empty():route=route+planner.gate_committed(w,other)
		for seg in other.path+route:
			var section: String=w.single_line_sections.get(seg.edge,"")
			if section.is_empty() or planner._exit_station(w,section,seg.dir).get("code","")!=station.code:continue
			claims.append({id=other.id,roads=planner._receiving_roads(w,other,station,seg.edge,seg.dir,free)})
			break
	if not planner._can_berth(claims):return false
	# Several lines only: a starter for a single line leaves a road for trains off it.
	if not planner._network(w) or planner.old_coast_station(station):return true
	planner.begin_kept(w) # (perf, exact: the routes set are read once for all the trains it looks at)
	var kept: Dictionary=planner.keep_crossing_road(w,t,station,t.path[0].dir,[road])
	planner.end_kept(w)
	return kept.is_empty()

## Puts t, not yet on the railway, on another platform road of its origin that it can start from
## and that shuts nobody in; false when there is none.
static func _another_road(w, t: Train, seen: Dictionary) -> bool:
	const Berth := preload("res://sim/berth_clearance.gd")
	var origin: Dictionary = t.timetable.stops[0]
	var st: Dictionary = preload("res://sim/priority_dispatch.gd").station(w, str(origin.block))
	if st.is_empty() or origin.has("boundary") or t.timetable.stops.size() < 2: return false
	var planner = w.dispatcher()._planner
	var dir := int(origin.direction)
	var was := [t.path, t.head_s]
	for road: String in preload("res://sim/depot_starts.gd")._free_platforms(w, st, t, seen):
		if road == str(origin.block): continue
		var s: float = Berth.marker(w, t, road, dir)
		if not Berth.fits(w, t, road, s, dir) or not w._reaches(road, dir, w.graph.entry_s(road, dir), t.timetable.stops[1]): continue
		if not planner.way_out.shut_in(w, planner, t, road).is_empty(): continue
		w.place_train(t, road, s, dir)
		if can_enter(w, t, seen):
			origin.block = road; origin.s = s
			return true
		t.path = was[0]; t.head_s = was[1]
	return false

static func update(w) -> void:
	# A rake sent aside and held outside its station (here, once a second: a train the native core moves has no turn of its own in the script).
	if w.scenery.has("turn_starts"):
		for t: Train in w._active_trains:
			if t.depot.get("aside", false): preload("res://sim/yard_turn.gd").aside_held(w, t)
	var scheduled := []
	# Native (RailTrack.lifecycle_scan): the scheduled services in order, and only
	# the active trains this walk could change, in order: it visits just those.
	var visit = null
	if not w.verify_native and w.native_core and w._core != null:
		var attention := []
		if w._core.lifecycle_scan(w.trains, scheduled, attention):visit = attention
	if visit == null:visit = w.trains.values()
	for t: Train in visit:
		if t.lifecycle=="active" and preload("res://sim/boundary_services.gd").retire(w,t):continue
		if t.lifecycle == "scheduled": scheduled.append(t)
		elif t.lifecycle == "active" and t.depot.get("phase", "") == "stabled":
			if w.clock_seconds() < t.depot.stabled_at + STORAGE_SECONDS: continue
			if t.id == w.dispatcher().manual_service or not t.automatic: continue
			if w.signals.values().any(func(s): return s.owner == t.id): continue
			# Only a full train inside a dedicated depot can enter offstage storage.
			# Or a rake standing on the roads of a terminus that stables in place (Guruvayur).
			if t.path.size() != 1 or not (w.depots.has(t.path[0].edge) or preload("res://sim/priority_dispatch.gd").station(w, t.path[0].edge).get("stable_in_place", false)): continue
			t.lifecycle = "stored"
			t.status = "Service complete · in depot storage"
			w.depot_reservations.erase(t.path[0].edge)
	var DepotStarts := preload("res://sim/depot_starts.gd")
	var horizon: float=DepotStarts.SINGLE_LINE_EARLY_LEAD if DepotStarts.enabled(w) else PREPARATION
	# Only services already within the horizon are sorted (perf): in departure order the
	# walk below stopped at the first one beyond it, so it visits exactly these, in order.
	var now: float = w.clock_seconds()
	scheduled = scheduled.filter(func(t): return now >= t.timetable.departure - horizon)
	scheduled.sort_custom(func(a,b): return a.timetable.departure < b.timetable.departure if a.timetable.departure != b.timetable.departure else a.id.naturalnocasecmp_to(b.id) < 0)
	# What these services read of the railway, kept until one of them starts (perf).
	var seen := {}
	for t: Train in scheduled:
		# In the place of the rake it is booked to go on with (sim/turnround.gd).
		if t.timetable.stops[0].has("formed_by"):
			var Turnround := preload("res://sim/turnround.gd")
			var ending: Train = Turnround.waits_for(w, t)
			if ending != null:
				if Turnround.take_over(w, t, ending): seen.clear()
				continue
		# From a depot when it can (Job C Stage 2); else on its platform, as before.
		if DepotStarts.try_start(w,t,seen):
			seen.clear()
			continue
		if w.clock_seconds() < t.timetable.departure - PREPARATION: continue
		if not can_enter(w,t,seen):
			t.status = "Awaiting a clear origin berth · " + t.path[0].edge
			continue
		# Not on a road that is the last way out for trains on the single line (WayOut.shut_in):
		# on another that is not, or it waits and says for whom.
		var shut: Array = w.dispatcher()._planner.way_out.shut_in(w, w.dispatcher()._planner, t)
		if not shut.is_empty() and not _another_road(w, t, seen):
			t.status = "Awaiting a clear origin berth · %s is the way out for %s" % [t.path[0].edge, ", ".join(shut)]
			continue
		t.lifecycle = "active"
		t.status = "Preparing for booked departure"
		seen.clear()
