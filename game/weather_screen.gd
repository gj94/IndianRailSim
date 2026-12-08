extends Control
## The weather screen (docs/weather.md "Choosing the weather"): the presets over the whole
## map and the fixed levels (one weather everywhere) in a list, and beside it the whole
## railway with the highlighted choice's rain over it (game/weather_overview.gd), playing
## slowly through the day so the showers are seen to drift, build and die away.
##
## One Control holds the focus and keeps its own highlight, so a controller needs nothing
## but up / down (choose: the map follows at once), left / right (move the clock) and A
## (use it). The mouse clicks a row to look at it and clicks it again, or Use, to use it.
## Home embeds it in its settings page; the journey shows it over the paused railway.
## Every colour, face, box and key cap: game/menu_theme.gd.
const Look := preload("res://game/menu_theme.gd")
const Overview := preload("res://game/weather_overview.gd")
const Weather := preload("res://game/weather.gd")
## Railway time a second while the overview plays, and one step of left / right.
const PLAY_RATE := 900.0
const SCRUB := 1800.0
## After a step of the clock by hand, the overview waits this long before playing on.
const HOLD := 5.0
## The fixed levels' lines (one weather everywhere).
const LEVEL_LINES := {
	clear = "Clear skies everywhere, the sun on the whole line.",
	hazy = "Humid haze over the whole railway: a milky distance, a softer sun.",
	overcast = "A grey deck everywhere, dry; the ground damp.",
	light = "Light rain over the whole railway, all day.",
	medium = "Steady rain everywhere; puddles form over a few minutes.",
	heavy = "Heavy rain everywhere: a pale wall by two kilometres, lightning now and then.",
	stormy = "A storm over the whole railway: a downpour, gusts and lightning.",
	changing = "The same showers everywhere at once: they build, pass and come back over minutes.",
}

signal applied(choice: String)

## The choice in use, marked in the list.
var in_use := "clear"
## The field's seed shown (a run's own, in a journey).
var field_seed := 1
## The player's place on the map, or INF (Home).
var you := Vector2(INF, INF)
var rows: Array = []                 # [{id, name, summary, kind}]
var row := 0
var clock := 0.0
var playing := true
var _hold := 0.0
var _shown_step := -1
var _day := 0.0
var overview: Control
var _list: VBoxContainer
var _buttons: Array = []
var _name: Label
var _summary: Label
var _kind: Label
var _clock: Label
var _places: Label
var _state: Label
var _scrubber: HSlider
var _use: Button
var _ignore_slider := false
var steps := Vector3.ZERO
var _own_hours := false
var _filled := ""
var _marked: Array = []
var _lit: StyleBoxFlat

func _init() -> void:
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	theme = Look.theme()

func _ready() -> void:
	_build()
	# The rows are made here, with the game (at load), so that opening the screen costs nothing.
	rows = choices()
	_fill()
	# Each line shaped once now (the glyphs cached), not on the first visit to its row.
	for entry: Dictionary in rows:
		_name.text = str(entry.name); _summary.text = str(entry.summary)
		_name.get_minimum_size(); _summary.get_minimum_size()

## Presets over the whole map first (from the weather field), then the fixed levels.
static func choices() -> Array:
	var found: Array = []
	var ids := {}
	var script := Overview.field_script()
	if script != null:
		for preset: Dictionary in script.presets():
			var id := str(preset.get("id", ""))
			if id.is_empty() or ids.has(id): continue
			ids[id] = true
			found.append({id = id, name = str(preset.get("name", id)), summary = str(preset.get("summary", "")), kind = "preset", hour = typical_hour(preset)})
	for i in Weather.NAMES.size():
		var id: String = Weather.NAMES[i]
		if ids.has(id): continue
		ids[id] = true
		found.append({id = id, name = str(Weather.LABELS[i]), summary = str(LEVEL_LINES.get(id, "")), kind = "level", hour = 14.0})
	return found

## The hour a preset is best seen at: storms by night for a night preset, the afternoon
## for one whose showers build over the land by day, early afternoon otherwise.
static func typical_hour(preset: Dictionary) -> float:
	if preset.has("hour"): return float(preset.hour)
	if float(preset.get("night", 0.0)) >= .5: return 22.0
	if float(preset.get("diurnal", 0.0)) >= .5: return 15.0
	return 13.0

