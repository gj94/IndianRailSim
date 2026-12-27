extends Control
## The weather for your journey (docs/weather.md "The weather for your journey"): one step
## between choosing a service (Drive or Ride) and its start. It shows what the weather will
## be at each booked call and on the runs between them, says in one sentence whether a storm
## crosses the journey, and lets the player choose the weather, draw another weather map
## (Y), look for one with a storm, rain or a dry day on this journey (X), and tune it with the
## field's sliders (LB / RB). A starts the journey with exactly the weather shown; B goes back.
## Where a service is chosen it also asks how much is to go wrong on the way (offer_chaos();
## docs/chaos-screens.md): one row under the forecast, the third section of LB / RB.
##
## Everything is worked out on workers (game/weather_forecast.gd's Runner, the overview's
## own): the main thread hands over the inputs and shows the newest finished result; the
## rows are made once a service and only their words and colours change.
## Every colour, face, box and key cap: game/menu_theme.gd.
const Look := preload("res://game/menu_theme.gd")
const Overview := preload("res://game/weather_overview.gd")
const Forecast := preload("res://game/weather_forecast.gd")
const Screen := preload("res://game/weather_screen.gd")
const Weather := preload("res://game/weather.gd")
const Clock := preload("res://sim/world_clock.gd")
const Chaos := preload("res://game/disruption_chaos.gd")
## Real seconds the map takes to play the whole journey.
const PLAY_SECONDS := 40.0
## One step of a slider.
const SLIDER_STEP := .25

signal start_requested(choice: String, seed: int, tuning: Dictionary)
signal back_requested

## The last weather chosen for a journey this session: the next prompt opens on it.
static var last_choice := ""
static var last_seed := -1
static var last_tuning := {}

var row: Dictionary = {}              # the service (id, name, calls)
var passenger := false
## In a journey (the pause menu): the rest of the service, and A uses the weather now.
var journey := false
var choice := "clear"
var seed_value := 1
var tuning := {}
var section := 0                       # 0 the weathers, 1 the sliders, 2 the chaos (where it is offered)
var chaos_level := ""                  # "" where it is not offered (offer_chaos)
var _left := 0                         # which of the first two sections the left column shows
var rows: Array = []                   # Screen.choices()
var row_index := 0
var slider_index := 0
var stops: Array = []
var result: Dictionary = {}            # the forecast shown
var want_index := 0                    # what X looks for next
var _serial := 0
## The main thread's time to show the last forecast, and the worst so far.
var show_ms := 0.0
var show_worst := 0.0
var paint_worst := 0.0
var open_parts := Vector3.ZERO
var _shown_serial := -1
var _searching := false
var _tried_shown := 0
var _looking := ""
var _runner := Forecast.Runner.new()
var _keys: Array = []                  # tuning_keys()
var _clock := 0.0
var _first := 0.0
var _last := 1.0
var _rate := 60.0
var _hold := 0.0
var _mark_wait := 0.0
var _want_route := false
var _pieces: Array = []                # the route between each pair of stops
var _piece_lengths := PackedFloat32Array()

var overview: Control
var _kicker: Label
var _sentence: Label
var _detail: Label
var _list: VBoxContainer
var _list_scroll: ScrollContainer
var _buttons: Array = []
var _tune: VBoxContainer
var _sliders: Array = []               # [{slider, name, words}]
var _reset: Button
var _tabs: Label
var _calls: VBoxContainer
var _calls_scroll: ScrollContainer
var _call_rows: Array = []             # [{box, time, name, chip, wet, bolt}]
var _spell_rows: Array = []            # one label a run between calls
var _seed_label: Label
var _status: Label
var _start: Button
var _chaos_row: PanelContainer         # made when it is first offered
var _chaos_buttons: Array = []
var _chaos_help: Label
var _chaos_about: Label
var _sections_hint: Label
var _clock_label: Label
var _lit: StyleBoxFlat
var _lit_row := -1
var _paint_cursor := -1
var _chips := {}                      # a chip's box by its colour, made once

func _init() -> void:
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	theme = Look.theme()
	_runner.maker = Forecast

func _ready() -> void:
	_build()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: _runner.stop()

# ---- opening ----

