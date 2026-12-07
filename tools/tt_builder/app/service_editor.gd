extends VBoxContainer
## The selected service: its name, id and stock (grouped by kind), its class, rake and
## speed cap (the core's optional keys: empty is the stock's default), a summary line,
## the actions on the whole service, and its calls grid.

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Times := preload("res://tools/tt_builder/app/times.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")
const CallsGrid := preload("res://tools/tt_builder/app/calls_grid.gd")

var app
var name_edit: LineEdit
var id_edit: LineEdit
var stock: OptionButton
var klass: OptionButton
var rake: OptionButton
var speed: LineEdit
var summary: Label
var service_findings: Label
var grid
var empty_note: Label
var actions := {}

var _stock_key := ""
var _refreshing := false


func setup(the_app, picker) -> void:
	app = the_app
	var top := HBoxContainer.new()
	add_child(top)
	top.add_child(_label("Name"))
	name_edit = LineEdit.new()
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.placeholder_text = "The service's name"
	name_edit.text_submitted.connect(func(_t): _commit_name(); app.focus_calls())
	name_edit.focus_exited.connect(_commit_name)
	top.add_child(name_edit)
	top.add_child(_label("ID"))
	id_edit = LineEdit.new()
	id_edit.custom_minimum_size.x = 90
	id_edit.text_submitted.connect(func(_t): _commit_id(); app.focus_calls())
	id_edit.focus_exited.connect(_commit_id)
	top.add_child(id_edit)
	top.add_child(_label("Stock"))
	stock = OptionButton.new()
	stock.custom_minimum_size.x = 280
	stock.fit_to_longest_item = false
	stock.clip_text = true
	stock.item_selected.connect(_on_stock_selected)
	top.add_child(stock)
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_label("Class"))
	klass = OptionButton.new()
	klass.custom_minimum_size.x = 250
	klass.fit_to_longest_item = false
	klass.clip_text = true
	klass.tooltip_text = "The dispatcher's priority for this service"
	klass.item_selected.connect(_on_option_selected.bind("class"))
	bar.add_child(klass)
	bar.add_child(_label("Rake"))
	rake = OptionButton.new()
	rake.custom_minimum_size.x = 210
	rake.fit_to_longest_item = false
	rake.clip_text = true
	rake.item_selected.connect(_on_option_selected.bind("rake"))
	bar.add_child(rake)
	bar.add_child(_label("Speed cap"))
	speed = LineEdit.new()
	speed.custom_minimum_size.x = 90
	speed.placeholder_text = "default"
	speed.tooltip_text = "km/h; empty for the class's (never above the stock's)"
	speed.text_submitted.connect(func(_t): _commit_speed(); app.focus_calls())
	speed.focus_exited.connect(_commit_speed)
	bar.add_child(speed)
	# The summary, then the actions on the whole service.
	var line := HBoxContainer.new()
	add_child(line)
	summary = Label.new()
	summary.clip_text = true
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_color_override("font_color", Style.DIM)
	line.add_child(summary)
	for a in [["passing", "Insert passing stations", "Every station the path passes between the calls, as passing calls"],
			["fill", "Fill realistic times...", "Times from the minimum running time, a recovery margin and dwells (Ctrl+L)"],
			["repeat", "Repeat...", "Copies every N minutes (Ctrl+R)"],
			["return", "Return working...", "The calls reversed, the times mirrored (Ctrl+B)"]]:
		var button := Button.new()
		button.text = a[1]
		button.tooltip_text = a[2]
		button.focus_mode = Control.FOCUS_NONE
		line.add_child(button)
		actions[a[0]] = button
	actions.passing.pressed.connect(app.insert_all_passing)
	actions.fill.pressed.connect(app.open_fill_dialog)
	actions.repeat.pressed.connect(app.open_repeat_dialog)
	actions["return"].pressed.connect(app.open_return_dialog)
	service_findings = Label.new()
	service_findings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	service_findings.visible = false
	add_child(service_findings)
	empty_note = Label.new()
	empty_note.text = "No service selected. New service: Ctrl+T, or the New button under the list."
	empty_note.add_theme_color_override("font_color", Style.DIM)
	empty_note.visible = false
	add_child(empty_note)
	grid = CallsGrid.new()
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(grid)
	grid.setup(app, picker)


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Style.DIM)
	return label


