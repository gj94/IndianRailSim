extends Control
## The journey report and the logbook (docs/journey-report.md), as one full page: in a journey
## (game/journey_book.gd) and on Home (game/launch_home.gd). It shows what it is given and
## changes nothing. Every colour, face and box: game/menu_theme.gd.
##
## Keyboard and controller: the choices are one column (`actions`), Up / Down and Enter / A;
## Esc / B back; PgUp / PgDn or the right stick scroll the calls and the facts beside them.
const Look := preload("res://game/menu_theme.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Logbook := preload("res://persistence/logbook.gd")
const DriveViews := preload("res://game/drive_views.gd")
const Clock := preload("res://sim/world_clock.gd")
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
## Rows of the logbook listed (the totals and bests are of all of them).
const LISTED := 200
const SIDE := 400.0

## A choice the page does not deal with itself.
signal acted(action: String)
## Back from the first page shown.
signal closed
## A page has been built: `actions` is another column now.
signal built

var book: RefCounted                 # persistence/logbook.gd
var actions: VBoxContainer           # the choices, Buttons only
var calls_scroll: ScrollContainer
var _facts_scroll: ScrollContainer   # beside the calls; the same keys move both
var _column: VBoxContainer
var _from_logbook := ""              # the logbook row the report was opened from
var _rows := {}                      # id -> report, of the logbook shown

func _init(logbook: RefCounted = null) -> void:
	book = logbook if logbook != null else Logbook.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Look.theme()
	mouse_filter = MOUSE_FILTER_STOP

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Look.INK)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: queue_redraw()

static func colour(grade: String) -> Color:
	return {good = Look.PROCEED, fair = Look.GOLD, poor = Look.DANGER}.get(grade, Look.MUTED)

# --- Frame ----------------------------------------------------------------------------

func _frame() -> void:
	for child in get_children(): remove_child(child); child.queue_free()
	var margin := MarginContainer.new(); add_child(margin); margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 28)
	_column = VBoxContainer.new(); _column.add_theme_constant_override("separation", 14); margin.add_child(_column)
	calls_scroll = null; _facts_scroll = null

func _footer(scrolls: bool) -> void:
	Look.divider(_column)
	var hints := HBoxContainer.new(); hints.add_theme_constant_override("separation", 8); _column.add_child(hints)
	for hint in [["A", "Enter", "Select"], ["B", "Esc", "Back"]] + ([["RS", "PgUp / PgDn", "Scroll"]] if scrolls else []):
		Look.keycap(hints, hint[0]); Look.keycap(hints, hint[1])
		Look.label(hints, hint[2] + "      ", Look.SMALL, Look.MUTED)

func _wrapped(parent: Node, text: String, font_size: int, tint: Color = Look.TEXT) -> Label:
	var l := Look.label(parent, text, font_size, tint)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l

func _choice(text: String, action: String, first: bool = false) -> Button:
	var b := Button.new(); b.text = text; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if first: Look.primary(b)
	else: Look.button(b, 42)
	b.set_meta("action", action); b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.pressed.connect(choose.bind(action)); actions.add_child(b)
	return b

func _wire() -> void:
	built.emit()
	var list := actions.get_children()
	for i in list.size():
		var above: NodePath = list[posmod(i - 1, list.size())].get_path(); var below: NodePath = list[(i + 1) % list.size()].get_path()
		list[i].focus_neighbor_top = above; list[i].focus_previous = above
		list[i].focus_neighbor_bottom = below; list[i].focus_next = below

func focus_first(action: String = "") -> void:
	if actions == null or not is_visible_in_tree(): return
	for b in actions.get_children():
		if action.is_empty() or b.get_meta("action", "") == action: b.grab_focus(); return
	if actions.get_child_count() > 0: actions.get_child(0).grab_focus()

func scroll(amount: float) -> void:
	for part in [calls_scroll, _facts_scroll]:
		if part != null: part.scroll_vertical += roundi(amount)

func choose(action: String) -> void:
	if action == "page:back": back()
	elif action == "page:logbook": show_logbook()
	elif action == "page:folder":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(book.directory))
		OS.shell_open(ProjectSettings.globalize_path(book.directory))
	elif action.begins_with("page:entry:"):
		var id := action.trim_prefix("page:entry:")
		if _rows.has(id):
			_from_logbook = id
			_report(_rows[id], [["Back to the logbook", "page:back"]])
	else: acted.emit(action)

