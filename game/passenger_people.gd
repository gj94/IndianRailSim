extends RefCounted
## The new people of the railway (docs/people.md "The new people"): a person is a head and an outfit, two skinned pieces
## of assets/models/passengers/, drawn in two batches with the same instance data; who wears what hangs on the
## person's id. How they move: game/passenger_motion.gd; how they look: game/shaders/passenger_figure.gdshader.
## TRAIN_GAME_OLD_PEOPLE=1 (or `on = false` before a crowd is made): the people as they were in R137, for comparing.
const FOLDER := "res://assets/models/passengers/"
const SHADER := preload("res://game/shaders/passenger_figure.gdshader")
const CLOTH := preload("res://game/shaders/passenger_cloth.gdshader")
const Trace := preload("res://game/startup_trace.gd")
# (All shaders are here before the thread starts: a load() of a shader on it waits for the main thread, which may be waiting in finish().)
const THING := preload("res://game/shaders/passenger_thing.gdshader")
const SHADOW := preload("res://game/shaders/passenger_shadow.gdshader")
const HEAD := preload("res://game/shaders/passenger_head.gdshader")
const Threads := preload("res://game/own_thread.gd")
const Motion := preload("res://game/passenger_motion.gd")
const Things := preload("res://game/passenger_things.gd")
static var on := OS.get_environment("TRAIN_GAME_OLD_PEOPLE") != "1"

## What only some people have, by its number in the vertex colour (blue x 16).
const WORN := ["", "spectacles", "watch", "paper", "towel", "chain", "cross", "sandal", "pottu", "earrings", "jasmine", "moustache", "beard", "bag"]
## How many have it: [men, women] or, where age matters, by "young", "middle", "old". An outfit's or head's own `wears` goes before these.
const SHARES := {spectacles = {young = .14, middle = .24, old = .6}, watch = [.5, .32], paper = [.06, .05], towel = [.0, .0], chain = [.18, .5], cross = [.07, .06],
	sandal = {young = .1, middle = .16, old = .22}, pottu = [.0, .62], earrings = [.0, .9], jasmine = [.0, .06], moustache = [.72, .0], beard = [.22, .0], bag = [.3, .4]}

static var _pieces := {}
static var _manifest := {}
static var _fabrics: Array = []
static var _shared := {}
static var _lock := Mutex.new()

static func manifest() -> Dictionary:
	if _manifest.is_empty() and FileAccess.file_exists(FOLDER + "manifest.json"): _manifest = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "manifest.json"))
	return _manifest

static func info(name: String) -> Dictionary:
	var known: Dictionary = manifest()
	if not known.has(name) and FileAccess.file_exists(FOLDER + name + ".json"): known[name] = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + name + ".json"))
	return known.get(name, {})

static func exists(name: String) -> bool:
	return name != "" and ResourceLoader.exists(FOLDER + name + ".glb")

