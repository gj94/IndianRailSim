extends RefCounted
const FILE := "user://audio.cfg"
## The mix (the user, 2 December 2026): traction (motors and cooling fans), rolling roar,
## rail-joint clacks, curve screech, wind, brake-release hiss and horn. Every other
## sound layer was removed; old saved levels for them are simply ignored.
const LAYERS := {"master":"Master","traction":"Traction","rolling":"RailRolling","impacts":"RailImpacts",
	"squeal":"RailSqueal","wind":"TrainWind","brake_air":"TrainBrakeAir","horn":"TrainHorn"}
# New channels inherit their former shared setting once, preserving existing mixes.
const LEGACY := {"horn":"traction","brake_air":"ambience"}
## Detail sounds (7 December 2026, the user: "train sway physics, screech etc."): each its
## own level and mute in the mixer, below the seven. No bus of their own: the train's sound
## nodes read gain() as they play (they share the clack, squeal and stopping buses).
## "structures" (24 December 2026, docs/structure-sounds.md): bridges, level crossings' panels and
## what throws the sound back (road bridges, platforms, cuttings, a train alongside); one level
## for every kind of locomotive.
const DETAILS := ["brake_squeal","flange","points","flats","structures","buffers","own_horn","announcements","life","life_line","life_coach"]
## "life", "life_line", "life_coach" (13 December 2026, docs/life-sound.md): the platform's
## vendors and crowd, the lineside's birds, crossings and villages, and fellow passengers
## (game/life_sound.gd reads gain() as it plays).
## "announcements" (9 December 2026): the station public address (game/station_announcer.gd), one
## level for every train.
## "own_horn" (9 December 2026, the user: "a way to reduce horn sound for my train alone"): the
## horn of the train you are aboard, on top of the Horn level; other trains keep theirs
## (game/engine_audio.gd reads gain("own_horn")).
## Weather sounds (night of 7-8 December 2026, docs/weather-sounds.md): each its own bus,
## level and mute, listed after the details; game/weather_audio.gd plays them.
const WEATHER := {"rain":"WeatherRain","rain_roof":"WeatherRoof","thunder":"WeatherThunder",
	"gusts":"WeatherGusts","wipers":"WeatherWipers","spray":"WeatherSpray","night":"WeatherNight"}
## The rain's own sounds (the user, 7 December 2026: "sound layer mixing ... for all the rain
## layers"): each a level and mute, listed under Rain or Rain on roofs & glass, whose buses stay
## the group levels. No bus of their own: game/weather_audio.gd reads gain() as it sets each one.
const RAIN_LAYERS := ["rain_hiss","rain_drops","rain_puddles","rain_drips","shed_drum","shed_runoff","cab_roof","windscreen","coach_roof"]
## The Train and Track sounds are a mix of their own for each kind of locomotive (the user,
## 9 December 2026: "sound settings should be loco specific. Changing a sound and saving
## should apply to all other locos of same type"). `loco` is the kind whose mix `levels` and
## `muted` hold now (the lead vehicle's model of the train you are aboard, game/main.gd); ""
## at Home, where the mix is the one a kind without its own starts from. Master, the
## weather sounds and the switches are one for every train.
const PER_LOCO := ["traction","rolling","impacts","squeal","wind","brake_air","horn","brake_squeal","flange","points","flats","buffers","own_horn"]
var loco := ""
## Kind -> {levels, muted} for PER_LOCO, as saved or as left in this session.
var by_loco: Dictionary = {}
## The same for a kind with no mix of its own.
var _base: Dictionary = {}
var levels: Dictionary = {}
var muted: Dictionary = {}
var headphones := false
var quiet := false
var reference := false
## The horn the AI sounds on your own train (departure calls, whistle boards): off silences it
## there alone (the user, 7 December 2026); other trains keep theirs, and H always sounds.
var own_auto_horn := true
var settings_path:=FILE

