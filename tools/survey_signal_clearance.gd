extends SceneTree
## Signals whose post stands on, or too near, a track other than their own.
##   <godot> --headless --path . --script res://tools/survey_signal_clearance.gd [-- --near=1.9]
## A post is drawn SIGNAL_SIDE metres to the left of its own track (game/world_view.gd
## `_build_signal`, placed by game/signal_post_place.gd since 6 Dec 2026; sited by Indian
## Railways practice since 7 Dec, docs/signal-siting.md: tools/survey_signal_posts.gd). Where another
## track runs closer than that on the left (a narrow six-foot, converging roads at points),
## the plain rule put the post in that track. Prints each signal nearer than `--near` metres
## to another track's centre line, and a count by station.
const Times := preload("res://persistence/railway_times.gd")
const Place := preload("res://game/signal_post_place.gd")

func _initialize() -> void:
	var near := 1.9
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--near="): near = float(arg.get_slice("=", 1))
	var catalogue := Times.catalogue()
	if not catalogue.ok:
		printerr("no catalogue: ", catalogue.reason); quit(1); return
	var w: RailWorld = Times.load_state(catalogue.data.states[0]).world
	var index := Place.index(w.graph)
	var places := Place.placements(w.graph, index, w.signals)
	var plain := {}; var placed := {}
	for sid: String in w.signals:
		var sig: Dictionary = w.signals[sid]
		var before: float = Place.nearest_other(w.graph, index, sig, Place.plain(w.graph, sig))
		var after: float = Place.nearest_other(w.graph, index, sig, Place.head_at(w.graph, sig, places[sid]))
		if before < near: plain[sid] = before
		if after < near: placed[sid] = after
	print("SIGNALS %d; nearer than %.1f m to another track: %d by the plain rule, %d as placed now" % [w.signals.size(), near, plain.size(), placed.size()])
	var by_station := {}
	for sid: String in plain:
		var name := _station(w, w.signals[sid])
		by_station[name] = int(by_station.get(name, 0)) + 1
	var names := by_station.keys()
	names.sort_custom(func(a, b): return by_station[a] > by_station[b])
	for name: String in names: print("  %-28s %d" % [name, by_station[name]])
	for sid: String in placed: print("STILL %s %.2f m on %s" % [sid, placed[sid], w.signals[sid].edge])
	quit(0)

func _station(w: RailWorld, sig: Dictionary) -> String:
	var at: Vector3 = w.graph.position(sig.edge, sig.s)
	var best := ""; var gap := INF
	for st: Dictionary in w.stations:
		var d: float = Vector2(st.origin.x - at.x, st.origin.z - at.z).length()
		if d < gap: gap = d; best = str(st.name)
	return best if gap < 2500.0 else "(open line)"
