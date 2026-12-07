extends RefCounted
## A fixed stretch of train sound for tests/test_sound_sameness.gd and
## tools/sound_sameness.gd: a WAP-7 and ICF rake runs in over a set of points onto a
## 300 m curve and comes to a stand, heard with the head out of the cab window
## (looking ahead, then back along the train, as the arrival benchmark does); a MEMU
## passes on the next line, over a reverse curve, and another stands beside it. Every value the train sound
## hands the mixer is recorded (platform_audio.gd mix_log), frame by frame.
const Sound := preload("res://game/platform_audio.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Motion := preload("res://game/train_motion.gd")
const DT := 1.0 / 60.0

class Options extends RefCounted:
	var reference := false
	var headphones := false

class Game extends RefCounted:
	var train
	var audio_space := {}
	var audio_options := Options.new()
	var profiling := false

class Ear extends Node3D:
	var mode := 3
	var pivot := Vector3.ZERO

## Far from the origin, as the surveyed railway is: the line the rake runs on is built
## from double-precision coordinates (add_metric_edge) as the geographic map's are; the
## next lines are plain polylines, the passing one with a reverse curve where it passes.
const ORIGIN := Vector3(60000, 12, 30000)

static func _metric(g: TrackGraph, id: String, at: Vector3) -> void:
	g.add_metric_node(id, [ORIGIN.x + at.x, ORIGIN.y + at.y, ORIGIN.z + at.z])

static func graph() -> TrackGraph:
	var g := TrackGraph.new()
	_metric(g, "A", Vector3.ZERO)
	_metric(g, "J", Vector3(1500, 0, 0))
	var curve := []
	for i in range(1, 30):
		var angle := deg_to_rad(60.0 * i / 30.0)
		curve.append([ORIGIN.x + 1500 + 300 * sin(angle), ORIGIN.y, ORIGIN.z + 300 - 300 * cos(angle)])
	var end: Vector3 = Vector3(1500 + 300 * sin(PI / 3), 0, 300 - 300 * cos(PI / 3)) + Vector3(cos(PI / 3), 0, sin(PI / 3)) * 800
	_metric(g, "B", end)
	_metric(g, "C", Vector3(1900, 0, -30))
	g.add_metric_edge("T", "A", "J", [], 30.0)
	g.add_metric_edge("N", "J", "B", curve, 30.0)
	g.add_metric_edge("R", "J", "C", [], 30.0)
	g.add_switch("J", "T", "N", "R")
	var jog := []
	var at := Vector3(1460, 0, -5)
	var heading := 0.0
	for k in 42:
		heading += (2.0 / 300.0) * (1.0 if k < 21 else -1.0)
		at += Vector3(cos(heading), 0, -sin(heading)) * 2.0
		jog.append(ORIGIN + at)
	g.add_node("P0", ORIGIN + Vector3(0, 0, -5)); g.add_node("P1", ORIGIN + Vector3(3000, 0, at.z))
	g.add_edge("P", "P0", "P1", [ORIGIN + Vector3(1460, 0, -5)] + jog)
	g.add_node("Q0", ORIGIN + Vector3(0, 0, -10)); g.add_node("Q1", ORIGIN + Vector3(3000, 0, -10))
	g.add_edge("Q", "Q0", "Q1")
	return g

## Own train's speed (m/s) at a frame: 22 m/s, braking at 1 m/s/s from 10 s, then standing.
static func own_speed(frame: int) -> float:
	var t := frame * DT
	return 22.0 if t < 10.0 else maxf(0.0, 22.0 - (t - 10.0))

## Runs the stretch; returns one Array of mix-log entries per frame.
static func run(frames: int = 2100, profiling: bool = false) -> Array:
	seed(4242)
	var world := RailWorld.new()
	world.graph = graph()
	var tree_root: Node = (Engine.get_main_loop() as SceneTree).root
	var specs := [["OWN", "icf", "T", 1200.0, 1], ["PASS", "memu3", "P", 1900.0, -1], ["STAND", "memu3", "Q", 1500.0, 1]]
	var trains := []
	var motions := []
	var sounds := []
	var game := Game.new()
	game.profiling = profiling
	var ear := Ear.new()
	tree_root.add_child(ear)
	for spec: Array in specs:
		var train := Train.new(spec[0], 100.0)
		Stock.configure(train, spec[1])
		world.place_train(train, spec[2], spec[3], spec[4])
		train.automatic = false; train.controller = 0.0
		trains.append(train)
		motions.append(Motion.new(train, world.graph))
	game.train = trains[0]
	for i in trains.size():
		var sound := Sound.new()
		sound.game = game
		tree_root.add_child(sound)
		sound.motion = motions[i]
		if not sounds.is_empty(): sound.layout = sounds[0].layout
		sound.setup(trains[i], world, ear, Stock.sound_axles(specs[i][1]))
		sound.set_process(false)
		sounds.append(sound)
	for sound in sounds: sound.listener_owner = sounds[0]
	sounds[0].prepare_routes()
	for sound in sounds: sound.settle_range()
	var log := []
	# Profiling leaves the log off: it costs time of its own.
	Sound.mix_log = null if profiling else []
	for frame in frames:
		var speeds := [own_speed(frame), 25.0, 0.0]
		for i in trains.size():
			motions[i].begin_tick()
			trains[i].speed = speeds[i]
			if speeds[i] > 0.0: trains[i].advance(world.graph, speeds[i] * DT)
			motions[i].end_tick()
			motions[i].sample(.5)
		# Head out of the cab, 1.9 m out and 3.2 m up; looking ahead, then back.
		var loc: Dictionary = motions[0].locate(8.0)
		var tangent: Vector3 = world.graph.tangent(loc.edge, loc.s, loc.dir)
		var at: Vector3 = world.graph.position(loc.edge, loc.s) + tangent.cross(Vector3.UP) * 1.9 + Vector3.UP * 3.2
		var looking: Vector3 = tangent if frame < 700 else -tangent
		ear.global_transform = Transform3D(Basis.looking_at(looking, Vector3.UP), at)
		ear.pivot = at
		var head: Dictionary = motions[0].locate(0.0)
		game.audio_space = {inside = false, exposure = 1.0, room = 0.0, model = "icf_gs", position = Vector3.ZERO, car = 2, service = "OWN",
			velocity = world.graph.tangent(head.edge, head.s, head.dir) * trains[0].speed, tunnel = 0.0}
		for sound in sounds: sound._process(DT)
		if not profiling:
			log.append(Sound.mix_log)
			Sound.mix_log = []
	Sound.mix_log = null
	var debug := []
	for sound in sounds: debug.append(sound.debug_events.duplicate(true))
	log.append([["debug_events", debug]])
	for sound in sounds: sound.free()
	ear.free()
	return log

## One line a frame: the number of mixer values and a hash of their exact bytes.
static func digest(log: Array) -> PackedStringArray:
	var lines := PackedStringArray()
	for entries: Array in log:
		var bytes := PackedByteArray()
		for entry in entries: bytes.append_array(var_to_bytes(entry))
		lines.append("%d %d" % [entries.size(), hash(bytes)])
	return lines
