extends RefCounted
## The bridges that carry the railway: their rows (game/rail_bridge_works.gd) and their parts (docs/rail-bridges.md).
const Works := preload("res://game/rail_bridge_works.gd")
const Styles := preload("res://game/geographic_bridge_styles.gd")
const Mass := preload("res://game/rail_bridge_mass.gd")
const GeoMesh := preload("res://game/geographic_mesh.gd")
static var _made: Array = []
static func _world() -> Array:
	var Kerala := preload("res://sim/layouts/kerala_coast.gd")
	Kerala.todays_railway(false); Kerala.chennai_line = false # (with that line on, by its own tables: test_chennai_works.gd)
	if _made.is_empty():
		var w = Kerala.build(true)
		var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
		geo.install_railway(w); geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
		_made = [w, geo]
	return _made

func test_every_bridge_has_its_row():
	var geo = _world()[1]
	for span: Dictionary in geo.bridges:
		var row := Works.row(span)
		if row.is_empty() or absf(float(row.end) - float(span.end)) > .1: return "%.0f has none: run tools/build_rail_bridges.gd" % span.start
		if Works.dropped(span): return "%.0f is still there" % span.start
	return geo.bridges.size() > 400

func test_no_pier_stands_more_than_a_real_span_from_the_next():
	for span: Dictionary in _world()[1].bridges:
		var row := Works.row(span); var last: float = span.start
		for c: float in row.joints + [span.end]:
			if c - last > 48.0: return "%.0f m without a pier at %.0f" % [c - last, last]
			if c - last < 3.0 and row.joints.size() > 0: return "%.1f m between piers at %.0f" % [c - last, last]
			last = c
	return true

## No pier's middle line comes nearer than 1.3 m to the edge of a road that passes below.
func test_no_pier_stands_in_a_road():
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(Works.FILE)).bridges:
		if float(row.get("clear", 9.0)) < 1.3: return "%.2f m from a pier to the road at %.0f" % [row.clear, row.start]
	return true

## Below the deck there is room: the land is lowered to a bed, and at the abutments it is still under the deck.
func test_the_land_lies_under_the_deck():
	var geo = _world()[1]; var bad := []
	for span: Dictionary in geo.bridges:
		var row := Works.row(span)
		if not row.has("bed"): continue
		var line: Array = row.bed.line
		for i in range(1, line.size() - 1):
			var p := Vector3(line[i][0], line[i][1], line[i][2])
			if p.y - geo.ground_at(p.x, p.z) < 1.3: bad.append(roundi(span.start)); break
	return true if bad.is_empty() else "%d bridges in the ground: %s" % [bad.size(), bad.slice(0, 8)]

## The hollow never takes the ground from under a track that has no bridge there.
func test_no_track_loses_its_bank():
	var w: RailWorld = _world()[0]; var bad := {}
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		for s in range(0, ceili(e.length), 5):
			var p: Vector3 = w.graph.position(id, s)
			if Works.ground(p.x, p.z, p.y - .15) > p.y - .3: continue
			var c := lerpf(e.chainage_start, e.chainage_end, s / e.length)
			if Works.on_bank(id) or _world()[1].bridge_at(c).is_empty(): bad["%s %.0f %.1f" % [id, c, p.y - Works.ground(p.x, p.z, p.y)]] = true
	return true if bad.is_empty() else "%d places: %s" % [bad.size(), bad.keys().slice(0, 40)]

func test_ground_outside_a_hollow_is_untouched():
	var row := {start = 0.0, end = 30.0, turn = .3, bed = {line = [[0, 10, 0], [30, 10, 0]], wide = [5, 5], reach = [10, 10], face = 2.0, deep = 5.0}}
	Works.use([row])
	var at := [Works.ground(15, 0, 9.2), Works.ground(15, 16, 9.2), Works.ground(-1, 0, 9.2), Works.ground(.5, 0, 9.2), Works.ground(15, 10, 9.2)]
	Works.use(null)
	return absf(at[0] - 5.0) < .01 and at[1] == 9.2 and at[2] == 9.2 and absf(at[3] - 8.0) < .01 and at[4] > 5.0 and at[4] < 9.2

