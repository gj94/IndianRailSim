extends Node
## The one node behind game/sky_water_life.gd (agent skywater, docs/sky-water-life.md).
## The birds and boats move by the renderer's own TIME (so their motion vectors are right
## and temporal anti-aliasing does not blend a small fast bird away); nothing is set per
## frame. This node: once a second sets each kind's share for the hour and the weather on
## the shared materials; five times a second looks for a group of egrets or crows ahead of
## a moving camera and writes the time into its birds' instance data, which puts them up
## (the time is the engine's ticks, set once against the renderer's TIME: see
## `_keep_time`). Nothing here allocates per frame; TRAIN_GAME_LIFE_STATS=1 prints what it
## costs.
const Life := preload("res://game/sky_water_life.gd")
var world
## The renderer's TIME as this node knows it (seconds, wraps at Life.WRAP).
var clock := 0.0
var _rids: Array[RID] = []
var _names: Array[String] = []
var _env_in := 0.0
var _flush_in := 0.0
var _last := Vector3.INF
var _nodes: Array = []
var _all: Array = []
var _all_at := 0
var _all_in := 0.0
var _near_next: Array = []
var _near_from := Vector3.INF
var _up: Array = []       # groups in the air: [multimesh, customs, group, when to clear]
var _wall := 0.0          # seconds since this node began
var _drawn := -1
var _ticks := 0
var _movie := OS.has_feature("movie")
var _film_usec := 1
var _zero := 0            # the ticks at the renderer's TIME 0
var _steady := 0          # ordinary drawn frames in a row
var _probe: SubViewport   # two pixels whose colour is TIME; freed once read
var _probe_frame := -1
var _probe_ticks := 0
var _undrawn := 0         # microseconds of frames that were not drawn
var _us := 0
var _worst := 0
var _frames := 0
var shares := {}
var _later: PackedStringArray = []
var _read_us := 0
var _mark_a := 0   # stats only: where a slow frame of the put-up pass went
var _mark_b := 0
var _share_set := PackedFloat32Array()
var _night_set := -1.0

## Development only: TRAIN_GAME_SKYWATER_EYE="x,y,z;tx,ty,tz[;vx,vy,vz]" (absolute map
## metres) holds the current camera at a place looking at a target, moving on at a velocity,
## so tools/look.gd's pictures and films can frame a bird or a boat away from the track.
var _eye: PackedFloat64Array = []
var _eye_time := 0.0
var _follow_set := false
var _follow_near := Vector3.ZERO
var _put_up := float(OS.get_environment("TRAIN_GAME_SKYWATER_PUT_UP")) # development only: put every group up every so many seconds
var _put_up_in := 0.0
## Development only: TRAIN_GAME_SKYWATER_SHOTS="<folder>,<first second>,<count>,<seconds apart>"
## saves the game's picture that many times (a sequence from a real journey, to judge movement).
var _shots: PackedStringArray = OS.get_environment("TRAIN_GAME_SKYWATER_SHOTS").split(",", false)
var _shot := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # TIME runs on through a pause, and so must the count
	var eye := OS.get_environment("TRAIN_GAME_SKYWATER_EYE")
	if eye != "":
		for part in eye.replace(";", ",").split(","): _eye.append(float(part))
		process_priority = 1000
	for name: String in Life.materials:
		_names.append(name)
		_rids.append((Life.materials[name] as Material).get_rid())
		_share_set.append(-1.0)
	if OS.get_environment("TRAIN_GAME_SKYWATER_MARK") != "":
		for rid in _rids:
			RenderingServer.material_set_param(rid, &"mark", 1.0)
			RenderingServer.material_set_param(rid, &"big", maxf(1.0, float(OS.get_environment("TRAIN_GAME_SKYWATER_MARK"))))
	_environment()
	_zero = Life.LOADED_AT
	_probe = SubViewport.new()
	_probe.size = Vector2i(2, 1)
	_probe.disable_3d = true
	_probe.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.size = Vector2(2, 1)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nrender_mode unshaded;\nvoid fragment() { COLOR = UV.x < .5 ? vec4(fract(TIME), fract(TIME / 16.0), fract(TIME / 256.0), 1.0) : vec4(TIME / 4096.0, 0.0, 0.0, 1.0); }\n"
	var material := ShaderMaterial.new()
	material.shader = shader
	rect.material = material
	_probe.add_child(rect)
	add_child(_probe)

