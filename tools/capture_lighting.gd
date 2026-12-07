extends SceneTree
## Lighting review: the same views at several clock hours, plus GPU time.
## Usage (windowed): <godot> --path . --script res://tools/capture_lighting.gd -- --output=res://.local/lighting/base [--hours=7.5,12,17.4,18.6,22] [--views=cab,lineside,platform,coach]
var game
var output:="res://.local/lighting/base"
var hours:=[7.5,12.0,17.4,18.55,22.0]
var views:=["cab","lineside","platform","coach","overview"]
var toggles:=[]
var report:={cases=[]}
var timing:=preload("res://game/render_telemetry.gd").new()

func _initialize() -> void:
	set_meta("route","kerala_coast");set_meta("traffic_seed",0);set_meta("legacy_kerala_traffic",true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
		if arg.begins_with("--hours="):hours=Array(arg.trim_prefix("--hours=").split(",")).map(func(h):return float(h))
		if arg.begins_with("--views="):views=Array(arg.trim_prefix("--views=").split(","))
		if arg in ["--no-sdfgi","--no-volfog","--no-ssil","--no-ssao","--no-glow"]:toggles.append(arg)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	call_deferred("run")

func settle() -> void:
	for i in 8:await process_frame
	var began:=Time.get_ticks_msec()
	while game.wv.loading or game.wv.has_pending_work() or not game.traffic_presentation.builds.pending.is_empty():
		await process_frame
		if Time.get_ticks_msec()-began>180000:return
	for i in 30:await process_frame

func platform_view() -> void:
	var station: Dictionary=game.world.stations[0]
	var road: String=station.platform_tracks[0]
	var face: Dictionary=station.platform_details[road]
	var s: float=game.world.graph.edges[road].length*.5+96
	var forward: Vector3=game.world.graph.tangent(road,s,1)
	var right:=forward.cross(Vector3.UP)
	var eye: Vector3=game.world.graph.position(road,s)+right*face.platform_side*(2.02+face.platform_width*.7)+Vector3.UP*2.91
	game.cam.enter_free(eye-game.wv.coordinate_origin,(-forward-right*face.platform_side*.14).normalized())
	game._set_cab_visuals(false);game.dispatcher.set_open(false)

func lineside_view() -> void:
	# Beside the leading coach, slightly raised, looking back along the train.
	var car: Node3D=game.tv.cars[0]
	var basis: Basis=car.global_transform.basis
	var eye: Vector3=car.global_position+basis.x*14.0+Vector3.UP*4.0-basis.z*18.0
	var target: Vector3=car.global_position+basis.z*25.0+Vector3.UP*1.5
	game.cam.enter_free(eye,(target-eye).normalized())
	game._set_cab_visuals(false);game.dispatcher.set_open(false)

func capture(label: String,hour: float) -> void:
	game.world.time=hour*3600-game.world.clock_start
	game.wv.update_environment(true)
	_toggles()
	await settle()
	_toggles()
	var gpu:=[]
	for i in 90:
		await process_frame
		gpu.append(timing.sample(root.get_viewport_rid()).x)
	gpu.sort()
	await RenderingServer.frame_post_draw
	var name:="%s-%05.2f" % [label,hour]
	root.get_texture().get_image().save_png(output+"/"+name+".png")
	report.cases.append({name=name,gpu_median_ms=gpu[gpu.size()/2]})
	print("LIGHTING ",name," gpu=",gpu[gpu.size()/2])

func _toggles() -> void:
	var env: Environment=game.wv.day_night.environment
	if "--no-sdfgi" in toggles:env.sdfgi_enabled=false
	if "--no-volfog" in toggles:env.volumetric_fog_enabled=false
	if "--no-ssil" in toggles:env.ssil_enabled=false
	if "--no-ssao" in toggles:env.ssao_enabled=false
	if "--no-glow" in toggles:env.glow_enabled=false

func run() -> void:
	root.size=Vector2i(1600,900)
	change_scene_to_file("res://game/main.tscn");await process_frame;await process_frame
	game=current_scene;game._set_paused(true)
	game.graphics_options.preset("High");game.graphics_options.set_option("vsync",false);game.graphics_options.set_option("fps",0);game.graphics_options.apply()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var env: Environment=game.wv.day_night.environment
	if "--no-sdfgi" in toggles:env.sdfgi_enabled=false
	if "--no-volfog" in toggles:env.volumetric_fog_enabled=false
	if "--no-ssil" in toggles:env.ssil_enabled=false
	if "--no-ssao" in toggles:env.ssao_enabled=false
	await settle()
	var fixture:=preload("res://game/traffic_benchmark.gd").new()
	fixture.setup(game)
	await settle()
	for view in views:
		for hour in hours:
			match view:
				"cab":fixture.set_view("pilot")
				"coach":fixture.set_view("passenger")
				"overview":fixture.set_view("overview")
				"platform":platform_view()
				"lineside":lineside_view()
			await capture(view,hour)
	timing.close()
	FileAccess.open(output+"/report.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	quit()
