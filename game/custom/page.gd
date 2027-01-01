extends Control
## The page of a custom service, opened from Journeys (docs/custom-service.md): the train and
## its priority on the left, the stops in the middle, what the quick check says on the right.
## Every change is checked at once, on a thread (check.gd); the times shown are those the train
## can keep. The front page (game/launch.gd) goes on with the weather and the loading.
##
## Controller: D-pad moves, A changes what is chosen, X adds a stop after it, Y takes it out,
## LB / RB move it, Start drives, B goes back. A time is changed with the D-pad: left and right a
## minute, up and down ten. Keyboard: arrows, Enter, Insert, Delete, Ctrl+Up / Down, F5, Esc;
## a time can also be typed.
const Look := preload("res://game/menu_theme.gd")
const Rules := preload("res://game/custom/rules.gd")
const Consists := preload("res://game/custom/consists.gd")
const Check := preload("res://game/custom/check.gd")
const Roads := preload("res://game/custom/road_model.gd")
const StartRoads := preload("res://game/custom/start_roads.gd")
const Services := preload("res://game/custom/services.gd")
const Picker := preload("res://game/custom/picker.gd")
const Days := preload("res://persistence/operating_days.gd")
const Words := preload("res://game/map_words.gd")
const DOTS := {"good": Look.PROCEED, "changed": Look.GOLD, "bad": Look.DANGER, "waits": Look.FAINT}
const PARTS := [["route", "Route"], ["times", "Times"], ["start", "Start platform"], ["fits", "Train length"]]
const CAUTION := "Other trains are not checked. A slow train, or a long stand on a single line, can hold up the railway."

const FIRST := "ERS"                  # where a first service begins

signal closed
signal play(row: Dictionary, passenger: bool)

var plan := {}
var result := {}                     # check.gd look() of the plan as it stands, {} while it is checked
var shown := {}                      # the last one there was, kept on the screen meanwhile
var model := {}
var day := {}
var day_id := ""
var kept := {services = [], played = {}, note = ""}
var picker: Picker
var changed := false                 # the plan is not as it is kept
var editing := {}                    # a time being changed: {stop, field, was, typed}
var _title: Label
var _under: Label
var _train: VBoxContainer
var _stops: VBoxContainer
var _checks: VBoxContainer
var _summary: Label
var _status: Label
var _hints: HBoxContainer
var _buttons := {}
var _worker: Thread
var _serial := 0                     # the change the plan is at
var _asked := -1                     # and the one being checked
var _focus := ""                     # what has the focus, by its key, over a redraw
var _drawing := false
var _moving := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Look.theme(); mouse_filter = MOUSE_FILTER_STOP
	_build()

func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), Look.INK)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: queue_redraw()

func _exit_tree() -> void:
	if _worker != null: _worker.wait_to_finish(); _worker = null

# --- Building ---------------------------------------------------------------------

func _build() -> void:
	var margin := MarginContainer.new(); add_child(margin); margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 28)
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 12); margin.add_child(column)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 12); column.add_child(top)
	var heading := VBoxContainer.new(); heading.size_flags_horizontal = SIZE_EXPAND_FILL; top.add_child(heading)
	Look.kicker(heading, "Journeys   /   Custom service")
	_title = Look.label(heading, "", 34); _title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_under = Look.label(heading, "", Look.SMALL, Look.MUTED)
	_buttons.mine = _button(top, "My services", open_mine); _buttons.fresh = _button(top, "New", start_new)
	for key in ["mine", "fresh"]: _buttons[key].size_flags_vertical = SIZE_SHRINK_CENTER
	var body := HBoxContainer.new(); body.size_flags_vertical = SIZE_EXPAND_FILL; body.add_theme_constant_override("separation", 20); column.add_child(body)
	_train = _panel(body, 350); _stops = _panel(body, 0); _checks = _panel(body, 390)
	var actions := HBoxContainer.new(); actions.add_theme_constant_override("separation", 12); column.add_child(actions)
	_buttons.drive = _button(actions, "Drive", start.bind(false)); Look.primary(_buttons.drive); _buttons.drive.custom_minimum_size.x = 220
	_buttons.ride = _button(actions, "Ride as passenger", start.bind(true)); _buttons.ride.custom_minimum_size.y = 48
	_buttons.save = _button(actions, "Save", save); _buttons.save.custom_minimum_size.y = 48
	_buttons.copy = _button(actions, "Save as new", save.bind(true)); _buttons.copy.custom_minimum_size.y = 48
	for key: String in _buttons: _buttons[key].set_meta("key", key)
	_status = Look.label(actions, "", Look.BODY, Look.GOLD); _status.size_flags_horizontal = SIZE_EXPAND_FILL; _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _status.size_flags_vertical = SIZE_FILL
	Look.divider(column)
	_hints = HBoxContainer.new(); _hints.add_theme_constant_override("separation", 8); column.add_child(_hints)
	picker = Picker.new(); add_child(picker); picker.hide()

