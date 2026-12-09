extends Control
## The sound mixer's screen (9 December 2026, docs/sound-mixer.md): four groups as tabs, a
## row a sound with its level as a bar, and the level changed on the row itself, so that a
## controller needs no page a sound and no button a step. One Control that draws itself and
## keeps its own selection: Home embeds it, the journey shows it full over a paused railway
## or small in a corner over a running one (the live preview).
##
## What is in each group and how a level changes: game/audio_menu.gd. Every colour, face,
## box and key cap: game/menu_theme.gd.
const Mix := preload("res://game/audio_menu.gd")
const Style := preload("res://game/menu_theme.gd")
## The quiet end of a level's bar; quieter levels stand at its left end.
const BAR_MIN := -40.0
const LIVE_SIZE := Vector2(440, 404)
const FULL_SIZE := Vector2(1040, 720)

signal back_requested
signal saved(result: int)

var prefs
## The journey the mixer is open over; null at Home.
var game
## Home: no card of its own, sized by what holds it.
var embedded := false
## The live preview: small, in a corner, over a running journey.
var live := false
## The hints name controller buttons, not keys.
var pad_hints := false
var group := 0
var row := 0
## Which sounds show their layers.
var open := {}
var save_failed := false
var _rows := []
var _dirty := false
var _save_in := 0.0
var _held := Vector2i.ZERO
var _held_time := 0.0
var _repeat_in := 0.0
var _hits := []
var _first := 0
var _drag := ""
var _drag_bar := Rect2()
var _placed := Vector2(-1, -1)
var _holder: Control

func _init() -> void:
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	theme = Style.theme()

func setup(preferences, journey = null) -> void:
	prefs = preferences
	game = journey
	refresh()

func refresh() -> void:
	_rows = Mix.rows(group, open, game != null) if prefs != null else []
	row = clampi(row, 0, maxi(0, _rows.size() - 1))
	queue_redraw()

func current() -> Dictionary:
	return _rows[row] if row < _rows.size() else {}

# --- What the player can do -------------------------------------------------
func move(step: int) -> void:
	if _rows.is_empty(): return
	row = posmod(row + step, _rows.size())
	queue_redraw()

func switch_group(step: int) -> void:
	show_group(posmod(group + step, Mix.GROUPS.size()))

func show_group(index: int) -> void:
	group = index
	row = 0
	refresh()
	# A group opens on its first sound; the row that moves them all is one step up.
	if current().get("type", "") == "all" and _rows.size() > 1: row = 1

## Left or right on the chosen row: one decibel, or a switch off and on.
func adjust(step: int) -> void:
	var item := current()
	match item.get("type", ""):
		"level": Mix.nudge(prefs, item.key, step)
		"all": Mix.nudge_all(prefs, group, step)
		"toggle":
			if prefs.get(item.key) == (step > 0): return
			prefs.set(item.key, step > 0)
		"boost": game.audio.adjust_track_level(2.0 * step)
		"balance": game.audio.adjust_clang_balance(float(step))
		_: return
	_changed()

func mute() -> void:
	var item := current()
	match item.get("type", ""):
		"level": Mix.toggle_mute(prefs, item.key)
		"all": Mix.toggle_mute_all(prefs, group)
		_: return
	_changed()

## Back to the standard level, unmuted.
func reset() -> void:
	var item := current()
	match item.get("type", ""):
		"level": Mix.reset(prefs, item.key)
		"all": Mix.reset_all(prefs, group)
		"boost": game.audio.track_level = 1.0
		"balance": game.audio.clang_balance_db = 0.0
		_: return
	_changed()

func activate() -> void:
	var item := current()
	match item.get("type", ""):
		"level":
			if not item.layers: return
			open[item.key] = not open.get(item.key, false)
			refresh()
		"toggle":
			prefs.set(item.key, not prefs.get(item.key))
			_changed()
		"preset":
			_dirty = false
			var result: int = prefs.preset(item.key)
			save_failed = result != OK
			_refresh_trains()
			saved.emit(result)
			queue_redraw()

func toggle_live() -> void:
	if game != null: Mix.set_live(game, not live)

