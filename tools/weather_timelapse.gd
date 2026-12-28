extends "res://tools/land_look.gd"
## Weather building up and going, from fixed cameras (docs/wet-weather.md "Stages"): the ground
## water model (game/weather_ground.gd step_point) run from dry ground under one rain level, a
## picture at each of --wet minutes of rain, then at each of --dry minutes after it stops.
## Everything of tools/land_look.gd (places, views, --settle, --seq). Windowed:
##   <godot> --path . --resolution 1600x900 --script res://tools/weather_timelapse.gd -- --at=KTYM --views=platform-open,cab --aa --time=15:00
##   --level=<light|medium|heavy|stormy>  the rain (default heavy)
##   --wet=0,2,5,10,20,40,90   minutes of rain pictured (0 = dry ground, the weather before it)
##   --dry=5,15,30,60,120      minutes after it stops
##   --ab-rain                 then the GPU cost of the falling drops: shown and hidden in turn, RAINAB lines
##   --story=light:2,10;heavy:5,20;overcast:10,60   one weather after another on the same ground, instead of
##                             --level, --wet and --dry: minutes since each began; pictures 1light002, 1light010, 2heavy005 ..
##   --after=<level>           the weather after it (default overcast)
## Pictures: <place>-<time>-<view>-w005.png (5 minutes of rain), -x030.png (30 minutes after).
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a: args[a.get_slice("=", 0).trim_prefix("--")] = a.substr(a.find("=") + 1)
	_states_kept = timeline(str(args.get("level", "heavy")), str(args.get("wet", "0,2,5,10,20,40,90")), str(args.get("dry", "5,15,30,60,120")), str(args.get("after", "overcast")), str(args.get("time", "12:00")))
	if args.has("story"): _states_kept = story(str(args.story), str(args.get("time", "12:00")))
	print("TIMELAPSE ", _states_kept)
	await super.run()

var _states_kept := ""
func _settle(first: bool) -> void:
	args["states"] = _states_kept
	args.erase("wet") # look_wet.gd's own --wet is the water at one moment
	if args.has("aa") and cam.compositor == null:
		var taa: CompositorEffect = preload("res://game/weather_rain_taa.gd").new()
		taa.enabled = true
		cam.compositor = Compositor.new()
		cam.compositor.compositor_effects = [taa]
	await super._settle(first)
	if args.has("ab-rain"): await _ab_rain()

func _ab_rain() -> void:
	var drops: Array = root.find_children("RainNear", "GPUParticles3D", true, false) + root.find_children("RainFar", "GPUParticles3D", true, false)
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var times := [[], []]
	for r in 16:
		var on := r % 2
		for p in drops: p.get_parent().set_process(on == 1); p.visible = on == 1
		for i in 20: await RenderingServer.frame_post_draw
		for i in 60:
			await RenderingServer.frame_post_draw
			times[on].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for k in 2: times[k].sort()
	for q in [.1, .5]: print("RAINAB %s p%d hidden %.2f ms shown %.2f ms (%d drops)" % [_view_now, int(q * 100), times[0][int(times[0].size() * q)], times[1][int(times[1].size() * q)], drops.reduce(func(n, p): return n + p.amount, 0)])

## The states as land_look.gd's --states text.
static func timeline(level: String, wet: String, dry: String, after: String, time: String) -> String:
	const Ground := preload("res://game/weather_ground.gd")
	var rate := float(preload("res://game/weather.gd").preset(level).rain)
	var hour := time.get_slice(":", 0).to_float()
	var night := 1.0 if hour >= 19.5 or hour < 5.5 else 0.0
	var out: PackedStringArray = []
	var state := Vector3.ZERO
	var minute := 0.0
	for text in wet.split(",", false):
		var to := text.to_float()
		while minute < to - .001:
			state = Ground.step_point(state, rate, 5.0, night)
			minute += 5.0 / 60.0
		out.append("w%03d:%.4f,%.4f,%.4f,%.3f,x,%s" % [int(to), state.x, state.y, state.z, rate if to > 0.0 else 0.0, level if to > 0.0 else after])
	minute = 0.0
	for text in dry.split(",", false):
		var to := text.to_float()
		while minute < to - .001:
			state = Ground.step_point(state, 0.0, 5.0, night)
			minute += 5.0 / 60.0
		out.append("x%03d:%.4f,%.4f,%.4f,0,x,%s" % [int(to), state.x, state.y, state.z, after])
	return ";".join(out)

## --story: the ground water carried from one weather to the next.
static func story(text: String, time: String) -> String:
	const Ground := preload("res://game/weather_ground.gd")
	var hour := time.get_slice(":", 0).to_float()
	var night := 1.0 if hour >= 19.5 or hour < 5.5 else 0.0
	var out: PackedStringArray = []
	var state := Vector3.ZERO
	var chapter := 0
	for part in text.split(";", false):
		chapter += 1
		var level := part.get_slice(":", 0)
		var rate := float(preload("res://game/weather.gd").preset(level).rain)
		var minute := 0.0
		for item in part.get_slice(":", 1).split(",", false):
			var to := item.to_float()
			while minute < to - .001:
				state = Ground.step_point(state, rate, 5.0, night)
				minute += 5.0 / 60.0
			out.append("%d%s%03d:%.4f,%.4f,%.4f,%.3f,x,%s" % [chapter, level, int(to), state.x, state.y, state.z, rate, level])
	return ";".join(out)
