extends PanelContainer
## What is wrong, for the driver: one card at the left edge under the driver's strip, clear of
## the line ahead, the signals and the line-ahead card. What and where, what to do now, what
## comes next, the speed to keep to and how far. Folded, it is one line. For a passenger, or
## somebody on a platform, the same place holds what they are told, in a few words.
## It draws what it is given (disruption_facts.gd) and knows no railway; nothing in it moves
## or flashes.
const Look := preload("res://game/menu_theme.gd")
const Facts := preload("res://game/disruption_facts.gd")
const WIDTH := 470.0
const INNER := WIDTH - 32.0
const TINTS := {stop = Look.DANGER, slow = Look.GOLD, fault = Look.GOLD, info = Look.ACCENT, clear = Look.PROCEED}
const HEADS := {stop = "Something is wrong ahead", slow = "Caution", fault = "Your train", info = "Notice", clear = "All clear"}
const LISTED := 2

var _shown := ""
var _column: VBoxContainer

func _init() -> void:
	theme = Look.theme()
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	_column = VBoxContainer.new(); _column.mouse_filter = MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override("separation", 6); add_child(_column)
	hide()

func clear() -> void:
	if _shown.is_empty() and not visible: return
	_shown = ""; hide()

## `rows`: Facts.driver(), the first in full, the others in a line each. `folded`: the first in a line
## too. `key`: the key or button that answers. Built again only when what it says changes.
func show_rows(rows: Array, folded: bool, key: String) -> void:
	if rows.is_empty(): clear(); return
	var said := JSON.stringify([rows.map(func(r): return [r.key, r.tone, r.title, r.text, r.now, r.next, r.kmh, Facts.far(r.metres), r.where_to, r.answers]), folded, key])
	if said == _shown: return
	_begin(said, TINTS.get(rows[0].tone, Look.TEXT))
	var first: Dictionary = rows[0]
	var tint: Color = TINTS.get(first.tone, Look.TEXT)
	if folded:
		_line(first, tint, key)
	else:
		Look.kicker(_column, HEADS.get(first.tone, HEADS.info), tint)
		var title := _wrap(first.title, Look.LEAD + 1); title.add_theme_font_override("font", Look.font(600))
		if not str(first.text).is_empty(): _wrap(first.text, Look.BODY, Look.MUTED)
		_figures(first, tint)
		if not str(first.now).is_empty(): _part("Now", first.now)
		if not str(first.next).is_empty(): _part("Next", first.next)
		_answers(first, key)
	for row: Dictionary in rows.slice(1, 3): _line(row, TINTS.get(row.tone, Look.TEXT), "")
	if rows.size() > 3: _wrap("and %d more" % (rows.size() - 3), Look.SMALL, Look.MUTED)
	_end()

## A few calm words: for passengers, for a platform, or something that is over.
func show_words(head: String, lines: Array, tone: String = "info", key: String = "") -> void:
	if lines.is_empty(): clear(); return
	var said := JSON.stringify([head, lines, tone, key])
	if said == _shown: return
	_begin(said, TINTS.get(tone, Look.ACCENT))
	Look.kicker(_column, head, TINTS.get(tone, Look.ACCENT))
	for line in lines.slice(0, 3): _wrap(str(line), Look.BODY)
	if not key.is_empty(): _keys([[key, "Seen"]])
	_end()

func _begin(said: String, tint: Color) -> void:
	_shown = said
	for child in _column.get_children(): _column.remove_child(child); child.queue_free()
	var box := Look.glass(12, .90)
	box.border_color = tint; box.set_border_width_all(0); box.border_width_left = 3; box.content_margin_left = 16
	add_theme_stylebox_override("panel", box)

func _end() -> void:
	show(); reset_size()

## `width`: known beforehand, so that the card has its height at once.
func _wrap(text: String, font_size: int, tint: Color = Look.TEXT, parent: Node = null, width: float = INNER) -> Label:
	var l := Look.label(parent if parent != null else _column, text, font_size, tint)
	l.add_theme_font_override("font", Look.font(500 if tint == Look.TEXT else 400))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.custom_minimum_size.x = width; l.size.x = width
	return l

