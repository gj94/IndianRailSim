extends RefCounted
## What stands beside a wet floor near the camera, for the floor to mirror (docs/wet-weather.md "What a wet floor
## mirrors"): people as upright posts, road vehicles and the cars of trains as walls. The nearest MAX of each go into rows 5-8 of the
## `weather_lights` texture (game/weather_reflections.gd set_row); weather_wet.gdshaderinc `wet_standing()` reads
## them. The floor only takes the sky's light out where they stand in the way: a dull, broken image, no colours.
## Nothing in dry weather: the rows are emptied once and left.
const Reflections := preload("res://game/weather_reflections.gd")
const Moves := preload("res://game/platform_crowd_moves.gd")
const Traffic := preload("res://game/road_traffic_sim.gd")
const Vehicles := preload("res://game/road_vehicles.gd")
const Umbrellas := preload("res://game/weather_umbrellas.gd")
const MAX := 10     # of each: every one costs every wet pixel (ten: about .2 ms at 4K on a platform)
const PEOPLE_REACH := 38.0
const CAR_REACH := 60.0
const VEHICLES := 3
const LOOK_EVERY := .4
var wv
var game
var people: Array = []      # [Moves.Person, its station's Moves], nearest first
var cars: Array = []        # [Node3D, half its length], nearest first
var timing := 0.0
static var pinned := false   # a tool has put its own things into the rows (tools/land_look.gd --stand)
var _wait := 0.0
var _shown := false
var _last: Array = []

func update(delta: float, wet: float, camera: Camera3D) -> void:
	if pinned: return
	if wet <= .02 or camera == null or wv == null:
		if _shown:
			for row in [5, 6, 7, 8]: Reflections.set_row(row, PackedColorArray())
			_shown = false; _last = []; people = []; cars = []
		return
	var began := Time.get_ticks_usec()
	var eye := camera.global_position
	# (A mirrored ray runs on away from the eye: what stands behind it is in no floor in view.)
	var look := -camera.global_basis.z
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		_find(eye, look)
	var posts := PackedColorArray(); var tops := PackedColorArray()
	for entry: Array in people:
		var at: Vector3 = (entry[1].frame as Transform3D) * (entry[0].at as Vector3)
		posts.append(Color(at.x, at.y, at.z, .24)); tops.append(Color(at.y + (1.25 if entry[0].seated else 1.62), .20, 0, 0))
	for walker: Array in Umbrellas.walkers:
		if posts.size() >= MAX: break
		var at: Vector3 = (walker[0] as Transform3D).origin
		if at.distance_squared_to(eye) < PEOPLE_REACH * PEOPLE_REACH: posts.append(Color(at.x, at.y, at.z, .24)); tops.append(Color(at.y + 1.62, .20, 0, 0))
	var ends := PackedColorArray(); var heights := PackedColorArray()
	var near := []
	for v: Array in Reflections.vehicles:
		var frame := Transform3D(v[1] as Basis, (v[0] as Vector3) + Reflections.vehicles_from)
		frame.origin -= frame.basis.z * float(v[3]) * Reflections.vehicles_age
		if (frame.origin - eye).dot(look) > -4.0: near.append([frame.origin.distance_squared_to(eye), frame, int(v[2])])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for entry: Array in near.slice(0, VEHICLES):
		var kind: int = entry[2]
		for wall: Array in box(entry[1], float(Vehicles.KINDS[Vehicles.ORDER[kind]].length) * .5, Traffic.HALF_WIDTH[kind], .18, Traffic.HEIGHT[kind], .16, eye, true):
			if ends.size() < MAX: ends.append(wall[0]); heights.append(wall[1])
	for entry: Array in cars:
		if ends.size() >= MAX: break
		if not is_instance_valid(entry[0]) or not (entry[0] as Node3D).is_visible_in_tree(): continue
		for wall: Array in walls((entry[0] as Node3D).global_transform, entry[1], eye):
			if ends.size() < MAX: ends.append(wall[0]); heights.append(wall[1])
	var now := [posts, tops, ends, heights]
	if now != _last:
		_last = now; _shown = true
		for i in 4: Reflections.set_row(5 + i, now[i])
	timing = maxf(timing, (Time.get_ticks_usec() - began) * .001)

