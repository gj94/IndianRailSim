extends Node
## What chaos mode sounds like (docs/chaos-nature.md): bars, shovels and a tamper at a gang, a generator by night, a saw and
## boughs at a fallen tree, rocks rolled aside, water, frogs, cattle and their bells, the crank of stuck points, shouts,
## the lookout's whistle, and the detonators under the first wheels. Placed in the world and heard through the same
## bus as the life beside the line (game/life_sound.gd): dulled by the listener's cab or coach, on the mixer's
## "life_line" level, silent while paused, fast-forwarded or loading.
##
## game/chaos_view.gd makes one with its kit and hands it the rows it reads (show_rows()). What is wanted is worked
## out in a pure function (wanted()), so tests can ask it. Nine players, made once; ten passes a second, nothing between
## them but the few sounds that move. No event within EARSHOT: nothing plays and nearly nothing runs.
const Prefs := preload("res://game/audio_preferences.gd")
const Space := preload("res://game/listening_space.gd")
const SoundLoop := preload("res://game/sound_loop.gd")
const State := preload("res://game/weather_state.gd")
const ROOT := "res://assets/sounds/chaos/"
const EARSHOT := 900.0
const TICK := .1
const SHOTS := 6
const LOOPS := 3
const NEAR := 700.0             # men stand clear (docs/chaos-contract.md)
const APART := 10.0             # metres between the three detonators
const FROM_FLAG := 20.0         # the last of them this far before the lookout

## Each kind's level (dB on the bank's -20 dBFS), the distance at which it is that loud (m), how far it carries (m): set
## beside life_sound.gd's own (a vendor two metres off -9 at 2.5 m, a crossing's bell -7 at 10 m).
const KIND := {
	bar = [-11.0, 5.0, 160.0], hammer = [-8.0, 8.0, 320.0], shovel = [-16.0, 4.0, 90.0], spanner = [-16.0, 3.0, 60.0],
	generator = [-15.0, 5.0, 220.0], tamper = [-7.0, 9.0, 420.0], "saw-idle" = [-17.0, 5.0, 140.0], "saw-cut" = [-6.0, 10.0, 560.0],
	axe = [-10.0, 7.0, 260.0], branch = [-10.0, 7.0, 200.0], log = [-9.0, 6.0, 180.0], rock = [-8.0, 7.0, 230.0], "earth-run" = [-25.0, 7.0, 80.0],
	"water-run" = [-18.0, 8.0, 150.0], "water-lap" = [-24.0, 5.0, 60.0], "wheels-water" = [-9.0, 6.0, 160.0], frogs = [-22.0, 14.0, 190.0],
	cowbell = [-15.0, 6.0, 170.0], low = [-12.0, 9.0, 260.0], detonator = [0.0, 10.0, 900.0], lookout = [-9.0, 9.0, 380.0],
	"shout-work" = [-13.0, 4.0, 130.0], "shout-train" = [-9.0, 6.0, 230.0], "shout-drover" = [-10.0, 6.0, 200.0],
	crank = [-15.0, 3.0, 80.0], blades = [-17.0, 3.0, 80.0], clamp = [-14.0, 3.0, 70.0], "rod-tap" = [-12.0, 4.0, 110.0],
}
static var enabled: bool = OS.get_environment("TRAIN_GAME_NO_LIFE_SOUND").is_empty()
static var _bank := {}

var view                        # game/chaos_view.gd
var game                        # the journey (main.gd), null in a tool
var manual := false             # tests: nothing is read from a game or a camera
var ear := Vector3.ZERO         # absolute
var heard: Array = []             # checks: [[kind, absolute place, the clock]]
var last_ms := 0.0

var _rows: Array = []
var _shots: Array = []          # {player, at (absolute), until, moves}
var _loops: Array = []          # {player, key, gain, target, at}
var _streams := {}
var _quiet_for := 0.0
var _due := {}                  # "number:kind" -> the clock second it next sounds
var _was := {}                  # number -> the row's last state: done, clear, near, stage
var _later: Array = []          # [clock second, kind, place, index]
var _clock := 0.0
var _accum := 0.0
var _paused := false
var _rng := RandomNumberGenerator.new()

