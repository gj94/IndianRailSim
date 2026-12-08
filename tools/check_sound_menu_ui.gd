extends SceneTree
## The sound mixer over a bare HUD, with no journey loaded: full, then the live preview
## (docs/sound-mixer.md). Windowed, it saves pictures to .local/sound-menu/.
const Menu:=preload("res://game/audio_menu.gd")
var failures:=0
var checks:=0

class Controller extends RefCounted:
	var backs:=[]
	func remember_overlay_entry(_name: String) -> void:pass
	func menu_back(page: String="") -> void:backs.append(page)
class Dispatcher extends RefCounted:
	func set_open(_value: bool) -> void:pass
class Rake extends RefCounted:
	var automatic:=false
class Harness extends Node:
	var hud
	var controller:=Controller.new()
	var dispatcher:=Dispatcher.new()
	var train:=Rake.new()
	var player_tied:=true
	var paused:=false
	var audio_options=preload("res://game/audio_preferences.gd").new("user://menu-test-absent.cfg")
	var audio=preload("res://game/platform_audio.gd").new()
	var train_audio:={}
	func _set_paused(value: bool) -> void:paused=value

func _initialize() -> void:call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures+=1;printerr(label)
func shot(name: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.local/sound-menu/"+name+".png")
func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.local/sound-menu"))
	root.size=Vector2i(1600,900)
	var game:=Harness.new();root.add_child(game)
	game.hud=preload("res://game/hud.gd").new();game.add_child(game.hud)
	game.hud.clean_view=true
	Menu.live_wanted=false
	Menu.show(game)
	await process_frame;await process_frame
	var mixer=game.hud.sound_mix
	check(game.hud.modal=="sound_mix" and mixer.is_visible_in_tree() and game.paused,"The mixer opens full and paused")
	check(root.gui_get_focus_owner()==mixer,"The mixer has the keys")
	await shot("full")
	for index in Menu.GROUPS.size():
		mixer.show_group(index);await process_frame
		check(not mixer._rows.is_empty() and not mixer._hits.is_empty(),"Group %s is drawn" % Menu.GROUPS[index].name)
		await shot("group-"+Menu.GROUPS[index].id)
	mixer.pad_button(JOY_BUTTON_BACK);await process_frame;await process_frame
	check(mixer.live and not game.paused and game.train.automatic,"The live preview runs under the AI")
	check(mixer.size==mixer.LIVE_SIZE and mixer.get_rect().end.x<=root.size.x and mixer.get_rect().end.y<=root.size.y,"The live preview keeps to a corner")
	await shot("live")
	Menu.back(game);await process_frame
	check(game.hud.modal.is_empty() and not game.paused,"Back from the live preview is the running journey")
	Menu.live_wanted=false
	game.audio.free();game.queue_free();await process_frame
	preload("res://game/audio_preferences.gd").new()
	print("Sound menu: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
