extends "res://tools/capture_station_surroundings.gd"
## Orbits one billboard tree just beyond its billboard/mesh switch distance and
## reports the largest frame-to-frame change inside a crop around it, with view
## blending off and on. Snapping between 8 baked views shows as large jumps.
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1280,720)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	var code: String=codes[0]
	var station: Dictionary=game.world.stations.filter(func(s):return s.code==code)[0]
	game._visit_station(game.world.stations.find(station));await settle(code)
	var road: String=station.platform_tracks[0]
	var home: Vector3=game.world.graph.position_relative(road,game.world.graph.edges[road].length*.5,game.wv.coordinate_origin)
	var target:=Vector3.INF;var material: ShaderMaterial=null;var best:=INF
	for node in game.wv.root.find_children("*","MultiMeshInstance3D",true,false):
		if not node.get_meta("impostor",false) or node.get_meta("scenery_kind","")!="coconut_palm":continue
		for i in node.multimesh.instance_count:
			var at: Vector3=node.global_transform*node.multimesh.get_instance_transform(i).origin
			var d:=absf(at.distance_to(home)-120.0)
			if d<best:best=d;target=at;material=node.multimesh.mesh.material
	print("IMPOSTOR_TARGET ",target," home ",home)
	if material==null:printerr("no coconut billboard");quit(1);return
	var range_m:=float(preload("res://game/scenery_library.gd").TREE_DETAIL_DISTANCE)+25.0
	game.wv._loading_layer.visible=false
	for blend in [false,true]:
		material.set_shader_parameter("blend_views",blend)
		var worst:=0.0;var total:=0.0;var previous: Image=null
		for i in 48:
			var angle:=i*.012   # ~0.7 degrees per frame around the tree
			var base:=atan2(home.z-target.z,home.x-target.x)
			var eye:=target+Vector3(cos(base+angle),0,sin(base+angle))*range_m+Vector3.UP*4
			game.cam.enter_free(eye,(target+Vector3.UP*6-eye).normalized());game.hud.hide()
			if i==0:
				for w in 10:await process_frame
				while game.wv.loading or game.wv.has_pending_work():await process_frame
				for w in 40:await process_frame
				game.hud.hide()
			await process_frame;await RenderingServer.frame_post_draw
			var image: Image=root.get_texture().get_image().get_region(Rect2i(560,200,160,220))
			image.convert(Image.FORMAT_L8)
			if previous!=null and i>3:
				var a:=image.get_data();var b:=previous.get_data();var d:=0.0
				for k in a.size():d+=absf(float(a[k])-float(b[k]))
				d/=a.size();worst=maxf(worst,d);total+=d
			previous=image
			if i==24 and not blend:root.get_texture().get_image().save_png("res://.local/world-audit/impostor-full.png")
			if i==24:image.save_png("res://.local/world-audit/impostor-%s.png"%("blend" if blend else "snap"))
		print("IMPOSTOR_VIEWS blend=",blend," worst=",snappedf(worst,.01)," mean=",snappedf(total/47.0,.01))
	quit()