## Esc / B: from a report opened in the logbook, the logbook; else out.
func back() -> void:
	if _from_logbook.is_empty(): closed.emit(); return
	var id := _from_logbook
	show_logbook()
	focus_first("page:entry:" + id)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed: return
	match event.keycode:
		KEY_ESCAPE:
			if not event.echo: back()
		KEY_PAGEDOWN: scroll(360)
		KEY_PAGEUP: scroll(-360)
		_: return
	get_viewport().set_input_as_handled()

# --- The report ------------------------------------------------------------------------

static func day_words(stamp: String) -> String:
	if stamp.length() < 16: return ""
	return "%d %s %s, %s" % [int(stamp.substr(8, 2)), MONTHS[clampi(int(stamp.substr(5, 2)) - 1, 0, 11)], stamp.left(4), stamp.substr(11, 5)]

static func hhmm(clock: float) -> String:
	return Clock.format_time(clock).left(5) if clock >= 0.0 else "–"

## `choices`: [[text, action]], the first the main one.
func show_report(report: Dictionary, choices: Array) -> void:
	_from_logbook = ""
	_report(report, choices)

func _report(report: Dictionary, choices: Array) -> void:
	_frame()
	var result: Dictionary = report.assessment
	var running: bool = str(report.end.kind).is_empty()
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 12); _column.add_child(top)
	var drive = report.get("drive")
	Look.kicker(top, "Short drive  ·  " + str(drive.title) if drive is Dictionary else ("Your journey so far" if running else "Journey report")).size_flags_horizontal = SIZE_EXPAND_FILL
	Look.label(top, "%s  ·  %s%s" % [report.service, report.name, "  ·  " + day_words(report.finished_at) if not str(report.finished_at).is_empty() else ""], Look.SMALL, Look.MUTED)
	var body := HBoxContainer.new(); body.size_flags_vertical = SIZE_EXPAND_FILL; body.add_theme_constant_override("separation", 32); _column.add_child(body)
	var main := VBoxContainer.new(); main.size_flags_horizontal = SIZE_EXPAND_FILL; main.add_theme_constant_override("separation", 14); body.add_child(main)
	var title := _wrapped(main, str(drive.headline) if drive is Dictionary else result.headline, 34, Look.TEXT); title.add_theme_font_override("font", Look.font(600))
	var line := HBoxContainer.new(); line.add_theme_constant_override("separation", 10); main.add_child(line)
	Look.nameboard(line, str(report.calls[report.start_call].name) if report.calls[report.start_call].kind == "stop" else str(report.origin))
	Look.label(line, "to", Look.BODY, Look.MUTED)
	Look.nameboard(line, _reached(report))
	_wrapped(line, "   " + str(result.summary), Look.BODY + 1, Look.MUTED)
	if drive is Dictionary: DriveViews.result(main, drive)
	_areas(main, result)
	_calls(main, report)
	var side := VBoxContainer.new(); side.custom_minimum_size.x = SIDE; side.add_theme_constant_override("separation", 14); body.add_child(side)
	actions = VBoxContainer.new(); actions.add_theme_constant_override("separation", 8); side.add_child(actions)
	for i in choices.size(): _choice(choices[i][0], choices[i][1], i == 0)
	_facts(side, report)
	_footer(true)
	_wire(); focus_first()

## What a short drive asks, before it begins (docs/disruptions/drives.md).
func show_drive(drive: Dictionary, choices: Array) -> void:
	_from_logbook = ""
	_frame()
	Look.kicker(_column, "Short drive  ·  about %d minutes" % int(drive.minutes))
	var body := HBoxContainer.new(); body.size_flags_vertical = SIZE_EXPAND_FILL; body.add_theme_constant_override("separation", 32); _column.add_child(body)
	var main := VBoxContainer.new(); main.size_flags_horizontal = SIZE_EXPAND_FILL; main.add_theme_constant_override("separation", 14); body.add_child(main)
	DriveViews.brief(main, drive)
	var side := VBoxContainer.new(); side.custom_minimum_size.x = SIDE; body.add_child(side)
	actions = VBoxContainer.new(); actions.add_theme_constant_override("separation", 8); side.add_child(actions)
	for i in choices.size(): _choice(choices[i][0], choices[i][1], i == 0)
	_footer(false)
	_wire(); focus_first()

static func _reached(report: Dictionary) -> String:
	if str(report.end.kind) != "terminus" and report.calls[-1].kind == "pass": return str(report.destination)
	return str(report.calls[-1].name)

