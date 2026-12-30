extends Node3D
## One station's waiting crowd (game/platform_crowd_plan.gd), drawn with the MPFB figures
## (game/passenger_figures.gd, docs/people.md). The station's builder only lists the people
## (plain data: it may run on a worker thread); the meshes are made on the main thread when
## the camera first comes near.
##
## Hundreds of people stand at a big station, so nobody is drawn with more triangles than
## they can show: each person is put in one of three batches by distance from the camera
## (full mesh, about 2800 triangles, about 700), re-sorted only when the camera has moved
## SORT_STEP metres. Those within the mid distance get the low mesh as their shadow; the
## far ones cast none. One draw per figure and level in use, whatever the head count.
const Figures := preload("res://game/passenger_figures.gd")
const Moves := preload("res://game/platform_crowd_moves.gd")
const Manager := preload("res://game/platform_life_manager.gd")
const Passing := preload("res://game/weather_passing.gd")
const WeatherState := preload("res://game/weather_state.gd")
const WeatherGround := preload("res://game/weather_ground.gd")
const SORT_STEP := 1.5
## Who waits standing, in tenths: Kerala platforms are mostly men in shirt and mundu or
## trousers, women in saris and churidars, with schoolchildren and office-goers among them.
const STANDING := [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 6, 7, 7, 8, 0, 3, 1, 4, 6, 8]
## [figure index into Figures.PEOPLE, seated, Transform3D in this node's space, id]; _ready adds
## [talks (0, or 1 / 2 for the two of a pair), the pair's phase] and turns pairs to each other.
var people: Array = []
var _batches := {}       # figure (numbers) * 4 + level -> Batch
var _numbers := {}       # figure's name -> its number here
var _ways := PackedFloat32Array()   # how each of the new people who sit does so (passenger_people.gd sitting())
var benches := {}        # number of somebody who sits -> the kind of bench, where it is known (platform_settled.gd)
var _parts: Array[PackedInt32Array] = []   # what each person is drawn with: one old figure, or a head and an outfit
var _wholes := PackedInt32Array()                 # and in one piece, from farther still (whole()); -1: there is none
var _fars: Array[PackedInt32Array] = []    # the same from the far level on (passenger_people.gd far())
var _levels := PackedInt32Array()
## 1 for whoever stands under open sky: in rain their clothes, hair and skin wet
## (game/shaders/passenger_real.gdshader, flag 128 in the custom data's alpha).
var _open := PackedByteArray()
## TRAIN_GAME_DRY_PEOPLE=1: nobody gets wet (as before 10 Dec 2026, for comparisons).
static var dry_people := OS.get_environment("TRAIN_GAME_DRY_PEOPLE") == "1"
var _sorted_at := Vector3(INF, INF, INF)
var _centre := Vector3.ZERO
var _radius := 0.0
var _box := AABB()
var _built := false
var _detail := 1.0
var _holding := -1
## The batches still to make, [base, head count], one a frame while the camera closes in
## (perf agent, 10 Dec 2026: all of a big station's at once cost one frame 10-30 ms, at the
## moment the crowd first came in reach at line speed). Empty and _built once all are made.
var _to_make: Array = []
var _counted := false
## How far beyond the people's reach the batches begin to be made.
const PREPARE := 150.0
## Not drawn at all (tools and tests that want the bare station).
static var enabled := true
## How these people move about (platform_crowd_moves.gd); null: they only stand (tools).
var moves: Moves = null
## People who never leave their places (platform_settled.gd): no `moves`, nothing done in a frame but the look at
## where the camera is, a shadow only within a few steps; `day` is 1 for whoever is gone in the small hours.
var still := false
var day := PackedByteArray()
var _night := false
## platform_life.gd, whose `small_hours` (half past nine at night to half past five) platform_life_manager.gd keeps.
var _life: Script = null
const STILL_SHADOW := 9.0
var _index := PackedInt32Array()
var _shadow := PackedInt32Array()
var _trains: Array = []
var _trains_wait := 0
var _walked := false
var _sorted_msec := 0
## Time spent moving people, and the frames it was spent in (for profiling).
static var move_usec := 0
static var move_frames := 0
static var move_most := 0       # the longest frame of them
var _move_began := 0
## For tools without the game's weather: the rain over every station (-1: the weather's own).
static var force_rain := -1.0
## (Loaded, not preloaded: the umbrellas preload this script.)
static var Umbrellas: Script = null
## Re-sorts made and the time they took, all crowds together (for profiling).
static var sorts := 0
static var sort_usec := 0

