extends Node3D
## Stopping sounds for one train: the hiss of the brakes being released before it moves off,
## each coach's valve exhausting in turn (synthesised, tools/audio-source); since 7 December
## 2026 also the brake squeal of its last few km/h and the knock of its buffers as the slack
## runs in and out.
## The coupler slack clanks, the brake-application air and the brake-block grind were
## removed on 2 December 2026 at the user's word ("ringing slack clanks at a stop"). On
## 7 December the user asked for brake squeal and a buffer clank again: they are new, not
## those (docs/train-sounds.md). The squeal is a wheel's tone, not a grinding loop, and only
## where the stock's brakes squeal; the knock is the ride's own slack event
## (vehicle_ride.gd buffer_hits), never a scripted cascade, on clips with the ring taken out.
## Each has its own level in the mixer (audio_preferences.gd DETAILS).
const Layers := preload("res://game/audio_layers.gd")
const SoundLoop := preload("res://game/sound_loop.gd")
const Space := preload("res://game/listening_space.gd")
const Detail := preload("res://game/train_detail_sound.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const ROOT := "res://assets/sounds/stopping/"
const SQUEAL_ROOT := "res://assets/sounds/brake_squeal/"
const VOICES := 6
const STOPPED := .03
const AIR_DB := -9.0
## Brake squeal: voices for the loudest wheels near the listener, and their level.
const SQUEAL_VOICES := 3
const SQUEAL_DB := -6.0
const ABOARD_DB := 2.0
## Buffer knocks: voices, and their level for a hard knock (the ride's strength 1, the
## coupling closing at 0.35 m/s or more). A service brake's run-in (strength about 0.1)
## is some 5 dB under that: a soft knock under the clacks, well over the rolling.
const CLANK_VOICES := 6
const CLANK_DB := -3.0
const CLANK_REACH := 150.0
## clank-buffer-N by character: darker knocks (spectral centroid 0.7-1.3 kHz) for buffing,
## brighter (1.9-4.8 kHz) for the coupling drawing taut.
const RUN_IN := [0,3,2]
const RUN_OUT := [4,1,5]
static var _release: AudioStreamWAV
static var _squeal_waves := {}
static var _clanks := []
static var _dull_clanks := []
var game
var view
var track
var air_bus := {}
var squeal_bus := {}
var clank_bus := {}
var voices: Array[AudioStreamPlayer3D] = []
var squeal_voices: Array = []        # [{player, car, gain, on, burst, until}]
var clank_voices: Array[AudioStreamPlayer3D] = []
var couplings: Array = []        # metres behind the head of each coupling
var queue: Array = []            # pending {at: time, where, gain}
var _time := 0.0
var _speed := 0.0
var _stopped_for := 0.0
var _released := false
var _phase := ""
var events := {release=0,squeal=0,clank=0}   # counters for checks
var dormant := false             # out of the listening range (platform_audio.gd)
var _models: Array = []
var _stops := 0                  # stops made: each draws its squealing wheels again
var _drawn := {}                 # car -> Detail.brake_voice for this stop
var _decel := 0.0
var _squeal_speed := 0.0
## The loudest wheel's squeal now (linear, before distance), for checks and tools.
var squeal_level := 0.0
## Tools: buffer hits put in by hand when the ride has none (capture tools, tests).
var injected_hits: Array = []

func setup(owner,train_view,track_sound) -> void:
	game=owner;view=train_view;track=track_sound
	if _release==null:_release=load(ROOT+"brake-release.wav")
	air_bus=Layers.filtered_bus(self,"brakeair","TrainBrakeAir")
	for i in VOICES:
		var player:=AudioStreamPlayer3D.new();player.area_mask=0;player.unit_size=5.0;player.max_distance=420
		player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED;player.max_db=6
		player.stream=_release;player.bus=air_bus.name
		add_child(player);voices.append(player)
	_build_couplings()
	_speed=absf(view.train.speed);_squeal_speed=_speed
	_models=Detail.models(game,view.train)
	if _models.is_empty() and view.get("formation") is Array:
		for entry in view.formation:_models.append(str(entry.model))
	_setup_details()

## The looped squeals, made once for every train.
static func squeal_waves() -> Dictionary:
	if _squeal_waves.is_empty():
		for name in ["tread-0","tread-1","tread-2","tread-3","disc-0","disc-1"]:
			_squeal_waves[name]=SoundLoop.over(load(SQUEAL_ROOT+name+".wav").duplicate())
	return _squeal_waves

## The brake squeal and buffer knock players, on buses of their own that the listening
## space filters (sending to the train output; their mixer levels are applied per voice).
func _setup_details() -> void:
	squeal_waves()
	if _clanks.is_empty():
		for i in 6:_clanks.append(load(ROOT+"clank-buffer-%d.wav"%i))
		for i in 3:_dull_clanks.append(load(ROOT+"clank-buffer-dull-%d.wav"%i))
	squeal_bus=Layers.filtered_bus(self,"brakesqueal","TrainOutput")
	for i in SQUEAL_VOICES:
		var player:=_player(squeal_bus.name,6.0,300.0)
		squeal_voices.append({player=player,car=-1,gain=0.0,on=true,burst=1.0,until=0.0})
	var knocks:=false
	for i in _models.size()-1:
		if not Detail.coupling_clank(str(_models[i]),str(_models[i+1])).is_empty():knocks=true
	if knocks:
		clank_bus=Layers.filtered_bus(self,"bufferclank","TrainOutput")
		for i in CLANK_VOICES:clank_voices.append(_player(clank_bus.name,5.0,300.0))

func _player(bus: String,unit: float,reach: float) -> AudioStreamPlayer3D:
	var player:=AudioStreamPlayer3D.new();player.area_mask=0;player.unit_size=unit;player.max_distance=reach
	player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED;player.max_db=6
	# No distance dulling of the player's own: the bus filter is the listening space's.
	player.attenuation_filter_cutoff_hz=20500.0
	player.bus=bus
	add_child(player)
	return player

func _build_couplings() -> void:
	couplings.clear()
	var formation=view.get("formation")
	if formation is Array and formation.size()>1:
		for i in formation.size()-1:
			var entry: Dictionary=formation[i]
			var d: float=float(entry.center)+float(entry.pitch)*.5
			if view.train.cab_end==2:d=view.train.length-d
			couplings.append(d)
	else:
		var count:=maxi(0,roundi(view.train.length/23.0)-1)
		for i in count:couplings.append((i+1)*view.train.length/(count+1))
	couplings.sort()

func set_dormant(value: bool) -> void:
	if dormant==value:return
	dormant=value
	Layers.bypass(air_bus.name,value)
	for bus in [squeal_bus,clank_bus]:
		if not bus.is_empty():Layers.bypass(bus.name,value)
	if value:
		for voice in voices:voice.stop()
		for voice in squeal_voices:voice.player.stop();voice.car=-1;voice.gain=0.0
		for voice in clank_voices:voice.stop()
		queue.clear()

func _point(at: float) -> Vector3:
	return view.motion.point(clampf(at,0,view.train.length))+Vector3.UP*.4

func _process(delta: float) -> void:
	# Marked and timed for the stall recorder (game/hang_watchdog.gd).
	const Watch:=preload("res://game/hang_watchdog.gd")
	var where: String="sound: stopping "+(view.train.id if view!=null else "?")
	Watch.mark(where);var began:=Time.get_ticks_usec()
	_update(delta)
	Watch.slow(where,(Time.get_ticks_usec()-began)*.001);Watch.mark("idle")

func _update(delta: float) -> void:
	if game==null or view==null or view.motion==null:return
	var quiet: bool=track._paused or track.reference_mode or game.audio_options.reference
	for voice in voices:voice.stream_paused=quiet
	for voice in squeal_voices:voice.player.stream_paused=quiet
	for voice in clank_voices:voice.stream_paused=quiet
	if quiet or dormant or view.train.lifecycle!="active":
		_take_hits()
		return
	var step: float=delta*track.simulation_rate
	_time+=step
	var speed: float=absf(view.train.speed)
	if speed<=STOPPED:_stopped_for+=step
	# Brake release before moving off: each coach's valve exhausts in turn.
	# Doors closing is the cue that the guard/driver is about to release.
	var phase: String=str(view.train.passengers.get("phase","")) if view.train.passengers is Dictionary else ""
	var traction: bool=view.train.controller>.02 or (phase=="closing" and _phase!="closing")
	_phase=phase
	if speed<=STOPPED and _stopped_for>2.0 and traction and not _released:
		_released=true;events.release+=1
		for i in couplings.size()+1:
			if i>0 and randf()<.35:continue
			queue.append({at=_time+i*.22+randf()*.1,where=_car_centre(i),gain=.8 if i==0 else .6})
	# Pulling away without a release heard first (a short stop): one hiss at the front.
	if speed>STOPPED and _speed<=STOPPED and _stopped_for>2.0 and not _released:
		_released=true;events.release+=1
		queue.append({at=_time,where=_car_centre(0),gain=.7})
	if speed>STOPPED:_stopped_for=0.0;_released=false if speed>3.0 else _released
	_speed=speed
	_update_filter(delta)
	for i in range(queue.size()-1,-1,-1):
		if queue[i].at<=_time:
			_play(queue[i]);queue.remove_at(i)
	_update_squeal(speed,step,delta)
	_update_knocks()

func _car_centre(index: int) -> float:
	var ends:=[0.0]
	ends.append_array(couplings)
	ends.append(view.train.length)
	return (ends[mini(index,ends.size()-2)]+ends[mini(index+1,ends.size()-1)])*.5

func _play(item: Dictionary) -> void:
	for player in voices:
		if player.playing:continue
		player.global_position=_point(item.where)
		player.volume_db=linear_to_db(maxf(.0001,item.gain*_listener_gain()))+AIR_DB
		player.pitch_scale=randf_range(.95,1.05)
		player.play()
		return

## Riding in the train, the underfloor air is heard through the floor.
func _listener_gain() -> float:
	var aboard: bool=game.train==view.train and game.cam.mode in [1,2,4] and not game.cam.get_meta("on_platform",false)
	return .6 if aboard else 1.0

func _update_filter(delta: float) -> void:
	var aboard: bool=game.train==view.train
	var response:=Space.response(game.audio_space,aboard,"wind")
	var inside: bool=game.audio_space.get("inside",false)
	var cut: float=3200.0 if inside else response.y
	air_bus.filter.cutoff_hz=lerpf(air_bus.filter.cutoff_hz,cut,1-exp(-delta*8))

## A detail sound's mixer level (audio_preferences.gd gain): 1 where the game has none.
func _detail_gain(key: String) -> float:
	var options=game.audio_options
	return float(options.gain(key)) if options!=null and options.has_method("gain") else 1.0

## --- Brake squeal -----------------------------------------------------------------
## Blocks on a wheel's tread make it ring at one of its own modes in the last few km/h of a
## stop (a recorded stop: 2.5 and 5.9 kHz, 25-45 dB over the noise around them, coming and
## going in bursts). Each stop draws which vehicles' wheels sing and how loud
## (Detail.brake_voice); the stock sets how loud they can be (ICF blocks loud, LHB discs
## soft, a Vande Bharat almost silent) and below what speed they start. It stops dead with
## the wheels. The brake demand is the handle's, or a clear deceleration's.

## The vehicle's squeal now (linear, before distance and the mixer), 0 when silent.
func _car_squeal(car: int,speed: float,braking: float) -> float:
	if car>=_models.size():return 0.0
	var model: String=str(_models[car])
	if not _drawn.has(car):_drawn[car]=Detail.brake_voice(view.train.id,car,_stops,model)
	var drawn: Dictionary=_drawn[car]
	if drawn.is_empty():return 0.0
	var onset:=Detail.brake_onset(model)
	return float(drawn.level)*Detail.brake_level(model)*(1.0-smoothstep(onset.y,onset.x,speed))*braking

## Both bogie centres of a vehicle, metres behind the head.
func _bogie_backs(car: int) -> Vector2:
	var entry: Dictionary=view.formation[car] if view.get("formation") is Array and car<view.formation.size() else {}
	var centre: float=float(entry.get("center",_car_centre(car)))
	var half: float=float(Stock.geometry(str(_models[car])).bogie) if car<_models.size() else 7.0
	var a:=centre-half;var b:=centre+half
	if view.train.cab_end==2:a=view.train.length-a;b=view.train.length-b
	return Vector2(a,b)

## Where these distances behind the head are now (as _point), in one walk of the route.
func _points(backs: PackedFloat64Array) -> PackedVector3Array:
	var out:=PackedVector3Array()
	if view.motion.has_method("points_into"):
		var clamped:=PackedFloat64Array()
		for back in backs:clamped.append(clampf(back,0,view.train.length))
		view.motion.points_into(clamped,out)
		for i in out.size():out[i]+=Vector3.UP*.4
	else:
		for back in backs:out.append(_point(back))
	return out

## Which vehicles' squeal the voices play: the loudest as heard here (level over distance
## to the nearer bogie), worked out RANK_EVERY s, not every frame.
const RANK_EVERY := .2
var _rank_in := 0.0
var _ranked := {}                # car -> [score, car, level, back]

func _rank(speed: float,braking: float) -> void:
	_ranked.clear()
	var ear: Vector3=game.cam.global_position if game.cam!=null else Vector3.ZERO
	var cars := []
	var backs:=PackedFloat64Array()
	for car in _models.size():
		if _car_squeal(car,speed,braking)<=.01:continue
		var pair:=_bogie_backs(car)
		cars.append(car);backs.append(pair.x);backs.append(pair.y)
	if cars.is_empty():return
	var points:=_points(backs)
	var scored := []
	for i in cars.size():
		var near:=0 if points[i*2].distance_squared_to(ear)<=points[i*2+1].distance_squared_to(ear) else 1
		var level:=_car_squeal(cars[i],speed,braking)
		scored.append([level/maxf(4.0,points[i*2+near].distance_to(ear)),cars[i],level,backs[i*2+near]])
	scored.sort_custom(func(a,b):return a[0]>b[0])
	for i in mini(SQUEAL_VOICES,scored.size()):_ranked[scored[i][1]]=scored[i]

func _update_squeal(speed: float,step: float,delta: float) -> void:
	var gain:=_detail_gain("brake_squeal")
	# Deceleration from the shown speed, smoothed: braking on a grade or by an AI's
	# blended brake counts even when the handle reads little.
	var accel:=(speed-_squeal_speed)/maxf(step,.0001)
	_squeal_speed=speed
	_decel=lerpf(_decel,maxf(0.0,-accel),1-exp(-delta/.3))
	var handle: float=preload("res://game/cab_brake.gd").effort(view.train)
	var braking: float=smoothstep(.06,.35,maxf(handle,.8*smoothstep(.12,.5,_decel)))
	if speed<=STOPPED and _drawn.size()>0:
		# At a stand: the next stop draws its singing wheels afresh.
		_drawn.clear();_stops+=1
	var wanted := {}
	squeal_level=0.0
	if gain>0.0 and speed>.05 and braking>0.0 and speed<6.5:
		_rank_in-=delta
		if _rank_in<=0.0:_rank_in=RANK_EVERY;_rank(speed,braking)
		for car in _ranked:
			var row: Array=_ranked[car]
			row[2]=_car_squeal(car,speed,braking)
			squeal_level=maxf(squeal_level,row[2])
			wanted[car]=row
	else:
		_rank_in=0.0;_ranked.clear()
	var aboard: bool=game.train==view.train
	var response:=Space.response(game.audio_space,aboard,"track")
	# Riding in the train the scream comes up through the floor and in at the windows of
	# every coach around, not only by air from the nearest bogie: ABOARD_DB more. (In the
	# real game, K1's middle coach: with its own wheels silent at that stop the squeal was
	# 20 dB under the running noise; with them singing and 4 dB more it was as loud as the
	# running noise at 95 km/h for 20 s, so 2 dB.)
	var lift: float=db_to_linear(ABOARD_DB) if aboard and bool(game.audio_space.get("inside",false)) else 1.0
	if not squeal_bus.is_empty():squeal_bus.filter.cutoff_hz=lerpf(squeal_bus.filter.cutoff_hz,response.y,1-exp(-delta/.1))
	# Keep each voice on its vehicle while it is still among the loudest.
	for voice in squeal_voices:
		if voice.car>=0 and not wanted.has(voice.car):voice.car=-1
	for car in wanted:
		var held:=false
		for voice in squeal_voices:
			if voice.car==car:held=true
		if held:continue
		for voice in squeal_voices:
			if voice.car<0 and voice.gain<.002:
				voice.car=car;voice.on=true;voice.burst=1.0;voice.until=0.0
				var drawn: Dictionary=_drawn[car]
				voice.player.stream=_squeal_waves[drawn.wave]
				voice.player.pitch_scale=float(drawn.pitch)
				voice.player.play(randf()*5.0)
				events.squeal+=1
				break
	for voice in squeal_voices:
		var goal:=0.0
		if voice.car>=0 and wanted.has(voice.car):
			var row: Array=wanted[voice.car]
			voice.player.global_position=_point(row[3])+Vector3.DOWN*.3
			# Stick-slip: bursts that run together into one scream near the stand.
			var steady:=1.0-smoothstep(.6,5.0,speed)
			if _time>=voice.until:
				voice.on=not voice.on if randf()<.85 else voice.on
				voice.until=_time+(lerpf(.35,1.8,steady)*randf_range(.6,1.4) if voice.on else lerpf(.4,.07,steady)*randf_range(.5,1.5))
			voice.burst=lerpf(voice.burst,1.0 if voice.on else .06,1-exp(-delta/(.03 if voice.on else .08)))
			goal=float(row[2])*voice.burst
		# It stops dead with the wheels (a short ring), and fades if its wheel leaves the list.
		voice.gain=lerpf(voice.gain,goal,1-exp(-delta/(.025 if goal>voice.gain else (.04 if speed<=.05 else .09))))
		if voice.gain<.0015 and voice.car<0:
			if voice.player.playing:voice.player.stop()
			continue
		if voice.player.playing:voice.player.volume_db=linear_to_db(maxf(.00001,voice.gain*gain*response.x*lift))+SQUEAL_DB

## --- Buffer knocks ----------------------------------------------------------------
## The ride's slack events (vehicle_ride.gd buffer_hits: {car, strength}, appended as the
## slack runs in under braking and out when starting) read here and cleared. A knock plays
## at the coupling behind that vehicle: screw couplings and side buffers (ICF) knock, a
## centre buffer coupler (LHB) gives a softer, duller knock, units and Vande Bharat none
## (Detail.coupling_clank). Strength 1 is a firm knock.

## The ride's pending hits (and any injected), taken and cleared.
func _take_hits() -> Array:
	var taken: Array=injected_hits.duplicate()
	injected_hits.clear()
	var ride=view.get("ride")
	if ride!=null:
		var hits=ride.get("buffer_hits")
		if hits is Array and not hits.is_empty():
			taken.append_array(hits)
			hits.clear()
	return taken

## Metres behind the head of the coupling behind vehicle `car` (formation order).
func _coupling_behind(car: int) -> float:
	var formation=view.get("formation")
	if formation is Array and car>=0 and car<formation.size()-1:
		var entry: Dictionary=formation[car]
		var d: float=float(entry.center)+float(entry.pitch)*.5
		return view.train.length-d if view.train.cab_end==2 else d
	return couplings[clampi(car,0,couplings.size()-1)] if not couplings.is_empty() else 0.0

## A train just put on the railway (a journey started or loaded, a dev start) has its slack
## settle over the first seconds as the ride's chain finds the train's pull or brake: not heard.
const SETTLE_SECONDS := 2.0

func _update_knocks() -> void:
	var hits:=_take_hits()
	if hits.is_empty() or clank_voices.is_empty() or _time<SETTLE_SECONDS:return
	var gain:=_detail_gain("buffers")
	if gain<=0.0:return
	var aboard: bool=game.train==view.train and game.cam.mode in [1,2,4] and not game.cam.get_meta("on_platform",false)
	var response:=Space.response(game.audio_space,game.train==view.train,"track")
	# Carried by the coach's own structure to a passenger on this train: little dulled.
	var cutoff: float=maxf(response.y,6000.0) if aboard else response.y
	clank_bus.filter.cutoff_hz=cutoff
	var level: float=maxf(response.x,.7) if aboard else response.x
	var played:=0
	for hit in hits:
		if played>=CLANK_VOICES:break
		# The coupling between `car` and `other` (the vehicle behind it in train order).
		var car: int=int(hit.get("car",-1))
		var other: int=int(hit.get("other",car+1))
		var front: int=mini(car,other)
		if front<0 or front+1>=_models.size():continue
		var info:=Detail.coupling_clank(str(_models[front]),str(_models[front+1]))
		if info.is_empty():continue
		var strength: float=clampf(float(hit.get("strength",1.0)),0.0,1.5)
		if strength<.02:continue
		var where:=_point(_coupling_behind(front))+Vector3.DOWN*.2
		if where.distance_to(game.cam.global_position)>CLANK_REACH:continue
		for player in clank_voices:
			if player.playing:continue
			# Buffing (run in) is the darker knock of the buffers; drawing (run out) the
			# sharper one of the coupling taking up.
			var bank: Array=_dull_clanks if info.dull else (RUN_IN if str(hit.get("kind","run_in"))=="run_in" else RUN_OUT).map(func(i):return _clanks[i])
			player.stream=bank[posmod(Detail.draw("%s/%d/%d"%[view.train.id,front,events.clank]),bank.size())]
			player.global_position=where
			player.pitch_scale=randf_range(.96,1.04)
			player.volume_db=linear_to_db(maxf(.00001,sqrt(strength)*float(info.level)*gain*level))+CLANK_DB
			player.play()
			events.clank+=1;played+=1
			break

func _exit_tree() -> void:
	for voice in voices:voice.stop()
	for voice in squeal_voices:voice.player.stop()
	for voice in clank_voices:voice.stop()
	Layers.remove_bus(air_bus);Layers.remove_bus(squeal_bus);Layers.remove_bus(clank_bus)