## A direction held on the stick or the D-pad, told every frame: it acts at once, then
## repeats, and a held level runs faster the longer it is held.
func hold(direction: Vector2i, delta: float) -> void:
	if direction != _held:
		_held = direction
		_held_time = 0.0
		if direction == Vector2i.ZERO: return
		pad_hints = true
		_repeat_in = Mix.repeat_interval(0.0)
		_step(direction)
		return
	if direction == Vector2i.ZERO: return
	delta = minf(delta, .1)
	_held_time += delta
	_repeat_in -= delta
	while _repeat_in <= 0.0:
		_step(direction)
		_repeat_in += Mix.repeat_interval(_held_time) if direction.x != 0 else .13

func _step(direction: Vector2i) -> void:
	if direction.y != 0: move(direction.y)
	else: adjust(direction.x)

## A controller button; false when it is not the mixer's (B is its owner's).
func pad_button(button: int) -> bool:
	match button:
		JOY_BUTTON_X: mute()
		JOY_BUTTON_Y: reset()
		JOY_BUTTON_A: activate()
		JOY_BUTTON_LEFT_SHOULDER: switch_group(-1)
		JOY_BUTTON_RIGHT_SHOULDER: switch_group(1)
		JOY_BUTTON_BACK: toggle_live()
		_: return false
	pad_hints = true
	queue_redraw()
	return true

# --- Applying and saving ----------------------------------------------------
func _changed() -> void:
	prefs.apply()
	_refresh_trains()
	# Heard at once; written once the hand is off the level.
	_dirty = true
	_save_in = .5
	queue_redraw()

func _refresh_trains() -> void:
	if game == null: return
	for sound in game.train_audio.values(): sound.refresh_mix()

func flush() -> void:
	if not _dirty or prefs == null: return
	_dirty = false
	var result: int = prefs.save()
	save_failed = result != OK
	saved.emit(result)
	queue_redraw()

func _process(delta: float) -> void:
	if _dirty:
		_save_in -= delta
		if _save_in <= 0.0: flush()
	if not embedded and is_visible_in_tree() and get_parent_area_size() != _placed: place()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		flush()
		_held = Vector2i.ZERO
		_drag = ""
	elif what == NOTIFICATION_EXIT_TREE: flush()
	elif what == NOTIFICATION_RESIZED or what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT: queue_redraw()

## Full: the middle of the screen. Live: the bottom right corner.
func place() -> void:
	if embedded or get_parent() == null: return
	var area := get_parent_area_size()
	_placed = area
	var want := LIVE_SIZE if live else Vector2(minf(FULL_SIZE.x, area.x - 32), minf(FULL_SIZE.y, area.y - 32))
	want = Vector2(minf(want.x, area.x), minf(want.y, area.y))
	set_anchors_preset(PRESET_TOP_LEFT)
	size = want
	position = (area - want - Vector2(20, 20)).max(Vector2.ZERO) if live else ((area - want) * .5).floor()
	queue_redraw()

## Home: as tall as the list that holds it, less what stands above it there.
func fill(holder: Control, spare: float) -> void:
	custom_minimum_size.y = maxf(420, holder.size.y - spare)
	if _holder == null:
		_holder = holder
		holder.resized.connect(fill.bind(holder, spare))