## Open for a service row ({id, name, calls: [{name, arrival, departure}]}). The weather starts
## on the last one used for a journey this session, else the settings', with the session's seed.
## `from_clock` / `lateness`: in a journey, the rest of the service from now, by booked times
## shifted by the lateness.
func open(service: Dictionary, as_passenger: bool, settings_choice: String, from_clock: float = -INF, lateness: float = 0.0, now: Dictionary = {}) -> void:
	if _list == null: _build()
	row = service
	passenger = as_passenger
	Overview.railway_ready()
	choice = last_choice if not last_choice.is_empty() else settings_choice
	var Rain := preload("res://game/weather_map_rain.gd")
	if last_seed >= 0: seed_value = last_seed
	else:
		if Rain.journey_seed < 0: Rain.journey_seed = preload("res://game/weather_field.gd").random_seed()
		seed_value = Rain.journey_seed
	tuning = last_tuning.duplicate()
	# In a journey: the run's own weather (preset, seed, sliders), the rest of the service.
	journey = not now.is_empty()
	if journey:
		choice = str(now.get("choice", choice))
		seed_value = int(now.get("seed", seed_value))
		tuning = Dictionary(now.get("tuning", {})).duplicate()
	rows = Screen.choices()
	row_index = 0
	for i in rows.size():
		if rows[i].id == choice: row_index = i
	section = 0
	_left = 0
	slider_index = 0
	if _chaos_row != null: _chaos_row.visible = not chaos_level.is_empty()
	_sections_hint.text = "Weather / Tune" + (" / Chaos" if not chaos_level.is_empty() else "") + "    "
	_show_chaos()
	var t0 := Time.get_ticks_usec()
	_fill_list()
	var t1 := Time.get_ticks_usec()
	_set_stops(service.get("calls", []), from_clock, lateness)
	var t2 := Time.get_ticks_usec()
	_kicker.text = (("Weather for the rest of your journey   ·   %s" % str(service.get("id", ""))) if journey else "Weather for your journey   ·   %s %s" % ["Ride" if passenger else "Drive", str(service.get("id", ""))]).to_upper()
	_start.text = "Use this weather" if journey else ("Ride" if passenger else "Drive") + " with this weather"
	_status.text = ""
	_show_choice()
	open_parts = Vector3(t1 - t0, t2 - t1, Time.get_ticks_usec() - t2) * .001
	grab_focus.call_deferred()

var _from_clock := -INF
var _lateness := 0.0
func _set_stops(calls: Array, from_clock: float, lateness: float) -> void:
	_from_clock = from_clock
	_lateness = lateness
	if not Overview.railway_ready():
		# The railway is read at start (a second or two); the stops are placed once it is.
		stops = []
	else:
		stops = Forecast.stops(calls, from_clock, lateness)
	_first = float(stops[0].clock) if not stops.is_empty() else 0.0
	_last = float(stops[-1].clock) if not stops.is_empty() else _first + 3600.0
	_rate = maxf(60.0, (_last - _first) / PLAY_SECONDS)
	_clock = _first
	# The route along the lines is worked out with the first forecast, on the worker.
	_pieces.clear()
	_piece_lengths = PackedFloat32Array()
	_want_route = true
	var places := PackedVector2Array()
	for k in stops.size(): places.append(stops[k].place)
	overview.route = places
	overview.route_stops = places
	overview.you_label = str(row.get("id", "TRAIN"))
	_make_call_rows()

# ---- building (once) ----

func _build() -> void:
	_lit = Look.box(Look.RAISED, 10, Look.ACCENT)
	_lit.set_border_width_all(0)
	_lit.border_width_left = 3
	_lit.content_margin_left = 12
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_kicker = Look.kicker(column, "Weather for your journey")
	_sentence = Look.label(column, "", Look.LEAD + 2)
	_sentence.add_theme_font_override("font", Look.font(600))
	_sentence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail = Look.label(column, "", Look.BODY, Look.MUTED)
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	column.add_child(body)
	# The weathers, or the sliders.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 330
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	_tabs = Look.label(left, "", Look.SMALL, Look.MUTED)
	_list_scroll = ScrollContainer.new()
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	_list_scroll.add_child(_list)
	_tune = VBoxContainer.new()
	_tune.size_flags_vertical = SIZE_EXPAND_FILL
	_tune.add_theme_constant_override("separation", 6)
	left.add_child(_tune)
	_tune.hide()
	# The calls.
	var middle := VBoxContainer.new()
	middle.custom_minimum_size.x = 460
	middle.add_theme_constant_override("separation", 6)
	body.add_child(middle)
	Look.kicker(middle, "At each call, on its booked time", Look.MUTED)
	_calls_scroll = ScrollContainer.new()
	_calls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_calls_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	middle.add_child(_calls_scroll)
	_calls = VBoxContainer.new()
	_calls.size_flags_horizontal = SIZE_EXPAND_FILL
	_calls.add_theme_constant_override("separation", 2)
	_calls_scroll.add_child(_calls)
	# The map.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)
	overview = Overview.new()
	overview.size_flags_vertical = SIZE_EXPAND_FILL
	overview.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_child(overview)
	_clock_label = Look.label(right, "", Look.SMALL, Look.MUTED)
	# The actions.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	column.add_child(bar)
	for hint in [["A", "Start"], ["B", "Back"], ["Y", "New weather"], ["X", "Find"], ["LB RB", "Weather / Tune"]]:
		Look.keycap(bar, hint[0])
		_sections_hint = Look.label(bar, hint[1] + "    ", Look.SMALL, Look.MUTED)
	_status = Look.label(bar, "", Look.SMALL, Look.GOLD)
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	_seed_label = Look.label(bar, "", Look.CAPTION, Look.FAINT)
	_start = Button.new()
	Look.primary(_start)
	_start.focus_mode = FOCUS_NONE
	_start.pressed.connect(start)
	bar.add_child(_start)
	_make_pool()
	_warm_glyphs()
	# The weathers and sliders are made here, with the screen (at load).
	rows = Screen.choices()
	_fill_list()
	if Overview.railway_ready(): Forecast.stops([])

