extends Node3D
## The lamps of trains too far away to be drawn: an oncoming headlight seen as a
## bright point from kilometres down straight track, a red tail lamp ahead.
## Presentation only. One MultiMesh of glare sprites (game/shaders/
## train_lamp_glare.gdshader, the shader of a drawn train's own lamps), depth
## tested so terrain, curves and trees hide them; no light source, no shadow.
## A train whose model is drawn (it has a view) shows its own lamps instead, with
## the same sprite, so nothing jumps when its model comes into range.
##
## Work on the main thread: every half second one position per active train to
## pick the ones in range; ten times a second the head and tail of those (at
## most MAX_TRAINS). Nothing per node, no nodes made or freed in play.
## It binds itself to the running game (the current scene's world, train_views
## and wv), or to whatever `source` is given (tools).
const RANGE := 9000.0
const MAX_TRAINS := 32
const SCAN_EVERY := .5
const MOVE_EVERY := .1
## The rail top lies this far over the track's own line (ported_train_view.gd). A headlight's height
## over it is its vehicle's (headlamp_places.gd); a tail lamp stands 1.25 m over it.
const RAIL_TOP := .5
const TAIL_HEIGHT := RAIL_TOP+1.25
const Places := preload("res://game/headlamp_places.gd")
const NightLights := preload("res://game/train_night_lights.gd")
var source: Object
var multimesh: MultiMesh
var shown := 0
var _ids: Array[String] = []
var _scan := 0.0
var _move := 0.0
var _far_plane := -1.0

func _ready() -> void:
	name="FarTrainLights"
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_colors=true
	var quad:=QuadMesh.new();quad.size=Vector2(1,1)
	multimesh.mesh=quad
	multimesh.instance_count=MAX_TRAINS*2
	multimesh.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.name="FarLamps"
	node.multimesh=multimesh
	node.material_override=NightLights._lens()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=AABB(Vector3(-1e5,-1e4,-1e5),Vector3(2e5,2e4,2e5))
	add_child(node)

func _game() -> Object:
	if source!=null:return source
	var scene:=get_tree().current_scene if is_inside_tree() else null
	if scene!=null and "train_views" in scene and "world" in scene and "wv" in scene:return scene
	return null

func _process(delta: float) -> void:
	var game:=_game()
	var world: RailWorld=game.get("world") if game!=null else null
	var camera:=get_viewport().get_camera_3d() if is_inside_tree() else null
	if world==null or camera==null or game.get("wv")==null:
		if shown>0:shown=0;multimesh.visible_instance_count=0
		return
	var origin: Vector3=game.wv.coordinate_origin
	var views: Dictionary=game.train_views
	var eye: Vector3=camera.global_position+origin
	var reach:=RANGE
	if camera.far!=_far_plane:
		_far_plane=camera.far
		NightLights._lens().set_shader_parameter("depth_limit",camera.far*.97)
		NightLights._tail().set_shader_parameter("depth_limit",camera.far*.97)
	_scan-=delta;_move-=delta
	if _scan<=0.0:
		_scan=SCAN_EVERY;_move=0.0
		_ids=pick(world,views,eye,reach)
	if _move>0.0:return
	_move=MOVE_EVERY
	shown=0
	for id in _ids:
		if not world.trains.has(id) or views.has(id):continue
		var t: Train=world.trains[id]
		if t.lifecycle!="active" or t.path.is_empty():continue
		_lamp(world.graph,t,0.0,origin,Color(1,1,1,1))
		_lamp(world.graph,t,t.length,origin,Color(NightLights.TAIL_TINT.r,NightLights.TAIL_TINT.g,NightLights.TAIL_TINT.b,0.0))
	multimesh.visible_instance_count=shown

## The active trains without a drawn model within `reach` of `eye` (absolute),
## nearest first, at most MAX_TRAINS.
static func pick(world: RailWorld,views: Dictionary,eye: Vector3,reach: float) -> Array[String]:
	var found:=[]
	for id: String in world.trains:
		if views.has(id):continue
		var t: Train=world.trains[id]
		if t.lifecycle!="active" or t.path.is_empty():continue
		var head: Vector3=world.graph.position(t.path[0].edge,t.head_s)
		var d:=head.distance_squared_to(eye)
		if d<reach*reach:found.append([d,id])
	found.sort_custom(func(a,b):return a[0]<b[0])
	var ids: Array[String]=[]
	for i in mini(found.size(),MAX_TRAINS):ids.append(found[i][1])
	return ids

## One lamp `back` metres behind the head: the headlight at the head points
## along the way the train faces, the tail lamp at the tail points back.
func _lamp(g: TrackGraph,t: Train,back: float,origin: Vector3,colour: Color) -> void:
	var pose:=lamp_pose(g,t,back,origin)
	if pose==Transform3D():return
	multimesh.set_instance_transform(shown,pose)
	multimesh.set_instance_color(shown,colour)
	shown+=1

## Where a lamp stands and the way it points (-Z); identity when it cannot be placed.
static func lamp_pose(g: TrackGraph,t: Train,back: float,origin: Vector3) -> Transform3D:
	var at: Dictionary=t.locate_behind(g,back)
	if at.is_empty():return Transform3D()
	var ahead: Vector3=g.tangent(at.edge,at.s,at.dir)
	var head:=back<=0.0
	var point: Vector3=g.position_relative(at.edge,at.s,origin)+Vector3.UP*(RAIL_TOP+Places.height_of(t) if head else TAIL_HEIGHT)
	var beam:=ahead if head else -ahead
	beam.y=0.0
	if beam.length_squared()<1e-6:return Transform3D()
	var basis:=Basis.looking_at(beam.normalized(),Vector3.UP)
	if not head:basis=basis.scaled(Vector3.ONE*NightLights.TAIL_SCALE)
	return Transform3D(basis,point)
