extends RefCounted
## The upright bars before the windscreens of the WAP-4 and WAP-5 (game/stone_guards.gd):
## in the net's own place, thin, and made without asking the shapes the build keeps.
const Guards := preload("res://game/stone_guards.gd")
const Shapes := preload("res://game/train_shapes.gd")

static func _net(model: Node3D) -> Array:
	for body: MeshInstance3D in model.find_children("Visual_BODY_PIVOT*", "MeshInstance3D", true, false):
		for s in body.mesh.get_surface_count():
			if body.mesh.surface_get_material(s).resource_name.ends_with(Guards.MATERIAL_SUFFIX): return [body, s]
	return []

func test_bars_stand_where_the_net_stood() -> Variant:
	for key: String in Guards.BARS:
		var model: Node3D = load("res://assets/models/ported/%s.glb" % key).instantiate()
		var net := _net(model); var said := ""
		if net.is_empty(): model.free(); continue      # (the WDP-4 and WDP-4B: tests/test_cab_wdp4.gd)
		Guards.apply(model)
		var guard: MeshInstance3D = net[0].get_node_or_null("StoneGuards")
		if guard == null: model.free(); return key + " has no bars"
		if guard.mesh != Guards._bars.get(key): said = "drew something else"
		var old: PackedVector3Array = net[0].mesh.surface_get_arrays(net[1])[Mesh.ARRAY_VERTEX]
		var arrays: Array = guard.mesh.surface_get_arrays(0)
		var new: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		# Each of the four windows by itself: the same outline, no bar nearer to the glass than the net's.
		for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var a := _box(old, side); var b := _box(new, side)
			# The feet alone go deeper, into the body at the window's two sides, where there is no glass.
			for v: Vector3 in new:
				if signf(v.x) != side.x or signf(v.z) != side.y or a.grow(.002).has_point(v): continue
				var foot := absf(absf(v.x - side.x * float(Guards.BARS[key].middle)) - float(Guards.BARS[key].width) * .5) < .005
				if not foot or not a.grow(.024).has_point(v): said = "leaves the net's place at %s, which was %s" % [v, a]
			if b.size.x < a.size.x - .03 or b.size.y < a.size.y - .03: said = "is smaller than the net: %s, was %s" % [b.size, a.size]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in corners.size() / 3:      # (a face is seen from the side its corners go round clockwise)
			var i := corners[t * 3]; var j := corners[t * 3 + 1]; var k := corners[t * 3 + 2]
			if (new[k] - new[i]).cross(new[j] - new[i]).dot(normals[i] + normals[j] + normals[k]) <= 0.0: said = "has a face turned inwards"; break
		if corners.size() > 4 * net[0].mesh.surface_get_arrays(net[1])[Mesh.ARRAY_INDEX].size(): said = "is much heavier than the net"
		model.free()
		if said != "": return key + "'s guard " + said
	return true

static func _box(points: PackedVector3Array, side: Vector2) -> AABB:
	var box := AABB(); var first := true
	for p in points:
		if signf(p.x) != side.x or signf(p.z) != side.y: continue
		if first: box = AABB(p, Vector3.ZERO); first = false
		else: box = box.expand(p)
	return box

func test_the_driver_looks_between_two_bars() -> Variant:
	for key: String in Guards.BARS:
		var of: Dictionary = Guards.BARS[key]; var gap: float = of.width / (of.upright + 1.0)
		if int(of.upright) % 2 != 0: return key + " has a bar in the middle of the window"
		if gap < .06: return key + "'s bars stand too close"
	return Guards.BAR <= .009

func test_what_the_build_kept_is_not_asked_and_other_nets_stay() -> Variant:
	# A file from before the bars would still hold the net under its old name.
	var kept := Shapes._kept; var read := Shapes._read; var off := Shapes.off
	var said := ""
	for key: String in ["ir_wap5", "ir_wdp4"]:
		var model: Node3D = load("res://assets/models/ported/%s.glb" % key).instantiate()
		var net := _net(model)
		if net.is_empty(): model.free(); continue
		var name := "%s:%d" % [net[0].mesh.resource_path, net[1]]
		var plain := Guards.thinned(net[0].mesh, net[1])
		Guards._thin.erase(name); Guards._bars.erase(key)
		Shapes.off = false; Shapes._read = true; Shapes._kept = {guards = {name: Shapes.pieces_of(plain)}}
		Guards.apply(model)
		var drawn: PackedVector3Array = net[0].get_node("StoneGuards").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var same: bool = drawn == plain.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if key == "ir_wap5" and same: said = "The WAP-5 drew the kept net"
		if key == "ir_wdp4" and not same: said = "The WDP-4's net has changed"
		Guards._thin.erase(name)
		model.free()
	Shapes._kept = kept; Shapes._read = read; Shapes.off = off
	return true if said == "" else said

func test_the_wipers_are_still_found() -> Variant:
	# game/cab_glass.gd looks through all that stands before the glass for them.
	var Glass := preload("res://game/cab_glass.gd"); var Wipers := preload("res://game/cab_wipers.gd")
	for key: String in Guards.BARS:
		var found := []
		for barred: bool in [false, true]:
			var model: Node3D = load("res://assets/models/ported/%s.glb" % key).instantiate()
			if barred: Guards.apply(model)
			var glass := Glass.analyse(model, "bars-%s-%s" % [key, barred], Vector3(-.62, 3.2, -9.3 if key == "ir_wdp4d" else -7.4), -1.0)
			var row := []
			for w: Dictionary in Wipers.find(glass): row.append([w.pivot.snapped(Vector2.ONE * .005), w.plain])
			found.append(row); model.free()
		if found[0].is_empty() or found[0] != found[1]: return "%s's wipers were %s, are %s" % [key, found[0], found[1]]
	return true
