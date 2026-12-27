extends RefCounted
## Detailed vehicles and pooled sound are local to the observer. All services
## continue in RailWorld regardless of whether their presentation is resident.
const View := preload("res://game/ported_train_view.gd")
const Sound := preload("res://game/platform_audio.gd")
const LOAD_DISTANCE := 3200.0
const UNLOAD_DISTANCE := 4500.0
var game
var roots := {}
var followed_service := ""
# Geometry is immutable for this world; every train keeps its own playback history.
var shared_contacts
var _check_in := 0.0
const HIDDEN_ASSEMBLY_USEC:=8000
var builds:=preload("res://game/train_build_queue.gd").new()
## Indian Railways horn practice for AI-driven trains (game/horn_practice.gd,
## docs/horn-practice.md): looked at ten times a second, heard trains only.
var horns:=preload("res://game/horn_practice.gd").new()
const HORN_POLL:=.1
const HORN_HEARD:=650.0 # a little beyond the horn's range (engine_audio.gd HORN_RANGE)
var _horn_in:=0.0
var _heard:={}      # train id -> near enough to be heard, refreshed every HEARD_EVERY polls
var _heard_in:=0
const HEARD_EVERY:=4
## Time spent in _sound_horns (microseconds, summed) and its worst poll, for checks.
var horn_cost_us:=0
var horn_worst_us:=0
var horn_polls:=0
var horn_calls:=0
var horn_call_worst_us:=0 # the horn's own start (reparent and play), the part your H key costs too
var _horn_queue:=[] # blasts due, started one a frame between polls
var horn_call_us:=PackedInt32Array() # the last horn starts, microseconds
var horn_log:=[] # the last blasts sounded: {clock, train, kind, place}; kept short

func ensure_view(id: String) -> void:
	if game.train_views.has(id):return
	request_view(id,false)
	while builds.pending.has(id):
		builds.advance(game,id,true)
		preload("res://game/start_screen.gd").beat()

func request_view(id: String,audio: bool=true) -> void:
	if game.train_views.has(id) or builds.pending.has(id):return
	var parent:=Node3D.new()
	parent.name="Service_"+id
	game.add_child(parent)
	roots[id]=parent
	builds.request(game,id,parent,audio)

func ensure_audio(id: String) -> void:
	if game.train_audio.has(id): return
	ensure_view(id)
	var sound:=Sound.new()
	sound.game=game
	game.add_child(sound)
	sound.motion=game.train_motions[id]
	if shared_contacts!=null and shared_contacts.graph==game.world.graph:sound.layout=shared_contacts
	sound.setup(game.world.trains[id],game.world,game.geographic_listener if game.geographic_drive else game.cam,game.train_views[id].sound_axles())
	shared_contacts=sound.layout
	sound.simulation_rate=game.time_scale
	sound.set_paused(game.paused or (game.geographic_drive and game.wv.loading))
	sound.listener_owner=game.audio
	sound.joint_hit.connect(func(edge: String,k: int,_cls: int): game.wv.flash_joint(edge,k))
	game.train_audio[id]=sound
	var engine:=preload("res://game/engine_audio.gd").new()
	engine.name="EngineAudio"
	roots[id].add_child(engine)
	engine.setup(game,game.train_views[id],sound)
	sound.engine=engine
	var air:=preload("res://game/train_air_audio.gd").new()
	roots[id].add_child(air);air.setup(game,game.train_views[id],sound)
	var stopping:=preload("res://game/stopping_audio.gd").new()
	stopping.name="StoppingAudio"
	roots[id].add_child(stopping);stopping.setup(game,game.train_views[id],sound)
	# Only the horn is heard beyond the listening range; the rest sleeps with the track.
	sound.companions=[engine,air,stopping]
	sound.settle_range()

func distance_to(id: String) -> float:
	if game.world.trains[id].lifecycle != "active": return INF
	var motion=game.train_motions[id]
	# Include the tail: long formations must not vanish beside the camera.
	if not motion.has_method("points_into"):
		return minf(motion.point(0).distance_to(game.cam.global_position),motion.point(game.world.trains[id].length).distance_to(game.cam.global_position))
	_ends[1]=game.world.trains[id].length
	motion.points_into(_ends,_end_points)
	if _end_points.size()<2:return INF
	return minf(_end_points[0].distance_to(game.cam.global_position),_end_points[1].distance_to(game.cam.global_position))
