extends SceneTree
## Proves that the saved states of a prepared day restore to themselves: each
## five-minute state and each departure state is loaded the way the game loads
## it, into a freshly built railway, captured again and compared byte for byte
## with what the file holds. This is the check prepare_timetable_variant.gd
## makes in line unless it runs with --defer-verify.
##
##   <godot> --headless --path . --script res://tools/verify_checkpoints.gd -- \
##     --dir=res://.local/overtakes/run [--shard=0/12]
##
## tools/verify-checkpoints.mjs runs the shards in parallel.
const Snapshot := preload("res://sim/world_snapshot.gd")
const Times := preload("res://persistence/railway_times.gd")
const Starts := preload("res://persistence/service_starts.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var dir := ""
	var shard := 0; var shards := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):dir = arg.trim_prefix("--dir=")
		elif arg.begins_with("--shard="):
			shard = int(arg.trim_prefix("--shard=").get_slice("/", 0)); shards = maxi(1, int(arg.trim_prefix("--shard=").get_slice("/", 1)))
	var times = JSON.parse_string(FileAccess.get_file_as_string(dir + "/times/catalogue.json"))
	var starts = JSON.parse_string(FileAccess.get_file_as_string(dir + "/starts/catalogue.json"))
	if not times is Dictionary or not starts is Dictionary or not times.get("complete", false) or not starts.get("complete", false):
		printerr("VERIFY the run in ", dir, " is not complete"); quit(1); return
	var work := []
	for row: Dictionary in times.states:work.append(["times", row])
	for row: Dictionary in starts.services:work.append(["starts", row])
	var checked := 0
	for i in work.size():
		if i % shards != shard:continue
		var kind: String = work[i][0]
		var row: Dictionary = work[i][1]
		var folder := dir + "/" + kind
		var restored: Dictionary = Times.load_state(row, folder) if kind == "times" else Starts.load_start(row, folder)
		if not restored.ok:
			printerr("VERIFY ", kind, "/", row.get("file", "?"), " does not restore: ", restored.get("reason", "")); quit(1); return
		var file := FileAccess.open_compressed(folder + "/" + row.file, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var data = file.get_var(false); file.close()
		if var_to_bytes(Snapshot.capture(restored.world)) != var_to_bytes(data):
			printerr("VERIFY ", kind, "/", row.file, " restores to a different state"); quit(1); return
		checked += 1
	print("VERIFIED shard=%d/%d states=%d of %d" % [shard, shards, checked, work.size()])
	quit(0)
