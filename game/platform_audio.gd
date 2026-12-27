extends "res://game/body_v2_audio.gd"
## Native, pooled port of the enhanced platform acoustics. The old adapter remains
## available solely as a golden reference. No waveform synthesis in the frame loop.
const Acoustics := preload("res://game/platform_acoustics.gd")
const EnhancedData := preload("res://game/platform_enhanced_data.gd")
const Contacts := preload("res://game/track_contacts.gd")
const Sweep := preload("res://game/contact_sweep.gd")
const History := preload("res://game/acoustic_history.gd")
const Timing := preload("res://game/audio_output_timing.gd")
const Space := preload("res://game/listening_space.gd")
const OutsideVoice := preload("res://game/outside_track_voice.gd")
const Layers := preload("res://game/audio_layers.gd")
const ClackTail := preload("res://game/clack_tail.gd")
var game
var listening := {}
var _transmission: AudioEffectLowPassFilter
var _body_player: AudioStreamPlayer
var _body_pb: AudioStreamPlaybackPolyphonic
var _body_filter: AudioEffectLowPassFilter
var _air_room: AudioEffectReverb
var _room: AudioEffectReverb
var _body_ids := []
var _body_context := ""

func enhanced() -> bool:
	return game!=null and not reference_mode and not game.audio_options.reference

## A detail sound's mixer level as a linear gain: 0 when muted, in the reference mix or
## with the details off; 1 where the game has no such setting (tools, tests).
func detail_gain(key: String) -> float:
	if not details or not enhanced(): return 0.0
	var options=game.audio_options
	return float(options.gain(key)) if options!=null and options.has_method("gain") else 1.0

func received(layer: String="track") -> Vector2:
	return Space.response(listening,game.train==train,layer) if enhanced() else Vector2(1,18000)

func source_pitch(position: Vector3, velocity: Vector3, rolling: bool=false) -> float:
	if not enhanced():
		var radial: float=0 if _onboard() else velocity.dot(position-_ear.position)/maxf(.1,position.distance_to(_ear.position))
		return Model.rolling_pitch(radial) if rolling else 343/(343+radial)
	if _onboard() and game.train==train:return 1.0
	return Space.doppler(position,_ear.position,velocity,_receiver_velocity)
const MAX_IMPACT_CHANNELS := 128
const MAX_JOINT_ROUTES := 24
const MAX_SQUEAL_VOICES := 12
# Native impacts already stop at 1.6 km. This guard also covers a fast listener
# approaching during the ~4.7 s propagation delay and short start lookahead.
const IMPACT_PREFETCH_DISTANCE := 2600.0
# Another train heard from aboard the player's train. Its rolling roar fills the
# whole length beside the listener, so at the benchmark balance its joint clacks
# were masked until the tail cleared (R55 playtest, seat and head-out). Inside a
# coach or cab the shell also blocks the broadband roar more than the low,
# impulsive wheel thumps. The listener's own train keeps the benchmark balance.
const REMOTE_SHELL_ROLLING_DB := -6.0
const REMOTE_SHELL_IMPACT_DB := 4.0
const REMOTE_OPEN_ROLLING_DB := -8.0   # head out of a window or door
const REMOTE_OPEN_IMPACT_DB := 5.0
# Standing outside (a platform, the free camera): the balance of the recorded pass-by
# (docs/enhanced-audio.md) is the benchmark's own once outside_track_voice.gd shapes
# the sound; kept as trims to adjust by ear.
const OUTSIDE_ROLLING_DB := 0.0
const OUTSIDE_IMPACT_DB := 0.0
# Heard from outside, a locomotive's clack is heavier and darker than a coach's: in
# the recorded pass-by, against the coaches' clacks, +4 dB at 125 Hz and 2-4 dB less
# from 500 Hz up (bigger wheels, heavier axles). Its own routes take a trim, a gentler
# top and a low shelf.
const LOCO_OUTSIDE_CUTOFF := 20000.0
const LOCO_OUTSIDE_DB := -3.5
## EQ21 bands (Hz): 22 32 44 63 90 125 175 250 350 500 700 1k 1.4k 2k 2.8k 4k 5.6k 8k 11k 16k 22k.
## Fitted so the six loco clacks of the recorded pass-by and the game's match in
## 1/6-octave bands (tools/audio-comparison/pass-by/fit_loco_eq.py).
# ...and a heavy body: in the recording the loco's clacks keep their low end (under
# 800 Hz) within about 3 dB of the hit for 100 ms, so a triplet is one heavy thud; the
# bank's falls 7 dB at once. Each loco clack is also played on a body bus that keeps
# only that low end and lets it hang (low-pass, all-wet dark reverb, low-pass), so the
# attack and the treble stay the dry clack's.
const LOCO_BODY := {cutoff = 650.0, room = .35, damping = .6, spread = .4, gain_db = 14.0, delay_ms = 8.0}
## Heard from inside a cab or a coach, the body is much lower and its room small and dead (9
## December 2026, the user: in the WAP-7 and the other locomotives "the track clacks have a large
## metallic reverb to them"; the Vande Bharat, not a locomotive, has no body layer). The body was
## fitted to a pass-by heard from the lineside: +14 dB of all-wet reverb under every clack, which
## in the cab, a metre or two over the axles, rang on after each one. Measured head out at 90
## km/h (tools/audio-comparison/pass-by/capture_game.gd --headout): a clack took 640 ms to fall
## 20 dB with the lineside body, 190 ms with none, 250 ms with this one (a short low thud; the
## middle and treble as with none). For anyone aboard, head out included.
const LOCO_BODY_INSIDE := {gain_db = 6.0, room = .04, damping = 1.0}
var _loco_verb: AudioEffectReverb
var _loco_verb_inside := false
## Aboard the train (the cab, a seat, walking it, or head out of it).
func _inside() -> bool:
	return _onboard()

## Tools only (capture_game.gd): try another body level or no locomotive EQ.
var experiment_body_db := INF
var experiment_loco_eq := true
const LOCO_EQ := [-24.0, -24.0, -24.0, -24.0, -21.8, 5.0, -9.9, -6.9, -0.5, -5.0, -2.3, 4.2, 1.7, -1.1, -8.5, -1.3, -5.0, -7.1, -7.8, 16.1, 0.0]
# Riding in a non-AC coach, its windows open: the wheels' clank comes in plainly.
const OPEN_COACH_IMPACT_DB := 4.0
## Detail sounds (7 December 2026, the user: "train sway physics, screech etc.";
## docs/train-sounds.md): the wheel's second hit at a crossing nose, wheel flats, flange
## squeal on the diverging road of points with the check rail's rub, and the screech by
## stock. Each has its own level in the mixer (audio_preferences.gd DETAILS). Tools and
## tests: false plays none of them and leaves the screech as it was (the mix as before).
static var details := true
## In the wet (8 December 2026, docs/weather-sounds.md; game/weather_audio.gd sets it from
## WeatherState.wetness each frame): water on the rail heads takes a little of the rolling's
## hiss above 900 Hz and of the clacks' top, and lowers the wheel-rail friction, so curves
## squeal less (the wet hiss and spray are weather_audio.gd's own). 0, dry: exactly as before.
static var wet_rail := 0.0
const WET_SHELF_DB := 2.5
const WET_DULL := .25
const WET_SQUEAL := .5
const Detail := preload("res://game/train_detail_sound.gd")
## The second hit at a crossing: how far from the nose (m) and how strong against it.
const WING_GAP := .32
const WING_STRENGTH := .5
## A flat wheel's strike against a rail joint's clack at full speed (before its size).
const FLAT_STRENGTH := .5
const FLAT_ID := 300000
var culled_impacts := 0
var last_process_ms := 0.0
## Where the track sound's time goes, by part (microseconds summed over all trains),
## filled only while the benchmark is measuring (game.profiling).
static var part_us := {}
static func _part(name: String, since: int) -> int:
	var now:=Time.get_ticks_usec()
	part_us[name]=int(part_us.get(name,0))+now-since
	return now
## Tests only (tests/test_sound_sameness.gd): when an Array, every value handed to the
## mixer (voices started and stopped, volumes, pitches, filter settings) is appended
## to it, so that a change meant to be faster, not different, can be shown to hand the
## mixer exactly the same values.
static var mix_log = null
func _log(entry: Array) -> void:
	entry.push_front(train.id)
	mix_log.append(entry)
## A train's own sounds (rolling, clacks, squeal, traction, brake hiss, wind) are
## heard only near the listener: full within 40 m, fading out to 70 m, and from
## there the train is dormant, its players stopped and its mixer effects bypassed,
## so the engine's mixer does no work for it at all. It wakes again inside 50 m.
## Only the horn carries further (engine_audio.gd, HORN_RANGE). Until 2 December
## 2026 this was 300-400 m with near-silent voices still playing: at Thiruvananthapuram
## Central five trains kept hundreds of voices and 120 buses in the mixer, which then
## held its lock for seconds at a time (1 FPS, docs/performance.md).
const FADE_DISTANCE := 40.0
const SILENT_DISTANCE := 70.0
const WAKE_DISTANCE := 50.0
const WAKE_CHECK := .1
var _asleep := false
## The train's other sound nodes (engine, air, stopping) sleep and wake with it.
var companions: Array = []
## Squeal buses kept for reuse: making and deleting a bus takes the mixer's lock.
var _squeal_pool: Array = []
var _wake_in := 0.0
var _pending_delta := 0.0
var _pending_frames := 0
## Distance from the ear to this train's nearest bogie, from the last update.
var nearest_distance := 0.0
var _standing_positions: Array = []
var _standing_odometer := -1.0
var _standing_signature := ""
signal contact_event(event: Dictionary)
## The bridges and crossings (game/structure_audio.gd), which adds a deck's own thud to a clack
## on it; null without one (tools, tests).
var decks = null
var listener_owner: Node
var reference_mode := false
var squeal_amount := .6
var layout
var _sweep := Sweep.new()
var _history := History.new()
var _time := 0.0
var simulation_rate := 1.0
var _last_history := -1.0
var _events := []
var _recent := {}
## _recent's keys in the order they were made, with their times: the expired ones are
## found from the front instead of by listing every key each frame (hundreds for a
## moving train). Times only grow, and a key made again goes to the back.
var _recent_keys := PackedStringArray()
var _recent_times := PackedFloat64Array()
var _recent_head := 0

func _forget_recent() -> void:
	_recent.clear();_recent_keys.clear();_recent_times.clear();_recent_head=0
var _routes := []
var _squeals := []
var _squeal_waves := []
var _buses := []
var _hiss: AudioEffectHighShelfFilter
var _hiss_db := 0.0
var _roll_gain := 0.0
## A standing train's rolling voices are stopped, not played at -120 dB: at
## Thiruvananthapuram Central four standing trains kept 344 of them in the mixer,
## two thirds of its work (docs/performance.md, 2 December 2026).
const ROLLING_IDLE_SPEED := .15      # m/s, about half a km/h
const ROLLING_IDLE_GAIN := .002      # the rolling level has faded below -54 dB
var _rolling_idle := false
var _owner_context := {}
var _receiver_velocity := Vector3.ZERO
var _previous_target := Vector3.ZERO
var _last_speed := 0.0
var _last_cab := 1
var engine
var _route_signature := ""
var _paused := false
var _voice_serial := 0
var _perspective := -1
var debug_events := []
var active_squeal := []
var _start_window := .16
var output_delay_ms := 0.0

func horn() -> void:
	if is_instance_valid(engine): engine.horn()

func setup(t: Train,w: RailWorld,listener: Node3D,axles: Array) -> void:
	if layout==null or layout.graph!=w.graph:layout=Contacts.new(w.graph)
	super.setup(t,w,listener,axles)
	# The base class's track player is not this voice's (clacks go to joint routes): a
	# player left playing feeds its bus silence and keeps that bus's effects running.
	_track.stop(); _track_pb=null
	_hiss=AudioEffectHighShelfFilter.new()
	_hiss.cutoff_hz=900; _hiss.resonance=.5; _hiss.db=AudioEffectFilter.FILTER_6DB; _hiss.gain=1.0
	var rolling_bus := _make_filter_bus("rolling",_hiss)
	_transmission=AudioEffectLowPassFilter.new();_transmission.cutoff_hz=18000
	AudioServer.add_bus_effect(AudioServer.get_bus_index(rolling_bus),_transmission)
	_air_room=AudioEffectReverb.new();_air_room.room_size=.35;_air_room.wet=0;_air_room.dry=1;_air_room.damping=.8
	AudioServer.add_bus_effect(AudioServer.get_bus_index(rolling_bus),_air_room)
	_body_filter=AudioEffectLowPassFilter.new();_body_filter.cutoff_hz=650
	var body_bus:=_make_filter_bus("structure",_body_filter)
	_room=AudioEffectReverb.new();_room.room_size=.25;_room.damping=.85;_room.wet=0;_room.dry=1
	AudioServer.add_bus_effect(AudioServer.get_bus_index(body_bus),_room)
	_body_player=_poly_player(12);_body_player.bus=body_bus;_body_player.stop();_body_pb=null
	# Desktop streaming ignores play_stream's per-substream bus argument.
	# Route the owning AudioStreamPlayer so the shelf reaches the actual PCM.
	_rolling.bus=rolling_bus
	_restart_rolling(rolling_bus)
	_squeal_waves=shared_squeal_waves()
	_last_cab=train.cab_end

