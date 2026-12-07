extends CanvasLayer
## Records what the player hears, for sound work (Ctrl+R starts and stops). The master bus,
## exactly as it reaches the speakers, goes to a WAV; beside it a JSON log holds what the
## train and the listener were doing ten times a second, and markers (Ctrl+M) where the
## player heard something wrong. Files go to user://recordings, named by date and train.
## Presentation only: the simulation never reads them.
const Look := preload("res://game/menu_theme.gd")
const FOLDER := "user://recordings"
const STEP := .1
## A recording stops itself after this long (16-bit stereo: about 11 MB a minute).
const LIMIT := 30.0*60.0
const VIEWS := ["outside", "cab", "passenger", "head-out", "on foot"]
var game
## Where recordings go (tests point it at a scratch folder).
var directory := FOLDER
var _effect: AudioEffectRecord
var _began := 0
var _rows := []
var _marks := []
var _next := 0.0
var _name := ""
var _header := {}
var _panel: PanelContainer
var _label: Label
var _tasks := []

func _ready() -> void:
	layer=21
	_panel=PanelContainer.new();add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	_panel.offset_right=-16;_panel.offset_top=16
	_panel.add_theme_stylebox_override("panel",Look.glass(10,.86))
	_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_label=Look.label(_panel,"",Look.SMALL,Look.TEXT)
	_label.add_theme_font_override("font",Look.figures(600))
	_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_panel.visible=false
	set_process(false)

func recording() -> bool:
	return _effect!=null

func toggle() -> void:
	if recording():stop()
	else:start()

## Where the recordings are, as a path the player can open.
func folder() -> String:
	return ProjectSettings.globalize_path(directory)

func start() -> void:
	if recording():return
	DirAccess.make_dir_recursive_absolute(folder())
	_effect=AudioEffectRecord.new()
	_effect.format=AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0,_effect)
	_effect.set_recording_active(true)
	_began=Time.get_ticks_usec();_rows=[];_marks=[];_next=0.0
	var t: Train=game.train if game!=null else null
	var stamp:=Time.get_datetime_string_from_system(false,true).replace(":","").replace(" ","-")
	_name="rec-%s%s" % [stamp,("-"+_safe(t.id)) if t!=null else ""]
	_header=_describe()
	_panel.visible=true
	set_process(true)
	_process(0.0)
	_toast("Recording sound · Ctrl+M marks a moment · Ctrl+R stops")

## Notes a moment the player wants looked at.
func mark() -> void:
	if not recording():
		_toast("Not recording · Ctrl+R starts recording what you hear")
		return
	var t:=_elapsed()
	_marks.append({n=_marks.size()+1,t=snappedf(t,.001),at=_sample(t)})
	_toast("Marker %d at %s" % [_marks.size(),_clock(t)])

func stop(wait: bool=false) -> void:
	if not recording():return
	var t:=_elapsed()
	_effect.set_recording_active(false)
	# Without a sound device (headless) nothing is mixed, so there is nothing to save.
	var wav: AudioStreamWAV=null if AudioServer.get_driver_name()=="Dummy" else _effect.get_recording()
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i)==_effect:AudioServer.remove_bus_effect(0,i);break
	_effect=null
	_panel.visible=false
	set_process(false)
	var base:=folder().path_join(_name)
	var data:={format=1,name=_name,duration=snappedf(t,.001),step=STEP,header=_header,markers=_marks,samples=_rows,
		wav=_name+".wav" if wav!=null else "",note="t = seconds from the start of the WAV (wall clock). clock = the railway's clock. Markers carry the state at the moment."}
	var save:=func():
		if wav!=null:wav.save_to_wav(base+".wav")
		var file:=FileAccess.open(base+".json",FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(data));file.close()
	if wait:save.call()
	else:_tasks.append(WorkerThreadPool.add_task(save,false,"sound recording"))
	_toast("Saved %s (%s, %d marker%s) in %s" % [_name,_clock(t),_marks.size(),"" if _marks.size()==1 else "s",folder()])

