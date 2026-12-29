extends RefCounted
## What is worked out from the trains' models when a type is first used, as the build left it
## (docs/smooth-steps.md, "New trains"): the doorways cut out of the body, where the route
## boards and the Vande Bharat's lamps are, the thinned stone guards, the window glass the rain lies on.
##
## The game used to work them out in play. For that a mesh's vertices are read back from the
## graphics card, and the renderer finishes every frame under way before each one: the first
## MEMU, Tejas or Garib Rath to come near read about fifty surfaces, an LHB express forty,
## each a frame some 15 ms late (26 December 2026). The answers never change, so the build
## asks once (tools/prepare_railway.gd). What the file does not hold is worked out as before.
const Railway := preload("res://sim/prepared_railway.gd")
const FILE := "res://data/prepared/train_shapes.bin"
const FORMAT := 2
const MODELS := "res://assets/models/ported/"
const SOURCES := ["res://game/train_shapes.gd", "res://game/passenger_portals.gd", "res://game/coach_route_boards.gd", "res://game/stone_guards.gd",
	"res://game/ported_train_view.gd", "res://game/coach_side_doors.gd", "res://game/gangway_connection.gd", "res://game/passage_doors.gd",
	"res://game/window_panes.gd", "res://game/cab_glass.gd"]
static var off := OS.get_environment("TRAIN_GAME_PREPARED") == "0"
static var _kept := {}
static var _read := false
static var _given := {}
static var _lock := Mutex.new()

## A packaged game trusts its copy; from the project folder a changed model or script means
## another key, and the shapes are worked out in play.
static func key(stamped: bool) -> String:
	var parts := [FORMAT, Engine.get_version_info().string]
	if stamped:
		for path: String in SOURCES: parts.append([path, FileAccess.get_modified_time(path), FileAccess.get_size(path)])
		for name: String in DirAccess.get_files_at(MODELS):
			if name.get_extension() in ["glb", "json"]: parts.append([name, FileAccess.get_modified_time(MODELS + name), FileAccess.get_size(MODELS + name)])
		parts.append(Railway.stamps(["res://data/interiors"]))
	return JSON.stringify(parts).sha256_text()

## One kind of shape ("doors", "boards", "lamps", "guards", "panes"), or {}.
static func of(kind: String) -> Dictionary:
	if off: return {}
	_lock.lock()
	if not _read:
		_read = true
		if FileAccess.file_exists(FILE): _kept = Railway.read(FILE, key(not Railway.packaged()))
	_lock.unlock()
	return _kept.get(kind, {})

## The doorway pieces of one model, put where passenger_portals.gd looks for them.
static func give_doors(model: String, trimmed: Dictionary) -> void:
	_lock.lock()
	var had: bool = _given.has(model)
	_given[model] = true
	_lock.unlock()
	if had: return
	var doors: Dictionary = of("doors").get(model, {})
	for identity: String in doors:
		if not trimmed.has(identity): trimmed[identity] = {mesh = mesh_of(doors[identity].pieces), surfaces = doors[identity].surfaces.duplicate()}

static func mesh_of(pieces: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for arrays: Array in pieces: mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func pieces_of(mesh: ArrayMesh) -> Array:
	return range(mesh.get_surface_count()).map(func(s: int) -> Array: return mesh.surface_get_arrays(s))

## Every model's shapes, worked out by the scripts that use them. For the build and the test.
static func make() -> Dictionary:
	var View = load("res://game/ported_train_view.gd") # (loaded here: these scripts name this one)
	var Portals = load("res://game/passenger_portals.gd")
	var Boards = load("res://game/coach_route_boards.gd")
	var Guards = load("res://game/stone_guards.gd")
	var Panes = load("res://game/window_panes.gd")
	var was := off
	off = true
	for table: Dictionary in [Portals._trimmed, Boards._found, Guards._thin, View._lamp_sides]: table.clear()
	var out := {doors = {}, boards = {}, lamps = {}, guards = {}, panes = {}}
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MODELS + "manifest.json"))
	for model: String in catalog:
		var scene: PackedScene = load(MODELS + model + ".glb")
		View.prepare_materials(scene, model, catalog[model])
		var node: Node3D = scene.instantiate()
		if model.begins_with("vb_"):
			var car := Node3D.new(); car.add_child(node)
			var heads := []
			for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
				for s in mesh.mesh.get_surface_count():
					if View.is_head_lamp(mesh.mesh.surface_get_material(s)): heads.append({node = mesh, surface = s})
			out.lamps[model] = View.lamp_sides(model, heads, car)
			car.free()
		else: node.free()
		node = scene.instantiate()
		View.apply_materials(node, model, catalog[model])
		out.panes[model] = Panes.make(node, Portals.new(node, model, catalog[model], []).leaves)
		node.free()
		out.doors[model] = {}
		out.boards[model] = Boards.boards(null, model).map(func(b: Dictionary) -> Dictionary:
			var row := b.duplicate(); row.erase("material"); return row)
	for identity: String in Portals._trimmed:
		out.doors[identity.get_slice("/", 0)][identity] = {pieces = pieces_of(Portals._trimmed[identity].mesh), surfaces = Portals._trimmed[identity].surfaces}
	for name: String in Guards._thin: out.guards[name] = [] if Guards._thin[name] == null else pieces_of(Guards._thin[name])
	for table: Dictionary in [Portals._trimmed, Boards._found, Guards._thin, View._lamp_sides]: table.clear()
	_given.clear()
	off = was
	return out
