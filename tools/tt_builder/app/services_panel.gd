extends VBoxContainer
## The document's services: a filter (Ctrl+F), the list (id, name, route, times and how
## many findings), and add, duplicate, delete and move buttons. Delete and Alt+Up/Down
## work on the list from the keyboard; Enter goes to the selected service's calls.

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const Style := preload("res://tools/tt_builder/app/style.gd")

var app
var filter: LineEdit
var tree: Tree
var count_label: Label
var buttons := {}

var _refreshing := false


func setup(the_app) -> void:
	app = the_app
	custom_minimum_size.x = 380
	var title := HBoxContainer.new()
	add_child(title)
	var label := Label.new()
	label.text = "Services"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(label)
	count_label = Label.new()
	count_label.add_theme_color_override("font_color", Style.DIM)
	title.add_child(count_label)
	filter = LineEdit.new()
	filter.placeholder_text = "Filter: id, name, station or stock (Ctrl+F)"
	filter.clear_button_enabled = true
	filter.text_changed.connect(func(_t): refresh())
	filter.gui_input.connect(_on_filter_input)
	add_child(filter)
	tree = Tree.new()
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.columns = 5
	tree.column_titles_visible = true
	tree.select_mode = Tree.SELECT_ROW
	tree.scroll_horizontal_enabled = false
	var columns := [["ID", 60, false], ["Name", 80, true], ["From - to", 100, false], ["Dep", 58, false], ["!", 26, false]]
	for col in columns.size():
		tree.set_column_title(col, columns[col][0])
		tree.set_column_custom_minimum_width(col, columns[col][1])
		tree.set_column_expand(col, columns[col][2])
		tree.set_column_clip_content(col, true)
	tree.item_selected.connect(_on_item_selected)
	tree.gui_input.connect(_on_tree_input)
	add_child(tree)
	var row := HBoxContainer.new()
	add_child(row)
	for b in [["add", "New", "A new service (Ctrl+T)"], ["duplicate", "Duplicate", "A copy of the selected service (Ctrl+D)"],
			["delete", "Delete", "Delete the selected service (Delete in the list)"], ["up", "Up", "Move up (Alt+Up in the list)"], ["down", "Down", "Move down (Alt+Down in the list)"]]:
		var button := Button.new()
		button.text = b[1]
		button.tooltip_text = b[2]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
		buttons[b[0]] = button
	buttons.add.pressed.connect(app.add_service)
	buttons.duplicate.pressed.connect(app.duplicate_service)
	buttons.delete.pressed.connect(app.delete_service)
	buttons.up.pressed.connect(app.move_service.bind(-1))
	buttons.down.pressed.connect(app.move_service.bind(1))


## True when the service passes the filter: every word of it in the id, name, stock or
## one of its stations.
func matches(service: Dictionary, text: String) -> bool:
	var words := text.to_lower().split(" ", false)
	if words.is_empty():
		return true
	var hay: String = ("%s %s %s %s" % [service.id, service.name, service.stock, app.backend.stock_kind(service.stock)]).to_lower()
	for call in service.calls:
		hay += " " + str(call.station).to_lower()
	for word in words:
		if not hay.contains(word):
			return false
	return true


func refresh() -> void:
	_refreshing = true
	tree.clear()
	var root := tree.create_item()
	var services: Array = app.model.doc.get("services", [])
	var shown := 0
	var selected_item: TreeItem = null
	for i in services.size():
		var service: Dictionary = services[i]
		if not matches(service, filter.text):
			continue
		shown += 1
		var item := tree.create_item(root)
		item.set_metadata(0, i)
		item.set_text(0, service.id)
		item.set_text(1, service.name)
		item.set_tooltip_text(1, "%s\n%s" % [service.name, service.stock])
		var calls: Array = service.calls
		if not calls.is_empty():
			item.set_text(2, "%s - %s" % [calls[0].station, calls[-1].station])
		item.set_text(3, app.backend.time_text(Ops.first_departure(service)))
		item.set_custom_color(0, Style.kind_color(app.backend.stock_kind(service.stock)))
		var errors := 0
		var warnings := 0
		for f in app.findings_for(service.id):
			if f.get("severity", "") == "error":
				errors += 1
			elif f.get("severity", "") in ["warn", "warning"]:
				warnings += 1
		if errors + warnings > 0:
			item.set_text(4, str(errors + warnings))
			item.set_custom_color(4, Style.ERROR if errors > 0 else Style.WARN)
			item.set_tooltip_text(4, "%d errors, %d warnings" % [errors, warnings])
		if i == app.model.selected:
			selected_item = item
	if selected_item != null:
		selected_item.select(0)
		tree.scroll_to_item(selected_item)
	count_label.text = "%d" % services.size() if shown == services.size() else "%d of %d" % [shown, services.size()]
	var has: bool = app.model.selected >= 0
	buttons.duplicate.disabled = not has
	buttons.delete.disabled = not has
	buttons.up.disabled = not has or app.model.selected == 0
	buttons.down.disabled = not has or app.model.selected >= services.size() - 1
	_refreshing = false


## Highlights the selected service without rebuilding the list (and the buttons that
## depend on the selection).
func show_selection() -> void:
	var root := tree.get_root()
	if root == null:
		return
	_refreshing = true
	var found := false
	for item in root.get_children():
		if int(item.get_metadata(0)) == app.model.selected:
			if tree.get_selected() != item:
				item.select(0)
				tree.scroll_to_item(item)
			found = true
			break
	if not found:
		tree.deselect_all()
	var services: Array = app.model.doc.get("services", [])
	var has: bool = app.model.selected >= 0
	buttons.duplicate.disabled = not has
	buttons.delete.disabled = not has
	buttons.up.disabled = not has or app.model.selected == 0
	buttons.down.disabled = not has or app.model.selected >= services.size() - 1
	_refreshing = false


## The service index shown in list row `row` (-1 if none): for the tests.
func service_at_row(row: int) -> int:
	var root := tree.get_root()
	if root == null or row >= root.get_child_count():
		return -1
	return int(root.get_child(row).get_metadata(0))


func _on_item_selected() -> void:
	if _refreshing:
		return
	var item := tree.get_selected()
	if item != null:
		app.select_service(int(item.get_metadata(0)))


func _on_tree_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_DELETE:
			app.delete_service()
			accept_event()
		KEY_UP, KEY_DOWN:
			if event.alt_pressed:
				app.move_service(-1 if event.keycode == KEY_UP else 1)
				accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			app.focus_calls()
			accept_event()


func _on_filter_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_DOWN, KEY_ENTER, KEY_KP_ENTER]:
		tree.grab_focus()
		var root := tree.get_root()
		if tree.get_selected() == null and root != null and root.get_child_count() > 0:
			root.get_child(0).select(0)
		accept_event()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		filter.text = ""
		refresh()
		accept_event()
