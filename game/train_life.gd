extends RefCounted
## The people a traveller sees on a train from outside it (docs/train-life.md): passengers
## standing in the open doors of non-AC coaches and sitting on their steps, faces at the
## windows of every coach beyond the distance the riding crowd is drawn to, the guard with
## his flag (a green lamp at night) at the rear, the crew in the leading cab, the lit saloon
## at night, the smoke of a diesel.
##
## Presentation only. Nothing here is read by the simulation, the crowd or the sound.
## - One manager node for all trains (Manager, below). Ten times a second it looks at a slice
##   of the vehicles near the camera: which need people, whose doors, flags and lights
##   change. The figures are made from a queue, a batch or two a frame, nearest coach first,
##   and freed far away. Otherwise nothing runs: the figures are MultiMesh instances parented
##   to their coach, moved by the coach, animated by the people's own vertex shader, and
##   culled by the engine's visibility ranges.
## - Who stands where comes from a hash of the train's id and the coach's place in it
##   (plan_car): the same person at the same door after a save and a load.
## - TRAIN_GAME_NO_TRAIN_LIFE=1 turns all of it off (read once, here).
## - TRAIN_GAME_LIFE_STATS=1 prints the manager's main-thread time.
const Figures := preload("res://game/passenger_figures.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Side := preload("res://game/coach_side_doors.gd")
const Policy := preload("res://game/train_visibility.gd")
const WeatherState := preload("res://game/weather_state.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const Props := preload("res://game/train_life_props.gd")
const Luggage := preload("res://game/platform_luggage.gd")

static var enabled := OS.get_environment("TRAIN_GAME_NO_TRAIN_LIFE") != "1"
static var stats := OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"

## People at doors are drawn to DOOR_RANGE metres, faces at windows to WINDOW_RANGE; a
## coach's people are made within BUILD_RANGE and freed beyond FREE_RANGE.
const DOOR_RANGE := Props.REACH
const WINDOW_RANGE := 110.0
const CREW_RANGE := 140.0
const BUILD_RANGE := 225.0
const FREE_RANGE := 300.0
## Level of detail by distance: the full figure, the mid one, the low one.
const FULL_END := 6.0
const MID_END := 30.0
const DOOR_MID_END := 45.0
## The same of the new people, whose four levels are 24,000, 7,900, 3,000 and 600 triangles a person.
const FRESH_MID := 12.0
const FRESH_FACES := 26.0
const FRESH_LOW := 40.0
const TICK := .1
## The crew are not drawn for a camera this near the middle of their cab (it is inside it).
const CAB_NEAR := 2.3

## Floor at the doors, carriage metres above the rail (data/interiors/passenger_paths.json).
const FLOOR := {"icf": 1.294, "lhb": 1.303, "vb": 1.32, "ab2": 1.32, "ir": 1.32}
const UNIT_FLOOR := 1.25
## The upright rails outside a coach's doorway, by shell: how far along from the middle of the doorway, how far out from
## the door's plane (measured on the models). The units have none.
const RAILS := {"icf": Vector2(.48, .135), "lhb": Vector2(.60, .09), "ab2": Vector2(.48, .09), "ir": Vector2(.48, .09)}
const UNITS := ["ir_memu_dmc", "ir_demu_dpc", "ir_emu_dmc", "ir_chn_dmc", "ir_chn_tc", "ir_chn_tl"]
## How high a seated figure's seat is over its marker (the floor under a bench).
const STEP_SEAT := .44
## People sit on the steps only under this speed, m/s; a platform side is kept until the
## train has left at this speed.
const STEP_SPEED := 8.0
const STATION_SPEED := 14.0

static var _doors := {}
static var _manager: Node
## Figures loaded for the first time by a coach being built (the crowd loads them all when a
## journey starts; a tool does not).
static var first_loads := 0

## What kind of vehicle this is to the people on it:
## "open"    non-AC coach: doors stand open on the run, people in the doorways, open windows
## "ac"      sealed windows, doors normally shut; now and then somebody at an open door
## "sealed"  automatic doors (Vande Bharat, Tejas, Vistadome, double decker): nobody at a door
## "unit"    MEMU, DEMU, EMU: doors open on the run, people standing inside them
## "pantry"  the pantry car (no seats, so no doorway that can be shown open: nobody)
## "van"     generator and luggage vans: nobody but the guard
## "loco"    a locomotive
static func coach_class(model: String) -> String:
	if model in Stock.LOCOMOTIVES or model.begins_with("wag"): return "loco"
	if model in UNITS: return "unit"
	if model.begins_with("vb_") or model in ["ir_tejas_cc", "ir_vistadome", "ir_ddeck"]: return "sealed"
	if model == "ir_pantry": return "pantry"
	if model in ["ir_eog", "ab2_slrd"]: return "van"
	var suffix := model.get_slice("_", model.get_slice_count("_") - 1)
	if suffix in ["sl", "gs", "2s"]: return "open"
	return "ac"

static func door_floor(model: String) -> float:
	if model in UNITS: return UNIT_FLOOR
	return float(FLOOR.get(model.get_slice("_", 0), 1.3))

## The outside doors of a model: [{x, z}] in carriage metres (data/interiors/exterior_doors.json).
static func doors_of(model: String) -> Array:
	if _doors.is_empty():
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))
		for key: String in raw:
			var list := []
			for d: Dictionary in raw[key].get("doors", []):
				if key == "vb_dtc" and absf(d.point[0]) > 1.61: continue   # the cab's own doors
				list.append({x = float(d.point[0]), z = float(d.point[1])})
			_doors[key] = list
	return _doors.get(model, [])

## 0..1 from three whole numbers, the same on every run.
static func rnd(a: int, b: int, c: int = 0) -> float:
	var x: int = (a * 0x9E3779B1 + b * 0x85EBCA77 + c * 0xC2B2AE3D + 0x27D4EB2F) & 0xFFFFFFFF
	x ^= x >> 15
	x = (x * 0x2C1B3C6D) & 0xFFFFFFFF
	x ^= x >> 12
	x = (x * 0x297A2D39) & 0xFFFFFFFF
	x ^= x >> 15
	return float(x & 0xFFFFFF) / 16777216.0

static func train_key(train_id: String) -> int:
	return train_id.hash() & 0x7FFFFFFF

## How many of the planned people show: 1 by day in the dry, fewer at night and in rain, few
## in the small hours (`late`, from late_hours()), when a train is asleep.
## People keep a rank 0..1 each; those under the share for their place are drawn.
static func share(place: String, night: float, rain: float, late: float = 0.0) -> float:
	match place:
		"door": return clampf(1.0 - .55 * night, 0.0, 1.0) * clampf(1.0 - 1.6 * maxf(rain - .2, 0.0), .08, 1.0) * (1.0 - .8 * late)
		"window": return clampf(1.0 - .35 * night, 0.0, 1.0) * clampf(1.0 - .6 * maxf(rain - .3, 0.0), .45, 1.0) * (1.0 - .6 * late)
	return 1.0

## 0 in the waking day, 1 in the small hours: rising from 22:00 to 23:30, falling from 04:30
## to 06:00. `clock` in railway seconds (any day).
static func late_hours(clock: float) -> float:
	var hour := fposmod(clock, 86400.0) / 3600.0
	if hour >= 12.0: return smoothstep(22.0, 23.5, hour)
	return 1.0 - smoothstep(4.5, 6.0, hour)

## Does this coach put its lights out for the night (berths), or keep them on (seats)?
static func sleeps(model: String) -> bool:
	var suffix := model.get_slice("_", model.get_slice_count("_") - 1)
	return suffix in ["sl", "3a", "2a", "1a"]

## The window seats of a coach that may show a face: [{seat, rank}] (who sits there comes from
## the simulation when it has passengers). The seats nearest each body side.
static func window_seats(train_id: String, index: int, seats: Array) -> Array:
	var out := []
	if seats.is_empty(): return out
	var key := train_key(train_id)
	var lo := INF; var hi := -INF
	for s: Dictionary in seats:
		lo = minf(lo, s.position[0]); hi = maxf(hi, s.position[0])
	for n in seats.size():
		var x: float = seats[n].position[0]
		if x > lo + .16 and x < hi - .16: continue
		out.append({seat = n, rank = rnd(key, index * 131 + 7, n)})
	return out

## The side of a vehicle whose doors stand open on the run: +1 or -1 (carriage x), by the
## train and the vehicle's place in it.
static func running_side(train_id: String, index: int) -> int:
	return 1 if rnd(train_key(train_id), index, 11) < .5 else -1

## Where somebody of a door's pose set (passenger_motion.gd: "door_rail_L" ...) is, for their hand to be round the rail at
## `rail` (carriage space, on the floor), looking along `look`, tilted out by `lean`.
static func at_rail(way: String, kind: String, person_seed: float, rail: Vector3, look: Vector3, side: int, lean: float = 0.0) -> Transform3D:
	var basis := Basis.looking_at(look, Vector3.UP)
	if lean != 0.0: basis = Basis(Vector3(0, 0, 1), -side * lean) * basis
	var hand: Vector3 = basis * Figures.People.Motion.rail_point("w" if kind.begins_with("woman") else ("c" if kind.begins_with("school") else "m"), way, person_seed)
	return Transform3D(basis, Vector3(rail.x - hand.x, rail.y, rail.z - hand.z))