func _panel(parent: Node, width: float) -> VBoxContainer:
	var panel := PanelContainer.new(); panel.add_theme_stylebox_override("panel", Look.box(Look.SURFACE, 18)); parent.add_child(panel)
	if width > 0: panel.custom_minimum_size.x = width
	else: panel.size_flags_horizontal = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.follow_focus = true; panel.add_child(scroll)
	var room := MarginContainer.new(); room.size_flags_horizontal = SIZE_EXPAND_FILL; scroll.add_child(room)
	for side in ["left", "top", "right", "bottom"]: room.add_theme_constant_override("margin_" + side, 4) # the ring round the chosen row
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 8); room.add_child(column)
	return column

func _button(parent: Node, text: String, action: Callable, key: String = "") -> Button:
	var b := Button.new(); b.text = text; Look.button(b); b.pressed.connect(action); parent.add_child(b)
	if not key.is_empty(): b.set_meta("key", key)
	b.focus_entered.connect(func(): if not _drawing: _focus = str(b.get_meta("key", "")); _show_hints())
	return b

func _wrapped(parent: Node, text: String, size: int = Look.SMALL, tint: Color = Look.MUTED) -> Label:
	var l := Look.label(parent, text, size, tint)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l

# --- Opening -------------------------------------------------------------------------

## Shows the page for the running day; the plan on it stays from one visit to the next.
func open(timetable_id: String, message: String = "") -> void:
	if day_id != timetable_id: day_id = timetable_id; day = {}
	kept = Services.load_all()
	Picker.pad = Picker.pad or not Input.get_connected_joypads().is_empty()
	if plan.is_empty(): plan = begun(); _focus = "add"
	editing = {}; picker.hide()
	say(message if not message.is_empty() else kept.note)
	touch(false); focus_kept()

func say(text: String) -> void: _status.text = text

## The plan has changed (or is new here): draw it, and have it checked.
func touch(by_player: bool = true) -> void:
	if by_player: changed = true; say("")
	_serial += 1; result = {}
	show_plan()

func show_kept(chosen: Dictionary) -> void:
	plan = chosen.duplicate(true); changed = false; shown = {}; say("")
	_focus = "add"; touch(false); focus_kept()

func start_new() -> void: show_kept(begun())

## A new plan with its start filled in: where the last one began, at the next full five minutes by the PC's clock.
func begun() -> Dictionary:
	var out := Services.fresh(kept, day.get("ids", {}))
	var last: Dictionary = kept.played.values()[-1] if not kept.played.is_empty() else (kept.services[-1] if not kept.services.is_empty() else {})
	var from: String = last.stops[0].code if not last.get("stops", []).is_empty() else FIRST
	var now := Time.get_time_dict_from_system()
	out.stops = [{code = from, arr = clampi((now.hour * 60 + now.minute) / 5 * 5 + 5, 5, 1435), stand = 0}]
	return out

func _process(_delta: float) -> void:
	if not is_visible_in_tree() and _worker == null: return
	if _worker != null:
		if _worker.is_alive(): return
		var got: Dictionary = _worker.wait_to_finish(); _worker = null
		model = got.model; day = got.day
		# A new plan's number may be one the day uses.
		if day.ok and day.ids.has(plan.id): plan.id = Services.fresh(kept, day.ids).id
		if _asked == _serial:
			result = got.result; shown = result
			show_plan()
		elif shown.is_empty(): show_plan()
	if _asked != _serial and is_visible_in_tree():
		_asked = _serial
		_worker = Thread.new()
		if _worker.start(_look.bind(plan.duplicate(true), Days.definition(day_id))) != OK: _worker = null; say("The check could not be started.")

