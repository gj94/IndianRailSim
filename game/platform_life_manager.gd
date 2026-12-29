extends Node
## The one node that runs the platforms' working life (game/platform_life.gd): each frame it
## finds the stations within reach of the camera (usually one, often none), tells them four
## times a second which trains are about, and has them move whoever is walking. Everything
## else in the game costs it nothing: a station out of reach is not looked at.
##
## It makes itself: the first station that enters the scene enrols and the manager joins the
## root of the tree. It reads the game (the main scene's `world` and `train_views`) and
## changes nothing in it. TRAIN_GAME_LIFE_STATS=1 prints what it costs every ten seconds.
const Figures := preload("res://game/passenger_figures.gd")
const Props := preload("res://game/platform_life_props.gd")
const Daylight := preload("res://sim/daylight.gd")
const Crowd := preload("res://game/platform_crowd_view.gd")
## How far beyond a station's people the camera may be for them to be looked after.
const REACH := 270.0
const THINK := .25
## How far beyond that a station's batches begin to be made, one a frame.
const PREPARE := 350.0
static var instance: Node
## For tools and tests: trains to react to, [[head, tail (scene space), speed m/s, stop code, id]].
## When not empty they stand in for the game's.
static var stand_ins: Array = []
static var stats := OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"

var stations: Array = []
var _near: Array = []
var _making: Array = []
var _warm: Array = Props.KINDS.duplicate()
var _scan := 0.0
var _think := 0.0
var _since := 6
var _last := -1.0
var _trains: Array = []
var _here: Array = []      # ids of the trains the game is drawing near the camera
var _census := 0.0
var _backlog_worst := 0
var _make_worst := 0
var _wake_worst := 0
var _is_night := false
var _spent := [0, 0, 0]    # microseconds in gather, think, step since the last report
var _local: Array = []
var _frames := 0
var _usec := 0
var _worst := 0
var _report := 0.0

## A station's life enters the scene (main thread).
static func enrol(station: Node3D) -> void:
	if instance == null or not is_instance_valid(instance):
		instance = (load("res://game/platform_life_manager.gd") as Script).new()
		instance.name = "PlatformLifeManager"
		station.get_tree().root.add_child.call_deferred(instance)
	if not instance.stations.has(station): instance.stations.append(station)

static func strike(station: Node3D) -> void:
	if instance == null or not is_instance_valid(instance): return
	instance.stations.erase(station)
	instance._near.erase(station)
	instance._making.erase(station)

