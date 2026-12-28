extends Node3D
## Drops falling out of the crowns near the line, while it rains and for some minutes after (docs/trees.md "Under cloud and in the rain").
## The drops are those of the eaves (game/shaders/weather_drip.gdshader: a few lanes along a short line, each letting
## one drop go now and then). Which trees: game/near_trees.gd knows every tree near the camera. The lines are chosen
## again after 8 m, never while the camera runs faster than SLOW: at speed nobody sees a drop.
const Water := preload("res://game/crown_water.gd") # how much water the crowns hold
const WeatherState := preload("res://game/weather_state.gd")
const Near := preload("res://game/near_trees.gd")
const Trees := preload("res://game/tree_models.gd")
const PoolJob := preload("res://game/pool_job.gd")
const InstanceBuffer := preload("res://game/instance_buffer.gd")
const LIST_USEC := 100    # a frame, for listing the trees
const REACH := 32.0        # metres from the camera to a crown's middle
const LINES := 220         # at most
const LANES := 6           # places on a line where drops let go
const SLOW := 12.0         # metres a second
var wv
var material: ShaderMaterial
var lines: MultiMeshInstance3D
var count := 0
var _task := -1
var _job: Job
var _tiles := [] # (still to be listed for this job, and how far the last of them is)
var _plan := 0
var _at := Vector3(INF,0,INF)
var _last := Vector3(INF,0,INF)

static func attach(view,root: Node) -> Node:
	var node: Node3D=load("res://game/crown_drips.gd").new()
	node.wv=view;node.name="CrownDrips";root.add_child(node)
	return node

func _ready() -> void:
	material=ShaderMaterial.new();material.shader=preload("res://game/shaders/weather_drip.gdshader")
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
	mm.mesh=_mesh();mm.instance_count=LINES;mm.visible_instance_count=0
	lines=MultiMeshInstance3D.new();lines.multimesh=mm;lines.material_override=material
	lines.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lines.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	lines.custom_aabb=AABB(Vector3.ONE*-20000.0,Vector3.ONE*40000.0);lines.visible=false
	add_child(lines)

## One drop a lane (the shader's first), none of its streams and splashes: they fall on grass.
static func _mesh() -> ArrayMesh:
	var v:=PackedVector3Array();var uv:=PackedVector2Array();var corner:=PackedVector2Array();var index:=PackedInt32Array()
	for lane in LANES:
		var at:=v.size()
		for c: Vector2 in [Vector2(-1,0),Vector2(1,0),Vector2(1,1),Vector2(-1,1)]:
			v.append(Vector3(lane*.1,c.y,0));uv.append(Vector2(lane,0));corner.append(c)
		index.append_array([at,at+1,at+2,at,at+2,at+3])
	var a:=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_TEX_UV2]=corner;a[Mesh.ARRAY_INDEX]=index
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return mesh

func _process(delta: float) -> void:
	if _task>=0 and PoolJob.is_task_completed(_task):_take()
	var held: float=Water.now.y
	if held<=0.0 and not lines.visible:return
	var camera:=get_viewport().get_camera_3d()
	if held<.03 or camera==null:lines.visible=false;_at=Vector3(INF,0,INF);return
	var eye:=camera.global_position
	var speed: float=eye.distance_to(_last)/maxf(delta,.001) if _last.is_finite() else 0.0
	_last=eye
	if speed>SLOW:lines.visible=false;_at=Vector3(INF,0,INF);return
	if _job!=null and _task<0:
		if _at==_job.eye:_list()
		else:_job=null # (the camera has jumped meanwhile)
	elif _task<0 and eye.distance_to(_at)>8.0:_at=eye;_choose(eye)
	var night:=1.0
	if wv!=null and wv.get("day_night")!=null and wv.day_night.state.has("night"):night=float(wv.day_night.state.night)
	material.set_shader_parameter("sky_glint",Vector3(.30,.32,.35)*(1.0-night)*.5)
	material.set_shader_parameter("brightness",1.0)
	lines.multimesh.visible_instance_count=mini(count,int(ceil(count*held*(.7+.6*WeatherState.gust)))) # (fewer places drip as the crown empties, none more faintly; a gust shakes some loose)
	lines.visible=count>0

## The trees near `eye` are listed over a few frames; their lines are laid out on a worker (3 to 5 ms in a wood).
func _choose(eye: Vector3) -> void:
	_job=Job.new();_job.eye=eye;_tiles=Near._tiles.duplicate();_plan=0