## The side of a car that faces the camera (both, from inside it): [ends (x, z, x, z), (foot, top, share of the sky's
## light it sends back, 1)]. The rail's top is .5 in a car's frame, its floor-side skirt about .5 over that.
static func walls(frame: Transform3D, half: float, eye: Vector3) -> Array:
	return box(frame, half, 1.6, 1.0, 4.1, .26, eye, false)

## The faces of a box that face the camera (both sides of a pair with the camera between them): half its length along the
## frame's z, half its width, foot and top over the frame's origin, the share of the sky's light it sends back.
static func box(frame: Transform3D, half: float, width: float, foot: float, top: float, shade: float, eye: Vector3, with_ends: bool) -> Array:
	var along := Vector3(frame.basis.z.x, 0, frame.basis.z.z).normalized()
	var across := along.cross(Vector3.UP)
	var beside := (eye - frame.origin).dot(across)
	var out := []
	for side: float in ([signf(beside)] if absf(beside) > width else [-1.0, 1.0]):
		var mid := frame.origin + across * side * width
		var a := mid - along * half; var b := mid + along * half
		out.append([Color(a.x, a.z, b.x, b.z), Color(frame.origin.y + foot, frame.origin.y + top, shade, 1.0)])
	if with_ends:
		var before := (eye - frame.origin).dot(along)
		for side: float in ([signf(before)] if absf(before) > half else [-1.0, 1.0]):
			var mid := frame.origin + along * side * half
			var a := mid - across * width; var b := mid + across * width
			out.append([Color(a.x, a.z, b.x, b.z), Color(frame.origin.y + foot, frame.origin.y + top, shade, 1.0)])
	return out

func _find(eye: Vector3, look: Vector3) -> void:
	# (Places and distances only, sorted by the engine: a crowd of hundreds is looked through in one go.)
	var order := PackedVector2Array(); var found: Array = []
	var abs_eye: Vector3 = eye + wv.coordinate_origin
	for st in (wv.world.stations if wv.get("world") != null else []):
		if absf(st.origin.x - abs_eye.x) > 700.0 or absf(st.origin.z - abs_eye.z) > 700.0: continue
		var here = Moves.stations.get(String(st.code))
		if here == null: continue
		var frame: Transform3D = here.frame
		var local: Vector3 = frame.affine_inverse() * eye
		var ahead: Vector3 = frame.basis.inverse() * look
		for p: Moves.Person in here.people:
			var off: Vector3 = p.at - local
			if absf(off.x) > PEOPLE_REACH or absf(off.z) > PEOPLE_REACH or off.dot(ahead) <= 0.0: continue
			order.append(Vector2(off.length_squared(), found.size())); found.append([p, here])
	order.sort()
	people = []
	for i in mini(order.size(), MAX): people.append(found[int(order[i].y)])
	var near := []
	var views = game.get("train_views") if game != null else null
	if views is Dictionary:
		for id in views:
			var view = views[id]
			if view == null or not ("cars" in view) or view.cars.is_empty(): continue
			var list: Array = view.cars
			var middle = list[list.size() / 2]
			if not (middle is Node3D) or not (middle as Node3D).is_inside_tree(): continue
			if (middle as Node3D).global_position.distance_to(eye) > CAR_REACH + list.size() * 13.0: continue
			for i in list.size():
				var car = list[i]
				if not (car is Node3D) or not (car as Node3D).is_inside_tree(): continue
				var d: float = (car as Node3D).global_position.distance_to(eye)
				if d > CAR_REACH or ((car as Node3D).global_position - eye).dot(look) < -12.0: continue
				var other = list[i + 1] if i + 1 < list.size() else (list[i - 1] if i > 0 else null)
				var pitch := 23.5
				if other is Node3D and (other as Node3D).is_inside_tree(): pitch = clampf((other as Node3D).global_position.distance_to((car as Node3D).global_position), 12.0, 27.0)
				near.append([d, car, pitch * .5])
	near.sort_custom(func(a, b): return a[0] < b[0])
	cars = []
	for entry: Array in near.slice(0, MAX): cars.append([entry[1], entry[2]])