## {meshes: [full, mid, low, shadow], material, pose: Transform3D, info} of a piece (before the journey; "fading", "shadow": the materials for
## whoever is fading out and for the figure that only casts, "last": the last level there is anything of it). Drawn with
## `material` as the override.
static func piece(name: String) -> Dictionary:
	_lock.lock()
	var found: Dictionary = _pieces.get(name, {})
	_lock.unlock()
	if not found.is_empty(): return found
	if _reading >= 0 and OS.get_thread_caller_id() == OS.get_main_thread_id(): finish(); return piece(name)
	if name.ends_with("_cut"):
		piece(name.trim_suffix("_cut")); return _pieces.get(name, {})
	if name.begins_with("whole_"):
		found = _read_whole(name); _lock.lock(); _pieces[name] = found; _lock.unlock()
		return found
	if name.begins_with("thing_"):
		# "thing_<kind>_<m, w or c>": what somebody who sits holds (game/passenger_things.gd), one mesh for every distance.
		var held := ShaderMaterial.new(); held.shader = THING
		var body := name.get_slice("_", 2)
		Motion.configure(held, {sex = body}, true)
		var mesh: Mesh = Things.mesh(int(name.get_slice("_", 1)), body)
		found = {meshes = [mesh, mesh, mesh], material = held, pose = Transform3D.IDENTITY, info = {sex = body}}
		_lock.lock(); _pieces[name] = found; _lock.unlock()
		return found
	if name.begins_with("head_") and name.ends_with("_sit"):
		# A head is modelled once; on somebody who sits it is moved otherwise: the same meshes under a material of its own.
		var one: Dictionary = piece(name.trim_suffix("_sit"))
		if one.is_empty(): return one
		var other: ShaderMaterial = one.material.duplicate()
		Motion.configure(other, one.info, true)
		found = {meshes = one.meshes, material = other, pose = one.pose, info = one.info}
		if one.has("last"): found.last = one.last
		if one.has("shadow"): found.shadow = one.shadow.duplicate(); Motion.configure(found.shadow, one.info, true)
		if one.has("fading"): found.fading = one.fading.duplicate(); Motion.configure(found.fading, one.info, true)
		_lock.lock(); _pieces[name] = found; _lock.unlock()
		return found
	var about := info(name)
	var scene: Node = (load(FOLDER + name + ".glb") as PackedScene).instantiate()
	var parts := {}
	_collect(scene, Transform3D.IDENTITY, parts)
	scene.free()
	if parts.is_empty(): push_error("no mesh in " + name); return {}
	var full: Dictionary = parts.get(name, parts.values()[0])
	var material := ShaderMaterial.new()
	# (What must be cut out of a head, its loose hair, is a mesh and a piece of its own; heads made before that are cut as a whole.)
	var cut: Dictionary = parts.get(name + "_cut", {})
	material.shader = CLOTH if name.begins_with("fit_") else SHADER if cut.is_empty() else HEAD
	# (The cut for sitting shares the maps of the standing one; only its folds may be its own.)
	var plain := name.trim_suffix("_sit").trim_suffix("_floor")
	for map: Array in [["colour_tex", "_colour"], ["normal_tex", "_normal"], ["orm_tex", "_orm"]]:
		for file: String in [name + map[1], plain + map[1]]:
			var path := FOLDER + file + ".webp"
			if not ResourceLoader.exists(path): path = FOLDER + file + ".png"
			if ResourceLoader.exists(path): material.set_shader_parameter(map[0], load(path)); break
	_cloth(material, about)
	_wears(material, about)
	Motion.configure(material, about, name.ends_with("_sit"))
	var meshes := []
	for suffix in ["", "_lod1", "_lod2", "_lod3"]:
		if suffix == "_lod3" and not parts.has(name + suffix): break
		var part: Dictionary = parts.get(name + suffix, full)
		meshes.append(part.mesh)
	# (An outfit's folds are in its maps: with 5400 triangles it looks from 1.5 m as it does with 15,000, whose triangles are smaller than
	# a pixel there and make every pixel dearer, half a millisecond in a full coach. The full one stays in the file, for pictures.)
	if name.begins_with("fit_") and meshes.size() > 3 and not full_clothes: meshes[0] = meshes[1]
	found = {meshes = meshes, material = material, pose = full.transform, info = about}
	found.shadow = material.duplicate(); found.shadow.shader = SHADOW
	if material.shader != SHADER:
		# Who is fading out, and only as long as they do, is drawn with the shader that can leave pixels out.
		var fading: ShaderMaterial = material.duplicate(); fading.shader = SHADER; found.fading = fading
	_lock.lock()
	if not cut.is_empty():
		# ("last": the levels from which there is nothing of it, so far off that nobody misses it. It casts no shadow.)
		var near: Mesh = cut.mesh; var mid: Mesh = parts.get(name + "_cut_lod1", cut).mesh
		_pieces[name + "_cut"] = {meshes = [near, mid, mid], material = found.fading, pose = cut.transform, info = about, last = 1}
	_pieces[name] = found
	_lock.unlock()
	return found

