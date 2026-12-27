extends Node3D
## The weather's writer (docs/weather.md): one node, "Weather" under the game, made by
## game/weather.gd when the graphics options are applied. Every frame it moves the weather
## on and writes WeatherState (level, rain, wind and gusts, wetness, puddles, darkness,
## lightning, flash, shelter), then drives what this part draws: the sky and light through
## day_night.gd, the rain (game/weather_rain.gd), lightning (game/weather_lightning.gd) and
## the distance haze. Presentation only: it reads the railway's clock and the camera, and
## never anything the simulation decides with.
##
## The weather over the whole map (8 Dec 2026, docs/weather.md "The weather field"): with a
## preset of game/weather_field.gd chosen, the weather is the field's at the camera's map
## place. A worker thread (WorkerThreadPool) samples the field there four times a second,
## the ground's wetness from the rain there over the last hours every two seconds, and the
## cells near the camera twice a second (published as WeatherState.cells); the main thread
## only hands over the place and clock and eases WeatherState towards what came back. A jump
## of the camera (another cab, a load, a time skip) snaps to the new place's weather once its
## sample is in. With a fixed level (Clear .. Stormy) there is no field and nothing changes.
##
## Time: showers, wetness and puddles follow the railway clock (fast-forward dries the
## platform faster, a pause holds it); the rain's look, wind, gusts and lightning follow
## the wall clock, so they stay natural at any game speed.
const PoolJob := preload("res://game/pool_job.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Weather := preload("res://game/weather.gd")
const Tunnels := preload("res://game/geographic_tunnels.gd")
var game
var choice := "clear"
var haze := {}
## The preset shown now (eased towards the choice, or the field's weather at the camera).
var look: Dictionary = Weather.PRESETS.clear.duplicate()
## The camera's velocity, world m/s (rain streaks are drawn relative to it).
var camera_velocity := Vector3.ZERO
var rain_view
var lightning
var _started := false
var _last_eye := Vector3.ZERO
var _last_origin := Vector3.ZERO
var _have_eye := false
var _wall := 0.0
var _shown := {}
var _shelter_check := 0.0
var _shelter_target := 0.0
var _wetness_param := -1.0
var _forced_at := -1.0
var _haze_at := -1.0
var _last_clock := -INF
var _settled := false
var _look_dirty := true
var _blend_wait := 0.0
var _daylight_shown := -1.0
## The depth haze handed the rain's share to the veil (weather_air.gd owns_rain); a switch to keep
## the uniform rain haze (TRAIN_GAME_HAZE_HANDOVER=0) until the veil's pictures show the core of a
## downpour as closed as the fixed level's (day and night).
static var haze_handover:=OS.get_environment("TRAIN_GAME_HAZE_HANDOVER")!="0"
var _haze_handing:=false
## Development: the cost of this node's frame on the main thread (µs), for --weather-ab.
var cost_us := 0
## The field's sampling (a worker does the arithmetic; see FieldJob).
const WeatherField := preload("res://game/weather_field.gd")
const SAMPLE_EVERY := .25
const GROUND_EVERY := 2.0
const CELLS_EVERY := .5
## A camera move further than this between two samples is a jump: snap to the new place.
const JUMP := 3000.0
## The development launcher's seed for this run's field (--dev-weather=<preset>:<seed>), -1 none.
static var dev_seed := -1
var _job := FieldJob.new()
var _job_run := Callable()
var _task := -1
var _sample_wait := 0.0
var _ground_wait := 0.0
var _cells_wait := 0.0
var _have_sample := false
var _ever_sampled := false
var _snap_on_sample := false
## Grows with every jump asked to snap; a sampling carries the value it was started under.
var _snap_gen := 0
## When the journey's first sampling was asked for (µs), -1 once it has come.
var _first_asked := -1
## Development: how long the journey's first sampling took (ms) and whether it came while the
## scenery was still loading (behind the loading screen, no frame of the journey drawn).
var first_sample_ms := -1.0
var first_sample_loading := false
## What the field gave at the camera (targets the state eases to).
var _f_rain := 0.0
var _f_cloud := 0.0
var _f_gloom := 0.0
var _f_cover := 0.0
var _f_storm := 0.0
var _f_gust := 0.0
var _f_wind := Vector2.ZERO
var _f_ground := Vector2.ZERO
## Film, soil and standing water there by the ground map's model (x < 0: not sampled yet).
var _f_soak := Vector3(-1, 0, 0)
## Eased: the cloud overhead (rain-equivalent) and the mean wind of the field.
var _cloud := 0.0
var _mean_wind := Vector2.ZERO
var _field_gust := 0.0

## One sampling of the field on a worker. The main thread writes the inputs only while no
## task runs, and reads the outputs only after the task has finished.
class FieldJob extends RefCounted:
	var field
	var place := Vector2.ZERO
	var clock := 0.0
	var want_ground := false
	var want_soak := false # the hours replayed for one place (tens of ms): not once the map is in
	var want_cells := false
	var snap_gen := 0
	var rain := 0.0
	var cloud := 0.0
	var cover := 0.0
	var storm := 0.0
	var gust := 0.0
	var gloom := 0.0
	var wind := Vector2.ZERO
	var ground := Vector2.ZERO
	var soak := Vector3(-1, 0, 0)
	var cells: Array = []
	var cells_ready := false
	func run() -> void:
		var s: Dictionary = field.sample(place, clock)
		rain = s.rain; cloud = s.cloud; cover = s.cover; storm = s.storm; gust = s.gust; wind = s.wind; gloom = s.gloom
		if want_ground:
			ground = field.ground(place, clock)
			soak = preload("res://game/weather_ground.gd").point_history(field, place, clock) if want_soak else Vector3(-1, 0, 0)
		cells_ready = want_cells
		if want_cells: cells = field.cells_near(place, clock, WeatherField.CELLS_REACH)

## The player's choice (graphics_options.apply, the dev launcher). The first choice of a
## journey starts with the rain falling at its full rate on ground that has had it for
## START_MINUTES (the resumed journey RESUME_MINUTES): soaked, its first puddles forming, so the
## player sees the water build up over the next hour (23 Dec 2026, the user: the weather is not
## "accumulative"; till then every journey began with all the water there could be). Later
## changes ease in: rain builds over half a minute, the ground answers by the water model
## (WeatherGround.step_point), the same as the map's.
func choose(name: String, haze_range: Dictionary) -> void:
	var n:=Weather.canonical(name)
	if not _started:
		_settings_choice=n;_journey_choice=""
		_start_weather()
		if not _journey_choice.is_empty():n=_journey_choice
	elif not _journey_choice.is_empty():
		# The journey's own weather (hand_weather, a save) stands while the settings' choice is
		# re-applied unchanged; choosing another weather in the settings replaces it.
		if n==_settings_choice:n=_journey_choice
		else:_journey_choice=""
	choice=n
	_settled=false;_look_dirty=true
	haze=haze_range
	WeatherState.choice=choice
	_choose_field()
	if not _started:
		_started=true
		snap()

func _field_mode() -> bool:
	return WeatherState.field!=null

## The run's seed. Every journey has one from its start, on a fixed level too, so a preset
## chosen later (and the weather screen's preview before it) meets the same showers. At a
## journey's start, in this order: the development launcher's (--dev-weather=<preset>:<seed>;
## the preset from the settings, no tuning), a loaded save's (its preset, seed and tuning), a
## handed-in journey weather (hand_weather(): preset, seed and tuning, for this journey only),
## a handed-in seed (hand_seed(); a journey started from Explore by time takes
## game/weather_map_rain.gd's journey_seed), else a new random one with the settings' preset
## and no tuning. Later the run keeps it; hand_seed() on a run still on a fixed level replaces
## it (the weather screen's preview).
static var _run_seed := -1
static var _handed := -1
static var _run_tuning := {}
static var _handed_weather := {}
## The journey's own preset (hand_weather or a save), "" when it follows the settings; and the
## settings' choice at the start, to tell a re-apply from a new choice.
var _journey_choice := ""
var _settings_choice := ""

## The running journey takes this weather from now on (the pause menu's weather screen): a
## preset of the map with its seed and sliders, or a fixed level (the seed and sliders kept for
## later). The new field's cells are made on the worker, the present weather standing until its
## first sample comes; then it eases in over half a minute or so, and the ground keeps the
## wetness it has, wetting and drying towards the new weather's at the usual rates. The run's
## seed and sliders (run_seed(), run_tuning(), the next save) are these from now on. With no
## journey running it is handed to the next one (hand_weather).
static func set_run_weather(preset_id: String, seed_value: int, tuning_values: Dictionary = {}) -> void:
	var writer=_current.get_ref() if _current!=null else null
	if writer==null or not _journey_on():
		if WeatherField.has_preset(preset_id):hand_weather(preset_id,seed_value,tuning_values)
		return
	writer._set_weather(Weather.canonical(preset_id),seed_value,tuning_values)

func _set_weather(name: String,seed_value: int,tuning_values: Dictionary) -> void:
	if seed_value>=0:_run_seed=seed_value
	_run_tuning=WeatherField.clean_tuning(tuning_values)
	_journey_choice=name
	_change_ease=CHANGE_EASE
	_ground_settling=true
	choice=name;WeatherState.choice=name
	_settled=false;_look_dirty=true
	_choose_field()

## After a change of weather mid-journey (set_run_weather, another preset): seconds over which
## the rain, cloud and light ease in more slowly, so nothing steps.
const CHANGE_EASE := 40.0
var _change_ease := 0.0
## The ground moving to a new weather's wetness at the wetting and drying rates (not snapped).
var _ground_settling := false

## The run's sliders over its preset (WeatherField.tuning_keys(); {} none).
static func run_tuning() -> Dictionary:
	return _run_tuning.duplicate()

## Hands in a journey's weather, taken once by the next journey's start ahead of the settings'
## choice and a random seed (a loaded save and the development seed come first). The settings'
## preference is not changed: a screen that wants that sets the graphics option itself.
static func hand_weather(preset_id: String, seed_value: int, tuning_values: Dictionary = {}) -> void:
	if not WeatherField.has_preset(preset_id) or seed_value < 0: return
	_handed_weather = {preset = preset_id, seed = seed_value, tuning = WeatherField.clean_tuning(tuning_values)}

## The run's seed now (-1 before any journey): previews of a preset show this run's showers.
static func run_seed() -> int:
	return _run_seed

## Hands in a seed: taken by the next journey's start, or at once by a run that has no field
## yet (on a fixed level); a run with a field keeps its own.
static func hand_seed(value: int) -> void:
	if value<0:return
	if not _journey_on():_handed=value # between journeys: for the next one's start
	elif WeatherState.field==null:_run_seed=value # a run on a fixed level

## The journey's writer (the scene's "Weather" node), so hand_seed knows whether a run is on.
static var _current: WeakRef = null

static func _journey_on() -> bool:
	var writer=_current.get_ref() if _current!=null else null
	if writer==null or not writer.is_inside_tree():return false
	var node: Node=writer
	while node!=null:
		if node.is_queued_for_deletion():return false # a journey being left (its scene freed)
		node=node.get_parent()
	return true

## The journey's weather at its start (the order above): seed, tuning, and its own preset if any.
func _start_weather() -> void:
	var handed:=_handed_weather
	_handed_weather={};_run_tuning={}
	var seed_now:=-1
	if dev_seed>=0:seed_now=dev_seed
	else:
		var saved=_saved_weather()
		if saved is Dictionary and (saved.get("seed") is int or saved.get("seed") is float):
			seed_now=int(saved.seed)
			_run_tuning=WeatherField.clean_tuning(saved.get("tuning",{}) if saved.get("tuning") is Dictionary else {})
			if WeatherField.has_preset(str(saved.get("preset",""))):_journey_choice=str(saved.preset)
		elif not handed.is_empty():
			seed_now=int(handed.seed);_run_tuning=handed.tuning;_journey_choice=handed.preset
		elif _handed>=0:seed_now=_handed
		else:
			var prepared=game.get("_prepared") if game!=null else null
			if prepared is Dictionary and prepared.has("timeline"):
				var explored: int=preload("res://game/weather_map_rain.gd").journey_seed
				if explored>=0:seed_now=explored
	_run_seed=seed_now if seed_now>=0 else WeatherField.random_seed()
	_handed=-1

## The run's field for the choice: none with a fixed level, else the preset with the run's seed
## and tuning.
func _choose_field() -> void:
	if not Weather.is_field(choice):
		WeatherState.field=null;WeatherState.cells=[];_have_sample=false
		return
	var current=WeatherState.field
	if current!=null and current.preset==choice and int(current.seed)==_run_seed and current.tuning==_run_tuning:return
	if current==null and _started:
		# From a fixed level: the field's easing starts from the weather shown now.
		_f_rain=WeatherState.rain;_cloud=WeatherState.rain;_f_cloud=_cloud
		WeatherState.cover=float(look.get("cover",WeatherState.cover));_f_cover=WeatherState.cover
		WeatherState.gloom=0.0;_f_gloom=0.0;_f_storm=0.0
		_mean_wind=WIND_TOWARDS*float(look.get("wind",1.5));_f_wind=_mean_wind;_field_gust=float(look.get("gusty",.3));_f_gust=_field_gust
		_f_ground=Vector2(WeatherState.wetness,WeatherState.puddles)
		_f_soak=Vector3(WeatherState.wetness,WeatherState.soil,WeatherState.puddles)
	WeatherState.field=WeatherField.make(choice,_run_seed,_run_tuning)
	# Another preset mid-journey eases in (as a level change does); the first choice snaps.
	_have_sample=false;_snap_on_sample=false
	if _started:_change_ease=CHANGE_EASE;_ground_settling=true

## The weather entry of the session being resumed, if a load is under way.
func _saved_weather():
	if game==null:return null
	var resume=game.get("_resume")
	if resume is Dictionary and resume.get("session") is Dictionary:return resume.session.get("weather")
	return null

## A loaded journey's weather (game/save_load.gd restore_view): the saved seed, and the
## saved preset when it is still the choice; an old save without one keeps this run's.
func restore(saved) -> void:
	if not (saved is Dictionary) or not (saved.get("seed") is int or saved.get("seed") is float):return
	_run_seed=int(saved.seed)
	_run_tuning=WeatherField.clean_tuning(saved.get("tuning",{}) if saved.get("tuning") is Dictionary else {})
	if WeatherField.has_preset(str(saved.get("preset",""))):
		_journey_choice=str(saved.preset);choice=_journey_choice;WeatherState.choice=choice
	if not Weather.is_field(choice):return
	var field=WeatherState.field
	if field!=null and int(field.seed)==_run_seed and field.preset==choice and field.tuning==_run_tuning:return
	WeatherState.field=WeatherField.make(choice,_run_seed,_run_tuning)
	_have_sample=false;_snap_on_sample=true;_snap_gen+=1

## Jump straight to the weather of the choice (a journey's start, a level forced for A/B).
func snap() -> void:
	_settled=false;_look_dirty=true
	if _field_mode():
		# The field at the camera now, from a worker; it snaps in when it comes. At a journey's
		# start (nothing sampled yet; the cells are generated cold, about 50 ms) the preset's
		# dry weather stands meanwhile, behind the loading screen.
		if not _ever_sampled:
			_neutral()
			_first_asked=Time.get_ticks_usec()
		_snap_on_sample=true;_snap_gen+=1
		_request(true)
		return
	var target:=_target_rain()
	WeatherState.rain=target
	look=Weather.preset(choice).duplicate()
	WeatherState.set_level(_level(target))
	_ground_at_snap(target)
	WeatherState.darkness=float(look.dark)
	WeatherState.cover=float(look.cover);WeatherState.cloud=target;WeatherState.storm=0.0;WeatherState.gloom=0.0
	WeatherState.cells=[]
	WeatherState.lightning.clear()
	_apply_look(true)

## Minutes of a fixed level's rain the ground has had when a journey starts in it (START), and
## when a saved one is resumed (the save keeps no ground: docs/wet-weather.md).
const START_MINUTES := 3.0
const RESUME_MINUTES := 20.0
var _ground_begun := false

## The ground under a fixed level when the weather snaps: a journey's start, or (once begun) the
## railway clock's jump since the last frame lived through at the level's rain.
func _ground_at_snap(rain: float) -> void:
	var clock:=_clock()
	if not _ground_begun:
		_ground_begun=true
		WeatherState.wetness=0.0;WeatherState.soil=0.0;WeatherState.puddles=0.0
		_step_ground((RESUME_MINUTES if _saved_weather()!=null else START_MINUTES)*60.0,rain)
	elif _last_clock>-INF:
		if clock<_last_clock:WeatherState.wetness=0.0;WeatherState.soil=0.0;WeatherState.puddles=0.0 # back in time: from dry
		_step_ground(minf(absf(clock-_last_clock),21600.0),rain)

## Moves the ground at the camera on by `sim` seconds of rain at a fixed level: the ground water
## map's own model (film, soil, standing water), in steps of at most a minute.
func _step_ground(sim: float,rain: float) -> void:
	const Ground:=preload("res://game/weather_ground.gd")
	var s:=Vector3(WeatherState.wetness,WeatherState.soil,WeatherState.puddles)
	var night:=_night();var clear:=1.0-WeatherState.cover
	while sim>0.0:
		var dt:=minf(sim,60.0)
		s=Ground.step_point(s,rain,dt,night,clear)
		sim-=dt
	# Under an overcast sky the ground stays a little damp (the levels' own `wet`).
	if rain<=.02 and float(Weather.PRESETS[choice].rain)<=0.0:s.x=maxf(s.x,minf(float(look.wet),.15))
	WeatherState.wetness=s.x;WeatherState.soil=s.y;WeatherState.puddles=s.z

## Everything at once to the field's weather at the camera (its last sample).
func _snap_field() -> void:
	_snap_on_sample=false
	WeatherState.rain=_f_rain;_cloud=_f_cloud;WeatherState.cover=_f_cover;WeatherState.storm=_f_storm;WeatherState.gloom=_f_gloom
	_mean_wind=_f_wind;_field_gust=_f_gust
	WeatherState.cloud=_cloud
	look=_field_look(_f_rain,_f_cloud,_f_cover,_f_gloom)
	WeatherState.set_level(_field_level(_f_rain,_f_cover))
	# (After a jump to another place the map still shows the old one: this place's own replay first.)
	var g:=_f_soak if _f_soak.x>=0.0 else _field_ground()
	WeatherState.wetness=g.x;WeatherState.soil=g.y;WeatherState.puddles=g.z
	WeatherState.darkness=float(look.dark)
	WeatherState.lightning.clear()
	_apply_look(true)

## The ground water map holds the railway's time now (within half a minute).
func _map_in() -> bool:
	const Ground:=preload("res://game/weather_ground.gd")
	return Ground.ready_clock>-INF and absf(_clock()-Ground.ready_clock)<30.0

## The ground at the camera under the field: the ground water map's own values there once it is in,
## before that the same model run for this one place, so nothing jumps when the map arrives.
func _field_ground() -> Vector3:
	const Ground:=preload("res://game/weather_ground.gd")
	if _map_in():return Vector3(Ground.here.r,Ground.here.g,Ground.here.b)
	if _f_soak.x>=0.0:return _f_soak
	return Vector3(_f_ground.x,_f_ground.x*.8,_f_ground.y)

## Until the field's first sample: the preset's dry weather (no rain, the cloud between cells,
## dry ground), so nothing of an earlier journey or level shows.
func _neutral() -> void:
	var cover:=float(WeatherField.preset_info(WeatherState.field.preset).get("cover",.5))
	_f_rain=0.0;_f_cloud=0.0;_f_cover=cover;_f_storm=0.0;_f_gust=0.0;_f_gloom=0.0
	_f_wind=WIND_TOWARDS*float(WeatherField.preset_info(WeatherState.field.preset).get("wind",1.5))
	_f_ground=Vector2.ZERO;_f_soak=Vector3(-1,0,0)
	_snap_field()

func _enter_tree() -> void:
	_current=weakref(self)

func _ready() -> void:
	process_priority=-10 # before the readers' own _process
	lightning=preload("res://game/weather_lightning.gd").new()
	lightning.name="Lightning";lightning.driver=self
	add_child(lightning)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--weather-capture=") or argument.begins_with("--weather-ab="):
			var capture=preload("res://game/weather_capture.gd").new()
			capture.game=game;capture.driver=self
			add_child(capture)
			break

func _target_rain() -> float:
	if _field_mode():return _f_rain
	return float(Weather.PRESETS[choice].rain)

func _level(rain: float) -> String:
	if _field_mode():return _field_level(rain,WeatherState.cover)
	return choice

## The level the field's weather at the camera reads as: by the rain in a shower, by the
## cloud between showers (the preset's dry level under thin cloud, overcast under thick).
func _field_level(rain: float,cover: float) -> String:
	if rain>=.04:return Weather.level_for_rain(rain,WeatherState.level)
	return WeatherState.field.level_for(0.0,cover)

## The look of the field's weather at the camera: the rain's level for the rain falling (as the
## fixed level of that rain), the light fading ahead of a shower as the cloud of the rain on
## its way comes over (WeatherField.lead_rain: at most about Light-to-Medium rain's light just
## before the first drops), and between showers the preset's dry sky under the cloud there
## (full cover alone: Overcast).
func _field_look(rain: float,cloud: float,cover: float,gloom: float=0.0) -> Dictionary:
	var wet:=Weather.blend(rain)
	var lead:=WeatherField.lead_rain(rain,cloud)
	if lead>rain:
		var front:=Weather.blend(lead)
		for key in Weather.LEAD_KEYS:wet[key]=front[key]
	var dry_level: String=str(WeatherField.preset_info(WeatherState.field.preset).get("dry","clear"))
	var dry:=Weather.mix(Weather.PRESETS[dry_level],Weather.PRESETS.overcast,smoothstep(.3,.95,cover))
	var out:=Weather.mix(dry,wet,smoothstep(0.0,.15,cloud))
	out.cover=maxf(float(out.cover),cover)
	# Under a mature storm's deep cloud, darker than any rain level (WeatherField STORM GLOOM).
	if gloom>0.0:
		out.dark=lerpf(float(out.dark),WeatherField.GLOOM_DARK,gloom)
		out.sun=lerpf(float(out.sun),WeatherField.GLOOM_SUN,gloom)
		out.ambient=lerpf(float(out.ambient),WeatherField.GLOOM_AMBIENT,gloom)
		out.overcast=lerpf(float(out.overcast),1.0,gloom)
	return out

## Inputs for the next worker sampling (only while no task runs).
func _fill_job(ground: bool,cells: bool,soak:=true) -> void:
	_job.field=WeatherState.field
	_job.place=_eye_place()
	_job.clock=_clock()
	_job.want_ground=ground
	_job.want_soak=soak
	_job.want_cells=cells
	_job.snap_gen=_snap_gen

## Takes a finished sampling's outputs.
func _take_job() -> void:
	if _job.field!=WeatherState.field:return # sampled for a field since replaced
	var moved:=_have_sample and _job.place.distance_to(WeatherState.place)>JUMP
	_f_rain=_job.rain;_f_cloud=_job.cloud;_f_cover=_job.cover;_f_storm=_job.storm;_f_gust=_job.gust;_f_wind=_job.wind;_f_gloom=_job.gloom
	if _job.want_ground or not _have_sample:_f_ground=_job.ground;_f_soak=_job.soak
	if _job.cells_ready:
		WeatherState.cells=_job.cells;WeatherState.cells_clock=_job.clock
		_job.cells_ready=false
	WeatherState.place=_job.place
	_have_sample=_have_sample or _job.want_ground
	_ever_sampled=_ever_sampled or _have_sample
	if _first_asked>=0 and _have_sample:
		first_sample_ms=(Time.get_ticks_usec()-_first_asked)*.001
		var wv=game.get("wv") if game!=null else null
		first_sample_loading=wv!=null and bool(wv.get("loading"))
		_first_asked=-1
		print("Weather field: first sample in %.0f ms on a worker%s" % [first_sample_ms," (behind the loading screen)" if first_sample_loading else ""])
		preload("res://game/journey_load_log.gd").mark("weather field: first sample back from its worker after %.0f ms" % first_sample_ms)
	if moved:_snap_on_sample=true;_snap_gen+=1
	# Snap only on a sampling with the ground asked for after the jump (9 Dec 2026: a time skip
	# that landed while a light sampling of the old clock was running snapped to that one's rain
	# and the ground before the skip, then eased at the drying rates: puddles .35 for .97). A
	# sampling started before is taken as usual and the jump's own is asked for at once.
	if _snap_on_sample and _have_sample:
		if _job.snap_gen==_snap_gen and _job.want_ground:_snap_field()
		else:_task=-1;_request(true)

## Starts a sampling on a worker if none is running. `everything`: the ground and cells too.
func _request(everything: bool) -> void:
	if _task>=0:return
	var ground:=everything or _ground_wait<=0.0
	var cells:=everything or _cells_wait<=0.0
	if ground:_ground_wait=GROUND_EVERY
	if cells:_cells_wait=CELLS_EVERY
	_fill_job(ground or not _have_sample,cells,everything or not _have_sample or not _map_in())
	if not _job_run.is_valid():_job_run=_job.run
	_task=PoolJob.add_task(_job_run,false,"weather field")

## Picks up a finished sampling (or, `wait`, waits for one still running).
func _finish_task(wait: bool) -> void:
	if _task<0:return
	if not wait and not PoolJob.is_task_completed(_task):return
	PoolJob.wait_for_task_completion(_task)
	_task=-1
	_take_job()

## The camera's place on the map (the field's frame: the floating origin added back).
func _eye_place() -> Vector2:
	var cam: Camera3D=game.get(&"cam") if game!=null else null
	if cam!=null and cam.is_inside_tree():
		var origin: Vector3=game.wv.coordinate_origin if game.get(&"wv")!=null and game.wv.get(&"coordinate_origin")!=null else Vector3.ZERO
		var eye: Vector3=cam.global_position+origin
		return Vector2(eye.x,eye.z)
	if _have_eye:return Vector2(_last_eye.x,_last_eye.z)
	return WeatherState.place

## The field's weather eased in each frame (no allocation): rain closely, the cloud and the
## wind over a couple of seconds, the ground's wetness over several (arriving somewhere wetter
## or drier, it changes over a few seconds, not at once).
func _ease_field(real: float) -> void:
	# (Slower for a while after a change of weather, and only once the new field's first
	# sample is in: till then the old weather stands.)
	var changing:=_change_ease>0.0
	if changing and not _have_sample:return # the old weather stands till the new field's first sample
	if changing:_change_ease-=real
	var quick:=1.0-exp(-real/(8.0 if changing else 1.5))
	var slow:=1.0-exp(-real/(8.0 if changing else 2.5))
	WeatherState.rain=lerpf(WeatherState.rain,_f_rain,quick)
	_cloud=lerpf(_cloud,maxf(_f_cloud,_f_rain),slow)
	WeatherState.cloud=_cloud
	WeatherState.cover=lerpf(WeatherState.cover,_f_cover,slow)
	WeatherState.storm=lerpf(WeatherState.storm,_f_storm,slow)
	WeatherState.gloom=lerpf(WeatherState.gloom,_f_gloom,slow)
	_mean_wind=_mean_wind.lerp(_f_wind,slow)
	_field_gust=lerpf(_field_gust,_f_gust,slow)

func _exit_tree() -> void:
	_finish_task(true)

func _clock() -> float:
	if game!=null and game.get(&"world")!=null:return game.world.clock_seconds()
	return 0.0

func _process(delta: float) -> void:
	var began:=Time.get_ticks_usec()
	_spike_begin(began)
	if _rs_probe:
		# Tool only (TRAIN_GAME_RS_PROBE=1): a trivial renderer call first, to see whether a stall
		# is the renderer's (it moves here) or the writer's own (it stays where it was).
		RenderingServer.global_shader_parameter_set(&"weather_detail",preload("res://game/weather_ground.gd").detail)
		_spike_mark("probe")
	var real:=minf(delta,.1)
	_wall+=real
	var paused: bool=game!=null and bool(game.get(&"paused"))
	var scale: float=float(game.get(&"time_scale")) if game!=null and game.get(&"time_scale")!=null else 1.0
	var sim:=0.0 if paused else real*scale
	# A time skip (or a load) moves the railway clock far in one frame: the weather is then
	# in the stride it would have had, as at a journey's start.
	var clock:=_clock()
	if _last_clock>-INF and absf(clock-_last_clock)>120.0:snap()
	_last_clock=clock
	var field:=_field_mode()
	if field:
		# The field: pick up the worker's sampling, start the next one a few times a second.
		_finish_task(false)
		_spike_mark("take")
		_sample_wait-=real;_ground_wait-=real;_cells_wait-=real
		if _sample_wait<=0.0 and _task<0:
			_sample_wait=SAMPLE_EVERY
			_request(false)
		_spike_mark("request")
		_ease_field(real)
	# Rain: a level change builds or eases off over about half a minute; the field's showers
	# are followed closely (_ease_field).
	var target:=_target_rain()
	var ease:=1.0-exp(-real/7.0)
	if not field:
		WeatherState.rain=lerpf(WeatherState.rain,target,ease)
		if absf(WeatherState.rain-target)<.002:WeatherState.rain=target
	var rain:=WeatherState.rain
	WeatherState.set_level(_level(rain))
	# The look: the field's at the camera (a few times a second; it moves slowly), or
	# easing to the choice's preset and then left alone (no work once it has arrived).
	if field:
		_blend_wait-=real
		if _blend_wait<=0.0:
			_blend_wait=.2
			look=_field_look(rain,_cloud,WeatherState.cover,WeatherState.gloom);_look_dirty=true
	elif not _settled:
		var goal: Dictionary=Weather.PRESETS[choice]
		var arrived:=true
		for key in goal:
			var v:=lerpf(float(look[key]),float(goal[key]),ease)
			if absf(v-float(goal[key]))>.0005:arrived=false
			look[key]=v
		if arrived:
			for key in goal:look[key]=float(goal[key])
			_settled=true
		_look_dirty=true
	WeatherState.darkness=float(look.dark)
	_spike_mark("ease and look")
	_wind(real)
	_spike_mark("wind")
	_wet(sim,rain)
	_spike_mark("wet")
	_camera(real)
	_spike_mark("camera")
	_shelter(real)
	_spike_mark("shelter")
	_apply_look(false)
	_spike_mark("apply look")
	# With the field the rain view is made at the start, not when the first shower comes (a
	# hitch as a cell came into range); dry, it costs nothing.
	if rain_view==null and (rain>0.0 or target>0.0 or field):
		rain_view=preload("res://game/weather_rain.gd").new()
		rain_view.name="WeatherRain";rain_view.driver=self;rain_view.game=game
		add_child(rain_view)
	cost_us=Time.get_ticks_usec()-began
	_spike_end()

## Development: TRAIN_GAME_DRIVER_SPIKES=<ms> prints a DRIVERSPIKE line for every frame of this
## node over that many milliseconds, with the time of each part (what ran in it).
static var _rs_probe:=OS.get_environment("TRAIN_GAME_RS_PROBE")=="1"
static var _spike_ms:=float(OS.get_environment("TRAIN_GAME_DRIVER_SPIKES")) if OS.has_environment("TRAIN_GAME_DRIVER_SPIKES") else -1.0
var _spike_t:=0
var _spike_parts:=""
func _spike_begin(t: int) -> void:
	if _spike_ms<0.0:return
	_spike_t=t;_spike_parts=""
func _spike_mark(part: String) -> void:
	if _spike_ms<0.0:return
	var now:=Time.get_ticks_usec()
	_spike_parts+=" %s %.2f" % [part,(now-_spike_t)*.001]
	_spike_t=now
var _spike_prev:=PackedFloat64Array([0,0,0,0])
var _spike_origin:=Vector3.ZERO
func _spike_end() -> void:
	if _spike_ms<0.0:return
	_spike_mark("rest")
	# What the rest of the game did since the last frame: objects made, buffer and texture memory
	# uploaded, scenery nodes added (the streamer's chunks landing).
	var wv=game.get(&"wv") if game!=null else null
	if wv!=null and not bool(wv.get(&"collect_parts")):wv.set(&"collect_parts",true)
	var origin: Vector3=wv.get(&"coordinate_origin") if wv!=null and wv.get(&"coordinate_origin")!=null else Vector3.ZERO
	var rebased:=origin!=_spike_origin
	_spike_origin=origin
	var parts:=""
	if wv!=null and wv.get(&"last_parts") is Dictionary:
		for k in wv.last_parts:if float(wv.last_parts[k])>.5:parts+=" %s %.1f" % [k,float(wv.last_parts[k])]
	var nodes:=float(wv.root.get_child_count()) if wv!=null and wv.get(&"root")!=null else 0.0
	var now:=PackedFloat64Array([Performance.get_monitor(Performance.OBJECT_COUNT),Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),nodes])
	var d:=PackedFloat64Array([now[0]-_spike_prev[0],now[1]-_spike_prev[1],now[2]-_spike_prev[2],now[3]-_spike_prev[3]])
	_spike_prev=now
	if cost_us*.001>_spike_ms or absf(d[1])>2e6 or absf(d[3])>0.0 or rebased:print("DRIVERSPIKE %.2f ms at clock %.0f:%s | since last frame: objects %+d, buffers %+.1f MB, textures %+.1f MB, scenery nodes %+d%s | streamer:%s" % [cost_us*.001,_clock(),_spike_parts,int(d[0]),d[1]/1e6,d[2]/1e6,int(d[3])," | ORIGIN REBASED" if rebased else "",parts])

