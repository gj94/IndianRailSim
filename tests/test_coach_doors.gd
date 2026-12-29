extends RefCounted
## Outside passenger doors that move (game/coach_side_doors.gd, passenger_portals.gd)
## and closed rake ends with the last-vehicle marks (game/coach_ends.gd).
const Side := preload("res://game/coach_side_doors.gd")
const Portals := preload("res://game/passenger_portals.gd")
const Ends := preload("res://game/coach_ends.gd")
const View := preload("res://game/ported_train_view.gd")

func _coach(key: String) -> Dictionary:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var holder := Node3D.new()
	Engine.get_main_loop().root.add_child(holder)
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
	holder.add_child(model)
	View.apply_materials(model, key, catalog[key])
	return {holder = holder, model = model, portals = Portals.new(model, key, catalog[key], [])}

func test_a_hinged_leaf_swings_into_the_coach_on_either_side():
	for side in [-1, 1]:
		for toward in [-1, 1]:
			var leaf := {kind = "swing", side = side, end = 1, toward = toward, travel = .86}
			var hinge := Vector3(side * 1.57, 1.3, 9.5)
			var shut := Side.far_edge(leaf, hinge, 0.0)
			var half := Side.far_edge(leaf, hinge, .5)
			var open := Side.far_edge(leaf, hinge, 1.0)
			if absf(shut.x - hinge.x) > .001:return "Closed leaf is not in the side"
			if not (absf(half.x) < absf(shut.x) and absf(open.x) < absf(half.x)):return "Leaf does not swing inwards (side %d)" % side
			if absf(hinge.x - open.x) < .8:return "Leaf does not open to about a right angle"
	return true

func test_leaves_start_and_stop_gently():
	if Side.eased(0.0) != 0.0 or Side.eased(1.0) != 1.0:return "Ends are not closed and open"
	if Side.eased(.05) > .05 * .5:return "The leaf jumps off its stop"
	return absf(Side.eased(.5) - .5) < .001

func test_a_plug_door_steps_out_before_it_slides_to_the_middle():
	var leaf := {kind = "slide", side = 1, end = 1, toward = -1, travel = 1.01}
	var early := Side.pose(leaf, .2).origin
	var open := Side.pose(leaf, 1.0).origin
	if early.x <= 0.0 or absf(early.z) > .02:return "It slides before stepping out: %s" % early
	if absf(open.x - Side.PLUG) > .001:return "It does not stay stepped out"
	return open.z < -1.0   # towards the middle of the car from the +z end

func test_unit_car_leaves_part_to_each_side():
	var a := Side.pose({kind = "pocket", side = 1, end = 1, dir = -1, travel = .67}, 1.0).origin
	var b := Side.pose({kind = "pocket", side = 1, end = 1, dir = 1, travel = .67}, 1.0).origin
	return a.z < -.6 and b.z > .6 and a.x == 0.0

func test_icf_and_lhb_and_vande_bharat_doors_move_their_own_leaves():
	for item in [["icf_gs", "swing"], ["lhb_gs", "swing"], ["vb_mc", "slide"]]:
		var c := _coach(item[0])
		var portals = c.portals
		var ok: bool = portals.leaves.size() == 4
		for leaf in portals.leaves:
			ok = ok and leaf.kind == item[1] and leaf.clones.is_empty() and str(leaf.node.name).begins_with("DOOR_")
			ok = ok and not portals.meshes.any(func(m): return m.get_parent() == leaf.node)
		portals.update(1, 1.0)
		for leaf in portals.leaves:
			var moved: bool = not leaf.node.transform.is_equal_approx(leaf.rest)
			ok = ok and moved == (leaf.side == 1)
		portals.update(1, 0.0)
		for leaf in portals.leaves:ok = ok and leaf.node.transform.is_equal_approx(leaf.rest)
		c.holder.free()
		if not ok:return "Leaves of %s not matched or not moved" % item[0]
	return true

