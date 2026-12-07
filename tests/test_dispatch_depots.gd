extends RefCounted
## Depot and yard tracks on the dispatcher's maps, and the rakes on them (faults pass,
## 6 Dec 2026): a positioning rake on Ernakulam's yard line (ERS_DEPOT_LY_LEAD0, whose
## ends lie on two lines' axes) was drawn by the straightened diagram on a line 289 km
## long, at Karuvatta, nowhere near Ernakulam. Every depot and yard track must be on
## both maps, where it was laid, and a train on it must be drawn there.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Survey := preload("res://tools/survey_plan_map_depots.gd")
static var _world: RailWorld

func _built() -> RailWorld:
	Kerala.todays_railway(false)   # the day's railway, every line on
	if _world == null: _world = Kerala.build()
	return _world

func _yards(w: RailWorld) -> Array:
	return w.graph.edges.keys().filter(func(id): return Survey.yard_edge(w, id))

func test_every_depot_and_yard_track_is_on_the_plan_map_where_it_was_laid():
	var w := _built()
	var yards := _yards(w)
	if yards.size() < 60: return "Only %d depot and yard tracks found" % yards.size()
	var map = preload("res://game/dispatch_plan_map.gd").new()
	map.world = w; map.size = Vector2(1000, 600); map._index()
	map.span = 100.0; map._sync()     # true scale: nothing spread
	var bad := []
	for id: String in yards:
		if not map._medges.has(id): bad.append(id + " missing"); continue
		for f in [0.0, .5, 1.0]:
			var laid: Vector3 = w.graph.position(id, w.graph.edges[id].length * f)
			var apart: float = map._edge_world(id, f).distance_to(Vector2(laid.x, laid.z))
			if apart > .5: bad.append("%s %.1f m off" % [id, apart]); break
	map.free()
	return true if bad.is_empty() else "Plan map: %s" % [bad.slice(0, 8)]

func test_the_diagram_draws_no_track_across_two_lines():
	var w := _built()
	var map = preload("res://game/dispatch_canvas.gd").new()
	map.world = w
	map._index()
	var bad := []
	for id: String in map._edges:
		var e: Dictionary = map._edges[id]
		var span: float = absf(e.end - e.start)
		var length: float = w.graph.edges[id].length
		if span > length * 2.0 + 50.0: bad.append("%s %.0f m for %.0f" % [id, span, length])
	# The yard line starts at the yard's north node and runs north from it, on the coast's strip.
	var lead: Dictionary = map._edges["ERS_DEPOT_LY_LEAD0"]
	var yard_n: float = map._d(float(w.graph.nodes["ERS_YARD_N"].get("chainage", 0.0)))
	var near: float = minf(absf(lead.start - yard_n), absf(lead.end - yard_n))
	map.free()
	if not bad.is_empty(): return "Diagram: %s" % [bad]
	if near > 1.0: return "Yard line drawn %.0f m from the yard's node" % near
	return true

func test_a_rake_on_any_depot_or_yard_track_is_drawn_on_both_maps():
	var w := _built()
	var plan = preload("res://game/dispatch_plan_map.gd").new()
	plan.world = w; plan.size = Vector2(1000, 600); plan._index()
	var diagram = preload("res://game/dispatch_canvas.gd").new()
	diagram.world = w; diagram.size = Vector2(1000, 600); diagram._index()
	var t := Train.new("RAKE", 100.0)
	var bad := []
	for id: String in _yards(w):
		var length: float = w.graph.edges[id].length
		w.place_train(t, id, length * .6, 1)
		t.lifecycle = "active"
		w.trains[t.id] = t
		plan.focus_train(t.id); plan.span = 1600.0; plan._sync()
		var head: Vector2 = plan._edge_p(id, .6)
		if not plan._visible_edge(id) or not Rect2(Vector2.ZERO, plan.size).has_point(head): bad.append("plan " + id)
		diagram.focus_train(t.id)
		var at: Vector2 = diagram._edge_p(id, .6)
		if not diagram._visible_edge(id) or at.x < 0.0 or at.x > diagram.size.x: bad.append("diagram " + id)
	w.trains.erase(t.id)
	plan.free(); diagram.free()
	return true if bad.is_empty() else "Not drawn: %s" % [bad.slice(0, 10)]
