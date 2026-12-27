extends RefCounted
## What goes wrong, shown and answered (docs/disruptions/screens.md): the facts for the driver, the
## desk and the passengers from the base alone and from what a kind offers; the card, the desk's
## page and the node that joins them to the game. The whole game scene:
## tools/check_disruption_screens.gd; the journey report: tests/test_disruption_report.gd.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Screens := preload("res://game/disruption_screens.gd")
const Choice := preload("res://game/disruption_choice.gd")
const Hud := preload("res://game/hud.gd")

## States whatever its place says.
class Told extends "res://disruptions/kind.gd":
	func id() -> String: return "screens_told"
	func title() -> String: return "Something told"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		for effect in run.place.effects:
			for key in run.place.effects[effect]: run._state(effect, key, run.place.effects[effect][key])
		run.tell(["passengers"], "We are waiting for a moment.", str(run.place.get("train", "")))
		if not run.place.get("unseen", false): run.tell(["driver", "desk"], "It has happened.", str(run.place.get("train", "")))

## A fault with things to try, a question for the desk and an order of the desk's own.
class Offering extends "res://disruptions/kind.gd":
	func id() -> String: return "screens_offering"
	func title() -> String: return "Made-up fault"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		run.data.tried = []
		run.stand(run.place.train, "a made-up fault", true)
		run.ask("spare", "T2" if run.place.train != "T2" else "T3", "May a spare part be sent?", 300.0)
	func shows(_run) -> String: return "A red lamp is lit."
	func offers(run) -> Array:
		return [{id = "push", text = "Push the button", seconds = 40.0, stand = false}, {id = "walk", text = "Walk along the train", seconds = 300.0, stand = true}].filter(func(o): return o.id not in run.data.tried)
	func attempt(run, action: String) -> Dictionary:
		run.data.tried.append(action)
		if action == "push": run.lift("standing"); run.tell(["driver"], "The lamp is out. Go on.", run.place.train, "clear"); run.finish()
		return {ok = true, reason = ""}
	func desk_offers(run) -> Array: return [] if run.data.has("fitter") else [{id = "fitter", text = "Send a fitter"}]
	func desk_do(run, action: String) -> Dictionary: run.data[action] = true; return {ok = true, reason = ""}
	func choices(_run, _request: Dictionary) -> Dictionary: return {yes = "Send it", no = "Keep it"}

func _init() -> void:
	Registry.add(Told.new()); Registry.add(Offering.new())
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: Registry.remove("screens_told"); Registry.remove("screens_offering")

func _run(w: RailWorld, seconds: float) -> void:
	for i in roundi(seconds * 10): w.step(.1)

func _with(kind: String, place: Dictionary, minutes: float = 30.0) -> RailWorld:
	var w := Trial.small_line()
	var made := Disruptions.choose(w, {mode = "one", kind = kind, place = place, minutes = minutes})
	assert(made.ok, made.reason)
	return w

# --- The driver ---------------------------------------------------------------------------------

func test_a_failed_signal_from_far_off_to_normal_speed_again():
	var w := _with("signal_held", {signal_id = "MRT-HE", where = "at a place"})
	var id := ""
	var states := []
	for second in 1500:
		_run(w, 1)
		if id.is_empty():
			for t: Train in w.active_trains():
				if w.next_signal(t).get("id", "") == "MRT-HE" and not Facts.driver(w, t.id).is_empty(): id = t.id
			if id.is_empty(): continue
		var rows := Facts.driver(w, id)
		if rows.is_empty():
			if "caution" in states: break
			continue
		var row: Dictionary = rows[0]
		if row.key != "signal": return "not about the signal: " + str(row)
		if states.is_empty() or states[-1] != row.state: states.append(row.state)
		match str(row.state):
			"ahead":
				if row.kmh != 0 or row.metres <= 0.0 or not row.answers.is_empty(): return "far off: " + str(row)
			"waiting":
				if row.answers.size() != 1 or row.answers[0].text != "Ask control": return "nothing to ask: " + str(row)
				if not Facts.answer(w, row.answers[0].id).ok: return "the answer was refused"
				if Facts.answer(w, row.answers[0].id).ok: return "answered twice"
			"caution":
				if row.kmh != 15 or row.metres <= 0.0 or row.where_to != "more": return "caution: " + str(row)
	if id.is_empty(): return "no train met the signal"
	return true if states[0] == "ahead" and "waiting" in states and states.find("caution") > states.find("waiting") and Facts.driver(w, id).is_empty() else str(states)

