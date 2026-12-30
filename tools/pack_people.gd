extends SceneTree
## What the new people share, made from their sources (docs/people.md "The new people"); run after a piece or a fabric changed:
##   <godot> --headless --path . --script res://tools/pack_people.gd
## assets/models/passengers/<piece>.json, all of them    -> manifest.json
## assets/models/passengers/fabrics/*.webp, fabrics.json -> fabrics.res, weaves.res (one array each, compressed for the card)
## the farthest meshes of heads and outfits            -> whole.res (people in one piece, one set of maps for them all; `--no-whole` leaves it)
## With `-- --weaves=<folder>`, the folder of Poly Haven's cloth scans (docs/assets.md): weaves.res anew from them.
## A layer is 11 cm of cloth: red, green the slope of the threads, blue half how light a thread is, alpha how open it lies.
const WEAVES := [   # in the order of fabrics.json "weave": [scan, slope of the threads, how much of its lighter and darker threads]
	["stretch_poplin", .16, 1.0],     # 0 plain cotton
	["terlenka", .20, 1.0],           # 1 twill: trousers
	["cotton_jersey", .20, 1.0],      # 2 knit: T-shirts
	["crepe_satin", .10, 1.0],        # 3 silk, satin
	["denim_fabric_04", .30, 1.6],    # 4 denim
	["rough_linen", .22, .45],        # 5 handloom: mundu, kasavu, cotton sari
	["crepe_georgette", .14, 1.0]]    # 6 georgette, crepe: dupattas, synthetic saris
const FOLDER := "res://assets/models/passengers/"
func _init() -> void:
	if not "--only-whole" in OS.get_cmdline_user_args(): _pack()
	if not "--no-whole" in OS.get_cmdline_user_args(): _whole()
	quit()

## Whoever is far off is drawn in one piece (docs/people.md "From far off"): the outfit's farthest mesh and a head's, 600 triangles,
## one batch and one material instead of two. Each picture of a piece is a square of 256 in one common picture.
func _whole() -> void:
	const CELL := 256; const WIDE := 8; const HIGH := 4
	var People := load("res://game/passenger_people.gd"); People.all_pieces()
	var maps: Array[Image] = []; var cells := {}; var out := {}
	for map in 3: maps.append(Image.create_empty(WIDE * CELL, HIGH * CELL, false, Image.FORMAT_RGBA8)); maps[map].fill([Color(.5, .5, .5), Color(.5, .5, 1), Color(1, .8, .5)][map])
	# Which outfits are worn with which kinds of head: the kind's first one stands for all.
	var pairs := {}
	for role: String in People._casts:
		for fit: String in People._casts[role][1]:
			for head: String in People._casts[role][1][fit]:
				var kind: String = People.whole_kind(head)
				if kind == "": continue
				var name: String = "whole_%s_%s" % [fit.trim_prefix("fit_"), kind]
				if not pairs.has(name) or head < pairs[name][1]: pairs[name] = [fit, head]
	var names := pairs.keys(); names.sort()
	for name: String in names:
		for seat: String in ["", "_sit"]:
			var fit: String = pairs[name][0] + seat; var head: String = pairs[name][1]
			if not People.exists(fit): continue
			var sex: String = People.info(fit).get("sex", "m"); var body: Dictionary = People.Motion.info().bodies[sex]
			# (A head is modelled on somebody who stands; everything above the hips of a seated outfit is that much lower.)
			var lower := Vector3.ZERO
			if People.info(fit).get("sit", false): for i in 3: lower[i] = body.sit_joints[0][i] - body.joints[0][i]
			var mesh := _join([_arrays(fit), _arrays(head)], [Vector3.ZERO, lower], [_cell(fit, cells, maps, CELL, WIDE, HIGH), _cell(head, cells, maps, CELL, WIDE, HIGH)])
			out[name + seat] = {mesh = mesh, fit = fit, head = head}
			print("PACK %s: %s + %s, %d triangles" % [name + seat, fit, head, mesh.surface_get_array_index_len(0) / 3])
	for image in maps: image.generate_mipmaps(); image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGBA)
	var held := Resource.new(); held.set_meta("maps", maps); held.set_meta("people", out)
	print("PACK whole.res: %d people, %d pictures, %s" % [out.size(), cells.size(), error_string(ResourceSaver.save(held, FOLDER + "whole.res", ResourceSaver.FLAG_COMPRESS))])

