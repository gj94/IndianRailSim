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
	watch_presents()
	if game!=null:game.profiling=true

## When each frame left the renderer (after the buffer swap), on whichever thread draws:
## the pacing the player sees. Written beside the trace as <name>.present.csv at exit.
## Since 24 December 2026 from the launch scene on (`watch_presents`), so that a picture
## standing still while a journey is prepared is on record too; what the main thread was
## doing then is beside it in the log.
static var _presents := PackedInt64Array()
static var _present_lock := Mutex.new()
static var _watching := false
static func watch_presents() -> void:
	if _watching or path().is_empty():return
	_watching=true
	RenderingServer.frame_post_draw.connect(_presented)
## Also called on the render thread for a frame drawn from inside the set-up
## (game/start_screen.gd): the signal for those waits until the main thread is free.
static func _presented() -> void:
	if not _watching:return
	var now:=Time.get_ticks_usec()
	_present_lock.lock();_presents.append(now);_present_lock.unlock()
func _drawn() -> void:
	_post_draw=Time.get_ticks_usec()
	if _render_phases:_phases()

## TRAIN_GAME_FRAME_TRACE_RENDER=1 with `--gpu-profile --render-thread safe` (Godot's console
## build): a "RENDER ..." line for each frame the renderer spent over 15 ms of processor time on,
## by its own marks, with the kinds of thing that entered or left the scene in it
## (docs/train-hitches.md).
var _render_phases:=OS.get_environment("TRAIN_GAME_FRAME_TRACE_RENDER")=="1"
var _phase_frame:=-1
var _came:={}
func _phase_node(n: Node,sign: String) -> void:
	if not (n is GeometryInstance3D or n is Light3D):return
	var parent:=n.get_parent()
	var key:=sign+(str(parent.name).left(20) if parent!=null else "")+"/"+str(n.name).left(20)
	_came[key]=int(_came.get(key,0))+1
func _phases() -> void:
	var tree: SceneTree=Engine.get_main_loop()
	if _phase_frame<0:
		tree.node_added.connect(_phase_node.bind("+"));tree.node_removed.connect(_phase_node.bind("-"))
	var rd:=RenderingServer.get_rendering_device()
	var frame:=rd.get_captured_timestamps_frame()
	var count:=rd.get_captured_timestamps_count()
	var came:=_came;_came={}
	if frame==_phase_frame or count<2:return
	_phase_frame=frame
	var whole: int=rd.get_captured_timestamp_cpu_time(count-1)-rd.get_captured_timestamp_cpu_time(0)
	if whole<15000:return
	var parts:=[]
	for i in count-1:
		var took: int=rd.get_captured_timestamp_cpu_time(i+1)-rd.get_captured_timestamp_cpu_time(i)
		if took>1000:parts.append("%s %.1f" % [rd.get_captured_timestamp_name(i),took*.001])
	print("RENDER clock %.2f frame %d %.1f ms: %s | %s" % [game.world.time if game!=null and game.world!=null else 0.0,frame,whole*.001,", ".join(parts),str(came).left(300)])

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
	if _slow_nodes:_time_nodes(_delta)
	_process_end=Time.get_ticks_usec()
	if _who_processes and game!=null and not game.paused and not game.wv.loading:_ask_who(_process_end-_process_start)

## TRAIN_GAME_SLOW_NODES=<ms>: names the script whose _process took longer than that in one frame:
## "SLOW NODE clock 47596.77 33.5 ms res://game/..." (this node calls them in turn, so nothing
## changes but their order). For a hitch that main.gd's own costs do not account for.
var _slow_nodes := OS.get_environment("TRAIN_GAME_SLOW_NODES").to_float()
var _timed: Array=[]
var _timed_at := 0
func _time_nodes(delta: float) -> void:
	if game==null or game.wv.loading:return
	if _timed_at<=Engine.get_process_frames():
		_timed_at=Engine.get_process_frames()+120
		var stack:=[get_tree().root]
		while not stack.is_empty():
			var n: Node=stack.pop_back()
			if n!=self and n.is_processing() and n.get_script()!=null and n.has_method("_process"):n.set_process(false);_timed.append(n)
			stack.append_array(n.get_children())
	_timed=_timed.filter(func(n):return is_instance_valid(n) and not n.is_queued_for_deletion())
	for n in _timed.duplicate():
		if not is_instance_valid(n) or not n.is_inside_tree():continue
		if n.is_processing() or not n.can_process():continue
		var at:=Time.get_ticks_usec()
		n._process(delta)
		var took:=(Time.get_ticks_usec()-at)*.001
		if took>_slow_nodes:print("SLOW NODE clock %.2f %.1f ms %s" % [game.world.clock_seconds(),took,n.get_script().resource_path])

