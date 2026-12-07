extends VBoxContainer
## Every finding of the document, errors first: click one to go to its cell, click its
## "Apply" to take its suggestion. The simulation's findings are listed after the quick
## checks', and marked as old once the document has changed since that run. One Tree, so
## a thousand findings cost no more than a few (only the rows in view are drawn).

const Style := preload("res://tools/tt_builder/app/style.gd")

const COL_SEVERITY := 0
const COL_PLACE := 1
const COL_MESSAGE := 2
const COL_APPLY := 3
## Rows listed at most (errors first, so the ones that matter are there); "Selected
## service only" narrows the list to one service.
const SHOW_LIMIT := 300

var app
var title: Label
var only_selected: CheckBox
var tree: Tree
## The findings shown, in order (for the tests).
var shown: Array = []
var _counts := {0: 0, 1: 0, 2: 0}


func setup(the_app) -> void:
	app = the_app
	var bar := HBoxContainer.new()
	add_child(bar)
	title = Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	only_selected = CheckBox.new()
	only_selected.text = "Selected service only"
	only_selected.focus_mode = Control.FOCUS_NONE
	only_selected.toggled.connect(func(_on): refresh())
	bar.add_child(only_selected)
	tree = Tree.new()
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.columns = 4
	tree.select_mode = Tree.SELECT_ROW
	tree.scroll_horizontal_enabled = false
	var columns := [[78, false], [170, false], [200, true], [70, false]]
	for c in columns.size():
		tree.set_column_custom_minimum_width(c, columns[c][0])
		tree.set_column_expand(c, columns[c][1])
		tree.set_column_clip_content(c, true)
	tree.item_mouse_selected.connect(_on_item_clicked)
	tree.item_activated.connect(_on_item_activated)
	add_child(tree)


static func _rank(f: Dictionary) -> int:
	match f.get("severity", ""):
		"error":
			return 0
		"warn", "warning":
			return 1
	return 2


func refresh() -> void:
	tree.clear()
	var root := tree.create_item()
	# Errors, warnings, notes; each in the document's order (services indexed once here).
	var services: Array = app.model.doc.get("services", [])
	var index := {}
	for i in services.size():
		index[services[i].id] = i
	var keyed := []
	for f in app.findings:
		keyed.append([_rank(f) * 100000000 + int(index.get(str(f.get("service", "")), -1)) * 10000 + int(f.get("call_index", -1)), f])
	keyed.sort_custom(func(a, b): return a[0] < b[0])
	var all: Array = keyed.map(func(k): return k[1])
	var sim: Array = app.sim_findings
	var selected_id: String = app.model.service().get("id", "")
	shown = []
	_counts = {0: 0, 1: 0, 2: 0}
	for f in all:
		_counts[_rank(f)] += 1
	var more := 0
	for list in [all, sim]:
		for f in list:
			if only_selected.button_pressed and f.get("service", "") != selected_id:
				continue
			if shown.size() >= SHOW_LIMIT:
				more += 1
				continue
			shown.append(f)
			_add(root, f, list == sim, services, index)
	if more > 0:
		var rest := tree.create_item(root)
		rest.set_text(COL_MESSAGE, "... and %d more (\"Selected service only\" shows one service's)" % more)
		rest.set_custom_color(COL_MESSAGE, Style.DIM)
		for c in tree.columns:
			rest.set_selectable(c, false)
	if shown.is_empty() and app.backend.has_catalogue():
		var none := tree.create_item(root)
		none.set_text(COL_MESSAGE, "No findings." if not app.model.doc.get("services", []).is_empty() else "No services yet.")
		none.set_custom_color(COL_MESSAGE, Style.OK)
		for c in tree.columns:
			none.set_selectable(c, false)
	update_title()


func update_title() -> void:
	var text := "Findings: %d errors, %d warnings" % [_counts[0], _counts[1]]
	if _counts[2] > 0:
		text += ", %d notes" % _counts[2]
	var sim: Array = app.sim_findings
	if not sim.is_empty():
		text += "; %d from the simulation%s" % [sim.size(), " (before the last edits)" if app.sim_stale else ""]
	if not app.backend.has_catalogue():
		text = "Findings: waiting for the station catalogue"
	elif app.checking():
		text += "   (checking...)"
	title.text = text


func _add(root: TreeItem, f: Dictionary, from_sim: bool, services: Array, index: Dictionary) -> void:
	var item := tree.create_item(root)
	var sev: String = str(f.get("severity", "info"))
	item.set_text(COL_SEVERITY, {"error": "Error", "warn": "Warning", "warning": "Warning"}.get(sev, "Note"))
	item.set_custom_color(COL_SEVERITY, Style.severity_color(sev))
	# Where: "S101  #8 KUC" (the service, the call's number and station).
	var id := str(f.get("service", ""))
	var at := int(f.get("call_index", -1))
	var place := id
	var k: int = index.get(id, -1)
	if k >= 0 and at >= 0 and at < services[k].calls.size():
		place = "%s  #%d %s" % [id, at + 1, services[k].calls[at].station]
	item.set_text(COL_PLACE, place)
	item.set_tooltip_text(COL_PLACE, "Click to go to the cell")
	var message := str(f.get("message", ""))
	if from_sim:
		message += "  [simulation%s]" % (", before the last edits" if app.sim_stale else "")
	item.set_text(COL_MESSAGE, message)
	item.set_tooltip_text(COL_MESSAGE, message)
	var suggestion = f.get("suggestion", {})
	if suggestion is Dictionary and not suggestion.is_empty() and not from_sim:
		item.set_text(COL_APPLY, "Apply")
		item.set_custom_color(COL_APPLY, Style.INFO)
		item.set_tooltip_text(COL_APPLY, "Set " + ", ".join(suggestion.keys().map(func(k): return "%s %s" % [k, app.backend.time_text(int(suggestion[k])) if k in ["arr", "dep"] else str(suggestion[k])])))
	item.set_metadata(COL_SEVERITY, f)


## A click: on "Apply", take the suggestion; anywhere else, go to the cell.
func _on_item_clicked(at: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	var item := tree.get_selected()
	if item == null or item.get_metadata(COL_SEVERITY) == null:
		return
	var f: Dictionary = item.get_metadata(COL_SEVERITY)
	# Both rebuild this list: after the click is done with.
	if tree.get_column_at_position(at) == COL_APPLY and not item.get_text(COL_APPLY).is_empty():
		app.call_deferred("apply_finding", f)
	else:
		app.call_deferred("jump_to_finding", f)


## Enter on a row (or a double click) goes to its cell.
func _on_item_activated() -> void:
	var item := tree.get_selected()
	if item != null and item.get_metadata(COL_SEVERITY) != null:
		app.call_deferred("jump_to_finding", item.get_metadata(COL_SEVERITY))


## The tree row of the `n`th finding shown (for the tests).
func row(n: int) -> TreeItem:
	var root := tree.get_root()
	return root.get_child(n) if root != null and n < root.get_child_count() else null