## The four looped squeal pairs, made once for every train (copying them for each
## train was 38 ms of a frame whenever one came into range).
static var _shared_squeal := []
static func shared_squeal_waves() -> Array:
	if _shared_squeal.is_empty():
		for i in 4:
			var pair := []
			for side in ["left","right"]:
				pair.append(preload("res://game/sound_loop.gd").over(load(EnhancedData.ROOT+"squeal-%d-%s.wav"%[i,side]).duplicate()))
			_shared_squeal.append(pair)
	return _shared_squeal

func set_axles(axles: Array) -> void:
	super.set_axles(axles)
	var described := Acoustics.describe(axles)
	_identities=described.axles
	for b in _bogies:
		for detail in described.bogies:
			if detail.car==b.car and absf(detail.x-b.x)<.00001: b.merge(detail,true); break
	_bogies.sort_custom(func(a,b): return a.x<b.x)
	_detail_stock()
	# set_axles after setup must also preserve the rolling filter route.
	if _hiss!=null and not _asleep and not _rolling_idle:_restart_rolling(_buses[0])

## The flat wheels of this train (Detail.flats): {axle, side, depth, phase (m), turn (m)}.
var _flats: Array = []

## Each bogie's stock (its flange factor) and the train's flat wheels, from the vehicles'
## models; nothing without a game (tools, tests) or with the details off.
func _detail_stock() -> void:
	_flats=[]
	var models: Array=Detail.models(game,train) if game!=null and train!=null else []
	for b in _bogies: b.flange=Detail.flange_factor(str(models[b.car])) if b.car<models.size() else 1.0
	if models.is_empty(): return
	var by_car := {}
	for i in _sched.axles.size():
		var car: int=_sched.axles[i].car
		if not by_car.has(car): by_car[car]=[]
		by_car[car].append(i)
	for car: int in by_car:
		if car>=models.size(): continue
		var model: String=str(models[car])
		var axles: Array=by_car[car]
		axles.sort_custom(func(a,b): return _sched.axles[a].x<_sched.axles[b].x)
		var turn: float=TAU*Detail.wheel_radius(model)
		for flat in Detail.flats(train.id,car,model):
			_flats.append({axle=axles[posmod(int(flat.axle),axles.size())],side=float(flat.side),depth=float(flat.depth),phase=float(flat.phase)*turn,turn=turn})

## Starts one looping rolling voice per bogie side on a fresh playback. Stopped
## polyphonic streams keep their slots until the next mix, so re-adding voices
## after stop_stream() overflowed the pool and left long rakes silent past
## their 18th bogie.
func _restart_rolling(bus_name: String) -> void:
	_rolling_idle=false
	_rolling.stop();_rolling.stream.polyphony=maxi(128,_bogies.size()*2+8)
	_rolling.play();_roll_pb=_rolling.get_stream_playback()
	for i in _bogies.size():
		var b: Dictionary=_bogies[i]
		b.ids=[];b.erase("sent_pitch")
		for side in 2: b.ids.append(_roll_pb.play_stream(_rolling_waves[side],fmod(i*.731,8),-100,1,0,bus_name))
	if mix_log!=null:_log(["roll_start",_bogies.size(),_time])

func reset_positions() -> void:
	super.reset_positions()
	_body_ids.clear()
	if _body_player!=null:
		_body_player.stop();_body_pb=null
	_sweep.reset(); _history.clear(); _last_history=-1
	_cancel_events(true)
	_forget_recent(); _owner_context.clear()
	for voice in _squeals: _stop_squeal(voice)
	_squeals.clear(); active_squeal.clear()

const RESUME_STEP := 1.0/30.0
var _resumed := false

func set_paused(value: bool) -> void:
	if _paused and not value:_resumed=true
	_paused=value
	reset_positions()
	if value:
		if _room!=null:_room.wet=0
		if _air_room!=null:_air_room.wet=0
	for player in get_children():
		if player is AudioStreamPlayer: player.stream_paused=value

func _make_filter_bus(label: String,effect: AudioEffect) -> String:
	const Watch:=preload("res://game/hang_watchdog.gd")
	Watch.mark("mixer: track bus "+label);var began:=Time.get_ticks_usec()
	var made:=_make_filter_bus_now(label,effect)
	Watch.slow("mixer: track bus "+label,(Time.get_ticks_usec()-began)*.001)
	return made

func _make_filter_bus_now(label: String,effect: AudioEffect) -> String:
	var name := "P%s-%s"%[get_instance_id(),label]
	AudioServer.add_bus()
	var index := AudioServer.bus_count-1
	AudioServer.set_bus_name(index,name)
	AudioServer.set_bus_send(index,BUS)
	if game!=null:
		var destination: String="RailRolling" if label=="rolling" else ("RailSqueal" if label.begins_with("squeal") else "RailImpacts")
		preload("res://game/audio_preferences.gd").bus(destination,"TrainOutput")
		AudioServer.set_bus_send(index,BUS if game.audio_options.reference else destination)
	AudioServer.add_bus_effect(index,effect)
	_buses.append(name)
	return name

func _listener() -> Dictionary:
	if not listener_override.is_empty(): return listener_override
	# The old website preview put a virtual spectator beside the orbit pivot.
	# Gameplay must hear from the actual eye, just like native traction/horn.
	if reference_mode and not camera.get_meta("on_platform",false): return super._listener()
	return {position=camera.global_position,forward=-camera.global_basis.z,up=camera.global_basis.y}

func _onboard() -> bool:
	if camera.get_meta("on_platform",false): return false
	return _cab or ("mode" in camera and camera.mode!=0)

func _passenger() -> bool:
	return "mode" in camera and (camera.mode==2 or (camera.mode==4 and camera.get_meta("passenger_interior",false)))

## Rolling and impact trims (dB) for this train as heard from aboard another one.
func remote_balance() -> Vector2:
	if game==null: return Vector2.ZERO
	if not _onboard(): return Vector2(OUTSIDE_ROLLING_DB,OUTSIDE_IMPACT_DB) if enhanced() and Space.revised else Vector2.ZERO
	if game.train==train: return Vector2.ZERO
	if bool(listening.get("inside",false)): return Vector2(REMOTE_SHELL_ROLLING_DB,REMOTE_SHELL_IMPACT_DB)
	return Vector2(REMOTE_OPEN_ROLLING_DB,REMOTE_OPEN_IMPACT_DB)

## Riding inside a non-AC coach of this train.
func _open_coach() -> bool:
	return enhanced() and Space.revised and game.train==train and bool(listening.get("inside",false)) and Space.open_coach(str(listening.get("model","")))

func _enclosed_cab() -> bool:
	return _onboard() and not _passenger() and not ("mode" in camera and camera.mode==3)

## The train's route as the sound locates along it, read once for many points (5 Dec 2026:
## each motion.locate first checked the train had not been moved behind its back, 3-4 us,
## and the sound located 500-1,000 points a frame). `at` is Train.locate_behind's own
## arithmetic, step for step, on the same values, so every point is bit for bit the same.
## A motion's snapshot is kept while its route, head and lag are unchanged, and carries
## points other trains' sound asks of this train (the listener's coach) within the frame.
class RouteSnap extends RefCounted:
	var path: Array
	var size := 0
	var head_s := 0.0
	var lag := 0.0
	var edges: Array = []
	var dirs: Array = []
	var from := PackedFloat64Array()
	var avail := PackedFloat64Array()
	## Memos for the listener's train, asked by every train's sound: its bogies' points
	## (for `bogies`), and a bogie's points over the ear-track grid (at `grid_speed` and
	## `grid_frame`: looking ahead past the head follows the points as set now).
	var bogies: Array = []
	var bogie_points := PackedVector3Array()
	var bogie_tangents := PackedVector3Array()
	var grids := {}
	var grid_speed := NAN
	var grid_frame := -1

	func _init(route: Train, graph: TrackGraph, route_lag: float) -> void:
		path=route.path;size=path.size();head_s=route.head_s;lag=route_lag
		for i in size:
			var seg: Dictionary=path[i]
			edges.append(seg.edge);dirs.append(seg.dir)
			from.append(head_s if i==0 else graph.exit_s(seg.edge,seg.dir))
			avail.append(absf(head_s-graph.entry_s(seg.edge,seg.dir)) if i==0 else graph.edges[seg.edge].length)

	func current(route: Train, route_lag: float) -> bool:
		return is_same(route.path,path) and route.path.size()==size and route.head_s==head_s and route_lag==lag

	## motion.locate(back) / Train.locate_behind(back): the point `back` m behind the head.
	func at(back: float) -> Dictionary:
		var remaining := back+lag
		for i in size:
			var available: float=avail[i]
			if remaining<=available or i==size-1:
				return {edge=edges[i],dir=dirs[i],s=from[i]-dirs[i]*minf(remaining,available)}
			remaining-=available
		return {}

var _snap: RouteSnap

## This train's route snapshot (a new one when the train has moved), or null when its
## motion is a stand-in without a route (tools).
func _route_snap() -> RouteSnap:
	if motion==null:
		# Train.locate_behind directly: the path is changed in place as the train moves.
		return RouteSnap.new(train,world.graph,0.0)
	if not "_route" in motion: return null
	motion._sync_external_change()
	if _snap==null or not _snap.current(motion._route,motion._lag):
		_snap=RouteSnap.new(motion._route,world.graph,motion._lag)
	return _snap

func _locate_at(back: float,dt: float=0,snap: RouteSnap=null) -> Dictionary:
	var distance := back-train.speed*dt
	if snap==null: snap=_route_snap()
	if distance>=0: return snap.at(distance) if snap!=null else _locate(distance)
	var loc: Dictionary=snap.at(0) if snap!=null else _locate(0)
	var ahead := -distance
	for i in 32:
		var available := absf(world.graph.exit_s(loc.edge,loc.dir)-loc.s)
		if ahead<=available:
			loc.s+=loc.dir*ahead; return loc
		ahead-=available
		var next := world.graph.next(loc.edge,loc.dir)
		if next.is_empty(): loc.s=world.graph.exit_s(loc.edge,loc.dir); return loc
		loc={edge=next.edge,dir=next.dir,s=world.graph.entry_s(next.edge,next.dir)}
	return loc

func _point_at(back: float,dt: float=0,snap: RouteSnap=null) -> Vector3:
	var loc := _locate_at(back,dt,snap)
	var e: Dictionary=world.graph.edges[loc.edge]
	return _edge_position(e,_segment_of(e,loc.s),loc.s)

## TrackGraph's own arithmetic on an edge's record, for the many wheelset poses a frame
## (5 Dec 2026): position, tangent and curvature at one point share one look-up of the
## edge and one search for the segment, instead of one each. Bit for bit TrackGraph's
## _segment_index, position (and position_relative to the origin) and tangent.
static func _segment_of(e: Dictionary,s: float) -> int:
	var cum: PackedFloat32Array = e.cum
	var i := cum.bsearch(clampf(s, 0.0, e.length)) - 1
	return clampi(i, 0, cum.size() - 2)

static func _edge_position(e: Dictionary,i: int,s: float) -> Vector3:
	if e.has("local_points"):
		var length: float = e.cum[i+1]-e.cum[i]
		var weight := clampf((s-e.cum[i])/length,0,1) if length>0 else 0.0
		var p: Vector3 = e.local_points[i].lerp(e.local_points[i+1],weight)
		return Vector3(float(e.metric_origin[0])-0.0+float(p.x),
			float(e.metric_origin[1])-0.0+float(p.y),float(e.metric_origin[2])-0.0+float(p.z))
	var seg_len: float = e.cum[i + 1] - e.cum[i]
	var t: float = 0.0 if seg_len <= 0.0 else (s - e.cum[i]) / seg_len
	return e.points[i].lerp(e.points[i + 1], clampf(t, 0.0, 1.0))

