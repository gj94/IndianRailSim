extends PanelContainer
## The short drive's card while driving: what is asked next and the time left for it. Over the
## railway at the bottom left, small, gone with the rest of the HUD (F4), under any page, and
## when the drive is over. It reads the journey book's drive and changes nothing.
const Look := preload("res://game/menu_theme.gd")
const REFRESH := .25

var book
var _title: Label
var _goal: Label
var _left: Label
var _wait := 0.0

func _ready() -> void:
	theme = Look.theme(); mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Look.glass(12, .86))
	var column := VBoxContainer.new(); column.mouse_filter = MOUSE_FILTER_IGNORE; column.add_theme_constant_override("separation", 2); add_child(column)
	_title = Look.kicker(column, "")
	var row := HBoxContainer.new(); row.mouse_filter = MOUSE_FILTER_IGNORE; row.add_theme_constant_override("separation", 16); column.add_child(row)
	_goal = Look.label(row, "", Look.BODY); _goal.add_theme_font_override("font", Look.font(500))
	_left = Look.label(row, "", Look.BODY, Look.MUTED); _left.add_theme_font_override("font", Look.figures(500))
	set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT); grow_vertical = GROW_DIRECTION_BEGIN
	offset_left = 16; offset_bottom = -52
	hide()

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0: return
	_wait = REFRESH
	refresh()

func refresh() -> void:
	var drive = book.drive
	if drive == null or drive.ended: queue_free(); return
	var hud = book.game.hud
	var busy: bool = book.game.time_skip != null and book.game.time_skip.running()
	visible = not busy and hud.modal == "" and not hud.clean_view and not hud.desk_open and book.game.own_train_id() == drive.drive.service
	if not visible: return
	_title.text = str(drive.drive.title).to_upper()
	var next: Dictionary = drive.next_goal(book.records.get(drive.drive.service), book.game.world.clock_seconds())
	if next.is_empty(): _goal.text = ""; _left.text = ""; return
	_goal.text = next.text
	_left.text = left_words(next.left)
	_left.add_theme_color_override("font_color", Look.GOLD if next.left < 60.0 else Look.MUTED)
	reset_size()

static func left_words(seconds: float) -> String:
	if seconds < 0.0: return "%d min past" % ceili(-seconds / 60.0)
	return "%d:%02d left" % [int(seconds) / 60, int(seconds) % 60]
