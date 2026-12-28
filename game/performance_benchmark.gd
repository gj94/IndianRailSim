extends Node
## Portable opt-in instrumentation. Raw samples include loading and streaming.
## Buffered CSV writes and screenshots occur outside measured intervals.
var game
var report:={}
var output:="user://performance-benchmark.json"
var _csv: FileAccess
var _quick:=false
## From Home, the shorter run: the arrival alone, without fast-forward.
var _arrival_only:=false
var _parts:={}
var _last:=0
var _pipeline_monitors:=[]
var _render_timing:=preload("res://game/render_telemetry.gd").new()
## `--benchmark-passes`: the GPU time of each render pass (the renderer's own timestamps),
## summed per pass name each frame, kept per case as medians and 95th percentiles.
var _passes:=false
var _pass_frames:={}
var _pass_frame_seen:=-1
var _pass_list:=[]
## Asked for from the Home screen: the player's own graphics, results kept in the
## user folder, a line on screen saying where it has got to, Esc to stop, and Home
## again at the end with the results.
const FOLDER:="user://benchmarks"
const KEPT:=12
## The run from Home (the user, 5 Dec 2026: "a train pulling into a station with more
## trains in it already ... the camera changes from cab view to outside head out view
## and then the camera is rotated to look at the back of the train. All while train is
## under AI control"), then fast-forward.
## Chosen on the 458-service day as re-made with the late-train rules (24 Dec 2026) and followed in under
## AI (tools/follow_benchmark_arrival.gd, tests/test_benchmark_arrival.gd): the express M069, 3.3 km out of
## Ernakulam Junction at 79 km/h, in without a stop and at its platform after 3.2 min with three trains
## standing there. Reports made before R128 do not compare. (M035 at 15:05, R127's train: on this day 250 m
## from its stop; at 15:00 it stands 4.3 km out. L004 at 10:40 also runs straight in and finds three, in 5.6 min;
## V013 into Thiruvananthapuram Central at 14:00 finds three, in 2.9 min.)
## On earlier days: (V009 at 12:50 also runs straight in, in 2.5 min; M127 into
## Shoranur Junction at 12:20 and M092 at 09:30 find two. M071 at 14:35 on R125's day: one train
## standing on this one. M117 at 17:00 and L096 at 13:10 on R125's day. V004 at 10:55 on the
## 463-service day, R124: held 1.2 km out behind L147 on this one. (L112
## at 10:30 also runs straight in, in 7 min; L114 at 13:35 and M011 into Thiruvananthapuram Central
## at 19:20 find one train. L114 at 13:40 on the 479-service day, R122-R123. M044 at 14:00 also
## runs straight in but finds two; M068 at 09:30 is held 40 s outside. V006 into Shoranur Junction
## at 15:20 on R121's day: its next call is elsewhere on this one. V002 into Ernakulam Junction at 08:45
## on R118-R120's day: its next call is elsewhere on this one. V008 at 16:05 on R115-R117's day: it
## is 12 km out at that time on this one; S028 at 16:05 found one train standing; M092 at 13:45 and
## L190 at 14:40 are held on the way in. M108 at 09:55 was held 1.2 km out and found one; V001 into Ernakulam
## Junction at 07:20 on the 446-service day, R109-R114; S023 into Thiruvananthapuram Central at
## 08:50 until R108's day.)
## Those are the figures for a day without a card. A day installed since then names its own
## arrival on it (`benchmark` in the day's starts/day.json, tools/choose_benchmark_arrival.gd).
const ARRIVAL_BEFORE:={clock="13:10",service="M069",station="Ernakulam Junction"}
static var ARRIVAL: Dictionary=arrival_of(preload("res://persistence/operating_days.gd").definition("round_the_clock"))
static func arrival_of(day: Dictionary) -> Dictionary:
	var named=preload("res://persistence/operating_days.gd").card(day.starts).get("benchmark",{})
	return named if named is Dictionary and named.has_all(["clock","service","station"]) else ARRIVAL_BEFORE
const VIEWS:={arrival_cab="Cab view, running in to the station",arrival_head_out="Head out, entering the platforms",
	arrival_looking_back="Looking back along the train, coming to a stand",
	day_fast_forward_x8="Fast-forward ×8",day_fast_forward_x16="Fast-forward ×16"}
## Development cases (`--benchmark-only`, `--benchmark-watch`, `--benchmark-service`): named
## in a report, not part of the run from Home.
const OTHER_VIEWS:={day_cab_static="Cab view, standing",day_live_cab="Cab view, running",
	day_ers_wide="Ernakulam Junction, paused",day_ers_live="Ernakulam Junction, trains running",
	day_srr_wide="Shoranur Junction, paused",day_srr_live="Shoranur Junction, trains running",
	day_clt_wide="Kozhikode, paused",day_clt_live="Kozhikode, trains running",
	day_ktym_wide="Kottayam, paused",day_ktym_live="Kottayam, trains running"}
## Where the camera changes, in metres still to run to the stopping place, and how long the
## last view is held once the train stands.
const HEAD_OUT_AT:=900.0
const LOOK_BACK_AT:=300.0
const STAND_SECONDS:=20.0
const TURN_SECONDS:=3.0
var _home:=false
var _cancelled:=false
var _banner: Label
var _stage:=0
var _vsync_before:=DisplayServer.VSYNC_ENABLED
var _fps_before:=0
const HEADER:="ticks_us,unix_time,phase,frame_ms,gpu_ms,render_cpu_ms,engine_process_ms,engine_physics_ms,game_main_ms,simulation_ms,train_ms,crowd_ms,world_ms,hud_ms,audio_control_ms,draw_calls,primitives,gpu_bytes,texture_bytes,buffer_bytes,static_memory_bytes,nodes,resources,active_workers,queued_jobs,activating_chunks,resident_chunks,warm_chunks,cache_hits,completed_jobs,loading,presented_trains,simulated_trains,simulation_time,train_speed_mps,camera_x,camera_y,camera_z,pipeline_compilations"

## The benchmark runs inside the shipped operating day, from its prepared
## five-minute state at 08:00 (`--benchmark-day=HH:MM` picks another): real
## traffic, real dispatcher load, the whole map. Until R73 it measured a
## separate 32-service scenario at two stations.
static func day_clock() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--benchmark-day="):return arg.trim_prefix("--benchmark-day=")
	return ARRIVAL.clock

