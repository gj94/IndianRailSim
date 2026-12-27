extends Node
## Puts the real brake and the protection (game/cab_protection.gd) in the player's railway, and
## shows and sounds what they say in the cab: one panel low in the middle of the screen, and a
## tone while a warning waits to be acknowledged. K acknowledges (A on the controller).
## A child of the journey tools (game/journey_tools.gd), as the journey book is, so nothing in
## main.gd is needed.
const Protection := preload("res://game/cab_protection.gd")
const Look := preload("res://game/menu_theme.gd")
const KEY := KEY_K
const TONES := {warn = [780.0, .32], stop = [520.0, .5]} # Hz, seconds of one beat (half of it sounds)

var game
var equipment := Protection.new()
var panel: PanelContainer
var _title: Label
var _line: Label
var _key: Label
var _tone: AudioStreamPlayer
var _shown := {}
var _sounding := ""

static func of(owner):
	var tools = owner.get("journey_tools")
	return tools.get("cab") if tools != null else null

func _ready() -> void:
	equipment.load_level()
	process_physics_priority = -100 # before main.gd steps the railway
	_equip()

func _equip() -> void:
	if game != null and game.world != null and game.world.cab != equipment: game.world.cab = equipment

func _physics_process(_delta: float) -> void:
	_equip()

func _exit_tree() -> void:
	if _tone != null: _tone.stop()

func _process(_delta: float) -> void:
	var facts := {}
	if _in_cab(): facts = equipment.display(game.world, game.train)
	show_facts(facts)

## Whether what the cab says is the player's to see now.
func _in_cab() -> bool:
	if game == null or game.world == null or game.get("train") == null or game.get("hud") == null: return false
	if game.get("player_tied") == false or str(game.hud.modal) != "": return false
	if game.get("time_skip") != null and game.time_skip.running(): return false
	return not game.dispatcher._root.visible

func show_facts(facts: Dictionary) -> void:
	_sound("" if facts.is_empty() or game.paused else ("warn" if facts.tone == "warn" else ("stop" if facts.tone == "stop" and game.train.speed > 0.0 else "")))
	if facts == _shown: return
	_shown = facts
	if panel == null:
		if facts.is_empty(): return
		_build()
	panel.visible = not facts.is_empty()
	if facts.is_empty(): return
	var color: Color = {warn = Look.GOLD, brake = Look.GOLD, stop = Look.DANGER, control = Look.ACCENT}.get(facts.tone, Look.TEXT)
	var box := Look.glass(16, .92)
	box.border_color = color; box.set_border_width_all(0); box.border_width_left = 4
	panel.add_theme_stylebox_override("panel", box)
	_title.text = facts.title; _title.add_theme_color_override("font_color", color)
	_line.text = facts.line
	_key.visible = facts.ack
	_key.text = "A" if game.get("controller") != null and game.controller.controller_mode else "K"

func _build() -> void:
	panel = PanelContainer.new()
	panel.name = "CabWarnings"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.theme = Look.theme()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -290; panel.offset_right = 290; panel.offset_top = -214; panel.offset_bottom = -122
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var row := HBoxContainer.new(); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", Look.GAP); panel.add_child(row)
	var column := VBoxContainer.new(); column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(column)
	_title = Look.label(column, "", Look.LEAD)
	_line = Look.label(column, "", Look.BODY)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_key = Look.keycap(row, "K")
	_key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	game.hud.add_child(panel)

# --- The tone -----------------------------------------------------------------------------

func _sound(which: String) -> void:
	if which == _sounding: return
	_sounding = which
	if which.is_empty():
		if _tone != null: _tone.stop()
		return
	if _tone == null:
		_tone = AudioStreamPlayer.new(); _tone.volume_db = -20.0
		add_child(_tone)
	_tone.stream = tone(TONES[which][0], TONES[which][1])
	_tone.play()

## One beat, looped: a sounder with a soft start and end. Made here, no file.
static func tone(hz: float, beat: float) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(rate * beat)
	var data := PackedByteArray(); data.resize(frames * 2)
	for i in frames:
		var at := float(i) / rate
		var gate := smoothstep(0.0, .01, at) * (1.0 - smoothstep(beat * .5 - .02, beat * .5, at))
		data.encode_s16(i * 2, int(14000.0 * gate * (sin(TAU * hz * at) + .25 * sin(TAU * hz * 2.0 * at))))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS; wave.mix_rate = rate; wave.data = data
	return preload("res://game/sound_loop.gd").over(wave)

# --- The player --------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo: return
	if event.physical_keycode != KEY or event.ctrl_pressed or event.alt_pressed: return
	if acknowledge(): get_viewport().set_input_as_handled()

## K, or A on the controller. False when there is no warning, so that the button does what it
## otherwise would.
func acknowledge() -> bool:
	if not _in_cab() or game.paused or (game.get("walker") != null and game.walker.active): return false
	return equipment.acknowledge(game.train)

## The next setting (the Assists pages): Beginner, Standard, Strict.
func cycle() -> int:
	return equipment.save_level(equipment.next_level())
