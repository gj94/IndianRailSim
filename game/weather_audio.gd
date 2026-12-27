extends Node
## What a monsoon night sounds like (night of 7-8 December 2026, docs/weather-sounds.md):
## rain by its rate and by where you are, thunder after each lightning flash at the speed of
## sound, the wind's gusts, the cab's wipers, and trains in the wet. Presentation only: it
## reads game/weather_state.gd, the listening space (game/listening_space.gd) and where the
## trains are, and never changes the railway. One node for the journey (main.gd).
##
## Sounds: assets/sounds/weather/, synthesised by tools/audio-source/weather_bank.mjs. Each
## of the six channels has its own bus, level and mute in the mixer (audio_preferences.gd
## WEATHER). With no rain, no wind and no lightning every player is stopped: clear weather
## costs the mixer nothing.
const State := preload("res://game/weather_state.gd")
const Space := preload("res://game/listening_space.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const Layers := preload("res://game/audio_layers.gd")
const SoundLoop := preload("res://game/sound_loop.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const ROOT := "res://assets/sounds/weather/"

## Where the listener is: weights 0..1 that ease into each other over about 80 ms.
const PLACES := ["outside", "canopy", "cab", "coach", "head_out"]

## Each layer's level (dB) at a stormy downpour (80 mm/h) in its place, before the mixer.
## The bank's beds are -20 dBFS RMS (the sparse ones are peak-limited lower: provenance.json).
## Set against the game's own mix, where a passing express's loudest second is about -24 dBFS
## (docs/weather-sounds.md, "Levels"): a storm in the open about 10 dB under that, under a
## shed's sheets about 5 dB under, light rain 13 dB under the storm.
const LEVEL := {
	# Out in the open: the hiss of the rain, the drops near you, the puddles.
	hiss = -15.0, drops = -18.0, puddles = -17.0,
	# Under a platform shed: the sheets drumming, single pings in light rain, the water
	# pouring off the edge, and the rain beyond the roof (relative).
	canopy = -8.0, canopy_drops = -15.0, runoff = -17.0, under_roof_rain = -6.0,
	# After the rain: the trees and the shed's edge go on dripping.
	drips = -19.0, eave = -18.0,
	# In the cab: the roof, the windscreen's ticks and spatter, the rain through the shell
	# (relative, on the shell's own transmission).
	cab_roof = -11.0, cab_glass = -13.0, cab_spatter = -4.0, cab_shell = -2.0,
	# In a coach: the roof's patter, a window's glass.
	coach_roof = -8.0, coach_glass = -12.0,
	# Head out: drops pelting you at speed.
	pelt = -9.0,
	# Wind: the roar and the thrash of leaves at a fresh breeze (12 m/s) gusting fully.
	roar = -15.0, rustle = -23.0,
	# Wipers.
	motor = -24.0, swish = -22.0, flip = -22.0, squeak = -19.0, park = -17.0,
	# Wet wheels and spray at 90 km/h, 3 m from the train.
	wheel_hiss = -19.0, spray = -17.0,
	# Thunder: a strike 600 m away (its crack peaking near full scale: the output's limiter
	# takes the very nearest), one 5 km away.
	thunder_near = 0.0, thunder_far = -10.8,
	# The night's frogs and crickets, in the open at night on wet ground.
	chorus = -25.0,
}

## The bank's thunder: first-arrival distance (m) of each file (provenance.json near_m).
const THUNDER_NEAR := {"thunder-near-0": 381, "thunder-near-1": 541, "thunder-near-2": 678, "thunder-near-3": 820, "thunder-near-4": 1043}
const THUNDER_FAR := {"thunder-far-0": 3490, "thunder-far-1": 7176, "thunder-far-2": 6499, "thunder-far-3": 9751, "thunder-far-4": 10995}
## Sparse beds (drops you can count, drips, the frogs) loop every 5-11 s: each wanders in
## pitch by a few per cent over tens of seconds, so a drop that stands out comes back at
## another pitch and another moment, not as a rhythm. [period s, depth]
const WANDER := {drops = [23.0, .03], drops2 = [29.0, .03], puddles = [19.0, .03], pelt = [13.0, .03],
	cab_glass = [17.0, .03], cab_glass2 = [21.0, .03], coach_glass = [27.0, .03], canopy_drops = [25.0, .03],
	drips = [31.0, .04], eave = [19.0, .04], chorus = [37.0, .02]}
## Strikes nearer than this use the near bank (a crack); farther, the far bank (a roll).
const NEAR_LIMIT := 2200.0
const SOUND_SPEED := 343.0
const THUNDER_VOICES := 3
## Trains whose wheels are heard hissing and spraying at once (the nearest).
const WET_VOICES := 3
const WET_RANGE := 80.0

var game
## Debugging and checks: the place weights, each layer's linear gain now, the thunder played.
var place := {outside = 1.0, canopy = 0.0, cab = 0.0, coach = 0.0, head_out = 0.0}
var gains := {}
var thunder_log: Array = []
var events := {flip = 0, squeak = 0, park = 0, thunder = 0, splash = 0}
## The glass's water film as the wipers hear it, 0 dry .. 1 streaming (checks read it).
var film := 0.0
## Tests: when true the node runs without a game's cameras (place and speed set by hand).
var manual := false
var manual_place := "outside"
var manual_speed := 0.0
var manual_exposure := 0.0
var manual_canopy := 0.0
var manual_night := 1.0

var _layers := {}            # name -> {player, gain, idle, bus}
var _buses := {}             # key -> {name, filter}
var _thunder: Array = []     # [{player, bus, filter, until, distance}]
var _pending: Array = []     # thunder waiting for its sound to arrive: {at (clock s), distance, direction, brightness}
var _last_flash := -1
var _last_file := {near = "", far = "", any = ""}
var _clock := 0.0
var _paused := false
var _wet_voices: Array = []  # [{hiss, spray, train}]
var _wet_scan := 0.0
var _wet_targets: Array = [] # [{id, position, speed, own}]
var _splash := 0.0
var _wiper := {phase = 0.0, speed = 0.0, moving = false, rest = 0.0, last_flip = 0, last_squeak = 0, last_park = 0}
var _canopy_cache := {}
var _canopy := {under = 0.0, near = 0.0, drip = Vector3.ZERO, has = false}
var _random := RandomNumberGenerator.new()
## Water still to come off the shed's sheets and out of the trees, 0..1: it builds up over
## seconds of rain and drains for a minute or two after it, so the station drips on.
var roof_water := 0.0
var tree_water := 0.0
var _stores_ready := false
## Everything stopped in clear, dry weather: the frame does nothing more.
var _silent := false
var _shell := Vector2(1.0, 20000.0)
var _shell_track := Vector2(1.0, 20000.0)
var _shed_check := 0.0
var _wander_t := 0.0
var _wander_check := 0.0
var last_process_ms := 0.0

static var _waves := {}
static func wave(name: String, loop: bool) -> AudioStreamWAV:
	var key := name + ("~" if loop else "")
	if not _waves.has(key):
		var sound: AudioStreamWAV = load(ROOT + name + ".wav")
		if loop: sound = SoundLoop.over(sound.duplicate())
		_waves[key] = sound
	return _waves[key]

## The rain rate (mm/h) for WeatherState.rain: light 2.5, medium 7.9, heavy 25, stormy 80;
## drizzle easing in below light.
static func rate_mm_h(rain: float) -> float:
	if rain <= 0.0: return 0.0
	if rain < .25: return 10.0 * rain
	return 2.5 * pow(32.0, (minf(rain, 1.2) - .25) / .75)

## The loudness of rain as an amplitude, 1 at 80 mm/h: its sound power grows about as the
## rate to the 1.2 (more and bigger drops), 12 dB a decade; light rain is 18 dB under stormy.
static func rain_amp(rate: float) -> float:
	return pow(maxf(rate, 0.0) / 80.0, .6)

## Drops you can count: they reach their full number by moderate rain, then the hiss of the
## rest covers them.
static func drops_amp(rate: float) -> float:
	return sqrt(clampf(rate / 6.0, 0.0, 1.0))

## The water on the windscreen and the drops striking it: at a stand what falls on the raked
## glass (rain at about 7 m/s, the screen some 20 degrees off upright: as 3 m/s head-on) and
## what the wind blows on; at speed the screen sweeps the rain out of the air. 1 = the rate
## itself at 90 km/h.
static func screen_flux(rate: float, speed: float, wind: float) -> float:
	return rate * (3.0 + absf(speed) + .4 * wind) / 28.0

## How the thunder of a strike `distance` m away is heard: {near, gain_db, cutoff}.
static func thunder_voice(distance: float, brightness: float=1.0) -> Dictionary:
	var near := distance < NEAR_LIMIT
	var gain: float
	# The bank's files already fall off with their own distance (a farther strike's file has
	# less crack for the same peak); on top, 12 dB a decade near and 8 far, fitted so that the
	# A-weighted level falls steadily with distance through the meeting of the two banks at
	# NEAR_LIMIT: about -38 dBFS(A) at 400 m, -46 at 1.8 km, -50 at 3.5 km, -58 at 10 km over
	# 18 s (measured: docs/weather-sounds.md).
	if near: gain = LEVEL.thunder_near - 12.0 * log(maxf(distance, 250.0) / 600.0) / log(10.0)
	else: gain = LEVEL.thunder_far - 8.0 * log(distance / 5000.0) / log(10.0)
	gain += 6.0 * log(clampf(brightness, .2, 1.5)) / log(10.0)
	# The air's absorption past the bank's own distance: the near bank's crack dulls fast.
	var cutoff := 20000.0 if not near else clampf(20000.0 * pow(900.0 / maxf(distance, 900.0), 1.6), 2500.0, 20000.0)
	# Beyond about 15 km thunder fades out and is not heard past THUNDER_HEARD (the air bends
	# it up and away): a storm on the horizon is silent flicker. Only the map's storms are that
	# far; a fixed level's strikes are all within 10 km. Far thunder is a low roll: the top goes.
	if distance > 12000.0:
		gain -= 18.0 * smoothstep(12000.0, THUNDER_HEARD, distance)
		cutoff = minf(cutoff, lerpf(20000.0, 1400.0, smoothstep(10000.0, THUNDER_HEARD, distance)))
	return {near = near, gain_db = minf(gain, 0.0), cutoff = cutoff}

## The farthest thunder is heard, metres.
const THUNDER_HEARD := 22000.0

func _ready() -> void:
	_random.seed = 7820
	for key in Prefs.WEATHER: _buses[key] = _bus(key, key in ["rain", "thunder", "gusts", "spray", "night"])
	var rain: String = _buses.rain.name
	var roof: String = _buses.rain_roof.name
	var gusts: String = _buses.gusts.name
	var wipers: String = _buses.wipers.name
	for spec in [["hiss", "rain-hiss", rain], ["drops", "rain-drops", rain], ["drops2", "rain-drops", rain], ["puddles", "rain-puddles", rain],
			["pelt", "rain-drops", rain], ["drips", "rain-drips", rain], ["canopy", "canopy-drum", roof], ["canopy_drops", "canopy-drops", roof],
			["cab_roof", "cab-roof", roof], ["cab_glass", "cab-glass", roof], ["cab_glass2", "cab-glass", roof], ["cab_spatter", "cab-glass-dense", roof],
			["coach_roof", "coach-roof", roof], ["coach_glass", "cab-glass", roof],
			["roar", "wind-roar", gusts], ["roar2", "wind-roar", gusts], ["rustle", "wind-rustle", gusts], ["rustle2", "wind-rustle", gusts], ["chorus", "night-chorus", _buses.night.name],
			["motor", "wiper-motor", wipers], ["swish", "wiper-swish", wipers]]:
		var player := AudioStreamPlayer.new()
		player.stream = wave(spec[1], true); player.bus = spec[2]; player.volume_db = -80.0
		add_child(player)
		_layers[spec[0]] = {player = player, gain = 0.0, idle = 0.0}
	# A second copy of a sparse bed at another pitch: twice the drops, never in step.
	_layers.drops2.player.pitch_scale = .943
	_layers.cab_glass2.player.pitch_scale = 1.061
	_layers.pelt.player.pitch_scale = 1.17
	_layers.coach_glass.player.pitch_scale = .88
	# The wind's beds swell by 8 and 9 dB within their 5.5 s. Whole recordings loop since 22 December
	# 2026, so one alone breathes in and out every 5.5 s; two that never come round together do not.
	_layers.roar.player.pitch_scale = 1.05; _layers.roar2.player.pitch_scale = .86
	_layers.rustle.player.pitch_scale = 1.04; _layers.rustle2.player.pitch_scale = .89
	# Water pouring off the shed's edge: placed on the drip line nearest you.
	var runoff := _player3d(roof, 3.0, 60.0)
	runoff.stream = wave("canopy-runoff", true)
	_layers.runoff = {player = runoff, gain = 0.0, idle = 0.0}
	var eave := _player3d(roof, 3.0, 40.0)
	eave.stream = wave("eave-drips", true)
	_layers.eave = {player = eave, gain = 0.0, idle = 0.0}
	# One-shots of the wipers.
	var shots := AudioStreamPlayer.new(); shots.bus = wipers; shots.max_polyphony = 4
	shots.stream = AudioStreamPolyphonic.new(); add_child(shots)
	_layers.wiper_shots = {player = shots, gain = 1.0, idle = 0.0}
	# Thunder: three voices, each its own low-pass for its distance, placed in its direction.
	for i in THUNDER_VOICES:
		var name := "%s-%d" % [_buses.thunder.name, i]
		var index := Prefs.bus(name, _buses.thunder.name)
		var filter: AudioEffectLowPassFilter = _effect(index)
		var voice := _player3d(name, 1.0, 4000.0)
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		voice.panning_strength = .7
		_thunder.append({player = voice, bus = name, filter = filter, until = -1.0, distance = 0.0, direction = Vector2.ZERO})
	# Hand-driven (tests, tools): the runoff and the thunder a little way off the listener.
	if manual:
		runoff.position = Vector3(0, -.5, 3)
		eave.position = Vector3(1, -.5, 3)
		for voice in _thunder: voice.player.position = Vector3(40, 14, 0)
	# The one-shots are read now, with the journey's loading, not at the first strike or wipe.
	for name in THUNDER_NEAR.keys() + THUNDER_FAR.keys(): wave(name, false)
	for name in ["wiper-flip-0", "wiper-flip-1", "wiper-flip-2", "wiper-squeak-0", "wiper-squeak-1", "wiper-squeak-2", "wiper-squeak-3", "wiper-park-0", "wiper-park-1"]: wave(name, false)
	# Wet wheels and spray of the nearest trains.
	for i in WET_VOICES:
		var hiss := _player3d(_buses.spray.name, 4.0, WET_RANGE + 20.0); hiss.stream = wave("wheel-hiss", true)
		var spray := _player3d(_buses.spray.name, 5.0, WET_RANGE + 20.0); spray.stream = wave("spray-wash", true)
		_wet_voices.append({hiss = {player = hiss, gain = 0.0, idle = 0.0}, spray = {player = spray, gain = 0.0, idle = 0.0}, id = ""})

func _player3d(bus: String, unit: float, reach: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = bus; player.unit_size = unit; player.max_distance = reach; player.max_db = 6.0
	player.area_mask = 0; player.volume_db = -80.0
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	# The bus's filter is the listening space's; no extra distance dulling.
	player.attenuation_filter_cutoff_hz = 20500.0
	add_child(player)
	return player

## The bus of a mixer channel and its low-pass (the listening space), made once.
func _bus(key: String, filtered: bool) -> Dictionary:
	var name: String = Prefs.WEATHER[key]
	var index := Prefs.bus(name, "TrainOutput")
	return {name = name, filter = _effect(index) if filtered else null}

static func _effect(index: int) -> AudioEffectLowPassFilter:
	for i in AudioServer.get_bus_effect_count(index):
		var effect := AudioServer.get_bus_effect(index, i)
		if effect is AudioEffectLowPassFilter: return effect
	var filter := AudioEffectLowPassFilter.new(); filter.cutoff_hz = 20000.0; filter.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(index, filter)
	return filter

func _exit_tree() -> void:
	for layer in _layers.values(): layer.player.stop()
	for voice in _thunder: voice.player.stop()
	for v in _wet_voices: v.hiss.player.stop(); v.spray.player.stop()

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_update(delta)
	last_process_ms = (Time.get_ticks_usec() - began) * .001

func _update(delta: float) -> void:
	if (game == null and not manual) or _layers.is_empty(): return
	var quiet := _quiet()
	if quiet != _paused:
		_paused = quiet
		for layer in _layers.values(): layer.player.stream_paused = quiet
		for voice in _thunder: voice.player.stream_paused = quiet
		for v in _wet_voices: v.hiss.player.stream_paused = quiet; v.spray.player.stream_paused = quiet
	if quiet: return
	_clock += delta
	var rate := rate_mm_h(State.rain)
	var wind: float = State.wind.length()
	var gust: float = clampf(State.gust, 0.0, 1.0)
	# Clear and dry, nothing playing: nothing to do (clear weather costs nothing).
	var weather: bool = rate > 0.0 or roof_water > 0.0 or tree_water > 0.0 or wind > 2.5 or State.wetness > 0.0 \
		or State.wiper_mode != "off" or State.wiper_phase > 0.0 or not _pending.is_empty() or not State.lightning.is_empty()
	if not weather and _silent:
		_wiper.phase = State.wiper_phase
		return
	_silent = not weather
	if not weather:
		for key in _layers:
			var layer: Dictionary = _layers[key]
			if layer.player.playing or (key != "wiper_shots" and float(layer.gain) > 0.0): _silent = false
		for voice in _thunder:
			if voice.player.playing: _silent = false
		for v in _wet_voices:
			if float(v.hiss.gain) > 0.0 or float(v.spray.gain) > 0.0 or v.hiss.player.playing or v.spray.player.playing: _silent = false
	_find_place(delta)
	var space: Dictionary = _space()
	# The shell's transmission of airborne sound and of the track's, worked out once a frame.
	if place.cab + place.coach > .01:
		_shell = Space.response(space, true, "wind"); _shell_track = Space.response(space, true, "track")
	else:
		_shell = Vector2(1.0, 20000.0); _shell_track = _shell
	_rain(rate, gust, space, delta)
	_gusts(wind, gust, space, delta)
	_wipers(rate, delta)
	_chorus(rate, space, delta)
	_thunders(space, delta)
	_wet(rate, space, delta)
	_wander(delta)
	# The train sound's own small change in the wet (platform_audio.gd wet_rail): duller,
	# and the curves squeal less.
	preload("res://game/platform_audio.gd").wet_rail = clampf(State.wetness, 0.0, 1.0)

func _quiet() -> bool:
	if manual: return false
	if game.get("paused") == true or game.get("_geographic_loading") == true: return true
	var options = game.get("audio_options")
	return options != null and options.reference

func _space() -> Dictionary:
	if manual: return {inside = manual_place in ["cab", "coach"], exposure = manual_exposure, model = "wap7" if manual_place == "cab" else "icf_sl"}
	return game.audio_space if game.audio_space is Dictionary else {}

## Where the listener is, eased (place), and under a shed or not (_canopy).
func _find_place(delta: float) -> void:
	var now := "outside"
	var canopy := 0.0
	if manual:
		now = manual_place; canopy = manual_canopy
		if now == "canopy": now = "outside"; canopy = maxf(canopy, 1.0)
		_canopy = {under = canopy, near = canopy, drip = Vector3.ZERO, has = canopy > 0.0}
	elif game.cam != null:
		var mode: int = game.cam.mode
		var space: Dictionary = _space()
		if mode == 3: now = "head_out"
		elif bool(space.get("inside", false)):
			now = "cab" if mode == 1 or str(space.get("model", "")) in Stock.LOCOMOTIVES else "coach"
		_shed_check -= delta
		if _shed_check <= 0.0:
			_shed_check = .1
			_canopy = _shed()
		if now == "outside": canopy = float(_canopy.under)
	var rate := 1.0 - exp(-delta / .08)
	for key in PLACES:
		var goal := 0.0
		if key == "canopy": goal = canopy if now == "outside" else 0.0
		elif key == "outside": goal = (1.0 - canopy) if now == "outside" else 0.0
		elif key == now: goal = 1.0
		place[key] = lerpf(float(place[key]), goal, rate)

## On foot on a platform: how far under its shed (1 under the roof, 0 a few metres out), how
## near the shed is, and the nearest point of its drip line (render coordinates).
func _shed() -> Dictionary:
	var none := {under = 0.0, near = 0.0, drip = Vector3.ZERO, has = false}
	var walker = game.get("walker")
	if walker == null or not walker.active or walker.platform == null or not walker.platform.outside: return none
	var surface = walker.platform.surface
	if surface == null or str(surface.edge).is_empty(): return none
	var roof: Dictionary = _roof(surface)
	if roof.is_empty() or float(roof.half) <= 0.0: return none
	var at: Vector2 = walker.platform.position
	var along := absf(at.x - float(roof.middle)) - float(roof.half)
	var across := absf(at.y - float(roof.centre)) - float(roof.width)
	var out := Vector2(maxf(along, 0.0), maxf(across, 0.0)).length()
	var under := (1.0 - smoothstep(-1.0, 1.5, along)) * (1.0 - smoothstep(-.5, 1.0, across))
	# The drip line: the roof's long edge nearest you, along the roof's length.
	var edge_y: float = float(roof.centre) + signf(at.y - float(roof.centre)) * float(roof.width)
	if is_equal_approx(at.y, float(roof.centre)): edge_y = float(roof.centre) - float(roof.width)
	var s := clampf(at.x, float(roof.middle) - float(roof.half), float(roof.middle) + float(roof.half))
	var origin: Vector3 = game.wv.coordinate_origin if game.get("geographic_drive") == true else Vector3.ZERO
	var drip: Vector3 = surface.point(Vector2(s, edge_y), origin) - Vector3.UP * .9
	return {under = under, near = 1.0 / (1.0 + out / 4.0), drip = drip, has = true}

## A platform face's shed (station_platform_civil.gd): its middle and half length along the
## road, and its centre and half width out from the track. Worked out once a face.
func _roof(surface) -> Dictionary:
	var key := "%s:%s" % [surface.edge, surface.side]
	if _canopy_cache.has(key): return _canopy_cache[key]
	var roof := {}
	var world = game.get("world")
	if world != null:
		var station: Dictionary = preload("res://sim/priority_dispatch.gd").station(world, surface.edge)
		var Bands := preload("res://game/station_platform_bands.gd")
		var Civil := preload("res://game/station_platform_civil.gd")
		if not station.is_empty():
			var face: Dictionary = Bands.face(station, surface.edge, surface.side)
			if not face.is_empty() and Bands.usable(face):
				var span: Vector2 = Civil.shed_span(world.graph, station, face)
				var width: float = float(face.get("platform_width", surface.width))
				var island: bool = face.get("island", false)
				var half: float = (width * 2.0 + 1.0 if island else minf(5.0, width + 1.0)) * .5
				roof = {middle = span.x, half = span.y, centre = Civil.EDGE + (width if island else width * .5), width = half}
	_canopy_cache[key] = roof
	return roof

## Sets a layer's level (linear), easing over `tau` s; stops it after half a second of silence
## and starts it again (at a random point of its loop) when it is wanted.
func _drive(layer: Dictionary, target: float, delta: float, tau: float=.08) -> void:
	var g0: float = layer.gain
	var player = layer.player
	if g0 <= 0.0 and target <= 0.0:
		# Silent: stop half a second after it fell silent, then nothing at all.
		if player.playing:
			layer.idle = float(layer.idle) + delta
			if float(layer.idle) > .5: player.stop()
		return
	var g: float = lerpf(g0, target, 1.0 - exp(-delta / tau))
	if target <= 0.0 and g < .0002: g = 0.0
	layer.gain = g
	if g <= .0002:
		layer.idle = float(layer.idle) + delta
		if player.playing and float(layer.idle) > .5: player.stop()
		if float(layer.get("sent", 0.0)) > -80.0: player.volume_db = -80.0; layer.sent = -80.0
		return
	layer.idle = 0.0
	# Only a change the ear could hear is sent to the mixer.
	var level := linear_to_db(g)
	if absf(level - float(layer.get("sent", -999.0))) > .05: player.volume_db = level; layer.sent = level
	if not player.playing:
		var stream: AudioStream = player.stream
		player.play(_random.randf() * stream.get_length() if stream != null else 0.0)

## The mixer's level for each rain layer (audio_preferences.gd RAIN_LAYERS), over the group's bus.
const MIX := {"hiss":"rain_hiss","drops":"rain_drops","drops2":"rain_drops","pelt":"rain_drops","puddles":"rain_puddles",
	"drips":"rain_drips","canopy":"shed_drum","canopy_drops":"shed_drum","runoff":"shed_runoff","eave":"shed_runoff",
	"cab_roof":"cab_roof","cab_glass":"windscreen","cab_glass2":"windscreen","cab_spatter":"windscreen",
	"coach_roof":"coach_roof","coach_glass":"coach_roof"}

func _mix(name: String) -> float:
	var key = MIX.get(name)
	if key == null or game == null: return 1.0
	var options = game.get("audio_options")
	# The approved reference preset bypasses the gameplay layer controls.
	if options == null or not options.has_method("gain") or options.reference: return 1.0
	return options.gain(key)

func _level(name: String, target: float, delta: float, tau: float=.08) -> void:
	_drive(_layers[name], target * _mix(name), delta, tau)
	gains[name] = float(_layers[name].gain)

static func db(value: float) -> float:
	return db_to_linear(value)

## Rain by where you are.
func _rain(rate: float, gust: float, space: Dictionary, delta: float) -> void:
	var a := rain_amp(rate)
	var d := drops_amp(rate)
	var lash := 1.0 + .5 * gust          # wind-driven rain lashes the surfaces in a gust
	var tunnel := 1.0 - _tunnel(space)
	var puddles := clampf(State.puddles, 0.0, 1.0)
	var speed := _speed()
	var out: float = place.outside
	var canopy: float = place.canopy
	var cab: float = place.cab
	var coach: float = place.coach
	var head: float = place.head_out
	# Heard from inside: the shell's transmission (the cab's or the coach's, its windows).
	var shell := _shell
	var open: float = out + head + canopy * db(LEVEL.under_roof_rain)
	var through: float = (cab * db(LEVEL.cab_shell) + coach) * shell.x
	var air := (open + through) * tunnel
	_level("hiss", a * lash * db(LEVEL.hiss) * air, delta)
	_level("drops", d * db(LEVEL.drops) * air * lash, delta)
	_level("drops2", smoothstep(4.0, 15.0, rate) * d * db(LEVEL.drops) * air * lash, delta)
	_level("puddles", d * puddles * db(LEVEL.puddles) * air, delta)
	if _buses.rain.filter != null:
		var cutoff := lerpf(20000.0, shell.y, clampf((cab + coach) / maxf(.001, cab + coach + out + head + canopy), 0.0, 1.0))
		_buses.rain.filter.cutoff_hz = cutoff
	# Head out at speed: the drops pelt you and the cab side.
	_level("pelt", head * a * clampf(speed / 20.0, 0.0, 1.5) * db(LEVEL.pelt) * tunnel, delta)
	# Under the shed: the sheets drum; in light rain single pings; the runoff at the edge.
	var shed: float = (canopy + out * float(_canopy.get("near", 0.0)) * .35) if bool(_canopy.get("has", false)) or manual else 0.0
	_level("canopy", shed * a * lash * db(LEVEL.canopy), delta)
	_level("canopy_drops", shed * (1.0 - smoothstep(6.0, 20.0, rate)) * d * db(LEVEL.canopy_drops), delta)
	var runoff: float = (canopy + out) * float(_canopy.get("near", 0.0)) if bool(_canopy.get("has", false)) else (canopy if manual else 0.0)
	# The water stores: the sheets run within seconds of a downpour and drain for about a
	# minute after; the trees fill more slowly and drip on for a couple of minutes.
	var flowing := smoothstep(1.0, 20.0, rate)
	var dripping := smoothstep(.5, 8.0, rate)
	if not _stores_ready: roof_water = flowing; tree_water = dripping; _stores_ready = true
	roof_water = _store(roof_water, flowing, delta, 10.0, 45.0)
	tree_water = _store(tree_water, dripping, delta, 30.0, 150.0)
	if not manual and bool(_canopy.get("has", false)):
		_layers.runoff.player.global_position = _canopy.drip
		_layers.eave.player.global_position = _canopy.drip
	var pouring := runoff * roof_water
	var edge_drips := runoff * clampf(roof_water * 4.0, 0.0, 1.0) * (1.0 - flowing)
	# The pouring water the eye sees (game/weather_drips.gd `pour`: the nearest curtain, rope or
	# gutter brimming over, weighted by how much pours): the runoff layer is placed on it and
	# follows its amount and distance, heard from anywhere outside or through a cab's shell.
	var pour: Dictionary = preload("res://game/weather_drips.gd").pour
	if not manual and not pour.is_empty():
		var heard := (out + canopy + head + through) * tunnel
		var from_pour := float(pour.amount) / (1.0 + float(pour.distance) / 6.0) * heard * (1.4 if bool(pour.rope) else 1.0)
		if from_pour > pouring:
			pouring = from_pour
			_layers.runoff.player.global_position = pour.at
			_layers.eave.player.global_position = pour.at
		edge_drips = maxf(edge_drips, heard * clampf(float(pour.amount) * 6.0, 0.0, 1.0) * (1.0 - smoothstep(.1, .4, float(pour.amount))) / (1.0 + float(pour.distance) / 8.0))
	_level("runoff", pouring * db(LEVEL.runoff), delta)
	# Light rain or a shower just past: the edge drips instead of pouring.
	_level("eave", edge_drips * db(LEVEL.eave), delta)
	_level("drips", (out + canopy + head + through) * tunnel * tree_water * (1.0 - d) * db(LEVEL.drips), delta)
	# The cab: the roof drums; the windscreen ticks (and spatters at speed); a passing train's
	# spray hits it.
	var flux := screen_flux(rate, speed, State.wind.length())
	_level("cab_roof", cab * a * lash * db(LEVEL.cab_roof) * tunnel, delta)
	var ticks := sqrt(clampf(flux / 2.0, 0.0, 1.0))
	_level("cab_glass", cab * ticks * db(LEVEL.cab_glass) * tunnel, delta)
	_level("cab_glass2", cab * smoothstep(1.0, 6.0, flux) * ticks * db(LEVEL.cab_glass) * tunnel, delta)
	var spatter := pow(smoothstep(2.0, 30.0, flux), .7)
	_splash = maxf(0.0, _splash - delta / 1.2)
	var cab_head := head * (.5 if _from_cab() else 0.0)  # leaning out beside the windscreen
	_level("cab_spatter", (cab + cab_head) * (spatter + _splash) * db(LEVEL.cab_spatter) * tunnel, delta, .05)
	# A coach: the roof's patter, muffled; a window's glass close by (a sealed coach) or the
	# rain coming in (an open one, through the rain bus above).
	_level("coach_roof", coach * a * db(LEVEL.coach_roof) * tunnel, delta)
	var window := _window(space)
	var sealed := not Space.open_coach(str(space.get("model", "")))
	_level("coach_glass", coach * window * (1.0 if sealed else .5) * sqrt(clampf(flux / 2.0, 0.0, 1.0)) * db(LEVEL.coach_glass) * tunnel, delta)

func _wander(delta: float) -> void:
	_wander_t += delta
	_wander_check -= delta
	if _wander_check > 0.0: return
	_wander_check = .25
	for key in WANDER:
		var layer: Dictionary = _layers[key]
		if not layer.player.playing: continue
		if not layer.has("base"): layer.base = layer.player.pitch_scale
		var w: Array = WANDER[key]
		layer.player.pitch_scale = float(layer.base) * (1.0 + float(w[1]) * sin(TAU * _wander_t / float(w[0]) + float(w[0])))

## Eases a water store towards `target`: filling over `fill` s, draining over `drain` s.
static func _store(value: float, target: float, delta: float, fill: float, drain: float) -> float:
	var next := lerpf(value, target, 1.0 - exp(-delta / (fill if target > value else drain)))
	return 0.0 if target <= 0.0 and next < .03 else next

## 0..1 how near the listener is to a coach window (listening_space.gd compartment's own law).
func _window(space: Dictionary) -> float:
	if manual: return clampf(manual_exposure, 0.0, 1.0)
	var p = space.get("position")
	if not (p is Vector3): return 0.0
	return smoothstep(.35, 1.35, absf(p.x)) * smoothstep(1.2, 1.8, p.y) * (1.0 - smoothstep(3.1, 3.5, p.y))

## How far into a tunnel: the listening space's bore (the followed train) or the weather's
## own shelter (the camera under the ground).
func _tunnel(space: Dictionary) -> float:
	# `shelter` came with the weather's writer (8 Dec 2026); read so that this runs without it.
	var state: Object = State
	var shelter = state.get("shelter")
	return clampf(maxf(float(space.get("tunnel", 0.0)), float(shelter) if shelter != null else 0.0), 0.0, 1.0)

func _speed() -> float:
	if manual: return manual_speed
	var train = game.get("train")
	return absf(float(train.speed)) if train != null else 0.0

## The weather's wind: its low roar and the leaves and fronds thrashing in the gusts.
## `wind` (m/s) already carries the gust (weather_driver.gd: the mean wind, up to twice that
## in a gust: stormy 10 -> 21.5 m/s); wind noise's power grows about as its speed cubed. No
## wind sound under about 3 m/s: clear and hazy weather stay silent.
static func wind_amps(wind: float, gust: float) -> Vector2:
	var breeze := clampf(wind / 12.0, 0.0, 2.2) * smoothstep(2.5, 5.0, wind)
	return Vector2(pow(breeze, 1.5), pow(breeze, 2.0) * (.6 + .6 * gust))

func _gusts(wind: float, gust: float, space: Dictionary, delta: float) -> void:
	var amps := wind_amps(wind, gust)
	var roar := amps.x
	var rustle := amps.y
	var where: float = place.outside + place.canopy * 1.15 + place.head_out * 1.6
	var shell := _shell
	var inside: float = place.cab + place.coach
	if inside > .01:
		where += (place.cab * .6 + place.coach) * shell.x * 2.5
	var tunnel := 1.0 - _tunnel(space)
	# (Two voices each, 3 dB down: together the level of one.)
	for key in ["roar", "roar2"]: _level(key, roar * where * tunnel * db(LEVEL.roar - 3.0), delta, .15)
	for key in ["rustle", "rustle2"]: _level(key, rustle * where * tunnel * db(LEVEL.rustle - 3.0), delta, .15)
	if _buses.gusts.filter != null:
		var bright := lerpf(1200.0, 12000.0, gust)
		_buses.gusts.filter.cutoff_hz = minf(bright, lerpf(20000.0, shell.y, clampf(inside, 0.0, 1.0)))

## The night's frogs and crickets (an opinionated extra, its own mixer channel): a Kerala
## monsoon night is loud with them in the paddies, ditches and trees by the line, on wet
## ground, through the rain and after it. Night by the railway's clock (18:30-19:15 rising,
## 05:30-06:15 falling; a little by day); quieter in a downpour, which drowns them, and at a
## station (a town); inside, through the shell.
static func night_of(seconds: float) -> float:
	var h := fposmod(seconds, 86400.0) / 3600.0
	return maxf(.12, maxf(smoothstep(18.5, 19.25, h), 1.0 - smoothstep(5.5, 6.25, h)))

func _chorus(rate: float, space: Dictionary, delta: float) -> void:
	var night := manual_night
	if not manual:
		var world = game.get("world")
		night = night_of(float(world.clock_seconds())) if world != null else 0.0
	var calling := smoothstep(.2, .7, State.wetness) * night * (1.0 - .5 * smoothstep(20.0, 60.0, rate))
	var walker = null if manual else game.get("walker")
	var station := .5 if walker != null and walker.active and walker.platform != null and walker.platform.outside else 1.0
	var shell := _shell
	var inside: float = place.cab + place.coach
	var where: float = (place.outside + place.canopy * .8 + place.head_out * .7) * station + inside * shell.x * 1.5
	_level("chorus", calling * where * (1.0 - _tunnel(space)) * db(LEVEL.chorus), delta, .5)
	if _buses.night.filter != null: _buses.night.filter.cutoff_hz = lerpf(20000.0, shell.y, clampf(inside, 0.0, 1.0))

## The cab's wipers, from the windscreen code's mode and phase (WeatherState): the motor while
## they run, the blade's swish with its speed, the rubber flipping over at each end of a
## stroke, squeaks and judder on a drying screen, the thunk as the arm parks.
func _wipers(rate: float, delta: float) -> void:
	var here: float = place.cab + place.head_out * .25 * (1.0 if _from_cab() else 0.0)
	var mode: String = State.wiper_mode
	var phase: float = clampf(State.wiper_phase, 0.0, 1.0)
	var last: float = _wiper.phase
	var step := phase - last
	if step < -.5: step += 1.0             # through rest into the next stroke
	if step > .5: step -= 1.0
	var speed: float = absf(step) / maxf(delta, .0001)
	_wiper.speed = lerpf(float(_wiper.speed), speed, 1.0 - exp(-delta / .06))
	_wiper.phase = phase
	var at_rest: bool = phase <= .004 or phase >= .996
	var running: bool = mode != "off" and (speed > .02 or not at_rest)
	# The screen's water: rain (more at speed) wets it, each pass of the blade clears most of it,
	# it dries slowly without rain.
	var wetting := screen_flux(rate, _speed(), State.wind.length()) * .35
	film = clampf(film + delta * (wetting - (.04 if rate <= 0.0 else 0.0)), 0.0, 1.0)
	var angle := (1.0 - cos(TAU * phase)) * .5
	var before := (1.0 - cos(TAU * last)) * .5
	var sweep := absf(angle - before) / maxf(delta, .0001)
	if running and sweep > 0.0: film *= exp(-sweep * delta * 1.6)
	var blade: float = clampf(absf(sin(TAU * phase)) * float(_wiper.speed) * PI / 1.6, 0.0, 1.3)
	var load := 1.0 - clampf(film * 3.0, 0.0, 1.0)  # a dry screen loads the motor
	_level("motor", here * (1.0 if running else 0.0) * db(LEVEL.motor + 2.0 * load), delta, .04)
	_layers.motor.player.pitch_scale = clampf(.85 + .25 * float(_wiper.speed) - .04 * load, .6, 1.4)
	_level("swish", here * blade * (.35 + .65 * sqrt(film)) * db(LEVEL.swish), delta, .03)
	_layers.swish.player.pitch_scale = clampf(.85 + .2 * blade, .7, 1.3)
	if here <= .01: return
	# The ends of a stroke: the far end at phase 0.5, the bottom when it runs on through rest.
	var crossed_top := last < .5 and phase >= .5 and step > 0.0
	# (Back at rest is a park, not a turn: the arm stops there.)
	var crossed_bottom := running and step > 0.0 and phase < last and phase > 0.0
	if crossed_top or crossed_bottom:
		_shot("wiper-flip-%d" % _pick(3, "last_flip"), here * db(LEVEL.flip) * (.5 + .5 * clampf(float(_wiper.speed), 0.0, 1.0)))
		events.flip += 1
		var dry := clampf((.3 - film) / .3, 0.0, 1.0)
		if dry > 0.0 and _random.randf() < dry:
			var judder := _random.randf() < .4
			var index := (2 if judder else 0) + _random.randi_range(0, 1)
			if index == int(_wiper.last_squeak): index = (index ^ 1)
			_wiper.last_squeak = index
			_shot("wiper-squeak-%d" % index, here * dry * db(LEVEL.squeak))
			events.squeak += 1
	# Parked: it was running and has come to rest (an intermittent wipe, or switched off).
	if bool(_wiper.get("was_running", false)) and not running and at_rest:
		_shot("wiper-park-%d" % _pick(2, "last_park"), here * db(LEVEL.park))
		events.park += 1
	_wiper.was_running = running

func _from_cab() -> bool:
	if manual: return true
	return game.tv != null and not bool(game.tv.get("passenger_head_out"))

func _pick(count: int, key: String) -> int:
	var index := _random.randi_range(0, count - 1)
	if index == int(_wiper[key]): index = (index + 1 + _random.randi_range(0, count - 2)) % count
	_wiper[key] = index
	return index

func _shot(name: String, gain: float) -> void:
	if gain <= .0005: return
	var player: AudioStreamPlayer = _layers.wiper_shots.player
	if not player.playing: player.play()
	var playback := player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if playback != null: playback.play_stream(wave(name, false), 0.0, linear_to_db(gain), _random.randf_range(.96, 1.04))

## Thunder: each flash in WeatherState.lightning is heard distance/343 s after it, near ones
## as a crack and a roll, far ones as a long low roll; never the same file twice running.
func _thunders(space: Dictionary, delta: float) -> void:
	var now := Time.get_ticks_msec()
	for flash in State.lightning:
		if not (flash is Dictionary): continue
		var at: int = int(flash.get("at", 0))
		if at <= _last_flash: continue
		_last_flash = at
		var distance: float = maxf(float(flash.get("distance", 3000.0)), 50.0)
		var since: float = (now - at) * .001
		var arrive: float = distance / SOUND_SPEED - since
		if arrive < -2.0: continue                   # long past (a jump, a load): not heard
		if distance >= THUNDER_HEARD: continue       # too far: the flash only
		_pending.append({at = _clock + maxf(arrive, 0.0), distance = distance, direction = flash.get("direction", Vector2.RIGHT), brightness = float(flash.get("brightness", 1.0))})
	var i := 0
	while i < _pending.size():
		if float(_pending[i].at) <= _clock:
			_play_thunder(_pending[i])
			_pending.remove_at(i)
		else: i += 1
	# Heard from inside: the shell keeps most of the low roll, takes the crack's top.
	var inside: float = place.cab + place.coach
	var shell := _shell
	if _buses.thunder.filter != null:
		_buses.thunder.filter.cutoff_hz = lerpf(20000.0, maxf(shell.y, 900.0), clampf(inside, 0.0, 1.0))
	# A shell stops little of thunder's low roll: about 2 dB, and the crack's top.
	var muffle := lerpf(1.0, lerpf(.8, 1.0, clampf(shell.x, 0.0, 1.0)), clampf(inside, 0.0, 1.0))
	var tunnel := 1.0 - .85 * _tunnel(space)
	for voice in _thunder:
		var player: AudioStreamPlayer3D = voice.player
		if not player.playing: continue
		player.volume_db = float(voice.gain_db) + linear_to_db(maxf(muffle * tunnel, .0001))
		if not manual and game.cam != null:
			var d: Vector2 = voice.direction
			player.global_position = game.cam.global_position + Vector3(d.x, .35, d.y).normalized() * 40.0

func _play_thunder(flash: Dictionary) -> void:
	var distance: float = flash.distance
	var how := thunder_voice(distance, float(flash.brightness))
	var bank: Dictionary = THUNDER_NEAR if how.near else THUNDER_FAR
	var kind := "near" if how.near else "far"
	# Nearest in distance among the files not played last (in this bank or at all).
	var best := ""; var score := -INF
	for name: String in bank:
		if name == _last_file[kind] or name == _last_file.any: continue
		var s := -absf(log(distance / float(bank[name]))) + _random.randf() * .6
		if s > score: score = s; best = name
	_last_file[kind] = best; _last_file.any = best
	# A free voice, or the one with least left to play.
	var voice: Dictionary = _thunder[0]
	for v in _thunder:
		if not v.player.playing: voice = v; break
		if float(v.until) < float(voice.until): voice = v
	var player: AudioStreamPlayer3D = voice.player
	player.stream = wave(best, false)
	var pitch := _random.randf_range(.93, 1.06) if how.near else _random.randf_range(.86, 1.04)
	player.pitch_scale = pitch
	voice.filter.cutoff_hz = how.cutoff
	voice.gain_db = how.gain_db
	voice.direction = flash.direction if flash.direction is Vector2 else Vector2.RIGHT
	voice.until = _clock + player.stream.get_length() / pitch
	player.volume_db = how.gain_db
	player.play()
	events.thunder += 1
	thunder_log.append({clock = snappedf(_clock, .01), file = best, distance = roundf(distance), gain_db = snappedf(how.gain_db, .1), cutoff = roundf(how.cutoff)})
	if thunder_log.size() > 50: thunder_log.pop_front()

## Wet wheels and spray: the nearest trains in range, each at the point of it nearest you.
func _wet(rate: float, space: Dictionary, delta: float) -> void:
	var wet := clampf(State.wetness, 0.0, 1.0)
	var heavy := clampf(sqrt(rate / 25.0) + .8 * clampf(State.puddles, 0.0, 1.0), 0.0, 1.4)
	_wet_scan -= delta
	if _wet_scan <= 0.0:
		_wet_scan = .1
		_wet_targets = _nearest_trains() if wet > .01 else []
	var inside: float = place.cab + place.coach
	var shell := _shell_track
	if _buses.spray.filter != null:
		_buses.spray.filter.cutoff_hz = lerpf(20000.0, shell.y, clampf(inside, 0.0, 1.0))
	for k in WET_VOICES:
		var voice: Dictionary = _wet_voices[k]
		var hiss := 0.0
		var spray := 0.0
		if k < _wet_targets.size():
			var t: Dictionary = _wet_targets[k]
			var v: float = t.speed
			# Follow the car every frame (it was picked a tenth of a second ago).
			var car = t.get("car")
			if car != null and is_instance_valid(car) and not manual:
				var local: Vector3 = car.to_local(game.cam.global_position)
				t.position = car.to_global(Vector3(0, .5, clampf(local.z, -float(t.half), float(t.half))))
			voice.hiss.player.global_position = t.position
			voice.spray.player.global_position = t.position
			# Your own train's wheels: under you, through the floor (inside) or below you (head out).
			var level := 1.0
			if t.own and inside > .01: level = lerpf(1.0, shell.x, clampf(inside, 0.0, 1.0)) * .2
			elif t.own: level = .6
			hiss = wet * clampf(pow(v / 25.0, 1.5), 0.0, 1.6) * db(LEVEL.wheel_hiss) * level
			spray = wet * heavy * clampf(pow(v / 22.0, 2.0), 0.0, 2.0) * db(LEVEL.spray) * level
			# A train passing close by your cab throws its spray on the windscreen.
			if not t.own and t.lateral < 8.0 and v > 12.0 and wet > .3 and place.cab + place.head_out > .5 and t.distance < 12.0:
				var hit := clampf(pow(v / 25.0, 2.0) * wet * heavy, 0.0, 1.5)
				if hit > _splash + .2: events.splash += 1
				_splash = maxf(_splash, hit)
		_drive(voice.hiss, hiss, delta, .1)
		_drive(voice.spray, spray, delta, .1)
	gains.wheel_hiss = float(_wet_voices[0].hiss.gain)
	gains.spray = float(_wet_voices[0].spray.gain)

## The nearest moving trains within WET_RANGE: {id, position (render), speed, own, distance, lateral}.
func _nearest_trains() -> Array:
	if manual:
		if manual_speed <= 1.0: return []
		return [{id = "manual", position = Vector3(0, .5, 3), speed = manual_speed, own = manual_place in ["cab", "coach", "head_out"], distance = 3.0, lateral = 3.0}]
	var found := []
	var eye: Vector3 = game.cam.global_position
	var own_id: String = game.train.id if game.get("train") != null and game.get("player_tied") != false else ""
	for id in game.train_audio:
		var sound = game.train_audio[id]
		if sound == null or not is_instance_valid(sound) or bool(sound.get("_asleep")) or bool(sound.get("_paused")): continue
		if float(sound.nearest_distance) > WET_RANGE: continue
		var train = sound.train
		var speed: float = absf(float(train.speed))
		if speed < 1.5: continue
		var view = game.train_views.get(id)
		if view == null or view.cars.is_empty(): continue
		var best := INF; var car: Node3D = null
		for c: Node3D in view.cars:
			var d := c.global_position.distance_squared_to(eye)
			if d < best: best = d; car = c
		var local := car.to_local(eye)
		var length := 11.0
		if view.get("formation") is Array:
			var index: int = view.cars.find(car)
			if index >= 0 and index < view.formation.size(): length = float(view.formation[index].pitch) * .5 - .5
		var point := car.to_global(Vector3(0, .5, clampf(local.z, -length, length)))
		found.append({id = id, position = point, speed = speed, own = id == own_id, distance = point.distance_to(eye), lateral = absf(local.x), car = car, half = length})
	found.sort_custom(func(a, b): return a.distance < b.distance)
	if found.size() > WET_VOICES: found.resize(WET_VOICES)
	return found