func _arrays(name: String) -> Array:
	var scene: Node = (load(FOLDER + name + ".glb") as PackedScene).instantiate()
	var found := scene.find_children("%s_lod3" % name, "MeshInstance3D", true, false)
	var arrays: Array = found[0].mesh.surface_get_arrays(0); scene.free()
	return arrays

## Where the pictures of a piece are in the common one, as a part of it.
func _cell(name: String, cells: Dictionary, maps: Array[Image], cell: int, wide: int, high: int) -> Rect2:
	if not cells.has(name):
		var at := Vector2i(cells.size() % wide, cells.size() / wide); assert(at.y < high); cells[name] = at
		var plain := name.trim_suffix("_sit").trim_suffix("_floor")
		for map in 3:
			for file: String in [name, plain]:
				var path: String = ProjectSettings.globalize_path(FOLDER + file + ["_colour", "_normal", "_orm"][map] + ".webp")
				if not FileAccess.file_exists(path): continue
				var image := Image.load_from_file(path); image.convert(Image.FORMAT_RGBA8); image.resize(cell, cell, Image.INTERPOLATE_LANCZOS)
				if map == 0: for y in cell: for x in cell: var c := image.get_pixel(x, y); c.a = 1.0; image.set_pixel(x, y, c)
				maps[map].blit_rect(image, Rect2i(0, 0, cell, cell), at * cell); break
	return Rect2(Vector2(cells[name]) / Vector2(wide, high), Vector2.ONE / Vector2(wide, high))

func _join(parts: Array, moved: Array, where: Array) -> ArrayMesh:
	var a := []; a.resize(Mesh.ARRAY_MAX); var from := 0
	for n in parts.size():
		var b: Array = parts[n]
		for i in b[Mesh.ARRAY_VERTEX].size(): b[Mesh.ARRAY_VERTEX][i] += moved[n]
		for i in b[Mesh.ARRAY_TEX_UV].size(): b[Mesh.ARRAY_TEX_UV][i] = where[n].position + b[Mesh.ARRAY_TEX_UV][i] * where[n].size
		for i in b[Mesh.ARRAY_INDEX].size(): b[Mesh.ARRAY_INDEX][i] += from
		from += b[Mesh.ARRAY_VERTEX].size()
		for k in Mesh.ARRAY_MAX:
			if b[k] == null: continue
			if a[k] == null: a[k] = b[k]
			else: a[k].append_array(b[k])
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return mesh

