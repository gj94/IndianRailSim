extends Node
## The light sources a wet surface reflects (docs/wet-weather.md): the station lamps and
## street lights, the lit lenses of signals and the lamps of trains near the camera, most of
## which have no light of their own (station_lighting.gd keeps 48 real spot lights; the rest
## are glow sprites, and spot lights only light their own cones). Up to MAX of them, the
## brightest as seen from the camera, go into a 16 x 3 float texture (row 2: the night), the global
## `weather_lights`, which the wet surface shaders turn into reflections
## (weather_wet.gdshaderinc wet_light_reflections): long streaks on wet asphalt and
## platforms, sharp images in puddles, signal colours along wet rails. Presentation only.
## Picks every PICK_EVERY s; writes the positions every frame (trains move, the origin
## may shift). Nothing in dry weather: the list is emptied once and left.
const MAX := 16
const PICK_EVERY := .25
const LAMP_REACH := 220.0
const SIGNAL_REACH := 700.0
## Radiance (linear) and radius (m) of each kind as a wet surface sees it.
const PLATFORM_LAMP := Color(1.0, .88, .70)
const LAMP_RADIANCE := 9.0
const LAMP_RADIUS := .45
const STREET_RADIANCE := 7.0
const STREET_RADIUS := .40
const SIGNAL_RADIANCE := 7.0
const SIGNAL_RADIUS := .22
## Lit lenses: green, yellow, red (signal_asset.gd lamps order).
const SIGNAL_COLOURS := [Color(.12, 1.0, .45), Color(1.0, .62, .06), Color(1.0, .07, .03)]
const TRAIN_HEAD := Color(1.0, .95, .85)
const TRAIN_TAIL := Color(1.0, .05, .03)
var wv
var game
var image: Image
var texture: ImageTexture
var shown := 0
var picked: Array = []      # [{at: Vector3 absolute, node: Node3D or null, colour: Color, radius}]
var _pick := 0.0
var timing := {pick = 0.0, write = 0.0}
var _group_reach := {}      # station_lighting group index -> [positions, radiance, radii, reach, sites] (_group_lamps)
var _signal_at := {}        # signal id -> [lens node, absolute position]
var _train_lamps := {}      # car instance id -> [glare nodes, tail nodes]

## Rows of `weather_lights` past the lamps' three: other weather data that wants floats and one
## shared sampler instead of a global texture of its own (each global sampler is bound in every
## material that includes it): rows 3 and 4 for WATER's culverts (mouths, ways), 5 to 8 for what
## stands beside a wet floor (game/weather_standing.gd), MAX texels each.
const ROWS := 9
static var _extra := {}
static var _extra_dirty := false
## Puts `colours` (up to MAX) in row `row` (3 to 8) of weather_lights; uploaded on the next frame.
## Road vehicles near the camera for game/weather_standing.gd: road_traffic_sim.gd's `mirrors`, the place they are given
## from, and the seconds they have run on since.
static var vehicles: Array = []
static var vehicles_from := Vector3.ZERO
static var vehicles_age := 0.0

static func set_row(row: int, colours: PackedColorArray) -> void:
	_extra[row] = colours
	_extra_dirty = true

func _write_extra() -> void:
	_extra_dirty = false
	for row: int in _extra:
		if row < 3 or row >= ROWS: continue
		var colours: PackedColorArray = _extra[row]
		for i in MAX: image.set_pixel(i, row, colours[i] if i < colours.size() else Color(0, 0, 0, 0))
	texture.update(image)

func _ready() -> void:
	name = "WeatherReflections"
	image = Image.create(MAX, ROWS, false, Image.FORMAT_RGBAF)
	texture = ImageTexture.create_from_image(image)
	RenderingServer.global_shader_parameter_set("weather_lights", texture)

## A headlight's beam on wet track: its specular (.25 dry, train_night_lights.gd, so dry rail
## heads shine back without glare) rises to 1 when soaked, so the rails and the wet bed ahead
## glisten in the beam as they do in a cab at night in the rain.
static func wet_beam(beam: SpotLight3D, wet: float) -> void:
	if not beam.has_meta("dry_specular"): beam.set_meta("dry_specular", beam.light_specular)
	var dry: float = beam.get_meta("dry_specular")
	beam.light_specular = dry * lerpf(1.0, 4.0, wet)

var _wet := 0.0
var _last_data := PackedFloat32Array()
func update(delta: float, wet: float) -> void:
	_wet = wet
	if _extra_dirty: _write_extra()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if wet <= .001 or camera == null or wv == null:
		if shown > 0:
			_write([], Vector3.ZERO, 0.0)
			for lamps: Array in _train_lamps.values():
				for beam in lamps[2]:
					if is_instance_valid(beam): wet_beam(beam, 0.0)
		return
	var origin: Vector3 = wv.coordinate_origin
	var eye := camera.global_position + origin
	_pick -= delta
	if _pick <= 0.0:
		_pick = PICK_EVERY
		var night := 1.0
		if wv.get("day_night") != null and wv.day_night.state.has("night"): night = float(wv.day_night.state.night)
		var t0 := Time.get_ticks_usec()
		picked = pick(eye, -camera.global_basis.z, night)
		image.set_pixel(0, 2, Color(night, 0, 0, 0))
		timing.pick = maxf(timing.pick, (Time.get_ticks_usec() - t0) * .001)
	var t1 := Time.get_ticks_usec()
	_write(picked, origin, wet)
	timing.write = maxf(timing.write, (Time.get_ticks_usec() - t1) * .001)

