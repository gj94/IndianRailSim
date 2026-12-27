extends SceneTree
## One replay of the day seal (docs/day-seal.md). Restores a prepared time state,
## runs a few simulated minutes at the game's own step (1/30 s) with dispatcher
## forecasts computed in step (never by wall time, as tools/compare_state_hash.gd
## --sync --hz=30), and prints a SHA-256 of the whole world state (the save
## capture, hashed as compare_state_hash.gd does) after every simulated minute.
## tools/reseal-day.mjs runs many of these at once and compares them with the day's
## replay proof.
##   <godot> --headless --path . --script res://tools/reseal_replay.gd --
##     --state=T043200 [--minutes=10] [--pack=res://art/timetables/kerala-round-the-clock.json]
##     [--dir=res://data/timetables/round_the_clock/times] [--settled]
## --settled also hashes the world with its finished trains' passenger records reduced
## (persistence/prepared_state.gd): what a day packed by tools/pack-day.mjs must match.
## Needs the native core (TRAIN_GAME_NATIVE_CORE=1), the one the game ships with.
## Prints one line `REPLAY {json}`; exits 1 when the replay cannot run.
const Times := preload("res://persistence/railway_times.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Sources := preload("res://persistence/prepared_sources.gd")
const HZ := 30

func _initialize() -> void:call_deferred("run")

func fail(text: String) -> void:
	printerr("REPLAY-ERROR ", text)
	quit(1)

static func world_sha(w: RailWorld) -> String:
	return state_sha(Snapshot.capture(w))

static func state_sha(state: Dictionary) -> String:
	var ctx := HashingContext.new(); ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(state))
	return ctx.finish().hex_encode()

func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var pack := "res://art/timetables/kerala-round-the-clock.json"
	var id := ""; var minutes := 10; var settled := []
	var settle := "--settled" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--state="):id = arg.trim_prefix("--state=")
		if arg.begins_with("--minutes="):minutes = int(arg.trim_prefix("--minutes="))
		if arg.begins_with("--dir="):directory = arg.trim_prefix("--dir=")
		if arg.begins_with("--pack="):pack = arg.trim_prefix("--pack=")
	if id.is_empty() or minutes < 1:fail("usage: --state=T043200 [--minutes=10]");return
	var began := Time.get_ticks_msec()
	# What the replay ran with: the sealed sources as this engine reads them, so
	# tools/reseal-day.mjs can check its own digest agrees.
	var sealed := Sources.sealed(pack.trim_prefix("res://"))
	var catalogue := Times.catalogue(directory)
	if not catalogue.ok:fail(catalogue.reason);return
	var rows: Array = catalogue.data.states.filter(func(r):return r.id == id)
	if rows.size() != 1:fail("no time state " + id);return
	var row: Dictionary = rows[0]
	var restored := Times.load_state(row, directory)
	if not restored.ok:fail(id + ": " + str(restored.reason));return
	var w: RailWorld = restored.world
	if not RailWorld.native_core:fail("the native core is not requested (set TRAIN_GAME_NATIVE_CORE=1)");return
	w.simulation_workers = 0
	w.dispatcher().predictive.asynchronous = false
	w.dispatcher().predictive.offline_workers = 4
	var loaded := Time.get_ticks_msec()
	var hashes := []
	for minute in minutes:
		for i in 60 * HZ:w.step(1.0 / HZ)
		var state := Snapshot.capture(w)
		hashes.append(state_sha(state))
		if settle:settled.append(state_sha(preload("res://persistence/prepared_state.gd").reduce(state)))
	# The native mirror is built at the first step.
	if w._core == null:fail("the native core did not run (is .local/native_bin/railcore.dll built?)");return
	print("REPLAY ", JSON.stringify({state=id, clock=row.clock, state_sha256=row.sha256, hashes=hashes, sha=hashes[-1], settled=settled,
		hz=HZ, save_version=Snapshot.VERSION, engine=Engine.get_version_info().string,
		native=RailWorld.native_core and w._core != null, native_mismatches=RailWorld.native_mismatches,
		sources_digest=Sources.listing_digest(sealed), native_digest=Sources.listing_digest(Sources.native()),
		load_s=(loaded - began) / 1000.0, run_s=(Time.get_ticks_msec() - loaded) / 1000.0}))
	quit()
