extends RefCounted
## What the player sees of the protection (game/cab_desk.gd), with the game's own HUD and a
## stand-in for the rest: the equipment is in the railway, the panel shows and hides, K and the
## controller's A acknowledge, the setting is on the Assists page.
const Book := preload("res://tests/test_journey_book.gd")
const Line := preload("res://tests/cab_line.gd")
const Desk := preload("res://game/cab_desk.gd")
const Hud := preload("res://game/hud.gd")

func _open(l: Line) -> Dictionary:
	var game := Book.Game.new()
	game.world = l.w; game.train = l.t
	game.hud = Hud.new(); game.add_child(game.hud)
	var desk := Desk.new(); desk.game = game
	game.journey_tools.cab = desk
	Engine.get_main_loop().root.add_child(game)
	game.add_child(desk)
	desk.equipment.level = "standard"
	l.kit = desk.equipment
	return {game = game, desk = desk}

func test_the_warning_is_shown_and_acknowledged():
	var l := Line.new("memu3")
	l.w.cab = null
	var o := _open(l)
	var said = _shown(l, o.game, o.desk)
	o.game.dispatcher._root.free(); o.game.free()
	return said

func _shown(l: Line, game, desk):
	if l.w.cab != desk.equipment: return "the equipment is not in the railway"
	desk._process(.02)
	if desk.panel != null: return "a panel with nothing to say"
	l.t.controller = 0.0; l.step(); l.t.speed = 20.0
	for i in 9000:
		l.step()
		if not l.t.cab.warn.is_empty(): break
	desk._process(.02)
	if desk.panel == null or not desk.panel.visible or not desk._title.text.contains("RED") or not desk._key.visible or desk._sounding != "warn": return "the warning is not shown"
	# Not over a menu; and K there does nothing.
	game.hud.modal = "pause"; desk._process(.02)
	if desk.panel.visible or desk.acknowledge(): return "over the menu"
	game.hud.modal = ""; desk._process(.02)
	var key := InputEventKey.new(); key.physical_keycode = KEY_K; key.pressed = true
	desk._unhandled_input(key)
	if not l.t.cab.warn.is_empty(): return "K did not acknowledge"
	desk._process(.02)
	if desk.panel.visible or desk._sounding != "": return "still shown"
	if desk.acknowledge(): return "acknowledged nothing: A must open the doors then"
	# Every state it can show has words for the player.
	l.t.speed = 25.0; l.t.cab.near = true; desk._process(.02)
	if desk._title.text != "BRAKE NOW": return desk._title.text
	l.t.cab.near = false; l.t.cab.penalty = {kind = "speed", sid = "sa"}; desk._process(.02)
	if desk._title.text != "PROTECTION BRAKE" or desk._key.visible: return desk._title.text
	l.t.emergency = true; l.t.cab.tripped = true; l.t.cab.why = "Signal sa ahead is red."; desk._process(.02)
	if desk._title.text != "EMERGENCY BRAKE" or desk._sounding != "stop": return desk._title.text
	l.t.cab.incident = {sid = "sa", passed = ["sa"], stage = "waiting", wait = 170.0, blocked = 0.0, line = []}; l.t.speed = 0.0; desk._process(.02)
	if not desk._line.text.contains("3 min") or desk._sounding != "": return desk._line.text
	return true

func test_the_setting_has_words_for_every_level():
	const Kit := preload("res://game/cab_protection.gd")
	for level in Kit.LEVELS:
		if not Kit.LEVEL_NAMES.has(level) or not Kit.LEVEL_HELP.has(level) or not Kit.CONTROL_WAIT.has(level): return level
	return true if preload("res://game/assists_menu.gd")._protection("strict").ends_with("Strict") else "the row"