func _init() -> void:
	name = "WaitingCrowd"

## The station these people are at (the builder's thread, before anybody is added).
func moves_at(world, station: Dictionary, origin: Vector3) -> void:
	moves = Moves.new()
	moves.setup(world, station, origin)

## `id` picks the person: figure, colours, pose, the timing of every glance.
## `spot`: {road, home: Vector2(metres along it, metres out), out, along, minds: has luggage} for people who move.
func add(at: Transform3D, id: int, is_seated: bool, open_sky: bool = false, spot: Dictionary = {}, figure := -1) -> void:
	# (`figure`: one chosen beforehand, platform_settled.gd.)
	if figure < 0: figure = figure_of(id, is_seated)
	people.append([figure, is_seated, at, id])
	if moves != null and not spot.is_empty(): moves.add(id, figure % 16, spot.road, is_seated, open_sky, spot.home, at, spot.out, spot.along, spot.get("minds", false))
	_open.append(1 if open_sky and not dry_people else 0)

## Which of Figures.PEOPLE the waiting person `id` is.
static func figure_of(id: int, is_seated: bool) -> int:
	return posmod(id, Figures.RIDERS) if is_seated else STANDING[posmod(id / 7, STANDING.size())]

func _ready() -> void:
	if still: _life = load("res://game/platform_life.gd")   # (in memory already; a preload would go in a circle)
	if people.is_empty() or not enabled:
		set_process(false)
		return
	var box := AABB((people[0][2] as Transform3D).origin, Vector3.ZERO)
	for person in people: box = box.expand((person[2] as Transform3D).origin)
	_centre = box.get_center()
	_radius = box.size.length() * .5 + 2.0
	_levels.resize(people.size())
	_levels.fill(3)
	_index.resize(people.size() * 4); _index.fill(-1)      # (four places a person: head, outfit, loose hair, what they hold)
	_shadow.resize(people.size() * 4); _shadow.fill(-1)
	_box = box.grow(6.0)
	var spots := []
	for person in people: spots.append([(person[2] as Transform3D).origin, person[1], person[3], person[0]])
	var pairs := talkers(spots)
	for i in people.size():
		var person: Array = people[i]
		var talk: Dictionary = pairs.get(i, {})
		person.append(int(talk.get("role", 0)))
		person.append(float(talk.get("phase", 0.0)))
		if not talk.is_empty():
			person[2] = Transform3D(Basis.looking_at(talk.facing), (person[2] as Transform3D).origin)
			if moves != null: moves.face_home(i, talk.facing)

