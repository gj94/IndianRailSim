extends RefCounted
## Label glyphs drawn before play (game/font_warmup.gd).
const Glyphs:=preload("res://game/font_warmup.gd")

func _label_files() -> Array:
	var files:=[]
	for name in DirAccess.get_files_at("res://game"):
		if not name.ends_with(".gd") or name=="font_warmup.gd":continue
		var text:=FileAccess.get_file_as_string("res://game/"+name)
		if text.contains("Label3D.new()"):files.append([name,text])
	return files

func test_every_font_size_a_3d_label_uses_is_drawn_before_play():
	var size:=RegEx.new();size.compile(r"\.font_size\s*=\s*(\d+)")
	var outlined:=[]
	for pair: Array in Glyphs.OUTLINED:outlined.append(int(pair[0]))
	for file: Array in _label_files():
		for found in size.search_all(file[1]):
			var value:=int(found.get_string(1))
			if value not in Glyphs.SIZES and value not in outlined:return "%s uses font size %d: add it to font_warmup.gd SIZES" % [file[0],value]
	return true

func test_every_outlined_3d_label_has_its_outline_drawn_before_play():
	# An outlined label is what trips the engine with the renderer on its own thread.
	var outline:=RegEx.new();outline.compile(r"\.outline_size\s*=\s*([1-9]\d*)")
	var known:=[]
	for pair: Array in Glyphs.OUTLINED:known.append(int(pair[1]))
	for file: Array in _label_files():
		for found in outline.search_all(file[1]):
			if int(found.get_string(1)) not in known:return "%s has an outline of %s: add [font size, outline] to font_warmup.gd OUTLINED" % [file[0],found.get_string(1)]
	return true

func test_station_names_are_listed_in_every_script_their_boards_show():
	var rows: Array=Glyphs.station_texts([{name="Kollam Junction",board_name="Kollam Jn",board_local_name="കൊല്ലം ജംഗ്ഷൻ",board_hindi="कोल्लम जंक्शन"}])
	var texts:=rows.map(func(row):return row.text)
	return rows.size()==4 and "KOLLAM JN" in texts and "കൊല്ലം ജംഗ്ഷൻ" in texts and "कोल्लम जंक्शन" in texts and rows[0].size==96 and rows[3].size==64