## The prepared start for that run, or {} (also when the state cannot be loaded).
static func prepared_day_start() -> Dictionary:
	# `--benchmark-service=L022`: that service's own prepared start, as the service
	# browser loads it (the player's train standing at its origin, chosen to drive).
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--benchmark-service="):
			var id:=arg.trim_prefix("--benchmark-service=")
			const Starts:=preload("res://persistence/service_starts.gd")
			var catalogue:=Starts.catalogue()
			if not catalogue.ok:push_error("Benchmark service: "+str(catalogue.reason));return {}
			for row: Dictionary in catalogue.data.services:
				if row.id!=id:continue
				var result:=Starts.load_start(row)
				if not result.ok:push_error("Benchmark service: "+str(result.reason));return {}
				Starts.select(result.world,id)
				return {world=result.world,service=id,mode="ride",timetable_id="round_the_clock",passenger_start=false}
			push_error("Benchmark service: no prepared start for "+id);return {}
	var text:=day_clock()
	const Times:=preload("res://persistence/railway_times.gd")
	var catalogue:=Times.catalogue()
	if not catalogue.ok:
		push_error("Benchmark day: "+str(catalogue.reason));return {}
	var clock:=preload("res://sim/world_clock.gd").parse_time(text)
	for row: Dictionary in catalogue.data.states:
		if absf(row.clock-clock)>.5:continue
		var restored:=Times.load_state(row)
		if not restored.ok:
			push_error("Benchmark day: "+str(restored.reason));return {}
		var w: RailWorld=restored.world
		# The observer rides the fastest running service: the same one every run. At the
		# arrival's own time it rides the arriving train.
		var chosen:="";var fastest:=-1.0
		for t: Train in Times.available(w):
			if t.speed>fastest or (t.speed==fastest and t.id<chosen):
				fastest=t.speed;chosen=t.id
		if text==ARRIVAL.clock and Times.available(w).any(func(t):return t.id==ARRIVAL.service):chosen=ARRIVAL.service
		# Development: `--benchmark-day=16:15 --benchmark-observer=V008` rides that service
		# into its next station from that time (trying out another arrival).
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--benchmark-observer=") and Times.available(w).any(func(t):return t.id==arg.trim_prefix("--benchmark-observer=")):chosen=arg.trim_prefix("--benchmark-observer=")
		if chosen.is_empty():
			push_error("Benchmark day: no running service at "+text);return {}
		return {world=w,service=chosen,mode="ride",timetable_id="round_the_clock",passenger_start=false}
	push_error("Benchmark day: no prepared state at "+text)
	return {}

func run(owner) -> void:
	game=owner
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--benchmark-output="):output=arg.trim_prefix("--benchmark-output=")
		if arg=="--benchmark-quick":_quick=true
		if arg=="--benchmark-arrival-only":_arrival_only=true
		if arg=="--benchmark-passes":_passes=true
	var asked: Dictionary=get_tree().get_meta("benchmark_request",{})
	if not asked.is_empty():
		_home=true;_quick=asked.get("quick",false)==true;_arrival_only=asked.get("arrival_only",false)==true
		DirAccess.make_dir_recursive_absolute(FOLDER)
		output=FOLDER+"/benchmark-"+Time.get_datetime_string_from_system().replace(":","").replace("-","").replace("T","-")+".json"
		_vsync_before=DisplayServer.window_get_vsync_mode();_fps_before=Engine.max_fps
		_build_banner()
	# A window behind others is slowed by Windows and the driver: ask to be in front
	# (the launcher also asks, and keeps the process unthrottled).
	if DisplayServer.get_name()!="headless":DisplayServer.window_move_to_foreground()
	var csv_path:=output.get_basename()+"-frames.csv"
	_csv=FileAccess.open(csv_path,FileAccess.WRITE)
	if _csv==null:push_error("Cannot write benchmark frames: "+csv_path);get_tree().quit(1);return
	# `--benchmark-as-played`: the player's own V-sync and frame cap stay, and nothing is
	# asked of the renderer while measuring (each question is a round trip to the render
	# thread and disturbs the pacing it is meant to measure). GPU time, draw calls and
	# memory then read zero; frame pacing comes from the frame tracer's presentation times.
	_as_played="--benchmark-as-played" in OS.get_cmdline_user_args()
	if not _as_played:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps=0
	# GPU and render CPU time are read on the render thread itself (render_telemetry.gd):
	# no round trip, so they stay on as played.
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	DisplayServer.window_move_to_foreground()
	for name in ClassDB.class_get_integer_constant_list("Performance"):
		if "PIPELINE_COMPILATIONS" in name:_pipeline_monitors.append({name=name,id=ClassDB.class_get_integer_constant("Performance",name)})
	var pipeline_names:=PackedStringArray(_pipeline_monitors.map(func(m):return m.name))
	_csv.store_line(HEADER+",window_focused,window_mode"+(","+",".join(pipeline_names) if not pipeline_names.is_empty() else ""))
	var settings:={}
	for property in ProjectSettings.get_property_list():
		if str(property.name).begins_with("rendering/"):settings[property.name]=ProjectSettings.get_setting(property.name)
	report={schema=2,complete=false,startup=preload("res://game/startup_trace.gd").rows,quick_validation=_quick,arrival_only=_arrival_only,utc_start=Time.get_datetime_string_from_system(true),unix_start=Time.get_unix_time_from_system(),
		adapter=RenderingServer.get_video_adapter_name(),vendor=RenderingServer.get_video_adapter_vendor(),
		api=RenderingServer.get_video_adapter_api_version(),method=RenderingServer.get_current_rendering_method(),
		logical_cpus=OS.get_processor_count(),engine=Engine.get_version_info(),os=OS.get_name(),debug_build=OS.is_debug_build(),
		unavailable_metrics=[] if OS.is_debug_build() else ["static_memory_bytes"],
		monitor_note="Some built-in engine counters refresh up to one second late; wall-clock frame timing and custom stage timings are per frame.",
		render_timing_note="Asynchronous render-thread readback; GPU/CPU render samples may lag the main-thread frame. No main-thread timing getter barriers.",
		engine_arguments=OS.get_cmdline_args(),
		resolution=[get_window().size.x,get_window().size.y],viewport_size=get_viewport().get_visible_rect().size,
		render_target_size=[get_viewport().get_texture().get_width(),get_viewport().get_texture().get_height()],
		refresh_hz=DisplayServer.screen_get_refresh_rate(),vsync=DisplayServer.window_get_vsync_mode(),
		streaming_profile=game.wv.performance,rendering_settings=settings,
		graphics_preferences=game.graphics_options.values.duplicate(),graphics_preset=game.graphics_options.preset_name(),
		graphics_note="High baseline unless --benchmark-saved-graphics; benchmark always disables V-sync and frame cap.",
		initialization_ms=Time.get_ticks_msec(),traffic_seed=0,raw_frames=csv_path,
		pipeline_monitor_names=_pipeline_monitors.map(func(m):return m.name),cases=[]}
	_write()
	game._set_paused(true);game.hud.show_modal("")
	if not await _settle("startup"):return
	report.ready_ms=Time.get_ticks_msec()
	if get_tree().has_meta("benchmark_save"):await _saved_journey()
	else:await _operating_day()
	report.train_builds=game.traffic_presentation.builds.slow
	report.complete=not report.has("error") and not _cancelled;report.finished_ms=Time.get_ticks_msec()
	if _cancelled:report.cancelled=true
	_write();_csv.close()
	print("BENCHMARK_COMPLETE ",ProjectSettings.globalize_path(output))
	if _home:
		_finish_home();return
	# This runner belongs to game, so queue shutdown after all results are saved.
	get_tree().quit(0 if report.complete else 1)

