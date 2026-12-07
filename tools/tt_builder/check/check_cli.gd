extends SceneTree
## The timetable builder's checks from the command line (docs/tt-builder-check.md).
##
## <godot> --headless --path . --script res://tools/tt_builder/check/check_cli.gd -- --file=<doc.ttb.json> [--simulate] [--json]
## (TRAIN_GAME_NATIVE_CORE=1). Prints every finding of the document's own checks
## (the core's Document.validate) and of the instant checks; with
## --simulate also runs the services on the sim and prints what they did.
## --json prints one JSON object instead. Exit code 0 with no errors, 1 with
## errors, 2 when the file cannot be read.
const Checker := preload("res://tools/tt_builder/check/checker.gd")
const Clock := preload("res://sim/world_clock.gd")
const Document := preload("res://tools/tt_builder/core/document.gd")
const Quick := preload("res://tools/tt_builder/check/quick.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var path := ""
	var simulate := false
	var as_json := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--file="):path = arg.trim_prefix("--file=")
		elif arg == "--simulate":simulate = true
		elif arg == "--json":as_json = true
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not doc is Dictionary:
		printerr("Cannot read a ttb/1 document from '%s'" % path)
		quit(2)
		return
	var cat := Quick.catalogue()
	var findings: Array = Document.validate(doc, cat)
	var began := Time.get_ticks_usec()
	findings.append_array(Checker.quick(doc, cat))
	var quick_ms := (Time.get_ticks_usec() - began) * .001
	var output := {quick_ms = quick_ms, findings = findings}
	if not as_json:
		print("%s: %d services, %d findings (quick checks %.0f ms)" % [doc.get("name", path), doc.get("services", []).size(), findings.size(), quick_ms])
		for f: Dictionary in findings:
			print("  %-5s %-8s call %-2s %-20s %s%s" % [f.severity.to_upper(), f.service, str(f.call_index) if f.call_index >= 0 else "-", f.kind, f.message, "" if f.get("suggestion", {}).is_empty() else "  -> " + JSON.stringify(f.suggestion)])
	var errors := findings.filter(func(f): return f.severity == "error").size()
	if simulate:
		var last := [-1.0]
		var result := Checker.simulate(doc, null, func(p: Dictionary):
			if not as_json and float(p.get("wall", 0.0)) - last[0] >= 5.0:
				last[0] = float(p.get("wall", 0.0))
				print("  ... %3d%%  %s" % [roundi(float(p.get("fraction", 0.0)) * 100.0), p.get("text", "")])
			return true)
		output.simulation = result
		if not as_json:
			if not result.ok:print("SIMULATION FAILED: %s" % result.error)
			else:
				print("Simulated in %.1f s (%s)%s" % [result.seconds_taken, "native core" if result.get("native", false) else "script core", "" if result.get("finished", false) else ": " + str(result.get("report", ""))])
				for s: Dictionary in result.services:
					print("  %s" % s.id)
					for c: Dictionary in s.calls:
						print("    %-6s booked %-8s %-8s  sim %-8s %-8s  %+5.0f s%s" % [c.station, _t(c.sched_arr), _t(c.sched_dep), _t(c.sim_arr), _t(c.sim_dep), c.late_s, "  " + c.platform if not c.platform.is_empty() else ""])
				for f: Dictionary in result.findings:
					print("  %-5s %-8s call %-2s %-12s %s" % [f.severity.to_upper(), f.service, str(f.call_index) if f.call_index >= 0 else "-", f.kind, f.message])
		errors += result.get("findings", []).filter(func(f): return f.severity == "error").size()
	if as_json:print(JSON.stringify(output, "\t"))
	quit(1 if errors > 0 else 0)

func _t(seconds) -> String:
	return "-" if float(seconds) < 0 else Clock.format_time(float(seconds))