## TRAIN_GAME_PROCESS_CENSUS=1: what each script's _process costs, measured from outside. One
## script after another is put to sleep for a dozen frames and woken for a dozen, four times
## over; the difference of the middle frames is its share. Ten seconds after the start, a
## minute or so; "PROCESS 0.412 ms  res://game/weather_rain.gd (1 node)" at the end. The world
## twitches while it runs: for measuring only.
var _who_processes := OS.get_environment("TRAIN_GAME_PROCESS_CENSUS")=="1"
const CENSUS_FRAMES := 12
const CENSUS_ROUNDS := 4
var _asked := []            # [script path, nodes, times asleep, times awake]
var _asked_step := 0
var _asked_from := 0
func _ask_who(usec: int) -> void:
	if _asked_from==0:_asked_from=Time.get_ticks_msec()+10000
	if Time.get_ticks_msec()<_asked_from:return
	if _asked.is_empty():
		var found:={};var stack:=[get_tree().root]
		while not stack.is_empty():
			var n: Node=stack.pop_back()
			if n.is_processing() and n.get_script()!=null and n!=self and n!=game:
				var key: String=n.get_script().resource_path
				if not found.has(key):found[key]=[key,[],[],[]];_asked.append(found[key])
				found[key][1].append(n)
			stack.append_array(n.get_children())
	var span:=CENSUS_FRAMES*2*CENSUS_ROUNDS
	var at:=_asked_step/span
	if at>=_asked.size():
		_who_processes=false
		var rows:=[]
		for row in _asked:rows.append([_middle(row[3])-_middle(row[2]),row[0],row[1].size()])
		rows.sort();rows.reverse()
		for row in rows:print("PROCESS %.3f ms  %s (%d)" % [row[0]*.001,row[1],row[2]])
		return
	var row: Array=_asked[at]
	var within:=_asked_step%(CENSUS_FRAMES*2)
	# The first two frames of each dozen are not counted: this one still ran the old way.
	if within%CENSUS_FRAMES>=2:row[2 if within<CENSUS_FRAMES else 3].append(usec)
	if within==0 or within==CENSUS_FRAMES:
		for n in row[1]:
			if is_instance_valid(n):n.set_process(within!=0)
	_asked_step+=1
func _middle(times: Array) -> float:
	times.sort();return times[times.size()/2] if not times.is_empty() else 0.0

func _span(a: int, b: int) -> float:
	return (b-a)*.001 if a>0 and b>=a else 0.0

func _write(next_start: int) -> void:
	var nodes:=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var pipelines:=0
	# TRAIN_GAME_FRAME_TRACE_LIGHT=1 leaves out the renderer queries (pipeline counters, GPU
	# time): they can make the main thread wait for the render thread.
	if not _light:
		for monitor in _monitors:pipelines+=int(Performance.get_monitor(monitor))
		if _names_pipelines:_name_pipelines(_span(_iteration_start,next_start))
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
	if flush_ms<60.0 and (_light or now-_compile_at<10000) and not _compile_before.is_empty():return ""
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

## TRAIN_GAME_PIPELINE_LOG=1 (with the full trace): which pipelines were made in play, by
## kind, and what came into the world, was shown or was hidden in the frames before: what
## asked for them. "PIPELINES frame 11311 273 ms surface 4 | shown /root/.../Lamp".
var _names_pipelines := OS.get_environment("TRAIN_GAME_PIPELINE_LOG")=="1"
var _recent := []
var _kinds := []
func _watch_shown(node: Node) -> void:
	if not (node is GeometryInstance3D or node is Light3D):return
	_recent.append([_frame,"+",node])
	if not node.visibility_changed.is_connected(_shown.bind(node)):node.visibility_changed.connect(_shown.bind(node))
func _shown(node) -> void:
	if is_instance_valid(node) and node.is_visible_in_tree():_recent.append([_frame,"shown",node])
func _name_pipelines(ms: float) -> void:
	if _kinds.is_empty():
		get_tree().node_added.connect(_watch_shown)
		for node in get_tree().root.find_children("*","GeometryInstance3D",true,false):_watch_shown(node)
	var kinds:=[];var text:=""
	for i in _monitors.size():
		kinds.append(int(Performance.get_monitor(_monitors[i])))
		if not _kinds.is_empty() and kinds[i]!=_kinds[i]:text+=" %s %d" % [["canvas","mesh","surface","draw","specialization"][i],kinds[i]-_kinds[i]]
	_kinds=kinds
	while not _recent.is_empty() and int(_recent[0][0])<_frame-4:_recent.pop_front()
	if text.is_empty():return
	var named:=PackedStringArray();var seen:={}
	for row in _recent:
		if not is_instance_valid(row[2]) or seen.has(row[2]):continue
		seen[row[2]]=true
		if named.size()<14:named.append("%s %s" % [row[1],String(row[2].get_path()).right(70)])
	print("PIPELINES frame %d %.0f ms%s | %d: %s" % [_frame,ms,text,seen.size()," ; ".join(named)])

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
