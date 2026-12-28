extends RefCounted
## The train sound's main-thread savings (R75) must not change what is heard:
## looking ahead finds the same contacts as a sweep, squeal is skipped only where
## its level is exactly zero, and only other trains at a distance are controlled
## less often.
const Sweep := preload("res://game/contact_sweep.gd")
const Contacts := preload("res://game/track_contacts.gd")
const Acoustics := preload("res://game/platform_acoustics.gd")
const Sound := preload("res://game/platform_audio.gd")

class Options extends RefCounted:
	var reference := true
	var headphones := false

class Game extends RefCounted:
	var train
	var audio_space := {}
	var audio_options := Options.new()

func _graph() -> TrackGraph:
	var g := TrackGraph.new()
	for i in 4: g.add_node(str(i), Vector3(i * 400, 0, 0))
	for i in 3: g.add_edge("E" + str(i), str(i), str(i + 1))
	return g

func test_looking_ahead_finds_the_same_contacts_as_a_sweep():
	var g := _graph()
	var layout := Contacts.new(g)
	var cases := [
		[{edge="E0", s=10.0, dir=1}, {edge="E0", s=31.5, dir=1}],     # within one edge
		[{edge="E0", s=392.0, dir=1}, {edge="E1", s=9.0, dir=1}],     # across a node
		[{edge="E1", s=30.0, dir=-1}, {edge="E1", s=4.0, dir=-1}],    # the other way
		[{edge="E0", s=10.0, dir=1}, {edge="E0", s=10.0, dir=1}],     # standing
		[{edge="E0", s=10.0, dir=1}, {edge="E2", s=10.0, dir=1}]]     # a jump: nothing
	for pair: Array in cases:
		var sweep := Sweep.new()
		sweep.previous = [pair[0]]
		var expected: Array = sweep.advance([pair[1]], layout, .2)
		var found: Array = Sweep.between(pair[0], pair[1], layout, .2, 0)
		if found.size() != expected.size(): return "%s -> %s: %d contacts, a sweep finds %d" % [pair[0], pair[1], found.size(), expected.size()]
		for i in found.size():
			if found[i].contact.key != expected[i].contact.key or not is_equal_approx(found[i].relative, expected[i].relative): return "Contact %d differs between look-ahead and sweep" % i
	return true

func test_squeal_is_exactly_zero_below_the_curvature_the_gate_uses():
	# platform_audio.gd skips a bogie whose axles have all stayed at or below
	# |curvature| * wheelbase / 2 = 0.0004 for the whole history.
	for wheelbase: float in [2.4, 2.56, 2.896, 4.2]:
		var limit: float = .0004 * 2.0 / wheelbase
		for speed: float in [1.0, 15.0, 36.0]:
			if Acoustics.squeal_demand(speed, limit, wheelbase) != 0.0: return "Squeal demand is not zero at the gate's limit (wheelbase %.2f)" % wheelbase
			if Acoustics.squeal_demand(speed, -limit, wheelbase) != 0.0: return "Squeal demand is not zero at the gate's limit on the other hand"
			if Acoustics.squeal_demand(speed, limit * 3.0, wheelbase) <= 0.0: return "No squeal above the limit: the test no longer covers the gate"
	return true

