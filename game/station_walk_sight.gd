extends RefCounted
## What of a signal the driver sees past a station's footbridge or foot crossing (docs/walking.md,
## docs/signal-siting.md). For tools/check_station_walk_sight.gd and tests/test_station_walk.gd;
## the game itself does not run it.
## The driver's eye every two metres from 600 m to 20 m before the signal, on every track that
## leads to it, and the lens looked at by its lowest and highest place; hidden where a stair, post
## or deck is in between. The bridge is taken from its own drawing (station_walk_recorder.gd):
## stairs, rails, deck, roof.
const Post := preload("res://game/signal_post_place.gd")
const EYE := 3.0             # over the track datum
const LENS := [4.9, 6.1]
const NEAR := 300.0          # the last stretch, where it counts most
var world
var places: Dictionary
var walls: Array = []        # [Vector2 from, Vector2 to, low, high], in the frame of `origin`
var box := Rect2()
var looks := 0
var _ends := {}              # node -> [[edge, true where it ends there]]

func _init(w) -> void:
	world = w
	places = Post.placements(w.graph, Post.index(w.graph), w.signals)
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		_ends.get_or_add(e.a, []).append([id, false])
		_ends.get_or_add(e.b, []).append([id, true])

## The bridge as it is drawn becomes what stands in the way.
func bridge(station: Dictionary, origin: Vector3) -> void:
	var drawn := preload("res://game/station_walk_recorder.gd").new(); var root := Node3D.new()
	preload("res://game/station_platform_civil.gd").bridge(drawn, world, station, origin, root)
	preload("res://game/station_furniture.gd").footbridge_roof(drawn, world, station, origin)
	root.free()
	walls = drawn.walls

func wall(a: Vector3, b: Vector3, low: float, high: float) -> void:
	walls.append([Vector2(a.x, a.z), Vector2(b.x, b.z), low, high])

## Of every signal within 720 m of `middle` that is hidden somewhere: {run: the longest stretch,
## at: where that ends, clear: nearer than this it is seen all the way, near: the longest
## stretch within the last 300 m}; metres. `count` gets the number of signals looked at.
func hidden(origin: Vector3, middle: Vector3, count: Array = []) -> Dictionary:
	var out := {}; var signals := 0
	if walls.is_empty(): return out
	box = Rect2(walls[0][0], Vector2.ZERO)
	for x: Array in walls: box = box.expand(x[0]).expand(x[1])
	for sid: String in world.signals:
		var sig: Dictionary = world.signals[sid]
		if "_DEPOT_" in str(sig.edge) or not places.has(sid): continue
		var foot: Vector3 = world.graph.position(sig.edge, sig.s) - origin
		if Vector2(foot.x - middle.x, foot.z - middle.z).length() > 720.0: continue
		var head: Vector3 = Post.head_at(world.graph, sig, places[sid]) - origin
		var lift: float = places[sid].get("lift", 0.0)
		signals += 1
		var run := 0.0; var last := 0.0; var seen := {run = 0.0, at = 0.0, clear = 0.0, near = 0.0}
		for eye: Array in _approach(sig):
			looks += 1
			var e: Vector3 = eye[0] - origin + Vector3.UP * EYE
			if eye[1] > last + 3.0 or eye[1] < last: run = 0.0   # another track begins
			last = eye[1]
			if not LENS.all(func(up): return _behind(e, Vector3(head.x, foot.y + up + lift, head.z))):
				run = 0.0
				continue
			run += 2.0
			seen.clear = eye[1] if seen.clear == 0.0 else minf(seen.clear, eye[1])
			if run > seen.run: seen.run = run; seen.at = eye[1]
			if eye[1] <= NEAR: seen.near = maxf(seen.near, run)
		if seen.run > 0.0: out[sid] = seen
	count.append(signals)
	return out

func _behind(eye: Vector3, lens: Vector3) -> bool:
	var a := Vector2(eye.x, eye.z); var b := Vector2(lens.x, lens.z)
	if not Rect2(a.min(b), (b - a).abs()).grow(.1).intersects(box): return false
	for wall: Array in walls:
		var hit = Geometry2D.segment_intersects_segment(a, b, wall[0], wall[1])
		if hit == null: continue
		var y := lerpf(eye.y, lens.y, a.distance_to(hit) / maxf(.01, a.distance_to(b)))
		if y > float(wall[2]) and y < float(wall[3]): return true
	return false

## Places before a signal on the tracks that lead to it: [[position, metres before it]], one
## track after another.
func _approach(sig: Dictionary) -> Array:
	var graph = world.graph
	var out := []
	var todo := [[sig.edge, float(sig.s), float(sig.get("dir", 1)), 0.0]]
	var seen := {}
	while not todo.is_empty() and seen.size() < 24:
		var item: Array = todo.pop_back()
		var edge: String = item[0]; var dir: float = item[2]; var before: float = item[3]
		if seen.has(edge): continue
		seen[edge] = true
		var s: float = item[1]
		var length: float = graph.edges[edge].length
		while s >= 0.0 and s <= length and before < 600.0:
			if before > 20.0: out.append([graph.position(edge, s), before])
			s -= dir * 2.0; before += 2.0
		if before >= 600.0: continue
		var node: String = graph.edges[edge].a if dir > 0 else graph.edges[edge].b
		var f: Vector3 = graph.tangent(edge, 0.0 if dir > 0 else length, int(dir))
		for end: Array in _ends.get(node, []):
			var other: String = end[0]
			if other == edge or seen.has(other): continue
			var length_there: float = graph.edges[other].length
			if end[1] and graph.tangent(other, length_there, 1).dot(f) > .8: todo.append([other, length_there, 1.0, before])
			elif not end[1] and graph.tangent(other, 0.0, -1).dot(f) > .8: todo.append([other, 0.0, -1.0, before])
	return out