func test_a_lowered_limit_is_told_ahead_and_until_the_last_coach_is_off():
	var w := Trial.small_line()
	_run(w, 5)
	var t: Train = w.trains.T1
	var ahead: Array = preload("res://disruptions/places.gd").way_ahead(w, t, 6000.0).filter(func(r): return r.signal_id.is_empty())
	var edge: String = ahead[1].edge
	Disruptions.choose(w, {mode = "one", kind = "screens_told", place = {effects = {edge_speed = {edge: 30.0 / 3.6}}}, minutes = 100.0})
	_run(w, 1.5)
	var row: Dictionary = Facts.driver(w, "T1")[0]
	if row.key != "limit" or row.state != "ahead" or row.kmh != 30: return "ahead: " + str(row)
	var on := []
	for second in 2400:
		_run(w, 1)
		var rows := Facts.driver(w, "T1").filter(func(r): return r.key == "limit")
		if rows.is_empty():
			if not on.is_empty(): break
			continue
		if rows[0].state == "on": on.append(rows[0].metres)
		if on.size() > 1 and on[-1] > on[-2] + .1: return "the distance left grew: " + str(on.slice(-3))
	if on.is_empty(): return "never on it"
	if t.path.any(func(p): return p.edge == edge): return "the card went with a coach still on it"
	return true if on[-1] < 12.0 and on[0] > w.graph.edges[edge].length * .9 else "from %s to %s" % [on[0], on[-1]]

func test_a_fault_offers_what_its_kind_offers():
	var w := _with("screens_offering", {train = "T1"})
	_run(w, 3)
	var row: Dictionary = Facts.driver(w, "T1")[0]
	if row.title != "Made-up fault" or row.text != "A red lamp is lit." or row.answers.size() != 2 or row.tone != "fault": return str(row)
	if not Facts.driver(w, "T4").is_empty(): return "another driver is told"
	var done := Facts.answer(w, row.answers[0].id)
	_run(w, 2)
	return true if done.ok and done.said == "You tried: push the button" and Facts.driver(w, "T1").is_empty() and not Facts.answer(w, row.answers[0].id).ok else str(done)

## Something may go on before anybody has noticed: nobody is told on a screen either.
func test_what_nobody_has_noticed_is_not_shown():
	var w := _with("screens_told", {train = "T1", unseen = true, effects = {}})
	_run(w, 2)
	if not Facts.driver(w, "T1").is_empty() or not Facts.desk(w).is_empty(): return "shown before anybody knew"
	w.disruptions.runs[0].tell(["driver"], "Somebody has pulled the chain.", "T1")
	if Facts.driver(w, "T1").size() != 1 or not Facts.desk(w).is_empty(): return "the driver knows, the desk not yet"
	w.disruptions.runs[0].tell(["desk"], "T1 stands: the chain was pulled.", "T1")
	return Facts.desk(w).size() == 1

# --- The desk ----------------------------------------------------------------------------------------

func test_the_desk_sees_where_since_when_and_whom_it_holds():
	var w := _with("screens_offering", {train = "T1", where = "at a place"})
	_run(w, 3)
	var rows := Facts.desk(w); var asks := Facts.requests(w)
	if rows.size() != 1 or asks.size() != 1: return "%s %s" % [rows, asks]
	if rows[0].where != "at a place" or rows[0].holds != ["T1"] or rows[0].offers.size() != 1 or rows[0].until >= 0.0: return str(rows[0])
	if asks[0].yes != "Send it" or asks[0].no != "Keep it" or not asks[0].otherwise.contains("If nobody answers"): return str(asks[0])
	if not Facts.answer(w, rows[0].offers[0].id).ok or not Facts.desk(w)[0].offers.is_empty(): return "the desk's order did nothing"
	# Somebody at a platform hears of the trains he waits for, and of no other.
	if Facts.platform(w, ["T1"]).size() != 1 or not Facts.platform(w, ["T5"]).is_empty(): return "platform: " + str(Facts.platform(w, ["T1"]))
	return true if Facts.answer(w, "no:%d" % asks[0].number).ok and Facts.requests(w).is_empty() else "the question stands"

