extends SceneTree
## Sudden direction changes in the laid track, over the whole built railway
## (docs/track-kinks.md; the measure is tools/track_kinks.gd).
##
##   godot --headless --path . --script res://tools/survey_track_kinks.gd -- [options]
##     --least=1.0        list turns over this many degrees (default 1; --degrees= is the same)
##     --radius=180       list only turns with a radius under this many metres (default: all)
##     --top=60           how many to list (default 60; 0 all)
##     --float32          read the map-wide single-precision points: the way the first survey
##                        (main PC, 6 Dec 2026) read them; a segment of millimetres beside a
##                        node then shows a turn that is not in the track
##     --tight=175        also list edges curving sharper than this radius over 20 m
##     --grades=5         also list gradient steps over this many per mille
##     --tsv=<file>       write every turn found as tab-separated values
##     --geometry=<file>  write every edge's plan points (JSON) for plotting
## TRAIN_GAME_TODAYS_RAILWAY=1 surveys the railway without the five further lines.
const Kinks := preload("res://tools/track_kinks.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func _init() -> void:
	var least := 1.0; var top := 60; var float32 := false; var tight := 0.0; var grades := 0.0
	var tsv := ""; var geometry := ""; var under := INF
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--least=") or arg.begins_with("--degrees="): least = float(arg.get_slice("=", 1))
		elif arg.begins_with("--radius="): under = float(arg.get_slice("=", 1))
		elif arg.begins_with("--top="): top = int(arg.trim_prefix("--top="))
		elif arg == "--float32": float32 = true
		elif arg.begins_with("--tight="): tight = float(arg.trim_prefix("--tight="))
		elif arg.begins_with("--grades="): grades = float(arg.trim_prefix("--grades="))
		elif arg.begins_with("--tsv="): tsv = arg.trim_prefix("--tsv=")
		elif arg.begins_with("--geometry="): geometry = arg.trim_prefix("--geometry=")
	var w: RailWorld = Kerala.build(true)
	var found := Kinks.survey(w, minf(least, 1.0), float32)
	var steps := [1.0, 3.0, 5.0, 10.0]
	var counts := Kinks.counts(found, steps)
	print("TRACK KINKS  %d edges, %d nodes  (%s; %s points)" % [w.graph.edges.size(), w.graph.nodes.size(),
		"today's railway" if Kerala.extra_line_paths().is_empty() else "with the further lines", "single-precision map" if float32 else "exact"])
	print("  turns over      1     3     5    10 degrees")
	for kind: String in Kinks.CLASSES:
		print("  %-10s %6d %5d %5d %5d   (limit %.1f)" % [kind, counts[kind][0], counts[kind][1], counts[kind][2], counts[kind][3], Kinks.LIMITS[kind]])
	for key: String in Kerala.ease_report:
		var r: Dictionary = Kerala.ease_report[key]
		if int(r.corners) > 0: print("  eased %-40s %3d corners, moved up to %.2f m, %d left" % [key.get_slice(":[", 0), r.corners, r.moved, r.left])
	var over := Kinks.over_limit(found)
	print("  over their class's limit: %d" % over.size())
	var shown := 0
	for k: Dictionary in found:
		if k.degrees <= least or k.radius >= under: continue
		if top > 0 and shown >= top: break
		shown += 1
		print("  %6.2f deg  r %7.1f m  %-8s %s%s  at (%.0f, %.0f)" % [k.degrees, k.radius, k.group, k.edge,
			(" -> " + k.to + " @" + k.node) if k.kind == "joint" else " [%d]" % k.index, k.x, k.z])
	if tight > 0.0:
		var curves := Kinks.tight_curves(w, tight)
		print("  edges curving under %.0f m radius over 20 m: %d" % [tight, curves.size()])
		for c: Dictionary in curves.slice(0, top if top > 0 else curves.size()):
			print("  r %6.1f m  %-8s %s at %.0f m  (%.0f, %.0f)" % [c.radius, c.group, c.edge, c.s, c.x, c.z])
	if grades > 0.0:
		var jumps := Kinks.grade_steps(w, grades)
		print("  gradient steps over %.1f per mille: %d" % [grades, jumps.size()])
		for g: Dictionary in jumps.slice(0, top if top > 0 else jumps.size()):
			print("  %6.1f per mille  %-8s %s%s  (%.0f, %.0f)" % [g.permille, g.group, g.edge, (" -> " + g.to) if not g.to.is_empty() else "", g.x, g.z])
	if not tsv.is_empty():
		var f := FileAccess.open(tsv, FileAccess.WRITE)
		f.store_line("degrees\tradius\tclass\tkind\tedge\tto\tnode\tindex\tx\tz")
		for k: Dictionary in found:
			f.store_line("%.3f\t%.1f\t%s\t%s\t%s\t%s\t%s\t%d\t%.2f\t%.2f" % [k.degrees, k.radius, k.group, k.kind, k.edge, k.to, k.node, k.index, k.x, k.z])
		f.close()
	if not geometry.is_empty():
		var edges := {}
		for id: String in w.graph.edges:
			var e: Dictionary = w.graph.edges[id]
			edges[id] = {a = e.a, b = e.b, group = Kinks.edge_class(id, e), pts = Kinks.points(e).map(func(p): return [p[0], p[2], p[1]])}
		var f := FileAccess.open(geometry, FileAccess.WRITE)
		f.store_string(JSON.stringify({edges = edges}))
		f.close()
	quit()
