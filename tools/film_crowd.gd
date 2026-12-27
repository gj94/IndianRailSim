extends "res://tools/film_passing.gd"
## How the waiting crowd moves (game/platform_crowd_moves.gd), as contact sheets in time: back from
## the edge while a train runs through, under the roof when the rain comes and out again after it.
##   <godot> --path . --resolution 1600x900 --script res://tools/film_crowd.gd -- --at=TVC [film_passing.gd's options]
## --person=edge|<n>|open|far   whom the camera stands by: somebody near the edge with room behind
##                          them (default), the n-th of those, somebody in the open near a roof, far from one
## --views=near,side,wide,top   3.5 m along the platform, across it from the back, 14 m along, from above
## --turn                   looking the other way along the platform
## --rain=0,2,5,10,...      no train: it begins to rain on the people at 0 s, a frame at each of these
##                          seconds (as many as --columns a row); --dry=<s>: the rain stops then
## --still                  nobody moves (as before 24 December 2026)
## --stats                  the time the crowd took, a line a pass
const Moves := preload("res://game/platform_crowd_moves.gd")
const CrowdView := preload("res://game/platform_crowd_view.gd")
var _person: Moves.Person
var _moves: Moves

func _find() -> void:
	_moves = Moves.stations.get(String(station_code()))
	if _moves == null: printerr("FILM no crowd in the scene"); return
	for i in 600:
		if _moves.ready_steps: break
		await process_frame
	if args.has("rain") or str(args.get("person", "")) in ["open", "far"]:
		for i in 3000:
			_moves.prepare(true)
			if _moves.ready_shelter: break
			await process_frame
	var here: Array = _moves.by_road.get(String(face.edge), [])
	var fit: Array
	match str(args.get("person", "edge")):
		"open": fit = here.filter(func(p): return not p.route.is_empty())
		"far": fit = here.filter(func(p): return p.open and p.route.is_empty() and not p.seated)
		_: fit = here.filter(func(p): return not p.seated and p.home.y < 2.02 + 1.5 and p.room > .4)
	if fit.is_empty(): printerr("FILM nobody like that here"); return
	fit.sort_custom(func(a, b): return absf(a.home.x - cam_s) < absf(b.home.x - cam_s))
	_person = fit[clampi(str(args.get("person", "0")).to_int(), 0, fit.size() - 1)]
	cam_s = _person.home.x
	print("FILM by person %d at %.1f m, %.2f from the edge, room %.2f; %d on this road, %d move for the rain, all in after %.0f s" % [_person.index, _person.home.x, _person.home.y - 2.02, _person.room, here.size(), _moves.movers.size(), _moves.span])

	for p in here:
		if absf(p.home.x - cam_s) < 16.0: print("FILM   %d at %.1f, %.2f from the edge, %s, room %.2f, way in %.0f m, %s" % [p.index, p.home.x, p.home.y - 2.02, "in the open" if p.open else "roofed", p.room, p.length, ["umbrella", "towel", "nothing in hand"][Moves.carries(p.id)]])

func station_code() -> String: return str(args.get("at", "SRTL")).to_upper()

func _levels(out: String, time: String, haze: Dictionary) -> void:
	Moves.off = args.has("still")
	await _find()
	# (The train starts again so far short of the person the camera stands by.)

	var at := _along(face.edge, cam_s, 1, -LEAD)
	world.place_train(train, at.edge, at.s, at.dir)
	start_path = train.path.duplicate(true); start_s = train.head_s
	await super(out, time, haze)

func _camera(kind: String) -> void:
	if not kind in ["near", "side", "wide", "top", "close"]: super(kind); return
	var g: TrackGraph = world.graph
	var f: Vector3 = g.tangent(face.edge, cam_s, 1); f.y = 0; f = f.normalized()
	var right: Vector3 = f.cross(Vector3.UP) * float(face.platform_side)
	var at := g.position(face.edge, cam_s) + right * (2.9 if _person == null else _person.home.y + .4) + Vector3.UP * 1.27
	if args.has("turn"): f = -f
	var eye := at; var to := at + Vector3.UP * 1.0
	match kind:
		"close": eye = at - f * 1.7 + right * .9 + Vector3.UP * 1.55; to = at + Vector3.UP * 1.25 - right * .1
		"near": eye = at - f * 3.6 + right * 1.0 + Vector3.UP * 1.6
		"side": eye = at + right * 4.2 - f * 1.5 + Vector3.UP * 1.7
		"wide": eye = at - f * 13.0 + right * .8 + Vector3.UP * 2.2
		"top": eye = at - f * 5.0 + right * 2.0 + Vector3.UP * 9.0; to = at + f * 3.0
	cam.global_position = eye - wv.coordinate_origin
	cam.look_at(to - wv.coordinate_origin, Vector3.UP)

func _pass(kind: String, out: String, time: String, level: String) -> void:
	CrowdView.move_usec = 0; CrowdView.move_most = 0; CrowdView.move_frames = 0
	if not args.has("rain"):
		await super(kind, out, time, level)
	else: await _rain(kind, out, time, level)
	if args.has("stats") and CrowdView.move_frames > 0:
		print("FILM crowd: %.3f ms a frame over %d frames, at most %.2f ms" % [CrowdView.move_usec / 1000.0 / CrowdView.move_frames, CrowdView.move_frames, CrowdView.move_most / 1000.0])

func _rain(kind: String, out: String, time: String, level: String) -> void:
	# (The train waits out of sight: this is about the rain.)
	view.cars.map(func(c): c.visible = false)
	CrowdView.force_rain = 0.0
	_camera(kind)
	for i in 90: await process_frame
	var frames: Array[Image] = []
	var cell := int(args.get("cell", "640"))
	var began := Time.get_ticks_msec()
	var dry := float(args.get("dry", "1e9"))
	for text in str(args.rain).split(",", false):
		var due := text.to_float()
		while true:
			var t := (Time.get_ticks_msec() - began) * .001
			CrowdView.force_rain = 0.0 if t > dry else .6
			_camera(kind)
			await process_frame
			if t >= due: break
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.resize(cell, cell * image.get_height() / image.get_width(), Image.INTERPOLATE_BILINEAR)
		frames.append(image)
	var columns := int(args.get("columns", "3"))
	var h: int = frames[0].get_height()
	var sheet := Image.create_empty(cell * columns, h * ceili(float(frames.size()) / columns), false, frames[0].get_format())
	for i in frames.size(): sheet.blit_rect(frames[i], Rect2i(0, 0, cell, h), Vector2i(cell * (i % columns), h * (i / columns)))
	var file := "%s/%s-%s-%s-%s.png" % [out, args.get("tag", "crowd"), kind, time.replace(":", ""), level]
	sheet.save_png(file)
	print("FILM %s -> %s" % [kind, ProjectSettings.globalize_path(file)])
	CrowdView.force_rain = -1.0
