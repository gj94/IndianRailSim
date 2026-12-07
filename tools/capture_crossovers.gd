extends "res://tools/capture_station_surroundings.gd"
## Aerial and lineside views of the station-throat crossovers.
## Usage (windowed): <godot> --path . --script res://tools/capture_crossovers.gd -- --codes=KYJ,QLN
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.local/world-audit/crossovers"))
	for code: String in codes:
		var station: Dictionary=game.world.stations.filter(func(s):return s.code==code)[0]
		game._visit_station(game.world.stations.find(station));await settle(code)
		var g: TrackGraph=game.world.graph
		for diagonal in ["_XOVER_L1","_XOVER_L0"]:
			var id: String=code+diagonal
			if not g.edges.has(id):continue
			var length: float=g.edges[id].length
			var mid: Vector3=g.position_relative(id,length*.5,game.wv.coordinate_origin)
			var a: Vector3=g.position_relative(id,0.0,game.wv.coordinate_origin)
			var b: Vector3=g.position_relative(id,length,game.wv.coordinate_origin)
			var along:=(b-a);along.y=0;along=along.normalized()
			for view in ["top","low"]:
				var eye: Vector3=mid+Vector3.UP*70-along*8 if view=="top" else mid-along*(length*.5+45)+along.cross(Vector3.UP)*3+Vector3.UP*2.4
				var target: Vector3=mid if view=="top" else mid+along*20
				game.cam.enter_free(eye,(target-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
				await settle(code)
				if DisplayServer.get_name()!="headless":
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("res://.local/world-audit/crossovers/"+code.to_lower()+diagonal.to_lower()+"-"+view+".png")
			print("CROSSOVER ",id," length=",snappedf(length,1)," lateral a=",snappedf(g.nodes[g.edges[id].a].lateral,.1)," b=",snappedf(g.nodes[g.edges[id].b].lateral,.1))
		print("CROSSOVER_CAPTURE ",code)
	quit()