func test_a_train_waiting_at_a_failed_signal_is_held_by_it():
	var w := _with("signal_held", {signal_id = "MRT-HE", where = "at a place"})
	for second in 900:
		_run(w, 1)
		var asks := Facts.requests(w)
		if asks.is_empty(): continue
		var row: Dictionary = Facts.desk(w)[0]
		if asks[0].train not in row.holds or row.signals != ["MRT-HE"] or row.edges.is_empty(): return str(row)
		if not Facts.answer(w, "no:%d" % asks[0].number).ok: return "no answer taken"
		var said := Facts.driver(w, asks[0].train)
		return true if said[0].state == "refused" else str(said)
	return "nobody asked"

func test_the_desks_page_keeps_the_focus_and_answers():
	var w := _with("screens_offering", {train = "T1"})
	_run(w, 3)
	var board = preload("res://game/disruption_board.gd").new()
	Engine.get_main_loop().root.add_child(board)
	var heard := []
	board.answered.connect(func(id): heard.append(id))
	board.refresh(Facts.desk(w), Facts.requests(w), w.clock_seconds())
	board.focus_on("no:1")
	var before: Array = board.buttons().map(func(b): return b.get_meta("action"))
	w.disruptions.runs[0].stage = "looked at" # what it says changes: the focus stays
	board.refresh(Facts.desk(w), Facts.requests(w), w.clock_seconds())
	var focused: String = board._focused()
	board.buttons()[1].pressed.emit()
	board.refresh(Facts.desk(w), [], w.clock_seconds()) # nothing to answer: what the desk can do is the first thing in hand
	board.focus_on()
	if board._focused() != "order:1:fitter": board.queue_free(); return "in hand first: " + board._focused()
	var order: Array = board._wrongs.get_child(0).get_child(0).get_children().map(func(c): return "button" if not c.find_children("*", "Button", true, false).is_empty() else str(c.text) if c is Label else "?")
	if order.find("button", 1) != 2: board.queue_free(); return "the button is not under the times: %s" % [order]
	board.queue_free()
	return true if focused == "no:1" and heard == ["no:1"] and before == ["yes:1", "no:1", "map:1", "order:1:fitter"] else "%s %s %s" % [focused, heard, before]

# --- Joined to the game -------------------------------------------------------------------------------

class Desk extends RefCounted:
	var _root := Control.new()
	var _confirm := Control.new()
	var _tabs := TabContainer.new()
	var _map := Control.new()
	func _init() -> void: _root.visible = false
class Cam extends RefCounted:
	var mode := 1
class Pad extends RefCounted:
	var controller_mode := false
class Game extends Node:
	var world: RailWorld
	var train: Train
	var hud
	var dispatcher := Desk.new()
	var time_skip = null
	var walker = null
	var on_foot = null
	var cam := Cam.new()
	var controller := Pad.new()
	var journey_tools := {}
	var paused := false
	var player_tied := true
	var riding := false
	var _resume := {}
	func own_train_id() -> String: return train.id if player_tied else ""
	func _passenger_seated() -> bool: return riding

func _game(w: RailWorld, id: String = "T1") -> Game:
	var game := Game.new()
	game.world = w; game.train = w.trains[id]
	game.hud = Hud.new(); game.add_child(game.hud)
	Engine.get_main_loop().root.add_child(game)
	var screens := Screens.new(); screens.game = game
	game.journey_tools.trouble = screens
	game.add_child(screens)
	screens._begin()
	return game

func _close(game: Game) -> void:
	for part in [game.dispatcher._root, game.dispatcher._confirm, game.dispatcher._tabs, game.dispatcher._map]: part.free()
	game.free()

