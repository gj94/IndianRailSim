extends RefCounted
## The far form of the trains you are not in (docs/other-trains.md, 27 December 2026).
##
## A coach of the full model is a hundred-odd surfaces and, at its coarsest, 20,000 to 130,000
## triangles at any distance, for something ten pixels high. Beyond range_of() its outside is one skin
## of about 2,000 triangles with one material (tools/bake_far_trains.gd drew it from the model
## itself), and coaches of one type are one draw call. The pantographs, the lamps and everything hung on
## the model later stay. Presentation only; never your own train.
const ROOT := "res://assets/models/ported/far/"
const SHADER := preload("res://game/shaders/far_train.gdshader")
## A vehicle takes its far form when a metre of it is fewer pixels than this: about 200 m away on a 4K
## screen with a 70 degree view, 160 m (NEAREST) at 1600x900.
const PIXELS_A_METRE := 7.7
const NEAREST := 160.0
## The two ends of a train keep the full model this much further out: a locomotive's face is what a
## driver looks at, and at the range of a coach its windscreen was seen to change.
const ENDS := 1.6
const FURTHEST := 900.0
## Back to the full model a little nearer than it left it, so nothing flickers on the line.
const BACK := .95
## Vehicles that may change in one frame of play, over all trains (about .06 ms each). One that
## is suddenly much nearer (the view jumped) changes at once.
const CHANGES_PER_FRAME := 2
const AT_ONCE := .8

static var _made := {}
static var _lock := Mutex.new()
static var _frame := -1
static var _changes := 0
static var _range := NEAREST
## Only an A/B measurement turns this off.
static var enabled := OS.get_environment("TRAIN_GAME_NO_FAR_TRAINS") != "1"

## `look`: another paint of the same model (the orange Vande Bharat): its own colours on the same skin.
static func paths(model: String, look := "") -> Array:
	if not ResourceLoader.exists(ROOT + model + ".res"): return []
	return [ROOT + model + ".res", _colours(model, look), ROOT + model + "_finish.png"]

static func _colours(model: String, look: String) -> String:
	var own := ROOT + model + "_" + look + "_colour.png"
	return own if not look.is_empty() and ResourceLoader.exists(own) else ROOT + model + "_colour.png"

## {mesh, material} of a model, one for all its vehicles; {} when it has no far form.
static func form(model: String, look := "") -> Dictionary:
	var name := model if look.is_empty() else model + "+" + look
	_lock.lock()
	var found = _made.get(name)
	if found == null:
		found = {}
		if not paths(model).is_empty():
			var material := ShaderMaterial.new()
			material.shader = SHADER
			material.set_shader_parameter("colour", load(_colours(model, look)))
			material.set_shader_parameter("finish", load(ROOT + model + "_finish.png"))
			found = {mesh = load(ROOT + model + ".res"), material = material}
		_made[name] = found
	_lock.unlock()
	return found

## The meshes put away while the far form is shown: all but the arms of a pantograph and what
## game/train_visibility.gd puts away itself (insides, shadows).
static func replaced(mesh: MeshInstance3D) -> bool:
	var label := str(preload("res://game/wap7_detail.gd").finished_as(str(mesh.name))).to_upper()
	if label.begins_with("SHADOW_") or "INTERIOR" in label: return false
	return not ("PANTO" in label and ("LOWER" in label or "ELBOW" in label or "HEAD" in label))

## Of those, the ones seen from outside: what the far form is drawn from.
static func outside(mesh: MeshInstance3D) -> bool:
	if not replaced(mesh): return false
	var parent := mesh.get_parent()
	while parent != null:
		if "INTERIOR" in str(parent.name).to_upper(): return false
		parent = parent.get_parent()
	return true

static func coupler(mesh: MeshInstance3D) -> bool:
	var label := str(mesh.name).to_upper()
	return "COUPLING" in label or "SCREW_" in label or "CBC" in label

## Hangs the far form on a car just built; {node, parts, shown, hidden}, or {} without one.
static func dress(car: Node3D, model: Node3D, key: String, parts: Array, look := "") -> Dictionary:
	var made := form(key, look)
	if made.is_empty(): return {}
	var node := MeshInstance3D.new()
	node.name = "FarForm"
	node.mesh = made.mesh
	node.material_override = made.material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # (DistantShadowHull casts it)
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visible = false
	node.transform = model.transform
	car.add_child(node) # (not in the model: others look through that for its glass and its shapes)
	return {node = node, parts = parts, shown = false, hidden = []}

static func show(far: Dictionary, on: bool) -> void:
	if far.is_empty() or far.shown == on: return
	far.shown = on
	if on:
		far.hidden = far.parts.filter(func(part): return part.visible)
		for part: MeshInstance3D in far.hidden: part.visible = false
	else:
		for part: MeshInstance3D in far.hidden: part.visible = true
		far.hidden = []
	far.node.visible = on

## Metres from the camera at which a vehicle takes its far form, for a view `height` pixels high.
static func range_of(height: float, fov: float, detail: float) -> float:
	return clampf(height / (2.0 * tan(deg_to_rad(fov) * .5) * PIXELS_A_METRE) * detail, NEAREST * minf(detail, 1.0), FURTHEST)

## What a vehicle at `distance` should be, given what it is.
static func wanted(own: bool, shown: bool, distance: float, limit: float) -> bool:
	return enabled and not own and distance > (limit * BACK if shown else limit)

static func _now(game) -> float:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame; _changes = 0
		var view: Viewport = game.get_viewport() if game is Node and game.is_inside_tree() else null
		var detail: float = game.graphics_options.values.train_detail if game.get("graphics_options") != null else 1.0
		_range = range_of(view.size.y * view.scaling_3d_scale if view != null else 900.0, game.cam.fov if "fov" in game.cam else 70.0, detail)
	return _range

static func _reach(view, car: int) -> float:
	return ENDS if car == 0 or car == view.formation.size() - 1 else 1.0

## Behind the loading screen, or a coach just built for a train still hidden.
static func settle(game, view, car: int, distance: float) -> void:
	if "far_forms" in view: show(view.far_forms[car], wanted(false, false, distance, _now(game) * _reach(view, car)))

static func apply(game, view, car: int, own: bool, distance: float) -> void:
	var far: Dictionary = view.far_forms[car] if "far_forms" in view else {}
	if far.is_empty(): return
	var limit := _now(game) * _reach(view, car)
	var want := wanted(own, far.shown, distance, limit)
	if want == far.shown: return
	var wv = game.get("wv")
	if not own and wv != null and wv.get("loading") != true and (want or distance > limit * AT_ONCE):
		_changes += 1
		if _changes > CHANGES_PER_FRAME: return
	show(far, want)