static func _edge_tangent(e: Dictionary,i: int,dir) -> Vector3:
	var pts: PackedVector3Array = e.get("local_points",e.points)
	return (pts[i + 1] - pts[i]).normalized() * dir

## Acoustics.stereo with the ear's front and right worked out once for all sources.
static func _stereo(source: Vector3, receiver: Vector3, front: Vector3, right: Vector3, cap: float=1600.0) -> Vector2:
	var d := source-receiver
	var azimuth := rad_to_deg(atan2(d.dot(right),d.dot(front)))
	if azimuth>90: azimuth=180-azimuth
	if azimuth< -90: azimuth=-180-azimuth
	var angle := (azimuth+90)/180*PI/2
	return Vector2(cos(angle),sin(angle))*Model.falloff(minf(cap,d.length()),false)

## The ear's [front, right] as Acoustics.stereo works them out.
func _ear_axes() -> Array:
	var forward: Vector3=_ear.forward
	var up: Vector3=_ear.up
	return [forward.normalized(),forward.normalized().cross(up).normalized()]

## _point_at(b.x) for each of this train's bogies, worked out once while it stands as it is.
func _bogie_points() -> PackedVector3Array:
	var snap:=_route_snap()
	if snap==null:
		var points:=PackedVector3Array()
		for b in _bogies: points.append(_point_at(b.x))
		return points
	if not is_same(snap.bogies,_bogies) or snap.bogie_points.size()!=_bogies.size():
		snap.bogies=_bogies;snap.bogie_points.resize(0);snap.bogie_tangents.resize(0)
		var edges: Dictionary=world.graph.edges
		for b in _bogies:
			var loc := _locate_at(b.x,0,snap)
			var e: Dictionary=edges[loc.edge]
			var i:=_segment_of(e,loc.s)
			snap.bogie_points.append(_edge_position(e,i,loc.s))
			snap.bogie_tangents.append(_edge_tangent(e,i,loc.dir))
	return snap.bogie_points

## _point_at(back,dt) over the ear-track grid (TRACK_FROM..TRACK_TO), once a frame for
## every train's sound that listens from this train.
## _point_at(back,TRACK_FROM+i*TRACK_STEP): point i of the ear-track grid, worked out
## when first asked for in a frame and kept for every train's sound that listens from
## this train (the solver needs only the few around each clack's arrival).
func _grid_point(back: float,i: int) -> Vector3:
	var snap:=_route_snap()
	if snap==null: return _point_at(back,TRACK_FROM+i*TRACK_STEP)
	if snap.grid_speed!=train.speed or snap.grid_frame!=Engine.get_process_frames():
		snap.grids.clear();snap.grid_speed=train.speed;snap.grid_frame=Engine.get_process_frames()
	var grid: Array=snap.grids.get(back,[])
	if grid.is_empty():
		var points:=PackedVector3Array();points.resize(TRACK_COUNT)
		var known:=PackedByteArray();known.resize(TRACK_COUNT)
		grid=[points,known];snap.grids[back]=grid
	var known: PackedByteArray=grid[1]
	var points: PackedVector3Array=grid[0]
	if known[i]==0:
		points[i]=_point_at(back,TRACK_FROM+i*TRACK_STEP,snap);known[i]=1
	return points[i]

func _prepare_receiver() -> void:
	_owner_context.clear()
	if not _onboard(): return
	var owner: Node=listener_owner if is_instance_valid(listener_owner) else self
	if owner._bogies.is_empty(): return
	var best := INF
	var own: Dictionary={}
	var points: PackedVector3Array=owner._bogie_points()
	var bogies: Array=owner._bogies
	for i in bogies.size():
		var score := points[i].distance_squared_to(_ear.position)
		if score<best: best=score; own=bogies[i]
	# The coach's first and last bogies (their points are among those above).
	var first:=-1;var last:=-1
	for i in bogies.size():
		if bogies[i].car==own.car:
			if first<0: first=i
			last=i
	if first<0 or first==last: return
	var same:=[bogies[first],bogies[last]]
	var front: Vector3=points[first]
	var rear: Vector3=points[last]
	var tangent := (front-rear).normalized()
	var middle := (front+rear)*.5
	var local: Vector3 = _ear.position-middle
	_owner_context={owner=owner,car=own.car,front=same[0].x,rear=same[-1].x,along=local.dot(tangent),
		side=local.dot(tangent.cross(Vector3.UP)),height=local.y,back=(same[0].x+same[-1].x)*.5-local.dot(tangent)}

## The ear's position dt seconds from now, for the arrival-time solver: sampled once a frame
## every TRACK_STEP s over TRACK_FROM..TRACK_TO and interpolated in between (4 Dec 2026: the
## solver called _receiver_at up to twelve times per queued clack, about 2,000 walks of the
## train's path a frame with 90 clacks queued, up to 40 ms). Between samples 0.05 s apart the
## ear moves along the coach's own curve: at 30 m/s on a 500 m radius the chord is under a
## millimetre off, under 2 microseconds of arrival time against a 21-microsecond sample, so
## what is heard is the same. Outside the sampled span it is worked out exactly.
const TRACK_STEP := .05
const TRACK_FROM := -1.0
const TRACK_TO := 1.5
var _track_frame := -1
var _track_time := -INF
var _track_points := PackedVector3Array()
var _track_known := PackedByteArray()
const TRACK_COUNT := 51 # int(round((TRACK_TO-TRACK_FROM)/TRACK_STEP))+1

func _receiver_track(dt: float) -> Vector3:
	if _owner_context.is_empty() or dt<TRACK_FROM or dt>TRACK_TO:return _receiver_at(dt)
	if _track_frame!=Engine.get_process_frames() or _track_time!=_time:
		_track_frame=Engine.get_process_frames();_track_time=_time
		_track_points.resize(TRACK_COUNT);_track_known.resize(TRACK_COUNT);_track_known.fill(0)
	var x:=(dt-TRACK_FROM)/TRACK_STEP
	var i:=mini(int(x),TRACK_COUNT-2)
	return _track_point(i).lerp(_track_point(i+1),x-i)

## _receiver_at(TRACK_FROM+i*TRACK_STEP), with the coach's ends from the owner's grid;
## each point worked out the first time it is needed in the frame.
func _track_point(i: int) -> Vector3:
	if _track_known[i]==0:
		var ctx := _owner_context
		var front: Vector3=ctx.owner._grid_point(ctx.front,i)
		var rear: Vector3=ctx.owner._grid_point(ctx.rear,i)
		var tangent := (front-rear).normalized()
		_track_points[i]=(front+rear)*.5+tangent*ctx.along+tangent.cross(Vector3.UP)*ctx.side+Vector3.UP*ctx.height
		_track_known[i]=1
	return _track_points[i]

## Acoustics.curved_arrival(source,contact_time,_receiver_track), its arithmetic as there,
## calling the ear track directly rather than through a Callable made at each call.
func _curved_arrival(source: Vector3, contact_time: float) -> float:
	var delay := 0.0
	for i in 12:
		var next := _receiver_track(contact_time+delay).distance_to(source)/Acoustics.C
		if absf(next-delay)<1e-10:
			delay=next
			break
		delay=next
	return contact_time+delay

func _receiver_at(dt: float) -> Vector3:
	if _owner_context.is_empty(): return _ear.position+_receiver_velocity*dt
	var ctx := _owner_context
	var front: Vector3=ctx.owner._point_at(ctx.front,dt)
	var rear: Vector3=ctx.owner._point_at(ctx.rear,dt)
	var tangent := (front-rear).normalized()
	return (front+rear)*.5+tangent*ctx.along+tangent.cross(Vector3.UP)*ctx.side+Vector3.UP*ctx.height

func _process(delta: float) -> void:
	# Marked and timed for the stall recorder (game/hang_watchdog.gd).
	const Watch:=preload("res://game/hang_watchdog.gd")
	var where: String="sound: track "+(train.id if train!=null else "?")
	Watch.mark(where);var began:=Time.get_ticks_usec()
	_update(delta)
	Watch.slow(where,(Time.get_ticks_usec()-began)*.001);Watch.mark("idle")

func _update(delta: float) -> void:
	last_process_ms=0
	if train==null or _paused or _track.stream_paused: return
	var started := Time.get_ticks_usec()
	# Another train too far off to hear makes no track sound at all (its horn and
	# engine are separate and carry on). It is only watched, four times a second,
	# for coming back within earshot of wherever the listener is.
	if _asleep:
		_wake_in-=delta
		if _wake_in>0: return
		_wake_in=WAKE_CHECK
		if distance_to_listener()>WAKE_DISTANCE: return
		_wake();nearest_distance=WAKE_DISTANCE
	# Another train some way off is controlled every second frame, with the time
	# that has passed: its contacts are still timed within the interval and
	# looked ahead for, and its levels change slowly at that distance.
	_pending_delta+=delta*simulation_rate
	_pending_frames+=1
	if _pending_frames<update_interval(): return
	var step := _pending_delta
	_pending_delta=0.0;_pending_frames=0
	# The first update after a pause (the loading screen lifting) takes one frame, not
	# the length of the frame that ended the pause (0.4 s: a look-ahead that scheduled
	# hundreds of clacks at once, 19 ms a frame to work through; 4 Dec 2026).
	if _resumed:
		_resumed=false;step=minf(step,RESUME_STEP)
	_track_sound(train.speed,train.speed*3.6,step)
	if ranged() and nearest_distance>SILENT_DISTANCE: _sleep()
	last_process_ms=(Time.get_ticks_usec()-started)*.001
	# Whole updates by train, for the frame trace: "=own" the listener's train, "=other" the rest.
	if game!=null and game.get("profiling")==true:
		_part("=own" if game.train==train else "=other",started)

## The train the listener is on, the one the microphone follows, and every
## train when there is no game (tools, tests, the reference player).
func is_own() -> bool:
	return game==null or game.train==train or listener_owner==self or reference_mode

## Frames between control updates: every frame for your own train and for
## anything within 200 m of the listener.
func update_interval() -> int:
	if is_own() or nearest_distance<200.0: return 1
	return 2

## Whether the listening range applies: to every train in the game, your own
## included (a free camera 100 m from it hears nothing of it but its horn); not to
## tools and tests without a game, nor to the reference player.
func ranged() -> bool:
	return game!=null and not reference_mode

## Rolling, joints and squeal fade out between 40 and 70 m from the listener.
func track_fade() -> float:
	return 1.0 if not ranged() else 1.0-smoothstep(FADE_DISTANCE,SILENT_DISTANCE,nearest_distance)

## Called once the train's sound nodes are all made: a train out of range starts dormant.
func settle_range() -> void:
	if ranged() and not _asleep and distance_to_listener()>WAKE_DISTANCE: _sleep()

## Distance from the listener (the camera: your seat, not the locomotive) to the
## nearest part of this train, sampled at five points along it.
func distance_to_listener() -> float:
	var ear: Vector3=_listener().position
	var nearest:=INF
	var snap:=_route_snap()
	for i in 5: nearest=minf(nearest,_point_at(train.length*i/4.0,0,snap).distance_to(ear))
	return nearest

## Dormant: every player stopped (a stopped player costs the mixer nothing; one
## playing at -120 dB costs as much as one heard) and the train's buses bypassed
## (a reverb runs on silence otherwise).
func _sleep() -> void:
	_asleep=true;_wake_in=WAKE_CHECK
	reset_positions()
	_roll_gain=0.0
	for b in _bogies: b.erase("ids")
	_roll_pb=null
	for player in get_children():
		if player is AudioStreamPlayer: player.stop()
	_track_pb=null;_body_pb=null;_body_bus_pb=null
	for name in _buses: Layers.bypass(name,true)
	_standing_positions=[]
	for node in companions:
		if is_instance_valid(node): node.set_dormant(true)

func _wake() -> void:
	_asleep=false
	for name in _buses: Layers.bypass(name,false)
	# Clack, body and locomotive-body players start again with their next sound.
	for route in _routes: route.key="";route.until=0.0
	_route_keys_dirty=true
	if _hiss!=null: _restart_rolling(_buses[0])
	reset_positions()
	for node in companions:
		if is_instance_valid(node): node.set_dormant(false)

