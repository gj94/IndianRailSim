extends SceneTree
## Records a train running over a structure (docs/structure-sounds.md) with the game's own train
## sound (platform_audio.gd, engine_audio.gd, train_air_audio.gd, structure_audio.gd) on a made-up
## straight line: the master bus and each layer's to WAVs, and where the train was to JSON.
##   Godot --headless --audio-driver Dummy --path . --script res://tools/capture_structures.gd --
##     --deck=<plain|girder|truss|concrete|panels|over> --out=<file.wav> [options]
## --length=<m> (100; a crossing 5.5, a road bridge 8), --stock=icf|lhb|vb8 (icf), --kmh= (90),
## --view=beside (4 m from the rail at the structure's middle) | platform (2 m)
##        | headout | window (open coach) | aisle | cab | ac (an AC coach),
## --car=<n> (aboard: which vehicle; 0 the locomotive, -1 the last), --off (without the structure
## sounds: the mix before them), --solo=beds|strikes, --seconds=<s>.
## Free-running, moved on by the sound actually mixed: levels, spectra and envelopes are right;
## a clack's own time is within a mix block.
const Sound := preload("res://game/platform_audio.gd")
const Structures := preload("res://game/structure_audio.gd")
const Field := preload("res://game/structure_field.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Space := preload("res://game/listening_space.gd")
const Motion := preload("res://game/train_motion.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const AT := 3000.0

class StubView extends RefCounted:
	var train: Train
	var cars: Array = []
	var formation: Array = []
	var motion
	var ride = null

class StubGame extends Node:
	var train: Train
	var cam
	var world: RailWorld
	var wv = null
	var audio_options
	var audio_space := {inside = false, exposure = 1.0, room = 0.0}
	var profiling := false
	var geographic_drive := false
	var time_scale := 1.0
	var train_views := {}
	var train_audio := {}
	var structure_audio = null

var args := {deck = "plain", out = "res://.local/cap/structure.wav", length = "", stock = "icf", kmh = "90", view = "beside", car = "", seconds = ""}
var world: RailWorld
var train: Train
var motion
var stub: StubGame
var ear
var view: StubView
var sound
var engine
var air
var structures
var taps := {}
var pcm := {}
var started := false
var elapsed := 0.0
var seconds := 12.0
var speed := 25.0
var half := 50.0
var aboard := false
var car := 0
var timeline := []
var cost := [0, 0, 0]

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a: args[a.get_slice("=", 0).trim_prefix("--")] = a.substr(a.find("=") + 1)
		else: args[a.trim_prefix("--")] = true
	call_deferred("_run")

func _run() -> void:
	seed(77)
	var kind: int = Field.NAMES.find(args.deck)
	half = (args.length.to_float() if args.length != "" else ({"panels": 5.5, "over": 8.0}.get(args.deck, 100.0))) * .5
	speed = args.kmh.to_float() / 3.6
	aboard = args.view not in ["beside", "platform"]
	world = RailWorld.new()
	var g := TrackGraph.new()
	g.add_node("A0", Vector3.ZERO); g.add_node("A1", Vector3(9000, 0, 0)); g.add_edge("A", "A0", "A1")
	world.graph = g
	var profile := "express" if args.stock in ["icf", "lhb"] else ""
	train = Train.new("CAPTURE", Stock.length_of(args.stock, profile)); Stock.configure(train, args.stock, profile)
	train.automatic = false
	stub = StubGame.new(); root.add_child(stub)
	stub.audio_options = Prefs.new("user://capture_structures.cfg")
	stub.world = world
	ear = preload("res://game/camera_rig.gd").new(); root.add_child(ear); ear.set_process(false); ear.make_current()
	stub.cam = ear
	view = StubView.new(); view.train = train; view.formation = Stock.formation(args.stock, profile)
	var n := view.formation.size()
	car = args.car.to_int() if args.car != "" else (0 if args.view == "cab" else _pick(args.view))
	if car < 0: car += n
	var run := 4.0
	seconds = args.seconds.to_float() if args.seconds != "" else run * 2 + ((train.length if not aboard else 0.0) + half * 2) / speed
	# The head reaches the structure's near end (the listener's car, aboard) `run` seconds in.
	var lead: float = float(view.formation[car].center) if aboard else 0.0
	world.place_train(train, "A", AT - half + lead - speed * run, 1)
	train.speed = speed
	motion = Motion.new(train, g); view.motion = motion
	stub.train_views[train.id] = view
	for i in n:
		var node := Node3D.new(); root.add_child(node); view.cars.append(node)
	stub.train = train if aboard else Train.new("listener", 20)
	ear.mode = (3 if args.view == "headout" else (1 if args.view == "cab" else 2)) if aboard else 0
	ear.set_meta("on_platform", not aboard)
	_listen()
	sound = Sound.new(); sound.game = stub; root.add_child(sound); sound.set_process(false)
	sound.motion = motion
	sound.setup(train, world, ear, Stock.sound_axles(args.stock, false, profile))
	sound.listener_owner = sound if aboard else stub
	stub.train_audio[train.id] = sound
	sound.prepare_routes()
	engine = preload("res://game/engine_audio.gd").new(); root.add_child(engine); engine.setup(stub, view, sound); engine.set_process(false)
	air = preload("res://game/train_air_audio.gd").new(); root.add_child(air); air.setup(stub, view, sound); air.set_process(false)
	sound.companions = [engine, air]
	Structures.enabled = not args.has("off")
	Structures.solo = str(args.get("solo", ""))
	structures = Structures.new(); structures.game = stub; root.add_child(structures); structures.set_process(false)
	if kind >= 0:
		structures.field.edges = {"A": [{a = AT - half, b = AT + half, from = AT - half, to = AT + half, kind = kind, span = half * 2}]}
		if kind == Field.OVER: structures.field.put_over(Vector2(AT, 0), Vector2(0, 1), half, 0.0)
	structures.field.ready = true
	stub.structure_audio = structures
	for bus in {"Master": 1, "RailImpacts": 1, "RailRolling": 1, "Traction": 1, "TrainWind": 1, structures._bus.name: 1}:
		var tap := AudioEffectCapture.new(); tap.buffer_length = 2.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), tap)
		var key: String = "structures" if bus == structures._bus.name else str(bus).to_lower()
		taps[key] = tap; pcm[key] = PackedVector2Array()
	for i in 20: await process_frame
	for key in taps: taps[key].clear_buffer()
	started = true
	print("CAPTURE %s %.0f m, %s, car %d (%s), %s, %.0f km/h, %.1f s" % [args.deck, half * 2, args.view, car, view.formation[car].model, args.stock, speed * 3.6, seconds])

