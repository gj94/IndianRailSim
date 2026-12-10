extends Node3D
## One station's waiting crowd (game/platform_crowd_plan.gd), drawn with the MPFB figures
## (game/passenger_figures.gd, docs/people.md). The station's builder only lists the people
## (plain data: it may run on a worker thread); the meshes are made on the main thread when
## the camera first comes near.
##
## Hundreds of people stand at a big station, so nobody is drawn with more triangles than
## they can show: each person is put in one of three batches by distance from the camera
## (full mesh, about 2800 triangles, about 700), re-sorted only when the camera has moved
## SORT_STEP metres. Those within the mid distance get the low mesh as their shadow; the
## far ones cast none. One draw per figure and level in use, whatever the head count.
const Figures := preload("res://game/passenger_figures.gd")
const SORT_STEP := 1.5
## Who waits standing, in tenths: Kerala platforms are mostly men in shirt and mundu or
## trousers, women in saris and churidars, with schoolchildren and office-goers among them.
const STANDING := [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 6, 7, 7, 8, 0, 3, 1, 4, 6, 8]
## [figure index into Figures.PEOPLE, seated, Transform3D in this node's space, id]; _ready adds
## [talks (0, or 1 / 2 for the two of a pair), the pair's phase] and turns pairs to each other.
var people: Array = []
var _batches := {}       # figure*8 + seated*4 + level -> {mm, node, count}
var _levels := PackedInt32Array()
## 1 for whoever stands under open sky: in rain their clothes, hair and skin wet
## (game/shaders/passenger_real.gdshader, flag 128 in the custom data's alpha).
var _open := PackedByteArray()
## TRAIN_GAME_DRY_PEOPLE=1: nobody gets wet (as before 10 Dec 2026, for comparisons).
static var dry_people := OS.get_environment("TRAIN_GAME_DRY_PEOPLE") == "1"
var _sorted_at := Vector3(INF, INF, INF)
var _centre := Vector3.ZERO
var _radius := 0.0
var _built := false
var _detail := 1.0
var _holding := -1
## The batches still to make, [base, head count], one a frame while the camera closes in
## (perf agent, 10 Dec 2026: all of a big station's at once cost one frame 10-30 ms, at the
## moment the crowd first came in reach at line speed). Empty and _built once all are made.
var _to_make: Array = []
var _counted := false
## How far beyond the people's reach the batches begin to be made.
const PREPARE := 150.0
## Not drawn at all (tools and tests that want the bare station).
static var enabled := true
## Re-sorts made and the time they took, all crowds together (for profiling).
static var sorts := 0
static var sort_usec := 0

func _init() -> void:
	name = "WaitingCrowd"

## `id` picks the person: figure, colours, pose, the timing of every glance.
func add(at: Transform3D, id: int, is_seated: bool, open_sky: bool = false) -> void:
	people.append([figure_of(id, is_seated), is_seated, at, id])
	_open.append(1 if open_sky and not dry_people else 0)

## Which of Figures.PEOPLE the waiting person `id` is.
static func figure_of(id: int, is_seated: bool) -> int:
	return posmod(id, Figures.RIDERS) if is_seated else STANDING[posmod(id / 7, STANDING.size())]

func _ready() -> void:
	if people.is_empty() or not enabled:
		set_process(false)
		return
	var box := AABB((people[0][2] as Transform3D).origin, Vector3.ZERO)
	for person in people: box = box.expand((person[2] as Transform3D).origin)
	_centre = box.get_center()
	_radius = box.size.length() * .5 + 2.0
	_levels.resize(people.size())
	_levels.fill(3)
	var spots := []
	for person in people: spots.append([(person[2] as Transform3D).origin, person[1], person[3], person[0]])
	var pairs := talkers(spots)
	for i in people.size():
		var person: Array = people[i]
		var talk: Dictionary = pairs.get(i, {})
		person.append(int(talk.get("role", 0)))
		person.append(float(talk.get("phase", 0.0)))
		if not talk.is_empty(): person[2] = Transform3D(Basis.looking_at(talk.facing), (person[2] as Transform3D).origin)

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye: Vector3 = global_transform.affine_inverse() * camera.global_position
	var reach: float = Figures.LOD_END * Figures.detail * Figures.LOD_SLACK + _radius
	var away := eye.distance_squared_to(_centre)
	if away > reach * reach:
		if visible: visible = false
		if not _built and away < (reach + PREPARE) * (reach + PREPARE): _make_some()
		return
	if not visible:
		visible = true
		_sorted_at = Vector3(INF, INF, INF)
	Figures.tick()
	if eye.distance_squared_to(_sorted_at) < SORT_STEP * SORT_STEP and _detail == Figures.detail and _holding == Figures.holding_version: return
	_sorted_at = eye
	_detail = Figures.detail
	_holding = Figures.holding_version
	var began := Time.get_ticks_usec()
	if not _built: _build()
	for key in _batches: _batches[key].count = 0
	for i in people.size():
		var person: Array = people[i]
		var at: Transform3D = person[2]
		var level := Figures.lod_for(eye.distance_to(at.origin), _levels[i] if _levels[i] < 3 else -1)
		_levels[i] = level
		if level > 2: continue
		var base: int = person[0] * 8 + (4 if person[1] else 0)
		var data := Figures.custom(Figures.seed_of(person[3]), 0.0, 0.0, person[5], 1.0, false, Figures.holding.get(person[3], 0), person[4])
		if i < _open.size() and _open[i] != 0: data.a += 128.0
		for index in ([level, 3] if level <= 1 else [level]):
			var batch: Dictionary = _batches[base + index]
			batch.mm.set_instance_transform(batch.count, at * batch.pose)
			batch.mm.set_instance_custom_data(batch.count, data)
			batch.count += 1
	for key in _batches:
		var batch: Dictionary = _batches[key]
		batch.mm.visible_instance_count = batch.count
		batch.node.visible = batch.count > 0
	sorts += 1
	sort_usec += Time.get_ticks_usec() - began

