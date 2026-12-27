extends "res://tools/look_wet.gd"
## tools/look.gd with something of chaos mode at the place (docs/chaos-view.md): a made-up row of
## docs/chaos-contract.md is given to game/chaos_view.gd, without a journey. Windowed:
##
##   <godot> --path . --resolution 1600x900 --script res://tools/look_chaos.gd -- --at=<place> --what=works --stage=shut [options]
##
## The place, --views, --time, --dir, --wet, --weather, --aa, --gpu, --drive, --out are look.gd's and look_wet.gd's.
## The row:
##   --what=works|signal|rockfall|flood|tree|cattle|points      --stage=<one of its stages>
##   --since=<s>        how long it has been so (default 300), --lasts=<s> the stage in all (900)
##   --metres=<m>       how long it is (default 120)     --side=1|-1   (default: away from the other track)
##   --near=<m> --on    how near the train is that comes, whether it is there
##   --approach=<m/s>   and it comes nearer at that speed (from --near), is on the place, and is gone
##   --shows=none|red|green   what the flagmen show (default: by --near and the stage)
##   --done= --water= --count=   for rockfall and tree, flood, cattle
##   --clamped          for points: they lie wound over and locked
##   --chaos-seed=<n>   --signal=<id> (default: the nearest signal for --what=signal)
##   --next=<key>=<value>,...   after --after=<s> (default 2) the row changes to this: near=300 or stage=slow
## Pictures: --shots=<n> --every=<s>: after each picture n more, that far apart (<name>-NN.png): movement.
## Views besides look.gd's: gang (from the cess, 11 m off), gang-near (5 m), over (from above), at@<m> (8 m off, m metres
## along from the middle), head@<m>
## (a head out of the cab's side window, m metres before it), post (the signal or its case, 6 m off),
## close (a point machine from 3 m).
## --gpu here prints what the event alone costs: the same view with it and without, ten times each.
## TRAIN_GAME_CHAOS_STATS=1 prints what the script costs a frame.
var _row := {}
var _row_place := {}
var _began := 0
var _next := {}
var _next_at := -1
var _coming_from := -1

func _configure() -> void:
	super._configure()
	var view = wv.chaos_view
	_row_place = _first_place
	_row = _made_up(_row_place)
	print("LOOKCHAOS ", _row)
	_began = Time.get_ticks_msec()
	view.rows_for_test = [_row]
	view.prepare()
	process_frame.connect(_tick)

func _tick() -> void:
	_row.clock = _row.base + (Time.get_ticks_msec() - _began) * .001
	if args.has("approach") and _coming_from > 0:
		var metres := float(args.near) - float(args.approach) * (Time.get_ticks_msec() - _coming_from) * .001
		_row.near = metres if metres > 0.0 else INF
		_row.on = metres <= 0.0 and metres > -200.0
	if _next_at > 0 and Time.get_ticks_msec() >= _next_at:
		_next_at = -1
		for key in _next: _row[key] = _next[key]
		if _next.has("stage"): _row.since = _row.clock

## Whether the way is a double line, and on which side the other track lies: the other side is ours.
func _outer_side(place: Dictionary) -> int:
	var p: Vector3 = world.graph.position(place.edge, place.s)
	var right: Vector3 = world.graph.tangent(place.edge, place.s, 1).cross(Vector3.UP).normalized()
	var clearance = preload("res://game/scenery_clearance.gd").of(world.graph)
	return -1 if not clearance.clear_point(p + right * 5.0, 2.2) else 1

