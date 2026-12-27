extends RefCounted
## Parts shared by the pages of the short drives (docs/disruptions/drives.md): what a drive
## asks, and what came of it. Colours, faces and boxes: game/menu_theme.gd.
const Look := preload("res://game/menu_theme.gd")
const Goals := preload("res://game/drive_goals.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Daylight := preload("res://sim/daylight.gd")

static func stock_name(stock: String) -> String:
	# Read when asked: the browser that has the names opens the page this is drawn on.
	return load("res://game/launch.gd").STOCK.get(stock, stock)

static func light(clock: float) -> String:
	var daylight: float = Daylight.sample(clock).daylight
	return "night" if daylight < .15 else ("twilight" if daylight < .9 else "daylight")

static func wrapped(parent: Node, text: String, size: int, tint: Color = Look.TEXT) -> Label:
	var l := Look.label(parent, text, size, tint)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func colour(rank: int) -> Color:
	return {3: Look.PROCEED, 2: Look.PROCEED, 1: Look.GOLD}.get(rank, Look.MUTED)

## The whole of what is asked: title, words, goals, the train.
static func brief(parent: Node, drive: Dictionary) -> void:
	var title := wrapped(parent, drive.title, 30); title.add_theme_font_override("font", Look.font(600))
	var line := HBoxContainer.new(); line.add_theme_constant_override("separation", 10); parent.add_child(line)
	Look.nameboard(line, drive.from); Look.label(line, "to", Look.BODY, Look.MUTED); Look.nameboard(line, drive.to)
	wrapped(parent, drive.words, Look.BODY + 1)
	var card := PanelContainer.new(); card.add_theme_stylebox_override("panel", Look.box(Look.SURFACE, 16)); parent.add_child(card)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 5); card.add_child(column)
	Look.kicker(column, "What counts", Look.MUTED)
	for goal: Dictionary in drive.goals: wrapped(column, Goals.words(goal, drive), Look.BODY)
	wrapped(column, "Time lost to signals and other trains never counts against you.", Look.SMALL, Look.MUTED)
	var facts := ["%s  ·  %s" % [drive.service, drive.train], "%s, %d vehicles" % [stock_name(drive.stock), int(drive.cars)],
		"You take over at %s, %s  ·  %.0f km  ·  %s" % [Goals.hhmm(drive.clock), light(drive.clock), drive.km, Rules.plural(int(drive.stops), "stop") if drive.stops > 0 else "no stops"]]
	# Something goes wrong on the way (persistence/drive_troubles.gd).
	if not str(drive.disruption.get("title", "")).is_empty(): facts.push_front("With " + str(drive.disruption.title))
	for fact in facts: wrapped(parent, fact, Look.SMALL + 1, Look.MUTED)

## What came of it: each goal with how it went.
static func result(parent: Node, drive: Dictionary) -> void:
	var card := PanelContainer.new()
	var box := Look.box(Look.SURFACE, 14); box.border_width_left = 3; box.border_color = colour(int(drive.rank))
	card.add_theme_stylebox_override("panel", box); parent.add_child(card)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 5); card.add_child(column)
	for goal: Dictionary in drive.goals:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); column.add_child(row)
		var chip := Look.chip(row, "MET" if goal.met else "NOT MET", Look.PROCEED if goal.met else Look.GOLD)
		chip.custom_minimum_size.x = 76; chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Look.label(row, goal.text, Look.BODY)
		var note := Look.label(row, goal.note, Look.SMALL, Look.MUTED); note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not str(drive.get("happened", "")).is_empty(): wrapped(column, drive.happened, Look.SMALL, Look.MUTED)
