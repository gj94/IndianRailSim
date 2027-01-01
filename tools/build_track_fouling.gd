extends SceneTree
## Writes the lists of tracks that foul each other (sim/track_fouling.gd) beside the map: one for the
## railway as it is, one for it without the mapped loops, and one with the line into Chennai
## (its switch is off until it has been seen), that one with the second list for wide trains
## (`<key>-wide.json`: suburban EMUs come only with that line). Again after every change of the tracks:
##   <godot> --headless --path . --script res://tools/build_track_fouling.gd [-- --out=<file>]
## Lists of railways that are no more are taken away. Without a list the game works it out when it builds
## the map. `--out`: only the railway as it is, to that file, nothing else touched.
const Fouling := preload("res://sim/track_fouling.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
func _initialize() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if not out.is_empty(): _write(out)
	else:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Fouling.DIR))
		var kept := []
		for loops in [true, false]:
			Kerala.mapped_loops = loops
			kept.append(_write(""))
		Kerala.mapped_loops = true; Kerala.chennai_line = true
		kept.append(_write(""))
		kept.append(_write_wide())
		Kerala.chennai_line = false
		if "" in kept: push_error("not every list was made: nothing is cleared away"); quit(1); return
		for name in DirAccess.get_files_at(Fouling.DIR):
			if name.ends_with(".json") and name.trim_suffix(".json") not in kept: DirAccess.remove_absolute(Fouling.DIR + name)
	quit()

func _write_wide() -> String:
	var g = Kerala.build(true).graph; var name := Fouling.key(g) + "-wide"; var rows := Fouling.measure_wide(g)
	_store(Fouling.DIR + name + ".json", "\"key\":\"%s\",\"body\":%s" % [name, JSON.stringify(Fouling.WIDE_BODY)], rows)
	print("FOULING %d rows for wide trains, %s" % [rows.size(), name])
	return name

func _store(out: String, head: String, rows: Array) -> void:
	var lines := rows.map(func(r): return JSON.stringify([r.a, r.a0, r.a1, r.b, r.b0, r.b1, r.apart]))
	FileAccess.open(out, FileAccess.WRITE).store_string("{%s,\"rows\":[\n%s\n]}\n" % [head, ",\n".join(lines)])

func _write(out: String) -> String:
	var g = Kerala.build(true).graph
	var t0 := Time.get_ticks_msec(); var name := Fouling.key(g)
	var t1 := Time.get_ticks_msec(); var rows := Fouling.measure(g)
	var t2 := Time.get_ticks_msec()
	if out.is_empty(): out = Fouling.DIR + name + ".json"
	_store(out, "\"key\":\"%s\"" % name, rows)
	print("FOULING %d rows, key %s in %d ms, list in %d ms -> %s" % [rows.size(), name, t1 - t0, t2 - t1, out])
	return name
