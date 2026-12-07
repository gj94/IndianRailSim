extends SceneTree
## Restore a prepared five-minute state, simulate, and print a SHA-256 of the whole
## world state with step-time statistics. Two code paths give the same hash only if
## they leave the railway bit-identical.
##   <godot> --headless --path . --script res://tools/compare_state_hash.gd --
##     --clock=13:00 --minutes=15 --label=flag-off --sync [--fine | --hz=30] [--workers=N] [--dir=<states>] [--warm]
## --sync computes dispatcher forecasts in step (never by wall time): required for
## a meaningful comparison. --fine uses 1/60 s steps instead of 2 s calls;
## --hz=30 uses the game's own step (main.SIMULATION_HZ, 1/30 s since R78).
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var text := "12:00"; var label := "?"; var minutes := 30; var fine := false; var hz := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clock="):text = arg.trim_prefix("--clock=")
		if arg.begins_with("--label="):label = arg.trim_prefix("--label=")
		if arg.begins_with("--minutes="):minutes = int(arg.trim_prefix("--minutes="))
		if arg == "--fine":fine = true
		if arg.begins_with("--hz="):hz = int(arg.trim_prefix("--hz="))
		if arg.begins_with("--dir="):directory = arg.trim_prefix("--dir=")
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	var w: RailWorld = restored.world
	w.simulation_workers = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--workers="):w.simulation_workers = int(arg.trim_prefix("--workers="))
	# As the audits resume a state: forecasts computed in step, never by wall time.
	if "--sync" in OS.get_cmdline_user_args():
		w.dispatcher().predictive.asynchronous = false
		w.dispatcher().predictive.offline_workers = 4
	# --warm: the game's warm-up before play (game/simulation_warmup.gd) must not change anything.
	if "--warm" in OS.get_cmdline_user_args():print("WARM ", label, " ", preload("res://game/simulation_warmup.gd").warm(w))
	print("LOADED ", label, " ", text)
	var began := Time.get_ticks_msec()
	var samples := PackedFloat64Array()
	var dt := 1.0 / hz if hz > 0 else (1.0 / 60.0 if fine else 2.0)
	for i in int(minutes * 60 / dt):
		var t := Time.get_ticks_usec()
		w.step(dt)
		samples.append((Time.get_ticks_usec() - t) / 1000.0)
	var sorted := Array(samples); sorted.sort()
	var mean := 0.0
	for v in sorted:mean += v
	var over20 := sorted.filter(func(v):return v > 20.0).size()
	var over50 := sorted.filter(func(v):return v > 50.0).size()
	var over8 := sorted.filter(func(v):return v > 8.0).size()
	print("DIST ", label, " ", text, " steps=", sorted.size(), " over8ms=", over8, " p95=", snappedf(sorted[int(sorted.size() * .95)], .01), " p999=", snappedf(sorted[int(sorted.size() * .999)], .1), " median=", snappedf(sorted[sorted.size() / 2], .001))
	var state := var_to_bytes(preload("res://sim/world_snapshot.gd").capture(w))
	var ctx := HashingContext.new(); ctx.start(HashingContext.HASH_SHA256); ctx.update(state)
	# Which path ran: the flag, whether the mirror was really built, and (with
	# --native-core-verify) how many native answers differed from the script.
	print("NATIVE ", label, " ", text, " flag=", RailWorld.native_core, " mirror=", w._core != null, " verify=", RailWorld.verify_native, " mismatches=", RailWorld.native_mismatches)
	print("AB ", label, " ", text, " dt=", snappedf(dt, .001), " wall_s=", (Time.get_ticks_msec() - began) / 1000.0, " mean_ms=", snappedf(mean / sorted.size(), .001), " p99=", snappedf(sorted[int(sorted.size() * .99)], .1), " worst=", snappedf(sorted[-1], .1), " over20ms=", over20, " over50ms=", over50, " events=", w.events.size(), " sha=", ctx.finish().hex_encode().left(16))
	quit()
