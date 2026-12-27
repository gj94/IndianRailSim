extends RefCounted
## The scenery's native answers (tools/native/railcore/src/rail_ground.cpp) are the
## script's, bit for bit: nearest rail and road, terrain height, graded ground, and what
## planting keeps clear of.
const Native := preload("res://sim/native_core.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const GeoData := preload("res://game/geographic_data.gd")
const Occupancy := preload("res://game/geographic_scenery_occupancy.gd")
static var _geo
static var _world

static func _data():
	if _geo == null:
		_world = Kerala.build()
		_geo = GeoData.new(_world.scenery.route)
		_geo.install_railway(_world)
	return _geo

func _points(count: int) -> Array:
	var geo = _data()
	var rng := RandomNumberGenerator.new(); rng.seed = 41
	var out := []
	for i in count:
		var seg: Dictionary = geo.segments[rng.randi() % geo.segments.size()]
		var reach: float = [2.0, 12.0, 40.0, 150.0, 900.0, 20000.0][i % 6]
		out.append(Vector2(seg.a.x + rng.randf_range(-reach, reach), seg.a.z + rng.randf_range(-reach, reach)))
	return out

func test_ground_answers_are_the_scripts() -> Variant:
	if not Native.scenery(): return "the native scenery classes are missing"
	var geo = _data()
	var ringed := 0
	for p: Vector2 in _points(6000):
		# (positions as the scenery asks them: doubles that need not fit a Vector2)
		var x := p.x + .1; var z := p.y - .3
		var a: Dictionary = geo.nearest_rail(x, z); var b: Dictionary = geo._script_nearest_rail(x, z)
		if a != b: return "nearest rail at %s: %s, script %s" % [p, a, b]
		if geo.rail_distance(x, z) != b.distance: return "rail distance at %s" % p
		if geo.height_at(x, z) != geo._script_height(x, z): return "height at %s: %.17f, script %.17f" % [p, geo.height_at(x, z), geo._script_height(x, z)]
		var g: float = geo.ground_at(x, z); var s: float = geo._script_ground(x, z)
		if g != s: return "ground at %s: %.17f, script %.17f" % [p, g, s]
		if b.distance < 100.0: ringed += 1
	return true if ringed > 2000 else "too few points beside the railway: %d" % ringed

func test_support_answers_are_the_scripts() -> Variant:
	var support = _data().formation_support
	var native: RefCounted = support._native
	if native == null: return "the support has no native index"
	var script = preload("res://game/geographic_formation_support.gd").new()
	for segment in support.roads:
		var bounds := Rect2(Vector2(segment.a.x, segment.a.z), Vector2.ZERO).expand(Vector2(segment.b.x, segment.b.z)).grow(script.BATTER_END)
		for x in range(floori(bounds.position.x / 64.0), floori(bounds.end.x / 64.0) + 1):
			for z in range(floori(bounds.position.y / 64.0), floori(bounds.end.y / 64.0) + 1):
				if not script.bins.has(Vector2i(x, z)): script.bins[Vector2i(x, z)] = []
				script.bins[Vector2i(x, z)].append(segment)
	for p: Vector2 in _points(6000):
		if support.nearest(p) != script.nearest(p): return "nearest road at %s: %s, script %s" % [p, support.nearest(p), script.nearest(p)]
	return true

func test_clearance_answers_are_the_scripts() -> Variant:
	var native = Occupancy.new()
	Native.scenery_off = true
	var script = Occupancy.new()
	Native.scenery_off = false
	if native._native == null or script._native != null: return "one native and one script store expected"
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for i in 500:
		var at := Vector2(rng.randf_range(0, 512), rng.randf_range(0, 512))
		var to := at + Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		var half := rng.randf_range(.5, 5.0); var owner := "o%d" % i
		if i % 2 == 0:
			native.add_road(at, to, half, owner); script.add_road(at, to, half, owner)
		else:
			var ring := PackedVector2Array([at, at + Vector2(9, rng.randf_range(-4, 4)), at + Vector2(12, 9), at + Vector2(rng.randf_range(-3, 3), 11)])
			native.add_polygon(ring, half * .1, owner); script.add_polygon(ring, half * .1, owner)
	var line := PackedVector3Array([Vector3(3, 0, 4), Vector3(90, 0, 60), Vector3(200, 0, 300)])
	native.add_line(line, 3.15); script.add_line(line, 3.15)
	var clear := 0
	for i in 20000:
		var p := Vector2(rng.randf_range(-20, 530), rng.randf_range(-20, 530)); var radius := rng.randf_range(-1.0, 6.0)
		var said: bool = script.clear(p, radius)
		if native.clear(p, radius) != said: return "clear %s %f" % [p, radius]
		if native.clear_wide(p, 8.0) != script.clear_wide(p, 8.0): return "clear wide %s" % p
		if said: clear += 1
	for i in 3000:
		var at := Vector2(rng.randf_range(0, 512), rng.randf_range(0, 512)); var turn := rng.randf() * TAU
		var ring := PackedVector2Array()
		for c in [Vector2(-4, -3), Vector2(4, -3), Vector2(4, 3), Vector2(-4, 3)]: ring.append(at + (c as Vector2).rotated(turn))
		var ignore := ["o%d" % (rng.randi() % 500)]
		if native.clear_polygon(ring, .35, ignore) != script.clear_polygon(ring, .35, ignore): return "clear polygon %s" % at
	return true if clear > 2000 and clear < 19000 else "one-sided sample: %d of 20000" % clear