func _areas(parent: Node, result: Dictionary) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); parent.add_child(row)
	for area: Dictionary in result.areas:
		var tint := colour(area.grade)
		var card := PanelContainer.new(); card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(230, 150)
		var box := Look.box(Look.SURFACE, 16, Look.LINE); box.border_width_top = 3; box.border_color = tint
		card.add_theme_stylebox_override("panel", box); row.add_child(card)
		var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 6); card.add_child(column)
		var head := HBoxContainer.new(); column.add_child(head)
		Look.kicker(head, area.title, Look.MUTED).size_flags_horizontal = SIZE_EXPAND_FILL
		Look.chip(head, Rules.WORDS.get(area.grade, ""), tint)
		_wrapped(column, area.line, Look.LEAD - 1)
		if not str(area.detail).is_empty(): _wrapped(column, area.detail, Look.SMALL, Look.MUTED)

func _calls(parent: Node, report: Dictionary) -> void:
	calls_scroll = ScrollContainer.new(); calls_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	calls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; parent.add_child(calls_scroll)
	var table := GridContainer.new(); table.columns = 6; table.size_flags_horizontal = SIZE_EXPAND_FILL
	table.add_theme_constant_override("h_separation", 22); table.add_theme_constant_override("v_separation", 5); calls_scroll.add_child(table)
	for head in ["Stop", "Booked", "Arrived", "Booked", "Left", "How it went"]:
		var l := Look.kicker(table, head, Look.MUTED)
		if head in ["Stop", "How it went"]: l.size_flags_horizontal = SIZE_EXPAND_FILL
	var last: int = report.calls.size() - 1
	for i in report.calls.size():
		var call: Dictionary = report.calls[i]
		var ahead: bool = str(call.result).is_empty() and call.arr < 0.0 and call.dep < 0.0
		var yours: bool = call.by == "driven" or call.left_by == "driven"
		var tint := Look.TEXT if yours else (Look.FAINT if ahead or call.by == "before" else Look.MUTED)
		var name := Look.label(table, call.name, Look.BODY, tint); name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; name.custom_minimum_size.x = 190
		_time(table, call.booked_arr if i > 0 else -1.0, Look.FAINT)
		_time(table, call.arr if i > 0 else -1.0, _late_tint(call.arr - call.booked_arr, tint))
		_time(table, call.booked_dep if i < last and call.kind == "stop" or i == 0 else -1.0, Look.FAINT)
		_time(table, call.dep, _late_tint(call.dep - call.booked_dep, tint))
		var said := _call_words(call, i)
		var note := Look.label(table, said[0], Look.SMALL, said[1]); note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		note.size_flags_vertical = SIZE_SHRINK_CENTER

func _time(table: Node, clock: float, tint: Color) -> void:
	var l := Look.label(table, hhmm(clock), Look.BODY, tint if clock >= 0.0 else Look.FAINT)
	l.add_theme_font_override("font", Look.figures(500))

static func _late_tint(late: float, tint: Color) -> Color:
	return Look.GOLD if late > 300.0 and tint != Look.FAINT else tint

static func _call_words(call: Dictionary, index: int) -> Array:
	var parts := []
	var tint := Look.MUTED
	if call.result == "missed": return ["Missed", Look.DANGER if call.by == "driven" else Look.MUTED]
	if call.result == "unserved": parts.append("Doors not open long enough"); tint = Look.DANGER
	if call.early > 0.0: parts.append("left %s early" % Rules.span(call.early)); tint = Look.GOLD if tint == Look.MUTED else tint
	if index > 0:
		match call.by:
			"driven":
				if call.kind == "stop":
					var feel := Rules.stop_feel(call)
					if call.emergency: parts.append("emergency brake")
					elif not feel.is_empty(): parts.append(feel)
					parts.append(Rules.mark_words(call.offset))
					if feel == "hard" and tint == Look.MUTED: tint = Look.GOLD
			"auto": parts.append("AI drove")
			"skipped": parts.append("skipped")
			"before": parts.append("before you joined")
	var text := "  ·  ".join(parts)
	return [text.left(1).to_upper() + text.substr(1), tint]