func refresh() -> void:
	_refreshing = true
	var service: Dictionary = app.model.service()
	var has := not service.is_empty()
	for control in [name_edit, id_edit, stock, klass, rake, speed]:
		control.visible = has
	for button in actions.values():
		button.disabled = not has
	empty_note.visible = not has
	if has:
		if not name_edit.has_focus():
			name_edit.text = service.name
		if not id_edit.has_focus():
			id_edit.text = service.id
		_fill_stock(service.stock)
		_fill_options(service)
		if not speed.has_focus():
			speed.text = str(int(service.speed_kmh)) if service.has("speed_kmh") and float(service.speed_kmh) > 0 else ""
		summary.text = _summary(service)
		var lines := []
		var worst := ""
		for f in app.findings_for(service.id):
			if int(f.get("call_index", -1)) < 0:
				lines.append(str(f.get("message", "")))
				if f.get("severity", "") == "error" or worst.is_empty():
					worst = f.get("severity", "")
		service_findings.visible = not lines.is_empty()
		service_findings.text = "\n".join(lines)
		service_findings.add_theme_color_override("font_color", Style.severity_color(worst))
	else:
		summary.text = ""
		service_findings.visible = false
	grid.refresh()
	_refreshing = false


func _summary(service: Dictionary) -> String:
	var calls: Array = service.calls
	if calls.is_empty():
		return "No calls yet: type the first station in the grid."
	var stops := 0
	var passes := 0
	for call in calls:
		if call.pass:
			passes += 1
		else:
			stops += 1
	var start := Ops.first_departure(service)
	var end := Ops.last_arrival(service)
	var text := "%s %s  to  %s %s" % [calls[0].station, app.backend.time_text(start), calls[-1].station, app.backend.time_text(end)]
	if start >= 0 and end >= 0:
		text += "   (%s)" % Times.duration_text(end - start)
	text += "   %d stops, %d passing" % [stops, passes]
	var kind: String = app.backend.stock_kind(service.stock)
	if not kind.is_empty():
		text += "   " + kind
	return text


func _fill_stock(current: String) -> void:
	var key := "%s|%d" % [current, int(app.backend.has_catalogue())]
	if key == _stock_key:
		return
	_stock_key = key
	stock.clear()
	var by_kind := {}
	var kinds := []
	var stocks: Array = app.backend.cat.stocks() if app.backend.has_catalogue() else []
	for s in stocks:
		if not by_kind.has(s.kind):
			by_kind[s.kind] = []
			kinds.append(s.kind)
		by_kind[s.kind].append(s)
	var found := false
	for kind in kinds:
		stock.add_separator(str(kind).capitalize())
		for s in by_kind[kind]:
			stock.add_item(str(s.label))
			stock.set_item_metadata(stock.item_count - 1, s.id)
			stock.set_item_tooltip(stock.item_count - 1, "%s (%s)" % [s.id, kind])
			if s.id == current:
				stock.select(stock.item_count - 1)
				found = true
	if not found:
		stock.add_item(current if not current.is_empty() else "(no stock)")
		stock.set_item_metadata(stock.item_count - 1, current)
		stock.select(stock.item_count - 1)