func _fill_list() -> void:
	if _buttons.size() == rows.size(): return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_lit_row = -1
	var kind := ""
	for i in rows.size():
		if rows[i].kind != kind:
			kind = rows[i].kind
			Look.kicker(_list, "Over the whole map" if kind == "preset" else "One weather everywhere", Look.MUTED).custom_minimum_size.y = 22
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		Look.button(b, 34)
		b.focus_mode = FOCUS_NONE
		b.text = str(rows[i].name)
		var index := i
		b.pressed.connect(func(): section = 0; choose(index); _show_chaos())
		_list.add_child(b)
		_buttons.append(b)
	_keys = Forecast.tuning_keys()
	for child in _tune.get_children():
		_tune.remove_child(child)
		child.queue_free()
	_sliders.clear()
	Look.kicker(_tune, "Tune this weather", Look.MUTED)
	for key: Dictionary in _keys:
		var name := Look.label(_tune, str(key.get("name", key.id)), Look.BODY)
		var slider := HSlider.new()
		slider.min_value = -1.0
		slider.max_value = 1.0
		slider.step = .05
		slider.focus_mode = FOCUS_NONE
		var id := str(key.id)
		slider.value_changed.connect(func(v: float): _set_tune(id, v))
		_tune.add_child(slider)
		var words := Look.label(_tune, "%s  ·  %s" % [key.get("low", ""), key.get("high", "")], Look.CAPTION, Look.FAINT)
		_sliders.append({slider = slider, name = name, words = words, id = id})
	_reset = Button.new()
	_reset.text = "Reset to the preset"
	Look.button(_reset, 36)
	_reset.focus_mode = FOCUS_NONE
	_reset.pressed.connect(reset_tuning)
	_tune.add_child(_reset)
	if _keys.is_empty(): Look.label(_tune, "This weather has no sliders yet.", Look.SMALL, Look.MUTED)

## One row a call and one line a run between calls, made once a service.
## The rows for the calls are made once, with the screen (POOL of them, a run line before
## each but the first); a service only sets their words and shows as many as it has.
const POOL := 64
func _make_pool() -> void:
	for k in POOL:
		var spell := Look.label(_calls, "", Look.SMALL, Look.MUTED)
		spell.custom_minimum_size.x = 400
		spell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		spell.hide()
		_spell_rows.append(spell)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		_calls.add_child(line)
		var time := Look.label(line, "", Look.BODY)
		time.add_theme_font_override("font", Look.figures(500))
		time.custom_minimum_size.x = 52
		var name := Look.label(line, "", Look.BODY)
		name.size_flags_horizontal = SIZE_EXPAND_FILL
		name.clip_text = true
		var bolt := Look.label(line, "", Look.BODY, Look.GOLD)
		var wet := Look.label(line, "", Look.CAPTION, Look.MUTED)
		var chip := Look.chip(line, "", Look.MUTED)
		chip.size_flags_vertical = SIZE_SHRINK_CENTER
		line.hide()
		_call_rows.append({line = line, time = time, name = name, chip = chip, bolt = bolt, wet = wet, said = "", word = "", notable = false})

