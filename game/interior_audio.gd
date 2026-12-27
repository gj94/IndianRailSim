extends Node
## Inside your train: the brake-release hiss heard through the floor, and the slipstream
## draught in an inter-car gangway. Nothing else: the coach ventilation hum, footsteps,
## door and "clearance" cues were removed on 2 December 2026 at the user's word (the mix
## is traction, rolling, clacks, curve screech, wind, brake hiss and horn). play() still
## takes any cue name so callers need not know; only "brake-air" sounds.
const Layers := preload("res://game/audio_layers.gd")
const Space := preload("res://game/listening_space.gd")
const Brake := preload("res://game/cab_brake.gd")
const CUES := ["brake-air"]
var game
var cue: AudioStreamPlayer
var playback: AudioStreamPlaybackPolyphonic
var bus := {}
var _brake := 0.0
var _cooldown := 0.0
# Gangway: a slipstream draught. (The synthesized footplate clatter, the coach-rattle
# sounds, was removed on 2 December 2026 at the user's word: it rang like a plucked string.)
var draught: AudioStreamPlayer
var draught_bus := {}
func _ready() -> void:
	bus=Layers.filtered_bus(self,"brake-air","TrainBrakeAir")
	var room:=AudioEffectReverb.new();room.room_size=.28;room.wet=.06;room.damping=.8
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus.name),room)
	cue=AudioStreamPlayer.new();var poly:=AudioStreamPolyphonic.new();poly.polyphony=2;cue.stream=poly;cue.bus=bus.name
	add_child(cue)
	draught_bus=Layers.filtered_bus(self,"draught","TrainWind")
	draught=AudioStreamPlayer.new();draught.stream=Layers.wave("rush",true);draught.bus=draught_bus.name;draught.volume_db=-80
	add_child(draught)
# Both players play only while they sound: a playing player, silent or not, keeps its
# bus and the reverb on it running in the mixer (docs/performance.md, 2 December 2026).
var _cue_until := -INF
func play(name: String, gain: float=.5, pitch: float=1) -> void:
	if name not in CUES:return
	if game.paused or game.audio_options.reference or game.audio.reference_mode:return
	if not cue.playing or playback==null:cue.play();playback=cue.get_stream_playback()
	_cue_until=Time.get_ticks_msec()+4000
	playback.play_stream(Layers.wave(name),0,linear_to_db(gain),pitch)
func _process(delta: float) -> void:
	# Marked and timed for the stall recorder (game/hang_watchdog.gd).
	const Watch:=preload("res://game/hang_watchdog.gd")
	var where: String="sound: interior"
	Watch.mark(where);var began:=Time.get_ticks_usec()
	_update(delta)
	Watch.slow(where,(Time.get_ticks_usec()-began)*.001);Watch.mark("idle")

func _update(delta: float) -> void:
	if game==null or game.audio==null:return
	var quiet: bool=game.paused or game.audio_options.reference or game.audio.reference_mode or game.audio._paused
	draught.stream_paused=quiet
	cue.stream_paused=quiet
	if quiet:return
	var space: Dictionary=game.audio_space
	var inside: bool=space.get("inside",false)
	bus.filter.cutoff_hz=6500 if inside else 18000
	# The air let out as the brake comes off: the brake itself on a train driven by hand.
	var brake: float=Brake.effort(game.train) if Brake.real(game.train) else maxf(0,-game.train.controller)
	if inside and _cooldown<=0 and _brake-brake>.2:
		play("brake-air",.18);_cooldown=1.5;_brake=brake
	_brake=maxf(_brake,brake) if inside else brake
	_cooldown=maxf(0,_cooldown-delta)
	if cue.playing and Time.get_ticks_msec()>_cue_until:cue.stop();playback=null
	_gangway(space,delta)

## Standing in an inter-car gangway: ICF bellows gaps let the slipstream in.
func _gangway(space: Dictionary, delta: float) -> void:
	var g: float=space.get("gangway",0.0) if space.get("inside",false) else 0.0
	var family:=Space.gangway_family(str(space.get("model","")))
	var speed: float=absf(game.train.speed)
	var leak: float=Space.GANGWAY.get(family,[0,0,0.0])[2]
	var air: float=g*leak*smoothstep(4.0,32.0,speed)*.55
	draught.volume_db=lerpf(draught.volume_db,linear_to_db(maxf(.0001,air)),1-exp(-delta*6))
	var wanted: bool=air>.0002 or draught.volume_db>-70.0
	if wanted!=draught.playing:
		if wanted:draught.play()
		else:draught.stop();draught.volume_db=-80
	draught_bus.filter.cutoff_hz=lerpf(1800,7000,smoothstep(8,35,speed))
	draught.pitch_scale=lerpf(.85,1.15,smoothstep(5,35,speed))
func _exit_tree() -> void:
	if cue!=null:cue.stop()
	if draught!=null:draught.stop()
	Layers.remove_bus(bus)
	Layers.remove_bus(draught_bus)
