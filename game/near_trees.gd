extends Node3D
## The near models and shadows of a tile's trees, made when the camera comes within reach and dropped behind it
## (docs/trees.md "How they are drawn"). A tile's far trees are billboards alone.
##
## Every batch of a MultiMesh has a buffer of its own, and Direct3D 12 gives each buffer at least 64 KB however little
## is in it. With 26 kinds of tree, 64 m cells, four levels and three shadows, 25 tiles of Kollam held 15,900 batches,
## most of them for one to three trees: about 800 MB of graphics memory for 5 MB of places (27 December 2026).
##
## Nothing here may cost a frame: a set (the levels and shadows of one cell's trees of a kind) is made 60 m before it
## can be seen, within BUDGET_USEC a frame, nearest first, and mostly of the nodes and buffers of a set dropped behind
## the train. After a jump of the camera the same goes on for some frames; until a tree has its model its billboard
## stands (the shader global near_trees_radius: how far from the eye all models are there).
const Lod := preload("res://game/scenery_lod.gd")
const InstanceBuffer := preload("res://game/instance_buffer.gd")
const AHEAD := 60.0          # metres before a set can be seen that it is made
const BEHIND := 60.0         # and after that it is dropped: farther, so that a train standing at the edge changes nothing
const LOOK_EVERY := 8        # each tile is looked through once in so many frames
const JUMP := 40.0           # metres in a frame: another view, every tile is looked through at once
const BUDGET_USEC := 300     # a frame, for sets not needed yet
const BUDGET_LATE_USEC := 1500 # and when some are needed now
const DROPS := 30            # sets dropped a frame: after a jump there are hundreds, 4 ms of them
const SPARE := 160           # dropped sets kept for the next
## A set's buffers hold one of these numbers of trees, so that most sets dropped fit the next wood of their kind.
## Never give a MultiMesh that holds places another mesh: the renderer then reads its buffer back from the card for the
## box around it, 17 ms a set (27 December 2026). So a set stays with its kind.
const SIZES := [1,2,3,4,6,8,12,16,24,32,48,64,96,128,192,256,384,512,768,1024]
const ALL := 1.0e6
const SHADOW_END := 340.0    # trackside_assets.gd SHADOW_END and its margin (tests/test_near_trees.gd)
static var options           # graphics_options.gd, for the player's distances
static var _dresser
static var _tiles := []      # the holders in the scene
static var _spare := {}      # kind -> {size: sets of nodes}
static var _spares := 0
static var _eye := Vector3(INF,INF,INF)
static var _tick := 0
static var _drops := 0       # left this frame
static var _radius := ALL
## For traces and tests: sets made anew, made of spares, dropped; the longest frame here and the longest single set.
static var stats := {made=0,reused=0,dropped=0,frame_usec=0,set_usec=0,total_usec=0,late_frames=0}

var plans := []              # {kind, key, origin, bounds, centre, packed, parts, last, made}
var _box := AABB()
var _wanted := []            # plans within reach and not made
var made := 0                # sets there are now

## `parts` as trackside_assets.gd flush() lists them, without the billboard; called by the builders.
static func plan(root: Node3D,kind: String,group: Dictionary,parts: Array,last: float) -> void:
	var holder=root.get_meta("near_trees") if root.has_meta("near_trees") else null
	if holder==null:
		holder=load("res://game/near_trees.gd").new();holder.name="NearTrees"
		root.set_meta("near_trees",holder);root.add_child(holder)
	holder._add({kind=kind,origin=group.origin,bounds=group.bounds,reach=float(group.get("reach",45.0)),packed=Lod.packed(group,parts[0]),parts=parts,last=last,shade=_shade(kind),made=[]})

static var _models # (loaded, not preloaded: that script names others that name this one)
static func _shade(kind: String) -> float:
	if _models==null:_models=load("res://game/tree_models.gd")
	var small: float=_models.shadow_end(kind)
	return small if small>0.0 else SHADOW_END

func _add(item: Dictionary) -> void:
	var box:=AABB(item.origin+item.bounds.position,item.bounds.size)
	item.centre=box.get_center()
	item.count=item.packed.size()/InstanceBuffer.WIDTH;item.size=item.count
	for size: int in SIZES:
		if size>=item.count:item.size=size;break
	item.packed.resize(item.size*InstanceBuffer.WIDTH) # (the rest is not drawn)
	_box=box if plans.is_empty() else _box.merge(box)
	plans.append(item)

func _enter_tree() -> void:_tiles.append(self)
func _exit_tree() -> void:_tiles.erase(self)

## How far from the eye anything of a set is drawn.
static func needed(last: float,shade: float=SHADOW_END) -> float:
	var shadows: float=shade
	if options!=null:shadows=minf(shadows,options.values.shadow_distance*1.2) if options.values.shadows>0 else 0.0
	return maxf(last*Lod.distances().x+Lod.HYSTERESIS,shadows)

