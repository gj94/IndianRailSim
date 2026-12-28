extends Node
## Where crowns stand over the ground near the camera, for the ground's shaders (game/shaders/crown_shelter.gdshaderinc,
## docs/trees.md "The earth under a crown"): one byte a square metre, drawn on a worker from the trees that
## game/near_trees.gd knows. How much a crown keeps off just now is one number for all of them (game/crown_water.gd).
## Nothing is drawn, and no shader reads the map, while everything is dry.
const Water := preload("res://game/crown_water.gd")
const Near := preload("res://game/near_trees.gd")
const Trees := preload("res://game/tree_models.gd")
const PoolJob := preload("res://game/pool_job.gd")
const WIDTH := preload("res://game/instance_buffer.gd").WIDTH
const SIZE := 128          # texels and metres
const MOVE := 20.0         # the map is drawn again when the camera has gone so far from its middle
static var stats := {main_usec=0,worker_usec=0,trees=0,drawn=0}
var _texture: ImageTexture
var _middle := Vector2(INF,INF)   # world metres
var _task := -1
var _job: Job
var _told := Vector4.ZERO
var _origin := Vector2.ZERO
var _again := 0.0

class Job extends RefCounted:
	var corner: Vector2;var groups := [];var bytes := PackedByteArray();var usec := 0;var trees := 0
	## groups: [offset of the places from the map's corner, packed places, their number, radius, share kept off, crown's middle]
	func run() -> void:
		var began:=Time.get_ticks_usec()
		bytes.resize(SIZE*SIZE)
		for g: Array in groups:
			var p: PackedFloat32Array=g[1]
			for i in int(g[2]):
				var o:=i*WIDTH
				var wide:=Vector3(p[o],p[o+4],p[o+8]).length()
				var r: float=g[3]*wide
				var x: float=g[0].x+p[o+3]+p[o]*g[5].x+p[o+2]*g[5].z;var y: float=g[0].y+p[o+11]+p[o+8]*g[5].x+p[o+10]*g[5].z
				if x<-r or y<-r or x>SIZE+r or y>SIZE+r:continue
				trees+=1
				_crown(x,y,r,g[4])
		usec=Time.get_ticks_usec()-began
	func _crown(x: float,y: float,r: float,share: float) -> void:
		for iy in range(maxi(int(y-r),0),mini(int(y+r)+1,SIZE)):
			var dy:=(iy+.5-y)/r
			for ix in range(maxi(int(x-r),0),mini(int(x+r)+1,SIZE)):
				var dx:=(ix+.5-x)/r;var away:=dx*dx+dy*dy
				if away>=1.0:continue
				var k:=iy*SIZE+ix
				var kept:=share*minf((1.0-away)*2.2,1.0)
				bytes[k]=int(255.0-(255.0-bytes[k])*(1.0-kept))

func _exit_tree() -> void:
	if _task>=0:PoolJob.wait_for_task_completion(_task);_task=-1
	RenderingServer.global_shader_parameter_set("crown_shelter_frame",Vector4.ZERO)

func _process(delta: float) -> void:
	if _task>=0 and PoolJob.is_task_completed(_task):PoolJob.wait_for_task_completion(_task);_task=-1;_take()
	if absf(Water.shelter)<.01 and _told==Vector4.ZERO:return
	if absf(Water.shelter)<.01:_tell(Vector4.ZERO);_middle=Vector2(INF,INF);return
	var camera:=get_viewport().get_camera_3d()
	if camera==null:return
	var wv=get_parent().wv
	var origin: Vector3=wv.coordinate_origin if wv!=null and wv.get(&"coordinate_origin")!=null else Vector3.ZERO
	_origin=Vector2(origin.x,origin.z)
	var eye:=Vector2(camera.global_position.x,camera.global_position.z)+_origin
	_again-=delta
	if _task<0 and (not _middle.is_finite() or eye.distance_to(_middle)>MOVE or _again<0.0):_draw(eye,camera.global_position)
	if _texture!=null and _middle.is_finite():_tell(Vector4(_middle.x-SIZE*.5-_origin.x,_middle.y-SIZE*.5-_origin.y,1.0/SIZE,Water.shelter))

func _draw(eye: Vector2,at: Vector3) -> void:
	var began:=Time.get_ticks_usec()
	_again=4.0 # (trees of a tile just built)
	_job=Job.new();_job.corner=(eye-Vector2.ONE*SIZE*.5).floor()
	var corner:=_job.corner-_origin
	for tile in Near._tiles:
		var here: Vector3=tile.to_local(at)
		if here.distance_to(here.clamp(tile._box.position,tile._box.end))>SIZE*.75+30.0:continue
		for item: Dictionary in tile.plans:
			if absf(here.x-item.centre.x)-item.reach>SIZE*.5 or absf(here.z-item.centre.z)-item.reach>SIZE*.5:continue
			var model: Dictionary=Trees.MODELS.get(item.kind,{})
			if model.is_empty() or not (model.look=="palm" or model.look=="broad"):continue
			var palm: bool=model.look=="palm";var from: Vector3=tile.to_global(item.origin)
			_job.groups.append([Vector2(from.x,from.z)-corner,item.packed,item.count,model.reach*.75 if palm else model.width*.5,.55 if palm else .95,model.crown if palm else Vector3.ZERO])
	_task=PoolJob.add_task(_job.run,false,"crown shelter")
	stats.main_usec=maxi(stats.main_usec,Time.get_ticks_usec()-began)

func _take() -> void:
	var image:=Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_R8,_job.bytes)
	if _texture==null:
		_texture=ImageTexture.create_from_image(image)
		RenderingServer.global_shader_parameter_set("crown_shelter_map",_texture)
	else:_texture.update(image)
	_middle=_job.corner+Vector2.ONE*SIZE*.5
	stats.worker_usec=maxi(stats.worker_usec,_job.usec);stats.trees=_job.trees;stats.drawn+=1
	_job=null

func _tell(value: Vector4) -> void:
	if value==_told:return
	_told=value;RenderingServer.global_shader_parameter_set("crown_shelter_frame",value)
