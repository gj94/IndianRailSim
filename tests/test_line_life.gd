extends RefCounted
## People and animals beside the line (game/line_life.gd, docs/line-life.md) on a straight
## double line across 25 tiles (13 km) with a station, houses and paddy.
const LineLife := preload("res://game/line_life.gd")
const Motion := preload("res://game/passenger_motion.gd")
const Details := preload("res://game/trackside_details.gd")
const Pway := preload("res://game/pway_scenery.gd")
const Chunk := preload("res://game/geographic_scenery_chunk.gd")
const RAIL_Z := 200.0
const TRACKS := [RAIL_Z - 2.65, RAIL_Z + 2.65]
const FROM := -400.0
const TO := 13000.0
const TILES := 25
const STATION_X := 6400.0

class Land:
	var station_sites := {}
	var vegetation_clearance
	var segments := []
	var rail_bins := {}
	func _init() -> void:
		vegetation_clearance = preload("res://game/geographic_scenery_occupancy.gd").new()
		for z in [RAIL_Z - 2.65, RAIL_Z + 2.65]: vegetation_clearance.add_road(Vector2(FROM, z), Vector2(TO, z), 3.15)
		var x := FROM
		while x < TO:
			var index := segments.size()
			segments.append({a = Vector3(x, 4.0, RAIL_Z), b = Vector3(x + 25, 4.0, RAIL_Z), s = x + 20000.0, end_s = x + 20025.0, bridge = false})
			for cx in range(floori(x / 256.0) - 1, floori((x + 25) / 256.0) + 2):
				var key := Vector2i(cx, floori(RAIL_Z / 256.0))
				if not rail_bins.has(key): rail_bins[key] = []
				rail_bins[key].append(index)
			x += 25.0
		var zone := {id = "TST", code = "TST", centre = Vector3(STATION_X, 4.0, RAIL_Z), basis = Basis.IDENTITY, extent = Vector2(300, 60),
			solid_centre = Vector3(STATION_X, 4.0, RAIL_Z), solid_extent = Vector2(300, 60)}
		for cx in range(floori((STATION_X - 200) / 512), floori((STATION_X + 200) / 512) + 1):
			station_sites[Vector2i(cx, 0)] = [zone]
	func ground_at(_x: float, z: float) -> float: return 4.0 if absf(z - RAIL_Z) < 7 else 3.7
	func height_at(x: float, z: float) -> float: return ground_at(x, z)
	func nearest_rail(x: float, z: float) -> Dictionary: return {distance = absf(z - RAIL_Z), s = x + 20000.0, height = 4.0}
	func bridge_at(_s: float) -> Dictionary: return {}

## Tiles 0-11 are settled (houses on both sides); from tile 12 the south side is paddy.
func _chunk(tile_x: int, land: Land) -> Chunk:
	var c := Chunk.new(land, {}, null)
	c.origin = Vector3(tile_x * 512, 0, 0)
	c.mask.resize(4096); c.mask.fill(1)
	c.root = Node3D.new()
	c.batch = preload("res://game/geographic_mesh.gd").new()
	if tile_x >= 12:
		for cz in range(30, 64):
			for cx in 64: c.mask[cz * 64 + cx] = 2
	if tile_x < 12:
		for x in range(20, 500, 34):
			for z in [RAIL_Z + 34, RAIL_Z - 38, RAIL_Z + 70]:
				var centre := Vector2(x, z)
				var ring := PackedVector2Array([centre + Vector2(-4, -3), centre + Vector2(4, -3), centre + Vector2(4, 3), centre + Vector2(-4, 3)])
				c.rendered_buildings.append({centre = centre, ring = ring, detail = {}})
				c.occupancy.add_polygon(ring, .5, "house")
	return c

func _build(tile_x: int, land: Land = null) -> Dictionary:
	if land == null: land = Land.new()
	var c := _chunk(tile_x, land)
	Details.add(c)
	Pway.add(c)
	LineLife.add(c)
	var out: Dictionary = c.root.get_meta("line_life")
	out.origin = c.origin
	c.root.free()
	return out

