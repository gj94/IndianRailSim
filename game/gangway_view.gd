extends RefCounted
## Flexible visible floor and bellows connect the actual moving coach ends.
const Connection:=preload("res://game/gangway_connection.gd")
var owner: WeakRef
var bridges:=[]
static var steel: StandardMaterial3D
static var rubber: StandardMaterial3D
static var gate: StandardMaterial3D
static var cube: BoxMesh

func _init(train_view, parent: Node3D) -> void:
	owner=weakref(train_view)
	var view=train_view
	if cube==null:
		cube=BoxMesh.new();cube.size=Vector3.ONE
		steel=StandardMaterial3D.new();steel.albedo_color=Color("555c61");steel.metallic=.7;steel.roughness=.6
		rubber=StandardMaterial3D.new();rubber.albedo_color=Color("202225");rubber.roughness=.94
		gate=StandardMaterial3D.new();gate.albedo_color=Color("cdb45e");gate.metallic=.4;gate.roughness=.65
	for i in view.formation.size():
		for end in Connection.load_profiles()[view.formation[i].model].gangway_ends:
			var other:=Connection.neighbour(view.formation,i,end)
			if other<0:
				# A visible end barrier accompanies the closed navigation boundary.
				var bar:=box(view.cars[i],gate)
				bar.position=Connection.local_end(view.formation[i].model,end)+Vector3(0,.85,-end*.1)
				bar.scale=Vector3(.9,.12,.05)
			elif other>i:
				var body:=Node3D.new();parent.add_child(body)
				var floor:=box(body,steel);var left:=box(body,rubber);var right:=box(body,rubber);var roof:=box(body,rubber)
				floor.position.y=-.0175;left.position=Vector3(-.51,.99,0);right.position=Vector3(.51,.99,0);roof.position.y=2.0
				bridges.append({a=i,b=other,from=Connection.local_end(view.formation[i].model,end),to=Connection.local_end(view.formation[other].model,Connection.end_for(view.formation,other,i)),node=body,floor=floor,left=left,right=right,roof=roof,length=-1.0})
	update()

func box(parent: Node3D, material: Material) -> MeshInstance3D:
	var mesh:=MeshInstance3D.new();mesh.mesh=cube;mesh.material_override=material
	mesh.visibility_range_end=150;mesh.visibility_range_end_margin=20;mesh.layers|=2
	parent.add_child(mesh)
	return mesh

## Bridges are drawn only within 150 m (visibility range, 20 m margin): beyond FAR of the
## camera one is hidden and not posed, and it is posed again as it comes nearer.
const FAR:=250.0

func update() -> void:
	var view=owner.get_ref()
	if view==null or bridges.is_empty():return
	var node: Node3D=bridges[0].node
	var camera: Camera3D=node.get_viewport().get_camera_3d() if node.is_inside_tree() else null
	for bridge in bridges:
		var from: Transform3D=view.cars[bridge.a].global_transform
		var to: Transform3D=view.cars[bridge.b].global_transform
		if camera!=null and from.origin.distance_squared_to(camera.global_position)>(FAR+30.0)*(FAR+30.0):
			# (A car's centre is within 13 m of its end: 30 m covers the bridge.)
			if bridge.node.visible:bridge.node.visible=false
			continue
		var a: Vector3=from*bridge.from
		var b: Vector3=to*bridge.to
		var length:=a.distance_to(b)
		var shown:=length>.02 and length<3.0
		if bridge.node.visible!=shown:bridge.node.visible=shown
		if not shown:continue
		var up: Vector3=(from.basis.y+to.basis.y).normalized()
		var pose:=Transform3D(Basis.looking_at(a-b,up),(a+b)*.5)
		if bridge.node.global_transform!=pose:bridge.node.global_transform=pose
		if length!=bridge.length:
			bridge.length=length
			bridge.floor.scale=Vector3(.96,.035,length+.04)
			bridge.left.scale=Vector3(.045,1.98,length+.04)
			bridge.right.scale=Vector3(.045,1.98,length+.04)
			bridge.roof.scale=Vector3(1.065,.04,length+.04)