func _pack() -> void:
	var all := {}
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".json") and not file in ["manifest.json", "fabrics.json", "poses.json", "seats.json"]:
			var one = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + file))
			if one is Dictionary: all[file.get_basename()] = one
			else: printerr("PACK bad json ", file)
	var out := FileAccess.open(FOLDER + "manifest.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(all, "\t", true)); out.close()
	print("PACK manifest: %d pieces" % all.size())
	var where := FOLDER + "fabrics/"
	var list = JSON.parse_string(FileAccess.get_file_as_string(where + "fabrics.json")) if FileAccess.file_exists(where + "fabrics.json") else null
	if list != null:
		var names := []
		for f: Dictionary in list: names.append(str(f.get("file", f.name + ".webp")))
		_array(names.map(func(n): return where + n), FOLDER + "fabrics.res", 1024, list)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--weaves="): _weaves(a.trim_prefix("--weaves="))

func _weaves(from: String) -> void:
	const SIZE := 512
	var images: Array[Image] = []
	for w: Array in WEAVES:
		var maps := []
		for kind in ["nor_gl", "diff", "arm"]:
			var map := Image.load_from_file("%s/%s/%s_%s_2k.jpg" % [from, w[0], w[0], kind])
			if map == null: printerr("PACK no scan ", w[0], " ", kind); return
			map.convert(Image.FORMAT_RGBAF); map.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS); maps.append(map)
		var slopes := PackedVector2Array(); var light := PackedFloat32Array(); var mean := Vector2.ZERO; var mean_light := 0.0; var open := 0.0
		for y in SIZE: for x in SIZE:
			var n: Color = maps[0].get_pixel(x, y); var s := Vector2(n.r * 2.0 - 1.0, n.g * 2.0 - 1.0) / maxf(n.b * 2.0 - 1.0, .2)
			var l: float = maps[1].get_pixel(x, y).srgb_to_linear().get_luminance()
			slopes.append(s); light.append(l); mean += s; mean_light += l; open += maps[2].get_pixel(x, y).r
		var many := float(SIZE * SIZE); mean /= many; mean_light /= many; open /= many
		# (The piece that was scanned lay in shallow waves; seven times to the metre they stood across every shirt as streaks.)
		var waves := _around(slopes, SIZE)
		var shades := PackedVector2Array(); shades.resize(light.size())
		for i in light.size(): shades[i] = Vector2(light[i], 0.0)
		shades = _around(shades, SIZE)
		for i in slopes.size(): slopes[i] = slopes[i] - waves[i] + mean; light[i] = maxf(light[i] - shades[i].x + mean_light, 0.0)
		var rms := 0.0; var varies := 0.0
		for i in slopes.size(): rms += (slopes[i] - mean).length_squared(); varies += pow(light[i] / mean_light - 1.0, 2.0)
		rms = sqrt(rms / many); varies = sqrt(varies / many)
		# (The scans differ in strength as they were lit: each is brought to the slope its cloth should have.)
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		for y in SIZE: for x in SIZE:
			var i := y * SIZE + x; var s := (slopes[i] - mean) * (float(w[1]) / maxf(rms, 1e-4)); var n := Vector3(s.x, s.y, 1.0).normalized()
			image.set_pixel(x, y, Color(n.x * .5 + .5, n.y * .5 + .5, clampf(.5 * (1.0 + (light[i] / mean_light - 1.0) * float(w[2])), 0.0, 1.0), clampf(1.0 + (maps[2].get_pixel(x, y).r - open) * .7, 0.0, 1.0)))
		image.generate_mipmaps(); image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGBA); images.append(image)
		print("PACK weave %s: slope %.3f -> %.2f, threads differ by %.3f" % [w[0], rms, w[1], varies])
	_save(images, FOLDER + "weaves.res")

## The mean of what lies about each point, 5 mm of cloth, over the picture's edges.
func _around(of: PackedVector2Array, size: int) -> PackedVector2Array:
	const R := 11
	for turn in 2:
		var out := PackedVector2Array(); out.resize(of.size()); var step := 1 if turn == 0 else size; var line := size if turn == 0 else 1
		for a in size:
			var sum := Vector2.ZERO
			for k in range(-R, R + 1): sum += of[a * line + posmod(k, size) * step]
			for b in size:
				out[a * line + b * step] = sum / float(2 * R + 1)
				sum += of[a * line + (b + R + 1) % size * step] - of[a * line + posmod(b - R, size) * step]
		of = out
	return of

## (The layers as images: without a window a texture array has nothing to save. passenger_people.gd makes the array.)
## `list`: what fabrics.json says of each, kept with them (its folder does not go into the package).
func _save(images: Array[Image], to: String, list := []) -> void:
	var held := Resource.new(); held.set_meta("layers", images); held.set_meta("list", list)
	print("PACK %s: %d layers, %s" % [to, images.size(), error_string(ResourceSaver.save(held, to, ResourceSaver.FLAG_COMPRESS))])

func _array(files: Array, to: String, size: int, list := []) -> void:
	var images: Array[Image] = []
	for file: String in files:
		var image := Image.load_from_file(ProjectSettings.globalize_path(file))
		if image == null: printerr("PACK no ", file); continue
		image.convert(Image.FORMAT_RGBA8)
		if image.get_width() != size or image.get_height() != size: image.resize(size, size, Image.INTERPOLATE_LANCZOS)
		image.generate_mipmaps()
		image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGBA)
		images.append(image)
	_save(images, to, list)