# --- Keyboard and mouse -----------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if prefs == null: return
	if event is InputEventKey and event.pressed and not event.ctrl_pressed and not event.alt_pressed:
		match event.keycode:
			KEY_UP: move(-1)
			KEY_DOWN: move(1)
			KEY_LEFT: adjust(-1)
			KEY_RIGHT: adjust(1)
			KEY_PAGEUP, KEY_Q:
				if not event.echo: switch_group(-1)
			KEY_PAGEDOWN, KEY_E:
				if not event.echo: switch_group(1)
			KEY_M:
				if not event.echo: mute()
			KEY_R:
				if not event.echo: reset()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not event.echo: activate()
			KEY_L:
				if not event.echo: toggle_live()
			_: return
		pad_hints = false
		accept_event()
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed: move(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				_drag = ""
				return
			pad_hints = false
			grab_focus()
			for i in range(_hits.size() - 1, -1, -1):
				if _hits[i].rect.has_point(event.position):
					_click(_hits[i], event.position)
					break
			accept_event()
			queue_redraw()
	elif event is InputEventMouseMotion and not _drag.is_empty():
		_set_from_bar(event.position.x)

func _click(hit: Dictionary, at: Vector2) -> void:
	match hit.kind:
		"tab": show_group(hit.index)
		"row":
			row = hit.index
			var item := current()
			if item.type in ["toggle", "preset"] or (item.type == "level" and item.layers): activate()
		"bar":
			row = hit.index
			_drag = current().key
			_drag_bar = hit.rect
			_set_from_bar(at.x)
		"mute": mute()
		"reset": reset()
		"activate": activate()
		"group": switch_group(1)
		"live": toggle_live()
		"back": back_requested.emit()

func _set_from_bar(x: float) -> void:
	var share := clampf((x - _drag_bar.position.x) / maxf(1.0, _drag_bar.size.x), 0.0, 1.0)
	var level := roundf(lerpf(BAR_MIN, Mix.MAX_DB, share))
	if prefs.levels[_drag] == level: return
	prefs.levels[_drag] = level
	_changed()

# --- Drawing ----------------------------------------------------------------
func _text(text: String, x: float, middle: float, points: int, color: Color, face: Font, width: float = -1, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var base := middle + (face.get_ascent(points) - face.get_descent(points)) * .5
	draw_string(face, Vector2(x, base), text, align, width, points, color)

func _width(text: String, points: int, face: Font) -> float:
	return face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x

## A key cap at x; returns the x after it.
func _cap(text: String, x: float, middle: float) -> float:
	var face := Style.font(600)
	var wide := _width(text, Style.CAPTION, face) + 14
	draw_style_box(Style.keycap_box(), Rect2(x, middle - 10, wide, 20))
	_text(text, x + 7, middle - 1, Style.CAPTION, Style.TEXT, face)
	return x + wide

## A chip that ends at `right`; returns its left edge.
func _chip(text: String, right: float, middle: float, color: Color) -> float:
	var face := Style.font(600, 100, false, 1)
	var wide := _width(text, Style.CAPTION, face) + 18
	draw_style_box(Style.pill(Color(color.r, color.g, color.b, .16), 9, 2), Rect2(right - wide, middle - 10, wide, 20))
	_text(text, right - wide + 9, middle, Style.CAPTION, color, face)
	return right - wide

func _level_label(level: float) -> String:
	return "0 dB" if is_zero_approx(level) else "%+.0f dB" % level

func _hints() -> Array:
	var item := current()
	var kind: String = item.get("type", "")
	var list := []
	if kind in ["level", "all", "boost", "balance"]:
		list.append([["◀ ▶"] if pad_hints else ["← →"], "Level · hold to run" if not live else "Level", ""])
	if kind == "toggle": list.append([["◀ ▶"] if pad_hints else ["← →"], "Off / on", ""])
	if kind in ["level", "all"]:
		var silent: bool = kind == "level" and prefs.muted.get(item.key, false)
		list.append([["X"] if pad_hints else ["M"], "Unmute" if silent else "Mute", "mute"])
	if kind in ["level", "all", "boost", "balance"]: list.append([["Y"] if pad_hints else ["R"], "Standard", "reset"])
	var accept := ["A"] if pad_hints else ["Enter"]
	if kind == "level" and item.layers: list.append([accept, "Close layers" if open.get(item.key, false) else "Layers", "activate"])
	if kind == "preset": list.append([accept, "Choose", "activate"])
	if kind == "toggle": list.append([accept, "Switch", "activate"])
	list.append([["LB", "RB"] if pad_hints else ["PgUp", "PgDn"], "Group", "group"])
	if game != null: list.append([["View"] if pad_hints else ["L"], "Full mixer" if live else "Live preview", "live"])
	list.append([["B"] if pad_hints else ["Esc"], "Back", "back"])
	return list

func _draw() -> void:
	_hits.clear()
	if prefs == null: return
	var small := live
	var pad := 0.0 if embedded else (14.0 if small else 28.0)
	if not embedded: draw_style_box(Style.glass(0, .93) if small else Style.card(Style.SURFACE, 0), Rect2(Vector2.ZERO, size))
	var left := pad
	var wide := size.x - pad * 2
	var y := pad
	var note := Style.CAPTION if small else Style.SMALL
	var body := Style.SMALL if small else Style.BODY
	var medium := Style.font(500)
	# Where the journey stands, at the top right.
	var status := ""
	var status_color := Style.MUTED
	if save_failed: status = "COULD NOT SAVE"; status_color = Style.DANGER
	elif game != null and live: status = "LIVE" if small else "LIVE · AI DRIVING"; status_color = Style.PROCEED
	elif game != null: status = "JOURNEY PAUSED"
	if not embedded and not small:
		_text("SOUND MIXER", left, y + 9, Style.CAPTION, Style.ACCENT, Style.font(600, 100, false, 2))
		if not status.is_empty(): _chip(status, left + wide, y + 9, status_color)
		# Whose Train and Track mix this is (game/audio_preferences.gd PER_LOCO).
		var whose := ""
		if Mix.GROUPS[group].id in ["train", "track"]:
			var kind := str(prefs.get("loco")) if prefs.get("loco") != null else ""
			whose = ("THIS MIX IS FOR EVERY " + Mix.loco_name(kind)) if not kind.is_empty() else "THE MIX A LOCOMOTIVE STARTS FROM · EACH KIND KEEPS ITS OWN ONCE CHANGED IN A JOURNEY"
		if not whose.is_empty(): _text(whose, left + 130, y + 9, Style.CAPTION, Style.MUTED, Style.font(500, 100, false, 1))
		y += 32
	# The groups.
	var tab_high := 28.0 if small else 38.0
	var x := _cap("LB" if pad_hints else "PgUp", left, y + tab_high * .5) + 8
	for i in Mix.GROUPS.size():
		var title: String = Mix.GROUPS[i].name
		var tab := Rect2(x, y, _width(title, body, medium) + (18 if small else 32), tab_high)
		draw_style_box(Style.box(Style.RAISED, 0, Style.ACCENT) if i == group else Style.box(Color(1, 1, 1, .035), 0, Color(1, 1, 1, .07)), tab)
		_text(title, tab.position.x, y + tab_high * .5, body, Style.TEXT if i == group else Style.MUTED, medium, tab.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append({rect = tab, kind = "tab", index = i})
		x = tab.end.x + 6
	_cap("RB" if pad_hints else "PgDn", x + 2, y + tab_high * .5)
	if (embedded or small) and not status.is_empty(): _chip(status, left + wide, y + tab_high * .5, status_color)
	y += tab_high + (8 if small else 14)
	if prefs.reference:
		_text("Approved track reference is chosen: these levels are bypassed until you choose another preset.", left + 2, y + 8, note, Style.GOLD, Style.font(400), wide - 4)
		y += 24
	# The foot: what the chosen row is, and the buttons.
	var hints := _hints()
	var hint_lines := 2 if small else 1
	var hint_high := 24.0
	var help_lines := 3
	var help_high := (Style.font(400).get_height(note) + 2) * help_lines
	var foot := size.y - pad - hint_lines * hint_high
	var help_top := foot - 10 - help_high
	var rows_end := help_top - 8
	# The rows, as many as fit, kept around the chosen one.
	var high := 28.0 if small else 44.0
	var gap := 4.0 if small else 6.0
	var fits := maxi(1, floori((rows_end - y + gap) / (high + gap)))
	if row < _first: _first = row
	if row >= _first + fits: _first = row - fits + 1
	_first = clampi(_first, 0, maxi(0, _rows.size() - fits))
	var name_wide := 178.0 if small else 300.0
	var value_wide := 62.0 if small else 132.0
	var inset := 10.0 if small else 14.0
	var top := y
	var full := wide
	# More rows than fit: room for a thin mark of where the list stands.
	if _rows.size() > fits: wide -= 9
	for i in range(_first, mini(_rows.size(), _first + fits)):
		var item: Dictionary = _rows[i]
		var box := Rect2(left, y, wide, high)
		var middle := y + high * .5
		var chosen := i == row
		var frame := Style.box(Style.RAISED, 0, Style.ACCENT) if chosen else Style.box(Color(1, 1, 1, .035), 0, Color(1, 1, 1, .07))
		if chosen: frame.set_border_width_all(2)
		draw_style_box(frame, box)
		_hits.append({rect = box, kind = "row", index = i})
		var silent: bool = item.type == "level" and prefs.muted.get(item.key, false)
		var name_x := left + inset + (20.0 if item.get("indent", false) else 0.0)
		if item.get("layers", false):
			_text("▾" if open.get(item.key, false) else "▸", name_x, middle, body, Style.ACCENT, Style.font(400))
			name_x += 18
		_text(item.name, name_x, middle, body, Style.MUTED if silent or item.type == "all" else Style.TEXT, medium)
		var right := left + wide - inset
		match item.type:
			"level":
				var level: float = prefs.levels[item.key]
				var bar := Rect2(left + name_wide, y, wide - name_wide - value_wide - inset - 12, high)
				_bar(bar, level, silent, chosen)
				_hits.append({rect = bar, kind = "bar", index = i})
				var shown := _level_label(level)
				if silent: shown = "MUTED" if small else "MUTED  " + shown
				_text(shown, right - value_wide, middle, body, Style.GOLD if silent else Style.TEXT, Style.figures(500), value_wide, HORIZONTAL_ALIGNMENT_RIGHT)
			"all": _text("◀ ▶  together", right - 160, middle, note, Style.MUTED, Style.font(400), 160, HORIZONTAL_ALIGNMENT_RIGHT)
			"toggle": _chip("ON" if prefs.get(item.key) else "OFF", right, middle, Style.ACCENT if prefs.get(item.key) else Style.MUTED)
			"preset":
				if Mix.preset_id(prefs) == item.key: _chip("CHOSEN", right, middle, Style.ACCENT)
			"boost": _text(_level_label(roundf(linear_to_db(game.audio.track_level))), right - value_wide, middle, body, Style.TEXT, Style.figures(500), value_wide, HORIZONTAL_ALIGNMENT_RIGHT)
			"balance": _text(_level_label(game.audio.clang_balance_db), right - value_wide, middle, body, Style.TEXT, Style.figures(500), value_wide, HORIZONTAL_ALIGNMENT_RIGHT)
		y += high + gap
	if _rows.size() > fits:
		var track := Rect2(left + wide + 6, top, 3, fits * (high + gap) - gap)
		draw_style_box(Style.pill(Color(1, 1, 1, .06), 0, 0), track)
		draw_style_box(Style.pill(Color(1, 1, 1, .28), 0, 0), Rect2(track.position.x, track.position.y + track.size.y * _first / _rows.size(), 3, track.size.y * fits / _rows.size()))
	wide = full
	var plain := Style.font(400)
	draw_multiline_string(plain, Vector2(left + 2, help_top + plain.get_ascent(note)), str(current().get("help", "")), HORIZONTAL_ALIGNMENT_LEFT, wide - 4, note, help_lines, Style.MUTED)
	if not small: draw_line(Vector2(left, foot - 6), Vector2(left + wide, foot - 6), Style.LINE)
	# The buttons, each also a place to click.
	x = left
	var line := 0
	for hint in hints:
		var needs := _width(hint[1], note, plain) + 6.0
		for cap in hint[0]: needs += _width(cap, Style.CAPTION, Style.font(600)) + 14 + 4
		if x + needs > left + wide and line + 1 < hint_lines:
			line += 1
			x = left
		var middle := foot + line * hint_high + hint_high * .5
		var from := x
		for cap in hint[0]: x = _cap(cap, x, middle) + 4
		_text(hint[1], x + 2, middle, note, Style.MUTED, plain)
		x += _width(hint[1], note, plain) + 2
		if not hint[2].is_empty(): _hits.append({rect = Rect2(from, middle - 12, x - from, 24), kind = hint[2]})
		x += 14.0 if small else 20.0

func _bar(area: Rect2, level: float, silent: bool, chosen: bool) -> void:
	var middle := area.position.y + area.size.y * .5
	var thick := 6.0
	var share := clampf((level - BAR_MIN) / (Mix.MAX_DB - BAR_MIN), 0.0, 1.0)
	draw_style_box(Style.pill(Color(1, 1, 1, .10), 0, 0), Rect2(area.position.x, middle - thick * .5, area.size.x, thick))
	var filled := area.size.x * share
	var color := Style.FAINT if silent else Style.ACCENT
	if filled >= thick: draw_style_box(Style.pill(color, 0, 0), Rect2(area.position.x, middle - thick * .5, filled, thick))
	# The standard level, 0 dB.
	var zero := area.position.x + area.size.x * (0.0 - BAR_MIN) / (Mix.MAX_DB - BAR_MIN)
	draw_line(Vector2(zero, middle - 8), Vector2(zero, middle + 8), Style.MUTED)
	if chosen: draw_circle(Vector2(area.position.x + filled, middle), 6.5, Style.TEXT if not silent else Style.MUTED)