## Class and rake: "default" (the key left out) and the choices the catalogue has.
func _fill_options(service: Dictionary) -> void:
	var entry: Dictionary = app.backend.stock_entry(service.stock)
	klass.clear()
	var default_class := str(entry.get("class", ""))
	var classes: Array = app.backend.cat.classes() if app.backend.has_catalogue() else []
	var default_label := default_class
	for c in classes:
		if c.id == default_class:
			default_label = c.label
	klass.add_item("Default (%s)" % default_label if not default_label.is_empty() else "Default")
	klass.set_item_metadata(0, "")
	for c in classes:
		klass.add_item(str(c.label))
		klass.set_item_metadata(klass.item_count - 1, str(c.id))
		klass.set_item_tooltip(klass.item_count - 1, "Priority %d, %d km/h" % [int(c.get("priority", 0)), int(c.get("speed_kmh", 0))])
	_select_meta(klass, str(service.get("class", "")))
	rake.clear()
	var rakes: Array = entry.get("rakes", [])
	# One rake: nothing to choose (its label can be another family's, so it is not shown).
	rake.add_item("Default (%s)" % rakes[0].label if rakes.size() > 1 else "Its one formation")
	rake.set_item_metadata(0, "")
	for r in rakes:
		rake.add_item(str(r.label))
		rake.set_item_metadata(rake.item_count - 1, str(r.id))
		rake.set_item_tooltip(rake.item_count - 1, "%d m, %d km/h, %d cars" % [int(r.get("length_m", 0)), int(r.get("max_kmh", 0)), int(r.get("cars", 0))])
	_select_meta(rake, str(service.get("rake", "")))
	rake.disabled = rakes.size() < 2 and str(service.get("rake", "")).is_empty()


func _select_meta(option: OptionButton, value: String) -> void:
	for i in option.item_count:
		if str(option.get_item_metadata(i)) == value:
			option.select(i)
			return
	option.add_item("? " + value)
	option.set_item_metadata(option.item_count - 1, value)
	option.select(option.item_count - 1)


func _on_option_selected(index: int, key: String) -> void:
	if _refreshing:
		return
	var option: OptionButton = klass if key == "class" else rake
	var value := str(option.get_item_metadata(index))
	if value == str(app.model.service().get(key, "")):
		return
	app.edit_selected("%s: %s" % [key.capitalize(), value if not value.is_empty() else "default"], func(s):
		if value.is_empty():
			s.erase(key)
		else:
			s[key] = value)


func _commit_speed() -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty() or _refreshing:
		return
	var text := speed.text.strip_edges().trim_suffix("km/h").strip_edges()
	var current := int(service.speed_kmh) if service.has("speed_kmh") else 0
	if text.is_empty():
		if service.has("speed_kmh"):
			app.edit_selected("Speed cap: default", func(s): s.erase("speed_kmh"))
		return
	if not text.is_valid_int() or int(text) < 20 or int(text) > 200:
		app.flash("A speed cap is a whole number of km/h, 20 to 200; empty for the default.")
		speed.text = str(current) if current > 0 else ""
		return
	if int(text) == current:
		return
	var value := int(text)
	app.edit_selected("Speed cap: %d km/h" % value, func(s): s.speed_kmh = value)


func _on_stock_selected(index: int) -> void:
	if _refreshing:
		return
	var id := str(stock.get_item_metadata(index))
	if id == app.model.service().get("stock", ""):
		return
	var rakes: Array = app.backend.stock_entry(id).get("rakes", [])
	app.edit_selected("Stock: %s" % id, func(s):
		s.stock = id
		if s.has("rake") and not rakes.any(func(r): return r.id == s.rake):
			s.erase("rake"))


func _commit_name() -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty() or _refreshing:
		return
	var text := name_edit.text.strip_edges()
	if text == service.name:
		return
	app.edit_selected("Rename %s" % service.id, func(s): s.name = text)


func _commit_id() -> void:
	var service: Dictionary = app.model.service()
	if service.is_empty() or _refreshing:
		return
	var text := id_edit.text.strip_edges()
	if text == service.id:
		return
	if text.is_empty() or Ops.index_of(app.model.doc, text) >= 0:
		app.flash("The id must be new and not empty: %s is taken." % text if not text.is_empty() else "The id must not be empty.")
		id_edit.text = service.id
		return
	app.edit_selected("ID %s: %s" % [service.id, text], func(s): s.id = text)
