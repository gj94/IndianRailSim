extends Node
## The sound of an inhabited railway (13 December 2026, docs/life-sound.md): what a traveller
## hears besides the train and the weather. On a platform the vendors calling as they walk
## past a standing train, the crowd's murmur growing as a train comes in, a trolley, tea
## glasses, the guard's whistle, crows, sparrows, a dog; from the train between stations a
## crossing's bell and the horns of waiting traffic sweeping by, children shouting, a dog, a
## koel, a kitchen, a temple's or a church's bell; inside a coach the talk of fellow
## passengers, the fans, a phone, a cough, a vendor coming through; at night much less of
## all of it. Presentation only: it reads where the listener, the trains, the stations and
## the crossings are and never changes the railway. One node for the journey (main.gd).
##
## Cheap by construction: twelve players in all (VOICES), made once; one pass ten times a
## second (TICK) that looks only at what is near the listener; the only work done every
## frame is moving the few sounds that ride with a coach and bending the pitch of those the
## train is sweeping past. Nothing is allocated per frame. Off: TRAIN_GAME_NO_LIFE_SOUND
## (read once). Timing: TRAIN_GAME_LIFE_STATS=1 prints the average and the worst frame.
##
## Sounds: assets/sounds/life/ (bank.json), synthesised by tools/life-sound/. Level and mute:
## the mixer's "Station & lineside life" (audio_preferences.gd, key "life").
const Space := preload("res://game/listening_space.gd")
const SoundLoop := preload("res://game/sound_loop.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const Gates := preload("res://game/level_crossing_view.gd")
const State := preload("res://game/weather_state.gd")
const Board := preload("res://game/station_board.gd")
const Notes := preload("res://game/station_announcements.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const ROOT := "res://assets/sounds/life/"
## The mixer's channel; the two under it send to it: what is outside the listener's coach or
## cab (muffled by the shell) and what is inside with them.
const BUS := "LifeSound"
const BUS_OUT := "LifeOutside"
const BUS_IN := "LifeInside"
const SHOTS := 6            # one-shots at once
const PLACED := 2           # placed loops at once (a crossing's bell, an engine, tube lights, a snorer, a loudspeaker)
const VOICES := 12          # SHOTS + PLACED + two crowd beds + the coach's talk + its fans
const TICK := .1
const SCAN := .5
## Under the station's announcements everything here drops by this much.
const DUCK_DB := -9.0
const CELL := 256.0         # the lineside's grain: one possible sound a cell
const CROSSING_RANGE := 420.0

## Each kind's level (dB on the bank's -20 dBFS), the distance at which it is that loud (m)
## and how far it carries (m). Set against the game's own mix (docs/weather-sounds.md: a
## passing express about -24 dBFS, a coach's running sound about -28): a vendor two metres
## away near -30, the crowd under him, birds and dogs well under that.
const KIND := {
	call = [-9.0, 2.5, 70.0], shout = [-11.0, 3.0, 80.0], glass = [-21.0, 2.0, 30.0], trolley = [-11.0, 4.0, 70.0],
	whistle = [-8.0, 8.0, 220.0], crow = [-14.0, 8.0, 160.0], koel = [-18.0, 15.0, 260.0], dog = [-12.0, 10.0, 220.0],
	sparrows = [-22.0, 5.0, 45.0], pigeons = [-24.0, 4.0, 30.0], bell = [-7.0, 10.0, 260.0], horn = [-5.0, 12.0, 300.0],
	idle = [-18.0, 6.0, 70.0], cycle = [-18.0, 5.0, 70.0], kids = [-6.0, 10.0, 160.0], cooker = [-18.0, 10.0, 130.0],
	temple = [-17.0, 20.0, 360.0], church = [-15.0, 30.0, 520.0], melody = [-16.0, 25.0, 420.0], hum = [-30.0, 3.0, 18.0],
	melam = [-14.0, 30.0, 460.0], crickets = [-31.0, 14.0, 60.0], wings = [-18.0, 5.0, 45.0],
	song = [-21.0, 10.0, 120.0], kite = [-18.0, 20.0, 300.0], rooster = [-14.0, 12.0, 220.0], cow = [-15.0, 10.0, 180.0], goat = [-16.0, 8.0, 120.0], say = [-17.0, 2.0, 14.0],
	# The crowd is all along the platform: as loud anywhere within 25 m of its two places.
	murmur = [-16.0, 25.0, 200.0], crowd = [-14.0, 25.0, 220.0],
	snore = [-16.0, 2.0, 14.0], phone = [-16.0, 2.0, 18.0], baby = [-14.0, 3.0, 22.0], cough = [-15.0, 2.0, 14.0],
	aisle = [-13.0, 2.0, 22.0], tin = [-21.0, 2.0, 14.0],
}
## Which mixer level a kind is under (audio_preferences.gd): the rest are "life", the platform's.
const LINE := ["crow", "koel", "dog", "sparrows", "pigeons", "wings", "bell", "horn", "idle", "cycle", "kids", "cooker", "temple", "church", "melody", "melam", "crickets", "rooster", "cow", "goat", "kite", "song"]
const COACH := ["snore", "phone", "baby", "cough", "aisle", "tin", "talk", "fan", "say"]
## The coach's own beds (not placed): fellow passengers talking, the ceiling fans.
const TALK_DB := -23.0
const TALK_AC_DB := -9.0    # on top, in an air-conditioned coach: fewer people, carpets, curtains
const FAN_DB := -27.0

## On unless TRAIN_GAME_NO_LIFE_SOUND is set. To keep it off until it has been heard, make
## DEFAULT_ON false: TRAIN_GAME_LIFE_SOUND=1 then switches it on for a run.
const DEFAULT_ON := true
static var enabled: bool = OS.get_environment("TRAIN_GAME_NO_LIFE_SOUND").is_empty() and (DEFAULT_ON or OS.get_environment("TRAIN_GAME_LIFE_SOUND") == "1")
static var _stats: bool = OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"
## Three sounds nobody has heard and that are the likeliest to be wrong are in the bank but
## not played unless TRAIN_GAME_LIFE_SOUND_EXTRAS=1: the far loudspeaker's tune, the festival
## drums and the crying baby (docs/life-sound.md, "Not verified").
static var extras: bool = OS.get_environment("TRAIN_GAME_LIFE_SOUND_EXTRAS") == "1"
static var _bank := {}
static var _crossing_cells := {}
static var _crossings_loaded := false

var game
## Tests: the node takes `ctx` as given instead of reading a game.
var manual := false
## Where the listener is and what is around, refreshed by _sense(): see _blank().
var ctx := {}
## Checks read these: every sound started ({kind, name, at}), the most voices at once.
var log: Array = []
var most_voices := 0
var last_process_ms := 0.0
var gains := {murmur = 0.0, crowd = 0.0, talk = 0.0, fan = 0.0}

var _shots: Array = []       # [{player, kind, abs, car, local, sweep, pitch, mover}]
var _placed: Array = []      # [{player, key, gain, target, abs, car, local, sweep}]
var _beds := {}              # murmur, crowd (placed); talk, fan (not placed)
var _streams := {}
var _filter: AudioEffectLowPassFilter
var _clock := 0.0
var _accum := 0.0
var _scan := 0.0
var _paused := false
var _rng := RandomNumberGenerator.new()
var _due := {}               # kind -> the clock second its next chance comes
var _vendors: Array = []     # movers: {abs, dir, speed, walked, length, vendor, take, next, pitch, car, local, shot}
var _stood := {}             # train id -> true while it stands near
var _cells := {}             # lineside cell -> the clock second it last sounded
var _last_state := 0
var _open_rush := 0
var _duck := 0.0
var _busy := 0.0
var _moving_things := 0
var _usec := 0
var _frames := 0
var _worst := 0
var _report := 0.0
var _loading: Array = []     # files asked of the loader's threads, not yet in
var _levels := {life = 1.0, life_line = 1.0, life_coach = 1.0}
var _announcer: Node = null
var _turn := 0
var _last_pick := {}
var _site_a := Vector3.ZERO  # the platform screens nearest and next nearest the listener (absolute)
var _site_b := Vector3.ZERO
var _events_due := false
var _far_cell := Vector2i(1 << 30, 0)
var _far: Array = []         # the loudspeaker or drums of the cells around: [kind, absolute place]
var _quiet_for := 0.0
var _last_crossing := Vector3.INF
var _out := -1
var _main := -1
var _out_db := 1000.0
var _main_db := 1000.0
var _say_at := Vector3.ZERO
var _slow_said := 0
var _t_sense := 0
var _t_events := 0
var _t_mix := 0
var _near_trains: Array = [] # the trains drawn near, as level_crossing_view.gd crossing_state() reads them
var _want: Array = []        # the placed loops wanted this pass (reused)

static func bank() -> Dictionary:
	if _bank.is_empty():
		var path := ROOT + "bank.json"
		if FileAccess.file_exists(path):
			var data = JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary: _bank = data
	return _bank

## The level crossings by 512 m cell: [{point (absolute), road, track, traffic 0..1}].
static func crossing_cells() -> Dictionary:
	if _crossings_loaded: return _crossing_cells
	_crossings_loaded = true
	var path := Gates.sites_path()
	if not FileAccess.file_exists(path): return _crossing_cells
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary: return _crossing_cells
	for row: Dictionary in data.get("crossings", []):
		var point := Vector3(row.point[0], row.point[1], row.point[2])
		var cell := Vector2i(floori(point.x / 512.0), floori(point.z / 512.0))
		if not _crossing_cells.has(cell): _crossing_cells[cell] = []
		_crossing_cells[cell].append({point = point, road = Vector3(row.road[0], 0, row.road[1]).normalized(),
			track = Vector2(row.track[0], row.track[1]), traffic = road_traffic(str(row.get("highway", "")))})
	return _crossing_cells

## How much road traffic waits at a crossing of this kind of road, 0..1.
static func road_traffic(highway: String) -> float:
	if highway in ["trunk", "primary", "secondary"]: return 1.0
	if highway == "tertiary": return .8
	if highway in ["unclassified", "residential"]: return .5
	return .15

## How much of the day's bustle there is at this hour, 0..1: full from six to nine at
## night, a little in the small hours.
static func day_of(hour: float) -> float:
	return maxf(.12, minf(smoothstep(4.5, 6.5, hour), 1.0 - smoothstep(21.0, 23.5, hour)))

## Daylight for birds and children, 0..1.
static func light_of(hour: float) -> float:
	return minf(smoothstep(5.6, 6.4, hour), 1.0 - smoothstep(18.0, 18.8, hour))

## The small birds' singing, 0..1: full at first light, a little through the day, again as
## they go to roost.
static func song_of(hour: float) -> float:
	var dawn := minf(smoothstep(5.4, 5.9, hour), 1.0 - smoothstep(6.8, 7.8, hour))
	var dusk := .5 * minf(smoothstep(17.3, 17.8, hour), 1.0 - smoothstep(18.3, 18.8, hour))
	return maxf(maxf(dawn, dusk), .12 * light_of(hour))

## A platform's crowd, 0..1: by the hour, the station's size, and the trains: one standing
## there, one coming in.
static func busy_of(hour: float, platforms: int, standing: int, arriving: bool) -> float:
	var size := clampf(.35 + .13 * platforms, .4, 1.0)
	var trains := .45 + (.4 if standing > 0 else 0.0) + (.15 if standing > 1 else 0.0) + (.25 if arriving else 0.0)
	return clampf(day_of(hour) * size * trains, 0.0, 1.0)

## What a lineside cell may sound, by its place alone: {kind, at (offset in the cell, m)}.
## About half the cells are silent; the rest are a village's sounds in Kerala's ribbon of
## houses along the line.
static func cell_sound(cell: Vector2i) -> Dictionary:
	var h := (cell.x * 73856093) ^ (cell.y * 19349663)
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	var roll := h % 100
	var at := Vector2(float((h >> 8) % 200) + 28.0, float((h >> 16) % 200) + 28.0)
	var kind := ""
	if roll < 15: kind = "crow"
	elif roll < 25: kind = "dog"
	elif roll < 34: kind = "kids"
	elif roll < 40: kind = "koel"
	elif roll < 46: kind = "cooker"
	elif roll < 51: kind = "cycle"
	elif roll < 55: kind = "temple"
	elif roll < 58: kind = "church"
	elif roll < 60: kind = "melody"
	elif roll < 62: kind = "melam"
	elif roll < 66: kind = "rooster"
	elif roll < 71: kind = "cow"
	elif roll < 75: kind = "goat"
	elif roll < 78: kind = "kite"
	return {kind = kind, at = at}

## Whether that sound is made at this hour, in this rain, heard from a train going by at
## `speed` m/s (children shout at trains, not at people standing about).
static func cell_plays(kind: String, hour: float, rain: float, speed: float) -> bool:
	var light := light_of(hour)
	match kind:
		"crow": return light > .5 and rain < .3
		"koel": return rain < .2 and ((hour > 5.5 and hour < 10.0) or (hour > 16.0 and hour < 18.6))
		"kids": return light > .6 and rain < .5 and speed > 5.0 and hour > 7.0
		"dog": return true
		"cooker": return (hour > 6.3 and hour < 8.6) or (hour > 11.4 and hour < 13.2) or (hour > 18.4 and hour < 20.2)
		"cycle": return light > .3 and rain < .5
		"temple": return (hour > 5.2 and hour < 8.0) or (hour > 17.4 and hour < 19.6)
		"church": return (hour > 5.9 and hour < 7.2) or (hour > 17.8 and hour < 18.6)
		"melody": return extras and ((hour > 6.0 and hour < 9.0) or (hour > 17.0 and hour < 20.0))
		"melam": return extras and hour > 17.5 and hour < 21.5 and rain < .4
		"rooster": return hour > 4.8 and hour < 7.5 and rain < .5
		"cow": return light > .3
		"goat": return light > .5 and rain < .3
		"kite": return light > .6 and rain < .3
	return false

## What is sold when: the morning's papers, meals at meal times, roasted nuts from the
## afternoon on; tea, snacks and water all day.
static func sold_at(what: String, hour: float) -> bool:
	match what:
		"paper": return hour > 4.5 and hour < 11.0
		"meals": return (hour > 11.3 and hour < 14.6) or (hour > 18.8 and hour < 21.6)
		"nuts": return hour > 14.5 and hour < 22.5
	return true

## The shell between the listener and the world outside: (gain, low-pass Hz).
static func shell_of(space: Dictionary) -> Vector2:
	if not bool(space.get("inside", false)): return Vector2(1.0, 20000.0)
	return Space.response(space, false, "life")

static func _blank() -> Dictionary:
	return {ear = Vector3.ZERO, origin = Vector3.ZERO, hour = 12.0, rain = 0.0, wet = 0.0, shell = Vector2(1.0, 20000.0), velocity = Vector3.ZERO,
		tunnel = 0.0, announcing = false,
		# The coach the listener rides in: {car (Node3D), local (Vector3), open (bool), speed}.
		coach = {},
		# The station: {code, tamil, platforms, sites [absolute Vector3]}.
		station = {},
		# Trains standing near: [{id, at (absolute, the car nearest), axis, side, distance, hauled, tail}].
		standing = [], arriving = false,
		# Trains that have just started away: [{tail (absolute), hauled}].
		started = [],
		# The nearest crossing: {point (absolute), road, state, traffic}.
		crossing = {},
		# The platform's own tea and snack sellers near the listener, where the station has
		# them (game/platform_life.gd): [{node, actor, role, seed}]; has_sellers: it has some.
		# platform_life: that feature is running, so a platform without sellers has no calls.
		# people: how many it has put on the awake platforms (a halt has none: no crowd to hear).
		sellers = [], has_sellers = false, platform_life = false, people = 0}

func _ready() -> void:
	_rng.seed = 90531
	if not manual: _rng.randomize()    # a journey does not start with the same vendor every time
	ctx = _blank()
	var main := Prefs.bus(BUS, "TrainOutput")
	var outside := Prefs.bus(BUS_OUT, BUS)
	Prefs.bus(BUS_IN, BUS)
	for i in AudioServer.get_bus_effect_count(outside):
		if AudioServer.get_bus_effect(outside, i) is AudioEffectLowPassFilter: _filter = AudioServer.get_bus_effect(outside, i)
	if _filter == null:
		_filter = AudioEffectLowPassFilter.new(); _filter.cutoff_hz = 20000.0; _filter.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(outside, _filter)
	AudioServer.set_bus_volume_db(main, 0.0)
	# The bank is read off the main thread (150 small files: most of a second on a busy PC);
	# a sound not yet in is simply not played. By hand (tests) it is read at once.
	var files: Dictionary = bank().get("files", {})
	for name: String in files:
		var path := ROOT + name + ".wav"
		if not ResourceLoader.exists(path): continue
		if manual: _take(name, load(path))
		elif ResourceLoader.load_threaded_request(path) == OK: _loading.append(name)
	for k in SHOTS:
		_shots.append({player = _player3d(), kind = "", abs = Vector3.ZERO, car = null, local = Vector3.ZERO, sweep = false, pitch = 1.0, mover = -1, until = -1.0})
	for k in PLACED:
		_placed.append({player = _player3d(), key = "", gain = 0.0, target = 0.0, abs = Vector3.ZERO, car = null, local = Vector3.ZERO, sweep = false, level = 0.0})
	for key in ["murmur", "crowd"]:
		var p := _player3d()
		p.unit_size = float(KIND[key][1]); p.max_distance = float(KIND[key][2])
		_beds[key] = p
	for key in ["talk", "fan"]:
		var p := AudioStreamPlayer.new(); p.bus = BUS_IN; p.volume_db = -80.0
		add_child(p); _beds[key] = p
	crossing_cells()
	_due = {vendor = 2.0, crow = 4.0, sparrows = 6.0, pigeons = 20.0, dog = 30.0, trolley = 25.0, glass = 8.0, horn = 1.0, cell = 0.0,
		phone = 50.0, cough = 20.0, baby = 140.0, aisle = 35.0, tin = 15.0, say = 12.0, forecourt = 9.0, wings = 5.0, kite = 40.0, song = 3.0}

const BED_FILE := {murmur = "babble-platform", crowd = "babble-crowd", talk = "babble-coach", fan = "fan"}

## A file of the bank is in: loops are marked.
func _take(name: String, stream: AudioStreamWAV) -> void:
	if stream == null: return
	if bool(bank().files[name].get("loop", false)) and not name.begins_with("sparrows"):
		SoundLoop.over(stream)
	_streams[name] = stream

## A few of the files asked for at the start, as the loader finishes them.
func _collect() -> void:
	for k in mini(4, _loading.size()):
		var name: String = _loading[-1 - k] if k < _loading.size() else ""
		var path := ROOT + name + ".wav"
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		if status == ResourceLoader.THREAD_LOAD_LOADED: _take(name, ResourceLoader.load_threaded_get(path))
		_loading.remove_at(_loading.size() - 1 - k)
		return

func _player3d() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = BUS_OUT; p.volume_db = -80.0; p.max_db = 0.0; p.area_mask = 0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	# Godot's own "distance" low-pass goes by the level, volume_db included: at -25 dB it took
	# 15 dB off a cricket. Off: the far sounds' files are dull already.
	p.attenuation_filter_cutoff_hz = 20500.0; p.max_polyphony = 1
	add_child(p)
	return p

## The mixer's level for a kind, as a gain (0 when muted).
func level_of(kind: String) -> float:
	return float(_levels.life_line if kind in LINE else (_levels.life_coach if kind in COACH else _levels.life))

func _set_kind(p: AudioStreamPlayer3D, kind: String) -> void:
	var spec: Array = KIND[kind]
	p.volume_db = float(spec[0]) + linear_to_db(maxf(level_of(kind), .0001)); p.unit_size = float(spec[1]); p.max_distance = float(spec[2])
	# Never louder than at its own distance (Godot's max_db caps volume and nearness together:
	# left at 0 a vendor half a metre off was 14 dB over his level).
	p.max_db = p.volume_db

func _exit_tree() -> void:
	for s in _shots: s.player.stop()
	for s in _placed: s.player.stop()
	for key in _beds: _beds[key].stop()
	if _stats and _frames > 0: _print_stats()

func _print_stats() -> void:
	print("LIFE_SOUND main thread: average %.4f ms a frame, worst %.3f ms, %d frames, most voices %d" % [_usec * .001 / maxi(1, _frames), _worst * .001, _frames, most_voices])

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_frame(delta)
	var took := Time.get_ticks_usec() - began
	last_process_ms = took * .001
	if _stats:
		_usec += took; _frames += 1; _worst = maxi(_worst, took); _report += delta
		if took > 500 and _slow_said < 12:
			_slow_said += 1
			print("LIFE_SOUND slow frame: %.3f ms (sense %.3f, events %.3f, mix %.3f) at %s" % [took * .001, _t_sense * .001, _t_events * .001, _t_mix * .001, str(ctx.station.get("code", "-"))])
		_t_sense = 0; _t_events = 0; _t_mix = 0
		if _report > 20.0:
			_report = 0.0; _print_stats()

func _frame(delta: float) -> void:
	if not _loading.is_empty(): _collect()
	if (game == null and not manual) or _streams.is_empty(): return
	var quiet := _quiet()
	if quiet != _paused:
		_paused = quiet
		for s in _shots: s.player.stream_paused = quiet
		for s in _placed: s.player.stream_paused = quiet
		for key in _beds: _beds[key].stream_paused = quiet
	if quiet:
		if not manual and int(game.get("time_scale")) != 1: _quiet_for += delta
		return
	if _quiet_for > 1.0:
		# After fast-forwarding the world has moved on: nothing picks up mid-call.
		for s in _shots:
			s.until = -1.0; s.player.stop()
		_vendors.clear()
	_quiet_for = 0.0
	_clock += delta
	if _moving_things > 0: _move()
	_accum += delta
	if _accum < TICK: return
	var step := _accum
	_accum = 0.0
	_scan -= step
	var t0 := Time.get_ticks_usec()
	if _scan <= 0.0:
		_scan = SCAN
		# Looking and starting are not done in the same frame: the events follow a pass later.
		if manual: _events()
		else:
			_sense(); _events_due = true
		_t_sense = Time.get_ticks_usec() - t0
	elif not manual:
		_sense_fast()
		if _events_due:
			_events_due = false
			var t1 := Time.get_ticks_usec()
			_events()
			_t_events = Time.get_ticks_usec() - t1
	var t2 := Time.get_ticks_usec()
	_mix(step)
	_t_mix = Time.get_ticks_usec() - t2

## Paused, loading, fast-forwarding, or the diagnostic track reference: nothing sounds.
func _quiet() -> bool:
	if manual: return false
	if game.get("paused") == true or game.get("_geographic_loading") == true: return true
	if int(game.get("time_scale")) != 1: return true
	var options = game.get("audio_options")
	return options != null and options.reference

# ------------------------------------------------------------------ what is around

## Ten times a second: the listener's place and shell only.
func _sense_fast() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or game.get("wv") == null: return
	var origin: Vector3 = game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO
	ctx.origin = origin; ctx.ear = camera.global_position + origin
	var space: Dictionary = game.audio_space if game.audio_space is Dictionary else {}
	ctx.shell = shell_of(space)
	ctx.velocity = space.get("velocity", Vector3.ZERO)
	ctx.tunnel = float(space.get("tunnel", 0.0))
	if _announcer == null or not is_instance_valid(_announcer): _announcer = get_parent().get_node_or_null("StationAnnouncer") if get_parent() != null else null
	ctx.announcing = _announcer != null and not (_announcer.get("_now") as Array).is_empty()
	# The coach ridden in (not a locomotive's cab).
	var coach: Dictionary = ctx.coach
	coach.clear()
	if bool(space.get("inside", false)) and game.tv != null and not str(space.get("model", "")) in Stock.LOCOMOTIVES:
		var index := int(space.get("car", 0))
		var mode: int = game.cam.mode
		var walking: bool = game.walker != null and game.walker.active
		if (mode == 2 or walking) and index >= 0 and index < game.tv.cars.size():
			coach.car = game.tv.cars[index]; coach.local = space.get("position", Vector3.ZERO)
			coach.open = Space.open_coach(str(space.model)); coach.speed = absf(float(game.train.speed))

## Twice a second, by turns (so each is looked at once a second): the station and its
## sellers; the trains standing at it and the nearest crossing.
func _sense() -> void:
	_sense_fast()
	var world = game.get("world")
	if world == null or game.get("wv") == null: return
	ctx.hour = fposmod(float(world.clock_seconds()), 86400.0) / 3600.0
	ctx.rain = float(State.rain); ctx.wet = float(State.wetness)
	var origin: Vector3 = ctx.origin
	var ear: Vector3 = ctx.ear
	var here: Vector3 = ear - origin
	# The station.
	var station: Dictionary = ctx.station
	var boards = game.get("station_boards")
	# Which station: once a second (it walks the list of stations).
	_turn += 1
	var code: String = str(station.get("code", ""))
	if boards == null or not game.geographic_drive: code = ""
	# The station the boards themselves hold live (they look every two seconds, and working
	# out a station's screens costs milliseconds: not twice). Without that, their rule asked here.
	elif boards.get("_live") is String: code = boards.get("_live")
	elif _turn % 4 == 0: code = boards._nearest_station(here) if boards.has_method("_nearest_station") else ""
	if code != str(station.get("code", "")):
		station.clear()
		if not code.is_empty():
			var st: Dictionary = Board.station(world, code)
			station.quiet = preload("res://game/station_calls.gd").quiet(world.graph, st)
			station.code = code; station.tamil = Notes.tamil(st); station.platforms = (st.get("platform_tracks", []) as Array).size()
			station.sites = []
	# Where its screens hang, kept absolute: asked once (after a rebase the boards work them
	# out again, which costs milliseconds; an absolute place does not move).
	if not code.is_empty() and (station.sites as Array).is_empty():
		var sites: Array = station.sites
		for site in boards.sites(code): sites.append((site.p as Vector3) + origin)
	if _turn % 2 == 1:
		_find_sellers(here)
		return
	# Trains standing, coming in and starting away.
	var standing: Array = ctx.standing
	standing.clear()
	var started: Array = ctx.started
	started.clear()
	ctx.arriving = false
	var seen := 0
	for id in game.train_views:
		var view = game.train_views[id]
		if view == null or not is_instance_valid(view) or view.cars.is_empty(): continue
		var train = world.trains.get(id)
		if train == null: continue
		# Most trains drawn are far off: the line from head to tail tells.
		var from: Vector3 = (view.cars[0] as Node3D).global_position
		var to: Vector3 = (view.cars[-1] as Node3D).global_position
		if Geometry3D.get_closest_point_to_segment(here, from, to).distance_squared_to(here) > 420.0 * 420.0:
			_stood.erase(id); continue
		var best := INF; var car: Node3D = null
		for c: Node3D in view.cars:
			var d := c.global_position.distance_squared_to(here)
			if d < best: best = d; car = c
		if best > 350.0 * 350.0:
			_stood.erase(id); continue
		seen += 1
		var speed := absf(float(train.speed))
		var hauled: bool = view.get("formation") is Array and not view.formation.is_empty() and str(view.formation[0].model) in Stock.LOCOMOTIVES
		if speed < .3:
			if code.is_empty(): continue
			_stood[id] = true
			var side := 1.0
			if not (station.sites as Array).is_empty():
				var nearest: Vector3 = station.sites[0]
				for site: Vector3 in station.sites:
					if site.distance_squared_to(ear) < nearest.distance_squared_to(ear): nearest = site
				side = 1.0 if car.to_local(nearest - origin).x >= 0.0 else -1.0
			standing.append({id = id, at = car.global_position + origin, axis = car.global_basis.z.normalized(), across = car.global_basis.x.normalized(),
				side = side, distance = sqrt(best), hauled = hauled})
		else:
			if _stood.has(id):
				_stood.erase(id)
				started.append({tail = (view.cars[-1] as Node3D).global_position + origin, hauled = hauled})
			if speed < 14.0 and not code.is_empty(): ctx.arriving = true
	if seen == 0: _stood.clear()
	# The nearest level crossing.
	var crossing: Dictionary = ctx.crossing
	crossing.clear()
	var cells := crossing_cells()
	var mine := Vector2i(floori(ear.x / 512.0), floori(ear.z / 512.0))
	var best_d := CROSSING_RANGE * CROSSING_RANGE
	var found: Dictionary = {}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for row: Dictionary in cells.get(mine + Vector2i(dx, dz), []):
				var d: float = Vector2(row.point.x - ear.x, row.point.z - ear.z).length_squared()
				if d < best_d: best_d = d; found = row
	if not found.is_empty():
		# The gates' own list of trains while they keep it fresh; else the trains drawn near.
		var trains: Array = Gates.last_trains
		if Time.get_ticks_msec() - Gates.last_trains_msec > 1500:
			trains = _near_trains
			trains.clear()
			for id in game.train_views:
				var train = world.trains.get(id)
				if train == null or (train.path as Array).is_empty(): continue
				var head: Vector3 = world.graph.position(train.path[0].edge, train.head_s)
				var heading: Vector3 = world.graph.tangent(train.path[0].edge, train.head_s, train.path[0].dir)
				trains.append({head = Vector2(head.x, head.z), heading = Vector2(heading.x, heading.z).normalized(), length = train.length, speed = train.speed, moving = train.speed > .3})
		crossing.point = found.point; crossing.road = found.road; crossing.traffic = found.traffic
		crossing.state = Gates.crossing_state(Vector2(found.point.x, found.point.z), found.track, trains)

## The sellers the platform draws (docs/platform-life.md), if that feature is there and
## awake: the calls then come from the men you can see. Read only, and only by name: without
## it (or if it changes) the vendors are placed by this file's own rule (_vendor_spawn).
func _find_sellers(here: Vector3) -> void:
	var sellers: Array = ctx.sellers
	sellers.clear()
	ctx.has_sellers = false
	ctx.platform_life = false
	ctx.people = 0
	var manager := get_tree().root.get_node_or_null("PlatformLifeManager")
	if manager == null: return
	var near = manager.get("_near")
	if not near is Array: return
	ctx.platform_life = true
	for station in near:
		if not is_instance_valid(station) or not station is Node3D or not station.is_inside_tree(): continue
		var actors = station.get("actors")
		if not actors is Array: continue
		ctx.people = int(ctx.people) + (actors as Array).size()
		for actor in actors:
			if actor == null: continue
			var role = actor.get("role")
			if role != "tea" and role != "snack": continue
			var pos = actor.get("pos")
			if not pos is Vector3: continue
			ctx.has_sellers = true
			if ((station as Node3D).global_transform * (pos as Vector3)).distance_squared_to(here) > 75.0 * 75.0: continue
			sellers.append({node = station, actor = actor, role = str(role), seed = float(actor.get("person_seed"))})

# ------------------------------------------------------------------ what happens

func _chance(key: String, low: float, high: float) -> bool:
	if _clock < float(_due.get(key, 0.0)): return false
	_due[key] = _clock + _rng.randf_range(low, high)
	return true

## One of a group's sounds, never the one picked last from it.
func _pick(group: String) -> String:
	var names: Array = bank().get("groups", {}).get(group, [])
	if names.is_empty(): return ""
	var index := _rng.randi() % names.size()
	if names.size() > 1 and str(names[index]) == str(_last_pick.get(group, "")): index = (index + 1) % names.size()
	_last_pick[group] = names[index]
	return str(names[index])

## Twice a second: starts what is due. Everything is rare; most passes start nothing.
func _events() -> void:
	var hour: float = ctx.hour
	var day := day_of(hour)
	var light := light_of(hour)
	var rain: float = ctx.rain
	var ear: Vector3 = ctx.ear
	var station: Dictionary = ctx.station
	var heard: float = (ctx.shell as Vector2).x * (1.0 - float(ctx.tunnel))
	var at_station := not station.is_empty() and not (station.sites as Array).is_empty()
	_busy = 0.0
	if at_station:
		_busy = busy_of(hour, int(station.platforms), (ctx.standing as Array).size(), bool(ctx.arriving))
		# Where the platform's people are drawn, a deserted halt is quiet and a staffed station full.
		if bool(ctx.platform_life): _busy *= clampf(.3 + float(ctx.people) / 14.0, .3, 1.0)
		# No train of the day calls: no crowd to murmur, no autos hooting, nobody at the tea stall.
		var quiet: bool = station.get("quiet", false)
		if quiet: _busy = 0.0
		var sites: Array = station.sites
		# The two screens nearest the listener: where the crowd's two beds are, and the lamp.
		var near: Vector3 = sites[0]; var second: Vector3 = sites[0]
		var d1 := INF; var d2 := INF
		for site: Vector3 in sites:
			var d := site.distance_squared_to(ear)
			if d < d1: d2 = d1; second = near; d1 = d; near = site
			elif d < d2: d2 = d; second = site
		_site_a = near; _site_b = second
		# The guard's whistle as a hauled train starts away.
		for item: Dictionary in ctx.started:
			if bool(item.hauled) and (item.tail as Vector3).distance_to(ear) < 260.0:
				_shot("whistle", _pick("whistle"), (item.tail as Vector3) + Vector3(0, 2.2, 0))
		if heard > .03:
			if bool(ctx.has_sellers): _bind_sellers()
			elif not bool(ctx.platform_life) and not quiet: _vendor_spawn(day)
			var roof := near + Vector3(_rng.randf_range(-14, 14), _rng.randf_range(1.5, 4.0), _rng.randf_range(-14, 14))
			if light > .5 and rain < .3 and _chance("crow", 18.0, 55.0): _shot("crow", _pick("crow"), roof + Vector3(0, 3, 0))
			if light > .4 and rain < .5 and _chance("sparrows", 14.0, 40.0): _shot("sparrows", _pick("sparrows"), roof)
			if light > .4 and _chance("pigeons", 40.0, 110.0): _shot("pigeons", _pick("pigeons"), roof)
			# Kites wheel over the town.
			if light > .6 and rain < .3 and _chance("kite", 70.0, 220.0):
				_shot("kite", _pick("kite"), near + Vector3(_rng.randf_range(-45, 45), _rng.randf_range(18.0, 35.0), _rng.randf_range(-45, 45)))
			# A train running in puts the pigeons up.
			if light > .3 and bool(ctx.arriving) and _chance("wings", 35.0, 90.0): _shot("wings", _pick("wings"), roof)
			if _chance("dog", lerpf(60.0, 150.0, day), lerpf(140.0, 320.0, day)):
				_shot("dog", "dog-2" if day < .5 else _pick("dog"), near + Vector3(_rng.randf_range(-70, 70), -2.0, _rng.randf_range(-70, 70)))
			if _busy > .3 and _chance("trolley", 80.0, 220.0):
				# Somewhere along the station, not beside the listener: no trolley is drawn moving.
				var bearing := _rng.randf_range(0.0, TAU)
				var where := near + Vector3(cos(bearing), 0, sin(bearing)) * _rng.randf_range(22.0, 55.0) + Vector3(0, -2.2, 0)
				_shot("trolley", _pick("trolley"), where)
				if _rng.randf() < .6 and not bool(ctx.announcing): _shot("shout", _pick("shout-ta" if bool(station.tamil) else "shout-ml"), where)
			# The road outside: autos and cars hooting in the forecourt.
			if day > .3 and not quiet and _chance("forecourt", 12.0, 40.0):
				var turn := _rng.randf_range(0.0, TAU)
				_shot("horn", _pick("horn-small" if _rng.randf() < .7 else "horn-car"), near + Vector3(cos(turn), 0, sin(turn)) * _rng.randf_range(60.0, 110.0) + Vector3(0, -2.0, 0))
			# The tea stall, by the screen nearest the station's middle.
			if day > .2 and not quiet and _chance("glass", lerpf(60.0, 25.0, _busy), lerpf(120.0, 60.0, _busy)):
				_shot("glass", _pick("glass"), (sites[sites.size() / 2] as Vector3) + Vector3(2.0, -1.8, 1.0))
	# The crossing: horns while the gates are shut, a burst as they open.
	var crossing: Dictionary = ctx.crossing
	var state := int(crossing.get("state", Gates.STATE_OPEN)) if not crossing.is_empty() else Gates.STATE_OPEN
	if not crossing.is_empty():
		var traffic: float = float(crossing.traffic) * lerpf(.25, 1.0, day)
		# Another crossing is the nearest now: its state is not a change of state.
		if (crossing.point as Vector3) != _last_crossing:
			_last_crossing = crossing.point; _last_state = state; _open_rush = 0
		if state != Gates.STATE_OPEN and _last_state == Gates.STATE_OPEN: _due.horn = _clock + _rng.randf_range(3.0, 7.0)
		if state == Gates.STATE_OPEN and _last_state == Gates.STATE_CLOSED and traffic > .2:
			_open_rush = 2 + int(traffic * 3.0); _due.horn = _clock + _rng.randf_range(.4, 1.5)
		var wanted := false
		if state != Gates.STATE_OPEN: wanted = _chance("horn", lerpf(14.0, 4.0, traffic), lerpf(30.0, 10.0, traffic))
		elif _open_rush > 0 and _chance("horn", .5, 1.4):
			_open_rush -= 1; wanted = true
		if wanted and heard > .02:
			var side := 1.0 if _rng.randf() < .5 else -1.0
			var at: Vector3 = (crossing.point as Vector3) + (crossing.road as Vector3) * side * _rng.randf_range(9.0, 34.0) + Vector3(0, 1.0, 0)
			var roll := _rng.randf()
			var group := "horn-small" if roll < .55 else ("horn-car" if roll < .8 + .1 * (1.0 - traffic) else "horn-big")
			if roll > .93 and light > .3: _shot("cycle", "cycle-bell", at, true)
			else: _shot("horn", _pick(group), at, true)
	else: _open_rush = 0
	_last_state = state
	(ctx.started as Array).clear()
	# Small birds in the trees, wherever there is daylight and the listener is not rushing by:
	# a robin's whistled phrase, a bulbul, a tailorbird; many at first light.
	var singing := song_of(hour)
	if singing > .01 and rain < .3 and heard > .04 and (ctx.velocity as Vector3).length() < 14.0 and _chance("song", lerpf(45.0, 4.0, singing), lerpf(120.0, 10.0, singing)):
		var bearing := _rng.randf_range(0.0, TAU)
		_shot("song", _pick("song"), ear + Vector3(cos(bearing), 0, sin(bearing)) * _rng.randf_range(9.0, 40.0) + Vector3(0, _rng.randf_range(2.0, 8.0), 0))
	# The lineside between stations: one cell's sound at a time.
	if not at_station and heard > .04 and _chance("cell", 3.0, 7.0):
		var mine := Vector2i(floori(ear.x / CELL), floori(ear.z / CELL))
		var speed: float = (ctx.velocity as Vector3).length()
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell := mine + Vector2i(dx, dz)
				var sound := cell_sound(cell)
				var kind: String = sound.kind
				if kind.is_empty() or kind in ["melody", "melam"]: continue
				if _clock - float(_cells.get(cell, -1000.0)) < 120.0: continue
				var at := Vector3(cell.x * CELL + (sound.at as Vector2).x, ear.y + 1.0, cell.y * CELL + (sound.at as Vector2).y)
				if Vector2(at.x - ear.x, at.z - ear.z).length() > float(KIND[kind][2]) * .6: continue
				if not cell_plays(kind, hour, rain, speed): continue
				# Children, a dog, a cyclist, a goat come to the line when a train passes: a little
				# ahead and to one side, so the train runs up to them and leaves them behind.
				if speed > 5.0 and kind in ["kids", "dog", "cycle", "goat"]:
					var along: Vector3 = (ctx.velocity as Vector3) / speed
					var side := Vector3(-along.z, 0, along.x) * (1.0 if (cell.x + cell.y) % 2 == 0 else -1.0)
					at = ear + along * speed * _rng.randf_range(1.6, 2.6) + side * _rng.randf_range(9.0, 22.0) + Vector3(0, -1.5, 0)
				if _cells.size() > 80: _cells.clear()
				_cells[cell] = _clock
				var name: String = "dog-2" if kind == "dog" and day < .5 else (_pick(kind) if kind not in ["cycle", "temple", "church"] else {cycle = "cycle-bell", temple = "temple-bell", church = "church-bell"}[kind])
				_shot(kind, name, at, speed > 4.0)
				return
	# Inside the coach.
	var coach: Dictionary = ctx.coach
	if not coach.is_empty():
		var open: bool = coach.open
		var awake := day_of(fposmod(hour + .8, 24.0))
		var car: Node3D = coach.car
		var seat := Vector3(_rng.randf_range(-1.1, 1.1), 1.3, clampf((coach.local as Vector3).z + _rng.randf_range(-7.0, 7.0), -10.0, 10.0))
		if _chance("cough", lerpf(90.0, 40.0, awake), lerpf(240.0, 110.0, awake)): _shot("cough", _pick("cough"), Vector3.ZERO, false, car, seat)
		if awake > .3 and _chance("phone", 110.0, 300.0):
			# A phone rings, and is answered.
			if _shot("phone", _pick("phone"), Vector3.ZERO, false, car, seat) >= 0: _due.say = _clock + 3.2; _say_at = seat
		# A neighbour says something that can be followed, over the rest.
		if awake > .4 and _chance("say", 35.0 if open else 90.0, 100.0 if open else 240.0):
			_shot("say", _pick("say"), Vector3.ZERO, false, car, _say_at if _say_at != Vector3.ZERO else seat)
			_say_at = Vector3.ZERO
		if extras and awake > .5 and open and _chance("baby", 280.0, 700.0): _shot("baby", _pick("baby"), Vector3.ZERO, false, car, seat)
		if open and awake > .5 and _chance("aisle", 150.0, 380.0): _aisle_vendor(car, coach.local)

## A vendor starts along the train standing nearest: from one side of the listener to the
## other, calling every few seconds. Two at once by day, one late in the evening.
func _vendor_spawn(day: float) -> void:
	var standing: Array = ctx.standing
	if standing.is_empty() or day < .2: return
	var vendors: Array = bank().get("vendors", {}).get("ta" if bool(ctx.station.get("tamil", false)) else "ml", [])
	if vendors.is_empty(): return
	var walking := 0
	for v: Dictionary in _vendors:
		if v.car == null and v.get("actor") == null: walking += 1
	if walking >= (2 if day > .6 and _busy > .45 else 1): return
	if not _chance("vendor", lerpf(25.0, 5.0, day), lerpf(60.0, 14.0, day)): return
	var train: Dictionary = standing[0]
	for item: Dictionary in standing:
		if float(item.distance) < float(train.distance): train = item
	if float(train.distance) > 120.0: return
	var ear: Vector3 = ctx.ear
	var axis: Vector3 = train.axis
	var along := (ear - (train.at as Vector3)).dot(axis)
	var way := 1.0 if _rng.randf() < .5 else -1.0
	var start: Vector3 = (train.at as Vector3) + axis * (along - way * _rng.randf_range(24.0, 34.0)) + (train.across as Vector3) * float(train.side) * _rng.randf_range(2.9, 3.6) + Vector3(0, 2.3, 0)
	# Another man's voice than the vendor already walking, selling what is sold at this hour.
	var who: Dictionary = vendors[_rng.randi() % vendors.size()]
	for attempt in 12:
		var taken: bool = not sold_at(str(who.get("what", "")), float(ctx.hour))
		for v: Dictionary in _vendors:
			if str(v.vendor.id).get_slice("-", 1) == str(who.id).get_slice("-", 1): taken = true
		if not taken: break
		who = vendors[_rng.randi() % vendors.size()]
	_vendors.append({abs = start, dir = axis * way, speed = _rng.randf_range(1.0, 1.4), walked = 0.0, length = _rng.randf_range(52.0, 66.0),
		vendor = who, take = _rng.randi() % 2, next = _clock + _rng.randf_range(.2, 2.0), pitch = _rng.randf_range(.95, 1.06),
		car = null, local = Vector3.ZERO, shot = -1, kind = "call", id = _next_id()})

## The platform's own sellers near the listener get a voice each (two at most): a tea man
## one of the tea calls, a snack man one of the others, the same man the same voice.
func _bind_sellers() -> void:
	var vendors: Array = bank().get("vendors", {}).get("ta" if bool(ctx.station.get("tamil", false)) else "ml", [])
	if vendors.is_empty(): return
	var bound := 0
	for v: Dictionary in _vendors:
		if v.get("actor") != null: bound += 1
	# Two voices by day, one late at night.
	var most := 2 if day_of(float(ctx.hour)) > .3 else 1
	for seller: Dictionary in ctx.sellers:
		if bound >= most: return
		var already := false
		for v: Dictionary in _vendors:
			if v.get("actor") == seller.actor: already = true
		if already: continue
		var tea: bool = seller.role == "tea"
		var hour: float = ctx.hour
		var mine := vendors.filter(func(v): return bool(v.get("tea", false)) == tea and sold_at(str(v.get("what", "")), hour))
		if mine.is_empty(): mine = vendors
		var index := int(float(seller.seed) * 9973.0) % mine.size()
		for attempt in mine.size():
			var taken := false
			for v: Dictionary in _vendors:
				if str(v.vendor.id).get_slice("-", 1) == str(mine[index].id).get_slice("-", 1): taken = true
			if not taken: break
			index = (index + 1) % mine.size()
		_vendors.append({abs = Vector3.ZERO, dir = Vector3.ZERO, speed = 0.0, walked = 0.0, length = 1.0e9,
			vendor = mine[index], take = _rng.randi() % 2, next = _clock + _rng.randf_range(.5, 4.0), pitch = lerpf(.95, 1.06, fposmod(float(seller.seed) * 7.3, 1.0)),
			car = null, local = Vector3.ZERO, shot = -1, kind = "call", id = _next_id(), actor = seller.actor, node = seller.node})
		bound += 1

## A vendor comes through the coach: along the aisle past the listener.
func _aisle_vendor(car: Node3D, local: Vector3) -> void:
	var hour: float = ctx.hour
	var vendors: Array = (bank().get("vendors", {}).get("ml", []) as Array).filter(func(v): return sold_at(str(v.get("what", "")), hour) and str(v.get("what", "")) != "paper")
	if vendors.is_empty(): return
	for v: Dictionary in _vendors:
		if v.car != null: return
	var way := 1.0 if _rng.randf() < .5 else -1.0
	var from := Vector3(0, 1.5, clampf(local.z - way * 11.0, -10.5, 10.5))
	_vendors.append({abs = Vector3.ZERO, dir = Vector3(0, 0, way), speed = _rng.randf_range(.7, 1.0), walked = 0.0, length = absf(clampf(local.z + way * 11.0, -10.5, 10.5) - from.z),
		vendor = vendors[_rng.randi() % vendors.size()], take = _rng.randi() % 2, next = _clock + .3, pitch = _rng.randf_range(.95, 1.06),
		car = car, local = from, shot = -1, kind = "aisle", id = _next_id()})

## Starts a one-shot at an absolute place, or riding with a coach at `local`. `sweep`: the
## listener's train is passing it, so its pitch follows the Doppler shift every frame.
func _shot(kind: String, name: String, abs: Vector3, sweep: bool = false, car: Node3D = null, local: Vector3 = Vector3.ZERO, pitch: float = 0.0, mover: int = -1) -> int:
	var stream: AudioStream = _streams.get(name)
	if stream == null or level_of(kind) <= 0.0: return -1
	for k in _shots.size():
		var s: Dictionary = _shots[k]
		var p: AudioStreamPlayer3D = s.player
		# A slot is free when its sound's length has run on the game's own clock.
		if _clock < float(s.until): continue
		s.until = _clock + float(bank().files.get(name, {}).get("seconds", 3.0)) / maxf(.5, pitch if pitch > 0.0 else 1.0) + .15
		s.kind = kind; s.abs = abs; s.car = car; s.local = local; s.sweep = sweep; s.mover = mover
		s.pitch = pitch if pitch > 0.0 else _rng.randf_range(.96, 1.05)
		_set_kind(p, kind)
		p.bus = BUS_IN if car != null else BUS_OUT
		p.stream = stream; p.pitch_scale = s.pitch
		p.global_position = car.to_global(local) if car != null and is_instance_valid(car) else abs - (ctx.origin as Vector3)
		p.play()
		log.append({kind = kind, name = name, at = _clock})
		if log.size() > 60: log.pop_front()
		return k
	return -1

# ------------------------------------------------------------------ every pass, every frame

## Ten times a second: the buses, the beds, the placed loops, the walkers, and where each
## playing sound is.
func _mix(step: float) -> void:
	var shell: Vector2 = ctx.shell
	var origin: Vector3 = ctx.origin
	# The buses' places can shift as trains' own buses come and go: looked up again only then.
	if _out < 0 or _out >= AudioServer.bus_count or AudioServer.get_bus_name(_out) != BUS_OUT: _out = AudioServer.get_bus_index(BUS_OUT)
	if _main < 0 or _main >= AudioServer.bus_count or AudioServer.get_bus_name(_main) != BUS: _main = AudioServer.get_bus_index(BUS)
	var out := _out
	var main := _main
	var heard: float = shell.x * (1.0 - float(ctx.tunnel))
	var out_db := linear_to_db(maxf(heard, .0001))
	if absf(out_db - _out_db) > .05:
		_out_db = out_db; AudioServer.set_bus_volume_db(out, out_db)
	if _filter != null and absf(_filter.cutoff_hz - shell.y) > 1.0: _filter.cutoff_hz = shell.y
	_duck = move_toward(_duck, DUCK_DB if bool(ctx.announcing) else 0.0, step * 16.0)
	if not manual and game.get("audio_options") != null:
		for key in _levels: _levels[key] = game.audio_options.gain(key)
	if absf(_duck - _main_db) > .01:
		_main_db = _duck; AudioServer.set_bus_volume_db(main, _duck)
	var ear: Vector3 = ctx.ear
	var hour: float = ctx.hour
	# The crowd on the platform: a few people talking, and the crowd proper as it fills.
	var station: Dictionary = ctx.station
	var murmur := 0.0; var crowd := 0.0
	if not station.is_empty() and not (station.sites as Array).is_empty() and heard > .02:
		(_beds.murmur as AudioStreamPlayer3D).global_position = _site_a - origin + Vector3(0, -1.6, 0)
		(_beds.crowd as AudioStreamPlayer3D).global_position = _site_b - origin + Vector3(0, -1.6, 0)
		murmur = clampf(_busy * 2.2, 0.0, 1.0) * (1.0 - .35 * smoothstep(.5, 1.0, _busy))
		crowd = smoothstep(.3, .9, _busy)
	# At night the few who wait talk low: another loop, changed while the bed is silent or at dusk.
	var few: AudioStream = _streams.get("babble-night" if day_of(hour) < .3 else "babble-platform")
	var bed: AudioStreamPlayer3D = _beds.murmur
	if few != null and bed.stream != few:
		bed.stop(); bed.stream = few
	_bed("murmur", murmur * float(_levels.life), float(KIND.murmur[0]), step, 1.2)
	_bed("crowd", crowd * float(_levels.life), float(KIND.crowd[0]), step, 1.2)
	# The coach: its talk and its fans.
	var coach: Dictionary = ctx.coach
	var talk := 0.0; var fan := 0.0
	if not coach.is_empty():
		var awake := day_of(fposmod(hour + .8, 24.0))
		talk = lerpf(.12, 1.0, awake) * (1.0 if bool(coach.open) else db_to_linear(TALK_AC_DB))
		# People speak up over the running noise of an open coach.
		if bool(coach.open): talk *= db_to_linear(5.0 * smoothstep(5.0, 25.0, float(coach.get("speed", 0.0))))
		fan = 1.0 if bool(coach.open) else 0.0
	_bed("talk", talk * float(_levels.life_coach), TALK_DB, step, .6)
	_bed("fan", fan * float(_levels.life_coach), FAN_DB, step, .6)
	# The placed loops wanted now, the most important first.
	_want.clear()
	var crossing: Dictionary = ctx.crossing
	var sweeping: bool = (ctx.velocity as Vector3).length() > 4.0
	if not crossing.is_empty() and int(crossing.state) != Gates.STATE_OPEN and heard > .02:
		_want.append(["bell", "crossing-bell", (crossing.point as Vector3) + Vector3(0, 2.4, 0), null, Vector3.ZERO, sweeping, 1.0])
		var waiting: float = float(crossing.traffic) * lerpf(.25, 1.0, day_of(hour))
		if waiting > .3:
			var engine := "idle-bus" if waiting > .95 else ("idle-auto" if int((crossing.point as Vector3).x) % 2 == 0 else "idle-bike")
			_want.append(["idle", engine, (crossing.point as Vector3) + (crossing.road as Vector3) * 11.0 + Vector3(0, .8, 0), null, Vector3.ZERO, sweeping, waiting])
	if not coach.is_empty() and day_of(fposmod(hour + .8, 24.0)) < .35:
		var berth := Vector3(1.0, 1.9, clampf((coach.local as Vector3).z + 4.5, -9.0, 9.0))
		_want.append(["snore", "snore", Vector3.ZERO, coach.car, berth, false, 1.0])
	if station.is_empty() and heard > .04:
		# A loudspeaker across the fields, morning and evening.
		var mine := Vector2i(floori(ear.x / CELL), floori(ear.z / CELL))
		if mine != _far_cell:
			# The cells around are looked through once on entering a new one.
			_far_cell = mine; _far.clear()
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var cell := mine + Vector2i(dx, dz)
					var sound := cell_sound(cell)
					if str(sound.kind) in ["melody", "melam"]:
						_far.append([sound.kind, Vector3(cell.x * CELL + (sound.at as Vector2).x, ear.y + 6.0, cell.y * CELL + (sound.at as Vector2).y)])
		for item: Array in _far:
			var far: String = item[0]
			if cell_plays(far, hour, float(ctx.rain), 0.0):
				_want.append([far, "loudspeaker-melody" if far == "melody" else "melam", item[1], null, Vector3.ZERO, sweeping, 1.0])
	if not station.is_empty() and not (station.sites as Array).is_empty() and light_of(hour) < .3 and heard > .3:
		_want.append(["hum", "tube-hum", _site_a + Vector3(0, .6, 0), null, Vector3.ZERO, false, 1.0])
	# A dry night's crickets beside the listener (a wet night's are the weather's own chorus).
	var dark := 1.0 - smoothstep(.0, .4, light_of(hour))
	var dry := 1.0 - smoothstep(.1, .35, float(ctx.wet))
	if dark * dry > .05 and float(ctx.rain) < .05 and heard > .04:
		_want.append(["crickets", "crickets", ear + Vector3(11.0, -.5, 8.0), null, Vector3.ZERO, false, dark * dry * (.5 if not station.is_empty() else 1.0)])
	_place_loops(step)
	_walk(step)
	# Where everything is now; what moves with a coach or is swept past is kept up every frame.
	var voices := 0; var moving := 0
	for s: Dictionary in _shots:
		var p: AudioStreamPlayer3D = s.player
		if _clock >= float(s.until):
			if p.playing: p.stop()
			continue
		voices += 1
		if s.car != null or bool(s.sweep): moving += 1
		elif int(s.mover) < 0: p.global_position = (s.abs as Vector3) - origin
	for s: Dictionary in _placed:
		if not (s.player as AudioStreamPlayer3D).playing: continue
		voices += 1
		if s.car != null or bool(s.sweep): moving += 1
		else: (s.player as AudioStreamPlayer3D).global_position = (s.abs as Vector3) - origin
	for key in _beds:
		if _beds[key].playing: voices += 1
	_moving_things = moving
	most_voices = maxi(most_voices, voices)

## A bed's level eased to `amount` (0..1) at `db`; stopped when silent.
func _bed(key: String, amount: float, db: float, step: float, tau: float) -> void:
	var now: float = gains[key]
	now = lerpf(now, amount, 1.0 - exp(-step / tau))
	if now < .003 and amount <= 0.0: now = 0.0
	gains[key] = now
	var p = _beds[key]
	if now <= 0.0:
		if p.playing: p.stop()
		return
	if p.stream == null: p.stream = _streams.get(BED_FILE[key])
	if p.stream == null: return
	p.volume_db = db + linear_to_db(now)
	if p is AudioStreamPlayer3D: p.max_db = p.volume_db
	if not p.playing: p.play(_rng.randf_range(0.0, 6.0))

## The two placed loops go to what is wanted most; the rest fade and stop.
func _place_loops(step: float) -> void:
	# Only the most important are wanted: a lesser loop gives up its player to them.
	if _want.size() > PLACED: _want.resize(PLACED)
	var rate := 1.0 - exp(-step / .35)
	for s: Dictionary in _placed:
		var keep := false
		for w: Array in _want:
			if str(w[0]) == str(s.key) and not str(s.key).is_empty():
				keep = true; s.target = float(w[6]) * level_of(str(s.key)); s.abs = w[2]; s.car = w[3]; s.local = w[4]; s.sweep = w[5]
				w[0] = ""    # served
		if not keep: s.target = 0.0
		s.gain = lerpf(float(s.gain), float(s.target), rate)
		var p: AudioStreamPlayer3D = s.player
		if float(s.gain) < .004 and float(s.target) <= 0.0:
			s.gain = 0.0; s.key = ""
			if p.playing: p.stop()
		elif p.playing:
			p.volume_db = float(s.level) + linear_to_db(maxf(float(s.gain), .0001)); p.max_db = p.volume_db
	for w: Array in _want:
		if str(w[0]).is_empty(): continue
		for s: Dictionary in _placed:
			if not str(s.key).is_empty(): continue
			var stream: AudioStream = _streams.get(str(w[1]))
			if stream == null: break
			var p: AudioStreamPlayer3D = s.player
			if level_of(str(w[0])) <= 0.0: break
			s.key = w[0]; s.abs = w[2]; s.car = w[3]; s.local = w[4]; s.sweep = w[5]; s.target = float(w[6]) * level_of(str(w[0])); s.gain = 0.0
			s.level = float(KIND[str(w[0])][0]); p.unit_size = float(KIND[str(w[0])][1]); p.max_distance = float(KIND[str(w[0])][2])
			p.volume_db = -80.0; p.max_db = -80.0; p.pitch_scale = 1.0
			p.bus = BUS_IN if s.car != null else BUS_OUT
			p.stream = stream
			p.global_position = (s.car as Node3D).to_global(s.local) if s.car != null and is_instance_valid(s.car) else (s.abs as Vector3) - (ctx.origin as Vector3)
			p.play()
			log.append({kind = str(w[0]), name = str(w[1]), at = _clock})
			if log.size() > 60: log.pop_front()
			break

## The vendors walk, and call when their last call is over.
func _walk(step: float) -> void:
	var k := _vendors.size() - 1
	while k >= 0:
		var v: Dictionary = _vendors[k]
		v.walked = float(v.walked) + float(v.speed) * step
		var busy := _calling(v)
		var seller = v.get("actor")
		var gone: bool
		var at: Vector3
		var pause := 0.0
		if seller != null:
			# One of the platform's own sellers: he is where he is drawn.
			var here := false
			for item: Dictionary in ctx.sellers:
				if item.actor == seller: here = true
			gone = not here or not is_instance_valid(v.node)
			if not gone: at = (v.node as Node3D).global_transform * (seller.get("pos") as Vector3) + (ctx.origin as Vector3) + Vector3(0, 1.5, 0)
			# Without a train to sell to he calls now and then; late at night, seldom.
			if (ctx.standing as Array).is_empty() and not bool(ctx.arriving): pause += _rng.randf_range(7.0, 18.0)
			pause += lerpf(40.0, 0.0, smoothstep(.15, .7, day_of(float(ctx.hour))))
		else:
			gone = float(v.walked) >= float(v.length) or (v.car != null and not is_instance_valid(v.car)) or (v.car == null and (ctx.standing as Array).is_empty())
			at = (v.abs as Vector3) + (v.dir as Vector3) * float(v.walked)
		if gone and not busy:
			_vendors.remove_at(k); k -= 1; continue
		var local: Vector3 = (v.local as Vector3) + (v.dir as Vector3) * float(v.walked)
		if busy:
			var s: Dictionary = _shots[int(v.shot)]
			if gone and seller != null: pass    # his last call ends where it was
			elif v.car != null:
				s.local = local
				if is_instance_valid(v.car): (s.player as AudioStreamPlayer3D).global_position = (v.car as Node3D).to_global(local)
			else: (s.player as AudioStreamPlayer3D).global_position = at - (ctx.origin as Vector3)
		elif not gone and _clock >= float(v.next):
			var takes: Array = v.vendor.takes
			var name: String = takes[int(v.take) % takes.size()]
			v.take = int(v.take) + 1
			v.shot = _shot(str(v.kind), name, at, false, v.car, local, float(v.pitch), int(v.id))
			var seconds: float = float(bank().files.get(name, {}).get("seconds", 3.0))
			# He calls less while the public address is speaking (and is heard under it).
			v.next = _clock + seconds / float(v.pitch) + _rng.randf_range(4.0, 10.0) + (3.0 if bool(ctx.announcing) else 0.0) + pause
			# The tea man's glasses and kettle between calls.
			if bool(v.vendor.get("tea", false)) and _rng.randf() < .35 and _chance("tin", 6.0, 14.0):
				_shot("tin" if v.car != null else "glass", _pick("glass"), at, false, v.car, local)
		k -= 1

var _ids := 0
func _next_id() -> int:
	_ids += 1
	return _ids

func _calling(v: Dictionary) -> bool:
	var index := int(v.shot)
	if index < 0: return false
	var s: Dictionary = _shots[index]
	return _clock < float(s.until) and int(s.mover) == int(v.id)

## Every frame, only while something rides with a coach or is being swept past: its place,
## and its pitch by the listener's speed towards or away from it.
func _move() -> void:
	var origin: Vector3 = ctx.origin
	var camera: Camera3D = get_viewport().get_camera_3d()
	var ear: Vector3 = camera.global_position if camera != null else (ctx.ear as Vector3) - origin
	var velocity: Vector3 = ctx.velocity
	for s: Dictionary in _shots:
		var p: AudioStreamPlayer3D = s.player
		if _clock >= float(s.until): continue
		if s.car != null:
			if is_instance_valid(s.car): p.global_position = (s.car as Node3D).to_global(s.local)
		elif bool(s.sweep):
			var at: Vector3 = (s.abs as Vector3) - origin
			p.global_position = at
			p.pitch_scale = float(s.pitch) * Space.doppler(at, ear, Vector3.ZERO, velocity)
	for s: Dictionary in _placed:
		var p: AudioStreamPlayer3D = s.player
		if not p.playing: continue
		if s.car != null:
			if is_instance_valid(s.car): p.global_position = (s.car as Node3D).to_global(s.local)
		elif bool(s.sweep):
			var at: Vector3 = (s.abs as Vector3) - origin
			p.global_position = at
			p.pitch_scale = Space.doppler(at, ear, Vector3.ZERO, velocity)
