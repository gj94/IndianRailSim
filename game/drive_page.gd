extends Control
## The page of short drives on Home (docs/disruptions/drives.md): the day's list on the left by
## kind, the chosen one's goal on the right, and its start. The list comes from
## persistence/short_drives.gd and the results from the logbook, both read on a thread; a
## drive's railway is loaded on a thread too, and Esc / B gives it up.
##
## Keyboard and controller: Up / Down the drives, Left / Right (or LB / RB) the kind, Enter / A
## start, Esc / B back.
const Look := preload("res://game/menu_theme.gd")
const Views := preload("res://game/drive_views.gd")
const Goals := preload("res://game/drive_goals.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Drives := preload("res://persistence/short_drives.gd")
const Finder := preload("res://persistence/drive_finder.gd")
const Days := preload("res://persistence/operating_days.gd")
const Logbook := preload("res://persistence/logbook.gd")
const SIDE := 520.0

signal closed

var logbook := Logbook.new()
var list: Array = []                 # the day's drives
var results := {}                    # Drives.key -> best result so far
var kind := ""                       # "" all
var starting := {}                   # the drive being loaded
var rows: VBoxContainer
var _kinds: HBoxContainer
var _side: VBoxContainer
var _scroll: ScrollContainer
var _status: Label
var _busy: PanelContainer
var _busy_words: Label
var _worker: Thread
var _reading := false                # the worker reads the list (else it prepares a drive)
var _cancelled := false
var _clock := -1.0
var _wanted := ""                    # a drive to start once the list is read
var _chosen := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Look.theme(); mouse_filter = MOUSE_FILTER_STOP
	_build()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Look.INK)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: queue_redraw()

func _build() -> void:
	var margin := MarginContainer.new(); add_child(margin); margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 28)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 12); margin.add_child(column)
	Look.kicker(column, "Twenty to forty-five minutes of the real day")
	var title := Look.label(column, "Short drives", 34); title.add_theme_font_override("font", Look.font(600))
	_kinds = HBoxContainer.new(); _kinds.add_theme_constant_override("separation", 6)
	var strip := ScrollContainer.new(); strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER; strip.custom_minimum_size.y = 36; strip.add_child(_kinds); column.add_child(strip)
	var body := HBoxContainer.new(); body.size_flags_vertical = SIZE_EXPAND_FILL; body.add_theme_constant_override("separation", 32); column.add_child(body)
	_scroll = ScrollContainer.new(); _scroll.size_flags_horizontal = SIZE_EXPAND_FILL; _scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; _scroll.follow_focus = true; body.add_child(_scroll)
	rows = VBoxContainer.new(); rows.size_flags_horizontal = SIZE_EXPAND_FILL; rows.add_theme_constant_override("separation", 6)
	var room := MarginContainer.new(); room.size_flags_horizontal = SIZE_EXPAND_FILL; _scroll.add_child(room); room.add_child(rows) # for the ring round the chosen row
	for side in ["left", "top", "right", "bottom"]: room.add_theme_constant_override("margin_" + side, 4)
	var beside := ScrollContainer.new(); beside.custom_minimum_size.x = SIDE; beside.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; body.add_child(beside)
	_side = VBoxContainer.new(); _side.size_flags_horizontal = SIZE_EXPAND_FILL; _side.add_theme_constant_override("separation", 12); beside.add_child(_side)
	_status = Look.label(column, "", Look.SMALL, Look.GOLD); _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _status.hide()
	Look.divider(column)
	var hints := HBoxContainer.new(); hints.add_theme_constant_override("separation", 8); column.add_child(hints)
	for hint in [["A", "Enter", "Start"], ["B", "Esc", "Back"], ["LB / RB", "← →", "Kind"]]:
		Look.keycap(hints, hint[0]); Look.keycap(hints, hint[1]); Look.label(hints, hint[2] + "      ", Look.SMALL, Look.MUTED)
	_busy = PanelContainer.new(); add_child(_busy); _busy.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_busy.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var behind := Control.new(); behind.mouse_filter = MOUSE_FILTER_IGNORE; _busy.add_child(behind)
	preload("res://game/loading_screen.gd").backdrop(behind)
	var inner := MarginContainer.new(); _busy.add_child(inner)
	for side in ["left", "right"]: inner.add_theme_constant_override("margin_" + side, 64)
	for side in ["top", "bottom"]: inner.add_theme_constant_override("margin_" + side, 48)
	var words := VBoxContainer.new(); words.alignment = BoxContainer.ALIGNMENT_END; words.add_theme_constant_override("separation", 12); inner.add_child(words)
	Look.kicker(words, "Short drive   /   Preparing your train")
	_busy_words = Views.wrapped(words, "", 26); _busy_words.add_theme_font_override("font", Look.font(600))
	var cancel := Button.new(); cancel.text = "Cancel / B"; Look.button(cancel); cancel.custom_minimum_size.x = 260; cancel.size_flags_horizontal = SIZE_SHRINK_BEGIN
	cancel.pressed.connect(back); words.add_child(cancel); _busy.set_meta("cancel", cancel)
	_busy.hide()

