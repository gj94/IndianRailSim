extends Control
## A list to choose one thing from, over the page of a custom service: a train, a station, a
## platform, a kept service; or a line of text to type. Controller: D-pad, A takes, B leaves, LB / RB
## go a group on (the next line of the map). Keyboard: arrows, Enter, Esc, and typing looks for it.
const Look := preload("res://game/menu_theme.gd")
const SCREENFUL := 10
## Whether the hints name the controller's buttons (else the keys): what the player last touched.
static var pad := false
var rows: Array = []                 # [{text, note, value, group}]
var there: Array = []                # those the search leaves, in the list's order (a group's heading: {})
var list: Tree
var _lines: Array[TreeItem] = []    # one for each of `there`
var search: LineEdit
var _title: Label
var _note: Label
var _hints: HBoxContainer
var _took: Callable
var _drops: Callable
var _dropping = null                 # the value a second press deletes
var _asks := false
var _keys: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_STOP
	var centre := CenterContainer.new(); add_child(centre); centre.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new(); card.add_theme_stylebox_override("panel", Look.card()); card.custom_minimum_size = Vector2(820, 0); centre.add_child(card)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 12); card.add_child(column)
	_title = Look.label(column, "", Look.TITLE)
	search = LineEdit.new(); search.clear_button_enabled = true; search.custom_minimum_size.y = 44; column.add_child(search)
	search.text_changed.connect(func(_t): if not _asks: _fill(null))
	list = Tree.new(); list.columns = 2; list.hide_root = true; list.select_mode = Tree.SELECT_ROW; list.custom_minimum_size.y = 540; list.focus_mode = FOCUS_NONE; column.add_child(list)
	list.set_column_expand(0, true); list.set_column_expand(1, true); list.set_column_expand_ratio(0, 3); list.set_column_expand_ratio(1, 4)
	list.add_theme_font_size_override("font_size", Look.BODY + 1); list.add_theme_constant_override("v_separation", 8); list.add_theme_constant_override("item_margin", 4)
	list.add_theme_constant_override("draw_guides", 0); list.add_theme_constant_override("draw_relationship_lines", 0)
	list.add_theme_stylebox_override("panel", Look.box(Look.INK, 8)); list.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var chosen_row := Look.box(Color(Look.ACCENT, .16), 4, Look.ACCENT)
	for state in ["selected", "selected_focus"]: list.add_theme_stylebox_override(state, chosen_row)
	list.item_mouse_selected.connect(func(_at, button): if button == MOUSE_BUTTON_LEFT: take())
	_note = Look.label(column, "", Look.SMALL, Look.MUTED)
	_hints = HBoxContainer.new(); _hints.add_theme_constant_override("separation", 8); column.add_child(_hints)

func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), Color(Look.INK, .82))

## `took` is called with the value chosen; `drops`, when given, with one to delete.
func open(title: String, choices: Array, value, took: Callable, with_search: bool = false, drops: Callable = Callable()) -> void:
	_asks = false; rows = choices; _took = took; _drops = drops; _dropping = null
	_title.text = title; search.text = ""; search.visible = with_search; search.placeholder_text = "Search"; _note.text = ""; _note.visible = drops.is_valid(); list.show()
	show(); queue_redraw(); _fill(value)
	if with_search: search.grab_focus()
	else: get_viewport().gui_release_focus()
	var groups := rows.any(func(r): return not str(r.get("group", "")).is_empty())
	_keys = [["A", "Enter", "Choose"]] + ([["LB / RB", "PgUp PgDn", "Next line" if groups else "Page"]] if rows.size() > SCREENFUL else []) + ([["Y", "Del", "Delete"]] if drops.is_valid() else []) + [["B", "Esc", "Back"]]
	_hint()

## A line of text.
func ask(title: String, text: String, note: String, took: Callable) -> void:
	_asks = true; _took = took; _drops = Callable(); rows = []
	_title.text = title; list.hide(); search.show(); search.placeholder_text = ""; search.text = text; _note.text = note; _note.show()
	show(); queue_redraw(); search.grab_focus(); search.caret_column = text.length()
	_keys = [["A", "Enter", "Done"], ["B", "Esc", "Back"]]
	_hint()

func _hint() -> void: caps(_hints, _keys)

## A row of hints: [button, key, words].
static func caps(row: HBoxContainer, hints: Array) -> void:
	for child in row.get_children(): row.remove_child(child); child.queue_free()
	for hint: Array in hints:
		var cap: String = hint[0] if pad else hint[1]
		if cap.is_empty(): continue
		Look.keycap(row, cap); Look.label(row, hint[2] + "     ", Look.SMALL, Look.MUTED)