## The people at the doors of one side of one vehicle, in carriage space, from the train's
## id and the vehicle's place: {cls, side (0: no door of it open), doors: [z...] open on that
## side, standers: [{pose, kind, seed, rank, holds, and talks, phase for two in talk}], steps: the same for people sitting in
## the doorway with their feet on the footboard (shown at a crawl and at a stand away from
## a platform), guard: {pose, seed, kind} or {}, bags: [{pose, bag, rank}] the luggage of
## people waiting to get down, inside: people standing behind the shut doors of the other
## side, looking out through their windows}.
## `side` 0 takes running_side(). `arriving`: the train is drawing into or out of a platform
## on that side, and more people are at its doors, in AC coaches too, none on the steps.
## `ahead` is the sign of carriage z that leads (-1: the model's front goes first).
## `guard_end` (the sign of carriage z of the train's tail end, 0 for any vehicle but the
## one the guard rides) puts the guard at the door nearest that end.
## `hinges` {door z in whole centimetres: +1 or -1}: which way along the coach from the middle of
## each doorway its hinged leaf stands when swung in; the one in the doorway keeps off it.
static func plan_car(train_id: String, index: int, model: String, seats: Array, ahead: float = -1.0, guard_end: int = 0, side: int = 0, arriving: bool = false, hinges: Dictionary = {}) -> Dictionary:
	var cls := coach_class(model)
	if cls in ["sealed", "loco", "unit"]: guard_end = 0
	var key := train_key(train_id)
	var out := {cls = cls, side = 0, doors = [], standers = [], steps = [], guard = {}, bags = [], inside = []}
	var all := doors_of(model)
	# (A vehicle without seats has no doorway that can be shown open: game/passenger_portals.gd.)
	if all.is_empty() or seats.is_empty() or (guard_end == 0 and cls in ["sealed", "van", "loco"]): return out
	if side == 0: side = running_side(train_id, index)
	var mine := all.filter(func(d): return signf(d.x) == side)
	if mine.is_empty(): return out
	mine.sort_custom(func(a, b): return a.z < b.z)
	if mine.size() > 2: mine = [mine[0], mine[-1]]
	var floor_y := door_floor(model)
	# How likely a door of this kind of coach has anybody at it.
	var chance: float = ({"open": .88, "ac": .5, "unit": .92} if arriving else {"open": .78, "ac": .10, "unit": .85}).get(cls, 0.0)
	var salt := (side + 2) * 1000 + (500 if arriving else 0)
	var slot := 0
	for d: Dictionary in mine:
		var door_roll := rnd(key, index * 17 + slot, 23 + salt)
		slot += 1
		if guard_end != 0 and signf(d.z) == guard_end:
			# The guard's door: his alone. He stands square in it, looking along his train.
			out.doors.append(d.z)
			var stand := Vector3(side * (absf(d.x) - .34), floor_y, d.z)
			var facing := Vector3(side, 0, 0).rotated(Vector3.UP, -side * ahead * .35)
			# In his whites (the nearest the figure has: a white shirt, dark trousers).
			out.guard = {pose = Transform3D(Basis.looking_at(facing, Vector3.UP), stand), seed = uniform_seed([0, 1, 7, 10], [0, 1, 2], key + 5), kind = "man_office"}
			continue
		if door_roll > chance: continue
		out.doors.append(d.z)
		var towards_middle := -signf(d.z) if absf(d.z) > .5 else 1.0
		# The way along the coach that is clear of the leaf swung in at one jamb (towards the
		# middle of the coach where no leaf is known).
		var leaf := float(hinges.get(roundi(d.z * 100.0), 0.0))
		var clear := -leaf if leaf != 0.0 else towards_middle
		var count := 1
		if cls == "open": count = 1 + int(rnd(key, index, 31 + slot + salt) < (.75 if arriving else .45)) + int(rnd(key, index, 37 + slot + salt) < (.4 if arriving else .12)) + int(arriving and rnd(key, index, 39 + slot + salt) < .15)
		elif cls == "ac" and arriving: count = 1 + int(rnd(key, index, 31 + slot + salt) < .5)
		elif cls == "unit": count = 2 + int(rnd(key, index, 31 + slot + salt) * 2.99)
		# One sitting in the doorway, feet on the step, on a slow or standing train.
		var on_step := cls == "open" and not arriving and rnd(key, index, 43 + slot + salt) < .4
		for n in count:
			var r1 := rnd(key, index * 101 + slot, 41 + n + salt)
			var r2 := rnd(key, index * 101 + slot, 53 + n + salt)
			var r3 := rnd(key, index * 101 + slot, 67 + n + salt)
			var person := _door_person(cls, r1, arriving and n > 0)
			# The first stands in the doorway; the others behind and beside, in the vestibule.
			var depth := minf(.42 + .50 * n, absf(d.x) - .3) if cls != "unit" else .46 + .44 * (n / 2)
			var along := (r2 - .5) * .22 if n == 0 else clear * (.18 + .25 * r2) * (1.0 if n % 2 == 1 else -1.0)
			if n == 3: along = clear * (.62 + .15 * r2)
			if cls == "unit": along = (float(n % 2) - .5) * .7 + (r2 - .5) * .1
			if n == 0 and cls != "unit":
				if leaf != 0.0: along = clear * (.07 + .1 * r2)
				if on_step: along = -clear * .1    # room beside him for the one on the step
			var at := Vector3(side * (absf(d.x) - depth), floor_y, d.z + along)
			# Looking out; the one in front as often along the train, the way it goes.
			var yaw := (r3 - .5) * 1.2
			var lean := 0.0
			var holds := 0
			if n == 0 and cls != "unit":
				if r3 < .4:
					yaw = .75 + .3 * r2      # leaning out, looking ahead
					lean = .1 + .12 * r1
					at.x += side * (.12 + .1 * r1)
				holds = 4 + int(r1 * 3.99) if r2 < .8 else 0
			elif cls == "unit":
				yaw = (r3 - .5) * 2.4
				holds = 5 + int(r1 * 2.99) if r2 < .6 else 0    # a hand on the grab rail
			var look := Vector3(side, 0, 0).rotated(Vector3.UP, -side * ahead * yaw)   # positive yaw turns the way the train goes
			var basis := Basis.looking_at(look, Vector3.UP)
			if lean != 0.0: basis = Basis(Vector3(0, 0, 1), -side * lean) * basis
			var way := ""
			var rails: Vector2 = RAILS.get(model.get_slice("_", 0), Vector2.ZERO)
			if n == 0 and cls != "unit" and rails != Vector2.ZERO and not on_step:
				# The new people have a hand round the rail itself: leaning out to look ahead by the rear one, or at ease by the one clear of the leaf.
				var post := func(end: float) -> Vector3: return Vector3(side * (absf(d.x) + rails.y), floor_y, d.z + end * rails.x)
				var hand := func(end: float) -> String: return "R" if end * side > 0.0 else "L"     # (facing out of the side +1 the right hand is towards +z)
				var put := Transform3D()
				if r3 < .4:
					way = "door_lean_" + hand.call(-ahead)
					put = at_rail(way, person, r1, post.call(-ahead), Vector3(side, 0, 0).rotated(Vector3.UP, -side * ahead * .10 * r2), side, .13 + .06 * r1)
					if (put.origin.z - d.z) * leaf > .03: way = ""     # (there the leaf stands)
				if way == "":
					way = "door_rail_" + hand.call(clear)
					put = at_rail(way, person, r1, post.call(clear), Vector3(side, 0, 0).rotated(Vector3.UP, (r3 - .5) * .5), side)
				basis = put.basis; at = put.origin
			var rank := rnd(key, index * 211 + slot, 71 + n + salt) * (.55 if n == 0 else 1.0)
			out.standers.append({pose = Transform3D(basis, at), kind = person, seed = r1, rank = rank, holds = holds, way = way})
			# Waiting to get down, with what they are carrying at their feet (the platform's own
			# luggage, game/platform_luggage.gd: the piece is chosen from these numbers).
			if arriving and n > 0 and cls != "unit" and r3 < .5:
				var beside := Vector3(at.x, floor_y, at.z - signf(along) * .36)
				out.bags.append({pose = Transform3D(Basis(Vector3.UP, (r2 - .5) * 1.2 + (PI * .5 if r1 < .5 else 0.0)), beside), rank = rank,
					bag = {s = snappedf(r1 * 500.0, .001), across = snappedf(r2 * 3.0, .001), size = Luggage.UPRIGHT_BOX if r1 < .62 else Luggage.FLAT_BOX, colour = Color.from_hsv(r3 * 2.0, .5, .42)}})
		# Two at a door are as often talking as looking out: turned to each other, taking turns
		# (the people's shader does the rest: custom data `talks`).
		if count >= 2 and cls == "open" and rnd(key, index * 101 + slot, 79 + salt) < .5:
			var a: Dictionary = out.standers[out.standers.size() - count]
			var b: Dictionary = out.standers[out.standers.size() - count + 1]
			var between: Vector3 = (b.pose as Transform3D).origin - (a.pose as Transform3D).origin
			between.y = 0.0
			# (Not the one leaning out to look ahead: he has his own business.)
			if between.length() > .3 and (a.pose as Transform3D).basis.y.y > .999:
				var outward := Vector3(side, 0, 0)
				a.pose = Transform3D(Basis.looking_at((between.normalized() + outward * .55).normalized(), Vector3.UP), (a.pose as Transform3D).origin)
				b.pose = Transform3D(Basis.looking_at(-between.normalized(), Vector3.UP), (b.pose as Transform3D).origin)
				var phase := rnd(key, index * 101 + slot, 81 + salt)
				a.talks = 1; a.phase = phase
				b.talks = 2; b.phase = phase
				if a.way != "": a.way = ""; a.holds = 0
		if on_step:
			var r := rnd(key, index * 101 + slot, 83 + salt)
			# The seated figure's seat is STEP_SEAT over its marker: that on the floor's edge, the
			# knees out over the sill, the feet on the footboard below.
			var seat := Vector3(side * (absf(d.x) - .2), floor_y - STEP_SEAT, d.z + clear * .2)
			var out_look := Vector3(side, 0, 0).rotated(Vector3.UP, (r - .5) * .5)
			var who: String = ["man_mundu", "man_trousers", "man_phone", "man_trousers"][int(r * 3.99)]
			var post: Vector2 = RAILS.get(model.get_slice("_", 0), Vector2.ZERO); var way := "door_step_" + ("R" if clear * side > 0.0 else "L")
			var place := Transform3D(Basis.looking_at(out_look, Vector3.UP), seat)
			if post != Vector2.ZERO: place = at_rail(way, who, r, Vector3(side * (absf(d.x) + post.y), floor_y - STEP_SEAT, d.z + clear * post.x), out_look, side)
			out.steps.append({pose = place, kind = who, seed = r, rank = rnd(key, index * 211 + slot, 89 + salt), holds = 0, way = way})
	if not out.doors.is_empty(): out.side = side
	# ---- and at the shut doors of the other side, somebody looking out through the door's window
	var behind: float = {"open": .3, "ac": .12}.get(cls, 0.0)
	if behind > 0.0:
		var others := all.filter(func(d): return signf(d.x) == -side)
		others.sort_custom(func(a, b): return a.z < b.z)
		if others.size() > 2: others = [others[0], others[-1]]
		var other_slot := 0
		for d: Dictionary in others:
			other_slot += 1
			var r := rnd(key, index * 29 + other_slot, 97 + salt)
			if r > behind: continue
			var r2 := rnd(key, index * 29 + other_slot, 101 + salt)
			var stand := Vector3(-side * (absf(d.x) - .4), floor_y, d.z + (r2 - .5) * .12)
			var facing := Vector3(-side, 0, 0).rotated(Vector3.UP, (r2 - .5) * .5)
			out.inside.append({pose = Transform3D(Basis.looking_at(facing, Vector3.UP), stand), kind = _door_person(cls, r2), seed = r2, rank = rnd(key, index * 29 + other_slot, 103 + salt), holds = 0})
	return out