func _process(delta: float) -> void:
	# What people carry is modelled once, a kind a frame, before any station needs it.
	if not _warm.is_empty(): Props.mesh(_warm.pop_back())
	if stations.is_empty(): return
	# While a time skip runs, a worker steps the railway (docs/thread-audit.md): nothing of it is
	# read here until the skip is over, and the platforms stand still behind its screen.
	var scene := get_tree().current_scene
	if scene != null and "time_skip" in scene and scene.time_skip != null and scene.time_skip.running(): return
	var began := Time.get_ticks_usec()
	var backlog := 0
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye := camera.global_position
	_scan -= delta
	if _scan <= 0.0:
		_scan = .5
		_rescan(eye)
	if not _making.is_empty() or not _near.is_empty():
		# This node's first call to the renderer in the frame. While stations and scenery stream in,
		# the renderer work their builders queued is carried out by whichever call comes first (a
		# hundred milliseconds and more at a time): timed apart, it is not this node's.
		var before := Time.get_ticks_usec()
		Props.material().set_shader_parameter("simulation_time", _now())
		backlog = Time.get_ticks_usec() - before
	if not _making.is_empty():
		var making = _making[0]
		var t_make := Time.get_ticks_usec()
		if not is_instance_valid(making) or making.build_some(_now()): _making.pop_front()
		_make_worst = maxi(_make_worst, Time.get_ticks_usec() - t_make)
	if not _near.is_empty():
		var now := _now()
		var dt := clampf(now - _last, 0.0, .5) if _last >= 0.0 else 0.0
		_last = now
		Figures.tick()
		_think -= delta
		_since += 1
		# Four times a second, and never more often than every sixth frame (at a low frame rate
		# the thinking would otherwise fall on every other frame).
		if _think <= 0.0 and _since >= 6:
			_think = THINK
			_since = 0
			var t0 := Time.get_ticks_usec()
			if _census <= THINK:
				# (Once a second, with the trains' census: the clock's hands, day or night.)
				_is_night = _night()
				var clock := _clock()
				Props.material().set_shader_parameter("clock_seconds", clock)
				# People sleep on the platforms from half past nine at night to half past five.
				Props.material().set_shader_parameter("night_lamps", 1.0 if _is_night else 0.0)
				var asleep := clock > 77400.0 or clock < 19800.0
				Props.material().set_shader_parameter("sleepers", 1.0 if asleep else 0.0)
				(load("res://game/platform_life.gd") as Script).small_hours = asleep
			_gather()
			var is_night := _is_night
			_spent[0] += Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
			for station in _near:
				var to_local: Transform3D = station.global_transform.affine_inverse()
				_local.clear()
				for train: Array in _trains:
					if train.size() >= 9: _local.append([to_local * (train[0] as Vector3), to_local * (train[1] as Vector3), train[2], train[3], train[4], to_local * (train[5] as Vector3), to_local * (train[6] as Vector3), to_local * (train[7] as Vector3), train[8]])
					else: _local.append([to_local * (train[0] as Vector3), to_local * (train[1] as Vector3), train[2], train[3], train[4]])
				station.think(now, _local, to_local * eye, is_night, to_local.basis * -camera.global_transform.basis.z)
			_spent[1] += Time.get_ticks_usec() - t0
		var t1 := Time.get_ticks_usec()
		for station in _near: station.step(dt)
		_spent[2] += Time.get_ticks_usec() - t1
	else:
		_last = -1.0
	var spent := Time.get_ticks_usec() - began - backlog
	if backlog > _backlog_worst: _backlog_worst = backlog
	_usec += spent
	_frames += 1
	if spent > _worst: _worst = spent
	if stats:
		_report += delta
		if _report >= 10.0:
			var busy := 0
			for station in _near: busy += station.busy_count()
			var n := maxi(1, _frames)
			print("LIFE platformlife: %.4f ms a frame average, %.3f ms worst, %d frames, %d station(s) awake, %d people busy (trains %.4f, thinking %.4f, moving %.4f; %d trains here)" % [_usec / 1000.0 / n, _worst / 1000.0, _frames, _near.size(), busy, _spent[0] / 1000.0 / n, _spent[1] / 1000.0 / n, _spent[2] / 1000.0 / n, _trains.size()])
			var Life: Script = load("res://game/platform_life.gd")
			print("LIFE platformlife: the builders' queued renderer work carried out by this node's first renderer call, worst %.3f ms (not counted above; not this node's)" % (_backlog_worst / 1000.0))
			_backlog_worst = 0
			print("LIFE platformlife: making a station's batches, worst step %.3f ms; waking a station, worst %.3f ms" % [_make_worst / 1000.0, _wake_worst / 1000.0])
			_make_worst = 0; _wake_worst = 0
			print("LIFE platformlife: of the moving, %.4f ms a frame writing %d poses (%.1f us each); %d people stepped" % [Life.prof_write_us / 1000.0 / n, Life.prof_writes, Life.prof_write_us / float(maxi(1, Life.prof_writes)), Life.prof_steps])
			Life.prof_write_us = 0; Life.prof_writes = 0; Life.prof_steps = 0
			for line: String in Life.noted: print(line)
			Life.noted.clear()
			_report = 0.0; _usec = 0; _frames = 0; _worst = 0
			_spent = [0, 0, 0]

## Which stations' people the camera can see (stations stand kilometres apart: one, seldom two).
func _rescan(eye: Vector3) -> void:
	for station in stations:
		if not is_instance_valid(station) or not station.is_inside_tree(): continue
		var centre: Vector3 = station.global_transform * (station.plan.centre as Vector3)
		var reach: float = float(station.plan.radius) + REACH
		# (Tools that ask for the bare station, platform_crowd_view.enabled = false, get no life either.)
		var near: bool = eye.distance_squared_to(centre) < reach * reach and Crowd.enabled
		var awake: bool = _near.has(station)
		if not near and not station.built and not _making.has(station):
			var ahead: float = reach + PREPARE
			if eye.distance_squared_to(centre) < ahead * ahead: _making.append(station)
		if near and not awake:
			_near.append(station)
			var t_wake := Time.get_ticks_usec()
			station.wake(_now())
			_wake_worst = maxi(_wake_worst, Time.get_ticks_usec() - t_wake)
			if stats: (load("res://game/platform_life.gd") as Script).noted.append("LIFE platformlife: %s awake (%d people, %d things)" % [station.code, station.actors.size(), station.plan.extras.size()])
			_think = 0.0
			_since = 6
		elif not near and awake:
			_near.erase(station)
			station.sleep()

