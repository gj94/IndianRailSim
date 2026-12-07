extends RefCounted
## The driver's view: on the left in every cab, an eye point of its own for each
## imported cab, thinner stone guards, and zoom from the controller.
const Shift := preload("res://game/controller_camera_shift.gd")
const Guards := preload("res://game/stone_guards.gd")

class Pad extends RefCounted:
	var game
	var home_fov := -1.0
	var _seat_hold_used := false
	var sensitivity := 1.0
	var invert_y := false
	func trigger(_axis: int) -> float: return 0.0

class Game extends RefCounted:
	var cam

func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))

func test_the_driver_sits_on_the_left_in_every_cab():
	var manifest := _manifest()
	for id: String in manifest:
		for eye: Dictionary in manifest[id].get("eyes", []):
			# Front cabs look towards -Z and rear cabs towards +Z; the left is then x*z > 0.
			if eye.position[0] * eye.position[2] <= 0: return "%s has a driver's eye on the right or the centre line: %s" % [id, eye.position]
	return true

func test_no_imported_cab_keeps_the_generic_eye_point():
	var manifest := _manifest()
	var seen := 0
	for id: String in manifest:
		if not id.begins_with("ir_"): continue
		for eye: Dictionary in manifest[id].get("eyes", []):
			seen += 1
			if is_equal_approx(eye.position[1], 3.1) and is_equal_approx(absf(eye.position[0]), .62): return id + " still has the generic eye (3.1 m up, 0.62 m off centre)"
			if eye.position[1] < 2.4 or eye.position[1] > 3.7: return "%s eye height %.2f m is outside any cab" % [id, eye.position[1]]
	return seen >= 13

func test_unit_cab_eyes_sit_inside_their_windscreen_height():
	# MEMU, DEMU and EMU windscreens span 2.19-3.05 m above the rail (measured from the models).
	var manifest := _manifest()
	for id: String in ["ir_memu_dmc", "ir_demu_dpc", "ir_emu_dmc"]:
		var height: float = manifest[id].eyes[0].position[1]
		if height < 2.4 or height > 2.9: return "%s eye at %.2f m is not within its windscreen" % [id, height]
	return true

func test_stone_guard_bars_are_thinned_and_every_bar_is_kept():
	var model: Node3D = (load("res://assets/models/ported/ir_wap4.glb") as PackedScene).instantiate()
	var found := false
	for body: MeshInstance3D in model.find_children("Visual_BODY_PIVOT*", "MeshInstance3D", true, false):
		for surface in body.mesh.get_surface_count():
			var material := body.mesh.surface_get_material(surface)
			if material == null or not material.resource_name.ends_with(Guards.MATERIAL_SUFFIX): continue
			found = true
			var before: PackedVector3Array = body.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			var thin: ArrayMesh = Guards.thinned(body.mesh, surface)
			if thin == null:
				model.free(); return "The WAP-4's guard was not recognised as separate bars"
			var after: PackedVector3Array = thin.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			if after.size() != before.size():
				model.free(); return "Thinning changed the number of vertices"
			# The first bar is a 22 mm frame bar along x: its cross-section must shrink, its length must not.
			var span_before := Vector3.ZERO; var span_after := Vector3.ZERO
			var low_b := before[0]; var high_b := before[0]; var low_a := after[0]; var high_a := after[0]
			for i in 16:
				low_b = Vector3(minf(low_b.x, before[i].x), minf(low_b.y, before[i].y), minf(low_b.z, before[i].z)); high_b = Vector3(maxf(high_b.x, before[i].x), maxf(high_b.y, before[i].y), maxf(high_b.z, before[i].z))
				low_a = Vector3(minf(low_a.x, after[i].x), minf(low_a.y, after[i].y), minf(low_a.z, after[i].z)); high_a = Vector3(maxf(high_a.x, after[i].x), maxf(high_a.y, after[i].y), maxf(high_a.z, after[i].z))
			span_before = high_b - low_b; span_after = high_a - low_a
			var long_before := maxf(span_before.x, maxf(span_before.y, span_before.z)); var long_after := maxf(span_after.x, maxf(span_after.y, span_after.z))
			var thin_before := minf(span_before.x, minf(span_before.y, span_before.z)); var thin_after := minf(span_after.x, minf(span_after.y, span_after.z))
			if absf(long_after - long_before) > .002:
				model.free(); return "A bar changed length: %.3f -> %.3f m" % [long_before, long_after]
			if thin_after > thin_before * .5:
				model.free(); return "A bar is still %.1f mm thick (was %.1f)" % [thin_after * 1000.0, thin_before * 1000.0]
	model.free()
	return found

func test_holding_r3_and_pushing_the_left_stick_zooms_the_cab_view():
	var cam = preload("res://game/camera_rig.gd").new()
	cam.mode = 1 # CAB
	cam.cab_fov = 70.0
	var game := Game.new(); game.cam = cam
	var pad := Pad.new(); pad.game = game
	for i in 240: Shift.process(pad, Vector2(0, -1), Vector2.ZERO, 1.0 / 60.0) # stick pushed up
	var zoomed_in: float = cam.cab_fov
	for i in 480: Shift.process(pad, Vector2(0, 1), Vector2.ZERO, 1.0 / 60.0) # stick pulled down
	var zoomed_out: float = cam.cab_fov
	cam.free()
	if not is_equal_approx(zoomed_in, Shift.FOV_RANGE.x): return "Zooming in stopped at %.1f degrees, not %.1f" % [zoomed_in, Shift.FOV_RANGE.x]
	if not is_equal_approx(zoomed_out, Shift.FOV_RANGE.y): return "Zooming out stopped at %.1f degrees, not %.1f" % [zoomed_out, Shift.FOV_RANGE.y]
	if Shift.FOV_RANGE.x > 26.0: return "The cab view should zoom in to about 24 degrees"
	return pad._seat_hold_used