## On the thread.
static func _look(of: Dictionary, running: Dictionary) -> Dictionary:
	var roads := Roads.model()
	var held := StartRoads.of_day(running)
	var out := {}
	if held.ok: out = Check.look(roads, of, held)
	else: out = {ok = false, stops = [], route = {state = "bad", text = held.reason, offers = []}}
	return {model = roads, day = held, result = out}

func checking() -> bool: return result.is_empty()

# --- Drawing --------------------------------------------------------------------------

func show_plan() -> void:
	_drawing = true
	_title.text = Check.title(model, plan) if not model.is_empty() else "Custom service"
	_under.text = "%s%s" % [plan.id, "  ·  not saved" if changed else ""]
	_buttons.mine.text = "My services  %d" % kept.services.size() if not kept.services.is_empty() else "My services"
	for column in [_train, _stops, _checks]:
		for child in column.get_children(): column.remove_child(child); child.queue_free()
	_show_train(); _show_stops(); _show_checks()
	for key in ["drive", "ride"]: _buttons[key].disabled = not result.get("ok", false)
	for key in ["save", "copy"]: _buttons[key].disabled = plan.stops.size() < 2
	_drawing = false
	focus_kept(); _show_hints()

## Some air before the next group of a column, but not at its top.
func _gap(column: VBoxContainer) -> void:
	if column.get_child_count() == 0: return
	var air := Control.new(); air.custom_minimum_size.y = 8; column.add_child(air)

func _field(caption: String, value: String, note: String, key: String, action: Callable) -> void:
	_gap(_train)
	Look.kicker(_train, caption, Look.MUTED)
	var b := _button(_train, value, action, key); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not note.is_empty(): _wrapped(_train, note)

func _show_train() -> void:
	var row := Consists.find(plan.rake)
	var t := Consists.train(row) if not row.is_empty() else null
	_field("Train", row.get("name", "Choose a train"), "%d m  ·  up to %d km/h" % [ceili(t.length), roundi(t.max_speed * 3.6)] if t != null else "", "rake", pick_rake)
	_field("Service type", Rules.type_of(plan.type).name, "", "type", pick_type)
	var value := Rules.priority(plan)
	_field("Priority", "%d  ·  %s" % [value, "from the type" if int(plan.priority) == 0 else "your own"], Rules.priority_words(value), "priority", pick_priority)
	_field("Name", plan.name if not str(plan.name).is_empty() else "From start and end", "", "name", type_name)