## Railway time (it stops with the game's clock); the wall clock where no game keeps one (tools).
func _now() -> float:
	if Figures.game_clock:
		var world = _world()
		if world != null: return world.time
	return Time.get_ticks_msec() * .001

## The railway the stations in reach belong to (the game's; a tool's).
func _world():
	for station in _near:
		if station.world != null: return station.world
	var scene := get_tree().current_scene
	if scene != null and "world" in scene: return scene.world
	return null

## The railway's time of day, seconds.
func _clock() -> float:
	var world = _world()
	if world == null: return 43200.0
	return fposmod(world.clock_start + world.time, 86400.0)

func _night() -> bool:
	if override_night >= 0: return override_night == 1
	return Daylight.sample(_clock()).night > .5

## -1 the railway's own clock; 0 or 1 for tools that have no game (tools/look_platform_life.gd).
static var override_night := -1

## The trains as last gathered (a quarter of a second ago at most): [one end, the other end, speed,
## the station it stops at next, id, ..., the track edges it stands on], in the scene's space
## (game/platform_crowd_view.gd: the waiting crowd stands back from them).
func places() -> Array:
	if not stand_ins.is_empty(): return stand_ins
	return _trains

## The trains drawn just now: where each one's ends are, how fast it goes and where it stops next.
## Which trains are within the game's own drawing range is looked up once a second (the day has
## hundreds of trains, a few of them here); their places are read four times a second.
func _gather() -> void:
	_trains.clear()
	if not stand_ins.is_empty():
		_trains.append_array(stand_ins)
		return
	var scene := get_tree().current_scene
	if scene == null or not ("train_views" in scene) or not ("world" in scene) or scene.world == null: return
	var views: Dictionary = scene.train_views
	var world = scene.world
	_census -= THINK
	if _census <= 0.0:
		_census = 1.0
		_here.clear()
		for id in views:
			var cars: Array = views[id].cars
			if cars.is_empty(): continue
			var first = cars[0]
			# (The game hides the vehicles of a train more than 2.2 km from the camera and stops
			# posing them: such a train is not here, wherever its nodes were left. Most are hidden.)
			if is_instance_valid(first) and first.visible: _here.append(id)
	for id in _here:
		var view = views.get(id)
		if view == null: continue
		var cars: Array = view.cars
		if cars.is_empty(): continue
		var first = cars[0]; var last = cars[-1]
		if not is_instance_valid(first) or not is_instance_valid(last) or not first.visible or not first.is_inside_tree(): continue
		var train = world.trains.get(id)
		if train == null or train.lifecycle != "active": continue
		var stop := ""
		var timetable = train.timetable
		if timetable != null and not timetable.at_stop and timetable.index < timetable.stops.size() and not preload("res://sim/stock/ported_stock.gd").light_engine(train.stock_kind):
			stop = str(timetable.stops[timetable.index].get("block", "")).get_slice("_P", 0)
		# The track edges it stands on (head to tail): whoever works a platform road knows by
		# its name that this train is on their road, without measuring anything.
		var edges := []
		for part in train.path: edges.append(part.edge)
		var count := cars.size()
		var a = cars[count / 4]; var b = cars[count / 2]; var c = cars[count * 3 / 4]
		if count >= 4 and is_instance_valid(a) and is_instance_valid(b) and is_instance_valid(c):
			_trains.append([first.global_position, last.global_position, train.speed, stop, id, a.global_position, b.global_position, c.global_position, edges])
		else:
			_trains.append([first.global_position, last.global_position, train.speed, stop, id, first.global_position, first.global_position, last.global_position, edges])
