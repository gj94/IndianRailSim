extends SceneTree
## The timetable builder's core from the command line (docs/tt-builder.md, "Command line").
## <godot> --headless --path . --script res://tools/tt_builder/core/cli.gd -- <options>
##   --stations                 every station: code, name, kind, lines, platforms
##   --find=<text>              station codes for a search
##   --path=A,B[,VIA...]        the way from A to B (a via written VIA! turns round there)
##   --stocks                   the stock
##   --validate=<file>          structural findings for a .ttb.json file (exit 1 on errors)
##   --export=<file> [--out=<pack.json>]
##                              the game's service pack for a document (export_game.gd)
##   --prepare=<file> [--out=<folder>] [--snapshots]
##                              export, then rehearse the day with the game's own
##                              preparation (tools/prepare_timetable_variant.gd)
##   --install=<folder>         install a prepared folder as a user timetable
##   --cache=<dir>  --rebuild  --timing
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")
const Document := preload("res://tools/tt_builder/core/document.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var options := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			var parts := arg.trim_prefix("--").split("=", true, 1)
			options[parts[0]] = parts[1] if parts.size() > 1 else "true"
	if options.is_empty():
		print(get_script().source_code.get_slice("const Catalogue", 0).strip_edges())
		quit(0); return
	var cat = Catalogue.load(str(options.get("cache", "")), options.has("rebuild"))
	if options.has("timing") or options.has("rebuild"):
		print("CATALOGUE built=%s key_ms=%.1f read_ms=%.1f build_ms=%.1f total_ms=%.1f path=%s" % [cat.info.built, cat.info.key_ms, cat.info.read_ms, cat.info.get("build_ms", 0.0), cat.info.total_ms, cat.info.path])
	if not cat.ok:
		printerr("Catalogue: " + cat.error); quit(2); return
	var code := 0
	if options.has("stations"):
		for st: Dictionary in cat.stations():
			print("%-5s %-34s %-7s %-26s %s" % [st.code, st.name, st.kind, ",".join(st.lines), "  ".join(st.platforms.map(func(p): return "%s=%s(%dm)" % [p.id.get_slice("_P", 1), p.label, int(p.length_m)]))])
	if options.has("find"):
		for c: String in cat.find(str(options.find)):print("%-5s %s" % [c, cat.station(c).name])
	if options.has("path"):
		var parts: Array = Array(str(options.path).split(","))
		if parts.size() < 2:
			printerr("--path=A,B[,VIA...]"); quit(2); return
		var p: Dictionary = cat.path(parts[0], parts[1], parts.slice(2))
		if not p.ok:
			printerr(p.error); code = 1
		else:
			print("%s to %s: %.1f km, %.0f min at line speed%s" % [parts[0], parts[1], p.length_m / 1000.0, p.run_s / 60.0, (", turns round at " + ", ".join(p.reverses)) if not p.reverses.is_empty() else ""])
			print(" ".join(p.stations))
	if options.has("stocks"):
		for s: Dictionary in cat.stocks():
			print("%-10s %-12s %-10s %s  %s" % [s.id, s.kind, s["class"], s.label, ", ".join(s.rakes.map(func(r): return "%s %dm %d km/h" % [r.id, int(r.length_m), int(r.max_kmh)]))])
	if options.has("validate"):
		var loaded := Document.load_file(str(options.validate))
		if not loaded.ok:
			printerr(loaded.error); quit(1); return
		var findings := Document.validate(loaded.doc, cat)
		for f: Dictionary in findings:print("%-5s %-16s %s" % [f.severity.to_upper(), f.kind, f.message])
		var errors := Document.errors(findings).size()
		print("%d services, %d errors, %d findings" % [loaded.doc.services.size(), errors, findings.size()])
		if errors > 0:code = 1
	if options.has("export") or options.has("prepare") or options.has("install"):
		var Export = load("res://tools/tt_builder/core/export_game.gd")
		code = maxi(code, Export.cli(options, cat))
	quit(code)