## All pieces, read on a thread of their own while the world is built (docs/people.md): .6 s for the first fourteen. finish() waits for it.
static var _reading := -1
static var full_clothes := false
static func begin() -> void:
	if _reading >= 0 or not on: return
	var names := all_pieces()
	_reading = Threads.add_task(func():
		var from := Time.get_ticks_msec()
		for name: String in names: piece(name)
		Trace.note("passengers read", Time.get_ticks_msec() - from), false, "new people")
static func finish() -> void:
	if _reading < 0: return
	var from := Time.get_ticks_msec()
	Threads.wait_for_task_completion(_reading); _reading = -1
	Trace.note("waited for the passengers", Time.get_ticks_msec() - from)

## The layers tools/pack_people.gd put by ("fabrics", "weaves") as one texture; null: not made yet.
static func layers(name: String) -> Texture2DArray:
	if not ResourceLoader.exists(FOLDER + name + ".res"): return null
	var array := Texture2DArray.new(); var images: Array[Image] = []
	images.assign(load(FOLDER + name + ".res").get_meta("layers"))
	return array if array.create_from_images(images) == OK else null

static func _collect(node: Node, parent: Transform3D, out: Dictionary) -> void:
	var pose: Transform3D = parent * node.transform if node is Node3D else parent
	if node is MeshInstance3D: out[String(node.name)] = {mesh = node.mesh, transform = pose}
	for child in node.get_children(): _collect(child, pose, out)

## What a scarf is of whose head does not say it: matt, mostly dark or pale.
const SCARVES := [{c = ["dupatta_dyed", "1c1c20"]}, {c = ["crepe", "20222c"]}, {c = ["dupatta_dyed", "d9cfc0"]}, {c = ["crepe", "5b2530"]}, {c = ["dupatta_dyed", "8b8f98"]},
	{c = ["crepe", "161618"]}, {c = ["dupatta_dyed", "c9a9a6"]}, {c = ["crepe", "2f3f4a"]}, {c = ["dupatta_dyed", "e6e2da"]}, {c = ["crepe", "4a3b34"]}]

## The fabrics everybody's clothes are cut from, and what this outfit's people wear together.
static func _cloth(material: ShaderMaterial, about: Dictionary) -> void:
	if _fabrics.is_empty() and ResourceLoader.exists(FOLDER + "fabrics.res"):
		_fabrics = load(FOLDER + "fabrics.res").get_meta("list", [])
		for name in ["fabrics", "weaves"]:
			var array := layers(name)
			if array != null: _shared[name] = array
	for name in _shared: material.set_shader_parameter(name, _shared[name])
	var place := PackedVector4Array(); var kind := PackedVector4Array(); var numbers := {}
	for i in _fabrics.size():
		var f: Dictionary = _fabrics[i]
		var size: Array = f.get("size", [.32, .32]); var offset: Array = f.get("offset", [0, 0])
		numbers[f.name] = i
		place.append(Vector4(1.0 / size[0], 1.0 / size[1], offset[0], offset[1]))
		kind.append(Vector4(f.get("sheen", .1), f.get("rough", .9), f.get("weave", 0), f.get("through", .1)))
	place.resize(40); kind.resize(40)
	material.set_shader_parameter("fabric_place", place); material.set_shader_parameter("fabric_kind", kind)
	var sets: Array = about.get("sets", SCARVES if about.get("hair", "") == "scarf" else [])
	for key in ["a", "b", "c"]:
		var colours := PackedVector4Array()
		for one: Dictionary in sets.slice(0, 16):
			var given: Array = one.get(key, ["", "e6e6e6"])
			var c := Color(str(given[1])).srgb_to_linear()
			colours.append(Vector4(c.r, c.g, c.b, numbers.get(given[0], 0)))
		colours.resize(16)
		material.set_shader_parameter("set_" + key, colours)
	material.set_shader_parameter("set_count", clampi(sets.size(), 1, 16))

