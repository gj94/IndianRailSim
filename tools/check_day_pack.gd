extends SceneTree
## The timetable checks' instant checks (tools/tt_builder/check/quick.gd,
## docs/tt-builder-check.md) on a service pack: each service's stops as calls (the
## portal calls at the map's edges left out, platforms left to the dispatcher), as
## compare_shipped_day.gd reads the shipped day. Prints the findings by kind, and
## those of the kinds asked for.
## <godot> --headless --path . --script res://tools/check_day_pack.gd -- [--pack=res://art/timetables/kerala-round-the-clock.json] [--list=run_too_fast,single_line_meet,headway] [--out=<json>] [--booked]
## --booked checks each train on the roads the pack books it on (else the shortest way through).
## (TRAIN_GAME_NATIVE_CORE=1). Read-only but for --out.
const Network := preload("res://tools/tt_builder/check/network.gd")
const Quick := preload("res://tools/tt_builder/check/quick.gd")
const Shipped := preload("res://tools/tt_builder/check/compare_shipped_day.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var path := "res://art/timetables/kerala-round-the-clock.json"
	var listed := []
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="):path = arg.trim_prefix("--pack=")
		if arg.begins_with("--list="):listed = Array(arg.trim_prefix("--list=").split(","))
		if arg.begins_with("--out="):out_path = arg.trim_prefix("--out=")
	var pack = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not pack is Dictionary:
		printerr("Cannot read a service pack from '%s'" % path)
		quit(2)
		return
	var m := Network.model(true)
	var doc := Shipped.as_document(pack, m)
	if "--booked" in OS.get_cmdline_user_args():_book_roads(doc, pack, m)
	var began := Time.get_ticks_msec()
	var findings := Quick.run(doc)
	var kinds := {}
	for f: Dictionary in findings:kinds["%s %s" % [f.severity, f.kind]] = int(kinds.get("%s %s" % [f.severity, f.kind], 0)) + 1
	var names := kinds.keys()
	names.sort()
	print("QUICK %s: %d services in %.1f s" % [path, doc.services.size(), (Time.get_ticks_msec() - began) * .001])
	for k: String in names:print("  %-28s %d" % [k, kinds[k]])
	for f: Dictionary in findings:
		if f.kind in listed:print("  %-5s %-6s call %-3s %-18s %s" % [f.severity.to_upper(), f.service, str(f.call_index), f.kind, f.message])
	if not out_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path.get_base_dir()))
		FileAccess.open(out_path, FileAccess.WRITE).store_string(JSON.stringify({pack = path, kinds = kinds, findings = findings}, "\t"))
	quit(0)

## The calls of the document are the pack's stops but for the portals; each gets its booked road.
func _book_roads(doc: Dictionary, pack: Dictionary, m: Dictionary) -> void:
	var by_id := {}
	for s: Dictionary in pack.services:by_id[str(s.id)] = s
	for s: Dictionary in doc.services:
		var k := 0
		for stop: Dictionary in by_id[s.id].stops:
			if stop.has("boundary") or not m.stations.has(str(stop.block).get_slice("_P", 0)):continue
			s.calls[k].platform = str(stop.block)
			k += 1
