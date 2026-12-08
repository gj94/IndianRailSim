extends RefCounted
## The detail sounds of 7 December 2026 (docs/train-sounds.md): brake squeal by stock,
## flange squeal and the check rail's rub in points, the second hit at a crossing nose,
## wheel flats and buffer knocks; each with its own mixer level. Presentation only.
const Detail := preload("res://game/train_detail_sound.gd")
const Sound := preload("res://game/platform_audio.gd")
const Stopping := preload("res://game/stopping_audio.gd")
const Acoustics := preload("res://game/platform_acoustics.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const Menu := preload("res://game/audio_menu.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Motion := preload("res://game/train_motion.gd")
const DT := 1.0 / 60.0

class Options extends RefCounted:
	var reference := false
	var headphones := false
	var levels := {}
	var muted := {}
	func gain(key: String) -> float:
		if muted.get(key, false): return 0.0
		return db_to_linear(float(levels.get(key, 0.0)))

class Game extends RefCounted:
	var train
	var audio_space := {inside = false, exposure = 1.0, room = 0.0}
	var audio_options := Options.new()
	var profiling := false
	var cam

class Ear extends Node3D:
	var mode := 0
	var pivot := Vector3.ZERO

class View extends RefCounted:
	var train: Train
	var formation: Array = []
	var motion
	var ride = null

class Ride extends RefCounted:
	var buffer_hits := []

func test_stock_rules():
	var expect := {"icf_sl": "icf", "lhb_3a": "disc", "ab2_gs": "disc", "ir_tejas_cc": "disc", "vb_mc": "vb", "ir_memu_dmc": "unit", "wap7": "loco", "ir_wdp4d": "loco"}
	for model in expect:
		if Detail.family(model) != expect[model]: return "%s is %s, not %s" % [model, Detail.family(model), expect[model]]
	if not (Detail.brake_level("icf_sl") > 3.0 * Detail.brake_level("lhb_sl") and Detail.brake_level("lhb_sl") > 2.0 * Detail.brake_level("vb_mc")):
		return "Brake squeal must be loud on ICF blocks, soft on LHB discs, near silent on Vande Bharat"
	if Detail.brake_onset("lhb_sl").x >= Detail.brake_onset("icf_sl").x: return "Disc brakes squeal only in the last few km/h"
	if not (Detail.flange_factor("icf_sl") > Detail.flange_factor("lhb_sl") and Detail.flange_factor("lhb_sl") > Detail.flange_factor("vb_mc")): return "Flange squeal by stock"
	if Detail.coupling_clank("icf_sl", "icf_gs").get("dull", true) or not Detail.coupling_clank("lhb_sl", "lhb_gs").get("dull", false): return "Screw couplings knock sharp, centre buffer couplers dull"
	if not Detail.coupling_clank("vb_mc", "vb_tc_cc").is_empty() or not Detail.coupling_clank("ir_memu_dmc", "ir_memu_dmc").is_empty(): return "Units and Vande Bharat do not knock"
	if Detail.coupling_clank("wap7", "icf_gs").is_empty(): return "A locomotive knocks against an ICF rake"
	return true

func test_draws_are_fixed_and_shared_out_by_stock():
	var formation := Stock.formation("icf", "express")
	var flats := 0; var cars := 0; var squeals := 0
	for k in 60:
		for i in formation.size():
			var model: String = formation[i].model
			if Detail.family(model) != "icf": continue
			cars += 1
			var a := Detail.flats("K%d" % k, i, model)
			if a != Detail.flats("K%d" % k, i, model): return "Flats must be the same each time"
			if not a.is_empty(): flats += 1
			if not Detail.brake_voice("K%d" % k, i, 3, model).is_empty(): squeals += 1
	var flat_share := flats / float(cars)
	var squeal_share := squeals / float(cars)
	if flat_share < .025 or flat_share > .09: return "ICF coaches with a flat wheel: %.3f" % flat_share
	if squeal_share < .7 or squeal_share > .9: return "ICF coaches squealing at a stop: %.3f" % squeal_share
	if Detail.flats("K1", 3, "wap7").size() > 0: return "No flats on the locomotive"
	# The draw is well mixed: neighbouring cars do not all draw alike.
	var near := 0
	for i in 200: near += 1 if absi(Detail.draw("x/%d" % i) - Detail.draw("x/%d" % (i + 1))) < 1000000 else 0
	return true if near < 3 else "Draws of neighbouring texts are alike"

func test_each_detail_sound_has_its_own_level_and_mute():
	for key in Prefs.DETAILS:
		if not Menu.NAMES.has(key) or not Menu.DETAILS.has(key): return "Unexplained detail sound " + key
		if not key in Menu.DETAIL_ORDER: return key + " is not on the mixer page"
		if Prefs.LAYERS.has(key): return key + " must not change the seven sounds"
	var path := "user://test-detail-audio.cfg"
	var prefs := Prefs.new(path)
	if prefs.gain("brake_squeal") != 1.0: return "Detail sounds start at their standard level"
	prefs.levels.flats = -6.0; prefs.muted.buffers = true; prefs.save()
	var loaded := Prefs.new(path)
	var ok: bool = absf(loaded.gain("flats") - db_to_linear(-6.0)) < 1e-6 and loaded.gain("buffers") == 0.0 and loaded.gain("points") == 1.0
	loaded.preset("quiet")
	ok = ok and loaded.levels.brake_squeal < 0.0 and not loaded.muted.buffers
	DirAccess.remove_absolute(path); Prefs.new()
	return true if ok else "Levels and mutes are kept and presets reset them"

func test_turnout_demand_needs_speed_and_grows_with_it():
	if Acoustics.turnout_demand(.2, 1, 1) != Vector2.ZERO: return "Nothing at a crawl"
	var slow := Acoustics.turnout_demand(2.0, 1, 1)
	var fast := Acoustics.turnout_demand(8.3, 1, 1)
	if not (fast.x > slow.x and fast.y > slow.y and fast.x <= 1.0): return "Grows with speed: %s %s" % [slow, fast]
	return true if Acoustics.turnout_demand(8.3, 0, .5).x == 0.0 else "Each part apart"

## A rake over facing points onto the diverging road (a 441 m lead), as the sound hears it.
static func _points_world() -> RailWorld:
	var world := RailWorld.new()
	var g := world.graph
	g.add_node("A0", Vector3(0, 0, 0)); g.add_node("J", Vector3(1000, 0, 0)); g.add_node("A1", Vector3(3000, 0, 0))
	g.add_edge("A_in", "A0", "J"); g.add_edge("A_out", "J", "A1")
	var points := []
	for i in range(1, 36):
		var a := 70.0 * i / 35.0 / 441.0
		points.append(Vector3(1000 + 441 * sin(a), 0, 441 - 441 * cos(a)))
	var a_end := 70.0 / 441.0
	g.add_node("C", Vector3(1000 + 441 * sin(a_end), 0, 441 - 441 * cos(a_end)) + Vector3(cos(a_end), 0, sin(a_end)) * 600.0)
	g.add_edge("R", "J", "C", points)
	g.add_switch("J", "A_in", "A_out", "R")
	g.switches.J.reversed = true
	return world

## Runs `choice` at `kmh` from 20 m before the points for `seconds`; the sound's debug events.
static func _run_points(choice: String, kmh: float, seconds: float, on: bool, service: String = "T1") -> Dictionary:
	Sound.details = on
	var world := _points_world()
	var profile := "express" if choice in ["icf", "lhb"] else ""
	var train := Train.new(service, Stock.length_of(choice, profile))
	Stock.configure(train, choice, profile)
	world.place_train(train, "A_in", 980.0, 1)
	var motion := Motion.new(train, world.graph)
	var game := Game.new()
	game.train = train
	var tree: Node = (Engine.get_main_loop() as SceneTree).root
	var ear := Ear.new(); tree.add_child(ear)
	var sound := Sound.new(); sound.game = game; tree.add_child(sound); sound.set_process(false)
	sound.motion = motion
	sound.setup(train, world, ear, Stock.sound_axles(choice, false, profile))
	sound.listener_owner = sound
	var squeal := 0.0
	for frame in int(seconds / DT):
		motion.begin_tick(); train.speed = kmh / 3.6; train.advance(world.graph, train.speed * DT); motion.end_tick(); motion.sample(1.0)
		var head: Dictionary = motion.locate(0.0)
		ear.global_position = world.graph.position(head.edge, head.s) + Vector3(0, 3, 4)
		sound._track_sound(train.speed, kmh, DT)
		for state in sound.active_squeal: squeal = maxf(squeal, float(state.level))
	var result := {events = sound.debug_events.duplicate(), squeal = squeal, flats = sound._flats.duplicate(true)}
	sound.free(); ear.free()
	Sound.details = true
	return result

func test_points_give_a_second_hit_at_the_nose_only_with_the_details():
	var before := _run_points("icf", 30.0, 12.0, false)
	var after := _run_points("icf", 30.0, 12.0, true)
	var wings: Array = after.events.filter(func(e): return str(e.contact).ends_with("w"))
	if before.events.any(func(e): return str(e.contact).ends_with("w") or str(e.contact).ends_with("t")): return "No second hit without the details"
	if wings.is_empty(): return "No second hit at the crossing nose"
	# Facing: WING_GAP before the nose's own hit, by the same axle; never started more than
	# 15 ms late, so where the nose was found only just in time the gap is shorter.
	var exact := 0
	var want := Sound.WING_GAP / (30.0 / 3.6)
	for wing in wings:
		var nose_key: String = str(wing.contact).trim_suffix("w")
		var nose: Array = after.events.filter(func(e): return e.contact == nose_key and e.axle == wing.axle)
		if nose.is_empty(): return "A second hit without its nose: " + str(wing.contact)
		var gap: float = nose[0].physical - wing.physical
		if gap < .0 or gap > want + .002: return "Second hit %.4f s before the nose's, not up to %.4f" % [gap, want]
		if absf(gap - want) <= .002: exact += 1
	return true if exact * 2 >= wings.size() else "Most second hits come WING_GAP before the nose: %d of %d" % [exact, wings.size()]

func test_the_diverging_road_squeals_more_and_by_stock():
	var before := _run_points("icf", 30.0, 12.0, false)
	var icf := _run_points("icf", 30.0, 12.0, true)
	var vb := _run_points("vb8", 30.0, 12.0, true)
	if not (float(icf.squeal) > float(before.squeal) * 1.15): return "The points add flange squeal: %.3f -> %.3f" % [before.squeal, icf.squeal]
	if not (float(vb.squeal) < float(icf.squeal)): return "A Vande Bharat squeals less than an ICF rake: %.3f vs %.3f" % [vb.squeal, icf.squeal]
	return true

func test_a_flat_wheel_strikes_once_a_turn():
	# A service whose rake has a flat wheel.
	var service := ""
	var formation := Stock.formation("icf", "express")
	for k in 200:
		for i in formation.size():
			if not Detail.flats("F%d" % k, i, str(formation[i].model)).is_empty(): service = "F%d" % k
		if not service.is_empty(): break
	var run := _run_points("icf", 60.0, 4.0, true, service)
	if run.flats.is_empty(): return "The rake has no flat wheel"
	var axle: int = run.flats[0].axle
	var strikes: Array = run.events.filter(func(e): return str(e.contact).begins_with("flat:%d:" % axle))
	if strikes.size() < 15: return "Only %d strikes in 4 s at 60 km/h" % strikes.size()
	var turn: float = run.flats[0].turn / (60.0 / 3.6)
	for i in range(1, strikes.size()):
		if absf(strikes[i].physical - strikes[i - 1].physical - turn) > .002: return "Strikes %.4f s apart, a turn is %.4f s" % [strikes[i].physical - strikes[i - 1].physical, turn]
	var off := _run_points("icf", 60.0, 2.0, false, service)
	return true if not off.events.any(func(e): return str(e.contact).begins_with("flat")) else "No flats without the details"

## A train braking to a stand: the brake squeal's loudest wheel (Stopping.squeal_level).
static func _stop(choice: String, handle: float, decel: float = .5) -> Dictionary:
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO); world.graph.add_node("b", Vector3(3000, 0, 0)); world.graph.add_edge("L", "a", "b")
	var profile := "express" if choice in ["icf", "lhb"] else ""
	var train := Train.new("S1", Stock.length_of(choice, profile))
	Stock.configure(train, choice, profile)
	world.place_train(train, "L", 1000.0, 1)
	var motion := Motion.new(train, world.graph)
	var game := Game.new(); game.train = Train.new("other", 20)
	var tree: Node = (Engine.get_main_loop() as SceneTree).root
	var ear := Ear.new(); tree.add_child(ear); game.cam = ear
	ear.set_meta("on_platform", true)
	var view := View.new(); view.train = train; view.formation = Stock.formation(choice, profile); view.motion = motion; view.ride = Ride.new()
	var sound := Sound.new(); sound.game = game; tree.add_child(sound); sound.set_process(false); sound.motion = motion
	sound.setup(train, world, ear, Stock.sound_axles(choice, false, profile))
	var stopping := Stopping.new(); tree.add_child(stopping); stopping.set_process(false)
	stopping.setup(game, view, sound)
	var peak := {}
	var standing := 0.0
	var speed := 6.0
	var played := 0
	var time := 0.0
	while standing < 1.0 and time < 12.0:
		time += DT
		speed = maxf(0.0, speed - decel * DT)
		motion.begin_tick(); train.speed = speed; train.controller = -handle
		if speed > 0.0: train.advance(world.graph, speed * DT)
		motion.end_tick(); motion.sample(1.0)
		ear.global_position = motion.point(200.0) + Vector3(0, 2.4, -3)
		stopping._update(DT)
		var kmh := snappedf(speed * 3.6, 1.0)
		peak[kmh] = maxf(float(peak.get(kmh, 0.0)), stopping.squeal_level)
		if speed == 0.0: standing += DT; peak["stand"] = maxf(float(peak.get("stand", 0.0)), stopping.squeal_level)
		for voice in stopping.squeal_voices: played = maxi(played, 1 if voice.player.playing and speed == 0.0 and standing > .3 else 0)
	view.ride.buffer_hits.append({car = 5, other = 6, strength = .4, kind = "run_in"})
	stopping._update(DT)
	var settled: int = stopping.events.clank
	view.ride.buffer_hits.append({car = 5, other = 6, strength = .4, kind = "run_in"})
	stopping._time = 0.0
	stopping._update(DT)
	if stopping.events.clank != settled or not view.ride.buffer_hits.is_empty(): played = -1
	var result := {peak = peak, clank = stopping.events.clank, left = view.ride.buffer_hits.size(), knocks = not stopping.clank_voices.is_empty(), playing_at_stand = played}
	stopping.free(); sound.free(); ear.free()
	return result

