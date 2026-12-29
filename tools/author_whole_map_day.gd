extends SceneTree
## Plans the whole-map day (docs/whole-map/planner.md) and writes it as a service pack.
## The planning is tools/timetables/whole_map/plan.mjs, run by Node on the railway as
## tools/export_plan_model.gd writes it; this tool runs the two, has the game itself accept
## the pack (sim/service_pack.gd build()) and writes it, never over another pack.
##   <godot> --headless --path . --script res://tools/author_whole_map_day.gd
##        [-- --check] [--edition=2] [--rounds=3] [--keep] [--redo=<key,key>] [--out=res://art/timetables/kerala-whole-map.json] [--work=<folder>] [--fresh] [--accept=<pack>]
## --check: plans again and says REPRODUCED when the day is the committed one, to the byte.
## --edition=2: the same day and afterwards the changes listed in tools/timetables/whole_map/edition2.json, all other
## trains untouched; written as art/timetables/kerala-whole-map-2.json. With --keep nothing else is planned anew (seconds).
## --edition=4 (and any without such a list): a day planned afresh from the catalogue as it stands, under its own name. The first
## three were planned by the planner and catalogue of their time (4863a065) and are reproduced there.
## --edition=5: edition 4 with the changes of tools/timetables/whole_map/edition5.json; --edition=6: that, and more trains. With --keep from the
## plan of edition 4 in the work folder (some minutes), without it edition 4 is planned again first.
## --keep: the trains whose catalogue rows have not changed stay as last planned (a few minutes
## less). The railway is exported again whenever the map has changed; --fresh: in any case. --accept: only has the game accept that pack.
## TRAIN_GAME_NATIVE_CORE=1.
const Pack := preload("res://sim/service_pack.gd")
const HERE := "res://tools/timetables/whole_map/"

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var out := "res://art/timetables/kerala-whole-map.json"
	var work := "res://.local/work/whole_map"
	var check := false; var keep := false; var fresh := false; var edition := ""
	var more := PackedStringArray(["--rounds=4", "--tries=40"])
	for arg in OS.get_cmdline_user_args():
		if arg == "--check":check = true
		elif arg == "--keep":keep = true
		elif arg == "--fresh":fresh = true
		elif arg.begins_with("--edition="):edition = arg.trim_prefix("--edition=")
		elif arg.begins_with("--out="):out = arg.trim_prefix("--out=")
		elif arg.begins_with("--work="):work = arg.trim_prefix("--work=")
		elif arg.begins_with("--accept="):quit(0 if accept(arg.trim_prefix("--accept=")) else 1); return
		elif arg.begins_with("--rounds="):more[0] = arg
		elif arg.begins_with("--tries="):more[1] = arg
		elif arg.begins_with("--redo="):more.append(arg)
	if edition != "":
		if not edition.is_valid_int():printerr("--edition=<number>"); quit(1); return
		if out.get_file() == "kerala-whole-map.json":out = out.get_basename() + "-%s.json" % edition
	if out.get_file() != ("kerala-whole-map.json" if edition == "" else "kerala-whole-map-%s.json" % edition) and out.begins_with("res://art/"):
		printerr("This tool writes only its own day"); quit(1); return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(work))
	var at := func(p: String) -> String:return ProjectSettings.globalize_path(p)
	var model := work.path_join("model.json")
	var same := same_railway(work.path_join("model.signature"))
	if fresh or not same or not FileAccess.file_exists(model):
		if call_out(OS.get_executable_path(), ["--headless", "--path", at.call("res://"), "--script", "res://tools/export_plan_model.gd", "--", "--out=" + at.call(model)]) != 0:quit(1); return
		FileAccess.open(work.path_join("model.signature"), FileAccess.WRITE).store_string(signature)
	var made := work.path_join("day.json")
	# A check keeps its own plan and passing times: those beside a written pack stay the pack's.
	var name := edition + ("-check" if check else "")
	var args := [at.call(HERE + "plan.mjs"), "--model=" + at.call(model), "--catalogue=" + at.call(HERE + "catalogue.json"), "--out=" + at.call(made), "--report=" + at.call(work.path_join("report.json")), "--plan=" + at.call(work.path_join("plan%s.json" % name)), "--passing=" + at.call(work.path_join("passing%s.json" % name))]
	args.append_array(more)
	# An edition with no list of changes of its own is a day planned afresh.
	var amended := edition != "" and FileAccess.file_exists(HERE + "edition%s.json" % edition)
	# The edition its list starts from; planned with the same settings and catalogue, so it is made again on the way.
	var base := str(JSON.parse_string(FileAccess.get_file_as_string(HERE + "edition%s.json" % edition)).get("base", "")) if amended else ""
	if edition != "":print("edition %s: %s" % [edition, ("edition %s with changes" % base if base != "" else "the first day with changes") if amended else "planned afresh"])
	# The changes always start from the plan as written, kept or made again now: straight after the planning they came out a little different.
	if base != "" and not (keep and FileAccess.file_exists(work.path_join("plan%s.json" % base))):
		var again := work.path_join("plan%s-again.json" % base)
		var first := args.filter(func(a: String) -> bool:return not a.begins_with("--plan=") and not a.begins_with("--passing=") and not a.begins_with("--out=") and not a.begins_with("--report="))
		first.append_array(["--plan=" + at.call(again), "--out=" + at.call(work.path_join("base.json"))])
		if call_out("node", first) != 0:quit(1); return
		args.append("--from=" + at.call(again)); keep = false
	if amended:args.append("--amend=" + at.call(HERE + "edition%s.json" % edition))
	if keep and not amended and edition != "":args.append("--keep=" + at.call(work.path_join("plan%s.json" % edition)))
	elif keep and FileAccess.file_exists(work.path_join("plan%s.json" % base)):args.append(("--keep=" if edition == "" else "--from=") + at.call(work.path_join("plan%s.json" % base)))
	if check:args.append("--check=" + at.call(out))
	var code := call_out("node", args)
	if check or code != 0:quit(code); return
	if not accept(made):quit(1); return
	DirAccess.copy_absolute(at.call(made), at.call(out))
	print("WRITTEN %s" % out)
	quit(0)

## Whether the exported railway is the one the game builds now: its layout signature (every road,
## link and signal) and the files the export reads besides it.
var signature := ""
func same_railway(path: String) -> bool:
	signature = Pack.signature(Pack.blank("kerala_coast", true))
	for file in ["res://tools/export_plan_model.gd", "res://sim/train.gd", "res://sim/stock/ported_stock.gd", "res://sim/automatic_control.gd", "res://sim/berth_clearance.gd", "res://tools/tt_builder/check/network.gd", "res://tools/tt_builder/check/running.gd", "res://sim/track_fouling.gd"]:signature += " " + FileAccess.get_md5(file)
	# A track can be laid a little aside with the same lengths: the stored lists of fouling tracks are named after its geometry.
	signature += " " + " ".join(DirAccess.get_files_at("res://data/routes/kerala_coast/fouling"))
	return FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == signature

func call_out(program: String, args: Array) -> int:
	var said := []
	var code := OS.execute(program, args, said, true)
	print("\n".join(said))
	return code

func accept(path: String) -> bool:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var built: Dictionary = Pack.build(data, "kerala_coast")
	print("ACCEPTED by the game: %d services" % data.services.size() if built.ok else "REFUSED: " + str(built.reason))
	return built.ok