## Everybody in one figure's level: the instances as they go to the renderer, in one piece (a call
## for each person would each go through the renderer's queue).
class Batch:
	var mm: MultiMesh
	var node: MultiMeshInstance3D
	var pose := Transform3D.IDENTITY
	var buf := PackedFloat32Array()
	var who := PackedInt32Array()   # person * 4 + piece, at each place
	var count := 0
	var dirty := false
	var last := 9        # (the last level there is anything of it)
	func put(i: int, xf: Transform3D, data: Color) -> void:
		var o := i * 16
		var b := xf.basis; var t := xf.origin
		buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = t.x
		buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = t.y
		buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = t.z
		buf[o + 12] = data.r; buf[o + 13] = data.g; buf[o + 14] = data.b; buf[o + 15] = data.a
		dirty = true
	## The place `i` is free: the last one comes there. Who that was (-1: `i` was the last).
	func take(i: int) -> int:
		count -= 1
		if i == count: return -1
		for k in 16: buf[i * 16 + k] = buf[count * 16 + k]
		who[i] = who[count]; dirty = true
		return who[i]

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye: Vector3 = global_transform.affine_inverse() * camera.global_position
	var reach: float = Figures.LOD_END * Figures.detail * Figures.LOD_SLACK + _radius
	var away := eye.distance_squared_to(_centre)
	if away > reach * reach:
		if visible:
			visible = false
			if moves != null: moves.step(_now(), [], 0.0, 0.0, false)
		if away < (reach + PREPARE) * (reach + PREPARE):
			if not _built: _make_some()
			elif moves != null: moves.prepare(_rain_here() > .01)
		return
	if not visible:
		visible = true
		_sorted_at = Vector3(INF, INF, INF)
	Figures.tick()
	if still and _life != null and _night != _life.small_hours:
		_night = _life.small_hours; _sorted_at = Vector3(INF, INF, INF)
	var drawn: Array = _step_moves() if moves != null else []
	if eye.distance_squared_to(_sorted_at) < SORT_STEP * SORT_STEP and _detail == Figures.detail and (still or _holding == Figures.holding_version) and not (_walked and Time.get_ticks_msec() - _sorted_msec > 1000):
		if drawn.is_empty(): return
		var began_moves := Time.get_ticks_usec()
		for p in drawn:
			var i: int = p.index
			var level := _levels[i]
			if level == 3: continue
			_write(i)
		_send()
		move_usec += Time.get_ticks_usec() - began_moves
		move_most = maxi(move_most, Time.get_ticks_usec() - _move_began)
		return
	# (Whom the camera's way or their own brought to another level changes places; everybody is written only when something else changed.)
	var all := still or not _built or _sorted_at.x == INF or _detail != Figures.detail or _holding != Figures.holding_version
	_sorted_at = eye
	_sorted_msec = Time.get_ticks_msec()
	_walked = false
	_detail = Figures.detail
	_holding = Figures.holding_version
	var began := Time.get_ticks_usec()
	if still and _built and not _changed(eye): return
	if not _built: _build()
	if all: _sort_all(eye)
	else:
		_sort_changed(eye)
		for p in drawn:
			if _levels[p.index] != 3: _write(p.index)
	for key in _batches:
		var batch: Batch = _batches[key]
		if batch.mm.visible_instance_count != batch.count: batch.mm.visible_instance_count = batch.count
		if batch.node.visible != (batch.count > 0): batch.node.visible = batch.count > 0
	_send()
	sorts += 1
	sort_usec += Time.get_ticks_usec() - began

func _sort_all(eye: Vector3) -> void:
	for key in _batches: _batches[key].count = 0
	_index.fill(-1); _shadow.fill(-1)
	for i in people.size():
		var away := eye.distance_to(moves.people[i].at if moves != null else (people[i][2] as Transform3D).origin)
		var level := Figures.lod_for(away, _levels[i] if _levels[i] != 3 else -1, _parts[i].size() > 1)
		if still and _night and day[i] != 0: level = 3
		_enter(i, level, away)

## The same, for those alone whose level is another now: a dozen of three hundred when the camera has gone a step.
func _sort_changed(eye: Vector3) -> void:
	for i in people.size():
		var away := eye.distance_to(moves.people[i].at if moves != null else (people[i][2] as Transform3D).origin)
		var level := Figures.lod_for(away, _levels[i] if _levels[i] != 3 else -1, _parts[i].size() > 1)
		if level == _levels[i]: continue
		_leave(i)
		_enter(i, level, away)

## Person `i` into the batches of `level`, at their end.
func _enter(i: int, level: int, away: float) -> void:
	_levels[i] = level
	if moves != null: moves.people[i].lod = mini(level, 2) if level != 3 else 3
	if level == 3: return
	var parts := _parts[i]
	for k in _pieces(i, level):
		var batch: Batch = _batch(i, k, level)
		if level > batch.last: continue
		_index[i * 4 + k] = batch.count; batch.who[batch.count] = i * 4 + k; batch.count += 1
		if batch.last > 2 and level <= 1 and (not still or away < STILL_SHADOW):
			batch = _batches[parts[k] * 4 + 3]
			_shadow[i * 4 + k] = batch.count; batch.who[batch.count] = i * 4 + k; batch.count += 1
	_write(i)