func _build_banner() -> void:
	const Look:=preload("res://game/menu_theme.gd")
	var layer:=CanvasLayer.new();layer.layer=40;add_child(layer)
	var panel:=PanelContainer.new();layer.add_child(panel)
	# Lower right: the one corner nothing else uses. (Top centre ran under the driver's
	# strip on the real screen; bottom centre sat on the loading screen's words.)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal=Control.GROW_DIRECTION_BEGIN;panel.grow_vertical=Control.GROW_DIRECTION_BEGIN
	panel.offset_right=-16;panel.offset_bottom=-104;panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var box:=Look.glass(12,.90,12);box.content_margin_left=22;box.content_margin_right=22
	panel.add_theme_stylebox_override("panel",box)
	_banner=Look.label(panel,"Benchmark  ·  getting ready  ·  Esc stops it",16,Look.TEXT)
	_banner.add_theme_font_override("font",Look.font(500))

func _announce(label: String) -> void:
	if _banner==null or _cancelled:return
	var total:=3 if _arrival_only else VIEWS.size()
	if VIEWS.has(label):_stage+=1
	var title: String=VIEWS.get(label,"moving to the next view")
	_banner.text="Benchmark  ·  %d of %d  ·  %s  ·  Esc stops it" % [clampi(_stage,1,total),total,title]

func _input(event: InputEvent) -> void:
	if not _home or _cancelled:return
	var stop: bool=(event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE) or (event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_B)
	if not stop:return
	_cancelled=true;get_viewport().set_input_as_handled()
	if _banner!=null:_banner.text="Benchmark  ·  stopping…"

## Home again, with what was measured. The game is left as it was found: the
## player's frame cap and V-sync, and none of the benchmark's switches.
func _finish_home() -> void:
	var result:=summary(report)
	result.file=ProjectSettings.globalize_path(output)
	var note:=FileAccess.open(output.get_basename()+"-summary.json",FileAccess.WRITE)
	if note!=null:
		note.store_string(JSON.stringify(result,"\t"));note.close()
	_prune()
	for key in ["benchmark","benchmark_day","benchmark_request","traffic_seed","prepared_start"]:
		if get_tree().has_meta(key):get_tree().remove_meta(key)
	get_tree().set_meta("benchmark_result",result)
	DisplayServer.window_set_vsync_mode(_vsync_before);Engine.max_fps=_fps_before
	game._set_time_scale(1)
	if _banner!=null:
		_banner.get_parent().get_parent().queue_free();_banner=null
	game._return_to_landing()

## Keeps the newest runs; a run is its report, its frames and its notes.
static func _prune() -> void:
	var names:=Array(DirAccess.get_files_at(FOLDER)).filter(func(n):return n.ends_with("-summary.json"))
	names.sort();names.reverse()
	for old: String in names.slice(KEPT):
		var stem:=old.trim_suffix("-summary.json")
		for suffix in ["-summary.json",".json","-frames.csv","-jobs.json"]:DirAccess.remove_absolute(FOLDER+"/"+stem+suffix)

## What a person wants from a report: a frame rate for each view, how bad the
## worst moments were, and what fast-forward really reached.
static func summary(source: Dictionary) -> Dictionary:
	var views:=[];var forward:=[]
	for case: Dictionary in source.get("cases",[]):
		var label: String=case.get("view","")
		if not (VIEWS.has(label) or OTHER_VIEWS.has(label)) or case.get("cut_short",false):continue
		var frame: Dictionary=case.metrics.frame_ms
		var median:=maxf(.001,float(frame.median));var slow:=maxf(.001,float(frame.p99))
		var row:={view=label,name=VIEWS.get(label,OTHER_VIEWS.get(label,label)),fps=1000.0/median,low=1000.0/slow,median_ms=median,p99_ms=slow,frames=int(case.get("frames",0))}
		if case.has("fast_forward"):
			row.asked=int(case.fast_forward.requested);row.reached=float(case.fast_forward.achieved)
			row.paced=case.fast_forward.get("paced",false)==true;forward.append(row)
		else:views.append(row)
	var day: Dictionary=source.get("operating_day",{})
	return {when=str(source.get("utc_start","")),unix=float(source.get("unix_start",0)),quick=source.get("quick_validation",false),arrival_only=source.get("arrival_only",false),
		complete=source.get("complete",false),cancelled=source.get("cancelled",false),error=str(source.get("error","")),
		adapter=str(source.get("adapter","")),resolution=source.get("resolution",[]),preset=str(source.get("graphics_preset","")),
		core=str(day.get("simulation_core","")),services=int(day.get("services",0)),clock=str(day.get("clock","")),
		build=preload("res://game/build_version.gd").current(),views=views,fast_forward=forward}

## Earlier runs, newest first.
static func history(limit: int=6) -> Array:
	var rows:=[]
	if not DirAccess.dir_exists_absolute(FOLDER):return rows
	var names:=Array(DirAccess.get_files_at(FOLDER)).filter(func(n):return n.ends_with("-summary.json"))
	names.sort();names.reverse()
	for entry: String in names.slice(0,limit):
		var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(FOLDER+"/"+entry))
		if parsed is Dictionary and parsed.has("views"):rows.append(parsed)
	return rows