static func _wears(material: ShaderMaterial, about: Dictionary) -> void:
	var woman: bool = about.get("sex", "m") == "w"; var child: bool = about.get("sex", "m") == "c"
	var age: String = about.get("age", "middle")
	var own: Dictionary = about.get("wears", {})
	var shares := PackedFloat32Array(); shares.resize(16)
	for i in range(1, WORN.size()):
		var share = own.get(WORN[i], SHARES[WORN[i]])
		if share is Dictionary: share = share.get(age, .2)
		elif share is Array: share = share[1 if woman else 0]
		shares[i] = float(share) * (.3 if child and not own.has(WORN[i]) else 1.0)
	material.set_shader_parameter("has_share", shares)
	var grey := {young = Vector4(.0, .0, .0, 0), middle = Vector4(.35, .4, .0, 0), old = Vector4(1, .8, .45, 0)}
	# (A head says itself how much greyer or less grey than others of its age: "grey", 1 as usual. Most women dye it.)
	material.set_shader_parameter("greying", grey.get(age, grey.middle) * float(about.get("grey", .3 if woman else 1.0)))

## Who may be what the crowds' plans call somebody (passenger_figures.gd PEOPLE: who walks in a skirt, who keeps to
## his phone; those numbers stay as they are), and what such people wear today: about one woman in six a sari, one man
## in seven a mundu, the others mostly churidars, shirts and trousers (an estimate, docs/people.md). [sex, garments with their shares, ages]. An outfit may say it itself: "as", "share".
const ROLES := {man_mundu = ["m", {shirt_mundu = .35, shirt_lungi = .1, shirt_trousers = .6}, ["young", "middle"]], elder_mundu = ["m", {shirt_mundu = .45, shirt_lungi = .1, shirt_trousers = .5}, ["old"]],
	man_trousers = ["m", {shirt_trousers = 1.0, tshirt_jeans = .5}, ["young", "middle", "old"]], man_phone = ["m", {tshirt_jeans = 1.0, polo_jeans = 1.0, shirt_trousers = .3}, ["young"]],
	man_office = ["m", {shirt_trousers = 1.0}, ["middle", "old"]], school_boy = ["c", {uniform = 1.0}, ["young"]],
	woman_sari = ["w", {sari = .4, set_mundu = .06, abaya = .12, churidar = .35, kurta = .25}, ["middle", "old"]],
	woman_churidar = ["w", {churidar = 1.0, kurta = 1.0, top_jeans = .35, abaya = .1}, ["young", "middle"]],
	woman_bag = ["w", {churidar = .8, kurta = 1.0, top_jeans = .5}, ["young", "middle"]],
	# (Of no crowd's plan: the station's own people, in colours of theirs, game/platform_life_figures.gd.)
	worker = ["m", {shirt_trousers = 1.0}, ["young", "middle"]], porter = ["m", {shirt_lungi = 1.0, shirt_mundu = .6, shirt_trousers = .4}, ["young", "middle"]]}
## Who sits in the clothes of whom, as long as there is none cut for sitting among their own.
const SITS_AS := {man_mundu = "man_trousers", elder_mundu = "man_trousers", man_office = "man_trousers", woman_sari = "woman_churidar", woman_bag = "woman_churidar"}
## Who is drawn in the place of whom until there are clothes for them: a grown lad rather than one of the old figures among the new
## people (game/passenger_figures.gd parts(), game/road_life.gd looks()).
const UNTIL := {school_boy = "man_phone"}
static func stand_in(role: String, id: int, seated: bool) -> Array:
	var own := cast(role, id, seated)
	return own if not own.is_empty() or not UNTIL.has(role) else cast(UNTIL[role], id, seated)
static var _casts := {}      # role -> [outfits by share, {outfit: heads}]