func test_every_train_in_the_game_is_heard_only_near_the_listener():
	var sound := Sound.new()
	var own := Train.new("OWN", 100.0)
	var other := Train.new("OTHER", 100.0)
	var game := Game.new()
	game.train = own
	sound.train = other
	sound.nearest_distance = 1500.0
	# Tools and tests have no game: every frame, full level.
	if sound.update_interval() != 1 or sound.track_fade() != 1.0 or sound.ranged():
		sound.free(); return "Without a game the sound must be controlled every frame at full level"
	sound.game = game
	var readings := {}
	for distance: float in [20.0, 40.0, 55.0, 70.0, 1500.0]:
		sound.nearest_distance = distance
		readings[distance] = sound.track_fade()
	sound.train = own
	var mine := [sound.track_fade(), sound.ranged()]
	sound.nearest_distance = 10.0
	var mine_near := sound.track_fade()
	sound.reference_mode = true
	var reference := [sound.track_fade(), sound.ranged()]
	sound.free()
	if readings[20.0] != 1.0 or readings[40.0] != 1.0: return "A train within 40 m must be heard at full level"
	if readings[55.0] <= 0.0 or readings[55.0] >= 1.0: return "Track sound should be fading at 55 m"
	if readings[70.0] != 0.0 or readings[1500.0] != 0.0: return "Track sound must be silent from 70 m"
	if mine != [0.0, true]: return "Your own train 1.5 km from the camera must be silent too (only its horn carries)"
	if mine_near != 1.0: return "Your own train beside the listener must be at full level"
	if reference != [1.0, false]: return "The reference player is not ranged"
	if Sound.WAKE_DISTANCE >= Sound.SILENT_DISTANCE or Sound.WAKE_DISTANCE <= Sound.FADE_DISTANCE: return "A dormant train must wake inside the silent distance, while it is still fading in"
	if Sound.SILENT_DISTANCE > 80.0: return "The listening range has grown past 80 m"
	return true

class Ear extends Node3D:
	var mode := 0
	var pivot := Vector3.ZERO

