extends RefCounted
## Plain materials made outside the shared scenery materials that still stand in the rain (docs/wet-weather.md
## "Plain things in the rain"): signal posts, lineside boards, lamp posts, bridge paint. Their makers hand them over
## with a porosity (0 paint and metal .. 1 soil); game/weather_wet.gd darkens and glosses them with the wetness.
static var _all: Array = []   # [WeakRef, porosity]
static var _lock := Mutex.new()
static var _wet := 0.0
static var _held := 0.0

## Any thread. Returns the material, so that a maker can wrap it.
static func add(material: StandardMaterial3D, porosity: float) -> StandardMaterial3D:
	_lock.lock()
	_all.append([weakref(material), porosity])
	var wet := _wet; var held := _held
	_lock.unlock()
	if wet > 0.0 or held > 0.0: apply(material, porosity, wet, held)
	return material

## A dictionary's plain materials: porosity by name, `usual` for the others, null for one that is to stay as it is.
static func add_all(materials: Dictionary, usual: float, by_name: Dictionary = {}) -> void:
	for key in materials:
		var porosity = by_name.get(key, usual)
		if porosity != null and materials[key] is StandardMaterial3D: add(materials[key], porosity)

## Darker by the porosity, glossier; the dry values are kept on the material the first time. `wet` is the film on it,
## which goes in a quarter of an hour; `held` what long rain has put into the pores: brick and concrete stay dark for an
## hour or two after the film and its shine have gone, paint and metal do not.
static func apply(mat: StandardMaterial3D, porosity: float, wet: float, held := 0.0) -> void:
	if not mat.has_meta("dry_finish"): mat.set_meta("dry_finish", [mat.albedo_color, mat.roughness])
	var dry: Array = mat.get_meta("dry_finish")
	var c: Color = dry[0]
	var dark := lerpf(1.0, lerpf(.86, .5, porosity), maxf(wet, held * .75 * smoothstep(.4, .6, porosity)))
	mat.albedo_color = Color(c.r * dark, c.g * dark, c.b * dark, c.a)
	mat.roughness = lerpf(float(dry[1]), minf(float(dry[1]), lerpf(.12, .38, porosity)), wet)

## Main thread, when the wetness has moved. Materials nobody holds any more are dropped.
static func update(wet: float, held := 0.0) -> void:
	_lock.lock()
	_wet = wet; _held = held
	var kept := []
	for entry: Array in _all:
		var mat = entry[0].get_ref()
		if mat == null: continue
		kept.append(entry); apply(mat, entry[1], wet, held)
	_all = kept
	_lock.unlock()