func _facts(parent: Node, report: Dictionary) -> void:
	var scroller := ScrollContainer.new(); scroller.size_flags_vertical = SIZE_EXPAND_FILL; _facts_scroll = scroller
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; parent.add_child(scroller)
	var card := PanelContainer.new(); card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Look.box(Look.SURFACE, 18)); scroller.add_child(card)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 5); card.add_child(column)
	Look.kicker(column, "Who drove", Look.MUTED)
	_pair(column, "You", "%s  ·  %.1f km" % [Rules.span(report.time.driven), report.metres.driven / 1000.0])
	if report.time.auto >= 1.0: _pair(column, "The AI", "%s  ·  %.1f km" % [Rules.span(report.time.auto), report.metres.auto / 1000.0])
	if report.time.skipped >= 1.0: _pair(column, "Skipped", "%s  ·  %.1f km" % [Rules.span(report.time.skipped), report.metres.skipped / 1000.0])
	if report.passengers.has("carried"): _pair(column, "Passengers carried", str(int(report.passengers.carried)))
	var lost := []
	for part in [["railway", "Signals and other trains"], ["driver", "Your driving"], ["auto", "The AI, or skipped"], ["station", "Station work"]]:
		if report.lost[part[0]] >= 30.0: lost.append([part[1], Rules.span(report.lost[part[0]])])
	for part in [["driver", "Won back by you"], ["auto", "Won back by the AI"], ["station", "Won back at stops"]]:
		if report.won[part[0]] >= 30.0: lost.append([part[1], Rules.span(report.won[part[0]])])
	if report.start_late >= 30.0: lost.push_front(["Late when you joined", Rules.span(report.start_late)])
	if not lost.is_empty():
		_group(column, "Where the time went")
		for row in lost: _pair(column, row[0], row[1])
	preload("res://game/disruption_account.gd").show(self, column, report)
	if not report.waits.is_empty():
		_group(column, "Waits")
		for wait: Dictionary in report.waits:
			var tint := Look.GOLD if wait.whose == "driver" and wait.by == "driven" else Look.TEXT
			_wrapped(column, "%s  %s, %s" % [hhmm(wait.clock), Rules.span(wait.seconds), wait.place], Look.SMALL, tint)
			_wrapped(column, "%s%s" % [Rules.reason(wait), "" if wait.whose != "driver" else " (yours)"], Look.SMALL - 1, Look.MUTED)
	for side in [["overtaken", "Overtaken by"], ["overtook", "You overtook"]]:
		var passes: Array = report.passes.filter(func(p): return p.get("kind", "") == side[0])
		if passes.is_empty(): continue
		_group(column, side[1])
		for p: Dictionary in passes: _wrapped(column, "%s  %s (%s), %s" % [hhmm(p.clock), p.name, p.other, p.place], Look.SMALL)
	var note := start_words(report)
	if not note.is_empty():
		_group(column, "About this report")
		_wrapped(column, note, Look.SMALL, Look.MUTED)

static func start_words(report: Dictionary) -> String:
	var at := "at %s" % hhmm(report.start_clock)
	match str(report.start_note):
		"old_save": return "The record begins %s: this journey was saved by a version of the game that kept none. Earlier times are the timetable's own." % at
		"damaged": return "The record begins %s: the part saved with the journey could not be read." % at
	return "You joined this train %s." % at if report.start_call > 0 else ""

func _group(parent: Node, title: String) -> void:
	var space := Control.new(); space.custom_minimum_size.y = 6; parent.add_child(space)
	Look.kicker(parent, title, Look.MUTED)

func _pair(parent: Node, caption: String, value: String) -> void:
	var row := HBoxContainer.new(); parent.add_child(row)
	Look.label(row, caption, Look.SMALL + 1).size_flags_horizontal = SIZE_EXPAND_FILL
	var l := Look.label(row, value, Look.SMALL + 1); l.add_theme_font_override("font", Look.figures(500))

# --- The logbook ---------------------------------------------------------------------------

