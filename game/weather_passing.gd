extends RefCounted
## The trains going past the camera in the wet: one shared field (docs/wet-weather.md "A train
## goes past in the rain"). Presentation only.
##
## game/weather_spray.gd steps it once a frame; the plume, the platform floors' puddles, the
## eave curtains, drips and umbrellas read it, so one passing train moves all of them together:
##   const Passing := preload("res://game/weather_passing.gd")
##   Passing.trains            at most MAX_TRAINS dictionaries, nearest first; empty in the dry and
##                             with nothing moving within RANGE metres (nothing is worked out then)
##   Passing.air_at(point)     m/s, scene coordinates: the air the trains drag there
## and in shaders game/shaders/weather_passing.gdshaderinc (its header lists the functions).
##
## A train here: {id, view, nose, tail (Vector3, scene, rail top), dir (unit, level, the way it
## runs), speed (m/s), accel (m/s2, braking < 0), at (the point of its track nearest the eye),
## along (its way there), bend (1/m, + to the right), nose_s, tail_s (metres along its way from
## `at`: nose_s < 0 while it is still coming, tail_s > 0 once it has gone), strength 0..1.3 (the
## spray it makes: speed squared x water)}. The shaders' form is a mat4 each: columns
## (at.x, rail y, at.z, strength), (along.x, along.z, bend, speed), (nose_s, tail_s, accel, 0), 0.
##
## The wash map: what passing trains have thrown onto the ground beside them, a metre a texel over
## 128 m round the camera on a fixed lattice of the map (r how wet, g when), so a band thrown onto a
## platform stays after the train and dries (passing_wash() in the shader works out how much is left).
const WeatherState := preload("res://game/weather_state.gd")
const MAX_TRAINS := 3
const RANGE := 260.0        # metres from the eye to the nearest part of a train
const GONE := 420.0         # a train whose tail is farther past than this is dropped
const FULL_SPEED := 30.0    # m/s at which the spray is whole (108 km/h)
const WASH := 128           # texels and metres
static var trains: Array = []
## Seconds of drawn time since the start; every moment in the shaders is on this clock.
static var clock := 0.0
## The water a wheel can lift now, 0..1 (rain, the film on the rail, water standing in the bed).
static var water := 0.0
## Development and A/B pictures: true = nothing is worked out and nothing reacts.
static var off := OS.get_environment("TRAIN_GAME_NO_PASSING") == "1"
static var _live := false
static var _seen := {}      # view id -> {head, speed, accel, dir, at_clock}
static var _wash_image: Image
static var _wash_texture: ImageTexture
static var _wash_dirty := false
static var _wash_sent := 0.0
static var _wash_live := false
static var _wash_centre := Vector2i(1 << 30, 0)
static var _last_wash := -1e9

## The water there is to lift: the rain falling now first of all, then what stands in the bed.
static func water_now(rain: float, wet: float, puddles: float) -> float:
	return clampf(smoothstep(.12, .85, rain) * .85 + puddles * .3, 0.0, 1.0) * smoothstep(.1, .5, wet)

static func strength_at(speed: float, lift: float) -> float:
	var v := speed / FULL_SPEED
	return minf(v * v, 1.3) * smoothstep(3.0, 9.0, speed) * lift

## Once a frame. `views`: the drawn trains (id -> view with `cars`); `eye` and `origin` as the
## renderer has them (scene coordinates, the floating origin).
static func step(delta: float, views, eye: Vector3, origin: Vector3, lift: float) -> void:
	clock += delta
	water = lift
	trains = []
	if off or lift <= .01 or not (views is Dictionary):
		_quiet()
		return
	var found := []
	for id in views:
		var view = views[id]
		if view == null or not ("cars" in view) or view.cars.is_empty(): continue
		var state := _follow(id, view, delta, origin)
		if state.is_empty() or state.speed < 2.5: continue
		var near := _nearest(view.cars, state, eye)
		if near.is_empty() or near.distance > RANGE: continue
		if near.tail_s > GONE: continue
		near.id = id; near.view = view
		near.dir = state.dir; near.speed = state.speed; near.accel = state.accel
		near.strength = strength_at(state.speed, lift)
		found.append(near)
	if found.size() > 1: found.sort_custom(func(a, b): return a.distance < b.distance)
	if found.size() > MAX_TRAINS: found.resize(MAX_TRAINS)
	trains = found
	_send()