func signature_now() -> String:
	return str(train.path[0]) if not train.path.is_empty() else ""

func _track_sound(v: float,kmh: float,delta: float=1.0/60.0) -> void:
	if layout==null or _paused: return
	_route_assignments=0
	var profiling: bool=game!=null and game.get("profiling")==true
	var mark:=Time.get_ticks_usec()
	if game!=null:listening=game.audio_space
	# Heard from outside, the track takes the voice matched to a recorded pass-by.
	if enhanced():OutsideVoice.apply(Space.revised and not _onboard(),Space.revised)
	var context:="%s:%d" % [train.id,int(listening.get("car",-1))] if enhanced() and game.train==train and listening.get("inside",false) else ""
	if context!=_body_context:
		_body_context=context;_body_ids.clear()
		_body_player.stop();_body_pb=null
	if _transmission!=null:_transmission.cutoff_hz=lerpf(_transmission.cutoff_hz,received().y,1-exp(-delta/.1))
	if _room!=null:_room.wet=float(listening.get("room",0)) if enhanced() else 0.0
	if _air_room!=null:_air_room.wet=float(listening.get("room",0))*.6 if enhanced() else 0.0
	var bore: float=float(listening.get("tunnel",0.0))
	if _room!=null:_room.room_size=lerpf(.25,.6,bore)
	if _air_room!=null:_air_room.room_size=lerpf(.35,.85,bore);_air_room.damping=lerpf(.8,.45,bore)
	if profiling:mark=_part("voicing",mark)
	_time+=delta
	Timing.refresh()
	_start_window=maxf(.16,Timing.prediction_seconds(delta,simulation_rate)+.02)
	var perspective := 2 if _passenger() else (1 if _enclosed_cab() else (3 if _onboard() else 0))
	if _perspective!=perspective:
		reset_positions()
		for route in _routes: route.key=""; route.until=0.0
		_route_keys_dirty=true
		_perspective=perspective
	var focus: Vector3=camera.global_position if _onboard() else camera.pivot
	if not joint_override.is_empty(): _selection=joint_override
	elif reference_mode:
		if _selection.is_empty() or focus.distance_squared_to(_focus)>.25:
			if is_instance_valid(listener_owner) and listener_owner!=self and not listener_owner._selection.is_empty() and listener_owner._focus.distance_squared_to(focus)<.25:
				_selection=listener_owner._selection; _focus=listener_owner._focus
			else:
				_selection=Model.listening_joint(world.graph,focus); _focus=focus
	elif _selection.is_empty():
		# Gameplay uses the real eye and every swept contact. Nearest-joint
		# projection belongs only to the single-joint website reference mode.
		_selection={edge=train.path[0].edge,joint=0}
	if _selection.is_empty(): return
	var target := _listener()
	if _ear.is_empty(): _ear=target.duplicate(); _previous_target=target.position
	_receiver_velocity=(target.position-_previous_target)/maxf(.00001,delta)
	if enhanced() and _onboard():_receiver_velocity=listening.get("velocity",Vector3.ZERO)
	if _receiver_velocity.length()>100: _receiver_velocity=Vector3.ZERO
	_previous_target=target.position
	var smooth := 1-exp(-delta/(.008 if _onboard() else .035))
	_ear.position=_ear.position.lerp(target.position,smooth)
	_ear.forward=_ear.forward.lerp(target.forward,smooth).normalized(); _ear.up=target.up
	if profiling:mark=_part("ear",mark)
	_prepare_receiver()
	if profiling:mark=_part("receiver",mark)
	# A standing train with nothing sounding: its axles, contacts and history are as
	# they were, so none of it is worked out again (3 ms a frame for the trains standing
	# at Thiruvananthapuram Central). Only the distance to the listener is followed, for
	# the range, and the history gets a frame a second so it stays continuous.
	if v<=.001 and _rolling_idle and _events.is_empty() and _squeals.is_empty() and not _standing_positions.is_empty() 			and _standing_positions.size()==_sched.axles.size() and train.odometer==_standing_odometer and signature_now()==_standing_signature:
		if _time-_last_history>=1.0: _record_history(_standing_positions,v); _last_history=_time
		var nearest:=INF
		for b in _bogies:
			if b.has("target"): nearest=minf(nearest,b.target.distance_to(_ear.position))
		if nearest<INF: nearest_distance=nearest
		_stop_idle_players()
		if profiling:_part("standing",mark)
		if mix_log!=null:_log(["standing"]);_log_frame()
		return
	# A train that has not moved since the last frame is where it was: its axles
	# need no locating again (a standing 22-coach train has 94 of them).
	if profiling:mark=_part("gate",mark)
	var positions: Array = _standing_positions
	if v>.001 or positions.size()!=_sched.axles.size() or train.odometer!=_standing_odometer or signature_now()!=_standing_signature:
		positions = []
		var snap:=_route_snap()
		for a in _sched.axles: positions.append(_locate_at(a.x,0,snap))
		_standing_positions=positions;_standing_odometer=train.odometer;_standing_signature=signature_now()
	if profiling:mark=_part("locate",mark)
	var hits := _sweep.advance(positions,layout,delta)
	if profiling:mark=_part("sweep",mark)
	if _sweep.discontinuity or train.cab_end!=_last_cab:
		_cancel_events(true); _history.clear(); _forget_recent()
		for voice in _squeals: _stop_squeal(voice)
		_squeals.clear()
	_last_cab=train.cab_end
	# Predict far enough ahead for the measured device buffer and full attack.
	# Cancel unsounded predictions when
	# braking/route edits invalidate them; physical swept hits can schedule anew.
	var signature := str(train.path[0]) if not train.path.is_empty() else ""
	if absf(v-_last_speed)>.08 or signature!=_route_signature or v<=.001:
		_cancel_events(false)
	_last_speed=v; _route_signature=signature
	if profiling:mark=_part("cancel",mark)
	_update_events(delta)
	if profiling:mark=_part("events",mark)
	_stop_idle_players()
	if profiling:mark=_part("idle",mark)
	for h in hits:
		var at: Dictionary=positions[h.axle]
		_schedule(h.axle,h.contact,h.relative,at.dir if at.edge==h.contact.edge else 0)
	if profiling:mark=_part("schedule",mark)
	if v>.001:
		var lead := Timing.prediction_seconds(delta,simulation_rate)
		var snap:=_route_snap()
		# An axle whose next `travel` metres stay on its edge and hold no contact (with a
		# centimetre to spare, against rounding a millionth of that) has nothing to find:
		# three axles in four at a joint spacing of 13 m (5 Dec 2026).
		var travel: float=absf(train.speed*lead)
		var edges: Dictionary=world.graph.edges
		var edge_id=null
		var length:=0.0
		for i in positions.size():
			var now: Dictionary=positions[i]
			var x: float=_sched.axles[i].x
			if x-train.speed*lead>=0:
				if now.edge!=edge_id: edge_id=now.edge;length=edges[edge_id].length
				var s: float=now.s
				var to: float=s+now.dir*travel
				var lo:=minf(s,to)-.01
				var hi:=maxf(s,to)+.01
				if lo>0 and hi<length and not layout.any_within(edge_id,lo,hi): continue
			var ahead := _locate_at(x,lead,snap)
			for h in Sweep.between(now,ahead,layout,lead,0): _schedule(i,h.contact,lead+h.relative,ahead.dir if ahead.edge==h.contact.edge else (now.dir if now.edge==h.contact.edge else 0))
		if not _flats.is_empty(): _schedule_flats(lead,snap)
	if profiling:mark=_part("lookahead",mark)
	if _time-_last_history>=.025 or _history.frames.is_empty():
		_record_history(positions,v); _last_history=_time
	if profiling:mark=_part("history",mark)
	_update_rolling(v,delta)
	if profiling:mark=_part("rolling",mark)
	_update_squeal(v,delta)
	if profiling:mark=_part("squeal",mark)
	if mix_log!=null:_log_frame()

## The settings this train's sound leaves on its buses and players at the end of an update.
func _log_frame() -> void:
	var playing:=0
	for player in get_children():
		if player is AudioStreamPlayer and player.playing:playing+=1
	_log(["frame",_time,_hiss.gain if _hiss!=null else 0.0,_transmission.cutoff_hz if _transmission!=null else 0.0,_room.wet if _room!=null else 0.0,
		_air_room.wet if _air_room!=null else 0.0,_roll_gain,nearest_distance,playing,_events.size(),_squeals.size(),_rolling_idle,_asleep])

func _cancel_events(all: bool) -> void:
	for i in range(_events.size()-1,-1,-1):
		var event: Dictionary=_events[i]
		if not all and event.contact_time<=_time: continue
		if mix_log!=null:_log(["cancel",event.key,event.ids.size()])
		for id in event.ids: event.playback.stop_stream(id)
		_stop_body(event)
		if event.has("deck") and not event.deck.is_empty():
			for id in event.deck[1]: event.deck[0].stop_stream(id)
		_recent.erase(event.key)
		_events.remove_at(i)

var _axle_prefix := PackedStringArray()

## `dir`: the axle's direction along the contact's edge (+1 / -1), 0 when not known.
func _schedule(axle: int,contact: Dictionary,relative: float,dir: int=0) -> void:
	if reference_mode and (contact.edge!=_selection.edge or contact.id!=_selection.joint): return
	# str(axle)+"/" made once per axle: looking ahead finds each contact some ten frames running.
	while _axle_prefix.size()<=axle: _axle_prefix.append(str(_axle_prefix.size())+"/")
	var key: String = _axle_prefix[axle]+contact.key
	if _recent.has(key):
		if relative<=0:
			for previous in _events:
				if previous.key==key and not previous.started: previous.contact_time=_time+relative
		return
	_recent[key]=_time;_recent_keys.append(key);_recent_times.append(_time)
	var source: Vector3=contact.source
	if source.distance_squared_to(_ear.position)>IMPACT_PREFETCH_DISTANCE*IMPACT_PREFETCH_DISTANCE:
		culled_impacts += 1
		return
	var time := _time+relative
	var arrival: float
	if _onboard(): arrival=_time+_curved_arrival(source,relative)
	else: arrival=time+Model.propagation(source,_ear.position)
	var jid: int=0 if reference_mode else contact.id
	var identity: Dictionary=_identities[axle]
	var variant := Acoustics.variant(identity,jid)
	var gain: float=identity.load*contact.strength*Data.MASTER*track_level*track_fade()
	if identity.order==1: gain*=db_to_linear(clang_balance_db)
	if _passenger(): gain*=sqrt(2)
	if _open_coach(): gain*=db_to_linear(OPEN_COACH_IMPACT_DB)
	gain*=db_to_linear(remote_balance().y)
	if not _owner_context.is_empty() and _owner_context.owner==self and train.speed>.01:
		var leading := -1
		var balance := false
		if _passenger():
			var pair := Acoustics.passenger_pair(_bogies,_owner_context.car,_owner_context.back)
			if axle==pair.x: leading=pair.y; balance=true
		elif identity.locomotive and identity.vehicle==_owner_context.car:
			for i in _identities.size():
				if _identities[i].vehicle==identity.vehicle and (leading<0 or _identities[i].x<_identities[leading].x): leading=i
		if leading>=0 and leading!=axle:
			var own := Acoustics.body_level(identity,jid,source,relative,_receiver_at)
			var other: Dictionary=_identities[leading]
			var front := Acoustics.body_level(other,jid,source,relative+(other.x-identity.x)/train.speed,_receiver_at)
			gain*=Acoustics.passenger_gain(own,front) if balance else Acoustics.cab_gain(own,front)
	var priority := gain*Model.falloff(source.distance_to(_ear.position),false)
	if identity.locomotive and _source_voice(): gain*=db_to_linear(LOCO_OUTSIDE_DB)
	var event := {key=key,axle=axle,contact=contact,contact_time=time,arrival=arrival,source=source,variant=variant,gain=gain,heavy=identity.locomotive,
		ids=[],end=arrival-Data.KERNEL_LEAD+Data.KERNEL_SECONDS,heard=false,virtual=false,route="",started=false,priority=priority,bypass=not _onboard() and jid==0}
	# Retained contacts keep physical identity even when voice-budget virtualized.
	# Inaudible remote contacts never enter the costly retarded-arrival queue.
	_events.append(event)
	# The low joint thumps through the floor of the listener's coach were removed on
	# 2 December 2026 at the user's word: the mix is traction, rolling, clacks, curve
	# screech, wind, brake hiss and horn, nothing else.
	if arrival-_time<=_start_window: _start_event(event)
	if contact.kind=="frog" and details: _schedule_wing(axle,contact,relative,dir)

