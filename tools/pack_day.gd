extends SceneTree
## Packs a share of a prepared day's saved states (docs/small-day.md); tools/pack-day.mjs
## runs several of these at once and does the rest.
##   <godot> --headless --path . --script res://tools/pack_day.gd --
##     --from=res://data/timetables/round_the_clock --to=res://.local/pack-day/x/day [--shard=0/4]
## Each state in the catalogues: its checksum is checked, finished trains' passenger records
## are reduced, everything else is checked to be untouched, and the packed file is written
## and read back. Nothing in --from is written. Prints one line `PACKED {json}`; exits 1 at
## the first state that is not exactly as it should be.
const State := preload("res://persistence/prepared_state.gd")

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var from := ""; var to := ""; var shard := 0; var shards := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="): from = arg.trim_prefix("--from=")
		if arg.begins_with("--to="): to = arg.trim_prefix("--to=")
		if arg.begins_with("--shard="):
			shard = int(arg.trim_prefix("--shard=").get_slice("/", 0)); shards = maxi(1, int(arg.trim_prefix("--shard=").get_slice("/", 1)))
	var work := []
	for kind in ["starts", "times"]:
		var catalogue = JSON.parse_string(FileAccess.get_file_as_string(from + "/" + kind + "/catalogue.json"))
		if not catalogue is Dictionary: printerr("PACK no catalogue in ", from, "/", kind); quit(1); return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to + "/" + kind))
		for row: Dictionary in catalogue["services" if kind == "starts" else "states"]: work.append([kind + "/" + row.file, row.sha256])
	var done := 0; var unpacked := 0; var kept := 0; var reduced := 0
	for i in range(shard, work.size(), shards):
		var file: String = work[i][0]
		if FileAccess.get_sha256(from + "/" + file) != work[i][1]: printerr("PACK ", file, " is not the file its catalogue lists"); quit(1); return
		var before := State.read(from + "/" + file)
		if not before.ok: printerr("PACK ", file, ": ", before.reason); quit(1); return
		var after := State.reduce(before.data)
		var wrong := changed(before.data, after)
		if not wrong.is_empty(): printerr("PACK ", file, " would lose more than it should: ", wrong); quit(1); return
		if State.write(to + "/" + file, after) != OK: printerr("PACK cannot write ", to, "/", file); quit(1); return
		var back := State.read(to + "/" + file)
		var bytes := var_to_bytes(after)
		if not back.ok or var_to_bytes(back.data) != bytes: printerr("PACK ", file, " does not read back"); quit(1); return
		done += 1; unpacked += var_to_bytes(before.data).size(); kept += bytes.size()
		reduced += after.trains.filter(func(t): return t.lifecycle in State.FINISHED).size()
		if done % 25 == 0: print("PACKING shard=%d/%d %d of %d" % [shard, shards, done, ceili(float(work.size() - shard) / shards)])
	print("PACKED ", JSON.stringify({states = done, unpacked_before = unpacked, unpacked_after = kept, finished_trains = reduced}))
	quit()

## What differs between a state and its reduced form other than what may be dropped ("" if
## nothing). Written apart from State.reduce(), which it checks.
static func changed(before: Dictionary, after: Dictionary) -> String:
	if before.keys() != after.keys(): return "the state's fields"
	for key in before:
		if str(key) != "trains" and var_to_bytes(before[key]) != var_to_bytes(after[key]): return str(key)
	if before.trains.size() != after.trains.size(): return "the number of trains"
	for i in before.trains.size():
		var a: Dictionary = before.trains[i]; var b: Dictionary = after.trains[i]
		if var_to_bytes(a) == var_to_bytes(b): continue
		if a.lifecycle != "stored" and a.lifecycle != "exited": return "%s, which is %s" % [a.id, a.lifecycle]
		if a.keys() != b.keys(): return "%s's fields" % a.id
		for key in a:
			if str(key) != "passengers" and var_to_bytes(a[key]) != var_to_bytes(b[key]): return "%s's %s" % [a.id, key]
		if a.passengers.keys() != b.passengers.keys() or a.passengers.cars.size() != b.passengers.cars.size(): return "%s's passenger record" % a.id
		for key in a.passengers:
			if str(key) not in ["cars", "events", "left"] and var_to_bytes(a.passengers[key]) != var_to_bytes(b.passengers[key]): return "%s's passengers' %s" % [a.id, key]
		for c in a.passengers.cars.size():
			for key in a.passengers.cars[c]:
				if str(key) not in ["seats", "ids"] and a.passengers.cars[c][key] != b.passengers.cars[c].get(key): return "%s's coach %d" % [a.id, c]
	return ""