## Who talks to whom: people standing within a step of each other pair off, about half of
## those who could, and turn towards each other (a little open, as people stand to talk).
## `spots` [[place Vector3, seated, id, figure]]; returns {index: {facing, role 1 or 2, phase}}.
## The same for anyone who asks (game/weather_umbrellas.gd puts umbrellas in their hands).
static func talkers(spots: Array) -> Dictionary:
	var out := {}
	if Figures.plain: return out
	var cells := {}
	for i in spots.size():
		# Seated people, and the man reading his phone, keep to themselves.
		if spots[i][1] or spots[i][3] == 2: continue
		var o: Vector3 = spots[i][0]
		var cell := Vector2i(floori(o.x / 1.3), floori(o.z / 1.3))
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(i)
	for i in spots.size():
		if out.has(i) or spots[i][1] or spots[i][3] == 2: continue
		var o: Vector3 = spots[i][0]
		var cell := Vector2i(floori(o.x / 1.3), floori(o.z / 1.3))
		var best := -1; var best_d := 1.3
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for j: int in cells.get(cell + Vector2i(dx, dz), []):
					if j <= i or out.has(j): continue
					var d: float = Vector2(spots[j][0].x - o.x, spots[j][0].z - o.z).length()
					if d > .5 and d < best_d and absf(spots[j][0].y - o.y) < .3: best = j; best_d = d
		if best < 0 or posmod(int(spots[i][2]) / 13 + int(spots[best][2]) / 17, 9) >= 5: continue
		var to: Vector3 = spots[best][0] - o
		to = Vector3(to.x, 0, to.z).normalized()
		var phase := fposmod(float(posmod(int(spots[i][2]), 9973)) * .6180339887, 1.0)
		out[i] = {facing = to.rotated(Vector3.UP, .32), role = 1, phase = phase}
		out[best] = {facing = (-to).rotated(Vector3.UP, -.32), role = 2, phase = phase}
	return out

## How many people stand at each level of detail seen from `eye` (this node's space); for tests.
func census(eye: Vector3) -> Array:
	var counts := [0, 0, 0, 0]
	for person in people: counts[Figures.lod_for(eye.distance_to((person[2] as Transform3D).origin))] += 1
	return counts

## Every batch at once (the camera came into reach before they were all made).
func _build() -> void:
	while not _built: _make_some()

## One figure's batches (all four levels); _built once the last is made.
func _make_some() -> void:
	if not _counted:
		_counted = true
		var counts := {}
		for person in people:
			var base: int = person[0] * 8 + (4 if person[1] else 0)
			counts[base] = counts.get(base, 0) + 1
		for base: int in counts: _to_make.append([base, counts[base]])
	if not _to_make.is_empty():
		var next: Array = _to_make.pop_back()
		var base: int = next[0]
		var is_seated: bool = (base & 4) != 0
		var figure: Dictionary = Figures.figure(Figures.kind(Figures.PEOPLE[base >> 3], is_seated))
		# Full, mid, low, and the low mesh again as the shadow of those within the mid distance.
		for level in 4:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = figure.meshes[2 if level == 3 else level]
			mm.instance_count = next[1]
			mm.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.name = "%s_%d" % [Figures.PEOPLE[base >> 3], level]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level == 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			add_child(node)
			_batches[base + level] = {mm = mm, node = node, count = 0, pose = figure.pose}
	_built = _to_make.is_empty()
