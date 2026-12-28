extends SceneTree
## Where the net over tracks too close together (sim/fouling.gd) can only help itself by keeping a
## track shut, so that the map has to give way: <godot> --headless --path . --script res://tools/check_fouling.gd
##   STAND a train standing at that platform is, or can come up to its signal, where the other track is
##         too close: while one is there, nothing passes on the other. WAIT: the same before a signal
##         elsewhere. A signal placed before the place mends it, or tracks further apart.
##   CLEARED an automatic signal with such a place in its block: cleared by a route from now on
##         (Fouling.to_be_cleared). AUTO: one that still sets its own route there; there should be none.
##   ROADS two roads of one station that cannot both hold a train
## [--rows=<script with of(graph)>] Exit code 1 when there is any.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Berth := preload("res://sim/berth_clearance.gd")

func _initialize() -> void:
	var source := "res://sim/track_fouling.gd"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rows="): source = a.trim_prefix("--rows=")
	Kerala.todays_railway(false)
	var w = Kerala.build(true)
	var before: Array = w.automatic_signals.duplicate()
	if w.foul_rows.is_empty(): w.set_fouls(load(source).of(w.graph))
	var found: Dictionary = w.Fouling.check(w)
	for p in found.stand: _say("STAND", w, p)
	for p in found.wait: _say("WAIT", w, p)
	for p in found.automatic: _say("AUTO", w, p)
	for sid in before:
		if not w.is_automatic(sid): print("CLEARED %s on %s, single line %s" % [sid, w.signals[sid].edge, w.single_line_sections.get(w.signals[sid].edge, "no")])
	var roads: Array = w.Fouling.station_roads(w, w._fouls.on)
	for r in roads: print("ROADS %s %s and %s" % r)
	print("FOULING %d places; %d under a train at a platform, %d under one that waits, %d on lines with automatic signals, %d pairs of station roads" % [w.foul_rows.size(), found.stand.size(), found.wait.size(), found.automatic.size(), roads.size()])
	quit(0 if found.stand.is_empty() and found.wait.is_empty() and found.automatic.is_empty() else 1)

func _say(kind: String, w, p: Array) -> void:
	print("%s %-24s %5.0f to %5.0f m of %5.0f, beside %-24s %5.0f to %5.0f, signal %s at %.0f" % [kind, p[0], p[1], p[2], w.graph.edges[p[0]].length, p[3], p[4], p[5], p[6], w.signals[p[6]].s])
