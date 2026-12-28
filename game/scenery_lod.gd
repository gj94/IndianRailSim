extends RefCounted
## One placement partition and one conservative AABB for every representation.
## Godot measures visibility ranges from the AABB centre, not the node origin.
const Cells:=preload("res://game/spatial_batches.gd")
const InstanceBuffer:=preload("res://game/instance_buffer.gd")

static func groups(placements: Array,parts: Array,cell_size: float=64.0) -> Array:
	if parts.is_empty():return []
	var model_bounds:=AABB()
	var first:=true
	for part in parts:
		var box: AABB=part.mesh.get_aabb()
		if part.get("impostor",false):
			# The shader rotates the quad toward the eye. Its unrotated, planar
			# AABB cannot describe its silhouette from every camera direction.
			var radius: float=part.mesh.size.x*.5
			box=AABB(Vector3(-radius,box.position.y,-radius),Vector3(radius*2,box.size.y,radius*2))
		box=part.transform*box
		model_bounds=box if first else model_bounds.merge(box)
		first=false
	var result:=[]
	for group in Cells.split(placements,cell_size).values():
		first=true
		var bounds:=AABB()
		for pose: Transform3D in group.transforms:
			var box: AABB=pose*model_bounds
			bounds=box if first else bounds.merge(box)
			first=false
		group.bounds=bounds.grow(.6) # Covers the wind's sway and lean (docs/weather.md, up to about .55 m at a frond tip) and scaled instances.
		# How far a placement stands from the point Godot measures the batch from.
		var centre:=bounds.get_center()
		var reach:=0.0
		for pose: Transform3D in group.transforms:
			reach=maxf(reach,Vector2(pose.origin.x-centre.x,pose.origin.z-centre.z).length())
		group.reach=reach
		result.append(group)
	return result

## A batch of places packed already (near_trees.gd).
static func batch(mesh: Mesh,places: PackedFloat32Array,bounds: AABB) -> MultiMeshInstance3D:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
	mm.mesh=mesh;mm.instance_count=places.size()/InstanceBuffer.WIDTH
	if not places.is_empty():mm.buffer=places
	mm.custom_aabb=bounds
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm;node.custom_aabb=bounds
	return node
static func packed(group: Dictionary,part: Dictionary) -> PackedFloat32Array:return _packed(group,part)

## The billboards of many small batches as one of `cell` metres: each carries the end and reach of its own model batch,
## so they need not be cut as the models are. `groups` are the models' batches, `part` the billboard's. The order is
## that of the player's vegetation density: at each setting the same trees stand as models and as billboards.
const DENSITIES := [.5,.75,1.0]
static func billboards(groups: Array,part: Dictionary,nominal: float,far: float,kind: String,cell: float) -> Array:
	var cells:={}
	for group: Dictionary in groups:
		var key:=Vector2i(floori((group.origin.x+1.0)/cell),floori((group.origin.z+1.0)/cell))
		if not cells.has(key):cells[key]=[]
		cells[key].append(group)
	var out:=[];var scaled_by:=distance_class(kind)
	for key: Vector2i in cells:
		var origin:=Vector3(key.x*cell,0,key.y*cell)
		var ranks:=[[],[],[]];var bounds:=AABB();var first:=true
		for group: Dictionary in cells[key]:
			var ends:=model_end(group,nominal);var own:=float(group.get("reach",45.0))
			var off: Vector3=group.origin-origin
			var box:=AABB(group.bounds.position+off,group.bounds.size)
			bounds=box if first else bounds.merge(box);first=false
			var n: int=group.transforms.size()
			for i in n:
				var pose: Transform3D=group.transforms[i];var custom:=carried(_seed(group,pose),ends,own,scaled_by)
				pose.origin+=off
				for r in DENSITIES.size():
					if i<maxi(1,floori(n*DENSITIES[r])):ranks[r].append([pose*part.transform,custom]);break
		var poses:=[];var customs:=PackedColorArray();var counts:={}
		for r in DENSITIES.size():
			for one in ranks[r]:poses.append(one[0]);customs.append(one[1])
			counts[DENSITIES[r]]=poses.size()
		var node:=batch(part.mesh,InstanceBuffer.pack(poses,customs),bounds)
		preload("res://game/draw_pace.gd").mesh(part.mesh)
		node.position=origin
		node.set_meta("density_counts",counts)
		node.visibility_range_end=far;node.visibility_range_end_margin=0.0;node.visibility_range_begin_margin=0.0
		node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		# Drawn at every distance: the shader leaves out each one whose model stands, and none while that is still being made.
		out.append(node)
	return out