## Every word a chip or a run line can show, shaped once at load (the glyphs cached), so the
## first forecast shown does not shape them on a frame of its own.
func _warm_glyphs() -> void:
	var entry: Dictionary = _call_rows[0]
	var words := ["STORM-DARK", "THUNDERSTORM", "…", "wet ground", "ϟ"]
	for w in Forecast.LEVEL_WORDS.values(): words.append(str(w).to_upper())
	for w in words:
		entry.chip.text = w
		entry.chip.get_minimum_size()
	_spell_rows[1].text = "      ↓  on the way: THUNDERSTORM 00:00-23:59, light rain 12:34-15:67, heavy rain, downpour 8890"
	_spell_rows[1].get_minimum_size()
	entry.bolt.text = "ϟ"; entry.bolt.get_minimum_size()
	entry.wet.text = "wet ground"; entry.wet.get_minimum_size()
	entry.chip.text = ""; entry.bolt.text = ""; entry.wet.text = ""; _spell_rows[1].text = ""

func _make_call_rows() -> void:
	if _call_rows.is_empty(): _make_pool()
	for k in POOL:
		var entry: Dictionary = _call_rows[k]
		var used := k < stops.size()
		entry.line.visible = used
		_spell_rows[k].hide()
		entry.said = ""
		if not used: continue
		entry.time.text = ""
		entry.name.text = ""
		entry.chip.text = "…"
		entry.bolt.text = ""
		entry.wet.text = ""
	# The stations and times are written a few rows a frame (_name_rows).
	_name_cursor = 0

## Writes the stations and times of NAMES_A_FRAME rows.
const NAMES_A_FRAME := 8
var _name_cursor := -1
func _name_rows() -> void:
	if _name_cursor < 0: return
	var until := mini(_name_cursor + NAMES_A_FRAME, mini(stops.size(), POOL))
	for k in range(_name_cursor, until):
		_call_rows[k].time.text = Clock.format_time(stops[k].clock).left(5)
		_call_rows[k].name.text = str(stops[k].name)
	_name_cursor = until if until < mini(stops.size(), POOL) else -1

# ---- choosing ----

func choose(index: int) -> void:
	if rows.is_empty(): return
	row_index = clampi(index, 0, rows.size() - 1)
	choice = rows[row_index].id
	_show_choice()

func _show_choice(throttled: bool = false) -> void:
	if _lit_row != row_index:
		for i in [_lit_row, row_index]:
			if i < 0 or i >= _buttons.size(): continue
			var b: Button = _buttons[i]
			if i == row_index:
				b.add_theme_stylebox_override("normal", _lit)
				b.add_theme_color_override("font_color", Look.TEXT)
			else:
				b.remove_theme_stylebox_override("normal")
				b.add_theme_color_override("font_color", Look.MUTED)
		_lit_row = row_index
	if row_index < _buttons.size(): _list_scroll.ensure_control_visible(_buttons[row_index])
	var fixed := Overview.is_level(choice)
	if fixed and section == 1: section = 0
	if section < 2: _left = section
	elif fixed: _left = 0
	_list_scroll.visible = _left == 0
	_tune.visible = _left == 1
	_tabs.text = "WEATHER" if fixed else ("WEATHER   ·   tune: RB" if _left == 0 else "weather: LB   ·   TUNE")
	_seed_label.text = "" if fixed else "weather map %d" % seed_value
	_seed_label.visible = not fixed
	if _tune.visible:
		for i in _sliders.size():
			var entry: Dictionary = _sliders[i]
			entry.slider.set_value_no_signal(float(tuning.get(entry.id, 0.0)))
			entry.name.add_theme_color_override("font_color", Look.ACCENT if section == 1 and i == slider_index else Look.TEXT)
		if section == 1 and slider_index == _sliders.size(): _reset.add_theme_stylebox_override("normal", _lit)
		else: _reset.remove_theme_stylebox_override("normal")
	_ask("", throttled)
	overview.tuning = tuning.duplicate()
	overview.show_choice(choice, seed_value, _step_clock())

func _step_clock() -> float:
	return floorf(_clock / Overview.STEP) * Overview.STEP

## Hands the newest forecast request to the worker: at once, or (sliders moving) at most
## every THROTTLE seconds, the last one always sent.
const THROTTLE := .15
var _since_ask := 1.0
var _ask_waiting := false
func _ask(want: String = "", throttled: bool = false) -> void:
	if stops.is_empty(): return
	if throttled and _since_ask < THROTTLE:
		_ask_waiting = true
		return
	_ask_waiting = false
	_since_ask = 0.0
	_serial += 1
	_searching = not want.is_empty()
	_runner.ask({choice = choice, seed = seed_value, tuning = tuning.duplicate(), stops = stops, serial = _serial, want = want, route = _want_route})

