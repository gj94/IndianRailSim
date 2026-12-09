extends RefCounted
## Placement rules of game/land_scenery.gd (agent land, docs/land-scenery.md) on
## synthetic tiles: a straight railway along z = 60 at a chosen chainage, sloping
## midland ground, houses beside a lane, paddy, a canal and a lake.
const Land := preload("res://game/land_scenery.gd")
const Chunk := preload("res://game/geographic_scenery_chunk.gd")
const Library := preload("res://game/scenery_library.gd")
const RAIL_Z := 60.0

class Geo:
	var station_sites := {}
	var vegetation_clearance = null
	var s := 460000.0 # Kottayam line, km 60 (rubber country)
	var base := 12.0  # ground height at the line
	func height_at(x: float, z: float) -> float: return base + absf(z - 60.0) * .03 + sin(x * .01) * 1.5
	func ground_at(x: float, z: float) -> float: return height_at(x, z)
	func nearest_rail(x: float, z: float) -> Dictionary: return {distance = absf(z - 60.0), s = s + x, height = base, bridge = false}

class Assets:
	var catalog := {}

func _chunk(tile_x: int, s: float = 460000.0, base: float = 12.0, land: int = 0) -> Chunk:
	var assets := Assets.new()
	var geo := Geo.new(); geo.s = s; geo.base = base
	var c := Chunk.new(geo, {}, assets)
	c.origin = Vector3(tile_x * 512, 0, 0)
	c.mask.resize(4096); c.mask.fill(land)
	c.library = Library.new(null)
	c.root = Node3D.new()
	return c

func _trees(c, kind: String) -> Array:
	return c.library.placements.get(kind, []) + c.library.far_placements.get(kind, [])

func _done(c) -> void:
	c.root.free()

func test_regions_put_each_thing_where_it_works():
	if Land.rubber_country(400000.0 + 59090.0) < .95: return "No rubber at Kottayam"
	if Land.rubber_country(400000.0 + 84588.0) < .95: return "No rubber at Tiruvalla"
	if Land.rubber_country(244155.0) < .95: return "No rubber at Kuzhithurai"
	if Land.rubber_country(8432.0) > 0.0 or Land.rubber_country(57663.0) > 0.0: return "Rubber on the Kochi or Alappuzha coast"
	if Land.rubber_country(800000.0 + 43649.0) > 0.0: return "Rubber on the Palakkad line"
	if Land.kuttanad(70000.0) < .95 or Land.kuttanad(400000.0 + 76983.0) < .95: return "Kuttanad missing"
	if Land.kuttanad(141659.0) > 0.0: return "Kuttanad at Kollam"
	if Land.net_country(8432.0) < .95 or Land.net_country(141659.0) < .95: return "No Chinese nets at Kumbalam or Kollam"
	if Land.net_country(57663.0) > 0.0 or Land.net_country(-100000.0) > 0.0: return "Chinese nets inland"
	if Land.line_of(-150000.0) != -1 or Land.line_of(100000.0) != 0 or Land.line_of(459000.0) != 1 or Land.line_of(1645000.0) != 4: return "Line slots wrong"
	return true

func test_rubber_rows_keep_off_the_railway_and_stay_in_their_tile():
	var c := _chunk(0)
	var counts := {rubber_holdings = 0, rubber = 0, models = 0, smokehouse = 0}
	Land._rubber(c, {}, counts)
	var trees := _trees(c, "land_rubber_tree")
	if trees.size() < 150: return "Too few rubber trees in rubber country: %d (%s)" % [trees.size(), counts]
	if counts.models > Land.MODEL_TREES: return "Model trees over the cap: %d" % counts.models
	for t: Transform3D in trees:
		var p := t.origin
		if p.x < 1 or p.z < 1 or p.x > 511 or p.z > 511: return "Rubber tree outside its tile at %s" % p
		if absf(p.z - RAIL_Z) < 18.0: return "Rubber tree %.1f m from the line" % absf(p.z - RAIL_Z)
	# Billboards only beyond the model band.
	for t: Transform3D in c.library.placements.get("land_rubber_tree", []):
		if absf(t.origin.z - RAIL_Z) >= Land.RUBBER_MESH_RAIL: return "Model rubber tree beyond the model band"
	# The holdings are taken: a garden tree may not be planted between the rows.
	var inside := 0
	for t: Transform3D in trees:
		var q := Vector2(t.origin.x + 1.7, t.origin.z)
		if not c.occupancy.clear(q, 2.6): inside += 1
	if inside < trees.size() * .8: return "Holdings not reserved against garden planting (%d of %d)" % [inside, trees.size()]
	_done(c)
	return true