## The pieces the person `id` is drawn with, [head, outfit], where the crowds' plans call for a `role`; the same ones
## every time. Empty: nobody new for this role yet, the old figure is drawn.
static func cast(role: String, id: int, seated: bool) -> Array:
	if not on: return []
	if not _casts.has(role): _casts[role] = _cast_of(role)
	var known: Array = _casts[role]
	if known[0].is_empty(): return []
	# (Two numbers that fill a square evenly, so that people with numbers near each other differ in both.)
	var fit: String = known[0][int(fposmod(float(id) * .7548776662466927 + .13, 1.0) * known[0].size())]
	# (An outfit is cut standing or sitting; nobody sits in one cut for standing, a wrap would lie open.)
	if seated and not known[2].has(fit):
		if known[2].is_empty(): return cast(SITS_AS[role], id, true) if SITS_AS.has(role) else []
		fit = known[2].keys()[posmod(id, known[2].size())]
	var heads: Array = known[1][fit]
	var head: String = heads[int(fposmod(float(id) * .5698402909980532 + .41, 1.0) * heads.size())]
	return [head + "_sit", fit + "_sit"] if seated else [head, fit]

## All pieces cast() may give for a `role` to somebody who stands.
static func of_role(role: String) -> Array:
	if not on: return []
	if not _casts.has(role): _casts[role] = _cast_of(role)
	var out := {}
	for fit: String in _casts[role][1]:
		out[fit] = true
		for head: String in _casts[role][1][fit]:
			for name: String in with_cut([head]): out[name] = true
	return out.keys()

## The railway's own people: `which` of "pilot", "guard" is a set of colours an outfit has marked ("crew" in its "sets").
## {pieces: [head, outfit], seed: one that gives those colours}; empty: no such clothes yet, the old figure is drawn.
static func crew(which: String, id: int, seated: bool) -> Dictionary:
	if not on: return {}
	var all := manifest()
	for name: String in all:
		var sets: Array = all[name].get("sets", [])
		if not name.begins_with("fit_") or name.ends_with("_sit") or not exists(name + ("_sit" if seated else "")): continue
		for i in sets.size():
			if str(sets[i].get("crew", "")) != which: continue
			var heads := all.keys().filter(func(h): return h.begins_with("head_") and all[h].get("sex", "") == all[name].get("sex", "m") and all[h].get("age", "middle") != "old" and exists(h))
			if heads.is_empty(): return {}
			for k in 600:
				# (As passenger_figure.gdshaderinc chooses the set.)
				var candidate := fposmod(float(posmod(id, 9973) + k) * .6180339887, 1.0)
				if int(fposmod(candidate * 13.37 + .11, 1.0) * sets.size()) == i:
					var tail := "_sit" if seated else ""
					return {pieces = [heads[posmod(id, heads.size())] + tail, name + tail], seed = candidate}
	return crew("guard", id, seated) if which == "pilot" else {}      # (a driver in the guard's white, until there is their own)

static func _cast_of(role: String) -> Array:
	var fits := []; var with := {}; var sits := {}
	if not ROLES.has(role): return [fits, with, sits]
	var rule: Array = ROLES[role]; var all := manifest()
	for name: String in all:
		var o: Dictionary = all[name]
		if not name.begins_with("fit_") or name.ends_with("_sit") or o.get("sex", "") != rule[0] or not exists(name): continue
		var share: float = float(o.get("share", 1.0)) * (1.0 if role in o["as"] else 0.0) if o.has("as") else float(rule[1].get(o.get("garment", ""), 0.0)) * float(o.get("share", 1.0))
		if share <= 0.0: continue
		var ages: Array = rule[2].filter(func(a): return a in o.get("ages", rule[2]))
		var heads := []
		for h: String in all:
			var about: Dictionary = all[h]
			if not h.begins_with("head_") or about.get("sex", "") != rule[0] or not about.get("age", "middle") in ages or not exists(h): continue
			if o.has("hair") and not about.get("hair", "") in o.hair: continue     # (an abaya's outfit asks for "scarf")
			heads.append(h)
		if heads.is_empty(): continue
		with[name] = heads
		if exists(name + "_sit"): sits[name] = true
		for k in maxi(1, roundi(share * 20.0)): fits.append(name)
	# (Mixed, or one outfit's people would be those with numbers close together.)
	var order := RandomNumberGenerator.new(); order.seed = 7
	for i in range(fits.size() - 1, 0, -1):
		var j := order.randi_range(0, i); var held: String = fits[i]; fits[i] = fits[j]; fits[j] = held
	return [fits, with, sits]

