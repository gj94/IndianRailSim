extends "res://tools/capture_station_surroundings.gd"
## Lineside views of the boundary approaches beyond ERS and NCJ (terrain must
## be cut to the track there). Usage (windowed): <godot> --path . --script res://tools/capture_portal_approaches.gd
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	var out:="res://.local/world-audit/portals"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for pair in [["ERS","ERS_END_D"],["NCJ","NCJ_END_D"]]:
		var index: int=game.world.stations.map(func(s):return s.code).find(pair[0])
		game._visit_station(index);await settle(pair[0])
		var g: TrackGraph=game.world.graph
		var e: Dictionary=g.edges[pair[1]]
		for f in [.3,.7,-1.0]:
			var p: Vector3=g.position_relative(pair[1],e.length*f,game.wv.coordinate_origin)
			var t: Vector3=g.tangent(pair[1],e.length*f,1);var side:=t.cross(Vector3.UP).normalized()
			var eye: Vector3=p+side*14+t*-30+Vector3.UP*4
			var look: Vector3=p+t*60
			if f<0:
				p=g.position_relative(pair[1],e.length*.5,game.wv.coordinate_origin)
				eye=p+Vector3.UP*90-t*20;look=p
			game.cam.enter_free(eye,(look-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
			for k in 40:await process_frame
			await settle(pair[0])
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out+"/%s-%s.png" % [pair[1].to_lower(),"top" if f<0 else str(int(f*10))])
		print("PORTAL_CAPTURE ",pair[1])
	quit()