func test_rubber_trees_are_spaced_in_rows():
	var c := _chunk(0)
	Land._rubber(c, {}, {rubber_holdings = 0, rubber = 0, models = 0, smokehouse = 0})
	var trees := _trees(c, "land_rubber_tree")
	for i in trees.size():
		for j in range(i + 1, trees.size()):
			var d: float = Vector2(trees[i].origin.x, trees[i].origin.z).distance_to(Vector2(trees[j].origin.x, trees[j].origin.z))
			if d < 2.2: return "Two rubber trees %.2f m apart" % d
	_done(c)
	return true

func test_rubber_stays_off_the_coast_and_the_flats():
	for spec in [[8432.0, 12.0], [460000.0, -12.0]]:
		var c := _chunk(0, spec[0], spec[1])
		Land._rubber(c, {}, {rubber_holdings = 0, rubber = 0, models = 0, smokehouse = 0})
		if not _trees(c, "land_rubber_tree").is_empty(): return "Rubber at s %.0f on ground %.1f m" % spec
		_done(c)
	var paddy := _chunk(0, 460000.0, 12.0, 2)
	Land._rubber(paddy, {}, {rubber_holdings = 0, rubber = 0, models = 0, smokehouse = 0})
	if not _trees(paddy, "land_rubber_tree").is_empty(): return "Rubber on paddy"
	_done(paddy)
	return true

func test_each_tree_belongs_to_one_tile_and_rebuilds_the_same():
	var seen := {}
	for tile in [0, 1]:
		var c := _chunk(tile)
		Land._rubber(c, {}, {rubber_holdings = 0, rubber = 0, models = 0, smokehouse = 0})
		for t: Transform3D in _trees(c, "land_rubber_tree"):
			var key := Vector2i(roundi(t.origin.x + c.origin.x), roundi(t.origin.z))
			if seen.has(key): return "Tree at %s built by two tiles" % key
			seen[key] = true
		_done(c)
	var first := _chunk(1); var second := _chunk(1)
	Land._rubber(first, {}, {rubber_holdings = 0, rubber = 0, models = 0, smokehouse = 0})
	Land._rubber(second, {}, {rubber_holdings = 0, rubber = 0, models = 0, smokehouse = 0})
	if _trees(first, "land_rubber_tree") != _trees(second, "land_rubber_tree"): return "A rebuilt tile planted different rubber"
	_done(first); _done(second)
	return true

func _houses(c) -> void:
	for k in 12:
		var centre := Vector2(24 + k * 40, 130.0)
		var ring := PackedVector2Array([centre + Vector2(-4.5, -4), centre + Vector2(4.5, -4), centre + Vector2(4.5, 4), centre + Vector2(-4.5, 4)])
		c.occupancy.add_polygon(ring, .6, "house%d" % k)
		c.rendered_buildings.append({id = "house%d" % k, tags = {"building": "house"}, ring = ring, centre = centre, floor_y = 3.0, detail = {}})

func test_areca_groups_stand_beside_the_houses_not_in_them():
	var c := _chunk(0, -100000.0) # Kozhikode line: areca in half the gardens
	_houses(c)
	var counts := {areca = 0, pepper = 0, models = 0}
	Land._areca(c, {}, counts)
	var palms: Array = _trees(c, "land_areca_palm") + _trees(c, "land_areca_pepper_palm")
	if palms.size() < 12: return "Too few areca palms by twelve houses: %d" % palms.size()
	for t: Transform3D in palms:
		var p := Vector2(t.origin.x, t.origin.z)
		if absf(p.y - RAIL_Z) < 20.0: return "Areca %.1f m from the line" % absf(p.y - RAIL_Z)
		for house in c.rendered_buildings:
			if Geometry2D.is_point_in_polygon(p, house.ring): return "Areca inside %s" % house.id
			if p.distance_to(house.centre) > 32.0: continue
	_done(c)
	return true