## Open on `current`, at railway `when` (a journey's clock), or on the choice's own
## typical hour when `when` is negative (Home).
func open(current: String, when: float = -1.0, which_seed: int = 1, place: Vector2 = Vector2(INF, INF)) -> void:
	if _list == null: _build()
	in_use = current
	field_seed = which_seed
	you = place
	rows = choices()
	row = 0
	for i in rows.size():
		if rows[i].id == current: row = i
	_fill()
	_day = floorf(maxf(when, 0.0) / 86400.0) * 86400.0
	_own_hours = when < 0.0
	if when >= 0.0: clock = when
	else: clock = _day + (float(rows[row].hour) if not rows.is_empty() else 14.0) * 3600.0
	playing = true
	_hold = 0.0
	overview.you = you
	_show()
	grab_focus.call_deferred()

func _build() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 0)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	margin.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 430
	left.add_theme_constant_override("separation", 8)
	columns.add_child(left)
	Look.kicker(left, "Weather   ·   presentation only")
	var title := Look.label(left, "Choose the weather", Look.TITLE)
	title.add_theme_font_override("font", Look.font(600))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 6)
	left.add_child(keys)
	for hint in [["↑ ↓", "Choose"], ["← →", "Time"], ["A", "Use"], ["B", "Back"]]:
		Look.keycap(keys, hint[0])
		Look.label(keys, hint[1] + "   ", Look.SMALL, Look.MUTED)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	columns.add_child(right)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	right.add_child(heading)
	_name = Look.label(heading, "", Look.LEAD)
	_kind = Look.chip(heading, "", Look.ACCENT)
	_kind.size_flags_vertical = SIZE_SHRINK_CENTER
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(spacer)
	_use = Button.new()
	_use.text = "Use this weather"
	Look.primary(_use)
	_use.focus_mode = FOCUS_NONE
	_use.pressed.connect(apply)
	heading.add_child(_use)
	_summary = Look.label(right, "", Look.BODY, Look.MUTED)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overview = Overview.new()
	overview.size_flags_vertical = SIZE_EXPAND_FILL
	overview.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_child(overview)
	# The weather at a few places at the picture's time, in plain words (worked out on the worker).
	_places = Look.label(right, "", Look.BODY, Look.TEXT)
	_places.clip_text = true
	overview.described.connect(func(text: String): _places.text = text)
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 12)
	right.add_child(time_row)
	_clock = Look.label(time_row, "", Look.LEAD)
	_clock.add_theme_font_override("font", Look.figures(600))
	_scrubber = HSlider.new()
	_scrubber.min_value = 0.0
	_scrubber.max_value = 86400.0 - 60.0
	_scrubber.step = 60.0
	_scrubber.focus_mode = FOCUS_NONE
	_scrubber.size_flags_horizontal = SIZE_EXPAND_FILL
	_scrubber.size_flags_vertical = SIZE_SHRINK_CENTER
	_scrubber.value_changed.connect(func(value: float):
		if _ignore_slider: return
		clock = _day + value
		_held())
	time_row.add_child(_scrubber)
	_state = Look.chip(time_row, "", Look.MUTED)
	_state.size_flags_vertical = SIZE_SHRINK_CENTER

## The rows as buttons, made once (the list only changes if the presets do).
func _fill() -> void:
	var ids := ",".join(rows.map(func(r): return str(r.id)))
	if ids == _filled:
		_mark()
		return
	_filled = ids
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_marked.clear()
	_lit = Look.box(Look.RAISED, 10, Look.ACCENT)
	_lit.set_border_width_all(0)
	_lit.border_width_left = 3
	_lit.content_margin_left = 14
	var section := ""
	for i in rows.size():
		var entry: Dictionary = rows[i]
		if entry.kind != section:
			section = entry.kind
			var head := Look.kicker(_list, "Over the whole map" if section == "preset" else "One weather everywhere", Look.MUTED)
			head.custom_minimum_size.y = 26
			head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		Look.button(b, 38)
		b.focus_mode = FOCUS_NONE
		var index := i
		b.pressed.connect(func():
			if row == index: apply()
			else: select(index))
		_list.add_child(b)
		_buttons.append(b)
		_marked.append(-1)
	_mark()
