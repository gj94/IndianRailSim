extends SceneTree
## Trees by themselves in the game's own light, without the railway: starts in some seconds. Windowed.
##   <godot> --path . --resolution 1920x1080 --script res://tools/tree_stand.gd -- --kinds=<kind>[@level][:height],... [options]
##   A time may carry the way looked at, degrees left of north: --time=07:06@-90 looks east, into the sun.
##   With --measure a card: after its model stands in the same place, and each is measured without the other.
##   --measure (brightness of each tree at each of --time=a,b,c: mean, how even, lower half against upper; linear)
## Kinds: those of game/tree_models.gd, or `old:<kind>` for a model of the library as it was; `card:<kind>` its billboard.
##   A wild plant's dress (weeds.json) after a #: tree_Weed_Heap#3.
##   --time=HH:MM  --gap=<m> between trees (14)  --from=<m> away (24)  --eye=<m> height (4.4)  --look=<m> height looked at (8)
##   --crown=<leaves>,<water>,<trunk>  0..1 each, what a rain has left in the crowns (game/crown_water.gd); with --rain
##   --weather=<level> the sky and light of a weather (game/weather.gd), as overcast
##   --fov=<deg>  --turn=<deg> turns every tree  --wind=<m/s>  --rain  --out=<png>  --gpu (time)  --copies=<n> rows behind
const Models := preload("res://game/tree_models.gd")
var args := {}
var stage: Node3D
var cam: Camera3D
var _trees := []
var _way := Basis.IDENTITY

## Everything turned about the middle: the row of trees and the camera, not the sun.
func _look_way(degrees: float) -> void:
	_way=Basis(Vector3.UP,deg_to_rad(degrees))
	for node in _trees:node.position=_way*node.get_meta("place")
	var side:=float(args.get("side","0"))
	cam.look_at_from_position(_way*Vector3(side,float(args.get("eye","4.4")),float(args.get("from","24"))),_way*Vector3(side,float(args.get("look","8")),0))

## What game/crown_water.gd tells the shaders in the game.
func _tell_sun(dn) -> void:
	var at: Vector3=dn.state.get("sun",Vector3.UP)
	var strength: float=clampf(dn.sun.light_energy/dn.SUN_PEAK,0.0,1.0) if dn.sun.visible else 0.0
	RenderingServer.global_shader_parameter_set("weather_sun",Vector4(at.x,at.y,at.z,strength))
	var water:=str(args.get("crown","0,0,0")).split_floats(",")
	RenderingServer.global_shader_parameter_set("crown_weather",Vector4(preload("res://game/crown_water.gd").clouded(strength,at.normalized().y),water[0],water[1],water[2]))

func _initialize() -> void:call_deferred("run")

## The pixels a tree covers in the upper three quarters of its height, found by the picture without it.
func _brightness(a: Image,b: Image,node: Node3D) -> String:
	var tall: float=node.get_meta("tall")*node.scale.y;var half:=float(args.get("gap","14"))*.5
	var grow:=Vector2(a.get_size())/root.get_visible_rect().size # (the window may be stretched)
	var top:=grow*cam.unproject_position(node.position+Vector3(0,tall*1.05,0));var foot:=grow*cam.unproject_position(node.position+Vector3(0,tall*.25,0))
	var left:=grow.x*cam.unproject_position(node.position-_way*Vector3(half,0,0)).x;var right:=grow.x*cam.unproject_position(node.position+_way*Vector3(half,0,0)).x
	var found:=[];var sum:=Vector3.ZERO;var halves:=[0.0,0,0.0,0]
	for y in range(maxi(int(top.y),0),mini(int(foot.y),a.get_height()),2):
		for x in range(maxi(int(left),0),mini(int(right),a.get_width()),2):
			var p:=a.get_pixel(x,y);var q:=b.get_pixel(x,y)
			if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)<.12:continue
			var c:=p.srgb_to_linear();found.append(c.r*.2126+c.g*.7152+c.b*.0722);sum+=Vector3(c.r,c.g,c.b)
			var h:=0 if y<(top.y+foot.y)*.5 else 2;halves[h]+=found[-1];halves[h+1]+=1
	if found.is_empty():return "nothing"
	found.sort();var n:=found.size();var low:=0.0;var high:=0.0;var k:=maxi(n/20,1)
	for i in k:low+=found[i];high+=found[n-1-i]
	var mean:=(sum.x*.2126+sum.y*.7152+sum.z*.0722)/n;sum/=n
	return "mean %.4f q10/q90 %.2f q25/q75 %.2f lower/upper half %.2f darkest %.4f lightest %.4f rgb %.3f %.3f %.3f px %d" % [mean,
		found[n/10]/found[n*9/10],found[n/4]/found[n*3/4],(halves[2]/maxi(halves[3],1))/maxf(halves[0]/maxi(halves[1],1),.0001),low/k,high/k,sum.x,sum.y,sum.z,n]

