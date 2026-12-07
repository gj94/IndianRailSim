extends RefCounted
const Prefs:=preload("res://game/audio_preferences.gd")
const Menu:=preload("res://game/audio_menu.gd")

func test_existing_settings_keep_their_levels_and_old_layers_are_ignored():
	var path:="user://test-audio-migration.cfg"
	var config:=ConfigFile.new()
	config.set_value("levels","traction",-8.0);config.set_value("levels","wind",-4.0)
	config.set_value("levels","rattles",2.0);config.set_value("levels","ambience",-10.0)
	config.save(path)
	var prefs:=Prefs.new(path)
	var ok: bool=prefs.levels.traction==-8 and prefs.levels.horn==-8 and prefs.levels.wind==-4 and prefs.levels.brake_air==-10
	ok=ok and not prefs.levels.has("rattles") and not prefs.levels.has("fans") and not prefs.levels.has("passing_air")
	prefs.levels.wind=4;prefs.muted.horn=true;prefs.save(path)
	var loaded:=Prefs.new(path)
	ok=ok and loaded.levels.wind==4 and loaded.levels.traction==-8 and loaded.muted.horn and not loaded.muted.wind
	DirAccess.remove_absolute(path);Prefs.new()
	return ok

func test_the_mix_is_exactly_seven_sounds_and_master():
	var keys:=Prefs.LAYERS.keys();keys.sort()
	var want:=["master","traction","rolling","impacts","squeal","wind","brake_air","horn"];want.sort()
	if keys!=want:return "Mixer layers %s" % [keys]
	var order:=Menu.ORDER.duplicate();order.append("master");order.sort()
	if order!=want:return "Mixer page does not list every sound"
	for key in Prefs.LAYERS:
		if not Menu.NAMES.has(key) or not Menu.DETAILS.has(key):return "Unexplained sound "+key
		if Menu.parent(key)!="open":return "Back from %s should return to the mixer" % key
	return true

func test_muting_joint_clacks_leaves_rolling_wind_and_squeal_independent():
	var prefs:=Prefs.new("user://test-nonexistent-audio.cfg")
	prefs.muted.impacts=true;prefs.levels.wind=-6;prefs.levels.rolling=4;prefs.apply()
	var ok:=AudioServer.is_bus_mute(AudioServer.get_bus_index("RailImpacts"))
	for bus in ["RailRolling","RailSqueal","TrainWind","TrainBrakeAir","Traction","TrainHorn"]:
		ok=ok and not AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))
	ok=ok and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("TrainWind"))==-6 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("RailRolling"))==4
	Prefs.new();return ok

func test_invalid_levels_cannot_poison_the_native_mixer():
	var path:="user://test-audio-invalid.cfg";var config:=ConfigFile.new()
	config.set_value("levels","wind",NAN);config.set_value("levels","horn","loud");config.set_value("levels","rolling",999)
	config.save(path)
	var prefs:=Prefs.new(path)
	var ok: bool=prefs.levels.wind==0 and prefs.levels.horn==0 and prefs.levels.rolling==6
	DirAccess.remove_absolute(path);Prefs.new();return ok