## How many pieces person `i` is drawn in at `level`, and the batch of one of them: near by their own, then those of the common heads,
## far off one for all of them.
func _pieces(i: int, level: int) -> int: return 1 if level == Figures.FAR and _wholes[i] >= 0 else _parts[i].size()
func _batch(i: int, k: int, level: int) -> Batch:
	if level < 2: return _batches[_parts[i][k] * 4 + level]
	return _batches[(_wholes[i] if level == Figures.FAR and _wholes[i] >= 0 else _fars[i][k]) * 4 + 2]

## Out of the batches they are in; the last one of each takes the place that is free.
func _leave(i: int) -> void:
	var parts := _parts[i]
	for k in parts.size():
		if _index[i * 4 + k] >= 0:
			var batch := _batch(i, k, _levels[i]); var who := batch.take(_index[i * 4 + k])
			if who >= 0: _index[who] = _index[i * 4 + k]
			_index[i * 4 + k] = -1
		if _shadow[i * 4 + k] >= 0:
			var batch: Batch = _batches[parts[k] * 4 + 3]; var who := batch.take(_shadow[i * 4 + k])
			if who >= 0: _shadow[who] = _shadow[i * 4 + k]
			_shadow[i * 4 + k] = -1

## Of people who keep their places: does any of them look different from here than from where the eye was last? If
## not, nothing is written and nothing sent.
func _changed(eye: Vector3) -> bool:
	for i in people.size():
		var away: float = eye.distance_to((people[i][2] as Transform3D).origin)
		var level := Figures.lod_for(away, _levels[i] if _levels[i] != 3 else -1, _parts[i].size() > 1)
		if _night and day[i] != 0: level = 3
		if level != _levels[i] or (level <= 1 and (away < STILL_SHADOW) != (_shadow[i * 4] >= 0)): return true
	return false

## One person as they are now, into the batch they are drawn with and into the shadows'.
func _write(i: int) -> void:
	var person: Array = people[i]
	var at: Transform3D = person[2]
	var data: Color
	var who: int = person[3]
	var talks: int = person[4]
	if moves == null:
		data = Figures.custom(Figures.seed_of(who), 0.0, 0.0, person[5], 1.0, false, Figures.holding.get(who, 0), talks)
	else:
		var p: Moves.Person = moves.people[i]
		at = Transform3D(Basis.looking_at(p.fwd), p.at)
		# (Whoever has walked away from the other of a pair talks to nobody until they are back.)
		if p.walk > .3 or p.gone > .0: talks = 0
		data = Figures.custom(p.person_seed, p.step, p.walk, p.cycles if talks == 0 else person[5], 1.0, false, Figures.holding.get(who, 0), talks)
		data.a += 256.0 * roundi(p.hunch * 15.0) + 4096.0 * roundi(p.brace * 15.0)
	data.a += 128.0 if i < _open.size() and _open[i] != 0 else 65536.0   # (open sky, or under a roof)
	var parts := _parts[i]
	if person[1] and parts.size() > 1: data.g = _ways[i]
	for k in parts.size():
		if _index[i * 4 + k] >= 0:
			var batch := _batch(i, k, _levels[i])
			batch.put(_index[i * 4 + k], at * batch.pose, data)
		if _shadow[i * 4 + k] >= 0:
			var batch: Batch = _batches[parts[k] * 4 + 3]
			batch.put(_shadow[i * 4 + k], at * batch.pose, data)

func _send() -> void:
	for key in _batches:
		var batch: Batch = _batches[key]
		if not batch.dirty: continue
		batch.dirty = false
		if batch.count > 0: batch.mm.buffer = batch.buf

## The railway's time (it stops with the game's clock), or the wall clock where no game keeps one.
func _now() -> float:
	return moves.world.time if Figures.game_clock and moves.world != null else Time.get_ticks_msec() * .001