func _process(_delta: float) -> void:
	var began := Time.get_ticks_usec() if Life.STATS else 0
	# Real seconds, not the process step (which is capped on a long frame).
	var delta := minf(_keep_time(_delta), 2.0)
	if _eye.size() >= 6: _hold_eye(delta)
	_wall += delta
	if _shots.size() == 4 and _shot < int(_shots[2]) and _wall >= float(_shots[1]) + _shot * float(_shots[3]):
		get_viewport().get_texture().get_image().save_png("%s/shot-%03d.png" % [_shots[0], _shot])
		_shot += 1
	var t1 := Time.get_ticks_usec() if Life.STATS else 0
	_env_in -= delta
	if _env_in <= 0.0:
		_env_in = 1.0
		_environment()
	var t2 := Time.get_ticks_usec() if Life.STATS else 0
	# The groups that can go up are noted for the tiles round the camera only (a few dozen
	# at most): their nodes are gone through sixty at a frame, the list taken afresh every
	# four seconds, so that no frame carries the whole of it. (Nodes of a kind with none out
	# are left as they are, drawn as nothing by the shader: hiding them was a call to the
	# renderer for each from the main thread, and rides with it showed a rare frame of
	# several milliseconds that rides without it have not.)
	_all_in -= delta
	if _all_in <= 0.0 and _all_at >= _all.size():
		_all_in = 4.0
		_all = get_tree().get_nodes_in_group(&"sky_water_flush")
		_all_at = 0
		_near_next = []
		var camera := get_viewport().get_camera_3d()
		_near_from = camera.global_position if camera != null else Vector3.INF
	if _all_at < _all.size():
		var stop := mini(_all_at + 60, _all.size())
		while _all_at < stop:
			var node = _all[_all_at]
			_all_at += 1
			if not is_instance_valid(node) or not node.is_inside_tree() or _near_from.x == INF: continue
			var rel: Vector3 = _near_from - node.global_position
			if rel.x > -700.0 and rel.z > -700.0 and rel.x < 1212.0 and rel.z < 1212.0: _near_next.append(node)
		if _all_at >= _all.size(): _nodes = _near_next
	var t3 := Time.get_ticks_usec() if Life.STATS else 0
	_flush_in -= delta
	if _flush_in <= 0.0:
		_flush(.2 - _flush_in)
		_flush_in = .2
	if Life.STATS:
		var t4 := Time.get_ticks_usec()
		var us := t4 - began
		if _read_us > 0:
			# The one read of TIME is told apart: it waits for the GPU and is not this node's work.
			us -= _read_us
			print("LIFESTATS skywater: the one read of the renderer's TIME took %.2f ms (frame %d)" % [_read_us * .001, _frames + 1])
			_read_us = 0
		# (What was to be said is said after the stopwatch: a line to the console takes milliseconds.)
		for line: String in _later: print(line)
		_later.clear()
		_frames += 1
		# (The first frames carry the shaders' first use, behind the loading screen.)
		if _frames > 120:
			_us += us; _worst = maxi(_worst, us)
			if us > 1000: print("LIFESTATS skywater: frame %d took %.2f ms (time and aids %.2f, shares %.2f, list %.2f, groups %.2f: flights ended %.2f, camera %.2f, looking and putting up %.2f)" % [_frames, us * .001, (t1 - began) * .001, (t2 - t1) * .001, (t3 - t2) * .001, (t4 - t3) * .001, maxi(_mark_a - t3, 0) * .001, maxi(_mark_b - _mark_a, 0) * .001, maxi(t4 - _mark_b, 0) * .001])
		if _frames % 1800 == 0: _say()