func _list() -> void:
	var began:=Time.get_ticks_usec()
	var eye: Vector3=_job.eye
	while not _tiles.is_empty():
		var tile=_tiles.back()
		if not is_instance_valid(tile) or not tile.is_inside_tree() or tile.made==0:_tiles.pop_back();_plan=0;continue
		var here: Vector3=tile.to_local(eye)
		if here.distance_to(here.clamp(tile._box.position,tile._box.end))>REACH:_tiles.pop_back();_plan=0;continue
		while _plan<tile.plans.size():
			if Time.get_ticks_usec()-began>LIST_USEC:return
			var item: Dictionary=tile.plans[_plan];_plan+=1
			if item.made.is_empty() or here.distance_to(item.centre)-item.reach-20.0>REACH:continue
			var model: Dictionary=Trees.MODELS.get(item.kind,{})
			if model.is_empty() or not (model.look=="palm" or model.look=="broad") or model.get("low",false):continue
			_job.sets.append([tile.to_global(item.origin)-eye,item.packed,item.count,item.origin,model])
		_tiles.pop_back();_plan=0
	_task=PoolJob.add_task(_job.run,false,"crown drips")

func _take() -> void:
	PoolJob.wait_for_task_completion(_task);_task=-1
	if _at==_job.eye:count=_job.count;lines.multimesh.buffer=_job.out;lines.multimesh.visible_instance_count=0
	_job=null

func _exit_tree() -> void:
	if _task>=0:PoolJob.wait_for_task_completion(_task);_task=-1

class Job extends RefCounted:
	var eye: Vector3;var sets := [];var out := PackedFloat32Array();var count := 0
	## The lines, in an order of chance, so that any first part of them is spread out.
	func run() -> void:
		var found:=[]
		for s: Array in sets:_trees(s[0],{packed=s[1],count=s[2],origin=s[3]},s[4],found)
		found.sort_custom(func(a,b):return a[0]<b[0])
		count=mini(found.size(),LINES)
		out.resize(LINES*InstanceBuffer.WIDTH)
		for i in count:
			var from: Vector3=found[i][1]+eye;var along: Vector3=found[i][2];var fall: float=found[i][3];var side:=along.cross(Vector3.UP).normalized()
			var row:=[along.x,0.0,side.x,from.x,along.y,fall,side.y,from.y,along.z,0.0,side.z,from.z,.16+.3*fposmod(found[i][0]*7.0,1.0),0.0,-1.0-found[i][0]*50.0,float(LANES)]
			for k in InstanceBuffer.WIDTH:out[i*InstanceBuffer.WIDTH+k]=row[k]

	static func _trees(offset: Vector3,item: Dictionary,model: Dictionary,found: Array) -> void:
		var p: PackedFloat32Array=item.packed;var palm: bool=model.look=="palm"
		for i in int(item.count):
			var o:=i*InstanceBuffer.WIDTH
			var foot:=offset+Vector3(p[o+3],p[o+7],p[o+11])
			if Vector2(foot.x,foot.z).length()>REACH:continue
			var wide:=Vector3(p[o],p[o+4],p[o+8]).length();var tall:=Vector3(p[o+1],p[o+5],p[o+9]).length()
			var height: float=model.height*tall
			if height<4.0:continue
			var radius: float=(model.reach*.7 if palm else model.width*.42)*wide
			var middle:=foot
			if palm:middle+=Vector3(p[o]*model.crown.x+p[o+2]*model.crown.z,0,p[o+8]*model.crown.x+p[o+10]*model.crown.z)
			var drop: float=(model.crown.y*tall-1.0) if palm else height*.36
			for k in 2 if palm else 5:
				var chance:=fposmod(sin((p[o+3]+item.origin.x)*12.9898+(p[o+11]+item.origin.z)*78.233+k*37.7)*43758.5453,1.0) # (the tree's own)
				var turn:=chance*TAU*5.0;var out:=radius*sqrt(fposmod(chance*17.3,1.0))*.8
				var along:=Vector3(cos(turn*3.0),0,sin(turn*3.0))*clampf(radius*.7,.8,3.0)
				found.append([chance,middle+Vector3(cos(turn),0,sin(turn))*out-along*.5+Vector3.UP*drop,along,maxf(drop,1.0)])