func _show_stops() -> void:
	var stops: Array = plan.stops
	var rows: Array = shown.get("stops", []) if shown.get("stops", []).size() == stops.size() else []
	var grid := GridContainer.new(); grid.columns = 4; grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 8); _stops.add_child(grid)
	for heading in ["Stops", "Arrival", "Departure", "Stand"]:
		var l := Look.kicker(grid, heading, Look.ACCENT if heading == "Stops" else Look.MUTED)
		if heading != "Stops": l.custom_minimum_size.x = 104
	for i in stops.size():
		var s: Dictionary = stops[i]
		var made: Dictionary = rows[i] if not rows.is_empty() and rows[i].code == s.code else {}
		var last := i == stops.size() - 1
		var name: String = model.stations[s.code].name if not model.is_empty() and model.stations.has(s.code) else s.code
		var place := VBoxContainer.new(); place.size_flags_horizontal = SIZE_EXPAND_FILL; place.add_theme_constant_override("separation", 2); grid.add_child(place)
		var b := _button(place, "%d   %s" % [i + 1, name], pick_station.bind(i), "stop:%d:name" % i); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var arrival := int(made.get("arr", s.arr)); var stand := int(made.get("stand", s.stand))
		if i == 0: _time(grid, "", "", Look.FAINT); _time(grid, _clock(int(s.arr), i, "dep"), "stop:0:dep", Look.TEXT)
		else:
			var tint: Color = Look.MUTED if int(s.arr) < 0 else (Look.GOLD if arrival != int(s.arr) else Look.TEXT)
			_time(grid, _clock(arrival, i, "arr"), "stop:%d:arr" % i, tint)
			_time(grid, "" if last else _clock(arrival + stand if arrival >= 0 else -1, i, "dep"), "" if last else "stop:%d:dep" % i, tint)
		_time(grid, "" if i == 0 or last else ("%d min" % stand if editing.get("stop") != i or editing.field != "stand" else "‹ %d min ›" % int(s.stand)), "" if i == 0 or last else "stop:%d:stand" % i, Look.GOLD if stand > int(s.stand) and not made.is_empty() else Look.TEXT)
		var notes := []
		if i == 0:
			var row := HBoxContainer.new(); place.add_child(row)
			var road := str(made.get("road", plan.road))
			var platform := Check.platform(model, road) if model.get("roads", {}).has(road) else "Platform"
			var p := _button(row, platform if not str(plan.road).is_empty() else "Any free platform" + ("  ·  %s" % platform.to_lower() if model.get("roads", {}).has(road) else ""), pick_platform, "platform")
			p.custom_minimum_size.y = 34; p.add_theme_font_size_override("font_size", Look.SMALL)
		if made.get("reverse", false): notes.append("The train turns round here.")
		if i > 0 and int(s.arr) >= 0 and arrival > int(s.arr): notes.append("You asked for %s. %s is the earliest." % [Check.hhmm(s.arr), Check.hhmm(arrival)])
		if not notes.is_empty(): _wrapped(place, "  " + " ".join(notes), Look.SMALL, Look.GOLD)
	var add := _button(_stops, "+  Choose where it starts" if stops.is_empty() else "+  Add the next stop", add_stop.bind(-1), "start" if stops.is_empty() else "add")
	add.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if not rows.is_empty():
		_summary = _wrapped(_stops, "Arrives %s%s at %s  ·  %s  ·  %.0f km" % [Check.hhmm(shown.stops[-1].arr), " the next day" if int(shown.stops[-1].arr) >= 1440 else "", shown.stops[-1].name, _hours(int(shown.minutes)), shown.km], Look.BODY, Look.TEXT)
		_wrapped(_stops, "Times in grey are the earliest possible. Choose one to set your own.")

func _time(grid: GridContainer, text: String, key: String, tint: Color) -> void:
	if key.is_empty():
		Look.label(grid, "", Look.BODY); return
	var b := _button(grid, text, edit.bind(key), key); b.custom_minimum_size.x = 104; b.size_flags_vertical = SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", Look.figures(600))
	if not editing.is_empty() and key == "stop:%d:%s" % [editing.stop, editing.field]: tint = Look.TEXT
	for state in ["font_color", "font_hover_color", "font_focus_color"]: b.add_theme_color_override(state, tint)

func _clock(minutes: int, i: int, field: String) -> String:
	if editing.get("stop") == i and editing.field == field:
		return "‹ %s ›" % (editing.typed + "––––".substr(editing.typed.length()) if not editing.typed.is_empty() else Check.hhmm(_edited()))
	return Check.hhmm(minutes) if minutes >= 0 else "––:––"

static func _hours(minutes: int) -> String:
	return "%d min" % minutes if minutes < 60 else "%d h %02d min" % [minutes / 60, minutes % 60]

func _show_checks() -> void:
	Look.kicker(_checks, "Checks" if not checking() else "Checking…", Look.ACCENT if not checking() else Look.MUTED)
	for part: Array in PARTS:
		var said: Dictionary = shown.get(part[0], {state = "waits", text = "", offers = []})
		_gap(_checks)
		var line := HBoxContainer.new(); line.add_theme_constant_override("separation", 10); _checks.add_child(line)
		var tint: Color = DOTS[said.state] if not checking() else Look.FAINT
		Look.label(line, "●", Look.BODY, tint)
		var name := Look.label(line, part[1], Look.BODY); name.add_theme_font_override("font", Look.font(600))
		_wrapped(_checks, said.text if not str(said.text).is_empty() else "Not checked yet.", Look.SMALL + 1, Look.TEXT if said.state == "bad" else Look.MUTED)
		if checking(): continue
		for k in said.offers.size():
			var b := _button(_checks, said.offers[k].text, take.bind(said.offers[k].set), "offer:%s:%d" % [part[0], k]); b.size_flags_horizontal = SIZE_EXPAND_FILL
	Look.divider(_checks)
	if Rules.is_high(Rules.priority(plan)) and not str(plan.rake).begins_with("vb"): _wrapped(_checks, "Priority %d: every other train gives way to yours, whatever its speed." % Rules.priority(plan), Look.SMALL, Look.GOLD)
	_wrapped(_checks, CAUTION)