## The sources worth reflecting from `eye` (absolute) looking along `ahead`, brightest first.
## Lamps come from packed arrays made once per lighting group and the list keeps only the best
## MAX as it goes (no sort of hundreds), so a pick at Ernakulam stays well under a millisecond.
func pick(eye: Vector3, ahead: Vector3, night: float) -> Array:
	var found := []
	var lamps := smoothstep(0.0, .5, night)
	var flat_ahead := Vector2(ahead.x, ahead.z).normalized()
	if lamps > .01 and wv.get("night_lights") != null:
		var groups: Array = wv.night_lights.groups
		var reach2 := LAMP_REACH * LAMP_REACH
		for g in groups.size():
			var group: Dictionary = groups[g]
			var o: Vector3 = group.origin
			var away := Vector2(o.x - eye.x, o.z - eye.z).length()
			if away > LAMP_REACH + 2500.0: continue
			var packed: Array = _group_lamps(g, group)
			if away > LAMP_REACH + float(packed[3]): continue
			var at: PackedVector3Array = packed[0]
			var colour: PackedColorArray = packed[1]
			var radius: PackedFloat32Array = packed[2]
			for i in at.size():
				var to: Vector3 = at[i] - eye
				var d2 := to.length_squared()
				if d2 > reach2 or d2 < .25: continue
				_offer(found, at[i], colour[i] * lamps, radius[i], sqrt(d2), Vector2(to.x, to.z), flat_ahead, null)
	# Signals: the lit lens of each, by day too (fainter against the bright sky).
	var signal_level := lerpf(.35, 1.0, night)
	var lamps_by_signal = wv.get("signal_lamps")
	if lamps_by_signal is Dictionary:
		for sid in lamps_by_signal:
			var heads: Array = lamps_by_signal[sid]
			if heads.size() < 3 or not is_instance_valid(heads[0]): continue
			# Where the head stands (absolute), worked out once per built signal.
			var known: Array = _signal_at.get(sid, [])
			if known.is_empty() or known[0] != heads[0]:
				if not (heads[0] as Node3D).is_inside_tree(): continue
				known = [heads[0], (heads[0] as Node3D).global_position + wv.coordinate_origin]
				_signal_at[sid] = known
			var to: Vector3 = (known[1] as Vector3) - eye
			var d := to.length()
			if d > SIGNAL_REACH or d < .5 or not (heads[0] as Node3D).is_visible_in_tree(): continue
			if int(heads[0].get_meta("aspect", 0)) < 0: continue # gone out: no light to reflect
			var lit := 2 - clampi(int(heads[0].get_meta("aspect", 0)), 0, 2)
			var lens: Node3D = heads[lit]
			_offer(found, known[1], SIGNAL_COLOURS[lit] * SIGNAL_RADIANCE * signal_level, SIGNAL_RADIUS, d, Vector2(to.x, to.z), flat_ahead, lens)
	_trains(found, eye, ahead, night)
	found.sort_custom(func(a, b): return a.score > b.score)
	return found

## A lighting group's lamps as packed arrays (absolute position, radiance at full night,
## radius) and the reach of its sites round its origin; made once.
func _group_lamps(g: int, group: Dictionary) -> Array:
	if _group_reach.has(g) and _group_reach[g][4] == group.sites.size(): return _group_reach[g]
	var at := PackedVector3Array(); var colour := PackedColorArray(); var radius := PackedFloat32Array()
	var o: Vector3 = group.origin
	var r := 0.0
	for site: Dictionary in group.sites:
		var p: Vector3 = site.position
		r = maxf(r, Vector2(p.x - o.x, p.z - o.z).length())
		var kind: String = site.get("kind", "canopy")
		if kind in ["facade", "bridge"]: continue
		if kind == "post":
			for x in [-.95, .95]:
				at.append(p + (site.basis as Basis).x * x); colour.append(PLATFORM_LAMP * LAMP_RADIANCE); radius.append(LAMP_RADIUS)
		elif kind == "street":
			var c: Color = site.colour
			at.append(p); colour.append(Color(c.r, c.g, c.b) * STREET_RADIANCE); radius.append(STREET_RADIUS)
		else:
			at.append(p - Vector3.UP * .2); colour.append(PLATFORM_LAMP * LAMP_RADIANCE); radius.append(LAMP_RADIUS)
	var packed := [at, colour, radius, r + 2.0, group.sites.size()]   # (a station gets its ways' lamps later)
	_group_reach[g] = packed
	return packed

