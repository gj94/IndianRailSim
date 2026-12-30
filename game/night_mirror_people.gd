extends RefCounted
## The people of the coach in its dark windows (docs/window-mirrors.md): those game/passenger_crowd.gd draws, drawn again with the
## mirrored coach (game/night_mirror.gd), by their own material and four lamps where the coach's hang. Only those a pane in view
## shows, nearest ones finer.
const Figures := preload("res://game/passenger_figures.gd")
const Mirror := preload("res://game/night_mirror.gd")
const MOST := 14             # of one figure in one pane's image
const REACH := 9.0           # metres from the eye: further off a mirrored face is a few pixels
const NEAR := 3.4            # metres to the image within which it has the middling figure, and the plain one beyond
const STEPS := 5             # of light: who sits under a berth has less of the lamps (the copy's "shade")
var _batches := {}           # [image, figure, detail, step of light] -> MultiMesh
var _shade := []             # [places of the seats, share of the lamps' light there]
var _held := []
var _sat := []               # the crowd's list of who sits here, and what is known of each
var _rows := []
var shown := 0               # how many are drawn now
var _lamps := []             # [the coach's fitting, side, lamp, step of light]
var _steps := {}             # the steps in use now
var _sides := []
var _root: Node3D

func setup(root: Node3D, sides: Array, shade: Array) -> void:
	_root = root; _sides = sides; _shade = shade

## How much of the lamps' light comes to someone here (in the vehicle's metres): that of the seat they sit in, all of it for
## whoever stands.
static func share_at(shade: Array, at: Vector3, seated: bool) -> float:
	var best := .5; var share := 1.0
	if seated and shade.size() == 2:
		for i in shade[0].size():
			var off := at.distance_to(shade[0][i])
			if off < best: best = off; share = shade[1][i]
	return share
static func step_of(share: float) -> int: return clampi(roundi(share * STEPS), 1, STEPS)

func _light(fittings: Array) -> void:
	if _lamps.is_empty():
		# (A set of lamps for each step of light, on a layer of its own.)
		for side: Dictionary in _sides: for step in range(1, STEPS + 1):
			for fitting: OmniLight3D in fittings:
				var lamp := OmniLight3D.new(); lamp.light_specular = 0.0; lamp.shadow_enabled = false; lamp.light_color = fitting.light_color
				lamp.omni_range = fitting.omni_range; lamp.omni_attenuation = fitting.omni_attenuation
				lamp.light_cull_mask = 1 << step; lamp.visible = false
				# (A light has no mirrored side: only its place is turned over.)
				_root.add_child(lamp); lamp.position = side.image.transform * fitting.position; _lamps.append([fitting, side, lamp, step])
	for l: Array in _lamps:
		var on: bool = _steps.has(l[3]) and not l[1].open.is_empty(); var lamp: OmniLight3D = l[2]
		if lamp.visible != on: lamp.visible = on
		if on: lamp.light_energy = l[0].light_energy * l[3] / STEPS

## What is always the same of someone who sits, worked out once for each seating (crowd.aboard gives a new list then); of whoever is
## afoot at every picture; one for each piece they are drawn with. [id, place in the car, kind, how it is drawn, its look, step of light, 0 or a number for the place]
func _row(person: Dictionary, pose: Transform3D) -> Array:
	var seated: bool = person.seated == true
	var data := Figures.custom(Figures.seed_of(person.id), person.get("step", 0.0), person.walk, person.get("cycles", 0.0), person.get("fade", 1.0), person.get("attends", false), 0 if seated else Figures.holding.get(person.id * 31 + 7, 0))
	var parts: Array = Figures.parts(Figures.rider(person.id), person.id, seated)
	# (The crowd has placed them on their cushion already, and knows how they sit.)
	if seated and person.has("g"):
		data.g = person.g
		if person.thing != "": parts = parts + [person.thing]
	return parts.map(func(kind: String) -> Array: return [person.id, pose.origin, kind, pose * Figures.figure(kind).pose, data,
		step_of(share_at(_shade, pose.origin, seated)), 0 if seated else hash(pose.origin)])

static func _in_car(at: Vector3) -> bool: return absf(at.x) <= 1.6 and absf(at.y - 1.3) <= 1.2

func update(crowd, model: Node3D, sides: Array, fittings: Array) -> void:
	var sitting: Array = crowd.aboard(model)
	if not is_same(sitting, _sat):
		_sat = sitting; _rows = []
		for person: Dictionary in sitting:
			if _in_car(person.at.origin): _rows.append_array(_row(person, person.at))
	var rows := _rows
	if not crowd.afoot().is_empty():
		var to_car := model.global_transform.affine_inverse(); rows = _rows.duplicate()
		for person: Dictionary in crowd.afoot():
			var pose: Transform3D = to_car * (person.pose as Transform3D)
			if _in_car(pose.origin) and absf(pose.origin.z) < 14.0: rows.append_array(_row(person, pose))
	var here := []; var key := []
	for side: Dictionary in sides:
		if side.open.is_empty(): continue
		var x: float = side.sign * side.plane; var eye: Vector3 = side.eye
		for row: Array in rows:
			var at: Vector3 = row[1]
			if at.distance_squared_to(eye) > REACH * REACH: continue
			var middle := Vector3(2.0 * x - at.x, at.y + .75, at.z)
			if not Mirror.through(eye, middle, .75, x, side.open): continue
			var detail := 1 if middle.distance_to(eye) < NEAR else 2
			here.append([row, side.image, detail]); key.append(row[0]); key.append(side.sign * detail); key.append(row[6])
	if key == _held: _light(fittings); return
	_held = key; shown = here.size(); _steps = {}
	for entry: Array in here: _steps[entry[0][5]] = true
	_light(fittings)
	var counts := {}
	for entry: Array in here:
		var row: Array = entry[0]
		var which := [entry[1], row[2], entry[2], row[5]]
		if not _batches.has(which): _batches[which] = _make(entry[1], row[2], entry[2], row[5])
		var n: int = counts.get(which, 0)
		if n >= MOST: continue
		counts[which] = n + 1
		var mm: MultiMesh = _batches[which]
		mm.set_instance_transform(n, row[3])
		mm.set_instance_custom_data(n, row[4])
	for which: Array in _batches: _batches[which].visible_instance_count = counts.get(which, 0)

func _make(image: Node3D, kind: String, detail: int, step: int) -> MultiMesh:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
	mm.mesh = Figures.figure(kind).meshes[detail]; mm.instance_count = MOST; mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.material_override = Figures.figure(kind).material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.custom_aabb = AABB(Vector3(-2, 0, -13), Vector3(4, 5, 26))
	node.layers = 1 << step
	node.name = "People"; image.add_child(node, true)
	return mm
