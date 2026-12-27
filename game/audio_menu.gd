extends RefCounted
## The sound mixer's contents: master volume, the seven sounds of the game (the user's mix,
## 2 December 2026), the detail sounds of 7 December 2026 (audio_preferences.gd DETAILS) and
## the weather sounds of 8 December 2026 (audio_preferences.gd WEATHER, game/weather_audio.gd).
## Since 9 December 2026 they are one screen in four groups, drawn by game/sound_mix_panel.gd
## (docs/sound-mixer.md): this file says what is in each group and changes the levels.
const NAMES:={"master":"Master volume","traction":"Traction (motors & cooling fans)","rolling":"Rolling roar",
	"impacts":"Clacks (rail joints)","squeal":"Curve screech","wind":"Wind","brake_air":"Brake hiss","horn":"Horn","own_horn":"Horn: your own train",
	"announcements":"Station announcements",
	"life":"Platform life","life_line":"Lineside life","life_coach":"Fellow passengers",
	"brake_squeal":"Brake squeal","flange":"Flange squeal at points","points":"Points clatter","flats":"Wheel flats","structures":"Bridges & crossings","buffers":"Buffer clank",
	"rain":"Rain","rain_roof":"Rain on roofs & glass","thunder":"Thunder","gusts":"Wind gusts","wipers":"Wipers","spray":"Wet wheels & spray","night":"Frogs & crickets",
	"rain_hiss":"Rain: hiss","rain_drops":"Rain: drops & pelting","rain_puddles":"Rain: puddle splashes","rain_drips":"Rain: drips from trees",
	"shed_drum":"Roofs: shed drumming","shed_runoff":"Roofs: water off shed edges","cab_roof":"Roofs: cab roof","windscreen":"Roofs: windscreen","coach_roof":"Roofs: coach roof & windows"}
## The order on the mixer page.
const ORDER := ["traction","rolling","impacts","squeal","wind","brake_air","horn"]
## The detail sounds, listed after the seven.
const DETAIL_ORDER := ["brake_squeal","flange","points","flats","structures","buffers","own_horn","announcements","life","life_line","life_coach"]
## The weather sounds, listed after the details.
## Each rain group is followed by its layers (audio_preferences.gd RAIN_LAYERS).
const WEATHER_ORDER := ["rain","rain_hiss","rain_drops","rain_puddles","rain_drips",
	"rain_roof","shed_drum","shed_runoff","cab_roof","windscreen","coach_roof","thunder","gusts","wipers","spray","night"]