## Who stands at a door: mostly men, as at any coach door in Kerala. `anybody`: one of those
## waiting behind the first to get down at a platform, who are whoever is travelling.
static func _door_person(cls: String, r: float, anybody: bool = false) -> String:
	var roll := fposmod(r * 7.13, 1.0)
	if cls == "unit" or anybody:
		return ["man_mundu", "man_trousers", "man_phone", "woman_churidar", "man_office", "woman_sari", "elder_mundu", "school_boy", "woman_bag"][int(roll * 8.99)]
	# (As soon as there are new people in trousers: mostly younger men in them, few in mundus.)
	var new_ones: bool = Figures.parts("man_trousers", 0, false).size() > 1
	if roll < (.10 if new_ones else .34): return "man_mundu"
	if roll < .62: return "man_trousers"
	if roll < (.90 if new_ones else .80): return "man_phone"
	if roll < (.93 if new_ones else .90): return "elder_mundu"
	return "man_office"

## A person's seed (game/passenger_figures.gd: everything that differs between people hangs
## on it) whose upper garment is one of `uppers` and lower one of `lowers` (indices into the
## figure's palettes, as game/shaders/passenger_real.gdshader picks them): the uniform of
## railway staff. `salt` chooses among the seeds that fit, so two guards are not twins.
static func uniform_seed(uppers: Array, lowers: Array, salt: int) -> float:
	for k in 600:
		var candidate := fposmod(float(salt % 9973 + k) * .6180339887, 1.0)
		if int(fposmod(candidate * 13.37 + .11, 1.0) * 11.999) in uppers and int(fposmod(candidate * 71.13 + .37, 1.0) * 7.999) in lowers: return candidate
	return .5

## Where the crew sit in a cab whose driver's eye is `eye` (carriage space): the driver at the
## eye, the assistant across the cab. [{pose, seed}]
static func crew_seats(train_id: String, eye: Vector3, facing: float) -> Array:
	var key := train_key(train_id)
	var out := []
	for n in 2:
		# (In the seat: the driver of a hood unit sits close to the side and leans to the window.)
		var x := clampf(eye.x, -1.02, 1.02) * (1.0 if n == 0 else -1.0)
		if absf(eye.x) < .3 and n == 1: break
		# The seated figure's eyes are 1.12 m over its seat marker and a little ahead of it.
		var at := Vector3(x, eye.y - 1.14, eye.z - facing * .16)
		# Loco pilots wear a sky-blue shirt and navy trousers.
		out.append({pose = Transform3D(Basis.looking_at(Vector3(0, 0, facing), Vector3.UP), at), seed = uniform_seed([0, 6], [0, 1, 2], key + n * 37)})
	return out

## Called once a train's view is built (game/ported_train_view.gd finish_build).
static func attach(view) -> void:
	if not enabled or view == null or view.cars.is_empty(): return
	var car: Node3D = view.cars[0]
	if not car.is_inside_tree() or DisplayServer.get_name() == "headless": return
	if _manager == null or not is_instance_valid(_manager):
		_manager = Manager.new()
		_manager.name = "TrainLife"
		var tree := car.get_tree()
		(tree.current_scene if tree.current_scene != null else tree.root).add_child.call_deferred(_manager)
	_manager.add(view)


## Holds the doors of one side of a coach open while it runs: the body's doorway cut out and
## the leaves swung in, as game/passenger_portals.gd does at a platform. The portal's own
## record (`last`, each leaf's amount) is left alone, so the next change the simulation
## makes is applied over this as over closed doors.
## With `car` (the vehicle's node) only the meshes that reach a doorway of that side are
## told: a coach has sixty-odd meshes and five or so at its doors.
static func hold_doors(portal, side: int, zs: Array, car: Node3D = null) -> void:
	if portal == null or portal.meshes.is_empty() or zs.is_empty(): return
	var openings := Vector4(side, 1.0, zs[0], zs[-1])
	var meshes: Array[MeshInstance3D] = portal.meshes
	if car == null:
		for mesh: MeshInstance3D in meshes: mesh.set_instance_shader_parameter("passenger_openings", openings)
	else:
		for n: int in door_meshes(portal, side, car): meshes[n].set_instance_shader_parameter("passenger_openings", openings)
	for leaf: Dictionary in portal.leaves:
		if leaf.side != side or leaf.amount != 0.0: continue
		var z: float = portal.positions[leaf.index].point[1]
		if not zs.any(func(v): return absf(v - z) < .05): continue
		var p := Side.pose(leaf, 1.0)
		var rest: Transform3D = leaf.rest
		leaf.node.transform = Transform3D(p.basis * rest.basis, rest.origin + p.origin)
		if not leaf.clones.is_empty():
			leaf.node.visible = leaf.kind != "pocket"
			for clone: MeshInstance3D in leaf.clones: clone.set_instance_shader_parameter("leaf_shift", Vector4(p.origin.x, p.origin.y, p.origin.z, 0))

## Shuts them again, unless the simulation has since opened that side itself.
static func release_doors(portal, side: int, car: Node3D = null) -> void:
	if portal == null or portal.meshes.is_empty(): return
	var last: Vector2 = portal.last
	var theirs := last.x != INF and last.y > .001
	if not theirs:
		var shut := Vector4(side, 0.0, 0.0, 0.0)
		var meshes: Array[MeshInstance3D] = portal.meshes
		if car == null:
			for mesh: MeshInstance3D in meshes: mesh.set_instance_shader_parameter("passenger_openings", shut)
		else:
			for n: int in door_meshes(portal, side, car): meshes[n].set_instance_shader_parameter("passenger_openings", shut)
	for leaf: Dictionary in portal.leaves:
		if leaf.side != side or leaf.amount != 0.0: continue
		leaf.node.transform = leaf.rest
		if not leaf.clones.is_empty():
			leaf.node.visible = false
			for clone: MeshInstance3D in leaf.clones: clone.set_instance_shader_parameter("leaf_shift", Vector4.ZERO)

## Which of a portal's meshes reach a doorway of one side (indices into portal.meshes): the
## same for every coach of a model, so worked out once for each model and side.
static var _door_meshes := {}
static func door_meshes(portal, side: int, car: Node3D) -> PackedInt32Array:
	var key := "%s:%d" % [portal.model_key, side]
	var found = _door_meshes.get(key)
	if found != null and (found as PackedInt32Array).size() <= portal.meshes.size(): return found
	var out := PackedInt32Array()
	var zs := []
	for d: Dictionary in portal.positions:
		if signf(d.point[0]) == side: zs.append(float(d.point[1]))
	for n in portal.meshes.size():
		var mesh: MeshInstance3D = portal.meshes[n]
		if mesh.mesh == null: continue
		var to_car := mesh.transform
		var node: Node = mesh.get_parent()
		while node != null and node != car:
			if node is Node3D: to_car = (node as Node3D).transform * to_car
			node = node.get_parent()
		var box: AABB = to_car * mesh.mesh.get_aabb()
		# (The doorway is cut beyond the body skin, game/coach_side_doors.gd SIDE_SKIN, a door's half width either side of its place.)
		if (box.end.x if side > 0 else -box.position.x) < Side.SIDE_SKIN - .05: continue
		for z: float in zs:
			if box.position.z < z + 1.0 and box.end.z > z - 1.0:
				out.append(n)
				break
	_door_meshes[key] = out
	return out