## The wheel's second hit at a crossing (points clatter, 7 December 2026). Running in facing
## the crossing, the wheel drops off the wing rail just before it lands on the nose; trailing,
## it leaves the nose and lands on the wing rail just after. A lighter strike of the same
## bank (native pitch, full decay) WING_GAP from the nose's: about 40 ms apart at 30 km/h,
## one thicker hit at speed. Scheduled with the nose's hit, once (its key is its own).
func _schedule_wing(axle: int,contact: Dictionary,relative: float,dir: int) -> void:
	var gain:=detail_gain("points")
	var v:=absf(train.speed)
	if gain<=0 or v<.05: return
	var label: String=str(contact.get("label",""))
	var node: String=label.substr(0,label.rfind("/")) if "/" in label else ""
	var away: int=1 if world.graph.edges[contact.edge].a==node else -1
	var facing: bool=dir==0 or dir==away
	var wing: Dictionary=contact.duplicate()
	wing.key=str(contact.key)+("w" if facing else "t");wing.kind="wing";wing.id=int(contact.id)+50
	wing.strength=float(contact.strength)*WING_STRENGTH*gain
	var at: float=relative+(-WING_GAP if facing else WING_GAP)/v
	# Facing at a crawl the drop comes before the nose was looked ahead for: it is started
	# at most 15 ms late (within the kernel's 21 ms lead, so its hit is whole), still first.
	if facing: at=maxf(at,minf(relative,0.0)-.015)
	_schedule(axle,wing,at)

## Flat wheels (7 December 2026): a few vehicles (Detail.flats, by service and car) run with
## a flat on one wheel, which strikes the rail once a turn. The approved impact bank, native
## pitch and full decay, as a joint's clack, from the wheel's rail; stronger with speed.
## Timed from the shown odometer as the contacts are, looked ahead as far as they are.
func _schedule_flats(lead: float,snap: RouteSnap) -> void:
	var gain:=detail_gain("flats")
	var v:=absf(train.speed)
	if gain<=0 or v<.3: return
	var odometer: float=motion.odometer() if motion!=null and motion.has_method("odometer") else train.odometer
	var reach:=odometer+v*lead
	var strength:=FLAT_STRENGTH*gain*(.25+.75*smoothstep(1.5,25.0,v))
	for flat: Dictionary in _flats:
		var turn: float=flat.turn
		var k:=floori((reach-float(flat.phase))/turn)
		var past:=floori((odometer-float(flat.phase))/turn)
		# Strikes still to come are offered every frame until they have passed (one cancelled
		# by a change of speed is made again); after a jump, only those to come.
		var last: int=int(flat.get("last",past))
		if k-last>4 or last>k: last=past
		flat.last=past
		for n in range(last+1,k+1):
			var key:="flat:%d:%d"%[flat.axle,n]
			if _recent.has(str(flat.axle)+"/"+key): continue
			var relative:=(float(flat.phase)+n*turn-odometer)/v
			var loc:=_locate_at(float(_sched.axles[flat.axle].x),relative,snap)
			var e: Dictionary=world.graph.edges[loc.edge]
			var i:=_segment_of(e,loc.s)
			var source:=_edge_position(e,i,loc.s)+_edge_tangent(e,i,loc.dir).cross(Vector3.UP)*float(flat.side)*.838+Vector3.UP*.3
			# One route (filter bus) per flat wheel, kept while it turns ("route").
			_schedule(flat.axle,{edge=loc.edge,s=loc.s,id=FLAT_ID+int(flat.axle),key=key,route="flat:%d"%flat.axle,
				kind="flat",side=flat.side,strength=strength*float(flat.depth),source=source,label="flat"},relative)

const SETTLED := .05
const MAX_ROUTE_ASSIGNMENTS := 2
const DEFER_UNTIL := .05   # s before the sound must begin: no deferring later than this
var _route_assignments := 0

func _start_event(event: Dictionary) -> void:
	var source: Vector3=event.source
	var delay: float=event.arrival-_time-Data.KERNEL_LEAD
	event.started=true
	var timed: bool=game!=null and game.get("profiling")==true
	var began:=Time.get_ticks_usec()
	var buffered := _device_delay()*simulation_rate
	if timed:began=_part("st_timing",began)
	var offset := maxf(0,Data.PAD-delay+buffered)
	# A slow presentation frame may miss the attack while a physical joint's
	# decay is still audible. Seek to its true age, including device latency;
	# discard only exhausted kernels. Never restart an old clack at its attack.
	# (The channels in use are counted only when the first two tests pass.)
	if source.distance_to(_ear.position)>1600 or offset>=Data.PAD+Data.KERNEL_SECONDS or _channels()+2>MAX_IMPACT_CHANNELS:
		event.virtual=true
		if mix_log!=null:_log(["virtual",event.key,_time])
		return
	# A clack that needs a route of its own costs two or three mixer calls, each waiting
	# for the audio thread. Over a cluster of joints a dozen started in one frame (26-49 ms
	# frames, 4 Dec 2026): at most MAX_ROUTE_ASSIGNMENTS take a new route per update, the
	# rest start a frame or two later from the right place in the sample (the offset above
	# is worked out when it starts), so what is heard and when is unchanged.
	if _route_assignments>=MAX_ROUTE_ASSIGNMENTS and delay>DEFER_UNTIL and not _has_route(_route_key_of(event)):
		event.started=false
		if mix_log!=null:_log(["defer",event.key,_time])
		return
	if timed:began=_part("st_check",began)
	var route := _route_for(event.contact,event.priority,event.bypass,event.get("heavy",false))
	if timed:began=_part("st_route",began)
	if route.is_empty():
		event.virtual=true
	else:
		# No playback when the mixer has no output device (Windows invalidates it when a
		# display or audio device changes): the clack is kept as a silent one, not played
		# on nothing (80 script errors in a source run; undefined in a packaged one).
		if route.playback==null:
			event.virtual=true
			return
		event.route=route.bus; event.playback=route.playback
		# Set only when it differs: a player's volume is a mixer call.
		if route.player.volume_db!=_track.volume_db: route.player.volume_db=_track.volume_db
		if timed:began=_part("st_volume",began)
		var gains: Vector2 = Acoustics.stereo(source,_ear.position,_ear.forward,_ear.up,600 if event.bypass else 1600)*event.gain*received().x
		output_delay_ms=_device_delay()*1000
		event.output_delay=buffered; event.offset=offset; event.scheduled_at=_time
		for side in 2:
			event.ids.append(event.playback.play_stream(_kernel(event.variant,side),offset,linear_to_db(maxf(.000001,gains[side])),Space.doppler(source,_ear.position,Vector3.ZERO,_receiver_velocity) if enhanced() else 1.0))
			if mix_log!=null:_log(["clack",event.key,side,event.variant,offset,linear_to_db(maxf(.000001,gains[side])),Space.doppler(source,_ear.position,Vector3.ZERO,_receiver_velocity) if enhanced() else 1.0,_routes.find(route),_time])
		if event.get("heavy",false) and _source_voice():
			var body:=_loco_body()
			event.body_ids=[]
			# Its player may not be playing yet (not in the tree): no body layer this once.
			for side in (2 if body!=null else 0):event.body_ids.append(body.play_stream(_kernel(event.variant,side),offset,linear_to_db(maxf(.000001,gains[side]))+((LOCO_BODY_INSIDE.gain_db if _inside() else LOCO_BODY.gain_db) if experiment_body_db==INF else experiment_body_db),1.0))
			if mix_log!=null:_log(["locobody",event.key,body!=null])

		if decks!=null: event.deck=decks.strike(self,event,offset,gains)
		if timed:began=_part("st_play",began)
		route.until=maxf(route.until,event.end); route.priority=event.priority
		if -1 in event.ids:
			for id in event.ids:
				if id>=0: event.playback.stop_stream(id)
			event.ids=[]; event.virtual=true

## Timing.delay_seconds() (the output latency and the time to the mixer's next block),
## with the time to the next block read from the mixer once a frame and carried forward
## by the clock for the rest of the frame. 5 Dec 2026: each read waited for the audio
## thread, 0.3 ms a frame in the head-out view and 4-7 ms in a frame that started a
## cluster of clacks. Carried forward it is the driver's own formula (the last block's
## time plus its length, less the time now); it differs from a fresh read only by the
## mixer's jitter in starting a block, well under a millisecond, which moves a clack's
## start in its sample by as much, the uncertainty every read already had (the clack
## plays from the next block, not from the moment it was read).
static var _delay_frame := -1
static var _delay_read := 0.0
static var _delay_at := 0
static func _device_delay() -> float:
	if not Timing._realtime: return Timing.delay_seconds()
	var now:=Time.get_ticks_usec()
	var next: float
	if _delay_frame!=Engine.get_process_frames():
		_delay_frame=Engine.get_process_frames()
		_delay_read=AudioServer.get_time_to_next_mix();_delay_at=now
		next=_delay_read
	else:
		next=_delay_read-(now-_delay_at)*.000001
		# A block mixed since the read: the next one is a block later.
		if _delay_read>0 and Timing.mix_period>.001:
			while next<0: next+=Timing.mix_period
	return Timing.output_latency+maxf(0.0,next)

func _channels() -> int:
	var channels := 0
	for pending in _events: channels+=pending.ids.size()
	return channels

## The route key a clack's contact takes (made once per clack: a deferred one asks every frame).
func _route_key_of(event: Dictionary) -> String:
	if not event.has("route_key"):
		event.route_key=str(event.contact.get("route",event.contact.get("key","")))+("/heavy" if event.get("heavy",false) else "")
	return event.route_key

## Whether a route is taken by `key`, from a set of the routes' keys made again only when
## one changes (a dozen deferred clacks each searched all the routes every frame).
var _route_keys := {}
var _route_keys_dirty := true
func _has_route(key: String) -> bool:
	if _route_keys_dirty:
		_route_keys.clear()
		for route in _routes: _route_keys[route.get("key")]=true
		_route_keys_dirty=false
	return _route_keys.has(key)

var _body_bus_player: AudioStreamPlayer
var _body_bus_pb: AudioStreamPlaybackPolyphonic

## The playback of the locomotive clack body bus (LOCO_BODY), made on first use.
func _loco_body() -> AudioStreamPlaybackPolyphonic:
	if _body_bus_player==null:
		var low:=AudioEffectLowPassFilter.new();low.cutoff_hz=LOCO_BODY.cutoff;low.db=AudioEffectFilter.FILTER_12DB
		var bus:=_make_filter_bus("locobody",low)
		var index:=AudioServer.get_bus_index(bus)
		var verb:=AudioEffectReverb.new();verb.room_size=LOCO_BODY.room;verb.damping=LOCO_BODY.damping;verb.spread=LOCO_BODY.spread
		verb.hipass=0.0;verb.dry=0.0;verb.wet=1.0;verb.predelay_msec=LOCO_BODY.delay_ms;verb.predelay_feedback=0.0
		AudioServer.add_bus_effect(index,verb)
		_loco_verb=verb;_loco_verb_inside=false
		var after:=AudioEffectLowPassFilter.new();after.cutoff_hz=LOCO_BODY.cutoff;after.db=AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(index,after)
		AudioServer.add_bus_effect(index,_loco_eq())
		_body_bus_player=_poly_player(48);_body_bus_player.bus=bus
		_body_bus_pb=_body_bus_player.get_stream_playback()
	_body_bus_pb=_playing(_body_bus_player,_body_bus_pb);_loco_body_until=_time+IDLE_AFTER+1.0
	var inside:=_inside()
	if _loco_verb!=null and inside!=_loco_verb_inside:
		_loco_verb_inside=inside
		_loco_verb.room_size=LOCO_BODY_INSIDE.room if inside else LOCO_BODY.room
		_loco_verb.damping=LOCO_BODY_INSIDE.damping if inside else LOCO_BODY.damping
	return _body_bus_pb

func _stop_body(event: Dictionary) -> void:
	if _body_bus_pb==null or not _body_bus_player.playing:return
	for id in event.get("body_ids",[]):_body_bus_pb.stop_stream(id)

static func _loco_eq() -> AudioEffectEQ21:
	var eq:=AudioEffectEQ21.new()
	for band in LOCO_EQ.size():eq.set_band_gain_db(band,LOCO_EQ[band])
	return eq

