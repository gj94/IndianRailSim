extends SceneTree
## Does a railway loaded from a recorded state run on as the recorded one did? Loads each five-minute
## state of a prepared day, runs to the next in the recording's own steps and compares the two states
## byte for byte. verify_checkpoints.gd proves that all that is saved comes back; this, that all that
## matters is saved. Distances that differ in their last figure alone (sim/route_distances.gd) are counted
## apart and are no fault.
##
##   <godot> --headless --path . --script res://tools/check_resume.gd -- --dir=<run>/times [--shard=0/12] [--from=21600] [--to=43200]
const Snapshot := preload("res://sim/world_snapshot.gd")
const State := preload("res://persistence/prepared_state.gd")
const STEP := 2.0 # tools/prepare_timetable_variant.gd
const EVERY := 300
const ROUNDING := 1e-6
var found := []
var rounded := 0

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var dir := ""; var shard := 0; var shards := 1; var from := 0; var to := 200000
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="): dir = arg.trim_prefix("--dir=")
		elif arg.begins_with("--shard="):
			var part := arg.trim_prefix("--shard=").split("/")
			shard = int(part[0]); shards = maxi(1, int(part[1]))
		elif arg.begins_with("--from="): from = int(arg.trim_prefix("--from="))
		elif arg.begins_with("--to="): to = int(arg.trim_prefix("--to="))
	var looked := 0; var other := 0; var last_figure := 0
	for clock in range(from, to, EVERY):
		if (clock / EVERY) % shards != shard: continue
		var file := "%s/T%06d.bin" % [dir, clock]; var next := "%s/T%06d.bin" % [dir, clock + EVERY]
		if not FileAccess.file_exists(file) or not FileAccess.file_exists(next): continue
		var loaded: Dictionary = Snapshot.restore(State.read(file).data)
		if not loaded.ok: printerr("RESUME %s does not load: %s" % [file, loaded.reason]); quit(1); return
		var w: RailWorld = loaded.world
		w.dispatcher().predictive.asynchronous = false # (not execution(): it begins the round of forecasts anew)
		w.dispatcher().predictive.offline_workers = 4
		# The day's last step is cut to end on the five minutes.
		var last := not FileAccess.file_exists("%s/T%06d.bin" % [dir, clock + 2 * EVERY])
		while w.clock_seconds() < clock + EVERY - .001: w.step(minf(STEP, clock + EVERY - w.clock_seconds()) if last else STEP)
		var recorded: Dictionary = State.read(next).data
		var run_on: Dictionary = Snapshot.capture(w)
		looked += 1
		if var_to_bytes(recorded) == var_to_bytes(run_on): continue
		found = []; rounded = 0
		_compare(recorded, run_on, "")
		if found.is_empty() and rounded > 0: last_figure += 1; continue
		other += 1
		print("RESUME from T%06d: %d values differ" % [clock, found.size()])
		for row in found.slice(0, 8): print("    %s recorded %s, resumed %s" % row)
	print("RESUMED %d states, %d differ, %d more in a last figure only" % [looked, other, last_figure])
	quit(0 if looked > 0 and other == 0 else 1)

func _compare(a, b, path: String) -> void:
	if found.size() >= 1000: return
	if typeof(a) != typeof(b): found.append([path, str(a).left(80), str(b).left(80)])
	elif a is Dictionary:
		for key in a:
			if not b.has(key): found.append(["%s/%s" % [path, key], str(a[key]).left(80), "nothing"])
			elif var_to_bytes(a[key]) != var_to_bytes(b[key]): _compare(a[key], b[key], "%s/%s" % [path, key])
		for key in b:
			if not a.has(key): found.append(["%s/%s" % [path, key], "nothing", str(b[key]).left(80)])
	elif a is Array and a.size() == b.size():
		for i in a.size():
			if var_to_bytes([a[i]]) != var_to_bytes([b[i]]): _compare(a[i], b[i], "%s[%s]" % [path, a[i].id if a[i] is Dictionary and a[i].has("id") else str(i)])
	elif a is float and absf(a - b) < ROUNDING: rounded += 1
	else: found.append([path, str(a).left(80), str(b).left(80)])