func _show_hints() -> void:
	var hints := []
	if not editing.is_empty():
		hints = [["◄ ►", "← →", "One minute"], ["▲ ▼", "↑ ↓", "Ten minutes"], ["", "0–9", "Type it"], ["A", "Enter", "Done"], ["B", "Esc", "Leave as it was"]]
		if editing.field != "stand" and int(editing.stop) > 0: hints.insert(3, ["Y", "Del", "Earliest"])
	else:
		hints = [["A", "Enter", "Change"], ["X", "Ins", "Add stop"]]
		if _stop_chosen() >= 0: hints.append_array([["Y", "Del", "Remove"], ["LB / RB", "Ctrl ↑ ↓", "Move stop"]])
		hints.append_array([["Start", "F5", "Drive"], ["B", "Esc", "Back"]])
	Picker.caps(_hints, hints)

# --- Focus --------------------------------------------------------------------------------

func _with_key(key: String) -> Control:
	if key.is_empty(): return null
	if _buttons.has(key): return _buttons[key]
	for column in [_train, _stops, _checks]:
		for b in column.find_children("*", "Button", true, false):
			if b.get_meta("key", "") == key: return b
	return null

func focus_kept() -> void:
	if not is_visible_in_tree() or picker.visible: return
	var b := _with_key(_focus)
	if b == _buttons.drive and b.disabled and not checking(): # an offer was taken and more is wrong
		for part: Array in PARTS:
			if _with_key("offer:%s:0" % part[0]) != null: b = _with_key("offer:%s:0" % part[0]); break
	if b == null and _focus.begins_with("stop:"): b = _with_key("stop:%d:name" % mini(int(_focus.get_slice(":", 1)), plan.stops.size() - 1))
	if b == null: b = _with_key("add")
	if b == null: b = _with_key("start")
	if b != null and not b.has_focus(): b.grab_focus()
	if b != null and not _moving: _moving = true; _into_view.call_deferred()

## The rows are new after every change, and have their places only a frame later.
func _into_view() -> void:
	_moving = false
	if not is_inside_tree(): return
	await get_tree().process_frame
	if not is_inside_tree(): return
	var b := get_viewport().gui_get_focus_owner()
	if b == null or not is_ancestor_of(b): return
	for column in [_train, _stops, _checks]:
		if column.is_ancestor_of(b): column.get_parent().get_parent().ensure_control_visible(b)

## The stop the focus is on, -1 when it is elsewhere.
func _stop_chosen() -> int:
	if _focus == "platform": return 0
	return int(_focus.get_slice(":", 1)) if _focus.begins_with("stop:") else -1

## The controller's direction, from here or from the front page's stick.
func navigate(direction: Vector2i) -> void:
	if picker.visible: picker.navigate(direction); return
	if not editing.is_empty(): nudge(direction.x if direction.x != 0 else -direction.y * 10); return
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or not is_ancestor_of(focus): focus_kept(); return
	var side := SIDE_RIGHT if direction.x > 0 else SIDE_LEFT if direction.x < 0 else SIDE_BOTTOM if direction.y > 0 else SIDE_TOP
	var next := focus.find_valid_focus_neighbor(side)
	if next != null and is_ancestor_of(next): next.grab_focus()

# --- Changing the plan ------------------------------------------------------------------------

func pick_rake() -> void:
	var rows := Consists.offered().map(func(r):
		var t := Consists.train(r)
		return {text = r.name, note = "%d m, up to %d km/h" % [ceili(t.length), roundi(t.max_speed * 3.6)], value = r.id})
	picker.open("Train", rows, plan.rake, func(id):
		# The type follows the train until the player has chosen one of their own.
		if plan.type == Consists.find(plan.rake).get("type", ""): plan.type = Consists.find(id).type
		plan.rake = id; touch())

