extends SceneTree
## Places where the dispatcher's plan map draws tracks that share a node apart: at a
## spread scale each edge moves its end sideways, and edges on different lines' axes
## (a junction between two lines) may not agree where the node is.
##   <godot> --headless --path . --script res://tools/survey_plan_map_joins.gd [-- --span=2300 --over=8 --build --only=ERS_]
## --build: the railway as the layout builds it now (a layout change not yet in an
## installed day); --only: nodes and tracks whose name begins so.
const Times := preload("res://persistence/railway_times.gd")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var span := 2300.0; var over := 8.0; var build := false; var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--span="): span = float(arg.get_slice("=", 1))
		if arg.begins_with("--over="): over = float(arg.get_slice("=", 1))
		if arg == "--build" or arg == "--built": build = true
		if arg.begins_with("--only="): only = arg.get_slice("=", 1)
	var w: RailWorld
	if build: w = load("res://sim/layouts/kerala_coast.gd").build(true)
	else:
		var catalogue := Times.catalogue()
		if not catalogue.ok:
			print("no catalogue: ", catalogue.reason); quit(1); return
		var state: Dictionary = Times.load_state(catalogue.data.states[0])
		if state.ok: w = state.world
		else:
			# The installed day no longer loads (the railway was re-laid and the day is not re-made).
			w = load("res://sim/layouts/kerala_coast.gd").build(true)
			print("JOINS on the railway as built (no installed state loaded)")
	var map = preload("res://game/dispatch_plan_map.gd").new()
	map.world = w
	root.add_child(map)
	map.size = Vector2(1100, 620)
	await process_frame
	await process_frame
	map.span = span; map._sync()
	var rows := []
	for node: String in w.graph.nodes:
		if not only.is_empty() and not node.begins_with(only): continue
		var ends: Array = []
		for id: String in w.graph.nodes[node].edges:
			if not map._medges.has(id): continue
			ends.append([id, map._edge_world(id, 0.0 if w.graph.edges[id].a == node else 1.0)])
		var gap := 0.0; var pair := ""
		for i in ends.size():
			for j in range(i + 1, ends.size()):
				var d: float = ends[i][1].distance_to(ends[j][1])
				if d > gap: gap = d; pair = "%s | %s" % [ends[i][0], ends[j][0]]
		if gap > over: rows.append([gap, node, pair])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("JOINS span=%.0f k=%.2f: %d of %d nodes drawn more than %.0f m apart" % [span, map._k, rows.size(), w.graph.nodes.size(), over])
	for row: Array in rows.slice(0, 40): print("  %6.1f m  %s  (%s)" % row)
	# Along each edge: the furthest it is drawn from where it was laid, and the sharpest
	# turn the drawing adds over the laid track (a track thrown aside or folded mid-way).
	var thrown := []; var folded := []
	for id: String in map._medges:
		if not only.is_empty() and not id.begins_with(only): continue
		var length: float = w.graph.edges[id].length
		var steps := clampi(int(length / 15.0), 8, 80)
		var far := 0.0; var bend := 0.0
		var before := Vector2.ZERO; var before_laid := Vector2.ZERO; var last := Vector2.ZERO; var last_laid := Vector2.ZERO
		for i in steps + 1:
			var f := float(i) / steps
			var laid3: Vector3 = w.graph.position(id, length * f)
			var laid := Vector2(laid3.x, laid3.z)
			var drawn: Vector2 = map._edge_world(id, f)
			far = maxf(far, drawn.distance_to(laid))
			if i >= 2 and (drawn - last).length() > .5 and (last - before).length() > .5:
				var turn := absf((drawn - last).angle_to(last - before)) - absf((laid - last_laid).angle_to(last_laid - before_laid))
				bend = maxf(bend, turn)
			before = last; before_laid = last_laid; last = drawn; last_laid = laid
		thrown.append([far, id]); folded.append([rad_to_deg(bend), id])
	thrown.sort_custom(func(a, b): return a[0] > b[0])
	folded.sort_custom(func(a, b): return a[0] > b[0])
	print("FURTHEST from the laid track:")
	for row: Array in thrown.slice(0, 12): print("  %6.1f m  %s" % row)
	print("SHARPEST added turn:")
	for row: Array in folded.slice(0, 20): print("  %6.1f deg  %s" % row)
	quit(0)
