extends RefCounted
## The route index is kept between steps while no route changes. It must be
## the index a full rebuild would give, however a route came to change.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func _world() -> RailWorld:
	var w := Kerala.build_traffic()
	for i in 240: w.step(1.0 / 60.0)
	return w

func test_index_is_kept_while_routes_stand_and_matches_a_fresh_one():
	var world_script = load("res://sim/rail_world.gd")
	var w := _world()
	world_script.verify_route_index = true
	world_script.route_index_mismatches = 0; world_script.route_index_kept = 0; world_script.route_index_rebuilds = 0
	for i in 60 * 120:
		# Halfway, put back one standing route through the world (the test layout's
		# traffic may change none of its own in two minutes): a rebuild must follow.
		if i == 60 * 60:
			for sig in w.signals.values():
				if not sig.route.is_empty() and sig.owner == "":
					w.set_signal(sig.id, false); break
		w.step(1.0 / 60.0)
	world_script.verify_route_index = false
	if world_script.route_index_mismatches != 0: return "Kept index differed from a fresh one %d times" % world_script.route_index_mismatches
	if world_script.route_index_kept < 60 * 60: return "Index was rebuilt on almost every step (kept %d of 7200)" % world_script.route_index_kept
	if world_script.route_index_rebuilds == 0: return "No route changed in two minutes of traffic"
	return true

## With RailWorld.trust_signal_writes off, the step reads every signal and so
## notices any change; with it on (the default since Job D), code that changes
## signals without the world's methods calls native_invalidate() first.
func test_a_route_cleared_behind_the_worlds_back_is_noticed():
	var world_script = load("res://sim/rail_world.gd")
	world_script.trust_signal_writes = false
	var result = _cleared_behind_its_back(false)
	world_script.trust_signal_writes = true
	return result

func test_with_trusted_writes_a_route_cleared_behind_its_back_is_noticed_after_native_invalidate():
	return _cleared_behind_its_back(true)

func _cleared_behind_its_back(invalidate: bool):
	var w := _world()
	var victim := ""
	for sig in w.signals.values():
		if not sig.route.is_empty() and sig.owner == "": victim = sig.id
	if victim.is_empty(): return "No standing route to clear"
	var edge: String = w.signals[victim].route[0].edge
	if w._reservation_directions().get(edge, 0) == 0: return "Route was not indexed"
	# As a test or a restored save would: no world method is called.
	w.signals[victim].route = []
	if invalidate:w.native_invalidate()
	w.step(1.0 / 60.0)
	var world_script = load("res://sim/rail_world.gd")
	world_script.verify_route_index = true; world_script.route_index_mismatches = 0
	w._cache_occupancy = true
	w._index_route_claims()
	w._cache_occupancy = false
	world_script.verify_route_index = false
	return world_script.route_index_mismatches == 0

func test_a_route_swapped_for_another_is_noticed():
	var world_script = load("res://sim/rail_world.gd")
	world_script.trust_signal_writes = false
	var result = _swapped()
	world_script.trust_signal_writes = true
	return result

func _swapped():
	var w := _world()
	var world_script = load("res://sim/rail_world.gd")
	for sig in w.signals.values():
		if sig.route.size() < 1 or sig.owner != "": continue
		var options: Array = w.route_options(sig.id).filter(func(o): return o.destination != sig.destination)
		if options.is_empty(): continue
		sig.route = options[0].edges.duplicate(true); sig.destination = options[0].destination
		w.step(1.0 / 60.0)
		world_script.verify_route_index = true; world_script.route_index_mismatches = 0
		w._cache_occupancy = true
		w._index_route_claims()
		w._cache_occupancy = false
		world_script.verify_route_index = false
		return world_script.route_index_mismatches == 0
	return true
