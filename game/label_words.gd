extends RefCounted
## What a 3D label says and how it looks, set from any thread.
##
## The engine lays a Label3D's words out on the main thread, by a deferred call its first setter asks for. A section's builder on a
## pool thread that went on setting size and colour meanwhile had the same label in two hands: "Index p_index = 0 is out of bounds"
## in Label3D::_shape(), a crash in about one journey in thirty (31 December 2026, .local/labels/race.gd makes one in seconds).
##
## So: `Words.put(label, &"text", "ERNAKULAM")` for everything that is Label3D's own (OWN). On the main thread that sets it at once. On
## another it is written down, and the main thread sets it when that thread goes on to its next label, or when the label comes into the
## world, whichever is first. Place, name, visibility range and shadow are the node's and are set as ever.
## Nobody may read those properties of a label on a pool thread. tests/test_label_words.gd keeps the builders to it.
const OWN := ["text", "font", "font_size", "pixel_size", "modulate", "outline_size", "outline_modulate", "shaded", "double_sided", "billboard", "no_depth_test",
	"fixed_size", "width", "line_spacing", "offset", "horizontal_alignment", "vertical_alignment", "autowrap_mode", "alpha_cut", "alpha_scissor_threshold",
	"alpha_hash_scale", "alpha_antialiasing_mode", "alpha_antialiasing_edge", "texture_filter", "render_priority", "outline_render_priority", "uppercase",
	"language", "text_direction", "structured_text_bidi_override", "justification_flags", "autowrap_trim_flags"]
static var _lock := Mutex.new()
static var _open := {}      # thread -> [label's id, {property: value}]
static var _ready := {}     # label's id -> {property: value}: written down, to be set

static func put(label: Label3D, property: StringName, value: Variant) -> void:
	var thread := OS.get_thread_caller_id()
	if thread == OS.get_main_thread_id(): label.set(property, value); return
	var id := label.get_instance_id(); var done := 0; var fresh := false
	_lock.lock()
	var one = _open.get(thread)
	if one == null or one[0] != id:
		if one != null: done = one[0]; _close(one)
		one = [id, {}]; _open[thread] = one; fresh = true
	one[1][property] = value
	_lock.unlock()
	if done != 0: _say.call_deferred(done)
	if fresh and not label.has_meta(&"words"):
		label.set_meta(&"words", true)
		label.tree_entered.connect(_say.bind(id), CONNECT_ONE_SHOT)

static func _close(one: Array) -> void:
	if _ready.has(one[0]): (_ready[one[0]] as Dictionary).merge(one[1], true)
	else: _ready[one[0]] = one[1]

## On the main thread: everything written down for a label so far.
static func _say(id: int) -> void:
	_lock.lock()
	for thread: int in _open.keys():
		if _open[thread][0] == id and _finished(id): _close(_open[thread]); _open.erase(thread)
	var all: Dictionary = _ready.get(id, {})
	_ready.erase(id)
	_lock.unlock()
	if all.is_empty(): return
	var label = instance_from_id(id)
	if label == null: return     # (its section was dropped)
	for property: StringName in all: label.set(property, all[property])
## Its builder has let go of a label once it is in the world.
static func _finished(id: int) -> bool:
	var label = instance_from_id(id)
	return label == null or (label as Node).is_inside_tree()