var _ends:=PackedFloat64Array([0.0,0.0])
var _end_points:=PackedVector3Array()

## What a carriage counts for in the loading curtain's helpings (game/loading_curtain.gd).
const CARRIAGE_NODES:=16
func update(delta: float) -> void:
	if not game.geographic_drive: return
	var profiling: bool=game.get("profiling")==true
	var _p:=Time.get_ticks_usec() if profiling else 0
	if game.wv==null or not game.wv.has_method("may_attach") or game.wv.may_attach():builds.advance(game)
	if profiling:game.frame_costs.train_builds=(Time.get_ticks_usec()-_p)*.001;_p=Time.get_ticks_usec()
	# Behind the loading screen (a journey starting, a jump, the end of a time
	# skip) nobody needs smooth frames: assemble coaches for several milliseconds
	# a frame, whichever train is ready, and ask for every train in range without
	# the half-second spacing. In play it stays one coach a frame.
	var hidden: bool=game.wv!=null and game.wv.get("loading")==true
	if hidden:
		var began:=Time.get_ticks_usec()
		while Time.get_ticks_usec()-began<HIDDEN_ASSEMBLY_USEC and (not game.wv.has_method("may_attach") or game.wv.may_attach()):
			var progressed:=false
			for id: String in builds.pending.keys():
				var before: int=builds.steps
				builds.advance(game,id)
				if builds.steps!=before:
					if game.wv.has_method("attached"):game.wv.attached(CARRIAGE_NODES)
					progressed=true;break
			if not progressed:break
		if "trains_ahead" in game.wv:game.wv.trains_ahead=builds.pending.size()
	_horn_in-=delta
	# The maps are read and the stations indexed behind the loading screen.
	if hidden and horns.prepare():horns.warm(game.world)
	if _horn_in<=0 and not hidden:
		_horn_in=HORN_POLL
		_sound_horns()
	elif not _horn_queue.is_empty():_start_horn()
	if profiling:game.frame_costs.train_horns=(Time.get_ticks_usec()-_p)*.001;_p=Time.get_ticks_usec()
	_check_in-=delta
	if _check_in>1e6:_scan_ids.clear() # scanning switched off (traffic_benchmark.gd)
	if hidden:
		# Behind the loading screen: the whole scan at once, every frame.
		_scan_ids=game.world.trains.keys();_scan_at=0;_scan_candidate="";_scan_nearest=INF
		_check_in=.5
		_scan(_scan_ids.size())
	elif _scan_at<_scan_ids.size():
		_scan(SCAN_PER_FRAME)
	elif _check_in<=0:
		# Every half second a new pass over the trains, a few active ones a frame (all at
		# once, 1.5-2 ms with 80 trains running, was a step in the frame time).
		_check_in=.5
		_scan_ids=game.world.trains.keys();_scan_at=0;_scan_candidate="";_scan_nearest=INF
		_scan(SCAN_PER_FRAME)
	if profiling:game.frame_costs.train_scan=(Time.get_ticks_usec()-_p)*.001

## Which trains to draw: a pass over every train (load the nearest one in range that has
## no view, release views gone far), `budget` active trains a call. At the end of a pass
## the nearest candidate is asked for.
const SCAN_PER_FRAME:=12
var _scan_ids:=[]
var _scan_at:=0
var _scan_candidate:=""
var _scan_nearest:=INF

func _scan(budget: int) -> void:
	var looked:=0
	while _scan_at<_scan_ids.size() and looked<budget:
		var id: String=_scan_ids[_scan_at]
		_scan_at+=1
		if not game.world.trains.has(id):continue
		if game.world.trains[id].lifecycle != "active":
			if id==followed_service:
				followed_service=""
				game.cam.follow=false
				game.cam.follow_point=Callable()
			if roots.has(id):
				# Keep the selected observer binding valid after its service stores;
				# its hidden view/audio are released on the next service handover.
				if id==game.train.id:
					roots[id].visible=false
					if game.train_audio.has(id):game.train_audio[id].set_paused(true)
				else:release(id)
			continue
		if id==game.train.id or id==followed_service: continue
		looked+=1
		var distance:=distance_to(id)
		if roots.has(id):
			if distance>UNLOAD_DISTANCE: release(id)
		elif distance<LOAD_DISTANCE and distance<_scan_nearest:
			_scan_candidate=id
			_scan_nearest=distance
	# Resources load in the background; at most one coach assembles per frame.
	if _scan_at>=_scan_ids.size() and not _scan_candidate.is_empty():
		var candidate:=_scan_candidate
		_scan_candidate=""
		if not roots.has(candidate) and game.world.trains.has(candidate) and game.world.trains[candidate].lifecycle=="active":request_view(candidate)

