extends Node
## Frame-by-frame timeline for tracing stutters (4 December 2026). Off unless the
## environment variable TRAIN_GAME_FRAME_TRACE names a CSV file; then every frame
## writes one row: where the frame's wall time went between the engine's own phase
## signals, the game's measured parts (main.gd frame_costs, the step wait), and what
## streamed in (chunks activated, nodes added, shader pipelines compiled).
##
## Phases, in the order the engine runs them each iteration:
##   physics  - physics_frame signal .. the last _physics_process (this node runs last)
##   process  - process_frame signal .. the last _process (this node runs last)
##   flush    - end of _process .. frame_pre_draw (deferred calls, tree changes)
##   draw     - frame_pre_draw .. frame_post_draw (render submit; with step-in-draw
##              also the wait for the railway step, see `step_wait`)
##   present  - frame_post_draw .. the next iteration's first signal (swap, OS events)
## A row is written when the next iteration begins, so `present` is complete.

var game
var _file: FileAccess
## Rows are kept in memory and written when the trace ends: a write while the game runs
## could block (a growing file is scanned) and was measured as part of the frame.
var _rows := PackedStringArray()
var _light := OS.get_environment("TRAIN_GAME_FRAME_TRACE_LIGHT")=="1"
var _iteration_start := 0
var _physics_start := 0
var _physics_end := 0
var _process_start := 0
var _process_end := 0
var _pre_draw := 0
var _post_draw := 0
var _frame := -1
var _nodes := 0
var _pipelines := 0
var _completed := 0
var _monitors := []

static func path() -> String:
	return OS.get_environment("TRAIN_GAME_FRAME_TRACE")

var _first_physics := 0
var _census_done := false
## Runs first among the physics callbacks (priority -1000000): where the phase starts.
class First extends Node:
	var trace
	func _ready() -> void:process_physics_priority=-1000000
	func _physics_process(_d: float) -> void:
		if trace._first_physics==0:trace._first_physics=Time.get_ticks_usec()

func _ready() -> void:
	var first:=First.new();first.trace=self;add_child(first)
	process_priority=1000000
	process_physics_priority=1000000
	_file=FileAccess.open(path(),FileAccess.WRITE)
	if _file==null:
		push_error("Frame trace: cannot write "+path());queue_free();return
	for name in ["PIPELINE_COMPILATIONS_CANVAS","PIPELINE_COMPILATIONS_MESH","PIPELINE_COMPILATIONS_SURFACE","PIPELINE_COMPILATIONS_DRAW","PIPELINE_COMPILATIONS_SPECIALIZATION"]:
		if name in Performance:_monitors.append(Performance.get(name))
	_file.store_line("frame,clock,time_scale,paused,frame_ms,physics_to_first_ms,physics_before_main_ms,physics_after_main_ms,sound_events,sound_latency_ms,sound_mix_ms,physics_main_ms,settle_ms,audio_ms,audio_parts,physics_ms,process_ms,flush_ms,draw_ms,present_ms,step_wait_ms,step_ms,main_ms,trains_ms,world_ms,journey_ms,hud_ms,crowd_ms,gpu_ms,nodes_added,pipelines,chunks_activated,builds_taken,retired_frees,upload_kb,upload_waits,activating,queue,loading,speed,world_parts,compiles,start_usec,train_parts")
	get_tree().physics_frame.connect(_on_physics_frame)
	get_tree().process_frame.connect(_on_process_frame)
	RenderingServer.frame_pre_draw.connect(func():_pre_draw=Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_drawn)
	if game!=null:game.profiling=true

## When each frame left the renderer (after the buffer swap), on whichever thread draws:
## the pacing the player sees. Written beside the trace as <name>.present.csv at exit.
var _presents := PackedInt64Array()
var _present_lock := Mutex.new()
func _drawn() -> void:
	var now:=Time.get_ticks_usec()
	_post_draw=now
	_present_lock.lock();_presents.append(now);_present_lock.unlock()

func _begin_iteration(now: int) -> void:
	if Engine.get_process_frames()==_frame:return
	if _frame>=0 and _iteration_start>0:_write(now)
	_frame=Engine.get_process_frames()
	_iteration_start=now
	_physics_start=0;_physics_end=0;_first_physics=0;_process_start=0;_process_end=0;_pre_draw=0;_post_draw=0

func _on_physics_frame() -> void:
	_begin_iteration(Time.get_ticks_usec())
	if _physics_start==0:_physics_start=Time.get_ticks_usec()

func _on_process_frame() -> void:
	_begin_iteration(Time.get_ticks_usec())
	_process_start=Time.get_ticks_usec()

func _physics_process(_delta: float) -> void:
	_physics_end=Time.get_ticks_usec()

func _process(_delta: float) -> void:
	_process_end=Time.get_ticks_usec()