static func _quiet() -> void:
	if _live or _wash_live:
		_live = false
		_wash_live = _wash_live and not off and clock - _last_wash < 900.0
		RenderingServer.global_shader_parameter_set(&"passing_state", Vector4(0, clock, 1.0 if _wash_live else 0.0, water))

## A drawn train's speed and way from the movement of its first vehicle (a jump of the floating
## origin is not movement: places are compared on the map).
static func _follow(id, view, delta: float, origin: Vector3) -> Dictionary:
	var first = view.cars[0]; var last = view.cars[-1]
	if not is_instance_valid(first) or not is_instance_valid(last) or not (first as Node3D).is_inside_tree(): return {}
	var p: Vector3 = (first as Node3D).global_position + origin
	var s: Dictionary = _seen.get(id, {})
	if s.is_empty() or s.view != view or clock - s.when > 1.0:
		if _seen.size() > 64: _seen.clear()
		var q: Vector3 = (last as Node3D).global_position + origin
		var d := p - q; d.y = 0.0
		s = {view = view, head = p, speed = 0.0, accel = 0.0, dir = d.normalized() if d.length() > .1 else Vector3.FORWARD, when = clock, fresh = true}
		var its_train = view.get("train")
		if its_train != null and its_train.get("speed") != null: s.speed = absf(float(its_train.speed))
		_seen[id] = s
		return s
	var way: Vector3 = p - s.head; way.y = 0.0
	s.head = p; s.when = clock
	if delta > .0005:
		var v := way.length() / delta
		# Its own speed where it has one: measured by the movement, a hitch looked like braking.
		var its_train = view.get("train")
		if its_train != null and its_train.get("speed") != null: v = absf(float(its_train.speed))
		if v < 120.0:
			var before: float = s.speed
			s.speed = lerpf(before, v, 1.0 - exp(-delta / .15))
			s.accel = lerpf(s.accel, clampf((s.speed - before) / delta, -3.0, 3.0), 1.0 - exp(-delta / .6))
			if way.length() > .02: s.dir = way.normalized()
	s.fresh = false
	return s

