extends RefCounted
## Home uses the same preference files and labels as the in-journey menus.
const Controller:=preload("res://game/controller_preferences.gd")
const Audio:=preload("res://game/audio_menu.gd")
const Style:=preload("res://game/menu_theme.gd")
var controller_path:=Controller.FILE
var audio_path:="user://audio.cfg"
var sound
## The sound mixer's screen while its page is open.
var mixer
var controls: Dictionary={}

func build(home,page: String) -> void:
	mixer=null
	if page=="controller":
		controls=Controller.read_settings(controller_path)
		home.settings_title.text="Controller preferences"
		_note(home,"These preferences also apply while driving, walking and looking around. Your control layout stays the same.")
		for entry in [["deadzone","Stick deadzone","%.0f%%" % (controls.deadzone*100),"Increase if the camera moves with your sticks centred."],
			["sensitivity","Look sensitivity","%.2f×" % controls.sensitivity,"How quickly the right stick turns your view."],
			["invert","Invert vertical look","On" if controls.invert_y else "Off","Reverse up and down when looking with the right stick."],
			["vibration","Vibration","Off" if controls.vibration==0 else "%.0f%%" % (controls.vibration*100),"Strength of controller vibration."]]:
			home._setting(entry[1]+" · "+entry[2],func():_controller_change(home,entry[0],entry[1])).tooltip_text=entry[3]
			_note(home,entry[3])
		home._setting("Restore controller defaults",func():_controller_change(home,"defaults","Restore"))
		return
	if sound==null or sound.settings_path!=audio_path:sound=preload("res://game/audio_preferences.gd").new(audio_path)
	# One screen for the whole mix (game/sound_mix_panel.gd, docs/sound-mixer.md).
	home.settings_title.text="Sound mixer"
	home.settings_status.text="Saved as you change it; your mix follows you into every journey.  B / Esc back"
	mixer=preload("res://game/sound_mix_panel.gd").new()
	mixer.embedded=true
	mixer.fill(home.option_list.get_parent(),62)
	mixer.setup(sound)
	mixer.saved.connect(func(result: int):
		home.preference_result(result)
		if result==OK:home.settings_status.text="Saved; your mix follows you into every journey.  B / Esc back")
	mixer.back_requested.connect(func():home.back())
	home.option_list.add_child(mixer)

func _controller_change(home,key: String,focus: String) -> void:
	Controller.cycle(controls,key)
	var result:=Controller.write_settings(controls,controller_path)
	# Failed writes must not be presented as saved or silently discarded.
	if result==OK:home.show_settings("controller");home.focus_setting(focus)
	home.preference_result(result)

func _note(home,text: String) -> void:
	var label:=Style.label(home.option_list,text,15,Style.MUTED);label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

static func parent(page: String) -> Dictionary:
	if page=="controller":return {page="",focus="Controller preferences"}
	return {page="",focus="Sound mixer"}