## A saved journey for `--benchmark-save=<slot>`: the restored railway and session,
## or nothing if the slot cannot be read.
static func saved_journey(slot: String) -> Dictionary:
	var read: Dictionary=preload("res://persistence/save_store.gd").new().read_slot(slot,false)
	if not read.ok:
		push_error("Benchmark: save slot %s cannot be read: %s" % [slot,read.get("reason","")]);return {}
	var result: Dictionary=preload("res://sim/world_snapshot.gd").restore(read.data.checkpoint)
	if not result.ok:
		push_error("Benchmark: save slot %s cannot be restored: %s" % [slot,result.get("reason","")]);return {}
	return result

## The saved journey as the player left it: its train, seat and view, standing
## for eight seconds and then running for a minute.
func _saved_journey() -> void:
	report.saved_journey={simulation_hz=Engine.physics_ticks_per_second,slot=str(get_tree().get_meta("benchmark_save")),clock=game.world.clock_seconds(),service=game.train.id,
		service_name=game.train.service_name,active_trains=game.world.active_trains().size(),camera_mode=game.cam.mode,
		simulation_core="native" if RailWorld.native_core and preload("res://sim/native_core.gd").available() else "script"}
	if _passes:report.transparent=transparent_census(game,game.cam)
	await _capture("save_paused",8)
	game._set_paused(false)
	await _capture_frames()
	await _capture("save_live",20 if "--benchmark-short" in OS.get_cmdline_user_args() else 60)
	report.cases[-1].presented_trains=game.train_views.size()
	report.saved_journey.events=game.world.events.size()
	report.saved_journey.step_in_draw=game.step_in_draw
	report.saved_journey.steps=game.step_count
	report.saved_journey.step_ms_mean=game.step_ms_total/maxf(1.0,game.step_count)
	report.saved_journey.step_wait_ms_mean=game.step_wait_ms_total/maxf(1.0,game.step_count)
	report.saved_journey.clock_end=game.world.clock_seconds()
	report.saved_journey.train_s=[game.train.path[0].edge,game.train.head_s,game.train.speed]
	game._set_paused(true)
	_write()

## The shipped day: a cab stretch with every service running, the busiest
## stations of the three lines, then fast-forward at x8 and x16 with the rate
## actually achieved.
func _operating_day() -> void:
	if not get_tree().get_meta("benchmark_day",false):
		report.error="The prepared operating day could not be loaded";return
	report.operating_day={clock=day_clock(),services=game.world.trains.size(),active_trains=game.world.active_trains().size(),
		observer=game.train.id,observer_service=game.train.service_name,step_in_draw=game.step_in_draw,step_pacing=game.step_pacer.enabled,
		simulation_core="native" if RailWorld.native_core and preload("res://sim/native_core.gd").available() else "script"}
	# `--benchmark-only=ers,srr` measures just those stations: no cab stretch, no fast-forward.
	var only: Array=[]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--benchmark-only="):only=Array(arg.trim_prefix("--benchmark-only=").to_upper().split(",",false))
	report.operating_day.only=only
	# `--benchmark-watch=:900` (no station): the game's own camera and the player's own
	# train as the journey starts, the day running for that many seconds.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--benchmark-watch=:"):
			game._set_paused(false)
			for ablate in OS.get_cmdline_user_args():
				if ablate.begins_with("--benchmark-sound-ablate="):_ablate_cycles(ablate.get_slice("=",1))
				if ablate.begins_with("--benchmark-sound-probe="):_sound_probe(float(ablate.get_slice("=",1)))
			await _capture("watch_start",float(arg.get_slice(":",1)))
			report.cases[-1].clock_end=game.world.clock_text()
			game._set_paused(true)
			_write();return
	game._pilot_camera();game.train.automatic=true
	# `--benchmark-watch=TVC:900`: an overview of that station from above, the day running
	# at normal speed for that many seconds, every frame recorded (trains arriving and
	# leaving). Nothing else is measured.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--benchmark-watch="):
			var code: String=arg.trim_prefix("--benchmark-watch=").get_slice(":",0).to_upper()
			var seconds: float=float(arg.get_slice(":",1)) if ":" in arg else 900.0
			var found: Array=game.world.stations.filter(func(s):return s.code==code)
			if found.is_empty():report.error="No station "+code;_write();return
			game._visit_station(game.world.stations.find(found[0]))
			if not await _settle("watch_"+code.to_lower()):return
			# A free camera standing in the station: on the middle of its first platform
			# road, 6 m up, looking along the platforms, as a player waiting there sees it.
			var station: Dictionary=found[0]
			var road: String=station.platform_tracks[0]
			var length: float=game.world.graph.edges[road].length
			var p: Vector3=game.world.graph.position_relative(road,length*.5,game.wv.coordinate_origin)
			var f: Vector3=game.world.graph.tangent(road,length*.5,1);f.y=0;f=f.normalized()
			var eye: Vector3=p+f.cross(Vector3.UP)*-6.0+Vector3.UP*6.0
			game.cam.enter_free(eye,(p+f*120.0+Vector3.UP*2.0-eye).normalized());game._set_cab_visuals(false)
			game._set_paused(false)
			await _capture("watch_"+code.to_lower(),seconds)
			report.cases[-1].clock_end=game.world.clock_text()
			game._set_paused(true)
			_write();return
	# The run from Home: the arrival, then fast-forward.
	var development:=not only.is_empty() or Array(OS.get_cmdline_user_args()).any(func(a):return a.begins_with("--benchmark-service=") or a.begins_with("--benchmark-drive="))
	if not development:
		if _passes:report.transparent=transparent_census(game,game.cam);report.gi_census=gi_census(game,game.cam)
		await _arrival()
		game._set_paused(true)
		if _cancelled or _arrival_only:
			_write();return
	# "CAB" in `--benchmark-only` measures the cab cases (with the others named).
	if development and (only.is_empty() or "CAB" in only):
		if _passes:report.transparent=transparent_census(game,game.cam);report.gi_census=gi_census(game,game.cam)
		await _capture("day_cab_static",8)
		game._set_paused(false)
		await _capture_frames()
		var cab_seconds:=20.0 if "--benchmark-short" in OS.get_cmdline_user_args() else 60.0
		# With `--benchmark-sound-ablate=SECONDS` the running cab is profiled too, one
		# cycle through the sound families (game/sound_ablation.gd).
		for ablate in OS.get_cmdline_user_args():
			if ablate.begins_with("--benchmark-sound-ablate="):
				var step:=float(ablate.get_slice("=",1).get_slice("@",0).get_slice(",",0))
				cab_seconds=step*preload("res://game/sound_ablation.gd").KINDS.size()+2
				report.sound_ablation=[];_ablate_cycle(step)
		# `--benchmark-drive=210` (with `--benchmark-service=V011 --benchmark-only=CAB`):
		# the standard driving stretch, counted from the moment the train starts
		# moving, not from boarding. Waits for the departure first (15 minutes at most).
		for drive in OS.get_cmdline_user_args():
			if drive.begins_with("--benchmark-drive="):
				cab_seconds=float(drive.get_slice("=",1))
				var waiting:=Time.get_ticks_msec()
				while absf(game.train.speed)<.5 and Time.get_ticks_msec()-waiting<900000:await get_tree().process_frame
				report.drive={service=game.train.id,seconds=cab_seconds,waited_s=(Time.get_ticks_msec()-waiting)/1000.0,
					moving=absf(game.train.speed)>=.5,clock=game.world.clock_text()}
		await _capture("day_live_cab",cab_seconds)
		game._set_paused(true)
	var placement:=preload("res://game/coastal_station_placement.gd")
	for code: String in ["ERS","SRR","CLT","KTYM"]:
		if only.is_empty() or code not in only:continue
		var found: Array=game.world.stations.filter(func(s):return s.code==code)
		if found.is_empty():continue
		var station: Dictionary=found[0]
		var label:="day_"+code.to_lower()
		game._visit_station(game.world.stations.find(station))
		if not await _settle(label):return
		var site: Dictionary=placement.site(game.world,station,game.wv.coordinate_origin)
		game.cam.pivot=site.position-site.right*18
		game.cam.yaw=atan2(-site.right.x,-site.right.z)
		game.cam.distance=75;game.cam.pitch=-.36;game.cam._blend=1
		await _capture(label+"_wide",8)
		report.cases[-1].presented_trains=game.train_views.size()
		game._set_paused(false)
		await _capture(label+"_live",20)
		report.cases[-1].presented_trains=game.train_views.size()
		game._set_paused(true)
		if _cancelled:return
	if development:
		_write();return
	game._pilot_camera()
	if not await _settle("day_cab_return"):return
	# "Return to x1 when a signal clears" would end the measurement early when the observed
	# train waits at a red signal (R101's day at 08:00: x8 measured x5.2), so it is off here.
	var normal_on_clear: bool=game.journey_tools.normal_on_clear
	game.journey_tools.normal_on_clear=false
	for rate: int in [8,16]:
		if _cancelled:break
		game._set_time_scale(rate);game.hud.show_modal("");game._set_paused(false)
		game.step_pacer.reset_stats()
		await _capture("day_fast_forward_x%d" % rate,20)
		var case: Dictionary=report.cases[-1]
		var wall: float=(case.last[0]-case.first[0])*.000001
		var simulated: float=case.last[33]-case.first[33]
		# With pacing (game/step_pacer.gd) a busy railway reaches less than asked and the
		# frames stay short; `pacing` says how often a frame's railway time was cut.
		case.fast_forward={requested=rate,achieved=simulated/maxf(.001,wall),simulated_seconds=simulated,wall_seconds=wall,active_trains=game.world.active_trains().size(),
			paced=game.step_pacer.enabled,pacing=game.step_pacer.stats()}
		case.fast_forward.ended_at=game.time_scale
		game._set_paused(true)
	game.journey_tools.normal_on_clear=normal_on_clear
	game._set_time_scale(1);game.hud.show_modal("")
	_write()

