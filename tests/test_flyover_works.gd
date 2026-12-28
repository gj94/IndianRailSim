extends RefCounted
## Where one line passes over another (game/flyover_works.gd, docs/flyover-works.md).
const Works := preload("res://game/flyover_works.gd")
const Over := preload("res://game/rail_over_rail.gd")
const Furniture := preload("res://game/lineside_furniture_view.gd")

static var _made: Array = []
static func _world() -> Array:
	# (The runner starts each test on the old map, and the land is read by the same switches.)
	var Kerala := preload("res://sim/layouts/kerala_coast.gd")
	Kerala.todays_railway(false)
	if _made.is_empty():
		var w = Kerala.build(true)
		var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
		geo.install_railway(w)
		_made = [w, geo]
	return _made

## The file is of the railway as it is built now.
func test_every_line_over_a_line_has_its_works():
	var w: RailWorld = _world()[0]
	var found: Array = Over.find(w.graph)
	if found.is_empty(): return "no line passes over another"
	for place: Dictionary in found:
		var e: Dictionary = w.graph.edges[place.over]
		var chain: float = lerpf(e.chainage_start, e.chainage_end, place.s / e.length)
		var works: Dictionary = Works.at(chain)
		if works.is_empty() or chain < works.open[0] or chain > works.open[1]: return "%s has no works at %.0f: run tools/build_flyover_works.gd" % [place.over, chain]
		var p: Vector3 = w.graph.position(place.over, place.s)
		if Works.place(works, chain).distance_to(p) > .3: return "%s has moved: run tools/build_flyover_works.gd" % place.over
	return true

## Nothing built stands within 2.2 m of a lower track's middle, and no earth lies on it.
func test_the_lower_tracks_are_clear():
	var w: RailWorld = _world()[0]; var geo = _world()[1]; var looked := 0
	for works: Dictionary in Works.works():
		for low: Dictionary in works.low:
			for wall: Dictionary in works.walls:
				for i in range(1, wall.points.size()):
					var a := Vector2(wall.points[i - 1][0], wall.points[i - 1][1]); var b := Vector2(wall.points[i][0], wall.points[i][1])
					for k in 5:
						looked += 1
						var d: float = Works.beside(low.line, low.at, a.lerp(b, k * .25)).d
						if d < 2.2 + .5: return "a wall %.2f m from a lower track" % d
			for p: Vector3 in low.line:
				for x in [-2.0, 0.0, 2.0]:
					if geo.ground_at(p.x + x, p.z) > p.y + .3: return "earth over a lower track at %.0f, %.0f" % [p.x, p.z]
	return true if looked > 100 else "only %d places looked at" % looked

## The upper track has ground under it wherever it is not on a bridge.
func test_the_upper_track_stands_on_its_bank():
	var geo = _world()[1]; var looked := 0
	for works: Dictionary in Works.works():
		var s: float = works.from
		while s < works.to:
			if s < works.open[0] - Works.BEHIND - .5 or s > works.open[1] + Works.BEHIND + .5:
				if geo.bridge_at(s).is_empty():
					var p := Works.place(works, s); looked += 1
					if geo.ground_at(p.x, p.z) < p.y - .6: return "%.2f m of air under the track at %.0f" % [p.y - geo.ground_at(p.x, p.z), s]
			s += 2.0
	return true if looked > 50 else "only %d places looked at" % looked

## No tuft or marker of the cess stands on a bridge.
func test_nothing_grows_on_a_deck():
	var geo = _world()[1]
	for works: Dictionary in Works.works():
		if not Furniture._bridge_between(geo, works.open[0] + 1.0, works.open[0] + 2.0): return "the deck is not seen as one"
		if Furniture._bridge_between(geo, works.from + 1.0, works.from + 2.0) and geo.bridge_at(works.from + 1.5).is_empty(): return "a bridge seen where none is"
	return true