## Once a frame (geographic_world.gd update), with the camera's place in the scene. `hurry`: no budget (behind the
## loading screen, tests).
static func step(eye: Vector3,hurry: bool=false) -> void:
	var began:=Time.get_ticks_usec()
	_tick+=1
	var jumped:=not _eye.is_finite() or eye.distance_to(_eye)>JUMP
	_eye=eye;_drops=1000000 if hurry else DROPS
	var farthest:=needed(400.0)+AHEAD+BEHIND
	var wanted:=[]
	for i in _tiles.size():
		var tile=_tiles[i]
		if jumped or hurry or (i+_tick)%LOOK_EVERY==0:tile._look(tile.to_local(eye),farthest)
		for item: Dictionary in tile._wanted:
			if item.made.is_empty():wanted.append(item)
	var radius:=ALL;var late:=false
	if not wanted.is_empty():
		wanted.sort_custom(func(a,b):return a.need<b.need) # the most overdue first
		var left:=wanted.size()
		late=wanted[0].need<0.0
		var budget:=BUDGET_LATE_USEC if late else BUDGET_USEC
		for item: Dictionary in wanted:
			if not hurry and Time.get_ticks_usec()-began>budget:break
			var one:=Time.get_ticks_usec()
			item.tile._make(item);left-=1
			stats.set_usec=maxi(stats.set_usec,Time.get_ticks_usec()-one)
		for item: Dictionary in wanted.slice(wanted.size()-left):
			if item.need<0.0:radius=minf(radius,maxf(item.away-item.reach-8.0,0.0))
	if radius!=_radius:
		_radius=radius
		RenderingServer.global_shader_parameter_set("near_trees_radius",radius)
	if late:stats.late_frames+=1
	var spent:=Time.get_ticks_usec()-began
	stats.frame_usec=maxi(stats.frame_usec,spent);stats.total_usec+=spent

## Finds what is to be made for an eye at `eye` (this node's space), and drops what is out of reach.
func _look(eye: Vector3,farthest: float) -> void:
	_wanted.clear()
	var seen:=is_visible_in_tree()
	if made==0 and (not seen or eye.distance_to(eye.clamp(_box.position,_box.end))>farthest):return
	for item: Dictionary in plans:
		var away: float=eye.distance_to(item.centre) if seen else INF;var need:=needed(item.last,item.shade)
		if item.made.is_empty():
			if away<need+AHEAD:
				item.need=away-need;item.away=away;item.tile=self
				_wanted.append(item)
		elif away>need+AHEAD+BEHIND and _drops>0:_drops-=1;_drop(item)

func _drop(item: Dictionary) -> void:
	made-=1;stats.dropped+=1
	var nodes: Array=item.made;item.made=[]
	if _spares>=SPARE:
		for node: Node in nodes:node.queue_free()
		return
	for node: Node in nodes:remove_child(node)
	_keep(item.kind,item.size,nodes)

static func _keep(kind: String,size: int,nodes: Array) -> void:
	if not _spare.has(kind):_spare[kind]={}
	if not _spare[kind].has(size):_spare[kind][size]=[]
	_spare[kind][size].append(nodes);_spares+=1

func _make(item: Dictionary) -> void:
	if _dresser==null:_dresser=load("res://game/trackside_assets.gd") # (that script names this one: no preload both ways)
	made+=1
	var nodes: Array=[];var held: Dictionary=_spare.get(item.kind,{});var size: int=item.size
	for more: int in SIZES: # (one up to twice as large will do)
		if more>=item.size and more<=item.size*2 and not (held.get(more,[]) as Array).is_empty():size=more;nodes=held[more].pop_back();break
	if not nodes.is_empty():
		_spares-=1;stats.reused+=1
		if size!=item.size:item.size=size;item.packed.resize(size*InstanceBuffer.WIDTH)
		for i in nodes.size():
			var mm: MultiMesh=nodes[i].multimesh
			mm.buffer=item.packed;mm.custom_aabb=item.bounds;nodes[i].custom_aabb=item.bounds
			for word in ["graphics_original","shadow_band"]:
				if nodes[i].has_meta(word):nodes[i].remove_meta(word) # (another end)
	else:
		for part: Dictionary in item.parts:nodes.append(Lod.batch(part.mesh,item.packed,item.bounds))
		stats.made+=1
	for i in nodes.size():
		var node: MultiMeshInstance3D=nodes[i]
		node.multimesh.visible_instance_count=item.count
		node.position=item.origin
		_dresser.dress_near(node,item.kind,item.parts[i],item.last)
		if options!=null:options.apply_geometry(node)
		add_child(node)
	item.made=nodes

## The railway is going (geographic_world.gd _shutdown).
static func clear() -> void:
	for sizes: Dictionary in _spare.values():
		for sets: Array in sizes.values():
			for nodes: Array in sets:
				for node: Node in nodes:node.free()
	_spare.clear();_spares=0;_dresser=null;options=null;_eye=Vector3(INF,INF,INF)
	if _radius!=ALL:_radius=ALL;RenderingServer.global_shader_parameter_set("near_trees_radius",ALL)
