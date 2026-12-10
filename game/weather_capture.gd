extends Node
## Development only (docs/weather.md): pictures, frame sequences and A/B costs of the weather
## in a journey started by the development launcher. Added by game/weather_driver.gd when one
## of these is on the command line; does nothing otherwise.
##
##   --weather-capture=<folder>      once the launcher's start is ready (with --dev-shot, its
##                                   waiting for the scenery), save frames to the folder:
##   --weather-capture-after=<s>     seconds after ready before the first (default 3)
##   --weather-capture-frames=<n>    how many (default 1)
##   --weather-capture-every=<k>     every k-th frame (default 1)
##   --weather-capture-levels=<a,b>  each level in turn, the same frames of each, after
##                                   --weather-capture-settle=<s> (default 2)
##   --weather-strike=<s>            a lightning strike ahead of the camera s seconds into the
##                                   capture (--weather-strike-distance=<m>, default 2500)
##   --weather-ab=<a,b,...>          once ready: hold the railway, then each level in turn
##                                   (twice round) for 4 s, the last 3 s measured; prints
##                                   WEATHERAB lines (GPU and CPU render ms, draw calls,
##                                   primitives, the weather's main-thread µs), then quits
## Use --dev-shot with a long --dev-shot-after so the launcher waits for the scenery; the
## capture quits the game when it is done.
const Weather := preload("res://game/weather.gd")
var game
var driver
var _args := {}
var _ready_at := -1.0
var _frame := 0
var _saved := 0
var _struck := false
var _ab_levels: PackedStringArray = []
var _ab_index := 0
var _ab_began := 0.0
var _samples := []
var _results := {}
var _level_index := 0
var _level_began := -1.0

func _ready() -> void:
	name="WeatherCapture"
	process_mode=Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--weather-") and "=" in a:_args[a.get_slice("=",0).trim_prefix("--weather-")]=a.substr(a.find("=")+1)
	if _args.has("ab"):
		_ab_levels=str(_args.ab).split(",",false)
		var twice:=_ab_levels.duplicate();twice.append_array(_ab_levels)
		_ab_levels=twice
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	if _args.has("capture"):DirAccess.make_dir_recursive_absolute(str(_args.capture))

func _process(_delta: float) -> void:
	var now:=Time.get_ticks_msec()*.001
	if _ready_at<0.0:
		# The launcher's runner is added a moment after the journey is built: wait for it when
		# a picture was asked for (it holds the railway until the scenery is in).
		var runner=game.get_node_or_null("DevLaunch") if game!=null else null
		var asked:=Array(OS.get_cmdline_user_args()).any(func(a):return str(a).begins_with("--dev-shot="))
		var ready: bool=int(runner.get("_ready_at"))>=0 if runner!=null else not asked
		if not ready:return
		_ready_at=now
		if not _ab_levels.is_empty():
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps=0
		return
	if not _ab_levels.is_empty():
		_ab(now)
		return
	if not _args.has("capture"):return
	# --weather-capture-levels=light,medium,...: each level in turn (snapped, then settled for
	# --weather-capture-settle seconds), the same frames of each.
	var levels: PackedStringArray=str(_args.get("capture-levels","")).split(",",false)
	var t:=now-_ready_at-float(_args.get("capture-after","3"))
	if t<0.0:return
	if not levels.is_empty():
		if _level_index>=levels.size():
			print("WEATHERCAPTURE done: %d levels in %s" % [levels.size(),_args.capture])
			get_tree().quit(0)
			return
		if _level_began<0.0:
			_level_began=now;_saved=0;_frame=0;_struck=false
			driver.choose(levels[_level_index],driver.haze)
			driver.choice=Weather.canonical(levels[_level_index])
			driver.snap()
			return
		t=now-_level_began-float(_args.get("capture-settle","2"))
		if t<0.0:return
	if _args.has("strike") and not _struck and t>=float(_args.strike):
		_struck=true
		driver.lightning.force(Vector2.ZERO,float(_args.get("strike-distance","2500")),true)
	var every:=maxi(1,int(_args.get("capture-every","1")))
	_frame+=1
	if (_frame-1)%every!=0:return
	if _saved>=int(_args.get("capture-frames","1")):
		if not levels.is_empty():
			_level_index+=1;_level_began=-1.0
			return
		print("WEATHERCAPTURE done: %d pictures in %s" % [_saved,_args.capture])
		get_tree().quit(0)
		return
	var file:="%s/%s-%03d.png" % [_args.capture,WeatherStateName(),_saved]
	_saved+=1
	_save(file)

func WeatherStateName() -> String:
	return preload("res://game/weather_state.gd").level

func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	if preload("res://game/render_thread.gd").separate(): await get_tree().process_frame # back on the main thread (thread audit, 10 Dec 2026)
	get_viewport().get_texture().get_image().save_png(file)

func _ab(now: float) -> void:
	if game.get("paused")==false:game._set_paused(true)
	var level: String=_ab_levels[_ab_index]
	if _ab_began<=0.0:
		_ab_began=now;_samples=[]
		driver.choose(level,driver.haze)
		driver.choice=Weather.canonical(level)
		driver.snap()
		return
	if now-_ab_began>1.0:
		var rid:=get_viewport().get_viewport_rid()
		var cost: int=driver.cost_us
		if driver.rain_view!=null:cost+=int(driver.rain_view.cost_us)+int(driver.rain_view.spray.cost_us)+int(driver.rain_view.beams.cost_us)
		cost+=int(driver.lightning.cost_us)
		_samples.append([RenderingServer.viewport_get_measured_render_time_gpu(rid),RenderingServer.viewport_get_measured_render_time_cpu(rid),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),cost])
	if now-_ab_began<4.0:return
	var cols:=[]
	for k in 5:
		var values:=_samples.map(func(r):return float(r[k]))
		values.sort()
		cols.append(values[values.size()/2] if not values.is_empty() else 0.0)
	var gpu:=_samples.map(func(r):return float(r[0]));gpu.sort()
	var p95: float=gpu[int(gpu.size()*.95)] if not gpu.is_empty() else 0.0
	print("WEATHERAB %-9s gpu %.2f ms (p95 %.2f)  cpu %.2f ms  draws %d  primitives %d  weather main thread %d us  (%d frames, %s)" % [level,cols[0],p95,cols[1],int(cols[2]),int(cols[3]),int(cols[4]),_samples.size(),game.world.clock_text() if game.get("world")!=null else ""])
	_results[level+str(_ab_index)]=cols
	_ab_index+=1;_ab_began=0.0
	if _ab_index>=_ab_levels.size():
		print("WEATHERAB done")
		get_tree().quit(0)