## Y: another weather map (a new seed).
func regenerate() -> void:
	if Overview.is_level(choice): return
	seed_value = preload("res://game/weather_field.gd").random_seed()
	_status.text = ""
	_show_choice()

## X: look for a weather map with what is wanted on this journey (cycling storm, rain, dry, mixed).
func find_next() -> void:
	if Overview.is_level(choice) or _searching: return
	var want: String = Forecast.WANTS[want_index % Forecast.WANTS.size()]
	want_index += 1
	_looking = "Looking for %s on this journey…" % Forecast.WANT_WORDS[want]
	_status.text = _looking
	_tried_shown = 0
	_ask(want)

## B while looking: stop the search, keep the weather shown.
func cancel_search() -> bool:
	if not _searching: return false
	_runner.cancel()
	_searching = false
	_status.text = "Search stopped."
	_ask()
	return true

func _set_tune(id: String, value: float) -> void:
	if absf(value) < .001: tuning.erase(id)
	else: tuning[id] = snappedf(value, .05)
	_show_choice(true)

func reset_tuning() -> void:
	tuning.clear()
	_show_choice()

## A: start the journey with this weather.
func start() -> void:
	if not journey:
		last_choice = choice
		last_seed = seed_value if not Overview.is_level(choice) else last_seed
		last_tuning = tuning.duplicate()
	start_requested.emit(choice, seed_value, tuning.duplicate())

## Hands the weather to the next journey (game/weather_driver.gd hand_weather), or, before the
## writer takes it, keeps it in the settings and hands the seed.
static func hand(chosen: String, chosen_seed: int, chosen_tuning: Dictionary, graphics = null) -> void:
	var driver: Script = load("res://game/weather_driver.gd")
	for method: Dictionary in driver.get_script_method_list():
		if method.name == "hand_weather":
			driver.call("hand_weather", chosen, chosen_seed, chosen_tuning)
			return
	if graphics != null and graphics.set_option("weather", chosen): graphics.save()
	driver.call("hand_seed", chosen_seed)

# ---- input ----

## The controller (from the screen that holds this): A, B, X, Y and the shoulders.
func pad_button(button: int) -> void:
	match button:
		JOY_BUTTON_A:
			if section == 1 and slider_index == _sliders.size(): reset_tuning()
			else: start()
		JOY_BUTTON_B:
			if not cancel_search(): back_requested.emit()
		JOY_BUTTON_Y: regenerate()
		JOY_BUTTON_X: find_next()
		JOY_BUTTON_LEFT_SHOULDER: switch_section(-1)
		JOY_BUTTON_RIGHT_SHOULDER: switch_section()
		JOY_BUTTON_DPAD_UP: navigate(Vector2i.UP)
		JOY_BUTTON_DPAD_DOWN: navigate(Vector2i.DOWN)
		JOY_BUTTON_DPAD_LEFT: navigate(Vector2i.LEFT)
		JOY_BUTTON_DPAD_RIGHT: navigate(Vector2i.RIGHT)

## The right stick (or the wheel over the calls): scroll the calls.
func scroll(amount: float) -> void:
	_calls_scroll.scroll_vertical += roundi(amount)

func switch_section(by: int = 1) -> void:
	if chaos_level.is_empty():
		if Overview.is_level(choice): return
		section = 1 - section
	else:
		var there := [0, 2] if Overview.is_level(choice) else [0, 1, 2]
		section = there[posmod(there.find(section) + by, there.size())]
	_show_choice()
	_show_chaos()

# ---- how much is to go wrong ----

## Asks for the chaos too, `level` chosen at first. Before open(); a page that never calls this has no such row.
func offer_chaos(level: String) -> void:
	if _list == null: _build()
	if _chaos_row == null: _build_chaos()
	chaos_level = level

