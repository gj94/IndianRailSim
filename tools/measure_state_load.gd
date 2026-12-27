extends SceneTree
## How long a prepared state takes to load and how much memory it needs at its peak
## (docs/small-day.md). One file a process, so that the peak is that file's own.
##   <godot> --headless --path . --script res://tools/measure_state_load.gd -- --file=res://data/timetables/round_the_clock/times/T072000.bin [--repeat=5]
## read_ms: checksum, unpacking and decoding, the part a file's form changes (the least of
## the repeats). restore_ms: building the railway from it (once). Memory above the engine's
## own before the first read: at the read's peak, and at the peak of read and restore.
func _initialize() -> void: call_deferred("run")

func run() -> void:
	const State := preload("res://persistence/prepared_state.gd")
	const Snapshot := preload("res://sim/world_snapshot.gd")
	var path := ""; var repeat := 5
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--file="): path = arg.trim_prefix("--file=")
		if arg.begins_with("--repeat="): repeat = int(arg.trim_prefix("--repeat="))
	var before := OS.get_static_memory_usage()
	var times := []
	var saved := {}
	for i in repeat:
		saved = {}
		var began := Time.get_ticks_usec()
		FileAccess.get_sha256(path)
		saved = State.read(path)
		times.append((Time.get_ticks_usec() - began) * .001)
		if not saved.ok: printerr(saved.reason); quit(1); return
	var held := OS.get_static_memory_usage()
	var read_peak := OS.get_static_memory_peak_usage()
	var began := Time.get_ticks_usec()
	var result := Snapshot.restore(saved.data)
	var restore := (Time.get_ticks_usec() - began) * .001
	if not result.ok: printerr(result.reason); quit(1); return
	saved = {}
	const MB := 1048576.0
	print("LOAD ", JSON.stringify({file = path, bytes = FileAccess.get_file_as_bytes(path).size(), read_ms = snappedf(times.min(), .1), restore_ms = roundi(restore),
		state_mb = snappedf((held - before) / MB, .1), read_peak_mb = snappedf((read_peak - before) / MB, .1), total_peak_mb = snappedf((OS.get_static_memory_peak_usage() - before) / MB, .1)}))
	quit()