func test_brake_squeal_by_stock_in_the_last_few_kmh():
	var icf := _stop("icf", .5)
	var lhb := _stop("lhb", .5)
	var vb := _stop("vb8", .5)
	var coasting := _stop("icf", 0.0, .02)
	if float(icf.peak.get(4.0, 0.0)) <= 0.0 or float(icf.peak.get(2.0, 0.0)) < .5: return "ICF blocks squeal in the last 5 km/h, loud below 2.5: %s" % icf.peak
	for kmh in [22.0, 12.0, 8.0, 6.0]:
		if float(icf.peak.get(kmh, 0.0)) > 0.0: return "No squeal above 5 km/h: %s" % icf.peak
	if float(icf.peak.get("stand", 1.0)) != 0.0 or icf.playing_at_stand: return "It stops dead with the wheels"
	var top := func(r: Dictionary) -> float:
		var m := 0.0
		for k in r.peak: m = maxf(m, float(r.peak[k]))
		return m
	if not (top.call(lhb) < .4 * top.call(icf) and top.call(vb) < .4 * top.call(lhb) and top.call(vb) > 0.0): return "ICF %.3f, LHB %.3f, VB %.3f" % [top.call(icf), top.call(lhb), top.call(vb)]
	# Above the discs' onset only the locomotive's own tread blocks squeal.
	if float(lhb.peak.get(4.5, lhb.peak.get(5.0, 0.0))) > Detail.BRAKE_LEVEL.loco + 1e-6: return "Discs only in the last few km/h: %s" % lhb.peak
	if top.call(coasting) > 0.0: return "No squeal with the brakes off"
	return true

func test_buffer_knocks_are_read_and_cleared_by_stock():
	var icf := _stop("icf", .5)
	var vb := _stop("vb8", .5)
	if icf.clank != 1 or icf.left != 0: return "An ICF run-in knocks once and the hit is cleared: %s" % icf
	if icf.playing_at_stand < 0: return "No knocks in the first seconds a train is on the railway (its slack settling)"
	if vb.knocks or vb.left != 0: return "A Vande Bharat has no knock, and its hits are still cleared: %s" % vb
	return true