## A clack's kernel: outside, the copy whose treble dies away as in the recording.
func _kernel(variant: int,side: int) -> AudioStream:
	var wav=_routed[variant][side]
	return ClackTail.shortened(wav) if _source_voice() and wav is AudioStreamWAV else wav

## Outside, with the voicing matched to the recorded pass-by (outside_track_voice.gd).
func _outside_voice() -> bool:
	return _source_voice() and not _onboard()

## The clack's own character matched to the recorded pass-by (its EQ, its short treble
## tail, the locomotive's heavier voice): wherever the listener is, since aboard the
## coach's closure and the wind are applied on top of it as before.
func _source_voice() -> bool:
	return enhanced() and Space.revised

## Outside, a clack loses its treble faster with distance than the benchmark law
## gives: the outside EQ lifts 11-16 kHz, and with the benchmark law it brought the
## treble of every joint further along back as a steady hiss between the near clacks.
const OUTSIDE_TREBLE_FALL_M := 4.0

## The low-pass of a joint's route; a locomotive's clack is darker outside.
func _route_cutoff(source: Vector3,heavy: bool) -> float:
	var cutoff:=minf(received().y,Acoustics.impact_cutoff(source,_ear.position,_onboard(),_enclosed_cab(),_owner_context.get("side",.4)))*(1.0-WET_DULL*wet_rail)
	if not _outside_voice():return cutoff
	var far:=maxf(0,Vector2(source.x-_ear.position.x,source.z-_ear.position.z).length()-Vector2(3.8,5.8).length())
	cutoff=minf(cutoff,18000.0/(1+far/OUTSIDE_TREBLE_FALL_M))
	return minf(cutoff,LOCO_OUTSIDE_CUTOFF) if heavy else cutoff

## A joint route: its own bus (low-pass, then the locomotive EQ) and a polyphonic player.
func _new_route() -> Dictionary:
	var filter := AudioEffectLowPassFilter.new()
	# Web Audio low-pass Q is decibels: Q=.5 -> linear 10^(.5/20).
	filter.resonance=pow(10,.5/20); filter.db=AudioEffectFilter.FILTER_6DB
	var bus := _make_filter_bus("joint%d"%_routes.size(),filter)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus),_loco_eq())
	var player := _poly_player(32)
	player.bus=bus
	var slot:={bus=bus,filter=filter,player=player,playback=player.get_stream_playback(),until=0.0,priority=0.0}
	_routes.append(slot)
	return slot

## The listener's own train builds all its joint routes, its locomotive body bus and the
## shortened clack copies before play (4 Dec 2026): made on first use, they were all made in the first frame
## of play, 79 ms of mixer bus changes. A route made here waits as an expired one does
## (stopped, `until` 0) and taking a route resets its filter either way, so what is
## heard is unchanged.
func prepare_routes() -> void:
	# The treble-shortened clack copies (ClackTail) were made on each kernel's first use,
	# 20-40 ms of GDScript apiece, all in the first half second of play: made here, once
	# (they are cached by the source sample, the same copies as before).
	for pair in _routed:
		for wav in pair:
			if wav is AudioStreamWAV:ClackTail.shortened(wav)
	while _routes.size()<MAX_JOINT_ROUTES:
		var slot:=_new_route()
		slot.key="";slot.player.stop();slot.playback=null
		_route_keys_dirty=true
	if _body_bus_player==null:
		_loco_body()
		_body_bus_player.stop();_body_bus_pb=null;_loco_body_until=-INF

func _route_for(contact: Dictionary,priority: float,bypass: bool,heavy: bool=false) -> Dictionary:
	# A locomotive's clacks at a joint take routes of their own (another cut-off).
	# A flat wheel's strikes share one route while it turns ("route"; the joints have none).
	var key: String=str(contact.get("route",contact.key))+("/heavy" if heavy else "")
	for route in _routes:
		if route.key==key:
			# Its player stops when the route has been idle (_stop_idle_players): start it
			# again, or the clack would have nothing to play on (a joint hit again after
			# more than half a second, as under a slow train).
			route.playback=_playing(route.player,route.playback)
			if contact.has("route"): route.source=contact.source
			return route
	var slot: Dictionary={}
	var stolen:=false
	for route in _routes:
		if route.until<_time: slot=route; break
	if slot.is_empty() and _routes.size()<MAX_JOINT_ROUTES:
		slot=_new_route()
	if slot.is_empty():
		stolen=true
		for route in _routes:
			if slot.is_empty() or route.priority<slot.priority: slot=route
		if priority<=slot.priority: return {}
		for event in _events:
			if event.route==slot.bus:
				if mix_log!=null:_log(["stolen",event.key,event.ids.size()])
				for id in event.ids: event.playback.stop_stream(id)
				event.ids=[]; event.virtual=true
	_route_assignments+=1
	var index := AudioServer.get_bus_index(slot.bus)
	# Recreate the filter instance to prevent a previous joint's IIR tail leaking. A route
	# that has never sounded has no tail: its filter is as new (4 Dec 2026: each of these
	# mixer calls waits for the audio thread, and the first frames of play started dozens
	# of clacks at once, about 20 ms a frame).
	# Nor has a route whose last sound ended a moment ago (SETTLED s: its low-pass has
	# run on silence since, far longer than its memory): only a route taken while still
	# sounding, or just ended, gets a new filter. Over a run of joints this was two
	# mixer calls per joint, 9-21 ms a frame.
	if slot.get("sounded",false) and (stolen or _time-float(slot.until)<SETTLED):
		AudioServer.remove_bus_effect(index,0)
		slot.filter=slot.filter.duplicate()
		AudioServer.add_bus_effect(index,slot.filter,0)
		slot.erase("low_on") # a re-added effect starts enabled: set it again below
	slot.sounded=true
	slot.filter.cutoff_hz=_route_cutoff(contact.source,heavy)
	# Effect switches are set only when they change (each is a mixer call).
	var low_on:=not bypass
	if slot.get("low_on",null)!=low_on:
		AudioServer.set_bus_effect_enabled(index,0,low_on);slot.low_on=low_on
	# The locomotive EQ (effect 1) only for a locomotive's clacks heard outside.
	var eq_on:=heavy and _source_voice() and experiment_loco_eq
	if slot.get("eq_on",null)!=eq_on:
		AudioServer.set_bus_effect_enabled(index,1,eq_on);slot.eq_on=eq_on
	slot.key=key; slot.heavy=heavy; slot.source=contact.source; slot.bypass=bypass; slot.until=_time; slot.priority=priority
	_route_keys_dirty=true
	if mix_log!=null:_log(["route",_routes.find(slot),key,slot.filter.cutoff_hz,low_on,eq_on])
	slot.playback=_playing(slot.player,slot.playback)
	return slot

## Players that sound only now and then (clack routes, coach body, locomotive body)
## play only while something is sounding on them: Godot mixes a playing player even
## when it is silent and keeps its bus's effects (EQ, reverb) running, and these alone
## held half a core of the mixer at a standing station (docs/performance.md).
const IDLE_AFTER := 2.5     # s of railway time after a sound starts: the longest kernel is 2.34 s
var _body_until := -INF
var _loco_body_until := -INF

func _playing(player: AudioStreamPlayer, playback: AudioStreamPlaybackPolyphonic) -> AudioStreamPlaybackPolyphonic:
	if player.playing and playback!=null: return playback
	player.play()
	return player.get_stream_playback()

func _stop_idle_players() -> void:
	for route in _routes:
		if route.player.playing and _time>route.until+.5:
			route.player.stop();route.playback=null
	if _body_player!=null and _body_player.playing and _time>_body_until:
		_body_player.stop();_body_pb=null
	if _body_bus_player!=null and _body_bus_player.playing and _time>_loco_body_until:
		_body_bus_player.stop();_body_bus_pb=null

func _update_events(delta: float) -> void:
	for i in range(_body_ids.size()-1,-1,-1):
		var body: Dictionary=_body_ids[i]
		if body.at<=_time+_device_delay()*simulation_rate:
			if enhanced() and game.train==train and listening.get("inside",false) and listening.get("car",-1)==body.car:
				_body_pb=_playing(_body_player,_body_pb);_body_until=_time+IDLE_AFTER
				_body_pb.play_stream(_kernels[body.variant],maxf(0,_time-body.at+_device_delay()*simulation_rate),linear_to_db(maxf(.000001,body.gain)),1)
				if mix_log!=null:_log(["body",body.variant,body.gain])
			_body_ids.remove_at(i)
	var onboard:=_onboard()
	var receiver: Vector3=_receiver_at(0.0) if onboard else _ear.position
	var window:=_start_window+.02
	var receiver_travel:=_receiver_velocity.length()*window
	if not _owner_context.is_empty():
		# The bogie midpoint travels at most v*dt. Its offset can rotate by
		# at most twice its length, including a turnout/coach-end transition.
		receiver_travel=_owner_context.owner.train.speed*window+2*(absf(_owner_context.along)+absf(_owner_context.side))+1.0
	while _recent_head<_recent_times.size() and _time-_recent_times[_recent_head]>5.5:
		var key: String=_recent_keys[_recent_head]
		# Only the key as made then: one cancelled and made again since is kept.
		if _recent.get(key,NAN)==_recent_times[_recent_head]: _recent.erase(key)
		_recent_head+=1
	if _recent_head>256:
		_recent_keys=_recent_keys.slice(_recent_head);_recent_times=_recent_times.slice(_recent_head);_recent_head=0
	# Profiling (frame trace): where this loop's time goes, in part_us as ev_*.
	var timed: bool=game!=null and game.get("profiling")==true
	var t_arrival:=0;var t_start:=0;var t_heard:=0;var t_stop:=0;var t_volume:=0;var mark:=0
	var level: float=received().x
	var axes:=_ear_axes()
	for i in range(_events.size()-1,-1,-1):
		var event: Dictionary=_events[i]
		if not event.started:
			if timed:mark=Time.get_ticks_usec()
			if onboard:
				if not Acoustics.impact_can_arrive(event.source,receiver,_time-event.contact_time,window,receiver_travel): continue
				event.arrival=_time+_curved_arrival(event.source,event.contact_time-_time)
				event.end=event.arrival-Data.KERNEL_LEAD+Data.KERNEL_SECONDS
			if timed:
				t_arrival+=Time.get_ticks_usec()-mark;mark=Time.get_ticks_usec()
			if event.arrival-_time<=_start_window: _start_event(event)
			if timed:t_start+=Time.get_ticks_usec()-mark
		if not event.heard and event.arrival<=_time:
			if timed:mark=Time.get_ticks_usec()
			event.heard=true
			contact_event.emit(event.duplicate())
			if event.contact.id<100000: joint_hit.emit(event.contact.edge,event.contact.id,_sched.axles[event.axle].cls)
			debug_events.append({axle=event.axle,contact=event.contact.key,physical=event.contact_time,arrival=event.arrival,variant=event.variant,virtual=event.virtual})
			if debug_events.size()>2048: debug_events.pop_front()
			if timed:t_heard+=Time.get_ticks_usec()-mark
		if event.end<=_time:
			if timed:mark=Time.get_ticks_usec()
			if mix_log!=null:_log(["end",event.key,event.ids.size()])
			for id in event.ids: event.playback.stop_stream(id)
			_stop_body(event)
			_events.remove_at(i)
			if timed:t_stop+=Time.get_ticks_usec()-mark
			continue
		if not event.ids.is_empty():
			if timed:mark=Time.get_ticks_usec()
			var gains: Vector2 = _stereo(event.source,_ear.position,axes[0],axes[1])*event.gain*level
			for side in event.ids.size(): event.playback.set_stream_volume(event.ids[side],linear_to_db(maxf(.000001,gains[side])))
			if mix_log!=null:_log(["ev_vol",event.key,gains.x,gains.y])
			if timed:t_volume+=Time.get_ticks_usec()-mark
	if timed:mark=Time.get_ticks_usec()
	for route in _routes:
		if route.until<_time: continue
		var cutoff := _route_cutoff(route.source,route.get("heavy",false))
		if enhanced() and game.audio_options.headphones:cutoff=minf(cutoff,Space.directional_cutoff(route.source,_ear.position,_ear.forward))
		route.filter.cutoff_hz=lerpf(route.filter.cutoff_hz,cutoff,1-exp(-delta/.05))
		if mix_log!=null:_log(["route_cut",_routes.find(route),route.filter.cutoff_hz])
	if timed:
		for row in [["ev_arrival",t_arrival],["ev_start",t_start],["ev_heard",t_heard],["ev_stop",t_stop],["ev_volume",t_volume],["ev_routes",Time.get_ticks_usec()-mark]]:
			part_us[row[0]]=int(part_us.get(row[0],0))+int(row[1])