func pick_type() -> void:
	picker.open("Service type", Rules.TYPES.map(func(r): return {text = r.name, note = "Priority %d. %s" % [r.priority, Rules.priority_words(r.priority)], value = r.id}), plan.type,
		func(id): plan.type = id; touch())

func pick_priority() -> void:
	var rows := [{text = "From the service type", note = str(Rules.type_of(plan.type).priority), value = 0}]
	for value in range(100, 0, -5) + [1]:
		if Rules.most_priority(plan, value) == value: rows.append({text = str(value), note = Rules.priority_words(value), value = value})
	picker.open("Priority", rows, int(plan.priority), func(value): plan.priority = value; touch())

func type_name() -> void:
	picker.ask("Name", str(plan.name), "Leave it empty to name the service after its start and end.", func(text): plan.name = Services.words(text); touch())

func pick_platform() -> void:
	if model.is_empty(): return
	var rows := [{text = "Any free platform", note = "", value = ""}]
	var t := Consists.train(Consists.find(plan.rake))
	for road: String in model.stations[plan.stops[0].code].roads:
		if not model.roads[road].face: continue
		var by: Array = StartRoads.in_the_way(day, road, float(plan.stops[0].arr) * 60.0) if day.get("ok", false) else []
		var note := "%d m" % int(Roads.capacity(model, road))
		if Roads.capacity(model, road) < t.length: note += ", too short"
		elif not by.is_empty(): note += ", taken by %s" % by[2]
		else: note += ", free"
		rows.append({text = Check.platform(model, road), note = note, value = road})
	picker.open("Start platform at " + model.stations[plan.stops[0].code].name, rows, plan.road, func(road): plan.road = road; touch())

## Every station a train can call at, line by line. `end`: only those a journey can start or end at.
func _stations(end: bool) -> Array:
	var rows := []
	for code: String in model.order:
		if not (Check.terminal(model, code) if end else Check.callable(model, code)): continue
		var s: Dictionary = model.stations[code]
		var line: String = "Kozhikode – Ernakulam" if s.north else ("Ernakulam – Nagercoil" if s.line.is_empty() else Words.line_name(s.line))
		rows.append({text = s.name, note = code + ("  ·  halt" if s.halt else ""), value = code, group = line})
	return rows

func pick_station(i: int) -> void:
	if model.is_empty(): return
	picker.open("Start" if i == 0 else "Stop %d" % (i + 1), _stations(i == 0), plan.stops[i].code, func(code):
		if code == plan.stops[i].code: return
		plan.stops[i] = _stop(code, plan.stops[i].arr if i == 0 else -1)
		if i == 0: plan.road = ""
		touch(), true)

## A new stop after `after` (-1: at the end).
func add_stop(after: int = -1) -> void:
	if model.is_empty(): say("Reading the railway…"); return
	if plan.stops.size() >= Rules.MOST_STOPS: say("At most %d stops." % Rules.MOST_STOPS); return
	var at: int = plan.stops.size() if after < 0 else after + 1
	var near: String = plan.stops[at - 1].code if at > 0 else FIRST
	picker.open("Where does it start?" if at == 0 else "Stop after " + model.stations[near].name, _stations(at == 0), near, func(code):
		plan.stops.insert(at, _stop(code, 480 if at == 0 else -1))
		_focus = "add" if at == plan.stops.size() - 1 else "stop:%d:name" % at
		touch(), true)

func _stop(code: String, arr: int) -> Dictionary:
	var s: Dictionary = model.stations[code]
	return {code = code, arr = arr, stand = Rules.STAND_HALT if s.halt else (Rules.STAND_MAJOR if s.major else Rules.STAND)}

func remove_stop(i: int) -> void:
	if i < 0 or i >= plan.stops.size(): return
	var first: int = plan.stops[0].arr
	plan.stops.remove_at(i)
	if i == 0:
		plan.road = ""
		if not plan.stops.is_empty(): plan.stops[0].arr = first
	_focus = "stop:%d:name" % mini(i, plan.stops.size() - 1) if not plan.stops.is_empty() else "start"
	touch()

