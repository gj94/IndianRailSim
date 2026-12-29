extends PanelContainer
## The HUD on foot (docs/on-foot.md): the station and platform the player stands on, the
## clock, and the next trains at this platform (game/on_foot.gd `rows`), the one standing
## here now marked. It replaces the driving panel and the line-ahead card while the player
## is on no train. Built from the one visual system, game/menu_theme.gd. Read-only: it
## takes no focus; F12 / hold View opens the station's full boards.
const MenuSkin := preload("res://game/menu_theme.gd")
const Board := preload("res://game/station_board.gd")
const WIDTH := 600.0
var _name: Label
var _platform: Label
var _clock: Label
var _kicker: Label
var _rows: VBoxContainer
var _empty: Label
var _footer: HBoxContainer
var _shown := ""
var _last: Dictionary = {}
var _last_pad := false

func _ready() -> void:
	theme = MenuSkin.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", MenuSkin.glass(16, .88))
	custom_minimum_size.x = WIDTH
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	_name = MenuSkin.nameboard(top, "", MenuSkin.BODY)
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_platform = MenuSkin.chip(top, "", MenuSkin.ACCENT, true)
	_platform.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	_clock = MenuSkin.label(top, "", MenuSkin.LEAD, MenuSkin.TEXT)
	_clock.add_theme_font_override("font", MenuSkin.figures(600))
	_kicker = MenuSkin.kicker(column, "Next at this platform")
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_rows)
	_empty = MenuSkin.label(column, "", MenuSkin.SMALL, MenuSkin.MUTED)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.custom_minimum_size.x = WIDTH - 40
	MenuSkin.divider(column)
	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override("separation", 6)
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_footer)

## `info`: game/on_foot.gd `panel_info`; `pad`: a controller is in use; `clock`/`day`:
## the railway's clock now (the facts are refreshed twice a second).
func show_info(info: Dictionary, pad: bool, clock: String = "", day: int = 0) -> void:
	_clock.text = "D%d  %s" % [day if day > 0 else int(info.get("day", 1)), clock if not clock.is_empty() else str(info.get("clock", ""))]
	if is_same(info, _last) and pad == _last_pad: return
	_last = info
	_last_pad = pad
	const PARTS := {"stair": "FOOTBRIDGE", "bridge": "FOOTBRIDGE", "crossing": "FOOT CROSSING", "path": "WAY OUT", "front": "FORECOURT", "building": "FORECOURT"}
	if PARTS.has(info.get("part", "")): _platform.text = PARTS[info.part]
	else: _platform.text = ("PLATFORM %d" % int(info.platform)) if int(info.get("platform", 0)) > 0 else ("ON FOOT" if info.get("on_platform", false) else "WATCHING")
	# Rebuilt only when what is listed changes.
	var key := "%s|%s|%s|%s" % [info.get("station", ""), info.get("platform", 0), pad, JSON.stringify(info.get("rows", []))]
	if key == _shown: return
	_shown = key
	var on_platform: bool = info.get("on_platform", false)
	var station := str(info.get("station", ""))
	_name.text = station.to_upper() if not station.is_empty() else "ON FOOT"
	if on_platform: _kicker.text = "NEXT AT THIS PLATFORM"
	elif station.is_empty(): _kicker.text = "NO STATION NEARBY"
	elif float(info.get("distance", 0.0)) < 400.0: _kicker.text = "NEXT AT %s" % station.to_upper()
	else: _kicker.text = "NEXT AT %s · %.1f KM AWAY" % [station.to_upper(), float(info.get("distance", 0.0)) / 1000.0]
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var rows: Array = info.get("rows", [])
	for row: Dictionary in rows: _row(row, on_platform)
	_empty.visible = rows.is_empty()
	_empty.text = (str(info.empty) + "." if info.has("empty") else "No train is booked here in the next four hours.") if not station.is_empty() else "Return on foot at a platform to see its trains."
	for child in _footer.get_children():
		_footer.remove_child(child)
		child.queue_free()
	if on_platform: _hint("A" if pad else "Click", "a door: board")
	_hint("Hold View" if pad else "F12", "boards")
	_hint("View" if pad else ("9" if on_platform else "D"), "dispatch")
	if on_platform: _hint("R3 + ▲" if pad else "Tab", "free camera")
	else: _hint("R3" if pad else "Tab", "back on foot")

func _hint(key: String, text: String) -> void:
	MenuSkin.keycap(_footer, key)
	MenuSkin.label(_footer, text + "   ", MenuSkin.CAPTION, MenuSkin.MUTED)

## One train: booked time, id, name, from → to and how late; STANDING HERE when it is.
func _row(row: Dictionary, on_platform: bool) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(line)
	var departs: bool = float(row.depart) >= 0.0
	var time := MenuSkin.label(line, Board.hhmm(float(row.get("time", row.depart if departs else row.arrive))), MenuSkin.BODY, MenuSkin.TEXT)
	time.add_theme_font_override("font", MenuSkin.figures(600))
	time.custom_minimum_size.x = 50
	var id := MenuSkin.label(line, str(row.id), MenuSkin.BODY, MenuSkin.ACCENT)
	id.add_theme_font_override("font", MenuSkin.font(600))
	id.custom_minimum_size.x = 56
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var service := MenuSkin.label(words, str(row.name), MenuSkin.SMALL, MenuSkin.TEXT)
	service.clip_text = true
	service.custom_minimum_size.x = 290
	var route := ""
	if not str(row.from).is_empty() and not str(row.to).is_empty(): route = "%s → %s" % [row.from, row.to]
	elif not str(row.to).is_empty(): route = "Starts here → " + str(row.to)
	else: route = "From %s · terminates here" % row.from
	var times := ""
	if float(row.arrive) >= 0.0 and departs: times = "arr %s  dep %s" % [Board.hhmm(float(row.arrive)), Board.hhmm(float(row.depart))]
	elif departs: times = "dep " + Board.hhmm(float(row.depart))
	else: times = "arr " + Board.hhmm(float(row.arrive))
	if not on_platform: times += "  ·  P%d" % int(row.platform)
	var detail := MenuSkin.label(words, route + "  ·  " + times, MenuSkin.CAPTION, MenuSkin.MUTED)
	detail.clip_text = true
	detail.custom_minimum_size.x = 290
	var status: String = str(row.status)
	if row.standing: MenuSkin.chip(line, "STANDING HERE" if on_platform else "AT PLATFORM", MenuSkin.ACCENT, true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif status == "Departed": MenuSkin.chip(line, "DEPARTED", MenuSkin.FAINT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif status == "Not stopping": MenuSkin.chip(line, "NOT STOPPING", MenuSkin.FAINT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif status == "Arrived" and not departs: MenuSkin.chip(line, "ARRIVED", MenuSkin.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif status in ["Boarding", "At platform"]: MenuSkin.chip(line, "AT PLATFORM", MenuSkin.ACCENT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif int(row.late) > 1: MenuSkin.chip(line, "LATE %d MIN" % int(row.late), MenuSkin.GOLD).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif status == "Approaching": MenuSkin.chip(line, "APPROACHING", MenuSkin.ACCENT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else: MenuSkin.chip(line, "ON TIME", MenuSkin.PROCEED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
