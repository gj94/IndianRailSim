extends RefCounted
## The sound mixer: master volume and the seven sounds of the game (the user's mix,
## 2 December 2026), each with its own page to set its level or mute it; below them the
## detail sounds of 7 December 2026 (audio_preferences.gd DETAILS), each the same; then the
## weather sounds of 8 December 2026 (audio_preferences.gd WEATHER, game/weather_audio.gd).
const NAMES:={"master":"Master volume","traction":"Traction (motors & cooling fans)","rolling":"Rolling roar",
	"impacts":"Clacks (rail joints)","squeal":"Curve screech","wind":"Wind","brake_air":"Brake hiss","horn":"Horn",
	"brake_squeal":"Brake squeal","flange":"Flange squeal at points","points":"Points clatter","flats":"Wheel flats","buffers":"Buffer clank",
	"rain":"Rain","rain_roof":"Rain on roofs & glass","thunder":"Thunder","gusts":"Wind gusts","wipers":"Wipers","spray":"Wet wheels & spray","night":"Frogs & crickets"}
## The order on the mixer page.
const ORDER := ["traction","rolling","impacts","squeal","wind","brake_air","horn"]
## The detail sounds, listed after the seven.
const DETAIL_ORDER := ["brake_squeal","flange","points","flats","buffers"]
## The weather sounds, listed after the details.
const WEATHER_ORDER := ["rain","rain_roof","thunder","gusts","wipers","spray","night"]
const RAIL := ["rolling","impacts","squeal"]
const DETAILS := {
	"brake_squeal":"Brake blocks screeching in the last few km/h of a stop: loud on ICF coaches (blocks on the wheel treads), soft on LHB disc brakes, almost none on Vande Bharat, which stops on its motors.",
	"flange":"Wheel flanges screeching against the switch rails on the diverging road of points. Curve screech still sets the screech on plain curves.",
	"points":"The second hit as each wheel drops from the wing rail onto the crossing nose, and the check rail's rub on the diverging road. The clacks control sets the points' other hits.",
	"flats":"A thump once a wheel turn from the few coaches running with a flat on a wheel; it grows with speed.",
	"buffers":"Buffers and screw couplings knocking as the slack runs in under braking and out when starting, on ICF rakes; a softer knock on LHB couplers.",
	"master":"Overall output. The other controls adjust the sounds of the game independently.",
	"traction":"The locomotive's or motor coach's electric motors under power or braking, with their cooling fans.",
	"rolling":"The continuous roar and hiss of the wheels on the rails. Does not change the clacks or the curve screech.",
	"impacts":"The clack of each axle over a rail joint or through points. Volume only; timing and pitch stay physical.",
	"squeal":"Wheel and flange screech on curves. Does not change the rolling roar or the clacks.",
	"wind":"The air around your own train: strongest in head-out and exposed views and in an open gangway.",
	"brake_air":"The hiss of the brakes being released, coach by coach, before a train moves off.",
	"horn":"Your horn and the horns of other trains nearby.",
	"rain":"Rain falling around you: its hiss, and drops on leaves, ballast, roads and puddles. Heard muffled through the cab and coach shells, plainly at an open window and head out.",
	"rain_roof":"Rain drumming on a platform shed's sheets and pouring off its edge, on the cab roof and the windscreen (more at speed), and pattering on a coach roof.",
	"thunder":"Thunder after each lightning flash, arriving at the speed of sound: a crack and a rolling rumble close by, a long low roll far away.",
	"gusts":"The storm's wind and its gusts in the trees: loudest head out and on platforms, a muffled buffeting inside.",
	"wipers":"The cab's wipers: the motor, the blade's swish, the rubber squeaking on a drying screen, the thunk as they park.",
	"spray":"Wheels hissing on wet rail, spray thrown up at speed in heavy rain, and the wash of a passing train.",
	"night":"The frogs and crickets of a monsoon night in the paddies and trees by the line, on wet ground: loudest in the open, quieter in a downpour and at stations."}

static func parent(key: String) -> String:
	return "open"

static func level_text(prefs,key: String) -> String:
	return "MUTED · %+.0f dB" % prefs.levels[key] if prefs.muted.get(key,false) else "%+.0f dB" % prefs.levels[key]
