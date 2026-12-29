extends SceneTree
## The Hindi words of the gj94 stock as flat triangles, shaped by Godot's text server, for tools/blender/hindi_lettering.py:
##   <godot console> --headless --path . --script res://tools/hindi_words.gd
## writes tools/blender/hindi_words.json. Blender sets Devanagari letter by letter (a vowel sign behind its consonant,
## no joined letters); these come out as they are written. The letters are Noto Sans Devanagari (SIL Open Font License),
## read from the copy that comes with Blender; the game carries only these outlines, no font (docs/assets.md).
const FONT := "C:/Program Files/Blender Foundation/Blender 5.2/5.2/datafiles/fonts/NotoSansDevanagari-Regular.woff2"
const WORDS := ["भारतीय रेल", "अंत्योदय एक्सप्रेस", "डबल डेकर एक्सप्रेस", "राजधानी एक्सप्रेस", "वातानुकूलित 3 टियर", "हमसफर एक्सप्रेस", "वातानुकूलित रसोई यान", "तेजस एक्सप्रेस", "विस्टाडोम",
	"अमृत भारत", "गरीब रथ", "हमसफर", "भारतीय", "रेल"]

func _initialize() -> void:
	var font := FontFile.new()
	if font.load_dynamic_font(FONT) != OK: push_error("No font at " + FONT); quit(1); return
	font.allow_system_fallback = false
	var out := {}
	# A plain letter tells where the head line and the foot of the letters are: everything is measured in that height.
	var body := _shape("ल", font); var foot := 1e9; var head := -1e9
	for p: Vector2 in body[0]: foot = minf(foot, p.y); head = maxf(head, p.y)
	for word: String in WORDS:
		for i in word.length():
			if word[i] != " " and not font.has_char(word.unicode_at(i)): push_error("No letter for " + word[i]); quit(1); return
		var made := _shape(word, font); var points := []; var low := 1e9; var high := -1e9
		for p: Vector2 in made[0]: low = minf(low, p.x); high = maxf(high, p.x)
		for p: Vector2 in made[0]: points.append([snappedf((p.x - (low + high) * .5) / (head - foot), .0001), snappedf((p.y - foot) / (head - foot), .0001)])
		out[word] = {points = points, triangles = made[1]}
		print("WORD ", word, " ", points.size(), " points ", made[1].size() / 3, " triangles, width ", (high - low) / (head - foot))
	var lines := PackedStringArray()
	for word: String in out: lines.append("%s: %s" % [JSON.stringify(word), JSON.stringify(out[word])])
	var file := FileAccess.open("res://tools/blender/hindi_words.json", FileAccess.WRITE)
	file.store_string("{\n" + ",\n".join(lines) + "\n}\n"); file.close()
	quit()

## [points, triangles as counter-clockwise triples], flat.
func _shape(word: String, font: Font) -> Array:
	var mesh := TextMesh.new(); mesh.font = font; mesh.text = word; mesh.language = "hi"
	mesh.font_size = 64; mesh.pixel_size = 1.0; mesh.depth = 0.0; mesh.curve_step = 1.2
	var arrays := mesh.surface_get_arrays(0); var points: Array[Vector2] = []; var triangles := []; var known := {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(vertices.size()))
	for t in range(0, index.size(), 3):
		var three := []
		for k in 3:
			var p := Vector2(vertices[index[t + k]].x, vertices[index[t + k]].y); var key := (p * 200.0).round()
			if not known.has(key): known[key] = points.size(); points.append(p)
			three.append(known[key])
		var area := (points[three[1]] - points[three[0]]).cross(points[three[2]] - points[three[0]])
		if absf(area) < 1e-6: continue
		triangles.append_array(three if area > 0.0 else [three[0], three[2], three[1]])
	return [points, triangles]