func _made_up(place: Dictionary) -> Dictionary:
	var what := str(args.get("what", "works"))
	var stage := str(args.get("stage", {"works": "shut", "signal": "mending", "rockfall": "shut", "flood": "water", "tree": "shut", "cattle": "on", "points": "by_hand"}.get(what, "shut")))
	var clock: float = world.clock_seconds()
	var since := clock - float(args.get("since", "300"))
	var edge: String = place.edge; var s: float = place.s
	var side := int(args.side) if args.has("side") else _outer_side(place)
	var dir := int(str(args.get("dir", "1")))
	var row := {number = 1, what = what, stage = stage, base = clock, clock = clock, since = since, until = -1.0 if stage == "after" else since + float(args.get("lasts", "900")), edge = edge, s = s, dir = dir,
		metres = float(args.get("metres", "120")), side = side, seed = int(args.get("chaos-seed", "7")), near = float(args.near) if args.has("near") else INF, on = args.has("on"), flags = [], boards = []}
	var kit = load("res://game/chaos/kit.gd").new(world)
	if what in ["works", "rockfall", "tree", "flood"] and stage != "after":
		var shows := str(args.get("shows", "none" if row.near > 1500.0 else ("red" if stage == "shut" or row.near > 500.0 else "green")))
		for at in [-(row.metres * .5 + 90.0), row.metres * .5 + 70.0]:
			var p: Dictionary = kit.along(edge, s, at * dir)
			row.flags.append({edge = p.edge, s = p.s, dir = dir * int(p.way), shows = shows})
		for b in [["caution", -(row.metres * .5 + 1230.0)], ["speed", -(row.metres * .5 + 30.0)], ["end", row.metres * .5 + 160.0]]:
			var p: Dictionary = kit.along(edge, s, float(b[1]) * dir)
			row.boards.append({edge = p.edge, s = p.s, dir = dir * int(p.way), board = b[0], kmh = 20})
	match what:
		"rockfall", "tree": row.done = float(args.get("done", ".3"))
		"flood": row.water = float(args.get("water", "-.05"))
		"cattle": row.count = int(args.get("count", "7")); row.leaves_at = -1.0; row.whistling = []
		"points":
			var best := INF
			for id: String in world.graph.switches:
				var sw: Dictionary = world.graph.switches[id]
				var first: bool = world.graph.edges[sw.normal].a == id
				var at: float = 3.0 if first else world.graph.edges[sw.normal].length - 3.0
				var d: float = world.graph.position(sw.normal, at).distance_to(place.point)
				if d < best: best = d; row.points = id; row.edge = sw.normal; row.s = at; row.dir = 1 if first else -1
			var turned: Dictionary = world.graph.switches[row.points]
			var other: float = 8.0 if world.graph.edges[turned.reverse].a == row.points else world.graph.edges[turned.reverse].length - 8.0
			var mine: Vector3 = world.graph.position(row.edge, 8.0 if row.dir > 0 else world.graph.edges[row.edge].length - 8.0)
			row.side = 1 if (mine - world.graph.position(turned.reverse, other)).dot(world.graph.tangent(row.edge, row.s, 1).cross(Vector3.UP)) > 0.0 else -1
			row.metres = 20.0; row.wound = .5; row.clamped = args.has("clamped")
		"signal":
			var best := INF
			for id: String in world.signals:
				var sig: Dictionary = world.signals[id]
				if args.has("signal") and id != str(args.signal): continue
				var d: float = world.graph.position(sig.edge, sig.s).distance_to(place.point)
				if d < best and str(sig.get("kind", "main")) != "shunt": best = d; row.signal_id = id; row.edge = sig.edge; row.s = sig.s; row.dir = sig.dir; row.side = -int(sig.dir)
			row.metres = 10.0
	if args.has("next"):
		for pair in str(args.next).split(","):
			var value = pair.get_slice("=", 1)
			_next[pair.get_slice("=", 0)] = float(value) if value.is_valid_float() else (value == "true" if value in ["true", "false"] else value)
	return row

func _settle(first: bool) -> void:
	await super._settle(first)
	for i in 40: await process_frame
	_shot = 0
	if not _next.is_empty() and _next_at < 0: _next_at = Time.get_ticks_msec() + int(float(args.get("after", "2")) * 1000.0)
	if _coming_from < 0: _coming_from = Time.get_ticks_msec()
	if args.has("shots"): await _more()

var _shot := 0
var _label := ""
func _more() -> void:
	var out: String = str(args.get("out", "res://.local/look"))
	var start := Time.get_ticks_msec()
	for i in int(args.shots):
		while Time.get_ticks_msec() < start + int(i * float(args.get("every", ".5")) * 1000.0): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s-%02d.png" % [out, _label, i])
	print("LOOKCHAOS %s: %d pictures" % [_label, int(args.shots)])