## How much a train's lamp shines at the eye (0..1), by the way its beam points: a lamp you see
## head on (an oncoming train) glints in the wet in full; one pointing away (your own train's,
## a train going away) shows nothing of itself in the ground ahead: its mirror image falls behind
## and under you, and its beam already lights the ground. Offered regardless, your own headlights
## laid a white sheet over the wet ballast ahead (the user, 7 December 2026).
static func lamp_facing(glare: Node3D, to_eye: Vector3) -> float:
	var lamp := glare.get_parent() as Node3D
	if lamp == null or to_eye.length_squared() < .0001: return 1.0
	var forward := -lamp.global_basis.z.normalized()
	return smoothstep(-.1, .5, forward.dot(to_eye.normalized()))

## Keeps the MAX best-scoring sources in `found` (unsorted), replacing the weakest.
static func _offer(found: Array, at: Vector3, colour: Color, radius: float, d: float, flat: Vector2, flat_ahead: Vector2, node) -> void:
	var facing := flat.normalized().dot(flat_ahead) if flat.length_squared() > .0001 else 1.0
	if facing < -.2: return
	var score := colour.get_luminance() * radius * radius / maxf(d, 8.0) * (1.0 + facing)
	if found.size() < MAX:
		found.append({at = at, node = node, colour = colour, radius = radius, score = score})
		return
	var weakest := 0
	for i in range(1, found.size()):
		if found[i].score < found[weakest].score: weakest = i
	if score > found[weakest].score:
		found[weakest] = {at = at, node = node, colour = colour, radius = radius, score = score}

## The head and tail lamps of drawn trains near the camera (their glare nodes).
func _trains(found: Array, eye: Vector3, ahead: Vector3, night: float) -> void:
	var views = game.get("train_views") if game != null else null
	if not (views is Dictionary): return
	var level := lerpf(.3, 1.0, night)
	for id in views:
		var view = views[id]
		if view == null or not ("cars" in view) or view.cars.is_empty(): continue
		for car in [view.cars[0], view.cars[-1]]:
			if not (car is Node3D) or not car.is_inside_tree(): continue
			if Vector2(car.global_position.x + wv.coordinate_origin.x - eye.x, car.global_position.z + wv.coordinate_origin.z - eye.z).length() > LAMP_REACH: continue
			var key: int = car.get_instance_id()
			if not _train_lamps.has(key):
				_train_lamps[key] = [car.find_children("HeadlightGlare*", "", true, false), car.find_children("*ail*amp*", "", true, false),
					car.find_children("Headlight", "SpotLight3D", true, false)]
			for beam in _train_lamps[key][2]:
				if is_instance_valid(beam): wet_beam(beam, _wet)
			for glare in _train_lamps[key][0]:
				if is_instance_valid(glare) and glare is Node3D and glare.is_visible_in_tree():
					var at: Vector3 = glare.global_position + wv.coordinate_origin
					var facing := lamp_facing(glare, eye - at)
					if facing <= .01: continue
					_offer_at(found, eye, ahead, at, TRAIN_HEAD * 14.0 * level * facing, .30, LAMP_REACH, glare)
			for tail in _train_lamps[key][1]:
				if not is_instance_valid(tail): continue
				if tail is Node3D and tail.is_visible_in_tree():
					_offer_at(found, eye, ahead, tail.global_position + wv.coordinate_origin, TRAIN_TAIL * 5.0 * level, .12, LAMP_REACH * .6, tail)

## A source in front of the eye (or just behind it: its reflection can still lie ahead),
## scored by how bright its reflection could be.
static func _offer_at(found: Array, eye: Vector3, ahead: Vector3, at: Vector3, colour: Color, radius: float, reach: float, node) -> void:
	var to := at - eye
	var d := to.length()
	if d > reach or d < .5: return
	_offer(found, at, colour, radius, d, Vector2(to.x, to.z), Vector2(ahead.x, ahead.z).normalized(), node)

func _write(list: Array, origin: Vector3, wet: float) -> void:
	# Only when something moved or changed: a still scene uploads nothing.
	var data := PackedFloat32Array()
	data.resize(list.size() * 7 + 1)
	for i in list.size():
		var entry: Dictionary = list[i]
		var at: Vector3 = (entry.node as Node3D).global_position if entry.node != null and is_instance_valid(entry.node) else entry.at - origin
		var c: Color = entry.colour
		data[i * 7] = at.x; data[i * 7 + 1] = at.y; data[i * 7 + 2] = at.z; data[i * 7 + 3] = entry.radius
		data[i * 7 + 4] = c.r; data[i * 7 + 5] = c.g; data[i * 7 + 6] = c.b
	data[-1] = image.get_pixel(0, 2).r
	if data == _last_data: return
	_last_data = data
	for i in MAX:
		if i < list.size():
			image.set_pixel(i, 0, Color(data[i * 7], data[i * 7 + 1], data[i * 7 + 2], data[i * 7 + 3]))
			image.set_pixel(i, 1, Color(data[i * 7 + 4], data[i * 7 + 5], data[i * 7 + 6], 1.0))
		else:
			image.set_pixel(i, 0, Color(0, 0, 0, 0))
			if i >= shown: break
	shown = list.size()
	texture.update(image)
