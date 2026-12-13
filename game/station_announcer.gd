extends Node
## The station public address (docs/station-announcements.md): says what
## game/station_announcements.gd finds due at the station you are at, through the
## speakers nearest you (they hang where the information screens do), clip after clip
## from the bank. Presentation only. One node for the journey (main.gd).
##
## Heard on the platform and from a train standing in the station; quieter and duller
## inside a cab or coach. Nothing is said while the game is paused or fast-forwarding
## (what came due meanwhile is dropped, not saved up). Level and mute: the mixer's
## "Station announcements" (audio_preferences.gd, key "announcements").
const Notes := preload("res://game/station_announcements.gd")
const Board := preload("res://game/station_board.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const BUS := "StationPA"
const RANGE := 420.0       # from the nearest speaker; beyond it nothing is queued
const SPEAKERS := 3
const QUEUE := 3           # waiting announcements kept; older ones are dropped
const LEVEL_DB := -7.0     # the bank is mastered to about -19 LUFS
const GAP := 0.7           # s between languages
const REST := 2.5          # s between announcements

var game
var bank: Dictionary = {}
var said := {}
var queue: Array = []      # sequences of clip ids
var log: Array = []        # the last announcements started (checks read it)
var _players: Array[AudioStreamPlayer3D] = []
var _streams := {}
var _station := ""
var _now: Array = []
var _wait := 0.0
var _poll := 1.0 # a second after the boards, which read the same rows every two (game/station_boards.gd)
var _filter: AudioEffectLowPassFilter

func _ready() -> void:
	bank=Notes.load_bank()
	var index:=Prefs.bus(BUS,"TrainOutput")
	if AudioServer.get_bus_effect_count(index)==0:
		# A horn loudspeaker: no bass, no air, a little grit, and the shed's slap.
		var high:=AudioEffectHighPassFilter.new();high.cutoff_hz=420.0;AudioServer.add_bus_effect(index,high)
		var low:=AudioEffectLowPassFilter.new();low.cutoff_hz=3600.0;AudioServer.add_bus_effect(index,low)
		var grit:=AudioEffectDistortion.new();grit.mode=AudioEffectDistortion.MODE_OVERDRIVE;grit.drive=.18;grit.pre_gain=2.0;grit.post_gain=-3.0
		AudioServer.add_bus_effect(index,grit)
		var room:=AudioEffectReverb.new();room.room_size=.55;room.damping=.5;room.wet=.16;room.dry=.9;room.predelay_msec=70.0;room.predelay_feedback=.25;room.hipass=.3
		AudioServer.add_bus_effect(index,room)
	_filter=AudioServer.get_bus_effect(index,1)
	for k in SPEAKERS:
		var p:=AudioStreamPlayer3D.new()
		p.bus=BUS;p.unit_size=14.0;p.max_distance=RANGE;p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz=20500.0;p.max_polyphony=1
		add_child(p);_players.append(p)
	_players[0].finished.connect(_next)

func _process(delta: float) -> void:
	if bank.is_empty() or game==null or game.world==null or not game.geographic_drive or game.station_boards==null:return
	var quiet: bool=get_tree().paused or int(game.time_scale)!=1
	_poll-=delta
	if _poll<=0.0:
		_poll=2.0
		_listen(quiet)
	if quiet:
		if not _now.is_empty():stop()
		return
	if _now.is_empty() and not queue.is_empty():
		_wait-=delta
		if _wait<=0.0:_start(queue.pop_front())

## Finds the station, places the speakers, and queues what has come due.
func _listen(quiet: bool) -> void:
	var camera: Camera3D=get_viewport().get_camera_3d()
	if camera==null:return
	var ear:=camera.global_position
	var code: String=game.station_boards._nearest_station(ear) if game.station_boards.has_method("_nearest_station") else ""
	if code!=_station:
		_station=code;queue.clear()
		if not _now.is_empty():stop()
		# Arriving somewhere: what is already under way is not announced late.
		if not code.is_empty():Notes.due(game.world,code,game.world.clock_seconds(),said)
		return
	if code.is_empty():return
	var sites: Array=game.station_boards.sites(code).duplicate()
	sites.sort_custom(func(a,b):return a.p.distance_squared_to(ear)<b.p.distance_squared_to(ear))
	for k in _players.size():
		if k<sites.size():_players[k].global_position=sites[k].p+Vector3.UP*.9
	var inside: bool=not (game.cam.mode in [0,3] or game.cam.get_meta("on_platform",false))
	var level: float=LEVEL_DB+linear_to_db(maxf(.0001,game.audio_options.gain("announcements")))-(13.0 if inside else 0.0)
	for k in _players.size():
		_players[k].volume_db=level if k<sites.size() else -80.0
	if _filter!=null:_filter.cutoff_hz=1500.0 if inside else 3600.0
	var due: Array=Notes.due(game.world,code,game.world.clock_seconds(),said)
	if quiet:return
	for item in due:
		var seq: Array=Notes.sequence(bank,item,Board.station(game.world,code))
		if seq.is_empty():continue
		queue.append({item=item,clips=seq})
		while queue.size()>QUEUE:queue.pop_front()

func _start(entry: Dictionary) -> void:
	_now=entry.clips.duplicate()
	log.append({station=_station,at=game.world.clock_seconds(),kind=entry.item.kind,id=entry.item.id,platform=entry.item.platform,clips=entry.clips})
	if log.size()>40:log.pop_front()
	if OS.get_environment("TRAIN_GAME_ANNOUNCE_LOG")=="1":print("ANNOUNCE %s %s %s pf %d: %s" % [_station,entry.item.kind,entry.item.id,entry.item.platform," ".join(entry.clips)])
	_next()

func _next() -> void:
	if _now.is_empty():
		_wait=REST;return
	var id: String=_now.pop_front()
	if id=="gap":
		get_tree().create_timer(GAP,false).timeout.connect(_next,CONNECT_ONE_SHOT)
		return
	var stream:=_stream(id)
	if stream==null:
		_next.call_deferred();return
	for p in _players:
		p.stream=stream;p.play()

func _stream(id: String) -> AudioStream:
	if not _streams.has(id):
		var path: String=str(bank.root)+id+".ogg"
		_streams[id]=load(path) if ResourceLoader.exists(path) else null
		if _streams.size()>400:_streams.clear()
	return _streams.get(id)

func stop() -> void:
	_now.clear()
	for p in _players:p.stop()
	_wait=REST

func _exit_tree() -> void:
	for p in _players:p.stop()
