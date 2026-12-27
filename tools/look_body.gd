extends "res://tools/look_wet.gd"
## A real train driven through a station in the rain, for the water on its body
## (docs/wet-weather.md, "Wet trains"): the game's own train view, a scripted speed and rain, and
## pictures at given moments, the same every time. No timetable, no HUD. Windowed:
##   <godot> --path . --resolution 1600x900 --fixed-fps 30 --script res://tools/look_body.gd -- --at=SRTL --stock=icf --aa
##       --run="0,0,1;20,0,1;40,60,1" --home=20 --shots="18:stand:plat,5,-6,6;30:away:car,3,1,4,1.6,0,6"
## Options on top of look_wet.gd's:
##   --stock=<choice>[/<profile>]   sim/stock/ported_stock.gd's (icf, icf/passenger, lhb, vb16, memu3, wap7, ...)
##   --cars=<n>        only the first n vehicles (quicker); default 7, 0 the whole rake
##   --run="t,km/h,rain[,wetness[,rate]];..."   straight between the points (t in seconds of the
##                     film); wetness: the camera's (default: 1 in rain); rate: railway seconds a
##                     second of film (the train's own water history runs in railway time)
##   --home=<t>        the moment the train's head is --head metres past the place (default 0, 60 m)
##   --shots="t:name:view;..."            one picture
##   --films="t0:t1:name:view;..."        every --step-th frame from t0 to t1 (name-NNN.png)
##   --wind=<x>,<z>    m/s, world
## Views: plat,<out>,<along>,<look along>[,<up>[,<look up>]]  fixed beside the track, <out> m from
##   its middle on the platform side (negative: the other), <along> m from the place in the running direction;
##   car,<i>,<side>,<off>,<up>,<along>,<look along>[,<look up>]  carried by car i;
##   head,<side>       the head-out view, looking ahead;  back,<side>  the same looking back.
const TrainMotion := preload("res://game/train_motion.gd")
const WeatherState := preload("res://game/weather_state.gd")
class Rig extends RefCounted:
	var train_views := {}
	var graphics_options = null
	var world
	var tv
	var clock := 0.0
	var paused := false
	var time_scale := 1.0
class ShortRake extends "res://game/ported_train_view.gd":
	var keep := 0
	func begin_build(t: Train, g: TrackGraph, parent: Node3D) -> void:
		super.begin_build(t, g, parent)
		if keep > 0 and formation.size() > keep: formation.resize(keep)