static func instance(group: Dictionary,part: Dictionary) -> MultiMeshInstance3D:
	var packed:=_packed(group,part)
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
	mm.mesh=part.mesh;mm.instance_count=group.transforms.size()
	if mm.instance_count>0:mm.buffer=packed
	# Explicit static bounds avoid repeated instance-bound scans and keep all
	# LOD/density variants at exactly the same distance from the observer.
	mm.custom_aabb=group.bounds
	preload("res://game/draw_pace.gd").mesh(part.mesh)
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm;node.position=group.origin
	node.custom_aabb=group.bounds
	if part.get("impostor",false):node.set_meta("packed",packed) # billboard() adds to it
	return node

## The batch's instances as one buffer. The levels of one batch mostly stand at the same
## poses, so what was packed for one serves the next.
static func _packed(group: Dictionary,part: Dictionary) -> PackedFloat32Array:
	var billboard_part: bool=part.get("impostor",false)
	var last: Array=group.get("packed",[])
	if not last.is_empty() and last[0]==part.transform and last[1]==billboard_part:return last[2]
	var poses:=[];var customs:=PackedColorArray()
	for pose: Transform3D in group.transforms:
		poses.append(pose*part.transform)
		# Billboards: no model to hand over from until billboard() says so.
		customs.append(Color(_seed(group,pose),0,0,0) if billboard_part else Color(_seed(group,pose),.5,.5,1))
	var packed:=InstanceBuffer.pack(poses,customs)
	group.packed=[part.transform,billboard_part,packed]
	return packed

## Hand-over between a model and its billboard (docs/detail-hand-over.md).
## Godot's own visibility-range fade moves a fading object into the
## transparent pass, where nothing writes depth: the trees of a batch in its
## fade band drew over each other in batch order and flickered, and the
## billboard shader's ALPHA replaced the fade altogether. So nothing here
## fades through the engine. Model levels switch outright; the billboard
## appears over the model tree by tree, dithered in its own shader, in the
## opaque pass.
const HYSTERESIS := 2.0      # a level changes this far beyond its distance, so it never chatters
const HAND_OVER_BAND := 12.0 # metres over which one tree's billboard dithers in

const NEAR_ENOUGH := 110.0   # no tree turns into a billboard nearer than this (or than its kind's own range)

## Where a batch's last model level ends, for a kind whose model nominally ends
## at `nominal`. A batch goes all at once and its nearest tree is `reach`
## nearer than its centre, so a short-range kind (bananas at 85 m) would show
## billboards from 40 m. Those batches stay longer, until their nearest tree is
## at the kind's own range; long-range kinds (lineside trees, 190 m) keep their
## range, and their trees turn at about 150-175 m.
static func model_end(group: Dictionary,nominal: float) -> float:
	return maxf(nominal,minf(nominal,NEAR_ENOUGH)+HYSTERESIS+float(group.get("reach",45.0)))

## A model level between two distances from the eye.
static func level(node: GeometryInstance3D,begin: float,end: float) -> void:
	node.visibility_range_begin=begin;node.visibility_range_end=end
	node.visibility_range_begin_margin=HYSTERESIS if begin>0.0 else 0.0
	node.visibility_range_end_margin=HYSTERESIS
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

## Several levels of one model, one after another: `last` ends at a billboard or at nothing. A margin alone leaves
## a gap: the engine shows a node only once it is a margin INSIDE its range, so a batch that first comes into being
## within 2 m of a joint (a journey begun at a halt, a change of view along the train) had neither level drawn,
## and its trees were missing until the train moved. The ranges overlap by the margin instead.
const JOINT := .5
static func joined(node: GeometryInstance3D,begin: float,end: float,last: bool) -> void:
	level(node,begin,end)
	if begin>0.0:node.visibility_range_begin=begin-JOINT;node.visibility_range_begin_margin=JOINT
	if not last:node.visibility_range_end=end+JOINT;node.visibility_range_end_margin=JOINT
	if node.has_meta("shadow_band"):node.set_meta("shadow_band",Vector2(node.visibility_range_begin,node.visibility_range_end))

## Which distance setting moves a kind's ranges (graphics_options.gd): 1 the
## vegetation distance, 2 the building distance, 3 neither.
static func distance_class(kind: String,house: bool=false) -> int:
	kind=kind.to_lower()
	for token in ["grass","verge","palm","tree","shrub","reeds","banana","rice","coconut","jackfruit","scrub","bamboo"]:
		if token in kind:return 1
	if house or "bld_" in kind or kind in ["kerala_veranda","laterite_cottage","coastal_shop","workshop"]:return 2
	return 3

