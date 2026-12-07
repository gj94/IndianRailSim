extends SceneTree
## Reads the pictures the brake sparks and pantograph arcs capture (game/train_effects.gd
## --effects-capture) and says what is in them, by numbers (docs/night-effects.md):
##   <godot> --headless --path . --script res://tools/night_effects_frames.gd -- <png or folder>...
##        [--crop=<out folder>] [--region=x,y,w,h] [--sheet=<out.png>] [--diff=<other png>]
## For each picture: spark-coloured pixels (bright, orange-yellow: red well over green well
## over blue), arc-coloured pixels (bright, blue-white: blue at least red), their box, and the
## brightest of each. --crop: a 3x enlargement of the box of each kind found (or of the middle).
## --sheet: the pictures side by side at a quarter size (a frame sequence on one page).
## --diff: pixels brighter than in another picture of the same view (what the effect added).

func _initialize() -> void:
	var files: Array[String] = []
	var crop := ""; var sheet := ""; var diff := ""; var region := Rect2i()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--crop="): crop = arg.trim_prefix("--crop=")
		elif arg.begins_with("--sheet="): sheet = arg.trim_prefix("--sheet=")
		elif arg.begins_with("--diff="): diff = arg.trim_prefix("--diff=")
		elif arg.begins_with("--region="):
			var v := arg.trim_prefix("--region=").split(",")
			region = Rect2i(int(v[0]), int(v[1]), int(v[2]), int(v[3]))
		elif DirAccess.dir_exists_absolute(arg):
			var names := Array(DirAccess.get_files_at(arg)).filter(func(n): return n.ends_with(".png"))
			names.sort()
			for n in names: files.append(arg.path_join(n))
		else: files.append(arg)
	var base: Image = Image.load_from_file(diff) if not diff.is_empty() else null
	var images: Array[Image] = []
	for file in files:
		var image := Image.load_from_file(file)
		if image == null: print("NIGHTFRAME %s: cannot read" % file); continue
		image.convert(Image.FORMAT_RGB8)
		images.append(image)
		var found := measure(image, base)
		print("NIGHTFRAME %s  sparks %d px %s max %.2f  arcs %d px %s max %.2f%s" % [file.get_file(), found.spark, _box(found.spark_box), found.spark_max,
			found.arc, _box(found.arc_box), found.arc_max, ("  brighter than base %d px" % found.added) if base != null else ""])
		if not crop.is_empty():
			DirAccess.make_dir_recursive_absolute(crop)
			if region.size != Vector2i.ZERO:
				_enlarged(image, region).save_png(crop.path_join("%s-region.png" % file.get_file().get_basename()))
				continue
			for kind in ["spark", "arc"]:
				var box: Rect2i = found[kind + "_box"]
				if found[kind] == 0: continue
				var out := _enlarged(image, box.grow(40))
				out.save_png(crop.path_join("%s-%s.png" % [file.get_file().get_basename(), kind]))
	if not sheet.is_empty() and not images.is_empty():
		var w := images[0].get_width() / 4; var h := images[0].get_height() / 4
		var across := mini(4, images.size())
		var rows := ceili(images.size() / float(across))
		var page := Image.create(w * across, h * rows, false, Image.FORMAT_RGB8)
		for i in images.size():
			var small := images[i].duplicate() as Image
			small.resize(w, h, Image.INTERPOLATE_LANCZOS)
			page.blit_rect(small, Rect2i(0, 0, w, h), Vector2i((i % across) * w, (i / across) * h))
		page.save_png(sheet)
		print("NIGHTFRAME sheet %s (%d pictures)" % [sheet, images.size()])
	quit(0)

static func _box(box: Rect2i) -> String:
	return "[%d,%d %dx%d]" % [box.position.x, box.position.y, box.size.x, box.size.y] if box.size != Vector2i.ZERO else "[]"

## Spark and arc pixels of a picture (and, with a base picture, how many got brighter).
static func measure(image: Image, base: Image = null) -> Dictionary:
	var spark := 0; var arc := 0; var added := 0
	var spark_max := 0.0; var arc_max := 0.0
	var s_lo := Vector2i(1 << 30, 1 << 30); var s_hi := Vector2i(-1, -1)
	var a_lo := s_lo; var a_hi := s_hi
	var data := image.get_data()
	var w := image.get_width(); var h := image.get_height()
	var other := base.get_data() if base != null and base.get_size() == image.get_size() else PackedByteArray()
	for y in h:
		for x in w:
			var i := (y * w + x) * 3
			var r := data[i] / 255.0; var g := data[i + 1] / 255.0; var b := data[i + 2] / 255.0
			if not other.is_empty() and (data[i] + data[i + 1] + data[i + 2]) > (other[i] + other[i + 1] + other[i + 2]) + 60: added += 1
			if r > .45 and r > g * 1.25 and g > b * 1.35:
				spark += 1; spark_max = maxf(spark_max, r)
				s_lo = Vector2i(mini(s_lo.x, x), mini(s_lo.y, y)); s_hi = Vector2i(maxi(s_hi.x, x), maxi(s_hi.y, y))
			elif b > .55 and b >= r and (r + g + b) / 3.0 > .5 and b > g * .98:
				arc += 1; arc_max = maxf(arc_max, (r + g + b) / 3.0)
				a_lo = Vector2i(mini(a_lo.x, x), mini(a_lo.y, y)); a_hi = Vector2i(maxi(a_hi.x, x), maxi(a_hi.y, y))
	return {spark = spark, arc = arc, added = added, spark_max = spark_max, arc_max = arc_max,
		spark_box = Rect2i(s_lo, s_hi - s_lo + Vector2i.ONE) if spark > 0 else Rect2i(),
		arc_box = Rect2i(a_lo, a_hi - a_lo + Vector2i.ONE) if arc > 0 else Rect2i()}

static func _enlarged(image: Image, box: Rect2i) -> Image:
	var r := box.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if r.size.x < 8 or r.size.y < 8: r = Rect2i(image.get_size() / 2 - Vector2i(80, 45), Vector2i(160, 90))
	var part := image.get_region(r)
	part.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
	return part