func run() -> void:
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1) if "=" in a else "1"
	if args.has("wind"):OS.set_environment("TRAIN_GAME_WORLD_MOTION_TEST","wind=%s" % args.wind)
	stage=Node3D.new();root.add_child(stage)
	preload("res://game/gi_participation.gd").install(self)
	var wv=preload("res://game/world_view.gd").new();wv.root=stage
	wv._build_environment()
	if args.has("weather"):wv.day_night.weather=preload("res://game/weather.gd").preset(str(args.weather))
	var clock: PackedStringArray=str(args.get("time","12:00")).get_slice(",",0).get_slice("@",0).split(":")
	wv.day_night.update(float(clock[0])*3600+float(clock[1])*60,true);_tell_sun(wv.day_night)
	var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(4000,4000)
	var gm:=StandardMaterial3D.new();gm.albedo_color=Color(.13,.19,.07);gm.roughness=1.0
	plane.material=gm;ground.mesh=plane;stage.add_child(ground)
	var library=preload("res://game/scenery_library.gd").new(wv)
	var kinds: PackedStringArray=str(args.get("kinds","tf3_KL_LS_Coconut_Tall_A")).split(",",false)
	var gap:=float(args.get("gap","14"));var places:=0
	for text in kinds:places+=0 if args.has("measure") and text.begins_with("card:") else 1
	var x:=-(places-1)*gap*.5
	var turn:=deg_to_rad(float(args.get("turn","0")))
	for text in kinds:
		if args.has("measure") and text.begins_with("card:"):x-=gap
		for row in int(args.get("copies","1")):
			var spec:=text;var scale:=1.0
			if spec.contains("*"):scale=float(spec.get_slice("*",1));spec=spec.get_slice("*",0)
			var dress:=-1
			if spec.contains("#"):dress=int(spec.get_slice("#",1));spec=spec.get_slice("#",0)
			var node:=Node3D.new();stage.add_child(node)
			node.position=Vector3(x+(gap*.5 if row%2 else 0.0),0,-row*gap);node.set_meta("place",node.position);node.rotation.y=turn+row*1.7;node.scale=Vector3.ONE*scale
			node.name=("" if dress<0 else "d%d_" % dress if not spec.begins_with("card") else "card_d%d_" % dress)+spec.replace(":","_").replace("@","_");node.set_meta("tall",Models.MODELS[spec.get_slice(":",1) if ":" in spec else spec.get_slice("@",0)].height if Models.MODELS.has(spec.get_slice(":",1) if ":" in spec else spec.get_slice("@",0)) else 8.0)
			_trees.append(node)
			for part in _parts(library,spec):
				var m: GeometryInstance3D
				if dress<0:m=MeshInstance3D.new();m.mesh=part.mesh
				else: # (what rides with an instance needs a batch)
					m=MultiMeshInstance3D.new();m.multimesh=MultiMesh.new();m.multimesh.transform_format=MultiMesh.TRANSFORM_3D;m.multimesh.use_custom_data=true
					m.multimesh.mesh=part.mesh;m.multimesh.instance_count=1
					m.multimesh.set_instance_transform(0,Transform3D.IDENTITY.scaled(Vector3(1,1,Models.DRESS+Models.DRESS_STEP*dress)));m.multimesh.set_instance_custom_data(0,Color(fposmod(dress*.37+row*.23+.1,1.0),0,0,0))
				m.transform=part.transform;node.add_child(m)
				if part.has("shadow"):m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if part.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.set_meta("scenery_kind","tree")
		x+=gap
	cam=Camera3D.new();cam.fov=float(args.get("fov","50"));cam.far=3000;stage.add_child(cam);cam.make_current()
	_look_way(str(args.get("time","")).get_slice(",",0).get_slice("@",1).to_float() if "@" in str(args.get("time","")).get_slice(",",0) else 0.0)
	root.use_taa=true;root.msaa_3d=Viewport.MSAA_2X;root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid:=root.get_viewport_rid();RenderingServer.viewport_set_measure_render_time(rid,true)
	for i in 90:await process_frame
	if args.has("measure"):
		for clock_text in str(args.get("time","12:00")).split(","):
			_look_way(clock_text.get_slice("@",1).to_float() if "@" in clock_text else 0.0)
			var hm:=clock_text.get_slice("@",0).split(":");wv.day_night.update(float(hm[0])*3600+float(hm[1])*60,true);_tell_sun(wv.day_night)
			for i in 60:await process_frame
			await RenderingServer.frame_post_draw
			var with_trees:=root.get_texture().get_image()
			var cards: Image=null
			if "card:" in str(args.kinds):
				_only(false)
				for i in 30:await process_frame
				await RenderingServer.frame_post_draw
				with_trees=root.get_texture().get_image()
				_only(true)
				for i in 30:await process_frame
				await RenderingServer.frame_post_draw
				cards=root.get_texture().get_image();cards.save_png(str(args.get("out","res://.local/look/stand.png")).replace(".png","-%s-cards.png" % clock_text.replace(":","").replace("@","_")))
			with_trees.save_png(str(args.get("out","res://.local/look/stand.png")).replace(".png","-%s.png" % clock_text.replace(":","").replace("@","_")))
			for node in _trees:node.hide()
			for i in 30:await process_frame
			await RenderingServer.frame_post_draw
			var without:=root.get_texture().get_image()
			for node in _trees:node.show()
			for node in _trees:print("STANDLIGHT %s %s %s" % [clock_text,node.name,_brightness(cards if cards!=null and str(node.name).begins_with("card") else with_trees,without,node)])
			if cards!=null:_only(true)
			# --try=<leaf_through>/<own_shadow>/<skyward>,...: the billboards again with other settings, against their models.
			var before:={}
			for kind: String in Models.MODELS:
				for name in ["leaf_through","own_shadow","skyward"]:before[kind+name]=Models.card(kind).material.get_shader_parameter(name)
			for pair in str(args.get("try","")).split(",",false):
				for kind: String in Models.MODELS:
					var mat: ShaderMaterial=Models.card(kind).material
					mat.set_shader_parameter("leaf_through",float(pair.get_slice("/",0)));mat.set_shader_parameter("own_shadow",float(pair.get_slice("/",1)));mat.set_shader_parameter("skyward",float(pair.get_slice("/",2)))
				for i in 24:await process_frame
				await RenderingServer.frame_post_draw
				var again:=root.get_texture().get_image()
				for node in _trees:
					if str(node.name).begins_with("card"):print("STANDTRY %s %s %s %s" % [clock_text,pair,node.name,_brightness(again,without,node)])
			for kind: String in Models.MODELS:
				for name in ["leaf_through","own_shadow","skyward"]:Models.card(kind).material.set_shader_parameter(name,before[kind+name])
	if args.has("gpu"):
		var ms:=[]
		for i in 200:
			await process_frame
			ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		ms.sort()
		print("STANDGPU %s: %.3f ms, %d primitives, %d draws" % [args.kinds,ms[ms.size()/2],RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	await RenderingServer.frame_post_draw
	var file: String=str(args.get("out","res://.local/look/stand.png"))
	root.get_texture().get_image().save_png(file)
	print("STAND -> ",ProjectSettings.globalize_path(file))
	quit()

## The cards without the models (their shadows stay on the ground), or the other way round.
func _only(cards: bool) -> void:
	for node: Node3D in _trees:
		var card:=str(node.name).begins_with("card")
		for m: GeometryInstance3D in node.get_children():
			if m.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:m.visible=card==cards

func _parts(library,spec: String) -> Array:
	if spec.begins_with("old:"):
		var kind:=spec.trim_prefix("old:");var out:=[]
		for part in library.asset(kind):out.append({mesh=part.mesh,transform=part.transform})
		return out
	if spec.begins_with("card:"):
		return [{mesh=Models.card(spec.trim_prefix("card:")),transform=Models.card_pose(spec.trim_prefix("card:")),shadow=false}]
	var kind:=spec.get_slice("@",0);var level:=spec.get_slice("@",1) if "@" in spec else "0"
	return [{mesh=Models.mesh(kind,level),transform=Transform3D.IDENTITY,shadow=false},{mesh=Models.mesh(kind,Models.SHADOWS[0]),transform=Transform3D.IDENTITY,shadow=true}]