static var _built := []
func _all() -> Array:
	if _built.is_empty():
		var land := Land.new()
		# (Gangs closer together than in the game, so that 13 km is sure to hold some.)
		var was: float = LineLife.gang_bin
		LineLife.gang_bin = 1700.0
		for tile in TILES: _built.append(_build(tile, land))
		LineLife.gang_bin = was
	return _built

static func _track_distance(p: Vector3) -> float:
	return minf(absf(p.z - TRACKS[0]), absf(p.z - TRACKS[1]))

## Both ends of a walker's path and the middle.
static func _stands(item: Dictionary) -> Array:
	if item.path <= 0: return [item.at]
	var forward := Basis(Vector3.UP, item.yaw) * Vector3(0, 0, -1)
	return [item.at, item.at + forward * item.path * .5, item.at - forward * item.path * .5]

func test_people_appear_and_are_sparse():
	var total := {}
	for built in _all():
		for key in built.counts: total[key] = total.get(key, 0) + int(built.counts[key])
	if total.gangs < 1: return "No gang in 13 km: %s" % total
	if total.gangs > 8: return "More than eight gangs in 13 km at one bin in 1.7 km: %s" % total
	if total.patrols < 1: return "No keyman in 13 km: %s" % total
	if total.wavers < 4: return "Fewer than four people waving in 13 km: %s" % total
	if total.waiting < 3: return "Nobody waiting or standing by the line: %s" % total
	if total.walkers < 1: return "Nobody walking beside the line: %s" % total
	if total.field < 6: return "Nobody in the paddy: %s" % total
	if total.yard < 6: return "Nobody round the houses: %s" % total
	if total.school < 2: return "No schoolchildren on the path in 13 km: %s" % total
	if total.cattle < 2: return "No cattle in 13 km: %s" % total
	if total.goats < 2: return "No goats in 13 km: %s" % total
	if total.dogs < 1 or total.hens < 3: return "No dogs or hens in 13 km: %s" % total
	# Sparse: a traveller sees somebody every few hundred metres, not a crowd.
	var per_km: float = total.people / 13.0
	if per_km < 6 or per_km > 70: return "%.1f people and animals a kilometre (wanted 6-70): %s" % [per_km, total]
	return true

func test_nobody_stands_within_the_structure_gauge():
	for built in _all():
		for item in built.placed:
			for p: Vector3 in _stands(item):
				# 3.15 m envelope + 0.1: well outside the gauge's 2.36 m and a person's 1.75 m.
				if _track_distance(p) < 3.24: return "%s %.2f m from a track centre at %s" % [item.what, _track_distance(p), p]
	return true

func test_cattle_graze_well_clear_of_the_line():
	for built in _all():
		for item in built.placed:
			if item.what in ["cattle", "goats"] and _track_distance(item.at) < 5.5: return "%s %.2f m from a track centre" % [item.what, _track_distance(item.at)]
	return true

func test_nobody_on_railway_land_stands_in_the_boundary_wall():
	for built in _all():
		for item in built.placed:
			var d := absf(item.at.z - RAIL_Z)
			if item.what in ["wavers", "cattle", "goats", "herder", "standing", "waiting", "walker", "gang", "lookout", "patrol"] and d < 15.0 and d > Details.WALL_FROM - .5:
				return "%s %.2f m from the alignment: in the boundary wall's line" % [item.what, d]
	return true

func test_wall_sitters_sit_on_the_boundary_walls():
	var seen := 0
	for built in _all():
		for item in built.placed:
			if item.what != "wall": continue
			seen += 1
			var d := absf(item.at.z - RAIL_Z)
			if d < Details.WALL_FROM - .2 or d > Details.WALL_FROM + 1.8: return "Wall sitter %.2f m from the alignment" % d
			# The wall stands 1.3-1.7 m over ground at 3.7 m; a seat 0.43 m under the hips.
			var seat: float = item.at.y + .43 * item.scale
			if seat < 3.7 + 1.3 or seat > 3.7 + 1.8: return "Wall sitter's seat at %.2f m" % seat
			if not item.figure.begins_with("seated:"): return "Wall sitter standing: %s" % item.figure
	return true if seen >= 2 else "Only %d wall sitters in 13 km" % seen

