extends RefCounted
## Your train's automatic horn (Sound mixer, the user, 7 December 2026): when the AI drives your
## train it sounds the horn at departures and whistle boards; turned off, your train stays quiet
## while every other train keeps its horn, and the H key always sounds.
const EngineAudio := preload("res://game/engine_audio.gd")
const Prefs := preload("res://game/audio_preferences.gd")

class HornGame extends RefCounted:
	var train
	var audio_options

func test_own_train_auto_horn_can_be_turned_off():
	var path := "user://test_own_horn.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var prefs = Prefs.new(path)
	if not prefs.own_auto_horn: return "On by default"
	var sound: Node = EngineAudio.new()
	var mine := Train.new("MINE", 20.0)
	var other := Train.new("OTHER", 20.0)
	var game := HornGame.new(); game.train = mine; game.audio_options = prefs
	sound.game = game
	sound.train = mine
	var on_mine: bool = sound._own_horn_off()
	prefs.own_auto_horn = false
	var off_mine: bool = sound._own_horn_off()
	sound.train = other
	var off_other: bool = sound._own_horn_off()
	sound.free()
	if on_mine: return "Silenced while the setting is on"
	if not off_mine: return "Your train's automatic horn still sounds with the setting off"
	if off_other: return "Another train lost its horn"
	prefs.save()
	if Prefs.new(path).own_auto_horn: return "The setting is not kept"
	# Both places that sound the AI's horn ask for it.
	for file in ["res://game/engine_audio.gd", "res://game/traffic_presentation.gd"]:
		if not "own_auto_horn" in FileAccess.get_file_as_string(file): return file + " ignores the setting"
	return true
