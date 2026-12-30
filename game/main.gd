extends Node3D
## Southern corridor: rendering and controls consume the independent sim.

const SIMULATION_HZ := 30
const StepPacer := preload("res://game/step_pacer.gd")
const StartupTrace := preload("res://game/startup_trace.gd")
const StartScreen := preload("res://game/start_screen.gd") # draws a frame of the loading screen from inside _ready (docs/first-start.md)
const LoadLog := preload("res://game/journey_load_log.gd")
const ChaosWords := preload("res://game/disruption_chaos.gd")
const FirstLine := preload("res://sim/layouts/first_line.gd")
const Corridor := preload("res://sim/layouts/southern_corridor.gd")
const DispatchPlan := preload("res://sim/dispatch_plan.gd")
const WorldView := preload("res://game/world_view.gd")
const TrainMotion := preload("res://game/train_motion.gd")
const PortedView := preload("res://game/ported_train_view.gd")
const PortedStock := preload("res://sim/stock/ported_stock.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const Traffic := preload("res://sim/layouts/traffic_service.gd")
const CameraRig := preload("res://game/camera_rig.gd")
const Hud := preload("res://game/hud.gd")
const ScenarioBrief := preload("res://game/scenario_brief.gd")
const ControllerInput := preload("res://game/controller_input.gd")
const TrainAudio := preload("res://game/platform_audio.gd")
const Dispatcher := preload("res://game/dispatch_desk.gd")

const ServicePack := preload("res://sim/service_pack.gd")
const ServiceEditor := preload("res://game/service_editor.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
var geographic_drive := false
var geographic_listener
var _geographic_loading := false
var service_editor
var authored_pack := {}
var _service_error := ""

const HANDLE_RATE := 0.8   # handle travel per second while W/S held

var world: RailWorld
var train: Train
var wv
var tv
var cam
var hud
var audio
var dispatcher
var controller
var walker
var station_boards
var _drive_keys_armed := true
var performance_overlay
var sound_recorder
var train_views := {}
var train_motions := {}
var train_audio := {}
## A benchmark is measuring: losing focus does not pause it.
var benchmarking := false
var passenger_crowd
var traffic_presentation
var _journey_snapshot := {}
var _line_ahead := preload("res://game/line_ahead.gd").new()
var door_control = preload("res://game/door_control.gd").new(self) # the player's doors (docs/doors.md)
var reversal_prompt = preload("res://game/reversal_prompt.gd").new(self) # booked reversals (docs/reversing.md)
## Tied to `train` only while inside it (docs/on-foot.md). A platform or trackside start, or
## stepping off a train, unties; boarding any train or taking a cab ties again. Untied,
## `train` is only an anchor (game/on_foot.gd): nothing on screen or heard belongs to it.
var player_tied := true
var on_foot = preload("res://game/on_foot.gd").new(self)
var _journey_refresh := 0.0
var paused := false
var time_scale := 1
var _last_event := 0
var wap7_drive := false
var lhb_drive := false
var imported_fleet := ""
var traffic_drive := false
var _dispatch_tick := 0.0
var labels_enabled := false
var _desk_before_cab := false
var _desk_before_clean := false
var _paused_before_help := false
var _paused_before_progress := false
var _pending_action := ""
var _interior_view := false
var graphics_options := preload("res://game/graphics_options.gd").new()
var display_options := preload("res://game/display_options.gd").new()
var save_load
var audio_options := preload("res://game/audio_preferences.gd").new()
var audio_space := {}
var structure_audio
var audio_previous_eye := Vector3(INF,INF,INF)
var journey_tools
var interior_sound
var time_skip
var passenger_bookmark
var _resume: Dictionary = {}
var _prepared: Dictionary = {}
var _prepared_id := ""
var _prepared_time := -1.0
var _prepared_passenger := false
## A journey begun in the depot (game/launch.gd): Restart begins it there again.
var _prepared_depot := false
var _returning_menu := false
var profiling := false
var frame_costs := {}
var simulation_ms := 0.0
## Stepping while the frame is drawn (see `_step_loop`).
## Not with the renderer on its own thread: the draw signals then come from the render
## thread and the main thread does not wait in the draw, so a step started there ran
## beside the next frame's game code (R102: crashes, most at x16). The step then runs
## on the main thread, which has the time: it no longer waits for the GPU.
var step_in_draw := "--step-on-main" not in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless" and not preload("res://game/render_thread.gd").separate()
var step_ms := 0.0        # the last step, on its own thread
var _step_parts_over := float(OS.get_environment("TRAIN_GAME_STEP_PARTS"))
var step_wait_ms := 0.0   # how long the main thread then had to wait for it
var step_count := 0
var step_ms_total := 0.0
var step_wait_ms_total := 0.0
var _step_thread := Thread.new()
var _step_wake := Semaphore.new()
var _step_done := Semaphore.new()
var _step_running := false
var _step_quit := false
var _step_due: Array = []
var _step_due_frame := -1
var _step_work: Array = []
var _step_ticking: Array = []
## Fast-forward keeps the picture smooth: a frame advances the railway only as far as
## its step budget allows, and on a busy railway the clock runs slower than asked
## (game/step_pacer.gd). `achieved()` / `shown_rate()` give the speed reached.
var step_pacer := StepPacer.new()
var _step_budget_ms := INF   # how long the step on its thread may run (step_pacer)
var _step_advanced := 0.0    # railway seconds that step advanced
var _simulation_frame := -1
## The project's catch-up limit (engine default 8), which paced fast-forward lowers.
var _project_ticks := int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame",8))
const RIDE_RANGE := 120.0
var _standing_state := {}
var _standing_time := {}
var journey_diagnostics:=preload("res://game/journey_diagnostics.gd").new()
var hang_watch:=preload("res://game/hang_watchdog.gd").new()


func _ready() -> void:
	StartupTrace.mark("engine start and scene load")
	preload("res://game/passenger_people.gd").begin() # (begun at Home already, but for a start without it)
	StartScreen.beat("Setting out the railway",.08)
	# Small things, track parts and trains do not feed SDFGI (game/gi_participation.gd).
	# `--gi-all` keeps the old behaviour for comparison.
	if "--gi-all" not in OS.get_cmdline_user_args():preload("res://game/gi_participation.gd").install(get_tree())
	# From the command line, or asked for on the Home screen.
	var benchmark_asked: bool=get_tree().has_meta("benchmark_request")
	var benchmark:="--benchmark" in OS.get_cmdline_user_args() or benchmark_asked
	profiling=benchmark
	if benchmark:
		get_tree().set_meta("traffic_seed",0)
		get_tree().set_meta("benchmark",true)
		# The benchmark measures inside the shipped operating day.
		# `--benchmark-save=5` measures a saved journey as the player left it.
		var saved:=""
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--benchmark-save="):saved=argument.trim_prefix("--benchmark-save=")
		var journey: Dictionary=preload("res://game/performance_benchmark.gd").saved_journey(saved) if not saved.is_empty() else {}
		if not journey.is_empty():
			get_tree().set_meta("resume_session",journey)
			get_tree().set_meta("benchmark_save",saved)
		else:
			var day_start: Dictionary=preload("res://game/performance_benchmark.gd").prepared_day_start()
			if not day_start.is_empty():
				get_tree().set_meta("prepared_start",day_start)
				get_tree().set_meta("benchmark_day",true)
	StartupTrace.mark("prepared day (benchmark only)")
	if "--script" not in OS.get_cmdline_args() and not benchmark:
		display_options.restore()
		graphics_options.restore()
	# Reproducible benchmarks default to High; opt in to saved preferences explicitly.
	# A benchmark reads the player's preferences but never rewrites them.
	if benchmark and ("--benchmark-saved-graphics" in OS.get_cmdline_user_args() or benchmark_asked):graphics_options.restore(false)
	# The development launcher's `--dev-graphics=Epic` and `--dev-weather=monsoon`: this run only (game/dev_launch.gd).
	if not benchmark:preload("res://game/dev_launch.gd").graphics(graphics_options,get_tree().get_meta("dev_launch",{}))
	# Development: `--graphics-override=msaa=1,taa=true,scale=0.75` changes this run's
	# preferences on top of the saved or High ones, without saving them.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--graphics-override="):
			for pair in argument.trim_prefix("--graphics-override=").split(",",false):
				var kv:=pair.split("=")
				if kv.size()==2 and graphics_options.OPTIONS.has(kv[0]):
					var value: Variant=str_to_var(kv[1])
					if value==null:value=kv[1]
					if typeof(graphics_options.OPTIONS[kv[0]].default)==TYPE_FLOAT and typeof(value)==TYPE_INT:value=float(value)
					if not graphics_options.set_option(kv[0],value):push_warning("graphics override refused: "+pair)
	graphics_options.game=self
	# Custom railway interpolation needs a clock without physics-jitter correction.
	Engine.physics_jitter_fix = 0.0
	# The railway is stepped SIMULATION_HZ times a second, not at the engine's 60.
	# A step costs about 5 ms on the main thread however short it is, and train
	# positions are drawn interpolated between steps (train_motion.gd), so 60 steps
	# a second bought nothing visible: on the user's slot 5 save at 4K, 60 steps gave
	# 26.7 ms a frame (37 fps), 30 steps 23.9 ms (42 fps), 20 steps 20.9 ms median
	# but uneven. A 1/30 s step is finer than the 0.05 s slice the day is audited at.
	# `--simulation-hz=60` restores the old rate for comparison.
	Engine.physics_ticks_per_second=SIMULATION_HZ
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--simulation-hz="):Engine.physics_ticks_per_second=clampi(int(argument.trim_prefix("--simulation-hz=")),20,120)
	# Fast-forward is paced whenever frames are drawn (game/step_pacer.gd). `--step-pacing`
	# paces without a display too (tools), `--no-step-pacing` steps as before, for comparison.
	step_pacer.enabled="--no-step-pacing" not in OS.get_cmdline_user_args() and (DisplayServer.get_name()!="headless" or "--step-pacing" in OS.get_cmdline_user_args())
	AudioServer.playback_speed_scale=1.0
	_resume=get_tree().get_meta("resume_session",{})
	_prepared=get_tree().get_meta("prepared_start",{})
	if not _prepared.is_empty():
		get_tree().remove_meta("prepared_start")
		_prepared_id=_prepared.service if _prepared.get("mode","departure")=="departure" else ""
		_prepared_passenger=_prepared.get("passenger_start",false)==true
		_prepared_depot=_prepared.get("depot_start",false)==true
		if _prepared.has("timeline"):_prepared_time=_prepared.world.clock_seconds()
		get_tree().set_meta("route","kerala_coast")
		get_tree().set_meta("timetable_id",_prepared.get("timetable_id","round_the_clock"))
	if not _resume.is_empty():
		get_tree().remove_meta("resume_session")
		_prepared_id=_resume.session.get("prepared_service","")
		_prepared_time=_resume.session.get("prepared_time",-1.0)
		_prepared_passenger=_resume.session.get("prepared_passenger",false)==true
		preload("res://game/save_load.gd").prepare_metadata(get_tree(),_resume.session)
	var default_route:="kerala_coast"
	if get_tree().get_meta("small_test_layout",false) or not str(get_tree().get_meta("imported_fleet","")).is_empty() or Array(OS.get_cmdline_user_args()).any(func(a):return a.begins_with("--fleet=") or a in ["--wap7","--lhb","--memu"]):default_route="southern_corridor"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--route="):default_route=argument.trim_prefix("--route=")
	geographic_drive = get_tree().get_meta("route",default_route)=="kerala_coast"
	if geographic_drive: get_tree().set_meta("route","kerala_coast")
	imported_fleet = get_tree().get_meta("imported_fleet", "")
	if not get_tree().has_meta("imported_fleet"):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--fleet=") and arg.trim_prefix("--fleet=") in PortedStock.CHOICES:
				imported_fleet = arg.trim_prefix("--fleet=")
			elif arg == "--wap7": imported_fleet = "icf"
			elif arg == "--lhb": imported_fleet = "lhb"
	wap7_drive = get_tree().get_meta("wap7_drive", "--wap7" in OS.get_cmdline_user_args())
	lhb_drive = get_tree().get_meta("lhb_drive", "--lhb" in OS.get_cmdline_user_args())
	var has_saved_scenario := get_tree().has_meta("imported_fleet") or get_tree().has_meta("wap7_drive") or get_tree().has_meta("lhb_drive")
	# Fresh launches assign one of six services; explicit scenarios still win.
	traffic_drive = get_tree().get_meta("traffic_drive", not has_saved_scenario and "--memu" not in OS.get_cmdline_user_args() and not get_tree().get_meta("small_test_layout", false))
	if not imported_fleet.is_empty() or wap7_drive or lhb_drive:
		traffic_drive = false
	if not imported_fleet.is_empty():
		wap7_drive = false
		lhb_drive = false
	var layout = FirstLine if get_tree().get_meta("small_test_layout", false) else Corridor
	var authored = get_tree().get_meta("service_pack", {})
	if not authored.is_empty() and _resume.is_empty():
		var expected_layout := "kerala_coast" if geographic_drive else ("first_line" if get_tree().get_meta("small_test_layout",false) else "southern_corridor")
		var result := ServicePack.build(authored, expected_layout)
		if result.ok:
			authored_pack = result.data
			world = result.world
			traffic_drive = true
			imported_fleet = ""
			wap7_drive = false
			lhb_drive = false
		else:
			_service_error = result.reason
			get_tree().remove_meta("service_pack")
	if not _prepared.is_empty():
		world=_prepared.world;traffic_drive=true;imported_fleet="";wap7_drive=false;lhb_drive=false
	elif not _resume.is_empty():
		world=_resume.world
		preload("res://sim/world_snapshot.gd").apply(self,_resume.session,preload("res://game/save_load.gd").FLAGS)
	elif not authored_pack.is_empty():
		pass
	elif geographic_drive:
		# Historical source fixtures keep the original built-in traffic.
		world = Kerala.build_traffic(not get_tree().get_meta("legacy_kerala_traffic",false))
		traffic_drive = true
		imported_fleet = ""
		wap7_drive = false
		lhb_drive = false
	elif traffic_drive:
		world = Traffic.build()
	elif not imported_fleet.is_empty():
		world = PortedFleet.build(imported_fleet)
	else:
		world = layout.build_lhb() if lhb_drive else (layout.build_wap7() if wap7_drive else layout.build_dispatch())
	for service in world.trains.values():
		if not service.stock_kind.begins_with("ported:"):
			PortedStock.configure(service,"lhb")
			world.place_train(service,service.path[0].edge,service.head_s,service.path[0].dir)
	StartupTrace.mark("railway built or restored")
	if geographic_drive:preload("res://game/regional_warmup.gd").start() # the new lines' scenery data, read on a pool thread meanwhile (docs/regional-loading.md)
	# Build the simulation's cold starts now, behind the loading screen, not in the
	# first steps of play (game/simulation_warmup.gd; identical results).
	if geographic_drive:
		var warmed: Dictionary=preload("res://game/simulation_warmup.gd").warm(world)
		print("Simulation warmed: ",warmed);LoadLog.mark("simulation warm-up: "+str(warmed))
	StartupTrace.mark("simulation warmed")
	train = world.trains.values()[0]
	if not _prepared.is_empty():
		train=world.trains[_prepared.service]
	elif not _resume.is_empty():
		train=world.trains[_resume.session.player]
	elif not authored_pack.is_empty():
		var chosen: String = get_tree().get_meta("player_service",train.id)
		train = world.trains.get(chosen,train)
	elif traffic_drive:
		var seed_value: int = get_tree().get_meta("traffic_seed", 0 if geographic_drive else randi())
		get_tree().set_meta("traffic_seed", seed_value)
		get_tree().set_meta("traffic_drive", true)
		train = world.active_trains()[posmod(seed_value,world.active_trains().size())] if geographic_drive else world.trains[Traffic.selected_service(seed_value)]
	StartupTrace.mark("services, fleet and options")
	StartScreen.beat("Reading the map",.17)
	wv = preload("res://game/geographic_world.gd").new() if geographic_drive else WorldView.new()
	if geographic_drive: wv.selected_train = train.id
	wv.graphics_options=graphics_options
	# The rail-joint layout of the whole railway (train sound) is pure calculation:
	# worked out on a thread while the scenery is set up. It took 1.6 s here.
	var contacts:=Thread.new()
	if geographic_drive:contacts.start(func():return preload("res://game/track_contacts.gd").new(world.graph))
	wv.build(world, self)
	StartupTrace.mark("scenery set up")
	StartScreen.beat("Building your train",.88)
	# The glyphs the lineside and station labels need, drawn now (font_warmup.gd).
	if geographic_drive and DisplayServer.get_name()!="headless":
		var Glyphs:=preload("res://game/font_warmup.gd")
		var drawn: Dictionary=Glyphs.warm(Glyphs.station_texts(world.stations))
		print("Label glyphs drawn: ",drawn);LoadLog.mark("label glyphs: "+str(drawn))
		StartupTrace.mark("label glyphs")
	traffic_presentation=preload("res://game/traffic_presentation.gd").new()
	traffic_presentation.game=self
	for t in world.trains.values():
		var motion := TrainMotion.new(t, world.graph)
		if geographic_drive: motion.coordinate_origin = wv.coordinate_origin
		train_motions[t.id] = motion
		if not geographic_drive or t.id==train.id: traffic_presentation.ensure_view(t.id)
	tv = train_views[train.id]
	StartupTrace.mark("train models")
	StartScreen.beat("Taking your place",1.0)
	StartScreen.done()
	cam = CameraRig.new()
	if geographic_drive: cam.ground_height = wv.terrain_height
	cam.cab_transform = tv.cab_transform
	cam.head_out_transform = tv.head_out_transform
	cam.follow_point = tv.overview_position
	if _has_passengers():
		cam.passenger_transform = tv.passenger_transform
	if wap7_drive or lhb_drive:
		cam.distance = 420.0 if lhb_drive else 34.0
		cam.cab_fov = 76.0
		cam.cab_yaw_limit = PI
	if train.stock_kind.begins_with("ported:"):
		cam.distance = maxf(38.0, train.length * .85)
		cam.cab_fov = 76.0
		cam.cab_yaw_limit = PI
	add_child(cam)
	cam.make_current()
	if geographic_drive:
		geographic_listener = preload("res://game/geographic_audio_listener.gd").new()
		add_child(geographic_listener)
		geographic_listener.source_camera = cam
		geographic_listener.coordinate_origin = wv.coordinate_origin
		geographic_listener.sync(cam,wv.coordinate_origin)
		cam.far = CameraRig.Budget.VIEW_DISTANCE
	if contacts.is_started():traffic_presentation.shared_contacts=contacts.wait_to_finish()
	for id in train_views: traffic_presentation.ensure_audio(id)
	audio = train_audio[train.id]
	# Your train's clack routes are built now, not in the first frame of play (game/platform_audio.gd).
	if audio.has_method("prepare_routes"):audio.prepare_routes()
	# Rail-joint markers: yellow bars that flash red whenever an axle hits them (J toggles).
	wv.build_joints(TrainAudio.JOINT_SPACING, TrainAudio.JOINT_OFFSET)
	wv.set_joints_visible(false)

	StartupTrace.mark("camera, listener, rail joints")
	hud = Hud.new()
	hud.graphics_options=graphics_options
	add_child(hud)
	hud.action_requested.connect(_ui_action)
	StartupTrace.mark("HUD")
	dispatcher = Dispatcher.new()
	add_child(dispatcher)
	dispatcher.selected_train = train.id
	dispatcher.auto_dispatch = world.dispatcher().enabled if not _resume.is_empty() else traffic_drive
	dispatcher.setup(world,not _resume.is_empty() or not _prepared.is_empty())
	dispatcher.hold_arrivals=world.dispatcher().hold_maruthur
	dispatcher.services_requested.connect(_open_services)
	dispatcher.train_selected.connect(_select_train)
	dispatcher.view_train_requested.connect(_view_train_only)
	dispatcher.service_deleted.connect(_on_service_deleted)
	StartupTrace.mark("dispatcher desk")
	dispatcher.open_changed.connect(func(value): hud.set_desk_open(value))
	if _resume.is_empty() and (_prepared.is_empty() or (_prepared.get("mode","departure")=="departure" and not _prepared.get("passenger_start",false))):
		world.dispatcher().manual_service=train.id if traffic_drive else ""
	dispatcher.station_view_requested.connect(_visit_station)
	dispatcher.driver_locked=_passenger_seated
	dispatcher.drive_requested.connect(_enter_cab)
	dispatcher.pause_requested.connect(_toggle_pause)
	dispatcher.restart_requested.connect(func(): _request_action("restart"))
	dispatcher.scenario_requested.connect(func(): _request_action("wap7"))
	dispatcher.lhb_requested.connect(func(): _request_action("lhb"))
	dispatcher.result_message.connect(_report)
	dispatcher.set_open(false)
	wv.set_labels_visible(false)
	# Window close follows the same in-game confirmation as Quit.
	get_tree().auto_accept_quit = false
	if not _resume.is_empty():
		pass # Restored controls, authority and timetable must not be initialized again.
	elif not _prepared.is_empty():
		if _prepared.get("mode","departure")=="departure" and not _prepared.get("passenger_start",false):_enter_cab();train.controller=-1.0
		elif _prepared.get("mode","departure")=="ride":_pilot_camera()
	elif traffic_drive:
		_enter_cab()
		train.controller = -1.0
		DispatchPlan.update(world, false, train.id)
		_hint("YOUR SERVICE: " + train.id + " · " + train.service_name + " · F1 scenario briefing · A AI driver", "YOUR SERVICE: " + train.id + " · " + train.service_name)
	elif not imported_fleet.is_empty():
		_enter_cab()
		_hint(PortedStock.LABELS[imported_fleet] + " · F9 fleet · Tab exterior · V passengers · F1 controls", PortedStock.LABELS[imported_fleet])
	elif lhb_drive:
		_enter_cab()
		_hint("WAP-7 + LHB · W power / S brake · V passenger · Tab exterior · F1 controls")
	elif wap7_drive:
		_enter_cab()
		_hint("WAP-7 30306 · W power / S brake · Tab exterior · C onward routes · F2 MEMU services")
	else:
		_enter_cab()
		_hint("D opens dispatch · AUTO DISPATCH runs services · Tab exterior · F1 controls")
	StartupTrace.mark("controls and first view")
	walker=preload("res://game/train_walk.gd").new()
	walker.game=self
	add_child(walker)
	cam.walking_transform=walker.camera_transform
	# The working desk of the cab you are in: needles, handles, lamps, screens (docs/cabs/system.md).
	var cab_works=preload("res://game/cab/works.gd").new();cab_works.game=self;add_child(cab_works)
	station_boards=preload("res://game/station_boards.gd").new()
	station_boards.game=self
	add_child(station_boards)
	var announcer=preload("res://game/station_announcer.gd").new();announcer.name="StationAnnouncer";announcer.game=self;add_child(announcer)
	controller = ControllerInput.new()
	controller.game = self
	add_child(controller)
	performance_overlay=preload("res://game/performance_overlay.gd").new()
	performance_overlay.game=self
	add_child(performance_overlay)
	sound_recorder=preload("res://game/sound_recorder.gd").new()
	sound_recorder.game=self
	add_child(sound_recorder)
	# Rain, thunder, wind gusts, wipers and wet wheels by the weather (docs/weather-sounds.md).
	var weather_audio=preload("res://game/weather_audio.gd").new();weather_audio.name="WeatherAudio";weather_audio.game=self;add_child(weather_audio)
	# Bridges, level crossings, road bridges overhead, walls (docs/structure-sounds.md).
	structure_audio=preload("res://game/structure_audio.gd").new();structure_audio.name="StructureAudio";structure_audio.game=self;add_child(structure_audio)
	# Vendors, crowds, crossings' bells, birds, fellow passengers (docs/life-sound.md); off: TRAIN_GAME_NO_LIFE_SOUND.
	if preload("res://game/life_sound.gd").enabled:var life_sound=preload("res://game/life_sound.gd").new();life_sound.name="LifeSound";life_sound.game=self;add_child(life_sound)
	# Rain on the windscreen and coach windows, the wipers (Z; pad R3 + RB/LB) (docs/windshield-rain.md).
	var windshield=preload("res://game/windshield_rain.gd").new();windshield.game=self;add_child(windshield)
	# Development console: ` shows the weather, glass, train, camera and frame as they are now; \ freezes the game with no menu (game/debug_console.gd).
	var console=preload("res://game/debug_console.gd").new();console.game=self;add_child(console)
	StartupTrace.mark("walker, boards, controller")
	passenger_crowd=preload("res://game/passenger_crowd.gd").new()
	add_child(passenger_crowd)
	passenger_crowd.setup(self)
	# Brake sparks and pantograph arcs on the trains near the camera (docs/night-effects.md).
	var train_effects=preload("res://game/train_effects.gd").new();train_effects.game=self;add_child(train_effects)
	graphics_options.apply()
	if not _service_error.is_empty(): hud.toast("Service file could not start: "+_service_error,true)
	save_load=preload("res://game/save_load.gd").new(self)
	journey_tools=preload("res://game/journey_tools.gd").new();journey_tools.game=self;add_child(journey_tools)
	# TRAIN_GAME_FRAME_TRACE=<csv>: a row per frame for tracing stutters (game/frame_trace.gd).
	# The game picks with its own ray on a click (_pick, intersect_ray). The viewport's
	# automatic object picking ray-cast the mouse every physics tick, and after a chunk
	# added collision objects that cast waited for the broadphase to rebuild: 10-14 ms
	# physics ticks as scenery streamed in (4 Dec 2026). Nothing uses its input events.
	get_viewport().physics_object_picking=false
	if not preload("res://game/frame_trace.gd").path().is_empty():
		var trace=preload("res://game/frame_trace.gd").new();trace.game=self;add_child(trace)
	interior_sound=preload("res://game/interior_audio.gd").new();interior_sound.game=self;add_child(interior_sound)
	passenger_bookmark=preload("res://game/passenger_bookmark.gd").new(self)
	StartupTrace.mark("crowd, graphics, saves, sound")
	time_skip=preload("res://game/time_skip.gd").new()
	time_skip.game=self
	add_child(time_skip)
	if not _resume.is_empty():
		save_load.restore_view(_resume.session)
		_resume.clear()
	if not _prepared.is_empty():
		if _prepared.get("mode","")=="station":_prepared_platform(_prepared.spot)
		if _prepared.get("mode","")=="track":_trackside(_prepared.spot)
		if _prepared.get("passenger_start",false):_start_as_passenger()
		var message: String="YOUR SERVICE: "+train.id if _prepared.get("mode","departure")=="departure" else ("AI driving · "+train.id if _prepared.mode=="ride" else "ON FOOT: "+str(_prepared.spot.station)+(" platform %d" % on_foot.place().platform if on_foot.place().platform>0 else "")+" · on no train · board any standing train at a door")
		if _prepared.get("mode","")=="track":message="BESIDE THE TRACK"+(" near "+str(_prepared.spot.station) if not str(_prepared.spot.station).is_empty() else "")+" · free camera · right-drag looks, left-drag moves (Shift: up and down) · controller: sticks, RT/LT speed"
		if _prepared.get("passenger_start",false):message="PASSENGER · "+train.id+" · AI driving"
		if _prepared.get("depot_start",false):message+=" · in the depot: wait for the exit signal"
		_prepared.clear();_set_paused(true);_drive_keys_armed=false;controller.neutralize()
		hud.show_modal("pause",labels_enabled)
		LoadLog.mark("pause screen made (behind the loading screen): "+message+" · "+world.clock_text())
		hud.toast(message+" · "+world.clock_text()+" · Resume when ready")
	StartupTrace.mark("time skip and view restore")
	LoadLog.mark("journey scene set up: %d trains on the railway, yours %s; scenery sections now build" % [world.trains.size(),train.id])
	StartScreen.tell.call_deferred(self) # the close button, or another window, during the set-up
	_step_start()
	# Started by the development launcher (game/dev_launch.gd): its view, driver and speed.
	if get_tree().has_meta("dev_launch"):
		add_child(preload("res://game/dev_launch.gd").runner(self,get_tree().get_meta("dev_launch")));get_tree().remove_meta("dev_launch")
	if benchmark:
		benchmarking=true
		var runner:=preload("res://game/performance_benchmark.gd").new()
		add_child(runner)
		runner.run.call_deferred(self)
		# The stall recorder runs in benchmarks too, from source as well (an editor build
		# has the "editor" feature): a 1.8 s frame there must say where it was.
		hang_watch.start({build=preload("res://game/build_version.gd").current(),started=Time.get_datetime_string_from_system(),benchmark=true})
	elif not OS.has_feature("editor"):
		journey_diagnostics.start({build=preload("res://game/build_version.gd").current(),
			engine=Engine.get_version_info().string,adapter=RenderingServer.get_video_adapter_name(),
			render_thread=ProjectSettings.get_setting("rendering/driver/threads/thread_model",1),
			started=Time.get_datetime_string_from_system(),graphics=graphics_options.values})
		hang_watch.start({build=preload("res://game/build_version.gd").current(),started=Time.get_datetime_string_from_system()})
		if geographic_drive:wv.hang_watch=hang_watch
	if geographic_drive:wv.curtain_up()


func _exit_tree() -> void:
	_step_stop()
	Engine.max_physics_steps_per_frame=_project_ticks
	if journey_tools!=null:journey_tools.close()
	journey_diagnostics.close()
	hang_watch.close()

func _start_as_passenger() -> void:
	# View selection after all controllers/bookmarks exist. Preserve baseline AI.
	train.automatic=true
	if not _has_passengers():_pilot_camera();return
	var coaches: Array=tv.passenger_coaches()
	if coaches.is_empty():_pilot_camera();return
	var seat:=preload("res://game/coach_directory.gd").empty_seat(tv,train,coaches[0])
	tv.passenger_coach=seat.get("car",coaches[0]);tv.passenger_seat_index=seat.get("seat",-1);tv.passenger_seat=not seat.is_empty()
	cam._look=Vector2.ZERO;_enter_passenger();passenger_bookmark.remember()
	cam._blend=1;cam._follow_anchor_valid=false;cam.global_transform=cam._target()


## A start beside the track picked on the map (Explore by time, game/trackside_start.gd):
## the free camera standing 2 m from the track at eye height, every train with the AI.
## `untie`: false keeps the tie (the development launcher's free camera over a train).
func _trackside(spot: Dictionary, untie: bool = true) -> void:
	if walker!=null:walker.stop()
	train.automatic=true
	_set_cab_visuals(false)
	var origin: Vector3=wv.coordinate_origin if geographic_drive else Vector3.ZERO
	cam.enter_free(spot.eye-origin,spot.forward)
	traffic_presentation.followed_service=""
	dispatcher.set_open(false)
	wv.set_labels_visible(false)
	audio.reset_positions()
	if untie:_untie()

## On foot on a platform, tied to no train (docs/on-foot.md): Explore by time's platform
## start, returning on foot from the free camera, an untied save. `spot`: {road, point,
## forward} and optionally `side` (the platform face).
func _prepared_platform(spot: Dictionary) -> void:
	# Enter the same bounded pedestrian mode used when alighting from a train.
	_set_cab_visuals(false)
	walker.car=0;walker.nav=walker.navigation(0);walker._train_id=train.id
	walker.position=Vector2.ZERO;walker.eye_height=1.58;walker.active=true
	var Surface:=preload("res://game/platform_navigation.gd")
	var surface=Surface.new(world,spot.road,int(spot.get("side",0)))
	if surface.edge.is_empty():surface=Surface.new(world,spot.road)
	walker.platform.surface=surface
	walker.platform.position=spot.point;walker.platform.outside=true
	tv.walk_car=-1;tv._apply_glass();tv._interior_light.visible=false
	cam.set_meta("on_platform",true);cam.set_mode(CameraRig.Mode.WALKING)
	cam._look=Vector2(atan2(-spot.forward.x,-spot.forward.z),0)
	cam._blend=1;cam.global_transform=cam._target();cam._follow_anchor_valid=false
	audio.set_interior(false);audio.reset_positions();walker.neutralize()
	_untie()

## Not on any train (docs/on-foot.md): `train` stays as the anchor, AI-driven and hidden
## from the HUD; every train is the AI's. The view is the caller's.
func _untie() -> void:
	player_tied=false
	train.automatic=true
	world.dispatcher().manual_service=""
	if tv!=null:
		tv.set_cab_view(false)
		if _has_passengers():tv.set_passenger_view(false)
	if audio!=null:audio.set_interior(false)
	if dispatcher!=null:dispatcher.untied=true
	_journey_snapshot={}
	_drive_keys_armed=false
	if controller!=null:controller.neutralize()
	on_foot.info={}

## Inside a train again: a passenger after boarding, or its driver.
func _tie() -> void:
	player_tied=true
	if dispatcher!=null:dispatcher.untied=false
	_journey_refresh=0

## The session's train becomes `id`: views, sound and camera anchors follow it. Who drives
## and what the player sees are left to the caller (`_select_train`, `_board_train`, the
## untied anchor in game/on_foot.gd).
func _adopt_train(id: String) -> void:
	if id==train.id or not world.trains.has(id):return
	traffic_presentation.ensure_view(id)
	traffic_presentation.ensure_audio(id)
	_journey_refresh=0
	tv.set_cab_view(false)
	if _has_passengers(): tv.set_passenger_view(false)
	tv.walk_car=-1
	if traffic_drive and not train.service_complete: train.automatic = true
	train = world.trains[id]
	tv = train_views[id]
	audio = train_audio[id]
	if audio.has_method("prepare_routes"):audio.prepare_routes()
	cam.cab_transform = tv.cab_transform
	cam.head_out_transform = tv.head_out_transform
	if traffic_presentation.followed_service.is_empty():cam.follow_point = tv.overview_position
	cam.passenger_transform = tv.passenger_transform if _has_passengers() else Callable()
	if train.stock_kind.begins_with("ported:"):
		cam.distance = maxf(38.0, train.length * .85)
		cam.cab_fov = 76.0
		cam.cab_yaw_limit = PI
	dispatcher.selected_train = id
	if geographic_drive: wv.selected_train = id
	for sound in train_audio.values():
		sound.listener_owner = audio
		sound.reset_positions()

## Boarded `id` at a platform door (game/platform_walk.gd): its passenger, AI driving.
func _board_train(id: String) -> void:
	var other: bool=id!=train.id
	if other:_adopt_train(id)
	_tie()
	train.automatic=true
	world.dispatcher().manual_service=""
	hud.toast("Aboard %s%s · AI driving · %s a seat to sit" % [train.id,", terminated here" if train.service_complete else " to "+str(train.journey.get("destination",train.destination)),"A at" if hud.controller_active else "click"])

## The train the player is in, or "" when tied to none.
func own_train_id() -> String:
	return train.id if player_tied and train!=null else ""


var _boundary_notice_for:=""

## Movement is interpolated between simulation steps only for trains that are
## drawn or being assembled, and the player's own. Every other train's motion
## catches up when it is next asked (train_motion.gd `_sync_external_change`).
## Each step used to copy the path of all 256 trains twice: on the slot 5 save a
## step fell from 5.7 ms to 3.1 ms with this (1 Dec 2026).
func _ticking_motions() -> Array:
	var result:=[]
	for id in train_views:
		if train_motions.has(id):result.append(train_motions[id])
	if traffic_presentation!=null:
		for id in traffic_presentation.builds.pending:
			if not train_views.has(id) and train_motions.has(id):result.append(train_motions[id])
	if train!=null and not train_views.has(train.id) and train_motions.has(train.id):result.append(train_motions[train.id])
	return result

func _physics_process(delta: float) -> void:
	var physics_began:=Time.get_ticks_usec() if profiling else 0
	if profiling and not frame_costs.has("physics_main_start"):frame_costs.physics_main_start=physics_began
	_physics_tick(delta)
	if profiling:
		frame_costs.physics_main=float(frame_costs.get("physics_main",0.0))+(Time.get_ticks_usec()-physics_began)*.001
		frame_costs.physics_main_end=Time.get_ticks_usec()

func _physics_tick(delta: float) -> void:
	hang_watch.at("physics")
	# On the main thread a frame's step is the sum of its ticks' steps.
	if not step_in_draw and _simulation_frame!=Engine.get_process_frames():
		simulation_ms=0.0;_simulation_frame=Engine.get_process_frames()
	var settling:=Time.get_ticks_usec() if profiling else 0
	_settle_step()
	# Frame trace: the step taken up (or run late) in this tick (game/frame_trace.gd).
	if profiling:frame_costs.settle=float(frame_costs.get("settle",0.0))+(Time.get_ticks_usec()-settling)*.001
	# While fast-forward is paced a slow frame is not followed by a pile of catch-up
	# ticks, whose time would be cut anyway (game/step_pacer.gd MAX_TICKS).
	var ticks: int=step_pacer.ticks_per_frame(time_scale,_project_ticks)
	if Engine.max_physics_steps_per_frame!=ticks:Engine.max_physics_steps_per_frame=ticks
	if time_scale>1:step_pacer.ticks+=1
	if paused:
		if time_scale>1:step_pacer.paused_ticks+=1
		return
	if geographic_drive and wv.loading:
		step_pacer.held(delta*time_scale,time_scale)
		return
	var began:=Time.get_ticks_usec() if profiling else 0
	var dir := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir -= 1.0
	if not _drive_keys_armed:
		if not Input.is_physical_key_pressed(KEY_W) and not Input.is_physical_key_pressed(KEY_S) and not Input.is_physical_key_pressed(KEY_UP) and not Input.is_physical_key_pressed(KEY_DOWN): _drive_keys_armed=true
		dir=0.0
	# The mixer's live preview runs the railway under its arrow keys: they are not the handle.
	if walker!=null and walker.active or hud.modal=="sound_mix": dir=0.0
	var pad_target: float=controller.drive_handle(train.controller,HANDLE_RATE*delta) if controller!=null else train.controller
	if dispatcher._root.visible or (walker!=null and walker.active): pad_target=train.controller
	var pad_intent: float=controller.drive_input() if controller!=null else 0.0
	if _passenger_seated():train.automatic=true
	if dispatcher._root.visible or (walker!=null and walker.active) or train.lifecycle!="active" or _passenger_seated(): dir=0.0;pad_intent=0.0
	if not player_tied:
		# On no train there is nothing to drive: the anchor stays the AI's (docs/on-foot.md).
		if (dir!=0.0 or pad_intent!=0.0 or (controller!=null and controller.drive_wanted())) and hud.modal.is_empty() and not dispatcher._root.visible:on_foot.drive_attempt()
		dir=0.0;pad_intent=0.0;pad_target=train.controller
	if dir!=0.0 or pad_intent!=0.0:
		var key_target:=clampf(train.controller+dir*HANDLE_RATE*delta,-1,1)
		train.automatic=false
		# The strongest brake request wins across keyboard and controller.
		train.controller=minf(key_target,pad_target) if dir<0 or pad_target<train.controller else maxf(key_target,pad_target)
	if traffic_drive and not train.automatic:world.dispatcher().manual_service=train.id
	door_control.update()
	reversal_prompt.update(delta)
	# delta x speed, less what this frame can no longer afford when fast-forwarding.
	var amount: float=step_pacer.grant(delta*time_scale,time_scale,Engine.get_process_frames())
	var left: float=step_pacer.step_ms_left()
	var spent: bool=time_scale>1 and (amount<=0.0 or left<=0.0) # the frame has stepped all it can afford
	if spent:step_pacer.spent_ticks+=1
	if step_in_draw:
		# Run while this frame is drawn (_step_before_draw), not here.
		if not spent:
			_step_due.append(amount);_step_due_frame=Engine.get_process_frames()
		return
	if spent:return
	var ticking:=_ticking_motions()
	for motion in ticking: motion.begin_tick()
	var stepping:=Time.get_ticks_usec()
	var advanced:=_run_steps([amount],StepPacer.stop_usec(stepping,left))
	step_pacer.measured((Time.get_ticks_usec()-stepping)*.001,advanced)
	for motion in ticking: motion.end_tick()
	_boundary_check()
	if profiling:simulation_ms+=(Time.get_ticks_usec()-began)*.001

func _boundary_check() -> void:
	# On foot the anchor leaving the map is nobody's journey: game/on_foot.gd replaces it.
	if player_tied and train.lifecycle=="exited" and _boundary_notice_for!=train.id:
		_boundary_notice_for=train.id
		preload("res://game/boundary_arrival.gd").show(self)

## The railway advanced by each amount in turn. world.step steps what it is given in
## 0.05 s slices; a call is given at most StepPacer.STEP_CHUNK (5 slices), since each
## call has a setup of its own. Paced fast-forward stops at `deadline_usec` (0: never;
## the rest is not simulated, game/step_pacer.gd): near it a call is given only the
## slices the time left pays for, and the step stops after the call that reaches it.
## Returns the railway seconds advanced.
func _run_steps(amounts: Array, deadline_usec: int = 0) -> float:
	var advanced:=0.0
	var began:=Time.get_ticks_usec()
	for amount: float in amounts:
		var remaining:=amount
		while remaining>.000001:
			var chunk:=StepPacer.next_chunk(remaining,deadline_usec,began,Time.get_ticks_usec(),advanced)
			remaining-=chunk
			world.step(chunk) # The simulation owns dispatch timing, even with the desk closed.
			advanced+=chunk
			if player_tied and train.lifecycle=="exited":
				step_pacer.exited_returns+=1
				return advanced
			if deadline_usec>0 and Time.get_ticks_usec()>=deadline_usec:return advanced
	return advanced

## --- Stepping the railway while the frame is drawn ---------------------------
## A step costs about 3 ms and the dispatcher's once-a-second step about 17 ms,
## all of it on the main thread, while for much of a frame the main thread only
## waits for the graphics card. So the step runs on a worker thread between
## `frame_pre_draw` and `frame_post_draw`, and the main thread waits there for
## whatever did not fit. The railway is touched by one thread at a time: the
## worker during the draw, the main thread at every other moment, so nothing that
## reads or commands the railway had to change. (The 7840HS agent's Job B proved
## that stepping off the main thread gives identical results.)
##
## What is drawn stays continuous because a step's result is taken up by the
## train motions only when the next step falls due (`_settle_step`), one step
## later than before: trains are drawn a further 1/30 s behind the simulation.
## With no display (tests, tools) or `--step-on-main`, steps run in
## `_physics_process` as they always did.
func _step_loop() -> void:
	preload("res://sim/line_frames.gd").stepping_here()
	preload("res://game/frame_threads.gd").waited_for()
	while true:
		_step_wake.wait()
		if _step_quit:return
		var began:=Time.get_ticks_usec()
		# TRAIN_GAME_STEP_PARTS=<ms>: the railway's own profiled parts of every step over
		# that long, in the log (a hitch that only shows in the running game).
		if _step_parts_over>0.0:world.profile_enabled=true
		var before: Dictionary=world.profile_usec.duplicate() if _step_parts_over>0.0 else {}
		_step_advanced=_run_steps(_step_work,StepPacer.stop_usec(began,_step_budget_ms))
		step_ms=(Time.get_ticks_usec()-began)*.001
		if _step_parts_over>0.0 and step_ms>_step_parts_over:
			var parts:=[]
			for phase in world.profile_usec:
				var ms:=(int(world.profile_usec[phase])-int(before.get(phase,0)))*.001
				if ms>1.0:parts.append([ms,phase])
			parts.sort();parts.reverse()
			var line:="STEPPARTS t=%.2f %.1f ms (%d calls, budget %.1f):" % [world.clock_seconds(),step_ms,_step_work.size(),_step_budget_ms]
			for part in parts.slice(0,12):line+=" %s=%.1f" % [part[1],part[0]]
			print(line)
		_step_done.post()

## A step is due: the previous one, long finished, is taken up by the motions.
## Steps that no frame picked up (window minimised) are run here and now.
func _settle_step() -> void:
	if not step_in_draw:return
	if not _step_due.is_empty() and _step_due_frame!=Engine.get_process_frames():
		_step_take_up()
		var ticking:=_ticking_motions()
		for motion in ticking: motion.begin_tick()
		_run_steps(_step_due);_step_due=[]
		for motion in ticking: motion.end_tick()
		_boundary_check()
		return
	if _step_due.is_empty():_step_take_up()

func _step_take_up() -> void:
	for motion in _step_ticking: motion.take_up()
	_step_ticking=[]
	_boundary_check()

func _step_before_draw() -> void:
	if _step_due.is_empty() or _step_running:
		if not _step_running:simulation_ms=0.0
		return
	if paused or (geographic_drive and wv.loading):
		if time_scale>1:
			step_pacer.dropped_steps+=1
			for amount: float in _step_due:step_pacer.dropped_seconds+=amount
		_step_due=[];simulation_ms=0.0;return
	_step_ticking=_ticking_motions()
	for motion in _step_ticking: motion.begin_tick()
	_step_work=_step_due;_step_due=[]
	_step_budget_ms=step_pacer.step_ms_left()
	_step_running=true
	_step_wake.post()

func _step_after_draw() -> void:
	if not _step_running:return
	hang_watch.at("step: waiting for the railway")
	var began:=Time.get_ticks_usec()
	# Polled, not a plain wait: a script error on the worker must not hang the game.
	while not _step_done.try_wait():
		if not _step_thread.is_alive():
			push_error("The simulation step thread stopped; stepping on the main thread from now on.")
			step_in_draw=false;break
		OS.delay_usec(50)
	_step_running=false
	for motion in _step_ticking: motion.hold()
	step_wait_ms=(Time.get_ticks_usec()-began)*.001
	preload("res://game/hang_watchdog.gd").slow("step: waiting for the railway",step_wait_ms)
	hang_watch.at("drawn")
	step_pacer.measured(step_ms,_step_advanced)
	step_count+=1;step_ms_total+=step_ms;step_wait_ms_total+=step_wait_ms
	# What the frame paid for the step: only the wait.
	simulation_ms=step_wait_ms

func _step_start() -> void:
	if not step_in_draw:return
	preload("res://game/frame_threads.gd").waited_for()
	preload("res://game/frame_threads.gd").renderer()
	_step_thread.start(_step_loop)
	RenderingServer.frame_pre_draw.connect(_step_before_draw)
	RenderingServer.frame_post_draw.connect(_step_after_draw)

func _step_stop() -> void:
	if not _step_thread.is_started():return
	if RenderingServer.frame_pre_draw.is_connected(_step_before_draw):RenderingServer.frame_pre_draw.disconnect(_step_before_draw)
	if RenderingServer.frame_post_draw.is_connected(_step_after_draw):RenderingServer.frame_post_draw.disconnect(_step_after_draw)
	if _step_running:
		while not _step_done.try_wait() and _step_thread.is_alive():OS.delay_usec(50)
		_step_running=false
	_step_quit=true;_step_wake.post()
	_step_thread.wait_to_finish()


func _geographic_frame() -> void:
	var absolute: Vector3 = cam.global_position+wv.coordinate_origin
	if cam.global_position.length_squared()>1500.0*1500.0:
		var origin := Vector3(floorf(absolute.x/1024)*1024,0,floorf(absolute.z/1024)*1024)
		var shift: Vector3 = origin-wv.coordinate_origin
		wv.rebase(origin)
		cam.shift_origin(shift)
		for motion in train_motions.values(): motion.coordinate_origin=origin
	geographic_listener.coordinate_origin=wv.coordinate_origin
	if wv.loading!=_geographic_loading:
		_geographic_loading=wv.loading
		for sound in train_audio.values(): sound.set_paused(paused or _geographic_loading)


func _render_trains(fraction: float,ride_delta: float=0.0) -> void:
	# Where the time goes when the benchmark or F10 is measuring (milliseconds this frame).
	var part:=Time.get_ticks_usec() if profiling else 0
	if profiling:
		for key in ["train_sample","train_range","train_ride","train_pose","train_visibility"]:frame_costs[key]=0.0
	var own: String=own_train_id() # untied, the anchor is drawn as any other train
	for id in train_views:
		if world.trains[id].lifecycle!="active":
			if traffic_presentation.roots.has(id):traffic_presentation.roots[id].visible=false
			if train_audio.has(id):train_audio[id].set_paused(true)
			continue
		train_motions[id].sample(fraction)
		if profiling:
			frame_costs.train_sample+=(Time.get_ticks_usec()-part)*.001;part=Time.get_ticks_usec()
		if geographic_drive and cam!=null:
			var nearby: bool=id==own or traffic_presentation.distance_to(id)<2200.0
			for car in train_views[id].cars:
				if car.visible!=nearby:car.visible=nearby
			if train_audio.has(id):
				var quiet: bool=paused or wv.loading or not nearby
				if train_audio[id]._paused!=quiet: train_audio[id].set_paused(quiet)
			if not nearby: continue
		var view=train_views[id]
		if "distant" in view:
			# Far trains keep exact body poses; bogie steering and wheel spin
			# are invisible beyond the far-parts range.
			view.distant=view.far_detail_enabled and cam!=null and not (id==own and cam.mode!=0) and traffic_presentation.distance_to(id)>preload("res://game/ported_train_view.gd").FAR_PARTS_RANGE
		# Another train that has stood still for three seconds has settled on its
		# springs: no vehicle, bogie or wheel of it moves again until it does, the
		# map origin shifts or it changes ends. Posing its hundred-odd parts every
		# frame was most of the cost of presenting trains at a busy station.
		var standing:=false
		if id!=own and "distant" in view:
			var state:=[train_motions[id].odometer(),train_motions[id].coordinate_origin,world.trains[id].cab_end,view.distant]
			if world.trains[id].speed<=0.0 and state==_standing_state.get(id):
				_standing_time[id]=float(_standing_time.get(id,0.0))+ride_delta
				standing=_standing_time[id]>3.0
			else:
				_standing_state[id]=state;_standing_time[id]=0.0
		if profiling:
			frame_costs.train_range+=(Time.get_ticks_usec()-part)*.001;part=Time.get_ticks_usec()
		if not standing:
			# Sway on the springs is a few centimetres: it is worked out for the train
			# you are on and for trains within RIDE_RANGE of the camera, where it can
			# be seen. For five trains at a station it was most of the presentation cost.
			if "ride" in view and view.ride!=null and train_audio.has(id):
				var shown: bool=id==own or cam==null or traffic_presentation.distance_to(id)<RIDE_RANGE
				if "ride_shown" in view:view.ride_shown=shown
				if shown:view.ride.update(ride_delta,train_audio[id].layout)
			if profiling:
				frame_costs.train_ride+=(Time.get_ticks_usec()-part)*.001;part=Time.get_ticks_usec()
			view.update()
			# An outside camera near or inside a train lights the coaches there.
			if cam!=null and view.has_method("look_inside"):view.look_inside(cam.global_position)
			if profiling:
				frame_costs.train_pose+=(Time.get_ticks_usec()-part)*.001;part=Time.get_ticks_usec()
		if "interior_meshes" in view and cam!=null:
			preload("res://game/train_visibility.gd").apply(self,view,id)
		if profiling:
			frame_costs.train_visibility+=(Time.get_ticks_usec()-part)*.001;part=Time.get_ticks_usec()


func _process(delta: float) -> void:
	hang_watch.at("process")
	journey_diagnostics.sample(self,Time.get_ticks_msec())
	# The Train and Track mix is the one of the locomotive you are aboard (game/audio_preferences.gd).
	if audio_options.loco!=_loco_kind():audio_options.set_loco(_loco_kind())
	if LoadLog.open:
		# The load ends when the scenery around the start is in and the loading screen is down.
		if delta>.1:LoadLog.mark("a frame took %d ms" % roundi(delta*1000))
		if not geographic_drive or not wv.loading:LoadLog.end(("pause screen in view" if hud.modal=="pause" else "journey in view")+" · "+world.clock_text())
	var began:=Time.get_ticks_usec() if profiling else 0
	var stamp:=began
	if geographic_drive: _geographic_frame()
	if profiling:frame_costs.train_origin=(Time.get_ticks_usec()-stamp)*.001
	# The speed fast-forward reaches, averaged while the railway runs.
	step_pacer.observe(Time.get_ticks_usec(),0 if paused or _geographic_loading else time_scale)
	hang_watch.at("traffic")
	traffic_presentation.update(delta)
	if profiling:frame_costs.train_traffic=(Time.get_ticks_usec()-stamp)*.001
	hang_watch.at("trains")
	_render_trains(1.0 if paused else Engine.get_physics_interpolation_fraction(),0.0 if paused or _geographic_loading else delta*time_scale)
	if profiling:
		frame_costs.trains=(Time.get_ticks_usec()-stamp)*.001;stamp=Time.get_ticks_usec()
	hang_watch.at("walker")
	if walker!=null: walker.update(delta)
	audio_space=preload("res://game/listening_space.gd").sample(self,delta)
	if passenger_crowd!=null:passenger_crowd.update()
	if profiling:
		frame_costs.crowd=(Time.get_ticks_usec()-stamp)*.001;stamp=Time.get_ticks_usec()
	cam.set_meta("passenger_interior",walker!=null and walker.passenger_interior())
	for sound in train_audio.values(): sound.listener_owner = audio
	if walker!=null and walker.active and not walker.platform.outside:
		audio.interior_listener=walker.audio_position()
	elif _has_passengers() and cam.mode == CameraRig.Mode.PASSENGER:
		audio.interior_listener = tv.passenger_audio_position()
	elif train.stock_kind.begins_with("ported:") and cam.mode == CameraRig.Mode.CAB:
		audio.interior_listener = tv.interior_audio_position()
	if geographic_drive:
		var stream_train: Train=train
		if not traffic_presentation.followed_service.is_empty():stream_train=world.trains.get(traffic_presentation.followed_service,train)
		# On foot the scenery follows the person (or a train viewed from Dispatch), never the anchor.
		if (cam.mode==CameraRig.Mode.OVERVIEW and not cam.follow) or (walker.active and walker.platform.outside) or (not player_tied and traffic_presentation.followed_service.is_empty()):stream_train=null
		wv.set_travel_context(stream_train,time_scale)
	hang_watch.at("stream")
	wv.update()
	wv.update_joints(delta)
	hang_watch.at("hud")
	if profiling:
		frame_costs.world=(Time.get_ticks_usec()-stamp)*.001;stamp=Time.get_ticks_usec()
	for e in world.events:
		if e.seq > _last_event:
			_last_event = e.seq
			hud.log_event(e)
	# On foot: the platform panel's facts, and an anchor kept near (game/on_foot.gd).
	on_foot.update(delta)
	_line_ahead.spread=true;_line_ahead.work()
	_journey_refresh-=delta
	if _journey_refresh<=0 and player_tied:
		var refreshing:=Time.get_ticks_usec() if profiling else 0
		_journey_snapshot=preload("res://game/journey_estimate.gd").snapshot(world,train)
		_journey_snapshot["dispatch_expectation"]=preload("res://sim/priority_dispatch.gd").hold_reason(world,train,true)
		_journey_snapshot["line"]=_line_ahead.ahead(world,train,_journey_snapshot)
		var trouble: Dictionary=journey_tools.trouble.on_the_line() if world.disruptions!=null and journey_tools!=null else {}
		if not trouble.is_empty():_journey_snapshot.line.trouble=trouble
		_journey_refresh=.25
		if profiling:frame_costs.journey=(Time.get_ticks_usec()-refreshing)*.001
	elif profiling:frame_costs.journey=0.0
	# Untied, nothing the HUD shows is about a train: the anchor is not asked.
	var tied: bool=player_tied
	var ns: Dictionary=world.next_signal(train) if tied else {}
	hud.refresh({
		untied=not tied,
		place=on_foot.info,
		journey=_journey_snapshot,
		chaos=ChaosWords.level_of(world), # for the pause menu's Settings alone
		route_ahead=journey_tools.route_text if journey_tools!=null else "",
		dispatch_expectation=_journey_snapshot.get("dispatch_expectation",""),
		train_id = train.id,
		service_name = train.service_name,
		stock_kind = train.stock_kind,
		cab_end = train.cab_end,
		cars = tv.cars.size(),
		speed = train.speed,
		# The train's own limit too: past a failed signal, or with a bad coach (docs/disruptions/slow.md).
		limit = world.speed_limit_for(train) if world.disruptions==null else minf(world.speed_limit_for(train),world.disruptions.train_limit(train.id)),
		controller = train.controller,
		emergency = train.emergency,
		next_signal = ns,
		next_aspect = world.aspect(ns.id) if not ns.is_empty() else 0,
		platform_fit=preload("res://game/platform_fit.gd").facts(world,train) if tied and preload("res://game/assists.gd").on("platform_fit") else {},
		doors=door_control.hud_state() if tied else {},
		buffer = world.distance_to_buffer(train, 600.0) if tied else 600.0,
		boundary_exit = preload("res://sim/boundary_services.gd").on_exit_road(world,train) if tied else false,
		protection = world.protection,
		cab = cam.mode == CameraRig.Mode.CAB,
		on_foot = walker!=null and walker.active,
		time_scale = time_scale,
		reached_scale = step_pacer.shown_rate(),
		automatic = train.automatic,
		paused = paused,
		world_clock = world.clock_text(),
		world_day = world.clock_day(),
	})
	if profiling:
		frame_costs.hud=(Time.get_ticks_usec()-stamp)*.001
		frame_costs.total=(Time.get_ticks_usec()-began)*.001
	hang_watch.at("idle")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_F11 or (event.alt_pressed and event.physical_keycode==KEY_ENTER):
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if service_editor != null and service_editor.visible:
			if event.physical_keycode in [KEY_ESCAPE,KEY_F5] and not service_editor.confirm_play.visible:
				_close_services()
			return
		if event.ctrl_pressed and event.physical_keycode in [KEY_S,KEY_L] and hud.modal in ["","pause"]:
			if event.physical_keycode==KEY_S:save_load.save("quick")
			else:save_load.open("load")
			get_viewport().set_input_as_handled()
			return
		# Recording what the player hears works anywhere: driving, menus, the dispatcher.
		if event.ctrl_pressed and event.physical_keycode in [KEY_R,KEY_M] and sound_recorder!=null:
			if event.physical_keycode==KEY_R:sound_recorder.toggle()
			else:sound_recorder.mark()
			get_viewport().set_input_as_handled()
			return
		if dispatcher._root.visible and hud.modal.is_empty():
			if event.physical_keycode==KEY_ESCAPE:
				if dispatcher._confirm.visible:dispatcher.cancel_handover()
				else:dispatcher.set_open(false)
				return
			if event.physical_keycode not in [KEY_D,KEY_M,KEY_F1,KEY_F5,KEY_F10,KEY_F11,KEY_F12,KEY_T]:return
		# Modal input never reaches train controls; the clock and held-key input pause too.
		match event.physical_keycode:
			KEY_ESCAPE:
				if hud.modal == "progress": _close_progress()
				elif hud.modal == "help": _close_help()
				elif hud.modal == "confirm": _cancel_action()
				elif hud.modal == "saved_games": save_load.back()
				elif hud.modal == "time_skip": time_skip.back()
				elif hud.modal.begins_with("graphics"): graphics_options.back()
				elif hud.modal in ControllerInput.MENU_PAGES: controller.menu_back()
				elif hud.modal == "sound_mix": preload("res://game/audio_menu.gd").back(self)
				elif hud.modal != "" and hud.modal != "pause": hud.show_modal("pause", labels_enabled)
				else: _toggle_pause()
				return
			KEY_F1:
				if hud.modal != "confirm": _toggle_help()
				return
			KEY_F12:
				if hud.modal != "confirm": _toggle_progress()
				return
			KEY_F10:
				performance_overlay.toggle()
				return
			KEY_F11:
				_toggle_fullscreen()
				return
		if hud.modal == "pause":
			match event.physical_keycode:
				KEY_F2: _request_action("wap7")
				KEY_F3: _request_action("lhb")
				KEY_F9: _ui_action("fleet")
				KEY_F7: _request_action("route:southern_corridor" if geographic_drive else "route:kerala_coast")
				KEY_F5: _open_services()
				KEY_F4: _ui_action("clean")
				KEY_F6: _ui_action("labels")
			return
		if hud.modal != "":
			return
		if walker!=null and walker.active and not event.has_meta("controller_command") and event.physical_keycode in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_C,KEY_SPACE,KEY_L]:
			if event.physical_keycode==KEY_C: walker.toggle_crouch()
			if event.physical_keycode==KEY_L: walker.toggle_lamp()
			get_viewport().set_input_as_handled()
			return
		# On no train, a key for "your" train says so, or does what an untied player can:
		# on foot / free camera, the nearest door of a standing train (docs/on-foot.md).
		if not player_tied:
			var untied_action: String=on_foot.key_action(event.physical_keycode,event.shift_pressed,event.alt_pressed,walker!=null and walker.active and not event.has_meta("controller_command"))
			if not untied_action.is_empty():
				on_foot.refuse(untied_action)
				if is_inside_tree():get_viewport().set_input_as_handled()
				return
		if _passenger_seated() and event.physical_keycode in [KEY_A,KEY_X,KEY_H,KEY_SPACE,KEY_R,KEY_P,KEY_O]:
			_hint("AI drives while you are seated · E / Y to stand up")
			return
		match event.physical_keycode:
			KEY_END:
				if event.shift_pressed:passenger_bookmark.remember(true)
				else:passenger_bookmark.restore()
			KEY_F5: _open_services()
			KEY_4: _pilot_camera()
			KEY_Q: _head_out_camera(-1)
			KEY_E:
				if event.shift_pressed: _head_out_camera(1)
				else: walker.toggle_seat()
			KEY_9: dispatcher.toggle()
			KEY_TAB:
				if cam.mode != CameraRig.Mode.OVERVIEW:
					cam.set_mode(CameraRig.Mode.OVERVIEW)
					_set_cab_visuals(false)
				else:
					_enter_cab()
			KEY_D:
				_restore_ui()
				dispatcher.toggle()
			KEY_M:
				_restore_ui()
				dispatcher.toggle_timetable()
			KEY_A:
				dispatcher.toggle_driver()
			KEY_X:
				train.automatic = false
				train.controller = 0.0
			KEY_H:
				audio.horn()
				if player_tied and journey_tools!=null and journey_tools.trouble!=null:journey_tools.trouble.whistled() # cattle on the line hear it
			KEY_O:
				door_control.toggle()
			KEY_L:
				# On foot L is the walking lamp (handled above); in the train it
				# cycles the locomotive headlights.
				if tv!=null and tv.has_method("cycle_headlights"):hud.toast("Headlights "+tv.cycle_headlights().to_lower())
			KEY_I:
				_toggle_cab_lamp()
			KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
				var db: float = audio.adjust_track_level(-2.0 if event.physical_keycode == KEY_BRACKETLEFT else 2.0)
				hud.toast("Track sound %+.0f dB" % db)
			KEY_COMMA, KEY_PERIOD:
				var bal: float = audio.adjust_clang_balance(-1.0 if event.physical_keycode == KEY_COMMA else 1.0)
				hud.toast("Clang (2nd wheel) vs cling (1st wheel): %+.0f dB" % bal)
			KEY_SPACE:
				if train.emergency:
					_report(world.release_emergency(train.id), "Emergency brake released")
				else:
					train.emergency = true
			KEY_C:
				_restore_ui()
				var next := world.next_signal(train)
				if not next.is_empty():
					dispatcher.set_open(true)
					dispatcher.select_signal(next.id, true)
			KEY_R:
				var res := world.reverse_train(train.id)
				if res.ok:
					audio.reset_positions()
					if train.stock_kind.begins_with("ported:"):
						audio.set_axles(tv.sound_axles())
						tv.update()
						tv.set_cab_view(cam.mode == CameraRig.Mode.CAB)
					# A booked reversal keeps the service's own destination (docs/reversing.md).
					if train.timetable == null: train.destination = "Kadalur" if train.path[0].dir > 0 else "Chennapuram"
				_report(res, "Changed ends — you are now driving from the other cab")
			KEY_J:
				wv.set_joints_visible(not wv.joints_visible())
				hud.toast("Rail-joint markers " + ("on" if wv.joints_visible() else "off"))
			KEY_G:
				# The free camera tied to the train, from where the view is now; again to return.
				if cam.mode == CameraRig.Mode.OVERVIEW and cam.free_flight and cam.tethered: _pilot_camera()
				else: _attached_camera()
			KEY_F:
				cam.follow = true
				if lhb_drive:
					cam.distance = maxf(cam.distance, 420.0)
				elif train.stock_kind.begins_with("ported:"):
					cam.distance = maxf(cam.distance, train.length * .85)
				cam.set_mode(CameraRig.Mode.OVERVIEW)
				_set_cab_visuals(false)
			KEY_P:
				world.protection = not world.protection
				hud.toast("Train protection " + ("on" if world.protection else "off"))
			KEY_T:
				_set_time_scale(1 if event.shift_pressed or time_scale>=32 else time_scale*2)
			KEY_F2:
				_request_action("wap7")
			KEY_F3:
				_request_action("lhb")
			KEY_F4:
				_toggle_clean()
			KEY_F6:
				_toggle_labels()
			KEY_F8:
				_restore_ui()
				hud.toggle_history()
			KEY_F7: _ui_action("routes")
			KEY_F9:
				_ui_action("fleet")
			KEY_V:
				if _has_passengers():
					if cam.mode == CameraRig.Mode.PASSENGER:
						_enter_cab()
					else:
						_enter_passenger()
			KEY_PAGEUP, KEY_PAGEDOWN:
				if _has_passengers() and cam.mode == CameraRig.Mode.PASSENGER:
					tv.change_passenger_coach(1 if event.physical_keycode == KEY_PAGEDOWN else -1)
					cam._look = Vector2.ZERO
			KEY_LEFT, KEY_RIGHT:
				if _has_passengers() and cam.mode == CameraRig.Mode.PASSENGER:
					tv.change_passenger_bay(1 if event.physical_keycode == KEY_RIGHT else -1)
			KEY_HOME:
				if _has_passengers() and cam.mode == CameraRig.Mode.PASSENGER:
					tv.passenger_seat = not tv.passenger_seat
					_passenger_seating_changed()
					cam._look = Vector2.ZERO
				elif cam.mode == CameraRig.Mode.CAB and train.stock_kind.begins_with("ported:"):
					var position_name: String = tv.cycle_cab_position()
					if not position_name.is_empty():
						cam._look = Vector2.ZERO
						hud.toast(position_name + " · Home next position")
			KEY_B:
				if lhb_drive:
					tv.toggle_berths()
					hud.toast("3A middle berths " + ("lowered for sleeping" if tv.berths_deployed else "folded for seating"))
			KEY_1, KEY_2, KEY_3:
				var idx: int = event.physical_keycode - KEY_1
				if _has_passengers() and (cam.mode == CameraRig.Mode.PASSENGER or event.alt_pressed):
					_passenger_preset(idx)
				elif idx < world.stations.size():
					cam.distance = 155.0
					cam.yaw = 0.25 if world.stations[idx].building.z > 0 else PI + 0.25
					var destination: Vector3=world.stations[idx].building
					if geographic_drive: destination-=wv.coordinate_origin
					cam.jump_to(destination)
					_set_cab_visuals(false)
	elif walker!=null and walker.active and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		if not paused and hud.modal.is_empty() and not dispatcher._root.visible: walker.interact()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if cam.drag_moved < 6.0 and cam.mode == CameraRig.Mode.OVERVIEW:
			_pick(event.position)


func _set_cab_visuals(cab: bool) -> void:
	if cam.mode!=CameraRig.Mode.OVERVIEW:
		traffic_presentation.followed_service=""
		cam.follow_point=tv.overview_position
	if walker!=null and cam.mode!=CameraRig.Mode.WALKING: walker.stop()
	if cam.mode!=CameraRig.Mode.HEAD_OUT and tv.get("passenger_head_out")!=null:tv.passenger_head_out=false
	tv.set_cab_view(cab)
	audio.interior_listener = TrainAudio.DRIVER
	if _has_passengers():
		tv.set_passenger_view(_passenger_head_out())
	wv.set_labels_visible(labels_enabled and not cab and not hud.clean_view)
	for sound in train_audio.values():
		if sound != audio:
			sound.set_interior(false)
	audio.set_interior(cab)
	if cab:
		dispatcher.set_open(false)
	elif _interior_view and cam.mode == CameraRig.Mode.OVERVIEW and not hud.clean_view:
		dispatcher.set_open(_desk_before_cab)
	_interior_view = cab


func _pilot_camera() -> void:
	if not _available_train():return
	traffic_presentation.followed_service=""
	cam.follow_point=tv.overview_position
	# View changes are not a command to reset the power/brake handle or AI.
	if train.stock_kind.begins_with("ported:"): tv.cab_position = 0
	if cam.mode == CameraRig.Mode.OVERVIEW: _desk_before_cab = dispatcher._root.visible
	cam.set_mode(CameraRig.Mode.CAB)
	cam._look = Vector2.ZERO
	_set_cab_visuals(true)


## The kind of locomotive (or motor coach) leading the train you are aboard: its model.
func _loco_kind() -> String:
	if tv==null or not ("formation" in tv) or tv.formation.is_empty():return ""
	var lead: int=tv.formation.size()-1 if train!=null and train.cab_end==2 else 0
	return str(tv.formation[lead].get("model",""))

## The cab's ceiling lamps on or off (I; pad hold R3 + B); the desk's instrument lamps stay.
func _toggle_cab_lamp() -> void:
	if tv==null or not tv.has_method("toggle_cab_lamp"):hud.toast("This cab has no lamp switch");return
	hud.toast("Cab lamps on" if tv.toggle_cab_lamp() else "Cab lamps off · the instrument lamps stay lit")

## The place and heading of the vehicle nearest the tied free camera: what it rides with.
## It was the leading vehicle, and a camera far back along the train swung about it on a
## curve and took its rise and fall, into the train or under the track (the user, 9 Dec
## 2026). The vehicle changes only when another is 3 m nearer.
var _tether_car := 0
func _train_frame() -> Transform3D:
	if tv == null or tv.get("cars") == null or tv.cars.is_empty(): return Transform3D()
	var cars: Array = tv.cars
	var chosen := clampi(_tether_car, 0, cars.size() - 1)
	if not is_instance_valid(cars[chosen]): return Transform3D()
	var eye: Vector3 = cam.pivot
	var chosen_distance: float = eye.distance_to((cars[chosen] as Node3D).global_position)
	var nearest := chosen
	var nearest_distance := chosen_distance
	for i in cars.size():
		if not is_instance_valid(cars[i]): continue
		var d: float = eye.distance_to((cars[i] as Node3D).global_position)
		if d < nearest_distance: nearest = i; nearest_distance = d
	if nearest_distance + 3.0 < chosen_distance: chosen = nearest
	_tether_car = chosen
	cam.tether_key = int(tv.get_instance_id() % 1000000007) * 64 + chosen
	return (cars[chosen] as Node3D).global_transform

## The free camera tied to the player's train, starting from the present view.
func _attached_camera() -> void:
	if not _available_train(): return
	if walker != null and walker.active: walker.stop()
	cam.tether_transform = _train_frame
	cam.enter_tethered()
	traffic_presentation.followed_service = ""
	_set_cab_visuals(false)
	dispatcher.set_open(false)
	wv.set_labels_visible(false)
	hud.toast("Camera tied to the train · right-drag looks · left-drag moves (Shift: up and down) · wheel zooms · G returns to the cab")

func _head_out_camera(side: int, toggle: bool=true) -> void:
	if not _available_train():return
	var passenger: bool=cam.mode==CameraRig.Mode.PASSENGER or _passenger_head_out()
	if toggle and cam.mode == CameraRig.Mode.HEAD_OUT and cam.head_out_side == side:
		if passenger:_enter_passenger()
		else:_pilot_camera()
		return
	if tv.get("passenger_head_out")!=null:tv.passenger_head_out=passenger
	if cam.mode == CameraRig.Mode.OVERVIEW: _desk_before_cab = dispatcher._root.visible
	cam.set_head_out(side)
	_set_cab_visuals(false)
	dispatcher.set_open(false)
	wv.set_labels_visible(false)


func _enter_cab() -> void:
	if not _available_train():return
	if cam.mode == CameraRig.Mode.OVERVIEW:
		_desk_before_cab = dispatcher._root.visible
	train.automatic = false
	cam.set_mode(CameraRig.Mode.CAB)
	_set_cab_visuals(true)


func _passenger_preset(index: int) -> void:
	if not _has_passengers():
		hud.toast("Choose a passenger formation with F9 first")
		return
	var eligible: Array = tv.passenger_coaches()
	if eligible.is_empty(): return
	var selected: int = eligible[0 if index==0 else (eligible.size()-1 if index==2 else (eligible.size()-1)/2)]
	tv.passenger_coach = selected
	tv.passenger_bay = 9 if lhb_drive else 0
	tv.passenger_seat_index = -1
	tv.passenger_seat = false
	cam._look = Vector2.ZERO
	_enter_passenger()
	audio.reset_positions()



func _enter_passenger() -> void:
	if not _available_train():return
	if walker!=null: walker.stop()
	# A seated passenger hands driving to AI; aisle movement remains independent.
	if cam.mode == CameraRig.Mode.OVERVIEW:
		_desk_before_cab = dispatcher._root.visible
	_set_cab_visuals(false)
	tv.set_passenger_view(true)
	cam.set_mode(CameraRig.Mode.PASSENGER)
	if tv.get("passenger_head_out")!=null:tv.passenger_head_out=false
	_passenger_seating_changed()
	_interior_view = true
	wv.set_labels_visible(false)
	audio.set_interior(true)
	dispatcher.set_open(false)
	_hint("1 first · 2 middle · 3 last coach · PgUp/PgDn coach · ←/→ position · Home aisle/seat" + (" · B middle berths" if lhb_drive else ""))


func _toggle_pause() -> void:
	_set_paused(not paused)
	hud.show_modal("pause" if paused else "", labels_enabled)


func _set_paused(value: bool) -> void:
	paused = value
	if dispatcher!=null:dispatcher.presentation_paused=value
	if controller != null: controller.neutralize()
	if walker!=null: walker.neutralize()
	cam.set_process_unhandled_input(not value)
	cam._dragging = 0
	for sound in train_audio.values():
		sound.set_paused(paused or (geographic_drive and wv.loading))


## A reminder of the keys: shown only with the Key hints assist on; `plain` (if any)
## is what is said instead without it.
func _hint(text: String, plain: String = "") -> void:
	if preload("res://game/assists.gd").on("key_hints"):hud.toast(text)
	elif not plain.is_empty():hud.toast(plain)

func _set_time_scale(value: int) -> void:
	if value not in [1,2,4,8,16,32]:return
	time_scale=value
	if hud.modal=="game_speed":
		hud._menu_context.time_scale=value;hud.show_modal("game_speed");hud.focus_action("time:"+str(value))
	AudioServer.playback_speed_scale=float(value)
	for sound in train_audio.values():
		sound.simulation_rate=float(value)
		sound.reset_positions()
	hud.toast("Normal time" if value==1 else "Fast forward ×%d · Shift+T returns to normal time" % value)

func _ui_action(action: String) -> void:
	if _returning_menu:return
	# Button signals can still arrive even while this node's processing is disabled.
	if time_skip!=null and time_skip.running():
		if action in ["skip:cancel","skip:back"]:time_skip.cancel()
		return
	if action=="pad_back":controller._back();return
	if action.begins_with("pad_return:"):controller.menu_back(action.trim_prefix("pad_return:"));return
	if action in ControllerInput.MENU_PAGES:
		controller.remember_menu_entry(action)
		hud.controller_options.merge(controller.action_context(),true)
	if action.begins_with("audio:"):
		preload("res://game/audio_menu.gd").action(self,action);return
	if action.begins_with("cabview:"):
		var cab_menu:=preload("res://game/cab_view_menu.gd")
		if action=="cabview:open":cab_menu.show(self)
		else:cab_menu.action(self,action)
		return
	if action.begins_with("assists:"):
		var menu:=preload("res://game/assists_menu.gd")
		if action=="assists:open":menu.show(self)
		else:menu.action(self,action)
		return
	if action.begins_with("journey:"):
		journey_tools.action(action);return
	if action.begins_with("skip:"):
		time_skip.action(action);return
	# Coaches and seats are a train's: on no train they say so (docs/on-foot.md).
	if not player_tied and (action in ["seat:available","seat:return","coaches","passengers","skip_missed_stop"] or action.get_slice(":",0) in ["coach","sit","aisle","pax"]):
		hud.show_modal("");_set_paused(false)
		on_foot.refuse("passenger");return
	if action=="seat:available":
		if not _has_passengers():return
		var preferred: int=walker.car if walker.active and not walker.platform.outside else tv.passenger_coach
		var seat:=preload("res://game/coach_directory.gd").empty_seat(tv,train,preferred)
		if seat.is_empty():hud.toast("No unoccupied passenger seats on this service. You can still walk in a coach.");return
		hud.show_modal("");_set_paused(false)
		tv.passenger_coach=seat.car;tv.passenger_seat_index=seat.seat;tv.passenger_seat=true
		cam._look=Vector2.ZERO;_enter_passenger();audio.reset_positions()
		return
	if action in ["seat:return","seat:remember"]:
		if action=="seat:remember":passenger_bookmark.remember(true)
		else:
			hud.show_modal("");_set_paused(false);passenger_bookmark.restore()
		return
	if action=="graphics" or action.begins_with("graphics:"):
		if action=="graphics":
			_set_paused(true);hud.show_modal("graphics")
		else:graphics_options.action(action)
		return
	if action.begins_with("save:"):
		save_load.action(action)
		return
	if action=="skip_missed_stop":
		if train.timetable!=null and train.timetable.skip_missed_stop():
			DispatchPlan.update(world,false,train.id)
			_close_progress()
			_toggle_progress()
		return
	if action=="progress":
		_toggle_progress()
		return
	if action=="close_progress":
		_close_progress()
		return
	if action.begins_with("time:"):
		_set_time_scale(int(action.trim_prefix("time:")))
		return
	if action.begins_with("padcmd:"):
		controller.perform(action.trim_prefix("padcmd:"))
		return
	if action.begins_with("pad_setting:"):
		controller.change_setting(action.trim_prefix("pad_setting:"))
		return
	if action.begins_with("padpoint:"):
		controller.throw_point(action.trim_prefix("padpoint:"))
		return
	if action.begins_with("fleet:"):
		_request_action(action)
		return
	if action.begins_with("coach:"):
		# A coach opens its seat map; standing in its aisle is the page's first choice.
		var index:=int(action.get_slice(":",1))
		if not _has_passengers() or index not in tv.passenger_coaches():return
		_set_paused(true)
		var here: int=tv.passenger_seat_index if tv.passenger_seat and tv.passenger_coach==index and (cam.mode==CameraRig.Mode.PASSENGER or _passenger_head_out()) else -1
		hud.controller_options.seat_page=preload("res://game/coach_directory.gd").seat_page(tv,train,index,here)
		hud._menu_focus.coaches=action
		hud.show_modal("seats")
		return
	if action.begins_with("sit:"):
		var car:=int(action.get_slice(":",1));var seat:=int(action.get_slice(":",2))
		if not _has_passengers() or car not in tv.passenger_coaches():return
		var mine: bool=tv.passenger_seat and tv.passenger_coach==car and tv.passenger_seat_index==seat
		if not mine and seat not in preload("res://game/coach_directory.gd").available(tv,train,car):
			hud.toast("That seat has just been taken. Choose another.");_ui_action("coach:"+str(car));return
		hud.show_modal("");_set_paused(false)
		if walker!=null and walker.active:walker.stop()
		tv.passenger_coach=car;tv.passenger_seat_index=seat;tv.passenger_seat=true
		cam._look=Vector2.ZERO;train.automatic=true;_enter_passenger();audio.reset_positions()
		return
	if action.begins_with("aisle:"):
		var index:=int(action.get_slice(":",1))
		if not _has_passengers() or index not in tv.passenger_coaches():return
		_set_paused(false);hud.show_modal("")
		tv.passenger_coach=index;tv.passenger_bay=0;tv.passenger_seat=false;tv.passenger_seat_index=-1
		cam._look=Vector2.ZERO;train.automatic=true;_enter_passenger();walker.stand();audio.reset_positions()
		return
	if action.begins_with("pax:"):
		_set_paused(false)
		hud.show_modal("")
		_passenger_preset(int(action.get_slice(":",1)))
		return
	match action:
		"routes": _request_action("route:southern_corridor" if geographic_drive else "route:kerala_coast")
		"services": _open_services()
		"controllers": controller.open_settings()
		"points": controller.open_points()
		"game_speed", "controller_actions", "train_controls", "view_controls", "sound_controls", "controller_guide":
			_set_paused(true)
			hud.show_modal(action)
		"coaches", "passengers":
			_set_paused(true)
			hud.controller_options.coaches=[]
			hud.controller_options.saved_seat=passenger_bookmark.current()
			if _has_passengers():
				var here: int=walker.car if walker.active and not walker.platform.outside else (tv.passenger_coach if cam.mode==2 or _passenger_head_out() else -1)
				hud.controller_options.coaches=preload("res://game/coach_directory.gd").entries(tv,train,here,hud.controller_options.saved_seat)
				if here>=0:hud._menu_focus.coaches="coach:"+str(here)
			hud.show_modal(action)
		"fleet":
			_set_paused(true)
			hud.show_modal("fleet")
		"fleet_back": hud.show_modal("pause", labels_enabled)
		"dispatch":
			_restore_ui()
			dispatcher.toggle()
		"pause", "resume": _toggle_pause()
		"help": _toggle_help()
		"close_help": _close_help()
		"clean":
			_toggle_clean()
			if paused: _toggle_pause()
		"labels":
			_toggle_labels()
			hud.show_modal("pause", labels_enabled)
		"fullscreen": _toggle_fullscreen()
		"restart", "landing", "wap7", "lhb", "traffic", "quit": _request_action(action)
		"cancel": _cancel_action()
		"confirm": _confirm_action()
		"confirm_discard": _confirm_action(true)


func _open_services() -> void:
	_set_paused(true)
	dispatcher.set_open(false)
	hud.show_modal("")
	hud.modal = "services"
	hud._refresh_visibility()
	if service_editor == null:
		service_editor = ServiceEditor.new()
		add_child(service_editor)
		service_editor.closed.connect(_close_services)
		service_editor.play_requested.connect(_play_services)
		service_editor.confirm_play.window_input.connect(controller._popup_input)
		for picker in service_editor.pickers:
			picker.get_popup().window_input.connect(controller._popup_input)
	service_editor.open(world,authored_pack)


func _close_services() -> void:
	service_editor.dismiss()
	hud.show_modal("pause",labels_enabled)
	controller.neutralize()


func _play_services(pack: Dictionary, id: String) -> void:
	var result := ServicePack.build(pack,ServicePack.layout_id(world))
	if not result.ok or not result.world.trains.has(id):
		service_editor._status(result.get("reason","Select a service"),true)
		return
	get_tree().set_meta("service_pack",result.data)
	get_tree().set_meta("player_service",id)
	get_tree().set_meta("traffic_drive",true)
	get_tree().set_meta("imported_fleet","")
	get_tree().set_meta("wap7_drive",false)
	get_tree().set_meta("lhb_drive",false)
	get_tree().call_deferred("reload_current_scene")


func _toggle_progress() -> void:
	if hud.modal=="progress":
		_close_progress()
		return
	# On no train there is no journey: the station's departure boards instead.
	if not player_tied:
		if hud.modal=="pause":_toggle_pause()
		on_foot.refuse("progress");return
	_paused_before_progress=paused
	_set_paused(true)
	var p:=preload("res://game/journey_estimate.gd").snapshot(world,train)
	hud.can_skip_stop=p.get("missed",false) and train.timetable.index<train.timetable.stops.size()-1
	var text: String="[b]"+train.service_name+"[/b]\n\n"
	if not p.scheduled:
		text+="This solo drive has no booked stops. F5 opens the service designer."
	else:
		text+="[b]Stops completed: %d / %d[/b]\n[b]Stops left: %d[/b]\nOrigin included in the total.\n\n" % [p.completed,p.total,p.remaining]
		if p.skipped>0:text+="Skipped calls: %d (not counted as completed)\n" % p.skipped
		if p.complete:text+="[b]Journey complete[/b]\n"+p.get("depot_status","")
		else:
			if not p.current.is_empty():text+="Currently at: "+p.current+"\n"
			text+="[b]Next stop: "+p.next_name+"[/b]\n"
			if p.missed:text+="This call was not recorded. Stop with the full train at the platform, or use the skip button to continue without credit for this call.\n"
			elif is_finite(p.distance_m):
				text+="Distance: %.1f km\n" % (p.distance_m/1000)
				if not str(p.get("held","")).is_empty():text+="Estimated time: "+str(p.held)+"\n"
				else:text+=("Estimated time: about %d in-game min\n" if p.waiting.is_empty() else "After clearance: about %d in-game min travel/dwell\n") % maxi(1,ceili(p.estimated_seconds/60))
			text+="Booked arrival: "+preload("res://sim/world_clock.gd").format_time(p.scheduled_arrival)+"\n"
			if not p.waiting.is_empty():text+="\n"+p.waiting+"\n"
			text+="\nEstimate uses the route distance and service speed. Driving and signal waits can change it."
	var passengers:=preload("res://sim/passenger_service.gd").snapshot(train)
	if not passengers.is_empty():
		text+="\n\n[b]Passengers aboard: %d[/b]\nBoarded: %d · Alighted: %d\n%s" % [passengers.onboard,passengers.boarded,passengers.alighted,passengers.phase.capitalize()]
	hud.show_modal("progress",labels_enabled,text)

func _close_progress() -> void:
	_set_paused(_paused_before_progress)
	hud.show_modal("pause" if paused else "",labels_enabled)

func _toggle_help() -> void:
	if hud.modal == "help":
		_close_help()
		return
	_paused_before_help = paused
	_set_paused(true)
	hud.controller_help = ControllerInput.HELP if controller==null or controller.tsw_layout else ControllerInput.LEGACY_HELP
	hud.scenario_brief = ScenarioBrief.describe(world, train, traffic_drive, dispatcher.auto_dispatch, dispatcher.hold_arrivals) if player_tied else on_foot.brief()
	hud.show_modal("help")


func _close_help() -> void:
	_set_paused(_paused_before_help)
	hud.show_modal("pause" if paused else "", labels_enabled)


func _request_action(action: String) -> void:
	_pending_action = action
	_set_paused(true)
	var descriptions := {"restart": "Restart the current services from the beginning.",
		"landing": "Return to the service selection screen.",
		"wap7": "Start the detailed WAP-7 with mixed ICF coaches.",
		"lhb": "Start the detailed WAP-7 with mixed LHB coaches.",
		"traffic": "Start six mixed passenger services and assign you a random train.",
		"quit": "Quit Train Game and return to the desktop."}
	var description: String = descriptions.get(action, "")
	if action.begins_with("route:"):
		description="Start the 277 km Kerala Coast via Alappuzha and TVC with 32 scheduled passenger services and dynamic priority dispatch." if action.ends_with("kerala_coast") else "Return to the fictional Southern corridor."
	if action.begins_with("fleet:"):
		description = "Start " + PortedStock.LABELS[action.trim_prefix("fleet:")] + "."
	description+="\nSave recovery & continue writes a verified recovery checkpoint first; resume it from Home → Continue journey or Saved journeys. Leave without saving writes nothing: the journey since your last save is lost."
	hud.show_modal("confirm", labels_enabled, description)


func _cancel_action() -> void:
	_pending_action = ""
	hud.show_modal("pause", labels_enabled)


func _confirm_action(discard: bool=false) -> void:
	var action := _pending_action
	if action.is_empty():return
	if not discard:
		var recovery: Dictionary=journey_tools.safeguard("Before "+action)
		if not recovery.ok:
			save_load.show("JOURNEY NOT SAVED",recovery.reason+"\n\nYou are still in this journey. Retry the recovery save, or explicitly leave without saving.",[["Stay in this journey","cancel"],["Retry recovery save","confirm"],["Leave without saving","confirm_discard"]])
			hud.save_menu.back_action="cancel"
			return
	_pending_action = ""
	if action=="landing" or (action=="restart" and (not _prepared_id.is_empty() or _prepared_time>=0)):
		var timeline: bool=action=="restart" and _prepared_time>=0
		if timeline:get_tree().set_meta("timeline_clock",_prepared_time)
		elif action=="restart":
			get_tree().set_meta("launch_service",_prepared_id);get_tree().set_meta("launch_passenger",_prepared_passenger)
			get_tree().set_meta("launch_depot",_prepared_depot)
			get_tree().set_meta(ChaosWords.RESTART,ChaosWords.level_of(world))
		_return_to_landing(timeline)
		return
	if action != "restart" and get_tree().has_meta("service_pack"): get_tree().remove_meta("service_pack")
	if action.begins_with("route:"):
		get_tree().set_meta("route",action.trim_prefix("route:"))
		get_tree().set_meta("traffic_drive",true)
		get_tree().set_meta("imported_fleet","")
		get_tree().set_meta("traffic_seed",0 if action.ends_with("kerala_coast") else randi())
		get_tree().call_deferred("reload_current_scene")
		return
	if action in ["wap7","lhb"] or action.begins_with("fleet:"):
		get_tree().set_meta("route","southern_corridor")
	if action.begins_with("fleet:"):
		get_tree().set_meta("traffic_drive", false)
		get_tree().set_meta("imported_fleet", action.trim_prefix("fleet:"))
		get_tree().set_meta("wap7_drive", false)
		get_tree().set_meta("lhb_drive", false)
		get_tree().call_deferred("reload_current_scene")
		return
	match action:
		"traffic":
			get_tree().set_meta("traffic_drive", true)
			get_tree().set_meta("traffic_seed", randi())
			get_tree().set_meta("imported_fleet", "")
			get_tree().set_meta("wap7_drive", false)
			get_tree().set_meta("lhb_drive", false)
			get_tree().call_deferred("reload_current_scene")
		"restart": get_tree().reload_current_scene()
		"wap7": _switch_scenario()
		"lhb": _switch_lhb()
		"quit": get_tree().quit()

func _return_to_landing(timeline: bool=false) -> void:
	_returning_menu=true;_set_paused(true);set_process(false);cam.set_process(false)
	hud.save_menu={title="RETURNING TO SERVICES",body="Finishing nearby scenery work…",options=[]}
	hud.show_modal("saved_games");controller.neutralize()
	# GPU uploads must finish while the render loop is alive, before tree teardown.
	if geographic_drive:
		wv.queue.clear()
		var began:=Time.get_ticks_msec()
		while time_skip._scenery_busy() or not wv._activating.is_empty():
			wv.update();wv.queue.clear()
			await get_tree().process_frame
			if Time.get_ticks_msec()-began>120000:
				_returning_menu=false;set_process(true);cam.set_process(true)
				hud.show_modal("pause");hud.toast("Scenery is still busy. Try returning to the menu again.",true);return
	get_tree().change_scene_to_file.call_deferred("res://game/launch_timeline.tscn" if timeline else "res://game/launch.tscn")


func _toggle_labels() -> void:
	labels_enabled = not labels_enabled
	wv.set_labels_visible(labels_enabled and cam.mode == CameraRig.Mode.OVERVIEW and not hud.clean_view)
	hud.toast("Track labels " + ("on" if labels_enabled else "off"))


func _toggle_clean() -> void:
	if not hud.clean_view:
		_desk_before_clean = dispatcher._root.visible
		dispatcher.set_open(false)
		hud.set_clean(true)
	else:
		hud.set_clean(false)
		dispatcher.set_open(_desk_before_clean and cam.mode == CameraRig.Mode.OVERVIEW)
	wv.set_labels_visible(labels_enabled and cam.mode == CameraRig.Mode.OVERVIEW and not hud.clean_view)


func _restore_ui() -> void:
	if hud.clean_view:
		hud.set_clean(false)
		wv.set_labels_visible(labels_enabled and cam.mode == CameraRig.Mode.OVERVIEW)


func _toggle_fullscreen() -> void:
	var error:=display_options.toggle()
	if hud==null:return
	if error!=OK:hud.toast("Display mode changed; setting could not be saved",true)
	elif hud.modal=="pause":hud.show_modal("pause",labels_enabled)


func _notification(what: int) -> void:
	if hud == null:
		return
	if controller != null:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT: controller.window_focus(false)
		elif what == NOTIFICATION_APPLICATION_FOCUS_IN: controller.window_focus(true)
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if time_skip!=null and time_skip.running():
			time_skip.request_quit();return
		_request_action("quit")
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and not paused and not benchmarking:
		# (A benchmark keeps running: its window may lose focus while it measures.)
		# Alt-tab cannot leave a manually driven train accelerating unattended.
		_set_paused(true)
		hud.show_modal("pause", labels_enabled)


func _visit_station(index: int) -> void:
	if index<0 or index>=world.stations.size(): return
	traffic_presentation.followed_service=""
	cam.follow_point=tv.overview_position
	var destination: Vector3=world.stations[index].origin
	if geographic_drive: destination-=wv.coordinate_origin
	cam.distance=175
	cam.pitch=-.55
	cam.jump_to(destination)
	# Geographic transfers snap the camera instead of travelling through 200 km.
	if geographic_drive: cam._blend=1.0
	_set_cab_visuals(false)
	dispatcher.set_open(false)


func _on_service_deleted(id: String) -> void:
	if id==train.id:return
	if traffic_presentation.followed_service==id:
		traffic_presentation.followed_service=""
		cam.follow_point=tv.overview_position;cam.follow=true;cam.free_flight=false
		cam.pivot=tv.overview_position();cam._blend=1.0
		cam._follow_anchor_valid=false
	traffic_presentation.release(id)
	train_motions.erase(id)
	_journey_refresh=0

func _view_train_only(id: String) -> void:
	if not world.trains.has(id) or world.trains[id].lifecycle != "active": return
	traffic_presentation.ensure_view(id)
	traffic_presentation.ensure_audio(id)
	traffic_presentation.followed_service=id
	cam.set_mode(CameraRig.Mode.OVERVIEW)
	_set_cab_visuals(false)
	cam.follow_point=train_views[id].overview_position
	cam.follow=true
	cam.distance=maxf(80,world.trains[id].length*.85)
	cam.pivot=train_views[id].overview_position()
	cam._blend=1.0
	if player_tied:hud.toast("Viewing "+id+" · still driving "+train.id+" · 4 returns to your pilot seat")
	else:hud.toast("Viewing "+id+" · "+("R3 or hold D-pad ←/→" if hud.controller_active else "4 or Tab")+" returns you on foot")

## The dispatcher's Take control (it then asks for the cab: `drive_requested`). From on
## foot too: the player is tied again, as the driver (docs/on-foot.md).
func _select_train(id: String) -> void:
	if not world.trains.has(id) or world.trains[id].lifecycle != "active":
		return
	if id == train.id:
		# Untied, the anchor itself can be taken: its cab follows.
		if not player_tied:
			if walker!=null: walker.stop()
			_tie()
		return
	traffic_presentation.followed_service=""
	if walker!=null: walker.stop()
	_tie()
	_adopt_train(id)
	cam.follow = true
	world.dispatcher().manual_service=id if traffic_drive else ""
	_set_cab_visuals(cam.mode == CameraRig.Mode.CAB)
	if cam.mode in [CameraRig.Mode.CAB, CameraRig.Mode.HEAD_OUT]:
		train.automatic = false
		if cam.mode == CameraRig.Mode.HEAD_OUT: dispatcher.set_open(false)
	elif cam.mode == CameraRig.Mode.PASSENGER:
		if _has_passengers(): _enter_passenger()
		else: _enter_cab()
	if geographic_drive:
		cam._blend=1.0
		cam.pivot=tv.overview_position()
		cam._follow_anchor_valid=false


func _pick(screen_pos: Vector2) -> void:
	var from: Vector3 = cam.project_ray_origin(screen_pos)
	var to: Vector3 = from + cam.project_ray_normal(screen_pos) * 6000.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	if hit.is_empty() or not hit.collider.has_meta("pick"):
		return
	var info: Dictionary = hit.collider.get_meta("pick")
	if info.kind == "signal":
		_restore_ui()
		dispatcher.set_open(true)
		dispatcher.select_signal(info.id, true)
	elif info.kind == "switch":
		_report(world.throw_switch(info.id), "Switch %s thrown" % info.id)


func _report(result: Dictionary, ok_text: String) -> void:
	hud.toast(ok_text if result.ok else result.reason)


func _switch_scenario() -> void:
	get_tree().set_meta("traffic_drive", false)
	get_tree().set_meta("imported_fleet", "icf")
	get_tree().set_meta("wap7_drive", false)
	get_tree().set_meta("lhb_drive", false)
	get_tree().call_deferred("reload_current_scene")


func _switch_lhb() -> void:
	get_tree().set_meta("traffic_drive", false)
	get_tree().set_meta("imported_fleet", "lhb")
	get_tree().set_meta("lhb_drive", false)
	get_tree().set_meta("wap7_drive", false)
	get_tree().call_deferred("reload_current_scene")


func _available_train() -> bool:
	# Every way into "your" train's cab, windows and seats asks here first: on no train
	# there is none (docs/on-foot.md). The keys and buttons ask game/on_foot.gd themselves.
	if not player_tied:
		on_foot.refuse("pilot");return false
	if train.lifecycle=="active":return true
	hud.toast("This service is off the railway · choose an active train in Dispatch",true)
	return false

func _passenger_head_out() -> bool:
	return cam.mode==CameraRig.Mode.HEAD_OUT and tv.get("passenger_head_out")==true

func _passenger_seated() -> bool:
	return _has_passengers() and tv.passenger_seat and (cam.mode==CameraRig.Mode.PASSENGER or _passenger_head_out())

func _passenger_seating_changed() -> void:
	if _passenger_seated():
		train.automatic=true
		if passenger_bookmark!=null:passenger_bookmark.remember()
	_drive_keys_armed=false
	if controller!=null:controller.neutralize()

func _has_passengers() -> bool:
	if train.lifecycle!="active" or preload("res://sim/stock/ported_stock.gd").light_engine(train.stock_kind):return false
	return train != null and (train.stock_kind == "lhb" or (train.stock_kind.begins_with("ported:") and train.stock_kind.trim_prefix("ported:") in preload("res://sim/stock/ported_stock.gd").CHOICES))