const RAIL := ["rolling","impacts","squeal"]
const DETAILS := {
	"brake_squeal":"Brake blocks screeching in the last few km/h of a stop: loud on ICF coaches (blocks on the wheel treads), soft on LHB disc brakes, almost none on Vande Bharat, which stops on its motors.",
	"flange":"Wheel flanges screeching against the switch rails on the diverging road of points. Curve screech still sets the screech on plain curves.",
	"points":"The second hit as each wheel drops from the wing rail onto the crossing nose, and the check rail's rub on the diverging road. The clacks control sets the points' other hits.",
	"flats":"A thump once a wheel turn from the few coaches running with a flat on a wheel; it grows with speed.",
	"structures":"What the track runs on and past: a steel girder bridge's roar, a concrete one's rumble, a level crossing's panels, and the train's own sound thrown back by a road bridge overhead, a platform and its roof, a cutting or a train alongside. Strongest at an open window or door and from beside the bridge.",
	"buffers":"Buffers and screw couplings knocking as the slack runs in under braking and out when starting, on ICF rakes; a softer knock on LHB couplers.",
	"announcements":"The station's public address announcing trains arriving, standing and leaving, and late running, from the speakers on the platform you are near. Quieter from inside a train.",
	"life":"The platform's people: vendors calling as they walk past a standing train, the crowd's murmur, a luggage trolley, the tea stall's glasses, the guard's whistle. Quieter under an announcement and from inside a closed coach or cab.",
	"life_line":"What you hear from the line: crows, sparrows, a koel, dogs, a level crossing's bell and the horns of waiting traffic, children shouting at the train, a kitchen, a temple's or a church's bell. Plain at an open window or door, faint in an air-conditioned coach.",
	"life_coach":"Inside a coach: fellow passengers talking, the ceiling fans of a non-AC coach, a phone, a cough, a vendor coming through, someone snoring at night. Much quieter in air-conditioned classes.",
	"master":"Overall output. The other controls adjust the sounds of the game independently.",
	"traction":"The locomotive's or motor coach's electric motors under power or braking, with their cooling fans.",
	"rolling":"The continuous roar and hiss of the wheels on the rails. Does not change the clacks or the curve screech.",
	"impacts":"The clack of each axle over a rail joint or through points. Volume only; timing and pitch stay physical.",
	"squeal":"Wheel and flange screech on curves. Does not change the rolling roar or the clacks.",
	"wind":"The air around your own train: strongest in head-out and exposed views and in an open gangway.",
	"brake_air":"The hiss of the brakes being released, coach by coach, before a train moves off.",
	"horn":"Your horn and the horns of other trains nearby.",
	"own_horn":"The horn of the train you are aboard alone, on top of the Horn level: turn it down if it is too loud from the cab or the first coach. Other trains keep theirs.",
	"rain":"Rain falling around you: its hiss, and drops on leaves, ballast, roads and puddles. Heard muffled through the cab and coach shells, plainly at an open window and head out.",
	"rain_roof":"Rain drumming on a platform shed's sheets and pouring off its edge, on the cab roof and the windscreen (more at speed), and pattering on a coach roof.",
	"thunder":"Thunder after each lightning flash, arriving at the speed of sound: a crack and a rolling rumble close by, a long low roll far away.",
	"gusts":"The storm's wind and its gusts in the trees: loudest head out and on platforms, a muffled buffeting inside.",
	"wipers":"The cab's wipers: the motor, the blade's swish, the rubber squeaking on a drying screen, the thunk as they park.",
	"spray":"Wheels hissing on wet rail, spray thrown up at speed in heavy rain, and the wash of a passing train.",
	"night":"The frogs and crickets of a monsoon night in the paddies and trees by the line, on wet ground: loudest in the open, quieter in a downpour and at stations.",
	"rain_hiss":"The steady hiss of the rain falling around you. One of the Rain layers: the Rain level moves them all together.",
	"rain_drops":"Single drops on leaves, ballast and roads, and the rain pelting you head out at speed. One of the Rain layers.",
	"rain_puddles":"Drops splashing into puddles and standing water. One of the Rain layers.",
	"rain_drips":"Water dripping from trees and ledges once the rain eases. One of the Rain layers.",
	"shed_drum":"Rain drumming on a platform shed's sheets overhead, and the drops on them in lighter rain. One of the Rain on roofs & glass layers: that level moves them all together.",
	"shed_runoff":"Water pouring off a shed's edge and dripping from station eaves, placed where it falls. One of the Rain on roofs & glass layers.",
	"cab_roof":"Rain on the roof of the cab you drive from. One of the Rain on roofs & glass layers.",
	"windscreen":"Drops ticking on the cab's windscreen and the spatter thrown onto it at speed. One of the Rain on roofs & glass layers.",
	"coach_roof":"Rain pattering on a coach's roof and its windows when you ride inside. One of the Rain on roofs & glass layers."}

## The groups of the mixer screen, in tab order. `all` names the row that moves a group together.
const GROUPS := [
	{id="overall",name="Overall",all="",keys=["master","announcements","life","life_line","life_coach"]},
	{id="train",name="Train",all="All train sounds",keys=["traction","horn","own_horn","brake_air","brake_squeal","buffers","wind"]},
	{id="track",name="Track",all="All track sounds",keys=["rolling","impacts","squeal","flange","points","flats","structures"]},
	{id="weather",name="Weather",all="All weather sounds",keys=["rain","rain_roof","thunder","gusts","wipers","spray","night"]}]
## The layers under a sound: shown indented below it once it is opened.
const LAYERS_OF := {"rain":["rain_hiss","rain_drops","rain_puddles","rain_drips"],
	"rain_roof":["shed_drum","shed_runoff","cab_roof","windscreen","coach_roof"]}
const PRESETS := [["speakers","Speakers","Standard full gameplay mix."],["headphones","Headphones","Full gameplay mix with headphone direction cues."],
	["quiet","Quiet / night","Reduced dynamic range, softer wind and joint impacts."],["reference","Approved track reference","Diagnostic track reference; bypasses the gameplay layer controls."]]
const TOGGLES := [["headphones","Headphone direction cues","Places sounds around you for headphones."],
	["quiet","Reduced dynamic range","Evens out loud and soft sounds, for low volumes and late nights."],
	["own_auto_horn","Your train's automatic horn","When the AI drives your train, it sounds the horn at departures and whistle boards. Off keeps your train quiet; other trains still sound theirs, and H always works."]]
const ALL_HELP := "Moves every level in this group together and keeps their differences. Mute silences or restores them all; Standard returns them all to 0 dB."
const BOOST_HELP := "The [ / ] boost of rolling, clacks and screech on the train you are on now. It is not saved with your mix."
const BALANCE_HELP := "How prominent the second axle's strike is against the first, on the train you are on now. Axle spacing and pitch stay physical."
const MIN_DB := -60.0
const MAX_DB := 6.0
## The live preview was the last way the mixer was used in this session.
static var live_wanted := false
static var _handed_over := false