func test_paddy_country_gets_stacks_pumps_and_no_rice_on_the_canal():
	var c := _chunk(0, 70000.0, 2.0, 2) # Kuttanad, all paddy
	# A yard strip of garden land with houses along z 130 (class 0 there).
	for z in range(14, 19):
		for x in 64: c.mask[z * 64 + x] = 0
	_houses(c)
	# A canal along z = 300 across the tile.
	c.tile_features = [{kind = "stream", id = "canal", tags = {"waterway": "canal"}, geometry = {type = "LineString", coordinates = [[-20.0, 230.0], [540.0, 230.0]]}}]
	var out := {}
	var counts := {hay = 0, laterite = 0, pump = 0, scarecrow = 0, ducks = 0}
	Land._houses(c, out, counts)
	Land._fields(c, out, counts)
	if counts.hay < 1: return "No straw stacks by paddy houses: %s" % counts
	if counts.pump < 1: return "No pump house on the canal: %s" % counts
	for kind: String in out:
		for t: Transform3D in out[kind]:
			var p := t.origin
			if p.x < 0 or p.z < 0 or p.x > 512 or p.z > 512: return "%s outside the tile" % kind
			if absf(p.z - RAIL_Z) < 22.0: return "%s %.1f m from the line" % [kind, absf(p.z - RAIL_Z)]
			if kind == "land_pump_shed" and absf(p.z - 230.0) < 3.0: return "Pump house in the canal"
	_done(c)
	return true

func _lake(c, centre: Vector2, size: Vector2, water: String) -> void:
	var ring := [[centre.x - size.x, centre.y - size.y], [centre.x + size.x, centre.y - size.y], [centre.x + size.x, centre.y + size.y], [centre.x - size.x, centre.y + size.y], [centre.x - size.x, centre.y - size.y]]
	var feature := {kind = "water", id = "lake", tags = {"natural": "water", "water": water}, water_height = 0.5, geometry = {type = "Polygon", coordinates = [ring]}}
	c.tile_features.append(feature)
	c.water_levels.append({geometry = feature.geometry, height = .5})

func test_chinese_nets_stand_at_the_bank_over_open_water():
	var c := _chunk(0, 8000.0, -2.0) # Kumbalam: a low bank
	_lake(c, Vector2(256, 330), Vector2(200, 120), "lake")
	var out := {}
	var counts := {nets = 0, barges = 0, hyacinth = 0}
	Land._waters(c, out, counts)
	var nets: Array = out.get("land_cheena_vala", [])
	if nets.is_empty(): return "No Chinese nets on a Kochi backwater: %s" % counts
	if nets.size() > 5: return "Too many nets on one tile: %d" % nets.size()
	for t: Transform3D in nets:
		var p := Vector2(t.origin.x, t.origin.z)
		var front := Vector2(-t.basis.z.x, -t.basis.z.z).normalized()
		for f in [4.0, 12.0, 18.0]:
			if not c._inside(p + front * f, c.water_levels[0].geometry): return "Net over dry land at %s" % p
		if c._inside(p - front * 2.5, c.water_levels[0].geometry): return "Net deck not on the bank at %s" % p
		for u: Transform3D in nets:
			if u != t and Vector2(u.origin.x, u.origin.z).distance_to(p) < 22.0: return "Nets crowded"
	for t: Transform3D in out.get("land_hyacinth_mat", []):
		if not c._inside(Vector2(t.origin.x, t.origin.z), c.water_levels[0].geometry): return "Hyacinth on land"
	_done(c)
	return true

func test_no_nets_on_an_inland_pond_and_hyacinth_floats():
	var c := _chunk(0, 300000.0, 1.0) # beyond the coast line's nets
	_lake(c, Vector2(256, 330), Vector2(200, 120), "lake")
	var out := {}
	var counts := {nets = 0, barges = 0, hyacinth = 0}
	Land._waters(c, out, counts)
	if counts.nets > 0: return "Chinese net outside net country"
	for t: Transform3D in out.get("land_hyacinth_mat", []):
		if absf(t.origin.y - .5) > .1: return "Hyacinth not at the water level"
	_done(c)
	return true

func test_props_are_drawn_without_shadows_for_small_things():
	var c := _chunk(0)
	for kind in ["land_scarecrow", "land_cheena_vala"]: c.library.meshes[kind] = [{mesh = BoxMesh.new(), transform = Transform3D.IDENTITY}]
	var out := {}
	Land._put(out, "land_scarecrow", Vector3(100, 0, 150), 0.0)
	Land._put(out, "land_cheena_vala", Vector3(300, 0, 300), 0.0)
	Land._emit(c, out)
	var seen := {}
	for node in c.root.get_children():
		if not node is MultiMeshInstance3D: continue
		var kind := str(node.get_meta("scenery_kind"))
		seen[kind] = true
		var shadow: bool = node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if shadow != bool(Land.PROPS[kind][1]): return "%s shadow setting wrong" % kind
		if node.visibility_range_end != float(Land.PROPS[kind][0]): return "%s range wrong" % kind
	if seen.size() != 2: return "Props not drawn: %s" % seen
	_done(c)
	return true