func _build_chaos() -> void:
	_chaos_row = PanelContainer.new()
	var column := _start.get_parent().get_parent()
	column.add_child(_chaos_row)
	column.move_child(_chaos_row, _start.get_parent().get_index())
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	_chaos_row.add_child(line)
	var title := Look.kicker(line, Chaos.TITLE, Look.MUTED)
	title.custom_minimum_size.x = 208
	for level: String in Chaos.ORDER:
		var b := Button.new()
		Look.button(b, 34)
		b.focus_mode = FOCUS_NONE
		b.text = Chaos.words(level)
		b.custom_minimum_size.x = 84
		b.pressed.connect(func(): section = 2; choose_chaos(level); _show_choice())
		line.add_child(b)
		_chaos_buttons.append(b)
	var gap := Control.new()
	gap.custom_minimum_size.x = 6
	line.add_child(gap)
	_chaos_help = Look.label(line, "", Look.SMALL, Look.MUTED)
	_chaos_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chaos_help.size_flags_horizontal = SIZE_EXPAND_FILL
	_chaos_help.size_flags_vertical = SIZE_SHRINK_CENTER
	_chaos_help.custom_minimum_size.y = 36 # two lines, so that the page does not move as the words change
	_chaos_help.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chaos_about = Look.label(line, "", Look.BODY)
	_chaos_about.add_theme_font_override("font", Look.font(600))
	_chaos_about.custom_minimum_size.x = 226
	_chaos_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func choose_chaos(level: String) -> void:
	chaos_level = level
	_show_chaos()

func _show_chaos() -> void:
	if chaos_level.is_empty() or _chaos_row == null: return
	var box := Look.box(Look.SURFACE, 9, Look.ACCENT if section == 2 else Look.LINE)
	box.content_margin_left = 14; box.content_margin_right = 14
	_chaos_row.add_theme_stylebox_override("panel", box)
	for i in _chaos_buttons.size():
		var b: Button = _chaos_buttons[i]
		var lit: bool = Chaos.ORDER[i] == chaos_level
		b.add_theme_color_override("font_color", Look.TEXT if lit else Look.MUTED)
		if lit: b.add_theme_stylebox_override("normal", Look.box(Look.RAISED, 10, Look.ACCENT))
		else: b.remove_theme_stylebox_override("normal")
	_chaos_help.text = Chaos.sentence(chaos_level)
	_chaos_about.text = Chaos.about(Chaos.booked(row.get("calls", [])), chaos_level)

func navigate(direction: Vector2i) -> void:
	if section == 2:
		if direction.x != 0: choose_chaos(Chaos.ORDER[clampi(Chaos.ORDER.find(chaos_level) + direction.x, 0, Chaos.ORDER.size() - 1)])
		elif direction.y < 0:
			section = _left
			_show_choice()
			_show_chaos()
	elif direction.y > 0 and not chaos_level.is_empty() and (row_index == rows.size() - 1 if section == 0 else slider_index == _sliders.size()):
		# Down from the last weather, or from the last of the sliders: the row under them.
		section = 2
		_show_choice()
		_show_chaos()
	elif section == 0:
		if direction.y != 0: choose(posmod(row_index + direction.y, rows.size()))
		elif direction.x != 0:
			_clock = clampf(_clock + direction.x * 900.0, _first, _last)
			_hold = 4.0
			_place_train()
			overview.set_clock(_step_clock())
	else:
		if direction.y != 0:
			slider_index = posmod(slider_index + direction.y, _sliders.size() + 1)
			_show_choice()
		elif direction.x != 0 and slider_index < _sliders.size():
			var entry: Dictionary = _sliders[slider_index]
			_set_tune(entry.id, clampf(float(tuning.get(entry.id, 0.0)) + direction.x * SLIDER_STEP, -1.0, 1.0))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R: regenerate(); accept_event(); return
			KEY_F: find_next(); accept_event(); return
			KEY_TAB: switch_section(); accept_event(); return
	if event.is_action_pressed("ui_up", true): navigate(Vector2i.UP)
	elif event.is_action_pressed("ui_down", true): navigate(Vector2i.DOWN)
	elif event.is_action_pressed("ui_left", true): navigate(Vector2i.LEFT)
	elif event.is_action_pressed("ui_right", true): navigate(Vector2i.RIGHT)
	elif event.is_action_pressed("ui_accept"): pad_button(JOY_BUTTON_A)
	else: return
	accept_event()