# --- Opening ------------------------------------------------------------------------------------

## The front page Home stands on (game/launch.gd), or null: a tool, a test.
func _front() -> Node:
	var front: Node = get_parent().get_parent() if get_parent() != null else null
	return front if front != null and "starting" in front and "timetable_id" in front else null

func day() -> Dictionary:
	var front := _front()
	return Days.definition(str(front.timetable_id) if front != null else str(get_tree().get_meta("timetable_id", "round_the_clock")))

## Shows the list; `start`: the id of a drive to begin at once.
func open(start: String = "") -> void:
	_wanted = start
	if busy(): return
	if not list.is_empty(): show_list(list, results); _start_wanted(); return
	_say("Reading the day's short drives…")
	_worker = Thread.new(); _reading = true
	var of := day()
	if _worker.start(func(): return {found = Drives.load_list(of), rows = logbook.entries().rows}) != OK:
		_worker = null; _say("The list of short drives could not be read.")

func _start_wanted() -> void:
	var id := _wanted; _wanted = ""
	if id.is_empty(): return
	_chosen = id; focus_chosen()
	for drive: Dictionary in list:
		if drive.id == id: begin(drive); return

func busy() -> bool:
	return _worker != null

func _say(text: String) -> void:
	_status.text = text; _status.visible = not text.is_empty()

func _process(_delta: float) -> void:
	if _worker == null: return
	if _worker.is_alive():
		if not _reading and _clock >= 0.0 and not _cancelled: _busy_words.text = _loading_words() + "\nThe railway runs on to your train's time · " + Goals.hhmm(_clock)
		return
	var result: Dictionary = _worker.wait_to_finish(); _worker = null
	if _reading:
		_reading = false; _say("")
		if not result.found.ok: _say(result.found.reason)
		show_list(result.found.drives, Drives.results(result.rows))
		_start_wanted()
		return
	if _cancelled or not result.ok:
		_busy.hide(); starting = {}
		_say("" if _cancelled else str(result.reason)); focus_chosen()
		return
	enter(result)

# --- The list -----------------------------------------------------------------------------------------

func kinds() -> Array:
	var there := [""]
	for id: String in [Finder.Troubles.KIND] + Finder.KINDS.keys():
		if list.any(func(d): return d.kind == id): there.append(id)
	return there

func show_list(drives: Array, done: Dictionary) -> void:
	list = drives; results = done
	if kind not in kinds(): kind = ""
	for child in _kinds.get_children(): _kinds.remove_child(child); child.queue_free()
	for id: String in kinds():
		var b := Button.new(); b.text = "All %d" % list.size() if id.is_empty() else Finder.kind_name(id); b.toggle_mode = true; b.button_pressed = id == kind
		b.focus_mode = FOCUS_NONE; b.add_theme_font_size_override("font_size", Look.SMALL); b.custom_minimum_size.y = 32
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var box: StyleBox = theme.get_stylebox(state, "Button").duplicate(); box.set_content_margin_all(6); box.content_margin_left = 11; box.content_margin_right = 11
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(choose_kind.bind(id)); b.set_meta("kind", id); _kinds.add_child(b)
	for child in rows.get_children(): rows.remove_child(child); child.queue_free()
	for drive: Dictionary in list:
		if kind.is_empty() or drive.kind == kind: _row(drive)
	if rows.get_child_count() == 0:
		for child in _side.get_children(): _side.remove_child(child); child.queue_free()
		Views.wrapped(_side, "No short drives were found in this day.", Look.LEAD)
		return
	var buttons := rows.get_children()
	for i in buttons.size():
		var above: NodePath = buttons[posmod(i - 1, buttons.size())].get_path(); var below: NodePath = buttons[(i + 1) % buttons.size()].get_path()
		buttons[i].focus_neighbor_top = above; buttons[i].focus_previous = above; buttons[i].focus_neighbor_bottom = below; buttons[i].focus_next = below
	focus_chosen()

