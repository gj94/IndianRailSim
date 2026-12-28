extends SceneTree
## Draws the hoardings and boards of game/village_signs.gd into
## assets/textures/village_signs.png (1024 x 1536, full colour), with Godot's text
## shaping (Malayalam needs it). Windowed (it renders):
##   <godot> --path . --script res://tools/make_village_sign_atlas.gd
## then import (--headless --import) to refresh the texture.
const Signs := preload("res://game/village_signs.gd")
const OUT := "res://assets/textures/village_signs.png"
const SIZE := 1024
var font := SystemFont.new()

func _initialize() -> void:
	font.font_names = PackedStringArray(["Nirmala UI", "Noto Sans Malayalam", "Arial"])
	font.font_weight = 700
	var viewport := SubViewport.new()
	viewport.size = Vector2i(SIZE, roundi(SIZE * Signs.TALL))
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var canvas := Control.new();canvas.size = Vector2(viewport.size)
	viewport.add_child(canvas)
	for i in Signs.HOARDINGS.size():_hoarding(canvas, Signs.hoarding(i), Signs.HOARDINGS[i])
	for i in Signs.BOARDS.size():_board(canvas, Signs.board(i), Signs.BOARDS[i])
	for i in Signs.WALL_ADS.size():_wall_ad(canvas, Signs.wall_ad(i), Signs.WALL_ADS[i])
	for k in 8: await process_frame
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var err := image.save_png(OUT)
	print("VILLAGE_ATLAS %s %dx%d err=%d" % [OUT, image.get_width(), image.get_height(), err])
	quit()

func _px(r: Rect2) -> Rect2:
	return Rect2(r.position * Vector2(SIZE, SIZE * Signs.TALL), r.size * Vector2(SIZE, SIZE * Signs.TALL))

func _rect(parent: Control, r: Rect2, colour: Color, radius: int = 0) -> Panel:
	var p := Panel.new()
	var style := StyleBoxFlat.new();style.bg_color = colour
	style.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", style)
	p.position = r.position;p.size = r.size
	parent.add_child(p)
	return p

func _text(parent: Control, text: String, r: Rect2, size: int, colour: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var fitted := size
	while fitted > 10 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x > r.size.x - 16:fitted -= 2
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", fitted)
	label.add_theme_color_override("font_color", colour)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = r.position;label.size = r.size
	parent.add_child(label)

func _hoarding(canvas: Control, cell: Rect2, h: Dictionary) -> void:
	var r := _px(cell)
	var bg: Color = h.bg;var ink: Color = h.ink
	_rect(canvas, r, bg)
	# A lighter band across the middle and a contrasting strip at the foot.
	_rect(canvas, Rect2(r.position + Vector2(0, r.size.y * .70), Vector2(r.size.x, r.size.y * .30)), bg.darkened(.35))
	_rect(canvas, Rect2(r.position + Vector2(0, r.size.y * .93), Vector2(r.size.x, r.size.y * .07)), ink)
	var art := Rect2(r.position + Vector2(r.size.x * .66, r.size.y * .06), Vector2(r.size.x * .31, r.size.y * .62))
	match h.art:
		"rings":
			for k in 3:
				var c := Vector2(art.position.x + 14 + k * 40, art.position.y + 22 + (k % 2) * 34)
				_rect(canvas, Rect2(c, Vector2(58, 58)), ink, 29)
				_rect(canvas, Rect2(c + Vector2(10, 10), Vector2(38, 38)), bg, 19)
			_rect(canvas, Rect2(art.position + Vector2(44, 4), Vector2(18, 18)), Color(.85, .95, 1), 9)
		"kasavu":
			for k in 6:
				var x := art.position.x + 12 + k * 24
				_rect(canvas, Rect2(Vector2(x, art.position.y + 8), Vector2(18, art.size.y - 10)), Color(.96, .93, .82) if k % 2 == 0 else ink)
			_rect(canvas, Rect2(Vector2(art.position.x + 4, art.end.y - 26), Vector2(art.size.x - 8, 14)), Color(.86, .62, .14))
		"cross":
			var c := art.position + art.size * .5
			_rect(canvas, Rect2(c - Vector2(13, 44), Vector2(26, 88)), Color(.10, .55, .25), 4)
			_rect(canvas, Rect2(c - Vector2(44, 13), Vector2(88, 26)), Color(.10, .55, .25), 4)
		"badge":
			var c := art.position + art.size * .5
			_rect(canvas, Rect2(c - Vector2(50, 50), Vector2(100, 100)), ink, 50)
			_text(canvas, "100%", Rect2(c - Vector2(48, 34), Vector2(96, 42)), 30, bg)
			_text(canvas, "RESULTS", Rect2(c - Vector2(48, 2), Vector2(96, 34)), 18, bg)
	_text(canvas, h.ml, Rect2(r.position + Vector2(10, 10), Vector2(r.size.x * .64, r.size.y * .34)), 52, ink, HORIZONTAL_ALIGNMENT_LEFT)
	_text(canvas, h.en, Rect2(r.position + Vector2(10, r.size.y * .40), Vector2(r.size.x * .64, r.size.y * .25)), 36, ink.lerp(Color.WHITE, .25) if bg.get_luminance() < .5 else ink, HORIZONTAL_ALIGNMENT_LEFT)
	_text(canvas, h.sub, Rect2(r.position + Vector2(6, r.size.y * .71), Vector2(r.size.x - 12, r.size.y * .21)), 22, Color(.98, .97, .92) if bg.darkened(.35).get_luminance() < .5 else Color(.08, .08, .1))

func _board(canvas: Control, cell: Rect2, b: Dictionary) -> void:
	var r := _px(cell)
	var bg: Color = b.bg;var ink: Color = b.ink
	_rect(canvas, r, bg.darkened(.25))
	_rect(canvas, r.grow(-5), bg)
	_text(canvas, b.ml, Rect2(r.position + Vector2(6, 6), Vector2(r.size.x - 12, r.size.y * .58)), 58, ink)
	_text(canvas, b.en, Rect2(r.position + Vector2(6, r.size.y * .62), Vector2(r.size.x - 12, r.size.y * .32)), 28, ink)

func _wall_ad(canvas: Control, cell: Rect2, w: Dictionary) -> void:
	var r := _px(cell)
	var bg: Color = w.bg;var ink: Color = w.ink;var band: Color = w.band
	_rect(canvas, r, bg)
	_rect(canvas, Rect2(r.position + Vector2(0, r.size.y * .80), Vector2(r.size.x, r.size.y * .20)), band)
	_rect(canvas, Rect2(r.position + Vector2(0, r.size.y * .74), Vector2(r.size.x, r.size.y * .03)), band)
	var left := 0.0
	if w.has("mark"):
		# A round mark at the left, as painters put before a name.
		left = 84.0
		_rect(canvas, Rect2(r.position + Vector2(14, 12), Vector2(70, 70)), w.mark, 35)
		_rect(canvas, Rect2(r.position + Vector2(27, 25), Vector2(44, 44)), bg, 22)
	_text(canvas, w.ml, Rect2(r.position + Vector2(8 + left, 4), Vector2(r.size.x - 16 - left, r.size.y * .46)), 52, ink)
	_text(canvas, w.en, Rect2(r.position + Vector2(8 + left, r.size.y * .46), Vector2(r.size.x - 16 - left, r.size.y * .27)), 26, ink)