static func bank() -> Dictionary:
	if _bank.is_empty() and FileAccess.file_exists(ROOT + "bank.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "bank.json"))
		if data is Dictionary: _bank = data
	return _bank

func setup(chaos_view) -> void:
	view = chaos_view

func _ready() -> void:
	name = "ChaosSounds"
	_rng.seed = 4471
	if not manual: _rng.randomize()
	if game == null and not manual:
		var scene := get_tree().current_scene
		if scene != null and "audio_options" in scene: game = scene
	Prefs.bus("LifeSound", "TrainOutput"); Prefs.bus("LifeOutside", "LifeSound")
	for file: String in bank().get("files", {}):
		var path := ROOT + file + ".wav"
		# (All of it here, behind the loading screen: about seventy small files, nothing is read in play.)
		if ResourceLoader.exists(path): _take(file, load(path))
	for i in SHOTS: _shots.append({player = _player(), at = Vector3.ZERO, until = -1.0})
	for i in LOOPS: _loops.append({player = _player(), key = "", kind = "", gain = 0.0, target = 0.0, at = Vector3.ZERO})
	set_process(false)

func _player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.bus = "LifeOutside"; p.volume_db = -80.0; p.area_mask = 0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE; p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	p.attenuation_filter_cutoff_hz = 20500.0; add_child(p)
	return p

func _take(file: String, stream: AudioStreamWAV) -> void:
	if stream == null: return
	if bool(bank().files[file].loop): SoundLoop.over(stream)
	_streams[file] = stream

func _exit_tree() -> void:
	for s in _shots + _loops: s.player.stop()

## The rows as they stand, four times a second (game/chaos_view.gd).
func show_rows(rows: Array) -> void:
	_rows = rows
	if not enabled: return
	if not rows.is_empty(): set_process(true)

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_frame(delta)
	last_ms = (Time.get_ticks_usec() - began) * .001

func _frame(delta: float) -> void:
	var quiet := _quiet()
	if quiet != _paused:
		_paused = quiet
		for s in _shots + _loops: s.player.stream_paused = quiet
	if quiet:
		_quiet_for += delta
		return
	# After a skip or a fast-forward the world has moved on: nothing goes on in the middle, and what happened meanwhile is over.
	if _quiet_for > 1.0: _forget()
	_quiet_for = 0.0
	_clock += delta
	_accum += delta
	if _accum < TICK: return
	var step := _accum; _accum = 0.0
	var origin := _sense()
	_events()
	for k in range(_later.size() - 1, -1, -1):
		if _clock >= _later[k][0]:
			var one: Array = _later[k]; _later.remove_at(k); _sound(one[1], one[2], one[3])
	_keep_loops(step, origin)
	for s in _shots:
		if _clock < s.until: s.player.global_position = s.at - origin
	if _rows.is_empty() and _later.is_empty() and _loops.all(func(l): return l.key.is_empty()):
		_due.clear(); _was.clear(); set_process(false)

func _forget() -> void:
	_was.clear(); _due.clear(); _later.clear()
	for s in _shots: s.player.stop(); s.until = -1.0

## As life_sound.gd: never while paused, loading, fast-forwarded or in the mixer's reference mode.
func _quiet() -> bool:
	if manual: return false
	if get_tree().paused: return true
	if game == null: return false
	if game.get("paused") == true or game.get("_geographic_loading") == true or int(game.get("time_scale")) != 1: return true
	var options = game.get("audio_options")
	return options != null and options.reference

func _sense() -> Vector3:
	var origin: Vector3 = view.origin if view != null else Vector3.ZERO
	if not manual:
		var camera := get_viewport().get_camera_3d()
		if camera != null: ear = camera.global_position + origin
	return origin

func _gain() -> float:
	var options = game.get("audio_options") if game != null else null
	return float(options.gain("life_line")) if options != null else 1.0

func _inside() -> bool:
	var space = game.get("audio_space") if game != null else null
	return space is Dictionary and bool(space.get("inside", false))

# ------------------------------------------------------------------ what sounds

## Whether the men of a row have stepped back (game/chaos/works.gd).
static func standing_clear(row: Dictionary) -> bool:
	return bool(row.on) or (str(row.stage) == "slow" and float(row.near) < NEAR)

## What a row sounds like in itself: {loops: [[kind, metres along, metres to its side, gain], ...], shots: {kind: [least, most
## seconds between two]}}. `night` and `wet` 0..1.
static func wanted(row: Dictionary, night: float, wet: float) -> Dictionary:
	var stage := str(row.stage); var at_work := stage in ["shut", "slow"] and not standing_clear(row)
	var there: bool = stage == "after" and float(row.clock) - float(row.since) < 900.0      # (way.gd STAYS: the gang of rocks and tree)
	var packing: bool = stage == "after" and float(row.clock) - float(row.since) < 420.0
	var loops := []; var shots := {}
	match str(row.what):
		"works":
			if at_work:
				loops.append(["tamper", -7.0, .9, 1.0]); shots = {bar = [2.2, 6.0], shovel = [3.0, 9.0], hammer = [9.0, 30.0], "shout-work" = [16.0, 45.0]}
			elif packing: shots = {shovel = [8.0, 25.0], hammer = [20.0, 60.0], "shout-work" = [30.0, 80.0]}
			if night > .3 and (stage != "after" or packing): loops.append(["generator", -16.0, 4.7, 1.0])
		"rockfall":
			if at_work: shots = {bar = [2.5, 7.0], shovel = [2.5, 7.0], rock = [18.0, 45.0], "shout-work" = [14.0, 40.0]}
			elif there: shots = {"shout-work" = [30.0, 80.0]}      # (They stand clear and wait for the first train.)
			if stage == "shut" or wet > .3: loops.append(["earth-run", 0.0, 6.5, 1.0 if stage == "shut" else .6])
			if stage == "slow": shots.erase("rock")
			if night > .3 and (stage != "after" or there): loops.append(["generator", -float(row.metres) * .42 - 9.0, 4.6, 1.0])
		"tree":
			if at_work:
				var boughs: bool = float(row.get("done", 0.0)) < .56
				loops.append(["saw-idle", 1.3, 3.8, 1.0]); shots = {"saw-cut" = [9.0, 24.0], "shout-work" = [18.0, 50.0]}
				if boughs: shots.axe = [2.0, 11.0]
			elif there: shots = {"shout-work" = [30.0, 80.0]}
			if night > .3 and (stage != "after" or there): loops.append(["generator", -21.0, 4.6, 1.0])
		"flood":
			var water: float = float(row.get("water", -1.0))
			if stage != "after" and water > -.28:
				var runs := smoothstep(-.28, -.05, water)
				loops.append(["water-run", float(row.metres) * .42, 4.2, .5 + .5 * runs]); loops.append(["water-lap", 0.0, 3.4, runs])
			if stage != "rising" and night > .3 and wet < .75: loops.append(["frogs", -float(row.metres) * .3, 9.0, 1.0 if stage == "water" else .7])
		"signal":
			if stage == "mending": shots = {spanner = [5.0, 15.0]}
		"cattle":
			if stage in ["on", "off"]:
				shots = {cowbell = [1.6, 5.0], low = [14.0, 40.0]}
				if int(row.get("leaves_at", -1)) >= 0 or not (row.get("whistling", []) as Array).is_empty(): shots["shout-drover"] = [4.0, 11.0]
			elif packing: shots = {cowbell = [5.0, 14.0]}
		"points":
			if stage == "by_hand": shots = {"rod-tap" = [6.0, 16.0], spanner = [9.0, 22.0], "shout-work" = [18.0, 40.0]}
			elif stage == "winding" and not bool(row.on): loops.append(["crank", 0.0, 2.2, 1.0]); loops.append(["blades", 0.0, .6, 1.0])
	return {loops = loops, shots = shots}

## The place of a sound: `metres` along from the row's middle and `aside` to its men's side of the track, absolute.
func _place(row: Dictionary, metres: float, aside: float, up: float = 1.0) -> Vector3:
	var g: TrackGraph = view.world.graph
	var e: String = row.edge; var s := clampf(float(row.s) + metres, 0.0, g.edges[e].length)
	return g.position(e, s) + g.tangent(e, s, 1).cross(Vector3.UP).normalized() * float(row.side) * aside + Vector3.UP * up

func _night() -> float: return 1.0 if view.kit != null and view.kit.dark() else 0.0

func _events() -> void:
	var want := {}
	for row: Dictionary in _rows:
		var middle: Vector3 = _place(row, 0.0, 0.0)
		var far := middle.distance_to(ear)
		var before: Dictionary = _was.get(row.number, {})
		if before.get("clock", -1.0) == float(row.clock) and before.get("stage") == str(row.stage): before = {}    # (the same reading again)
		else: _was[row.number] = {done = float(row.get("done", 0.0)), clear = standing_clear(row), near = float(row.near), stage = str(row.stage), banged = before.get("banged", 0), clamped = bool(row.get("clamped", false)), at = _clock, clock = float(row.clock)}
		if far > EARSHOT + float(row.metres): continue
		var sound := wanted(row, _night(), float(State.rain))
		for one: Array in sound.loops: want["%d:%s" % [row.number, one[0]]] = [one[0], _place(row, one[1], one[2]), one[3]]
		if str(row.what) == "flood":
			var part = view.parts.get(row.number, {}).get("node") if view.get("parts") != null else null
			var wheels: Dictionary = part.wheels(ear) if part != null and part.has_method("wheels") else {}
			if not wheels.is_empty(): want["%d:wheels" % row.number] = ["wheels-water", wheels.at, clampf(wheels.speed / 5.0, .15, 1.0)]
		for kind: String in sound.shots:
			var key := "%d:%s" % [row.number, kind]; var span: Array = sound.shots[kind]
			if not _due.has(key): _due[key] = _clock + _rng.randf_range(.3, span[1]); continue
			if _clock < _due[key]: continue
			_due[key] = _clock + _rng.randf_range(span[0], span[1])
			_sound(kind, _where(row, kind))
		# (The railway's clock leapt: a skip. What came about in it is not heard.)
		if not before.is_empty() and float(row.clock) - float(before.clock) < 3.0: _changes(row, before)
	_choose(want)

## A sound's own spot among the men.
func _where(row: Dictionary, kind: String) -> Vector3:
	var half := float(row.metres) * .5
	match kind:
		"cowbell", "low": return _place(row, _rng.randf_range(-half, half), _rng.randf_range(-1.0, 4.0) if str(row.stage) == "on" else _rng.randf_range(4.0, 11.0))
		"shout-drover": return _place(row, half + 3.0, 4.0, 1.5)
		"saw-cut": return _place(row, 1.3, 3.0 if float(row.get("done", 0.0)) < .56 else 1.2)
		"axe": return _place(row, -1.5, 2.5)
		"rod-tap", "spanner": return _place(row, 0.0, 1.9, .5)
		"shovel": return _place(row, _rng.randf_range(-4.0, 4.0), 3.0, .3)
		"shout-work": return _place(row, _rng.randf_range(-4.0, 4.0), 3.0, 1.5)
	return _place(row, clampf(_rng.randf_range(-half, half), -9.0, 9.0), _rng.randf_range(-.9, 1.8), .3)

## What happens once: a bough comes down, a rock goes over, the lookout whistles them clear, a train runs over the detonators.
func _changes(row: Dictionary, before: Dictionary) -> void:
	var what := str(row.what); var done: float = float(row.get("done", 0.0))
	if done > before.done and done - before.done < .2:
		var each := .053 if what == "tree" and done < .56 else (.085 if what == "tree" else .045)
		if floorf(done / each) > floorf(before.done / each):
			if what == "tree": _sound("branch" if done < .56 else "log", _place(row, 0.0, 2.6, .5))
			elif what == "rockfall": _sound("rock", _where(row, "rock"))
	if str(row.stage) == "slow" and standing_clear(row) and not before.clear:
		_sound("lookout", _by_flag(row), 0); _later.append([_clock + 1.7, "shout-train", _place(row, 0.0, 3.0, 1.5), -1])
	elif str(row.stage) == "slow" and before.clear and not standing_clear(row): _sound("lookout", _by_flag(row), 1)
	if bool(row.get("clamped", false)) and not before.clamped: _later.append([_clock + 2.0, "clamp", _place(row, 0.0, .9, .4), -1])
	_detonators(row, before)

func _by_flag(row: Dictionary) -> Vector3:
	var best := _place(row, 0.0, 3.2, 1.5); var least := INF
	for flag: Dictionary in row.flags:
		var at: Vector3 = view.world.graph.position(flag.edge, flag.s) + Vector3.UP * 1.5
		if at.distance_to(ear) < least: least = at.distance_to(ear); best = at
	return best

## Three on the rail before the lookout of track work or a rockfall, as he protects it: for the first train that comes once
## the track is given back, and for any that he meets with red.
func _detonators(row: Dictionary, before: Dictionary) -> void:
	if str(row.stage) == "shut": _was[row.number].banged = 0; return
	if str(row.what) not in ["works", "rockfall"] or str(row.stage) != "slow" or not is_finite(before.near) or not is_finite(float(row.near)): return
	var moved: float = before.near - float(row.near)
	if moved <= 0.0 or moved > 60.0: return
	var middle: Vector3 = view.world.graph.position(row.edge, row.s)
	for flag: Dictionary in row.flags:
		var from: float = view.world.graph.position(flag.edge, flag.s).distance_to(middle) + FROM_FLAG
		if from > before.near or from <= float(row.near): continue
		if _was[row.number].banged > 0 and str(flag.shows) != "red": continue
		_was[row.number].banged += 1
		var speed: float = moved / maxf(.05, _clock - float(before.at))
		var out: Vector3 = (view.world.graph.position(flag.edge, flag.s) - middle).normalized()
		for i in 3: _later.append([_clock + i * APART / maxf(2.0, speed), "detonator", view.world.graph.position(flag.edge, flag.s) + out * (FROM_FLAG - i * APART), -1])

# ------------------------------------------------------------------ the players

func _sound(kind: String, at: Vector3, which: int = -1) -> void:
	var spec: Array = KIND[kind]
	if at.distance_to(ear) > float(spec[2]) or _gain() <= .0001: return
	var files: Array = bank().get("groups", {}).get(kind, [])
	if files.is_empty(): return
	var file: String = files[which if which >= 0 and which < files.size() else _rng.randi() % files.size()]
	if not _streams.has(file): return
	var free = null
	for s in _shots:
		if _clock >= s.until: free = s; break
	if free == null:
		if kind != "detonator": return
		free = _shots[0]
	heard.append([kind, at, _clock]); if heard.size() > 400: heard.pop_front()
	var p: AudioStreamPlayer3D = free.player; var pitch := _rng.randf_range(.96, 1.04)
	_level(p, kind, 1.0)
	# (A detonator is felt through the floor of the cab as well: it goes round the shell.)
	p.bus = "LifeSound" if kind == "detonator" else "LifeOutside"
	if kind == "detonator" and _inside(): p.volume_db -= 7.0
	p.stream = _streams[file]; p.pitch_scale = pitch; p.position = at - (view.origin if view != null else Vector3.ZERO)
	free.at = at; free.until = _clock + float(bank().files[file].seconds) / pitch + .1
	if is_inside_tree(): p.play()

func _level(p: AudioStreamPlayer3D, kind: String, gain: float) -> void:
	var spec: Array = KIND[kind]
	p.unit_size = float(spec[1]); p.max_distance = float(spec[2]); p.volume_db = float(spec[0]) + linear_to_db(maxf(gain * _gain(), .0001)); p.max_db = p.volume_db

## The loudest of the loops wanted get the players.
func _choose(want: Dictionary) -> void:
	for l in _loops: l.target = 0.0
	var keys := want.keys().filter(func(k): return (want[k][1] as Vector3).distance_to(ear) < float(KIND[want[k][0]][2]))
	var loud := func(k) -> float: return float(KIND[want[k][0]][0]) - 20.0 * log(maxf(1.0, (want[k][1] as Vector3).distance_to(ear) / float(KIND[want[k][0]][1]))) / log(10.0)
	keys.sort_custom(func(a, b): return loud.call(a) > loud.call(b))
	for key: String in keys.slice(0, LOOPS):
		var mine = null
		for l in _loops:
			if l.key == key: mine = l; break
		if mine == null:
			for l in _loops:
				if l.key.is_empty(): mine = l; break
		if mine == null: continue
		mine.at = want[key][1]; mine.target = want[key][2]
		if mine.key == key: continue
		var file: String = bank().get("groups", {}).get(want[key][0], [""])[0]
		if not _streams.has(file): continue
		mine.key = key; mine.kind = want[key][0]; mine.gain = 0.0
		mine.player.stream = _streams[file]
		if is_inside_tree(): mine.player.play(_rng.randf() * float(bank().files[file].seconds))

func _keep_loops(step: float, origin: Vector3) -> void:
	for l in _loops:
		if l.key.is_empty(): continue
		l.gain = move_toward(l.gain, l.target, step * .8)
		if l.gain <= 0.0 and l.target <= 0.0: l.player.stop(); l.key = ""; continue
		_level(l.player, l.kind, l.gain); l.player.global_position = l.at - origin