## The renderer's TIME is real time since the engine's first frame (not the sum of the
## process steps, which are capped on a long frame: measured, .local/life/skywater/
## time_probe.gd). So this node's notion of it is the engine's ticks, less the frames that
## were not drawn (a hidden window), less the ticks at that first frame. Those it cannot
## ask for: once, in its first steady frames (the journey's loading screen is still up),
## it reads TIME itself from a two-pixel viewport whose colour is TIME and sets its zero by
## that. Once only: the read waits for the GPU and can stall a frame for tenths of a second
## on a busy one. From there the ticks keep exact step. Until the read nothing is put up
## (the first guess, the moment this module's script was loaded, is seconds out).
func _keep_time(process_step: float) -> float:
	# (Writing a film, --write-movie, every frame is one fixed step of TIME whatever the
	# real time it took: there the count is of those steps.)
	if _movie: _film_usec += roundi(process_step * 1e6)
	var now := _film_usec if _movie else Time.get_ticks_usec()
	var drawn := Engine.get_frames_drawn()
	var step := now - _ticks if _ticks > 0 else 0
	if drawn == _drawn and _ticks > 0: _undrawn += step
	_steady = _steady + 1 if _ticks > 0 and step < 400000 and drawn != _drawn else 0
	_drawn = drawn
	_ticks = now
	if _probe != null:
		var frame := Engine.get_process_frames()
		if _probe_frame >= 0:
			if _steady == 0: _probe_frame = -1 # a long frame spoilt it: ask again
			elif frame >= _probe_frame + 2:
				var asked := Time.get_ticks_usec()
				var image := _probe.get_texture().get_image()
				_read_us = Time.get_ticks_usec() - asked
				if image != null and image.get_width() == 2:
					var low := image.get_pixel(0, 0); var high := image.get_pixel(1, 0)
					var time := Life.decode_time(low.r, low.g, low.b, high.r)
					var zero := _probe_ticks - roundi(time * 1e6)
					if Life.STATS: _later.append("SKYWATER the renderer's TIME read as %.2f s: this node's count was %.2f s ahead" % [time, (zero - _zero) * 1e-6])
					_zero = zero
				_probe.queue_free()
				_probe = null
		elif _steady >= 3:
			_probe.render_target_update_mode = SubViewport.UPDATE_ONCE
			_probe_frame = frame; _probe_ticks = now - _undrawn
	clock = fposmod((now - _undrawn - _zero) * 1e-6, Life.WRAP)
	return step * 1e-6

func _say() -> void:
	print("LIFESTATS skywater: %.4f ms a frame average, %.3f ms worst, %d frames" % [_us * .001 / maxi(_frames - 120, 1), _worst * .001, _frames])

func _exit_tree() -> void:
	if Life.STATS and _frames > 0: _say()

func _environment() -> void:
	var hour := 12.0
	var night := 0.0
	if world != null and world.get("day_night") != null and not world.day_night.state.is_empty():
		hour = float(world.day_night.state.hour)
		night = float(world.day_night.state.get("clock_night", world.day_night.state.night))
	shares = Life.shares(hour, Life.WeatherState.rain, Life.WeatherState.darkness, maxf(Life.WeatherState.wetness, Life.WeatherState.cover), Life.WeatherState.puddles)
	# Only what has changed goes to the renderer.
	if absf(night - _night_set) > .004:
		_night_set = night
		for rid in _rids:
			RenderingServer.material_set_param(rid, &"night", night)
			RenderingServer.material_set_param(rid, &"day", 1.0 - night)
	for i in _rids.size():
		var share := float(shares.get(_names[i], 1.0))
		if absf(share - _share_set[i]) > .004 or (share == 0.0) != (_share_set[i] == 0.0):
			_share_set[i] = share
			RenderingServer.material_set_param(_rids[i], &"active", share)

## Put up the groups of egrets ahead of a moving camera; set down the ones whose flight is over.
func _flush(elapsed: float) -> void:
	var i := _up.size() - 1
	while i >= 0:
		var entry: Array = _up[i]
		if _wall >= float(entry[3]):
			_write(entry[0], entry[1], entry[2], -1.0)
			_up.remove_at(i)
		i -= 1
	_mark_a = Time.get_ticks_usec() if Life.STATS else 0
	var camera := get_viewport().get_camera_3d()
	if camera == null or _probe != null: return
	var at := camera.global_position
	_mark_b = Time.get_ticks_usec() if Life.STATS else 0
	if _put_up > 0.0:
		_put_up_in -= elapsed
		if _put_up_in <= 0.0:
			_put_up_in = _put_up
			for node in _nodes:
				if not is_instance_valid(node) or not node.is_inside_tree() or not node.is_visible_in_tree(): continue
				for group: Dictionary in node.get_meta("flush_groups"):
					_write(node.multimesh, node.get_meta("flush_customs"), group, clock)
		return
	var moved := at - _last
	_last = at
	var pace := moved.length() / maxf(elapsed, .01)
	if pace < Life.FLUSH_SPEED or pace > 150.0: return
	var dir := moved.normalized()
	for node in _nodes:
		if not is_instance_valid(node) or not node.is_inside_tree() or not node.is_visible_in_tree(): continue
		var base: Vector3 = node.global_position
		var rel := at - base
		if rel.x < -260.0 or rel.z < -260.0 or rel.x > 772.0 or rel.z > 772.0: continue
		var groups: Array = node.get_meta("flush_groups")
		for group: Dictionary in groups:
			if _wall < float(group.until): continue
			var d: Vector3 = base + group.at - at
			var ahead := d.dot(dir)
			if ahead < -15.0 or ahead > float(node.get_meta("flush_ahead", Life.FLUSH_AHEAD)): continue
			if d.length_squared() - ahead * ahead > Life.FLUSH_ASIDE * Life.FLUSH_ASIDE: continue
			var spec: Dictionary = Life.KINDS[node.get_meta("sky_water_kind")]
			var seconds: float = spec.loop_shape.w
			group.until = _wall + seconds + 45.0
			var customs: PackedColorArray = node.get_meta("flush_customs")
			# (With the stats on: one call to the renderer that changes nothing, timed apart, to
			# show whether a call from the main thread carries any of the tile builders' queued
			# work with it. So far it never has: microseconds.)
			var before := Time.get_ticks_usec()
			if Life.STATS: RenderingServer.material_set_param(_rids[0], &"clock_shift", 0.0)
			var between := Time.get_ticks_usec()
			_write(node.multimesh, customs, group, clock)
			if Life.STATS: _later.append("SKYWATER the renderer's queue took %.3f ms, writing the group %.3f ms" % [(between - before) * .001, (Time.get_ticks_usec() - between) * .001])
			_up.append([node.multimesh, customs, group, _wall + seconds + 6.0])
			if Life.STATS: _later.append("SKYWATER put up %d of %s, %.0f m ahead and %.0f m aside, at %.1f m/s" % [int(group.count), node.get_meta("sky_water_kind"), ahead, sqrt(maxf(0.0, d.length_squared() - ahead * ahead)), pace])

