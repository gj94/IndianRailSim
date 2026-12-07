extends SceneTree
## The laid track around one station as JSON, for drawing outside the game
## (tools/maps/draw_station_plan.py): every edge with a node within `reach` metres
## of the station along its line, as a polyline in map metres, with its limit, the
## signals on it and the switches at its nodes.
##   <godot> --headless --path . --script res://tools/dump_station_tracks.gd -- --station=KYJ --out=<file> [--reach=2600]
## TRAIN_GAME_TODAYS_RAILWAY=1 gives the railway without the further lines.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var code := "KYJ"; var reach := 2600.0; var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--station="): code = arg.get_slice("=", 1)
		if arg.begins_with("--reach="): reach = float(arg.get_slice("=", 1))
		if arg.begins_with("--out="): out = arg.get_slice("=", 1)
	var w: RailWorld = load("res://sim/layouts/kerala_coast.gd").build(true)
	var st := {}
	for s: Dictionary in w.stations:
		if s.code == code: st = s
	if st.is_empty():
		printerr("no station " + code); quit(1); return
	var centre: Vector3 = st.origin
	var edges := []
	for id: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[id]
		var a: Vector3 = w.graph.position(id, 0.0); var b: Vector3 = w.graph.position(id, e.length)
		if minf(Vector2(a.x - centre.x, a.z - centre.z).length(), Vector2(b.x - centre.x, b.z - centre.z).length()) > reach: continue
		var points := []
		var steps := maxi(1, ceili(e.length / 5.0))
		for k in steps + 1:
			var p: Vector3 = w.graph.position(id, e.length * k / steps)
			points.append([snappedf(p.x, .01), snappedf(p.z, .01)])
		var signals := []
		for sid: String in w.signals:
			if w.signals[sid].edge == id: signals.append({id = sid, s = w.signals[sid].s, dir = w.signals[sid].dir})
		edges.append({id = id, a = e.a, b = e.b, length = e.length, kmh = e.speed_limit * 3.6, dir = e.allowed_dir, points = points, signals = signals,
			sa = e.get("chainage_start", 0.0), sb = e.get("chainage_end", 0.0), depot = e.get("depot", false), span = e.get("platform_span", [])})
	var switches := {}
	for node: String in w.graph.switches:
		var sw: Dictionary = w.graph.switches[node]
		switches[node] = {trunk = sw.trunk, normal = sw.normal, reverse = sw.reverse, clearance = sw.clearance}
	var data := {station = code, s = st.s, origin = [centre.x, centre.z], roads = st.platform_tracks, details = st.platform_details, edges = edges, switches = switches}
	if out.is_empty(): print(JSON.stringify(data))
	else:
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(data)); f.close()
		print("%s: %d edges within %.0f m -> %s" % [code, edges.size(), reach, out])
	quit(0)