func _row(drive: Dictionary) -> void:
	var best: Dictionary = results.get(Drives.key(drive), {})
	var b := Button.new(); Look.button(b, 58); b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.set_meta("id", drive.id); b.tooltip_text = "%s, %s" % [drive.service, drive.train]
	b.pressed.connect(begin.bind(drive))
	b.focus_entered.connect(func(): _chosen = drive.id; _details(drive))
	b.mouse_entered.connect(func(): _details(drive))
	rows.add_child(b)
	var line := HBoxContainer.new(); line.mouse_filter = MOUSE_FILTER_IGNORE; line.add_theme_constant_override("separation", 16); b.add_child(line)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT); line.offset_left = 16; line.offset_right = -16
	var mark := ColorRect.new(); mark.color = Views.colour(int(best.rank)) if not best.is_empty() else Look.LINE
	mark.custom_minimum_size = Vector2(4, 32); mark.size_flags_vertical = SIZE_SHRINK_CENTER; mark.mouse_filter = MOUSE_FILTER_IGNORE; line.add_child(mark)
	var words := VBoxContainer.new(); words.mouse_filter = MOUSE_FILTER_IGNORE; words.size_flags_horizontal = SIZE_EXPAND_FILL; words.size_flags_vertical = SIZE_SHRINK_CENTER; words.add_theme_constant_override("separation", 1); line.add_child(words)
	var name := Look.label(words, drive.title, Look.BODY + 1); name.add_theme_font_override("font", Look.font(500)); name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var under := Look.label(words, "%s to %s  ·  %s" % [drive.from, drive.to, Views.stock_name(drive.stock)], Look.SMALL, Look.MUTED); under.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var right := VBoxContainer.new(); right.mouse_filter = MOUSE_FILTER_IGNORE; right.custom_minimum_size.x = 130; right.size_flags_vertical = SIZE_SHRINK_CENTER; right.add_theme_constant_override("separation", 1); line.add_child(right)
	var when := Look.label(right, "%s  ·  %d min" % [Goals.hhmm(drive.clock), int(drive.minutes)], Look.SMALL + 1); when.add_theme_font_override("font", Look.figures(500)); when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var state := Look.label(right, "Not driven yet" if best.is_empty() else ("Done" if best.done else "Tried"), Look.SMALL, Views.colour(int(best.rank)) if not best.is_empty() else Look.FAINT); state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _details(drive: Dictionary) -> void:
	for child in _side.get_children(): _side.remove_child(child); child.queue_free()
	var card := PanelContainer.new(); card.size_flags_horizontal = SIZE_EXPAND_FILL; card.add_theme_stylebox_override("panel", Look.box(Look.SURFACE, 20)); _side.add_child(card)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 12); card.add_child(column)
	Look.kicker(column, "%s  ·  %d minutes%s" % [Finder.kind_name(drive.kind), int(drive.minutes), "" if drive.disruption.is_empty() else " and what the trouble costs"])
	Views.brief(column, drive)
	var best: Dictionary = results.get(Drives.key(drive), {})
	if not best.is_empty():
		Look.divider(column)
		Look.kicker(column, "Your best", Look.MUTED)
		Views.wrapped(column, best.headline, Look.BODY, Views.colour(int(best.rank)))
		Look.label(column, "%s  ·  driven %s" % [preload("res://game/journey_pages.gd").day_words(best.when), "once" if best.tries == 1 else "%d times" % best.tries], Look.SMALL, Look.MUTED)

func focus_chosen() -> void:
	if not is_visible_in_tree() or rows.get_child_count() == 0: return
	for b in rows.get_children():
		if b.get_meta("id") == _chosen: b.grab_focus(); return
	rows.get_child(0).grab_focus()

func choose_kind(id: String) -> void:
	kind = id
	show_list(list, results)

## The next kind to the left (-1) or right (+1).
func turn(step: int) -> void:
	var all := kinds()
	choose_kind(all[posmod(all.find(kind) + step, all.size())])

# --- Starting ----------------------------------------------------------------------------------------------

func _loading_words() -> String:
	return "%s\n%s at %s" % [starting.title, starting.from, Goals.hhmm(starting.clock)]

func begin(drive: Dictionary) -> void:
	if busy(): return
	starting = drive; _cancelled = false; _clock = -1.0; _say("")
	_busy_words.text = _loading_words(); _busy.show(); _busy.get_meta("cancel").grab_focus()
	var of := day()
	_worker = Thread.new()
	if _worker.start(func(): return Drives.prepare(drive, of, func(clock: float): _clock = clock, func(): return _cancelled)) != OK:
		_worker = null; _busy.hide(); starting = {}; _say("Could not start loading.")

## Into the journey. Tests put their own in its place.
func enter(prepared: Dictionary) -> void:
	_busy_words.text = _loading_words() + "\nLoading the train and nearby scenery…"
	Drives.stage(get_tree(), prepared)
	# The front page keeps what it has read ahead for the journey when it knows one is starting.
	var front := _front()
	if front != null: front.starting = true
	preload("res://game/start_screen.gd").enter(get_tree(), "res://game/main.tscn")

func back() -> void:
	if _worker != null and not _reading: _cancelled = true; _busy_words.text = "Finishing the current load before returning…"; return
	if not starting.is_empty(): return
	closed.emit()

## The controller's direction from Home; true when it is used here.
func navigate(direction: Vector2i) -> bool:
	if direction.x == 0 or busy(): return busy()
	turn(direction.x)
	return true

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT] and not busy():
		turn(1 if event.keycode == KEY_RIGHT else -1); get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and not busy():
		turn(1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1); get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	_cancelled = true
	if _worker != null: _worker.wait_to_finish(); _worker = null
