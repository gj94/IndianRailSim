extends SceneTree
## Takes the pictures for the trees' billboards: 64 views round each near model of game/tree_models.gd, colour, cover
## and normal, through the same edge test as the model's own shader. Windowed (it draws), about 10 s a tree:
##   <godot> --path . --resolution 640x360 --script res://tools/bake_tree_cards.gd [-- --only=<file name start>]
## Writes raw passes to .local/trees/cards; then tools/blender/trees/cards.py makes the maps and cards.json of them.
const Models := preload("res://game/tree_models.gd")
const OUT := "res://.local/trees/cards/"
const OVER := 4
# (The last factor of a broad crown's colour is the shadow its masses throw on one another. The model has it from the
# shadow map, a card takes none: without it the seams were half as dark as the model's at noon.)
const CODE := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D leaf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform bool cut = true;
uniform int what = 0;
uniform bool outward = false;
uniform vec3 crown = vec3(0.0);
uniform float crown_share = 0.0;
varying vec3 crown_normal;
vec3 straight(vec3 c){return mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c));}
void vertex(){crown_normal=normalize(VERTEX-crown);}
void fragment(){
 vec4 t=texture(leaf,UV);
 if(cut && t.a<.5) discard;
 vec3 face=NORMAL;vec3 tang=TANGENT;vec3 bino=BINORMAL;
 if(outward && !FRONT_FACING){face=-face;tang=-tang;bino=-bino;}
 vec3 n=normalize(mix(face,normalize((VIEW_MATRIX*vec4(crown_normal,0.0)).xyz),crown_share));
 vec3 m=texture(bump,UV).rgb*2.0-1.0;m.z=sqrt(max(1.0-dot(m.xy,m.xy),0.0));
 n=normalize(tang*m.x+bino*m.y+n*m.z);
 n=(INV_VIEW_MATRIX*vec4(n,0.0)).xyz;
 vec3 c=t.rgb*tint*COLOR.rgb*2.0*(cut ? (outward ? mix(.80,1.08,COLOR.a)*mix(.62,1.0,COLOR.a)*mix(.40,1.2,smoothstep(.20,.70,COLOR.a)) : mix(.42,1.0,COLOR.a)*mix(.82,1.0,COLOR.a)) : mix(.45,1.0,COLOR.a)*mix(.82,1.0,COLOR.a));
 ALBEDO=what==0 ? c : (what==1 ? vec3(1.0) : straight(n*.5+.5));
}"""

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var only:=""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):only=a.substr(7)
	DirAccess.make_dir_recursive_absolute(OUT)
	var view:=SubViewport.new();view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.own_world_3d=true;root.add_child(view)
	var world:=WorldEnvironment.new();world.environment=Environment.new();world.environment.background_mode=Environment.BG_COLOR
	world.environment.background_color=Color.BLACK;view.add_child(world)
	var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.near=1;cam.far=200;view.add_child(cam);cam.make_current()
	var shader:=Shader.new();shader.code=CODE
	for kind: String in Models.MODELS:
		var file: String=Models.MODELS[kind].file
		if not file.begins_with(only) and not (only=="broad" and Models.MODELS[kind].look!="palm"):continue
		# A palm's fronds change with every step round it, a round crown much less, a bush hardly.
		var low: bool=Models.MODELS[kind].get("low",false)
		var VIEWS:=64 if Models.MODELS[kind].look=="palm" else (16 if low else 32);var TILE:=128 if low else 256
		view.size=Vector2i.ONE*TILE*OVER
		var mesh: ArrayMesh=Models.mesh(kind,"0").duplicate()
		var mats:=[]
		var lo:=Vector3.INF;var hi:=-Vector3.INF;var radius:=0.0
		for s in mesh.get_surface_count():
			var from: ShaderMaterial=mesh.surface_get_material(s)
			var mat:=ShaderMaterial.new();mat.shader=shader
			var leafy: bool=mesh.surface_get_name(s)=="leaf"
			mat.set_shader_parameter("cut",leafy)
			mat.set_shader_parameter("leaf",from.get_shader_parameter("leaf_albedo" if leafy else "bark_albedo"))
			mat.set_shader_parameter("bump",from.get_shader_parameter("leaf_normal" if leafy else "bark_normal"))
			if leafy:
				var green=from.get_shader_parameter("leaf_tint")
				mat.set_shader_parameter("tint",green if green!=null else (Models.LEAF_TINT if Models.MODELS[kind].look=="palm" else Vector3.ONE))
				mat.set_shader_parameter("crown",Models.crown_middle(kind))
				var share=from.get_shader_parameter("crown_share")
				mat.set_shader_parameter("crown_share",(share if share!=null else Models.CROWN_SHARE) if Models.MODELS[kind].look=="palm" else 0.0)
				mat.set_shader_parameter("outward",Models.MODELS[kind].look!="palm")
			else:
				var tint=from.get_shader_parameter("bark_tint")
				if tint!=null:mat.set_shader_parameter("tint",tint)
			mesh.surface_set_material(s,mat);mats.append(mat)
			for p: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:lo=lo.min(p);hi=hi.max(p)
		lo.y=maxf(lo.y,0.0)
		var centre:=(lo+hi)*.5
		for s in mesh.get_surface_count():
			for p: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:radius=maxf(radius,Vector2(p.x-centre.x,p.z-centre.z).length())
		var side:=maxf(radius*2.04,(hi.y-lo.y)*1.03)
		cam.size=side
		var model:=MeshInstance3D.new();model.mesh=mesh;view.add_child(model)
		for what in 3:
			var out:=FileAccess.open(OUT+"%s_%d.raw" % [file,what],FileAccess.WRITE)
			for m in mats:m.set_shader_parameter("what",what)
			for i in VIEWS:
				var a:=TAU*i/VIEWS
				cam.look_at_from_position(centre+Vector3(sin(a),0,cos(a))*80.0,centre)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var image:=view.get_texture().get_image();image.convert(Image.FORMAT_RGB8)
				out.store_buffer(image.get_data())
			out.close()
		model.free()
		var note:=FileAccess.open(OUT+file+".json",FileAccess.WRITE)
		note.store_string(JSON.stringify({kind=kind,file=file,width=side,centre=[centre.x,centre.y,centre.z],views=VIEWS,columns=8,tile=TILE,over=OVER}));note.close()
		print("CARD %s: %.2f m wide" % [file,side])
	quit()
