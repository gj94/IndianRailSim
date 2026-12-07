extends RefCounted
## The open document, its undo and redo, and what is selected. Every change to the
## document goes through edit(): one undo step each, a copy of the document before it.
## Undoing back to the saved state makes the document clean again.

signal changed
signal selection_changed
signal file_changed

const UNDO_LIMIT := 300

var doc: Dictionary = {}
var path := ""
var dirty := false
## The selected service's index (-1 for none) and the call the cursor is on.
var selected := -1
var selected_call := -1

var _undo: Array = []
var _redo: Array = []
## Each state of the document has a number; the saved one's is kept.
var _version := 0
var _next_version := 1
var _saved_version := 0


func reset(new_doc: Dictionary, new_path := "") -> void:
	doc = new_doc
	if not doc.has("services"):
		doc.services = []
	path = new_path
	_undo.clear()
	_redo.clear()
	_version = _next_version
	_next_version += 1
	_saved_version = _version
	dirty = false
	selected = 0 if not doc.services.is_empty() else -1
	selected_call = -1
	file_changed.emit()
	changed.emit()
	selection_changed.emit()


## Runs `fn(doc)` as one undoable step called `label`. With `select_result`, the service
## index fn returns is selected. Returns what fn returned.
func edit(label: String, fn: Callable, select_result := false) -> Variant:
	var before := {"doc": doc.duplicate(true), "label": label, "selected": selected, "selected_call": selected_call, "version": _version}
	var result = fn.call(doc)
	if doc == before.doc:
		return result
	_undo.append(before)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_version = _next_version
	_next_version += 1
	if select_result and typeof(result) == TYPE_INT and result >= 0 and result < doc.services.size():
		selected = result
		selected_call = -1
	selected = clampi(selected, -1, doc.services.size() - 1)
	if selected < 0 and not doc.services.is_empty():
		selected = 0
	_changed()
	return result


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo_label() -> String:
	return _undo[-1].label if can_undo() else ""


func redo_label() -> String:
	return _redo[-1].label if can_redo() else ""


func undo() -> bool:
	return _step(_undo, _redo)


func redo() -> bool:
	return _step(_redo, _undo)


func _step(from: Array, to: Array) -> bool:
	if from.is_empty():
		return false
	var entry: Dictionary = from.pop_back()
	to.append({"doc": doc, "label": entry.label, "selected": selected, "selected_call": selected_call, "version": _version})
	doc = entry.doc
	_version = entry.version
	selected = clampi(entry.selected, -1, doc.services.size() - 1)
	selected_call = entry.selected_call
	_changed()
	return true


func _changed() -> void:
	var was_dirty := dirty
	dirty = _version != _saved_version
	if was_dirty != dirty:
		file_changed.emit()
	changed.emit()
	selection_changed.emit()


func mark_saved(new_path: String) -> void:
	path = new_path
	_saved_version = _version
	dirty = false
	file_changed.emit()


func select(index: int, call := -1) -> void:
	index = clampi(index, -1, doc.services.size() - 1)
	if index == selected and call == selected_call:
		return
	selected = index
	selected_call = call
	selection_changed.emit()


func service() -> Dictionary:
	if selected < 0 or selected >= doc.services.size():
		return {}
	return doc.services[selected]


func title() -> String:
	var name: String = doc.get("name", "")
	if name.is_empty():
		name = "Untitled"
	return name
