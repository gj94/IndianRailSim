extends RefCounted
## The simulated body water in the game (game/weather_body_water.gd): which cars get it, one
## simulation a train, the mark that tells the body shader to leave its own drops out, and the
## roof streams (game/weather_drips.gd) left off the models it covers. Generic: a model with a
## measured shape (game/train_body_profiles.gd) is dressed, one without is not.
const Layer := preload("res://game/weather_body_water.gd")
const Drips := preload("res://game/weather_drips.gd")
## A key no model will ever have, so the test holds as other families are measured.
const UNMEASURED := "zz_unmeasured_test_model"

class FakeView:
	var cars: Array[Node3D] = []
	var models: Array[Node3D] = []
	var formation: Array = []

class FakeGame:
	var train_views := {}
	# (Epic detail: two simulations at once.)
	var graphics_options = {values = {train_detail = 1.5}}

class FakeAir:
	var refreshed := []
	func refresh(car) -> void: refreshed.append(car)

func test_a_car_with_a_shape_gets_the_layer_and_one_without_does_not():
	var shaped := Node3D.new()
	var plain := Node3D.new()
	var water := Layer.dress(shaped, "vb_tc_cc")
	var none := Layer.dress(plain, UNMEASURED)
	var result = true
	if water == null or water.get_parent() != shaped: result = "a Vande Bharat car is dressed"
	elif none != null or plain.get_child_count() != 0: result = "a model without a measured shape is not"
	elif not Layer.has_shape("vb_mc") or Layer.has_shape(UNMEASURED): result = "a model takes its family's shape"
	shaped.free(); plain.free()
	return result

func test_roof_streams_only_for_models_without_the_layer():
	var cache := {}
	if Drips.keeps_roof_streams("vb_tc_cc", cache) or Drips.keeps_roof_streams("vb_dtc", cache): return "no roof streams on a Vande Bharat (no gutter)"
	if not Drips.keeps_roof_streams(UNMEASURED, cache): return "a model without the layer keeps its streams"
	if not Drips.keeps_roof_streams("", cache): return "a car of unknown model keeps its streams"
	return true

## A train of four Vande Bharat cars and one unmeasured car beside the camera, one far car.
func _scene(keys: Array = ["vb_dtc", "vb_tc_cc", "vb_mc", UNMEASURED, "vb_tc_cc"]) -> Array:
	var tree: SceneTree = Engine.get_main_loop()
	var root := Node3D.new()
	tree.root.add_child(root)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(6.0, 2.0, 0.0)
	camera.current = true
	var view := FakeView.new()
	var places := [-36.0, -12.0, 12.0, 36.0, 400.0]
	for i in keys.size():
		var car := Node3D.new()
		car.position = Vector3(0.0, 0.0, places[i])
		# The second car stands the other way round.
		if i == 2: car.rotation.y = PI
		root.add_child(car)
		var model := Node3D.new()
		car.add_child(model)
		view.cars.append(car); view.models.append(model)
		view.formation.append({model = keys[i]})
	var game := FakeGame.new()
	game.train_views = {"T1": view}
	var layer = Layer.new()
	layer.game = game
	layer.train_water = FakeAir.new()
	root.add_child(layer)
	return [root, view, layer]

func test_one_simulation_a_shape_and_copies_on_the_cars_near():
	var made := _scene()
	var root: Node3D = made[0]; var view: FakeView = made[1]; var layer = made[2]
	# (The cars are dressed in small steps, one a frame: a second is enough for all of them.)
	for k in 30: layer.update(1.0 / 30.0, 1.0, 1.0)
	var result = true
	var leaders := 0
	var copies := 0
	for i in view.models.size():
		for child in view.models[i].get_children():
			if child.name == "BodyWater": leaders += 1
			if child.name == "BodyWaterCopy": copies += 1
	if leaders != 2: result = "one simulation for the driving car's shape, one for the coaches': %d" % leaders
	elif copies != 3: result = "every near car draws the leader's drops, the leader's own too: %d copies" % copies
	elif view.models[3].get_child_count() != 0: result = "an unmeasured car is left as it is"
	elif view.models[4].get_child_count() != 0: result = "a car far from the camera is not dressed"
	if result is bool:
		var found := []
		for i in [1, 2]:
			for child in view.models[i].get_children(): if child.name == "BodyWaterCopy": found.append(child)
		if found.size() != 2: result = "both coaches have a copy"
		elif found[0].get_child_count() < 4: result = "the copy has the leader's nodes"
		elif signf(found[0].transform.basis.z.z) == signf(found[1].transform.basis.z.z): result = "a car standing the other way round has the drops mirrored along it"
		for child in view.models[1].get_children():
			if child.name == "BodyWater" and child.get_child(0).layers != 0: result = "the leader only simulates: the copies are what is seen"
	layer.update(1.0 / 30.0, 0.0, 0.0)
	root.free()
	return result