## Wind from the west-south-west, the south-west monsoon's direction on the Kerala coast
## (+x east, -z north), wandering 25 degrees either way over minutes. Gusts come and go
## over seconds: a gust is half again to twice the mean wind in a storm.
const WIND_TOWARDS := Vector2(.88,-.47)
func _wind(real: float) -> void:
	var t:=_wall
	var wander:=deg_to_rad(25.0)*(_noise(t/170.0+3.7)*2.0-1.0)
	var dir:=WIND_TOWARDS.rotated(wander)
	var mean:=float(look.wind)
	var gusty:=float(look.gusty)
	var held:=0.0
	if _field_mode():
		# The field's wind at the camera: the monsoon flow, and near a shower its outflow (the
		# gust front ahead of it), which holds the wind up between blows.
		if _mean_wind.length()>.05:dir=_mean_wind.normalized().rotated(wander*.5)
		mean=_mean_wind.length()
		gusty=maxf(gusty,_field_gust)
		held=clampf(_field_gust*1.5,0.0,1.0)
	var swell:=_noise(t/5.5)*.65+_noise(t/1.7+11.0)*.35
	var gust:=smoothstep(.42,.86,swell)*gusty
	WeatherState.gust=gust
	# The wind comes and goes over a minute or so (8 December 2026, the user: "Why is the rain
	# always at an angle? It should fall straight down as well"): between blows it drops to
	# nothing for a while and the rain falls plumb, about a quarter of the time.
	var blow:=maxf(smoothstep(.27,.62,_noise(t/41.0+7.1)),held)
	_spike_mark("w-calc")
	WeatherState.wind=dir*mean*blow*(1.0+1.15*gust)
	_spike_mark("w-state")
	var phase: float=fmod(float(get_meta(&"wind_phase",0.0))+real*(.82+.12*float(look.wind)*(1.0+1.15*gust)),TAU*1000.0);set_meta(&"wind_phase",phase)
	_spike_mark("w-meta")
	RenderingServer.global_shader_parameter_set(&"weather_wind",Vector4(WeatherState.wind.x,WeatherState.wind.y,gust,phase))
	_spike_mark("w-global") # Vegetation sway (docs/weather.md "Wind in the vegetation"): x,z wind m/s, gust, a phase that runs with the wind (wraps at 1000 turns; shader rates are tenths)