var rig := Rig.new()
var view
var points := []
var out_dir := ""

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a: args[a.get_slice("=", 0).trim_prefix("--")] = a.substr(a.find("=") + 1)
		elif a.begins_with("--"): args[a.trim_prefix("--")] = true
	world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	var place := _place(str(args.get("at", "SRTL")))
	if place.is_empty(): printerr("LOOKBODY unknown place"); quit(2); return
	out_dir = str(args.get("out", "res://.local/look"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	world.clock_start = _clock(str(args.get("time", "12:00"))) - world.time
	var stock := str(args.get("stock", "icf"))
	var t := Train.new("LOOK", 20.0)
	t.lifecycle = "active"
	preload("res://sim/stock/ported_stock.gd").configure(t, stock.get_slice("/", 0), stock.get_slice("/", 1) if "/" in stock else "")
	world.trains.clear(); world.trains[t.id] = t
	_read_run()
	_put(t, place, 0.0)
	stage = Node3D.new(); stage.name = "Look"; root.add_child(stage)
	wv = preload("res://game/geographic_world.gd").new()
	wv.selected_train = t.id
	wv.build(world, stage)
	cam = Fly.new(); cam.far = Budget.VIEW_DISTANCE; cam.fov = float(args.get("fov", 60.0))
	stage.add_child(cam); cam.make_current()
	lamp_car = Node3D.new(); stage.add_child(lamp_car)
	var streamer := Streamer.new(); streamer.wv = wv; stage.add_child(streamer)
	if args.has("aa"):
		root.use_taa = true; root.msaa_3d = Viewport.MSAA_2X; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	view = ShortRake.new()
	view.keep = int(str(args.get("cars", "7")))
	view.motion = TrainMotion.new(t, world.graph)
	view.motion.coordinate_origin = wv.coordinate_origin
	view.build(t, world.graph, stage, wv)
	rig.world = world; rig.tv = view; rig.train_views = {t.id: view}
	var wet_node: Node = stage.find_child("WeatherWet", true, false)
	wet_node.drips.game = rig; wet_node.reflections.game = rig
	args.erase("coaches")
	if not args.has("weather"): args.weather = "stormy"
	args.wet = "%f,%f,%f" % [points[0][3], points[0][3], points[0][2]]
	_weather(wet_node, 0.0)
	var jobs := _jobs()
	_place_camera(jobs[0].view if not jobs.is_empty() else "plat,6,0,8", place)
	await _settle(true)
	var step := 1.0 / 30.0
	var now := 0.0
	var clock := 0.0
	var paused := false
	var time_scale := 1.0
	var end := 0.0
	for j in jobs: end = maxf(end, j.t1)
	var stride := int(str(args.get("step", "1")))
	var frame := 0
	while now <= end + step:
		var at := _at(now)
		clock += step * float(at[4])
		world.time = clock; rig.clock = clock
		var old := t.odometer
		_put(t, place, now)
		t.speed = float(at[1]) / 3.6
		t.odometer = _travel(now)
		view.motion.reset()
		view.motion.coordinate_origin = wv.coordinate_origin
		view.update()
		_weather(wet_node, now)
		var job := {}
		for j in jobs:
			if now <= j.t1 + step * .5: job = j; break
		if not job.is_empty(): _place_camera(job.view, place)
		await RenderingServer.frame_post_draw
		for j in jobs:
			var file := ""
			if j.film:
				if now >= j.t0 and now <= j.t1 and frame % stride == 0:
					file = "%s/%s-%03d.png" % [out_dir, j.name, j.count]; j.count += 1
			elif not j.done and now >= j.t0 - step * .5:
				j.done = true
				file = "%s/%s.png" % [out_dir, j.name]
			if file != "":
				root.get_texture().get_image().save_png(file)
				if not j.film: print("LOOKBODY %.1f s: %s (%.0f km/h, rain %.2f)  %s" % [now, file, at[1], at[2], wet_node.body_water.report()])
		now += step; frame += 1
		if frame == 60 and args.has("gpu"): await _measure("start")
	if args.has("gpu"): await _measure("end")
	quit()

func _measure(label: String) -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await super._measure(label)

func _read_run() -> void:
	for text: String in str(args.get("run", "0,0,1")).split(";", false):
		var p := text.split(",")
		var rain := p[2].to_float() if p.size() > 2 else 1.0
		points.append([p[0].to_float(), p[1].to_float(), rain, p[3].to_float() if p.size() > 3 else (1.0 if rain > .02 else 0.0), p[4].to_float() if p.size() > 4 else 1.0])

func _at(now: float) -> Array:
	if now <= points[0][0]: return points[0]
	for k in points.size() - 1:
		if now <= points[k + 1][0]:
			var u: float = (now - points[k][0]) / maxf(points[k + 1][0] - points[k][0], .001)
			var out := []
			for i in 5: out.append(lerpf(points[k][i], points[k + 1][i], u) if i < 4 else points[k][i])
			return out
	return points[-1]

## Metres run by a moment (the speed is straight between the points).
func _travel(now: float) -> float:
	var sum := 0.0
	for k in points.size():
		var a: Array = points[k]
		if now <= a[0]: break
		var until := minf(now, points[k + 1][0]) if k + 1 < points.size() else now
		var b := _at(until)
		sum += (float(a[1]) + float(b[1])) * .5 / 3.6 * (until - float(a[0]))
	return sum

func _put(t: Train, place: Dictionary, now: float) -> void:
	var dir := int(str(args.get("dir", "1")))
	var at := _along(place.edge, place.s, dir, float(str(args.get("head", "60"))) + _travel(now) - _travel(float(str(args.get("home", "0")))))
	world.place_train(t, at.edge, at.s, at.dir)

func _weather(wet_node: Node, now: float) -> void:
	var at := _at(now)
	wet_node.override = Vector3(at[3], at[3] * .8, at[2])
	WeatherState.rain = at[2]; WeatherState.wetness = at[3]; WeatherState.puddles = float(at[3]) * .8
	if args.has("wind"):
		var w := str(args.wind).split(",")
		WeatherState.wind = Vector2(w[0].to_float(), w[1].to_float())

func _jobs() -> Array:
	var out := []
	for text: String in str(args.get("shots", "")).split(";", false):
		out.append({t0 = text.get_slice(":", 0).to_float(), t1 = text.get_slice(":", 0).to_float(), name = text.get_slice(":", 1), view = text.get_slice(":", 2), film = false, done = false, count = 0})
	for text: String in str(args.get("films", "")).split(";", false):
		out.append({t0 = text.get_slice(":", 0).to_float(), t1 = text.get_slice(":", 1).to_float(), name = text.get_slice(":", 2), view = text.get_slice(":", 3), film = true, done = false, count = 0})
	out.sort_custom(func(a, b): return a.t1 < b.t1)
	return out

func _place_camera(text: String, place: Dictionary) -> void:
	var p := text.split(",")
	var n := func(i: int, other: float) -> float: return p[i].to_float() if p.size() > i else other
	var origin: Vector3 = wv.coordinate_origin
	match p[0]:
		"plat":
			var g: TrackGraph = world.graph
			var dir := int(str(args.get("dir", "1")))
			var side := 1.0
			for f in preload("res://game/station_platform_bands.gd").faces(_station(place)):
				if f.edge == place.edge: side = float(f.platform_side) * dir; break
			var f: Vector3 = g.tangent(place.edge, place.s, dir)
			var right := f.cross(Vector3.UP) * side
			var base: Vector3 = g.position(place.edge, place.s) - origin
			var out: float = n.call(1, 5.0)
			cam.aim(base + right * out + f * float(n.call(2, 0.0)) + Vector3.UP * (.5 + float(n.call(4, 2.9))),
				base + right * 1.6 * signf(out) + f * float(n.call(3, 6.0)) + Vector3.UP * (.5 + float(n.call(5, 2.3))))
		"car":
			var i := clampi(int(n.call(1, 1.0)), 0, view.models.size() - 1)
			var side: float = n.call(2, 1.0)
			var m: Transform3D = (view.cars[i] as Node3D).global_transform
			cam.aim(m * Vector3(side * (1.62 + float(n.call(3, 4.0))), n.call(4, 1.8), n.call(5, 0.0)),
				m * Vector3(side * 1.6 if absf(float(n.call(3, 4.0))) > .5 else 0.0, n.call(7, 2.2), n.call(6, 5.0)))
		"head", "back":
			cam.global_transform = view.head_out_transform(int(n.call(1, 1.0)))
			if p[0] == "back": cam.rotate_object_local(Vector3.UP, PI * .93 * -signf(float(n.call(1, 1.0))))

func _station(place: Dictionary) -> Dictionary:
	for st in world.stations:
		if place.edge in st.platform_tracks: return st
	return {}