func test_schoolchildren_are_out_only_at_school_hours():
	for built in _all():
		for item in built.placed:
			var flags := int(item.custom.a) - 1
			if (item.what == "school") != ((flags & 128) != 0): return "%s with flags %d" % [item.what, flags]
	return true

func test_trackmen_keep_to_the_cess_and_wear_vests():
	var seen := 0
	for built in _all():
		for item in built.placed:
			if item.what not in ["gang", "lookout", "patrol"]: continue
			seen += 1
			var d := _track_distance(item.at)
			if d > 5.0: return "%s %.2f m out: not on the cess" % [item.what, d]
			if int(item.custom.a - 1.0) & 2 == 0: return "%s without a vest" % item.what
			if absf(item.at.y - 4.0) > .01: return "%s not at rail level: %s" % [item.what, item.at]
	return true if seen >= 6 else "Only %d trackmen" % seen

func test_nobody_in_the_station_or_far_from_the_line():
	for built in _all():
		for item in built.placed:
			if absf(item.at.x - STATION_X) < 150 and absf(item.at.z - RAIL_Z) < 30: return "%s inside the station at %s" % [item.what, item.at]
			if absf(item.at.z - RAIL_Z) > 232: return "%s %d m from the line" % [item.what, absf(item.at.z - RAIL_Z)]
			var local: Vector3 = item.at - built.origin
			if local.x < 0 or local.z < 0 or local.x > 512 or local.z > 512: return "%s outside its tile at %s" % [item.what, local]
	return true

func test_field_workers_stand_in_paddy_and_yard_people_off_the_railway():
	for built in _all():
		for item in built.placed:
			if item.what == "field" and (item.at.x < 12 * 512 or item.at.z < 240): return "Field worker outside the paddy at %s" % item.at
			if item.what in ["sweeping", "playing", "watching"] and absf(item.at.z - RAIL_Z) < 15.5: return "%s on railway land at %s" % [item.what, item.at]
	return true

func test_a_rebuilt_tile_is_identical():
	for tile in [0, 3, 13, 20]:
		var a := _build(tile); var b := _build(tile)
		if a.placed.size() != b.placed.size(): return "Tile %d: %d then %d people" % [tile, a.placed.size(), b.placed.size()]
		for i in a.placed.size():
			var p: Dictionary = a.placed[i]; var q: Dictionary = b.placed[i]
			if p.at != q.at or p.yaw != q.yaw or p.custom != q.custom or p.figure != q.figure or p.props != q.props:
				return "Tile %d person %d differs: %s / %s" % [tile, i, p, q]
	return true

func test_instance_data_is_what_the_shader_reads():
	for built in _all():
		for item in built.placed:
			var data: Color = item.custom
			if data.r < 0 or data.r > 1: return "Seed %f" % data.r
			if data.g != item.path or data.g < 0 or data.g > 80: return "Path %f" % data.g
			if not item.has("animal") and (data.b != roundf(data.b) or data.b < 0 or data.b > 11): return "Pose %f" % data.b   # (10, 11: with something in the hand, LineLife._with_props)
			var flags := int(data.a) - 1
			if data.a != roundf(data.a) or flags < 0 or flags > 255: return "Flags %f" % data.a
			if item.scale < .5 or item.scale > 1.3: return "Scale %f" % item.scale
			if item.has("animal"):
				if not LineLife.ANIMALS.has(item.animal) and not LineLife.THINGS.has(item.animal) and item.animal != LineLife.RIDDEN: return "Animal %s" % item.animal
				continue
			if item.figure.trim_prefix("seated:") not in LineLife.STANDING + LineLife.SEATED: return "Figure %s" % item.figure
			for prop in item.props:
				if not LineLife.PROPS.has(prop): return "Prop %s" % prop
	return true

