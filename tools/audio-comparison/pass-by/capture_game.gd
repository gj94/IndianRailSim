extends SceneTree
## The game's track sound for a platform listener beside a rail joint as an ICF express
## passes at 90 km/h, recorded from the master bus to a WAV in real time.
##   Godot --headless --path . --script res://tools/audio-comparison/pass-by/capture_game.gd -- --out=<file.wav> [--before] [--seconds=4.5] [--lateral=2.5] [--height=1.2]
const Sound := preload("res://game/platform_audio.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Space := preload("res://game/listening_space.gd")
var out := "res://.local/clack/game.wav"
var seconds := 4.5
var lateral := 2.5
var height := 1.2
var speed := 25.0
var sound
var train: Train
var taps := {}      # bus -> AudioEffectCapture
var pcm := {}       # bus -> PackedVector2Array
var elapsed := 0.0
var started := false
var no_engine := false
var view
var engine
var power := 0.35
var onboard := -1        # a car to ride in, instead of standing beside the joint
var across := -.6        # where in it: the aisle of a sleeper or 3-tier, or a window seat
var ear_node
static var OLD_VOICE := false
var headout := false     # the driver's head out of the WAP-7's cab window, riding along
var body_db := INF       # experiment: the locomotive clack body's level (INF = as the game has it)
var loco_eq := true      # experiment: the locomotive EQ on its own clacks

class Options:
	var reference := false
	var headphones := false

class StubView extends RefCounted:
	var train: Train
	var cars: Array = []
	var formation: Array = []
	var motion

class StubGame extends Node:
	var train: Train
	var cam
	var world: RailWorld
	# The game's own bus setup (TrainOutput, layer buses, limiter) at default levels.
	var audio_options = preload("res://game/audio_preferences.gd").new("res://.local/clack/default-audio.cfg")
	var audio_space := {inside = false, exposure = 1.0, room = 0.0}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):out = a.trim_prefix("--out=")
		if a.begins_with("--seconds="):seconds = a.trim_prefix("--seconds=").to_float()
		if a.begins_with("--lateral="):lateral = a.trim_prefix("--lateral=").to_float()
		if a.begins_with("--height="):height = a.trim_prefix("--height=").to_float()
		if a == "--before":Space.revised = false
		if a == "--no-engine":no_engine = true
		if a.begins_with("--onboard="):onboard = a.trim_prefix("--onboard=").to_int()
		if a == "--window":across = 1.2
		if a.begins_with("--power="):power = a.trim_prefix("--power=").to_float()
		if a == "--old-voice":OLD_VOICE = true
		if a == "--headout":headout = true
		if a.begins_with("--speed="):speed = a.trim_prefix("--speed=").to_float() / 3.6
		if a.begins_with("--body-db="):body_db = a.trim_prefix("--body-db=").to_float()
		if a == "--no-loco-eq":loco_eq = false
	call_deferred("_run")

