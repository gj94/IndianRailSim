extends RefCounted
## The far form of other trains (game/far_train.gd, docs/other-trains.md).
const Far := preload("res://game/far_train.gd")
const Visibility := preload("res://game/train_visibility.gd")
const View := preload("res://game/ported_train_view.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

class Camera extends Node3D:
	var mode := 3; var _blend := 1.0; var fov := 70.0
class Game extends Node3D:
	var cam: Camera; var train := {id = "ME", cab_end = 1}; var tv; var walker = null; var wv = null
	func own_train_id() -> String: return "ME"

func test_every_vehicle_that_runs_has_a_far_form():
	var missing := []
	for choice: String in Stock.CHOICES:
		for profile: String in Stock.profiles(choice):
			for entry: Dictionary in Stock.formation(choice, profile):
				if Far.form(entry.model).is_empty() and entry.model not in missing: missing.append(entry.model)
	return true if missing.is_empty() else "no far form (tools/bake_far_trains.gd): %s" % [missing]

func test_a_far_form_fills_the_place_of_its_vehicle():
	for key: String in ["wap7", "icf_gs", "lhb_3a", "vb_dtc", "ir_wdp4"]:
		var model: Node3D = load("res://assets/models/ported/%s.glb" % key).instantiate()
		var whole := AABB(); var first := true
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if not Far.outside(mesh) or Far.coupler(mesh): continue
			var box := _place(model, mesh) * mesh.get_aabb()
			whole = box if first else whole.merge(box); first = false
		model.free()
		var far: AABB = Far.form(key).mesh.get_aabb()
		if absf(far.size.x - whole.size.x) > .5 or absf(far.size.y - whole.size.y) > .5 or absf(far.size.z - whole.size.z) > 1.4 or far.get_center().distance_to(whole.get_center()) > .75: # (a WDP4's end platform is left out)
			return "%s: far form %s, vehicle %s" % [key, far, whole]
		if Far.form(key).mesh.get_surface_count() != 1: return key + ": more than one surface"
	return true

static func _place(model: Node3D, mesh: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY; var at: Node = mesh
	while at != model: t = (at as Node3D).transform * t; at = at.get_parent()
	return t

func test_the_range_follows_the_picture():
	if absf(Far.range_of(2160, 70, 1.0) - 200.0) > 2.0: return "4K: %.0f m" % Far.range_of(2160, 70, 1.0)
	if Far.range_of(900, 70, 1.0) != Far.NEAREST: return "1600x900: %.0f m" % Far.range_of(900, 70, 1.0)
	if Far.range_of(900, 20, 1.0) < 300.0: return "a zoomed view must keep the full models further out"
	if Far.range_of(2160, 70, .5) < 60.0: return "too near"
	if Far.wanted(true, false, 2000.0, 300.0): return "never the player's own train"
	if not Far.wanted(false, false, 301.0, 300.0) or Far.wanted(false, false, 299.0, 300.0): return "beyond the range only"
	if not Far.wanted(false, true, 290.0, 300.0) or Far.wanted(false, true, 280.0, 300.0): return "a little nearer before it goes back"
	return true

func test_a_train_changes_a_few_vehicles_a_frame_and_its_own_parts_come_back():
	var game := Game.new(); game.cam = Camera.new(); game.add_child(game.cam)
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.wv = {loading = false}
	var view := {far_forms = [], cars = [], formation = range(5)}
	for i in 5:
		var car := Node3D.new(); game.add_child(car); var model := Node3D.new(); car.add_child(model); view.cars.append(car)
		var shown := MeshInstance3D.new(); shown.name = "Visual_BODY"; model.add_child(shown)
		var put_away := MeshInstance3D.new(); put_away.name = "Visual_LEAF"; put_away.visible = false; model.add_child(put_away)
		view.far_forms.append(Far.dress(car, model, "icf_gs", [shown, put_away]))
	Far._frame = -1
	for i in 5: Far.apply(game, view, i, false, 1000.0)
	var far: int = view.far_forms.filter(func(f): return f.shown).size()
	var said := ""
	if far != Far.CHANGES_PER_FRAME: said = "%d vehicles changed in one frame" % far
	Far._changes = 0
	for i in 5: Far.apply(game, view, i, false, 20.0)
	for f: Dictionary in view.far_forms:
		if f.shown or f.node.visible or not f.parts[0].visible or f.parts[1].visible: said = "a train suddenly near must be whole at once, as it was"
	for i in 5: Far._changes = 0; Far.apply(game, view, i, false, Far.NEAREST * 1.3)
	if view.far_forms.map(func(f): return f.shown) != [false, true, true, true, false]: said = "the ends keep the full model further out"
	Far.apply(game, view, 0, true, 5000.0)
	if view.far_forms[0].shown: said = "your own train took the far form"
	game.free()
	return true if said.is_empty() else said