## A vehicle of the wanted sort, from the middle of the train out.
func _pick(what: String) -> int:
	var n := view.formation.size()
	for d in n:
		for i in [n / 2 + d, n / 2 - d]:
			if i < 1 or i >= n: continue
			var open := Space.open_coach(str(view.formation[i].model))
			if (what == "ac") != open: return i
	return n / 2

func _listen() -> void:
	if not aboard:
		ear.position = Vector3(AT, 2.4, 1.6 + (4.0 if args.view == "beside" else 2.0) - .8)
		ear.look_at(ear.position + Vector3(0, 0, -1)); ear.pivot = ear.position
		stub.audio_space = {inside = false, exposure = 1.0, room = 0.0}
		if structures != null: structures.surround(stub, stub.audio_space, 1.0 / 60, ear.position)
		return
	var back: float = view.formation[car].center
	var front := motion.point(back - 7.0) as Vector3; var rear := motion.point(back + 7.0) as Vector3
	var tangent := (front - rear).normalized(); var right := tangent.cross(Vector3.UP)
	var across: float = {"headout": 2.0, "window": 1.25, "aisle": 0.0, "ac": 1.0, "cab": .6}[args.view]
	var along := 6.5 if args.view == "cab" else 0.0
	ear.position = (front + rear) * .5 + right * across + tangent * along + Vector3.UP * 2.65
	ear.look_at(ear.position + tangent)
	var model := str(view.formation[car].model)
	var space := Space.compartment(model, Vector3(across, 2.65, -along), Stock.geometry(model).pitch, 0, args.view == "headout")
	space.car = car; space.service = train.id; space.velocity = tangent * train.speed
	if structures != null: structures.surround(stub, space, 1.0 / 60, ear.position)
	stub.audio_space = space

func _process(_delta: float) -> bool:
	if not started: return false
	var got: int = taps.master.get_frames_available()
	for key in taps: pcm[key].append_array(taps[key].get_buffer(taps[key].get_frames_available()))
	var delta := got / float(AudioServer.get_mix_rate())
	if delta <= 0.0: return false
	motion.begin_tick(); train.advance(world.graph, speed * delta); motion.end_tick(); motion.sample(1.0)
	for i in view.cars.size(): view.cars[i].position = motion.point(float(view.formation[i].center)) + Vector3.UP * 1.8
	_listen()
	var t0 := Time.get_ticks_usec(); sound._update(delta)
	var t1 := Time.get_ticks_usec(); engine._update(delta); air._update(delta)
	var t2 := Time.get_ticks_usec(); structures._update(delta)
	cost[0] += t1 - t0; cost[1] += Time.get_ticks_usec() - t2; cost[2] += 1
	timeline.append([snappedf(elapsed, .001), snappedf(train.head_s - AT + half, .01), snappedf(float(stub.audio_space.get("reflect", 0.0)), .01)])
	elapsed += delta
	if elapsed >= seconds:
		started = false
		var rate := int(AudioServer.get_mix_rate())
		var base: String = ProjectSettings.globalize_path(args.out).get_basename()
		DirAccess.make_dir_recursive_absolute(base.get_base_dir())
		for key in pcm: _write(base + ("" if key == "master" else "-" + key) + ".wav", pcm[key], rate)
		var f := FileAccess.open(base + ".json", FileAccess.WRITE)
		f.store_string(JSON.stringify({args = args, rate = rate, half = half, length = train.length, car = car, model = view.formation[car].model, speed = speed, timeline = timeline})); f.close()
		print("CAPTURE wrote %s; strikes %d; ms a frame: track %.3f, structures %.3f" % [base, structures.strikes, cost[0] * .001 / cost[2], cost[1] * .001 / cost[2]])
		OS.kill(OS.get_process_id())
	return false

func _write(path: String, frames: PackedVector2Array, rate: int) -> void:
	var data := PackedByteArray(); data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data.size()); f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16); f.store_16(1); f.store_16(2); f.store_32(rate); f.store_32(rate * 4); f.store_16(4); f.store_16(16)
	f.store_buffer("data".to_ascii_buffer()); f.store_32(data.size()); f.store_buffer(data); f.close()