func show_logbook() -> void:
	_from_logbook = ""
	var kept: Dictionary = book.entries()
	_rows = {}
	_frame()
	Look.kicker(_column, "Your journeys")
	var title := Look.label(_column, "Logbook", 34); title.add_theme_font_override("font", Look.font(600))
	var body := HBoxContainer.new(); body.size_flags_vertical = SIZE_EXPAND_FILL; body.add_theme_constant_override("separation", 32); _column.add_child(body)
	var scroller := ScrollContainer.new(); scroller.size_flags_horizontal = SIZE_EXPAND_FILL; scroller.size_flags_vertical = SIZE_EXPAND_FILL
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroller.follow_focus = true; body.add_child(scroller)
	calls_scroll = scroller
	actions = VBoxContainer.new(); actions.size_flags_horizontal = SIZE_EXPAND_FILL; actions.add_theme_constant_override("separation", 6); scroller.add_child(actions)
	_choice("Back", "page:back")
	for row: Dictionary in kept.rows.slice(0, LISTED):
		_rows[row.id] = row.report
		_entry(row)
	if OS.has_feature("windows"): _choice("Open the logbook folder", "page:folder")
	var side := VBoxContainer.new(); side.custom_minimum_size.x = SIDE; side.add_theme_constant_override("separation", 14); body.add_child(side)
	var card := PanelContainer.new(); card.add_theme_stylebox_override("panel", Look.box(Look.SURFACE, 18)); side.add_child(card)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 5); card.add_child(column)
	if kept.rows.is_empty():
		_wrapped(column, "Nothing here yet", Look.LEAD)
		_wrapped(column, "Drive a train to the end of its journey, or off the map, and its report is kept here.", Look.BODY, Look.MUTED)
	else:
		_sums(column, kept.rows)
	var notes := []
	if kept.rows.size() > LISTED: notes.append("The newest %d of %d are listed; the sums are of all." % [LISTED, kept.rows.size()])
	if not kept.unreadable.is_empty(): notes.append("%s could not be read. The %s kept in the logbook folder." % [Rules.plural(kept.unreadable.size(), "report"), "file is" if kept.unreadable.size() == 1 else "files are"])
	if kept.newer > 0: notes.append("%s made by a newer version of the game." % Rules.plural(kept.newer, "report was", "reports were"))
	for note in notes: _wrapped(side, note, Look.SMALL, Look.MUTED)
	_footer(false)
	_wire(); focus_first("page:entry:" + kept.rows[0].id if not kept.rows.is_empty() else "")

func _entry(row: Dictionary) -> void:
	var r: Dictionary = row.report
	var b := _choice("", "page:entry:" + row.id)
	b.custom_minimum_size.y = 62
	b.tooltip_text = "%s, %s to %s" % [r.name, r.origin, r.destination]
	var line := HBoxContainer.new(); line.mouse_filter = MOUSE_FILTER_IGNORE; line.add_theme_constant_override("separation", 16); b.add_child(line)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT); line.offset_left = 16; line.offset_right = -16
	var mark := ColorRect.new(); mark.color = colour(r.assessment.get("tone", "")); mark.custom_minimum_size = Vector2(4, 34); mark.size_flags_vertical = SIZE_SHRINK_CENTER; mark.mouse_filter = MOUSE_FILTER_IGNORE; line.add_child(mark)
	var words := VBoxContainer.new(); words.mouse_filter = MOUSE_FILTER_IGNORE; words.size_flags_horizontal = SIZE_EXPAND_FILL; words.size_flags_vertical = SIZE_SHRINK_CENTER; words.add_theme_constant_override("separation", 1); line.add_child(words)
	var name := Look.label(words, "%s  ·  %s" % [r.service, "Short drive: " + str(r.drive.get("title", "")) if r.get("drive") is Dictionary else r.name], Look.BODY + 1); name.add_theme_font_override("font", Look.font(500)); name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var under := Look.label(words, "%s to %s" % [r.origin, r.destination], Look.SMALL, Look.MUTED); under.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var how := VBoxContainer.new(); how.mouse_filter = MOUSE_FILTER_IGNORE; how.custom_minimum_size.x = 340; how.size_flags_vertical = SIZE_SHRINK_CENTER; how.add_theme_constant_override("separation", 1); line.add_child(how)
	var headline := Look.label(how, str(r.drive.get("headline", "")) if r.get("drive") is Dictionary else r.assessment.headline, Look.SMALL + 1, colour(r.assessment.get("tone", ""))); headline.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Look.label(how, "%s  ·  %.0f km  ·  %s" % [Rules.late_words(r.end_late), r.metres.driven / 1000.0, day_words(r.finished_at)], Look.SMALL, Look.MUTED)

func _sums(column: Node, rows: Array) -> void:
	var sum := Logbook.totals(rows)
	Look.kicker(column, "All together", Look.MUTED)
	_pair(column, "Journeys", str(sum.journeys))
	_pair(column, "Driven by you", "%.0f km" % (sum.driven_m / 1000.0))
	_pair(column, "At the controls", Rules.span(sum.driven_s))
	_pair(column, "Stops made", str(sum.stops))
	if sum.stops > 0: _pair(column, "of them gentle", str(sum.gentle))
	_pair(column, "Passengers carried", str(sum.passengers))
	_pair(column, "Well-driven runs", "%d of %d" % [sum.well_driven, sum.judged])
	_pair(column, "Signals reached at danger", str(sum.signals))
	var bests := Logbook.bests(rows)
	if bests.is_empty(): return
	_group(column, "Bests")
	for best: Dictionary in bests: _pair(column, best.title, "%s  ·  %s" % [best.value, best.service])