# ---- each frame ----

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	if stops.is_empty() and not row.is_empty() and Overview.railway_ready():
		_set_stops(row.get("calls", []), _from_clock, _lateness)
		_show_choice()
	_since_ask += delta
	if _ask_waiting and _since_ask >= THROTTLE: _ask()
	if _searching:
		var tried: int = _runner.searched()
		if tried > 0 and tried != _tried_shown:
			_tried_shown = tried
			_status.text = "%s  %d of %d weather maps tried  ·  B to stop" % [_looking, tried, Forecast.Runner.SEARCH_TRIES]
	var done := _runner.take()
	if not done.is_empty():
		var began := Time.get_ticks_usec()
		_show_result(done)
		show_ms = (Time.get_ticks_usec() - began) * .001
		show_worst = maxf(show_worst, show_ms)
	if _paint_cursor >= 0 or _name_cursor >= 0:
		var painting := Time.get_ticks_usec()
		_name_rows()
		_paint_rows()
		paint_worst = maxf(paint_worst, (Time.get_ticks_usec() - painting) * .001)
	# The map plays the journey, the train on its booked times.
	if _hold > 0.0: _hold -= delta
	elif _last > _first:
		var before := int(_clock / Overview.STEP)
		_clock += delta * _rate
		if _clock > _last: _clock = _first
		if int(_clock / Overview.STEP) != before: overview.set_clock(_step_clock())
	_mark_wait -= delta
	if _mark_wait <= 0.0:
		_mark_wait = .1
		_place_train()

## The train on the map at the map's clock, on its booked times between the stops.
func _place_train() -> void:
	if stops.size() < 2:
		overview.you = Vector2(INF, INF)
		return
	var k := 0
	while k < stops.size() - 1 and float(stops[k + 1].arrival) <= _clock: k += 1
	var place: Vector2 = stops[k].place
	if k < stops.size() - 1 and _clock > float(stops[k].departure):
		var f := clampf((_clock - float(stops[k].departure)) / maxf(1.0, float(stops[k + 1].arrival) - float(stops[k].departure)), 0.0, 1.0)
		if k < _pieces.size(): place = _along(_pieces[k], _piece_lengths[k] * f)
		else: place = (stops[k].place as Vector2).lerp(stops[k + 1].place, f)
	overview.you = place
	_clock_label.text = "%s   ·   the map plays your journey; left / right to move along it" % Clock.format_time(_clock).left(5)
	overview.repaint_marks()

static func _along(piece: PackedVector2Array, distance: float) -> Vector2:
	var left := distance
	for i in range(1, piece.size()):
		var step := piece[i - 1].distance_to(piece[i])
		if left <= step: return piece[i - 1].lerp(piece[i], left / maxf(step, .001))
		left -= step
	return piece[-1] if not piece.is_empty() else Vector2.ZERO

## A finished forecast: words and colours only (the rows exist).
func _show_result(done: Dictionary) -> void:
	if done.has("pieces"):
		_want_route = false
		_pieces = done.pieces
		_piece_lengths = done.piece_lengths
		overview.route = done.route
	if int(done.get("serial", -1)) != _serial: return
	result = done
	_shown_serial = _serial
	if _searching:
		_searching = false
		var found: Dictionary = done.get("find", {})
		var what: String = Forecast.WANT_WORDS.get(str(found.get("want", "")), "it")
		if bool(found.get("found", false)):
			seed_value = int(done.seed)
			_status.text = "Found %s on this journey: weather map %d" % [what, seed_value]
			overview.show_choice(choice, seed_value, _step_clock())
			_seed_label.text = "weather map %d" % seed_value
		else:
			_status.text = "No weather map with %s on this journey in %d tries: X to look for something else" % [what, int(found.get("tries", 24))]
	_sentence.text = str(done.get("sentence", ""))
	_detail.text = str(done.get("detail", ""))
	# The rows are painted a few a frame (_paint_rows), so no frame takes long.
	_paint_cursor = 0

## Paints up to ROWS_A_FRAME rows of the forecast shown (and the run line above each).
const ROWS_A_FRAME := 2
func _paint_rows() -> void:
	if _paint_cursor < 0 or result.is_empty(): return
	var calls: Array = result.get("calls", [])
	var spells: Array = result.get("spells", [])
	var until := mini(_paint_cursor + ROWS_A_FRAME, mini(maxi(calls.size(), stops.size()), _call_rows.size()))
	for k in range(_paint_cursor, until):
		if k < calls.size(): _paint_call(k, calls[k])
		var parts := _run_words(spells, k - 1)
		var label: Label = _spell_rows[k]
		var text := ("      ↓  on the way: " + ",  ".join(parts)) if not parts.is_empty() and k > 0 else ""
		label.visible = not text.is_empty()
		if label.text != text:
			label.text = text
			label.add_theme_color_override("font_color", Look.GOLD if "THUNDERSTORM" in text else Look.MUTED)
	_paint_cursor = until if until < mini(maxi(calls.size(), stops.size()), _call_rows.size()) else -1
	if _paint_cursor < 0: _rhythm(mini(calls.size(), _call_rows.size()))