## Smooth 1-D value noise, 0..1.
static func _noise(x: float) -> float:
	var i:=floorf(x);var f:=x-i
	f=f*f*(3.0-2.0*f)
	return lerpf(_h(int(i)),_h(int(i)+1),f)

static func _h(n: int) -> float:
	var h:=(n*1103515245+12345)&0x7fffffff
	h=((h^(h>>15))*2246822519)&0x7fffffff
	return float(h^(h>>13))/2147483647.0

## The ground at the camera, railway time. With a fixed level the ground water map's own model
## runs here (_step_ground), so the water goes on building for an hour and more; with the field it
## is the ground the rain there over the last hours made.
func _wet(sim: float,rain: float) -> void:
	if _field_mode():
		# The ground where the camera is, as the rain there over the last hours made it
		# (WeatherField.ground, on the worker), eased over several seconds of play.
		var g:=_field_ground()
		if _ground_settling and _have_sample:
			# After a change of weather: the ground wets and dries towards the new weather's at
			# the usual rates (a minute or two to wet, a quarter of an hour and more to dry).
			if sim<=0.0:return
			var night:=_night()
			var wet:=WeatherState.wetness;var goal:=g.x
			wet=lerpf(wet,goal,1.0-exp(-sim/(lerpf(80.0,22.0,clampf(rain*1.4,0,1)) if goal>wet else lerpf(700.0,1500.0,night))))
			var pud:=WeatherState.puddles;var pgoal:=g.z
			pud=lerpf(pud,pgoal,1.0-exp(-sim/(lerpf(420.0,110.0,clampf(rain,0,1)) if pgoal>pud else lerpf(1500.0,2600.0,night))))
			WeatherState.wetness=clampf(wet,0,1);WeatherState.puddles=clampf(pud,0,1)
			WeatherState.soil=lerpf(WeatherState.soil,g.y,1.0-exp(-sim/600.0))
			if absf(wet-goal)<.02 and absf(pud-pgoal)<.02:_ground_settling=false
			return
		if _ground_settling:return # the new field's first sample not in yet: the ground stands
		var k:=1.0-exp(-maxf(sim,0.0)/8.0)
		WeatherState.wetness=lerpf(WeatherState.wetness,g.x,k)
		WeatherState.soil=lerpf(WeatherState.soil,g.y,k)
		WeatherState.puddles=lerpf(WeatherState.puddles,g.z,k)
		return
	if sim<=0.0:return
	_step_ground(sim,rain)

