extends RefCounted
## The cab eye page inside a journey (pause menu → Train & camera → Cab eye position): moves
## where you sit in this class of cab, two centimetres a press, kept for every train of the
## class (game/cab_view_preferences.gd).
const Prefs := preload("res://game/cab_view_preferences.gd")
const MOVES := [["Higher", "y", 1], ["Lower", "y", -1], ["Left", "x", -1], ["Right", "x", 1], ["Forward, towards the windscreen", "z", 1], ["Back", "z", -1]]

## The model key of the cab you drive from, "" when the train has none the game can move.
static func model_of(game) -> String:
	var view = game.get("tv")
	if view == null or not ("formation" in view) or not ("cars" in view) or view.cars.is_empty() or game.get("train") == null: return ""
	var i: int = view.cars.size() - 1 if game.train.cab_end == 2 else 0
	if i >= view.formation.size(): return ""
	return str(view.formation[i].get("model", ""))

static func show(game, focus: int = 0) -> void:
	game._set_paused(true); game.dispatcher.set_open(false)
	var model := model_of(game)
	var options := [["Back", "controller_actions"]]
	var body := ""
	if model.is_empty():
		body = "This train's cab view cannot be moved."
	else:
		var now := Prefs.offset(model)
		for move in MOVES:
			var at: float = now[["x", "y", "z"].find(move[1])]
			var end: bool = at * float(move[2]) >= Prefs.LIMIT - .0005
			options.append([str(move[0]) + (" · at the limit" if end else " · 2 cm"), "cabview:nudge:%s:%d" % [move[1], move[2]]])
		options.append(["Reset to the model's own seat", "cabview:reset"])
		body = "Where your eye sits in this class of cab (%s). It is kept for every train of the class, up to %d cm each way.\n" % [model, roundi(Prefs.LIMIT * 100.0)]
		body += "Now: " + Prefs.words(now) + "."
	game.save_load.show("CAB EYE POSITION", body, options)
	game.hud.save_menu.back_action = "controller_actions"
	if focus < game.hud._buttons.get_child_count(): game.hud._buttons.get_child(focus).grab_focus()

static func action(game, command: String) -> void:
	var parts := command.split(":")
	var focus := 0
	var control = game.get_viewport().gui_get_focus_owner()
	if control != null and control.get_parent() == game.hud._buttons: focus = control.get_index()
	var model := model_of(game)
	var result := OK
	match parts[1]:
		"nudge": result = Prefs.nudge(model, parts[2], float(parts[3]))
		"reset": result = Prefs.reset(model)
	show(game, focus)
	if result != OK: game.hud.toast("The cab eye position could not be saved; it applies until you quit", true)