func _frame(place: Dictionary, view: String) -> bool:
	_label = "%s-%s-%s" % [str(args.get("what", "works")), str(args.get("name", args.get("time", "12:00"))).replace(":", ""), view.replace("@", "")]
	if not (view in ["gang", "gang-near", "over", "post", "close"] or view.begins_with("head") or view.begins_with("at@")): return super._frame(place, view)
	var g: TrackGraph = world.graph
	var origin: Vector3 = wv.coordinate_origin
	if str(args.get("what", "works")) in ["signal", "points"]:
		# (These stand where the signal or the points are.)
		var row := _made_up(place)
		if _row.is_empty(): _row = row
		place = {edge = row.edge, s = row.s, point = place.point}
	var at := {edge = place.edge, s = place.s}
	var side := int(args.side) if args.has("side") else _outer_side(place)
	var f: Vector3 = g.tangent(at.edge, at.s, 1); f.y = 0; f = f.normalized()
	var right := f.cross(Vector3.UP)
	var p: Vector3 = g.position(at.edge, at.s)
	lamp_car.visible = false
	if view.begins_with("head"):
		var dir: int = 1 if str(args.get("dir", "1")).to_int() == 0 else int(str(args.get("dir", "1")))
		if str(args.get("what", "works")) in ["signal", "points"]: dir = int(_row.dir)
		var back := view.get_slice("@", 1).to_float() if "@" in view else 60.0
		var from := _along(place.edge, place.s, dir, -back)
		var rail: Vector3 = g.position(from.edge, from.s); var ahead: Vector3 = g.tangent(from.edge, from.s, from.dir)
		var out := ahead.cross(Vector3.UP).normalized() * (float(side) * dir)
		var eye := rail + Vector3.UP * (RAIL_TOP + 3.2) + out * 1.85
		cam.aim(eye - origin, eye + ahead * 40.0 - Vector3.UP * 2.2 - origin)
		lamp_car.visible = true
		lamp_car.global_transform = Transform3D(Basis.looking_at(ahead, Vector3.UP), rail + Vector3.UP * RAIL_TOP - origin + ahead * 1.5)
		return true
	if view == "close":
		p = world.graph.position(_row.edge, _row.s); f = world.graph.tangent(_row.edge, _row.s, int(_row.dir)); right = world.graph.tangent(_row.edge, _row.s, 1).cross(Vector3.UP) * float(_row.side)
		cam.aim(p + right * 4.6 - f * 2.6 + Vector3.UP * 1.9 - origin, p + right * 1.6 + f * .6 + Vector3.UP * .6 - origin); return true
	if view == "post":
		p = world.graph.position(_row.edge, _row.s); f = world.graph.tangent(_row.edge, _row.s, int(_row.dir)); right = f.cross(Vector3.UP)
		right = world.graph.tangent(_row.edge, _row.s, 1).cross(Vector3.UP)
		var eye := p + right * float(_row.side) * 7.0 - f * 7.0; eye.y = _ground(eye) + 1.7
		cam.aim(eye - origin, p + right * float(_row.side) * 2.5 + Vector3.UP * 1.8 - origin); return true
	var eye := p + right * side * (11.0 if view == "gang" else 6.0) - f * (7.0 if view == "gang" else 4.0)
	eye.y = maxf(_ground(eye), p.y - .6) + 1.7
	if view.begins_with("at@"):
		var u := view.get_slice("@", 1).to_float()
		eye = p + right * side * 8.5 + f * (u - 2.0); eye.y = maxf(_ground(eye), p.y - .6) + 1.8
		cam.aim(eye - origin, p + f * u + right * side * 2.6 + Vector3.UP * .6 - origin); return true
	if view == "over": eye = p + right * side * 9.0 - f * 16.0 + Vector3.UP * 13.0
	cam.aim(eye - origin, p + right * side * 1.4 + Vector3.UP * (1.1 if view != "over" else 0.0) - origin)
	return true

## The card's time, the draw calls and the triangles with the event and without it, in turn: the middle of ten differences.
func _measure(label: String) -> void:
	await super._measure(label)
	var gains := []; var cpus := []; var drawn := []
	for i in 10:
		var with_it: Array = await _spent()
		wv.chaos_view.visible = false
		var without: Array = await _spent()
		wv.chaos_view.visible = true
		gains.append(with_it[0] - without[0]); cpus.append(with_it[1] - without[1])
		drawn = [with_it[2] - without[2], with_it[3] - without[3]]
	gains.sort(); cpus.sort()
	print("LOOKCHAOS cost %s %s: card %+.3f ms (from %+.3f to %+.3f), render thread %+.3f ms, %d draw calls, %d triangles" % [str(args.get("what", "works")), label,
		(gains[4] + gains[5]) * .5, gains[1], gains[8], (cpus[4] + cpus[5]) * .5, drawn[0], drawn[1]])

func _spent() -> Array:
	var rid := root.get_viewport_rid(); var gpu := []; var cpu := []; var last := [0, 0]
	for i in 36:
		await RenderingServer.frame_post_draw
		if i < 12: continue
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid)); cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		last = [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	gpu.sort(); cpu.sort()
	return [gpu[gpu.size() / 2], cpu[cpu.size() / 2], last[0], last[1]]
