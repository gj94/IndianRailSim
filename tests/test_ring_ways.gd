extends RefCounted
## The railway is a ring (docs/whole-map/dispatch.md): a way round the map is no way to the next
## call, a timing point at the edge of the map is no call, and a train on another line is not
## coming here.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
const Distances := preload("res://sim/route_distances.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
const Frames := preload("res://sim/line_frames.gd")
const Core := preload("res://sim/native_core.gd")
const Booked := preload("res://sim/booked_way.gd")
const Receiving := preload("res://sim/receiving_berths.gd")

static var _kept: RailWorld
static func _world() -> RailWorld:
	if _kept == null:
		Kerala.todays_railway(false)
		_kept = Kerala.build(true)
		Kerala.todays_railway(true)
	for id in _kept.trains.keys(): _kept.trains.erase(id)
	return _kept

static func _choices(w: RailWorld, t: Train) -> Array:
	return w.dispatcher()._planner.candidates(w, t, w.next_signal(t).id)

## A ring of four places 100 km apart, run either way.
func test_a_way_round_a_ring_is_no_way():
	var graph := TrackGraph.new()
	for p in [["A", Vector3.ZERO], ["B", Vector3(100000, 0, 0)], ["C", Vector3(100000, 0, 100000)], ["D", Vector3(0, 0, 100000)]]: graph.add_node(p[0], p[1])
	for e in [["AB", "A", "B"], ["BC", "B", "C"], ["CD", "C", "D"], ["DA", "D", "A"]]: graph.add_edge(e[0], e[1], e[2])
	var ways := Distances.new(graph)
	var stop := {block = "BC", direction = 1, s = 500.0}
	if not ways.reaches("AB", 1, 10.0, stop): return "the next line cannot be reached"
	if is_inf(ways.distance("CD", 1, 10.0, stop)): return "the ring is not one"
	if ways.reaches("CD", 1, 10.0, stop): return "300 km round to a place next door counts as a way"
	if not ways.only_round("CD", 1, stop): return "the way round is not known as one"
	# The block the train stands on, the stop behind it: all the way round.
	return true if not ways.reaches("BC", 1, 600.0, stop) or ways.distance("BC", 1, 600.0, stop) < 1000.0 else "a stop just passed counts as ahead"

## The library's answer is the script's, over the whole map.
func test_the_library_and_the_script_agree():
	if not Core.available(): return true # no library here
	if not ClassDB.class_has_method(&"RailTrack", &"way_kind"): return "the library is older than this source: tools/native/railcore/build.bat"
	var w := _world()
	var core = Core.build(w)
	var ways := Distances.new(w.graph)
	var booked := Booked.new()
	booked._number(w)
	var places := PackedInt32Array()
	for edge: String in w.graph.edges: places.append(booked._numbers.get(edge, -1))
	core.set_places(places)
	var rng := RandomNumberGenerator.new(); rng.seed = 26
	var edges: Array = w.graph.edges.keys()
	var kinds := [0, 0, 0]
	for i in 6:
		var st: Dictionary = w.stations[rng.randi_range(0, w.stations.size() - 1)]
		var road: String = st.platform_tracks[0]
		for d in [1, -1]:
			if not w.graph.allows(road, d): continue
			ways.current_cache()
			for k in 300:
				var edge: String = edges[rng.randi_range(0, edges.size() - 1)]
				var dir: int = 1 if rng.randf() < .5 else -1
				var ours := ways._script_kind(edge, dir, {block = road, direction = d})
				if ours != core.way_kind(edge, dir, road, d, Distances.WAY_ROUND): return "%s %d to %s %d: script %d" % [edge, dir, road, d, ours]
				kinds[ours] += 1
				if k < 2 and Array(core.places_on_way(edge, dir, road, d)) != Array(booked.walked(w, edge, dir, {block = road, direction = d})): return "places from %s %d to %s %d differ" % [edge, dir, road, d]
	return true if kinds.min() > 0 else "kinds seen: %s" % [kinds]

## At Nagercoil Jn a train for Tovalai, 9.7 km on, was sent round by Thiruvananthapuram,
## Shoranur, Pollachi and Madurai, 565 km (24 Dec 2026).
func test_no_train_is_sent_round_the_map():
	var w := _world()
	for calls in [[["NCJ", -1], ["THX", 1]], [["NCJ", -1], ["ERL", -1]]]:
		var t: Train = Trial.service(w, "T" + str(calls[1][0]), "memu3", calls, "12:00", 60.0)
		if t == null: return "no road from Nagercoil to " + str(calls[1][0])
		var ways := _choices(w, t)
		var open: Array = ways.filter(func(c): return c.eligible)
		var refused: Array = ways.filter(func(c): return str(c.reason).ends_with("round the map"))
		w.trains.erase(t.id)
		if open.is_empty(): return "%s: no way left" % t.id
		# (Towards Thiruvananthapuram there is no long way: the ring comes into Eraniel facing south.)
		if refused.is_empty() == (calls[1][0] == "THX"): return "%s: refused %s" % [t.id, refused.map(func(c): return c.destination)]
		if open.any(func(c): return (str(c.destination).begins_with("NBPA_NCJ") or str(c.destination).contains("ERL")) == (calls[1][0] == "THX")): return "%s: may go by %s" % [t.id, open.map(func(c): return c.destination)]
	return true

## A save made while a train is on its way round: it has no other way, and runs on.
func test_a_train_already_on_its_way_round_runs_on():
	var w := _world()
	var t: Train = Trial.service(w, "ROUND", "memu3", [["NCJ", -1], ["THX", 1]], "12:00", 60.0)
	if t == null: return "no service"
	t.timetable.at_stop = false
	t.timetable.index = 1
	# Northbound at Eraniel: Tovalai is ahead of it only by Shoranur and Madurai.
	var st := Frames.by_code(w, "ERL")
	for road: String in st.platform_tracks:
		for d in [1, -1]:
			if not w.graph.allows(road, d): continue
			w.place_train(t, road, w.graph.edges[road].length * .5, d)
			if not w._only_round(road, d, t.timetable.stop_ahead()): continue
			if not w._on_way_round(t): return "it is not known to be on its way round"
			var any := _choices(w, t).any(func(c): return c.eligible)
			w.trains.erase(t.id)
			return true if any else "it has no way on at Eraniel"
	return "no road at Eraniel leads round"

## A train for the edge of the map beyond a station it does not call at has room there.
func test_a_portal_is_no_call_at_the_station_beside_it():
	var w := _world()
	var t: Train = Trial.service(w, "EDGE", "memu3", [["TEN", -1], ["PCO", 1]], "12:00", 60.0)
	if t == null: return "no service to Palayankottai"
	var last: Dictionary = t.timetable.stops[-1]
	var pco := Frames.by_code(w, "PCO")
	var from: Dictionary = t.path[0]
	last.block = "PCO_PORTAL_D"; last.boundary = "exit"
	last.direction = 1; last.s = w.graph.edges["PCO_PORTAL_D"].length * .5
	if Frames.call_code(last) != "": return "the portal is a call"
	var roads: Array = Receiving.roads(w, t, pco, from.edge, from.dir, pco.platform_tracks)
	w.trains.erase(t.id)
	return true if not roads.is_empty() else "no road at Palayankottai for a train that only passes it"

## Who comes over a single line: a train whose booked way does, not one with a place on its axis.
func test_only_a_train_whose_way_leads_here_comes_here():
	var w := _world()
	var planner = w.dispatcher()._planner
	var coast: Train = Trial.service(w, "COAST", "vb8", [["TCR", -1], ["ERS", -1]], "12:00", 60.0)
	if coast == null: coast = Trial.service(w, "COAST", "vb8", [["TCR", 1], ["ERS", 1]], "12:00", 60.0)
	var hills: Train = Trial.service(w, "HILLS", "vb8", [["POY", 1], ["DG", 1]], "12:00", 60.0)
	if hills == null: hills = Trial.service(w, "HILLS", "vb8", [["POY", -1], ["DG", -1]], "12:00", 60.0)
	if coast == null or hills == null: return "services not bookable"
	var booked = planner.booked_way
	if not booked.comes_to(w, coast, "ERN") and not booked.comes_to(w, coast, "ALVA") and not booked.comes_to(w, coast, "AWY"): return "the coast train passes nothing: %s" % [booked._of(w, coast).stations.keys()]
	var seen := 0
	for section: String in booked._of(w, hills).lines:
		seen += 1
		if booked.over(w, coast, section) != 0: return "a train from Thrissur to Ernakulam comes over " + section
		# Either way over it is told apart.
		if absi(booked.over(w, hills, section)) != 1: return "no direction over " + section
	return true if seen > 3 else "only %d single lines between Pollachi and Dindigul" % seen

## A planner that finds room at every station for every train: the ring rule alone takes the
## roads away from a train that would leave them round the map, and hides the fault.
class Roomy extends "res://sim/dispatch_planner.gd":
	func _receiving_roads(_w, _t: Train, _st: Dictionary, _edge: String, _dir: int, free: Array, _arrive: int = 0) -> Array: return free

## Vande Bharat precedence on a single line, asked at every one between Pollachi and Dindigul
## for a local waiting to enter it: for a Vande Bharat that comes over it, never for one on the
## coast that ends its run at Madurai (L252 stood 12 min at Gomangalam for V010).
func test_a_local_waits_only_for_a_vande_bharat_on_its_line():
	var w := _world()
	var planner := Roomy.new()
	var coming: Train
	var local: Train
	for d in [1, -1]:
		for e in [1, -1]:
			# (By the hills: another pair of senses leads there too, right round by the coast.)
			var t := Trial.service(w, "VHILLS", "vb8", [["POY", d], ["DG", e]], "12:00", 60.0)
			if t != null and (coming == null or t.timetable.stops[1].minutes_from_origin < coming.timetable.stops[1].minutes_from_origin): coming = t
	if coming == null: return "no way from Pollachi to Dindigul"
	w.trains.VHILLS = coming
	var lines: Dictionary = planner.booked_way._of(w, coming).lines
	var away: Train = Trial.service(w, "VCOAST", "vb8", [["TCR", 1], ["ERS", 1], ["ALLP", 1], ["TVC", 1], ["NCJ", 1, "R"], ["TEN", 1], ["MDU", 1]], "12:00", 60.0)
	if away == null: return "no way from Thrissur to Madurai"
	for v: Train in [coming, away]: v.dispatch_priority = 95; v.timetable.at_stop = false; v.timetable.index = 1
	var held := {VHILLS = 0, VCOAST = 0}
	for section: String in lines:
		var dir: int = -int(lines[section])
		var origin: Dictionary = planner._exit_station(w, section, -dir)
		var far: Dictionary = planner._exit_station(w, section, dir)
		if origin.is_empty() or far.is_empty() or origin.through_halt or far.through_halt: continue
		var edge := ""
		for e: String in w.single_line_sections:
			if w.single_line_sections[e] == section: edge = e; break
		for road: String in origin.platform_tracks:
			if not w.graph.allows(road, dir): continue
			local = Trial.service(w, "LOCAL", "memu3", [[origin.code, dir], [far.code, dir]], "12:00", 60.0)
			break
		if local == null: continue
		# On its way into the station, so that its roads are free.
		for e: String in w.single_line_sections:
			if w.single_line_sections[e] != section and w.graph.allows(e, dir) and planner._exit_station(w, w.single_line_sections[e], dir).get("code", "") == origin.code:
				w.place_train(local, e, w.graph.edges[e].length * .5, dir)
				break
		for v: Train in [coming, away]:
			var other: Train = away if v == coming else coming
			w.trains.erase(other.id)
			# Anywhere on the coast between the two; at the far station's outer end for the other.
			var places: Array = []
			if v == away:
				for st: Dictionary in w.stations:
					if planner.booked_way.comes_to(w, away, st.code): places.append(st.platform_tracks[0])
			else: places = far.platform_tracks
			for road: String in places:
				for d in [1, -1]:
					if not w.graph.allows(road, d): continue
					w.place_train(v, road, w.graph.edges[road].length * .5, d)
					var hold: Dictionary = planner._yield_single_line(w, local, section, {edge = edge, dir = dir}, far)
					if not hold.is_empty(): held[v.id] += 1
			w.trains[other.id] = other
		w.trains.erase("LOCAL"); local = null
	if held.VCOAST > 0: return "held %d times for a train on the coast" % held.VCOAST
	return true if held.VHILLS > 0 else "never held for the one that comes"