## A long run of the same weather (RUN or more calls alike, nothing near) is dimmed; the calls
## where it changes, or where a storm is near, stand at full strength.
const RUN := 10
func _rhythm(count: int) -> void:
	var k := 0
	while k < count:
		var j := k
		while j + 1 < count and _call_rows[j + 1].word == _call_rows[k].word and not _call_rows[j + 1].notable: j += 1
		var dim: bool = j - k + 1 >= RUN and not _call_rows[k].notable
		for i in range(k, j + 1):
			# The first and last of a dimmed run stay clear: the eye sees where it starts and ends.
			_call_rows[i].line.modulate = Color(1, 1, 1, .42 if dim and i != k and i != j else 1.0)
		k = j + 1

## The run from call `k` to the next in a few words: each thunderstorm with its times, then
## the rain as one span with the worst of it ("rain 00:11-00:28, at worst a downpour").
const RANKS := {light = 1, medium = 2, heavy = 3, stormy = 4}
static func _run_words(spells: Array, k: int) -> PackedStringArray:
	var parts := PackedStringArray()
	var storm_from := -1.0
	var storm_to := -1.0
	var wet_from := -1.0
	var wet_to := -1.0
	var worst := ""
	for s: Dictionary in spells:
		if int(s.from) != k: continue
		if s.storm:
			if storm_from >= 0.0 and float(s.from_clock) - storm_to > 300.0:
				parts.append("THUNDERSTORM %s-%s" % [Clock.format_time(storm_from).left(5), Clock.format_time(storm_to).left(5)])
				storm_from = -1.0
			if storm_from < 0.0: storm_from = float(s.from_clock)
			storm_to = float(s.to_clock)
		elif RANKS.has(str(s.level)):
			if wet_from < 0.0: wet_from = float(s.from_clock)
			wet_to = float(s.to_clock)
			if worst.is_empty() or RANKS[str(s.level)] > RANKS[worst]: worst = str(s.level)
	if storm_from >= 0.0: parts.append("THUNDERSTORM %s-%s" % [Clock.format_time(storm_from).left(5), Clock.format_time(storm_to).left(5)])
	# Beside a storm, a few minutes of rain at its edge are not worth a mention.
	if wet_from >= 0.0 and not parts.is_empty() and wet_to - wet_from < 600.0: wet_from = -1.0
	if wet_from >= 0.0:
		var span := "%s %s-%s" % ["rain" if parts.is_empty() else "and rain", Clock.format_time(wet_from).left(5), Clock.format_time(wet_to).left(5)]
		if worst != "light" and worst != "": span += ", at worst %s" % Forecast.LEVEL_WORDS.get(worst, worst)
		elif worst == "light": span = span.replace("rain ", "light rain ")
		parts.append(span)
	return parts

func _paint_call(k: int, c: Dictionary) -> void:
	var entry: Dictionary = _call_rows[k]
	var storm_dark: bool = float(c.gloom) > .5
	var word: String = "storm-dark" if storm_dark else ("thunderstorm" if c.lightning and float(c.rain) >= .3 else Forecast.LEVEL_WORDS.get(str(c.level), str(c.level)))
	# Lightning about but no rain at the station: what the traveller notices is a storm near.
	var near: bool = c.lightning and float(c.rain) < Forecast.BOUNDS[0] and not storm_dark
	if near: word = "storm near"
	entry.word = word
	entry.notable = c.lightning or storm_dark
	var said := "%s:%s:%s" % [word, c.lightning, c.wet]
	if said == entry.said: return
	entry.said = said
	var colour: Color = Look.GOLD if near else _chip_colour(float(c.rain), float(c.gloom))
	var key := colour.to_html()
	if not _chips.has(key): _chips[key] = Look.pill(Color(colour.r, colour.g, colour.b, .18), 9, 2)
	entry.chip.text = word.to_upper()
	entry.chip.add_theme_color_override("font_color", colour)
	entry.chip.add_theme_stylebox_override("normal", _chips[key])
	entry.bolt.text = "ϟ" if c.lightning else ""
	entry.wet.text = "wet ground" if c.wet else ""
static func _chip_colour(rain: float, gloom: float) -> Color:
	if gloom > .5: return Overview.storm_dark(Overview.rain_colour(1.0), gloom).lightened(.35)
	if rain < Forecast.BOUNDS[0]: return Look.MUTED
	var c := Overview.rain_colour(maxf(rain, .35))
	return Color(c.r, c.g, c.b, 1.0)