## How the new person drawn with `pieces` sits: {g: for the instance data, offset: from the seat's mark, in its own frame,
## thing: what they hold, as the name of a piece, or ""}. `model`, `seat`: the coach's; "" on a platform, where `bench` is the kind
## of bench if that is known (passenger_motion.gd BENCHES).
static func sitting(id: int, pieces: Array, model := "", seat := -1, bench := "") -> Dictionary:
	var sex: String = info(pieces[1]).get("sex", "m")
	var at: Dictionary = Motion.seat(model, seat) if model != "" else (Motion.bench(bench) if bench != "" else {back = false})
	var way := Motion.sits_as(id, sex, at); var kind := Things.held(way)
	var place: Transform3D = at.get("place", Transform3D.IDENTITY)
	if at.has("room"): place = place.translated_local(Vector3(Motion.inwards(way, sex, at.room), 0, 0))     # (elbows stay in the coach)
	return {g = Motion.told(way, at.get("feet", 0.0)), place = place, none = at.has("none"), thing = "thing_%d_%s" % [kind, sex] if kind > 0 else ""}

## A piece under materials of its own, for those who are dressed or busy otherwise than the passengers: `dress` gets each of them
## ("material" and "shadow") once, when `key` is first asked for, which is to be before the journey
## (platform_life_figures.gd prepare()). Everything else is the piece's own. Its clock runs from the first draw() on.
static var _variants := {}      # piece#key -> what piece() gives
static func variant(name: String, key: String, dress: Callable) -> Dictionary:
	var full := name + "#" + key
	_lock.lock()
	var found: Dictionary = _variants.get(full, {})
	_lock.unlock()
	if not found.is_empty(): return found
	found = piece(name).duplicate()
	if found.is_empty(): return found
	found.erase("fading")      # (nobody of these fades out)
	for use in ["material", "shadow"]:
		if found.has(use): found[use] = found[use].duplicate(); dress.call(found[use], found.info)
	_lock.lock(); _variants[full] = found; _lock.unlock()
	return found

## Whether there are new people at all.
static var _any := -1
static func any() -> bool:
	if _any < 0: _any = 1 if on and not all_pieces().is_empty() else 0
	return _any == 1

## From the far level on (14 m, where a head is some thirty pixels high in a 4K picture) heads of the same sex, hair, grey and,
## for short hair, age share one of them: each head in sight is a batch of its own, and over a hundred of them, most with
## three people in it, were a third of what the new people cost at a station. Skin and clothes stay each person's own.
static var _far := {}
static func far(name: String) -> String:
	if not name.begins_with("head_"): return name
	if _far.is_empty():
		var first := {}
		for h: String in manifest():
			if not h.begins_with("head_") or not exists(h): continue
			var a := info(h); var hair: String = a.get("hair", "")
			var kind := "%s %s %s %s" % [a.get("sex", ""), hair, float(a.get("grey", 0.0)) >= 1.0, a.get("age", "") == "young" if hair == "short" else false]
			_far[h] = first.get_or_add(kind, h); _far[h + "_sit"] = _far[h] + "_sit"
	return _far.get(name, name)

## Somebody farther off than Figures.LOD_FAR_NEW is one mesh, head and outfit together, 600 triangles (tools/pack_people.gd _whole(),
## docs/people.md "From far off"). What sort of head theirs is there; "": none that a common one could stand for (a headscarf has colours of its own).
static func whole_kind(head: String) -> String:
	var a := info(head.trim_suffix("_sit")); var hair: String = a.get("hair", "")
	if hair == "scarf": return ""
	if a.get("sex", "") == "c": return hair
	return "old" if float(a.get("grey", 0.0)) > .5 else "dark"