## The billboard batch that takes over from a model batch ending at `model_end`.
## Each billboard carries its batch's model end and reach beside its seed (the
## MultiMesh's per-instance data: an instance uniform on the node would be simpler,
## but Godot allows those on about 4,000 objects and the map has more batches).
## The shader turns them into distances with the player's distance setting, the
## `detail_hand_over` shader global (x vegetation factor, y building factor,
## z hysteresis, w band).
## `model_reach`: the reach of the model batches, when they are smaller than this one.
static func billboard(node: MultiMeshInstance3D,group: Dictionary,model_end: float,far: float,kind: String,house: bool=false,model_reach: float=-1.0) -> void:
	var spread:=float(group.get("reach",45.0))
	var reach:=spread if model_reach<0.0 else model_reach
	var scaled_by:=distance_class(kind,house)
	node.set_meta("hand_over",{reach=reach,model_end=model_end,spread=spread})
	var mm:=node.multimesh
	# Always as one buffer: single writes here made the renderer read the batch back first, with
	# every frame under way finished and waited for (docs/smooth-steps.md; the kit houses did).
	assert(node.has_meta("packed"),"A billboard's part needs impostor=true in instance()")
	var packed: PackedFloat32Array=node.get_meta("packed");node.remove_meta("packed")
	for i in range(12,packed.size(),InstanceBuffer.WIDTH): # its seed is there already
		packed[i+1]=model_end;packed[i+2]=reach;packed[i+3]=scaled_by
	if not packed.is_empty():mm.buffer=packed
	node.visibility_range_end=far;node.visibility_range_end_margin=0.0
	node.visibility_range_begin_margin=0.0
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	hand_over(node,1.0)

## What one billboard carries: r its seed (palette, variety), g where its model
## batch ends, b the batch's reach, a which distance setting scales the range.
static func carried(seed: float,model_end: float,reach: float,scaled_by: int) -> Color:
	return Color(seed,model_end,reach,scaled_by)

static func _seed(group: Dictionary,pose: Transform3D) -> float:
	var p: Vector3=group.origin+pose.origin
	return float(posmod(roundi(p.x*17+p.z*31),127))/126.0

## Where one billboard appears (x), is whole (y) and where its model is certainly
## gone (z), in metres from the eye; the shader computes the same. The model
## batch is measured from its centre and goes all at once; a tree in it stands
## up to `reach` nearer or farther. Every billboard is whole before the batch
## can go, and stays drawn in front of the model until the batch is certainly gone.
static func bands(model_end: float,reach: float,factor: float) -> Vector3:
	var margin:=HYSTERESIS*factor
	var whole:=maxf(model_end*factor-margin-reach,0.0)
	return Vector3(maxf(whole-HAND_OVER_BAND,0.0),whole,model_end*factor+margin+reach)

## The billboard batch is drawn from where its nearest tree can start to appear.
static func hand_over(node: GeometryInstance3D,factor: float) -> void:
	var data: Dictionary=node.get_meta("hand_over")
	node.visibility_range_begin=maxf(bands(data.model_end,data.reach,factor).x-float(data.get("spread",data.reach)),0.0)

## The shader global the billboards read (graphics_options.gd sets it; the
## project's default is the full distance). The band is negative while a temporal
## anti-aliasing runs: the billboard's pattern then moves every frame and the
## anti-aliasing blends it into a smooth cross-fade (scenery_impostor.gdshader).
## Whether one runs is read once the settings have been applied (deferred).
static var _distances:=Vector2.ONE
static func distances() -> Vector2:return _distances
static func set_distance(vegetation: float,building: float) -> void:
	_distances=Vector2(vegetation,building)
	_publish(false)
	_publish.call_deferred(true)
static func _publish(look_at_viewport: bool) -> void:
	var band:=HAND_OVER_BAND
	var tree:=Engine.get_main_loop() as SceneTree
	if look_at_viewport and tree!=null and tree.root!=null and temporal(tree.root):band=-band
	RenderingServer.global_shader_parameter_set("detail_hand_over",Vector4(_distances.x,_distances.y,HYSTERESIS,band))
## A temporal anti-aliasing or upscaler accumulates frames.
static func temporal(viewport: Viewport) -> bool:
	return viewport.use_taa or viewport.scaling_3d_mode in [Viewport.SCALING_3D_MODE_FSR2]