## Where the train is to the eye: the point of its track nearest the eye, its way and bend there,
## and the metres from it to nose and tail. The vehicles give the line; beyond either end it runs
## on from the end vehicle with the same bend.
static func _nearest(cars: Array, state: Dictionary, eye: Vector3) -> Dictionary:
	var n := cars.size()
	var a: Vector3 = (cars[0] as Node3D).global_position
	var b: Vector3 = (cars[n - 1] as Node3D).global_position
	var pitch := 23.0
	if n > 1: pitch = clampf(a.distance_to((cars[1] as Node3D).global_position), 10.0, 28.0)
	# The far ones by their middle, without a look at every vehicle.
	var reach := pitch * n
	if a.distance_to(eye) > RANGE + reach and b.distance_to(eye) > RANGE + reach: return {}
	var leading: bool = n == 1 or (a - b).dot(state.dir) >= 0.0
	var best := INF; var at_car := 0
	for i in n:
		var d := (cars[i] as Node3D).global_position.distance_squared_to(eye)
		if d < best: best = d; at_car = i
	var car := cars[at_car] as Node3D
	var way: Vector3 = -car.global_basis.z; way.y = 0.0; way = way.normalized()
	if way.dot(state.dir) < 0.0 and absf(way.dot(state.dir)) > .2: way = -way
	elif n > 1:
		var other := (cars[at_car + 1] if at_car + 1 < n else cars[at_car - 1]) as Node3D
		var along := car.global_position - other.global_position
		if (at_car + 1 < n) != leading: along = -along
		if along.dot(way) < 0.0: way = -way
	var bend := 0.0
	if n > 2:
		var i := clampi(at_car, 1, n - 2)
		var p0 := (cars[i - 1] as Node3D).global_position; var p1 := (cars[i] as Node3D).global_position; var p2 := (cars[i + 1] as Node3D).global_position
		var d1 := p1 - p0; var d2 := p2 - p1
		if not leading: d1 = -d1; d2 = -d2
		else: var t := -d2; d2 = -d1; d1 = t
		# Now d1 then d2 along the way it runs; a positive turn is to the right.
		var turn := atan2(d1.x * d2.z - d1.z * d2.x, d1.x * d2.x + d1.z * d2.z)
		bend = turn / maxf((d1.length() + d2.length()) * .5, 5.0)
		if absf(bend) < .0002: bend = 0.0
	var from := eye - car.global_position; from.y = 0.0
	var s := from.dot(way)
	# Only as far as the vehicle's own ends while there are more vehicles that way.
	var right := Vector3(-way.z, 0, way.x)
	var at := car.global_position + way * s + right * (bend * s * s * .5)
	var there := (way + right * bend * s).normalized()
	var ahead := float(at_car if leading else n - 1 - at_car) * pitch + pitch * .5
	var behind := float(n - 1 - at_car if leading else at_car) * pitch + pitch * .5
	var nose_s := ahead - s; var tail_s := -behind - s
	var nose_car := (cars[0 if leading else n - 1] as Node3D); var tail_car := (cars[n - 1 if leading else 0] as Node3D)
	var away := eye - at; away.y = 0.0
	var distance := sqrt(away.length_squared() + pow(maxf(maxf(-nose_s, tail_s), 0.0), 2.0))
	return {at = at, along = there, bend = bend, nose_s = nose_s, tail_s = tail_s, distance = distance, pitch = pitch, leading = leading,
		nose = nose_car.global_position + state.dir * pitch * .5, tail = tail_car.global_position - state.dir * pitch * .5}

static func _send() -> void:
	if trains.is_empty(): _quiet(); return
	_live = true
	for i in trains.size():
		var t: Dictionary = trains[i]
		RenderingServer.global_shader_parameter_set([&"passing_0", &"passing_1", &"passing_2"][i], Projection(
			Vector4(t.at.x, t.at.y, t.at.z, t.strength), Vector4(t.along.x, t.along.z, t.bend, t.speed),
			Vector4(t.nose_s, t.tail_s, t.accel, 0.0), Vector4.ZERO))
	RenderingServer.global_shader_parameter_set(&"passing_state", Vector4(trains.size(), clock, 1.0 if _wash_live else 0.0, water))

## The air the trains drag at a point, m/s: as passing_air() in the shader.
static func air_at(p: Vector3) -> Vector3:
	var total := Vector3.ZERO
	for t: Dictionary in trains:
		var d: Vector3 = p - t.at; d.y = 0.0
		var s: float = d.dot(t.along)
		var right := Vector3(-t.along.z, 0, t.along.x)
		var lateral: float = d.dot(right) - t.bend * s * s * .5
		total += air_beside(s, lateral, p.y - t.at.y, t.nose_s, t.tail_s, t.speed, t.along, right)
	return total

## One train's air: x along it, pushed off the nose, dragged beside it (a layer that thickens
## towards the tail), swirling and closing in behind. Pure (tests/test_weather_passing.gd).
static func air_beside(s: float, lateral: float, up: float, nose_s: float, tail_s: float, speed: float, along: Vector3, right: Vector3) -> Vector3:
	var out := maxf(absf(lateral) - 1.65, 0.0)
	var side := signf(lateral)
	var low := 1.0 - smoothstep(4.0, 8.0, up)
	var drag := 0.0; var push := 0.0
	var ahead := s - nose_s
	push += exp(-ahead * ahead / 40.0) * exp(-out / 2.6) * .30
	if ahead < 0.0 and s > tail_s:
		var layer := .5 + minf(-ahead * .009, 1.7)
		drag = .42 * exp(-out / layer) * smoothstep(0.0, 6.0, -ahead)
	elif s <= tail_s:
		var gone := tail_s - s
		drag = .55 * exp(-gone / maxf(speed * 1.6, 8.0)) * exp(-out / 2.4)
		push -= .16 * exp(-pow((gone - 6.0) / 7.0, 2.0)) * exp(-out / 2.0)
	return (along * drag + right * side * push) * speed * low