func _update_rolling(v: float,delta: float) -> void:
	# Model.normalizer and the nearest distance, worked out as the bogies are placed
	# (Model.falloff's arithmetic written out: called per bogie it was most of the cost).
	var largest := 0.0
	var power := 0.0
	var nearest := INF
	var counted := 0
	var ear: Vector3=_ear.position
	# The bogies' points and tangents, shared with the listener's coach search when this
	# is the listener's train (the same frame's points, worked out once).
	var points:=_bogie_points()
	var snap:=_snap if motion!=null and "_route" in motion else null # _bogie_points has just made it current
	var edges: Dictionary=world.graph.edges
	for k in _bogies.size():
		var b: Dictionary=_bogies[k]
		if snap!=null:
			b.target=points[k]+Vector3.UP*.7
			b.velocity=snap.bogie_tangents[k]*v
		else:
			var loc := _locate_at(b.x)
			var e: Dictionary=edges[loc.edge]
			var i:=_segment_of(e,loc.s)
			b.target=_edge_position(e,i,loc.s)+Vector3.UP*.7
			b.velocity=_edge_tangent(e,i,loc.dir)*v
		var distance: float=b.target.distance_to(ear)
		var weight: float=Data.REF_DISTANCE/(Data.REF_DISTANCE+Data.ROLLOFF*(maxf(Data.REF_DISTANCE,distance)-Data.REF_DISTANCE))
		largest=maxf(largest,weight)
		power+=weight*weight
		if counted==0 or distance<nearest: nearest=distance
		counted+=1
	last_normalizer=largest/maxf(.001,sqrt(power))
	nearest_distance=nearest if counted>0 else 0.0
	var mix := Acoustics.rolling_mix(v*3.6)
	_roll_gain=lerpf(_roll_gain,last_normalizer*mix.x,1-exp(-delta/.035))
	_hiss_db=lerpf(_hiss_db,mix.y,1-exp(-delta/.08))
	# Godot's shelf gain is RBJ A=10^(dB/40), not the amplitude ratio.
	if _hiss!=null: _hiss.gain=pow(10,(_hiss_db-WET_SHELF_DB*wet_rail)/40)
	# Standing still and faded out: stop the voices. Moving off: start them again,
	# from silence (the gain above rises from zero).
	if absf(v)<ROLLING_IDLE_SPEED and _roll_gain<ROLLING_IDLE_GAIN:
		if not _rolling_idle: _idle_rolling()
		return
	if _rolling_idle:
		if absf(v)<ROLLING_IDLE_SPEED: return
		_restart_rolling(_buses[0])
	var shell := db_to_linear(remote_balance().x)
	var fade := track_fade()
	# What is the same for every bogie, worked out once: the same values as before.
	var onboard:=_onboard()
	var follow:=1-exp(-delta/(.008 if onboard else .04))
	var glide:=1-exp(-delta/.04)
	var level: float=received().x
	var axes:=_ear_axes()
	var still: bool=enhanced() and onboard and game.train==train
	var doppler: bool=enhanced()
	var front: Vector3=axes[0]
	var right: Vector3=axes[1]
	for i in _bogies.size():
		var b: Dictionary=_bogies[i]
		var position: Vector3=b.position.lerp(b.target,follow) if b.started else b.target
		b.position=position
		b.started=true
		# source_pitch(b.target,b.velocity,true); Space.doppler written out.
		var pitch: float
		if still: pitch=1.0
		elif doppler:
			var away: Vector3=(b.target-ear).normalized()
			pitch=clampf((343.0+_receiver_velocity.dot(away))/maxf(200,343.0+b.velocity.dot(away)),.65,1.5)
		else: pitch=source_pitch(b.target,b.velocity,true)
		b.pitch=lerpf(b.pitch,pitch,glide)
		# _stereo(b.position,ear,front,right,600) written out.
		var d := position-ear
		var azimuth := rad_to_deg(atan2(d.dot(right),d.dot(front)))
		if azimuth>90: azimuth=180-azimuth
		if azimuth< -90: azimuth=-180-azimuth
		var angle := (azimuth+90)/180*PI/2
		var gains := Vector2(cos(angle),sin(angle))*(Data.REF_DISTANCE/(Data.REF_DISTANCE+Data.ROLLOFF*(maxf(Data.REF_DISTANCE,minf(600,d.length()))-Data.REF_DISTANCE)))*_roll_gain*Data.MASTER*track_level*level*shell*fade
		for side in 2:
			_roll_pb.set_stream_volume(b.ids[side],linear_to_db(maxf(gains[side],.000001)))
		# The pitch is sent only when it changes (aboard your own train it stays 1): each
		# call searches the playback's 128 voices for the stream.
		if b.pitch!=float(b.get("sent_pitch",NAN)):
			for side in 2: _roll_pb.set_stream_pitch_scale(b.ids[side],b.pitch)
			b.sent_pitch=b.pitch
		if mix_log!=null:_log(["roll",i,gains.x,gains.y,b.pitch])

func _idle_rolling() -> void:
	_rolling_idle=true;_roll_gain=0.0
	_rolling.stop();_roll_pb=null
	for b in _bogies: b.erase("ids")

func _record_history(positions: Array,v: float) -> void:
	var points := PackedVector3Array()
	var tangents := PackedVector3Array()
	var curves := PackedFloat32Array()
	var edges: Dictionary=world.graph.edges
	var edge_id=null
	var e: Dictionary
	for loc in positions:
		if loc.edge!=edge_id: edge_id=loc.edge;e=edges[edge_id]
		var s: float=loc.s
		var i:=_segment_of(e,s)
		points.append(_edge_position(e,i,s))
		# Reverse BOTH tangent and signed curvature: their normal product keeps
		# the same physical inner rail and stays continuous across oriented edges.
		tangents.append(_edge_tangent(e,i,loc.dir))
		curves.append(layout.curvature_at(e,i,s)*loc.dir)
	_history.append(_time,v,points,tangents,curves)
	# Each wheelset's flange and check-rail contact on the diverging road of points, kept
	# with the poses so the squeal hears it when it happened (only when any is).
	var contact: Array=_turnout_contacts(positions) if details and v>.001 else []
	if not contact.is_empty():
		var frame: Dictionary=_history.frames[-1]
		frame.flange=contact[0];frame.check=contact[1]
	# Remember when each bogie was last on a curve sharp enough to squeal at all
	# (Acoustics.squeal_demand is exactly zero below this curvature), or in points.
	for b in _bogies:
		for index: int in b.get("indices",[]):
			if index<curves.size() and absf(curves[index])*float(b.get("wb",2.6))*.5>.0004:
				b.curved_at=_time
				break
			if not contact.is_empty() and (contact[0][index]>0.0 or contact[1][index]>0.0):
				b.curved_at=_time
				break

## The diverging roads of points, by edge: where along it each assembly's toe, heel, nose
## and end are (track_contacts.gd's junctions), made once for the shared layout.
func _diverging_roads() -> Dictionary:
	if layout.has_meta("sound_diverging"): return layout.get_meta("sound_diverging")
	var roads := {}
	for eid: String in layout.junctions:
		for j: Dictionary in layout.junctions[eid]:
			# The road that turns away (track_contacts.gd `diverging`; the reverse road before it had one).
			if not bool(j.get("diverging",not j.primary)) or j.frog<0: continue
			var e: Dictionary=world.graph.edges[eid]
			if not roads.has(eid): roads[eid]=[]
			roads[eid].append({from_a=e.a==j.node,length=float(e.length),toe=float(j.toe),heel=float(j.heel),nose=float(j.nose),end=float(j.end)})
	layout.set_meta("sound_diverging",roads)
	return roads

## [flange, check] per wheelset (PackedFloat32Array each, 0..1, weighted by their mixer
## levels), or [] when no wheelset is on the diverging road of points. Flange: from the
## switch toe the flange runs against the curved switch rail, most through the switch,
## less along the lead to the crossing. Check: the back of the flange rubbing the check
## rail opposite the crossing nose, about 4.5 m.
func _turnout_contacts(positions: Array) -> Array:
	var roads:=_diverging_roads()
	if roads.is_empty(): return []
	var flange:=PackedFloat32Array()
	var check:=PackedFloat32Array()
	var flange_gain:=-1.0
	var check_gain:=0.0
	for i in positions.size():
		var loc: Dictionary=positions[i]
		if not roads.has(loc.edge): continue
		for j: Dictionary in roads[loc.edge]:
			var d: float=loc.s if j.from_a else j.length-float(loc.s)
			if d<j.toe-.5 or d>j.end+2.0: continue
			if flange_gain<0:
				flange_gain=detail_gain("flange");check_gain=detail_gain("points")
				if flange_gain<=0 and check_gain<=0: return []
				flange.resize(positions.size());check.resize(positions.size())
			var switch:=smoothstep(j.toe-.5,j.toe+1.0,d)*(1.0-.6*smoothstep(j.heel,maxf(j.heel+1.0,j.nose-4.0),d))*(1.0-smoothstep(j.end,j.end+2.0,d))
			var rub:=smoothstep(j.nose-3.2,j.nose-2.2,d)*(1.0-smoothstep(j.nose+1.6,j.nose+2.6,d))
			flange[i]=maxf(flange[i],switch*flange_gain);check[i]=maxf(check[i],rub*check_gain)
	return [] if flange_gain<0 else [flange,check]

## A bogie's squeal as heard now: the moment it was made (sound takes time to come),
## its source then and its state (Acoustics.squeal_state). 5 Dec 2026: the same values
## as History.sample + Acoustics.squeal_state worked out for every round, but only what
## each round needs: finding the moment needs only the source, and the source only the
## dominant wheelset's pose, so the others' poses and the level are left out until the
## last round, and no arrays are built (2-3 ms a frame at a station throat).
var _curve_scratch := PackedFloat32Array([0.0,0.0,0.0,0.0])
var _heard_weight := 0.0
var _heard_a: Dictionary
var _heard_b: Dictionary
var _heard_dominant := 0
var _heard_curvature := 0.0
var _heard_flange := 0.0
var _heard_check := 0.0
var _heard_position := Vector3.ZERO
var _heard_tangent := Vector3.ZERO

## The bogie's history at `emission`, as History.sample would interpolate it for the
## bogie's wheelsets and Acoustics.squeal_state would read it: the curvatures (stored as
## sample stores them, in single precision), the dominant wheelset, and that wheelset's
## position and tangent. False before the history starts.
func _heard_at(emission: float,indices: Array) -> bool:
	var times: PackedFloat64Array=_history.times
	var count:=times.size()
	if count==0 or emission<times[0]: return false
	var low:=0
	var high:=0
	if count>1:
		low=mini(times.bsearch(emission,false)-1,count-2);high=low+1
	var a: Dictionary=_history.frames[low]
	var b: Dictionary=_history.frames[high]
	_heard_a=a;_heard_b=b
	var weight: float=clampf((emission-times[low])/maxf(.000001,times[high]-times[low]),0,1)
	_heard_weight=weight
	var n:=indices.size()
	if _curve_scratch.size()<n: _curve_scratch.resize(n)
	var ca: PackedFloat32Array=a.curvatures
	var cb: PackedFloat32Array=b.curvatures
	var weighted_curvature := 0.0
	var dominant := 0
	var score := -1.0
	for i in n:
		var index: int=indices[i]
		_curve_scratch[i]=lerpf(ca[index],cb[index],weight)
		var curvature: float=_curve_scratch[i]
		var w: float = .7 if i==0 else .3/(n-1)
		weighted_curvature+=w*curvature
		if absf(curvature)*w>score: score=absf(curvature)*w; dominant=i
	_heard_dominant=dominant;_heard_curvature=weighted_curvature
	# In points: the bogie's strongest wheelset flange and check-rail contact then.
	_heard_flange=0.0;_heard_check=0.0
	if a.has("flange") or b.has("flange"):
		var fa: PackedFloat32Array=a.get("flange",PackedFloat32Array())
		var fb: PackedFloat32Array=b.get("flange",PackedFloat32Array())
		var ka: PackedFloat32Array=a.get("check",PackedFloat32Array())
		var kb: PackedFloat32Array=b.get("check",PackedFloat32Array())
		for i in n:
			var at: int=indices[i]
			_heard_flange=maxf(_heard_flange,lerpf(fa[at] if at<fa.size() else 0.0,fb[at] if at<fb.size() else 0.0,weight))
			_heard_check=maxf(_heard_check,lerpf(ka[at] if at<ka.size() else 0.0,kb[at] if at<kb.size() else 0.0,weight))
	var index: int=indices[dominant]
	var pa: PackedVector3Array=a.positions
	var ta: PackedVector3Array=a.tangents
	_heard_position=pa[index].lerp(b.positions[index],weight)
	_heard_tangent=ta[index].lerp(b.tangents[index],weight).normalized()
	# Acoustics.squeal_state's source.
	var side := signf(_curve_scratch[dominant])
	var normal := Vector3(-_heard_tangent.z,0,_heard_tangent.x)
	_heard_source_at=_heard_position+normal*.838*side+Vector3.UP*.35
	return true