## What people are drawn with: {figure or piece: [people]}. A new person is a head and an outfit (passenger_people.gd), two
## batches with the same instance data; so that a coach needs few of them, at most so many outfits and heads: whoever would
## bring one more is dressed as somebody of their own sex already there (their seed, so colours and build, stays theirs).
## `people` [{pose, kind, seed, rank, id (else by the seed), way: the pose set they keep to, else as it comes}].
## `whole`: from far off they are one mesh each (passenger_people.gd whole()): those are filled in here, and their pieces are for near by.
static func by_piece(people: Array, seated: bool, most_fits: int, most_heads: int, whole = null) -> Dictionary:
	var out := {}; var pairs := []; var fits := {}; var heads := {}
	for p: Dictionary in people:
		var id: int = p.get("id", int(float(p.seed) * 1000003.0))
		var parts: Array = p.pieces if p.has("pieces") else Figures.parts(p.kind, id, seated)
		if parts.size() > 1:
			# (Loose hair, the third, goes with whichever head it is in the end.)
			if (not fits.has(parts[1]) and fits.size() >= most_fits) or (not heads.has(parts[0]) and heads.size() >= most_heads):
				var sex: String = Figures.People.info(parts[1]).get("sex", "m")
				var same := pairs.filter(func(q): return q[2] == sex)
				if not same.is_empty(): parts = same[id % same.size()].slice(0, 2)
			if not fits.has(parts[1]) or not heads.has(parts[0]): pairs.append([parts[0], parts[1], Figures.People.info(parts[1]).get("sex", "m")])
			fits[parts[1]] = true; heads[parts[0]] = true
			if str(p.get("way", "")) != "": p.g = Figures.People.Motion.told(p.way)
			elif seated and not p.has("g"): p.g = Figures.People.Motion.told("sit_quiet")
			parts = Figures.People.with_cut(parts.slice(0, 2))
			if whole != null:
				var one: String = Figures.People.whole_window(parts)
				if not whole.has(one): whole[one] = []
				(whole[one] as Array).append(p)
		for name: String in parts:
			if not out.has(name): out[name] = []
			(out[name] as Array).append(p)
	return out

## At most `most` of the figures a coach's window faces are drawn with: the commonest keep
## their own, the rest join the commonest of their own sex among those (else the commonest);
## their seed, so their colours and build, stay. `by_kind` {figure: [people]} is changed in
## place; returns the figures left.
static func fewest_kinds(by_kind: Dictionary, most: int) -> Array:
	var kinds: Array = by_kind.keys()
	kinds.sort_custom(func(a, b): return by_kind[a].size() > by_kind[b].size() or (by_kind[a].size() == by_kind[b].size() and a < b))
	while kinds.size() > most:
		var gone: String = kinds.pop_back()
		var into: String = kinds[0]
		for kept: String in kinds:
			if kept.begins_with("woman") == gone.begins_with("woman"):
				into = kept
				break
		by_kind[into].append_array(by_kind[gone])
		by_kind.erase(gone)
	return kinds

## One figure's people on one coach, as children of `parent`: MultiMeshes of that figure at
## its levels of detail, filled as one buffer. `people` [{pose: Transform3D (feet, facing -Z),
## seed, rank, holds}] are sorted here by rank, so the first n are the ones a share shows.
## `style`: 0 people at doors (the mid figure to DOOR_MID_END, the low one beyond), 1 faces at
## windows (the low figure only), 2 crew (mid to MID_END, low beyond), 3 the pieces of faces at windows, near by only. The finer level of
## doors and windows (the full figure, the mid one) is added by finer() when the camera
## comes near: most coaches never need it, and every MultiMesh made is a dozen calls to the
## renderer.
## Returns the set: {mms, nodes, ranks, buffer, bounds, kind, parent, style, begin, finer}.
## A person is changed afterwards by sending the buffer again, never by setting one
## instance (the renderer reads a buffer-filled MultiMesh back for that, and the main thread
## waits 5 to 50 ms).
static func batch(parent: Node3D, kind_name: String, people: Array, range_end: float, style: int, range_begin: float = 0.0) -> Dictionary:
	var asked := Time.get_ticks_usec()
	var figure: Dictionary = Figures.figure(kind_name); var fresh := not kind_name.begins_with("pax_")
	if Time.get_ticks_usec() - asked > 3000: first_loads += 1    # it was read from disk just now
	people.sort_custom(func(a, b): return a.rank < b.rank)
	var buffer := PackedFloat32Array()
	buffer.resize(people.size() * 16)
	var asset: Transform3D = figure.pose
	for n in people.size():
		var p: Dictionary = people[n]
		var t: Transform3D = (p.pose as Transform3D) * asset
		# (The old figures raise an arm to the rail, the new ones stand with it there: their pose set is in g.)
		var c := Figures.custom(float(p.seed), 0.0, 0.0, float(p.get("phase", 0.0)), 1.0, false, int(p.get("holds", 0)) if not fresh else 0, int(p.get("talks", 0)))
		if fresh: c.g = float(p.get("g", 0.0))
		var o := n * 16
		buffer[o] = t.basis.x.x; buffer[o + 1] = t.basis.y.x; buffer[o + 2] = t.basis.z.x; buffer[o + 3] = t.origin.x
		buffer[o + 4] = t.basis.x.y; buffer[o + 5] = t.basis.y.y; buffer[o + 6] = t.basis.z.y; buffer[o + 7] = t.origin.y
		buffer[o + 8] = t.basis.x.z; buffer[o + 9] = t.basis.y.z; buffer[o + 10] = t.basis.z.z; buffer[o + 11] = t.origin.z
		buffer[o + 12] = c.r; buffer[o + 13] = c.g; buffer[o + 14] = c.b; buffer[o + 15] = c.a
	var bounds := AABB((people[0].pose as Transform3D).origin, Vector3.ZERO)
	for p: Dictionary in people: bounds = bounds.expand((p.pose as Transform3D).origin)
	bounds = bounds.grow(1.0)
	bounds.size.y += 1.0
	var set_ := {mms = [], nodes = [], ranks = people.map(func(q): return q.rank), buffer = buffer, bounds = bounds, kind = kind_name,
		parent = parent, style = style, begin = range_begin, finer = false, shown = -1}
	if fresh and _near_only(kind_name, figure): _level(set_, 1, range_begin, FRESH_MID); return set_
	if fresh:
		match style:
			0:
				_level(set_, 2, range_begin, FRESH_LOW)
				_level(set_, 3, FRESH_LOW, range_end)
			1: _level(set_, 3, range_begin, range_end)
			3: pass   # (from far off they are drawn in one piece, a set of its own)
			_:
				_level(set_, 1, range_begin, FRESH_MID)
				_level(set_, 2, FRESH_MID, FRESH_LOW)
				_level(set_, 3, FRESH_LOW, range_end)
		return set_
	match style:
		0:
			_level(set_, 1, range_begin, DOOR_MID_END)
			_level(set_, 2, DOOR_MID_END, range_end)
		1: _level(set_, 2, range_begin, range_end)
		_:
			_level(set_, 1, range_begin, MID_END)
			_level(set_, 2, MID_END, range_end)
	return set_

## Loose hair and what somebody holds are for whoever is close: one level, no farther.
static func _near_only(kind_name: String, figure: Dictionary) -> bool: return figure.has("last") or kind_name.begins_with("thing_")

