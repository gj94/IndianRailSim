extends RefCounted
## Bridge piers standing in water (9 Dec 2026, docs/wet-weather.md "Rivers, backwaters and the
## sea"): the bridge builders hand each pier over as they build it (on worker threads, so behind
## a mutex), absolute plan metres; game/weather_water.gd gives the water shader the ones nearest
## the camera, which draws the cushion of water piled against each upstream face, the foam and
## the eddies shed behind it when the river runs.
static var _mutex := Mutex.new()
static var _piers := {}      # Vector2i (decimetres) -> PackedFloat32Array [x, z, half across, half along, axis x, axis z]
static var revision := 0

## A pier at absolute plan `centre`, its long side along `axis` (unit, plan), `across` x `along` m.
static func add(centre: Vector2, axis: Vector2, across: float, along: float) -> void:
	var key := Vector2i(roundi(centre.x * 10.0), roundi(centre.y * 10.0))
	_mutex.lock()
	if not _piers.has(key):
		_piers[key] = PackedFloat32Array([centre.x, centre.y, across * .5, along * .5, axis.x, axis.y])
		revision += 1
	_mutex.unlock()

## The `count` piers nearest `at` (absolute plan) within `reach` metres, nearest first.
static func nearest(at: Vector2, count: int, reach: float) -> Array:
	var found := []
	_mutex.lock()
	for item: PackedFloat32Array in _piers.values():
		var d := Vector2(item[0], item[1]).distance_squared_to(at)
		if d < reach * reach: found.append([d, item])
	_mutex.unlock()
	found.sort_custom(func(a, b): return a[0] < b[0])
	var result := []
	for i in mini(count, found.size()): result.append(found[i][1])
	return result

static func clear() -> void:
	_mutex.lock(); _piers.clear(); revision += 1; _mutex.unlock()
