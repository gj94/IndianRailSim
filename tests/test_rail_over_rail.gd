extends RefCounted
## One track over another (game/rail_over_rail.gd): found on the railway itself, the bridge's piers off the
## tracks below, the wires below with their supports out of the bridge and room under its slab.
const Over := preload("res://game/rail_over_rail.gd")
const Layout := preload("res://game/geographic_ohe_layout.gd")
const Deck := preload("res://game/geographic_bridge_deck.gd")
const Maps := preload("res://tests/test_mapped_loops.gd")
const AIR := .2   # between the carrying cable and the slab over it

func _pair(height: float, degrees: float) -> TrackGraph:
	var g := TrackGraph.new()
	g.add_node("a", Vector3(-300, 0, 0)); g.add_node("b", Vector3(300, 0, 0)); g.add_edge("low", "a", "b")
	var d := Vector3(cos(deg_to_rad(degrees)), 0, sin(deg_to_rad(degrees))) * 300.0
	g.add_node("c", Vector3(0, height, 0) - d); g.add_node("d", Vector3(0, height, 0) + d); g.add_edge("high", "c", "d")
	return g

func test_a_track_over_another_is_found_and_a_crossing_on_the_level_is_not():
	var found := Over.find(_pair(8.0, 40.0))
	if found.size() != 1: return "found %s" % [found]
	var f: Dictionary = found[0]
	if f.over != "high" or f.under != "low" or absf(f.gap - 8.0) > .01 or absf(f.s - 300.0) > .1 or absf(f.t - 300.0) > .1: return "%s" % f
	if not Over.find(_pair(0.0, 40.0)).is_empty(): return "a crossing on the level taken for a bridge"
	return true

func test_a_pier_stands_beside_the_track_below_never_on_it():
	var g := _pair(8.0, 40.0); var places := Over.find(g)
	var pier := func(x: float, z: float) -> PackedVector2Array: return PackedVector2Array([Vector2(x - 1, z - 1), Vector2(x + 1, z - 1), Vector2(x + 1, z + 1), Vector2(x - 1, z + 1)])
	if Over.pier_clear(g, places, "high", pier.call(3.0, 0.0)): return "a pier on the track"
	if Over.pier_clear(g, places, "high", pier.call(3.0, 3.4)): return "a pier 2.4 m from the track's middle"
	if not Over.pier_clear(g, places, "high", pier.call(3.0, 4.0)): return "a pier 3 m off is refused"
	return true

func test_wires_and_supports_keep_out_of_every_railway_bridge():
	var w = Maps.world(true)
	var layout = Layout.new(w)
	if layout.rail_bridges.is_empty(): return "no track over another: the flyover at Podanur is gone"
	for place: Dictionary in layout.rail_bridges:
		var e: Dictionary = w.graph.edges[place.under]
		var c: float = lerpf(e.chainage_start, e.chainage_end, place.t / e.length)
		var middle: Vector3 = w.graph.position(place.over, place.s)
		if is_nan(layout.deck_over(Vector2(middle.x, middle.z), w.graph.position(place.under, place.t).y)): return "the bridge of %s is no deck to the wires" % place.over
		for row: float in layout.rows:
			if absf(row - c) > 90.0: continue
			var plan: Dictionary = layout._support(place.under, row, Vector3.ZERO, false)
			if not plan.is_empty() and not plan.get("soffit", false) and not layout._clear_of_decks(plan, Vector3.ZERO): return "a support of %s stands in the bridge of %s" % [place.under, place.over]
		var least := INF
		for span: Dictionary in layout.wire_spans(place.under, maxf(0.0, place.t - 40.0), minf(e.length, place.t + 40.0), Vector3.ZERO):
			for i in span.messengers.size() - 1:
				for k in 8:
					var m: Vector3 = span.messengers[i].lerp(span.messengers[i + 1], k / 8.0)
					var deck: float = layout.deck_over(Vector2(m.x, m.z), m.y - Layout.CONTACT - Layout.SYSTEM, Deck.HALF_WIDTH)
					if not is_nan(deck): least = minf(least, deck - Layout.GIRDER - m.y)
		if least < AIR: return "%.2f m between the carrying cable of %s and the bridge of %s over it (%.2f m rail over rail)" % [least, place.under, place.over, place.gap]
	return true