## Stop i one place on; both then come as soon as they can.
func move_stop(i: int, by: int) -> void:
	var j := i + by
	if i < 0 or j < 0 or j >= plan.stops.size(): return
	var first: int = plan.stops[0].arr
	var moved: Dictionary = plan.stops[i]; plan.stops[i] = plan.stops[j]; plan.stops[j] = moved
	for k in [i, j]: plan.stops[k].arr = first if k == 0 else -1
	if mini(i, j) == 0: plan.road = ""
	_focus = "stop:%d:name" % j
	touch()

## What an offer of the check asks for.
func take(set: Dictionary) -> void:
	if set.has("dep"): _leave_at(int(set.dep))
	if set.has("road"): plan.road = set.road
	if set.has("insert"): plan.stops.insert(int(set.at), _stop(set.insert, -1))
	_focus = "drive"
	touch()

## A new departure: the arrivals the player has asked for move with it.
func _leave_at(minutes: int) -> void:
	var by: int = minutes - int(plan.stops[0].arr)
	plan.stops[0].arr = minutes
	for i in range(1, plan.stops.size()):
		if int(plan.stops[i].arr) >= 0: plan.stops[i].arr = maxi(0, int(plan.stops[i].arr) + by)

# --- Times ----------------------------------------------------------------------------------------

func edit(key: String) -> void:
	if not editing.is_empty(): done_editing(true); return
	var i := int(key.get_slice(":", 1)); var field := key.get_slice(":", 2)
	var made: Dictionary = shown.stops[i] if shown.get("stops", []).size() == plan.stops.size() else {}
	var value := int(plan.stops[i].stand) if field == "stand" else (int(plan.stops[0].arr) if i == 0 else int(made.get("arr" if field == "arr" else "dep", -1)))
	if value < 0: return # not known yet
	_focus = key; editing = {stop = i, field = field, value = value, was = int(plan.stops[i].stand), typed = "", arrival = int(made.get("arr", plan.stops[i].arr))}
	show_plan()

func _edited() -> int: return int(editing.value)

func nudge(by: int) -> void:
	editing.typed = ""
	editing.value = clampi(int(editing.value) + by, 1, Rules.MOST_STAND) if editing.field == "stand" else maxi(0, int(editing.value) + by)
	if int(editing.stop) == 0: editing.value = posmod(int(editing.value), 1440)
	_live()

func _type(digit: String) -> void:
	if editing.field == "stand":
		editing.typed = (editing.typed + digit).right(3); editing.value = clampi(int(editing.typed), 1, Rules.MOST_STAND); _live(); return
	editing.typed += digit
	if editing.typed.length() == 4:
		var minutes := int(editing.typed.left(2)) * 60 + int(editing.typed.right(2))
		var good: bool = int(editing.typed.left(2)) < 24 and int(editing.typed.right(2)) < 60
		editing.typed = ""
		if good:
			# Past midnight: the first such time that is not long before the stop can be reached.
			var i := int(editing.stop)
			if i > 0:
				while minutes < int(plan.stops[0].arr): minutes += 1440
			editing.value = minutes; done_editing(true); return
		say("There is no such time.")
	_live()

func _live() -> void:
	if editing.field == "stand": plan.stops[int(editing.stop)].stand = int(editing.value) if editing.typed.is_empty() or int(editing.typed) > 0 else 1
	show_plan()

func done_editing(keep: bool) -> void:
	var e := editing; editing = {}
	if not keep:
		if e.field == "stand": plan.stops[int(e.stop)].stand = int(e.was)
		show_plan(); return
	var i := int(e.stop)
	if i == 0: _leave_at(posmod(int(e.value), 1440))
	elif e.field == "arr": plan.stops[i].arr = int(e.value)
	elif e.field == "dep": plan.stops[i].stand = clampi(int(e.value) - int(e.arrival), 1, Rules.MOST_STAND)
	else: plan.stops[i].stand = int(e.value)
	touch()

func _earliest() -> void:
	var i := int(editing.stop); editing = {}
	if i > 0: plan.stops[i].arr = -1
	touch()

# --- My services --------------------------------------------------------------------------------------