func test_the_switch_leaves_everybody_out():
	var was: bool = LineLife.off
	LineLife.off = true
	var built := _build(2)
	LineLife.off = was
	return true if built.placed.is_empty() and built.counts.people == 0 else "People with the switch off: %s" % built.counts

func test_a_prop_goes_back_to_the_rest_pose_and_out_again():
	var shoulder := Vector3(.19, 1.39, -.02); var elbow := Vector3(.22, 1.14, -.01)
	for pose: Vector4 in [Vector4(.3, 0, 0, 1.95), Vector4(0, 1.45, 0, .06), Vector4(.55, .1, .6, .7)]:
		for side in [1.0, -1.0]:
			var p := Vector3(.3, .7, -.2)
			var back := LineLife.arm_posed(LineLife.arm_rest(p, shoulder, elbow, pose, side), shoulder, elbow, pose, side)
			if back.distance_to(p) > 1e-4: return "Pose %s side %d: %s became %s" % [pose, side, p, back]
	# An arm held straight out puts the hand at shoulder height, out to the side.
	var hand := LineLife.arm_posed(Vector3(.235, .82, -.05), shoulder, elbow, Vector4(0, PI * .5, 0, 0), 1.0)
	if absf(hand.y - shoulder.y) > .08 or hand.x < .6: return "Arm out: hand at %s" % hand
	return true

## The new people's hands are on what they work with (tools/blender/people/poses.py work_*, line_life.gd _hung_prop()).
func test_new_people_have_their_tools_in_both_hands():
	for sex: String in ["m", "w"]:
		var hand := func(side: String, clip: String) -> Vector3: return Motion.bone_in(sex, "prop_" + side, clip).origin
		var bar: Vector3 = hand.call("R", "work_bar") - hand.call("L", "work_bar")
		if Vector2(bar.x, bar.z).length() > .03 or bar.y < .15: return "%s: the hands on the bar are %s apart" % [sex, bar]
		var right: Vector3 = hand.call("R", "work_sweep"); var apart: Vector3 = hand.call("L", "work_sweep") - right; var along := Vector3(0, -.722, -.692)
		if (apart - along * apart.dot(along)).length() > .04: return "%s: the left hand is %.3f m off the broom" % [sex, (apart - along * apart.dot(along)).length()]
		if hand.call("R", "work_field").y > .8: return "%s: nobody works in the field with a hand at %s" % [sex, hand.call("R", "work_field")]
		for side in ["L", "R"]:
			var grip: Vector3 = hand.call(side, "sit_ride")
			if grip.distance_to(Vector3(.235 if side == "R" else -.235, .53, -.50)) > .06: return "%s: a rider's hand %s at %s" % [sex, side, grip]
	return true

func test_new_people_stand_beside_the_line():
	const People := preload("res://game/passenger_people.gd")
	if not People.on or not People.any(): return true
	LineLife.prepare()
	var new_ones := 0
	for figure: String in LineLife._figures:
		var entry: Dictionary = LineLife._figures[figure]
		if not entry.has("parts"):
			if not figure.ends_with("school_boy"): return "%s is still an old figure" % figure
			continue
		new_ones += 1
		if entry.parts.size() != 2: return "%s is not a head and an outfit" % figure
		if not figure.begins_with("seated:") and entry.props.size() != LineLife.PROPS.size(): return "%s lacks a prop" % figure
		# (Their clips are their own: a list shared with the passengers made those on the floor stoop as in a field.)
		var theirs: PackedVector4Array = People.piece(entry.wears[1]).material.get_shader_parameter("pose_clip")
		if theirs == entry.parts[1].material.get_shader_parameter("pose_clip"): return "%s shares its clips with the passengers" % figure
	if new_ones < 8: return "%d new people beside the line" % new_ones
	return true if LineLife.somebody("man_trousers", LineLife.GANG, LineLife.HIVIS, ["helmet", "bar"], .3, 900.0) != null else "nobody for the work sites"