func _run() -> void:
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO);world.graph.add_node("b", Vector3(2000, 0, 0))
	world.graph.add_edge("line", "a", "b")
	var choice := "icf"
	train = Train.new("pass-by", Stock.length_of(choice, "express"))
	train.stock_kind = "ported:" + choice;train.rake_profile = "express"
	train.path = [{edge = "line", dir = 1}]
	var stub := StubGame.new();root.add_child(stub)
	stub.audio_options.reference = false;stub.audio_options.headphones = false
	stub.train = Train.new("player", 20)   # the listener's own train is another one
	var ear = preload("res://game/camera_rig.gd").new();root.add_child(ear);ear.set_process(false);ear.make_current()
	ear.mode = 0;ear.follow = false;ear.set_meta("on_platform", true)
	stub.cam = ear;stub.world = world
	sound = Sound.new();sound.game = stub;root.add_child(sound)
	sound.setup(train, world, ear, Stock.sound_axles(choice, false, "express"))
	# The traction layer (motors, fans, compressor) on the locomotive, as in the game:
	# a node per vehicle moved along the track each frame.
	if not no_engine:
		view = StubView.new();view.train = train;view.formation = Stock.formation(choice, "express")
		view.motion = preload("res://game/train_motion.gd").new(train, world.graph)
		for i in view.formation.size():
			var car := Node3D.new();root.add_child(car);view.cars.append(car)
		engine = preload("res://game/engine_audio.gd").new();root.add_child(engine)
		engine.setup(stub, view, sound)
	sound.listener_owner = stub   # not this train: it is a passing train
	ear_node = ear
	if onboard >= 0:
		# Riding in the train: it is the listener's own, the camera a passenger's.
		stub.train = train;sound.listener_owner = sound
		ear.mode = 2;ear.set_meta("on_platform", false)
		print("CAPTURE onboard car %d %s at x %.1f" % [onboard, Stock.formation(choice, "express")[onboard].model, across])
	if headout:
		stub.train = train;sound.listener_owner = sound
		ear.mode = 3;ear.set_meta("on_platform", false)
		stub.audio_space = {inside = false, exposure = 1.0, room = 0.0, velocity = Vector3(speed, 0, 0)}
		if body_db != INF:sound.experiment_body_db = body_db
		sound.experiment_loco_eq = loco_eq
	# The listener beside the joint nearest 700 m along, facing the track (or aboard).
	var joint: Dictionary = {}
	for c in sound.layout.contacts.line:
		if c.kind == "joint" and (joint.is_empty() or absf(c.s - 700) < absf(joint.s - 700)):joint = c
	ear.position = Vector3(joint.s, height, lateral)
	ear.look_at(Vector3(joint.s, height, 0))
	ear.pivot = Vector3(joint.s, 0, 0)
	# The train's nose 25 m before the joint, at 90 km/h.
	train.head_s = joint.s - 25.0
	if headout:train.head_s = joint.s - 60.0;_head_out()
	train.speed = speed
	train.controller = power   # cruising at 90 km/h: some power on
	print("CAPTURE joint at %.1f m, ear %.2f m from it, %s, revised=%s" % [joint.s, ear.position.distance_to(joint.source), choice, Space.revised])
	# When each axle reaches the joint, from the start of the recording (sound arrives 2.66/343 s later).
	var times := []
	for axle in Stock.sound_axles(choice, false, "express"):
		var t: float = (25.0 + float(axle.x)) / speed + ear.position.distance_to(joint.source) / 343.0
		if t < seconds - .1:times.append("%.4f" % t)
	FileAccess.open(ProjectSettings.globalize_path(out).get_basename() + ".times", FileAccess.WRITE).store_string(" ".join(times))
	for i in 30:
		sound._track_sound(speed, speed * 3.6, 1.0 / 60)
		await process_frame
	# Every joint route sends to RailImpacts and the rolling bus to RailRolling (both made by now).
	for bus in ["Master", "RailImpacts", "RailRolling", "Traction", "TrainHorn"]:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:print("CAPTURE no bus ", bus);continue
		var tap := AudioEffectCapture.new();tap.buffer_length = 2.0
		AudioServer.add_bus_effect(index, tap)
		taps[bus] = tap;pcm[bus] = PackedVector2Array()
	await process_frame
	for bus in taps:taps[bus].clear_buffer()
	started = true

func _process(delta: float) -> bool:
	if not started:return false
	for bus in taps:pcm[bus].append_array(taps[bus].get_buffer(taps[bus].get_frames_available()))
	train.head_s += speed * delta
	if view != null:
		for i in view.cars.size():
			var back: float = train.head_s - float(view.formation[i].center)
			view.cars[i].position = Vector3(back, 1.8, 0)
	if onboard >= 0:_ride()
	if headout:_head_out()
	sound._track_sound(speed, speed * 3.6, delta)
	elapsed += delta
	if elapsed >= seconds:
		started = false
		var rate := int(AudioServer.get_mix_rate())
		for bus in pcm:
			var path: String = ProjectSettings.globalize_path(out).get_basename() + ("" if bus == "Master" else "-" + str(bus).to_lower()) + ".wav"
			_write(path, pcm[bus], rate)
			print("CAPTURE wrote %s (%.2f s, %d Hz)" % [path, pcm[bus].size() / float(rate), rate])
		OS.kill(OS.get_process_id())
	return false

func _write(path: String, frames: PackedVector2Array, rate: int) -> void:
	var data := PackedByteArray();data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer());f.store_32(36 + data.size());f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16);f.store_16(1);f.store_16(2);f.store_32(rate);f.store_32(rate * 4);f.store_16(4);f.store_16(16)
	f.store_buffer("data".to_ascii_buffer());f.store_32(data.size());f.store_buffer(data);f.close()

## The passenger's ear in the middle of the chosen coach, and the coach's acoustics
## (closure, open windows) worked out as the game does each frame.
func _ride() -> void:
	var same: Array = sound._bogies.filter(func(b): return b.car == onboard)
	var front: Vector3 = sound._point_at(same[0].x)
	var rear: Vector3 = sound._point_at(same[-1].x)
	var tangent := (front - rear).normalized()
	var right := tangent.cross(Vector3.UP).normalized()
	ear_node.position = (front + rear) * .5 + right * across + Vector3.UP * 2.65
	ear_node.look_at(ear_node.position + tangent)
	var model: String = Stock.formation("icf", "express")[onboard].model
	var space := Space.compartment(model, Vector3(across, 2.65, 0), Stock.geometry(model).pitch, 0)
	space.car = onboard;space.service = train.id
	sound.game.audio_space = space

## The driver's head out of the left cab window of the leading WAP-7: 7.8 m ahead of the
## loco's centre, 1.9 m out, 3.05 m up (ported_train_view.gd head_out_transform).
func _head_out() -> void:
	var centre: float = train.head_s - float(Stock.formation("icf", "express")[0].center)
	ear_node.position = Vector3(centre + 7.8, 3.05, 1.9)
	ear_node.look_at(ear_node.position + Vector3(1, -.025, 0))