## One level of detail of a set, drawn from `begin` to `end` metres.
static func _level(set_: Dictionary, lod: int, begin: float, end: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var figure: Dictionary = Figures.figure(set_.kind); var meshes: Array = figure.meshes
	mm.mesh = meshes[mini(lod, meshes.size() - 1)]
	mm.instance_count = (set_.ranks as Array).size()
	mm.buffer = set_.buffer
	mm.custom_aabb = set_.bounds
	if int(set_.shown) >= 0: mm.visible_instance_count = int(set_.shown)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	if not str(set_.kind).begins_with("pax_"): node.material_override = figure.material     # (their meshes have none)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers |= 2    # the coach's ceiling lamps light them too
	node.visibility_range_begin = begin
	node.visibility_range_end = end
	# (A margin between levels of detail only: the crew's own near limit, the driver's seat, is exact.)
	# The levels overlap by up to 1 m (scenery_lod.gd JOINT): with a gap there, somebody first seen from
	# just that far had no level drawn.
	if begin > float(set_.begin): _begins_at(node, begin)
	var last := 3 if not str(set_.kind).begins_with("pax_") else 2
	if lod < last: node.visibility_range_end = end + JOINT
	node.visibility_range_end_margin = JOINT if lod < last else 6.0
	(set_.parent as Node3D).add_child(node)
	(set_.mms as Array).append(mm)
	(set_.nodes as Array).append(node)

## The finer level of a set of door people (the full figure, to FULL_END) or of window faces
## (the mid figure, to MID_END), once: for a coach the camera has come near.
static func finer(set_: Dictionary) -> void:
	if set_.finer or int(set_.style) == 2 or not is_instance_valid(set_.parent): return
	set_.finer = true
	if not str(set_.kind).begins_with("pax_"):
		if _near_only(set_.kind, Figures.figure(set_.kind)): return
		# (Four levels, as the riding crowd has them: LOD_NEAR_NEW, LOD_MID_NEW.)
		var first: MultiMeshInstance3D = set_.nodes[0] if int(set_.style) != 3 else null
		if str(set_.kind).begins_with("whole_"): _begins_at(first, FRESH_FACES); return
		var meshes: Array = Figures.figure(set_.kind).meshes; var near := float(set_.begin)
		if int(set_.style) == 0:
			# (An outfit's first two levels are one mesh: no batch of its own for the first.)
			if meshes[0] != meshes[1]: _level(set_, 0, near, Figures.LOD_NEAR_NEW); near = Figures.LOD_NEAR_NEW
			_level(set_, 1, near, FRESH_MID); _begins_at(first, FRESH_MID)
		else:
			_level(set_, 1, float(set_.begin), FRESH_MID); _level(set_, 2, FRESH_MID, FRESH_FACES)
			if first != null: _begins_at(first, FRESH_FACES)
		return
	var limit := FULL_END if int(set_.style) == 0 else MID_END
	_level(set_, 0 if int(set_.style) == 0 else 1, float(set_.begin), limit)
	# The level that was the nearest starts where the new one ends.
	var coarser: MultiMeshInstance3D = set_.nodes[0]
	_begins_at(coarser, limit)

const JOINT := preload("res://game/scenery_lod.gd").JOINT
static func _begins_at(node: GeometryInstance3D, begin: float) -> void:
	node.visibility_range_begin = begin - JOINT
	node.visibility_range_begin_margin = JOINT

## The first `count` people of a set are drawn (they are sorted by rank).
static func show_count(set_: Dictionary, count: int) -> void:
	if count == int(set_.shown): return
	set_.shown = count
	for mm: MultiMesh in set_.mms: mm.visible_instance_count = count


## One for the whole game: every train view registers here. Ten times a second it looks at a
## slice of the vehicles near the camera (who needs people, whose doors change); the people
## themselves are made one small batch a frame from a queue, so a train coming into view
## never costs a frame more than one batch.
class Manager extends Node:
	const Life := preload("res://game/train_life.gd")
	const Pax := preload("res://sim/passenger_service.gd")
	## Up to this many vehicles are looked at in a tick, continuing where the last stopped.
	const CARS_A_TICK := 16
	const TICK_USEC := 450
	## Microseconds a frame for making batches of figures (a batch is about 170).
	const BATCH_USEC := 350
	## A coach shows the faces of at most this many different figures at its windows.
	const WINDOW_KINDS := 3
	## And those at the doors of one side at most this many outfits and heads.
	const DOOR_KINDS := 4
	## The faces at a coach's windows are made when it is within this (squared) distance.
	const WINDOWS_WITHIN := (Life.WINDOW_RANGE + 20.0) * (Life.WINDOW_RANGE + 20.0)
	## The finer figures are made for a coach within these (squared) distances: a coach is 24 m
	## long, and the full figure is drawn to FULL_END, the mid one at windows to MID_END.
	const FINER_DOORS := (Life.FULL_END + 20.0) * (Life.FULL_END + 20.0)
	const FINER_WINDOWS := (Life.MID_END + 18.0) * (Life.MID_END + 18.0)
	## For tools/look_train_life.gd (--arriving): every train as if at a platform on this side.
	var force_station := 0
	var views := []          # [{view, rigs: Array (one per car, null or Dictionary), built, ...}]
	## Batches waiting to be made: [parent node, figure, people, range, (unused), sets to add it to,
	## kind (0 people at doors, 1 faces at windows, 2 crew, 3 the guard), near limit]; or
	## [node, "#bags", items] and [node, "#finer", set].
	var jobs := []
	var _wait := 0.0
	var _game = null
	var _game_checked := false
	var _at_view := 0
	var _at_car := 0
	var _world: RailWorld     # for the clock
	var _door_share := 1.0
	var _window_share := 1.0
	var _asleep := 0.0
	var _now := 0
	## What one tick may still do of the dearer things: door groups planned and windows
	## seated (two), doors opened or shut (six coaches). The rest waits for the next round.
	var _makes_left := 0
	var _moves_left := 0
	# Statistics (TRAIN_GAME_LIFE_STATS=1): since the last report.
	var _frames := 0
	var _spent := 0
	var _worst := 0
	var _worst_tick := 0
	var _worst_job := 0
	var _job_us := 0
	var _jobs_done := 0
	var _reported := 0
	var builds := 0

	func _ready() -> void:
		# The props' meshes and shaders, made while the journey loads and not on a train's first tick.
		Life.Props.warm()
		Life.doors_of("")     # reads data/interiors/exterior_doors.json
		Life.Luggage.prepare()

	func add(view) -> void:
		views.append({view = view, rigs = [], built = 0, lead = -1, shape = -1, tail = -1, guard_car = -1, guard_end = 0, station = 0, through_until = 0, left = 0, away_since = 0, platform_here = 0, sentinel = null, sentinel_last = Vector2(INF, INF)})

	func _process(delta: float) -> void:
		_wait += delta
		_frames += 1
		var ticking := _wait >= Life.TICK
		if not ticking and jobs.is_empty() and _watched.is_empty() and _again.is_empty(): return
		var began := Time.get_ticks_usec()
		_watch_doors()
		var loads: int = Life.first_loads
		if ticking:
			_wait = 0.0
			tick()
			if Life.stats: _worst_tick = maxi(_worst_tick, Time.get_ticks_usec() - began)
		# Batches of figures from the queue: one on a frame that ticked (none after a long tick),
		# otherwise as many as fit in BATCH_USEC (two or three), so a slow frame rate does not
		# slow the peopling of a train.
		var batch_until := Time.get_ticks_usec() + (0 if ticking else BATCH_USEC)
		var room: bool = not ticking or Time.get_ticks_usec() - began < TICK_USEC
		while room and not jobs.is_empty():
			var job_began := Time.get_ticks_usec()
			var job: Array = jobs.pop_front()
			if is_instance_valid(job[0]) and job[1] == "#bags":
				Life.Luggage.build(job[0], job[2])
			elif is_instance_valid(job[0]) and job[1] == "#finer":
				Life.finer(job[2])
			elif is_instance_valid(job[0]):
				var set_: Dictionary = Life.batch(job[0], job[1], job[2], job[3], 0 if int(job[6]) == 3 else int(job[6]), float(job[7]) if job.size() > 7 else 0.0)
				(job[5] as Array).append(set_)
				_show_share([set_], _door_share if job[6] == 0 else (_window_share if job[6] == 1 else 1.0))
				if Life.stats:
					var job_took := Time.get_ticks_usec() - job_began
					_job_us += job_took; _jobs_done += 1
					if Life.first_loads == loads: _worst_job = maxi(_worst_job, job_took)
			if Time.get_ticks_usec() >= batch_until: break
		var took := Time.get_ticks_usec() - began
		_spent += took
		# (A frame that loaded a figure for the first time is the crowd's load moved here: not counted as ours.)
		if Life.first_loads == loads: _worst = maxi(_worst, took)
		if Life.stats and Time.get_ticks_msec() - _reported > 10000:
			_reported = Time.get_ticks_msec()
			print("TRAINLIFE main thread: %.4f ms a frame average, worst frame %.3f ms (worst tick %.3f, worst batch %.3f, average batch %.3f ms of %d); %d frames, %d coaches peopled so far, %d trains, %d batches waiting, %d figures first loaded here" % [
				_spent * .001 / maxi(_frames, 1), _worst * .001, _worst_tick * .001, _worst_job * .001, _job_us * .001 / maxi(_jobs_done, 1), _jobs_done, _frames, builds, views.size(), jobs.size(), Life.first_loads])
			_frames = 0; _spent = 0; _worst = 0; _worst_tick = 0; _worst_job = 0; _job_us = 0; _jobs_done = 0

	## The riding crowd tells every coach's doors the simulation's side and opening each frame
	## (game/passenger_crowd.gd); the portal applies it when it changes, and that writes shut
	## doors over the ones held open here. One coach of each train with held doors is watched
	## every frame; when its portal's record moves, the train's held doors are opened again,
	## four coaches a frame, before anybody sees them shut.
	var _watched := []      # entries with a door held: {sentinel: portal, sentinel_last}
	var _again := []        # [rig, portal] to open again
	func _watch_doors() -> void:
		var n := _watched.size()
		var i := 0
		while i < n:
			var entry: Dictionary = _watched[i]
			var portal = entry.sentinel
			if portal == null or entry.built <= 0:
				entry.sentinel = null
				_watched.remove_at(i)
				n -= 1
				continue
			i += 1
			var last: Vector2 = portal.last
			if last == entry.sentinel_last: continue
			entry.sentinel_last = last
			if last.y > .001: continue      # the simulation is opening them itself: the tick lets go
			for c in entry.rigs.size():
				var rig = entry.rigs[c]
				if rig != null and rig.held and rig.group != null: _again.append([rig, entry.view.passenger_portals[c], entry.view.cars[c]])
		var done := 0
		while done < 4 and not _again.is_empty():
			var item: Array = _again.pop_back()
			var rig: Dictionary = item[0]
			if rig.held and rig.group != null and is_instance_valid(rig.node):
				var last: Vector2 = item[1].last
				if last.y <= .001:
					Life.hold_doors(item[1], rig.group.side, rig.group.doors, item[2])
					rig.seen = last
			done += 1

	func _game_scene():
		if not _game_checked:
			_game_checked = true
			var scene := get_tree().current_scene
			if scene != null and scene.get("train_views") != null and scene.get("cam") != null: _game = scene
		return _game

	func tick() -> void:
		var camera := get_viewport().get_camera_3d()
		if camera == null or views.is_empty(): return
		var eye := camera.global_position
		var game = _game_scene()
		var night: float = Life.NightLights._night
		var rain: float = Life.WeatherState.rain
		var late: float = Life.late_hours(_world.clock_seconds()) if _world != null else 0.0
		_door_share = snappedf(Life.share("door", night, rain, late), .05)
		_window_share = snappedf(Life.share("window", night, rain, late), .05)
		# Berth coaches put their lights out for the night; a blue night lamp is left.
		_asleep = snappedf(late, .1)
		var now := Time.get_ticks_msec()
		_now = now
		_makes_left = 2
		_moves_left = 6
		var best = null
		var best_car := -1
		var best_distance := Life.BUILD_RANGE * Life.BUILD_RANGE
		var free_range := Life.FREE_RANGE * Life.FREE_RANGE
		var crowd_reach := (Life.Policy.EXTERIOR_INTERIOR_RANGE + 4.0) * (Life.Policy.EXTERIOR_INTERIOR_RANGE + 4.0)
		var budget := CARS_A_TICK
		var looked := 0
		# A tick that has taken TICK_USEC goes on next time from where it stopped (the first
		# meeting with a model, whose doorway meshes are looked for, is the dear one).
		var began := Time.get_ticks_usec()
		var spent := false
		# With batches still waiting no more are asked for: the queue stays a few frames long.
		var may_make := jobs.size() < 10
		while budget > 0 and looked < views.size() + 1:
			if _at_view >= views.size():
				_at_view = 0; _at_car = 0
			var entry: Dictionary = views[_at_view]
			var view = entry.view
			if view == null or view.cars.is_empty() or not is_instance_valid(view.cars[0]):
				entry.built = 0
				entry.rigs = []
				views.remove_at(_at_view)
				_at_car = 0
				if views.is_empty(): return
				continue
			var cars: Array = view.cars
			var head: Node3D = cars[0]
			var t: Train = view.train
			if _at_car == 0:
				looked += 1
				budget -= 1
				if looked == 1:
					# The world this journey runs in (another after a return to Home): its clock, its stations.
					var world: RailWorld = view._world()
					if world != _world:
						_world = world
						_roads_read = false
						_road_sides = {}
				var reach: float = Life.FREE_RANGE + t.length + 30.0
				if not head.visible or not head.is_inside_tree() or head.global_position.distance_squared_to(eye) > reach * reach:
					if entry.built > 0: _free_all(entry)
					_at_view += 1
					continue
				if entry.rigs.size() != cars.size(): entry.rigs.resize(cars.size())
				# The vehicle that leads and the one that trails, as drawn (the view's own record of
				# its tail): when they change (a change of ends, a run-round) the crew and the
				# guard move, and every vehicle faces the other way.
				var lead: int = cars.size() - 1 if t.cab_end == 2 else 0
				var shape: int = lead * 1000 + int(view.tail_shown[0]) * 4 + int(view.tail_shown[1]) + 1
				if entry.shape != shape:
					if entry.built > 0: _free_all(entry)
					entry.shape = shape
					entry.lead = lead
					_find_guard(entry)
				entry.station = force_station if force_station != 0 else _station_sign(entry)
				# Running through a station: flags are shown until the tail is clear of it.
				var on_road: bool = not t.path.is_empty() and _roads(view).has(t.path[0].edge)
				if entry.station == 0 and t.speed > 3.0 and on_road:
					entry.through_until = now + int((t.length / t.speed + 4.0) * 1000.0)
				# The side a platform is on where the head stands (nobody sits on the steps over one).
				entry.platform_here = int(_roads(view)[t.path[0].edge]) * int(t.path[0].dir) if on_road else 0
			var rigs: Array = entry.rigs
			if rigs.size() != cars.size():
				_at_view += 1; _at_car = 0
				continue
			# What every vehicle of this train shares this tick.
			var p: Dictionary = t.passengers
			var speed: float = absf(t.speed)
			var station: int = entry.station
			var through: bool = now < int(entry.through_until)
			# Nobody at the doors while the simulation has them open at a platform, nor on a train
			# that has finished its service (empty stock to the depot).
			# In a journey a train the simulation has given no passengers is empty too (a rake coming
			# from the depot to its platform); only a tool's trains are peopled without them.
			var empty: bool = t.service_complete or t.completed_timetable != null or (game != null and p.is_empty())
			var doors_busy: bool = (not p.is_empty() and speed < .3 and str(p.phase) in Pax.DOOR_PHASES) or empty
			var revision: int = int(p.get("revision", 0))
			var lit: int = view._lit_car if view._interior_light != null and view._interior_light.visible else -100
			var own := false
			var occupied := -100
			var mode := 0
			var blending := false
			var crowd: bool = game != null and not p.is_empty()
			var walking := false
			var detail := 1.0
			if crowd:
				mode = game.cam.mode
				blending = game.cam._blend < 1.0
				own = t.id == (game.own_train_id() if game.has_method("own_train_id") else game.train.id)
				if own:
					occupied = Life.Policy.occupied_car(game)
					walking = mode == Life.Policy.WALKING or (game.get("walker") != null and game.walker.active and not game.walker.platform.outside)
				if game.get("graphics_options") != null: detail = game.graphics_options.values.train_detail
			var c := _at_car
			var last := mini(cars.size(), c + budget)
			while c < last:
				var d: float = (cars[c] as Node3D).global_position.distance_squared_to(eye)
				var rig = rigs[c]
				if rig == null:
					if d < best_distance:
						best_distance = d; best = entry; best_car = c
				elif d > free_range:
					_free_rig(entry, c)
				else:
					# (The crowd draws seats only near the camera, or in the train the player rides.)
					var crowd_draws: bool = crowd and (own or d < crowd_reach * detail * detail) and Life.Policy.seated_allowed(mode, own, c, occupied, sqrt(d) / detail + 1.5, blending)
					# The coach the player walks in: its doors are his own to stand at.
					var alone: bool = walking and c == occupied
					_update_rig(entry, c, rig, d, station, speed, doors_busy, through, crowd_draws, night, lit, may_make, revision, empty, alone)
				c += 1
				if Time.get_ticks_usec() - began > TICK_USEC:
					spent = true
					break
			budget -= c - _at_car
			if c >= cars.size():
				_at_view += 1; _at_car = 0
			else:
				_at_car = c
			if spent: break
		if best != null and may_make and not spent: _build(best, best_car)

	## The platform side this train's doors are about, as a sign to multiply by a vehicle's
	## direction (view._direction) for its own side; 0 when it is away from any platform.
	## Drawing in (the AI's station approach), the side of the platform it is booked into;
	## standing with doors open and leaving (under STATION_SPEED), the side they opened on.
	func _station_sign(entry: Dictionary) -> int:
		var t: Train = entry.view.train
		var p: Dictionary = t.passengers
		if p.is_empty() or t.path.is_empty(): return 0
		var phase := str(p.phase)
		if phase in Pax.DOOR_PHASES or (phase == "ready" and t.speed < .3 and t.path[0].edge == p.road):
			entry.left = int(p.side) * int(t.path[0].dir)
			return entry.left
		if not t.station_approach.is_empty() and t.timetable != null and t.timetable.index < t.timetable.stops.size():
			var stop: Dictionary = t.timetable.stops[t.timetable.index]
			return int(_roads(entry.view).get(str(stop.get("block", "")), 0)) * int(stop.get("direction", 1))
		# Leaving: the side it stood at, until it is away.
		if int(entry.left) != 0:
			if t.speed < Life.STATION_SPEED and phase == "ready": return entry.left
			entry.left = 0
			entry.away_since = Time.get_ticks_msec()
		return 0

	## Every station road -> the side its platform is on (0: none), from the world's stations; once.
	var _road_sides := {}
	var _roads_read := false
	func _roads(view) -> Dictionary:
		if not _roads_read:
			var world = view._world()
			if world == null: return _road_sides
			_roads_read = true
			for st: Dictionary in world.stations:
				var details: Dictionary = st.get("platform_details", {})
				for road: String in st.get("platform_tracks", []):
					var detail: Dictionary = details.get(road, {})
					_road_sides[road] = int(detail.get("platform_side", 0)) if float(detail.get("platform_width", 0)) > 0.0 else 0
		return _road_sides

	## The vehicle the guard rides: the last one, or the one before it when the last has no
	## door a guard can stand at (a generator van, a trailing locomotive). None on a unit or a
	## Vande Bharat (their guard sits in the rear cab) or a train without coaches.
	func _find_guard(entry: Dictionary) -> void:
		var view = entry.view
		var tail: Array = view.tail_end_shown()
		entry.tail = int(tail[0])
		entry.guard_car = -1
		entry.guard_end = 0
		var count: int = view.cars.size()
		var inward: int = int(tail[0]) - 1 if int(tail[0]) == count - 1 else int(tail[0]) + 1
		for c: int in [int(tail[0]), inward]:
			if c < 0 or c >= count or c == int(entry.lead): continue
			var model: String = view.formation[c].model
			var cls: String = Life.coach_class(model)
			if cls == "loco": continue
			if cls in ["sealed", "unit"]:
				# A unit or a Vande Bharat: the guard sits in its rear cab. An observation car: next coach.
				if not view.specs[c].eyes.is_empty(): return
				continue
			if view.specs[c].passengers.is_empty() or Life.doors_of(model).is_empty(): continue
			entry.guard_car = c
			entry.guard_end = 1 if view._direction(c) > 0 else -1
			return

	func _free_all(entry: Dictionary) -> void:
		for c in entry.rigs.size():
			if entry.rigs[c] != null: _free_rig(entry, c)

	func _free_rig(entry: Dictionary, c: int) -> void:
		var rig: Dictionary = entry.rigs[c]
		if rig.held and rig.group != null:
			var view = entry.view
			if c < view.passenger_portals.size(): Life.release_doors(view.passenger_portals[c], rig.group.side, view.cars[c])
		if is_instance_valid(rig.node): rig.node.queue_free()
		if float(rig.asleep) > 0.0 and c < entry.view.cars.size() and is_instance_valid(entry.view.cars[c]):
			for child in (entry.view.cars[c] as Node3D).get_children():
				if child is Decal: (child as Decal).modulate = Color(1, 1, 1)
		entry.rigs[c] = null
		entry.built -= 1

	## One vehicle comes into range: a node of its own on the car, the lit saloon, and the
	## batches of its window faces and crew put in the queue. The people at its doors are
	## asked for by _group() when the vehicle is next looked at.
	func _build(entry: Dictionary, c: int) -> void:
		var view = entry.view
		var car: Node3D = view.cars[c]
		var model: String = view.formation[c].model
		var seats: Array = view.specs[c].passengers
		var id: String = view.train.id
		var node := Node3D.new()
		node.name = "TrainLife"
		var rig := {node = node, cls = Life.coach_class(model), groups = {}, group = null, key = 99, held = false, windows = [], window_node = null,
			door_share = -1.0, window_share = -1.0, crowd = false, glow = null, glowing = false, seen = Vector2(INF, INF), cab_flag = null, smoke = null, smoke_kind = "", smoke_level = -1.0,
			run_side = Life.running_side(id, c), dir = 1 if view._direction(c) > 0 else -1, revision = 0, window_people = -1, bare = false, window_finer = false, sleeps = Life.sleeps(model), asleep = 0.0,
			settle_ms = 10000 + int(110000.0 * Life.rnd(Life.train_key(id), c, 401))}
		# ---- at the windows
		if not Life.window_seats(id, c, seats).is_empty():
			var window_node := Node3D.new()
			window_node.name = "Windows"
			node.add_child(window_node)
			rig.window_node = window_node
			rig.revision = -1      # seated when the coach is near enough for faces to show (_update_rig)
		# ---- the lit saloon behind them at night
		if not seats.is_empty():
			rig.glow = Life.Props.saloon_glow(node, model, seats, Life.door_floor(model), "ac" if rig.cls in ["ac", "sealed"] else "open",
				Life.doors_of(model).map(func(door): return door.z) if rig.cls in ["open", "ac", "unit"] else [], float(view.formation[c].pitch) * .5)
		# ---- the exhaust of a diesel
		if Life.Props.EXHAUSTS.has(model):
			rig.smoke = Life.Props.exhaust(node, model)
			rig.smoke_kind = str(Life.Props.EXHAUSTS[model][1])
		# ---- the crew, in the cab that leads
		var lead: int = entry.lead
		var eyes: Array = view.specs[c].eyes
		if c == lead and not eyes.is_empty():
			var opposite: bool = view._direction(c) < 0
			var eye: Vector3 = preload("res://game/cab/classes.gd").eye(model, eyes, opposite)
			var facing := 1.0 if opposite else -1.0
			var crew: Array = Life.crew_seats(id, eye, facing)
			_seat_crew(node, "Crew", crew)
			# The assistant's flag, out of the window on his side (the driver's own on a single seat).
			var mate: Vector3 = (crew[-1].pose as Transform3D).origin
			var out_side := signf(mate.x) if absf(mate.x) > .3 else 1.0
			var half: float = absf(float(view.specs[c].bounds[1][0])) if view.specs[c].has("bounds") else 1.6
			rig.cab_flag = Life.Props.cab_flag(node, Vector3(out_side * (half + .12), eye.y - .28, mate.z + facing * .2), out_side, facing)
		# ---- a unit's guard, in the cab that trails
		if c == int(entry.tail) and c != lead and not eyes.is_empty() and not seats.is_empty():
			var g: Array = eyes[0].position
			_seat_crew(node, "RearCab", Life.crew_seats(id + "g", Vector3(g[0], g[1], g[2]), -1.0).slice(0, 1))
		car.add_child(node)
		entry.rigs[c] = rig
		entry.built += 1
		builds += 1

	## The faces at a coach's windows, into the queue: who sits in each window seat now (the
	## simulation's passengers, when the train has them). Asked again after each station call,
	## where people got on and off, once the coach is too far for the riding crowd to draw;
	## nothing is made again when the same people still sit at the windows.
	func _seat_windows(view, c: int, rig: Dictionary) -> void:
		var seats: Array = view.specs[c].passengers
		var id: String = view.train.id
		var p: Dictionary = view.train.passengers
		rig.revision = int(p.get("revision", 0))
		var taken: Array = p.cars[c].seats if not p.is_empty() and c < p.cars.size() else []
		var ids: Array = p.cars[c].ids if not taken.is_empty() else []
		var key: int = Life.train_key(id)
		var by_kind := {}
		var new_ones := []; var held := {}; var model: String = view.formation[c].model
		var signature := 17
		for s: Dictionary in Life.window_seats(id, c, seats):
			var seat: int = s.seat
			var who := -1
			if not taken.is_empty():
				if seat >= taken.size() or taken[seat] < 0: continue
				who = ids[seat]
			else:
				# No passengers in the simulation (a tool, a train not in service): two seats in three.
				if Life.rnd(key, c * 59 + 3, seat) > .66: continue
				who = key % 100000 + c * 131 + seat
			var kind: String = Life.Figures.rider(who)
			var marker: Dictionary = seats[seat]
			var pose := Transform3D(Basis.looking_at(Vector3(marker.forward[0], 0, marker.forward[2]).normalized()), Vector3(marker.position[0], marker.position[1], marker.position[2]))
			# (On the cushion itself, and nobody where the coach has no seat; the old ones only where the marks are not at the benches.)
			var parts: Array = Life.Figures.parts(kind, who, true); var sits := {}
			if parts.size() > 1: sits = Life.Figures.People.sitting(who, parts, model, seat)
			else:
				var fit: Dictionary = Life.Figures.People.Motion.seat(model, seat)
				sits = {none = fit.has("none"), place = fit.place if fit.get("moved", false) else Transform3D.IDENTITY}
			if sits.none: continue
			signature = (signature * 31 + seat * 7919 + who) & 0x3FFFFFFFFFFF
			var person := {pose = pose * (sits.place as Transform3D), seed = Life.Figures.seed_of(who), rank = s.rank, id = who, kind = kind}
			if parts.size() > 1:
				person.g = sits.g; new_ones.append(person)
				# (Their hands are where a phone or a paper is.)
				if sits.thing != "":
					if not held.has(sits.thing): held[sits.thing] = []
					held[sits.thing].append(person)
				continue
			if not by_kind.has(kind): by_kind[kind] = []
			by_kind[kind].append(person)
		if signature == int(rig.window_people): return
		var asked_before: bool = int(rig.window_people) != -1
		rig.window_people = signature
		if asked_before:
			# A node of their own each time: batches still waiting for the old one are dropped with it.
			var fresh := Node3D.new()
			fresh.name = "Windows"
			fresh.visible = rig.window_node.visible
			rig.window_node.queue_free()
			rig.node.add_child(fresh)
			rig.window_node = fresh
		rig.windows = []
		rig.window_finer = false
		for kind: String in Life.fewest_kinds(by_kind, WINDOW_KINDS):
			jobs.append([rig.window_node, Life.Figures.kind(kind, true), by_kind[kind], Life.WINDOW_RANGE, false, rig.windows, 1])
		new_ones.sort_custom(func(a, b): return a.rank < b.rank)
		var whole := {}
		var pieces: Dictionary = Life.by_piece(new_ones, true, WINDOW_KINDS, WINDOW_KINDS + 1, whole)
		var alone: bool = whole.has("")   # (somebody there is no such mesh for: the pieces do for all of them)
		if not alone: for name: String in whole: jobs.append([rig.window_node, name, whole[name], Life.WINDOW_RANGE, false, rig.windows, 1])
		for name: String in pieces: jobs.append([rig.window_node, name, pieces[name], Life.WINDOW_RANGE, false, rig.windows, 1 if alone else 3])
		for name: String in held: jobs.append([rig.window_node, name, held[name], Life.WINDOW_RANGE, false, rig.windows, 1])

	## Seated figures in a cab. Hidden from inside the cab (the driver's and the assistant's
	## seats, the view from behind them, a head out of either window): the visibility range is
	## measured from their node, put between them at head height.
	func _seat_crew(node: Node3D, label: String, crew: Array) -> void:
		var crew_node := Node3D.new()
		crew_node.name = label
		var middle := Vector3.ZERO
		for m: Dictionary in crew: middle += (m.pose as Transform3D).origin
		crew_node.position = middle / crew.size() + Vector3(0, 1.05, 0)
		var people := []
		for m: Dictionary in crew:
			people.append({pose = Transform3D((m.pose as Transform3D).basis, (m.pose as Transform3D).origin - crew_node.position), seed = m.seed, rank = 0.0})
		node.add_child(crew_node)
		var uniforms := people.map(func(p): return Life.Figures.People.crew("pilot", int(float(p.seed) * 9973.0), true))
		if not uniforms[0].is_empty():
			for i in people.size(): people[i].pieces = uniforms[i].pieces; people[i].seed = uniforms[i].seed; people[i].kind = "pilot"
			var pieces: Dictionary = Life.by_piece(people, true, 2, 2)
			for name: String in pieces: jobs.append([crew_node, name, pieces[name], Life.CREW_RANGE, false, [], 2, Life.CAB_NEAR])
			return
		jobs.append([crew_node, "pax_seated_man_trousers", people, Life.CREW_RANGE, false, [], 2, Life.CAB_NEAR])

	## The people at the doors of one side: asked for the first time that side is wanted.
	## `arriving`: the fuller doors of a train at, into or out of a platform.
	func _group(entry: Dictionary, c: int, rig: Dictionary, side: int, arriving: bool) -> Dictionary:
		var key := side * 2 + int(arriving)
		if rig.groups.has(key): return rig.groups[key]
		var view = entry.view
		# Which jamb each hinged leaf stands at when open (from the portal's leaves).
		var hinges := {}
		var portal = view.passenger_portals[c] if c < view.passenger_portals.size() else null
		if portal != null:
			for leaf: Dictionary in portal.leaves:
				if str(leaf.kind) == "swing": hinges[roundi(float(portal.positions[leaf.index].point[1]) * 100.0)] = -int(leaf.toward)
		var plan: Dictionary = Life.plan_car(view.train.id, c, view.formation[c].model, view.specs[c].passengers, -view._direction(c),
			int(entry.guard_end) if c == int(entry.guard_car) else 0, side, arriving, hinges)
		# (`first`: the lowest rank at these doors; when even that one is not out, in rain or late
		# at night, the doors are not held open for nobody.)
		var first := 2.0
		for who: Dictionary in plan.standers: first = minf(first, who.rank)
		if not plan.guard.is_empty(): first = 0.0
		var group := {side = int(plan.side), doors = plan.doors, node = null, sets = [], steps = null, guard = null, first = first, inside = null, finer = false}
		if not plan.inside.is_empty():
			var inside_node := Node3D.new()
			inside_node.name = "Inside%d" % key
			inside_node.visible = false
			group.inside = inside_node
			_queue_by_kind(inside_node, plan.inside, false, group.sets)
			rig.node.add_child(inside_node)
		if not plan.standers.is_empty() or not plan.guard.is_empty() or not plan.steps.is_empty():
			var door_node := Node3D.new()
			door_node.name = "Doors%d" % key
			door_node.visible = false
			group.node = door_node
			_queue_by_kind(door_node, plan.standers, false, group.sets)
			if not plan.steps.is_empty():
				var step_node := Node3D.new()
				step_node.name = "Steps"
				step_node.visible = false
				door_node.add_child(step_node)
				group.steps = step_node
				_queue_by_kind(step_node, plan.steps, true, group.sets)
			if not plan.guard.is_empty(): group.guard = Life.Props.guard(door_node, plan.guard, jobs)
			if not plan.bags.is_empty():
				# One mesh for the coach's bags (platform_luggage.gd bakes by 24 m cells of x and z:
				# the node is put a cell's corner away so the whole coach falls in one).
				var bag_node := Node3D.new()
				bag_node.name = "Bags"
				bag_node.position = Vector3(-6, 0, -12)
				door_node.add_child(bag_node)
				var items := []
				for b: Dictionary in plan.bags:
					if float(b.rank) <= _door_share: items.append([Transform3D((b.pose as Transform3D).basis, (b.pose as Transform3D).origin - bag_node.position), b.bag, false])
				if not items.is_empty(): jobs.append([bag_node, "#bags", items])
			rig.node.add_child(door_node)
		rig.groups[key] = group
		return group

	func _queue_by_kind(parent: Node3D, people: Array, seated: bool, sets: Array) -> void:
		var pieces: Dictionary = Life.by_piece(people, seated, DOOR_KINDS, DOOR_KINDS)
		for name: String in pieces: jobs.append([parent, name, pieces[name], Life.DOOR_RANGE, true, sets, 0])

	## Brings one vehicle's people up to date.
	func _update_rig(entry: Dictionary, c: int, rig: Dictionary, d: float, station: int, speed: float, doors_busy: bool, through: bool, crowd_draws: bool, night: float, lit: int, may_make: bool, revision: int, empty: bool, alone: bool) -> void:
		# ---- doors: held open while the train is away from a platform stop
		if rig.cls != "loco":
			var side: int = station * int(rig.dir) if station != 0 else int(rig.run_side)
			var key := side * 2 + (1 if station != 0 else 0)
			var group = rig.group
			var view = entry.view
			var portal = view.passenger_portals[c] if c < view.passenger_portals.size() else null
			if key != rig.key:
				# Another side or another mood: at once when it is for a platform, or nothing is
				# open yet. Back to the running side where nobody can see the change, or else
				# coach by coach over the two minutes after the station (somebody shuts a door,
				# somebody opens another).
				if (group == null or station != 0 or d > (Life.DOOR_RANGE + 12.0) * (Life.DOOR_RANGE + 12.0) or _now - int(entry.away_since) > int(rig.settle_ms)) and (rig.groups.has(key) or (may_make and _makes_left > 0)) and (not rig.held or _moves_left > 0):
					if not rig.groups.has(key): _makes_left -= 1
					if rig.held: _moves_left -= 1
					if group != null:
						if rig.held: Life.release_doors(portal, group.side, view.cars[c])
						if group.node != null: group.node.visible = false
						if group.inside != null: group.inside.visible = false
						rig.held = false
					group = _group(entry, c, rig, side, station != 0)
					rig.group = group
					rig.key = key
					rig.door_share = -1.0
			if group != null and _door_share != rig.door_share:
				rig.door_share = _door_share
				_show_share(group.sets, _door_share)
			if group != null and not group.finer and d < FINER_DOORS and jobs.is_empty():
				# The camera has come near: the full figures (asked once the queue is empty, so every set is there).
				group.finer = true
				for set_: Dictionary in group.sets: jobs.append([set_.parent, "#finer", set_])
				if group.guard != null:
					for set_: Dictionary in group.guard.sets: jobs.append([set_.parent, "#finer", set_])
			if group != null and group.inside != null:
				var looking: bool = not doors_busy and not alone
				if looking != group.inside.visible: group.inside.visible = looking
			if group != null and group.side != 0:
				var last: Vector2 = portal.last if portal != null else Vector2(INF, INF)
				var want: bool = float(group.first) <= _door_share and not doors_busy and not (last.x != INF and last.y > .001)
				if want != rig.held and _moves_left > 0:
					_moves_left -= 1
					rig.held = want
					if want:
						Life.hold_doors(portal, group.side, group.doors, view.cars[c])
						if entry.sentinel == null and portal != null and not portal.meshes.is_empty():
							entry.sentinel = portal
							entry.sentinel_last = last
							_watched.append(entry)
					else: Life.release_doors(portal, group.side, view.cars[c])
				elif want and last != rig.seen and portal != null and not portal.meshes.is_empty():
					# The simulation wrote its (closed) doors over ours: open them again.
					Life.hold_doors(portal, group.side, group.doors, view.cars[c])
				# (The doors stay open for a player walking in the coach; the people at them step aside.)
				if group.node != null and group.node.visible != (rig.held and not alone): group.node.visible = rig.held and not alone
				rig.seen = last
				if group.steps != null:
					var sitting: bool = speed < Life.STEP_SPEED and night < .6 and int(entry.platform_here) * int(rig.dir) != int(group.side)
					if sitting != group.steps.visible: group.steps.visible = sitting
				# (At a platform with the doors shut he gives the right away before the train moves.)
				if group.guard != null and rig.held: Life.Props.update_guard(group.guard, speed, night, through, station != 0 and speed < .15)
		if rig.smoke != null:
			var level := snappedf(Life.Props.smoke_level(rig.smoke_kind, maxf(float(entry.view.train.controller), 0.0), speed), .1)
			if level != rig.smoke_level:
				rig.smoke_level = level
				rig.smoke.amount_ratio = level
		if rig.cab_flag != null:
			Life.Props.update_cab_flag(rig.cab_flag, (2 if night > .5 else 1) if station == 0 and through else 0)
		# ---- windows: ours where the riding crowd does not draw the seats
		if rig.window_node != null:
			var faces: bool = not crowd_draws and not empty
			if faces != rig.window_node.visible: rig.window_node.visible = faces
			if _window_share != rig.window_share:
				rig.window_share = _window_share
				_show_share(rig.windows, _window_share)
			if not rig.window_finer and not crowd_draws and d < FINER_WINDOWS and jobs.is_empty() and not rig.windows.is_empty():
				# Near, and the riding crowd is not drawing them (the camera is in a cab): the mid figures.
				rig.window_finer = true
				for set_: Dictionary in rig.windows: jobs.append([set_.parent, "#finer", set_])
			if revision != rig.revision and not empty and may_make and _makes_left > 0 and d < WINDOWS_WITHIN and (rig.revision < 0 or (not crowd_draws and speed > 1.0)):
				_makes_left -= 1
				# The first time it is near enough for faces to show, and after each call, where
				# people got on and off: seat the windows.
				_seat_windows(entry.view, c, rig)
		# ---- the lit saloon, where the coach's own lamps are not on (they follow the camera)
		if rig.glow != null:
			var glowing: bool = night > .2 and absi(c - lit) > 2
			if glowing != rig.glowing:
				rig.glowing = glowing
				rig.glow.visible = glowing
			if glowing:
				# The partitions across it, while the coach's own interior is not drawn.
				var bare: bool = c < entry.view.interior_visible.size() and not entry.view.interior_visible[c]
				if bare != rig.bare:
					rig.bare = bare
					(rig.glow.get_child(0) as MeshInstance3D).visible = bare
			if rig.sleeps and _asleep != rig.asleep:
				rig.asleep = _asleep
				rig.glow.set_instance_shader_parameter("asleep", _asleep)
				(rig.glow.get_child(0) as MeshInstance3D).set_instance_shader_parameter("asleep", _asleep)
				# The light its windows throw on the ground (game/train_night_lights.gd window_spill) goes with it.
				var dim := Color(1, 1, 1).lerp(Color(.16, .2, .32), _asleep)
				for child in (entry.view.cars[c] as Node3D).get_children():
					if child is Decal: (child as Decal).modulate = dim

	func _show_share(sets: Array, part: float) -> void:
		for set_: Dictionary in sets:
			var count := 0
			for r: float in set_.ranks:
				if r <= part: count += 1
			Life.show_count(set_, count)