## Metres from the observed train's head to a stopping place, straight across: cheap
## enough to ask every frame, and a station is straight enough for it.
func _to_go(stop: Dictionary) -> float:
	var graph=game.world.graph;var t: Train=game.train
	var origin: Vector3=game.wv.coordinate_origin
	return graph.position_relative(t.path[0].edge,t.head_s,origin).distance_to(graph.position_relative(stop.block,float(stop.s),origin))

## Which side of the observed train most of the other trains near the stopping place
## are on (-1 left, 1 right): the head goes out on that side.
func _busy_side(stop: Dictionary) -> Dictionary:
	var graph=game.world.graph;var t: Train=game.train
	var origin: Vector3=game.wv.coordinate_origin
	var here: Vector3=graph.position_relative(t.path[0].edge,t.head_s,origin)
	var place: Vector3=graph.position_relative(stop.block,float(stop.s),origin)
	var forward: Vector3=graph.tangent(t.path[0].edge,t.head_s,t.path[0].dir);forward.y=0;forward=forward.normalized()
	var right: Vector3=forward.cross(Vector3.UP)
	var left_count:=0;var right_count:=0
	for other: Train in game.world.active_trains():
		if other==t or other.path.is_empty():continue
		var at: Vector3=graph.position_relative(other.path[0].edge,other.head_s,origin)
		if at.distance_to(place)>1200.0:continue
		if (at-here).dot(right)>0:right_count+=1
		else:left_count+=1
	return {side=1 if right_count>left_count else -1,left=left_count,right=right_count}

## The arrival: the observed service runs in to its next call at the station under
## the AI. Cab view until HEAD_OUT_AT metres from the stopping place, the head out
## from there, turned to look back along the train from LOOK_BACK_AT until it has
## stood STAND_SECONDS. Each view is a case of its own.
func _arrival() -> void:
	var t: Train=game.train;var tt=t.timetable
	var call:=-1
	if tt!=null:
		# The arrival's own train runs to its station; any other observer (trying out another
		# arrival) to its next call. A name alone found V001's call 171 km on (R109's trial).
		if t.id==ARRIVAL.service:
			for i in range(tt.index,tt.stops.size()):
				if tt.stops[i].name==ARRIVAL.station:
					call=i;break
		# Any other day or time: the next call that is a station.
		if call<0:
			for i in range(tt.index+(1 if tt.at_stop else 0),tt.stops.size()):
				if not tt.stops[i].has("boundary"):
					call=i;break
	if call<0:
		report.error="The observed service has no station call ahead";return
	var stop: Dictionary=tt.stops[call]
	report.arrival={service=t.id,service_name=t.service_name,station=stop.name,call=call,clock_start=game.world.clock_text(),to_go_start=_to_go(stop)}
	var arrived:=func():return (tt.at_stop and tt.index==call) or tt.index>call
	game._pilot_camera();t.automatic=true
	game._set_paused(false)
	await _capture_frames()
	await _capture_until("arrival_cab",func():return _to_go(stop)<=HEAD_OUT_AT or arrived.call(),420.0)
	report.cases[-1].presented_trains=game.train_views.size()
	if _cancelled:return
	var busy:=_busy_side(stop)
	report.arrival.merge({head_out_clock=game.world.clock_text(),side=busy.side,trains_left=busy.left,trains_right=busy.right})
	game._head_out_camera(busy.side,false)
	await _capture_until("arrival_head_out",func():return _to_go(stop)<=LOOK_BACK_AT or arrived.call(),300.0)
	report.cases[-1].presented_trains=game.train_views.size()
	if _cancelled:
		game._pilot_camera();return
	# Turned outwards and round, to look back past the train's own side.
	var turned:=-float(busy.side)*3.0
	var stood:=[-1.0]
	report.arrival.look_back_clock=game.world.clock_text()
	var has_stood:=func():
		if t.speed>.05:stood[0]=-1.0
		elif stood[0]<0:stood[0]=Time.get_ticks_msec()*.001
		return stood[0]>=0 and Time.get_ticks_msec()*.001-stood[0]>=STAND_SECONDS
	var turn:=func(elapsed: float):game.cam._look=Vector2(turned*smoothstep(0.0,TURN_SECONDS,elapsed),0)
	await _capture_until("arrival_looking_back",has_stood,300.0,turn)
	report.cases[-1].presented_trains=game.train_views.size()
	report.arrival.merge({clock_end=game.world.clock_text(),stood=stood[0]>=0,to_go_end=_to_go(stop)})
	game.cam._look=Vector2.ZERO
	game._pilot_camera()

