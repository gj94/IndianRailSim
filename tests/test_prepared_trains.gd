extends RefCounted
## The trains' shapes the build works out (game/train_shapes.gd) are what the game would, and
## with them a new type of train reads nothing back from the graphics card.
const Railway := preload("res://sim/prepared_railway.gd")
const Shapes := preload("res://game/train_shapes.gd")
const Portals := preload("res://game/passenger_portals.gd")
const Boards := preload("res://game/coach_route_boards.gd")
const View := preload("res://game/ported_train_view.gd")

func _file() -> Dictionary:
	return Railway.read(Shapes.FILE, Shapes.key(true)) if FileAccess.file_exists(Shapes.FILE) else {}

func test_the_trains_shapes_are_what_the_game_works_out() -> Variant:
	var kept := _file()
	if kept.is_empty(): return true # none made here, or from other models: the game works them out
	var made := Shapes.make()
	for name: String in made:
		if var_to_bytes(made[name]) == var_to_bytes(kept[name]): continue
		for inner in made[name]:
			if var_to_bytes(made[name][inner]) != var_to_bytes(kept[name].get(inner)): return "%s / %s differs" % [name, inner]
		return "%s holds what is no longer there" % name
	return true

## The build asks for this one with TRAIN_GAME_BUILD=1: there, a file that is missing or was made from other models or
## scripts is a failure. The game itself would only cast as it did before, many times dearer, and say nothing.
func test_every_model_finds_its_shadow_meshes() -> Variant:
	const Shadows := preload("res://game/train_shadow_shapes.gd")
	var building := OS.get_environment("TRAIN_GAME_BUILD") == "1"
	if building and _file().is_empty(): return Shapes.FILE + " is missing or stale: run tools/prepare_railway.gd"
	if not building and Shadows.kept("ir_memu_dmc").is_empty(): return true
	var made := Shadows.make_all()
	if made.is_empty(): return "no model casts with joined meshes"
	for model: String in made:
		var kept := Shadows.kept(model)
		if kept.is_empty(): return "%s: %s is missing, or stale (run tools/prepare_railway.gd)" % [model, Shadows.FILE]
		if var_to_bytes(kept) != var_to_bytes(made[model]): return "%s: its shadow meshes in the file are not those of the model" % model
	return true

func test_a_new_type_of_train_finds_every_shape_it_asks_for() -> Variant:
	if _file().is_empty(): return true
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Shapes.MODELS + "manifest.json"))
	for model: String in ["ir_memu_dmc", "ir_tejas_cc", "ab2_sl", "lhb_sl", "icf_sl"]:
		Boards._found.erase(model); Shapes._given.erase(model)
		for identity: String in Portals._trimmed.keys():
			if identity.begins_with(model + "/"): Portals._trimmed.erase(identity)
		Shapes.give_doors(model, Portals._trimmed)
		var before: int = Portals._trimmed.size()
		var had: bool = Shapes.of("doors")[model].size() > 0
		View.prepare_materials(load(Shapes.MODELS + model + ".glb"), model, catalog[model])
		if Portals._trimmed.size() != before: return "%s: %d doorway pieces were not in the file" % [model, Portals._trimmed.size() - before]
		if model.begins_with("ir_") and not had: return model + " has no doorways in the file"
		if model.begins_with("lhb_") or model.begins_with("icf_"):
			if Boards._found[model].is_empty(): return model + ": no route boards"
			for board: Dictionary in Boards._found[model]:
				if board.material == null: return model + ": a route board without its paint"
	return true
