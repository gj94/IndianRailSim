extends "res://sim/dispatch_planner.gd"
## The rule the lines to Madurai and Pollachi need before they carry services, tried outside
## `sim/` (docs/extension-plan.md, section 13; used by tools/trial_ring_guard.gd only).
## The whole railway is a ring now, so the next call can be reached both ways round: at
## Nagercoil Jn a train for Tovalai, 9.7 km on, "can reach its next call" by Thiruvananthapuram,
## Shoranur, Pollachi and Madurai too, and when the short way is taken for a moment and the
## long one is free, the dispatcher sends it round (L231, 388 min late, 24 Dec 2026).
## Rule: a road whose way to the next call is over DETOUR longer than another road's offered
## at the same signal is no road for the train.
const DETOUR := 100000.0
static var refused := {}

func candidates(w, t: Train, signal_id: String, platform: String = "") -> Array:
	var result: Array = super.candidates(w, t, signal_id, platform)
	if result.size() < 2 or t.timetable == null:return result
	var stop: Dictionary = t.timetable.stop_ahead()
	var least := INF
	var ways := []
	for entry in result:
		var way := INF
		if entry.eligible:
			way = 0.0
			if entry.stop.is_empty() and not entry.option.edges.any(func(e): return e.edge == stop.block and e.dir == stop.direction):
				var last: Dictionary = entry.option.edges[-1]
				way = w._stop_distance(last.edge, last.dir, w.graph.entry_s(last.edge, last.dir), stop, [])
		ways.append(way); least = minf(least, way)
	for i in result.size():
		if is_inf(ways[i]) or ways[i] <= least + DETOUR:continue
		result[i].eligible = false; result[i].available = false
		result[i].reason = "That way to %s is %.0f km longer" % [stop.name, (ways[i] - least) / 1000.0]
		if not refused.has(t.id + signal_id):
			refused[t.id + signal_id] = true
			print("RING GUARD %s %s at %s: not by %s, %.0f km longer" % [w.clock_text(), t.id, signal_id, result[i].destination, (ways[i] - least) / 1000.0])
	return result