func _key(code: int) -> InputEventKey:
	var event := InputEventKey.new(); event.physical_keycode = code; event.pressed = true
	return event

func test_with_nothing_chosen_there_is_nothing():
	Choice.remember("none")
	var game := _game(Trial.small_line())
	var screens = game.journey_tools.trouble
	var before: int = game.hud.get_child_count()
	screens._unhandled_key_input(_key(KEY_Y))
	var nothing: bool = game.world.disruptions == null and not screens.is_processing() and not screens.is_processing_unhandled_key_input() and screens.card == null and screens.board == null and screens.marks == null and not screens.press()
	# Chosen in the middle of the journey, it wakes; taken back, it sleeps.
	Disruptions.choose(game.world, {mode = "few", seed = 1}); screens.wake()
	var awake: bool = screens.is_processing()
	Disruptions.choose(game.world, {mode = "none"}); screens.refresh()
	var asleep: bool = not screens.is_processing()
	var same: bool = game.hud.get_child_count() == before
	_close(game)
	return true if nothing and awake and asleep and same else "%s %s %s %s" % [nothing, awake, asleep, same]

func test_the_choice_is_remembered_and_a_new_journey_takes_it():
	if Choice.chosen("user://no-such.cfg") != "none": return "not none at first"
	Choice.remember("bad")
	var fresh := _game(Trial.small_line())
	var took: bool = fresh.world.disruptions != null and fresh.world.disruptions.mode == "bad"
	_close(fresh)
	# A saved journey keeps what it was begun with.
	var game := Game.new(); game.world = Trial.small_line(); game.train = game.world.trains.T1; game._resume = {session = {}}
	game.hud = Hud.new(); game.add_child(game.hud)
	Engine.get_main_loop().root.add_child(game)
	var screens := Screens.new(); screens.game = game; game.add_child(screens); screens._begin()
	var kept: bool = game.world.disruptions == null
	_close(game)
	Choice.remember("none")
	return true if took and kept and Choice.chosen() == "none" else "%s %s" % [took, kept]

func test_y_answers_folds_and_puts_away():
	var w := _with("screens_told", {train = "T1", effects = {train_speed = {T1 = 10.0}}})
	var game := _game(w); var screens = game.journey_tools.trouble
	_run(w, 2); screens.refresh()
	if not screens.card.visible or screens.rows[0].kmh != 36: _close(game); return "no card: " + str(screens.rows)
	var tall: float = screens.card.size.y
	screens._unhandled_key_input(_key(KEY_Y))
	var low: float = screens.card.size.y
	screens._unhandled_key_input(_key(KEY_Y))
	var again: float = screens.card.size.y
	# On the controller A is the doors' at a stop, and the card's with R3 held.
	game.controller.controller_mode = true; game.train.automatic = false
	var at_stop: bool = game.train.timetable.at_stop and not screens.press() and screens.press(true)
	game.hud.modal = "pause"; screens.refresh()
	var under_menu: bool = not screens.card.visible
	game.hud.modal = ""; screens.refresh()
	var back: bool = screens.card.visible
	w.disruptions.runs[0].tell(["driver"], "It is mended.", "T1", "clear"); w.disruptions.runs[0].finish()
	_run(w, 2); screens.refresh()
	var told: bool = screens.card.visible and screens._notice.get("tone", "") == "clear"
	screens._process(Screens.TOLD + 1.0)
	var quiet: bool = not screens.card.visible
	_close(game)
	return true if low < tall and again == tall and at_stop and under_menu and back and told and quiet else "%s" % [[tall, low, again, at_stop, under_menu, back, told, quiet]]

func test_passengers_hear_the_words_for_them():
	var w := _with("screens_told", {train = "T1", effects = {train_speed = {T1 = 10.0}}})
	var game := _game(w); var screens = game.journey_tools.trouble
	game.riding = true; screens.refresh()
	_run(w, 2); screens.refresh()
	var said: Dictionary = screens._notice.duplicate()
	var shown: bool = screens.card.visible and screens.rows.is_empty()
	_close(game)
	return true if shown and said.lines == ["We are waiting for a moment."] else str(said)
