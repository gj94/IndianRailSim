extends RefCounted
## Culverts under the line (9 Dec 2026, docs/wet-weather.md "Rivers, backwaters and the sea"):
## game/trackside_details.gd hands over both mouths of every culvert it builds (on worker threads,
## so behind a mutex), absolute plan metres; game/weather_water.gd publishes the nearest to every
## shader as the global `weather_culverts` (game/shaders/weather_culverts.gdshaderinc), so a side
## drain can end at one with a fall into its outfall stream.
## Each mouth: where it opens (absolute x, ground height, z), the way water leaves it (unit plan
## vector, away from the line on the outlet side, towards the culvert on the inlet side), the drop
## from the rail top to the ground at the mouth, and whether it is the outlet (the lower mouth).
static var _mutex := Mutex.new()
static var _mouths := {}   # Vector2i (decimetres) -> PackedFloat32Array [x, y, z, dir x, dir z, drop, outlet]
static var revision := 0

## The two mouths of one culvert: [[at: Vector3, outward: Vector3, ground: float], ...]
static func add_pair(mouths: Array, rail_y: float) -> void:
	var low := 0 if float(mouths[0][2]) <= float(mouths[1][2]) else 1
	_mutex.lock()
	for i in 2:
		var at: Vector3 = mouths[i][0]; var out: Vector3 = mouths[i][1]
		var key := Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))
		if _mouths.has(key): continue
		var outlet := i == low
		var d := Vector2(out.x, out.z).normalized() * (1.0 if outlet else -1.0)
		_mouths[key] = PackedFloat32Array([at.x, float(mouths[i][2]), at.z, d.x, d.y, rail_y - float(mouths[i][2]), 1.0 if outlet else 0.0])
		revision += 1
	_mutex.unlock()

## The `count` mouths nearest `at` (absolute plan) within `reach` metres, nearest first.
static func nearest(at: Vector2, count: int, reach: float) -> Array:
	var found := []
	_mutex.lock()
	for item: PackedFloat32Array in _mouths.values():
		var d := Vector2(item[0], item[2]).distance_squared_to(at)
		if d < reach * reach: found.append([d, item])
	_mutex.unlock()
	found.sort_custom(func(a, b): return a[0] < b[0])
	var result := []
	for i in mini(count, found.size()): result.append(found[i][1])
	return result

static func clear() -> void:
	_mutex.lock(); _mouths.clear(); revision += 1; _mutex.unlock()
