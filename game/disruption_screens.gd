extends Node
## Shows the player what goes wrong on the railway and takes the answers (docs/disruptions/screens.md):
## the driver's card, a page on the dispatcher's desk with marks on its map, and what passengers
## and people on a platform are told. A child of the journey tools (game/journey_tools.gd), as the
## journey book is, so nothing in main.gd is needed. It also gives a new journey the disruptions the
## player chose, or the chaos chosen with the service (docs/chaos-screens.md). On a railway without
## any it does not process, draws nothing and has made nothing.
##
## The railway is touched by one thread at a time and steps only while the frame is drawn
## (main.gd), so _process and input may read it and answer.
const Choice := preload("res://game/disruption_choice.gd")
const Chaos := preload("res://game/disruption_chaos.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Account := preload("res://game/disruption_account.gd")
const Card := preload("res://game/disruption_card.gd")
const Board := preload("res://game/disruption_board.gd")
const Marks := preload("res://game/disruption_marks.gd")
const Look := preload("res://game/menu_theme.gd")
const KEY := KEY_Y
const PAD := "A"
const REFRESH := .25
const TOLD := 25.0       # seconds a plain notice stays
const FRESH := 120.0     # railway seconds after which a notice nobody saw is not shown any more (a skip)
const TAB := "Wrong now"
const TABS_HIGH := 270.0

var game
var card: Card
var board: Board
var marks: Marks
var covered := false       # the view was made ready behind the loading screen (for checks)
var rows: Array = []        # Facts.driver() as last shown
var _seen := ""             # the state of the first row the player has seen (the card is folded)
var _notice := {}           # {head, lines, tone, left: seconds}
var _seq := 0
var _met := {}              # the disruptions this driver has had on his card
var _of := ""               # the train or place `_seq` counts for
var _wait := 0.0
var _platform_wait := 0.0
var _platform_lines: Array = []
var _tabs_low := 0.0
var _saved := false         # the railway came from a save, and keeps what it was begun with
var _asking := 0

static func of(owner):
	var tools = owner.get("journey_tools")
	return tools.get("trouble") if tools != null else null

func _ready() -> void:
	set_process(false); set_process_unhandled_key_input(false)
	if game == null: return
	var resumed = game.get("_resume")
	_saved = resumed is Dictionary and not resumed.is_empty()
	if game.get("hud") != null and game.hud.has_signal("action_requested"): game.hud.action_requested.connect(action)
	_begin.call_deferred() # when main.gd has set the journey up, before its first step

func _begin() -> void:
	if not is_inside_tree() or game.get("world") == null: return
	var tree := get_tree()
	var book = game.journey_tools.get("book") if game.get("journey_tools") != null else null
	var drive = book.get("drive") if book != null else null # a short drive brings its own, or none
	var level := Chaos.taken(tree, Chaos.META, "off")
	var now := Chaos.taken(tree, Chaos.NOW)
	if not _saved and drive == null and not tree.get_meta("benchmark", false) and game.world.disruptions == null:
		if level != "off": # with chaos, "Things that go wrong" does not run beside it
			var begun := Chaos.begin(game.world, level, _service(), not now.is_empty())
			if not begun.ok: game.hud.toast("Your route stays clear: " + begun.reason, true)
		else:
			var begun := Choice.begin(game.world, Choice.chosen())
			if not begun.ok: game.hud.toast("Nothing will go wrong today: " + begun.reason, true)
	if Chaos.of(game.world) != null:
		if not now.is_empty():
			var put := Chaos.put(game.world, game.train.id, now)
			print("CHAOS ", now, ": ", str(put.reason) if not put.ok else "ahead of " + game.train.id)
			if not put.ok: game.hud.toast(put.reason, true)
		_prepare_view()
	wake()

func _service() -> String:
	var chosen := str(game.get("_prepared_id")) if game.get("_prepared_id") != null else ""
	return chosen if game.world.trains.has(chosen) else str(game.train.id)

## What will be seen of it is made and drawn once now, behind the loading screen: this runs in the frame
## the journey was set up in, for a new one and a loaded one alike, and the screen lifts only when the
## scenery is in and the player's camera has drawn a few frames behind it (game/loading_curtain.gd).
func _prepare_view() -> void:
	var view = game.wv.get("chaos_view") if game.get("wv") != null else null
	if view == null or not view.has_method("prepare"): return
	var began := Time.get_ticks_usec()
	covered = game.wv.get("loading") == true
	view.prepare()
	preload("res://game/journey_load_log.gd").mark("chaos made ready in %.0f ms, the loading screen %s" % [(Time.get_ticks_usec() - began) * .001, "up" if covered else "NOT up"])

## Look again whether there is anything to show. Whoever chooses disruptions for a railway that is
## running calls this.
func wake() -> void:
	var on: bool = game != null and game.get("world") != null and game.world.disruptions != null
	set_process(on); set_process_unhandled_key_input(on)
	_wait = 0.0; _seen = ""; _notice = {}
	if on:
		Facts.sources() # read now, not in the first frame that needs them
		_seq = game.world.disruptions.feed.said
		return
	rows = []
	if card != null: card.clear()
	if marks != null: marks.show_rows([])
	if board != null: _desk_tab(false)
	_dispatch_button(0)

func _process(delta: float) -> void:
	if game.time_skip != null and game.time_skip.running(): return
	if not game.paused and not _notice.is_empty():
		_notice.left -= delta
		if _notice.left <= 0.0: _notice = {}
	_wait -= delta
	if _wait > 0.0: return
	_wait = REFRESH
	refresh()

func refresh() -> void:
	var w: RailWorld = game.world
	if w == null or w.disruptions == null: wake(); return
	if game.dispatcher._root.visible: _desk(w)
	elif marks != null: marks.show_rows([])
	_asking = w.disruptions.authority.open().size()
	_dispatch_button(_asking)
	_place_card()
	if game.hud.modal != "" or game.hud.desk_open or game.hud.clean_view or game.dispatcher._root.visible:
		if card != null: card.hide(); card._shown = ""
		return
	if game.player_tied == false: _on_foot(w)
	elif _riding(): _aboard(w)
	else: _driving(w)

## In a coach, not at the controls.
func _riding() -> bool:
	return game._passenger_seated() or game.cam.mode == 2 or (game.walker != null and game.walker.active)

# --- The driver ------------------------------------------------------------------------------------

func _driving(w: RailWorld) -> void:
	var id: String = game.train.id
	_listen("driver " + id)
	rows = Facts.driver(w, id)
	for row in rows: _met[int(row.run)] = true
	# What was said and is not on the card: that something is over, or a word with nothing to do for it.
	for said: Dictionary in w.disruptions.feed.since(_seq, "driver", id):
		_seq = said.seq
		# What is said to every driver is for those who have met it.
		if said.train.is_empty() and not _met.has(said.run) or w.clock_seconds() - said.clock > FRESH: continue
		if said.level != "clear" and Facts.on_his_card(w, said.run, id): continue
		if said.level == "clear" or not rows.any(func(r): return r.run == said.run and said.run > 0): _tell("Control", [said.text], "clear" if said.level == "clear" else "info")
	if rows.is_empty():
		_seen = ""
		_show_notice()
		return
	if not _notice.is_empty() and _notice.tone == "clear" and rows[0].rank > 5: _show_notice(); return
	if _notice.get("tone", "") == "info": _notice = {} # what there is to do comes first
	var key := _key(rows[0].answers.is_empty())
	_card().show_rows(rows, _mark(rows[0]) == _seen, key)

## What chaos has put on his way, for the card of the line ahead, once he knows of it: {text, metres, stop},
## or {}. From the rows of his own card, so that the two always say the same.
func on_the_line() -> Dictionary:
	if Chaos.of(game.world) == null or not game.player_tied or _riding(): return {}
	for row: Dictionary in rows:
		var run = game.world.disruptions.run(row.run)
		if run == null or not Chaos.ours(run): continue
		var metres: float = row.metres if row.where_to == "to it" else -1.0
		# Points and cattle are at one place: the row tells the way to a platform, a signal, or where he has to stand before them.
		if run.kind().id() in ["chaos_points", "chaos_cattle"]: metres = Facts.metres_to(game.world, run, game.train)
		if metres <= 0.0: continue
		return {text = run.kind().title(), metres = metres, stop = rows.any(func(r): return r.run == row.run and (r.kmh == 0 or r.tone == "stop"))}
	return {}

## The first row as it stands; when this changes a folded card opens again.
static func _mark(row: Dictionary) -> String: return "%s|%s|%s|%s" % [row.key, row.state, row.kmh, row.answers.map(func(a): return a.id)]

## What answers the card now: a key on the keyboard, A on the controller; at a stop A is the doors',
## and then R3 with A.
func _key(_only_seen: bool) -> String:
	if game.get("controller") == null or not game.controller.controller_mode: return "Y"
	return PAD if _a_is_free() else "R3 + A"

func _a_is_free() -> bool:
	var t: Train = game.train
	if t.automatic: return true
	return t.timetable == null or not t.timetable.at_stop

func _tell(head: String, lines: Array, tone: String) -> void:
	_notice = {head = head, lines = lines, tone = tone, left = TOLD}

func _show_notice() -> void:
	if _notice.is_empty():
		if card != null: card.clear()
	else: _card().show_words(_notice.head, _notice.lines, _notice.tone, _key(true) if _notice.tone in ["info", "clear"] and game.player_tied != false else "")

## The words since the last look belong to one listener; another train's are not read back to him.
func _listen(who: String) -> void:
	_seq = mini(_seq, game.world.disruptions.feed.said) # an earlier moment, after a skip taken back
	if _of == who: return
	if not _of.is_empty(): _seq = game.world.disruptions.feed.said
	_of = who; _notice = {}; _seen = ""; _met = {}

# --- Passengers, and people on a platform -------------------------------------------------------------

func _aboard(w: RailWorld) -> void:
	rows = []
	_listen("aboard " + game.train.id)
	for said: Dictionary in Facts.aboard(w, game.train.id, _seq):
		_seq = said.seq
		if w.clock_seconds() - said.clock <= FRESH: _tell("On board", [said.text], "clear" if said.level == "clear" else "info")
	_show_notice()

func _on_foot(w: RailWorld) -> void:
	rows = []
	_platform_wait -= REFRESH
	if _platform_wait <= 0.0:
		_platform_wait = 2.0
		var info: Dictionary = game.on_foot.info if game.get("on_foot") != null else {}
		var lines := Facts.platform(w, info.get("rows", []).map(func(r): return r.id), str(info.get("code", ""))) if info.get("on_platform", false) else []
		if lines != _platform_lines:
			_platform_lines = lines
			_tell("Information", lines, "info")
	if _platform_lines.is_empty(): _notice = {}
	_show_notice()

# --- The card's place ------------------------------------------------------------------------------------

func _card() -> Card:
	if card == null:
		card = Card.new(); card.name = "DisruptionCard"
		game.hud.add_child(card)
		# Under every menu page, which the HUD draws in this node.
		if game.hud.get("_shade") != null: game.hud.move_child(card, game.hud._shade.get_index())
		_place_card()
	return card

## At the left, under whatever stands there: the driver's strip, the dispatcher's notice or the
## event history, or on foot the platform's panel.
func _place_card() -> void:
	if card == null: return
	var under := 16.0
	for name in ["_strip", "_notice_panel", "_log", "_platform_panel"]:
		var panel = game.hud.get(name)
		if panel is Control and panel.is_visible_in_tree(): under = maxf(under, panel.position.y + panel.size.y + 8.0)
	card.position = Vector2(16.0, under)

## The toolbar's Dispatch button says when somebody waits for an answer there.
func _dispatch_button(asking: int) -> void:
	var bar = game.hud.get("_toolbar")
	if bar == null: return
	for button in bar.get_children():
		if button.get_meta("action", "") != "dispatch" or not button.has_meta("name_label"): continue
		var text := "Dispatch" if asking == 0 else "Dispatch · %d to answer" % asking
		var label: Label = button.get_meta("name_label")
		if label.text == text: return
		label.text = text
		button.custom_minimum_size.x = label.get_parent().get_combined_minimum_size().x + 30.0

# --- Answers ------------------------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.shift_pressed: return
	if game.time_skip != null and game.time_skip.running() or game.hud.modal != "": return
	if game.dispatcher._root.visible:
		if game.dispatcher._confirm.visible or event.physical_keycode not in [KEY_Y, KEY_N]: return
		var asks := Facts.requests(game.world).filter(func(r): return r.yours)
		if asks.is_empty(): return
		answer("%s:%d" % ["yes" if event.physical_keycode == KEY_Y else "no", asks[0].number])
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY and press(): get_viewport().set_input_as_handled()

## Y, or A on the controller. False when the card has nothing to answer or to put away, so that the
## button does what it otherwise would. `chord`: with R3 held, A is the card's at a stop too.
func press(chord: bool = false) -> bool:
	if not is_processing() or game.paused or card == null or not card.visible: return false
	if not chord and game.get("controller") != null and game.controller.controller_mode:
		if not _a_is_free() or _riding() or _warned(): return false
	if rows.is_empty() or (not _notice.is_empty() and _notice.tone == "clear"):
		if _notice.is_empty() or game.player_tied == false: return false
		_notice = {}
	elif rows[0].answers.size() == 1: answer(rows[0].answers[0].id)
	elif rows[0].answers.size() > 1: open()
	else: _seen = "" if _seen == _mark(rows[0]) else _mark(rows[0])
	refresh()
	return true

## A warning of the cab's protection is acknowledged with A before anything else (next/gw-brakes).
func _warned() -> bool:
	var cab = game.journey_tools.get("cab") if game.get("journey_tools") != null else null
	var shown = cab.get("_shown") if cab != null else null
	return shown is Dictionary and shown.get("ack", false)

func answer(id: String) -> Dictionary:
	var number := int(id.get_slice(":", 1))
	var run_number := number
	if id.get_slice(":", 0) in ["ask", "yes", "no"]:
		for r: Dictionary in game.world.disruptions.authority.requests:
			if r.number == number: run_number = r.run if r.train == game.own_train_id() else 0
	var done := Facts.answer(game.world, id)
	if not done.ok: game.hud.toast(str(done.reason))
	elif not str(done.get("said", "")).is_empty() and run_number > 0:
		var book = game.journey_tools.get("book")
		if book != null and book.records.has(game.own_train_id()): Account.note(book.records[game.own_train_id()], game.world, run_number, done.said)
	_wait = 0.0
	return done

## The answers when there are more than one: a page like the game's other lists, with the railway
## paused while the driver reads.
func open() -> void:
	if rows.is_empty(): return
	var row: Dictionary = rows[0]
	var options := []
	for a: Dictionary in row.answers:
		var note := str(a.get("note", ""))
		options.append([a.text + ("  ·  " + note if not note.is_empty() else ""), "trouble:do:" + a.id])
	options.append(["Back to the train", "resume"])
	game._set_paused(true)
	game.save_load.show(str(row.title).to_upper(), "%s\n\n%s\n%s" % [row.text, row.now, row.next], options)
	game.hud.save_menu.back_action = "resume"
	var buttons: Array = game.hud._buttons.get_children()
	for i in row.answers.size(): buttons[i].disabled = not row.answers[i].get("enabled", true)
	game.hud._body.custom_minimum_size.y = 260.0 # the whole of it is to be read before choosing
	game.hud.focus_first(); refresh()

## The driver has sounded his horn (game/main.gd: H, and B on the controller): cattle on the line ahead
## go sooner, and the journey report knows that he did.
func whistled() -> void:
	var w: RailWorld = game.world
	if w == null or w.disruptions == null or game.time_skip != null and game.time_skip.running(): return
	preload("res://disruptions/lineside.gd").whistled(w, game.train.id)
	var book = game.journey_tools.get("book")
	if book != null and book.records.has(game.train.id): Account.whistled(book.records[game.train.id], w, game.train)

## The choice in the pause menu's Settings. A journey with chaos has one thing to choose: to end it.
func show_choice() -> void:
	game.controller.remember_overlay_entry("trouble")
	game._set_paused(true); game.dispatcher.set_open(false)
	var level := Chaos.level_of(game.world)
	if level != "off":
		game.save_load.show(Chaos.journey_words(level).to_upper(), Chaos.JOURNEY,
			[["Leave it as it is", "pad_return:trouble"], ["End the chaos", "trouble:end"]])
		game.hud.save_menu.back_action = "pad_return:trouble"
		game.hud.focus_first()
		return
	var now: String = game.world.disruptions.mode if game.world.disruptions != null else "none"
	var options := []
	for mode in Choice.ORDER: options.append([Choice.words(mode) + (" · now" if mode == now else "") + "  —  " + Choice.HELP[mode], "trouble:choose:" + mode])
	options.append(["Back", "pad_return:trouble"])
	game.save_load.show(Choice.TITLE.to_upper(), Choice.MORE + "\nA change counts from now on, and for your next journeys.", options)
	game.hud.save_menu.back_action = "pad_return:trouble"
	game.hud.focus_first()

## The HUD's choices (`action_requested`).
func action(command: String) -> void:
	if not command.begins_with("trouble:"): return
	var parts := command.split(":", true, 2)
	match parts[1]:
		"open": show_choice()
		"end":
			var book = game.journey_tools.get("book")
			var own: String = game.own_train_id()
			if book != null and book.records.has(own): Account.keep(book.records[own], game.world, true)
			var done := Chaos.end(game.world)
			wake(); show_choice()
			game.hud.toast("The line is clear: nothing more is put in your way on this journey" if done.ok else str(done.reason), not done.ok)
		"choose":
			var result := Choice.remember(parts[2])
			var done := Choice.change(game.world, parts[2])
			wake(); show_choice()
			game.hud.toast(str(done.reason) if not done.ok else (Choice.words(parts[2]) + " from now on" if parts[2] != "none" else "Nothing goes wrong any more") + ("" if result == OK else ". It could not be kept for your next journey"), not done.ok or result != OK)
		"do":
			game.hud.show_modal(""); game._set_paused(false)
			answer(parts[2]); refresh()

# --- The desk ---------------------------------------------------------------------------------------------------

func _desk(w: RailWorld) -> void:
	var wrongs := Facts.desk(w)
	var asks := Facts.requests(w)
	var mine := asks.filter(func(r): return r.yours).size()
	if board == null:
		if wrongs.is_empty() and asks.is_empty(): return
		board = Board.new(); board.name = TAB
		board.answered.connect(func(id): answer(id); _desk(game.world))
		board.shown_on_map.connect(_show_place)
		game.dispatcher._tabs.add_child(board)
		game.dispatcher._tabs.set_tab_hidden(game.dispatcher._tabs.get_tab_idx_from_control(board), true)
		marks = Marks.new(game.dispatcher._map)
		game.dispatcher._map.add_child(marks)
		_tabs_low = game.dispatcher._tabs.custom_minimum_size.y
	board.refresh(wrongs, asks, w.clock_seconds())
	marks.show_rows(wrongs)
	var something := not wrongs.is_empty() or not asks.is_empty()
	var tabs: TabContainer = game.dispatcher._tabs
	var index := tabs.get_tab_idx_from_control(board)
	tabs.set_tab_title(index, TAB + (" (%d)" % wrongs.size() if not wrongs.is_empty() else "") + (" · %d to answer" % mine if mine > 0 else ""))
	if something and tabs.is_tab_hidden(index): # the page comes up by itself once, and not again after the player leaves it
		_desk_tab(true); tabs.current_tab = index
	elif not something and tabs.current_tab != index: _desk_tab(false)
	tabs.custom_minimum_size.y = TABS_HIGH if tabs.current_tab == index else _tabs_low

func _desk_tab(on: bool) -> void:
	var tabs: TabContainer = game.dispatcher._tabs
	var index := tabs.get_tab_idx_from_control(board)
	if not on and tabs.current_tab == index: tabs.current_tab = 0
	tabs.set_tab_hidden(index, not on)
	if not on: tabs.custom_minimum_size.y = _tabs_low

func _show_place(row: Dictionary) -> void:
	game.dispatcher.show_timetable(false)
	Marks.centre(game.dispatcher._map, row)
	marks.queue_redraw()