func _span(a: int, b: int) -> float:
	return (b-a)*.001 if a>0 and b>=a else 0.0

func _write(next_start: int) -> void:
	var nodes:=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var pipelines:=0
	# TRAIN_GAME_FRAME_TRACE_LIGHT=1 leaves out the renderer queries (pipeline counters, GPU
	# time): they can make the main thread wait for the render thread.
	if not _light:
		for monitor in _monitors:pipelines+=int(Performance.get_monitor(monitor))
	var completed:=0;var activating:=0;var queue:=0;var loading:=false
	var costs: Dictionary={}
	var clock:=0.0;var scale:=1;var paused:=false;var speed:=0.0;var step_wait:=0.0;var step:=0.0
	if game!=null:
		costs=game.frame_costs
		clock=game.world.clock_seconds() if game.world!=null else 0.0
		scale=game.time_scale;paused=game.paused
		speed=game.train.speed if game.train!=null else 0.0
		step_wait=game.simulation_ms;step=game.step_ms
		if game.wv!=null and "completed_jobs" in game.wv:
			completed=game.wv.completed_jobs;activating=game.wv._activating.size();queue=game.wv.queue.size();loading=game.wv.loading
	var gpu:=0.0 if _light else RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	_rows.append(",".join(PackedStringArray([str(_frame),"%.2f" % clock,str(scale),str(int(paused)),
		"%.2f" % _span(_iteration_start,next_start),"%.2f" % _span(_physics_start,_first_physics),"%.2f" % _span(_physics_start,int(costs.get("physics_main_start",0))),"%.2f" % _span(int(costs.get("physics_main_end",0)),_physics_end),_sound_state(),"%.2f" % float(costs.get("physics_main",0.0)),"%.2f" % float(costs.get("settle",0.0)),"%.2f" % _audio_ms(),_audio_parts(),
		"%.2f" % _span(_physics_start,_physics_end),"%.2f" % _span(_process_start,_process_end),
		"%.2f" % _span(_process_end,_pre_draw),"%.2f" % _span(_pre_draw,_post_draw),"%.2f" % _span(_post_draw,next_start),
		"%.2f" % step_wait,"%.2f" % step,"%.2f" % float(costs.get("total",0.0)),"%.2f" % float(costs.get("trains",0.0)),
		"%.2f" % float(costs.get("world",0.0)),"%.2f" % float(costs.get("journey",0.0)),"%.2f" % float(costs.get("hud",0.0)),"%.2f" % float(costs.get("crowd",0.0)),
		"%.2f" % gpu,str(nodes-_nodes),str(pipelines-_pipelines),str(completed-_completed),str(_delta_of("builds_taken")),str(_delta_of("retired_frees")),str(_pacer("bytes_total")/1024),str(_pacer("waits")),str(activating),str(queue),str(int(loading)),"%.1f" % speed,_world_parts(),_compiles(_span(_process_end,_pre_draw)),str(_iteration_start),_train_parts(costs)])))
	_nodes=nodes;_pipelines=pipelines;_completed=completed
	# Rows go to the file while the game is paused (between benchmark views: those frames
	# are not analysed), so a crash loses at most the view in progress.
	if paused and _rows.size()>0 and _file!=null:
		for row in _rows:_file.store_line(row)
		_rows.clear();_file.flush()
	if not _census_done and _span(_physics_start,_physics_end)>8.0 and game!=null and not game.paused:
		_census_done=true;_census()
	if game!=null:
		game.frame_costs.settle=0.0;game.frame_costs.physics_main=0.0
		game.frame_costs.erase("physics_main_start");game.frame_costs.erase("physics_main_end")

## The listener's own train sound: events queued, and the device timing its look-ahead uses.
func _sound_state() -> String:
	var Timing=preload("res://game/audio_output_timing.gd")
	var events:=0
	if game!=null and game.audio!=null and "_events" in game.audio:events=game.audio._events.size()
	return "%d,%.1f,%.1f" % [events,float(Timing.output_latency)*1000.0,float(Timing.mix_period)*1000.0]

## The world update's sections this frame, largest first (geographic_world.gd last_parts).
func _world_parts() -> String:
	if game==null or game.wv==null or not "last_parts" in game.wv:return ""
	game.wv.collect_parts=true
	var rows:=[]
	for key: String in game.wv.last_parts:
		if float(game.wv.last_parts[key])>=.5:rows.append([float(game.wv.last_parts[key]),key])
	rows.sort();rows.reverse()
	var text:=PackedStringArray()
	for row in rows:text.append("%s %.1f" % [row[1],row[0]])
	return " ".join(text)