## The volumetric haze multiplier shown: in rain, the level's haze by day, cut towards the
## clear night's at night (never below it).
static func night_haze(haze_level: float,rain: float,daylight: float) -> float:
	if rain<=0.0:return haze_level
	return maxf(minf(haze_level,1.0),haze_level*lerpf(.4,1.0,clampf(daylight,0.0,1.0)))

func _daylight() -> float:
	var dn=_day_night()
	return float(dn.state.get("daylight",1.0)) if dn!=null and not dn.state.is_empty() else 1.0

func _night() -> float:
	var dn=_day_night()
	return float(dn.state.get("night",0.0)) if dn!=null and not dn.state.is_empty() else 0.0

func _day_night():
	return game.wv.get(&"day_night") if game!=null and game.get(&"wv")!=null else null

## The camera's velocity from its movement (corrected for the floating origin's jumps),
## smoothed over a few frames.
func _camera(real: float) -> void:
	var cam: Camera3D=game.get(&"cam") if game!=null else null
	if cam==null or not cam.is_inside_tree() or real<=0.0:return
	var origin: Vector3=game.wv.coordinate_origin if game.get(&"wv")!=null and game.wv.get(&"coordinate_origin")!=null else Vector3.ZERO
	var eye: Vector3=cam.global_position+origin
	if _have_eye:
		var v:=(eye-_last_eye)/real
		if v.length()>150.0:v=camera_velocity # a jump (teleport, view change), not motion
		camera_velocity=camera_velocity.lerp(v,1.0-exp(-real/.08))
	_have_eye=true;_last_eye=eye;_last_origin=origin

