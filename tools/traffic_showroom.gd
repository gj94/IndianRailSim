extends SceneTree
## The road vehicles (game/road_vehicles.gd) lined up on a plain road in daylight, near
## meshes in front and the far meshes behind, for judging their shapes and liveries
## without loading the map (a few seconds, windowed):
##   <godot> --path . --resolution 1600x900 --script res://tools/traffic_showroom.gd -- [--out=res://.local/showroom] [--night]
const Vehicles := preload("res://game/road_vehicles.gd")

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var args:={}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	var out: String=str(args.get("out","res://.local/showroom"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var night: bool=args.has("night")
	var stage:=Node3D.new();root.add_child(stage)
	var env:=WorldEnvironment.new();env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_SKY
	env.environment.sky=Sky.new();env.environment.sky.sky_material=ProceduralSkyMaterial.new()
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled=true
	if night:env.environment.background_energy_multiplier=.02;env.environment.ambient_light_energy=.05
	stage.add_child(env)
	var sun:=DirectionalLight3D.new();sun.rotation=Vector3(-.9,.7,0);sun.shadow_enabled=true
	sun.light_energy=.03 if night else 1.0
	stage.add_child(sun)
	var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(200,200);ground.mesh=plane
	var asphalt:=StandardMaterial3D.new();asphalt.albedo_color=Color(.16,.16,.17);asphalt.roughness=.9
	ground.material_override=asphalt;stage.add_child(ground)
	var body:=ShaderMaterial.new();body.shader=load("res://game/shaders/road_vehicle.gdshader")
	body.set_shader_parameter("night",1.0 if night else 0.0);body.set_shader_parameter("dark",1.0 if night else 0.0)
	var paints:=[Color(.86,.86,.84),Color(.55,.06,.05),Color(.08,.18,.42),Color(.93,.72,.07),Color(.04,.04,.045),Color(.86,.86,.84),Color(.72,.08,.05),Color(.08,.25,.66),Color(.92,.45,.06),Color(.88,.88,.86),Color(.10,.30,.14),Color(.55,.06,.05)]   # (the last two: the bicycle, the parked motorcycle, docs/road-life.md)
	var accents:=[0,0,0,0,5,13,0,3,1,0,7,0]
	for row in 2:
		var x:=-27.0
		for k in Vehicles.ORDER.size():
			var kind: String=Vehicles.ORDER[k]
			var meshes: Dictionary=Vehicles.meshes(kind)
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
			mm.mesh=meshes.near if row==0 else meshes.far
			mm.instance_count=1
			mm.set_instance_transform(0,Transform3D(Basis(Vector3.UP,-.6),Vector3(x,0,-row*14.0)))
			mm.set_instance_custom_data(0,Color(paints[k].r,paints[k].g,paints[k].b,float(accents[k])+(16.0 if night else 0.0)))
			var node:=MultiMeshInstance3D.new();node.multimesh=mm;node.material_override=body
			stage.add_child(node)
			x+=6.0 if Vehicles.KINDS[kind].length<6.0 else 9.0
			print("SHOWROOM %s near %d far %d triangles" % [kind,meshes.near_triangles,meshes.far_triangles])
	var cam:=Camera3D.new();stage.add_child(cam)
	var views:={front=[Vector3(4,5,22),Vector3(4,1,-4)],side=[Vector3(-30,3,8),Vector3(0,1,-2)],close=[Vector3(-18,2.2,7),Vector3(-16,1,0)],buses=[Vector3(18,3,9),Vector3(22,1.4,-2)]}
	for view: String in views:
		cam.look_at_from_position(views[view][0],views[view][1])
		cam.make_current()
		for i in 8:await process_frame
		await RenderingServer.frame_post_draw
		var file:="%s/showroom-%s%s.png" % [out,view,"-night" if night else ""]
		root.get_texture().get_image().save_png(file)
		print("SHOWROOM ",ProjectSettings.globalize_path(file))
	quit()