## Notes what the player uses; true when that has changed.
static func touched(event: InputEvent) -> bool:
	var now := pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > .5): now = true
	elif event is InputEventKey or event is InputEventMouseButton: now = false
	if now == pad: return false
	pad = now
	return true

func _fill(value) -> void:
	list.clear(); there = []; _lines = []
	var top := list.create_item()
	var group := ""; var at := -1; var wanted := search.text.strip_edges().to_lower() if search.visible else ""
	for r: Dictionary in rows:
		if not wanted.is_empty() and not (str(r.text) + " " + str(r.note)).to_lower().contains(wanted): continue
		var of := str(r.get("group", ""))
		if of != group:
			group = of; there.append({})
			var h := list.create_item(top); h.set_text(0, of.to_upper()); h.set_custom_color(0, Look.ACCENT); h.set_custom_font_size(0, Look.SMALL); h.set_custom_minimum_height(38)
			for k in 2: h.set_selectable(k, false)
			_lines.append(h)
		var line := list.create_item(top); line.set_text(0, str(r.text)); line.set_text(1, str(r.note)); line.set_custom_color(1, Look.MUTED); line.set_custom_font_size(1, Look.SMALL + 1)
		for k in 2: line.set_tooltip_text(k, " ")
		there.append(r); _lines.append(line)
		if value != null and typeof(r.value) == typeof(value) and r.value == value: at = there.size() - 1
	if at < 0: at = _next(-1, 1)
	_choose(at)

func _next(from: int, by: int) -> int:
	var i := from + by
	while i >= 0 and i < there.size() and there[i].is_empty(): i += by
	return i if i >= 0 and i < there.size() else -1

func _choose(i: int) -> void:
	if i < 0: return
	list.set_selected(_lines[i], 0); _dropping = null
	_show_line.call_deferred()
	if _drops.is_valid(): _note.text = ""

func _show_line() -> void:
	if list.get_selected() != null: list.scroll_to_item(list.get_selected(), true)

func chosen() -> int: return _lines.find(list.get_selected())

func navigate(direction: Vector2i) -> void:
	if not _asks and direction.y != 0: _choose(_next(chosen(), direction.y))

## The next group's first row, or a screenful where there are no groups.
func jump(by: int) -> void:
	var i := chosen()
	if there.any(func(r): return r.is_empty()):
		var heads := range(there.size()).filter(func(k): return there[k].is_empty())
		var here := heads.filter(func(k): return k < i).size() - 1
		_choose(heads[clampi(here + by, 0, heads.size() - 1)] + 1)
	elif not there.is_empty(): _choose(clampi(i + by * SCREENFUL, 0, there.size() - 1))

func take() -> void:
	if _asks: hide(); _took.call(search.text); return
	var i := chosen()
	if i < 0 or there[i].is_empty(): return
	hide(); _took.call(there[i].value)
	var page = get_parent()
	if not visible and page.has_method("focus_kept"): page.focus_kept()

func drop() -> void:
	var i := chosen()
	if not _drops.is_valid() or i < 0: return
	if _dropping != there[i].value: _dropping = there[i].value; _note.text = "Press again to delete %s." % there[i].text; return
	hide(); _drops.call(there[i].value)

func back() -> void:
	hide()
	var page = get_parent()
	if page.has_method("focus_kept"): page.focus_kept()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if touched(event): _hint()
	if event is InputEventJoypadButton:
		if event.pressed: pad_button(event.button_index)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_UP: navigate(Vector2i.UP)
			KEY_DOWN: navigate(Vector2i.DOWN)
			KEY_PAGEUP: jump(-1)
			KEY_PAGEDOWN: jump(1)
			KEY_ENTER, KEY_KP_ENTER: take()
			KEY_ESCAPE: back()
			KEY_DELETE:
				if not _drops.is_valid(): return
				drop()
			KEY_TAB: pass
			_: return
		get_viewport().set_input_as_handled()

func pad_button(button: int) -> void:
	match button:
		JOY_BUTTON_DPAD_UP: navigate(Vector2i.UP)
		JOY_BUTTON_DPAD_DOWN: navigate(Vector2i.DOWN)
		JOY_BUTTON_LEFT_SHOULDER: jump(-1)
		JOY_BUTTON_RIGHT_SHOULDER: jump(1)
		JOY_BUTTON_A: take()
		JOY_BUTTON_B: back()
		JOY_BUTTON_Y: drop()