func save(as_new: bool = false) -> void:
	if plan.stops.size() < 2: return
	if as_new: plan.id = Services.fresh(kept, day.get("ids", {})).id
	var fault := Services.keep(plan)
	kept = Services.load_all()
	if fault.is_empty(): changed = false
	show_plan(); say(fault if not fault.is_empty() else "Saved in My services as %s." % plan.id)

func open_mine() -> void:
	if kept.services.is_empty(): say("No services saved yet."); return
	var rows: Array = kept.services.map(func(p): return {text = Check.title(model, p) if not model.is_empty() else p.id,
		note = "%s  ·  %s  ·  %d stops  ·  %s" % [p.id, Check.hhmm(p.stops[0].arr) if not p.stops.is_empty() else "", p.stops.size(), str(Consists.find(p.rake).get("name", p.rake)).get_slice(",", 0)], value = p.id})
	picker.open("My services", rows, plan.id, _open_kept, false, _delete_kept)

func _open_kept(id: String) -> void:
	for p: Dictionary in kept.services:
		if p.id == id: show_kept(p); return

func _delete_kept(id: String) -> void:
	var fault := Services.remove(id); kept = Services.load_all()
	if plan.id == id: changed = true
	show_plan(); say(fault if not fault.is_empty() else "%s deleted." % id)
	if not kept.services.is_empty(): open_mine()

func start(passenger: bool) -> void:
	if not result.get("ok", false): say("Not ready yet: see the checks."); return
	play.emit(Check.row(model, plan, result), passenger)

func back() -> void:
	if picker.visible: picker.back()
	elif not editing.is_empty(): done_editing(false)
	else: closed.emit()

# --- Keys and buttons -----------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if picker.visible: return # it takes its own
	if Picker.touched(event): _show_hints()
	if event is InputEventJoypadButton:
		if event.pressed: pad_button(event.button_index)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and key(event): get_viewport().set_input_as_handled()

func pad_button(button: int) -> void:
	match button:
		JOY_BUTTON_DPAD_UP: navigate(Vector2i.UP)
		JOY_BUTTON_DPAD_DOWN: navigate(Vector2i.DOWN)
		JOY_BUTTON_DPAD_LEFT: navigate(Vector2i.LEFT)
		JOY_BUTTON_DPAD_RIGHT: navigate(Vector2i.RIGHT)
		JOY_BUTTON_B: back()
		JOY_BUTTON_A:
			if not editing.is_empty(): done_editing(true); return
			var focus := get_viewport().gui_get_focus_owner()
			if focus is Button and is_ancestor_of(focus) and not focus.disabled: focus.pressed.emit()
		JOY_BUTTON_Y:
			if editing.is_empty(): remove_stop(_stop_chosen())
			elif editing.field != "stand": _earliest()
		_:
			if not editing.is_empty(): return
			match button:
				JOY_BUTTON_X: add_stop(_stop_chosen())
				JOY_BUTTON_LEFT_SHOULDER: move_stop(_stop_chosen(), -1)
				JOY_BUTTON_RIGHT_SHOULDER: move_stop(_stop_chosen(), 1)
				JOY_BUTTON_START: start(false)

## True when the key is used here; the others are the engine's (arrows, Tab, Enter on a button).
func key(event: InputEventKey) -> bool:
	if not editing.is_empty():
		match event.keycode:
			KEY_LEFT: nudge(-10 if event.shift_pressed else -1)
			KEY_RIGHT: nudge(10 if event.shift_pressed else 1)
			KEY_UP: nudge(10)
			KEY_DOWN: nudge(-10)
			KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_SPACE: done_editing(true)
			KEY_ESCAPE: done_editing(false)
			KEY_DELETE, KEY_BACKSPACE: if editing.field != "stand": _earliest()
			_:
				var digit := char(event.unicode) if event.unicode > 0 else ""
				if digit.is_valid_int() and digit.length() == 1: _type(digit)
		return true
	match event.keycode:
		KEY_ESCAPE: back()
		KEY_INSERT: add_stop(_stop_chosen())
		KEY_DELETE: remove_stop(_stop_chosen())
		KEY_F5: start(false)
		KEY_UP, KEY_DOWN:
			if not event.ctrl_pressed: return false
			move_stop(_stop_chosen(), -1 if event.keycode == KEY_UP else 1)
		_: return false
	return true
