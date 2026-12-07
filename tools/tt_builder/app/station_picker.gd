extends PanelContainer
## The list of stations under a station cell as you type (code or name). It never takes
## the keyboard: the cell keeps it, and moves through the list with Up and Down; Enter or
## Tab takes the highlighted station, Escape closes the list. A click takes one too.

signal clicked(code: String)

const LIMIT := 14

var backend
var list: ItemList
## The cell the list is open under (null when closed).
var owner_edit: LineEdit = null
## The text the list was made for.
var query := ""


func _init() -> void:
	top_level = true
	visible = false
	z_index = 100
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Opaque, with a border, over the rows below it.
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.13, 0.14, 0.17)
	box.border_color = Color(0.45, 0.62, 0.95)
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(4)
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 6
	add_theme_stylebox_override("panel", box)
	list = ItemList.new()
	list.focus_mode = Control.FOCUS_NONE
	list.custom_minimum_size = Vector2(380, 0)
	list.auto_height = true
	list.max_columns = 1
	list.allow_reselect = true
	list.item_clicked.connect(_on_item_clicked)
	add_child(list)


## Opens (or refreshes) the list under `edit` with the stations matching `text`.
func show_for(edit: LineEdit, text: String) -> void:
	owner_edit = edit
	query = text
	list.clear()
	if backend == null or not backend.has_catalogue():
		list.add_item("Loading the stations...")
		list.set_item_disabled(0, true)
	else:
		for s in backend.find_stations(text, LIMIT):
			var idx := list.add_item("%s   %s   %s" % [s.code, s.name, describe(s)])
			list.set_item_metadata(idx, s.code)
			if not s.get("passenger", true):
				list.set_item_custom_fg_color(idx, Color(0.65, 0.67, 0.7))
		if list.item_count == 0:
			list.add_item("No station matches \"%s\"" % text)
			list.set_item_disabled(0, true)
		elif list.item_count > 0:
			list.select(0)
	var rect := edit.get_global_rect()
	reset_size()
	global_position = Vector2(rect.position.x, rect.end.y + 2)
	# Above the cell when there is no room below.
	var bottom := get_viewport_rect().size.y
	if global_position.y + size.y > bottom and rect.position.y - size.y - 2 > 0:
		global_position.y = rect.position.y - size.y - 2
	visible = true


## "4 platforms", "halt", "cabin": what kind of place a station is.
static func describe(s: Dictionary) -> String:
	var kind := str(s.get("kind", "station"))
	if kind == "cabin" or not s.get("passenger", true):
		return "(cabin, no passengers)"
	var faces := 0
	for p in s.get("platforms", []):
		if p.get("platform", true):
			faces += 1
	var text := "(%d platform%s" % [faces, "" if faces == 1 else "s"]
	if kind == "halt" or s.get("halt", false):
		text += ", halt"
	return text + ")"


func close() -> void:
	visible = false
	owner_edit = null


func is_open_for(edit: LineEdit) -> bool:
	return visible and owner_edit == edit


func move(delta: int) -> void:
	if list.item_count == 0:
		return
	var at := 0
	var selected := list.get_selected_items()
	if not selected.is_empty():
		at = selected[0]
	at = clampi(at + delta, 0, list.item_count - 1)
	if list.is_item_disabled(at):
		return
	list.select(at)
	list.ensure_current_is_visible()


## The highlighted station's code, "" if none.
func current_code() -> String:
	var selected := list.get_selected_items()
	if selected.is_empty() or list.is_item_disabled(selected[0]):
		return ""
	return str(list.get_item_metadata(selected[0]))


func _on_item_clicked(index: int, _at: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT or list.is_item_disabled(index):
		return
	clicked.emit(str(list.get_item_metadata(index)))