func _init(path: String=FILE) -> void:
	settings_path=path
	var config:=ConfigFile.new();config.load(path)
	for key in LAYERS:
		var value=config.get_value("levels",key,config.get_value("levels",LEGACY.get(key,key),0.0))
		levels[key]=clampf(float(value),-60,6) if (value is float or value is int) and is_finite(float(value)) else 0.0
		muted[key]=config.get_value("muted",key,false)==true
	for key in DETAILS+WEATHER.keys()+RAIN_LAYERS:
		var value=config.get_value("levels",key,0.0)
		levels[key]=clampf(float(value),-60,6) if (value is float or value is int) and is_finite(float(value)) else 0.0
		muted[key]=config.get_value("muted",key,false)==true
	headphones=config.get_value("mix","headphones",false)==true
	quiet=config.get_value("mix","quiet",false)==true
	reference=config.get_value("mix","reference",false)==true
	own_auto_horn=config.get_value("mix","own_auto_horn",true)!=false
	_base=_held()
	for section in config.get_sections():
		if not section.begins_with("loco:"):continue
		var kind: String=section.trim_prefix("loco:")
		var mix:={levels={},muted={}}
		for key in PER_LOCO:
			var value=config.get_value(section,key,_base.levels[key])
			mix.levels[key]=clampf(float(value),-60,6) if (value is float or value is int) and is_finite(float(value)) else float(_base.levels[key])
			mix.muted[key]=config.get_value(section,key+"_muted",_base.muted[key])==true
		by_loco[kind]=mix
	apply()

## The PER_LOCO part of what is held now.
func _held() -> Dictionary:
	var mix:={levels={},muted={}}
	for key in PER_LOCO:
		mix.levels[key]=float(levels.get(key,0.0));mix.muted[key]=muted.get(key,false)==true
	return mix

func _keep() -> void:
	if loco.is_empty():_base=_held()
	else:by_loco[loco]=_held()

## The mix of another kind of locomotive (or "" for the starting mix): what was held is kept
## for its own kind, and a kind never set starts from the starting mix.
func set_loco(kind: String) -> void:
	if kind==loco:return
	_keep()
	loco=kind
	var mix: Dictionary=by_loco.get(kind,_base) if not kind.is_empty() else _base
	for key in PER_LOCO:
		levels[key]=float(mix.levels[key]);muted[key]=mix.muted[key]==true
	apply()

static func bus(name: String, send: String="Master") -> int:
	var index:=AudioServer.get_bus_index(name)
	if index<0:
		AudioServer.add_bus();index=AudioServer.bus_count-1
		AudioServer.set_bus_name(index,name);AudioServer.set_bus_send(index,send)
	return index

func apply() -> void:
	# Godot mixes right to left: the shared output must precede its child buses.
	var output:=bus("TrainOutput")
	if output!=1:AudioServer.move_bus(output,1)
	output=AudioServer.get_bus_index("TrainOutput")
	for key in LAYERS:
		var name: String=LAYERS[key]
		var index:=bus(name)
		AudioServer.set_bus_volume_db(index,levels[key])
		AudioServer.set_bus_mute(index,muted.get(key,false))
	if AudioServer.get_bus_effect_count(output)==0:
		var limiter:=AudioEffectLimiter.new();limiter.ceiling_db=-.8;limiter.threshold_db=-.8
		AudioServer.add_bus_effect(output,limiter)
		var compressor:=AudioEffectCompressor.new();compressor.threshold=-18;compressor.ratio=3;compressor.attack_us=10000;compressor.release_ms=220;compressor.gain=3
		AudioServer.add_bus_effect(output,compressor,0)
	AudioServer.set_bus_effect_enabled(output,0,quiet)
	for key in LAYERS:
		if key!="master":AudioServer.set_bus_send(bus(LAYERS[key]),"TrainOutput")
	for key in WEATHER:
		var index:=bus(WEATHER[key],"TrainOutput")
		AudioServer.set_bus_volume_db(index,levels[key]);AudioServer.set_bus_mute(index,muted.get(key,false))

func save(path: String="") -> Error:
	var config:=ConfigFile.new()
	_keep()
	for key in levels:config.set_value("levels",key,_base.levels[key] if key in PER_LOCO else levels[key])
	for key in muted:config.set_value("muted",key,_base.muted[key] if key in PER_LOCO else muted[key])
	for kind: String in by_loco:
		for key in PER_LOCO:
			config.set_value("loco:"+kind,key,by_loco[kind].levels[key])
			config.set_value("loco:"+kind,key+"_muted",by_loco[kind].muted[key])
	for key in ["headphones","quiet","reference","own_auto_horn"]:config.set_value("mix",key,get(key))
	return config.save(settings_path if path.is_empty() else path)

## A detail sound's level as a linear gain (0 when muted); 1 for anything else.
func gain(key: String) -> float:
	if muted.get(key,false):return 0.0
	return db_to_linear(float(levels.get(key,0.0)))

func preset(name: String) -> Error:
	for key in levels:levels[key]=0.0;muted[key]=false
	quiet=name=="quiet";headphones=name=="headphones";reference=name=="reference"
	if quiet:levels.impacts=-3.0;levels.wind=-4.0;levels.brake_squeal=-4.0;levels.buffers=-3.0;levels.thunder=-4.0;levels.rain_roof=-2.0
	apply();return save()
