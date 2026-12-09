extends RefCounted
## Where rain runs off station roofs (docs/wet-weather.md): the eaves of platform sheds and
## station buildings, footbridge decks, a tea stall's sheet, downpipe outlets. The station
## builders add their edges while they build (on worker threads, so behind a mutex), in
## absolute route metres; game/weather_drips.gd draws drips from those near the camera.
## Presentation only. The same edge added again (a station built a second time) is kept once.
## Kinds of edge, as weather_drips.gd draws them:
const EAVE := 0      # a sheet roof's eave: a drip at every corrugation, streams in a downpour
const TILES := 1     # a Mangalore-tile eave: heavier drips from the tile channels
const SPOUT := 2     # a downpipe outlet or a hip corner: one pouring stream
const EDGE := 3      # a deck or beam edge: sparse drips
const CANTRAIL := 4  # a coach's rain gutter edge (weather_drips.gd, not stored here)
const GUTTER := 5    # a guttered eave (the big stations' arched sheds): drips; brims over in a downpour
const SHOE := 6      # a downpipe's shoe just over the floor: one rope of water gushing out
static var _mutex := Mutex.new()
## owner -> {centre: Vector3, radius: float, edges: {key: [a, b, out, fall, kind, catchment]}}
static var _owners := {}
static var revision := 0

## One edge from `a` to `b` (absolute metres; equal for a spout), water falling `fall`
## metres to the ground, thrown off towards `out` (horizontal). `catchment`: the roof that
## drains to it, square metres a metre of edge (a spout or shoe: square metres in all; 0 for
## the kind's usual: weather_drips.gd CATCHMENT).
static func add(owner: String, a: Vector3, b: Vector3, out: Vector3, fall: float, kind: int, catchment: float = 0.0) -> void:
	if fall < .3 or not is_finite(a.x + b.x): return
	out.y = 0.0
	out = out.normalized() if out.length() > .001 else Vector3.ZERO
	var key := Vector3i(roundi((a.x + b.x) * 10.0), roundi((a.y + b.y) * 10.0), roundi((a.z + b.z) * 10.0))
	_mutex.lock()
	var entry: Dictionary = _owners.get(owner, {})
	if entry.is_empty():
		entry = {centre = a, radius = 0.0, edges = {}}
		_owners[owner] = entry
	if not entry.edges.has(key):
		entry.edges[key] = [a, b, out, fall, kind, catchment]
		var c: Vector3 = entry.centre
		entry.radius = maxf(entry.radius, maxf(c.distance_to(a), c.distance_to(b)))
		revision += 1
	_mutex.unlock()

## The edges within `reach` metres of `eye` (absolute), as [a, b, out, fall, kind, catchment].
static func near(eye: Vector3, reach: float) -> Array:
	var found := []
	_mutex.lock()
	for owner: String in _owners:
		var entry: Dictionary = _owners[owner]
		if Vector2(entry.centre.x - eye.x, entry.centre.z - eye.z).length() > reach + entry.radius: continue
		for edge: Array in entry.edges.values():
			var a: Vector3 = edge[0]; var b: Vector3 = edge[1]
			if _distance_xz(eye, a, b) <= reach: found.append(edge)
	_mutex.unlock()
	return found

static func count(owner: String = "") -> int:
	_mutex.lock()
	var n := 0
	for key: String in _owners:
		if owner.is_empty() or key == owner or key.begins_with(owner + ":"): n += _owners[key].edges.size()
	_mutex.unlock()
	return n

static func clear() -> void:
	_mutex.lock(); _owners.clear(); revision += 1; _mutex.unlock()

static func _distance_xz(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), .0001), 0.0, 1.0)
	return (ap - ab * t).length()