## A stream's water stays on its bed under a bridge, also beside the abutment, and is free away from it.
func test_a_stream_does_not_climb_the_abutment():
	var row := {start = 0.0, end = 30.0, turn = 0.0, bed = {line = [[0, 10, 0], [30, 10, 0]], wide = [5, 5], reach = [10, 10], face = 2.0, deep = 5.0}}
	Works.use([row])
	var at := [Works.flood(15, 0), Works.flood(1, 0), Works.flood(1, 5), Works.flood(15, 12), Works.flood(15, 16), Works.flood(200, 0)]
	Works.use(null)
	return true if absf(at[0] - 5.3) < .01 and absf(at[1] - 5.3) < .01 and absf(at[2] - 5.3) < .01 and at[3] > 8.0 and at[4] == INF and at[5] == INF else str(at)

## A road beside the stream under a bridge has ground of its own: neither over the deeper bed nor in the abutment's slope.
func test_a_road_beside_the_stream_lies_on_its_ledge():
	var row := {start = 0.0, end = 30.0, turn = 0.0, stream = 1, bed = {line = [[0, 10, 0], [30, 10, 0]], wide = [5, 5], reach = [10, 10], face = 2.0, deep = 5.4, roads = [[8, 5.4, -12, 8, 5.4, 12, 2.0]]}}
	Works.use([row])
	var at := [Works.ground(8, 0, 9.2), Works.ground(6, 0, 9.2), Works.ground(15, 0, 9.2), Works.ground(1, 0, 9.2), Works.ground(8, 0, 4.9), Works.flood(8, 0)]
	Works.use(null)
	return true if absf(at[0] - 5.33) < .01 and absf(at[1] - 5.33) < .01 and absf(at[2] - 4.6) < .01 and at[3] > 7.0 and at[4] == 4.9 and at[5] < 5.0 else str(at)

func test_no_road_under_a_bridge_floats_or_drowns():
	var geo = _world()[1]; var bad := []; var looked := 0
	for span: Dictionary in geo.bridges:
		var row := Works.row(span)
		if not row.has("bed"): continue
		for r: Array in row.bed.get("roads", []):
			var m := Vector2(r[0] + r[3], r[2] + r[5]) * .5; var level: float = (r[1] + r[4]) * .5; var off: float = level - geo.ground_at(m.x, m.y)
			var had := Works.swap({}); var land: float = geo.ground_at(m.x, m.y); Works.swap(had)
			var q := Works._place(row.parsed, m); var wet: float = Works.flood(m.x, m.y) - level if absf(q.b) < row.bed.wide[0 if q.b < 0.0 else 1] else -1.0
			looked += 1
			if off < -.1 or off > .2 and land > level or wet > -.3: bad.append("%d %.0f,%.0f %+.2f land %+.2f water %+.2f" % [roundi(span.start), m.x, m.y, off, land - level, wet])
	print("LEDGES %d pieces" % looked)
	return true if bad.is_empty() else "%d places: %s" % [bad.size(), bad.slice(0, 40)]

## Two roads side by side: each trough ends halfway, and neither has a wall between them.
func test_neighbouring_troughs_meet_and_never_overlap():
	var t := Styles.trough(2.42, 1.9); var high := 0
	for q: Vector2 in t:
		if q.x > 1.9001 or q.x < -2.4201: return "It reaches %.2f" % q.x
		if q.y > .1: high += 1
	return high == 2

## Every pier type is a mass: no part of its shaft thinner than 1.2 m, and as wide as the deck needs.
func test_piers_are_thick():
	for pier: String in ["masonry", "twin_column", "cylinder_pair", "portal", "hammerhead", "wall"]:
		var batch := GeoMesh.new(); var geo := Flat.new()
		Styles._pier(batch, geo, {p = Vector3(0, 9, 0), r = Vector3.RIGHT, left = Styles.HALF, right = Styles.HALF, gap = [99.0, 99.0]}, {}, Vector3.ZERO, {deck = "plate_girder", span_m = 18.3, pier = pier})
		var box: AABB = (batch.surfaces[Mass.KIND] as SurfaceTool).commit().get_aabb()
		if box.size.x < 4.8 or box.size.z < 1.5: return "%s: %s" % [pier, box.size]
		if box.position.y > -.9: return "%s stands on the ground, not in it: %.2f" % [pier, box.position.y]
	return true
class Flat:
	func ground_at(_x, _z): return 0.0
	func height_at(_x, _z): return 0.0