func test_the_mark_comes_with_the_drops_and_goes_when_dry():
	var made := _scene()
	var root: Node3D = made[0]; var view: FakeView = made[1]; var layer = made[2]
	var result = true
	# Until the first simulation step is in, the car keeps the shader's own drops.
	layer.update(1.0 / 30.0, 1.0, 1.0)
	if view.cars[1].get_meta("train_body_water", false): result = "no mark before there are drops"
	# (The first step runs on a worker: up to 30 s on a busy machine.)
	var deadline := Time.get_ticks_msec() + 30000
	while result is bool and not view.cars[1].get_meta("train_body_water", false) and not view.cars[2].get_meta("train_body_water", false) and Time.get_ticks_msec() < deadline:
		layer.update(1.0 / 30.0, 1.0, 1.0)
		OS.delay_msec(10)
	if result is bool and not (view.cars[1].get_meta("train_body_water", false) or view.cars[2].get_meta("train_body_water", false)): result = "a dressed car is marked once its drops are drawn"
	if result is bool and layer.train_water.refreshed.is_empty(): result = "its air is written again with the mark"
	if result is bool:
		layer.update(1.0 / 30.0, 0.0, 0.0)
		for car in view.cars:
			if car.get_meta("train_body_water", false): result = "the mark goes in dry weather"
	root.free()
	return result

func test_air_carries_the_mark():
	var air = preload("res://game/weather_train_water.gd").new()
	var car := Node3D.new()
	var mesh := MeshInstance3D.new()
	car.add_child(mesh)
	car.set_meta("train_body_water", true)
	air._write(car, Vector3.ZERO)
	var result = true
	if not air._dressed.has(car.get_instance_id()): result = "a car with the layer stays dressed at a stand"
	car.set_meta("train_body_water", false)
	air._write(car, Vector3.ZERO)
	if result is bool and air._dressed.has(car.get_instance_id()): result = "and goes back to still air without it"
	car.free(); air.free()
	return result

func test_cars_draw_their_own_openings():
	# An ICF sleeper (open windows) between two sealed ICF coaches, all near the camera.
	var made := _scene(["icf_2a", "icf_sl", "icf_2a", UNMEASURED, "icf_2a"])
	var root: Node3D = made[0]; var view: FakeView = made[1]; var layer = made[2]
	# (The cars are dressed in small steps, one a frame: a second is enough for all of them.)
	for k in 30: layer.update(1.0 / 30.0, 1.0, 1.0)
	var result = true
	var leaders := 0
	var holes := {}
	var frames := {}
	for i in 3:
		for child in view.models[i].get_children():
			if child.name == "BodyWater": leaders += 1
			if child.name == "BodyWaterCopy":
				var drops: ShaderMaterial = (child.get_node("DropsR0") as MultiMeshInstance3D).material_override
				holes[i] = int(drops.get_shader_parameter("hole_count"))
				frames[i] = (child.get_node("DropsR0") as MultiMeshInstance3D).get_instance_shader_parameter("body_place")
	# (The sleeper's window hoods are simulated: it has its own simulation; the two sealed coaches,
	# one of them turned, share one.)
	if leaders != 2: result = "one simulation for the sealed coaches, one for the sleeper: %d" % leaders
	elif holes.size() != 3: result = "all three cars draw it: %d" % holes.size()
	elif holes[1] < 18 or holes[0] != 0: result = "the sleeper's open windows are its own (%d), the sealed coach has none (%d)" % [holes[1], holes[0]]
	elif frames[0] != Vector2(1.0, -10.6) or frames[2] != frames[0]: result = "each copy node carries the body_place of the node it copies (the shaders find the car's frame from it): %s" % str(frames)
	elif view.models[1].get_node_or_null("BodyWaterCopy/Spouts") == null: result = "every ICF car pours from its own corner spouts"
	root.free()
	return result

