extends SceneTree
## How much main-thread time does train sound take at a busy station? Restores the
## shipped day at 08:00, gives sound to every train within 2.2 km of Ernakulam Junction
## and controls it for 30 simulated seconds at 60 Hz. No rendering, dummy audio driver.
##   <godot> --headless --audio-driver Dummy --path . --script res://tools/profile_station_audio.gd [-- --lod]
## --lod treats the trains as trains other than the player's, so the distance rule
## (platform_audio.gd update_interval) applies; without it every train is controlled every frame.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Sound := preload("res://game/platform_audio.gd")
class FakeOptions extends RefCounted:
	var reference := true
	var headphones := false
class FakeGame extends RefCounted:
	var train
	var audio_space := {}
	var audio_options := FakeOptions.new()
class Listener extends Node3D:
	var mode := 0
	var pivot := Vector3.ZERO
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var clock := Clock.parse_time("08:00")
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	var w: RailWorld = restored.world
	w.dispatcher().predictive.asynchronous = false
	var station: Dictionary = w.stations.filter(func(s): return s.code == "ERS")[0]
	var listener := Listener.new()
	root.add_child(listener)
	listener.global_position = station.origin + Vector3(0, 4, 20); listener.pivot = listener.global_position
	# Every active train within 2.2 km of the station, as the game would give sound to.
	var sounds := {}
	for t: Train in w.active_trains():
		var head: Vector3 = w.graph.position(t.path[0].edge, t.head_s)
		if head.distance_to(station.origin) > 2200.0: continue
		var sound := Sound.new()
		root.add_child(sound)
		sound.setup(t, w, listener, Stock.sound_axles(t.stock_kind.trim_prefix("ported:")))
		sound.set_process(false)
		sounds[t.id] = sound
	# No game object here: stand in for "another train" so the distance rule applies.
	var fake_game := FakeGame.new(); fake_game.train = null
	for sound in sounds.values():
		sound.listener_owner = null
		if "--lod" in OS.get_cmdline_user_args(): sound.game = fake_game
	print("AUDIO trains with sound near Ernakulam at 08:00: ", sounds.size())
	var per := {}
	for sid in sounds: per[sid] = 0
	var frames := 1800 # 30 seconds at 60 Hz
	var total := 0
	for frame in frames:
		w.step(1.0 / 60.0)
		for sid in sounds:
			var began := Time.get_ticks_usec()
			sounds[sid]._process(1.0 / 60.0)
			var spent := Time.get_ticks_usec() - began
			per[sid] += spent; total += spent
		if frame % 300 == 299: await process_frame
	print("AUDIO total %.2f ms per frame for %d trains" % [total / 1000.0 / frames, sounds.size()])
	for sid in sounds:
		var t: Train = w.trains[sid]
		print("   %-5s %-22s axles %3d  speed %5.1f km/h  distance %5.0f m  %.2f ms per frame  events %d" % [sid, t.stock_kind.trim_prefix("ported:"), sounds[sid]._sched.axles.size(), t.speed * 3.6, w.graph.position(t.path[0].edge, t.head_s).distance_to(station.origin), per[sid] / 1000.0 / frames, sounds[sid]._events.size()])
	for sound in sounds.values(): sound.free()
	listener.free()
	await create_timer(.2).timeout
	quit()
