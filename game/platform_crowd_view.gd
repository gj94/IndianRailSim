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
## [figure index into Figures.PEOPLE, seated, Transform3D in this node's space, id]
var people: Array = []
var _batches := {}       # figure*8 + seated*4 + level -> {mm, node, count}
var _levels := PackedInt32Array()
var _sorted_at := Vector3(INF, INF, INF)
var _centre := Vector3.ZERO
var _radius := 0.0
var _built := false
var _detail := 1.0
## Not drawn at all (tools and tests that want the bare station).
static var enabled := true

func _init() -> void:
	name = "WaitingCrowd"

## `id` picks the person: figure, colours, pose, the timing of every glance.
func add(at: Transform3D, id: int, is_seated: bool) -> void:
	var figure: int = posmod(id, Figures.RIDERS) if is_seated else STANDING[posmod(id / 7, STANDING.size())]
	people.append([figure, is_seated, at, id])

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

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye: Vector3 = global_transform.affine_inverse() * camera.global_position
	var reach: float = Figures.LOD_END * Figures.detail * Figures.LOD_SLACK + _radius
	if eye.distance_squared_to(_centre) > reach * reach:
		if visible: visible = false
		return
	if not visible:
		visible = true
		_sorted_at = Vector3(INF, INF, INF)
	Figures.tick()
	if eye.distance_squared_to(_sorted_at) < SORT_STEP * SORT_STEP and _detail == Figures.detail: return
	_sorted_at = eye
	_detail = Figures.detail
	if not _built: _build()
	for key in _batches: _batches[key].count = 0
	for i in people.size():
		var person: Array = people[i]
		var at: Transform3D = person[2]
		var level := Figures.lod_for(eye.distance_to(at.origin), _levels[i] if _levels[i] < 3 else -1)
		_levels[i] = level
		if level > 2: continue
		var base: int = person[0] * 8 + (4 if person[1] else 0)
		var data := Figures.custom(Figures.seed_of(person[3]), 0.0, 0.0, 0.0)
		for index in ([level, 3] if level <= 1 else [level]):
			var batch: Dictionary = _batches[base + index]
			batch.mm.set_instance_transform(batch.count, at * batch.pose)
			batch.mm.set_instance_custom_data(batch.count, data)
			batch.count += 1
	for key in _batches:
		var batch: Dictionary = _batches[key]
		batch.mm.visible_instance_count = batch.count
		batch.node.visible = batch.count > 0

## How many people stand at each level of detail seen from `eye` (this node's space); for tests.
func census(eye: Vector3) -> Array:
	var counts := [0, 0, 0, 0]
	for person in people: counts[Figures.lod_for(eye.distance_to((person[2] as Transform3D).origin))] += 1
	return counts

func _build() -> void:
	_built = true
	var counts := {}
	for person in people:
		var base: int = person[0] * 8 + (4 if person[1] else 0)
		counts[base] = counts.get(base, 0) + 1
	for base: int in counts:
		var is_seated: bool = (base & 4) != 0
		var figure: Dictionary = Figures.figure(Figures.kind(Figures.PEOPLE[base >> 3], is_seated))
		# Full, mid, low, and the low mesh again as the shadow of those within the mid distance.
		for level in 4:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = figure.meshes[2 if level == 3 else level]
			mm.instance_count = counts[base]
			mm.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.name = "%s_%d" % [Figures.PEOPLE[base >> 3], level]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level == 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			add_child(node)
			_batches[base + level] = {mm = mm, node = node, count = 0, pose = figure.pose}
