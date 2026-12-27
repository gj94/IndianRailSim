extends SceneTree
## The shipped day with the equipment of a train driven by hand in the railway
## (game/cab_protection.gd), but nobody driving: every minute's world hash must be the one in the
## day's replay proof (tools/reseal_replay.gd, whose replays do not have the equipment).
##   <godot> --headless --path . --script res://tools/check_cab_unchanged.gd -- --state=T041400 [--minutes=10]
## The states are those of data/timetables/round_the_clock/replay-proof.json, seconds of the day.
## One state to a process, as the reseal does it: a second railway loaded into the same process
## does not always replay to the same hashes, with this equipment or without it.
const Times := preload("res://persistence/railway_times.gd")
const Replay := preload("res://tools/reseal_replay.gd")
const PROOF := "res://data/timetables/round_the_clock/replay-proof.json"

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var id := ""; var minutes := 10
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--state="): id = arg.trim_prefix("--state=")
		if arg.begins_with("--minutes="): minutes = int(arg.trim_prefix("--minutes="))
	var proof: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROOF))
	var kept: Array = proof.replays.filter(func(r): return r.state == id)
	var rows: Array = Times.catalogue().data.states.filter(func(r): return r.id == id)
	if kept.is_empty() or rows.is_empty(): printerr("No replay of ", id); quit(1); return
	var w: RailWorld = Times.load_state(rows[0]).world
	w.simulation_workers = 0
	w.dispatcher().predictive.asynchronous = false
	w.dispatcher().predictive.offline_workers = 4
	w.cab = preload("res://game/cab_protection.gd").new()
	var wanted: Array = kept[0].hashes
	minutes = mini(minutes, wanted.size())
	var same := 0
	for minute in minutes:
		for i in 60 * Replay.HZ: w.step(1.0 / Replay.HZ)
		if Replay.world_sha(w) != wanted[minute]: break
		same += 1
	print("CAB %s: %d of %d minutes as in the proof (%d trains, native %s)" % [id, same, minutes, w.active_trains().size(), w._core != null])
	quit(0 if same == minutes else 1)
