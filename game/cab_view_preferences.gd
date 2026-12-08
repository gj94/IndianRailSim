extends RefCounted
## Where your eye sits in each class of cab (the user, 7 December 2026: "an option in the
## settings to adjust the base vertical and horizontal position of default cab camera ... one
## per train class, all 3 axes"). An offset in metres from the model's own driver's eye, kept
## per model key (wap7, vb_dtc, ir_memu_dmc ...) in user://cab_view.cfg:
##   x to the driver's right, y up, z forward (towards the windscreen).
## game/ported_train_view.gd cab_transform() adds it; game/cab_view_menu.gd changes it.
const FILE := "user://cab_view.cfg"
const LIMIT := .30
const STEP := .02
const AXES := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}
static var _offsets := {}
static var _loaded := ""

static func _load(path: String) -> void:
	if _loaded == path: return
	_loaded = path
	_offsets = {}
	var config := ConfigFile.new()
	if config.load(path) != OK: return
	for model in config.get_sections():
		var v := Vector3(float(config.get_value(model, "x", 0.0)), float(config.get_value(model, "y", 0.0)), float(config.get_value(model, "z", 0.0)))
		if v.is_finite(): _offsets[model] = v.clamp(Vector3.ONE * -LIMIT, Vector3.ONE * LIMIT)

## The offset for a model's cab (zero when none was set).
static func offset(model: String, path: String = FILE) -> Vector3:
	_load(path)
	return _offsets.get(model, Vector3.ZERO)

## Moves a model's eye one step along an axis ("x", "y" or "z"; sign +1 or -1), within the
## limit, and saves. Returns the save's result.
static func nudge(model: String, axis: String, sign: float, path: String = FILE) -> Error:
	if not AXES.has(axis) or model.is_empty(): return ERR_INVALID_PARAMETER
	var v := offset(model, path)
	var moved: Vector3 = v + (AXES[axis] as Vector3) * STEP * signf(sign)
	return put(model, moved, path)

static func reset(model: String, path: String = FILE) -> Error:
	return put(model, Vector3.ZERO, path)

static func put(model: String, value: Vector3, path: String = FILE) -> Error:
	_load(path)
	var v := value.clamp(Vector3.ONE * -LIMIT, Vector3.ONE * LIMIT).snappedf(.001)
	if v == Vector3.ZERO: _offsets.erase(model)
	else: _offsets[model] = v
	var config := ConfigFile.new()
	for key: String in _offsets:
		var o: Vector3 = _offsets[key]
		config.set_value(key, "x", o.x); config.set_value(key, "y", o.y); config.set_value(key, "z", o.z)
	return config.save(path)

## "4 cm up, 2 cm left, 6 cm forward", or "the model's own seat".
static func words(v: Vector3) -> String:
	var parts := PackedStringArray()
	if absf(v.y) > .0005: parts.append("%d cm %s" % [roundi(absf(v.y) * 100.0), "up" if v.y > 0.0 else "down"])
	if absf(v.x) > .0005: parts.append("%d cm %s" % [roundi(absf(v.x) * 100.0), "right" if v.x > 0.0 else "left"])
	if absf(v.z) > .0005: parts.append("%d cm %s" % [roundi(absf(v.z) * 100.0), "forward" if v.z > 0.0 else "back"])
	return ", ".join(parts) if not parts.is_empty() else "the model's own seat"
