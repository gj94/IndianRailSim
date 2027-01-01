extends RefCounted
## Which glass of a vehicle is a window (game/cab_glass.gd), and that the rain finds the side windows of every ICF coach.
const CabGlass := preload("res://game/cab_glass.gd")
const View := preload("res://game/ported_train_view.gd")
const Panes := preload("res://game/window_panes.gd")

func _glass(label: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.resource_name = label; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func test_sealed_glazing_is_a_window_and_an_led_is_not():
	if not CabGlass.is_window_material(_glass("icf_3a_GLASS sealed passenger glazing alpha fallback")): return "the sealed glass of the ICF coaches is no window"
	for label in ["led_glass", "Sign LED cover glass", "sealed LED glass", "headlamp glass", "GlassFrost"]:
		if CabGlass.is_window_material(_glass(label)): return "%s is taken for a window" % label
	return true

func test_rain_finds_the_windows_of_the_icf_coaches():
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in ["icf_3a", "icf_sl"]:
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, catalog[key])
		var sheet: Array = Panes.make(model, []).side
		model.free()
		if sheet.is_empty(): return "%s has no side windows for the rain" % key
	return true

const WindowRain := preload("res://game/coach_window_rain.gd")

func test_water_on_the_side_glass_never_jumps():
	var water := WindowRain.Flow.new()
	var speed := 0.0
	for i in 60 * 90:
		speed = clampf(speed + (.5 if i < 60 * 60 else -1.0) / 60.0, 0.0, 30.0)
		var was: Vector3 = water.gone; var dir: Vector2 = water.dir
		water.step(1.0 / 60.0, .75, speed, 1.0)
		for k in 3:
			var on := fposmod(water.gone[k] - was[k], water.WRAP)
			if on > .06: return "at %.1f m/s it went on by %.3f in a frame" % [speed, on]
		if i > 0 and dir.angle_to(water.dir) > .004: return "the slant turns by %.4f in a frame" % dir.angle_to(water.dir)
	return true

func test_streams_need_rain_and_beads_no_longer_fall_without_it():
	var water := WindowRain.Flow.new()
	water.step(1.0, .75, 22.0, 1.0)
	if water.flow < .99 or water.dir.x <= absf(water.dir.y): return "no streams back along the glass in heavy rain: %s %s" % [water.flow, water.dir]
	for i in 10: water.step(1.0, 0.0, 22.0, 1.0)
	var hits: float = water.gone.z
	water.step(1.0, 0.0, 22.0, 1.0)
	if water.flow > 0.0 or water.gone.z != hits: return "still wet from nowhere"
	var light := WindowRain.Flow.new(); light.step(1.0, .25, 22.0, 1.0)
	return true if light.flow < .4 else "light rain streams as heavy rain does"

func test_each_window_turns_about_its_own_middle():
	var pane := func(z: float, y: float) -> Array: return [Vector3(1.5, y, z), Vector3(1.5, y + .3, z), Vector3(1.5, y, z + .5)]
	var verts := PackedVector3Array()
	for at in [[-2.0, 2.1], [-2.0, 2.5], [0.0, 2.1]]: verts.append_array(pane.call(at[0], at[1]))
	var middles := Panes._middles(verts)
	return true if middles[0].is_equal_approx(Vector2(-1.75, 2.45)) and middles[3] == middles[0] and middles[6].is_equal_approx(Vector2(.25, 2.25)) else str(middles)

func test_the_rain_is_on_the_outer_of_two_panes():
	var pane := func(x: float, z: float) -> Array: return [Vector3(x, 2, z), Vector3(x, 3, z), Vector3(x, 2, z + 1), Vector3(x, 3, z), Vector3(x, 3, z + 1), Vector3(x, 2, z + 1)]
	var tris := PackedVector3Array()
	for at in [[1.50, 0.0], [1.53, 0.0], [-1.53, 0.0], [-1.50, 0.0], [1.50, 3.0]]: tris.append_array(pane.call(at[0], at[1]))
	var kept := Panes.outer_panes(tris)
	if kept.size() != 18: return "%d corners left of 30, 18 expected" % kept.size()
	for v in kept:
		if v.z < 2.0 and absf(v.x) < 1.52: return "the inner pane kept its drops"
	return true

func test_the_doors_windows_have_rain_that_turns_with_them():
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in ["lhb_3a", "icf_sl"]:
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, catalog[key])
		var hinge: Node3D = model.find_children("Visual_DOOR_*", "MeshInstance3D", true, false)[0].get_parent()
		hinge.set_meta("closed", hinge.transform); hinge.rotate_y(1.2)
		var doors: Array = Panes.make(model, []).doors
		var text := ""
		if doors.size() < 4: text = "%s: %d doors with a window" % [key, doors.size()]
		for door: Array in doors:
			var leaf: Node3D = model.find_child(door[0], true, false); var box: AABB = Panes._closed_to_root(model, leaf) * Panes._mesh(door[1]).get_aabb()
			if box.size.x > .08 or box.position.y < 1.8 or absf(box.get_center().z) < 8.0: text = "%s: a door's window at %s" % [key, box]
		model.free()
		if not text.is_empty(): return text
	return true

func test_both_sides_of_every_coach_and_the_doors_of_units_are_wet():
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in ["ir_tejas_cc", "ir_garibrath_3a", "ir_memu_dmc", "ab2_sl"]:
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		View.apply_materials(model, key, catalog[key])
		var leaves: Array = preload("res://game/passenger_portals.gd").new(model, key, catalog[key], []).leaves
		var panes := Panes.make(model, leaves); var area := [0.0, 0.0]
		model.free()
		var v: PackedVector3Array = panes.side[0]
		for t in range(0, v.size(), 3): area[int(v[t].x > 0.0)] += (v[t + 1] - v[t]).cross(v[t + 2] - v[t]).length() * .5
		if minf(area[0], area[1]) < maxf(area[0], area[1]) * .8: return "%s: %.1f m2 of glass on the left, %.1f on the right" % [key, area[0], area[1]]
		for id: String in panes.leaves:
			var box := Panes._mesh(panes.leaves[id]).get_aabb()
			if box.size.z > 1.2 or box.size.x > .1: return "%s: the glass of door %s is %s" % [key, id, box]
		print("PANES %s: %.1f and %.1f m2, %d doors, %d leaves" % [key, area[0], area[1], panes.doors.size(), panes.leaves.size()])
	return true
