extends RefCounted
## Places of worship (game/geographic_landmarks.gd) and lineside life (game/geographic_life.gd).
const Landmarks := preload("res://game/geographic_landmarks.gd")
const Life := preload("res://game/geographic_life.gd")

func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/scenery/manifest.json"))

func _rect(w: float, d: float, angle := 0.0) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for p in [Vector2(-w, -d), Vector2(w, -d), Vector2(w, d), Vector2(-w, d)]:
		ring.append((p * .5).rotated(angle) + Vector2(100, 200))
	return ring

func test_faith_comes_from_mapped_building_and_religion_tags():
	var cases := {"temple": "hindu", "chapel": "christian", "cathedral": "christian", "mosque": "muslim", "house": "", "yes": ""}
	for b in cases:
		if Landmarks.faith({building = b}) != cases[b]: return "building=%s gave %s" % [b, Landmarks.faith({building = b})]
	if Landmarks.faith({building = "religious", religion = "muslim"}) != "muslim": return "religion tag ignored"
	return true if Landmarks.faith({amenity = "place_of_worship", religion = "christian"}) == "christian" else "amenity ignored"

func test_church_fits_inside_its_footprint_and_faces_the_road():
	var ring := _rect(12, 26, .4)
	var road := Vector2.from_angle(.4 + PI * .5) # road beside one long side
	var fit := Landmarks.fit(ring, {building = "church"}, _manifest(), road)
	if fit.get("kind", "") != "kerala_church": return "No church fitted: %s" % fit
	if fit.front.dot(road.normalized()) < .99: return "Facade does not face the road: %s" % fit.front
	if fit.scale.x > 1.15 or fit.scale.z > 1.15 or fit.scale.y > 1.35: return "Church scaled beyond its footprint: %s" % fit.scale
	return true

func test_small_temple_becomes_a_shrine_and_huge_footprint_falls_back():
	var small := Landmarks.fit(_rect(6.5, 9.5), {building = "temple"}, _manifest())
	if small.get("kind", "") != "kerala_shrine": return "Small temple gave %s" % small.get("kind", "nothing")
	var big := Landmarks.fit(_rect(15, 22), {building = "temple"}, _manifest())
	if big.get("kind", "") != "kerala_temple": return "Temple compound gave %s" % big.get("kind", "nothing")
	var long := Landmarks.fit(_rect(24.5, 65.4), {building = "mosque"}, _manifest())
	if long.get("kind", "") != "kerala_mosque": return "Long mosque compound was not given a mosque"
	if maxf(long.scale.x, long.scale.z) > minf(long.scale.x, long.scale.z) * 1.51: return "Mosque stretched out of proportion: %s" % long.scale
	return true if Landmarks.fit(_rect(90, 90), {building = "mosque"}, _manifest()).is_empty() else "Oversized footprint was not left to the extruder"

func test_every_life_and_landmark_model_is_built_and_catalogued():
	var manifest := _manifest()
	for kind in Life.KINDS + Landmarks.KINDS:
		if not manifest.has(kind): return "Manifest lacks " + kind
		if not ResourceLoader.exists("res://assets/models/scenery/%s.glb" % kind): return "Missing model " + kind
	return true