func test_a_door_drawn_into_the_body_is_cut_out_and_moved():
	var c := _coach("ir_memu_dmc")
	var portals = c.portals
	# Two doorways a side, each two leaves that part.
	var ok: bool = portals.leaves.size() == 8 and portals.leaves.all(func(l): return l.kind == "pocket" and not l.clones.is_empty())
	ok = ok and portals.leaves.all(func(l): return not l.node.visible)
	portals.update(-1, .6)
	for leaf in portals.leaves:ok = ok and leaf.node.visible == (leaf.side == -1)
	# The body can be cut: its standard surfaces were given a shader with the cut-outs.
	var body: MeshInstance3D = c.model.find_child("Visual_BODY_PIVOT", true, false)
	for i in body.mesh.get_surface_count():
		var m: Material = body.get_active_material(i)
		ok = ok and m is ShaderMaterial and "passenger_openings" in (m as ShaderMaterial).shader.code
	c.holder.free()
	return ok

func test_a_converted_standard_material_keeps_its_look():
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(.8, .4, .1);m.roughness = .35;m.metallic = .2
	var s: ShaderMaterial = Portals.as_shader_material(m)
	if s == null:return "Not converted"
	if s.get_shader_parameter("albedo") != m.albedo_color:return "Colour lost"
	if not is_equal_approx(s.get_shader_parameter("roughness"), .35):return "Roughness lost"
	var glass := StandardMaterial3D.new();glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	if Portals.as_shader_material(glass).shader != Portals.BODY_ALPHA:return "Glass is not drawn with alpha"
	var tri := StandardMaterial3D.new();tri.uv1_triplanar = true
	return Portals.as_shader_material(tri) == null

func _rake(models: Array, reversed: Array = []) -> Array:
	var out := []
	for i in models.size():out.append({model = models[i], reverse = i in reversed})
	return out

func test_only_the_last_vehicle_carries_the_x_and_every_free_gangway_is_shut():
	var rake := _rake(["wap7", "icf_gs", "icf_sl", "icf_gs"])
	var first := Ends.free_ends("icf_gs", rake, 1)
	var middle := Ends.free_ends("icf_sl", rake, 2)
	var last := Ends.free_ends("icf_gs", rake, 3)
	if first.size() != 1 or first[0].tail:return "Coach behind the engine: %s" % [first]
	if not middle.is_empty():return "A coupled coach has a free end"
	if last.size() != 1 or not last[0].tail or last[0].end != 1:return "Last coach: %s" % [last]
	# Turned round, its tail is its other end.
	var turned := Ends.free_ends("icf_gs", _rake(["wap7", "icf_gs", "icf_gs"], [2]), 2)
	if turned.size() != 1 or turned[0].end != -1:return "Reversed last coach: %s" % [turned]
	# A Vande Bharat ends in driving cabs: nothing to shut or mark.
	var vb := _rake(["vb_dtc", "vb_mc", "vb_mc", "vb_dtc"], [3])
	for i in vb.size():
		if not Ends.free_ends(vb[i].model, vb, i).is_empty():return "Vande Bharat car %d marked" % i
	return true

func test_real_formations_mark_one_tail_and_never_a_cab():
	var Stock := preload("res://sim/stock/ported_stock.gd")
	for item in [["icf", "express", 1], ["lhb_wap4", "passenger", 1], ["tejas", "", 1], ["memu3", "", 0], ["demu", "", 0], ["vb16", "", 0], ["vb16o", "", 0], ["ab2", "", 0]]:
		var rake: Array = Stock.formation(item[0], item[1])
		var tails := 0
		for i in rake.size():
			for e in Ends.free_ends(rake[i].model, rake, i):tails += int(e.tail)
		if tails != item[2]:return "%s has %d marked tails" % [item[0], tails]
	return true

func test_the_marks_are_drawn_on_the_tail_end():
	var c := _coach("lhb_gs")
	var made := Ends.dress(c.model, "lhb_gs", _rake(["wap7", "lhb_gs"]), 1)
	var names: Array = made.map(func(n): return str(n.name))
	var tail: Node3D = made.filter(func(n): return str(n.name) == "TailMarks")[0] if "TailMarks" in names else null
	var ok := made.size() == 2 and "ClosedEnd" in names and tail != null
	ok = ok and tail.find_children("*", "Label3D", true, false).any(func(l): return l.text == "LV" and l.position.z > 11.5)
	# The X is two yellow strokes on the closed end, at the front of the gangway frame.
	var strokes: Array = tail.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.rotation.z != 0.0)
	ok = ok and strokes.size() == 2 and strokes.all(func(m): return m.position.z > 11.9)
	c.holder.free()
	return ok