## A kind of locomotive as the mixer names it: "ir_wdp4d" is "WDP4D".
static func loco_name(kind: String) -> String:
	return kind.trim_prefix("ir_").trim_prefix("ab2_").replace("_"," ").to_upper()

static func parent(key: String) -> String:
	return "open"

static func level_text(prefs,key: String) -> String:
	return "MUTED · %+.0f dB" % prefs.levels[key] if prefs.muted.get(key,false) else "%+.0f dB" % prefs.levels[key]

## A layer's name under its sound: "Rain: hiss" is "Hiss" there.
static func label(key: String, indented: bool=false) -> String:
	var text: String=NAMES[key]
	if indented and ": " in text:
		text=text.get_slice(": ",1);text=text[0].to_upper()+text.substr(1)
	return text

## Every sound of a group, with the layers under them.
static func group_keys(index: int) -> Array:
	var keys:=[]
	for key in GROUPS[index].keys:
		keys.append(key)
		keys.append_array(LAYERS_OF.get(key,[]))
	return keys

## The rows of a group as the screen lists them. `open` says which sounds show their layers;
## `journey` adds the two settings of the train you are on.
static func rows(index: int, open: Dictionary={}, journey: bool=false) -> Array:
	var group: Dictionary=GROUPS[index]
	var list:=[]
	if not group.all.is_empty():list.append({type="all",name=group.all,help=ALL_HELP})
	for key in group.keys:
		list.append({type="level",key=key,name=label(key),help=DETAILS[key],layers=LAYERS_OF.has(key),indent=false})
		if open.get(key,false):
			for layer in LAYERS_OF.get(key,[]):list.append({type="level",key=layer,name=label(layer,true),help=DETAILS[layer],layers=false,indent=true})
	if group.id=="overall":
		for entry in PRESETS:list.append({type="preset",key=entry[0],name="Preset · "+entry[1],help=entry[2]+" Choosing a preset resets every level and mute."})
		for entry in TOGGLES:list.append({type="toggle",key=entry[0],name=entry[1],help=entry[2]})
	if group.id=="track" and journey:
		list.append({type="boost",name="This train · track boost",help=BOOST_HELP})
		list.append({type="balance",name="This train · second axle",help=BALANCE_HELP})
	return list

static func nudge(prefs,key: String,change: float) -> void:
	prefs.levels[key]=clampf(roundf(float(prefs.levels[key])+change),MIN_DB,MAX_DB)

static func nudge_all(prefs,index: int,change: float) -> void:
	for key in group_keys(index):nudge(prefs,key,change)

static func toggle_mute(prefs,key: String) -> void:
	prefs.muted[key]=not prefs.muted.get(key,false)

## Mutes a whole group, or restores it when all of it is already muted.
static func toggle_mute_all(prefs,index: int) -> void:
	var keys:=group_keys(index)
	var silent: bool=keys.all(func(key):return prefs.muted.get(key,false))
	for key in keys:prefs.muted[key]=not silent

static func reset(prefs,key: String) -> void:
	prefs.levels[key]=0.0;prefs.muted[key]=false

static func reset_all(prefs,index: int) -> void:
	for key in group_keys(index):reset(prefs,key)

static func preset_id(prefs) -> String:
	return "reference" if prefs.reference else "quiet" if prefs.quiet else "headphones" if prefs.headphones else "speakers"

## Seconds until a held direction repeats: slow at first, then running.
static func repeat_interval(held: float) -> float:
	return .35 if held<=0.0 else clampf(.13-.07*(held-.35),.03,.13)

# --- In a journey -----------------------------------------------------------
## Opens the mixer over the journey: paused and full, or live and small, as it was last used.
static func show(game,_page: String="open",_focus: int=0) -> void:
	game.controller.remember_overlay_entry("audio")
	game.dispatcher.set_open(false)
	var panel=game.hud.sound_mix
	panel.setup(game.audio_options,game)
	game.hud.show_modal("sound_mix")
	set_live(game,live_wanted)

## The live preview: the journey runs on with the AI driving and the mixer shrinks to a
## corner, so that every change is heard as it is made (the user, 9 December 2026).
static func set_live(game,on: bool) -> void:
	live_wanted=on
	if on and game.player_tied and game.train!=null and not game.train.automatic:
		game.train.automatic=true;_handed_over=true
	game._set_paused(not on)
	game.hud.sound_mix_live(on)

static func back(game) -> void:
	var panel=game.hud.sound_mix
	panel.flush()
	if panel.live:
		game.hud.show_modal("")
		if _handed_over:game.hud.toast("The AI is driving your train · A, or hold X on a controller, takes over")
	else:game.controller.menu_back("audio")
	_handed_over=false

static func action(game,_command: String) -> void:
	show(game)
