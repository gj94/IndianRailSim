extends RefCounted
const ROOT := "res://assets/sounds/journey/"
const SoundLoop := preload("res://game/sound_loop.gd")
## The bank's loops (fans, rush, wake) are blended at their start with their own last 2,400
## frames (tools/audio-source/journey-sounds.mjs): the first of those is the start again. Looped
## to the very end they play 50 ms twice and step at the join. (rail-hiss, unused, is cut already.)
const OVERLAP := 2400
static var waves := {}
static func wave(name: String, loop: bool=false) -> AudioStreamWAV:
	var key:=name+str(loop)
	if not waves.has(key):
		var sound: AudioStreamWAV=load(ROOT+name+".wav").duplicate()
		if loop:SoundLoop.over(sound,OVERLAP)
		waves[key]=sound
	return waves[key]
static func filtered_bus(owner: Object, suffix: String, destination: String) -> Dictionary:
	var Watch:=preload("res://game/hang_watchdog.gd");Watch.mark("mixer: add bus "+suffix);var began:=Time.get_ticks_usec()
	var made:=_filtered_bus(owner,suffix,destination)
	Watch.slow("mixer: add bus "+suffix,(Time.get_ticks_usec()-began)*.001);Watch.mark("idle")
	return made
static func _filtered_bus(owner: Object, suffix: String, destination: String) -> Dictionary:
	var name:="Journey%s-%s" % [owner.get_instance_id(),suffix]
	var index:=preload("res://game/audio_preferences.gd").bus(name,destination)
	var filter:=AudioEffectLowPassFilter.new();filter.cutoff_hz=18000;filter.db=AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(index,filter)
	return {name=name,filter=filter}
static func remove_bus(bus: Dictionary) -> void:
	var Watch:=preload("res://game/hang_watchdog.gd");Watch.mark("mixer: remove bus");var began:=Time.get_ticks_usec()
	_remove_bus(bus)
	Watch.slow("mixer: remove bus",(Time.get_ticks_usec()-began)*.001);Watch.mark("idle")
static func _remove_bus(bus: Dictionary) -> void:
	if bus.is_empty():return
	var index:=AudioServer.get_bus_index(bus.name)
	if index>=0:AudioServer.remove_bus(index)
## A dormant train's bus: its effects bypassed, so a reverb does not run on silence.
static func bypass(bus_name: String, on: bool) -> void:
	var index:=AudioServer.get_bus_index(bus_name)
	if index>=0 and AudioServer.is_bus_bypassing_effects(index)!=on:AudioServer.set_bus_bypass_effects(index,on)