## Sounds the blasts the practice says are due. A blast is the train's own horn
## (platform_audio.horn(): the same player, sound and channel as your H key), so
## it starts with the calls the horn always makes and none while nothing sounds.
## Never while you drive the train yourself: the practice wants it automatic.
func _sound_horns() -> void:
	var began:=Time.get_ticks_usec()
	_poll_horns()
	var spent:=Time.get_ticks_usec()-began
	horn_cost_us+=spent;horn_polls+=1;horn_worst_us=maxi(horn_worst_us,spent)

func _poll_horns() -> void:
	if game.paused or not horns.prepare():return
	horns.begin()
	var now:=Time.get_ticks_msec()
	_heard_in-=1
	var refresh:=_heard_in<=0
	if refresh:_heard_in=HEARD_EVERY
	for id: String in game.train_audio:
		var t: Train=game.world.trains.get(id)
		if t==null:continue
		var sound=game.train_audio[id]
		if refresh or not _heard.has(id):_heard[id]=t.lifecycle=="active" and distance_to(id)<HORN_HEARD
		var heard: bool=_heard[id] and not sound._paused
		var blast: Dictionary=horns.poll(game.world,t,heard,now)
		if blast.is_empty() or not t.automatic:continue
		# Your own train with its automatic horn off (Sound mixer): the AI's blasts stay silent.
		if t==game.train and game.audio_options.get("own_auto_horn")==false:continue
		_horn_queue.append({id=id,blast=blast})

## Starts one queued blast, on a frame without a poll: a horn's start costs about
## 0.65 ms (the recording is Ogg Vorbis; each play() sets up a decoder), so two
## trains due in one poll sound one frame apart rather than in one longer frame.
func _start_horn() -> void:
	var entry: Dictionary=_horn_queue.pop_front()
	var id: String=entry.id
	var t: Train=game.world.trains.get(id)
	var sound=game.train_audio.get(id)
	if t==null or sound==null or not t.automatic or game.paused:return
	var call_began:=Time.get_ticks_usec()
	_horn(id,sound,t)
	var spent:=Time.get_ticks_usec()-call_began
	horn_calls+=1;horn_call_worst_us=maxi(horn_call_worst_us,spent);horn_call_us.append(spent)
	if horn_call_us.size()>64:horn_call_us.remove_at(0)
	horn_log.append({clock=game.world.clock_text(),train=id,kind=entry.blast.kind,place=entry.blast.place})
	if horn_log.size()>32:horn_log.pop_front()
	if float(entry.blast.length)>0.0 and is_instance_valid(sound.engine):
		sound.engine._horn_end=game.world.clock_seconds()+float(entry.blast.length)

## The train's horn, as platform_audio.horn() -> engine_audio.horn() starts it, but
## without moving the player when it already hangs on the driving cab (the reparent
## takes it out of the tree and back, which the audio server waits on).
func _horn(id: String,sound,t: Train) -> void:
	var engine=sound.engine
	if not is_instance_valid(engine) or sound._paused:return
	var view=game.train_views.get(id)
	var player: AudioStreamPlayer3D=engine.horn_player
	if view!=null and player!=null and player.get_parent()==view.cars[view.cars.size()-1 if t.cab_end==2 else 0]:
		player.play();engine._horn_end=-1.0
	else:sound.horn()

func release(id: String) -> void:
	horns.forget(id);_heard.erase(id)
	builds.cancel(id)
	if game.train_audio.has(id):
		game.train_audio[id].set_paused(true)
		game.train_audio[id].queue_free()
		game.train_audio.erase(id)
	if roots.has(id):
		roots[id].queue_free()
		roots.erase(id)
	game.train_views.erase(id)