func test_icf_gutter_streams_are_the_layers_and_lhb_bodied_cars_have_no_gutter():
	if Drips.keeps_roof_streams("icf_sl", {}): return "an ICF coach's gutter and spouts are drawn by the layer"
	if Drips.guttered("ir_tejas_cc", false) or Drips.guttered("ir_ddeck", false): return "the LHB-bodied ir_ cars have no rain gutter"
	if not Drips.guttered("icf_2a", false): return "an ICF coach has its gutter"
	return true

func test_cars_differing_only_in_what_is_drawn_share_a_simulation():
	var layer = Layer.new()
	var result = true
	if layer._signature("lhb_3a") != layer._signature("lhb_2a"): result = "LHB coaches differing only in their glass share one simulation"
	elif layer._signature("icf_sl") == layer._signature("icf_2a"): result = "an ICF sleeper's hooded windows are simulated: not shared with a sealed coach"
	elif layer._signature(UNMEASURED) != "": result = "an unmeasured model has none"
	layer.free()
	return result

func test_a_locomotives_parts_are_drawn_on_its_copy():
	# A WAP-7 (cab fronts as parts of its own) beside the camera, then three coaches.
	var made := _scene(["wap7", UNMEASURED, UNMEASURED, UNMEASURED, UNMEASURED])
	var root: Node3D = made[0]; var view: FakeView = made[1]; var layer = made[2]
	for k in 8: layer.update(1.0 / 30.0, 1.0, 1.0)
	var result = true
	var leader: Node = view.models[0].get_node_or_null("BodyWater")
	var copy: Node = view.models[0].get_node_or_null("BodyWaterCopy")
	if leader == null or copy == null: result = "the locomotive has its simulation and its copy"
	else:
		var theirs: int = Layer.layer_nodes(leader).size()
		var mine := 0
		for n in copy.get_children(): if n is MultiMeshInstance3D: mine += 1
		for n in view.models[0].get_children(): if n is MultiMeshInstance3D: mine += 1
		var parts := 0
		for entry: Array in Layer.layer_nodes(leader): if str(entry[0]).contains("/"): parts += 1
		if parts == 0: result = "a WAP-7 has parts (its cab fronts)"
		elif mine != theirs: result = "every node of the locomotive's water, its parts' too, is copied: %d of %d" % [mine, theirs]
		for n in leader.find_children("*", "VisualInstance3D", true, false):
			if (n as VisualInstance3D).layers != 0: result = "the leader's parts are not seen either"
	root.free()
	return result

func test_a_train_leaving_the_map_does_not_stop_the_others_water():
	# Its cars are freed up to a quarter of a second before it leaves the list (seen at x32,
	# 23 December 2026: "Trying to cast a freed object" stopped every train's water that frame).
	var made := _scene()
	var root: Node3D = made[0]; var gone: FakeView = made[1]; var layer = made[2]
	var stays := FakeView.new()
	for i in 2:
		var car := Node3D.new()
		car.position = Vector3(4.0, 0.0, i * 24.0)
		root.add_child(car); stays.cars.append(car); stays.models.append(car)
		stays.formation.append({model = "vb_mc"})
	var air = preload("res://game/weather_train_water.gd").new()
	air.game = layer.game
	root.add_child(air)
	air._near = [gone, stays]; air._scan = 10.0
	gone.cars[0].free()
	air.update(1.0 / 60.0, 1.0)
	var result = true
	if not air._histories.has(stays.get_instance_id()): result = "the train that stays keeps its water"
	elif air._histories.has(gone.get_instance_id()): result = "the one leaving is passed over"
	root.free()
	return result