## Measures `label` until `done` says so, `limit` seconds at most; `each` runs every
## frame with the seconds since the case began (a camera move).
func _capture_until(label: String,done: Callable,limit: float,each: Callable=Callable()) -> void:
	var began:=Time.get_ticks_msec()
	var samples:=[];_last=Time.get_ticks_usec()
	_announce(label)
	while true:
		await get_tree().process_frame
		samples.append(_sample(label))
		var elapsed:=(Time.get_ticks_msec()-began)*.001
		if each.is_valid():each.call(elapsed)
		if _cancelled:break
		if _quick and samples.size()>=10 and elapsed>=1.0:break
		if samples.size()>=120 and (elapsed>=limit or done.call()):break
	_save_case(label,samples,began)
	report.cases[-1].seconds=(Time.get_ticks_msec()-began)*.001
	if _cancelled:report.cases[-1].cut_short=true
	await _picture(label)

func _settle(label: String) -> bool:
	var began:=Time.get_ticks_msec()
	var samples:=[];_last=Time.get_ticks_usec()
	for i in 10:
		await get_tree().process_frame
		samples.append(_sample("loading_"+label))
	_announce("")
	while game.wv.loading or game.wv.has_pending_work() or not game.traffic_presentation.builds.pending.is_empty():
		await get_tree().process_frame
		samples.append(_sample("loading_"+label))
		if _cancelled:break
		if Time.get_ticks_msec()-began>300000:
			report.error="Scenery did not settle: "+label
			_save_case("loading_"+label,samples,began)
			_write()
			if _home:
				_csv.close();_finish_home()
			else:get_tree().quit(1)
			return false
	for i in 60:
		if _cancelled:break
		await get_tree().process_frame
		samples.append(_sample("loading_"+label))
	_save_case("loading_"+label,samples,began)
	return true

func _capture(label: String,seconds: float,start: Vector3=Vector3.ZERO,direction: Vector3=Vector3.ZERO) -> void:
	var began:=Time.get_ticks_msec()
	var samples:=[];_last=Time.get_ticks_usec()
	if _quick:seconds=1
	_announce(label)
	while Time.get_ticks_msec()-began<seconds*1000 or samples.size()<(10 if _quick else 120):
		await get_tree().process_frame
		samples.append(_sample(label))
		if _cancelled:break
		if direction!=Vector3.ZERO:
			game.cam.pivot=start+direction*((Time.get_ticks_msec()-began)*.001*45)-game.wv.coordinate_origin
	_save_case(label,samples,began)
	if _cancelled:report.cases[-1].cut_short=true
	await _picture(label)

func _picture(label: String) -> void:
	if DisplayServer.get_name()!="headless" and not _home:
		await RenderingServer.frame_post_draw
		if preload("res://game/render_thread.gd").separate():await get_tree().process_frame # back on the main thread
		var captured:=get_viewport().get_texture().get_image()
		report.cases[-1].captured_pixels=[captured.get_width(),captured.get_height()]
		report.cases[-1].window_pixels=[get_window().size.x,get_window().size.y]
		captured.save_png(output.get_basename()+"-"+label+".png")

## `--benchmark-sound-ablate=SECONDS` beside `--benchmark-watch=:N`: every SECONDS one
## family of train sound is switched off (game/sound_ablation.gd), and the phase
## column says which, so the mixer thread's load can be read against it.
## `20@0,20@880`: a cycle of 20 s steps at once, another 880 s into the watch.
var _phase_suffix := ""
func _ablate_cycles(spec: String) -> void:
	report.sound_ablation=[]
	var began:=Time.get_ticks_msec()
	for item: String in spec.split(",",false):
		var delay: float=float(item.get_slice("@",1)) if "@" in item else 0.0
		while Time.get_ticks_msec()-began<delay*1000:await get_tree().create_timer(.5).timeout
		await _ablate_cycle(float(item.get_slice("@",0)))

func _ablate_cycle(seconds: float) -> void:
	const Ablation:=preload("res://game/sound_ablation.gd")
	for kind: String in Ablation.KINDS:
		_phase_suffix="/"+kind
		var census: Dictionary=Ablation.census(game)
		census.speed=snappedf(game.train.speed*3.6,.1);census.clock=game.world.clock_text()
		print("ABLATE %s %.3f %s" % [kind,Time.get_unix_time_from_system(),JSON.stringify(census)])
		report.sound_ablation.append({kind=kind,unix_time=Time.get_unix_time_from_system(),census=census})
		var began:=Time.get_ticks_msec()
		while Time.get_ticks_msec()-began<seconds*1000:
			Ablation.apply(game,kind)
			await get_tree().create_timer(.25).timeout
	print("ABLATE end %.3f" % Time.get_unix_time_from_system())
	_phase_suffix=""

func _sound_probe(delay: float) -> void:
	const Ablation:=preload("res://game/sound_ablation.gd")
	await get_tree().create_timer(delay).timeout
	for step: String in Ablation.PROBE_STEPS:
		print("PROBE %s %.3f %s" % [step,Time.get_unix_time_from_system(),JSON.stringify(Ablation.census(game))])
		_phase_suffix="/"+step
		Ablation.probe(game,step)
		await get_tree().create_timer(20.0).timeout
	print("PROBE end %.3f" % Time.get_unix_time_from_system())
	_phase_suffix=""

