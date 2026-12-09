extends RefCounted
## Rivers, backwaters, the sea and roads in the weather (game/weather_water.gd,
## game/geographic_water_surface.gd, docs/wet-weather.md "Rivers, backwaters and the sea").
const Water := preload("res://game/weather_water.gd")
const Surface := preload("res://game/geographic_water_surface.gd")
const Ground := preload("res://game/weather_ground.gd")
const Piers := preload("res://game/weather_water_piers.gd")

## The ground water model at one place through (rain, minutes) spans, as Color(film, soil, water, rain).
func _ground(spans: Array) -> Color:
	var s := Vector3.ZERO
	var rain := 0.0
	for span in spans:
		rain = float(span[0])
		for i in int(float(span[1]) * 6.0): s = Ground.step_point(s, rain, 10.0, 0.0)
	return Color(s.x, s.y, s.z, rain)

func _river(spans: Array) -> Vector2:
	var g := _ground(spans)
	return Water.water_state(g, g, Surface.KIND_RIVER)

func test_rivers_rise_over_hours_and_fall_back_slowly():
	var dry := _river([[0.0, 10]])
	if dry.x > .01 or dry.y > .01: return "a dry river is in flood: %s" % dry
	var shower := _river([[.8, 10]])
	var hour := _river([[.5, 60]])
	var storm := _river([[.9, 180]])
	if not (shower.x < hour.x and hour.x < storm.x): return "the flood does not grow with the rain: %s %s %s" % [shower, hour, storm]
	if shower.x > .3: return "ten minutes of rain floods the river: %s" % shower
	if storm.x < .85: return "three hours of downpour leave the river low: %s" % storm
	if storm.y < .9: return "a river in spate is not brown: %s" % storm
	var after := _river([[.9, 180], [0.0, 120]])
	if after.x < .2: return "two hours after a long storm the river is already down: %s" % after
	if after.y < .3: return "two hours after a long storm the river is already clear: %s" % after
	# Damp soil after a passing shower nearby (the soil .41, little runoff) leaves a river as it was.
	var damp := Water.water_state(Color(.1, .41, .09, 0), Color(.1, .41, .09, 0), Surface.KIND_RIVER)
	if damp.x > .1 or damp.y > .2: return "damp soil after a shower makes a brown flood: %s" % damp
	if after.x > storm.x - .1: return "the river does not fall after the rain: %s" % after
	return true

func test_kinds_answer_differently():
	var g := _ground([[.6, 90]])
	var river := Water.water_state(g, g, Surface.KIND_RIVER)
	var backwater := Water.water_state(g, g, Surface.KIND_BACKWATER)
	var pond := Water.water_state(g, g, Surface.KIND_POND)
	var sea := Water.water_state(g, g, Surface.KIND_SEA)
	if not (backwater.x < river.x and backwater.y < river.y): return "a backwater floods like a river: %s %s" % [backwater, river]
	if pond.y > river.y * .5: return "a pond turns as brown as a river: %s" % pond
	if sea.x != 0.0: return "the sea rises with the rain: %s" % sea
	return true

func test_kind_of_features():
	var cases := [[{water = "sea"}, Surface.KIND_SEA], [{water = "river"}, Surface.KIND_RIVER], [{water = "lake"}, Surface.KIND_BACKWATER],
		[{water = "lagoon"}, Surface.KIND_BACKWATER], [{water = "pond"}, Surface.KIND_POND], [{water = "canal"}, Surface.KIND_CANAL]]
	for c in cases:
		var feature := {tags = c[0], triangles = [[[0, 0], [10, 0], [0, 10]]]}
		if Surface.kind_of(feature) != c[1]: return "%s is kind %d, not %d" % [c[0], Surface.kind_of(feature), c[1]]
	# A backwater tagged canal (Paravur Lake) is a backwater: it is wide.
	var wide := {tags = {water = "canal"}, triangles = [[[0, 0], [400, 0], [0, 400]]]}
	if Surface.kind_of(wide) != Surface.KIND_BACKWATER: return "a wide 'canal' is not a backwater"
	if Surface.line_kind({tags = {waterway = "river"}}) != Surface.KIND_RIVER_LINE: return "a river line is not a river"
	if Surface.line_kind({tags = {waterway = "drain"}}) != Surface.KIND_STREAM: return "a drain is not a stream"
	return true

func test_flow_follows_the_nearest_waterway_downstream():
	var cells := {Vector2i(0, 0): [[Vector2(0, 10), Vector2(60, 10), 4.0]], Vector2i(1, 0): [[Vector2(70, 10), Vector2(70, 60), 1.0]]}
	var d: Vector2 = Surface._flow_at(cells, Vector2(20, 30))
	if d.distance_to(Vector2(1, 0)) > .01: return "flow %s, not along the river" % d
	if Surface._flow_at(cells, Vector2(20, 400)) != Vector2.ZERO: return "flow far from any waterway"
	return true

func test_piers_are_kept_once_and_found_nearest_first():
	Piers.clear()
	Piers.add(Vector2(100, 0), Vector2(1, 0), 5.4, 2.0)
	Piers.add(Vector2(100, 0), Vector2(1, 0), 5.4, 2.0)
	Piers.add(Vector2(10, 0), Vector2(1, 0), 5.4, 2.0)
	Piers.add(Vector2(5000, 0), Vector2(1, 0), 5.4, 2.0)
	var found := Piers.nearest(Vector2.ZERO, 12, 700.0)
	Piers.clear()
	if found.size() != 2: return "%d piers found, not 2" % found.size()
	if found[0][0] != 10.0: return "the nearest is not first"
	return true

func test_culverts_keep_both_mouths_and_the_lower_is_the_outlet():
	var Culverts := preload("res://game/weather_water_culverts.gd")
	Culverts.clear()
	Culverts.add_pair([[Vector3(0, 0, 5), Vector3(0, 0, 1), 2.0], [Vector3(0, 0, -5), Vector3(0, 0, -1), 1.0]], 5.0)
	var found := Culverts.nearest(Vector2.ZERO, 12, 100.0)
	Culverts.clear()
	if found.size() != 2: return "%d mouths, not 2" % found.size()
	for m: PackedFloat32Array in found:
		var outlet: bool = m[6] > .5
		if outlet != (m[1] == 1.0): return "the outlet is not the lower mouth"
		if outlet and m[4] > -.9: return "the outlet's water does not leave away from the line"
		# (The inlet mouth is at z +5: into the culvert is -z.)
		if not outlet and m[4] > -.9: return "the inlet's way does not point into the culvert"
	return true
