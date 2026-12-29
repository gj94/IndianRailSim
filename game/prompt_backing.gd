extends Control
## The dark backing of the walker's prompt (game/train_walk.gd `_prompt`, a label as wide as the
## window): as wide as what it says, so that it reads over a pale floor as over a dark coach.
const UI := preload("res://game/menu_theme.gd")
const AROUND := Vector2(18, 9)
var _said := ""
var _room := Vector2.ZERO
var _box := UI.glass(0, .82)

## Behind `label`, once.
static func put(label: Label) -> void:
	if label == null or label.has_node("Backing"): return
	var backing = new()
	backing.name = "Backing"; backing.show_behind_parent = true; backing.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_child(backing)
	backing.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _process(_delta: float) -> void:
	var label: Label = get_parent()
	if label.text == _said and label.size == _room: return
	_said = label.text; _room = label.size
	queue_redraw()

func _draw() -> void:
	var rect := area(get_parent())
	if rect.has_area(): draw_style_box(_box, rect)

## Where it lies, in the label's own frame.
static func area(label: Label) -> Rect2:
	if label.text.strip_edges().is_empty(): return Rect2()
	var said := label.get_theme_font("font").get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, label.size.x, label.get_theme_font_size("font_size"))
	var size := said + AROUND * 2.0
	return Rect2((label.size - size) * .5, size)
