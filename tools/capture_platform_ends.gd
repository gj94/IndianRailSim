extends "res://tools/capture_station_surroundings.gd"
## Close views of both ends of every platform face at the given stations
## (platform ramps, copings and curved platform edges).
## Usage (windowed): <godot> --path . --script res://tools/capture_platform_ends.gd -- --tag=before [--codes=ALLP,KUMM]
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.local/world-audit/platforms"))
	for code: String in codes:
		var station: Dictionary=game.world.stations.filter(func(s):return s.code==code)[0]
		game._visit_station(game.world.stations.find(station));await settle(code)
		var faces: Array=preload("res://sim/platform_faces.gd").entries(station)
		var face: Dictionary=faces[0]
		var road: String=face.edge
		var span:=preload("res://sim/berth_clearance.gd").platform_span(game.world,road)
		var graph: TrackGraph=game.world.graph
		for end in [0,1]:
			var s: float=span.x if end==0 else span.y
			var outward: float=-1.0 if end==0 else 1.0
			var p:=graph.position_relative(road,s,game.wv.coordinate_origin)
			var f:=graph.tangent(road,s,1)*outward;f.y=0;f=f.normalized()
			var r: Vector3=graph.tangent(road,s,1).cross(Vector3.UP)*face.platform_side
			var corner: Vector3=p+r*(2.02+face.platform_width*.5)
			var eye: Vector3=corner+f*16+r*(face.platform_width*.5+5)+Vector3.UP*3.2
			game.cam.enter_free(eye,(corner+Vector3.UP*.6-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
			await settle(code)
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.local/world-audit/platforms/"+tag+"-"+code.to_lower()+"-end%d.png"%end)
		# Along the platform edge from coping height: shows curved-edge facets.
		var mid: float=(span.x+span.y)*.5
		var p:=graph.position_relative(road,mid-60,game.wv.coordinate_origin)
		var r: Vector3=graph.tangent(road,mid-60,1).cross(Vector3.UP)*face.platform_side
		var eye: Vector3=p+r*.4+Vector3.UP*1.9
		var target: Vector3=graph.position_relative(road,mid+30,game.wv.coordinate_origin)+r*2.0+Vector3.UP*1.0
		game.cam.enter_free(eye,(target-eye).normalized());game.hud.hide()
		await settle(code)
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.local/world-audit/platforms/"+tag+"-"+code.to_lower()+"-edge.png")
		print("PLATFORM_CAPTURE ",tag," ",code)
	quit()