static func show(game,page: String="open",focus: int=0) -> void:
	game.controller.remember_overlay_entry("audio")
	game._set_paused(true);game.dispatcher.set_open(false)
	var prefs=game.audio_options
	var options:=[["Back","pad_return:audio"]]
	var title:="SOUND MIXER"
	var body:="Adjust each sound independently. Saved for this PC; resume to hear the mix.\n0 dB is the approved standard level. Mute keeps your chosen level for later."
	if prefs.reference:body+="\nAPPROVED REFERENCE is active: gameplay layer controls are bypassed. Select Speakers or Headphones to tune the full mix."
	if page in NAMES:
		title=NAMES[page].to_upper()
		body=DETAILS[page]+"\n\nCurrent level: "+level_text(prefs,page)+"\nAdjust in 2 dB steps; use Mute for complete silence. Resume to listen."
		if prefs.reference:body+="\nReference mode bypasses gameplay layers. Return to the mixer and select a gameplay preset first."
		if page in RAIL:body+="\nThe [ / ] track-group boost also affects rolling, clacks and screech on your current train: %+.0f dB." % linear_to_db(game.audio.track_level)
		options=[["Back","audio:open"],
			["Quieter −2 dB","audio:level:"+page+":-2"],["Louder +2 dB","audio:level:"+page+":2"],
			["Unmute" if prefs.muted.get(page,false) else "Mute this layer","audio:mute:"+page],
			["Restore standard level","audio:reset:"+page]]
		if page in RAIL:options.append(["Reset current train's track-group boost","audio:track_reset:"+page])
		if page=="impacts":options.append(["Second axle / clang balance…","audio:balance"])
	elif page=="balance":
		title="SECOND AXLE / CLANG BALANCE"
		body="Current train: %+.0f dB relative to the first axle.\nChanges the second strike's prominence without changing axle spacing or pitch." % game.audio.clang_balance_db
		options=[["Back to clacks","audio:layer:impacts"],["Second axle quieter −1 dB","audio:balance_level:-1"],["Second axle louder +1 dB","audio:balance_level:1"],["Restore approved balance","audio:balance_reset"]]
	else:
		options.append(["Master volume · "+level_text(prefs,"master"),"audio:layer:master"])
		for key in ORDER:options.append([NAMES[key]+" · "+level_text(prefs,key),"audio:layer:"+key])
		for key in DETAIL_ORDER+WEATHER_ORDER:options.append([NAMES[key]+" · "+level_text(prefs,key),"audio:layer:"+key])
		options.append_array([["Preset · Speakers (reset mix)","audio:preset:speakers"],["Preset · Headphones (reset mix)","audio:preset:headphones"],
			["Preset · Quiet / night (reset mix)","audio:preset:quiet"],["Preset · Approved track reference","audio:preset:reference"],
			["Headphone direction cues: "+("ON" if prefs.headphones else "OFF"),"audio:toggle:headphones"],
			["Reduced dynamic range: "+("ON" if prefs.quiet else "OFF"),"audio:toggle:quiet"]])
	game.save_load.show(title,body,options)
	game.hud.save_menu.back_action=options[0][1]
	if focus<game.hud._buttons.get_child_count():game.hud._buttons.get_child(focus).grab_focus()
static func action(game,command: String) -> void:
	var parts:=command.split(":");var prefs=game.audio_options
	var focus:=0;var page:="open"
	var control=game.get_viewport().gui_get_focus_owner()
	if control!=null and control.get_parent()==game.hud._buttons:focus=control.get_index()
	match parts[1]:
		"open","levels":show(game,"open");return
		"balance":show(game,"balance");return
		"layer":show(game,parts[2]);return
		"group":show(game,"open");return
		"preset":prefs.preset(parts[2])
		"level":prefs.levels[parts[2]]=clampf(prefs.levels[parts[2]]+float(parts[3]),-60,6);page=parts[2]
		"mute":prefs.muted[parts[2]]=not prefs.muted.get(parts[2],false);page=parts[2]
		"reset":prefs.levels[parts[2]]=0.0;prefs.muted[parts[2]]=false;page=parts[2]
		"toggle":prefs.set(parts[2],not prefs.get(parts[2]))
		"track_reset":game.audio.track_level=1.0;page=parts[2] if parts.size()>2 else "open"
		"balance_level":game.audio.adjust_clang_balance(float(parts[2]));page="balance"
		"balance_reset":game.audio.clang_balance_db=0.0;page="balance"
	prefs.apply();prefs.save()
	for sound in game.train_audio.values():sound.refresh_mix()
	show(game,page,focus)