## In a tunnel: rain, its curtain and the windshield's rain stop.
func _shelter(real: float) -> void:
	_shelter_check-=real
	if _shelter_check<=0.0:
		_shelter_check=.25
		_shelter_target=1.0 if _in_tunnel() else 0.0
	WeatherState.shelter=move_toward(WeatherState.shelter,_shelter_target,real*1.4)

func _in_tunnel() -> bool:
	if Tunnels._boxes.is_empty() or not _have_eye:return false
	var p:=Vector2(_last_eye.x,_last_eye.z)
	for box: Rect2 in Tunnels._boxes:
		if box.grow(4.0).has_point(p):
			var wv=game.get(&"wv") if game!=null else null
			if wv!=null and wv.has_method("terrain_height"):
				var ground: float=wv.terrain_height(_last_eye.x-_last_origin.x,_last_eye.z-_last_origin.z)+_last_origin.y
				return _last_eye.y<ground-3.0
			return true
	return false

## Sky, light and haze for the look, and the ground's wetness. The sky's shader parameters
## change only when the look has moved enough to see (day_night.gd caches the sky).
func _apply_look(force: bool) -> void:
	if absf(WeatherState.wetness-_wetness_param)>.002 or force:
		_wetness_param=WeatherState.wetness
		RenderingServer.global_shader_parameter_set("weather_wetness",_wetness_param)
	var dn=_day_night()
	# The distance haze follows the look and the night (it closes in less at night); checked
	# twice a second, and set only when it moves (graphics_options sets it on any change too).
	# The veil (game/weather_air.gd) draws the rain along each view ray in field mode: while it
	# owns the rain the depth haze keeps only the dry haze and says so (haze_released), so the rain
	# is counted once, by direction. A change of hand-over is written at once.
	var Air:=preload("res://game/weather_air.gd")
	var handing:=haze_handover and _field_mode() and bool(Air.owns_rain)
	if handing!=_haze_handing:force=true
	if dn!=null and not haze.is_empty() and dn.environment!=null and (force or _wall-_haze_at>.5):
		_haze_at=_wall
		# At night only lamps show far off, and lamps carry through rain further than the dark
		# land does: the haze closes in less (a signal 800 m off still shows).
		# In rain the haze closes to the level's visibility (further at night, as above).
		var night:=_night()
		var f: float=lerpf(float(look.fog),sqrt(float(look.fog)),.75*night)
		var r:=Weather.haze_range_for(haze,f,INF,0.0) if handing else Weather.haze_range_for(haze,f,float(look.get("visibility",INF))*lerpf(1.0,1.5,night),float(look.rain))
		_haze_handing=handing;Air.haze_released=handing
		if force or absf(dn.environment.fog_depth_end-r.y)>1.0 or absf(dn.environment.fog_depth_begin-r.x)>1.0:
			dn.environment.fog_depth_begin=r.x;dn.environment.fog_depth_end=r.y
	# The volumetric haze in rain is cut at night: lit only by lamps and beams, the rain's
	# extra haze stood as grey domes round every lamp (the rejected beam sheet's family).
	var daylight:=_daylight()
	var light_moved:=absf(daylight-_daylight_shown)>.02
	if not _look_dirty and not force and not light_moved:return
	_daylight_shown=daylight
	var shown:=look.duplicate()
	shown.haze=night_haze(float(look.haze),float(look.rain),daylight)
	var changed:=force
	for key in shown:
		if absf(float(shown[key])-float(_shown.get(key,-99.0)))>.004:changed=true;break
	if _settled and not _field_mode():_look_dirty=false
	if not changed and not (_settled and _shown!=shown):return
	_shown=shown
	if dn!=null:
		dn.weather=_shown
		# Paused (the Graphics menu), the clock stands and day_night would not redraw: a
		# change made there shows as it eases in, at most twice a second.
		var paused: bool=bool(game.get(&"paused"))
		if game.get(&"world")!=null and (force or (paused and _wall-_forced_at>.5)):
			_forced_at=_wall
			dn.update(game.world.clock_seconds(),true)