func _write(mm: MultiMesh, customs: PackedColorArray, group: Dictionary, value: float) -> void:
	if not is_instance_valid(mm): return
	for k in int(group.count):
		var index: int = int(group.first) + k
		var data := customs[index]
		data.g = value
		mm.set_instance_custom_data(index, data)

func _hold_eye(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or world == null: return
	_eye_time += delta
	var shift: Vector3 = world.coordinate_origin
	var move := Vector3(_eye[6], _eye[7], _eye[8]) * _eye_time if _eye.size() >= 9 else Vector3.ZERO
	var from := Vector3(_eye[0], _eye[1], _eye[2]) + move - shift
	var to := Vector3(_eye[3], _eye[4], _eye[5]) + move - shift
	# TRAIN_GAME_SKYWATER_FOLLOW=<kind>: the eye and the target become offsets from the bird
	# or boat of that kind nearest the camera (a boat: x to its right, z astern; a bird: map axes
	# from where it stands or the middle of its wheel).
	var follow := OS.get_environment("TRAIN_GAME_SKYWATER_FOLLOW")
	if follow.contains("@"):
		# "<kind>@x,z": the one nearest that map place.
		var near := follow.get_slice("@", 1).split(",")
		follow = follow.get_slice("@", 0)
		if not _follow_set and near.size() >= 2:
			_follow_near = Vector3(float(near[0]), 0, float(near[1])) - shift
			_follow_near.y = camera.global_position.y
	if follow != "":
		var best := INF
		var found := false
		var frame := Transform3D()
		for node in get_tree().get_nodes_in_group(&"sky_water_kept"):
			if node.get_meta("sky_water_kind", "") != follow: continue
			var transforms: Array = node.get_meta("transforms"); var customs: Array = node.get_meta("customs")
			for i in transforms.size():
				var t: Transform3D = node.global_transform * transforms[i]
				var d := Vector2(t.origin.x, t.origin.z).distance_to(Vector2(_follow_near.x, _follow_near.z) if (_follow_set or _follow_near != Vector3.ZERO) else Vector2(camera.global_position.x, camera.global_position.z))
				if d < best:
					frame = Transform3D(Basis(), t.origin)
					if Life.Meshes.BOATS.has(follow):
						var place := Life.boat_place(follow, customs[i], clock)
						frame = t * Transform3D(Basis(Vector3.UP, place.w), Vector3(place.x, place.y, place.z))
					best = d; found = true
		if not found: return
		if not _follow_set:
			_follow_set = true; _follow_near = frame.origin
			print("SKYWATER following %s at xz:%d,%d" % [follow, frame.origin.x + shift.x, frame.origin.z + shift.z])
		from = frame * (Vector3(_eye[0], _eye[1], _eye[2]) + move)
		to = frame * (Vector3(_eye[3], _eye[4], _eye[5]) + move)
	camera.look_at_from_position(from, to)
