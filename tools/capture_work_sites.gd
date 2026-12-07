extends "res://tools/capture_station_surroundings.gd"
## Lineside views of the engineering work sites (game/work_sites.gd) and their
## speed boards. Usage (windowed): <godot> --path . --script res://tools/capture_work_sites.gd
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	var out:="res://.local/world-audit/work-sites"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var sites=game.wv.work_sites
	print("WORK_SITES ",sites.sites.size())
	var codes: Array=game.world.stations.map(func(s):return s.code)
	for i in sites.sites.size():
		var site: Dictionary=sites.sites[i]
		# Visit the nearest station first so the chunk streamer loads this stretch.
		var best:=0;var d:=INF
		for k in game.world.stations.size():
			if absf(game.world.stations[k].s-(site.s0+site.s1)*.5)<d:d=absf(game.world.stations[k].s-(site.s0+site.s1)*.5);best=k
		game._visit_station(best);await settle(codes[best])
		var g: TrackGraph=game.world.graph
		var centre: Vector3=site.anchor-game.wv.coordinate_origin
		var member: Node3D=site.gang[0].node if not site.gang.is_empty() else site.node
		var p: Vector3=member.global_position
		var side: Vector3=(p-centre);side.y=0
		var along:=Vector3.UP.cross(side.normalized())
		for view in ["gang","approach"]:
			var eye: Vector3=p+side.normalized()*7+along*9+Vector3.UP*2.2 if view=="gang" else centre-along*160+Vector3.UP*3.2-side.normalized()*1.2
			var target: Vector3=p+Vector3.UP*1.0 if view=="gang" else centre+Vector3.UP*1.5
			game.cam.enter_free(eye,(target-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
			for f in 40:await process_frame
			await settle(codes[best])
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out+"/site%d-%s.png" % [i,view])
		print("SITE ",i," near ",codes[best]," s=",snappedf(site.s0,1),"-",snappedf(site.s1,1)," gang=",site.gang.size()," flags=",site.flags.size())
	quit()
