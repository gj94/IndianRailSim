extends SceneTree
## The sky alone over a plain, for work on the clouds (docs/day-night.md "Clouds with bodies"): starts in
## seconds. Windowed. Options: --times=, --weathers= (fixed levels), --views=az:up[:fov],... (degrees; the
## way round the horizon from north by east, and up), --eye=<m>, --out=, --tag=, --gpu, --shots=<n> with --step=<s>,
## --old=<res path> another sky shader.
const Weather := preload("res://game/weather.gd")
var args := {}
func _initialize() -> void:call_deferred("run")
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		else:args[a.trim_prefix("--")]=true
	var out: String=str(args.get("out","res://.local/sky/lab"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var stage:=Node3D.new();root.add_child(stage)
	var wv=preload("res://game/world_view.gd").new();wv.root=stage;wv._build_environment()
	var dn=wv.day_night
	if args.has("old"):dn.sky_material.shader=_shader(str(args.old))
	var hz: Dictionary=preload("res://game/railway_render_budget.gd").haze(2200.0,true)
	dn.environment.fog_depth_begin=hz.begin;dn.environment.fog_depth_end=hz.end;dn.environment.fog_depth_curve=hz.curve;dn.environment.fog_density=hz.density
	var gm:=StandardMaterial3D.new();gm.albedo_color=Color(.10,.17,.06);gm.roughness=.9
	var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(60000,60000);ground.mesh=plane;ground.material_override=gm;stage.add_child(ground)
	for i in 400:
		var box:=MeshInstance3D.new();var b:=BoxMesh.new();b.size=Vector3(8,6+fposmod(i*3.7,9.0),8);box.mesh=b
		var m:=StandardMaterial3D.new();m.albedo_color=[Color(.6,.6,.57),Color(.12,.2,.08),Color(.5,.22,.14)][i%3];box.material_override=m
		var r:=140.0+pow(i/400.0,2.0)*4000.0;box.position=Vector3(cos(i*2.399)*r,b.size.y*.5,sin(i*2.399)*r);stage.add_child(box)
	var cam:=Camera3D.new();cam.far=45000.0;cam.near=.1;stage.add_child(cam);cam.make_current();cam.position.y=float(args.get("eye","5"))
	dn.eye=cam.position
	if args.has("gpu"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for level in str(args.get("weathers","clear,hazy,overcast,stormy")).split(","):
		for time in str(args.get("times","09:00,12:30,17:45")).split(","):
			var clock:=time.get_slice(":",0).to_float()*3600.0+time.get_slice(":",1).to_float()*60.0
			dn.weather=Weather.PRESETS[level].duplicate()
			if args.has("cover"):dn.weather.cover=float(args.cover)
			dn.update(clock,true)
			for i in 24:clock+=1.0/60.0;dn.update(clock);await process_frame
			dn.update(clock+.001,true)
			for i in 16:clock+=1.0/60.0;dn.update(clock);await process_frame
			for view in str(args.get("views","90:12:75,270:12:75,0:35:75")).split(","):
				var az:=deg_to_rad(view.get_slice(":",0).to_float());var up:=deg_to_rad(view.get_slice(":",1).to_float())
				cam.fov=view.get_slice(":",2).to_float() if view.get_slice_count(":")>2 else 65.0
				cam.look_at(cam.position+Vector3(sin(az)*cos(up),sin(up),-cos(az)*cos(up)))
				for k in int(args.get("shots","1")):
					for i in 5:await process_frame
					await RenderingServer.frame_post_draw
					var f:="%s/%s%s-%s-%s%s.png" % [out,str(args.get("tag","")),level,time.replace(":",""),view.get_slice(":",0)+"_"+view.get_slice(":",1),"-%02d" % k if args.has("shots") else ""]
					root.get_texture().get_image().save_png(f)
					print("LAB %s sunlit %.2f shown %.2f cover %.2f cost %d us" % [f,dn.clouds.sunlit,dn.clouds.shown,dn.clouds.cover,dn.clouds.cost_us])
					var left:=float(args.get("step","10"))
					if args.has("shots"):
						while left>0.0:clock+=1.0/6.0;left-=1.0/6.0;dn.update(clock);await process_frame
				if args.has("gpu"):
					var rid:=root.get_viewport_rid();var s:=[];var b:=[]
					for v in dn.clouds._views:RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
					for i in 400:
						clock+=1.0/60.0;dn.update(clock);await RenderingServer.frame_post_draw
						if i>30:
							s.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
							if dn.clouds._making>=0:b.append(RenderingServer.viewport_get_measured_render_time_gpu(dn.clouds._views[dn.clouds._making].get_viewport_rid()))
					s.sort();b.sort()
					print("LABGPU %s %s %s: view %.3f ms, a strip %.3f / most %.3f ms" % [level,time,view,s[s.size()/2],b[b.size()/2] if not b.is_empty() else 0.0,b[-1] if not b.is_empty() else 0.0])
	quit()

func _shader(path: String) -> Shader:
	var sh:=Shader.new();sh.code=FileAccess.get_file_as_string(path);return sh