## The rain over the station now.
func _rain_here() -> float:
	if force_rain >= 0.0: return force_rain
	if WeatherState.rain <= 0.0 and WeatherState.wetness <= 0.0: return 0.0
	var at: Vector3 = global_transform * _centre
	return WeatherGround.at(Vector2(at.x, at.z)).a

func _step_moves() -> Array:
	# While a time skip runs, a worker steps the railway: nothing of it is read here.
	var scene := get_tree().current_scene
	if scene != null and "time_skip" in scene and scene.time_skip != null and scene.time_skip.running(): return []
	var began := Time.get_ticks_usec()
	_move_began = began
	var rain := _rain_here()
	moves.frame = global_transform
	moves.prepare(rain > .01)
	var trains := _trains
	_trains_wait -= 1
	if _trains_wait <= 0:
		_trains_wait = 6
		_trains.clear()
		if is_instance_valid(Manager.instance):
			var to_local: Transform3D = global_transform.affine_inverse()
			for train: Array in Manager.instance.places():
				var near: Array = train.duplicate()
				near[0] = to_local * (train[0] as Vector3); near[1] = to_local * (train[1] as Vector3)
				_trains.append(near)
	moves.strangers.clear()
	if Umbrellas != null and not moves.walks.is_empty() and not Umbrellas.walkers.is_empty():
		var here: Transform3D = global_transform.affine_inverse()
		for w: Array in Umbrellas.walkers: moves.strangers.append(here * (w[0] as Transform3D).origin)
	var out: Array = moves.step(_now(), trains, rain, Passing.water_now(rain, WeatherState.wetness, WeatherState.puddles), true)
	if not out.is_empty():
		_walked = true
		if out.size() == people.size(): _sorted_at = Vector3(INF, INF, INF)
	move_usec += Time.get_ticks_usec() - began
	move_most = maxi(move_most, Time.get_ticks_usec() - began)
	move_frames += 1
	return out

func _enter_tree() -> void:
	if moves == null or not enabled: return
	if Umbrellas == null: Umbrellas = load("res://game/weather_umbrellas.gd")
	moves.enrol()
	# The railway's working people beside this crowd (game/platform_life.gd), if they are here already:
	# a station's nodes come into the scene one after another, and whichever comes second tells the other.
	var life = get_parent().get_node_or_null("PlatformLife")
	if life != null and life.is_inside_tree(): moves.meet(life)

func _exit_tree() -> void:
	if moves != null: moves.life = null; moves.strike()

## Who talks to whom: people standing within a step of each other pair off, about half of
## those who could, and turn towards each other (a little open, as people stand to talk).
## `spots` [[place Vector3, seated, id, figure]]; returns {index: {facing, role 1 or 2, phase}}.
## The same for anyone who asks (game/weather_umbrellas.gd puts umbrellas in their hands).
static func talkers(spots: Array) -> Dictionary:
	var out := {}
	if Figures.plain: return out
	var cells := {}
	for i in spots.size():
		# Seated people, and the man reading his phone, keep to themselves.
		if spots[i][1] or spots[i][3] == 2: continue
		var o: Vector3 = spots[i][0]
		var cell := Vector2i(floori(o.x / 1.3), floori(o.z / 1.3))
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(i)
	for i in spots.size():
		if out.has(i) or spots[i][1] or spots[i][3] == 2: continue
		var o: Vector3 = spots[i][0]
		var cell := Vector2i(floori(o.x / 1.3), floori(o.z / 1.3))
		var best := -1; var best_d := 1.3
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for j: int in cells.get(cell + Vector2i(dx, dz), []):
					if j <= i or out.has(j): continue
					var d: float = Vector2(spots[j][0].x - o.x, spots[j][0].z - o.z).length()
					if d > .5 and d < best_d and absf(spots[j][0].y - o.y) < .3: best = j; best_d = d
		if best < 0 or posmod(int(spots[i][2]) / 13 + int(spots[best][2]) / 17, 9) >= 5: continue
		var to: Vector3 = spots[best][0] - o
		to = Vector3(to.x, 0, to.z).normalized()
		var phase := fposmod(float(posmod(int(spots[i][2]), 9973)) * .6180339887, 1.0)
		out[i] = {facing = to.rotated(Vector3.UP, .32), role = 1, phase = phase}
		out[best] = {facing = (-to).rotated(Vector3.UP, -.32), role = 2, phase = phase}
	return out

