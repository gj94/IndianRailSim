extends RefCounted
## The Assists page inside a journey (pause menu → Assists): presets and every aid,
## changed live. Home → Settings → Assists shows the same list (game/launch_home.gd).
const Assists := preload("res://game/assists.gd")
const Cab := preload("res://game/cab_desk.gd")

static func _protection(level: String) -> String:
	return "Signals · Train protection: " + Cab.Protection.LEVEL_NAMES[level]

static func show(game, focus: int = 0) -> void:
	game.controller.remember_overlay_entry("assists")
	game._set_paused(true); game.dispatcher.set_open(false)
	var options := [["Back", "pad_return:assists"]]
	for preset in Assists.PRESETS:
		options.append(["Preset · " + preset + (" · selected" if Assists.preset_name() == preset else ""), "assists:preset:" + preset])
	var cab = Cab.of(game)
	if cab != null: options.append([_protection(cab.equipment.level), "assists:protection"])
	for row in Assists.LIST:
		options.append([str(row[1]) + " · " + str(row[2]) + ": " + ("ON" if Assists.on(row[0]) else "OFF"), "assists:toggle:" + str(row[0])])
	var body := "Driving aids and notices on the HUD; each changes at once and is saved for this PC.\n"
	body += "Realistic: speed, the limit and the distance to its next change, the next signal's distance and the line-ahead card. "
	body += "Everything else (the next signal's colour, the reason you are held, the proceed chime, gradient, platform side, whole train on the platform, key hints) is yours to add.\n"
	body += "Current: " + Assists.preset_name()
	if cab != null: body += "\nTrain protection, for the train you drive yourself: " + Cab.Protection.LEVEL_HELP[cab.equipment.level]
	game.save_load.show("ASSISTS", body, options)
	game.hud.save_menu.back_action = "pad_return:assists"
	if focus < game.hud._buttons.get_child_count(): game.hud._buttons.get_child(focus).grab_focus()

static func action(game, command: String) -> void:
	var parts := command.split(":")
	var focus := 0
	var control = game.get_viewport().gui_get_focus_owner()
	if control != null and control.get_parent() == game.hud._buttons: focus = control.get_index()
	var result := OK
	match parts[1]:
		"toggle": result = Assists.toggle(parts[2])
		"preset": result = Assists.apply_preset(parts[2])
		"protection": result = Cab.of(game).cycle()
	show(game, focus)
	if result != OK: game.hud.toast("Assists could not be saved; they apply until you quit", true)
