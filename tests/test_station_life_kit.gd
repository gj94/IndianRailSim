extends RefCounted
## The things on the platforms (game/station_life_kit.gd, docs/station-life.md): nothing inside anything, gates and
## stairs clear, a lane left, every platform still walkable from end to end, no two neighbours alike.
const Kit := preload("res://game/station_life_kit.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Bands := preload("res://game/station_platform_bands.gd")
static var _world

## The whole map, not the smaller one the runner starts tests on.
func _w() -> RailWorld:
	if _world == null:
		var K := preload("res://sim/layouts/kerala_coast.gd")
		K.todays_railway(false)
		_world = K.build(true)
		K.todays_railway(true)
	# (What is an island on the railway into Chennai is asked of its switch too: it stays as the variable says. Each time, not only
	# when the railway is built: the runner puts the switch out before every test.)
	preload("res://sim/layouts/kerala_coast.gd").chennai_line = OS.get_environment("TRAIN_GAME_CHENNAI_LINE") != "0"
	return _world

func _faces(every := 1) -> Array:
	var out := []
	var w := _w()
	for i in range(0, w.stations.size(), every):
		var station: Dictionary = w.stations[i]
		for face: Dictionary in Bands.faces(station):
			if not Bands.usable(face): continue
			var nav = Nav.new(w, face.edge, int(face.platform_side))
			if not nav.edge.is_empty(): out.append([station, face, nav])
	return out

func test_nothing_stands_inside_anything() -> Variant:
	var total := 0
	for row: Array in _faces():
		var items: Array = Kit.plan(_w(), row[0], row[1], row[2])
		var rects: Array[Rect2] = []
		for item: Dictionary in items:
			if not item.has("rect"): continue
			var q: Rect2 = item.rect
			total += 1
			if (q.position.y < 2.02 + Kit.FRONT - .01 and item.kind != "downpipe") or q.end.y > 2.02 + float(row[1].platform_width) + 5.6: return "%s %s: %s lies outside the platform or too near its edge" % [row[0].code, row[1].edge, item.kind]
			for other: Rect2 in rects:
				if q.intersects(other): return "%s %s: %s stands in another thing" % [row[0].code, row[1].edge, item.kind]
			rects.append(q)
	if total < 1500: return "only %d things on the whole map" % total
	return true

func test_the_waiting_crowd_is_not_inside_a_thing() -> Variant:
	for row: Array in _faces(3):
		var nav = row[2]
		var rects: Array[Rect2] = Kit.footprints(_w(), row[0], row[1], nav)
		for i: int in nav.who:
			var home: Vector2 = nav.obstacles[i].get_center()
			for q: Rect2 in rects:
				if q.grow(.12).has_point(home): return "%s %s: somebody waits inside something at %.1f" % [row[0].code, row[1].edge, home.x]
	return true

func test_every_platform_can_be_walked_along() -> Variant:
	# From one end to the other on the walker's own map, in cells of 20 cm; what could be reached without the kit
	# is reached with it.
	for row: Array in _faces():
		var nav = row[2]
		var kit: Array[Rect2] = Kit.footprints(_w(), row[0], row[1], nav)
		var all: Array = nav.obstacles.duplicate()
		var bare: Array = all.slice(0, all.size() - kit.size())
		var with := _reach(nav, all); var without := _reach(nav, bare)
		if with < without - .5: return "%s %s: one gets %.0f m along the platform with its things and %.0f m without" % [row[0].code, row[1].edge, with, without]
	return true

static func _reach(nav, obstacles: Array) -> float:
	var step := .2
	var nx := int((nav.end - nav.start - .6) / step); var ny := maxi(1, int((nav.width - .4) / step) + 1)
	var shut := PackedByteArray(); shut.resize(nx * ny)
	for o: Rect2 in obstacles:
		var x0 := maxi(0, ceili((o.position.x - nav.start - .3) / step)); var x1 := mini(nx - 1, floori((o.end.x - nav.start - .3) / step))
		var y0 := maxi(0, ceili((o.position.y - 2.22) / step)); var y1 := mini(ny - 1, floori((o.end.y - 2.22) / step))
		for x in range(x0, x1 + 1):
			for y in range(y0, y1 + 1): shut[x * ny + y] = 1
	var stack := PackedInt32Array(); var best := 0
	for y in ny:
		if shut[y] == 0: stack.append(y); shut[y] = 1
	while not stack.is_empty():
		var at := stack[-1]; stack.remove_at(stack.size() - 1)
		var x := at / ny; var y := at % ny
		best = maxi(best, x)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var qx := x + d.x; var qy := y + d.y
			if qx < 0 or qy < 0 or qx >= nx or qy >= ny or shut[qx * ny + qy] == 1: continue
			shut[qx * ny + qy] = 1; stack.append(qx * ny + qy)
	return best * step

func test_gates_and_doors_are_clear() -> Variant:
	var Front := preload("res://game/station_walk_front.gd")
	for row: Array in _faces():
		for way: Dictionary in Front.ways(_w(), row[0]):
			if way.edge != row[1].edge or not is_equal_approx(float(way.side), float(row[1].platform_side)): continue
			for q: Rect2 in Kit.footprints(_w(), row[0], row[1], row[2]):
				if q.position.x < way.s + 1.2 and q.end.x > way.s - 1.2: return "%s: something stands before the gate" % row[0].code
	return true

func test_neighbours_are_not_alike_and_a_station_is_always_the_same() -> Variant:
	var w := _w(); var last := ""; var kinds := {}
	for station: Dictionary in w.stations:
		var signs := ""
		for face: Dictionary in Bands.faces(station):
			if not Bands.usable(face): continue
			var nav = Nav.new(w, face.edge, int(face.platform_side))
			if nav.edge.is_empty(): continue
			for item: Dictionary in Kit.plan(w, station, face, nav):
				signs += item.kind + str(item.look) + ","
				kinds[item.kind] = int(kinds.get(item.kind, 0)) + 1
		if signs != "" and signs == last: return "%s is furnished just as its neighbour" % station.code
		last = signs
	for station: Dictionary in w.stations:
		for item: Dictionary in preload("res://game/station_walls.gd").plan(w, station): kinds[item.kind] = int(kinds.get(item.kind, 0)) + 1
	var missing := []
	for kind: String in Kit._models().get_meta("meshes"):
		if not kinds.has(kind) and kind not in ["stool_red", "umbrella_big", "tree_ring", "tube_light", "tv_pair"]: missing.append(kind)
	print("  kit: ", kinds)
	if not missing.is_empty(): return "never placed: " + str(missing)
	return true

func test_models_are_whole() -> Variant:
	var pack: Resource = Kit._models()
	for kind: String in pack.get_meta("meshes"):
		var pair: Array = pack.get_meta("meshes")[kind]
		if pair.size() != 2: return kind + " has no far form"
		if (pair[1] as ArrayMesh).surface_get_array_index_len(0) > (pair[0] as ArrayMesh).surface_get_array_index_len(0): return kind + ": the far form is the heavier"
	if pack.get_meta("paint").size() > 128: return "too many paints for the shader"
	return true

## A big station's things are a few joined meshes, not a node each: the main thread is the limit there.
func test_distant_things_are_joined() -> Variant:
	var w := _w(); Kit.prepare()
	var plain: Dictionary = Kit._models().get_meta("afar"); var before := {}
	for kind: String in plain: before[kind] = hash(plain[kind])
	for station: Dictionary in w.stations:
		if station.code not in ["ERS", "SRR", "KYJ"]: continue
		var root := Node3D.new(); Kit.draw(root, w, station, station.origin)
		var things := 0; var corners := 0; var joined := 0; var wrong := ""
		for face: Dictionary in Bands.faces(station):
			if not Bands.usable(face): continue
			var nav = Nav.new(w, face.edge, int(face.platform_side))
			if nav.edge.is_empty(): continue
			for item: Dictionary in Kit.plan(w, station, face, nav): things += 1; corners += plain[item.kind][0].size()
		for item: Dictionary in preload("res://game/station_walls.gd").plan(w, station): things += 1; corners += plain[item.kind][0].size()
		for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if str(node.name).begins_with("KitFar"):
				joined += 1; corners -= (node as MeshInstance3D).mesh.surface_get_array_len(0)
			elif node.visibility_range_end > Kit.NEAR_BIG or node.visibility_range_end <= 0.0:
				wrong = "%s is drawn from %.0f m" % [node.name, node.visibility_range_end]
		root.free()
		if wrong != "": return "%s: %s" % [station.code, wrong]
		if corners != 0: return "%s: %d corners of %d things are not in the joined meshes" % [station.code, corners, things]
		if joined * 12 > things: return "%s: %d joined meshes for %d things" % [station.code, joined, things]
	for kind: String in plain:
		if hash(plain[kind]) != before[kind]: return "the drawing changed the model of " + kind
	return true

## The trees in their seats on the floor behind the back edge: clear of the wires, the roofs and each other, at big and
## town stations only; and a halt's open floor stays bare.
func test_platform_trees_keep_clear() -> Variant:
	var Civil := preload("res://game/station_platform_civil.gd"); var trees := 0
	for row: Array in _faces():
		var last := -INF; var tier: String = Civil.shed_tier(row[0])
		var at: Array = Kit.plan(_w(), row[0], row[1], row[2]).filter(func(i): return i.kind == "tree_ring").map(func(i): return [i.s, i.lateral, i.open])
		at.sort()
		for t: Array in at:
			trees += 1
			if tier not in ["major", "town"]: return "%s: a tree on the platform of a small station" % row[0].code
			if t[1] - Kit.CROWN < 3.55: return "%s %s: the crown at %.0f comes %.1f m near the track" % [row[0].code, row[1].edge, t[0], t[1] - Kit.CROWN]
			if not t[2]: return "%s %s: a tree at %.0f under the roof" % [row[0].code, row[1].edge, t[0]]
			if t[0] - last < 20.0: return "%s %s: two trees %.0f m apart" % [row[0].code, row[1].edge, t[0] - last]
			last = t[0]
	return true if trees > 30 else "only %d trees" % trees