func test_a_passing_train_wakes_sounds_its_joints_and_goes_quiet_again():
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(4000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	var passing := Train.new("PASS", 100.0)
	preload("res://sim/stock/ported_stock.gd").configure(passing, "memu3")
	world.place_train(passing, "main", 300, 1)
	passing.automatic = false; passing.controller = 0.0; passing.speed = 30.0
	var tree_root: Node = (Engine.get_main_loop() as SceneTree).root
	var ear := Ear.new()
	tree_root.add_child(ear)
	ear.position = Vector3(1700, 3, 6); ear.pivot = ear.position
	var sound := Sound.new()
	tree_root.add_child(sound)
	var game := Game.new()
	game.train = Train.new("MINE", 100.0) # the listener rides another train
	sound.setup(passing, world, ear, preload("res://sim/stock/ported_stock.gd").sound_axles("memu3"))
	sound.set_process(false)
	sound.game = game
	var asleep_at_start := false; var woke_at := -1.0; var heard_joints := false; var slept_again_at := -1.0
	var nearest_awake := INF
	var playing_while_dormant := 0; var unbypassed_while_dormant := 0; var playing_awake := 0
	for frame in 60 * 110:
		world.step(1.0 / 60.0)
		passing.speed = 30.0 # keep it rolling past
		sound._process(1.0 / 60.0)
		var distance: float = sound.distance_to_listener()
		if frame == 30:
			asleep_at_start = sound._asleep
			for child in sound.get_children():
				if child is AudioStreamPlayer and child.playing: playing_while_dormant += 1
			for name in sound._buses:
				if not AudioServer.is_bus_bypassing_effects(AudioServer.get_bus_index(name)): unbypassed_while_dormant += 1
		if not sound._asleep and frame > 30:
			if woke_at < 0: woke_at = distance
			nearest_awake = minf(nearest_awake, distance)
			if sound._events.size() > 0 and distance < 60.0: heard_joints = true
			if distance < 20.0 and playing_awake == 0:
				for child in sound.get_children():
					if child is AudioStreamPlayer and child.playing: playing_awake += 1
		if sound._asleep and woke_at >= 0 and slept_again_at < 0 and frame > 60 * 50: slept_again_at = distance
		if passing.head_s > 3800.0: break
	sound.free(); ear.free()
	if not asleep_at_start: return "A train 1.4 km from the listener was not dormant"
	if playing_while_dormant > 0: return "%d players still playing on a dormant train: the mixer still works for it" % playing_while_dormant
	if unbypassed_while_dormant > 0: return "%d of a dormant train's buses still run their effects" % unbypassed_while_dormant
	if playing_awake < 3: return "Only %d players running beside the listener: waking did not restart the track, rolling and body" % playing_awake
	if woke_at < 0: return "The train never woke as it approached"
	if woke_at > Sound.SILENT_DISTANCE or woke_at < Sound.WAKE_DISTANCE - 10.0: return "It woke %.0f m away, not just inside %.0f m" % [woke_at, Sound.WAKE_DISTANCE]
	if nearest_awake > 20.0: return "The train never came close (nearest %.0f m): the test is not exercising a pass" % nearest_awake
	if not heard_joints: return "No rail joints were scheduled as the train passed the listener"
	if slept_again_at < 0: return "The train did not go dormant again after it had gone"
	# Going dormant is judged from the nearest bogie; this test measures at five points along the train.
	if slept_again_at < Sound.SILENT_DISTANCE - 15.0: return "It went dormant only %.0f m away" % slept_again_at
	return true

func test_a_standing_train_beside_the_listener_leaves_nothing_playing():
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(4000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	var train := Train.new("STAND", 100.0)
	preload("res://sim/stock/ported_stock.gd").configure(train, "memu3")
	world.place_train(train, "main", 300, 1)
	train.automatic = false; train.controller = 0.0; train.speed = 0.0
	var tree_root: Node = (Engine.get_main_loop() as SceneTree).root
	var ear := Ear.new()
	tree_root.add_child(ear)
	ear.position = Vector3(250, 3, 6); ear.pivot = ear.position
	var sound := Sound.new()
	tree_root.add_child(sound)
	var game := Game.new()
	game.train = Train.new("MINE", 100.0)
	sound.setup(train, world, ear, preload("res://sim/stock/ported_stock.gd").sound_axles("memu3"))
	sound.set_process(false)
	sound.game = game
	for frame in 60: sound._process(1.0 / 60.0)
	var standing := [sound._rolling_idle, sound._rolling.playing, sound._asleep]
	var playing_standing := []
	for child in sound.get_children():
		if child is AudioStreamPlayer and child.playing: playing_standing.append(child.bus)
	# Changing ends while it stands: the voices rest, and there is none to stop (a script error, 28 December 2026).
	sound.set_axles(preload("res://sim/stock/ported_stock.gd").sound_axles("memu3"))
	var changed: bool = sound._bogies.size() > 0 and sound._bogies.all(func(b): return b.get("ids", [0]).is_empty())
	train.speed = 8.0
	for frame in 30:
		world.step(1.0 / 60.0); train.speed = 8.0
		sound._process(1.0 / 60.0)
	var voices: bool = sound._bogies.all(func(b): return b.get("ids", []).size() == 2)
	var moving := [sound._rolling_idle, sound._rolling.playing, sound._roll_gain > 0.0]
	var shared: bool = sound._rolling_waves == preload("res://game/body_v2_audio.gd").shared_waves().rolling and sound._squeal_waves == Sound.shared_squeal_waves()
	sound.free(); ear.free()
	if not changed: return "Changing ends at a stand did not go through"
	if not voices: return "A bogie has no rolling voice after changing ends and moving off"
	if standing[2]: return "The train beside the listener went dormant: the test is not exercising rolling"
	if standing[0] != true or standing[1] != false: return "A standing train still plays its rolling voices (idle %s, playing %s)" % [standing[0], standing[1]]
	if not playing_standing.is_empty(): return "A standing train beside the listener still has players running (silent, they keep their buses' effects running in the mixer): %s" % [playing_standing]
	if moving[0] != false or moving[1] != true or not moving[2]: return "Moving off did not start the rolling voices again (idle %s, playing %s, gain rising %s)" % moving
	if not shared: return "The rolling and squeal waves are not the one shared set"
	return true