func _process(_delta: float) -> void:
	var t:=_elapsed()
	while t>=_next:
		_rows.append(_sample(_next));_next+=STEP
	_label.text="●  REC  %s%s" % [_clock(t),("  ·  %d marked" % _marks.size()) if not _marks.is_empty() else ""]
	_label.add_theme_color_override("font_color",Look.DANGER if fmod(t,1.0)<.6 else Look.TEXT)
	if t>=LIMIT:
		stop()
		_toast("Recording stopped at the %d-minute limit and saved" % int(LIMIT/60))

func _exit_tree() -> void:
	stop(true)
	for task in _tasks:WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()

func _elapsed() -> float:
	return (Time.get_ticks_usec()-_began)*.000001

## What stays the same for the whole recording.
func _describe() -> Dictionary:
	var out:={date=Time.get_datetime_string_from_system(false,true),engine=Engine.get_version_info().string,
		mix_rate=AudioServer.get_mix_rate(),output_latency=snappedf(AudioServer.get_output_latency(),.0001),
		speaker_mode=AudioServer.get_speaker_mode(),device=AudioServer.output_device}
	if game==null:return out
	var t: Train=game.train
	if t!=null:
		out.train={id=t.id,service=t.service_name,stock=t.stock_kind,rake=t.rake_profile,length=t.length,
			from=str(t.journey.get("origin","")),to=str(t.journey.get("destination",""))}
	var options=game.get("audio_options")
	if options!=null:
		out.audio={levels=options.levels,muted=options.muted,headphones=options.headphones,quiet=options.quiet,reference=options.reference}
	return out

## One row of the log: what the player's train and the listener were doing at `t`.
func _sample(t: float) -> Dictionary:
	var row:={t=snappedf(t,.001),fps=Engine.get_frames_per_second()}
	if game==null:return row
	var w: RailWorld=game.world
	var tr: Train=game.train
	if w!=null:row.clock=snappedf(w.clock_seconds(),.1)
	row.scale=game.time_scale;row.paused=game.paused
	if game.cam!=null and "mode" in game.cam:row.view=VIEWS[clampi(int(game.cam.mode),0,VIEWS.size()-1)]
	if tr!=null:
		row.train=tr.id;row.kmh=snappedf(tr.speed*3.6,.01);row.controller=snappedf(tr.controller,.01)
		if tr.emergency:row.emergency=true
		if tr.automatic:row.ai=true
		if bool(tr.passengers.get("door_open",0.0)):row.doors=snappedf(float(tr.passengers.door_open),.01)
		if w!=null and not tr.path.is_empty():
			var edge:=str(tr.path[0].edge)
			row.edge=edge;row.s=snappedf(tr.head_s,.1)
			if w.graph.edges.has(edge):
				var p: Vector3=w.graph.position(edge,tr.head_s)
				row.pos=[snappedf(p.x,.1),snappedf(p.y,.1),snappedf(p.z,.1)]
				var near:=_nearest_station(w,p)
				if not near.is_empty():row.near=near.name;row.near_m=near.m
	var space: Dictionary=game.get("audio_space") if game.get("audio_space") is Dictionary else {}
	for key in ["inside","model","car","room","tunnel","exposure"]:
		if space.has(key):row["space_"+key]=snappedf(space[key],.001) if space[key] is float else space[key]
	return row

static func _nearest_station(w: RailWorld, p: Vector3) -> Dictionary:
	var best:={};var most:=INF
	for st in w.stations:
		var at=st.get("building") if st is Dictionary else null
		if not (at is Vector3):continue
		var d:=Vector2(p.x-at.x,p.z-at.z).length()
		if d<most:most=d;best={name=str(st.name),m=roundi(d)}
	return best

static func _clock(t: float) -> String:
	return "%d:%02d" % [floori(t/60.0),posmod(floori(t),60)]

static func _safe(text: String) -> String:
	var out:=""
	for c in text:out+=c if (c>="A" and c<="Z") or (c>="a" and c<="z") or (c>="0" and c<="9") or c=="-" else "_"
	return out

func _toast(text: String) -> void:
	if game!=null and game.hud!=null:game.hud.toast(text)
