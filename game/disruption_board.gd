extends HBoxContainer
## The dispatcher's desk when something is wrong: a page beside "Attention" and "Decision log"
## (game/dispatch_desk.gd). Left, what waits for an answer, with yes and no and what happens if nobody
## gives one. Right, everything that is wrong now: what, where, since when, until about when, and the
## trains it holds; Enter / A shows the place on the map. It draws what it is given
## (disruption_facts.gd desk() and requests()).
const Look := preload("res://game/menu_theme.gd")
const UI := preload("res://game/dispatch_theme.gd")
const Facts := preload("res://game/disruption_facts.gd")

signal answered(id: String)     # "yes:3", "no:3", "order:2:wind"
signal shown_on_map(row: Dictionary)

var _asks: VBoxContainer
var _wrongs: VBoxContainer
var _said := ""
var _due := {}                  # request number -> the label that counts down

func _init() -> void:
	theme = Look.theme()
	add_theme_constant_override("separation", 14)
	_asks = _side("Asks for an answer", .95)
	_wrongs = _side("Wrong now", 1.05)

func _side(title: String, share: float) -> VBoxContainer:
	var column := VBoxContainer.new(); column.size_flags_horizontal = SIZE_EXPAND_FILL; column.size_flags_stretch_ratio = share; add_child(column)
	column.add_theme_constant_override("separation", 6)
	Look.kicker(column, title, Look.MUTED)
	var scroll := ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.follow_focus = true
	scroll.size_flags_vertical = SIZE_EXPAND_FILL; column.add_child(scroll)
	var list := VBoxContainer.new(); list.size_flags_horizontal = SIZE_EXPAND_FILL; list.add_theme_constant_override("separation", 8); scroll.add_child(list)
	return list

## The page as it is now. `now`: the railway's clock. Built again only when it changes, the focus kept.
func refresh(wrongs: Array, asks: Array, now: float) -> void:
	var said := JSON.stringify([wrongs.map(func(r): return [r.run, r.title, r.where, r.coming, Facts.hhmm(r.since), Facts.hhmm(r.until), r.until < 0.0, r.stage, r.text, r.holds, r.offers]), asks.map(func(r): return [r.number, r.text])])
	if said != _said:
		_said = said
		var focused := _focused()
		for list in [_asks, _wrongs]:
			for child in list.get_children(): list.remove_child(child); child.queue_free()
		_due.clear()
		var first := -1 # the one Y and N answer
		for ask: Dictionary in asks:
			if first < 0 and ask.get("yours", true): first = ask.number
		for ask: Dictionary in asks: _ask(ask, ask.number == first)
		if asks.is_empty(): _wrap(_asks, "Nothing to answer.", Look.SMALL, Look.MUTED)
		for i in wrongs.size(): _wrong(wrongs[i], i + 1)
		if wrongs.is_empty(): _wrap(_wrongs, "Everything works.", Look.SMALL, Look.MUTED)
		if not focused.is_empty(): focus_on(focused)
	for ask: Dictionary in asks:
		if _due.has(ask.number): _due[ask.number].text = "%s  (in %s)" % [ask.otherwise, Facts.minutes(ask.due - now)] if ask.due > now else str(ask.otherwise)

func _focused() -> String:
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return str(owner.get_meta("action", "")) if owner != null and is_ancestor_of(owner) else ""

func buttons() -> Array:
	return find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion())

## The button for `action`, or the first there is (an answered request has gone). "", when somebody comes to the page: an answer or
## something to be done before a place on the map.
func focus_on(action: String = "") -> bool:
	var all := buttons()
	for b in all:
		if b.get_meta("action", "") == action: b.grab_focus(); return true
	if all.is_empty(): return false
	if action.is_empty():
		for b in all:
			if not str(b.get_meta("action", "")).begins_with("map:"): b.grab_focus(); return true
	all[0].grab_focus()
	return true

func _wrap(parent: Node, text: String, font_size: int, tint: Color = Look.TEXT) -> Label:
	var l := Look.label(parent, text, font_size, tint)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l

func _card(parent: Node, tint: Color) -> VBoxContainer:
	var card := PanelContainer.new(); parent.add_child(card)
	var box := Look.box(Look.SURFACE, 10, Look.LINE); box.border_width_left = 3; box.border_color = tint
	card.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 4); card.add_child(column)
	return column

func _button(parent: Node, text: String, action: String, press: Callable, key: String = "") -> Button:
	var b := UI.button(parent, text + ("   [%s]" % key if not key.is_empty() else ""), press)
	b.custom_minimum_size.y = 34; b.set_meta("action", action)
	return b

func _ask(ask: Dictionary, first: bool) -> void:
	var card := _card(_asks, Look.GOLD)
	_wrap(card, ask.text, Look.SMALL + 1)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); card.add_child(row)
	for side in [["yes", ask.yes, "Y"], ["no", ask.no, "N"]] if ask.get("yours", true) else []:
		var action := "%s:%d" % [side[0], ask.number]
		_button(row, side[1], action, func(): answered.emit(action), side[2] if first else "").clip_text = true
	_due[ask.number] = _wrap(card, ask.otherwise, Look.CAPTION, Look.MUTED)

func _wrong(row: Dictionary, number: int) -> void:
	var card := _card(_wrongs, Look.GOLD if not row.coming else Look.FAINT)
	var head := HBoxContainer.new(); head.add_theme_constant_override("separation", 8); card.add_child(head)
	Look.chip(head, str(number), Look.GOLD, true).size_flags_vertical = SIZE_SHRINK_CENTER
	var title := _wrap(head, row.title + (" " + row.where if not row.where.is_empty() else ""), Look.SMALL + 1); title.add_theme_font_override("font", Look.font(600))
	var there := _button(head, "Map", "map:%d" % row.run, func(): shown_on_map.emit(row))
	there.size_flags_horizontal = SIZE_SHRINK_END; there.custom_minimum_size.x = 64; there.tooltip_text = "Show the place on the map"
	var times: String = ("Expected from %s" if row.coming else "Since %s") % Facts.hhmm(row.since)
	times += ", until about %s" % Facts.hhmm(row.until) if row.until >= 0.0 else ", until it is mended"
	_wrap(card, times + ("  ·  " + row.stage if not str(row.stage).is_empty() else ""), Look.SMALL, Look.MUTED)
	if not row.offers.is_empty(): # what the desk can do, and whom it holds, come before the long words: those may need scrolling
		var actions := HBoxContainer.new(); actions.add_theme_constant_override("separation", 8); card.add_child(actions)
		for offer: Dictionary in row.offers: _button(actions, offer.text, offer.id, func(): answered.emit(offer.id))
	var holds: Array = row.holds
	_wrap(card, "Holds " + ", ".join(holds.slice(0, 8)) + (" and %d more" % (holds.size() - 8) if holds.size() > 8 else "") if not holds.is_empty() else "Holds no train now", Look.SMALL, Look.TEXT if not holds.is_empty() else Look.MUTED)
	if not str(row.text).is_empty(): _wrap(card, row.text, Look.SMALL, Look.MUTED)
