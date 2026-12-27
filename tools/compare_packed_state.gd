extends SceneTree
## Runs a packed state and its original (docs/small-day.md) forward by the same simulated
## time with the same inputs, and compares the two railways field by field at the end and
## byte for byte every minute. They must differ in nothing but the seat lists and door events of the
## trains that had already finished in the state itself.
##   <godot> --headless --path . --script res://tools/compare_packed_state.gd --
##     --original=res://data/timetables/round_the_clock --packed=res://.local/x --state=starts/K1 [--minutes=30]
## A start is played: its train driven by hand on a fixed script (power, coasting, braking,
## then handed to the automatic driver half way), and another train held at a station by the
## player for five minutes. A time state runs by itself. The game's step and native core,
## forecasts in step. Prints `COMPARE {json}`; exits 1 when anything else differs.
const Times := preload("res://persistence/railway_times.gd")
const Starts := preload("res://persistence/service_starts.gd")
const State := preload("res://persistence/prepared_state.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const HZ := 30

func _initialize() -> void: call_deferred("run")

func option(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	var kind := option("state").get_slice("/", 0); var id := option("state").get_slice("/", 1)
	var minutes := int(option("minutes", "30"))
	# One process for each run (this script again, with --record). Two railways one after the
	# other in a process can differ in the last digits of a kept distance, packed or not.
	if option("record").is_empty():
		var runs := []
		for folder in [option("original"), option("packed")]:
			var path := "user://compare-%d-%d.var" % [OS.get_process_id(), runs.size()]
			var said := []
			var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/compare_packed_state.gd", "--",
				"--packed=" + folder, "--state=" + option("state"), "--minutes=%d" % minutes, "--record=" + path], said, true)
			if code != 0: printerr("\n".join(said)); quit(1); return
			var file := FileAccess.open(path, FileAccess.READ)
			runs.append(file.get_var()); file.close()
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		report(runs[0], runs[1], minutes)
		return
	for folder in [option("packed")]:
		var catalogue: Dictionary = Starts.catalogue(folder + "/starts") if kind == "starts" else Times.catalogue(folder + "/times")
		if not catalogue.ok: printerr(catalogue.reason); quit(1); return
		var rows: Array = catalogue.data["services" if kind == "starts" else "states"].filter(func(r): return r.id == id)
		if rows.size() != 1: printerr("No such state: ", option("state")); quit(1); return
		var loaded: Dictionary = Starts.load_start(rows[0], folder + "/starts") if kind == "starts" else Times.load_state(rows[0], folder + "/times")
		if not loaded.ok: printerr(loaded.reason); quit(1); return
		FileAccess.open(option("record"), FileAccess.WRITE).store_var(play(loaded.world, id if kind == "starts" else "", minutes))
	quit()

func report(a: Dictionary, b: Dictionary, minutes: int) -> void:
	var unlike := []
	for i in minutes:
		if a.every[i] == b.every[i]: continue
		var paths := []
		differ(bytes_to_var(unpack(a.every[i])), bytes_to_var(unpack(b.every[i])), "", paths)
		unlike.append({minute = i + 1, fields = paths.slice(0, 8)})
	var found := []
	differ(a.end, b.end, "", found)
	# Train by train: only a train finished before the run began may differ, and only so.
	var allowed := RegEx.create_from_string("^/trains/(\\d+)/passengers/(events|left|cars/\\d+/(seats|ids))$")
	var trains := {}; var wrong := []
	for path: String in found:
		var m := allowed.search(path)
		if m != null and a.finished.has(a.end.trains[int(m.get_string(1))].id): trains[m.get_string(1)] = true
		else: wrong.append(path)
	print("COMPARE ", JSON.stringify({state = option("state"), minutes = minutes, from = a.from, to = a.to, trains = a.end.trains.size(), finished_at_start = a.finished.size(),
		finished_at_end = a.end.trains.filter(func(t): return t.lifecycle in State.FINISHED).size(), trains_with_dropped_records = trains.size(),
		other_differences = wrong.slice(0, 10), minutes_that_differ = unlike.size(), first_that_differ = unlike.slice(0, 3), player = a.player, player_moved_m = a.moved, same = wrong.is_empty() and unlike.is_empty()}))
	quit(0 if wrong.is_empty() and unlike.is_empty() else 1)

func play(w: RailWorld, player: String, minutes: int) -> Dictionary:
	w.simulation_workers = 0
	w.dispatcher().predictive.asynchronous = false
	w.dispatcher().predictive.offline_workers = 4
	var finished := {}
	for t: Train in w.trains.values():
		if t.lifecycle in State.FINISHED: finished[t.id] = true
	var from := w.clock_text(); var every := []; var held := ""
	if not player.is_empty(): Starts.select(w, player)
	var began: float = w.trains[player].odometer if not player.is_empty() else 0.0
	for i in minutes * 60 * HZ:
		if not player.is_empty():
			var t: Train = w.trains[player]
			var second := float(i) / HZ
			if i == minutes * 30 * HZ: # half way: over to the automatic driver
				t.automatic = true; w.dispatcher().manual_service = ""
			if not t.automatic:
				var gone: bool = t.timetable != null and w.clock_seconds() >= t.timetable.departure and not preload("res://sim/passenger_service.gd").departure_blocked(t)
				t.controller = -1.0 if not gone else (.7 if fmod(second, 240.0) < 90.0 else (0.0 if fmod(second, 240.0) < 200.0 else -.4))
			if i == 120 * HZ:
				for other: Train in w.active_trains():
					if other.id != player and other.timetable != null and other.timetable.at_stop and not other.service_complete:
						held = other.id; w.dispatcher().operator_holds[held] = true; break
			if i == 420 * HZ and not held.is_empty(): w.dispatcher().operator_holds.erase(held)
		w.step(1.0 / HZ)
		if (i + 1) % (60 * HZ) == 0:
			every.append(State.pack(State.reduce(Snapshot.capture(w))))
	return {end = Snapshot.capture(w), every = every, finished = finished, from = from, to = w.clock_text(), player = player + (" (held %s)" % held if not held.is_empty() else ""),
		moved = roundi(w.trains[player].odometer - began) if not player.is_empty() else 0}

static func unpack(packed: PackedByteArray) -> PackedByteArray:
	return packed.slice(16).decompress(packed.decode_s64(8), FileAccess.COMPRESSION_ZSTD)

## The path of every value that differs; lists of different length differ as a whole.
static func differ(a, b, path: String, found: Array) -> void:
	if typeof(a) != typeof(b): found.append(path); return
	if a is Dictionary:
		if a.keys() != b.keys(): found.append(path); return
		for key in a: differ(a[key], b[key], path + "/" + str(key), found)
	elif a is Array:
		if a.size() != b.size(): found.append(path); return
		for i in a.size(): differ(a[i], b[i], path + "/" + str(i), found)
	elif var_to_bytes(a) != var_to_bytes(b): found.append(path)