## Pipelines the renderer compiled since the last look, by kind, read only after a
## frame in which the main thread waited long for the render thread (and every ten
## seconds for a baseline): the read is itself a wait for the render thread, so it
## must not run every frame. "draw 3 surface 12 (since 4.2 s)".
var _compile_before := []
var _compile_at := 0
func _compiles(flush_ms: float) -> String:
	var now:=Time.get_ticks_msec()
	if flush_ms<60.0 and now-_compile_at<10000 and not _compile_before.is_empty():return ""
	var names:=["canvas","mesh","surface","draw","specialization"]
	var values:=[]
	for i in names.size():values.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS+i))
	var text:=PackedStringArray()
	if not _compile_before.is_empty():
		for i in names.size():
			if values[i]!=_compile_before[i]:text.append("%s %d" % [names[i],values[i]-_compile_before[i]])
		text.append("(since %.1f s)" % ((now-_compile_at)*.001))
	_compile_before=values;_compile_at=now
	return " ".join(text)

## The train views' sections this frame, largest first ("train_pose 3.1 view_bogies 1.2"):
## main.gd frame_costs train_* and game/ported_train_view.gd part_us.
var _train_before := {}
func _train_parts(costs: Dictionary) -> String:
	var rows:=[]
	for key in costs:
		if str(key).begins_with("train_") and float(costs[key])>=.1:rows.append([float(costs[key]),key])
	var View=preload("res://game/ported_train_view.gd")
	View.profiling=true
	for key: String in View.part_us:
		var ms:=(int(View.part_us[key])-int(_train_before.get(key,0)))*.001
		if ms>=.1:rows.append([ms,key])
	_train_before=View.part_us.duplicate()
	rows.sort();rows.reverse()
	var text:=PackedStringArray()
	for row in rows:text.append("%s %.2f" % [row[1],row[0]])
	return " ".join(text)

var _pacer_before := {}
## How much an upload pacer counter rose this frame (game/upload_pacer.gd).
func _pacer(field: String) -> int:
	var Pacer=preload("res://game/upload_pacer.gd")
	var value: int=Pacer.bytes_total if field=="bytes_total" else Pacer.waits
	var rise:=value-int(_pacer_before.get(field,value))
	_pacer_before[field]=value
	return rise

var _counts_before := {}
## How much a streamer counter rose this frame.
func _delta_of(field: String) -> int:
	if game==null or game.wv==null or not field in game.wv:return 0
	var value:=int(game.wv.get(field))
	var rise:=value-int(_counts_before.get(field,value))
	_counts_before[field]=value
	return rise

var _parts_before := {}
## The train sound's sections this frame, largest first ("events 12.3 locate 4.1"):
## game/platform_audio.gd part_us, kept while the game is profiling.
func _audio_parts() -> String:
	var parts: Dictionary=preload("res://game/platform_audio.gd").part_us
	var rows:=[]
	for key: String in parts:
		var ms:=(int(parts[key])-int(_parts_before.get(key,0)))*.001
		if ms>=.05:rows.append([ms,key])
	_parts_before=parts.duplicate()
	rows.sort();rows.reverse()
	# Every part over 0.05 ms (until 5 Dec 2026 only the largest seven over 0.5 ms,
	# so that the parts added up to well under audio_ms).
	var text:=PackedStringArray()
	for row in rows:text.append("%s %.2f" % [row[1],row[0]])
	return " ".join(text)

## Once, at the first slow physics phase: every node type that does physics-tick work.
func _census() -> void:
	var counts:={}
	var stack:=[get_tree().root]
	while not stack.is_empty():
		var n: Node=stack.pop_back()
		if n.is_physics_processing() or n.is_physics_processing_internal():
			var key:="%s%s%s p=%d" % [n.get_class(),(" script" if n.is_physics_processing() else ""),(" internal" if n.is_physics_processing_internal() else ""),n.process_physics_priority]
			counts[key]=int(counts.get(key,0))+1
		for c in n.get_children():stack.append(c)
	var file:=FileAccess.open(path().get_basename()+"-physics-census.txt",FileAccess.WRITE)
	if file!=null:
		for key in counts:file.store_line("%6d  %s" % [counts[key],key])
		file.close()

## The train sounds' control work this frame (game/platform_audio.gd last_process_ms).
func _audio_ms() -> float:
	var total:=0.0
	if game!=null:
		for sound in game.train_audio.values():
			if "last_process_ms" in sound:total+=float(sound.last_process_ms)
	return total

func _exit_tree() -> void:
	if _file!=null:
		for row in _rows:_file.store_line(row)
		_file.flush();_file.close();_file=null
		var present:=FileAccess.open(path().get_basename()+".present.csv",FileAccess.WRITE)
		if present!=null:
			_present_lock.lock()
			present.store_line("present_usec")
			for at in _presents:present.store_line(str(at))
			_present_lock.unlock()
			present.close()
