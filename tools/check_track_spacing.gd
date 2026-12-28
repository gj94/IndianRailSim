extends SceneTree
## Could two trains on neighbouring tracks touch, anywhere on the railway? (tools/track_spacing.gd)
##   <godot> --headless --path . --script res://tools/check_track_spacing.gd -- [--below=0.3] [--list=60]
## Exit code 1 when two bodies could. `--below`: metres to spare under which a place is listed.
const Spacing := preload("res://tools/track_spacing.gd")

func _initialize() -> void:
	var below := .3; var most := 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--below="): below = float(a.get_slice("=", 1))
		if a.begins_with("--list="): most = int(a.get_slice("=", 1))
	var Kerala = load("res://sim/layouts/kerala_coast.gd")
	var w = Kerala.build(true)
	var began := Time.get_ticks_msec()
	var found: Dictionary = Spacing.measure(w.graph, below)
	var touching := 0; var free := []; var yards := 0
	for p: Dictionary in found.pairs:
		if p.apart >= p.need: continue
		touching += 1
		if "DEPOT" in p.a or "DEPOT" in p.b: yards += 1
		elif p.free: free.append("%s/%s %.1f" % [p.a, p.b, p.apart])
	for p: Dictionary in found.pairs.slice(0, most):
		var passing := Spacing.passing(w.graph, p.a, p.s, p.b, p.t, found.half)
		print("%s %-26s %7.0f m  %-26s %7.0f m  centres %.2f m, bodies %+.2f m, two coaches passing %s  xz:%.0f,%.0f" % ["TOUCH" if p.apart < p.need else "TIGHT", p.a, p.s, p.b, p.t, p.apart, p.apart - p.need, "%+.2f m" % passing if is_finite(passing) else "-", p.at.x, p.at.y])
	print("SPACING %d places on %d tracks in %d s; widest body %.2f m" % [found.samples, w.graph.edges.size(), (Time.get_ticks_msec() - began) / 1000, found.half * 2.0])
	print("SPACING %d pairs of tracks where two trains could touch, %d more with under %.2f m between them" % [touching, found.pairs.size() - touching, below])
	print("SPACING of these %d touch a depot road; %d others where one train holds no points at all (tracks, metres between the centres):" % [yards, free.size()])
	print("SPACING   ", ", ".join(free))
	# Two station roads that foul each other along a train's length: the net would close one for good.
	var closed: Array = preload("res://sim/track_fouling.gd").roads_too_close(preload("res://sim/track_fouling.gd").measure(w.graph))
	for r: Dictionary in closed: print("ERROR %s %.0f-%.0f m and %s %.0f-%.0f m are %.2f m apart: only one of the two roads could be used" % [r.a, r.a0, r.a1, r.b, r.b0, r.b1, r.apart])
	print("SPACING %d pairs of station roads too close to be used together" % closed.size())
	quit(0 if touching == 0 and closed.is_empty() else 1)