var _census_at := 0
var _as_played:=false
func _render_monitor(id: int) -> float:
	return 0.0 if _as_played else Performance.get_monitor(id)

func _sample(phase: String) -> Array:
	phase+=_phase_suffix
	# `--benchmark-audio-census`: every 10 s, what is playing in the mixer.
	if Time.get_ticks_msec()>=_census_at and "--benchmark-audio-census" in OS.get_cmdline_user_args():
		_census_at=Time.get_ticks_msec()+10000
		const Ablation:=preload("res://game/sound_ablation.gd")
		print("CENSUS %s %s %s" % [game.world.clock_text(),JSON.stringify(Ablation.census(game)),JSON.stringify(Ablation.players(game))])
	var now:=Time.get_ticks_usec()
	var delta:=(now-_last)*.001;_last=now
	var audio_ms:=0.0
	for sound in game.train_audio.values():audio_ms+=sound.last_process_ms
	var active:=0
	for worker in game.wv.workers:active+=int(not worker.runner.job.is_empty())
	var pipelines:=0
	var compilation_counts:=[]
	for monitor in _pipeline_monitors:
		var count:=0 if _as_played else roundi(Performance.get_monitor(monitor.id))
		pipelines+=count;compilation_counts.append(count)
	var camera: Vector3=game.cam.global_position+game.wv.coordinate_origin
	var costs: Dictionary=game.frame_costs
	for key: String in costs:
		if key.begins_with("train_"):_parts[key]=float(_parts.get(key,0.0))+float(costs[key])
	_parts.frames=int(_parts.get("frames",0))+1
	var render_times:=_render_timing.sample(get_viewport().get_viewport_rid())
	if _passes:_sample_passes()
	var row: Array=[now,Time.get_unix_time_from_system(),phase,delta,
		render_times.x,render_times.y,
		Performance.get_monitor(Performance.TIME_PROCESS)*1000,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,
		costs.get("total",0),game.simulation_ms,costs.get("trains",0),costs.get("crowd",0),costs.get("world",0),costs.get("hud",0),audio_ms,
		_render_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),_render_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		_render_monitor(Performance.RENDER_VIDEO_MEM_USED),_render_monitor(Performance.RENDER_TEXTURE_MEM_USED),_render_monitor(Performance.RENDER_BUFFER_MEM_USED),
		Performance.get_monitor(Performance.MEMORY_STATIC),Performance.get_monitor(Performance.OBJECT_NODE_COUNT),Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		active,game.wv.queue.size(),game.wv._activating.size(),game.wv.loaded.size(),game.wv._warm.size(),game.wv.cache_hits,game.wv.completed_jobs,
		int(game.wv.loading),game.train_views.size(),game.world.trains.size(),game.world.time,game.train.speed,camera.x,camera.y,camera.z,pipelines]
	row.append_array([int(DisplayServer.window_is_focused()),DisplayServer.window_get_mode()])
	row.append_array(compilation_counts)
	return row

## What is drawn alpha-blended (the transparent pass), by material, within 400 m of the
## camera: instance count and triangles. For finding what makes that pass expensive.
static func transparent_census(root: Node,camera: Camera3D) -> Array:
	var by:={}
	var stack:=[root]
	while not stack.is_empty():
		var node: Node=stack.pop_back()
		for child in node.get_children():stack.append(child)
		if not node is GeometryInstance3D or not node.is_visible_in_tree():continue
		var g: GeometryInstance3D=node
		if g.global_position.distance_to(camera.global_position)>400.0:continue
		var mesh: Mesh=null
		var copies:=1
		if g is MeshInstance3D:mesh=g.mesh
		elif g is MultiMeshInstance3D and g.multimesh!=null:
			mesh=g.multimesh.mesh;copies=g.multimesh.visible_instance_count if g.multimesh.visible_instance_count>=0 else g.multimesh.instance_count
		if mesh==null:continue
		for s in mesh.get_surface_count():
			var material: Material=g.material_override
			if material==null and g is MeshInstance3D:material=g.get_surface_override_material(s)
			if material==null:material=mesh.surface_get_material(s)
			if not _blended(material):continue
			var key:="%s|%s" % [material.resource_name if not material.resource_name.is_empty() else material.get_class(),(material.shader.resource_path.get_file() if material is ShaderMaterial and material.shader!=null else "")]
			var entry: Dictionary=by.get(key,{key=key,instances=0,triangles=0,example=str(g.get_path()).right(90)})
			entry.instances+=copies
			var arrays:=mesh.surface_get_arrays(s) if mesh is ArrayMesh else []
			var tris:=0
			if not arrays.is_empty():
				tris=(arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size())/3
			entry.triangles+=tris*copies
			by[key]=entry
	var rows:=by.values();rows.sort_custom(func(a,b):return a.instances>b.instances)
	return rows

## What feeds SDFGI within 300 m of the camera: triangles by node stem, static (in GI)
## against left out, so the cost of cascade scrolling can be traced.
static func gi_census(root: Node,camera: Camera3D) -> Dictionary:
	var by:={}
	var stack:=[root]
	while not stack.is_empty():
		var node: Node=stack.pop_back()
		for child in node.get_children():stack.append(child)
		if not node is GeometryInstance3D or not node.is_visible_in_tree():continue
		var g: GeometryInstance3D=node
		var mesh: Mesh=null;var copies:=1
		if g is MeshInstance3D:mesh=g.mesh
		elif g is MultiMeshInstance3D and g.multimesh!=null:mesh=g.multimesh.mesh;copies=g.multimesh.instance_count
		if mesh==null or not mesh is ArrayMesh:continue
		if (g.global_transform*mesh.get_aabb()).get_center().distance_to(camera.global_position)>300.0 and copies==1:continue
		var tris:=0
		for s in mesh.get_surface_count():
			var n: int=mesh.surface_get_array_index_len(s)
			tris+=(n if n>0 else mesh.surface_get_array_len(s))/3
		var stem:=str(g.name).get_slice("@",0)
		if stem.is_empty() and g.has_meta("scenery_kind"):stem="kind:"+str(g.get_meta("scenery_kind"))
		if stem.is_empty():stem=str(g.get_parent().name).get_slice("@",0).get_slice("_",0)+"/"+g.get_class()+"/"+mesh.resource_name.left(30)
		var key:=("in " if g.gi_mode!=GeometryInstance3D.GI_MODE_DISABLED else "out ")+stem
		var e: Dictionary=by.get(key,{key=key,nodes=0,triangles=0})
		e.nodes+=1;e.triangles+=tris*copies
		by[key]=e
	var rows:=by.values();rows.sort_custom(func(a,b):return a.triangles>b.triangles)
	return {left_out=preload("res://game/gi_participation.gd").left_out,rows=rows.slice(0,40)}

