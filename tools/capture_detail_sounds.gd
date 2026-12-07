extends SceneTree
## Records the detail sounds of 7 December 2026 (docs/train-sounds.md) with the game's own
## train sound (platform_audio.gd, stopping_audio.gd, engine_audio.gd) on a small made-up
## railway: the master bus and each layer's bus to WAVs, and what the train did to JSON.
##   Godot --headless --path . --script res://tools/capture_detail_sounds.gd -- --scene=<scene> --out=<file.wav> [options]
## Scenes:
##   stop       a train brakes from --kmh (25) to a stand at a platform, then stands
##   turnout    a train runs at --kmh (30) through facing points onto the diverging road
##   crossover  the same over a crossover to the parallel line
##   flat       a train at --kmh (60) with a flat wheel passes (or carries) the listener
##   runin      a stop and a start, the ride's slack (game/ride_slack.gd) knocking the buffers
## Options: --stock=icf|lhb|vb8 (icf), --view=platform|trackside|onboard (scene's own),
## --car=<n> (onboard: which vehicle), --window (onboard: at a window), --details=off (none
## of the detail sounds: the mix before them), --seconds=<s>, --mute=<key,key> (detail keys).
## Free-running headless capture: levels and spectra are right, clack times can be some ms
## off (docs/enhanced-audio.md); for exact rhythm record with --write-movie in a window.
const Sound := preload("res://game/platform_audio.gd")
const Stopping := preload("res://game/stopping_audio.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Space := preload("res://game/listening_space.gd")
const Motion := preload("res://game/train_motion.gd")
const Detail := preload("res://game/train_detail_sound.gd")
const Prefs := preload("res://game/audio_preferences.gd")

var scene := "stop"
var out := "res://.local/agents-1207/sound/capture.wav"
var stock := "icf"
var view_kind := ""
var kmh := -1.0
var seconds := -1.0
var car := -1
var window := false
var details := true
var mute := PackedStringArray()
var service := "CAPTURE"

var world: RailWorld
var train: Train
var motion
var sound
var stopping
var engine
var stub
var ear
var view
var taps := {}
var pcm := {}
var started := false
var elapsed := 0.0
var speed_at: Callable
var control_at: Callable
var timeline := []
var hits_made := []
var slack = null
var listener_point := Vector3.ZERO
var listener_look := Vector3.FORWARD
var listener_onboard := false
var cost := {track = 0, stopping = 0, frames = 0}
var _wall := 0

class StubView extends RefCounted:
	var train: Train
	var cars: Array = []
	var formation: Array = []
	var motion
	var ride = null

class StubRide extends RefCounted:
	var buffer_hits := []

class StubGame extends Node:
	var train: Train
	var cam
	var world: RailWorld
	var audio_options
	var audio_space := {inside = false, exposure = 1.0, room = 0.0}
	var profiling := false
	var train_views := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="): scene = a.trim_prefix("--scene=")
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--stock="): stock = a.trim_prefix("--stock=")
		if a.begins_with("--view="): view_kind = a.trim_prefix("--view=")
		if a.begins_with("--kmh="): kmh = a.trim_prefix("--kmh=").to_float()
		if a.begins_with("--seconds="): seconds = a.trim_prefix("--seconds=").to_float()
		if a.begins_with("--car="): car = a.trim_prefix("--car=").to_int()
		if a == "--window": window = true
		if a == "--details=off": details = false
		if a.begins_with("--mute="): mute = a.trim_prefix("--mute=").split(",")
		if a.begins_with("--service="): service = a.trim_prefix("--service=")
	call_deferred("_run")

## The railway: line A along +x; points at x 1000 (J1) with a diverging road curving to +z
## (radius 441 m, a 1 in 12 turnout's lead, then straight); for a crossover the diverging
## road reverses its curve onto line B, 5 m over, at J2.
func _graph() -> TrackGraph:
	var g := TrackGraph.new()
	g.add_node("A0", Vector3(0, 0, 0)); g.add_node("J1", Vector3(1000, 0, 0)); g.add_node("A1", Vector3(4000, 0, 0))
	g.add_edge("A_in", "A0", "J1"); g.add_edge("A_out", "J1", "A1")
	var radius := 441.0
	if scene == "crossover":
		# Two arcs of the lead radius, each taking half the 5 m between the lines.
		var theta := acos(1.0 - 2.5 / radius)
		var half := radius * sin(theta)
		var points := []
		for i in range(1, 40):
			var x := 2.0 * half * i / 40.0
			var z := 0.0
			if x <= half: z = radius - sqrt(radius * radius - x * x)
			else: z = 5.0 - (radius - sqrt(radius * radius - (2.0 * half - x) * (2.0 * half - x)))
			points.append(Vector3(1000 + x, 0, z))
		g.add_node("J2", Vector3(1000 + 2.0 * half, 0, 5)); g.add_node("B0", Vector3(0, 0, 5)); g.add_node("B1", Vector3(4000, 0, 5))
		g.add_edge("X", "J1", "J2", points); g.add_edge("B_in", "B0", "J2"); g.add_edge("B_out", "J2", "B1")
		g.add_switch("J1", "A_in", "A_out", "X"); g.add_switch("J2", "B_out", "B_in", "X")
		g.switches.J1.reversed = true; g.switches.J2.reversed = true
	else:
		var points := []
		var arc := 70.0
		for i in range(1, 36):
			var a := arc * i / 35.0 / radius
			points.append(Vector3(1000 + radius * sin(a), 0, radius - radius * cos(a)))
		var a_end := arc / radius
		var end := Vector3(1000 + radius * sin(a_end), 0, radius - radius * cos(a_end)) + Vector3(cos(a_end), 0, sin(a_end)) * 900.0
		g.add_node("C", end)
		g.add_edge("R", "J1", "C", points)
		g.add_switch("J1", "A_in", "A_out", "R")
		g.switches.J1.reversed = scene == "turnout"
	return g

func _run() -> void:
	Sound.details = details
	if scene == "flat" and service == "CAPTURE": service = _flat_service()
	world = RailWorld.new()
	world.graph = _graph()
	var choice := stock
	var profile := "express" if choice in ["icf", "lhb"] else ""
	train = Train.new(service, Stock.length_of(choice, profile))
	Stock.configure(train, choice, profile)
	train.automatic = false
	stub = StubGame.new(); root.add_child(stub)
	var cfg := ProjectSettings.globalize_path(out).get_base_dir().path_join("capture-audio.cfg")
	if FileAccess.file_exists(cfg): DirAccess.remove_absolute(cfg)
	stub.audio_options = Prefs.new(cfg)
	for key in mute: stub.audio_options.muted[key] = true
	if not details:
		for key in Prefs.DETAILS: stub.audio_options.muted[key] = true
	stub.world = world
	ear = preload("res://game/camera_rig.gd").new(); root.add_child(ear); ear.set_process(false); ear.make_current()
	ear.mode = 0; ear.follow = false
	stub.cam = ear
	_plan()
	world.place_train(train, "A_in", _start_s(), 1)
	motion = Motion.new(train, world.graph)
	view = StubView.new(); view.train = train; view.formation = Stock.formation(choice, profile); view.motion = motion
	view.ride = StubRide.new()
	stub.train_views[train.id] = view
	for i in view.formation.size():
		var node := Node3D.new(); root.add_child(node); view.cars.append(node)
	sound = Sound.new(); sound.game = stub; root.add_child(sound)
	sound.set_process(false)
	sound.motion = motion
	sound.setup(train, world, ear, Stock.sound_axles(choice, false, profile))
	if listener_onboard:
		stub.train = train; sound.listener_owner = sound
		ear.mode = 2; ear.set_meta("on_platform", false)
	else:
		stub.train = Train.new("listener", 20); sound.listener_owner = stub
		ear.set_meta("on_platform", true)
	sound.prepare_routes()
	engine = preload("res://game/engine_audio.gd").new(); root.add_child(engine); engine.setup(stub, view, sound); engine.set_process(false)
	stopping = Stopping.new(); root.add_child(stopping); stopping.setup(stub, view, sound); stopping.set_process(false)
	sound.companions = [engine, stopping]
	if scene == "runin": _make_slack()
	_place_listener()
	train.speed = speed_at.call(0.0); train.controller = control_at.call(0.0)
	for i in 30:
		sound._track_sound(train.speed, train.speed * 3.6, 1.0 / 60)
		await process_frame
	var buses := {"Master": "master", "RailImpacts": "impacts", "RailRolling": "rolling", "RailSqueal": "squeal", "Traction": "traction", "TrainBrakeAir": "brakeair"}
	if not stopping.squeal_bus.is_empty(): buses[stopping.squeal_bus.name] = "brakesqueal"
	if not stopping.clank_bus.is_empty(): buses[stopping.clank_bus.name] = "buffers"
	for bus in buses:
		var index := AudioServer.get_bus_index(bus)
		if index < 0: continue
		var tap := AudioEffectCapture.new(); tap.buffer_length = 2.0
		AudioServer.add_bus_effect(index, tap)
		taps[buses[bus]] = tap; pcm[buses[bus]] = PackedVector2Array()
	await process_frame
	for key in taps: taps[key].clear_buffer()
	started = true
	_wall = Time.get_ticks_usec()
	print("CAPTURE %s stock %s view %s details %s length %.0f m, %.1f s" % [scene, stock, view_kind, details, train.length, seconds])

## The scene's speed and handle over time, where the train starts and how long it runs.
func _plan() -> void:
	match scene:
		"stop", "runin":
			if kmh < 0: kmh = 25.0
			var v0 := kmh / 3.6
			var brake := .5
			var final := .25
			var t_brake := 2.0
			# Brake at 0.5 m/s/s, the last walking pace gently (the AI's own way), stand 4 s;
			# the run-in scene then starts away at 0.3 m/s/s.
			var t_slow := t_brake + (v0 - 1.2) / brake
			var t_stop := t_slow + 1.2 / final
			speed_at = func(t: float) -> float:
				if t < t_brake: return v0
				if t < t_slow: return v0 - brake * (t - t_brake)
				if t < t_stop: return maxf(0.0, 1.2 - final * (t - t_slow))
				if scene == "runin" and t > t_stop + 4.0: return minf(6.0, .3 * (t - t_stop - 4.0))
				return 0.0
			control_at = func(t: float) -> float:
				if t < t_brake: return 0.0
				if t < t_stop + .5: return -.55 if t < t_slow else -.3
				if scene == "runin" and t > t_stop + 4.0: return .45
				return -.3
			if seconds < 0: seconds = t_stop + (12.0 if scene == "runin" else 3.0)
			if view_kind.is_empty(): view_kind = "onboard" if scene == "runin" else "platform"
		"turnout", "crossover":
			if kmh < 0: kmh = 30.0
			var v := kmh / 3.6
			speed_at = func(_t: float) -> float: return v
			control_at = func(_t: float) -> float: return .15
			if seconds < 0: seconds = 24.0
			if view_kind.is_empty(): view_kind = "trackside"
		"flat":
			if kmh < 0: kmh = 60.0
			var v := kmh / 3.6
			speed_at = func(_t: float) -> float: return v
			control_at = func(_t: float) -> float: return .25
			if seconds < 0: seconds = 14.0
			if view_kind.is_empty(): view_kind = "trackside"
	listener_onboard = view_kind == "onboard"

func _start_s() -> float:
	if scene in ["turnout", "crossover"]: return 1000.0 - 70.0
	return 800.0

## Where the head will stand, from the planned speeds.
func _stop_head() -> float:
	var s := _start_s()
	var t := 0.0
	while t < seconds:
		s += float(speed_at.call(t)) / 120.0
		t += 1.0 / 120.0
		if t > 3.0 and float(speed_at.call(t)) == 0.0: break
	return s

func _place_listener() -> void:
	var formation: Array = view.formation
	match scene:
		"stop", "runin":
			var head := _stop_head()
			if car < 0: car = 6 if formation.size() > 10 else formation.size() / 2
			var back: float = float(formation[car].center)
			listener_point = Vector3(head - back + (3.0 if not listener_onboard else 0.0), 2.4, -3.1)
			listener_look = Vector3(0, 0, 1)
		"turnout", "crossover":
			# Beside the diverging road at its crossing nose, 3 m outside it.
			var junction: Dictionary = sound.layout.junctions[("X" if scene == "crossover" else "R")][0]
			var at: Dictionary = sound.layout.from_node("X" if scene == "crossover" else "R", "J1", junction.nose)
			listener_point = at.pos + at.right * 3.2 + Vector3.UP * 1.6
			listener_look = -at.right
			if car < 0: car = 3
		"flat":
			if car < 0: car = _flat_car()
			# The flat vehicle passes 2.5 m in front of the listener about 6 s in.
			listener_point = Vector3(_start_s() + kmh / 3.6 * 6.0 - float(formation[car].center), 1.6, -2.5)
			listener_look = Vector3(0, 0, 1)
	print("CAPTURE listener ", listener_point, " car ", car, " ", formation[car].model if car >= 0 and car < formation.size() else "")
	if Detail.flats(service, car, str(formation[car].model)).size() > 0: print("CAPTURE car ", car, " has a flat: ", Detail.flats(service, car, str(formation[car].model)))

## A service whose rake has a flat wheel in a coach in its middle third (Detail.flats).
func _flat_service() -> String:
	var profile := "express" if stock in ["icf", "lhb"] else ""
	var formation := Stock.formation(stock, profile)
	for k in 400:
		var id := "FLAT-%d" % k
		for i in range(formation.size() / 3, formation.size() * 2 / 3):
			if not Detail.flats(id, i, str(formation[i].model)).is_empty(): return id
	return "CAPTURE"

## The car whose flat wheel the flat scene shows: the first from the middle with one.
func _flat_car() -> int:
	var formation: Array = view.formation
	for i in range(formation.size() / 2, formation.size()):
		if not Detail.flats(service, i, str(formation[i].model)).is_empty(): return i
	for i in range(formation.size() / 2, 0, -1):
		if not Detail.flats(service, i, str(formation[i].model)).is_empty(): return i
	return formation.size() / 2

## The ride agent's slack chain (game/ride_slack.gd), when present, driven as the ride is.
func _make_slack() -> void:
	if not ResourceLoader.exists("res://game/ride_slack.gd"): return
	var Slack = load("res://game/ride_slack.gd")
	var masses := PackedFloat64Array()
	for entry in view.formation:
		var family := Detail.family(str(entry.model))
		masses.append(123000.0 if family == "loco" else (45000.0 if family == "icf" else 54000.0))
	# The ride's own couplings (game/ride_profiles.gd) when it has them.
	var coupling := {play = .030, travel = .045, stiffness = 2.5e6, solid = 6.0e7, damping = 1.6e5, brake_share = .3}
	if ResourceLoader.exists("res://game/ride_profiles.gd"):
		var couplings = load("res://game/ride_profiles.gd").get("COUPLINGS")
		if couplings is Dictionary: coupling = couplings["screw" if stock == "icf" else "cbc"]
	slack = Slack.new(masses, coupling)
	var chain := PackedInt32Array(); var backs := PackedFloat64Array()
	for i in view.formation.size(): chain.append(i); backs.append(float(view.formation[i].center))
	slack.arrange(chain, 1, backs)

func _process(_delta: float) -> bool:
	if not started: return false
	# Headless, the mixer (Dummy driver) runs at its own pace, slower than the clock: the
	# railway is moved on by the sound actually mixed since the last frame, so what is heard
	# stays in step with where the train is (a frame's mix block, about 20 ms, at worst).
	var got: int = taps.master.get_frames_available()
	for key in taps: pcm[key].append_array(taps[key].get_buffer(taps[key].get_frames_available()))
	var delta := got / float(AudioServer.get_mix_rate())
	if delta <= 0.0: return false
	var before := train.speed
	motion.begin_tick()
	train.speed = speed_at.call(elapsed)
	train.controller = control_at.call(elapsed)
	if train.speed > 0.0: train.advance(world.graph, train.speed * delta)
	motion.end_tick()
	motion.sample(1.0)
	for i in view.cars.size():
		view.cars[i].position = motion.point(float(view.formation[i].center)) + Vector3.UP * 1.8
	if slack != null:
		var acceleration := (train.speed - before) / maxf(delta, .0001)
		var traction := maxf(acceleration, 0.0) if train.controller > .01 else 0.0
		var braking := minf(acceleration, 0.0) if train.controller < -.01 else 0.0
		slack.advance(delta, acceleration, traction, braking, train.speed)
		for hit in slack.hits:
			var item := {car = slack.order[hit.ahead], other = slack.order[hit.ahead + 1], strength = hit.strength, kind = hit.kind}
			view.ride.buffer_hits.append(item)
			hits_made.append(item.merged({t = snappedf(elapsed, .001)}))
		slack.hits.clear()
	_listen()
	# The game's own updates (listening range, sleep, companions), once a frame, by the mix.
	var t0 := Time.get_ticks_usec()
	sound._update(delta)
	var t1 := Time.get_ticks_usec()
	engine._update(delta)
	var t2 := Time.get_ticks_usec()
	stopping._update(delta)
	cost.track += t1 - t0; cost.stopping += Time.get_ticks_usec() - t2; cost.frames += 1
	if int(elapsed * 10) != int((elapsed - delta) * 10):
		timeline.append({t = snappedf(elapsed, .01), kmh = snappedf(train.speed * 3.6, .01), controller = train.controller,
			squeal = snappedf(stopping.squeal_level, .001), voices = sound._squeals.size(), events = sound._events.size()})
	elapsed += delta
	if elapsed >= seconds:
		started = false
		_save()
		OS.kill(OS.get_process_id())
	return false

## The listener: standing still beside the line, or riding in the chosen vehicle.
func _listen() -> void:
	if listener_onboard:
		var same: Array = sound._bogies.filter(func(b): return b.car == car)
		var front: Vector3 = sound._point_at(same[0].x)
		var rear: Vector3 = sound._point_at(same[-1].x)
		var tangent := (front - rear).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var across := 1.2 if window else -.6
		ear.position = (front + rear) * .5 + right * across + Vector3.UP * 2.65
		ear.look_at(ear.position + tangent)
		var model: String = view.formation[car].model
		var space := Space.compartment(model, Vector3(across, 2.65, 0), Stock.geometry(model).pitch, 0)
		space.car = car; space.service = train.id
		space.velocity = tangent * train.speed
		stub.audio_space = space
	else:
		ear.position = listener_point
		ear.look_at(listener_point + listener_look)
		ear.pivot = listener_point
		stub.audio_space = {inside = false, exposure = 1.0, room = 0.0}

func _save() -> void:
	var rate := int(AudioServer.get_mix_rate())
	var base := ProjectSettings.globalize_path(out).get_basename()
	for key in pcm:
		var path: String = base + ("" if key == "master" else "-" + key) + ".wav"
		_write(path, pcm[key], rate)
	var info := {scene = scene, stock = stock, view = view_kind, kmh = kmh, car = car, details = details, service = service,
		model = view.formation[car].model if car >= 0 else "", seconds = seconds, rate = rate, buses = pcm.keys(),
		events = stopping.events, buffer_hits = hits_made, flats = sound._flats, heard = sound.debug_events.size(),
		wings = sound.debug_events.filter(func(e): return str(e.contact).ends_with("w") or str(e.contact).ends_with("t")).size(),
		flat_strikes = sound.debug_events.filter(func(e): return str(e.contact).begins_with("flat")).size(), timeline = timeline,
		ms_a_frame = {track = snappedf(cost.track * .001 / maxi(1, cost.frames), .001), stopping = snappedf(cost.stopping * .001 / maxi(1, cost.frames), .001)}}
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info, " ")); f.close()
	print("CAPTURE wall %.2f s, railway %.2f s, mix rate %d, driver %s" % [(Time.get_ticks_usec() - _wall) * .000001, elapsed, rate, AudioServer.get_driver_name()])
	print("CAPTURE cost a frame: track %.3f ms, stopping %.3f ms" % [info.ms_a_frame.track, info.ms_a_frame.stopping])
	print("CAPTURE wrote %s (%.2f s); events %s heard %d wings %d flats %d hits %d" % [base, pcm.master.size() / float(rate), stopping.events, info.heard, info.wings, info.flat_strikes, hits_made.size()])

func _write(path: String, frames: PackedVector2Array, rate: int) -> void:
	var data := PackedByteArray(); data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data.size()); f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16); f.store_16(1); f.store_16(2); f.store_32(rate); f.store_32(rate * 4); f.store_16(4); f.store_16(16)
	f.store_buffer("data".to_ascii_buffer()); f.store_32(data.size()); f.store_buffer(data); f.close()