func _part(head: String, text: String) -> void:
	var row := HBoxContainer.new(); row.mouse_filter = MOUSE_FILTER_IGNORE; row.add_theme_constant_override("separation", 10); _column.add_child(row)
	var l := Look.label(row, head, Look.BODY, Look.MUTED); l.custom_minimum_size.x = 40; l.size_flags_vertical = SIZE_SHRINK_BEGIN
	_wrap(text, Look.BODY, Look.TEXT if head == "Now" else Look.MUTED, row, INNER - 50.0)

## The big figures: the speed to keep to, and how far to it or how much more of it.
static func speed_words(row: Dictionary) -> String:
	return "" if row.kmh < 0 else ("Stop" if row.kmh == 0 else "%d km/h" % row.kmh)

static func distance_words(row: Dictionary) -> String:
	if row.metres < 0.0: return ""
	if row.where_to == "more": return "for %s more" % Facts.far(row.metres)
	return "in " + Facts.far(row.metres)

func _figures(row: Dictionary, tint: Color) -> void:
	if row.kmh < 0 and row.metres < 0.0: return
	if row.kmh == 0 and row.metres >= 0.0 and row.metres < 60.0: return # he stands at it
	var line := HBoxContainer.new(); line.mouse_filter = MOUSE_FILTER_IGNORE; line.add_theme_constant_override("separation", 10); _column.add_child(line)
	if row.kmh >= 0:
		var speed := Look.label(line, speed_words(row), Look.TITLE - 2, tint); speed.add_theme_font_override("font", Look.figures(600))
	var distance := Look.label(line, distance_words(row), Look.LEAD - 2); distance.add_theme_font_override("font", Look.figures(500)); distance.size_flags_vertical = SIZE_SHRINK_CENTER

func _line(row: Dictionary, tint: Color, key: String) -> void:
	var line := HBoxContainer.new(); line.mouse_filter = MOUSE_FILTER_IGNORE; line.add_theme_constant_override("separation", 8); _column.add_child(line)
	var words := _wrap(row.title, Look.BODY, Look.TEXT, line, INNER - 180.0); words.size_flags_vertical = SIZE_SHRINK_CENTER
	var figures := " ".join([speed_words(row) if speed_words(row) not in row.title else "", distance_words(row)]).strip_edges()
	if not figures.is_empty():
		var l := Look.label(line, figures, Look.BODY, tint); l.add_theme_font_override("font", Look.figures(600)); l.size_flags_vertical = SIZE_SHRINK_CENTER
	if not key.is_empty(): Look.keycap(line, key).size_flags_vertical = SIZE_SHRINK_CENTER

func _answers(row: Dictionary, key: String) -> void:
	var answers: Array = row.answers
	# A long list is for the page the key opens: the card stays small.
	if answers.size() in range(2, LISTED + 1):
		for a: Dictionary in answers:
			var usable: bool = a.get("enabled", true)
			var line := HBoxContainer.new(); line.mouse_filter = MOUSE_FILTER_IGNORE; line.add_theme_constant_override("separation", 8); _column.add_child(line)
			Look.label(line, "·", Look.BODY, Look.MUTED).size_flags_vertical = SIZE_SHRINK_BEGIN
			_wrap(a.text, Look.BODY, Look.TEXT if usable else Look.MUTED, line, INNER - 190.0)
			var note := str(a.get("note", ""))
			if not note.is_empty(): Look.label(line, note, Look.SMALL, Look.MUTED).size_flags_vertical = SIZE_SHRINK_BEGIN
	if key.is_empty(): return
	_keys([[key, "Seen" if answers.is_empty() else (answers[0].text if answers.size() == 1 else ("Choose" if answers.size() <= LISTED else "Choose from %d things" % answers.size()))]])

func _keys(pairs: Array) -> void:
	var line := HBoxContainer.new(); line.mouse_filter = MOUSE_FILTER_IGNORE; line.add_theme_constant_override("separation", 8); _column.add_child(line)
	for pair in pairs:
		Look.keycap(line, pair[0]).size_flags_vertical = SIZE_SHRINK_CENTER
		var l := Look.label(line, pair[1], Look.BODY); l.add_theme_font_override("font", Look.font(600))