static func _blended(material: Material) -> bool:
	if material is BaseMaterial3D:
		return material.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA,BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] or material.blend_mode!=BaseMaterial3D.BLEND_MODE_MIX
	if material is ShaderMaterial and material.shader!=null:
		var code: String=material.shader.code
		var writes:=code.contains("ALPHA=") or code.contains("ALPHA =")
		var scissor:=code.contains("ALPHA_SCISSOR_THRESHOLD") or code.contains("ALPHA_HASH_SCALE")
		return (writes and not scissor) or code.contains("blend_add") or code.contains("depth_prepass_alpha")
	return false

## `--benchmark-frames=N` (run with --fixed-fps 60): after 3 s running, N consecutive
## frames are saved as two crops (centre and lower right) for the flicker measure.
func _capture_frames() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--benchmark-frames="):
			for i in 180:await get_tree().process_frame
			var n:=int(argument.trim_prefix("--benchmark-frames="))
			for i in n:
				await RenderingServer.frame_post_draw
				if preload("res://game/render_thread.gd").separate():await get_tree().process_frame # back on the main thread
				var image:=get_viewport().get_texture().get_image()
				var w:=image.get_width();var h:=image.get_height()
				image.get_region(Rect2i(w*3/8,h*2/9,w/4,h/4)).save_png(output.get_basename()+"-f%03d-a.png" % i)
				image.get_region(Rect2i(w*5/9,h*4/9,w/4,h/4)).save_png(output.get_basename()+"-f%03d-b.png" % i)

func _sample_passes() -> void:
	var rd:=RenderingServer.get_rendering_device()
	if rd==null:return
	var count:=rd.get_captured_timestamps_count()
	if count<2 or rd.get_captured_timestamps_frame()==_pass_frame_seen:return
	_pass_frame_seen=rd.get_captured_timestamps_frame()
	var frame:={}
	for i in count-1:
		var name:=rd.get_captured_timestamp_name(i)
		frame[name]=float(frame.get(name,0.0))+(rd.get_captured_timestamp_gpu_time(i+1)-rd.get_captured_timestamp_gpu_time(i))*.000001
	for name in frame:
		if not _pass_frames.has(name):_pass_frames[name]=[]
		_pass_frames[name].append(frame[name])
	_pass_list.append(frame)

func _save_case(label: String,samples: Array,began: int) -> void:
	var headers:=HEADER.split(",")
	var result:={view=label,frames=samples.size(),duration_ms=Time.get_ticks_msec()-began,metrics={},first=samples[0],last=samples[-1]}
	if _passes:
		result.gpu_passes={}
		for name in _pass_frames:result.gpu_passes[name]=stats(_pass_frames[name])
		_pass_frames.clear()
		# The slowest frames and, for each, the passes that took longer than their median.
		var totals:=_pass_list.map(func(f):return f.values().reduce(func(a,b):return a+b,0.0))
		var order:=range(_pass_list.size());order.sort_custom(func(a,b):return totals[a]>totals[b])
		result.gpu_spikes=[]
		for i in order.slice(0,12):
			var over:={}
			for name in _pass_list[i]:
				var excess: float=_pass_list[i][name]-float(result.gpu_passes[name].median)
				if excess>.3:over[name]=snappedf(excess,.01)
			result.gpu_spikes.append({frame=i,total=snappedf(totals[i],.01),over_median=over})
		_pass_list.clear()
	for column in range(3,23):
		var values:=[]
		for sample in samples:values.append(sample[column])
		result.metrics[headers[column]]=stats(values)
	result.loading_frames=0
	result.unfocused_frames=0
	for sample in samples:
		result.loading_frames+=sample[30]
		result.unfocused_frames+=int(sample[39]==0)
		_csv.store_csv_line(PackedStringArray(sample.map(func(value):return str(value))))
	_csv.flush()
	result.presentation={camera_height=game.cam.global_position.y-game.wv.terrain_height(game.cam.global_position.x,game.cam.global_position.z),
		far_clip=game.cam.far,streamed_kinds={}}
	for job in game.wv.wanted.values():
		result.presentation.streamed_kinds[job.kind]=result.presentation.streamed_kinds.get(job.kind,0)+1
	# Mean milliseconds a frame inside train presentation, by part.
	result.train_parts={}
	# Track sound by part, milliseconds a frame over all trains.
	var Sound:=preload("res://game/platform_audio.gd")
	result.track_sound_parts={}
	for key: String in Sound.part_us:result.track_sound_parts[key]=Sound.part_us[key]*.001/maxi(1,samples.size())
	Sound.part_us.clear()
	for key: String in _parts:
		if key!="frames":result.train_parts[key]=_parts[key]/maxi(1,int(_parts.get("frames",1)))
	_parts.clear()
	result.completed_jobs=samples[-1][29]-samples[0][29]
	result.cache_hits=samples[-1][28]-samples[0][28]
	report.cases.append(result)
	_write()
	print("BENCHMARK ",label," frames=",samples.size()," p95_ms=",result.metrics.frame_ms.p95)

static func stats(values: Array) -> Dictionary:
	var sorted:=values.duplicate();sorted.sort()
	var total:=0.0;var over_8:=0;var over_16:=0;var over_33:=0;var over_50:=0
	for value in values:
		total+=value
		over_8+=int(value>8.333);over_16+=int(value>16.667);over_33+=int(value>33.333);over_50+=int(value>50)
	return {mean=total/values.size(),minimum=sorted[0],median=sorted[sorted.size()/2],p95=sorted[floori((sorted.size()-1)*.95)],
		p99=sorted[floori((sorted.size()-1)*.99)],maximum=sorted[-1],over_8_3=over_8,over_16_7=over_16,over_33_3=over_33,over_50=over_50}

func _write() -> void:
	var file:=FileAccess.open(output,FileAccess.WRITE)
	if file==null:push_error("Cannot write benchmark: "+output);return
	file.store_string(JSON.stringify(report,"\t"))
	var jobs:=FileAccess.open(output.get_basename()+"-jobs.json",FileAccess.WRITE)
	if jobs!=null:jobs.store_string(JSON.stringify(game.wv.job_trace,"\t"))

func _exit_tree() -> void:
	_render_timing.close()