## Highlight row `index`: the map and the line beside it follow at once.
func select(index: int) -> void:
	if rows.is_empty(): return
	row = clampi(index, 0, rows.size() - 1)
	# At Home each choice opens at its own best hour (storms by night for a stormy night).
	if _own_hours:
		clock = _day + float(rows[row].hour) * 3600.0
		_hold = 0.0
	var t0 := Time.get_ticks_usec()
	_mark()
	var t1 := Time.get_ticks_usec()
	_show()
	var t2 := Time.get_ticks_usec()
	if row < _buttons.size(): (_buttons[row] as Button).get_parent().get_parent().ensure_control_visible(_buttons[row])
	steps = Vector3(t1 - t0, t2 - t1, Time.get_ticks_usec() - t2) * .001

func move(step: int) -> void:
	select(posmod(row + step, rows.size()) if not rows.is_empty() else 0)

## Step the clock by hand; the overview holds there a few seconds, then plays on.
func scrub(step: float) -> void:
	clock = _day + fposmod(clock - _day + step, 86400.0)
	_held()

func _held() -> void:
	_hold = HOLD
	_show()

## Use the highlighted choice.
func apply() -> void:
	if rows.is_empty(): return
	in_use = rows[row].id
	_mark()
	_show()
	applied.emit(in_use)

func current() -> Dictionary:
	return rows[row] if row < rows.size() else {}

## Home: the controller's directions and A arrive here (game/launch_home.gd).
func navigate(direction: Vector2i) -> void:
	if direction.y != 0: move(direction.y)
	elif direction.x != 0: scrub(SCRUB * direction.x)

## Each row's look: lit if highlighted, marked if in use. Only rows whose look changes are
## touched (a step down the list restyles two buttons).
func _mark() -> void:
	for i in _buttons.size():
		var look := (1 if i == row else 0) + (2 if rows[i].id == in_use else 0)
		if _marked[i] == look: continue
		_marked[i] = look
		var b: Button = _buttons[i]
		b.text = ("●  " if look >= 2 else "     ") + str(rows[i].name) + ("   ·   in use" if look >= 2 else "")
		if look % 2 == 1:
			b.add_theme_stylebox_override("normal", _lit)
			b.add_theme_stylebox_override("hover", _lit)
			b.add_theme_color_override("font_color", Look.TEXT)
		else:
			b.remove_theme_stylebox_override("normal")
			b.remove_theme_stylebox_override("hover")
			b.add_theme_color_override("font_color", Look.MUTED)
func _show() -> void:
	if rows.is_empty() or overview == null: return
	var entry: Dictionary = rows[row]
	_name.text = str(entry.name)
	_summary.text = str(entry.summary)
	_kind.text = "OVER THE WHOLE MAP" if entry.kind == "preset" else "ONE WEATHER EVERYWHERE"
	_use.text = "In use" if entry.id == in_use else "Use this weather"
	_use.disabled = entry.id == in_use
	_shown_step = int(clock / Overview.STEP)
	overview.show_choice(entry.id, field_seed, float(_shown_step) * Overview.STEP)
	_clock.text = Overview.clock_text(clock)
	_ignore_slider = true
	_scrubber.value = fposmod(clock - _day, 86400.0)
	_ignore_slider = false
	_state.text = "PLAYING  ·  ×%d" % int(PLAY_RATE) if playing and _hold <= 0.0 else "HELD"

func _process(delta: float) -> void:
	if not is_visible_in_tree() or rows.is_empty(): return
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0: _state.text = "PLAYING  ·  ×%d" % int(PLAY_RATE)
		return
	if not playing: return
	clock = _day + fposmod(clock - _day + delta * PLAY_RATE, 86400.0)
	# A new picture each STEP of railway time: the worker makes them one after another.
	if int(clock / Overview.STEP) != _shown_step:
		_shown_step = int(clock / Overview.STEP)
		overview.set_clock(float(_shown_step) * Overview.STEP)
		_clock.text = Overview.clock_text(clock)
		_ignore_slider = true
		_scrubber.value = fposmod(clock - _day, 86400.0)
		_ignore_slider = false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		move(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()
		return
	if event.is_action_pressed("ui_up", true): move(-1)
	elif event.is_action_pressed("ui_down", true): move(1)
	elif event.is_action_pressed("ui_left", true): scrub(-SCRUB)
	elif event.is_action_pressed("ui_right", true): scrub(SCRUB)
	elif event.is_action_pressed("ui_accept"): apply()
	else: return
	accept_event()