## The wash thrown onto the ground beside the track at `at` (map coordinates: scene + origin) as a
## nose or a tail goes by: wet out to `reach` metres from the coping, `amount` 0..1 at its edge.
static func throw_wash(at: Vector3, right: Vector3, side: float, reach: float, amount: float, eye_map: Vector3) -> void:
	if amount < .03: return
	if _wash_image == null: prepare()
	_wash_recentre(Vector2i(floori(eye_map.x), floori(eye_map.z)))
	var out := 1.7
	while out < 2.0 + reach:
		var p := at + right * side * out
		var cell := Vector2i(floori(p.x), floori(p.z))
		if absi(cell.x - _wash_centre.x) < WASH / 2 - 2 and absi(cell.y - _wash_centre.y) < WASH / 2 - 2:
			var u := Vector2i(posmod(cell.x, WASH), posmod(cell.y, WASH))
			var old := _wash_image.get_pixelv(u)
			var left := old.r * wash_left(clock - old.g)
			var wet := amount * (1.0 - smoothstep(reach * .35, reach, out - 2.0))
			var now := minf(maxf(left, wet) + minf(left, wet) * .5, 1.0)
			if now > left + .02: _wash_image.set_pixelv(u, Color(now, clock, 0, 1))
		out += .6
	_wash_dirty = true; _wash_live = true; _last_wash = clock

## How much of a wash is left after `age` seconds: a sheet that runs off within half a minute, the
## soaked band it leaves another quarter of an hour (longer than that is the ground map's business).
static func wash_left(age: float) -> float:
	return clampf(.35 * exp(-age / 14.0) + .65 * exp(-age / 420.0), 0.0, 1.0) if age >= 0.0 else 0.0

static func _wash_recentre(eye: Vector2i) -> void:
	if (eye - _wash_centre).length_squared() < 256: return
	var before := _wash_centre
	_wash_centre = eye
	if absi(eye.x - before.x) >= WASH or absi(eye.y - before.y) >= WASH:
		_wash_image.fill(Color(0, 0, 0, 1)); _wash_dirty = true
		return
	# What has come into the square was somewhere else before (the lattice wraps): cleared.
	var half := WASH / 2
	var d := eye - before
	if d.x != 0:
		var x0 := before.x + half if d.x > 0 else eye.x - half
		for x in range(x0, x0 + absi(d.x)): _wash_image.fill_rect(Rect2i(posmod(x, WASH), 0, 1, WASH), Color(0, 0, 0, 1))
	if d.y != 0:
		var y0 := before.y + half if d.y > 0 else eye.y - half
		for y in range(y0, y0 + absi(d.y)): _wash_image.fill_rect(Rect2i(0, posmod(y, WASH), WASH, 1), Color(0, 0, 0, 1))
	_wash_dirty = true

## The wash map goes to the renderer at most twelve times a second.
static func send_wash() -> void:
	if not _wash_dirty or clock - _wash_sent < .08: return
	_wash_dirty = false; _wash_sent = clock
	_wash_texture.update(_wash_image)

## At load: the map and its texture (nothing is allocated when a train comes).
static func prepare() -> void:
	if _wash_image != null: return
	_wash_image = Image.create_empty(WASH, WASH, false, Image.FORMAT_RGF)
	_wash_texture = ImageTexture.create_from_image(_wash_image)
	RenderingServer.global_shader_parameter_set(&"passing_wash_map", _wash_texture)

## A new journey (or a test): nothing remembered.
static func reset() -> void:
	trains = []; _seen.clear(); _live = false; _wash_live = false
	_wash_centre = Vector2i(1 << 30, 0); _last_wash = -1e9
	if _wash_image != null: _wash_image.fill(Color(0, 0, 0, 1)); _wash_dirty = true
	RenderingServer.global_shader_parameter_set(&"passing_state", Vector4(0, clock, 0, 0))
