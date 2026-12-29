extends RefCounted
## The orange Vande Bharat (game/orange_vande_bharat.gd, docs/vb-orange.md): the blue train's cars in another dress.
const Orange := preload("res://game/orange_vande_bharat.gd")
const View := preload("res://game/ported_train_view.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Far := preload("res://game/far_train.gd")
const Queue := preload("res://game/train_build_queue.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")

func _train(choice: String) -> Dictionary:
	var top := Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(top)
	var world: RailWorld = PortedFleet.build(choice)
	var view = View.new()
	view.build(world.trains.values()[0], world.graph, top, null)
	return {top = top, view = view}

static func _materials(model: Node3D) -> Dictionary:
	var out := {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.name == &"OrangeMarks" or "@" in str(model.get_path_to(mesh)): continue
		for s in mesh.mesh.get_surface_count(): out["%s/%d" % [model.get_path_to(mesh), s]] = mesh.get_active_material(s)
	return out

func test_it_is_the_blue_train_in_all_but_its_dress():
	for pair: Array in [["vb8o", "vb8"], ["vb16o", "vb16"]]:
		var orange := Stock.formation(pair[0]); var blue := Stock.formation(pair[1])
		if orange.size() != blue.size(): return "another number of cars"
		for i in orange.size():
			if orange[i].get("dress", "") != "orange" or blue[i].has("dress"): return "%s, car %d: the dress" % [pair[0], i]
			var bare: Dictionary = orange[i].duplicate(); bare.erase("dress")
			if bare != blue[i]: return "%s, car %d differs from the blue one" % [pair[0], i]
		var a := Train.new("A", 1); var b := Train.new("B", 1)
		Stock.configure(a, pair[0]); Stock.configure(b, pair[1])
		for what in ["length", "mass", "max_speed", "max_accel", "max_power", "service_decel", "emergency_decel", "can_change_ends"]:
			if a.get(what) != b.get(what): return "%s: %s %s, not %s" % [pair[0], what, a.get(what), b.get(what)]
		if Stock.drag_for(pair[0]) != Stock.drag_for(pair[1]) or Stock.top_speed_kmh(pair[0]) != Stock.top_speed_kmh(pair[1]): return pair[0] + ": drag or top speed"
	return true

func test_every_car_and_material_of_the_dress_is_there():
	var data := Orange.data()
	var models := {}
	for choice: String in Stock.ORANGE:
		for entry: Dictionary in Stock.formation(choice): models[entry.model] = true
	if models.size() != 7 or data.cars.size() != 7: return "seven kinds of car"
	var used := {}
	for key: String in models:
		if not data.cars.has(key): return "no paint for " + key
		var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/%s_detail/materials.json" % key))
		for entry: Dictionary in index.materials: used[Orange.role(entry.name, key)] = true
	for name: String in data.materials:
		if not used.has(name): return "no car has the material " + name
	return true

func test_the_dress_is_put_on_and_the_blue_train_stays_blue():
	var blue := _train("vb16"); var before := {}
	for i in blue.view.models.size(): before[i] = _materials(blue.view.models[i])
	var orange := _train("vb16o")
	var said = _compare(blue.view, orange.view, before)
	blue.top.free(); orange.top.free()
	return said

func _compare(blue, orange, before: Dictionary):
	var twins := {}; var rules: Dictionary = Orange.data().materials
	for i in blue.models.size():
		var key: String = orange.formation[i].model
		var now := _materials(blue.models[i]); var other := _materials(orange.models[i])
		if now != before[i]: return "car %d of the blue train changed" % i
		if blue.models[i].has_node("OrangeMarks") or not orange.models[i].has_node("OrangeMarks"): return "car %d: the lettering" % i
		var painted := 0
		for at: String in now:
			var a: Material = now[at]; var b: Material = other.get(at)
			if b == null: return "%s is missing on the orange car %d" % [at, i]
			var is_shadow := at.contains("Shadow_")
			if not is_shadow and rules.has(Orange.role(a.resource_name, key)):
				if a == b: return "%s: %s is not dressed" % [key, a.resource_name]
				if a.resource_name != b.resource_name: return "a twin has another name"
				if twins.has(b) and twins[b] != a: return "one twin for two materials"
				twins[b] = a; painted += 1
			elif a != b and rules.has(Orange.role(a.resource_name, key)): return "%s: %s should be shared" % [key, a.resource_name]
		if painted < 6: return "%s: only %d surfaces dressed" % [key, painted]
	return true

## A line the shader compiler refuses leaves a shader without its uniforms.
func test_the_painted_shaders_compile():
	var orange := _train("vb8o"); var seen := {}; var said = true
	for model: Node3D in orange.view.models:
		var lettering: ShaderMaterial = (model.get_node("OrangeMarks") as MeshInstance3D).get_active_material(0)
		var of_it: Array = lettering.shader.get_shader_uniform_list().map(func(u): return u.name)
		if "passage_count" not in of_it or "stock_age" not in of_it: said = "the lettering's shader: %s" % [of_it]
		for body in _materials(model).values():
			if not str(body.resource_name).ends_with("VB02_white"): continue
			for what in ["stock_age", "stock_box"]:
				if body.get_shader_parameter(what) != lettering.get_shader_parameter(what): said = "the lettering does not wear with the car: " + what
		for material in _materials(model).values():
			if not material is ShaderMaterial or seen.has(material.shader) or not material.shader.code.contains("vb_orange_paint"): continue
			seen[material.shader] = true
			var names: Array = material.shader.get_shader_uniform_list().map(func(u): return u.name)
			if "vbo_panel" not in names and "vbo_seats" not in names: said = "a shader did not compile: %s" % material.resource_name
			if "source_values" not in names: said = "the source finish is gone: %s" % material.resource_name
	orange.top.free()
	if seen.size() < 4: return "only %d painted shaders" % seen.size()
	return said

func test_far_away_it_has_its_own_colours_on_the_same_skin():
	for key: String in Orange.data().cars:
		var a := Far.form(key); var b := Far.form(key, "orange")
		if a.mesh != b.mesh: return key + ": another skin"
		if a.material == b.material or a.material.get_shader_parameter("colour") == b.material.get_shader_parameter("colour"): return key + ": blue from far away"
		if a.material.get_shader_parameter("finish") != b.material.get_shader_parameter("finish"): return key + ": another finish"
		for path: String in Queue.detail_paths(key, "orange"):
			if not ResourceLoader.exists(path): return "listed file does not exist: " + path
		if Orange.MARKS not in Queue.detail_paths(key, "orange") or Orange.MARKS in Queue.detail_paths(key): return key + ": the lettering's file"
	return true

func test_it_is_offered_and_treated_as_a_vande_bharat():
	var Library := preload("res://game/journey_library.gd")
	for pair: Array in [["vb8o", "vb8"], ["vb16o", "vb16"]]:
		if pair[0] not in Stock.CHOICES or "orange" not in str(Stock.LABELS.get(pair[0], "")): return pair[0] + " is not offered"
		if not Library.in_group(pair[1], pair[0]) or not Library.in_group(pair[1], pair[1]): return pair[0] + ": the service list's group"
		var t := Train.new("A", 1); t.stock_kind = "ported:" + pair[0]
		var u := Train.new("B", 1); u.stock_kind = "ported:" + pair[1]
		if preload("res://game/cab_brake.gd").kind(t) != preload("res://game/cab_brake.gd").kind(u): return pair[0] + ": the brake"
		if preload("res://disruptions/engines.gd").sort(t) != "vande": return pair[0] + ": its troubles"
	return true
