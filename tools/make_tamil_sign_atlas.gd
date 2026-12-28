extends SceneTree
## Draws the sign words of game/tamil_sign_words.gd into assets/textures/tamil_signs.png:
## white lettering on transparent, one 512 x 64 cell a word, shaped by Godot's text
## server (Tamil and Malayalam need complex shaping). Windowed (it renders):
##   <godot> --path . --script res://tools/make_tamil_sign_atlas.gd
## then import (--headless --import) to refresh the texture.
const Words := preload("res://game/tamil_sign_words.gd")
const OUT := "res://assets/textures/tamil_signs.png"
const CELL := Vector2i(512, 64)

func _initialize() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(CELL.x * Words.COLUMNS, CELL.y * Words.ROWS)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var thin := SystemFont.new()
	thin.font_names = PackedStringArray(["Nirmala UI", "Noto Sans Tamil", "Noto Sans Malayalam", "Arial"])
	thin.font_weight = 700
	# Windows gives the thin face whatever weight is asked for; sign painters use a broad brush.
	var font := FontVariation.new()
	font.base_font = thin
	font.variation_embolden = .85
	var texts: Array = Words.all_texts()
	for i in texts.size():
		var r: Rect2 = Words.cell(i)
		var label := Label.new()
		label.text = texts[i]
		var size := 46
		while size > 12 and font.get_string_size(texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > CELL.x - 70:
			size -= 2
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", size)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2(r.position.x * viewport.size.x, r.position.y * viewport.size.y)
		label.size = Vector2(CELL)
		viewport.add_child(label)
	for k in 6: await process_frame
	var image := viewport.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/textures"))
	var err := image.save_png(OUT)
	print("TAMIL_ATLAS %s %dx%d err=%d words=%d" % [OUT, image.get_width(), image.get_height(), err, texts.size()])
	quit()