## Acoustics.squeal_state's source for the moment _heard_at found.
var _heard_source_at := Vector3.ZERO

const INAUDIBLE := {skip=true}

func _heard_state(bogie: Dictionary) -> Dictionary:
	var indices: Array=bogie.indices
	var ear: Vector3=_ear.position
	# Start from last frame's sound travel time: the same fixed point, reached in one or
	# two rounds instead of about five (2 December 2026, main-thread time).
	var emission: float=_time-float(bogie.get("_delay",0.0))
	for i in 8:
		if not _heard_at(emission,indices): return {}
		var next_emission: float=_time-_heard_source_at.distance_to(ear)/343.0
		# Within a tenth of a millisecond (3 cm of travel) the ear cannot tell.
		if absf(next_emission-emission)<.0001:
			emission=next_emission
			break
		emission=next_emission
	bogie["_delay"]=_time-emission
	if not _heard_at(emission,indices): return {}
	var speed:=lerpf(_heard_a.speed,_heard_b.speed,_heard_weight)
	var demand:=Acoustics.squeal_demand(speed,_heard_curvature,bogie.wb)
	# Points and stock (7 December 2026): the flange against the switch rail and the check
	# rail's rub add to the curve's demand; then the bogie's stock sets how much it squeals.
	var rub:=0.0
	if details:
		var points:=Acoustics.turnout_demand(speed,_heard_flange,_heard_check)
		if points.x>0.0 or points.y>0.0:
			var curve:=demand
			demand=1.0-(1.0-demand)*(1.0-points.x)*(1.0-points.y)
			rub=clampf(points.y/maxf(.000001,curve+points.x+points.y),0,1)
		demand*=float(bogie.get("flange",1.0))
	var source:=_heard_source_at
	# Its level is demand times an instability of at most 1, so a bogie that could not be
	# heard above the threshold _update_squeal applies (received <= .0015) is not worked
	# out further: mostly bogies whose train has left the points behind (demand 0).
	if demand*(1.0+1e-9)*Model.falloff(source.distance_to(ear),false)<=.0015: return INAUDIBLE
	# Acoustics.squeal_state, its arithmetic as there.
	var phase := posmod(bogie.car*37+bogie.index*17,97)/97.0*TAU
	var instability := .7+.3*smoothstep(-.45,.6,.65*sin(emission*TAU*.73+phase)+.35*sin(emission*TAU*1.19-phase*.7))
	var tangent: Vector3=_heard_tangent
	var side := signf(_curve_scratch[_heard_dominant])
	var weighted_curvature:=_heard_curvature
	var state := {id=bogie.id,axle=_heard_dominant,source=source,
		level=demand*instability,tangent=tangent,side=side,
		curvature=weighted_curvature,edge_db=Acoustics.squeal_curve_color(weighted_curvature,bogie.wb),emission=emission,rub=rub}
	state.distance=state.source.distance_to(ear)
	state.received=state.level*Model.falloff(state.distance,false)
	state.velocity=tangent*speed
	state.axle=indices[state.axle]
	state.variant=posmod(bogie.car*3+bogie.index,4)
	return state

## Fixed per-wheelset squeal character: each wheel rings at its own note
## (+-12 %), wanders slowly in pitch and drops to its own floor between bursts.
static func squeal_character(id: String) -> Dictionary:
	var h:=hash(id)
	return {note=1.0+(float(posmod(h,25))-12.0)*.01,rate=.18+float(posmod(h>>5,9))*.06,
		phase=float(posmod(h>>9,628))*.01,depth=.008+float(posmod(h>>13,5))*.004,floor=.05+float(posmod(h>>17,4))*.05}

func _update_squeal(v: float,delta: float) -> void:
	var candidates := []
	var power := 0.0
	var timed: bool=game!=null and game.get("profiling")==true
	var began:=Time.get_ticks_usec()
	if v>.001 and squeal_amount>0 and not reference_mode:
		for b in _bogies:
			# Even at the maximum recent speed, a five-second history cannot
			# bring these distant sources into the 1.6 km audible region.
			if b.target.distance_squared_to(_ear.position)>pow(1600+500,2): continue
			# On track that has been straight for the whole five-second history the
			# squeal level is exactly zero at every moment the ear could be hearing.
			if _time-float(b.get("curved_at",-1000000.0))>5.2: continue
			var state := _heard_state(b)
			if state.is_empty() or state.has("skip") or state.received<=.0015 or state.distance>1600: continue
			power+=state.received*state.received; candidates.append(state)
	if timed:_part("sq_heard",began)
	candidates.sort_custom(func(a,b): return a.received>b.received)
	if candidates.size()>MAX_SQUEAL_VOICES: candidates.resize(MAX_SQUEAL_VOICES)
	active_squeal=candidates
	var norm := 1/maxf(1,sqrt(power))
	var enclosed:=_enclosed_cab()
	var level: float=received().x
	var heard_cutoff: float=received().y
	var fade:=track_fade()
	var axes:=_ear_axes()
	for voice in _squeals: voice.wanted=false
	for state in candidates:
		var voice := {}
		for existing in _squeals:
			if existing.id==state.id and existing.release<0: voice=existing; break
		if voice.is_empty():
			# Tails occupy slots until their 300 ms release finishes; avoid an
			# unbounded bank of releasing voices during rapid curve re-entry.
			if _squeals.size()>=MAX_SQUEAL_VOICES: continue
			var channel: Dictionary=_squeal_channel()
			var filter: AudioEffectLowPassFilter=channel.filter
			var texture: AudioEffectHighShelfFilter=channel.texture
			texture.gain=pow(10,state.edge_db/40)
			var bus: String=channel.bus
			var player := _poly_player(2)
			player.bus=bus
			var playback := player.get_stream_playback() as AudioStreamPlaybackPolyphonic
			var ids := []
			for side in 2: ids.append(playback.play_stream(_squeal_waves[state.variant][side],fposmod(state.emission+state.variant*.731,EnhancedData.SQUEAL_SECONDS),-100,1))
			if mix_log!=null:_log(["squeal_start",str(state.id),state.variant,fposmod(state.emission+state.variant*.731,EnhancedData.SQUEAL_SECONDS),texture.gain])
			voice={id=state.id,ids=ids,bus=bus,player=player,playback=playback,filter=filter,texture=texture,edge_db=state.edge_db,gain=0.0,pitch=1.0,position=state.source,release=-1.0,cutoff=12000.0,wanted=true,
				character=squeal_character(str(state.id)),burst=1.0,burst_on=true,burst_until=0.0,wander=0.0}
			_squeals.append(voice)
		voice.wanted=true; voice.state=state
	for i in range(_squeals.size()-1,-1,-1):
		var voice: Dictionary=_squeals[i]
		if not voice.wanted and voice.release<0: voice.release=_time
		if voice.release>=0 and _time-voice.release>=.3:
			_stop_squeal(voice); _squeals.remove_at(i); continue
		var state: Dictionary=voice.get("state",{})
		var goal: float=squeal_amount*state.get("level",0)*norm*(.85 if enclosed else 1.0)*(1.0-WET_SQUEAL*wet_rail) if voice.wanted else 0.0
		# The check rail's rub (7 December 2026): lower, duller and chattering where the
		# back of the flange scrapes along it rather than singing against a curved rail.
		var rub: float=lerpf(float(voice.get("rub",0.0)),float(state.get("rub",0.0)),1-exp(-delta/.05))
		voice.rub=rub
		# Stick-slip: real squeal comes and goes in bursts; stronger demand keeps it singing longer.
		var character: Dictionary=voice.get("character",{})
		if not character.is_empty() and voice.wanted:
			if _time>=voice.burst_until:
				var demand: float=clampf(state.get("level",0)*6.0,0,1)
				voice.burst_on=not voice.burst_on if randf()<.85 else voice.burst_on
				voice.burst_until=_time+(lerpf(.25,1.6,demand)*randf_range(.6,1.4) if voice.burst_on else lerpf(.7,.12,demand)*randf_range(.5,1.5))*(1.0-.75*rub)
			voice.burst=lerpf(voice.burst,1.0 if voice.burst_on else character.floor,1-exp(-delta/(.035 if voice.burst_on else .09)))
			goal*=voice.burst
			voice.wander=sin(_time*character.rate*TAU+character.phase)*character.depth
		voice.gain=lerpf(voice.gain,goal,1-exp(-delta/(.075 if voice.wanted else .055)))
		if not state.is_empty():
			voice.position=voice.position.lerp(state.source,1-exp(-delta/.012))
			var note: float=1.0 if character.is_empty() else character.note*(1.0+voice.wander)
			note*=1.0-.22*rub
			voice.pitch=lerpf(voice.pitch,source_pitch(state.source,state.velocity)*note,1-exp(-delta/.06))
			var cutoff: float=(3200 if enclosed else 12000)/(1+maxf(0,state.distance-4)/30)
			cutoff*=1.0-.45*rub
			cutoff=minf(cutoff,heard_cutoff)
			voice.cutoff=lerpf(voice.cutoff,cutoff,1-exp(-delta/.06))
			voice.filter.cutoff_hz=voice.cutoff
			voice.edge_db=lerpf(voice.edge_db,state.edge_db,1-exp(-delta/.08))
			voice.texture.gain=pow(10,voice.edge_db/40)
		var gains: Vector2 = _stereo(voice.position,_ear.position,axes[0],axes[1])*voice.gain*Data.MASTER*track_level*level*fade
		for side in 2:
			voice.playback.set_stream_volume(voice.ids[side],linear_to_db(maxf(.000001,gains[side])))
			voice.playback.set_stream_pitch_scale(voice.ids[side],voice.pitch)
		if mix_log!=null:_log(["squeal",str(voice.id),gains.x,gains.y,voice.pitch,voice.filter.cutoff_hz,voice.texture.gain])

## A squeal voice's bus: one kept from an earlier voice, or a new one. The buses
## stay with the train until it is released, at most MAX_SQUEAL_VOICES of them.
func _squeal_channel() -> Dictionary:
	if not _squeal_pool.is_empty():
		var kept: Dictionary=_squeal_pool.pop_back()
		kept.filter.cutoff_hz=2000.0
		return kept
	var filter := AudioEffectLowPassFilter.new()
	filter.resonance=pow(10,.5/20); filter.db=AudioEffectFilter.FILTER_6DB
	_voice_serial+=1
	var texture := AudioEffectHighShelfFilter.new()
	texture.cutoff_hz=4800; texture.resonance=.5; texture.db=AudioEffectFilter.FILTER_6DB
	var bus := _make_filter_bus("squeal%d"%_voice_serial,texture)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus),filter)
	return {bus=bus,filter=filter,texture=texture}

func _stop_squeal(voice: Dictionary) -> void:
	if mix_log!=null:_log(["squeal_stop",str(voice.id)])
	voice.player.stop()
	voice.player.free()
	_squeal_pool.append({bus=voice.bus,filter=voice.filter,texture=voice.texture})

func _exit_tree() -> void:
	for player in get_children():
		if player is AudioStreamPlayer: player.stop()
	super._exit_tree()
	for name in _buses:
		var index := AudioServer.get_bus_index(name)
		if index>=0: AudioServer.remove_bus(index)
	_buses.clear()

func refresh_mix() -> void:
	for name in _buses:
		var destination:="RailImpacts"
		if name.ends_with("-rolling"):destination="RailRolling"
		elif "-squeal" in name:destination="RailSqueal"
		var index:=AudioServer.get_bus_index(name)
		if index>=0:AudioServer.set_bus_send(index,BUS if not enhanced() else destination)
	reset_positions()