## The name of the one piece somebody of these pieces is far off, or "".
static func whole(pieces: Array) -> String:
	if pieces.size() < 2: return ""
	var fit: String = pieces[1]; var seat := "_sit" if fit.ends_with("_sit") else ""
	if fit.ends_with("_floor_sit"): return ""
	var key: String = fit + "/" + str(pieces[0])
	if not _whole.has(key):
		var kind := whole_kind(pieces[0]); var name := "whole_%s_%s%s" % [fit.trim_suffix("_sit").trim_prefix("fit_"), kind, seat]
		_whole[key] = name if kind != "" and _wholes().has(name) else ""
	return _whole[key]
## The same for a face at a window (a headscarf's own colours are not missed there), or "".
static func whole_window(pieces: Array) -> String:
	var name := whole(pieces)
	if name != "" or pieces.size() < 2 or whole_kind(pieces[0]) != "": return name
	name = "whole_%s_dark_sit" % str(pieces[1]).trim_suffix("_sit").trim_prefix("fit_")
	return name if _wholes().has(name) else ""
static var _whole := {}
static var _whole_people = null
static var _whole_maps := []
static func _wholes() -> Dictionary:
	if _whole_people == null:
		_whole_people = {}
		if on and ResourceLoader.exists(FOLDER + "whole.res"):
			var held: Resource = load(FOLDER + "whole.res"); _whole_people = held.get_meta("people")
			for image: Image in held.get_meta("maps"): _whole_maps.append(ImageTexture.create_from_image(image))
	return _whole_people
static func _read_whole(name: String) -> Dictionary:
	var one: Dictionary = _wholes().get(name, {})
	if one.is_empty(): return {}
	var fit := piece(one.fit); var material: ShaderMaterial = fit.material.duplicate(); material.shader = HEAD
	for map in 3: material.set_shader_parameter(["colour_tex", "normal_tex", "orm_tex"][map], _whole_maps[map])
	material.set_shader_parameter("greying", piece(one.head).material.get_shader_parameter("greying"))
	var fading: ShaderMaterial = material.duplicate(); fading.shader = SHADER
	return {meshes = [one.mesh, one.mesh, one.mesh, one.mesh], material = material, fading = fading, pose = fit.pose, info = fit.info}

## Every piece anybody may be drawn with: read before the journey (passenger_crowd.gd setup).
static func all_pieces() -> Array:
	var out := {}
	if on:
		for role: String in ROLES:
			if not _casts.has(role): _casts[role] = _cast_of(role)
			for fit: String in _casts[role][1]:
				out[fit] = true
				if _casts[role][2].has(fit): out[fit + "_sit"] = true
				if exists(fit + "_floor_sit"): out[fit + "_floor_sit"] = true
				for head: String in _casts[role][1][fit]:
					for name: String in with_cut([head]): out[name] = true; out[name + "_sit"] = true
				if _casts[role][2].has(fit):
					for kind in range(1, Things.NAMES.size()): out["thing_%d_%s" % [kind, info(fit).get("sex", "m")]] = true
		for name: String in _wholes(): out[name] = true
	return out.keys()

## Whose clothes have no cut for the floor yet, and what they wear there (the mundu's was torn and is withdrawn).
const TORN := {fit_shirt_mundu01_floor_sit = "fit_shirt_trousers01_floor_sit"}
## The same person on the floor, their legs crossed: an outfit may have a cut of its own for that (tools/blender/people/clothes_floor.py).
static func on_floor(pieces: Array) -> Array:
	if pieces.size() < 2: return pieces
	var cut: String = str(pieces[1]).trim_suffix("_sit") + "_floor_sit"
	if TORN.has(cut): cut = TORN[cut]
	return [pieces[0], cut] + pieces.slice(2) if exists(cut) else pieces
static func crossed_only(pieces: Array) -> bool: return pieces.size() > 1 and str(pieces[1]).ends_with("_floor_sit")

## `pieces` and, last, the loose hair of the head among them, if it has any.
static func with_cut(pieces: Array) -> Array:
	if pieces.is_empty(): return pieces
	var head: String = pieces[0]; var plain := head.trim_suffix("_sit")
	return pieces + [plain + "_cut" + head.trim_prefix(plain)] if info(plain).has("cut") else pieces