## How many people stand at each level of detail seen from `eye` (this node's space); for tests.
func census(eye: Vector3) -> Array:
	var counts := [0, 0, 0, 0, 0]
	for i in people.size(): counts[Figures.lod_for(eye.distance_to((people[i][2] as Transform3D).origin), -1, i < _parts.size() and _parts[i].size() > 1)] += 1
	return counts

## Every batch at once (the camera came into reach before they were all made).
func _build() -> void:
	while not _built: _make_some()

## One figure's batches (all four levels); _built once the last is made.
func _make_some() -> void:
	if not _counted:
		_counted = true
		var counts := {}; var far_counts := {}
		const Settled := preload("res://game/platform_settled.gd")
		for n in people.size():
			var person: Array = people[n]; var parts := PackedInt32Array(); var fars := PackedInt32Array(); var floor: bool = person[0] >= Settled.FLOOR_FIRST
			var names: Array = Figures.parts(Settled.ON_FLOOR[person[0] - Settled.FLOOR_FIRST] if floor else Figures.PEOPLE[person[0]], person[3], person[1])
			if floor and names.size() == 1: names = [Settled.figure_name(person[0], true)]
			elif floor: names = Figures.People.on_floor(names)
			var way := 0.0
			if person[1] and names.size() > 1:
				var sits: Dictionary = Figures.People.Motion.on_floor(person[3], Figures.seed_of(person[3]), Figures.People.crossed_only(names)) if floor else Figures.People.sitting(person[3], names, "", -1, benches.get(n, ""))
				way = sits.g
				if floor or benches.has(n): person[2] = (person[2] as Transform3D) * (sits.place as Transform3D)
				if sits.get("thing", "") != "": names = names + [sits.thing]
			_ways.append(way)
			for name: String in names:
				if not _numbers.has(name): _numbers[name] = _numbers.size()
				parts.append(_numbers[name]); counts[name] = counts.get(name, 0) + 1
				var other: String = Figures.People.far(name)
				if not _numbers.has(other): _numbers[other] = _numbers.size()
				fars.append(_numbers[other]); far_counts[other] = far_counts.get(other, 0) + 1
			var one: String = Figures.People.whole(names)
			if one != "":
				if not _numbers.has(one): _numbers[one] = _numbers.size()
				far_counts[one] = far_counts.get(one, 0) + 1
			_wholes.append(_numbers[one] if one != "" else -1)
			_parts.append(parts); _fars.append(fars)
		for name: String in _numbers: _to_make.append([name, counts.get(name, 0), far_counts.get(name, 0)])
	if not _to_make.is_empty():
		var next: Array = _to_make.pop_back()
		var figure: Dictionary = Figures.figure(next[0])
		# Full, mid, low, and the low mesh again as the shadow of those within the mid distance.
		for level in 4:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = figure.meshes[figure.meshes.size() - 1 if level == 3 else level]
			var most: int = next[2 if level == 2 else 1]
			mm.instance_count = most
			mm.visible_instance_count = 0
			mm.custom_aabb = AABB(_box.position - Vector3(8, 1, 8), _box.size + Vector3(16, 3, 16))
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			if not str(next[0]).begins_with("pax_"): node.material_override = figure.get("shadow", figure.material) if level == 3 else figure.material
			node.name = "%s_%d" % [next[0], level]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level == 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			add_child(node)
			var batch := Batch.new()
			batch.mm = mm; batch.node = node; batch.pose = figure.pose; batch.last = figure.get("last", 9)
			batch.buf.resize(most * 16); batch.who.resize(most)
			_batches[int(_numbers[next[0]]) * 4 + level] = batch
	_built = _to_make.is_empty()
